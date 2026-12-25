// Indirect command buffers that shaders encode into (metal_command_buffer): dispatches and draws encoded by a kernel, wholly or over what the
// CPU encoded, reset and copied by a blit encoder and by the shader, and executed in the same command buffer. Everything that ran is compared
// with what the encoding says, and so are the visibility results of the draws. Right on Apple's GPUs too, but for 3 cases on an M5: the
// colour of an ordinary draw (tile 63) after commands that were all reset. Any argument: times many draws instead.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/shader-icb-probe.m -o shader-icb-probe
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

static NSString *const kSource = @"#include <metal_stdlib>\n#include <metal_command_buffer>\nusing namespace metal;\n"
"struct Cmds { command_buffer cb [[id(0)]]; };\n"
"struct Kernels { array<compute_pipeline_state, 2> p [[id(0)]]; };\n"
"struct Renders { array<render_pipeline_state, 2> p [[id(0)]]; };\n"
"kernel void one(device uint *o [[buffer(0)]], constant uint &v [[buffer(3)]], uint i [[thread_position_in_grid]]) { o[i] = v + i; }\n"
"kernel void two(device uint *o [[buffer(0)]], constant uint &v [[buffer(3)]], threadgroup uint *t [[threadgroup(1)]], uint i [[thread_position_in_grid]], uint l [[thread_index_in_threadgroup]])\n"
"{ t[l] = l; threadgroup_barrier(mem_flags::mem_threadgroup); o[i] = v * 3 + t[7 - l]; }\n"
// all of a dispatch set here
"kernel void encodeAll(uint i [[thread_position_in_grid]], device Cmds &a [[buffer(0)]], device Kernels &k [[buffer(1)]], device uint *o [[buffer(2)]], constant uint *v [[buffer(3)]], constant uint &keep [[buffer(4)]], device uint *size [[buffer(5)]])\n"
"{ if (i == 0) *size = a.cb.size(); compute_command c(a.cb, i); if (!(keep >> (i & 31) & 1)) { c.reset(); return; }\n"
"  c.set_compute_pipeline_state(k.p[i & 1]); c.set_kernel_buffer(o + 8 * i, 0); c.set_kernel_buffer(v + i, 3); c.set_barrier();\n"
"  if (i & 1) { c.set_threadgroup_memory_length(32, 1); c.concurrent_dispatch_threadgroups(uint3(1), uint3(8, 1, 1)); }\n"
"  else c.concurrent_dispatch_threads(uint3(5, 1, 1), uint3(8, 1, 1)); }\n"
// the dispatch only
"kernel void encodeGrid(uint i [[thread_position_in_grid]], device Cmds &a [[buffer(0)]], constant uint &keep [[buffer(4)]])\n"
"{ if (keep >> (i & 31) & 1) { compute_command c(a.cb, i); c.concurrent_dispatch_threads(uint3(5, 1, 1), uint3(8, 1, 1)); } }\n"
"kernel void copyUp(uint i [[thread_position_in_grid]], device Cmds &a [[buffer(0)]], device Cmds &from [[buffer(1)]], device uint *o [[buffer(2)]])\n"
"{ compute_command s(from.cb, i), c(a.cb, 31 - i); c.copy_command(s); c.set_kernel_buffer(o + 8 * (31 - i), 0); }\n"
"struct V { float4 at [[position]]; float4 c; };\n"
"vertex V vs(uint v [[vertex_id]], uint n [[instance_id]], device const float2 *p [[buffer(0)]], constant float4 *c [[buffer(1)]]) { return { float4(p[v], 0, 1), c[n] }; }\n"
"fragment float4 fs(V in [[stage_in]], constant float &m [[buffer(2)]]) { return in.c * m; }\n"
"fragment float4 fsBlue(V in [[stage_in]], constant float &m [[buffer(2)]]) { return float4(in.c.rg * m, 1, 1); }\n"
"struct D { device Cmds *a; device Renders *r; device const float2 *p; constant float4 *c; constant float *m; device const ushort *i16; device const uint *i32; uint keep, mode; };\n"
// mode 0: everything, 1: the draw only (pipeline and buffers from the CPU's encoding or the encoder)
"static void encode(uint i, command_buffer cb, constant D &d) { render_command c(cb, i); if (!(d.keep >> (i & 31) & 1)) { c.reset(); return; }\n"
"  if (d.mode == 0) { c.set_render_pipeline_state(d.r->p[i >> 3 & 1]); c.set_vertex_buffer(d.p, 0); c.set_vertex_buffer(d.c, 1); c.set_fragment_buffer(d.m, 2); }\n"
"  switch (i % 3) { case 0: c.draw_primitives(primitive_type::triangle, 6 * i, 6, 1, i); break;\n"
"  case 1: c.draw_indexed_primitives(primitive_type::triangle, 6, d.i16 + 6, 1, 6 * i, i); break;\n"
"  default: c.draw_indexed_primitives(primitive_type::triangle, 6, d.i32, 1, 6 * i, i); } }\n"
"kernel void encodeDraws(uint i [[thread_position_in_grid]], constant D &d [[buffer(0)]]) { encode(i, d.a->cb, d); }\n"
"kernel void writeRange(device uint *r [[buffer(0)]]) { r[0] = 8; r[1] = 16; }\n";

static int wrong, cases;
static void check(BOOL ok, NSString *what)
{
	cases++;
	if (!ok && wrong++ < 40)
		printf("wrong: %s\n", what.UTF8String);
}
static id<MTLDevice> dev;
static id<MTLCommandQueue> queue;
static id<MTLLibrary> lib;
static id<MTLFunction> fn(NSString *name) { return [lib newFunctionWithName:name]; }
static id<MTLComputePipelineState> kernelFor(NSString *name)
{
	MTLComputePipelineDescriptor *d = [MTLComputePipelineDescriptor new];
	d.computeFunction = fn(name);
	d.supportIndirectCommandBuffers = YES;
	NSError *e = nil;
	id<MTLComputePipelineState> p = [dev newComputePipelineStateWithDescriptor:d options:0 reflection:nil error:&e];
	if (!p)
		printf("no pipeline %s: %s\n", name.UTF8String, e.localizedDescription.UTF8String);
	return p;
}
static id<MTLRenderPipelineState> renderFor(NSString *fragment)
{
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = fn(@"vs"), d.fragmentFunction = fn(fragment);
	d.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
	d.supportIndirectCommandBuffers = YES;
	NSError *e = nil;
	id<MTLRenderPipelineState> p = [dev newRenderPipelineStateWithDescriptor:d error:&e];
	if (!p)
		printf("no pipeline %s: %s\n", fragment.UTF8String, e.localizedDescription.UTF8String);
	return p;
}
static id<MTLBuffer> shared(NSUInteger bytes) { return [dev newBufferWithLength:bytes options:MTLResourceStorageModeShared]; }
static id<MTLIndirectCommandBuffer> commands(MTLIndirectCommandType types, NSUInteger n, BOOL pipeline, BOOL buffers)
{
	MTLIndirectCommandBufferDescriptor *d = [MTLIndirectCommandBufferDescriptor new];
	d.commandTypes = types;
	d.inheritPipelineState = pipeline, d.inheritBuffers = buffers;
	d.maxVertexBufferBindCount = 4, d.maxFragmentBufferBindCount = 4, d.maxKernelBufferBindCount = 4;
	return [dev newIndirectCommandBufferWithDescriptor:d maxCommandCount:n options:MTLResourceStorageModeShared];
}
// the argument buffer of a Cmds, by Metal's encoder or written as Tier 2 has it
static id<MTLBuffer> handleOf(id<MTLIndirectCommandBuffer> icb, NSString *function, BOOL encoder)
{
	id<MTLBuffer> b = shared(256);
	if (encoder) {
		id<MTLArgumentEncoder> e = [fn(function) newArgumentEncoderWithBufferIndex:0];
		[e setArgumentBuffer:b offset:0];
		[e setIndirectCommandBuffer:icb atIndex:0];
	} else {
		*(MTLResourceID *)b.contents = icb.gpuResourceID;
	}
	return b;
}
static void finish(id<MTLCommandBuffer> cb, NSString *what)
{
	[cb commit];
	[cb waitUntilCompleted];
	check(!cb.error, [what stringByAppendingFormat:@": %@", cb.error.localizedDescription]);
}

static void dispatches(uint32_t keep, BOOL encoder, int how)   // how 0: all by the kernel, 1: its grid only, 2: copied by the shader, 3: by a blit
{
	enum { N = 32 };
	const BOOL mixed = how == 1;
	NSString *const what = [NSString stringWithFormat:@"dispatches keep %08x encoder %d how %d", keep, encoder, how];
	id<MTLComputePipelineState> one = kernelFor(@"one"), two = kernelFor(@"two"), all = kernelFor(mixed ? @"encodeGrid" : @"encodeAll"), up = kernelFor(@"copyUp");
	if (!one || !two || !all || !up)
		return check(NO, what);
	id<MTLIndirectCommandBuffer> icb = commands(MTLIndirectCommandTypeConcurrentDispatch | MTLIndirectCommandTypeConcurrentDispatchThreads, N, NO, NO), to = nil;
	id<MTLBuffer> out = shared(N * 32), values = shared(N * 4), kernels = shared(64), size = shared(4), at = handleOf(icb, @"encodeAll", encoder);
	for (uint32_t i = 0; i < N; i++)
		((uint32_t *)values.contents)[i] = 1000 * (i + 1);
	((MTLResourceID *)kernels.contents)[0] = one.gpuResourceID, ((MTLResourceID *)kernels.contents)[1] = two.gpuResourceID;
	memset(out.contents, 0xff, out.length);
	for (uint32_t i = 0; mixed && i < N; i++) {
		id<MTLIndirectComputeCommand> c = [icb indirectComputeCommandAtIndex:i];
		[c setComputePipelineState:one];
		[c setKernelBuffer:out offset:32 * i atIndex:0];
		[c setKernelBuffer:values offset:4 * i atIndex:3];
	}
	id<MTLCommandBuffer> cb = [queue commandBuffer];
	if (!mixed) {
		id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
		[b resetCommandsInBuffer:icb withRange:NSMakeRange(0, N)];
		[b endEncoding];
	}
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	[e setComputePipelineState:all];
	[e setBuffer:at offset:0 atIndex:0];
	[e setBuffer:kernels offset:0 atIndex:1];
	[e setBuffer:out offset:0 atIndex:2];
	[e setBuffer:values offset:0 atIndex:3];
	[e setBytes:&keep length:4 atIndex:4];
	[e setBuffer:size offset:0 atIndex:5];
	[e useResource:icb usage:MTLResourceUsageWrite];
	[e dispatchThreads:MTLSizeMake(N, 1, 1) threadsPerThreadgroup:MTLSizeMake(8, 1, 1)];
	if (how >= 2)
		to = commands(MTLIndirectCommandTypeConcurrentDispatch | MTLIndirectCommandTypeConcurrentDispatchThreads, N, NO, NO);
	if (how == 2) {   // the commands in the other order, each onto its new place's memory
		[e setComputePipelineState:up];
		[e setBuffer:handleOf(to, @"encodeAll", !encoder) offset:0 atIndex:0];
		[e setBuffer:at offset:0 atIndex:1];
		[e useResource:to usage:MTLResourceUsageWrite];
		[e dispatchThreads:MTLSizeMake(N, 1, 1) threadsPerThreadgroup:MTLSizeMake(8, 1, 1)];
	}
	[e endEncoding];
	if (how == 3) {   // the upper half onto the lower
		id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
		[b copyIndirectCommandBuffer:icb sourceRange:NSMakeRange(16, 16) destination:to destinationIndex:0];
		[b optimizeIndirectCommandBuffer:to withRange:NSMakeRange(0, N)];
		[b endEncoding];
	}
	e = [cb computeCommandEncoder];
	for (id<MTLResource> r in @[ out, values ])
		[e useResource:r usage:MTLResourceUsageRead | MTLResourceUsageWrite];
	[e executeCommandsInBuffer:to ?: icb withRange:NSMakeRange(0, N)];
	[e endEncoding];
	finish(cb, what);
	if (!mixed)
		check(*(uint32_t *)size.contents == N, [what stringByAppendingFormat:@": size %u", *(uint32_t *)size.contents]);
	const uint32_t *o = out.contents;
	for (uint32_t i = 0; i < N; i++) {
		const uint32_t from = how == 2 ? N - 1 - i : i;   // the command whose values these are
		const BOOL ran = (keep >> from & 1) && (how != 3 || i >= 16), second = !mixed && (from & 1);
		BOOL ok = YES;
		for (uint32_t l = 0; l < 8; l++) {
			const uint32_t v = 1000 * (from + 1);
			ok &= o[8 * i + l] == (!ran ? ~0u : second ? 3 * v + 7 - l : l < 5 ? v + l : ~0u);
		}
		check(ok, [what stringByAppendingFormat:@": command %u: %u %u .. %u", i, o[8 * i], o[8 * i + 1], o[8 * i + 7]]);
	}
}

struct D { uint64_t a, r, p, c, m, i16, i32; uint32_t keep, mode; };
// how 0: all by the kernel, 1: pipeline and buffers from the encoder, 2: from the CPU's encoding, 3: all, and the range from the card.
// Their samples are counted too, 64 a command: at 0 with a tile of an ordinary draw before them, at 8 whether any passed, at 16 a draw after them.
static void draws(uint32_t keep, int how)
{
	enum { N = 64 };
	NSString *const what = [NSString stringWithFormat:@"draws keep %08x how %d", keep, how];
	id<MTLRenderPipelineState> p[2] = { renderFor(@"fs"), renderFor(@"fsBlue") };
	id<MTLComputePipelineState> encode = kernelFor(@"encodeDraws"), range = kernelFor(@"writeRange");
	if (!p[0] || !p[1] || !encode || !range)
		return check(NO, what);
	id<MTLIndirectCommandBuffer> icb = commands(MTLIndirectCommandTypeDraw | MTLIndirectCommandTypeDrawIndexed, N, how == 1, how == 1);
	id<MTLBuffer> points = shared(N * 48), colours = shared(N * 16), scale = shared(256), i16 = shared(64), i32 = shared(64), pipes = shared(64);
	id<MTLBuffer> back = shared(64 * 256), ranged = shared(16), visible = shared(32);
	memset(visible.contents, 0xff, 32);
	for (int i = 0; i < N; i++) {
		static const float quad[6][2] = { { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 0 }, { 1, 1 }, { 0, 1 } };
		for (int v = 0; v < 6; v++) {
			((float *)points.contents)[12 * i + 2 * v] = -1 + (i % 8 + quad[v][0]) / 4;
			((float *)points.contents)[12 * i + 2 * v + 1] = 1 - (i / 8 + quad[v][1]) / 4;
		}
		const float c[4] = { (i + 1) / 255.f * 2, (100 + i) / 255.f * 2, 0, 2 };
		memcpy((float *)colours.contents + 4 * i, c, 16);
	}
	*(float *)scale.contents = 0.5f;
	for (int i = 0; i < 6; i++)
		((uint32_t *)i32.contents)[i] = i, ((uint16_t *)i16.contents)[6 + i] = i;
	((MTLResourceID *)pipes.contents)[0] = p[0].gpuResourceID, ((MTLResourceID *)pipes.contents)[1] = p[1].gpuResourceID;
	for (int i = 0; how == 2 && i < N; i++) {
		id<MTLIndirectRenderCommand> c = [icb indirectRenderCommandAtIndex:i];
		[c setRenderPipelineState:p[i >> 3 & 1]];
		[c setVertexBuffer:points offset:0 atIndex:0];
		[c setVertexBuffer:colours offset:0 atIndex:1];
		[c setFragmentBuffer:scale offset:0 atIndex:2];
	}
	id<MTLBuffer> at = handleOf(icb, @"encodeAll", YES);
	const struct D d = { at.gpuAddress, pipes.gpuAddress, points.gpuAddress, colours.gpuAddress, scale.gpuAddress, i16.gpuAddress, i32.gpuAddress, keep, how == 1 || how == 2 };
	MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:64 height:64 mipmapped:NO];
	td.usage = MTLTextureUsageRenderTarget, td.storageMode = MTLStorageModePrivate;
	id<MTLTexture> target = [dev newTextureWithDescriptor:td];
	id<MTLCommandBuffer> cb = [queue commandBuffer];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	[e setComputePipelineState:encode];
	[e setBytes:&d length:sizeof d atIndex:0];
	for (id<MTLResource> r in @[ at, pipes, points, colours, scale, i16, i32 ])
		[e useResource:r usage:MTLResourceUsageRead];
	[e useResource:icb usage:MTLResourceUsageWrite];
	[e dispatchThreads:MTLSizeMake(N, 1, 1) threadsPerThreadgroup:MTLSizeMake(8, 1, 1)];
	[e setComputePipelineState:range];
	[e setBuffer:ranged offset:0 atIndex:0];
	[e dispatchThreads:MTLSizeMake(1, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
	[e endEncoding];
	MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
	pass.colorAttachments[0].texture = target;
	pass.colorAttachments[0].loadAction = MTLLoadActionClear, pass.colorAttachments[0].storeAction = MTLStoreActionStore;
	pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
	pass.visibilityResultBuffer = visible;
	id<MTLRenderCommandEncoder> r = [cb renderCommandEncoderWithDescriptor:pass];
	[r setCullMode:MTLCullModeNone];
	[r setVisibilityResultMode:MTLVisibilityResultModeCounting offset:0];
	id<MTLRenderPipelineState> const blue = p[1];
	void (^tile)(void) = ^{
		[r setRenderPipelineState:blue];
		[r setVertexBuffer:points offset:0 atIndex:0];
		[r setVertexBuffer:colours offset:0 atIndex:1];
		[r setFragmentBuffer:scale offset:0 atIndex:2];
		[r drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:6 * 63 vertexCount:6];
	};
	for (id<MTLResource> b in @[ points, colours, scale, i16, i32 ])
		[r useResource:b usage:MTLResourceUsageRead stages:MTLRenderStageVertex | MTLRenderStageFragment];
	if (how == 1) {
		[r setRenderPipelineState:p[1]];
		[r setVertexBuffer:points offset:0 atIndex:0];
		[r setVertexBuffer:colours offset:0 atIndex:1];
		[r setFragmentBuffer:scale offset:0 atIndex:2];
	}
	tile();
	for (int again = 0; again < 2; again++) {
		if (again)
			[r setVisibilityResultMode:MTLVisibilityResultModeBoolean offset:8];
		if (how == 3)
			[r executeCommandsInBuffer:icb indirectBuffer:ranged indirectBufferOffset:0];
		else
			[r executeCommandsInBuffer:icb withRange:NSMakeRange(0, N)];
	}
	[r setVisibilityResultMode:MTLVisibilityResultModeCounting offset:16];
	tile();
	[r setVisibilityResultMode:MTLVisibilityResultModeDisabled offset:0];
	if (how == 1) {   // what is set after it is not the commands' (they run later here), and a draw after it is over theirs
		const float black[4] = { 0, 0, 0, 1 };
		[r setVertexBytes:black length:16 atIndex:1];
		[r drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:6];
	}
	[r endEncoding];
	id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
	[b copyFromTexture:target sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(64, 64, 1) toBuffer:back destinationOffset:0
	 destinationBytesPerRow:256 destinationBytesPerImage:64 * 256];
	[b endEncoding];
	finish(cb, what);
	uint64_t passed = 0;
	for (int i = 0; i < N; i++) {
		BOOL ok = YES;
		const uint8_t *px = (const uint8_t *)back.contents + 256 * (8 * (i / 8) + 4) + 4 * (8 * (i % 8) + 4);
		const BOOL blue = how == 1 || (i >> 3 & 1), ran = (keep >> (i & 31) & 1) && (how != 3 || (i >= 8 && i < 24));
		uint8_t want[4] = { i + 1, 100 + i, blue ? 255 : 0, 255 };
		passed += ran ? 64 : 0;
		if (!ran)
			memset(want, 0, 4);
		if (i == N - 1)   // (tile's)
			want[0] = 1, want[1] = 100, want[2] = want[3] = 255;
		if (how == 1 && i == 0)
			want[0] = want[1] = 0, want[2] = want[3] = 255;
		for (int k = 0; k < 4; k++)
			ok &= abs(px[k] - want[k]) <= 1;
		check(ok, [what stringByAppendingFormat:@": tile %d is %u %u %u %u, not %u %u %u %u", i, px[0], px[1], px[2], px[3], want[0], want[1], want[2], want[3]]);
	}
	const uint64_t *seen = visible.contents;
	check(seen[0] == 64 + passed, [what stringByAppendingFormat:@": %llu samples passed, not %llu", seen[0], 64 + passed]);
	check((seen[1] != 0) == (passed != 0), [what stringByAppendingFormat:@": any passed: %llu", seen[1]]);
	check(seen[2] == 64 && seen[3] == ~0ull, [what stringByAppendingFormat:@": after them: %llu, unasked: %llx", seen[2], seen[3]]);
}

// macOS 26: state of a command's own. Tile i: 0 none, 1 front faces culled (gone), 2 back faces (there), 3 those, wound the other way (gone),
// 4 a depth test that never passes (gone)
static void states(void) API_AVAILABLE(macos(26.0))
{
	enum { N = 60 };
	NSError *error = nil;
	MTLCompileOptions *o = [MTLCompileOptions new];
	o.languageVersion = MTLLanguageVersion4_0;
	id<MTLLibrary> four = [dev newLibraryWithSource:@"#include <metal_stdlib>\n#include <metal_command_buffer>\nusing namespace metal;\n"
		"struct S { command_buffer cb [[id(0)]]; depth_stencil_state never [[id(1)]]; depth_stencil_state always [[id(2)]]; };\n"
		"kernel void encodeStates(uint i [[thread_position_in_grid]], device S &s [[buffer(0)]]) { render_command c(s.cb, i);\n"
		"  c.set_cull_mode(cull_mode::none); c.set_front_facing_winding(winding::clockwise); c.set_depth_stencil_state(s.always);\n"
		"  switch (i % 5) { case 1: c.set_cull_mode(cull_mode::front); break; case 2: c.set_cull_mode(cull_mode::back); break;\n"
		"  case 3: c.set_cull_mode(cull_mode::back); c.set_front_facing_winding(winding::counterclockwise); break; case 4: c.set_depth_stencil_state(s.never); }\n"
		"  c.draw_primitives(primitive_type::triangle, 6 * i, 6, 1, i); }\n"
		"struct V { float4 at [[position]]; };\n"
		"vertex V tile(uint v [[vertex_id]]) { uint i = v / 6; float2 q[6] = { {0,0},{1,0},{0,1},{1,0},{1,1},{0,1} }; float2 p = (float2(i % 8, i / 8) + q[v % 6]) / 4;\n"
		"  return { float4(p.x - 1, 1 - p.y, 0.5, 1) }; }\n"
		"fragment float4 white() { return 1; }\n" options:o error:&error];
	if (!four)
		return check(NO, [@"states: " stringByAppendingString:error.localizedDescription]);
	MTLIndirectCommandBufferDescriptor *d = [MTLIndirectCommandBufferDescriptor new];
	d.commandTypes = MTLIndirectCommandTypeDraw;
	d.inheritPipelineState = d.inheritBuffers = YES;
	d.inheritCullMode = d.inheritFrontFacingWinding = d.inheritDepthStencilState = NO;
	id<MTLIndirectCommandBuffer> icb = [dev newIndirectCommandBufferWithDescriptor:d maxCommandCount:N options:MTLResourceStorageModePrivate];
	MTLDepthStencilDescriptor *z = [MTLDepthStencilDescriptor new];
	z.depthCompareFunction = MTLCompareFunctionNever;
	MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
	pd.vertexFunction = [four newFunctionWithName:@"tile"], pd.fragmentFunction = [four newFunctionWithName:@"white"];
	pd.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm, pd.depthAttachmentPixelFormat = MTLPixelFormatDepth32Float;
	pd.supportIndirectCommandBuffers = YES;
	id<MTLRenderPipelineState> p = [dev newRenderPipelineStateWithDescriptor:pd error:&error];
	id<MTLComputePipelineState> k = [dev newComputePipelineStateWithFunction:[four newFunctionWithName:@"encodeStates"] error:&error];
	z.label = @"never";
	id<MTLDepthStencilState> never = [dev newDepthStencilStateWithDescriptor:z], always = [dev newDepthStencilStateWithDescriptor:[MTLDepthStencilDescriptor new]];
	if (!p || !k)
		return check(NO, [@"states: " stringByAppendingString:error.localizedDescription]);
	id<MTLBuffer> at = shared(24), back = shared(64 * 256);
	((MTLResourceID *)at.contents)[0] = icb.gpuResourceID, ((MTLResourceID *)at.contents)[1] = never.gpuResourceID, ((MTLResourceID *)at.contents)[2] = always.gpuResourceID;
	MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:64 height:64 mipmapped:NO];
	td.usage = MTLTextureUsageRenderTarget, td.storageMode = MTLStorageModePrivate;
	id<MTLTexture> target = [dev newTextureWithDescriptor:td];
	td.pixelFormat = MTLPixelFormatDepth32Float;
	id<MTLTexture> depth = [dev newTextureWithDescriptor:td];
	id<MTLCommandBuffer> cb = [queue commandBuffer];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	[e setComputePipelineState:k];
	[e setBuffer:at offset:0 atIndex:0];
	[e useResource:icb usage:MTLResourceUsageWrite];
	[e dispatchThreads:MTLSizeMake(N, 1, 1) threadsPerThreadgroup:MTLSizeMake(4, 1, 1)];
	[e endEncoding];
	MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
	pass.colorAttachments[0].texture = target, pass.depthAttachment.texture = depth;
	pass.colorAttachments[0].loadAction = pass.depthAttachment.loadAction = MTLLoadActionClear, pass.colorAttachments[0].storeAction = MTLStoreActionStore;
	id<MTLRenderCommandEncoder> r = [cb renderCommandEncoderWithDescriptor:pass];
	[r setRenderPipelineState:p];
	[r setDepthStencilState:always];
	[r executeCommandsInBuffer:icb withRange:NSMakeRange(0, N)];
	[r endEncoding];
	id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
	[b copyFromTexture:target sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(64, 64, 1) toBuffer:back destinationOffset:0
	 destinationBytesPerRow:256 destinationBytesPerImage:64 * 256];
	[b endEncoding];
	finish(cb, @"states");
	for (int i = 0; i < N; i++) {
		const uint8_t px = ((const uint8_t *)back.contents)[256 * (8 * (i / 8) + 4) + 4 * (8 * (i % 8) + 4)];
		check(px == (i % 5 == 0 || i % 5 == 2 ? 255 : 0), [NSString stringWithFormat:@"states: tile %d (state %d) is %u", i, i % 5, px]);
	}
}

// (an argument: how long) thousands of small draws, encoded by the CPU or by a kernel
static void timing(void)
{
	enum { N = 16384, kRuns = 10 };
	id<MTLRenderPipelineState> p = renderFor(@"fs");
	id<MTLBuffer> points = shared(N * 48), colours = shared(N * 16), scale = shared(256), i16 = shared(64), i32 = shared(64), pipes = shared(64);
	((MTLResourceID *)pipes.contents)[0] = ((MTLResourceID *)pipes.contents)[1] = p.gpuResourceID;
	MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:64 height:64 mipmapped:NO];
	td.usage = MTLTextureUsageRenderTarget, td.storageMode = MTLStorageModePrivate;
	MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
	pass.colorAttachments[0].texture = [dev newTextureWithDescriptor:td];
	pass.colorAttachments[0].loadAction = MTLLoadActionClear;
	id<MTLIndirectCommandBuffer> icb = commands(MTLIndirectCommandTypeDraw | MTLIndirectCommandTypeDrawIndexed, N, NO, NO);
	id<MTLBuffer> at = handleOf(icb, @"encodeAll", NO);
	id<MTLComputePipelineState> encode = kernelFor(@"encodeDraws");
	for (int card = 0; card < 3; card++) {   // 0: plain draws, 1: a kernel's, all of them, 2: one in 32
		double best = 1e9;
		for (int run = 0; run < kRuns; run++) {
			@autoreleasepool {
				const struct D d = { at.gpuAddress, pipes.gpuAddress, points.gpuAddress, colours.gpuAddress, scale.gpuAddress, i16.gpuAddress, i32.gpuAddress, card == 2 ? 1 : ~0u, 0 };
				const double t = CFAbsoluteTimeGetCurrent();
				id<MTLCommandBuffer> cb = [queue commandBuffer];
				if (card) {
					id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
					[e setComputePipelineState:encode];
					[e setBytes:&d length:sizeof d atIndex:0];
					[e useResource:icb usage:MTLResourceUsageWrite];
					[e dispatchThreads:MTLSizeMake(N, 1, 1) threadsPerThreadgroup:MTLSizeMake(64, 1, 1)];
					[e endEncoding];
				}
				id<MTLRenderCommandEncoder> r = [cb renderCommandEncoderWithDescriptor:pass];
				if (card) {
					[r executeCommandsInBuffer:icb withRange:NSMakeRange(0, N)];
				} else {
					[r setRenderPipelineState:p];
					[r setVertexBuffer:points offset:0 atIndex:0];
					[r setVertexBuffer:colours offset:0 atIndex:1];
					[r setFragmentBuffer:scale offset:0 atIndex:2];
					for (int i = 0; i < N; i++)
						[r drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:6 * i vertexCount:6 instanceCount:1 baseInstance:i];
				}
				[r endEncoding];
				[cb commit];
				[cb waitUntilCompleted];
				best = MIN(best, CFAbsoluteTimeGetCurrent() - t);
			}
		}
		printf("%s: %.2f ms for %d draws\n", card ? card == 2 ? "encoded by a kernel, one in 32" : "encoded by a kernel" : "encoded by the CPU, plain", best * 1e3, card == 2 ? N / 32 : N);
	}
}

int main(int argc, char **argv)
{
	setvbuf(stdout, NULL, _IOLBF, 0);
	@autoreleasepool {
		dev = MTLCreateSystemDefaultDevice();
		queue = [dev newCommandQueue];
		NSError *e = nil;
		MTLCompileOptions *o = [MTLCompileOptions new];
		o.languageVersion = MTLLanguageVersion3_0;
		lib = [dev newLibraryWithSource:kSource options:o error:&e];
		if (!lib) {
			printf("no library: %s\n", e.localizedDescription.UTF8String);
			return 1;
		}
		if (argc > 1) {
			timing();
			return 0;
		}
		const uint32_t keeps[] = { 0xffffffff, 0x5a3c96f1, 0 };
		for (int k = 0; k < 3; k++) {
			for (int how = 0; how < 4; how++)
				for (int encoder = 0; encoder < 2; encoder++)
					@autoreleasepool { dispatches(keeps[k], encoder, how); }
			for (int how = 0; how < 4; how++)
				@autoreleasepool { draws(keeps[k], how); }
		}
		if (@available(macOS 26.0, *))
			states();
		printf("shader-icb-probe: %d of %d cases wrong on %s\n", wrong, cases, dev.name.UTF8String);
	}
	return wrong != 0;
}
