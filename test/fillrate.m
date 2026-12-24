// How many pixels a second the card draws: full-target triangles of one colour, no depth, the time from the command buffer's GPU times.
//
//   clang -fobjc-arc -O2 test/fillrate.m -framework Metal -framework Foundation -framework CoreGraphics -o fillrate
//   fillrate [seconds a case, default 0.1]
#import <Metal/Metal.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"struct V { float4 p [[position]]; };\n"
"vertex V v(uint i [[vertex_id]]) { return { float4(float2((i << 1) & 2, i & 2) * 2 - 1, .5, 1) }; }\n"
"vertex V grid(uint i [[vertex_id]], constant uint &n [[buffer(0)]]) {\n"   // n x n quads over the target
"  const uint q = i / 6, k = i % 6; const float2 c = float2(k == 1 || k >= 3 && k != 5 ? 1 : 0, k == 2 || k >= 4 ? 1 : 0);\n"
"  return { float4((float2(q % n, q / n) + c) / n * 2 - 1, .5, 1) }; }\n"
"fragment float4 f() { return float4(.25, .5, .75, 1); }\n";

int main(int argc, char **argv)
{
	@autoreleasepool {
		const double seconds = argc > 1 ? atof(argv[1]) : .1;
		id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
		id<MTLCommandQueue> queue = [dev newCommandQueue];
		NSError *error = nil;
		id<MTLLibrary> lib = [dev newLibraryWithSource:kSource options:nil error:&error];
		const struct { const char *name; MTLPixelFormat format; uint32_t side, quads; BOOL blend, masked, depth; } cases[] = {
			{ "RGBA8 4096", MTLPixelFormatRGBA8Unorm, 4096, 0, 0, 0, 0 }, { "RGBA8 2048", MTLPixelFormatRGBA8Unorm, 2048, 0, 0, 0, 0 },
			{ "RGBA8 1024", MTLPixelFormatRGBA8Unorm, 1024, 0, 0, 0, 0 }, { "RGBA8 512", MTLPixelFormatRGBA8Unorm, 512, 0, 0, 0, 0 },
			{ "RGBA8 256", MTLPixelFormatRGBA8Unorm, 256, 0, 0, 0, 0 },
			{ "RGBA8 4096, 8x8 quads", MTLPixelFormatRGBA8Unorm, 4096, 8, 0, 0, 0 }, { "RGBA8 4096, 64x64 quads", MTLPixelFormatRGBA8Unorm, 4096, 64, 0, 0, 0 },
			{ "RGBA8 4096 blended", MTLPixelFormatRGBA8Unorm, 4096, 0, 1, 0, 0 }, { "RGBA8 4096, nothing written", MTLPixelFormatRGBA8Unorm, 4096, 0, 0, 1, 0 },
			{ "RGBA8 4096, depth fails", MTLPixelFormatRGBA8Unorm, 4096, 0, 0, 0, 1 }, { "RGBA16F 4096", MTLPixelFormatRGBA16Float, 4096, 0, 0, 0, 0 },
		};
		for (size_t c = 0; c < sizeof cases / sizeof *cases; c++) @autoreleasepool {
			const uint32_t side = cases[c].side, quads = cases[c].quads;
			MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
			pd.vertexFunction = [lib newFunctionWithName:quads ? @"grid" : @"v"];
			pd.fragmentFunction = [lib newFunctionWithName:@"f"];
			MTLRenderPipelineColorAttachmentDescriptor *a = pd.colorAttachments[0];
			a.pixelFormat = cases[c].format;
			a.writeMask = cases[c].masked ? MTLColorWriteMaskNone : MTLColorWriteMaskAll;
			a.blendingEnabled = cases[c].blend, a.sourceRGBBlendFactor = MTLBlendFactorSourceAlpha, a.destinationRGBBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
			if (cases[c].depth)
				pd.depthAttachmentPixelFormat = MTLPixelFormatDepth32Float;
			id<MTLRenderPipelineState> pipe = [dev newRenderPipelineStateWithDescriptor:pd error:&error];
			MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:cases[c].format width:side height:side mipmapped:NO];
			td.storageMode = MTLStorageModePrivate, td.usage = MTLTextureUsageRenderTarget;
			id<MTLTexture> target = [dev newTextureWithDescriptor:td];
			td.pixelFormat = MTLPixelFormatDepth32Float;
			id<MTLTexture> depth = cases[c].depth ? [dev newTextureWithDescriptor:td] : nil;
			MTLDepthStencilDescriptor *dd = [MTLDepthStencilDescriptor new];
			dd.depthCompareFunction = MTLCompareFunctionLess;
			id<MTLDepthStencilState> less = [dev newDepthStencilStateWithDescriptor:dd];
			double best = 0;
			NSUInteger layers = 16;   // drawn in one draw call: instances
			for (int run = 0; run < 6; run++) {
				id<MTLCommandBuffer> cb = [queue commandBuffer];
				MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor new];
				rp.colorAttachments[0].texture = target, rp.colorAttachments[0].loadAction = MTLLoadActionDontCare, rp.colorAttachments[0].storeAction = MTLStoreActionStore;
				if (depth)
					rp.depthAttachment.texture = depth, rp.depthAttachment.loadAction = MTLLoadActionClear, rp.depthAttachment.clearDepth = 0;
				id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:rp];
				[e setRenderPipelineState:pipe];
				if (depth)
					[e setDepthStencilState:less];
				if (quads)
					[e setVertexBytes:&quads length:4 atIndex:0];
				[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:quads ? 6 * quads * quads : 3 instanceCount:layers];
				[e endEncoding];
				[cb commit];
				[cb waitUntilCompleted];
				const double t = cb.GPUEndTime - cb.GPUStartTime, rate = (double)side * side * layers / t;
				if (cb.error || t <= 0) {
					printf("%s: %s\n", cases[c].name, cb.error.localizedDescription.UTF8String ?: "no GPU time");
					break;
				}
				best = MAX(best, rate);
				layers = MIN(MAX((NSUInteger)(rate * seconds / side / side), 1ul), 1000000ul);
			}
			printf("%-28s %7.1f Gpixel/s\n", cases[c].name, best / 1e9);
		}
	}
}
