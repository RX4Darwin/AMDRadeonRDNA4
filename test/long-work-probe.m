// Healthy work that takes longer than the kext waits for a hang (2 s): one command buffer of many kernels, one after the other, about 4 s in all,
// then many command buffers with the same. llama.cpp's prompt of 512 tokens was one of 2.1 s, ended as if it hung (issue 228).
// On the rig: clang -arch x86_64 -fobjc-arc -O2 test/long-work-probe.m -framework Foundation -framework Metal -o long-work-probe && ./long-work-probe
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

static NSString *const kSource = @"#include <metal_stdlib>\nusing namespace metal;\n"
	"kernel void work(device uint *v [[buffer(0)]], constant uint &n [[buffer(1)]], uint i [[thread_position_in_grid]]) {\n"
	"	uint x = v[i]; for (uint k = 0; k < n; k++) x = x * 1664525u + 1013904223u; v[i] = x; }\n";
enum { kThreads = 1 << 20 };

static id<MTLDevice> device;
static id<MTLCommandQueue> queue;
static id<MTLComputePipelineState> pipeline;
static int failed;

// `buffers` command buffers of `kernels` kernels of `n` steps each, every kernel on what the one before left: seconds taken, -1 if wrong
static double run(int buffers, int kernels, uint32_t n)
{
	id<MTLBuffer> values = [device newBufferWithLength:kThreads * 4 options:MTLResourceStorageModeShared];
	uint32_t *v = values.contents;
	for (uint32_t i = 0; i < kThreads; i++)
		v[i] = i;
	const CFAbsoluteTime from = CFAbsoluteTimeGetCurrent();
	NSMutableArray<id<MTLCommandBuffer>> *all = [NSMutableArray array];
	for (int b = 0; b < buffers; b++) {
		id<MTLCommandBuffer> cb = [queue commandBuffer];
		id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
		[e setComputePipelineState:pipeline];
		[e setBuffer:values offset:0 atIndex:0];
		[e setBytes:&n length:4 atIndex:1];
		for (int k = 0; k < kernels; k++)
			[e dispatchThreads:MTLSizeMake(kThreads, 1, 1) threadsPerThreadgroup:MTLSizeMake(64, 1, 1)];
		[e endEncoding];
		[cb commit];
		[all addObject:cb];
	}
	[all.lastObject waitUntilCompleted];
	const double took = CFAbsoluteTimeGetCurrent() - from;
	for (id<MTLCommandBuffer> cb in all)
		if (cb.status != MTLCommandBufferStatusCompleted) {
			printf("     %s\n", cb.error.localizedDescription.UTF8String ?: "not completed");
			return -1;
		}
	uint32_t a = 1, c = 0;   // the steps of all kernels as one: x * a + c
	for (uint64_t k = 0; k < (uint64_t)n * buffers * kernels; k++)
		c = c * 1664525u + 1013904223u, a *= 1664525u;
	for (uint32_t i = 0; i < kThreads; i++)
		if (v[i] != i * a + c)
			return -1;
	return took;
}

static void check(const char *name, int buffers, int kernels, uint32_t n)
{
	const double took = run(buffers, kernels, n);
	printf("%s %s: %.2f s\n", took > 0 ? "ok  " : "FAIL", name, took);
	failed += !(took > 0);
}

int main(int argc, char **argv)
{
	@autoreleasepool {
		device = MTLCreateSystemDefaultDevice();
		queue = [device newCommandQueue];
		NSError *error = nil;
		id<MTLLibrary> library = [device newLibraryWithSource:kSource options:nil error:&error];
		pipeline = [device newComputePipelineStateWithFunction:[library newFunctionWithName:@"work"] error:&error];
		if (!pipeline)
			return printf("no kernel: %s\n", error.localizedDescription.UTF8String), 1;
		uint32_t n = 1000;   // a kernel of about 80 ms
		double took = 0;
		while ((took = run(1, 1, n)) >= 0 && took < 0.04 && n < 1u << 26)
			n *= 2;
		if (took < 0)
			return printf("FAIL one kernel\n"), 1;
		n = (uint32_t)(n * 0.08 / took);
		printf("%s, %u steps a kernel\n", device.name.UTF8String, n);
		if (argc > 1) {   // as many kernels as asked for: 200 are more than the 10 s the kext allows, and are ended; the next work has to run
			printf("%d kernels: %.2f s\n", atoi(argv[1]), run(1, atoi(argv[1]), n));
			queue = [device newCommandQueue];
			check("one kernel after them", 1, 1, n);
			return failed;
		}
		check("one command buffer of 50 kernels", 1, 50, n);
		check("50 command buffers of one kernel", 50, 1, n);
		printf("%s\n", failed ? "FAIL" : "PASS");
		return failed != 0;
	}
}
