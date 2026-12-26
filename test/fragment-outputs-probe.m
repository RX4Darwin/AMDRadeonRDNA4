// What a fragment function returns besides one colour, every pixel against the CPU: [[stencil]] alone and beside [[depth]], [[sample_mask]] and
// colours, in the test, in every operation and under the masks of both faces, as ANGLE's stencil blits use it; and colours for any of a pass's
// targets: every subset of four, of different formats, out of order, masked, blended, without a texture.
// The stencil is read back by eight draws, a bit each (its test is Metal's fixed one, a reference value and a read mask), the depth by a kernel.
//   clang -fobjc-arc -framework Metal -framework Foundation test/fragment-outputs-probe.m -o fragment-outputs-probe
//   fragment-outputs-probe [first case [last case]]
// Not looked at: several targets, written depths and a pixel that had just the depth drawn, which fails the test (less) for all of them. A driver
// that draws once a target finds the depth the first draw wrote (equal) in the next. The cases with several targets clear to a depth no pixel has.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

enum { kSize = 64, kReference = 0x77 };   // kReference: set for every draw, and not what a shader with [[stencil]] tests or writes
static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static int gCases, gRun, gWrong, gFrom = 1, gTo = 1 << 30;

static BOOL next(void) { gCases++; return gCases >= gFrom && gCases <= gTo; }
static void result(NSString *name, NSString *why) {
	gRun++, gWrong += why != nil;
	printf("%3d %-58s %s%s\n", gCases, name.UTF8String, why ? "FAIL  " : "ok", why ? why.UTF8String : "");
}
static NSString *finish(id<MTLCommandBuffer> cb) {
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[cb addCompletedHandler:^(id<MTLCommandBuffer> b) { (void)b; dispatch_semaphore_signal(done); }];
	[cb commit];
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC))) {
		printf("case %d: did not finish within 10 s: stopped\n", gCases);
		exit(1);
	}
	return cb.status == MTLCommandBufferStatusCompleted ? nil : cb.error.localizedDescription ?: @"the command buffer failed";
}

static NSString *const kPrelude =
	@"#include <metal_stdlib>\nusing namespace metal;\nstruct V { float4 p [[position]]; };\n"
	 "vertex V corners(uint i [[vertex_id]], constant float4 *at [[buffer(0)]]) { return { at[i] }; }\n"
	 "fragment float4 one(constant float &v [[buffer(0)]]) { return float4(v); }\n"
	 "kernel void depths(depth2d<float> t [[texture(0)]], device float *to [[buffer(0)]], uint2 q [[thread_position_in_grid]]) { to[q.y * 64 + q.x] = t.read(q); }\n"
	 "static uint value(uint2 q) { return q.x * 7 + q.y * 13; }\n"                 // up to 1260: a stencil keeps the low 8 bits
	 "static float depthOf(uint2 q) { return float(q.y * 64 + q.x) / 4096; }\n"
	 "static float4 colour(uint2 q, int k) { return float4(q.x, q.y, 16 * k, 255) / 255; }\n";

static id<MTLFunction> function(NSString *body, NSString *name, MTLFunctionConstantValues *constants, NSString **why) {
	NSError *error = nil;
	id<MTLLibrary> library = [gDevice newLibraryWithSource:[kPrelude stringByAppendingString:body ?: @""] options:nil error:&error];
	id<MTLFunction> f = !library ? nil : constants ? [library newFunctionWithName:name constantValues:constants error:&error] : [library newFunctionWithName:name];
	if (!f)
		*why = error.localizedDescription ?: @"no such function";
	return f;
}
static id<MTLFunction> shared(NSString *name) {
	static NSMutableDictionary *made;
	made = made ?: [NSMutableDictionary dictionary];
	NSString *why = nil;
	if (!made[name])
		made[name] = function(nil, name, nil, &why);
	return made[name];
}
static id<MTLTexture> target(MTLPixelFormat format, int samples) {
	MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:kSize height:kSize mipmapped:NO];
	d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
	d.storageMode = MTLStorageModePrivate;
	if (samples > 1)
		d.textureType = MTLTextureType2DMultisample, d.sampleCount = (NSUInteger)samples;
	return [gDevice newTextureWithDescriptor:d];
}
static id<MTLBuffer> room(NSUInteger bytes) {
	id<MTLBuffer> b = [gDevice newBufferWithLength:bytes options:MTLResourceStorageModeShared];
	memset(b.contents, 0, bytes);
	return b;
}
static id<MTLBuffer> copied(id<MTLCommandBuffer> cb, id<MTLTexture> t, NSUInteger pixel) {
	id<MTLBuffer> b = room(kSize * kSize * pixel);
	id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
	[e copyFromTexture:t sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(kSize, kSize, 1)
	           toBuffer:b destinationOffset:0 destinationBytesPerRow:kSize * pixel destinationBytesPerImage:kSize * kSize * pixel];
	[e endEncoding];
	return b;
}

// ---- the stencil test on the CPU

typedef struct { MTLCompareFunction test; MTLStencilOperation fail, zfail, pass; uint32_t read, write; } Face;
static const Face kReplace = { MTLCompareFunctionAlways, MTLStencilOperationKeep, MTLStencilOperationKeep, MTLStencilOperationReplace, 0xff, 0xff };

static BOOL compares(MTLCompareFunction f, double a, double b) {
	switch (f) {
	case MTLCompareFunctionNever: return NO;
	case MTLCompareFunctionLess: return a < b;
	case MTLCompareFunctionEqual: return a == b;
	case MTLCompareFunctionLessEqual: return a <= b;
	case MTLCompareFunctionGreater: return a > b;
	case MTLCompareFunctionNotEqual: return a != b;
	case MTLCompareFunctionGreaterEqual: return a >= b;
	default: return YES;
	}
}
static uint8_t operated(MTLStencilOperation o, uint8_t old, uint8_t value) {
	switch (o) {
	case MTLStencilOperationZero: return 0;
	case MTLStencilOperationReplace: return value;
	case MTLStencilOperationIncrementClamp: return old == 255 ? 255 : old + 1;
	case MTLStencilOperationDecrementClamp: return old ? old - 1 : 0;
	case MTLStencilOperationInvert: return (uint8_t)~old;
	case MTLStencilOperationIncrementWrap: return (uint8_t)(old + 1);
	case MTLStencilOperationDecrementWrap: return (uint8_t)(old - 1);
	default: return old;
	}
}
static uint8_t tested(Face f, uint8_t old, uint8_t value, BOOL depth, BOOL *passes) {
	const BOOL s = compares(f.test, value & f.read, old & f.read);
	*passes = s && depth;
	const uint8_t to = operated(!s ? f.fail : !depth ? f.zfail : f.pass, old, value);
	return (uint8_t)((old & ~f.write) | (to & f.write));
}
static MTLStencilDescriptor *described(Face f) {
	MTLStencilDescriptor *d = [MTLStencilDescriptor new];
	d.stencilCompareFunction = f.test, d.stencilFailureOperation = f.fail, d.depthFailureOperation = f.zfail, d.depthStencilPassOperation = f.pass;
	d.readMask = f.read, d.writeMask = f.write;
	return d;
}
static id<MTLDepthStencilState> state(const Face *front, const Face *back, MTLCompareFunction depth, BOOL write) {
	MTLDepthStencilDescriptor *d = [MTLDepthStencilDescriptor new];
	d.depthCompareFunction = depth, d.depthWriteEnabled = write;
	d.frontFaceStencil = front ? described(*front) : nil, d.backFaceStencil = back ? described(*back) : nil;
	return [gDevice newDepthStencilStateWithDescriptor:d];
}

// ---- draws with a depth or stencil attachment

typedef struct {
	NSString *body, *name;        // the fragment function (nil: "f")
	id<MTLFunction> made;         // or this
	MTLPixelFormat depth, stencil;
	int samples, colours, writes; // colour targets 0..colours-1 (RGBA8Unorm); bit k: the function writes target k: colour(q, k)
	Face front, back;
	BOOL split, plain, noState, noStencilState, alphaToCoverage;   // split: the right half is a back face; plain: no [[stencil]], the reference value counts
	MTLCompareFunction depthTest;
	BOOL depthWrite, depthOut;    // depthOut: the function returns depthOf(q), else the vertices' 0.75
	BOOL (^dropped)(int x, int y);
	uint32_t (^value)(int x, int y);   // nil: value(q)
	BOOL counts, unmasked;        // buffer 1 counts the fragments; unmasked: the pipeline has no stencil format, the pass no stencil
	int draws;                    // the same draw this often (0: once)
	void (^bind)(id<MTLRenderCommandEncoder> e);
} Shot;

static const uint8_t kBand[8] = { 0, 1, 0x5a, 0x7f, 0x80, 0xa5, 0xfe, 0xff };   // the stencil before, eight rows each

static MTLRenderPassDescriptor *passFor(NSArray<id<MTLTexture>> *colours, id<MTLTexture> depth, id<MTLTexture> stencil, MTLLoadAction load) {
	MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor];
	for (NSUInteger k = 0; k < colours.count; k++) {
		p.colorAttachments[k].texture = colours[k], p.colorAttachments[k].loadAction = load, p.colorAttachments[k].storeAction = MTLStoreActionStore;
		p.colorAttachments[k].clearColor = MTLClearColorMake(17 * (k + 1) / 255.0, 17 * (k + 1) / 255.0, 17 * (k + 1) / 255.0, 17 * (k + 1) / 255.0);
	}
	if (depth)
		p.depthAttachment.texture = depth, p.depthAttachment.loadAction = load, p.depthAttachment.storeAction = MTLStoreActionStore, p.depthAttachment.clearDepth = 0.5;
	if (stencil)
		p.stencilAttachment.texture = stencil, p.stencilAttachment.loadAction = load, p.stencilAttachment.storeAction = MTLStoreActionStore, p.stencilAttachment.clearStencil = 0x33;
	return p;
}
static id<MTLRenderPipelineState> pipelineFor(id<MTLFunction> f, NSArray<id<MTLTexture>> *colours, id<MTLTexture> depth, id<MTLTexture> stencil, int samples,
                                              void (^more)(MTLRenderPipelineDescriptor *), NSString **why) {
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = shared(@"corners"), d.fragmentFunction = f, d.rasterSampleCount = (NSUInteger)MAX(samples, 1);
	for (NSUInteger k = 0; k < colours.count; k++)
		d.colorAttachments[k].pixelFormat = colours[k].pixelFormat;
	d.depthAttachmentPixelFormat = depth ? depth.pixelFormat : MTLPixelFormatInvalid;
	d.stencilAttachmentPixelFormat = stencil ? stencil.pixelFormat : MTLPixelFormatInvalid;
	if (more)
		more(d);
	NSError *error = nil;
	id<MTLRenderPipelineState> p = [gDevice newRenderPipelineStateWithDescriptor:d error:&error];
	if (!p)
		*why = error.localizedDescription ?: @"no pipeline";
	return p;
}
// The whole target as one front face (clockwise as seen), or its left half one and its right half a back face
static void geometry(id<MTLRenderCommandEncoder> e, BOOL split, float z) {
	const float whole[12] = { -1, -1, z, 1, -1, 3, z, 1, 3, -1, z, 1 };
	const float halves[48] = { -1, -1, z, 1, -1, 1, z, 1, 0, 1, z, 1, -1, -1, z, 1, 0, 1, z, 1, 0, -1, z, 1,
	                           0, -1, z, 1, 1, 1, z, 1, 0, 1, z, 1, 0, -1, z, 1, 1, -1, z, 1, 1, 1, z, 1 };
	[e setVertexBytes:split ? halves : whole length:split ? sizeof halves : sizeof whole atIndex:0];
	[e setFrontFacingWinding:MTLWindingClockwise];
	[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:split ? 12 : 3];
}

static NSString *shoot(Shot s) {
	NSString *why = nil;
	id<MTLFunction> f = s.made ?: function(s.body, s.name ?: @"f", nil, &why);
	if (!f)
		return why;
	const int samples = MAX(s.samples, 1);
	NSMutableArray<id<MTLTexture>> *colours = [NSMutableArray array], *resolved = [NSMutableArray array];
	for (int k = 0; k < s.colours; k++) {
		[colours addObject:target(MTLPixelFormatRGBA8Unorm, samples)];
		[resolved addObject:samples > 1 ? target(MTLPixelFormatRGBA8Unorm, 1) : colours[(NSUInteger)k]];
	}
	const BOOL both = s.stencil == MTLPixelFormatDepth32Float_Stencil8;
	id<MTLTexture> stencil = s.stencil && !s.unmasked ? target(s.stencil, samples) : nil, depth = both ? stencil : s.depth ? target(s.depth, samples) : nil;
	id<MTLRenderPipelineState> bands = stencil ? pipelineFor(nil, colours, depth, stencil, samples, ^(MTLRenderPipelineDescriptor *d) {
		for (NSUInteger k = 0; k < colours.count; k++)
			d.colorAttachments[k].writeMask = MTLColorWriteMaskNone;
	}, &why) : nil;
	id<MTLRenderPipelineState> drawn = pipelineFor(f, colours, depth, stencil, samples, ^(MTLRenderPipelineDescriptor *d) { d.alphaToCoverageEnabled = s.alphaToCoverage; }, &why);
	if (!drawn || (stencil && !bands))
		return why;
	id<MTLBuffer> count = room(16 + kSize * kSize * 4);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	const float cleared = s.writes & (s.writes - 1) ? 2048.5f / 4096 : 0.5f;   // several targets: a depth between two of depthOf's
	MTLRenderPassDescriptor *pass = passFor(colours, depth, stencil, MTLLoadActionClear);
	pass.depthAttachment.clearDepth = cleared;
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass];
	if (stencil) {
		[e setRenderPipelineState:bands];
		[e setDepthStencilState:state(&kReplace, &kReplace, MTLCompareFunctionAlways, NO)];
		for (int b = 0; b < 8; b++) {
			[e setScissorRect:(MTLScissorRect){ 0, (NSUInteger)b * 8, kSize, 8 }];
			[e setStencilReferenceValue:kBand[b]];
			geometry(e, NO, 0.75);
		}
	}
	[e endEncoding];
	pass = passFor(colours, depth, stencil, MTLLoadActionLoad);
	for (NSUInteger k = 0; samples > 1 && k < colours.count; k++)
		pass.colorAttachments[k].resolveTexture = resolved[k], pass.colorAttachments[k].storeAction = MTLStoreActionStoreAndMultisampleResolve;
	e = [cb renderCommandEncoderWithDescriptor:pass];
	[e setRenderPipelineState:drawn];
	if (!s.noState)
		[e setDepthStencilState:state(s.noStencilState ? NULL : &s.front, s.noStencilState ? NULL : &s.back, s.depthTest ?: MTLCompareFunctionAlways, s.depthWrite)];
	[e setStencilReferenceValue:kReference];
	[e setFragmentBuffer:count offset:0 atIndex:1];
	if (s.bind)
		s.bind(e);
	for (int k = 0; k < MAX(s.draws, 1); k++)
		geometry(e, s.split, 0.75);
	[e endEncoding];
	// the stencil: bit b of it where stencil & 1 << b equals 1 << b
	id<MTLBuffer> stencilIs = nil, depthIs = nil;
	if (stencil) {
		id<MTLTexture> bits = target(MTLPixelFormatR8Unorm, samples), flat = samples > 1 ? target(MTLPixelFormatR8Unorm, 1) : bits;
		id<MTLRenderPipelineState> adds = pipelineFor(shared(@"one"), @[ bits ], depth, stencil, samples, ^(MTLRenderPipelineDescriptor *d) {
			d.colorAttachments[0].blendingEnabled = YES;
			d.colorAttachments[0].sourceRGBBlendFactor = d.colorAttachments[0].destinationRGBBlendFactor = MTLBlendFactorOne;
			d.colorAttachments[0].sourceAlphaBlendFactor = d.colorAttachments[0].destinationAlphaBlendFactor = MTLBlendFactorOne;
		}, &why);
		if (!adds)
			return why;
		pass = passFor(@[ bits ], depth, stencil, MTLLoadActionLoad);
		pass.colorAttachments[0].loadAction = MTLLoadActionClear, pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
		if (samples > 1)
			pass.colorAttachments[0].resolveTexture = flat, pass.colorAttachments[0].storeAction = MTLStoreActionMultisampleResolve;
		e = [cb renderCommandEncoderWithDescriptor:pass];
		[e setRenderPipelineState:adds];
		for (int b = 0; b < 8; b++) {
			const Face bit = { MTLCompareFunctionEqual, 0, 0, 0, 1u << b, 0 };
			const float v = (float)(1 << b) / 255;
			[e setDepthStencilState:state(&bit, &bit, MTLCompareFunctionAlways, NO)];
			[e setStencilReferenceValue:1u << b];
			[e setFragmentBytes:&v length:4 atIndex:0];
			geometry(e, NO, 0.75);
		}
		[e endEncoding];
		stencilIs = copied(cb, flat, 1);
	}
	if (depth && samples == 1) {
		NSError *error = nil;
		id<MTLComputePipelineState> reads = [gDevice newComputePipelineStateWithFunction:shared(@"depths") error:&error];
		if (!reads)
			return error.localizedDescription;
		depthIs = room(kSize * kSize * 4);
		id<MTLComputeCommandEncoder> c = [cb computeCommandEncoder];
		[c setComputePipelineState:reads];
		[c setTexture:depth atIndex:0];
		[c setBuffer:depthIs offset:0 atIndex:0];
		[c dispatchThreads:MTLSizeMake(kSize, kSize, 1) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
		[c endEncoding];
	}
	NSMutableArray<id<MTLBuffer>> *coloursAre = [NSMutableArray array];
	for (id<MTLTexture> t in resolved)
		[coloursAre addObject:copied(cb, t, 4)];
	if ((why = finish(cb)))
		return why;
	int bad = 0;
	NSString *first = nil;
	for (int y = 0; y < kSize; y++)
		for (int x = 0; x < kSize; x++) {
			const int i = y * kSize + x;
			const uint32_t exported = s.plain ? kReference : s.value ? s.value(x, y) : (uint32_t)(x * 7 + y * 13);
			const float z = s.depthOut ? (float)i / 4096 : 0.75f;
			uint8_t want = kBand[y / 8];
			float wantDepth = cleared;
			const BOOL kept = !(s.dropped && s.dropped(x, y));
			BOOL shows = NO;   // (by any of the draws)
			for (int k = 0; k < MAX(s.draws, 1) && kept; k++) {
				const BOOL near = s.noState || !depth || compares(s.depthTest ?: MTLCompareFunctionAlways, z, wantDepth);
				BOOL passes = near;
				if (stencil && !s.noState && !s.noStencilState)
					want = tested(s.split && x >= kSize / 2 ? s.back : s.front, want, (uint8_t)exported, near, &passes);
				if (passes && depth && s.depthWrite && !s.noState)
					wantDepth = z;
				shows |= passes;
			}
			if (stencil && ((const uint8_t *)stencilIs.contents)[i] != want && !bad++)
				first = [NSString stringWithFormat:@"stencil at %d,%d: 0x%02x, not 0x%02x", x, y, ((const uint8_t *)stencilIs.contents)[i], want];
			if (depthIs && ((const float *)depthIs.contents)[i] != wantDepth && !bad++)
				first = [NSString stringWithFormat:@"depth at %d,%d: %g, not %g", x, y, ((const float *)depthIs.contents)[i], wantDepth];
			for (int k = 0; k < s.colours; k++) {
				const uint32_t drawnColour = (uint32_t)x | (uint32_t)y << 8 | (uint32_t)(16 * k) << 16 | 0xff000000u;
				const uint32_t wantColour = shows && (s.writes >> k & 1) ? drawnColour : 0x11111111u * (uint32_t)(k + 1);
				const uint32_t is = ((const uint32_t *)coloursAre[(NSUInteger)k].contents)[i];
				if (is != wantColour && !bad++)
					first = [NSString stringWithFormat:@"target %d at %d,%d: 0x%08x, not 0x%08x", k, x, y, is, wantColour];
			}
		}
	const uint32_t ran = *(const uint32_t *)count.contents;
	if (!bad && s.counts && ran != kSize * kSize)
		return [NSString stringWithFormat:@"%u fragments ran, not %d", ran, kSize * kSize];
	return bad ? [NSString stringWithFormat:@"%@; %d wrong", first, bad] : nil;
}

#define F(outputs, arguments, code) \
	@"struct O { " outputs " };\nfragment O f(V in [[stage_in]]" arguments ") { const uint2 q = uint2(in.p.xy); " code " }\n"

static void stencils(void) {
	const MTLPixelFormat s8 = MTLPixelFormatStencil8, ds = MTLPixelFormatDepth32Float_Stencil8;
	NSString *const alone = F("uint s [[stencil]];", "", "return { value(q) };");
	if (next())
		result(@"stencil alone, values up to 255", shoot((Shot){ .body = F("uint s [[stencil]];", "", "return { value(q) & 255 };"), .stencil = s8, .front = kReplace, .back = kReplace }));
	if (next())
		result(@"stencil alone, the low 8 bits of larger values", shoot((Shot){ .body = alone, .stencil = s8, .front = kReplace, .back = kReplace }));
	if (next())
		result(@"stencil alone, Depth32Float_Stencil8", shoot((Shot){ .body = alone, .stencil = ds, .front = kReplace, .back = kReplace }));
	if (next())
		result(@"stencil, a constant", shoot((Shot){ .body = F("uint s [[stencil]];", "", "return { 110 };"), .stencil = s8, .front = kReplace, .back = kReplace,
		                                             .value = ^(int x, int y) { (void)x, (void)y; return 110u; } }));
	static const char *const kTests[8] = { "never", "less", "equal", "less or equal", "greater", "not equal", "greater or equal", "always" };
	for (int k = 0; k < 8; k++)
		if (next()) {
			const Face f = { (MTLCompareFunction)k, MTLStencilOperationInvert, MTLStencilOperationKeep, MTLStencilOperationReplace, 0x3c, 0x5b };
			result([NSString stringWithFormat:@"stencil tested: %s, read mask 0x3c, write mask 0x5b", kTests[k]],
			       shoot((Shot){ .body = F("float4 c [[color(0)]]; uint s [[stencil]];", "", "return { colour(q, 0), value(q) };"), .stencil = s8, .front = f, .back = f,
			                     .colours = 1, .writes = 1 }));
		}
	if (next()) {
		NSString *why = nil;
		for (int k = 0; k < 8 && !why; k++) {
			const Face f = { MTLCompareFunctionGreater, (MTLStencilOperation)(7 - k), MTLStencilOperationKeep, (MTLStencilOperation)k, 0xff, 0xff };
			if ((why = shoot((Shot){ .body = alone, .stencil = s8, .front = f, .back = f })))
				why = [NSString stringWithFormat:@"operation %d: %@", k, why];
		}
		result(@"stencil: each operation, passed and failed", why);
	}
	if (next()) {
		const Face front = { MTLCompareFunctionGreater, MTLStencilOperationZero, MTLStencilOperationKeep, MTLStencilOperationReplace, 0xf0, 0x0f };
		const Face back = { MTLCompareFunctionNotEqual, MTLStencilOperationReplace, MTLStencilOperationKeep, MTLStencilOperationInvert, 0x0f, 0xf0 };
		result(@"stencil: front and back faces apart", shoot((Shot){ .body = alone, .stencil = s8, .front = front, .back = back, .split = YES }));
	}
	const Face depthFace = { MTLCompareFunctionNotEqual, MTLStencilOperationZero, MTLStencilOperationInvert, MTLStencilOperationReplace, 0x7f, 0xff };
	if (next())
		result(@"depth and stencil", shoot((Shot){ .body = F("float d [[depth(any)]]; uint s [[stencil]];", "", "return { depthOf(q), value(q) };"), .stencil = ds,
		                                           .front = depthFace, .back = depthFace, .depthTest = MTLCompareFunctionLess, .depthWrite = YES, .depthOut = YES }));
	if (next())
		result(@"stencil and depth, the other way round", shoot((Shot){ .body = F("uint s [[stencil]]; float d [[depth(any)]];", "", "return { value(q), depthOf(q) };"), .stencil = ds,
		                                           .front = depthFace, .back = depthFace, .depthTest = MTLCompareFunctionGreaterEqual, .depthWrite = YES, .depthOut = YES }));
	if (next())
		result(@"stencil, the vertices' depth tested", shoot((Shot){ .body = alone, .stencil = ds, .front = depthFace, .back = depthFace, .depthTest = MTLCompareFunctionLess, .depthWrite = YES }));
	BOOL (^const odd)(int, int) = ^BOOL(int x, int y) { (void)x; return y & 1; };
	if (next())
		result(@"stencil and an empty sample mask in odd rows", shoot((Shot){ .body = F("uint s [[stencil]]; uint m [[sample_mask]];", "", "return { value(q), q.y & 1 ? 0u : ~0u };"),
		                                           .stencil = s8, .front = kReplace, .back = kReplace, .dropped = odd }));
	if (next())
		result(@"colour, depth, stencil and sample mask", shoot((Shot){ .body = F("float4 c [[color(0)]]; float d [[depth(any)]]; uint s [[stencil]]; uint m [[sample_mask]];", "",
		                                           "return { colour(q, 0), depthOf(q), value(q), q.y & 1 ? 0u : ~0u };"), .stencil = ds, .front = depthFace, .back = depthFace,
		                                           .depthTest = MTLCompareFunctionLess, .depthWrite = YES, .depthOut = YES, .dropped = odd, .colours = 1, .writes = 1 }));
	if (next())
		result(@"stencil and target 1 of two", shoot((Shot){ .body = F("uint s [[stencil]]; float4 c [[color(1)]];", "", "return { value(q), colour(q, 1) };"), .stencil = s8,
		                                           .front = depthFace, .back = depthFace, .colours = 2, .writes = 2 }));
	if (next())
		result(@"stencil, depth and targets 0 and 1", shoot((Shot){ .body = F("float4 a [[color(0)]]; float4 b [[color(1)]]; float d [[depth(any)]]; uint s [[stencil]];", "",
		                                           "return { colour(q, 0), colour(q, 1), depthOf(q), value(q) };"), .stencil = ds, .front = kReplace, .back = kReplace,
		                                           .depthTest = MTLCompareFunctionLess, .depthWrite = YES, .depthOut = YES, .colours = 2, .writes = 3 }));
	BOOL (^const some)(int, int) = ^BOOL(int x, int y) { return (x + y) % 3 == 0; };
	if (next())
		result(@"stencil alone and discarded pixels", shoot((Shot){ .body = F("uint s [[stencil]];", "", "if ((q.x + q.y) % 3 == 0) discard_fragment(); return { value(q) };"),
		                                           .stencil = s8, .front = kReplace, .back = kReplace, .dropped = some }));
	if (next())
		result(@"colour, stencil and discarded pixels", shoot((Shot){ .body = F("float4 c [[color(0)]]; uint s [[stencil]];", "", "if ((q.x + q.y) % 3 == 0) discard_fragment(); return { colour(q, 0), value(q) };"),
		                                           .stencil = s8, .front = kReplace, .back = kReplace, .dropped = some, .colours = 1, .writes = 1 }));
	if (next())
		result(@"stencil alone, every pixel discarded", shoot((Shot){ .body = F("uint s [[stencil]];", "", "discard_fragment(); return { value(q) };"), .stencil = s8,
		                                           .front = kReplace, .back = kReplace, .dropped = ^BOOL(int x, int y) { (void)x, (void)y; return YES; } }));
	for (int samples = 2; samples <= 4; samples += 2) {
		if (next())
			result([NSString stringWithFormat:@"stencil alone, %d samples", samples], shoot((Shot){ .body = alone, .stencil = s8, .front = depthFace, .back = depthFace, .samples = samples }));
		if (next())
			result([NSString stringWithFormat:@"colour, depth and stencil, %d samples", samples],
			       shoot((Shot){ .body = F("float4 c [[color(0)]]; float d [[depth(any)]]; uint s [[stencil]];", "", "return { colour(q, 0), depthOf(q), value(q) };"), .stencil = ds,
			                     .front = depthFace, .back = depthFace, .depthTest = MTLCompareFunctionLess, .depthWrite = YES, .depthOut = YES, .samples = samples, .colours = 1, .writes = 1 }));
	}
	NSString *const beside = F("float4 c [[color(0)]]; uint s [[stencil]];", "", "return { colour(q, 0), value(q) };");
	if (next())
		result(@"stencil written, a pass without a stencil", shoot((Shot){ .body = beside, .stencil = s8, .unmasked = YES, .noStencilState = YES, .colours = 1, .writes = 1 }));
	if (next())
		result(@"stencil and depth written, a pass with a depth only", shoot((Shot){ .body = F("float4 c [[color(0)]]; float d [[depth(any)]]; uint s [[stencil]];", "",
		                                           "return { colour(q, 0), depthOf(q), value(q) };"), .depth = MTLPixelFormatDepth32Float, .noStencilState = YES,
		                                           .depthTest = MTLCompareFunctionLess, .depthWrite = YES, .depthOut = YES, .colours = 1, .writes = 1 }));
	if (next())
		result(@"stencil written, no depth-stencil state", shoot((Shot){ .body = beside, .stencil = s8, .noState = YES, .colours = 1, .writes = 1 }));
	if (next())
		result(@"stencil written, a state without a stencil test", shoot((Shot){ .body = beside, .stencil = ds, .noStencilState = YES, .colours = 1, .writes = 1 }));
	if (next())
		result(@"stencil: three equal draws, each sees the last", shoot((Shot){ .body = alone, .stencil = s8, .draws = 3,
		                                           .front = { MTLCompareFunctionNotEqual, MTLStencilOperationInvert, MTLStencilOperationKeep, MTLStencilOperationReplace, 0xff, 0xff } }));
	if (next())
		result(@"stencil and a buffer's atomic", shoot((Shot){ .body = F("uint s [[stencil]];", ", device atomic_uint *n [[buffer(1)]]", "atomic_fetch_add_explicit(n, 1, memory_order_relaxed); return { value(q) };"),
		                                           .stencil = s8, .front = depthFace, .back = depthFace, .counts = YES }));
}

// ANGLE's blitStencilFS and blitDepthStencilFS in their form (its shaders/blit.metal): the source's kind a function constant, a constexpr sampler, an explicit
// level, coordinates interpolated without perspective. The sources are colour textures of the values.
static NSString *const kAngle =
	@"constant int kDepthKind [[function_constant(4)]];\nconstant int kStencilKind [[function_constant(5)]];\n"
	 "constant bool kDepth2D = kDepthKind == 0;\nconstant bool kDepthArray = kDepthKind == 1;\nconstant bool kStencil2D = kStencilKind == 0;\nconstant bool kStencilArray = kStencilKind == 1;\n"
	 "struct BlitParams { float4 srcTexCoords; int srcLevel; int srcLayer; bool dstLuminance; uint8_t padding[7]; };\n"
	 "struct BlitVSOut { float4 position [[position]]; float2 texCoords [[center_no_perspective, user(locn1)]]; };\n"
	 "vertex BlitVSOut blitVS(uint vid [[vertex_id]], constant BlitParams &options [[buffer(0)]]) {\n"
	 "	BlitVSOut o; o.position.xy = select(float2(-1), float2(1), bool2(vid & uint2(2, 1))); o.position.zw = float2(0, 1);\n"
	 "	o.texCoords = select(options.srcTexCoords.xy, options.srcTexCoords.zw, bool2(vid & uint2(2, 1))); return o; }\n"
	 "struct StencilOut { uint32_t stencil [[stencil]]; };\nstruct DepthStencilOut { float depth [[depth(any)]]; uint32_t stencil [[stencil]]; };\n"
	 "static uint32_t sampleStencil(texture2d<uint32_t> t [[function_constant(kStencil2D)]], texture2d_array<uint32_t> a [[function_constant(kStencilArray)]], float2 c, int level_, int layer) {\n"
	 "	constexpr sampler s(mag_filter::nearest, min_filter::nearest); uint4 o;\n"
	 "	switch (kStencilKind) { case 0: o = t.sample(s, c, level(level_)); break; case 1: o = a.sample(s, c, layer, level(level_)); break; } return o.r; }\n"
	 "static float sampleDepth(texture2d<float> t [[function_constant(kDepth2D)]], texture2d_array<float> a [[function_constant(kDepthArray)]], float2 c, constant BlitParams &options) {\n"
	 "	constexpr sampler s(mag_filter::nearest, min_filter::nearest); float4 o;\n"
	 "	switch (kDepthKind) { case 0: o = t.sample(s, c, level(options.srcLevel)); break; case 1: o = a.sample(s, c, options.srcLayer, level(options.srcLevel)); break; } return o.r; }\n"
	 "fragment StencilOut blitStencilFS(BlitVSOut in [[stage_in]], texture2d<uint32_t> t [[texture(1), function_constant(kStencil2D)]],\n"
	 "	texture2d_array<uint32_t> a [[texture(1), function_constant(kStencilArray)]], constant BlitParams &options [[buffer(0)]]) {\n"
	 "	StencilOut re; re.stencil = sampleStencil(t, a, in.texCoords, options.srcLevel, options.srcLayer); return re; }\n"
	 "fragment DepthStencilOut blitDepthStencilFS(BlitVSOut in [[stage_in]], texture2d<float> d [[texture(0), function_constant(kDepth2D)]],\n"
	 "	texture2d_array<float> da [[texture(0), function_constant(kDepthArray)]], texture2d<uint32_t> t [[texture(1), function_constant(kStencil2D)]],\n"
	 "	texture2d_array<uint32_t> a [[texture(1), function_constant(kStencilArray)]], constant BlitParams &options [[buffer(0)]]) {\n"
	 "	DepthStencilOut re; re.depth = sampleDepth(d, da, in.texCoords, options); re.stencil = sampleStencil(t, a, in.texCoords, options.srcLevel, options.srcLayer); return re; }\n";

static NSString *angle(BOOL depth, BOOL array) {
	NSString *why = nil;
	MTLFunctionConstantValues *kinds = [MTLFunctionConstantValues new];
	const int kind = array;
	[kinds setConstantValue:&kind type:MTLDataTypeInt atIndex:4], [kinds setConstantValue:&kind type:MTLDataTypeInt atIndex:5];
	id<MTLFunction> v = function(kAngle, @"blitVS", nil, &why), f = v ? function(kAngle, depth ? @"blitDepthStencilFS" : @"blitStencilFS", kinds, &why) : nil;
	if (!f)
		return why;
	id<MTLTexture> from[2];
	for (int k = 0; k < 2; k++) {
		MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:k ? MTLPixelFormatR8Uint : MTLPixelFormatR32Float width:kSize height:kSize mipmapped:NO];
		if (array)
			d.textureType = MTLTextureType2DArray, d.arrayLength = 3;
		d.usage = MTLTextureUsageShaderRead;
		from[k] = [gDevice newTextureWithDescriptor:d];
		for (int layer = 0; layer < (array ? 3 : 1); layer++) {
			static float depths[kSize * kSize];
			static uint8_t stencil[kSize * kSize];
			for (int i = 0; i < kSize * kSize; i++)
				depths[i] = (float)((i * 5 + layer * 100) % 4096) / 4096, stencil[i] = (uint8_t)(i * 3 + i / kSize + layer * 9);
			[from[k] replaceRegion:MTLRegionMake2D(0, 0, kSize, kSize) mipmapLevel:0 slice:(NSUInteger)layer withBytes:k ? (void *)stencil : (void *)depths
			           bytesPerRow:kSize * (k ? 1 : 4) bytesPerImage:0];
		}
	}
	const int layer = array ? 2 : 0;
	id<MTLTexture> ds = target(MTLPixelFormatDepth32Float_Stencil8, 1);
	id<MTLRenderPipelineState> p = pipelineFor(f, @[], ds, ds, 1, ^(MTLRenderPipelineDescriptor *d) { d.vertexFunction = v; }, &why);
	if (!p)
		return why;
	struct { float at[4]; int level, layer; uint8_t rest[8]; } options = { { 0, 1, 1, 0 }, 0, layer, { 0 } };
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:passFor(@[], ds, ds, MTLLoadActionClear)];
	[e setRenderPipelineState:p];
	[e setDepthStencilState:state(&kReplace, &kReplace, MTLCompareFunctionAlways, depth)];
	[e setVertexBytes:&options length:sizeof options atIndex:0];
	[e setFragmentBytes:&options length:sizeof options atIndex:0];
	[e setFragmentTexture:from[0] atIndex:0];
	[e setFragmentTexture:from[1] atIndex:1];
	[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
	[e endEncoding];
	// read back: a pixel's stencil by the test against what it should be (the value as [[color]] input would need the stencil sampled): eight bits
	id<MTLTexture> bits = target(MTLPixelFormatR8Unorm, 1);
	id<MTLRenderPipelineState> adds = pipelineFor(shared(@"one"), @[ bits ], ds, ds, 1, ^(MTLRenderPipelineDescriptor *d) {
		d.colorAttachments[0].blendingEnabled = YES;
		d.colorAttachments[0].sourceRGBBlendFactor = d.colorAttachments[0].destinationRGBBlendFactor = MTLBlendFactorOne;
	}, &why);
	NSError *error = nil;
	id<MTLComputePipelineState> reads = [gDevice newComputePipelineStateWithFunction:shared(@"depths") error:&error];
	if (!adds || !reads)
		return why ?: error.localizedDescription;
	MTLRenderPassDescriptor *pass = passFor(@[ bits ], ds, ds, MTLLoadActionLoad);
	pass.colorAttachments[0].loadAction = MTLLoadActionClear, pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
	e = [cb renderCommandEncoderWithDescriptor:pass];
	[e setRenderPipelineState:adds];
	for (int b = 0; b < 8; b++) {
		const Face bit = { MTLCompareFunctionEqual, 0, 0, 0, 1u << b, 0 };
		const float one = (float)(1 << b) / 255;
		[e setDepthStencilState:state(&bit, &bit, MTLCompareFunctionAlways, NO)];
		[e setStencilReferenceValue:1u << b];
		[e setFragmentBytes:&one length:4 atIndex:0];
		geometry(e, NO, 0.75);
	}
	[e endEncoding];
	id<MTLBuffer> stencilIs = copied(cb, bits, 1), depthIs = room(kSize * kSize * 4);
	id<MTLComputeCommandEncoder> c = [cb computeCommandEncoder];
	[c setComputePipelineState:reads];
	[c setTexture:ds atIndex:0];
	[c setBuffer:depthIs offset:0 atIndex:0];
	[c dispatchThreads:MTLSizeMake(kSize, kSize, 1) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
	[c endEncoding];
	if ((why = finish(cb)))
		return why;
	for (int i = 0; i < kSize * kSize; i++) {
		const uint8_t s = (uint8_t)(i * 3 + i / kSize + layer * 9), is = ((const uint8_t *)stencilIs.contents)[i];
		const float z = depth ? (float)((i * 5 + layer * 100) % 4096) / 4096 : 0.5f, zIs = ((const float *)depthIs.contents)[i];
		if (s != is || z != zIs)
			return [NSString stringWithFormat:@"at %d,%d: stencil 0x%02x, not 0x%02x; depth %g, not %g", i % kSize, i / kSize, is, s, zIs, z];
	}
	return nil;
}

// ---- colours for any of the targets

typedef enum { Unorm8, Half4, Uint8, Short4, Float4, Uint1, Short2, Kinds } Kind;
static const struct { MTLPixelFormat format; int bytes; const char *type, *of; } kKinds[Kinds] = {   // `of` v, four small whole numbers
	[Unorm8] = { MTLPixelFormatRGBA8Unorm, 4, "float4", "float4(v) / 255" }, [Half4] = { MTLPixelFormatRGBA16Float, 8, "half4", "half4(v)" },
	[Uint8] = { MTLPixelFormatRGBA8Uint, 4, "uint4", "uint4(v)" },           [Short4] = { MTLPixelFormatRGBA16Sint, 8, "short4", "short4(v - 40)" },
	[Float4] = { MTLPixelFormatRGBA32Float, 16, "float4", "float4(v)" },     [Uint1] = { MTLPixelFormatR32Uint, 4, "uint", "uint(v.x + 1000 * v.y)" },
	[Short2] = { MTLPixelFormatRG16Sint, 4, "short2", "short2(v.xy - 40)" },
};
static uint16_t halfOf(int v) {   // of a whole number from 0 to 2047
	if (!v)
		return 0;
	const int lg = 31 - __builtin_clz((unsigned)v);
	return (uint16_t)((lg + 15) << 10 | (v << (10 - lg) & 0x3ff));
}
static void encoded(Kind kind, const int v[4], uint8_t to[16]) {
	memset(to, 0, 16);
	for (int c = 0; c < 4; c++)
		switch (kind) {
		case Unorm8: case Uint8: to[c] = (uint8_t)v[c]; break;
		case Half4: ((uint16_t *)(void *)to)[c] = halfOf(v[c]); break;
		case Short4: ((int16_t *)(void *)to)[c] = (int16_t)(v[c] - 40); break;
		case Short2: if (c < 2) ((int16_t *)(void *)to)[c] = (int16_t)(v[c] - 40); break;
		case Float4: ((float *)(void *)to)[c] = (float)v[c]; break;
		default: *(uint32_t *)(void *)to = (uint32_t)(v[0] + 1000 * v[1]); break;
		}
}

typedef struct {
	int count, targets[4];          // what the function returns, in its struct's order
	int bound, formats;             // bit k: the pass has a texture at k, the pipeline a format
	Kind kind[8];
	BOOL masked, added, depths, discards, counts;   // depths: three draws at different depths; added: Unorm8 targets of odd index blend one plus one
	MTLColorWriteMask mask[8];
	int samples;
} Colours;

static NSString *paint(Colours s) {
	NSMutableString *body = [NSMutableString stringWithString:@"struct O { "], *values = [NSMutableString string];
	for (int i = 0; i < s.count; i++) {
		const int k = s.targets[i];
		[body appendFormat:@"%s c%d [[color(%d)]]; ", kKinds[s.kind[k]].type, k, k];
		[values appendFormat:@"{ const int4 v = int4(q.x, q.y, 10 * %d + 3 + n, 200 + %d); o.c%d = %s; } ", k, k, k, kKinds[s.kind[k]].of];
	}
	[body appendFormat:@"};\nfragment O f(V in [[stage_in]], constant int &n [[buffer(0)]]%s) { const uint2 q = uint2(in.p.xy); O o; %s%s%@return o; }\n",
	                   s.counts ? ", device atomic_uint *a [[buffer(1)]]" : "", s.counts ? "atomic_fetch_add_explicit(a, 1, memory_order_relaxed); " : "",
	                   s.discards ? "if ((q.x + q.y) % 3 == 0) discard_fragment(); " : "", values];
	NSString *why = nil;
	id<MTLFunction> f = function(s.count ? body : @"fragment void f(device atomic_uint *a [[buffer(1)]]) { atomic_fetch_add_explicit(a, 1, memory_order_relaxed); }\n", @"f", nil, &why);
	if (!f)
		return why;
	const int samples = MAX(s.samples, 1);
	id<MTLTexture> textures[8] = { nil }, flat[8] = { nil }, depth = s.depths ? target(MTLPixelFormatDepth32Float, samples) : nil;
	MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
	for (int k = 0; k < 8; k++)
		if (s.bound >> k & 1) {
			MTLRenderPassColorAttachmentDescriptor *a = pass.colorAttachments[k];
			textures[k] = flat[k] = target(kKinds[s.kind[k]].format, samples);
			if (!textures[k])
				return @"no texture";
			const double scale = s.kind[k] == Unorm8 ? 255 : 1, less = s.kind[k] == Short4 || s.kind[k] == Short2 ? 40 : 0;
			a.texture = textures[k], a.loadAction = MTLLoadActionClear, a.storeAction = MTLStoreActionStore;
			a.clearColor = s.kind[k] == Uint1 ? MTLClearColorMake(90 + k + 91000, 0, 0, 0)
			                                  : MTLClearColorMake((90 + k - less) / scale, (91 - less) / scale, (92 - less) / scale, (93 - less) / scale);
			if (samples > 1)
				a.resolveTexture = flat[k] = target(kKinds[s.kind[k]].format, 1), a.storeAction = MTLStoreActionMultisampleResolve;
		}
	if (depth)
		pass.depthAttachment.texture = depth, pass.depthAttachment.loadAction = MTLLoadActionClear, pass.depthAttachment.clearDepth = 1;
	id<MTLRenderPipelineState> p = pipelineFor(f, @[], depth, nil, samples, ^(MTLRenderPipelineDescriptor *d) {
		for (int k = 0; k < 8; k++)
			if (s.formats >> k & 1) {
				d.colorAttachments[k].pixelFormat = kKinds[s.kind[k]].format;
				d.colorAttachments[k].writeMask = s.masked ? s.mask[k] : MTLColorWriteMaskAll;
				if (s.added && s.kind[k] == Unorm8 && k & 1) {
					d.colorAttachments[k].blendingEnabled = YES;
					d.colorAttachments[k].destinationRGBBlendFactor = d.colorAttachments[k].destinationAlphaBlendFactor = MTLBlendFactorOne;
				}
			}
	}, &why);
	if (!p)
		return why;
	id<MTLBuffer> count = room(16);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass];
	[e setRenderPipelineState:p];
	[e setFragmentBuffer:count offset:0 atIndex:1];
	if (depth)
		[e setDepthStencilState:state(NULL, NULL, MTLCompareFunctionLess, YES)];
	for (int n = 0; n < (depth ? 3 : 1); n++) {   // at 0.5, behind it, and before it in the right half
		if (n == 2)
			[e setScissorRect:(MTLScissorRect){ kSize / 2, 0, kSize / 2, kSize }];
		[e setFragmentBytes:&n length:4 atIndex:0];
		geometry(e, NO, n == 0 ? 0.5f : n == 1 ? 0.75f : 0.25f);
	}
	[e endEncoding];
	id<MTLBuffer> is[8] = { nil };
	for (int k = 0; k < 8; k++)
		if (flat[k])
			is[k] = copied(cb, flat[k], (NSUInteger)kKinds[s.kind[k]].bytes);
	if ((why = finish(cb)))
		return why;
	int bad = 0;
	NSString *first = nil;
	for (int k = 0; k < 8; k++) {
		BOOL writes = NO;
		for (int i = 0; i < s.count; i++)
			writes |= s.targets[i] == k && (s.formats >> k & 1);
		for (int i = 0; is[k] && i < kSize * kSize; i++) {
			const int x = i % kSize, y = i / kSize, v[4] = { x, y, 10 * k + 3 + (depth && x >= kSize / 2 ? 2 : 0), 200 + k };
			int want[4] = { 90 + k, 91, 92, 93 };
			for (int c = 0; c < 4 && writes && !(s.discards && (x + y) % 3 == 0); c++)
				if (!s.masked || s.mask[k] >> (3 - c) & 1)
					want[c] = s.added && s.kind[k] == Unorm8 && k & 1 ? MIN(want[c] + v[c], 255) : v[c];
			uint8_t bytes[16];
			encoded(s.kind[k], want, bytes);
			const uint8_t *got = (const uint8_t *)is[k].contents + i * kKinds[s.kind[k]].bytes;
			if (memcmp(got, bytes, (size_t)kKinds[s.kind[k]].bytes) && !bad++)
				first = [NSString stringWithFormat:@"target %d (%s) at %d,%d: %08x %08x, not %08x %08x", k, kKinds[s.kind[k]].type, x, y, ((const uint32_t *)(const void *)got)[0],
				                                   kKinds[s.kind[k]].bytes > 4 ? ((const uint32_t *)(const void *)got)[1] : 0, ((uint32_t *)(void *)bytes)[0], ((uint32_t *)(void *)bytes)[1]];
		}
	}
	const uint32_t ran = *(const uint32_t *)count.contents;
	if (!bad && s.counts && ran != kSize * kSize)
		return [NSString stringWithFormat:@"%u fragments ran, not %d", ran, kSize * kSize];
	return bad ? [NSString stringWithFormat:@"%@; %d wrong", first, bad] : nil;
}

static void colours(void) {
	for (int mixed = 0; mixed < 2; mixed++)
		for (int set = 1; set < 16; set++)
			if (next()) {
				Colours s = { .bound = 15, .formats = 15, .kind = { mixed ? Half4 : Unorm8, mixed ? Uint8 : Unorm8, mixed ? Short4 : Unorm8, mixed ? Float4 : Unorm8 } };
				NSMutableString *name = [NSMutableString stringWithFormat:@"%s, of four targets:", mixed ? "half4, uint4, short4, float4" : "float4"];
				for (int k = 0; k < 4; k++)
					if (set >> k & 1)
						s.targets[s.count++] = k, [name appendFormat:@" %d", k];
				result(name, paint(s));
			}
	if (next())
		result(@"targets 3, 1, 2 in this order", paint((Colours){ .count = 3, .targets = { 3, 1, 2 }, .bound = 15, .formats = 15, .kind = { Unorm8, Half4, Uint1, Short2 } }));
	if (next())
		result(@"targets 2, 0, 3 in this order", paint((Colours){ .count = 3, .targets = { 2, 0, 3 }, .bound = 15, .formats = 15, .kind = { Uint1, Unorm8, Short2, Half4 } }));
	if (next())
		result(@"targets 5 and 7 of eight", paint((Colours){ .count = 2, .targets = { 5, 7 }, .bound = 255, .formats = 255 }));
	if (next())
		result(@"targets 1, 2, 3 with write masks of their own", paint((Colours){ .count = 3, .targets = { 1, 2, 3 }, .bound = 15, .formats = 15, .masked = YES,
			.mask = { MTLColorWriteMaskAll, MTLColorWriteMaskRed, MTLColorWriteMaskGreen | MTLColorWriteMaskAlpha, MTLColorWriteMaskBlue } }));
	if (next())
		result(@"targets 1, 2, 3, the first masked off", paint((Colours){ .count = 3, .targets = { 1, 2, 3 }, .bound = 15, .formats = 15, .masked = YES,
			.mask = { MTLColorWriteMaskAll, MTLColorWriteMaskNone, MTLColorWriteMaskAll, MTLColorWriteMaskAll } }));
	if (next())
		result(@"targets 1 and 2, all masked off", paint((Colours){ .count = 2, .targets = { 1, 2 }, .bound = 15, .formats = 15, .masked = YES }));
	if (next())
		result(@"targets 1, 2, 3, two of them blended", paint((Colours){ .count = 3, .targets = { 1, 2, 3 }, .bound = 15, .formats = 15, .added = YES }));
	if (next())
		result(@"targets 1, 2, 3, the pass without 2", paint((Colours){ .count = 3, .targets = { 1, 2, 3 }, .bound = 11, .formats = 11 }));
	if (next())
		result(@"targets 1, 2, 3, the pass without 1", paint((Colours){ .count = 3, .targets = { 1, 2, 3 }, .bound = 13, .formats = 13 }));
	if (next())
		result(@"targets 1, 2, 3, the pipeline without a format for 2", paint((Colours){ .count = 3, .targets = { 1, 2, 3 }, .bound = 15, .formats = 11 }));
	if (next())
		result(@"targets 1, 2, 3 and discarded pixels", paint((Colours){ .count = 3, .targets = { 1, 2, 3 }, .bound = 15, .formats = 15, .discards = YES }));
	if (next())
		result(@"targets 1, 2, 3, three draws and a depth test", paint((Colours){ .count = 3, .targets = { 1, 2, 3 }, .bound = 15, .formats = 15, .depths = YES }));
	if (next())
		result(@"targets 1 and 3, 4 samples, a depth test", paint((Colours){ .count = 2, .targets = { 1, 3 }, .bound = 15, .formats = 15, .depths = YES, .samples = 4 }));
	if (next())
		result(@"targets 1 and 2, the pass has 0 only: fragments run", paint((Colours){ .count = 2, .targets = { 1, 2 }, .bound = 1, .formats = 1, .counts = YES }));
	if (next())
		result(@"target 1, the pass has 0 only: fragments run", paint((Colours){ .count = 1, .targets = { 1 }, .bound = 1, .formats = 1, .counts = YES }));
	if (next())
		result(@"no colour, the pass has target 1 only: fragments run", paint((Colours){ .bound = 2, .formats = 2, .counts = YES }));
	// a clear as MoltenVK's vkCmdClearAttachments draws it: the targets it clears, the vertices' depth, the reference value
	if (next())
		result(@"targets 1 and 2, depth and reference value written", shoot((Shot){ .body = F("float4 a [[color(1)]]; float4 b [[color(2)]];", "", "return { colour(q, 1), colour(q, 2) };"),
			.stencil = MTLPixelFormatDepth32Float_Stencil8, .front = kReplace, .back = kReplace, .plain = YES, .depthWrite = YES, .colours = 3, .writes = 6 }));
	if (next())
		result(@"targets 1 and 2, depth and stencil exported", shoot((Shot){ .body = F("float4 b [[color(2)]]; uint s [[stencil]]; float4 a [[color(1)]]; float d [[depth(any)]];", "",
			"return { colour(q, 2), value(q), colour(q, 1), depthOf(q) };"), .stencil = MTLPixelFormatDepth32Float_Stencil8, .front = kReplace, .back = kReplace,
			.depthTest = MTLCompareFunctionLess, .depthWrite = YES, .depthOut = YES, .colours = 3, .writes = 6 }));
}

// ---- what is refused, with an error and nothing drawn

static void refusals(void) {
	NSString *why = nil;
	if (next()) {
		id<MTLFunction> f = function(F("uint s [[stencil]];", "", "return { value(q) };"), @"f", nil, &why);
		NSString *said = nil;
		id p = f ? pipelineFor(f, @[], nil, nil, 1, ^(MTLRenderPipelineDescriptor *d) { d.stencilAttachmentPixelFormat = MTLPixelFormatRGBA8Unorm; }, &said) : nil;
		result(@"refused: a colour format for the stencil", why ?: p ? @"made" : said.length ? nil : @"no error");
	}
	if (next()) {
		why = nil;
		id<MTLFunction> f = function(F("float4 a [[color(1)]]; float4 b [[color(2)]];", "", "return { colour(q, 1), colour(q, 2) };"), @"f", nil, &why);
		id<MTLRenderPipelineState> p = f ? pipelineFor(f, @[], nil, nil, 1, ^(MTLRenderPipelineDescriptor *d) {
			d.colorAttachments[1].pixelFormat = MTLPixelFormatRGBA8Unorm, d.colorAttachments[2].pixelFormat = MTLPixelFormatRGBA16Float;
		}, &why) : nil;
		if (p) {
			MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
			for (NSUInteger k = 1; k < 3; k++)
				pass.colorAttachments[k].texture = target(MTLPixelFormatRGBA8Unorm, 1), pass.colorAttachments[k].loadAction = MTLLoadActionClear;
			id<MTLCommandBuffer> cb = [gQueue commandBuffer];
			id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass];
			[e setRenderPipelineState:p];
			geometry(e, NO, 0.5);
			[e endEncoding];
			why = finish(cb) ? nil : @"drawn";
		}
		result(@"refused: target 2 of another format than the pipeline's", why);
	}
}

int main(int argc, char **argv) {
	setvbuf(stdout, NULL, _IOLBF, 0);
	if (argc > 1)
		gFrom = atoi(argv[1]), gTo = argc > 2 ? atoi(argv[2]) : gFrom;
	@autoreleasepool {
		gDevice = MTLCreateSystemDefaultDevice();
		gQueue = [gDevice newCommandQueue];
		printf("%s\n", gDevice.name.UTF8String);
		stencils();
		for (int k = 0; k < 4; k++)
			if (next())
				result([NSString stringWithFormat:@"ANGLE's %s from a %s", k & 1 ? "blitDepthStencilFS" : "blitStencilFS", k & 2 ? "layer of an array" : "2D texture"], angle(k & 1, k >> 1));
		colours();
		refusals();
		// last: a shader that waits for the waves before it (raster order), whose only export is the stencil's
		if (next())
			result(@"stencil from a raster order group, three draws", shoot((Shot){ .body = F("uint s [[stencil]];", ", device uint *n [[buffer(1), raster_order_group(0)]]",
				"device uint &at = n[4 + q.y * 64 + q.x]; at = at + 1; return { at };"), .stencil = MTLPixelFormatStencil8, .front = kReplace, .back = kReplace, .draws = 3,
				.value = ^(int x, int y) { (void)x, (void)y; return 3u; } }));
	}
	printf("%d of %d cases wrong\n", gWrong, gRun);
	return gWrong != 0 || !gRun;
}
