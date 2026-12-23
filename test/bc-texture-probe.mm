// bc-texture-probe: every BC format sampled by the card, against a decoder on the CPU (test/ref/bc.h; issue 135). Random blocks in 22x14
// textures of 4 levels (the last ones smaller than a block), in by replaceRegion:, by a blit from a buffer (whole, and one block into the
// middle), by a copy from another texture; as arrays and cubes; sampled by a draw texel by
// texel (an array's or cube's level through a view of it), and back as blocks. BC4 and BC5 signed and
// BC6H by blocks whose values are known. Exit 1 on a wrong texel.
//
//   clang++ -std=c++17 -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -Itest/ref -framework Metal -framework Foundation
//           test/bc-texture-probe.mm -o bc-texture-probe
#import <Metal/Metal.h>
#include <algorithm>
#include <array>
#include <cmath>
#include <vector>

#include "bc.h"

static int bad, checked;
static id<MTLDevice> device;
static id<MTLCommandQueue> queue;
static id<MTLRenderPipelineState> reads[2];   // of a 2D texture, of an array

enum { W = 22, H = 14, LEVELS = 4 };

static NSUInteger side(NSUInteger n, NSUInteger level) { return std::max<NSUInteger>(n >> level, 1); }
static NSUInteger blocks(NSUInteger n) { return (n + 3) / 4; }

static void run(void (^encode)(id<MTLCommandBuffer>)) {
	id<MTLCommandBuffer> cb = [queue commandBuffer];
	encode(cb);
	[cb commit];
	[cb waitUntilCompleted];
	if (cb.error)
		printf("command buffer: %s\n", cb.error.localizedDescription.UTF8String), bad++;
}

// Every texel of `level` (of slice `slice` of an array), as the shader reads it.
static std::vector<float> texels(id<MTLTexture> t, NSUInteger level, NSUInteger slice) {
	const NSUInteger w = side(t.width, level), h = side(t.height, level);
	id<MTLBuffer> out = [device newBufferWithLength:w * h * 16 options:MTLResourceStorageModeShared];
	const bool array = t.textureType == MTLTextureType2DArray;
	const std::array<uint32_t, 2> at = { array ? 0 : uint32_t(level), uint32_t(slice) };
	if (array)
		t = [t newTextureViewWithPixelFormat:t.pixelFormat textureType:t.textureType levels:NSMakeRange(level, 1) slices:NSMakeRange(0, t.arrayLength)];
	MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA32Float width:w height:h mipmapped:NO];
	d.usage = MTLTextureUsageRenderTarget, d.storageMode = MTLStorageModePrivate;
	id<MTLTexture> target = [device newTextureWithDescriptor:d];
	run(^(id<MTLCommandBuffer> cb) {
		MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor new];
		pass.colorAttachments[0].texture = target, pass.colorAttachments[0].loadAction = MTLLoadActionClear;
		id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass];
		[e setRenderPipelineState:reads[array]];
		[e setFragmentTexture:t atIndex:0];
		[e setFragmentBytes:at.data() length:sizeof at atIndex:0];
		[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
		[e endEncoding];
		id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
		[b copyFromTexture:target sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(w, h, 1) toBuffer:out
		    destinationOffset:0 destinationBytesPerRow:w * 16 destinationBytesPerImage:0];
		[b endEncoding];
	});
	const float *f = (const float *)out.contents;
	return std::vector<float>(f, f + w * h * 4);
}

static double linear(double c) { return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4); }

// `level` of `t` against the blocks it should hold.
static void compare(const char *how, id<MTLTexture> t, NSUInteger level, NSUInteger slice, const std::vector<uint8_t> &data, NSUInteger blockBytes) {
	const NSUInteger w = side(t.width, level), h = side(t.height, level), f = t.pixelFormat;
	const bool srgb = f == 131 || f == 133 || f == 135 || f == 153;
	const std::vector<float> got = texels(t, level, slice);
	int wrong = 0;
	double worst = 0;
	for (NSUInteger y = 0; y < h; y++)
		for (NSUInteger x = 0; x < w; x++) {
			uint8_t out[16][4];
			bcDecode(unsigned(f), &data[(y / 4 * blocks(w) + x / 4) * blockBytes], out);
			for (int c = 0; c < 4; c++) {
				const double v = out[y % 4 * 4 + x % 4][c] / 255.0, want = srgb && c < 3 ? linear(v) : v, off = fabs(got[(y * w + x) * 4 + c] - want);
				worst = std::max(worst, off);
				wrong += !(off <= 0.025);   // (the decoder rounds to 8 bits twice, GPUs do not: up to 0.016 on Apple's; a block out of place is off by far more)
			}
		}
	checked++;
	if (wrong)
		printf("format %lu, %s, level %lu slice %lu: %d of %lu values wrong, the worst by %.3f\n", (unsigned long)f, how, (unsigned long)level,
		       (unsigned long)slice, wrong, (unsigned long)(w * h * 4), worst), bad++;
}

static MTLTextureDescriptor *descriptor(MTLPixelFormat f, MTLTextureType type, NSUInteger w, NSUInteger h, MTLStorageMode storage) {
	MTLTextureDescriptor *d = [MTLTextureDescriptor new];
	d.textureType = type, d.pixelFormat = f, d.width = w, d.height = h, d.mipmapLevelCount = LEVELS;
	d.arrayLength = type == MTLTextureType2DArray ? 3 : 1;
	d.usage = MTLTextureUsageShaderRead, d.storageMode = storage;
	return d;
}

static void format(MTLPixelFormat f) {
	const NSUInteger bb = f == 130 || f == 131 || f == 140 ? 8 : 16;
	auto random = [&](NSUInteger w, NSUInteger h) {
		std::vector<uint8_t> v(blocks(w) * blocks(h) * bb);
		arc4random_buf(v.data(), v.size());
		for (size_t i = 0; bb == 16 && f >= 152 && i < v.size(); i += 16)   // (BC7: a mode, not the reserved one)
			v[i] |= uint8_t(1u << arc4random_uniform(8));
		return v;
	};
	std::vector<uint8_t> level[LEVELS];
	id<MTLTexture> managed = [device newTextureWithDescriptor:descriptor(f, MTLTextureType2D, W, H, MTLStorageModeManaged)];
	id<MTLTexture> mine = [device newTextureWithDescriptor:descriptor(f, MTLTextureType2D, W, H, MTLStorageModePrivate)];
	id<MTLTexture> copy = [device newTextureWithDescriptor:descriptor(f, MTLTextureType2D, W, H, MTLStorageModePrivate)];
	id<MTLTexture> array = [device newTextureWithDescriptor:descriptor(f, MTLTextureType2DArray, W, H, MTLStorageModePrivate)];
	id<MTLTexture> cube = [device newTextureWithDescriptor:descriptor(f, MTLTextureTypeCube, 16, 16, MTLStorageModePrivate)];
	if (!managed || !mine || !copy || !array || !cube) {
		printf("format %lu: a texture was refused\n", (unsigned long)f), bad++;
		return;
	}
	for (NSUInteger l = 0; l < LEVELS; l++) {
		const NSUInteger w = side(W, l), h = side(H, l), row = blocks(w) * bb;
		level[l] = random(w, h);
		[managed replaceRegion:MTLRegionMake2D(0, 0, w, h) mipmapLevel:l withBytes:level[l].data() bytesPerRow:row];
		id<MTLBuffer> up = [device newBufferWithBytes:level[l].data() length:level[l].size() options:MTLResourceStorageModeShared];
		run(^(id<MTLCommandBuffer> cb) {
			id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
			[b copyFromBuffer:up sourceOffset:0 sourceBytesPerRow:row sourceBytesPerImage:0 sourceSize:MTLSizeMake(w, h, 1) toTexture:mine
			    destinationSlice:0 destinationLevel:l destinationOrigin:MTLOriginMake(0, 0, 0)];
			[b endEncoding];
		});
		compare("replaceRegion", managed, l, 0, level[l], bb);
		compare("from a buffer", mine, l, 0, level[l], bb);
	}
	run(^(id<MTLCommandBuffer> cb) {
		id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
		[b copyFromTexture:mine toTexture:copy];
		[b endEncoding];
	});
	for (NSUInteger l = 0; l < LEVELS; l++)
		compare("from a texture", copy, l, 0, level[l], bb);
	// one block into the middle, by both ways in
	const std::vector<uint8_t> one = random(4, 4);
	id<MTLBuffer> up = [device newBufferWithBytes:one.data() length:bb options:MTLResourceStorageModeShared];
	[managed replaceRegion:MTLRegionMake2D(8, 4, 4, 4) mipmapLevel:0 withBytes:one.data() bytesPerRow:bb];
	run(^(id<MTLCommandBuffer> cb) {
		id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
		[b copyFromBuffer:up sourceOffset:0 sourceBytesPerRow:bb sourceBytesPerImage:0 sourceSize:MTLSizeMake(4, 4, 1) toTexture:mine
		    destinationSlice:0 destinationLevel:0 destinationOrigin:MTLOriginMake(8, 4, 0)];
		[b endEncoding];
	});
	memcpy(&level[0][(blocks(W) + 2) * bb], one.data(), bb);
	compare("one block replaced", managed, 0, 0, level[0], bb);
	compare("one block blitted", mine, 0, 0, level[0], bb);
	// the blocks back
	id<MTLBuffer> down = [device newBufferWithLength:level[0].size() options:MTLResourceStorageModeShared];
	run(^(id<MTLCommandBuffer> cb) {
		id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
		[b copyFromTexture:mine sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(W, H, 1) toBuffer:down
		    destinationOffset:0 destinationBytesPerRow:blocks(W) * bb destinationBytesPerImage:0];
		[b endEncoding];
	});
	std::vector<uint8_t> back(level[0].size());
	[managed getBytes:back.data() bytesPerRow:blocks(W) * bb fromRegion:MTLRegionMake2D(0, 0, W, H) mipmapLevel:0];
	checked += 2;
	if (back != level[0])
		printf("format %lu: getBytes gives other blocks\n", (unsigned long)f), bad++;
	if (memcmp(down.contents, level[0].data(), level[0].size()))
		printf("format %lu: a blit to a buffer gives other blocks\n", (unsigned long)f), bad++;
	// arrays and cubes
	for (id<MTLTexture> t in @[ array, cube ]) {
		id<MTLTexture> seen = t == cube ? [cube newTextureViewWithPixelFormat:f textureType:MTLTextureType2DArray levels:NSMakeRange(0, LEVELS)
		                                                                slices:NSMakeRange(0, 6)] : array;
		for (NSUInteger s = 0; s < (t == cube ? 6 : 3); s++)
			for (NSUInteger l = 0; l < LEVELS; l++) {
				const NSUInteger w = side(t.width, l), h = side(t.height, l), row = blocks(w) * bb;
				const std::vector<uint8_t> v = random(w, h);
				id<MTLBuffer> from = [device newBufferWithBytes:v.data() length:v.size() options:MTLResourceStorageModeShared];
				run(^(id<MTLCommandBuffer> cb) {
					id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
					[b copyFromBuffer:from sourceOffset:0 sourceBytesPerRow:row sourceBytesPerImage:row * blocks(h) sourceSize:MTLSizeMake(w, h, 1)
					          toTexture:t destinationSlice:s destinationLevel:l destinationOrigin:MTLOriginMake(0, 0, 0)];
					[b endEncoding];
				});
				compare(t == cube ? "a cube's face" : "an array's slice", seen, l, s, v, bb);
			}
	}
}

// One block over a 4x4 texture, all of whose texels are `want`.
static void known(MTLPixelFormat f, const char *what, const std::vector<uint8_t> &block, std::vector<float> want) {
	MTLTextureDescriptor *d = descriptor(f, MTLTextureType2D, 4, 4, MTLStorageModeManaged);
	d.mipmapLevelCount = 1;
	id<MTLTexture> t = [device newTextureWithDescriptor:d];
	checked++;
	if (!t) {
		printf("format %lu: refused\n", (unsigned long)f), bad++;
		return;
	}
	[t replaceRegion:MTLRegionMake2D(0, 0, 4, 4) mipmapLevel:0 withBytes:block.data() bytesPerRow:block.size()];
	const std::vector<float> got = texels(t, 0, 0);
	for (int i = 0; i < 64; i++)
		if (!(fabsf(got[i] - want[i % 4]) <= 0.01f * std::max(1.0f, fabsf(want[i % 4])))) {
			printf("%s: texel %d channel %d is %g, not %g\n", what, i / 4, i % 4, got[i], want[i % 4]), bad++;
			return;
		}
}

int main() {
	@autoreleasepool {
		device = MTLCreateSystemDefaultDevice(), queue = [device newCommandQueue];
		NSError *err = nil;
		id<MTLLibrary> lib = [device newLibraryWithSource:
		    @"#include <metal_stdlib>\nusing namespace metal;\nconstexpr sampler s(filter::nearest, mip_filter::nearest);\n"
		     "vertex float4 v(uint i [[vertex_id]]) { return float4(i == 1 ? 3 : -1, i == 2 ? 3 : -1, 0, 1); }\n"
		     "fragment float4 r2(float4 p [[position]], texture2d<float> t [[texture(0)]], constant uint *at [[buffer(0)]])"
		     " { return t.sample(s, p.xy / float2(t.get_width(at[0]), t.get_height(at[0])), level(at[0])); }\n"
		     "fragment float4 ra(float4 p [[position]], texture2d_array<float> t [[texture(0)]], constant uint *at [[buffer(0)]])"
		     " { return t.read(uint2(p.xy), at[1]); }" options:nil error:&err];
		NSString *names[] = { @"r2", @"ra" };
		MTLRenderPipelineDescriptor *pipeline = [MTLRenderPipelineDescriptor new];
		pipeline.vertexFunction = [lib newFunctionWithName:@"v"], pipeline.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA32Float;
		for (int i = 0; i < 2; i++) {
			pipeline.fragmentFunction = [lib newFunctionWithName:names[i]];
			if (!(reads[i] = lib ? [device newRenderPipelineStateWithDescriptor:pipeline error:&err] : nil)) {
				printf("not run: %s\n", err.localizedDescription.UTF8String);
				return 2;
			}
		}
		printf("%s, supportsBCTextureCompression %d\n", device.name.UTF8String, device.supportsBCTextureCompression);
		for (NSUInteger f : { 130, 131, 132, 133, 134, 135, 140, 142, 152, 153 })
			@autoreleasepool { format(MTLPixelFormat(f)); }
		// signed: the end points 127 and -127, every index 0 or 1
		const std::vector<uint8_t> plus = { 0x7f, 0x81, 0, 0, 0, 0, 0, 0 }, minus = { 0x81, 0x7f, 0, 0, 0, 0, 0, 0 };
		known(MTLPixelFormatBC4_RSnorm, "BC4 snorm, +1", plus, { 1, 0, 0, 1 });
		known(MTLPixelFormatBC4_RSnorm, "BC4 snorm, -1", minus, { -1, 0, 0, 1 });
		std::vector<uint8_t> two = plus;
		two.insert(two.end(), minus.begin(), minus.end());
		known(MTLPixelFormatBC5_RGSnorm, "BC5 snorm, (+1, -1)", two, { 1, -1, 0, 1 });
		// BC6H, mode 11 (5 bits 00011, then six 10-bit end points, 4-bit indices): all end points the largest
		auto bc6 = [](uint64_t end) {
			std::vector<uint8_t> b(16);
			unsigned __int128 v = 3;
			for (int i = 0; i < 6; i++)
				v |= (unsigned __int128)end << (5 + 10 * i);
			memcpy(b.data(), &v, 16);
			return b;
		};
		known(MTLPixelFormatBC6H_RGBUfloat, "BC6H unsigned, the largest", bc6(0x3ff), { 65504, 65504, 65504, 1 });
		known(MTLPixelFormatBC6H_RGBUfloat, "BC6H unsigned, 0", bc6(0), { 0, 0, 0, 1 });
		known(MTLPixelFormatBC6H_RGBFloat, "BC6H signed, the largest", bc6(0x1ff), { 65504, 65504, 65504, 1 });
		known(MTLPixelFormatBC6H_RGBFloat, "BC6H signed, the smallest", bc6(0x201), { -65504, -65504, -65504, 1 });
		printf("bc-texture-probe: %d of %d checks failed\n", bad, checked);
		return bad ? 1 : 0;
	}
}
