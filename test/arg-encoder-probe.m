// arg-encoder-probe: argument buffers written by MTLArgumentEncoder and read by a shader, every value checked. The encoders come from the
// function (newArgumentEncoderWithBufferIndex:), from its reflection (newArgumentEncoderWithBufferBinding:), from another encoder (a nested
// argument buffer) and from argument descriptors. The shader's own sizeof says how long each must be: with another length or none, nothing
// is run with it. Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/arg-encoder-probe.m -o arg-encoder-probe
#import <Metal/Metal.h>
#include <math.h>
#include <stdio.h>
#include <string.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"struct Pair { float4 c [[id(0)]]; texture2d<float> t [[id(1)]]; };\n"
"struct Mixed {\n"
"	float f [[id(0)]]; int i [[id(1)]]; device const float *b [[id(4)]]; float4 v [[id(5)]];\n"   // ids with gaps
"	array<texture2d<float>, 3> ts [[id(10)]]; sampler s [[id(20)]]; array<float, 4> k [[id(21)]];\n"
"	Pair pr [[id(40)]] [2]; half3 h [[id(50)]]; float3x3 m [[id(51)]]; bool flag [[id(52)]]; packed_float3 q [[id(53)]];\n"
"	uchar u [[id(54)]]; short2 s2 [[id(55)]]; long l [[id(56)]]; float2x2 m2 [[id(57)]]; char3 c3 [[id(58)]];\n"
"	device const float *bs [[id(60)]] [2]; device float *o [[id(62)]];\n"
"};\n"
"struct Scalars { float a [[id(0)]]; uchar b [[id(1)]]; };\n"   // aligned to 4 bytes
"struct Inner { float s [[id(0)]]; device const float *p [[id(1)]]; texture2d<float> t [[id(2)]]; };\n"
"struct Outer { constant Inner *n [[id(0)]]; float x [[id(1)]]; constant Inner *ns [[id(2)]] [2]; };\n"
"struct Described { float x; device const float *b; texture2d<float> t[2]; sampler s; float4 v; char3 c; };\n"
"kernel void sizes(device uint *o [[buffer(0)]]) {\n"
"	o[0] = sizeof(Mixed); o[1] = alignof(Mixed); o[2] = sizeof(Scalars); o[3] = alignof(Scalars); o[4] = sizeof(Inner); o[5] = alignof(Inner);\n"
"	o[6] = sizeof(Outer); o[7] = alignof(Outer); o[8] = sizeof(Described); o[9] = alignof(Described);\n"
"}\n"
"kernel void mixed(constant Mixed *abs [[buffer(2)]], device float *out [[buffer(0)]], uint e [[thread_position_in_grid]]) {\n"
"	constant Mixed &a = abs[e]; device float *o = out + e * 64;\n"
"	o[0] = a.f; o[1] = a.i; o[2] = a.b[2]; for (int c = 0; c < 4; c++) o[3 + c] = a.v[c];\n"
"	for (uint t = 0; t < 3; t++) o[7 + t] = a.ts[t].read(uint2(1, 2)).x;\n"
"	o[10] = a.ts[0].sample(a.s, float2(1.125, 0.125), level(0)).x;\n"
"	for (int n = 0; n < 4; n++) o[11 + n] = a.k[n];\n"
"	for (int n = 0; n < 2; n++) { o[15 + 2 * n] = a.pr[n].c.w; o[16 + 2 * n] = a.pr[n].t.read(uint2(3, 0)).x; o[19 + n] = a.bs[n][1]; }\n"
"	for (int c = 0; c < 3; c++) { o[21 + c] = a.h[c]; o[24 + c] = a.m[c][c]; o[27 + c] = a.q[c]; o[30 + c] = a.c3[c]; }\n"
"	o[33] = a.flag; o[34] = a.u; o[35] = a.s2.x; o[36] = a.s2.y; o[37] = float(a.l >> 32); o[38] = a.m2[0][1]; o[39] = a.m2[1][0];\n"
"	a.o[3] = a.f + 100;\n"
"}\n"
"kernel void scalars(constant Scalars *a [[buffer(0)]], device float *o [[buffer(1)]], uint e [[thread_position_in_grid]]) { o[2 * e] = a[e].a; o[2 * e + 1] = a[e].b; }\n"
"kernel void nested(constant Outer &a [[buffer(0)]], device float *o [[buffer(1)]]) {\n"
"	o[0] = a.x; o[1] = a.n->s; o[2] = a.n->p[1]; o[3] = a.n->t.read(uint2(2, 1)).x;\n"
"	for (int n = 0; n < 2; n++) { o[4 + 3 * n] = a.ns[n]->s; o[5 + 3 * n] = a.ns[n]->p[2]; o[6 + 3 * n] = a.ns[n]->t.read(uint2(0, 3)).x; }\n"
"}\n"
"kernel void described(device const Described *abs [[buffer(0)]], device float *out [[buffer(1)]], uint e [[thread_position_in_grid]]) {\n"
"	device const Described &a = abs[e]; device float *o = out + e * 16;\n"
"	o[0] = a.x; o[1] = a.b[3]; o[2] = a.t[0].read(uint2(1, 1)).x; o[3] = a.t[1].sample(a.s, float2(1.125, 0.125), level(0)).x; o[4] = a.v.y; o[5] = a.v.w; o[6] = a.c.z;\n"
"}\n"
"vertex float4 v(uint i [[vertex_id]]) { return float4(i == 1 ? 3 : -1, i == 2 ? 3 : -1, 0, 1); }\n"
"fragment float4 f(float4 p [[position]], constant Mixed *a [[buffer(0)]]) {\n"
"	return float4(a[1].f, a[1].ts[2].read(uint2(p.xy)).x, a[1].k[3], a[1].b[1]);\n"
"}\n";

static id<MTLDevice> device;
static id<MTLCommandQueue> queue;
static int bad, ran;

static void result(const char *name, BOOL ok, NSString *why) {
	ran++, bad += !ok;
	printf("%s %s%s%s\n", ok ? "ok  " : "FAIL", name, ok || !why.length ? "" : ": ", ok ? "" : why.UTF8String ?: "");
}

static BOOL finish(const char *name, id<MTLCommandBuffer> cb) {
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[cb addCompletedHandler:^(id<MTLCommandBuffer> b) { dispatch_semaphore_signal(done); }];
	[cb commit];
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC))) {
		result(name, NO, @"not finished after 10 s");
		printf("%d of %d cases wrong\n", bad, ran);
		exit(1);
	}
	if (cb.status == MTLCommandBufferStatusCompleted && !cb.error)
		return YES;
	result(name, NO, cb.error.localizedDescription ?: @"not completed");
	return NO;
}

static void compare(const char *name, const float *got, const float *want, int n) {
	for (int i = 0; i < n; i++)
		if (!(fabsf(got[i] - want[i]) < 1e-3f))
			return result(name, NO, [NSString stringWithFormat:@"value %d is %g, not %g", i, got[i], want[i]]);
	result(name, YES, nil);
}

static BOOL length(const char *name, id<MTLArgumentEncoder> e, const uint32_t *size) {
	const BOOL ok = e && e.encodedLength == size[0] && e.alignment >= size[1] && e.alignment % size[1] == 0;
	result(name, ok, e ? [NSString stringWithFormat:@"encodedLength %lu, alignment %lu, not %u and %u", (unsigned long)e.encodedLength, (unsigned long)e.alignment,
	                                                size[0], size[1]] : @"no encoder");
	return ok;
}

static id<MTLBuffer> buffer(NSUInteger bytes) {
	id<MTLBuffer> b = [device newBufferWithLength:bytes options:MTLResourceStorageModeShared];
	memset(b.contents, 0, bytes);
	return b;
}
static id<MTLBuffer> ramp(float from) {   // 8 floats
	id<MTLBuffer> b = buffer(32);
	for (int i = 0; i < 8; i++)
		((float *)b.contents)[i] = from + i;
	return b;
}
static id<MTLTexture> texture(float from) {   // 4x4, texel (x, y): from + x + 10 y
	MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR32Float width:4 height:4 mipmapped:NO];
	id<MTLTexture> t = [device newTextureWithDescriptor:d];
	float px[16];
	for (int i = 0; i < 16; i++)
		px[i] = from + i % 4 + 10 * (i / 4);
	[t replaceRegion:MTLRegionMake2D(0, 0, 4, 4) mipmapLevel:0 withBytes:px bytesPerRow:16];
	return t;
}
static id<MTLSamplerState> sampler(MTLSamplerAddressMode mode) {
	MTLSamplerDescriptor *d = [MTLSamplerDescriptor new];
	d.sAddressMode = d.tAddressMode = mode;
	d.supportArgumentBuffers = YES;
	return [device newSamplerStateWithDescriptor:d];
}

static BOOL run(const char *name, id<MTLComputePipelineState> p, NSArray<id<MTLBuffer>> *buffers, NSArray<id<MTLResource>> *used, NSUInteger threads) {
	id<MTLCommandBuffer> cb = [queue commandBuffer];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	[e setComputePipelineState:p];
	for (NSUInteger i = 0; i < buffers.count; i++)
		if ((id)buffers[i] != NSNull.null)
			[e setBuffer:buffers[i] offset:0 atIndex:i];
	for (id<MTLResource> r in used)
		[e useResource:r usage:[r conformsToProtocol:@protocol(MTLBuffer)] ? MTLResourceUsageRead | MTLResourceUsageWrite : MTLResourceUsageRead];
	[e dispatchThreadgroups:MTLSizeMake(threads, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
	[e endEncoding];
	return finish(name, cb);
}

// Both elements of an argument buffer for the struct Mixed; want: what the kernel must read from them
static void encodeMixed(id<MTLArgumentEncoder> enc, id<MTLBuffer> ab, NSMutableArray *used, float want[128], id<MTLBuffer> __strong written[2]) {
	for (int e = 0; e < 2; e++) {
		const float x = 1000 * (e + 1);
		float *w = want + 64 * e;
		[enc setArgumentBuffer:ab startOffset:0 arrayElement:e];
		*(float *)[enc constantDataAtIndex:0] = w[0] = x + 0.5f;
		*(int *)[enc constantDataAtIndex:1] = -7 - e, w[1] = -7 - e;
		id<MTLBuffer> b = ramp(x), bs[2] = { ramp(x + 20), ramp(x + 40) };
		[enc setBuffer:b offset:4 atIndex:4], w[2] = x + 3;
		float *v = [enc constantDataAtIndex:5];
		for (int c = 0; c < 4; c++)
			v[c] = w[3 + c] = x + 50 + c;
		id<MTLTexture> ts[3] = { texture(x + 100), texture(x + 200), texture(x + 300) };
		if (e)
			[enc setTextures:ts withRange:NSMakeRange(10, 3)];
		else
			for (int t = 0; t < 3; t++)
				[enc setTexture:ts[t] atIndex:10 + t];
		for (int t = 0; t < 3; t++)
			w[7 + t] = x + 100 * (t + 1) + 21;
		id<MTLSamplerState> s = sampler(e ? MTLSamplerAddressModeRepeat : MTLSamplerAddressModeClampToEdge);
		[enc setSamplerStates:&s withRange:NSMakeRange(20, 1)], w[10] = x + 100 + (e ? 0 : 3);
		for (int n = 0; n < 4; n++)
			*(float *)[enc constantDataAtIndex:21 + n] = w[11 + n] = x + 60 + n;
		id<MTLTexture> pt[2] = { texture(x + 400), texture(x + 500) };
		for (int n = 0; n < 2; n++) {   // a struct's two arguments take two indices, its next element the two after them
			((float *)[enc constantDataAtIndex:40 + 2 * n])[3] = w[15 + 2 * n] = x + 70 + n;
			[enc setTexture:pt[n] atIndex:41 + 2 * n], w[16 + 2 * n] = x + 400 + 100 * n + 3;
		}
		[enc setBuffers:bs offsets:(NSUInteger[]){ 0, 8 } withRange:NSMakeRange(60, 2)], w[19] = x + 21, w[20] = x + 43;
		const __fp16 h[3] = { 1.5f, -2.25f, 3 + e };
		memcpy([enc constantDataAtIndex:50], h, 6);
		float m[12] = { 0 }, *q = [enc constantDataAtIndex:53];
		int8_t *c3 = [enc constantDataAtIndex:58];
		for (int c = 0; c < 3; c++) {
			w[21 + c] = h[c];
			m[4 * c + c] = w[24 + c] = x + 80 + c;
			q[c] = w[27 + c] = x + 90 + c;
			c3[c] = w[30 + c] = 5 * c - 6 - e;
		}
		memcpy([enc constantDataAtIndex:51], m, sizeof m);
		*(uint8_t *)[enc constantDataAtIndex:52] = w[33] = !e;
		*(uint8_t *)[enc constantDataAtIndex:54] = w[34] = 200 + e;
		memcpy([enc constantDataAtIndex:55], (int16_t[]){ -300, 400 + e }, 4), w[35] = -300, w[36] = 400 + e;
		*(int64_t *)[enc constantDataAtIndex:56] = (int64_t)(77 + e) << 32, w[37] = 77 + e;
		memcpy([enc constantDataAtIndex:57], (float[]){ 1, x + 2, x + 3, 4 }, 16), w[38] = x + 2, w[39] = x + 3;
		written[e] = buffer(32);
		[enc setBuffer:written[e] offset:0 atIndex:62];
		[used addObjectsFromArray:@[ b, bs[0], bs[1], ts[0], ts[1], ts[2], pt[0], pt[1], written[e] ]];
		[used addObject:(id)s];   // (kept alive; not a resource)
	}
}

static NSArray *resources(NSArray *all) {
	return [all filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(id o, NSDictionary *b) { return [o conformsToProtocol:@protocol(MTLResource)]; }]];
}

static MTLArgumentDescriptor *argument(NSUInteger index, MTLDataType type, NSUInteger count) {
	MTLArgumentDescriptor *d = [MTLArgumentDescriptor argumentDescriptor];
	d.index = index, d.dataType = type, d.arrayLength = count;
	if (type == MTLDataTypeTexture)
		d.textureType = MTLTextureType2D;
	return d;
}

int main(void) {
	@autoreleasepool {
		setvbuf(stdout, NULL, _IOLBF, 0);
		device = MTLCreateSystemDefaultDevice();
		queue = [device newCommandQueue];
		NSError *error = nil;
		id<MTLLibrary> library = [device newLibraryWithSource:kSource options:nil error:&error];
		if (!library)
			return printf("library: %s\n", error.localizedDescription.UTF8String), 2;
		printf("%s\n", device.name.UTF8String);
		NSMutableDictionary<NSString *, id<MTLFunction>> *fn = [NSMutableDictionary dictionary];
		NSMutableDictionary<NSString *, id<MTLComputePipelineState>> *pipeline = [NSMutableDictionary dictionary];
		for (NSString *name in @[ @"sizes", @"mixed", @"scalars", @"nested", @"described" ]) {
			fn[name] = [library newFunctionWithName:name];
			pipeline[name] = [device newComputePipelineStateWithFunction:fn[name] error:&error];
			if (!pipeline[name])
				return printf("%s: %s\n", name.UTF8String, error.localizedDescription.UTF8String), 2;
		}
		id<MTLBuffer> sizes = buffer(64);
		if (!run("sizes", pipeline[@"sizes"], @[ sizes ], @[], 1))
			return 1;
		const uint32_t *size = sizes.contents;

		// constants of all kinds, buffers, textures, a sampler, arrays and structs; two elements of the argument buffer
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
		MTLAutoreleasedArgument reflected = nil;
		id<MTLArgumentEncoder> enc = [fn[@"mixed"] newArgumentEncoderWithBufferIndex:2 reflection:&reflected];
		result("reflection of the argument buffer", reflected.index == 2 && reflected.bufferDataSize == size[0], @"another argument or size");
#pragma clang diagnostic pop
		if (length("mixed: length", enc, size)) {
			id<MTLBuffer> ab = buffer(2 * size[0]), out = buffer(512), written[2];
			NSMutableArray *used = [NSMutableArray array];
			float want[128] = { 0 };
			encodeMixed(enc, ab, used, want, written);
			if (run("mixed: run", pipeline[@"mixed"], @[ out, (id)NSNull.null, ab ], resources(used), 2)) {
				compare("mixed: element 0", out.contents, want, 40);
				compare("mixed: element 1", (float *)out.contents + 64, want + 64, 40);
				const float w[2] = { 1100.5f, 2100.5f }, g[2] = { ((float *)written[0].contents)[3], ((float *)written[1].contents)[3] };
				compare("mixed: written through the argument buffer", g, w, 2);
			}
			// the same argument buffer in a fragment shader
			MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
			pd.vertexFunction = [library newFunctionWithName:@"v"];
			pd.fragmentFunction = [library newFunctionWithName:@"f"];
			pd.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA32Float;
			id<MTLRenderPipelineState> rp = [device newRenderPipelineStateWithDescriptor:pd error:&error];
			length("fragment: length", [pd.fragmentFunction newArgumentEncoderWithBufferIndex:0], size);
			MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA32Float width:4 height:4 mipmapped:NO];
			td.storageMode = MTLStorageModePrivate, td.usage = MTLTextureUsageRenderTarget;
			id<MTLTexture> target = [device newTextureWithDescriptor:td];
			id<MTLBuffer> rows = buffer(4 * 256);
			if (rp && target) {
				id<MTLCommandBuffer> cb = [queue commandBuffer];
				MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
				pass.colorAttachments[0].texture = target;
				pass.colorAttachments[0].loadAction = MTLLoadActionClear;
				pass.colorAttachments[0].storeAction = MTLStoreActionStore;
				id<MTLRenderCommandEncoder> re = [cb renderCommandEncoderWithDescriptor:pass];
				[re setRenderPipelineState:rp];
				[re setFragmentBuffer:ab offset:0 atIndex:0];
				for (id<MTLResource> r in resources(used))
					[re useResource:r usage:MTLResourceUsageRead stages:MTLRenderStageFragment];
				[re drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
				[re endEncoding];
				id<MTLBlitCommandEncoder> be = [cb blitCommandEncoder];
				[be copyFromTexture:target sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(4, 4, 1) toBuffer:rows
				    destinationOffset:0 destinationBytesPerRow:256 destinationBytesPerImage:0];
				[be endEncoding];
				if (finish("fragment: run", cb)) {
					float got[64], w[64];
					for (int i = 0; i < 16; i++) {
						memcpy(got + 4 * i, (const uint8_t *)rows.contents + 256 * (i / 4) + 16 * (i % 4), 16);
						w[4 * i] = 2000.5f, w[4 * i + 1] = 2300 + i % 4 + 10 * (i / 4), w[4 * i + 2] = 2063, w[4 * i + 3] = 2002;
					}
					compare("fragment: every pixel", got, w, 64);
				}
			} else
				result("fragment: run", NO, error.localizedDescription);
			result("no nested encoder of a plain buffer", ![enc newArgumentEncoderForBufferAtIndex:4], @"an encoder");
		}

		// scalars alone: aligned to 4 bytes, not to 8
		enc = [fn[@"scalars"] newArgumentEncoderWithBufferIndex:0];
		if (length("scalars: length", enc, size + 2)) {
			id<MTLBuffer> ab = buffer(3 * size[2] + 4), out = buffer(32);
			float want[6];
			for (int e = 0; e < 3; e++) {
				[enc setArgumentBuffer:ab startOffset:0 arrayElement:e];
				*(float *)[enc constantDataAtIndex:0] = want[2 * e] = e + 0.25f;
				*(uint8_t *)[enc constantDataAtIndex:1] = want[2 * e + 1] = 250 + e;
			}
			if (run("scalars: run", pipeline[@"scalars"], @[ ab, out ], @[], 3))
				compare("scalars: three elements", out.contents, want, 6);
		}

		// argument buffers reached through an argument buffer, one and an array
		enc = [fn[@"nested"] newArgumentEncoderWithBufferIndex:0];
		if (length("nested: outer length", enc, size + 6)) {
			id<MTLBuffer> ab = buffer(size[6]), out = buffer(64);
			NSMutableArray *used = [NSMutableArray array];
			float want[10] = { 9.5f };
			BOOL whole = YES;
			[enc setArgumentBuffer:ab offset:0];
			*(float *)[enc constantDataAtIndex:1] = 9.5f;
			for (int n = 0; n < 3 && whole; n++) {
				const float x = 100 * (n + 1);
				const NSUInteger at = n ? 1 + n : 0;
				id<MTLArgumentEncoder> inner = [enc newArgumentEncoderForBufferAtIndex:at];
				if (!(whole = length(n ? "nested: length in the array" : "nested: inner length", inner, size + 4)))
					break;
				id<MTLBuffer> in = buffer(64 + size[4]), p = ramp(x + 10);
				id<MTLTexture> t = texture(x + 40);
				[inner setArgumentBuffer:in offset:64];
				*(float *)[inner constantDataAtIndex:0] = want[1 + 3 * n] = x + 0.5f;
				[inner setBuffer:p offset:0 atIndex:1], want[2 + 3 * n] = x + 10 + (n ? 2 : 1);
				[inner setTexture:t atIndex:2], want[3 + 3 * n] = x + 40 + (n ? 30 : 12);
				[enc setBuffer:in offset:64 atIndex:at];
				[used addObjectsFromArray:@[ in, p, t ]];
			}
			if (whole && run("nested: run", pipeline[@"nested"], @[ ab, out ], used, 1))
				compare("nested: values", out.contents, want, 10);
		}

		// from descriptors, given out of order
		enc = [device newArgumentEncoderWithArguments:@[ argument(6, MTLDataTypeFloat4, 0), argument(0, MTLDataTypeFloat, 0), argument(1, MTLDataTypePointer, 0),
			argument(2, MTLDataTypeTexture, 2), argument(5, MTLDataTypeSampler, 0), argument(7, MTLDataTypeChar3, 0) ]];
		if (length("described: length", enc, size + 8)) {
			id<MTLBuffer> ab = buffer(2 * size[8]), out = buffer(128);
			NSMutableArray *used = [NSMutableArray array];
			float want[32] = { 0 };
			for (int e = 0; e < 2; e++) {
				const float x = 10 * (e + 1);
				float *w = want + 16 * e, *v;
				id<MTLBuffer> b = ramp(x);
				id<MTLTexture> t[2] = { texture(x + 100), texture(x + 200) };
				id<MTLSamplerState> s = sampler(e ? MTLSamplerAddressModeRepeat : MTLSamplerAddressModeClampToEdge);
				[enc setArgumentBuffer:ab startOffset:0 arrayElement:e];
				*(float *)[enc constantDataAtIndex:0] = w[0] = x + 0.5f;
				[enc setBuffer:b offset:0 atIndex:1], w[1] = x + 3;
				[enc setTextures:t withRange:NSMakeRange(2, 2)], w[2] = x + 111, w[3] = x + 200 + (e ? 0 : 3);
				[enc setSamplerState:s atIndex:5];
				v = [enc constantDataAtIndex:6], v[1] = w[4] = x + 1, v[3] = w[5] = x + 2;
				((int8_t *)[enc constantDataAtIndex:7])[2] = w[6] = -e - 1;
				[used addObjectsFromArray:@[ b, t[0], t[1], s ]];
			}
			if (run("described: run", pipeline[@"described"], @[ ab, out ], resources(used), 2)) {
				compare("described: element 0", out.contents, want, 7);
				compare("described: element 1", (float *)out.contents + 16, want + 16, 7);
			}
		}
		// a compute pipeline's reflection, and an encoder of one of its bindings
		MTLAutoreleasedComputePipelineReflection reflection = nil;
		[device newComputePipelineStateWithFunction:fn[@"scalars"] options:MTLPipelineOptionBindingInfo | MTLPipelineOptionBufferTypeInfo reflection:&reflection error:&error];
		id<MTLBufferBinding> binding = nil;
		BOOL output = NO;
		for (id<MTLBinding> b in reflection.bindings) {
			output |= [b.name isEqualToString:@"o"] && b.type == MTLBindingTypeBuffer && b.index == 1;
			if ([b.name isEqualToString:@"a"] && b.type == MTLBindingTypeBuffer && b.index == 0)
				binding = (id<MTLBufferBinding>)b;
		}
		result("pipeline reflection: bindings", binding && output, [NSString stringWithFormat:@"%@", reflection.bindings]);
		length("pipeline reflection: encoder of a binding", binding ? [device newArgumentEncoderWithBufferBinding:binding] : nil, size + 2);
		printf("%d of %d cases wrong\n", bad, ran);
		return bad != 0;
	}
}
