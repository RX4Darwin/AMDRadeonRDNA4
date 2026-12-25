// residency-set-probe: MTLResidencySet (macOS 15): what a set says of itself before and after commit, what it keeps alive and until when, and
// kernels and draws that reach their buffers and textures through an argument buffer, with nothing but a set of the queue or the command
// buffer naming them, against the CPU. Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation -framework IOSurface test/residency-set-probe.m -o residency-set-probe
//   ./residency-set-probe [first [last]]   (all of them without; the first ones put nothing on the card)
#import <Foundation/Foundation.h>
#import <IOSurface/IOSurface.h>
#import <Metal/Metal.h>
#include <time.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"struct Args { device const uint *in; device uint *out; };\n"
"kernel void copy(constant Args &a [[buffer(0)]], uint i [[thread_position_in_grid]]) { a.out[i] = a.in[i] * 3 + i; }\n"
"struct Reads { texture2d<uint, access::read> from; device uint *out; };\n"
"kernel void readTexture(constant Reads &a [[buffer(0)]], uint2 at [[thread_position_in_grid]]) { a.out[at.y * 32 + at.x] = a.from.read(at).x; }\n"
"kernel void readPixels(constant Reads &a [[buffer(0)]], uint2 at [[thread_position_in_grid]]) { a.out[at.y * 80 + at.x] = a.from.read(at).x; }\n"
"struct Writes { texture2d<uint, access::write> to; };\n"
"kernel void writePixels(constant Writes &a [[buffer(0)]], uint2 at [[thread_position_in_grid]]) { a.to.write(uint4(at.x * 7 + at.y * 100 + 1), at); }\n"
"vertex float4 full(uint v [[vertex_id]]) { return float4(float2(v & 1, v >> 1) * 4 - 1, 0, 1); }\n"
"struct Tones { device const float4 *tones; };\n"
"fragment float4 tone(float4 p [[position]], constant Tones &a [[buffer(0)]]) { return a.tones[(uint(p.x) + uint(p.y)) & 3]; }\n";

enum { kCount = 4096, kBytes = kCount * 4, kWide = 80, kHigh = 24 };
static id<MTLDevice> gDevice;
static id<MTLLibrary> gLibrary;
static id<MTLComputePipelineState> gCopy;
static int gFirst = 1, gLast = 1 << 30, gCase, gRan, gWrong;

static BOOL next(void) { gCase++; return gCase >= gFirst && gCase <= gLast; }
static void result(NSString *name, NSString *why) {   // why: nil when it is right
	gRan++, gWrong += why != nil;
	printf("%2d %-54s %s%s\n", gCase, name.UTF8String, why ? "FAIL  " : "ok", why ? why.UTF8String : "");
}
static NSString *check(BOOL right, NSString *why) { return right ? nil : why; }
static id<MTLBuffer> buffer(NSUInteger bytes) { return [gDevice newBufferWithLength:bytes options:MTLResourceStorageModeShared]; }
static id<MTLBuffer> filled(uint32_t seed) {
	id<MTLBuffer> b = buffer(kBytes);
	for (uint32_t i = 0; i < kCount; i++)
		((uint32_t *)b.contents)[i] = seed + i * 17;
	return b;
}
static NSString *finish(id<MTLCommandBuffer> cb) {   // cb: committed
	const time_t start = time(NULL);
	while (cb.status < MTLCommandBufferStatusCompleted) {
		if (time(NULL) - start > 10) {
			printf("a command buffer did not finish within 10 s: stopped\n");
			exit(1);
		}
		usleep(200);
	}
	[cb waitUntilCompleted];
	return cb.status == MTLCommandBufferStatusCompleted ? nil : cb.error.localizedDescription ?: @"the command buffer failed";
}
static id<MTLComputePipelineState> pipeline(NSString *name) { return [gDevice newComputePipelineStateWithFunction:[gLibrary newFunctionWithName:name] error:nil]; }
// a dispatch whose only bound buffer is the argument buffer (its two words: addresses or handles)
static void dispatch(id<MTLCommandBuffer> cb, id<MTLComputePipelineState> p, uint64_t first, uint64_t second, MTLSize grid) {
	const uint64_t args[2] = { first, second };
	id<MTLBuffer> table = [gDevice newBufferWithBytes:args length:sizeof args options:MTLResourceStorageModeShared];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	[e setComputePipelineState:p];
	[e setBuffer:table offset:0 atIndex:0];
	[e dispatchThreads:grid threadsPerThreadgroup:MTLSizeMake(8, grid.height > 1 ? 8 : 1, 1)];
	[e endEncoding];
}
static NSString *copied(id<MTLBuffer> out, uint32_t seed) {
	const uint32_t *got = out.contents;
	for (uint32_t i = 0; i < kCount; i++)
		if (got[i] != (seed + i * 17) * 3 + i)
			return [NSString stringWithFormat:@"%u is %u, not %u", i, got[i], (seed + i * 17) * 3 + i];
	return nil;
}
static NSString *state(id<MTLResidencySet> s, NSUInteger count, uint64_t least, uint64_t most) API_AVAILABLE(macos(15.0));
static NSString *state(id<MTLResidencySet> s, NSUInteger count, uint64_t least, uint64_t most) {
	if (s.allocationCount != count || s.allAllocations.count != count)
		return [NSString stringWithFormat:@"%lu allocations, %lu listed, not %lu", (unsigned long)s.allocationCount, (unsigned long)s.allAllocations.count, (unsigned long)count];
	return check(s.allocatedSize >= least && s.allocatedSize <= most, [NSString stringWithFormat:@"%llu bytes, not %llu to %llu", s.allocatedSize, least, most]);
}
static id<MTLResidencySet> newSet(void) API_AVAILABLE(macos(15.0));
static id<MTLResidencySet> newSet(void) {
	MTLResidencySetDescriptor *d = [MTLResidencySetDescriptor new];
	d.label = @"probe", d.initialCapacity = 4;
	return [gDevice newResidencySetWithDescriptor:d error:nil];
}

static void bookkeeping(void) API_AVAILABLE(macos(15.0));
static void bookkeeping(void) {
	const uint64_t slack = 65536;   // what an allocation may take beyond its length
	id<MTLBuffer> a = buffer(100000), b = buffer(300000);
	id<MTLResidencySet> s = newSet();
	if (next())
		result(@"a new set: label, device, nothing in it", check(s && [s.label isEqualToString:@"probe"] && s.device == gDevice, @"no set, or another label or device") ?: state(s, 0, 0, 0));
	[s addAllocation:a];
	if (next())
		result(@"added, not committed: counted, no size", check([s containsAllocation:a] && ![s containsAllocation:b], @"contains another") ?: state(s, 1, 0, 0));
	[s commit];
	if (next())
		result(@"committed: its size", state(s, 1, 100000, 100000 + slack));
	[s addAllocation:a], [s addAllocation:a], [s commit];
	if (next())
		result(@"added again: once", state(s, 1, 100000, 100000 + slack));
	const id<MTLAllocation> both[2] = { a, b };
	[s addAllocations:both count:2], [s commit];
	if (next())
		result(@"two at once", state(s, 2, 400000, 400000 + 2 * slack) ?: check([[NSSet setWithArray:s.allAllocations] isEqualToSet:[NSSet setWithObjects:a, b, nil]], @"lists others"));
	[s removeAllocation:a];
	if (next())
		result(@"removed, not committed: gone, the size as before", check(![s containsAllocation:a], @"still in it") ?: state(s, 1, 400000, 400000 + 2 * slack));
	[s commit];
	if (next())
		result(@"committed: the size without it", state(s, 1, 300000, 300000 + slack));
	[s removeAllocation:b], [s addAllocation:b], [s addAllocation:a], [s removeAllocation:a], [s commit];
	if (next())
		result(@"removed and added, added and removed", state(s, 1, 300000, 300000 + slack));
	[s removeAllocation:a];
	if (next())
		result(@"removing what is not in it", state(s, 1, 300000, 300000 + slack));
	[s addAllocation:a], [s removeAllAllocations];
	if (next())
		result(@"all removed, not committed", state(s, 0, 300000, 300000 + slack));
	[s commit];
	if (next())
		result(@"committed: empty", state(s, 0, 0, 0));
	if (next()) {
		id<MTLResidencySet> t = newSet();
		[t requestResidency], [t endResidency], [t addAllocations:both count:2], [t requestResidency], [t commit];
		[t requestResidency], [t requestResidency], [t endResidency], [t endResidency];
		result(@"residency requested and ended, in any order", state(t, 2, 400000, 400000 + 2 * slack));
	}
	if (next()) {
		MTLHeapDescriptor *d = [MTLHeapDescriptor new];
		d.size = 1 << 20, d.storageMode = MTLStorageModeShared;
		id<MTLHeap> heap = [gDevice newHeapWithDescriptor:d];
		id<MTLBuffer> in = [heap newBufferWithLength:4096 options:MTLResourceStorageModeShared];
		id<MTLResidencySet> t = newSet();
		[t addAllocation:heap], [t commit];
		result(@"a heap: one allocation of its size", check(in && [t containsAllocation:heap] && ![t containsAllocation:in], @"its buffer is in it, or it is not") ?: state(t, 1, 1 << 20, (1 << 20) + slack));
	}
	if (next()) {
		MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:256 height:256 mipmapped:NO];
		d.storageMode = MTLStorageModePrivate;
		id<MTLTexture> texture = [gDevice newTextureWithDescriptor:d];
		id<MTLResidencySet> t = newSet();
		[t addAllocation:texture], [t commit];
		result(@"a texture", state(t, 1, 256 * 256 * 4, 256 * 256 * 4 * 2));
	}
	if (next()) {
		id<MTLResidencySet> t = newSet();
		id<MTLBuffer> __weak kept, dropped;
		BOOL held, out;
		@autoreleasepool {
			id<MTLBuffer> x = buffer(8192), y = buffer(8192);
			kept = x, dropped = y;
			[t addAllocation:x], [t commit], [t addAllocation:y], [t removeAllocation:y];
		}
		out = dropped == nil;
		@autoreleasepool { held = kept != nil; [t removeAllocation:kept]; }
		const BOOL still = kept != nil;
		@autoreleasepool { [t commit]; }
		result(@"keeps what is in it until the commit after", check(held && still && out && !kept, [NSString stringWithFormat:@"kept %d, after remove %d, after commit %d; never committed %d",
		       held, still, kept != nil, !out]));
	}
	if (next()) {
		id<MTLCommandQueue> q = [gDevice newCommandQueue];
		id<MTLResidencySet> t = newSet(), u = newSet(), never = newSet(), __weak gone;
		const id<MTLResidencySet> sets[2] = { t, u };
		[q addResidencySet:t], [q addResidencySets:sets count:2], [q removeResidencySet:never], [q removeResidencySets:sets count:2], [q removeResidencySet:t];
		@autoreleasepool { id<MTLResidencySet> v = newSet(); gone = v; [q addResidencySet:v]; }
		const BOOL held = gone != nil;
		@autoreleasepool { [q removeResidencySet:gone]; }
		result(@"a queue keeps its sets until they are removed", check(held && !gone, held ? @"kept after it was removed" : @"not kept"));
	}
	if (next()) {   // (a command buffer that is never committed)
		id<MTLCommandQueue> q = [gDevice newCommandQueue];
		id<MTLResidencySet> t = newSet(), u = newSet();
		const id<MTLResidencySet> sets[2] = { t, u };
		@autoreleasepool { id<MTLCommandBuffer> cb = [q commandBuffer]; [cb useResidencySet:t], [cb useResidencySets:sets count:2]; }
		result(@"a command buffer with sets, never committed", nil);
	}
	if (next()) {   // as MLX does it: a commit an allocation
		id<MTLResidencySet> t = newSet();
		NSMutableArray *all = [NSMutableArray array];
		for (int i = 0; i < 2000; i++)
			[all addObject:buffer(256)];
		const uint64_t start = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
		for (id<MTLBuffer> x in all)
			[t addAllocation:x], [t commit];
		const double ms = (clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - start) / 1e6;
		result(@"2000 allocations, a commit each, within 1 s", state(t, 2000, 2000 * 256, UINT64_MAX) ?: check(ms < 1000, [NSString stringWithFormat:@"%.0f ms", ms]));
	}
	if (next()) {
		id<MTLResidencySet> t = newSet();
		NSMutableArray *all = [NSMutableArray array];
		for (int i = 0; i < 400; i++)
			[all addObject:buffer(256)];
		dispatch_apply(400, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^(size_t i) {
			[t addAllocation:all[i]], [t commit];
			if (i & 1)
				[t removeAllocation:all[i]], [t commit];
		});
		result(@"from several threads", state(t, 200, 200 * 256, 200 * (256 + slack)));
	}
}

static void onTheCard(void) API_AVAILABLE(macos(15.0));
static void onTheCard(void) {
	id<MTLCommandQueue> q = [gDevice newCommandQueue];
	const MTLSize line = MTLSizeMake(kCount, 1, 1);
	for (int k = 0; k < 2; k++)   // the inputs released by the app before the commit
		if (next()) {
			id<MTLBuffer> out = buffer(kBytes);
			id<MTLResidencySet> s = newSet();
			id<MTLCommandBuffer> cb = [q commandBuffer];
			if (k)
				[cb useResidencySet:s];
			else
				[q addResidencySet:s];
			@autoreleasepool {
				id<MTLBuffer> in = filled(100 + k);
				const id<MTLAllocation> both[2] = { in, out };
				[s addAllocations:both count:2], [s commit];
				dispatch(cb, gCopy, in.gpuAddress, out.gpuAddress, line);
			}
			[cb commit];
			NSString *why = finish(cb) ?: copied(out, 100 + k);
			[q removeResidencySet:s];
			result(k ? @"buffers only a command buffer's set holds" : @"buffers only a queue's set holds", why);
		}
	if (next()) {
		MTLHeapDescriptor *d = [MTLHeapDescriptor new];
		d.size = 1 << 20, d.storageMode = MTLStorageModeShared;
		id<MTLHeap> heap = [gDevice newHeapWithDescriptor:d];
		id<MTLBuffer> in = [heap newBufferWithLength:kBytes options:MTLResourceStorageModeShared], out = [heap newBufferWithLength:kBytes options:MTLResourceStorageModeShared];
		memcpy(in.contents, filled(7).contents, kBytes);
		id<MTLResidencySet> s = newSet();
		[s addAllocation:heap], [s commit];
		id<MTLCommandBuffer> cb = [q commandBuffer];
		[cb useResidencySet:s];
		dispatch(cb, gCopy, in.gpuAddress, out.gpuAddress, line);
		[cb commit];
		result(@"buffers of a heap in the set", finish(cb) ?: copied(out, 7));
	}
	if (next()) {
		id<MTLBuffer> out = buffer(32 * 32 * 4);
		id<MTLResidencySet> s = newSet();
		id<MTLCommandBuffer> cb = [q commandBuffer];
		[cb useResidencySet:s];
		@autoreleasepool {
			MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR32Uint width:32 height:32 mipmapped:NO];
			d.storageMode = MTLStorageModeShared, d.usage = MTLTextureUsageShaderRead;
			id<MTLTexture> t = [gDevice newTextureWithDescriptor:d];
			uint32_t texels[32 * 32];
			for (int i = 0; i < 32 * 32; i++)
				texels[i] = i * 31 + 5;
			[t replaceRegion:MTLRegionMake2D(0, 0, 32, 32) mipmapLevel:0 withBytes:texels bytesPerRow:128];
			const id<MTLAllocation> both[2] = { t, out };
			[s addAllocations:both count:2], [s commit];
			dispatch(cb, pipeline(@"readTexture"), t.gpuResourceID._impl, out.gpuAddress, MTLSizeMake(32, 32, 1));
		}
		[cb commit];
		NSString *why = finish(cb);
		for (uint32_t i = 0; i < 32 * 32 && !why; i++)
			why = check(((uint32_t *)out.contents)[i] == i * 31 + 5, [NSString stringWithFormat:@"%u is %u, not %u", i, ((uint32_t *)out.contents)[i], i * 31 + 5]);
		result(@"a texture only the set holds", why);
	}
	if (next()) {   // twice: the second write must reach the CPU too
		id<MTLBuffer> out = [gDevice newBufferWithLength:kBytes options:MTLResourceStorageModeManaged];
		id<MTLResidencySet> s = newSet();
		[s addAllocation:out], [q addResidencySet:s];
		NSString *why = nil;
		for (uint32_t k = 0; k < 2 && !why; k++) {
			id<MTLBuffer> in = filled(1000 + k);
			[s addAllocation:in], [s commit];
			id<MTLCommandBuffer> cb = [q commandBuffer];
			dispatch(cb, gCopy, in.gpuAddress, out.gpuAddress, line);
			id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
			[b synchronizeResource:out];
			[b endEncoding];
			[cb commit];
			why = finish(cb) ?: copied(out, 1000 + k);
		}
		[q removeResidencySet:s];
		result(@"a managed buffer written, then synchronized", why);
	}
	// an IOSurface with rows of 320 bytes, no multiple of what the card walks
	IOSurfaceRef surface = IOSurfaceCreate((__bridge CFDictionaryRef)@{ (id)kIOSurfaceWidth : @(kWide), (id)kIOSurfaceHeight : @(kHigh), (id)kIOSurfaceBytesPerElement : @4,
		(id)kIOSurfaceBytesPerRow : @(kWide * 4), (id)kIOSurfacePixelFormat : @((uint32_t)'BGRA') });
	MTLTextureDescriptor *sd = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR32Uint width:kWide height:kHigh mipmapped:NO];
	sd.usage = MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite;
	id<MTLTexture> pixels = surface ? [gDevice newTextureWithDescriptor:sd iosurface:surface plane:0] : nil;
	const size_t row = surface ? IOSurfaceGetBytesPerRow(surface) : 0;
	id<MTLResidencySet> surfaces = newSet();
	if (pixels)
		[surfaces addAllocation:pixels];
	[surfaces commit];
	if (next()) {   // twice: the CPU changes the surface in between
		NSString *why = check(pixels != nil, @"no texture of an IOSurface");
		id<MTLBuffer> out = buffer(kWide * kHigh * 4);
		for (uint32_t k = 0; k < 2 && !why; k++) {
			IOSurfaceLock(surface, 0, NULL);
			for (uint32_t i = 0; i < kWide * kHigh; i++)
				((uint32_t *)((uint8_t *)IOSurfaceGetBaseAddress(surface) + i / kWide * row))[i % kWide] = i * 13 + k;
			IOSurfaceUnlock(surface, 0, NULL);
			id<MTLCommandBuffer> cb = [q commandBuffer];
			[cb useResidencySet:surfaces];
			dispatch(cb, pipeline(@"readPixels"), pixels.gpuResourceID._impl, out.gpuAddress, MTLSizeMake(kWide, kHigh, 1));
			[cb commit];
			why = finish(cb);
			for (uint32_t i = 0; i < kWide * kHigh && !why; i++)
				why = check(((uint32_t *)out.contents)[i] == i * 13 + k, [NSString stringWithFormat:@"pass %u: %u is %u, not %u", k, i, ((uint32_t *)out.contents)[i], i * 13 + k]);
		}
		result(@"an IOSurface's pixels read", why);
	}
	if (next()) {
		NSString *why = check(pixels != nil, @"no texture of an IOSurface");
		if (!why) {
			[q addResidencySet:surfaces];
			id<MTLCommandBuffer> cb = [q commandBuffer];
			dispatch(cb, pipeline(@"writePixels"), pixels.gpuResourceID._impl, 0, MTLSizeMake(kWide, kHigh, 1));
			[cb commit];
			why = finish(cb);
			[q removeResidencySet:surfaces];
			IOSurfaceLock(surface, kIOSurfaceLockReadOnly, NULL);
			for (uint32_t y = 0; y < kHigh && !why; y++)
				for (uint32_t x = 0; x < kWide && !why; x++) {
					const uint32_t got = ((const uint32_t *)((const uint8_t *)IOSurfaceGetBaseAddress(surface) + y * row))[x];
					why = check(got == x * 7 + y * 100 + 1, [NSString stringWithFormat:@"%u, %u is %u, not %u", x, y, got, x * 7 + y * 100 + 1]);
				}
			IOSurfaceUnlock(surface, kIOSurfaceLockReadOnly, NULL);
		}
		result(@"an IOSurface's pixels written", why);
	}
	if (surface)
		CFRelease(surface);
	if (next()) {
		MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
		d.vertexFunction = [gLibrary newFunctionWithName:@"full"], d.fragmentFunction = [gLibrary newFunctionWithName:@"tone"];
		d.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
		NSError *error = nil;
		id<MTLRenderPipelineState> p = [gDevice newRenderPipelineStateWithDescriptor:d error:&error];
		NSString *why = check(p != nil, error.localizedDescription ?: @"no pipeline");
		if (p) {
			MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:64 height:64 mipmapped:NO];
			td.usage = MTLTextureUsageRenderTarget, td.storageMode = MTLStorageModePrivate;
			id<MTLTexture> target = [gDevice newTextureWithDescriptor:td];
			id<MTLBuffer> out = buffer(64 * 64 * 4);
			id<MTLResidencySet> s = newSet();
			id<MTLCommandBuffer> cb = [q commandBuffer];
			@autoreleasepool {
				id<MTLBuffer> tones = buffer(64);
				for (int i = 0; i < 16; i++)
					((float *)tones.contents)[i] = (i * 16 + 3) / 255.0f;
				[s addAllocation:tones], [s commit], [cb useResidencySet:s];
				const uint64_t address = tones.gpuAddress;
				MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
				pass.colorAttachments[0].texture = target, pass.colorAttachments[0].loadAction = MTLLoadActionClear, pass.colorAttachments[0].storeAction = MTLStoreActionStore;
				id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass];
				[e setRenderPipelineState:p];
				[e setFragmentBuffer:[gDevice newBufferWithBytes:&address length:8 options:MTLResourceStorageModeShared] offset:0 atIndex:0];
				[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
				[e endEncoding];
			}
			id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
			[b copyFromTexture:target sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(64, 64, 1) toBuffer:out destinationOffset:0
			    destinationBytesPerRow:256 destinationBytesPerImage:256 * 64];
			[b endEncoding];
			[cb commit];
			why = finish(cb);
			const uint8_t *got = out.contents;
			for (int i = 0; i < 64 * 64 * 4 && !why; i++) {
				const int want = (((i / 4 % 64 + i / 256) & 3) * 4 + i % 4) * 16 + 3;
				why = check(got[i] == want, [NSString stringWithFormat:@"byte %d is %u, not %d", i, got[i], want]);
			}
		}
		result(@"a draw's buffer only the set holds", why);
	}

	// Taken out of the set and released while a committed command buffer that reads it waits for an event: still there when it runs, gone after
	for (int k = 0; k < 3; k++)
		if (next()) {
			id<MTLSharedEvent> event = [gDevice newSharedEvent];
			id<MTLBuffer> out = buffer(kBytes), __weak input;
			id<MTLResidencySet> s;
			@autoreleasepool { s = newSet(); }
			id<MTLCommandBuffer> cb = [q commandBuffer];
			[cb encodeWaitForEvent:event value:1];
			@autoreleasepool {
				id<MTLBuffer> in = filled(500 + k);
				input = in;
				const id<MTLAllocation> both[2] = { in, out };
				[s addAllocations:both count:2], [s commit];
				k ? [q addResidencySet:s] : [cb useResidencySet:s];
				dispatch(cb, gCopy, in.gpuAddress, out.gpuAddress, line);
				[cb commit];
				if (k == 2)
					[q removeResidencySet:s], s = nil;
				else
					[s removeAllocation:in], [s commit];
			}
			if (!input) {   // (not run: it would read memory that may be another's by now)
				printf("%2d released while a committed command buffer reads it: stopped before it runs\n", gCase);
				exit(1);
			}
			event.signaledValue = 1;
			NSString *why = finish(cb) ?: copied(out, 500 + k);
			for (int i = 0; i < 1000 && input; i++)   // (given up just after waitUntilCompleted returns)
				usleep(1000);
			if (s)
				[q removeResidencySet:s];
			result(k == 0 ? @"removed while a command buffer of the set waits" : k == 1 ? @"removed while a command buffer of the queue waits" : @"the set itself released meanwhile",
			       why ?: check(input == nil, @"still kept 1 s after the command buffer completed"));
		}
}

int main(int argc, char **argv) {
	setvbuf(stdout, NULL, _IOLBF, 0);
	if (argc > 1)
		gFirst = gLast = atoi(argv[1]);
	if (argc > 2)
		gLast = atoi(argv[2]);
	@autoreleasepool {
		gDevice = MTLCreateSystemDefaultDevice();
		printf("%s\n", gDevice.name.UTF8String);
		if (@available(macOS 15.0, *)) {
			NSError *error = nil;
			gLibrary = [gDevice newLibraryWithSource:kSource options:nil error:&error];
			gCopy = gLibrary ? pipeline(@"copy") : nil;
			if (!gCopy) {
				printf("no kernel: %s\n", error.localizedDescription.UTF8String);
				return 1;
			}
			bookkeeping();
			onTheCard();
			printf("%d of %d cases wrong\n", gWrong, gRan);
		} else
			printf("no residency sets before macOS 15\n");
	}
	return gWrong != 0;
}
