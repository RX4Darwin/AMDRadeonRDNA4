// Compute grids of more than 65535 threadgroups in Y or Z, which the hardware's 16-bit group ids do not reach (foldGroups in
// RDNA4MTLDevice.mm, undone in the kernel by air2amdgpu.cpp), and ones just under: every thread must see its own position once.
// clang -fobjc-arc test/huge-grid-probe.m -framework Metal -framework Foundation -framework CoreGraphics
#import <Metal/Metal.h>

int main(void)
{
	@autoreleasepool {
		id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
		NSError *why = nil;
		id<MTLLibrary> lib = [dev newLibraryWithSource:
			@"#include <metal_stdlib>\nusing namespace metal;\nkernel void at(device atomic_uint *v [[buffer(0)]], uint3 p [[thread_position_in_grid]], uint3 g [[threadgroup_position_in_grid]],\n"
			 "uint3 n [[threads_per_grid]], uint3 s [[dispatch_threads_per_threadgroup]], uint3 c [[threadgroups_per_grid]]) {\n"
			 "bool ok = all(g == p / s) && all(c == (n + s - 1) / s);\n"
			 "atomic_fetch_add_explicit(&v[p.x + n.x * (p.y + n.y * p.z)], ok ? 1 : 1000, memory_order_relaxed); }" options:nil error:&why];
		if (!lib)
			return NSLog(@"%@", why), 2;
		id<MTLComputePipelineState> at = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"at"] error:&why];
		if (!at)
			return NSLog(@"%@", why), 2;
		const MTLSize cases[][2] = { { { 7, 65535, 3 }, { 7, 1, 1 } }, { { 7, 65536, 3 }, { 7, 1, 1 } }, { { 5, 524281, 1 }, { 4, 1, 1 } },
			{ { 3, 2, 70001 }, { 2, 2, 1 } }, { { 1, 131072, 2 }, { 1, 2, 1 } }, { { 1, 200000, 1 }, { 1, 7, 1 } }, { { 1000, 100, 10 }, { 64, 4, 1 } } };
		int bad = 0;
		for (size_t i = 0; i < sizeof cases / sizeof *cases; i++) {
			const MTLSize n = cases[i][0], total = MTLSizeMake(n.width * n.height * n.depth, 1, 1);
			id<MTLBuffer> v = [dev newBufferWithLength:total.width * 4 options:0];
			id<MTLCommandBuffer> cb = [[dev newCommandQueue] commandBuffer];
			id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
			[e setComputePipelineState:at], [e setBuffer:v offset:0 atIndex:0];
			[e dispatchThreads:n threadsPerThreadgroup:cases[i][1]], [e endEncoding];
			[cb commit], [cb waitUntilCompleted];
			size_t wrong = 0;
			for (size_t k = 0; k < total.width; k++)
				wrong += ((uint32_t *)v.contents)[k] != 1;
			bad += wrong != 0;
			printf("%lu x %lu x %lu: %zu of %lu threads wrong\n", n.width, n.height, n.depth, wrong, total.width);
		}
		printf("huge-grid: %d of %zu grids wrong\n", bad, sizeof cases / sizeof *cases);
		return bad != 0;
	}
}
