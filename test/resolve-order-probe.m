// Multisample resolves in order with the work around them: in one command buffer, 64 times over, a 4x target cleared to a new colour and
// half covered by a draw, resolved into the same texture, which a draw and a kernel then read at once. A resolve that ran early, late or
// with another's table shows as another round's colour. Into a private texture, an IOSurface's (a drawable's path) and an sRGB one.
//   clang -fobjc-arc -O2 test/resolve-order-probe.m -framework Metal -framework Foundation -framework IOSurface -o resolve-order-probe
#import <Metal/Metal.h>
#import <IOSurface/IOSurface.h>

enum { kRounds = 64, kW = 1024, kH = 512 };

int main(void) {
	@autoreleasepool {
		id<MTLDevice> device = MTLCreateSystemDefaultDevice();
		id<MTLCommandQueue> queue = [device newCommandQueue];
		NSError *error = nil;
		id<MTLLibrary> lib = [device newLibraryWithSource:@"#include <metal_stdlib>\nusing namespace metal;\n"
		    "vertex float4 left(uint i [[vertex_id]]) { return float4(i & 1 ? 0 : -1, i & 2 ? 1 : -1, 0, 1); }\n"
		    "vertex float4 all(uint i [[vertex_id]]) { return float4(i & 1 ? 1 : -1, i & 2 ? 1 : -1, 0, 1); }\n"
		    "fragment float4 paint(constant float4 &c [[buffer(0)]]) { return c; }\n"
		    "fragment float4 show(float4 p [[position]], texture2d<float> t [[texture(0)]]) { return t.read(uint2(p.x < 8 ? 100 : 900, p.y * 8)); }\n"
		    "kernel void take(texture2d<float> t [[texture(0)]], device float4 *out [[buffer(0)]], constant uint &round [[buffer(1)]], uint i [[thread_position_in_grid]])\n"
		    "{ out[round * 2 + i] = t.read(uint2(i ? 900 : 100, 300)); }" options:nil error:&error];
		if (!lib)
			return printf("library: %s\n", error.localizedDescription.UTF8String), 2;
		id<MTLComputePipelineState> take = [device newComputePipelineStateWithFunction:[lib newFunctionWithName:@"take"] error:&error];
		id<MTLRenderPipelineState> (^pipe)(NSString *, NSString *, MTLPixelFormat, int) = ^(NSString *v, NSString *f, MTLPixelFormat format, int samples) {
			MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
			d.vertexFunction = [lib newFunctionWithName:v], d.fragmentFunction = [lib newFunctionWithName:f];
			d.colorAttachments[0].pixelFormat = format, d.rasterSampleCount = samples;
			return [device newRenderPipelineStateWithDescriptor:d error:NULL];
		};
		int bad = 0, ran = 0;
		const char *const names[3] = { "private", "surface", "sRGB" };
		for (int kind = 0; kind < 3; kind++) {
			const MTLPixelFormat f = kind == 2 ? MTLPixelFormatBGRA8Unorm_sRGB : MTLPixelFormatBGRA8Unorm;
			MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:f width:kW height:kH mipmapped:NO];
			d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
			d.storageMode = MTLStorageModePrivate;
			id<MTLTexture> into = nil;
			if (kind == 1) {
				MTLTextureDescriptor *s = [d copy];
				s.storageMode = MTLStorageModeManaged;
				IOSurfaceRef surface = IOSurfaceCreate((__bridge CFDictionaryRef) @{ (id)kIOSurfaceWidth: @(kW), (id)kIOSurfaceHeight: @(kH),
					(id)kIOSurfaceBytesPerElement: @4, (id)kIOSurfaceBytesPerRow: @(kW * 4), (id)kIOSurfacePixelFormat: @((uint32_t)'BGRA') });
				into = [device newTextureWithDescriptor:s iosurface:surface plane:0];
				CFRelease(surface);
			} else {
				into = [device newTextureWithDescriptor:d];
			}
			d.pixelFormat = MTLPixelFormatRGBA32Float, d.width = 16, d.height = 64;
			id<MTLTexture> shown = [device newTextureWithDescriptor:d];
			id<MTLBuffer> seen = [device newBufferWithLength:kRounds * 32 options:0], drawn = [device newBufferWithLength:kRounds * 256 options:0];
			id<MTLRenderPipelineState> paint = pipe(@"left", @"paint", f, 4), show = pipe(@"all", @"show", MTLPixelFormatRGBA32Float, 1);
			id<MTLCommandBuffer> cb = [queue commandBuffer];
			for (uint32_t i = 0; i < kRounds; i++) {
				const float clear = i / 63.0f, colour[4] = { 0, 1 - clear, 0, 1 };
				d.pixelFormat = f, d.width = kW, d.height = kH, d.textureType = MTLTextureType2DMultisample, d.sampleCount = 4;
				MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
				rp.colorAttachments[0].texture = [device newTextureWithDescriptor:d];   // (let go at once, as an app may)
				rp.colorAttachments[0].resolveTexture = into;
				rp.colorAttachments[0].loadAction = MTLLoadActionClear;
				rp.colorAttachments[0].clearColor = MTLClearColorMake(clear, 0, 0, 1);
				rp.colorAttachments[0].storeAction = MTLStoreActionMultisampleResolve;
				id<MTLRenderCommandEncoder> re = [cb renderCommandEncoderWithDescriptor:rp];
				[re setRenderPipelineState:paint];
				[re setFragmentBytes:colour length:sizeof colour atIndex:0];
				[re drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
				[re endEncoding];
				rp = [MTLRenderPassDescriptor renderPassDescriptor];
				rp.colorAttachments[0].texture = shown;
				rp.colorAttachments[0].loadAction = MTLLoadActionLoad;
				rp.colorAttachments[0].storeAction = MTLStoreActionStore;
				re = [cb renderCommandEncoderWithDescriptor:rp];
				[re setRenderPipelineState:show];
				[re setFragmentTexture:into atIndex:0];
				[re setScissorRect:(MTLScissorRect){ 0, i, 16, 1 }];
				[re drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
				[re endEncoding];
				id<MTLComputeCommandEncoder> ce = [cb computeCommandEncoder];
				[ce setComputePipelineState:take];
				[ce setTexture:into atIndex:0], [ce setBuffer:seen offset:0 atIndex:0], [ce setBytes:&i length:4 atIndex:1];
				[ce dispatchThreads:MTLSizeMake(2, 1, 1) threadsPerThreadgroup:MTLSizeMake(2, 1, 1)];
				[ce endEncoding];
			}
			id<MTLBlitCommandEncoder> be = [cb blitCommandEncoder];
			[be copyFromTexture:shown sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(16, kRounds, 1) toBuffer:drawn
			    destinationOffset:0 destinationBytesPerRow:256 destinationBytesPerImage:0];
			[be endEncoding];
			[cb commit], [cb waitUntilCompleted];
			if (cb.error)
				printf("%s: %s\n", names[kind], cb.error.localizedDescription.UTF8String);
			for (int i = 0; i < kRounds; i++) {
				const float c = i / 63.0f, *k = (const float *)seen.contents + i * 8, *p = (const float *)drawn.contents + i * 64;
				const float want[2][4] = { { 0, 1 - c, 0, 1 }, { c, 0, 0, 1 } };
				int off = 0;
				for (int side = 0; side < 2; side++)
					for (int n = 0; n < 4; n++)
						off += fabsf(k[side * 4 + n] - want[side][n]) > 0.012f, off += fabsf(p[side * 32 + n] - want[side][n]) > 0.012f;
				ran++;
				if (off && bad++ < 8)
					printf("FAIL %s round %d: kernel read %.2f %.2f, draw read %.2f %.2f, want %.2f %.2f\n", names[kind], i, k[1], k[4], p[1], p[32], 1 - c, c);
			}
		}
		printf("resolve-order-probe: %d of %d cases wrong on %s\n", bad, ran, device.name.UTF8String);
		return bad != 0;
	}
}
