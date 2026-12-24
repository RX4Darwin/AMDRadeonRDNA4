// draw-scratch-probe: vertex and fragment shaders with a local array indexed at run time, which stays in scratch memory, every pixel checked
// against the CPU. Before, such a pipeline was made and its draws were left out. N entries of 4 bytes a lane; the last case needs more than
// the driver's ring gives a lane (RDNA4_MTLC_DRAW_SCRATCH) and must leave the target as it was cleared. Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/draw-scratch-probe.m -o draw-scratch-probe
#import <Metal/Metal.h>
#include <stdio.h>
#include <stdlib.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"struct V { float4 position [[position]]; float shift; };\n"
"static uint mixed(uint id, uint step) {\n"
"	thread uint a[N];\n"
"	for (uint i = 0; i < N; i++) a[i] = i;\n"
"	for (uint i = 0; i < N; i++) a[(i * step + id) % N] = id + i;\n"
"	uint s = 0;\n"
"	for (uint i = 0; i < N; i++) s += a[(i * 5 + id) % N] * (i + 1);\n"
"	return s;\n"
"}\n"
"vertex V vs(uint vid [[vertex_id]], constant uint &step [[buffer(0)]], constant uint *want [[buffer(1)]]) {\n"
"	V o;\n"
"	o.position = float4(float2((vid << 1) & 2, vid & 2) * 2 - 1, 0, 1);\n"
"	o.shift = mixed(vid + 1, step) == want[vid] ? 0 : 1000;\n"   // the vertex stage's own sums: wrong ones show in every pixel
"	return o;\n"
"}\n"
"fragment uint fs(V in [[stage_in]], constant uint &step [[buffer(0)]], constant uint &width [[buffer(1)]]) {\n"
"	const uint2 p = uint2(in.position.xy);\n"
"	return mixed(p.y * width + p.x, step) + uint(in.shift);\n"
"}\n";

static uint32_t mixed(uint32_t id, uint32_t step, uint32_t n) {
	uint32_t a[1024], s = 0;
	for (uint32_t i = 0; i < n; i++) a[i] = i;
	for (uint32_t i = 0; i < n; i++) a[(i * step + id) % n] = id + i;
	for (uint32_t i = 0; i < n; i++) s += a[(i * 5 + id) % n] * (i + 1);
	return s;
}

int main(void) {
	static const struct { uint32_t n, width, height; BOOL refused; } kCases[] = {
		{ 32, 64, 64, NO }, { 64, 1024, 1024, NO }, { 100, 1920, 1080, NO }, { 512, 64, 64, YES } };
	id<MTLDevice> device = MTLCreateSystemDefaultDevice();
	id<MTLCommandQueue> queue = [device newCommandQueue];
	int wrong = 0, cases = 0;
	for (size_t c = 0; c < sizeof kCases / sizeof kCases[0]; c++) @autoreleasepool {
		const uint32_t n = kCases[c].n, w = kCases[c].width, h = kCases[c].height, step = 3;
		cases++;
		NSError *error = nil;
		MTLCompileOptions *options = [MTLCompileOptions new];
		options.preprocessorMacros = @{ @"N" : @(n) };
		id<MTLLibrary> library = [device newLibraryWithSource:kSource options:options error:&error];
		MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
		pd.vertexFunction = [library newFunctionWithName:@"vs"], pd.fragmentFunction = [library newFunctionWithName:@"fs"];
		pd.colorAttachments[0].pixelFormat = MTLPixelFormatR32Uint;
		id<MTLRenderPipelineState> pipeline = library ? [device newRenderPipelineStateWithDescriptor:pd error:&error] : nil;
		MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR32Uint width:w height:h mipmapped:NO];
		td.usage = MTLTextureUsageRenderTarget, td.storageMode = MTLStorageModeShared;
		id<MTLTexture> target = [device newTextureWithDescriptor:td];
		if (!pipeline || !target) {
			if (kCases[c].refused) { printf("ok   %4u entries: refused\n", n); continue; }
			printf("FAIL %4u entries: %s\n", n, error.localizedDescription.UTF8String ?: "no target"), wrong++;
			continue;
		}
		MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
		pass.colorAttachments[0].texture = target;
		pass.colorAttachments[0].loadAction = MTLLoadActionClear, pass.colorAttachments[0].storeAction = MTLStoreActionStore;
		pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
		const uint32_t want[3] = { mixed(1, step, n), mixed(2, step, n), mixed(3, step, n) };
		id<MTLCommandBuffer> commands = [queue commandBuffer];
		id<MTLRenderCommandEncoder> e = [commands renderCommandEncoderWithDescriptor:pass];
		[e setRenderPipelineState:pipeline];
		[e setVertexBytes:&step length:4 atIndex:0], [e setVertexBytes:want length:sizeof want atIndex:1];
		[e setFragmentBytes:&step length:4 atIndex:0], [e setFragmentBytes:&w length:4 atIndex:1];
		[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
		[e endEncoding];
		dispatch_semaphore_t done = dispatch_semaphore_create(0);
		[commands addCompletedHandler:^(id<MTLCommandBuffer> b) { dispatch_semaphore_signal(done); }];
		[commands commit];
		if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC))) { printf("FAIL %4u entries: no answer in 10 s\n", n); return 1; }
		uint32_t *px = malloc(4ul * w * h);
		[target getBytes:px bytesPerRow:4ul * w fromRegion:MTLRegionMake2D(0, 0, w, h) mipmapLevel:0];
		uint32_t bad = 0, first = 0;
		for (uint32_t i = 0; i < w * h; i++)
			if (px[i] != (kCases[c].refused ? 0 : mixed(i, step, n)) && !bad++)
				first = i;
		const BOOL failed = bad || (commands.status != MTLCommandBufferStatusCompleted && !kCases[c].refused);
		printf("%s %4u entries, %ux%u: %u pixels wrong", failed ? "FAIL" : "ok  ", n, w, h, bad);
		if (bad) printf(", first %u: %u, not %u", first, px[first], kCases[c].refused ? 0 : mixed(first, step, n));
		printf("%s\n", kCases[c].refused ? " (left out)" : "");
		wrong += failed;
		free(px);
	}
	printf("%d of %d cases wrong\n", wrong, cases);
	return wrong != 0;
}
