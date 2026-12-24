// volume-probe: 3D textures with mip levels, texel by texel against values computed here: filled by replaceRegion: and by blits, read back,
// read, sampled and measured by a kernel and a fragment shader, copied to and from buffers, 2D and 3D textures in parts, their levels
// generated, drawn into plane by plane and as a layered pass; generateMipmaps of 2D textures of other formats; BC1 textures viewed as
// RG32Uint and RGBA16Uint. Prints a line a case and "0 of n cases wrong"; exit 1 when one is.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/volume-probe.m -o volume-probe
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <math.h>
#include <stdio.h>
#include <string.h>

static id<MTLDevice> dev;
static id<MTLCommandQueue> queue;
static id<MTLLibrary> lib;
static int cases, wrong;

static void result(BOOL ok, NSString *name, NSString *why)
{
	cases++, wrong += !ok;
	printf("%-4s %s%s%s\n", ok ? "ok" : "FAIL", name.UTF8String, ok ? "" : ": ", ok ? "" : why.UTF8String);
	fflush(stdout);
}

static BOOL run(void (^encode)(id<MTLCommandBuffer>))   // and waited for, at most 5 s
{
	id<MTLCommandBuffer> cb = [queue commandBuffer];
	encode(cb);
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[cb addCompletedHandler:^(id<MTLCommandBuffer> b) { dispatch_semaphore_signal(done); }];
	[cb commit];
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC))) {
		printf("FAIL a command buffer did not complete in 5 s\n");
		exit(2);
	}
	if (cb.status == MTLCommandBufferStatusCompleted && !cb.error)
		return YES;
	printf("     command buffer: status %lu, %s\n", (unsigned long)cb.status, cb.error.description.UTF8String);
	return NO;
}

static NSUInteger side(NSUInteger n, NSUInteger l) { return MAX(n >> l, (NSUInteger)1); }
enum { kRow = 512 };   // bytes a row of what a draw is read back into: 128 pixels
static uint32_t texel(NSUInteger x, NSUInteger y, NSUInteger z, NSUInteger l)
{
	return (uint32_t)((x * 13 + 5) & 255) | (uint32_t)((y * 29 + 3) & 255) << 8 | (uint32_t)((z * 37 + 11) & 255) << 16 | (uint32_t)(l * 40 + 50) << 24;
}
static id<MTLBuffer> buffer(NSUInteger n)
{
	id<MTLBuffer> b = [dev newBufferWithLength:n options:MTLResourceStorageModeShared];
	memset(b.contents, 0, n);
	return b;
}
static MTLTextureDescriptor *describe(MTLTextureType type, MTLPixelFormat f, NSUInteger w, NSUInteger h, NSUInteger d, NSUInteger levels, MTLStorageMode storage,
                                      MTLTextureUsage usage)
{
	MTLTextureDescriptor *t = [MTLTextureDescriptor new];
	t.textureType = type, t.pixelFormat = f, t.width = w, t.height = h, t.depth = d, t.mipmapLevelCount = levels, t.storageMode = storage, t.usage = usage;
	return t;
}

// The region of a level into a buffer: rows and images with room between them
static id<MTLBuffer> fetch(id<MTLTexture> t, NSUInteger level, MTLRegion r, NSUInteger bpp, NSUInteger *bpr, NSUInteger *bpi)
{
	*bpr = r.size.width * bpp + 4 * bpp, *bpi = *bpr * (r.size.height + 1);
	id<MTLBuffer> b = buffer(*bpi * r.size.depth);
	const NSUInteger row = *bpr, image = *bpi;
	const BOOL ok = run(^(id<MTLCommandBuffer> cb) {
		id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
		[e copyFromTexture:t sourceSlice:0 sourceLevel:level sourceOrigin:r.origin sourceSize:r.size toBuffer:b destinationOffset:0
		    destinationBytesPerRow:row destinationBytesPerImage:image];
		[e endEncoding];
	});
	return ok ? b : nil;
}
// RGBA8 texels of a level against `want`
static void compare(NSString *name, id<MTLTexture> t, NSUInteger level, uint32_t (^want)(NSUInteger x, NSUInteger y, NSUInteger z))
{
	const MTLSize s = MTLSizeMake(side(t.width, level), side(t.height, level), side(t.depth, level));
	NSUInteger bpr, bpi;
	id<MTLBuffer> b = fetch(t, level, (MTLRegion){ { 0, 0, 0 }, s }, 4, &bpr, &bpi);
	NSString *why = b ? nil : @"not run";
	for (NSUInteger z = 0; z < s.depth && !why; z++)
		for (NSUInteger y = 0; y < s.height && !why; y++)
			for (NSUInteger x = 0; x < s.width && !why; x++) {
				uint32_t got;
				memcpy(&got, (uint8_t *)b.contents + z * bpi + y * bpr + 4 * x, 4);
				if (got != want(x, y, z))
					why = [NSString stringWithFormat:@"level %lu (%lu, %lu, %lu): %08x, not %08x", level, x, y, z, got, want(x, y, z)];
			}
	result(!why, [NSString stringWithFormat:@"%@, level %lu", name, level], why);
}

static NSData *levelBytes(id<MTLTexture> t, NSUInteger l)
{
	NSMutableData *d = [NSMutableData dataWithLength:4 * side(t.width, l) * side(t.height, l) * side(t.depth, l)];
	uint32_t *p = d.mutableBytes;
	for (NSUInteger z = 0; z < side(t.depth, l); z++)
		for (NSUInteger y = 0; y < side(t.height, l); y++)
			for (NSUInteger x = 0; x < side(t.width, l); x++)
				*p++ = texel(x, y, z, l);
	return d;
}
static BOOL fill(id<MTLTexture> t, BOOL replace)
{
	BOOL ok = YES;
	for (NSUInteger l = 0; l < t.mipmapLevelCount; l++) {
		const NSUInteger w = side(t.width, l), h = side(t.height, l), d = side(t.depth, l);
		NSData *bytes = levelBytes(t, l);
		if (replace) {
			[t replaceRegion:MTLRegionMake3D(0, 0, 0, w, h, d) mipmapLevel:l slice:0 withBytes:bytes.bytes bytesPerRow:4 * w bytesPerImage:4 * w * h];
			continue;
		}
		id<MTLBuffer> b = [dev newBufferWithBytes:bytes.bytes length:bytes.length options:MTLResourceStorageModeShared];
		ok &= run(^(id<MTLCommandBuffer> cb) {
			id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
			[e copyFromBuffer:b sourceOffset:0 sourceBytesPerRow:4 * w sourceBytesPerImage:4 * w * h sourceSize:MTLSizeMake(w, h, d) toTexture:t
			    destinationSlice:0 destinationLevel:l destinationOrigin:MTLOriginMake(0, 0, 0)];
			[e endEncoding];
		});
	}
	return ok;
}

static id<MTLRenderPipelineState> pipeline(NSString *vertex, NSString *fragment, MTLPixelFormat f, NSError **error)
{
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [lib newFunctionWithName:vertex], d.fragmentFunction = [lib newFunctionWithName:fragment];
	d.colorAttachments[0].pixelFormat = f;
	d.inputPrimitiveTopology = MTLPrimitiveTopologyClassTriangle;
	return [dev newRenderPipelineStateWithDescriptor:d error:error];
}

// Every texel of `t` read and sampled by a kernel at each level, and its sizes; `first`: the level of the filled texture `t` begins at
static void shaders(NSString *name, id<MTLTexture> t, NSUInteger first)
{
	NSError *error = nil;
	id<MTLComputePipelineState> p = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"look"] error:&error];
	id<MTLRenderPipelineState> r = pipeline(@"whole", @"see", MTLPixelFormatRGBA8Unorm, &error);
	if (!p || !r) {
		result(NO, name, error.localizedDescription);
		return;
	}
	for (NSUInteger l = 0; l < t.mipmapLevelCount; l++) {
		const NSUInteger w = side(t.width, l), h = side(t.height, l), d = side(t.depth, l), n = w * h * d;
		id<MTLBuffer> out = buffer(32 * n), sizes = buffer(16), seen = buffer(kRow * h);
		id<MTLTexture> target = [dev newTextureWithDescriptor:describe(MTLTextureType2D, MTLPixelFormatRGBA8Unorm, w, h, 1, 1, MTLStorageModePrivate, MTLTextureUsageRenderTarget)];
		const uint32_t level = (uint32_t)l;
		const float where[2] = { (float)l, (float)((d - 1 + 0.5) / d) }, *at = where;   // the last plane
		const BOOL ok = run(^(id<MTLCommandBuffer> cb) {
			id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
			[e setComputePipelineState:p];
			[e setTexture:t atIndex:0];
			[e setBytes:&level length:4 atIndex:0];
			[e setBuffer:out offset:0 atIndex:1];
			[e setBuffer:sizes offset:0 atIndex:2];
			[e dispatchThreads:MTLSizeMake(w, h, d) threadsPerThreadgroup:MTLSizeMake(4, 4, 4)];
			[e endEncoding];
			MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
			rp.colorAttachments[0].texture = target, rp.colorAttachments[0].loadAction = MTLLoadActionClear, rp.colorAttachments[0].storeAction = MTLStoreActionStore;
			id<MTLRenderCommandEncoder> re = [cb renderCommandEncoderWithDescriptor:rp];
			[re setRenderPipelineState:r];
			[re setFragmentTexture:t atIndex:0];
			[re setFragmentBytes:at length:8 atIndex:0];
			[re drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
			[re endEncoding];
			id<MTLBlitCommandEncoder> be = [cb blitCommandEncoder];
			[be copyFromTexture:target sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(w, h, 1) toBuffer:seen
			    destinationOffset:0 destinationBytesPerRow:kRow destinationBytesPerImage:kRow * h];
			[be endEncoding];
		});
		const uint32_t *s = sizes.contents;
		NSString *why[3] = { ok ? nil : @"not run", ok ? nil : @"not run", ok ? nil : @"not run" };
		for (NSUInteger i = 0; ok && i < n; i++) {
			const NSUInteger x = i % w, y = i / w % h, z = i / (w * h);
			const uint32_t want = texel(x, y, z, l + first);
			for (int k = 0; k < 2; k++)
				for (int c = 0; c < 4 && !why[k]; c++) {
					const float got = ((float *)out.contents)[8 * i + 4 * k + c] * 255;
					if (fabsf(got - (float)(want >> 8 * c & 255)) > 0.51f)
						why[k] = [NSString stringWithFormat:@"(%lu, %lu, %lu) channel %d: %g, not %u", x, y, z, c, got, want >> 8 * c & 255];
				}
		}
		for (NSUInteger i = 0; ok && i < w * h && !why[2]; i++) {
			const uint32_t got = ((uint32_t *)((uint8_t *)seen.contents + kRow * (i / w)))[i % w], want = texel(i % w, i / w, d - 1, l + first);
			if (got != want)
				why[2] = [NSString stringWithFormat:@"(%lu, %lu): %08x, not %08x", i % w, i / w, got, want];
		}
		result(!why[0], [NSString stringWithFormat:@"%@, a kernel's read of level %lu", name, l], why[0]);
		result(!why[1], [NSString stringWithFormat:@"%@, a kernel's sample of level %lu", name, l], why[1]);
		result(!why[2], [NSString stringWithFormat:@"%@, a fragment shader's sample of level %lu", name, l], why[2]);
		result(ok && s[0] == w && s[1] == h && s[2] == d && s[3] == t.mipmapLevelCount, [NSString stringWithFormat:@"%@, the sizes of level %lu", name, l],
		       [NSString stringWithFormat:@"%u x %u x %u, %u levels", s[0], s[1], s[2], s[3]]);
	}
}

static void volumes(MTLStorageMode storage, NSUInteger w, NSUInteger h, NSUInteger d, NSUInteger levels, BOOL written)
{
	const BOOL priv = storage == MTLStorageModePrivate;
	NSString *name = [NSString stringWithFormat:@"%s%s %lux%lux%lu", priv ? "private" : "managed", written ? " written" : "", w, h, d];
	const MTLTextureUsage usage = MTLTextureUsageShaderRead | MTLTextureUsagePixelFormatView | (written ? MTLTextureUsageShaderWrite : 0);
	id<MTLTexture> t = [dev newTextureWithDescriptor:describe(MTLTextureType3D, MTLPixelFormatRGBA8Unorm, w, h, d, levels, storage, usage)];
	if (!t || t.mipmapLevelCount != levels) {
		result(NO, name, @"no such texture");
		return;
	}
	for (int replace = 0; replace < (priv ? 1 : 2); replace++) {
		if (!fill(t, replace))
			result(NO, name, @"the uploads did not run");
		for (NSUInteger l = 0; l < levels; l++)
			compare([name stringByAppendingString:replace ? @" by replaceRegion" : @" by blits"], t, l, ^uint32_t(NSUInteger x, NSUInteger y, NSUInteger z) { return texel(x, y, z, l); });
	}
	shaders(name, t, 0);
	if (levels > 2)
		shaders([name stringByAppendingString:@" view from level 1"],
		        [t newTextureViewWithPixelFormat:MTLPixelFormatRGBA8Unorm textureType:MTLTextureType3D levels:NSMakeRange(1, 2) slices:NSMakeRange(0, 1)], 1);
	if (!priv) {
		for (NSUInteger l = 0; l < levels; l++) {
			const NSUInteger lw = side(w, l), lh = side(h, l), ld = side(d, l);
			NSData *want = levelBytes(t, l);
			NSMutableData *got = [NSMutableData dataWithLength:want.length];
			[t getBytes:got.mutableBytes bytesPerRow:4 * lw bytesPerImage:4 * lw * lh fromRegion:MTLRegionMake3D(0, 0, 0, lw, lh, ld) mipmapLevel:l slice:0];
			result([got isEqual:want], [NSString stringWithFormat:@"%@ getBytes, level %lu", name, l], @"other bytes");
		}
	}

	// parts of level 1 (past its first row, column and plane): from a buffer, from a 2D texture into a plane, from a plane into a 2D texture,
	// from volume to volume
	const NSUInteger lw = side(w, 1), lh = side(h, 1), ld = side(d, 1);
	id<MTLBuffer> marks = buffer(4 * 3 * 2 * 2);
	for (int i = 0; i < 12; i++)
		((uint32_t *)marks.contents)[i] = 0xa0b0c000u + (uint32_t)i;
	id<MTLTexture> flat = [dev newTextureWithDescriptor:describe(MTLTextureType2D, MTLPixelFormatRGBA8Unorm, lw, lh, 1, 1, storage, usage)];
	id<MTLTexture> other = [dev newTextureWithDescriptor:describe(MTLTextureType3D, MTLPixelFormatRGBA8Unorm, w, h, d, levels, storage, usage)];
	id<MTLTexture> whole = [dev newTextureWithDescriptor:describe(MTLTextureType3D, MTLPixelFormatRGBA8Unorm, w, h, d, levels, storage, usage)];
	const BOOL ok = run(^(id<MTLCommandBuffer> cb) {
		id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
		[e copyFromTexture:t toTexture:whole];   // every level, every plane
		[e copyFromTexture:t toTexture:other];
		[e copyFromBuffer:marks sourceOffset:0 sourceBytesPerRow:12 sourceBytesPerImage:24 sourceSize:MTLSizeMake(3, 2, 2) toTexture:t destinationSlice:0
		    destinationLevel:1 destinationOrigin:MTLOriginMake(1, 1, 1)];
		[e copyFromTexture:t sourceSlice:0 sourceLevel:1 sourceOrigin:MTLOriginMake(0, 0, 2) sourceSize:MTLSizeMake(lw, lh, 1) toTexture:flat
		    destinationSlice:0 destinationLevel:0 destinationOrigin:MTLOriginMake(0, 0, 0)];
		[e copyFromTexture:flat sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(1, 0, 0) sourceSize:MTLSizeMake(2, lh, 1) toTexture:other
		    destinationSlice:0 destinationLevel:1 destinationOrigin:MTLOriginMake(2, 0, ld - 1)];
		[e copyFromTexture:t sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(2, 1, 1) sourceSize:MTLSizeMake(4, 3, 3) toTexture:other
		    destinationSlice:0 destinationLevel:0 destinationOrigin:MTLOriginMake(1, 2, 3)];
		[e endEncoding];
	});
	if (!ok || !flat || !other || !whole) {
		result(NO, [name stringByAppendingString:@" copies"], @"not run");
		return;
	}
	uint32_t (^marked)(NSUInteger, NSUInteger, NSUInteger) = ^uint32_t(NSUInteger x, NSUInteger y, NSUInteger z) {
		return x >= 1 && x < 4 && y >= 1 && y < 3 && z >= 1 && z < 3 ? 0xa0b0c000u + (uint32_t)((z - 1) * 6 + (y - 1) * 3 + x - 1) : texel(x, y, z, 1);
	};
	for (NSUInteger l = 0; l < levels; l++) {
		compare([name stringByAppendingString:@" copied whole"], whole, l, ^uint32_t(NSUInteger x, NSUInteger y, NSUInteger z) { return texel(x, y, z, l); });
		compare([name stringByAppendingString:@" after a part from a buffer"], t, l, ^uint32_t(NSUInteger x, NSUInteger y, NSUInteger z) {
			return l == 1 ? marked(x, y, z) : texel(x, y, z, l);
		});
		compare([name stringByAppendingString:@" after parts from textures"], other, l, ^uint32_t(NSUInteger x, NSUInteger y, NSUInteger z) {
			if (!l && x >= 1 && x < 5 && y >= 2 && y < 5 && z >= 3 && z < 6)
				return texel(x + 1, y - 1, z - 2, 0);
			return l == 1 && z == ld - 1 && x >= 2 && x < 4 ? marked(x - 1, y, 2) : texel(x, y, z, l);
		});
	}
	compare([name stringByAppendingString:@" plane into a 2D texture"], flat, 0, ^uint32_t(NSUInteger x, NSUInteger y, NSUInteger z) { return marked(x, y, 2); });
	NSUInteger bpr, bpi;
	id<MTLBuffer> part = fetch(t, 1, MTLRegionMake3D(1, 1, 1, 3, 2, 2), 4, &bpr, &bpi);
	BOOL same = part != nil;
	for (NSUInteger i = 0; same && i < 12; i++)
		same = *(uint32_t *)((uint8_t *)part.contents + i / 6 * bpi + i / 3 % 2 * bpr + 4 * (i % 3)) == 0xa0b0c000u + i;
	result(same, [name stringByAppendingString:@" a part into a buffer"], @"other texels");
}

// ---- generateMipmaps

static float halfValue(uint16_t h)
{
	const int e = h >> 10 & 31, m = h & 1023;
	const float v = e ? ldexpf((float)(1024 + m), e - 25) : ldexpf((float)m, -24);
	return h >> 15 ? -v : v;
}
typedef enum { U8, S8, U16, S16, F16, F32 } Kind;
static float channel(Kind k, const uint8_t *p)
{
	int16_t s;
	uint16_t u;
	float f;
	memcpy(&s, p, k > S8 ? 2 : 1), memcpy(&u, p, k > S8 ? 2 : 1);
	if (k == F32)
		memcpy(&f, p, 4);
	return k == U8 ? *p : k == S8 ? *(const int8_t *)p : k == U16 ? u : k == S16 ? s : k == F16 ? halfValue(u) : f;
}
static void put(Kind k, uint8_t *p, uint32_t i)   // some value in range, of which the averages of 8 are far from any single one
{
	const uint32_t r = (i * 2654435761u) >> 16;
	const float f = (float)(r & 255) / 16 - 4;   // -4 to 12, whole sixteenths
	const uint16_t h = (uint16_t)(0x3c00 + (r & 0x7ff));   // 1 to 4
	const uint16_t u = (uint16_t)(k == S16 ? (r & 0x7fff) : r);
	if (k == F32)
		memcpy(p, &f, 4);
	else if (k == F16)
		memcpy(p, &h, 2);
	else if (k > S8)
		memcpy(p, &u, 2);
	else
		*p = (uint8_t)(k == S8 ? r & 0x7f : r);
}

static void mipmaps(NSString *formatName, MTLPixelFormat f, Kind k, NSUInteger channels, NSUInteger d, MTLStorageMode storage)
{
	const NSUInteger w = 16, h = 8, size = k == F32 ? 4 : k > S8 ? 2 : 1, bpp = size * channels, levels = 4;
	NSString *name = [NSString stringWithFormat:@"generateMipmaps %@ %s %s", formatName, d > 1 ? "3D" : "2D", storage == MTLStorageModePrivate ? "private" : "managed"];
	id<MTLTexture> t = [dev newTextureWithDescriptor:describe(d > 1 ? MTLTextureType3D : MTLTextureType2D, f, w, h, d, levels, storage,
	                                                          MTLTextureUsageShaderRead | (storage == MTLStorageModePrivate ? MTLTextureUsageShaderWrite : 0))];
	if (!t) {
		result(NO, name, @"no such texture");
		return;
	}
	id<MTLBuffer> b = buffer(w * h * d * bpp);
	for (NSUInteger i = 0; i < w * h * d * channels; i++)
		put(k, (uint8_t *)b.contents + i * size, (uint32_t)i + 1);
	NSMutableArray<NSData *> *want = [NSMutableArray array];   // the exact averages, from level 0
	for (NSUInteger l = 1; l < levels; l++) {
		const NSUInteger lw = side(w, l), lh = side(h, l), ld = side(d, l), sx = w / lw, sy = h / lh, sz = d / ld;
		NSMutableData *data = [NSMutableData dataWithLength:lw * lh * ld * channels * 4];
		float *o = data.mutableBytes;
		for (NSUInteger i = 0; i < lw * lh * ld * channels; i++) {
			const NSUInteger c = i % channels, x = i / channels % lw, y = i / channels / lw % lh, z = i / channels / lw / lh;
			double sum = 0;
			for (NSUInteger j = 0; j < sx * sy * sz; j++)
				sum += channel(k, (uint8_t *)b.contents + (((z * sz + j / (sx * sy)) * h + y * sy + j / sx % sy) * w + x * sx + j % sx) * bpp + c * size);
			o[i] = (float)(sum / (double)(sx * sy * sz));
		}
		[want addObject:data];
	}
	__block NSString *why = nil;
	if (!run(^(id<MTLCommandBuffer> cb) {
			id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
			[e copyFromBuffer:b sourceOffset:0 sourceBytesPerRow:w * bpp sourceBytesPerImage:w * h * bpp sourceSize:MTLSizeMake(w, h, d) toTexture:t
			    destinationSlice:0 destinationLevel:0 destinationOrigin:MTLOriginMake(0, 0, 0)];
			[e generateMipmapsForTexture:t];
			[e endEncoding];
		}))
		why = @"not run";
	for (NSUInteger l = 1; l < levels && !why; l++) {
		const NSUInteger lw = side(w, l), lh = side(h, l), ld = side(d, l);
		NSUInteger bpr, bpi;
		id<MTLBuffer> got = fetch(t, l, MTLRegionMake3D(0, 0, 0, lw, lh, ld), bpp, &bpr, &bpi);
		const float *o = want[l - 1].bytes, off = k == F32 ? 1e-4f : k == F16 ? 0.002f * (float)l : 0.51f * (float)l;   // (rounded once a level)
		for (NSUInteger i = 0; got && i < lw * lh * ld * channels && !why; i++) {
			const NSUInteger c = i % channels, x = i / channels % lw, y = i / channels / lw % lh, z = i / channels / lw / lh;
			const float v = channel(k, (uint8_t *)got.contents + z * bpi + y * bpr + x * bpp + c * size);
			if (!(fabsf(v - o[i]) <= off))
				why = [NSString stringWithFormat:@"level %lu (%lu, %lu, %lu) channel %lu: %g, not %g", l, x, y, z, c, v, o[i]];
		}
		why = got ? why : @"not read";
	}
	result(!why, name, why);
}

// ---- planes drawn into

static void targets(MTLStorageMode storage, NSUInteger levels)
{
	NSString *name = [NSString stringWithFormat:@"%s 3D target of %lu levels", storage == MTLStorageModePrivate ? "private" : "managed", levels];
	const NSUInteger w = 16, h = 8, d = 8, last = levels - 1;
	id<MTLTexture> t = [dev newTextureWithDescriptor:describe(MTLTextureType3D, MTLPixelFormatRGBA8Unorm, w, h, d, levels, storage,
	                                                          MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget)];
	NSError *error = nil;
	id<MTLRenderPipelineState> p = pipeline(@"whole", @"place", MTLPixelFormatRGBA8Unorm, &error);
	id<MTLRenderPipelineState> layered = pipeline(@"layers", @"place", MTLPixelFormatRGBA8Unorm, &error);
	if (!t || !p || !layered) {
		result(NO, name, !t ? @"no such texture" : error.localizedDescription);
		return;
	}
	// texel (x, y) of a plane drawn with number n: (x, y, n, 255); clears: (0, 255, 0, 255)
	uint32_t (^drawn)(NSUInteger, NSUInteger, NSUInteger) = ^uint32_t(NSUInteger x, NSUInteger y, NSUInteger n) { return (uint32_t)(x | y << 8 | n << 16) | 0xff000000u; };
	if (!fill(t, NO)) {
		result(NO, name, @"the uploads did not run");
		return;
	}
	const NSUInteger drawnPlanes[3] = { 0, 1, side(d, last) - 1 }, *planes = drawnPlanes;
	BOOL ok = YES;
	for (int k = 1; k < 3; k++)
		ok &= run(^(id<MTLCommandBuffer> cb) {
			MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
			rp.colorAttachments[0].texture = t, rp.colorAttachments[0].level = last, rp.colorAttachments[0].depthPlane = planes[k];
			rp.colorAttachments[0].loadAction = k == 1 ? MTLLoadActionLoad : MTLLoadActionClear, rp.colorAttachments[0].storeAction = MTLStoreActionStore;
			rp.colorAttachments[0].clearColor = MTLClearColorMake(0, 1, 0, 1);
			id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:rp];
			const uint32_t n = 100 + (uint32_t)k;
			[e setRenderPipelineState:p];
			[e setScissorRect:(MTLScissorRect){ 0, 0, 2, side(h, last) }];   // the left two columns
			[e setFragmentBytes:&n length:4 atIndex:0];
			[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
			[e endEncoding];
		});
	for (NSUInteger l = 0; l < levels; l++)
		compare([name stringByAppendingString:ok ? @", two planes" : @", two planes (not run)"], t, l, ^uint32_t(NSUInteger x, NSUInteger y, NSUInteger z) {
			const int k = l != last || !z ? 0 : z == planes[2] ? 2 : z == planes[1] ? 1 : 0;
			return !k ? texel(x, y, z, l) : x < 2 ? drawn(x, y, 100 + (NSUInteger)k) : k == 2 ? 0xff00ff00u : texel(x, y, z, l);
		});
	// all planes of the level in one layered pass, the layer the instance's
	const NSUInteger count = side(d, last);
	ok = run(^(id<MTLCommandBuffer> cb) {
		MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
		rp.colorAttachments[0].texture = t, rp.colorAttachments[0].level = last;
		rp.colorAttachments[0].loadAction = MTLLoadActionClear, rp.colorAttachments[0].storeAction = MTLStoreActionStore;
		rp.colorAttachments[0].clearColor = MTLClearColorMake(0, 1, 0, 1);
		rp.renderTargetArrayLength = count;
		id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:rp];
		const uint32_t n = 77;
		[e setRenderPipelineState:layered];
		[e setScissorRect:(MTLScissorRect){ 0, 0, 2, side(h, last) }];
		[e setFragmentBytes:&n length:4 atIndex:0];
		[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3 instanceCount:count - 1];   // (the last layer only cleared)
		[e endEncoding];
	});
	for (NSUInteger l = 0; l < levels; l++)
		compare([name stringByAppendingString:ok ? @", a layered pass" : @", a layered pass (not run)"], t, l, ^uint32_t(NSUInteger x, NSUInteger y, NSUInteger z) {
			return l != last ? texel(x, y, z, l) : x < 2 && z < count - 1 ? drawn(x, y, 77) : 0xff00ff00u;
		});
}

// ---- BC1 blocks as texels

static void blocks(MTLPixelFormat f, NSString *formatName)
{
	const NSUInteger w = 32, h = 16, levels = 3;   // 8x4, 4x2, 2x1 blocks
	id<MTLTexture> t = [dev newTextureWithDescriptor:describe(MTLTextureType2D, MTLPixelFormatBC1_RGBA, w, h, 1, levels, MTLStorageModeManaged,
	                                                          MTLTextureUsageShaderRead | MTLTextureUsagePixelFormatView)];
	NSError *error = nil;
	id<MTLComputePipelineState> p = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"block"] error:&error];
	for (NSUInteger l = 0; l < levels; l++) {
		uint32_t bytes[8 * 4 * 2];
		const NSUInteger bw = 8 >> l, bh = 4 >> l;
		for (NSUInteger i = 0; i < bw * bh * 2; i++)
			bytes[i] = 0x10203040u * (uint32_t)(l + 1) + (uint32_t)i * 0x01030507u;
		[t replaceRegion:MTLRegionMake2D(0, 0, w >> l, h >> l) mipmapLevel:l withBytes:bytes bytesPerRow:8 * bw];
		for (int one = 0; one < 2; one++) {   // a view of all levels, and one of this level alone
			NSString *name = [NSString stringWithFormat:@"BC1 as %@, level %lu%s", formatName, l, one ? " alone" : ""];
			id<MTLTexture> v = one ? [t newTextureViewWithPixelFormat:f textureType:MTLTextureType2D levels:NSMakeRange(l, 1) slices:NSMakeRange(0, 1)]
			                       : [t newTextureViewWithPixelFormat:f textureType:MTLTextureType2D levels:NSMakeRange(0, levels) slices:NSMakeRange(0, 1)];
			if (!v || !p) {
				result(NO, name, v ? error.localizedDescription : @"no such view");
				continue;
			}
			id<MTLBuffer> out = buffer(16 * bw * bh);
			const uint32_t where[2] = { one ? 0 : (uint32_t)l, (uint32_t)bw }, *at = where;
			const BOOL ok = run(^(id<MTLCommandBuffer> cb) {
				id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
				[e setComputePipelineState:p];
				[e setTexture:v atIndex:0];
				[e setBytes:at length:8 atIndex:0];
				[e setBuffer:out offset:0 atIndex:1];
				[e dispatchThreads:MTLSizeMake(bw, bh, 1) threadsPerThreadgroup:MTLSizeMake(8, 4, 1)];
				[e endEncoding];
			});
			NSString *why = !ok ? @"not run" : side(v.width, at[0]) != bw || side(v.height, at[0]) != bh ? [NSString stringWithFormat:@"%lux%lu", v.width, v.height] : nil;
			for (NSUInteger i = 0; i < bw * bh && !why; i++) {
				const uint32_t *g = (uint32_t *)out.contents + 4 * i, *b = bytes + 2 * i;
				const uint32_t want[4] = { f == MTLPixelFormatRG32Uint ? b[0] : b[0] & 0xffff, f == MTLPixelFormatRG32Uint ? b[1] : b[0] >> 16, b[1] & 0xffff, b[1] >> 16 };
				if (memcmp(g, want, f == MTLPixelFormatRG32Uint ? 8 : 16))
					why = [NSString stringWithFormat:@"block %lu: %08x %08x %08x %08x, not %08x %08x", i, g[0], g[1], g[2], g[3], b[0], b[1]];
			}
			result(!why, name, why);
		}
	}
}

int main(void)
{
	@autoreleasepool {
		dev = MTLCreateSystemDefaultDevice();
		queue = [dev newCommandQueue];
		printf("device %s\n", dev.name.UTF8String);
		NSError *error = nil;
		lib = [dev newLibraryWithSource:@"#include <metal_stdlib>\nusing namespace metal;\nconstexpr sampler s(filter::nearest, mip_filter::nearest);\n"
			"kernel void look(texture3d<float> t [[texture(0)]], constant uint &l [[buffer(0)]], device float4 *o [[buffer(1)]], device uint4 &n [[buffer(2)]],\n"
			"                 uint3 p [[thread_position_in_grid]], uint3 g [[threads_per_grid]]) {\n"
			"  uint i = (p.z * g.y + p.y) * g.x + p.x;\n"
			"  o[2 * i] = t.read(p, l);\n"
			"  o[2 * i + 1] = t.sample(s, (float3(p) + 0.5) / float3(g), level(float(l)));\n"
			"  if (!i) n = uint4(t.get_width(l), t.get_height(l), t.get_depth(l), t.get_num_mip_levels()); }\n"
			"kernel void block(texture2d<uint> t [[texture(0)]], constant uint2 &a [[buffer(0)]], device uint4 *o [[buffer(1)]], uint2 p [[thread_position_in_grid]]) {\n"
			"  o[p.y * a.y + p.x] = t.read(p, a.x); }\n"
			"struct V { float4 p [[position]]; uint layer [[render_target_array_index]]; };\n"
			"static float4 corner(uint i) { return float4(i == 1 ? 3 : -1, i == 2 ? 3 : -1, 0.5, 1); }\n"
			"vertex float4 whole(uint i [[vertex_id]]) { return corner(i); }\n"
			"vertex V layers(uint i [[vertex_id]], uint n [[instance_id]]) { return { corner(i), n }; }\n"
			"fragment float4 place(float4 p [[position]], constant uint &n [[buffer(0)]]) { return float4(floor(p.xy), n, 255) / 255; }\n"
			"fragment float4 see(float4 p [[position]], texture3d<float> t [[texture(0)]], constant float2 &a [[buffer(0)]]) {\n"
			"  uint l = uint(a.x); return t.sample(s, float3(p.xy / float2(t.get_width(l), t.get_height(l)), a.y), level(a.x)); }\n" options:nil error:&error];
		if (!queue || !lib) {
			printf("FAIL no device or library: %s\n", error.description.UTF8String);
			return 1;
		}
		volumes(MTLStorageModeManaged, 16, 8, 8, 4, NO);
		volumes(MTLStorageModePrivate, 16, 8, 8, 4, NO);
		volumes(MTLStorageModePrivate, 36, 20, 12, 3, YES);
		volumes(MTLStorageModeManaged, 70, 10, 6, 2, NO);
		static const struct { __unsafe_unretained NSString *name; MTLPixelFormat f; Kind k; NSUInteger channels; } kFormats[] = {
			{ @"RGBA8Unorm", MTLPixelFormatRGBA8Unorm, U8, 4 },    { @"R8Unorm", MTLPixelFormatR8Unorm, U8, 1 },
			{ @"RGBA8Snorm", MTLPixelFormatRGBA8Snorm, S8, 4 },    { @"RG16Unorm", MTLPixelFormatRG16Unorm, U16, 2 },
			{ @"RGBA16Snorm", MTLPixelFormatRGBA16Snorm, S16, 4 }, { @"R16Float", MTLPixelFormatR16Float, F16, 1 },
			{ @"RG16Float", MTLPixelFormatRG16Float, F16, 2 },     { @"RGBA16Float", MTLPixelFormatRGBA16Float, F16, 4 },
			{ @"R32Float", MTLPixelFormatR32Float, F32, 1 },       { @"RGBA32Float", MTLPixelFormatRGBA32Float, F32, 4 },
		};
		for (unsigned i = 0; i < sizeof kFormats / sizeof *kFormats; i++)
			for (int k = 0; k < 4; k++)
				mipmaps(kFormats[i].name, kFormats[i].f, kFormats[i].k, kFormats[i].channels, k & 1 ? 8 : 1, k & 2 ? MTLStorageModePrivate : MTLStorageModeManaged);
		targets(MTLStorageModeManaged, 1);
		targets(MTLStorageModePrivate, 1);
		targets(MTLStorageModeManaged, 2);
		targets(MTLStorageModePrivate, 2);
		blocks(MTLPixelFormatRG32Uint, @"RG32Uint");
		blocks(MTLPixelFormatRGBA16Uint, @"RGBA16Uint");
		printf("%d of %d cases wrong\n", wrong, cases);
	}
	return wrong != 0;
}
