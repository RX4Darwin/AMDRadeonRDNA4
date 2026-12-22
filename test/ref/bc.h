// The block-compressed formats decoded on the CPU: what test/bc-texture-probe.mm holds the card's own decoding against. (The Metal driver's
// decoder until 2026-12-22, when its BC textures became the card's to sample.)
#pragma once
#include <stdint.h>
#include <string.h>
#include "bc7.h"

// One BC4 channel block (8 bytes: two end points, 3-bit indices; BC3's alpha block too) as its 16 values, row by row.
static inline void rdna4BcChannel(const uint8_t *b, uint8_t out[16])
{
	uint8_t v[8] = { b[0], b[1] };
	for (int k = 2; k < 8; k++)
		v[k] = b[0] > b[1] ? (uint8_t)(((8 - k) * b[0] + (k - 1) * b[1] + 3) / 7)
		       : k < 6 ? (uint8_t)(((6 - k) * b[0] + (k - 1) * b[1] + 2) / 5) : k == 6 ? 0 : 255;
	uint64_t bits = 0;
	for (int k = 0; k < 6; k++)
		bits |= (uint64_t)b[2 + k] << (8 * k);
	for (int i = 0; i < 16; i++)
		out[i] = v[bits >> (3 * i) & 7];
}

// BC4 (8 bytes) as (r, 0, 0, 1), BC5 (16: red's block, then green's) as (r, g, 0, 1): Metal samples them so.
static inline void rdna4Bc45Block(const uint8_t *b, bool two, uint8_t out[16][4])
{
	uint8_t r[16], g[16] = {};
	rdna4BcChannel(b, r);
	if (two)
		rdna4BcChannel(b + 8, g);
	for (int i = 0; i < 16; i++)
		out[i][0] = r[i], out[i][1] = g[i], out[i][2] = 0, out[i][3] = 255;
}

// A BC1 colour block's 4x4 texels as RGBA8 (`fourColour`: BC2's and BC3's, never the 3-colour mode with transparent black).
static void bcColour(const uint8_t *b, bool fourColour, uint8_t out[16][4])
{
	const uint32_t c0 = b[0] | b[1] << 8, c1 = b[2] | b[3] << 8;
	uint8_t pal[4][4];
	for (int k = 0; k < 2; k++) {
		const uint32_t c = k ? c1 : c0;
		pal[k][0] = (uint8_t)((c >> 11) * 255 / 31), pal[k][1] = (uint8_t)((c >> 5 & 63) * 255 / 63), pal[k][2] = (uint8_t)((c & 31) * 255 / 31);
		pal[k][3] = 255;
	}
	for (int ch = 0; ch < 3; ch++) {
		if (fourColour || c0 > c1) {
			pal[2][ch] = (uint8_t)((2 * pal[0][ch] + pal[1][ch] + 1) / 3);
			pal[3][ch] = (uint8_t)((pal[0][ch] + 2 * pal[1][ch] + 1) / 3);
		} else {
			pal[2][ch] = (uint8_t)((pal[0][ch] + pal[1][ch] + 1) / 2);
			pal[3][ch] = 0;
		}
	}
	pal[2][3] = 255, pal[3][3] = fourColour || c0 > c1 ? 255 : 0;
	const uint32_t idx = b[4] | b[5] << 8 | b[6] << 16 | (uint32_t)b[7] << 24;
	for (int i = 0; i < 16; i++)
		memcpy(out[i], pal[idx >> (2 * i) & 3], 4);
}

// One block (`bytes` 8: BC1, 16: BC2 if `explicitAlpha`, else BC3) as 4x4 RGBA8 texels, row by row.
static void bcBlock(const uint8_t *b, uint32_t bytes, bool explicitAlpha, uint8_t out[16][4])
{
	if (bytes == 8) {
		bcColour(b, false, out);
		return;
	}
	bcColour(b + 8, true, out);
	if (explicitAlpha) {   // BC2: 4 bits a texel
		for (int i = 0; i < 16; i++)
			out[i][3] = (uint8_t)((b[i / 2] >> (4 * (i & 1)) & 15) * 17);
		return;
	}
	uint8_t a[8] = { b[0], b[1] };   // BC3: two end points, 3-bit indices
	for (int k = 2; k < 8; k++)
		a[k] = b[0] > b[1] ? (uint8_t)(((8 - k) * b[0] + (k - 1) * b[1] + 3) / 7)
		       : k < 6 ? (uint8_t)(((6 - k) * b[0] + (k - 1) * b[1] + 2) / 5) : k == 6 ? 0 : 255;
	uint64_t bits = 0;
	for (int k = 0; k < 6; k++)
		bits |= (uint64_t)b[2 + k] << (8 * k);
	for (int i = 0; i < 16; i++)
		out[i][3] = a[bits >> (3 * i) & 7];
}

// One block of BC format `f` (its MTLPixelFormat: BC1-3, BC4 and BC5 unorm, BC7) as 4x4 RGBA8 texels, row by row.
static inline void bcDecode(unsigned f, const uint8_t *b, uint8_t out[16][4])
{
	switch (f) {
	case 140: case 142: rdna4Bc45Block(b, f == 142, out); return;
	case 152: case 153: rdna4Bc7Block(b, out); return;
	default: bcBlock(b, f <= 131 ? 8 : 16, f == 132 || f == 133, out); return;
	}
}
