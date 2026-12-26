// primitive-id-probe: what a fragment function is told of its primitive: [[primitive_id]] with triangles, strips, lines, points, indices,
// instances, patches and indirect command buffers, alone and among other inputs; [[barycentric_coord]] against the same weights as a value of
// the vertices'; and a mesh function's own primitive ids, viewport indices and clip distances. Prints one line a case; exit 1 when one is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/primitive-id-probe.m -o primitive-id-probe
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <math.h>
#include <stdio.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"struct V { float4 position [[position]]; float size [[point_size]]; float2 at; float id [[flat]]; };\n"
"struct F { float4 position [[position]]; float2 at; float id [[flat]]; };\n"
"static float4 to(float2 pixel, float w = 1) { return float4(pixel.x / 32 - 1, 1 - pixel.y / 32, 0, 1) * w; }\n"
"static V make(float2 pixel, float id) { V v; v.position = to(pixel); v.size = 1; v.at = pixel; v.id = id; return v; }\n"
"static float2 cell(uint n) { return float2(n % 16, n / 16) * 4; }\n"
// mode: the vertices of a primitive (3, 2, 1), or 0, a strip two pixels a triangle; the second instance's 100 cells on
"vertex V each(uint v [[vertex_id]], uint i [[instance_id]], constant uint &mode [[buffer(0)]]) {\n"
"  if (mode == 0) return make(float2(2 * v, v & 1 ? 4 : 0), v);\n"
"  const uint n = v / mode, k = v % mode;\n"
"  const float2 in = mode == 3 ? float2(k == 1, k == 2) * 4 : mode == 2 ? float2(k * 4, 0.5) : float2(1.5, 0.5);\n"
"  return make(cell(n + 100 * i) + in, n); }\n"
"fragment float4 alone(uint p [[primitive_id]]) { return float4(p, -1, -1, -1); }\n"
"fragment float4 among(F f [[stage_in]], uint p [[primitive_id]]) { return float4(p, f.id, f.at); }\n"
"struct W { float4 position [[position]]; float3 near; float3 straight [[center_no_perspective]]; float3 middle [[centroid_perspective]]; };\n"
"vertex W weighed(uint v [[vertex_id]]) { W w; const uint k = v % 3;\n"
"  w.position = to(float2(k == 1 ? 64 : 0, k == 2 ? 64 : 0), k == 0 ? 1 : k == 1 ? 3 : 7);\n"
"  w.near = w.straight = w.middle = float3(k == 0, k == 1, k == 2); return w; }\n"
"static float4 off(float3 b, float3 want) { return float4(b.x + b.y + b.z, max3(abs(b.x - want.x), abs(b.y - want.y), abs(b.z - want.z)), b.xy); }\n"
"fragment float4 perspective(W w [[stage_in]], float3 b [[barycentric_coord]]) { return off(b, w.near); }\n"
"fragment float4 linear(W w [[stage_in]], float3 b [[barycentric_coord, center_no_perspective]]) { return off(b, w.straight); }\n"
"fragment float4 centroid(W w [[stage_in]], float3 b [[barycentric_coord, centroid_perspective]]) { return off(b, w.middle); }\n"
// the strip's: which corner of the triangle a weight belongs to
"struct S { float4 position [[position]]; float3 of; };\n"
"vertex S strip(uint v [[vertex_id]]) { return { to(float2(2 * v, v & 1 ? 4 : 0)), float3(v % 3 == 0, v % 3 == 1, v % 3 == 2) }; }\n"
"fragment float4 corners(S s [[stage_in]], float3 b [[barycentric_coord]], uint p [[primitive_id]]) {\n"
"  float3 a; for (uint k = 0; k < 3; k++) a[k] = s.of[(p + k) % 3];\n"
"  return float4(p, all(abs(b - a) < 1e-3), all(abs(b - a.yxz) < 1e-3), all(abs(b - a.xzy) < 1e-3)); }\n"
"[[patch(quad, 0)]] vertex V patched(uint p [[patch_id]], float2 uv [[position_in_patch]]) { return make(float2(p * 16, 0) + uv * 16, p); }\n"
"[[patch(quad, 0)]] vertex float4 bare(uint p [[patch_id]], float2 uv [[position_in_patch]]) { return float4(to(float2(p * 16, 0) + uv * 16)); }\n";

static NSString *const kMesh = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"struct V { float4 position [[position]]; float2 at; };\n"
"struct C { float4 position [[position]]; float clip [[clip_distance]] [2]; float2 at; };\n"
"struct P { uint id [[primitive_id]]; uint view [[viewport_array_index]]; float mine; };\n"
"struct Q { float mine; };\n"
"static float4 to(float2 pixel) { return float4(pixel.x / 32 - 1, 1 - pixel.y / 32, 0, 1); }\n"
"static float2 corner(uint n) { return (float2(n / 3 % 16, n / 48) + float2(n % 3 == 1, n % 3 == 2)) * 4; }\n"
"[[mesh]] void numbered(mesh<V, P, 192, 64, topology::triangle> m, uint t [[thread_index_in_threadgroup]]) {\n"
"  for (uint n = t; n < 192; n += 32) { const float2 p = corner(n); m.set_vertex(n, V{to(p), p}); m.set_index(n, n); }\n"
"  for (uint n = t; n < 64; n += 32) m.set_primitive(n, P{n * 7 + 3, n & 1, float(n)});\n"
"  if (t == 0) m.set_primitive_count(64); }\n"
"[[mesh]] void clipped(mesh<C, Q, 4, 2, topology::triangle> m) {\n"
"  const uchar q[6] = {0, 1, 2, 2, 1, 3}; for (uint i = 0; i < 6; i++) m.set_index(i, q[i]);\n"
"  for (uint i = 0; i < 4; i++) { const float2 p = float2(i & 1, i >> 1) * 64; C c; c.position = to(p); c.at = p;\n"
"    c.clip[0] = p.x - 16; c.clip[1] = 48 - p.y; m.set_vertex(i, c); }\n"
"  m.set_primitive(0, Q{0}); m.set_primitive(1, Q{1}); m.set_primitive_count(2); }\n"
"struct FN { V v; P p; };\n"
"struct FC { float4 position [[position]]; float2 at; };\n"
"fragment float4 numbers(FN f [[stage_in]]) { return float4(f.p.id, f.p.mine, f.p.view, 0); }\n"
"fragment float4 covered(FC f [[stage_in]]) { return float4(1, f.at, 0); }\n";

enum { kSize = 64 };
typedef float Pixels[kSize * kSize][4];
typedef void (^Draws)(id<MTLRenderCommandEncoder> e);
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

static NSString *pass(id<MTLRenderPipelineState> p, Pixels out, Draws draws)
{
	MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA32Float width:kSize height:kSize mipmapped:NO];
	d.usage = MTLTextureUsageRenderTarget;
	d.storageMode = MTLStorageModePrivate;
	id<MTLTexture> target = [gDevice newTextureWithDescriptor:d];
	id<MTLBuffer> read = [gDevice newBufferWithLength:sizeof(Pixels) options:MTLResourceStorageModeShared];
	MTLRenderPassDescriptor *r = [MTLRenderPassDescriptor renderPassDescriptor];
	r.colorAttachments[0].texture = target;
	r.colorAttachments[0].loadAction = MTLLoadActionClear;
	r.colorAttachments[0].clearColor = MTLClearColorMake(-9, -9, -9, -9);
	r.colorAttachments[0].storeAction = MTLStoreActionStore;
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:r];
	[e setRenderPipelineState:p];
	draws(e);
	[e endEncoding];
	id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
	[b copyFromTexture:target sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(kSize, kSize, 1)
	                   toBuffer:read destinationOffset:0 destinationBytesPerRow:kSize * 16 destinationBytesPerImage:sizeof(Pixels)];
	[b endEncoding];
	[cb commit];
	[cb waitUntilCompleted];
	memcpy(out, read.contents, sizeof(Pixels));
	return cb.error.localizedDescription;
}

static id<MTLRenderPipelineState> pipeline(NSString *vertex, NSString *fragment, BOOL commands, NSError **error)
{
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [gLibrary newFunctionWithName:vertex];
	d.fragmentFunction = [gLibrary newFunctionWithName:fragment];
	d.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA32Float;
	d.supportIndirectCommandBuffers = commands;
	return [gDevice newRenderPipelineStateWithDescriptor:d error:error];
}

typedef enum { Plain, Indexed, Commands } How;

// `count` primitives of each of `instances`: at the pixel each covers, its number and what else the fragment function was given
static void counted(NSString *name, NSString *fragment, MTLPrimitiveType type, uint32_t mode, int count, int instances, How how)
{
	NSError *error = nil;
	id<MTLRenderPipelineState> p = pipeline(@"each", fragment, how == Commands, &error);
	if (!p)
		return result(name, [@"no pipeline: " stringByAppendingString:error.localizedDescription ?: @"?"]);
	const uint32_t vertices = mode ? (uint32_t)count * mode : (uint32_t)count + 2;
	id<MTLBuffer> words = [gDevice newBufferWithBytes:&mode length:4 options:0], indices = [gDevice newBufferWithLength:vertices * 2 options:0];
	for (uint32_t i = 0; i < vertices; i++)
		((uint16_t *)indices.contents)[i] = (uint16_t)i;
	static Pixels out;
	NSString *wrong = pass(p, out, ^(id<MTLRenderCommandEncoder> e) {
		[e setVertexBuffer:words offset:0 atIndex:0];
		if (how == Indexed) {
			[e drawIndexedPrimitives:type indexCount:vertices indexType:MTLIndexTypeUInt16 indexBuffer:indices indexBufferOffset:0 instanceCount:(NSUInteger)instances];
		} else if (how == Plain) {
			[e drawPrimitives:type vertexStart:0 vertexCount:vertices instanceCount:(NSUInteger)instances];
		} else {   // an instance a command
			MTLIndirectCommandBufferDescriptor *d = [MTLIndirectCommandBufferDescriptor new];
			d.commandTypes = MTLIndirectCommandTypeDraw;
			d.inheritPipelineState = d.inheritBuffers = YES;
			id<MTLIndirectCommandBuffer> list = [gDevice newIndirectCommandBufferWithDescriptor:d maxCommandCount:(NSUInteger)instances options:0];
			for (int i = 0; i < instances; i++)
				[[list indirectRenderCommandAtIndex:(NSUInteger)i] drawPrimitives:type vertexStart:0 vertexCount:vertices instanceCount:1 baseInstance:(NSUInteger)i];
			[e executeCommandsInBuffer:list withRange:NSMakeRange(0, (NSUInteger)instances)];
		}
	});
	const BOOL among = [fragment isEqualToString:@"among"];
	for (int n = 0; !wrong && n < count * instances; n++) {
		const int c = n / count * 100 + n % count, k = n % count;
		const int x = mode ? c % 16 * 4 + 1 : 2 * k + 2, y = mode ? c / 16 * 4 : k & 1 ? 2 : 1;
		const float *g = out[y * kSize + x], id = among ? (float)k : -1, ax = among ? x + 0.5f : -1, ay = among ? y + 0.5f : -1;
		if (g[0] != k || g[1] != id || fabsf(g[2] - ax) > 0.01f || fabsf(g[3] - ay) > 0.01f)
			wrong = [NSString stringWithFormat:@"primitive %d of instance %d: %g, %g, %g, %g, not %d, %g, %g, %g", k, n / count, g[0], g[1], g[2], g[3], k, id, ax, ay];
	}
	result(name, wrong);
}

static void weights(NSString *fragment)
{
	NSError *error = nil;
	id<MTLRenderPipelineState> p = pipeline(@"weighed", fragment, NO, &error);
	static Pixels out;
	NSString *wrong = p ? pass(p, out, ^(id<MTLRenderCommandEncoder> e) { [e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3]; })
	                    : [@"no pipeline: " stringByAppendingString:error.localizedDescription ?: @"?"];
	for (int i = 0; !wrong && i < kSize * kSize; i++) {
		const int x = i % kSize, y = i / kSize;
		if (x + y + 1 < kSize && (fabsf(out[i][0] - 1) > 1e-3f || !(out[i][1] < 1e-3f)))
			wrong = [NSString stringWithFormat:@"pixel %d, %d: sum %g, off by %g (%g, %g)", x, y, out[i][0], out[i][1], out[i][2], out[i][3]];
	}
	result([@"barycentric_coord, " stringByAppendingString:fragment], wrong);
}

// A strip's odd triangles have their last two corners swapped, which keeps the winding, and the weights go by that order (as an M5's)
static void stripWeights(void)
{
	NSError *error = nil;
	id<MTLRenderPipelineState> p = pipeline(@"strip", @"corners", NO, &error);
	static Pixels out;
	NSString *wrong = p ? pass(p, out, ^(id<MTLRenderCommandEncoder> e) { [e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:32]; })
	                    : [@"no pipeline: " stringByAppendingString:error.localizedDescription ?: @"?"];
	for (int t = 0; !wrong && t < 30; t++) {
		const float *g = out[(t & 1 ? 2 : 1) * kSize + 2 * t + 2];
		if (g[0] != t || g[t & 1 ? 3 : 1] != 1)
			wrong = [NSString stringWithFormat:@"triangle %d: id %g, corners as they come %g, the first two swapped %g, the last two swapped %g", t, g[0], g[1], g[2], g[3]];
	}
	result(@"barycentric_coord in a strip", wrong);
}

static void patches(BOOL among)
{
	NSError *error = nil;
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [gLibrary newFunctionWithName:among ? @"patched" : @"bare"];
	d.fragmentFunction = [gLibrary newFunctionWithName:among ? @"among" : @"alone"];
	d.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA32Float;
	d.maxTessellationFactor = 16;
	id<MTLRenderPipelineState> p = [gDevice newRenderPipelineStateWithDescriptor:d error:&error];
	static Pixels out;
	uint16_t half[4][6];
	for (int i = 0; i < 24; i++)
		half[i / 6][i % 6] = 0x4400;   // 4
	id<MTLBuffer> factors = [gDevice newBufferWithBytes:half length:sizeof half options:0];
	NSString *wrong = p ? pass(p, out, ^(id<MTLRenderCommandEncoder> e) {
		[e setTessellationFactorBuffer:factors offset:0 instanceStride:0];
		[e drawPatches:0 patchStart:1 patchCount:3 patchIndexBuffer:nil patchIndexBufferOffset:0 instanceCount:2 baseInstance:0];
	}) : [@"no pipeline: " stringByAppendingString:error.localizedDescription ?: @"?"];
	for (int t = 1; !wrong && t < 4; t++)   // both triangles of the patch's 16 squares
		for (int k = 0; !wrong && k < 32; k++) {
			const int x = 16 * t + k % 4 * 4 + (k < 16 ? 1 : 2), y = k / 4 % 4 * 4 + (k < 16 ? 0 : 3);
			const float *g = out[y * kSize + x];
			if (g[0] != t || g[1] != (among ? t : -1) || (among && (fabsf(g[2] - x - 0.5f) > 0.01f || fabsf(g[3] - y - 0.5f) > 0.01f)))
				wrong = [NSString stringWithFormat:@"patch %d: %g, %g, %g, %g", t, g[0], g[1], g[2], g[3]];
		}
	result(among ? @"patches, the id among" : @"patches, the id alone", wrong);
}

API_AVAILABLE(macos(13.0)) static id<MTLRenderPipelineState> meshPipeline(id<MTLLibrary> library, NSString *mesh, NSString *fragment, NSError **error)
{
	MTLMeshRenderPipelineDescriptor *d = [MTLMeshRenderPipelineDescriptor new];
	d.meshFunction = [library newFunctionWithName:mesh];
	d.fragmentFunction = [library newFunctionWithName:fragment];
	d.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA32Float;
	return [gDevice newRenderPipelineStateWithMeshDescriptor:d options:0 reflection:nil error:error];
}

API_AVAILABLE(macos(13.0)) static void meshes(void)
{
	NSError *error = nil;
	id<MTLLibrary> library = [gDevice newLibraryWithSource:kMesh options:nil error:&error];
	if (!library)
		return result(@"the mesh functions", error.localizedDescription);
	static Pixels out;
	id<MTLRenderPipelineState> p = meshPipeline(library, @"numbered", @"numbers", &error);
	NSString *wrong = p ? pass(p, out, ^(id<MTLRenderCommandEncoder> e) {   // the second viewport: 16 pixels down
		const MTLViewport v[2] = { { 0, 0, kSize, kSize, 0, 1 }, { 0, 32, kSize, kSize, 0, 1 } };
		[e setViewports:v count:2];
		[e drawMeshThreadgroups:MTLSizeMake(1, 1, 1) threadsPerObjectThreadgroup:MTLSizeMake(1, 1, 1) threadsPerMeshThreadgroup:MTLSizeMake(32, 1, 1)];
	}) : [@"no pipeline: " stringByAppendingString:error.localizedDescription ?: @"?"];
	for (int n = 0; !wrong && n < 64; n++)
		for (int down = 0; !wrong && down < 2; down++) {
			const float *g = out[(n / 16 * 4 + 32 * down) * kSize + n % 16 * 4 + 1];
			const BOOL here = (n & 1) == down;
			if (g[0] != (here ? n * 7 + 3 : -9) || g[1] != (here ? n : -9) || g[2] != (here ? down : -9))
				wrong = [NSString stringWithFormat:@"primitive %d, viewport %d: %g, %g, %g", n, down, g[0], g[1], g[2]];
		}
	result(@"a mesh function's primitive ids and viewports", wrong);

	p = meshPipeline(library, @"clipped", @"covered", &error);
	wrong = p ? pass(p, out, ^(id<MTLRenderCommandEncoder> e) {
		[e drawMeshThreadgroups:MTLSizeMake(1, 1, 1) threadsPerObjectThreadgroup:MTLSizeMake(1, 1, 1) threadsPerMeshThreadgroup:MTLSizeMake(1, 1, 1)];
	}) : [@"no pipeline: " stringByAppendingString:error.localizedDescription ?: @"?"];
	for (int i = 0; !wrong && i < kSize * kSize; i++) {
		const int x = i % kSize, y = i / kSize;
		const BOOL here = x >= 16 && y < 48;
		if (out[i][0] != (here ? 1 : -9) || (here && (fabsf(out[i][1] - x - 0.5f) > 0.01f || fabsf(out[i][2] - y - 0.5f) > 0.01f)))
			wrong = [NSString stringWithFormat:@"pixel %d, %d: %g, %g, %g", x, y, out[i][0], out[i][1], out[i][2]];
	}
	result(@"a mesh function's clip distances", wrong);
}

int main(void)
{
	@autoreleasepool {
		gDevice = MTLCreateSystemDefaultDevice();
		gQueue = [gDevice newCommandQueue];
		NSError *error = nil;
		gLibrary = [gDevice newLibraryWithSource:kSource options:nil error:&error];
		printf("%s, barycentric coordinates %d\n", gDevice.name.UTF8String, gDevice.supportsShaderBarycentricCoordinates);
		if (!gLibrary) {
			printf("no library: %s\n", error.localizedDescription.UTF8String);
			return 1;
		}
		static const struct { const char *name; MTLPrimitiveType type; uint32_t mode; int count, instances; How how; } kDraws[] = {
			{ "one triangle", MTLPrimitiveTypeTriangle, 3, 1, 1, Plain },     { "100 triangles", MTLPrimitiveTypeTriangle, 3, 100, 1, Plain },
			{ "2 instances", MTLPrimitiveTypeTriangle, 3, 100, 2, Plain },    { "indexed, 2 instances", MTLPrimitiveTypeTriangle, 3, 100, 2, Indexed },
			{ "a strip", MTLPrimitiveTypeTriangleStrip, 0, 30, 1, Plain },    { "an indexed strip", MTLPrimitiveTypeTriangleStrip, 0, 30, 1, Indexed },
			{ "lines", MTLPrimitiveTypeLine, 2, 100, 2, Plain },              { "points", MTLPrimitiveTypePoint, 1, 100, 2, Plain },
			{ "commands", MTLPrimitiveTypeTriangle, 3, 100, 2, Commands },
		};
		for (size_t i = 0; i < sizeof kDraws / sizeof *kDraws; i++)
			for (NSString *fragment in @[ @"alone", @"among" ])
				counted([NSString stringWithFormat:@"%s, the id %@", kDraws[i].name, fragment], fragment, kDraws[i].type, kDraws[i].mode, kDraws[i].count,
				        kDraws[i].instances, kDraws[i].how);
		for (NSString *fragment in @[ @"perspective", @"linear", @"centroid" ])
			weights(fragment);
		stripWeights();
		patches(NO);
		patches(YES);
		if (@available(macOS 13.0, *))
			meshes();
		printf("%d of %d cases wrong\n", gWrong, gRun);
	}
	return gWrong != 0;
}
