// Stitched libraries, dynamic libraries, shared events, the command buffer's small answers, acceleration structure passes and what must be
// refused: results against the CPU's, and every refusal nil or NO with an error.
//   clang -fobjc-arc -framework Metal -framework Foundation test/capabilities-libraries-probe.m -o capabilities-libraries-probe
//   capabilities-libraries-probe [first [last]]
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <objc/message.h>
#import <objc/runtime.h>

enum { kValues = 256 };
static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLTexture> gTexture;   // 13 x 7, all 5
static id<MTLVisibleFunctionTable> gTable;   // at buffer 2, if there is one
static NSString *gFolder;
static int gCases, gWrong, gFirst = 1, gLast = 1000, gNumber;

typedef float (^Want)(uint32_t i);

static void check(NSString *name, NSString *(^body)(void)) {   // nil: right, else what is wrong
	if (++gNumber < gFirst || gNumber > gLast)
		return;
	@autoreleasepool {
		NSString *why = body();
		gCases++, gWrong += why != nil;
		printf("%2d %-58s %s%s\n", gNumber, name.UTF8String, why ? "FAIL  " : "ok", why ? why.UTF8String : "");
	}
}

static NSString *finish(id<MTLCommandBuffer> cb) {
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[cb addCompletedHandler:^(id<MTLCommandBuffer> b) { (void)b; dispatch_semaphore_signal(done); }];
	[cb commit];
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC))) {
		printf("%2d did not finish within 10 s: stopped\n", gNumber);
		exit(1);
	}
	return cb.status == MTLCommandBufferStatusCompleted ? nil : cb.error.localizedDescription ?: @"the command buffer failed";
}

static NSString *text(NSError *error) { return error.localizedDescription ?: @"nil without an error"; }
static NSString *refused(id object, NSError *error) { return object ? @"not refused" : error ? nil : @"nil without an error"; }

static NSString *const kHead = @"#include <metal_stdlib>\nusing namespace metal;\n";
static id<MTLLibrary> library(NSString *source, MTLCompileOptions *options) {
	NSError *error = nil;
	id<MTLLibrary> l = [gDevice newLibraryWithSource:[kHead stringByAppendingString:source] options:options error:&error];
	if (!l)
		printf("   not compiled: %s\n", error.localizedDescription.UTF8String);
	return l;
}

// The kernel over kValues threads: in[i] = i, out[i]
static NSString *values(id<MTLComputePipelineState> p, Want want) {
	id<MTLBuffer> in = [gDevice newBufferWithLength:kValues * 4 options:MTLResourceStorageModeShared];
	id<MTLBuffer> out = [gDevice newBufferWithLength:kValues * 4 options:MTLResourceStorageModeShared];
	for (int i = 0; i < kValues; i++)
		((float *)in.contents)[i] = i, ((float *)out.contents)[i] = -1;
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	[e setComputePipelineState:p];
	[e setBuffer:in offset:0 atIndex:0];
	[e setBuffer:out offset:0 atIndex:1];
	if (gTable)
		[e setVisibleFunctionTable:gTable atBufferIndex:2];
	[e setTexture:gTexture atIndex:0];
	[e setThreadgroupMemoryLength:256 atIndex:0];
	[e dispatchThreads:MTLSizeMake(kValues, 1, 1) threadsPerThreadgroup:MTLSizeMake(32, 1, 1)];
	[e endEncoding];
	NSString *why = finish(cb);
	for (uint32_t i = 0; i < kValues && !why; i++)
		if (((float *)out.contents)[i] != want(i))
			why = [NSString stringWithFormat:@"value %u is %g, not %g", i, ((float *)out.contents)[i], want(i)];
	return why;
}

#define ARGS "device const float *in [[buffer(0)]], device float *out [[buffer(1)]], uint i [[thread_position_in_grid]]"

// ---- stitched libraries: graph(a, b) = 2 a + b

static NSString *const kStitch = @"[[stitchable]] float twice(float x) { return 2 * x; }\n[[stitchable]] float add(float a, float b) { return a + b; }\n"
                                  "[[visible]] float graph(float a, float b);\nkernel void k(" ARGS ") { out[i] = graph(in[i], 7) + graph(1, in[i]); }\nkernel void other(" ARGS ") { out[i] = in[i]; }";

static MTLStitchedLibraryDescriptor *stitch(id<MTLLibrary> l, NSString *inner) {
	MTLFunctionStitchingInputNode *a = [[MTLFunctionStitchingInputNode alloc] initWithArgumentIndex:0], *b = [[MTLFunctionStitchingInputNode alloc] initWithArgumentIndex:1];
	MTLFunctionStitchingFunctionNode *x = [[MTLFunctionStitchingFunctionNode alloc] initWithName:inner arguments:@[ a ] controlDependencies:@[]];
	MTLFunctionStitchingFunctionNode *y = [[MTLFunctionStitchingFunctionNode alloc] initWithName:@"add" arguments:@[ x, b ] controlDependencies:@[]];
	MTLStitchedLibraryDescriptor *d = [MTLStitchedLibraryDescriptor new];
	d.functions = @[ [l newFunctionWithName:@"twice"], [l newFunctionWithName:@"add"] ];
	d.functionGraphs = @[ [[MTLFunctionStitchingGraph alloc] initWithFunctionName:@"graph" nodes:@[ x ] outputNode:y attributes:@[]] ];
	return d;
}
static NSString *stitched(id<MTLLibrary> l, id<MTLLibrary> made, NSError *error) {
	if (!made)
		return text(error);
	MTLComputePipelineDescriptor *d = [MTLComputePipelineDescriptor new];
	d.computeFunction = [l newFunctionWithName:@"k"];
	d.linkedFunctions = [MTLLinkedFunctions new];
	d.linkedFunctions.privateFunctions = @[ [made newFunctionWithName:@"graph"] ];
	id<MTLComputePipelineState> p = [gDevice newComputePipelineStateWithDescriptor:d options:0 reflection:nil error:&error];
	return p ? values(p, ^float(uint32_t i) { return 2 * (float)i + 7 + 2 + i; }) : text(error);
}
static void stitchedCases(void) {
	id<MTLLibrary> l = library(kStitch, nil);
	check(@"stitched library", ^{ NSError *error = nil; id<MTLLibrary> m = [gDevice newLibraryWithStitchedDescriptor:stitch(l, @"twice") error:&error]; return stitched(l, m, error); });
	NSString *(^later)(NSString *, BOOL) = ^(NSString *inner, BOOL good) {
		dispatch_semaphore_t done = dispatch_semaphore_create(0);
		__block id<MTLLibrary> made = nil;
		__block NSError *why = nil;
		[gDevice newLibraryWithStitchedDescriptor:stitch(l, inner) completionHandler:^(id<MTLLibrary> m, NSError *e) { made = m, why = e; dispatch_semaphore_signal(done); }];
		if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)))
			return @"its handler was not called";
		return good ? stitched(l, made, why) : refused(made, why);
	};
	check(@"stitched library, asynchronously", ^{ return later(@"twice", YES); });
	check(@"stitched library with a binary archive that lacks it", ^{
		NSError *error = nil;
		MTLStitchedLibraryDescriptor *d = stitch(l, @"twice");
		if (@available(macOS 15.0, *)) {
			d.binaryArchives = @[ [gDevice newBinaryArchiveWithDescriptor:[MTLBinaryArchiveDescriptor new] error:&error] ];
			id<MTLLibrary> m = [gDevice newLibraryWithStitchedDescriptor:d error:&error];
			if (!m)
				return text(error);
			d.options = MTLStitchedLibraryOptionFailOnBinaryArchiveMiss;
			error = nil;
			return refused([gDevice newLibraryWithStitchedDescriptor:d error:&error], error);
		}
		return (NSString *)nil;
	});
	check(@"refused: a graph with a function not given", ^{ NSError *error = nil; id m = [gDevice newLibraryWithStitchedDescriptor:stitch(l, @"thrice") error:&error]; return refused(m, error); });
	check(@"refused, asynchronously: the same", ^{ return later(@"thrice", NO); });
}

// ---- dynamic libraries

static NSURL *file(NSString *name) { return [NSURL fileURLWithPath:[gFolder stringByAppendingPathComponent:name]]; }
static id<MTLDynamicLibrary> dynamic(NSString *name, NSString *source, NSArray *against, BOOL loose, NSError **error) {
	MTLCompileOptions *o = [MTLCompileOptions new];
	o.libraryType = MTLLibraryTypeDynamic;
	o.installName = file(name).path;
	o.libraries = against;
	if (@available(macOS 13.3, *))
		o.allowReferencingUndefinedSymbols = loose;
	id<MTLLibrary> l = library(source, o);
	return l ? [gDevice newDynamicLibrary:l error:error] : nil;
}
static id<MTLFunction> importer(NSString *source, NSArray *against, NSString *name) {   // no libraries: names left undefined
	MTLCompileOptions *o = [MTLCompileOptions new];
	o.libraries = against;
	if (@available(macOS 13.3, *))
		o.allowReferencingUndefinedSymbols = !against;
	return [library(source, o) newFunctionWithName:name];
}
static NSString *runs(id<MTLFunction> f, NSArray *preloaded, Want want) {
	NSError *error = nil;
	MTLComputePipelineDescriptor *d = [MTLComputePipelineDescriptor new];
	if (f)   // (Metal asserts on nil)
		d.computeFunction = f;
	d.preloadedLibraries = preloaded ?: @[];
	id<MTLComputePipelineState> p = f ? [gDevice newComputePipelineStateWithDescriptor:d options:0 reflection:nil error:&error] : nil;
	return p ? values(p, want) : text(error);
}
static NSString *noPipeline(id<MTLFunction> f, NSArray *preloaded) {
	NSError *error = nil;
	MTLComputePipelineDescriptor *d = [MTLComputePipelineDescriptor new];
	if (f)   // (Metal asserts on nil)
		d.computeFunction = f;
	d.preloadedLibraries = preloaded ?: @[];
	return f ? refused([gDevice newComputePipelineStateWithDescriptor:d options:0 reflection:nil error:&error], error) : @"not compiled";
}

static NSString *const kInner = @"constant float steps[5] = { 1, 2, 4, 8, 16 };\nstatic float one_more(float x) { return x + 1; }\n"
                                 "float base(float x) { return one_more(x) * 3; }\nfloat stair(uint i) { return steps[i % 5]; }\nfloat unused(float x) { return sin(x); }";
static NSString *const kOuter = @"float base(float);\nfloat both(float x) { return base(x) + base(x + 1); }";
static NSString *const kUse = @"float base(float); float stair(uint); float both(float);\nkernel void one(" ARGS ") { out[i] = base(in[i]); }\n"
                               "kernel void all(" ARGS ") { out[i] = base(in[i]) + stair(i) + both(in[i]); }\nkernel void none(" ARGS ") { out[i] = in[i] + 5; }";
static NSString *const kTables = @"float base(float);\n[[visible]] float ours(float x, uint i) { return base(x) * 2 + i; }\n[[visible]] float plain(float x, uint i) { return x - i % 3; }\n"
                                  "using T = visible_function_table<float(float, uint)>;\n"
                                  "kernel void pick(" ARGS ", T t [[buffer(2)]]) { out[i] = t[i % 2](in[i], i) + base(in[i]); }\n"
                                  "kernel void quiet(" ARGS ", T t [[buffer(2)]]) { out[i] = t[i % 2](in[i], i); }";
static float base(float x) { return (x + 1) * 3; }

static void dynamicCases(void) {
	NSError *error = nil;
	id<MTLDynamicLibrary> inner = dynamic(@"inner.metallib", kInner, nil, NO, &error), outer = inner ? dynamic(@"outer.metallib", kOuter, @[ inner ], NO, &error) : nil;
	const Want one = ^float(uint32_t i) { return base(i); };
	check(@"dynamic library: made, its install name", ^{
		return !inner || !outer ? text(error) : [inner.installName isEqual:file(@"inner.metallib").path] && inner.device == gDevice ? nil : @"another install name or device"; });
	check(@"written, read again, its install name", ^{
		NSError *e = nil;
		if (![inner serializeToURL:file(@"inner.metallib") error:&e] || ![outer serializeToURL:file(@"outer.metallib") error:&e])
			return text(e);
		id<MTLDynamicLibrary> again = [gDevice newDynamicLibraryWithURL:file(@"inner.metallib") error:&e];
		return !again ? text(e) : [again.installName isEqual:inner.installName] ? nil : @"another install name";
	});
	[inner serializeToURL:file(@"inner.metallib") error:nil], [outer serializeToURL:file(@"outer.metallib") error:nil];   // (whichever cases run)
	NSArray *named = inner && outer ? @[ inner, outer ] : @[];
	check(@"a library found by its install name", ^{ return runs(importer(kUse, named, @"one"), nil, one); });
	check(@"the same by a function without a descriptor", ^{
		NSError *e = nil;
		id<MTLComputePipelineState> p = [gDevice newComputePipelineStateWithFunction:importer(kUse, named, @"one") error:&e];
		return p ? values(p, one) : text(e);
	});
	check(@"the same asynchronously", ^{
		MTLComputePipelineDescriptor *d = [MTLComputePipelineDescriptor new];
		id<MTLFunction> f = importer(kUse, named, @"one");
		if (!f)
			return @"not compiled";
		d.computeFunction = f;
		dispatch_semaphore_t done = dispatch_semaphore_create(0);
		__block id<MTLComputePipelineState> p = nil;
		__block NSError *e = nil;
		[gDevice newComputePipelineStateWithDescriptor:d options:0 completionHandler:^(id<MTLComputePipelineState> s, MTLComputePipelineReflection *r, NSError *why) {
			(void)r, p = s, e = why;
			dispatch_semaphore_signal(done);
		}];
		return dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) ? @"its handler was not called" : p ? values(p, one) : text(e);
	});
	check(@"two libraries, one using the other, a table in one", ^{
		return runs(importer(kUse, named, @"all"), nil, ^float(uint32_t i) { return base(i) + (float)(1 << i % 5) + base(i) + base(i + 1); }); });
	check(@"a kernel beside them that imports nothing", ^{ return runs(importer(kUse, named, @"none"), nil, ^float(uint32_t i) { return i + 5; }); });
	check(@"a preloaded library wins", ^{
		NSError *e = nil;
		id<MTLDynamicLibrary> other = dynamic(@"other.metallib", @"float base(float x) { return x * 100; }", nil, NO, &e);
		return other ? runs(importer(kUse, named, @"one"), @[ other ], ^float(uint32_t i) { return i * 100; }) : text(e);
	});
	check(@"names left undefined, from a preloaded library", ^{ return runs(importer(kUse, nil, @"one"), named, one); });
	check(@"pointers, a texture and threadgroup memory as arguments", ^{
		NSError *e = nil;
		NSString *const declared = @"void put(device float *p, float v); float sum(threadgroup float *t, uint n); float width(texture2d<float> t);\n";
		id<MTLDynamicLibrary> l = dynamic(@"args.metallib", @"void put(device float *p, float v) { *p = v; }\nfloat sum(threadgroup float *t, uint n) { float s = 0; for (uint k = 0; k < n; k++) s += t[k]; return s; }\n"
		                                                     "float width(texture2d<float> t) { return t.get_width() + t.read(uint2(3, 2)).x; }", nil, NO, &e);
		return l ? runs(importer([declared stringByAppendingString:@"kernel void k(" ARGS ", texture2d<float> tex [[texture(0)]], threadgroup float *t [[threadgroup(0)]], uint at [[thread_index_in_threadgroup]]) {\n"
		                                                         "t[at] = in[i]; threadgroup_barrier(mem_flags::mem_threadgroup); put(out + i, sum(t, 32) + width(tex)); }"], nil, @"k"), @[ l ],
		                ^float(uint32_t i) { const uint32_t first = i / 32 * 32; return 32 * first + 496 + 13 + 5; }) : text(e);
	});
	check(@"imported by a private linked function", ^{
		NSError *e = nil;
		id<MTLLibrary> l = library(@"[[visible]] float mine(float);\nkernel void k(" ARGS ") { out[i] = mine(in[i]) + 1; }", nil);
		MTLComputePipelineDescriptor *d = [MTLComputePipelineDescriptor new];
		d.computeFunction = [l newFunctionWithName:@"k"];
		d.linkedFunctions = [MTLLinkedFunctions new];
		id<MTLFunction> mine = importer(@"float base(float);\n[[visible]] float mine(float x) { return base(x) * 2; }", named, @"mine");
		if (!mine)
			return @"not compiled";
		d.linkedFunctions.privateFunctions = @[ mine ];
		id<MTLComputePipelineState> p = [gDevice newComputePipelineStateWithDescriptor:d options:0 reflection:nil error:&e];
		return p ? values(p, ^float(uint32_t i) { return base(i) * 2 + 1; }) : text(e);
	});
	// Tables of functions: a library is none of them, neither for the numbers in a table nor for the pipeline a table belongs to.
	__block BOOL later = NO;   // the pipeline is made without `ours`, which is added to it
	NSString *(^tabled)(NSString *, NSArray *, NSArray *, Want) = ^NSString *(NSString *kernel, NSArray *against, NSArray *preloaded, Want want) {
		NSError *e = nil;
		id<MTLFunction> k = importer(kTables, against, kernel), ours = importer(kTables, against, @"ours"), plain = importer(kTables, against, @"plain");
		if (!k || !ours || !plain)
			return @"not compiled";
		MTLComputePipelineDescriptor *d = [MTLComputePipelineDescriptor new];
		d.computeFunction = k, d.preloadedLibraries = preloaded ?: @[];
		d.linkedFunctions = [MTLLinkedFunctions new];
		d.linkedFunctions.functions = later ? @[ plain ] : @[ plain, ours ];
		d.supportAddingBinaryFunctions = later;
		id<MTLComputePipelineState> p = [gDevice newComputePipelineStateWithDescriptor:d options:0 reflection:nil error:&e];
		if (later)
			p = [p newComputePipelineStateWithAdditionalBinaryFunctions:@[ ours ] error:&e];
		if (!p)
			return text(e);
		if ([p functionHandleWithFunction:k])
			return @"a handle for a function not linked";
		MTLVisibleFunctionTableDescriptor *t = [MTLVisibleFunctionTableDescriptor visibleFunctionTableDescriptor];
		t.functionCount = 2;
		gTable = [p newVisibleFunctionTableWithDescriptor:t];
		[gTable setFunction:[p functionHandleWithFunction:plain] atIndex:0];
		[gTable setFunction:[p functionHandleWithFunction:ours] atIndex:1];
		NSString *why = gTable ? values(p, want) : @"no table";
		gTable = nil;
		return why;
	};
	const Want through = ^float(uint32_t i) { return i % 2 ? base(i) * 2 + i : (float)i - i % 3; };
	check(@"a function table, its kernel and a function in it importing", ^{
		return tabled(@"pick", named, nil, ^float(uint32_t i) { return through(i) + base(i); }); });
	check(@"a function table, only a function in it importing", ^{ return tabled(@"quiet", named, nil, through); });
	check(@"a function table with preloaded libraries", ^{ return tabled(@"pick", nil, named, ^float(uint32_t i) { return through(i) + base(i); }); });
	later = YES;
	check(@"a function that imports added to a pipeline that does", ^{ return tabled(@"pick", named, nil, ^float(uint32_t i) { return through(i) + base(i); }); });
	check(@"a function that imports added to a pipeline that does not", ^{ return tabled(@"quiet", named, nil, through); });
	check(@"the same with preloaded libraries", ^{ return tabled(@"pick", nil, named, ^float(uint32_t i) { return through(i) + base(i); }); });
	later = NO;
	check(@"refused: a library whose file is gone", ^{
		NSError *e = nil;
		id<MTLDynamicLibrary> gone = dynamic(@"gone.metallib", kInner, nil, NO, &e);
		return gone ? noPipeline(importer(kUse, @[ gone, outer ], @"one"), nil) : text(e);
	});
	check(@"refused: a name in no library", ^{ return noPipeline(importer(kUse, nil, @"one"), nil); });
	check(@"refused: functions that call each other in a circle", ^{
		NSError *e = nil;
		id a = dynamic(@"a.metallib", @"float base(float);\nfloat round_about(float x) { return x > 9 ? x : base(x + 1); }", nil, YES, &e);
		id b = dynamic(@"b.metallib", @"float round_about(float);\nfloat base(float x) { return x > 9 ? x : round_about(x + 1); }", nil, YES, &e);
		return a && b ? noPipeline(importer(kUse, nil, @"one"), @[ a, b ]) : text(e);
	});
	check(@"refused: a dynamic library of an ordinary one", ^{ NSError *e = nil; id l = [gDevice newDynamicLibrary:library(kStitch, nil) error:&e]; return refused(l, e); });
	check(@"refused: a dynamic library of no file, of junk", ^{
		NSError *e = nil;
		id l = [gDevice newDynamicLibraryWithURL:file(@"no such file") error:&e];
		if (l || !e)
			return refused(l, e);
		[[@"junk, not a library" dataUsingEncoding:NSUTF8StringEncoding] writeToURL:file(@"junk") atomically:NO];
		e = nil;
		l = [gDevice newDynamicLibraryWithURL:file(@"junk") error:&e];
		return refused(l, e);
	});
	check(@"refused: written where nothing can be", ^{ NSError *e = nil; const BOOL ok = [inner serializeToURL:file(@"none/here.metallib") error:&e]; return refused(ok ? @1 : nil, e); });
	check(@"refused: its user in a binary archive", ^{
		NSError *e = nil;
		id<MTLBinaryArchive> archive = [gDevice newBinaryArchiveWithDescriptor:[MTLBinaryArchiveDescriptor new] error:&e];
		MTLComputePipelineDescriptor *d = [MTLComputePipelineDescriptor new];
		id<MTLFunction> f = importer(kUse, named, @"one");
		if (!f)
			return @"not compiled";
		d.computeFunction = f;
		const BOOL ok = [archive addComputePipelineFunctionsWithDescriptor:d error:&e];
		return archive ? refused(ok ? @1 : nil, e) : text(e);
	});
}

// ---- libraries that are none

static void libraryCases(void) {
	NSData *junk = [@"MTLB, and then nothing of a library, though longer than the header of one: 0123456789 0123456789 0123456789" dataUsingEncoding:NSUTF8StringEncoding];
	NSString *(^both)(NSData *) = ^(NSData *d) {
		NSError *e = nil;
		[d writeToURL:file(@"bad.metallib") atomically:NO];
		id l = [gDevice newLibraryWithURL:file(@"bad.metallib") error:&e];
		if (l || !e)
			return [@"from a file: " stringByAppendingString:refused(l, e)];
		e = nil;
		l = [gDevice newLibraryWithData:dispatch_data_create(d.bytes, d.length, NULL, DISPATCH_DATA_DESTRUCTOR_DEFAULT) error:&e];
		return refused(l, e);
	};
	NSData *(^whole)(void) = ^{
		[dynamic(@"whole.metallib", kInner, nil, NO, NULL) serializeToURL:file(@"whole.metallib") error:nil];
		return [NSData dataWithContentsOfURL:file(@"whole.metallib")];
	};
	check(@"a metallib read from a file and from data", ^{
		NSError *e = nil;
		NSData *d = whole();
		id<MTLLibrary> a = [gDevice newLibraryWithURL:file(@"whole.metallib") error:&e], b = a ? [gDevice newLibraryWithData:dispatch_data_create(d.bytes, d.length, NULL, DISPATCH_DATA_DESTRUCTOR_DEFAULT) error:&e] : nil;
		return !b ? text(e) : [a.functionNames isEqual:b.functionNames] && a.functionNames.count == 3 ? nil : @"other functions";
	});
	check(@"refused: junk as a library", ^{ return both(junk); });
	check(@"refused: an empty library", ^{ return both([NSData data]); });
	check(@"refused: a library cut off", ^{ NSData *d = whole(); return d ? both([d subdataWithRange:NSMakeRange(0, d.length / 2)]) : @"not written"; });
	check(@"nil has an error: a method the device may lack", ^NSString * {   // (Metal 4's compiler, macOS 26)
		NSError *__autoreleasing e = nil;
		const SEL make = NSSelectorFromString(@"newCompilerWithDescriptor:error:");
		if (!protocol_getMethodDescription(@protocol(MTLDevice), make, YES, YES).name && !protocol_getMethodDescription(@protocol(MTLDevice), make, NO, YES).name)
			return nil;
		id made = ((id (*)(id, SEL, id, NSError *__autoreleasing *))objc_msgSend)(gDevice, make, nil, &e);
		return made ? nil : refused(made, e);
	});
}

// ---- shared events

static void eventCases(void) {
	check(@"events: a queue waits for another's signal", ^{
		id<MTLSharedEvent> event = [gDevice newSharedEvent];
		id<MTLCommandQueue> second = [gDevice newCommandQueue];
		id<MTLBuffer> a = [gDevice newBufferWithLength:4096 options:MTLResourceStorageModeShared], b = [gDevice newBufferWithLength:4096 options:MTLResourceStorageModeShared];
		id<MTLCommandBuffer> after = [second commandBuffer], before = [gQueue commandBuffer];
		[after encodeWaitForEvent:event value:3];
		id<MTLBlitCommandEncoder> e = [after blitCommandEncoder];
		[e copyFromBuffer:a sourceOffset:0 toBuffer:b destinationOffset:0 size:4096];
		[e endEncoding];
		[after commit];
		e = [before blitCommandEncoder];
		[e fillBuffer:a range:NSMakeRange(0, 4096) value:9];
		[e endEncoding];
		[before encodeSignalEvent:event value:3];
		NSString *why = finish(before);
		for (int t = 0; t < 1000 && after.status < MTLCommandBufferStatusCompleted; t++)
			usleep(10000);
		return why ?: after.status != MTLCommandBufferStatusCompleted ? @"the waiting one did not complete" : ((uint8_t *)b.contents)[4095] != 9 ? @"it ran before the signal" : nil;
	});
	check(@"events: listeners at several values, handle, CPU waits", ^{
		id<MTLSharedEvent> event = [gDevice newSharedEvent];
		MTLSharedEventListener *listener = [MTLSharedEventListener new];
		dispatch_semaphore_t rang = dispatch_semaphore_create(0);
		for (uint64_t v = 1; v <= 3; v++)
			[event notifyListener:listener atValue:v block:^(id<MTLSharedEvent> e, uint64_t value) { if (e.signaledValue >= v && value >= v) dispatch_semaphore_signal(rang); }];
		id<MTLSharedEvent> same = [gDevice newSharedEventWithHandle:[event newSharedEventHandle]];
		id<MTLCommandBuffer> cb = [gQueue commandBuffer];
		[cb encodeSignalEvent:event value:2];
		NSString *why = finish(cb);
		if (why)
			return why;
		for (int k = 0; k < 2; k++)
			if (dispatch_semaphore_wait(rang, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)))
				return @"a listener was not called";
		if (!dispatch_semaphore_wait(rang, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 10)))
			return @"a listener was called too early";
		if (same.signaledValue != 2)
			return @"another value by its handle";
		if (@available(macOS 12.0, *))
			if (![same waitUntilSignaledValue:2 timeoutMS:100] || [same waitUntilSignaledValue:3 timeoutMS:50])
				return @"waitUntilSignaledValue:timeoutMS: is wrong";
		same.signaledValue = 3;
		return dispatch_semaphore_wait(rang, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) ? @"the last listener was not called" : nil;
	});
}

// ---- command buffers

static void bufferCases(void) {
	check(@"command buffers: retainedReferences, errorOptions", ^{
		MTLCommandBufferDescriptor *d = [MTLCommandBufferDescriptor new];
		if (![gQueue commandBufferWithDescriptor:d].retainedReferences || ![gQueue commandBuffer].retainedReferences)
			return @"NO without being asked";
		if ([gQueue commandBufferWithUnretainedReferences].retainedReferences)
			return @"YES with unretained references";
		d.retainedReferences = NO, d.errorOptions = MTLCommandBufferErrorOptionEncoderExecutionStatus;
		id<MTLCommandBuffer> cb = [gQueue commandBufferWithDescriptor:d];
		return cb.retainedReferences ? @"YES with a descriptor's NO" : cb.errorOptions != d.errorOptions ? @"other error options" : [gQueue commandBuffer].errorOptions ? @"error options not asked for" : nil;
	});
	check(@"command buffers: logs, debug groups, markers", ^{
		id<MTLBuffer> b = [gDevice newBufferWithLength:4096 options:MTLResourceStorageModeShared];
		[b addDebugMarker:@"half" range:NSMakeRange(0, 2048)];
		id<MTLCommandBuffer> cb = [gQueue commandBuffer];
		[cb pushDebugGroup:@"group"];
		id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
		[e pushDebugGroup:@"fill"], [e insertDebugSignpost:@"now"];
		[e fillBuffer:b range:NSMakeRange(0, 4096) value:3];
		[e popDebugGroup], [e endEncoding];
		[cb popDebugGroup];
		NSString *why = finish(cb);
		[b removeAllDebugMarkers];
		NSUInteger n = 0;
		for (id log in cb.logs)
			n += log != nil;
		return why ?: ((uint8_t *)b.contents)[4095] != 3 ? @"not filled" : !cb.logs ? @"logs is nil" : n ? @"logs of nothing" : nil;
	});
}

// ---- acceleration structures: triangle i in the cell (i % 10, i / 10), at 1 + i % 7; two rays a cell, the second beside its triangle

enum { kTriangles = 100 };
static NSString *const kTrace = @"#include <metal_raytracing>\nusing namespace raytracing;\n"
	"static ray at(uint i) { const uint c = i % 100; const float d = i < 100 ? 0.3 : 0.8; return ray(float3(c % 10 + d, c / 10 + d, 0), float3(0, 0, 1)); }\n"
	"kernel void one(primitive_acceleration_structure as [[buffer(0)]], device float2 *out [[buffer(1)]], uint i [[thread_position_in_grid]]) {\n"
	"intersector<triangle_data> t; auto h = t.intersect(at(i), as); out[i] = h.type == intersection_type::triangle ? float2(h.distance, h.primitive_id) : float2(-1); }";

static NSString *encodeAs(void (^body)(id<MTLAccelerationStructureCommandEncoder>)) {
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLAccelerationStructureCommandEncoder> e = nil;
	if (@available(macOS 13.0, *))
		e = [cb accelerationStructureCommandEncoderWithDescriptor:[MTLAccelerationStructurePassDescriptor accelerationStructurePassDescriptor]];
	if (!e)
		return @"no encoder";
	body(e);
	[e endEncoding];
	return finish(cb);
}
static NSString *trace(id<MTLAccelerationStructure> as) {
	static id<MTLLibrary> l;
	l = l ?: library(kTrace, nil);
	NSError *error = nil;
	id<MTLComputePipelineState> p = [gDevice newComputePipelineStateWithFunction:[l newFunctionWithName:@"one"] error:&error];
	if (!p || !as)
		return p ? @"no structure" : text(error);
	id<MTLBuffer> out = [gDevice newBufferWithLength:2 * kTriangles * 8 options:MTLResourceStorageModeShared];
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	[e setComputePipelineState:p];
	[e setAccelerationStructure:as atBufferIndex:0];
	[e setBuffer:out offset:0 atIndex:1];
	[e dispatchThreads:MTLSizeMake(2 * kTriangles, 1, 1) threadsPerThreadgroup:MTLSizeMake(20, 1, 1)];
	[e endEncoding];
	NSString *why = finish(cb);
	const float *o = (const float *)out.contents;
	for (int i = 0; i < 2 * kTriangles && !why; i++) {
		const float d = i < kTriangles ? 1 + i % 7 : -1, id = i < kTriangles ? i : -1;
		if (fabsf(o[2 * i] - d) > 1e-3f || o[2 * i + 1] != id)
			why = [NSString stringWithFormat:@"ray %d: distance %g of triangle %g, not %g of %g", i, o[2 * i], o[2 * i + 1], d, id];
	}
	return why;
}

static void structureCases(void) {
	id<MTLBuffer> v = [gDevice newBufferWithLength:kTriangles * 36 options:MTLResourceStorageModeShared], scratch = [gDevice newBufferWithLength:65536 options:MTLResourceStorageModePrivate];
	for (int i = 0; i < kTriangles; i++) {
		const float x = i % 10, y = i / 10, z = 1 + i % 7, t[9] = { x + 0.1f, y + 0.1f, z, x + 0.9f, y + 0.1f, z, x + 0.1f, y + 0.9f, z };
		memcpy((char *)v.contents + 36 * i, t, 36);
	}
	MTLAccelerationStructureTriangleGeometryDescriptor *g = [MTLAccelerationStructureTriangleGeometryDescriptor descriptor];
	g.vertexBuffer = v, g.vertexStride = 12, g.triangleCount = kTriangles, g.opaque = YES;
	MTLPrimitiveAccelerationStructureDescriptor *d = [MTLPrimitiveAccelerationStructureDescriptor descriptor];
	d.geometryDescriptors = @[ g ];
	id<MTLAccelerationStructure> source = [gDevice newAccelerationStructureWithDescriptor:d];
	check(@"acceleration structures: built with a pass descriptor", ^{
		return encodeAs(^(id<MTLAccelerationStructureCommandEncoder> e) { [e buildAccelerationStructure:source descriptor:d scratchBuffer:scratch scratchBufferOffset:0]; }) ?: trace(source); });
	if (gFirst > gNumber)   // (the case after it needs it)
		encodeAs(^(id<MTLAccelerationStructureCommandEncoder> e) { [e buildAccelerationStructure:source descriptor:d scratchBuffer:scratch scratchBufferOffset:0]; });
	check(@"a build between the timestamps of its pass descriptor", ^NSString * {
		id<MTLCounterSet> clock = nil;
		for (id<MTLCounterSet> set in gDevice.counterSets)
			clock = [set.name isEqual:MTLCommonCounterSetTimestamp] ? set : clock;
		MTLCounterSampleBufferDescriptor *c = [MTLCounterSampleBufferDescriptor new];
		c.counterSet = clock, c.sampleCount = 2, c.storageMode = MTLStorageModeShared;
		id<MTLCounterSampleBuffer> b = clock ? [gDevice newCounterSampleBufferWithDescriptor:c error:nil] : nil;
		if (!b)
			return @"no sample buffer";
		if (@available(macOS 13.0, *)) {
			MTLAccelerationStructurePassDescriptor *p = [MTLAccelerationStructurePassDescriptor accelerationStructurePassDescriptor];
			p.sampleBufferAttachments[0].sampleBuffer = b;
			p.sampleBufferAttachments[0].startOfEncoderSampleIndex = 0, p.sampleBufferAttachments[0].endOfEncoderSampleIndex = 1;
			id<MTLCommandBuffer> cb = [gQueue commandBuffer];
			id<MTLAccelerationStructureCommandEncoder> e = [cb accelerationStructureCommandEncoderWithDescriptor:p];
			[e buildAccelerationStructure:source descriptor:d scratchBuffer:scratch scratchBufferOffset:0];
			[e endEncoding];
			NSString *why = !e ? @"no encoder" : finish(cb);
			if (why)
				return why;
		}
		NSData *data = [b resolveCounterRange:NSMakeRange(0, 2)];
		const MTLCounterResultTimestamp *t = data.bytes;
		return data.length < 2 * sizeof *t || !t[0].timestamp || t[0].timestamp == MTLCounterErrorValue || t[1].timestamp == MTLCounterErrorValue ? @"not sampled"
		     : t[1].timestamp <= t[0].timestamp ? @"the end is not after the start" : nil;
	});
}

int main(int argc, char **argv) {
	setvbuf(stdout, NULL, _IOLBF, 0);
	alarm(40);
	if (argc > 1)
		gFirst = atoi(argv[1]), gLast = argc > 2 ? atoi(argv[2]) : gLast;
	@autoreleasepool {
		gDevice = MTLCreateSystemDefaultDevice();
		gQueue = [gDevice newCommandQueue];
		printf("%s\n", gDevice.name.UTF8String);
		gFolder = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"capabilities-libraries-probe-%d", getpid()]].stringByStandardizingPath;
		[NSFileManager.defaultManager createDirectoryAtPath:gFolder withIntermediateDirectories:YES attributes:nil error:nil];
		MTLTextureDescriptor *t = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR32Float width:13 height:7 mipmapped:NO];
		float five[13 * 7];
		for (int k = 0; k < 13 * 7; k++)
			five[k] = 5;
		gTexture = [gDevice newTextureWithDescriptor:t];
		[gTexture replaceRegion:MTLRegionMake2D(0, 0, 13, 7) mipmapLevel:0 withBytes:five bytesPerRow:52];
		libraryCases();
		stitchedCases();
		dynamicCases();
		eventCases();
		bufferCases();
		structureCases();
		[NSFileManager.defaultManager removeItemAtPath:gFolder error:nil];
		printf("%d of %d cases wrong\n", gWrong, gCases);
	}
	return gWrong != 0;
}
