// amplification-probe: vertex amplification (one draw made for several views at once, stereo's two or up to eight), each view told apart by [[amplification_id]] and
// sent to a viewport and a layer of its own by its view mapping. Checked pixel by pixel: ordinary, indexed, indirect and mesh draws, functions
// that pick a layer or a viewport themselves (the mapping adds to it), the fragment's own [[amplification_id]], layer and viewport, blending
// of both views into one place, samples counted, and the object stage run once. Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/amplification-probe.m -o amplification-probe
#import <Metal/Metal.h>
#include <stdio.h>
#include <string.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"struct V { float4 p [[position]]; float4 c; };\n"
"struct L { float4 p [[position]]; float4 c; uint l [[render_target_array_index]]; };\n"
"struct W { float4 p [[position]]; float4 c; uint v [[viewport_array_index]]; };\n"
"static float4 corner(uint i) { return float4(float2(i & 1, i >> 1) * 4 - 1, 0.5, 1); }\n"   // a triangle over the whole view
"static float4 tell(uint a, uint n, uint i) { return float4(1 + a, n, 16 + i, 32) / 255; }\n"
"vertex V vs(uint i [[vertex_id]], uint k [[instance_id]], ushort a [[amplification_id]], ushort n [[amplification_count]]) { return { corner(i), tell(a, n, k) }; }\n"
"vertex L vsLayer(uint i [[vertex_id]], uint k [[instance_id]], uint a [[amplification_id]], uint n [[amplification_count]]) { return { corner(i), tell(a, n, k), k }; }\n"
"vertex W vsViewport(uint i [[vertex_id]], uint k [[instance_id]], uint a [[amplification_id]], uint n [[amplification_count]]) { return { corner(i), tell(a, n, k), k }; }\n"
"fragment float4 fs(V v [[stage_in]]) { return v.c; }\n"
"struct F { float4 p [[position]]; float4 c; uint l [[render_target_array_index]]; uint v [[viewport_array_index]]; };\n"
"fragment float4 fsTells(F f [[stage_in]], ushort a [[amplification_id]], uint n [[amplification_count]]) { return float4(1 + a, n, 16 + f.l, 32 + f.v) / 255; }\n"
"struct Pay { uint x; };\n"
"[[object]] void os(object_data Pay &p [[payload]], mesh_grid_properties g, device atomic_uint &runs [[buffer(0)]]) {\n"
"  atomic_fetch_add_explicit(&runs, 1, memory_order_relaxed); p.x = 3; g.set_threadgroups_per_grid(uint3(1)); }\n"
"using M = mesh<V, void, 3, 1, topology::triangle>;\n"
"[[mesh]] void ms(M m, uint t [[thread_index_in_threadgroup]], uint a [[amplification_id]], uint n [[amplification_count]]) {\n"
"  if (t < 3) { m.set_vertex(t, { corner(t), tell(a, n, 0) }); m.set_index(t, t); } if (t == 0) m.set_primitive_count(1); }\n"
"[[mesh]] void msPay(M m, const object_data Pay &p [[payload]], uint t [[thread_index_in_threadgroup]], uint a [[amplification_id]], uint n [[amplification_count]]) {\n"
"  if (t < 3) { m.set_vertex(t, { corner(t), tell(a, n, p.x) }); m.set_index(t, t); } if (t == 0) m.set_primitive_count(1); }\n";

enum { kSize = 32, kLayers = 4 };
static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLLibrary> gLibrary;
static int gWrong, gCases;

static void check(BOOL ok, NSString *what)
{
	gCases++;
	if (!ok && ++gWrong <= 40)
		printf("wrong: %s\n", what.UTF8String);
}

static id<MTLRenderPipelineState> pipeline(NSString *vs, NSString *fs, NSUInteger views, BOOL add, NSError **error)
{
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [gLibrary newFunctionWithName:vs], d.fragmentFunction = [gLibrary newFunctionWithName:fs];
	d.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
	d.colorAttachments[0].blendingEnabled = add;
	d.colorAttachments[0].destinationRGBBlendFactor = d.colorAttachments[0].destinationAlphaBlendFactor = MTLBlendFactorOne;
	d.inputPrimitiveTopology = MTLPrimitiveTopologyClassTriangle;
	d.maxVertexAmplificationCount = views;
	return [gDevice newRenderPipelineStateWithDescriptor:d error:error];
}

static id<MTLRenderPipelineState> meshPipeline(NSString *os, NSString *ms, NSUInteger views, NSError **error)
{
	MTLMeshRenderPipelineDescriptor *d = [MTLMeshRenderPipelineDescriptor new];
	d.objectFunction = os ? [gLibrary newFunctionWithName:os] : nil, d.meshFunction = [gLibrary newFunctionWithName:ms];
	d.fragmentFunction = [gLibrary newFunctionWithName:@"fs"], d.payloadMemoryLength = os ? 16 : 0;
	d.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
	d.maxVertexAmplificationCount = views;
	return [gDevice newRenderPipelineStateWithMeshDescriptor:d options:0 reflection:nil error:error];
}

typedef struct { uint8_t c[4]; } Pixel;
#define NONE ((Pixel) { { 0, 0, 0, 0 } })

// A pass of kLayers layers, two viewports side by side; want[layer][viewport]
static void run(NSString *what, id<MTLRenderPipelineState> p, const Pixel want[kLayers][2], uint64_t samples, void (^draws)(id<MTLRenderCommandEncoder>))
{
	if (!p)
		return check(NO, [what stringByAppendingString:@": no pipeline"]);
	MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:kSize height:kSize mipmapped:NO];
	td.textureType = MTLTextureType2DArray, td.arrayLength = kLayers, td.storageMode = MTLStorageModePrivate, td.usage = MTLTextureUsageRenderTarget;
	id<MTLTexture> t = [gDevice newTextureWithDescriptor:td];
	id<MTLBuffer> back = [gDevice newBufferWithLength:4 * kSize * kSize * kLayers options:0], seen = [gDevice newBufferWithLength:8 options:0];
	MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
	pass.colorAttachments[0].texture = t, pass.colorAttachments[0].loadAction = MTLLoadActionClear;
	pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
	pass.renderTargetArrayLength = kLayers, pass.visibilityResultBuffer = seen;
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLRenderCommandEncoder> r = [cb renderCommandEncoderWithDescriptor:pass];
	const MTLViewport v[2] = { { 0, 0, kSize / 2, kSize, 0, 1 }, { kSize / 2, 0, kSize / 2, kSize, 0, 1 } };
	[r setViewports:v count:2];
	[r setRenderPipelineState:p];
	[r setVisibilityResultMode:MTLVisibilityResultModeCounting offset:0];
	draws(r);
	[r endEncoding];
	id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
	for (int l = 0; l < kLayers; l++)
		[b copyFromTexture:t sourceSlice:l sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(kSize, kSize, 1) toBuffer:back
		 destinationOffset:4 * kSize * kSize * l destinationBytesPerRow:4 * kSize destinationBytesPerImage:4 * kSize * kSize];
	[b endEncoding];
	[cb commit];
	[cb waitUntilCompleted];
	if (cb.error)
		return check(NO, [NSString stringWithFormat:@"%@: %@", what, cb.error.localizedDescription]);
	for (int l = 0; l < kLayers; l++)
		for (int side = 0; side < 2; side++) {
			int bad = 0;
			Pixel first = {};
			for (int y = 0; y < kSize; y++)
				for (int x = 0; x < kSize / 2; x++) {
					Pixel got;
					memcpy(&got, (const uint8_t *)back.contents + 4 * (kSize * (kSize * l + y) + side * kSize / 2 + x), 4);
					if (memcmp(&got, &want[l][side], 4) && !bad++)
						first = got;
				}
			const Pixel w = want[l][side];
			check(!bad, [NSString stringWithFormat:@"%@: layer %d, viewport %d: %d pixels, the first %d %d %d %d, not %d %d %d %d", what, l, side, bad,
			                                       first.c[0], first.c[1], first.c[2], first.c[3], w.c[0], w.c[1], w.c[2], w.c[3]]);
		}
	const uint64_t got = *(const uint64_t *)seen.contents;
	check(got == samples * kSize * kSize / 2, [NSString stringWithFormat:@"%@: %llu samples, not %llu", what, got, samples * kSize * kSize / 2]);
}

int main(void)
{
	@autoreleasepool {
		gDevice = MTLCreateSystemDefaultDevice();
		gQueue = [gDevice newCommandQueue];
		NSError *error = nil;
		MTLCompileOptions *o = [MTLCompileOptions new];
		o.languageVersion = MTLLanguageVersion3_0;
		gLibrary = [gDevice newLibraryWithSource:kSource options:o error:&error];
		if (!gLibrary)
			return printf("%s\n", error.localizedDescription.UTF8String), 1;
		check([gDevice supportsVertexAmplificationCount:1] && [gDevice supportsVertexAmplificationCount:2] && [gDevice supportsVertexAmplificationCount:8], @"eight views supported");

		typedef MTLVertexAmplificationViewMapping Map;
		static const Map sides[2] = { { 0, 0 }, { 1, 0 } }, layers[2] = { { 0, 2 }, { 0, 1 } }, both[2] = { { 1, 0 }, { 0, 3 } };
		void (^one)(id<MTLRenderCommandEncoder>) = ^(id<MTLRenderCommandEncoder> r) { [r drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3]; };
#define P(a, n, k) { { a, n, 16 + (k), 32 } }
		id<MTLRenderPipelineState> plain = pipeline(@"vs", @"fs", 2, NO, &error);

		{ const Pixel w[kLayers][2] = { { P(1, 1, 0) } }; run(@"one view", plain, w, 1, one); }
		{ const Pixel w[kLayers][2] = { { P(1, 1, 0) } }; run(@"one view, no amplification", pipeline(@"vs", @"fs", 1, NO, &error), w, 1, one); }
		{ const Pixel w[kLayers][2] = { { P(1, 2, 0), P(2, 2, 0) } };
		  run(@"two viewports", plain, w, 2, ^(id<MTLRenderCommandEncoder> r) { [r setVertexAmplificationCount:2 viewMappings:sides]; one(r); }); }
		{ const Pixel w[kLayers][2] = { { NONE }, { P(2, 2, 0) }, { P(1, 2, 0) } };
		  run(@"two layers", plain, w, 2, ^(id<MTLRenderCommandEncoder> r) { [r setVertexAmplificationCount:2 viewMappings:layers]; one(r); }); }
		{ const Pixel w[kLayers][2] = { { NONE, P(1, 2, 0) }, { NONE }, { NONE }, { P(2, 2, 0) } };
		  run(@"a viewport and a layer", plain, w, 2, ^(id<MTLRenderCommandEncoder> r) { [r setVertexAmplificationCount:2 viewMappings:both]; one(r); }); }
		{ const Pixel w[kLayers][2] = { { { { 3, 4, 32, 64 } } } };
		  run(@"both in one place", pipeline(@"vs", @"fs", 2, YES, &error), w, 2, ^(id<MTLRenderCommandEncoder> r) { [r setVertexAmplificationCount:2 viewMappings:nil]; one(r); }); }
		{ const Pixel w[kLayers][2] = { { NONE, P(1, 1, 0) } };
		  run(@"one view, mapped", plain, w, 1, ^(id<MTLRenderCommandEncoder> r) { [r setVertexAmplificationCount:1 viewMappings:both]; one(r); }); }
		{ const Pixel w[kLayers][2] = { { P(1, 1, 0), P(2, 2, 0) } };
		  run(@"two views, then one", plain, w, 3, ^(id<MTLRenderCommandEncoder> r) {
			[r setVertexAmplificationCount:2 viewMappings:sides]; one(r); [r setVertexAmplificationCount:1 viewMappings:nil]; one(r); }); }

		void (^instances)(id<MTLRenderCommandEncoder>) = ^(id<MTLRenderCommandEncoder> r) {
			[r drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3 instanceCount:2]; };
		id<MTLRenderPipelineState> picksLayer = pipeline(@"vsLayer", @"fs", 2, NO, &error), picksViewport = pipeline(@"vsViewport", @"fs", 2, NO, &error);
		{ static const Map m[2] = { { 0, 0 }, { 1, 1 } }; const Pixel w[kLayers][2] = { { P(1, 2, 0) }, { P(1, 2, 1), P(2, 2, 0) }, { NONE, P(2, 2, 1) } };
		  run(@"a layer picked and mapped", picksLayer, w, 4, ^(id<MTLRenderCommandEncoder> r) { [r setVertexAmplificationCount:2 viewMappings:m]; instances(r); }); }
		{ static const Map m[2] = { { 0, 0 }, { 0, 1 } }; const Pixel w[kLayers][2] = { { P(1, 2, 0), P(1, 2, 1) }, { P(2, 2, 0), P(2, 2, 1) } };
		  run(@"a viewport picked, layers mapped", picksViewport, w, 4, ^(id<MTLRenderCommandEncoder> r) { [r setVertexAmplificationCount:2 viewMappings:m]; instances(r); }); }

#define T(a, n, l, v) { { a, n, 16 + (l), 32 + (v) } }
		id<MTLRenderPipelineState> tells = pipeline(@"vs", @"fsTells", 2, NO, &error);
		{ const Pixel w[kLayers][2] = { { T(1, 1, 0, 0) } }; run(@"the fragment's, one view", tells, w, 1, one); }
		{ const Pixel w[kLayers][2] = { { NONE, T(1, 2, 0, 1) }, { NONE }, { NONE }, { T(2, 2, 3, 0) } };
		  run(@"the fragment's, two views", tells, w, 2, ^(id<MTLRenderCommandEncoder> r) { [r setVertexAmplificationCount:2 viewMappings:both]; one(r); }); }
		{ const Pixel w[kLayers][2] = { { T(1, 1, 0, 0) }, { T(1, 1, 1, 0) } };
		  run(@"the fragment's, layers picked", pipeline(@"vsLayer", @"fsTells", 1, NO, &error), w, 2, instances); }
		{ const Pixel w[kLayers][2] = { { T(1, 1, 0, 0), T(1, 1, 0, 1) } };
		  run(@"the fragment's, viewports picked", pipeline(@"vsViewport", @"fsTells", 1, NO, &error), w, 2, instances); }

		const uint16_t indices[3] = { 0, 1, 2 };
		id<MTLBuffer> ib = [gDevice newBufferWithBytes:indices length:sizeof indices options:0];
		const MTLDrawPrimitivesIndirectArguments args = { 3, 1, 0, 0 };
		id<MTLBuffer> ab = [gDevice newBufferWithBytes:&args length:sizeof args options:0];
		const Pixel two[kLayers][2] = { { P(1, 2, 0), P(2, 2, 0) } };
		run(@"indexed", plain, two, 2, ^(id<MTLRenderCommandEncoder> r) { [r setVertexAmplificationCount:2 viewMappings:sides];
			[r drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:3 indexType:MTLIndexTypeUInt16 indexBuffer:ib indexBufferOffset:0]; });
		run(@"indirect", plain, two, 2, ^(id<MTLRenderCommandEncoder> r) { [r setVertexAmplificationCount:2 viewMappings:sides];
			[r drawPrimitives:MTLPrimitiveTypeTriangle indirectBuffer:ab indirectBufferOffset:0]; });

		MTLSize unit = MTLSizeMake(1, 1, 1), three = MTLSizeMake(3, 1, 1);
		run(@"mesh", meshPipeline(nil, @"ms", 2, &error), two, 2, ^(id<MTLRenderCommandEncoder> r) { [r setVertexAmplificationCount:2 viewMappings:sides];
			[r drawMeshThreadgroups:unit threadsPerObjectThreadgroup:unit threadsPerMeshThreadgroup:three]; });
		static const Map all[8] = { { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 }, { 0, 2 }, { 1, 2 }, { 0, 3 }, { 1, 3 } };
		const Pixel eight[kLayers][2] = { { P(1, 8, 0), P(2, 8, 0) }, { P(3, 8, 0), P(4, 8, 0) }, { P(5, 8, 0), P(6, 8, 0) }, { P(7, 8, 0), P(8, 8, 0) } };
		run(@"eight views", pipeline(@"vs", @"fs", 8, NO, &error), eight, 8, ^(id<MTLRenderCommandEncoder> r) { [r setVertexAmplificationCount:8 viewMappings:all]; one(r); });
		run(@"mesh, eight views", meshPipeline(nil, @"ms", 8, &error), eight, 8, ^(id<MTLRenderCommandEncoder> r) { [r setVertexAmplificationCount:8 viewMappings:all];
			[r drawMeshThreadgroups:unit threadsPerObjectThreadgroup:unit threadsPerMeshThreadgroup:three]; });
		const uint32_t grid[3] = { 1, 1, 1 };
		id<MTLBuffer> gb = [gDevice newBufferWithBytes:grid length:sizeof grid options:0], runs = [gDevice newBufferWithLength:4 options:0];
		run(@"mesh, indirect", meshPipeline(nil, @"ms", 8, &error), eight, 8, ^(id<MTLRenderCommandEncoder> r) { [r setVertexAmplificationCount:8 viewMappings:all];
			[r drawMeshThreadgroupsWithIndirectBuffer:gb indirectBufferOffset:0 threadsPerObjectThreadgroup:unit threadsPerMeshThreadgroup:three]; });
		const Pixel paid[kLayers][2] = { { NONE, P(1, 2, 3) }, { NONE }, { NONE }, { P(2, 2, 3) } };
		run(@"object and mesh", meshPipeline(@"os", @"msPay", 2, &error), paid, 2, ^(id<MTLRenderCommandEncoder> r) { [r setVertexAmplificationCount:2 viewMappings:both];
			[r setObjectBuffer:runs offset:0 atIndex:0];
			[r drawMeshThreadgroups:unit threadsPerObjectThreadgroup:unit threadsPerMeshThreadgroup:three]; });
		check(*(const uint32_t *)runs.contents == 1, [NSString stringWithFormat:@"the object function ran %u times, not once", *(const uint32_t *)runs.contents]);
		printf("amplification-probe: %d of %d cases wrong on %s\n", gWrong, gCases, gDevice.name.UTF8String);
	}
	return gWrong != 0;
}
