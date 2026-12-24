// vertex-write-probe: buffer writes from vertex functions, with rasterization off (functions that return nothing, or a position), with no
// fragment function, and beside a picture: every vertex's ids against the CPU's, indexed, instanced and indirect draws, passes with a colour
// texture, a depth texture alone, four samples or nothing attached, and the writes read by a later draw, a kernel, a blit and the CPU. What a
// pipeline without rasterization must leave alone (colour, depth) too, and such pipelines with several viewports set, local arrays in scratch
// memory and out of a binary archive. A vertex may run more than once: only stores that are the same each time
// are checked, and atomics by bits set. Every shader checks its index against its buffer's size. Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/vertex-write-probe.m -o vertex-write-probe
#import <Metal/Metal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"#include <metal_command_buffer>\n"
"using namespace metal;\n"
"struct Commands { command_buffer buffer [[id(0)]]; };\n"
"kernel void encode_quads(uint k [[thread_position_in_grid]], device Commands &c [[buffer(0)]]) {\n"
"  render_command(c.buffer, k).draw_primitives(primitive_type::triangle_strip, 0, 4, 1, 0); }\n"
// where a vertex writes: (instance - baseInstance) * stride + vertex - first, if below room
"struct P { uint first, baseInstance, stride, room; float4 rect; float4 colour; float z; };\n"
"static void put(device uint4 *o, constant P &p, uint4 ids) {\n"
"  uint at = (ids.y - p.baseInstance) * p.stride + ids.x - p.first; if (at < p.room) o[at] = ids; }\n"
"static float4 corner(constant P &p, uint v) { return float4(mix(p.rect.xy, p.rect.zw, float2(v & 1, v >> 1 & 1)), p.z, 1); }\n"
"vertex void ids(uint v [[vertex_id]], uint i [[instance_id]], uint bv [[base_vertex]], uint bi [[base_instance]],\n"
"    constant P &p [[buffer(0)]], device uint4 *o [[buffer(1)]]) { put(o, p, uint4(v, i, bv, bi)); }\n"
"vertex float4 ids_and_position(uint v [[vertex_id]], uint i [[instance_id]], uint bv [[base_vertex]], uint bi [[base_instance]],\n"
"    constant P &p [[buffer(0)]], device uint4 *o [[buffer(1)]]) { put(o, p, uint4(v, i, bv, bi)); return corner(p, v - p.first); }\n"
"struct C { float4 position [[position]]; float4 colour; };\n"
"vertex C ids_and_colour(uint v [[vertex_id]], uint i [[instance_id]], uint bv [[base_vertex]], uint bi [[base_instance]],\n"
"    constant P &p [[buffer(0)]], device uint4 *o [[buffer(1)]]) { put(o, p, uint4(v, i, bv, bi)); return { corner(p, v - p.first), p.colour }; }\n"
"fragment float4 painted(C in [[stage_in]]) { return in.colour; }\n"
"fragment float4 red() { return float4(1, 0, 0, 1); }\n"
"struct In { float3 at [[attribute(0)]]; float2 more [[attribute(1)]]; };\n"
"vertex void feedback(In in [[stage_in]], uint v [[vertex_id]], constant P &p [[buffer(0)]], device float4 *o [[buffer(1)]]) {\n"
"  if (v < p.room) o[v] = float4(in.at * 2, in.more.x + in.more.y); }\n"
"struct A { device uint4 *o; };\n"
"vertex void through_pointer(uint v [[vertex_id]], uint i [[instance_id]], constant P &p [[buffer(0)]], constant A &a [[buffer(1)]]) {\n"
"  put(a.o, p, uint4(v, i, 0, 0)); }\n"
"vertex void bits(uint v [[vertex_id]], constant P &p [[buffer(0)]], device atomic_uint *o [[buffer(1)]]) {\n"
"  if (v / 32 + 1 < p.room) { atomic_fetch_or_explicit(&o[v / 32 + 1], 1u << (v % 32), memory_order_relaxed);\n"
"    atomic_fetch_max_explicit(&o[0], v + 1, memory_order_relaxed); } }\n"
"struct Q { float4 at[4]; float4 colour; };\n"
"vertex void make_quad(uint v [[vertex_id]], constant P &p [[buffer(0)]], device Q &q [[buffer(1)]]) {\n"
"  if (v < 4) q.at[v] = corner(p, v); if (v == 0) q.colour = p.colour; }\n"
"vertex C use_quad(uint v [[vertex_id]], device const Q &q [[buffer(1)]]) { return { q.at[v & 3], q.colour }; }\n"
"vertex void make_arguments(uint v [[vertex_id]], constant uint4 &want [[buffer(0)]], device uint4 &o [[buffer(1)]]) { if (v == 0) o = want; }\n"
"kernel void doubled(uint k [[thread_position_in_grid]], device const uint4 *from [[buffer(0)]], device uint4 *to [[buffer(1)]]) { to[k] = from[k] * 2; }\n"
"struct W { float4 position [[position]]; uint which [[viewport_array_index]]; };\n"
"vertex W counted(uint v [[vertex_id]], uint i [[instance_id]], uint bv [[base_vertex]], uint bi [[base_instance]],\n"
"    constant P &p [[buffer(0)]], device uint4 *o [[buffer(1)]], device atomic_uint &runs [[buffer(2)]]) {\n"
"  put(o, p, uint4(v, i, bv, bi)); atomic_fetch_add_explicit(&runs, 1, memory_order_relaxed); return { corner(p, v - p.first), 1 }; }\n"
"vertex void ids_by_array(uint v [[vertex_id]], uint i [[instance_id]], uint bv [[base_vertex]], uint bi [[base_instance]],\n"
"    constant P &p [[buffer(0)]], device uint4 *o [[buffer(1)]]) {\n"
"  uint a[64]; for (uint k = 0; k < 64; k++) a[k] = k; for (uint k = 0; k < 64; k++) a[(k * p.room + v) & 63] = v + k;\n"
"  put(o, p, uint4(a[(p.room * 5 + v) & 63], i, bv, bi)); }\n"
"fragment void pixels(float4 at [[position]], device uint *o [[buffer(1)]]) { uint2 p = uint2(at.xy); if (p.x < 8 && p.y < 8) o[p.y * 8 + p.x] = p.y * 8 + p.x; }\n";

typedef struct { uint32_t first, baseInstance, stride, room; float rect[4], colour[4], z, pad[3]; } P;
typedef struct { uint32_t v[4]; } U4;
enum { kSize = 64, kRoom = 4096 };
static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLLibrary> gLibrary;
static int gWrong, gCases;

static void result(const char *name, NSString *why)
{
	gCases++, gWrong += why != nil;
	printf("%s %s%s%s\n", why ? "FAIL" : "ok  ", name, why ? ": " : "", why ? why.UTF8String : "");
	fflush(stdout);
}

// Committed and waited for; nil: completed. A command buffer that does not finish ends the probe: nothing after it would.
static NSString *run(id<MTLCommandBuffer> b)
{
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[b addCompletedHandler:^(id<MTLCommandBuffer> x) { dispatch_semaphore_signal(done); }];
	[b commit];
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC))) {
		printf("FAIL a command buffer did not finish in 10 s\n%d of %d cases wrong\n", gWrong + 1, gCases + 1);
		exit(1);
	}
	return b.status == MTLCommandBufferStatusCompleted ? nil : b.error.localizedDescription ?: @"failed";
}

typedef void (^Setup)(MTLRenderPipelineDescriptor *d);
static NSString *gPipelineError;
static id<MTLRenderPipelineState> pipeline(NSString *vertex, NSString *fragment, BOOL raster, Setup more)
{
	NSError *error = nil;
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [gLibrary newFunctionWithName:vertex];
	d.fragmentFunction = fragment ? [gLibrary newFunctionWithName:fragment] : nil;
	d.rasterizationEnabled = raster;
	d.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
	if (more)
		more(d);
	id<MTLRenderPipelineState> p = [gDevice newRenderPipelineStateWithDescriptor:d error:&error];
	gPipelineError = p ? nil : [@"no pipeline: " stringByAppendingString:error.localizedDescription ?: @"no error"];
	return p;
}

static id<MTLTexture> target(MTLPixelFormat f, NSUInteger samples)
{
	MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:f width:kSize height:kSize mipmapped:NO];
	d.textureType = samples > 1 ? MTLTextureType2DMultisample : MTLTextureType2D;
	d.sampleCount = samples, d.storageMode = MTLStorageModePrivate, d.usage = MTLTextureUsageRenderTarget;
	return [gDevice newTextureWithDescriptor:d];
}

// A pass over a new colour texture cleared to blue (samples 0: none) and a new depth texture cleared to 1
static MTLRenderPassDescriptor *pass(NSUInteger samples, BOOL depth)
{
	MTLRenderPassDescriptor *d = [MTLRenderPassDescriptor renderPassDescriptor];
	if (samples) {
		d.colorAttachments[0].texture = target(MTLPixelFormatRGBA8Unorm, samples);
		d.colorAttachments[0].loadAction = MTLLoadActionClear, d.colorAttachments[0].storeAction = MTLStoreActionStore;
		d.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 1, 1);
	}
	if (depth) {
		d.depthAttachment.texture = target(MTLPixelFormatDepth32Float, MAX(samples, 1));
		d.depthAttachment.loadAction = MTLLoadActionClear, d.depthAttachment.storeAction = MTLStoreActionStore, d.depthAttachment.clearDepth = 1;
	}
	return d;
}

static id<MTLBuffer> buffer(NSUInteger bytes)   // shared, every byte 0xff
{
	id<MTLBuffer> b = [gDevice newBufferWithLength:bytes options:MTLResourceStorageModeShared];
	memset(b.contents, 0xff, bytes);
	return b;
}

static id<MTLBuffer> picture(id<MTLCommandBuffer> b, id<MTLTexture> t)
{
	id<MTLBuffer> to = buffer(kSize * 4 * kSize);
	id<MTLBlitCommandEncoder> e = [b blitCommandEncoder];
	[e copyFromTexture:t sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(kSize, kSize, 1) toBuffer:to
	    destinationOffset:0 destinationBytesPerRow:kSize * 4 destinationBytesPerImage:kSize * 4 * kSize];
	[e endEncoding];
	return to;
}

static NSString *allPixels(id<MTLBuffer> b, uint32_t want, const char *what)
{
	for (int k = 0; k < kSize * kSize; k++)
		if (((const uint32_t *)b.contents)[k] != want)
			return [NSString stringWithFormat:@"%s: pixel %d, %d is %08x, not %08x", what, k % kSize, k / kSize, ((const uint32_t *)b.contents)[k], want];
	return nil;
}
static const uint32_t kBlue = 0xffff0000u, kRed = 0xff0000ffu;

// The ids each vertex wrote: `vertices` (sorted or not, repeats allowed) of `instances` instances from baseInstance on, all else untouched
static NSString *wrote(id<MTLBuffer> out, const P *p, const uint32_t *vertices, uint32_t n, uint32_t instances, uint32_t baseVertex)
{
	const uint32_t room = p->room;
	U4 *want = malloc(room * sizeof(U4));
	memset(want, 0xff, room * sizeof(U4));
	for (uint32_t i = 0; i < instances; i++)
		for (uint32_t k = 0; k < n; k++) {
			const uint32_t v = vertices ? vertices[k] : p->first + k, at = i * p->stride + v - p->first;
			if (at < room)
				want[at] = (U4) { { v, p->baseInstance + i, baseVertex, p->baseInstance } };
		}
	NSString *why = nil;
	const U4 *got = out.contents;
	for (uint32_t k = 0; k < room && !why; k++)
		if (memcmp(&got[k], &want[k], sizeof(U4)))
			why = [NSString stringWithFormat:@"slot %u is %x %x %x %x, not %x %x %x %x", k, got[k].v[0], got[k].v[1], got[k].v[2], got[k].v[3], want[k].v[0],
			                                 want[k].v[1], want[k].v[2], want[k].v[3]];
	free(want);
	return why;
}

static P params(uint32_t first, uint32_t baseInstance, uint32_t stride)
{
	return (P) { first, baseInstance, stride, kRoom, { -1, -1, 1, 1 }, { 1, 0, 0, 1 }, 0 };
}

// One draw of `state` in a pass `d` of its own, writing its ids; nil: as expected, a colour texture of one sample all `paint`
typedef void (^Draw)(id<MTLRenderCommandEncoder> e);
static NSString *drawIds(id<MTLRenderPipelineState> state, MTLRenderPassDescriptor *d, P p, const uint32_t *vertices, uint32_t n, uint32_t instances,
                         uint32_t baseVertex, uint32_t paint, Draw draw)
{
	if (!state)
		return gPipelineError;
	id<MTLBuffer> out = buffer(kRoom * sizeof(U4)), pixels = nil;
	id<MTLCommandBuffer> b = [gQueue commandBuffer];
	id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:d];
	[e setRenderPipelineState:state];
	[e setVertexBytes:&p length:sizeof p atIndex:0];
	[e setVertexBuffer:out offset:0 atIndex:1];
	draw(e);
	[e endEncoding];
	if (d.colorAttachments[0].texture.sampleCount == 1)
		pixels = picture(b, d.colorAttachments[0].texture);
	return run(b) ?: wrote(out, &p, vertices, n, instances, baseVertex) ?: pixels ? allPixels(pixels, paint, "the colour texture") : nil;
}

static void idCases(void)
{
	id<MTLRenderPipelineState> ids = pipeline(@"ids", nil, NO, nil);
	result("six points, rasterization off", drawIds(ids, pass(1, NO), params(0, 0, 0), NULL, 6, 1, 0, kBlue, ^(id<MTLRenderCommandEncoder> e) {
		[e drawPrimitives:MTLPrimitiveTypePoint vertexStart:0 vertexCount:6];
	}));
	static const struct { MTLPrimitiveType type; const char *name; } types[] = {
		{ MTLPrimitiveTypePoint, "points" }, { MTLPrimitiveTypeLine, "lines" }, { MTLPrimitiveTypeLineStrip, "a line strip" },
		{ MTLPrimitiveTypeTriangle, "triangles" }, { MTLPrimitiveTypeTriangleStrip, "a triangle strip" },
	};
	for (int t = 0; t < 5; t++) {
		NSString *name = [NSString stringWithFormat:@"%s: 5 instances of 600 vertices from vertex 17, instance 9 on", types[t].name];
		result(name.UTF8String, drawIds(ids, pass(1, NO), params(17, 9, 700), NULL, 600, 5, 17, kBlue, ^(id<MTLRenderCommandEncoder> e) {
			[e drawPrimitives:types[t].type vertexStart:17 vertexCount:600 instanceCount:5 baseInstance:9];
		}));
	}
	// indices with repeats and gaps, out of order; the vertex ids have the base vertex in them
	static uint32_t seen[300];
	id<MTLBuffer> i16 = buffer(4 + 300 * 2), i32 = buffer(300 * 4), strip = buffer(303 * 2);
	for (uint32_t k = 0; k < 300; k++) {
		const uint32_t x = k * 7 % 256 & ~1u;
		((uint16_t *)i16.contents)[2 + k] = (uint16_t)x, ((uint32_t *)i32.contents)[k] = x, seen[k] = 40 + x;
	}
	for (uint32_t k = 0, at = 0; k < 300; k++) {   // strips of 100 between restarts
		if (k == 100 || k == 200)
			((uint16_t *)strip.contents)[at++] = 0xffff;
		((uint16_t *)strip.contents)[at++] = (uint16_t)seen[k] - 40;
	}
	result("16-bit indices, base vertex 40, base instance 3, 4 instances", drawIds(ids, pass(1, NO), params(40, 3, 256), seen, 300, 4, 40, kBlue,
	       ^(id<MTLRenderCommandEncoder> e) {
		[e drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:300 indexType:MTLIndexTypeUInt16 indexBuffer:i16 indexBufferOffset:4
		           instanceCount:4 baseVertex:40 baseInstance:3];
	}));
	result("32-bit indices, base vertex 40", drawIds(ids, pass(1, NO), params(40, 0, 256), seen, 300, 1, 40, kBlue, ^(id<MTLRenderCommandEncoder> e) {
		[e drawIndexedPrimitives:MTLPrimitiveTypePoint indexCount:300 indexType:MTLIndexTypeUInt32 indexBuffer:i32 indexBufferOffset:0
		           instanceCount:1 baseVertex:40 baseInstance:0];
	}));
	result("an indexed strip with restarts", drawIds(ids, pass(1, NO), params(40, 0, 256), seen, 300, 1, 40, kBlue, ^(id<MTLRenderCommandEncoder> e) {
		[e drawIndexedPrimitives:MTLPrimitiveTypeTriangleStrip indexCount:302 indexType:MTLIndexTypeUInt16 indexBuffer:strip indexBufferOffset:0
		           instanceCount:1 baseVertex:40 baseInstance:0];
	}));
	id<MTLBuffer> args = buffer(64);
	const MTLDrawPrimitivesIndirectArguments plain = { 600, 3, 17, 2 };
	const MTLDrawIndexedPrimitivesIndirectArguments indexed = { 300, 4, 2, 40, 3 };
	memcpy(args.contents, &plain, sizeof plain), memcpy((char *)args.contents + 32, &indexed, sizeof indexed);
	result("an indirect draw", drawIds(ids, pass(1, NO), params(17, 2, 700), NULL, 600, 3, 17, kBlue, ^(id<MTLRenderCommandEncoder> e) {
		[e drawPrimitives:MTLPrimitiveTypeTriangle indirectBuffer:args indirectBufferOffset:0];
	}));
	result("an indexed indirect draw", drawIds(ids, pass(1, NO), params(40, 3, 256), seen, 300, 4, 40, kBlue, ^(id<MTLRenderCommandEncoder> e) {
		[e drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexType:MTLIndexTypeUInt16 indexBuffer:i16 indexBufferOffset:0 indirectBuffer:args
		    indirectBufferOffset:32];
	}));
}

// An indirect command buffer of two quads that a kernel encodes, done when this returns; the encoder's pipeline and buffers
static id<MTLIndirectCommandBuffer> encodedQuads(void)
{
	NSError *error = nil;
	MTLIndirectCommandBufferDescriptor *i = [MTLIndirectCommandBufferDescriptor new];
	i.commandTypes = MTLIndirectCommandTypeDraw, i.inheritBuffers = YES, i.inheritPipelineState = YES;
	id<MTLIndirectCommandBuffer> commands = [gDevice newIndirectCommandBufferWithDescriptor:i maxCommandCount:2 options:0];
	id<MTLFunction> f = [gLibrary newFunctionWithName:@"encode_quads"];
	id<MTLComputePipelineState> k = [gDevice newComputePipelineStateWithFunction:f error:&error];
	id<MTLArgumentEncoder> a = [f newArgumentEncoderWithBufferIndex:0];
	id<MTLBuffer> memory = [gDevice newBufferWithLength:a.encodedLength options:MTLResourceStorageModeShared];
	[a setArgumentBuffer:memory offset:0];
	[a setIndirectCommandBuffer:commands atIndex:0];
	id<MTLCommandBuffer> b = [gQueue commandBuffer];
	id<MTLComputeCommandEncoder> e = [b computeCommandEncoder];
	[e setComputePipelineState:k];
	[e setBuffer:memory offset:0 atIndex:0];
	[e useResource:commands usage:MTLResourceUsageWrite];
	[e dispatchThreads:MTLSizeMake(2, 1, 1) threadsPerThreadgroup:MTLSizeMake(2, 1, 1)];
	[e endEncoding];
	return k && !run(b) ? commands : nil;
}

static void passCases(void)
{
	const Draw quad = ^(id<MTLRenderCommandEncoder> e) { [e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4]; };
	const Draw noScissor = ^(id<MTLRenderCommandEncoder> e) { [e setScissorRect:(MTLScissorRect) { 0, 0, 0, 0 }], quad(e); };
	const Setup noColour = ^(MTLRenderPipelineDescriptor *d) { d.colorAttachments[0].pixelFormat = MTLPixelFormatInvalid; };
	const Setup depthOnly = ^(MTLRenderPipelineDescriptor *d) {
		d.colorAttachments[0].pixelFormat = MTLPixelFormatInvalid, d.depthAttachmentPixelFormat = MTLPixelFormatDepth32Float; };
	const Setup withDepth = ^(MTLRenderPipelineDescriptor *d) { d.depthAttachmentPixelFormat = MTLPixelFormatDepth32Float; };
	const Setup four = ^(MTLRenderPipelineDescriptor *d) { d.rasterSampleCount = 4; };
	const P p = params(0, 0, 0);
	MTLRenderPassDescriptor *bare = [MTLRenderPassDescriptor renderPassDescriptor];
	bare.renderTargetWidth = bare.renderTargetHeight = 8, bare.defaultRasterSampleCount = 1;
	result("a pass without attachments", drawIds(pipeline(@"ids", nil, NO, noColour), bare, p, NULL, 4, 1, 0, 0, quad));
	result("a pass with a depth texture alone", drawIds(pipeline(@"ids", nil, NO, depthOnly), pass(0, YES), p, NULL, 4, 1, 0, 0, quad));
	result("a pass of four samples", drawIds(pipeline(@"ids", nil, NO, four), pass(4, NO), p, NULL, 4, 1, 0, 0, quad));
	result("a position returned, rasterization off: nothing drawn", drawIds(pipeline(@"ids_and_position", nil, NO, nil), pass(1, NO), p, NULL, 4, 1, 0, kBlue, quad));
	result("the same with a fragment function", drawIds(pipeline(@"ids_and_position", @"red", NO, nil), pass(1, NO), p, NULL, 4, 1, 0, kBlue, quad));
	result("the same with a value between the stages", drawIds(pipeline(@"ids_and_colour", @"painted", NO, nil), pass(1, NO), p, NULL, 4, 1, 0, kBlue, quad));
	result("rasterization on, no fragment function", drawIds(pipeline(@"ids_and_position", nil, YES, nil), pass(1, NO), p, NULL, 4, 1, 0, kBlue, quad));
	result("rasterization on: written and drawn", drawIds(pipeline(@"ids_and_colour", @"painted", YES, nil), pass(1, NO), p, NULL, 4, 1, 0, kRed, quad));
	result("an empty scissor, rasterization off", drawIds(pipeline(@"ids", nil, NO, nil), pass(1, NO), p, NULL, 4, 1, 0, kBlue, noScissor));
	result("an empty scissor, rasterization on", drawIds(pipeline(@"ids_and_colour", @"painted", YES, nil), pass(1, NO), p, NULL, 4, 1, 0, kBlue, noScissor));

	// The depth: a quad at 0 with rasterization off leaves it alone, one with it on and no fragment function writes it; a quad at 0.5 tells
	MTLDepthStencilDescriptor *dd = [MTLDepthStencilDescriptor new];
	dd.depthCompareFunction = MTLCompareFunctionLess, dd.depthWriteEnabled = YES;
	id<MTLDepthStencilState> less = [gDevice newDepthStencilStateWithDescriptor:dd];
	id<MTLRenderPipelineState> paint = pipeline(@"ids_and_colour", @"painted", YES, withDepth);
	for (int raster = 0; raster < 2 && paint; raster++) {
		id<MTLRenderPipelineState> front = pipeline(@"ids_and_position", nil, raster, withDepth);
		P behind = p;
		behind.z = 0.5f, behind.first = 100;
		result(raster ? "no fragment function: the depth written" : "rasterization off: the depth left alone",
		       drawIds(front, pass(1, YES), p, NULL, 4, 1, 0, raster ? kBlue : kRed, ^(id<MTLRenderCommandEncoder> e) {
			[e setDepthStencilState:less];
			quad(e);
			[e setRenderPipelineState:paint];
			[e setVertexBytes:&behind length:sizeof behind atIndex:0];
			[e setVertexBuffer:buffer(kRoom * sizeof(U4)) offset:0 atIndex:1];
			[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:100 vertexCount:4];
		}));
	}

	// Nothing attached, rasterization on: a fragment function that writes memory runs for the pass's 8 x 8 pixels
	id<MTLRenderPipelineState> cover = pipeline(@"ids_and_position", @"pixels", YES, ^(MTLRenderPipelineDescriptor *d) {
		d.colorAttachments[0].pixelFormat = MTLPixelFormatInvalid, d.supportIndirectCommandBuffers = YES; });
	id<MTLIndirectCommandBuffer> commands = encodedQuads();
	for (int encoded = 0; encoded < 2; encoded++) {
		id<MTLBuffer> pixels = buffer(65 * 4);
		NSString *why = encoded && !commands ? @"no indirect command buffer" : drawIds(cover, bare, p, NULL, 4, 1, 0, 0, ^(id<MTLRenderCommandEncoder> e) {
			[e setFragmentBuffer:pixels offset:0 atIndex:1];
			if (encoded)
				[e executeCommandsInBuffer:commands withRange:NSMakeRange(0, 1)];
			else
				quad(e);
		});
		for (uint32_t k = 0; k < 65 && !why; k++)
			if (((const uint32_t *)pixels.contents)[k] != (k < 64 ? k : ~0u))
				why = [NSString stringWithFormat:@"pixel %u wrote %x", k, ((const uint32_t *)pixels.contents)[k]];
		result(encoded ? "the same, the draw encoded by a kernel" : "a pass without attachments, its pixels' writes", why);
	}
}

static void readerCases(void)
{
	id<MTLRenderPipelineState> ids = pipeline(@"ids", nil, NO, nil);
	NSError *error = nil;
	id<MTLComputePipelineState> doubled = [gDevice newComputePipelineStateWithFunction:[gLibrary newFunctionWithName:@"doubled"] error:&error];
	for (int private = 0; private < 2; private++) {   // read by a kernel and by a blit of the same command buffer, 100000 vertices
		enum { kMany = 100000 };
		P p = params(0, 0, 0);
		p.room = kMany;
		id<MTLBuffer> out = private ? [gDevice newBufferWithLength:kMany * sizeof(U4) options:MTLResourceStorageModePrivate] : buffer(kMany * sizeof(U4));
		id<MTLBuffer> twice = buffer(kMany * sizeof(U4)), copy = buffer(kMany * sizeof(U4));
		id<MTLCommandBuffer> b = [gQueue commandBuffer];
		id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:pass(1, NO)];
		[e setRenderPipelineState:ids];
		[e setVertexBytes:&p length:sizeof p atIndex:0];
		[e setVertexBuffer:out offset:0 atIndex:1];
		[e drawPrimitives:MTLPrimitiveTypePoint vertexStart:0 vertexCount:kMany];
		[e endEncoding];
		id<MTLComputeCommandEncoder> c = [b computeCommandEncoder];
		[c setComputePipelineState:doubled];
		[c setBuffer:out offset:0 atIndex:0], [c setBuffer:twice offset:0 atIndex:1];
		[c dispatchThreads:MTLSizeMake(kMany, 1, 1) threadsPerThreadgroup:MTLSizeMake(64, 1, 1)];
		[c endEncoding];
		id<MTLBlitCommandEncoder> blit = [b blitCommandEncoder];
		[blit copyFromBuffer:out sourceOffset:0 toBuffer:copy destinationOffset:0 size:kMany * sizeof(U4)];
		[blit endEncoding];
		NSString *why = !ids ? gPipelineError : run(b);
		for (uint32_t k = 0; k < kMany && !why; k++) {
			const U4 *t = (const U4 *)twice.contents + k, *g = (const U4 *)copy.contents + k;
			if (t->v[0] != 2 * k || t->v[1] || g->v[0] != k || g->v[1])
				why = [NSString stringWithFormat:@"vertex %u: the kernel read %x (doubled), the blit %x", k, t->v[0], g->v[0]];
		}
		result(private ? "100000 vertices into a private buffer, read by a kernel and a blit" : "100000 vertices, read by a kernel and a blit", why);
	}

	// Each cell's quad and colour are made by one draw and used by the next, all through the same few bytes: a draw that did not wait for the
	// one before it paints another cell
	{
		id<MTLRenderPipelineState> make = pipeline(@"make_quad", nil, NO, nil), use = pipeline(@"use_quad", @"painted", YES, nil);
		id<MTLBuffer> q = buffer(80);
		memset(q.contents, 0, q.length);   // (quads of no size where nothing is written)
		id<MTLCommandBuffer> b = [gQueue commandBuffer];
		MTLRenderPassDescriptor *d = pass(1, NO);
		id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:d];
		for (int k = 0; k < 256 && make && use; k++) {   // cells of 4 x 4 pixels
			const float x = (float)(k % 16) / 8 - 1, y = 1 - (float)(k / 16) / 8;
			const P p = { 0, 0, 0, 4, { x, y - 0.125f, x + 0.125f, y }, { (float)k / 255, (float)(255 - k) / 255, 0, 1 }, 0 };
			[e setRenderPipelineState:make];
			[e setVertexBytes:&p length:sizeof p atIndex:0];
			[e setVertexBuffer:q offset:0 atIndex:1];
			[e drawPrimitives:MTLPrimitiveTypePoint vertexStart:0 vertexCount:4];
			[e memoryBarrierWithScope:MTLBarrierScopeBuffers afterStages:MTLRenderStageVertex beforeStages:MTLRenderStageVertex];
			[e setRenderPipelineState:use];
			[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
			[e memoryBarrierWithScope:MTLBarrierScopeBuffers afterStages:MTLRenderStageVertex beforeStages:MTLRenderStageVertex];
		}
		[e endEncoding];
		id<MTLBuffer> pixels = picture(b, d.colorAttachments[0].texture);
		NSString *why = make && use ? run(b) : @"no pipeline";
		for (uint32_t at = 0; at < kSize * kSize && !why; at++) {
			const uint32_t k = at / kSize / 4 * 16 + at % kSize / 4, want = 0xff000000u | (255 - k) << 8 | k, got = ((const uint32_t *)pixels.contents)[at];
			if (got != want)
				why = [NSString stringWithFormat:@"cell %u is %08x, not %08x", k, got, want];
		}
		result("256 quads made by one draw and drawn by the next", why);
	}

	// An indirect draw's arguments made by a vertex function: in the pass before, then again in the same pass
	{
		id<MTLRenderPipelineState> make = pipeline(@"make_arguments", nil, NO, nil);
		id<MTLBuffer> args = buffer(16), first = buffer(kRoom * sizeof(U4)), second = buffer(kRoom * sizeof(U4));
		const uint32_t old[4] = { 3, 1, 0, 0 }, one[4] = { 60, 2, 5, 0 }, two[4] = { 90, 1, 8, 1 };
		memcpy(args.contents, old, sizeof old);
		const P p1 = params(5, 0, 100), p2 = params(8, 1, 100);
		id<MTLCommandBuffer> b = [gQueue commandBuffer];
		id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:pass(1, NO)];
		if (make && ids) {
			[e setRenderPipelineState:make];
			[e setVertexBytes:one length:16 atIndex:0], [e setVertexBuffer:args offset:0 atIndex:1];
			[e drawPrimitives:MTLPrimitiveTypePoint vertexStart:0 vertexCount:1];
			[e endEncoding];
			e = [b renderCommandEncoderWithDescriptor:pass(1, NO)];
			[e setRenderPipelineState:ids];
			[e setVertexBytes:&p1 length:sizeof p1 atIndex:0], [e setVertexBuffer:first offset:0 atIndex:1];
			[e drawPrimitives:MTLPrimitiveTypePoint indirectBuffer:args indirectBufferOffset:0];
			[e setRenderPipelineState:make];
			[e setVertexBytes:two length:16 atIndex:0], [e setVertexBuffer:args offset:0 atIndex:1];
			[e drawPrimitives:MTLPrimitiveTypePoint vertexStart:0 vertexCount:1];
			[e memoryBarrierWithScope:MTLBarrierScopeBuffers afterStages:MTLRenderStageVertex beforeStages:MTLRenderStageVertex];
			[e setRenderPipelineState:ids];
			[e setVertexBytes:&p2 length:sizeof p2 atIndex:0], [e setVertexBuffer:second offset:0 atIndex:1];
			[e drawPrimitives:MTLPrimitiveTypePoint indirectBuffer:args indirectBufferOffset:0];
		}
		[e endEncoding];
		result("indirect arguments made by a vertex function", !make || !ids ? @"no pipeline"
		       : run(b) ?: wrote(first, &p1, NULL, 60, 2, 5) ?: wrote(second, &p2, NULL, 90, 1, 8));
	}
}

static void otherCases(void)
{
	{   // a vertex descriptor's attributes, as transform feedback has them
		enum { kPoints = 1000 };
		id<MTLRenderPipelineState> state = pipeline(@"feedback", nil, NO, ^(MTLRenderPipelineDescriptor *d) {
			MTLVertexDescriptor *v = [MTLVertexDescriptor vertexDescriptor];
			v.attributes[0].format = MTLVertexFormatFloat3, v.attributes[0].bufferIndex = 2;
			v.attributes[1].format = MTLVertexFormatFloat2, v.attributes[1].bufferIndex = 2, v.attributes[1].offset = 12;
			v.layouts[2].stride = 20;
			d.vertexDescriptor = v;
		});
		id<MTLBuffer> in = buffer(kPoints * 20), out = buffer((kPoints + 1) * 16);
		for (int k = 0; k < kPoints * 5; k++)
			((float *)in.contents)[k] = (float)(k * 3 % 4001) / 4;
		P p = params(0, 0, 0);
		p.room = kPoints + 1;
		id<MTLCommandBuffer> b = [gQueue commandBuffer];
		id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:pass(1, NO)];
		if (state) {
			[e setRenderPipelineState:state];
			[e setVertexBytes:&p length:sizeof p atIndex:0];
			[e setVertexBuffer:out offset:0 atIndex:1], [e setVertexBuffer:in offset:0 atIndex:2];
			[e drawPrimitives:MTLPrimitiveTypePoint vertexStart:0 vertexCount:kPoints];
		}
		[e endEncoding];
		NSString *why = state ? run(b) : gPipelineError;
		for (int k = 0; k < kPoints && !why; k++) {
			const float *f = (const float *)in.contents + 5 * k, want[4] = { f[0] * 2, f[1] * 2, f[2] * 2, f[3] + f[4] }, *g = (const float *)out.contents + 4 * k;
			if (memcmp(g, want, sizeof want))
				why = [NSString stringWithFormat:@"vertex %d: %g %g %g %g, not %g %g %g %g", k, g[0], g[1], g[2], g[3], want[0], want[1], want[2], want[3]];
		}
		if (!why && ((const uint32_t *)out.contents)[4 * kPoints] != ~0u)
			why = @"written past the last vertex";
		result("1000 vertices' attributes, transformed", why);
	}
	{   // the buffer's address in another buffer
		id<MTLRenderPipelineState> state = pipeline(@"through_pointer", nil, NO, nil);
		id<MTLBuffer> out = buffer(kRoom * sizeof(U4)), twice = buffer(600 * sizeof(U4));
		const uint64_t address = out.gpuAddress;
		const P p = params(0, 0, 0);
		id<MTLCommandBuffer> b = [gQueue commandBuffer];
		id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:pass(1, NO)];
		if (state && address) {
			[e setRenderPipelineState:state];
			[e setVertexBytes:&p length:sizeof p atIndex:0], [e setVertexBytes:&address length:8 atIndex:1];
			[e useResource:out usage:MTLResourceUsageWrite stages:MTLRenderStageVertex];
			[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:600];
		}
		[e endEncoding];
		id<MTLComputeCommandEncoder> c = [b computeCommandEncoder];
		[c setComputePipelineState:[gDevice newComputePipelineStateWithFunction:[gLibrary newFunctionWithName:@"doubled"] error:nil]];
		[c setBuffer:out offset:0 atIndex:0], [c setBuffer:twice offset:0 atIndex:1];
		[c dispatchThreads:MTLSizeMake(600, 1, 1) threadsPerThreadgroup:MTLSizeMake(64, 1, 1)];
		[c endEncoding];
		NSString *why = state && address ? run(b) ?: wrote(out, &p, NULL, 600, 1, 0) : gPipelineError ?: @"no address";
		for (uint32_t k = 0; k < 600 && !why; k++)
			if (((const U4 *)twice.contents)[k].v[0] != 2 * k)
				why = [NSString stringWithFormat:@"the kernel read vertex %u as %x (doubled)", k, ((const U4 *)twice.contents)[k].v[0]];
		result("through a pointer in an argument buffer", why);
	}
	{   // atomics whose result does not depend on how often a vertex runs
		id<MTLRenderPipelineState> state = pipeline(@"bits", nil, NO, nil);
		id<MTLBuffer> out = [gDevice newBufferWithLength:130 * 4 options:MTLResourceStorageModeShared];
		memset(out.contents, 0, out.length);
		P p = params(0, 0, 0);
		p.room = 129;
		id<MTLCommandBuffer> b = [gQueue commandBuffer];
		id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:pass(1, NO)];
		if (state) {
			[e setRenderPipelineState:state];
			[e setVertexBytes:&p length:sizeof p atIndex:0], [e setVertexBuffer:out offset:0 atIndex:1];
			[e drawPrimitives:MTLPrimitiveTypePoint vertexStart:0 vertexCount:4000];
		}
		[e endEncoding];
		NSString *why = state ? run(b) : gPipelineError;
		const uint32_t *got = out.contents;
		for (uint32_t k = 0; k < 130 && !why; k++) {
			const uint32_t want = k == 0 ? 4000 : k <= 125 ? ~0u : 0;
			if (got[k] != want)
				why = [NSString stringWithFormat:@"word %u is %08x, not %08x", k, got[k], want];
		}
		result("atomic or and max of 4000 vertices", why);
	}
	// A vertex function that picks its viewport has a draw run once for each viewport set; with rasterization off, once in all. (An atomic
	// count of the runs: a vertex may run more than once, but not a time for each of three viewports.)
	for (int raster = 0; raster < 2; raster++) {
		id<MTLRenderPipelineState> state = pipeline(@"counted", @"red", raster, nil);
		id<MTLBuffer> runs = [gDevice newBufferWithLength:4 options:MTLResourceStorageModeShared];
		*(uint32_t *)runs.contents = 0;
		const uint32_t n = raster ? 4 : 600;
		NSString *why = drawIds(state, pass(1, NO), params(0, 0, 0), NULL, n, 1, 0, raster ? kRed : kBlue, ^(id<MTLRenderCommandEncoder> e) {
			const MTLViewport views[3] = { { 0, 0, 1, 1, 0, 1 }, { 0, 0, kSize, kSize, 0, 1 }, { 0, 0, 2, 2, 0, 1 } };
			[e setViewports:views count:3];
			[e setVertexBuffer:runs offset:0 atIndex:2];
			[e drawPrimitives:raster ? MTLPrimitiveTypeTriangleStrip : MTLPrimitiveTypePoint vertexStart:0 vertexCount:n];
		});
		const uint32_t ran = *(const uint32_t *)runs.contents;
		if (!why && (ran < n || (!raster && ran >= 2 * n)))
			why = [NSString stringWithFormat:@"%u runs of %u vertices", ran, n];
		result(raster ? "three viewports, rasterization on: written, drawn into the one picked" : "three viewports, rasterization off: one run", why);
	}
	{   // the vertex id by way of a local array indexed at run time
		id<MTLRenderPipelineState> state = pipeline(@"ids_by_array", nil, NO, nil);
		const P p = params(63, 0, 700);   // (room is 4096: every k writes entry v & 63, v + 63 last; the slot is that less 63)
		NSString *why = state ? nil : gPipelineError;
		id<MTLBuffer> out = buffer(kRoom * sizeof(U4));
		if (state) {
			id<MTLCommandBuffer> b = [gQueue commandBuffer];
			id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:pass(1, NO)];
			[e setRenderPipelineState:state];
			[e setVertexBytes:&p length:sizeof p atIndex:0], [e setVertexBuffer:out offset:0 atIndex:1];
			[e drawPrimitives:MTLPrimitiveTypePoint vertexStart:0 vertexCount:600 instanceCount:3];
			[e endEncoding];
			why = run(b);
		}
		for (uint32_t k = 0; k < kRoom && !why; k++) {
			const uint32_t v = k % 700, i = k / 700, *got = ((const U4 *)out.contents)[k].v;
			const BOOL written = i < 3 && v < 600;
			const uint32_t want[4] = { written ? v + 63 : ~0u, written ? i : ~0u, written ? 0 : ~0u, written ? 0 : ~0u };
			if (memcmp(got, want, sizeof want))
				why = [NSString stringWithFormat:@"slot %u is %x %x %x %x, not %x %x %x %x", k, got[0], got[1], got[2], got[3], want[0], want[1], want[2], want[3]];
		}
		result("a vertex function with a local array of 256 bytes", why);
	}
	{   // archived with rasterization off, then found, no miss allowed
		NSError *error = nil;
		id<MTLBinaryArchive> archive = [gDevice newBinaryArchiveWithDescriptor:[MTLBinaryArchiveDescriptor new] error:&error];
		MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
		d.vertexFunction = [gLibrary newFunctionWithName:@"ids"];
		d.rasterizationEnabled = NO;
		d.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
		id<MTLRenderPipelineState> state = nil;
		if ([archive addRenderPipelineFunctionsWithDescriptor:d error:&error]) {
			d.binaryArchives = @[ archive ];
			state = [gDevice newRenderPipelineStateWithDescriptor:d options:MTLPipelineOptionFailOnBinaryArchiveMiss reflection:nil error:&error];
		}
		gPipelineError = error.localizedDescription ?: @"no pipeline";
		result("out of a binary archive", drawIds(state, pass(1, NO), params(0, 0, 0), NULL, 600, 1, 0, kBlue, ^(id<MTLRenderCommandEncoder> e) {
			[e drawPrimitives:MTLPrimitiveTypePoint vertexStart:0 vertexCount:600];
		}));
	}
	{   // no vertex function: an error, not a pipeline
		NSError *error = nil;
		MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
		d.rasterizationEnabled = NO;
		id<MTLRenderPipelineState> state = [gDevice newRenderPipelineStateWithDescriptor:d error:&error];
		result("no vertex function: refused", state ? @"a pipeline" : error ? nil : @"no error");
	}
}

int main(void)
{
	@autoreleasepool {
		NSError *error = nil;
		gDevice = MTLCreateSystemDefaultDevice(), gQueue = [gDevice newCommandQueue];
		gLibrary = [gDevice newLibraryWithSource:kSource options:nil error:&error];
		if (!gLibrary) {
			printf("FAIL no library: %s\n1 of 1 cases wrong\n", error.localizedDescription.UTF8String);
			return 1;
		}
		idCases();
		passCases();
		readerCases();
		otherCases();
		printf("%d of %d cases wrong\n", gWrong, gCases);
	}
	return gWrong != 0;
}
