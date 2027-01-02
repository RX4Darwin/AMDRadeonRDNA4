// A command buffer's staged data (here generateMipmaps' descriptor tables) stays its own until the card is done with it: issue 225.
// Many small images' mipmaps in one command buffer, as a page of icons: their tables go past its first 16 KiB chunk, nothing else is in
// that, and a kernel keeps the card busy meanwhile. The first chunk was given back once the command buffer was submitted: memory allocated
// then lay over the tables, the mipmap kernel read pixels as descriptors, and its wave stopped (Safari's GPU process, and the desktop with it).
//   clang -arch x86_64 -fobjc-arc -framework Metal -framework Foundation test/staged-chunk-probe.m -o staged-chunk-probe
// Exit 0: every level right.
#import <Metal/Metal.h>

static NSString *const kSource = @"#include <metal_stdlib>\nusing namespace metal;\n"
	"kernel void busy(device uint *o [[buffer(0)]], uint i [[thread_position_in_grid]]) {\n"
	"	uint x = i | 1; for (uint n = 0; n < 6000000; n++) x ^= x << 13, x ^= x >> 17, x ^= x << 5; o[i & 1023] = x; }\n";

int main(void)
{
	@autoreleasepool {
		enum { kImages = 24, kSide = 64 };   // 6 levels made of each: 144 tables of 256 bytes
		id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
		NSError *why = nil;
		id<MTLLibrary> lib = [dev newLibraryWithSource:kSource options:nil error:&why];
		id<MTLComputePipelineState> busy = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"busy"] error:&why];
		if (!busy)
			return printf("no pipeline: %s\n", why.localizedDescription.UTF8String), 2;
		id<MTLCommandQueue> queue = [dev newCommandQueue];
		id<MTLBuffer> out = [dev newBufferWithLength:65536 options:MTLResourceStorageModeShared];
		MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:kSide height:kSide mipmapped:YES];
		d.storageMode = MTLStorageModeShared;
		d.usage = MTLTextureUsageShaderRead;
		// what the stopped wave held as its two descriptors, at their places in each 256 bytes
		uint32_t junk[4096];
		const uint32_t seen[16] = { 0x0085ff76, 0x0058ffc2, 0xffe41200, 0xf6340085, 0xd986a3f5, 0x0085ffef, 0xffd04f00, 0xff53d5ff,
		                            0x00000085, 0x001c1800, 0x00000000, 0x02020201, 0x02020202, 0xfd0b0002, 0xffffffff, 0xffffffff };
		for (int i = 0; i < 4096; i++)
			junk[i] = seen[i & 15];
		int bad = 0, failed = 0;
		double longest = 0;
		for (int round = 0; round < 5 && !failed; round++) {
			id<MTLTexture> images[kImages];
			uint32_t level0[kSide * kSide];
			for (int n = 0; n < kImages; n++) {
				images[n] = [dev newTextureWithDescriptor:d];
				for (int i = 0; i < kSide * kSide; i++)
					level0[i] = 0xff204060 + round * kImages + n;
				[images[n] replaceRegion:MTLRegionMake2D(0, 0, kSide, kSide) mipmapLevel:0 withBytes:level0 bytesPerRow:kSide * 4];
			}
			id<MTLCommandBuffer> cb = [queue commandBuffer];
			id<MTLComputeCommandEncoder> c = [cb computeCommandEncoder];
			[c setComputePipelineState:busy];
			[c setBuffer:out offset:0 atIndex:0];
			[c dispatchThreads:MTLSizeMake(4096, 1, 1) threadsPerThreadgroup:MTLSizeMake(64, 1, 1)];
			[c endEncoding];
			id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
			for (int n = 0; n < kImages; n++)
				[b generateMipmapsForTexture:images[n]];
			[b endEncoding];
			[cb commit];
			[cb waitUntilScheduled];
			NSMutableArray *over = [NSMutableArray array];   // what an app allocates next
			for (int i = 0; i < 400 && cb.status < MTLCommandBufferStatusCompleted; i++) {
				[over addObject:[dev newBufferWithBytes:junk length:sizeof junk options:MTLResourceStorageModeShared]];
				usleep(100);
			}
			[cb waitUntilCompleted];
			longest = MAX(longest, cb.GPUEndTime - cb.GPUStartTime);
			if (cb.error)
				failed++, printf("round %d: %s\n", round, cb.error.localizedDescription.UTF8String);
			for (int n = 0; n < kImages && !cb.error; n++)
				for (NSUInteger l = 1; l < images[n].mipmapLevelCount; l++) {
					const NSUInteger w = kSide >> l;
					uint32_t got[kSide * kSide / 4] = {};
					[images[n] getBytes:got bytesPerRow:w * 4 fromRegion:MTLRegionMake2D(0, 0, w, w) mipmapLevel:l];
					for (NSUInteger i = 0; i < w * w; i++)
						bad += got[i] != 0xff204060 + round * kImages + n;
				}
		}
		printf("%s: %d command buffers failed, %d pixels wrong (the card busy %.0f ms)\n", failed || bad ? "FAIL" : "PASS", failed, bad, longest * 1e3);
		return failed || bad;
	}
}
