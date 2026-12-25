// stage-limits-probe: Metal's limits at a stage's edges. Vertex functions with 17 to 31 attributes (every kind of format, per vertex, per instance,
// constant, gaps, indirect command buffers, control points), 17 to 32 values between the stages (interpolated each way, flat, multisampled, more
// of them at once than the attribute ring holds), kernels with 17 to 128 textures (read, sampled, written, arrays). Each pixel or element is
// compared with the CPU's own value. Prints one line a case; exit 1 when one is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/stage-limits-probe.m -o stage-limits-probe
//   ./stage-limits-probe [first case [last case]]   (all of them without one)
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

#define COUNT(a) ((int)(sizeof(a) / sizeof(a)[0]))
#define NAME(...) [NSString stringWithFormat:__VA_ARGS__]

enum { W = 256, H = 128, kTile = 32 };   // the small target: 8 x 4 tiles, a value each

static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static int gCase, gRun, gWrong, gFrom = 1, gTo = 1 << 30;

static void run(NSString *name, NSString *(^body)(void)) {   // body: nil, or what is wrong
	if (++gCase < gFrom || gCase > gTo)
		return;
	gRun++;
	@autoreleasepool {
		NSString *why = body();
		gWrong += why != nil;
		printf("%3d %-72s %s\n", gCase, name.UTF8String, why ? why.UTF8String : "ok");
		fflush(stdout);
	}
}

static uint32_t mix(uint32_t a, uint32_t b) {
	uint32_t h = a * 0x9e3779b1u ^ (b + 0x7f4a7c15u) * 0x85ebca6bu;
	h ^= h >> 15, h *= 0x2c1b3c6du, h ^= h >> 12, h *= 0x297a2d39u;
	return h ^ h >> 15;
}

static id<MTLLibrary> library(NSString *source, NSString **why) {
	NSError *error = nil;
	id<MTLLibrary> l = [gDevice newLibraryWithSource:[@"#include <metal_stdlib>\nusing namespace metal;\n" stringByAppendingString:source] options:nil error:&error];
	if (!l)
		*why = NAME(@"no library: %@", error.localizedDescription);
	return l;
}
static id<MTLTexture> target(MTLPixelFormat format, int w, int h, int samples) {
	MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:w height:h mipmapped:NO];
	d.textureType = samples > 1 ? MTLTextureType2DMultisample : MTLTextureType2D;
	d.sampleCount = samples;
	d.storageMode = MTLStorageModePrivate;
	d.usage = MTLTextureUsageRenderTarget;
	return [gDevice newTextureWithDescriptor:d];
}
static NSString *finish(id<MTLCommandBuffer> cb) {
	[cb commit];
	[cb waitUntilCompleted];
	return cb.error ? NAME(@"the command buffer: %@", cb.error.localizedDescription) : nil;
}
// One pass into a new target (clear: -1 everywhere), read back as floats (RGBA32Float; samples > 1: RGBA16Float, resolved)
static NSString *pass(int w, int h, int samples, void (^draws)(id<MTLRenderCommandEncoder>), float (**pixels)[4]) {
	const MTLPixelFormat format = samples > 1 ? MTLPixelFormatRGBA16Float : MTLPixelFormatRGBA32Float;
	id<MTLTexture> one = target(format, w, h, 1), many = samples > 1 ? target(format, w, h, samples) : nil;
	const NSUInteger bytes = samples > 1 ? 8 : 16;
	id<MTLBuffer> back = [gDevice newBufferWithLength:bytes * w * h options:MTLResourceStorageModeShared];
	if (!one || (samples > 1 && !many) || !back)
		return @"no target";
	MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor];
	p.colorAttachments[0].texture = many ?: one;
	p.colorAttachments[0].resolveTexture = many ? one : nil;
	p.colorAttachments[0].loadAction = MTLLoadActionClear;
	p.colorAttachments[0].clearColor = MTLClearColorMake(-1, -1, -1, -1);
	p.colorAttachments[0].storeAction = many ? MTLStoreActionMultisampleResolve : MTLStoreActionStore;
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:p];
	draws(e);
	[e endEncoding];
	id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
	[b copyFromTexture:one sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(w, h, 1)
	             toBuffer:back destinationOffset:0 destinationBytesPerRow:bytes * w destinationBytesPerImage:bytes * w * h];
	[b endEncoding];
	NSString *why = finish(cb);
	if (why)
		return why;
	NSMutableData *all = [NSMutableData dataWithLength:16 * w * h];
	*pixels = (float (*)[4])all.mutableBytes;
	for (int i = 0; i < 4 * w * h; i++)
		(*pixels)[i / 4][i % 4] = samples > 1 ? (float)((const __fp16 *)back.contents)[i] : ((const float *)back.contents)[i];
	static NSData *kept __attribute__((unused));   // (until the next pass)
	kept = all;
	return nil;
}
static id<MTLRenderPipelineState> pipeline(id<MTLLibrary> l, MTLVertexDescriptor *vd, int samples, BOOL commands, NSString **why) {
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [l newFunctionWithName:@"vs"];
	d.fragmentFunction = [l newFunctionWithName:@"fs"];
	d.vertexDescriptor = vd;
	d.rasterSampleCount = samples;
	d.colorAttachments[0].pixelFormat = samples > 1 ? MTLPixelFormatRGBA16Float : MTLPixelFormatRGBA32Float;
	d.supportIndirectCommandBuffers = commands;
	NSError *error = nil;
	id<MTLRenderPipelineState> p = [gDevice newRenderPipelineStateWithDescriptor:d error:&error];
	if (!p)
		*why = NAME(@"no pipeline: %@", error.localizedDescription);
	return p;
}

// ---- attributes: a point a vertex and instance, a row an attribute

enum { kFloatKind, kHalf, kUnorm, kSnorm, kUint, kSint };
static const struct { MTLVertexFormat format; int kind, bytes, count; BOOL bgra; } kFormats[] = {   // (bytes: of a component)
	{ MTLVertexFormatFloat4, kFloatKind, 4, 4 },          { MTLVertexFormatUChar4Normalized, kUnorm, 1, 4 }, { MTLVertexFormatHalf2, kHalf, 2, 2 },
	{ MTLVertexFormatFloat, kFloatKind, 4, 1 },           { MTLVertexFormatShort4, kSint, 2, 4 },            { MTLVertexFormatFloat3, kFloatKind, 4, 3 },
	{ MTLVertexFormatUInt2, kUint, 4, 2 },                { MTLVertexFormatShort2Normalized, kSnorm, 2, 2 }, { MTLVertexFormatHalf4, kHalf, 2, 4 },
	{ MTLVertexFormatUChar4, kUint, 1, 4 },               { MTLVertexFormatFloat2, kFloatKind, 4, 2 },       { MTLVertexFormatInt3, kSint, 4, 3 },
	{ MTLVertexFormatUChar4Normalized_BGRA, kUnorm, 1, 4, YES }, { MTLVertexFormatUShort4Normalized, kUnorm, 2, 4 }, { MTLVertexFormatChar4, kSint, 1, 4 },
};
enum { kVertices = 12, kInstances = 4, kStreams = 4 };   // the streams: per vertex, per instance, every second instance, constant
static const int kStreamBuffer[kStreams] = { 30, 3, 28, 9 };

// A component's bits and, from those, the value a shader has to see
static uint32_t component(int format, uint32_t seed) {
	const uint32_t r = mix(seed, 77);
	const int kind = kFormats[format].kind, bits = 8 * kFormats[format].bytes;
	if (kind == kFloatKind) {
		const float f = (int)(r % 20001) / 16.0f - 625;
		uint32_t u;
		memcpy(&u, &f, 4);
		return u;
	}
	if (kind == kHalf) {
		const __fp16 f = (int)(r % 2001) / 16.0f - 62.5f;
		uint16_t u;
		memcpy(&u, &f, 2);
		return u;
	}
	return bits == 32 ? (kind == kSint ? (uint32_t)((int)(r % 2000001) - 1000000) : r % 1000000) : r & ((1u << bits) - 1);
}
static double decoded(int format, uint32_t u) {
	const int kind = kFormats[format].kind, bits = 8 * kFormats[format].bytes;
	if (kind == kFloatKind) {
		float f;
		memcpy(&f, &u, 4);
		return f;
	}
	if (kind == kHalf) {
		const uint16_t h = (uint16_t)u;
		__fp16 f;
		memcpy(&f, &h, 2);
		return f;
	}
	const int64_t s = bits == 32 ? (int32_t)u : (int32_t)(u << (32 - bits)) >> (32 - bits);
	return kind == kUint ? u : kind == kSint ? s : kind == kUnorm ? u / (double)((1ull << bits) - 1) : MAX(s / (double)((1 << (bits - 1)) - 1), -1.0);
}

enum { kPlain, kDynamicStride, kIndexed, kCommands };

static NSString *attributes(uint32_t mask, int how) {
	NSMutableString *in = [NSMutableString string], *cases = [NSMutableString string];
	MTLVertexDescriptor *vd = [MTLVertexDescriptor vertexDescriptor];
	NSUInteger offset[31] = {}, stride[kStreams] = {};
	int count = 0;
	for (int a = 0; a < 31; a++) {
		if (!(mask >> a & 1))
			continue;
		const int f = a % COUNT(kFormats), s = (a * 7 + a / 4) % kStreams;
		const char *type = kFormats[f].kind == kUint ? "uint4" : kFormats[f].kind == kSint ? "int4" : "float4";
		[in appendFormat:@"%s a%d [[attribute(%d)]]; ", type, a, a];
		[cases appendFormat:@"case %d: v = float4(in.a%d); break; ", a, a];
		offset[a] = stride[s], stride[s] += (kFormats[f].bytes * kFormats[f].count + 3) & ~3;
		vd.attributes[a].format = kFormats[f].format;
		vd.attributes[a].offset = offset[a];
		vd.attributes[a].bufferIndex = kStreamBuffer[s];
		count++;
	}
	NSString *why = nil;
	id<MTLLibrary> l = library(NAME(@"struct In { %@ }; struct Out { float4 p [[position]]; float size [[point_size]]; float4 v [[flat]]; };\n"
	                                 "vertex Out vs(In in [[stage_in]], constant uint &k [[buffer(0)]], uint i [[vertex_id]], uint n [[instance_id]]) {\n"
	                                 "  float4 v = 0; switch (k) { %@ }\n"
	                                 "  return { float4((i + %d * n + 0.5) / %d * 2 - 1, 1 - (k + 0.5) / %d * 2, 0, 1), 1, v }; }\n"
	                                 "fragment float4 fs(Out in [[stage_in]]) { return in.v; }\n", in, cases, kVertices, W, H), &why);
	if (why)
		return why;
	static const MTLVertexStepFunction kSteps[kStreams] = { MTLVertexStepFunctionPerVertex, MTLVertexStepFunctionPerInstance, MTLVertexStepFunctionPerInstance,
	                                                        MTLVertexStepFunctionConstant };
	static const int kElements[kStreams] = { kVertices, kInstances, (kInstances + 1) / 2, 1 };
	id<MTLBuffer> stream[kStreams] = {};
	for (int s = 0; s < kStreams; s++) {
		if (!stride[s])
			continue;
		MTLVertexBufferLayoutDescriptor *o = vd.layouts[kStreamBuffer[s]];
		o.stepFunction = kSteps[s], o.stepRate = s == 2 ? 2 : s == 3 ? 0 : 1;
		o.stride = stride[s];
		if (how == kDynamicStride)
			if (@available(macOS 14.0, *))
				o.stride = MTLBufferLayoutStrideDynamic;
		stream[s] = [gDevice newBufferWithLength:stride[s] * kElements[s] options:MTLResourceStorageModeShared];
	}
	for (int a = 0; a < 31; a++) {
		const int f = a % COUNT(kFormats), s = (a * 7 + a / 4) % kStreams;
		for (int e = 0; (mask >> a & 1) && e < kElements[s]; e++)
			for (int c = 0; c < kFormats[f].count; c++) {
				const uint32_t bits = component(f, a * 4096 + e * 8 + c);
				memcpy((uint8_t *)stream[s].contents + e * stride[s] + offset[a] + c * kFormats[f].bytes, &bits, kFormats[f].bytes);
			}
	}
	id<MTLRenderPipelineState> p = pipeline(l, vd, 1, how == kCommands, &why);
	if (!p)
		return why;
	id<MTLBuffer> which = [gDevice newBufferWithLength:256 * 31 options:MTLResourceStorageModeShared];
	uint16_t index[kVertices];
	for (int i = 0; i < 31; i++)
		*(uint32_t *)((uint8_t *)which.contents + 256 * i) = i;
	for (int i = 0; i < kVertices; i++)
		index[i] = kVertices - 1 - i;
	id<MTLBuffer> indices = [gDevice newBufferWithBytes:index length:sizeof index options:MTLResourceStorageModeShared];
	id<MTLIndirectCommandBuffer> icb = nil;
	if (how == kCommands) {
		MTLIndirectCommandBufferDescriptor *d = [MTLIndirectCommandBufferDescriptor new];
		d.commandTypes = MTLIndirectCommandTypeDraw;
		d.inheritBuffers = NO, d.inheritPipelineState = NO;
		d.maxVertexBufferBindCount = 31, d.maxFragmentBufferBindCount = 1;
		icb = [gDevice newIndirectCommandBufferWithDescriptor:d maxCommandCount:31 options:MTLResourceStorageModeShared];
		if (!icb)
			return @"no indirect command buffer";
		for (int a = 0; a < 31; a++) {
			id<MTLIndirectRenderCommand> c = [icb indirectRenderCommandAtIndex:a];
			if (!(mask >> a & 1)) {
				[c reset];
				continue;
			}
			[c setRenderPipelineState:p];
			[c setVertexBuffer:which offset:256 * a atIndex:0];
			for (int s = 0; s < kStreams; s++)
				if (stream[s])
					[c setVertexBuffer:stream[s] offset:0 atIndex:kStreamBuffer[s]];
			[c drawPrimitives:MTLPrimitiveTypePoint vertexStart:0 vertexCount:kVertices instanceCount:kInstances baseInstance:0];
		}
	}
	float (*got)[4] = NULL;
	__strong id<MTLBuffer> *const streams = stream;   // (a block takes no array)
	const NSUInteger *const strides = stride;
	why = pass(W, H, 1, ^(id<MTLRenderCommandEncoder> e) {
		[e setRenderPipelineState:p];
		for (int s = 0; s < kStreams; s++) {
			if (!streams[s])
				continue;
			if (how == kDynamicStride) {
				if (@available(macOS 14.0, *))
					[e setVertexBuffer:streams[s] offset:0 attributeStride:strides[s] atIndex:kStreamBuffer[s]];
			} else if (how != kCommands)
				[e setVertexBuffer:streams[s] offset:0 atIndex:kStreamBuffer[s]];
			[e useResource:streams[s] usage:MTLResourceUsageRead stages:MTLRenderStageVertex];
		}
		[e useResource:which usage:MTLResourceUsageRead stages:MTLRenderStageVertex];
		if (how == kCommands)
			[e executeCommandsInBuffer:icb withRange:NSMakeRange(0, 31)];
		for (int a = 0; how != kCommands && a < 31; a++) {
			if (!(mask >> a & 1))
				continue;
			[e setVertexBuffer:which offset:256 * a atIndex:0];
			if (how == kIndexed)
				[e drawIndexedPrimitives:MTLPrimitiveTypePoint indexCount:kVertices indexType:MTLIndexTypeUInt16 indexBuffer:indices indexBufferOffset:0 instanceCount:kInstances];
			else
				[e drawPrimitives:MTLPrimitiveTypePoint vertexStart:0 vertexCount:kVertices instanceCount:kInstances];
		}
	}, &got);
	if (why)
		return why;
	int wrong = 0;
	NSString *first = nil;
	for (int y = 0; y < H; y++)
		for (int x = 0; x < W; x++)
			for (int c = 0; c < 4; c++) {
				double want = -1;   // (the clear)
				if (y < 31 && (mask >> y & 1) && x < kVertices * kInstances) {
					const int f = y % COUNT(kFormats), s = (y * 7 + y / 4) % kStreams, v = x % kVertices, n = x / kVertices;
					const int e = s == 0 ? v : s == 1 ? n : s == 2 ? n / 2 : 0, from = kFormats[f].bgra && c < 3 ? 2 - c : c;
					want = c < kFormats[f].count ? decoded(f, component(f, y * 4096 + e * 8 + from)) : c == 3;
				}
				const float g = got[y * W + x][c];
				if (!(fabs(g - want) <= 1e-6 * MAX(fabs(want), 1)) && !wrong++)
					first = NAME(@"attribute %d, vertex %d, instance %d, component %d: %g, not %g", y, x % kVertices, x / kVertices, c, g, want);
			}
	return wrong ? NAME(@"%d wrong of %d attributes; %@", wrong, count, first) : nil;
}

// ---- values between the stages: a triangle a value, each in its tile

typedef struct { const char *type, *how; int count; BOOL flat, linear, half; } Kind;
static const Kind kAllFloat4 = { "float4", "", 4 };
static const Kind kKinds[] = {
	{ "float4", "", 4 }, { "float", "", 1 }, { "uint", "[[flat]]", 1, YES }, { "float3", "[[center_no_perspective]]", 3, NO, YES }, { "half4", "", 4, NO, NO, YES },
	{ "float2", "[[centroid_perspective]]", 2 }, { "int3", "[[flat]]", 3, YES }, { "float4", "[[center_no_perspective]]", 4, NO, YES }, { "float2", "[[flat]]", 2, YES },
	{ "half", "", 1, NO, NO, YES }, { "float3", "", 3 }, { "int2", "[[flat]]", 2, YES }, { "float2", "[[sample_perspective]]", 2 },
};
static Kind kindOf(int k, BOOL mixed) { return mixed ? kKinds[k % COUNT(kKinds)] : kAllFloat4; }
static BOOL integers(Kind k) { return !strncmp(k.type, "uint", 4) || !strncmp(k.type, "int", 3); }

static const int kCorner[3][2] = { { 1, 1 }, { 31, 3 }, { 5, 30 } };   // of a tile's triangle, in pixels
static const float kW[3] = { 1, 4, 2 };

static float datum(int value, int c, int corner, Kind k) {
	const uint32_t r = mix(value * 4 + c, corner + 1000);
	return !integers(k) ? (int)(r % 1025) / 64.0f - 8 : k.type[0] == 'u' ? (int)(r % 50000) : (int)(r % 50000) - 25000;   // (16-bit floats hold them)
}
// value `value`'s component c at the pixel's centre; NAN: outside the triangle, INFINITY: not decided here (next to an edge)
static double interpolated(int value, int c, Kind k, const float w[3], int px, int py) {
	const double x = px + 0.5, y = py + 0.5;
	double l[3], least = 1;
	const double area = (kCorner[1][0] - kCorner[0][0]) * (double)(kCorner[2][1] - kCorner[0][1]) - (kCorner[1][1] - kCorner[0][1]) * (double)(kCorner[2][0] - kCorner[0][0]);
	for (int i = 0; i < 3; i++) {
		const int *a = kCorner[(i + 1) % 3], *b = kCorner[(i + 2) % 3];
		l[i] = ((b[0] - a[0]) * (y - a[1]) - (b[1] - a[1]) * (x - a[0])) / area;
		least = MIN(least, l[i]);
	}
	if (least < -0.06)
		return NAN;
	if (least < 0.06)
		return INFINITY;
	if (c >= k.count)
		return 0;
	if (k.flat)
		return datum(value, c, 0, k);
	double sum = 0, over = 0;
	for (int i = 0; i < 3; i++) {
		const double share = k.linear ? l[i] : l[i] / w[i];
		sum += share * datum(value, c, i, k), over += share;
	}
	return sum / over;
}
static NSString *asFloat4(NSString *value, Kind k) {   // as a float4, 0 where it has no component
	static const char *const kRest[] = { "", ", 0, 0, 0)", ", 0, 0)", ", 0)", ")" };
	return NAME(@"float4(float%s(%@)%s", k.count == 1 ? "" : NAME(@"%d", k.count).UTF8String, value, kRest[k.count]);
}
static NSString *compareTiles(float (*got)[4], int n, Kind (^kind)(int), int (^source)(int), const float w[3], BOOL coarse) {
	int wrong = 0, checked = 0;
	NSString *first = nil;
	for (int y = 0; y < H; y++)
		for (int x = 0; x < W; x++) {
			const int tile = y / kTile * (W / kTile) + x / kTile;
			for (int c = 0; c < 4; c++) {
				const int value = tile < n ? source(tile) : 0;
				const Kind k = kind(value);
				double want = tile < n ? interpolated(value, c, k, w, x % kTile, y % kTile) : NAN;
				if (isinf(want))
					continue;
				want = isnan(want) ? -1 : want, checked++;
				const double room = k.flat && !coarse ? 0 : coarse ? 1e-3 * MAX(fabs(want), 16) : k.half ? 0.02 : 0.004;
				if (!(fabs(got[y * W + x][c] - want) <= room) && !wrong++)
					first = NAME(@"value %d (%s %s), pixel %d,%d, component %d: %g, not %g", value, k.type, k.how, x % kTile, y % kTile, c, got[y * W + x][c], want);
			}
		}
	return wrong ? NAME(@"%d of %d wrong; %@", wrong, checked, first) : nil;
}

// The corner's place in value k's tile, and the data: float d[corner][32][4]
static NSString *const kPlaced = @"static float4 placed(uint k, uint i, constant float4 *corner) {\n"
                                  "  const float2 at = corner[i].xy + float2(k % 8, k / 8) * 32; return float4(at.x / 128 - 1, 1 - at.y / 64, 0.5, 1) * corner[i].w; }\n";
static id<MTLBuffer> valueData(int n, Kind (^kind)(int)) {
	id<MTLBuffer> b = [gDevice newBufferWithLength:3 * 32 * 16 options:MTLResourceStorageModeShared];
	for (int i = 0; i < 3 * 32 * 4; i++)
		((float *)b.contents)[i] = i / 4 % 32 < n ? datum(i / 4 % 32, i % 4, i / 128, kind(i / 4 % 32)) : 0;
	return b;
}
static void corners(float out[3][4], const float w[3]) {
	for (int i = 0; i < 3; i++)
		out[i][0] = kCorner[i][0], out[i][1] = kCorner[i][1], out[i][2] = 0, out[i][3] = w[i];
}
static NSString *members(int n, Kind (^kind)(int)) {
	NSMutableString *s = [NSMutableString string];
	for (int k = 0; k < n; k++)
		[s appendFormat:@"%s v%d [[user(u%d)]] %s; ", kind(k).type, k, k, kind(k).how];
	return s;
}
static NSString *sets(int n, Kind (^kind)(int)) {
	static const char *const kSwizzle[] = { "", ".x", ".xy", ".xyz", "" };
	NSMutableString *s = [NSMutableString string];
	for (int k = 0; k < n; k++)
		[s appendFormat:@"o.v%d = %s(d[i * 32 + %d]%s); ", k, kind(k).type, k, kSwizzle[kind(k).count]];
	return s;
}

enum { kReordered = 1, kFromCommands = 2, kNumbered = 4 };   // (kNumbered: with the primitive's number)

static NSString *values(int n, BOOL mixed, int samples, int how) {
	Kind (^kind)(int) = ^(int k) { return kindOf(k, mixed); };
	const BOOL some = how & kReordered;   // the fragment function takes five of them, last to first
	int (^source)(int) = ^(int tile) { return some ? n - 1 - tile * (n / 5) : tile; };
	const int tiles = some ? 5 : n;
	NSMutableString *cases = [NSMutableString string], *taken = [NSMutableString string];
	for (int t = 0; t < tiles; t++) {
		const int k = source(t);
		[cases appendFormat:@"case %d: return %@; ", t, asFloat4(NAME(@"in.v%d", k), kind(k))];
		[taken appendFormat:@"%s v%d [[user(u%d)]] %s; ", kind(k).type, k, k, kind(k).how];
	}
	NSString *why = nil;
	id<MTLLibrary> l = library(NAME(@"%@struct Out { float4 p [[position]]; %@ }; struct In { %@ };\n"
	                                 "vertex Out vs(uint id [[vertex_id]], constant uint &k [[buffer(0)]], constant float4 *corner [[buffer(1)]], constant float4 *d [[buffer(2)]]) {\n"
	                                 "  const uint i = id %% 3; Out o; o.p = placed(k, i, corner); %@ return o; }\n"
	                                 "fragment float4 fs(In in [[stage_in]]%s, constant uint &k [[buffer(0)]]) { %s switch (k) { %@ } return 0; }\n",
	                                 kPlaced, members(n, kind), taken, sets(n, kind), how & kNumbered ? ", uint number [[primitive_id]]" : "",
	                                 how & kNumbered ? "if (number != k) return -2;" : "", cases), &why);
	id<MTLRenderPipelineState> p = l ? pipeline(l, nil, samples, how & kFromCommands, &why) : nil;
	if (!p)
		return why;
	float at[3][4];
	const float flatW[3] = { 1, 1, 1 }, *w = samples > 1 ? flatW : kW;
	corners(at, w);
	id<MTLBuffer> corner = [gDevice newBufferWithBytes:at length:sizeof at options:MTLResourceStorageModeShared], data = valueData(n, kind);
	id<MTLBuffer> which = [gDevice newBufferWithLength:256 * 32 options:MTLResourceStorageModeShared];
	for (int k = 0; k < 32; k++)
		*(uint32_t *)((uint8_t *)which.contents + 256 * k) = k;
	id<MTLIndirectCommandBuffer> icb = nil;
	if (how & kFromCommands) {
		MTLIndirectCommandBufferDescriptor *d = [MTLIndirectCommandBufferDescriptor new];
		d.commandTypes = MTLIndirectCommandTypeDraw;
		d.inheritBuffers = NO, d.inheritPipelineState = NO;
		d.maxVertexBufferBindCount = 3, d.maxFragmentBufferBindCount = 1;
		icb = [gDevice newIndirectCommandBufferWithDescriptor:d maxCommandCount:tiles options:MTLResourceStorageModeShared];
		if (!icb)
			return @"no indirect command buffer";
		for (int k = 0; k < tiles; k++) {
			id<MTLIndirectRenderCommand> c = [icb indirectRenderCommandAtIndex:k];
			[c setRenderPipelineState:p];
			[c setVertexBuffer:which offset:256 * k atIndex:0];
			[c setVertexBuffer:corner offset:0 atIndex:1];
			[c setVertexBuffer:data offset:0 atIndex:2];
			[c setFragmentBuffer:which offset:256 * k atIndex:0];
			[c drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3 instanceCount:1 baseInstance:0];
		}
	}
	float (*got)[4] = NULL;
	why = pass(W, H, samples, ^(id<MTLRenderCommandEncoder> e) {
		for (id<MTLBuffer> b in @[ corner, data, which ])
			[e useResource:b usage:MTLResourceUsageRead stages:MTLRenderStageVertex | MTLRenderStageFragment];
		if (icb) {
			[e executeCommandsInBuffer:icb withRange:NSMakeRange(0, tiles)];
			return;
		}
		[e setRenderPipelineState:p];
		[e setVertexBuffer:corner offset:0 atIndex:1];
		[e setVertexBuffer:data offset:0 atIndex:2];
		for (int k = 0; k < tiles; k++) {
			[e setVertexBuffer:which offset:256 * k atIndex:0];
			[e setFragmentBuffer:which offset:256 * k atIndex:0];
			[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:how & kNumbered ? 3 * (k + 1) : 3];   // (the last one shows)
		}
	}, &got);
	return why ?: compareTiles(got, tiles, kind, source, w, samples > 1);
}

// Points of 16 pixels with 31 values and their coordinate
static NSString *pointValues(void) {
	Kind (^kind)(int) = ^(int k) { return kAllFloat4; };
	NSMutableString *cases = [NSMutableString string];
	for (int k = 0; k < 31; k++)
		[cases appendFormat:@"case %d: return in.v%d; ", k, k];
	NSString *why = nil;
	id<MTLLibrary> l = library(NAME(@"struct Out { float4 p [[position]]; float size [[point_size]]; %@ }; struct In { %@ };\n"
	                                 "vertex Out vs(uint k [[vertex_id]], constant float4 *d [[buffer(2)]]) { const uint i = 0; Out o; const float2 at = float2(k %% 8, k / 8) * 32 + 16;\n"
	                                 "  o.p = float4(at.x / 128 - 1, 1 - at.y / 64, 0.5, 1); o.size = 16; %@ return o; }\n"
	                                 "fragment float4 fs(In in [[stage_in]], float2 at [[point_coord]], float4 p [[position]]) {\n"
	                                 "  const uint k = uint(p.y) / 32 * 8 + uint(p.x) / 32; if (int(p.y) & 1) return float4(at, 0, 1); switch (k) { %@ } return 0; }\n",
	                                 members(31, kind), members(31, kind), sets(31, kind), cases), &why);
	id<MTLRenderPipelineState> p = l ? pipeline(l, nil, 1, NO, &why) : nil;
	if (!p)
		return why;
	id<MTLBuffer> data = valueData(31, kind);
	float (*got)[4] = NULL;
	why = pass(W, H, 1, ^(id<MTLRenderCommandEncoder> e) {
		[e setRenderPipelineState:p];
		[e setVertexBuffer:data offset:0 atIndex:2];
		[e drawPrimitives:MTLPrimitiveTypePoint vertexStart:0 vertexCount:31];
	}, &got);
	int wrong = 0;
	NSString *first = nil;
	for (int i = 0; !why && i < W * H * 4; i++) {
		const int x = i / 4 % W, y = i / 4 / W, c = i % 4, k = y / 32 * 8 + x / 32, px = x % 32 - 8, py = y % 32 - 8;
		const BOOL in = k < 31 && px >= 0 && px < 16 && py >= 0 && py < 16;
		const double want = !in ? -1 : y & 1 ? (c == 0 ? (px + 0.5) / 16 : c == 1 ? (py + 0.5) / 16 : c == 3) : datum(k, c, 0, kAllFloat4);
		if (!(fabs(got[i / 4][c] - want) <= 1e-3) && !wrong++)
			first = NAME(@"point %d, pixel %d,%d, component %d: %g, not %g", k, px, py, c, got[i / 4][c], want);
	}
	return why ?: wrong ? NAME(@"%d wrong; %@", wrong, first) : nil;
}

// A grid of cells of 2 x 2 pixels, six vertices each with 32 values: linear ones in the pixel's place and the cell's number, over a target of size x
// size: the values of all its vertices are many times the attribute ring. Between: a draw with one value a vertex, the rings' use changing.
static NSString *manyVertices(int size, int instances, BOOL between) {
	NSMutableString *out = [NSMutableString string], *set = [NSMutableString string], *sum = [NSMutableString string];
	for (int k = 0; k < 32; k++) {
		if (k % 4 == 3) {
			[out appendFormat:@"uint v%d [[flat]]; ", k];
			[set appendFormat:@"o.v%d = cell * %du + %du; ", k, k + 1, k];
			[sum appendFormat:@"bad += in.v%d != cell * %du + %du; ", k, k + 1, k];
		} else {
			[out appendFormat:@"float4 v%d%s; ", k, k % 4 == 1 ? " [[center_no_perspective]]" : k % 4 == 2 ? " [[centroid_perspective]]" : ""];
			[set appendFormat:@"o.v%d = float4(at, at.x + at.y, 1) * %d; ", k, k + 1];
			[sum appendFormat:@"bad += any(abs(in.v%d - float4(p.xy, p.x + p.y, 1) * %d) > %d * 0.01); ", k, k + 1, k + 1];
		}
	}
	NSString *why = nil;
	id<MTLLibrary> l = library(NAME(@"struct Out { float4 p [[position]]; %@ };\n"
	                                 "vertex Out vs(uint i [[vertex_id]], uint n [[instance_id]], constant uint2 &g [[buffer(0)]]) {\n"   // g: cells a row, cells an instance
	                                 "  const uint cell = i / 6 + n * g.y, c = uint(0x312210) >> (4 * (i %% 6)) & 3; Out o;\n"
	                                 "  const float2 at = float2(cell %% g.x + (c & 1), cell / g.x + (c >> 1)) * 2;\n"
	                                 "  o.p = float4(at / float(g.x) - 1, 0.5, 1); o.p.y = -o.p.y; %@ return o; }\n"
	                                 "fragment float4 fs(Out in [[stage_in]], constant uint2 &g [[buffer(0)]]) {\n"
	                                 "  const float4 p = in.p; const uint cell = uint(p.y) / 2 * g.x + uint(p.x) / 2; int bad = 0; %@ return float4(bad, p.xy, 1); }\n"
	                                 "struct One { float4 p [[position]]; float4 v; };\n"
	                                 "vertex One vs1(uint i [[vertex_id]]) { return { float4(i & 1 ? 3 : -1, i & 2 ? 3 : -1, 0.5, 1), float4(100) }; }\n"
	                                 "fragment float4 fs1(One in [[stage_in]]) { return in.v; }\n", out, set, sum), &why);
	id<MTLRenderPipelineState> p = l ? pipeline(l, nil, 1, NO, &why) : nil;
	if (!p)
		return why;
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [l newFunctionWithName:@"vs1"], d.fragmentFunction = [l newFunctionWithName:@"fs1"];
	d.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA32Float;
	id<MTLRenderPipelineState> single = [gDevice newRenderPipelineStateWithDescriptor:d error:nil];
	const uint32_t row = size / 2, cells = row * row / instances;
	const struct { uint32_t row, cells; } grid = { row, cells };
	float (*got)[4] = NULL;
	why = pass(size, size, 1, ^(id<MTLRenderCommandEncoder> e) {
		[e setVertexBytes:&grid length:8 atIndex:0];
		[e setFragmentBytes:&grid length:8 atIndex:0];
		for (int again = 0; again < (between ? 4 : 1); again++) {
			if (between) {
				[e setRenderPipelineState:single];
				[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
			}
			[e setRenderPipelineState:p];
			[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:6 * cells instanceCount:instances];
		}
	}, &got);
	int wrong = 0;
	NSString *first = nil;
	for (int i = 0; !why && i < size * size; i++) {
		const float *g = got[i];
		if ((g[0] != 0 || g[1] != i % size + 0.5f || g[2] != i / size + 0.5f || g[3] != 1) && !wrong++)
			first = NAME(@"pixel %d,%d: %g values wrong, at %g,%g", i % size, i / size, g[0], g[1], g[2]);
	}
	return why ?: wrong ? NAME(@"%d pixels wrong; %@", wrong, first) : nil;
}

// Control points' attributes 16 and 30, a triangle patch in the first tile cut in 16
static NSString *controlPoints(void) {
	NSString *why = nil;
	id<MTLLibrary> l = library(@"struct Point { float4 at [[attribute(16)]]; float4 v [[attribute(30)]]; }; struct Out { float4 p [[position]]; float4 v [[center_no_perspective]]; };\n"
	                            "struct In { patch_control_point<Point> c; };\n"
	                            "[[patch(triangle, 3)]] vertex Out vs(In in [[stage_in]], float3 u [[position_in_patch]]) {\n"
	                            "  const float2 at = in.c[0].at.xy * u.x + in.c[1].at.xy * u.y + in.c[2].at.xy * u.z;\n"
	                            "  return { float4(at.x / 128 - 1, 1 - at.y / 64, 0.5, 1), in.c[0].v * u.x + in.c[1].v * u.y + in.c[2].v * u.z }; }\n"
	                            "fragment float4 fs(Out in [[stage_in]]) { return in.v; }\n", &why);
	if (!l)
		return why;
	MTLVertexDescriptor *vd = [MTLVertexDescriptor vertexDescriptor];
	vd.attributes[16].format = vd.attributes[30].format = MTLVertexFormatFloat4;
	vd.attributes[16].bufferIndex = vd.attributes[30].bufferIndex = 30;
	vd.attributes[30].offset = 16;
	vd.layouts[30].stride = 32;
	vd.layouts[30].stepFunction = MTLVertexStepFunctionPerPatchControlPoint;
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [l newFunctionWithName:@"vs"], d.fragmentFunction = [l newFunctionWithName:@"fs"];
	d.vertexDescriptor = vd;
	d.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA32Float;
	d.maxTessellationFactor = 16;
	NSError *error = nil;
	id<MTLRenderPipelineState> p = [gDevice newRenderPipelineStateWithDescriptor:d error:&error];
	if (!p)
		return NAME(@"no pipeline: %@", error.localizedDescription);
	struct { float at[3][2][4]; } points = {};
	for (int i = 0; i < 3; i++)
		for (int c = 0; c < 4; c++)
			points.at[i][0][c] = c < 2 ? kCorner[i][c] : 0, points.at[i][1][c] = datum(0, c, i, kAllFloat4);
	const __fp16 factors[4] = { 4, 4, 4, 4 };
	id<MTLBuffer> f = [gDevice newBufferWithBytes:factors length:sizeof factors options:MTLResourceStorageModeShared];
	float (*got)[4] = NULL;
	const float w[3] = { 1, 1, 1 };
	why = pass(W, H, 1, ^(id<MTLRenderCommandEncoder> e) {
		[e setRenderPipelineState:p];
		[e setVertexBytes:&points length:sizeof points atIndex:30];
		[e setTessellationFactorBuffer:f offset:0 instanceStride:0];
		[e drawPatches:3 patchStart:0 patchCount:1 patchIndexBuffer:nil patchIndexBufferOffset:0 instanceCount:1 baseInstance:0];
	}, &got);
	return why ?: compareTiles(got, 1, ^(int k) { return kAllFloat4; }, ^(int t) { return t; }, w, NO);
}

// ---- kernels' textures

enum { kSide = 4 };
static float texel(int t, int p, int c) { return (float)(mix(t * 64 + p * 4 + c, 5) % 4096) / 8; }   // of texture t's pixel p
static id<MTLTexture> filled(int t) {
	MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA32Float width:kSide height:kSide mipmapped:NO];
	d.storageMode = t % 3 ? MTLStorageModeShared : MTLStorageModeManaged;
	d.usage = MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite;
	id<MTLTexture> made = [gDevice newTextureWithDescriptor:d];
	float px[kSide * kSide][4];
	for (int i = 0; i < kSide * kSide * 4; i++)
		px[i / 4][i % 4] = texel(t, i / 4, i % 4);
	[made replaceRegion:MTLRegionMake2D(0, 0, kSide, kSide) mipmapLevel:0 withBytes:px bytesPerRow:16 * kSide];
	return made;
}
static id<MTLComputePipelineState> kernel(NSString *source, NSString *name, BOOL commands, NSString **why) {
	id<MTLLibrary> l = library(source, why);
	if (!l)
		return nil;
	MTLComputePipelineDescriptor *d = [MTLComputePipelineDescriptor new];
	d.computeFunction = [l newFunctionWithName:name];
	d.supportIndirectCommandBuffers = commands;
	NSError *error = nil;
	id<MTLComputePipelineState> p = [gDevice newComputePipelineStateWithDescriptor:d options:0 reflection:nil error:&error];
	if (!p)
		*why = NAME(@"no pipeline: %@", error.localizedDescription);
	return p;
}
// out[t][pixel] against the CPU's; want: which texture's texels, -1 zeros
static NSString *compareTexels(const float *out, int n, int (^want)(int)) {
	int wrong = 0;
	NSString *first = nil;
	for (int i = 0; i < n * kSide * kSide * 4; i++) {
		const int t = i / (kSide * kSide * 4), p = i / 4 % (kSide * kSide), c = i % 4;
		const float w = want(t) < 0 ? 0 : texel(want(t), p, c);
		if (out[i] != w && !wrong++)
			first = NAME(@"texture %d, pixel %d,%d, component %d: %g, not %g", t, p % kSide, p / kSide, c, out[i], w);
	}
	return wrong ? NAME(@"%d wrong; %@", wrong, first) : nil;
}
static NSString *reader(int n, BOOL sampled) {   // each of n textures its own argument
	NSMutableString *args = [NSMutableString string], *body = [NSMutableString string];
	for (int t = 0; t < n; t++) {
		[args appendFormat:@"texture2d<float> t%d [[texture(%d)]], ", t, t];
		[body appendFormat:sampled ? @"out[%d * 16 + p] = t%d.sample(s, (float2(at) + 0.5) / 4);\n" : @"out[%d * 16 + p] = t%d.read(at);\n", t, t];
	}
	return NAME(@"kernel void reads(%@ sampler s [[sampler(15)]], device float4 *out [[buffer(3)]], uint2 at [[thread_position_in_grid]]) { const uint p = at.y * 4 + at.x;\n%@ }\n", args, body);
}
static id<MTLSamplerState> nearest(void) {
	MTLSamplerDescriptor *d = [MTLSamplerDescriptor new];
	return [gDevice newSamplerStateWithDescriptor:d];
}
static NSArray<id<MTLTexture>> *textures(int n) {
	NSMutableArray *a = [NSMutableArray array];
	for (int t = 0; t < n; t++)
		[a addObject:filled(t)];
	return a;
}
static const MTLSize kThreads = { kSide, kSide, 1 };
static id<MTLBuffer> results(int n) {
	id<MTLBuffer> b = [gDevice newBufferWithLength:n * kSide * kSide * 16 options:MTLResourceStorageModeShared];
	memset(b.contents, 0xff, b.length);
	return b;
}

enum { kByRange = 1, kSampled = 2, kUnbound = 4, kIndirect = 8 };   // kUnbound: every fifth texture left out, read as zeros

static NSString *reads(int n, int how) {
	NSString *why = nil;
	id<MTLComputePipelineState> p = kernel(reader(n, how & kSampled), @"reads", how & kIndirect, &why);
	if (!p)
		return why;
	NSArray<id<MTLTexture>> *t = textures(n);
	id<MTLBuffer> out = results(n);
	id<MTLIndirectCommandBuffer> icb = nil;
	if (how & kIndirect) {
		MTLIndirectCommandBufferDescriptor *d = [MTLIndirectCommandBufferDescriptor new];
		d.commandTypes = MTLIndirectCommandTypeConcurrentDispatchThreads;
		d.inheritBuffers = NO, d.inheritPipelineState = NO;
		d.maxKernelBufferBindCount = 4;
		icb = [gDevice newIndirectCommandBufferWithDescriptor:d maxCommandCount:1 options:MTLResourceStorageModeShared];
		if (!icb)
			return @"no indirect command buffer";
		id<MTLIndirectComputeCommand> c = [icb indirectComputeCommandAtIndex:0];
		[c setComputePipelineState:p];
		[c setKernelBuffer:out offset:0 atIndex:3];
		[c concurrentDispatchThreads:kThreads threadsPerThreadgroup:kThreads];
	}
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	if (how & kByRange) {
		id<MTLTexture> __unsafe_unretained all[128];
		for (int i = 0; i < n; i++)
			all[i] = t[i];
		[e setTextures:all withRange:NSMakeRange(0, n)];
	} else {
		for (int i = 0; i < n; i++)
			if (!((how & kUnbound) && i % 5 == 1))
				[e setTexture:t[i] atIndex:i];
	}
	[e setSamplerState:nearest() atIndex:15];
	if (icb) {
		[e useResource:out usage:MTLResourceUsageWrite];
		[e executeCommandsInBuffer:icb withRange:NSMakeRange(0, 1)];
	} else {
		[e setComputePipelineState:p];
		[e setBuffer:out offset:0 atIndex:3];
		[e dispatchThreads:kThreads threadsPerThreadgroup:kThreads];
	}
	[e endEncoding];
	why = finish(cb);
	return why ?: compareTexels(out.contents, n, ^(int i) { return (how & kUnbound) && i % 5 == 1 ? -1 : i; });
}

// Each of `n` textures from `from` on written by an argument of its own, or by an array of them
static NSString *writes(int from, int n, BOOL array) {
	NSMutableString *args = [NSMutableString string], *body = [NSMutableString string];
	for (int t = 0; !array && t < n; t++) {
		[args appendFormat:@"texture2d<float, access::write> t%d [[texture(%d)]], ", t, from + t];
		[body appendFormat:@"t%d.write(in[%d * 16 + p], at);\n", t, t];
	}
	if (array) {
		[args appendFormat:@"array<texture2d<float, access::write>, %d> t [[texture(%d)]], ", n, from];
		[body appendFormat:@"for (uint i = 0; i < %d; i++) t[i].write(in[i * 16 + p], at);\n", n];
	}
	NSString *why = nil;
	id<MTLComputePipelineState> p = kernel(NAME(@"kernel void writes(%@ device const float4 *in [[buffer(0)]], uint2 at [[thread_position_in_grid]]) { const uint p = at.y * 4 + at.x;\n%@ }\n", args, body), @"writes", NO, &why);
	if (!p)
		return why;
	id<MTLBuffer> in = results(n), out = results(n);
	for (int i = 0; i < n * kSide * kSide * 4; i++)
		((float *)in.contents)[i] = texel(500 + i / 64, i / 4 % 16, i % 4);
	NSArray<id<MTLTexture>> *t = textures(n);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	[e setComputePipelineState:p];
	[e setBuffer:in offset:0 atIndex:0];
	for (int i = 0; i < n; i++)
		[e setTexture:t[i] atIndex:from + i];
	[e dispatchThreads:kThreads threadsPerThreadgroup:kThreads];
	[e endEncoding];
	id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
	for (int i = 0; i < n; i++)
		[b copyFromTexture:t[i] sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(kSide, kSide, 1)
		             toBuffer:out destinationOffset:i * kSide * kSide * 16 destinationBytesPerRow:16 * kSide destinationBytesPerImage:16 * kSide * kSide];
	[b endEncoding];
	why = finish(cb);
	return why ?: compareTexels(out.contents, n, ^(int i) { return 500 + i; });
}

// An array of n textures at `from`, each thread another one of them; `also`: a texture of its own at 0 too
static NSString *arrays(int from, int n, BOOL also) {
	NSString *why = nil;
	id<MTLComputePipelineState> p = kernel(NAME(@"kernel void picks(array<texture2d<float>, %d> t [[texture(%d)]], %s device float4 *out [[buffer(0)]], uint i [[thread_position_in_grid]]) {\n"
	                                             "  const uint k = i * 7 %% %d, p = i / %d; out[k * 16 + p] = t[k].read(uint2(p %% 4, p / 4)); %s }\n",
	                                             n, from, also ? "texture2d<float> first [[texture(0)]]," : "", n, n,
	                                             also ? "if (k == 2) out[k * 16 + p] = first.read(uint2(p % 4, p / 4));" : ""), @"picks", NO, &why);
	if (!p)
		return why;
	NSArray<id<MTLTexture>> *t = textures(n + 1);
	id<MTLBuffer> out = results(n);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	[e setComputePipelineState:p];
	[e setBuffer:out offset:0 atIndex:0];
	for (int i = 0; i < n; i++)
		[e setTexture:t[i] atIndex:from + i];
	if (also)
		[e setTexture:t[n] atIndex:0];
	[e dispatchThreads:MTLSizeMake(n * 16, 1, 1) threadsPerThreadgroup:MTLSizeMake(64, 1, 1)];
	[e endEncoding];
	why = finish(cb);
	return why ?: compareTexels(out.contents, n, ^(int i) { return also && i == 2 ? n : i; });
}

// Kernels with 40, 1 and 40 textures in one encoder, one changed between, threadgroup memory beside them: each dispatch sees its own
static NSString *inTurn(void) {
	NSString *why = nil;
	id<MTLComputePipelineState> many = kernel(reader(40, NO), @"reads", NO, &why);
	id<MTLComputePipelineState> one = many ? kernel(@"kernel void reads(texture2d<float> t [[texture(4)]], threadgroup float4 *g [[threadgroup(1)]], device float4 *out [[buffer(3)]],\n"
	                                                 "  uint2 at [[thread_position_in_grid]]) { const uint p = at.y * 4 + at.x; g[p] = t.read(at); threadgroup_barrier(mem_flags::mem_threadgroup); out[p] = g[p]; }\n",
	                                                @"reads", NO, &why) : nil;
	if (!one)
		return why;
	NSArray<id<MTLTexture>> *t = textures(41);
	NSArray<id<MTLBuffer>> *out = @[ results(40), results(1), results(40) ];
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	for (int i = 0; i < 40; i++)
		[e setTexture:t[i] atIndex:i];
	[e setSamplerState:nearest() atIndex:15];
	[e setThreadgroupMemoryLength:256 atIndex:1];
	for (int d = 0; d < 3; d++) {
		[e setComputePipelineState:d == 1 ? one : many];
		[e setBuffer:out[d] offset:0 atIndex:3];
		[e dispatchThreads:kThreads threadsPerThreadgroup:kThreads];
		if (d == 1)
			[e setTexture:t[40] atIndex:33];
	}
	[e endEncoding];
	why = finish(cb);
	why = why ?: compareTexels(out[0].contents, 40, ^(int i) { return i; });
	why = why ?: compareTexels(out[1].contents, 1, ^(int i) { return 4; });
	return why ?: compareTexels(out[2].contents, 40, ^(int i) { return i == 33 ? 40 : i; });
}

// Other types past index 15: an array's layer, a volume's slice
static NSString *otherTypes(void) {
	NSString *why = nil;
	id<MTLComputePipelineState> p = kernel(@"kernel void types(texture2d_array<float> a [[texture(16)]], texture3d<float> v [[texture(77)]], texture2d<uint> u [[texture(127)]],\n"
	                                        "  device float4 *out [[buffer(0)]], uint2 at [[thread_position_in_grid]]) { const uint p = at.y * 4 + at.x;\n"
	                                        "  out[p] = a.read(at, 2); out[16 + p] = v.read(uint3(at, 1)); out[32 + p] = float4(u.read(at)); }\n", @"types", NO, &why);
	if (!p)
		return why;
	id<MTLTexture> made[3];
	for (int k = 0; k < 3; k++) {
		MTLTextureDescriptor *d = [MTLTextureDescriptor new];
		d.textureType = k == 0 ? MTLTextureType2DArray : k == 1 ? MTLTextureType3D : MTLTextureType2D;
		d.pixelFormat = k == 2 ? MTLPixelFormatRGBA32Uint : MTLPixelFormatRGBA32Float;
		d.width = d.height = kSide;
		if (k == 0)
			d.arrayLength = 3;
		if (k == 1)
			d.depth = 3;
		d.storageMode = MTLStorageModeShared;
		d.usage = MTLTextureUsageShaderRead;
		made[k] = [gDevice newTextureWithDescriptor:d];
		for (int s = 0; s < (k < 2 ? 3 : 1); s++) {
			float px[64];
			uint32_t whole[64];
			for (int i = 0; i < 64; i++)
				px[i] = texel(k * 3 + s, i / 4, i % 4), whole[i] = (uint32_t)px[i];
			[made[k] replaceRegion:k == 1 ? MTLRegionMake3D(0, 0, s, kSide, kSide, 1) : MTLRegionMake2D(0, 0, kSide, kSide) mipmapLevel:0 slice:k == 0 ? s : 0
			             withBytes:k == 2 ? (const void *)whole : px bytesPerRow:16 * kSide bytesPerImage:16 * kSide * kSide];
		}
	}
	id<MTLBuffer> out = results(3);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	[e setComputePipelineState:p];
	[e setBuffer:out offset:0 atIndex:0];
	[e setTexture:made[0] atIndex:16];
	[e setTexture:made[1] atIndex:77];
	[e setTexture:made[2] atIndex:127];
	[e dispatchThreads:kThreads threadsPerThreadgroup:kThreads];
	[e endEncoding];
	why = finish(cb);
	const float *got = out.contents;
	why = why ?: compareTexels(got, 2, ^(int i) { return i ? 4 : 2; });
	for (int i = 0; !why && i < 64; i++)
		if (got[128 + i] != (float)(uint32_t)texel(6, i / 4, i % 4))
			why = NAME(@"texture 127, element %d: %g, not %g", i, got[128 + i], (float)(uint32_t)texel(6, i / 4, i % 4));
	return why;
}

// A mesh function that takes a texture at 20 and hands on 24 values: the first tile's triangle for each value
static NSString *meshes(void) {
	Kind (^kind)(int) = ^(int k) { return kindOf(k, YES); };
	enum { kValues = 24 };
	NSMutableString *cases = [NSMutableString string];
	for (int k = 0; k < kValues; k++)
		[cases appendFormat:@"case %d: return %@; ", k, asFloat4(NAME(@"in.v%d", k), kind(k))];
	NSString *why = nil;
	id<MTLLibrary> l = library(NAME(@"%@struct Out { float4 p [[position]]; %@ }; struct In { %@ };\n"
	                                 "[[mesh]] void ms(mesh<Out, void, 3, 1, topology::triangle> m, uint k [[threadgroup_position_in_grid]], uint i [[thread_index_in_threadgroup]],\n"
	                                 "  constant float4 *corner [[buffer(1)]], texture2d<float> t [[texture(20)]]) {\n"
	                                 "  float4 d[32]; for (uint n = 0; n < 32; n++) d[n] = t.read(uint2(n, i));\n"
	                                 "  if (i == 0) m.set_primitive_count(1); Out o; o.p = placed(k, i, corner); %@ m.set_vertex(i, o); m.set_index(i, i); }\n"
	                                 "fragment float4 fs(In in [[stage_in]], float4 p [[position]]) { switch (uint(p.y) / 32 * 8 + uint(p.x) / 32) { %@ } return 0; }\n",
	                                 kPlaced, members(kValues, kind), members(kValues, kind),
	                                 [sets(kValues, kind) stringByReplacingOccurrencesOfString:@"i * 32 + " withString:@""], cases), &why);
	if (!l)
		return why;
	MTLMeshRenderPipelineDescriptor *d = [MTLMeshRenderPipelineDescriptor new];
	d.meshFunction = [l newFunctionWithName:@"ms"], d.fragmentFunction = [l newFunctionWithName:@"fs"];
	d.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA32Float;
	NSError *error = nil;
	id<MTLRenderPipelineState> p = [gDevice newRenderPipelineStateWithMeshDescriptor:d options:0 reflection:nil error:&error];
	if (!p)
		return NAME(@"no pipeline: %@", error.localizedDescription);
	MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA32Float width:32 height:3 mipmapped:NO];
	td.storageMode = MTLStorageModeShared, td.usage = MTLTextureUsageShaderRead;
	id<MTLTexture> t = [gDevice newTextureWithDescriptor:td];
	[t replaceRegion:MTLRegionMake2D(0, 0, 32, 3) mipmapLevel:0 withBytes:valueData(kValues, kind).contents bytesPerRow:32 * 16];
	float at[3][4];
	corners(at, kW);
	float (*got)[4] = NULL;
	NSData *cornerBytes = [NSData dataWithBytes:at length:sizeof at];
	why = pass(W, H, 1, ^(id<MTLRenderCommandEncoder> e) {
		[e setRenderPipelineState:p];
		[e setMeshBytes:cornerBytes.bytes length:cornerBytes.length atIndex:1];
		[e setMeshTexture:t atIndex:20];
		[e drawMeshThreadgroups:MTLSizeMake(kValues, 1, 1) threadsPerObjectThreadgroup:MTLSizeMake(1, 1, 1) threadsPerMeshThreadgroup:MTLSizeMake(3, 1, 1)];
	}, &got);
	return why ?: compareTiles(got, kValues, kind, ^(int k) { return k; }, kW, NO);
}

int main(int argc, char **argv) {
	alarm(60);
	@autoreleasepool {
		if (argc > 1)
			gFrom = atoi(argv[1]), gTo = argc > 2 ? atoi(argv[2]) : gFrom;
		gDevice = MTLCreateSystemDefaultDevice();
		gQueue = [gDevice newCommandQueue];
		printf("%s\n", gDevice.name.UTF8String);

		const uint32_t gaps = 1u | 1u << 5 | 1u << 15 | 1u << 16 | 1u << 22 | 1u << 30, every = 0x7fffffffu;
		run(@"16 attributes", ^{ return attributes(0xffff, kPlain); });
		run(@"17 attributes", ^{ return attributes(0x1ffff, kPlain); });
		run(@"20 attributes", ^{ return attributes(0xfffff, kPlain); });
		run(@"31 attributes", ^{ return attributes(every, kPlain); });
		run(@"attribute 16 alone", ^{ return attributes(1u << 16, kPlain); });
		run(@"attribute 30 alone", ^{ return attributes(1u << 30, kPlain); });
		run(@"attributes 0, 5, 15, 16, 22 and 30", ^{ return attributes(gaps, kPlain); });
		run(@"attributes 16 to 30", ^{ return attributes(every & ~0xffffu, kPlain); });
		run(@"31 attributes, strides of the encoder", ^{ return attributes(every, kDynamicStride); });
		run(@"attributes 0, 5, 15, 16, 22 and 30, strides of the encoder", ^{ return attributes(gaps, kDynamicStride); });
		run(@"16 attributes, strides of the encoder", ^{ return attributes(0xffff, kDynamicStride); });
		run(@"31 attributes, indexed", ^{ return attributes(every, kIndexed); });
		run(@"31 attributes, an indirect command buffer", ^{ return attributes(every, kCommands); });
		run(@"control points' attributes 16 and 30", ^{ return controlPoints(); });

		for (int n = 16; n <= 31; n += 5)   // 16, 21, 26, 31: 124 components
			run(NAME(@"%d values of float4", n), ^{ return values(n, NO, 1, 0); });
		for (int n = 16; n <= 32; n += n == 16 ? 1 : 5)   // 16, 17, 22, 27, 32
			run(NAME(@"%d values of every kind", n), ^{ return values(n, YES, 1, 0); });
		run(@"32 values, five read, last to first", ^{ return values(32, YES, 1, kReordered); });
		run(@"32 values, an indirect command buffer", ^{ return values(32, YES, 1, kFromCommands); });
		for (int s = 2; s <= 8; s *= 2)
			run(NAME(@"32 values, %dx multisampled", s), ^{ return values(32, YES, s, 0); });
		run(@"31 values and the primitive's number", ^{ return values(31, YES, 1, kNumbered); });
		run(@"points: 31 values and their coordinate", ^{ return pointValues(); });
		run(@"a mesh function: 24 values, a texture at 20", ^{ return meshes(); });

		run(@"a kernel's 16 textures", ^{ return reads(16, 0); });
		run(@"a kernel's 17 textures", ^{ return reads(17, 0); });
		run(@"a kernel's 31 textures, set by range", ^{ return reads(31, kByRange); });
		run(@"a kernel's 31 textures, sampled", ^{ return reads(31, kSampled); });
		run(@"a kernel's 40 textures, an indirect command buffer", ^{ return reads(40, kIndirect); });
		run(@"a kernel's 40 textures, every fifth not bound", ^{ return reads(40, kUnbound); });
		run(@"a kernel's 128 textures", ^{ return reads(128, 0); });
		run(@"a kernel writes textures 12 to 23", ^{ return writes(12, 12, NO); });
		run(@"a kernel writes textures 120 to 127", ^{ return writes(120, 8, NO); });
		run(@"a kernel writes an array of 20 at 10", ^{ return writes(10, 20, YES); });
		run(@"a kernel's array of 8 at 2", ^{ return arrays(2, 8, YES); });
		run(@"a kernel's array of 24 at 8", ^{ return arrays(8, 24, YES); });
		run(@"a kernel's array of 8 at 120", ^{ return arrays(120, 8, YES); });
		run(@"a kernel's array of 128", ^{ return arrays(0, 128, NO); });
		run(@"40, 1 and 40 textures in one encoder", ^{ return inTurn(); });
		run(@"an array, a volume and integers at 16, 77 and 127", ^{ return otherTypes(); });

		run(@"32 values, 24576 vertices", ^{ return manyVertices(128, 1, NO); });
		run(@"32 values, 1.5 million vertices: 805 MB through the attribute ring", ^{ return manyVertices(1024, 1, NO); });
		run(@"32 values, 1.5 million vertices in 16 instances", ^{ return manyVertices(1024, 16, NO); });
		run(@"the same four times, draws of one value between", ^{ return manyVertices(1024, 4, YES); });
		printf("%d of %d cases wrong\n", gWrong, gRun);
	}
	return gWrong != 0;
}
