// fence-parallel-probe: MTLFence against the CPU's results.
//   Fences: untracked buffers written by one kind of encoder and read by another, over and over through the same bytes, the encoders in one
//   command buffer and in one each; what only a fence can tell the driver (a texture read through an argument buffer, memory of a heap used
//   again, a pass's clear); arguments of indirect draws and dispatches; waits for fences nothing updated.
// Every shader's index is below its buffer's size whatever it reads. An argument runs only the cases with it in their name. Exit 1 when a
// case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/fence-parallel-probe.m -o fence-parallel-probe
#import <Metal/Metal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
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
"  uint h = hard(at(p)) == 1; r[at(p)] = uint(a.t.read(min(uint2(p.xy) + h, uint2(63))).x * 1024); return 1; }\n";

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
		idleFenceCases();
		pairCases();
		indirectCases();
		unseenCases();
		printf("%d of %d cases wrong\n", gWrong, gCases);
	}
	return gWrong != 0;
}
