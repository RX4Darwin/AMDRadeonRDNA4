// SIMD- and quad-group functions of kernels (tools/metal/m3/air2amdgpu.cpp simdOp, matrixMemory), each against what Metal's specification says,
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
	                                   " uint l [[thread_index_in_simdgroup]], uint q [[quadgroup_index_in_threadgroup]], uint ql [[thread_index_in_quadgroup]])"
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
			{ "quad_shuffle(x, ushort(3 - ql))", ^(const double *x, int i) { return x[i ^ 3]; } },
			{ "simd_shuffle_rotate_up(x, ushort(5))", ^(const double *x, int i) { return x[(i & ~31) + ((i - 5) & 31)]; } },
			{ "simd_shuffle_rotate_down(x, ushort(5))", ^(const double *x, int i) { return x[(i & ~31) + ((i + 5) & 31)]; } },
			{ "simd_shuffle_and_fill_up(x, T(x + T(3)), ushort(7))", ^(const double *x, int i) { const int l = i & 31, b = i & ~31; return l >= 7 ? x[i - 7] : x[b + l - 7 + 32] + 3; } },
			{ "simd_shuffle_and_fill_down(x, T(x + T(3)), ushort(7))", ^(const double *x, int i) { const int l = i & 31, b = i & ~31; return l + 7 < 32 ? x[i + 7] : x[b + l + 7 - 32] + 3; } },
			{ "simd_shuffle_and_fill_up(x, T(x + T(3)), ushort(3), ushort(8))", ^(const double *x, int i) { const int l = i & 7, b = i & ~7; return l >= 3 ? x[i - 3] : x[b + l - 3 + 8] + 3; } },
			{ "simd_shuffle_and_fill_down(x, T(x + T(3)), ushort(3), ushort(8))", ^(const double *x, int i) { const int l = i & 7, b = i & ~7; return l + 3 < 8 ? x[i + 3] : x[b + l + 3 - 8] + 3; } },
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
				[source appendString:[kernelText([NSString stringWithFormat:@"k%d_%d", t, c], @(types[t]), @(cases[c].expression))
				                         stringByReplacingOccurrencesOfString:@"T(" withString:[NSString stringWithFormat:@"%s(", types[t]]]];
		[source appendString:@"kernel void matrices(device const float *p [[buffer(0)]], device float *q [[buffer(1)]]) { simdgroup_float8x8 a, b, c;"
		                      " simdgroup_load(a, p, 32); simdgroup_load(b, p, 32, ulong2(5, 6), true); c = simdgroup_float8x8(2.0f);"
		                      " simdgroup_store(a, q, 32, ulong2(3, 1), false); simdgroup_store(b, q, 32, ulong2(16, 0), false); simdgroup_store(a, q, 32, ulong2(2, 16), true);"
		                      " simdgroup_multiply(c, a, b); simdgroup_store(c, q, 32, ulong2(16, 16)); }\n"];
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
		printf("simd-ops: %d kernels ran, %d wrong (%s)\n", ran, wrong, dev.name.UTF8String);
	}
	return wrong != 0;
}
