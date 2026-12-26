// visibility-sum-bench: what counting visibility results costs. A command buffer is 2 passes of 100 draws, small rectangles or ones that
// fill the target, each draw counted into a result of its own; against it the same draws all counted into one result, and not counted (the
// control). Then the first case with a kernel that reads the results behind each pass. The cases take turns, after ten rounds not counted,
// for eight seconds at most. Every result is compared with the CPU's in every round. Exit 1 when one is wrong.
//
//   clang -O2 -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/visibility-sum-bench.m -o visibility-sum-bench
//   ./visibility-sum-bench [samples a case, default 300 [a case's name]]   (RDNA4_CARDCOUNTS=0: the CPU waits for the draws and adds up)
//
// A line a case: RESULT <case> 200 n=<samples> <what>=<median>/<least>/<most> ..., in microseconds a command buffer. encode: the CPU,
// until the last endEncoding. commit: the call. total: from the first call of the encoding until the completed handler runs. gpu:
// GPUStartTime to GPUEndTime, which in this driver begins when its work queue takes the command buffer up, so time that queue waits for the
// card is in it.
#import <Metal/Metal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"vertex float4 rect(uint v [[vertex_id]], constant float4 &r [[buffer(0)]]) {\n"
"  float2 p = mix(r.xy, r.zw, float2(v & 1, v >> 1)) / 512 - 1; return float4(p.x, -p.y, 0.5, 1); }\n"
"fragment float4 white() { return float4(1); }\n"
"kernel void copy(device const uint2 *from [[buffer(0)]], device uint2 *to [[buffer(1)]], uint i [[thread_position_in_grid]]) { to[i] = from[i]; }\n";

enum { kSize = 1024, kPasses = 2, kDraws = 100, kWarmUp = 10, kSeconds = 8 };
enum { None, Each, One };   // the results of a pass: none, one a draw, one
typedef struct { const char *name; int results; BOOL full, reads; } Case;
static const Case kCases[] = {
	{ "small-counted", Each, NO }, { "small-one-result", One, NO }, { "small-control", None, NO },
	{ "full-counted", Each, YES }, { "full-one-result", One, YES }, { "full-control", None, YES },
	{ "small-read", Each, NO, YES }, { "full-read", Each, YES, YES },
};
enum { kCaseCount = sizeof kCases / sizeof kCases[0] };
enum { Encode, Commit, Total, Gpu, Times };

static int less(const void *a, const void *b) { return *(const double *)a < *(const double *)b ? -1 : *(const double *)a > *(const double *)b; }

static uint64_t now(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW); }

int main(int argc, char **argv)
{
	setvbuf(stdout, NULL, _IOLBF, 0);
	alarm(38);
	@autoreleasepool {
		const int samples = MIN(MAX(argc > 1 ? atoi(argv[1]) : 300, 1), 5000);
		id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
		id<MTLCommandQueue> queue = [dev newCommandQueue];
		NSError *error = nil;
		id<MTLLibrary> lib = [dev newLibraryWithSource:kSource options:nil error:&error];
		MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
		pd.vertexFunction = [lib newFunctionWithName:@"rect"], pd.fragmentFunction = [lib newFunctionWithName:@"white"];
		pd.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
		id<MTLRenderPipelineState> draw = [dev newRenderPipelineStateWithDescriptor:pd error:&error];
		id<MTLComputePipelineState> copy = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"copy"] error:&error];
		MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:kSize height:kSize mipmapped:NO];
		td.storageMode = MTLStorageModePrivate, td.usage = MTLTextureUsageRenderTarget;
		id<MTLTexture> target[kPasses];
		for (int p = 0; p < kPasses; p++)
			target[p] = [dev newTextureWithDescriptor:td];
		id<MTLBuffer> results = [dev newBufferWithLength:kPasses * kDraws * 8 options:MTLResourceStorageModeShared];
		id<MTLBuffer> read = [dev newBufferWithLength:kPasses * kDraws * 8 options:MTLResourceStorageModeShared];
		if (!draw || !copy || !target[0] || !target[1] || !results || !read)
			return printf("not set up: %s\n", error.localizedDescription.UTF8String), 1;
		double *times[kCaseCount][Times];
		int wrong = 0, counted = 0;
		for (int c = 0; c < kCaseCount; c++)
			for (int k = 0; k < Times; k++)
				times[c][k] = calloc(samples, sizeof(double));
		const uint64_t end = now() + kSeconds * NSEC_PER_SEC;
		BOOL last = NO;
		for (int s = -kWarmUp; !last; s++) {   // the cases in turn, so that a drift of the clocks is in all of them
			last = s == samples - 1 || (s >= 0 && now() > end), counted = MAX(s + 1, 0);
			for (int c = 0; c < kCaseCount; c++) @autoreleasepool {
				const Case *of = &kCases[c];
				if (argc > 2 && strcmp(argv[2], of->name))
					continue;
				memset(results.contents, 0xff, results.length), memset(read.contents, 0xff, read.length);
				uint64_t want[kPasses][kDraws];
				memset(want, 0xff, sizeof want);
				const uint64_t from = now();
				id<MTLCommandBuffer> cb = [queue commandBuffer];
				for (int p = 0; p < kPasses; p++) {
					MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
					rp.colorAttachments[0].texture = target[p], rp.colorAttachments[0].loadAction = MTLLoadActionDontCare;
					rp.colorAttachments[0].storeAction = MTLStoreActionStore;
					rp.visibilityResultBuffer = of->results == None ? nil : results;
					id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:rp];
					[e setRenderPipelineState:draw];
					for (int i = 0; i < kDraws; i++) {
						const int w = of->full ? kSize : 2 + (i + s + kWarmUp) % 7, h = of->full ? kSize - i : 3 + i % 5, x = of->full ? 0 : 10 * i, y = of->full ? 0 : 9 * i;
						const float r[4] = { x, y, x + w, y + h };
						const int at = of->results == Each ? i : 0;
						if (of->results == Each || (of->results == One && !i)) {
							[e setVisibilityResultMode:MTLVisibilityResultModeCounting offset:8 * (p * kDraws + at)];
							want[p][at] = 0;
						}
						if (of->results != None)
							want[p][at] += (uint64_t)(w * h);
						[e setVertexBytes:r length:sizeof r atIndex:0];
						[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
					}
					[e endEncoding];
					if (!of->reads)
						continue;
					id<MTLComputeCommandEncoder> k = [cb computeCommandEncoder];
					[k setComputePipelineState:copy], [k setBuffer:results offset:8 * p * kDraws atIndex:0], [k setBuffer:read offset:8 * p * kDraws atIndex:1];
					[k dispatchThreads:MTLSizeMake(kDraws, 1, 1) threadsPerThreadgroup:MTLSizeMake(32, 1, 1)];
					[k endEncoding];
				}
				const uint64_t encoded = now();
				dispatch_semaphore_t sem = dispatch_semaphore_create(0);
				__block uint64_t done = 0;
				[cb addCompletedHandler:^(id<MTLCommandBuffer> b) { done = now(), dispatch_semaphore_signal(sem); }];
				[cb commit];
				const uint64_t committed = now();
				if (dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) || cb.status != MTLCommandBufferStatusCompleted) {
					printf("WRONG %s: %s\n", of->name, cb.error ? cb.error.localizedDescription.UTF8String : "not done in 10 s: stopped");
					_exit(1);
				}
				if (s >= 0)
					times[c][Encode][s] = (encoded - from) / 1e3, times[c][Commit][s] = (committed - encoded) / 1e3, times[c][Total][s] = (done - from) / 1e3,
					times[c][Gpu][s] = (cb.GPUEndTime - cb.GPUStartTime) * 1e6;
				int bad = 0;
				for (int i = 0; i < kPasses * kDraws; i++)
					bad += ((const uint64_t *)results.contents)[i] != want[i / kDraws][i % kDraws] ||
					       (of->reads && ((const uint64_t *)read.contents)[i] != want[i / kDraws][i % kDraws]);
				if (bad && wrong++ < 20)
					printf("WRONG %s: %d results in round %d\n", of->name, bad, s);
			}
		}
		printf("%s; microseconds a command buffer, median/least/most\n", dev.name.UTF8String);
		for (int c = 0; c < kCaseCount; c++) {
			if (argc > 2 && strcmp(argv[2], kCases[c].name))
				continue;
			static const char *const names[Times] = { "encode", "commit", "total", "gpu" };
			printf("RESULT %s %d n=%d", kCases[c].name, kPasses * kDraws, counted);
			for (int k = 0; k < Times; k++) {
				double *v = times[c][k];
				qsort(v, counted, sizeof *v, less);
				printf(" %s=%.1f/%.1f/%.1f", names[k], v[counted / 2], v[0], v[counted - 1]);
			}
			printf("\n");
		}
		printf("%d command buffers wrong\n", wrong);
		return wrong != 0;
	}
}
