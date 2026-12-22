// blit-lifetime-probe: what a blit uses lives until its command buffer has run, though the app let go of it right after encoding (as
// Metal's command buffers keep it). Mip levels made of a texture, and a buffer's rows copied into one: the card read freed memory there
// and hung (PR 45, 2026-12-22). By weak references, so that a failure shows without a hang. Exit 1 when one is gone too early.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/blit-lifetime-probe.m -o blit-lifetime-probe
#import <Metal/Metal.h>
#include <stdio.h>

int main(void) {
	id<MTLDevice> device = MTLCreateSystemDefaultDevice();
	id<MTLCommandQueue> queue = [device newCommandQueue];
	int bad = 0;
	for (int managed = 0; managed < 2; managed++)
		for (int how = 0; how < 2; how++) {
			__weak id<MTLTexture> texture;
			__weak id<MTLBuffer> buffer;
			id<MTLCommandBuffer> cb;
			@autoreleasepool {
				MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:256 height:256 mipmapped:YES];
				d.storageMode = managed ? MTLStorageModeManaged : MTLStorageModePrivate;
				d.usage = MTLTextureUsageShaderRead;
				id<MTLTexture> t = [device newTextureWithDescriptor:d];
				id<MTLBuffer> b = [device newBufferWithLength:256 * 256 * 4 options:MTLResourceStorageModeShared];
				texture = t, buffer = how ? b : nil;
				cb = [queue commandBuffer];
				id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
				if (how)
					[e copyFromBuffer:b sourceOffset:0 sourceBytesPerRow:1024 sourceBytesPerImage:0 sourceSize:MTLSizeMake(256, 256, 1) toTexture:t
					    destinationSlice:0 destinationLevel:0 destinationOrigin:MTLOriginMake(0, 0, 0)];
				else
					[e generateMipmapsForTexture:t];
				[e endEncoding];
			}
			const int gone = !texture || (how && !buffer);
			bad += gone;
			printf("%s: %s, %s texture\n", gone ? "GONE" : "kept", how ? "a buffer's rows into a texture" : "mip levels", managed ? "managed" : "private");
			if (!gone) {   // (gone: not committed, the card would read freed memory)
				[cb commit];
				[cb waitUntilCompleted];
			}
		}
	printf("blit-lifetime-probe: %d of 4 gone before they ran\n", bad);
	return bad != 0;
}
