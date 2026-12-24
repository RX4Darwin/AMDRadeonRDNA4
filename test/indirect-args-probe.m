// Indirect draws whose arguments a kernel writes just before them, as vkQuake's culling does: every draw has to see what the kernel wrote,
// also when the kernel is still running as the draw is taken up. Build: clang -fobjc-arc -O2 indirect-args-probe.m -framework Metal -framework Foundation
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

static NSString *const kSource = @"#include <metal_stdlib>\nusing namespace metal;\n"
	"kernel void clear(device uint *a [[buffer(0)]], uint i [[thread_position_in_grid]]) { a[i] = 0; }\n"
	// thread 0 of each draw's group works a while, then writes count, instances, start, (base vertex,) base instance
	"kernel void cull(device uint *a [[buffer(0)]], constant uint4 &c [[buffer(1)]], uint i [[thread_position_in_grid]]) {\n"
	"  uint x = i + 1; for (uint n = 0; n < c.y; n++) x = x * 1664525u + 1013904223u;\n"
	"  device uint *d = a + i * 5; d[1] = 1; d[2] = c.x ? 6 : i * 6; d[3] = c.x ? i * 6 : i; d[4] = i; d[0] = x == 7u ? 5 : 6; }\n"
	// draw i covers column i of the target, if its first index (6: past six that draw nothing), base vertex and base instance are right
	"vertex float4 vs(uint v [[vertex_id]], uint instance [[instance_id]], constant uint &draws [[buffer(0)]]) {\n"
	"  if (instance != v / 6) return float4(-2, -2, 0, 1);\n"
	"  const float2 q[6] = { {0,0},{1,0},{0,1},{1,0},{1,1},{0,1} }; float2 p = q[v % 6]; p.x = (p.x + float(v / 6)) / float(draws);\n"
	"  return float4(p * 2 - 1, 0, 1); }\n"
	"fragment float4 fs() { return float4(1); }\n";

int main(void)
{
	@autoreleasepool {
		id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
		NSError *err = nil;
		id<MTLLibrary> lib = [dev newLibraryWithSource:kSource options:nil error:&err];
		if (!lib)
			return printf("library: %s\n", err.description.UTF8String), 1;
		id<MTLComputePipelineState> clear = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"clear"] error:&err];
		id<MTLComputePipelineState> cull = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"cull"] error:&err];
		MTLRenderPipelineDescriptor *rd = [MTLRenderPipelineDescriptor new];
		rd.vertexFunction = [lib newFunctionWithName:@"vs"], rd.fragmentFunction = [lib newFunctionWithName:@"fs"];
		rd.colorAttachments[0].pixelFormat = MTLPixelFormatR8Unorm;
		id<MTLRenderPipelineState> draw = [dev newRenderPipelineStateWithDescriptor:rd error:&err];
		if (!clear || !cull || !draw)
			return printf("pipelines: %s\n", err.description.UTF8String), 1;
		enum { kDraws = 32, kRounds = 40 };
		id<MTLCommandQueue> queue = [dev newCommandQueue];
		MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR8Unorm width:kDraws height:4 mipmapped:NO];
		td.usage = MTLTextureUsageRenderTarget, td.storageMode = MTLStorageModePrivate;
		id<MTLTexture> target = [dev newTextureWithDescriptor:td];
		id<MTLBuffer> pixels = [dev newBufferWithLength:256 * 4 options:MTLResourceStorageModeShared];
		id<MTLBuffer> indices = [dev newBufferWithLength:12 * 4 options:MTLResourceStorageModeShared];
		for (uint32_t i = 0; i < 6; i++)
			((uint32_t *)indices.contents)[6 + i] = i;
		int wrong = 0, cases = 0;
		// (copied: the kernel writes another buffer, a blit copies it to the arguments')
		const struct { const char *name; MTLResourceOptions options; NSUInteger bytes; BOOL copied; } kinds[] = {
			{ "shared", MTLResourceStorageModeShared, kDraws * 20 },
			{ "private, small", MTLResourceStorageModePrivate, kDraws * 20 },
			{ "private, 4 MB", MTLResourceStorageModePrivate, 4 << 20 },
			{ "shared, copied", MTLResourceStorageModeShared, kDraws * 20, YES },
			{ "private, 4 MB, copied", MTLResourceStorageModePrivate, 4 << 20, YES },
		};
		for (size_t k = 0; k < sizeof kinds / sizeof *kinds; k++)
			for (uint32_t indexed = 0; indexed < 2; indexed++) {
				int missing = 0, frames = 0;
				for (int round = 0; round < kRounds; round++) {
					// (a new one each round: the last round's arguments would hide a draw taken up too early)
					id<MTLBuffer> args = [dev newBufferWithLength:kinds[k].bytes options:kinds[k].options];
					id<MTLBuffer> written = kinds[k].copied ? [dev newBufferWithLength:kinds[k].bytes options:kinds[k].options] : args;
					const uint32_t c[4] = { indexed, round % 2 ? 200000 : 2000 }, draws = kDraws;
					id<MTLCommandBuffer> cb = [queue commandBuffer];
					id<MTLComputeCommandEncoder> ce = [cb computeCommandEncoder];
					[ce setBuffer:written offset:0 atIndex:0];
					[ce setComputePipelineState:clear];
					[ce dispatchThreads:MTLSizeMake(kDraws * 5, 1, 1) threadsPerThreadgroup:MTLSizeMake(32, 1, 1)];
					[ce setComputePipelineState:cull];
					[ce setBytes:c length:sizeof c atIndex:1];
					[ce dispatchThreads:MTLSizeMake(kDraws, 1, 1) threadsPerThreadgroup:MTLSizeMake(32, 1, 1)];
					[ce endEncoding];
					if (written != args) {
						id<MTLBlitCommandEncoder> copy = [cb blitCommandEncoder];
						[copy copyFromBuffer:written sourceOffset:0 toBuffer:args destinationOffset:0 size:kDraws * 20];
						[copy endEncoding];
					}
					MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
					pass.colorAttachments[0].texture = target;
					pass.colorAttachments[0].loadAction = MTLLoadActionClear, pass.colorAttachments[0].storeAction = MTLStoreActionStore;
					id<MTLRenderCommandEncoder> re = [cb renderCommandEncoderWithDescriptor:pass];
					[re setRenderPipelineState:draw];
					[re setVertexBytes:&draws length:4 atIndex:0];
					for (uint32_t i = 0; i < kDraws; i++)
						if (indexed)
							[re drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexType:MTLIndexTypeUInt32 indexBuffer:indices indexBufferOffset:0
							           indirectBuffer:args indirectBufferOffset:i * 20];
						else
							[re drawPrimitives:MTLPrimitiveTypeTriangle indirectBuffer:args indirectBufferOffset:i * 20];
					[re endEncoding];
					id<MTLBlitCommandEncoder> be = [cb blitCommandEncoder];
					[be copyFromTexture:target sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(kDraws, 4, 1)
					           toBuffer:pixels destinationOffset:0 destinationBytesPerRow:256 destinationBytesPerImage:1024];
					[be endEncoding];
					[cb commit], [cb waitUntilCompleted];
					int lost = cb.status == MTLCommandBufferStatusCompleted ? 0 : kDraws;
					for (int i = 0; i < kDraws && !cb.error; i++)
						lost += ((const uint8_t *)pixels.contents)[256 + i] != 255;
					missing += lost, frames += lost > 0;
				}
				cases++, wrong += missing > 0;
				if (missing)
					printf("%s, %s: %d of %d draws missing, in %d of %d rounds\n", kinds[k].name, indexed ? "indexed" : "not indexed", missing,
					       kDraws * kRounds, frames, kRounds);
			}
		printf("indirect-args-probe: %d of %d cases wrong on %s\n", wrong, cases, dev.name.UTF8String);
		return wrong != 0;
	}
}
