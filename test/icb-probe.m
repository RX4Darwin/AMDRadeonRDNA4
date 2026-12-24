// icb-probe: indirect command buffers encoded by the CPU, for dispatches and draws, against values made here: own and inherited pipelines and
// buffers, part of a range, reset and never encoded commands, threadgroup memory, barriers, a range the card writes in the same command
// buffer, instances and base vertices, depth bias, clip and fill mode, a blit encoder's reset and copy, and the encoder's own state after it. The
// last cases of the dispatches are what this driver refuses: commands changed before the commit, a range outside the buffer, a kernel that encodes commands itself. Exit 1 when a
// case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/icb-probe.m -o icb-probe
#import <Metal/Metal.h>
#include <stdio.h>
#include <string.h>

enum { kSlots = 8, kSlot = 64, kUints = kSlots * kSlot, kSlotBytes = 4 * kSlot, kUntouched = 0xeeee0000 };
enum { kCells = 4, kCell = 16, kSide = kCells * kCell, kRow = 256 };

static NSString *const kSource =
    @"#include <metal_stdlib>\nusing namespace metal;\n"
     "kernel void fill(device uint *out [[buffer(0)]], constant uint &v [[buffer(1)]], uint i [[thread_position_in_grid]]) { out[i] = v + i; }\n"
     "kernel void twice(device uint *out [[buffer(0)]], constant uint &v [[buffer(1)]], uint i [[thread_position_in_grid]]) { out[i] = out[i] * 2 + v; }\n"
     "kernel void turned(device uint *out [[buffer(0)]], constant uint &v [[buffer(1)]], threadgroup uint *t [[threadgroup(0)]],\n"
     "                   uint g [[threadgroup_position_in_grid]], uint l [[thread_index_in_threadgroup]]) {\n"
     "	t[l] = v + g * 8 + l; threadgroup_barrier(mem_flags::mem_threadgroup); out[g * 8 + l] = t[7 - l]; }\n"
     "kernel void range(device uint *out [[buffer(0)]], constant uint2 &v [[buffer(1)]]) { out[0] = v.x; out[1] = v.y; }\n"
     "struct Instance { float2 shift, unused; float4 colour; };\n"
     "struct V { float4 at [[position]]; float4 colour [[flat]]; };\n"
     "vertex V v(uint i [[vertex_id]], uint n [[instance_id]], constant float2 *at [[buffer(0)]], constant Instance *of [[buffer(1)]]) {\n"
     "	return { float4(at[i] + of[n].shift, 0, 1), of[n].colour }; }\n"
     "fragment float4 plain(V in [[stage_in]], constant float4 &tint [[buffer(0)]]) { return in.colour * tint; }\n"
     "vertex float4 deep(uint i [[vertex_id]], constant float4 *at [[buffer(0)]]) { return at[i]; }\n"
     "fragment float4 white() { return 1; }\n"
     "fragment float4 inverse(V in [[stage_in]], constant float4 &tint [[buffer(0)]]) { return float4(1 - in.colour.rgb * tint.rgb, 1); }\n";
static NSString *const kEncodes =
    @"#include <metal_stdlib>\nusing namespace metal;\n"
     "struct C { command_buffer commands [[id(0)]]; };\n"
     "kernel void encodes(device C &c [[buffer(0)]], uint i [[thread_position_in_grid]]) { render_command r(c.commands, i); r.reset(); }\n";

static id<MTLDevice> device;
static id<MTLCommandQueue> queue;
static id<MTLLibrary> library;
static id<MTLBuffer> out, values;   // values: at 256 * k, 1000 * (k + 1)
static uint32_t want[kUints];
static int bad, ran;

static void result(const char *name, NSString *why)
{
	ran++, bad += why != nil;
	printf("%s %s%s%s\n", why ? "FAIL" : "ok  ", name, why ? ": " : "", why.UTF8String ?: "");
	fflush(stdout);
}

// Committed and waited for, 5 s at most; what is wrong with it, or nil
static NSString *finish(id<MTLCommandBuffer> cb)
{
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[cb addCompletedHandler:^(id<MTLCommandBuffer> c) { dispatch_semaphore_signal(done); }];
	[cb commit];
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC))) {
		printf("FAIL a command buffer did not finish in 5 s: stopped\n");
		exit(1);
	}
	return cb.error ? cb.error.localizedDescription : cb.status != MTLCommandBufferStatusCompleted ? @"not completed" : nil;
}
static NSString *refused(NSString *error) { return error ? nil : @"no error"; }

static id<MTLComputePipelineState> kernel(NSString *name, BOOL indirect)
{
	MTLComputePipelineDescriptor *d = [MTLComputePipelineDescriptor new];
	d.computeFunction = [library newFunctionWithName:name];
	d.supportIndirectCommandBuffers = indirect;
	return [device newComputePipelineStateWithDescriptor:d options:0 reflection:nil error:nil];
}
static id<MTLRenderPipelineState> drawing(NSString *fragment, BOOL indirect)
{
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [library newFunctionWithName:@"v"];
	d.fragmentFunction = [library newFunctionWithName:fragment];
	d.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
	d.supportIndirectCommandBuffers = indirect;
	return [device newRenderPipelineStateWithDescriptor:d error:nil];
}

// ---- dispatches

static id<MTLIndirectCommandBuffer> dispatches(BOOL inheritPipeline, BOOL inheritBuffers)
{
	MTLIndirectCommandBufferDescriptor *d = [MTLIndirectCommandBufferDescriptor new];
	d.commandTypes = MTLIndirectCommandTypeConcurrentDispatch | MTLIndirectCommandTypeConcurrentDispatchThreads;
	d.inheritPipelineState = inheritPipeline;
	d.inheritBuffers = inheritBuffers;
	d.maxKernelBufferBindCount = inheritBuffers ? 0 : 2;
	return [device newIndirectCommandBufferWithDescriptor:d maxCommandCount:kSlots options:0];
}
// Command i: `pipeline` over slot `slot` of out, with value `value`
static void encode(id<MTLIndirectCommandBuffer> icb, NSUInteger i, id<MTLComputePipelineState> pipeline, NSUInteger slot, NSUInteger value)
{
	id<MTLIndirectComputeCommand> c = [icb indirectComputeCommandAtIndex:i];
	[c setComputePipelineState:pipeline];
	[c setKernelBuffer:out offset:slot * kSlotBytes atIndex:0];
	[c setKernelBuffer:values offset:value * 256 atIndex:1];
	[c concurrentDispatchThreads:MTLSizeMake(kSlot, 1, 1) threadsPerThreadgroup:MTLSizeMake(8, 1, 1)];
}
static void start(void)
{
	for (int i = 0; i < kUints; i++)
		want[i] = ((uint32_t *)out.contents)[i] = kUntouched + i;
}
static void filled(int slot, int value)
{
	for (int i = 0; i < kSlot; i++)
		want[slot * kSlot + i] = 1000 * (value + 1) + i;
}
static NSString *compared(void)
{
	const uint32_t *got = out.contents;
	for (int i = 0; i < kUints; i++)
		if (got[i] != want[i])
			return [NSString stringWithFormat:@"slot %d element %d is %u, not %u", i / kSlot, i % kSlot, got[i], want[i]];
	return nil;
}
static id<MTLComputeCommandEncoder> computing(id<MTLCommandBuffer> cb, MTLDispatchType type)
{
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoderWithDispatchType:type];
	[e useResource:out usage:MTLResourceUsageRead | MTLResourceUsageWrite];
	[e useResource:values usage:MTLResourceUsageRead];
	return e;
}

static void compute(void)
{
	id<MTLComputePipelineState> fill = kernel(@"fill", YES), twice = kernel(@"twice", YES), turned = kernel(@"turned", YES), range = kernel(@"range", NO);
	if (!fill || !twice || !turned || !range)
		return result("compute pipelines", @"not made");
	result("compute pipelines say whether they were made for it", fill.supportIndirectCommandBuffers && !range.supportIndirectCommandBuffers ? nil : @"no");

	id<MTLIndirectCommandBuffer> icb = dispatches(NO, NO);
	if (!icb)
		return result("compute buffer", @"not made");
	result("compute buffer's size", icb.size == kSlots ? nil : [NSString stringWithFormat:@"%lu", (unsigned long)icb.size]);
	for (NSUInteger i = 0; i < 6; i++)
		encode(icb, i, i == 3 ? twice : fill, i, 5 - i);

	start();
	id<MTLCommandBuffer> cb = [queue commandBuffer];
	id<MTLComputeCommandEncoder> e = computing(cb, MTLDispatchTypeSerial);
	[e executeCommandsInBuffer:icb withRange:NSMakeRange(0, kSlots)];
	[e endEncoding];
	for (int i = 0; i < 6; i++)
		filled(i, 5 - i);
	for (uint32_t i = 0; i < kSlot; i++)
		want[3 * kSlot + i] = (kUntouched + 3 * kSlot + i) * 2 + 3000;
	result("own pipelines and buffers, two never encoded", finish(cb) ?: compared());

	start();
	cb = [queue commandBuffer];
	e = computing(cb, MTLDispatchTypeSerial);
	[e setComputePipelineState:fill];
	[e setBuffer:out offset:7 * kSlotBytes atIndex:0];
	[e setBuffer:values offset:7 * 256 atIndex:1];
	[e executeCommandsInBuffer:icb withRange:NSMakeRange(1, 2)];
	[e dispatchThreads:MTLSizeMake(kSlot, 1, 1) threadsPerThreadgroup:MTLSizeMake(8, 1, 1)];
	[e endEncoding];
	filled(1, 4), filled(2, 3), filled(7, 7);
	result("part of the range, then the encoder's own dispatch", finish(cb) ?: compared());

	[icb resetWithRange:NSMakeRange(1, 1)];
	[[icb indirectComputeCommandAtIndex:4] reset];
	encode(icb, 3, fill, 6, 0);
	start();
	cb = [queue commandBuffer];
	e = computing(cb, MTLDispatchTypeConcurrent);
	[e executeCommandsInBuffer:icb withRange:NSMakeRange(0, 6)];
	[e endEncoding];
	filled(0, 5), filled(2, 3), filled(6, 0), filled(5, 0);
	result("reset and encoded again, a concurrent encoder", finish(cb) ?: compared());

	id<MTLIndirectCommandBuffer> inherits = dispatches(YES, YES);
	for (NSUInteger i = 0; i < 2; i++) {
		id<MTLIndirectComputeCommand> c = [inherits indirectComputeCommandAtIndex:i];
		[c concurrentDispatchThreadgroups:MTLSizeMake(4 * (i + 1), 1, 1) threadsPerThreadgroup:MTLSizeMake(8, 1, 1)];
		[c setBarrier];
	}
	start();
	cb = [queue commandBuffer];
	e = computing(cb, MTLDispatchTypeConcurrent);
	[e setComputePipelineState:twice];
	[e setBuffer:out offset:2 * kSlotBytes atIndex:0];
	[e setBuffer:values offset:0 atIndex:1];
	[e executeCommandsInBuffer:inherits withRange:NSMakeRange(0, 2)];
	[e endEncoding];
	for (uint32_t i = 0; i < kSlot; i++) {
		uint32_t *w = &want[2 * kSlot + i];
		if (i < 32)
			*w = *w * 2 + 1000;
		*w = *w * 2 + 1000;
	}
	result("inherited pipeline and buffers, a barrier between two", finish(cb) ?: compared());

	id<MTLIndirectCommandBuffer> memory = dispatches(NO, NO);
	encode(memory, 0, turned, 0, 1);
	id<MTLIndirectComputeCommand> c = [memory indirectComputeCommandAtIndex:0];
	[c setThreadgroupMemoryLength:32 atIndex:0];
	[c concurrentDispatchThreadgroups:MTLSizeMake(8, 1, 1) threadsPerThreadgroup:MTLSizeMake(8, 1, 1)];
	encode(memory, 1, fill, 1, 1);
	start();
	cb = [queue commandBuffer];
	e = computing(cb, MTLDispatchTypeSerial);
	[e executeCommandsInBuffer:memory withRange:NSMakeRange(0, 2)];
	[e endEncoding];
	for (int i = 0; i < kSlot; i++)
		want[i] = 2000 + i / 8 * 8 + 7 - i % 8;
	filled(1, 1);
	result("threadgroup memory", finish(cb) ?: compared());

	id<MTLIndirectCommandBuffer> all = dispatches(NO, NO);
	for (NSUInteger i = 0; i < kSlots; i++)
		encode(all, i, fill, i, i);
	const uint32_t ranges[2][2] = { { 2, 3 }, { 5, 2 } };
	for (int k = 0; k < 3; k++) {   // written by the CPU; by the card in the same command buffer, over a stale one; the same in private memory
		id<MTLBuffer> at = [device newBufferWithLength:512 options:k == 2 ? MTLResourceStorageModePrivate : MTLResourceStorageModeShared];
		if (k < 2)
			memcpy((uint8_t *)at.contents + 256, ranges[0], 8);
		start();
		cb = [queue commandBuffer];
		e = computing(cb, MTLDispatchTypeSerial);
		if (k) {
			[e setComputePipelineState:range];
			[e setBuffer:at offset:256 atIndex:0];
			[e setBytes:ranges[1] length:8 atIndex:1];
			[e dispatchThreads:MTLSizeMake(1, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
		}
		[e executeCommandsInBuffer:all indirectBuffer:at indirectBufferOffset:256];
		[e endEncoding];
		const uint32_t *r = ranges[k > 0];
		for (uint32_t i = r[0]; i < r[0] + r[1]; i++)
			filled(i, i);
		static const char *const names[] = { "a range in a buffer", "a range the card writes before it", "a range the card writes in private memory" };
		result(names[k], finish(cb) ?: compared());
	}

	id<MTLIndirectCommandBuffer> copy = dispatches(NO, NO);
	encode(copy, 0, fill, 7, 7);
	encode(copy, 1, fill, 7, 7);
	start();
	cb = [queue commandBuffer];
	id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
	[b resetCommandsInBuffer:copy withRange:NSMakeRange(0, 2)];
	[b copyIndirectCommandBuffer:all sourceRange:NSMakeRange(1, 3) destination:copy destinationIndex:4];
	[b optimizeIndirectCommandBuffer:copy withRange:NSMakeRange(0, kSlots)];
	[b endEncoding];
	e = computing(cb, MTLDispatchTypeSerial);
	[e executeCommandsInBuffer:copy withRange:NSMakeRange(0, kSlots)];
	[e endEncoding];
	filled(1, 1), filled(2, 2), filled(3, 3);
	result("reset and copied by a blit encoder", finish(cb) ?: compared());

	// what is refused
	start();
	cb = [queue commandBuffer];
	e = computing(cb, MTLDispatchTypeSerial);
	[e executeCommandsInBuffer:all withRange:NSMakeRange(0, 2)];
	[e endEncoding];
	encode(all, 1, fill, 1, 6);
	result("refused: a command changed before the commit", refused(finish(cb)) ?: compared());

	id<MTLBuffer> wrong = [device newBufferWithLength:8 options:MTLResourceStorageModeShared];
	((uint32_t *)wrong.contents)[0] = 7, ((uint32_t *)wrong.contents)[1] = 2;
	start();
	cb = [queue commandBuffer];
	e = computing(cb, MTLDispatchTypeSerial);
	[e executeCommandsInBuffer:all indirectBuffer:wrong indirectBufferOffset:0];
	[e endEncoding];
	result("refused: a range past the last command", refused(finish(cb)) ?: compared());

	NSError *error = nil;
	id<MTLFunction> encodes = [[device newLibraryWithSource:kEncodes options:nil error:&error] newFunctionWithName:@"encodes"];
	id<MTLComputePipelineState> state = encodes ? [device newComputePipelineStateWithFunction:encodes error:&error] : nil;
	result("refused: a kernel that encodes commands", !encodes ? error.localizedDescription ?: @"no function" : state || !error ? @"no error" : nil);
}

// ---- draws: quads of 16 x 16 pixels in a target of 4 x 4 cells

static id<MTLTexture> target;
static id<MTLBuffer> corners, instances, tints, indices16, indices32, pixels;
static uint8_t cells[kCells * kCells][4];   // what each should be
static const float kColours[4][4] = { { 1, 0, 0, 1 }, { 0, 1, 0, 1 }, { 0, 0, 1, 1 }, { 1, 1, 0.2f, 1 } };
static const float kTints[2][4] = { { 1, 1, 1, 1 }, { 0.2f, 0.4f, 0.6f, 1 } };

static id<MTLIndirectCommandBuffer> draws(BOOL inherit)
{
	MTLIndirectCommandBufferDescriptor *d = [MTLIndirectCommandBufferDescriptor new];
	d.commandTypes = MTLIndirectCommandTypeDraw | MTLIndirectCommandTypeDrawIndexed;
	d.inheritPipelineState = d.inheritBuffers = inherit;
	d.maxVertexBufferBindCount = inherit ? 0 : 2;
	d.maxFragmentBufferBindCount = inherit ? 0 : 1;
	return [device newIndirectCommandBufferWithDescriptor:d maxCommandCount:kSlots options:0];
}
static id<MTLIndirectRenderCommand> drawn(id<MTLIndirectCommandBuffer> icb, NSUInteger i, id<MTLRenderPipelineState> pipeline, NSUInteger tint)
{
	id<MTLIndirectRenderCommand> c = [icb indirectRenderCommandAtIndex:i];
	[c setRenderPipelineState:pipeline];
	[c setVertexBuffer:corners offset:0 atIndex:0];
	[c setVertexBuffer:instances offset:0 atIndex:1];
	[c setFragmentBuffer:tints offset:tint * 256 atIndex:0];
	return c;
}
// `n` instances from `first` on, instance k moved k cells to the right and of colour k % 4
static void covers(int cell, int first, int n, int tint, BOOL inverse)
{
	for (int k = first; k < first + n; k++)
		for (int j = 0; j < 4; j++) {
			const float v = kColours[k % 4][j] * kTints[tint][j];
			cells[cell + k][j] = (uint8_t)((inverse && j < 3 ? 1 - v : v) * 255 + 0.5f);
		}
}
static id<MTLRenderCommandEncoder> rendering(id<MTLCommandBuffer> cb)
{
	MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
	rp.colorAttachments[0].texture = target;
	rp.colorAttachments[0].loadAction = MTLLoadActionClear;
	rp.colorAttachments[0].storeAction = MTLStoreActionStore;
	rp.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:rp];
	for (id<MTLBuffer> b in @[ corners, instances, tints, indices16, indices32 ])
		[e useResource:b usage:MTLResourceUsageRead stages:MTLRenderStageVertex | MTLRenderStageFragment];
	memset(cells, 0, sizeof cells);
	return e;
}
static NSString *seen(id<MTLCommandBuffer> cb)
{
	id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
	[b copyFromTexture:target sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(kSide, kSide, 1) toBuffer:pixels
	     destinationOffset:0 destinationBytesPerRow:kRow destinationBytesPerImage:0];
	[b endEncoding];
	NSString *why = finish(cb);
	if (why)
		return why;
	for (int y = 0; y < kSide; y++)
		for (int x = 0; x < kSide; x++) {
			const uint8_t *p = (const uint8_t *)pixels.contents + y * kRow + 4 * x, *w = cells[y / kCell * kCells + x / kCell];
			for (int j = 0; j < 4; j++)
				if (abs(p[j] - w[j]) > 1)
					return [NSString stringWithFormat:@"pixel %d,%d is %u %u %u %u, not %u %u %u %u", x, y, p[0], p[1], p[2], p[3], w[0], w[1], w[2], w[3]];
		}
	return nil;
}

static void render(void)
{
	id<MTLRenderPipelineState> plain = drawing(@"plain", YES), inverse = drawing(@"inverse", YES), without = drawing(@"plain", NO);
	if (!plain || !inverse || !without)
		return result("render pipelines", @"not made");
	result("render pipelines say whether they were made for it", plain.supportIndirectCommandBuffers && !without.supportIndirectCommandBuffers ? nil : @"no");
	MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:kSide height:kSide mipmapped:NO];
	td.storageMode = MTLStorageModePrivate;
	td.usage = MTLTextureUsageRenderTarget;
	target = [device newTextureWithDescriptor:td];
	pixels = [device newBufferWithLength:kRow * kSide options:MTLResourceStorageModeShared];
	float at[kCells * kCells][4][2], of[kCells][8] = {};
	for (int k = 0; k < kCells * kCells; k++)
		for (int j = 0; j < 4; j++)
			at[k][j][0] = (k % kCells + j % 2) * 2.f / kCells - 1, at[k][j][1] = 1 - (k / kCells + j / 2) * 2.f / kCells;
	for (int k = 0; k < kCells; k++)
		of[k][0] = k * 2.f / kCells, memcpy(&of[k][4], kColours[k], 16);
	corners = [device newBufferWithBytes:at length:sizeof at options:MTLResourceStorageModeShared];
	instances = [device newBufferWithBytes:of length:sizeof of options:MTLResourceStorageModeShared];
	tints = [device newBufferWithLength:512 options:MTLResourceStorageModeShared];
	for (int k = 0; k < 2; k++)
		memcpy((uint8_t *)tints.contents + 256 * k, kTints[k], 16);
	const uint16_t i16[8] = { 0, 0, 0, 1, 2, 2, 1, 3 };   // (from the third on)
	const uint32_t i32[6] = { 0, 1, 2, 2, 1, 3 };
	indices16 = [device newBufferWithBytes:i16 length:sizeof i16 options:MTLResourceStorageModeShared];
	indices32 = [device newBufferWithBytes:i32 length:sizeof i32 options:MTLResourceStorageModeShared];

	id<MTLIndirectCommandBuffer> icb = draws(NO);
	if (!icb)
		return result("render buffer", @"not made");
	[drawn(icb, 0, plain, 0) drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4 instanceCount:4 baseInstance:0];
	[drawn(icb, 1, inverse, 1) drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:4 * 4 vertexCount:4 instanceCount:2 baseInstance:1];
	[drawn(icb, 2, plain, 1) drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:6 indexType:MTLIndexTypeUInt16 indexBuffer:indices16 indexBufferOffset:4
	                                 instanceCount:1 baseVertex:8 * 4 baseInstance:3];
	[drawn(icb, 3, inverse, 0) drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:6 indexType:MTLIndexTypeUInt32 indexBuffer:indices32 indexBufferOffset:0
	                                   instanceCount:3 baseVertex:12 * 4 baseInstance:0];
	[drawn(icb, 5, inverse, 0) drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4 instanceCount:0 baseInstance:0];

	id<MTLCommandBuffer> cb = [queue commandBuffer];
	id<MTLRenderCommandEncoder> e = rendering(cb);
	[e executeCommandsInBuffer:icb withRange:NSMakeRange(0, kSlots)];
	[e endEncoding];
	covers(0, 0, 4, 0, NO), covers(4, 1, 2, 1, YES), covers(8, 3, 1, 1, NO), covers(12, 0, 3, 0, YES);
	result("draws, indexed and not, instances and base vertices", seen(cb));

	cb = [queue commandBuffer];
	e = rendering(cb);
	[e setRenderPipelineState:plain];
	[e setVertexBuffer:corners offset:0 atIndex:0];
	[e setVertexBuffer:instances offset:0 atIndex:1];
	[e setFragmentBuffer:tints offset:256 atIndex:0];
	[e executeCommandsInBuffer:icb withRange:NSMakeRange(1, 2)];
	[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:12 * 4 vertexCount:4 instanceCount:2];
	[e endEncoding];
	covers(4, 1, 2, 1, YES), covers(8, 3, 1, 1, NO), covers(12, 0, 2, 1, NO);
	result("part of the draws, then the encoder's own", seen(cb));

	id<MTLIndirectCommandBuffer> inherits = draws(YES);
	[[inherits indirectRenderCommandAtIndex:0] drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:4 * 4 vertexCount:4 instanceCount:1 baseInstance:2];
	[[inherits indirectRenderCommandAtIndex:1] drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:6 indexType:MTLIndexTypeUInt16 indexBuffer:indices16
	                                               indexBufferOffset:4 instanceCount:2 baseVertex:0 baseInstance:0];
	cb = [queue commandBuffer];
	e = rendering(cb);
	[e setRenderPipelineState:inverse];
	[e setVertexBuffer:corners offset:0 atIndex:0];
	[e setVertexBuffer:instances offset:0 atIndex:1];
	[e setFragmentBuffer:tints offset:256 atIndex:0];
	[e executeCommandsInBuffer:inherits withRange:NSMakeRange(0, 2)];
	[e endEncoding];
	covers(4, 2, 1, 1, YES), covers(0, 0, 2, 1, YES);
	result("draws with inherited pipeline and buffers", seen(cb));

	id<MTLBuffer> range = [device newBufferWithLength:8 options:MTLResourceStorageModeShared];
	((uint32_t *)range.contents)[0] = 2, ((uint32_t *)range.contents)[1] = 2;
	cb = [queue commandBuffer];
	e = rendering(cb);
	[e executeCommandsInBuffer:icb indirectBuffer:range indirectBufferOffset:0];
	[e endEncoding];
	covers(8, 3, 1, 1, NO), covers(12, 0, 3, 0, YES);
	result("draws of a range in a buffer", seen(cb));

	id<MTLIndirectCommandBuffer> copy = draws(NO);
	[drawn(copy, 0, plain, 0) drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4 instanceCount:4 baseInstance:0];
	cb = [queue commandBuffer];
	id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
	[b resetCommandsInBuffer:copy withRange:NSMakeRange(0, 1)];
	[b copyIndirectCommandBuffer:icb sourceRange:NSMakeRange(1, 2) destination:copy destinationIndex:3];
	[b endEncoding];
	e = rendering(cb);
	[e executeCommandsInBuffer:copy withRange:NSMakeRange(0, kSlots)];
	[e endEncoding];
	covers(4, 1, 2, 1, YES), covers(8, 3, 1, 1, NO);
	result("draws reset and copied by a blit encoder", seen(cb));
}

// Depth bias, clip mode and fill mode, set by the commands or inherited. A square of 10 x 10 pixels a cell over a depth of 0.5, compared with
// Less, tells one state each: at a depth of 0.5 it is seen with a bias towards the eye only, at -0.5 when clamped only, at 0.25 always, as
// lines or filled. Cells 0-5: two of each, by commands that set all three states, the first of the two its own to what shows. Cells 8-10: by
// commands that inherit. Cells 12-14: by the encoder's own draws after them. `shows`: the encoder's states are those that show.
API_AVAILABLE(macos(26.0)) static void rasterState(BOOL shows)
{
	const char *name = shows ? "depth bias, clip and fill mode, the encoder's set" : "depth bias, clip and fill mode, the encoder's not set";
	enum { None, Filled, Lines };
	const float bias = -(1 << 20);   // (in steps of 2^-24 at a depth of 0.5: 1/16)
	MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
	pd.vertexFunction = [library newFunctionWithName:@"deep"];
	pd.fragmentFunction = [library newFunctionWithName:@"white"];
	pd.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
	pd.depthAttachmentPixelFormat = MTLPixelFormatDepth32Float;
	pd.supportIndirectCommandBuffers = YES;
	id<MTLRenderPipelineState> pipeline = [device newRenderPipelineStateWithDescriptor:pd error:nil];
	MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatDepth32Float width:kSide height:kSide mipmapped:NO];
	td.storageMode = MTLStorageModePrivate;
	td.usage = MTLTextureUsageRenderTarget;
	id<MTLTexture> depth = [device newTextureWithDescriptor:td];
	MTLDepthStencilDescriptor *dd = [MTLDepthStencilDescriptor new];
	dd.depthCompareFunction = MTLCompareFunctionLess;
	id<MTLDepthStencilState> less = [device newDepthStencilStateWithDescriptor:dd];

	float at[16][4][4];
	static const float z[3] = { 0.5f, -0.5f, 0.25f };
	uint8_t expected[16] = {};
	MTLIndirectCommandBufferDescriptor *d = [MTLIndirectCommandBufferDescriptor new];
	d.commandTypes = MTLIndirectCommandTypeDraw;
	d.inheritPipelineState = d.inheritBuffers = NO;
	d.maxVertexBufferBindCount = 1;
	d.inheritDepthStencilState = d.inheritCullMode = d.inheritFrontFacingWinding = YES;
	d.inheritDepthBias = d.inheritDepthClipMode = d.inheritTriangleFillMode = NO;
	id<MTLIndirectCommandBuffer> own = [device newIndirectCommandBufferWithDescriptor:d maxCommandCount:6 options:0];
	d.inheritDepthBias = d.inheritDepthClipMode = d.inheritTriangleFillMode = YES;
	id<MTLIndirectCommandBuffer> inherits = [device newIndirectCommandBufferWithDescriptor:d maxCommandCount:3 options:0];
	id<MTLBuffer> squares = [device newBufferWithLength:sizeof at options:MTLResourceStorageModeShared];
	if (!pipeline || !depth || !less || !own || !inherits || !squares)
		return result(name, @"not made");
	for (int k = 0; k < 16; k++) {
		const int state = k < 6 ? k / 2 : k & 3;
		for (int j = 0; j < 4; j++) {
			at[k][j][0] = (k % kCells * kCell + 3 + j % 2 * 10) * 2.f / kSide - 1, at[k][j][1] = 1 - (k / kCells * kCell + 3 + j / 2 * 10) * 2.f / kSide;
			at[k][j][2] = z[state < 3 ? state : 0], at[k][j][3] = 1;
		}
		if (state > 2 || k == 6 || k == 7)
			continue;
		const BOOL on = k < 6 ? !(k & 1) : shows, lines = k < 6 ? state == 2 && on : shows;
		expected[k] = state < 2 && !on ? None : lines ? Lines : Filled;
	}
	memcpy(squares.contents, at, sizeof at);
	for (int k = 0; k < 9; k++) {
		id<MTLIndirectRenderCommand> c = k < 6 ? [own indirectRenderCommandAtIndex:k] : [inherits indirectRenderCommandAtIndex:k - 6];
		[c setRenderPipelineState:pipeline];
		[c setVertexBuffer:squares offset:0 atIndex:0];
		if (k < 6) {
			const int on = k & 1 ? -1 : k / 2;
			[c setDepthBias:on == 0 ? bias : 0 slopeScale:0 clamp:0];
			[c setDepthClipMode:on == 1 ? MTLDepthClipModeClamp : MTLDepthClipModeClip];
			[c setTriangleFillMode:on == 2 ? MTLTriangleFillModeLines : MTLTriangleFillModeFill];
		}
		[c drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:4 * (k < 6 ? k : k + 2) vertexCount:4 instanceCount:1 baseInstance:0];
	}

	MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
	rp.colorAttachments[0].texture = target;
	rp.colorAttachments[0].loadAction = MTLLoadActionClear;
	rp.colorAttachments[0].storeAction = MTLStoreActionStore;
	rp.depthAttachment.texture = depth;
	rp.depthAttachment.loadAction = MTLLoadActionClear;
	rp.depthAttachment.clearDepth = 0.5;
	id<MTLCommandBuffer> cb = [queue commandBuffer];
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:rp];
	[e useResource:squares usage:MTLResourceUsageRead stages:MTLRenderStageVertex];
	[e setDepthStencilState:less];
	[e setDepthBias:shows ? bias : 0 slopeScale:0 clamp:0];
	[e setDepthClipMode:shows ? MTLDepthClipModeClamp : MTLDepthClipModeClip];
	[e setTriangleFillMode:shows ? MTLTriangleFillModeLines : MTLTriangleFillModeFill];
	[e executeCommandsInBuffer:own withRange:NSMakeRange(0, 6)];
	[e executeCommandsInBuffer:inherits withRange:NSMakeRange(0, 3)];
	[e setRenderPipelineState:pipeline];
	[e setVertexBuffer:squares offset:0 atIndex:0];
	for (int k = 12; k < 15; k++)
		[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:4 * k vertexCount:4];
	[e endEncoding];
	id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
	[b copyFromTexture:target sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(kSide, kSide, 1) toBuffer:pixels
	     destinationOffset:0 destinationBytesPerRow:kRow destinationBytesPerImage:0];
	[b endEncoding];
	NSString *why = finish(cb);
	for (int k = 0; k < 16 && !why; k++) {
		int n = 0;
		for (int y = 0; y < kCell; y++)
			for (int x = 0; x < kCell; x++)
				n += ((const uint8_t *)pixels.contents)[(k / kCells * kCell + y) * kRow + 4 * (k % kCells * kCell + x)] == 255;
		// (lines: the square's outline and a diagonal, some 50 pixels)
		if (expected[k] == Lines ? n < 30 || n > 70 : n != (expected[k] == Filled ? 100 : 0))
			why = [NSString stringWithFormat:@"cell %d has %d pixels, not %s", k, n, expected[k] == Filled ? "100" : expected[k] == Lines ? "30 to 70" : "0"];
	}
	result(name, why);
}

int main(void)
{
	@autoreleasepool {
		device = MTLCreateSystemDefaultDevice();
		queue = [device newCommandQueue];
		NSError *error = nil;
		library = [device newLibraryWithSource:kSource options:nil error:&error];
		if (!library)
			return printf("library: %s\n", error.localizedDescription.UTF8String), 2;
		printf("%s\n", device.name.UTF8String);
		out = [device newBufferWithLength:kUints * 4 options:MTLResourceStorageModeShared];
		values = [device newBufferWithLength:kSlots * 256 options:MTLResourceStorageModeShared];
		for (uint32_t k = 0; k < kSlots; k++)
			((uint32_t *)values.contents)[64 * k] = 1000 * (k + 1);
		compute();
		render();
		if (@available(macOS 26.0, *)) {   // (a command's own raster state)
			rasterState(NO);
			rasterState(YES);
		}
		printf("%d of %d cases wrong\n", bad, ran);
		return bad != 0;
	}
}
