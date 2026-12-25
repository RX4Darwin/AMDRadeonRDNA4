// fence-parallel-probe: MTLFence and MTLParallelRenderCommandEncoder against the CPU's results.
//   Fences: untracked buffers written by one kind of encoder and read by another, over and over through the same bytes, the encoders in one
//   command buffer and in one each; what only a fence can tell the driver (a texture read through an argument buffer, memory of a heap used
//   again, a pass's clear); arguments of indirect draws and dispatches; waits for fences nothing updated.
//   Parallel encoders: 1 to 64 encoders filled by threads in shuffled order, overlapping draws whose picture depends on their order, blending,
//   depth, resolves, passes without draws, state that must not pass from one encoder to the next, timestamps, samples counted, indirect
//   command buffers, what is refused.
// Every shader's index is below its buffer's size whatever it reads. An argument runs only the cases with it in their name. Exit 1 when a
// case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/fence-parallel-probe.m -o fence-parallel-probe
#import <Metal/Metal.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"#include <metal_command_buffer>\n"
"using namespace metal;\n"
"struct Commands { command_buffer buffer [[id(0)]]; };\n"
"kernel void encode_quads(uint k [[thread_position_in_grid]], device Commands &c [[buffer(0)]]) {\n"
"  render_command(c.buffer, k).draw_primitives(primitive_type::triangle_strip, 0, 4, 1, 0); }\n"
// (long enough that what does not wait for it reads the old value)
"static uint hard(uint v) { for (int i = 0; i < 2000; i++) v = v * 1664525u + 1013904223u; return v; }\n"
"kernel void make(uint k [[thread_position_in_grid]], constant uint &seed [[buffer(0)]], device uint *x [[buffer(1)]]) { if (k < 4096) x[k] = hard(seed + k); }\n"
"kernel void take(uint k [[thread_position_in_grid]], device const uint *x [[buffer(1)]], device uint *r [[buffer(2)]]) { if (k < 4096) r[k] = x[k]; }\n"
"kernel void make_words(uint k [[thread_position_in_grid]], constant uint4 &want [[buffer(0)]], device uint *x [[buffer(1)]]) {\n"
"  uint h = hard(k); if (k < 4) x[k] = h == 1 ? 0 : want[k]; }\n"
"vertex float4 cover(uint v [[vertex_id]]) { return float4(float2(v & 1, v >> 1 & 1) * 2 - 1, 0, 1); }\n"
"static uint at(float4 p) { return min(uint(p.y), 63u) * 64 + min(uint(p.x), 63u); }\n"
"fragment float4 make_pixels(float4 p [[position]], constant uint &seed [[buffer(0)]], device uint *x [[buffer(1)]]) {\n"
"  x[at(p)] = hard(seed + at(p)); return 1; }\n"
"fragment float4 take_pixels(float4 p [[position]], device const uint *x [[buffer(1)]], device uint *r [[buffer(2)]]) { r[at(p)] = x[at(p)]; return 1; }\n"
// 256 cells of 4 x 4 pixels, one an instance, its colour read by the vertex stage
"struct Cell { float4 position [[position]]; uint value [[flat]]; };\n"
"vertex Cell cells(uint v [[vertex_id]], uint i [[instance_id]], device const uint *x [[buffer(1)]]) {\n"
"  float2 c = float2(i & 15, i >> 4 & 15) + float2(v & 1, v >> 1 & 1); return { float4(c.x / 8 - 1, 1 - c.y / 8, 0, 1), x[i & 255] }; }\n"
"fragment float4 cell(Cell in [[stage_in]]) { return unpack_unorm4x8_to_float(in.value); }\n"
"struct Two { float4 a [[color(0)]]; float4 b [[color(1)]]; };\n"
"fragment Two two(float4 p [[position]], constant uint &seed [[buffer(0)]]) { return { float4(0), unpack_unorm4x8_to_float(hard(seed + at(p))) }; }\n"
"struct Args { texture2d<float> t; };\n"
"fragment float4 through(float4 p [[position]], constant Args &a [[buffer(0)]]) { return a.t.read(min(uint2(p.xy), uint2(63))); }\n"
"fragment float4 late_read(float4 p [[position]], constant Args &a [[buffer(0)]], device uint *r [[buffer(2)]]) {\n"
"  uint h = hard(at(p)) == 1; r[at(p)] = uint(a.t.read(min(uint2(p.xy) + h, uint2(63))).x * 1024); return 1; }\n"
"struct D { float4 rect, colour; float z; };\n"
"vertex float4 rectangle(uint v [[vertex_id]], constant D &d [[buffer(0)]]) {\n"
"  float2 p = mix(d.rect.xy, d.rect.zw, float2(v & 1, v >> 1 & 1)) / 32 - 1; return float4(p.x, -p.y, d.z, 1); }\n"
"fragment float4 painted(constant D &d [[buffer(0)]], texture2d<float> white [[texture(0)]]) { return d.colour * white.read(uint2(0)); }\n";

typedef struct { float rect[4], colour[4], z, pad[3]; } D;
enum { kSize = 64, kWords = kSize * kSize, kRounds = 12 };
static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLLibrary> gLibrary;
static const char *gOnly;
static int gWrong, gCases;

static BOOL wanted(NSString *name) { return !gOnly || strstr(name.UTF8String, gOnly); }
static void result(NSString *name, NSString *why)
{
	gCases++, gWrong += why != nil;
	printf("%s %s%s%s\n", why ? "FAIL" : "ok  ", name.UTF8String, why ? ": " : "", why ? why.UTF8String : "");
	fflush(stdout);
}

static uint32_t hard(uint32_t v)
{
	for (int i = 0; i < 2000; i++)
		v = v * 1664525u + 1013904223u;
	return v;
}

// Waited for: nil when all completed. One that does not finish ends the probe: nothing after it would.
static NSString *finish(NSArray<id<MTLCommandBuffer>> *committed)
{
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
		for (id<MTLCommandBuffer> b in committed)
			[b waitUntilCompleted];
		dispatch_semaphore_signal(done);
	});
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC))) {
		printf("FAIL a command buffer did not finish in 10 s\n%d of %d cases wrong\n", gWrong + 1, gCases + 1);
		exit(1);
	}
	for (id<MTLCommandBuffer> b in committed)
		if (b.status != MTLCommandBufferStatusCompleted)
			return b.error.localizedDescription ?: @"failed";
	return nil;
}
static NSString *run(id<MTLCommandBuffer> b)
{
	[b commit];
	return finish(@[ b ]);
}

static id<MTLBuffer> shared(NSUInteger words)
{
	id<MTLBuffer> b = [gDevice newBufferWithLength:words * 4 options:MTLResourceStorageModeShared | MTLResourceHazardTrackingModeUntracked];
	memset(b.contents, 0xee, words * 4);
	return b;
}
static id<MTLBuffer> private(NSUInteger words)
{
	return [gDevice newBufferWithLength:words * 4 options:MTLResourceStorageModePrivate | MTLResourceHazardTrackingModeUntracked];
}

static id<MTLTexture> target(MTLPixelFormat f, NSUInteger samples)
{
	MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:f width:kSize height:kSize mipmapped:NO];
	d.textureType = samples > 1 ? MTLTextureType2DMultisample : MTLTextureType2D;
	d.sampleCount = samples, d.storageMode = MTLStorageModePrivate, d.hazardTrackingMode = MTLHazardTrackingModeUntracked;
	d.usage = MTLTextureUsageRenderTarget | (samples > 1 ? 0 : MTLTextureUsageShaderRead);
	return [gDevice newTextureWithDescriptor:d];
}

static MTLRenderPassDescriptor *onto(id<MTLTexture> t, MTLLoadAction load, MTLClearColor clear)
{
	MTLRenderPassDescriptor *d = [MTLRenderPassDescriptor renderPassDescriptor];
	d.colorAttachments[0].texture = t, d.colorAttachments[0].loadAction = load, d.colorAttachments[0].clearColor = clear;
	d.colorAttachments[0].storeAction = MTLStoreActionStore;
	return d;
}

typedef void (^Setup)(MTLRenderPipelineDescriptor *d);
static id<MTLRenderPipelineState> pipeline(NSString *vertex, NSString *fragment, Setup more)
{
	NSError *error = nil;
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [gLibrary newFunctionWithName:vertex], d.fragmentFunction = [gLibrary newFunctionWithName:fragment];
	d.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
	if (more)
		more(d);
	id<MTLRenderPipelineState> p = [gDevice newRenderPipelineStateWithDescriptor:d error:&error];
	if (!p) {
		printf("FAIL no pipeline of %s and %s: %s\n1 of 1 cases wrong\n", vertex.UTF8String, fragment.UTF8String, error.localizedDescription.UTF8String);
		exit(1);
	}
	return p;
}
static id<MTLComputePipelineState> kernelNamed(NSString *name)
{
	NSError *error = nil;
	id<MTLComputePipelineState> p = [gDevice newComputePipelineStateWithFunction:[gLibrary newFunctionWithName:name] error:&error];
	if (!p) {
		printf("FAIL no pipeline of %s: %s\n1 of 1 cases wrong\n", name.UTF8String, error.localizedDescription.UTF8String);
		exit(1);
	}
	return p;
}

static const MTLRenderStages kBoth = MTLRenderStageVertex | MTLRenderStageFragment;

// A texture's pixels at `offset` of a buffer, by a blit behind `fence`
static void picture(id<MTLCommandBuffer> b, id<MTLTexture> t, id<MTLBuffer> to, NSUInteger offset, NSUInteger pixelBytes, id<MTLFence> fence)
{
	id<MTLBlitCommandEncoder> e = [b blitCommandEncoder];
	if (fence)
		[e waitForFence:fence];
	[e copyFromTexture:t sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(kSize, kSize, 1) toBuffer:to
	    destinationOffset:offset destinationBytesPerRow:kSize * pixelBytes destinationBytesPerImage:kWords * pixelBytes];
	if (fence)
		[e updateFence:fence];
	[e endEncoding];
}

// ---- fences

typedef enum { kSerial, kConcurrent, kBlit, kFragment, kVertex, kKinds } Kind;   // (kVertex: a reader only)
static NSString *const kKindNames[kKinds] = { @"compute", @"concurrent compute", @"blit", @"render", @"render, vertex stage" };
static id<MTLComputePipelineState> gMake, gTake, gMakeWords;
static id<MTLRenderPipelineState> gMakePixels, gTakePixels, gCells;

static id<MTLComputeCommandEncoder> computeEncoder(id<MTLCommandBuffer> b, Kind kind)
{
	return kind == kConcurrent ? [b computeCommandEncoderWithDispatchType:MTLDispatchTypeConcurrent] : [b computeCommandEncoder];
}

// x[0..4095] = hard(seed + k), by an encoder of `kind` between the two fences; `staging`: the same words for the blit
static void encodeMake(Kind kind, id<MTLCommandBuffer> b, id<MTLBuffer> x, uint32_t seed, id<MTLBuffer> staging, id<MTLFence> wait, id<MTLFence> update)
{
	if (kind == kBlit) {
		id<MTLBlitCommandEncoder> e = [b blitCommandEncoder];
		[e waitForFence:wait];
		[e copyFromBuffer:staging sourceOffset:0 toBuffer:x destinationOffset:0 size:kWords * 4];
		[e updateFence:update];
		[e endEncoding];
	} else if (kind == kFragment) {
		id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:onto(target(MTLPixelFormatRGBA8Unorm, 1), MTLLoadActionDontCare, MTLClearColorMake(0, 0, 0, 0))];
		[e waitForFence:wait beforeStages:kBoth];
		[e setRenderPipelineState:gMakePixels];
		[e setFragmentBytes:&seed length:4 atIndex:0];
		[e setFragmentBuffer:x offset:0 atIndex:1];
		[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
		[e updateFence:update afterStages:MTLRenderStageFragment];
		[e endEncoding];
	} else {
		id<MTLComputeCommandEncoder> e = computeEncoder(b, kind);
		[e waitForFence:wait];
		[e setComputePipelineState:gMake];
		[e setBytes:&seed length:4 atIndex:0];
		[e setBuffer:x offset:0 atIndex:1];
		[e dispatchThreads:MTLSizeMake(kWords, 1, 1) threadsPerThreadgroup:MTLSizeMake(64, 1, 1)];
		[e updateFence:update];
		[e endEncoding];
	}
}

// r[at ...] = x, or for the vertex stage a picture of its first 256 words
static void encodeTake(Kind kind, id<MTLCommandBuffer> b, id<MTLBuffer> x, id<MTLBuffer> r, NSUInteger at, id<MTLFence> wait, id<MTLFence> update)
{
	if (kind == kBlit) {
		id<MTLBlitCommandEncoder> e = [b blitCommandEncoder];
		[e waitForFence:wait];
		[e copyFromBuffer:x sourceOffset:0 toBuffer:r destinationOffset:at size:kWords * 4];
		[e updateFence:update];
		[e endEncoding];
	} else if (kind == kFragment || kind == kVertex) {
		id<MTLTexture> t = target(MTLPixelFormatRGBA8Unorm, 1);
		id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:onto(t, MTLLoadActionDontCare, MTLClearColorMake(0, 0, 0, 0))];
		[e waitForFence:wait beforeStages:kind == kVertex ? MTLRenderStageVertex : MTLRenderStageFragment];
		if (kind == kVertex) {
			[e setRenderPipelineState:gCells];
			[e setVertexBuffer:x offset:0 atIndex:1];
			[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4 instanceCount:256];
		} else {
			[e setRenderPipelineState:gTakePixels];
			[e setFragmentBuffer:x offset:0 atIndex:1], [e setFragmentBuffer:r offset:at atIndex:2];
			[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
		}
		[e updateFence:update afterStages:kBoth];
		[e endEncoding];
		if (kind == kVertex)
			picture(b, t, r, at, 4, update);
	} else {
		id<MTLComputeCommandEncoder> e = computeEncoder(b, kind);
		[e waitForFence:wait];
		[e setComputePipelineState:gTake];
		[e setBuffer:x offset:0 atIndex:1], [e setBuffer:r offset:at atIndex:2];
		[e dispatchThreads:MTLSizeMake(kWords, 1, 1) threadsPerThreadgroup:MTLSizeMake(64, 1, 1)];
		[e updateFence:update];
		[e endEncoding];
	}
}

static uint32_t cellOf(uint32_t pixel) { return pixel / kSize / 4 * 16 + pixel % kSize / 4; }

static NSString *took(Kind kind, const uint32_t *got, uint32_t seed)
{
	static uint32_t made[kRounds * 100000 + kWords];   // (hard() of each seed used, once)
	for (uint32_t k = 0; k < kWords; k++) {
		const uint32_t of = seed + (kind == kVertex ? cellOf(k) : k), want = made[of] ?: (made[of] = hard(of));
		if (got[k] != want)
			return [NSString stringWithFormat:@"word %u is %08x, not %08x", k, got[k], want];
	}
	return nil;
}

static void pairCases(void)
{
	id<MTLBuffer> x = private(kWords), staging = shared(kRounds * kWords);
	id<MTLBuffer> r = shared(kRounds * kWords);
	for (uint32_t n = 0; n < kRounds; n++)
		for (uint32_t k = 0; k < kWords; k++)
			((uint32_t *)staging.contents)[n * kWords + k] = hard(n * 100000 + k);
	for (int each = 0; each < 2; each++)
		for (Kind from = kSerial; from <= kFragment; from++)
			for (Kind to = kSerial; to < kKinds; to++) {
				NSString *name = [NSString stringWithFormat:@"fence: %@ to %@, %s", kKindNames[from], kKindNames[to],
				                                            each ? "a command buffer each" : "one command buffer"];
				if (!wanted(name))
					continue;
				@autoreleasepool {
					memset(r.contents, 0xee, r.length);
					id<MTLFence> made = [gDevice newFence], taken = [gDevice newFence];
					NSMutableArray<id<MTLCommandBuffer>> *all = [NSMutableArray array];
					id<MTLCommandBuffer> b = nil;
					id<MTLCommandBuffer> (^next)(void) = ^id<MTLCommandBuffer> {
						id<MTLCommandBuffer> c = all.lastObject;
						if (c && !each)
							return c;
						[c commit];
						[all addObject:c = [gQueue commandBuffer]];
						return c;
					};
					for (uint32_t n = 0; n < kRounds; n++) {
						id<MTLBuffer> words = staging;
						b = next();
						if (from == kBlit) {   // (its round's words at the start of a buffer of their own)
							words = shared(kWords);
							memcpy(words.contents, (uint32_t *)staging.contents + n * kWords, kWords * 4);
						}
						encodeMake(from, b, x, n * 100000, words, taken, made);
						encodeTake(to, next(), x, r, n * kWords * 4, made, taken);
					}
					[all.lastObject commit];
					NSString *why = finish(all);
					for (uint32_t n = 0; n < kRounds && !why; n++)
						if ((why = took(to, (uint32_t *)r.contents + n * kWords, n * 100000)))
							why = [NSString stringWithFormat:@"round %u: %@", n, why];
					result(name, why);
				}
			}
}

static id<MTLBuffer> argumentsWith(id<MTLTexture> t)
{
	id<MTLBuffer> a = shared(2);
	*(MTLResourceID *)a.contents = t.gpuResourceID;
	return a;
}

static void unseenCases(void)
{
	NSString *name = @"fence: a pass's second texture read through an argument buffer by the next pass into the first";
	if (wanted(name)) {
		id<MTLRenderPipelineState> two = pipeline(@"cover", @"two", ^(MTLRenderPipelineDescriptor *d) { d.colorAttachments[1].pixelFormat = MTLPixelFormatRGBA8Unorm; });
		id<MTLRenderPipelineState> through = pipeline(@"cover", @"through", nil);
		id<MTLTexture> a = target(MTLPixelFormatRGBA8Unorm, 1), t = target(MTLPixelFormatRGBA8Unorm, 1);
		id<MTLBuffer> args = argumentsWith(t), r = shared(kRounds * kWords);
		id<MTLFence> drawn = [gDevice newFence], read = [gDevice newFence];
		id<MTLCommandBuffer> b = [gQueue commandBuffer];
		for (uint32_t n = 0; n < kRounds; n++) {
			const uint32_t seed = n * 100000;
			MTLRenderPassDescriptor *d = onto(a, MTLLoadActionLoad, MTLClearColorMake(0, 0, 0, 0));
			d.colorAttachments[1].texture = t, d.colorAttachments[1].loadAction = MTLLoadActionLoad, d.colorAttachments[1].storeAction = MTLStoreActionStore;
			id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:d];
			[e waitForFence:read beforeStages:kBoth];
			[e setRenderPipelineState:two];
			[e setFragmentBytes:&seed length:4 atIndex:0];
			[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
			[e updateFence:drawn afterStages:MTLRenderStageFragment];
			[e endEncoding];
			e = [b renderCommandEncoderWithDescriptor:onto(a, MTLLoadActionLoad, MTLClearColorMake(0, 0, 0, 0))];
			[e waitForFence:drawn beforeStages:MTLRenderStageFragment];
			[e setRenderPipelineState:through];
			[e setFragmentBuffer:args offset:0 atIndex:0];
			[e useResource:t usage:MTLResourceUsageRead stages:MTLRenderStageFragment];
			[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
			[e updateFence:read afterStages:MTLRenderStageFragment];
			[e endEncoding];
			picture(b, a, r, n * kWords * 4, 4, read);
		}
		NSString *why = run(b);
		for (uint32_t n = 0; n < kRounds && !why; n++)
			if ((why = took(kFragment, (uint32_t *)r.contents + n * kWords, n * 100000)))
				why = [NSString stringWithFormat:@"round %u: %@", n, why];
		result(name, why);
	}

	name = @"fence: a pass's clear waits too";
	if (wanted(name)) {   // each pass's clear to n/16 (no 32-bit pattern: a draw), read late by the next one into another texture
		id<MTLRenderPipelineState> late = pipeline(@"cover", @"late_read", nil);
		id<MTLTexture> t = target(MTLPixelFormatRGBA16Float, 1), other = target(MTLPixelFormatRGBA8Unorm, 1);
		id<MTLBuffer> args = argumentsWith(t), r = shared(kRounds * kWords);
		id<MTLFence> cleared = [gDevice newFence], read = [gDevice newFence];
		id<MTLCommandBuffer> b = [gQueue commandBuffer];
		for (uint32_t n = 0; n < kRounds; n++) {
			id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:onto(t, MTLLoadActionClear, MTLClearColorMake((n + 1) / 16.0, 0.5, 0.25, 1))];
			[e waitForFence:read beforeStages:MTLRenderStageFragment];
			[e updateFence:cleared afterStages:MTLRenderStageFragment];
			[e endEncoding];
			e = [b renderCommandEncoderWithDescriptor:onto(other, MTLLoadActionLoad, MTLClearColorMake(0, 0, 0, 0))];
			[e waitForFence:cleared beforeStages:MTLRenderStageFragment];
			[e setRenderPipelineState:late];
			[e setFragmentBuffer:args offset:0 atIndex:0], [e setFragmentBuffer:r offset:n * kWords * 4 atIndex:2];
			[e useResource:t usage:MTLResourceUsageRead stages:MTLRenderStageFragment];
			[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
			[e updateFence:read afterStages:MTLRenderStageFragment];
			[e endEncoding];
		}
		NSString *why = run(b);
		for (uint32_t k = 0; k < kRounds * kWords && !why; k++)
			if (((const uint32_t *)r.contents)[k] != (k / kWords + 1) * 64)
				why = [NSString stringWithFormat:@"pass %u read %u, not %u", k / kWords, ((const uint32_t *)r.contents)[k], (k / kWords + 1) * 64];
		result(name, why);
	}

	name = @"fence: a heap's memory used by one buffer after another";
	if (wanted(name)) {
		MTLHeapDescriptor *d = [MTLHeapDescriptor new];
		d.size = 1 << 20, d.storageMode = MTLStorageModePrivate, d.hazardTrackingMode = MTLHazardTrackingModeUntracked;
		id<MTLHeap> heap = [gDevice newHeapWithDescriptor:d];
		id<MTLBuffer> r = shared(kRounds * kWords);
		id<MTLFence> made = [gDevice newFence], taken = [gDevice newFence];
		id<MTLCommandBuffer> b = [gQueue commandBuffer];
		NSString *why = heap ? nil : @"no heap";
		for (uint32_t n = 0; n < kRounds && !why; n++) {
			id<MTLBuffer> x = [heap newBufferWithLength:kWords * 4 options:MTLResourceStorageModePrivate | MTLResourceHazardTrackingModeUntracked];
			if (!x)
				why = @"no buffer of the heap";
			encodeMake(kFragment, b, x, n * 100000, nil, taken, made);
			encodeTake(kFragment, b, x, r, n * kWords * 4, made, taken);
			[x makeAliasable];
		}
		why = run(b) ?: why;
		for (uint32_t n = 0; n < kRounds && !why; n++)
			if ((why = took(kFragment, (uint32_t *)r.contents + n * kWords, n * 100000)))
				why = [NSString stringWithFormat:@"round %u: %@", n, why];
		result(name, why);
	}
}

// Arguments a kernel makes, each round's one instance or group more than the one before (what is read too early is valid too)
static void indirectCases(void)
{
	for (int where = 0; where < 2; where++)
		for (int dispatch = 0; dispatch < 2; dispatch++) {
			NSString *name = [NSString stringWithFormat:@"fence: the arguments of indirect %s from a kernel, %s buffer", dispatch ? "dispatches" : "draws",
			                                            where ? "private" : "shared"];
			if (!wanted(name))
				continue;
			const uint32_t first[4] = { dispatch ? 1 : 4, 1, dispatch ? 1 : 0, 0 };
			id<MTLBuffer> start = shared(4), args = where ? private(4) : shared(4), r = shared(kRounds * kWords), x = shared(kWords);
			memcpy(start.contents, first, 16);
			memset(r.contents, 0, r.length), memset(x.contents, 0xff, x.length);
			id<MTLFence> fence = [gDevice newFence];
			// (done before anything reads them: what the memory held first could be any count)
			id<MTLCommandBuffer> b = [gQueue commandBuffer];
			id<MTLBlitCommandEncoder> blit = [b blitCommandEncoder];
			[blit copyFromBuffer:start sourceOffset:0 toBuffer:args destinationOffset:0 size:16];
			[blit endEncoding];
			NSString *why = run(b);
			if (why) {
				result(name, why);
				continue;
			}
			b = [gQueue commandBuffer];
			for (uint32_t n = 0; n < kRounds; n++) {
				const uint32_t want[4] = { dispatch ? n + 1 : 4, dispatch ? 1 : n + 1, dispatch ? 1 : 0, 0 };
				id<MTLComputeCommandEncoder> e = [b computeCommandEncoder];
				[e waitForFence:fence];
				[e setComputePipelineState:gMakeWords];
				[e setBytes:want length:16 atIndex:0];
				[e setBuffer:args offset:0 atIndex:1];
				[e dispatchThreads:MTLSizeMake(4, 1, 1) threadsPerThreadgroup:MTLSizeMake(4, 1, 1)];
				[e updateFence:fence];
				[e endEncoding];
				if (dispatch) {
					e = [b computeCommandEncoder];
					[e waitForFence:fence];
					[e setComputePipelineState:gTake];
					[e setBuffer:x offset:0 atIndex:1], [e setBuffer:r offset:n * kWords * 4 atIndex:2];
					[e dispatchThreadgroupsWithIndirectBuffer:args indirectBufferOffset:0 threadsPerThreadgroup:MTLSizeMake(64, 1, 1)];
					[e updateFence:fence];
					[e endEncoding];
				} else {
					id<MTLTexture> t = target(MTLPixelFormatRGBA8Unorm, 1);
					id<MTLRenderCommandEncoder> d = [b renderCommandEncoderWithDescriptor:onto(t, MTLLoadActionClear, MTLClearColorMake(0, 0, 0, 0))];
					[d waitForFence:fence beforeStages:MTLRenderStageVertex];
					[d setRenderPipelineState:gCells];
					[d setVertexBuffer:x offset:0 atIndex:1];
					[d drawPrimitives:MTLPrimitiveTypeTriangleStrip indirectBuffer:args indirectBufferOffset:0];
					[d updateFence:fence afterStages:kBoth];
					[d endEncoding];
					picture(b, t, r, n * kWords * 4, 4, fence);
				}
			}
			why = run(b);
			for (uint32_t n = 0; n < kRounds && !why; n++)
				for (uint32_t k = 0; k < kWords && !why; k++) {
					const uint32_t want = (dispatch ? k / 64 : cellOf(k)) <= n ? ~0u : 0, got = ((const uint32_t *)r.contents)[n * kWords + k];
					if (got != want)
						why = [NSString stringWithFormat:@"round %u: word %u is %08x, not %08x", n, k, got, want];
				}
			result(name, why);
		}
}

static void idleFenceCases(void)
{
	NSString *name = @"fence: waits for fences nothing updated, updates nothing waits for, empty encoders";
	if (!wanted(name))
		return;
	id<MTLFence> never = [gDevice newFence], later = [gDevice newFence], self = [gDevice newFence];
	never.label = @"never";
	NSString *why = !never || never.device != gDevice || ![never.label isEqualToString:@"never"] ? @"no fence, or not of this device" : nil;
	id<MTLBuffer> x = private(kWords), r = shared(kWords);
	NSMutableArray *all = [NSMutableArray array];
	for (int n = 0; n < 3; n++) {
		id<MTLCommandBuffer> b = [gQueue commandBuffer];
		id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:onto(target(MTLPixelFormatRGBA8Unorm, 1), MTLLoadActionClear, MTLClearColorMake(1, 0, 0, 1))];
		[e waitForFence:never beforeStages:MTLRenderStageVertex], [e waitForFence:later beforeStages:MTLRenderStageFragment];
		[e waitForFence:self beforeStages:kBoth];
		[e updateFence:self afterStages:kBoth], [e updateFence:self afterStages:MTLRenderStageVertex];   // (waited for and updated by one encoder)
		[e endEncoding];
		id<MTLComputeCommandEncoder> c = [b computeCommandEncoder];
		[c waitForFence:never], [c waitForFence:self], [c updateFence:self];
		[c endEncoding];
		if ([gDevice supportsRaytracing]) {
			id<MTLAccelerationStructureCommandEncoder> a = [b accelerationStructureCommandEncoder];
			[a waitForFence:never], [a updateFence:self];
			[a endEncoding];
		}
		encodeMake(kFragment, b, x, 300000, nil, later, self);
		encodeTake(kFragment, b, x, r, 0, self, self);
		id<MTLBlitCommandEncoder> l = [b blitCommandEncoder];
		[l waitForFence:never], [l updateFence:later];   // (waited for by the encoders before it, not updated then)
		[l endEncoding];
		[b commit];
		[all addObject:b];
	}
	NSString *failed = finish(all);
	result(name, why ?: failed ?: took(kFragment, r.contents, 300000));
}

// ---- parallel render encoders

enum { kDraws = 384, kTextures = 16 };
static id<MTLRenderPipelineState> gOpaque[2], gBlended[2], gWithDepth;   // [1]: 4 samples
static id<MTLTexture> gWhite[kTextures];
static id<MTLBuffer> gDrawBuffer;   // the draws of a list, 256 bytes apart
static id<MTLDepthStencilState> gLess;

static uint32_t gRandom = 1;
static uint32_t rnd(uint32_t below) { gRandom = gRandom * 1664525u + 1013904223u; return (gRandom >> 8) % below; }

static void makeDraws(D *d)
{
	for (int k = 0; k < kDraws; k++) {
		const uint32_t x = rnd(48), y = rnd(48);
		d[k] = (D) { { x, y, x + 4 + rnd(12), y + 4 + rnd(12) }, { rnd(256) / 255.f, rnd(256) / 255.f, rnd(256) / 255.f, 1 }, (1 + rnd(8)) / 16.f };
		memcpy((char *)gDrawBuffer.contents + 256 * k, &d[k], sizeof(D));
	}
}

// Draws [from, to) of the list with all the state they need, half of the data as bytes, half from a buffer
static void encodeDraws(id<MTLRenderCommandEncoder> e, const D *d, int from, int to, id<MTLRenderPipelineState> state, BOOL depth)
{
	[e setRenderPipelineState:state];
	if (depth)
		[e setDepthStencilState:gLess];
	for (int k = from; k < to; k++) {
		if (k & 1) {
			[e setVertexBytes:&d[k] length:sizeof(D) atIndex:0], [e setFragmentBytes:&d[k] length:sizeof(D) atIndex:0];
		} else {
			[e setVertexBuffer:gDrawBuffer offset:256 * k atIndex:0], [e setFragmentBuffer:gDrawBuffer offset:256 * k atIndex:0];
		}
		[e setFragmentTexture:gWhite[k % kTextures] atIndex:0];
		[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
	}
}

// The encoders, one after another in a shuffled order, taken by up to 8 threads
typedef struct { __unsafe_unretained NSArray *encoders; const D *d; int *order, count; __unsafe_unretained id<MTLRenderPipelineState> state; BOOL depth; atomic_int next; } Work;
static void *worker(void *arg)
{
	Work *w = arg;
	for (int i; (i = atomic_fetch_add(&w->next, 1)) < w->count;)
		@autoreleasepool {
			const int k = w->order[i];
			id<MTLRenderCommandEncoder> e = w->encoders[k];
			encodeDraws(e, w->d, kDraws * k / w->count, kDraws * (k + 1) / w->count, w->state, w->depth);
			[e endEncoding];
		}
	return NULL;
}

// The list by `count` encoders of one parallel encoder; NO: there is none
static BOOL encodeParallel(id<MTLParallelRenderCommandEncoder> p, int count, const D *d, id<MTLRenderPipelineState> state, BOOL depth)
{
	NSMutableArray *encoders = [NSMutableArray array];
	int order[64];
	for (int k = 0; k < count; k++) {
		id<MTLRenderCommandEncoder> e = [p renderCommandEncoder];
		if (!e)
			return NO;
		[encoders addObject:e];
		const int j = (int)rnd((uint32_t)k + 1);
		order[k] = order[j], order[j] = k;
	}
	Work w = { encoders, d, order, count, state, depth };
	pthread_t threads[8];
	const int n = MIN(count, 8);
	for (int t = 0; t < n; t++)
		if (pthread_create(&threads[t], NULL, worker, &w))
			abort();
	for (int t = 0; t < n; t++)
		pthread_join(threads[t], NULL);
	return YES;
}

static uint32_t bytesOf(const float c[4])
{
	uint32_t v = 0;
	for (int k = 0; k < 4; k++)
		v |= (uint32_t)(c[k] * 255 + 0.5f) << 8 * k;
	return v;
}

// The picture of the list over blue, each pixel its last draw's or, by depth, that of the first of the nearest
static NSString *painted(const uint32_t *got, const D *d, BOOL depth)
{
	for (int at = 0; at < kWords; at++) {
		const int x = at % kSize, y = at / kSize;
		uint32_t want = 0xffff0000u;
		float z = 1;
		for (int k = 0; k < kDraws; k++)
			if (x >= d[k].rect[0] && x < d[k].rect[2] && y >= d[k].rect[1] && y < d[k].rect[3] && (!depth || d[k].z < z))
				want = bytesOf(d[k].colour), z = d[k].z;
		if (got[at] != want)
			return [NSString stringWithFormat:@"pixel %d, %d is %08x, not %08x", x, y, got[at], want];
	}
	return nil;
}
static NSString *all(const uint32_t *got, uint32_t want, const char *what)
{
	for (int at = 0; at < kWords; at++)
		if (got[at] != want)
			return [NSString stringWithFormat:@"%s: pixel %d, %d is %08x, not %08x", what, at % kSize, at / kSize, got[at], want];
	return nil;
}
static const MTLClearColor kBlue = { 0, 0, 1, 1 };
static NSString *const kNone = @"no parallel render encoder";

static void orderCases(void)
{
	static const int counts[] = { 1, 2, 8, 64 };
	enum { kRepeats = 24 };
	for (int c = 0; c < 4; c++)
		for (int mode = 0; mode < 3; mode++) {   // opaque, by depth, blended
			NSString *name = [NSString stringWithFormat:@"parallel: %d encoder%s, %s, %d times", counts[c], counts[c] > 1 ? "s" : "",
			                                            mode == 2 ? "blended draws" : mode ? "draws by depth" : "opaque draws", kRepeats];
			if (!wanted(name))
				continue;
			NSString *why = nil;
			for (int n = 0; n < kRepeats && !why; n++)
				@autoreleasepool {
					D d[kDraws];
					makeDraws(d);
					id<MTLRenderPipelineState> state = mode == 2 ? gBlended[0] : mode ? gWithDepth : gOpaque[0];
					if (mode == 2)
						for (int k = 0; k < kDraws; k++) {
							d[k].colour[3] = (1 + rnd(254)) / 255.f;
							memcpy((char *)gDrawBuffer.contents + 256 * k, &d[k], sizeof(D));
						}
					id<MTLTexture> t = target(MTLPixelFormatRGBA8Unorm, 1), plain = target(MTLPixelFormatRGBA8Unorm, 1);
					id<MTLBuffer> r = shared(2 * kWords);
					id<MTLCommandBuffer> b = [gQueue commandBuffer];
					MTLRenderPassDescriptor *pass = onto(t, MTLLoadActionClear, kBlue);
					if (mode == 1) {
						pass.depthAttachment.texture = target(MTLPixelFormatDepth32Float, 1);
						pass.depthAttachment.loadAction = MTLLoadActionClear, pass.depthAttachment.clearDepth = 1;
					}
					id<MTLParallelRenderCommandEncoder> p = [b parallelRenderCommandEncoderWithDescriptor:pass];
					if (!encodeParallel(p, counts[c], d, state, mode == 1))
						why = kNone;
					[p endEncoding];
					picture(b, t, r, 0, 4, nil);
					if (mode == 2) {   // the same draws of one encoder: the card's own rounding
						id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:onto(plain, MTLLoadActionClear, kBlue)];
						encodeDraws(e, d, 0, kDraws, state, NO);
						[e endEncoding];
						picture(b, plain, r, kWords * 4, 4, nil);
					}
					NSString *failed = run(b);
					const uint32_t *got = r.contents;
					why = why ?: failed ?: mode < 2 ? painted(got, d, mode == 1) : nil;
					for (int at = 0; at < kWords && mode == 2 && !why; at++)
						if (got[at] != got[kWords + at])
							why = [NSString stringWithFormat:@"pixel %d, %d is %08x, %08x by one encoder", at % kSize, at / kSize, got[at], got[kWords + at]];
					if (why)
						why = [NSString stringWithFormat:@"time %d: %@", n, why];
				}
			result(name, why);
		}
}

typedef struct { __unsafe_unretained id<MTLCommandBuffer> b; __unsafe_unretained id<MTLTexture> t; const D *d; BOOL none; } Whole;
static void *whole(void *arg)
{
	Whole *w = arg;
	@autoreleasepool {
		id<MTLParallelRenderCommandEncoder> p = [w->b parallelRenderCommandEncoderWithDescriptor:onto(w->t, MTLLoadActionClear, kBlue)];
		NSMutableArray *encoders = [NSMutableArray array];
		for (int k = 0; k < 4; k++)
			if (p)
				[encoders addObject:[p renderCommandEncoder]];
		int order[4] = { 2, 0, 3, 1 };
		Work work = { encoders, w->d, order, (int)encoders.count, gOpaque[0], NO };
		pthread_t threads[4];
		for (int t = 0; t < 4; t++)
			if (pthread_create(&threads[t], NULL, worker, &work))
				abort();
		for (int t = 0; t < 4; t++)
			pthread_join(threads[t], NULL);
		[p endEncoding];
		w->none = !p;
	}
	return NULL;
}

static void passCases(void)
{
	NSString *name = @"parallel: 4 command buffers at once, 4 encoders each, on 16 threads";
	if (wanted(name)) {
		NSString *why = nil;
		for (int n = 0; n < 12 && !why; n++)
			@autoreleasepool {
				D d[kDraws];
				makeDraws(d);
				NSMutableArray<id<MTLCommandBuffer>> *buffers = [NSMutableArray array];
				NSMutableArray<id<MTLTexture>> *textures = [NSMutableArray array];
				Whole w[4];
				pthread_t threads[4];
				id<MTLBuffer> r = shared(4 * kWords);
				for (int k = 0; k < 4; k++) {
					[buffers addObject:[gQueue commandBuffer]], [textures addObject:target(MTLPixelFormatRGBA8Unorm, 1)];
					w[k] = (Whole) { buffers[k], textures[k], d };
					if (pthread_create(&threads[k], NULL, whole, &w[k]))
						abort();
				}
				for (int k = 0; k < 4; k++) {
					pthread_join(threads[k], NULL);
					why = w[k].none ? kNone : why;
					picture(buffers[k], textures[k], r, k * kWords * 4, 4, nil);
					[buffers[k] commit];
				}
				NSString *failed = finish(buffers);
				why = why ?: failed;
				for (int k = 0; k < 4 && !why; k++)
					why = painted((uint32_t *)r.contents + k * kWords, d, NO);
			}
		result(name, why);
	}

	// Without draws: the load action once, with no encoder and with some that draw nothing
	for (int count = 0; count < 9; count += 8)
		for (int load = 0; load < 2; load++) {
			name = [NSString stringWithFormat:@"parallel: %d encoders without draws, %s", count, load ? "loaded" : "cleared"];
			if (!wanted(name))
				continue;
			id<MTLTexture> t = target(MTLPixelFormatRGBA8Unorm, 1), half = target(MTLPixelFormatRGBA16Float, 1);
			id<MTLBuffer> r = shared(3 * kWords);
			id<MTLCommandBuffer> b = [gQueue commandBuffer];
			[[b renderCommandEncoderWithDescriptor:onto(t, MTLLoadActionClear, MTLClearColorMake(0, 1, 0, 1))] endEncoding];
			[[b renderCommandEncoderWithDescriptor:onto(half, MTLLoadActionClear, MTLClearColorMake(2, 0.5, 0.25, 1))] endEncoding];
			NSString *why = nil;
			for (int k = 0; k < 2; k++) {   // (the second's clear is not a 32-bit pattern: a draw's)
				id<MTLParallelRenderCommandEncoder> p =
				    [b parallelRenderCommandEncoderWithDescriptor:onto(k ? half : t, load ? MTLLoadActionLoad : MTLLoadActionClear, k ? MTLClearColorMake(0.5, 0.25, 0.125, 1) : kBlue)];
				why = p ? why : kNone;
				for (int e = 0; e < count; e++)
					[[p renderCommandEncoder] endEncoding];
				[p endEncoding];
			}
			picture(b, t, r, 0, 4, nil), picture(b, half, r, kWords * 4, 8, nil);
			NSString *failed = run(b);
			const uint32_t low = load ? 0x38004000u : 0x34003800u, high = load ? 0x3c003400u : 0x3c003000u;   // halves
			why = why ?: failed ?: all(r.contents, load ? 0xff00ff00u : 0xffff0000u, "RGBA8");
			for (int at = 0; at < 2 * kWords && !why; at++)
				if (((const uint32_t *)r.contents)[kWords + at] != (at & 1 ? high : low))
					why = [NSString stringWithFormat:@"RGBA16Float: word %d is %08x", at, ((const uint32_t *)r.contents)[kWords + at]];
			result(name, why);
		}

	// 4 samples: resolved once, by the store action set late on the parallel encoder; set on one of its encoders it means nothing
	for (int count = 0; count < 9; count += 4) {
		name = [NSString stringWithFormat:@"parallel: 4 samples, %d encoders, the resolve set on the parallel encoder", count];
		if (!wanted(name))
			continue;
		D d[kDraws];
		makeDraws(d);
		id<MTLTexture> ms = target(MTLPixelFormatRGBA8Unorm, 4), t = target(MTLPixelFormatRGBA8Unorm, 1), again = target(MTLPixelFormatRGBA8Unorm, 1);
		id<MTLBuffer> r = shared(2 * kWords);
		id<MTLCommandBuffer> b = [gQueue commandBuffer];
		MTLRenderPassDescriptor *pass = onto(ms, MTLLoadActionClear, kBlue);
		pass.colorAttachments[0].resolveTexture = t, pass.colorAttachments[0].storeAction = MTLStoreActionUnknown;
		id<MTLParallelRenderCommandEncoder> p = [b parallelRenderCommandEncoderWithDescriptor:pass];
		NSString *why = !p || !encodeParallel(p, count, d, gOpaque[1], NO) ? kNone : nil;
		[p setColorStoreAction:MTLStoreActionStoreAndMultisampleResolve atIndex:0];
		[p endEncoding];
		// and what was stored, loaded by a second one without encoders and resolved again
		pass = onto(ms, MTLLoadActionLoad, kBlue);
		pass.colorAttachments[0].resolveTexture = again, pass.colorAttachments[0].storeAction = MTLStoreActionMultisampleResolve;
		[[b parallelRenderCommandEncoderWithDescriptor:pass] endEncoding];
		picture(b, t, r, 0, 4, nil), picture(b, again, r, kWords * 4, 4, nil);
		NSString *failed = run(b);
		why = why ?: failed;
		for (int k = 0; k < 2 && !why; k++)
			why = count ? painted((uint32_t *)r.contents + k * kWords, d, NO) : all((uint32_t *)r.contents + k * kWords, 0xffff0000u, "resolved");
		result(name, why);
	}

	// Depth of 4 samples: resolved once behind both encoders' draws, though the first encoder's own store action says not to
	name = @"parallel: 4 samples, the depth resolved behind two encoders";
	if (wanted(name)) {
		id<MTLRenderPipelineState> state = pipeline(@"rectangle", @"painted", ^(MTLRenderPipelineDescriptor *d) {
			d.rasterSampleCount = 4, d.depthAttachmentPixelFormat = MTLPixelFormatDepth32Float; });
		id<MTLTexture> t = target(MTLPixelFormatDepth32Float, 1);
		id<MTLBuffer> r = shared(kWords);
		id<MTLCommandBuffer> b = [gQueue commandBuffer];
		MTLRenderPassDescriptor *pass = onto(target(MTLPixelFormatRGBA8Unorm, 4), MTLLoadActionClear, kBlue);
		pass.depthAttachment.texture = target(MTLPixelFormatDepth32Float, 4), pass.depthAttachment.resolveTexture = t;
		pass.depthAttachment.loadAction = MTLLoadActionClear, pass.depthAttachment.clearDepth = 1;
		pass.depthAttachment.storeAction = MTLStoreActionUnknown;
		id<MTLParallelRenderCommandEncoder> p = [b parallelRenderCommandEncoderWithDescriptor:pass];
		for (int k = 0; k < 2; k++) {
			const D d = { { 32 * (float)k, 0, 32 + 32 * (float)k, 64 }, { 1, 1, 1, 1 }, k ? 0.25f : 0.5f };
			id<MTLRenderCommandEncoder> e = [p renderCommandEncoder];
			[e setRenderPipelineState:state], [e setDepthStencilState:gLess];
			[e setVertexBytes:&d length:sizeof d atIndex:0], [e setFragmentBytes:&d length:sizeof d atIndex:0];
			[e setFragmentTexture:gWhite[0] atIndex:0];
			[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
			if (!k)
				[e setDepthStoreAction:MTLStoreActionDontCare];
			[e endEncoding];
		}
		[p setDepthStoreAction:MTLStoreActionMultisampleResolve];
		[p endEncoding];
		picture(b, t, r, 0, 4, nil);
		NSString *why = !p || !state ? kNone : run(b);
		for (int k = 0; k < kWords && !why; k++)
			if (((const float *)r.contents)[k] != (k % kSize < 32 ? 0.5f : 0.25f))
				why = [NSString stringWithFormat:@"pixel %d, %d is %g deep", k % kSize, k / kSize, ((const float *)r.contents)[k]];
		result(name, why);
	}

	name = @"parallel: an encoder starts without the state of the one before it";
	if (wanted(name)) {
		id<MTLTexture> t = target(MTLPixelFormatRGBA8Unorm, 1);
		id<MTLBuffer> r = shared(kWords);
		id<MTLCommandBuffer> b = [gQueue commandBuffer];
		MTLRenderPassDescriptor *pass = onto(t, MTLLoadActionClear, kBlue);
		pass.depthAttachment.texture = target(MTLPixelFormatDepth32Float, 1);
		pass.depthAttachment.loadAction = MTLLoadActionClear, pass.depthAttachment.clearDepth = 0;   // (nothing passes gLess)
		id<MTLParallelRenderCommandEncoder> p = [b parallelRenderCommandEncoderWithDescriptor:pass];
		id<MTLRenderCommandEncoder> one = [p renderCommandEncoder], other = [p renderCommandEncoder];
		const D red = { { 0, 0, 64, 64 }, { 1, 0, 0, 1 }, 0.5f }, green = { { 0, 0, 64, 64 }, { 0, 1, 0, 1 }, 0.5f };
		[one setRenderPipelineState:gWithDepth], [one setDepthStencilState:gLess];
		[one setViewport:(MTLViewport) { 8, 8, 16, 16, 0, 1 }], [one setScissorRect:(MTLScissorRect) { 8, 8, 4, 4 }];
		[one setVertexBytes:&red length:sizeof red atIndex:0], [one setFragmentBytes:&red length:sizeof red atIndex:0];
		[one setFragmentTexture:gWhite[0] atIndex:0];
		[one drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
		[other setRenderPipelineState:gWithDepth];
		[other setVertexBytes:&green length:sizeof green atIndex:0], [other setFragmentBytes:&green length:sizeof green atIndex:0];
		[other setFragmentTexture:gWhite[1] atIndex:0];
		[other drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
		[other endEncoding], [one endEncoding];
		[p endEncoding];
		picture(b, t, r, 0, 4, nil);
		NSString *failed = run(b);
		result(name, !p ? kNone : failed ?: all(r.contents, 0xff00ff00u, "the second encoder's"));
	}

	name = @"parallel: its encoders wait for fences and update them";
	if (wanted(name)) {
		id<MTLBuffer> x = private(kWords), y = private(kWords), r = shared(kRounds * kWords);
		id<MTLFence> made = [gDevice newFence], passed = [gDevice newFence], taken = [gDevice newFence];
		id<MTLCommandBuffer> b = [gQueue commandBuffer];
		NSString *why = nil;
		for (uint32_t n = 0; n < kRounds; n++) {
			encodeMake(kFragment, b, x, n * 100000, nil, taken, made);
			id<MTLParallelRenderCommandEncoder> p =
			    [b parallelRenderCommandEncoderWithDescriptor:onto(target(MTLPixelFormatRGBA8Unorm, 1), MTLLoadActionClear, kBlue)];
			why = p ? why : kNone;
			id<MTLRenderCommandEncoder> idle = [p renderCommandEncoder], e = [p renderCommandEncoder];
			[e waitForFence:made beforeStages:MTLRenderStageFragment];
			[e setRenderPipelineState:gTakePixels];
			[e setFragmentBuffer:x offset:0 atIndex:1], [e setFragmentBuffer:y offset:0 atIndex:2];
			[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
			[e updateFence:passed afterStages:MTLRenderStageFragment];
			[e endEncoding], [idle endEncoding];
			[p endEncoding];
			encodeTake(kFragment, b, y, r, n * kWords * 4, passed, taken);
		}
		NSString *failed = run(b);
		why = why ?: failed;
		for (uint32_t n = 0; n < kRounds && !why; n++)
			if ((why = took(kFragment, (uint32_t *)r.contents + n * kWords, n * 100000)))
				why = [NSString stringWithFormat:@"round %u: %@", n, why];
		result(name, why);
	}

	// Its parts and the command buffer keep each other while encoding: neither may stay
	for (int commit = 0; commit < 2; commit++) {
		name = commit ? @"parallel: the command buffer goes once it has run" : @"parallel: the command buffer goes if never committed";
		if (!wanted(name))
			continue;
		NSString *why = nil;
		__weak id<MTLCommandBuffer> left = nil;
		@autoreleasepool {
			D d[kDraws];
			makeDraws(d);
			id<MTLCommandBuffer> b = [gQueue commandBuffer];
			id<MTLParallelRenderCommandEncoder> p = [b parallelRenderCommandEncoderWithDescriptor:onto(target(MTLPixelFormatRGBA8Unorm, 1), commit ? MTLLoadActionClear : MTLLoadActionDontCare, kBlue)];
			why = encodeParallel(p, 4, d, gOpaque[0], NO) ? nil : kNone;
			[p endEncoding];
			left = b;
			if (commit)
				why = run(b) ?: why;
		}
		for (int k = 0; k < 200 && left && !why; k++)
			usleep(10000);
		result(name, why ?: left ? @"still there after 2 s" : nil);
	}

}

static void refusedCase(void)
{
	NSString *name = @"parallel: refused: ended before one of its encoders, asked for one after its end";
	if (wanted(name)) {   // (Metal stops a program that does the first; here its command buffer fails)
		id<MTLCommandBuffer> b = [gQueue commandBuffer];
		id<MTLParallelRenderCommandEncoder> p = [b parallelRenderCommandEncoderWithDescriptor:onto(target(MTLPixelFormatRGBA8Unorm, 1), MTLLoadActionClear, kBlue)];
		id<MTLRenderCommandEncoder> open = [p renderCommandEncoder];
		[p endEncoding];
		const BOOL more = [p renderCommandEncoder] != nil;
		NSString *failed = run(b);
		[open endEncoding];
		result(name, !p ? kNone : more ? @"an encoder after the end" : failed ? nil : @"the command buffer completed");
	}
}

// What a pass has beside its draws: timestamps at its ends, samples counted by each encoder, commands of an indirect command buffer
// An indirect command buffer of two quads that a kernel encodes, done when this returns; the encoder's pipeline and buffers
static id<MTLIndirectCommandBuffer> encodedQuads(void)
{
	NSError *error = nil;
	MTLIndirectCommandBufferDescriptor *i = [MTLIndirectCommandBufferDescriptor new];
	i.commandTypes = MTLIndirectCommandTypeDraw, i.inheritBuffers = YES, i.inheritPipelineState = YES;
	id<MTLIndirectCommandBuffer> commands = [gDevice newIndirectCommandBufferWithDescriptor:i maxCommandCount:2 options:0];
	id<MTLFunction> f = [gLibrary newFunctionWithName:@"encode_quads"];
	id<MTLComputePipelineState> k = [gDevice newComputePipelineStateWithFunction:f error:&error];
	id<MTLArgumentEncoder> a = [f newArgumentEncoderWithBufferIndex:0];
	id<MTLBuffer> memory = [gDevice newBufferWithLength:a.encodedLength options:MTLResourceStorageModeShared];
	[a setArgumentBuffer:memory offset:0];
	[a setIndirectCommandBuffer:commands atIndex:0];
	id<MTLCommandBuffer> b = [gQueue commandBuffer];
	id<MTLComputeCommandEncoder> e = [b computeCommandEncoder];
	[e setComputePipelineState:k];
	[e setBuffer:memory offset:0 atIndex:0];
	[e useResource:commands usage:MTLResourceUsageWrite];
	[e dispatchThreads:MTLSizeMake(2, 1, 1) threadsPerThreadgroup:MTLSizeMake(2, 1, 1)];
	[e endEncoding];
	return k && !run(b) ? commands : nil;
}

static void extraCases(void)
{
	NSString *name = @"parallel: timestamps at the pass's ends";
	if (wanted(name)) {
		id<MTLCounterSet> clock = nil;
		for (id<MTLCounterSet> set in gDevice.counterSets)
			clock = [set.name isEqual:MTLCommonCounterSetTimestamp] ? set : clock;
		MTLCounterSampleBufferDescriptor *c = [MTLCounterSampleBufferDescriptor new];
		c.counterSet = clock, c.sampleCount = 4, c.storageMode = MTLStorageModeShared;
		id<MTLCounterSampleBuffer> samples = clock ? [gDevice newCounterSampleBufferWithDescriptor:c error:nil] : nil;
		id<MTLCommandBuffer> b = [gQueue commandBuffer];
		MTLRenderPassDescriptor *pass = onto(target(MTLPixelFormatRGBA8Unorm, 1), MTLLoadActionClear, kBlue);
		pass.sampleBufferAttachments[0].sampleBuffer = samples;
		pass.sampleBufferAttachments[0].startOfVertexSampleIndex = 0, pass.sampleBufferAttachments[0].endOfVertexSampleIndex = 1;
		pass.sampleBufferAttachments[0].startOfFragmentSampleIndex = 2, pass.sampleBufferAttachments[0].endOfFragmentSampleIndex = 3;
		id<MTLParallelRenderCommandEncoder> p = [b parallelRenderCommandEncoderWithDescriptor:pass];
		const uint32_t seed = 3;
		for (int k = 0; k < 2; k++) {
			id<MTLRenderCommandEncoder> e = [p renderCommandEncoder];
			[e setRenderPipelineState:gMakePixels];
			[e setFragmentBytes:&seed length:4 atIndex:0];
			[e setFragmentBuffer:shared(kWords) offset:0 atIndex:1];
			[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
			[e endEncoding];
		}
		[p endEncoding];
		NSString *why = !p ? kNone : !samples ? @"no sample buffer" : run(b);
		NSData *data = why ? nil : [samples resolveCounterRange:NSMakeRange(0, 4)];
		const MTLCounterResultTimestamp *t = data.bytes;
		if (!why && data.length < 4 * sizeof *t)
			why = @"no samples";
		for (int k = 0; k < 4 && !why; k++)
			if (!t[k].timestamp || t[k].timestamp == MTLCounterErrorValue)
				why = [NSString stringWithFormat:@"sample %d was not taken", k];
		if (!why && (t[3].timestamp <= t[0].timestamp || t[3].timestamp <= t[2].timestamp || t[1].timestamp < t[0].timestamp))
			why = @"the end is not after the start";
		result(name, why);
	}

	name = @"parallel: samples counted by each encoder";
	if (wanted(name)) {
		id<MTLCommandBuffer> b = [gQueue commandBuffer];
		id<MTLBuffer> counts = shared(8);
		MTLRenderPassDescriptor *pass = onto(target(MTLPixelFormatRGBA8Unorm, 1), MTLLoadActionClear, kBlue);
		pass.visibilityResultBuffer = counts;
		id<MTLParallelRenderCommandEncoder> p = [b parallelRenderCommandEncoderWithDescriptor:pass];
		id<MTLRenderCommandEncoder> of[4];
		for (int k = 0; k < 4; k++)
			of[k] = [p renderCommandEncoder];
		for (int k = 3; k >= 0; k--) {
			const D d = { { 0, 0, 10 + k, 20 }, { 1, 1, 1, 1 }, 0.5f };
			[of[k] setRenderPipelineState:gOpaque[0]];
			[of[k] setVisibilityResultMode:MTLVisibilityResultModeCounting offset:8 * (NSUInteger)k];
			[of[k] setVertexBytes:&d length:sizeof d atIndex:0];
			[of[k] setFragmentBytes:&d length:sizeof d atIndex:0];
			[of[k] setFragmentTexture:gWhite[0] atIndex:0];
			for (int n = 0; n <= k; n++)
				[of[k] drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
			[of[k] endEncoding];
		}
		[p endEncoding];
		NSString *why = !p ? kNone : run(b);
		for (int k = 0; k < 4 && !why; k++)
			if (((uint64_t *)counts.contents)[k] != (uint64_t)((k + 1) * (10 + k) * 20))
				why = [NSString stringWithFormat:@"encoder %d counted %llu, not %d", k, ((uint64_t *)counts.contents)[k], (k + 1) * (10 + k) * 20];
		result(name, why);
	}

	for (int how = 0; how < 3; how++) {
		const BOOL changed = how == 1, encoded = how == 2;
		name = changed ? @"parallel: refused: an indirect command buffer changed before the commit" : encoded ? @"parallel: each encoder a command a kernel encoded"
		     : @"parallel: each encoder a command of an indirect command buffer";
		if (!wanted(name))
			continue;
		id<MTLRenderPipelineState> state = pipeline(@"rectangle", @"painted", ^(MTLRenderPipelineDescriptor *d) { d.supportIndirectCommandBuffers = YES; });
		MTLIndirectCommandBufferDescriptor *i = [MTLIndirectCommandBufferDescriptor new];
		i.commandTypes = MTLIndirectCommandTypeDraw, i.inheritBuffers = YES, i.inheritPipelineState = YES;
		id<MTLIndirectCommandBuffer> commands = [gDevice newIndirectCommandBufferWithDescriptor:i maxCommandCount:2 options:0];
		if (encoded)
			commands = encodedQuads();
		for (NSUInteger k = 0; k < 2 && !encoded; k++)
			[[commands indirectRenderCommandAtIndex:k] drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4 instanceCount:1 baseInstance:0];
		id<MTLCommandBuffer> b = [gQueue commandBuffer];
		id<MTLTexture> t = target(MTLPixelFormatRGBA8Unorm, 1);
		id<MTLBuffer> r = shared(kWords), at = shared(128);
		id<MTLParallelRenderCommandEncoder> p = [b parallelRenderCommandEncoderWithDescriptor:onto(t, MTLLoadActionClear, MTLClearColorMake(0, 0, 0, 0))];
		for (NSUInteger k = 0; k < 2; k++) {
			const D d = { { 8, 8, 40 - 16 * (float)k, 40 }, { k == 0, k == 1, 0, 1 }, 0.5f };   // (the second over the left half of the first)
			memcpy((uint8_t *)at.contents + 256 * k, &d, sizeof d);
			id<MTLRenderCommandEncoder> e = [p renderCommandEncoder];
			[e setRenderPipelineState:state];
			[e setVertexBuffer:at offset:256 * k atIndex:0];
			[e setFragmentBuffer:at offset:256 * k atIndex:0];
			[e setFragmentTexture:gWhite[0] atIndex:0];
			[e executeCommandsInBuffer:commands withRange:NSMakeRange(k, 1)];
			[e endEncoding];
		}
		[p endEncoding];
		picture(b, t, r, 0, 4, nil);
		if (changed)
			[[commands indirectRenderCommandAtIndex:1] reset];
		NSString *why = !p ? kNone : !commands ? @"no indirect command buffer" : run(b);
		if (changed) {
			result(name, !p || !commands ? why : why ? nil : @"the command buffer completed");
			continue;
		}
		for (int y = 0; y < kSize && !why; y++)
			for (int x = 0; x < kSize && !why; x++) {
				const BOOL in = y >= 8 && y < 40 && x >= 8 && x < 40;
				const uint32_t got = ((uint32_t *)r.contents)[y * kSize + x], want = !in ? 0 : x < 24 ? 0xff00ff00u : 0xff0000ffu;
				if (got != want)
					why = [NSString stringWithFormat:@"pixel %d, %d is %08x, not %08x", x, y, got, want];
			}
		result(name, why);
	}
}

int main(int argc, const char **argv)
{
	@autoreleasepool {
		NSError *error = nil;
		gOnly = argc > 1 ? argv[1] : NULL;
		gDevice = MTLCreateSystemDefaultDevice(), gQueue = [gDevice newCommandQueue];
		gLibrary = [gDevice newLibraryWithSource:kSource options:nil error:&error];
		if (!gLibrary) {
			printf("FAIL no library: %s\n1 of 1 cases wrong\n", error.localizedDescription.UTF8String);
			return 1;
		}
		gMake = kernelNamed(@"make"), gTake = kernelNamed(@"take"), gMakeWords = kernelNamed(@"make_words");
		gMakePixels = pipeline(@"cover", @"make_pixels", nil), gTakePixels = pipeline(@"cover", @"take_pixels", nil), gCells = pipeline(@"cells", @"cell", nil);
		for (int k = 0; k < 2; k++) {
			gOpaque[k] = pipeline(@"rectangle", @"painted", ^(MTLRenderPipelineDescriptor *d) { d.rasterSampleCount = k ? 4 : 1; });
			gBlended[k] = pipeline(@"rectangle", @"painted", ^(MTLRenderPipelineDescriptor *d) {
				d.rasterSampleCount = k ? 4 : 1;
				d.colorAttachments[0].blendingEnabled = YES;
				d.colorAttachments[0].sourceRGBBlendFactor = MTLBlendFactorSourceAlpha;
				d.colorAttachments[0].destinationRGBBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
			});
		}
		gWithDepth = pipeline(@"rectangle", @"painted", ^(MTLRenderPipelineDescriptor *d) { d.depthAttachmentPixelFormat = MTLPixelFormatDepth32Float; });
		MTLDepthStencilDescriptor *dd = [MTLDepthStencilDescriptor new];
		dd.depthCompareFunction = MTLCompareFunctionLess, dd.depthWriteEnabled = YES;
		gLess = [gDevice newDepthStencilStateWithDescriptor:dd];
		gDrawBuffer = [gDevice newBufferWithLength:256 * kDraws options:MTLResourceStorageModeShared];
		for (int k = 0; k < kTextures; k++) {
			gWhite[k] = [gDevice newTextureWithDescriptor:[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:4 height:4 mipmapped:NO]];
			uint32_t ones[16];
			memset(ones, 0xff, sizeof ones);
			[gWhite[k] replaceRegion:MTLRegionMake2D(0, 0, 4, 4) mipmapLevel:0 withBytes:ones bytesPerRow:16];
		}
		idleFenceCases();
		passCases();
		orderCases();
		pairCases();
		indirectCases();
		unseenCases();
		refusedCase();
		extraCases();
		printf("%d of %d cases wrong\n", gWrong, gCases);
	}
	return gWrong != 0;
}
