// per-sample-probe: fragment functions that run once a sample or name samples: [[sample_id]], [[sample_perspective]] values and the position
// then, [[sample_mask]] in and out (with a depth, with none), get_num_samples and get_sample_position, centroid values, and alpha to coverage; targets of
// 1, 2, 4 and (where the device has them) 8 samples. Each sample of the target, read by a shader, against what the function says, worked out here. Exit 1 when a case is
// wrong; -v prints a pixel of each.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/per-sample-probe.m -o per-sample-probe
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <math.h>
#include <stdio.h>
#include <string.h>

enum { W = 64, H = 48 };
static NSString *const kSource = @"#include <metal_stdlib>\nusing namespace metal;\n"
"struct V { float4 at [[position]]; float2 mid [[center_perspective]]; float2 own [[sample_perspective]]; };\n"
"struct P { float4 at [[position]]; float2 mid [[center_perspective]]; };\n"
"static float4 corner(uint i, float z) { return float4(i & 1 ? 3 : -1, i & 2 ? 3 : -1, z, 1); }\n"
"static float2 pixels(float4 p) { return float2(p.x + 1, 1 - p.y) * 0.5f * float2(64, 48); }\n"
"vertex V vs(uint i [[vertex_id]]) { float4 p = corner(i, 0.5f); return { p, pixels(p), pixels(p) }; }\n"
"vertex P vp(uint i [[vertex_id]]) { float4 p = corner(i, 0.5f); return { p, pixels(p) }; }\n"
"vertex P half_(uint i [[vertex_id]]) { float4 p = float4(i == 1 ? 1 : -1, i == 2 ? 1 : -1, 0.5f, 1); return { p, pixels(p) }; }\n"
"struct O { float4 c [[color(0)]]; uint m [[sample_mask]]; };\n"
"struct Z { float4 c [[color(0)]]; float z [[depth(any)]]; uint m [[sample_mask]]; };\n"
"struct M { uint m [[sample_mask]]; };\n"
"fragment float4 ids(P in [[stage_in]], uint s [[sample_id]]) { return float4(s, in.mid - floor(in.mid), 1); }\n"
"fragment float4 owns(V in [[stage_in]]) { return float4(in.own - floor(in.at.xy), in.mid - floor(in.mid)); }\n"
"fragment float4 at(P in [[stage_in]], uint s [[sample_id]]) { return float4(in.at.xy - floor(in.at.xy), s, 1); }\n"
"fragment float4 again(P in [[stage_in]], uint s [[sample_id]], texture2d_ms<float> t [[texture(0)]]) { return t.read(uint2(in.at.xy), s).yxzw; }\n"
"struct C { float4 at [[position]]; float2 mid [[centroid_perspective]]; float2 flat_ [[centroid_no_perspective]]; };\n"
"vertex C halfC(uint i [[vertex_id]]) { float4 p = float4(i == 1 ? 1 : -1, i == 2 ? 1 : -1, 0.5f, 1); return { p, pixels(p), pixels(p) }; }\n"
"fragment float4 centroid(C in [[stage_in]]) { return float4(in.mid - floor(in.at.xy), in.flat_ - floor(in.at.xy)); }\n"
"static uint want(float4 at) { return (uint(at.x) + uint(at.y) * 3) & 255; }\n"
"fragment O maskOut(P in [[stage_in]]) { return { float4(1, 2, 3, 4), want(in.at) }; }\n"
"fragment Z maskZ(P in [[stage_in]]) { return { float4(1, 2, 3, 4), 0.25f, want(in.at) }; }\n"
"fragment M maskOnly(P in [[stage_in]]) { return { want(in.at) }; }\n"
"fragment float4 maskIn(P in [[stage_in]], uint m [[sample_mask]]) { return float4(m, 1, 1, 1); }\n"
"fragment float4 maskInS(P in [[stage_in]], uint m [[sample_mask]], uint s [[sample_id]]) { return float4(m, s, 1, 1); }\n"
"fragment float4 where_(P in [[stage_in]], uint s [[sample_id]]) { return float4(get_num_samples(), get_sample_position(s), 1); }\n"
"fragment float4 alpha(P in [[stage_in]]) { return float4(1, 2, 3, in.mid.x / 64); }\n"
"kernel void dump(texture2d_ms<float> t [[texture(0)]], device float4 *o [[buffer(0)]], uint2 at [[thread_position_in_grid]])\n"
"{ for (uint s = 0; s < 8; s++) o[(at.y * 64 + at.x) * 8 + s] = t.read(at, min(s, t.get_num_samples() - 1)); }\n"
"kernel void dump1(texture2d<float> t [[texture(0)]], device float4 *o [[buffer(0)]], uint2 at [[thread_position_in_grid]])\n"
"{ for (uint s = 0; s < 8; s++) o[(at.y * 64 + at.x) * 8 + s] = t.read(at); }\n"
"kernel void dumpZ(depth2d_ms<float> t [[texture(0)]], device float4 *o [[buffer(0)]], uint2 at [[thread_position_in_grid]])\n"
"{ for (uint s = 0; s < 8; s++) o[(at.y * 64 + at.x) * 8 + s] = float4(t.read(at, min(s, t.get_num_samples() - 1))); }\n"
"kernel void dumpZ1(depth2d<float> t [[texture(0)]], device float4 *o [[buffer(0)]], uint2 at [[thread_position_in_grid]])\n"
"{ for (uint s = 0; s < 8; s++) o[(at.y * 64 + at.x) * 8 + s] = float4(t.read(at)); }\n";

static id<MTLDevice> dev;
static id<MTLCommandQueue> queue;
static id<MTLLibrary> lib;
static int cases, wrong, loud;
static const float kAt[9][8][2] = { {}, { { .5f, .5f } }, { { .75f, .75f }, { .25f, .25f } }, {},
	                                { { .375f, .125f }, { .875f, .375f }, { .125f, .625f }, { .625f, .875f } }, {}, {}, {},
	                                { { .5625f, .3125f }, { .4375f, .6875f }, { .8125f, .5625f }, { .3125f, .1875f },   // (Metal's, as Direct3D's and Vulkan's)
	                                  { .1875f, .8125f }, { .0625f, .4375f }, { .6875f, .9375f }, { .9375f, .0625f } } };

static id<MTLTexture> target(MTLPixelFormat f, int samples)
{
	MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:f width:W height:H mipmapped:NO];
	d.textureType = samples > 1 ? MTLTextureType2DMultisample : MTLTextureType2D, d.sampleCount = samples;
	d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead, d.storageMode = MTLStorageModePrivate;
	return [dev newTextureWithDescriptor:d];
}
typedef struct { const float (*c)[4]; const float (*z)[4]; } Samples;   // [(y W + x) 8 + sample]
// The function's draw over a target cleared to -1 and a depth of 1, all pixels' samples
static Samples run(NSString *vertex, NSString *fragment, int samples, BOOL a2c, BOOL colour, id<MTLTexture> read, id<MTLTexture> *drawn)
{
	static id<MTLBuffer> out[2];
	NSError *e = nil;
	MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
	pd.vertexFunction = [lib newFunctionWithName:vertex], pd.fragmentFunction = [lib newFunctionWithName:fragment];
	pd.rasterSampleCount = samples, pd.alphaToCoverageEnabled = a2c;
	pd.colorAttachments[0].pixelFormat = colour ? MTLPixelFormatRGBA16Float : MTLPixelFormatInvalid, pd.depthAttachmentPixelFormat = MTLPixelFormatDepth32Float;
	id<MTLRenderPipelineState> p = [dev newRenderPipelineStateWithDescriptor:pd error:&e];
	if (!p) {
		printf("%s: %s\n", fragment.UTF8String, e.localizedDescription.UTF8String);
		return (Samples){};
	}
	id<MTLTexture> t = target(MTLPixelFormatRGBA16Float, samples), z = target(MTLPixelFormatDepth32Float, samples);
	if (drawn)
		*drawn = t;
	MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
	id<MTLCommandBuffer> cb = [queue commandBuffer];
	for (int pass = 0; pass < 2; pass++) {
		rp.colorAttachments[0].texture = pass && !colour ? nil : t, rp.colorAttachments[0].loadAction = pass ? MTLLoadActionLoad : MTLLoadActionClear;
		rp.colorAttachments[0].storeAction = MTLStoreActionStore, rp.colorAttachments[0].clearColor = MTLClearColorMake(-1, -1, -1, -1);
		rp.depthAttachment.texture = z, rp.depthAttachment.loadAction = pass ? MTLLoadActionLoad : MTLLoadActionClear;
		rp.depthAttachment.storeAction = MTLStoreActionStore, rp.depthAttachment.clearDepth = 1;
		id<MTLRenderCommandEncoder> r = [cb renderCommandEncoderWithDescriptor:rp];
		if (pass) {
			MTLDepthStencilDescriptor *dd = [MTLDepthStencilDescriptor new];
			dd.depthCompareFunction = MTLCompareFunctionLess, dd.depthWriteEnabled = YES;
			[r setRenderPipelineState:p];
			[r setDepthStencilState:[dev newDepthStencilStateWithDescriptor:dd]];
			[r setFragmentTexture:read atIndex:0];
			[r drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
		}
		[r endEncoding];
	}
	id<MTLComputeCommandEncoder> c = [cb computeCommandEncoder];
	for (int k = 0; k < 2; k++) {
		out[k] = [dev newBufferWithLength:W * H * 128 options:MTLResourceStorageModeShared];
		id<MTLComputePipelineState> dump = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@[ @"dump1", @"dump", @"dumpZ1", @"dumpZ" ][2 * k + (samples > 1)]] error:&e];
		[c setComputePipelineState:dump];
		[c setTexture:k ? z : t atIndex:0];
		[c setBuffer:out[k] offset:0 atIndex:0];
		[c dispatchThreads:MTLSizeMake(W, H, 1) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
	}
	[c endEncoding];
	[cb commit];
	[cb waitUntilCompleted];
	if (cb.error) {
		printf("%s: %s\n", fragment.UTF8String, cb.error.localizedDescription.UTF8String);
		return (Samples){};
	}
	return (Samples){ out[0].contents, out[1].contents };
}
static BOOL near4(const float *a, float x, float y, float z, float w)
{
	return fabsf(a[0] - x) < 0.02f && fabsf(a[1] - y) < 0.02f && fabsf(a[2] - z) < 0.02f && fabsf(a[3] - w) < 0.02f;
}
static void verdict(const char *what, int samples, Samples s, BOOL (^right)(int x, int y, int k, const float *c, float z))
{
	int bad = W * H, first = 0;
	for (int i = 0; s.c && i < 8 * W * H; i++)   // (nothing drawn at all is wrong too)
		if (s.z[i][0] < 1)
			bad = 0;
	for (int i = 0; s.c && i < W * H; i++) {
		BOOL ok = YES;
		for (int k = 0; k < samples; k++)
			ok &= right(i % W, i / W, k, s.c[8 * i + k], s.z[8 * i + k][0]);
		if (!ok && !bad++)
			first = i;
	}
	cases++, wrong += bad != 0;
	if (bad || loud) {
		const int i = bad ? first : 20 * W + 21;
		printf("%s %s, %d samples: %d of %d pixels wrong; (%d, %d):", bad ? "FAIL" : "ok  ", what, samples, bad, W * H, i % W, i / W);
		for (int k = 0; s.c && k < samples; k++)
			printf(" [%g %g %g %g z %g]", s.c[8 * i + k][0], s.c[8 * i + k][1], s.c[8 * i + k][2], s.c[8 * i + k][3], s.z[8 * i + k][0]);
		printf("\n");
	}
}

// The target `t` (what `s` holds) resolved by a pass: the mean of its samples
static void resolved(int samples, Samples s, id<MTLTexture> t)
{
	NSError *e = nil;
	id<MTLTexture> one = target(t.pixelFormat, 1);
	id<MTLBuffer> out = [dev newBufferWithLength:W * H * 128 options:MTLResourceStorageModeShared];
	id<MTLCommandBuffer> cb = [queue commandBuffer];
	MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
	rp.colorAttachments[0].texture = t, rp.colorAttachments[0].loadAction = MTLLoadActionLoad;
	rp.colorAttachments[0].resolveTexture = one, rp.colorAttachments[0].storeAction = MTLStoreActionMultisampleResolve;
	[[cb renderCommandEncoderWithDescriptor:rp] endEncoding];
	id<MTLComputeCommandEncoder> c = [cb computeCommandEncoder];
	[c setComputePipelineState:[dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"dump1"] error:&e]];
	[c setTexture:one atIndex:0];
	[c setBuffer:out offset:0 atIndex:0];
	[c dispatchThreads:MTLSizeMake(W, H, 1) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
	[c endEncoding];
	[cb commit];
	[cb waitUntilCompleted];
	const float (*o)[4] = out.contents;
	verdict("resolved", samples, s, ^BOOL(int x, int y, int k, const float *c, float z) {
		float mean = 0;
		for (int j = 0; j < samples; j++)
			mean += s.c[8 * (y * W + x) + j][0] / samples;
		return fabsf(o[8 * (y * W + x)][0] - mean) < 0.01f; });
}

int main(int argc, char **argv)
{
	loud = argc > 1;
	@autoreleasepool {
		dev = MTLCreateSystemDefaultDevice();
		queue = [dev newCommandQueue];
		NSError *e = nil;
		lib = [dev newLibraryWithSource:kSource options:nil error:&e];
		if (!lib)
			return printf("library: %s\n", e.localizedDescription.UTF8String), 2;
		static const int counts[] = { 1, 2, 4, 8 };
		for (int n = 0; n < 4; n++) {
			const int N = counts[n];
			if (![dev supportsTextureSampleCount:N])
				continue;
			const float (*at)[2] = kAt[N];
			id<MTLTexture> source = nil;
			verdict("sample_id", N, run(@"vp", @"ids", N, NO, YES, nil, &source), ^BOOL(int x, int y, int k, const float *c, float z) {
				return near4(c, k, .5f, .5f, 1) && z == .5f; });
			verdict("sample_perspective", N, run(@"vs", @"owns", N, NO, YES, nil, nil), ^BOOL(int x, int y, int k, const float *c, float z) {
				return near4(c, at[k][0], at[k][1], .5f, .5f); });
			verdict("position", N, run(@"vp", @"at", N, NO, YES, nil, nil), ^BOOL(int x, int y, int k, const float *c, float z) {
				return near4(c, .5f, .5f, k, 1); });   // (the pixel's centre also then)
			if (N > 1)
				verdict("a sample read by its id", N, run(@"vp", @"again", N, NO, YES, source, nil), ^BOOL(int x, int y, int k, const float *c, float z) {
					return near4(c, .5f, k, .5f, 1); });
			verdict("get_sample_position", N, run(@"vp", @"where_", N, NO, YES, nil, nil), ^BOOL(int x, int y, int k, const float *c, float z) {
				return near4(c, N, at[k][0], at[k][1], 1); });
			BOOL (^masked)(int, int, int, const float *, float) = ^BOOL(int x, int y, int k, const float *c, float z) {
				return ((x + 3 * y) & 255) >> k & 1 ? near4(c, 1, 2, 3, 4) && z == .5f : near4(c, -1, -1, -1, -1) && z == 1; };
			verdict("sample_mask out", N, run(@"vp", @"maskOut", N, NO, YES, nil, nil), masked);
			verdict("sample_mask and depth out", N, run(@"vp", @"maskZ", N, NO, YES, nil, nil), ^BOOL(int x, int y, int k, const float *c, float z) {
				return ((x + 3 * y) & 255) >> k & 1 ? near4(c, 1, 2, 3, 4) && z == .25f : near4(c, -1, -1, -1, -1) && z == 1; });
			verdict("sample_mask out alone", N, run(@"vp", @"maskOnly", N, NO, NO, nil, nil), ^BOOL(int x, int y, int k, const float *c, float z) {
				return z == (((x + 3 * y) & 255) >> k & 1 ? .5f : 1); });
			// (half the target: the diagonal's pixels are covered in part)
			__block Samples s = run(@"half_", @"maskIn", N, NO, YES, nil, nil);
			BOOL (^coverage)(int, int, int, const float *, float) = ^BOOL(int x, int y, int k, const float *c, float z) {
				int covered = 0;
				for (int j = 0; j < N; j++)
					covered |= (s.z[8 * (y * W + x) + j][0] == .5f) << j;
				return covered >> k & 1 ? c[0] == covered : c[0] == -1; };
			verdict("sample_mask in", N, s, coverage);
			s = run(@"half_", @"maskInS", N, NO, YES, nil, nil);
			verdict("sample_mask in, a sample at a time", N, s, ^BOOL(int x, int y, int k, const float *c, float z) {
				return coverage(x, y, k, c, z) && (z != .5f || c[1] == k); });   // (the pixel's, whole)
			// a centroid value: inside what is drawn (the diagonal from the first corner to the last), the centre in a pixel covered whole
			s = run(@"halfC", @"centroid", N, NO, YES, nil, nil);
			verdict("centroid", N, s, ^BOOL(int x, int y, int k, const float *c, float z) {
				if (z != .5f)
					return c[0] == -1;
				BOOL whole = YES;
				for (int j = 0; j < N; j++)
					whole &= s.z[8 * (y * W + x) + j][0] == .5f;
				return whole ? near4(c, .5f, .5f, .5f, .5f) : (x + c[0]) / W <= (y + c[1]) / H + 1e-3f && near4(c, c[0], c[1], c[0], c[1]); });
			// alpha to coverage: as much as the alpha says, within a sample and over 8 columns within 0.15
			s = run(@"vp", @"alpha", N, YES, YES, nil, nil);
			static float kept[W];
			float *const sum = kept;
			memset(kept, 0, sizeof kept);
			for (int i = 0; s.c && i < W * H; i++)
				for (int k = 0; k < N; k++)
					sum[i % W] += (s.c[8 * i + k][0] == 1) / (float)(N * H);
			verdict("alpha to coverage", N, s, ^BOOL(int x, int y, int k, const float *c, float z) {
				float mean = 0;
				for (int j = 0; j < 8; j++)
					mean += sum[(x & ~7) + j] / 8;
				return fabsf(mean - ((x & ~7) + 4) / 64.f) < (N == 1 ? .51f : N == 2 ? .27f : .15f) && (c[0] == 1) == (z == .5f); });
			id<MTLTexture> mixed = nil;
			s = run(@"half_", @"ids", N, NO, YES, nil, &mixed);
			if (N > 1 && mixed)
				resolved(N, s, mixed);
			if (loud) {
				printf("  coverage by alpha:");
				for (int x = 0; x < W; x += 4)
					printf(" %.2f", sum[x]);
				printf("\n");
			}
		}
		printf("per-sample-probe: %d of %d cases wrong on %s\n", wrong, cases, dev.name.UTF8String);
	}
	return wrong != 0;
}
