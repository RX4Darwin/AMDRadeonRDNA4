// automatic-heap-probe: textures made from an automatic heap are pieces of it, as its buffers are: its heap, offset and usedSize say so, tiles
// start on 64 KiB, memory made aliasable or let go is used again, also by work encoded after the work that used it, and a heap with no room
// gives memory of its own. Textures of every kind side by side hold what blits copy into each level and slice; so do a private 1D array's
// slices, in a placement heap too. Checked against values worked out here. Exit 1 when a case is wrong. Takes up to about 200 MB of memory.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/automatic-heap-probe.m -o automatic-heap-probe
//   ./automatic-heap-probe [first [last]]   (all without one, `first` alone: that one; 1 to 3 put nothing on the card)
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <stdlib.h>
#include <unistd.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"kernel void paint(texture2d<float, access::write> t [[texture(0)]], constant float4 &c [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {\n"
"  t.write(c, at); }\n"
"kernel void look(texture2d<float, access::read> t [[texture(0)]], device uint *out [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {\n"
"  out[at.y * t.get_width() + at.x] = pack_float_to_unorm4x8(t.read(at)); }\n"
"struct Out { float4 p [[position]]; };\n"
"vertex Out full(uint v [[vertex_id]], constant float &z [[buffer(0)]]) { Out o; o.p = float4(float2(v & 1, v >> 1) * 4 - 1, z, 1); return o; }\n"
"fragment float4 flat(constant float4 &c [[buffer(0)]]) { return c; }\n"
"fragment float4 show(Out i [[stage_in]], texture2d<float> t [[texture(0)]]) { return t.read(uint2(i.p.xy)); }\n"
"kernel void lookDepth(depth2d<float> t [[texture(0)]], device float *out [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {\n"
"  out[at.y * t.get_width() + at.x] = t.read(at); }\n";

enum : NSUInteger { K = 1024, M = 1024 * 1024 };
static const MTLResourceOptions kShared = MTLResourceStorageModeShared, kPrivate = MTLResourceStorageModePrivate;
static const MTLStorageMode kPrivateMode = MTLStorageModePrivate;
static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLLibrary> gLibrary;
static NSMutableDictionary *gPipelines;
static int gCase, gBad;

static void bad(NSString *what)
{
	if (++gBad <= 12)
		printf("  case %d: %s\n", gCase, what.UTF8String);
}
#define WANT(ok, ...) do { if (!(ok)) bad([NSString stringWithFormat:__VA_ARGS__]); } while (0)

// ---- kinds of textures

typedef struct {
	const char *name;
	MTLTextureType type;
	MTLPixelFormat format;
	NSUInteger w, h, d, layers, levels, samples;
	NSUInteger unit, block;   // bytes a pixel, or a block of `block` x `block`
	MTLTextureUsage usage;
} Kind;
#define READ MTLTextureUsageShaderRead
#define DRAW (MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget)
#define WRITE (MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite)
static const Kind kKinds[] = {
	{ "2D RGBA8", MTLTextureType2D, MTLPixelFormatRGBA8Unorm, 200, 100, 1, 1, 1, 1, 4, 1, DRAW },
	{ "2D R8, odd", MTLTextureType2D, MTLPixelFormatR8Unorm, 301, 77, 1, 1, 1, 1, 1, 1, READ },
	{ "2D RGBA16Float", MTLTextureType2D, MTLPixelFormatRGBA16Float, 640, 360, 1, 1, 1, 1, 8, 1, DRAW },
	{ "2D RGBA8, all levels", MTLTextureType2D, MTLPixelFormatRGBA8Unorm, 200, 100, 1, 1, 8, 1, 4, 1, DRAW },
	{ "array of 3, 6 levels", MTLTextureType2DArray, MTLPixelFormatRGBA16Float, 48, 33, 1, 3, 6, 1, 8, 1, DRAW },
	{ "cube, 7 levels", MTLTextureTypeCube, MTLPixelFormatRGBA8Unorm, 64, 64, 1, 1, 7, 1, 4, 1, READ },
	{ "3D", MTLTextureType3D, MTLPixelFormatRGBA8Unorm, 40, 30, 20, 1, 1, 1, 4, 1, WRITE },
	{ "1D", MTLTextureType1D, MTLPixelFormatRGBA8Unorm, 1000, 1, 1, 1, 1, 1, 4, 1, READ },
	{ "1D array of 7", MTLTextureType1DArray, MTLPixelFormatRGBA8Unorm, 300, 1, 1, 7, 1, 1, 4, 1, READ },
	{ "BC7, all levels", MTLTextureType2D, MTLPixelFormatBC7_RGBAUnorm, 256, 128, 1, 1, 9, 1, 16, 4, READ },
	{ "1D array of 3, R8, odd", MTLTextureType1DArray, MTLPixelFormatR8Unorm, 301, 1, 1, 3, 1, 1, 1, 1, READ },
};
enum { kKindCount = sizeof kKinds / sizeof *kKinds };

static MTLTextureDescriptor *descriptorOf(const Kind *k, MTLStorageMode mode)
{
	MTLTextureDescriptor *d = [MTLTextureDescriptor new];
	d.textureType = k->type, d.pixelFormat = k->format, d.width = k->w, d.height = k->h, d.depth = k->d, d.arrayLength = k->layers;
	d.mipmapLevelCount = k->levels, d.sampleCount = k->samples, d.usage = k->usage, d.storageMode = mode;
	return d;
}
static MTLTextureDescriptor *plain(NSUInteger w, NSUInteger h, MTLStorageMode mode)
{
	const Kind k = { "", MTLTextureType2D, MTLPixelFormatRGBA8Unorm, w, h, 1, 1, 1, 1, 4, 1, DRAW | WRITE };
	return descriptorOf(&k, mode);
}
static NSUInteger facesOf(const Kind *k) { return k->type == MTLTextureTypeCube || k->type == MTLTextureTypeCubeArray ? 6 : 1; }
static NSUInteger side(NSUInteger n, NSUInteger level) { return MAX(n >> level, (NSUInteger)1); }
static NSUInteger units(NSUInteger n, NSUInteger block) { return (n + block - 1) / block; }

static id<MTLHeap> heapOf(MTLHeapType type, MTLStorageMode mode, NSUInteger size)
{
	MTLHeapDescriptor *d = [MTLHeapDescriptor new];
	d.type = type, d.size = size, d.storageMode = mode;
	return [gDevice newHeapWithDescriptor:d];
}
static id<MTLHeap> automatic(MTLStorageMode mode, NSUInteger size) { return heapOf(MTLHeapTypeAutomatic, mode, size); }
static NSUInteger up(NSUInteger n, NSUInteger align) { return align ? (n + align - 1) / align * align : n; }

// ---- work

static void run(id<MTLCommandBuffer> cb)
{
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[cb addCompletedHandler:^(id<MTLCommandBuffer> b) { (void)b; dispatch_semaphore_signal(done); }];
	[cb commit];
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC))) {
		printf("case %d: a command buffer did not complete in 10 s: stopped\n", gCase);
		_exit(1);
	}
	WANT(cb.status == MTLCommandBufferStatusCompleted, @"command buffer: %@", cb.error.localizedDescription);
}

static id<MTLComputePipelineState> kernel(NSString *name)
{
	id p = gPipelines[name];
	if (!p) {
		NSError *error = nil;
		p = [gDevice newComputePipelineStateWithFunction:[gLibrary newFunctionWithName:name] error:&error];
		if (!p) {
			printf("no kernel %s: %s\n", name.UTF8String, error.localizedDescription.UTF8String);
			exit(1);
		}
		gPipelines[name] = p;
	}
	return p;
}

static id<MTLRenderPipelineState> drawer(NSString *fragment, MTLPixelFormat a, MTLPixelFormat b, MTLPixelFormat depth, NSUInteger samples)
{
	NSString *key = [NSString stringWithFormat:@"%@ %lu %lu %lu %lu", fragment, (unsigned long)a, (unsigned long)b, (unsigned long)depth, (unsigned long)samples];
	id p = gPipelines[key];
	if (!p) {
		MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
		NSError *error = nil;
		d.vertexFunction = [gLibrary newFunctionWithName:@"full"];
		d.fragmentFunction = fragment ? [gLibrary newFunctionWithName:fragment] : nil;
		d.colorAttachments[0].pixelFormat = a, d.colorAttachments[1].pixelFormat = b;
		d.depthAttachmentPixelFormat = depth, d.rasterSampleCount = samples;
		d.stencilAttachmentPixelFormat = depth == MTLPixelFormatDepth32Float_Stencil8 ? depth : MTLPixelFormatInvalid;
		p = [gDevice newRenderPipelineStateWithDescriptor:d error:&error];
		if (!p) {
			printf("no pipeline %s: %s\n", key.UTF8String, error.localizedDescription.UTF8String);
			exit(1);
		}
		gPipelines[key] = p;
	}
	return p;
}

typedef struct { float c[4]; } Colour;
static Colour colourOf(uint32_t seed) { return (Colour){ { (seed * 37 % 251 + 1) / 255.0f, (seed * 91 % 241 + 5) / 255.0f, (seed * 53 % 239 + 9) / 255.0f, 1 } }; }
static uint32_t wordOf(Colour c)
{
	uint32_t w = 0;
	for (int i = 0; i < 4; i++)
		w |= (uint32_t)(c.c[i] * 255 + 0.5f) << 8 * i;
	return w;
}

// One flat colour by a draw, over a clear to another (so that a lost draw shows), or loaded
static void paintPass(id<MTLCommandBuffer> cb, id<MTLTexture> t, NSUInteger level, NSUInteger slice, Colour c)
{
	MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor];
	const float z = 0;
	p.colorAttachments[0].texture = t, p.colorAttachments[0].level = level, p.colorAttachments[0].slice = slice;
	p.colorAttachments[0].loadAction = MTLLoadActionClear, p.colorAttachments[0].storeAction = MTLStoreActionStore;
	p.colorAttachments[0].clearColor = MTLClearColorMake(0.5, 0.5, 0.5, 0.5);
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:p];
	[e setRenderPipelineState:drawer(@"flat", t.pixelFormat, 0, 0, 1)];
	[e setVertexBytes:&z length:4 atIndex:0];
	[e setFragmentBytes:&c length:16 atIndex:0];
	[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
	[e endEncoding];
}

static void showPass(id<MTLCommandBuffer> cb, id<MTLTexture> from, id<MTLTexture> to, MTLLoadAction load)
{
	MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor];
	const float z = 0;
	const BOOL depth = from.pixelFormat == MTLPixelFormatDepth32Float || from.pixelFormat == MTLPixelFormatDepth16Unorm ||
	                   from.pixelFormat == MTLPixelFormatDepth32Float_Stencil8;
	p.colorAttachments[0].texture = to, p.colorAttachments[0].loadAction = load, p.colorAttachments[0].storeAction = MTLStoreActionStore;
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:p];
	[e setRenderPipelineState:drawer(depth ? @"showDepth" : @"show", to.pixelFormat, 0, 0, 1)];
	[e setVertexBytes:&z length:4 atIndex:0];
	[e setFragmentTexture:from atIndex:0];
	[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
	[e endEncoding];
}

static void paintKernel(id<MTLCommandBuffer> cb, id<MTLTexture> t, Colour c)
{
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	[e setComputePipelineState:kernel(@"paint")];
	[e setTexture:t atIndex:0];
	[e setBytes:&c length:16 atIndex:0];
	[e dispatchThreads:MTLSizeMake(t.width, t.height, 1) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
	[e endEncoding];
}
static void lookKernel(id<MTLCommandBuffer> cb, id<MTLTexture> t, id<MTLBuffer> out, NSUInteger at)
{
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	[e setComputePipelineState:kernel(@"look")];
	[e setTexture:t atIndex:0];
	[e setBuffer:out offset:at atIndex:0];
	[e dispatchThreads:MTLSizeMake(t.width, t.height, 1) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
	[e endEncoding];
}
static id<MTLBuffer> hostBuffer(NSUInteger bytes)
{
	id<MTLBuffer> b = [gDevice newBufferWithLength:MAX(bytes, (NSUInteger)4) options:kShared];
	memset(b.contents, 0xee, b.length);
	return b;
}
// (a colour drawn or written may be a step off in a channel; what the other colours of the probe are is further away)
static BOOL near(uint32_t a, uint32_t b)
{
	for (int i = 0; i < 32; i += 8)
		if (abs((int)(a >> i & 255) - (int)(b >> i & 255)) > 1)
			return NO;
	return YES;
}
static void wantNear(id<MTLBuffer> b, NSUInteger at, NSUInteger count, uint32_t want, NSString *what)
{
	const uint32_t *w = (const uint32_t *)((const uint8_t *)b.contents + at);
	for (NSUInteger i = 0; i < count; i++)
		if (!near(w[i], want)) {
			bad([NSString stringWithFormat:@"%@: pixel %lu of %lu is %08x, not %08x", what, (unsigned long)i, (unsigned long)count, w[i], want]);
			return;
		}
}

// ---- every image of a texture, tightly packed one after the other in a buffer

typedef void (^EachImage)(NSUInteger level, NSUInteger slice, NSUInteger row, NSUInteger image, NSUInteger at, MTLSize size);
static NSUInteger eachImage(const Kind *k, EachImage each)
{
	NSUInteger at = 0;
	for (NSUInteger l = 0; l < k->levels; l++)
		for (NSUInteger s = 0; s < k->layers * facesOf(k); s++) {
			const NSUInteger row = units(side(k->w, l), k->block) * k->unit, image = row * units(side(k->h, l), k->block);
			if (each)
				each(l, s, row, image, at, MTLSizeMake(side(k->w, l), side(k->h, l), side(k->d, l)));
			at = up(at + image * side(k->d, l), 256);
		}
	return at;
}
static uint8_t byteOf(uint32_t seed, NSUInteger i)
{
	uint32_t x = (uint32_t)i * 2654435761u ^ seed * 40503u;
	x ^= x >> 15, x *= 2246822519u, x ^= x >> 13;
	return (uint8_t)x;
}
static id<MTLBuffer> patternOf(const Kind *k, uint32_t seed)
{
	id<MTLBuffer> b = hostBuffer(eachImage(k, nil));
	uint8_t *p = b.contents;
	for (NSUInteger i = 0; i < b.length; i++)
		p[i] = byteOf(seed, i);
	return b;
}
static void upload(id<MTLBlitCommandEncoder> e, const Kind *k, id<MTLBuffer> b, id<MTLTexture> t)
{
	eachImage(k, ^(NSUInteger level, NSUInteger slice, NSUInteger row, NSUInteger image, NSUInteger at, MTLSize size) {
		[e copyFromBuffer:b sourceOffset:at sourceBytesPerRow:row sourceBytesPerImage:image sourceSize:size toTexture:t destinationSlice:slice
		    destinationLevel:level destinationOrigin:MTLOriginMake(0, 0, 0)];
	});
}
static void download(id<MTLBlitCommandEncoder> e, const Kind *k, id<MTLTexture> t, id<MTLBuffer> b)
{
	eachImage(k, ^(NSUInteger level, NSUInteger slice, NSUInteger row, NSUInteger image, NSUInteger at, MTLSize size) {
		[e copyFromTexture:t sourceSlice:slice sourceLevel:level sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:size toBuffer:b destinationOffset:at
		    destinationBytesPerRow:row destinationBytesPerImage:image];
	});
}
static void wantPattern(const Kind *k, id<MTLBuffer> b, uint32_t seed, NSString *what)
{
	const uint8_t *p = b.contents;
	eachImage(k, ^(NSUInteger level, NSUInteger slice, NSUInteger row, NSUInteger image, NSUInteger at, MTLSize size) {
		for (NSUInteger i = 0; i < image * size.depth; i++)
			if (p[at + i] != byteOf(seed, at + i)) {
				bad([NSString stringWithFormat:@"%@, %s: level %lu slice %lu byte %lu is %02x, not %02x", what, k->name, (unsigned long)level,
				                               (unsigned long)slice, (unsigned long)i, p[at + i], byteOf(seed, at + i)]);
				return;
			}
	});
}

// ---- the cases

static void properties(MTLStorageMode mode)
{
	MTLTextureDescriptor *d = plain(256, 256, mode);
	const NSUInteger size = [gDevice heapTextureSizeAndAlignWithDescriptor:d].size;
	id<MTLHeap> heap = automatic(mode, 4 * M);
	id<MTLTexture> a = [heap newTextureWithDescriptor:d], b = [heap newTextureWithDescriptor:d];
	id<MTLTexture> view = [b newTextureViewWithPixelFormat:MTLPixelFormatRGBA8Uint];
	id<MTLBuffer> c = [heap newBufferWithLength:size options:(MTLResourceOptions)mode << MTLResourceStorageModeShift];
	WANT(a.heap == heap && b.heap == heap && c.heap == heap && view.heap == heap && a.storageMode == mode, @"in heaps %p %p %p, not %p", a.heap, b.heap, c.heap, heap);
	WANT(a.heapOffset != b.heapOffset && b.heapOffset != c.heapOffset && a.heapOffset != c.heapOffset && view.heapOffset == b.heapOffset, @"at %lu %lu %lu",
	     (unsigned long)a.heapOffset, (unsigned long)b.heapOffset, (unsigned long)c.heapOffset);
	WANT(size && heap.usedSize == 3 * size, @"used %lu of 3 x %lu", (unsigned long)heap.usedSize, (unsigned long)size);
	const NSUInteger at = b.heapOffset;
	WANT(!b.isAliasable, @"aliasable from the start");
	[b makeAliasable], [b makeAliasable];
	WANT(b.isAliasable && !a.isAliasable && heap.usedSize == 2 * size, @"used %lu after one was made aliasable", (unsigned long)heap.usedSize);
	id<MTLTexture> e = [heap newTextureWithDescriptor:d];
	WANT(e.heap == heap && e.heapOffset == at, @"the memory given back not used again (at %lu, not %lu)", (unsigned long)e.heapOffset, (unsigned long)at);
	b = nil, view = nil;   // (given back once only)
	WANT(heap.usedSize == 3 * size, @"used %lu after the aliasable one went", (unsigned long)heap.usedSize);
	@autoreleasepool { e = nil; }
	WANT(heap.usedSize == 2 * size, @"used %lu after one went", (unsigned long)heap.usedSize);
}

static void tilesAndRoom(void)
{
	id<MTLHeap> heap = automatic(kPrivateMode, 4 * M);
	id<MTLBuffer> small = [heap newBufferWithLength:4 * K options:kPrivate];
	MTLTextureDescriptor *z = plain(300, 200, kPrivateMode);
	z.pixelFormat = MTLPixelFormatDepth32Float, z.usage = DRAW;
	const NSUInteger tiles = [gDevice heapTextureSizeAndAlignWithDescriptor:z].size;
	id<MTLTexture> depth = [heap newTextureWithDescriptor:z];
	WANT(small.heap == heap && depth.heap == heap && !(depth.heapOffset % (64 * K)) && heap.usedSize == 4 * K + tiles, @"depth at %lu, %lu used",
	     (unsigned long)depth.heapOffset, (unsigned long)heap.usedSize);
	id<MTLBuffer> gap = [heap newBufferWithLength:4 * K options:kPrivate];
	WANT(gap.heap == heap && gap.heapOffset < depth.heapOffset, @"the gap before the tiles lost");
	heap = automatic(kPrivateMode, 256 * K);
	id<MTLTexture> large = [heap newTextureWithDescriptor:plain(1024, 1024, kPrivateMode)];
	WANT(large && !large.heap && !heap.usedSize, @"a texture larger than its heap");
}

// Every kind from one heap (or, the 1D arrays, a placement heap), filled by blits, copied to a texture outside and read back when all are
static void filled(MTLStorageMode mode, BOOL placed)
{
	id<MTLHeap> heap = placed ? heapOf(MTLHeapTypePlacement, mode, 4 * M) : automatic(mode, 32 * M);
	id<MTLTexture> t[kKindCount], other[kKindCount];
	id<MTLBuffer> back[kKindCount], again[kKindCount];
	NSUInteger at = 0;
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
	for (int i = 0; i < kKindCount; i++) {
		const Kind *k = &kKinds[i];
		if (placed && k->type != MTLTextureType1DArray)
			continue;
		MTLTextureDescriptor *d = descriptorOf(k, mode);
		const MTLSizeAndAlign sa = [gDevice heapTextureSizeAndAlignWithDescriptor:d];
		t[i] = placed ? [heap newTextureWithDescriptor:d offset:at = up(at, sa.align)] : [heap newTextureWithDescriptor:d];
		at += sa.size;
		other[i] = [gDevice newTextureWithDescriptor:descriptorOf(k, kPrivateMode)];
		WANT(t[i].heap == heap && other[i], @"%s: not in the heap", k->name);
		upload(e, k, patternOf(k, 20 + i), t[i]);
	}
	[e endEncoding];
	run(cb);
	cb = [gQueue commandBuffer];
	e = [cb blitCommandEncoder];
	for (int i = 0; i < kKindCount; i++) {
		const Kind *k = &kKinds[i];
		if (!t[i])
			continue;
		back[i] = hostBuffer(eachImage(k, nil)), again[i] = hostBuffer(eachImage(k, nil));
		download(e, k, t[i], back[i]);
		id<MTLTexture> from = t[i], to = other[i];
		eachImage(k, ^(NSUInteger level, NSUInteger slice, NSUInteger row, NSUInteger image, NSUInteger offset, MTLSize size) {
			(void)row, (void)image, (void)offset;
			[e copyFromTexture:from sourceSlice:slice sourceLevel:level sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:size toTexture:to
			    destinationSlice:slice destinationLevel:level destinationOrigin:MTLOriginMake(0, 0, 0)];
		});
		download(e, k, other[i], again[i]);
	}
	[e endEncoding];
	run(cb);
	for (int i = 0; i < kKindCount; i++)
		if (t[i])
			wantPattern(&kKinds[i], back[i], 20 + i, @"read back"), wantPattern(&kKinds[i], again[i], 20 + i, @"through a texture outside");
}

// A heap over the kext's largest buffer is filled in chunks: textures in the first and in a later one, each with its own values
static void chunks(void)
{
	enum { kCount = 6 };
	static const Kind big = { "2048x2048", MTLTextureType2D, MTLPixelFormatRGBA8Unorm, 2048, 2048, 1, 1, 1, 1, 4, 1, READ };
	static const Kind odd = { "R8, odd", MTLTextureType2D, MTLPixelFormatR8Unorm, 301, 77, 1, 1, 1, 1, 1, 1, READ };   // (its rows go through the kext)
	id<MTLHeap> heap = automatic(kPrivateMode, 512 * M);
	id<MTLTexture> t[kCount], s[kCount];
	id<MTLBuffer> back[2 * kCount];
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
	for (int i = 0; i < kCount; i++) {
		t[i] = [heap newTextureWithDescriptor:descriptorOf(&big, kPrivateMode)], s[i] = [heap newTextureWithDescriptor:descriptorOf(&odd, kPrivateMode)];
		WANT(t[i].heap == heap && s[i].heap == heap, @"texture %d not in the heap", i);
		upload(e, &big, patternOf(&big, 40 + i), t[i]), upload(e, &odd, patternOf(&odd, 50 + i), s[i]);
	}
	[e endEncoding];
	run(cb);
	WANT(t[kCount - 1].heapOffset >= 64 * M, @"all in one chunk");
	cb = [gQueue commandBuffer];
	e = [cb blitCommandEncoder];
	for (int i = 0; i < kCount; i++) {
		back[2 * i] = hostBuffer(eachImage(&big, nil)), back[2 * i + 1] = hostBuffer(eachImage(&odd, nil));
		download(e, &big, t[i], back[2 * i]), download(e, &odd, s[i], back[2 * i + 1]);
	}
	[e endEncoding];
	run(cb);
	for (int i = 0; i < kCount; i++)
		wantPattern(&big, back[2 * i], 40 + i, @"of six"), wantPattern(&odd, back[2 * i + 1], 50 + i, @"of six");
}

// A depth texture of the heap's drawn into and read, beside a colour one drawn in the same pass
static void depthDrawn(void)
{
	const NSUInteger w = 300, h = 200;
	id<MTLHeap> heap = automatic(kPrivateMode, 8 * M);
	MTLTextureDescriptor *d = plain(w, h, kPrivateMode);
	id<MTLTexture> c = [heap newTextureWithDescriptor:d];
	d.pixelFormat = MTLPixelFormatDepth32Float, d.usage = DRAW;
	id<MTLTexture> z = [heap newTextureWithDescriptor:d];
	WANT(c.heap == heap && z.heap == heap, @"not in the heap");
	id<MTLBuffer> out = hostBuffer(w * h * 4), depths = hostBuffer(w * h * 4);
	MTLDepthStencilDescriptor *ds = [MTLDepthStencilDescriptor new];
	ds.depthCompareFunction = MTLCompareFunctionLess, ds.depthWriteEnabled = YES;
	MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor];
	p.colorAttachments[0].texture = c, p.colorAttachments[0].loadAction = MTLLoadActionClear, p.colorAttachments[0].storeAction = MTLStoreActionStore;
	p.depthAttachment.texture = z, p.depthAttachment.loadAction = MTLLoadActionClear, p.depthAttachment.storeAction = MTLStoreActionStore;
	p.depthAttachment.clearDepth = 1;
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:p];
	[e setRenderPipelineState:drawer(@"flat", c.pixelFormat, 0, z.pixelFormat, 1)];
	[e setDepthStencilState:[gDevice newDepthStencilStateWithDescriptor:ds]];
	for (int i = 0; i < 2; i++) {   // the second behind the first
		const float at = i ? 0.75f : 0.25f;
		const Colour colour = colourOf(i + 1);
		[e setVertexBytes:&at length:4 atIndex:0];
		[e setFragmentBytes:&colour length:16 atIndex:0];
		[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
	}
	[e endEncoding];
	lookKernel(cb, c, out, 0);
	id<MTLComputeCommandEncoder> k = [cb computeCommandEncoder];
	[k setComputePipelineState:kernel(@"lookDepth")];
	[k setTexture:z atIndex:0];
	[k setBuffer:depths offset:0 atIndex:0];
	[k dispatchThreads:MTLSizeMake(w, h, 1) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
	[k endEncoding];
	run(cb);
	wantNear(out, 0, w * h, wordOf(colourOf(1)), @"the colour");
	for (NSUInteger i = 0; i < w * h; i++)
		if (((const float *)depths.contents)[i] != 0.25f) {
			bad([NSString stringWithFormat:@"depth %lu is %g, not 0.25", (unsigned long)i, ((const float *)depths.contents)[i]]);
			break;
		}
}

// Temporaries from an automatic heap with room for three, each made aliasable once its use is encoded: all in one command buffer
static void reused(MTLStorageMode mode)
{
	enum { kRounds = 40 };
	const NSUInteger w = 128, h = 128, bytes = w * h * 4;
	MTLTextureDescriptor *d = plain(w, h, mode);
	id<MTLHeap> heap = automatic(mode, 3 * [gDevice heapTextureSizeAndAlignWithDescriptor:d].size);
	id<MTLBuffer> out = hostBuffer(kRounds * bytes);
	NSMutableArray *kept = [NSMutableArray array];
	NSMutableSet *places = [NSMutableSet set];
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	int outside = 0;
	for (uint32_t r = 0; r < kRounds; r++) {
		id<MTLTexture> a = [heap newTextureWithDescriptor:d], b = [heap newTextureWithDescriptor:d];
		if (!a || !b) {
			bad(@"no texture");
			return;
		}
		outside += (a.heap != heap) + (b.heap != heap);
		[places addObject:@(a.heapOffset)], [places addObject:@(b.heapOffset)];
		if (r % 2)
			paintKernel(cb, a, colourOf(r));
		else
			paintPass(cb, a, 0, 0, colourOf(r));
		showPass(cb, a, b, MTLLoadActionDontCare);
		[a makeAliasable];
		lookKernel(cb, b, out, r * bytes);
		[b makeAliasable];
		[kept addObject:a], [kept addObject:b];
	}
	run(cb);
	WANT(!outside && places.count <= 3 && !heap.usedSize, @"%d of %d outside the heap, %lu places, %lu bytes still used", outside, 2 * kRounds,
	     (unsigned long)places.count, (unsigned long)heap.usedSize);
	for (uint32_t r = 0; r < kRounds; r++)
		wantNear(out, r * bytes, w * h, wordOf(colourOf(r)), [NSString stringWithFormat:@"temporary %u", r]);
}

// Heaps, textures and views let go in any order
static void released(MTLStorageMode mode)
{
	const NSUInteger w = 512, h = 512, bytes = w * h * 4;
	id<MTLBuffer> out = hostBuffer(bytes);
	id<MTLTexture> (^make)(void) = ^{ return [automatic(mode, 8 * M) newTextureWithDescriptor:plain(w, h, mode)]; };
	id<MTLTexture> t, view, other;
	id<MTLCommandBuffer> cb;
	@autoreleasepool { t = make(); }   // the heap let go first
	WANT(t.heap.size >= 8 * M, @"the heap gone under its texture");
	@autoreleasepool {   // memory that would come from the heap's had it gone
		other = [gDevice newTextureWithDescriptor:plain(1024, 1024, mode)];
		cb = [gQueue commandBuffer];
		paintPass(cb, t, 0, 0, colourOf(1)), paintPass(cb, other, 0, 0, colourOf(2)), lookKernel(cb, t, out, 0);
		run(cb);
		wantNear(out, 0, w * h, wordOf(colourOf(1)), @"the heap let go before its texture");
		view = [t newTextureViewWithPixelFormat:MTLPixelFormatRGBA8Unorm];
		t = nil, cb = nil;
	}
	@autoreleasepool {   // the texture let go before its view
		other = [gDevice newTextureWithDescriptor:plain(1024, 1024, mode)];
		cb = [gQueue commandBuffer];
		paintPass(cb, other, 0, 0, colourOf(3)), lookKernel(cb, view, out, 0);
		run(cb);
		wantNear(out, 0, w * h, wordOf(colourOf(1)), @"the texture let go before its view");
		view = nil, cb = nil;
	}
	for (int i = 0; i < 8; i++) {   // both let go once encoded, then others made in memory of the size, with the work under way
		@autoreleasepool {
			t = make();
			cb = [gQueue commandBuffer];
			for (int k = 0; k < 20; k++)
				paintPass(cb, t, 0, 0, colourOf(10 + i));
			lookKernel(cb, t, out, 0);
			t = nil;
			dispatch_semaphore_t done = dispatch_semaphore_create(0);
			[cb addCompletedHandler:^(id<MTLCommandBuffer> b) { (void)b; dispatch_semaphore_signal(done); }];
			[cb commit];
			t = make();
			id<MTLCommandBuffer> next = [gQueue commandBuffer];
			paintPass(next, t, 0, 0, colourOf(60 + i));
			t = nil;
			run(next);
			dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC));
			WANT(cb.status == MTLCommandBufferStatusCompleted, @"command buffer: %@", cb.error.localizedDescription);
			wantNear(out, 0, w * h, wordOf(colourOf(10 + i)), @"heap and texture let go before the work ran");
		}
	}
}

int main(int argc, const char **argv)
{
	setvbuf(stdout, NULL, _IOLBF, 0);
	@autoreleasepool {
		NSError *error = nil;
		gDevice = MTLCreateSystemDefaultDevice();
		gQueue = [gDevice newCommandQueue];
		gPipelines = [NSMutableDictionary dictionary];
		printf("%s\n", gDevice.name.UTF8String);
		gLibrary = [gDevice newLibraryWithSource:kSource options:nil error:&error];
		if (!gLibrary) {
			printf("no library: %s\n", error.localizedDescription.UTF8String);
			return 1;
		}
		const MTLStorageMode shared = MTLStorageModeShared, private = kPrivateMode;
		const struct { const char *name; void (^run)(void); } cases[] = {
			{ "heap, offset, used, aliasable, private", ^{ properties(private); } },
			{ "heap, offset, used, aliasable, shared", ^{ properties(shared); } },
			{ "tiles after a page; no room", ^{ tilesAndRoom(); } },
			{ "every kind side by side, private", ^{ filled(private, NO); } },
			{ "every kind side by side, shared", ^{ filled(shared, NO); } },
			{ "1D arrays in a placement heap, private", ^{ filled(private, YES); } },
			{ "1D arrays in a placement heap, shared", ^{ filled(shared, YES); } },
			{ "a heap of several chunks", ^{ chunks(); } },
			{ "colour and depth drawn", ^{ depthDrawn(); } },
			{ "temporaries over each other, private", ^{ reused(private); } },
			{ "temporaries over each other, shared", ^{ reused(shared); } },
			{ "let go in any order, private", ^{ released(private); } },
			{ "let go in any order, shared", ^{ released(shared); } },
		};
		const int count = sizeof cases / sizeof *cases, first = argc > 1 ? atoi(argv[1]) : 1, last = argc > 2 ? atoi(argv[2]) : argc > 1 ? first : count;
		int ran = 0, wrong = 0;
		for (gCase = MAX(first, 1); gCase <= MIN(last, count); gCase++) {
			gBad = 0;
			@autoreleasepool { cases[gCase - 1].run(); }
			ran++, wrong += gBad != 0;
			printf("%2d %-48s %s\n", gCase, cases[gCase - 1].name, gBad ? "WRONG" : "ok");
		}
		printf("%d of %d cases wrong\n", wrong, ran);
		return wrong != 0;
	}
}
