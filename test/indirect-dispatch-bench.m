// indirect-dispatch-bench: what an indirect dispatch costs whose group counts the card wrote. A command buffer is a chain of 1, 16 or 64
// links, each a kernel that writes counts and a dispatch with them; against it the same with counts from the CPU, with direct dispatches
// (the control), and with a render pass after each link. The cases take turns, after ten rounds not counted, for six seconds at most. What
// every thread of every link wrote is compared with the CPU in the first round and the last. Exit 1 when it is wrong.
//
//   clang -O2 -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/indirect-dispatch-bench.m -o indirect-dispatch-bench
//   ./indirect-dispatch-bench [samples a case, default 200]   (RDNA4_CARDARGS=0: the CPU waits and reads the counts)
//
// A line a case: RESULT <case> <links> n=<samples> <what>=<median>/<least>/<most> ..., in microseconds a command buffer. encode: the CPU,
// until endEncoding. commit: the call. total: from the first call of the encoding until the completed handler runs. gpu: GPUStartTime to
// GPUEndTime, which in this driver begins when its work queue takes the command buffer up, so time that queue waits for the card is in it.
#import <Metal/Metal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"kernel void put(device uint *to [[buffer(0)]], constant uint4 &n [[buffer(1)]]) { to[0] = n.x; to[1] = n.y; to[2] = n.z; }\n"
// (8192 cells a link: wrong counts must not write past them)
"kernel void work(device uint *to [[buffer(0)]], uint3 p [[thread_position_in_grid]], uint3 n [[threads_per_grid]]) {\n"
"  const uint at = p.x + n.x * p.y; if (at < 8192) to[at] += 1; }\n"
"vertex float4 full(uint v [[vertex_id]]) { return float4(float2(v & 1, v >> 1) * 4 - 1, 0, 1); }\n"
"fragment float4 white() { return float4(1); }\n";

enum { kLinks = 64, kWarmUp = 10, kCells = 8192, kLinkBytes = kCells * 4, kSeconds = 6 };
enum { Written, WrittenFirst, FromCpu, Direct };   // who gives the counts; WrittenFirst: all of them first, then the dispatches, concurrent
typedef struct { const char *name; int from, links; BOOL draws; } Case;
static const Case kCases[] = {
	{ "written", Written, 1 }, { "written", Written, 16 }, { "written", Written, 64 },
	{ "cpu", FromCpu, 1 }, { "cpu", FromCpu, 16 }, { "cpu", FromCpu, 64 },
	{ "direct", Direct, 1 }, { "direct", Direct, 16 }, { "direct", Direct, 64 },
	{ "written-first", WrittenFirst, 64 }, { "written-pass", Written, 64, YES }, { "direct-pass", Direct, 64, YES },
};
enum { kCaseCount = sizeof kCases / sizeof kCases[0] };
enum { Encode, Commit, Total, Gpu, Times };

static int less(const void *a, const void *b) { return *(const double *)a < *(const double *)b ? -1 : *(const double *)a > *(const double *)b; }

static uint64_t now(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW); }

// commits and waits, 10 seconds at most; the time of the commit's end and of the completion
static void run(id<MTLCommandBuffer> cb, const char *what, uint64_t *committed, uint64_t *done)
{
	dispatch_semaphore_t s = dispatch_semaphore_create(0);
	[cb addCompletedHandler:^(id<MTLCommandBuffer> b) { dispatch_semaphore_signal(s); }];
	[cb commit];
	*committed = now();
	const BOOL late = dispatch_semaphore_wait(s, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) != 0;
	*done = now();
	if (late || cb.status != MTLCommandBufferStatusCompleted) {
		printf("WRONG %s: %s\n", what, late ? "not done in 10 s: stopped" : cb.error.localizedDescription.UTF8String);
		_exit(1);
	}
}

int main(int argc, char **argv)
{
	setvbuf(stdout, NULL, _IOLBF, 0);
	@autoreleasepool {
		const int samples = MIN(MAX(argc > 1 ? atoi(argv[1]) : 200, 1), 2000);
		id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
		id<MTLCommandQueue> queue = [dev newCommandQueue];
		NSError *error = nil;
		id<MTLLibrary> lib = [dev newLibraryWithSource:kSource options:nil error:&error];
		id<MTLComputePipelineState> put = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"put"] error:&error];
		id<MTLComputePipelineState> work = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"work"] error:&error];
		MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
		pd.vertexFunction = [lib newFunctionWithName:@"full"], pd.fragmentFunction = [lib newFunctionWithName:@"white"];
		pd.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
		id<MTLRenderPipelineState> draw = [dev newRenderPipelineStateWithDescriptor:pd error:&error];
		MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:256 height:256 mipmapped:NO];
		td.storageMode = MTLStorageModePrivate, td.usage = MTLTextureUsageRenderTarget;
		id<MTLTexture> target = [dev newTextureWithDescriptor:td];
		id<MTLBuffer> counts = [dev newBufferWithLength:kLinks * 12 options:MTLResourceStorageModePrivate];
		id<MTLBuffer> cpuCounts = [dev newBufferWithLength:kLinks * 12 options:MTLResourceStorageModeShared];
		id<MTLBuffer> cells = [dev newBufferWithLength:kLinks * kLinkBytes options:MTLResourceStorageModePrivate];
		id<MTLBuffer> back = [dev newBufferWithLength:kLinks * kLinkBytes options:MTLResourceStorageModeShared];
		if (!put || !work || !draw || !target || !counts || !cpuCounts || !cells || !back)
			return printf("not set up: %s\n", error.localizedDescription.UTF8String), 1;
		const MTLSize size = { 64, 1, 1 }, one = { 1, 1, 1 };
		double *times[kCaseCount][Times];
		int wrong = 0, counted = 0;
		for (int c = 0; c < kCaseCount; c++)
			for (int k = 0; k < Times; k++)
				times[c][k] = calloc(samples, sizeof(double));
		const uint64_t end = now() + kSeconds * NSEC_PER_SEC;
		BOOL last = NO;
		for (int s = -kWarmUp; !last; s++) {   // the cases in turn, so that a drift of the clocks is in all of them
			last = s == samples - 1 || (s >= 0 && now() > end), counted = s + 1;
			for (int c = 0; c < kCaseCount; c++) @autoreleasepool {
				const Case *of = &kCases[c];
				const BOOL check = s == -kWarmUp || last;
				uint64_t committed, done;
				if (check) {
					id<MTLCommandBuffer> cb = [queue commandBuffer];
					id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
					[b fillBuffer:cells range:NSMakeRange(0, cells.length) value:0], [b fillBuffer:counts range:NSMakeRange(0, counts.length) value:0];
					[b endEncoding], run(cb, "clear", &committed, &done);
				}
				// 8 to 15 groups in X, others each time: counts of the time before would show
				uint32_t n[kLinks][4];
				for (uint32_t i = 0; i < kLinks; i++) {
					n[i][0] = 8 + (i + (uint32_t)(s + kWarmUp)) % 8, n[i][1] = 8, n[i][2] = 1, n[i][3] = 0;
					memcpy((uint32_t *)cpuCounts.contents + 3 * i, n[i], 12);
				}
				const uint64_t from = now();
				id<MTLCommandBuffer> cb = [queue commandBuffer];
				id<MTLComputeCommandEncoder> e = [cb computeCommandEncoderWithDispatchType:of->from == WrittenFirst ? MTLDispatchTypeConcurrent : MTLDispatchTypeSerial];
				if (of->from == WrittenFirst) {
					for (int i = 0; i < of->links; i++) {
						[e setComputePipelineState:put], [e setBuffer:counts offset:12 * i atIndex:0], [e setBytes:n[i] length:16 atIndex:1];
						[e dispatchThreadgroups:one threadsPerThreadgroup:one];
					}
					[e memoryBarrierWithScope:MTLBarrierScopeBuffers];
				}
				for (int i = 0; i < of->links; i++) {
					if (of->from != WrittenFirst) {   // (written in every case, so that the others do the same work)
						[e setComputePipelineState:put], [e setBuffer:counts offset:12 * i atIndex:0], [e setBytes:n[i] length:16 atIndex:1];
						[e dispatchThreadgroups:one threadsPerThreadgroup:one];
					}
					[e setComputePipelineState:work], [e setBuffer:cells offset:(NSUInteger)i * kLinkBytes atIndex:0];
					if (of->from == Direct)
						[e dispatchThreadgroups:MTLSizeMake(n[i][0], n[i][1], 1) threadsPerThreadgroup:size];
					else
						[e dispatchThreadgroupsWithIndirectBuffer:of->from == FromCpu ? cpuCounts : counts indirectBufferOffset:12 * i threadsPerThreadgroup:size];
					if (!of->draws)
						continue;
					[e endEncoding];
					MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor];
					p.colorAttachments[0].texture = target, p.colorAttachments[0].loadAction = MTLLoadActionDontCare, p.colorAttachments[0].storeAction = MTLStoreActionStore;
					id<MTLRenderCommandEncoder> r = [cb renderCommandEncoderWithDescriptor:p];
					[r setRenderPipelineState:draw], [r drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4], [r endEncoding];
					e = i + 1 < of->links ? [cb computeCommandEncoder] : nil;
				}
				[e endEncoding];
				const uint64_t encoded = now();
				run(cb, of->name, &committed, &done);
				if (s >= 0)
					times[c][Encode][s] = (encoded - from) / 1e3, times[c][Commit][s] = (committed - encoded) / 1e3, times[c][Total][s] = (done - from) / 1e3,
					times[c][Gpu][s] = (cb.GPUEndTime - cb.GPUStartTime) * 1e6;
				if (!check)
					continue;
				cb = [queue commandBuffer];
				id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
				[b copyFromBuffer:cells sourceOffset:0 toBuffer:back destinationOffset:0 size:back.length];
				[b endEncoding], run(cb, "copy", &committed, &done);
				const uint32_t *is = back.contents;
				int bad = 0;
				for (uint32_t i = 0; i < kLinks * kCells; i++)   // once by each thread of the link's grid, nothing past it
					bad += is[i] != ((int)(i / kCells) < of->links && i % kCells < 64 * n[i / kCells][0] * n[i / kCells][1]);
				if (bad)
					wrong++, printf("WRONG %s %d: %d cells\n", of->name, of->links, bad);
			}
		}
		printf("%s; microseconds a command buffer, median/least/most\n", dev.name.UTF8String);
		for (int c = 0; c < kCaseCount; c++) {
			static const char *const names[Times] = { "encode", "commit", "total", "gpu" };
			printf("RESULT %s %d n=%d", kCases[c].name, kCases[c].links, counted);
			for (int k = 0; k < Times; k++) {
				double *v = times[c][k];
				qsort(v, counted, sizeof *v, less);
				printf(" %s=%.1f/%.1f/%.1f", names[k], v[counted / 2], v[0], v[counted - 1]);
			}
			printf("\n");
		}
		printf("%d results wrong\n", wrong);
		return wrong != 0;
	}
}
