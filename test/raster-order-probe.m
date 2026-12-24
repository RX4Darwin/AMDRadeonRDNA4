// raster-order-probe: [[raster_order_group(n)]]. Overlapping rectangles, each fragment replaces its pixel's value in a buffer or texture by
// value * 31 + the rectangle's number + 1: a lost, repeated or swapped fragment changes the result. Checked at every pixel against the same
// done on the CPU in the order drawn. Every index comes from the pixel's position in a target of the buffer's or texture's size, so all
// accesses are in bounds. Lightest cases first; no answer within 10 s ends it. Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/raster-order-probe.m -o raster-order-probe
//   raster-order-probe [first case [last case]]
#import <Metal/Metal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"struct V { float4 position [[position]]; uint id [[flat]]; float shade; };\n"
"struct Size { uint width, height, first; };\n"
// rectangle `id` as two triangles: of instance `id`, or of the vertices from 6 id on
"vertex V vs(uint vid [[vertex_id]], uint iid [[instance_id]], constant uint4 *rects [[buffer(0)]], constant Size &s [[buffer(1)]]) {\n"
"	const uint id = s.first + iid + vid / 6, corner = \"\\0\\1\\2\\2\\1\\3\"[vid % 6];\n"
"	const uint4 r = rects[id];\n"
"	const float2 p = float2(corner & 1 ? r.z : r.x, corner & 2 ? r.w : r.y) / float2(s.width, s.height);\n"
"	return { float4(p.x * 2 - 1, 1 - p.y * 2, 0, 1), id, p.x };\n"
"}\n"
// the whole target as one triangle
"vertex V vs_whole(uint vid [[vertex_id]], uint iid [[instance_id]], constant Size &s [[buffer(1)]]) {\n"
"	return { float4(float2((vid << 1) & 2, vid & 2) * 2 - 1, 0, 1), s.first + iid, float(vid) };\n"
"}\n"
// its lower left half: no two triangles that share an edge, on which a multisampled pixel belongs to both, and nothing past the target's
// border, where the card may cut a triangle into two such
"vertex V vs_half(uint vid [[vertex_id]], uint iid [[instance_id]], constant Size &s [[buffer(1)]]) {\n"
"	return { float4(float2(vid & 1, vid >> 1) * 2 - 1, 0, 1), s.first + iid, float(vid) };\n"
"}\n"
"#define AT (uint(in.position.y) * s.width + uint(in.position.x))\n"
"fragment void fs_buffer(V in [[stage_in]], constant Size &s [[buffer(1)]], device uint *b [[buffer(0), raster_order_group(0)]]) {\n"
"	b[AT] = b[AT] * 31 + in.id + 1;\n"
"}\n"
"fragment float4 fs_colour(V in [[stage_in]], constant Size &s [[buffer(1)]], device uint *b [[buffer(0), raster_order_group(0)]]) {\n"
"	b[AT] = b[AT] * 31 + in.id + 1;\n"
"	return float4(1);\n"
"}\n"
"fragment void fs_texture(V in [[stage_in]], texture2d<uint, access::read_write> t [[texture(0), raster_order_group(0)]]) {\n"
"	const uint2 p = uint2(in.position.xy);\n"
"	t.write(uint4(t.read(p).x * 31 + in.id + 1), p);\n"
"}\n"
// two groups; the buffer's value takes in the texture's, so both have to be in order
"fragment void fs_groups(V in [[stage_in]], constant Size &s [[buffer(1)]], device uint *b [[buffer(0), raster_order_group(1)]],\n"
"                        texture2d<uint, access::read_write> t [[texture(0), raster_order_group(0)]]) {\n"
"	const uint2 p = uint2(in.position.xy);\n"
"	const uint v = t.read(p).x * 31 + in.id + 1;\n"
"	t.write(uint4(v), p);\n"
"	b[AT] = b[AT] * 31 + v;\n"
"}\n"
// of three rectangles one is discarded before it writes, one after; the colour is of the last one kept
"fragment uint fs_discard(V in [[stage_in]], constant Size &s [[buffer(1)]], device uint *b [[buffer(0), raster_order_group(0)]]) {\n"
"	if (in.id % 3 == 1) discard_fragment();\n"
"	const uint v = b[AT] * 31 + in.id + 1;\n"
"	b[AT] = v;\n"
"	if (in.id % 3 == 2) discard_fragment();\n"
"	return v;\n"
"}\n"
"struct Arguments { device uint *b [[id(0), raster_order_group(0)]]; };\n"
"fragment void fs_arguments(V in [[stage_in]], constant Size &s [[buffer(1)]], constant Arguments &a [[buffer(0)]]) {\n"
"	a.b[AT] = a.b[AT] * 31 + in.id + 1;\n"
"}\n"
// no groups: a count that needs no order
"fragment void fs_none(V in [[stage_in]], constant Size &s [[buffer(1)]], device atomic_uint *b [[buffer(0)]]) {\n"
"	atomic_fetch_add_explicit(&b[AT], 1, memory_order_relaxed);\n"
"}\n"
// with an interpolated colour the shader runs in whole quads: the pixels that only fill up a quad on a triangle's edge must not write
"fragment float4 fs_shaded(V in [[stage_in]], constant Size &s [[buffer(1)]], device uint *b [[buffer(0), raster_order_group(0)]]) {\n"
"	b[AT] = b[AT] * 31 + in.id + 1;\n"
"	return float4(in.shade);\n"
"}\n"
"fragment float4 fs_shaded_none(V in [[stage_in]], constant Size &s [[buffer(1)]], device atomic_uint *b [[buffer(0)]]) {\n"
"	return float4(in.shade + atomic_fetch_add_explicit(&b[AT], 1, memory_order_relaxed));\n"
"}\n"
"struct Two { float4 a [[color(0)]], b [[color(1)]]; };\n"
"fragment Two fs_two(V in [[stage_in]], constant Size &s [[buffer(1)]], device uint *b [[buffer(0), raster_order_group(0)]]) {\n"
"	b[AT] = b[AT] * 31 + in.id + 1;\n"
"	return { float4(1), float4(0.5) };\n"
"}\n";

enum { kInstances, kOneDraw, kDraws };                                       // how the rectangles are drawn
enum { kWhole = 1, kMultisampled = 2, kMayRefuse = 4, kSplitBlend = 8, kNoWrite = 16, kHalf = 32 };   // kMayRefuse: an error is right too, a wrong value is not
static const struct { const char *name, *fragment; uint32_t width, height, rects; int how, flags; } kCases[] = {
	{ "no groups, an atomic count", "fs_none", 64, 64, 16, kInstances, 0 },
	{ "buffer, one instance", "fs_buffer", 64, 64, 1, kInstances, kWhole },
	{ "buffer, two instances", "fs_buffer", 4, 4, 2, kInstances, kWhole },
	{ "buffer, two instances", "fs_buffer", 64, 64, 2, kInstances, kWhole },
	{ "buffer, instances", "fs_buffer", 256, 256, 64, kInstances, 0 },
	{ "buffer, one draw's triangles", "fs_buffer", 256, 256, 100, kOneDraw, 0 },
	{ "buffer, draws", "fs_buffer", 256, 256, 32, kDraws, 0 },
	{ "texture, one draw's triangles", "fs_texture", 256, 256, 64, kOneDraw, 0 },
	{ "texture, draws", "fs_texture", 256, 256, 32, kDraws, 0 },
	{ "two groups", "fs_groups", 256, 256, 48, kOneDraw, 0 },
	{ "discard before and after the write", "fs_discard", 256, 256, 60, kOneDraw, 0 },
	{ "member of an argument buffer", "fs_arguments", 256, 256, 32, kInstances, 0 },
	{ "beside a colour", "fs_colour", 256, 256, 32, kInstances, 0 },
	{ "beside a colour not written", "fs_colour", 256, 256, 32, kInstances, kNoWrite },
	{ "4 samples", "fs_colour", 256, 256, 16, kInstances, kHalf | kMultisampled },
	{ "two colour attachments", "fs_two", 64, 64, 8, kInstances, kMayRefuse },
	{ "alpha blended on its own", "fs_colour", 64, 64, 8, kInstances, kMayRefuse | kSplitBlend },
	{ "buffer, large", "fs_buffer", 1920, 1080, 24, kOneDraw, 0 },
	{ "buffer, large, whole target", "fs_buffer", 1920, 1080, 16, kInstances, kWhole },
	{ "no groups, an atomic count beside an interpolated colour", "fs_shaded_none", 256, 256, 32, kInstances, 0 },
	{ "beside an interpolated colour, instances", "fs_shaded", 256, 256, 32, kInstances, 0 },
	{ "beside an interpolated colour, one draw's triangles", "fs_shaded", 256, 256, 32, kOneDraw, 0 },
};

static BOOL discarded(const char *fragment, uint32_t id, uint32_t when) { return !strcmp(fragment, "fs_discard") && id % 3 == when; }

int main(int argc, char **argv) { @autoreleasepool {
	const int count = sizeof kCases / sizeof kCases[0];
	const int from = argc > 1 ? atoi(argv[1]) : 0, to = argc > 2 ? atoi(argv[2]) : argc > 1 ? from : count - 1;
	id<MTLDevice> device = MTLCreateSystemDefaultDevice();
	id<MTLCommandQueue> queue = [device newCommandQueue];
	NSError *error = nil;
	id<MTLLibrary> library = [device newLibraryWithSource:kSource options:nil error:&error];
	if (!queue || !library) { printf("no device or library: %s\n", error.localizedDescription.UTF8String ?: "-"); return 1; }
	int wrong = 0, cases = 0;
	const BOOL says = device.areRasterOrderGroupsSupported;
	cases++, wrong += !says;
	printf("%s areRasterOrderGroupsSupported: %s\n", says ? "ok  " : "FAIL", says ? "yes" : "no");
	for (int c = MAX(from, 0); c <= to && c < count; c++) @autoreleasepool {
		const uint32_t w = kCases[c].width, h = kCases[c].height, n = kCases[c].rects;
		const char *fragment = kCases[c].fragment;
		const int flags = kCases[c].flags;
		const BOOL usesTexture = !strcmp(fragment, "fs_texture") || !strcmp(fragment, "fs_groups"), usesBuffer = strcmp(fragment, "fs_texture") != 0;
		const BOOL two = !strcmp(fragment, "fs_two"), uintColour = !strcmp(fragment, "fs_discard"), arguments = !strcmp(fragment, "fs_arguments");
		char name[128];
		snprintf(name, sizeof name, "%2d %s: %u of %ux%u", c, kCases[c].name, n, w, h);
		cases++;

		uint32_t rects[128][4], seed = 12345 + c;
		for (uint32_t i = 0; i < n; i++) {
			uint32_t r[4];
			for (int k = 0; k < 4; k++)
				seed = seed * 1664525u + 1013904223u, r[k] = seed >> 16;
			rects[i][0] = r[0] % (w / 2), rects[i][2] = w / 2 + r[1] % (w / 2) + 1;   // all overlap around the middle
			rects[i][1] = r[2] % (h / 2), rects[i][3] = h / 2 + r[3] % (h / 2) + 1;
			if (flags & (kWhole | kHalf))
				rects[i][0] = rects[i][1] = 0, rects[i][2] = w, rects[i][3] = h;
		}
		uint32_t *want = calloc(w * h, 4), *wantTexture = calloc(w * h, 4), *wantColour = calloc(w * h, 4);
		for (uint32_t i = 0; i < n; i++)
			for (uint32_t y = rects[i][1]; y < rects[i][3]; y++)
				for (uint32_t x = rects[i][0]; x < rects[i][2]; x++) {
					const uint32_t at = y * w + x;
					if ((flags & kHalf && x > y) || discarded(fragment, i, 1))
						continue;
					wantTexture[at] = wantTexture[at] * 31 + i + 1;
					want[at] = (!strcmp(fragment, "fs_none") || !strcmp(fragment, "fs_shaded_none")) ? want[at] + 1 : want[at] * 31 + (usesTexture ? wantTexture[at] : i + 1);
					if (!discarded(fragment, i, 2))
						wantColour[at] = want[at];
				}

		const MTLPixelFormat format = uintColour ? MTLPixelFormatR32Uint : MTLPixelFormatRGBA8Unorm;
		const NSUInteger samples = flags & kMultisampled ? 4 : 1;
		MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
		pd.vertexFunction = [library newFunctionWithName:flags & kWhole ? @"vs_whole" : flags & kHalf ? @"vs_half" : @"vs"];
		pd.fragmentFunction = [library newFunctionWithName:@(fragment)];
		pd.rasterSampleCount = samples;
		MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
		id<MTLTexture> target = nil;
		for (int k = 0; k < 1 + two; k++) {
			MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:w height:h mipmapped:NO];
			td.usage = MTLTextureUsageRenderTarget, td.storageMode = samples > 1 ? MTLStorageModePrivate : MTLStorageModeShared;
			if (samples > 1)
				td.textureType = MTLTextureType2DMultisample, td.sampleCount = samples;
			id<MTLTexture> t = [device newTextureWithDescriptor:td];
			target = target ?: t;
			pd.colorAttachments[k].pixelFormat = format;
			pass.colorAttachments[k].texture = t;
			pass.colorAttachments[k].loadAction = MTLLoadActionClear, pass.colorAttachments[k].storeAction = MTLStoreActionStore;
			pass.colorAttachments[k].clearColor = MTLClearColorMake(0, 0, 0, 0);
		}
		if (flags & kNoWrite)
			pd.colorAttachments[0].writeMask = MTLColorWriteMaskNone;
		if (flags & kSplitBlend) {
			MTLRenderPipelineColorAttachmentDescriptor *a = pd.colorAttachments[0];
			a.blendingEnabled = YES;
			a.sourceRGBBlendFactor = MTLBlendFactorSourceAlpha, a.destinationRGBBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
			a.sourceAlphaBlendFactor = MTLBlendFactorOne, a.destinationAlphaBlendFactor = MTLBlendFactorZero;
		}
		id<MTLRenderPipelineState> pipeline = [device newRenderPipelineStateWithDescriptor:pd error:&error];
		MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR32Uint width:w height:h mipmapped:NO];
		td.usage = MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite, td.storageMode = MTLStorageModeShared;
		id<MTLTexture> texture = usesTexture ? [device newTextureWithDescriptor:td] : nil;
		id<MTLBuffer> buffer = [device newBufferWithLength:4ul * w * h options:MTLResourceStorageModeShared];
		if (!pipeline || !target || !buffer || (usesTexture && !texture)) {
			const BOOL fine = !pipeline && (flags & kMayRefuse);
			printf("%s %s: %s\n", fine ? "ok  " : "FAIL", name, fine ? "refused" : pipeline ? "no memory" : error.localizedDescription.UTF8String ?: "no pipeline");
			wrong += !fine;
			free(want), free(wantTexture), free(wantColour);
			continue;
		}
		uint32_t *px = calloc(w * h, 4);
		memset(buffer.contents, 0, 4ul * w * h);
		[texture replaceRegion:MTLRegionMake2D(0, 0, w, h) mipmapLevel:0 withBytes:px bytesPerRow:4ul * w];

		id<MTLCommandBuffer> commands = [queue commandBuffer];
		id<MTLRenderCommandEncoder> e = [commands renderCommandEncoderWithDescriptor:pass];
		[e setRenderPipelineState:pipeline];
		[e setVertexBytes:rects length:16ul * n atIndex:0];
		if (arguments) {
			const uint64_t address = buffer.gpuAddress;
			[e setFragmentBytes:&address length:8 atIndex:0];
			[e useResource:buffer usage:MTLResourceUsageRead | MTLResourceUsageWrite stages:MTLRenderStageFragment];
		} else if (usesBuffer) {
			[e setFragmentBuffer:buffer offset:0 atIndex:0];
		}
		if (usesTexture)
			[e setFragmentTexture:texture atIndex:0];
		const NSUInteger vertices = flags & (kWhole | kHalf) ? 3 : 6;
		for (uint32_t first = 0; first < n; first += kCases[c].how == kDraws ? 4 : n) {   // kDraws: four instances each
			const uint32_t size[3] = { w, h, first };
			[e setVertexBytes:size length:sizeof size atIndex:1], [e setFragmentBytes:size length:sizeof size atIndex:1];
			if (kCases[c].how == kOneDraw)
				[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:6 * n];
			else
				[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:vertices instanceCount:kCases[c].how == kDraws ? 4 : n];
		}
		[e endEncoding];
		dispatch_semaphore_t done = dispatch_semaphore_create(0);
		[commands addCompletedHandler:^(id<MTLCommandBuffer> b) { dispatch_semaphore_signal(done); }];
		[commands commit];
		if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC))) {
			printf("FAIL %s: no answer in 10 s\n%d of %d cases wrong\n", name, wrong + 1, cases);
			return 1;
		}
		if (commands.status != MTLCommandBufferStatusCompleted) {
			const BOOL fine = (flags & kMayRefuse) != 0;
			printf("%s %s: %s%s\n", fine ? "ok  " : "FAIL", name, fine ? "refused, " : "", commands.error.localizedDescription.UTF8String ?: "failed");
			wrong += !fine;
		} else {
			uint32_t bad = 0, at = 0, got = 0, should = 0;
			const char *where = "";
			for (int k = 0; k < 3; k++) {
				const uint32_t *result = px, *expected = k == 0 ? want : k == 1 ? wantTexture : wantColour;
				if (k == 0 && usesBuffer)
					result = buffer.contents;
				else if (k == 1 && usesTexture)
					[texture getBytes:px bytesPerRow:4ul * w fromRegion:MTLRegionMake2D(0, 0, w, h) mipmapLevel:0];
				else if (k == 2 && uintColour)
					[target getBytes:px bytesPerRow:4ul * w fromRegion:MTLRegionMake2D(0, 0, w, h) mipmapLevel:0];
				else
					continue;
				for (uint32_t i = 0; i < w * h; i++)
					if (result[i] != expected[i] && !bad++)
						at = i, got = result[i], should = expected[i], where = k == 0 ? "buffer" : k == 1 ? "texture" : "colour";
			}
			printf("%s %s: %u values wrong", bad ? "FAIL" : "ok  ", name, bad);
			if (bad)
				printf(", first in the %s at %u,%u: 0x%08x, not 0x%08x", where, at % w, at / w, got, should);
			printf(", %.2f ms\n", (commands.GPUEndTime - commands.GPUStartTime) * 1e3);
			wrong += bad != 0;
		}
		fflush(stdout);
		free(px), free(want), free(wantTexture), free(wantColour);
	}
	printf("%d of %d cases wrong\n", wrong, cases);
	return wrong != 0;
} }
