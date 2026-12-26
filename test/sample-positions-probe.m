// sample-positions-probe: programmed sample positions (MTLRenderPassDescriptor setSamplePositions:count:) with 2, 4 and 8 samples. Every sample
// a kernel reads and every resolved pixel is compared with a rasteriser on the CPU below: coverage, depth and stencil at each sample's position,
// from the positions alone. Then what fragment functions see of them, resolved depths, and counts that have to be refused. Prints one line a
// case; exit 1 when one is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/sample-positions-probe.m -o sample-positions-probe
//   ./sample-positions-probe [first case [last case]]   (all of them without one)
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

static NSString *const kSource = @"#include <metal_stdlib>\n#include <metal_command_buffer>\n"
"using namespace metal;\n"
"struct V { float4 position [[position]]; float2 own [[sample_perspective]]; float2 mid [[centroid_perspective]]; };\n"
"struct Own { float4 position [[position]]; float2 own [[sample_perspective]]; };\n"
"struct Mid { float4 position [[position]]; float2 mid [[centroid_perspective]]; };\n"
"struct P { float4 colour; };\n"
"vertex V vtx(uint i [[vertex_id]], constant float4 *p [[buffer(0)]], constant float2 &size [[buffer(1)]]) {\n"
"  const float2 at = float2(p[i].x + 1, 1 - p[i].y) / 2 * size; return { p[i], at, at }; }\n"
"fragment float4 solid(constant P &p [[buffer(0)]]) { return p.colour; }\n"
"fragment float4 told(uint s [[sample_id]]) { return float4(get_sample_position(s), s, 1); }\n"
"fragment float4 own(Own in [[stage_in]]) { return float4(in.own - floor(in.position.xy), 0, 1); }\n"
"fragment float4 middle(Mid in [[stage_in]]) { return float4(in.mid - floor(in.position.xy), 0, 1); }\n"
"fragment void notes(float4 at [[position]], uint s [[sample_id]], constant uint2 &size [[buffer(1)]], device float4 *o [[buffer(2)]]) {\n"
"  o[(uint(at.y) * size.x + uint(at.x)) * size.y + s] = float4(get_sample_position(s), s, 1); }\n"
"struct Commands { command_buffer list [[id(0)]]; };\n"
"kernel void encodes(device Commands &c [[buffer(0)]]) { render_command(c.list, 0).draw_primitives(primitive_type::triangle, 0, 3, 1, 0); }\n"
// a sample's colour as a number: 0 clear, 1 red, 2 green, 3 blue, 7 none of them; four bits a sample
"static uint code(float4 c) {\n"
"  const uint r = c.r == 1, g = c.g == 1, b = c.b == 1, a = c.a == 1, zeros = uint(c.r == 0) + uint(c.g == 0) + uint(c.b == 0) + uint(c.a == 0);\n"
"  return zeros == 4 ? 0 : (a && zeros == 2 && r + g + b == 1) ? r + 2 * g + 3 * b : 7; }\n"
"kernel void codes(texture2d_ms<float> t [[texture(0)]], device uint *out [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {\n"
"  if (at.x >= t.get_width() || at.y >= t.get_height()) return;\n"
"  uint v = 0; const uint n = t.get_num_samples(); for (uint i = 0; i < n; i++) v |= code(t.read(at, i)) << (4 * i);\n"
"  out[at.y * t.get_width() + at.x] = v; }\n"
"kernel void codes1(texture2d<float> t [[texture(0)]], device uint *out [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {\n"
"  if (at.x < t.get_width() && at.y < t.get_height()) out[at.y * t.get_width() + at.x] = code(t.read(at)); }\n"
"kernel void values(texture2d_ms<float> t [[texture(0)]], device float4 *out [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {\n"
"  if (at.x >= t.get_width() || at.y >= t.get_height()) return;\n"
"  const uint n = t.get_num_samples(); for (uint i = 0; i < n; i++) out[(at.y * t.get_width() + at.x) * n + i] = t.read(at, i); }\n"
"kernel void values1(texture2d<float> t [[texture(0)]], device float4 *out [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {\n"
"  if (at.x < t.get_width() && at.y < t.get_height()) out[at.y * t.get_width() + at.x] = t.read(at); }\n"
"kernel void depths(depth2d<float> t [[texture(0)]], device float *out [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {\n"
"  if (at.x < t.get_width() && at.y < t.get_height()) out[at.y * t.get_width() + at.x] = t.read(at); }\n";

static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLLibrary> gLibrary;
static int gCase, gRun, gWrong, gFrom = 1, gTo = 1 << 30;

typedef uint8_t At[8][2];   // sample positions in 1/16 pixel from the pixel's upper left corner

// Metal's documented default positions
static const At kDefault1 = { { 8, 8 } }, kDefault2 = { { 12, 12 }, { 4, 4 } }, kDefault4 = { { 6, 2 }, { 14, 6 }, { 2, 10 }, { 10, 14 } },
                kDefault8 = { { 9, 5 }, { 7, 11 }, { 13, 9 }, { 5, 3 }, { 3, 13 }, { 1, 7 }, { 11, 15 }, { 15, 1 } };
static const uint8_t (*defaults(int samples))[2] { return samples == 8 ? kDefault8 : samples == 4 ? kDefault4 : samples == 2 ? kDefault2 : kDefault1; }

// ---- the CPU's picture

enum { kAll = -1, kSlope = -2 };   // instead of a triangle: all of the target, at one depth or sloping
enum { kNone, kMark, kInside };    // stencil: none, 1 written where drawn, drawn where it is 1

// One draw: which triangle, its colour (1 red, 2 green, 3 blue, 0: writes no colour), its depth (tested with Less and written; < 0: none)
typedef struct { int pass, tri, colour; float z; int stencil; } Draw;

typedef struct { int64_t x[3], y[3]; } Tri;   // vertices in 1/256 pixel, the rasteriser's own grid

static Tri triangle(int k, int w, int h) {
	static const float kAt[3][3][2] = { { { 0.103f, 0.066f }, { 0.928f, 0.356f }, { 0.278f, 0.894f } },
	                                    { { 0.871f, 0.041f }, { 0.957f, 0.973f }, { 0.069f, 0.612f } },
	                                    { { 0.481f, 0.022f }, { 0.533f, 0.047f }, { 0.507f, 0.981f } } };   // the last a sliver
	Tri t;
	for (int i = 0; i < 3; i++)
		t.x[i] = (int64_t)(kAt[k][i][0] * w * 256) | 1, t.y[i] = (int64_t)(kAt[k][i][1] * h * 256) | 1;
	return t;
}
static int inside(const Tri *t, int64_t x, int64_t y) {   // 1, 0, or -1: on an edge (the top-left rule's, not decided here)
	int plus = 0, minus = 0;
	for (int i = 0; i < 3; i++) {
		const int j = (i + 1) % 3;
		const int64_t e = (t->x[j] - t->x[i]) * (y - t->y[i]) - (t->y[j] - t->y[i]) * (x - t->x[i]);
		plus += e > 0, minus += e < 0;
	}
	return plus == 3 || minus == 3 ? 1 : plus && minus ? 0 : -1;
}
static const float kSlopeZ[3] = { 0.2f, 0.9f, 0.6f };   // the depth at clip space (-1, -1), (3, -1), (-1, 3)

static double slope(double x, double y, int w, int h) {   // the depth of kSlope's plane at a place in pixels
	return kSlopeZ[0] + x / w / 2 * (kSlopeZ[1] - kSlopeZ[0]) + (1 - y / h) / 2 * (kSlopeZ[2] - kSlopeZ[0]);
}

enum { kUnsure = 15 };
// The code of sample s of a pixel after the draws; at[pass]: the positions of each pass
static int expected(const Draw *draws, int n, const uint8_t (*const *at)[2], const Tri tris[3], int w, int h, int x, int y, int s) {
	int colour = 0, stencil = 0, sloped = 0;   // sloped: the depth there is the slope's, exact on neither side
	double depth = 1;
	for (int i = 0; i < n; i++) {
		const Draw *d = &draws[i];
		const uint8_t *p = at[d->pass][s];
		const int in = d->tri < 0 ? 1 : inside(&tris[d->tri], x * 256 + p[0] * 16, y * 256 + p[1] * 16);
		if (in < 0)
			return kUnsure;
		if (!in || (d->stencil == kInside && !stencil))
			continue;
		if (d->z >= 0) {
			const double z = d->tri == kSlope ? slope(x + p[0] / 16.0, y + p[1] / 16.0, w, h) : d->z;
			if (fabs(z - depth) < 2e-5 && (d->tri == kSlope || sloped))
				return kUnsure;
			if (!(z < depth))
				continue;
			depth = z, sloped = d->tri == kSlope;
		}
		if (d->stencil == kMark)
			stencil = 1;
		if (d->colour)
			colour = d->colour;
	}
	return colour;
}

// ---- the card's

static id<MTLTexture> texture(MTLPixelFormat format, int samples, int w, int h) {
	MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:w height:h mipmapped:NO];
	d.textureType = samples > 1 ? MTLTextureType2DMultisample : MTLTextureType2D;
	d.sampleCount = samples;
	d.storageMode = MTLStorageModePrivate;
	d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
	return [gDevice newTextureWithDescriptor:d];
}

static id<MTLRenderPipelineState> pipelineOf(NSString *fragment, MTLPixelFormat colour, MTLPixelFormat depth, MTLPixelFormat stencil, int samples, BOOL writes) {
	static NSMutableDictionary *made;
	made = made ?: [NSMutableDictionary dictionary];
	NSString *key = [NSString stringWithFormat:@"%@ %lu %lu %lu %d %d", fragment, (unsigned long)colour, (unsigned long)depth, (unsigned long)stencil, samples, writes];
	if (made[key])
		return made[key];
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [gLibrary newFunctionWithName:@"vtx"];
	d.fragmentFunction = fragment ? [gLibrary newFunctionWithName:fragment] : nil;
	d.colorAttachments[0].pixelFormat = colour;
	d.colorAttachments[0].writeMask = writes ? MTLColorWriteMaskAll : MTLColorWriteMaskNone;
	d.depthAttachmentPixelFormat = depth;
	d.stencilAttachmentPixelFormat = stencil;
	d.rasterSampleCount = samples;
	NSError *why = nil;
	id<MTLRenderPipelineState> p = [gDevice newRenderPipelineStateWithDescriptor:d error:&why];
	if (!p)
		printf("  no pipeline %s: %s\n", key.UTF8String, why.localizedDescription.UTF8String);
	return p ? made[key] = p : nil;
}

static NSError *finish(id<MTLCommandBuffer> cb) {   // nil: completed
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[cb addCompletedHandler:^(id<MTLCommandBuffer> b) { (void)b; dispatch_semaphore_signal(done); }];
	[cb commit];
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC))) {
		printf("case %d: a command buffer did not finish within 10 s: stopped\n", gCase);
		exit(1);
	}
	return cb.status == MTLCommandBufferStatusCompleted ? nil : cb.error ?: [NSError errorWithDomain:@"probe" code:1 userInfo:nil];
}

typedef struct { float colour[4]; } Params;

// (-1, -1), (3, -1), (-1, 3): a triangle over all of the target
static void vertices(int tri, float z, int w, int h, float v[3][4]) {
	const Tri t = triangle(MAX(tri, 0), w, h);
	for (int i = 0; i < 3; i++) {
		v[i][0] = tri < 0 ? (i == 1 ? 3 : -1) : (float)(t.x[i] / 256.0 / w * 2 - 1);
		v[i][1] = tri < 0 ? (i == 2 ? 3 : -1) : (float)(1 - t.y[i] / 256.0 / h * 2);
		v[i][2] = tri == kSlope ? kSlopeZ[i] : z < 0 ? 0 : z;
		v[i][3] = 1;
	}
}
static void draw(id<MTLRenderCommandEncoder> e, id<MTLRenderPipelineState> p, int tri, float z, int w, int h, Params params) {
	const float size[2] = { w, h };
	float v[3][4];
	vertices(tri, z, w, h, v);
	[e setRenderPipelineState:p];
	[e setVertexBytes:v length:48 atIndex:0];
	[e setVertexBytes:size length:8 atIndex:1];
	[e setFragmentBytes:&params length:sizeof params atIndex:0];
	[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
}

static void place(MTLRenderPassDescriptor *d, const uint8_t (*at)[2], int count) {
	MTLSamplePosition p[8];
	for (int i = 0; i < count; i++)
		p[i] = MTLSamplePositionMake(at[i][0] / 16.f, at[i][1] / 16.f);
	[d setSamplePositions:p count:count];
}

// A texture through a kernel into memory: `bytes` for each pixel
static id<MTLBuffer> fetch(id<MTLTexture> t, NSString *kernel, int bytes) {
	static NSMutableDictionary *kernels;
	kernels = kernels ?: [NSMutableDictionary dictionary];
	NSError *error = nil;
	id<MTLComputePipelineState> p = kernels[kernel] ?: [gDevice newComputePipelineStateWithFunction:[gLibrary newFunctionWithName:kernel] error:&error];
	id<MTLBuffer> b = p ? [gDevice newBufferWithLength:t.width * t.height * bytes options:MTLResourceStorageModeShared] : nil;
	if (!b) {
		printf("  %s: %s\n", kernel.UTF8String, error ? error.localizedDescription.UTF8String : "no buffer");
		return nil;
	}
	kernels[kernel] = p;
	memset(b.contents, 0xff, b.length);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	[e setComputePipelineState:p];
	[e setTexture:t atIndex:0];
	[e setBuffer:b offset:0 atIndex:0];
	[e dispatchThreadgroups:MTLSizeMake((t.width + 7) / 8, (t.height + 7) / 8, 1) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
	[e endEncoding];
	if ((error = finish(cb))) {
		printf("  %s: %s\n", kernel.UTF8String, error.localizedDescription.UTF8String);
		return nil;
	}
	return b;
}

// ---- a scene: passes of draws into the same targets, the last pass resolved

typedef struct {
	int w, h, samples;
	MTLPixelFormat depth;            // Depth32Float, Depth32Float_Stencil8, Stencil8 or Invalid
	const uint8_t (*at[3])[2];       // each pass's programmed positions (NULL: the default ones, none set)
	const Draw *draws;
	int count;
	BOOL depthFirst;                 // pass 0 has no colour attachment
	BOOL edges;                      // pixels must be there whose samples differ
} Scene;

static NSString *encode(id<MTLCommandBuffer> cb, const Scene *s, id<MTLTexture> t, id<MTLTexture> z, id<MTLTexture> flat) {
	const MTLPixelFormat colour = t.pixelFormat, zf = s->depth == MTLPixelFormatStencil8 ? MTLPixelFormatInvalid : s->depth;
	const MTLPixelFormat sf = s->depth == MTLPixelFormatDepth32Float ? MTLPixelFormatInvalid : s->depth;
	int last = 0;
	for (int i = 0; i < s->count; i++)
		last = MAX(last, s->draws[i].pass);
	for (int pass = 0; pass <= last; pass++) {
		const BOOL bare = s->depthFirst && !pass;
		const MTLLoadAction load = pass ? MTLLoadActionLoad : MTLLoadActionClear;
		MTLRenderPassDescriptor *d = [MTLRenderPassDescriptor renderPassDescriptor];
		if (!bare) {
			d.colorAttachments[0].texture = t;
			d.colorAttachments[0].loadAction = pass == (s->depthFirst ? 1 : 0) ? MTLLoadActionClear : MTLLoadActionLoad;
			d.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
			d.colorAttachments[0].storeAction = pass == last && flat ? MTLStoreActionStoreAndMultisampleResolve : MTLStoreActionStore;
			d.colorAttachments[0].resolveTexture = pass == last ? flat : nil;
		}
		if (zf)
			d.depthAttachment.texture = z, d.depthAttachment.loadAction = load, d.depthAttachment.clearDepth = 1, d.depthAttachment.storeAction = MTLStoreActionStore;
		if (sf)
			d.stencilAttachment.texture = z, d.stencilAttachment.loadAction = load, d.stencilAttachment.clearStencil = 0, d.stencilAttachment.storeAction = MTLStoreActionStore;
		if (s->at[pass])
			place(d, s->at[pass], s->samples);
		id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:d];
		for (int i = 0; i < s->count; i++) {
			const Draw *g = &s->draws[i];
			if (g->pass != pass)
				continue;
			MTLDepthStencilDescriptor *ds = [MTLDepthStencilDescriptor new];
			if (g->z >= 0)
				ds.depthCompareFunction = MTLCompareFunctionLess, ds.depthWriteEnabled = YES;
			if (g->stencil) {
				MTLStencilDescriptor *st = [MTLStencilDescriptor new];
				st.stencilCompareFunction = g->stencil == kInside ? MTLCompareFunctionEqual : MTLCompareFunctionAlways;
				st.depthStencilPassOperation = g->stencil == kInside ? MTLStencilOperationKeep : MTLStencilOperationReplace;
				ds.frontFaceStencil = ds.backFaceStencil = st;
			}
			id<MTLRenderPipelineState> p = pipelineOf(@"solid", bare ? MTLPixelFormatInvalid : colour, zf, sf, s->samples, !bare && g->colour);
			if (!p) {
				[e endEncoding];
				return @"no pipeline";
			}
			[e setDepthStencilState:[gDevice newDepthStencilStateWithDescriptor:ds]];
			[e setStencilReferenceValue:1];
			draw(e, p, g->tri, g->z, s->w, s->h, (Params) { { g->colour == 1, g->colour == 2, g->colour == 3, 1 } });
		}
		[e endEncoding];
	}
	return nil;
}

// The samples, then the resolved pixels, against expected()
static NSString *check(const Scene *s, id<MTLTexture> t, id<MTLTexture> flat) {
	const int w = s->w, h = s->h, n = s->samples;
	id<MTLBuffer> codes = fetch(t, n > 1 ? @"codes" : @"codes1", 4), means = flat ? fetch(flat, @"values1", 16) : nil;
	if (!codes || (flat && !means))
		return @"not read";
	const uint8_t(*at[3])[2];
	for (int i = 0; i < 3; i++)
		at[i] = s->at[i] ?: defaults(n);
	Tri tris[3];
	for (int i = 0; i < 3; i++)
		tris[i] = triangle(i, w, h);
	const uint32_t *got = codes.contents;
	const float *mean = means.contents;
	long wrong = 0, unsure = 0, mixed = 0;
	NSString *first = nil;
	for (int y = 0; y < h; y++)
		for (int x = 0; x < w; x++) {
			int each[4] = {}, sure = 1, codeOf0 = -1, differ = 0;
			for (int k = 0; k < n; k++) {
				const int want = expected(s->draws, s->count, at, tris, w, h, x, y, k), is = got[y * w + x] >> 4 * k & 15;
				if (want == kUnsure) {
					unsure++, sure = 0;
					continue;
				}
				each[want]++;
				codeOf0 = codeOf0 < 0 ? want : codeOf0;
				differ |= want != codeOf0;
				if (is != want && !wrong++)
					first = [NSString stringWithFormat:@"(%d, %d) sample %d: %d, not %d", x, y, k, is, want];
			}
			mixed += differ;
			for (int c = 0; mean && sure && c < 4; c++) {
				const float want = (c < 3 ? each[c + 1] : each[1] + each[2] + each[3]) / (float)n, is = mean[(y * w + x) * 4 + c];
				if (!(fabsf(is - want) <= 0.0021f) && !wrong++)
					first = [NSString stringWithFormat:@"(%d, %d) resolved, channel %d: %g, not %g", x, y, c, is, want];
			}
		}
	if (wrong)
		return [NSString stringWithFormat:@"%ld wrong, first %@", wrong, first];
	if (unsure * 50 > (long)w * h * n)
		return [NSString stringWithFormat:@"%ld of %ld samples not decided by the CPU", unsure, (long)w * h * n];
	return s->edges && !mixed ? @"no pixel whose samples differ: nothing shown" : nil;
}

static NSString *scene(Scene s) {
	id<MTLTexture> t = texture(MTLPixelFormatRGBA8Unorm, s.samples, s.w, s.h), z = s.depth ? texture(s.depth, s.samples, s.w, s.h) : nil;
	id<MTLTexture> flat = s.samples > 1 ? texture(t.pixelFormat, 1, s.w, s.h) : nil;
	if (!t || (s.depth && !z) || (s.samples > 1 && !flat))
		return @"no texture";
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	NSString *what = encode(cb, &s, t, z, flat);
	return what ?: finish(cb).localizedDescription ?: check(&s, t, flat);
}

static void run(NSString *name, NSString * (^one)(void)) {
	if (++gCase < gFrom || gCase > gTo)
		return;
	@autoreleasepool {
		NSString *what = one();
		gRun++, gWrong += what != nil;
		printf("%3d %-66s %s%s\n", gCase, name.UTF8String, what ? "FAIL  " : "ok", what ? what.UTF8String : "");
		fflush(stdout);
	}
}
#define NAME(...) [NSString stringWithFormat:__VA_ARGS__]
#define COUNT(a) (int)(sizeof(a) / sizeof *(a))

// ---- the cases' draws

static const Draw kThree[] = { { 0, 0, 1, -1 }, { 0, 1, 2, -1 }, { 0, 2, 3, -1 } };
static const Draw kDepth[] = { { 0, 0, 1, 0.25f }, { 0, kAll, 2, 0.5f }, { 0, 1, 3, 0.75f }, { 0, 2, 3, 0.375f } };
static const Draw kCross[] = { { 0, 0, 1, 0.5f }, { 0, kSlope, 2, 0.5f } };
static const Draw kLoad[] = { { 0, 0, 1, 0.5f }, { 0, kSlope, 2, 0.5f }, { 1, 1, 3, 0.45f } };   // the second pass against the first's depth
static const Draw kPre[] = { { 0, 0, 0, 0.25f }, { 0, kSlope, 0, 0.5f }, { 1, kAll, 3, 0.45f } };   // depth alone, then colour
static const Draw kStencil[] = { { 0, 0, 0, -1, kMark }, { 0, kAll, 2, -1, kInside }, { 0, 1, 1, -1, kInside } };
static const Draw kBoth[] = { { 0, 0, 1, 0.5f, kMark }, { 0, 1, 2, 0.25f, kInside }, { 0, kSlope, 3, 0.5f, kInside } };

// Positions moved: scattered over the grid, its edges (0 and 15/16) too; all in one corner; a column
static const At kMoved[3] = { { { 0, 0 }, { 15, 15 }, { 1, 14 }, { 13, 2 }, { 7, 0 }, { 0, 9 }, { 15, 6 }, { 6, 10 } },
	                          { { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 }, { 2, 0 }, { 0, 2 }, { 2, 1 }, { 1, 2 } },
	                          { { 11, 1 }, { 11, 3 }, { 11, 5 }, { 11, 7 }, { 11, 9 }, { 11, 11 }, { 11, 13 }, { 11, 15 } } };

static NSString *capabilities(void) {
	return gDevice.areProgrammableSamplePositionsSupported ? nil : @"areProgrammableSamplePositionsSupported is NO";
}
static NSString *defaultPositions(void) {
	for (int n = 1; n <= 8; n *= 2) {
		MTLSamplePosition p[8];
		[gDevice getDefaultSamplePositions:p count:n];
		for (int i = 0; i < n; i++)
			if (p[i].x != defaults(n)[i][0] / 16.f || p[i].y != defaults(n)[i][1] / 16.f)
				return NAME(@"of %d, sample %d: %g, %g", n, i, p[i].x, p[i].y);
	}
	return nil;
}
// What a fragment function sees of moved positions: get_sample_position, a value interpolated at the sample, one at the centroid (the
// centre of a pixel covered whole, else a place inside the triangle: a covered sample's, or the centre where that is inside)
enum { kTold, kOwn, kMiddle };
static NSString *seen(int what, int n) {
	enum { W = 130, H = 70 };
	const MTLPixelFormat f = MTLPixelFormatRGBA16Float;
	id<MTLTexture> t = texture(f, n, W, H);
	id<MTLRenderPipelineState> p = pipelineOf(what == kTold ? @"told" : what == kOwn ? @"own" : @"middle", f, MTLPixelFormatInvalid, MTLPixelFormatInvalid, n, YES);
	if (!t || !p)
		return @"no texture or pipeline";
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	MTLRenderPassDescriptor *d = [MTLRenderPassDescriptor renderPassDescriptor];
	d.colorAttachments[0].texture = t, d.colorAttachments[0].loadAction = MTLLoadActionClear, d.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0), d.colorAttachments[0].storeAction = MTLStoreActionStore;
	place(d, kMoved[0], n);
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:d];
	draw(e, p, 0, 0, W, H, (Params) {});
	[e endEncoding];
	NSError *error = finish(cb);
	id<MTLBuffer> b = error ? nil : fetch(t, @"values", 16 * n);
	if (!b)
		return error.localizedDescription ?: @"not read";
	const float(*got)[4] = b.contents;
	const Tri tri = triangle(0, W, H);
	int partly = 0;
	for (int i = 0; i < W * H; i++) {
		int in[8], sure = 1, covered = 0;
		for (int s = 0; s < n; s++) {
			in[s] = inside(&tri, i % W * 256 + kMoved[0][s][0] * 16, i / W * 256 + kMoved[0][s][1] * 16);
			sure &= in[s] >= 0, covered += in[s] > 0;
		}
		for (int s = 0; sure && s < n; s++) {
			const float *c = got[i * n + s];
			BOOL ok = NO;
			if (!in[s])
				ok = c[3] == 0;
			else if (what != kMiddle)
				ok = fabsf(c[0] - kMoved[0][s][0] / 16.f) < 0.005f && fabsf(c[1] - kMoved[0][s][1] / 16.f) < 0.005f && c[2] == (what == kTold ? s : 0) && c[3] == 1;
			else {
				if (covered == n || inside(&tri, i % W * 256 + 128, i / W * 256 + 128))
					ok = fabsf(c[0] - 0.5f) < 0.005f && fabsf(c[1] - 0.5f) < 0.005f;
				for (int k = 0; covered < n && !ok && k < n; k++)
					if (in[k] && fabsf(c[0] - kMoved[0][k][0] / 16.f) < 0.005f && fabsf(c[1] - kMoved[0][k][1] / 16.f) < 0.005f)
						ok = YES, partly++;
				ok &= c[3] == 1;
			}
			if (!ok)
				return NAME(@"(%d, %d) sample %d: %g, %g, %g, %g", i % W, i / W, s, c[0], c[1], c[2], c[3]);
		}
	}
	return what == kMiddle && !partly ? @"no centroid at a sample: nothing shown" : nil;
}

// A draw a kernel encoded into an indirect command buffer, run by a pass with moved positions
static NSString *shaderEncoded(int n) {
	enum { W = 64, H = 64 };
	const MTLPixelFormat f = MTLPixelFormatRGBA8Unorm;
	id<MTLTexture> t = texture(f, n, W, H);
	MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
	pd.vertexFunction = [gLibrary newFunctionWithName:@"vtx"], pd.fragmentFunction = [gLibrary newFunctionWithName:@"solid"];
	pd.colorAttachments[0].pixelFormat = f, pd.rasterSampleCount = n, pd.supportIndirectCommandBuffers = YES;
	id<MTLRenderPipelineState> p = [gDevice newRenderPipelineStateWithDescriptor:pd error:NULL];
	id<MTLFunction> kernel = [gLibrary newFunctionWithName:@"encodes"];
	id<MTLComputePipelineState> q = kernel ? [gDevice newComputePipelineStateWithFunction:kernel error:NULL] : nil;
	MTLIndirectCommandBufferDescriptor *icb = [MTLIndirectCommandBufferDescriptor new];
	icb.commandTypes = MTLIndirectCommandTypeDraw, icb.inheritPipelineState = icb.inheritBuffers = YES;
	id<MTLIndirectCommandBuffer> list = [gDevice newIndirectCommandBufferWithDescriptor:icb maxCommandCount:1 options:MTLResourceStorageModePrivate];
	id<MTLArgumentEncoder> a = [kernel newArgumentEncoderWithBufferIndex:0];
	id<MTLBuffer> arguments = a ? [gDevice newBufferWithLength:a.encodedLength options:MTLResourceStorageModeShared] : nil;
	if (!t || !p || !q || !list || !arguments)
		return @"no texture, pipeline or indirect command buffer";
	[a setArgumentBuffer:arguments offset:0];
	[a setIndirectCommandBuffer:list atIndex:0];
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLComputeCommandEncoder> c = [cb computeCommandEncoder];
	[c setComputePipelineState:q];
	[c setBuffer:arguments offset:0 atIndex:0];
	[c useResource:list usage:MTLResourceUsageWrite];
	[c dispatchThreadgroups:MTLSizeMake(1, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
	[c endEncoding];
	MTLRenderPassDescriptor *d = [MTLRenderPassDescriptor renderPassDescriptor];
	d.colorAttachments[0].texture = t, d.colorAttachments[0].loadAction = MTLLoadActionClear, d.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0), d.colorAttachments[0].storeAction = MTLStoreActionStore;
	place(d, kMoved[0], n);
	const float size[2] = { W, H }, red[4] = { 1, 0, 0, 1 };
	float v[3][4];
	vertices(0, 0, W, H, v);
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:d];
	[e setRenderPipelineState:p];
	[e setVertexBytes:v length:sizeof v atIndex:0];
	[e setVertexBytes:size length:sizeof size atIndex:1];
	[e setFragmentBytes:red length:sizeof red atIndex:0];
	[e executeCommandsInBuffer:list withRange:NSMakeRange(0, 1)];
	[e endEncoding];
	NSError *error = finish(cb);
	const Scene s = { W, H, n, MTLPixelFormatInvalid, { kMoved[0] }, kThree, 1, .edges = YES };
	return error.localizedDescription ?: check(&s, t, nil);
}

// A sloping plane in a pass of depth alone, its depth resolved: the first sample's, the nearest, the farthest
static NSString *resolvedDepth(int n) {
	enum { W = 40, H = 24 };
	const MTLPixelFormat f = MTLPixelFormatDepth32Float;
	static const MTLMultisampleDepthResolveFilter filters[] = { MTLMultisampleDepthResolveFilterSample0, MTLMultisampleDepthResolveFilterMin, MTLMultisampleDepthResolveFilterMax };
	id<MTLRenderPipelineState> p = pipelineOf(@"solid", MTLPixelFormatInvalid, f, MTLPixelFormatInvalid, n, NO);
	MTLDepthStencilDescriptor *ds = [MTLDepthStencilDescriptor new];
	ds.depthCompareFunction = MTLCompareFunctionLess, ds.depthWriteEnabled = YES;
	for (int k = 0; k < 3; k++) {
		id<MTLTexture> z = texture(f, n, W, H), flat = texture(f, 1, W, H);
		if (!p || !z || !flat)
			return @"no texture or pipeline";
		id<MTLCommandBuffer> cb = [gQueue commandBuffer];
		MTLRenderPassDescriptor *d = [MTLRenderPassDescriptor renderPassDescriptor];
		d.depthAttachment.texture = z, d.depthAttachment.loadAction = MTLLoadActionClear, d.depthAttachment.clearDepth = 1;
		d.depthAttachment.storeAction = MTLStoreActionMultisampleResolve, d.depthAttachment.resolveTexture = flat, d.depthAttachment.depthResolveFilter = filters[k];
		place(d, kMoved[2], n);
		id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:d];
		[e setDepthStencilState:[gDevice newDepthStencilStateWithDescriptor:ds]];
		draw(e, p, kSlope, 0.5f, W, H, (Params) {});
		[e endEncoding];
		NSError *error = finish(cb);
		id<MTLBuffer> b = error ? nil : fetch(flat, @"depths", 4);
		if (!b)
			return error.localizedDescription ?: @"not read";
		const float *got = b.contents;
		for (int i = 0; i < W * H; i++) {
			double want = 0;
			for (int s = 0; s < n; s++) {
				const double at = slope(i % W + kMoved[2][s][0] / 16.0, i / W + kMoved[2][s][1] / 16.0, W, H);
				want = !s ? at : k == 1 ? fmin(want, at) : k == 2 ? fmax(want, at) : want;
			}
			if (!(fabs(got[i] - want) < 2e-5))
				return NAME(@"filter %d, (%d, %d): %g, not %g", k, i % W, i / W, got[i], want);
		}
	}
	return nil;
}

// Positions off the 1/16 grid count as the ones below them
static NSString *offGrid(void) {
	enum { W = 64, H = 64 };
	static const MTLSamplePosition off[4] = { { 0.33f, 0.99f }, { 0.06f, 0.5f }, { 0.9999f, 0.0624f }, { 0.7f, 0.26f } };
	static const At on = { { 5, 15 }, { 0, 8 }, { 15, 0 }, { 11, 4 } };
	id<MTLTexture> t = texture(MTLPixelFormatRGBA8Unorm, 4, W, H);
	id<MTLRenderPipelineState> p = pipelineOf(@"solid", MTLPixelFormatRGBA8Unorm, MTLPixelFormatInvalid, MTLPixelFormatInvalid, 4, YES);
	if (!t || !p)
		return @"no texture or pipeline";
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	MTLRenderPassDescriptor *d = [MTLRenderPassDescriptor renderPassDescriptor];
	d.colorAttachments[0].texture = t, d.colorAttachments[0].loadAction = MTLLoadActionClear, d.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0), d.colorAttachments[0].storeAction = MTLStoreActionStore;
	[d setSamplePositions:off count:4];
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:d];
	draw(e, p, 0, 0, W, H, (Params) { { 1, 0, 0, 1 } });
	[e endEncoding];
	NSError *error = finish(cb);
	const Scene s = { W, H, 4, MTLPixelFormatInvalid, { on }, kThree, 1, .edges = YES };
	return error.localizedDescription ?: check(&s, t, nil);
}

// Targets of other counts and positions one after the other in one command buffer: nothing of one pass is left for the next
static NSString *inTurn(void) {
	enum { W = 96, H = 80 };
	static const struct { int samples, moved; } turns[] = { { 8, 0 }, { 8, -1 }, { 4, -1 }, { 1, -1 }, { 4, 0 }, { 2, 0 }, { 2, -1 }, { 8, 2 }, { 1, -1 }, { 8, -1 } };
	id<MTLTexture> t[COUNT(turns)], z[COUNT(turns)];
	Scene s[COUNT(turns)];
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	for (int i = 0; i < COUNT(turns); i++) {
		const int n = turns[i].samples;
		s[i] = (Scene) { W, H, n, MTLPixelFormatDepth32Float, { turns[i].moved < 0 ? NULL : kMoved[turns[i].moved] }, kCross, COUNT(kCross), .edges = n > 1 };
		t[i] = texture(MTLPixelFormatRGBA8Unorm, n, W, H), z[i] = texture(MTLPixelFormatDepth32Float, n, W, H);
		NSString *what = t[i] && z[i] ? encode(cb, &s[i], t[i], z[i], nil) : @"no texture";
		if (what)
			return what;
	}
	NSString *what = finish(cb).localizedDescription;
	for (int i = 0; i < COUNT(turns) && !what; i++)
		if ((what = check(&s[i], t[i], nil)))
			what = NAME(@"pass %d (%d samples): %@", i + 1, turns[i].samples, what);
	return what;
}

// A pass without attachments, its samples and size the descriptor's: which samples a triangle covers, noted in a buffer
static NSString *withoutTargets(int n) {
	enum { W = 130, H = 70 };
	id<MTLRenderPipelineState> p = pipelineOf(@"notes", MTLPixelFormatInvalid, MTLPixelFormatInvalid, MTLPixelFormatInvalid, n, YES);
	id<MTLBuffer> b = [gDevice newBufferWithLength:W * H * n * 16 options:MTLResourceStorageModeShared];
	if (!p || !b)
		return @"no pipeline or buffer";
	MTLRenderPassDescriptor *d = [MTLRenderPassDescriptor renderPassDescriptor];
	d.renderTargetWidth = W, d.renderTargetHeight = H, d.defaultRasterSampleCount = n;
	place(d, kMoved[0], n);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:d];
	const uint32_t size[2] = { W, n };
	[e setFragmentBytes:size length:sizeof size atIndex:1];
	[e setFragmentBuffer:b offset:0 atIndex:2];
	draw(e, p, 0, 0, W, H, (Params) {});
	[e endEncoding];
	NSError *error = finish(cb);
	if (error)
		return error.localizedDescription;
	const float(*got)[4] = b.contents;
	const Tri tri = triangle(0, W, H);
	for (int i = 0; i < W * H * n; i++) {
		const int s = i % n, x = i / n % W, y = i / n / W, in = inside(&tri, x * 256 + kMoved[0][s][0] * 16, y * 256 + kMoved[0][s][1] * 16);
		const float *c = got[i];
		if (in >= 0 && (in ? c[0] != kMoved[0][s][0] / 16.f || c[1] != kMoved[0][s][1] / 16.f || c[2] != s || c[3] != 1 : c[3] != 0))
			return NAME(@"(%d, %d) sample %d, %s: %g, %g, %g, %g", x, y, s, in ? "covered" : "not covered", c[0], c[1], c[2], c[3]);
	}
	return nil;
}

// A pass whose positions are not as many as its samples: an error on its command buffer, and the pass after it right
static NSString *refusedPass(int samples, int positions) {
	enum { W = 64, H = 64 };
	const MTLPixelFormat f = MTLPixelFormatRGBA8Unorm;
	id<MTLTexture> t = texture(f, samples, W, H);
	id<MTLRenderPipelineState> p = pipelineOf(@"solid", f, MTLPixelFormatInvalid, MTLPixelFormatInvalid, samples, YES);
	if (!t || !p)
		return @"no texture or pipeline";
	MTLRenderPassDescriptor *d = [MTLRenderPassDescriptor renderPassDescriptor];
	d.colorAttachments[0].texture = t, d.colorAttachments[0].loadAction = MTLLoadActionClear, d.colorAttachments[0].storeAction = MTLStoreActionStore;
	place(d, kMoved[0], positions);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:d];
	draw(e, p, 0, 0, W, H, (Params) { { 1, 0, 0, 1 } });
	[e endEncoding];
	if (!finish(cb))
		return @"drawn without an error";
	NSString *what = scene((Scene) { W, H, 8, MTLPixelFormatDepth32Float, {}, kDepth, COUNT(kDepth), .edges = YES });
	return what ? [@"the pass after it: " stringByAppendingString:what] : nil;
}

int main(int argc, char **argv) {
	@autoreleasepool {
		if (argc > 1)
			gFrom = atoi(argv[1]), gTo = argc > 2 ? atoi(argv[2]) : gFrom;
		gDevice = MTLCreateSystemDefaultDevice();
		gQueue = [gDevice newCommandQueue];
		NSError *error = nil;
		gLibrary = [gDevice newLibraryWithSource:kSource options:nil error:&error];
		printf("%s\n", gDevice.name.UTF8String);
		if (!gLibrary) {
			printf("no library: %s\n", error.localizedDescription.UTF8String);
			return 1;
		}
		const MTLPixelFormat none = MTLPixelFormatInvalid, z32 = MTLPixelFormatDepth32Float, zs = MTLPixelFormatDepth32Float_Stencil8, s8 = MTLPixelFormatStencil8;
		run(@"programmable positions answered", ^{ return capabilities(); });
		run(@"the default positions", ^{ return defaultPositions(); });
		static const struct { const char *name; MTLPixelFormat depth; const Draw *draws; int count; BOOL first; } depths[] = {
			{ "depth-tested triangles", z32, kDepth, COUNT(kDepth) },      { "a sloping plane through a triangle", z32, kCross, COUNT(kCross) },
			{ "depth kept for a second pass", z32, kLoad, COUNT(kLoad) },  { "a depth-only pass, then colour", z32, kPre, COUNT(kPre), YES },
			{ "Stencil8", s8, kStencil, COUNT(kStencil) },                 { "Depth32Float_Stencil8, stencil", zs, kStencil, COUNT(kStencil) },
			{ "Depth32Float_Stencil8, both", zs, kBoth, COUNT(kBoth) },
		};
		for (int n = 2; n <= 8; n *= 2)
			for (int m = 0; m < 3; m++)
				run(NAME(@"%dx, positions moved (%s)", n, m == 0 ? "scattered" : m == 1 ? "a corner" : "a column"),
				    ^{ return scene((Scene) { 64, 64, n, none, { kMoved[m] }, kThree, 3, .edges = YES }); });
		run(@"4x, positions off the 1/16 grid", ^{ return offGrid(); });
		for (int n = 2; n <= 8; n *= 2)
			for (int i = 0; i < COUNT(depths); i++)
				run(NAME(@"%dx, positions moved, %s", n, depths[i].name), ^{
					return scene((Scene) { 130, 70, n, depths[i].depth, { kMoved[0], kMoved[0] }, depths[i].draws, depths[i].count, .depthFirst = depths[i].first, .edges = YES });
				});
		for (int n = 2; n <= 8; n *= 2)
			for (int back = 0; back < 2; back++)
				run(NAME(@"%dx, a second pass with %s positions on the first's depth", n, back ? "the default" : "other"), ^{
					return scene((Scene) { 130, 70, n, z32, { back ? kMoved[0] : NULL, back ? NULL : kMoved[2] }, kLoad, COUNT(kLoad), .edges = YES });
				});
		run(@"8, 4, 2 and 1 samples, moved and not, in one command buffer", ^{ return inTurn(); });

		for (int n = 2; n <= 8; n *= 2) {
			run(NAME(@"%dx, get_sample_position", n), ^{ return seen(kTold, n); });
			run(NAME(@"%dx, a value at the sample", n), ^{ return seen(kOwn, n); });
			run(NAME(@"%dx, a value at the centroid", n), ^{ return seen(kMiddle, n); });
			run(NAME(@"%dx, a pass without attachments", n), ^{ return withoutTargets(n); });
			run(NAME(@"%dx, a depth-only pass resolved: first, nearest, farthest", n), ^{ return resolvedDepth(n); });
		}
		run(@"4x, a draw encoded by a kernel", ^{ return shaderEncoded(4); });
		run(@"8x 2560x1440, positions moved, depth", ^{ return scene((Scene) { 2560, 1440, 8, z32, { kMoved[0] }, kDepth, COUNT(kDepth), .edges = YES }); });

		// Refused, as an error of the command buffer (with Metal's validation on, the process ends here)
		run(@"4 positions for a pass of 8 samples refused", ^{ return refusedPass(8, 4); });
		run(@"8 positions for a pass of 2 samples refused", ^{ return refusedPass(2, 8); });
		run(@"2 positions for a pass of 1 sample refused", ^{ return refusedPass(1, 2); });
		printf("%d of %d cases wrong\n", gWrong, gRun);
	}
	return gWrong != 0;
}
