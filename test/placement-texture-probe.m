// placement-texture-probe: textures put at offsets of a placement heap, of every kind, in private and shared heaps. Each must lie in the heap
// (its memory changes there and nowhere past what heapTextureSizeAndAlign says), hold what is copied into every level and slice, show the
// same through a second one at the same place, and take draws and kernels; it keeps the heap alive, and what does not fit, is misaligned or
// of another storage mode gets nil. Prints one line a case; exit 1 when one is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/placement-texture-probe.m -o placement-texture-probe
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <stdio.h>

static NSString *const kSource = @"#include <metal_stdlib>\nusing namespace metal;\n"
"vertex float4 vtx(uint i [[vertex_id]]) { return float4(i == 1 ? 3 : -1, i == 2 ? 3 : -1, 0.25f, 1); }\n"
"fragment float4 paint(float4 p [[position]]) { return float4(fmod(p.x, 16.0f) / 16, fmod(p.y, 16.0f) / 16, 0.5f, 1); }\n"
"kernel void store(texture2d<float, access::write> t [[texture(0)]], uint2 at [[thread_position_in_grid]])\n"
"{ t.write(float4(float(at.x % 16) / 16, float(at.y % 16) / 16, 0.25f, 1), at); }\n"
"kernel void take(texture2d<float> t [[texture(0)]], device float4 *out [[buffer(0)]], uint2 at [[thread_position_in_grid]]) { out[at.y * t.get_width() + at.x] = t.read(at); }\n";

typedef struct { const char *name; MTLPixelFormat format; MTLTextureType type; NSUInteger w, h, d, levels, layers, block, bytes; MTLTextureUsage usage; } Kind;
enum { RT = MTLTextureUsageRenderTarget, RD = MTLTextureUsageShaderRead, WR = MTLTextureUsageShaderWrite };
static const Kind kKinds[] = {
	{ "RGBA8 target", MTLPixelFormatRGBA8Unorm, MTLTextureType2D, 300, 200, 1, 1, 1, 1, 4, RT | RD },
	{ "RGBA8 small", MTLPixelFormatRGBA8Unorm, MTLTextureType2D, 17, 9, 1, 1, 1, 1, 4, RD },
	{ "RGBA8 levels", MTLPixelFormatRGBA8Unorm, MTLTextureType2D, 256, 128, 1, 9, 1, 1, 4, RD | WR },
	{ "R8 storage", MTLPixelFormatR8Unorm, MTLTextureType2D, 333, 77, 1, 1, 1, 1, 1, RD | WR },
	{ "RGBA16F target", MTLPixelFormatRGBA16Float, MTLTextureType2D, 640, 360, 1, 1, 1, 1, 8, RT | RD | WR },
	{ "RGBA32F array", MTLPixelFormatRGBA32Float, MTLTextureType2DArray, 65, 33, 1, 1, 5, 1, 16, RD | WR },
	{ "RGBA8 array levels", MTLPixelFormatRGBA8Unorm, MTLTextureType2DArray, 64, 64, 1, 7, 3, 1, 4, RD },
	{ "RGBA8 cube", MTLPixelFormatRGBA8Unorm, MTLTextureTypeCube, 64, 64, 1, 7, 1, 1, 4, RT | RD },
	{ "RG16F volume", MTLPixelFormatRG16Float, MTLTextureType3D, 33, 17, 9, 1, 1, 1, 4, RD | WR },
	{ "BC1 levels", MTLPixelFormatBC1_RGBA, MTLTextureType2D, 256, 256, 1, 9, 1, 4, 8, RD },
	{ "BC7", MTLPixelFormatBC7_RGBAUnorm, MTLTextureType2D, 100, 60, 1, 1, 1, 4, 16, RD },
	{ "RGBA8 row", MTLPixelFormatRGBA8Unorm, MTLTextureType1D, 200, 1, 1, 1, 1, 1, 4, RD },
	{ "Depth32F", MTLPixelFormatDepth32Float, MTLTextureType2D, 300, 200, 1, 1, 1, 1, 4, RT | RD },
	{ "Depth32F array", MTLPixelFormatDepth32Float, MTLTextureType2DArray, 128, 128, 1, 1, 3, 1, 4, RT | RD },
};
enum { kCount = sizeof kKinds / sizeof *kKinds };

static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLLibrary> gLibrary;
static int gCases, gWrong;

static void check(BOOL ok, NSString *what) {
	gCases++, gWrong += !ok;
	printf("%s %s\n", ok ? "ok   " : "WRONG", what.UTF8String);
	fflush(stdout);
}

static BOOL finish(id<MTLCommandBuffer> cb) {
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[cb addCompletedHandler:^(id<MTLCommandBuffer> b) { (void)b; dispatch_semaphore_signal(done); }];
	[cb commit];
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)))
		printf("a command buffer did not complete in 10 s\n"), exit(1);
	if (cb.error)
		printf("a command buffer failed: %s\n", cb.error.localizedDescription.UTF8String);
	return cb.status == MTLCommandBufferStatusCompleted;
}

static MTLTextureDescriptor *describe(const Kind *k, MTLStorageMode storage) {
	MTLTextureDescriptor *d = [MTLTextureDescriptor new];
	d.pixelFormat = k->format, d.textureType = k->type, d.width = k->w, d.height = k->h, d.depth = k->d;
	d.mipmapLevelCount = k->levels, d.arrayLength = k->layers, d.usage = k->usage, d.storageMode = storage;
	d.hazardTrackingMode = MTLHazardTrackingModeTracked;
	return d;
}
static id<MTLHeap> heapOf(MTLStorageMode storage, NSUInteger size, MTLHeapType type) {
	MTLHeapDescriptor *d = [MTLHeapDescriptor new];
	d.type = type, d.size = size, d.storageMode = storage, d.hazardTrackingMode = MTLHazardTrackingModeTracked;
	return [gDevice newHeapWithDescriptor:d];
}
static id<MTLBuffer> shared(NSUInteger length) { return [gDevice newBufferWithLength:length options:MTLResourceStorageModeShared]; }

// Every level and slice of t, one after another, from b or into it; the bytes they take
static NSUInteger copy(id<MTLBlitCommandEncoder> e, const Kind *k, id<MTLTexture> t, id<MTLBuffer> b, BOOL in) {
	NSUInteger at = 0;
	const NSUInteger slices = k->layers * (k->type == MTLTextureTypeCube ? 6 : 1);
	for (NSUInteger l = 0; l < k->levels; l++)
		for (NSUInteger s = 0; s < slices; s++) {
			const NSUInteger w = MAX(k->w >> l, 1), h = MAX(k->h >> l, 1), row = (w + k->block - 1) / k->block * k->bytes, image = row * ((h + k->block - 1) / k->block);
			const MTLSize size = MTLSizeMake(w, h, k->d);
			if (e && in)
				[e copyFromBuffer:b sourceOffset:at sourceBytesPerRow:row sourceBytesPerImage:image sourceSize:size toTexture:t destinationSlice:s destinationLevel:l
				    destinationOrigin:MTLOriginMake(0, 0, 0)];
			else if (e)
				[e copyFromTexture:t sourceSlice:s sourceLevel:l sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:size toBuffer:b destinationOffset:at
				    destinationBytesPerRow:row destinationBytesPerImage:image];
			at += (image * k->d + 15) & ~15ul;
		}
	return at;
}
static void pattern(const Kind *k, id<MTLBuffer> b, uint32_t seed) {   // (depths and floats: numbers in [0, 1), kept as they are)
	const BOOL depth = k->format == MTLPixelFormatDepth32Float, f32 = depth || k->format == MTLPixelFormatRGBA32Float;
	const BOOL f16 = k->format == MTLPixelFormatRGBA16Float || k->format == MTLPixelFormatRG16Float;
	for (NSUInteger i = 0; i < b.length / 4; i++) {
		const uint32_t v = (uint32_t)(i * 7919 + seed) * 2654435761u;
		if (f32)
			((float *)b.contents)[i] = (v >> 8) / 16777216.0f;
		else
			((uint32_t *)b.contents)[i] = f16 ? (v & 0x1fff1fff) | 0x20002000 : v;
	}
}
static BOOL same(const Kind *k, id<MTLBuffer> a, id<MTLBuffer> b) {   // (the bytes between images are not theirs)
	NSUInteger at = 0;
	const NSUInteger slices = k->layers * (k->type == MTLTextureTypeCube ? 6 : 1);
	for (NSUInteger l = 0; l < k->levels; l++)
		for (NSUInteger s = 0; s < slices; s++) {
			const NSUInteger w = MAX(k->w >> l, 1), h = MAX(k->h >> l, 1);
			const NSUInteger bytes = (w + k->block - 1) / k->block * k->bytes * ((h + k->block - 1) / k->block) * k->d;
			if (memcmp((char *)a.contents + at, (char *)b.contents + at, bytes))
				return NO;
			at += (bytes + 15) & ~15ul;
		}
	return YES;
}

static void kind(const Kind *k, MTLStorageMode storage, NSUInteger heapSize, NSUInteger near) {
	NSString *name = [NSString stringWithFormat:@"%s, %s heap%s", k->name, storage == MTLStorageModePrivate ? "private" : "shared", heapSize > 256 << 20 ? " of 512 MiB" : ""];
	const MTLResourceOptions options = (MTLResourceOptions)storage << MTLResourceStorageModeShift;
	MTLTextureDescriptor *d = describe(k, storage);
	const MTLSizeAndAlign sa = [gDevice heapTextureSizeAndAlignWithDescriptor:d];
	if (!sa.size || !sa.align) {
		check(NO, [name stringByAppendingFormat:@": %lu bytes aligned to %lu", sa.size, sa.align]);
		return;
	}
	const NSUInteger at = (near + sa.align) / sa.align * sa.align, guard = 65536, from = (at - 1) / guard * guard, end = (at + sa.size + guard - 1) / guard * guard + guard;
	id<MTLHeap> heap = heapOf(storage, heapSize, MTLHeapTypePlacement);
	id<MTLTexture> t = [heap newTextureWithDescriptor:d offset:at], again = [heap newTextureWithDescriptor:d offset:at];
	id<MTLBuffer> around = [heap newBufferWithLength:end - from options:options offset:from];
	if (!t || !again || !around) {
		check(NO, [name stringByAppendingFormat:@": %lu bytes at %lu: %s", sa.size, at, !t ? "no texture" : !again ? "no second one" : "no buffer"]);
		return;
	}
	check(t.heap == heap && t.heapOffset == at && t.storageMode == storage, [name stringByAppendingString:@": heap, offset, storage"]);
	const NSUInteger bytes = copy(nil, k, nil, nil, NO);
	id<MTLBuffer> in = shared(bytes), out = shared(bytes), twice = shared(bytes), seen = shared(around.length);
	pattern(k, in, 1);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
	[e fillBuffer:around range:NSMakeRange(0, around.length) value:0x5a];
	copy(e, k, t, in, YES);
	copy(e, k, t, out, NO);
	copy(e, k, again, twice, NO);
	[e copyFromBuffer:around sourceOffset:0 toBuffer:seen destinationOffset:0 size:around.length];
	[e endEncoding];
	const BOOL done = finish(cb);
	check(done && same(k, in, out), [name stringByAppendingString:@": what was copied in comes back"]);
	check(done && same(k, in, twice), [name stringByAppendingString:@": and through a second one at its place"]);
	NSUInteger outside = 0, inside = 0;
	for (NSUInteger i = 0; i < seen.length; i++)
		if (((uint8_t *)seen.contents)[i] != 0x5a)
			(from + i >= at && from + i < at + sa.size) ? inside++ : outside++;
	check(done && !outside && inside > bytes / 2, [name stringByAppendingFormat:@": in the heap, %lu bytes changed there, %lu past its size", inside, outside]);
	// again, the memory overwritten through the buffer between: no copy or cache may keep the old
	BOOL ok = YES;
	for (uint32_t r = 2; r < 6 && ok; r++) {
		pattern(k, in, r);
		cb = [gQueue commandBuffer], e = [cb blitCommandEncoder];
		[e fillBuffer:around range:NSMakeRange(0, around.length) value:(uint8_t)r];
		copy(e, k, r % 2 ? t : again, in, YES);
		copy(e, k, r % 2 ? again : t, out, NO);
		[e endEncoding];
		ok = finish(cb) && same(k, in, out);
	}
	check(ok, [name stringByAppendingString:@": four times more, the memory overwritten between"]);
	if (storage == MTLStorageModeShared && k->type == MTLTextureType2D && k->block == 1) {   // the CPU's way in and out
		pattern(k, in, 9);
		const NSUInteger row = k->w * k->bytes;
		[t replaceRegion:MTLRegionMake2D(0, 0, k->w, k->h) mipmapLevel:0 withBytes:in.contents bytesPerRow:row];
		[again getBytes:out.contents bytesPerRow:row fromRegion:MTLRegionMake2D(0, 0, k->w, k->h) mipmapLevel:0];
		check(!memcmp(in.contents, out.contents, row * k->h), [name stringByAppendingString:@": the CPU writes one, reads the other"]);
	}
	// drawn or stored into, then read by a kernel through the other; the heap let go before it is run
	if (k->type != MTLTextureType2D || !(k->usage & (RT | WR)) || k->format == MTLPixelFormatDepth32Float)
		return;
	NSError *error = nil;
	const BOOL draw = k->usage & RT;
	id<MTLBuffer> read = shared(k->w * k->h * 16);
	@autoreleasepool {
		cb = [gQueue commandBuffer];
		if (draw) {
			MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
			rp.colorAttachments[0].texture = t, rp.colorAttachments[0].loadAction = MTLLoadActionClear, rp.colorAttachments[0].storeAction = MTLStoreActionStore;
			MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
			pd.vertexFunction = [gLibrary newFunctionWithName:@"vtx"], pd.fragmentFunction = [gLibrary newFunctionWithName:@"paint"];
			pd.colorAttachments[0].pixelFormat = k->format;
			id<MTLRenderCommandEncoder> re = [cb renderCommandEncoderWithDescriptor:rp];
			[re setRenderPipelineState:[gDevice newRenderPipelineStateWithDescriptor:pd error:&error]];
			[re drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
			[re endEncoding];
		}
		id<MTLComputeCommandEncoder> ce = [cb computeCommandEncoder];
		if (!draw) {
			[ce setComputePipelineState:[gDevice newComputePipelineStateWithFunction:[gLibrary newFunctionWithName:@"store"] error:&error]];
			[ce setTexture:t atIndex:0];
			[ce dispatchThreads:MTLSizeMake(k->w, k->h, 1) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
		}
		[ce setComputePipelineState:[gDevice newComputePipelineStateWithFunction:[gLibrary newFunctionWithName:@"take"] error:&error]];
		[ce setTexture:again atIndex:0];
		[ce setBuffer:read offset:0 atIndex:0];
		[ce dispatchThreads:MTLSizeMake(k->w, k->h, 1) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
		[ce endEncoding];
		t = again = nil, heap = nil, around = nil;
	}
	ok = finish(cb);
	const float *p = read.contents;
	NSUInteger bad = 0;
	for (NSUInteger y = 0; y < k->h; y++)
		for (NSUInteger x = 0; x < k->w; x++, p += 4)
			bad += fabsf(p[0] - (x % 16 + (draw ? 0.5f : 0)) / 16) > 0.003f || (k->bytes > 1 && fabsf(p[1] - (y % 16 + (draw ? 0.5f : 0)) / 16) > 0.003f);
	check(ok && !bad, [name stringByAppendingFormat:@": %s, read through the other, all let go before: %lu wrong", draw ? "drawn" : "stored", bad]);
}

// 4x samples and their depth in a heap, cleared and drawn, resolved into a texture there
static void multisampled(void) {
	MTLTextureDescriptor *c = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:300 height:200 mipmapped:NO];
	c.usage = RT | RD, c.storageMode = MTLStorageModePrivate, c.hazardTrackingMode = MTLHazardTrackingModeTracked;
	MTLTextureDescriptor *m = [c copy], *z = [c copy];
	m.textureType = z.textureType = MTLTextureType2DMultisample, m.sampleCount = z.sampleCount = 4, z.pixelFormat = MTLPixelFormatDepth32Float_Stencil8;
	NSUInteger at = 0, where[3];
	NSArray *all = @[ c, m, z ];
	for (int i = 0; i < 3; i++) {
		const MTLSizeAndAlign sa = [gDevice heapTextureSizeAndAlignWithDescriptor:all[i]];
		where[i] = at = sa.align ? (at + sa.align - 1) / sa.align * sa.align : at, at += sa.size;
	}
	id<MTLHeap> heap = heapOf(MTLStorageModePrivate, at, MTLHeapTypePlacement);
	id<MTLTexture> t[3];
	for (int i = 0; i < 3; i++)
		t[i] = [heap newTextureWithDescriptor:all[i] offset:where[i]];
	BOOL ok = t[0] && t[1] && t[2];
	NSUInteger bad = 0;
	if (ok) {
		MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
		rp.colorAttachments[0].texture = t[1], rp.colorAttachments[0].resolveTexture = t[0];
		rp.colorAttachments[0].loadAction = MTLLoadActionClear, rp.colorAttachments[0].storeAction = MTLStoreActionMultisampleResolve;
		rp.depthAttachment.texture = rp.stencilAttachment.texture = t[2];
		rp.depthAttachment.loadAction = MTLLoadActionClear, rp.depthAttachment.clearDepth = 0.5, rp.stencilAttachment.loadAction = MTLLoadActionClear;
		MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
		pd.vertexFunction = [gLibrary newFunctionWithName:@"vtx"], pd.fragmentFunction = [gLibrary newFunctionWithName:@"paint"];
		pd.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm, pd.rasterSampleCount = 4;
		pd.depthAttachmentPixelFormat = pd.stencilAttachmentPixelFormat = MTLPixelFormatDepth32Float_Stencil8;
		MTLDepthStencilDescriptor *dd = [MTLDepthStencilDescriptor new];
		dd.depthCompareFunction = MTLCompareFunctionLess, dd.depthWriteEnabled = YES;
		id<MTLCommandBuffer> cb = [gQueue commandBuffer];
		id<MTLRenderCommandEncoder> re = [cb renderCommandEncoderWithDescriptor:rp];
		[re setRenderPipelineState:[gDevice newRenderPipelineStateWithDescriptor:pd error:NULL]];
		[re setDepthStencilState:[gDevice newDepthStencilStateWithDescriptor:dd]];
		[re drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
		[re endEncoding];
		id<MTLBuffer> out = shared(300 * 200 * 4);
		id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
		[e copyFromTexture:t[0] sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(300, 200, 1) toBuffer:out destinationOffset:0
		    destinationBytesPerRow:1200 destinationBytesPerImage:240000];
		[e endEncoding];
		ok = finish(cb);
		const uint8_t *p = out.contents;
		for (int y = 0; y < 200; y++)
			for (int x = 0; x < 300; x++, p += 4)
				bad += abs(p[0] - (int)((x % 16 + 0.5f) / 16 * 255)) > 2 || abs(p[1] - (int)((y % 16 + 0.5f) / 16 * 255)) > 2 || p[3] != 255;
	}
	check(ok && !bad, [NSString stringWithFormat:@"4x colour, depth and stencil and their resolve in one heap: %lu wrong", bad]);
}

static void refused(void) {
	MTLTextureDescriptor *d = describe(&kKinds[0], MTLStorageModePrivate), *s = describe(&kKinds[1], MTLStorageModeShared);
	const MTLSizeAndAlign sa = [gDevice heapTextureSizeAndAlignWithDescriptor:d];
	id<MTLHeap> heap = heapOf(MTLStorageModePrivate, sa.size, MTLHeapTypePlacement), other = heapOf(MTLStorageModePrivate, sa.size, MTLHeapTypeAutomatic);
	check([heap newTextureWithDescriptor:d offset:0] != nil, @"a heap of just its size takes it");
	check(![heap newTextureWithDescriptor:d offset:sa.align], @"past the end: nil");
	check(![heap newTextureWithDescriptor:d offset:NSUIntegerMax / sa.align * sa.align], @"far past the end: nil");
	check(![heap newTextureWithDescriptor:s offset:0], @"a shared one in a private heap: nil");
	check(![other newTextureWithDescriptor:d offset:0], @"at an offset of an automatic heap: nil");
	heap = heapOf(MTLStorageModePrivate, sa.size * 2, MTLHeapTypePlacement);
	check(![heap newTextureWithDescriptor:d offset:256], @"misaligned: nil");
}

int main(int argc, char **argv) {
	@autoreleasepool {
		gDevice = MTLCreateSystemDefaultDevice(), gQueue = [gDevice newCommandQueue];
		NSError *error = nil;
		if (!(gLibrary = [gDevice newLibraryWithSource:kSource options:nil error:&error]))
			return printf("library: %s\n", error.localizedDescription.UTF8String), 2;
		for (int i = 0; i < kCount; i++) @autoreleasepool {
			kind(&kKinds[i], MTLStorageModePrivate, 32 << 20, 1 << 20);
			if (kKinds[i].format != MTLPixelFormatDepth32Float)
				kind(&kKinds[i], MTLStorageModeShared, 32 << 20, 1 << 20);
		}
		for (int i = 0; i < 3; i++) @autoreleasepool {
			kind(&kKinds[i * 2], MTLStorageModePrivate, 512 << 20, 400 << 20);
		}
		multisampled();
		if (argc < 2)   // (with an argument: not these, which Metal's API validation and Apple's drivers stop at)
			refused();
		printf("placement-texture-probe: %d of %d cases wrong on %s\n", gWrong, gCases, gDevice.name.UTF8String);
		return gWrong != 0;
	}
}
