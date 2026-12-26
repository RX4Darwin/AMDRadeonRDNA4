// SIMD- and quad-group functions of kernels (src/gpubundle/helpers/air2amdgpu/air2amdgpu.cpp simdOp, matrixMemory), each against what Metal's specification says,
// computed here; full groups of 32. clang -fobjc-arc test/simd-ops-probe.m -framework Metal -framework Foundation -framework CoreGraphics
#import <Metal/Metal.h>
#include <math.h>

static id<MTLDevice> dev;
static id<MTLLibrary> lib;
static int wrong;
enum { kLanes = 64 };

static NSString *kernelText(NSString *name, NSString *type, NSString *expression)
{
	return [NSString stringWithFormat:@"kernel void %@(device const %@ *in [[buffer(0)]], device %@ *out [[buffer(1)]], uint i [[thread_position_in_grid]],"
	                                   " uint l [[thread_index_in_simdgroup]], uint q [[quadgroup_index_in_threadgroup]], uint ql [[thread_index_in_quadgroup]],"
	                                   " uint dn [[dispatch_simdgroups_per_threadgroup]], uint dq [[dispatch_quadgroups_per_threadgroup]])"
	                                   " { %@ x = in[i]; out[i] = %@(%@); }\n", name, type, type, type, type, expression];
}
typedef double (^Want)(const double *x, int i);   // x: the lanes' values, i: the lane, from 0 over both groups
struct Case { const char *expression; Want want; };

static double fold(const double *x, int from, int n, double (^f)(double, double)) { double r = x[from]; for (int k = 1; k < n; k++) r = f(r, x[from + k]); return r; }

int main(void)
{
	@autoreleasepool {
		dev = MTLCreateSystemDefaultDevice();
		double (^add)(double, double) = ^(double a, double b) { return a + b; }, (^mul)(double, double) = ^(double a, double b) { return a * b; };
		double (^lo)(double, double) = ^(double a, double b) { return fmin(a, b); }, (^hi)(double, double) = ^(double a, double b) { return fmax(a, b); };
		struct Case cases[] = {
			{ "simd_sum(x)", ^(const double *x, int i) { return fold(x, i & ~31, 32, add); } },
			{ "simd_min(x)", ^(const double *x, int i) { return fold(x, i & ~31, 32, lo); } },
			{ "simd_max(x)", ^(const double *x, int i) { return fold(x, i & ~31, 32, hi); } },
			{ "simd_product(x)", ^(const double *x, int i) { return fold(x, i & ~31, 32, mul); } },
			{ "simd_prefix_inclusive_product(x)", ^(const double *x, int i) { return fold(x, i & ~31, (i & 31) + 1, mul); } },
			{ "simd_prefix_exclusive_product(x)", ^(const double *x, int i) { return i & 31 ? fold(x, i & ~31, i & 31, mul) : 1.0; } },
			{ "simd_prefix_inclusive_sum(x)", ^(const double *x, int i) { return fold(x, i & ~31, (i & 31) + 1, add); } },
			{ "simd_prefix_exclusive_sum(x)", ^(const double *x, int i) { return i & 31 ? fold(x, i & ~31, i & 31, add) : 0.0; } },
			{ "quad_sum(x)", ^(const double *x, int i) { return fold(x, i & ~3, 4, add); } },
			{ "quad_min(x)", ^(const double *x, int i) { return fold(x, i & ~3, 4, lo); } },
			{ "quad_max(x)", ^(const double *x, int i) { return fold(x, i & ~3, 4, hi); } },
			{ "quad_product(x)", ^(const double *x, int i) { return fold(x, i & ~3, 4, mul); } },
			{ "quad_prefix_inclusive_sum(x)", ^(const double *x, int i) { return fold(x, i & ~3, (i & 3) + 1, add); } },
			{ "quad_prefix_exclusive_sum(x)", ^(const double *x, int i) { return i & 3 ? fold(x, i & ~3, i & 3, add) : 0.0; } },
			{ "quad_prefix_inclusive_product(x)", ^(const double *x, int i) { return fold(x, i & ~3, (i & 3) + 1, mul); } },
			{ "quad_prefix_exclusive_product(x)", ^(const double *x, int i) { return i & 3 ? fold(x, i & ~3, i & 3, mul) : 1.0; } },
			{ "quad_shuffle_up(x, ushort(1))", ^(const double *x, int i) { return i & 3 ? x[i - 1] : x[i]; } },
			{ "quad_shuffle_down(x, ushort(1))", ^(const double *x, int i) { return (i & 3) < 3 ? x[i + 1] : x[i]; } },
			{ "quad_shuffle_rotate_up(x, ushort(1))", ^(const double *x, int i) { return x[(i & ~3) + ((i - 1) & 3)]; } },
			{ "quad_shuffle_rotate_down(x, ushort(1))", ^(const double *x, int i) { return x[(i & ~3) + ((i + 1) & 3)]; } },
			{ "quad_broadcast_first(x)", ^(const double *x, int i) { return x[i & ~3]; } },
			{ "simd_broadcast_first(V(T(1), x)).y", ^(const double *x, int i) { return x[i & ~31]; } },
			{ "T(quad_any(x > T(60)))", ^(const double *x, int i) { return fold(x, i & ~3, 4, hi) > 60 ? 1.0 : 0.0; } },
			{ "T(quad_all(x > T(20)))", ^(const double *x, int i) { return fold(x, i & ~3, 4, lo) > 20 ? 1.0 : 0.0; } },
			{ "simd_sum(V(T(1), x)).y", ^(const double *x, int i) { return fold(x, i & ~31, 32, add); } },
			{ "simd_min(V(T(1), x)).y", ^(const double *x, int i) { return fold(x, i & ~31, 32, lo); } },
			{ "simd_product(V(T(1), x)).y", ^(const double *x, int i) { return fold(x, i & ~31, 32, mul); } },
			{ "quad_sum(V(T(1), x)).y", ^(const double *x, int i) { return fold(x, i & ~3, 4, add); } },
			{ "quad_shuffle(x, ushort(3 - ql))", ^(const double *x, int i) { return x[i ^ 3]; } },
			{ "simd_shuffle_rotate_up(x, ushort(5))", ^(const double *x, int i) { return x[(i & ~31) + ((i - 5) & 31)]; } },
			{ "simd_shuffle_rotate_down(x, ushort(5))", ^(const double *x, int i) { return x[(i & ~31) + ((i + 5) & 31)]; } },
			{ "simd_shuffle_and_fill_up(x, T(x + T(3)), ushort(7))", ^(const double *x, int i) { const int l = i & 31, b = i & ~31; return l >= 7 ? x[i - 7] : x[b + l - 7 + 32] + 3; } },
			{ "simd_shuffle_and_fill_down(x, T(x + T(3)), ushort(7))", ^(const double *x, int i) { const int l = i & 31, b = i & ~31; return l + 7 < 32 ? x[i + 7] : x[b + l + 7 - 32] + 3; } },
			{ "simd_shuffle_and_fill_up(x, T(x + T(3)), ushort(3), ushort(8))", ^(const double *x, int i) { const int l = i & 7, b = i & ~7; return l >= 3 ? x[i - 3] : x[b + l - 3 + 8] + 3; } },
			{ "simd_shuffle_and_fill_down(x, T(x + T(3)), ushort(3), ushort(8))", ^(const double *x, int i) { const int l = i & 7, b = i & ~7; return l + 3 < 8 ? x[i + 3] : x[b + l + 3 - 8] + 3; } },
			{ "quad_shuffle_and_fill_up(x, T(x + T(3)), ushort(1))", ^(const double *x, int i) { const int l = i & 3, b = i & ~3; return l >= 1 ? x[i - 1] : x[b + 3] + 3; } },
			{ "quad_shuffle_and_fill_down(x, T(x + T(3)), ushort(3))", ^(const double *x, int i) { const int l = i & 3, b = i & ~3; return l + 3 < 4 ? x[i + 3] : x[b + l - 1] + 3; } },
			{ "quad_shuffle_and_fill_up(x, T(x + T(3)), ushort(1), ushort(2))", ^(const double *x, int i) { return i & 1 ? x[i - 1] : x[i + 1] + 3; } },
			{ "quad_shuffle_and_fill_down(V(T(1), x), V(T(1), x + T(3)), ushort(1)).y", ^(const double *x, int i) { return (i & 3) < 3 ? x[i + 1] : x[i - 3] + 3; } },
			{ "T(popcount(uint(ulong(simd_active_threads_mask()))))", ^(const double *x, int i) { return 32.0; } },
			{ "T(ushort(quad_active_threads_mask()))", ^(const double *x, int i) { return 15.0; } },
			{ "T(dn * 10 + dq)", ^(const double *x, int i) { return 36.0; } },   // groups of 64
			{ "T(q % 100)", ^(const double *x, int i) { return (double)(i / 4 % 100); } },
			{ "T(ql + l)", ^(const double *x, int i) { return (double)(i % 4 + i % 32); } },
			{ "T(rotations[l & 1][ql] + many[(i * 7) % 300])", ^(const double *x, int i) {
				 static const int r[2][4] = { { 13, 15, 26, 6 }, { 17, 29, 16, 24 } }; return (double)(r[i & 1][i & 3] + (i * 7 % 300) % 90); } },
		};
		const char *types[] = { "float", "half", "int", "uint", "short", "ushort", "char", "uchar" };
		const int nc = sizeof cases / sizeof *cases, nt = sizeof types / sizeof *types;
		NSMutableString *source = [@"#include <metal_stdlib>\nusing namespace metal;\nconstant int rotations[2][4] = {{13, 15, 26, 6}, {17, 29, 16, 24}};\nconstant int many[300] = {" mutableCopy];
		for (int i = 0; i < 300; i++)
			[source appendFormat:@"%d,", i % 90];
		[source appendString:@"};\n"];
		for (int t = 0; t < nt; t++)
			for (int c = 0; c < nc; c++)
				[source appendString:[[kernelText([NSString stringWithFormat:@"k%d_%d", t, c], @(types[t]), @(cases[c].expression))
				                         stringByReplacingOccurrencesOfString:@"T(" withString:[NSString stringWithFormat:@"%s(", types[t]]]
				                         stringByReplacingOccurrencesOfString:@"V(" withString:[NSString stringWithFormat:@"%s2(", types[t]]]];
		[source appendString:@"kernel void matrices(device const float *p [[buffer(0)]], device float *q [[buffer(1)]]) { simdgroup_float8x8 a, b, c;"
		                      " simdgroup_load(a, p, 32); simdgroup_load(b, p, 32, ulong2(5, 6), true); c = simdgroup_float8x8(2.0f);"
		                      " simdgroup_store(a, q, 32, ulong2(3, 1), false); simdgroup_store(b, q, 32, ulong2(16, 0), false); simdgroup_store(a, q, 32, ulong2(2, 16), true);"
		                      " simdgroup_multiply(c, a, b); simdgroup_store(c, q, 32, ulong2(16, 16)); }\n"];
		[source appendString:@"kernel void atomics(device atomic_uint *u [[buffer(0)]], device atomic_float *f [[buffer(1)]], texture2d<uint, access::read_write> x [[texture(0)]],"
		                      " uint i [[thread_position_in_grid]]) { uint seen = atomic_load_explicit(u, memory_order_relaxed);"
		                      " while (!atomic_compare_exchange_weak_explicit(u, &seen, seen + 3, memory_order_relaxed, memory_order_relaxed)) {}"
		                      " float was = atomic_load_explicit(f, memory_order_relaxed);"
		                      " while (!atomic_compare_exchange_weak_explicit(f, &was, was + 1.5f, memory_order_relaxed, memory_order_relaxed)) {}"
		                      " atomic_fetch_add_explicit(f + 1, 0.5f, memory_order_relaxed);"
		                      " x.atomic_fetch_add(uint2(i % 4, 1), uint4(i)); x.atomic_fetch_max(uint2(0, 2), uint4(i)); }\n"];
		NSError *why = nil;
		lib = [dev newLibraryWithSource:source options:nil error:&why];
		if (!lib)
			return NSLog(@"%@", why), 2;
		id<MTLCommandQueue> queue = [dev newCommandQueue];
		int ran = 0;
		for (int t = 0; t < nt; t++)
			for (int c = 0; c < nc; c++) @autoreleasepool {
				id<MTLComputePipelineState> p = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:[NSString stringWithFormat:@"k%d_%d", t, c]] error:&why];
				if (!p) {
					wrong++, printf("%s, %s: %s\n", cases[c].expression, types[t], why.localizedDescription.UTF8String);
					continue;
				}
				const char *n = types[t];
				const BOOL product = strstr(cases[c].expression, "product") != NULL, bf = !strcmp(n, "bfloat"), hf = !strcmp(n, "half");
				const int size = !strcmp(n, "float") || strstr(n, "int") == n || !strcmp(n, "uint") ? 4 : strstr(n, "char") ? 1 : 2;
				id<MTLBuffer> in = [dev newBufferWithLength:kLanes * 4 options:0], out = [dev newBufferWithLength:kLanes * 4 options:0];
				double x[kLanes], got[kLanes];
				for (int i = 0; i < kLanes; i++) {
					x[i] = product ? (i % 7 == 3 ? 2 : 1) : (i * 5 + 3) % 4;
					if (!strstr(cases[c].expression, "sum") && !product) x[i] = (i * 37 + 11) % 100;
					void *at = (char *)in.contents + i * size;
					if (!strcmp(n, "float")) *(float *)at = (float)x[i];
					else if (hf) *(_Float16 *)at = (_Float16)x[i];
					else if (bf) { float f = (float)x[i]; uint32_t w; memcpy(&w, &f, 4); *(uint16_t *)at = w >> 16; }
					else if (size == 4) *(int *)at = (int)x[i];
					else if (size == 2) *(short *)at = (short)x[i];
					else *(char *)at = (char)x[i];
				}
				id<MTLCommandBuffer> cb = [queue commandBuffer];
				id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
				[e setComputePipelineState:p], [e setBuffer:in offset:0 atIndex:0], [e setBuffer:out offset:0 atIndex:1];
				[e dispatchThreads:MTLSizeMake(kLanes, 1, 1) threadsPerThreadgroup:MTLSizeMake(kLanes, 1, 1)];
				[e endEncoding], [cb commit], [cb waitUntilCompleted];
				ran++;
				for (int i = 0; i < kLanes; i++) {
					const void *at = (char *)out.contents + i * size;
					got[i] = !strcmp(n, "float") ? *(float *)at : hf ? (double)*(_Float16 *)at : size == 4 ? *(int *)at : size == 2 ? *(short *)at : *(signed char *)at;
					if (bf) { uint32_t w = (uint32_t)*(uint16_t *)at << 16; float f; memcpy(&f, &w, 4); got[i] = f; }
					double want = cases[c].want(x, i);
					if (!strcmp(n, "uchar") || !strcmp(n, "char")) want = (signed char)(long long)want;
					if (!strcmp(n, "float") || hf || bf ? fabs(got[i] - want) > 0 : got[i] != want) {
						wrong++, printf("%s, %s, lane %d: %g, not %g\n", cases[c].expression, n, i, got[i], want);
						break;
					}
				}
			}
		id<MTLComputePipelineState> m = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"matrices"] error:&why];
		id<MTLBuffer> p = [dev newBufferWithLength:4096 options:0], q = [dev newBufferWithLength:4096 options:0];
		float *a = p.contents, *r = q.contents, want[1024] = { 0 };
		for (int i = 0; i < 1024; i++) a[i] = (i * 13) % 17;
		for (int y = 0; y < 8; y++)
			for (int x = 0; x < 8; x++) {
				want[(y + 1) * 32 + x + 3] = a[y * 32 + x], want[y * 32 + x + 16] = a[(x + 6) * 32 + y + 5], want[(x + 16) * 32 + y + 2] = a[y * 32 + x];
				for (int k = 0; k < 8; k++) want[(y + 16) * 32 + x + 16] += a[y * 32 + k] * a[(x + 6) * 32 + k + 5];
			}
		if (m) {
			id<MTLCommandBuffer> cb = [queue commandBuffer];
			id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
			[e setComputePipelineState:m], [e setBuffer:p offset:0 atIndex:0], [e setBuffer:q offset:0 atIndex:1];
			[e dispatchThreads:MTLSizeMake(32, 1, 1) threadsPerThreadgroup:MTLSizeMake(32, 1, 1)];
			[e endEncoding], [cb commit], [cb waitUntilCompleted], ran++;
			for (int i = 0; i < 1024; i++)
				if (r[i] != want[i]) { wrong++, printf("matrices at %d, %d: %g, not %g\n", i / 32, i % 32, r[i], want[i]); break; }
		} else {
			wrong++, printf("matrices: %s\n", why.localizedDescription.UTF8String);
		}
		// Compare-exchange loops, atomic<float>, a texture's atomics: 64 threads
		id<MTLComputePipelineState> at = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"atomics"] error:&why];
		if (at) {
			MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR32Uint width:4 height:4 mipmapped:NO];
			d.usage = MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite | (MTLTextureUsage)0x20;   // (MTLTextureUsageShaderAtomic)
			d.storageMode = MTLStorageModePrivate;
			id<MTLTexture> x = [dev newTextureWithDescriptor:d];
			id<MTLBuffer> u = [dev newBufferWithLength:4096 options:0], f = [dev newBufferWithLength:4096 options:0], back = [dev newBufferWithLength:1024 options:0];
			id<MTLCommandBuffer> cb = [queue commandBuffer];
			id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
			[b copyFromBuffer:u sourceOffset:1024 sourceBytesPerRow:256 sourceBytesPerImage:1024 sourceSize:MTLSizeMake(4, 4, 1)
			        toTexture:x destinationSlice:0 destinationLevel:0 destinationOrigin:MTLOriginMake(0, 0, 0)];
			[b endEncoding];
			id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
			[e setComputePipelineState:at], [e setBuffer:u offset:0 atIndex:0], [e setBuffer:f offset:0 atIndex:1], [e setTexture:x atIndex:0];
			[e dispatchThreads:MTLSizeMake(64, 1, 1) threadsPerThreadgroup:MTLSizeMake(32, 1, 1)];
			[e endEncoding];
			b = [cb blitCommandEncoder];
			[b copyFromTexture:x sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(4, 4, 1)
			          toBuffer:back destinationOffset:0 destinationBytesPerRow:256 destinationBytesPerImage:1024];
			[b endEncoding], [cb commit], [cb waitUntilCompleted], ran++;
			const uint32_t *t = back.contents;
			const float *g = f.contents;
			if (*(uint32_t *)u.contents != 192 || g[0] != 96 || g[1] != 32)
				wrong++, printf("atomics: %u, %g, %g, not 192, 96, 32\n", *(uint32_t *)u.contents, g[0], g[1]);
			if (t[64] != 480 || t[65] != 496 || t[66] != 512 || t[67] != 528 || t[128] != 63)
				wrong++, printf("texture atomics: %u %u %u %u, %u, not 480 496 512 528, 63\n", t[64], t[65], t[66], t[67], t[128]);
		} else {
			wrong++, printf("atomics: %s\n", why.localizedDescription.UTF8String);
		}
		printf("simd-ops: %d kernels ran, %d wrong (%s)\n", ran, wrong, dev.name.UTF8String);
	}
	return wrong != 0;
}
