// More private mipmapped textures than the card has memory for: each must be made (in the Mac's memory once the card's is gone) or refused
// with nil, and every one made must keep its own colour in its first and later levels.
//
//   clang -fobjc-arc -O2 test/vram-full-probe.m -framework Metal -framework Foundation -framework CoreGraphics -o vram-full-probe
//   vram-full-probe [GiB, default 20]
#import <Metal/Metal.h>

enum { kSide = 4096, kRead = 4 };   // RGBA8 with 13 levels: 85 MiB each; kRead x kRead pixels read of a level

int main(int argc, char **argv)
{
	@autoreleasepool {
		id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
		id<MTLCommandQueue> queue = [dev newCommandQueue];
		const uint64_t want = (argc > 1 ? strtoull(argv[1], NULL, 0) : 20) << 30;
		const NSUInteger count = want / (4ull * kSide * kSide * 4 / 3);
		NSMutableArray<id<MTLTexture>> *all = [NSMutableArray array];
		int wrong = 0;
		MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:kSide height:kSide mipmapped:YES];
		d.storageMode = MTLStorageModePrivate;
		d.usage = MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget;
		for (NSUInteger i = 0; i < count; i++) @autoreleasepool {
			id<MTLTexture> t = [dev newTextureWithDescriptor:d];
			if (!t)
				break;
			[all addObject:t];
			id<MTLCommandBuffer> cb = [queue commandBuffer];
			MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor new];
			rp.colorAttachments[0].texture = t;
			rp.colorAttachments[0].loadAction = MTLLoadActionClear, rp.colorAttachments[0].storeAction = MTLStoreActionStore;
			rp.colorAttachments[0].clearColor = MTLClearColorMake((i & 255) / 255.0, (i >> 8) / 255.0, (255 - (i & 255)) / 255.0, 1);
			[[cb renderCommandEncoderWithDescriptor:rp] endEncoding];
			id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
			[b generateMipmapsForTexture:t];
			[b endEncoding];
			[cb commit];
			[cb waitUntilCompleted];
			if (cb.error)
				wrong++, printf("FAIL texture %lu: %s\n", (unsigned long)i, cb.error.localizedDescription.UTF8String);
		}
		printf("%lu of %lu textures made, %.1f GiB\n", (unsigned long)all.count, (unsigned long)count, all.count * (4.0 * kSide * kSide * 4 / 3) / (1 << 30));
		id<MTLBuffer> out = [dev newBufferWithLength:kRead * 256 options:MTLResourceStorageModeShared];
		for (NSUInteger i = 0; i < all.count; i++)
			for (NSUInteger l = 0; l <= 10; l += 5) @autoreleasepool {
				memset(out.contents, 0xee, out.length);
				id<MTLCommandBuffer> cb = [queue commandBuffer];
				id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
				[b copyFromTexture:all[i] sourceSlice:0 sourceLevel:l sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(kRead, kRead, 1)
				            toBuffer:out destinationOffset:0 destinationBytesPerRow:256 destinationBytesPerImage:kRead * 256];
				[b endEncoding];
				[cb commit];
				[cb waitUntilCompleted];
				const uint8_t *p = (const uint8_t *)out.contents + 256 + 4;   // the second pixel of the second row
				if (cb.error || p[0] != (i & 255) || p[1] != i >> 8 || p[2] != 255 - (i & 255) || p[3] != 255) {
					if (wrong++ < 8)
						printf("FAIL texture %lu level %lu: %u %u %u %u\n", (unsigned long)i, (unsigned long)l, p[0], p[1], p[2], p[3]);
				}
			}
		printf("vram-full-probe: %d wrong on %s\n", wrong, dev.name.UTF8String);
		return wrong != 0;
	}
}
