// msaa-array-probe: multisampled 2D arrays (MTLTextureType2DMultisampleArray) of 2, 4 and 8 samples as colour, depth and stencil targets,
// drawn a slice at a time and layered, cleared, resolved, viewed, copied and read by kernels, vertex and fragment functions. A fragment
// function run for each sample writes a value made of the pixel, the slice, the sample and the pass, so every sample of every slice, those
// of the slices beside the one drawn too, is compared with what the CPU makes of the same formula. Where a case has a plain 2DMultisample
// texture to do the same with, that runs first as a control ("plain"). Exit 1 when a case is wrong.
//
//   clang -O2 -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/msaa-array-probe.m -o msaa-array-probe
//   ./msaa-array-probe [first last]   (cases from 0; with them every case has a line, else the wrong ones)
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <math.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

enum { kSlices = 5, kMost = 8 };
enum { Raw, Unorm, Whole, Depth };   // how a format holds a value 0-255: as a float, / 255, as an integer, as a depth of (v + 0.5) / 256

static NSString *const kSource = @"#include <metal_stdlib>\nusing namespace metal;\n"
"struct U { uint seed, slice, first, kind, mask, w, h, slices, samples; };\n"
"static uint val(uint2 p, uint l, uint s, uint c, uint seed) { return (p.x * 7 + p.y * 13 + l * 29 + s * 53 + c * 71 + seed * 17) & 255; }\n"
"struct V { float4 at [[position]]; uint l [[flat]]; };\n"
"struct L { float4 at [[position]]; uint l [[flat]]; uint layer [[render_target_array_index]]; };\n"
"static float4 corner(uint v) { return float4(v == 1 ? 3 : -1, v == 2 ? 3 : -1, 0.5, 1); }\n"
"vertex V vs(uint v [[vertex_id]], constant U &u [[buffer(0)]]) { return { corner(v), u.slice }; }\n"
"vertex L vl(uint v [[vertex_id]], uint i [[instance_id]], constant U &u [[buffer(0)]]) { return { corner(v), u.slice + i, u.first + i }; }\n"
"static float4 colour(uint2 p, uint l, uint s, constant U &u) {\n"
"  const float4 v = float4(uint4(val(p, l, s, 0, u.seed), val(p, l, s, 1, u.seed), val(p, l, s, 2, u.seed), val(p, l, s, 3, u.seed))); return u.kind == 1 ? v / 255 : v; }\n"
"static float deep(uint2 p, uint l, uint s, constant U &u) { return (float(val(p, l, s, 0, u.seed)) + 0.5f) / 256; }\n"
"fragment float4 fc(V in [[stage_in]], uint s [[sample_id]], constant U &u [[buffer(0)]]) { return colour(uint2(in.at.xy), in.l, s, u); }\n"
"fragment uint4 fi(V in [[stage_in]], uint s [[sample_id]], constant U &u [[buffer(0)]]) { return uint4(colour(uint2(in.at.xy), in.l, s, u)); }\n"
"fragment int4 fj(V in [[stage_in]], uint s [[sample_id]], constant U &u [[buffer(0)]]) { return int4(colour(uint2(in.at.xy), in.l, s, u)); }\n"
"struct D { float d [[depth(any)]]; };\n"
"fragment D fd(V in [[stage_in]], uint s [[sample_id]], constant U &u [[buffer(0)]]) { return { deep(uint2(in.at.xy), in.l, s, u) }; }\n"
"struct B { float4 c [[color(0)]]; float d [[depth(any)]]; };\n"
"fragment B fb(V in [[stage_in]], uint s [[sample_id]], constant U &u [[buffer(0)]]) { const uint2 p = uint2(in.at.xy); return { colour(p, in.l, s, u), deep(p, in.l, s, u) }; }\n"
"struct M { uint m [[sample_mask]]; };\n"
"fragment M fm(constant U &u [[buffer(0)]]) { return { u.mask }; }\n"
"#define EACH constant U &u [[buffer(1)]], uint3 g [[thread_position_in_grid]]\n"
"#define PUT(e) for (uint s = 0; s < u.samples; s++) o[((g.z * u.h + g.y) * u.w + g.x) * u.samples + s] = e;\n"
"kernel void readA0(texture2d_ms_array<float> t [[texture(0)]], device float4 *o [[buffer(0)]], EACH) { PUT(t.read(g.xy, g.z, s)) }\n"
"kernel void readA2(texture2d_ms_array<uint> t [[texture(0)]], device float4 *o [[buffer(0)]], EACH) { PUT(float4(t.read(g.xy, g.z, s))) }\n"
"kernel void readA3(depth2d_ms_array<float> t [[texture(0)]], device float4 *o [[buffer(0)]], EACH) { PUT(float4(t.read(g.xy, g.z, s))) }\n"
"kernel void readP0(texture2d_ms<float> t [[texture(0)]], device float4 *o [[buffer(0)]], EACH) { PUT(t.read(g.xy, s)) }\n"
"kernel void readP2(texture2d_ms<uint> t [[texture(0)]], device float4 *o [[buffer(0)]], EACH) { PUT(float4(t.read(g.xy, s))) }\n"
"kernel void readP3(depth2d_ms<float> t [[texture(0)]], device float4 *o [[buffer(0)]], EACH) { PUT(float4(t.read(g.xy, s))) }\n"
"kernel void readA4(texture2d_ms_array<int> t [[texture(0)]], device float4 *o [[buffer(0)]], EACH) { PUT(float4(t.read(g.xy, g.z, s))) }\n"
"kernel void readP4(texture2d_ms<int> t [[texture(0)]], device float4 *o [[buffer(0)]], EACH) { PUT(float4(t.read(g.xy, s))) }\n"
"kernel void readO0(texture2d_array<float> t [[texture(0)]], device float4 *o [[buffer(0)]], EACH) { PUT(t.read(g.xy, g.z)) }\n"
"kernel void readO2(texture2d_array<uint> t [[texture(0)]], device float4 *o [[buffer(0)]], EACH) { PUT(float4(t.read(g.xy, g.z))) }\n"
"kernel void readO3(depth2d_array<float> t [[texture(0)]], device float4 *o [[buffer(0)]], EACH) { PUT(float4(t.read(g.xy, g.z))) }\n"
"kernel void readV0(texture3d<float> t [[texture(0)]], device float4 *o [[buffer(0)]], EACH) { PUT(t.read(g)) }\n"
"kernel void sizes0(texture2d_ms_array<float> t [[texture(0)]], device uint4 *o [[buffer(0)]]) { *o = uint4(t.get_width(), t.get_height(), t.get_array_size(), t.get_num_samples()); }\n"
"kernel void sizes3(depth2d_ms_array<float> t [[texture(0)]], device uint4 *o [[buffer(0)]]) { *o = uint4(t.get_width(), t.get_height(), t.get_array_size(), t.get_num_samples()); }\n"
// a slice's samples side by side in one float target, w * samples wide: read by the fragment function, or a point each by the vertex function
"struct P { float4 at [[position]]; float size [[point_size]]; float4 c [[flat]]; };\n"
"static float4 place(uint i, constant U &u) { return float4((i % (u.w * u.samples) + 0.5f) * 2 / (u.w * u.samples) - 1, 1 - (i / (u.w * u.samples) + 0.5f) * 2 / u.h, 0, 1); }\n"
"vertex P pt0(uint i [[vertex_id]], texture2d_ms_array<float> t [[texture(0)]], constant U &u [[buffer(0)]])\n"
"{ const uint x = i % (u.w * u.samples); return { place(i, u), 1, t.read(uint2(x / u.samples, i / (u.w * u.samples)), u.slice, x % u.samples) }; }\n"
"vertex P pt3(uint i [[vertex_id]], depth2d_ms_array<float> t [[texture(0)]], constant U &u [[buffer(0)]])\n"
"{ const uint x = i % (u.w * u.samples); return { place(i, u), 1, float4(t.read(uint2(x / u.samples, i / (u.w * u.samples)), u.slice, x % u.samples)) }; }\n"
"fragment float4 pass(P in [[stage_in]]) { return in.c; }\n"
"fragment float4 show0(V in [[stage_in]], texture2d_ms_array<float> t [[texture(0)]], constant U &u [[buffer(0)]])\n"
"{ const uint2 p = uint2(in.at.xy); return t.read(uint2(p.x / u.samples, p.y), u.slice, p.x % u.samples); }\n"
"fragment float4 show3(V in [[stage_in]], depth2d_ms_array<float> t [[texture(0)]], constant U &u [[buffer(0)]])\n"
"{ const uint2 p = uint2(in.at.xy); return float4(t.read(uint2(p.x / u.samples, p.y), u.slice, p.x % u.samples)); }\n";

typedef struct { uint32_t seed, slice, first, kind, mask, w, h, slices, samples; } U;
typedef struct { const char *name; MTLPixelFormat format; int kind, channels; } Format;
static const Format kFormats[] = {
	{ "RGBA8", MTLPixelFormatRGBA8Unorm, Unorm, 4 },      { "R8", MTLPixelFormatR8Unorm, Unorm, 1 },         { "RG8", MTLPixelFormatRG8Unorm, Unorm, 2 },
	{ "R32F", MTLPixelFormatR32Float, Raw, 1 },           { "RGBA16F", MTLPixelFormatRGBA16Float, Raw, 4 },  { "RGBA32F", MTLPixelFormatRGBA32Float, Raw, 4 },
	{ "RGBA32UI", MTLPixelFormatRGBA32Uint, Whole, 4 },   { "RGBA32SI", MTLPixelFormatRGBA32Sint, Whole, 4 }, { "R8UI", MTLPixelFormatR8Uint, Whole, 1 },
	{ "D32F", MTLPixelFormatDepth32Float, Depth, 1 },     { "D16", MTLPixelFormatDepth16Unorm, Depth, 1 },
	{ "D32F_S8", MTLPixelFormatDepth32Float_Stencil8, Depth, 1 },
};
enum { RGBA8, R8, RG8, R32F, RGBA16F, RGBA32F, RGBA32UI, RGBA32SI, R8UI, D32F, D16, D32F_S8, kFormatCount };

static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLLibrary> gLibrary;
static NSMutableDictionary *gPipelines;
static int gCase = -1, gFirst, gLast = INT32_MAX, gRun, gWrong;
static BOOL gRange;
static char gName[160], gWhy[400];

static BOOL begin(const char *format, ...) __attribute__((format(printf, 1, 2)));
static BOOL begin(const char *format, ...)
{
	va_list a;
	va_start(a, format);
	vsnprintf(gName, sizeof gName, format, a);
	va_end(a);
	gWhy[0] = 0;
	return ++gCase >= gFirst && gCase <= gLast;
}
static void why(const char *format, ...) __attribute__((format(printf, 1, 2)));
static void why(const char *format, ...)   // (the first reason of a case)
{
	va_list a;
	va_start(a, format);
	if (!gWhy[0])
		vsnprintf(gWhy, sizeof gWhy, format, a);
	va_end(a);
}
static void end(void)
{
	gRun++, gWrong += gWhy[0] != 0;
	if (gWhy[0] || gRange)
		printf("%s %d %s%s%s\n", gWhy[0] ? "FAIL" : "ok  ", gCase, gName, gWhy[0] ? ": " : "", gWhy), fflush(stdout);
}

static uint32_t val(int x, int y, int l, int s, int c, int seed) { return (uint32_t)(x * 7 + y * 13 + l * 29 + s * 53 + c * 71 + seed * 17) & 255; }
static double held(double v, int kind) { return kind == Unorm ? v / 255 : kind == Depth ? (v + 0.5) / 256 : v; }

// What a slice should hold: left of column `split` pass `left`'s values, from there on pass `right`'s; a clear's value v as -1 - v.
typedef struct { int left, right, split; } State;
static State all(int seed) { return (State){ seed, seed, 0 }; }
static double wanted(State a, int x, int y, int l, int s, int c, int kind)
{
	const int seed = x < a.split ? a.left : a.right;
	return held(seed < 0 ? -1 - seed : val(x, y, l, s, c, seed), kind);
}

static id<MTLTexture> texture(MTLTextureType type, MTLPixelFormat format, int w, int h, int slices, int samples, int levels)
{
	MTLTextureDescriptor *d = [MTLTextureDescriptor new];
	d.textureType = type, d.pixelFormat = format, d.width = w, d.height = h, d.sampleCount = samples, d.mipmapLevelCount = levels;
	if (type == MTLTextureType3D)
		d.depth = slices;
	else
		d.arrayLength = type == MTLTextureTypeCube ? 1 : slices;
	d.storageMode = MTLStorageModePrivate;
	d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead | MTLTextureUsagePixelFormatView | (samples > 1 ? 0 : MTLTextureUsageShaderWrite);
	id<MTLTexture> t = [gDevice newTextureWithDescriptor:d];
	if (!t)
		why("no texture of type %lu, format %lu, %dx%d, %d slices, %d samples", (unsigned long)type, (unsigned long)format, w, h, slices, samples);
	return t;
}
static id<MTLTexture> multisampled(BOOL array, int f, int w, int h, int samples)
{
	return texture(array ? MTLTextureType2DMultisampleArray : MTLTextureType2DMultisample, kFormats[f].format, w, h, array ? kSlices : 1, samples, 1);
}

static id<MTLComputePipelineState> kernel(NSString *name)
{
	id p = gPipelines[name];
	NSError *error = nil;
	if (!p && (p = [gDevice newComputePipelineStateWithFunction:[gLibrary newFunctionWithName:name] error:&error]))
		gPipelines[name] = p;
	if (!p)
		why("kernel %s: %.200s", name.UTF8String, error.localizedDescription.UTF8String ?: "none");
	return p;
}

static id<MTLRenderPipelineState> render(NSString *v, NSString *f, MTLPixelFormat colour, MTLPixelFormat depth, MTLPixelFormat stencil, int samples)
{
	NSString *key = [NSString stringWithFormat:@"%@ %@ %lu %lu %lu %d", v, f, (unsigned long)colour, (unsigned long)depth, (unsigned long)stencil, samples];
	id p = gPipelines[key];
	if (p)
		return p;
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [gLibrary newFunctionWithName:v], d.fragmentFunction = [gLibrary newFunctionWithName:f];
	d.colorAttachments[0].pixelFormat = colour, d.depthAttachmentPixelFormat = depth, d.stencilAttachmentPixelFormat = stencil, d.rasterSampleCount = samples;
	d.inputPrimitiveTopology = [v hasPrefix:@"pt"] ? MTLPrimitiveTopologyClassPoint : MTLPrimitiveTopologyClassTriangle;
	NSError *error = nil;
	if ((p = [gDevice newRenderPipelineStateWithDescriptor:d error:&error]))
		gPipelines[key] = p;
	else
		why("pipeline %s: %.200s", key.UTF8String, error.localizedDescription.UTF8String ?: "none");
	return p;
}

static id<MTLDepthStencilState> tests(MTLCompareFunction depth, BOOL write, BOOL stencil)
{
	NSString *key = [NSString stringWithFormat:@"%lu %d %d", (unsigned long)depth, write, stencil];
	if (gPipelines[key])
		return gPipelines[key];
	MTLDepthStencilDescriptor *d = [MTLDepthStencilDescriptor new];
	d.depthCompareFunction = depth, d.depthWriteEnabled = write;
	if (stencil)
		d.frontFaceStencil.depthStencilPassOperation = d.backFaceStencil.depthStencilPassOperation = MTLStencilOperationReplace;
	return gPipelines[key] = [gDevice newDepthStencilStateWithDescriptor:d];
}

static BOOL finish(id<MTLCommandBuffer> cb)
{
	[cb commit];
	[cb waitUntilCompleted];
	if (cb.error)
		why("command buffer: %.250s", cb.error.localizedDescription.UTF8String);
	return !cb.error;
}

// One pass: `slice` of the attachments, or `layers` of them from it on in one draw. `colour` or `depth` may be nil. The rest of a pass in `more`.
typedef struct { int slice, layers, seed, load, cutFrom; MTLCompareFunction compare; } Pass;   // load 0: cleared to 0; cutFrom: drawn from that column on
static void draw(id<MTLCommandBuffer> cb, id<MTLTexture> colour, int kind, id<MTLTexture> depth, Pass p, void (^more)(MTLRenderPassDescriptor *))
{
	id<MTLTexture> any = colour ?: depth;
	if (!any)
		return;
	MTLRenderPassDescriptor *r = [MTLRenderPassDescriptor renderPassDescriptor];
	const MTLLoadAction load = p.load ? MTLLoadActionLoad : MTLLoadActionClear;
	if (colour)
		r.colorAttachments[0].texture = colour, r.colorAttachments[0].slice = p.slice, r.colorAttachments[0].loadAction = load, r.colorAttachments[0].storeAction = MTLStoreActionStore,
		r.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
	const BOOL stencil = depth.pixelFormat == MTLPixelFormatDepth32Float_Stencil8;
	if (depth)
		r.depthAttachment.texture = depth, r.depthAttachment.slice = p.slice, r.depthAttachment.loadAction = load, r.depthAttachment.storeAction = MTLStoreActionStore,
		r.depthAttachment.clearDepth = 1;
	if (stencil)
		r.stencilAttachment.texture = depth, r.stencilAttachment.slice = p.slice, r.stencilAttachment.loadAction = load, r.stencilAttachment.storeAction = MTLStoreActionStore;
	if (p.layers)
		r.renderTargetArrayLength = p.layers;
	if (more)
		more(r);
	NSString *f = colour && depth ? @"fb" : depth ? @"fd" : kind != Whole ? @"fc" : colour.pixelFormat == MTLPixelFormatRGBA32Sint ? @"fj" : @"fi";
	id<MTLRenderPipelineState> pipeline = render(p.layers ? @"vl" : @"vs", f, colour ? colour.pixelFormat : MTLPixelFormatInvalid, depth ? depth.pixelFormat : MTLPixelFormatInvalid,
	                                             stencil ? depth.pixelFormat : MTLPixelFormatInvalid, (int)any.sampleCount);
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:r];
	if (pipeline) {
		const U u = { .seed = (uint32_t)p.seed, .slice = (uint32_t)p.slice, .kind = (uint32_t)kind };
		[e setRenderPipelineState:pipeline];
		if (depth)
			[e setDepthStencilState:tests(p.compare ?: MTLCompareFunctionAlways, YES, NO)];
		if (p.cutFrom)
			[e setScissorRect:(MTLScissorRect){ (NSUInteger)p.cutFrom, 0, any.width - (NSUInteger)p.cutFrom, any.height }];
		[e setVertexBytes:&u length:sizeof u atIndex:0];
		[e setFragmentBytes:&u length:sizeof u atIndex:0];
		[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3 instanceCount:p.layers ?: 1];
	}
	[e endEncoding];
}

// The stencil of a slice (or, layered, of `layers` from it on), each sample of each its own: a draw a sample and layer, its mask that sample
static uint32_t stencilValue(int l, int s, int seed) { return (uint32_t)(l * 31 + s * 11 + seed * 5 + 1) & 255; }
static void drawStencil(id<MTLCommandBuffer> cb, id<MTLTexture> t, int slice, int layers, int seed, void (^more)(MTLRenderPassDescriptor *))
{
	if (!t)
		return;
	const BOOL depth = t.pixelFormat == MTLPixelFormatDepth32Float_Stencil8;
	MTLRenderPassDescriptor *r = [MTLRenderPassDescriptor renderPassDescriptor];
	if (depth)
		r.depthAttachment.texture = t, r.depthAttachment.slice = slice, r.depthAttachment.loadAction = MTLLoadActionLoad, r.depthAttachment.storeAction = MTLStoreActionStore;
	r.stencilAttachment.texture = t, r.stencilAttachment.slice = slice, r.stencilAttachment.loadAction = MTLLoadActionClear, r.stencilAttachment.storeAction = MTLStoreActionStore;
	r.renderTargetArrayLength = layers;
	if (more)
		more(r);
	id<MTLRenderPipelineState> pipeline = render(layers ? @"vl" : @"vs", @"fm", MTLPixelFormatInvalid, depth ? t.pixelFormat : MTLPixelFormatInvalid, t.pixelFormat, (int)t.sampleCount);
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:r];
	for (int l = 0; pipeline && l < (layers ?: 1); l++)
		for (int s = 0; s < (int)t.sampleCount; s++) {
			const U u = { .first = (uint32_t)l, .mask = 1u << s };
			[e setRenderPipelineState:pipeline];
			[e setDepthStencilState:tests(MTLCompareFunctionAlways, NO, YES)];
			[e setStencilReferenceValue:stencilValue(slice + l, s, seed)];
			[e setVertexBytes:&u length:sizeof u atIndex:0];
			[e setFragmentBytes:&u length:sizeof u atIndex:0];
			[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
		}
	[e endEncoding];
}

// Every sample of a texture as floats, four a sample
static id<MTLBuffer> back(id<MTLCommandBuffer> cb, id<MTLTexture> t, int kind)
{
	const MTLTextureType type = t.textureType;
	const BOOL array = type == MTLTextureType2DMultisampleArray, volume = type == MTLTextureType3D;
	id<MTLComputePipelineState> k = t ? kernel([NSString stringWithFormat:@"read%s%d", array ? "A" : volume ? "V" : type == MTLTextureType2DMultisample ? "P" : "O",
	                                                                          kind == Unorm ? 0 : t.pixelFormat == MTLPixelFormatRGBA32Sint ? 4 : kind]) : nil;
	if (!k)
		return nil;
	const U u = { .w = (uint32_t)t.width, .h = (uint32_t)t.height, .slices = (uint32_t)(volume ? t.depth : t.arrayLength), .samples = (uint32_t)t.sampleCount };
	id<MTLBuffer> b = [gDevice newBufferWithLength:16ul * u.w * u.h * u.slices * u.samples options:MTLResourceStorageModeShared];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	[e setComputePipelineState:k];
	[e setTexture:t atIndex:0];
	[e setBuffer:b offset:0 atIndex:0];
	[e setBytes:&u length:sizeof u atIndex:1];
	[e dispatchThreads:MTLSizeMake(u.w, u.h, u.slices) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
	[e endEncoding];
	return b;
}

// The samples in `b` against the formula: slice i of it holds states[i], drawn as slice first + i
static void compare(const char *what, id<MTLBuffer> b, int w, int h, int slices, int samples, int f, const State *states, int first)
{
	const Format *of = &kFormats[f];
	const double near = of->kind == Unorm ? 1e-4 : f == D16 ? 1.0 / 65535 : 0;
	const float *is = b.contents;
	int bad = 0;
	if (!b)
		return why("%s: not read", what);
	for (int l = 0; l < slices; l++)
		for (int y = 0; y < h; y++)
			for (int x = 0; x < w; x++)
				for (int s = 0; s < samples; s++, is += 4)
					for (int c = 0; c < of->channels; c++) {
						const double want = wanted(states[l], x, y, first + l, s, c, of->kind);
						if (!(fabs(is[c] - want) <= near) && !bad++)
							why("%s: slice %d (%d,%d) sample %d channel %d: %g, not %g", what, l, x, y, s, c, is[c], want);
					}
}
static void compareStencil(const char *what, id<MTLBuffer> b, int w, int h, int slices, int samples, const int *seeds)   // (seed -1: cleared to 0)
{
	const float *is = b.contents;
	if (!b)
		return why("%s: not read", what);
	for (int l = 0; l < slices; l++)
		for (int i = 0; i < w * h; i++)
			for (int s = 0; s < samples; s++, is += 4)
				if (is[0] != (seeds[l] < 0 ? 0 : stencilValue(l, s, seeds[l])))
					return why("%s: slice %d (%d,%d) sample %d: %g, not %u", what, l, i % w, i / w, s, is[0], seeds[l] < 0 ? 0 : stencilValue(l, s, seeds[l]));
}
static id<MTLTexture> stencilOf(id<MTLTexture> t) { return [t newTextureViewWithPixelFormat:MTLPixelFormatX32_Stencil8]; }

static int samplesUpTo(int most) { return [gDevice supportsTextureSampleCount:8] ? most : MIN(most, 4); }

// Every slice drawn in a pass of its own, or all in one; then one slice again from a column on, the rest of it and the others kept
static void drawing(void)
{
	static const int kSizes[][2] = { { 70, 50 }, { 257, 129 }, { 1, 1 } };
	for (int f = 0; f < kFormatCount; f++)
	for (int samples = 2; samples <= samplesUpTo(8); samples *= 2)
	for (int size = 0; size < (f == RGBA8 || f == RGBA32F || f == D32F_S8 ? 3 : 1); size++)
	for (int way = 0; way < 3; way++) @autoreleasepool {   // plain, a slice at a time, layered
		const int w = kSizes[size][0], h = kSizes[size][1], n = way ? kSlices : 1, again = way ? 2 : 0;
		const BOOL depth = kFormats[f].kind == Depth;
		if (!begin("draw %s %dx %dx%d %s", kFormats[f].name, samples, w, h, (const char *[]){ "plain", "slices", "layered" }[way]))
			continue;
		id<MTLTexture> t = multisampled(way != 0, f, w, h, samples);
		if (t) {
			id<MTLCommandBuffer> cb = [gQueue commandBuffer];
			State want[kSlices];
			for (int l = 0; l < n; l++)
				want[l] = all(way == 2 ? 40 : 3 + l);
			for (int l = 0; l < (way == 2 ? 1 : n); l++)
				draw(cb, depth ? nil : t, kFormats[f].kind, depth ? t : nil, (Pass){ .slice = l, .layers = way == 2 ? n : 0, .seed = way == 2 ? 40 : 3 + l }, nil);
			id<MTLBuffer> once = back(cb, t, kFormats[f].kind);
			draw(cb, depth ? nil : t, kFormats[f].kind, depth ? t : nil, (Pass){ .slice = again, .seed = 77, .load = 1, .cutFrom = w / 2 }, nil);
			id<MTLBuffer> twice = back(cb, t, kFormats[f].kind);
			if (finish(cb)) {
				compare("drawn", once, w, h, n, samples, f, want, 0);
				want[again] = (State){ want[again].left, 77, w / 2 };
				compare("one slice again", twice, w, h, n, samples, f, want, 0);
			}
		}
		end();
	}
}

// Slices cleared: all by one pass and then one to another colour (by a fill where 32 bits make the pixel, else by a draw)
static void clearing(void)
{
	static const int kOf[] = { RGBA8, R8, RGBA16F, RGBA32F, RGBA32UI, D32F };
	for (int i = 0; i < 6; i++)
	for (int samples = 2; samples <= samplesUpTo(8); samples *= 2) @autoreleasepool {
		const int f = kOf[i], kind = kFormats[f].kind, w = 130, h = 70;
		if (!begin("clear %s %dx", kFormats[f].name, samples))
			continue;
		id<MTLTexture> t = multisampled(YES, f, w, h, samples);
		if (t) {
			id<MTLCommandBuffer> cb = [gQueue commandBuffer];
			for (int k = 0; k < 2; k++) {
				MTLRenderPassDescriptor *r = [MTLRenderPassDescriptor renderPassDescriptor];
				MTLRenderPassAttachmentDescriptor *a = kind == Depth ? (id)r.depthAttachment : (id)r.colorAttachments[0];
				const double v = held(k ? 99 : 20, kind);
				a.texture = t, a.slice = k ? 3 : 0, a.loadAction = MTLLoadActionClear, a.storeAction = MTLStoreActionStore;
				if (kind == Depth)
					r.depthAttachment.clearDepth = v;
				else
					r.colorAttachments[0].clearColor = MTLClearColorMake(v, v, v, v);
				r.renderTargetArrayLength = k ? 0 : kSlices;
				[[cb renderCommandEncoderWithDescriptor:r] endEncoding];
			}
			id<MTLBuffer> b = back(cb, t, kind);
			State want[kSlices] = { all(-21), all(-21), all(-21), all(-100), all(-21) };
			if (finish(cb))
				compare("cleared", b, w, h, kSlices, samples, f, want, 0);
		}
		end();
	}
}

// Depth tested against each slice's own, colour and depth of one pass, and stencils
static void testing(void)
{
	const int w = 90, h = 61;
	for (int samples = 2; samples <= samplesUpTo(8); samples *= 2)
	for (int way = 0; way < 3; way++) @autoreleasepool {
		const int n = way ? kSlices : 1, layers = way == 2 ? n : 0;
		if (!begin("depth test, colour beside %dx %s", samples, (const char *[]){ "plain", "slices", "layered" }[way]))
			continue;
		id<MTLTexture> z = multisampled(way != 0, D32F, w, h, samples), c = multisampled(way != 0, RGBA32F, w, h, samples);
		if (z && c) {
			id<MTLCommandBuffer> cb = [gQueue commandBuffer];
			for (int l = 0; l < (layers ? 1 : n); l++)
				for (int k = 0; k < 2; k++)
					draw(cb, c, Raw, z, (Pass){ .slice = l, .layers = layers, .seed = k ? 9 : 2, .load = k, .compare = MTLCompareFunctionLess }, nil);
			id<MTLBuffer> zs = back(cb, z, Depth), cs = back(cb, c, Raw);
			if (finish(cb) && zs && cs) {
				const float *d = zs.contents, *is = cs.contents;
				for (int l = 0; l < n; l++)
					for (int i = 0; i < w * h; i++)
						for (int s = 0; s < samples; s++, d += 4, is += 4) {
							const uint32_t a = val(i % w, i / w, l, s, 0, 2), b = val(i % w, i / w, l, s, 0, 9);
							if (d[0] != (MIN(a, b) + 0.5f) / 256 || is[2] != val(i % w, i / w, l, s, 2, b < a ? 9 : 2))
								why("slice %d (%d,%d) sample %d: depth %g, not %g; blue %g", l, i % w, i / w, s, d[0], (MIN(a, b) + 0.5f) / 256, is[2]);
						}
			}
		}
		end();
	}
	for (int only = 0; only < 2; only++)
	for (int samples = 2; samples <= samplesUpTo(8); samples *= 2)
	for (int way = 0; way < 3; way++) @autoreleasepool {
		const int n = way ? kSlices : 1;
		if (!begin("stencil %s %dx %s", only ? "S8" : "D32F_S8", samples, (const char *[]){ "plain", "slices", "layered" }[way]))
			continue;
		id<MTLTexture> t = texture(way ? MTLTextureType2DMultisampleArray : MTLTextureType2DMultisample, only ? MTLPixelFormatStencil8 : MTLPixelFormatDepth32Float_Stencil8, w, h, n, samples, 1);
		if (t) {
			id<MTLCommandBuffer> cb = [gQueue commandBuffer];
			State want[kSlices];
			int seeds[kSlices];
			for (int l = 0; l < n; l++)
				want[l] = all(6), seeds[l] = way == 2 ? 1 : l;
			for (int l = 0; l < n && !only; l++)   // (its depth, which the stencil's draws leave)
				draw(cb, nil, Depth, t, (Pass){ .slice = l, .seed = 6 }, nil);
			for (int l = 0; l < (way == 2 ? 1 : n); l++)
				drawStencil(cb, t, l, way == 2 ? n : 0, way == 2 ? 1 : l, nil);
			if (n > 3)
				drawStencil(cb, t, 3, 0, 8, nil), seeds[3] = 8;
			id<MTLBuffer> ss = back(cb, only ? t : stencilOf(t), Whole), zs = only ? nil : back(cb, t, Depth);
			if (finish(cb)) {
				compareStencil("stencil", ss, w, h, n, samples, seeds);
				if (!only)
					compare("depth", zs, w, h, n, samples, D32F_S8, want, 0);
			}
		}
		end();
	}
}

// Colour resolved: a slice into a slice, a slice of a level, all slices of a pass into slices, faces and planes; the images beside kept
static void resolving(void)
{
	enum { Plain, Slice, Level, Slices, Cube, Volume, Ways };
	static const char *const kWays[] = { "plain", "slice", "slice of a level", "layered", "layered into a cube", "layered into a volume" };
	static const int kOf[] = { RGBA8, R8, R32F, RGBA16F, RGBA32F };
	for (int i = 0; i < 5; i++)
	for (int samples = 2; samples <= samplesUpTo(8); samples *= 2)
	for (int way = 0; way < Ways; way++)
	for (int keep = 0; keep < 2; keep++) @autoreleasepool {
		const int f = kOf[i], kind = kFormats[f].kind, w = 72, h = 72, level = way == Level, from = way == Slice || way == Level ? 3 : way >= Slices ? 1 : 0;
		const int layers = way >= Slices ? 3 : 0, to = way == Plain ? 0 : 2, images = way == Plain ? 1 : 6;
		if (!begin("resolve %s %dx %s%s", kFormats[f].name, samples, kWays[way], keep ? ", stored too" : ""))
			continue;
		id<MTLTexture> ms = multisampled(way != Plain, f, w, h, samples);
		id<MTLTexture> into = texture(way == Cube ? MTLTextureTypeCube : way == Volume ? MTLTextureType3D : MTLTextureType2DArray, kFormats[f].format, w << level, h << level, images, 1, 1 + level);
		if (ms && into) {
			id<MTLCommandBuffer> cb = [gQueue commandBuffer];
			for (int l = 0; l < images; l++) {   // what the resolve must leave: 17
				MTLRenderPassDescriptor *r = [MTLRenderPassDescriptor renderPassDescriptor];
				const double v = held(17, kind);
				r.colorAttachments[0].texture = into, r.colorAttachments[0].level = level, r.colorAttachments[0].loadAction = MTLLoadActionClear;
				if (way == Volume)
					r.colorAttachments[0].depthPlane = l;
				else
					r.colorAttachments[0].slice = l;
				r.colorAttachments[0].storeAction = MTLStoreActionStore, r.colorAttachments[0].clearColor = MTLClearColorMake(v, v, v, v);
				[[cb renderCommandEncoderWithDescriptor:r] endEncoding];
			}
			draw(cb, ms, kind, nil, (Pass){ .slice = from, .layers = layers, .seed = 12 }, ^(MTLRenderPassDescriptor *r) {
				MTLRenderPassColorAttachmentDescriptor *a = r.colorAttachments[0];
				a.resolveTexture = into, a.resolveLevel = level, a.storeAction = keep ? MTLStoreActionStoreAndMultisampleResolve : MTLStoreActionMultisampleResolve;
				if (way == Volume)
					a.resolveDepthPlane = to;
				else
					a.resolveSlice = to;
			});
			id<MTLTexture> seen = way == Volume ? into : [into newTextureViewWithPixelFormat:into.pixelFormat textureType:MTLTextureType2DArray levels:NSMakeRange(level, 1) slices:NSMakeRange(0, images)];
			id<MTLBuffer> b = back(cb, seen, kind);
			id<MTLBuffer> kept = keep ? back(cb, way == Plain ? ms : [ms newTextureViewWithPixelFormat:ms.pixelFormat textureType:MTLTextureType2DMultisampleArray
			                                                                                   levels:NSMakeRange(0, 1) slices:NSMakeRange(from, layers ?: 1)], kind) : nil;
			if (finish(cb)) {
				const float *is = b.contents;
				const double near = kind == Unorm ? 1.01 / 255 : 0;
				for (int l = 0; b && l < images; l++)
					for (int y = 0; y < h; y++)
						for (int x = 0; x < w; x++, is += 4)
							for (int c = 0; c < kFormats[f].channels; c++) {
								const BOOL hit = l >= to && l < to + (layers ?: 1);
								double sum = 0;
								for (int s = 0; s < samples; s++)
									sum += val(x, y, from + l - to, s, c, 12);
								const double want = held(hit ? sum / samples : 17, kind);
								if (!(fabs(is[c] - want) <= (hit ? near : 1e-4)))
									why("image %d (%d,%d) channel %d: %g, not %g", l, x, y, c, is[c], want);
							}
				const State want[3] = { all(12), all(12), all(12) };
				if (keep)
					compare("the samples", kept, w, h, layers ?: 1, samples, f, want, from);
				if (!b)
					why("the resolved image: not read");
			}
		}
		end();
	}
}

// Depth and stencil resolved, a slice or all of a pass, by each filter
static void resolvingDepth(void)
{
	const int w = 72, h = 46;
	for (int samples = 2; samples <= samplesUpTo(8); samples *= 2)
	for (int way = 0; way < 3; way++)
	for (int filter = 0; filter < 3; filter++)
	for (int stencil = 0; stencil < 3; stencil++) @autoreleasepool {   // none, sample 0, the depth's sample
		const int f = stencil ? D32F_S8 : D32F, texels = w * h, from = way ? 1 : 0, layers = way == 2 ? 3 : 0, to = way ? 2 : 0, images = way ? 6 : 1;
		if (!begin("depth resolve %dx %s filter %d, stencil %s", samples, (const char *[]){ "plain", "slice", "layered" }[way], filter, (const char *[]){ "none", "sample 0", "the depth's" }[stencil]))
			continue;
		id<MTLTexture> ms = multisampled(way != 0, f, w, h, samples), into = texture(MTLTextureType2DArray, kFormats[f].format, w, h, images, 1, 1);
		if (ms && into) {
			id<MTLCommandBuffer> cb = [gQueue commandBuffer];
			for (int l = 0; l < images; l++) {
				MTLRenderPassDescriptor *r = [MTLRenderPassDescriptor renderPassDescriptor];
				r.depthAttachment.texture = into, r.depthAttachment.slice = l, r.depthAttachment.loadAction = MTLLoadActionClear, r.depthAttachment.clearDepth = 0.125;
				r.depthAttachment.storeAction = MTLStoreActionStore;
				if (stencil)
					r.stencilAttachment.texture = into, r.stencilAttachment.slice = l, r.stencilAttachment.loadAction = MTLLoadActionClear, r.stencilAttachment.clearStencil = 250,
					r.stencilAttachment.storeAction = MTLStoreActionStore;
				[[cb renderCommandEncoderWithDescriptor:r] endEncoding];
			}
			void (^resolve)(MTLRenderPassDescriptor *) = ^(MTLRenderPassDescriptor *r) {
				r.depthAttachment.resolveTexture = into, r.depthAttachment.resolveSlice = to, r.depthAttachment.storeAction = MTLStoreActionStoreAndMultisampleResolve;
				r.depthAttachment.depthResolveFilter = (MTLMultisampleDepthResolveFilter)filter;
				if (stencil)
					r.stencilAttachment.resolveTexture = into, r.stencilAttachment.resolveSlice = to, r.stencilAttachment.storeAction = MTLStoreActionStoreAndMultisampleResolve,
					r.stencilAttachment.stencilResolveFilter = stencil == 2 ? MTLMultisampleStencilResolveFilterDepthResolvedSample : MTLMultisampleStencilResolveFilterSample0;
			};
			draw(cb, nil, Depth, ms, (Pass){ .slice = from, .layers = layers, .seed = 12 }, stencil ? nil : resolve);
			if (stencil)
				drawStencil(cb, ms, from, layers, 4, resolve);
			id<MTLBuffer> zs = back(cb, into, Depth), ss = stencil ? back(cb, stencilOf(into), Whole) : nil;
			if (finish(cb) && zs && (ss || !stencil)) {
				const float *d = zs.contents, *st = ss.contents;
				for (int l = 0; l < images; l++)
					for (int i = 0; i < texels; i++, d += 4, st += stencil ? 4 : 0) {
						const BOOL hit = l >= to && l < to + (layers ?: 1);
						const int at = from + l - to;
						int best = 0;
						for (int s = 1; s < samples && filter; s++) {
							const uint32_t a = val(i % w, i / w, at, s, 0, 12), b = val(i % w, i / w, at, best, 0, 12);
							best = (filter == 1 ? a < b : a > b) ? s : best;
						}
						const float want = hit ? (val(i % w, i / w, at, best, 0, 12) + 0.5f) / 256 : 0.125f;
						const float mark = hit ? stencilValue(at, stencil == 2 ? best : 0, 4) : 250;
						if (d[0] != want)
							why("slice %d (%d,%d): depth %g, not %g", l, i % w, i / w, d[0], want);
						if (stencil && st[0] != mark)
							why("slice %d (%d,%d): stencil %g, not %g", l, i % w, i / w, st[0], mark);
					}
			} else if (!gWhy[0])
				why("not read");
		}
		end();
	}
}

// Views of an array: one slice, some, another format, a swizzle; read, and drawn into
static void viewing(void)
{
	const int w = 77, h = 43;
	static const int kOf[] = { RGBA8, RGBA32F, D32F };
	static const char *const kWays[] = { "a slice", "slices", "a slice drawn into", "slices drawn into, layered", "a view's slice", "as integers", "a swizzle" };
	for (int i = 0; i < 3; i++)
	for (int samples = 2; samples <= samplesUpTo(8); samples *= 2)
	for (int way = 0; way < 7; way++) @autoreleasepool {
		const int f = kOf[i], kind = kFormats[f].kind;
		if ((way == 5 && f != RGBA8) || (way == 6 && kind == Depth) || !begin("view %s %dx %s", kFormats[f].name, samples, kWays[way]))
			continue;
		id<MTLTexture> t = multisampled(YES, f, w, h, samples);
		if (t) {
			const BOOL single = way == 0 || way == 2 || way == 4;
			const int at = way >= 5 ? 0 : way == 4 ? 3 : 2, n = way >= 5 ? kSlices : single ? 1 : 3;
			id<MTLTexture> v = way == 5 ? [t newTextureViewWithPixelFormat:MTLPixelFormatRGBA8Uint]
			                 : way == 6 ? [t newTextureViewWithPixelFormat:t.pixelFormat textureType:t.textureType levels:NSMakeRange(0, 1) slices:NSMakeRange(0, kSlices)
			                                                       swizzle:MTLTextureSwizzleChannelsMake(MTLTextureSwizzleBlue, MTLTextureSwizzleRed, MTLTextureSwizzleOne, MTLTextureSwizzleGreen)]
			                 : [t newTextureViewWithPixelFormat:t.pixelFormat textureType:single ? MTLTextureType2DMultisample : MTLTextureType2DMultisampleArray levels:NSMakeRange(0, 1)
			                                             slices:way == 4 ? NSMakeRange(1, 3) : NSMakeRange(at, n)];
			if (way == 4)   // (slice 2 of slices 1 to 3)
				v = [[t newTextureViewWithPixelFormat:t.pixelFormat textureType:t.textureType levels:NSMakeRange(0, 1) slices:NSMakeRange(1, 3)]
				        newTextureViewWithPixelFormat:t.pixelFormat textureType:MTLTextureType2DMultisample levels:NSMakeRange(0, 1) slices:NSMakeRange(2, 1)];
			if (!v || v.arrayLength != (NSUInteger)n || v.sampleCount != (NSUInteger)samples || v.textureType != (single ? MTLTextureType2DMultisample : MTLTextureType2DMultisampleArray))
				why("the view: %lu slices, %lu samples, type %lu", (unsigned long)v.arrayLength, (unsigned long)v.sampleCount, (unsigned long)v.textureType);
			id<MTLCommandBuffer> cb = [gQueue commandBuffer];
			State want[kSlices];
			for (int l = 0; l < kSlices; l++) {
				want[l] = all(l + 1);
				draw(cb, kind == Depth ? nil : t, kind, kind == Depth ? t : nil, (Pass){ .slice = l, .seed = l + 1 }, nil);
			}
			if (way == 2 || way == 3)   // (a slice of the view is numbered from 0 in the values)
				draw(cb, kind == Depth ? nil : v, kind, kind == Depth ? v : nil, (Pass){ .layers = way == 3 ? n : 0, .seed = 50 }, nil);
			id<MTLBuffer> seen = back(cb, v, way == 5 ? Whole : kind), whole = back(cb, t, kind);
			if (finish(cb) && seen && whole) {
				if (way == 2 || way == 3) {
					State drawn[3] = { all(50), all(50), all(50) };
					const size_t slice = 16ul * w * h * samples;
					compare("the view", seen, w, h, n, samples, f, drawn, 0);
					for (int l = 0; l < n; l++)
						if (memcmp((char *)whole.contents + (at + l) * slice, (char *)seen.contents + l * slice, slice))
							why("the array's slice %d is not the view's %d", at + l, l);
					compare("the slices before", whole, w, h, at, samples, f, want, 0);
				} else if (way == 6) {
					const float *is = seen.contents;
					for (int l = 0; l < n; l++)
						for (int p = 0; p < w * h * samples; p++, is += 4) {
							const int x = p / samples % w, y = p / samples / w, s = p % samples;
							const double r = held(val(x, y, l, s, 0, l + 1), kind), g = held(val(x, y, l, s, 1, l + 1), kind), blue = held(val(x, y, l, s, 2, l + 1), kind);
							if (fabs(is[0] - blue) > 1e-4 || fabs(is[1] - r) > 1e-4 || is[2] != 1 || fabs(is[3] - g) > 1e-4)
								why("slice %d (%d,%d) sample %d: %g %g %g %g", l, x, y, s, is[0], is[1], is[2], is[3]);
						}
				} else
					compare("the view", seen, w, h, n, samples, way == 5 ? RGBA32UI : f, want + at, at);
			}
		}
		end();
	}
}

// Copies of slices between arrays and plain textures, by each form
static void copying(void)
{
	const int w = 140, h = 70;
	static const int kOf[] = { RGBA8, R8, RGBA32F, D32F_S8 };
	static const char *const kWays[] = { "plain to plain", "slice to slice", "all slices", "a range", "slice to plain", "plain to slice" };
	for (int i = 0; i < 4; i++)
	for (int samples = 2; samples <= samplesUpTo(8); samples *= 2)
	for (int way = 0; way < 6; way++) @autoreleasepool {
		const int f = kOf[i], kind = kFormats[f].kind;
		if (!begin("copy %s %dx %s", kFormats[f].name, samples, kWays[way]))
			continue;
		const BOOL fromArray = way && way != 5, toArray = way && way != 4;
		const int fn = fromArray ? kSlices : 1, tn = toArray ? kSlices : 1;
		id<MTLTexture> a = multisampled(fromArray, f, w, h, samples), b = multisampled(toArray, f, w, h, samples);
		if (a && b) {
			id<MTLCommandBuffer> cb = [gQueue commandBuffer];
			const int source = fromArray ? 1 : 0, target = toArray ? 3 : 0;
			int holds[kSlices];   // the slice of `a` in each of `b`, -1: its own
			int seeds[kSlices];
			for (int l = 0; l < fn; l++) {
				draw(cb, kind == Depth ? nil : a, kind, kind == Depth ? a : nil, (Pass){ .slice = l, .seed = 5 }, nil);
				if (f == D32F_S8)
					drawStencil(cb, a, l, 0, 2, nil);
			}
			for (int l = 0; l < tn; l++) {
				draw(cb, kind == Depth ? nil : b, kind, kind == Depth ? b : nil, (Pass){ .slice = l, .seed = 90 }, nil);
				holds[l] = -1, seeds[l] = 9;
				if (f == D32F_S8)
					drawStencil(cb, b, l, 0, 9, nil);
			}
			id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
			if (way == 2 || way == 0) {
				[e copyFromTexture:a toTexture:b];
				for (int l = 0; l < tn; l++)
					holds[l] = l;
			} else if (way == 3) {
				[e copyFromTexture:a sourceSlice:1 sourceLevel:0 toTexture:b destinationSlice:2 destinationLevel:0 sliceCount:2 levelCount:1];
				holds[2] = 1, holds[3] = 2;
			} else {
				[e copyFromTexture:a sourceSlice:source sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(w, h, 1) toTexture:b destinationSlice:target
				   destinationLevel:0 destinationOrigin:MTLOriginMake(0, 0, 0)];
				holds[target] = source;
			}
			[e endEncoding];
			id<MTLBuffer> is = back(cb, b, kind), st = f == D32F_S8 ? back(cb, stencilOf(b), Whole) : nil;
			if (finish(cb) && is && (st || f != D32F_S8)) {
				const float *v = is.contents, *m = st.contents;
				for (int l = 0; l < tn; l++)
					for (int p = 0; p < w * h * samples; p++, v += 4) {
						const int x = p / samples % w, y = p / samples / w, s = p % samples, was = holds[l] < 0 ? l : holds[l];
						for (int c = 0; c < kFormats[f].channels; c++)
							if (!(fabs(v[c] - held(val(x, y, was, s, c, holds[l] < 0 ? 90 : 5), kind)) <= 1e-4 * (kind == Unorm)))
								why("slice %d (%d,%d) sample %d channel %d: %g", l, x, y, s, c, v[c]);
						if (st && m[4 * ((size_t)l * w * h * samples + p)] != stencilValue(was, s, holds[l] < 0 ? seeds[l] : 2))
							why("slice %d (%d,%d) sample %d: stencil %g", l, x, y, s, m[4 * ((size_t)l * w * h * samples + p)]);
					}
			}
		}
		end();
	}
}

// Read by a fragment and by a vertex function, and what the size queries say
static void reading(void)
{
	const int w = 40, h = 33;
	static const int kOf[] = { RGBA8, RGBA32F, D32F };
	for (int i = 0; i < 3; i++)
	for (int samples = 2; samples <= samplesUpTo(8); samples *= 2)
	for (int way = 0; way < 3; way++) @autoreleasepool {
		const int f = kOf[i], kind = kFormats[f].kind, shader = kind == Depth ? 3 : 0;
		if (!begin("%s %s %dx", (const char *[]){ "read by a fragment", "read by a vertex", "sizes" }[way], kFormats[f].name, samples))
			continue;
		id<MTLTexture> t = multisampled(YES, f, w, h, samples);
		if (t && way == 2) {
			id<MTLComputePipelineState> k = kernel([NSString stringWithFormat:@"sizes%d", shader]);
			id<MTLBuffer> b = [gDevice newBufferWithLength:512 options:MTLResourceStorageModeShared];
			id<MTLTexture> part = [t newTextureViewWithPixelFormat:t.pixelFormat textureType:t.textureType levels:NSMakeRange(0, 1) slices:NSMakeRange(1, 3)];
			id<MTLCommandBuffer> cb = [gQueue commandBuffer];
			id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
			for (int j = 0; j < 2 && k; j++) {
				[e setComputePipelineState:k];
				[e setTexture:j ? part : t atIndex:0];
				[e setBuffer:b offset:256 * j atIndex:0];
				[e dispatchThreads:MTLSizeMake(1, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
			}
			[e endEncoding];
			finish(cb);
			for (int j = 0; j < 2; j++) {
				const uint32_t *is = (const uint32_t *)b.contents + 64 * j;
				if (is[0] != w || is[1] != h || is[2] != (j ? 3 : kSlices) || is[3] != (uint32_t)samples)
					why("%s: %ux%u, %u slices, %u samples", j ? "a view of 3" : "the array", is[0], is[1], is[2], is[3]);
			}
		} else if (t) {
			id<MTLTexture> flat = texture(MTLTextureType2DArray, MTLPixelFormatRGBA32Float, w * samples, h, kSlices, 1, 1);
			id<MTLRenderPipelineState> p = render(way ? [NSString stringWithFormat:@"pt%d", shader] : @"vs", way ? @"pass" : [NSString stringWithFormat:@"show%d", shader], MTLPixelFormatRGBA32Float,
			                                      MTLPixelFormatInvalid, MTLPixelFormatInvalid, 1);
			id<MTLCommandBuffer> cb = [gQueue commandBuffer];
			State want[kSlices];
			for (int l = 0; l < kSlices; l++) {
				want[l] = all(l + 7);
				draw(cb, kind == Depth ? nil : t, kind, kind == Depth ? t : nil, (Pass){ .slice = l, .seed = l + 7 }, nil);
			}
			for (int l = 0; l < kSlices && flat && p; l++) {
				MTLRenderPassDescriptor *r = [MTLRenderPassDescriptor renderPassDescriptor];
				r.colorAttachments[0].texture = flat, r.colorAttachments[0].slice = l, r.colorAttachments[0].loadAction = MTLLoadActionClear, r.colorAttachments[0].storeAction = MTLStoreActionStore;
				id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:r];
				const U u = { .slice = (uint32_t)l, .w = w, .h = h, .samples = (uint32_t)samples };
				[e setRenderPipelineState:p];
				[e setVertexBytes:&u length:sizeof u atIndex:0];
				[e setFragmentBytes:&u length:sizeof u atIndex:0];
				if (way)
					[e setVertexTexture:t atIndex:0];
				else
					[e setFragmentTexture:t atIndex:0];
				[e drawPrimitives:way ? MTLPrimitiveTypePoint : MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:way ? w * h * samples : 3];
				[e endEncoding];
			}
			id<MTLBuffer> b = back(cb, flat, Raw);
			if (finish(cb) && p)   // (its rows are the samples in order, as `back` lays them out)
				compare("read", b, w, h, kSlices, samples, f, want, 0);
		}
		end();
	}
}

// In heaps: an array placed after another in a placement heap, and one of an automatic heap
static void heaps(void)
{
	const int w = 100, h = 60;
	static const int kOf[] = { RGBA8, RGBA32F, D32F_S8 };
	for (int i = 0; i < 3; i++)
	for (int samples = 2; samples <= samplesUpTo(8); samples *= 2)
	for (int placed = 0; placed < 2; placed++) @autoreleasepool {
		const int f = kOf[i], kind = kFormats[f].kind;
		if (!begin("%s heap %s %dx", placed ? "placement" : "automatic", kFormats[f].name, samples))
			continue;
		MTLTextureDescriptor *d = [MTLTextureDescriptor new];
		d.textureType = MTLTextureType2DMultisampleArray, d.pixelFormat = kFormats[f].format, d.width = w, d.height = h, d.arrayLength = kSlices, d.sampleCount = samples;
		d.storageMode = MTLStorageModePrivate, d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
		const MTLSizeAndAlign size = [gDevice heapTextureSizeAndAlignWithDescriptor:d];
		id<MTLTexture> t[2] = { nil, nil };
		id<MTLHeap> heap = nil;
		if (size.size && size.align) {
			const NSUInteger step = (size.size + size.align - 1) / size.align * size.align;
			MTLHeapDescriptor *hd = [MTLHeapDescriptor new];
			hd.type = placed ? MTLHeapTypePlacement : MTLHeapTypeAutomatic, hd.storageMode = MTLStorageModePrivate, hd.size = 2 * step;
			heap = [gDevice newHeapWithDescriptor:hd];
			for (int k = 0; k < 2; k++)
				t[k] = placed ? [heap newTextureWithDescriptor:d offset:k * step] : [heap newTextureWithDescriptor:d];
		}
		if (!t[0] || !t[1])
			why("no texture (%lu bytes, heap %s)", (unsigned long)size.size, heap ? "made" : "not made");
		else {
			id<MTLCommandBuffer> cb = [gQueue commandBuffer];
			State want[2][kSlices];
			for (int k = 0; k < 2; k++)
				for (int l = 0; l < kSlices; l++) {
					want[k][l] = all(k ? 30 : 60);
					draw(cb, kind == Depth ? nil : t[k], kind, kind == Depth ? t[k] : nil, (Pass){ .slice = l, .seed = k ? 30 : 60 }, nil);
				}
			id<MTLBuffer> b[2] = { back(cb, t[0], kind), back(cb, t[1], kind) };
			if (finish(cb))
				for (int k = 0; k < 2; k++)
					compare(k ? "the second" : "the first", b[k], w, h, kSlices, samples, f, want[k], 0);
		}
		end();
	}
}

// Many passes in flight: 40 command buffers of 8 passes each, every pass one slice and its resolve, none waited for but the last
static void repeating(void)
{
	const int w = 128, h = 96;
	static const int kOf[] = { RGBA8, RGBA32F };
	for (int i = 0; i < 2; i++)
	for (int samples = 2; samples <= samplesUpTo(8); samples *= 2)
	for (int array = 0; array < 2; array++) @autoreleasepool {
		const int f = kOf[i], kind = kFormats[f].kind, n = array ? kSlices : 1;
		if (!begin("320 passes %s %dx %s", kFormats[f].name, samples, array ? "slices" : "plain"))
			continue;
		id<MTLTexture> t = multisampled(array, f, w, h, samples), into = texture(MTLTextureType2DArray, kFormats[f].format, w, h, n, 1, 1);
		if (t && into) {
			State want[kSlices];
			id<MTLCommandBuffer> cb = nil;
			for (int k = 0; k < 320; k++) {
				const int l = k * 3 % n;
				if (k % 8 == 0)
					cb = [gQueue commandBuffer];
				want[l] = all(k);
				draw(cb, t, kind, nil, (Pass){ .slice = l, .seed = k }, ^(MTLRenderPassDescriptor *r) {
					r.colorAttachments[0].resolveTexture = into, r.colorAttachments[0].resolveSlice = l;
					r.colorAttachments[0].storeAction = MTLStoreActionStoreAndMultisampleResolve;
				});
				if (k % 8 == 7 && k != 319)
					[cb commit];
			}
			id<MTLBuffer> b = back(cb, t, kind), one = back(cb, into, kind);
			if (finish(cb)) {
				compare("the samples", b, w, h, n, samples, f, want, 0);
				const float *is = one.contents;
				for (int l = 0; is && l < n; l++)
					for (int p = 0; p < w * h; p++, is += 4) {
						double sum = 0;
						for (int s = 0; s < samples; s++)
							sum += val(p % w, p / w, l, s, 0, want[l].right);
						if (!(fabs(is[0] - held(sum / samples, kind)) <= (kind == Unorm ? 1.01 / 255 : 0)))
							why("resolved slice %d (%d,%d): %g, not %g", l, p % w, p / w, is[0], held(sum / samples, kind));
					}
			}
		}
		end();
	}
}

// What there is none of, and copies that cannot be: an error on the command buffer, and the next one runs
static void refusing(void)
{
	static const struct { const char *name; MTLPixelFormat format; int slices, samples, levels; } kNone[] = {
		{ "16 samples", MTLPixelFormatRGBA8Unorm, 2, 16, 1 }, { "2049 slices", MTLPixelFormatR8Unorm, 2049, 2, 1 }, { "two levels", MTLPixelFormatRGBA8Unorm, 2, 4, 2 },
		{ "BC1", MTLPixelFormatBC1_RGBA, 2, 4, 1 }, { "2049 slices of depth", MTLPixelFormatDepth32Float, 2049, 2, 1 },
	};
	for (int i = 0; i < 5; i++) {
		if (!begin("no array of %s", kNone[i].name))
			continue;
		id<MTLTexture> t = texture(MTLTextureType2DMultisampleArray, kNone[i].format, 16, 16, kNone[i].slices, kNone[i].samples, kNone[i].levels);
		gWhy[0] = 0;
		if (t)
			why("made one");
		end();
	}
	for (int i = 0; i < 3; i++) @autoreleasepool {
		if (!begin("refused copy: %s", (const char *[]){ "from a slice past the last", "to a slice past the last", "between sample counts" }[i]))
			continue;
		id<MTLTexture> a = multisampled(YES, RGBA8, 64, 64, 4), b = multisampled(YES, RGBA8, 64, 64, i == 2 ? 2 : 4);
		if (a && b) {
			id<MTLCommandBuffer> cb = [gQueue commandBuffer];
			id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
			[e copyFromTexture:a sourceSlice:i == 0 ? kSlices : 0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(64, 64, 1) toTexture:b
			    destinationSlice:i == 1 ? kSlices : 0 destinationLevel:0 destinationOrigin:MTLOriginMake(0, 0, 0)];
			[e endEncoding];
			[cb commit];
			[cb waitUntilCompleted];
			if (!cb.error)
				why("no error");
			const State want[kSlices] = { all(1), all(1), all(1), all(1), all(1) };
			cb = [gQueue commandBuffer];
			draw(cb, b, Unorm, nil, (Pass){ .layers = kSlices, .seed = 1 }, nil);
			id<MTLBuffer> is = back(cb, b, Unorm);
			if (finish(cb))
				compare("after it", is, 64, 64, kSlices, (int)b.sampleCount, RGBA8, want, 0);
		}
		end();
	}
}

static void late(int s)
{
	(void)s;
	static const char m[] = "msaa-array-probe: out of time\n";
	write(1, m, sizeof m - 1);
	_exit(3);
}

int main(int argc, char **argv)
{
	@autoreleasepool {
		if (argc > 1)
			gFirst = atoi(argv[1]), gLast = argc > 2 ? atoi(argv[2]) : gFirst, gRange = YES;
		signal(SIGALRM, late);
		alarm(120);
		gDevice = MTLCreateSystemDefaultDevice(), gQueue = [gDevice newCommandQueue], gPipelines = [NSMutableDictionary dictionary];
		NSError *error = nil;
		gLibrary = [gDevice newLibraryWithSource:kSource options:nil error:&error];
		if (!gLibrary)
			return printf("library: %s\n", error.localizedDescription.UTF8String), 2;
		static const struct { const char *name; void (*run)(void); } kParts[] = { { "draw", drawing }, { "clear", clearing }, { "test", testing }, { "resolve", resolving },
			{ "depth resolve", resolvingDepth }, { "view", viewing }, { "copy", copying }, { "read", reading }, { "heap", heaps }, { "repeat", repeating }, { "refuse", refusing } };
		for (unsigned i = 0; i < sizeof kParts / sizeof *kParts; i++) {
			const int from = gCase + 1, run = gRun, wrong = gWrong;
			kParts[i].run();
			if (gRun > run)
				printf("%-14s cases %d to %d: %d wrong of %d\n", kParts[i].name, from, gCase, gWrong - wrong, gRun - run);
		}
		printf("msaa-array-probe: %d of %d cases wrong on %s\n", gWrong, gRun, gDevice.name.UTF8String);
		return gWrong != 0;
	}
}
