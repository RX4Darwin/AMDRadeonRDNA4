// Function pointers in compute kernels: visible function tables filled with the handles of a pipeline's linked functions. Several functions
// and signatures, functions chosen per thread, a table changed between command buffers, one function in several entries, two tables in one
// kernel, setFunctions:withRange: and the encoder's array setter, tables passed on to a function, kept by a command buffer and swapped
// between dispatches of one encoder, pipelines without tables, and what is refused: a table in an argument buffer or a fragment function.
// Binary archives: one that holds the kernel without linked functions must not answer for the kernel with them. Results against the CPU's.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/function-table-probe.m \
//         -o function-table-probe
// The last cases call through empty entries, past a table's end, through no table and through another pipeline's, which Metal leaves
// undefined: they run on this driver only, where such a call does nothing and returns zeros. With PROBE_SCRATCH=1 in the environment it
// also calls a function whose local array is in scratch memory (only where the kext runs such kernels).
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

static NSString *const kSource = @""
"#include <metal_stdlib>\n"
"using namespace metal;\n"
"using F = float(float, float);\n"
"[[visible]] float add(float a, float b) { return a + b; }\n"
"[[visible]] float sub(float a, float b) { return a - b; }\n"
"[[visible]] float mul(float a, float b) { return a * b; }\n"
"[[visible]] float loop(float a, float b) { for (int i = 0; i < (int(b) & 7); i++) a = a * 2 + 1; return a; }\n"
"[[visible]] float big(float a, float b) { float t[64]; for (int i = 0; i < 64; i++) t[i] = a + i; t[int(a) & 63] = b;\n"
"	float s = 0; for (int i = 0; i < 64; i++) s += t[(i * int(b)) & 63]; return s; }\n"
"using I = uint(uint, constant uint *);\n"
"[[visible]] uint look(uint i, constant uint *k) { return k[i & 3] + i; }\n"
"[[visible]] uint flip(uint i, constant uint *k) { return ~i ^ k[0]; }\n"
"[[visible]] uint lanes(uint i, constant uint *k) { return simd_sum(1u); }\n"
"[[visible]] uint lanes2(uint i, constant uint *k) { return 100 + simd_sum(1u); }\n"
"struct S { float3 v; uint n; };\n"
"using G = S(S, float);\n"
"[[visible]] S grow(S s, float f) { s.v *= f; s.n += 1; return s; }\n"
"[[visible]] S turn(S s, float f) { s.v = s.v.zxy; s.n = uint(f); return s; }\n"
"using P = void(device uint *, uint);\n"
"[[visible]] void three(device uint *o, uint i) { o[i] = i * 3; }\n"
"[[visible]] void count(device uint *o, uint i) { atomic_fetch_add_explicit((device atomic_uint *)o + (i & 7), 1, memory_order_relaxed); }\n"
"using N = float(float, visible_function_table<F>);\n"
"[[visible]] float nest(float a, visible_function_table<F> t) { return t[0](a, 3) + t[1](a, 2); }\n"
"struct A { visible_function_table<F> t; };\n"
"kernel void pick(device float *out [[buffer(0)]], visible_function_table<F> t [[buffer(1)]], constant uint2 &n [[buffer(2)]],\n"
"	uint i [[thread_position_in_grid]]) { out[i] = t[n.x + i % n.y](float(i), float(i & 15)); }\n"
"kernel void two(device float *out [[buffer(0)]], visible_function_table<F> t [[buffer(1)]], visible_function_table<F> u [[buffer(2)]],\n"
"	uint i [[thread_position_in_grid]]) { out[i] = u[i & 1](t[(i >> 1) & 1](float(i), 5), 3); }\n"
"kernel void either(device float *out [[buffer(0)]], visible_function_table<F> t [[buffer(1)]], visible_function_table<F> u [[buffer(2)]],\n"
"	uint i [[thread_position_in_grid]]) { visible_function_table<F> w = i & 4 ? t : u; out[i] = w[i & 1](float(i), 2); }\n"
"kernel void ints(device uint *out [[buffer(0)]], visible_function_table<I> t [[buffer(1)]], constant uint *k [[buffer(2)]],\n"
"	uint i [[thread_position_in_grid]]) { out[i] = t[i & 1](i, k); }\n"
"kernel void structs(device S *s [[buffer(0)]], visible_function_table<G> t [[buffer(1)]], uint i [[thread_position_in_grid]]) {\n"
"	s[i] = t[i % 3 == 0](s[i], 4); }\n"
"kernel void writes(device uint *out [[buffer(0)]], visible_function_table<P> t [[buffer(1)]], constant uint &which [[buffer(2)]],\n"
"	uint i [[thread_position_in_grid]]) { t[which](out, i); }\n"
"kernel void nested(device float *out [[buffer(0)]], visible_function_table<F> t [[buffer(1)]], visible_function_table<N> u [[buffer(2)]],\n"
"	uint i [[thread_position_in_grid]]) { out[i] = u[0](float(i), t); }\n"
"kernel void tested(device float *out [[buffer(0)]], visible_function_table<F> t [[buffer(1)]], uint i [[thread_position_in_grid]]) {\n"
"	auto f = t[i & 1]; out[i] = f == nullptr ? -1 : f(float(i), 1); }\n"
"kernel void plain(device float *out [[buffer(0)]], uint i [[thread_position_in_grid]]) { out[i] = float(i) * 2; }\n"
"kernel void inside(device float *out [[buffer(0)]], constant A &a [[buffer(1)]], uint i [[thread_position_in_grid]]) { out[i] = a.t[0](1, 2); }\n"
"vertex float4 vs(uint i [[vertex_id]]) { return float4(float(i & 1) * 4 - 1, float(i >> 1) * 4 - 1, 0, 1); }\n"
"fragment float4 fs(visible_function_table<F> t [[buffer(0)]]) { return t[0](1, 2); }\n";

enum { kThreads = 1024 };   // (every buffer a kernel writes holds as many of its elements)
static id<MTLDevice> device;
static id<MTLLibrary> library;
static id<MTLCommandQueue> queue;
static int cases, failed;

static void check(int ok, NSString *what)
{
	printf("%s %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
	fflush(stdout);
	cases++, failed += !ok;
}

static id<MTLFunction> function(NSString *name) { return [library newFunctionWithName:name]; }

static MTLComputePipelineDescriptor *describe(NSString *kernel, NSArray<NSString *> *linked)
{
	MTLComputePipelineDescriptor *d = [MTLComputePipelineDescriptor new];
	d.computeFunction = function(kernel);
	NSMutableArray *functions = [NSMutableArray array];
	for (NSString *name in linked)
		[functions addObject:function(name)];
	if (functions.count) {
		d.linkedFunctions = [MTLLinkedFunctions linkedFunctions];
		d.linkedFunctions.functions = functions;
	}
	return d;
}

static id<MTLComputePipelineState> pipeline(NSString *kernel, NSArray<NSString *> *linked)
{
	NSError *error = nil;
	id<MTLComputePipelineState> p = [device newComputePipelineStateWithDescriptor:describe(kernel, linked) options:0 reflection:nil error:&error];
	if (!p)
		printf("     %s: %s\n", kernel.UTF8String, error.localizedDescription.UTF8String ?: "no pipeline and no error");
	return p;
}

static id<MTLVisibleFunctionTable> emptyTable(id<MTLComputePipelineState> p, NSUInteger count)
{
	MTLVisibleFunctionTableDescriptor *d = [MTLVisibleFunctionTableDescriptor visibleFunctionTableDescriptor];
	d.functionCount = count;
	return [p newVisibleFunctionTableWithDescriptor:d];
}

static id<MTLVisibleFunctionTable> table(id<MTLComputePipelineState> p, NSArray<NSString *> *names)
{
	id<MTLVisibleFunctionTable> t = emptyTable(p, names.count);
	for (NSUInteger i = 0; i < names.count; i++)
		[t setFunction:[p functionHandleWithFunction:function(names[i])] atIndex:i];
	return t;
}

static id<MTLBuffer> filled(NSUInteger bytes)
{
	id<MTLBuffer> b = [device newBufferWithLength:bytes options:MTLResourceStorageModeShared];
	memset(b.contents, 0xee, bytes);
	return b;
}

// Runs what `encode` encodes; NO if it does not finish within 5 s or fails
static BOOL run(void (^encode)(id<MTLComputeCommandEncoder>))
{
	@autoreleasepool {
		id<MTLCommandBuffer> cb = [queue commandBuffer];
		id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
		encode(e);
		[e endEncoding];
		dispatch_semaphore_t done = dispatch_semaphore_create(0);
		[cb addCompletedHandler:^(id<MTLCommandBuffer> b) { dispatch_semaphore_signal(done); }];
		[cb commit];
		if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC))) {
			printf("FAIL a command buffer did not finish in 5 s: stopped\n");
			exit(1);   // (nothing more for a card that may hang)
		}
		if (cb.status != MTLCommandBufferStatusCompleted)
			printf("     %s\n", cb.error.localizedDescription.UTF8String ?: "not completed");
		return cb.status == MTLCommandBufferStatusCompleted;
	}
}

static void go(id<MTLComputeCommandEncoder> e, id<MTLComputePipelineState> p)
{
	[e setComputePipelineState:p];
	[e dispatchThreads:MTLSizeMake(kThreads, 1, 1) threadsPerThreadgroup:MTLSizeMake(64, 1, 1)];
}

// The functions as the CPU has them, by name; a name of none: 0
static float call(NSString *name, float a, float b)
{
	if ([name isEqualToString:@"add"]) return a + b;
	if ([name isEqualToString:@"sub"]) return a - b;
	if ([name isEqualToString:@"mul"]) return a * b;
	if ([name isEqualToString:@"loop"]) {
		for (int i = 0; i < ((int)b & 7); i++)
			a = a * 2 + 1;
		return a;
	}
	if ([name isEqualToString:@"big"]) {
		float t[64], s = 0;
		for (int i = 0; i < 64; i++)
			t[i] = a + i;
		t[(int)a & 63] = b;
		for (int i = 0; i < 64; i++)
			s += t[(i * (int)b) & 63];
		return s;
	}
	return 0;
}

static int same(id<MTLBuffer> out, float (^expected)(uint32_t))
{
	const float *f = out.contents;
	for (uint32_t i = 0; i < kThreads; i++)
		if (f[i] != expected(i)) {
			printf("     thread %u: %g, not %g\n", i, f[i], expected(i));
			return 0;
		}
	return 1;
}

// `pick` over the table's entries first .. first + count - 1, whose functions are `names` (from entry `first`)
static int picks(id<MTLComputePipelineState> p, id<MTLVisibleFunctionTable> t, uint32_t first, uint32_t count, NSArray<NSString *> *names)
{
	if (!p)
		return 0;
	id<MTLBuffer> out = filled(4 * kThreads);
	const uint64_t n = (uint64_t)count << 32 | first;   // (the kernel's uint2)
	const BOOL ran = run(^(id<MTLComputeCommandEncoder> e) {
		[e setBuffer:out offset:0 atIndex:0];
		[e setVisibleFunctionTable:t atBufferIndex:1];
		[e setBytes:&n length:sizeof n atIndex:2];
		go(e, p);
	});
	return ran && same(out, ^float(uint32_t i) { return call(names[i % count], i, i & 15); });
}

int main(void)
{
	@autoreleasepool {
		if (!(device = MTLCreateSystemDefaultDevice()))
			return 1;
		NSError *error = nil;
		library = [device newLibraryWithSource:kSource options:nil error:&error];
		queue = [device newCommandQueue];
		if (!library || !queue) {
			printf("no library: %s\n", error.localizedDescription.UTF8String);
			return 1;
		}
		const BOOL ours = [NSStringFromClass([(id)device class]) hasPrefix:@"RDNA4MTL"];
		check([device supportsFunctionPointers], @"the device supports function pointers");
		if (ours)
			check(![(id)device supportsFunctionPointersFromRender], @"but not in render stages");

		// a pipeline without tables, plain and with functions it does not use
		for (NSArray *linked in @[ @[], @[ @"add" ] ]) {
			id<MTLComputePipelineState> p = pipeline(@"plain", linked);
			id<MTLBuffer> out = filled(4 * kThreads);
			check(p && run(^(id<MTLComputeCommandEncoder> e) { [e setBuffer:out offset:0 atIndex:0]; go(e, p); }) &&
			      same(out, ^float(uint32_t i) { return i * 2.0f; }), linked.count ? @"a kernel that does not call its linked function" : @"a kernel without tables");
		}

		NSArray<NSString *> *all = @[ @"add", @"sub", @"mul", @"loop" ];
		id<MTLComputePipelineState> pick = pipeline(@"pick", all);
		check(pick != nil, @"a pipeline with four linked functions");
		id<MTLFunctionHandle> handle = [pick functionHandleWithFunction:function(@"mul")];
		check([handle.name isEqualToString:@"mul"] && handle.functionType == MTLFunctionTypeVisible && handle.device == device, @"a function's handle");
		check(pick && ![pick functionHandleWithFunction:function(@"look")], @"no handle for a function that is not linked");
		id<MTLVisibleFunctionTable> t = table(pick, all);
		check(t != nil, @"a table of four entries");
		for (uint32_t i = 0; i < 4; i++)
			check(picks(pick, t, i, 1, @[ all[i] ]), [NSString stringWithFormat:@"entry %u for all threads: %@", i, all[i]]);
		check(picks(pick, t, 0, 4, all), @"four functions, chosen per thread");
		check(picks(pick, t, 1, 3, @[ @"sub", @"mul", @"loop" ]), @"three of them, chosen per thread");

		// changed once the command buffers that used it are done
		[t setFunction:handle atIndex:0];
		check(picks(pick, t, 0, 4, @[ @"mul", @"sub", @"mul", @"loop" ]), @"an entry changed; one function in two entries");
		id<MTLFunctionHandle> range[2] = { [pick functionHandleWithFunction:function(@"loop")], [pick functionHandleWithFunction:function(@"add")] };
		if (range[0] && range[1])
			[t setFunctions:range withRange:NSMakeRange(1, 2)];
		check(picks(pick, t, 0, 4, @[ @"mul", @"loop", @"add", @"loop" ]), @"setFunctions:withRange:");
		NSMutableArray<NSString *> *many = [NSMutableArray array];
		for (int i = 0; i < 1000; i++)
			[many addObject:all[(i * 7 + i / 5) % 4]];
		check(picks(pick, table(pick, many), 0, 1000, many), @"a table of 1000 entries");

		// two tables; the encoder's array setter; one table or the other, per thread
		id<MTLComputePipelineState> two = pipeline(@"two", all), either = pipeline(@"either", all);
		for (int arrays = 0; arrays < 2; arrays++) {
			id<MTLVisibleFunctionTable> a = table(two, @[ @"add", @"mul" ]), b = table(two, @[ @"sub", @"loop" ]);
			id<MTLBuffer> out = filled(4 * kThreads);
			check(two && a && b && run(^(id<MTLComputeCommandEncoder> e) {
				[e setBuffer:out offset:0 atIndex:0];
				if (arrays) {
					const id<MTLVisibleFunctionTable> ab[2] = { a, b };
					[e setVisibleFunctionTables:ab withBufferRange:NSMakeRange(1, 2)];
				} else {
					[e setVisibleFunctionTable:a atBufferIndex:1];
					[e setVisibleFunctionTable:b atBufferIndex:2];
				}
				go(e, two);
			}) && same(out, ^float(uint32_t i) { return call(i & 1 ? @"loop" : @"sub", call(i & 2 ? @"mul" : @"add", i, 5), 3); }),
			      arrays ? @"two tables, set as an array" : @"two tables");
		}
		{
			id<MTLVisibleFunctionTable> a = table(either, @[ @"add", @"mul" ]), b = table(either, @[ @"sub", @"loop" ]);
			id<MTLBuffer> out = filled(4 * kThreads);
			check(either && a && b && run(^(id<MTLComputeCommandEncoder> e) {
				[e setBuffer:out offset:0 atIndex:0];
				[e setVisibleFunctionTable:a atBufferIndex:1];
				[e setVisibleFunctionTable:b atBufferIndex:2];
				go(e, either);
			}) && same(out, ^float(uint32_t i) { return call(i & 4 ? (i & 1 ? @"mul" : @"add") : (i & 1 ? @"loop" : @"sub"), i, 2); }),
			      @"the table itself chosen per thread");
		}

		// two dispatches of one encoder, a table each; the app gives its tables up before the command buffer runs
		if (pick) {
			id<MTLBuffer> out[2] = { filled(4 * kThreads), filled(4 * kThreads) };
			__strong id<MTLBuffer> *const outs = out;
			const uint64_t n = 2ull << 32;
			const BOOL ran = run(^(id<MTLComputeCommandEncoder> e) {
				[e setBytes:&n length:sizeof n atIndex:2];
				for (int i = 0; i < 2; i++) {
					@autoreleasepool {
						[e setBuffer:outs[i] offset:0 atIndex:0];
						[e setVisibleFunctionTable:table(pick, i ? @[ @"mul", @"loop" ] : @[ @"sub", @"add" ]) atBufferIndex:1];
						go(e, pick);
					}
				}
			});
			check(ran && same(out[0], ^float(uint32_t i) { return call(i & 1 ? @"add" : @"sub", i, i & 15); }) &&
			      same(out[1], ^float(uint32_t i) { return call(i & 1 ? @"loop" : @"mul", i, i & 15); }), @"a table each for two dispatches, kept by the command buffer");
		} else {
			check(0, @"a table each for two dispatches, kept by the command buffer");
		}

		// other signatures
		static const uint32_t k[4] = { 7, 100, 1000, 0x80000000u };
		const uint32_t *const constants = k;
		for (int lanes = 0; lanes < 2; lanes++) {
			id<MTLComputePipelineState> p = pipeline(@"ints", lanes ? @[ @"lanes", @"lanes2" ] : @[ @"add", @"look", @"flip" ]);
			id<MTLVisibleFunctionTable> of = table(p, lanes ? @[ @"lanes", @"lanes2" ] : @[ @"look", @"flip" ]);
			id<MTLBuffer> out = filled(4 * kThreads);
			int ok = p && of && run(^(id<MTLComputeCommandEncoder> e) {
				[e setBuffer:out offset:0 atIndex:0];
				[e setVisibleFunctionTable:of atBufferIndex:1];
				[e setBytes:constants length:16 atIndex:2];
				go(e, p);
			});
			const uint32_t half = (uint32_t)p.threadExecutionWidth / 2;
			for (uint32_t i = 0; ok && i < kThreads; i++) {
				const uint32_t is = ((uint32_t *)out.contents)[i], want = lanes ? (i & 1 ? 100 : 0) + half : i & 1 ? ~i ^ k[0] : k[i & 3] + i;
				if (is != want)
					ok = 0, printf("     thread %u: %u, not %u\n", i, is, want);
			}
			check(ok, lanes ? @"a function sums over the threads of its SIMD group that called it" : @"uint(uint, constant uint *), beside a function of another signature");
		}
		{
			struct S { float v[4]; uint32_t n, pad[3]; };   // (Metal's {float3, uint}: 32 bytes)
			id<MTLComputePipelineState> p = pipeline(@"structs", @[ @"grow", @"turn" ]);
			id<MTLVisibleFunctionTable> of = table(p, @[ @"grow", @"turn" ]);
			id<MTLBuffer> s = filled(sizeof(struct S) * kThreads);
			struct S *v = s.contents;
			for (uint32_t i = 0; i < kThreads; i++)
				v[i] = (struct S){ { i, i + 1, i + 2, 0 }, i, {} };
			int ok = p && of && run(^(id<MTLComputeCommandEncoder> e) {
				[e setBuffer:s offset:0 atIndex:0];
				[e setVisibleFunctionTable:of atBufferIndex:1];
				go(e, p);
			});
			for (uint32_t i = 0; ok && i < kThreads; i++) {
				const float x = i;
				ok = i % 3 ? v[i].v[0] == x * 4 && v[i].v[1] == (x + 1) * 4 && v[i].v[2] == (x + 2) * 4 && v[i].n == i + 1
				           : v[i].v[0] == x + 2 && v[i].v[1] == x && v[i].v[2] == x + 1 && v[i].n == 4;
				if (!ok)
					printf("     thread %u: {%g %g %g} %u\n", i, v[i].v[0], v[i].v[1], v[i].v[2], v[i].n);
			}
			check(ok, @"a struct in and out");
		}
		for (uint32_t which = 0; which < 2; which++) {
			id<MTLComputePipelineState> p = pipeline(@"writes", @[ @"three", @"count" ]);
			id<MTLVisibleFunctionTable> of = table(p, @[ @"three", @"count" ]);
			id<MTLBuffer> out = filled(4 * kThreads);
			memset(out.contents, 0, out.length);
			int ok = p && of && run(^(id<MTLComputeCommandEncoder> e) {
				[e setBuffer:out offset:0 atIndex:0];
				[e setVisibleFunctionTable:of atBufferIndex:1];
				[e setBytes:&which length:4 atIndex:2];
				go(e, p);
			});
			for (uint32_t i = 0; ok && i < kThreads; i++)
				ok = ((uint32_t *)out.contents)[i] == (which ? (i < 8 ? kThreads / 8 : 0) : i * 3);
			check(ok, which ? @"a function that adds atomically" : @"a function that writes a buffer and returns nothing");
		}
		{
			id<MTLComputePipelineState> p = pipeline(@"nested", @[ @"add", @"mul", @"nest" ]);
			id<MTLVisibleFunctionTable> inner = table(p, @[ @"mul", @"add" ]), outer = table(p, @[ @"nest" ]);
			id<MTLBuffer> out = filled(4 * kThreads);
			check(p && inner && outer && run(^(id<MTLComputeCommandEncoder> e) {
				[e setBuffer:out offset:0 atIndex:0];
				[e setVisibleFunctionTable:inner atBufferIndex:1];
				[e setVisibleFunctionTable:outer atBufferIndex:2];
				go(e, p);
			}) && same(out, ^float(uint32_t i) { return i * 3.0f + (i + 2.0f); }), @"a function that calls through a table it is given");
		}
		// private functions beside the others, and the asynchronous form
		{
			MTLComputePipelineDescriptor *d = describe(@"pick", @[ @"sub", @"add" ]);
			d.linkedFunctions.privateFunctions = @[ function(@"look") ];
			__block id<MTLComputePipelineState> p = nil;
			dispatch_semaphore_t made = dispatch_semaphore_create(0);
			[device newComputePipelineStateWithDescriptor:d options:0
			                            completionHandler:^(id<MTLComputePipelineState> state, MTLComputePipelineReflection *r, NSError *why) {
				p = state;
				dispatch_semaphore_signal(made);
			}];
			const BOOL late = dispatch_semaphore_wait(made, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) != 0;
			check(!late && picks(p, table(p, @[ @"add", @"sub" ]), 0, 2, @[ @"add", @"sub" ]), @"a pipeline made asynchronously, with a private function too");
		}

		// refused, with a reason
		if (ours) {
			NSError *why = nil;
			id p = [device newComputePipelineStateWithDescriptor:describe(@"inside", @[ @"add" ]) options:0 reflection:nil error:&why];
			check(!p && [why.localizedDescription containsString:@"visible function table"], @"a table in an argument buffer is refused");
			MTLRenderPipelineDescriptor *r = [MTLRenderPipelineDescriptor new];
			r.vertexFunction = function(@"vs");
			r.fragmentFunction = function(@"fs");
			r.fragmentLinkedFunctions = [MTLLinkedFunctions linkedFunctions];
			r.fragmentLinkedFunctions.functions = @[ function(@"add") ];
			r.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
			why = nil;
			p = [device newRenderPipelineStateWithDescriptor:r error:&why];
			// (this driver makes the pipeline all the same and leaves its draws out: Core Animation aborts when it gets none)
			MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:16 height:16 mipmapped:NO];
			td.usage = MTLTextureUsageRenderTarget, td.storageMode = MTLStorageModeShared;
			id<MTLTexture> target = [device newTextureWithDescriptor:td];
			MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
			pass.colorAttachments[0].texture = target;
			pass.colorAttachments[0].loadAction = MTLLoadActionClear, pass.colorAttachments[0].storeAction = MTLStoreActionStore;
			pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
			uint32_t pixels[256];
			memset(pixels, 0xff, sizeof pixels);
			BOOL ended = !p;
			if (p) {
				id<MTLCommandBuffer> b = [[device newCommandQueue] commandBuffer];
				id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:pass];
				[e setRenderPipelineState:p];
				[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
				[e endEncoding];
				dispatch_semaphore_t done = dispatch_semaphore_create(0);
				[b addCompletedHandler:^(id<MTLCommandBuffer> x) { dispatch_semaphore_signal(done); }];
				[b commit];
				ended = !dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC));
				[target getBytes:pixels bytesPerRow:64 fromRegion:MTLRegionMake2D(0, 0, 16, 16) mipmapLevel:0];
			}
			BOOL untouched = YES;
			for (int i = 0; p && i < 256; i++)
				untouched &= pixels[i] == 0;
			check(ended && untouched, @"a table of a fragment function: refused, or its draws left out");
		}

		// Undefined in Metal, nothing and zeros here (the kernel compares the index with the table's size before it reads an entry, and an
		// entry is a number it compares, never an address)
		if (ours) {
			t = table(pick, @[ @"add", @"sub" ]);
			[t setFunction:nil atIndex:1];
			check(picks(pick, t, 0, 2, @[ @"add", @"none" ]), @"an entry taken out");
			check(picks(pick, emptyTable(pick, 4), 0, 4, @[ @"none", @"none", @"none", @"none" ]), @"a table never filled");
			check(picks(pick, t, 0, 3, @[ @"add", @"none", @"none" ]), @"an index one past the end");
			check(picks(pick, t, 0xfffffffeu, 2, @[ @"none", @"none" ]), @"indices of 2^32 - 2 and 2^32 - 1");
			check(picks(pick, nil, 0, 4, @[ @"none", @"none", @"none", @"none" ]), @"no table");
			id<MTLComputePipelineState> other = pipeline(@"pick", @[ @"mul", @"add" ]);
			check(other && picks(pick, table(other, @[ @"mul", @"add" ]), 0, 2, @[ @"none", @"none" ]), @"a table of a pipeline with other functions");
			id<MTLVisibleFunctionTable> mixed = table(pick, @[ @"add", @"add" ]);
			[mixed setFunction:[other functionHandleWithFunction:function(@"mul")] atIndex:1];
			check(picks(pick, mixed, 0, 2, @[ @"add", @"none" ]), @"a handle of another pipeline");
			id<MTLComputePipelineState> p = pipeline(@"tested", @[ @"add" ]);
			id<MTLVisibleFunctionTable> of = emptyTable(p, 2);
			[of setFunction:[p functionHandleWithFunction:function(@"add")] atIndex:1];
			id<MTLBuffer> out = filled(4 * kThreads);
			check(p && of && run(^(id<MTLComputeCommandEncoder> e) {
				[e setBuffer:out offset:0 atIndex:0];
				[e setVisibleFunctionTable:of atBufferIndex:1];
				go(e, p);
			}) && same(out, ^float(uint32_t i) { return i & 1 ? i + 1.0f : -1; }), @"an empty entry is a null pointer");
		}

		// An archive holds a kernel by its own code. With linked functions it is another translation: not archived, and never a hit
		if (ours) {
			const MTLPipelineOption must = MTLPipelineOptionFailOnBinaryArchiveMiss;
			NSError *why = nil;
			id<MTLBinaryArchive> archive = [device newBinaryArchiveWithDescriptor:[MTLBinaryArchiveDescriptor new] error:&why];
			check(archive && ![archive addComputePipelineFunctionsWithDescriptor:describe(@"pick", @[ @"add", @"sub" ]) error:&why] && why,
			      @"a kernel with linked functions is not archived");
			why = nil;
			MTLComputePipelineDescriptor *d = describe(@"pick", @[]);
			const BOOL added = [archive addComputePipelineFunctionsWithDescriptor:d error:&why];
			d.binaryArchives = archive ? @[ archive ] : nil;
			id<MTLComputePipelineState> p = added ? [device newComputePipelineStateWithDescriptor:d options:must reflection:nil error:&why] : nil;
			check(p && picks(p, emptyTable(p, 2), 0, 2, @[ @"none", @"none" ]), @"the same kernel without them, archived and found");
			for (NSArray *names in @[ @[ @"add", @"sub" ], @[ @"mul", @"loop" ] ]) {
				why = nil;
				d = describe(@"pick", names);
				d.binaryArchives = archive ? @[ archive ] : nil;
				p = [device newComputePipelineStateWithDescriptor:d options:must reflection:nil error:&why];
				const BOOL missed = added && !p && why;
				p = [device newComputePipelineStateWithDescriptor:d options:0 reflection:nil error:&why];
				check(missed && picks(p, table(p, names), 0, 2, names),
				      [NSString stringWithFormat:@"with %@ and %@ linked: a miss, and its own functions once one is allowed", names[0], names[1]]);
			}
			__block BOOL missed = NO;
			dispatch_semaphore_t made = dispatch_semaphore_create(0);
			[device newComputePipelineStateWithDescriptor:d options:must
			                            completionHandler:^(id<MTLComputePipelineState> state, MTLComputePipelineReflection *r, NSError *e) {
				missed = !state && e;
				dispatch_semaphore_signal(made);
			}];
			check(!dispatch_semaphore_wait(made, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) && missed, @"the miss of the asynchronous form");
		}

		if (getenv("PROBE_SCRATCH")) {
			id<MTLComputePipelineState> p = pipeline(@"pick", @[ @"add", @"big" ]);
			check(picks(p, table(p, @[ @"add", @"big" ]), 0, 2, @[ @"add", @"big" ]), @"a function with a local array in scratch memory");
		}
		printf("%d of %d cases wrong\n", failed, cases);
		return failed != 0;
	}
}
