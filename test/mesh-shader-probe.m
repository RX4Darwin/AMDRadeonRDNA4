// mesh-shader-probe: mesh pipelines, with and without an object function. A threadgroup draws a square of the target with 1 added to every
// pixel, so a hole or an overlap shows, and its number, the primitive and the place within the square beside it, against what the CPU
// computes: grids in one to three dimensions, meshes that make nothing or less than they may, 256 vertices and 512 primitives, points and
// lines, threadgroup memory, bindings, the order of what overlaps, depth, layers, indirect grids, indirect command buffers, payloads, grids too large for one piece of
// the driver's memory; and what must be refused. Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/mesh-shader-probe.m -o mesh-shader-probe
//
// mesh-shader-probe [first [last]]: only the cases of those numbers (they go from harmless to large); -l lists them; t: how long draws take
// whose mesh threadgroups are known only when they run.
#import <Metal/Metal.h>
#include <dlfcn.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"struct U { uint cell, mode; };\n"
"struct V { float4 position [[position]]; float2 in; float id [[flat]]; };\n"
"struct P { float prim; };\n"
"struct F { V v; P p; };\n"
"template <uint N, uint M> using Mesh = mesh<V, P, N, M, topology::triangle>;\n"
"static float4 at(float2 pixel, float z = 0) { return float4(pixel.x / 64 - 1, 1 - pixel.y / 64, z, 1); }\n"
"static float2 cell(uint n, uint size) { return float2(n % (128 / size), n / (128 / size)) * size; }\n"
"static V corner(uint i, float2 from, float size, float id, float z = 0) {\n"
"  V v; v.in = float2(i & 1, i >> 1); v.position = at(from + v.in * size, z); v.id = id; return v; }\n"
"template <typename T> static void two(T m, uint first = 0) {\n"
"  const uchar q[6] = {0, 1, 2, 2, 1, 3}; for (uint i = 0; i < 6; i++) m.set_index(3 * first + i, q[i]);\n"
"  for (uint p = 0; p < 2; p++) m.set_primitive(first + p, P{float(p)}); }\n"
"template <typename T> static void square(T m, float2 from, float size, float id, float z = 0) {\n"
"  for (uint i = 0; i < 4; i++) m.set_vertex(i, corner(i, from, size, id, z)); two(m); m.set_primitive_count(2); }\n"

"fragment float4 shade(F f [[stage_in]]) { return float4(1, f.v.id, f.p.prim, f.v.in.x + 4 * f.v.in.y); }\n"
"fragment float4 shade_plain(V v [[stage_in]]) { return float4(1, v.id, 0, 0); }\n"
"vertex V plain(uint n [[vertex_id]], constant float4 &value [[buffer(0)]]) {\n"
"  V v; v.position = float4(n == 1 ? 3 : -1, n == 2 ? 3 : -1, 0, 1); v.in = 0; v.id = value.x; return v; }\n"

"[[mesh]] void one(Mesh<3, 1> m) {\n"
"  const float2 c[3] = {float2(-1, -1), float2(3, -1), float2(-1, 3)};\n"
"  for (uint i = 0; i < 3; i++) { V v; v.position = float4(c[i], 0, 1); v.in = 0; v.id = 7; m.set_vertex(i, v); m.set_index(i, i); }\n"
"  m.set_primitive(0, P{0}); m.set_primitive_count(1); }\n"
// four threads, a vertex each
"[[mesh]] void cells(Mesh<4, 2> m, uint3 g [[threadgroup_position_in_grid]], uint3 n [[threadgroups_per_grid]], uint i [[thread_index_in_threadgroup]],\n"
"    uint3 t [[thread_position_in_grid]], uint3 ts [[threads_per_grid]], ushort2 in [[thread_position_in_threadgroup]], uint2 size [[threads_per_threadgroup]],\n"
"    constant U &u [[buffer(0)]]) {\n"
"  uint id = g.x + n.x * (g.y + n.y * g.z);\n"
"  bool sane = all(t.xy == g.xy * size + uint2(in)) && all(ts.xy == n.xy * size);\n"
"  m.set_vertex(i, corner(i, cell(id, u.cell), u.cell, sane ? id : 999)); if (i == 0) { two(m); m.set_primitive_count(2); } }\n"
// mode 0: every other threadgroup makes nothing, half of them without a word; 1: one or two of the primitives it may
"[[mesh]] void some(Mesh<64, 126> m, uint g [[threadgroup_position_in_grid]], constant U &u [[buffer(0)]]) {\n"
"  if (u.mode == 0 && g % 4 == 1) return;\n"
"  square(m, cell(g, u.cell), u.cell, g); if (u.mode == 0 ? g % 4 == 3 : g % 2 == 1) m.set_primitive_count(u.mode); }\n"
// 16 x 16 vertices eight pixels apart, their 450 triangles, then the first 62 again
"[[mesh]] void most(Mesh<256, 512> m, uint i [[thread_index_in_threadgroup]]) {\n"
"  V v; v.position = at(float2(i % 16, i / 16) * 8); v.in = 0; v.id = 3; m.set_vertex(i, v);\n"
"  for (uint k = i; k < 512; k += 256) { uint t = k % 450, q = t / 2, a = q % 15 + 16 * (q / 15);\n"
"    uchar3 c = t & 1 ? uchar3(a + 16, a + 1, a + 17) : uchar3(a, a + 1, a + 16);\n"
"    for (uint j = 0; j < 3; j++) m.set_index(3 * k + j, c[j]); m.set_primitive(k, P{1}); }\n"
"  if (i == 255) m.set_primitive_count(512); }\n"
"[[mesh]] void points(mesh<V, P, 64, 64, topology::point> m, uint g [[threadgroup_position_in_grid]]) {\n"
"  for (uint i = 0; i < 64; i++) { V v; v.position = at(cell(g, 16) + float2(i % 8, i / 8) * 2 + 0.5); v.in = 0; v.id = g; m.set_vertex(i, v);\n"
"    m.set_index(i, i); m.set_primitive(i, P{float(i)}); } m.set_primitive_count(64); }\n"
"[[mesh]] void lines(mesh<V, P, 16, 8, topology::line> m, uint g [[threadgroup_position_in_grid]]) {\n"
"  for (uint i = 0; i < 16; i++) { V v; v.position = at(cell(g, 16) + float2(i % 2 * 12, i / 2 * 2) + 0.5); v.in = 0; v.id = g; m.set_vertex(i, v); }\n"
"  for (uint i = 0; i < 8; i++) { m.set_indices(2 * i, uchar2(2 * i, 2 * i + 1)); m.set_primitive(i, P{float(i)}); } m.set_primitive_count(8); }\n"
"[[mesh]] void shared(Mesh<4, 2> m, uint g [[threadgroup_position_in_grid]], uint i [[thread_index_in_threadgroup]], uint n [[threads_per_threadgroup]],\n"
"    constant U &u [[buffer(0)]]) {\n"
"  threadgroup uint pass[64]; threadgroup atomic_uint sum;\n"
"  pass[i] = i + g; if (i == 0) atomic_store_explicit(&sum, 0, memory_order_relaxed);\n"
"  threadgroup_barrier(mem_flags::mem_threadgroup);\n"
"  atomic_fetch_add_explicit(&sum, pass[(i + 1) % n], memory_order_relaxed);\n"
"  threadgroup_barrier(mem_flags::mem_threadgroup);\n"
"  if (i == 0) square(m, cell(g, u.cell), u.cell, atomic_load_explicit(&sum, memory_order_relaxed)); }\n"
"[[mesh]] void bound(Mesh<4, 2> m, uint g [[threadgroup_position_in_grid]], constant U &u [[buffer(0)]], const device uint *b [[buffer(5)]],\n"
"    device atomic_uint *ran [[buffer(7)]], texture2d<float> t [[texture(3)]], texture2d<float> t2 [[texture(0)]], sampler s [[sampler(2)]]) {\n"
"  atomic_fetch_add_explicit(ran, g, memory_order_relaxed);\n"
"  float v = b[g] + t.read(uint2(g % 16, g / 16)).x * 255 + t2.sample(s, (float2(g % 16, g / 16) + 0.5) / 16, level(0)).y * 255;\n"
"  square(m, cell(g, u.cell), u.cell, v); }\n"
// each over the whole target. mode 0: as they come; 1: at depths of their own
"[[mesh]] void over(Mesh<16, 8> m, uint g [[threadgroup_position_in_grid]], constant U &u [[buffer(0)]]) {\n"
"  for (uint k = 0; k < 4; k++) { float z = u.mode ? float((g * 37 + 5) % 64 * 4 + k) / 256 : 0;\n"
"    for (uint i = 0; i < 4; i++) m.set_vertex(4 * k + i, corner(i, 0, 128, 4 * g + k, z));\n"
"    const uchar q[6] = {0, 1, 2, 2, 1, 3}; for (uint i = 0; i < 6; i++) m.set_index(6 * k + i, 4 * k + q[i]);\n"
"    m.set_primitive(2 * k, P{0}); m.set_primitive(2 * k + 1, P{0}); } m.set_primitive_count(8); }\n"
"struct V2 { float4 position [[position]]; half2 a; ushort b [[flat]]; int3 c [[flat]]; uchar d [[flat]]; };\n"
"struct P2 { uint e; short2 f; bool culled [[primitive_culled]]; };\n"
"struct P2F { uint e [[flat]]; short2 f [[flat]]; };\n"
"struct F2 { V2 v; P2F p; };\n"
"[[mesh]] void kinds(mesh<V2, P2, 4, 2, topology::triangle> m, uint g [[threadgroup_position_in_grid]], constant U &u [[buffer(0)]]) {\n"
"  for (uint i = 0; i < 4; i++) { V w = corner(i, cell(g, u.cell), u.cell, 0); V2 v; v.position = w.position; v.a = half2(g, 2); v.b = 60000 + g;\n"
"    v.c = int3(-int(g), 100000, -7); v.d = g & 1; m.set_vertex(i, v); }\n"
"  const uchar q[6] = {0, 1, 2, 2, 1, 3}; m.set_indices(0, uchar4(q[0], q[1], q[2], q[3])); m.set_index(4, q[4]); m.set_index(5, q[5]);\n"
"  for (uint k = 0; k < 2; k++) { P2 p; p.e = 4000000000u + g; p.f = short2(-g, 9); p.culled = g % 3 == 2 || (g % 3 == 1 && k == 0); m.set_primitive(k, p); }\n"
"  m.set_primitive_count(2); }\n"
"fragment float4 shade_kinds(F2 f [[stage_in]]) { int g = f.v.b - 60000;\n"
"  bool right = all(f.v.c == int3(-g, 100000, -7)) && f.v.d == (g & 1) && f.p.e == 4000000000u + uint(g) && all(f.p.f == short2(-g, 9)) && f.v.a.y == 2;\n"
"  return float4(1, f.v.a.x, right ? 5 : 6, 0); }\n"
"struct PL { float prim; uint layer [[render_target_array_index]]; };\n"
"[[mesh]] void layers(mesh<V, PL, 4, 2, topology::triangle> m, uint g [[threadgroup_position_in_grid]], constant U &u [[buffer(0)]]) {\n"
"  const uchar q[6] = {0, 1, 2, 2, 1, 3}; for (uint i = 0; i < 4; i++) m.set_vertex(i, corner(i, cell(g, u.cell), u.cell, g));\n"
"  for (uint i = 0; i < 6; i++) m.set_index(i, q[i]); for (uint k = 0; k < 2; k++) m.set_primitive(k, PL{float(k), g & 1}); m.set_primitive_count(2); }\n"
// of the greatest size, a pixel or two of it used
"[[mesh]] void large(Mesh<256, 512> m, uint g [[threadgroup_position_in_grid]], constant U &u [[buffer(0)]]) { square(m, cell(g, u.cell), u.cell, g % 1021); }\n"

"struct Pay { uint id, first, n, threads; uint more[8]; };\n"
"[[mesh]] void of_payload(Mesh<4, 2> m, const object_data Pay &p [[payload]], uint3 g [[threadgroup_position_in_grid]], uint3 n [[threadgroups_per_grid]],\n"
"    constant U &u [[buffer(0)]]) {\n"
"  uint at = p.first + g.x + n.x * (g.y + n.y * g.z); bool right = n.x * n.y * n.z == p.n; for (uint i = 0; i < 8; i++) right &= p.more[i] == p.id * i;\n"
"  square(m, cell(at, u.cell), u.cell, right ? p.id + p.threads : 999); }\n"
// modes: 0 four threadgroups each; 1 as many as its number, 0 of them for some, and nothing said for some; 2 one, with how many threads it has;
// 3 through threadgroup memory and all its threads; 4 five, which is more than the pipeline of that case has
"[[object]] void asks(object_data Pay &p [[payload]], mesh_grid_properties m, uint3 g [[threadgroup_position_in_grid]], uint3 gs [[threadgroups_per_grid]],\n"
"    uint i [[thread_index_in_threadgroup]], uint3 t [[thread_position_in_grid]], uint3 ts [[threads_per_grid]], uint n [[simdgroups_per_threadgroup]],\n"
"    constant U &u [[buffer(0)]], threadgroup uint *shared [[threadgroup(1)]]) {\n"
"  uint id = g.x + gs.x * (g.y + gs.y * g.z);\n"
"  threadgroup atomic_uint threads; if (i == 0) atomic_store_explicit(&threads, 0, memory_order_relaxed);\n"
"  threadgroup_barrier(mem_flags::mem_threadgroup);\n"
"  atomic_fetch_add_explicit(&threads, t.x < ts.x && t.y < ts.y && t.z < ts.z && n == 1, memory_order_relaxed);\n"
"  if (u.mode == 3) shared[i % 8] = id * (i % 8);\n"
"  threadgroup_barrier(mem_flags::mem_threadgroup);\n"
"  p.more[i % 8] = u.mode == 3 ? shared[i % 8] : id * (i % 8);\n"
"  threadgroup_barrier(mem_flags::mem_object_data);\n"
"  if (i) return;\n"
"  if (u.mode == 2) for (uint j = 0; j < 8; j++) p.more[j] = id * j;\n"   // (a partial threadgroup's threads do not get to all of them)
"  uint k = id % 8; p.id = id; p.first = u.mode == 1 ? id / 8 * 28 + k * (k - 1) / 2 : u.mode == 2 ? id : 4 * id; p.n = u.mode == 1 ? k : u.mode == 2 ? 1 : 4;\n"
"  p.threads = u.mode == 2 ? 100 * atomic_load_explicit(&threads, memory_order_relaxed) : 0;\n"
"  if (u.mode == 1 && id == 8) return;\n"
"  m.set_threadgroups_per_grid(u.mode == 1 ? uint3(1, k, 1) : u.mode == 2 ? uint3(1) : u.mode == 4 ? uint3(5, 1, 1) : uint3(2, 1, 2)); }\n"
"struct Id { uint id; };\n"
"[[object]] void many(object_data Id &p [[payload]], mesh_grid_properties m, uint g [[threadgroup_position_in_grid]]) { p.id = g; m.set_threadgroups_per_grid(uint3(16, 8, 8)); }\n"
"[[mesh]] void large_of_many(Mesh<256, 512> m, const object_data Id &p [[payload]], uint3 g [[threadgroup_position_in_grid]]) {\n"
"  uint at = 1024 * p.id + g.x + 16 * (g.y + 8 * g.z); square(m, cell(at, 1), 1, at % 1021); }\n"
"[[object]] void quick(object_data Id &p [[payload]], mesh_grid_properties m, uint g [[threadgroup_position_in_grid]]) { p.id = g; m.set_threadgroups_per_grid(uint3(4, 1, 1)); }\n"
"[[mesh]] void of_quick(Mesh<4, 2> m, const object_data Id &p [[payload]], uint g [[threadgroup_position_in_grid]]) {\n"
"  square(m, cell((4 * p.id + g) % 16384, 1), 1, 1); }\n"
"kernel void grid(device uint *b [[buffer(0)]], constant uint4 &value [[buffer(1)]], uint i [[thread_position_in_grid]]) { b[i] = value[i]; }\n"

"struct VC { float4 position [[position]]; float clip [[clip_distance]] [1]; };\n"
"[[mesh]] void clips(mesh<VC, void, 3, 1, topology::triangle> m) { VC v; v.position = 0; v.clip[0] = 1; m.set_vertex(0, v); m.set_primitive_count(0); }\n"
"struct PV { uint viewport [[viewport_array_index]]; };\n"
"[[mesh]] void viewports(mesh<V, PV, 3, 1, topology::triangle> m) { m.set_primitive(0, PV{1}); m.set_primitive_count(0); }\n";

// (Metal 3.1's: commands 0 and 2 of an indirect command buffer)
static NSString *const kCommands = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"struct U { uint cell, mode; };\n"
"struct A { command_buffer c [[id(0)]]; render_pipeline_state p [[id(1)]]; };\n"
"struct G { packed_uint3 grid, object, mesh; uint threads, inherits, objects; };\n"
"kernel void encode(constant A &a [[buffer(0)]], const device U *u [[buffer(1)]], constant G &g [[buffer(2)]], uint i [[thread_position_in_grid]]) {\n"
"  render_command r(a.c, 2 * i);\n"
"  if (!g.inherits) { r.set_render_pipeline_state(a.p); r.set_mesh_buffer(u + i, 0);\n"
"    if (g.objects) { r.set_object_buffer(u + i, 0); r.set_object_threadgroup_memory_length(32, 1); } }\n"
"  if (g.threads) r.draw_mesh_threads(uint3(g.grid), uint3(g.object), uint3(g.mesh));\n"
"  else r.draw_mesh_threadgroups(uint3(g.grid), uint3(g.object), uint3(g.mesh)); }\n";

typedef struct { uint32_t cell, mode; } U;
typedef struct { uint32_t grid[3], object[3], mesh[3], threads, inherits, objects; } G;
typedef struct { float count, id, prim, in; } Pixel;   // (NaN: not compared)
typedef void (^Configure)(MTLMeshRenderPipelineDescriptor *d);
typedef void (^Before)(id<MTLCommandBuffer> cb);
typedef void (^Draws)(id<MTLRenderCommandEncoder> e);
typedef Pixel (^Want)(int x, int y);
enum { kSize = 128 };
#define SIZE(x, y, z) MTLSizeMake(x, y, z)
#define ONE MTLSizeMake(1, 1, 1)

static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLLibrary> gLibrary;
static double gEncoded, gCard;   // (pass) seconds: encoding, from the card's start to its end
static int gNumber, gFirst = 1, gLast = 1 << 30, gCases, gWrong;
static bool gList;

static bool wanted(NSString *name)
{
	gNumber++;
	if (gList)
		printf("%2d %s\n", gNumber, name.UTF8String);
	return !gList && gNumber >= gFirst && gNumber <= gLast;
}
static void result(NSString *name, NSString *wrong)
{
	gCases++, gWrong += wrong != nil;
	printf("%s %2d %s%s%s\n", wrong ? "WRONG" : "ok   ", gNumber, name.UTF8String, wrong ? ": " : "", wrong ? wrong.UTF8String : "");
	fflush(stdout);
}

static id<MTLBuffer> bytes(const void *p, size_t n) { return [gDevice newBufferWithBytes:p length:n options:MTLResourceStorageModeShared]; }

static id<MTLRenderPipelineState> pipeline(NSString *object, NSString *mesh, NSString *fragment, Configure configure, NSError **error)
{
	MTLMeshRenderPipelineDescriptor *d = [MTLMeshRenderPipelineDescriptor new];
	d.objectFunction = object ? [gLibrary newFunctionWithName:object] : nil;
	d.meshFunction = [gLibrary newFunctionWithName:mesh];
	d.fragmentFunction = [gLibrary newFunctionWithName:fragment ?: @"shade"];
	MTLRenderPipelineColorAttachmentDescriptor *c = d.colorAttachments[0];
	c.pixelFormat = MTLPixelFormatRGBA32Float, c.blendingEnabled = YES;
	c.sourceRGBBlendFactor = c.destinationRGBBlendFactor = c.sourceAlphaBlendFactor = c.destinationAlphaBlendFactor = MTLBlendFactorOne;
	if (configure)
		configure(d);
	if (![gDevice respondsToSelector:@selector(newRenderPipelineStateWithMeshDescriptor:options:reflection:error:)])
		return nil;
	return [gDevice newRenderPipelineStateWithMeshDescriptor:d options:MTLPipelineOptionNone reflection:nil error:error];
}

// A pass of the draws over `layers` layers, waited for; nil or what went wrong. `out`: the target's texels, layer after layer
static NSString *pass(int layers, id<MTLTexture> depth, Before before, Draws draws, float (*out)[4])
{
	MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA32Float width:kSize height:kSize mipmapped:NO];
	td.storageMode = MTLStorageModePrivate, td.usage = MTLTextureUsageRenderTarget;
	if (layers > 1)
		td.textureType = MTLTextureType2DArray, td.arrayLength = layers;
	id<MTLTexture> t = [gDevice newTextureWithDescriptor:td];
	id<MTLBuffer> back = [gDevice newBufferWithLength:layers * kSize * kSize * 16 options:MTLResourceStorageModeShared];
	MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor new];
	p.colorAttachments[0].texture = t, p.colorAttachments[0].loadAction = MTLLoadActionClear, p.colorAttachments[0].storeAction = MTLStoreActionStore;
	p.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
	p.renderTargetArrayLength = layers > 1 ? layers : 0;
	if (depth)
		p.depthAttachment.texture = depth, p.depthAttachment.loadAction = MTLLoadActionClear, p.depthAttachment.clearDepth = 1;
	const CFAbsoluteTime start = CFAbsoluteTimeGetCurrent();
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	if (before)
		before(cb);
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:p];
	if (!t || !back || !e)
		return @"no target";
	draws(e);
	[e endEncoding];
	id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
	for (int l = 0; l < layers; l++)
		[b copyFromTexture:t sourceSlice:l sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:SIZE(kSize, kSize, 1) toBuffer:back
		     destinationOffset:l * kSize * kSize * 16 destinationBytesPerRow:kSize * 16 destinationBytesPerImage:kSize * kSize * 16];
	[b endEncoding];
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[cb addCompletedHandler:^(id<MTLCommandBuffer> c) { dispatch_semaphore_signal(done); }];
	gEncoded = CFAbsoluteTimeGetCurrent() - start;
	[cb commit];
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC))) {
		printf("WRONG %2d not done after 10 s: the rest is not run\n", gNumber);
		exit(1);
	}
	gCard = cb.GPUEndTime - cb.GPUStartTime;
	memcpy(out, back.contents, layers * kSize * kSize * 16);
	return cb.error ? [NSString stringWithFormat:@"the command buffer failed: %@", cb.error.localizedDescription] : nil;
}

static NSString *compare(float (*out)[4], Want want)
{
	int n = 0;
	NSString *first = nil;
	for (int y = 0; y < kSize; y++)
		for (int x = 0; x < kSize; x++) {
			const float *got = out[y * kSize + x];
			const Pixel w = want(x, y);
			const float *v = &w.count;
			bool same = true;
			for (int k = 0; k < 4; k++)
				same = same && (isnan(v[k]) || fabsf(got[k] - v[k]) < 0.01f);
			if (!same && !n++)
				first = [NSString stringWithFormat:@"pixel %d, %d is %g %g %g %g, not %g %g %g %g", x, y, got[0], got[1], got[2], got[3], v[0], v[1], v[2], v[3]];
		}
	return n ? [NSString stringWithFormat:@"%d pixels wrong, the first: %@", n, first] : nil;
}

static const Pixel kNone = { 0, 0, 0, 0 };
// the pixel of a square of `size`: its two triangles are 0 (upper left) and 1; on the diagonal either
static Pixel in(int x, int y, int size, float id)
{
	const float u = (x % size + 0.5f) / size, v = (y % size + 0.5f) / size;
	return (Pixel){ 1, id, fabsf(u + v - 1) < 0.001f ? NAN : u + v > 1, u + 4 * v };
}
static int cellOf(int x, int y, int size) { return x / size + y / size * (kSize / size); }

// One case: a pipeline, a pass of one draw, the pixels.
static void drawn(NSString *name, NSString *object, NSString *mesh, NSString *fragment, Configure configure, U u, Draws draw, Want want)
{
	if (!wanted(name))
		return;
	@autoreleasepool {
		static float out[kSize * kSize][4];
		NSError *error = nil;
		id<MTLRenderPipelineState> state = pipeline(object, mesh, fragment, configure, &error);
		if (!state)
			return result(name, [NSString stringWithFormat:@"no pipeline: %@", error.localizedDescription ?: @"no reason given"]);
		NSString *why = pass(1, nil, nil, ^(id<MTLRenderCommandEncoder> e) {
			[e setRenderPipelineState:state];
			[e setMeshBytes:&u length:sizeof u atIndex:0];
			if (object)
				[e setObjectBytes:&u length:sizeof u atIndex:0];
			draw(e);
		}, out);
		result(name, why ?: compare(out, want));
	}
}

// Two commands of an indirect command buffer, one never encoded between them, then a draw of the encoder's: with cells of 8 and 16 pixels, or
// all of them the encoder's 8 (g.inherits). `shader`: encoded by a kernel. `id`: what a pixel's threadgroup is told to write
static void commanded(NSString *name, NSString *object, NSString *mesh, uint32_t mode, bool shader, G g, float (^id_)(int cell))
{
	name = [NSString stringWithFormat:@"%@, %@%@", name, shader ? @"a shader's commands" : @"commands", g.inherits ? @", the encoder's buffers" : @""];
	if (!wanted(name))
		return;
	if (@available(macOS 14.0, *)) @autoreleasepool {
		static float out[kSize * kSize][4];
		NSError *error = nil;
		g.objects = object != nil;
		id<MTLRenderPipelineState> state = pipeline(object, mesh, nil, ^(MTLMeshRenderPipelineDescriptor *d) { d.supportIndirectCommandBuffers = YES; }, &error);
		if (!state)
			return result(name, [NSString stringWithFormat:@"no pipeline: %@", error.localizedDescription ?: @"no reason given"]);
		MTLIndirectCommandBufferDescriptor *d = [MTLIndirectCommandBufferDescriptor new];
		d.commandTypes = g.threads ? MTLIndirectCommandTypeDrawMeshThreads : MTLIndirectCommandTypeDrawMeshThreadgroups;
		d.inheritBuffers = d.inheritPipelineState = g.inherits;
		if (!g.inherits)
			d.maxMeshBufferBindCount = 1, d.maxObjectBufferBindCount = object ? 1 : 0, d.maxObjectThreadgroupMemoryBindCount = object ? 2 : 0;
		id<MTLIndirectCommandBuffer> icb = [gDevice newIndirectCommandBufferWithDescriptor:d maxCommandCount:3 options:shader ? MTLResourceStorageModePrivate : 0];
		if (!icb)
			return result(name, @"no indirect command buffer");
		const U own[2] = { { 8, mode }, { 16, mode } };
		id<MTLBuffer> u = bytes(own, sizeof own);
		id<MTLComputePipelineState> encode = nil;
		id<MTLBuffer> args = nil;
		if (shader) {
			MTLCompileOptions *o = [MTLCompileOptions new];
			o.languageVersion = MTLLanguageVersion3_1;
			id<MTLFunction> f = [[gDevice newLibraryWithSource:kCommands options:o error:&error] newFunctionWithName:@"encode"];
			encode = f ? [gDevice newComputePipelineStateWithFunction:f error:&error] : nil;
			if (!encode)
				return result(name, [NSString stringWithFormat:@"no kernel: %@", error.localizedDescription]);
			id<MTLArgumentEncoder> a = [f newArgumentEncoderWithBufferIndex:0];
			args = [gDevice newBufferWithLength:a.encodedLength options:MTLResourceStorageModeShared];
			[a setArgumentBuffer:args offset:0];
			[a setIndirectCommandBuffer:icb atIndex:0];
			[a setRenderPipelineState:state atIndex:1];
		} else
			for (int i = 0; i < 2; i++) {
				id<MTLIndirectRenderCommand> c = [icb indirectRenderCommandAtIndex:2 * i];
				if (!g.inherits) {
					[c setRenderPipelineState:state];
					[c setMeshBuffer:u offset:i * sizeof(U) atIndex:0];
					if (object) {
						[c setObjectBuffer:u offset:i * sizeof(U) atIndex:0];
						[c setObjectThreadgroupMemoryLength:32 atIndex:1];
					}
				}
				const MTLSize grid = SIZE(g.grid[0], g.grid[1], g.grid[2]), os = SIZE(g.object[0], g.object[1], g.object[2]), ms = SIZE(g.mesh[0], g.mesh[1], g.mesh[2]);
				if (g.threads)
					[c drawMeshThreads:grid threadsPerObjectThreadgroup:os threadsPerMeshThreadgroup:ms];
				else
					[c drawMeshThreadgroups:grid threadsPerObjectThreadgroup:os threadsPerMeshThreadgroup:ms];
			}
		NSString *why = pass(1, nil, ^(id<MTLCommandBuffer> cb) {
			if (!shader)
				return;
			id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
			[b resetCommandsInBuffer:icb withRange:NSMakeRange(0, 3)];
			[b endEncoding];
			id<MTLComputeCommandEncoder> c = [cb computeCommandEncoder];
			[c setComputePipelineState:encode];
			[c setBuffer:args offset:0 atIndex:0];
			[c setBuffer:u offset:0 atIndex:1];
			[c setBytes:&g length:sizeof g atIndex:2];
			[c useResource:icb usage:MTLResourceUsageWrite];
			[c dispatchThreads:SIZE(2, 1, 1) threadsPerThreadgroup:ONE];
			[c endEncoding];
		}, ^(id<MTLRenderCommandEncoder> e) {
			[e setRenderPipelineState:state];
			[e setMeshBuffer:u offset:0 atIndex:0];
			if (object) {
				[e setObjectBuffer:u offset:0 atIndex:0];
				[e setObjectThreadgroupMemoryLength:32 atIndex:1];
			}
			[e useResource:u usage:MTLResourceUsageRead stages:MTLRenderStageMesh | MTLRenderStageObject];
			[e executeCommandsInBuffer:icb withRange:NSMakeRange(0, 3)];
			[e setRenderPipelineState:state];
			[e drawMeshThreadgroups:ONE threadsPerObjectThreadgroup:SIZE(g.object[0], g.object[1], g.object[2])
			    threadsPerMeshThreadgroup:SIZE(g.mesh[0], g.mesh[1], g.mesh[2])];
		}, out);
		result(name, why ?: compare(out, ^(int x, int y) {
			Pixel sum = kNone;
			for (int k = 0; k < 3; k++) {
				const int size = k == 1 && !g.inherits ? 16 : 8, n = cellOf(x, y, size);
				if (k == 2 && n >= (object ? 4 : 1))   // (the encoder's: one threadgroup)
					continue;
				const Pixel p = in(x, y, size, id_(n));
				if (isnan(p.id))
					continue;
				sum.count += p.count, sum.id += p.id, sum.prim += p.prim, sum.in += p.in;
			}
			return sum;
		}));
	} else
		result(name, nil);
}

static void refused(NSString *name, NSString *mesh, Configure configure)
{
	if (!wanted(name))
		return;
	NSError *error = nil;
	id<MTLRenderPipelineState> state = pipeline(nil, mesh, nil, configure, &error);
	result(name, state ? @"a pipeline was made" : error.localizedDescription.length ? nil : @"refused without a reason");
}

// `draws` draws a pass of `grid` object threadgroups (of 1 thread, four mesh threadgroups each; objects NO: `grid` from a buffer), the best of ten
static void timed(const char *name, int draws, uint32_t grid, bool objects)
{
	static float out[kSize * kSize][4];
	NSError *error = nil;
	id<MTLRenderPipelineState> state = objects ? pipeline(@"quick", @"of_quick", nil, nil, &error) : pipeline(nil, @"cells", nil, nil, &error);
	const uint32_t g[3] = { grid, 1, 1 };
	id<MTLBuffer> args = bytes(g, sizeof g);
	const U u = { 1, 0 };
	double best = 1e9, encoded = 0, card = 0;
	NSString *why = state ? nil : error.localizedDescription;
	for (int k = 0; k < 10 && !why; k++) {
		const CFAbsoluteTime t = CFAbsoluteTimeGetCurrent();
		why = pass(1, nil, nil, ^(id<MTLRenderCommandEncoder> e) {
			[e setRenderPipelineState:state];
			[e setMeshBytes:&u length:sizeof u atIndex:0];
			for (int i = 0; i < draws; i++)
				if (objects)
					[e drawMeshThreadgroups:SIZE(grid, 1, 1) threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:ONE];
				else
					[e drawMeshThreadgroupsWithIndirectBuffer:args indirectBufferOffset:0 threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:SIZE(2, 2, 1)];
		}, out);
		const double took = CFAbsoluteTimeGetCurrent() - t;
		if (took < best)
			best = took, encoded = gEncoded, card = gCard;
	}
	printf("%-44s %4d draws: %8.2f ms, %7.1f us a draw (encoding %.1f, the card %.1f)%s%s\n", name, draws, best * 1e3, best * 1e6 / draws, encoded * 1e6 / draws, card * 1e6 / draws, why ? ": " : "", why.UTF8String ?: "");
}

int main(int argc, char **argv)
{
	const char *driver = getenv("RDNA4_TEST_DRIVER");   // the driver executable, instead of the installed one
	if (driver && !dlopen(driver, RTLD_NOW | RTLD_GLOBAL)) {
		printf("load: %s\n", dlerror());
		return 2;
	}
	@autoreleasepool {
		setvbuf(stdout, NULL, _IOLBF, 0);
		gList = argc > 1 && !strcmp(argv[1], "-l");
		const bool time = argc > 1 && !strcmp(argv[1], "t");
		if (argc > 1 && !gList && !time)
			gFirst = atoi(argv[1]), gLast = argc > 2 ? atoi(argv[2]) : gFirst;
		if (!gList) {
			gDevice = MTLCreateSystemDefaultDevice();
			gQueue = [gDevice newCommandQueue];
			NSError *error = nil;
			MTLCompileOptions *o = [MTLCompileOptions new];
			o.languageVersion = MTLLanguageVersion3_0;
			gLibrary = [gDevice newLibraryWithSource:kSource options:o error:&error];
			if (!gQueue || !gLibrary) {
				printf("no device, queue or library: %s\n", error.localizedDescription.UTF8String ?: "");
				return 1;
			}
			printf("%s\n", gDevice.name.UTF8String);
		}

		if (time) {
			timed("a grid from a buffer, 16 mesh threadgroups", 100, 16, false);
			timed("16 objects of 4 mesh threadgroups", 100, 16, true);
			timed("1024 objects of 4", 100, 1024, true);
			timed("16384 objects of 4", 10, 16384, true);
			return 0;
		}

		// what makes no pipeline
		refused(@"clip distances refused", @"clips", nil);
		refused(@"viewport indices refused", @"viewports", nil);
		refused(@"an amplification of nine views refused", @"one", ^(MTLMeshRenderPipelineDescriptor *d) { d.maxVertexAmplificationCount = 9; });
		refused(@"a payload without an object function refused", @"of_payload", nil);

		// a mesh function alone
		drawn(@"one triangle", nil, @"one", nil, nil, (U){ 0 }, ^(id<MTLRenderCommandEncoder> e) {
			[e drawMeshThreadgroups:ONE threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:ONE];
		}, ^(int x, int y) { return (Pixel){ 1, 7, 0, 0 }; });
		drawn(@"16 x 16 threadgroups of four threads", nil, @"cells", nil, nil, (U){ 8 }, ^(id<MTLRenderCommandEncoder> e) {
			[e drawMeshThreadgroups:SIZE(16, 16, 1) threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:SIZE(2, 2, 1)];
		}, ^(int x, int y) { return in(x, y, 8, cellOf(x, y, 8)); });
		drawn(@"8 x 4 x 32 threadgroups", nil, @"cells", nil, nil, (U){ 4 }, ^(id<MTLRenderCommandEncoder> e) {
			[e drawMeshThreadgroups:SIZE(8, 4, 32) threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:SIZE(2, 2, 1)];
		}, ^(int x, int y) { return in(x, y, 4, cellOf(x, y, 4)); });
		drawn(@"33 x 17 threads: 16 x 8 threadgroups", nil, @"cells", nil, nil, (U){ 8 }, ^(id<MTLRenderCommandEncoder> e) {
			[e drawMeshThreads:SIZE(33, 17, 1) threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:SIZE(2, 2, 1)];
		}, ^(int x, int y) { return y < 64 ? in(x, y, 8, cellOf(x, y, 8)) : kNone; });
		drawn(@"no primitives, said or not said", nil, @"some", nil, nil, (U){ 8, 0 }, ^(id<MTLRenderCommandEncoder> e) {
			[e drawMeshThreadgroups:SIZE(256, 1, 1) threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:ONE];
		}, ^(int x, int y) { const int n = cellOf(x, y, 8); return n & 1 ? kNone : in(x, y, 8, n); });
		drawn(@"one primitive of the 126 it may make", nil, @"some", nil, nil, (U){ 8, 1 }, ^(id<MTLRenderCommandEncoder> e) {
			[e drawMeshThreadgroups:SIZE(256, 1, 1) threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:ONE];
		}, ^(int x, int y) {
			const int n = cellOf(x, y, 8);
			const Pixel p = in(x, y, 8, n);
			return !(n & 1) ? p : isnan(p.prim) ? (Pixel){ NAN, NAN, 0, NAN } : p.prim ? kNone : p;
		});
		drawn(@"256 vertices, 512 primitives", nil, @"most", nil, nil, (U){ 0 }, ^(id<MTLRenderCommandEncoder> e) {
			[e drawMeshThreadgroups:ONE threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:SIZE(16, 16, 1)];
		}, ^(int x, int y) {
			const float n = x >= 120 || y >= 120 ? 0 : x / 8 + y / 8 * 15 < 31 ? 2 : 1;
			return (Pixel){ n, 3 * n, n, 0 };
		});
		drawn(@"points", nil, @"points", nil, nil, (U){ 0 }, ^(id<MTLRenderCommandEncoder> e) {
			[e drawMeshThreadgroups:SIZE(64, 1, 1) threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:ONE];
		}, ^(int x, int y) { return x & 1 || y & 1 ? kNone : (Pixel){ 1, cellOf(x, y, 16), x % 16 / 2 + y % 16 / 2 * 8, 0 }; });
		drawn(@"lines", nil, @"lines", nil, nil, (U){ 0 }, ^(id<MTLRenderCommandEncoder> e) {
			[e drawMeshThreadgroups:SIZE(64, 1, 1) threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:ONE];
		}, ^(int x, int y) {
			const int at = x % 16;
			return y & 1 || at > 12 ? kNone : at % 12 == 0 ? (Pixel){ NAN, NAN, NAN, NAN } : (Pixel){ 1, cellOf(x, y, 16), y % 16 / 2, 0 };   // (the ends either way)
		});
		drawn(@"threadgroup memory and barriers", nil, @"shared", nil, nil, (U){ 16 }, ^(id<MTLRenderCommandEncoder> e) {
			[e drawMeshThreadgroups:SIZE(64, 1, 1) threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:SIZE(64, 1, 1)];
		}, ^(int x, int y) { return in(x, y, 16, 64 * 63 / 2 + 64 * cellOf(x, y, 16)); });
		{
			static uint32_t values[8 + 256];
			static uint8_t texels[256][4];
			for (int i = 0; i < 256; i++)
				values[8 + i] = 3 * i, texels[i][0] = (uint8_t)(i * 7), texels[i][1] = (uint8_t)(i * 5), texels[i][2] = texels[i][3] = 255;
			for (int i = 0; i < 8; i++)
				values[i] = 9999;
			id<MTLBuffer> b = nil, ran = nil;
			id<MTLTexture> t = nil;
			id<MTLSamplerState> s = nil;
			if (!gList) {
				b = bytes(values, sizeof values), ran = [gDevice newBufferWithLength:16 options:MTLResourceStorageModeShared];
				MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:16 height:16 mipmapped:NO];
				t = [gDevice newTextureWithDescriptor:td];
				[t replaceRegion:MTLRegionMake2D(0, 0, 16, 16) mipmapLevel:0 withBytes:texels bytesPerRow:64];
				s = [gDevice newSamplerStateWithDescriptor:[MTLSamplerDescriptor new]];
			}
			drawn(@"buffers, textures and a sampler", nil, @"bound", nil, nil, (U){ 8 }, ^(id<MTLRenderCommandEncoder> e) {
				[e setMeshBuffer:b offset:0 atIndex:5];
				[e setMeshBufferOffset:32 atIndex:5];
				[e setMeshBuffer:ran offset:4 atIndex:7];
				[e setMeshTexture:t atIndex:3];
				const id<MTLTexture> first[1] = { t };
				[e setMeshTextures:first withRange:NSMakeRange(0, 1)];
				[e setMeshSamplerState:s atIndex:2];
				[e drawMeshThreadgroups:SIZE(256, 1, 1) threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:ONE];
				[e drawMeshThreadgroups:SIZE(0, 1, 1) threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:ONE];
			}, ^(int x, int y) { const int n = cellOf(x, y, 8); return in(x, y, 8, 3 * n + n * 7 % 256 + n * 5 % 256); });
			if (wanted(@"what the mesh function wrote to a buffer (after the case before)")) {
				const uint32_t *r = ran.contents;
				const bool skipped = gFirst == gNumber;
				result(@"what the mesh function wrote to a buffer (after the case before)",
				       skipped || (r[1] == 255 * 128 && !r[0] && !r[2]) ? nil : [NSString stringWithFormat:@"%u, not %u", r[1], 255 * 128]);
			}
			drawn(@"rasterization off: the mesh function runs, nothing is drawn", nil, @"bound", nil, ^(MTLMeshRenderPipelineDescriptor *d) { d.rasterizationEnabled = NO; },
			      (U){ 8 }, ^(id<MTLRenderCommandEncoder> e) {
				[e setMeshBuffer:b offset:32 atIndex:5];
				[e setMeshBuffer:ran offset:8 atIndex:7];
				[e setMeshTexture:t atIndex:3];
				[e setMeshTexture:t atIndex:0];
				[e setMeshSamplerState:s atIndex:2];
				[e drawMeshThreadgroups:SIZE(256, 1, 1) threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:ONE];
			}, ^(int x, int y) { const uint32_t *r = ran.contents; return r[2] == 255 * 128 ? kNone : (Pixel){ 99, r[2], 0, 0 }; });
		}
		drawn(@"values of other types, culled primitives", nil, @"kinds", @"shade_kinds", nil, (U){ 8 }, ^(id<MTLRenderCommandEncoder> e) {
			[e drawMeshThreadgroups:SIZE(256, 1, 1) threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:ONE];
		}, ^(int x, int y) {
			const int n = cellOf(x, y, 8);
			const float prim = in(x, y, 8, 0).prim;
			if (n % 3 == 1 && isnan(prim))
				return (Pixel){ NAN, NAN, NAN, NAN };
			return n % 3 == 2 || (n % 3 == 1 && !prim) ? kNone : (Pixel){ 1, n, 5, 0 };
		});
		Configure opaque = ^(MTLMeshRenderPipelineDescriptor *d) { d.colorAttachments[0].blendingEnabled = NO; };
		drawn(@"the last of 256 overlapping squares in 64 threadgroups", nil, @"over", nil, opaque, (U){ 0, 0 }, ^(id<MTLRenderCommandEncoder> e) {
			[e drawMeshThreadgroups:SIZE(64, 1, 1) threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:ONE];
		}, ^(int x, int y) { return (Pixel){ 1, 4 * 63 + 3, 0, NAN }; });

		NSString *name = @"depth";
		if (wanted(name)) {
			@autoreleasepool {
				static float out[kSize * kSize][4];
				NSError *error = nil;
				id<MTLRenderPipelineState> state = pipeline(nil, @"over", nil, ^(MTLMeshRenderPipelineDescriptor *d) {
					d.colorAttachments[0].blendingEnabled = NO, d.depthAttachmentPixelFormat = MTLPixelFormatDepth32Float; }, &error);
				MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatDepth32Float width:kSize height:kSize mipmapped:NO];
				td.storageMode = MTLStorageModePrivate, td.usage = MTLTextureUsageRenderTarget;
				MTLDepthStencilDescriptor *dd = [MTLDepthStencilDescriptor new];
				dd.depthCompareFunction = MTLCompareFunctionLess, dd.depthWriteEnabled = YES;
				id<MTLDepthStencilState> less = [gDevice newDepthStencilStateWithDescriptor:dd];
				const U u = { 0, 1 };
				int nearest = 0;
				while ((nearest * 37 + 5) % 64)
					nearest++;
				NSString *why = !state ? [NSString stringWithFormat:@"no pipeline: %@", error.localizedDescription] :
				    pass(1, [gDevice newTextureWithDescriptor:td], nil, ^(id<MTLRenderCommandEncoder> e) {
					[e setRenderPipelineState:state];
					[e setDepthStencilState:less];
					[e setMeshBytes:&u length:sizeof u atIndex:0];
					[e drawMeshThreadgroups:SIZE(64, 1, 1) threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:ONE];
				}, out);
				result(name, why ?: compare(out, ^(int x, int y) { return (Pixel){ 1, 4 * nearest, 0, NAN }; }));
			}
		}
		name = @"between ordinary draws, whose buffers stay bound";
		if (wanted(name)) {
			@autoreleasepool {
				static float out[kSize * kSize][4];
				NSError *error = nil;
				id<MTLRenderPipelineState> state = pipeline(nil, @"cells", nil, opaque, &error);
				MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
				d.vertexFunction = [gLibrary newFunctionWithName:@"plain"], d.fragmentFunction = [gLibrary newFunctionWithName:@"shade_plain"];
				d.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA32Float;
				id<MTLRenderPipelineState> plain = [gDevice newRenderPipelineStateWithDescriptor:d error:&error];
				const U u = { 8 };
				static const float value[4] = { 777 };
				NSString *why = !state || !plain ? [NSString stringWithFormat:@"no pipeline: %@", error.localizedDescription] : pass(1, nil, nil, ^(id<MTLRenderCommandEncoder> e) {
					[e setMeshBytes:&u length:sizeof u atIndex:0];
					[e setVertexBytes:value length:sizeof value atIndex:0];
					for (int k = 0; k < 2; k++) {   // all of it, the upper half by the mesh, a quarter of that again
						[e setRenderPipelineState:plain];
						[e setScissorRect:k ? (MTLScissorRect){ 0, 0, 64, 32 } : (MTLScissorRect){ 0, 0, kSize, kSize }];
						[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
						if (k)
							break;
						[e setRenderPipelineState:state];
						[e drawMeshThreadgroups:SIZE(16, 8, 1) threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:SIZE(2, 2, 1)];
					}
				}, out);
				result(name, why ?: compare(out, ^(int x, int y) {
					return y >= 64 || (x < 64 && y < 32) ? (Pixel){ 1, 777, 0, 0 } : in(x, y, 8, cellOf(x, y, 8));
				}));
			}
		}
		name = @"two layers";
		if (wanted(name)) {
			@autoreleasepool {
				static float out[2 * kSize * kSize][4];
				NSError *error = nil;
				id<MTLRenderPipelineState> state = pipeline(nil, @"layers", nil, nil, &error);
				const U u = { 8 };
				NSString *why = !state ? [NSString stringWithFormat:@"no pipeline: %@", error.localizedDescription] : pass(2, nil, nil, ^(id<MTLRenderCommandEncoder> e) {
					[e setRenderPipelineState:state];
					[e setMeshBytes:&u length:sizeof u atIndex:0];
					[e drawMeshThreadgroups:SIZE(256, 1, 1) threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:ONE];
				}, out);
				for (int l = 0; l < 2 && !why; l++)
					why = compare(out + l * kSize * kSize, ^(int x, int y) { const int n = cellOf(x, y, 8); return (n & 1) == l ? in(x, y, 8, n) : kNone; });
				result(name, why);
			}
		}
		// the grid of an indirect draw, written by a kernel in the same command buffer
		for (int object = 0; object < 2; object++) {
			name = object ? @"an indirect grid of object threadgroups" : @"an indirect grid";
			if (!wanted(name))
				continue;
			@autoreleasepool {
				static float out[kSize * kSize][4];
				NSError *error = nil;
				id<MTLRenderPipelineState> state = object ? pipeline(@"asks", @"of_payload", nil, nil, &error) : pipeline(nil, @"cells", nil, nil, &error);
				id<MTLComputePipelineState> kernel = [gDevice newComputePipelineStateWithFunction:[gLibrary newFunctionWithName:@"grid"] error:&error];
				id<MTLBuffer> args = [gDevice newBufferWithLength:64 options:MTLResourceStorageModeShared];
				const U u = { 8, 0 };
				NSString *why = !state || !kernel ? [NSString stringWithFormat:@"no pipeline: %@", error.localizedDescription] : pass(1, nil, ^(id<MTLCommandBuffer> cb) {
					id<MTLComputeCommandEncoder> c = [cb computeCommandEncoder];
					const uint32_t grid[4] = { 16, object ? 2 : 8, 1, 77 };
					[c setComputePipelineState:kernel];
					[c setBuffer:args offset:16 atIndex:0];
					[c setBytes:grid length:sizeof grid atIndex:1];
					[c dispatchThreads:SIZE(4, 1, 1) threadsPerThreadgroup:SIZE(4, 1, 1)];
					[c endEncoding];
				}, ^(id<MTLRenderCommandEncoder> e) {
					[e setRenderPipelineState:state];
					[e setMeshBytes:&u length:sizeof u atIndex:0];
					[e setObjectBytes:&u length:sizeof u atIndex:0];
					[e setObjectThreadgroupMemoryLength:32 atIndex:1];
					[e drawMeshThreadgroupsWithIndirectBuffer:args indirectBufferOffset:16 threadsPerObjectThreadgroup:SIZE(8, 1, 1)
					              threadsPerMeshThreadgroup:object ? ONE : SIZE(2, 2, 1)];
				}, out);
				result(name, why ?: compare(out, ^(int x, int y) { const int n = cellOf(x, y, 8); return n < 128 ? in(x, y, 8, object ? n / 4 : n) : kNone; }));
			}
		}

		// with an object function
		drawn(@"4 x 8 x 2 object threadgroups that ask for 2 x 1 x 2 each", @"asks", @"of_payload", nil, nil, (U){ 8, 0 }, ^(id<MTLRenderCommandEncoder> e) {
			[e setObjectThreadgroupMemoryLength:32 atIndex:1];
			[e drawMeshThreadgroups:SIZE(4, 8, 2) threadsPerObjectThreadgroup:SIZE(4, 2, 1) threadsPerMeshThreadgroup:ONE];
		}, ^(int x, int y) { return in(x, y, 8, cellOf(x, y, 8) / 4); });
		drawn(@"0 to 7 mesh threadgroups an object, or nothing said", @"asks", @"of_payload", nil, nil, (U){ 8, 1 }, ^(id<MTLRenderCommandEncoder> e) {
			[e setObjectThreadgroupMemoryLength:32 atIndex:1];
			[e drawMeshThreadgroups:SIZE(64, 1, 1) threadsPerObjectThreadgroup:SIZE(8, 1, 1) threadsPerMeshThreadgroup:ONE];
		}, ^(int x, int y) {
			const int n = cellOf(x, y, 8), in28 = n % 28;
			int k = 1;
			while (k * (k + 1) / 2 <= in28)
				k++;
			return n < 224 ? in(x, y, 8, n / 28 * 8 + k) : kNone;
		});
		drawn(@"485 object threads in threadgroups of 8", @"asks", @"of_payload", nil, nil, (U){ 16, 2 }, ^(id<MTLRenderCommandEncoder> e) {
			[e setObjectThreadgroupMemoryLength:32 atIndex:1];
			[e drawMeshThreads:SIZE(485, 1, 1) threadsPerObjectThreadgroup:SIZE(8, 1, 1) threadsPerMeshThreadgroup:ONE];
		}, ^(int x, int y) { const int n = cellOf(x, y, 16); return n < 61 ? in(x, y, 16, n + (n < 60 ? 800 : 500)) : kNone; });
		drawn(@"a payload through threadgroup memory", @"asks", @"of_payload", nil, nil, (U){ 8, 3 }, ^(id<MTLRenderCommandEncoder> e) {
			[e setObjectThreadgroupMemoryLength:32 atIndex:1];
			[e drawMeshThreadgroups:SIZE(64, 1, 1) threadsPerObjectThreadgroup:SIZE(8, 1, 1) threadsPerMeshThreadgroup:ONE];
		}, ^(int x, int y) { return in(x, y, 8, cellOf(x, y, 8) / 4); });
		// one after the other through the same memory of the driver's: none of a draw's counts left for the next
		drawn(@"64 objects, then one, then 64 again", @"asks", @"of_payload", nil, nil, (U){ 8, 0 }, ^(id<MTLRenderCommandEncoder> e) {
			[e setObjectThreadgroupMemoryLength:32 atIndex:1];
			for (int k = 0; k < 3; k++)
				[e drawMeshThreadgroups:SIZE(k == 1 ? 1 : 64, 1, 1) threadsPerObjectThreadgroup:SIZE(8, 1, 1) threadsPerMeshThreadgroup:ONE];
		}, ^(int x, int y) {
			const int n = cellOf(x, y, 8), times = n < 4 ? 3 : 2;
			const Pixel p = in(x, y, 8, n / 4);
			return (Pixel){ times, times * p.id, times * p.prim, times * p.in };
		});
		name = @"an object that asks for more than its pipeline has: the command buffer fails";
		if (wanted(name)) {
			@autoreleasepool {
				static float out[kSize * kSize][4];
				NSError *error = nil;
				id<MTLRenderPipelineState> state = pipeline(@"asks", @"of_payload", nil, ^(MTLMeshRenderPipelineDescriptor *d) { d.maxTotalThreadgroupsPerMeshGrid = 4; }, &error);
				const U u = { 8, 4 };
				NSString *why = !state ? [NSString stringWithFormat:@"no pipeline: %@", error.localizedDescription] : state.maxTotalThreadgroupsPerMeshGrid != 4 ? @"not the maximum asked for" : nil;
				NSString *failed = why ? nil : pass(1, nil, nil, ^(id<MTLRenderCommandEncoder> e) {
					[e setRenderPipelineState:state];
					[e setMeshBytes:&u length:sizeof u atIndex:0];
					[e setObjectBytes:&u length:sizeof u atIndex:0];
					[e setObjectThreadgroupMemoryLength:32 atIndex:1];
					[e drawMeshThreadgroups:SIZE(8, 1, 1) threadsPerObjectThreadgroup:SIZE(8, 1, 1) threadsPerMeshThreadgroup:ONE];
				}, out);
				result(name, why ?: failed ? why : @"it did not");
			}
		}

		name = @"an indirect grid of 20000 objects, more than the driver takes: the command buffer fails";
		if (wanted(name)) {
			@autoreleasepool {
				static float out[kSize * kSize][4];
				NSError *error = nil;
				id<MTLRenderPipelineState> state = pipeline(@"quick", @"of_quick", nil, nil, &error);
				const uint32_t grid[3] = { 20000, 1, 1 };
				id<MTLBuffer> args = bytes(grid, sizeof grid);
				NSString *failed = !state ? nil : pass(1, nil, nil, ^(id<MTLRenderCommandEncoder> e) {
					const U u = { 1, 0 };
					[e setRenderPipelineState:state];
					[e setMeshBytes:&u length:sizeof u atIndex:0];
					[e drawMeshThreadgroupsWithIndirectBuffer:args indirectBufferOffset:0 threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:ONE];
				}, out);
				printf("      %s\n", failed.UTF8String ?: "");
				result(name, !state ? error.localizedDescription : failed ? nil : @"it did not");
			}
		}

		// from indirect command buffers
		for (int k = 0; k < 4; k++) {
			const bool shader = k & 1, inherits = k & 2;
			commanded(@"8 x 8 threadgroups", nil, @"cells", 0, shader, (G){ { 8, 8, 1 }, { 1, 1, 1 }, { 2, 2, 1 }, 0, inherits },
			          ^(int n) { return n < 64 ? (float)n : NAN; });
			commanded(@"17 x 9 threads: 8 x 4 threadgroups", nil, @"cells", 0, shader, (G){ { 17, 9, 1 }, { 1, 1, 1 }, { 2, 2, 1 }, 1, inherits },
			          ^(int n) { return n < 32 ? (float)n : NAN; });
			commanded(@"16 object threadgroups", @"asks", @"of_payload", 0, shader, (G){ { 4, 2, 2 }, { 8, 1, 1 }, { 1, 1, 1 }, 0, inherits },
			          ^(int n) { return n < 64 ? (float)(n / 4) : NAN; });
			commanded(@"128 object threads in threadgroups of 8", @"asks", @"of_payload", 0, shader, (G){ { 128, 1, 1 }, { 8, 1, 1 }, { 1, 1, 1 }, 1, inherits },
			          ^(int n) { return n < 64 ? (float)(n / 4) : NAN; });
		}

		// larger than one piece of the driver's memory
		drawn(@"16384 threadgroups of the largest mesh, a pixel each", nil, @"large", nil, nil, (U){ 1 }, ^(id<MTLRenderCommandEncoder> e) {
			[e drawMeshThreadgroups:SIZE(16384, 1, 1) threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:ONE];
		}, ^(int x, int y) { return (Pixel){ 1, cellOf(x, y, 1) % 1021, NAN, 2.5f }; });
		drawn(@"16 objects that ask for 1024 of them each", @"many", @"large_of_many", nil, nil, (U){ 1 }, ^(id<MTLRenderCommandEncoder> e) {
			[e drawMeshThreadgroups:SIZE(16, 1, 1) threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:ONE];
		}, ^(int x, int y) { return (Pixel){ 1, cellOf(x, y, 1) % 1021, NAN, 2.5f }; });

		drawn(@"20480 objects of 4, five to a pixel", @"quick", @"of_quick", nil, nil, (U){ 1 }, ^(id<MTLRenderCommandEncoder> e) {
			[e drawMeshThreadgroups:SIZE(20480, 1, 1) threadsPerObjectThreadgroup:ONE threadsPerMeshThreadgroup:ONE];
		}, ^(int x, int y) { return (Pixel){ 5, 5, NAN, 12.5f }; });

		if (gList)
			return 0;
		printf("%d of %d cases wrong\n", gWrong, gCases);
		return gWrong ? 1 : 0;
	}
}
