// visibility-probe: visibility results (occlusion queries) against the samples that draws of known rectangles must pass: counts and booleans,
// behind and before a depth, several draws an offset, several offsets a pass, 4 samples, layers, results in shared and private buffers.
// [[viewport_array_index]] too, where the driver has it (else those cases are skipped). Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/visibility-probe.m -o visibility-probe
#import <Metal/Metal.h>
#include <stdio.h>
#include <string.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"struct R { float4 rect; float z; uint layer; };\n"
"vertex float4 rect(uint v [[vertex_id]], constant R &r [[buffer(0)]]) {\n"
"  float2 p = mix(r.rect.xy, r.rect.zw, float2(v & 1, v >> 1)) / 32 - 1; return float4(p.x, -p.y, r.z, 1); }\n"
"struct L { float4 position [[position]]; uint layer [[render_target_array_index]]; };\n"
"vertex L layered(uint v [[vertex_id]], uint i [[instance_id]], constant R &r [[buffer(0)]]) {\n"
"  float2 p = mix(r.rect.xy, r.rect.zw, float2(v & 1, v >> 1)) / 32 - 1; return { float4(p.x, -p.y, r.z, 1), i }; }\n"
"struct V { float4 position [[position]]; uint viewport [[viewport_array_index]]; };\n"
"vertex V viewports(uint v [[vertex_id]], uint i [[instance_id]], constant R &r [[buffer(0)]]) {\n"
"  float2 p = mix(r.rect.xy, r.rect.zw, float2(v & 1, v >> 1)) / 32 - 1; return { float4(p.x, -p.y, r.z, 1), i }; }\n"
"struct LV { float4 position [[position]]; uint layer [[render_target_array_index]]; uint viewport [[viewport_array_index]]; };\n"
"vertex LV layered_viewports(uint v [[vertex_id]], uint i [[instance_id]], constant R &r [[buffer(0)]]) {\n"
"  float2 p = mix(r.rect.xy, r.rect.zw, float2(v & 1, v >> 1)) / 32 - 1; return { float4(p.x, -p.y, r.z, 1), i & 1, i >> 1 }; }\n"
"fragment float4 white() { return 1; }\n"
"fragment float4 half_kept(float4 p [[position]]) { if (int(p.x) & 1) discard_fragment(); return 1; }\n";

typedef struct { float rect[4], z; uint32_t layer, pad[2]; } R;
typedef void (^Draws)(id<MTLRenderCommandEncoder> e);
enum { kSize = 64, kSlots = 8 };
static const uint64_t kUntouched = 0x1111111111111111ull;
static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLLibrary> gLibrary;
static id<MTLDepthStencilState> gDepth;
static int gWrong, gCases, gSkipped;
static NSString *gVertex;   // the vertex function in place of rect or layered, one that picks its viewport

static id<MTLTexture> texture(MTLPixelFormat f, NSUInteger samples, NSUInteger layers)
{
	MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:f width:kSize height:kSize mipmapped:NO];
	d.textureType = samples > 1 ? MTLTextureType2DMultisample : layers ? MTLTextureType2DArray : MTLTextureType2D;
	d.sampleCount = samples, d.arrayLength = MAX(layers, 1), d.storageMode = MTLStorageModePrivate, d.usage = MTLTextureUsageRenderTarget;
	return [gDevice newTextureWithDescriptor:d];
}

static void rect(id<MTLRenderCommandEncoder> e, float x0, float y0, float x1, float y1, float z, NSUInteger instances)
{
	const R r = { { x0, y0, x1, y1 }, z };
	[e setVertexBytes:&r length:sizeof r atIndex:0];
	[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4 instanceCount:instances];
}

// The pass's results, slot by slot, must be `want`
static void check(NSString *name, NSUInteger samples, NSUInteger layers, BOOL depth, NSString *fragment, BOOL private, const uint64_t want[kSlots], Draws draws)
{
	NSError *error = nil;
	MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
	pd.vertexFunction = [gLibrary newFunctionWithName:gVertex ?: layers ? @"layered" : @"rect"], pd.fragmentFunction = [gLibrary newFunctionWithName:fragment];
	pd.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm, pd.rasterSampleCount = samples;
	pd.depthAttachmentPixelFormat = depth ? MTLPixelFormatDepth32Float : MTLPixelFormatInvalid;
	pd.inputPrimitiveTopology = layers ? MTLPrimitiveTopologyClassTriangle : MTLPrimitiveTopologyClassUnspecified;
	id<MTLRenderPipelineState> p = [gDevice newRenderPipelineStateWithDescriptor:pd error:&error];
	id<MTLBuffer> shared = [gDevice newBufferWithLength:8 * kSlots options:MTLResourceStorageModeShared];
	id<MTLBuffer> results = private ? [gDevice newBufferWithLength:8 * kSlots options:MTLResourceStorageModePrivate] : shared;
	for (int i = 0; i < kSlots; i++)
		((uint64_t *)shared.contents)[i] = kUntouched;
	id<MTLBuffer> second = [gDevice newBufferWithLength:4 options:MTLResourceStorageModeShared];   // a pixel of the second viewport
	NSString *why = p ? nil : error.localizedDescription;
	if (p) {
		id<MTLCommandBuffer> b = [gQueue commandBuffer];
		if (private) {
			id<MTLBlitCommandEncoder> blit = [b blitCommandEncoder];
			[blit copyFromBuffer:shared sourceOffset:0 toBuffer:results destinationOffset:0 size:8 * kSlots];
			[blit endEncoding];
		}
		MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
		pass.colorAttachments[0].texture = texture(MTLPixelFormatRGBA8Unorm, samples, layers);
		pass.colorAttachments[0].loadAction = MTLLoadActionClear, pass.colorAttachments[0].storeAction = MTLStoreActionStore;
		pass.renderTargetArrayLength = layers;
		pass.visibilityResultBuffer = results;
		if (depth) {
			pass.depthAttachment.texture = texture(MTLPixelFormatDepth32Float, samples, 0);
			pass.depthAttachment.loadAction = MTLLoadActionClear, pass.depthAttachment.clearDepth = 1;
		}
		id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:pass];
		[e setRenderPipelineState:p];
		if (depth)
			[e setDepthStencilState:gDepth];
		draws(e);
		[e endEncoding];
		if (gVertex) {
			id<MTLBlitCommandEncoder> blit = [b blitCommandEncoder];
			[blit copyFromTexture:pass.colorAttachments[0].texture sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(40, 10, 0)
			           sourceSize:MTLSizeMake(1, 1, 1) toBuffer:second destinationOffset:0 destinationBytesPerRow:256 destinationBytesPerImage:256];
			[blit endEncoding];
		}
		if (private) {
			id<MTLBlitCommandEncoder> blit = [b blitCommandEncoder];
			[blit copyFromBuffer:results sourceOffset:0 toBuffer:shared destinationOffset:0 size:8 * kSlots];
			[blit endEncoding];
		}
		dispatch_semaphore_t done = dispatch_semaphore_create(0);
		[b addCompletedHandler:^(id<MTLCommandBuffer> x) { dispatch_semaphore_signal(done); }];
		[b commit];
		if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)))
			why = @"did not finish";
		else if (b.status != MTLCommandBufferStatusCompleted)
			why = b.error.localizedDescription;
		for (int i = 0; i < kSlots && !why; i++) {
			const uint64_t got = ((const uint64_t *)shared.contents)[i];
			if (got != want[i])
				why = [NSString stringWithFormat:@"result %d is %llu, not %llu", i, got, want[i]];
		}
	}
	if (gVertex && !*(const uint8_t *)second.contents) {   // (point-viewport-probe.m is the one that checks that they are drawn)
		gSkipped++;
		printf("skip %s: the driver does not draw into the second viewport\n", name.UTF8String);
		return;
	}
	gCases++, gWrong += why != nil;
	printf("%s %s%s%s\n", why ? "FAIL" : "ok  ", name.UTF8String, why ? ": " : "", why ? why.UTF8String : "");
}

int main(void)
{
	NSError *error = nil;
	gDevice = MTLCreateSystemDefaultDevice(), gQueue = [gDevice newCommandQueue];
	gLibrary = [gDevice newLibraryWithSource:kSource options:nil error:&error];
	if (!gLibrary) { printf("FAIL no library: %s\n", error.localizedDescription.UTF8String); return 1; }
	MTLDepthStencilDescriptor *dd = [MTLDepthStencilDescriptor new];
	dd.depthCompareFunction = MTLCompareFunctionLess, dd.depthWriteEnabled = YES;
	gDepth = [gDevice newDepthStencilStateWithDescriptor:dd];
	const uint64_t U = kUntouched;
	const MTLVisibilityResultMode counting = MTLVisibilityResultModeCounting, boolean = MTLVisibilityResultModeBoolean, off = MTLVisibilityResultModeDisabled;
	for (int private = 0; private < 2; private++) {
		NSString *in = private ? @"private" : @"shared";
		check([in stringByAppendingString:@": a rectangle of 20 x 10"], 1, 0, NO, @"white", private, (const uint64_t[kSlots]) { 200, U, U, U, U, U, U, U },
		      ^(id<MTLRenderCommandEncoder> e) {
			[e setVisibilityResultMode:counting offset:0];
			rect(e, 4, 4, 24, 14, 0.5f, 1);
		});
		check([in stringByAppendingString:@": counts, a boolean, none, and draws not counted"], 1, 0, NO, @"white", private,
		      (const uint64_t[kSlots]) { U, 64 + 256, U, 1, 0, 4096, U, 0 }, ^(id<MTLRenderCommandEncoder> e) {
			rect(e, 0, 0, 64, 64, 0.5f, 1);
			[e setVisibilityResultMode:counting offset:8];
			rect(e, 0, 0, 8, 8, 0.5f, 1);
			rect(e, 32, 32, 48, 48, 0.5f, 1);   // (the same offset: added)
			[e setVisibilityResultMode:boolean offset:24];
			rect(e, 0, 0, 8, 8, 0.5f, 1);
			[e setVisibilityResultMode:boolean offset:32];
			rect(e, 70, 0, 80, 8, 0.5f, 1);     // (outside)
			[e setVisibilityResultMode:off offset:0];
			rect(e, 0, 0, 64, 64, 0.5f, 1);
			[e setVisibilityResultMode:counting offset:40];
			rect(e, 0, 0, 64, 64, 0.5f, 1);
			[e setVisibilityResultMode:counting offset:56];   // (no draw)
		});
	}
	check(@"behind, half behind and before a depth", 1, 0, YES, @"white", NO, (const uint64_t[kSlots]) { 0, 32 * 16, 1024, 0, 1, U, U, U },
	      ^(id<MTLRenderCommandEncoder> e) {
		rect(e, 0, 0, 32, 64, 0.5f, 1);
		[e setVisibilityResultMode:counting offset:0];
		rect(e, 0, 0, 32, 32, 0.75f, 1);
		[e setVisibilityResultMode:counting offset:8];
		rect(e, 0, 0, 64, 16, 0.75f, 1);
		[e setVisibilityResultMode:counting offset:16];
		rect(e, 0, 32, 32, 64, 0.25f, 1);
		[e setVisibilityResultMode:boolean offset:24];
		rect(e, 0, 32, 32, 64, 0.75f, 1);
		[e setVisibilityResultMode:boolean offset:32];
		rect(e, 31, 62, 33, 64, 0.75f, 1);
	});
	check(@"a fragment function that discards every other column", 1, 0, YES, @"half_kept", NO, (const uint64_t[kSlots]) { 512, U, U, U, U, U, U, U },
	      ^(id<MTLRenderCommandEncoder> e) {
		[e setVisibilityResultMode:counting offset:0];
		rect(e, 0, 0, 32, 32, 0.5f, 1);
	});
	check(@"four samples a pixel", 4, 0, NO, @"white", NO, (const uint64_t[kSlots]) { 4 * 200, U, U, U, U, U, U, U }, ^(id<MTLRenderCommandEncoder> e) {
		[e setVisibilityResultMode:counting offset:0];
		rect(e, 4, 4, 24, 14, 0.5f, 1);
	});
	check(@"three layers", 1, 3, NO, @"white", NO, (const uint64_t[kSlots]) { 3 * 200, U, U, U, U, U, U, U }, ^(id<MTLRenderCommandEncoder> e) {
		[e setVisibilityResultMode:counting offset:0];
		rect(e, 4, 4, 24, 14, 0.5f, 3);
	});
	check(@"300 draws of 4 x 4 counted, 300 not", 1, 0, NO, @"white", NO, (const uint64_t[kSlots]) { 4800, U, U, U, U, U, U, U }, ^(id<MTLRenderCommandEncoder> e) {
		for (int i = 0; i < 300; i++) {
			const float x = 4 * (i % 16), y = 4 * (i / 16 % 16);
			[e setVisibilityResultMode:counting offset:0];
			rect(e, x, y, x + 4, y + 4, 0.5f, 1);
			[e setVisibilityResultMode:off offset:0];
			rect(e, x, y, x + 4, y + 4, 0.5f, 1);
		}
	});
	// Two viewports, a quarter of the target and half of its width, the second cut by its scissor: every one's samples are counted, and those
	// of a draw after them on their own
	static const MTLViewport views[2] = { { 0, 0, 32, 32, 0, 1 }, { 32, 0, 32, 64, 0, 1 } };
	static const MTLScissorRect cuts[2] = { { 0, 0, 64, 64 }, { 32, 0, 32, 40 } };
	const Draws both = ^(id<MTLRenderCommandEncoder> e) {
		[e setViewports:views count:2], [e setScissorRects:cuts count:2];
		[e setVisibilityResultMode:counting offset:0];
		rect(e, 0, 0, 64, 64, 0.5f, gVertex.length > 9 ? 4 : 2);
		[e setVisibilityResultMode:counting offset:8];
		rect(e, 0, 0, 64, 64, 0.5f, 1);   // (instance 0: the first viewport)
		[e setVisibilityResultMode:boolean offset:16];
		rect(e, 0, 48, 64, 64, 0.5f, gVertex.length > 9 ? 4 : 2);   // (the first viewport's only: the scissor cuts the second's)
	};
	gVertex = @"viewports";
	check(@"two viewports", 1, 0, NO, @"white", NO, (const uint64_t[kSlots]) { 32 * 32 + 32 * 40, 32 * 32, 1, U, U, U, U, U }, both);
	gVertex = @"layered_viewports";
	check(@"two layers of two viewports", 1, 2, NO, @"white", NO, (const uint64_t[kSlots]) { 2 * (32 * 32 + 32 * 40), 32 * 32, 1, U, U, U, U, U }, both);
	printf("%d of %d cases wrong, %d skipped\n", gWrong, gCases, gSkipped);
	return gWrong != 0;
}
