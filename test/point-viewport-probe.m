// point-viewport-probe: the vertex outputs [[point_size]] and [[viewport_array_index]]. Points of several sizes must cover the pixels whose
// centres their square holds; a draw's primitives must land in the viewport (and scissor) they pick. Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/point-viewport-probe.m -o point-viewport-probe
#import <Metal/Metal.h>
#include <math.h>
#include <stdio.h>
#include <string.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"struct P { float4 position [[position]]; float size [[point_size]]; float value; };\n"
"vertex P points(uint v [[vertex_id]], constant float4 *p [[buffer(0)]]) { return { float4(p[v].xy, 0, 1), p[v].z, p[v].w }; }\n"
"vertex P triangle(uint v [[vertex_id]]) { return { float4(float2((v << 1) & 2, v & 2) * 2 - 1, 0, 1), 9, 7 }; }\n"
"fragment float value(P in [[stage_in]]) { return in.value; }\n"
"struct W { float4 position [[position]]; uint viewport [[viewport_array_index]]; float value; };\n"
"vertex W picks(uint v [[vertex_id]], uint i [[instance_id]]) { return { float4(float2((v << 1) & 2, v & 2) * 2 - 1, 0, 1), i, i + 1.0f }; }\n"
"fragment float picked(W in [[stage_in]]) { return in.value; }\n";

enum { kSize = 64 };
static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLLibrary> gLibrary;
static int gWrong, gCases;

static void check(const char *name, NSString *vs, NSString *fs, float (^want)(int x, int y), void (^draw)(id<MTLRenderCommandEncoder>))
{
	static float got[kSize * kSize];
	NSError *error = nil;
	MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
	pd.vertexFunction = [gLibrary newFunctionWithName:vs], pd.fragmentFunction = [gLibrary newFunctionWithName:fs];
	pd.colorAttachments[0].pixelFormat = MTLPixelFormatR32Float;
	id<MTLRenderPipelineState> p = [gDevice newRenderPipelineStateWithDescriptor:pd error:&error];
	gCases++;
	if (!p) { printf("FAIL %s: %s\n", name, error.localizedDescription.UTF8String), gWrong++; return; }
	MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR32Float width:kSize height:kSize mipmapped:NO];
	td.usage = MTLTextureUsageRenderTarget, td.storageMode = MTLStorageModeShared;
	id<MTLTexture> t = [gDevice newTextureWithDescriptor:td];
	MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
	pass.colorAttachments[0].texture = t, pass.colorAttachments[0].loadAction = MTLLoadActionClear, pass.colorAttachments[0].storeAction = MTLStoreActionStore;
	pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
	id<MTLCommandBuffer> b = [gQueue commandBuffer];
	id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:pass];
	[e setRenderPipelineState:p];
	draw(e);
	[e endEncoding];
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[b addCompletedHandler:^(id<MTLCommandBuffer> x) { dispatch_semaphore_signal(done); }];
	[b commit];
	int bad = dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) || b.status != MTLCommandBufferStatusCompleted ? -1 : 0;
	int first = 0;
	if (!bad) {
		[t getBytes:got bytesPerRow:4 * kSize fromRegion:MTLRegionMake2D(0, 0, kSize, kSize) mipmapLevel:0];
		for (int i = 0; i < kSize * kSize; i++)
			if (got[i] != want(i % kSize, i / kSize) && !bad++)
				first = i;
	}
	if (bad) gWrong++;
	printf("%s %s", bad ? "FAIL" : "ok  ", name);
	if (bad < 0) printf(": did not finish");
	if (bad > 0) printf(": %d pixels, first %d,%d: %g, not %g", bad, first % kSize, first / kSize, got[first], want(first % kSize, first / kSize));
	printf("\n");
}

int main(void)
{
	NSError *error = nil;
	gDevice = MTLCreateSystemDefaultDevice(), gQueue = [gDevice newCommandQueue];
	gLibrary = [gDevice newLibraryWithSource:kSource options:nil error:&error];
	if (!gLibrary) { printf("FAIL no library: %s\n", error.localizedDescription.UTF8String); return 1; }
	static const float kSizes[] = { 1, 2, 5, 16, 40 };
	for (int s = 0; s < 5; s++) {
		const float size = kSizes[s], at = 32.25f;   // (no pixel centre on an edge)
		char name[32];
		snprintf(name, sizeof name, "a point of %g", size);
		check(name, @"points", @"value", ^float(int x, int y) { return fabsf(x + 0.5f - at) < size / 2 && fabsf(y + 0.5f - at) < size / 2 ? 3 : 0; },
		      ^(id<MTLRenderCommandEncoder> e) {
			const float p[4] = { at / 32 - 1, 1 - at / 32, size, 3 };
			[e setVertexBytes:p length:sizeof p atIndex:0];
			[e drawPrimitives:MTLPrimitiveTypePoint vertexStart:0 vertexCount:1];
		});
	}
	check("points of 3 and 12 in a draw", @"points", @"value", ^float(int x, int y) {
		const float cx = x + 0.5f, cy = y + 0.5f;
		return fabsf(cx - 16.25f) < 1.5f && fabsf(cy - 16.25f) < 1.5f ? 1 : fabsf(cx - 48.25f) < 6 && fabsf(cy - 48.25f) < 6 ? 2 : 0; },
	      ^(id<MTLRenderCommandEncoder> e) {
		const float p[8] = { 16.25f / 32 - 1, 1 - 16.25f / 32, 3, 1, 48.25f / 32 - 1, 1 - 48.25f / 32, 12, 2 };
		[e setVertexBytes:p length:sizeof p atIndex:0];
		[e drawPrimitives:MTLPrimitiveTypePoint vertexStart:0 vertexCount:2];
	});
	check("a triangle of a shader with a size", @"triangle", @"value", ^float(int x, int y) { return 7; },
	      ^(id<MTLRenderCommandEncoder> e) { [e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3]; });
	const MTLViewport vp[4] = { { 0, 0, 32, 32, 0, 1 }, { 32, 0, 32, 32, 0, 1 }, { 0, 32, 32, 32, 0, 1 }, { 32, 32, 32, 32, 0, 1 } };
	const MTLScissorRect sc[4] = { { 0, 0, 32, 32 }, { 32, 0, 16, 32 }, { 0, 32, 32, 16 }, { 40, 40, 8, 8 } };
	const MTLViewport *vps = vp;
	const MTLScissorRect *scs = sc;
	check("four viewports", @"picks", @"picked", ^float(int x, int y) { return 1 + x / 32 + y / 32 * 2; }, ^(id<MTLRenderCommandEncoder> e) {
		[e setViewports:vps count:4];
		[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3 instanceCount:4];
	});
	check("four viewports with scissors", @"picks", @"picked", ^float(int x, int y) {
		const int i = x / 32 + y / 32 * 2;
		const MTLScissorRect r = scs[i];
		return x >= (int)r.x && y >= (int)r.y && x < (int)(r.x + r.width) && y < (int)(r.y + r.height) ? 1 + i : 0; }, ^(id<MTLRenderCommandEncoder> e) {
		[e setViewports:vps count:4], [e setScissorRects:scs count:4];
		[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3 instanceCount:4];
	});
	check("the first of two for other shaders", @"triangle", @"value", ^float(int x, int y) { return x < 32 && y < 32 ? 7 : 0; }, ^(id<MTLRenderCommandEncoder> e) {
		[e setViewports:vps count:2];
		[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
	});
	printf("%d of %d cases wrong\n", gWrong, gCases);
	return gWrong != 0;
}
