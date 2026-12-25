// draw-input-probe: what a draw's functions are given: [[position]].w in a fragment function (1 / w), vertex attributes with a step rate and
// a base instance; and the end timestamps of passes into levels of a depth chain. Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/draw-input-probe.m -o draw-input-probe
//   ./draw-input-probe [first [last]]   (all cases without them)
#import <Metal/Metal.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"struct P { float4 position [[position]]; };\n"
"vertex P full(uint v [[vertex_id]], constant float *w [[buffer(0)]]) {\n"
"  return { float4(float2((v << 1) & 2, v & 2) * 2 - 1, 0.5, 1) * w[v] }; }\n"
"fragment float4 position(P in [[stage_in]]) { return in.position; }\n"
"struct A { uint value [[attribute(0)]]; };\n"
"struct C { float4 position [[position]]; uint value [[flat]]; };\n"
"vertex C column(A a [[stage_in]], uint v [[vertex_id]], uint i [[instance_id]], uint base [[base_instance]]) {\n"
"  return { float4((float(i - base) + (v & 1)) / 32 - 1, float(v >> 1) * 2 - 1, 0, 1), a.value }; }\n"
"fragment float4 value(C in [[stage_in]]) { return float4(in.value, 0, 0, 1); }\n"
"fragment float4 heavy(P in [[stage_in]], constant uint &loops [[buffer(0)]]) {\n"
"  uint x = uint(in.position.x) + 1; for (uint k = 0; k < loops; k++) x = x * 1664525u + 1013904223u + (x >> 7);\n"
"  return float4(x == 77u ? 2 : 1); }\n";

enum { kSide = 64, kElements = 64, kInstances = 12 };
static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLLibrary> gLibrary;
static int gFirst = 1, gLast = 1 << 30, gCase, gRun, gWrong;

// Whether the next case is to run; result() has what is wrong with it, nil: nothing
static BOOL begin(void) { gCase++; return gCase >= gFirst && gCase <= gLast; }
static void result(NSString *name, NSString *wrong)
{
	gRun++, gWrong += wrong != nil;
	printf("%s %2d %s%s%s\n", wrong ? "FAIL" : "ok  ", gCase, name.UTF8String, wrong ? ": " : "", wrong ? wrong.UTF8String : "");
	fflush(stdout);
}

static NSString *finish(id<MTLCommandBuffer> cb)
{
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[cb addCompletedHandler:^(id<MTLCommandBuffer> b) { dispatch_semaphore_signal(done); }];
	[cb commit];
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 8 * NSEC_PER_SEC))) {
		printf("FAIL %2d did not finish in 8 s: stopped\n", gCase);
		_exit(1);
	}
	return cb.status == MTLCommandBufferStatusCompleted ? nil : [NSString stringWithFormat:@"command buffer: %@", cb.error.localizedDescription];
}

static id<MTLRenderPipelineState> pipeline(NSString *vs, NSString *fs, MTLPixelFormat depth, NSUInteger rate, NSString **why)
{
	NSError *error = nil;
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [gLibrary newFunctionWithName:vs], d.fragmentFunction = [gLibrary newFunctionWithName:fs];
	d.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA32Float, d.depthAttachmentPixelFormat = depth;
	if (rate) {
		MTLVertexDescriptor *v = [MTLVertexDescriptor vertexDescriptor];
		v.attributes[0].format = MTLVertexFormatUInt, v.attributes[0].bufferIndex = 1;
		v.layouts[1].stride = 4, v.layouts[1].stepFunction = MTLVertexStepFunctionPerInstance, v.layouts[1].stepRate = rate;
		d.vertexDescriptor = v;
	}
	id<MTLRenderPipelineState> p = [gDevice newRenderPipelineStateWithDescriptor:d error:&error];
	if (!p)
		*why = [NSString stringWithFormat:@"no pipeline: %@", error.localizedDescription];
	return p;
}

static id<MTLTexture> texture(MTLPixelFormat format, NSUInteger side, NSUInteger levels, MTLStorageMode storage)
{
	MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:side height:side mipmapped:NO];
	d.mipmapLevelCount = levels, d.usage = MTLTextureUsageRenderTarget, d.storageMode = storage;
	return [gDevice newTextureWithDescriptor:d];
}

static MTLRenderPassDescriptor *passInto(id<MTLTexture> t)
{
	MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor];
	p.colorAttachments[0].texture = t, p.colorAttachments[0].loadAction = MTLLoadActionClear, p.colorAttachments[0].storeAction = MTLStoreActionStore;
	return p;
}

// A triangle over the whole target with the clip space w of its corners: each pixel's position is its centre, 0.5 and 1 / w, which is linear
// on the screen
static void positions(const float *w)
{
	if (!begin())
		return;
	NSString *why = nil, *name = [NSString stringWithFormat:@"position, w %g %g %g", w[0], w[1], w[2]];
	id<MTLRenderPipelineState> p = pipeline(@"full", @"position", MTLPixelFormatInvalid, 0, &why);
	id<MTLTexture> t = texture(MTLPixelFormatRGBA32Float, kSide, 1, MTLStorageModeShared);
	if (p) {
		id<MTLCommandBuffer> cb = [gQueue commandBuffer];
		id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:passInto(t)];
		[e setRenderPipelineState:p];
		[e setVertexBytes:w length:16 atIndex:0];
		[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
		[e endEncoding];
		why = finish(cb);
	}
	if (!why) {
		static float got[kSide * kSide][4];
		[t getBytes:got bytesPerRow:16 * kSide fromRegion:MTLRegionMake2D(0, 0, kSide, kSide) mipmapLevel:0];
		int wrong = 0;
		for (int i = 0; i < kSide * kSide; i++) {
			const float x = i % kSide + 0.5f, y = i / kSide + 0.5f;
			const float b1 = x / kSide / 2, b2 = (kSide - y) / kSide / 2;   // corner 1 is at x = 3, corner 2 at y = 3 in NDC
			const float want[4] = { x, y, 0.5f, (1 - b1 - b2) / w[0] + b1 / w[1] + b2 / w[2] };
			BOOL ok = YES;
			for (int c = 0; c < 4; c++)
				ok = ok && fabsf(got[i][c] - want[c]) <= 1e-4f * want[c];
			if (!ok && !wrong++)
				why = [NSString stringWithFormat:@"pixel %d,%d is %g %g %g %g, not %g %g %g %g", i % kSide, i / kSide, got[i][0], got[i][1], got[i][2],
				                                 got[i][3], want[0], want[1], want[2], want[3]];
		}
		if (wrong)
			why = [NSString stringWithFormat:@"%d pixels, %@", wrong, why];
	}
	result(name, why);
}

typedef enum { kDirect, kIndexed, kIndirect } Kind;
// Instance i fills column i with its attribute: element base + i / rate, which holds 1000 more than its index
static void rates(NSUInteger rate, NSUInteger base, Kind kind)
{
	if (!begin())
		return;
	static const char *const kinds[] = { "", ", indexed", ", indirect" };
	NSString *why = nil, *name = [NSString stringWithFormat:@"step rate %lu, base instance %lu%s", (unsigned long)rate, (unsigned long)base, kinds[kind]];
	id<MTLRenderPipelineState> p = pipeline(@"column", @"value", MTLPixelFormatInvalid, rate, &why);
	id<MTLTexture> t = texture(MTLPixelFormatRGBA32Float, kSide, 1, MTLStorageModeShared);
	if (p) {
		uint32_t elements[kElements];
		for (uint32_t i = 0; i < kElements; i++)
			elements[i] = 1000 + i;
		const uint16_t indices[4] = { 0, 1, 2, 3 };
		const MTLDrawPrimitivesIndirectArguments args = { 4, kInstances, 0, (uint32_t)base };
		id<MTLCommandBuffer> cb = [gQueue commandBuffer];
		id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:passInto(t)];
		[e setRenderPipelineState:p];
		[e setVertexBuffer:[gDevice newBufferWithBytes:elements length:sizeof elements options:0] offset:0 atIndex:1];
		if (kind == kDirect)
			[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4 instanceCount:kInstances baseInstance:base];
		else if (kind == kIndexed)
			[e drawIndexedPrimitives:MTLPrimitiveTypeTriangleStrip indexCount:4 indexType:MTLIndexTypeUInt16
			             indexBuffer:[gDevice newBufferWithBytes:indices length:sizeof indices options:0] indexBufferOffset:0
			           instanceCount:kInstances baseVertex:0 baseInstance:base];
		else
			[e drawPrimitives:MTLPrimitiveTypeTriangleStrip indirectBuffer:[gDevice newBufferWithBytes:&args length:sizeof args options:0]
			    indirectBufferOffset:0];
		[e endEncoding];
		why = finish(cb);
	}
	if (!why) {
		static float got[kSide * kSide][4];
		[t getBytes:got bytesPerRow:16 * kSide fromRegion:MTLRegionMake2D(0, 0, kSide, kSide) mipmapLevel:0];
		for (int i = 0; i < kSide * kSide && !why; i++) {
			const int x = i % kSide;
			const float want = x < kInstances ? 1000 + base + x / rate : 0;
			if (got[i][0] != want)
				why = [NSString stringWithFormat:@"instance %d reads %g, not %g", x, got[i][0], want];
		}
	}
	result(name, why);
}

// A slow pass into a level of a depth chain, its start and end sampled, and the start of the pass after it. The work is nearly all of the time
// between the two starts, so the end has to be in the later half of it.
static void timestamps(NSUInteger level, MTLLoadAction load)
{
	if (!begin())
		return;
	NSString *why = nil, *name = [NSString stringWithFormat:@"end timestamp, depth level %lu, %s", (unsigned long)level, load == MTLLoadActionLoad ? "loaded" : "cleared"];
	NSError *error = nil;
	MTLCounterSampleBufferDescriptor *sd = [MTLCounterSampleBufferDescriptor new];
	for (id<MTLCounterSet> s in gDevice.counterSets)
		if ([s.name isEqualToString:MTLCommonCounterSetTimestamp])
			sd.counterSet = s;
	sd.sampleCount = 5, sd.storageMode = MTLStorageModeShared;
	id<MTLCounterSampleBuffer> samples = [gDevice newCounterSampleBufferWithDescriptor:sd error:&error];
	const NSUInteger side = 512;
	id<MTLTexture> t = texture(MTLPixelFormatRGBA32Float, side, 1, MTLStorageModePrivate);
	id<MTLTexture> z = texture(MTLPixelFormatDepth32Float, side << level, level + 3, MTLStorageModePrivate);
	id<MTLRenderPipelineState> p = pipeline(@"full", @"heavy", MTLPixelFormatDepth32Float, 0, &why);
	if (p && !samples)
		why = [NSString stringWithFormat:@"no sample buffer: %@", error.localizedDescription];
	if (!why) {
		const float w[4] = { 1, 1, 1, 1 };
		const uint32_t loops = 4096;
		id<MTLCommandBuffer> cb = [gQueue commandBuffer];
		MTLRenderPassDescriptor *pd = passInto(t);
		pd.depthAttachment.texture = z, pd.depthAttachment.level = level, pd.depthAttachment.storeAction = MTLStoreActionStore;
		pd.depthAttachment.loadAction = MTLLoadActionClear, pd.depthAttachment.clearDepth = 1;
		[[cb renderCommandEncoderWithDescriptor:pd] endEncoding];   // (what the loaded case loads)
		pd.depthAttachment.loadAction = load;
		pd.sampleBufferAttachments[0].sampleBuffer = samples;
		pd.sampleBufferAttachments[0].startOfVertexSampleIndex = 0, pd.sampleBufferAttachments[0].startOfFragmentSampleIndex = 1;
		pd.sampleBufferAttachments[0].endOfVertexSampleIndex = 2, pd.sampleBufferAttachments[0].endOfFragmentSampleIndex = 3;
		id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pd];
		[e setRenderPipelineState:p];
		[e setVertexBytes:w length:sizeof w atIndex:0];
		[e setFragmentBytes:&loops length:4 atIndex:0];
		[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
		[e endEncoding];
		MTLRenderPassDescriptor *after = passInto(t);
		after.sampleBufferAttachments[0].sampleBuffer = samples;
		after.sampleBufferAttachments[0].startOfVertexSampleIndex = 4;
		after.sampleBufferAttachments[0].startOfFragmentSampleIndex = MTLCounterDontSample;
		after.sampleBufferAttachments[0].endOfVertexSampleIndex = MTLCounterDontSample;
		after.sampleBufferAttachments[0].endOfFragmentSampleIndex = MTLCounterDontSample;
		[[cb renderCommandEncoderWithDescriptor:after] endEncoding];
		why = finish(cb);
	}
	if (!why) {
		NSData *data = [samples resolveCounterRange:NSMakeRange(0, 5)];
		const MTLCounterResultTimestamp *at = data.bytes;
		if (data.length != sizeof *at * 5)
			why = [NSString stringWithFormat:@"%lu bytes resolved", (unsigned long)data.length];
		for (int i = 0; i < 5 && !why; i++)
			if (at[i].timestamp == MTLCounterErrorValue || !at[i].timestamp)
				why = [NSString stringWithFormat:@"sample %d not taken", i];
		if (!why) {
			const double whole = (double)at[4].timestamp - (double)at[0].timestamp, end = (double)at[3].timestamp - (double)at[0].timestamp;
			if (whole < 50e3)
				why = [NSString stringWithFormat:@"the pass took %g us only", whole / 1e3];
			else if (end < whole / 2 || end > whole)
				why = [NSString stringWithFormat:@"the pass ends after %g us, the next one starts after %g us", end / 1e3, whole / 1e3];
		}
	}
	result(name, why);
}

int main(int argc, char **argv)
{
	@autoreleasepool {
		if (argc > 1)
			gFirst = atoi(argv[1]), gLast = argc > 2 ? atoi(argv[2]) : gFirst;
		NSError *error = nil;
		gDevice = MTLCreateSystemDefaultDevice(), gQueue = [gDevice newCommandQueue];
		gLibrary = [gDevice newLibraryWithSource:kSource options:nil error:&error];
		if (!gLibrary) {
			printf("FAIL no library: %s\n", error.localizedDescription.UTF8String);
			return 1;
		}
		static const float kW[][4] = { { 1, 1, 1 }, { 4, 4, 4 }, { 0.25f, 0.25f, 0.25f }, { 1, 2, 4 }, { 8, 0.5f, 3 } };
		for (int i = 0; i < 5; i++)   // 1-5
			positions(kW[i]);
		static const NSUInteger kRates[] = { 1, 2, 3, 5 }, kBases[] = { 0, 1, 4, 7 };
		for (int r = 0; r < 4; r++)   // 6-21
			for (int b = 0; b < 4; b++)
				rates(kRates[r], kBases[b], kDirect);
		rates(3, 7, kIndexed), rates(3, 7, kIndirect);   // 22, 23
		timestamps(0, MTLLoadActionClear);   // 24-28
		for (NSUInteger level = 1; level < 3; level++)
			timestamps(level, MTLLoadActionClear), timestamps(level, MTLLoadActionLoad);
		printf("%d of %d cases wrong\n", gWrong, gRun);
	}
	return gWrong != 0;
}
