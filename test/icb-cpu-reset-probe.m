// icb-cpu-reset-probe: commands of an indirect command buffer that a kernel encoded (metal_command_buffer), reset by the CPU: resetWithRange:
// and a command's own reset, on dispatches and draws, whether or not the CPU asked for the command before. What still runs is compared with
// what is left; every command adds 1 to its element or pixel, so one that runs though it was reset, or twice, shows. Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/icb-cpu-reset-probe.m -o icb-cpu-reset-probe
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

enum { N = 256, kSide = 16 };   // commands; a pixel each

static NSString *const kSource = @"#include <metal_stdlib>\n#include <metal_command_buffer>\nusing namespace metal;\n"
"struct A { command_buffer cb [[id(0)]]; compute_pipeline_state kernel_ [[id(1)]]; render_pipeline_state draw [[id(2)]]; };\n"
"kernel void one(device uint *o [[buffer(0)]]) { *o += 1; }\n"
"struct V { float4 at [[position]]; float size [[point_size]]; };\n"
"vertex V vs(uint i [[instance_id]]) { return { float4((i % 16 + 0.5) / 8 - 1, 1 - (i / 16 + 0.5) / 8, 0, 1), 1 }; }\n"
"fragment float4 fs() { return 1; }\n"
"kernel void dispatches(device A &a [[buffer(0)]], device uint *o [[buffer(1)]], uint i [[thread_position_in_grid]]) {\n"
"  compute_command c(a.cb, i); c.set_compute_pipeline_state(a.kernel_); c.set_kernel_buffer(o + i, 0);\n"
"  c.concurrent_dispatch_threads(uint3(1), uint3(1)); }\n"
"kernel void draws(device A &a [[buffer(0)]], uint i [[thread_position_in_grid]]) {\n"
"  render_command c(a.cb, i); c.set_render_pipeline_state(a.draw); c.draw_primitives(primitive_type::point, 0, 1, 1, i); }\n";

static id<MTLDevice> dev;
static id<MTLCommandQueue> queue;
static id<MTLLibrary> lib;
static id<MTLComputePipelineState> gOne;
static id<MTLRenderPipelineState> gDraw;
static int gRun, gWrong;

static NSString *finish(id<MTLCommandBuffer> cb)
{
	[cb commit];
	[cb waitUntilCompleted];
	return cb.error ? [NSString stringWithFormat:@"the command buffer failed: %@", cb.error.localizedDescription] : nil;
}

// Encodes all the commands by a kernel
static NSString *encode(id<MTLIndirectCommandBuffer> icb, BOOL draws, id<MTLBuffer> out)
{
	NSError *e = nil;
	id<MTLFunction> f = [lib newFunctionWithName:draws ? @"draws" : @"dispatches"];
	id<MTLComputePipelineState> p = [dev newComputePipelineStateWithFunction:f error:&e];
	if (!p)
		return e.localizedDescription ?: @"no pipeline";
	id<MTLArgumentEncoder> a = [f newArgumentEncoderWithBufferIndex:0];
	id<MTLBuffer> arguments = [dev newBufferWithLength:a.encodedLength options:MTLResourceStorageModeShared];
	[a setArgumentBuffer:arguments offset:0];
	[a setIndirectCommandBuffer:icb atIndex:0];
	[a setComputePipelineState:gOne atIndex:1];
	[a setRenderPipelineState:gDraw atIndex:2];
	id<MTLCommandBuffer> cb = [queue commandBuffer];
	id<MTLComputeCommandEncoder> c = [cb computeCommandEncoder];
	[c setComputePipelineState:p];
	[c setBuffer:arguments offset:0 atIndex:0];
	[c setBuffer:out offset:0 atIndex:1];
	[c useResource:icb usage:MTLResourceUsageWrite];
	[c dispatchThreads:MTLSizeMake(N, 1, 1) threadsPerThreadgroup:MTLSizeMake(32, 1, 1)];
	[c endEncoding];
	return finish(cb);
}

// Executes them all and compares: command i ran once if left(i), else not
static NSString *execute(id<MTLIndirectCommandBuffer> icb, BOOL draws, id<MTLBuffer> out, BOOL (^left)(int))
{
	memset(out.contents, 0, out.length);
	id<MTLCommandBuffer> cb = [queue commandBuffer];
	id<MTLBuffer> back = out;
	if (draws) {
		MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR32Float width:kSide height:kSide mipmapped:NO];
		d.usage = MTLTextureUsageRenderTarget, d.storageMode = MTLStorageModePrivate;
		id<MTLTexture> t = [dev newTextureWithDescriptor:d];
		MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
		pass.colorAttachments[0].texture = t;
		pass.colorAttachments[0].loadAction = MTLLoadActionClear;
		pass.colorAttachments[0].storeAction = MTLStoreActionStore;
		id<MTLRenderCommandEncoder> r = [cb renderCommandEncoderWithDescriptor:pass];
		[r executeCommandsInBuffer:icb withRange:NSMakeRange(0, N)];
		[r endEncoding];
		id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
		back = [dev newBufferWithLength:kSide * 256 options:MTLResourceStorageModeShared];
		[b copyFromTexture:t sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(kSide, kSide, 1)
		          toBuffer:back destinationOffset:0 destinationBytesPerRow:256 destinationBytesPerImage:kSide * 256];
		[b endEncoding];
	} else {
		id<MTLComputeCommandEncoder> c = [cb computeCommandEncoder];
		[c useResource:out usage:MTLResourceUsageRead | MTLResourceUsageWrite];
		[c executeCommandsInBuffer:icb withRange:NSMakeRange(0, N)];
		[c endEncoding];
	}
	NSString *why = finish(cb);
	int wrong = 0, first = -1;
	for (int i = 0; i < N && !why; i++) {
		const float got = draws ? ((float *)((uint8_t *)back.contents + 256 * (i / kSide)))[i % kSide] : ((uint32_t *)back.contents)[i];
		if (got != (left(i) ? 1 : 0) && !wrong++)
			first = i;
	}
	return why ?: wrong ? [NSString stringWithFormat:@"%d commands wrong, the first %d, which %s run", wrong, first, left(first) ? "did not" : "should not have"] : nil;
}

// `asked`: the CPU asks for each command before the kernel encodes them; `reset`: what the CPU resets then; `left`: what stays
static void check(NSString *name, BOOL draws, BOOL asked, void (^reset)(id<MTLIndirectCommandBuffer>), BOOL (^left)(int))
{
	MTLIndirectCommandBufferDescriptor *d = [MTLIndirectCommandBufferDescriptor new];
	d.commandTypes = draws ? MTLIndirectCommandTypeDraw : MTLIndirectCommandTypeConcurrentDispatchThreads;
	d.inheritBuffers = d.inheritPipelineState = NO;
	d.maxKernelBufferBindCount = d.maxVertexBufferBindCount = 1;
	id<MTLIndirectCommandBuffer> icb = [dev newIndirectCommandBufferWithDescriptor:d maxCommandCount:N options:MTLResourceStorageModeShared];
	id<MTLBuffer> out = [dev newBufferWithLength:4 * N options:MTLResourceStorageModeShared];
	for (int i = 0; asked && i < N; i++)
		(void)(draws ? (id)[icb indirectRenderCommandAtIndex:i] : (id)[icb indirectComputeCommandAtIndex:i]);
	NSString *why = icb ? encode(icb, draws, out) : @"no indirect command buffer";
	why = why ?: execute(icb, draws, out, ^BOOL(int i) { return YES; });
	if (!why) {
		reset(icb);
		why = execute(icb, draws, out, left);
	}
	if (!why && (why = encode(icb, draws, out) ?: execute(icb, draws, out, ^BOOL(int i) { return YES; })))
		why = [@"encoded again: " stringByAppendingString:why];
	gRun++, gWrong += why != nil;
	printf("%s %s, %s%s%s%s\n", why ? "FAIL" : "ok  ", draws ? "draws" : "dispatches", name.UTF8String, asked ? ", asked for before" : "", why ? ": " : "", why.UTF8String ?: "");
}

int main(void)
{
	@autoreleasepool {
		alarm(60);
		dev = MTLCreateSystemDefaultDevice(), queue = [dev newCommandQueue];
		NSError *e = nil;
		lib = [dev newLibraryWithSource:kSource options:nil error:&e];
		MTLComputePipelineDescriptor *c = [MTLComputePipelineDescriptor new];
		c.computeFunction = [lib newFunctionWithName:@"one"];
		c.supportIndirectCommandBuffers = YES;
		gOne = lib ? [dev newComputePipelineStateWithDescriptor:c options:0 reflection:nil error:&e] : nil;
		MTLRenderPipelineDescriptor *r = [MTLRenderPipelineDescriptor new];
		r.vertexFunction = [lib newFunctionWithName:@"vs"], r.fragmentFunction = [lib newFunctionWithName:@"fs"];
		r.colorAttachments[0].pixelFormat = MTLPixelFormatR32Float;
		r.colorAttachments[0].blendingEnabled = YES;
		r.colorAttachments[0].sourceRGBBlendFactor = r.colorAttachments[0].destinationRGBBlendFactor = MTLBlendFactorOne;
		r.supportIndirectCommandBuffers = YES;
		gDraw = gOne ? [dev newRenderPipelineStateWithDescriptor:r error:&e] : nil;
		if (!gDraw) {
			printf("no library or pipeline: %s\n", e.localizedDescription.UTF8String ?: "");
			return 1;
		}
		printf("%s\n", dev.name.UTF8String);
		for (int draws = 0; draws < 2; draws++)
			for (int asked = 0; asked < 2; asked++) @autoreleasepool {
				check(@"a range reset", draws, asked, ^(id<MTLIndirectCommandBuffer> b) { [b resetWithRange:NSMakeRange(50, 101)]; },
				      ^BOOL(int i) { return i < 50 || i > 150; });
				check(@"all reset", draws, asked, ^(id<MTLIndirectCommandBuffer> b) { [b resetWithRange:NSMakeRange(0, N)]; }, ^BOOL(int i) { return NO; });
				check(@"the last one reset", draws, asked, ^(id<MTLIndirectCommandBuffer> b) { [b resetWithRange:NSMakeRange(N - 1, 1)]; },
				      ^BOOL(int i) { return i < N - 1; });
				check(@"every third reset by itself", draws, asked, ^(id<MTLIndirectCommandBuffer> b) {
					for (int i = 0; i < N; i += 3)
						if (draws)
							[[b indirectRenderCommandAtIndex:i] reset];
						else
							[[b indirectComputeCommandAtIndex:i] reset];
				}, ^BOOL(int i) { return i % 3 != 0; });
			}
		printf("%d of %d cases wrong\n", gWrong, gRun);
	}
	return gWrong != 0;
}
