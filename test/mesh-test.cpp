// mesh-test: the arithmetic of mesh draws (src/gpubundle/driver/RDNA4MeshGrid.h) against counting them out: products
// that do not fit 32 bits, nothing past the arena. (Object threadgroups' grids, numbered on the card: test/mesh-shader-probe.m.)
#include "RDNA4MeshGrid.h"
#include <cstdio>
#include <initializer_list>

static int gWrong;
#define CHECK(x) do { if (!(x)) { printf("mesh-test: line %d: %s\n", __LINE__, #x); gWrong++; } } while (0)

int main()
{
	const uint32_t none[3] = { 5, 0, 7 }, small[3] = { 3, 5, 7 }, wide[3] = { 1u << 16, 1u << 15, 1 }, all[3] = { ~0u, ~0u, ~0u }, tall[3] = { 1, 1, ~0u };
	CHECK(meshProduct(none) == 0 && meshProduct(small) == 105 && meshProduct(wide) == UINT64_MAX && meshProduct(all) == UINT64_MAX && meshProduct(tall) == ~0u);
	// every mesh Metal allows: a piece fits the arena, one draw and a dispatch's 32-bit grid of 1024 threads a threadgroup
	for (uint32_t stride = 64; stride <= 512 * 1024; stride += 64)
		for (uint32_t vertices : { 1u, 2u, 3u, 378u, 1536u }) {
			const uint64_t n = meshPiece(stride, vertices);
			CHECK(n >= 1 && n * stride <= kMeshArena && n * vertices <= kMeshVertices && n * 1024 <= UINT32_MAX);
		}
	printf("mesh-test: %s\n", gWrong ? "WRONG" : "ok");
	return gWrong != 0;
}
