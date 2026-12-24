// w30r-probe: extended-range textures (BGR10_XR, BGRA10_XR, their sRGB forms; IOSurfaces of w30r and w40a), packed 4:2:2 textures (2vuy,
// yuvs) and whole-texture copies from and to an IOSurface, every pixel checked against values computed here. An extended-range code c is
// (c - 384) / 510; 4:2:2 texels read (Cr, Y, Cb). Prints a line a case and "0 of n cases wrong"; exit 1 when one is.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation -framework CoreVideo \
//         -framework IOSurface test/w30r-probe.m -o w30r-probe
#import <CoreVideo/CoreVideo.h>
#import <CoreVideo/CVMetalTextureCache.h>
#import <Foundation/Foundation.h>
#import <IOSurface/IOSurface.h>
#import <Metal/Metal.h>
#include <math.h>
#include <stdio.h>
#include <string.h>

enum { N = 32 };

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

// Run and waited for, at most 5 s; NO after an error
static BOOL run(id<MTLCommandBuffer> cb)
{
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

static BOOL hasAlpha(MTLPixelFormat f) { return f == MTLPixelFormatBGRA10_XR || f == MTLPixelFormatBGRA10_XR_sRGB; }
static BOOL srgb(MTLPixelFormat f) { return f == MTLPixelFormatBGR10_XR_sRGB || f == MTLPixelFormatBGRA10_XR_sRGB; }
static NSUInteger pixelBytes(MTLPixelFormat f) { return hasAlpha(f) ? 8 : 4; }

static float decode(unsigned code, BOOL curve)
{
	const float v = ((float)code - 384) / 510, a = fabsf(v);
	return !curve ? v : copysignf(a <= 0.04045f ? a / 12.92f : powf((a + 0.055f) / 1.055f, 2.4f), v);
}
static int encode(float v, BOOL curve)
{
	const float a = fabsf(v), s = copysignf(!curve ? a : a <= 0.0031308f ? a * 12.92f : 1.055f * powf(a, 1 / 2.4f) - 0.055f, v);
	return (int)lrintf(fminf(fmaxf(s * 510 + 384, 0), 1023));
}
static void store(MTLPixelFormat f, uint8_t *at, const unsigned rgba[4])
{
	if (hasAlpha(f)) {
		const uint16_t v[4] = { rgba[2] << 6, rgba[1] << 6, rgba[0] << 6, rgba[3] << 6 };
		memcpy(at, v, 8);
	} else {
		const uint32_t v = rgba[0] << 20 | rgba[1] << 10 | rgba[2];
		memcpy(at, &v, 4);
	}
}
static void load(MTLPixelFormat f, const uint8_t *at, int rgba[4])
{
	if (hasAlpha(f)) {
		uint16_t v[4];
		memcpy(v, at, 8);
		rgba[0] = v[2] >> 6, rgba[1] = v[1] >> 6, rgba[2] = v[0] >> 6, rgba[3] = v[3] >> 6;
	} else {
		uint32_t v;
		memcpy(&v, at, 4);
		rgba[0] = v >> 20 & 1023, rgba[1] = v >> 10 & 1023, rgba[2] = v & 1023, rgba[3] = 894;
	}
}
static void codesAt(unsigned x, unsigned y, unsigned out[4])   // (every code of red once in the picture)
{
	const unsigned i = y * N + x;
	out[0] = i & 1023, out[1] = 1023 - (i & 1023), out[2] = i * 37 & 1023, out[3] = 384 + (i * 5) % 511;
}

static IOSurfaceRef surfaceOf(OSType format, CVPixelBufferRef *keep)
{
	NSDictionary *a = @{ (id)kCVPixelBufferIOSurfacePropertiesKey: @{}, (id)kCVPixelBufferMetalCompatibilityKey: @YES };
	if (CVPixelBufferCreate(NULL, N, N, format, (__bridge CFDictionaryRef)a, keep) != kCVReturnSuccess)
		return NULL;
	return CVPixelBufferGetIOSurface(*keep);
}

static MTLTextureDescriptor *describe(MTLPixelFormat f, NSUInteger w, NSUInteger h, MTLTextureUsage usage, MTLStorageMode storage)
{
	MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:f width:w height:h mipmapped:NO];
	d.usage = usage;
	d.storageMode = storage;
	return d;
}

// The texture read by a kernel: {read, linear sample half a texel to the right, w and h texels}
static const float *readBack(id<MTLTexture> t, NSUInteger w, NSUInteger h, id<MTLBuffer> *keep)
{
	id<MTLBuffer> out = *keep = [dev newBufferWithLength:w * h * 32 options:MTLResourceStorageModeShared];
	id<MTLComputePipelineState> p = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"readBoth"] error:nil];
	id<MTLCommandBuffer> cb = [queue commandBuffer];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	[e setComputePipelineState:p];
	[e setTexture:t atIndex:0];
	[e setBuffer:out offset:0 atIndex:0];
	[e dispatchThreads:MTLSizeMake(w, h, 1) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
	[e endEncoding];
	return p && run(cb) ? out.contents : NULL;
}

static void synchronize(id<MTLBlitCommandEncoder> e, id<MTLTexture> t)
{
	if (t.storageMode == MTLStorageModeManaged)
		[e synchronizeResource:t];
}

// The texture's bytes: an IOSurface's from its memory, others with getBytes:
static void bytesOf(id<MTLTexture> t, IOSurfaceRef s, NSUInteger bpp, uint8_t *out)
{
	if (!s) {
		[t getBytes:out bytesPerRow:N * bpp fromRegion:MTLRegionMake2D(0, 0, N, N) mipmapLevel:0];
		return;
	}
	IOSurfaceLock(s, kIOSurfaceLockReadOnly, NULL);
	for (NSUInteger y = 0; y < N; y++)
		memcpy(out + y * N * bpp, (uint8_t *)IOSurfaceGetBaseAddress(s) + y * IOSurfaceGetBytesPerRow(s), N * bpp);
	IOSurfaceUnlock(s, kIOSurfaceLockReadOnly, NULL);
}

static void fill(MTLPixelFormat f, uint8_t *bytes)
{
	for (unsigned y = 0; y < N; y++)
		for (unsigned x = 0; x < N; x++) {
			unsigned c[4];
			codesAt(x, y, c);
			store(f, bytes + (y * N + x) * pixelBytes(f), c);
		}
}

static void checkBytes(NSString *name, MTLPixelFormat f, const uint8_t *got, const uint8_t *want)
{
	for (unsigned i = 0; i < N * N; i++) {
		int g[4], w[4];
		load(f, got + i * pixelBytes(f), g), load(f, want + i * pixelBytes(f), w);
		if (memcmp(g, w, sizeof g)) {
			result(NO, name, [NSString stringWithFormat:@"(%u, %u) codes %d %d %d %d, not %d %d %d %d", i % N, i / N, g[0], g[1], g[2], g[3], w[0], w[1], w[2], w[3]]);
			return;
		}
	}
	result(YES, name, nil);
}

// A solid colour in codes, one off allowed (the shader's floats, rounded twice)
static void checkSolid(NSString *name, MTLPixelFormat f, const uint8_t *got, const float want[4])
{
	for (unsigned i = 0; i < N * N; i++) {
		int g[4];
		load(f, got + i * pixelBytes(f), g);
		for (int c = 0; c < (hasAlpha(f) ? 4 : 3); c++)
			if (abs(g[c] - encode(want[c], c < 3 && srgb(f))) > 1) {
				result(NO, name, [NSString stringWithFormat:@"(%u, %u) channel %d code %d, not %d", i % N, i / N, c, g[c], encode(want[c], c < 3 && srgb(f))]);
				return;
			}
	}
	result(YES, name, nil);
}

static void extended(MTLPixelFormat f, NSString *formatName, OSType fourcc)
{
	const NSUInteger bpp = pixelBytes(f);
	uint8_t *source = malloc(N * N * bpp), *got = malloc(N * N * bpp);
	fill(f, source);
	for (int onSurface = 0; onSurface < 2; onSurface++) {
		NSString *n = [NSString stringWithFormat:@"%@ %@", formatName, onSurface ? @"IOSurface" : @"managed"];
		NSString *(^c)(NSString *) = ^(NSString *s) { return [n stringByAppendingFormat:@" %@", s]; };
		const MTLTextureUsage usage = MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite | MTLTextureUsageRenderTarget;
		MTLTextureDescriptor *d = describe(f, N, N, usage, MTLStorageModeManaged);
		CVPixelBufferRef pb = NULL;
		IOSurfaceRef s = onSurface ? surfaceOf(fourcc, &pb) : NULL;
		if (onSurface && !s) {
			printf("     %s: no such pixel buffer here, left out\n", n.UTF8String);
			continue;
		}
		id<MTLTexture> t = onSurface ? [dev newTextureWithDescriptor:d iosurface:s plane:0] : [dev newTextureWithDescriptor:d];
		if (!t) {
			result(NO, c(@"texture"), @"nil");
			continue;
		}
		if (onSurface) {
			IOSurfaceLock(s, 0, NULL);
			for (NSUInteger y = 0; y < N; y++)
				memcpy((uint8_t *)IOSurfaceGetBaseAddress(s) + y * IOSurfaceGetBytesPerRow(s), source + y * N * bpp, N * bpp);
			IOSurfaceUnlock(s, 0, NULL);
		} else {
			[t replaceRegion:MTLRegionMake2D(0, 0, N, N) mipmapLevel:0 withBytes:source bytesPerRow:N * bpp];
		}

		// read and sampled in a shader
		id<MTLBuffer> keep;
		const float *v = readBack(t, N, N, &keep);
		NSString *why = v ? nil : @"not run", *whyLinear = why;
		for (unsigned i = 0; v && i < N * N; i++) {
			unsigned a[4], b[4];
			codesAt(i % N, i / N, a), codesAt(MIN(i % N + 1, N - 1), i / N, b);
			for (int k = 0; k < 4; k++) {
				const BOOL curve = k < 3 && srgb(f), one = k == 3 && !hasAlpha(f);
				const float want = one ? 1 : decode(a[k], curve), next = one ? 1 : decode(b[k], curve);
				if (fabsf(v[8 * i + k] - want) > 0.0008f && !why)
					why = [NSString stringWithFormat:@"(%u, %u) channel %d: %g, not %g", i % N, i / N, k, v[8 * i + k], want];
				if (fabsf(v[8 * i + 4 + k] - (want + next) / 2) > 0.008f && !whyLinear)   // (the filter's 8-bit weights)
					whyLinear = [NSString stringWithFormat:@"(%u, %u) channel %d: %g, not %g", i % N, i / N, k, v[8 * i + 4 + k], (want + next) / 2];
			}
		}
		result(!why, c(@"read"), why);
		result(!whyLinear, c(@"sampled between two texels"), whyLinear);

		memset(got, 0, N * N * bpp);
		[t getBytes:got bytesPerRow:N * bpp fromRegion:MTLRegionMake2D(0, 0, N, N) mipmapLevel:0];
		checkBytes(c(@"getBytes"), f, got, source);

		// blits: into a buffer; from it into a private texture; that into a managed one, whole; that into a buffer
		id<MTLBuffer> b0 = [dev newBufferWithLength:N * N * bpp options:MTLResourceStorageModeShared];
		id<MTLBuffer> b1 = [dev newBufferWithLength:N * N * bpp options:MTLResourceStorageModeShared];
		id<MTLTexture> t1 = [dev newTextureWithDescriptor:describe(f, N, N, MTLTextureUsageShaderRead, MTLStorageModePrivate)];
		id<MTLTexture> t2 = [dev newTextureWithDescriptor:describe(f, N, N, MTLTextureUsageShaderRead, MTLStorageModeManaged)];
		id<MTLCommandBuffer> cb = [queue commandBuffer];
		id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
		[e copyFromTexture:t sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(N, N, 1) toBuffer:b0
		    destinationOffset:0 destinationBytesPerRow:N * bpp destinationBytesPerImage:N * N * bpp];
		[e copyFromBuffer:b0 sourceOffset:0 sourceBytesPerRow:N * bpp sourceBytesPerImage:N * N * bpp sourceSize:MTLSizeMake(N, N, 1) toTexture:t1
		    destinationSlice:0 destinationLevel:0 destinationOrigin:MTLOriginMake(0, 0, 0)];
		[e copyFromTexture:t1 toTexture:t2];
		[e copyFromTexture:t2 sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(N, N, 1) toBuffer:b1
		    destinationOffset:0 destinationBytesPerRow:N * bpp destinationBytesPerImage:N * N * bpp];
		[e endEncoding];
		if (t1 && t2 && run(cb)) {
			checkBytes(c(@"texture to buffer"), f, b0.contents, source);
			checkBytes(c(@"through two textures into a buffer"), f, b1.contents, source);
		} else
			result(NO, c(@"blits"), @"not run");
		if (!hasAlpha(f)) {   // its 32 bits into a BGR10A2 texture: the same codes
			id<MTLTexture> t3 = [dev newTextureWithDescriptor:describe(MTLPixelFormatBGR10A2Unorm, N, N, MTLTextureUsageShaderRead, MTLStorageModeManaged)];
			cb = [queue commandBuffer];
			e = [cb blitCommandEncoder];
			[e copyFromTexture:t toTexture:t3];
			synchronize(e, t3);
			[e endEncoding];
			const BOOL ran = run(cb);
			[t3 getBytes:got bytesPerRow:N * bpp fromRegion:MTLRegionMake2D(0, 0, N, N) mipmapLevel:0];
			if (ran)
				checkBytes(c(@"to BGR10A2Unorm"), f, got, source);
			else
				result(NO, c(@"to BGR10A2Unorm"), @"not run");
		}

		// a clear, then draws over it: past 0 and 1, blended, and by the target's alpha
		static const float clear[4] = { 1.1f, -0.5f, 0.25f, 0.5f }, first[4] = { 1.2f, -0.3f, 0.5f, 0.5f };
		static const struct { NSString *name; BOOL draw, blend; MTLBlendFactor src, dst; } kDraws[] = {
			{ @"clear", NO }, { @"draw", YES, NO },
			{ @"draw, 0.5 over the clear", YES, YES, MTLBlendFactorSourceAlpha, MTLBlendFactorOneMinusSourceAlpha },
			{ @"draw by the target's alpha", YES, YES, MTLBlendFactorDestinationAlpha, MTLBlendFactorZero },
		};
		for (int k = 0; k < 4; k++) {
			MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
			pd.vertexFunction = [lib newFunctionWithName:@"whole"];
			pd.fragmentFunction = [lib newFunctionWithName:@"solid"];
			pd.colorAttachments[0].pixelFormat = f;
			pd.colorAttachments[0].blendingEnabled = kDraws[k].blend;
			if (kDraws[k].blend) {
				pd.colorAttachments[0].sourceRGBBlendFactor = pd.colorAttachments[0].sourceAlphaBlendFactor = kDraws[k].src;
				pd.colorAttachments[0].destinationRGBBlendFactor = pd.colorAttachments[0].destinationAlphaBlendFactor = kDraws[k].dst;
			}
			NSError *error = nil;
			id<MTLRenderPipelineState> p = [dev newRenderPipelineStateWithDescriptor:pd error:&error];
			if (!p) {
				result(NO, c(kDraws[k].name), error.localizedDescription);
				continue;
			}
			MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
			rp.colorAttachments[0].texture = t;
			rp.colorAttachments[0].loadAction = MTLLoadActionClear;
			rp.colorAttachments[0].storeAction = MTLStoreActionStore;
			rp.colorAttachments[0].clearColor = MTLClearColorMake(clear[0], clear[1], clear[2], clear[3]);
			cb = [queue commandBuffer];
			id<MTLRenderCommandEncoder> re = [cb renderCommandEncoderWithDescriptor:rp];
			if (kDraws[k].draw) {
				[re setRenderPipelineState:p];
				[re setFragmentBytes:first length:sizeof first atIndex:0];
				[re drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
			}
			[re endEncoding];
			e = [cb blitCommandEncoder];
			synchronize(e, t);
			[e endEncoding];
			if (!run(cb)) {
				result(NO, c(kDraws[k].name), @"not run");
				continue;
			}
			float want[4];
			for (int i = 0; i < 4; i++) {
				const float dstA = hasAlpha(f) ? clear[3] : 1;
				want[i] = !kDraws[k].draw ? clear[i] : !kDraws[k].blend ? first[i]
				        : kDraws[k].src == MTLBlendFactorSourceAlpha ? first[i] * first[3] + clear[i] * (1 - first[3]) : first[i] * dstA;
			}
			bytesOf(t, s, bpp, got);
			checkSolid(c(kDraws[k].name), f, got, want);
		}

		// written by a kernel
		static const float written[4] = { -0.7f, 1.25f, 0.125f, 1 };
		id<MTLComputePipelineState> wp = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"writeSolid"] error:nil];
		cb = [queue commandBuffer];
		id<MTLComputeCommandEncoder> ce = [cb computeCommandEncoder];
		[ce setComputePipelineState:wp];
		[ce setTexture:t atIndex:0];
		[ce setBytes:written length:sizeof written atIndex:0];
		[ce dispatchThreads:MTLSizeMake(N, N, 1) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
		[ce endEncoding];
		e = [cb blitCommandEncoder];
		synchronize(e, t);
		[e endEncoding];
		if (run(cb)) {
			bytesOf(t, s, bpp, got);
			checkSolid(c(@"written by a kernel"), f, got, written);
		} else
			result(NO, c(@"written by a kernel"), @"not run");
		if (pb)
			CVPixelBufferRelease(pb);
	}
	free(source), free(got);
}

static void packed422(OSType fourcc, MTLPixelFormat f, NSString *name)
{
	const BOOL lumaFirst = f == MTLPixelFormatGBGR422;   // Y0 Cb Y1 Cr (yuvs), else Cb Y0 Cr Y1 (2vuy)
	uint8_t bytes[N * N * 2];
	for (unsigned i = 0; i < sizeof bytes; i++)
		bytes[i] = (uint8_t)(i * 29 + i / 64 * 11 + 3);
	for (int onSurface = 0; onSurface < 2; onSurface++) {
		NSString *n = [NSString stringWithFormat:@"%@ %@ read", name, onSurface ? @"IOSurface" : @"managed"];
		CVPixelBufferRef pb = NULL;
		IOSurfaceRef s = onSurface ? surfaceOf(fourcc, &pb) : NULL;
		MTLTextureDescriptor *d = describe(f, N, N, MTLTextureUsageShaderRead, MTLStorageModeManaged);
		id<MTLTexture> t = !onSurface ? [dev newTextureWithDescriptor:d] : s ? [dev newTextureWithDescriptor:d iosurface:s plane:0] : nil;
		if (s) {
			IOSurfaceLock(s, 0, NULL);
			for (NSUInteger y = 0; y < N; y++)
				memcpy((uint8_t *)IOSurfaceGetBaseAddress(s) + y * IOSurfaceGetBytesPerRow(s), bytes + y * N * 2, N * 2);
			IOSurfaceUnlock(s, 0, NULL);
		} else
			[t replaceRegion:MTLRegionMake2D(0, 0, N, N) mipmapLevel:0 withBytes:bytes bytesPerRow:N * 2];
		id<MTLBuffer> keep;
		const float *v = t ? readBack(t, N, N, &keep) : NULL;
		NSString *why = !t ? @"no texture" : v ? nil : @"not run";
		for (unsigned i = 0; v && !why && i < N * N; i++) {
			const uint8_t *pair = bytes + (i & ~1u) * 2, y = pair[(i & 1) * 2 + !lumaFirst], cb = pair[lumaFirst], cr = pair[2 + lumaFirst];
			const float want[4] = { cr / 255.f, y / 255.f, cb / 255.f, 1 };
			for (int k = 0; k < 4 && !why; k++)
				if (fabsf(v[8 * i + k] - want[k]) > 0.002f)
					why = [NSString stringWithFormat:@"(%u, %u) %g %g %g, not %g %g %g", i % N, i / N, v[8 * i], v[8 * i + 1], v[8 * i + 2], want[0], want[1], want[2]];
		}
		result(!why, n, why);
		if (pb)
			CVPixelBufferRelease(pb);
	}
}

static void textureCache(OSType fourcc, MTLPixelFormat f, NSString *name)
{
	CVPixelBufferRef pb = NULL;
	CVMetalTextureCacheRef cache = NULL;
	CVMetalTextureRef t = NULL;
	CVReturn r = surfaceOf(fourcc, &pb) ? CVMetalTextureCacheCreate(NULL, NULL, dev, NULL, &cache) : kCVReturnError;
	if (!r)
		r = CVMetalTextureCacheCreateTextureFromImage(NULL, cache, pb, NULL, f, N, N, 0, &t);
	result(!r && t && CVMetalTextureGetTexture(t), [name stringByAppendingString:@" CVMetalTextureCache"], [NSString stringWithFormat:@"CVReturn %d", r]);
	if (t)
		CFRelease(t);
	if (cache)
		CFRelease(cache);
	if (pb)
		CVPixelBufferRelease(pb);
}

// Whole textures copied from an IOSurface's plane (rows the card cannot walk in place) and into one, and a narrow R8 one
static void wholeCopies(void)
{
	for (NSUInteger plane = 0; plane < 2; plane++) {
		CVPixelBufferRef pb = NULL;
		NSDictionary *a = @{ (id)kCVPixelBufferIOSurfacePropertiesKey: @{} };
		CVPixelBufferCreate(NULL, 64, 64, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, (__bridge CFDictionaryRef)a, &pb);
		IOSurfaceRef s = pb ? CVPixelBufferGetIOSurface(pb) : NULL;
		if (!s) {
			result(NO, @"420v pixel buffer", @"none");
			return;
		}
		const NSUInteger w = plane ? 32 : 64, bpp = plane ? 2 : 1, bpr = IOSurfaceGetBytesPerRowOfPlane(s, plane);
		uint8_t want[64 * 64], got[64 * 64];
		for (unsigned i = 0; i < sizeof want; i++)
			want[i] = (uint8_t)(i * 7 + i / 64 * 13 + plane * 101 + 1);
		IOSurfaceLock(s, 0, NULL);
		for (NSUInteger y = 0; y < w; y++)
			memcpy((uint8_t *)IOSurfaceGetBaseAddressOfPlane(s, plane) + y * bpr, want + y * 64, w * bpp);
		IOSurfaceUnlock(s, 0, NULL);
		const MTLPixelFormat f = plane ? MTLPixelFormatRG8Unorm : MTLPixelFormatR8Unorm;
		id<MTLTexture> from = [dev newTextureWithDescriptor:describe(f, w, w, MTLTextureUsageShaderRead, MTLStorageModeManaged) iosurface:s plane:plane];
		for (int priv = 0; priv < 2; priv++) {
			memset(got, 0, sizeof got);
			id<MTLTexture> to = [dev newTextureWithDescriptor:describe(f, w, w, MTLTextureUsageShaderRead, priv ? MTLStorageModePrivate : MTLStorageModeManaged)];
			id<MTLBuffer> b = [dev newBufferWithLength:sizeof got options:MTLResourceStorageModeShared];
			id<MTLCommandBuffer> cb = [queue commandBuffer];
			id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
			[e copyFromTexture:from toTexture:to];
			[e copyFromTexture:to sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(w, w, 1) toBuffer:b
			    destinationOffset:0 destinationBytesPerRow:64 destinationBytesPerImage:64 * w];
			[e endEncoding];
			const BOOL ok = run(cb) && !memcmp(b.contents, want, 64 * w);
			result(ok, [NSString stringWithFormat:@"420v plane %lu copied whole into a %s texture", (unsigned long)plane, priv ? "private" : "managed"],
			       [NSString stringWithFormat:@"byte 100 is %u, not %u", ((uint8_t *)b.contents)[100], want[100]]);
		}
		// and back into the surface, the pixels upside down
		for (NSUInteger y = 0; y < w; y++)
			memcpy(got + y * 64, want + (w - 1 - y) * 64, 64);
		id<MTLTexture> back = [dev newTextureWithDescriptor:describe(f, w, w, MTLTextureUsageShaderRead, MTLStorageModeManaged)];
		[back replaceRegion:MTLRegionMake2D(0, 0, w, w) mipmapLevel:0 withBytes:got bytesPerRow:64];
		id<MTLCommandBuffer> cb = [queue commandBuffer];
		id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
		[e copyFromTexture:back toTexture:from];
		[e endEncoding];
		BOOL ok = run(cb);
		IOSurfaceLock(s, kIOSurfaceLockReadOnly, NULL);
		for (NSUInteger y = 0; y < w; y++)
			ok &= !memcmp((uint8_t *)IOSurfaceGetBaseAddressOfPlane(s, plane) + y * bpr, got + y * 64, w * bpp);
		IOSurfaceUnlock(s, kIOSurfaceLockReadOnly, NULL);
		result(ok, [NSString stringWithFormat:@"a managed texture copied whole into 420v plane %lu", (unsigned long)plane], @"other bytes in the surface");
		CVPixelBufferRelease(pb);
	}
	uint8_t want[63 * 40], got[63 * 40] = { 0 };   // 63 bytes a row: not whole words
	for (unsigned i = 0; i < sizeof want; i++)
		want[i] = (uint8_t)(i * 11 + 5);
	id<MTLTexture> a = [dev newTextureWithDescriptor:describe(MTLPixelFormatR8Unorm, 63, 40, MTLTextureUsageShaderRead, MTLStorageModeManaged)];
	id<MTLTexture> b = [dev newTextureWithDescriptor:describe(MTLPixelFormatR8Unorm, 100, 40, MTLTextureUsageShaderRead, MTLStorageModeManaged)];
	[a replaceRegion:MTLRegionMake2D(0, 0, 63, 40) mipmapLevel:0 withBytes:want bytesPerRow:63];
	id<MTLCommandBuffer> cb = [queue commandBuffer];
	id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
	[e copyFromTexture:a toTexture:b];
	synchronize(e, b);
	[e endEncoding];
	const BOOL ran = run(cb);
	[b getBytes:got bytesPerRow:63 fromRegion:MTLRegionMake2D(0, 0, 63, 40) mipmapLevel:0];
	result(ran && !memcmp(want, got, sizeof got), @"a 63 texel wide R8 texture copied whole into a wider one", @"other bytes");
}

int main(void)
{
	@autoreleasepool {
		dev = MTLCreateSystemDefaultDevice();
		queue = [dev newCommandQueue];
		printf("device %s\n", dev.name.UTF8String);
		NSError *error = nil;
		lib = [dev newLibraryWithSource:@"#include <metal_stdlib>\nusing namespace metal;\n"
			"kernel void readBoth(texture2d<float> t [[texture(0)]], device float4 *out [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {\n"
			"  constexpr sampler s(coord::pixel, filter::linear, address::clamp_to_edge);\n"
			"  uint i = at.y * t.get_width() + at.x;\n"
			"  out[2 * i] = t.read(at);\n"
			"  out[2 * i + 1] = t.sample(s, float2(at) + float2(1.0, 0.5), level(0)); }\n"
			"kernel void writeSolid(texture2d<float, access::write> t [[texture(0)]], constant float4 &c [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {\n"
			"  t.write(c, at); }\n"
			"vertex float4 whole(uint i [[vertex_id]]) { return float4(i == 1 ? 3.0 : -1.0, i == 2 ? 3.0 : -1.0, 0.5, 1.0); }\n"
			"fragment float4 solid(constant float4 &c [[buffer(0)]]) { return c; }\n" options:nil error:&error];
		if (!queue || !lib) {
			printf("FAIL no device or library: %s\n", error.description.UTF8String);
			return 1;
		}
		wholeCopies();
		packed422(kCVPixelFormatType_422YpCbCr8, MTLPixelFormatBGRG422, @"2vuy");
		packed422(kCVPixelFormatType_422YpCbCr8_yuvs, MTLPixelFormatGBGR422, @"yuvs");
		textureCache(kCVPixelFormatType_422YpCbCr8, MTLPixelFormatBGRG422, @"2vuy");
		textureCache(kCVPixelFormatType_422YpCbCr8_yuvs, MTLPixelFormatGBGR422, @"yuvs");
		textureCache(kCVPixelFormatType_30RGBLEPackedWideGamut, MTLPixelFormatBGR10_XR, @"w30r");
		extended(MTLPixelFormatBGR10_XR, @"BGR10_XR", kCVPixelFormatType_30RGBLEPackedWideGamut);
		extended(MTLPixelFormatBGR10_XR_sRGB, @"BGR10_XR_sRGB", kCVPixelFormatType_30RGBLEPackedWideGamut);
		extended(MTLPixelFormatBGRA10_XR, @"BGRA10_XR", 'w40a');
		extended(MTLPixelFormatBGRA10_XR_sRGB, @"BGRA10_XR_sRGB", 'w40a');
		printf("%d of %d cases wrong\n", wrong, cases);
	}
	return wrong != 0;
}
