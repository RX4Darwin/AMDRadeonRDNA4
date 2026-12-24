// wake-draw-probe [rounds [seconds between]]: the first draws after the graphics part was off (GFXOFF: about 2 s without work). A round draws
// a quad into the left half of a colour and a depth target in each of two passes, and a kernel reads a pixel of each. Before 2026-12-24 the
// first draw after a wake was lost in half the rounds (in the others WindowServer's was): the clear was there, the quad was not.
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -O2 test/wake-draw-probe.m -framework Metal -framework Foundation -framework CoreGraphics -o wake-draw-probe
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <unistd.h>

static NSString *const kSource = @"#include <metal_stdlib>\nusing namespace metal;"
	"vertex float4 vs(uint i [[vertex_id]]) { return float4(i & 1 ? 0 : -1, i & 2 ? 1 : -1, 0.1, 1); }"
	"fragment float4 fs() { return float4(0, 1, 0, 1); }"
	"kernel void look(depth2d<float> z [[texture(0)]], texture2d<float> c [[texture(1)]], device float2 &out [[buffer(0)]]) {"
	"	out = float2(z.read(uint2(20, 20)), c.read(uint2(20, 20)).y); }";

int main(int argc, char **argv)
{
	@autoreleasepool {
		const int rounds = argc > 1 ? atoi(argv[1]) : 12;
		const double pause = argc > 2 ? atof(argv[2]) : 3;
		id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
		id<MTLCommandQueue> queue = [dev newCommandQueue];
		NSError *err = nil;
		id<MTLLibrary> lib = [dev newLibraryWithSource:kSource options:nil error:&err];
		MTLRenderPipelineDescriptor *p = [MTLRenderPipelineDescriptor new];
		p.vertexFunction = [lib newFunctionWithName:@"vs"], p.fragmentFunction = [lib newFunctionWithName:@"fs"];
		p.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm, p.depthAttachmentPixelFormat = MTLPixelFormatDepth32Float;
		id<MTLRenderPipelineState> draw = lib ? [dev newRenderPipelineStateWithDescriptor:p error:&err] : nil;
		id<MTLComputePipelineState> look = draw ? [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"look"] error:&err] : nil;
		if (!look) {
			printf("wake-draw-probe: %s\n", err.localizedDescription.UTF8String ?: "no device");
			return 1;
		}
		MTLDepthStencilDescriptor *less = [MTLDepthStencilDescriptor new];
		less.depthCompareFunction = MTLCompareFunctionLess, less.depthWriteEnabled = YES;
		id<MTLDepthStencilState> depth = [dev newDepthStencilStateWithDescriptor:less];
		int wrong = 0;
		for (int round = 0; round < rounds; round++) {
			@autoreleasepool {
				usleep(pause * 1e6);
				id<MTLBuffer> out = [dev newBufferWithLength:512 options:MTLResourceStorageModeShared];
				id<MTLCommandBuffer> cb = [queue commandBuffer];
				for (int k = 0; k < 2; k++) {
					MTLTextureDescriptor *t = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:p.depthAttachmentPixelFormat width:300 height:140 mipmapped:NO];
					t.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead, t.storageMode = MTLStorageModePrivate;
					id<MTLTexture> z = [dev newTextureWithDescriptor:t];
					t.pixelFormat = MTLPixelFormatRGBA8Unorm;
					id<MTLTexture> c = [dev newTextureWithDescriptor:t];
					MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor new];
					pass.depthAttachment.texture = z, pass.depthAttachment.clearDepth = 0.9;
					pass.depthAttachment.loadAction = MTLLoadActionClear, pass.depthAttachment.storeAction = MTLStoreActionStore;
					pass.colorAttachments[0].texture = c;
					pass.colorAttachments[0].loadAction = MTLLoadActionClear, pass.colorAttachments[0].storeAction = MTLStoreActionStore;
					id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass];
					[e setRenderPipelineState:draw];
					[e setDepthStencilState:depth];
					[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
					[e endEncoding];
					id<MTLComputeCommandEncoder> read = [cb computeCommandEncoder];
					[read setComputePipelineState:look];
					[read setTexture:z atIndex:0];
					[read setTexture:c atIndex:1];
					[read setBuffer:out offset:256 * k atIndex:0];
					[read dispatchThreadgroups:MTLSizeMake(1, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
					[read endEncoding];
				}
				[cb commit];
				[cb waitUntilCompleted];
				const float *o = out.contents;
				bool ok = cb.status == MTLCommandBufferStatusCompleted;
				for (int k = 0; k < 2; k++)
					ok = ok && fabsf(o[64 * k] - 0.1f) < 1e-4f && o[64 * k + 1] == 1;
				if (!ok)
					wrong++, printf("  round %d: depth %g, colour %g; second pass %g, %g\n", round, o[0], o[1], o[64], o[65]);
			}
		}
		printf("wake-draw-probe: %d of %d rounds wrong on %s\n", wrong, rounds, dev.name.UTF8String);
		return wrong != 0;
	}
}
