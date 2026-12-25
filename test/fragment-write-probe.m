// fragment-write-probe: what a fragment function writes into a buffer, read by the next draw: as an indirect draw's arguments (indexed or not),
// as its indices, by its vertex and by its fragment function. Behind a memory barrier in the same pass, in the next pass and in the next
// command buffer the draw has to see the new values. Without a barrier Metal promises nothing: those cases are notes and never wrong.
// The values from before are as valid as the new ones, and so is any mix of them: a draw that reads too early draws the left half of the
// target instead of the right one, or nothing. Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/fragment-write-probe.m -o fragment-write-probe
//   ./fragment-write-probe [first [last]]   (all cases without them; RDNA4_CARDARGS=0: the CPU reads the arguments of indirect draws)
#import <Metal/Metal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

enum { kSide = 64, kWords = 6, kRounds = 20 };

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"vertex float4 full(uint v [[vertex_id]]) { return float4(float2((v << 1) & 2, v & 2) * 2 - 1, 0, 1); }\n"
// one pixel works a while, then writes the new words
"fragment float4 writes(float4 at [[position]], device uint *to [[buffer(0)]], constant uint *words [[buffer(1)]], constant uint &loops [[buffer(2)]]) {\n"
"  if (all(uint2(at.xy) == uint2(40, 40))) {\n"
"    uint x = loops; for (uint k = 0; k < loops; k++) x = x * 1664525u + 1013904223u + (x >> 7);\n"
"    for (uint i = 0; i < 6; i++) to[i] = words[i] + (x == 7u ? 1 : 0); }\n"
"  return float4(0); }\n"
// vertices 0-5: the left half, 6-11: the right one
"static float4 halves(uint v) {\n"
"  const float2 q[6] = { {0,0}, {1,0}, {0,1}, {1,0}, {1,1}, {0,1} }; const float2 p = q[v % 6];\n"
"  return float4(p.x + (v < 6 ? -1 : 0), p.y * 2 - 1, 0, 1); }\n"
"vertex float4 argued(uint v [[vertex_id]], uint i [[instance_id]]) { return i == v / 6 ? halves(v) : float4(-2, -2, 0, 1); }\n"
"vertex float4 indexed(uint v [[vertex_id]]) { return halves(v); }\n"
"vertex float4 reads(uint v [[vertex_id]], device const uint *from [[buffer(0)]]) { return halves(v + min(from[2], 6u)); }\n"
"fragment float4 white() { return float4(1); }\n"
"fragment float4 shows(float4 at [[position]], device const uint *from [[buffer(0)]]) { return float4((at.x < 32 ? 0u : 6u) == from[2] ? 1 : 0); }\n";

typedef enum { kArguments, kIndexedArguments, kIndices, kVertex, kFragment, kReaders } Reader;
typedef enum { kBarrier, kNextPass, kNextBuffer, kNothing, kOrders } Order;
static const char *const kReaderNames[] = { "indirect arguments", "indexed indirect arguments", "indices", "a vertex function", "a fragment function" };
static const char *const kOrderNames[] = { "behind a barrier", "in the next pass", "in the next command buffer", "without a barrier" };
// before and after: {vertices, instances, first vertex, base instance}, {indices, instances, first index, base vertex, base instance}, indices
static const uint32_t kOld[kReaders][kWords] = { { 6, 1, 0, 0 }, { 6, 1, 0, 0, 0 }, { 0, 1, 2, 3, 4, 5 }, { 0 }, { 0 } };
static const uint32_t kNew[kReaders][kWords] = { { 6, 1, 6, 1 }, { 6, 1, 6, 0, 1 }, { 6, 7, 8, 9, 10, 11 }, { 6, 6, 6, 6, 6, 6 }, { 6, 6, 6, 6, 6, 6 } };

static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLRenderPipelineState> gWrites, gReads[kReaders];
static id<MTLBuffer> gIndices;
static int gCase;

static id<MTLRenderPipelineState> pipeline(id<MTLLibrary> library, NSString *vs, NSString *fs)
{
	NSError *error = nil;
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [library newFunctionWithName:vs], d.fragmentFunction = [library newFunctionWithName:fs];
	d.colorAttachments[0].pixelFormat = MTLPixelFormatR8Unorm;
	id<MTLRenderPipelineState> p = [gDevice newRenderPipelineStateWithDescriptor:d error:&error];
	if (!p)
		printf("FAIL no pipeline %s, %s: %s\n", vs.UTF8String, fs.UTF8String, error.localizedDescription.UTF8String);
	return p;
}

static BOOL finish(id<MTLCommandBuffer> cb)
{
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[cb addCompletedHandler:^(id<MTLCommandBuffer> b) { dispatch_semaphore_signal(done); }];
	[cb commit];
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 8 * NSEC_PER_SEC))) {
		printf("FAIL %2d did not finish in 8 s: stopped\n", gCase);
		_exit(1);
	}
	if (cb.status != MTLCommandBufferStatusCompleted)
		printf("     %2d command buffer: %s\n", gCase, cb.error.localizedDescription.UTF8String);
	return cb.status == MTLCommandBufferStatusCompleted;
}

static id<MTLRenderCommandEncoder> pass(id<MTLCommandBuffer> cb, id<MTLTexture> t, MTLLoadAction load)
{
	MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor];
	p.colorAttachments[0].texture = t, p.colorAttachments[0].loadAction = load, p.colorAttachments[0].storeAction = MTLStoreActionStore;
	return [cb renderCommandEncoderWithDescriptor:p];
}

// One round: 0 the new values, 1 the old ones, 2 neither (a mix of them), -1 not run
static int look(Reader reader, Order order, MTLStorageMode storage, uint32_t loops)
{
	// (new ones each round: the last round's values would hide a draw taken up too early)
	id<MTLBuffer> old = [gDevice newBufferWithBytes:kOld[reader] length:sizeof kOld[reader] options:MTLResourceStorageModeShared];
	id<MTLBuffer> words = storage == MTLStorageModeShared ? old : [gDevice newBufferWithLength:sizeof kOld[reader] options:MTLResourceStorageModePrivate];
	id<MTLBuffer> pixels = [gDevice newBufferWithLength:256 * kSide options:MTLResourceStorageModeShared];
	MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR8Unorm width:kSide height:kSide mipmapped:NO];
	td.usage = MTLTextureUsageRenderTarget, td.storageMode = MTLStorageModePrivate;
	id<MTLTexture> t = [gDevice newTextureWithDescriptor:td];
	if (words != old) {
		id<MTLCommandBuffer> cb = [gQueue commandBuffer];
		id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
		[b copyFromBuffer:old sourceOffset:0 toBuffer:words destinationOffset:0 size:sizeof kOld[reader]];
		[b endEncoding];
		if (!finish(cb))
			return -1;
	}

	id<MTLCommandBuffer> cb = [gQueue commandBuffer], first = nil;
	id<MTLRenderCommandEncoder> e = pass(cb, t, MTLLoadActionClear);
	[e setRenderPipelineState:gWrites];
	[e setFragmentBuffer:words offset:0 atIndex:0];
	[e setFragmentBytes:kNew[reader] length:sizeof kNew[reader] atIndex:1];
	[e setFragmentBytes:&loops length:4 atIndex:2];
	[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
	if (order == kBarrier) {
		[e memoryBarrierWithResources:&words count:1 afterStages:MTLRenderStageFragment
		                 beforeStages:reader == kFragment ? MTLRenderStageFragment : MTLRenderStageVertex];
	} else if (order != kNothing) {
		[e endEncoding];
		if (order == kNextBuffer) {
			[cb commit];
			first = cb, cb = [gQueue commandBuffer];
		}
		e = pass(cb, t, MTLLoadActionLoad);
	}
	[e setRenderPipelineState:gReads[reader]];
	switch (reader) {
	case kArguments:
		[e drawPrimitives:MTLPrimitiveTypeTriangle indirectBuffer:words indirectBufferOffset:0];
		break;
	case kIndexedArguments:
		[e drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexType:MTLIndexTypeUInt32 indexBuffer:gIndices indexBufferOffset:0 indirectBuffer:words
		    indirectBufferOffset:0];
		break;
	case kIndices:
		[e drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:6 indexType:MTLIndexTypeUInt32 indexBuffer:words indexBufferOffset:0];
		break;
	case kVertex:
		[e setVertexBuffer:words offset:0 atIndex:0];
		[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:6];
		break;
	default:
		[e setFragmentBuffer:words offset:0 atIndex:0];
		[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
	}
	[e endEncoding];
	id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
	[b copyFromTexture:t sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(kSide, kSide, 1) toBuffer:pixels
	    destinationOffset:0 destinationBytesPerRow:256 destinationBytesPerImage:256 * kSide];
	[b endEncoding];
	if (!finish(cb) || (first && first.status != MTLCommandBufferStatusCompleted))
		return -1;
	int left = 0, right = 0;
	for (int y = 0; y < kSide; y++)
		for (int x = 0; x < kSide; x++)
			if (((const uint8_t *)pixels.contents)[256 * y + x] == 255)
				(*(x < kSide / 2 ? &left : &right))++;
	const int half = kSide * kSide / 2;
	return !left && right == half ? 0 : left == half && !right ? 1 : 2;
}

int main(int argc, char **argv)
{
	@autoreleasepool {
		const int from = argc > 1 ? atoi(argv[1]) : 1, to = argc > 2 ? atoi(argv[2]) : argc > 1 ? from : 1 << 30;
		NSError *error = nil;
		gDevice = MTLCreateSystemDefaultDevice(), gQueue = [gDevice newCommandQueue];
		id<MTLLibrary> library = [gDevice newLibraryWithSource:kSource options:nil error:&error];
		if (!library)
			return printf("FAIL no library: %s\n", error.localizedDescription.UTF8String), 1;
		static NSString *const kFunctions[kReaders][2] = { { @"argued", @"white" }, { @"argued", @"white" }, { @"indexed", @"white" }, { @"reads", @"white" },
			                                               { @"full", @"shows" } };
		BOOL made = (gWrites = pipeline(library, @"full", @"writes")) != nil;
		for (int r = 0; r < kReaders; r++)
			made &= (gReads[r] = pipeline(library, kFunctions[r][0], kFunctions[r][1])) != nil;
		if (!made)
			return 1;
		uint32_t indices[12];
		for (uint32_t i = 0; i < 12; i++)
			indices[i] = i;
		gIndices = [gDevice newBufferWithBytes:indices length:sizeof indices options:MTLResourceStorageModeShared];

		int wrong = 0, run = 0;
		// 1-30: what has to work, by reader (6 each: shared then private); 31-40: the notes
		for (int part = 0; part < 2; part++)
			for (int r = 0; r < kReaders; r++)
				for (int m = 0; m < 2; m++)
					for (int o = part ? kNothing : 0; o < (part ? kOrders : kNothing); o++) {
						if (++gCase < from || gCase > to)
							continue;
						int seen[3] = {}, failed = 0;
						for (int round = 0; round < kRounds; round++) {
							@autoreleasepool {
								const int got = look((Reader)r, (Order)o, m ? MTLStorageModePrivate : MTLStorageModeShared, round % 2 ? 200000 : 2000);
								if (got < 0)
									failed++;
								else
									seen[got]++;
							}
						}
						// (a note's command buffer has to run all the same)
						const BOOL bad = failed || (o != kNothing && seen[0] != kRounds);
						run++, wrong += bad;
						printf("%s %2d %s, %s, %s: %d new, %d old, %d mixed, %d failed\n", bad ? "FAIL" : o == kNothing ? "note" : "ok  ", gCase, kReaderNames[r],
						       m ? "private" : "shared", kOrderNames[o], seen[0], seen[1], seen[2], failed);
						fflush(stdout);
					}
		printf("%d of %d cases wrong\n", wrong, run);
		return wrong != 0;
	}
}
