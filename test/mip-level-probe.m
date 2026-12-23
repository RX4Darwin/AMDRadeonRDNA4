// mip-level-probe: a texture's smaller levels, every texel of each, read by its number from a kernel and from a draw (read and sample), as
// a 2D texture, an array, a cube's faces and views that begin at a level or a slice; and the level a draw takes by itself when the texture is
// minified, along one axis with and without anisotropy, and within a sampler's LOD clamps. Until 2026-12-23 the driver's T#s had one level: read() of another gave zeros, a kernel's or an array's sample level 0, and a
// minified texture was never read from its smaller levels. Exit 1 when a value is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/mip-level-probe.m -o mip-level-probe
#import <Metal/Metal.h>
#include <math.h>
#include <stdio.h>
#include <string.h>

static id<MTLDevice> dev;
static id<MTLCommandQueue> queue;
static id<MTLLibrary> lib;
static int checks, bad;

static NSUInteger side(NSUInteger n, NSUInteger l) { return MAX(n >> l, (NSUInteger)1); }
static uint8_t value(NSUInteger x, NSUInteger y, NSUInteger l, NSUInteger s) { return (uint8_t)(1 + x * 3 + y * 7 + l * 31 + s * 57); }

static void run(void (^encode)(id<MTLCommandBuffer>)) {
	id<MTLCommandBuffer> cb = [queue commandBuffer];
	encode(cb);
	[cb commit];
	[cb waitUntilCompleted];
	if (cb.error)
		printf("command buffer: %s\n", cb.error.localizedDescription.UTF8String), bad++;
}

static id<MTLTexture> make(MTLTextureType type, NSUInteger w, NSUInteger h, NSUInteger levels, NSUInteger slices, MTLStorageMode storage, MTLTextureUsage usage) {
	MTLTextureDescriptor *d = [MTLTextureDescriptor new];
	d.textureType = type, d.pixelFormat = MTLPixelFormatRGBA8Unorm, d.width = w, d.height = h, d.mipmapLevelCount = levels;
	d.arrayLength = type == MTLTextureType2DArray ? slices : 1;
	d.storageMode = storage, d.usage = usage;
	return [dev newTextureWithDescriptor:d];
}

static void fill(id<MTLTexture> t, NSUInteger slices, BOOL byReplace) {
	for (NSUInteger s = 0; s < slices; s++)
		for (NSUInteger l = 0; l < t.mipmapLevelCount; l++) {
			const NSUInteger w = side(t.width, l), h = side(t.height, l);
			id<MTLBuffer> b = [dev newBufferWithLength:w * h * 4 options:MTLResourceStorageModeShared];
			uint8_t *p = b.contents;
			for (NSUInteger i = 0; i < w * h; i++)
				p[4 * i] = value(i % w, i / w, l, s), p[4 * i + 1] = p[4 * i + 2] = 0, p[4 * i + 3] = 255;
			if (byReplace)
				[t replaceRegion:MTLRegionMake2D(0, 0, w, h) mipmapLevel:l slice:s withBytes:p bytesPerRow:w * 4 bytesPerImage:w * h * 4];
			else
				run(^(id<MTLCommandBuffer> cb) {
					id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
					[e copyFromBuffer:b sourceOffset:0 sourceBytesPerRow:w * 4 sourceBytesPerImage:w * h * 4 sourceSize:MTLSizeMake(w, h, 1) toTexture:t
					    destinationSlice:s destinationLevel:l destinationOrigin:MTLOriginMake(0, 0, 0)];
					[e endEncoding];
				});
		}
}

// Every texel of `t`'s level l (of its slice s) by `function`; it should be what fill put into level l + l0 of slice s + s0.
static void check(const char *what, NSString *function, id<MTLTexture> t, NSUInteger l, NSUInteger s, NSUInteger l0, NSUInteger s0) {
	const NSUInteger w = side(t.width, l), h = side(t.height, l);
	const struct { uint32_t level, slice, w, h; } at = { (uint32_t)l, (uint32_t)s, (uint32_t)w, (uint32_t)h };
	id<MTLBuffer> out = [dev newBufferWithLength:w * h * 16 options:MTLResourceStorageModeShared];
	const BOOL kernel = [function hasPrefix:@"k"];
	id<MTLFunction> f = [lib newFunctionWithName:function];
	run(^(id<MTLCommandBuffer> cb) {
		NSError *e2 = nil;
		if (kernel) {
			id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
			[e setComputePipelineState:[dev newComputePipelineStateWithFunction:f error:&e2]];
			[e setTexture:t atIndex:0];
			[e setBytes:&at length:sizeof at atIndex:0];
			[e setBuffer:out offset:0 atIndex:1];
			[e dispatchThreads:MTLSizeMake(w, h, 1) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
			[e endEncoding];
			return;
		}
		MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
		pd.vertexFunction = [lib newFunctionWithName:@"v"], pd.fragmentFunction = f, pd.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA32Float;
		MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA32Float width:w height:h mipmapped:NO];
		d.usage = MTLTextureUsageRenderTarget, d.storageMode = MTLStorageModePrivate;
		id<MTLTexture> target = [dev newTextureWithDescriptor:d];
		MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor new];
		pass.colorAttachments[0].texture = target, pass.colorAttachments[0].loadAction = MTLLoadActionClear;
		id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass];
		[e setRenderPipelineState:[dev newRenderPipelineStateWithDescriptor:pd error:&e2]];
		[e setFragmentTexture:t atIndex:0];
		[e setFragmentBytes:&at length:sizeof at atIndex:0];
		[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
		[e endEncoding];
		id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
		[b copyFromTexture:target sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(w, h, 1) toBuffer:out
		    destinationOffset:0 destinationBytesPerRow:w * 16 destinationBytesPerImage:0];
		[b endEncoding];
	});
	const float *got = out.contents;
	int wrong = 0;
	float first = 0;
	for (NSUInteger i = 0; i < w * h; i++) {
		const float want = value(i % w, i / w, l + l0, s + s0) / 255.f;
		if (!(fabsf(got[4 * i] - want) < 0.002f) && !wrong++)
			first = got[4 * i];
	}
	checks++;
	if (wrong)
		printf("FAIL %s, %s, level %lu slice %lu: %d of %lu texels, the first %.3f\n", what, function.UTF8String, (unsigned long)l, (unsigned long)s, wrong,
		       (unsigned long)(w * h), first), bad++;
}

static void levels(const char *what, id<MTLTexture> t, NSArray<NSString *> *functions, NSUInteger slices, NSUInteger l0, NSUInteger s0) {
	if (!t) {
		printf("FAIL %s: refused\n", what), bad++, checks++;
		return;
	}
	for (NSString *f in functions)
		for (NSUInteger s = 0; s < slices; s++)
			for (NSUInteger l = 0; l < t.mipmapLevelCount; l++)
				check(what, f, t, l, s, l0, s0);
}

int main(void) {
	@autoreleasepool {
		dev = MTLCreateSystemDefaultDevice(), queue = [dev newCommandQueue];
		NSError *err = nil;
		lib = [dev newLibraryWithSource:@"#include <metal_stdlib>\nusing namespace metal;\nconstexpr sampler s(filter::nearest, mip_filter::nearest);\n"
		    "vertex float4 v(uint i [[vertex_id]]) { return float4(i == 1 ? 3 : -1, i == 2 ? 3 : -1, 0, 1); }\n"
		    "fragment float4 fread(float4 p [[position]], texture2d<float> t [[texture(0)]], constant uint4 &a [[buffer(0)]]) { return t.read(uint2(p.xy), a.x); }\n"
		    "fragment float4 fsample(float4 p [[position]], texture2d<float> t [[texture(0)]], constant uint4 &a [[buffer(0)]]) { return t.sample(s, p.xy / float2(a.zw), level(float(a.x))); }\n"
		    "fragment float4 fsize(float4 p [[position]], texture2d<float> t [[texture(0)]], constant uint4 &a [[buffer(0)]]) { return t.sample(s, p.xy / float2(t.get_width(a.x), t.get_height(a.x)), level(float(a.x))); }\n"
		    "fragment float4 faread(float4 p [[position]], texture2d_array<float> t [[texture(0)]], constant uint4 &a [[buffer(0)]]) { return t.read(uint2(p.xy), a.y, a.x); }\n"
		    "fragment float4 fasample(float4 p [[position]], texture2d_array<float> t [[texture(0)]], constant uint4 &a [[buffer(0)]]) { return t.sample(s, p.xy / float2(a.zw), a.y, level(float(a.x))); }\n"
		    "kernel void kread(uint2 p [[thread_position_in_grid]], texture2d<float> t [[texture(0)]], constant uint4 &a [[buffer(0)]], device float4 *o [[buffer(1)]]) { o[p.y * a.z + p.x] = t.read(p, a.x); }\n"
		    "kernel void ksample(uint2 p [[thread_position_in_grid]], texture2d<float> t [[texture(0)]], constant uint4 &a [[buffer(0)]], device float4 *o [[buffer(1)]]) { o[p.y * a.z + p.x] = t.sample(s, (float2(p) + 0.5) / float2(a.zw), level(float(a.x))); }\n"
		    "kernel void karead(uint2 p [[thread_position_in_grid]], texture2d_array<float> t [[texture(0)]], constant uint4 &a [[buffer(0)]], device float4 *o [[buffer(1)]]) { o[p.y * a.z + p.x] = t.read(p, a.y, a.x); }\n"
		    "kernel void kasample(uint2 p [[thread_position_in_grid]], texture2d_array<float> t [[texture(0)]], constant uint4 &a [[buffer(0)]], device float4 *o [[buffer(1)]]) { o[p.y * a.z + p.x] = t.sample(s, (float2(p) + 0.5) / float2(a.zw), a.y, level(float(a.x))); }\n"
		    "kernel void kcount(texture2d<float> t [[texture(0)]], texture2d_array<float> u [[texture(1)]], device uint4 *o [[buffer(1)]]) { *o = uint4(t.get_num_mip_levels(), u.get_num_mip_levels(), t.get_width(1), u.get_height(2)); }\n"
		    "fragment float4 fauto(float4 p [[position]], texture2d<float> t [[texture(0)]], constant uint4 &a [[buffer(0)]]) { return t.sample(s, p.xy / 4.0); }\n"
		    "constexpr sampler an(filter::linear, mip_filter::nearest, max_anisotropy(16));\n"
		    "fragment float4 faniso(float4 p [[position]], texture2d<float> t [[texture(0)]], sampler q [[sampler(0)]]) { return t.sample(q, p.xy / float2(8, 64)); }\n"
		    "fragment float4 fconst(float4 p [[position]], texture2d<float> t [[texture(0)]]) { return t.sample(an, p.xy / float2(8, 64)); }\n"
		                           options:nil error:&err];
		if (!lib) {
			printf("not run: %s\n", err.localizedDescription.UTF8String);
			return 2;
		}
		printf("%s\n", dev.name.UTF8String);
		NSArray *two = @[ @"fread", @"fsample", @"fsize", @"kread", @"ksample" ], *array = @[ @"faread", @"fasample", @"karead", @"kasample" ];
		static const NSUInteger sizes[][2] = { { 37, 19 }, { 64, 64 }, { 130, 5 }, { 1, 9 } };
		static const char *const stores[] = { "shared", "managed", "private", "private target", "private written" };
		for (int k = 0; k < 5; k++)
			for (int z = 0; z < 4; z++)
				@autoreleasepool {
					const NSUInteger w = sizes[z][0], h = sizes[z][1], n = 1 + (NSUInteger)log2(MAX(w, h));
					const MTLStorageMode mode = k == 0 ? MTLStorageModeShared : k == 1 ? MTLStorageModeManaged : MTLStorageModePrivate;
					const MTLTextureUsage usage = MTLTextureUsageShaderRead | (k == 3 ? MTLTextureUsageRenderTarget : k == 4 ? MTLTextureUsageShaderWrite : 0);
					char what[96];
					id<MTLTexture> t = make(MTLTextureType2D, w, h, n, 1, mode, usage);
					fill(t, 1, k < 2);
					snprintf(what, sizeof what, "2D %lux%lu %s", (unsigned long)w, (unsigned long)h, stores[k]), levels(what, t, two, 1, 0, 0);
					if (n > 2) {
						id<MTLTexture> view = [t newTextureViewWithPixelFormat:t.pixelFormat textureType:MTLTextureType2D levels:NSMakeRange(1, n - 1) slices:NSMakeRange(0, 1)];
						snprintf(what, sizeof what, "2D %lux%lu %s, view from level 1", (unsigned long)w, (unsigned long)h, stores[k]), levels(what, view, two, 1, 1, 0);
						view = [t newTextureViewWithPixelFormat:t.pixelFormat textureType:MTLTextureType2D levels:NSMakeRange(2, 1) slices:NSMakeRange(0, 1)];
						snprintf(what, sizeof what, "2D %lux%lu %s, view of level 2", (unsigned long)w, (unsigned long)h, stores[k]), levels(what, view, two, 1, 2, 0);
					}
					id<MTLTexture> u = make(MTLTextureType2DArray, w, h, n, 3, mode, usage);
					fill(u, 3, k < 2);
					snprintf(what, sizeof what, "array %lux%lu %s", (unsigned long)w, (unsigned long)h, stores[k]), levels(what, u, array, 3, 0, 0);
					if (n > 2) {
						id<MTLTexture> view = [u newTextureViewWithPixelFormat:u.pixelFormat textureType:MTLTextureType2DArray levels:NSMakeRange(1, n - 1) slices:NSMakeRange(1, 2)];
						snprintf(what, sizeof what, "array %lux%lu %s, view from level 1 slice 1", (unsigned long)w, (unsigned long)h, stores[k]), levels(what, view, array, 2, 1, 1);
						view = [u newTextureViewWithPixelFormat:u.pixelFormat textureType:MTLTextureType2D levels:NSMakeRange(0, n) slices:NSMakeRange(2, 1)];
						snprintf(what, sizeof what, "array %lux%lu %s, slice 2 as 2D", (unsigned long)w, (unsigned long)h, stores[k]), levels(what, view, two, 1, 0, 2);
						id<MTLBuffer> o = [dev newBufferWithLength:16 options:MTLResourceStorageModeShared];
						run(^(id<MTLCommandBuffer> cb) {
							id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
							[e setComputePipelineState:[dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"kcount"] error:nil]];
							[e setTexture:t atIndex:0], [e setTexture:u atIndex:1], [e setBuffer:o offset:0 atIndex:1];
							[e dispatchThreads:MTLSizeMake(1, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
							[e endEncoding];
						});
						const uint32_t *c = o.contents;
						checks++;
						if (c[0] != n || c[1] != n || c[2] != side(w, 1) || c[3] != side(h, 2))
							printf("FAIL %lux%lu %s: counts %u %u, sizes %u %u\n", (unsigned long)w, (unsigned long)h, stores[k], c[0], c[1], c[2], c[3]), bad++;
					}
					if (w == h) {
						id<MTLTexture> cube = make(MTLTextureTypeCube, w, h, n, 1, mode, usage);
						fill(cube, 6, k < 2);
						id<MTLTexture> faces = [cube newTextureViewWithPixelFormat:cube.pixelFormat textureType:MTLTextureType2DArray levels:NSMakeRange(0, n) slices:NSMakeRange(0, 6)];
						snprintf(what, sizeof what, "cube %lu %s", (unsigned long)w, stores[k]), levels(what, faces, array, 6, 0, 0);
						// 64 texels over 4 pixels: level 4, by the pixels' own derivatives
						MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA32Float width:4 height:4 mipmapped:NO];
						d.usage = MTLTextureUsageRenderTarget, d.storageMode = MTLStorageModePrivate;
						id<MTLTexture> target = [dev newTextureWithDescriptor:d];
						id<MTLBuffer> got = [dev newBufferWithLength:256 options:MTLResourceStorageModeShared];
						run(^(id<MTLCommandBuffer> cb) {
							MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
							pd.vertexFunction = [lib newFunctionWithName:@"v"], pd.fragmentFunction = [lib newFunctionWithName:@"fauto"], pd.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA32Float;
							MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor new];
							pass.colorAttachments[0].texture = target, pass.colorAttachments[0].loadAction = MTLLoadActionClear;
							id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass];
							[e setRenderPipelineState:[dev newRenderPipelineStateWithDescriptor:pd error:nil]];
							[e setFragmentTexture:t atIndex:0];
							[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
							[e endEncoding];
							id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
							[b copyFromTexture:target sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(4, 4, 1) toBuffer:got
							    destinationOffset:0 destinationBytesPerRow:64 destinationBytesPerImage:0];
							[b endEncoding];
						});
						int wrong = 0;
						for (int i = 0; i < 16; i++)
							wrong += !(fabsf(((float *)got.contents)[4 * i] - value(i % 4, i / 4, 4, 0) / 255.f) < 0.002f);
						checks++;
						if (wrong)
							printf("FAIL minified %s: %d of 16 pixels are not level 4's\n", stores[k], wrong), bad++;
					}
				}
		// level l all l * 40 / 255: 64 texels over 8 pixels across, 1:1 down. By the longer side that is level 3; with anisotropy, 0.
		id<MTLTexture> t = make(MTLTextureType2D, 64, 64, 7, 1, MTLStorageModeManaged, MTLTextureUsageShaderRead);
		for (NSUInteger l = 0; l < 7; l++) {
			uint8_t p[64 * 64 * 4];
			memset(p, (int)(40 * l), sizeof p);
			[t replaceRegion:MTLRegionMake2D(0, 0, side(64, l), side(64, l)) mipmapLevel:l withBytes:p bytesPerRow:side(64, l) * 4];
		}
		static const struct { const char *what; NSUInteger aniso; float lo, hi; int level; } samplers[] = {
			{ "minified along one axis", 1, 0, 1000, 3 }, { "with anisotropy 16", 16, 0, 1000, 0 }, { "lodMinClamp 5", 1, 5, 1000, 5 }, { "lodMaxClamp 2", 1, 0, 2, 2 } };
		for (int k = 0; k < 5; k++) {   // (the last: anisotropy in a constexpr sampler)
			MTLSamplerDescriptor *sd = [MTLSamplerDescriptor new];
			sd.minFilter = sd.magFilter = MTLSamplerMinMagFilterLinear, sd.mipFilter = MTLSamplerMipFilterNearest;
			if (k < 4)
				sd.maxAnisotropy = samplers[k].aniso, sd.lodMinClamp = samplers[k].lo, sd.lodMaxClamp = samplers[k].hi;
			MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA32Float width:8 height:8 mipmapped:NO];
			d.usage = MTLTextureUsageRenderTarget, d.storageMode = MTLStorageModePrivate;
			id<MTLTexture> target = [dev newTextureWithDescriptor:d];
			id<MTLBuffer> got = [dev newBufferWithLength:1024 options:MTLResourceStorageModeShared];
			run(^(id<MTLCommandBuffer> cb) {
				MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
				pd.vertexFunction = [lib newFunctionWithName:@"v"], pd.fragmentFunction = [lib newFunctionWithName:k < 4 ? @"faniso" : @"fconst"], pd.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA32Float;
				MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor new];
				pass.colorAttachments[0].texture = target, pass.colorAttachments[0].loadAction = MTLLoadActionClear;
				id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass];
				[e setRenderPipelineState:[dev newRenderPipelineStateWithDescriptor:pd error:nil]];
				[e setFragmentTexture:t atIndex:0], [e setFragmentSamplerState:[dev newSamplerStateWithDescriptor:sd] atIndex:0];
				[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
				[e endEncoding];
				id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
				[b copyFromTexture:target sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(8, 8, 1) toBuffer:got
				    destinationOffset:0 destinationBytesPerRow:128 destinationBytesPerImage:0];
				[b endEncoding];
			});
			const float level = ((float *)got.contents)[4 * 36] * 255 / 40;
			checks++;
			if (fabsf(level - (k < 4 ? samplers[k].level : 0)) > 0.1f)
				printf("FAIL %s: level %.2f\n", k < 4 ? samplers[k].what : "anisotropy in the shader", level), bad++;
		}
		printf("mip-level-probe: %d of %d checks failed\n", bad, checks);
		return bad ? 1 : 0;
	}
}
