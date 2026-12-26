// tessellation-probe: drawPatches and its variants. Every vertex the post-tessellation function makes (patch, instance, place in the patch,
// control points and per-patch data) against what Microsoft's reference tessellator (lib/Mesa/src/gallium/auxiliary/tessellator) says of the
// factors, and the triangles by the pixels: each of a patch's covered once. Quads and triangles, the four partitionings, patch and control
// point index buffers, factors per patch and instance, scaled and capped, indirect draws, culled patches, winding; each also from an indirect
// command buffer that the CPU encoded, that the CPU encoded for shaders to see, and that a shader encoded. Exit 1 when a case is wrong; -v prints every case; a name prints only cases that contain it.
//
//   clang++ -std=c++17 -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -Ilib/Mesa/src -Ilib/Mesa/include -Ilib/Mesa/src/gallium/auxiliary \
//     -framework Metal -framework Foundation test/tessellation-probe.mm lib/Mesa/src/gallium/auxiliary/tessellator/tessellator.cpp -o tessellation-probe
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <math.h>
#include <set>
#include <stdio.h>
#include <tuple>
#include <vector>
#include "tessellator/tessellator.hpp"

enum { Cell = 64, Columns = 8, Rows = 4, Most = 200000 };
static NSString *const kSource = @"#include <metal_stdlib>\n#include <metal_command_buffer>\nusing namespace metal;\n"
"struct Cmds { command_buffer cb [[id(0)]]; };\n"
"struct Enc { render_pipeline_state p; device float *values; device uint *n; device char *recs; device uint *patches; device char *ids; device char *factors;\n"
"  uint points, start, count, instances, base, stride, index; float scale; };\n"
"kernel void encode(constant Cmds &a [[buffer(0)]], constant Enc &e [[buffer(1)]], uint i [[thread_position_in_grid]]) {\n"
"  render_command c(a.cb, i); c.set_render_pipeline_state(e.p);\n"
"  for (uint k = 0; k < 3; k++) c.set_vertex_buffer(e.values + k, 1 + k);\n"
"  c.set_vertex_buffer(e.n, 10); c.set_vertex_buffer(e.recs, 11);\n"
"  const device MTLQuadTessellationFactorsHalf *f = (const device MTLQuadTessellationFactorsHalf *)e.factors;\n"
"  if (e.index == 2) c.draw_indexed_patches(e.points, e.start, e.count, e.patches, (const device ushort *)e.ids, e.instances, e.base, f, e.stride, e.scale);\n"
"  else if (e.index) c.draw_indexed_patches(e.points, e.start, e.count, e.patches, (const device uint *)e.ids, e.instances, e.base, f, e.stride, e.scale);\n"
"  else c.draw_patches(e.points, e.start, e.count, e.patches, e.instances, e.base, f, e.stride, e.scale); }\n"
"struct CP { float p [[attribute(0)]]; };\n"
"struct In { patch_control_point<CP> cp; float own [[attribute(1)]]; float each [[attribute(2)]]; };\n"
"struct Rec { uint patch, inst, base; float u, v, w, first, last, own, each; };\n"
"struct O { float4 at [[position]]; };\n"
"static O place(uint patch, uint inst, float2 uv) {\n"
"  uint cell = (patch + inst * 5) % 32; float2 at = (float2(cell % 8, cell / 8) + uv) / float2(8, 4);\n"
"  return { float4(at.x * 2 - 1, 1 - at.y * 2, 0, 1) }; }\n"
"static void note(device atomic_uint *n, device Rec *r, Rec x) { uint k = atomic_fetch_add_explicit(n, 1u, memory_order_relaxed); if (k < 200000) r[k] = x; }\n"
"[[patch(quad, 4)]] vertex O quadOf(In in [[stage_in]], float2 uv [[position_in_patch]], uint p [[patch_id]], uint i [[instance_id]],\n"
"    uint b [[base_instance]], device atomic_uint *n [[buffer(10)]], device Rec *r [[buffer(11)]])\n"
"{ note(n, r, { p, i, b, uv.x, uv.y, 0, in.cp[0].p, in.cp[3].p, in.own, in.each }); return place(p, i, uv); }\n"
"[[patch(triangle, 3)]] vertex O triOf(In in [[stage_in]], float3 uv [[position_in_patch]], uint p [[patch_id]], uint i [[instance_id]],\n"
"    uint b [[base_instance]], device atomic_uint *n [[buffer(10)]], device Rec *r [[buffer(11)]])\n"
"{ note(n, r, { p, i, b, uv.x, uv.y, uv.z, in.cp[0].p, in.cp[2].p, in.own, in.each }); return place(p, i, uv.xy); }\n"
"[[patch(quad)]] vertex O bare(float2 uv [[position_in_patch]], ushort p [[patch_id]], device atomic_uint *n [[buffer(10)]], device Rec *r [[buffer(11)]])\n"
"{ note(n, r, { p, 0, 0, uv.x, uv.y, 0, 0, 0, 0, 0 }); return place(p, 0, uv); }\n"
"fragment float4 one(bool f [[front_facing]]) { return float4(1, f, 0, 0); }\n"
"kernel void half_(const device float *a [[buffer(0)]], device half *b [[buffer(1)]], uint i [[thread_position_in_grid]]) { b[i] = half(a[i]); }\n";

struct Enc { MTLResourceID p; uint64_t values, n, recs, patches, ids, factors; uint32_t points, start, count, instances, base, stride, index; float scale; };
struct Rec { uint32_t patch, inst, base; float u, v, w, first, last, own, each; };
struct Case {
	const char *name;
	bool tri;
	MTLTessellationPartitionMode mode;
	std::vector<std::vector<float>> factors;   // of a patch: a quad's 4 edges and 2 insides, a triangle's 3 and 1
	NSUInteger start = 0, count = 0, instances = 1, base = 0, instanceStride = 0;
	int index = 0;                             // the control points' indices: 0 none, 2 or 4 bytes
	bool patchIndex = false, indirect = false, counterClockwise = false, privateFactors = false, bare = false;
	float scale = 0;
	NSUInteger most = 64;
	MTLTessellationFactorStepFunction step = MTLTessellationFactorStepFunctionPerPatch;
	MTLCullMode cull = MTLCullModeNone;
};
static id<MTLDevice> dev;
static id<MTLCommandQueue> queue;
static id<MTLLibrary> lib;
static int loud;

static uint32_t cpOf(uint32_t n) { return (n * 7 + 3) % 97; }      // control point indices
static uint32_t dataOf(uint32_t n) { return (n * 5 + 2) % 11; }    // patch indices
static id<MTLBuffer> shared(const void *p, size_t n) { return [dev newBufferWithBytes:p length:n options:MTLResourceStorageModeShared]; }

enum How { Encoder, Cpu, Late, Shader };   // who encodes the draw: the render encoder, or the CPU or a shader into an indirect command buffer
static const char *const kHow[] = { "", " (commands)", " (commands shaders see)", " (a shader's commands)" };

static BOOL run(const Case &c, How how)
{
	NSError *e = nil;
	const NSUInteger points = c.tri ? 3 : 4, words = c.tri ? 4 : 6;
	MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
	pd.vertexFunction = [lib newFunctionWithName:c.bare ? @"bare" : c.tri ? @"triOf" : @"quadOf"], pd.fragmentFunction = [lib newFunctionWithName:@"one"];
	pd.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA32Float, pd.colorAttachments[0].blendingEnabled = YES;
	pd.colorAttachments[0].destinationRGBBlendFactor = MTLBlendFactorOne;
	pd.supportIndirectCommandBuffers = how != Encoder;
	pd.maxTessellationFactor = c.most, pd.tessellationPartitionMode = c.mode, pd.tessellationFactorStepFunction = c.step;
	pd.tessellationFactorScaleEnabled = c.scale != 0;
	pd.tessellationOutputWindingOrder = c.counterClockwise ? MTLWindingCounterClockwise : MTLWindingClockwise;
	pd.tessellationControlPointIndexType = c.index == 2 ? MTLTessellationControlPointIndexTypeUInt16 : c.index ? MTLTessellationControlPointIndexTypeUInt32
	                                                                                                           : MTLTessellationControlPointIndexTypeNone;
	if (!c.bare) {
		MTLVertexDescriptor *vd = [MTLVertexDescriptor new];
		for (int k = 0; k < 3; k++)
			vd.attributes[k].format = MTLVertexFormatFloat, vd.attributes[k].bufferIndex = 1 + k, vd.layouts[1 + k].stride = 4;
		vd.layouts[1].stepFunction = MTLVertexStepFunctionPerPatchControlPoint, vd.layouts[2].stepFunction = MTLVertexStepFunctionPerPatch;
		vd.layouts[3].stepFunction = MTLVertexStepFunctionPerInstance;
		pd.vertexDescriptor = vd;
	}
	id<MTLRenderPipelineState> p = [dev newRenderPipelineStateWithDescriptor:pd error:&e];
	if (!p) {
		printf("FAIL %s: no pipeline: %s\n", c.name, e.localizedDescription.UTF8String);
		return NO;
	}
	float ramp[4096];
	for (int i = 0; i < 4096; i++)
		ramp[i] = (float)i;
	std::vector<uint16_t> halves;
	for (auto &f : c.factors)
		for (float x : f) {
			__fp16 h = x;
			uint16_t u;
			memcpy(&u, &h, 2), halves.push_back(u);
		}
	id<MTLBuffer> factors = shared(halves.data(), halves.size() * 2), values = shared(ramp, sizeof ramp);
	std::vector<uint32_t> patches, ids;
	std::vector<uint16_t> ids16;
	for (uint32_t i = 0; i < 1024; i++)
		patches.push_back(dataOf(i)), ids.push_back(cpOf(i)), ids16.push_back((uint16_t)cpOf(i));
	id<MTLBuffer> patchBuffer = shared(patches.data(), 4096), idBuffer = c.index == 2 ? shared(ids16.data(), 2048) : shared(ids.data(), 4096);
	id<MTLBuffer> n = [dev newBufferWithLength:16 options:MTLResourceStorageModeShared];
	id<MTLBuffer> recs = [dev newBufferWithLength:Most * sizeof(Rec) options:MTLResourceStorageModeShared];
	id<MTLBuffer> pixels = [dev newBufferWithLength:Cell * Columns * Cell * Rows * 16 options:MTLResourceStorageModeShared];
	const uint32_t argument[4] = { (uint32_t)c.count, (uint32_t)c.instances, (uint32_t)c.start, (uint32_t)c.base };
	id<MTLBuffer> arguments = shared(argument, sizeof argument);
	MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA32Float width:Cell * Columns height:Cell * Rows mipmapped:NO];
	td.usage = MTLTextureUsageRenderTarget, td.storageMode = MTLStorageModePrivate;
	id<MTLTexture> t = [dev newTextureWithDescriptor:td];
	id<MTLCommandBuffer> cb = [queue commandBuffer];
	if (c.privateFactors) {
		id<MTLBuffer> own = [dev newBufferWithLength:factors.length options:MTLResourceStorageModePrivate];
		id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
		[b copyFromBuffer:factors sourceOffset:0 toBuffer:own destinationOffset:0 size:factors.length];
		[b endEncoding];
		factors = own;
	}
	id<MTLIndirectCommandBuffer> icb = nil;
	const NSUInteger cps = c.bare ? 0 : points;
	if (how) {
		MTLIndirectCommandBufferDescriptor *id_ = [MTLIndirectCommandBufferDescriptor new];
		id_.commandTypes = MTLIndirectCommandTypeDrawPatches | MTLIndirectCommandTypeDrawIndexedPatches;
		id_.inheritPipelineState = NO, id_.inheritBuffers = NO, id_.maxVertexBufferBindCount = 12;
		icb = [dev newIndirectCommandBufferWithDescriptor:id_ maxCommandCount:1 options:MTLResourceStorageModeShared];
		id<MTLBuffer> pi = c.patchIndex ? patchBuffer : nil;
		if (!icb) {
			printf("FAIL %s%s: no indirect command buffer\n", c.name, kHow[how]);
			return NO;
		}
		if (how == Shader) {
			id<MTLComputePipelineState> k = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"encode"] error:&e];
			id<MTLBuffer> handle = [dev newBufferWithLength:256 options:MTLResourceStorageModeShared];
			id<MTLArgumentEncoder> ae = [[lib newFunctionWithName:@"encode"] newArgumentEncoderWithBufferIndex:0];
			[ae setArgumentBuffer:handle offset:0];
			[ae setIndirectCommandBuffer:icb atIndex:0];
			const Enc x = { p.gpuResourceID, values.gpuAddress, n.gpuAddress, recs.gpuAddress, pi.gpuAddress, c.index ? idBuffer.gpuAddress : 0, factors.gpuAddress,
				            (uint32_t)cps, (uint32_t)c.start, (uint32_t)c.count, (uint32_t)c.instances, (uint32_t)c.base, (uint32_t)c.instanceStride,
				            (uint32_t)c.index, c.scale ?: 1 };
			id<MTLComputeCommandEncoder> ce = [cb computeCommandEncoder];
			[ce setComputePipelineState:k];
			[ce setBuffer:handle offset:0 atIndex:0];
			[ce setBytes:&x length:sizeof x atIndex:1];
			[ce useResource:icb usage:MTLResourceUsageWrite];
			[ce dispatchThreads:MTLSizeMake(1, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
			[ce endEncoding];
		} else {
			id<MTLIndirectRenderCommand> r = [icb indirectRenderCommandAtIndex:0];
			[r setRenderPipelineState:p];
			for (int k = 0; k < 3 && !c.bare; k++)
				[r setVertexBuffer:values offset:4 * k atIndex:1 + k];
			[r setVertexBuffer:n offset:0 atIndex:10];
			[r setVertexBuffer:recs offset:0 atIndex:11];
			if (c.index)
				[r drawIndexedPatches:cps patchStart:c.start patchCount:c.count patchIndexBuffer:pi patchIndexBufferOffset:0 controlPointIndexBuffer:idBuffer
				    controlPointIndexBufferOffset:0 instanceCount:c.instances baseInstance:c.base tessellationFactorBuffer:factors
				    tessellationFactorBufferOffset:0 tessellationFactorBufferInstanceStride:c.instanceStride];
			else
				[r drawPatches:cps patchStart:c.start patchCount:c.count patchIndexBuffer:pi patchIndexBufferOffset:0 instanceCount:c.instances baseInstance:c.base
				    tessellationFactorBuffer:factors tessellationFactorBufferOffset:0 tessellationFactorBufferInstanceStride:c.instanceStride];
			if (how == Late)
				(void)icb.gpuResourceID;
		}
	}
	MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
	rp.colorAttachments[0].texture = t, rp.colorAttachments[0].loadAction = MTLLoadActionClear, rp.colorAttachments[0].storeAction = MTLStoreActionStore;
	id<MTLRenderCommandEncoder> r = [cb renderCommandEncoderWithDescriptor:rp];
	[r setCullMode:c.cull];
	if (how) {
		for (id<MTLResource> b in @[ values, factors, patchBuffer, idBuffer ])
			[r useResource:b usage:MTLResourceUsageRead stages:MTLRenderStageVertex];
		for (id<MTLResource> b in @[ n, recs ])
			[r useResource:b usage:MTLResourceUsageRead | MTLResourceUsageWrite stages:MTLRenderStageVertex];
		[r executeCommandsInBuffer:icb withRange:NSMakeRange(0, 1)];
	} else {
	[r setRenderPipelineState:p];
	for (int k = 0; k < 3 && !c.bare; k++)
		[r setVertexBuffer:values offset:4 * k atIndex:1 + k];
	[r setVertexBuffer:n offset:0 atIndex:10];
	[r setVertexBuffer:recs offset:0 atIndex:11];
	[r setTessellationFactorBuffer:factors offset:0 instanceStride:c.instanceStride];
	if (c.scale)
		[r setTessellationFactorScale:c.scale];
	id<MTLBuffer> pi = c.patchIndex ? patchBuffer : nil;
	if (c.index && c.indirect)
		[r drawIndexedPatches:cps patchIndexBuffer:pi patchIndexBufferOffset:0 controlPointIndexBuffer:idBuffer controlPointIndexBufferOffset:0 indirectBuffer:arguments indirectBufferOffset:0];
	else if (c.index)
		[r drawIndexedPatches:cps patchStart:c.start patchCount:c.count patchIndexBuffer:pi patchIndexBufferOffset:0 controlPointIndexBuffer:idBuffer
		    controlPointIndexBufferOffset:0 instanceCount:c.instances baseInstance:c.base];
	else if (c.indirect)
		[r drawPatches:cps patchIndexBuffer:pi patchIndexBufferOffset:0 indirectBuffer:arguments indirectBufferOffset:0];
	else
		[r drawPatches:cps patchStart:c.start patchCount:c.count patchIndexBuffer:pi patchIndexBufferOffset:0 instanceCount:c.instances baseInstance:c.base];
	}
	[r endEncoding];
	id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
	[b copyFromTexture:t sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(Cell * Columns, Cell * Rows, 1)
	          toBuffer:pixels destinationOffset:0 destinationBytesPerRow:Cell * Columns * 16 destinationBytesPerImage:Cell * Columns * Cell * Rows * 16];
	[b endEncoding];
	[cb commit];
	[cb waitUntilCompleted];

	// what should have come: a point of a patch as {patch, instance, base, u, v in 1/65536, the data}
	typedef std::tuple<uint32_t, uint32_t, uint32_t, int, int, float, float, float, float> Point;
	std::set<Point> want, got;
	std::vector<int> drawn(Columns * Rows);
	CHWTessellator tess;
	static const PIPE_TESSELLATOR_PARTITIONING modes[] = { PIPE_TESSELLATOR_PARTITIONING_POW2, PIPE_TESSELLATOR_PARTITIONING_INTEGER,
		                                                   PIPE_TESSELLATOR_PARTITIONING_FRACTIONAL_ODD, PIPE_TESSELLATOR_PARTITIONING_FRACTIONAL_EVEN };
	tess.Init(modes[c.mode], PIPE_TESSELLATOR_OUTPUT_TRIANGLE_CW);
	for (uint32_t inst = 0; inst < c.instances; inst++)
		for (uint32_t i = 0; i < c.count; i++) {
			const uint32_t data = c.patchIndex ? dataOf((uint32_t)c.start + i) : (uint32_t)c.start + i, id = data;   // (patch_id is the index read)
			const uint32_t whose = c.step == MTLTessellationFactorStepFunctionConstant || c.step == MTLTessellationFactorStepFunctionPerInstance ? 0 : (uint32_t)c.start + i;   // (not the index's)
			const uint32_t at = whose + (c.step == MTLTessellationFactorStepFunctionPerInstance || c.step == MTLTessellationFactorStepFunctionPerPatchAndPerInstance
			                                 ? (uint32_t)((inst + c.base) * c.instanceStride / (2 * words)) : 0);
			float f[6] = {};
			for (NSUInteger k = 0; k < words; k++) {
				f[k] = at < c.factors.size() ? c.factors[at][k] : NAN;
				f[k] = f[k] * (c.scale ? c.scale : 1);
				f[k] = f[k] > c.most ? c.most : f[k];
				if (c.mode == MTLTessellationPartitionModePow2 && f[k] > 1)   // (rounded up; the reference leaves that to its caller)
					f[k] = exp2f(ceilf(log2f(f[k])));
			}
			if (c.tri)
				tess.TessellateTriDomain(f[0], f[1], f[2], f[3]);
			else
				tess.TessellateQuadDomain(f[0], f[1], f[2], f[3], f[4], f[5]);
			drawn[(id + (inst + c.base) * 5) % 32 ] += tess.GetIndexCount() > 0;
			auto cp = [&](uint32_t k) { const uint32_t n = data * (uint32_t)points + k; return (float)(c.index ? cpOf(n) : n); };
			for (int k = 0; k < tess.GetPointCount() && tess.GetIndexCount(); k++) {
				const DOMAIN_POINT &d = tess.GetPoints()[k];
				if (c.bare)
					want.insert(Point(id, 0, 0, (int)lrintf(d.u * 65536), (int)lrintf(d.v * 65536), 0, 0, 0, 0));
				else
					want.insert(Point(id, inst + (uint32_t)c.base, (uint32_t)c.base, (int)lrintf(d.u * 65536), (int)lrintf(d.v * 65536), cp(0), cp((uint32_t)points - 1),
					                  (float)data + 1, (float)(inst + c.base) + 2));
			}
		}
	const uint32_t made = *(uint32_t *)n.contents;
	const Rec *rec = (const Rec *)recs.contents;
	bool thirds = true;
	for (uint32_t i = 0; i < made && i < Most; i++) {
		got.insert(Point(rec[i].patch, rec[i].inst, rec[i].base, (int)lrintf(rec[i].u * 65536), (int)lrintf(rec[i].v * 65536), rec[i].first, rec[i].last, rec[i].own, rec[i].each));
		thirds &= !c.tri || fabsf(rec[i].u + rec[i].v + rec[i].w - 1) < 1e-4f;
	}
	// (points that differ by 10 units of 1/65536 are the same: Apple's GPU places fractional ones more finely than the reference's 16 bits)
	auto in = [](const std::set<Point> &s, Point x) {
		std::get<3>(x) -= 10;
		for (auto at = s.lower_bound(x); at != s.end() && std::get<3>(*at) <= std::get<3>(x) + 20; ++at) {
			Point y = *at;
			if (abs(std::get<4>(y) - std::get<4>(x)) <= 10 && (std::get<3>(y) = std::get<3>(x), std::get<4>(y) = std::get<4>(x), y == x))
				return true;
		}
		return false;
	};
	size_t missing = 0, extra = 0;
	Point firstMissing, firstExtra;
	for (const Point &x : want)
		if (!in(got, x) && !missing++)
			firstMissing = x;
	for (const Point &x : got)
		if (!in(want, x) && !extra++)
			firstExtra = x;
	// the pixels: a drawn quad's cell covered once everywhere, a triangle's half of it
	int pixel = 0, turned = 0;
	const float (*px)[4] = (const float(*)[4])pixels.contents;
	for (int y = 0; y < Cell * Rows; y++)
		for (int x = 0; x < Cell * Columns; x++) {
			const int cell = y / Cell * Columns + x / Cell, u = x % Cell, v = y % Cell;
			const bool culled = c.cull != MTLCullModeNone && (c.cull == MTLCullModeBack) != c.counterClockwise;   // (clockwise with v up; here it goes down)
			const float expect = culled ? 0 : drawn[cell] * (!c.tri || u + v < Cell - 1), value = px[y * Cell * Columns + x][0];
			if (c.tri && u + v == Cell - 1)
				continue;   // (the long edge goes through the centres)
			pixel += value != expect;
			turned += value && px[y * Cell * Columns + x][1] != (c.counterClockwise ? value : 0);
		}
	const BOOL ok = !cb.error && !missing && !extra && !pixel && !turned && thirds;
	if (!ok || loud) {
		printf("%s %s%s: %zu points wanted, %zu made (%u vertices), %zu missing, %zu extra, %d pixels wrong, %d facing the other way%s%s\n", ok ? "ok  " : "FAIL", c.name, kHow[how],
		       want.size(), got.size(), made, missing, extra, pixel, turned, thirds ? "" : ", u + v + w not 1", cb.error ? cb.error.localizedDescription.UTF8String : "");
		auto show = [](const char *what, const Point &x) {
			printf("       %s: patch %u instance %u base %u at %.5f %.5f, points %g .. %g, own %g, each %g\n", what, std::get<0>(x), std::get<1>(x), std::get<2>(x),
			       std::get<3>(x) / 65536., std::get<4>(x) / 65536., std::get<5>(x), std::get<6>(x), std::get<7>(x), std::get<8>(x));
		};
		if (missing)
			show("missing", firstMissing);
		if (extra)
			show("extra", firstExtra);
	}
	return ok;
}

int main(int argc, char **argv)
{
	const char *only = nullptr;
	for (int i = 1; i < argc; i++)
		if (!strcmp(argv[i], "-v"))
			loud = 1;
		else
			only = argv[i];
	int wrong = 0, cases = 0;
	@autoreleasepool {
		dev = MTLCreateSystemDefaultDevice();
		queue = [dev newCommandQueue];
		NSError *e = nil;
		lib = [dev newLibraryWithSource:kSource options:nil error:&e];
		if (!lib)
			return printf("library: %s\n", e.localizedDescription.UTF8String), 2;
		std::vector<std::vector<float>> quads, tris;
		for (int i = 0; i < 16; i++) {
			const float a = 1 + i * .7f, b = 2.5f + (i * 5 % 7), d = 1 + (i * 3 % 11) * 1.3f;
			quads.push_back({ a, b, d, 3, b + .5f, a });
			tris.push_back({ a, b, d, b + .25f });
		}
		std::vector<Case> all;
		static const char *const names[2][4] = { { "quad pow2", "quad integer", "quad odd", "quad even" }, { "tri pow2", "tri integer", "tri odd", "tri even" } };
		for (int tri = 0; tri < 2; tri++)
			for (int m = 0; m < 4; m++) {
				Case c = { names[tri][m], tri == 1, (MTLTessellationPartitionMode)m, tri ? tris : quads };
				c.count = 16;
				all.push_back(c);
			}
		auto more = [&](const char *name, bool tri, auto change) {
			Case c = { name, tri, MTLTessellationPartitionModeInteger, tri ? tris : quads };
			c.count = 6;
			change(c);
			all.push_back(c);
		};
		more("quad factors 1", false, [&](Case &c) { c.factors = { { 1, 1, 1, 1, 1, 1 } }, c.count = 1; });
		more("tri factors 1", true, [&](Case &c) { c.factors = { { 1, 1, 1, 1 } }, c.count = 1; });
		more("quad factors 64", false, [&](Case &c) { c.factors = { { 64, 64, 64, 64, 64, 64 } }, c.count = 1; });
		more("quad inside 1, edges not", false, [&](Case &c) { c.factors = { { 4, 1, 2, 3, 1, 1 } }, c.count = 1; });
		more("quad culled", false, [&](Case &c) { c.factors = { { 2, 2, 2, 2, 2, 2 }, { 0, 2, 2, 2, 2, 2 }, { 2, 2, -1, 2, 2, 2 }, { 2, 2, 2, NAN, 2, 2 }, { 2, 2, 2, 2, 0, 2 }, { 3, 3, 3, 3, 3, 3 } }; });
		more("tri culled", true, [&](Case &c) { c.factors = { { 2, 2, 2, 2 }, { 0, 2, 2, 2 }, { 2, 2, -1, 2 }, { 2, NAN, 2, 2 }, { 2, 2, 2, 0 }, { 3, 3, 3, 3 } }; });
		more("all culled", false, [&](Case &c) { c.factors = { { 0, 0, 0, 0, 0, 0 } }, c.count = 1; });
		more("capped at 8", false, [&](Case &c) { c.most = 8; });
		more("scaled", false, [&](Case &c) { c.scale = 1.5f; });
		more("patch start", false, [&](Case &c) { c.start = 3; });
		more("patch indices", false, [&](Case &c) { c.patchIndex = true, c.start = 1; });
		more("16-bit control points", false, [&](Case &c) { c.index = 2, c.start = 2; });
		more("32-bit control points", true, [&](Case &c) { c.index = 4; });
		more("both indices", true, [&](Case &c) { c.index = 4, c.patchIndex = true, c.start = 1; });
		more("instances", false, [&](Case &c) { c.instances = 3, c.base = 2; });
		more("factors constant", false, [&](Case &c) { c.step = MTLTessellationFactorStepFunctionConstant; });
		more("factors by instance", false, [&](Case &c) { c.step = MTLTessellationFactorStepFunctionPerInstance, c.instances = 3, c.instanceStride = 12, c.count = 5; });
		more("factors by both", false, [&](Case &c) { c.step = MTLTessellationFactorStepFunctionPerPatchAndPerInstance, c.instances = 2, c.instanceStride = 60, c.count = 5; });
		more("factors by both, base", false, [&](Case &c) { c.step = MTLTessellationFactorStepFunctionPerPatchAndPerInstance, c.instances = 1, c.base = 1, c.instanceStride = 60, c.count = 5; });
		more("indirect", false, [&](Case &c) { c.indirect = true, c.start = 2, c.instances = 2, c.base = 1; });
		more("indirect, indexed", true, [&](Case &c) { c.indirect = true, c.index = 2, c.patchIndex = true, c.start = 1; });
		more("indirect, none", false, [&](Case &c) { c.indirect = true, c.count = 0; });
		more("counterclockwise", false, [&](Case &c) { c.counterClockwise = true; });
		more("counterclockwise tri", true, [&](Case &c) { c.counterClockwise = true; });
		more("back faces culled", true, [&](Case &c) { c.cull = MTLCullModeBack; });
		more("front faces culled", false, [&](Case &c) { c.cull = MTLCullModeFront; });
		more("factors in private memory", false, [&](Case &c) { c.privateFactors = true; });
		more("no control points", false, [&](Case &c) { c.bare = true; });
		for (const Case &c : all)
			if (!only || strstr(c.name, only))
				for (int how = Encoder; how <= Shader; how++)
					@autoreleasepool {
						if (how && (c.indirect || c.scale))   // (Metal has neither for commands)
							continue;
						cases++, wrong += !run(c, (How)how);
					}
		printf("tessellation-probe: %d of %d cases wrong on %s\n", wrong, cases, dev.name.UTF8String);
	}
	return wrong != 0;
}
