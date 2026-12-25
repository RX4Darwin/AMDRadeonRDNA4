// depth-resolve-probe: multisampled depth and stencil attachments resolved at the end of a pass: every depth filter (sample 0, min, max) and
// stencil filter (sample 0, the depth's sample), 2, 4 and 8 samples, into a texture, a level of a chain and a slice of an array, the store
// action given with the pass or set late. A steep plane covers one side of a diagonal, so samples of a pixel differ in both. What the
// resolve must give is worked out here from the samples, read by a shader. Prints one line a case; exit 1 when one is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/depth-resolve-probe.m -o depth-resolve-probe
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <math.h>
#include <stdio.h>

enum { W = 300, H = 180 };

static NSString *const kSource = @"#include <metal_stdlib>\nusing namespace metal;\n"
"vertex float4 vtx(uint i [[vertex_id]]) { return float4(i == 1 ? 1 : -1, i == 2 ? 1 : -1, i == 1 ? 0.9f : i == 2 ? 0.7f : 0.05f, 1); }\n"
"kernel void samplesD(depth2d_ms<float> t [[texture(0)]], device float *out [[buffer(0)]], uint2 at [[thread_position_in_grid]])\n"
"{ for (uint s = 0; s < 8; s++) out[(at.y * 300 + at.x) * 8 + s] = t.read(at, min(s, t.get_num_samples() - 1)); }\n"
"kernel void samplesS(texture2d_ms<uint> t [[texture(0)]], device uint *out [[buffer(0)]], uint2 at [[thread_position_in_grid]])\n"
"{ for (uint s = 0; s < 8; s++) out[(at.y * 300 + at.x) * 8 + s] = t.read(at, min(s, t.get_num_samples() - 1)).x; }\n"
"kernel void oneD(depth2d<float> t [[texture(0)]], device float *out [[buffer(0)]], uint2 at [[thread_position_in_grid]]) { out[at.y * 300 + at.x] = t.read(at); }\n"
"kernel void oneS(texture2d<uint> t [[texture(0)]], device uint *out [[buffer(0)]], uint2 at [[thread_position_in_grid]]) { out[at.y * 300 + at.x] = t.read(at).x; }\n";

int main(void) {
	@autoreleasepool {
		id<MTLDevice> device = MTLCreateSystemDefaultDevice();
		id<MTLCommandQueue> queue = [device newCommandQueue];
		NSError *error = nil;
		id<MTLLibrary> lib = [device newLibraryWithSource:kSource options:nil error:&error];
		if (!lib)
			return printf("library: %s\n", error.localizedDescription.UTF8String), 2;
		id<MTLTexture> (^texture)(MTLPixelFormat, int, int, int) = ^(MTLPixelFormat f, int samples, int level, int slices) {
			MTLTextureDescriptor *d = [MTLTextureDescriptor new];
			d.pixelFormat = f, d.width = W << level, d.height = H << level, d.sampleCount = samples, d.mipmapLevelCount = level + 1, d.arrayLength = slices;
			d.textureType = samples > 1 ? MTLTextureType2DMultisample : slices > 1 ? MTLTextureType2DArray : MTLTextureType2D;
			d.storageMode = MTLStorageModePrivate;
			d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead | MTLTextureUsagePixelFormatView;
			return [device newTextureWithDescriptor:d];
		};
		int cases = 0, wrong = 0;
		for (int samples = 2; samples <= ([device supportsTextureSampleCount:8] ? 8 : 4); samples *= 2)
		for (int withStencil = 0; withStencil < 2; withStencil++)
		for (int where = 0; where < 3; where++)
		for (int late = 0; late < 2; late++)
		for (int filter = 0; filter < 3; filter++)
		for (int follow = 0; follow <= withStencil; follow++) @autoreleasepool {
			const MTLPixelFormat f = withStencil ? MTLPixelFormatDepth32Float_Stencil8 : MTLPixelFormatDepth32Float;
			const int level = where == 1, slices = where == 2 ? 3 : 1, slice = where == 2 ? 2 : 0;
			id<MTLTexture> ms = texture(f, samples, 0, 1), into = texture(f, 1, level, slices);
			MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
			const MTLStoreAction store = late ? MTLStoreActionUnknown : MTLStoreActionStoreAndMultisampleResolve;
			rp.depthAttachment.texture = ms, rp.depthAttachment.resolveTexture = into;
			rp.depthAttachment.resolveLevel = level, rp.depthAttachment.resolveSlice = slice;
			rp.depthAttachment.loadAction = MTLLoadActionClear, rp.depthAttachment.clearDepth = 1, rp.depthAttachment.storeAction = store;
			rp.depthAttachment.depthResolveFilter = (MTLMultisampleDepthResolveFilter)filter;
			if (withStencil) {
				rp.stencilAttachment.texture = ms, rp.stencilAttachment.resolveTexture = into;
				rp.stencilAttachment.resolveLevel = level, rp.stencilAttachment.resolveSlice = slice;
				rp.stencilAttachment.loadAction = MTLLoadActionClear, rp.stencilAttachment.clearStencil = 3, rp.stencilAttachment.storeAction = store;
				rp.stencilAttachment.stencilResolveFilter = (MTLMultisampleStencilResolveFilter)follow;
			}
			MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
			pd.vertexFunction = [lib newFunctionWithName:@"vtx"], pd.rasterSampleCount = samples;
			pd.depthAttachmentPixelFormat = f, pd.stencilAttachmentPixelFormat = withStencil ? f : MTLPixelFormatInvalid;
			MTLDepthStencilDescriptor *dd = [MTLDepthStencilDescriptor new];
			dd.depthCompareFunction = MTLCompareFunctionLess, dd.depthWriteEnabled = YES;
			dd.frontFaceStencil.depthStencilPassOperation = dd.backFaceStencil.depthStencilPassOperation = MTLStencilOperationReplace;
			id<MTLCommandBuffer> cb = [queue commandBuffer];
			id<MTLRenderCommandEncoder> re = [cb renderCommandEncoderWithDescriptor:rp];
			[re setRenderPipelineState:[device newRenderPipelineStateWithDescriptor:pd error:&error]];
			[re setDepthStencilState:[device newDepthStencilStateWithDescriptor:dd]];
			[re setStencilReferenceValue:200];
			[re drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
			if (late) {
				[re setDepthStoreAction:MTLStoreActionStoreAndMultisampleResolve];
				if (withStencil)
					[re setStencilStoreAction:MTLStoreActionStoreAndMultisampleResolve];
			}
			[re endEncoding];
			id<MTLBuffer> out[4];
			id<MTLComputeCommandEncoder> ce = [cb computeCommandEncoder];
			for (int i = 0; i < 4; i++) {
				out[i] = [device newBufferWithLength:W * H * (i < 2 ? 32 : 4) options:MTLResourceStorageModeShared];
				if (i % 2 && !withStencil)
					continue;
				id<MTLTexture> t = i < 2 ? ms : into;
				if (i % 2 || i == 2)
					t = [t newTextureViewWithPixelFormat:i % 2 ? MTLPixelFormatX32_Stencil8 : f textureType:i < 2 ? MTLTextureType2DMultisample : MTLTextureType2D
					                              levels:NSMakeRange(i < 2 ? 0 : level, 1) slices:NSMakeRange(i < 2 ? 0 : slice, 1)];
				[ce setComputePipelineState:[device newComputePipelineStateWithFunction:[lib newFunctionWithName:@[ @"samplesD", @"samplesS", @"oneD", @"oneS" ][i]] error:&error]];
				[ce setTexture:t atIndex:0];
				[ce setBuffer:out[i] offset:0 atIndex:0];
				[ce dispatchThreads:MTLSizeMake(W, H, 1) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
			}
			[ce endEncoding];
			[cb commit];
			[cb waitUntilCompleted];
			const float *sd = out[0].contents, *d = out[2].contents;
			const uint32_t *ss = out[1].contents, *s = out[3].contents;
			int badDepth = 0, badStencil = 0, mixed = 0, first = -1;
			for (int p = 0; p < W * H; p++, sd += 8, ss += 8) {
				float want = sd[0];
				BOOL differ = NO, right = NO;
				for (int k = 1; k < samples; k++) {
					differ |= sd[k] != sd[0];
					want = filter == 1 ? fminf(want, sd[k]) : filter == 2 ? fmaxf(want, sd[k]) : want;
				}
				for (int k = 0; k < (follow ? samples : 1); k++)   // (of samples equally deep, any)
					right |= s[p] == ss[k] && (!follow || sd[k] == want);
				mixed += differ;
				if (d[p] != want && !badDepth++)
					first = p;
				badStencil += withStencil && !right;
			}
			const BOOL ok = !cb.error && !badDepth && !badStencil && mixed > 1000;
			cases++, wrong += !ok;
			printf("%dx %-9s %-7s %-5s depth %-8s stencil %-14s %s", samples, withStencil ? "D32F_S8" : "D32F", (const char *[]){ "texture", "level", "slice" }[where],
			       late ? "late" : "", (const char *[]){ "sample 0", "min", "max" }[filter], !withStencil ? "-" : follow ? "depth's sample" : "sample 0", ok ? "ok" : "FAIL");
			if (!ok)
				printf("  depth %d wrong, stencil %d, of %d pixels, %d of them mixed; first at (%d, %d): %g %s", badDepth, badStencil, W * H, mixed, first % W, first / W,
				       first < 0 ? 0 : d[first], cb.error.localizedDescription.UTF8String ?: "");
			printf("\n");
		}
		printf("depth-resolve-probe: %d of %d cases wrong on %s\n", wrong, cases, device.name.UTF8String);
		return wrong != 0;
	}
}
