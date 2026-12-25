// The Metal compute kernels the fake paravirtual GPU's host runs on the card (M3, docs/m1-stream.md s.5b), translated by
// src/gpubundle/helpers/air2amdgpu/build.sh into src/kext/pvgpu/mtlkernels.h. The host picks one by the function's name, so each must match, character for
// character in its signature, the kernel tools/metal/m1/mtlprobe.m compiles on the guest.
#include <metal_stdlib>
using namespace metal;

kernel void vadd(device const float *a [[buffer(0)]], device const float *b [[buffer(1)]],
                 device float *c [[buffer(2)]], uint i [[thread_position_in_grid]]) { c[i] = a[i] + b[i]; }

kernel void grid2d(device uint *out [[buffer(0)]], uint2 p [[thread_position_in_grid]], uint2 n [[threads_per_grid]]) {
	out[p.y * n.x + p.x] = p.x + 1000 * p.y;
}

// Not a guest's: the host's own resolve of a render pass's multisampled colour attachment (src/kext/pvgpu/pvgpu.cpp resolveMsaa), the average of its
// samples into the attachment's texture as one sample (the colour's bytes averaged as they are: rdna4_resolve_srgb for an sRGB target).
kernel void rdna4_resolve(texture2d_ms<float, access::read> src [[texture(0)]], texture2d<float, access::write> dst [[texture(1)]],
                          uint2 p [[thread_position_in_grid]]) {
	if (p.x >= dst.get_width() || p.y >= dst.get_height())
		return;
	const uint n = src.get_num_samples();
	float4 sum = 0;
	for (uint i = 0; i < n; i++)
		sum += src.read(p, i);
	dst.write(sum / float(n), p);
}

// An sRGB target's: its samples decoded, averaged in linear light, encoded again (as Metal resolves one: averaging the encoded bytes darkens
// and roughens edges). The texture is read and written as plain 8_8_8_8 unorm; alpha is not encoded.
static float3 srgbToLinear(float3 c) { return select(pow((c + 0.055f) / 1.055f, 2.4f), c / 12.92f, c <= 0.04045f); }
static float3 linearToSrgb(float3 c) { return select(1.055f * pow(c, 1.0f / 2.4f) - 0.055f, c * 12.92f, c <= 0.0031308f); }

kernel void rdna4_resolve_srgb(texture2d_ms<float, access::read> src [[texture(0)]], texture2d<float, access::write> dst [[texture(1)]],
                               uint2 p [[thread_position_in_grid]]) {
	if (p.x >= dst.get_width() || p.y >= dst.get_height())
		return;
	const uint n = src.get_num_samples();
	float4 sum = 0;
	for (uint i = 0; i < n; i++) {
		const float4 c = src.read(p, i);
		sum += float4(srgbToLinear(c.rgb), c.a);
	}
	sum /= float(n);
	dst.write(float4(linearToSrgb(sum.rgb), sum.a), p);
}

// One mip level of the native driver's generateMipmaps from the level before, any format the hardware filters: a linear sample at each
// texel's place in it (the average of 2x2 where the sides halve evenly), as Apple's drivers make them. An sRGB texture's is read decoded and
// written as plain unorm.
constexpr sampler halved(coord::pixel, filter::linear, address::clamp_to_edge);
static float4 halfway(texture2d<float> src, texture2d<float, access::write> dst, uint2 p) {
	return src.sample(halved, (float2(p) + 0.5f) * float2(src.get_width(), src.get_height()) / float2(dst.get_width(), dst.get_height()), level(0));
}
kernel void rdna4_mip(texture2d<float> src [[texture(0)]], texture2d<float, access::write> dst [[texture(1)]], uint2 p [[thread_position_in_grid]]) {
	if (p.x < dst.get_width() && p.y < dst.get_height())
		dst.write(halfway(src, dst, p), p);
}
kernel void rdna4_mip_srgb(texture2d<float> src [[texture(0)]], texture2d<float, access::write> dst [[texture(1)]], uint2 p [[thread_position_in_grid]]) {
	if (p.x >= dst.get_width() || p.y >= dst.get_height())
		return;
	const float4 c = halfway(src, dst, p);
	dst.write(float4(linearToSrgb(c.rgb), c.a), p);
}

// Pixels of one image to a place in another, as they are stored: how the native driver's blits reach a tiled render target. at: the place
// in src, the place in dst, the size.
kernel void rdna4_copy_image(texture2d<uint> src [[texture(0)]], texture2d<uint, access::write> dst [[texture(1)]], constant uint *at [[buffer(0)]],
                             uint2 p [[thread_position_in_grid]]) {
	if (p.x < at[4] && p.y < at[5])
		dst.write(src.read(p + uint2(at[0], at[1])), p + uint2(at[2], at[3]));
}

// The same from a buffer's rows. at: the bytes from one to the next, the bytes a pixel, the place in dst, the size.
kernel void rdna4_copy_rows(device const uchar *src [[buffer(0)]], constant uint *at [[buffer(1)]], texture2d<uint, access::write> dst [[texture(0)]],
                            uint2 p [[thread_position_in_grid]]) {
	if (p.x >= at[4] || p.y >= at[5])
		return;
	device const uchar *from = src + p.y * at[0] + p.x * at[1];
	uint4 c = 0;
	switch (at[1]) {
	case 1: c.x = *from; break;
	case 2: c.x = *(device const ushort *)from; break;
	case 4: c.x = *(device const uint *)from; break;
	case 8: c.xy = *(device const packed_uint2 *)from; break;
	default: c = *(device const packed_uint4 *)from;
	}
	dst.write(c, p + uint2(at[2], at[3]));
}

// Generate one linear mip level. Match the native Metal driver's existing CPU filter:
// nearest for R16, and rounded 2x2 averages of the four stored bytes for RG16.
kernel void rdna4_mip_planes(device const uint *src [[buffer(0)]], device uint *dst [[buffer(1)]],
                             constant uint *layout [[buffer(2)]], uint2 p [[thread_position_in_grid]])
{
    const uint w = layout[0], h = layout[1], sourceHeight = layout[2], sourceWidth = layout[3];
    const uint srcPitch = layout[4], dstPitch = layout[5];
    if (p.y >= h || p.x >= w)
        return;
    const uint top = p.y * 2 * srcPitch;
    if (layout[6] == 2) {
        const uint x = p.x * 2;
        if (x >= w)
            return;
        uint packed = src[top + x] & 0xffffu;
        if (x + 1 < w)
            packed |= src[top + x + 1] << 16;
        dst[p.y * dstPitch + p.x] = packed;
        return;
    }
    const uint bottom = min(p.y * 2 + 1, sourceHeight - 1) * srcPitch;
    const uint left = p.x * 2, right = min(left + 1, sourceWidth - 1);
    const uint a = src[top + left], b = src[top + right], c = src[bottom + left], d = src[bottom + right];
    const uint mask = 0x00ff00ffu;
    const uint even = ((a & mask) + (b & mask) + (c & mask) + (d & mask) + 0x00020002u) >> 2;
    const uint odd = (((a >> 8) & mask) + ((b >> 8) & mask) + ((c >> 8) & mask) + ((d >> 8) & mask) + 0x00020002u) >> 2;
    dst[p.y * dstPitch + p.x] = (even & mask) | ((odd & mask) << 8);
}

// fill: the pattern, and how many uint4s
kernel void rdna4_fill(device uint4 *dst [[buffer(0)]], constant uint2 &fill [[buffer(1)]], uint p [[thread_position_in_grid]]) {
	if (p < fill.y)
		dst[p] = fill.x;
}

// The samples a render pass counted (countVisible, RDNA4MTLDevice.mm), added up behind its draws: a group a result, a thread every 32nd of
// its records. A record is each render backend's count before and after some draws, bit 63 set once it is written, which can be a little
// after the barrier behind them: waited for on the card, as RADV's occlusion query shader does, but only so long (2 ms or so): one that
// never comes is left out. backends: those the card has.
struct VisibleSum {
    device ulong *to;
    uint first, runs;   // its records; bit 31 of runs: a boolean, 1 if any sample passed
};
struct VisibleRecord { device uint4 *at; };
static bool written(uint4 r) { return ((r.y & r.w) >> 31) != 0; }
static ulong passed(uint4 r) { return as_type<ulong>(r.zw) - as_type<ulong>(r.xy); }

kernel void rdna4_visibility(constant uint &backends [[buffer(0)]], device const VisibleSum *sums [[buffer(1)]],
                             device const VisibleRecord *records [[buffer(2)]], uint group [[threadgroup_position_in_grid]],
                             uint i [[thread_index_in_threadgroup]])
{
    threadgroup ulong part[32];
    const VisibleSum s = sums[group];
    ulong sum = 0;
    for (uint r = i; r < (s.runs & 0x7fffffff); r += 32) {
        device uint4 *const at = records[s.first + r].at;
        uint4 all[16];
        for (uint b = 0; b < 16; b++)
            all[b] = at[b];
        uint late = 0;
        for (uint b = 0; b < 16; b++) {
            sum += select(ulong(0), passed(all[b]), written(all[b]));
            late |= uint(!written(all[b])) << b;
        }
        for (late &= backends; late; late &= late - 1) {
            device atomic_uint *const word = (device atomic_uint *)(at + ctz(late));   // (past the caches of this shader)
            uint4 c = 0;
            bool done = false;
            for (uint tries = 0; !done && tries < 4096; tries++) {
                done = written(c);   // (then all of it is read again: its low halves, too, once it was written)
                for (uint k = 0; k < 4; k++)
                    c[k] = atomic_load_explicit(word + k, memory_order_relaxed);
            }
            if (done)
                sum += passed(c);
        }
    }
    part[i] = sum;
    threadgroup_barrier(mem_flags::mem_threadgroup);
    if (i != 0)
        return;
    for (uint k = 1; k < 32; k++)
        sum += part[k];
    *s.to = s.runs >> 31 ? ulong(sum != 0) : sum;
}

kernel void rdna4_copy_plane(device const uint4 *src [[buffer(0)]], device uint4 *dst [[buffer(1)]],
                             constant uint *layout [[buffer(2)]], uint2 p [[thread_position_in_grid]])
{
    if (p.x < layout[0] && p.y < layout[1])
        dst[p.y * layout[3] + p.x] = src[p.y * layout[2] + p.x];
}

// Before an indirect dispatch whose group counts the card wrote: they, checked, to where the command processor reads them, and the kernel's
// arguments with the grid's size made from them to where it reads those. at[0]: the threads in a group, which word of the arguments
// the grid's size begins at; at[1 to 24]: the arguments. out[0 to 23]: the arguments, out[24]: the counts, folded as foldGroups does
// (RDNA4MTLDevice.mm). One group of 32 threads, each writes one of them. A grid past 32 bits on a side, or 2^32 groups and more: no
// groups, and refused says so with the counts.
kernel void rdna4_dispatch_counts(device const packed_uint3 &counts [[buffer(0)]], constant uint4 *at [[buffer(1)]], device uint4 *out [[buffer(2)]],
                                  device uint4 *refused [[buffer(3)]], uint i [[thread_position_in_grid]])
{
    uint3 n = uint3(counts);
    if (n.x == 0 || n.y == 0 || n.z == 0)
        n = 0;
    const uint3 size = at[0].xyz;
    const ulong plane = ulong(n.x) * n.y;
    const uint3 past = mulhi(n, size);
    const bool tooMany = (past.x | past.y | past.z) != 0 || (plane >> 32) != 0 || ((plane & 0xffffffff) * n.z >> 32) != 0;
    if (tooMany && i == 0)
        refused[0] = uint4(n, 1);
    if (tooMany)
        n = 0;
    if (i < 24) {
        const uint3 grid = n * size;
        uint4 v = at[1 + i];
        for (uint k = 0; k < 4; k++) {
            const uint word = 4 * i + k - at[0].w;
            if (word < 3)
                v[k] = grid[word];
        }
        out[i] = v;
    } else if (i == 24) {
        const uint2 chunks = (max(n.yz, 1) - 1) / 65535 + 1;
        out[24] = uint4(n.x * chunks.x * chunks.y, min(n.yz, 65535), 0);
    }
}
