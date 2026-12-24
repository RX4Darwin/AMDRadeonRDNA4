// placement-heap-probe: buffers put at offsets of a placement heap. Those that overlap must be the same memory, written through one and read
// through another by the CPU, kernels and blits, in shared and private heaps, one over 256 MiB (made of pieces) too; they stay valid
// whichever of heap and buffer is let go first; what is not in the heap, misaligned or of another storage mode gets nil. A texture at an
// offset must be refused or be in the heap. Takes up to about 1.3 GB of memory. Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/placement-heap-probe.m -o placement-heap-probe
#import <Metal/Metal.h>
#include <stdio.h>
#include <stdlib.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"kernel void mark(device uint *o [[buffer(0)]], constant uint &seed [[buffer(1)]], uint i [[thread_position_in_grid]]) { o[i] = seed + i * 7; }\n"
"kernel void move(device const uint *s [[buffer(0)]], device uint *o [[buffer(1)]], uint i [[thread_position_in_grid]]) { o[i] = s[i]; }\n";

enum : NSUInteger { K = 1024, M = 1024 * 1024 };
static const MTLResourceOptions kShared = MTLResourceStorageModeShared, kPrivate = MTLResourceStorageModePrivate;
static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLComputePipelineState> gMark, gMove;
static int gWrong, gCases;

static void check(BOOL ok, NSString *what)
{
	gCases++, gWrong += !ok;
	printf("%s %s\n", ok ? "ok   " : "WRONG", what.UTF8String);
}

static id<MTLHeap> heapOf(MTLHeapType type, MTLResourceOptions options, NSUInteger size)
{
	MTLHeapDescriptor *d = [MTLHeapDescriptor new];
	d.type = type, d.size = size, d.storageMode = options == kPrivate ? MTLStorageModePrivate : MTLStorageModeShared;
	return [gDevice newHeapWithDescriptor:d];
}

// Commits and waits, at most 10 s: a card that does not answer ends the probe, with nothing sent after it
static BOOL finish(id<MTLCommandBuffer> cb)
{
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[cb addCompletedHandler:^(id<MTLCommandBuffer> b) { dispatch_semaphore_signal(done); }];
	[cb commit];
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC))) {
		printf("a command buffer did not complete in 10 s\n%d of %d cases wrong\n", gWrong + 1, gCases + 1);
		exit(1);
	}
	if (cb.status == MTLCommandBufferStatusCompleted)
		return YES;
	printf("a command buffer failed: %s\n", cb.error.localizedDescription.UTF8String);
	return NO;
}

static void mark(id<MTLComputeCommandEncoder> e, id<MTLBuffer> o, uint32_t seed)
{
	[e setComputePipelineState:gMark];
	[e setBuffer:o offset:0 atIndex:0];
	[e setBytes:&seed length:4 atIndex:1];
	[e dispatchThreads:MTLSizeMake(o.length / 4, 1, 1) threadsPerThreadgroup:MTLSizeMake(64, 1, 1)];
}

static void move(id<MTLComputeCommandEncoder> e, id<MTLBuffer> s, NSUInteger at, id<MTLBuffer> o)
{
	[e setComputePipelineState:gMove];
	[e setBuffer:s offset:at atIndex:0];
	[e setBuffer:o offset:0 atIndex:1];
	[e dispatchThreads:MTLSizeMake(MIN(s.length - at, o.length) / 4, 1, 1) threadsPerThreadgroup:MTLSizeMake(64, 1, 1)];
}

// `words` from the first-th word of what mark wrote
static BOOL holds(const void *at, NSUInteger words, uint32_t seed, NSUInteger first)
{
	const uint32_t *p = at;
	for (NSUInteger i = 0; i < words; i++)
		if (p[i] != seed + (uint32_t)(first + i) * 7)
			return NO;
	return YES;
}

static void fill(void *at, NSUInteger words, uint32_t seed)
{
	uint32_t *p = at;
	for (NSUInteger i = 0; i < words; i++)
		p[i] = seed + (uint32_t)i * 7;
}

static void placed(MTLResourceOptions options, NSString *name)
{
	const MTLSizeAndAlign sa = [gDevice heapBufferSizeAndAlignWithLength:10000 options:options];
	check(sa.size >= 10000 && sa.align && !(sa.align & (sa.align - 1)) && !(sa.size % sa.align),
	      [NSString stringWithFormat:@"%@: 10000 bytes take %lu, aligned to %lu", name, sa.size, sa.align]);
	const NSUInteger size = 16 * M;
	id<MTLHeap> heap = heapOf(MTLHeapTypePlacement, options, size);
	check(heap && heap.type == MTLHeapTypePlacement && heap.size >= size, [name stringByAppendingString:@": a placement heap"]);
	id<MTLBuffer> all = [heap newBufferWithLength:size options:options offset:0];
	const NSUInteger offsets[] = { 0, sa.align, 64 * K, 5 * M + 3 * sa.align, size - 64 * K };
	BOOL good = all != nil;
	for (int i = 0; i < 5; i++) {
		id<MTLBuffer> b = [heap newBufferWithLength:60000 options:options offset:offsets[i]];
		good &= b && b.length == 60000 && b.heap == heap && b.heapOffset == offsets[i] && b.gpuAddress == all.gpuAddress + offsets[i] &&
		        b.storageMode == heap.storageMode && (options == kPrivate || b.contents == (uint8_t *)all.contents + offsets[i]);
	}
	check(good, [name stringByAppendingString:@": heap, offset and address of buffers at five offsets"]);
	check(all && heap.usedSize == size, [NSString stringWithFormat:@"%@: %lu of %lu bytes used", name, heap.usedSize, size]);
}

// Written through one buffer, read through another that overlaps it
static void aliased(MTLResourceOptions options, NSString *name, NSUInteger size, NSUInteger at)
{
	const NSUInteger length = 4 * M, into = 1 * M;   // b starts 1 MiB into a
	id<MTLHeap> heap = heapOf(MTLHeapTypePlacement, options, size);
	id<MTLBuffer> a = [heap newBufferWithLength:length options:options offset:at];
	id<MTLBuffer> b = [heap newBufferWithLength:length options:options offset:at + into];
	id<MTLBuffer> out = [gDevice newBufferWithLength:length options:kShared], in = [gDevice newBufferWithLength:length options:kShared];
	if (!a || !b || !out || !in) {
		check(NO, [NSString stringWithFormat:@"%@: buffers at %lu of %lu MiB", name, at / M, size / M]);
		return;
	}
	const NSUInteger shared = (length - into) / 4, first = into / 4;   // words
	if (options == kShared) {
		fill(a.contents, length / 4, 11);
		BOOL ok = holds(b.contents, shared, 11, first);
		fill(b.contents, length / 4, 12);
		ok &= holds((uint32_t *)a.contents + first, shared, 12, 0) && holds(a.contents, first, 11, 0);
		check(ok, [name stringByAppendingString:@": the CPU through both"]);
	}
	// kernels, each reading what the one before wrote through the other buffer, in one encoder and then in two
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	mark(e, a, 1000);
	move(e, b, 0, out);
	[e endEncoding];
	BOOL ok = finish(cb) && holds(out.contents, shared, 1000, first);
	if (options == kShared)
		ok &= holds(b.contents, shared, 1000, first);
	check(ok, [name stringByAppendingString:@": a kernel writes one, a kernel reads the other"]);
	cb = [gQueue commandBuffer];
	e = [cb computeCommandEncoder];
	mark(e, b, 2000);
	[e endEncoding];
	e = [cb computeCommandEncoder];
	move(e, a, into, out);
	[e endEncoding];
	check(finish(cb) && holds(out.contents, shared, 2000, 0), [name stringByAppendingString:@": the same the other way, two encoders"]);
	// blits
	fill(in.contents, length / 4, 3000);
	cb = [gQueue commandBuffer];
	id<MTLBlitCommandEncoder> t = [cb blitCommandEncoder];
	[t fillBuffer:b range:NSMakeRange(0, length) value:0x5a];
	[t copyFromBuffer:in sourceOffset:0 toBuffer:a destinationOffset:0 size:2 * M];   // over b's first MiB
	[t copyFromBuffer:b sourceOffset:0 toBuffer:out destinationOffset:0 size:length];
	[t endEncoding];
	ok = finish(cb) && holds(out.contents, first, 3000, first);
	for (NSUInteger i = first; i < length / 4; i++)
		ok &= ((uint32_t *)out.contents)[i] == 0x5a5a5a5a;
	check(ok, [name stringByAppendingString:@": a fill of one, a copy into the other, read back through the first"]);
	// One buffer read by kernel after kernel, written through the other between them: no copy or cache may keep the old
	ok = YES;
	for (uint32_t r = 0; r < 12 && ok; r++) {
		const uint32_t seed = 5000 + r;
		cb = [gQueue commandBuffer];
		if (options == kShared && r % 2) {
			fill(a.contents, length / 4, seed);
		} else if (r % 4 == 0) {
			fill(in.contents, length / 4, seed);
			t = [cb blitCommandEncoder];
			[t copyFromBuffer:in sourceOffset:0 toBuffer:a destinationOffset:0 size:length];
			[t endEncoding];
		} else {
			e = [cb computeCommandEncoder];
			mark(e, a, seed);
			[e endEncoding];
		}
		e = [cb computeCommandEncoder];
		move(e, b, 0, out);
		[e endEncoding];
		ok = finish(cb) && holds(out.contents, shared, seed, first);
	}
	check(ok, [name stringByAppendingString:@": read twelve times, written through the other between"]);
	// Given up as aliasable, the memory and what else is placed there stay
	[a makeAliasable];
	id<MTLBuffer> c = [heap newBufferWithLength:length options:options offset:at];
	cb = [gQueue commandBuffer];
	e = [cb computeCommandEncoder];
	mark(e, c, 7000);
	move(e, b, 0, out);
	[e endEncoding];
	check(finish(cb) && a.isAliasable && !b.isAliasable && holds(out.contents, shared, 7000, first),
	      [name stringByAppendingString:@": one made aliasable, a third in its place"]);
}

static void releases(MTLResourceOptions options, NSString *name)
{
	const NSUInteger length = 2 * M;
	id<MTLBuffer> out = [gDevice newBufferWithLength:length options:kShared], b = nil;
	id<MTLCommandBuffer> cb;
	id<MTLComputeCommandEncoder> e;
	@autoreleasepool {
		id<MTLHeap> heap = heapOf(MTLHeapTypePlacement, options, 8 * M);
		b = [heap newBufferWithLength:length options:options offset:M];
	}
	if (!b) {
		check(NO, [name stringByAppendingString:@": let go"]);
		return;
	}
	@autoreleasepool {   // other memory of the size, which would come from the heap's had it gone
		id<MTLBuffer> other = [gDevice newBufferWithLength:8 * M options:options];
		cb = [gQueue commandBuffer];
		e = [cb computeCommandEncoder];
		mark(e, b, 21), mark(e, other, 22), move(e, b, 0, out);
		[e endEncoding];
		check(finish(cb) && holds(out.contents, length / 4, 21, 0) && b.heap.size >= 8 * M, [name stringByAppendingString:@": the heap let go before its buffer"]);
	}
	id<MTLHeap> heap = b.heap;
	b = nil;
	cb = nil, e = nil;
	b = [heap newBufferWithLength:length options:options offset:M];
	memset(out.contents, 0, length);
	cb = [gQueue commandBuffer];
	e = [cb computeCommandEncoder];
	if (b)
		move(e, b, 0, out);
	[e endEncoding];
	check(b && finish(cb) && holds(out.contents, length / 4, 21, 0), [name stringByAppendingString:@": the buffer let go, its memory still the heap's"]);
	// both let go once encoded: the command buffer keeps them
	memset(out.contents, 0, length);
	@autoreleasepool {
		cb = [gQueue commandBuffer];
		e = [cb computeCommandEncoder];
		mark(e, b, 23), move(e, b, 0, out);
		[e endEncoding];
		e = nil, b = nil, heap = nil;
	}
	check(finish(cb) && holds(out.contents, length / 4, 23, 0), [name stringByAppendingString:@": both let go before the work ran"]);
}

static void refused(void)
{
	const NSUInteger size = 1 * M;
	id<MTLHeap> heap = heapOf(MTLHeapTypePlacement, kShared, size), automatic = heapOf(MTLHeapTypeAutomatic, kShared, size);
	const struct { NSUInteger length, offset; } bad[] = { { 4096, size }, { 4096, size + 4096 }, { size, 4096 }, { size + 4096, 0 }, { 4096, 256 },
		                                                  { 4096, 1 }, { NSUIntegerMax - 4095, 8192 }, { 8192, NSUIntegerMax - 4095 }, { 0, 0 } };
	int taken = 0;
	for (int i = 0; i < 9; i++)
		taken += [heap newBufferWithLength:bad[i].length options:kShared offset:bad[i].offset] != nil;
	check(heap && !taken, [NSString stringWithFormat:@"past the heap, misaligned or empty: %d of 9 not refused", taken]);
	check(![heap newBufferWithLength:4096 options:kPrivate offset:0], @"a private buffer in a shared heap refused");
	check([heap newBufferWithLength:4096 options:kShared offset:size - 4096] != nil, @"the heap's last page taken");
	id<MTLBuffer> b = [automatic newBufferWithLength:4096 options:kShared];
	check(automatic.type == MTLHeapTypeAutomatic && b && ![automatic newBufferWithLength:4096 options:kShared offset:0],
	      @"an automatic heap: buffers, none at an offset");
}

static void textures(void)
{
	MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:64 height:64 mipmapped:NO];
	d.storageMode = MTLStorageModeShared, d.usage = MTLTextureUsageShaderRead;
	id<MTLHeap> heap = heapOf(MTLHeapTypePlacement, kShared, M);
	id<MTLTexture> t = [heap newTextureWithDescriptor:d offset:64 * K];
	check(heap.type == MTLHeapTypePlacement && (!t || (t.heap == heap && t.heapOffset == 64 * K)),
	      t ? @"a texture at an offset is in the heap" : @"a texture at an offset refused");
	// a buffer's texture is that memory
	id<MTLBuffer> b = [heap newBufferWithLength:64 * K options:kShared offset:128 * K], all = [heap newBufferWithLength:M options:kShared offset:0];
	t = [b newTextureWithDescriptor:d offset:4 * K bytesPerRow:256];
	uint32_t pixels[64 * 64];
	fill(pixels, 64 * 64, 31);
	[t replaceRegion:MTLRegionMake2D(0, 0, 64, 64) mipmapLevel:0 withBytes:pixels bytesPerRow:256];
	check(t && all && holds((uint8_t *)all.contents + 132 * K, 64 * 64, 31, 0), @"a texture of a placed buffer, read through another");
}

int main(void)
{
	setvbuf(stdout, NULL, _IOLBF, 0);
	@autoreleasepool {
		NSError *error = nil;
		gDevice = MTLCreateSystemDefaultDevice();
		gQueue = [gDevice newCommandQueue];
		id<MTLLibrary> library = [gDevice newLibraryWithSource:kSource options:nil error:&error];
		if (library) {
			gMark = [gDevice newComputePipelineStateWithFunction:[library newFunctionWithName:@"mark"] error:&error];
			gMove = [gDevice newComputePipelineStateWithFunction:[library newFunctionWithName:@"move"] error:&error];
		}
		if (!gMark || !gMove) {
			printf("no kernels: %s\n", error.localizedDescription.UTF8String);
			return 1;
		}
		@autoreleasepool { refused(); }
		@autoreleasepool { placed(kShared, @"shared"); }
		@autoreleasepool { placed(kPrivate, @"private"); }
		@autoreleasepool { textures(); }
		@autoreleasepool { aliased(kShared, @"shared", 16 * M, 3 * M); }
		@autoreleasepool { aliased(kPrivate, @"private", 16 * M, 3 * M); }
		@autoreleasepool { releases(kShared, @"shared"); }
		@autoreleasepool { releases(kPrivate, @"private"); }
		// 600 MiB: the driver's pieces of the Mac's memory are 200 MiB; both buffers lie across the first's end, then at the heap's end
		@autoreleasepool { aliased(kShared, @"shared, 600 MiB", 600 * M, 197 * M); }
		@autoreleasepool { aliased(kShared, @"shared, 600 MiB, its end", 600 * M, 595 * M); }
		@autoreleasepool { aliased(kPrivate, @"private, 600 MiB", 600 * M, 254 * M); }
		printf("%d of %d cases wrong\n", gWrong, gCases);
		return gWrong != 0;
	}
}
