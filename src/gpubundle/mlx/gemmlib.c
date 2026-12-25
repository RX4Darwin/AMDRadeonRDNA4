/*
 * gemmlib.c
 * AMDRadeonRDNA4
 *
 * Matrix multiplies on gfx12's matrix units, for the kernels that air2amdgpu.cpp knows by name (knownGemm): MLX's steel_gemm_fused_* of
 * half and bfloat. Compiled to gfx1201 bitcode by src/gpubundle/helpers/air2amdgpu/build.sh (gemmlib.h) and linked in like rtlib.c; plain C, no libraries.
 *
 * MLX's kernel has each group of 4 waves compute a 64x64 block of D, 16 of depth at a time through threadgroup memory, two barriers a
 * step. Translated as it is, it reaches a fifth of what the card can do. Here one group in four computes a 128x128 block (the others end
 * at once), each wave 64x64 of it, 32 of depth a step, and fetches a step while it multiplies the one before. 4096^3 on an RX 9070 XT:
 * 28 -> 130 TFLOP/s, all of it in the card's memory (2026-12-23).
 *
 * The matrix units' layout (RDNA4 ISA 7.12.2, a wave of 32), as used here: lane l holds as 8 16-bit values row l % 16 of A, or column
 * l % 16 of B, at depths (l / 16) * 8 + 0..7, and as 8 floats rows (l / 16) * 8 + 0..7 of column l % 16 of D. (The depths in another
 * order than the ISA's, the same for A and B, which the sum does not see.)
 */

typedef unsigned short ushort;
typedef unsigned int uint;
typedef unsigned long ulong_t;
typedef short short8 __attribute__((ext_vector_type(8)));
typedef _Float16 half8 __attribute__((ext_vector_type(8)));
typedef float float8 __attribute__((ext_vector_type(8)));
#define GLOBAL __attribute__((address_space(1)))
#define LDS __attribute__((address_space(3)))
typedef struct { short8 v; } __attribute__((packed, aligned(2))) anywhere8;   // eight values at any even address

// MLX's GEMMParams and GEMMAddMMParams (steel/gemm/params.h)
typedef struct {
	int M, N, K, lda, ldb, ldd, tilesN, tilesM;
	long strideA, strideB, strideD;
	int swizzleLog, kIterations, batchNdim;
} Params;
typedef struct {
	int ldc, fdc;
	long strideC;
	float alpha, beta;
} AddParams;

#define INLINE static inline __attribute__((always_inline))
#define UNROLL _Pragma("clang loop unroll(full)")   // (the sums and tiles in registers, not in an array of scratch memory)
#define BARRIER() do { __builtin_amdgcn_fence(__ATOMIC_RELEASE, "workgroup"); __builtin_amdgcn_s_barrier(); __builtin_amdgcn_fence(__ATOMIC_ACQUIRE, "workgroup"); } while (0)

enum { kDepth = 32, kPitch = 40 };   // depth of a step; values from one row of a step's slice to the next in LDS (80 bytes)

INLINE uint least(uint a, uint b) { return a < b ? a : b; }

INLINE float8 multiply(short8 a, short8 b, float8 c, int bf16)
{
	return bf16 ? __builtin_amdgcn_wmma_f32_16x16x16_bf16_w32_gfx12(a, b, c)
	            : __builtin_amdgcn_wmma_f32_16x16x16_f16_w32_gfx12(__builtin_bit_cast(half8, a), __builtin_bit_cast(half8, b), c);
}

// The lane's part of a 16x16 tile in the units' layout: lines first + line .. + 15 (rows of A, columns of B) at depths k + d .. + 15 of a
// matrix of `lines` x `depth`. `across`: the matrix has a depth a row (A transposed, B not), else a line a row. Past its ends: zeros.
// `first` and k are the same in the whole wave: a scalar base, and one 32-bit offset a lane.
INLINE short8 tile(GLOBAL const short *m, uint pitch, uint first, uint line, uint k, uint d, uint lines, uint depth, uint lane, int across, int inside)
{
	const uint l = line + lane % 16u, half = (lane / 16u) * 8u;
	short8 r = 0;

	if (inside) {
		GLOBAL const char *base = (GLOBAL const char *)(across ? m + (ulong_t)k * pitch + first : m + (ulong_t)first * pitch + k);
		if (across)   // 8 values of one depth each, turned within 8 lanes by the load (ISA 11.6)
			return __builtin_amdgcn_global_load_tr_b128_v8i16((GLOBAL short8 *)(base + (ulong_t)(((d + half + lane % 8u) * pitch + line + (lane & 8u)) * 2u)));
		return ((GLOBAL const anywhere8 *)(base + (ulong_t)((least(l, lines - 1 - first) * pitch + d + half) * 2u)))->v;
	}
	UNROLL
	for (uint e = 0; e < 8; e++)
		if (first + l < lines && k + d + half + e < depth) {
			const ulong_t a = first + l, b = k + d + half + e;
			r[e] = across ? m[b * pitch + a] : m[a * pitch + b];
		}
	return r;
}

INLINE short narrow(float x, int bf16)
{
	return bf16 ? __builtin_bit_cast(short, (__bf16)x) : __builtin_bit_cast(short, (_Float16)x);
}

INLINE float widen(short x, int bf16)
{
	return bf16 ? (float)__builtin_bit_cast(__bf16, x) : (float)__builtin_bit_cast(_Float16, x);
}

// One of A and B: where its lines and depths are, and the part of each step's slice of it that this wave fetches
typedef struct {
	GLOBAL const short *at;
	LDS short *slice;               // blockLines x kDepth values, kPitch apart
	uint pitch, first, lines;       // its first line in the matrix, the matrix's lines
	int across, inside;             // (tile)
	uint tile, tiles;               // the wave's first tile of the slice (two of depth to 16 lines) and how many
} Side;

INLINE void fetch(short8 *to, const Side *s, uint k, uint depth, uint lane, int inside)
{
	UNROLL
	for (uint e = 0; e < s->tiles; e++) {
		const uint t = s->tile + e;
		to[e] = tile(s->at, s->pitch, s->first, t / 2 * 16, k, t % 2 * 16, s->lines, depth, lane, s->across, inside && s->inside);
	}
}

INLINE void stage(const short8 *from, const Side *s, uint lane)
{
	UNROLL
	for (uint e = 0; e < s->tiles; e++) {
		const uint t = s->tile + e;
		*(LDS short8 *)&s->slice[(t / 2 * 16 + lane % 16u) * kPitch + t % 2 * 16 + (lane / 16u) * 8u] = from[e];
	}
}

INLINE short8 staged(const Side *s, uint line, uint d, uint lane)
{
	return *(LDS const short8 *)&s->slice[(line + lane % 16u) * kPitch + d + (lane / 16u) * 8u];
}

// Every step: the one fetched before into LDS, the next fetched, this one's products summed (the barriers: the step before is used up)
INLINE void steps(float8 sum[8][8], const Side *A, const Side *B, uint K, uint lane, uint wr, uint wc, int rows, int cols, int bf16, int whole)
{
	short8 a[16], b[16];

	fetch(a, A, 0, K, lane, whole || kDepth <= K);
	fetch(b, B, 0, K, lane, whole || kDepth <= K);
	for (uint k = 0; k < K; k += kDepth) {
		BARRIER();
		stage(a, A, lane);
		stage(b, B, lane);
		BARRIER();
		if (k + kDepth < K) {
			fetch(a, A, k + kDepth, K, lane, whole || k + 2 * kDepth <= K);
			fetch(b, B, k + kDepth, K, lane, whole || k + 2 * kDepth <= K);
		}
		UNROLL
		for (uint d = 0; d < kDepth; d += 16) {
			short8 u[8], v[8];

			UNROLL
			for (int i = 0; i < rows; i++)
				u[i] = staged(A, wr + 16 * i, d, lane);
			UNROLL
			for (int j = 0; j < cols; j++)
				v[j] = staged(B, wc + 16 * j, d, lane);
			UNROLL
			for (int i = 0; i < rows; i++)
				UNROLL
				for (int j = 0; j < cols; j++)
					sum[i][j] = multiply(u[i], v[j], sum[i][j], bf16);
		}
	}
}

// D = A x B (+ C): the group's part. Each of its waves computes rows x cols tiles of 16x16, waveRows x waveCols waves side by side: a
// block of 16 * rows * waveRows by 16 * cols * waveCols, made of MLX's blocks of BM x BN, whose other groups end at once.
INLINE void gemm(GLOBAL const short *A, GLOBAL const short *B, GLOBAL const short *C, GLOBAL short *D, GLOBAL const Params *p,
                 GLOBAL const AddParams *q, uint gx, uint gy, uint gz, uint lane, uint wave, LDS short *As, LDS short *Bs, int ta, int tb, int bf16,
                 int rows, int cols, int waveRows, int waveCols, int BM, int BN)
{
	const uint blockM = 16 * rows * waveRows, blockN = 16 * cols * waveCols, waves = waveRows * waveCols;
	const uint y = (gy << p->swizzleLog) + (gx & ((1u << p->swizzleLog) - 1)), x = gx >> p->swizzleLog;
	const uint M = p->M, N = p->N, K = p->K;

	if (x >= (uint)p->tilesN || y >= (uint)p->tilesM || y % (blockM / BM) || x % (blockN / BN))
		return;

	const uint row0 = y * BM, col0 = x * BN, wr = wave / waveCols * rows * 16, wc = wave % waveCols * cols * 16;
	const uint partA = blockM / 8 / waves, partB = blockN / 8 / waves;
	// (a line past the end is only a problem where the transposing load would read it: the other form reads the last line instead)
	const Side a = { A + p->strideA * gz, As, p->lda, row0, M, ta, !ta || row0 + blockM <= M, wave * partA, partA };
	const Side b = { B + p->strideB * gz, Bs, p->ldb, col0, N, !tb, tb || col0 + blockN <= N, wave * partB, partB };
	float8 sum[8][8];

	UNROLL
	for (int i = 0; i < rows; i++)
		UNROLL
		for (int j = 0; j < cols; j++)
			sum[i][j] = 0;
	// Nothing past an end, by far the most of a large product: a loop without a look at them
	if (a.inside && b.inside && K % kDepth == 0) {
		Side fa = a, fb = b;
		fa.inside = fb.inside = 1;
		steps(sum, &fa, &fb, K, lane, wr, wc, rows, cols, bf16, 1);
	} else {
		steps(sum, &a, &b, K, lane, wr, wc, rows, cols, bf16, 0);
	}
	D += p->strideD * gz;
	if (q)
		C += q->strideC * gz;
	UNROLL
	for (int i = 0; i < rows; i++)
		UNROLL
		for (int j = 0; j < cols; j++)
			UNROLL
			for (int e = 0; e < 8; e++) {
				const uint r = row0 + wr + 16 * i + (lane / 16u) * 8u + e, c = col0 + wc + 16 * j + lane % 16u;

				if (r >= M || c >= N)
					continue;
				float s = sum[i][j][e];
				if (q)
					s = s * q->alpha + widen(C[(long)r * q->ldc + (long)c * q->fdc], bf16) * q->beta;
				D[(ulong_t)r * p->ldd + c] = narrow(s, bf16);
			}
}

// Whole kernels for air2amdgpu.cpp: ta, tb, bf16 constants, q null without a C. MLX's blocks of 64x64, and of 32x32 (32 rows at most) by
// groups of four waves.
#ifndef ENTRY   // (a prototype's kernels include this file)
#define ENTRY __attribute__((always_inline)) void
#endif
static __attribute__((address_space(3), loader_uninitialized, aligned(16))) short gA64[128 * kPitch], gB64[128 * kPitch], gA32[32 * kPitch], gB32[256 * kPitch];

ENTRY rdna4_gemm16_64(GLOBAL const short *A, GLOBAL const short *B, GLOBAL const short *C, GLOBAL short *D, GLOBAL const Params *p, GLOBAL const AddParams *q,
                      uint gx, uint gy, uint gz, uint lane, uint wave, int ta, int tb, int bf16)
{
	gemm(A, B, C, D, p, q, gx, gy, gz, lane, wave, gA64, gB64, ta, tb, bf16, 4, 4, 2, 2, 64, 64);
}

ENTRY rdna4_gemm16_32(GLOBAL const short *A, GLOBAL const short *B, GLOBAL const short *C, GLOBAL short *D, GLOBAL const Params *p, GLOBAL const AddParams *q,
                      uint gx, uint gy, uint gz, uint lane, uint wave, int ta, int tb, int bf16)
{
	gemm(A, B, C, D, p, q, gx, gy, gz, lane, wave, gA32, gB32, ta, tb, bf16, 2, 4, 1, 4, 32, 32);
}
