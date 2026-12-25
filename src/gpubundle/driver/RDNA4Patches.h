// Tessellation: the patches of a drawPatches cut into triangles by the CPU, as the card's vertex stage reads them (src/kext/include/rdna4mtlc.h,
// RDNA4_MTLC_TABLE_PATCHES), with Microsoft's reference tessellator from Mesa, whose points are Metal's (test/tessellation-probe.mm, on an M5).
// ponytail: the CPU waits for the factors a kernel wrote and cuts every patch again each draw; a kernel on the card if a game's frames show it
#pragma once
#include <math.h>
#include <string.h>
#include <array>
#include <map>
#include <vector>
#include "rdna4mtlc.h"
#include "tessellator/tessellator.hpp"

namespace patches {

// What a pipeline says of its patches (corners 0: it has none)
struct Kind {
	uint32_t corners, points;   // 3 or 4; its control points
	uint32_t partition, step;   // MTLTessellationPartitionMode, MTLTessellationFactorStepFunction
	uint32_t indexBytes;        // of a control point's index: 0, 2, 4
	float most;                 // maxTessellationFactor
	bool scaled, counterClockwise;
	uint32_t factors() const { return corners == 4 ? 6 : 4; }   // halves a patch: the edges', the inside's
	bool perInstance() const { return step >= 2; }
	bool perPatch() const { return step == 1 || step == 3; }
};

struct Made {
	std::vector<uint32_t> indices;          // patch << RDNA4_MTLC_PATCH_POINT_BITS | point
	std::vector<float> points;              // u, v
	std::vector<std::array<uint32_t, 4>> records;
};

struct Cutter {
	const Kind kind;
	const float scale;
	Made made;
	Cutter(const Kind &k, float s) : kind(k), scale(k.scaled ? s : 1)
	{
		static const PIPE_TESSELLATOR_PARTITIONING modes[] = { PIPE_TESSELLATOR_PARTITIONING_POW2, PIPE_TESSELLATOR_PARTITIONING_INTEGER,
			                                                   PIPE_TESSELLATOR_PARTITIONING_FRACTIONAL_ODD, PIPE_TESSELLATOR_PARTITIONING_FRACTIONAL_EVEN };
		// (the reference's winding is meant with v down, Metal's with v up)
		tess.Init(modes[k.partition & 3], k.counterClockwise ? PIPE_TESSELLATOR_OUTPUT_TRIANGLE_CW : PIPE_TESSELLATOR_OUTPUT_TRIANGLE_CCW);
	}
	// One more patch: its factors, its patch_id, its instance less the draw's base. False: more patches than a draw's
	// vertices can name, or more than 256 MB of indices.
	bool add(const __fp16 *halves, uint32_t id, uint32_t instance)
	{
		std::array<float, 6> f = {};
		for (uint32_t k = 0; k < kind.factors(); k++) {
			f[k] = (float)halves[k] * scale;
			f[k] = f[k] > kind.most ? kind.most : f[k];
			if (!kind.partition && f[k] > 1)   // powers of two: rounded up, which the reference leaves to its caller
				f[k] = exp2f(ceilf(log2f(f[k])));
			if (!(f[k] > 0))   // (NaN too, which no key can be)
				f[k] = 0;
		}
		Shape &s = shapes[f];
		if (!s.known) {
			if (kind.corners == 4)
				tess.TessellateQuadDomain(f[0], f[1], f[2], f[3], f[4], f[5]);
			else
				tess.TessellateTriDomain(f[0], f[1], f[2], f[3]);
			s.known = true, s.first = (uint32_t)(made.points.size() / 2);
			s.indices.assign(tess.GetIndices(), tess.GetIndices() + tess.GetIndexCount());
			for (int n = 0; n < tess.GetPointCount() && !s.indices.empty(); n++)
				made.points.push_back(tess.GetPoints()[n].u), made.points.push_back(tess.GetPoints()[n].v);
		}
		if (s.indices.empty())   // (an edge's factor 0: culled)
			return true;
		const uint32_t slot = (uint32_t)made.records.size();
		if (slot >> (32 - RDNA4_MTLC_PATCH_POINT_BITS) || made.indices.size() + s.indices.size() > (64u << 20))
			return false;
		made.records.push_back({ s.first, id, instance, 0 });
		for (int n : s.indices)
			made.indices.push_back(slot << RDNA4_MTLC_PATCH_POINT_BITS | (uint32_t)n);
		return true;
	}

private:
	struct Shape {
		bool known = false;
		uint32_t first = 0;
		std::vector<int> indices;
	};
	std::map<std::array<float, 6>, Shape> shapes;   // patches of the same factors share their points
	CHWTessellator tess;
};

}   // namespace patches
