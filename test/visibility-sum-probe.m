// visibility-sum-probe: visibility results (occlusion queries) exactly as a small rasteriser on the CPU counts them. Lists of rectangles on
// pixel boundaries, drawn at random depths, modes and offsets; many draws and passes, samples, layers, indirect draws and indirect command
// buffers, draws that touch nothing, results in every storage mode, and read behind the pass by a blit, a kernel, a vertex function and
// another command buffer. visibility-probe.m has the basic cases (and several viewports). Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/visibility-sum-probe.m -o visibility-sum-probe
//   ./visibility-sum-probe [from [to]]   (RDNA4_CARDCOUNTS=0: the CPU adds the counts up)
#import <Metal/Metal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"struct R { float4 rect; float z; uint layered, pad[2]; };\n"
"struct V { float4 position [[position]]; };\n"
"struct L { float4 position [[position]]; uint layer [[render_target_array_index]]; };\n"
"static float4 corner(float4 r, float z, uint v) { float2 p = mix(r.xy, r.zw, float2(v & 1, v >> 1)) / 32 - 1; return float4(p.x, -p.y, z, 1); }\n"
"vertex V rect(uint v [[vertex_id]], constant R &r [[buffer(0)]]) { return { corner(r.rect, r.z, v) }; }\n"
"vertex L layered(uint v [[vertex_id]], uint i [[instance_id]], constant R &r [[buffer(0)]]) { return { corner(r.rect, r.z, v), i }; }\n"
// a rectangle as wide as the count before it plus one, and a pixel high
"vertex V counted(uint v [[vertex_id]], device const uint2 &n [[buffer(0)]]) { return { corner(float4(0, 0, min(n.x + 1, 64u), 1), 0.5, v) }; }\n"
"fragment float4 white() { return 1; }\n"
"struct Two { float4 a [[color(0)]], b [[color(1)]]; };\n"
"fragment Two two() { return { 1, 1 }; }\n"
"fragment float4 half_kept(float4 p [[position]]) { if (int(p.x) & 1) discard_fragment(); return 1; }\n"
"fragment float4 tally(device atomic_uint &n [[buffer(0)]]) { atomic_fetch_add_explicit(&n, 1, memory_order_relaxed); return 1; }\n"
"kernel void copy(device const uint2 *from [[buffer(0)]], device uint2 *to [[buffer(1)]], uint i [[thread_position_in_grid]]) { to[i] = from[i]; }\n"
"kernel void args(device uint *to [[buffer(0)]], constant uint4 &a [[buffer(1)]]) { to[0] = a.x; to[1] = a.y; to[2] = a.z; to[3] = a.w; }\n";

typedef struct { float rect[4], z; uint32_t layered, pad[2]; } R;
enum { kSize = 64, kMost = 1024 };
static const uint64_t U = 0x1111111111111111ull;   // a result no pass writes
static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLLibrary> gLibrary;
static id<MTLDepthStencilState> gLess;
static NSMutableDictionary<NSString *, id> *gPipelines;
static NSString *gWhy;   // of the case that runs

static void fail(NSString *why) { gWhy = gWhy ?: why; }

static uint32_t gSeed;
static uint32_t rnd(uint32_t n) { gSeed = gSeed * 1664525u + 1013904223u; return (uint32_t)(((uint64_t)(gSeed >> 8) * n) >> 24); }

static id<MTLRenderPipelineState> pipeline(NSString *vertex, NSString *fragment, NSUInteger samples, BOOL depth, BOOL icb)
{
	NSString *key = [NSString stringWithFormat:@"%@ %@ %lu %d %d", vertex, fragment, (unsigned long)samples, depth, icb];
	id<MTLRenderPipelineState> p = gPipelines[key];
	if (p)
		return p;
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [gLibrary newFunctionWithName:vertex], d.fragmentFunction = [gLibrary newFunctionWithName:fragment];
	d.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm, d.rasterSampleCount = samples;
	if ([fragment isEqual:@"two"])
		d.colorAttachments[1].pixelFormat = MTLPixelFormatRGBA8Unorm;
	d.depthAttachmentPixelFormat = depth ? MTLPixelFormatDepth32Float : MTLPixelFormatInvalid;
	d.inputPrimitiveTopology = [vertex isEqual:@"layered"] ? MTLPrimitiveTopologyClassTriangle : MTLPrimitiveTopologyClassUnspecified;
	d.supportIndirectCommandBuffers = icb;
	NSError *error = nil;
	p = [gDevice newRenderPipelineStateWithDescriptor:d error:&error];
	if (!p)
		fail([NSString stringWithFormat:@"no pipeline: %@", error.localizedDescription]);
	gPipelines[key] = p;
	return p;
}

static id<MTLComputePipelineState> kernel(NSString *name)
{
	id<MTLComputePipelineState> p = gPipelines[name] ?: [gDevice newComputePipelineStateWithFunction:[gLibrary newFunctionWithName:name] error:nil];
	gPipelines[name] = p;
	return p;
}

static id<MTLTexture> texture(MTLPixelFormat f, NSUInteger samples, NSUInteger layers)
{
	MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:f width:kSize height:kSize mipmapped:NO];
	d.textureType = samples > 1 ? MTLTextureType2DMultisample : layers ? MTLTextureType2DArray : MTLTextureType2D;
	d.sampleCount = samples, d.arrayLength = MAX(layers, 1), d.storageMode = MTLStorageModePrivate, d.usage = MTLTextureUsageRenderTarget;
	return [gDevice newTextureWithDescriptor:d];
}

static id<MTLBuffer> buffer(NSUInteger length, MTLResourceOptions options)
{
	id<MTLBuffer> b = [gDevice newBufferWithLength:length options:options];
	if (options != MTLResourceStorageModePrivate) {
		for (NSUInteger i = 0; i < length / 8; i++)
			((uint64_t *)b.contents)[i] = U;
		if (options == MTLResourceStorageModeManaged)
			[b didModifyRange:NSMakeRange(0, length)];
	}
	return b;
}

static void finish(id<MTLCommandBuffer> b)
{
	dispatch_semaphore_t s = dispatch_semaphore_create(0);
	[b addCompletedHandler:^(id<MTLCommandBuffer> x) { dispatch_semaphore_signal(s); }];
	[b commit];
	if (dispatch_semaphore_wait(s, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC))) {
		printf("FAIL a command buffer not done in 10 s: stopped\n");
		_exit(1);
	}
	if (b.status != MTLCommandBufferStatusCompleted)
		fail(b.error.localizedDescription);
}

static MTLRenderPassDescriptor *passInto(id<MTLBuffer> results, NSUInteger samples, NSUInteger layers, BOOL depth)
{
	MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor];
	p.colorAttachments[0].texture = texture(MTLPixelFormatRGBA8Unorm, samples, layers);
	p.colorAttachments[0].loadAction = MTLLoadActionClear, p.colorAttachments[0].storeAction = MTLStoreActionStore;
	p.renderTargetArrayLength = layers, p.visibilityResultBuffer = results;
	if (depth) {
		p.depthAttachment.texture = texture(MTLPixelFormatDepth32Float, samples, 0);
		p.depthAttachment.loadAction = MTLLoadActionClear, p.depthAttachment.clearDepth = 1, p.depthAttachment.storeAction = MTLStoreActionDontCare;
	}
	return p;
}

// The CPU's side of a pass: the depths, and what each result must be
typedef struct {
	BOOL depth;
	uint32_t samples, layers;
	float z[kSize][kSize];
	uint64_t want[kMost];       // by result
	BOOL boolean[kMost];
	MTLVisibilityResultMode mode;
	NSUInteger at;
} Model;

static void begin(Model *m, BOOL depth, uint32_t samples, uint32_t layers)
{
	memset(m, 0, sizeof *m);
	m->depth = depth, m->samples = samples, m->layers = layers;
	for (int y = 0; y < kSize; y++)
		for (int x = 0; x < kSize; x++)
			m->z[y][x] = 1;
	for (int i = 0; i < kMost; i++)
		m->want[i] = U;
}

static void set(id<MTLRenderCommandEncoder> e, Model *m, MTLVisibilityResultMode mode, NSUInteger at)
{
	[e setVisibilityResultMode:mode offset:8 * at];
	m->mode = mode, m->at = at;
	if (mode != MTLVisibilityResultModeDisabled) {
		m->want[at] = m->want[at] == U ? 0 : m->want[at];
		m->boolean[at] = mode == MTLVisibilityResultModeBoolean;
	}
}

// What a rectangle's samples add to the result set
static void drawn(Model *m, const R *r, uint32_t instances)
{
	uint64_t n = 0;
	for (int y = 0; y < kSize; y++)
		for (int x = 0; x < kSize; x++) {
			if (x + 0.5f < r->rect[0] || x + 0.5f > r->rect[2] || y + 0.5f < r->rect[1] || y + 0.5f > r->rect[3])
				continue;
			if (!m->depth) {
				n += instances;   // (layers: an instance each)
			} else if (r->z < m->z[y][x]) {
				m->z[y][x] = r->z, n++;
			}
		}
	if (m->mode != MTLVisibilityResultModeDisabled)
		m->want[m->at] += n * m->samples;
}

static R randomRect(uint32_t largest)
{
	const uint32_t w = rnd(largest + 1), h = rnd(largest + 1), x = rnd(kSize + 1 - w), y = rnd(kSize + 1 - h);
	return (R) { { x, y, x + w, y + h }, (rnd(15) + 1) / 16.0f };   // (0 wide or high too: nothing)
}

static void rect(id<MTLRenderCommandEncoder> e, Model *m, R r, uint32_t instances)
{
	[e setVertexBytes:&r length:sizeof r atIndex:0];
	[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4 instanceCount:instances];
	drawn(m, &r, instances);
}

static void compare(const Model *m, const void *results, NSUInteger count, NSString *where)
{
	for (NSUInteger i = 0; i < count; i++) {
		const uint64_t want = m->want[i] != U && m->boolean[i] ? m->want[i] != 0 : m->want[i], got = ((const uint64_t *)results)[i];
		if (got != want) {
			fail([NSString stringWithFormat:@"%@: result %lu is %llu, not %llu", where, (unsigned long)i, got, want]);
			return;
		}
	}
}

static void blit(id<MTLCommandBuffer> b, id<MTLBuffer> from, NSUInteger fromAt, id<MTLBuffer> to, NSUInteger toAt, NSUInteger bytes)
{
	id<MTLBlitCommandEncoder> e = [b blitCommandEncoder];
	[e copyFromBuffer:from sourceOffset:fromAt toBuffer:to destinationOffset:toAt size:bytes];
	[e endEncoding];
}

static void copyByKernel(id<MTLCommandBuffer> b, id<MTLBuffer> from, id<MTLBuffer> to, NSUInteger results)
{
	id<MTLComputeCommandEncoder> e = [b computeCommandEncoder];
	[e setComputePipelineState:kernel(@"copy")], [e setBuffer:from offset:0 atIndex:0], [e setBuffer:to offset:0 atIndex:1];
	[e dispatchThreads:MTLSizeMake(results, 1, 1) threadsPerThreadgroup:MTLSizeMake(64, 1, 1)];
	[e endEncoding];
}

typedef struct {
	int draws;                 // in the pass
	int results;               // how many offsets
	int modes;                 // 1 counting, 2 boolean, 3 either (an offset has one), 4 with draws not counted
	uint32_t largest;          // a rectangle's sides
	BOOL depth;
	uint32_t samples, layers;
	int hold;                  // so many draws on average until another offset; 0: each its own
	BOOL again;                // the same mode and offset set before each draw
} Scene;

static MTLVisibilityResultMode modeOf(const Scene *s, int at)
{
	return s->modes == 1 || (s->modes > 2 && at % 3) ? MTLVisibilityResultModeCounting : MTLVisibilityResultModeBoolean;
}

static void scene(id<MTLCommandBuffer> b, id<MTLBuffer> results, const Scene *s, Model *m)
{
	begin(m, s->depth, s->samples, s->layers);
	id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:passInto(results, s->samples, s->layers, s->depth)];
	[e setRenderPipelineState:pipeline(s->layers ? @"layered" : @"rect", @"white", s->samples, s->depth, NO)];
	if (s->depth)
		[e setDepthStencilState:gLess];
	int at = 0;
	for (int i = 0; i < s->draws; i++) {
		if (!i || !s->hold || !rnd(s->hold)) {
			at = s->hold ? (int)rnd(s->results) : i % s->results;
			const BOOL off = s->modes == 4 && !rnd(4);
			set(e, m, off ? MTLVisibilityResultModeDisabled : modeOf(s, at), at);
		} else if (s->again) {
			set(e, m, m->mode, m->at);
		}
		rect(e, m, randomRect(s->largest), MAX(s->layers, 1));
	}
	[e endEncoding];
}

// A pass of the scene, its results read by the CPU: shared, managed (synchronised) or private (copied)
static void one(const Scene *s, MTLResourceOptions options)
{
	Model *m = malloc(sizeof *m);
	id<MTLBuffer> back = buffer(8 * s->results, MTLResourceStorageModeShared), results = options ? buffer(8 * s->results, options) : back;
	id<MTLCommandBuffer> b = [gQueue commandBuffer];
	if (options == MTLResourceStorageModePrivate)
		blit(b, back, 0, results, 0, back.length);
	scene(b, results, s, m);
	if (options == MTLResourceStorageModePrivate) {
		blit(b, results, 0, back, 0, back.length);
	} else if (options == MTLResourceStorageModeManaged) {
		id<MTLBlitCommandEncoder> e = [b blitCommandEncoder];
		[e synchronizeResource:results], [e endEncoding];
	}
	finish(b);
	compare(m, options == MTLResourceStorageModePrivate ? back.contents : results.contents, s->results, @"the pass");
	free(m);
}

// Passes in one command buffer into the same results, copied after each by a blit or a kernel
static void passes(int n, BOOL byKernel, MTLResourceOptions options)
{
	const Scene s = { 6, 5, 3, 48, YES, 1, 0, 2, NO };
	Model *m = malloc(n * sizeof *m);
	id<MTLBuffer> results = buffer(8 * s.results, options), untouched = buffer(8 * s.results, MTLResourceStorageModeShared);
	NSMutableArray<id<MTLBuffer>> *backs = [NSMutableArray array];
	id<MTLCommandBuffer> b = [gQueue commandBuffer];
	for (int i = 0; i < n; i++) {
		[backs addObject:buffer(8 * s.results, MTLResourceStorageModeShared)];
		blit(b, untouched, 0, results, 0, 8 * s.results);
		scene(b, results, &s, &m[i]);
		if (byKernel)
			copyByKernel(b, results, backs[i], s.results);
		else
			blit(b, results, 0, backs[i], 0, 8 * s.results);
	}
	finish(b);
	for (int i = 0; i < n; i++)
		compare(&m[i], backs[i].contents, s.results, [NSString stringWithFormat:@"pass %d", i]);
	free(m);
}

// Each pass draws a rectangle as wide as the count before it plus one: 1, 2, 3 ...
static void chain(MTLResourceOptions options)
{
	enum { kLinks = 40 };
	id<MTLBuffer> zero = buffer(8 * kLinks, MTLResourceStorageModeShared), results = buffer(8 * kLinks, options), back = buffer(8 * kLinks, MTLResourceStorageModeShared);
	memset(zero.contents, 0, zero.length);
	id<MTLCommandBuffer> b = [gQueue commandBuffer];
	blit(b, zero, 0, results, 0, 8 * kLinks);
	for (int i = 1; i < kLinks; i++) {
		id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:passInto(results, 1, 0, NO)];
		[e setRenderPipelineState:pipeline(@"counted", @"white", 1, NO, NO)];
		[e setVisibilityResultMode:MTLVisibilityResultModeCounting offset:8 * i];
		[e setVertexBuffer:results offset:8 * (i - 1) atIndex:0];
		[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
		[e endEncoding];
	}
	blit(b, results, 0, back, 0, 8 * kLinks);
	finish(b);
	for (uint64_t i = 0; i < kLinks; i++)
		if (((const uint64_t *)back.contents)[i] != i) {
			fail([NSString stringWithFormat:@"link %llu counted %llu", i, ((const uint64_t *)back.contents)[i]]);
			return;
		}
}

// Counted by one command buffer, read by a kernel in the next, neither waited for between
static void nextBuffer(void)
{
	const Scene s = { 40, 16, 1, 32, YES, 1, 0, 3, NO };
	enum { kRounds = 20 };
	Model *m = malloc(kRounds * sizeof *m);
	NSMutableArray<id<MTLBuffer>> *backs = [NSMutableArray array];
	id<MTLBuffer> results = buffer(8 * s.results, MTLResourceStorageModePrivate), untouched = buffer(8 * s.results, MTLResourceStorageModeShared);
	id<MTLCommandBuffer> last = nil;
	for (int i = 0; i < kRounds; i++) {
		id<MTLCommandBuffer> b = [gQueue commandBuffer];
		blit(b, untouched, 0, results, 0, 8 * s.results);
		scene(b, results, &s, &m[i]);
		[b commit];
		[backs addObject:buffer(8 * s.results, MTLResourceStorageModeShared)];
		last = [gQueue commandBuffer];
		copyByKernel(last, results, backs[i], s.results);
		if (i + 1 < kRounds)
			[last commit];
	}
	finish(last);
	for (int i = 0; i < kRounds; i++)
		compare(&m[i], backs[i].contents, s.results, [NSString stringWithFormat:@"round %d", i]);
	free(m);
}

// Draws with arguments in a buffer, from the CPU or from a kernel of the same command buffer; every third has no vertices, and counts 0
static void indirect(BOOL byKernel)
{
	enum { kDraws = 24 };
	Model *m = malloc(sizeof *m);
	begin(m, YES, 1, 0);
	id<MTLBuffer> results = buffer(8 * kDraws, MTLResourceStorageModeShared), args = buffer(16 * kDraws, MTLResourceStorageModeShared);
	id<MTLCommandBuffer> b = [gQueue commandBuffer];
	id<MTLComputeCommandEncoder> c = byKernel ? [b computeCommandEncoder] : nil;
	[c setComputePipelineState:kernel(@"args")];
	for (uint32_t i = 0; i < kDraws; i++) {
		const uint32_t a[4] = { i % 3 ? 4 : 0, 1, 0, 0 };
		if (!byKernel) {
			memcpy((uint32_t *)args.contents + 4 * i, a, sizeof a);
			continue;
		}
		[c setBuffer:args offset:16 * i atIndex:0], [c setBytes:a length:sizeof a atIndex:1];
		[c dispatchThreadgroups:MTLSizeMake(1, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
	}
	[c endEncoding];
	id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:passInto(results, 1, 0, YES)];
	[e setRenderPipelineState:pipeline(@"rect", @"white", 1, YES, NO)], [e setDepthStencilState:gLess];
	for (uint32_t i = 0; i < kDraws; i++) {
		const R r = randomRect(kSize);
		set(e, m, MTLVisibilityResultModeCounting, i / 2);   // (two draws a result)
		[e setVertexBytes:&r length:sizeof r atIndex:0];
		[e drawPrimitives:MTLPrimitiveTypeTriangleStrip indirectBuffer:args indirectBufferOffset:16 * i];
		if (i % 3)
			drawn(m, &r, 1);
	}
	[e endEncoding];
	finish(b);
	compare(m, results.contents, kDraws, @"the pass");
	free(m);
}

// An indirect command buffer's draws, between and after others of the same result
static void commands(void)
{
	enum { kDraws = 12 };
	Model *m = malloc(sizeof *m);
	begin(m, YES, 1, 0);
	id<MTLRenderPipelineState> p = pipeline(@"rect", @"white", 1, YES, YES);
	MTLIndirectCommandBufferDescriptor *d = [MTLIndirectCommandBufferDescriptor new];
	d.commandTypes = MTLIndirectCommandTypeDraw, d.inheritBuffers = NO, d.inheritPipelineState = YES;
	d.maxVertexBufferBindCount = 1, d.maxFragmentBufferBindCount = 0;
	id<MTLIndirectCommandBuffer> icb = [gDevice newIndirectCommandBufferWithDescriptor:d maxCommandCount:kDraws options:0];
	id<MTLBuffer> rects = [gDevice newBufferWithLength:256 * kDraws options:0], results = buffer(8 * 4, MTLResourceStorageModeShared);
	R r[kDraws];
	for (int i = 0; i < kDraws; i++) {
		r[i] = randomRect(kSize);
		memcpy((uint8_t *)rects.contents + 256 * i, &r[i], sizeof r[i]);
		id<MTLIndirectRenderCommand> c = [icb indirectRenderCommandAtIndex:i];
		[c setVertexBuffer:rects offset:256 * i atIndex:0];
		[c drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4 instanceCount:1 baseInstance:0];
	}
	id<MTLCommandBuffer> b = [gQueue commandBuffer];
	id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:passInto(results, 1, 0, YES)];
	[e setRenderPipelineState:p], [e setDepthStencilState:gLess], [e useResource:rects usage:MTLResourceUsageRead stages:MTLRenderStageVertex];
	set(e, m, MTLVisibilityResultModeCounting, 0);
	rect(e, m, randomRect(20), 1);
	[e executeCommandsInBuffer:icb withRange:NSMakeRange(0, 8)];
	for (int i = 0; i < 8; i++)
		drawn(m, &r[i], 1);
	rect(e, m, randomRect(20), 1);
	set(e, m, MTLVisibilityResultModeCounting, 2);
	[e executeCommandsInBuffer:icb withRange:NSMakeRange(8, kDraws - 8)];
	for (int i = 8; i < kDraws; i++)
		drawn(m, &r[i], 1);
	[e endEncoding];
	finish(b);
	compare(m, results.contents, 4, @"the pass");
	free(m);
}

// Draws that count beside some that touch nothing: outside the target, cut by an empty scissor, of no size; a result of those alone is 0
static void nothing(void)
{
	Model *m = malloc(sizeof *m);
	begin(m, NO, 1, 0);
	id<MTLBuffer> results = buffer(8 * 8, MTLResourceStorageModeShared);
	id<MTLCommandBuffer> b = [gQueue commandBuffer];
	id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:passInto(results, 1, 0, NO)];
	[e setRenderPipelineState:pipeline(@"rect", @"white", 1, NO, NO)];
	const R off = { { 70, 70, 90, 90 }, 0.5f }, thin = { { 8, 8, 8, 20 }, 0.5f }, all = { { 0, 0, 64, 64 }, 0.5f }, ten = { { 3, 3, 13, 13 }, 0.5f };
	const MTLScissorRect empty = { 10, 10, 0, 0 }, corner = { 0, 0, 7, 5 }, whole = { 0, 0, 64, 64 };
	for (int i = 0; i < 4; i++) {
		set(e, m, i & 1 ? MTLVisibilityResultModeBoolean : MTLVisibilityResultModeCounting, i);
		rect(e, m, off, 1);
		if (i > 1)
			rect(e, m, ten, 1);
		[e setScissorRect:empty];
		[e setVertexBytes:&all length:sizeof all atIndex:0];
		[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
		if (i > 1) {
			[e setScissorRect:corner];
			[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
			m->want[i] += 7 * 5;
		}
		[e setScissorRect:whole];
		rect(e, m, thin, 1);
	}
	set(e, m, MTLVisibilityResultModeCounting, 5);   // (no draw)
	set(e, m, MTLVisibilityResultModeBoolean, 6);
	[e endEncoding];
	finish(b);
	compare(m, results.contents, 8, @"the pass");
	free(m);
}

// Fragment functions that discard, that write memory (their draws do not overlap: counted by an atomic too), and that write two targets
static void fragments(NSString *function)
{
	id<MTLBuffer> results = buffer(8 * 3, MTLResourceStorageModeShared), tally = [gDevice newBufferWithLength:4 options:0];
	id<MTLCommandBuffer> b = [gQueue commandBuffer];
	MTLRenderPassDescriptor *pass = passInto(results, 1, 0, NO);
	const BOOL two = [function isEqual:@"two"];
	if (two)
		pass.colorAttachments[1].texture = texture(MTLPixelFormatRGBA8Unorm, 1, 0), pass.colorAttachments[1].loadAction = MTLLoadActionClear;
	id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:pass];
	[e setRenderPipelineState:pipeline(@"rect", function, 1, NO, NO)];
	[e setFragmentBuffer:tally offset:0 atIndex:0];
	uint64_t want[3] = {}, all = 0;
	for (int i = 0; i < 30; i++) {
		const R r = randomRect(40);
		uint64_t n = 0;
		for (int x = r.rect[0]; x < r.rect[2]; x++)
			if (![function isEqual:@"half_kept"] || !(x & 1))
				n += (uint64_t)(r.rect[3] - r.rect[1]);
		[e setVisibilityResultMode:MTLVisibilityResultModeCounting offset:8 * (i / 4 % 3)];
		[e setVertexBytes:&r length:sizeof r atIndex:0];
		[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
		want[i / 4 % 3] += n, all += n;
	}
	[e endEncoding];
	finish(b);
	for (int i = 0; i < 3; i++)
		if (((const uint64_t *)results.contents)[i] != want[i])
			fail([NSString stringWithFormat:@"result %d is %llu, not %llu", i, ((const uint64_t *)results.contents)[i], want[i]]);
	if ([function isEqual:@"tally"] && *(const uint32_t *)tally.contents != all)
		fail([NSString stringWithFormat:@"the fragment function ran %u times, not %llu", *(const uint32_t *)tally.contents, all]);
}

// A command buffer that waits for an event of another queue's between two counting passes
static void split(void)
{
	const Scene s = { 30, 8, 3, 40, YES, 1, 0, 2, NO };
	Model *m = malloc(3 * sizeof *m);
	id<MTLBuffer> results[3];
	for (int i = 0; i < 3; i++)
		results[i] = buffer(8 * s.results, MTLResourceStorageModeShared);
	id<MTLEvent> event = [gDevice newEvent];
	id<MTLCommandBuffer> b = [gQueue commandBuffer], other = [[gDevice newCommandQueue] commandBuffer];
	scene(b, results[0], &s, &m[0]);
	[b encodeSignalEvent:event value:1];
	[b encodeWaitForEvent:event value:2];
	scene(b, results[1], &s, &m[1]);
	[other encodeWaitForEvent:event value:1];
	scene(other, results[2], &s, &m[2]);
	[other encodeSignalEvent:event value:2];
	[other commit];
	finish(b);
	[other waitUntilCompleted];
	for (int i = 0; i < 3; i++)
		compare(&m[i], results[i].contents, s.results, [NSString stringWithFormat:@"part %d", i]);
	free(m);
}

// Three queues at once, each from its own thread; what they draw is made first, on this one
static void queues(void)
{
	enum { kQueues = 3, kEach = 25 };
	const Scene s = { 60, 32, 4, 30, YES, 1, 0, 3, NO };
	Model *m = malloc(kQueues * kEach * sizeof *m);
	NSMutableArray<id<MTLBuffer>> *results = [NSMutableArray array];
	NSMutableArray<id<MTLCommandBuffer>> *buffers = [NSMutableArray array];
	NSMutableArray<id<MTLCommandQueue>> *from = [NSMutableArray array];
	for (int q = 0; q < kQueues; q++)
		[from addObject:[gDevice newCommandQueue]];
	for (int i = 0; i < kQueues * kEach; i++) {
		[results addObject:buffer(8 * s.results, MTLResourceStorageModeShared)];
		[buffers addObject:[from[i % kQueues] commandBuffer]];
		scene(buffers[i], results[i], &s, &m[i]);
	}
	dispatch_apply(kQueues, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^(size_t q) {
		for (int i = (int)q; i < kQueues * kEach; i += kQueues)
			[buffers[i] commit];
	});
	for (int i = 0; i < kQueues * kEach; i++) {
		[buffers[i] waitUntilCompleted];   // (the alarm ends one that does not)
		if (buffers[i].error)
			fail(buffers[i].error.localizedDescription);
		compare(&m[i], results[i].contents, s.results, [NSString stringWithFormat:@"command buffer %d", i]);
	}
	free(m);
}

enum { kShared = MTLResourceStorageModeShared, kManaged = MTLResourceStorageModeManaged, kPrivate = MTLResourceStorageModePrivate };
typedef struct { const char *name; void (^run)(void); } Case;

int main(int argc, char **argv)
{
	setvbuf(stdout, NULL, _IOLBF, 0);
	alarm(35);
	@autoreleasepool {
		NSError *error = nil;
		gDevice = MTLCreateSystemDefaultDevice(), gQueue = [gDevice newCommandQueue], gPipelines = [NSMutableDictionary dictionary];
		gLibrary = [gDevice newLibraryWithSource:kSource options:nil error:&error];
		if (!gLibrary)
			return printf("FAIL no library: %s\n", error.localizedDescription.UTF8String), 1;
		MTLDepthStencilDescriptor *dd = [MTLDepthStencilDescriptor new];
		dd.depthCompareFunction = MTLCompareFunctionLess, dd.depthWriteEnabled = YES;
		gLess = [gDevice newDepthStencilStateWithDescriptor:dd];
#define SCENE(options, ...) ^{ const Scene s = { __VA_ARGS__ }; one(&s, options); }
		// draws, results, modes, largest, depth, samples, layers, hold, again
		const Case cases[] = {
			{ "one draw", SCENE(kShared, 1, 1, 1, 40, NO, 1, 0, 1, NO) },
			{ "100 draws, 8 results counted", SCENE(kShared, 100, 8, 1, 40, NO, 1, 0, 3, NO) },
			{ "100 draws, 8 results, booleans", SCENE(kShared, 100, 8, 2, 10, YES, 1, 0, 2, NO) },
			{ "both modes and draws not counted, over a depth", SCENE(kShared, 200, 24, 4, 40, YES, 1, 0, 3, NO) },
			{ "the same, managed", SCENE(kManaged, 200, 24, 4, 40, YES, 1, 0, 3, NO) },
			{ "the same, private", SCENE(kPrivate, 200, 24, 4, 40, YES, 1, 0, 3, NO) },
			{ "the target covered again and again, a result a draw", SCENE(kShared, 64, 64, 1, 64, YES, 1, 0, 0, NO) },
			{ "1000 draws of one result", SCENE(kShared, 1000, 1, 1, 64, YES, 1, 0, 100000, NO) },
			{ "1000 draws of one result, set before each", SCENE(kShared, 1000, 1, 1, 64, YES, 1, 0, 100000, YES) },
			{ "1000 draws, a result each", SCENE(kShared, 1000, 1000, 3, 64, YES, 1, 0, 0, NO) },
			{ "1000 draws, two results in turn", SCENE(kPrivate, 1000, 2, 1, 64, YES, 1, 0, 0, NO) },
			{ "2 samples", SCENE(kShared, 100, 8, 3, 40, YES, 2, 0, 3, NO) },
			{ "4 samples", SCENE(kShared, 100, 8, 3, 40, YES, 4, 0, 3, NO) },
			{ "4 samples, private", SCENE(kPrivate, 300, 300, 1, 40, YES, 4, 0, 0, NO) },
			{ "3 layers", SCENE(kShared, 60, 8, 1, 40, NO, 1, 3, 3, NO) },
			{ "7 layers, 100 results", SCENE(kPrivate, 100, 100, 1, 40, NO, 1, 7, 0, NO) },
			{ "2 passes, copied by a blit", ^{ passes(2, NO, kPrivate); } },
			{ "50 passes, copied by a blit", ^{ passes(50, NO, kPrivate); } },
			{ "50 passes, read by a kernel", ^{ passes(50, YES, kPrivate); } },
			{ "50 passes, shared results read by a kernel", ^{ passes(50, YES, kShared); } },
			{ "a vertex function reads the count before", ^{ chain(kPrivate); } },
			{ "the same, shared results", ^{ chain(kShared); } },
			{ "the next command buffer reads", ^{ nextBuffer(); } },
			{ "indirect draws", ^{ indirect(NO); } },
			{ "indirect draws, arguments of a kernel", ^{ indirect(YES); } },
			{ "an indirect command buffer", ^{ commands(); } },
			{ "draws that touch nothing", ^{ nothing(); } },
			{ "a fragment function that discards", ^{ fragments(@"half_kept"); } },
			{ "a fragment function that writes memory", ^{ fragments(@"tally"); } },
			{ "two colour attachments", ^{ fragments(@"two"); } },
			{ "a command buffer in two parts", ^{ split(); } },
			{ "three queues", ^{ queues(); } },
		};
		const int count = sizeof cases / sizeof cases[0], from = argc > 1 ? MAX(atoi(argv[1]), 1) : 1, to = argc > 2 ? MIN(atoi(argv[2]), count) : argc > 1 ? MIN(from, count) : count;
		// (the driver may treat a process's first counting pass in its own way: the cases are about those after it)
		int wrong = 0, ran = 0;
		const Scene first = { 20, 4, 1, 40, NO, 1, 0, 2, NO };
		gSeed = 1, one(&first, kShared);
		if (gWhy)
			wrong++, printf("FAIL  0 the first pass: %s\n", gWhy.UTF8String);
		for (int i = from; i <= to; i++) @autoreleasepool {
			gWhy = nil, gSeed = 1000u * i;
			cases[i - 1].run();
			ran++, wrong += gWhy != nil;
			printf("%s %2d %s%s%s\n", gWhy ? "FAIL" : "ok  ", i, cases[i - 1].name, gWhy ? ": " : "", gWhy ? gWhy.UTF8String : "");
		}
		printf("%d of %d cases wrong\n", wrong, ran + 1);
		return wrong != 0;
	}
}
