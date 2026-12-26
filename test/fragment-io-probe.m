// fragment-io-probe: what fragment functions take and give beside colours and depths: [[stencil]] as the reference of the stencil test and
// of what is written, interpolant<T, P> at the centre, the centroid, a sample and anywhere in the pixel, the lane, its quad and helper
// lanes. Prints one line a case; exit 1 when one is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/fragment-io-probe.m -o fragment-io-probe
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <math.h>
#include <stdio.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"struct V { float4 position [[position]]; float3 near [[user(near)]]; float3 straight [[center_no_perspective, user(straight)]]; half2 low [[user(low)]]; };\n"
// a triangle with corners at pixels (0, 0), (64, 0), (0, 64) and w of 1, 3 and 7; each corner's weight a value of its own
"vertex V corners(uint k [[vertex_id]]) { V v; const float w = k == 0 ? 1 : k == 1 ? 3 : 7;\n"
"  v.position = float4(k == 1 ? 1 : -1, k == 2 ? -1 : 1, 0.25, 1) * w; v.near = v.straight = float3(k == 0, k == 1, k == 2); v.low = half2(v.near.xy); return v; }\n"
"vertex float4 all(uint k [[vertex_id]]) { return float4(k == 1 ? 3 : -1, k == 2 ? 3 : -1, 0.25, 1); }\n"
"static float3 straight(float2 at) { return float3(1 - (at.x + at.y) / 64, at / 64); }\n"
"static float3 near(float2 at) { const float3 a = straight(at) / float3(1, 3, 7); return a / (a.x + a.y + a.z); }\n"
"static float off(float3 a, float3 b) { return max3(abs(a.x - b.x), abs(a.y - b.y), abs(a.z - b.z)); }\n"
"struct I { float4 position [[position]]; interpolant<float3, interpolation::perspective> near [[user(near)]];\n"
"  interpolant<float3, interpolation::no_perspective> straight [[user(straight)]]; };\n"
"fragment float4 centre(I i [[stage_in]]) { return float4(off(i.near.interpolate_at_center(), near(i.position.xy)), off(i.straight.interpolate_at_center(), straight(i.position.xy)), 0, 1); }\n"
"fragment float4 centroid(I i [[stage_in]]) { return float4(off(i.near.interpolate_at_centroid(), near(i.position.xy)), off(i.straight.interpolate_at_centroid(), straight(i.position.xy)), 0, 1); }\n"
"fragment float4 offset(I i [[stage_in]]) { const float2 p = floor(i.position.xy); const float2 o = float2(uint2(p * float2(3, 5)) % 16) / 16;\n"
"  return float4(off(i.near.interpolate_at_offset(o), near(p + o)), off(i.straight.interpolate_at_offset(o), straight(p + o)), 0, 1); }\n"
"fragment float4 sampled(I i [[stage_in]]) { const float2 p = floor(i.position.xy); float a = 0, b = 0;\n"
"  for (uint s = 0; s < get_num_samples(); s++) { const float2 at = p + get_sample_position(s);\n"
"    a = max(a, off(i.near.interpolate_at_sample(s), near(at))); b = max(b, off(i.straight.interpolate_at_sample(s), straight(at))); }\n"
"  return float4(a, b, 0, 1); }\n"
"struct H { float4 position [[position]]; interpolant<half2, interpolation::perspective> low [[user(low)]]; };\n"
"fragment float4 halves(H i [[stage_in]]) { const float2 p = floor(i.position.xy);\n"
"  return float4(abs(float2(i.low.interpolate_at_offset(float2(0.75, 0.25))) - near(p + float2(0.75, 0.25)).xy), 0, 1); }\n"
"fragment float4 lanes(float4 p [[position]], uint l [[thread_index_in_simdgroup]], uint n [[threads_per_simdgroup]], ushort q [[thread_index_in_quadgroup]]) {\n"
"  const uint place = (uint(p.x) & 1) + 2 * (uint(p.y) & 1);\n"
"  return float4(l < n && n % 16 == 0 ? 0 : 1, q == (l & 3) && q == place ? 0 : 1, 0, 1); }\n"
"fragment float4 width(float4 p [[position]], uint n [[threads_per_simdgroup]]) { return float4(simd_sum(1u) <= n ? 0 : 1, 0, 0, 1); }\n"
// the helper lanes of a pixel's quad
"fragment float4 helpers(V v [[stage_in]]) { return float4(simd_is_helper_thread() ? 1 : 0, 0, quad_sum(simd_is_helper_thread() ? 1 : 0), 1); }\n"
"struct S { float4 c [[color(0)]]; uint s [[stencil]]; };\n"
"struct SD { float4 c [[color(0)]]; float d [[depth(any)]]; uint s [[stencil]]; };\n"
"struct SO { uint s [[stencil]]; };\n"
"static uint value(float4 p) { return (uint(p.x) + 3 * uint(p.y)) & 255; }\n"
"fragment S stencil(float4 p [[position]]) { return { float4(1), value(p) }; }\n"
"fragment SD stencil_depth(float4 p [[position]]) { return { float4(1), p.x / 64, value(p) }; }\n"
"fragment SO stencil_only(float4 p [[position]]) { return { value(p) }; }\n"
"fragment S even(float4 p [[position]]) { return { float4(1), value(p) ^ (uint(p.x) & 1) }; }\n";

enum { kSize = 64 };
typedef float Pixels[kSize * kSize][4];
static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLLibrary> gLibrary;
static int gRun, gWrong;

static void result(NSString *name, NSString *wrong)
{
	gRun++, gWrong += wrong != nil;
	printf("%s: %s\n", name.UTF8String, wrong ? wrong.UTF8String : "ok");
	fflush(stdout);
}

static id<MTLTexture> target(MTLPixelFormat format, NSUInteger samples)
{
	MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:kSize height:kSize mipmapped:NO];
	d.usage = MTLTextureUsageRenderTarget;
	d.storageMode = MTLStorageModePrivate;
	if (samples > 1)
		d.textureType = MTLTextureType2DMultisample, d.sampleCount = samples;
	return [gDevice newTextureWithDescriptor:d];
}

static id<MTLRenderPipelineState> pipeline(NSString *vertex, NSString *fragment, NSUInteger samples, MTLPixelFormat stencil, BOOL colour, NSError **error)
{
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [gLibrary newFunctionWithName:vertex];
	d.fragmentFunction = [gLibrary newFunctionWithName:fragment];
	d.colorAttachments[0].pixelFormat = colour ? MTLPixelFormatRGBA32Float : MTLPixelFormatInvalid;
	d.stencilAttachmentPixelFormat = stencil;
	d.depthAttachmentPixelFormat = stencil == MTLPixelFormatDepth32Float_Stencil8 ? stencil : MTLPixelFormatInvalid;
	d.rasterSampleCount = samples;
	return [gDevice newRenderPipelineStateWithDescriptor:d error:error];
}

static MTLRenderPassDescriptor *pass(id<MTLTexture> colour)
{
	MTLRenderPassDescriptor *r = [MTLRenderPassDescriptor renderPassDescriptor];
	r.colorAttachments[0].texture = colour;
	r.colorAttachments[0].loadAction = MTLLoadActionClear;
	r.colorAttachments[0].clearColor = MTLClearColorMake(-9, -9, -9, -9);
	r.colorAttachments[0].storeAction = MTLStoreActionStore;
	return r;
}

static id<MTLBuffer> copied(id<MTLCommandBuffer> cb, id<MTLTexture> t, NSUInteger pixel, MTLBlitOption options)
{
	id<MTLBuffer> to = [gDevice newBufferWithLength:kSize * kSize * pixel options:MTLResourceStorageModeShared];
	id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
	[b copyFromTexture:t sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(kSize, kSize, 1)
	                   toBuffer:to destinationOffset:0 destinationBytesPerRow:kSize * pixel destinationBytesPerImage:kSize * kSize * pixel options:options];
	[b endEncoding];
	return to;
}

// Every covered pixel's first two values are errors, to be next to nothing
static void small(NSString *vertex, NSString *fragment, NSUInteger samples, float most)
{
	NSString *name = [NSString stringWithFormat:@"%@, %lu samples", fragment, (unsigned long)samples];
	NSError *error = nil;
	id<MTLRenderPipelineState> p = pipeline(vertex, fragment, samples, MTLPixelFormatInvalid, YES, &error);
	if (!p)
		return result(name, [@"no pipeline: " stringByAppendingString:error.localizedDescription ?: @"?"]);
	id<MTLTexture> t = target(MTLPixelFormatRGBA32Float, 1);
	MTLRenderPassDescriptor *r = pass(t);
	if (samples > 1) {   // (sample 0's: resolved the averages of whole pixels are the values)
		r.colorAttachments[0].texture = target(MTLPixelFormatRGBA32Float, samples);
		r.colorAttachments[0].resolveTexture = t;
		r.colorAttachments[0].storeAction = MTLStoreActionMultisampleResolve;
	}
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:r];
	[e setRenderPipelineState:p];
	[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
	[e endEncoding];
	const float(*g)[4] = (const float(*)[4])copied(cb, t, 16, 0).contents;
	[cb commit];
	[cb waitUntilCompleted];
	NSString *wrong = cb.error.localizedDescription;
	const BOOL help = [fragment isEqualToString:@"helpers"];
	for (int i = 0; !wrong && i < kSize * kSize; i++) {
		const int x = i % kSize, y = i / kSize, quad = i - x % 2 - y % 2 * kSize;
		const BOOL inside = [vertex isEqualToString:@"all"] || x + y + 2 < kSize;
		if (inside && !(fabsf(g[i][0]) <= most && fabsf(g[i][1]) <= most))
			wrong = [NSString stringWithFormat:@"pixel %d, %d: %g, %g", x, y, g[i][0], g[i][1]];
		int empty = 0;
		for (int k = 0; k < 4; k++)
			empty += g[quad + k % 2 + k / 2 * kSize][3] < 0;
		if (help && !wrong && g[i][3] > 0 && g[i][2] != empty)
			wrong = [NSString stringWithFormat:@"pixel %d, %d: %g helpers in its quad, not %d", x, y, g[i][2], empty];
	}
	result(name, wrong);
}

static uint8_t value(int i) { return (uint8_t)(i % kSize + 3 * (i / kSize)); }

static void stencils(NSString *fragment, MTLPixelFormat format, BOOL colour)
{
	const BOOL both = format == MTLPixelFormatDepth32Float_Stencil8;
	NSString *name = [NSString stringWithFormat:@"%@, %s", fragment, both ? "Depth32Float_Stencil8" : "Stencil8"];
	NSError *error = nil;
	id<MTLRenderPipelineState> p = pipeline(@"all", fragment, 1, format, colour, &error), again = pipeline(@"all", @"even", 1, format, YES, &error);
	if (!p || !again)
		return result(name, [@"no pipeline: " stringByAppendingString:error.localizedDescription ?: @"?"]);
	id<MTLTexture> t = target(MTLPixelFormatRGBA32Float, 1), s = target(format, 1);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLBuffer> read[2];
	for (int k = 0; k < 2; k++) {   // written by the first draw; the second passes where its own equals that
		MTLRenderPassDescriptor *r = pass(k || colour ? t : nil);
		MTLDepthStencilDescriptor *d = [MTLDepthStencilDescriptor new];
		MTLStencilDescriptor *f = [MTLStencilDescriptor new];
		f.stencilCompareFunction = k ? MTLCompareFunctionEqual : MTLCompareFunctionAlways;
		f.depthStencilPassOperation = k ? MTLStencilOperationKeep : MTLStencilOperationReplace;
		d.frontFaceStencil = d.backFaceStencil = f;
		d.depthWriteEnabled = both && !k;
		r.stencilAttachment.texture = s;
		r.stencilAttachment.loadAction = k ? MTLLoadActionLoad : MTLLoadActionClear;
		r.stencilAttachment.clearStencil = 7;
		r.stencilAttachment.storeAction = MTLStoreActionStore;
		if (both) {
			r.depthAttachment.texture = s;
			r.depthAttachment.loadAction = k ? MTLLoadActionLoad : MTLLoadActionClear;
			r.depthAttachment.storeAction = MTLStoreActionStore;
		}
		id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:r];
		[e setRenderPipelineState:k ? again : p];
		[e setDepthStencilState:[gDevice newDepthStencilStateWithDescriptor:d]];
		[e setStencilReferenceValue:99];
		[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
		[e endEncoding];
		if (!k)
			read[0] = copied(cb, s, 1, both ? MTLBlitOptionStencilFromDepthStencil : 0);
	}
	read[1] = copied(cb, t, 16, 0);
	id<MTLBuffer> depth = both ? copied(cb, s, 4, MTLBlitOptionDepthFromDepthStencil) : nil;
	[cb commit];
	[cb waitUntilCompleted];
	NSString *wrong = cb.error.localizedDescription;
	for (int i = 0; !wrong && i < kSize * kSize; i++) {
		const uint8_t got = ((const uint8_t *)read[0].contents)[i];
		const float seen = ((const float *)read[1].contents)[4 * i], z = both ? ((const float *)depth.contents)[i] : 0;
		const float wantZ = [fragment isEqualToString:@"stencil_depth"] ? (i % kSize + 0.5f) / kSize : 0.25f;
		const BOOL passes = i % 2 == 0;
		if (got != value(i))
			wrong = [NSString stringWithFormat:@"pixel %d, %d: stencil %d, not %d", i % kSize, i / kSize, got, value(i)];
		else if (seen != (passes ? 1 : -9))
			wrong = [NSString stringWithFormat:@"pixel %d, %d: the second draw %s", i % kSize, i / kSize, passes ? "left out" : "drawn"];
		else if (both && fabsf(z - wantZ) > 1e-5f)
			wrong = [NSString stringWithFormat:@"pixel %d, %d: depth %g, not %g", i % kSize, i / kSize, z, wantZ];
	}
	result(name, wrong);
}

int main(void)
{
	@autoreleasepool {
		gDevice = MTLCreateSystemDefaultDevice();
		gQueue = [gDevice newCommandQueue];
		NSError *error = nil;
		gLibrary = [gDevice newLibraryWithSource:kSource options:nil error:&error];
		printf("%s, pull-model interpolation %d\n", gDevice.name.UTF8String, gDevice.supportsPullModelInterpolation);
		if (!gLibrary) {
			printf("no library: %s\n", error.localizedDescription.UTF8String);
			return 1;
		}
		for (NSUInteger samples = 1; samples <= 4; samples += 3)
			for (NSString *f in @[ @"centre", @"centroid", @"offset", @"sampled", @"halves" ])
				small(@"corners", f, samples, [f isEqualToString:@"halves"] ? 2e-3f : 1e-4f);
		small(@"all", @"lanes", 1, 0);
		small(@"all", @"width", 1, 0);
		small(@"corners", @"helpers", 1, 0);
		for (int both = 0; both < 2; both++) {
			const MTLPixelFormat f = both ? MTLPixelFormatDepth32Float_Stencil8 : MTLPixelFormatStencil8;
			stencils(@"stencil", f, YES);
			stencils(@"stencil_only", f, NO);
			if (both)
				stencils(@"stencil_depth", f, YES);
		}
		printf("%d of %d cases wrong\n", gWrong, gRun);
	}
	return gWrong != 0;
}
