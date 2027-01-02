// A browser's way of drawing (issue 114): every frame writes its rectangles' data into the same few buffers again once the card is done with
// them, and draws striped rows over the last frame's surface. A pixel shader that reads the data of a frame before, in one shader engine's
// cache, gives 64x64 tiles of another row's colour, one in four.
//   clang -arch x86_64 -fobjc-arc -framework Metal -framework Foundation -framework IOSurface test/uniform-ring-probe.m -o uniform-ring-probe
// uniform-ring-probe [frames]: exit 0 when every pixel of every frame is right.
#import <IOSurface/IOSurface.h>
#import <Metal/Metal.h>

enum { W = 2560, H = 1408, kRow = 32, kRows = H / kRow, kFlight = 3, kSlot = 64 };

static NSString *const kSource = @"#include <metal_stdlib>\nusing namespace metal;\n"
	"struct R { float4 rect; float4 colour; float4 more[2]; };\n"
	"struct V { float4 p [[position]]; };\n"
	"vertex V v(uint i [[vertex_id]], constant R &r [[buffer(0)]]) {\n"
	"	float2 c = float2(i & 1, i >> 1); float2 p = mix(r.rect.xy, r.rect.zw, c); return { float4(p.x * 2 - 1, 1 - p.y * 2, 0, 1) }; }\n"
	"fragment float4 f(V in [[stage_in]], constant R &r [[buffer(0)]]) { return r.colour; }\n"
	"kernel void k(device uint *o [[buffer(0)]], uint i [[thread_position_in_grid]]) { o[i & 1023] += i; }\n";

typedef struct { float rect[4], colour[4], more[8]; } Row;

// The colour of a row in a frame, as bytes
static void colourOf(int frame, int row, uint8_t c[4]) { c[0] = (uint8_t)(frame * 7 + row), c[1] = (uint8_t)(row * 5), c[2] = (uint8_t)(frame * 3), c[3] = 255; }

int main(int argc, char **argv)
{
	@autoreleasepool {
		const int frames = argc > 1 ? atoi(argv[1]) : 300;
		id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
		id<MTLCommandQueue> queue = [dev newCommandQueue];
		NSError *why = nil;
		id<MTLLibrary> lib = [dev newLibraryWithSource:kSource options:nil error:&why];
		MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
		pd.vertexFunction = [lib newFunctionWithName:@"v"], pd.fragmentFunction = [lib newFunctionWithName:@"f"];
		pd.colorAttachments[0].pixelFormat = MTLPixelFormatBGRA8Unorm;
		id<MTLRenderPipelineState> draw = [dev newRenderPipelineStateWithDescriptor:pd error:&why];
		id<MTLComputePipelineState> kernel = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"k"] error:&why];
		if (!draw || !kernel) { printf("no pipeline: %s\n", why.localizedDescription.UTF8String); return 2; }
		IOSurfaceRef surface = IOSurfaceCreate((__bridge CFDictionaryRef)@{ (id)kIOSurfaceWidth : @(W), (id)kIOSurfaceHeight : @(H), (id)kIOSurfaceBytesPerElement : @4,
			(id)kIOSurfacePixelFormat : @(0x42475241u) });
		MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:W height:H mipmapped:NO];
		td.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
		td.storageMode = MTLStorageModeManaged;
		id<MTLTexture> onSurface = [dev newTextureWithDescriptor:td iosurface:surface plane:0];
		td.storageMode = MTLStorageModePrivate;
		id<MTLTexture> plain = [dev newTextureWithDescriptor:td];
		id<MTLBuffer> scratch = [dev newBufferWithLength:4096 options:0];
		long bad = 0;
		for (int variant = 0; variant < 24; variant++) {
			const int kind = variant % 3, flight = variant / 3 % 2 ? kFlight : 1;   // the data shared, managed, or copied into private memory
			const BOOL surfaceTarget = variant / 6 % 2, compute = variant / 12;      // ; a dispatch before each pass
			id<MTLTexture> target = surfaceTarget ? onSurface : plain;
			id<MTLBuffer> data[kFlight], staging[kFlight], back[kFlight];
			id<MTLCommandBuffer> running[kFlight] = {};
			for (int i = 0; i < kFlight; i++) {
				data[i] = [dev newBufferWithLength:kRows * sizeof(Row) options:kind == 0 ? MTLResourceStorageModeShared : kind == 1 ? MTLResourceStorageModeManaged : MTLResourceStorageModePrivate];
				staging[i] = [dev newBufferWithLength:kRows * sizeof(Row) options:0];
				back[i] = [dev newBufferWithLength:W * H * 4 options:0];
			}
			long wrong = 0;
			int first = -1;
			for (int frame = 0; frame < frames + flight; frame++) @autoreleasepool {
				const int s = frame % flight;
				if (running[s]) {   // that frame done: check it, its buffers are ours again
					[running[s] waitUntilCompleted];
					const uint8_t *p = back[s].contents;
					for (int row = 0; row < kRows; row++) {
						uint8_t c[4];
						colourOf(frame - flight, row, c);
						const uint32_t want = c[2] | c[1] << 8 | c[0] << 16 | 0xff000000u, *line = (const uint32_t *)p + (size_t)(row * kRow + kRow / 2) * W;
						for (int x = 0; x < W; x++)
							if (line[x] != want) {
								if (!wrong++)
									first = frame - flight, printf("  frame %d row %d x %d: %08x, wanted %08x\n", first, row, x, line[x], want);
							}
					}
					running[s] = nil;
				}
				if (frame >= frames)
					continue;
				Row *r = (Row *)(kind == 2 ? staging[s] : data[s]).contents;
				for (int row = 0; row < kRows; row++) {
					uint8_t c[4];
					colourOf(frame, row, c);
					r[row] = (Row){ { 0, row / (float)kRows, 1, (row + 1) / (float)kRows }, { c[0] / 255.f, c[1] / 255.f, c[2] / 255.f, 1 } };
				}
				if (kind == 1)
					[data[s] didModifyRange:NSMakeRange(0, data[s].length)];
				id<MTLCommandBuffer> cb = [queue commandBuffer];
				if (kind == 2) {
					id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
					[b copyFromBuffer:staging[s] sourceOffset:0 toBuffer:data[s] destinationOffset:0 size:data[s].length];
					[b endEncoding];
				}
				if (compute) {
					id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
					[e setComputePipelineState:kernel];
					[e setBuffer:scratch offset:0 atIndex:0];
					[e dispatchThreads:MTLSizeMake(4096, 1, 1) threadsPerThreadgroup:MTLSizeMake(64, 1, 1)];
					[e endEncoding];
				}
				MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor new];
				pass.colorAttachments[0].texture = target;
				pass.colorAttachments[0].loadAction = MTLLoadActionLoad;
				pass.colorAttachments[0].storeAction = MTLStoreActionStore;
				id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass];
				[e setRenderPipelineState:draw];
				[e setVertexBuffer:data[s] offset:0 atIndex:0];
				[e setFragmentBuffer:data[s] offset:0 atIndex:0];
				for (int row = 0; row < kRows; row++) {
					[e setVertexBufferOffset:row * sizeof(Row) atIndex:0];
					[e setFragmentBufferOffset:row * sizeof(Row) atIndex:0];
					[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
				}
				[e endEncoding];
				id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
				[b copyFromTexture:target sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(W, H, 1) toBuffer:back[s]
					destinationOffset:0 destinationBytesPerRow:W * 4 destinationBytesPerImage:W * H * 4];
				[b endEncoding];
				[cb commit];
				running[s] = cb;
			}
			static const char *const kinds[] = { "shared", "managed", "private" };
			printf("%-7s data, %d in flight, %s%s: %ld wrong%s\n", kinds[kind], flight, surfaceTarget ? "IOSurface" : "private target", compute ? ", a dispatch before" : "", wrong,
				wrong ? "" : " ok");
			bad += wrong;
		}
		printf("%s: %ld wrong pixels\n", bad ? "FAIL" : "PASS", bad);
		return bad != 0;
	}
}
