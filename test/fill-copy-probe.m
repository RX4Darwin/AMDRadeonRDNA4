// fill-copy-probe: fills and copies of the card's memory, small ones and those large enough for a kernel, at even and odd places: every
// byte of the buffer checked, those around the filled or copied range too; buffers the CPU rewrites every round; depth clears, one sample
// and four, seen by a draw. "0 of N cases wrong" passes.
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/fill-copy-probe.m -o fill-copy-probe
//   fill-copy-probe [time]    (time: how long fills and copies of each size take, too)
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

static id<MTLDevice> dev;
static id<MTLCommandQueue> queue;
static int cases, wrong;
static void check(BOOL ok, NSString *what) { cases++; if (!ok) { wrong++; printf("WRONG: %s\n", what.UTF8String); } }

// what `encode` does to a private buffer of 0x11 bytes
static const uint8_t *after(NSUInteger length, id<MTLBuffer> back, void (^encode)(id<MTLBlitCommandEncoder>, id<MTLBuffer>))
{
	id<MTLBuffer> b = [dev newBufferWithLength:length options:MTLResourceStorageModePrivate];
	id<MTLCommandBuffer> cb = [queue commandBuffer];
	id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
	[e fillBuffer:b range:NSMakeRange(0, length) value:0x11];
	encode(e, b);
	[e copyFromBuffer:b sourceOffset:0 toBuffer:back destinationOffset:0 size:length];
	[e endEncoding], [cb commit], [cb waitUntilCompleted];
	return cb.error ? NULL : back.contents;
}

static double ms(int rounds, void (^encode)(id<MTLBlitCommandEncoder>))
{
	double best = 1e9;
	for (int r = 0; r < 9; r++) {
		id<MTLCommandBuffer> cb = [queue commandBuffer];
		id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
		for (int i = 0; i < rounds; i++)
			encode(e);
		[e endEncoding];
		const CFAbsoluteTime t = CFAbsoluteTimeGetCurrent();
		[cb commit], [cb waitUntilCompleted];
		best = MIN(best, (CFAbsoluteTimeGetCurrent() - t) * 1000 / rounds);
	}
	return best;
}

int main(int argc, char **argv)
{
	@autoreleasepool {
		dev = MTLCreateSystemDefaultDevice(), queue = [dev newCommandQueue];
		const NSUInteger sizes[] = { 4, 60, 4096, 65536, 262144, 262160, 1 << 20, (1 << 20) + 20, (4 << 20) + 48, 20 << 20 }, places[] = { 0, 4, 16, 1040 };
		const NSUInteger room = (20 << 20) + 8192;
		id<MTLBuffer> back = [dev newBufferWithLength:room options:MTLResourceStorageModeShared];
		id<MTLBuffer> source = [dev newBufferWithLength:room options:MTLResourceStorageModeShared];
		for (NSUInteger i = 0; i < room; i++)
			((uint8_t *)source.contents)[i] = (uint8_t)(i * 7 + (i >> 9)) | 1;
		for (int s = 0; s < 10; s++)
			for (int p = 0; p < 4; p++) {
				const NSUInteger at = places[p], n = sizes[s], length = at + n + 2048;
				const uint8_t *got = after(length, back, ^(id<MTLBlitCommandEncoder> e, id<MTLBuffer> b) { [e fillBuffer:b range:NSMakeRange(at, n) value:0xa5]; });
				BOOL ok = got != NULL;
				for (NSUInteger i = 0; ok && i < length; i++)
					ok = got[i] == (i >= at && i < at + n ? 0xa5 : 0x11);
				check(ok, [NSString stringWithFormat:@"a fill of %lu bytes at %lu", n, at]);
				got = after(length, back, ^(id<MTLBlitCommandEncoder> e, id<MTLBuffer> b) { [e copyFromBuffer:source sourceOffset:at toBuffer:b destinationOffset:at size:n]; });
				ok = got != NULL;
				for (NSUInteger i = 0; ok && i < length; i++)
					ok = got[i] == (i >= at && i < at + n ? ((uint8_t *)source.contents)[i] : 0x11);
				check(ok, [NSString stringWithFormat:@"a copy of %lu bytes at %lu", n, at]);
			}

		// a buffer the CPU rewrites, in whole and in part, between uses by the card
		NSError *error = nil;
		id<MTLLibrary> lib = [dev newLibraryWithSource:@"#include <metal_stdlib>\nusing namespace metal;\n"
			"kernel void same(device const uint *a [[buffer(0)]], device uint *o [[buffer(1)]], uint i [[thread_position_in_grid]]) { o[i] = a[i]; }\n"
			"vertex float4 vs(uint v [[vertex_id]], constant float &z [[buffer(0)]]) { return float4(v == 1 ? 3 : -1, v == 2 ? 3 : -1, z, 1); }\n"
			"fragment float4 fs() { return float4(1); }\n" options:nil error:&error];
		id<MTLComputePipelineState> same = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"same"] error:&error];
		for (NSUInteger n = 65536; n <= 16 << 20; n *= 4) {
			id<MTLBuffer> in = [dev newBufferWithLength:n options:MTLResourceStorageModeManaged];
			BOOL ok = YES;
			for (uint32_t round = 0; round < 8; round++) {
				const NSUInteger from = round & 1 ? n / 4 + 12 : 0, to = round & 1 ? n / 2 + 4 : n;
				for (NSUInteger i = from / 4; i < to / 4; i++)
					((uint32_t *)in.contents)[i] = (uint32_t)i * 2654435761u + round;
				[in didModifyRange:NSMakeRange(from, to - from)];
				id<MTLCommandBuffer> cb = [queue commandBuffer];
				id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
				[e setComputePipelineState:same];
				[e setBuffer:in offset:0 atIndex:0], [e setBuffer:back offset:0 atIndex:1];
				[e dispatchThreads:MTLSizeMake(n / 4, 1, 1) threadsPerThreadgroup:MTLSizeMake(64, 1, 1)];
				[e endEncoding], [cb commit], [cb waitUntilCompleted];
				ok &= !cb.error && !memcmp(back.contents, in.contents, n);
			}
			check(ok, [NSString stringWithFormat:@"a %lu-byte buffer the CPU rewrites", n]);
		}

		// a depth clear seen by the draws after it: z 0.5 passes where the clear was 0.75, not where it was 0.25
		for (NSUInteger samples = 1; samples <= 4; samples += 3)
			for (NSUInteger w = 64; w <= 4096; w *= 4) {
				const NSUInteger h = w * 9 / 16 + 1;
				MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
				pd.vertexFunction = [lib newFunctionWithName:@"vs"], pd.fragmentFunction = [lib newFunctionWithName:@"fs"];
				pd.colorAttachments[0].pixelFormat = MTLPixelFormatR8Unorm, pd.depthAttachmentPixelFormat = MTLPixelFormatDepth32Float, pd.rasterSampleCount = samples;
				id<MTLRenderPipelineState> pipe = [dev newRenderPipelineStateWithDescriptor:pd error:&error];
				MTLDepthStencilDescriptor *dd = [MTLDepthStencilDescriptor new];
				dd.depthCompareFunction = MTLCompareFunctionLess, dd.depthWriteEnabled = YES;
				id<MTLDepthStencilState> less = [dev newDepthStencilStateWithDescriptor:dd];
				id<MTLTexture> (^make)(MTLPixelFormat, NSUInteger) = ^(MTLPixelFormat f, NSUInteger n) {
					MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:f width:w height:h mipmapped:NO];
					td.storageMode = MTLStorageModePrivate, td.usage = MTLTextureUsageRenderTarget, td.sampleCount = n;
					td.textureType = n > 1 ? MTLTextureType2DMultisample : MTLTextureType2D;
					return [dev newTextureWithDescriptor:td];
				};
				id<MTLTexture> depth = make(MTLPixelFormatDepth32Float, samples), colour = make(MTLPixelFormatR8Unorm, samples), flat = samples > 1 ? make(MTLPixelFormatR8Unorm, 1) : colour;
				BOOL ok = YES;
				for (int round = 0; round < 6; round++) {
					id<MTLCommandBuffer> cb = [queue commandBuffer];
					MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
					pass.colorAttachments[0].texture = colour, pass.colorAttachments[0].loadAction = MTLLoadActionClear;
					pass.colorAttachments[0].storeAction = samples > 1 ? MTLStoreActionMultisampleResolve : MTLStoreActionStore;
					pass.colorAttachments[0].resolveTexture = samples > 1 ? flat : nil;
					pass.depthAttachment.texture = depth, pass.depthAttachment.loadAction = MTLLoadActionClear, pass.depthAttachment.clearDepth = round & 1 ? 0.25 : 0.75;
					id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass];
					const float z = 0.5;
					[e setRenderPipelineState:pipe], [e setDepthStencilState:less], [e setVertexBytes:&z length:4 atIndex:0];
					[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
					[e endEncoding];
					id<MTLBlitCommandEncoder> copy = [cb blitCommandEncoder];
					[copy copyFromTexture:flat sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(w, h, 1) toBuffer:back destinationOffset:0 destinationBytesPerRow:w destinationBytesPerImage:w * h];
					[copy endEncoding], [cb commit], [cb waitUntilCompleted];
					ok &= !cb.error;
					for (NSUInteger i = 0; ok && i < w * h; i++)
						ok = ((uint8_t *)back.contents)[i] == (round & 1 ? 0 : 255);
				}
				check(ok, [NSString stringWithFormat:@"a depth clear, %lux%lu, %lu samples", w, h, samples]);
			}

		// thousands in one command buffer, each of its own size, from its own place
		for (int round = 0; round < 4; round++) {   // (24000 in all: past the driver's 16384 argument blocks)
			enum { kMany = 6000, kStep = 80 << 10 };
			id<MTLBuffer> to = [dev newBufferWithLength:(NSUInteger)kMany * kStep options:MTLResourceStorageModePrivate];
			id<MTLBuffer> read = [dev newBufferWithLength:to.length options:MTLResourceStorageModeShared];
			id<MTLCommandBuffer> cb = [queue commandBuffer];
			id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
			[e fillBuffer:to range:NSMakeRange(0, to.length) value:0x11];
			for (NSUInteger i = 0; i < kMany; i++) {
				const NSUInteger n = (64 << 10) + 16 * (i % 1000);
				if (i % 4 == 3)
					[e fillBuffer:to range:NSMakeRange(i * kStep, n) value:(uint8_t)(i / 4)];
				else
					[e copyFromBuffer:source sourceOffset:16 * i toBuffer:to destinationOffset:i * kStep size:n];
			}
			[e copyFromBuffer:to sourceOffset:0 toBuffer:read destinationOffset:0 size:to.length];
			[e endEncoding], [cb commit], [cb waitUntilCompleted];
			int bad = cb.error ? kMany : 0;
			for (NSUInteger i = 0; !cb.error && i < kMany; i++) {
				const uint8_t *got = (const uint8_t *)read.contents + i * kStep, *want = (const uint8_t *)source.contents + 16 * i;
				const NSUInteger n = (64 << 10) + 16 * (i % 1000);
				BOOL ok = YES;
				for (NSUInteger at = 0; ok && at < kStep; at++)
					ok = got[at] == (at >= n ? 0x11 : i % 4 == 3 ? (uint8_t)(i / 4) : want[at]);
				bad += !ok;
			}
			check(!bad, [NSString stringWithFormat:@"%d of %d copies and fills in one command buffer", bad, kMany]);
		}

		if (argc > 1)
			for (NSUInteger n = 4096; n <= 64 << 20; n *= 4) {
				id<MTLBuffer> card = [dev newBufferWithLength:n options:MTLResourceStorageModePrivate], other = [dev newBufferWithLength:n options:MTLResourceStorageModePrivate];
				id<MTLBuffer> host = [dev newBufferWithLength:n options:MTLResourceStorageModeShared];
				const double f = ms(20, ^(id<MTLBlitCommandEncoder> e) { [e fillBuffer:card range:NSMakeRange(0, n) value:3]; });
				const double u = ms(20, ^(id<MTLBlitCommandEncoder> e) { [e copyFromBuffer:host sourceOffset:0 toBuffer:card destinationOffset:0 size:n]; });
				const double c = ms(20, ^(id<MTLBlitCommandEncoder> e) { [e copyFromBuffer:other sourceOffset:0 toBuffer:card destinationOffset:0 size:n]; });
				const double d = ms(20, ^(id<MTLBlitCommandEncoder> e) { [e copyFromBuffer:card sourceOffset:0 toBuffer:host destinationOffset:0 size:n]; });
				printf("%9lu bytes: fill %8.2f us, upload %8.2f us, download %8.2f us, copy %8.2f us\n", n, f * 1000, u * 1000, d * 1000, c * 1000);
			}
		printf("fill-copy-probe: %d of %d cases wrong on %s\n", wrong, cases, dev.name.UTF8String);
	}
	return wrong != 0;
}
