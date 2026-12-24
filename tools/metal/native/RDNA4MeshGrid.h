// RDNA4MeshGrid.h: the arithmetic of mesh draws (RDNA4Mesh.hpp), apart from Metal so that test/mesh-test.cpp can check it: a grid's
// threadgroups in pieces that fit the arena and one draw, and the grids object threadgroups asked for, numbered on and shared out.
#pragma once
#include <stdint.h>

enum : uint64_t {
	kMeshArena = 64 << 20,         // bytes of records (and, apart, of payloads) a piece
	kMeshVertices = 1 << 24,       // the vertices of one draw (draw:pipeline:target:beside: refuses more)
	kMeshGroups = 1 << 20,         // the threadgroups of one dispatch: times 1024 threads, a grid within 32 bits
};

// What the kernels read (tools/metal/m3/mesh.hpp, MeshInfo)
struct RDNA4MeshInfo {
	uint64_t records, payloads, table;
	uint32_t first, objects, groups[3], search, threads[3], payloadStride;
};
static_assert(sizeof(RDNA4MeshInfo) == 64, "MeshInfo's layout");

struct RDNA4MeshPiece { uint32_t first, groups; };

// The threadgroups of a grid; UINT64_MAX: too many for anything here
static inline uint64_t meshProduct(const uint32_t g[3])
{
	const uint64_t xy = (uint64_t)g[0] * g[1];
	return !xy || !g[2] ? 0 : xy >> 31 ? UINT64_MAX : xy * g[2];
}

// The threadgroups of a piece, for records of `stride` bytes and `vertices` drawn of each
static inline uint64_t meshPiece(uint32_t stride, uint32_t vertices)
{
	const uint64_t fit = kMeshArena / stride, drawn = kMeshVertices / vertices, least = fit < drawn ? fit : drawn;
	return least < kMeshGroups ? least : kMeshGroups;
}

// Info.search: the highest power of two below `objects`, where the kernel's search for a threadgroup's object starts
static inline uint32_t meshSearch(uint32_t objects) { return objects > 1 ? 1u << (31 - __builtin_clz(objects - 1)) : 0; }

// {x, y, z, -} as `objects` object threadgroups asked for: each one's first threadgroup's number into its fourth word. The threadgroups of
// all of them; UINT64_MAX when there are more than `room`, or *bad (its number) when one asked for more than `most`.
static inline uint64_t meshNumber(uint32_t (*grids)[4], uint32_t objects, uint64_t most, uint64_t room, uint32_t *bad)
{
	uint64_t all = 0;
	*bad = UINT32_MAX;
	for (uint32_t i = 0; i < objects; i++) {
		const uint64_t n = meshProduct(grids[i]);
		if (n > most) {
			*bad = i;
			return UINT64_MAX;
		}
		if (n > room - all)
			return UINT64_MAX;
		grids[i][3] = (uint32_t)all;
		all += n;
	}
	return all;
}

static inline RDNA4MeshPiece meshPieceOf(uint64_t all, uint64_t piece, uint64_t k)
{
	const uint64_t first = k * piece < all ? k * piece : all, left = all - first;
	return { (uint32_t)first, (uint32_t)(left < piece ? left : piece) };
}
