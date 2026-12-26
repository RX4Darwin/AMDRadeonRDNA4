// msaa-alpha-probe: alpha to one (1 to 8 samples, blended, integer, several attachments, with alpha to coverage, from a binary archive), alpha
// to coverage of a function with several attachments, of one with a depth or stencil and of a pass without a colour, and draws whose sample counts do not agree, which must
// fail their command buffer. Every sample is read by a kernel and checked against values computed here: which of a pixel's samples alpha to
// coverage keeps is the hardware's choice, how many of the target's is not. One line a case; exit 1 when one is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/msaa-alpha-probe.m -o msaa-alpha-probe
//   msaa-alpha-probe [first [last]]
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

enum { N = 32, kMost = 8 };   // the targets' width and height (all of it in a texture's first 64 KB, whatever its samples), a pixel's samples

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"struct Two { float4 a [[color(0)]]; float4 b [[color(1)]]; };\n"
"struct Deep { float4 a [[color(0)]]; float z [[depth(any)]]; };\n"
"struct Marked { float4 a [[color(0)]]; uint s [[stencil]]; };\n"
"vertex float4 all(uint i [[vertex_id]]) { return float4(i == 1 ? 3 : -1, i == 2 ? 3 : -1, 0.5, 1); }\n"
"fragment float4 solid(constant float4 *c [[buffer(0)]]) { return c[0]; }\n"
"fragment uint4 whole(constant float4 *c [[buffer(0)]]) { return uint4(c[0]); }\n"
"fragment Two two(constant float4 *c [[buffer(0)]]) { return { c[0], c[1] }; }\n"
"fragment Deep deep(constant float4 *c [[buffer(0)]]) { return { c[0], c[1].x }; }\n"
"fragment Marked marked(constant float4 *c [[buffer(0)]]) { return { c[0], uint(c[1].x) }; }\n"
"kernel void readMs(texture2d_ms<float> t [[texture(0)]], device float4 *out [[buffer(0)]], uint2 at [[thread_position_in_grid]])\n"
"{ for (uint i = 0; i < t.get_num_samples(); i++) out[(at.y * 32 + at.x) * 8 + i] = t.read(at, i); }\n"
"kernel void readUintMs(texture2d_ms<uint> t [[texture(0)]], device float4 *out [[buffer(0)]], uint2 at [[thread_position_in_grid]])\n"
"{ for (uint i = 0; i < t.get_num_samples(); i++) out[(at.y * 32 + at.x) * 8 + i] = float4(t.read(at, i)); }\n"
"kernel void readDepthMs(depth2d_ms<float> t [[texture(0)]], device float4 *out [[buffer(0)]], uint2 at [[thread_position_in_grid]])\n"
"{ for (uint i = 0; i < t.get_num_samples(); i++) out[(at.y * 32 + at.x) * 8 + i] = float4(t.read(at, i)); }\n"
"kernel void readDepth1(depth2d<float> t [[texture(0)]], device float4 *out [[buffer(0)]], uint2 at [[thread_position_in_grid]])\n"
"{ out[(at.y * 32 + at.x) * 8] = float4(t.read(at)); }\n"
"kernel void readStencil1(texture2d<uint> t [[texture(0)]], device float4 *out [[buffer(0)]], uint2 at [[thread_position_in_grid]])\n"
"{ out[(at.y * 32 + at.x) * 8] = float4(t.read(at).x); }\n"
"kernel void read1(texture2d<float> t [[texture(0)]], device float4 *out [[buffer(0)]], uint2 at [[thread_position_in_grid]])\n"
"{ out[(at.y * 32 + at.x) * 8] = t.read(at); }\n";

typedef struct { float v[4]; } Vec;
typedef Vec Image[N * N][kMost];

static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLLibrary> gLibrary;
static int gCase, gRan, gWrong, gFirst = 1, gLast = 1 << 30;
static Vec (*gA)[kMost], (*gB)[kMost];   // Images

static void check(NSString *name, NSString *(^what)(void)) {
	if (++gCase < gFirst || gCase > gLast)
		return;
	@autoreleasepool {
		NSString *wrong = what();
		gRan++, gWrong += wrong != nil;
		printf("%2d %-56s %s%s\n", gCase, name.UTF8String, wrong ? "FAIL  " : "ok", wrong ? wrong.UTF8String : "");
		fflush(stdout);
	}
}

static id<MTLTexture> texture(MTLPixelFormat format, int samples) {
	MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:N height:N mipmapped:NO];
	d.textureType = samples > 1 ? MTLTextureType2DMultisample : MTLTextureType2D;
	d.sampleCount = samples;
	d.storageMode = MTLStorageModePrivate;
	d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
	return [gDevice newTextureWithDescriptor:d];
}

static NSError *finish(id<MTLCommandBuffer> cb) {   // nil: completed
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[cb addCompletedHandler:^(id<MTLCommandBuffer> b) { (void)b; dispatch_semaphore_signal(done); }];
	[cb commit];
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC))) {
		printf("a command buffer did not finish within 10 s: stopped\n");
		exit(1);
	}
	return cb.status == MTLCommandBufferStatusCompleted ? nil : cb.error ?: [NSError errorWithDomain:@"msaa-alpha-probe" code:1 userInfo:nil];
}

static NSString *fetch(id<MTLTexture> t, NSString *kernel, Image out) {   // the texels as a kernel reads them; nil: read
	NSError *error = nil;
	id<MTLComputePipelineState> p = [gDevice newComputePipelineStateWithFunction:[gLibrary newFunctionWithName:kernel] error:&error];
	if (!p)
		return error.localizedDescription ?: @"no kernel";
	id<MTLBuffer> b = [gDevice newBufferWithLength:sizeof(Image) options:MTLResourceStorageModeShared];
	memset(b.contents, 0xff, sizeof(Image));   // NaN where nothing is written
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	[e setComputePipelineState:p];
	[e setTexture:t atIndex:0];
	[e setBuffer:b offset:0 atIndex:0];
	[e dispatchThreadgroups:MTLSizeMake(N / 8, N / 8, 1) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
	[e endEncoding];
	error = finish(cb);
	memcpy(out, b.contents, sizeof(Image));
	return error ? error.localizedDescription ?: @"not read" : nil;
}

static MTLRenderPipelineDescriptor *describe(NSString *fragment, MTLPixelFormat a, MTLPixelFormat b, int samples, BOOL coverage, BOOL one) {
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [gLibrary newFunctionWithName:@"all"];
	d.fragmentFunction = [gLibrary newFunctionWithName:fragment];
	d.colorAttachments[0].pixelFormat = a;
	d.colorAttachments[1].pixelFormat = b;
	d.rasterSampleCount = samples;
	d.alphaToCoverageEnabled = coverage;
	d.alphaToOneEnabled = one;
	return d;
}

// One draw over all of the targets (cleared to 0, the depth to 1), each nil when there is none. nil: it ran
static NSString *draw(MTLRenderPipelineDescriptor *d, id<MTLRenderPipelineState> p, id<MTLTexture> a, id<MTLTexture> b, id<MTLTexture> z, id<MTLTexture> stencil,
                      const Vec colours[2]) {
	NSError *error = nil;
	p = p ?: [gDevice newRenderPipelineStateWithDescriptor:d error:&error];
	if (!p)
		return error.localizedDescription ?: @"no pipeline";
	MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
	for (int k = 0; k < 2; k++) {
		pass.colorAttachments[k].texture = k ? b : a;
		pass.colorAttachments[k].clearColor = MTLClearColorMake(0, 0, 0, 0);
		pass.colorAttachments[k].loadAction = MTLLoadActionClear;
		pass.colorAttachments[k].storeAction = MTLStoreActionStore;
	}
	pass.depthAttachment.texture = z;
	pass.depthAttachment.clearDepth = 1;
	pass.depthAttachment.loadAction = MTLLoadActionClear;
	pass.depthAttachment.storeAction = MTLStoreActionStore;
	pass.stencilAttachment.texture = stencil;
	pass.stencilAttachment.loadAction = MTLLoadActionClear;
	pass.stencilAttachment.storeAction = MTLStoreActionStore;
	MTLDepthStencilDescriptor *ds = [MTLDepthStencilDescriptor new];
	ds.depthCompareFunction = z ? MTLCompareFunctionLess : MTLCompareFunctionAlways;
	ds.depthWriteEnabled = z != nil;
	if (stencil) {
		MTLStencilDescriptor *face = [MTLStencilDescriptor new];
		face.depthStencilPassOperation = MTLStencilOperationReplace;
		ds.frontFaceStencil = ds.backFaceStencil = face;
	}
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass];
	[e setRenderPipelineState:p];
	if (z || stencil)
		[e setDepthStencilState:[gDevice newDepthStencilStateWithDescriptor:ds]];
	[e setFragmentBytes:colours length:2 * sizeof *colours atIndex:0];
	[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
	[e endEncoding];
	error = finish(cb);
	return error ? error.localizedDescription ?: @"an error" : nil;
}

static NSString *all(Image got, int samples, Vec want) {   // nil: every sample is `want`
	for (int i = 0; i < N * N * samples; i++)
		for (int c = 0; c < 4; c++)
			if (!(fabsf(got[i / samples][i % samples].v[c] - want.v[c]) <= 0.002f))
				return [NSString stringWithFormat:@"(%d, %d) sample %d channel %d: %g, not %g", i / samples % N, i / samples / N, i % samples, c,
				                                  got[i / samples][i % samples].v[c], want.v[c]];
	return nil;
}

// Alpha to coverage: every sample is `want` or `clear`, and of all the target's alpha * samples a pixel are kept (one sample: from 0.5 on all)
static NSString *kept(Image got, int samples, float alpha, Vec want, Vec clear) {
	int n = 0;
	for (int i = 0; i < N * N * samples; i++) {
		const float *g = got[i / samples][i % samples].v;
		const BOOL is = !memcmp(g, want.v, sizeof want);
		if (!is && memcmp(g, clear.v, sizeof clear))
			return [NSString stringWithFormat:@"alpha %g: a sample of %g %g %g %g", alpha, g[0], g[1], g[2], g[3]];
		n += is;
	}
	const float mean = (float)n / (N * N), wanted = samples == 1 ? alpha >= 0.5f : alpha * samples;
	return fabsf(mean - wanted) > 0.01f ? [NSString stringWithFormat:@"alpha %g keeps %g of %d samples a pixel, not %g", alpha, mean, samples, wanted] : nil;
}

static const MTLPixelFormat kFloat = MTLPixelFormatRGBA32Float, kNone = MTLPixelFormatInvalid;
static const Vec kZero = { { 0, 0, 0, 0 } };
static NSString *reader(int samples) { return samples > 1 ? @"readMs" : @"read1"; }

static void toOne(void) {
	static const Vec c[2] = { { { 0.5f, 0.25f, 0.125f, 0.25f } }, { { 0.75f, 2, 3, 0.5f } } };
	for (int samples = 1; samples <= kMost; samples *= 2)
		check([NSString stringWithFormat:@"%dx alpha to one", samples], ^NSString * {
			id<MTLTexture> t = texture(kFloat, samples);
			return draw(describe(@"solid", kFloat, kNone, samples, NO, YES), nil, t, nil, nil, nil, c) ?: fetch(t, reader(samples), gA) ?:
			       all(gA, samples, (Vec) { { 0.5f, 0.25f, 0.125f, 1 } });
		});
	check(@"4x alpha as it is without it", ^NSString * {
		id<MTLTexture> t = texture(kFloat, 4);
		return draw(describe(@"solid", kFloat, kNone, 4, NO, NO), nil, t, nil, nil, nil, c) ?: fetch(t, @"readMs", gA) ?: all(gA, 4, c[0]);
	});
	check(@"4x alpha to one, blended by the source's alpha", ^NSString * {   // (which is 1 then: the colour as it is)
		id<MTLTexture> t = texture(MTLPixelFormatRGBA8Unorm, 4);
		MTLRenderPipelineDescriptor *d = describe(@"solid", MTLPixelFormatRGBA8Unorm, kNone, 4, NO, YES);
		d.colorAttachments[0].blendingEnabled = YES;
		d.colorAttachments[0].sourceRGBBlendFactor = MTLBlendFactorSourceAlpha;
		d.colorAttachments[0].destinationRGBBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
		return draw(d, nil, t, nil, nil, nil, c) ?: fetch(t, @"readMs", gA) ?: all(gA, 4, (Vec) { { 128 / 255.f, 64 / 255.f, 32 / 255.f, 1 } });
	});
	check(@"4x alpha to one, an integer target left alone", ^NSString * {
		const Vec w[2] = { { { 1, 2, 3, 40 } } };
		id<MTLTexture> t = texture(MTLPixelFormatRGBA8Uint, 4);
		return draw(describe(@"whole", MTLPixelFormatRGBA8Uint, kNone, 4, NO, YES), nil, t, nil, nil, nil, w) ?: fetch(t, @"readUintMs", gA) ?: all(gA, 4, w[0]);
	});
	for (int samples = 1; samples <= 4; samples *= 4)
		check([NSString stringWithFormat:@"%dx alpha to one, two attachments", samples], ^NSString * {
			id<MTLTexture> a = texture(kFloat, samples), b = texture(kFloat, samples);
			return draw(describe(@"two", kFloat, kFloat, samples, NO, YES), nil, a, b, nil, nil, c) ?: fetch(a, reader(samples), gA) ?:
			       fetch(b, reader(samples), gB) ?: all(gA, samples, (Vec) { { 0.5f, 0.25f, 0.125f, 1 } }) ?: all(gB, samples, (Vec) { { 0.75f, 2, 3, 1 } });
		});
	for (int samples = 1; samples <= kMost; samples *= 2)
		check([NSString stringWithFormat:@"%dx alpha to coverage, then to one", samples], ^NSString * {
			NSString *what = nil;
			for (int i = 0; i <= 4 && !what; i++) {
				const Vec from[2] = { { { 1, 2, 3, i / 4.f } } };
				id<MTLTexture> t = texture(kFloat, samples);
				what = draw(describe(@"solid", kFloat, kNone, samples, YES, YES), nil, t, nil, nil, nil, from) ?: fetch(t, reader(samples), gA) ?:
				       kept(gA, samples, i / 4.f, (Vec) { { 1, 2, 3, 1 } }, kZero);
			}
			return what;
		});
	check(@"4x alpha to coverage, then to one, beside a depth", ^NSString * {
		const Vec from[2] = { { { 1, 2, 3, 0.5f } }, { { 0.125f } } };
		id<MTLTexture> t = texture(kFloat, 4), z = texture(MTLPixelFormatDepth32Float, 4);
		MTLRenderPipelineDescriptor *d = describe(@"deep", kFloat, kNone, 4, YES, YES);
		d.depthAttachmentPixelFormat = z.pixelFormat;
		return draw(d, nil, t, nil, z, nil, from) ?: fetch(t, @"readMs", gA) ?: fetch(z, @"readDepthMs", gB) ?: kept(gA, 4, 0.5f, (Vec) { { 1, 2, 3, 1 } }, kZero) ?:
		       kept(gB, 4, 0.5f, (Vec) { { 0.125f, 0.125f, 0.125f, 0.125f } }, (Vec) { { 1, 1, 1, 1 } });
	});
}

static void toCoverage(void) {
	for (int one = 0; one < 2; one++)
		for (int samples = 1; samples <= kMost; samples *= 2)   // by the first's alpha in both
			check([NSString stringWithFormat:@"%dx alpha to coverage%s, two attachments", samples, one ? " and to one" : ""], ^NSString * {
				NSString *what = nil;
				for (int i = 0; i <= 4 && !what; i++) {
					const float alpha = i / 4.f;
					const Vec from[2] = { { { 1, 2, 3, alpha } }, { { 4, 5, 6, 1 - alpha } } };
					id<MTLTexture> a = texture(kFloat, samples), b = texture(kFloat, samples);
					what = draw(describe(@"two", kFloat, kFloat, samples, YES, one), nil, a, b, nil, nil, from) ?: fetch(a, reader(samples), gA) ?:
					       fetch(b, reader(samples), gB) ?: kept(gA, samples, alpha, (Vec) { { 1, 2, 3, one ? 1 : alpha } }, kZero) ?:
					       kept(gB, samples, alpha, (Vec) { { 4, 5, 6, one ? 1 : 1 - alpha } }, kZero);
					for (int k = 0; k < N * N * samples && !what; k++)
						if ((gA[k / samples][k % samples].v[0] != 0) != (gB[k / samples][k % samples].v[0] != 0))
							what = [NSString stringWithFormat:@"alpha %g: the two keep different samples", alpha];
				}
				return what;
			});
	for (int samples = 2; samples <= kMost; samples *= 2)
		check([NSString stringWithFormat:@"%dx alpha to coverage, a depth and no colour", samples], ^NSString * {
			NSString *what = nil;
			for (int i = 0; i <= 4 && !what; i++) {
				const Vec from[2] = { { { 1, 2, 3, i / 4.f } } };
				id<MTLTexture> z = texture(MTLPixelFormatDepth32Float, samples);
				MTLRenderPipelineDescriptor *d = describe(@"solid", kNone, kNone, samples, YES, NO);
				d.depthAttachmentPixelFormat = z.pixelFormat;
				what = draw(d, nil, nil, nil, z, nil, from) ?: fetch(z, @"readDepthMs", gA) ?:
				       kept(gA, samples, i / 4.f, (Vec) { { 0.5f, 0.5f, 0.5f, 0.5f } }, (Vec) { { 1, 1, 1, 1 } });
			}
			return what;
		});
}

// One sample a pixel, dropped by alpha to coverage: the depth or stencil value the function gives must go with the colour
static void droppedWithIt(void) {
	for (int k = 0; k < 2; k++)
		check(k ? @"1x alpha to coverage, a stencil from the function" : @"1x alpha to coverage, a depth from the function", ^NSString * {
			NSString *what = nil;
			for (int i = 0; i <= 4 && !what; i++) {
				const float value = k ? 0x15 : 0.125f, clear = k ? 0 : 1;
				const Vec from[2] = { { { 1, 2, 3, i / 4.f } }, { { value } } };
				id<MTLTexture> t = texture(kFloat, 1), z = texture(k ? MTLPixelFormatStencil8 : MTLPixelFormatDepth32Float, 1);
				MTLRenderPipelineDescriptor *d = describe(k ? @"marked" : @"deep", kFloat, kNone, 1, YES, NO);
				if (k)
					d.stencilAttachmentPixelFormat = z.pixelFormat;
				else
					d.depthAttachmentPixelFormat = z.pixelFormat;
				what = draw(d, nil, t, nil, k ? nil : z, k ? z : nil, from) ?: fetch(t, @"read1", gA) ?: fetch(z, k ? @"readStencil1" : @"readDepth1", gB) ?:
				       kept(gA, 1, i / 4.f, from[0], kZero) ?:
				       kept(gB, 1, i / 4.f, (Vec) { { value, value, value, value } }, (Vec) { { clear, clear, clear, clear } });
			}
			return what;
		});
}

// Sample counts that do not agree: an error, not a picture
static void refusals(void) {
	static const struct { int pipeline, target; MTLPixelFormat beside; } kUses[] = {   // beside: a depth or stencil attachment of one sample
		{ 1, 4, MTLPixelFormatInvalid }, { 4, 1, MTLPixelFormatInvalid }, { 2, 8, MTLPixelFormatInvalid },
		{ 4, 4, MTLPixelFormatDepth32Float }, { 4, 4, MTLPixelFormatStencil8 },
	};
	static const Vec c[2] = { { { 1, 1, 1, 1 } } };
	for (size_t k = 0; k < sizeof kUses / sizeof *kUses; k++) {
		const int samples = kUses[k].pipeline, target = kUses[k].target;
		const MTLPixelFormat f = kUses[k].beside;
		check(f ? [NSString stringWithFormat:@"%dx, a %s of one sample: refused", target, f == MTLPixelFormatStencil8 ? "stencil" : "depth"]
		        : [NSString stringWithFormat:@"a pipeline of %d into a target of %d: refused", samples, target], ^NSString * {
			MTLRenderPipelineDescriptor *d = describe(@"solid", kFloat, kNone, samples, NO, NO);
			id<MTLTexture> t = texture(kFloat, target), other = f ? texture(f, 1) : nil;
			id<MTLRenderPipelineState> p;
			NSError *error = nil;
			if (f == MTLPixelFormatStencil8)
				d.stencilAttachmentPixelFormat = f;
			else
				d.depthAttachmentPixelFormat = f;
			if (!(p = [gDevice newRenderPipelineStateWithDescriptor:d error:&error]) || !t || (f && !other))
				return error.localizedDescription ?: @"no texture";
			return draw(d, p, t, nil, f == MTLPixelFormatDepth32Float ? other : nil, f == MTLPixelFormatStencil8 ? other : nil, c) ? nil : @"drawn without an error";
		});
	}
	check(@"4x, and all agree: drawn", ^NSString * {
		id<MTLTexture> t = texture(kFloat, 4), z = texture(MTLPixelFormatDepth32Float, 4);
		MTLRenderPipelineDescriptor *d = describe(@"solid", kFloat, kNone, 4, NO, NO);
		d.depthAttachmentPixelFormat = z.pixelFormat;
		return draw(d, nil, t, nil, z, nil, c) ?: fetch(t, @"readMs", gA) ?: all(gA, 4, c[0]);
	});
}

// An archive's translation without alpha to one is not the one with it
static void archives(void) {
	static const Vec c[2] = { { { 0.5f, 0.25f, 0.125f, 0.25f } } };
	id<MTLBinaryArchive> a = [gDevice newBinaryArchiveWithDescriptor:[MTLBinaryArchiveDescriptor new] error:nil];
	NSString *(^use)(BOOL, BOOL) = ^NSString *(BOOL one, BOOL held) {
		NSError *error = nil;
		MTLRenderPipelineDescriptor *d = describe(@"solid", kFloat, kNone, 4, NO, one);
		d.binaryArchives = a ? @[ a ] : nil;
		id<MTLRenderPipelineState> p = [gDevice newRenderPipelineStateWithDescriptor:d options:MTLPipelineOptionFailOnBinaryArchiveMiss reflection:nil error:&error];
		if (held != (p != nil))
			return held ? error.localizedDescription ?: @"a miss" : @"found in the archive";
		id<MTLTexture> t = texture(kFloat, 4);
		return draw(d, p, t, nil, nil, nil, c) ?: fetch(t, @"readMs", gA) ?: all(gA, 4, (Vec) { { 0.5f, 0.25f, 0.125f, one ? 1 : 0.25f } });
	};
	NSError *error = nil;
	const BOOL added = [a addRenderPipelineFunctionsWithDescriptor:describe(@"solid", kFloat, kNone, 4, NO, NO) error:&error];
	check(@"archived without alpha to one: found", ^NSString * { return added ? use(NO, YES) : error.localizedDescription ?: @"not archived"; });
	check(@"the same with alpha to one: a miss", ^NSString * { return use(YES, NO); });
	check(@"archived with it too: found", ^NSString * {
		NSError *why = nil;
		return [a addRenderPipelineFunctionsWithDescriptor:describe(@"solid", kFloat, kNone, 4, NO, YES) error:&why] ? use(YES, YES) ?: use(NO, YES)
		                                                                                                         : why.localizedDescription ?: @"not archived";
	});
}

// Rasterization off: no sample is drawn, so the pipeline's count is nobody's concern
static void withoutRaster(void) {
	check(@"rasterization off, a pipeline of 1 into a target of 4: taken", ^NSString * {
		static const Vec c[2] = { { { 1, 1, 1, 1 } } };
		MTLRenderPipelineDescriptor *d = describe(@"solid", kFloat, kNone, 1, NO, NO);
		d.rasterizationEnabled = NO;
		id<MTLTexture> t = texture(kFloat, 4);
		return t ? draw(d, nil, t, nil, nil, nil, c) : @"no texture";
	});
}

int main(int argc, char **argv) {
	@autoreleasepool {
		NSError *error = nil;
		gFirst = argc > 1 ? atoi(argv[1]) : gFirst;
		gLast = argc > 2 ? atoi(argv[2]) : gLast;
		gDevice = MTLCreateSystemDefaultDevice();
		gQueue = [gDevice newCommandQueue];
		gLibrary = [gDevice newLibraryWithSource:kSource options:nil error:&error];
		if (!gQueue || !gLibrary) {
			printf("no device, queue or library: %s\n", error.localizedDescription.UTF8String);
			return 1;
		}
		printf("%s\n", gDevice.name.UTF8String);
		gA = calloc(1, sizeof(Image)), gB = calloc(1, sizeof(Image));
		toOne();
		toCoverage();
		refusals();
		archives();
		withoutRaster();
		droppedWithIt();
		printf("%d of %d cases wrong\n", gWrong, gRan);
	}
	return gWrong != 0;
}
