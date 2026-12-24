// counter-probe: GPU timestamps (MTLCounterSampleBuffer): between draws, dispatches and blits, with and without a barrier, at the start and
// end of encoders (sampleBufferAttachments), resolved by the CPU and by a blit, against each other, GPUStartTime / GPUEndTime and
// sampleTimestamps:gpuTimestamp:; what has to be refused or left out. Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/counter-probe.m -o counter-probe
//   ./counter-probe [case number ...]   (all of them without one; from those that put nothing new on the card to the densest)
#import <Metal/Metal.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"kernel void burn(device uint *out [[buffer(0)]], constant uint &loops [[buffer(1)]], uint i [[thread_position_in_grid]]) {\n"
"  uint x = i + 1; for (uint k = 0; k < loops; k++) x = x * 1664525u + 1013904223u + (x >> 7); out[i] = x; }\n"
"vertex float4 full(uint v [[vertex_id]]) { return float4(float2(v & 1, v >> 1) * 4 - 1, 0, 1); }\n"
"fragment float4 heavy(float4 p [[position]], constant uint &loops [[buffer(0)]]) {\n"
"  uint x = uint(p.x) + 1; for (uint k = 0; k < loops; k++) x = x * 1664525u + 1013904223u + (x >> 7);\n"
"  return float4(x == 77u ? 2.0 / 255 : 1.0 / 255, 0, 0, 0); }\n";

enum { kThreads = 1 << 18, kShort = 64, kLong = 16384, kSide = 512 };
static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLComputePipelineState> gBurn;
static id<MTLRenderPipelineState> gDraw;
static id<MTLBuffer> gOut;
static int gCase, gBad;

static void bad(NSString *what)
{
	printf("  case %d: %s\n", gCase, what.UTF8String);
	gBad++;
}
#define WANT(ok, ...) do { if (!(ok)) bad([NSString stringWithFormat:__VA_ARGS__]); } while (0)

static uint64_t hostNs(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW); }

static MTLCounterSampleBufferDescriptor *descriptor(NSUInteger count, MTLStorageMode mode)
{
	MTLCounterSampleBufferDescriptor *d = [MTLCounterSampleBufferDescriptor new];
	for (id<MTLCounterSet> s in gDevice.counterSets)
		if ([s.name isEqualToString:MTLCommonCounterSetTimestamp])
			d.counterSet = s;
	d.sampleCount = count, d.storageMode = mode, d.label = @"probe";
	return d;
}

static id<MTLCounterSampleBuffer> samples(NSUInteger count)
{
	NSError *error = nil;
	id<MTLCounterSampleBuffer> b = [gDevice newCounterSampleBufferWithDescriptor:descriptor(count, MTLStorageModeShared) error:&error];
	WANT(b, @"no sample buffer: %@", error.localizedDescription);
	return b;
}

static void run(id<MTLCommandBuffer> cb)
{
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[cb addCompletedHandler:^(id<MTLCommandBuffer> b) { dispatch_semaphore_signal(done); }];
	[cb commit];
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 6 * NSEC_PER_SEC))) {
		printf("case %d: a command buffer did not complete in 6 s: stopped\n", gCase);
		_exit(1);
	}
	WANT(cb.status == MTLCommandBufferStatusCompleted, @"command buffer: %@", cb.error.localizedDescription);
}

// `count` resolved samples; all taken, and none before the one before it, unless `any`
static NSArray<NSNumber *> *values(id<MTLCounterSampleBuffer> b, NSUInteger count, BOOL any)
{
	NSData *data = [b resolveCounterRange:NSMakeRange(0, count)];
	NSMutableArray *out = [NSMutableArray array];
	if (data.length != count * 8) {
		bad([NSString stringWithFormat:@"%lu bytes resolved, not %lu", (unsigned long)data.length, (unsigned long)count * 8]);
		for (NSUInteger i = 0; i < count; i++)
			[out addObject:@0];
		return out;
	}
	const MTLCounterResultTimestamp *t = data.bytes;
	for (NSUInteger i = 0; i < count; i++) {
		[out addObject:@(t[i].timestamp)];
		if (any)
			continue;
		if (t[i].timestamp == MTLCounterErrorValue || !t[i].timestamp)
			bad([NSString stringWithFormat:@"sample %lu not taken", (unsigned long)i]);
		else if (i && t[i].timestamp < t[i - 1].timestamp)
			bad([NSString stringWithFormat:@"sample %lu is %llu ns before the one before it", (unsigned long)i, t[i - 1].timestamp - t[i].timestamp]);
	}
	return out;
}
static double us(NSArray<NSNumber *> *v, int from, int to) { return ((double)v[to].unsignedLongLongValue - (double)v[from].unsignedLongLongValue) / 1e3; }

static void burn(id<MTLComputeCommandEncoder> e, uint32_t loops)
{
	[e setComputePipelineState:gBurn];
	[e setBuffer:gOut offset:0 atIndex:0];
	[e setBytes:&loops length:4 atIndex:1];
	[e dispatchThreadgroups:MTLSizeMake(kThreads / 64, 1, 1) threadsPerThreadgroup:MTLSizeMake(64, 1, 1)];
}

static id<MTLTexture> target(void)
{
	MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:kSide height:kSide mipmapped:NO];
	d.storageMode = MTLStorageModePrivate, d.usage = MTLTextureUsageRenderTarget;
	return [gDevice newTextureWithDescriptor:d];
}
static MTLRenderPassDescriptor *pass(id<MTLTexture> t)
{
	MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor];
	p.colorAttachments[0].texture = t, p.colorAttachments[0].loadAction = MTLLoadActionClear, p.colorAttachments[0].storeAction = MTLStoreActionStore;
	return p;
}
static void draw(id<MTLRenderCommandEncoder> e, uint32_t loops)
{
	[e setRenderPipelineState:gDraw];
	[e setFragmentBytes:&loops length:4 atIndex:0];
	[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
}
// Every pixel's red must be `red`: the additive draws all landed
static void checkRed(id<MTLTexture> t, int red)
{
	id<MTLBuffer> back = [gDevice newBufferWithLength:kSide * kSide * 4 options:MTLResourceStorageModeShared];
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
	[e copyFromTexture:t sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(kSide, kSide, 1) toBuffer:back
	    destinationOffset:0 destinationBytesPerRow:kSide * 4 destinationBytesPerImage:kSide * kSide * 4];
	[e endEncoding];
	run(cb);
	const uint8_t *p = back.contents;
	int off = 0;
	for (int i = 0; i < kSide * kSide; i++)
		off += p[4 * i] != red;
	WANT(!off, @"%d pixels are not %d (the first is %d)", off, red, p[0]);
}

@interface OtherSet : NSObject <MTLCounterSet>
@end
@implementation OtherSet
- (NSString *)name { return MTLCommonCounterSetStatistic; }
- (NSArray<id<MTLCounter>> *)counters { return @[]; }
@end

static void refusals(void)
{
	NSArray<id<MTLCounterSet>> *sets = gDevice.counterSets;
	WANT(sets.count == 1 && [sets[0].name isEqualToString:MTLCommonCounterSetTimestamp] && sets[0].counters.count == 1 &&
	         [sets[0].counters[0].name isEqualToString:MTLCommonCounterTimestamp], @"counterSets: %@", [sets valueForKey:@"name"]);
	if (!sets.count)
		return;
	WANT([gDevice supportsCounterSampling:MTLCounterSamplingPointAtStageBoundary] && [gDevice supportsCounterSampling:MTLCounterSamplingPointAtDrawBoundary] &&
	         [gDevice supportsCounterSampling:MTLCounterSamplingPointAtDispatchBoundary] && [gDevice supportsCounterSampling:MTLCounterSamplingPointAtBlitBoundary] &&
	         ![gDevice supportsCounterSampling:MTLCounterSamplingPointAtTileDispatchBoundary], @"the sampling points");
	NSError *error = nil;
	MTLCounterSampleBufferDescriptor *d = descriptor(4, MTLStorageModeShared);
	d.counterSet = [OtherSet new];
	WANT(![gDevice newCounterSampleBufferWithDescriptor:d error:&error] && error, @"a statistic set taken, or no error");
	error = nil;
	WANT(![gDevice newCounterSampleBufferWithDescriptor:descriptor(0, MTLStorageModeShared) error:&error] && error, @"0 samples taken, or no error");
	error = nil;
	WANT(![gDevice newCounterSampleBufferWithDescriptor:descriptor(NSUIntegerMax / 4, MTLStorageModeShared) error:&error] && error, @"2^62 samples taken, or no error");
	error = nil;
	WANT(![gDevice newCounterSampleBufferWithDescriptor:descriptor(4, MTLStorageModeManaged) error:&error] && error, @"managed storage taken, or no error");
	error = [NSError errorWithDomain:@"left" code:1 userInfo:nil];
	id<MTLCounterSampleBuffer> b = [gDevice newCounterSampleBufferWithDescriptor:descriptor(4, MTLStorageModeShared) error:&error];
	WANT(b && !error && b.sampleCount == 4 && b.device == gDevice && [b.label isEqualToString:@"probe"], @"a buffer of 4: %@", error);
	for (NSNumber *v in values(b, 4, YES))
		WANT(v.unsignedLongLongValue == MTLCounterErrorValue, @"a sample never taken reads %@", v);
	WANT(b && ![b resolveCounterRange:NSMakeRange(2, 3)] && ![b resolveCounterRange:NSMakeRange(5, 0)] &&
	         ![b resolveCounterRange:NSMakeRange(1, NSUIntegerMax)], @"a range past the end resolved");
	id<MTLCounterSampleBuffer> p = [gDevice newCounterSampleBufferWithDescriptor:descriptor(4, MTLStorageModePrivate) error:&error];
	WANT(p && ![p resolveCounterRange:NSMakeRange(0, 4)], @"a private sample buffer resolved by the CPU, or none made");
}

static void clocks(void)
{
	MTLTimestamp cpu[6], gpu[6];
	for (int i = 0; i < 6; i++) {
		const uint64_t before = hostNs();
		[gDevice sampleTimestamps:&cpu[i] gpuTimestamp:&gpu[i]];
		WANT(cpu[i] >= before && cpu[i] <= hostNs(), @"pair %d: the CPU's side is not the time of the call", i);
		WANT(gpu[i] && (!i || gpu[i] > gpu[i - 1]), @"pair %d: the card's side %llu", i, gpu[i]);
		usleep(100000);
	}
	const double ratio = ((double)gpu[5] - (double)gpu[0]) / ((double)cpu[5] - (double)cpu[0]);
	printf("  the card's clock over the host's: %.6f\n", ratio);
	WANT(fabs(ratio - 1) < 0.001, @"the ratio is not 1");
	for (int i = 1; i < 6; i++) {
		const double r = ((double)gpu[i] - (double)gpu[i - 1]) / ((double)cpu[i] - (double)cpu[i - 1]);
		WANT(fabs(r - 1) < 0.005, @"from pair %d to the next %.6f", i - 1, r);
	}
}

// The samples of `cb` on the host's clock, by a pair, within its GPU times
static void within(id<MTLCommandBuffer> cb, NSArray<NSNumber *> *v)
{
	MTLTimestamp cpu = 0, gpu = 0;
	[gDevice sampleTimestamps:&cpu gpuTimestamp:&gpu];
	const double off = (double)cpu - (double)gpu, slack = 0.3e6;
	const double first = v.firstObject.doubleValue + off, last = v.lastObject.doubleValue + off;
	WANT(first >= cb.GPUStartTime * 1e9 - slack && last <= cb.GPUEndTime * 1e9 + slack,
	     @"samples %.1f us after GPUStartTime and %.1f us before GPUEndTime", (first - cb.GPUStartTime * 1e9) / 1e3, (cb.GPUEndTime * 1e9 - last) / 1e3);
}

static void serial(BOOL barrier)
{
	id<MTLCounterSampleBuffer> b = samples(4);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	burn(e, kShort);   // (the shader compiled and the clocks up before the first sample)
	const uint32_t loops[3] = { kShort, kLong, kShort };
	[e sampleCountersInBuffer:b atSampleIndex:0 withBarrier:barrier];
	for (int i = 0; i < 3; i++) {
		burn(e, loops[i]);
		[e sampleCountersInBuffer:b atSampleIndex:i + 1 withBarrier:barrier];
	}
	[e endEncoding];
	run(cb);
	NSArray *v = values(b, 4, NO);
	printf("  dispatches %.1f, %.1f and %.1f us; GPUEndTime - GPUStartTime %.1f us\n", us(v, 0, 1), us(v, 1, 2), us(v, 2, 3), (cb.GPUEndTime - cb.GPUStartTime) * 1e6);
	WANT(us(v, 1, 2) > 8 * us(v, 0, 1) && us(v, 1, 2) > 8 * us(v, 2, 3), @"256 times the work is not 8 times as long");
	WANT(us(v, 0, 3) <= (cb.GPUEndTime - cb.GPUStartTime) * 1e6 + 1, @"longer than the command buffer");
	within(cb, v);
}
static void serialBarrier(void) { serial(YES); }
static void serialPlain(void) { serial(NO); }

static void concurrent(void)
{
	id<MTLCounterSampleBuffer> b = samples(3);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoderWithDispatchType:MTLDispatchTypeConcurrent];
	[e sampleCountersInBuffer:b atSampleIndex:0 withBarrier:YES];
	burn(e, kLong);
	[e sampleCountersInBuffer:b atSampleIndex:1 withBarrier:NO];
	[e sampleCountersInBuffer:b atSampleIndex:2 withBarrier:YES];
	[e endEncoding];
	run(cb);
	NSArray *v = values(b, 3, NO);
	printf("  a concurrent dispatch: %.1f us without a barrier, %.1f with\n", us(v, 0, 1), us(v, 0, 2));
	id<MTLCounterSampleBuffer> s = samples(2);
	cb = [gQueue commandBuffer];
	e = [cb computeCommandEncoder];
	[e sampleCountersInBuffer:s atSampleIndex:0 withBarrier:YES];
	burn(e, kLong);
	[e sampleCountersInBuffer:s atSampleIndex:1 withBarrier:YES];
	[e endEncoding];
	run(cb);
	NSArray *w = values(s, 2, NO);
	WANT(us(v, 0, 2) > 0.5 * us(w, 0, 1), @"with a barrier %.1f us, a serial one %.1f: the dispatch was not waited for", us(v, 0, 2), us(w, 0, 1));
}

static void blits(void)
{
	enum { kBytes = 64 << 20 };
	id<MTLBuffer> from = [gDevice newBufferWithLength:kBytes options:MTLResourceStorageModePrivate], to = [gDevice newBufferWithLength:kBytes options:MTLResourceStorageModePrivate];
	id<MTLCounterSampleBuffer> b = samples(4);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
	[e fillBuffer:from range:NSMakeRange(0, kBytes) value:7];
	[e sampleCountersInBuffer:b atSampleIndex:0 withBarrier:YES];
	[e copyFromBuffer:from sourceOffset:0 toBuffer:to destinationOffset:0 size:64 << 10];
	[e sampleCountersInBuffer:b atSampleIndex:1 withBarrier:YES];
	[e copyFromBuffer:from sourceOffset:0 toBuffer:to destinationOffset:0 size:kBytes];
	[e sampleCountersInBuffer:b atSampleIndex:2 withBarrier:YES];
	[e sampleCountersInBuffer:b atSampleIndex:3 withBarrier:NO];
	[e endEncoding];
	run(cb);
	NSArray *v = values(b, 4, NO);
	printf("  copies: 64 KiB %.1f us, 64 MiB %.1f us (%.0f GB/s)\n", us(v, 0, 1), us(v, 1, 2), kBytes / us(v, 1, 2) / 1e3);
	WANT(us(v, 1, 2) > 40, @"64 MiB in %.1f us: more than any card's bandwidth", us(v, 1, 2));
	within(cb, v);
}

static void renders(void)
{
	for (int barrier = 1; barrier >= 0; barrier--) {
		id<MTLCounterSampleBuffer> b = samples(4);
		id<MTLTexture> t = target();
		id<MTLCommandBuffer> cb = [gQueue commandBuffer];
		id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass(t)];
		draw(e, kShort);
		const uint32_t loops[3] = { kShort, kLong, kShort };
		[e sampleCountersInBuffer:b atSampleIndex:0 withBarrier:barrier];
		for (int i = 0; i < 3; i++) {
			draw(e, loops[i]);
			[e sampleCountersInBuffer:b atSampleIndex:i + 1 withBarrier:barrier];
		}
		[e endEncoding];
		run(cb);
		NSArray *v = values(b, 4, NO);
		printf("  draws %s a barrier: %.1f, %.1f and %.1f us\n", barrier ? "with" : "without", us(v, 0, 1), us(v, 1, 2), us(v, 2, 3));
		if (barrier)
			WANT(us(v, 1, 2) > 8 * us(v, 0, 1), @"256 times the work is not 8 times as long");
		else   // (they overlap: all of it, no draw on its own)
			WANT(us(v, 0, 3) > 0, @"no time at all");
		within(cb, v);
		checkRed(t, 4);
	}
}

static void attachments(void)
{
	id<MTLCounterSampleBuffer> b = samples(12);
	id<MTLTexture> t = target();
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	MTLComputePassDescriptor *c = [MTLComputePassDescriptor computePassDescriptor];
	c.sampleBufferAttachments[0].sampleBuffer = b;
	c.sampleBufferAttachments[0].startOfEncoderSampleIndex = 0, c.sampleBufferAttachments[0].endOfEncoderSampleIndex = 1;
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoderWithDescriptor:c];
	burn(e, kLong);
	[e endEncoding];
	MTLRenderPassDescriptor *r = pass(t);
	r.sampleBufferAttachments[0].sampleBuffer = b;
	r.sampleBufferAttachments[0].startOfVertexSampleIndex = 2, r.sampleBufferAttachments[0].startOfFragmentSampleIndex = 3;
	r.sampleBufferAttachments[0].endOfVertexSampleIndex = 4, r.sampleBufferAttachments[0].endOfFragmentSampleIndex = 5;
	id<MTLRenderCommandEncoder> d = [cb renderCommandEncoderWithDescriptor:r];
	draw(d, kLong);
	[d endEncoding];
	MTLBlitPassDescriptor *p = [MTLBlitPassDescriptor blitPassDescriptor];
	p.sampleBufferAttachments[0].sampleBuffer = b;
	p.sampleBufferAttachments[0].startOfEncoderSampleIndex = 6, p.sampleBufferAttachments[0].endOfEncoderSampleIndex = 7;
	id<MTLBlitCommandEncoder> l = [cb blitCommandEncoderWithDescriptor:p];
	[l fillBuffer:gOut range:NSMakeRange(0, 4096) value:1];
	[l endEncoding];
	// an end only, by the last attachment; a start and an end at one index (MoltenVK's timestamps): the end's stays
	r = pass(t);
	r.sampleBufferAttachments[3].sampleBuffer = b, r.sampleBufferAttachments[3].endOfFragmentSampleIndex = 8;
	d = [cb renderCommandEncoderWithDescriptor:r];
	draw(d, kShort);
	[d endEncoding];
	p = [MTLBlitPassDescriptor blitPassDescriptor];
	p.sampleBufferAttachments[0].sampleBuffer = b;
	p.sampleBufferAttachments[0].startOfEncoderSampleIndex = 9, p.sampleBufferAttachments[0].endOfEncoderSampleIndex = 9;
	l = [cb blitCommandEncoderWithDescriptor:p];
	[l endEncoding];
	e = [cb computeCommandEncoder];   // (without a descriptor: the attachments before leave nothing behind)
	burn(e, kShort);
	[e endEncoding];
	run(cb);
	NSArray<NSNumber *> *v = values(b, 10, NO);
	printf("  encoders: compute %.1f us, render %.1f us, blit %.1f us\n", us(v, 0, 1), us(v, 2, 5), us(v, 6, 7));
	WANT(us(v, 0, 1) > 50 && us(v, 2, 5) > 50, @"the long passes took no time");
	within(cb, v);
	v = values(b, 12, YES);
	WANT(v[10].unsignedLongLongValue == MTLCounterErrorValue && v[11].unsignedLongLongValue == MTLCounterErrorValue, @"samples nobody asked for");
}

static void resolves(void)
{
	id<MTLCounterSampleBuffer> b = samples(8);
	id<MTLBuffer> shared = [gDevice newBufferWithLength:8192 options:MTLResourceStorageModeShared], private = [gDevice newBufferWithLength:8192 options:MTLResourceStorageModePrivate];
	id<MTLBuffer> back = [gDevice newBufferWithLength:8192 options:MTLResourceStorageModeShared];
	memset(shared.contents, 0x11, 8192);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	for (int i = 0; i < 6; i++) {   // (6 and 7 never taken)
		burn(e, kShort);
		[e sampleCountersInBuffer:b atSampleIndex:i withBarrier:i & 1];
	}
	[e endEncoding];
	id<MTLBlitCommandEncoder> l = [cb blitCommandEncoder];
	[l fillBuffer:private range:NSMakeRange(0, 8192) value:0x11];
	[l resolveCounters:b inRange:NSMakeRange(1, 7) destinationBuffer:shared destinationOffset:256];
	[l resolveCounters:b inRange:NSMakeRange(1, 7) destinationBuffer:private destinationOffset:4096];
	[l copyFromBuffer:private sourceOffset:0 toBuffer:back destinationOffset:0 size:8192];
	[l endEncoding];
	run(cb);
	(void)values(b, 6, NO);
	NSArray<NSNumber *> *v = values(b, 8, YES);
	const struct { const char *name; id<MTLBuffer> buffer; NSUInteger at; } to[2] = { { "shared", shared, 256 }, { "private", back, 4096 } };
	for (int k = 0; k < 2; k++) {
		const uint64_t *w = to[k].buffer.contents;
		int off = 0, outside = 0;
		for (NSUInteger i = 0; i < 1024; i++) {
			if (i >= to[k].at / 8 && i < to[k].at / 8 + 7)
				off += w[i] != v[1 + i - to[k].at / 8].unsignedLongLongValue;
			else
				outside += w[i] != 0x1111111111111111ull;
		}
		WANT(!off && !outside, @"into a %s buffer: %d values are not the CPU's, %d written around them", to[k].name, off, outside);
	}
	WANT(v[6].unsignedLongLongValue == MTLCounterErrorValue && v[7].unsignedLongLongValue == MTLCounterErrorValue, @"samples not taken do not read as errors");
}

static void outside(void)
{
	id<MTLCounterSampleBuffer> b = samples(2);
	id<MTLBuffer> out = [gDevice newBufferWithLength:4096 options:MTLResourceStorageModeShared];
	memset(out.contents, 0x11, 4096);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	[e sampleCountersInBuffer:b atSampleIndex:0 withBarrier:YES];
	[e sampleCountersInBuffer:b atSampleIndex:2 withBarrier:YES];
	[e sampleCountersInBuffer:b atSampleIndex:1 << 20 withBarrier:NO];
	[e sampleCountersInBuffer:b atSampleIndex:NSUIntegerMax - 1 withBarrier:NO];
	burn(e, kShort);
	[e sampleCountersInBuffer:b atSampleIndex:1 withBarrier:YES];
	[e endEncoding];
	id<MTLBlitCommandEncoder> l = [cb blitCommandEncoder];
	[l resolveCounters:b inRange:NSMakeRange(1, 2) destinationBuffer:out destinationOffset:0];
	[l resolveCounters:b inRange:NSMakeRange(0, 2) destinationBuffer:out destinationOffset:4088];
	[l resolveCounters:b inRange:NSMakeRange(0, 2) destinationBuffer:out destinationOffset:NSUIntegerMax - 7];
	[l endEncoding];
	run(cb);
	(void)values(b, 2, NO);
	int written = 0;
	for (int i = 0; i < 512; i++)
		written += ((uint64_t *)out.contents)[i] != 0x1111111111111111ull;
	WANT(!written, @"%d values of a resolve out of range written", written);
}

// Command buffers one after the other, not waited for, then another queue's
static void buffers(void)
{
	enum { kBuffers = 40 };
	id<MTLCounterSampleBuffer> b = samples(2 * kBuffers + 2);
	id<MTLCommandBuffer> cb = nil;
	for (int i = 0; i < kBuffers; i++) {
		cb = [gQueue commandBuffer];
		MTLComputePassDescriptor *c = [MTLComputePassDescriptor computePassDescriptor];
		c.sampleBufferAttachments[0].sampleBuffer = b;
		c.sampleBufferAttachments[0].startOfEncoderSampleIndex = 2 * i, c.sampleBufferAttachments[0].endOfEncoderSampleIndex = 2 * i + 1;
		id<MTLComputeCommandEncoder> e = [cb computeCommandEncoderWithDescriptor:c];
		burn(e, kShort);
		[e endEncoding];
		if (i + 1 < kBuffers)
			[cb commit];
	}
	run(cb);
	cb = [[gDevice newCommandQueue] commandBuffer];
	id<MTLBlitCommandEncoder> l = [cb blitCommandEncoder];
	[l sampleCountersInBuffer:b atSampleIndex:2 * kBuffers withBarrier:YES];
	[l sampleCountersInBuffer:b atSampleIndex:2 * kBuffers + 1 withBarrier:NO];
	[l endEncoding];
	run(cb);
	(void)values(b, 2 * kBuffers + 2, NO);
}

// More samples than the driver has slots on the ring, between overlapping draws and between dispatches: all taken, the pixels as without
static void many(void)
{
	enum { kMany = 1500, kDraws = 200 };
	id<MTLCounterSampleBuffer> b = samples(kMany);
	id<MTLTexture> t = target();
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass(t)];
	NSUInteger n = 0;
	for (int i = 0; i < kDraws; i++) {
		draw(e, 1);
		for (int k = 0; k < 3; k++)
			[e sampleCountersInBuffer:b atSampleIndex:n++ withBarrier:i % 16 == 15 && !k];
	}
	[e endEncoding];
	id<MTLComputeCommandEncoder> c = [cb computeCommandEncoder];
	while (n < kMany) {
		if (n % 3 == 0)
			burn(c, 1);
		[c sampleCountersInBuffer:b atSampleIndex:n withBarrier:n % 32 == 0];
		n++;
	}
	[c endEncoding];
	run(cb);
	(void)values(b, kMany, NO);
	checkRed(t, kDraws);
	const uint32_t *p = gOut.contents;
	int off = 0;
	for (uint32_t i = 0; i < kThreads; i++)
		off += p[i] != (i + 1) * 1664525u + 1013904223u + ((i + 1) >> 7);
	WANT(!off, @"%d of the kernel's values are wrong", off);
}

int main(int argc, const char **argv)
{
	@autoreleasepool {
		setvbuf(stdout, NULL, _IOLBF, 0);
		gDevice = MTLCreateSystemDefaultDevice();
		gQueue = [gDevice newCommandQueue];
		NSError *error = nil;
		id<MTLLibrary> library = [gDevice newLibraryWithSource:kSource options:nil error:&error];
		gBurn = library ? [gDevice newComputePipelineStateWithFunction:[library newFunctionWithName:@"burn"] error:&error] : nil;
		MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
		d.vertexFunction = [library newFunctionWithName:@"full"], d.fragmentFunction = [library newFunctionWithName:@"heavy"];
		d.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm, d.colorAttachments[0].blendingEnabled = YES;
		d.colorAttachments[0].sourceRGBBlendFactor = d.colorAttachments[0].destinationRGBBlendFactor = MTLBlendFactorOne;
		gDraw = library ? [gDevice newRenderPipelineStateWithDescriptor:d error:&error] : nil;
		gOut = [gDevice newBufferWithLength:kThreads * 4 options:MTLResourceStorageModeShared];
		if (!gBurn || !gDraw || !gOut) {
			printf("no device or pipelines: %s\n", error.localizedDescription.UTF8String ?: "-");
			return 1;
		}
		printf("%s\n", gDevice.name.UTF8String);
		static const struct { const char *name; void (*run)(void); } cases[] = {
			{ "sets, sampling points, refused descriptors and ranges", refusals },
			{ "sampleTimestamps: the ratio of the clocks", clocks },
			{ "serial dispatches, with a barrier", serialBarrier },
			{ "serial dispatches, without", serialPlain },
			{ "blits", blits },
			{ "resolves by the CPU and by a blit", resolves },
			{ "indices and ranges past the end", outside },
			{ "draws", renders },
			{ "start and end of encoders", attachments },
			{ "a concurrent encoder", concurrent },
			{ "across command buffers and queues", buffers },
			{ "1500 samples among draws and dispatches", many },
		};
		const int all = sizeof cases / sizeof cases[0];
		int ran = 0, wrong = 0;
		for (int i = 1; i <= all; i++) {
			BOOL asked = argc < 2;
			for (int a = 1; a < argc; a++)
				asked |= atoi(argv[a]) == i;
			if (!asked)
				continue;
			gCase = i, gBad = 0, ran++;
			if (i > 1 && !gDevice.counterSets.count) {   // (nothing to sample into)
				gBad = 1;
			} else {
				@autoreleasepool { cases[i - 1].run(); }
			}
			wrong += gBad != 0;
			printf("%2d %s: %s\n", i, cases[i - 1].name, gBad ? "WRONG" : "ok");
		}
		printf("%d of %d cases wrong\n", wrong, ran);
		return wrong || !ran;
	}
}
