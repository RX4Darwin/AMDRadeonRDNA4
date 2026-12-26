// The depth bounds test (setDepthTestMinBound:maxBound:, macOS 26): a draw over a depth buffer whose depths rise from left to right touches
// only pixels whose stored depth is within the bounds, with and without a depth test and samples, and in the same encoder no more once the
// bounds are 0 and 1 again. Offscreen.
//   clang -arch x86_64 -arch arm64 -mmacosx-version-min=14.0 -fobjc-arc -w -framework Metal -framework Foundation -framework CoreGraphics test/depth-bounds-probe.m -o depth-bounds-probe
#import <Metal/Metal.h>

static NSString *const kSource = @"#include <metal_stdlib>\nusing namespace metal;\n"
	"struct V { float4 at [[position]]; };\n"
	// a: the depth at the left edge, b: at the right one
	"vertex V v(uint i [[vertex_id]], constant float2 &z [[buffer(0)]]) { float2 p = float2(i == 1 ? 3 : -1, i == 2 ? 3 : -1); return { float4(p, mix(z.x, z.y, (p.x + 1) / 2), 1) }; }\n"
	"fragment float4 f(constant float &c [[buffer(0)]]) { return float4(c); }\n";

int main(void)
{
	@autoreleasepool {
		id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
		id<MTLCommandQueue> queue = [dev newCommandQueue];
		NSError *err = nil;
		id<MTLLibrary> lib = [dev newLibraryWithSource:kSource options:nil error:&err];
		enum { W = 256, H = 8 };
		static const float bounds[][2] = { { 0, 1 }, { 0.25, 0.75 }, { 0, 0.5 }, { 0.5, 1 }, { 0, 0 }, { 0.3, 0.3 }, { 0.9, 1 } };
		static const MTLPixelFormat formats[] = { MTLPixelFormatDepth32Float, MTLPixelFormatDepth16Unorm, MTLPixelFormatDepth32Float_Stencil8 };
		int wrong = 0, cases = 0;
		for (int f = 0; f < 3; f++)
			for (int samples = 1; samples <= 4; samples *= 4) {
				MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
				pd.vertexFunction = [lib newFunctionWithName:@"v"], pd.fragmentFunction = [lib newFunctionWithName:@"f"];
				pd.colorAttachments[0].pixelFormat = MTLPixelFormatR32Float, pd.depthAttachmentPixelFormat = formats[f], pd.rasterSampleCount = samples;
				if (f == 2)
					pd.stencilAttachmentPixelFormat = formats[f];
				id<MTLRenderPipelineState> ps = [dev newRenderPipelineStateWithDescriptor:pd error:&err];
				id<MTLTexture> (^make)(MTLPixelFormat, int) = ^(MTLPixelFormat format, int n) {
					MTLTextureDescriptor *t = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:W height:H mipmapped:NO];
					t.usage = MTLTextureUsageRenderTarget, t.storageMode = MTLStorageModePrivate, t.sampleCount = n, t.textureType = n > 1 ? MTLTextureType2DMultisample : MTLTextureType2D;
					return [dev newTextureWithDescriptor:t];
				};
				id<MTLTexture> depth = make(formats[f], samples), colour = make(MTLPixelFormatR32Float, samples), one = samples > 1 ? make(MTLPixelFormatR32Float, 1) : colour;
				id<MTLBuffer> out = [dev newBufferWithLength:W * H * 4 options:0];
				for (int tested = 0; tested < 2; tested++)
					for (int b = 0; b < (int)(sizeof bounds / sizeof *bounds); b++) {
						MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
						pass.colorAttachments[0].texture = colour, pass.colorAttachments[0].loadAction = MTLLoadActionClear;
						pass.colorAttachments[0].storeAction = samples > 1 ? MTLStoreActionMultisampleResolve : MTLStoreActionStore, pass.colorAttachments[0].resolveTexture = samples > 1 ? one : nil;
						pass.depthAttachment.texture = depth, pass.depthAttachment.loadAction = MTLLoadActionClear, pass.depthAttachment.clearDepth = 1;
						if (f == 2)
							pass.stencilAttachment.texture = depth;
						id<MTLCommandBuffer> cb = [queue commandBuffer];
						id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass];
						id<MTLDepthStencilState> (^state)(MTLCompareFunction, BOOL) = ^(MTLCompareFunction c, BOOL write) {
							MTLDepthStencilDescriptor *d = [MTLDepthStencilDescriptor new];
							d.depthCompareFunction = c, d.depthWriteEnabled = write;
							return [dev newDepthStencilStateWithDescriptor:d];
						};
						void (^draw)(float, float, float) = ^(float left, float right, float c) {
							const float z[2] = { left, right };
							[e setVertexBytes:z length:8 atIndex:0];
							[e setFragmentBytes:&c length:4 atIndex:0];
							[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
						};
						[e setRenderPipelineState:ps];
						[e setDepthStencilState:state(MTLCompareFunctionAlways, YES)];
						draw(0, 1, 1);   // the depths
						[e setDepthTestMinBound:bounds[b][0] maxBound:bounds[b][1]];
						[e setDepthStencilState:state(tested ? MTLCompareFunctionLess : MTLCompareFunctionAlways, NO)];
						draw(0.4, 0.4, 2);   // (its own depth has no part in the bounds; less than the stored one from 0.4 on)
						[e setDepthTestMinBound:0 maxBound:1];
						[e setScissorRect:(MTLScissorRect){ 0, H / 2, W, H / 2 }];
						[e setDepthStencilState:state(MTLCompareFunctionAlways, NO)];
						draw(0.4, 0.4, 3);
						[e endEncoding];
						id<MTLBlitCommandEncoder> blit = [cb blitCommandEncoder];
						[blit copyFromTexture:one sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(W, H, 1) toBuffer:out destinationOffset:0 destinationBytesPerRow:W * 4 destinationBytesPerImage:0];
						[blit endEncoding];
						[cb commit];
						[cb waitUntilCompleted];
						int bad = 0;
						for (int i = 0; i < W * H; i++) {
							const float z = (i % W + 0.5f) / W, got = ((float *)out.contents)[i];
							if (fabsf(z - bounds[b][0]) < 1.01f / W || fabsf(z - bounds[b][1]) < 1.01f / W || fabsf(z - 0.4f) < 1.01f / W)
								continue;   // (an edge goes through the pixel or beside it)
							const BOOL in = (bounds[b][0] <= 0 || z > bounds[b][0]) && (bounds[b][1] >= 1 || z < bounds[b][1]);
							bad += got != (i / W >= H / 2 ? 3 : in && (!tested || z > 0.4f) ? 2 : 1);
						}
						cases++;
						if (bad || cb.error)
							wrong++, printf("  format %lu, %d samples, bounds %g to %g, %s: %d pixels wrong %s\n", (unsigned long)formats[f], samples, bounds[b][0], bounds[b][1], tested ? "less" : "always", bad, cb.error.localizedDescription.UTF8String ?: "");
					}
			}
		printf("depth-bounds-probe: %d of %d cases wrong on %s\n", wrong, cases, dev.name.UTF8String);
		return wrong != 0;
	}
}
