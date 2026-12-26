// RDNA4MeshGrid.h: the arithmetic of mesh draws (RDNA4Mesh.hpp), apart from Metal so that test/mesh-test.cpp can check it: a grid's
// threadgroups in pieces that fit the arena and one draw. (What object threadgroups ask for is counted by the card: rdna4.metal.)
#pragma once
#include <stdint.h>

enum : uint64_t {
	kMeshArena = 64 << 20,         // bytes of records (and, apart, of payloads) a piece
	kMeshVertices = 1 << 24,       // the vertices of one draw (draw:pipeline:target:beside: refuses more)
	kMeshGroups = 1 << 20,         // the threadgroups of one dispatch: times 1024 threads, a grid within 32 bits
};

// What the kernels read (src/gpubundle/helpers/air2amdgpu/mesh.hpp, MeshInfo)
struct RDNA4MeshInfo {
	uint64_t records, payloads, table;
	uint32_t first, objects, groups[3], search, threads[3], payloadStride, view, views;   // view: of a vertex amplified draw's `views`
};
static_assert(sizeof(RDNA4MeshInfo) == 72, "MeshInfo's layout");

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
