// metal-bench: the Metal workloads other macOS RDNA 4 drivers publish numbers for, measured the same way on ours, so the
// results can be put side by side: device creation, submit latency, compute and blit bandwidth, draw-call cost, matrix maths.
// Medians over 3 warm-up + 7 measured rounds. Bandwidth counts bytes read + bytes written. Run on the card:
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/metal-bench.m -o metal-bench
//   metal-bench [only=<name>] [rounds=N] [private] [wc]   (N measured rounds, 7 by default: more to profile one test;
//   private: the GEMMs read and write Private (VRAM) buffers instead of Shared ones)
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <mach/mach_time.h>
#include <stdlib.h>
#include <sys/resource.h>

static double now(void) {
	static mach_timebase_info_data_t tb;
	if (!tb.denom)
		mach_timebase_info(&tb);
	return (double)mach_absolute_time() * tb.numer / tb.denom / 1e9;
}
static double cpuSeconds(void) {
	struct rusage u;
	getrusage(RUSAGE_SELF, &u);
	return u.ru_utime.tv_sec + u.ru_stime.tv_sec + (u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6;
}
static int cmp(const void *a, const void *b) {
	const double x = *(const double *)a, y = *(const double *)b;
	return x < y ? -1 : x > y;
}
static double median(double *v, int n) {
	qsort(v, n, sizeof *v, cmp);
	return v[n / 2];
}
static const char *gOnly;
static int gRounds = 7;
static bool want(const char *name) { return !gOnly || strstr(name, gOnly); }

// One round's GPU time: the command buffer's own GPU start/end when the driver reports them, else wall time around commit+wait.
static double gpuTime(id<MTLCommandBuffer> cb, double wall) {
	const double t = cb.GPUEndTime - cb.GPUStartTime;
	return t > 0 ? t : wall;
}

static NSString *const kSource = @
	"#include <metal_stdlib>\n"
	"using namespace metal;\n"
	"kernel void copy4(device const uint4 *src [[buffer(0)]], device uint4 *dst [[buffer(1)]], uint i [[thread_position_in_grid]])\n"
	"{ dst[i] = src[i]; }\n"
	// C = A x B, n x n, one thread per C element, 16x16 tiles through threadgroup memory.
	"template <typename T> void gemm(device const T *a, device const T *b, device T *c, constant uint &n,\n"
	"                                threadgroup T *ta, threadgroup T *tb, uint2 g, uint2 l) {\n"
	"  float acc = 0;\n"
	"  for (uint k0 = 0; k0 < n; k0 += 16) {\n"
	"    ta[l.y * 16 + l.x] = a[g.y * n + k0 + l.x];\n"
	"    tb[l.y * 16 + l.x] = b[(k0 + l.y) * n + g.x];\n"
	"    threadgroup_barrier(mem_flags::mem_threadgroup);\n"
	"    for (uint k = 0; k < 16; k++) acc += float(ta[l.y * 16 + k]) * float(tb[k * 16 + l.x]);\n"
	"    threadgroup_barrier(mem_flags::mem_threadgroup);\n"
	"  }\n"
	"  c[g.y * n + g.x] = T(acc);\n"
	"}\n"
	"kernel void gemm_f32(device const float *a [[buffer(0)]], device const float *b [[buffer(1)]], device float *c [[buffer(2)]],\n"
	"                     constant uint &n [[buffer(3)]], uint2 g [[thread_position_in_grid]], uint2 l [[thread_position_in_threadgroup]])\n"
	"{ threadgroup float ta[256], tb[256]; gemm(a, b, c, n, ta, tb, g, l); }\n"
	"kernel void gemm_f16(device const half *a [[buffer(0)]], device const half *b [[buffer(1)]], device half *c [[buffer(2)]],\n"
	"                     constant uint &n [[buffer(3)]], uint2 g [[thread_position_in_grid]], uint2 l [[thread_position_in_threadgroup]])\n"
	"{ threadgroup half ta[256], tb[256]; gemm(a, b, c, n, ta, tb, g, l); }\n"
	// Peak arithmetic: 8 independent FMA chains of 512 steps a thread, no memory traffic but one store.
	"kernel void alu(device float *o [[buffer(0)]], uint i [[thread_position_in_grid]]) {\n"
	"  float a0 = i, a1 = a0 + 1, a2 = a0 + 2, a3 = a0 + 3, a4 = a0 + 4, a5 = a0 + 5, a6 = a0 + 6, a7 = a0 + 7;\n"
	"  for (int k = 0; k < 512; k++) { a0 = fma(a0, 0.999f, 0.5f); a1 = fma(a1, 0.999f, 0.5f); a2 = fma(a2, 0.999f, 0.5f);\n"
	"    a3 = fma(a3, 0.999f, 0.5f); a4 = fma(a4, 0.999f, 0.5f); a5 = fma(a5, 0.999f, 0.5f); a6 = fma(a6, 0.999f, 0.5f);\n"
	"    a7 = fma(a7, 0.999f, 0.5f); }\n"
	"  o[i] = a0 + a1 + a2 + a3 + a4 + a5 + a6 + a7; }\n"
	"struct V { float4 p [[position]]; };\n"
	"vertex V vtx(uint v [[vertex_id]], constant float2 &o [[buffer(0)]])\n"
	"{ V r; r.p = float4(float2((v & 1) ? 0.01 : -0.01, (v & 2) ? 0.01 : -0.01) + o, 0, 1); return r; }\n"
	"fragment half4 frag() { return half4(1, 0.5, 0, 1); }\n";

static bool gPrivate, gWc;

int main(int argc, char **argv) {
	@autoreleasepool {
		for (int i = 1; i < argc; i++)
			if (!strncmp(argv[i], "only=", 5))
				gOnly = argv[i] + 5;
			else if (!strcmp(argv[i], "wc"))
				gWc = 1;
			else if (!strcmp(argv[i], "private"))
				gPrivate = true;
			else if (!strncmp(argv[i], "rounds=", 7))
				gRounds = atoi(argv[i] + 7) > 0 && atoi(argv[i] + 7) <= 1000 ? atoi(argv[i] + 7) : 7;
		const double c0 = cpuSeconds(), t0 = now();
		id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
		id<MTLCommandQueue> q = [dev newCommandQueue];
		const double initWall = now() - t0, initCPU = cpuSeconds() - c0;
		printf("device: %s\n", dev.name.UTF8String);
		if (want("init"))
			printf("%-22s %8.2f ms wall, %.2f ms CPU\n", "device init", initWall * 1e3, initCPU * 1e3);
		NSError *err = nil;
		id<MTLLibrary> lib = [dev newLibraryWithSource:kSource options:nil error:&err];
		if (!lib) {
			printf("compile failed: %s\n", err.description.UTF8String);
			return 1;
		}
		enum { kWarm = 3 };
		const int kRounds = gRounds;
		double v[1000];

		if (want("submit")) {   // empty command buffers, commit to completion
			enum { kN = 500 };
			static double lat[kN];
			for (int i = 0; i < 20; i++) {
				id<MTLCommandBuffer> cb = [q commandBuffer];
				[cb commit];
				[cb waitUntilCompleted];
			}
			const double cs = cpuSeconds();
			for (int i = 0; i < kN; i++) {
				const double s = now();
				id<MTLCommandBuffer> cb = [q commandBuffer];
				[cb commit];
				[cb waitUntilCompleted];
				lat[i] = now() - s;
			}
			const double cpu = cpuSeconds() - cs;
			qsort(lat, kN, sizeof *lat, cmp);
			printf("%-22s p50 %.1f us, p95 %.1f us, p99 %.1f us, CPU %.2f ms for %d\n", "submit latency", lat[kN / 2] * 1e6,
			       lat[kN * 95 / 100] * 1e6, lat[kN * 99 / 100] * 1e6, cpu * 1e3, kN);
		}

		id<MTLComputePipelineState> copy = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"copy4"] error:&err];
		// The sweep_* sizes: copies whose two buffers fit the 8 MiB L2, the 64 MiB Infinity Cache (MALL), or neither.
		const struct { const char *name; size_t bytes; int n; } computes[] = { { "compute_100x4MiB", 4 << 20, 100 },
			                                                                     { "compute_10x256MiB", 256 << 20, 10 },
			                                                                     { "sweep_2MiB", 2 << 20, 100 },  { "sweep_8MiB", 8 << 20, 50 },
			                                                                     { "sweep_16MiB", 16 << 20, 50 }, { "sweep_24MiB", 24 << 20, 40 },
			                                                                     { "sweep_48MiB", 48 << 20, 20 }, { "sweep_128MiB", 128 << 20, 10 } };
		for (int k = 0; k < (int)(sizeof computes / sizeof *computes); k++) {
			if (!strncmp(computes[k].name, "sweep", 5) && !(gOnly && strstr(computes[k].name, gOnly)))
				continue;   // (only when asked: only=sweep)
			if (!want(computes[k].name))
				continue;
			const size_t bytes = computes[k].bytes;
			id<MTLBuffer> a = [dev newBufferWithLength:bytes options:MTLResourceStorageModePrivate];
			id<MTLBuffer> b = [dev newBufferWithLength:bytes options:MTLResourceStorageModePrivate];
			double cpu = 0;
			for (int r = 0; r < kWarm + kRounds; r++) {
				const double cs = cpuSeconds(), s = now();
				id<MTLCommandBuffer> cb = [q commandBuffer];
				id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
				[e setComputePipelineState:copy];
				for (int i = 0; i < computes[k].n; i++) {
					[e setBuffer:(i & 1) ? b : a offset:0 atIndex:0];
					[e setBuffer:(i & 1) ? a : b offset:0 atIndex:1];
					[e dispatchThreads:MTLSizeMake(bytes / 16, 1, 1) threadsPerThreadgroup:MTLSizeMake(256, 1, 1)];
				}
				[e endEncoding];
				[cb commit];
				[cb waitUntilCompleted];
				if (r >= kWarm)
					v[r - kWarm] = gpuTime(cb, now() - s), cpu += cpuSeconds() - cs;
			}
			const double t = median(v, kRounds);
			printf("%-22s %8.2f GB/s (%.3f ms), CPU %.3f ms/round\n", computes[k].name, 2.0 * bytes * computes[k].n / t / 1e9, t * 1e3,
			       cpu / kRounds * 1e3);
		}

		if (want("blit_check")) {   // host -> card -> card -> host, sizes with a short last row and an unaligned one: every byte checked
			const size_t sizes[] = { (4 << 20) + 16 * 17, 300 << 10, (1 << 20) + 3, 256 << 20 };
			for (int k = 0; k < 4; k++) {
				const size_t bytes = sizes[k];
				id<MTLBuffer> a = [dev newBufferWithLength:bytes options:MTLResourceStorageModeShared];
				id<MTLBuffer> b = [dev newBufferWithLength:bytes + 64 options:MTLResourceStorageModePrivate];
				id<MTLBuffer> c = [dev newBufferWithLength:bytes + 64 options:MTLResourceStorageModePrivate];
				id<MTLBuffer> d = [dev newBufferWithLength:bytes options:MTLResourceStorageModeShared];
				for (size_t i = 0; i < bytes; i++)
					((uint8_t *)a.contents)[i] = (uint8_t)(i * 2654435761u >> 13);
				memset(d.contents, 0, bytes);
				id<MTLCommandBuffer> cb = [q commandBuffer];
				id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
				[e copyFromBuffer:a sourceOffset:0 toBuffer:b destinationOffset:16 size:bytes];
				[e copyFromBuffer:b sourceOffset:16 toBuffer:c destinationOffset:48 size:bytes];
				[e copyFromBuffer:c sourceOffset:48 toBuffer:d destinationOffset:0 size:bytes];
				[e endEncoding];
				[cb commit];
				[cb waitUntilCompleted];
				printf("%-22s %zu bytes: %s\n", "blit_check", bytes, memcmp(a.contents, d.contents, bytes) ? "WRONG" : "exact");
			}
		}

		const struct { const char *name; size_t bytes; int n; } blits[] = { { "blit_50x4MiB", 4 << 20, 50 },
			                                                                  { "blit_50x16MiB", 16 << 20, 50 },
			                                                                  { "blit_10x256MiB", 256 << 20, 10 } };
		for (int k = 0; k < 3; k++) {
			if (!want(blits[k].name))
				continue;
			const size_t bytes = blits[k].bytes;
			id<MTLBuffer> a = [dev newBufferWithLength:bytes options:MTLResourceStorageModePrivate];
			id<MTLBuffer> b = [dev newBufferWithLength:bytes options:MTLResourceStorageModePrivate];
			double cpu = 0;
			for (int r = 0; r < kWarm + kRounds; r++) {
				const double cs = cpuSeconds(), s = now();
				id<MTLCommandBuffer> cb = [q commandBuffer];
				id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
				for (int i = 0; i < blits[k].n; i++)
					[e copyFromBuffer:(i & 1) ? b : a sourceOffset:0 toBuffer:(i & 1) ? a : b destinationOffset:0 size:bytes];
				[e endEncoding];
				[cb commit];
				[cb waitUntilCompleted];
				if (r >= kWarm)
					v[r - kWarm] = gpuTime(cb, now() - s), cpu += cpuSeconds() - cs;
			}
			const double t = median(v, kRounds);
			printf("%-22s %8.2f GB/s (%.3f ms), CPU %.3f ms/round\n", blits[k].name, 2.0 * bytes * blits[k].n / t / 1e9, t * 1e3,
			       cpu / kRounds * 1e3);
		}

		const int draws[] = { 1000, 10000 };
		MTLRenderPipelineDescriptor *rpd = [MTLRenderPipelineDescriptor new];
		rpd.vertexFunction = [lib newFunctionWithName:@"vtx"];
		rpd.fragmentFunction = [lib newFunctionWithName:@"frag"];
		rpd.colorAttachments[0].pixelFormat = MTLPixelFormatBGRA8Unorm;
		id<MTLRenderPipelineState> rps = [dev newRenderPipelineStateWithDescriptor:rpd error:&err];
		MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:1920 height:1080
		                                                                         mipmapped:NO];
		td.usage = MTLTextureUsageRenderTarget;
		td.storageMode = MTLStorageModePrivate;
		id<MTLTexture> target = [dev newTextureWithDescriptor:td];
		for (int k = 0; k < 2; k++) {
			char name[32];
			snprintf(name, sizeof name, "gfx_%ddraws", draws[k]);
			if (!want(name) || !rps)
				continue;
			double enc[1000], cpu = 0;
			for (int r = 0; r < kWarm + kRounds; r++) {
				const double cs = cpuSeconds(), s = now();
				MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
				pass.colorAttachments[0].texture = target;
				pass.colorAttachments[0].loadAction = MTLLoadActionClear;
				pass.colorAttachments[0].storeAction = MTLStoreActionStore;
				id<MTLCommandBuffer> cb = [q commandBuffer];
				id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass];
				[e setRenderPipelineState:rps];
				for (int i = 0; i < draws[k]; i++) {
					const float o[2] = { (i % 100) / 50.0f - 1, (i / 100 % 100) / 50.0f - 1 };
					[e setVertexBytes:o length:sizeof o atIndex:0];
					[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
				}
				[e endEncoding];
				const double encoded = now() - s;
				[cb commit];
				[cb waitUntilCompleted];
				if (r >= kWarm)
					enc[r - kWarm] = encoded, v[r - kWarm] = now() - s, cpu += cpuSeconds() - cs;
			}
			printf("%-22s encode %.2f ms, wall %.2f ms, CPU %.2f ms/round (%.2f us/draw)\n", name, median(enc, kRounds) * 1e3,
			       median(v, kRounds) * 1e3, cpu / kRounds * 1e3, median(v, kRounds) / draws[k] * 1e6);
		}

		if (want("alu")) {   // what the queue gets of the shader array: 64 CUs x 64 FMA lanes x ~3 GHz is ~25 TFLOP/s without dual issue
			id<MTLComputePipelineState> p = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"alu"] error:&err];
			const NSUInteger threads = 1u << 22;
			id<MTLBuffer> o = [dev newBufferWithLength:threads * 4 options:MTLResourceStorageModePrivate];
			double v[1000];
			for (int r = 0; r < kWarm + kRounds; r++) {
				const double s = now();
				id<MTLCommandBuffer> cb = [q commandBuffer];
				id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
				[e setComputePipelineState:p];
				[e setBuffer:o offset:0 atIndex:0];
				[e dispatchThreads:MTLSizeMake(threads, 1, 1) threadsPerThreadgroup:MTLSizeMake(256, 1, 1)];
				[e endEncoding];
				[cb commit];
				[cb waitUntilCompleted];
				if (r >= kWarm)
					v[r - kWarm] = gpuTime(cb, now() - s);
			}
			const double t = median(v, kRounds);
			printf("%-22s %8.2f TFLOP/s (%.3f ms, %lu threads x 4096 FMA)\n", "alu", 2.0 * 4096 * threads / t / 1e12, t * 1e3, (unsigned long)threads);
		}

		const char *gemms[] = { "gemm_f32", "gemm_f16" };
		for (int k = 0; k < 2; k++) {
			if (!want(gemms[k]))
				continue;
			const uint32_t n = 2048;
			const size_t elem = k ? 2 : 4, bytes = (size_t)n * n * elem;
			id<MTLComputePipelineState> p = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@(gemms[k])] error:&err];
			// wc: the inputs as upload buffers (write-combined: the CPU only writes them; the driver may keep them in VRAM)
			const MTLResourceOptions in = MTLResourceStorageModeShared | (gWc ? MTLResourceCPUCacheModeWriteCombined : 0);
			id<MTLBuffer> a = [dev newBufferWithLength:bytes options:in];
			id<MTLBuffer> b = [dev newBufferWithLength:bytes options:in];
			id<MTLBuffer> c = [dev newBufferWithLength:bytes options:MTLResourceStorageModeShared];
			id<MTLBuffer> ga = a, gb = b, gc = c;   // what the kernel reads and writes: Shared, or Private copies
			if (gPrivate) {
				ga = [dev newBufferWithLength:bytes options:MTLResourceStorageModePrivate];
				gb = [dev newBufferWithLength:bytes options:MTLResourceStorageModePrivate];
				gc = [dev newBufferWithLength:bytes options:MTLResourceStorageModePrivate];
			}
			for (size_t i = 0; i < (size_t)n * n; i++) {   // A = 1, B = identity: C must equal A
				const float av = (float)(i % 7), bv = (i / n == i % n) ? 1.0f : 0.0f;
				if (k)
					((__fp16 *)a.contents)[i] = av, ((__fp16 *)b.contents)[i] = bv;
				else
					((float *)a.contents)[i] = av, ((float *)b.contents)[i] = bv;
			}
			if (gPrivate) {
				id<MTLCommandBuffer> cb = [q commandBuffer];
				id<MTLBlitCommandEncoder> bl = [cb blitCommandEncoder];
				[bl copyFromBuffer:a sourceOffset:0 toBuffer:ga destinationOffset:0 size:bytes];
				[bl copyFromBuffer:b sourceOffset:0 toBuffer:gb destinationOffset:0 size:bytes];
				[bl endEncoding];
				[cb commit];
				[cb waitUntilCompleted];
			}
			for (int r = 0; r < kWarm + kRounds; r++) {
				const double s = now();
				id<MTLCommandBuffer> cb = [q commandBuffer];
				id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
				[e setComputePipelineState:p];
				[e setBuffer:ga offset:0 atIndex:0];
				[e setBuffer:gb offset:0 atIndex:1];
				[e setBuffer:gc offset:0 atIndex:2];
				[e setBytes:&n length:sizeof n atIndex:3];
				[e dispatchThreads:MTLSizeMake(n, n, 1) threadsPerThreadgroup:MTLSizeMake(16, 16, 1)];
				[e endEncoding];
				[cb commit];
				[cb waitUntilCompleted];
				if (r >= kWarm)
					v[r - kWarm] = gpuTime(cb, now() - s);
			}
			if (gPrivate) {
				id<MTLCommandBuffer> cb = [q commandBuffer];
				id<MTLBlitCommandEncoder> bl = [cb blitCommandEncoder];
				[bl copyFromBuffer:gc sourceOffset:0 toBuffer:c destinationOffset:0 size:bytes];
				[bl endEncoding];
				[cb commit];
				[cb waitUntilCompleted];
			}
			size_t bad = 0;
			for (size_t i = 0; i < (size_t)n * n; i++) {
				const float want_ = (float)(i % 7), got = k ? ((__fp16 *)c.contents)[i] : ((float *)c.contents)[i];
				bad += got != want_;
			}
			const double t = median(v, kRounds);
			printf("%-22s %8.2f TFLOP/s (%.3f ms, 2048^3, simple tiled kernel, %s), %s\n", gemms[k], 2.0 * n * n * n / t / 1e12, t * 1e3,
			       gPrivate ? "Private" : gWc ? "Shared, write-combined inputs" : "Shared", bad ? "WRONG" : "exact");
		}
		return 0;
	}
}
