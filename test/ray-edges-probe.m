// ray-edges-probe: rays at the edge of being valid, a query stepped before its first reset, and a compacted structure refitted. A triangle in
// the plane z = 1, met at distance 1; what is expected is what Apple's M5 answers. Offscreen.
//   clang -arch x86_64 -mmacosx-version-min=14.0 -fobjc-arc -framework Metal -framework Foundation -framework CoreGraphics test/ray-edges-probe.m -o ray-edges-probe
#import <Metal/Metal.h>
#include <math.h>
#include <stdio.h>

static NSString *const kSource = @"#include <metal_stdlib>\nusing namespace metal; using namespace raytracing;\n"
"struct R { packed_float3 o, d; float a, b; };\n"
"kernel void k(device const R *r [[buffer(0)]], device float3 *out [[buffer(1)]], primitive_acceleration_structure s [[buffer(2)]], uint i [[thread_position_in_grid]]) {\n"
"  ray q(float3(r[i].o), float3(r[i].d), r[i].a, r[i].b); intersector<triangle_data> x; auto h = x.intersect(q, s);\n"
"  intersection_query<triangle_data> y(q, s), z; while (y.next()) y.commit_triangle_intersection();\n"
"  bool early = z.next(); z.reset(q, s); while (z.next()) z.commit_triangle_intersection();\n"
"  out[i] = float3(h.type == intersection_type::none ? -1 : h.distance, y.get_committed_intersection_type() == intersection_type::none ? -1 : y.get_committed_distance(),\n"
"                  early ? -2 : z.get_committed_intersection_type() == intersection_type::none ? -1 : z.get_committed_distance()); }";

static int gCases, gWrong;
static void expect(const char *what, float got, float want)
{
	gCases++;
	if (!(got == want) && ++gWrong)
		printf("  %s: %g, not %g\n", what, got, want);
}

int main(void)
{
	@autoreleasepool {
		id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
		NSError *e = nil;
		id<MTLLibrary> lib = [dev newLibraryWithSource:kSource options:nil error:&e];
		id<MTLComputePipelineState> ps = lib ? [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"k"] error:&e] : nil;
		if (!ps) {
			printf("no pipeline: %s\n", e.localizedDescription.UTF8String);
			return 1;
		}
		const float inf = INFINITY;
		const struct { const char *name; float ray[8], want; } rays[] = {
			{ "a plain ray", { 0, 0, 0, 0, 0, 1, 0, inf }, 1 },
			{ "a tiny direction", { 0, 0, 0, 0, 0, 0x1p-100f, 0, inf }, 0x1p100f },
			{ "tmin -0", { 0, 0, 0, 0, 0, 1, -0.f, 5 }, 1 },
			{ "no length, at the triangle", { 0, 0, 0, 0, 0, 1, 1, 1 }, -1 },
			{ "tmin at the triangle", { 0, 0, 0, 0, 0, 1, 1, 2 }, -1 },
			{ "tmax at the triangle", { 0, 0, 0, 0, 0, 1, 0, 1 }, -1 },
			{ "tmin -1", { 0, 0, 0, 0, 0, 1, -1, 5 }, -1 },
			{ "tmin NaN", { 0, 0, 0, 0, 0, 1, NAN, 5 }, -1 },
			{ "tmax NaN", { 0, 0, 0, 0, 0, 1, 0, NAN }, -1 },
			{ "tmin over tmax", { 0, 0, 0, 0, 0, 1, 2, .5f }, -1 },
			{ "no direction", { 0, 0, 1, 0, 0, 0, 0, 5 }, -1 },
			{ "an infinite direction", { 0, 0, 0, 0, 0, inf, 0, 5 }, -1 },
			{ "NaN in the origin", { NAN, 0, 0, 0, 0, 1, 0, 5 }, -1 },
			{ "NaN in the direction", { 0, 0, 0, NAN, 0, 1, 0, 5 }, -1 },
			{ "an infinite origin", { 0, 0, -inf, 0, 0, 1, 0, inf }, -1 },
		};
		enum { kRays = sizeof rays / sizeof *rays, kMany = 40 };
		float in[kRays][8];
		for (int i = 0; i < kRays; i++)
			memcpy(in[i], rays[i].ray, sizeof in[i]);

		// kMany triangles, all but the first far from the rays: first all in one place, a tree of few nodes, then refitted to lie apart
		id<MTLBuffer> vb = [dev newBufferWithLength:36 * kMany options:MTLResourceStorageModeShared];
		float (*v)[9] = vb.contents;
		for (int i = 0; i < kMany; i++)
			memcpy(v[i], (float[9]){ -5, -5, i ? 900 : 1, 5, -5, i ? 900 : 1, 0, 5, i ? 900 : 1 }, 36);
		MTLAccelerationStructureTriangleGeometryDescriptor *g = [MTLAccelerationStructureTriangleGeometryDescriptor descriptor];
		g.vertexBuffer = vb, g.vertexStride = 12, g.triangleCount = kMany, g.opaque = YES;
		MTLPrimitiveAccelerationStructureDescriptor *d = [MTLPrimitiveAccelerationStructureDescriptor descriptor];
		d.geometryDescriptors = @[ g ], d.usage = MTLAccelerationStructureUsageRefit;
		const MTLAccelerationStructureSizes z = [dev accelerationStructureSizesWithDescriptor:d];
		id<MTLAccelerationStructure> built = [dev newAccelerationStructureWithSize:z.accelerationStructureSize];
		id<MTLBuffer> scratch = [dev newBufferWithLength:MAX(MAX(z.buildScratchBufferSize, z.refitScratchBufferSize), 16) options:MTLResourceStorageModePrivate];
		id<MTLBuffer> size = [dev newBufferWithLength:4 options:MTLResourceStorageModeShared], out = [dev newBufferWithLength:16 * kRays options:MTLResourceStorageModeShared];
		id<MTLCommandQueue> queue = [dev newCommandQueue];
		id<MTLCommandBuffer> cb = [queue commandBuffer];
		id<MTLAccelerationStructureCommandEncoder> b = [cb accelerationStructureCommandEncoder];
		[b buildAccelerationStructure:built descriptor:d scratchBuffer:scratch scratchBufferOffset:0];
		[b writeCompactedAccelerationStructureSize:built toBuffer:size offset:0];
		[b endEncoding];
		[cb commit];
		[cb waitUntilCompleted];
		id<MTLAccelerationStructure> small = [dev newAccelerationStructureWithSize:MAX(*(uint32_t *)size.contents, 16)];
		for (int i = 1; i < kMany; i++)
			for (int k = 0; k < 9; k += 3)
				v[i][k] += 100 * i;

		for (int refitted = 0; refitted < 2; refitted++) {
			cb = [queue commandBuffer];
			if (refitted) {
				b = [cb accelerationStructureCommandEncoder];
				[b copyAndCompactAccelerationStructure:built toAccelerationStructure:small];
				[b refitAccelerationStructure:small descriptor:d destination:nil scratchBuffer:scratch scratchBufferOffset:0];
				[b endEncoding];
			}
			id<MTLComputeCommandEncoder> c = [cb computeCommandEncoder];
			[c setComputePipelineState:ps];
			[c setBytes:in length:sizeof in atIndex:0];
			[c setBuffer:out offset:0 atIndex:1];
			[c setAccelerationStructure:refitted ? small : built atBufferIndex:2];
			[c dispatchThreads:MTLSizeMake(kRays, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
			[c endEncoding];
			[cb commit];
			[cb waitUntilCompleted];
			if (cb.error)
				printf("  %s\n", cb.error.localizedDescription.UTF8String);
			expect(refitted ? "a compacted structure refitted: errors" : "errors", cb.error != nil, 0);
			for (int i = 0; i < kRays; i++)
				for (int way = 0; way < 3; way++)
					expect([NSString stringWithFormat:@"%s, %s%s", rays[i].name, (const char *[]){ "intersect", "a query", "a query stepped before its reset" }[way], refitted ? ", refitted" : ""].UTF8String,
					       ((const float *)out.contents)[4 * i + way], rays[i].want);
		}
		printf("ray-edges-probe: %d of %d cases wrong on %s\n", gWrong, gCases, dev.name.UTF8String);
		return gWrong != 0;
	}
}
