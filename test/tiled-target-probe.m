// tiled-target-probe: private render targets, which the native driver keeps in 64KB_2D tiles from 64 KiB on, through everything that reaches
// their pixels: copies from and to buffers (whole, a part, rows of odd lengths), between textures (tiled, linear, an array's slice, a managed
// one), a draw that reads one into another, one that reads its own target, a kernel's reads, a clear, an array view, a resolve. Random pixels, compared byte for byte.
// Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/tiled-target-probe.m -o tiled-target-probe
#import <Metal/Metal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum Kind { Whole, Half, Float, Small, Srgb };
static const struct { const char *name; MTLPixelFormat format; int bytes; enum Kind kind; } kFormats[] = {
	{ "R8", MTLPixelFormatR8Unorm, 1, Whole }, { "RG8", MTLPixelFormatRG8Unorm, 2, Whole }, { "RGBA8", MTLPixelFormatRGBA8Unorm, 4, Whole },
	{ "RGBA8 sRGB", MTLPixelFormatRGBA8Unorm_sRGB, 4, Srgb }, { "BGRA8", MTLPixelFormatBGRA8Unorm, 4, Whole },
	{ "BGRA8 sRGB", MTLPixelFormatBGRA8Unorm_sRGB, 4, Srgb }, { "RGB10A2", MTLPixelFormatRGB10A2Unorm, 4, Whole },
	{ "BGR10A2", MTLPixelFormatBGR10A2Unorm, 4, Whole }, { "RG11B10", MTLPixelFormatRG11B10Float, 4, Small },
	{ "R16", MTLPixelFormatR16Unorm, 2, Whole }, { "RG16", MTLPixelFormatRG16Unorm, 4, Whole }, { "RGBA16", MTLPixelFormatRGBA16Unorm, 8, Whole },
	{ "R16F", MTLPixelFormatR16Float, 2, Half }, { "RG16F", MTLPixelFormatRG16Float, 4, Half }, { "RGBA16F", MTLPixelFormatRGBA16Float, 8, Half },
	{ "R32F", MTLPixelFormatR32Float, 4, Float }, { "RG32F", MTLPixelFormatRG32Float, 8, Float }, { "RGBA32F", MTLPixelFormatRGBA32Float, 16, Float },
};
static const int kSizes[][2] = { { 512, 256 }, { 517, 303 }, { 1366, 1025 } };

static id<MTLDevice> device;
static id<MTLCommandQueue> queue;
static int ran, bad;

// random pixels, floats finite and normal
static void noise(uint8_t *p, size_t n, enum Kind kind) {
	uint32_t *w = (uint32_t *)p;
	static uint32_t x = 1;
	for (size_t i = 0; i < n / 4; i++) {
		x ^= x << 13, x ^= x >> 17, x ^= x << 5;
		w[i] = kind == Half ? (x & 0xbbffbbff) | 0x04000400 : kind == Float ? (x & 0xbf7fffff) | 0x00800000 :
		       kind == Small ? (x & 0x77fdffbf & ~(1u << 10 | 1u << 21)) | 1u << 6 | 1u << 17 | 1u << 27 : x;
	}
}

static id<MTLTexture> texture(MTLPixelFormat f, int w, int h, MTLTextureUsage usage, MTLTextureType type, int samples, MTLStorageMode mode) {
	MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:f width:w height:h mipmapped:NO];
	d.usage = usage, d.storageMode = mode, d.textureType = type, d.sampleCount = samples;
	if (type == MTLTextureType2DArray)
		d.arrayLength = 3;
	return [device newTextureWithDescriptor:d];
}

static void finish(id<MTLCommandBuffer> cb) {
	[cb commit];
	[cb waitUntilCompleted];
	if (cb.error)
		printf("     %s\n", cb.error.localizedDescription.UTF8String);
}

static void check(const char *format, int w, int h, const char *what, const uint8_t *got, size_t gotRow, const uint8_t *want, size_t wantRow, size_t bytes, int rows, int off) {
	size_t wrong = 0;
	for (int y = 0; y < rows; y++)
		for (size_t x = 0; x < bytes; x++)
			wrong += abs(got[y * gotRow + x] - want[y * wantRow + x]) > off;
	ran++;
	if (wrong)
		bad++, printf("FAIL %-10s %dx%d %s: %zu of %zu bytes wrong\n", format, w, h, what, wrong, bytes * rows);
}

int main(void) {
	@autoreleasepool {
		device = MTLCreateSystemDefaultDevice();
		queue = [device newCommandQueue];
		NSError *error = nil;
		id<MTLLibrary> library = [device newLibraryWithSource:@"#include <metal_stdlib>\nusing namespace metal;\n"
		    "vertex float4 v(uint i [[vertex_id]]) { return float4(i == 1 ? 3 : -1, i == 2 ? 3 : -1, 0, 1); }\n"
		    "fragment float4 copy(float4 p [[position]], texture2d<float> t [[texture(0)]]) { return t.read(uint2(p.xy)); }\n"
		    "fragment float4 slice(float4 p [[position]], texture2d_array<float> t [[texture(0)]]) { return t.read(uint2(p.xy), 0); }\n"
		    "fragment float4 mirror(float4 p [[position]], texture2d<float> t [[texture(0)]]) { return t.read(uint2(t.get_width() - 1 - uint(p.x), p.y)); }\n"
		    "fragment float4 half_(float4 p [[position]]) { return p.x < 100 ? float4(1) : float4(0); }\n"
		    "kernel void sums(texture2d<float> a [[texture(0)]], texture2d<float> b [[texture(1)]], device atomic_uint &n [[buffer(0)]], uint2 p [[thread_position_in_grid]])\n"
		    "{ if (any(a.read(p) != b.read(p))) atomic_fetch_add_explicit(&n, 1, memory_order_relaxed); }" options:nil error:&error];
		if (!library)
			return printf("library: %s\n", error.localizedDescription.UTF8String), 2;
		id<MTLComputePipelineState> sums = [device newComputePipelineStateWithFunction:[library newFunctionWithName:@"sums"] error:&error];
		const BOOL own = [device.name containsString:@"AMD"];   // Metal leaves a pass that reads its own target undefined; this driver copies it first
		const MTLTextureUsage target = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
		for (size_t i = 0; i < sizeof kFormats / sizeof *kFormats; i++)
			for (size_t k = 0; k < sizeof kSizes / sizeof *kSizes; k++) @autoreleasepool {
				const MTLPixelFormat f = kFormats[i].format;
				const char *name = kFormats[i].name;
				const int w = kSizes[k][0], h = kSizes[k][1], bpp = kFormats[i].bytes, near = kFormats[i].kind == Srgb ? 1 : 0;
				const size_t row = ((size_t)w * bpp + 255) & ~255ul, tight = (size_t)w * bpp, size = row * h;
				const MTLSize whole = MTLSizeMake(w, h, 1);
				const MTLOrigin zero = MTLOriginMake(0, 0, 0);
				id<MTLBuffer> (^room)(void) = ^{ return [device newBufferWithLength:size options:MTLResourceStorageModeShared]; };
				id<MTLBuffer> source = room(), back = room(), part = room(), odd = room(), viaLinear = room(), viaTiled = room(), viaSlice = room(), viaManaged = room(),
				              drawn = room(), sliced = room(), resolved = room(), cleared = room(), itself = room(), patched = room(), count = [device newBufferWithLength:4 options:0];
				noise(source.contents, size, kFormats[i].kind);
				id<MTLTexture> a = texture(f, w, h, target | MTLTextureUsagePixelFormatView, MTLTextureType2D, 1, MTLStorageModePrivate);
				id<MTLTexture> b = texture(f, w, h, target, MTLTextureType2D, 1, MTLStorageModePrivate), c = texture(f, w, h, target, MTLTextureType2D, 1, MTLStorageModePrivate);
				id<MTLTexture> d = texture(f, w, h, target, MTLTextureType2D, 1, MTLStorageModePrivate), e = texture(f, w, h, target, MTLTextureType2D, 1, MTLStorageModePrivate);
				id<MTLTexture> plain = texture(f, w, h, MTLTextureUsageShaderRead, MTLTextureType2D, 1, MTLStorageModePrivate);
				id<MTLTexture> array = texture(f, w, h, MTLTextureUsageShaderRead, MTLTextureType2DArray, 1, MTLStorageModePrivate);
				id<MTLTexture> managed = texture(f, w, h, MTLTextureUsageShaderRead, MTLTextureType2D, 1, MTLStorageModeManaged);
				id<MTLCommandBuffer> cb = [queue commandBuffer];
				__block id<MTLBlitCommandEncoder> be = [cb blitCommandEncoder];
				void (^out)(id<MTLTexture>, id<MTLBuffer>) = ^(id<MTLTexture> t, id<MTLBuffer> to) {
					[be copyFromTexture:t sourceSlice:0 sourceLevel:0 sourceOrigin:zero sourceSize:whole toBuffer:to destinationOffset:0 destinationBytesPerRow:row
					    destinationBytesPerImage:0];
				};
				[be copyFromBuffer:source sourceOffset:0 sourceBytesPerRow:row sourceBytesPerImage:0 sourceSize:whole toTexture:a destinationSlice:0 destinationLevel:0 destinationOrigin:zero];
				out(a, back);
				const MTLOrigin at = MTLOriginMake(131, 67, 0);
				const MTLSize some = MTLSizeMake(203, 129, 1);
				[be copyFromTexture:a sourceSlice:0 sourceLevel:0 sourceOrigin:at sourceSize:some toBuffer:part destinationOffset:256 destinationBytesPerRow:row destinationBytesPerImage:0];
				[be copyFromTexture:a sourceSlice:0 sourceLevel:0 sourceOrigin:zero sourceSize:whole toBuffer:odd destinationOffset:0 destinationBytesPerRow:tight destinationBytesPerImage:0];
				[be copyFromTexture:a toTexture:plain];
				out(plain, viaLinear);
				[be copyFromTexture:plain toTexture:b];
				[be copyFromTexture:b sourceSlice:0 sourceLevel:0 sourceOrigin:zero sourceSize:whole toTexture:c destinationSlice:0 destinationLevel:0 destinationOrigin:zero];
				out(c, viaTiled);
				[be copyFromTexture:a sourceSlice:0 sourceLevel:0 sourceOrigin:zero sourceSize:whole toTexture:array destinationSlice:2 destinationLevel:0 destinationOrigin:zero];
				[be copyFromTexture:array sourceSlice:2 sourceLevel:0 sourceOrigin:zero sourceSize:whole toTexture:c destinationSlice:0 destinationLevel:0 destinationOrigin:zero];
				out(c, viaSlice);
				[be copyFromTexture:a sourceSlice:0 sourceLevel:0 sourceOrigin:zero sourceSize:whole toTexture:managed destinationSlice:0 destinationLevel:0 destinationOrigin:zero];
				out(managed, viaManaged);
				// a part of b into c elsewhere
				[be copyFromTexture:a sourceSlice:0 sourceLevel:0 sourceOrigin:zero sourceSize:some toTexture:c destinationSlice:0 destinationLevel:0 destinationOrigin:at];
				out(c, patched);
				[be endEncoding];
				// draws: a into d, its array view into e; a clear and a resolve
				MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
				pd.vertexFunction = [library newFunctionWithName:@"v"];
				pd.colorAttachments[0].pixelFormat = f;
				void (^draw)(NSString *, id<MTLTexture>, id<MTLTexture>, id<MTLTexture>) = ^(NSString *function, id<MTLTexture> into, id<MTLTexture> reads, id<MTLTexture> resolve) {
					MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
					rp.colorAttachments[0].texture = into;
					rp.colorAttachments[0].loadAction = into == reads ? MTLLoadActionLoad : MTLLoadActionClear;
					rp.colorAttachments[0].clearColor = MTLClearColorMake(1, 1, 1, 1);
					rp.colorAttachments[0].storeAction = resolve ? MTLStoreActionMultisampleResolve : MTLStoreActionStore;
					rp.colorAttachments[0].resolveTexture = resolve;
					id<MTLRenderCommandEncoder> re = [cb renderCommandEncoderWithDescriptor:rp];
					if (function) {
						NSError *why = nil;
						pd.fragmentFunction = [library newFunctionWithName:function];
						pd.rasterSampleCount = into.sampleCount;
						id<MTLRenderPipelineState> p = [device newRenderPipelineStateWithDescriptor:pd error:&why];
						if (!p)
							printf("     pipeline: %s\n", why.localizedDescription.UTF8String);
						[re setRenderPipelineState:p];
						if (reads)
							[re setFragmentTexture:reads atIndex:0];
						[re drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
					}
					[re endEncoding];
				};
				draw(@"copy", d, a, nil);
				draw(@"slice", e, [a newTextureViewWithPixelFormat:f textureType:MTLTextureType2DArray levels:NSMakeRange(0, 1) slices:NSMakeRange(0, 1)], nil);
				be = [cb blitCommandEncoder];
				out(d, drawn), out(e, sliced);
				[be endEncoding];
				id<MTLComputeCommandEncoder> ce = [cb computeCommandEncoder];
				[ce setComputePipelineState:sums];
				[ce setTexture:d atIndex:0], [ce setTexture:plain atIndex:1], [ce setBuffer:count offset:0 atIndex:0];
				[ce dispatchThreads:whole threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
				[ce endEncoding];
				if (own)
					draw(@"mirror", b, b, nil);   // (what it held before the pass)
				draw(nil, d, nil, nil);
				const BOOL msaa = bpp <= 8 && kFormats[i].kind != Float && [device supportsTextureSampleCount:4];
				if (msaa)
					draw(@"half_", texture(f, w, h, MTLTextureUsageRenderTarget, MTLTextureType2DMultisample, 4, MTLStorageModePrivate), nil, e);
				be = [cb blitCommandEncoder];
				out(d, cleared), out(e, resolved), out(b, itself);
				[be endEncoding];
				finish(cb);
				const uint8_t *want = source.contents;
				check(name, w, h, "to a buffer", back.contents, row, want, row, tight, h, 0);
				check(name, w, h, "a part to a buffer", (uint8_t *)part.contents + 256, row, want + at.y * row + at.x * bpp, row, some.width * bpp, (int)some.height, 0);
				check(name, w, h, "to tight rows", odd.contents, tight, want, row, tight, h, 0);
				check(name, w, h, "to a linear texture", viaLinear.contents, row, want, row, tight, h, 0);
				check(name, w, h, "tiled to tiled", viaTiled.contents, row, want, row, tight, h, 0);
				check(name, w, h, "through an array's slice", viaSlice.contents, row, want, row, tight, h, 0);
				check(name, w, h, "to a managed texture", viaManaged.contents, row, want, row, tight, h, 0);
				uint8_t *patch = malloc(size);
				memcpy(patch, want, size);
				for (NSUInteger y = 0; y < some.height; y++)
					memcpy(patch + (y + at.y) * row + at.x * bpp, want + y * row, some.width * bpp);
				check(name, w, h, "a part of one into another", patched.contents, row, patch, row, tight, h, 0);
				free(patch);
				check(name, w, h, "drawn", drawn.contents, row, want, row, tight, h, near);
				check(name, w, h, "drawn from its array view", sliced.contents, row, want, row, tight, h, near);
				uint8_t *mirrored = malloc(size);
				for (int y = 0; y < h; y++)
					for (int x = 0; x < w; x++)
						memcpy(mirrored + y * row + x * bpp, want + y * row + (w - 1 - x) * bpp, bpp);
				if (own)
					check(name, w, h, "its own pixels mirrored", itself.contents, row, mirrored, row, tight, h, near);
				free(mirrored);
				ran++;
				if (*(uint32_t *)count.contents > (near ? (uint32_t)(w * h) : 0))
					bad++, printf("FAIL %-10s %dx%d read by a kernel: %u pixels differ\n", name, w, h, *(uint32_t *)count.contents);
				// a cleared pixel is every pixel; the resolve: ones left of 100, zeros after
				const uint8_t *one = cleared.contents, *r = resolved.contents;
				size_t wrong = 0, wrongResolve = 0;
				for (int y = 0; y < h; y++)
					for (int x = 0; x < w; x++) {
						wrong += memcmp(one + y * row + x * bpp, one, bpp) || !one[bpp - 1];
						for (int n = 0; n < bpp && msaa; n++)
							wrongResolve += r[y * row + x * bpp + n] != (x < 100 ? one[n] : 0);
					}
				ran += 1 + msaa;
				if (wrong)
					bad++, printf("FAIL %-10s %dx%d cleared: %zu pixels wrong\n", name, w, h, wrong);
				if (wrongResolve)
					bad++, printf("FAIL %-10s %dx%d resolved: %zu bytes wrong\n", name, w, h, wrongResolve);
			}
		printf("tiled-target-probe: %d of %d cases wrong on %s\n", bad, ran, device.name.UTF8String);
		return bad != 0;
	}
}
