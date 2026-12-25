// samples-copy-probe: multisampled colour, depth and stencil textures copied whole by a blit encoder, by each of its three forms, in the
// command buffer that drew them and before one that reads them. A steep plane covers one side of a diagonal, so the samples of a pixel
// differ; every sample of the copy, read by a shader, must be the source's. Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/samples-copy-probe.m -o samples-copy-probe
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <stdio.h>

static NSString *const kSource = @"#include <metal_stdlib>\nusing namespace metal;\n"
"struct V { float4 at [[position]]; float4 c; };\n"
"vertex V vtx(uint i [[vertex_id]]) { float4 p = float4(i == 1 ? 1 : -1, i == 2 ? 1 : -1, i == 1 ? 0.9f : i == 2 ? 0.7f : 0.05f, 1); return { p, float4(i == 1, i == 2, p.z, 1) }; }\n"
"fragment float4 frg(V in [[stage_in]]) { return in.c; }\n"
"template <typename T> static uint differ(T a, T b, uint2 at) { uint n = 0; for (uint s = 0; s < a.get_num_samples(); s++) n += any(a.read(at, s) != b.read(at, s)); return n; }\n"
"template <typename T> static uint mixed(T a, uint2 at) { return any(a.read(at, 0) != a.read(at, a.get_num_samples() - 1)); }\n"
"kernel void same(texture2d_ms<float> a [[texture(0)]], texture2d_ms<float> b [[texture(1)]], device atomic_uint *n [[buffer(0)]], uint2 at [[thread_position_in_grid]])\n"
"{ if (differ(a, b, at)) atomic_fetch_add_explicit(n, 1, memory_order_relaxed); if (mixed(a, at)) atomic_fetch_add_explicit(n + 1, 1, memory_order_relaxed); }\n"
"kernel void sameS(texture2d_ms<uint> a [[texture(0)]], texture2d_ms<uint> b [[texture(1)]], device atomic_uint *n [[buffer(0)]], uint2 at [[thread_position_in_grid]])\n"
"{ if (differ(a, b, at)) atomic_fetch_add_explicit(n, 1, memory_order_relaxed); if (mixed(a, at)) atomic_fetch_add_explicit(n + 1, 1, memory_order_relaxed); }\n"
"kernel void sameD(depth2d_ms<float> a [[texture(0)]], depth2d_ms<float> b [[texture(1)]], device atomic_uint *n [[buffer(0)]], uint2 at [[thread_position_in_grid]])\n"
"{ uint d = 0, m = 0; for (uint s = 0; s < a.get_num_samples(); s++) d += a.read(at, s) != b.read(at, s), m += a.read(at, s) != a.read(at, 0);\n"
"  if (d) atomic_fetch_add_explicit(n, 1, memory_order_relaxed); if (m) atomic_fetch_add_explicit(n + 1, 1, memory_order_relaxed); }\n";

int main(void)
{
	@autoreleasepool {
		id<MTLDevice> device = MTLCreateSystemDefaultDevice();
		id<MTLCommandQueue> queue = [device newCommandQueue];
		NSError *error = nil;
		id<MTLLibrary> lib = [device newLibraryWithSource:kSource options:nil error:&error];
		if (!lib)
			return printf("library: %s\n", error.localizedDescription.UTF8String), 2;
		id<MTLComputePipelineState> same[3];
		for (int i = 0; i < 3; i++)
			if (!(same[i] = [device newComputePipelineStateWithFunction:[lib newFunctionWithName:@[ @"same", @"sameD", @"sameS" ][i]] error:&error]))
				return printf("kernel %d: %s\n", i, error.localizedDescription.UTF8String), 2;
		static const struct { const char *name; MTLPixelFormat format; } kFormats[] = { { "RGBA8", MTLPixelFormatRGBA8Unorm }, { "R8", MTLPixelFormatR8Unorm },
			{ "RG8", MTLPixelFormatRG8Unorm }, { "RGBA16F", MTLPixelFormatRGBA16Float }, { "RGBA32F", MTLPixelFormatRGBA32Float },
			{ "D32F", MTLPixelFormatDepth32Float }, { "D32F_S8", MTLPixelFormatDepth32Float_Stencil8 } };
		static const int kSizes[][2] = { { 300, 180 }, { 70, 50 }, { 3840, 2160 } };
		int cases = 0, wrong = 0;
		for (int f = 0; f < 7; f++)
		for (int samples = 2; samples <= ([device supportsTextureSampleCount:8] ? 8 : 4); samples *= 2)
		for (int size = 0; size < 3; size++)
		for (int form = 0; form < 3; form++) @autoreleasepool {
			const int w = kSizes[size][0], h = kSizes[size][1];
			const BOOL depth = f >= 5, stencil = f == 6;
			MTLTextureDescriptor *d = [MTLTextureDescriptor new];
			d.pixelFormat = kFormats[f].format, d.width = w, d.height = h, d.sampleCount = samples, d.textureType = MTLTextureType2DMultisample;
			d.storageMode = MTLStorageModePrivate;
			d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead | MTLTextureUsagePixelFormatView;
			id<MTLTexture> t[2] = { [device newTextureWithDescriptor:d], [device newTextureWithDescriptor:d] };
			MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
			pd.vertexFunction = [lib newFunctionWithName:@"vtx"], pd.fragmentFunction = depth ? nil : [lib newFunctionWithName:@"frg"], pd.rasterSampleCount = samples;
			pd.colorAttachments[0].pixelFormat = depth ? MTLPixelFormatInvalid : d.pixelFormat;
			pd.depthAttachmentPixelFormat = depth ? d.pixelFormat : MTLPixelFormatInvalid, pd.stencilAttachmentPixelFormat = stencil ? d.pixelFormat : MTLPixelFormatInvalid;
			id<MTLRenderPipelineState> pipeline = [device newRenderPipelineStateWithDescriptor:pd error:&error];
			MTLDepthStencilDescriptor *dd = [MTLDepthStencilDescriptor new];
			dd.depthCompareFunction = MTLCompareFunctionAlways, dd.depthWriteEnabled = depth;
			dd.frontFaceStencil.depthStencilPassOperation = dd.backFaceStencil.depthStencilPassOperation = stencil ? MTLStencilOperationReplace : MTLStencilOperationKeep;
			id<MTLDepthStencilState> state = [device newDepthStencilStateWithDescriptor:dd];
			id<MTLCommandBuffer> cb = [queue commandBuffer];
			for (int k = 1; k >= 0; k--) {   // the copy's own content first, another: cleared only
				MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
				if (depth) {
					rp.depthAttachment.texture = t[k], rp.depthAttachment.loadAction = MTLLoadActionClear, rp.depthAttachment.clearDepth = k ? 0.25 : 1;
					rp.depthAttachment.storeAction = MTLStoreActionStore;
				} else {
					rp.colorAttachments[0].texture = t[k], rp.colorAttachments[0].loadAction = MTLLoadActionClear;
					rp.colorAttachments[0].clearColor = MTLClearColorMake(k, 0.5, 0.25, 1), rp.colorAttachments[0].storeAction = MTLStoreActionStore;
				}
				if (stencil) {
					rp.stencilAttachment.texture = t[k], rp.stencilAttachment.loadAction = MTLLoadActionClear, rp.stencilAttachment.clearStencil = k ? 77 : 3;
					rp.stencilAttachment.storeAction = MTLStoreActionStore;
				}
				id<MTLRenderCommandEncoder> re = [cb renderCommandEncoderWithDescriptor:rp];
				if (!k) {
					[re setRenderPipelineState:pipeline];
					[re setDepthStencilState:state];
					[re setStencilReferenceValue:200];
					[re drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
				}
				[re endEncoding];
			}
			id<MTLBlitCommandEncoder> be = [cb blitCommandEncoder];
			if (form == 0)
				[be copyFromTexture:t[0] toTexture:t[1]];
			else if (form == 1)
				[be copyFromTexture:t[0] sourceSlice:0 sourceLevel:0 toTexture:t[1] destinationSlice:0 destinationLevel:0 sliceCount:1 levelCount:1];
			else
				[be copyFromTexture:t[0] sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(w, h, 1) toTexture:t[1]
				   destinationSlice:0 destinationLevel:0 destinationOrigin:MTLOriginMake(0, 0, 0)];
			[be endEncoding];
			id<MTLBuffer> n = [device newBufferWithLength:16 options:MTLResourceStorageModeShared];
			id<MTLComputeCommandEncoder> ce = [cb computeCommandEncoder];
			for (int k = 0; k <= stencil; k++) {
				[ce setComputePipelineState:same[k ? 2 : depth]];
				for (int i = 0; i < 2; i++)
					[ce setTexture:k ? [t[i] newTextureViewWithPixelFormat:MTLPixelFormatX32_Stencil8] : t[i] atIndex:i];
				[ce setBuffer:n offset:8 * k atIndex:0];
				[ce dispatchThreads:MTLSizeMake(w, h, 1) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
			}
			[ce endEncoding];
			[cb commit];
			[cb waitUntilCompleted];
			const uint32_t *c = n.contents;
			const BOOL ok = !cb.error && !c[0] && !c[2] && c[1] > 5 && (!stencil || c[3] > 5);
			cases++, wrong += !ok;
			if (!ok)
				printf("FAIL %s %dx %dx%d form %d: %u pixels differ, %u stencil (mixed %u, %u) %s\n", kFormats[f].name, samples, w, h, form, c[0], c[2], c[1], c[3],
				       cb.error.localizedDescription.UTF8String ?: "");
		}
		printf("samples-copy-probe: %d of %d cases wrong on %s\n", wrong, cases, device.name.UTF8String);
		return wrong != 0;
	}
}
