// indirect-dispatch-probe: dispatchThreadgroupsWithIndirectBuffer: with group counts that a kernel, a blit, a draw or the CPU wrote, against what
// the CPU works out: every thread of the grid runs once and sees its own position, group and grid. Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/indirect-dispatch-probe.m -o indirect-dispatch-probe
//   ./indirect-dispatch-probe [first [last]]   (all without; large counts and refusals last)
#import <Metal/Metal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
// how: counts, loops first. A thread that works a while, so that who reads too early finds what was there before
"static uint spin(uint loops) { uint x = 1; for (uint k = 0; k < loops; k++) x = x * 1664525u + 1013904223u; return x == 7u ? 1u : 0u; }\n"
"kernel void put(device uint *to [[buffer(0)]], constant uint4 &how [[buffer(1)]]) {\n"
"  const uint x = spin(how.w); to[0] = how.x + x; to[1] = how.y + x; to[2] = how.z + x; }\n"
"vertex float4 full(uint v [[vertex_id]]) { return float4(float2(v & 1, v >> 1) * 4 - 1, 0, 1); }\n"
"fragment float4 putDraw(float4 p [[position]], device uint *to [[buffer(0)]], constant uint4 &how [[buffer(1)]]) {\n"
"  if (uint(p.x) == 0 && uint(p.y) == 0) { const uint x = spin(how.w); to[0] = how.x + x; to[1] = how.y + x; to[2] = how.z + x; }\n"
"  return float4(1); }\n"
// out: the grid's size as the threads saw it, then a cell for each thread: 1 when what it saw fits together, 1000 more when not
"static void see(device atomic_uint *out, uint cells, uint3 p, uint3 g, uint3 t, uint3 n, uint3 s, uint3 c) {\n"
"  const uint3 a = g * s + t, d = (n + s - 1) / s;\n"
"  const bool ok = a.x == p.x && a.y == p.y && a.z == p.z && d.x == c.x && d.y == c.y && d.z == c.z;\n"
"  atomic_store_explicit(&out[0], n.x, memory_order_relaxed); atomic_store_explicit(&out[1], n.y, memory_order_relaxed);\n"
"  atomic_store_explicit(&out[2], n.z, memory_order_relaxed);\n"
"  const uint at = p.x + n.x * (p.y + n.y * p.z);\n"
"  if (at < cells) atomic_fetch_add_explicit(&out[4 + at], ok ? 1 : 1000, memory_order_relaxed); }\n"
"#define SEEN uint3 p [[thread_position_in_grid]], uint3 g [[threadgroup_position_in_grid]], uint3 t [[thread_position_in_threadgroup]], \\\n"
"  uint3 n [[threads_per_grid]], uint3 s [[threads_per_threadgroup]], uint3 c [[threadgroups_per_grid]]\n"
// the arguments' number moves the grid's size about in what the kernel is given
"#define MARK(name, A, B) kernel void name(device atomic_uint *out [[buffer(A)]], constant uint &cells [[buffer(B)]], SEEN) { see(out, cells, p, g, t, n, s, c); }\n"
"MARK(mark2, 0, 1) MARK(mark3, 0, 2) MARK(mark4, 3, 1) MARK(mark5, 4, 0) MARK(mark31, 0, 30)\n"
"kernel void markLocal(device atomic_uint *out [[buffer(0)]], constant uint &cells [[buffer(1)]], threadgroup atomic_uint *all [[threadgroup(0)]],\n"
"  texture2d<float, access::write> seen [[texture(0)]], uint i [[thread_index_in_threadgroup]], SEEN) {\n"
"  if (i == 0) atomic_store_explicit(all, 0, memory_order_relaxed);\n"
"  threadgroup_barrier(mem_flags::mem_threadgroup); atomic_fetch_add_explicit(all, 1, memory_order_relaxed);\n"
"  threadgroup_barrier(mem_flags::mem_threadgroup);\n"
"  if (atomic_load_explicit(all, memory_order_relaxed) == s.x * s.y * s.z) see(out, cells, p, g, t, n, s, c);\n"
"  if (p.y == 0 && p.z == 0 && p.x < 64) seen.write(float4(float(p.x + 1) / 255), uint2(p.x, 0)); }\n"
"kernel void markStack(device atomic_uint *out [[buffer(0)]], constant uint &cells [[buffer(1)]], SEEN) {\n"
"  uint a[32]; for (uint k = 0; k < 32; k++) a[k] = p.x * k + p.y; for (uint k = 0; k < 64; k++) a[(p.x + k * 7) & 31] += a[(p.y + k) & 31];\n"
"  uint x = 0; for (uint k = 0; k < 32; k++) x ^= a[k]; uint b[32]; for (uint k = 0; k < 32; k++) b[k] = p.x * k + p.y;\n"
"  for (uint k = 0; k < 64; k++) b[(p.x + k * 7) & 31] += b[(p.y + k) & 31]; for (uint k = 0; k < 32; k++) x ^= b[k];\n"
"  if (x == 0) see(out, cells, p, g, t, n, s, c); }\n"
// link i of a chain: every thread counts itself, the first writes the next link's counts, made from its own
"kernel void chain(device atomic_uint *ran [[buffer(0)]], device uint *args [[buffer(1)]], constant uint2 &i [[buffer(2)]], uint3 p [[thread_position_in_grid]],\n"
"  uint3 c [[threadgroups_per_grid]]) {\n"
"  atomic_fetch_add_explicit(&ran[i.x], 1, memory_order_relaxed);\n"
"  if (p.x == 0 && p.y == 0 && p.z == 0) { const uint q = c.x * 100 + c.y * 10 + c.z + i.x, x = spin(i.y);\n"
"    device uint *to = args + 3 * (i.x + 1); to[0] = q * 7 % 11 + 1 + x; to[1] = q * 5 % 7 + 1; to[2] = q % 3 + 1; } }\n"
// four numbers a cell, a colour
"kernel void paint(device float4 *to [[buffer(0)]], uint p [[thread_position_in_grid]]) { if (p < 64) to[p] = float4(float(p + 1) / 255, 1, 0, 1); }\n"
"fragment float4 painted(float4 p [[position]], device const float4 *from [[buffer(0)]]) { return from[uint(p.x)]; }\n"
"kernel void add(device uint *to [[buffer(0)]], device const uint *from [[buffer(1)]], constant uint2 &n [[buffer(2)]]) {\n"
"  uint sum = 0; for (uint k = 0; k < n.x; k++) for (uint i = 0; i < n.y; i++) sum += from[k * (4 + n.y) + 4 + i]; to[0] = sum; }\n";

enum { kSpin = 200000, kSide = 64 };
static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLLibrary> gLibrary;
static NSMutableDictionary<NSString *, id<MTLComputePipelineState>> *gKernels;
static id<MTLRenderPipelineState> gPutDraw, gPainted;
static id<MTLTexture> gTarget;
static int gCase, gBad, gSaid;

#define BAD(...) do { gBad++; if (gSaid++ < 6) printf("  case %d: %s\n", gCase, [NSString stringWithFormat:__VA_ARGS__].UTF8String); } while (0)

static id<MTLComputePipelineState> kernel(NSString *name)
{
	id<MTLComputePipelineState> k = gKernels[name];
	if (!k) {
		NSError *error = nil;
		k = [gDevice newComputePipelineStateWithFunction:[gLibrary newFunctionWithName:name] error:&error];
		if (!k) {
			printf("no kernel %s: %s\n", name.UTF8String, error.localizedDescription.UTF8String);
			exit(1);
		}
		gKernels[name] = k;
	}
	return k;
}

static id<MTLRenderPipelineState> drawing(NSString *fragment)
{
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [gLibrary newFunctionWithName:@"full"], d.fragmentFunction = [gLibrary newFunctionWithName:fragment];
	d.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
	NSError *error = nil;
	id<MTLRenderPipelineState> p = [gDevice newRenderPipelineStateWithDescriptor:d error:&error];
	if (!p) {
		printf("no pipeline: %s\n", error.localizedDescription.UTF8String);
		exit(1);
	}
	return p;
}

static void waitFor(id<MTLCommandBuffer> cb, dispatch_semaphore_t done)
{
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC))) {
		printf("case %d: a command buffer did not complete in 10 s: stopped\n", gCase);
		_exit(1);
	}
}
static dispatch_semaphore_t commit(id<MTLCommandBuffer> cb)
{
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[cb addCompletedHandler:^(id<MTLCommandBuffer> b) { dispatch_semaphore_signal(done); }];
	[cb commit];
	return done;
}
static NSError *ran(id<MTLCommandBuffer> cb)
{
	waitFor(cb, commit(cb));
	return cb.status == MTLCommandBufferStatusCompleted ? nil : cb.error ?: [NSError errorWithDomain:@"no error given" code:0 userInfo:nil];
}
static void run(id<MTLCommandBuffer> cb)
{
	NSError *const error = ran(cb);
	if (error)
		BAD(@"command buffer: %@", error.localizedDescription);
}

static id<MTLRenderCommandEncoder> pass(id<MTLCommandBuffer> cb)
{
	MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor];
	p.colorAttachments[0].texture = gTarget, p.colorAttachments[0].loadAction = MTLLoadActionClear, p.colorAttachments[0].storeAction = MTLStoreActionStore;
	return [cb renderCommandEncoderWithDescriptor:p];
}
static void drawInto(id<MTLCommandBuffer> cb)   // a pass in between, with a draw whose shader writes no buffer
{
	static id<MTLBuffer> colours;
	colours = colours ?: [gDevice newBufferWithLength:kSide * 16 options:0];
	id<MTLRenderCommandEncoder> e = pass(cb);
	[e setRenderPipelineState:gPainted], [e setFragmentBuffer:colours offset:0 atIndex:0];
	[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
	[e endEncoding];
}

static id<MTLBuffer> zeroed(NSUInteger bytes) { return [gDevice newBufferWithLength:bytes options:MTLResourceStorageModeShared]; }

typedef struct { uint32_t n[3]; } Counts;
typedef enum { ByCpu, ByKernel, ByCopy, ByKernelAndCopy, ByDraw, Writers } Writer;
static const char *const kWriters[Writers] = { "the CPU", "a kernel", "a blit", "a kernel and a blit", "a draw" };

typedef enum { Shared, WriteCombined, Managed, Private, PrivateLarge, Heap, Modes } Mode;
static const char *const kModes[Modes] = { "shared", "shared, write-combined", "managed", "private", "private, 4 MB", "heap" };
static id<MTLBuffer> arguments(Mode mode, NSUInteger bytes)
{
	const MTLResourceOptions options[Modes] = { MTLResourceStorageModeShared, MTLResourceStorageModeShared | MTLResourceCPUCacheModeWriteCombined,
		MTLResourceStorageModeManaged, MTLResourceStorageModePrivate, MTLResourceStorageModePrivate, MTLResourceStorageModePrivate };
	if (mode == PrivateLarge)
		bytes = 4 << 20;
	if (mode != Heap)
		return [gDevice newBufferWithLength:bytes options:options[mode]];
	MTLHeapDescriptor *d = [MTLHeapDescriptor new];
	d.size = 1 << 20, d.storageMode = MTLStorageModePrivate;
	id<MTLHeap> heap = [gDevice newHeapWithDescriptor:d];
	(void)[heap newBufferWithLength:256 options:options[mode]];   // (not at the heap's start)
	return [heap newBufferWithLength:bytes options:options[mode]];
}

// `counts` into `args` at `offset`, by `writer`; a CPU's write only where the CPU reaches the buffer
static void put(id<MTLCommandBuffer> cb, Writer writer, id<MTLBuffer> args, NSUInteger offset, Counts counts)
{
	const uint32_t how[4] = { counts.n[0], counts.n[1], counts.n[2], kSpin };
	id<MTLBuffer> from = args;
	NSUInteger at = offset;
	if (writer == ByCpu) {
		memcpy((uint8_t *)args.contents + offset, counts.n, 12);
		if (args.storageMode == MTLStorageModeManaged)
			[args didModifyRange:NSMakeRange(offset, 12)];
		return;
	}
	if (writer == ByCopy || writer == ByKernelAndCopy)
		from = zeroed(64), at = 16;
	if (writer == ByCopy)
		memcpy((uint8_t *)from.contents + at, counts.n, 12);
	if (writer == ByKernel || writer == ByKernelAndCopy) {
		id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
		[e setComputePipelineState:kernel(@"put")];
		[e setBuffer:from offset:at atIndex:0], [e setBytes:how length:sizeof how atIndex:1];
		[e dispatchThreadgroups:MTLSizeMake(1, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
		[e endEncoding];
	}
	if (from != args) {
		id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
		[b copyFromBuffer:from sourceOffset:at toBuffer:args destinationOffset:offset size:12];
		[b endEncoding];
	}
	if (writer == ByDraw) {
		id<MTLRenderCommandEncoder> e = pass(cb);
		[e setRenderPipelineState:gPutDraw];
		[e setFragmentBuffer:args offset:offset atIndex:0], [e setFragmentBytes:how length:sizeof how atIndex:1];
		[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
		[e endEncoding];
	}
}

static uint32_t threadsOf(Counts c, MTLSize s) { return (uint32_t)(c.n[0] * s.width * c.n[1] * s.height * c.n[2] * s.depth); }

static void bindMark(id<MTLComputeCommandEncoder> e, NSString *name, id<MTLBuffer> out, NSUInteger at, uint32_t cells)
{
	const NSUInteger to = [name isEqual:@"mark4"] ? 3 : [name isEqual:@"mark5"] ? 4 : 0;
	const NSUInteger n = [name isEqual:@"mark3"] ? 2 : [name isEqual:@"mark5"] ? 0 : [name isEqual:@"mark31"] ? 30 : 1;
	[e setComputePipelineState:kernel(name)];
	[e setBuffer:out offset:at atIndex:to], [e setBytes:&cells length:4 atIndex:n];
}

static void check(id<MTLBuffer> out, NSUInteger at, uint32_t cells, Counts c, MTLSize s, NSString *what)
{
	const uint32_t *o = (const uint32_t *)((const uint8_t *)out.contents + at), threads = threadsOf(c, s);
	const uint32_t grid[3] = { threads ? c.n[0] * (uint32_t)s.width : 0, threads ? c.n[1] * (uint32_t)s.height : 0, threads ? c.n[2] * (uint32_t)s.depth : 0 };
	uint32_t wrong = 0, first = 0;
	for (uint32_t i = 0; i < cells; i++)
		if (o[4 + i] != (i < threads ? 1 : 0) && !wrong++)
			first = i;
	if (memcmp(o, grid, 12) || wrong)
		BAD(@"%@: a grid of %u x %u x %u, not %u x %u x %u; %u of %u threads wrong (the first, %u, reads %u)", what, o[0], o[1], o[2], grid[0], grid[1], grid[2],
		    wrong, cells, first, o[4 + first]);
}

// One indirect dispatch of `name` with `counts` from `writer`
static void one(NSString *name, Writer writer, Mode mode, NSUInteger offset, Counts counts, MTLSize size, uint32_t cells, NSString *what)
{
	@autoreleasepool {
		id<MTLBuffer> args = arguments(mode, offset + 12 + 64), out = zeroed(16 + 4 * (NSUInteger)cells);
		if (!args || !out) {
			BAD(@"%@: no buffer", what);
			return;
		}
		if (args.storageMode != MTLStorageModePrivate) {   // what must not be read
			const Counts decoy = { { 2, 1, 1 } };
			put(nil, ByCpu, args, offset, decoy);
		} else {
			id<MTLCommandBuffer> cb = [gQueue commandBuffer];
			id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
			[b fillBuffer:args range:NSMakeRange(0, offset + 12) value:0];
			[b endEncoding];
			run(cb);
		}
		id<MTLCommandBuffer> cb = [gQueue commandBuffer];
		put(cb, writer, args, offset, counts);
		id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
		bindMark(e, name, out, 0, cells);
		[e dispatchThreadgroupsWithIndirectBuffer:args indirectBufferOffset:offset threadsPerThreadgroup:size];
		[e endEncoding];
		run(cb);
		check(out, 0, cells, counts, size, what);
	}
}

static const Counts kSome = { { 5, 3, 2 } };

static void writerCase(Writer writer)
{
	for (int mode = 0; mode < Modes; mode++)
		if (writer != ByCpu || mode < Private)
			one(@"mark2", writer, mode, 0, kSome, MTLSizeMake(8, 4, 1), 1024, [NSString stringWithFormat:@"%s, %s", kWriters[writer], kModes[mode]]);
}
static void byCpu(void) { writerCase(ByCpu); }
static void byKernel(void) { writerCase(ByKernel); }
static void byBlit(void) { writerCase(ByCopy), writerCase(ByKernelAndCopy); }
static void byDraw(void) { writerCase(ByDraw); }

static void offsets(void)
{
	const NSUInteger at[] = { 4, 8, 12, 60, 124, 256, 4084, 4092, 65524 };
	for (size_t i = 0; i < sizeof at / sizeof *at; i++)
		for (int mode = Shared; mode <= Private; mode += Private - Shared)
			one(@"mark2", ByKernel, mode, at[i], kSome, MTLSizeMake(4, 4, 2), 1024, [NSString stringWithFormat:@"offset %lu, %s", (unsigned long)at[i], kModes[mode]]);
}

static void grids(void)
{
	NSArray<NSString *> *const names = @[ @"mark2", @"mark3", @"mark4", @"mark5", @"mark31" ];
	const Counts counts[] = { { { 1, 1, 1 } }, { { 1, 1, 7 } }, { { 1, 9, 1 } }, { { 33, 2, 1 } }, { { 3, 4, 5 } } };
	const MTLSize sizes[] = { { 1, 1, 1 }, { 64, 1, 1 }, { 3, 5, 7 }, { 8, 8, 1 }, { 1, 1, 13 } };
	for (NSString *name in names)
		for (int c = 0; c < 5; c++)
			for (int s = 0; s < 5; s++)
				one(name, ByKernel, (c + s) % 2 ? Private : Shared, 0, counts[c], sizes[s], threadsOf(counts[c], sizes[s]) + 100,
				    [NSString stringWithFormat:@"%@, %u x %u x %u groups of %lu x %lu x %lu", name, counts[c].n[0], counts[c].n[1], counts[c].n[2],
				                               (unsigned long)sizes[s].width, (unsigned long)sizes[s].height, (unsigned long)sizes[s].depth]);
}

static void nothing(void)
{
	const Counts counts[] = { { { 0, 0, 0 } }, { { 0, 3, 2 } }, { { 5, 0, 2 } }, { { 5, 3, 0 } }, { { 0, 0, 1 } }, { { 0, 0xffffffff, 0xffffffff } } };
	for (int w = ByCpu; w < Writers; w++)
		for (int c = 0; c < 6; c++)
			one(@"mark2", w, Shared, 0, counts[c], MTLSizeMake(8, 4, 1), 256, [NSString stringWithFormat:@"%s, %u x %u x %u groups", kWriters[w], counts[c].n[0], counts[c].n[1], counts[c].n[2]]);
	// and what follows one in its encoder still runs
	id<MTLBuffer> args = zeroed(64), out = zeroed(2 * (16 + 4 * 256));
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	put(cb, ByKernel, args, 0, (Counts) { { 0, 1, 1 } });
	put(cb, ByKernel, args, 12, (Counts) { { 3, 1, 1 } });
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	for (int i = 0; i < 2; i++) {
		bindMark(e, @"mark2", out, i * (16 + 4 * 256), 256);
		[e dispatchThreadgroupsWithIndirectBuffer:args indirectBufferOffset:12 * i threadsPerThreadgroup:MTLSizeMake(32, 1, 1)];
	}
	[e endEncoding];
	run(cb);
	check(out, 0, 256, (Counts) { { 0, 1, 1 } }, MTLSizeMake(32, 1, 1), @"nothing, then something: the first");
	check(out, 16 + 4 * 256, 256, (Counts) { { 3, 1, 1 } }, MTLSizeMake(32, 1, 1), @"nothing, then something: the second");
}

// Kernels with threadgroup memory and a texture, and with a stack
static void kernels(void)
{
	if ([gDevice newComputePipelineStateWithFunction:[gLibrary newFunctionWithName:@"markStack"] error:nil])
		one(@"markStack", ByKernel, Private, 0, kSome, MTLSizeMake(8, 4, 1), 1024, @"with a stack");
	else
		printf("  (no pipeline for a kernel with a stack, whose scratch memory an older kext does not size right: left out)\n");
	id<MTLBuffer> args = zeroed(64), out = zeroed(16 + 4 * 1024), pixels = zeroed(256 * 2);
	MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:64 height:2 mipmapped:NO];
	d.usage = MTLTextureUsageShaderWrite, d.storageMode = MTLStorageModePrivate;
	id<MTLTexture> seen = [gDevice newTextureWithDescriptor:d];
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	put(cb, ByKernel, args, 0, kSome);
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	bindMark(e, @"markLocal", out, 0, 1024);
	[e setThreadgroupMemoryLength:16 atIndex:0], [e setTexture:seen atIndex:0];
	[e dispatchThreadgroupsWithIndirectBuffer:args indirectBufferOffset:0 threadsPerThreadgroup:MTLSizeMake(16, 2, 1)];
	[e endEncoding];
	id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
	[b copyFromTexture:seen sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(64, 1, 1) toBuffer:pixels
	    destinationOffset:0 destinationBytesPerRow:256 destinationBytesPerImage:256];
	[b endEncoding];
	run(cb);
	check(out, 0, 1024, kSome, MTLSizeMake(16, 2, 1), @"with threadgroup memory");
	for (uint32_t x = 0; x < 64; x++)
		if (((const uint32_t *)pixels.contents)[x] != (x + 1) * 0x01010101u) {
			BAD(@"its texture: texel %u is 0x%08x", x, ((const uint32_t *)pixels.contents)[x]);
			break;
		}
}

// Dispatches that each size the next. inOne: all in one encoder (0), an encoder each (1), a render pass between (2), a command buffer each (3)
static void chainOf(int links, int inOne, Mode mode, MTLDispatchType type)
{
	@autoreleasepool {
		id<MTLBuffer> args = arguments(mode, 12 * (links + 1)), counted = zeroed(4 * links), back = zeroed(12 * (links + 1));
		NSMutableArray<dispatch_semaphore_t> *waits = [NSMutableArray array];
		NSMutableArray<id<MTLCommandBuffer>> *all = [NSMutableArray array];
		id<MTLCommandBuffer> cb = [gQueue commandBuffer];
		put(cb, ByKernel, args, 0, kSome);
		id<MTLComputeCommandEncoder> e = nil;
		for (uint32_t i = 0; i < links; i++) {
			if (!e)
				e = [cb computeCommandEncoderWithDispatchType:type];
			const uint32_t link[2] = { i, i % 10 ? 100 : 20000 };
			[e setComputePipelineState:kernel(@"chain")];
			[e setBuffer:counted offset:0 atIndex:0], [e setBuffer:args offset:0 atIndex:1], [e setBytes:link length:sizeof link atIndex:2];
			[e dispatchThreadgroupsWithIndirectBuffer:args indirectBufferOffset:12 * i threadsPerThreadgroup:MTLSizeMake(4, 2, 1)];
			if (type == MTLDispatchTypeConcurrent)
				[e memoryBarrierWithScope:MTLBarrierScopeBuffers];
			if (!inOne)
				continue;
			[e endEncoding], e = nil;
			if (inOne == 2)
				drawInto(cb);
			if (inOne == 3)
				[all addObject:cb], [waits addObject:commit(cb)], cb = [gQueue commandBuffer];
		}
		[e endEncoding];
		id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
		[b copyFromBuffer:args sourceOffset:0 toBuffer:back destinationOffset:0 size:12 * (links + 1)];
		[b endEncoding];
		run(cb);
		for (NSUInteger i = 0; i < all.count; i++) {
			waitFor(all[i], waits[i]);
			if (all[i].status != MTLCommandBufferStatusCompleted)
				BAD(@"command buffer %lu: %@", (unsigned long)i, all[i].error.localizedDescription);
		}
		Counts c = kSome;
		const uint32_t *got = counted.contents;
		const Counts *read = back.contents;
		for (uint32_t i = 0; i <= links; i++) {
			if (memcmp(&read[i], &c, 12) || (i < links && got[i] != threadsOf(c, MTLSizeMake(4, 2, 1)))) {
				BAD(@"%d links, way %d, %s: link %u: %u x %u x %u groups, not %u x %u x %u; %u threads, not %u", links, inOne, kModes[mode], i, read[i].n[0], read[i].n[1],
				    read[i].n[2], c.n[0], c.n[1], c.n[2], i < links ? got[i] : 0, i < links ? threadsOf(c, MTLSizeMake(4, 2, 1)) : 0);
				break;
			}
			const uint32_t q = c.n[0] * 100 + c.n[1] * 10 + c.n[2] + i;
			c = (Counts) { { q * 7 % 11 + 1, q * 5 % 7 + 1, q % 3 + 1 } };
		}
	}
}
static void chainOneEncoder(void) { chainOf(100, 0, Shared, MTLDispatchTypeSerial), chainOf(100, 0, Private, MTLDispatchTypeSerial); }
static void chainEncoders(void) { chainOf(100, 1, Shared, MTLDispatchTypeSerial), chainOf(100, 1, PrivateLarge, MTLDispatchTypeSerial); }
static void chainPasses(void) { chainOf(100, 2, Shared, MTLDispatchTypeSerial), chainOf(100, 2, Private, MTLDispatchTypeSerial); }
static void chainCommandBuffers(void) { chainOf(50, 3, Shared, MTLDispatchTypeSerial), chainOf(50, 3, Private, MTLDispatchTypeSerial); }
static void chainConcurrent(void) { chainOf(100, 0, Shared, MTLDispatchTypeConcurrent), chainOf(100, 0, Private, MTLDispatchTypeConcurrent); }
static void chainLong(void) { chainOf(1300, 0, Private, MTLDispatchTypeSerial); }   // (more than the driver keeps places for)

// A concurrent encoder: eight writers at once, a barrier, eight indirect dispatches at once, a barrier, a kernel that reads what all of them wrote
static void concurrent(void)
{
	enum { kJobs = 8, kCells = 4096 };
	const NSUInteger step = 16 + 4 * kCells;
	const MTLSize size = { 16, 2, 1 };
	Counts counts[kJobs];
	uint32_t threads = 0;
	for (uint32_t i = 0; i < kJobs; i++)
		counts[i] = (Counts) { { i + 1, i % 3 + 1, i == 5 ? 0 : 2 } }, threads += threadsOf(counts[i], size);
	for (int mode = Shared; mode <= Private; mode += Private - Shared) {
		id<MTLBuffer> args = arguments(mode, 12 * kJobs), out = zeroed(step * kJobs), sum = zeroed(16);
		id<MTLCommandBuffer> cb = [gQueue commandBuffer];
		id<MTLComputeCommandEncoder> e = [cb computeCommandEncoderWithDispatchType:MTLDispatchTypeConcurrent];
		for (uint32_t i = 0; i < kJobs; i++) {
			const uint32_t how[4] = { counts[i].n[0], counts[i].n[1], counts[i].n[2], kSpin };
			[e setComputePipelineState:kernel(@"put")];
			[e setBuffer:args offset:12 * i atIndex:0], [e setBytes:how length:sizeof how atIndex:1];
			[e dispatchThreadgroups:MTLSizeMake(1, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
		}
		[e memoryBarrierWithScope:MTLBarrierScopeBuffers];
		for (uint32_t i = 0; i < kJobs; i++) {
			bindMark(e, @"mark2", out, step * i, kCells);
			[e dispatchThreadgroupsWithIndirectBuffer:args indirectBufferOffset:12 * i threadsPerThreadgroup:size];
		}
		[e memoryBarrierWithScope:MTLBarrierScopeBuffers];
		const uint32_t n[2] = { kJobs, kCells };
		[e setComputePipelineState:kernel(@"add")];
		[e setBuffer:sum offset:0 atIndex:0], [e setBuffer:out offset:0 atIndex:1], [e setBytes:n length:sizeof n atIndex:2];
		[e dispatchThreadgroups:MTLSizeMake(1, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
		[e endEncoding];
		run(cb);
		for (uint32_t i = 0; i < kJobs; i++)
			check(out, step * i, kCells, counts[i], size, [NSString stringWithFormat:@"%s, job %u", kModes[mode], i]);
		if (*(const uint32_t *)sum.contents != threads)
			BAD(@"%s: the kernel after them added up %u, not %u", kModes[mode], *(const uint32_t *)sum.contents, threads);
	}
}

// One buffer's counts written again between the dispatches that read them, and one written by the dispatch that reads it
static void again(void)
{
	enum { kTimes = 20, kCells = 1024 };
	const NSUInteger step = 16 + 4 * kCells;
	id<MTLBuffer> args = arguments(Private, 64), out = zeroed(step * kTimes);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	for (uint32_t i = 0; i < kTimes; i++) {
		const uint32_t how[4] = { i % 7 + 1, i % 2 + 1, 1, i % 4 ? 0 : kSpin };
		[e setComputePipelineState:kernel(@"put")];
		[e setBuffer:args offset:0 atIndex:0], [e setBytes:how length:sizeof how atIndex:1];
		[e dispatchThreadgroups:MTLSizeMake(1, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
		bindMark(e, @"mark2", out, step * i, kCells);
		[e dispatchThreadgroupsWithIndirectBuffer:args indirectBufferOffset:0 threadsPerThreadgroup:MTLSizeMake(32, 1, 1)];
	}
	[e endEncoding];
	run(cb);
	for (uint32_t i = 0; i < kTimes; i++)
		check(out, step * i, kCells, (Counts) { { i % 7 + 1, i % 2 + 1, 1 } }, MTLSizeMake(32, 1, 1), [NSString stringWithFormat:@"written again, %u", i]);

	id<MTLBuffer> own = zeroed(16 + 4 * 512);   // the grid it saw, 64 x 2 x 1, over the counts 2 x 2 x 1
	cb = [gQueue commandBuffer];
	put(cb, ByKernel, own, 0, (Counts) { { 2, 2, 1 } });
	e = [cb computeCommandEncoder];
	bindMark(e, @"mark2", own, 0, 512);
	[e dispatchThreadgroupsWithIndirectBuffer:own indirectBufferOffset:0 threadsPerThreadgroup:MTLSizeMake(32, 1, 1)];
	[e endEncoding];
	run(cb);
	check(own, 0, 512, (Counts) { { 2, 2, 1 } }, MTLSizeMake(32, 1, 1), @"its own counts written over");
}

// Counts from another queue's command buffer, behind a shared event; from the CPU between two; and from the CPU while the card has other work
static void queues(void)
{
	id<MTLCommandQueue> other = [gDevice newCommandQueue];
	id<MTLSharedEvent> event = [gDevice newSharedEvent];
	for (uint32_t round = 0; round < 10; round++) {
		id<MTLBuffer> args = arguments(round % 2 ? Private : Shared, 64), out = zeroed(16 + 4 * 1024);
		const Counts c = { { round + 1, 2, 1 } };
		id<MTLCommandBuffer> reads = [gQueue commandBuffer], writes = [other commandBuffer];
		[reads encodeWaitForEvent:event value:round + 1];
		id<MTLComputeCommandEncoder> e = [reads computeCommandEncoder];
		bindMark(e, @"mark2", out, 0, 1024);
		[e dispatchThreadgroupsWithIndirectBuffer:args indirectBufferOffset:0 threadsPerThreadgroup:MTLSizeMake(16, 1, 1)];
		[e endEncoding];
		put(writes, ByKernel, args, 0, c);
		[writes encodeSignalEvent:event value:round + 1];
		dispatch_semaphore_t first = commit(reads), second = commit(writes);
		waitFor(writes, second), waitFor(reads, first);
		check(out, 0, 1024, c, MTLSizeMake(16, 1, 1), [NSString stringWithFormat:@"from another queue, %u", round]);
	}
	id<MTLBuffer> args = zeroed(64), scrap = zeroed(64);
	for (uint32_t round = 0; round < 20; round++) {
		id<MTLBuffer> out = zeroed(16 + 4 * 1024);
		const Counts c = { { round % 5 + 1, round % 3 + 1, 1 } };
		id<MTLCommandBuffer> busy = [other commandBuffer], cb = [gQueue commandBuffer];
		put(busy, ByKernel, scrap, 0, c);
		dispatch_semaphore_t done = commit(busy);
		put(cb, ByCpu, args, 0, c);
		id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
		bindMark(e, @"mark2", out, 0, 1024);
		[e dispatchThreadgroupsWithIndirectBuffer:args indirectBufferOffset:0 threadsPerThreadgroup:MTLSizeMake(16, 2, 1)];
		[e endEncoding];
		run(cb);
		waitFor(busy, done);
		check(out, 0, 1024, c, MTLSizeMake(16, 2, 1), [NSString stringWithFormat:@"from the CPU with the card at work, %u", round]);
	}
}

// A render pass draws with what an indirect dispatch made; the CPU's counts beside it
static void rendered(void)
{
	for (int w = ByCpu; w < Writers; w++) {
		id<MTLBuffer> args = zeroed(64), colours = arguments(Private, 64 * 16), pixels = zeroed(kSide * kSide * 4);
		id<MTLCommandBuffer> cb = [gQueue commandBuffer];
		id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
		[b fillBuffer:colours range:NSMakeRange(0, 64 * 16) value:0];
		[b endEncoding];
		put(cb, w, args, 0, (Counts) { { 3, 1, 1 } });   // the first 48 columns
		id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
		[e setComputePipelineState:kernel(@"paint")], [e setBuffer:colours offset:0 atIndex:0];
		[e dispatchThreadgroupsWithIndirectBuffer:args indirectBufferOffset:0 threadsPerThreadgroup:MTLSizeMake(16, 1, 1)];
		[e endEncoding];
		id<MTLRenderCommandEncoder> r = pass(cb);
		[r setRenderPipelineState:gPainted], [r setFragmentBuffer:colours offset:0 atIndex:0];
		[r drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
		[r endEncoding];
		b = [cb blitCommandEncoder];
		[b copyFromTexture:gTarget sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(kSide, kSide, 1) toBuffer:pixels
		    destinationOffset:0 destinationBytesPerRow:kSide * 4 destinationBytesPerImage:kSide * kSide * 4];
		[b endEncoding];
		run(cb);
		for (uint32_t i = 0; i < kSide * kSide; i++) {
			const uint32_t x = i % kSide, want = x < 48 ? 0xff00ff00u | (x + 1) : 0, got = ((const uint32_t *)pixels.contents)[i];
			if (got != want) {
				BAD(@"counts by %s: pixel %u, %u is 0x%08x, not 0x%08x", kWriters[w], x, i / kSide, got, want);
				break;
			}
		}
	}
}

static void large(void)
{
	const struct { Counts c; MTLSize s; } sizes[] = { { { { 100000, 1, 1 } }, { 32, 1, 1 } }, { { { 2, 65535, 1 } }, { 4, 1, 1 } }, { { { 2, 65536, 1 } }, { 4, 1, 1 } },
		{ { { 1, 3, 65537 } }, { 2, 2, 1 } }, { { { 1, 524281, 1 } }, { 4, 1, 1 } }, { { { 1, 70001, 2 } }, { 1, 7, 1 } } };
	for (size_t i = 0; i < sizeof sizes / sizeof *sizes; i++)
		for (int w = ByCpu; w <= ByKernel; w++)
			one(@"mark2", w, Shared, 0, sizes[i].c, sizes[i].s, threadsOf(sizes[i].c, sizes[i].s) + 64,
			    [NSString stringWithFormat:@"%s, %u x %u x %u groups", kWriters[w], sizes[i].c.n[0], sizes[i].c.n[1], sizes[i].c.n[2]]);
}

// `counts` must give an error, run no thread and leave the card able to go on
static void refuse(Writer writer, Counts counts, MTLSize size, NSUInteger offset, NSUInteger room, NSString *what)
{
	id<MTLBuffer> args = zeroed(room), out = zeroed(16 + 4 * 256);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	if (offset + 12 <= room)
		put(cb, writer, args, offset, counts);
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	bindMark(e, @"mark2", out, 0, 256);
	[e dispatchThreadgroupsWithIndirectBuffer:args indirectBufferOffset:offset threadsPerThreadgroup:size];
	[e endEncoding];
	NSError *error = ran(cb);
	if (!error)
		BAD(@"%@: no error", what);
	check(out, 0, 256, (Counts) { { 0, 0, 0 } }, size, what);
	one(@"mark2", ByKernel, Shared, 0, kSome, MTLSizeMake(8, 4, 1), 1024, [what stringByAppendingString:@", the next one"]);
}
static void outside(void)
{
	refuse(ByKernel, kSome, MTLSizeMake(8, 1, 1), 4096, 4096, @"counts past the end of their buffer");
	refuse(ByKernel, kSome, MTLSizeMake(8, 1, 1), 4088, 4096, @"counts half past the end of their buffer");
}
static void tooMany(void)
{
	const Counts c = { { 0xffffffff, 65536, 1 } };
	refuse(ByCpu, c, MTLSizeMake(1, 1, 1), 0, 64, @"2^48 groups by the CPU");
	refuse(ByKernel, c, MTLSizeMake(1, 1, 1), 0, 64, @"2^48 groups by a kernel");
	refuse(ByKernel, (Counts) { { 0xffffffff, 0x80000000, 3 } }, MTLSizeMake(1, 1, 1), 0, 64, @"2^64 groups by a kernel");
}
// 2^32 + 64 threads in a row. (Read by the CPU, the grid's size wraps to 64: 67 million groups, of which one does something, and no error)
static void tooWide(void) { refuse(ByKernel, (Counts) { { 0x04000001, 1, 1 } }, MTLSizeMake(64, 1, 1), 0, 64, @"a grid past 32 bits"); }

int main(int argc, char **argv)
{
	setvbuf(stdout, NULL, _IOLBF, 0);
	@autoreleasepool {
		static const struct { const char *name; void (*run)(void); } cases[] = {
			{ "counts by the CPU", byCpu }, { "counts by a kernel", byKernel }, { "counts by a blit", byBlit }, { "counts by a draw", byDraw }, { "offsets", offsets },
			{ "grids, groups and arguments of several sizes", grids }, { "nothing to run", nothing }, { "threadgroup memory, a texture, a stack", kernels },
			{ "a chain of 100 in one encoder", chainOneEncoder }, { "a chain of 100, an encoder each", chainEncoders },
			{ "a chain of 100, a render pass between", chainPasses }, { "a chain of 50, a command buffer each", chainCommandBuffers },
			{ "a chain of 100 in a concurrent encoder", chainConcurrent }, { "a chain of 1300", chainLong }, { "a concurrent encoder", concurrent },
			{ "counts written again", again }, { "other queues, the CPU meanwhile", queues }, { "drawn with", rendered }, { "large counts", large },
			{ "refused: outside the buffer", outside }, { "refused: too many groups", tooMany }, { "refused: a grid past 32 bits", tooWide },
		};
		const int count = sizeof cases / sizeof *cases, first = argc > 1 ? atoi(argv[1]) : 1, last = argc > 2 ? atoi(argv[2]) : argc > 1 ? first : count;
		gDevice = MTLCreateSystemDefaultDevice();
		gQueue = [gDevice newCommandQueue];
		gKernels = [NSMutableDictionary dictionary];
		NSError *error = nil;
		gLibrary = [gDevice newLibraryWithSource:kSource options:nil error:&error];
		if (!gLibrary)
			return printf("no library: %s\n", error.localizedDescription.UTF8String), 1;
		gPutDraw = drawing(@"putDraw"), gPainted = drawing(@"painted");
		MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:kSide height:kSide mipmapped:NO];
		d.storageMode = MTLStorageModePrivate, d.usage = MTLTextureUsageRenderTarget;
		gTarget = [gDevice newTextureWithDescriptor:d];
		printf("%s\n", gDevice.name.UTF8String);
		int wrong = 0, run = 0;
		for (gCase = MAX(first, 1); gCase <= MIN(last, count); gCase++) @autoreleasepool {
			gBad = gSaid = 0;
			cases[gCase - 1].run();
			printf("%2d %-46s %s\n", gCase, cases[gCase - 1].name, gBad ? "WRONG" : "ok");
			wrong += gBad != 0, run++;
		}
		printf("%d of %d cases wrong\n", wrong, run);
		return wrong || !run;
	}
}
