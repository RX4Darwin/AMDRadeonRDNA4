// all() and any() of bool vectors of two, three and four, against the CPU: every one of six comparisons for 512 pairs of vectors, a kernel for
// each type and size, and three-part ones as kernels use them (a bound check, a mask from memory, isnan, in a loop and in a function).
//   clang -fobjc-arc -framework Metal -framework Foundation test/bool-vector-probe.m -o bool-vector-probe
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

enum { kPairs = 512 };
static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static int gCases, gWrong;

typedef struct { float a[4], b[4]; } Pair;   // small whole numbers, or NaN in the case that asks

static uint32_t bitsOf(const Pair *p, int n) {   // all and any of <, == and >=
	uint32_t less = 0, same = 0, more = 0, whole = (1u << n) - 1;
	for (int k = 0; k < n; k++)
		less |= (uint32_t)(p->a[k] < p->b[k]) << k, same |= (uint32_t)(p->a[k] == p->b[k]) << k, more |= (uint32_t)(p->a[k] >= p->b[k]) << k;
	return (less == whole) | (less != 0) << 1 | (same == whole) << 2 | (same != 0) << 3 | (more == whole) << 4 | (more != 0) << 5;
}

static void run(NSString *name, NSString *body, const Pair *in, uint32_t (^want)(uint32_t i)) {
	NSString *source = [@"#include <metal_stdlib>\nusing namespace metal;\nstruct Pair { float a[4], b[4]; };\n" stringByAppendingString:body];
	NSError *error = nil;
	NSString *why = nil;
	id<MTLLibrary> library = [gDevice newLibraryWithSource:source options:nil error:&error];
	id<MTLFunction> f = [library newFunctionWithName:@"probe"];
	id<MTLComputePipelineState> p = f ? [gDevice newComputePipelineStateWithFunction:f error:&error] : nil;
	if (!p)
		why = error.localizedDescription ?: @"no pipeline";
	else {
		id<MTLBuffer> from = [gDevice newBufferWithBytes:in length:kPairs * sizeof(Pair) options:MTLResourceStorageModeShared];
		id<MTLBuffer> to = [gDevice newBufferWithLength:kPairs * 4 options:MTLResourceStorageModeShared];
		memset(to.contents, 0xa5, kPairs * 4);
		id<MTLCommandBuffer> cb = [gQueue commandBuffer];
		id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
		[e setComputePipelineState:p];
		[e setBuffer:from offset:0 atIndex:0];
		[e setBuffer:to offset:0 atIndex:1];
		[e dispatchThreads:MTLSizeMake(8, 8, 8) threadsPerThreadgroup:MTLSizeMake(4, 4, 4)];
		[e endEncoding];
		dispatch_semaphore_t done = dispatch_semaphore_create(0);
		[cb addCompletedHandler:^(id<MTLCommandBuffer> b) { (void)b; dispatch_semaphore_signal(done); }];
		[cb commit];
		if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC))) {
			printf("%s: did not finish within 10 s: stopped\n", name.UTF8String);
			exit(1);
		}
		if (cb.status != MTLCommandBufferStatusCompleted)
			why = cb.error.localizedDescription ?: @"failed";
		const uint32_t *got = to.contents;
		for (uint32_t i = 0; i < kPairs && !why; i++)
			if (got[i] != want(i))
				why = [NSString stringWithFormat:@"%u: 0x%x, not 0x%x", i, got[i], want(i)];
	}
	gCases++, gWrong += why != nil;
	printf("%-28s %s%s\n", name.UTF8String, why ? "FAIL  " : "ok", why ? why.UTF8String : "");
}

int main(void) {
	setvbuf(stdout, NULL, _IOLBF, 0);
	@autoreleasepool {
		gDevice = MTLCreateSystemDefaultDevice();
		gQueue = [gDevice newCommandQueue];
		printf("%s\n", gDevice.name.UTF8String);
		static Pair in[kPairs], nans[kPairs];
		uint32_t seed = 1;
		for (int i = 0; i < kPairs; i++)
			for (int k = 0; k < 4; k++) {
				seed = seed * 1664525 + 1013904223;
				in[i].a[k] = (float)(seed >> 28 & 3), in[i].b[k] = i % 8 ? (float)(seed >> 24 & 3) : in[i].a[k];
				nans[i].a[k] = i >> k & 1 ? NAN : 1, nans[i].b[k] = i >> (k + 4) & 1 ? NAN : 1;
			}
		NSString *const id3 = @"uint3 at [[thread_position_in_grid]]", *const flat = @"const uint i = at.x + 8 * at.y + 64 * at.z;";
		NSString *const args = [@"device const Pair *in [[buffer(0)]], device uint *out [[buffer(1)]], " stringByAppendingString:id3];
		for (NSString *type in @[ @"float", @"half", @"int", @"uint", @"short", @"ushort", @"char", @"uchar" ])
			for (int n = 2; n <= 4; n++) {
				NSMutableString *a = [NSMutableString string], *b = [NSMutableString string];
				for (int k = 0; k < n; k++)
					[a appendFormat:@"%s%@(in[i].a[%d])", k ? ", " : "", type, k], [b appendFormat:@"%s%@(in[i].b[%d])", k ? ", " : "", type, k];
				run([NSString stringWithFormat:@"%@%d", type, n],
				    [NSString stringWithFormat:@"kernel void probe(%@) { %@ const %@%d a(%@), b(%@);\n"
				                               "out[i] = uint(all(a < b)) | uint(any(a < b)) << 1 | uint(all(a == b)) << 2 | uint(any(a == b)) << 3 | uint(all(a >= b)) << 4 | uint(any(a >= b)) << 5; }",
				                               args, flat, type, n, a, b],
				    in, ^(uint32_t i) { return bitsOf(&in[i], n); });
			}
		run(@"a bound check", [NSString stringWithFormat:@"kernel void probe(%@) { %@ out[i] = all(at < uint3(5, 6, 7)) ? 7 : any(at == uint3(7)) ? 8 : 9; }", args, flat], in, ^uint32_t(uint32_t i) {
			const uint32_t x = i & 7, y = i >> 3 & 7, z = i >> 6;
			return x < 5 && y < 6 && z < 7 ? 7 : x == 7 || y == 7 || z == 7 ? 8 : 9;
		});
		run(@"isnan of three", [NSString stringWithFormat:@"kernel void probe(%@) { %@ const float3 a(in[i].a[0], in[i].a[1], in[i].a[2]); out[i] = uint(any(isnan(a))) | uint(all(isnan(a))) << 1; }", args, flat],
		    nans, ^uint32_t(uint32_t i) { return ((i & 7) != 0) | ((i & 7) == 7) << 1; });
		run(@"a bool3 from memory", [NSString stringWithFormat:@"kernel void probe(%@) { %@ bool3 m(in[i].a[0] != 0, in[i].a[1] != 0, in[i].a[2] != 0); m = !m; out[i] = uint(any(m)) | uint(all(m)) << 1; }", args, flat],
		    in, ^uint32_t(uint32_t i) {
			const int zero = !in[i].a[0] + !in[i].a[1] + !in[i].a[2];
			return (zero != 0) | (zero == 3) << 1;
		});
		run(@"in a loop", [NSString stringWithFormat:@"kernel void probe(%@) { %@ uint3 p = at; uint n = 0; while (all(p < uint3(8)) && n < 9) { p += uint3(1, 2, 1); n++; } out[i] = n; }", args, flat],
		    in, ^uint32_t(uint32_t i) {
			uint32_t x = i & 7, y = i >> 3 & 7, z = i >> 6, n = 0;
			while (x < 8 && y < 8 && z < 8)
				x++, y += 2, z++, n++;
			return n;
		});
		run(@"in a function", [NSString stringWithFormat:@"static bool __attribute__((noinline)) inside(float3 a, float3 lo, float3 hi) { return all(a >= lo) && all(a <= hi); }\n"
		                                                  "kernel void probe(%@) { %@ out[i] = inside(float3(at), float3(1), float3(6, 5, 4)); }", args, flat], in, ^uint32_t(uint32_t i) {
			const uint32_t x = i & 7, y = i >> 3 & 7, z = i >> 6;
			return x >= 1 && x <= 6 && y >= 1 && y <= 5 && z >= 1 && z <= 4;
		});
		printf("%d of %d cases wrong\n", gWrong, gCases);
	}
	return gWrong != 0;
}
