// Events in the middle of one command buffer: the card hands the CPU a value and waits for its answer before it goes on (MLX does this).
// clang -fobjc-arc test/event-split-probe.m -framework Metal -framework Foundation -framework CoreGraphics
#import <Metal/Metal.h>

int main(void)
{
	@autoreleasepool {
		id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
		id<MTLCommandQueue> queue = [dev newCommandQueue], other = [dev newCommandQueue];
		NSError *why = nil;
		id<MTLLibrary> lib = [dev newLibraryWithSource:@"kernel void inc(device uint *v [[buffer(0)]], constant uint &n [[buffer(1)]]) { v[n + 1] = v[n] * 3 + 1; }" options:nil error:&why];
		id<MTLComputePipelineState> inc = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"inc"] error:&why];
		if (!inc)
			return NSLog(@"%@", why), 2;
		int wrong = 0;
		double slowest = 0;
		for (int round = 0; round < 50; round++) @autoreleasepool {
			id<MTLSharedEvent> toCpu = [dev newSharedEvent], toCard = [dev newSharedEvent];
			id<MTLBuffer> b = [dev newBufferWithLength:64 options:0];
			uint32_t *v = b.contents;
			v[0] = (uint32_t)round;
			void (^step)(id<MTLCommandBuffer>, uint32_t) = ^(id<MTLCommandBuffer> cb, uint32_t n) {
				id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
				[e setComputePipelineState:inc], [e setBuffer:b offset:0 atIndex:0], [e setBytes:&n length:4 atIndex:1];
				[e dispatchThreads:MTLSizeMake(1, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)], [e endEncoding];
			};
			// v1 = f(v0) on the card, v2 = v1 + 5 on the CPU, v3 = f(v2) on the card, v4 = f(v3) on another queue, v5 = f(v4)
			id<MTLCommandBuffer> cb = [queue commandBuffer], cb2 = [other commandBuffer];
			step(cb, 0);
			[cb encodeSignalEvent:toCpu value:1];
			[cb encodeWaitForEvent:toCard value:1];
			step(cb, 2);
			[cb encodeSignalEvent:toCpu value:2];
			[cb encodeWaitForEvent:toCard value:2];
			step(cb, 4);
			[cb2 encodeWaitForEvent:toCpu value:2];
			step(cb2, 3);
			[cb2 encodeSignalEvent:toCard value:2];
			dispatch_async(dispatch_get_global_queue(0, 0), ^{
				[toCpu waitUntilSignaledValue:1 timeoutMS:5000];
				v[2] = v[1] + 5;
				toCard.signaledValue = 1;
			});
			NSDate *t = [NSDate date];
			[cb commit], [cb2 commit], [cb waitUntilCompleted];
			slowest = fmax(slowest, -t.timeIntervalSinceNow);
			const uint32_t want = (((round * 3 + 1 + 5) * 3 + 1) * 3 + 1) * 3 + 1;
			if (v[5] != want)
				wrong++, printf("round %d: %u, not %u\n", round, v[5], want);
		}
		printf("event-split: %d of 50 wrong, the slowest round %.1f ms\n", wrong, slowest * 1e3);
		return wrong != 0;
	}
}
