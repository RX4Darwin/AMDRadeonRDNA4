// The bundle's own functions (Contents/Resources/rdna4.metallib, build.sh).
#include <metal_stdlib>
using namespace metal;

// A render pipeline's fragment stage when it has none (depth-only passes: MoltenVK's for vkQuake): writes nothing.
fragment void rdna4_no_fragment() {}

// A colour load action's clear as a draw (RDNA4MTLRenderEncoder clearByDraw): a triangle over the whole target, each fragment the clear
// colour (buffer 0). For the colours no 32-bit fill makes (RGBA16Float's, MetalQuake's HDR targets) and targets in the card's memory only.
struct rdna4_clear_position { float4 position [[position]]; };

vertex rdna4_clear_position rdna4_clear_vertex(uint vid [[vertex_id]])
{
	const float2 uv = float2((vid << 1) & 2, vid & 2);
	return { float4(uv * 2.0f - 1.0f, 0.0f, 1.0f) };
}

fragment float4 rdna4_clear_fragment0(constant float4 &colour [[buffer(0)]]) { return colour; }
struct rdna4_clear1 { float4 c [[color(1)]]; };
fragment rdna4_clear1 rdna4_clear_fragment1(constant float4 &colour [[buffer(0)]]) { return { colour }; }
struct rdna4_clear2 { float4 c [[color(2)]]; };
fragment rdna4_clear2 rdna4_clear_fragment2(constant float4 &colour [[buffer(0)]]) { return { colour }; }
struct rdna4_clear3 { float4 c [[color(3)]]; };
fragment rdna4_clear3 rdna4_clear_fragment3(constant float4 &colour [[buffer(0)]]) { return { colour }; }
// The same for integer targets, signed ones too: the bits as they are.
fragment uint4 rdna4_clear_integer0(constant uint4 &colour [[buffer(0)]]) { return colour; }
struct rdna4_clear_i1 { uint4 c [[color(1)]]; };
fragment rdna4_clear_i1 rdna4_clear_integer1(constant uint4 &colour [[buffer(0)]]) { return { colour }; }
struct rdna4_clear_i2 { uint4 c [[color(2)]]; };
fragment rdna4_clear_i2 rdna4_clear_integer2(constant uint4 &colour [[buffer(0)]]) { return { colour }; }
struct rdna4_clear_i3 { uint4 c [[color(3)]]; };
fragment rdna4_clear_i3 rdna4_clear_integer3(constant uint4 &colour [[buffer(0)]]) { return { colour }; }

// A 2D self-read copy as a draw (RDNA4MTLRenderEncoder self-read): copies pixels inside the scissor from texture 0 into the readCopy target.
fragment float4 rdna4_copy_fragment(rdna4_clear_position in [[stage_in]], texture2d<float> src [[texture(0)]])
{
	return src.read(uint2(in.position.xy));
}

// A depth or stencil texture's texels (RDNA4MTLDevice.mm tileRun): its tiles bound as unsigned integers, a depth's the float's bits.
struct rdna4_tile_copy { uint2 from, to, size; uint rowBytes, kind, value; };   // (TileCopy)

kernel void rdna4_tiles_fill(constant rdna4_tile_copy &c [[buffer(1)]], texture2d<uint, access::write> to [[texture(1)]], uint2 at [[thread_position_in_grid]])
{
	if (all(at < c.size))
		to.write(uint4(c.value), c.to + at);
}

kernel void rdna4_tiles_copy(constant rdna4_tile_copy &c [[buffer(1)]], texture2d<uint> from [[texture(0)]], texture2d<uint, access::write> to [[texture(1)]],
                             uint2 at [[thread_position_in_grid]])
{
	if (all(at < c.size))
		to.write(from.read(c.from + at), c.to + at);
}

// A multisampled depth or stencil image resolved: kind is Metal's depth filter (0 the first sample, 1 the nearest, 2 the farthest), by `by`'s
// samples: the depth itself, or for a stencil the depth whose sample it takes.
kernel void rdna4_tiles_resolve(constant rdna4_tile_copy &c [[buffer(1)]], texture2d_ms<uint> from [[texture(0)]], texture2d<uint, access::write> to [[texture(1)]],
                                texture2d_ms<uint> by [[texture(2)]], uint2 at [[thread_position_in_grid]])
{
	if (any(at >= c.size))
		return;
	uint sample = 0;
	if (c.kind) {
		float best = as_type<float>(by.read(at, 0).x);
		for (uint s = 1; s < by.get_num_samples(); s++) {
			const float d = as_type<float>(by.read(at, s).x);
			if (c.kind == 1 ? d < best : d > best)
				best = d, sample = s;
		}
	}
	to.write(from.read(at, sample), at);
}

// kind (kTexel...): 0 32 bits as they are, 1 a Depth16Unorm's, kept as a float, 2 a stencil's byte, 3 a Depth24Unorm's 24 of 32, kept as a float
kernel void rdna4_tiles_from_buffer(device const uchar *from [[buffer(0)]], constant rdna4_tile_copy &c [[buffer(1)]],
                                    texture2d<uint, access::write> to [[texture(1)]], uint2 at [[thread_position_in_grid]])
{
	if (any(at >= c.size))
		return;
	device const uchar *p = from + ulong(at.y) * c.rowBytes + ulong(at.x) * (c.kind == 1 ? 2 : c.kind == 2 ? 1 : 4);
	const uint v = c.kind == 0 ? *(device const uint *)p : c.kind == 3 ? as_type<uint>(float(*(device const uint *)p & 0xffffff) / 16777215.0f) : c.kind == 1 ? as_type<uint>(float(*(device const ushort *)p) / 65535.0f) : uint(*p);
	to.write(uint4(v), c.to + at);
}

kernel void rdna4_tiles_to_buffer(device uchar *to [[buffer(0)]], constant rdna4_tile_copy &c [[buffer(1)]], texture2d<uint> from [[texture(0)]],
                                  uint2 at [[thread_position_in_grid]])
{
	if (any(at >= c.size))
		return;
	device uchar *p = to + ulong(at.y) * c.rowBytes + ulong(at.x) * (c.kind == 1 ? 2 : c.kind == 2 ? 1 : 4);
	const uint v = from.read(c.from + at).x;
	if (c.kind == 0)
		*(device uint *)p = v;
	else if (c.kind == 3)
		*(device uint *)p = min(uint(rint(saturate(as_type<float>(v)) * 16777215.0f)), 0xffffffu);
	else if (c.kind == 1)
		*(device ushort *)p = ushort(rint(saturate(as_type<float>(v)) * 65535.0f));
	else
		*p = uchar(v);
}
