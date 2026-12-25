// Multisample resolves of every colour format a pass can resolve: each sample of a pixel gets a colour of its own, the pass resolves, and the
// result has to be the mean of the samples' (in linear light for sRGB, which the read gives), within the format's own steps.
// clang -fobjc-arc -framework Metal -framework Foundation resolve-format-probe.m -o resolve-format-probe
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <math.h>

enum { W = 65, H = 33 };
static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"vertex float4 vtx(uint i [[vertex_id]]) { return float4(i == 1 ? 3 : -1, i == 2 ? 3 : -1, 0, 1); }\n"
"fragment float4 frg(float4 at [[position]], uint s [[sample_id]], constant float &lowest [[buffer(0)]]) {\n"
"	const float4 c = fract(float4(uint(at.x) * 7 + s * 5, uint(at.y) * 11 + s * 3, uint(at.x) + uint(at.y) * 3 + s * 9, s * 13) / 16.0);\n"
"	return lowest < 0 ? c * 2 - 1 : c; }\n"
"kernel void one(texture2d<float> t [[texture(0)]], device float4 *o [[buffer(0)]], uint2 at [[thread_position_in_grid]]) { o[at.y * 65 + at.x] = t.read(at); }\n"
"kernel void all(texture2d_ms<float> t [[texture(0)]], device float4 *o [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {\n"
"	float4 sum = 0; for (uint s = 0; s < t.get_num_samples(); s++) sum += t.read(at, s); o[at.y * 65 + at.x] = sum / float(t.get_num_samples()); }\n";

int main(void)
{
	@autoreleasepool {
		id<MTLDevice> device = MTLCreateSystemDefaultDevice();
		id<MTLCommandQueue> queue = [device newCommandQueue];
		NSError *error = nil;
		id<MTLLibrary> lib = [device newLibraryWithSource:kSource options:nil error:&error];
		if (!lib)
			return printf("library: %s\n", error.localizedDescription.UTF8String), 2;
		id<MTLComputePipelineState> one = [device newComputePipelineStateWithFunction:[lib newFunctionWithName:@"one"] error:&error];
		id<MTLComputePipelineState> all = [device newComputePipelineStateWithFunction:[lib newFunctionWithName:@"all"] error:&error];
		// (step: what a channel may be off by)
		static const struct { const char *name; MTLPixelFormat format; int channels; float lowest, step; } kFormats[] = {
			{ "R8", MTLPixelFormatR8Unorm, 1, 0, 1 / 255.f }, { "RG8", MTLPixelFormatRG8Unorm, 2, 0, 1 / 255.f }, { "RGBA8", MTLPixelFormatRGBA8Unorm, 4, 0, 1 / 255.f },
			{ "BGRA8", MTLPixelFormatBGRA8Unorm, 4, 0, 1 / 255.f }, { "RGBA8 sRGB", MTLPixelFormatRGBA8Unorm_sRGB, 4, 0, .012f }, { "BGRA8 sRGB", MTLPixelFormatBGRA8Unorm_sRGB, 4, 0, .012f },
			{ "R8 snorm", MTLPixelFormatR8Snorm, 1, -1, 1 / 127.f }, { "RG8 snorm", MTLPixelFormatRG8Snorm, 2, -1, 1 / 127.f }, { "RGBA8 snorm", MTLPixelFormatRGBA8Snorm, 4, -1, 1 / 127.f },
			{ "R16", MTLPixelFormatR16Unorm, 1, 0, 1e-4f }, { "RG16", MTLPixelFormatRG16Unorm, 2, 0, 1e-4f }, { "RGBA16", MTLPixelFormatRGBA16Unorm, 4, 0, 1e-4f },
			{ "R16 snorm", MTLPixelFormatR16Snorm, 1, -1, 1e-4f }, { "RG16 snorm", MTLPixelFormatRG16Snorm, 2, -1, 1e-4f }, { "RGBA16 snorm", MTLPixelFormatRGBA16Snorm, 4, -1, 1e-4f },
			{ "R16F", MTLPixelFormatR16Float, 1, -1, 1e-3f }, { "RG16F", MTLPixelFormatRG16Float, 2, -1, 1e-3f }, { "RGBA16F", MTLPixelFormatRGBA16Float, 4, -1, 1e-3f },
			{ "RGB10A2", MTLPixelFormatRGB10A2Unorm, 3, 0, 1 / 1023.f }, { "BGR10A2", MTLPixelFormatBGR10A2Unorm, 3, 0, 1 / 1023.f },
			{ "RG11B10F", MTLPixelFormatRG11B10Float, 3, 0, 1 / 32.f },
			{ "R32F", MTLPixelFormatR32Float, 1, -1, 1e-5f }, { "RG32F", MTLPixelFormatRG32Float, 2, -1, 1e-5f }, { "RGBA32F", MTLPixelFormatRGBA32Float, 4, -1, 1e-5f },
		};
		int cases = 0, wrong = 0;
		for (int f = 0; f < (int)(sizeof kFormats / sizeof *kFormats); f++)
		for (int samples = 2; samples <= ([device supportsTextureSampleCount:8] ? 8 : 4); samples *= 2) @autoreleasepool {
			MTLTextureDescriptor *d = [MTLTextureDescriptor new];
			d.pixelFormat = kFormats[f].format, d.width = W, d.height = H, d.sampleCount = samples, d.textureType = MTLTextureType2DMultisample;
			d.storageMode = MTLStorageModePrivate, d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
			id<MTLTexture> ms = [device newTextureWithDescriptor:d];
			d.sampleCount = 1, d.textureType = MTLTextureType2D;
			id<MTLTexture> to = [device newTextureWithDescriptor:d];
			MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
			pd.vertexFunction = [lib newFunctionWithName:@"vtx"], pd.fragmentFunction = [lib newFunctionWithName:@"frg"], pd.rasterSampleCount = samples;
			pd.colorAttachments[0].pixelFormat = kFormats[f].format;
			error = nil;
			id<MTLRenderPipelineState> p = ms && to ? [device newRenderPipelineStateWithDescriptor:pd error:&error] : nil;
			cases++;
			if (!p) {
				printf("FAIL %s %dx: no %s %s\n", kFormats[f].name, samples, ms && to ? "pipeline" : "texture", error.localizedDescription.UTF8String ?: "");
				wrong++;
				continue;
			}
			id<MTLBuffer> out[2] = { [device newBufferWithLength:W * H * 16 options:MTLResourceStorageModeShared], [device newBufferWithLength:W * H * 16 options:MTLResourceStorageModeShared] };
			id<MTLCommandBuffer> cb = [queue commandBuffer];
			MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
			rp.colorAttachments[0].texture = ms, rp.colorAttachments[0].resolveTexture = to, rp.colorAttachments[0].loadAction = MTLLoadActionClear;
			rp.colorAttachments[0].storeAction = MTLStoreActionStoreAndMultisampleResolve;
			id<MTLRenderCommandEncoder> re = [cb renderCommandEncoderWithDescriptor:rp];
			[re setRenderPipelineState:p];
			[re setFragmentBytes:&kFormats[f].lowest length:4 atIndex:0];
			[re drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
			[re endEncoding];
			id<MTLComputeCommandEncoder> ce = [cb computeCommandEncoder];
			for (int k = 0; k < 2; k++) {
				[ce setComputePipelineState:k ? all : one];
				[ce setTexture:k ? ms : to atIndex:0];
				[ce setBuffer:out[k] offset:0 atIndex:0];
				[ce dispatchThreads:MTLSizeMake(W, H, 1) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
			}
			[ce endEncoding];
			[cb commit];
			[cb waitUntilCompleted];
			const float (*got)[4] = out[0].contents, (*mean)[4] = out[1].contents;
			int bad = 0, first = -1;
			for (int i = 0; i < W * H; i++) {
				BOOL off = NO;
				for (int c = 0; c < kFormats[f].channels; c++) {
					// what the shader gave each sample, so that samples all lost would not pass as their own mean
					float want = 0;
					for (int s = 0; s < samples; s++) {
						const int x = i % W, y = i / W, n[4] = { x * 7 + s * 5, y * 11 + s * 3, x + y * 3 + s * 9, s * 13 };
						const float v = (n[c] & 15) / 16.f;
						want += (kFormats[f].lowest < 0 ? v * 2 - 1 : v) / samples;
					}
					off |= !(fabsf(got[i][c] - want) <= kFormats[f].step * 1.01f);
				}
				if (off && !bad++)
					first = i;
			}
			if (bad || cb.error) {
				wrong++;
				printf("FAIL %s %dx: %d of %d pixels wrong", kFormats[f].name, samples, bad, W * H);
				if (first >= 0)
					printf("; (%d, %d): %g %g %g %g, its samples' mean %g %g %g %g", first % W, first / W, got[first][0], got[first][1], got[first][2], got[first][3],
					       mean[first][0], mean[first][1], mean[first][2], mean[first][3]);
				printf(" %s\n", cb.error.localizedDescription.UTF8String ?: "");
			}
		}
		printf("resolve-format-probe: %d of %d cases wrong on %s\n", wrong, cases, device.name.UTF8String);
		return wrong != 0;
	}
}
