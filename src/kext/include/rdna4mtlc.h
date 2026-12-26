/*
 *  rdna4mtlc.h — the Metal kernel translator's door into the kext (M3, docs/m1-stream.md s.5b)
 *
 *  The fake paravirtual GPU's host (src/kext/pvgpu/pvgpu.cpp, make PVGPU=1) runs Metal compute functions it has no code for by asking a root helper
 *  (src/gpubundle/helpers/air2amdgpu/air2amdgpu.cpp --serve) to translate them. The helper opens a user client of type RDNA4_MTLC_TYPE on RDNA4ComputeService
 *  (one helper at a time) and loops:
 *
 *    kMtlcNext     scalars in {buffer address, buffer bytes}; out {request id, metallib bytes}; structure out: char name[64 or more]
 *                  (RDNA4_MTLC_NAME: as much of the name as fits; Core Image's stitched kernels' names run to hundreds of characters).
 *                  Blocks until the host has a function to translate; the guest's whole metallib is copied into the buffer.
 *    kMtlcDeliver  scalars in {request id, code object address, code object bytes (0 = could not translate), buffers, written mask
 *                  [, textures written mask]}: the linked gfx1201 code object and its interface as air2amdgpu describes it (8-byte buffer
 *                  addresses for indices 0 .. buffers - 1, then u32 threads per threadgroup[3], u32 threads in the grid[3]); bit i of the
 *                  written mask: buffer index i is device memory the function may write (a vertex or fragment shader's too, which the
 *                  host then maps only where the guest lets the GPU write); bit i of the textures mask: texture index i is written (an older
 *                  helper sends five scalars: none known).
 */
#pragma once

#include <stdint.h>

#define RDNA4_MTLC_TYPE 0x4d544c43u   /* 'MTLC' */
#define RDNA4_MTLC_MAX_LIB (1u << 20)
#define RDNA4_MTLC_MAX_ELF (1u << 20)
#define RDNA4_MTLC_NAME 512u   /* a function's name, its terminating zero included */

enum { kMtlcNext = 0, kMtlcDeliver = 1 };

/* After a kernel's code object (loaders read an ELF by its headers and stop before it): {this, the written mask}, for the native driver,
 * whose translations come back without the mask. */
#define RDNA4_MTLC_WRITTEN 0x4b534d57u   /* 'WMSK' */
/* Before those, after a mesh or object function's code object (a kernel here: src/gpubundle/helpers/air2amdgpu/mesh.hpp), what its dispatches and draws need:
 * {this, the buffer index of its info, vertices, primitives (at most), corners of a primitive, bytes of a threadgroup's record, bytes of the
 * payload, the mesh threadgroups an object may ask for, the threads of a threadgroup (at most; 0: the function does not say)} */
#define RDNA4_MTLC_MESH 0x4853454du   /* 'MESH' */
#define RDNA4_MTLC_MESH_WORDS 9u

/* A visible function table's memory: 64-bit words, the first {u32 entries, u32 tag}, then for each entry the number of its function (1 .. in
 * the order the pipeline's linked functions were given to the translator; 0: none). The kernel calls only through a table that has its own
 * tag, which is made of the linked functions' names: from RDNA4_MTLC_TABLE_TAG, one after the other, each with its terminating zero. */
#define RDNA4_MTLC_TABLE_TAG 0x811c9dc5u
static inline uint32_t rdna4_mtlc_table_tag(uint32_t tag, const char *name)
{
	do
		tag = (tag ^ (uint8_t)*name) * 16777619u;   /* (FNV-1a) */
	while (*name++);
	return tag;
}

/* An intersection function table's: the same first word, then the addresses of its buffers 0-30 (visible function tables among them), then
 * from RDNA4_MTLC_ITABLE_FUNCTIONS on the numbers of its functions. Where there is none every triangle is hit and no box, as on Apple's GPUs,
 * which is also what Metal's own function for opaque triangles does. */
#define RDNA4_MTLC_ITABLE_BUFFERS 31u
#define RDNA4_MTLC_ITABLE_FUNCTIONS (8u + 8u * RDNA4_MTLC_ITABLE_BUFFERS)

/* A vertex or fragment shader's table (the host fills it; the shader finds its address in two user SGPRs): the buffers' 64-bit addresses at
 * +0 (indices 0-7), texture n's T# (8 dwords) at RDNA4_MTLC_TABLE_TEXTURES + 32 n, sampler n's S# (4 dwords) at RDNA4_MTLC_TABLE_SAMPLERS
 * + 16 n (n 0-15). */
#define RDNA4_MTLC_TABLE_TEXTURES 64u
/* The bytes of scratch a lane of a draw's shader may use in the native driver's ring (gfxScratch: a slot of 16 KiB and 256 bytes for a wave
 * of 32). A shader whose local arrays need more is refused; so is any with one unless the driver says it has the ring (RDNA4_DRAW_SCRATCH). */
#define RDNA4_MTLC_DRAW_SCRATCH 520u
/* Textures 16-30 (Metalterm's fragment shader samples 17): their T#s at RDNA4_MTLC_TABLE_TEXTURES_HIGH + 32 (n - 16) of the stage's table,
 * past the levels' T#s (their levels: RDNA4_MTLC_LEVEL_SLOT below). An array of textures is within one of the two ranges. */
#define RDNA4_MTLC_TABLE_TEXTURES_HIGH 0x4200u
#define RDNA4_MTLC_TEXTURES 31u
#define RDNA4_MTLC_TEXTURE_AT(n) ((n) < 16 ? RDNA4_MTLC_TABLE_TEXTURES + 32u * (n) : RDNA4_MTLC_TABLE_TEXTURES_HIGH + 32u * ((n) - 16))
/* Textures 0-127 as handles, for a shader that binds textures past 30 or an array across the ranges above (MetalQuake's static world: 96 and
 * 32 in one draw; its RGFX "TXRD" record's bit 31; the native device only): texture n's handle (8 bytes, the address of its T#) at
 * RDNA4_MTLC_TABLE_TEXTURE_HANDLES + 8 n of the stage's table: n 0-30 the address of its T# in the table, 31-127 the texture's own T# slot
 * (its gpuResourceID). An array of them is a pointer into it. */
#define RDNA4_MTLC_TABLE_TEXTURE_HANDLES 0x4c00u
#define RDNA4_MTLC_MAX_TEXTURES 128u
#define RDNA4_MTLC_TXRD_HANDLES (1u << 31)
#define RDNA4_MTLC_TABLE_SAMPLERS 576u
/* A kernel's table (its threadgroup buffers' offsets at +0, textures 0-15 and the samplers as above, 0x400 bytes) goes on for the native device
 * where the kernel takes a texture past 15: textures 16-127's T#s, then, where an array of them goes past 15, textures 0-127's handles
 * (the addresses of their T#s), which an array is a pointer into. After such a kernel's code object, before the words below it:
 * {RDNA4_MTLC_KERNEL_TEXTURES, the textures (its highest index + 1) | bit 31: it reads the handles}. */
#define RDNA4_MTLC_KERNEL_TEXTURES 0x5845544bu   /* 'KTEX' */
#define RDNA4_MTLC_KERNEL_TEXTURE_AT(n) ((n) < 16 ? RDNA4_MTLC_TABLE_TEXTURES + 32u * (n) : 0x400u + 32u * ((n) - 16))
#define RDNA4_MTLC_KERNEL_TEXTURE_HANDLES 0x1200u
#define RDNA4_MTLC_KERNEL_TABLE_BYTES 0x1600u
/* The fragment stage's colour attachment 0 as the draw found it, for shaders that read it (Metal's [[color(0)]] input): a T# of the host's
 * staged RGBA8 copy of the target. */
#define RDNA4_MTLC_TABLE_FRAMEBUFFER 832u
/* Buffers 8-27's addresses (indices 0-7 are at +0). */
#define RDNA4_MTLC_TABLE_MORE_BUFFERS 864u
/* Buffers 28-30's addresses (MoltenVK's push constants at 28, Dawn's lengths at 30), past the tables: at this offset of the state page for
 * the vertex stage, 0x20 after it for the fragment stage (the vertex table is at +0x400 of the page, the fragment table at +0x800). */
#define RDNA4_MTLC_HIGH_BUFFERS 0xe00u
#define RDNA4_MTLC_MAX_BUFFERS 31u
/* The vertex stage's vertex descriptor: attribute n (0-15) at RDNA4_MTLC_TABLE_ATTRIBUTES + 16 n, {u32 offset in the element, u32 stride,
 * u32 buffer index | kind << 8 | components << 12 | BGRA << 15 | step function << 16 (MTLVertexStepFunction), u32 step rate}; kind:
 * 0 float, 1 half, 2 unorm8, 3 snorm8, 4 uint8, 5 sint8, 6 unorm16, 7 snorm16, 8 uint16, 9 sint16, 10 int, 11 uint (the host's
 * vertexFormat). Metal keeps offsets and strides multiples of 4. */
#define RDNA4_MTLC_TABLE_ATTRIBUTES 0x800u
/* Attributes 16-30, for the native device only: 0xf00 of the state page, past the high buffers (after 0-15 come the fragment stage's words). A
 * vertex function that reads one has bit 24 of its RGFX header set; without it they are not written. */
#define RDNA4_MTLC_TABLE_ATTRIBUTES_HIGH (0xf00u - 0x400u)
#define RDNA4_MTLC_ATTRIBUTES 31u
#define RDNA4_MTLC_ATTRIBUTE_AT(n) ((n) < 16 ? RDNA4_MTLC_TABLE_ATTRIBUTES + 16u * (n) : RDNA4_MTLC_TABLE_ATTRIBUTES_HIGH + 16u * ((n) - 16))
/* The fragment stage's u32 colour attachment the draw goes into, for a shader that writes several (its RGFX header's bits 20-27): the value
 * of that attachment is the one exported. */
#define RDNA4_MTLC_TABLE_ATTACHMENT 0x500u
/* The fragment stage's u32 alpha to coverage (the pipeline's alphaToCoverageEnabled): non-zero, a fragment whose exported alpha is below 0.5
 * is discarded, as the hardware's alpha to mask does for one sample (Unity's billboards: AlphaToMask On). From the native driver bit 0 of
 * it, for a target of one sample (the hardware does others'), and from bit 8 the samples of the pass's targets. */
#define RDNA4_MTLC_TABLE_ALPHA_TO_COVERAGE 0x504u
/* The vertex stage's u32 layer + 1 of a draw run once for each layer of a layered pass (its RGFX header's bit 18: the shader writes
 * [[render_target_array_index]]): a primitive of another layer is put outside the view; 0 draws them all. 0xd08 of the state page, past
 * the fragment stage's alpha to coverage. */
#define RDNA4_MTLC_TABLE_LAYER (0xd08u - 0x400u)
/* The vertex stage's u32 viewport + 1 of a draw run once for each viewport of setViewports:count: (its RGFX header's bit 29: the shader writes
 * [[viewport_array_index]]): as the layer, a primitive of another viewport is put outside the view; 0 draws them all. 0xd10 of the state page. */
#define RDNA4_MTLC_TABLE_VIEWPORT (0xd10u - 0x400u)
/* The vertex stage's u64 address of a drawPatches' block, for a post-tessellation function (its RGFX blob's "TESS" record). 0xd18 of the state
 * page. The block: {u64 address of the control points' indices, u32 their bytes (0: none), u32 control points a patch, u64 address of the
 * points, u64 address of the patches}; a point is {float u, v}, a patch {u32 its first point, u32 patch_id, u32 its instance, less the draw's
 * base instance, u32 0}. The draw's vertices are patch << RDNA4_MTLC_PATCH_POINT_BITS | point (65 x 65 at most). */
#define RDNA4_MTLC_TABLE_PATCHES (0xd18u - 0x400u)
#define RDNA4_MTLC_PATCH_POINT_BITS 13
/* The fragment stage's u64 sample positions, for get_sample_position: a byte a sample, signed 4-bit x and y in 1/16 pixel from the centre
 * (PA_SC_AA_SAMPLE_LOCS_PIXEL_*_0 and _1). 0xd28 of the state page. The PV host leaves it 0: the centre. */
#define RDNA4_MTLC_TABLE_SAMPLE_POSITIONS (0xd28u - 0x800u)
/* Both stages': of the state page (the vertex stage's table is at 0x400 of it, the fragment stage's at 0x800), the u32 view of a vertex
 * amplified draw, run once for each: its [[amplification_id]] | the views << 16; then the layer and the viewport it goes into, for a fragment
 * function that reads them. The PV host leaves them 0. */
#define RDNA4_MTLC_STATE_VIEW 0xd30u
#define RDNA4_MTLC_STATE_INTO 0xd34u /* u32 layer, u32 viewport */
/* An indirect command buffer that shaders encode into (Metal's command_buffer): its handle is the address of a header, the u32 count of its
 * commands first, and a record a command after it. A command's record, as u32 (the 64-bit ones two of them): what a shader or the CPU has
 * set of it, everything else 0. Reset clears the first RDNA4_MTLC_ICB_CLEARED, the masks of what is set past them included. */
enum {
	RDNA4_MTLC_ICB_HEADER = 64,   /* bytes */
	RDNA4_MTLC_ICB_RECORD = 1088, /* bytes */
	RDNA4_MTLC_ICB_KIND = 0,      /* 0 nothing to run, else RDNA4_MTLC_ICB_DRAW.. */
	RDNA4_MTLC_ICB_TYPE,          /* Metal's primitive type */
	RDNA4_MTLC_ICB_COUNT,         /* vertices or indices */
	RDNA4_MTLC_ICB_START,         /* the first vertex, or the base vertex */
	RDNA4_MTLC_ICB_INSTANCES,
	RDNA4_MTLC_ICB_BASE_INSTANCE,
	RDNA4_MTLC_ICB_INDEX_BYTES,
	RDNA4_MTLC_ICB_BARRIER,
	RDNA4_MTLC_ICB_INDICES = 8,   /* 64-bit: their address */
	RDNA4_MTLC_ICB_PIPELINE = 10, /* 64-bit: its gpuResourceID */
	RDNA4_MTLC_ICB_GRID = 12,     /* 3: threadgroups or threads */
	RDNA4_MTLC_ICB_GROUP = 15,    /* 3: threads a threadgroup */
	/* patches: their control points in TYPE, their count and first in COUNT and START, the control points' indices in INDICES, and */
	RDNA4_MTLC_ICB_PATCHES_AT = 12, /* 64-bit: the address of the patch indices, 0 none */
	RDNA4_MTLC_ICB_FACTORS = 14,  /* 64-bit: the tessellation factors' */
	RDNA4_MTLC_ICB_FACTOR_STRIDE = 16, RDNA4_MTLC_ICB_FACTOR_SCALE = 17, /* bytes an instance; a float */
	/* a mesh draw: its grid and the mesh stage's threads a threadgroup in GRID and GROUP, and */
	RDNA4_MTLC_ICB_OBJECT_GROUP = 1, /* 3: the object stage's threads a threadgroup */
	RDNA4_MTLC_ICB_OWN = 18,      /* bit n: the state at RDNA4_MTLC_ICB_CULL + n is the command's own */
	RDNA4_MTLC_ICB_DEPTH_STATE = 20, /* 64-bit: its gpuResourceID, 0 the encoder's */
	RDNA4_MTLC_ICB_CULL = 22,
	RDNA4_MTLC_ICB_WINDING,
	RDNA4_MTLC_ICB_CLIP,
	RDNA4_MTLC_ICB_FILL,
	RDNA4_MTLC_ICB_BIAS,          /* 3 floats: bias, slope scale, clamp */
	RDNA4_MTLC_ICB_SET = 29,      /* 4 masks: of the three stages' buffers and the threadgroup memory below */
	RDNA4_MTLC_ICB_CLEARED = 34,
	RDNA4_MTLC_ICB_BUFFERS = 34,  /* 3 x 31, 64-bit: addresses, the vertex (or kernel, or mesh) stage's, the fragment's, the object's */
	RDNA4_MTLC_ICB_STRIDES = 220, /* 31: the vertex buffers', ~0 the pipeline's */
	RDNA4_MTLC_ICB_MEMORY = 251,  /* 16: threadgroup memory lengths, a kernel's or an object stage's */
	RDNA4_MTLC_ICB_DRAW = 1, RDNA4_MTLC_ICB_DRAW_INDEXED, RDNA4_MTLC_ICB_GROUPS, RDNA4_MTLC_ICB_THREADS,
	RDNA4_MTLC_ICB_PATCHES, RDNA4_MTLC_ICB_MESH_GROUPS, RDNA4_MTLC_ICB_MESH_THREADS,
	RDNA4_MTLC_ICB_REFUSED        /* what the CPU's encoding was refused */
};
/* A literal in a fragment shader's code for the host to patch: with bit n set, colour export n goes out as four halves (FP16_ABGR); as it
 * is, every one as four floats (32_ABGR) */
#define RDNA4_MTLC_HALF_EXPORTS 0xc01a0100u
/* s_wait_event as a fragment shader with raster order groups has it, waiting for nothing; a host that orders the draw's waves sets
 * RDNA4_MTLC_WAIT_EXPORT_READY in it (the dword its record "ROGS" names) */
#define RDNA4_MTLC_WAIT_EVENT 0xbf8b0000u
#define RDNA4_MTLC_WAIT_EXPORT_READY 2u
/* The values between the vertex and the fragment stage, each up to four words: what the hardware interpolates (SPI_PS_INPUT_CNTL_0-31) and the
 * native device takes; the paravirtual host 16. */
#define RDNA4_MTLC_VALUES 32u
#define RDNA4_MTLC_MAX_ATTRIBUTES 16u   /* (the paravirtual host's) */
/* A shader that samples at an explicit LOD (its RGFX header's bit 16): level L (1-7) of texture n's T# at RDNA4_MTLC_LEVEL_FIRST
 * + RDNA4_MTLC_LEVEL_STRIDE (L - 1) past its level 0 T#, in both stages (the host's state page: the vertex stage's table at +0x400, the
 * fragment stage's at +0x800, level L's T#s from +0x1000 + RDNA4_MTLC_LEVEL_STRIDE (L - 1), the vertex stage's then the fragment stage's
 * 0x400 on). Each a level-0 image of that level's memory: the guest's levels are largest first, the hardware's linear ones smallest
 * first, so one T# cannot hold them. Past a texture's last level, its last. */
#define RDNA4_MTLC_LEVEL_FIRST 0xbc0u
#define RDNA4_MTLC_LEVEL_STRIDE 0x800u
#define RDNA4_MTLC_LEVELS 8u
/* The pitch (in pixels) of an unbound texture slot's T#: a 1x1 linear image of the zeroed spare buffer, at a pitch no real 1x1 texture has
 * (its one texel is all that is read). air.is_null_texture_* tests it: DEPTH (pitch - 1, low 14 bits) and PITCH_MSB of word 4 all ones,
 * WIDTH_HI and HEIGHT of word 2 zero. */
#define RDNA4_MTLC_SPARE_PITCH 65536u
/* Texture n's place among a stage's level-L T#s: textures 16-30 after 0-15's, in the half of each stage's 0x400 bytes that 0-15 leave free.
 * From their level 0 T# (RDNA4_MTLC_TABLE_TEXTURES_HIGH) that is RDNA4_MTLC_LEVEL_FIRST_HIGH (negative) + RDNA4_MTLC_LEVEL_STRIDE (L - 1).
 * The fragment stage's level 7 of them would be where the vertex stage's textures 16-30 are (+0x400 + RDNA4_MTLC_TABLE_TEXTURES_HIGH of
 * the page): it is not written, and a fragment shader reads level 6 of them instead (a game's shaders, 2026-12-04). */
#define RDNA4_MTLC_LEVEL_SLOT(n) ((n) < 16 ? 32u * (n) : 0x200u + 32u * ((n) - 16))
#define RDNA4_MTLC_LEVEL_FIRST_HIGH ((int)(RDNA4_MTLC_TABLE_TEXTURES + RDNA4_MTLC_LEVEL_FIRST + 0x200u) - (int)RDNA4_MTLC_TABLE_TEXTURES_HIGH)
