// planar-surface-copy-probe: issue #124. A two-plane 420v IOSurface with rows the card cannot walk in place (794 bytes), its planes
// wrapped as R8 / RG8 textures that are only read, copied into level 0 of mipmapped textures as Core Animation does for Apple Music's
// HEIF covers. Inside WindowServer the driver keeps such a plane's copy in VRAM only, so the probe must run under that name:
//   clang -arch x86_64 -mmacosx-version-min=14.0 -fobjc-arc -framework Foundation -framework Metal -framework IOSurface \
//         -framework CoreVideo test/planar-surface-copy-probe.m -o WindowServer && ./WindowServer
// (`./WindowServer 1024` gives aligned rows: Apple's GPUs copy only those correctly, which checks the probe itself.)
// Prints one line a plane and "0 of 2 failed" when both copies hold the surface's pixels (before the fix both stayed zero).
#import <CoreVideo/CoreVideo.h>
#import <Foundation/Foundation.h>
#import <IOSurface/IOSurface.h>
#import <Metal/Metal.h>

int main(int argc, char **argv)
{
	@autoreleasepool {
		const size_t w = 794, h = 794, rb = argc > 1 ? strtoul(argv[1], NULL, 0) : w;   // (a row pitch to check the probe on another GPU)
		NSDictionary *planes[2] = {
			@{ (id)kIOSurfacePlaneWidth: @(w), (id)kIOSurfacePlaneHeight: @(h), (id)kIOSurfacePlaneBytesPerElement: @1,
			   (id)kIOSurfacePlaneBytesPerRow: @(rb), (id)kIOSurfacePlaneOffset: @0, (id)kIOSurfacePlaneSize: @(rb * h) },
			@{ (id)kIOSurfacePlaneWidth: @(w / 2), (id)kIOSurfacePlaneHeight: @(h / 2), (id)kIOSurfacePlaneBytesPerElement: @2,
			   (id)kIOSurfacePlaneBytesPerRow: @(rb), (id)kIOSurfacePlaneOffset: @(rb * h), (id)kIOSurfacePlaneSize: @(rb * h / 2) },
		};
		IOSurfaceRef s = IOSurfaceCreate((__bridge CFDictionaryRef) @{
			(id)kIOSurfaceWidth: @(w), (id)kIOSurfaceHeight: @(h), (id)kIOSurfacePixelFormat: @(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange),
			(id)kIOSurfaceAllocSize: @(rb * h * 3 / 2), (id)kIOSurfacePlaneInfo: @[ planes[0], planes[1] ] });
		if (!s) {
			printf("no IOSurface\n");
			return 1;
		}
		IOSurfaceLock(s, 0, NULL);
		for (size_t p = 0; p < 2; p++) {
			uint8_t *base = IOSurfaceGetBaseAddressOfPlane(s, p);
			const size_t bpr = IOSurfaceGetBytesPerRowOfPlane(s, p), rows = IOSurfaceGetHeightOfPlane(s, p);
			for (size_t y = 0; y < rows; y++)
				for (size_t x = 0; x < bpr; x++)
					base[y * bpr + x] = (uint8_t)(x * 7 + y * 13 + p * 101 + 1);
		}
		IOSurfaceUnlock(s, 0, NULL);
		printf("rows: %zu and %zu bytes\n", IOSurfaceGetBytesPerRowOfPlane(s, 0), IOSurfaceGetBytesPerRowOfPlane(s, 1));

		id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
		id<MTLCommandQueue> q = [dev newCommandQueue];
		int failed = 0;
		for (NSUInteger p = 0; p < 2; p++) {
			const NSUInteger pw = IOSurfaceGetWidthOfPlane(s, p), ph = IOSurfaceGetHeightOfPlane(s, p);
			const MTLPixelFormat fmt = p ? MTLPixelFormatRG8Unorm : MTLPixelFormatR8Unorm;
			MTLTextureDescriptor *sd = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:fmt width:pw height:ph mipmapped:NO];
			sd.usage = MTLTextureUsageShaderRead;
			sd.storageMode = MTLStorageModeShared;
			id<MTLTexture> plane = [dev newTextureWithDescriptor:sd iosurface:s plane:p];
			MTLTextureDescriptor *dd = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:fmt width:pw height:ph mipmapped:YES];
			dd.usage = MTLTextureUsageShaderRead;
			dd.storageMode = MTLStorageModeShared;
			id<MTLTexture> dst = [dev newTextureWithDescriptor:dd];
			id<MTLCommandBuffer> cb = [q commandBuffer];
			id<MTLBlitCommandEncoder> be = [cb blitCommandEncoder];
			[be copyFromTexture:plane sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(pw, ph, 1)
			          toTexture:dst destinationSlice:0 destinationLevel:0 destinationOrigin:MTLOriginMake(0, 0, 0)];
			[be endEncoding];
			[cb commit];
			[cb waitUntilCompleted];
			const NSUInteger bpp = p ? 2 : 1, row = pw * bpp;
			NSMutableData *got = [NSMutableData dataWithLength:row * ph];
			[dst getBytes:got.mutableBytes bytesPerRow:row fromRegion:MTLRegionMake2D(0, 0, pw, ph) mipmapLevel:0];
			const uint8_t *g = got.bytes, *want = IOSurfaceGetBaseAddressOfPlane(s, p);
			const size_t bpr = IOSurfaceGetBytesPerRowOfPlane(s, p);
			NSUInteger bad = 0;
			for (NSUInteger y = 0; y < ph; y++)
				bad += memcmp(g + y * row, want + y * bpr, row) != 0;
			printf("plane %lu (%lux%lu): %lu of %lu rows differ%s%s\n", (unsigned long)p, (unsigned long)pw, (unsigned long)ph,
			       (unsigned long)bad, (unsigned long)ph, cb.error ? ", error: " : "", cb.error ? cb.error.localizedDescription.UTF8String : "");
			failed += bad || cb.error;
		}
		printf("%d of 2 failed on %s\n", failed, dev.name.UTF8String);
		CFRelease(s);
		return failed != 0;
	}
}
