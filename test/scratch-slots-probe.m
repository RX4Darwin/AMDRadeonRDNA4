// scratch-slots-probe: kernels with a local array indexed at run time, which stays in scratch memory, against a CPU model: arrays up to the
// most a lane gets (16 KiB) and one past it, more threads than the scratch ring has waves, and dispatches of different scratch sizes one after
// another and at once (MTLDispatchTypeConcurrent), whose waves must not share a slot. Entries are 4 bytes a lane; up to about 440 a kernel runs
// on the gfx ring (the driver's scratch), above on a compute queue (the kext's). test/compute-scratch-probe.mm is the first test of a kext's
// scratch. Exit 1 when a case is wrong.
//
// A kext without RDNA4_FLAG_SCRATCH: the driver refuses every kernel with scratch, and nothing of them runs. RDNA4_ALLOW_SCRATCH=1 in the
// environment (with RDNA4_TRANSLATE_CACHE=0) has them translated all the same; the probe then leaves out those that need the kext's scratch.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/scratch-slots-probe.m -o scratch-slots-probe
#import <Metal/Metal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { kGroup = 64, kMostEntries = 4200, kAtOnce = 12, kAtOnceThreads = 1 << 14, kAtOnceSteps = 600 };

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"kernel void scr(device uint *out [[buffer(0)]], constant uint2 &arg [[buffer(1)]], uint i [[thread_position_in_grid]]) {\n"
"	uint a[ENTRIES];\n"
"	for (uint k = 0; k < ENTRIES; k++) a[k] = i * 2654435761u + k * arg.y;\n"
"	uint s = i ^ arg.y;\n"
"	for (uint r = 0; r < arg.x; r++) { s = s * 1664525u + a[(s >> 7) % ENTRIES]; a[(s >> 9) % ENTRIES] ^= s; }\n"
"#if WAVE\n"
"	s = simd_xor(s);\n"   // over the wave: 32 lanes
"#endif\n"
"	out[i] = s;\n"
"}\n";

static id<MTLDevice> device;
static id<MTLCommandQueue> queue;
static int wrong, cases;

static void model(uint32_t *out, uint32_t threads, uint32_t n, uint32_t steps, uint32_t salt, BOOL wave) {
	static uint32_t a[kMostEntries];
	for (uint32_t i = 0; i < threads; i++) {
		for (uint32_t k = 0; k < n; k++) a[k] = i * 2654435761u + k * salt;
		uint32_t s = i ^ salt;
		for (uint32_t r = 0; r < steps; r++) { s = s * 1664525u + a[(s >> 7) % n]; a[(s >> 9) % n] ^= s; }
		out[i] = s;
	}
	for (uint32_t i = 0; wave && i < threads; i += 32) {
		uint32_t x = 0;
		for (uint32_t l = 0; l < 32; l++) x ^= out[i + l];
		for (uint32_t l = 0; l < 32; l++) out[i + l] = x;
	}
}

static id<MTLComputePipelineState> pipeline(uint32_t n, BOOL wave, NSString **why) {
	NSError *error = nil;
	MTLCompileOptions *options = [MTLCompileOptions new];
	options.preprocessorMacros = @{ @"ENTRIES" : @(n), @"WAVE" : @(wave ? 1 : 0) };
	id<MTLLibrary> library = [device newLibraryWithSource:kSource options:options error:&error];
	id<MTLFunction> f = [library newFunctionWithName:@"scr"];
	id<MTLComputePipelineState> p = f ? [device newComputePipelineStateWithFunction:f error:&error] : nil;
	*why = error.localizedDescription ?: @"no pipeline, no reason";
	return p;
}

// Committed and waited for. One that does not end, or ends in an error, ends the probe: nothing more is sent to the card.
static void run(id<MTLCommandBuffer> commands, const char *what) {
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[commands addCompletedHandler:^(id<MTLCommandBuffer> b) { dispatch_semaphore_signal(done); }];
	[commands commit];
	const BOOL late = dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) != 0;
	if (!late && commands.status == MTLCommandBufferStatusCompleted)
		return;
	printf("FAIL %s: %s\n%d of %d cases wrong, stopped\n", what, late ? "no answer in 10 s" : commands.error.localizedDescription.UTF8String ?: "an error",
	       wrong + 1, cases);
	exit(1);
}

static uint32_t differing(const uint32_t *got, const uint32_t *want, uint32_t count) {
	uint32_t bad = 0;
	for (uint32_t i = 0; i < count; i++)
		bad += got[i] != want[i];
	return bad;
}

static void one(uint32_t n, BOOL wave, uint32_t threads, uint32_t steps) {
	char what[80];
	snprintf(what, sizeof what, "%4u entries%s, %u threads", n, wave ? ", simd_xor" : "", threads);
	cases++;
	NSString *why = nil;
	id<MTLComputePipelineState> p = pipeline(n, wave, &why);
	id<MTLBuffer> out = [device newBufferWithLength:4ul * threads options:MTLResourceStorageModeShared];
	if (!p || !out || p.threadExecutionWidth != 32) {
		printf("FAIL %s: %s\n", what, !p ? why.UTF8String : !out ? "no buffer" : "not waves of 32"), wrong++;
		return;
	}
	const uint32_t arg[2] = { steps, 77 + n };
	id<MTLCommandBuffer> commands = [queue commandBuffer];
	id<MTLComputeCommandEncoder> e = [commands computeCommandEncoder];
	[e setComputePipelineState:p];
	[e setBuffer:out offset:0 atIndex:0], [e setBytes:arg length:sizeof arg atIndex:1];
	[e dispatchThreadgroups:MTLSizeMake(threads / kGroup, 1, 1) threadsPerThreadgroup:MTLSizeMake(kGroup, 1, 1)];
	[e endEncoding];
	run(commands, what);
	uint32_t *want = malloc(4ul * threads);
	model(want, threads, n, steps, arg[1], wave);
	const uint32_t bad = differing(out.contents, want, threads);
	printf("%s %s: %u wrong\n", bad ? "FAIL" : "ok  ", what, bad);
	wrong += bad != 0;
	free(want);
}

// kAtOnce dispatches in one encoder, their array sizes taken in turn, each into its own part of the buffer
static void several(const uint32_t *sizes, int count, BOOL concurrent) {
	char what[120];
	int at = snprintf(what, sizeof what, "%d dispatches %s, entries", kAtOnce, concurrent ? "at once" : "in turn");
	for (int i = 0; i < count; i++)
		at += snprintf(what + at, sizeof what - at, " %u", sizes[i]);
	cases++;
	id<MTLComputePipelineState> p[4] = {};
	uint32_t *want[4] = {};
	id<MTLBuffer> out = [device newBufferWithLength:4ul * kAtOnce * kAtOnceThreads options:MTLResourceStorageModeShared];
	NSString *why = @"no buffer";
	BOOL ready = out != nil;
	for (int i = 0; i < count && ready; i++)
		ready = (p[i] = pipeline(sizes[i], NO, &why)) != nil;
	if (!ready) {
		printf("FAIL %s: %s\n", what, why.UTF8String), wrong++;
		return;
	}
	for (int i = 0; i < count; i++) {
		want[i] = malloc(4ul * kAtOnceThreads);
		model(want[i], kAtOnceThreads, sizes[i], kAtOnceSteps, 77 + sizes[i], NO);
	}
	uint32_t bad = 0, badDispatches = 0;
	for (int round = 0; round < 4; round++) @autoreleasepool {
		memset(out.contents, 0, out.length);
		id<MTLCommandBuffer> commands = [queue commandBuffer];
		id<MTLComputeCommandEncoder> e =
		    [commands computeCommandEncoderWithDispatchType:concurrent ? MTLDispatchTypeConcurrent : MTLDispatchTypeSerial];
		for (int d = 0; d < kAtOnce; d++) {
			const uint32_t arg[2] = { kAtOnceSteps, 77 + sizes[d % count] };
			[e setComputePipelineState:p[d % count]];
			[e setBuffer:out offset:4ul * d * kAtOnceThreads atIndex:0], [e setBytes:arg length:sizeof arg atIndex:1];
			[e dispatchThreadgroups:MTLSizeMake(kAtOnceThreads / kGroup, 1, 1) threadsPerThreadgroup:MTLSizeMake(kGroup, 1, 1)];
		}
		[e endEncoding];
		run(commands, what);
		for (int d = 0; d < kAtOnce; d++) {
			const uint32_t b = differing((const uint32_t *)out.contents + (size_t)d * kAtOnceThreads, want[d % count], kAtOnceThreads);
			bad += b, badDispatches += b != 0;
		}
	}
	printf("%s %s: %u wrong in %u of %d dispatches\n", bad ? "FAIL" : "ok  ", what, bad, badDispatches, 4 * kAtOnce);
	wrong += bad != 0;
	for (int i = 0; i < count; i++)
		free(want[i]);
}

int main(void) {
	setvbuf(stdout, NULL, _IOLBF, 0);
	device = MTLCreateSystemDefaultDevice();
	queue = [device newCommandQueue];
	if (!queue) {
		printf("no Metal device\n");
		return 1;
	}
	const char *forced = getenv("RDNA4_ALLOW_SCRATCH");
	@autoreleasepool {
		one(32, NO, 1 << 18, 64);    // in registers: no scratch
		one(65, NO, kGroup, 64);     // two waves
		one(65, NO, 1 << 18, 64);    // 8192 waves: eight times the ring's
		one(128, YES, 1 << 18, 64);
		one(440, NO, 1 << 18, 64);   // the most the gfx ring's slots hold, nearly
		static const uint32_t kSets[][4] = { { 65, 440 }, { 440, 65 }, { 65, 32, 440 }, { 440, 32, 128, 65 } };
		static const int kCounts[] = { 2, 2, 3, 4 };
		for (int s = 0; s < 4; s++)
			several(kSets[s], kCounts[s], NO), several(kSets[s], kCounts[s], YES);
		if (forced) {
			printf("     RDNA4_ALLOW_SCRATCH is set: the arrays that need the kext's scratch are left out\n");
		} else {
			one(460, NO, 1 << 18, 64);
			one(1500, NO, 1 << 16, 64);
			one(4000, NO, 1 << 16, 64);
			one(65, NO, 1 << 16, 64);    // a small one after the kext's ring has grown
		}
	}
	@autoreleasepool {
		cases++;
		NSString *why = nil;
		const BOOL made = pipeline(kMostEntries, NO, &why) != nil, refused = !made && [why containsString:@"16384 at most"];
		printf("%s %4u entries: %s\n", refused ? "ok  " : "FAIL", kMostEntries, refused ? "refused, with the reason" : made ? "not refused" : why.UTF8String);
		wrong += !refused;
	}
	printf("%d of %d cases wrong\n", wrong, cases);
	return wrong != 0;
}
