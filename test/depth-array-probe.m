// Depth arrays and cubes: each slice a depth buffer of its own, in passes of one slice and in layered passes (renderTargetArrayLength), of
// depth only too, and what shaders read of them: read, sample, sample_compare and gather of depth2d_array, depthcube and depthcube_array.
// Exit 0: every value right.
#import <Metal/Metal.h>
#import <Foundation/Foundation.h>

static NSString *const kSource = @R"(
#include <metal_stdlib>
using namespace metal;
struct V { float4 p [[position]]; float4 c; uint layer [[render_target_array_index]]; };
struct F { float4 p [[position]]; float4 c; };
struct Quad { float z, dz; float right; uint first; float4 colour; };   // instance i: layer first + i, depth z + dz * i, from x = -1 to right
static float2 corner(uint v, float right) { return float2(v & 1 ? right : -1, v & 2 ? 1 : -1); }
vertex V layered(uint v [[vertex_id]], uint i [[instance_id]], constant Quad &q [[buffer(0)]]) {
	return { float4(corner(v, q.right), q.z + q.dz * i, 1), q.colour + float4(0, 0, 0, i), q.first + i };
}
vertex F plain(uint v [[vertex_id]], constant Quad &q [[buffer(0)]]) { return { float4(corner(v, q.right), q.z, 1), q.colour }; }
fragment float4 colour(F i [[stage_in]]) { return i.c; }

constexpr sampler near(filter::nearest);
constexpr sampler cmp(filter::nearest, compare_func::less_equal);
constant float3 faces[6] = { {1, 0, 0}, {-1, 0, 0}, {0, 1, 0}, {0, -1, 0}, {0, 0, 1}, {0, 0, -1} };
// The direction to the left (side -1) or right (+1) half of a face as it is drawn: s runs along these
constant float3 along[6] = { {0, 0, -1}, {0, 0, 1}, {1, 0, 0}, {1, 0, 0}, {1, 0, 0}, {-1, 0, 0} };

kernel void readArray(depth2d_array<float> t [[texture(0)]], device float *o [[buffer(0)]], uint s [[thread_position_in_grid]]) {
	const uint2 size(t.get_width(), t.get_height());
	device float *r = o + 8 * s;
	r[0] = t.read(uint2(size.x / 4, size.y - 1), s);
	r[1] = t.read(uint2(size.x - 1, size.y - 1), s);
	r[2] = t.sample(near, float2(0.25, 0.75), s);
	r[3] = t.sample(near, float2(0.75, 0.75), s, level(0));
	r[4] = t.sample_compare(cmp, float2(0.25, 0.25), s, 0.35);
	r[5] = t.gather(near, float2(0.25, 0.25), s).z;
	r[6] = t.gather_compare(cmp, float2(0.25, 0.25), s, 0.35).x;
	r[7] = t.get_array_size();
}
kernel void readFlat(depth2d<float> t [[texture(0)]], device float *o [[buffer(0)]]) {
	o[0] = t.read(uint2(t.get_width() / 4, 5));
	o[1] = t.sample(near, float2(0.75, 0.75));
	o[2] = t.gather(near, float2(0.25, 0.25)).x;
	o[3] = t.gather_compare(cmp, float2(0.25, 0.25), 0.35).y;
}
kernel void readCube(depthcube<float> t [[texture(0)]], device float *o [[buffer(0)]], uint f [[thread_position_in_grid]]) {
	const float3 left = faces[f] - 0.5 * along[f], right = faces[f] + 0.5 * along[f];
	device float *r = o + 8 * f;
	r[0] = t.sample(near, left);
	r[1] = t.sample(near, right, level(0));
	r[2] = t.sample_compare(cmp, left, 0.35);
	r[3] = t.sample_compare(cmp, left, 0.35, level(0));
	r[4] = t.gather(near, left).x;
	r[5] = t.gather_compare(cmp, left, 0.35).x;
	r[6] = t.get_width();
	r[7] = 0;
}
kernel void readCubes(depthcube_array<float> t [[texture(0)]], device float *o [[buffer(0)]], uint s [[thread_position_in_grid]]) {
	const uint f = s % 6;
	device float *r = o + 8 * s;
	r[0] = t.sample(near, faces[f] - 0.5 * along[f], s / 6);
	r[1] = t.sample(near, faces[f] + 0.5 * along[f], s / 6);
	r[2] = t.sample_compare(cmp, faces[f] - 0.5 * along[f], s / 6, 0.35);
	r[3] = t.get_array_size();
	r[4] = r[5] = r[6] = r[7] = 0;
}
// The same through pixel quads (implicit LODs): a pixel a slice
fragment float4 quadArray(F i [[stage_in]], depth2d_array<float> t [[texture(0)]]) {
	const uint s = uint(i.p.x);
	return float4(t.sample(near, float2(0.25, 0.75), s), t.sample(near, float2(0.75, 0.75), s, bias(1)),
	              t.sample_compare(cmp, float2(0.25, 0.25), s, 0.35), t.sample_compare(cmp, float2(0.75, 0.25), s, 0.35));
}
fragment float4 quadCube(F i [[stage_in]], depthcube<float> t [[texture(0)]]) {
	const uint f = uint(i.p.x);
	return float4(t.sample(near, faces[f] - 0.5 * along[f]), t.sample(near, faces[f] + 0.5 * along[f]),
	              t.sample_compare(cmp, faces[f] - 0.5 * along[f], 0.35), t.sample_compare(cmp, faces[f] + 0.5 * along[f], 0.35));
}
)";

typedef struct { float z, dz, right; uint32_t first; float colour[4]; } Quad;
static id<MTLDevice> dev;
static id<MTLCommandQueue> queue;
static id<MTLLibrary> lib;
static int cases, wrong;

static void check(NSString *what, float got, float want)
{
	cases++;
	if (fabsf(got - want) <= 1e-4f)
		return;
	if (wrong++ < 40)
		printf("  %s: %g, not %g\n", what.UTF8String, got, want);
}

static id<MTLTexture> depthTexture(MTLTextureType type, MTLPixelFormat format, NSUInteger w, NSUInteger h, NSUInteger length)
{
	MTLTextureDescriptor *d = [MTLTextureDescriptor new];
	d.textureType = type, d.pixelFormat = format, d.width = w, d.height = h, d.arrayLength = length;
	d.storageMode = MTLStorageModePrivate, d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead | MTLTextureUsagePixelFormatView;
	return [dev newTextureWithDescriptor:d];
}

static id<MTLRenderPipelineState> pipeline(NSString *vs, NSString *fs, MTLPixelFormat colour, MTLPixelFormat depth)
{
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [lib newFunctionWithName:vs];
	d.fragmentFunction = fs ? [lib newFunctionWithName:fs] : nil;
	d.inputPrimitiveTopology = MTLPrimitiveTopologyClassTriangle;
	d.colorAttachments[0].pixelFormat = colour;
	d.depthAttachmentPixelFormat = depth;
	if (depth == MTLPixelFormatDepth32Float_Stencil8)
		d.stencilAttachmentPixelFormat = depth;
	NSError *e = nil;
	id<MTLRenderPipelineState> p = [dev newRenderPipelineStateWithDescriptor:d error:&e];
	if (!p)
		printf("  pipeline %s + %s: %s\n", vs.UTF8String, fs.UTF8String ?: "-", e.localizedDescription.UTF8String), wrong++, cases++;
	return p;
}

static id<MTLDepthStencilState> state(MTLCompareFunction compare, BOOL write, MTLStencilDescriptor *stencil)
{
	MTLDepthStencilDescriptor *d = [MTLDepthStencilDescriptor new];
	d.depthCompareFunction = compare, d.depthWriteEnabled = write, d.frontFaceStencil = d.backFaceStencil = stencil;
	return [dev newDepthStencilStateWithDescriptor:d];
}

static void quad(id<MTLRenderCommandEncoder> e, Quad q, NSUInteger instances)
{
	[e setVertexBytes:&q length:sizeof q atIndex:0];
	[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4 instanceCount:instances];
}

static MTLRenderPassDescriptor *depthPass(id<MTLTexture> t, NSUInteger slice, NSUInteger layers, double clear)
{
	MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor new];
	p.depthAttachment.texture = t, p.depthAttachment.slice = slice, p.depthAttachment.clearDepth = clear;
	p.depthAttachment.loadAction = MTLLoadActionClear, p.depthAttachment.storeAction = MTLStoreActionStore;
	p.renderTargetArrayLength = layers;
	return p;
}

static float *run(id<MTLCommandBuffer> cb, NSString *kernel, id<MTLTexture> t, NSUInteger count, NSMutableArray *keep)
{
	NSError *err = nil;
	id<MTLComputePipelineState> p = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:kernel] error:&err];
	id<MTLBuffer> out = [dev newBufferWithLength:4096 options:MTLResourceStorageModeShared];
	memset(out.contents, 0xff, 4096);
	[keep addObject:out];
	if (!p || !t) {
		printf("  %s: %s\n", kernel.UTF8String, err.localizedDescription.UTF8String ?: "no texture");
		return out.contents;
	}
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	[e setComputePipelineState:p];
	[e setTexture:t atIndex:0];
	[e setBuffer:out offset:0 atIndex:0];
	[e dispatchThreads:MTLSizeMake(count, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
	[e endEncoding];
	return out.contents;
}

// A fragment shader's answers, a pixel a slice
static float *runQuads(id<MTLCommandBuffer> cb, NSString *fs, id<MTLTexture> t, NSUInteger count, NSMutableArray *keep)
{
	MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA32Float width:count height:1 mipmapped:NO];
	d.usage = MTLTextureUsageRenderTarget, d.storageMode = MTLStorageModePrivate;
	id<MTLTexture> to = [dev newTextureWithDescriptor:d];
	id<MTLBuffer> out = [dev newBufferWithLength:4096 options:MTLResourceStorageModeShared];
	memset(out.contents, 0xff, 4096);
	[keep addObject:out];
	id<MTLRenderPipelineState> p = pipeline(@"plain", fs, d.pixelFormat, MTLPixelFormatInvalid);
	if (!p || !t)
		return out.contents;
	MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor new];
	pass.colorAttachments[0].texture = to, pass.colorAttachments[0].loadAction = MTLLoadActionClear, pass.colorAttachments[0].storeAction = MTLStoreActionStore;
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass];
	[e setRenderPipelineState:p];
	[e setFragmentTexture:t atIndex:0];
	quad(e, (Quad){ .right = 1 }, 1);
	[e endEncoding];
	id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
	[b copyFromTexture:to sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(count, 1, 1) toBuffer:out
	    destinationOffset:0 destinationBytesPerRow:16 * count destinationBytesPerImage:16 * count];
	[b endEncoding];
	return out.contents;
}

static BOOL finish(id<MTLCommandBuffer> cb)
{
	[cb commit];
	[cb waitUntilCompleted];
	cases++;
	if (cb.status == MTLCommandBufferStatusCompleted)
		return YES;
	printf("  command buffer: %s\n", cb.error.localizedDescription.UTF8String), wrong++;
	return NO;
}

// Slice s: its left half at depth z + dz * s, the rest at `clear`
static void checkArray(NSString *what, const float *r, NSUInteger slices, float z, float dz, float clear)
{
	for (NSUInteger s = 0; s < slices; s++) {
		const float want = z + dz * s, in = 0.35f <= want, all[8] = { want, clear, want, clear, in, want, in, slices };
		static const char *const names[8] = { "read left", "read right", "sample left", "sample right", "compare", "gather", "gather_compare", "array size" };
		for (int k = 0; k < 8; k++)
			check([NSString stringWithFormat:@"%@, slice %lu, %s", what, s, names[k]], r[8 * s + k], all[k]);
	}
}

static void checkQuads(NSString *what, const float *r, NSUInteger slices, float z, float dz, float clear)
{
	for (NSUInteger s = 0; s < slices; s++) {
		const float want = z + dz * s, all[4] = { want, clear, 0.35f <= want, 0.35f <= clear };
		for (int k = 0; k < 4; k++)
			check([NSString stringWithFormat:@"%@ in a fragment shader, slice %lu, value %d", what, s, k], r[4 * s + k], all[k]);
	}
}

static void checkCube(NSString *what, const float *r, NSUInteger slices, float z, float dz, float clear, NSUInteger width)
{
	for (NSUInteger s = 0; s < slices; s++) {
		const float want = z + dz * s, in = 0.35f <= want, all[7] = { want, clear, in, in, want, in, width };
		for (int k = 0; k < 7; k++)
			check([NSString stringWithFormat:@"%@, face %lu, value %d", what, s, k], r[8 * s + k], all[k]);
	}
}

int main(void)
{
	@autoreleasepool {
		dev = MTLCreateSystemDefaultDevice();
		queue = [dev newCommandQueue];
		NSError *err = nil;
		if (!(lib = [dev newLibraryWithSource:kSource options:nil error:&err])) {
			printf("library: %s\n", err.localizedDescription.UTF8String);
			return 1;
		}
		const MTLPixelFormat D = MTLPixelFormatDepth32Float, DS = MTLPixelFormatDepth32Float_Stencil8;
		id<MTLDepthStencilState> less = state(MTLCompareFunctionLess, YES, nil);
		id<MTLRenderPipelineState> onlyDepth = pipeline(@"plain", nil, MTLPixelFormatInvalid, D), layers = pipeline(@"layered", nil, MTLPixelFormatInvalid, D);

		// 1: an array, a pass a slice; read whole, through a view of two of its slices and a flat view of one
		// 2: the same in one layered pass of depth only. Sizes that are not whole tiles
		for (int layered = 0; layered < 2; layered++) {
			NSString *what = layered ? @"layered depth-only pass" : @"a pass a slice";
			NSMutableArray *keep = [NSMutableArray array];
			id<MTLTexture> t = depthTexture(MTLTextureType2DArray, D, 300, 140, 5);
			id<MTLCommandBuffer> cb = [queue commandBuffer];
			for (int s = 0; s < (layered ? 1 : 5); s++) {
				id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:depthPass(t, s, layered ? 5 : 0, 0.9)];
				[e setRenderPipelineState:layered ? layers : onlyDepth];
				[e setDepthStencilState:less];
				quad(e, (Quad){ 0.1f + 0.1f * s, 0.1f, 0, 0 }, layered ? 5 : 1);
				[e endEncoding];
			}
			const float *all = run(cb, @"readArray", t, 5, keep), *quads = runQuads(cb, @"quadArray", t, 5, keep);
			const float *some = run(cb, @"readArray", [t newTextureViewWithPixelFormat:D textureType:MTLTextureType2DArray levels:NSMakeRange(0, 1) slices:NSMakeRange(2, 2)], 2, keep);
			const float *one = run(cb, @"readFlat", [t newTextureViewWithPixelFormat:D textureType:MTLTextureType2D levels:NSMakeRange(0, 1) slices:NSMakeRange(3, 1)], 1, keep);
			if (!finish(cb))
				continue;
			checkArray(what, all, 5, 0.1, 0.1, 0.9);
			checkQuads(what, quads, 5, 0.1, 0.1, 0.9);
			checkArray([what stringByAppendingString:@", a view of slices 2 and 3"], some, 2, 0.3, 0.1, 0.9);
			const float flat[4] = { 0.4, 0.9, 0.4, 1 };
			for (int k = 0; k < 4; k++)
				check([NSString stringWithFormat:@"%@, a flat view of slice 3, value %d", what, k], one[k], flat[k]);
		}

		// 3: a cube, a pass a face; 4: in one layered pass; 5: a cube array
		for (int kind = 0; kind < 3; kind++) {
			NSString *what = kind == 0 ? @"a cube, a pass a face" : kind == 1 ? @"a cube in one layered pass" : @"a cube array";
			NSMutableArray *keep = [NSMutableArray array];
			const NSUInteger slices = kind == 2 ? 12 : 6;
			id<MTLTexture> t = depthTexture(kind == 2 ? MTLTextureTypeCubeArray : MTLTextureTypeCube, D, 200, 200, kind == 2 ? 2 : 1);
			id<MTLCommandBuffer> cb = [queue commandBuffer];
			for (NSUInteger s = 0; s < (kind == 1 ? 1 : slices); s++) {
				id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:depthPass(t, s, kind == 1 ? 6 : 0, 0.95)];
				[e setRenderPipelineState:kind == 1 ? layers : onlyDepth];
				[e setDepthStencilState:less];
				quad(e, (Quad){ 0.05f + 0.07f * s, 0.07f, 0, 0 }, kind == 1 ? 6 : 1);
				[e endEncoding];
			}
			const float *r = run(cb, kind == 2 ? @"readCubes" : @"readCube", t, slices, keep);
			const float *quads = kind == 2 ? NULL : runQuads(cb, @"quadCube", t, 6, keep);
			// (of a view of all its faces too: newTextureViewWithPixelFormat: keeps them)
			const float *view = kind == 2 ? NULL : run(cb, @"readCube", [t newTextureViewWithPixelFormat:D], 6, keep);
			if (!finish(cb))
				continue;
			if (kind < 2) {
				checkCube(what, r, 6, 0.05, 0.07, 0.95, 200);
				checkQuads(what, quads, 6, 0.05, 0.07, 0.95);
				checkCube([what stringByAppendingString:@", a view"], view, 6, 0.05, 0.07, 0.95, 200);
			} else
				for (NSUInteger s = 0; s < slices; s++) {
					const float want = 0.05f + 0.07f * s, v[4] = { want, 0.95, 0.35f <= want, 2 };
					for (int k = 0; k < 4; k++)
						check([NSString stringWithFormat:@"%@, slice %lu, value %d", what, s, k], r[8 * s + k], v[k]);
				}
		}

		// 6: colour and depth (and stencil) layers together: a near quad and stencil 1 in layers 1 and 2 of four only, then a far quad in all
		// where nothing is nearer, then one where the stencil is 1
		{
			const MTLPixelFormat C = MTLPixelFormatRGBA32Float;
			MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:C width:150 height:90 mipmapped:NO];
			d.textureType = MTLTextureType2DArray, d.arrayLength = 4, d.usage = MTLTextureUsageRenderTarget, d.storageMode = MTLStorageModePrivate;
			id<MTLTexture> c = [dev newTextureWithDescriptor:d], z = depthTexture(MTLTextureType2DArray, DS, 150, 90, 4);
			id<MTLBuffer> out = [dev newBufferWithLength:4 * 4 * 16 options:MTLResourceStorageModeShared];
			MTLRenderPassDescriptor *p = depthPass(z, 0, 4, 1);
			p.colorAttachments[0].texture = c, p.colorAttachments[0].loadAction = MTLLoadActionClear, p.colorAttachments[0].storeAction = MTLStoreActionStore;
			p.stencilAttachment.texture = z, p.stencilAttachment.loadAction = MTLLoadActionClear, p.stencilAttachment.storeAction = MTLStoreActionStore;
			MTLStencilDescriptor *set = [MTLStencilDescriptor new], *equal = [MTLStencilDescriptor new];
			set.depthStencilPassOperation = MTLStencilOperationReplace;
			equal.stencilCompareFunction = MTLCompareFunctionEqual;
			id<MTLCommandBuffer> cb = [queue commandBuffer];
			id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:p];
			[e setRenderPipelineState:pipeline(@"layered", @"colour", C, DS)];
			[e setStencilReferenceValue:1];
			[e setDepthStencilState:state(MTLCompareFunctionLess, YES, set)];
			quad(e, (Quad){ 0.2, 0, 0, 1, { 1, 0, 0, 0 } }, 2);              // red, left half
			[e setDepthStencilState:less];
			quad(e, (Quad){ 0.5, 0, 1, 0, { 0, 1, 0, 0 } }, 4);              // green, all: behind the red
			[e setDepthStencilState:state(MTLCompareFunctionAlways, NO, equal)];
			quad(e, (Quad){ 0.5, 0, -0.5, 0, { 0, 0, 1, 0 } }, 4);           // blue, the left quarter, where the stencil is 1
			[e endEncoding];
			id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
			for (NSUInteger s = 0; s < 4; s++)
				for (NSUInteger x = 0; x < 3; x++)
					[b copyFromTexture:c sourceSlice:s sourceLevel:0 sourceOrigin:MTLOriginMake((NSUInteger[]){ 10, 60, 120 }[x], 45, 0) sourceSize:MTLSizeMake(1, 1, 1)
					    toBuffer:out destinationOffset:64 * s + 16 * x destinationBytesPerRow:16 destinationBytesPerImage:16];
			[b endEncoding];
			if (finish(cb))
				for (int s = 0; s < 4; s++)
					for (int x = 0; x < 3; x++) {
						const BOOL near = s == 1 || s == 2;
						const int want = near && x == 0 ? 2 : near && x == 1 ? 0 : 1;   // the channel that is 1
						for (int k = 0; k < 3; k++)
							check([NSString stringWithFormat:@"colour, depth and stencil layers: layer %d, place %d, channel %d", s, x, k],
							      ((float *)out.contents)[16 * s + 4 * x + k], k == want);
					}
		}
		printf("depth-array-probe: %d of %d wrong on %s\n", wrong, cases, dev.name.UTF8String);
		return wrong ? 1 : 0;
	}
}
