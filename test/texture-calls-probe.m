// texture-calls-probe [part of a name]: every kind of Metal texture call on every shape of texture, in kernels and fragment shaders. A texel
// holds its own place: x + 16 y + 256 slice (or z) + 4096 level, and that + 1, 2, 3 in its other channels (negative for int), so each answer
// is known exactly. Each case is a library of its own: one that is refused fails alone.
//   clang -arch x86_64 -mmacosx-version-min=14.0 -fobjc-arc -O2 test/texture-calls-probe.m -framework Metal -framework Foundation -framework CoreGraphics -o texture-calls-probe
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <math.h>

static id<MTLDevice> dev;
static id<MTLCommandQueue> queue;
static const char *only;
static BOOL flat3D;   // no 3D textures with mip levels here: only their level 0 is asked about
static int cases, wrong;

enum { kSide = 8, kLevels = 4, kSlices = 3 };   // (a 1D texture: 16 texels, one level)
typedef struct { const char *type; MTLTextureType kind; int slices, dims; const char *at, *layer; bool levels, cube; } Shape;
static const Shape kShapes[] = {
	{ "texture1d", MTLTextureType1D, 1, 1, "p.x", "", false, false },
	{ "texture1d_array", MTLTextureType1DArray, kSlices, 1, "p.x", ", s", false, false },
	{ "texture2d", MTLTextureType2D, 1, 2, "p.xy", "", true, false },
	{ "texture2d_array", MTLTextureType2DArray, kSlices, 2, "p.xy", ", s", true, false },
	{ "texture3d", MTLTextureType3D, 4, 3, "uint3(p.xy, s)", "", true, false },
	{ "texturecube", MTLTextureTypeCube, 6, 2, "p.xy, s", "", true, true },
	{ "texturecube_array", MTLTextureTypeCubeArray, 12, 2, "p.xy, s % 6", ", s / 6", true, true },
};

// place(): a texel's x channel; `at` of a sample: the middle of texel p of level l; dir(): the same of a cube's face s % 6
static NSString *const kHead = @"#include <metal_stdlib>\nusing namespace metal;\n"
	"constexpr sampler near(coord::normalized, filter::nearest, mip_filter::nearest, address::clamp_to_edge);\n"
	"constexpr sampler cmp(coord::normalized, filter::nearest, compare_func::less_equal);\n"
	"static int place(uint2 p, uint s, uint l) { return int(p.x + 16 * p.y + 256 * s + 4096 * l); }\n"
	"static T4 want(uint2 p, uint s, uint l) { int v = place(p, s, l); return T4(v, v + 1, v + 2, v + 3) * SIGN; }\n"
	"static float2 uv(uint2 p, uint l) { return (float2(p) + 0.5) / float(8 >> l); }\n"
	"static float3 dir(uint2 p, uint s, uint l) { float2 c = 2 * uv(p, l) - 1; switch (s % 6) {\n"
	"case 0: return float3(1, -c.y, -c.x); case 1: return float3(-1, -c.y, c.x); case 2: return float3(c.x, 1, c.y);\n"
	"case 3: return float3(c.x, -1, -c.y); case 4: return float3(c.x, -c.y, 1); default: return float3(-c.x, -c.y, -1); } }\n"
	"struct Two { float4 got [[color(0)]], want [[color(1)]]; };\n"
	"vertex float4 all(uint i [[vertex_id]]) { return float4(i & 1 ? 3 : -1, i & 2 ? 3 : -1, 0, 1); }\n";

static void result(NSString *name, NSString *why)
{
	cases++;
	if (why)
		wrong++, printf("  %s: %s\n", name.UTF8String, why.UTF8String);
}

static int levelsOf(const Shape *k) { return k->levels && !(flat3D && k->dims == 3) ? kLevels : 1; }

static BOOL wanted(NSString *name) { return !only || strstr(name.UTF8String, only); }

static MTLPixelFormat format(int t) { return t == 0 ? MTLPixelFormatRGBA32Float : t == 1 ? MTLPixelFormatRGBA32Uint : MTLPixelFormatRGBA32Sint; }
static NSString *typeName(int t) { return @[ @"float", @"uint", @"int" ][t]; }

static id<MTLTexture> make(const Shape *k, MTLPixelFormat f, MTLTextureUsage usage)
{
	MTLTextureDescriptor *d = [MTLTextureDescriptor new];
	d.textureType = k->kind, d.pixelFormat = f, d.width = k->dims == 1 ? 16 : kSide, d.height = k->dims == 1 ? 1 : kSide;
	d.depth = k->dims == 3 ? k->slices : 1, d.arrayLength = k->cube ? k->slices / 6 : k->dims == 3 ? 1 : k->slices;
	d.mipmapLevelCount = levelsOf(k), d.storageMode = MTLStorageModePrivate, d.usage = usage;
	return [dev newTextureWithDescriptor:d];
}

static double texel(int t, int x, int y, int s, int l, int c) { return (x + 16 * y + 256 * s + 4096 * l + c) * (t == 2 ? -1 : 1); }

// Every texel of `t` to or from `b`, a level after another, a slice (of 3D: a depth) after another, rows close together
static NSUInteger copy(id<MTLCommandBuffer> cb, const Shape *k, id<MTLTexture> t, id<MTLBuffer> b, BOOL up)
{
	id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
	NSUInteger at = 0;
	for (int l = 0; l < levelsOf(k); l++)
		for (int s = 0; s < (k->dims == 3 ? MAX(k->slices >> l, 1) : k->slices); s++) {
			const NSUInteger w = k->dims == 1 ? 16 : kSide >> l, h = k->dims == 1 ? 1 : kSide >> l;
			const NSUInteger slice = k->dims == 3 ? 0 : s, z = k->dims == 3 ? s : 0;
			if (up)
				[e copyFromBuffer:b sourceOffset:at sourceBytesPerRow:16 * w sourceBytesPerImage:16 * w * h sourceSize:MTLSizeMake(w, h, 1)
				        toTexture:t destinationSlice:slice destinationLevel:l destinationOrigin:MTLOriginMake(0, 0, z)];
			else if (b)
				[e copyFromTexture:t sourceSlice:slice sourceLevel:l sourceOrigin:MTLOriginMake(0, 0, z) sourceSize:MTLSizeMake(w, h, 1) toBuffer:b
				    destinationOffset:at destinationBytesPerRow:16 * w destinationBytesPerImage:16 * w * h];
			at += 16 * w * h;
		}
	[e endEncoding];
	return at;
}

static double value(const void *p, int t, NSUInteger i) { return t == 0 ? ((const float *)p)[i] : t == 1 ? (double)((const uint32_t *)p)[i] : ((const int32_t *)p)[i]; }

// The texels of `b`: each one's place
static NSString *check(const Shape *k, int t, id<MTLBuffer> b, int level)
{
	NSUInteger i = 0;
	for (int l = 0; l < levelsOf(k); l++)
		for (int s = 0; s < (k->dims == 3 ? MAX(k->slices >> l, 1) : k->slices); s++)
			for (int y = 0; y < (k->dims == 1 ? 1 : kSide >> l); y++)
				for (int x = 0; x < (k->dims == 1 ? 16 : kSide >> l); x++)
					for (int c = 0; c < 4; c++, i++) {
						const double want = level < 0 || l == level ? texel(t, x, y, s, l, c) : 0, got = value(b.contents, t, i);
						if (got != want)
							return [NSString stringWithFormat:@"level %d, slice %d, texel %d,%d channel %d: %g, not %g", l, s, x, y, c, got, want];
					}
	return nil;
}

static id<MTLTexture> filled(const Shape *k, int t)
{
	static NSMutableDictionary *made;
	made = made ?: [NSMutableDictionary dictionary];
	NSNumber *key = @((k - kShapes) * 4 + t);
	if (!made[key]) {
		id<MTLTexture> tex = make(k, format(t), MTLTextureUsageShaderRead);
		id<MTLBuffer> b = [dev newBufferWithLength:1 << 20 options:MTLResourceStorageModeShared];
		NSUInteger i = 0;
		for (int l = 0; l < levelsOf(k); l++)
			for (int s = 0; s < (k->dims == 3 ? MAX(k->slices >> l, 1) : k->slices); s++)
				for (int y = 0; y < (k->dims == 1 ? 1 : kSide >> l); y++)
					for (int x = 0; x < (k->dims == 1 ? 16 : kSide >> l); x++)
						for (int c = 0; c < 4; c++, i++) {
							const double v = texel(t, x, y, s, l, c);
							if (t == 0) ((float *)b.contents)[i] = v; else ((int32_t *)b.contents)[i] = v;
						}
		id<MTLCommandBuffer> cb = [queue commandBuffer];
		if (tex)
			copy(cb, k, tex, b, YES);
		[cb commit];
		[cb waitUntilCompleted];
		made[key] = tex ?: (id)NSNull.null;
	}
	return made[key] == NSNull.null ? nil : made[key];
}

static id<MTLLibrary> library(int t, NSString *body, NSString **why)
{
	NSError *e = nil;
	MTLCompileOptions *o = [MTLCompileOptions new];
	o.languageVersion = MTLLanguageVersion3_1;
	o.preprocessorMacros = @{ @"T" : typeName(t), @"T4" : [typeName(t) stringByAppendingString:@"4"], @"SIGN" : t == 2 ? @"(-1)" : @"1" };
	id<MTLLibrary> l = [dev newLibraryWithSource:[kHead stringByAppendingString:body] options:o error:&e];
	if (!l)
		*why = e.localizedDescription;
	return l;
}

// A kernel over `grid` threads; `textures` from index 0, `out` at buffer 0, `params` (level and an offset) at 1
static NSString *kernel(int t, NSString *body, NSArray *textures, id<MTLBuffer> out, MTLSize grid, const int params[4])
{
	NSString *why = nil;
	NSError *e = nil;
	id<MTLLibrary> l = library(t, body, &why);
	id<MTLComputePipelineState> p = l ? [dev newComputePipelineStateWithFunction:[l newFunctionWithName:@"f"] error:&e] : nil;
	if (!p)
		return why ?: [@"no pipeline: " stringByAppendingString:e.localizedDescription ?: @"?"];
	id<MTLCommandBuffer> cb = [queue commandBuffer];
	id<MTLComputeCommandEncoder> c = [cb computeCommandEncoder];
	[c setComputePipelineState:p];
	for (NSUInteger i = 0; i < textures.count; i++)
		[c setTexture:textures[i] atIndex:i];
	if (out)
		[c setBuffer:out offset:0 atIndex:0];
	[c setBytes:params length:16 atIndex:1];
	[c dispatchThreads:grid threadsPerThreadgroup:MTLSizeMake(MIN(grid.width, 8), 1, 1)];
	[c endEncoding];
	[cb commit];
	[cb waitUntilCompleted];
	return cb.status == MTLCommandBufferStatusCompleted ? nil : cb.error.localizedDescription;
}

static NSString *compare(const float *o, NSUInteger pairs, float within)
{
	for (NSUInteger i = 0; i < pairs; i++)
		for (int c = 0; c < 4; c++)
			if (!(fabsf(o[8 * i + c] - o[8 * i + 4 + c]) <= within))
				return [NSString stringWithFormat:@"answer %lu: %g %g %g %g, not %g %g %g %g", i, o[8 * i], o[8 * i + 1], o[8 * i + 2], o[8 * i + 3], o[8 * i + 4],
				                                  o[8 * i + 5], o[8 * i + 6], o[8 * i + 7]];
	return nil;
}

// `expr` in a kernel for every texel p of every slice s at level l, against `want`
static void answers(NSString *name, const Shape *k, int t, NSString *expr, NSString *want, int level, int inset)
{
	if (!wanted(name))
		return;
	id<MTLTexture> tex = filled(k, t);
	if (!tex)
		return result(name, @"no texture");
	const NSUInteger side = k->dims == 1 ? 16 : (kSide >> level) - 2 * inset, high = k->dims == 1 ? 1 : side, slices = k->dims == 3 ? MAX(k->slices >> level, 1) : k->slices;
	id<MTLBuffer> out = [dev newBufferWithLength:32 * 16 * 16 * 16 options:MTLResourceStorageModeShared];
	const int params[4] = { level, 1, 0, 0 };
	NSString *body = [NSString stringWithFormat:@"kernel void f(%s<T, %s> t [[texture(0)]], device float4 *o [[buffer(0)]], constant int4 &a [[buffer(1)]], uint3 g [[thread_position_in_grid]],"
	                                             " uint3 n [[threads_per_grid]]) { uint2 p = g.xy + %d; uint s = g.z, l = a.x; (void)l; uint i = 2 * (g.x + n.x * (g.y + n.y * g.z));"
	                                             " o[i] = float4(%@); o[i + 1] = float4(%@); }", k->type, [expr containsString:@"read"] ? "access::read" : "access::sample", inset, expr, want];
	NSString *why = kernel(t, body, @[ tex ], out, MTLSizeMake(side, high, slices), params);
	result(name, why ?: compare(out.contents, side * high * slices, 0));
}

// `expr` in a fragment shader, 8 x 8 pixels a slice s: p the pixel
static void drawn(NSString *name, const Shape *k, int t, NSString *decl, id<MTLTexture> tex, NSString *expr, NSString *want, float within)
{
	if (!wanted(name))
		return;
	if (!tex)
		return result(name, @"no texture");
	NSString *why = nil;
	NSError *e = nil;
	id<MTLLibrary> l = library(t, [NSString stringWithFormat:@"fragment Two f(float4 at [[position]], %@ t [[texture(0)]], constant int4 &a [[buffer(0)]]) { uint2 p = uint2(at.xy); uint s = a.x;"
	                                                          " (void)s; Two r; r.got = float4(%@); r.want = float4(%@); return r; }", decl, expr, want], &why);
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [l newFunctionWithName:@"all"], d.fragmentFunction = [l newFunctionWithName:@"f"];
	d.colorAttachments[0].pixelFormat = d.colorAttachments[1].pixelFormat = MTLPixelFormatRGBA32Float;
	id<MTLRenderPipelineState> p = l ? [dev newRenderPipelineStateWithDescriptor:d error:&e] : nil;
	if (!p)
		return result(name, why ?: [@"no pipeline: " stringByAppendingString:e.localizedDescription ?: @"?"]);
	id<MTLBuffer> out = [dev newBufferWithLength:65536 options:MTLResourceStorageModeShared];
	float *pairs = malloc(32 * 64);
	for (int s = 0; !why && s < k->slices; s++) {
		id<MTLCommandBuffer> cb = [queue commandBuffer];
		MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor new];
		id<MTLTexture> to[2];
		for (int i = 0; i < 2; i++) {
			MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA32Float width:8 height:8 mipmapped:NO];
			td.usage = MTLTextureUsageRenderTarget, td.storageMode = MTLStorageModePrivate;
			pass.colorAttachments[i].texture = to[i] = [dev newTextureWithDescriptor:td];
			pass.colorAttachments[i].loadAction = MTLLoadActionClear, pass.colorAttachments[i].storeAction = MTLStoreActionStore;
			pass.colorAttachments[i].clearColor = MTLClearColorMake(-7 - i, 0, 0, 0);
		}
		id<MTLRenderCommandEncoder> r = [cb renderCommandEncoderWithDescriptor:pass];
		const int params[4] = { s, 1, 0, 0 };
		[r setRenderPipelineState:p];
		[r setFragmentTexture:tex atIndex:0];
		[r setFragmentBytes:params length:16 atIndex:0];
		[r drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
		[r endEncoding];
		id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
		for (int i = 0; i < 2; i++)
			[b copyFromTexture:to[i] sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(8, 8, 1) toBuffer:out destinationOffset:32768 * i
			    destinationBytesPerRow:256 destinationBytesPerImage:2048];
		[b endEncoding];
		[cb commit];
		[cb waitUntilCompleted];
		if (cb.status != MTLCommandBufferStatusCompleted)
			why = cb.error.localizedDescription;
		for (int y = 0; y < 8; y++)
			for (int x = 0; x < 8; x++)
				for (int i = 0; i < 2; i++)
					memcpy(pairs + 8 * (8 * y + x) + 4 * i, (char *)out.contents + 32768 * i + 256 * y + 16 * x, 16);
		if (!why && (why = compare(pairs, 64, within)))
			why = [NSString stringWithFormat:@"slice %d, %@", s, why];
	}
	free(pairs);
	result(name, why);
}

int main(int argc, char **argv)
{
	@autoreleasepool {
		dev = MTLCreateSystemDefaultDevice();
		queue = [dev newCommandQueue];
		only = argc > 1 ? argv[1] : NULL;
		if ((flat3D = !make(&kShapes[4], MTLPixelFormatRGBA32Float, MTLTextureUsageShaderRead)))
			printf("  (3D textures with mip levels are not made here: level 0 alone)\n");
		for (NSUInteger n = 0; n < sizeof kShapes / sizeof *kShapes; n++)
			for (int t = 0; t < 3; t++) {
				const Shape *k = &kShapes[n];
				NSString *type = [NSString stringWithFormat:@"%s<%@>", k->type, typeName(t)], *layer = @(k->layer), *full = [NSString stringWithFormat:@"%s%s", k->at, k->layer];
				// where texel p of level l is, in the sampler's coordinates
				NSString *(^where)(NSString *) = ^(NSString *l) {
					return k->dims == 1 ? [NSString stringWithFormat:@"(p.x + 0.5) / 16%@", layer]
					       : k->cube    ? [NSString stringWithFormat:@"dir(p, s, %@)%@", l, layer]
					       : k->dims == 3 ? [NSString stringWithFormat:@"float3(uv(p, %@), (s + 0.5) / float(4 >> %@))", l, l]
					                      : [NSString stringWithFormat:@"uv(p, %@)%@", l, layer];
				};
				for (int l = 0; l < MIN(levelsOf(k), 2); l++) {
					NSString *on = l ? @", level 1" : @"";
					answers([type stringByAppendingFormat:@" read%@", on], k, t, [NSString stringWithFormat:@"t.read(%@%@)", full, k->levels ? @", l" : @""], @"want(p, s, l)", l, 0);
					if (k->levels)
						answers([type stringByAppendingFormat:@" sample%@", on], k, t, [NSString stringWithFormat:@"t.sample(near, %@, level(l))", where(@"l")], @"want(p, s, l)", l, 0);
					// written: that level of a cleared texture, the rest still 0
					NSString *name = [type stringByAppendingFormat:@" write%@", on];
					if (wanted(name) && !(l && k->dims == 3)) {
						id<MTLTexture> tex = make(k, format(t), MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite);
						id<MTLBuffer> all = [dev newBufferWithLength:1 << 20 options:MTLResourceStorageModeShared];
						id<MTLCommandBuffer> cb = [queue commandBuffer];
						if (tex)
							copy(cb, k, tex, all, YES);
						[cb commit];
						const int params[4] = { l };
						NSString *why = !tex ? @"no texture" : kernel(t, [NSString stringWithFormat:@"kernel void f(%s<T, access::write> t [[texture(0)]], constant int4 &a [[buffer(1)]], uint3 g [[thread_position_in_grid]])"
						                                               " { uint2 p = g.xy; uint s = g.z, l = a.x; t.write(want(p, s, l), %@%@); }", k->type, full, l ? @", l" : @""], @[ tex ], nil,
						                                             MTLSizeMake(k->dims == 1 ? 16 : kSide >> l, k->dims == 1 ? 1 : kSide >> l, k->slices), params);
						if (!why) {
							cb = [queue commandBuffer];
							copy(cb, k, tex, all, NO);
							[cb commit];
							[cb waitUntilCompleted];
							why = check(k, t, all, l);
						}
						result(name, why);
					}
				}
				if (!k->levels) {
					answers([type stringByAppendingString:@" sample"], k, t, [NSString stringWithFormat:@"t.sample(near, %@)", where(@"0")], @"want(p, s, 0)", 0, 0);
					continue;
				}
				if (!k->cube) {   // an offset, constant and not
					NSString *one = k->dims == 3 ? @"int3(1, 1, 0)" : @"int2(1)", *run = k->dims == 3 ? @"int3(a.y, a.y, 0)" : @"int2(a.y)";
					answers([type stringByAppendingString:@" sample, offset"], k, t, [NSString stringWithFormat:@"t.sample(near, %@, level(l), %@)", where(@"l"), one], @"want(p + 1, s, l)", 0, 1);
					answers([type stringByAppendingString:@" sample, run-time offset"], k, t, [NSString stringWithFormat:@"t.sample(near, %@, level(l), %@)", where(@"l"), run], @"want(p + 1, s, l)", 0, 1);
				}
				if (k->dims == 2) {   // the four texels round the corner after p, as (x, y + 1), (x + 1, y + 1), (x + 1, y), (x, y): of a cube from its u, v
					NSString *corner = k->cube ? [NSString stringWithFormat:@"(dir(p, s, 0) + dir(p + 1, s, 0)) / 2%@", layer] : [NSString stringWithFormat:@"(uv(p, 0) + 1.0 / 16)%@", layer];
					for (int c = 0; c < 4; c += 2)
						answers([type stringByAppendingFormat:@" gather, component %c", "xyzw"[c]], k, t, [NSString stringWithFormat:@"t.gather(near, %@%@, component::%c)", corner, k->cube ? @"" : @", int2(0)", "xyzw"[c]],
						        [NSString stringWithFormat:@"T4(want(p + uint2(0, 1), s, 0)[%d], want(p + 1, s, 0)[%d], want(p + uint2(1, 0), s, 0)[%d], want(p, s, 0)[%d])", c, c, c, c], 0, 1);
					if (!k->cube)
						answers([type stringByAppendingString:@" gather, offset"], k, t, [NSString stringWithFormat:@"t.gather(near, %@, int2(1), component::x)", corner],
						        @"T4(want(p + uint2(1, 2), s, 0).x, want(p + 2, s, 0).x, want(p + uint2(2, 1), s, 0).x, want(p + 1, s, 0).x)", 0, 2);
				}
				// slopes of two texels a pixel: level 1; of a face, dir() by a step of its u and of its v
				NSString *slope = k->cube      ? @"gradientcube(dir(uint2(1, 0), s, 0) * 2 - dir(uint2(0), s, 0) * 2, dir(uint2(0, 1), s, 0) * 2 - dir(uint2(0), s, 0) * 2)"
				                  : k->dims == 3 ? @"gradient3d(float3(2.0 / 8, 0, 0), float3(0, 2.0 / 8, 0))"
				                                 : @"gradient2d(float2(2.0 / 8, 0), float2(0, 2.0 / 8))";
				const BOOL mips = levelsOf(k) > 1;
				if (mips)
					answers([type stringByAppendingString:@" sample, gradients"], k, t, [NSString stringWithFormat:@"t.sample(near, %@, %@)", where(@"1"), slope], @"want(p, s, 1)", 1, 0);
				NSString *decl = [NSString stringWithFormat:@"%s<T>", k->type];
				id<MTLTexture> tex = filled(k, t);
				NSString *half = k->dims == 3 ? @"want(p / 2, s / 2, 1)" : @"want(p / 2, s, 1)";
				drawn([type stringByAppendingString:@" sample, drawn"], k, t, decl, tex, [NSString stringWithFormat:@"t.sample(near, %@)", where(@"0")], @"want(p, s, 0)", 0);
				if (!mips)
					continue;
				drawn([type stringByAppendingString:@" sample, bias, drawn"], k, t, decl, tex, [NSString stringWithFormat:@"t.sample(near, %@, bias(1))", where(@"0")], half, 0);
				drawn([type stringByAppendingString:@" sample, minimum LOD, drawn"], k, t, decl, tex, [NSString stringWithFormat:@"t.sample(near, %@, min_lod_clamp(1))", where(@"0")], half, 0);
				if (t == 0) {
					NSString *place = k->cube ? @"dir(p, s, 0)" : k->dims == 3 ? @"float3(uv(p, 0) * 2, 0)" : @"uv(p, 0) * 2";
					NSString *lod = k->cube ? @"0" : @"1";   // (a cube's face, pixel for texel, is level 0 or below: unclamped not asked)
					drawn([type stringByAppendingString:@" LOD, drawn"], k, t, decl, tex,
					      [NSString stringWithFormat:@"t.calculate_clamped_lod(near, %@), %@, 0, 0", place, k->cube ? @"0" : [NSString stringWithFormat:@"t.calculate_unclamped_lod(near, %@ * 8) - 3", place]],
					      [NSString stringWithFormat:@"%@, %@, 0, 0", lod, k->cube ? @"0" : @"1"], k->cube ? 0.3f : 0.02f);
				}
			}

		// texture atomics: exchange, add, or, max, load
		for (int n = 0; n < 6; n++)
			for (int t = 1; t < 3; t++) {
				const Shape *k = n < 5 ? &kShapes[n] : NULL   /* (no cubes) */;
				NSString *name = [NSString stringWithFormat:@"%s<%@> atomics", k ? k->type : "texture_buffer", typeName(t)];
				if (!wanted(name))
					continue;
				const MTLPixelFormat f = t == 1 ? MTLPixelFormatR32Uint : MTLPixelFormatR32Sint;
				MTLTextureUsage usage = MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite;
				if (@available(macOS 14.0, *))
					usage |= MTLTextureUsageShaderAtomic;
				id<MTLBuffer> texels = [dev newBufferWithLength:4096 options:MTLResourceStorageModePrivate], out = [dev newBufferWithLength:65536 options:MTLResourceStorageModeShared];
				id<MTLTexture> tex;
				if (k) {
					Shape flat = *k;
					flat.levels = false;
					tex = make(&flat, f, usage);
				} else {
					tex = [texels newTextureWithDescriptor:[MTLTextureDescriptor textureBufferDescriptorWithPixelFormat:f width:16 resourceOptions:MTLResourceStorageModePrivate usage:usage] offset:0 bytesPerRow:64];
				}
				const int params[4] = {};
				const int slices = k ? k->slices : 1, high = k && k->dims > 1 ? kSide : 1, wide = high > 1 ? kSide : 16;
				NSString *p = k ? [NSString stringWithFormat:@"%s%s", k->at, k->layer] : @"p.x";
				NSString *why = !tex ? @"no texture" : kernel(t, [NSString stringWithFormat:@"kernel void f(%s<T, access::read_write> t [[texture(0)]], device float4 *o [[buffer(0)]], uint3 g [[thread_position_in_grid]],"
				        " uint3 n [[threads_per_grid]]) { uint2 p = g.xy; uint s = g.z, i = 2 * (g.x + n.x * (g.y + n.y * g.z)); T v = want(p, s, 0).x; t.atomic_exchange(%@, T4(v));"
				        " T a = t.atomic_fetch_add(%@, T4(3)).x, b = t.atomic_fetch_max(%@, T4(9999)).x, c = t.atomic_fetch_xor(%@, T4(5)).x, d = t.atomic_load(%@).x;"
				        " o[i] = float4(a, b, c, d); o[i + 1] = float4(v, v + 3, 9999, 9999 ^ 5); }", k ? k->type : "texture_buffer", p, p, p, p, p], @[ tex ], out, MTLSizeMake(wide, high, slices), params);
				result(name, why ?: compare(out.contents, wide * high * slices, 0));
				// store, a compare-exchange that must not happen (what was there comes back) and one that must (weak: again if it failed for nothing)
				why = !tex ? @"no texture" : kernel(t, [NSString stringWithFormat:@"kernel void f(%s<T, access::read_write> t [[texture(0)]], device float4 *o [[buffer(0)]], uint3 g [[thread_position_in_grid]],"
				        " uint3 n [[threads_per_grid]]) { uint2 p = g.xy; uint s = g.z, i = 2 * (g.x + n.x * (g.y + n.y * g.z)); T v = want(p, s, 0).x; t.atomic_store(T4(v + 7), %@);"
				        " T4 a = T4(v + 1), b = T4(v + 7); bool no = t.atomic_compare_exchange_weak(%@, &a, T4(50)), yes = false;"
				        " for (int k = 0; k < 100 && !yes; k++) yes = t.atomic_compare_exchange_weak(%@, &b, T4(v + 70));"
				        " o[i] = float4(no, a.x, yes, t.atomic_load(%@).x); o[i + 1] = float4(0, v + 7, 1, v + 70); }", k ? k->type : "texture_buffer", p, p, p, p], @[ tex ], out, MTLSizeMake(wide, high, slices), params);
				result([name stringByAppendingString:@", store and compare-exchange"], why ?: compare(out.contents, wide * high * slices, 0));
			}

		// texture<ulong> over RG32Uint: a write, maximum and minimum of 64 bits, what a read gives beside x
		for (int n = 0; n < 6; n++) {
			const Shape *k = n < 5 ? &kShapes[n] : NULL;
			const char *type = k ? k->type : "texture_buffer";
			NSString *name = [NSString stringWithFormat:@"%s<ulong>", type];
			if (!wanted(name))
				continue;
			if (@available(macOS 14.0, *)) {
				const MTLTextureUsage usage = MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite | MTLTextureUsageShaderAtomic;
				id<MTLBuffer> out = [dev newBufferWithLength:65536 options:MTLResourceStorageModeShared], texels = [dev newBufferWithLength:4096 options:MTLResourceStorageModePrivate];
				Shape flat = k ? *k : (Shape) {};
				flat.levels = false;
				id<MTLTexture> tex = k ? make(&flat, MTLPixelFormatRG32Uint, usage)
				                       : [texels newTextureWithDescriptor:[MTLTextureDescriptor textureBufferDescriptorWithPixelFormat:MTLPixelFormatRG32Uint width:16 resourceOptions:MTLResourceStorageModePrivate usage:usage] offset:0 bytesPerRow:128];
				const int params[4] = {};
				const int slices = k ? k->slices : 1, high = k && k->dims > 1 ? kSide : 1, wide = high > 1 ? kSide : 16;
				NSString *p = k ? [NSString stringWithFormat:@"%s%s", k->at, k->layer] : @"p.x";
				NSString *why = !tex ? @"no texture" : kernel(1, [NSString stringWithFormat:@"kernel void f(%s<ulong, access::read_write> t [[texture(0)]], device float4 *o [[buffer(0)]], uint3 g [[thread_position_in_grid]],"
				        " uint3 n [[threads_per_grid]]) { uint2 p = g.xy; uint s = g.z, i = 2 * (g.x + n.x * (g.y + n.y * g.z)); ulong v = 0x7000000000000000ul + (ulong(want(p, s, 0).x) << 32) + 0xfffffff0u;"
				        " t.write(ulong4(v, 9, 8, 7), %@); t.fence(); ulong4 a = t.read(%@); t.atomic_max(%@, ulong4(v + 32)); t.fence(); ulong b = t.read(%@).x; t.atomic_max(%@, ulong4(v));"
				        " t.atomic_min(%@, ulong4(v + 16)); t.fence(); ulong c = t.read(%@).x; o[i] = float4(all(a == ulong4(v, 0, 0, 1)), b == v + 32, c == v + 16, 0); o[i + 1] = float4(1, 1, 1, 0); }",
				        type, p, p, p, p, p, p, p], @[ tex ], out, MTLSizeMake(wide, high, slices), params);
				result(name, why ?: compare(out.contents, wide * high * slices, 0));
			}
		}

		// a texture buffer's width, one row of the card's and more
		for (int n = 0; n < 2; n++) {
			const int width = n ? 24000 : 1000, params[4] = {};
			id<MTLBuffer> texels = [dev newBufferWithLength:width * 16 options:MTLResourceStorageModePrivate], out = [dev newBufferWithLength:64 options:MTLResourceStorageModeShared];
			id<MTLTexture> tex = [texels newTextureWithDescriptor:[MTLTextureDescriptor textureBufferDescriptorWithPixelFormat:MTLPixelFormatR32Uint width:width resourceOptions:MTLResourceStorageModePrivate
			                                                                                                      usage:MTLTextureUsageShaderRead] offset:0 bytesPerRow:width * 4];
			NSString *why = !tex ? @"no texture" : kernel(1, @"kernel void f(texture_buffer<T> t [[texture(0)]], device float4 *o [[buffer(0)]]) { o[0] = float4(t.get_width(), 0, 0, 0); }", @[ tex ], out, MTLSizeMake(1, 1, 1), params);
			((float *)out.contents)[4] = width;
			result([NSString stringWithFormat:@"texture_buffer get_width, %d", width], why ?: compare(out.contents, 1, 0));
		}

		// a texture over a buffer, written
		for (int t = 0; t < 3; t++) {
			NSString *name = [NSString stringWithFormat:@"texture_buffer<%@> write", typeName(t)];
			if (!wanted(name))
				continue;
			id<MTLBuffer> texels = [dev newBufferWithLength:1024 options:MTLResourceStorageModeShared];
			id<MTLTexture> tex = [texels newTextureWithDescriptor:[MTLTextureDescriptor textureBufferDescriptorWithPixelFormat:format(t) width:16 resourceOptions:MTLResourceStorageModeShared
			                                                                                                      usage:MTLTextureUsageShaderWrite] offset:0 bytesPerRow:256];
			const int params[4] = {};
			NSString *why = !tex ? @"no texture" : kernel(t, @"kernel void f(texture_buffer<T, access::write> t [[texture(0)]], uint3 g [[thread_position_in_grid]]) { t.write(want(g.xy, 0, 0), g.x); }", @[ tex ], nil,
			                                             MTLSizeMake(16, 1, 1), params);
			for (int i = 0; !why && i < 64; i++)
				if (value(texels.contents, t, i) != texel(t, i / 4, 0, 0, 0, i % 4))
					why = [NSString stringWithFormat:@"value %d: %g, not %g", i, value(texels.contents, t, i), texel(t, i / 4, 0, 0, 0, i % 4)];
			result(name, why);
		}

		// depth: slice s cleared to (s + 1) / 16, read and asked about with slopes, offsets and minimum LODs
		static const Shape kDepth[] = {
			{ "depth2d", MTLTextureType2D, 1, 2, "p", "", false, false }, { "depth2d_array", MTLTextureType2DArray, kSlices, 2, "p", ", s", false, false },
			{ "depthcube", MTLTextureTypeCube, 6, 2, "p, s", "", false, true }, { "depthcube_array", MTLTextureTypeCubeArray, 12, 2, "p, s % 6", ", s / 6", false, true } };
		for (int n = 0; n < 4; n++) {
			const Shape *k = &kDepth[n];
			id<MTLTexture> tex = make(k, MTLPixelFormatDepth32Float, MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead);
			id<MTLCommandBuffer> cb = [queue commandBuffer];
			for (int s = 0; tex && s < k->slices; s++) {
				MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor new];
				pass.depthAttachment.texture = tex, pass.depthAttachment.slice = s, pass.depthAttachment.clearDepth = (s + 1) / 16.0;
				pass.depthAttachment.loadAction = MTLLoadActionClear, pass.depthAttachment.storeAction = MTLStoreActionStore;
				[[cb renderCommandEncoderWithDescriptor:pass] endEncoding];
			}
			[cb commit];
			NSString *decl = [NSString stringWithFormat:@"%s<float>", k->type], *w = [NSString stringWithFormat:k->cube ? @"dir(p, s, 0)%s" : @"uv(p, 0)%s", k->layer];
			NSString *slope = k->cube ? @"gradientcube(float3(0), float3(0))" : @"gradient2d(float2(0), float2(0))", *off = k->cube ? @"" : @", int2(a.y)", *name = @(k->type);
			drawn([name stringByAppendingString:@" read"], k, 0, decl, tex, [NSString stringWithFormat:@"t.read(%s%s)", k->at, k->layer], @"(s + 1) / 16.0", 0);
			drawn([name stringByAppendingString:@" sample, gradients"], k, 0, decl, tex, [NSString stringWithFormat:@"t.sample(near, %@, %@%@)", w, slope, k->cube ? @"" : @", int2(1)"], @"(s + 1) / 16.0", 0);
			drawn([name stringByAppendingString:@" sample, minimum LOD"], k, 0, decl, tex, [NSString stringWithFormat:@"t.sample(near, %@, min_lod_clamp(0.5))", w], @"(s + 1) / 16.0", 0);
			drawn([name stringByAppendingString:@" compare, gradients"], k, 0, decl, tex,
			      [NSString stringWithFormat:@"t.sample_compare(cmp, %@, (s + 1) / 16.0 - 0.01, %@%@), t.sample_compare(cmp, %@, (s + 1) / 16.0 + 0.01, %@%@), 0, 0", w, slope, off, w, slope, off], @"1, 0, 0, 0", 0);
			drawn([name stringByAppendingString:@" compare, minimum LOD"], k, 0, decl, tex,
			      [NSString stringWithFormat:@"t.sample_compare(cmp, %@, (s + 1) / 16.0 - 0.01, min_lod_clamp(0.5)), t.sample_compare(cmp, %@, (s + 1) / 16.0 + 0.01, min_lod_clamp(0.5)), 0, 0", w, w], @"1, 0, 0, 0", 0);
			if (!k->cube)
				drawn([name stringByAppendingString:@" compare, run-time offset"], k, 0, decl, tex,
				      [NSString stringWithFormat:@"t.sample_compare(cmp, %@, (s + 1) / 16.0 - 0.01, int2(a.y)), t.sample_compare(cmp, %@, (s + 1) / 16.0 + 0.01, int2(a.y)), 0, 0", w, w], @"1, 0, 0, 0", 0);
		}

		// multisampled: a depth and a colour target cleared, each sample read
		for (int depth = 0; depth < 2; depth++) {
			MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:depth ? MTLPixelFormatDepth32Float : MTLPixelFormatRGBA16Float width:8 height:8 mipmapped:NO];
			d.textureType = MTLTextureType2DMultisample, d.sampleCount = 4, d.storageMode = MTLStorageModePrivate, d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
			id<MTLTexture> tex = [dev newTextureWithDescriptor:d];
			id<MTLCommandBuffer> cb = [queue commandBuffer];
			MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor new];
			MTLRenderPassAttachmentDescriptor *a = depth ? pass.depthAttachment : pass.colorAttachments[0];
			a.texture = tex, a.loadAction = MTLLoadActionClear, a.storeAction = MTLStoreActionStore;
			pass.depthAttachment.clearDepth = 0.25, pass.colorAttachments[0].clearColor = MTLClearColorMake(0.25, 0.25, 0.25, 0.25);
			[[cb renderCommandEncoderWithDescriptor:pass] endEncoding];
			[cb commit];
			drawn(depth ? @"depth2d_ms read" : @"texture2d_ms read", &kDepth[0], 0, depth ? @"depth2d_ms<float>" : @"texture2d_ms<float>", tex,
			      depth ? @"t.read(p, p.x % 4), t.get_num_samples(), t.get_width(), t.get_height()" : @"t.read(p, p.x % 4).x, t.get_num_samples(), t.get_width(), t.get_height()", @"0.25, 4, 8, 8", 0);
		}
		printf("texture-calls-probe: %d of %d cases wrong on %s\n", wrong, cases, dev.name.UTF8String);
		return wrong != 0;
	}
}
