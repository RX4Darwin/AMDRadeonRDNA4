// blend-formats-probe: blending into each colour format, every pixel checked. Two solid quads over a cleared target, the second blended
// over the first. On an RX 9070 XT, R8 and RG8 (Unorm and Snorm) got their neighbour's blue and alpha in every odd column (issue 136,
// 2026-12-22; pvdraw.hpp colourExport): even and odd columns are counted apart. "above 1" wrong in both is the target's blend clamp.
// Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/blend-formats-probe.m -o blend-formats-probe
#import <Metal/Metal.h>
#include <math.h>
#include <stdio.h>
#include <string.h>

enum { N = 64, kRow = 1024 };
enum Kind { U8, S8, U16, S16, F16, RGB10, BGR10, BGRA };

static const struct { const char *name; MTLPixelFormat format; enum Kind kind; int channels; } kFormats[] = {
	{ "R8Unorm", MTLPixelFormatR8Unorm, U8, 1 },          { "RG8Unorm", MTLPixelFormatRG8Unorm, U8, 2 },
	{ "RGBA8Unorm", MTLPixelFormatRGBA8Unorm, U8, 4 },    { "BGRA8Unorm", MTLPixelFormatBGRA8Unorm, BGRA, 4 },
	{ "R8Snorm", MTLPixelFormatR8Snorm, S8, 1 },          { "RG8Snorm", MTLPixelFormatRG8Snorm, S8, 2 },
	{ "RGBA8Snorm", MTLPixelFormatRGBA8Snorm, S8, 4 },    { "RGB10A2Unorm", MTLPixelFormatRGB10A2Unorm, RGB10, 4 },
	{ "BGR10A2Unorm", MTLPixelFormatBGR10A2Unorm, BGR10, 4 }, { "RGBA16Unorm", MTLPixelFormatRGBA16Unorm, U16, 4 },
	{ "R16Snorm", MTLPixelFormatR16Snorm, S16, 1 },       { "RG16Snorm", MTLPixelFormatRG16Snorm, S16, 2 },
	{ "RGBA16Snorm", MTLPixelFormatRGBA16Snorm, S16, 4 }, { "R16Float", MTLPixelFormatR16Float, F16, 1 },
	{ "RG16Float", MTLPixelFormatRG16Float, F16, 2 },     { "RGBA16Float", MTLPixelFormatRGBA16Float, F16, 4 },
};

// blending off; premultiplied over; over; the target's alpha (1 where the format has none); a colour above 1, clamped before it is blended
static const struct { const char *name; BOOL on; MTLBlendFactor src, dst; float second[4]; BOOL apart; MTLBlendFactor srcA, dstA; } kCases[] = {
	{ "off", NO, MTLBlendFactorOne, MTLBlendFactorZero, { 0.5f, 0.25f, 0.3f, 0.5f } },
	{ "one, 1-srcA", YES, MTLBlendFactorOne, MTLBlendFactorOneMinusSourceAlpha, { 0.5f, 0.25f, 0.3f, 0.5f } },
	{ "srcA, 1-srcA", YES, MTLBlendFactorSourceAlpha, MTLBlendFactorOneMinusSourceAlpha, { 0.5f, 0.25f, 0.3f, 0.5f } },
	{ "dstA, 0", YES, MTLBlendFactorDestinationAlpha, MTLBlendFactorZero, { 0.5f, 0.25f, 0.3f, 0.5f } },
	{ "above 1", YES, MTLBlendFactorSourceAlpha, MTLBlendFactorZero, { 1.5f, 0.25f, 1.25f, 0.5f } },
	// alpha by an equation of its own: over with the alpha added up, alpha kept, colour kept
	{ "alpha 1, 1-srcA", YES, MTLBlendFactorSourceAlpha, MTLBlendFactorOneMinusSourceAlpha, { 0.5f, 0.25f, 0.3f, 0.5f }, YES, MTLBlendFactorOne, MTLBlendFactorOneMinusSourceAlpha },
	{ "alpha srcA, 0", YES, MTLBlendFactorOne, MTLBlendFactorZero, { 0.5f, 0.25f, 0.3f, 0.5f }, YES, MTLBlendFactorSourceAlpha, MTLBlendFactorZero },
	{ "alpha 0, 1", YES, MTLBlendFactorOne, MTLBlendFactorZero, { 0.5f, 0.25f, 0.3f, 0.5f }, YES, MTLBlendFactorZero, MTLBlendFactorOne },
	{ "colour 0, 1", YES, MTLBlendFactorZero, MTLBlendFactorOne, { 0.5f, 0.25f, 0.3f, 0.5f }, YES, MTLBlendFactorOne, MTLBlendFactorZero },
};
static const float kFirst[4] = { 0.2f, 0.6f, 0.1f, 1.0f };

static float half(uint16_t h) {
	const int e = h >> 10 & 31, m = h & 1023;
	const float v = e ? ldexpf(1024 + m, e - 25) : ldexpf(m, -24);
	return h >> 15 ? -v : v;
}

static int pixelBytes(enum Kind k, int channels) {
	return k == RGB10 || k == BGR10 || k == BGRA ? 4 : channels * (k == U8 || k == S8 ? 1 : 2);
}

static void decode(const uint8_t *p, enum Kind k, int channels, float out[4]) {
	uint32_t w = 0;
	if (k == RGB10 || k == BGR10) {
		memcpy(&w, p, 4);
		for (int c = 0; c < 3; c++)
			out[k == BGR10 ? 2 - c : c] = (w >> 10 * c & 1023) / 1023.f;
		out[3] = (w >> 30) / 3.f;
		return;
	}
	for (int c = 0; c < channels; c++) {
		uint16_t v = p[c];
		if (k == U16 || k == S16 || k == F16)
			memcpy(&v, p + 2 * c, 2);
		out[k == BGRA && c < 3 ? 2 - c : c] = k == U16 ? v / 65535.f : k == S16 ? (int16_t)v / 32767.f : k == F16 ? half(v) : k == S8 ? (int8_t)v / 127.f : v / 255.f;
	}
}

static float factor(MTLBlendFactor f, float srcA, float dstA) {
	return f == MTLBlendFactorOne ? 1 : f == MTLBlendFactorSourceAlpha ? srcA : f == MTLBlendFactorOneMinusSourceAlpha ? 1 - srcA :
	       f == MTLBlendFactorDestinationAlpha ? dstA : 0;
}

int main(void) {
	@autoreleasepool {
		id<MTLDevice> device = MTLCreateSystemDefaultDevice();
		id<MTLCommandQueue> queue = [device newCommandQueue];
		NSError *error = nil;
		id<MTLLibrary> library = [device newLibraryWithSource:@"#include <metal_stdlib>\nusing namespace metal;\n"
		                                                       "vertex float4 v(uint i [[vertex_id]]) { return float4(i == 1 ? 3 : -1, i == 2 ? 3 : -1, 0, 1); }\n"
		                                                       "fragment float4 f(constant float4 &c [[buffer(0)]]) { return c; }"
		                                              options:nil error:&error];
		if (!library)
			return printf("library: %s\n", error.localizedDescription.UTF8String), 2;
		printf("%s\n", device.name.UTF8String);
		int bad = 0, ran = 0;
		for (size_t i = 0; i < sizeof kFormats / sizeof *kFormats; i++)
			for (size_t k = 0; k < sizeof kCases / sizeof *kCases; k++) {
				const enum Kind kind = kFormats[i].kind;
				const int channels = kFormats[i].channels, bytes = pixelBytes(kind, channels);
				MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
				pd.vertexFunction = [library newFunctionWithName:@"v"];
				pd.fragmentFunction = [library newFunctionWithName:@"f"];
				MTLRenderPipelineColorAttachmentDescriptor *a = pd.colorAttachments[0];
				a.pixelFormat = kFormats[i].format;
				a.blendingEnabled = kCases[k].on;
				a.sourceRGBBlendFactor = a.sourceAlphaBlendFactor = kCases[k].src;
				a.destinationRGBBlendFactor = a.destinationAlphaBlendFactor = kCases[k].dst;
				if (kCases[k].apart)
					a.sourceAlphaBlendFactor = kCases[k].srcA, a.destinationAlphaBlendFactor = kCases[k].dstA;
				id<MTLRenderPipelineState> second = [device newRenderPipelineStateWithDescriptor:pd error:&error];
				a.blendingEnabled = NO;
				id<MTLRenderPipelineState> first = [device newRenderPipelineStateWithDescriptor:pd error:&error];
				MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:kFormats[i].format width:N height:N mipmapped:NO];
				td.storageMode = MTLStorageModePrivate;
				td.usage = MTLTextureUsageRenderTarget;
				id<MTLTexture> target = [device newTextureWithDescriptor:td];
				id<MTLBuffer> rows = [device newBufferWithLength:kRow * N options:MTLResourceStorageModeShared];
				if (!first || !second || !target) {
					bad++, printf("FAIL %-13s %-13s not created: %s\n", kFormats[i].name, kCases[k].name, error.localizedDescription.UTF8String);
					continue;
				}
				id<MTLCommandBuffer> cb = [queue commandBuffer];
				MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
				rp.colorAttachments[0].texture = target;
				rp.colorAttachments[0].loadAction = MTLLoadActionClear;
				rp.colorAttachments[0].storeAction = MTLStoreActionStore;
				id<MTLRenderCommandEncoder> re = [cb renderCommandEncoderWithDescriptor:rp];
				[re setRenderPipelineState:first];
				[re setFragmentBytes:kFirst length:16 atIndex:0];
				[re drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
				[re setRenderPipelineState:second];
				[re setFragmentBytes:kCases[k].second length:16 atIndex:0];
				[re drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
				[re endEncoding];
				id<MTLBlitCommandEncoder> be = [cb blitCommandEncoder];
				[be copyFromTexture:target sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(N, N, 1) toBuffer:rows
				    destinationOffset:0 destinationBytesPerRow:kRow destinationBytesPerImage:0];
				[be endEncoding];
				[cb commit];
				[cb waitUntilCompleted];
				ran++;
				if (cb.error) {
					bad++, printf("FAIL %-13s %-13s %s\n", kFormats[i].name, kCases[k].name, cb.error.localizedDescription.UTF8String);
					continue;
				}
				float want[4];
				const float low = kind == S8 || kind == S16 ? -1 : 0, dstA = channels == 4 ? kFirst[3] : 1;
				for (int c = 0; c < 4; c++) {
					float s = kCases[k].second[c];
					if (kind != F16)
						s = fminf(fmaxf(s, low), 1);
					const float srcA = kCases[k].second[3];
					const BOOL own = c == 3 && kCases[k].apart;
					want[c] = kCases[k].on ? s * factor(own ? kCases[k].srcA : kCases[k].src, srcA, dstA) +
					                         kFirst[c] * factor(own ? kCases[k].dstA : kCases[k].dst, srcA, dstA) : s;
					if (kind != F16)
						want[c] = fminf(fmaxf(want[c], low), 1);
				}
				int wrong[2] = { 0, 0 };
				float seen[4] = { 0 };
				for (int y = 0; y < N; y++)
					for (int x = 0; x < N; x++) {
						float got[4] = { 0 };
						BOOL off = NO;
						decode((const uint8_t *)rows.contents + y * kRow + x * bytes, kind, channels, got);
						for (int c = 0; c < channels; c++)
							off |= fabsf(got[c] - want[c]) > (c == 3 && (kind == RGB10 || kind == BGR10) ? 0.17f : 0.012f);
						if (off && !wrong[x & 1]++)
							memcpy(seen, got, sizeof seen);
					}
				if (wrong[0] || wrong[1]) {
					bad++, printf("FAIL %-13s %-13s wrong: %d of %d in even columns, %d in odd; e.g. %.3f %.3f %.3f %.3f, not %.3f %.3f %.3f %.3f\n", kFormats[i].name,
					              kCases[k].name, wrong[0], N * N / 2, wrong[1], seen[0], seen[1], seen[2], seen[3], want[0], want[1], want[2], want[3]);
				} else {
					printf("ok   %-13s %s\n", kFormats[i].name, kCases[k].name);
				}
			}
		printf("%d of %d cases wrong\n", bad, ran);
		return bad != 0;
	}
}
