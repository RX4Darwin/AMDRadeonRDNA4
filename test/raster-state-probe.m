// raster-state-probe: what setCullMode, setFrontFacing, setTriangleFillMode, setDepthClipMode and setDepthBias do to a draw, against what Metal
// says they do. A quad over a 64x64 target; the depth it leaves is read by a second pass. Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/raster-state-probe.m -o raster-state-probe
#import <Metal/Metal.h>
#include <math.h>
#include <stdio.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
// z runs from z.x at the left edge to z.y at the right one; the triangles are clockwise as seen on the target
"vertex float4 vs(uint v [[vertex_id]], constant float2 &z [[buffer(0)]]) {\n"
"	const float2 p[6] = { {-1, 1}, {1, 1}, {-1, -1}, {1, 1}, {1, -1}, {-1, -1} };\n"
"	return float4(p[v], mix(z.x, z.y, p[v].x * 0.5 + 0.5), 1);\n"
"}\n"
"fragment float fs(bool front [[front_facing]]) { return front ? 1 : 2; }\n"
"fragment float depthOut(float4 p [[position]], depth2d<float> d [[texture(0)]]) { return d.read(uint2(p.xy)); }\n";

static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLLibrary> gLibrary;
static int gWrong, gCases;
enum { kSize = 64 };

static id<MTLRenderPipelineState> pipeline(NSString *fragment, MTLPixelFormat depth)
{
	NSError *error = nil;
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [gLibrary newFunctionWithName:@"vs"], d.fragmentFunction = [gLibrary newFunctionWithName:fragment];
	d.colorAttachments[0].pixelFormat = MTLPixelFormatR32Float, d.depthAttachmentPixelFormat = depth;
	id<MTLRenderPipelineState> p = [gDevice newRenderPipelineStateWithDescriptor:d error:&error];
	if (!p) printf("no pipeline: %s\n", error.localizedDescription.UTF8String);
	return p;
}

static id<MTLTexture> texture(MTLPixelFormat format, MTLStorageMode storage)
{
	MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:kSize height:kSize mipmapped:NO];
	d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead, d.storageMode = storage;
	return [gDevice newTextureWithDescriptor:d];
}

// The quad drawn with the state `set` gives the encoder: colour (0 where nothing was drawn) and depth (0.9 there) of every pixel
static BOOL drawn(MTLPixelFormat depthFormat, float z0, float z1, void (^set)(id<MTLRenderCommandEncoder>), float *colour, float *depth)
{
	const float z[2] = { z0, z1 }, flat[2] = { 0, 0 };
	id<MTLTexture> c = texture(MTLPixelFormatR32Float, MTLStorageModeShared), o = texture(MTLPixelFormatR32Float, MTLStorageModeShared);
	id<MTLTexture> d = texture(depthFormat, MTLStorageModePrivate);
	id<MTLRenderPipelineState> p = pipeline(@"fs", depthFormat), q = pipeline(@"depthOut", MTLPixelFormatInvalid);
	if (!c || !o || !d || !p || !q) return NO;
	MTLDepthStencilDescriptor *dd = [MTLDepthStencilDescriptor new];
	dd.depthCompareFunction = MTLCompareFunctionAlways, dd.depthWriteEnabled = YES;
	MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor], *read = [MTLRenderPassDescriptor renderPassDescriptor];
	pass.colorAttachments[0].texture = c, read.colorAttachments[0].texture = o;
	pass.colorAttachments[0].loadAction = read.colorAttachments[0].loadAction = MTLLoadActionClear;
	pass.colorAttachments[0].storeAction = read.colorAttachments[0].storeAction = MTLStoreActionStore;
	pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
	pass.depthAttachment.texture = d, pass.depthAttachment.loadAction = MTLLoadActionClear, pass.depthAttachment.storeAction = MTLStoreActionStore;
	pass.depthAttachment.clearDepth = 0.9;
	id<MTLCommandBuffer> b = [gQueue commandBuffer];
	id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:pass];
	[e setRenderPipelineState:p], [e setDepthStencilState:[gDevice newDepthStencilStateWithDescriptor:dd]];
	[e setVertexBytes:z length:sizeof z atIndex:0];
	set(e);
	[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:6];
	[e endEncoding];
	e = [b renderCommandEncoderWithDescriptor:read];
	[e setRenderPipelineState:q], [e setVertexBytes:flat length:sizeof flat atIndex:0], [e setFragmentTexture:d atIndex:0];
	[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:6];
	[e endEncoding];
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[b addCompletedHandler:^(id<MTLCommandBuffer> x) { dispatch_semaphore_signal(done); }];
	[b commit];
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) || b.status != MTLCommandBufferStatusCompleted) return NO;
	[c getBytes:colour bytesPerRow:4 * kSize fromRegion:MTLRegionMake2D(0, 0, kSize, kSize) mipmapLevel:0];
	[o getBytes:depth bytesPerRow:4 * kSize fromRegion:MTLRegionMake2D(0, 0, kSize, kSize) mipmapLevel:0];
	return YES;
}

static void verdict(const char *name, BOOL ok, const char *what)
{
	gCases++, gWrong += !ok;
	printf("%s %-34s %s\n", ok ? "ok  " : "FAIL", name, what);
}

// Every pixel of the quad: this colour, and the depth z0 .. z1 runs over (clamped to 0..1) plus `offset`
static void whole(const char *name, MTLPixelFormat format, float z0, float z1, float want, float offset, void (^set)(id<MTLRenderCommandEncoder>))
{
	static float c[kSize * kSize], d[kSize * kSize];
	char what[160] = "not run";
	int bad = 0;
	const BOOL ran = drawn(format, z0, z1, set, c, d);
	for (int i = 0; ran && i < kSize * kSize; i++) {
		const float z = want ? fminf(fmaxf(z0 + (z1 - z0) * (i % kSize + 0.5f) / kSize, 0), 1) + offset : 0.9f;
		if ((c[i] != want || fabsf(d[i] - z) > fmaxf(fabsf(offset) * 0.02f, 2e-5f)) && !bad++)
			snprintf(what, sizeof what, "pixel %d,%d: colour %g depth %.7f, not %g %.7f", i % kSize, i / kSize, c[i], d[i], want, z);
	}
	verdict(name, ran && !bad, ran && !bad ? "" : what);
}

int main(void)
{
	NSError *error = nil;
	gDevice = MTLCreateSystemDefaultDevice(), gQueue = [gDevice newCommandQueue];
	gLibrary = [gDevice newLibraryWithSource:kSource options:nil error:&error];
	if (!gLibrary) { printf("FAIL no library: %s\n", error.localizedDescription.UTF8String); return 1; }
	const MTLPixelFormat f32 = MTLPixelFormatDepth32Float, u16 = MTLPixelFormatDepth16Unorm;
	for (int w = 0; w < 2; w++)
		for (int cull = 0; cull < 3; cull++) {
			const BOOL front = !w;   // the quad is clockwise
			char name[64];
			snprintf(name, sizeof name, "cull %s, front %s", cull == 0 ? "none" : cull == 1 ? "front" : "back", w ? "counterclockwise" : "clockwise");
			whole(name, f32, 0.5f, 0.5f, cull == (front ? 1 : 2) ? 0 : front ? 1 : 2, 0, ^(id<MTLRenderCommandEncoder> e) {
				[e setFrontFacingWinding:w ? MTLWindingCounterClockwise : MTLWindingClockwise];
				[e setCullMode:cull == 0 ? MTLCullModeNone : cull == 1 ? MTLCullModeFront : MTLCullModeBack];
			});
		}
	whole("clipped behind the far plane", f32, 1.5f, 1.5f, 0, 0, ^(id<MTLRenderCommandEncoder> e) { });
	whole("clamped to the far plane", f32, 1.5f, 1.5f, 1, 0, ^(id<MTLRenderCommandEncoder> e) { [e setDepthClipMode:MTLDepthClipModeClamp]; });
	whole("clamped to the near plane", f32, -0.5f, -0.5f, 1, 0, ^(id<MTLRenderCommandEncoder> e) { [e setDepthClipMode:MTLDepthClipModeClamp]; });
	// a bias of n: n * 2^(exponent of the depth - 23) for a float depth, n * 2^-16 for Depth16Unorm; the slope is the depth's change a pixel
	whole("bias, Depth32Float", f32, 0.5f, 0.5f, 1, ldexpf(100000, -24), ^(id<MTLRenderCommandEncoder> e) { [e setDepthBias:100000 slopeScale:0 clamp:0]; });
	whole("bias below, Depth32Float", f32, 0.5f, 0.5f, 1, ldexpf(-100000, -24), ^(id<MTLRenderCommandEncoder> e) { [e setDepthBias:-100000 slopeScale:0 clamp:0]; });
	whole("bias, Depth16Unorm", u16, 0.5f, 0.5f, 1, ldexpf(200, -16), ^(id<MTLRenderCommandEncoder> e) { [e setDepthBias:200 slopeScale:0 clamp:0]; });
	whole("slope", f32, 0.25f, 0.5f, 1, 4 * 0.25f / kSize, ^(id<MTLRenderCommandEncoder> e) { [e setDepthBias:0 slopeScale:4 clamp:0]; });
	whole("slope, clamped", f32, 0.25f, 0.5f, 1, 0.005f, ^(id<MTLRenderCommandEncoder> e) { [e setDepthBias:0 slopeScale:4 clamp:0.005f]; });
	whole("bias set back to 0", f32, 0.5f, 0.5f, 1, 0, ^(id<MTLRenderCommandEncoder> e) { [e setDepthBias:100000 slopeScale:4 clamp:0], [e setDepthBias:0 slopeScale:0 clamp:0]; });
	static float c[kSize * kSize], d[kSize * kSize];
	const BOOL ran = drawn(f32, 0.5f, 0.5f, ^(id<MTLRenderCommandEncoder> e) { [e setTriangleFillMode:MTLTriangleFillModeLines]; }, c, d);
	int inside = 0, diagonal = 0;
	for (int i = 0; ran && i < kSize * kSize; i++) {
		const int x = i % kSize, y = i / kSize, off = abs(x + y - (kSize - 1));   // the edge both triangles share runs from the top right to the bottom left
		if (x > 1 && y > 1 && x < kSize - 2 && y < kSize - 2)
			inside += off > 1 && c[i] != 0, diagonal += off <= 1 && c[i] != 0;
	}
	char what[96];
	snprintf(what, sizeof what, "%d pixels on the diagonal, %d inside a triangle", diagonal, inside);
	verdict("triangles as lines", ran && !inside && diagonal >= kSize - 6, what);
	printf("%d of %d cases wrong\n", gWrong, gCases);
	return gWrong != 0;
}
