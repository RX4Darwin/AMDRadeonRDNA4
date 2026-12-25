// render-reflection-probe: the reflection of render pipelines (MTLRenderPipelineReflection) against a table written by hand from the shader
// source below: every binding of both stages with its size and alignment, every member's offset and type, argument buffers, pointers, arrays,
// textures and samplers; what each option fills in; function constants, vertex descriptors, binary archives, the asynchronous form; and a
// draw that binds only what the reflection names, where it says. Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/render-reflection-probe.m -o render-reflection-probe
//   ./render-reflection-probe [first [last]]   (all of them without; the draws are the last ones)
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <math.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"constant bool extra [[function_constant(0)]];\n"
"constant bool wantsTexture [[function_constant(1)]];\n"
"struct Inner { float3 a; packed_float3 b; half2 c; ushort d; };\n"
"struct Scene { float4x4 mvp; float3 eye; packed_float3 light; float fog; half3 tint; uchar4 flags; int counts[3];\n"
"  Inner inner; Inner list[2]; float grid[2][3]; half3x3 rot; bool on; char2 small; long big; device float *where; };\n"
"struct Material { float4 base [[id(0)]]; texture2d<float> albedo [[id(1)]]; array<texture2d<half>, 4> layers [[id(2)]]; sampler smp [[id(6)]];\n"
"  constant Inner *detail [[id(7)]]; device uint *counter [[id(8)]]; depth2d<float> shadow [[id(9)]]; };\n"
"struct VIn { float3 pos [[attribute(0)]]; float2 uv [[attribute(1)]]; float4 col [[attribute(3)]]; };\n"
"struct VOut { float4 pos [[position]]; float2 uv; float4 col; };\n"
"vertex VOut vs(VIn in [[stage_in]], constant Scene &scene [[buffer(1)]], device const float4 *offsets [[buffer(2)]],\n"
"               constant uint &unusedValue [[buffer(5)]], texture2d<float> heights [[texture(0)]], sampler heightSampler [[sampler(1)]],\n"
"               uint vid [[vertex_id]]) {\n"
"  VOut o; o.pos = scene.mvp * float4(in.pos + offsets[vid].xyz, 1) + heights.sample(heightSampler, in.uv, level(0)); o.uv = in.uv;\n"
"  o.col = in.col * scene.list[1].a.x; return o; }\n"
"vertex VOut vsPulled(device const float4 *positions [[buffer(0)]], uint vid [[vertex_id]]) { VOut o; o.pos = positions[vid]; o.uv = 0; o.col = 1; return o; }\n"
"vertex VOut vsNone(uint vid [[vertex_id]]) { VOut o; o.pos = float4(float2(vid & 1, vid >> 1) * 4 - 1, 0, 1); o.uv = 0; o.col = 1; return o; }\n"
"vertex float4 vsWrites(device const float4 *positions [[buffer(0)]], device float4 *out [[buffer(1)]], uint vid [[vertex_id]]) { out[vid] = positions[vid] * 2; return positions[vid]; }\n"
"fragment float4 fs(VOut in [[stage_in]], constant Material &material [[buffer(0)]], device atomic_uint *hits [[buffer(3)]],\n"
"                   constant float3x2 &matrix [[buffer(6)]], constant packed_float3 *packedOnes [[buffer(7)]],\n"
"                   texture2d_array<float> layers [[texture(0)]], texture2d<uint> ids [[texture(1)]], texturecube<half> sky [[texture(2)]],\n"
"                   texture3d<float> volume [[texture(3)]], depth2d<float> shadowMap [[texture(4)]], texture2d_ms<float> samples [[texture(5)]],\n"
"                   texture2d<float, access::write> target [[texture(6)]], texture2d<int, access::read> readOnly [[texture(7)]],\n"
"                   sampler s [[sampler(0)]]) {\n"
"  atomic_fetch_add_explicit(hits, 1, memory_order_relaxed);\n"
"  float4 c = material.base + material.albedo.sample(material.smp, in.uv) + float4(material.layers[1].sample(s, in.uv)) + material.detail->a.x + *material.counter;\n"
"  c += layers.sample(s, in.uv, 1) + float4(ids.read(uint2(0))) + float4(sky.sample(s, float3(1))) + volume.sample(s, float3(0)) + shadowMap.sample(s, in.uv);\n"
"  c += samples.read(uint2(0), 1) + float4(readOnly.read(uint2(0)));\n"
"  target.write(c, uint2(0)); c.xy += matrix * float3(1); c.x += packedOnes[1].x; return c * in.col; }\n"
"fragment float4 fsSeveral(VOut in [[stage_in]], array<texture2d<float>, 3> several [[texture(10)]], sampler s [[sampler(2)]]) { return several[2].sample(s, in.uv); }\n"
"fragment float4 fsConstants(VOut in [[stage_in]], constant float4 &always [[buffer(0)]], constant float4 &optional [[buffer(1), function_constant(extra)]],\n"
"                            texture2d<float> maybe [[texture(0), function_constant(wantsTexture)]]) {\n"
"  float4 c = always; if (extra) c += optional; if (wantsTexture) c += maybe.read(uint2(0)); return c; }\n"
"fragment float4 fsPlain(VOut in [[stage_in]]) { return in.col; }\n"
"kernel void cs(device float *o [[buffer(0)]], threadgroup float4 *shared [[threadgroup(0)]], uint i [[thread_index_in_threadgroup]]) { shared[i] = i; o[i] = shared[i].x; }\n"
// the draw's: bound by name only
"struct Place { float2 pad; float2 scale; float2 shift; };\n"
"struct DrawIn { float2 at [[attribute(0)]]; float4 colour [[attribute(1)]]; };\n"
"struct DrawOut { float4 pos [[position]]; float4 colour; };\n"
"vertex DrawOut drawVertex(DrawIn in [[stage_in]], constant Place &place [[buffer(4)]]) { DrawOut o; o.pos = float4(in.at * place.scale + place.shift, 0, 1); o.colour = in.colour; return o; }\n"
"struct Tone { float4 unusedOne; float gain; };\n"
"fragment float4 drawFragment(DrawOut in [[stage_in]], constant Tone &tone [[buffer(9)]], texture2d<float> grey [[texture(3)]]) {\n"
"  return in.colour * tone.gain * grey.read(uint2(in.pos.xy)); }\n";

enum { kSide = 64 };
static const MTLPipelineOption kInfo = MTLPipelineOptionBindingInfo, kAll = MTLPipelineOptionBindingInfo | MTLPipelineOptionBufferTypeInfo;
static id<MTLDevice> gDevice;
static id<MTLLibrary> gLibrary;
static int gFirst = 1, gLast = 1 << 30, gCase, gRan, gWrong;

static BOOL next(void) { gCase++; return gCase >= gFirst && gCase <= gLast; }
static void result(NSString *name, NSString *why) {   // why: nil when it is right
	gRan++, gWrong += why != nil;
	printf("%2d %-46s %s%s\n", gCase, name.UTF8String, why ? "FAIL  " : "ok", why ? why.UTF8String : "");
}

// ---- a binding as text
static NSString *typeName(MTLDataType t) {
	static const struct { MTLDataType t; const char *n; } names[] = { { MTLDataTypeStruct, "struct" }, { MTLDataTypeArray, "array" }, { MTLDataTypeFloat, "float" },
		{ MTLDataTypeFloat2, "float2" }, { MTLDataTypeFloat3, "float3" }, { MTLDataTypeFloat4, "float4" }, { MTLDataTypeFloat4x4, "float4x4" },
		{ MTLDataTypeFloat3x2, "float3x2" }, { MTLDataTypeHalf3x3, "half3x3" }, { MTLDataTypeHalf, "half" }, { MTLDataTypeHalf2, "half2" }, { MTLDataTypeHalf3, "half3" },
		{ MTLDataTypeInt, "int" }, { MTLDataTypeUInt, "uint" }, { MTLDataTypeUShort, "ushort" }, { MTLDataTypeUChar4, "uchar4" }, { MTLDataTypeChar2, "char2" },
		{ MTLDataTypeBool, "bool" }, { MTLDataTypeLong, "long" }, { MTLDataTypeTexture, "texture" }, { MTLDataTypeSampler, "sampler" }, { MTLDataTypePointer, "pointer" } };
	for (size_t i = 0; i < sizeof names / sizeof *names; i++)
		if (names[i].t == t)
			return @(names[i].n);
	return [NSString stringWithFormat:@"type%lu", (unsigned long)t];
}
static NSString *accessName(NSUInteger a) { return a == 0 ? @"ro" : a == 1 ? @"rw" : a == 2 ? @"wo" : @"?"; }
static NSString *textureName(MTLTextureType t, BOOL depth) {
	NSString *n = t == MTLTextureType2D ? @"2d" : t == MTLTextureType2DArray ? @"2d_array" : t == MTLTextureTypeCube ? @"cube" : t == MTLTextureType3D ? @"3d"
	    : t == MTLTextureType2DMultisample ? @"2d_ms" : [NSString stringWithFormat:@"textype%lu", (unsigned long)t];
	return depth ? [n stringByAppendingString:@" depth"] : n;
}
static NSString *structText(MTLStructType *s);
static NSString *pointerText(MTLPointerType *p) {
	return [NSString stringWithFormat:@"*%@ %@ size %lu align %lu%@%@", typeName(p.elementType), accessName(p.access), (unsigned long)p.dataSize, (unsigned long)p.alignment,
	                                  p.elementIsArgumentBuffer ? @" argbuf" : @"", p.elementStructType ? structText(p.elementStructType) : @""];
}
static NSString *referenceText(MTLTextureReferenceType *t) {
	return [NSString stringWithFormat:@"texture %@ %@ %@", textureName(t.textureType, t.isDepthTexture), typeName(t.textureDataType), accessName(t.access)];
}
static NSString *structText(MTLStructType *s) {
	NSMutableArray *all = [NSMutableArray array];
	for (MTLStructMember *m in s.members) {
		NSString *type = typeName(m.dataType);
		MTLArrayType *a = m.arrayType;
		if (a)
			type = [NSString stringWithFormat:@"[%lu step %lu]%@", (unsigned long)a.arrayLength, (unsigned long)a.stride,
			        a.elementStructType ? structText(a.elementStructType) : a.elementTextureReferenceType ? referenceText(a.elementTextureReferenceType) : typeName(a.elementType)];
		else if (m.structType)
			type = structText(m.structType);
		else if (m.pointerType)
			type = pointerText(m.pointerType);
		else if (m.textureReferenceType)
			type = referenceText(m.textureReferenceType);
		[all addObject:[NSString stringWithFormat:@"%@+%lu %@", m.name, (unsigned long)m.offset, type]];
	}
	return [NSString stringWithFormat:@"{%@}", [all componentsJoinedByString:@"; "]];
}
static NSString *bindingText(id<MTLBinding> b) {
	NSMutableString *t = [NSMutableString stringWithFormat:@"%@ %@ %lu %@%@%@", b.name,
		b.type == MTLBindingTypeBuffer ? @"buffer" : b.type == MTLBindingTypeTexture ? @"texture" : b.type == MTLBindingTypeSampler ? @"sampler" : b.type == MTLBindingTypeThreadgroupMemory ? @"threadgroup" : @"?",
		(unsigned long)b.index, accessName(b.access), b.isUsed ? @"" : @" unused", b.isArgument ? @"" : @" stream"];
	if (b.type == MTLBindingTypeBuffer) {
		id<MTLBufferBinding> f = (id<MTLBufferBinding>)b;
		[t appendFormat:@" %@ size %lu align %lu", typeName(f.bufferDataType), (unsigned long)f.bufferDataSize, (unsigned long)f.bufferAlignment];
		if (f.bufferStructType && b.isArgument)
			[t appendFormat:@" %@", structText(f.bufferStructType)];
	} else if (b.type == MTLBindingTypeTexture) {
		id<MTLTextureBinding> f = (id<MTLTextureBinding>)b;
		[t appendFormat:@" %@ %@ x%lu", textureName(f.textureType, f.isDepthTexture), typeName(f.textureDataType), (unsigned long)f.arrayLength];
	} else if (b.type == MTLBindingTypeThreadgroupMemory)
		[t appendFormat:@" size %lu align %lu", (unsigned long)((id<MTLThreadgroupBinding>)b).threadgroupMemoryDataSize, (unsigned long)((id<MTLThreadgroupBinding>)b).threadgroupMemoryAlignment];
	return t;
}
static NSString *names(NSArray *list) { return list ? [[list valueForKey:@"name"] componentsJoinedByString:@" "] : @"nil"; }
// A constant buffer is aligned to the device's minimum too, 256 here: the number Metal gives for a kernel's, which the driver has no part in
static NSUInteger constantAlignment(NSUInteger natural) {
	static NSUInteger least;
	if (!least) {
		id<MTLLibrary> l = [gDevice newLibraryWithSource:@"kernel void k(constant float &a [[buffer(0)]], device float *b [[buffer(1)]]) { b[0] = a; }" options:nil error:nil];
		MTLAutoreleasedComputePipelineReflection r = nil;
		id<MTLFunction> f = [l newFunctionWithName:@"k"];
		id<MTLComputePipelineState> p = f ? [gDevice newComputePipelineStateWithFunction:f options:kInfo reflection:&r error:nil] : nil;
		least = p && r.bindings.count ? ((id<MTLBufferBinding>)r.bindings[0]).bufferAlignment : 1;
	}
	return MAX(natural, least);
}
static NSString *same(NSString *got, NSString *want) {   // in `want`, "align C16": a constant buffer's of 16
	for (NSUInteger n = 4; n <= 16; n *= 2)
		want = [want stringByReplacingOccurrencesOfString:[NSString stringWithFormat:@"align C%lu", (unsigned long)n]
		                                       withString:[NSString stringWithFormat:@"align %lu", (unsigned long)constantAlignment(n)]];
	return [got isEqualToString:want] ? nil : [NSString stringWithFormat:@"\"%@\", not \"%@\"", got, want];
}

// ---- pipelines
static id<MTLFunction> function(NSString *name, int constants) {   // constants < 0: none
	if (constants < 0)
		return [gLibrary newFunctionWithName:name];
	MTLFunctionConstantValues *v = [MTLFunctionConstantValues new];
	const BOOL extra = constants & 1, texture = constants >> 1 & 1;
	[v setConstantValue:&extra type:MTLDataTypeBool atIndex:0];
	[v setConstantValue:&texture type:MTLDataTypeBool atIndex:1];
	return [gLibrary newFunctionWithName:name constantValues:v error:nil];
}
static MTLVertexDescriptor *streams(NSUInteger first, NSUInteger second, NSUInteger third) {   // third: one the shader reads nothing from
	MTLVertexDescriptor *d = [MTLVertexDescriptor vertexDescriptor];
	d.attributes[0].format = MTLVertexFormatFloat3, d.attributes[0].bufferIndex = first;
	d.attributes[1].format = MTLVertexFormatFloat2, d.attributes[1].offset = 12, d.attributes[1].bufferIndex = first;
	d.attributes[3].format = MTLVertexFormatUChar4Normalized, d.attributes[3].bufferIndex = second;
	d.attributes[5].format = MTLVertexFormatFloat, d.attributes[5].bufferIndex = third;
	d.layouts[first].stride = 20, d.layouts[second].stride = 4, d.layouts[third].stride = 8;
	return d;
}
static MTLRenderPipelineDescriptor *descriptor(NSString *vertex, NSString *fragment, int constants, MTLVertexDescriptor *vertices) {
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = function(vertex, -1);
	d.fragmentFunction = fragment ? function(fragment, constants) : nil;
	d.vertexDescriptor = vertices;
	d.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
	d.rasterizationEnabled = fragment != nil;
	return d;
}
static MTLRenderPipelineReflection *reflect(MTLRenderPipelineDescriptor *d, MTLPipelineOption options, NSString **why) {
	NSError *e = nil;
	MTLAutoreleasedRenderPipelineReflection r = nil;
	id<MTLRenderPipelineState> state = [gDevice newRenderPipelineStateWithDescriptor:d options:options reflection:&r error:&e];
	*why = state ? nil : e.localizedDescription ?: @"no pipeline";
	return r;
}
static void wait10(id<MTLCommandBuffer> cb, NSString *name) {
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[cb addCompletedHandler:^(id<MTLCommandBuffer> b) { (void)b; dispatch_semaphore_signal(done); }];
	[cb commit];
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC))) {
		printf("%s: did not finish within 10 s: stopped\n", name.UTF8String);
		exit(1);
	}
}

#define INNER "{a+0 float3; b+16 float3; c+28 half2; d+32 ushort}"
static NSString *const kVertex[] = {   // vs with streams(10, 12, 13)
	@"vertexBuffer.0 buffer 10 ro stream struct size 20 align 4",
	@"vertexBuffer.1 buffer 12 ro stream struct size 4 align 4",
	@"vertexBuffer.2 buffer 13 ro unused stream struct size 8 align 4",
	@"scene buffer 1 ro struct size 352 align C16 {mvp+0 float4x4; eye+64 float3; light+80 float3; fog+92 float; tint+96 half3; flags+104 uchar4; counts+108 [3 step 4]int; "
	 "inner+128 " INNER "; list+176 [2 step 48]" INNER "; grid+272 [6 step 4]float; rot+296 half3x3; on+320 bool; small+322 char2; big+328 long; "
	 "where+336 *float rw size 4 align 4}",
	@"offsets buffer 2 ro float4 size 16 align 16",
	@"unusedValue buffer 5 ro unused uint size 4 align C4",
	@"heights texture 0 ro 2d float x1",
	@"heightSampler sampler 1 ro",
};
static NSString *const kFragment[] = {   // fs
	@"material buffer 0 ro struct size 96 align C16 {base+0 float4; albedo+16 texture 2d float ro; layers+24 [4 step 0]texture 2d half ro; smp+56 sampler; "
	 "detail+64 *struct ro size 48 align C16" INNER "; counter+72 *uint rw size 4 align 4; shadow+80 texture 2d depth float ro}",
	@"hits buffer 3 rw struct size 4 align 4 {__s+0 uint}",
	@"matrix buffer 6 ro float3x2 size 24 align C8",
	@"packedOnes buffer 7 ro float3 size 12 align C4",
	@"layers texture 0 ro 2d_array float x1",
	@"ids texture 1 ro 2d uint x1",
	@"sky texture 2 ro cube half x1",
	@"volume texture 3 ro 3d float x1",
	@"shadowMap texture 4 ro 2d depth float x1",
	@"samples texture 5 ro 2d_ms float x1",
	@"target texture 6 wo 2d float x1",
	@"readOnly texture 7 ro 2d int x1",
	@"s sampler 0 ro",
};
enum { kVertexCount = sizeof kVertex / sizeof *kVertex, kFragmentCount = sizeof kFragment / sizeof *kFragment };

static NSString *wanted(NSString *const *list, int count) {
	NSMutableArray *n = [NSMutableArray array];
	for (int i = 0; i < count; i++)
		[n addObject:[list[i] componentsSeparatedByString:@" "].firstObject];
	return [n componentsJoinedByString:@" "];
}
static id bindingNamed(NSArray *list, NSString *name) {
	for (id<MTLBinding> b in list)
		if ([b.name isEqualToString:name])
			return b;
	return nil;
}

// A quad of two streams, a uniform with its members put where the reflection says and a texture, all bound at the indices the reflection gives
static NSString *drawByName(id<MTLCommandQueue> queue) {
	MTLVertexDescriptor *v = [MTLVertexDescriptor vertexDescriptor];
	v.attributes[0].format = MTLVertexFormatFloat2, v.attributes[0].bufferIndex = 7, v.layouts[7].stride = 8;
	v.attributes[1].format = MTLVertexFormatFloat4, v.attributes[1].bufferIndex = 11, v.layouts[11].stride = 16;
	MTLRenderPipelineDescriptor *d = descriptor(@"drawVertex", @"drawFragment", -1, v);
	NSError *error = nil;
	MTLAutoreleasedRenderPipelineReflection r = nil;
	id<MTLRenderPipelineState> state = [gDevice newRenderPipelineStateWithDescriptor:d options:kAll reflection:&r error:&error];
	if (!state)
		return error.localizedDescription ?: @"no pipeline";
	id<MTLBufferBinding> at = bindingNamed(r.vertexBindings, @"vertexBuffer.0"), colours = bindingNamed(r.vertexBindings, @"vertexBuffer.1"),
	                     place = bindingNamed(r.vertexBindings, @"place"), tone = bindingNamed(r.fragmentBindings, @"tone");
	id<MTLBinding> grey = bindingNamed(r.fragmentBindings, @"grey");
	MTLStructMember *scale = [place.bufferStructType memberByName:@"scale"], *shift = [place.bufferStructType memberByName:@"shift"], *gain = [tone.bufferStructType memberByName:@"gain"];
	if (!at || !colours || !scale || !shift || !gain || !grey || place.bufferDataSize > 256 || tone.bufferDataSize > 256)
		return @"a binding or member is missing";
	const float corners[8] = { 0, 0, 1, 0, 0, 1, 1, 1 }, twice[2] = { 2, 2 }, minus[2] = { -1, -1 }, half = 0.5f;
	float colour[16];
	for (int i = 0; i < 16; i++)
		colour[i] = (const float[]){ 1, 0.5f, 0.25f, 1 }[i & 3];
	uint8_t placeBytes[256] = {}, toneBytes[256] = {};
	if (scale.offset > 200 || shift.offset > 200 || gain.offset > 200)
		return @"a member's offset is outside its struct";
	memcpy(placeBytes + scale.offset, twice, 8), memcpy(placeBytes + shift.offset, minus, 8), memcpy(toneBytes + gain.offset, &half, 4);
	MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:kSide height:kSide mipmapped:NO];
	td.usage = MTLTextureUsageShaderRead, td.storageMode = MTLStorageModeManaged;
	id<MTLTexture> source = [gDevice newTextureWithDescriptor:td];
	static uint8_t texels[kSide * kSide * 4];
	for (int i = 0; i < kSide * kSide * 4; i++)
		texels[i] = i % 4 == 3 ? 255 : (uint8_t)((i / 4 % kSide) * 4);
	[source replaceRegion:MTLRegionMake2D(0, 0, kSide, kSide) mipmapLevel:0 withBytes:texels bytesPerRow:kSide * 4];
	td.usage = MTLTextureUsageRenderTarget, td.storageMode = MTLStorageModePrivate;
	id<MTLTexture> target = [gDevice newTextureWithDescriptor:td];
	id<MTLBuffer> out = [gDevice newBufferWithLength:kSide * kSide * 4 options:MTLResourceStorageModeShared];
	MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
	pass.colorAttachments[0].texture = target, pass.colorAttachments[0].loadAction = MTLLoadActionClear, pass.colorAttachments[0].storeAction = MTLStoreActionStore;
	id<MTLCommandBuffer> cb = [queue commandBuffer];
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass];
	[e setRenderPipelineState:state];
	[e setVertexBytes:corners length:sizeof corners atIndex:at.index];
	[e setVertexBytes:colour length:sizeof colour atIndex:colours.index];
	[e setVertexBytes:placeBytes length:place.bufferDataSize atIndex:place.index];
	[e setFragmentBytes:toneBytes length:tone.bufferDataSize atIndex:tone.index];
	[e setFragmentTexture:source atIndex:grey.index];
	[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
	[e endEncoding];
	id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
	[b copyFromTexture:target sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(kSide, kSide, 1) toBuffer:out destinationOffset:0
	    destinationBytesPerRow:kSide * 4 destinationBytesPerImage:kSide * kSide * 4];
	[b endEncoding];
	wait10(cb, @"draw by name");
	if (cb.status != MTLCommandBufferStatusCompleted)
		return cb.error.localizedDescription ?: @"the draw failed";
	const uint8_t *got = out.contents;
	for (int i = 0; i < kSide * kSide * 4; i++) {
		const float want = texels[i] * colour[i & 3] * half;
		if (fabsf(got[i] - want) > 1)
			return [NSString stringWithFormat:@"byte %d is %u, not %.1f", i, got[i], want];
	}
	return nil;
}

int main(int argc, char **argv) {
	setvbuf(stdout, NULL, _IOLBF, 0);
	if (argc > 1)
		gFirst = gLast = atoi(argv[1]);
	if (argc > 2)
		gLast = atoi(argv[2]);
	@autoreleasepool {
		gDevice = MTLCreateSystemDefaultDevice();
		printf("%s\n", gDevice.name.UTF8String);
		NSError *error = nil;
		gLibrary = [gDevice newLibraryWithSource:kSource options:nil error:&error];
		if (!gLibrary) {
			printf("no library: %s\n", error.localizedDescription.UTF8String);
			return 1;
		}
		NSString *why = nil;
		MTLRenderPipelineReflection *full = reflect(descriptor(@"vs", @"fs", -1, streams(10, 12, 13)), kAll, &why);
		if (next())
			result(@"a reflection", why ?: full ? nil : @"none");
		if (next())
			result(@"it is Metal's class", [(id)full isKindOfClass:[MTLRenderPipelineReflection class]] ? nil : NSStringFromClass([full class]));
		if (next())
			result(@"vertex bindings: names, order", same(names(full.vertexBindings), wanted(kVertex, kVertexCount)));
		for (int i = 0; i < kVertexCount; i++)
			if (next())
				result([@"vertex " stringByAppendingString:[kVertex[i] componentsSeparatedByString:@" "].firstObject],
				       (NSUInteger)i < full.vertexBindings.count ? same(bindingText(full.vertexBindings[i]), kVertex[i]) : @"missing");
		if (next())
			result(@"fragment bindings: names, order", same(names(full.fragmentBindings), wanted(kFragment, kFragmentCount)));
		for (int i = 0; i < kFragmentCount; i++)
			if (next())
				result([@"fragment " stringByAppendingString:[kFragment[i] componentsSeparatedByString:@" "].firstObject],
				       (NSUInteger)i < full.fragmentBindings.count ? same(bindingText(full.fragmentBindings[i]), kFragment[i]) : @"missing");
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
		if (next())
			result(@"the older lists: the same", same(names(full.vertexArguments), names(full.vertexBindings)) ?: same(names(full.fragmentArguments), names(full.fragmentBindings)));
		if (next()) {
			MTLArgument *a = (id)bindingNamed((id)full.vertexArguments, @"scene");
			result(@"an older argument", a.type == MTLArgumentTypeBuffer && a.index == 1 && a.isActive && a.bufferDataSize == 352 && a.bufferAlignment == constantAlignment(16) &&
			       a.bufferStructType.members.count == 15 && a.access == MTLArgumentAccessReadOnly ? nil : @"another size, index or type");
		}
#pragma clang diagnostic pop
		if (next())
			result(@"no tile, object or mesh bindings", full.tileBindings && !full.tileBindings.count && full.objectBindings && !full.objectBindings.count && full.meshBindings &&
			       !full.meshBindings.count ? nil : @"nil, or not empty");
		if (next()) {
			MTLRenderPipelineReflection *r = reflect(descriptor(@"vsPulled", @"fsSeveral", -1, nil), kAll, &why);
			result(@"an array of textures", why ?: same(r.fragmentBindings.count == 2 ? bindingText(r.fragmentBindings[0]) : names(r.fragmentBindings), @"several texture 10 ro 2d float x3"));
		}

		// what each option fills in
		if (next()) {
			MTLRenderPipelineReflection *r = reflect(descriptor(@"vsPulled", @"fsConstants", 1, nil), MTLPipelineOptionNone, &why);
			result(@"no option: a pipeline, no reflection", why ?: r ? @"a reflection" : nil);
		}
		if (next()) {
			MTLRenderPipelineReflection *r = reflect(descriptor(@"vs", @"fs", -1, streams(10, 12, 13)), kInfo, &why);
			id<MTLBufferBinding> scene = bindingNamed(r.vertexBindings, @"scene");
			result(@"binding info only: no struct types", why ?: same(names(r.vertexBindings), wanted(kVertex, kVertexCount)) ?:
			       same(bindingText(scene), @"scene buffer 1 ro struct size 352 align C16"));
		}
		if (next()) {
			MTLRenderPipelineReflection *r = reflect(descriptor(@"vs", @"fs", -1, streams(10, 12, 13)), MTLPipelineOptionBufferTypeInfo, &why);
			result(@"buffer type info only: both", why ?: same(names(r.vertexBindings), wanted(kVertex, kVertexCount)) ?:
			       same(r.vertexBindings.count > 3 ? bindingText(r.vertexBindings[3]) : @"", kVertex[3]));
		}
		if (next()) {
			NSError *e = nil;
			result(@"nobody asks: options, no place for it", [gDevice newRenderPipelineStateWithDescriptor:descriptor(@"vsPulled", @"fsPlain", -1, nil) options:kAll reflection:NULL error:&e] ? nil
			       : e.localizedDescription ?: @"no pipeline");
		}

		// stages without arguments, constants, vertex descriptors
		if (next()) {
			MTLRenderPipelineReflection *r = reflect(descriptor(@"vsWrites", nil, -1, nil), kAll, &why);
			result(@"no fragment function", why ?: !r.fragmentBindings || r.fragmentBindings.count ? @"fragment bindings nil or not empty" :
			       same(names(r.vertexBindings), @"positions out") ?: same(bindingText(r.vertexBindings[1]), @"out buffer 1 rw float4 size 16 align 16"));
		}
		if (next()) {
			MTLRenderPipelineReflection *r = reflect(descriptor(@"vsNone", @"fsPlain", -1, nil), kAll, &why);
			result(@"stages without arguments: empty lists", why ?: r.vertexBindings && !r.vertexBindings.count && r.fragmentBindings && !r.fragmentBindings.count ? nil : @"nil, or not empty");
		}
		static const char *const lists[4] = { "always", "always optional", "always maybe", "always optional maybe" };
		for (int k = 0; k < 4; k++)
			if (next()) {
				MTLRenderPipelineReflection *r = reflect(descriptor(@"vsPulled", @"fsConstants", k, nil), kAll, &why);
				result([NSString stringWithFormat:@"function constants %d %d", k & 1, k >> 1], why ?: same(names(r.fragmentBindings), @(lists[k])));
			}
		if (next()) {
			MTLRenderPipelineReflection *r = reflect(descriptor(@"vs", @"fs", -1, streams(20, 9, 6)), kAll, &why);
			NSMutableString *t = [NSMutableString string];
			for (NSUInteger i = 0; i < 3 && i < r.vertexBindings.count; i++)
				[t appendFormat:@"%@ %lu%s, ", r.vertexBindings[i].name, (unsigned long)r.vertexBindings[i].index, r.vertexBindings[i].isUsed ? "" : " unused"];
			result(@"the same shader, other vertex buffers", why ?: same(t, @"vertexBuffer.0 6 unused, vertexBuffer.1 9, vertexBuffer.2 20, "));
		}
		if (next()) {
			id<MTLBufferBinding> b = bindingNamed(full.fragmentBindings, @"material");
			id<MTLArgumentEncoder> e = b ? [gDevice newArgumentEncoderWithBufferBinding:b] : nil;
			result(@"an argument encoder of a binding", e.encodedLength == 96 ? nil : [NSString stringWithFormat:@"length %lu, not 96", (unsigned long)e.encodedLength]);
		}
		if (next()) {
			MTLAutoreleasedComputePipelineReflection r = nil;
			NSError *e = nil;
			id state = [gDevice newComputePipelineStateWithFunction:function(@"cs", -1) options:kAll reflection:&r error:&e];
			result(@"a compute pipeline's, threadgroup memory", !state ? e.localizedDescription ?: @"no pipeline" : same(names(r.bindings), @"o shared") ?:
			       same(bindingText(r.bindings[1]), @"shared threadgroup 0 rw size 16 align 16"));
		}

		// asynchronous: the descriptor is the caller's again as soon as the call returns
		if (next()) {
			MTLRenderPipelineDescriptor *d = descriptor(@"vs", @"fs", -1, streams(10, 12, 13));
			dispatch_semaphore_t done = dispatch_semaphore_create(0);
			__block NSString *wrong = nil;
			[gDevice newRenderPipelineStateWithDescriptor:d options:kAll completionHandler:^(id<MTLRenderPipelineState> s, MTLRenderPipelineReflection *r, NSError *e) {
				wrong = !s ? e.localizedDescription ?: @"no pipeline" : same(names(r.vertexBindings), wanted(kVertex, kVertexCount)) ?: same(names(r.fragmentBindings), wanted(kFragment, kFragmentCount));
				dispatch_semaphore_signal(done);
			}];
			d.vertexFunction = function(@"vsPulled", -1), d.fragmentFunction = function(@"fsPlain", -1), d.vertexDescriptor = nil;
			result(@"asynchronous, its descriptor changed after", dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_SEC)) ? @"the handler did not come within 20 s" : wrong);
		}

		// with binary archives
		id<MTLBinaryArchive> archive = [gDevice newBinaryArchiveWithDescriptor:[MTLBinaryArchiveDescriptor new] error:&error];
		MTLRenderPipelineDescriptor *kept = descriptor(@"vsPulled", @"fsConstants", 3, nil);
		kept.binaryArchives = archive ? @[ archive ] : nil;
		const MTLPipelineOption strict = kAll | MTLPipelineOptionFailOnBinaryArchiveMiss;
		if (next()) {
			NSError *e = nil;
			MTLAutoreleasedRenderPipelineReflection r = (id)[NSNull null];
			id state = [gDevice newRenderPipelineStateWithDescriptor:kept options:strict reflection:&r error:&e];
			result(@"not in the archive: refused", !archive ? @"no archive" : state ? @"a pipeline" : !e ? @"no error" : r ? @"a reflection" : nil);
		}
		if (next()) {
			NSError *e = nil;
			const BOOL added = [archive addRenderPipelineFunctionsWithDescriptor:kept error:&e];
			MTLRenderPipelineReflection *r = added ? reflect(kept, strict, &why) : nil;
			result(@"in the archive: pipeline and reflection", !added ? e.localizedDescription ?: @"not added" : why ?: same(names(r.fragmentBindings), @"always optional maybe"));
		}

		// on the card
		id<MTLCommandQueue> queue = [gDevice newCommandQueue];
		if (next())
			result(@"a draw bound by the reflection's names", drawByName(queue));
		if (next())
			result(@"and again, from the pipelines kept", drawByName(queue));
		printf("%d of %d cases wrong\n", gWrong, gRan);
	}
	return gWrong != 0;
}
