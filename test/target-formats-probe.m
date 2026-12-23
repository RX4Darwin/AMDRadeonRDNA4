// target-formats-probe: integer, 16-bit unorm and alpha-only colour attachments, cleared and drawn into, and the clears of a layered pass that
// starts at a slice other than 0; every pixel, read back through a blit, against the CPU's. Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/target-formats-probe.m -o target-formats-probe
#import <Metal/Metal.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
// the left half only, so that the right one keeps the clear
"vertex float4 vs(uint v [[vertex_id]]) { const float2 p[6] = { {-1,-1}, {0,-1}, {-1,1}, {0,-1}, {0,1}, {-1,1} }; return float4(p[v], 0, 1); }\n"
"#define OUT(name, type) fragment type##4 name(constant int4 &c [[buffer(0)]]) { return type##4(c); }\n"
"OUT(as_uint, uint) OUT(as_int, int) OUT(as_ushort, ushort) OUT(as_short, short)\n"
"fragment float4 as_float(constant int4 &c [[buffer(0)]]) { return float4(c) / 255; }\n";

enum { kSize = 40 };
static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLLibrary> gLibrary;
static int gWrong, gCases;

// A pixel of n channels of `bits`: 'u' and 's' integers as they are, 'n' unorm of value / 255, 'a' its alpha only, 'p' 10_10_10_2 integers
static uint32_t pixelOf(char kind, int n, int bits, const int v[4], uint8_t out[16])
{
	uint64_t acc[2] = { 0, 0 };
	if (kind == 'p') {
		const uint32_t w = (uint32_t)v[0] | (uint32_t)v[1] << 10 | (uint32_t)v[2] << 20 | (uint32_t)v[3] << 30;
		memcpy(out, &w, 4);
		return 4;
	}
	for (int k = 0; k < n; k++) {
		const int c = kind == 'a' ? v[3] : v[k];
		const uint32_t x = kind == 'n' || kind == 'a' ? (uint32_t)lrint(c / 255.0 * ((1u << bits) - 1)) : (uint32_t)c;
		acc[k * bits / 64] |= (uint64_t)(bits == 32 ? x : x & ((1u << bits) - 1)) << k * bits % 64;
	}
	memcpy(out, acc, 16);
	return (uint32_t)(n * bits / 8);
}

static void check(const char *name, MTLPixelFormat format, char kind, int n, int bits, NSString *fragment, MTLStorageMode storage, int slices, int first)
{
	const BOOL sgn = kind == 's';
	const int clear[4] = { sgn ? -100 : 200, 3, sgn ? 127 : 255, kind == 'p' ? 2 : sgn ? -128 : 77 }, draw[4] = { 17, sgn ? -5 : 250, 0, kind == 'p' ? 1 : sgn ? -1 : 99 };
	uint8_t want[2][16];
	const uint32_t bpp = pixelOf(kind, n, bits, clear, want[0]);
	pixelOf(kind, n, bits, draw, want[1]);
	gCases++;
	NSError *error = nil;
	MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
	pd.vertexFunction = [gLibrary newFunctionWithName:@"vs"], pd.fragmentFunction = [gLibrary newFunctionWithName:fragment];
	pd.colorAttachments[0].pixelFormat = format;
	id<MTLRenderPipelineState> p = [gDevice newRenderPipelineStateWithDescriptor:pd error:&error];
	MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:kSize height:kSize mipmapped:NO];
	td.usage = MTLTextureUsageRenderTarget, td.storageMode = storage;
	if (slices > 1) td.textureType = MTLTextureType2DArray, td.arrayLength = (NSUInteger)slices;
	id<MTLTexture> t = [gDevice newTextureWithDescriptor:td];
	const NSUInteger row = 1024, image = row * kSize;
	id<MTLBuffer> out = [gDevice newBufferWithLength:image * (NSUInteger)slices options:MTLResourceStorageModeShared];
	if (!p || !t) { printf("FAIL %s: %s\n", name, p ? "no texture" : error.localizedDescription.UTF8String), gWrong++; return; }
	id<MTLCommandBuffer> b = [gQueue commandBuffer];
	const double before = 1;
	if (slices > 1)   // every slice to ones first, so that one the pass must leave shows
		for (int s = 0; s < slices; s++) {
			MTLRenderPassDescriptor *fill = [MTLRenderPassDescriptor renderPassDescriptor];
			fill.colorAttachments[0].texture = t, fill.colorAttachments[0].slice = (NSUInteger)s;
			fill.colorAttachments[0].loadAction = MTLLoadActionClear, fill.colorAttachments[0].storeAction = MTLStoreActionStore;
			fill.colorAttachments[0].clearColor = MTLClearColorMake(before, before, before, before);
			[[b renderCommandEncoderWithDescriptor:fill] endEncoding];
		}
	const double unit = kind == 'n' || kind == 'a' ? 255 : 1;
	MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
	pass.colorAttachments[0].texture = t, pass.colorAttachments[0].slice = (NSUInteger)first;
	pass.colorAttachments[0].loadAction = MTLLoadActionClear, pass.colorAttachments[0].storeAction = MTLStoreActionStore;
	pass.colorAttachments[0].clearColor = MTLClearColorMake(clear[0] / unit, clear[1] / unit, clear[2] / unit, clear[3] / unit);
	const int layers = slices > 1 ? slices - first - 1 : 1;   // (the last slice left alone)
	if (slices > 1) pass.renderTargetArrayLength = (NSUInteger)layers;
	id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:pass];
	[e setRenderPipelineState:p], [e setFragmentBytes:draw length:sizeof draw atIndex:0];
	[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:6];   // (into the pass's first layer)
	[e endEncoding];
	id<MTLBlitCommandEncoder> c = [b blitCommandEncoder];
	for (int s = 0; s < slices; s++)
		[c copyFromTexture:t sourceSlice:(NSUInteger)s sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(kSize, kSize, 1)
		          toBuffer:out destinationOffset:image * (NSUInteger)s destinationBytesPerRow:row destinationBytesPerImage:image];
	[c endEncoding];
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[b addCompletedHandler:^(id<MTLCommandBuffer> x) { dispatch_semaphore_signal(done); }];
	[b commit];
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) || b.status != MTLCommandBufferStatusCompleted) {
		printf("FAIL %s: did not finish: %s\n", name, b.error.localizedDescription.UTF8String), gWrong++;
		return;
	}
	const int ones[4] = { 1, 1, 1, 1 }, full[4] = { 255, 255, 255, 255 };
	uint8_t untouched[16];
	pixelOf(kind, n, bits, unit > 1 ? full : ones, untouched);
	int bad = 0;
	char what[160] = "";
	for (int s = 0; s < slices; s++)
		for (int i = 0; i < kSize * kSize; i++) {
			const uint8_t *px = (const uint8_t *)out.contents + image * (NSUInteger)s + row * (NSUInteger)(i / kSize) + bpp * (uint32_t)(i % kSize);
			const uint8_t *w = s < first || s >= first + layers ? untouched : s == first && i % kSize < kSize / 2 ? want[1] : want[0];
			int off = 0;   // (a unorm may be one step off)
			for (uint32_t k = 0; k < bpp; k++) off |= px[k] != w[k];
			if (off && kind == 'n' && bits == 16)
				for (uint32_t k = off = 0; k < bpp / 2; k++) off |= abs(((const uint16_t *)px)[k] - ((const uint16_t *)w)[k]) > 1;
			if (off && !bad++)
				snprintf(what, sizeof what, "slice %d pixel %d,%d: %02x%02x%02x%02x, not %02x%02x%02x%02x", s, i % kSize, i / kSize, px[0], px[1], px[2], px[3], w[0], w[1], w[2], w[3]);
		}
	gWrong += bad != 0;
	printf("%s %s", bad ? "FAIL" : "ok  ", name);
	if (bad) printf(": %d pixels, first %s", bad, what);
	printf("\n");
}

int main(void)
{
	NSError *error = nil;
	gDevice = MTLCreateSystemDefaultDevice(), gQueue = [gDevice newCommandQueue];
	gLibrary = [gDevice newLibraryWithSource:kSource options:nil error:&error];
	if (!gLibrary) { printf("FAIL no library: %s\n", error.localizedDescription.UTF8String); return 1; }
	static const struct { const char *name; MTLPixelFormat format; char kind; int n, bits; const char *fragment; } kFormats[] = {
		{ "R8Uint", 13, 'u', 1, 8, "as_uint" }, { "R8Sint", 14, 's', 1, 8, "as_int" }, { "RG8Uint", 33, 'u', 2, 8, "as_uint" }, { "RG8Sint", 34, 's', 2, 8, "as_short" },
		{ "RGBA8Uint", 73, 'u', 4, 8, "as_uint" }, { "RGBA8Uint, ushort4", 73, 'u', 4, 8, "as_ushort" },
		{ "RGBA8Sint", 74, 's', 4, 8, "as_int" }, { "RGBA8Sint, short4", 74, 's', 4, 8, "as_short" },
		{ "R16Uint", 23, 'u', 1, 16, "as_uint" }, { "R16Sint", 24, 's', 1, 16, "as_short" }, { "RG16Uint", 63, 'u', 2, 16, "as_ushort" }, { "RG16Sint", 64, 's', 2, 16, "as_int" },
		{ "RGBA16Uint", 113, 'u', 4, 16, "as_uint" }, { "RGBA16Uint, ushort4", 113, 'u', 4, 16, "as_ushort" }, { "RGBA16Sint, short4", 114, 's', 4, 16, "as_short" },
		{ "R32Uint", 53, 'u', 1, 32, "as_uint" }, { "R32Sint", 54, 's', 1, 32, "as_int" }, { "RG32Uint", 103, 'u', 2, 32, "as_uint" }, { "RG32Sint", 104, 's', 2, 32, "as_int" },
		{ "RGBA32Uint", 123, 'u', 4, 32, "as_uint" }, { "RGBA32Sint", 124, 's', 4, 32, "as_int" }, { "RGB10A2Uint", 91, 'p', 4, 10, "as_uint" },
		{ "R16Unorm", 20, 'n', 1, 16, "as_float" }, { "RG16Unorm", 60, 'n', 2, 16, "as_float" }, { "RGBA16Unorm", 110, 'n', 4, 16, "as_float" }, { "A8Unorm", 1, 'a', 1, 8, "as_float" } };
	for (size_t i = 0; i < sizeof kFormats / sizeof kFormats[0]; i++)
		for (int shared = 0; shared < 2; shared++) @autoreleasepool {
			char name[64];
			snprintf(name, sizeof name, "%s%s", kFormats[i].name, shared ? ", shared" : "");
			check(name, kFormats[i].format, kFormats[i].kind, kFormats[i].n, kFormats[i].bits, @(kFormats[i].fragment), shared ? MTLStorageModeShared : MTLStorageModePrivate, 1, 0);
		}
	for (int first = 0; first < 3; first++) @autoreleasepool {
		char name[64];
		snprintf(name, sizeof name, "a layered clear from slice %d, RGBA8Uint", first);
		check(name, MTLPixelFormatRGBA8Uint, 'u', 4, 8, @"as_uint", MTLStorageModePrivate, 6, first);
		snprintf(name, sizeof name, "a layered clear from slice %d, RGBA16Unorm", first);
		check(name, MTLPixelFormatRGBA16Unorm, 'n', 4, 16, @"as_float", MTLStorageModePrivate, 6, first);
	}
	printf("%d of %d cases wrong\n", gWrong, gCases);
	return gWrong != 0;
}
