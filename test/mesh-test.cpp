// mesh-test: the arithmetic of mesh draws (tools/metal/native/RDNA4MeshGrid.h) against counting them out: every threadgroup every object
// asked for in one piece once, in order, found again by the search the kernel makes (tools/metal/m3/mesh.hpp), nothing past the arena.
#include "RDNA4MeshGrid.h"
#include <cstdio>
#include <cstdlib>
#include <vector>

static int gWrong;
#define CHECK(x) do { if (!(x)) { printf("mesh-test: line %d: %s\n", __LINE__, #x); gWrong++; } } while (0)

// The kernel's search, step for step as meshKernel() emits it.
static uint32_t objectOf(const std::vector<uint32_t> &grids, uint32_t objects, uint32_t search, uint32_t number)
{
	uint32_t at = 0, bit = search;
	do {
		const uint32_t next = at + bit < objects - 1 ? at + bit : objects - 1;
		at = grids[4 * next + 3] <= number ? next : at;
		bit >>= 1;
	} while (bit);
	return at;
}

static void shared(uint32_t objects, uint32_t side, uint64_t piece, unsigned seed)
{
	srand(seed);
	std::vector<uint32_t> grids(4 * objects);
	uint64_t want = 0;
	for (uint32_t i = 0; i < objects; i++) {
		for (int d = 0; d < 3; d++)
			grids[4 * i + d] = rand() % (side + 1);
		want += (uint64_t)grids[4 * i] * grids[4 * i + 1] * grids[4 * i + 2];
	}
	uint32_t bad;
	const uint64_t pieces = want / piece + 2, all = meshNumber((uint32_t(*)[4])grids.data(), objects, side * side * side, pieces * piece, &bad);
	CHECK(all == want && bad == UINT32_MAX);
	uint32_t object = 0, local = 0;
	uint64_t seen = 0;
	for (uint64_t k = 0; k < pieces; k++) {
		const RDNA4MeshPiece p = meshPieceOf(all, piece, k);
		CHECK(p.groups <= piece && p.first == seen);
		for (uint32_t raw = 0; raw < p.groups; raw++, seen++, local++) {
			while (local == (uint64_t)grids[4 * object] * grids[4 * object + 1] * grids[4 * object + 2])
				object++, local = 0;
			const uint32_t found = objectOf(grids, objects, meshSearch(objects), p.first + raw);
			if (found != object || p.first + raw - grids[4 * found + 3] != local) {
				CHECK(!"another object");
				return;
			}
		}
	}
	CHECK(seen == all);
}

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
	CHECK(meshSearch(1) == 0 && meshSearch(2) == 1 && meshSearch(3) == 2 && meshSearch(4) == 2 && meshSearch(5) == 4 && meshSearch(16384) == 8192);
	for (uint32_t objects = 1; objects < 70; objects++)
		shared(objects, 3, 1 + objects * 7 % 50, objects), shared(objects, 1, 3, objects);   // (many ask for none)
	shared(16384, 4, 6000, 1);
	uint32_t grids[3][4] = { { 2, 2, 2 }, { 9, 1, 1 }, { 1, 1, 1 } }, bad;
	CHECK(meshNumber(grids, 3, 8, 1000, &bad) == UINT64_MAX && bad == 1);
	CHECK(meshNumber(grids, 3, 9, 17, &bad) == UINT64_MAX && bad == UINT32_MAX);
	CHECK(meshNumber(grids, 3, 9, 18, &bad) == 18 && grids[2][3] == 17);
	grids[1][0] = grids[1][1] = ~0u;
	CHECK(meshNumber(grids, 3, UINT64_MAX, 1u << 25, &bad) == UINT64_MAX);
	printf("mesh-test: %s\n", gWrong ? "WRONG" : "ok");
	return gWrong != 0;
}
