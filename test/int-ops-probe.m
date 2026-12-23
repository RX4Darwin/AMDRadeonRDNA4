// Metal's saturating, halving and bit-field integer functions for every integer type, scalars and vectors of 4, against 128-bit arithmetic
// on the CPU; then coherent(device) buffers and textures (Metal 3.2). Exit 1 when one is wrong or does not build.
// clang -fobjc-arc test/int-ops-probe.m -framework Metal -framework Foundation -framework CoreGraphics
#import <Metal/Metal.h>

enum { kCount = 4096 };
static const char *const kOps[] = { "addsat(x, y)", "subsat(x, y)", "hadd(x, y)", "rhadd(x, y)", "madhi(x, y, z)", "madsat(x, y, z)",
	"extract_bits(x, o, n)", "insert_bits(x, y, o, n)", "mulhi(x, y)" };

static __int128 value(const void *p, size_t i, int bits, bool isSigned)
{
	const uint8_t *at = (const uint8_t *)p + i * bits / 8;
	uint64_t v = 0;
	memcpy(&v, at, bits / 8);
	return isSigned ? (__int128)((int64_t)(v << (64 - bits)) >> (64 - bits)) : (__int128)v;
}

static uint64_t expected(int op, __int128 x, __int128 y, __int128 z, uint32_t o, uint32_t n, int bits, bool isSigned)
{
	const __int128 one = 1, lo = isSigned ? -(one << (bits - 1)) : 0, hi = isSigned ? (one << (bits - 1)) - 1 : (one << bits) - 1;
	const uint64_t mask = n >= 64 ? ~0ull : (1ull << n) - 1;
	__int128 r = 0;
	switch (op) {
	case 0: r = x + y; r = r < lo ? lo : r > hi ? hi : r; break;
	case 1: r = x - y; r = r < lo ? lo : r > hi ? hi : r; break;
	case 2: r = (x + y) >> 1; break;
	case 3: r = (x + y + 1) >> 1; break;
	case 4: r = (isSigned ? (x * y) >> bits : (__int128)((unsigned __int128)x * (unsigned __int128)y >> bits)) + z; break;
	case 5:
		if (isSigned) {   // (-2^63)^2 + z fits 128 bits
			r = x * y + z;
			r = r < lo ? lo : r > hi ? hi : r;
		} else {
			const unsigned __int128 u = (unsigned __int128)x * (unsigned __int128)y + (unsigned __int128)z;
			r = u > (unsigned __int128)hi ? hi : (__int128)u;
		}
		break;
	case 6: {
		const uint64_t f = (uint64_t)x >> o & mask;
		r = isSigned && n && n < 64 ? (__int128)((int64_t)(f << (64 - n)) >> (64 - n)) : (__int128)f;
		break;
	}
	case 7: r = ((uint64_t)x & ~(mask << o)) | ((uint64_t)y & mask) << o; break;
	case 8: r = isSigned ? (x * y) >> bits : (__int128)((unsigned __int128)x * (unsigned __int128)y >> bits); break;
	}
	return (uint64_t)r & (bits == 64 ? ~0ull : (1ull << bits) - 1);
}

static id<MTLComputePipelineState> pipeline(id<MTLDevice> dev, NSString *source, NSError **why)
{
	MTLCompileOptions *o = [MTLCompileOptions new];
	o.languageVersion = MTLLanguageVersion3_2;
	id<MTLLibrary> lib = [dev newLibraryWithSource:[@"#include <metal_stdlib>\nusing namespace metal;\n" stringByAppendingString:source] options:o error:why];
	return lib ? [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"k"] error:why] : nil;
}

int main(void)
{
	@autoreleasepool {
		id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
		id<MTLCommandQueue> queue = [dev newCommandQueue];
		static const struct { const char *name; int bits; bool isSigned; } types[] = { { "char", 8, 1 }, { "uchar", 8, 0 }, { "short", 16, 1 },
			{ "ushort", 16, 0 }, { "int", 32, 1 }, { "uint", 32, 0 }, { "long", 64, 1 }, { "ulong", 64, 0 } };
		int bad = 0, ran = 0;
		NSMutableArray<id<MTLBuffer>> *in = [NSMutableArray array];
		id<MTLBuffer> out = [dev newBufferWithLength:kCount * 8 options:0], fields = [dev newBufferWithLength:kCount * 8 options:0];
		for (int i = 0; i < 3; i++)
			[in addObject:[dev newBufferWithLength:kCount * 8 options:0]], arc4random_buf(in[i].contents, kCount * 8);
		void (^run)(id<MTLComputePipelineState>, id<MTLTexture>, NSUInteger) = ^(id<MTLComputePipelineState> p, id<MTLTexture> t, NSUInteger n) {
			id<MTLCommandBuffer> cb = [queue commandBuffer];
			id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
			[e setComputePipelineState:p];
			for (int i = 0; i < 3; i++)
				[e setBuffer:in[i] offset:0 atIndex:i];
			[e setBuffer:out offset:0 atIndex:3], [e setBuffer:fields offset:0 atIndex:4], [e setTexture:t atIndex:0];
			[e dispatchThreads:MTLSizeMake(n, 1, 1) threadsPerThreadgroup:MTLSizeMake(64, 1, 1)], [e endEncoding], [cb commit], [cb waitUntilCompleted];
		};
		for (size_t t = 0; t < sizeof types / sizeof *types; t++) {
			const int bits = types[t].bits;
			for (int i = 0; i < 3; i++)   // a quarter of the values at an end or next to 0
				for (int k = 0; k < kCount; k += 4) {
					static const int64_t near[] = { 0, 1, -1 };
					const uint64_t v = k % 16 == 0 ? 1ull << (bits - 1) : k % 16 == 4 ? (1ull << (bits - 1)) - 1 : (uint64_t)near[k / 4 % 3];
					memcpy((uint8_t *)in[i].contents + ((k + i * 4) % kCount) * bits / 8, &v, bits / 8);
				}
			uint32_t *f = fields.contents;   // offset and count of a field, the same for a vector's four
			for (int k = 0; k < kCount / 4; k++)
				f[2 * k] = arc4random_uniform(bits), f[2 * k + 1] = arc4random_uniform(bits - f[2 * k] + 1);
			for (size_t op = 0; op < sizeof kOps / sizeof *kOps; op++)
				for (int wide = 1; wide <= 4; wide += 3) {
					NSString *T = [NSString stringWithFormat:@"%s%s", types[t].name, wide == 4 ? "4" : ""];
					NSError *why = nil;
					id<MTLComputePipelineState> p = pipeline(dev, [NSString stringWithFormat:
						@"kernel void k(device const %@ *a [[buffer(0)]], device const %@ *b [[buffer(1)]], device const %@ *c [[buffer(2)]], device %@ *d [[buffer(3)]],\n"
						 "device const uint2 *f [[buffer(4)]], uint i [[thread_position_in_grid]]) { %@ x = a[i], y = b[i], z = c[i]; uint o = f[i / %d].x, n = f[i / %d].y;\n"
						 "d[i] = %s; (void)y; (void)z; (void)o; (void)n; }", T, T, T, T, T, wide == 4 ? 1 : 4, wide == 4 ? 1 : 4, kOps[op]], &why);
					ran++;
					if (!p) {
						printf("%s %s: %s\n", T.UTF8String, kOps[op], why.localizedDescription.UTF8String), bad++;
						continue;
					}
					run(p, nil, kCount / wide);
					int wrong = 0, first = 0;
					for (int k = 0; k < kCount; k++) {
						const uint64_t got = (uint64_t)value(out.contents, k, bits, false);
						const uint64_t want = expected((int)op, value(in[0].contents, k, bits, types[t].isSigned), value(in[1].contents, k, bits, types[t].isSigned),
						                               value(in[2].contents, k, bits, types[t].isSigned), f[k / 4 * 2], f[k / 4 * 2 + 1], bits, types[t].isSigned);
						if (got != want && !wrong++)
							first = k;
					}
					if (wrong)
						printf("%s %s: %d of %d wrong, the first at %d\n", T.UTF8String, kOps[op], wrong, kCount, first), bad++;
				}
		}
		// coherent(device): b = a * 3 + 1 through a coherent buffer, read back after a fence; the same through a coherent texture
		for (int type = 0; type < 3; type++) {
			static const char *const names[] = { "uint", "ushort", "float4" };
			NSError *why = nil;
			id<MTLComputePipelineState> p = pipeline(dev, [NSString stringWithFormat:
				@"kernel void k(coherent(device) device const %s *a [[buffer(0)]], coherent(device) device %s *d [[buffer(3)]], uint i [[thread_position_in_grid]]) {\n"
				 "d[i] = %s(i) * %s(3) + %s(1); atomic_thread_fence(mem_flags::mem_device, memory_order_seq_cst, thread_scope_device); d[i] = d[i] + %s(1); (void)a; }",
				names[type], names[type], names[type], names[type], names[type], names[type]], &why);
			ran++;
			if (!p) {
				printf("coherent %s: %s\n", names[type], why.localizedDescription.UTF8String), bad++;
				continue;
			}
			const int n = type == 2 ? kCount / 2 : kCount;   // (float4: 16 bytes each)
			run(p, nil, n);
			int wrong = 0;
			for (int k = 0; k < n; k++)
				wrong += type == 0 ? ((uint32_t *)out.contents)[k] != (uint32_t)k * 3 + 2 : type == 1 ? ((uint16_t *)out.contents)[k] != (uint16_t)(k * 3 + 2)
				                                                                               : ((float *)out.contents)[4 * k + 2] != k * 3 + 2;
			if (wrong)
				printf("coherent %s: %d of %d wrong\n", names[type], wrong, n), bad++;
		}
		MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR32Uint width:64 height:64 mipmapped:NO];
		td.usage = MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite;
		id<MTLTexture> tex = [dev newTextureWithDescriptor:td];
		NSError *why = nil;
		id<MTLComputePipelineState> p = pipeline(dev, @"kernel void k(texture2d<uint, access::read_write, memory_coherence_device> t [[texture(0)]], device uint *d [[buffer(3)]],\n"
			"uint i [[thread_position_in_grid]]) { uint2 at(i % 64, i / 64); t.write(uint4(i * 7), at); t.fence(); d[i] = t.read(at).x + 1; }", &why);
		ran++;
		int wrong = 0;
		if (p) {
			run(p, tex, kCount);
			for (int k = 0; k < kCount; k++)
				wrong += ((uint32_t *)out.contents)[k] != (uint32_t)k * 7 + 1;
		}
		if (!p || wrong)
			printf("coherent texture: %s, %d wrong\n", p ? "ran" : why.localizedDescription.UTF8String, wrong), bad++;
		printf("int-ops: %d of %d kernels wrong (%s)\n", bad, ran, dev.name.UTF8String);
		return bad != 0;
	}
}
