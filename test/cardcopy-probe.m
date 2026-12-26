// The driver's copies on the card of host buffers (cardCopy: in RDNA4MTLDevice.mm): a kernel sums a Shared buffer that is read again and
// again, written in between in every way there is; each sum must be of what was last written. RDNA4_CARDCOPY=0: the same without copies.
// The buffer is of 16 MiB, or of as many as the first argument says (over 256 it is made of pieces); the second: how many rounds, 60.
// clang -fobjc-arc -O2 test/cardcopy-probe.m -framework Metal -framework Foundation -framework CoreGraphics
#import <Metal/Metal.h>
#include <fcntl.h>
#include <unistd.h>

static NSString *const kSource = @"#include <metal_stdlib>\nusing namespace metal;\n"
"struct Box { device uint *to; };\n"
"kernel void total(device const uint *in [[buffer(0)]], device atomic_uint *out [[buffer(1)]], constant uint &n [[buffer(2)]],"
" uint i [[thread_position_in_grid]], uint w [[threads_per_grid]]) { uint s = 0; for (uint k = i; k < n; k += w) s += in[k];"
" atomic_fetch_add_explicit(out, s, memory_order_relaxed); }\n"
"kernel void put(device uint *to [[buffer(0)]], constant uint2 &v [[buffer(1)]]) { to[v.x] = v.y; }\n"
"kernel void putThrough(constant Box &b [[buffer(0)]], constant uint2 &v [[buffer(1)]]) { b.to[v.x] = v.y; }\n";

static id<MTLDevice> dev;
static id<MTLCommandQueue> queue;
static id<MTLComputePipelineState> total, put, putThrough;
static uint32_t kWords = 4 << 20;
static int wrong, checks;

static void encodeTotal(id<MTLCommandBuffer> cb, id<MTLBuffer> in, id<MTLBuffer> out)
{
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	[e setComputePipelineState:total];
	[e setBuffer:in offset:0 atIndex:0];
	[e setBuffer:out offset:0 atIndex:1];
	[e setBytes:&kWords length:4 atIndex:2];
	[e dispatchThreads:MTLSizeMake(65536, 1, 1) threadsPerThreadgroup:MTLSizeMake(64, 1, 1)];
	[e endEncoding];
}
static id<MTLBuffer> out(void) { id<MTLBuffer> b = [dev newBufferWithLength:4 options:0]; *(uint32_t *)b.contents = 0; return b; }
static uint32_t cpuTotal(id<MTLBuffer> b) { uint32_t s = 0; const uint32_t *p = b.contents; for (uint32_t i = 0; i < kWords; i++) s += p[i]; return s; }
static void check(const char *what, id<MTLBuffer> got, uint32_t want)
{
	const uint32_t is = *(uint32_t *)got.contents;
	checks++;
	if (is != want)
		wrong++, printf("%s: %u, not %u\n", what, is, want);
}
static uint32_t sum(id<MTLBuffer> in)
{
	id<MTLBuffer> o = out();
	id<MTLCommandBuffer> cb = [queue commandBuffer];
	encodeTotal(cb, in, o);
	[cb commit], [cb waitUntilCompleted];
	return *(uint32_t *)o.contents;
}
static void encodePut(id<MTLCommandBuffer> cb, id<MTLBuffer> to, uint32_t at, uint32_t v, BOOL through, id<MTLBuffer> box)
{
	const uint32_t arg[2] = { at, v };
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	if (through)
		*(uint64_t *)box.contents = to.gpuAddress, [e useResource:to usage:MTLResourceUsageRead];   // (what it does is not said)
	[e setComputePipelineState:through ? putThrough : put];
	[e setBuffer:through ? box : to offset:0 atIndex:0];
	[e setBytes:arg length:8 atIndex:1];
	[e dispatchThreads:MTLSizeMake(1, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
	[e endEncoding];
}

int main(int argc, char **argv)
{
	const int rounds = argc > 2 ? atoi(argv[2]) : 60;
	kWords = (argc > 1 ? atoi(argv[1]) : 16) << 18;
	@autoreleasepool {
		dev = MTLCreateSystemDefaultDevice();
		queue = [dev newCommandQueue];
		NSError *why = nil;
		id<MTLLibrary> lib = [dev newLibraryWithSource:kSource options:nil error:&why];
		total = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"total"] error:&why];
		put = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"put"] error:&why];
		putThrough = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"putThrough"] error:&why];
		if (!total || !put || !putThrough)
			return NSLog(@"%@", why), 2;
		id<MTLBuffer> in = [dev newBufferWithLength:kWords * 4 options:0], box = [dev newBufferWithLength:8 options:0];
		uint32_t *cpu = in.contents;
		for (uint32_t i = 0; i < kWords; i++)
			cpu[i] = i * 2654435761u;
		uint32_t want = cpuTotal(in);
		char path[] = "/tmp/cardcopy.XXXXXX";
		const int fd = mkstemp(path);
		uint32_t *file = malloc(1 << 20);
		arc4random_buf(file, 1 << 20);
		write(fd, file, 1 << 20);

		for (int round = 0; round < rounds; round++) @autoreleasepool {
			// read often enough that a copy exists, whatever the back-off after the last round's writes
			for (int i = 0; i < 3 + (round % 5) * 40; i++) {
				const uint32_t got = sum(in);
				checks++;
				if (got != want)
					wrong++ < 20 ? printf("round %d (after way %d), read %d: %u, not %u\n", round, (round + 9) % 10, i, got, want) : 0;
			}
			const uint32_t at = arc4random_uniform(kWords), v = arc4random();
			switch (round % 10) {
			case 0: cpu[at] = v; break;
			case 1: lseek(fd, 0, SEEK_SET); pread(fd, (char *)cpu + (at & ~4095u), 1 << 20 < (kWords * 4 - (at & ~4095u)) ? 1 << 20 : 4096, 0); break;
			case 2: {   // written and read in one command buffer, read before too
				id<MTLBuffer> before = out(), after = out();
				const uint32_t old = cpu[at];
				for (int i = 0; i < 3; i++) sum(in);
				id<MTLCommandBuffer> cb = [queue commandBuffer];
				encodeTotal(cb, in, before);
				encodePut(cb, in, at, v, NO, nil);
				encodeTotal(cb, in, after);
				[cb commit], [cb waitUntilCompleted];
				check("before a kernel's write in one command buffer", before, want);
				check("after it", after, want - old + v);
				break;
			}
			case 3: {   // the write encoded first and run between two reads encoded later
				id<MTLBuffer> a = out(), b = out();
				const uint32_t old = cpu[at];
				for (int i = 0; i < 3; i++) sum(in);
				id<MTLCommandBuffer> w = [queue commandBufferWithUnretainedReferences], ra = [queue commandBuffer], rb = [queue commandBuffer];
				encodePut(w, in, at, v, NO, nil);
				encodeTotal(ra, in, a), encodeTotal(rb, in, b);
				[ra commit], [w commit], [rb commit], [rb waitUntilCompleted];
				check("a read run before a write encoded before it", a, want);
				check("one run after it", b, want - old + v);
				break;
			}
			case 4: { id<MTLCommandBuffer> cb = [queue commandBuffer]; encodePut(cb, in, at, v, YES, box); [cb commit], [cb waitUntilCompleted]; break; }
			case 5: case 6: {
				id<MTLCommandBuffer> cb = [queue commandBuffer];
				id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
				if (round % 10 == 5)
					[e fillBuffer:in range:NSMakeRange((at & ~255u) * 2, 65536) value:(uint8_t)v];
				else
					[e copyFromBuffer:in sourceOffset:0 toBuffer:in destinationOffset:(kWords * 2) + (at & 0xffff) * 16 size:1 << 20];
				[e endEncoding], [cb commit], [cb waitUntilCompleted];
				break;
			}
			case 7: {   // a texture read back into it
				MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:1024 height:1024 mipmapped:NO];
				d.storageMode = MTLStorageModeManaged;
				id<MTLTexture> t = [dev newTextureWithDescriptor:d];
				[t replaceRegion:MTLRegionMake2D(0, 0, 1024, 256) mipmapLevel:0 withBytes:file bytesPerRow:4096];
				[t getBytes:(char *)cpu + (at & 0xffff) * 16 bytesPerRow:4096 fromRegion:MTLRegionMake2D(0, 0, 1024, 256) mipmapLevel:0];
				break;
			}
			case 8: {   // through a second buffer over the same memory
				id<MTLBuffer> same = [dev newBufferWithBytesNoCopy:cpu length:kWords * 4 options:0 deallocator:nil];
				if (same) {
					id<MTLCommandBuffer> cb = [queue commandBuffer];
					encodePut(cb, same, at, v, NO, nil);
					[cb commit], [cb waitUntilCompleted];
				}
				break;
			}
			case 9: fcntl(fd, F_NOCACHE, 1); pread(fd, (char *)cpu + ((at * 2) & ~4095u), 1 << 20, 0); break;
			}
			const uint32_t before = sum(in);   // (the card's answer first: the CPU's sum touches every page)
			want = cpuTotal(in);
			checks++;
			if (before != want)
				wrong++, printf("round %d, way %d: %u, not %u\n", round, round % 10, before, want);
		}
		unlink(path);
		NSDate *t = [NSDate date];
		for (int i = 0; i < 300; i++) @autoreleasepool { sum(in); }
		printf("%d of %d wrong; %.0f us a read of %u MiB\n", wrong, checks, -t.timeIntervalSinceNow / 300 * 1e6, kWords >> 18);
	}
	return wrong != 0;
}
