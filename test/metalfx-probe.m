// metalfx-probe: MTLFXSpatialScaler from a private render target into one, 960x540 to 1920x1080: a picture of flat quarters comes out as
// itself, away from the edges between them. Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework MetalFX -framework Foundation test/metalfx-probe.m -o metalfx-probe
#import <Metal/Metal.h>
#import <MetalFX/MetalFX.h>
#include <stdio.h>
#include <stdlib.h>

int main(void) {
	@autoreleasepool {
		id<MTLDevice> device = MTLCreateSystemDefaultDevice();
		id<MTLCommandQueue> queue = [device newCommandQueue];
		const int w = 960, h = 540;
		int bad = 0, ran = 0;
		for (int usage = 0; usage < 4; usage++) {   // a render target or not, on either side
			id<MTLTexture> t[2];
			for (int k = 0; k < 2; k++) {
				MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:w << k height:h << k mipmapped:NO];
				d.storageMode = MTLStorageModePrivate;
				d.usage = MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite | (k || usage & 1 ? MTLTextureUsageRenderTarget : 0);
				t[k] = [device newTextureWithDescriptor:d];
			}
			MTLFXSpatialScalerDescriptor *sd = [MTLFXSpatialScalerDescriptor new];
			sd.inputWidth = w, sd.inputHeight = h, sd.outputWidth = 2 * w, sd.outputHeight = 2 * h;
			sd.colorTextureFormat = sd.outputTextureFormat = MTLPixelFormatBGRA8Unorm;
			sd.colorProcessingMode = usage & 2 ? MTLFXSpatialScalerColorProcessingModeLinear : MTLFXSpatialScalerColorProcessingModePerceptual;
			id<MTLFXSpatialScaler> scaler = [sd newSpatialScalerWithDevice:device];
			if (!scaler)
				return printf("no spatial scaler\n"), 2;
			id<MTLBuffer> in = [device newBufferWithLength:w * h * 4 options:0], out = [device newBufferWithLength:w * h * 16 options:0];
			uint32_t *p = in.contents;
			static const uint32_t colours[4] = { 0xff2040c0, 0xffc08040, 0xff30b050, 0xff909090 };
			for (int y = 0; y < h; y++)
				for (int x = 0; x < w; x++)
					p[y * w + x] = colours[(y >= h / 2) * 2 + (x >= w / 2)];
			id<MTLCommandBuffer> cb = [queue commandBuffer];
			id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
			[e copyFromBuffer:in sourceOffset:0 sourceBytesPerRow:w * 4 sourceBytesPerImage:0 sourceSize:MTLSizeMake(w, h, 1) toTexture:t[0] destinationSlice:0
			    destinationLevel:0 destinationOrigin:MTLOriginMake(0, 0, 0)];
			[e endEncoding];
			scaler.colorTexture = t[0], scaler.outputTexture = t[1];
			[scaler encodeToCommandBuffer:cb];
			e = [cb blitCommandEncoder];
			[e copyFromTexture:t[1] sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(2 * w, 2 * h, 1) toBuffer:out destinationOffset:0
			    destinationBytesPerRow:w * 8 destinationBytesPerImage:0];
			[e endEncoding];
			[cb commit];
			[cb waitUntilCompleted];
			const uint8_t *o = out.contents;
			int wrong = 0;
			for (int y = 0; y < 2 * h; y++)
				for (int x = 0; x < 2 * w; x++) {
					if (abs(x - w) < 16 || abs(y - h) < 16)
						continue;
					const uint8_t *c = (const uint8_t *)&colours[(y >= h) * 2 + (x >= w)];
					for (int n = 0; n < 4; n++)
						wrong += abs(o[(y * 2 * w + x) * 4 + n] - c[n]) > 2;
				}
			ran++, bad += wrong != 0 || cb.error;
			printf("%s %s, %s: %d channels wrong %s\n", wrong || cb.error ? "FAIL" : "ok  ", usage & 1 ? "from a render target" : "from a plain texture",
			       usage & 2 ? "linear" : "perceptual", wrong, cb.error.localizedDescription.UTF8String ?: "");
		}
		printf("metalfx-probe: %d of %d cases wrong on %s\n", bad, ran, device.name.UTF8String);
		return bad != 0;
	}
}
