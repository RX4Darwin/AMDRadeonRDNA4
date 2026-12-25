// depth-copy-probe: the texels of depth and stencil textures, each checked against values computed here: blits from and to buffers (whole
// images, a rectangle, every level and slice, shared and private buffers, the stencil of a depth-stencil texture), blits from texture to
// texture, what a render pass writes and tests in a level and slice, stencil views, and shaders that sample arrays, cubes and cube arrays.
// Prints one line a case; exit 1 when one is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/depth-copy-probe.m -o depth-copy-probe
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"struct V { float4 position [[position]]; };\n"
"vertex V vtx(uint i [[vertex_id]], constant float &z [[buffer(0)]]) { return { float4(i == 1 ? 3 : -1, i == 2 ? 3 : -1, z, 1) }; }\n"
"struct L { float4 position [[position]]; uint layer [[render_target_array_index]]; };\n"
"vertex L layered(uint i [[vertex_id]], uint n [[instance_id]], constant float &z [[buffer(0)]]) { return { float4(i == 1 ? 3 : -1, i == 2 ? 3 : -1, z + n * 0.125f, 1), n }; }\n"
"fragment float4 white() { return 1; }\n"
"constexpr sampler nearest(coord::normalized, filter::nearest, mip_filter::nearest);\n"
"constexpr sampler shadow(coord::normalized, filter::nearest, mip_filter::nearest, compare_func::less_equal);\n"
"struct Q { uint width, height, level, slice; float ref; };\n"
// per texel: read, sample, sample_compare below and above the texel
"kernel void read2d(depth2d<float> t [[texture(0)]], device float4 *out [[buffer(0)]], constant Q &q [[buffer(1)]], uint2 at [[thread_position_in_grid]])\n"
"{ const float2 c = (float2(at) + 0.5f) / float2(q.width, q.height); const float v = t.read(at, q.level); out[at.y * q.width + at.x] = float4(v,\n"
"  t.sample(nearest, c, level(q.level)), t.sample_compare(shadow, c, v - q.ref, level(q.level)), t.sample_compare(shadow, c, v + q.ref, level(q.level))); }\n"
"kernel void readArray(depth2d_array<float> t [[texture(0)]], device float4 *out [[buffer(0)]], constant Q &q [[buffer(1)]], uint2 at [[thread_position_in_grid]])\n"
"{ const float2 c = (float2(at) + 0.5f) / float2(q.width, q.height); const float v = t.read(at, q.slice, q.level); out[at.y * q.width + at.x] = float4(v,\n"
"  t.sample(nearest, c, q.slice, level(q.level)), t.sample_compare(shadow, c, q.slice, v - q.ref, level(q.level)),\n"
"  t.sample_compare(shadow, c, q.slice, v + q.ref, level(q.level))); }\n"
"kernel void readStencil(texture2d<uint> t [[texture(0)]], device float4 *out [[buffer(0)]], constant Q &q [[buffer(1)]], uint2 at [[thread_position_in_grid]])\n"
"{ out[at.y * q.width + at.x] = float4(t.read(at, q.level)); }\n"
"constant float3 kFaces[6] = { float3(1, 0, 0), float3(-1, 0, 0), float3(0, 1, 0), float3(0, -1, 0), float3(0, 0, 1), float3(0, 0, -1) };\n"
"kernel void readCube(depthcube<float> t [[texture(0)]], device float4 *out [[buffer(0)]], constant Q &q [[buffer(1)]], uint2 at [[thread_position_in_grid]])\n"
"{ const float3 d = kFaces[at.x % 6]; const float v = t.sample(nearest, d, level(q.level)); out[at.x] = float4(v, t.sample_compare(shadow, d, v - q.ref, level(q.level)),\n"
"  t.sample_compare(shadow, d, v + q.ref, level(q.level)), t.get_num_mip_levels()); }\n"
"kernel void readCubes(depthcube_array<float> t [[texture(0)]], device float4 *out [[buffer(0)]], constant Q &q [[buffer(1)]], uint2 at [[thread_position_in_grid]])\n"
"{ const float3 d = kFaces[at.x % 6]; const float v = t.sample(nearest, d, at.x / 6, level(q.level)); out[at.x] = float4(v,\n"
"  t.sample_compare(shadow, d, at.x / 6, v - q.ref, level(q.level)), t.sample_compare(shadow, d, at.x / 6, v + q.ref, level(q.level)), t.get_array_size()); }\n"
"kernel void sizes(depth2d_array<float> t [[texture(0)]], device float4 *out [[buffer(0)]], constant Q &q [[buffer(1)]], uint2 at [[thread_position_in_grid]])\n"
"{ if (!at.x) out[0] = float4(t.get_width(q.level), t.get_height(q.level), t.get_array_size(), t.get_num_mip_levels()); }\n";

typedef struct { uint32_t width, height, level, slice; float ref; } Query;
typedef struct { NSUInteger x, y, w, h; } Area;
typedef enum { D32, D16, D24, S8 } Kind;   // a texel in a buffer

static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLLibrary> gLibrary;
static int gCases, gWrong;

static void result(NSString *name, BOOL ok, NSString *what) {
	gCases++, gWrong += !ok;
	printf("%-58s %s%s%s\n", name.UTF8String, ok ? "ok" : "FAIL", what.length ? "  " : "", what ? what.UTF8String : "");
	fflush(stdout);
}

static NSError *finish(id<MTLCommandBuffer> cb) {   // nil: completed
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[cb addCompletedHandler:^(id<MTLCommandBuffer> b) { (void)b; dispatch_semaphore_signal(done); }];
	[cb commit];
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC))) {
		printf("a command buffer did not finish within 10 s: stopped\n");
		exit(1);
	}
	return cb.status == MTLCommandBufferStatusCompleted ? nil : cb.error ?: [NSError errorWithDomain:@"depth-copy-probe" code:1 userInfo:nil];
}

static NSUInteger bytesOf(Kind k) { return k == S8 ? 1 : k == D16 ? 2 : 4; }

// Texel (x, y) of an image, `seed` telling the images apart: its depth, and what a buffer holds
static uint32_t mix(NSUInteger x, NSUInteger y, NSUInteger seed) { return (uint32_t)(x * 7919 + y * 104729 + seed * 15485863 + 77) * 2654435761u; }
static float depthAt(NSUInteger x, NSUInteger y, NSUInteger seed) { return (float)(mix(x, y, seed) >> 16) / 65535.0f; }
static uint32_t texelAt(Kind k, NSUInteger x, NSUInteger y, NSUInteger seed) {
	const float d = depthAt(x, y, seed);
	uint32_t bits;
	memcpy(&bits, &d, 4);
	return k == D32 ? bits : k == D16 ? mix(x, y, seed) >> 16 : k == D24 ? mix(x, y, seed) >> 8 : mix(x, y, seed) >> 24;
}
static uint32_t load(const uint8_t *p, Kind k) {
	uint32_t v = 0;
	memcpy(&v, p, bytesOf(k));
	return k == D24 ? v & 0xffffff : v;
}

static id<MTLTexture> texture(MTLPixelFormat format, MTLTextureType type, NSUInteger w, NSUInteger h, NSUInteger levels, NSUInteger length) {
	MTLTextureDescriptor *d = [MTLTextureDescriptor new];
	d.pixelFormat = format, d.textureType = type;
	d.width = w, d.height = h, d.mipmapLevelCount = levels, d.arrayLength = length;
	d.storageMode = MTLStorageModePrivate;
	d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead | MTLTextureUsagePixelFormatView;
	return [gDevice newTextureWithDescriptor:d];
}

static MTLBlitOption optionOf(id<MTLTexture> t, Kind k) {
	const MTLPixelFormat f = t.pixelFormat;
	if (f != MTLPixelFormatDepth32Float_Stencil8 && f != MTLPixelFormatDepth24Unorm_Stencil8)
		return MTLBlitOptionNone;
	return k == S8 ? MTLBlitOptionStencilFromDepthStencil : MTLBlitOptionDepthFromDepthStencil;
}

// Rectangle r of an image from a buffer whose rows are not packed and do not start at 0; `priv`: through a private buffer
static NSError *upload(id<MTLTexture> t, Kind k, NSUInteger level, NSUInteger slice, Area r, NSUInteger seed, BOOL priv) {
	if (!t)
		return [NSError errorWithDomain:@"no texture" code:0 userInfo:nil];
	const NSUInteger at = 16, row = r.w * bytesOf(k) + 12, length = at + row * r.h;
	id<MTLBuffer> b = [gDevice newBufferWithLength:length options:MTLResourceStorageModeShared], from = b;
	for (NSUInteger y = 0; y < r.h; y++)
		for (NSUInteger x = 0; x < r.w; x++) {
			const uint32_t v = texelAt(k, r.x + x, r.y + y, seed);
			memcpy((uint8_t *)b.contents + at + y * row + x * bytesOf(k), &v, bytesOf(k));
		}
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
	if (priv) {
		from = [gDevice newBufferWithLength:length options:MTLResourceStorageModePrivate];
		[e copyFromBuffer:b sourceOffset:0 toBuffer:from destinationOffset:0 size:length / 4 * 4];
		if (length % 4)
			[e copyFromBuffer:b sourceOffset:length / 4 * 4 toBuffer:from destinationOffset:length / 4 * 4 size:length % 4];
	}
	const MTLSize size = MTLSizeMake(r.w, r.h, 1);
	const MTLOrigin o = MTLOriginMake(r.x, r.y, 0);
	if (optionOf(t, k))
		[e copyFromBuffer:from sourceOffset:at sourceBytesPerRow:row sourceBytesPerImage:row * r.h sourceSize:size toTexture:t destinationSlice:slice
		    destinationLevel:level destinationOrigin:o options:optionOf(t, k)];
	else
		[e copyFromBuffer:from sourceOffset:at sourceBytesPerRow:row sourceBytesPerImage:row * r.h sourceSize:size toTexture:t destinationSlice:slice
		    destinationLevel:level destinationOrigin:o];
	[e endEncoding];
	return finish(cb);
}

// Rectangle r of an image back in a buffer, packed; the bytes around it must stay as they were
static NSData *download(id<MTLTexture> t, Kind k, NSUInteger level, NSUInteger slice, Area r, BOOL priv, NSError **error) {
	if (!t) {
		*error = [NSError errorWithDomain:@"no texture" code:0 userInfo:nil];
		return nil;
	}
	const NSUInteger at = 16, row = r.w * bytesOf(k) + 12, length = (at + row * r.h + 3) / 4 * 4;
	id<MTLBuffer> b = [gDevice newBufferWithLength:length options:MTLResourceStorageModeShared], to = b;
	memset(b.contents, 0xa5, length);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
	if (priv) {
		to = [gDevice newBufferWithLength:length options:MTLResourceStorageModePrivate];
		[e fillBuffer:to range:NSMakeRange(0, length) value:0xa5];
	}
	const MTLSize size = MTLSizeMake(r.w, r.h, 1);
	const MTLOrigin o = MTLOriginMake(r.x, r.y, 0);
	if (optionOf(t, k))
		[e copyFromTexture:t sourceSlice:slice sourceLevel:level sourceOrigin:o sourceSize:size toBuffer:to destinationOffset:at destinationBytesPerRow:row
		    destinationBytesPerImage:row * r.h options:optionOf(t, k)];
	else
		[e copyFromTexture:t sourceSlice:slice sourceLevel:level sourceOrigin:o sourceSize:size toBuffer:to destinationOffset:at destinationBytesPerRow:row
		    destinationBytesPerImage:row * r.h];
	if (priv)
		[e copyFromBuffer:to sourceOffset:0 toBuffer:b destinationOffset:0 size:length];
	[e endEncoding];
	if ((*error = finish(cb)))
		return nil;
	const uint8_t *p = b.contents;
	NSMutableData *out = [NSMutableData data];
	for (NSUInteger i = 0; i < length; i++)
		if ((i < at || i >= at + row * r.h || (i - at) % row >= r.w * bytesOf(k)) && p[i] != 0xa5) {
			*error = [NSError errorWithDomain:@"bytes beside the rows written" code:(NSInteger)i userInfo:nil];
			return nil;
		}
	for (NSUInteger y = 0; y < r.h; y++)
		[out appendBytes:p + at + y * row length:r.w * bytesOf(k)];
	return out;
}

typedef uint32_t (^Want)(NSUInteger x, NSUInteger y);

// The image's texels of kind k are what `want` says; else a line about them
static NSString *check(id<MTLTexture> t, Kind k, NSUInteger level, NSUInteger slice, Area r, BOOL priv, Want want) {
	NSError *error = nil;
	NSData *d = download(t, k, level, slice, r, priv, &error);
	if (!d)
		return [NSString stringWithFormat:@"level %lu slice %lu: %@", (unsigned long)level, (unsigned long)slice, error.localizedDescription];
	NSUInteger bad = 0, bx = 0, by = 0;
	uint32_t got = 0;
	for (NSUInteger y = 0; y < r.h; y++)
		for (NSUInteger x = 0; x < r.w; x++) {
			const uint32_t v = load((const uint8_t *)d.bytes + (y * r.w + x) * bytesOf(k), k), w = want(r.x + x, r.y + y);
			const uint32_t off = v > w ? v - w : w - v;
			if (off > (k == D24) && !bad++)   // (24 bits kept as a float: to within 1)
				bx = r.x + x, by = r.y + y, got = v;
		}
	return bad ? [NSString stringWithFormat:@"level %lu slice %lu: %lu of %lu texels wrong, first (%lu, %lu): 0x%x, not 0x%x", (unsigned long)level, (unsigned long)slice,
	                                        (unsigned long)bad, (unsigned long)(r.w * r.h), (unsigned long)bx, (unsigned long)by, got, want(bx, by)] : nil;
}

static NSString *say(NSError *error) { return error ? error.localizedDescription ?: @"error" : nil; }

// A whole image, then a rectangle of other values in it; read back whole and as another rectangle
static void regionCase(NSString *name, MTLPixelFormat format, Kind k, BOOL priv) {
	enum { W = 150, H = 70 };
	id<MTLTexture> t = texture(format, MTLTextureType2D, W, H, 1, 1);
	const Area all = { 0, 0, W, H }, in = { 37, 11, 95, 40 }, out = { 20, 5, 51, 33 };
	Want want = ^uint32_t(NSUInteger x, NSUInteger y) {
		return texelAt(k, x, y, x >= in.x && x < in.x + in.w && y >= in.y && y < in.y + in.h ? 2 : 1);
	};
	NSString *why = say(upload(t, k, 0, 0, all, 1, priv)) ?: say(upload(t, k, 0, 0, in, 2, priv)) ?: check(t, k, 0, 0, all, priv, want) ?: check(t, k, 0, 0, out, priv, want);
	result([NSString stringWithFormat:@"%@, whole and a rectangle%s", name, priv ? ", private buffers" : ""], !why, why);
}

// Depth and stencil of one texture do not disturb each other
static void bothCase(NSString *name, MTLPixelFormat format, Kind depth) {
	id<MTLTexture> t = texture(format, MTLTextureType2D, 90, 60, 1, 1);
	const Area all = { 0, 0, 90, 60 };
	NSString *why = say(upload(t, depth, 0, 0, all, 3, NO)) ?: say(upload(t, S8, 0, 0, all, 4, NO)) ?:
	                check(t, depth, 0, 0, all, NO, ^(NSUInteger x, NSUInteger y) { return texelAt(depth, x, y, 3); }) ?:
	                check(t, S8, 0, 0, all, NO, ^(NSUInteger x, NSUInteger y) { return texelAt(S8, x, y, 4); });
	result([NSString stringWithFormat:@"%@, depth and stencil", name], !why, why);
}

static Area levelArea(NSUInteger w, NSUInteger h, NSUInteger level) { return (Area){ 0, 0, MAX(w >> level, 1u), MAX(h >> level, 1u) }; }

// Every image of a texture with levels and slices: all written, then all read
static id<MTLTexture> filled(MTLPixelFormat format, MTLTextureType type, NSUInteger w, NSUInteger h, NSUInteger levels, NSUInteger length, NSUInteger images, Kind k,
                             NSString **why) {
	id<MTLTexture> t = texture(format, type, w, h, levels, length);
	*why = t ? nil : @"no texture";
	for (NSUInteger s = 0; s < images && !*why; s++)
		for (NSUInteger l = 0; l < levels && !*why; l++)
			*why = say(upload(t, k, l, s, levelArea(w, h, l), 100 + s * 16 + l, NO));
	return t;
}

static void levelsCase(NSString *name, MTLPixelFormat format, Kind k) {
	enum { W = 300, H = 200, LEVELS = 9, SLICES = 3 };
	NSString *why = nil;
	id<MTLTexture> t = filled(format, MTLTextureType2DArray, W, H, LEVELS, SLICES, SLICES, k, &why);
	for (NSUInteger s = 0; s < SLICES && !why; s++)
		for (NSUInteger l = 0; l < LEVELS && !why; l++)
			why = check(t, k, l, s, levelArea(W, H, l), NO, ^(NSUInteger x, NSUInteger y) { return texelAt(k, x, y, 100 + s * 16 + l); });
	result([NSString stringWithFormat:@"%@, 9 levels of 3 slices", name], !why, why);
}

static id<MTLComputePipelineState> kernel(NSString *name, NSError **error) {
	return [gDevice newComputePipelineStateWithFunction:[gLibrary newFunctionWithName:name] error:error];
}

// `kernelName` over q.width x q.height texels: a float4 each
static NSData *run(NSString *kernelName, id<MTLTexture> t, Query q, NSString **why) {
	NSError *error = nil;
	id<MTLComputePipelineState> p = t ? kernel(kernelName, &error) : nil;
	if (!p) {
		*why = t ? say(error) ?: @"no pipeline" : @"no texture";
		return nil;
	}
	id<MTLBuffer> b = [gDevice newBufferWithLength:q.width * q.height * 16 options:MTLResourceStorageModeShared];
	memset(b.contents, 0xff, b.length);   // NaN where nothing is written
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	[e setComputePipelineState:p];
	[e setTexture:t atIndex:0];
	[e setBuffer:b offset:0 atIndex:0];
	[e setBytes:&q length:sizeof q atIndex:1];
	[e dispatchThreads:MTLSizeMake(q.width, q.height, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
	[e endEncoding];
	*why = say(finish(cb));
	return *why ? nil : [NSData dataWithBytes:b.contents length:b.length];
}

// What read, sample and sample_compare give of a level and slice (seeded as `filled`)
static NSString *sampled(NSString *kernelName, id<MTLTexture> t, NSUInteger w, NSUInteger h, NSUInteger level, NSUInteger slice) {
	const Area r = levelArea(w, h, level);
	NSString *why = nil;
	NSData *d = run(kernelName, t, (Query){ (uint32_t)r.w, (uint32_t)r.h, (uint32_t)level, (uint32_t)slice, 0.001f }, &why);
	const float(*v)[4] = d.bytes;
	for (NSUInteger i = 0; i < r.w * r.h && !why; i++) {
		const float want = depthAt(i % r.w, i / r.w, 100 + slice * 16 + level);
		if (v[i][0] != want || v[i][1] != want || v[i][2] != 1 || v[i][3] != 0)
			why = [NSString stringWithFormat:@"level %lu slice %lu (%lu, %lu): read %g, sample %g, compare %g %g, not %g 1 0", (unsigned long)level, (unsigned long)slice,
			                                 (unsigned long)(i % r.w), (unsigned long)(i / r.w), v[i][0], v[i][1], v[i][2], v[i][3], want];
	}
	return why;
}

static void samplingCases(void) {
	enum { W = 150, H = 70, LEVELS = 4 };
	NSString *why = nil;
	id<MTLTexture> t = filled(MTLPixelFormatDepth32Float, MTLTextureType2D, W, H, LEVELS, 1, 1, D32, &why);
	for (NSUInteger l = 0; l < LEVELS && !why; l++)
		why = sampled(@"read2d", t, W, H, l, 0);
	result(@"depth2d: read, sample, sample_compare by level", !why, why);

	t = filled(MTLPixelFormatDepth32Float, MTLTextureType2DArray, W, H, LEVELS, 3, 3, D32, &why);
	for (NSUInteger s = 0; s < 3 && !why; s++)
		for (NSUInteger l = 0; l < LEVELS && !why; l++)
			why = sampled(@"readArray", t, W, H, l, s);
	result(@"depth2d_array: read, sample, sample_compare", !why, why);

	why = nil;
	NSData *d = run(@"sizes", t, (Query){ 1, 1, 1, 0, 0 }, &why);
	const float *v = d.bytes;
	if (v && (v[0] != W / 2 || v[1] != H / 2 || v[2] != 3 || v[3] != LEVELS))
		why = [NSString stringWithFormat:@"%g x %g, %g slices, %g levels", v[0], v[1], v[2], v[3]];
	result(@"depth2d_array: sizes", !why, why);

	id<MTLTexture> view = t ? [t newTextureViewWithPixelFormat:MTLPixelFormatDepth32Float textureType:MTLTextureType2D levels:NSMakeRange(1, 2) slices:NSMakeRange(2, 1)] : nil;
	d = run(@"read2d", view, (Query){ W / 4, H / 4, 1, 0, 0.001f }, &why);
	const float(*w)[4] = d.bytes;
	for (NSUInteger i = 0; d && i < (W / 4) * (H / 4) && !why; i++)
		if (w[i][0] != depthAt(i % (W / 4), i / (W / 4), 100 + 2 * 16 + 2))
			why = [NSString stringWithFormat:@"texel %lu: %g", (unsigned long)i, w[i][0]];
	result(@"a 2D view of levels 1-2 of slice 2", !why, why);
}

// Each face of each cube one depth: what the six directions find
static void cubeCase(BOOL array) {
	enum { SIZE = 40, LEVELS = 3 };
	const NSUInteger cubes = array ? 2 : 1;
	id<MTLTexture> t = texture(MTLPixelFormatDepth32Float, array ? MTLTextureTypeCubeArray : MTLTextureTypeCube, SIZE, SIZE, LEVELS, cubes);
	NSString *why = t ? nil : @"no texture";
	for (NSUInteger s = 0; s < 6 * cubes && !why; s++)   // by clears, a pass an image
		for (NSUInteger l = 0; l < LEVELS && !why; l++) {
			MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor];
			p.depthAttachment.texture = t, p.depthAttachment.level = l, p.depthAttachment.slice = s;
			p.depthAttachment.loadAction = MTLLoadActionClear, p.depthAttachment.storeAction = MTLStoreActionStore;
			p.depthAttachment.clearDepth = (1 + s * 4 + l) / 64.0;
			id<MTLCommandBuffer> cb = [gQueue commandBuffer];
			[[cb renderCommandEncoderWithDescriptor:p] endEncoding];
			why = say(finish(cb));
		}
	for (NSUInteger l = 0; l < LEVELS && !why; l++) {
		NSData *d = run(array ? @"readCubes" : @"readCube", t, (Query){ (uint32_t)(6 * cubes), 1, (uint32_t)l, 0, 0.001f }, &why);
		const float(*v)[4] = d.bytes;
		for (NSUInteger s = 0; s < 6 * cubes && !why; s++)
			if (v[s][0] != (1 + s * 4 + l) / 64.0f || v[s][1] != 1 || v[s][2] != 0 || v[s][3] != (array ? cubes : LEVELS))
				why = [NSString stringWithFormat:@"level %lu slice %lu: %g (not %g), compare %g %g, %g", (unsigned long)l, (unsigned long)s, v[s][0], (1 + s * 4 + l) / 64.0,
				                                 v[s][1], v[s][2], v[s][3]];
	}
	result(array ? @"depthcube_array: clears, sample, sample_compare" : @"depthcube: clears, sample, sample_compare", !why, why);
}

static id<MTLRenderPipelineState> pipeline(MTLPixelFormat colour, MTLPixelFormat depth, MTLPixelFormat stencil, BOOL layers, NSString **why) {
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [gLibrary newFunctionWithName:layers ? @"layered" : @"vtx"];
	if (layers)
		d.inputPrimitiveTopology = MTLPrimitiveTopologyClassTriangle;
	d.fragmentFunction = colour ? [gLibrary newFunctionWithName:@"white"] : nil;
	d.colorAttachments[0].pixelFormat = colour;
	d.depthAttachmentPixelFormat = depth, d.stencilAttachmentPixelFormat = stencil;
	NSError *error = nil;
	id<MTLRenderPipelineState> p = [gDevice newRenderPipelineStateWithDescriptor:d error:&error];
	if (!p)
		*why = say(error) ?: @"no pipeline";
	return p;
}

// A pass into one level and slice: cleared to 0.75 and 9, then 12 rectangles each with a depth and a stencil of its own; the other images
// stay. `stencilView`: the stencil attachment is an X32_Stencil8 view.
static void passCase(NSString *name, MTLPixelFormat format, Kind depth, NSUInteger levels, BOOL stencilView) {
	enum { W = 300, H = 200 };
	const NSUInteger level = levels > 1, slice = 1, w = W >> level, h = H >> level;
	const BOOL both = format == MTLPixelFormatDepth32Float_Stencil8 || format == MTLPixelFormatDepth24Unorm_Stencil8;
	NSString *why = nil;
	id<MTLTexture> t = filled(format, MTLTextureType2DArray, W, H, levels, 3, 3, depth, &why);
	id<MTLTexture> st = both && stencilView && t ? [t newTextureViewWithPixelFormat:MTLPixelFormatX32_Stencil8] : both ? t : nil;
	if (!why && both && !st)
		why = @"no stencil view";
	id<MTLRenderPipelineState> p = why ? nil : pipeline(MTLPixelFormatInvalid, format, st ? st.pixelFormat : MTLPixelFormatInvalid, NO, &why);
	if (!why) {
		MTLDepthStencilDescriptor *dd = [MTLDepthStencilDescriptor new];
		dd.depthCompareFunction = MTLCompareFunctionAlways, dd.depthWriteEnabled = YES;
		if (both) {
			dd.frontFaceStencil = [MTLStencilDescriptor new];
			dd.frontFaceStencil.depthStencilPassOperation = MTLStencilOperationReplace;
			dd.backFaceStencil = dd.frontFaceStencil;
		}
		MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
		rp.depthAttachment.texture = t, rp.depthAttachment.level = level, rp.depthAttachment.slice = slice;
		rp.depthAttachment.loadAction = MTLLoadActionClear, rp.depthAttachment.storeAction = MTLStoreActionStore, rp.depthAttachment.clearDepth = 0.75;
		if (both) {
			rp.stencilAttachment.texture = st, rp.stencilAttachment.level = level, rp.stencilAttachment.slice = slice;
			rp.stencilAttachment.loadAction = MTLLoadActionClear, rp.stencilAttachment.storeAction = MTLStoreActionStore, rp.stencilAttachment.clearStencil = 9;
		}
		id<MTLCommandBuffer> cb = [gQueue commandBuffer];
		id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:rp];
		[e setRenderPipelineState:p];
		[e setDepthStencilState:[gDevice newDepthStencilStateWithDescriptor:dd]];
		for (NSUInteger i = 0; i < 12; i++) {
			const float z = (float)(i + 1) / 16;
			[e setScissorRect:(MTLScissorRect){ i * 12, i * 7, 13, 11 }];
			[e setVertexBytes:&z length:4 atIndex:0];
			[e setStencilReferenceValue:(uint32_t)(20 + i)];
			[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
		}
		[e endEncoding];
		why = say(finish(cb));
	}
	int (^drawn)(NSUInteger, NSUInteger) = ^(NSUInteger x, NSUInteger y) {   // the last rectangle over a pixel, -1: none
		for (int i = 11; i >= 0; i--)
			if (x >= (NSUInteger)i * 12 && x < (NSUInteger)i * 12 + 13 && y >= (NSUInteger)i * 7 && y < (NSUInteger)i * 7 + 11)
				return i;
		return -1;
	};
	const Area all = { 0, 0, w, h };
	why = why ?: check(t, depth, level, slice, all, NO, ^uint32_t(NSUInteger x, NSUInteger y) {
		const int i = drawn(x, y);
		const float z = i < 0 ? 0.75f : (float)(i + 1) / 16;
		uint32_t bits;
		memcpy(&bits, &z, 4);
		return depth == D16 ? (uint32_t)lrint(z * 65535.0) : depth == D24 ? (uint32_t)lrint(z * 16777215.0) : bits;
	});
	if (both)
		why = why ?: check(t, S8, level, slice, all, NO, ^uint32_t(NSUInteger x, NSUInteger y) { return drawn(x, y) < 0 ? 9 : 20 + drawn(x, y); });
	for (NSUInteger s = 0; s < 3; s++)
		for (NSUInteger l = 0; l < levels; l++)
			if (s != slice || l != level)
				why = why ?: check(t, depth, l, s, levelArea(W, H, l), NO, ^(NSUInteger x, NSUInteger y) { return texelAt(depth, x, y, 100 + s * 16 + l); });
	result([NSString stringWithFormat:@"%@, a pass into level %lu, slice 1", name, (unsigned long)level], !why, why);
}

// A depth texture and a stencil texture of their own in one pass, each level 1 of a chain or the only level: 12 rectangles in two passes, the
// rest loaded or cleared; the other levels stay. `wider`: the stencil texture is that much wider than the depth. `parallel`: by the two
// encoders of a parallel one, in turns.
static void pairCase(NSString *name, MTLPixelFormat format, Kind depth, NSUInteger depthLevels, NSUInteger stencilLevels, BOOL clear, NSUInteger wider, BOOL parallel) {
	enum { W = 150, H = 100 };
	const NSUInteger zl = depthLevels > 1, sl = stencilLevels > 1, sw = W + wider;
	NSString *why = nil;
	id<MTLTexture> z = filled(format, MTLTextureType2D, W << zl, H << zl, depthLevels, 1, 1, depth, &why);
	id<MTLTexture> s = why ? nil : filled(MTLPixelFormatStencil8, MTLTextureType2D, sw << sl, H << sl, stencilLevels, 1, 1, S8, &why);
	id<MTLRenderPipelineState> p = why ? nil : pipeline(MTLPixelFormatInvalid, format, MTLPixelFormatStencil8, NO, &why);
	if (!why) {
		MTLDepthStencilDescriptor *dd = [MTLDepthStencilDescriptor new];
		dd.depthCompareFunction = MTLCompareFunctionAlways, dd.depthWriteEnabled = YES;
		dd.frontFaceStencil = [MTLStencilDescriptor new];
		dd.frontFaceStencil.depthStencilPassOperation = MTLStencilOperationReplace;
		dd.backFaceStencil = dd.frontFaceStencil;
		id<MTLCommandBuffer> cb = [gQueue commandBuffer];
		id<MTLParallelRenderCommandEncoder> both = nil;
		for (NSUInteger pass = 0; pass < 2; pass++) {
			MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
			rp.depthAttachment.texture = z, rp.depthAttachment.level = zl, rp.depthAttachment.storeAction = MTLStoreActionStore;
			rp.stencilAttachment.texture = s, rp.stencilAttachment.level = sl, rp.stencilAttachment.storeAction = MTLStoreActionStore;
			rp.depthAttachment.loadAction = rp.stencilAttachment.loadAction = clear && !pass ? MTLLoadActionClear : MTLLoadActionLoad;
			rp.depthAttachment.clearDepth = 0.75, rp.stencilAttachment.clearStencil = 9;
			both = parallel ? [cb parallelRenderCommandEncoderWithDescriptor:rp] : nil;
			NSArray<id<MTLRenderCommandEncoder>> *parts = both ? @[ [both renderCommandEncoder], [both renderCommandEncoder] ] : @[ [cb renderCommandEncoderWithDescriptor:rp] ];
			for (id<MTLRenderCommandEncoder> e in parts) {
				[e setRenderPipelineState:p];
				[e setDepthStencilState:[gDevice newDepthStencilStateWithDescriptor:dd]];
			}
			for (NSUInteger i = pass * 6; i < pass * 6 + 6; i++) {
				id<MTLRenderCommandEncoder> e = parts[i % parts.count];
				const float at = (float)(i + 1) / 16;
				[e setScissorRect:(MTLScissorRect){ i * 12, i * 7, 12, 7 }];
				[e setVertexBytes:&at length:4 atIndex:0];
				[e setStencilReferenceValue:(uint32_t)(20 + i)];
				[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
			}
			[parts makeObjectsPerformSelector:@selector(endEncoding)];
			[both endEncoding];
		}
		why = parallel && !both ? @"no parallel encoder" : say(finish(cb));
	}
	int (^drawn)(NSUInteger, NSUInteger) = ^(NSUInteger x, NSUInteger y) { return x < 144 && x / 12 == y / 7 ? (int)(x / 12) : -1; };
	why = why ?: check(z, depth, zl, 0, (Area){ 0, 0, W, H }, NO, ^uint32_t(NSUInteger x, NSUInteger y) {
		const int i = drawn(x, y);
		if (i < 0 && !clear)
			return texelAt(depth, x, y, 100 + zl);
		const float at = i < 0 ? 0.75f : (float)(i + 1) / 16;
		uint32_t bits;
		memcpy(&bits, &at, 4);
		return depth == D16 ? (uint32_t)lrint(at * 65535.0) : bits;
	});
	// (cleared: the pass's area only, what is past it is not said)
	why = why ?: check(s, S8, sl, 0, (Area){ 0, 0, clear ? W : sw, H }, NO, ^uint32_t(NSUInteger x, NSUInteger y) {
		return drawn(x, y) >= 0 ? 20 + drawn(x, y) : clear ? 9 : texelAt(S8, x, y, 100 + sl);
	});
	for (NSUInteger l = 0; l < depthLevels; l++)
		if (l != zl)
			why = why ?: check(z, depth, l, 0, levelArea(W << zl, H << zl, l), NO, ^(NSUInteger x, NSUInteger y) { return texelAt(depth, x, y, 100 + l); });
	for (NSUInteger l = 0; l < stencilLevels; l++)
		if (l != sl)
			why = why ?: check(s, S8, l, 0, levelArea(sw << sl, H << sl, l), NO, ^(NSUInteger x, NSUInteger y) { return texelAt(S8, x, y, 100 + l); });
	result([NSString stringWithFormat:@"%@, %@%@", name, clear ? @"cleared" : @"loaded", parallel ? @", parallel" : @""], !why, why);
}

// The same in one layered pass: slices 1 and 2 of three, the second layer's depths an eighth farther; slice 0 and the other levels stay
static void layersCase(NSString *name, NSUInteger depthLevels, NSUInteger stencilLevels, BOOL clear, BOOL parallel) {
	enum { W = 150, H = 100 };
	const NSUInteger zl = depthLevels > 1, sl = stencilLevels > 1;
	NSString *why = nil;
	id<MTLTexture> z = filled(MTLPixelFormatDepth32Float, MTLTextureType2DArray, W << zl, H << zl, depthLevels, 3, 3, D32, &why);
	id<MTLTexture> s = why ? nil : filled(MTLPixelFormatStencil8, MTLTextureType2DArray, W << sl, H << sl, stencilLevels, 3, 3, S8, &why);
	id<MTLRenderPipelineState> p = why ? nil : pipeline(MTLPixelFormatInvalid, MTLPixelFormatDepth32Float, MTLPixelFormatStencil8, YES, &why);
	if (!why) {
		MTLDepthStencilDescriptor *dd = [MTLDepthStencilDescriptor new];
		dd.depthCompareFunction = MTLCompareFunctionAlways, dd.depthWriteEnabled = YES;
		dd.frontFaceStencil = [MTLStencilDescriptor new];
		dd.frontFaceStencil.depthStencilPassOperation = MTLStencilOperationReplace;
		dd.backFaceStencil = dd.frontFaceStencil;
		MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
		rp.renderTargetArrayLength = 2;
		rp.depthAttachment.texture = z, rp.depthAttachment.level = zl, rp.depthAttachment.slice = 1, rp.depthAttachment.storeAction = MTLStoreActionStore;
		rp.stencilAttachment.texture = s, rp.stencilAttachment.level = sl, rp.stencilAttachment.slice = 1, rp.stencilAttachment.storeAction = MTLStoreActionStore;
		rp.depthAttachment.loadAction = rp.stencilAttachment.loadAction = clear ? MTLLoadActionClear : MTLLoadActionLoad;
		rp.depthAttachment.clearDepth = 0.75, rp.stencilAttachment.clearStencil = 9;
		id<MTLCommandBuffer> cb = [gQueue commandBuffer];
		id<MTLParallelRenderCommandEncoder> both = parallel ? [cb parallelRenderCommandEncoderWithDescriptor:rp] : nil;
		NSArray<id<MTLRenderCommandEncoder>> *parts = both ? @[ [both renderCommandEncoder], [both renderCommandEncoder] ] : @[ [cb renderCommandEncoderWithDescriptor:rp] ];
		for (id<MTLRenderCommandEncoder> e in parts) {
			[e setRenderPipelineState:p];
			[e setDepthStencilState:[gDevice newDepthStencilStateWithDescriptor:dd]];
		}
		for (NSUInteger i = 0; i < 12; i++) {
			id<MTLRenderCommandEncoder> e = parts[i % parts.count];
			const float at = (float)(i + 1) / 16;
			[e setScissorRect:(MTLScissorRect){ i * 12, i * 7, 12, 7 }];
			[e setVertexBytes:&at length:4 atIndex:0];
			[e setStencilReferenceValue:(uint32_t)(20 + i)];
			[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3 instanceCount:2];
		}
		[parts makeObjectsPerformSelector:@selector(endEncoding)];
		[both endEncoding];
		why = parallel && !both ? @"no parallel encoder" : say(finish(cb));
	}
	int (^drawn)(NSUInteger, NSUInteger) = ^(NSUInteger x, NSUInteger y) { return x < 144 && x / 12 == y / 7 ? (int)(x / 12) : -1; };
	for (NSUInteger slice = 0; slice < 3; slice++) {
		for (NSUInteger l = 0; l < depthLevels; l++)
			why = why ?: check(z, D32, l, slice, levelArea(W << zl, H << zl, l), NO, ^uint32_t(NSUInteger x, NSUInteger y) {
				const int i = slice && l == zl ? drawn(x, y) : -1;
				if (!slice || l != zl || (i < 0 && !clear))
					return texelAt(D32, x, y, 100 + slice * 16 + l);
				const float at = i < 0 ? 0.75f : (float)(i + 1) / 16 + (float)(slice - 1) * 0.125f;
				uint32_t bits;
				memcpy(&bits, &at, 4);
				return bits;
			});
		for (NSUInteger l = 0; l < stencilLevels; l++)
			why = why ?: check(s, S8, l, slice, levelArea(W << sl, H << sl, l), NO, ^uint32_t(NSUInteger x, NSUInteger y) {
				const int i = slice && l == sl ? drawn(x, y) : -1;
				return i >= 0 ? 20 + i : slice && l == sl && clear ? 9 : texelAt(S8, x, y, 100 + slice * 16 + l);
			});
	}
	result([NSString stringWithFormat:@"%@, two layers, %@%@", name, clear ? @"cleared" : @"loaded", parallel ? @", parallel" : @""], !why, why);
}

// Depths and stencils a blit wrote, tested by the depth block: white where 0.5 is nearer and the stencil is 128 or more
static void testCase(NSUInteger levels) {
	enum { W = 300, H = 200 };
	const NSUInteger level = levels > 1, w = W >> level, h = H >> level;
	const Area all = { 0, 0, w, h };
	id<MTLTexture> t = texture(MTLPixelFormatDepth32Float_Stencil8, MTLTextureType2D, W, H, levels, 1), c = texture(MTLPixelFormatRGBA8Unorm, MTLTextureType2D, w, h, 1, 1);
	NSString *why = say(upload(t, D32, level, 0, all, 5, NO)) ?: say(upload(t, S8, level, 0, all, 6, NO));
	id<MTLRenderPipelineState> p = why ? nil : pipeline(MTLPixelFormatRGBA8Unorm, t.pixelFormat, t.pixelFormat, NO, &why);
	id<MTLBuffer> b = [gDevice newBufferWithLength:w * h * 4 options:MTLResourceStorageModeShared];
	if (!why) {
		MTLDepthStencilDescriptor *dd = [MTLDepthStencilDescriptor new];
		dd.depthCompareFunction = MTLCompareFunctionLess;
		dd.frontFaceStencil = [MTLStencilDescriptor new];
		dd.frontFaceStencil.stencilCompareFunction = MTLCompareFunctionLessEqual;
		dd.backFaceStencil = dd.frontFaceStencil;
		MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
		rp.colorAttachments[0].texture = c, rp.colorAttachments[0].loadAction = MTLLoadActionClear, rp.colorAttachments[0].storeAction = MTLStoreActionStore;
		rp.depthAttachment.texture = t, rp.depthAttachment.level = level, rp.depthAttachment.loadAction = MTLLoadActionLoad;
		rp.stencilAttachment.texture = t, rp.stencilAttachment.level = level, rp.stencilAttachment.loadAction = MTLLoadActionLoad;
		id<MTLCommandBuffer> cb = [gQueue commandBuffer];
		id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:rp];
		const float z = 0.5f;
		[e setRenderPipelineState:p];
		[e setDepthStencilState:[gDevice newDepthStencilStateWithDescriptor:dd]];
		[e setStencilReferenceValue:128];
		[e setVertexBytes:&z length:4 atIndex:0];
		[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
		[e endEncoding];
		id<MTLBlitCommandEncoder> be = [cb blitCommandEncoder];
		[be copyFromTexture:c sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(w, h, 1) toBuffer:b destinationOffset:0
		    destinationBytesPerRow:w * 4 destinationBytesPerImage:w * h * 4];
		[be endEncoding];
		why = say(finish(cb));
	}
	NSUInteger bad = 0;
	for (NSUInteger i = 0; i < w * h && !why; i++)
		bad += (((const uint32_t *)b.contents)[i] == 0xffffffffu) != (0.5f < depthAt(i % w, i / w, 5) && texelAt(S8, i % w, i / w, 6) >= 128);
	why = why ?: bad ? [NSString stringWithFormat:@"%lu of %lu pixels wrong", (unsigned long)bad, (unsigned long)(w * h)] : nil;
	result([NSString stringWithFormat:@"blitted depth and stencil tested, level %lu", (unsigned long)level], !why, why);
}

static void stencilViewCase(NSString *name, MTLPixelFormat format, MTLPixelFormat as) {
	enum { W = 150, H = 70, LEVELS = 3 };
	NSString *why = nil;
	id<MTLTexture> t = filled(format, MTLTextureType2D, W, H, LEVELS, 1, 1, S8, &why), v = why || as == format ? t : [t newTextureViewWithPixelFormat:as];
	for (NSUInteger l = 0; l < LEVELS && !why; l++) {
		const Area r = levelArea(W, H, l);
		NSData *d = run(@"readStencil", v, (Query){ (uint32_t)r.w, (uint32_t)r.h, (uint32_t)l, 0, 0 }, &why);
		const float(*g)[4] = d.bytes;
		for (NSUInteger i = 0; i < r.w * r.h && !why; i++)
			if (g[i][0] != texelAt(S8, i % r.w, i / r.w, 100 + l))
				why = [NSString stringWithFormat:@"level %lu texel %lu: %g, not %u", (unsigned long)l, (unsigned long)i, g[i][0], texelAt(S8, i % r.w, i / r.w, 100 + l)];
	}
	result(name, !why, why);
}

// Texture to texture: a rectangle between levels and slices, and one whole texture
static void textureCase(NSString *name, MTLPixelFormat format, Kind depth) {
	enum { W = 300, H = 200 };
	const BOOL both = format == MTLPixelFormatDepth32Float_Stencil8;
	NSString *why = nil;
	id<MTLTexture> a = filled(format, MTLTextureType2DArray, W, H, 2, 2, 2, depth, &why);
	if (both)
		why = why ?: say(upload(a, S8, 1, 1, levelArea(W, H, 1), 7, NO));
	id<MTLTexture> b = why ? nil : texture(format, MTLTextureType2D, W / 2, H / 2, 1, 1);
	why = why ?: say(upload(b, depth, 0, 0, levelArea(W, H, 1), 8, NO)) ?: both ? say(upload(b, S8, 0, 0, levelArea(W, H, 1), 9, NO)) : nil;
	if (!why) {
		id<MTLCommandBuffer> cb = [gQueue commandBuffer];
		id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
		[e copyFromTexture:a sourceSlice:1 sourceLevel:1 sourceOrigin:MTLOriginMake(13, 21, 0) sourceSize:MTLSizeMake(77, 40, 1) toTexture:b destinationSlice:0
		    destinationLevel:0 destinationOrigin:MTLOriginMake(50, 9, 0)];
		[e endEncoding];
		why = say(finish(cb));
	}
	BOOL (^in)(NSUInteger, NSUInteger) = ^BOOL(NSUInteger x, NSUInteger y) { return x >= 50 && x < 127 && y >= 9 && y < 49; };
	Want z = ^(NSUInteger x, NSUInteger y) { return in(x, y) ? texelAt(depth, x - 37, y + 12, 100 + 16 + 1) : texelAt(depth, x, y, 8); };
	Want s = ^(NSUInteger x, NSUInteger y) { return in(x, y) ? texelAt(S8, x - 37, y + 12, 7) : texelAt(S8, x, y, 9); };
	const Area all = levelArea(W, H, 1);
	why = why ?: check(b, depth, 0, 0, all, NO, z) ?: both ? check(b, S8, 0, 0, all, NO, s) : nil;
	result([NSString stringWithFormat:@"%@ to the same, a rectangle", name], !why, why);
	if (why)
		return;
	id<MTLTexture> c = texture(format, MTLTextureType2D, W / 2, H / 2, 1, 1);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
	[e copyFromTexture:b toTexture:c];
	[e endEncoding];
	why = say(finish(cb)) ?: check(c, depth, 0, 0, all, NO, z) ?: both ? check(c, S8, 0, 0, all, NO, s) : nil;
	result([NSString stringWithFormat:@"%@ to the same, whole", name], !why, why);
}

// A rectangle past the texture's edge (the buffer has room for it): an error, not a copy of something else
static void refusedCase(void) {
	id<MTLTexture> t = texture(MTLPixelFormatDepth32Float, MTLTextureType2D, 64, 64, 1, 1);
	NSError *error = upload(t, D32, 0, 0, (Area){ 32, 0, 48, 16 }, 1, NO);
	result(@"a rectangle past the edge is refused", t && error, error ? nil : @"completed");
}

int main(void) {
	setvbuf(stdout, NULL, _IOLBF, 0);
	@autoreleasepool {
		NSError *error = nil;
		gDevice = MTLCreateSystemDefaultDevice();
		gQueue = [gDevice newCommandQueue];
		gLibrary = [gDevice newLibraryWithSource:kSource options:nil error:&error];
		if (!gQueue || !gLibrary) {
			printf("no device, queue or library: %s\n", error.localizedDescription.UTF8String);
			return 1;
		}
		printf("%s\n", gDevice.name.UTF8String);
		for (int priv = 0; priv < 2; priv++) {
			regionCase(@"Depth32Float", MTLPixelFormatDepth32Float, D32, priv);
			regionCase(@"Depth16Unorm", MTLPixelFormatDepth16Unorm, D16, priv);
			regionCase(@"Stencil8", MTLPixelFormatStencil8, S8, priv);
			regionCase(@"Depth32Float_Stencil8's depth", MTLPixelFormatDepth32Float_Stencil8, D32, priv);
			regionCase(@"Depth32Float_Stencil8's stencil", MTLPixelFormatDepth32Float_Stencil8, S8, priv);
		}
		regionCase(@"Depth24Unorm_Stencil8's depth", MTLPixelFormatDepth24Unorm_Stencil8, D24, NO);
		bothCase(@"Depth32Float_Stencil8", MTLPixelFormatDepth32Float_Stencil8, D32);
		bothCase(@"Depth24Unorm_Stencil8", MTLPixelFormatDepth24Unorm_Stencil8, D24);
		levelsCase(@"Depth32Float", MTLPixelFormatDepth32Float, D32);
		levelsCase(@"Depth16Unorm", MTLPixelFormatDepth16Unorm, D16);
		levelsCase(@"Stencil8", MTLPixelFormatStencil8, S8);
		levelsCase(@"Depth32Float_Stencil8's stencil", MTLPixelFormatDepth32Float_Stencil8, S8);
		for (NSUInteger levels = 1; levels <= 9; levels += 8) {
			passCase(@"Depth32Float", MTLPixelFormatDepth32Float, D32, levels, NO);
			passCase(@"Depth32Float_Stencil8", MTLPixelFormatDepth32Float_Stencil8, D32, levels, NO);
			testCase(levels);
		}
		passCase(@"Depth16Unorm", MTLPixelFormatDepth16Unorm, D16, 9, NO);
		passCase(@"Depth24Unorm_Stencil8", MTLPixelFormatDepth24Unorm_Stencil8, D24, 9, NO);
		passCase(@"X32_Stencil8 view as the attachment", MTLPixelFormatDepth32Float_Stencil8, D32, 9, YES);
		for (int clear = 0; clear < 2; clear++) {
			pairCase(@"level 1 of 3 of a depth, a stencil of one level", MTLPixelFormatDepth32Float, D32, 3, 1, clear, 0, NO);
			pairCase(@"a depth of one level, level 1 of 3 of a stencil", MTLPixelFormatDepth32Float, D32, 1, 3, clear, 0, NO);
			pairCase(@"levels of a chain of 3 and one of 9", MTLPixelFormatDepth32Float, D32, 3, 9, clear, 0, NO);
			pairCase(@"a stencil 10 texels wider than the depth", MTLPixelFormatDepth32Float, D32, 1, 1, clear, 10, NO);
			layersCase(@"level 1 of 3 of a depth and of a stencil", 3, 3, clear, NO);
			layersCase(@"level 1 of 3 of a depth, a stencil of one level", 3, 1, clear, NO);
			layersCase(@"a depth of one level, level 1 of 3 of a stencil", 1, 3, clear, NO);
			pairCase(@"level 1 of 3 of a depth, a stencil of one level", MTLPixelFormatDepth32Float, D32, 3, 1, clear, 0, YES);
			pairCase(@"levels of a chain of 3 and one of 9", MTLPixelFormatDepth32Float, D32, 3, 9, clear, 0, YES);
			layersCase(@"level 1 of 3 of a depth, a stencil of one level", 3, 1, clear, YES);
		}
		pairCase(@"level 1 of 3 of a Depth16Unorm, a stencil of one level", MTLPixelFormatDepth16Unorm, D16, 3, 1, NO, 0, NO);
		pairCase(@"a Depth32Float_Stencil8's depth, another's stencil", MTLPixelFormatDepth32Float_Stencil8, D32, 3, 1, NO, 0, NO);
		stencilViewCase(@"X32_Stencil8 view read by a kernel", MTLPixelFormatDepth32Float_Stencil8, MTLPixelFormatX32_Stencil8);
		stencilViewCase(@"X24_Stencil8 view read by a kernel", MTLPixelFormatDepth24Unorm_Stencil8, MTLPixelFormatX24_Stencil8);
		stencilViewCase(@"Stencil8 read by a kernel", MTLPixelFormatStencil8, MTLPixelFormatStencil8);
		samplingCases();
		cubeCase(NO);
		cubeCase(YES);
		textureCase(@"Depth32Float", MTLPixelFormatDepth32Float, D32);
		textureCase(@"Depth16Unorm", MTLPixelFormatDepth16Unorm, D16);
		textureCase(@"Depth32Float_Stencil8", MTLPixelFormatDepth32Float_Stencil8, D32);
		refusedCase();
		printf("%d of %d cases wrong\n", gWrong, gCases);
	}
	return gWrong != 0;
}
