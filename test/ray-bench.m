// How many rays a second a kernel traces: against a hilly grid of triangles and a cloud of small ones, camera rays (alike) and random ones,
// the nearest hit and any hit; the build's time, and a sum over the hits to compare drivers by. Offscreen.
//   clang -arch x86_64 -arch arm64 -mmacosx-version-min=14.0 -fobjc-arc -w -framework Metal -framework Foundation -framework CoreGraphics test/ray-bench.m -o ray-bench
#import <Metal/Metal.h>
#include <time.h>

static NSString *const kSource = @"#include <metal_stdlib>\n#include <metal_raytracing>\nusing namespace metal; using namespace metal::raytracing;\n"
	"static float rnd(thread uint &s) { s ^= s << 13; s ^= s >> 17; s ^= s << 5; return float(s >> 8) / 16777216.0; }\n"
	"kernel void trace(primitive_acceleration_structure as [[buffer(0)]], constant uint2 &how [[buffer(1)]], device atomic_uint *sums [[buffer(2)]], uint2 g [[thread_position_in_grid]]) {\n"
	"	uint s = (g.y * 2048 + g.x) * 2654435761u | 1; rnd(s); rnd(s); ray r; r.min_distance = 0; r.max_distance = 100;\n"
	"	if (how.x) { r.origin = float3(rnd(s), rnd(s), rnd(s)) * 2 - 1; r.direction = normalize(float3(rnd(s), rnd(s), rnd(s)) * 2 - 1 + 1e-4); }\n"
	"	else { r.origin = float3(0, 1.5, -2.5); r.direction = normalize(float3((float2(g) + 0.5) / 1024 - 1, 1) * float3(0.6, -0.6, 1) + float3(0, -0.6, 0)); }\n"
	"	intersector<triangle_data> i; i.accept_any_intersection(how.y); auto h = i.intersect(r, as);\n"
	"	if (h.type != intersection_type::none) { atomic_fetch_add_explicit(&sums[0], 1, memory_order_relaxed); if (!how.y) atomic_fetch_add_explicit(&sums[1], uint(h.distance * 1000), memory_order_relaxed); } }\n";

int main(void)
{
	@autoreleasepool {
		id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
		id<MTLCommandQueue> queue = [dev newCommandQueue];
		NSError *err = nil;
		id<MTLComputePipelineState> ps = [dev newComputePipelineStateWithFunction:[[dev newLibraryWithSource:kSource options:nil error:&err] newFunctionWithName:@"trace"] error:&err];
		if (!ps)
			return printf("%s\n", err.localizedDescription.UTF8String), 1;
		srand48(3);
		for (int scene = 0; scene < 2; scene++) {
			enum { N = 256 };
			const NSUInteger count = 2 * N * N;
			id<MTLBuffer> vb = [dev newBufferWithLength:count * 36 options:0];
			float (*v)[3] = vb.contents;
			for (int i = 0; i < N * N; i++)
				for (int t = 0; t < 2; t++)
					for (int k = 0; k < 3; k++, v++)
						if (scene) {
							static float c[3];
							for (int a = 0; a < 3; a++)
								c[a] = k ? c[a] : drand48() * 2 - 1, (*v)[a] = c[a] + (drand48() - 0.5) * 0.04;
						} else {
							const float x = (i % N + (k == 1 || (t && k == 2) ? 1 : 0)) * 2.0f / N - 1, z = (i / N + (t ? k != 0 : k == 2)) * 2.0f / N - 1;
							(*v)[0] = x, (*v)[1] = 0.2f * sinf(9 * x) * cosf(7 * z), (*v)[2] = z;
						}
			MTLAccelerationStructureTriangleGeometryDescriptor *g = [MTLAccelerationStructureTriangleGeometryDescriptor descriptor];
			g.vertexBuffer = vb, g.vertexStride = 12, g.triangleCount = count;
			MTLPrimitiveAccelerationStructureDescriptor *d = [MTLPrimitiveAccelerationStructureDescriptor descriptor];
			d.geometryDescriptors = @[ g ];
			const MTLAccelerationStructureSizes z = [dev accelerationStructureSizesWithDescriptor:d];
			id<MTLAccelerationStructure> as = [dev newAccelerationStructureWithSize:z.accelerationStructureSize];
			id<MTLCommandBuffer> cb = [queue commandBuffer];
			id<MTLAccelerationStructureCommandEncoder> b = [cb accelerationStructureCommandEncoder];
			const uint64_t from = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
			[b buildAccelerationStructure:as descriptor:d scratchBuffer:[dev newBufferWithLength:MAX(z.buildScratchBufferSize, 16) options:MTLResourceStorageModePrivate] scratchBufferOffset:0];
			[b endEncoding];
			[cb commit];
			[cb waitUntilCompleted];
			printf("%s, %lu triangles: %.1f MB, built in %.1f ms\n", scene ? "cloud" : "hills", (unsigned long)count, z.accelerationStructureSize / 1e6, (clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - from) / 1e6);
			for (uint32_t how = 0; how < 4; how++) {
				const uint32_t h[2] = { how & 1, how >> 1 };
				id<MTLBuffer> sums = [dev newBufferWithLength:8 options:0];
				double best = 1e9;
				for (int run = 0; run < 6; run++) {
					memset(sums.contents, 0, 8);
					id<MTLCommandBuffer> c = [queue commandBuffer];
					id<MTLComputeCommandEncoder> e = [c computeCommandEncoder];
					[e setComputePipelineState:ps];
					[e setAccelerationStructure:as atBufferIndex:0];
					[e setBytes:h length:8 atIndex:1];
					[e setBuffer:sums offset:0 atIndex:2];
					[e dispatchThreads:MTLSizeMake(2048, 2048, 1) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
					[e endEncoding];
					[c commit];
					[c waitUntilCompleted];
					best = MIN(best, c.GPUEndTime - c.GPUStartTime);
				}
				const uint32_t *s = sums.contents;
				printf("  %s rays, %s hit: %6.0f million rays/s, %u hit, sum %u\n", h[0] ? "random" : "camera", h[1] ? "any" : "nearest", 2048 * 2048 / best / 1e6, s[0], s[1]);
			}
		}
	}
}
