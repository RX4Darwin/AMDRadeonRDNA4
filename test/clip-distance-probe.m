// [[clip_distance]]: what lies on a clip plane's negative side is not drawn. A quad over the whole target, 1 to 8 distances, each cutting one
// edge of it, with and without [[point_size]] beside them; and a draw without any after one with (its state must not stay).
// clang -fobjc-arc -O2 test/clip-distance-probe.m -framework Metal -framework Foundation -framework CoreGraphics
#import <Metal/Metal.h>
#include <stdio.h>
enum { N = 64 };

static NSString *source(int planes, int size)
{
	return [NSString stringWithFormat:@"#include <metal_stdlib>\nusing namespace metal;\n"
	        "struct Out { float4 p [[position]]; %s %s float4 colour; };\n"
	        "vertex Out v(uint i [[vertex_id]], constant float4 *plane [[buffer(0)]]) { Out o; float2 at(i & 1 ? 1 : -1, i & 2 ? 1 : -1); o.p = float4(at, 0.5, 1);"
	        " o.colour = float4(0, 1, 0, 1); %s %s return o; }\n"
	        "struct In { float4 colour; };\nfragment float4 f(In in [[stage_in]]) { return in.colour; }\n",
	        size ? "float s [[point_size]];" : "", planes ? [NSString stringWithFormat:@"float c [[clip_distance]] [%d];", planes].UTF8String : "",
	        size ? "o.s = 1;" : "", planes ? [NSString stringWithFormat:@"for (int k = 0; k < %d; k++) o.c[k] = dot(plane[k], o.p);", planes].UTF8String : ""];
}

int main(void)
{
	@autoreleasepool {
		id<MTLDevice> d = MTLCreateSystemDefaultDevice();
		id<MTLCommandQueue> q = [d newCommandQueue];
		// where x and y run over -1..1: the planes keep x > -0.5, x < 0.75, y > -0.25, y < 0.5, then tighter ones, then two corners
		const float planes[8][4] = { { 1, 0, 0, 0.5f }, { -1, 0, 0, 0.75f }, { 0, 1, 0, 0.25f }, { 0, -1, 0, 0.5f },
			                     { 1, 0, 0, 0.25f }, { -1, 0, 0, 0.5f }, { 1, 1, 0, 0.3f }, { -1, -1, 0, 0.6f } };
		int cases = 0, wrong = 0;
		for (int run = 0; run < 18; run++) {
			const int n = run % 9, size = run / 9;
			NSError *e = nil;
			id<MTLRenderPipelineState> pipe[2];
			for (int k = 0; k < 2; k++) {   // [1]: without distances, drawn after into the second half's target
				id<MTLLibrary> l = [d newLibraryWithSource:source(k ? 0 : n, size) options:nil error:&e];
				if (!l)
					return printf("no library: %s\n", e.localizedDescription.UTF8String), 2;
				MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
				pd.vertexFunction = [l newFunctionWithName:@"v"], pd.fragmentFunction = [l newFunctionWithName:@"f"];
				pd.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
				if (!(pipe[k] = [d newRenderPipelineStateWithDescriptor:pd error:&e]))
					return printf("no pipeline: %s\n", e.localizedDescription.UTF8String), 2;
			}
			id<MTLTexture> t[2];
			id<MTLCommandBuffer> cb = [q commandBuffer];
			for (int k = 0; k < 2; k++) {
				MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:N height:N mipmapped:NO];
				td.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead, td.storageMode = MTLStorageModeManaged;
				t[k] = [d newTextureWithDescriptor:td];
				MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor new];
				rp.colorAttachments[0].texture = t[k], rp.colorAttachments[0].loadAction = MTLLoadActionClear;
				rp.colorAttachments[0].storeAction = MTLStoreActionStore, rp.colorAttachments[0].clearColor = MTLClearColorMake(1, 0, 0, 1);
				id<MTLRenderCommandEncoder> r = [cb renderCommandEncoderWithDescriptor:rp];
				[r setRenderPipelineState:pipe[k]];
				[r setVertexBytes:planes length:sizeof(planes) atIndex:0];
				[r drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
				[r endEncoding];
				id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
				[b synchronizeResource:t[k]];
				[b endEncoding];
			}
			[cb commit], [cb waitUntilCompleted];
			for (int k = 0; k < 2; k++) {
				static uint8_t px[N][N][4];
				[t[k] getBytes:px bytesPerRow:N * 4 fromRegion:MTLRegionMake2D(0, 0, N, N) mipmapLevel:0];
				int bad = 0;
				for (int y = 0; y < N; y++)
					for (int x = 0; x < N; x++) {
						const float cx = (2 * x + 1.0f) / N - 1, cy = 1 - (2 * y + 1.0f) / N;
						int drawn = 1, edge = 0;
						for (int c = 0; c < (k ? 0 : n); c++) {
							const float at = planes[c][0] * cx + planes[c][1] * cy + planes[c][3];
							drawn &= at >= 0, edge |= fabsf(at) < 0.001f;
						}
						bad += !edge && (px[y][x][1] == 255) != drawn;
					}
				cases++, wrong += bad != 0;
				if (bad)
					printf("%d distances%s%s: %d pixels wrong\n", n, size ? ", a point size" : "", k ? ", the draw after" : "", bad);
			}
		}
		printf("%d of %d cases wrong\n", wrong, cases);
		return wrong != 0;
	}
}
