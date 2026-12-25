// Texture reads and writes with ushort coordinates in kernels, on every shape of texture and every type of texel, and some with uint for
// comparison. A write case fills the texture from the CPU, writes two texels of three of every level, slice and depth from kernels, and compares
// all of its bytes with the CPU's own values: the texels not written must be as they were. Short texels are negative half of the time, and go to
// 8, 16 and 32 bit formats: in the last a lost sign shows as 65533 for -3.
//   clang -fobjc-arc -framework Metal -framework Foundation test/texture-ushort-coords-probe.m -o texture-ushort-coords-probe
//   texture-ushort-coords-probe [first [last]]
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#pragma clang diagnostic ignored "-Wunguarded-availability-new"   // (MSL 3.2 and texture atomics: macOS 15)

enum { k1D, k1DArray, k2D, k2DArray, k3D, kCube, kCubeArray, kBuffer, kMultisampled, kDepth, kDepthArray, kShapes };
static NSString *const kShapeNames[kShapes] = { @"1d", @"1d_array", @"2d", @"2d_array", @"3d", @"cube", @"cube_array", @"buffer", @"2d_ms", @"depth2d", @"depth2d_array" };

// AT: the place of thread q in the shape, z the slice, depth or face; the values are hash() below in C
static NSString *const kSource = @"#include <metal_stdlib>\n"
	"using namespace metal;\n"
	"struct P { uint level, m, r, b, w, h; };\n"
	"#if SHAPE == 0\n#define TEX texture1d\n#define AT(C) q.x\n"
	"#elif SHAPE == 1\n#define TEX texture1d_array\n#define AT(C) q.x, q.z\n"
	"#elif SHAPE == 2\n#define TEX texture2d\n#define AT(C) q.xy\n#define LEVELS 1\n"
	"#elif SHAPE == 3\n#define TEX texture2d_array\n#define AT(C) q.xy, q.z\n#define LEVELS 1\n"
	"#elif SHAPE == 4\n#define TEX texture3d\n#define AT(C) q\n#define LEVELS 1\n"
	"#elif SHAPE == 5\n#define TEX texturecube\n#define AT(C) q.xy, q.z\n#define LEVELS 1\n"
	"#elif SHAPE == 6\n#define TEX texturecube_array\n#define AT(C) q.xy, C(q.z % 6), C(q.z / 6)\n#define LEVELS 1\n"
	"#elif SHAPE == 7\n#define TEX texture_buffer\n#define AT(C) q.x\n"
	"#endif\n"
	"static uint4 hash(uint3 q, constant P &a) { return (q.x * 73 + q.y * 151 + q.z * 811 + a.level * 3001 + uint4(5, 22, 39, 56)) * a.m % a.r - a.b; }\n"
	"static bool skipped(uint3 q) { return (q.x + q.y + q.z) % 3 == 0; }\n"
	"static uint place(uint3 q, constant P &a) { return q.x + a.w * (q.y + a.h * q.z); }\n"
	"#define VALUE_int int4(hash(uint3(q), a))\n"
	"#define VALUE_uint hash(uint3(q), a)\n"
	"#define VALUE_short short4(int4(hash(uint3(q), a)))\n"
	"#define VALUE_ushort ushort4(hash(uint3(q), a))\n"
	"#define VALUE_float (float4(int4(hash(uint3(q), a))) * 0.25f)\n"
	"#define VALUE_half half4(float4(int4(hash(uint3(q), a))) * 0.25f)\n"
	"#define BITS_int(v) int4(v)\n#define BITS_uint(v) int4(v)\n#define BITS_short(v) int4(v)\n#define BITS_ushort(v) int4(v)\n"
	"#define BITS_float(v) as_type<int4>(float4(v))\n#define BITS_half(v) as_type<int4>(float4(v))\n"
	"#if SHAPE < 8\n"
	"#define PLAIN(T, C, on, ...) \\\n"
	"kernel void write##on##_##T##_##C(TEX<T, access::write> t [[texture(0)]], constant P &a [[buffer(0)]], C##3 q [[thread_position_in_grid]]) \\\n"
	"{ if (!skipped(uint3(q))) t.write(VALUE_##T, AT(C) __VA_ARGS__); } \\\n"
	"kernel void read##on##_##T##_##C(TEX<T, access::read> t [[texture(0)]], constant P &a [[buffer(0)]], device int4 *o [[buffer(1)]], C##3 q [[thread_position_in_grid]]) \\\n"
	"{ o[place(uint3(q), a)] = BITS_##T(t.read(AT(C) __VA_ARGS__)); }\n"
	"#define BOTH(T, C, name, ...) \\\n"
	"kernel void name##_##T##_##C(TEX<T, access::read_write __VA_ARGS__> t [[texture(0)]], C##3 q [[thread_position_in_grid]]) \\\n"
	"{ if (!skipped(uint3(q))) t.write(T##4(t.read(AT(C)) + T##4(1)), AT(C)); }\n"
	"#ifdef LEVELS\n#define ONE(T, C) PLAIN(T, C, ) PLAIN(T, C, Level, , C(a.level))\n#else\n#define ONE(T, C) PLAIN(T, C, )\n#endif\n"
	"ONE(short, ushort) ONE(int, ushort) ONE(ushort, ushort) ONE(uint, ushort) ONE(half, ushort) ONE(float, ushort)\n"
	"ONE(short, uint) ONE(ushort, uint) ONE(half, uint)\n"
	"BOTH(short, ushort, both) BOTH(int, ushort, both) BOTH(ushort, ushort, both) BOTH(uint, ushort, both) BOTH(float, ushort, both) BOTH(short, uint, both)\n"
	"BOTH(short, ushort, coherent, , memory_coherence_device) BOTH(float, ushort, coherent, , memory_coherence_device)\n"
	"#if SHAPE < 5\n"
	"#define ATOMIC(C) kernel void atomic_uint_##C(TEX<uint, access::read_write> t [[texture(0)]], constant P &a [[buffer(0)]], device int4 *o [[buffer(1)]], C##3 q [[thread_position_in_grid]]) \\\n"
	"{ if (!skipped(uint3(q))) o[place(uint3(q), a)] = int4(t.atomic_fetch_add(AT(C), uint4(7))); }\n"
	"ATOMIC(ushort) ATOMIC(uint)\n"
	"#endif\n"
	"#else\n"   // multisampled and depth textures: filled by a draw (every sample alike, a slice at a time), read by a kernel
	"vertex float4 full(uint i [[vertex_id]]) { return float4(i & 1 ? 3 : -1, i & 2 ? 3 : -1, 0, 1); }\n"
	"#if SHAPE == 8\n"
	"#define ONE(T, C) \\\n"
	"kernel void read_##T##_##C(texture2d_ms<T, access::read> t [[texture(0)]], constant P &a [[buffer(0)]], device int4 *o [[buffer(1)]], C##3 q [[thread_position_in_grid]]) \\\n"
	"{ o[place(uint3(q), a)] = BITS_##T(t.read(q.xy, q.z)); }\n"
	"#define DRAW(T) fragment T##4 draw_##T(float4 at [[position]], constant P &a [[buffer(0)]]) { const uint3 q(uint2(at.xy), 0); return VALUE_##T; }\n"
	"DRAW(short) DRAW(ushort) DRAW(half) DRAW(float)\n"
	"ONE(short, ushort) ONE(ushort, ushort) ONE(half, ushort) ONE(float, ushort) ONE(short, uint)\n"
	"#else\n"
	"struct D { float d [[depth(any)]]; };\n"
	"fragment D draw_depth(float4 at [[position]], constant P &a [[buffer(0)]]) { const uint2 p = uint2(at.xy); return { float(p.x + 512 * p.y + 8192 * a.b) / 65536 }; }\n"
	"#if SHAPE == 9\n#define TEX depth2d\n#define AT q.xy\n#else\n#define TEX depth2d_array\n#define AT q.xy, q.z\n#endif\n"
	"#define ONE(C) kernel void read_float_##C(TEX<float, access::read> t [[texture(0)]], constant P &a [[buffer(0)]], device int4 *o [[buffer(1)]], C##3 q [[thread_position_in_grid]]) \\\n"
	"{ o[place(uint3(q), a)] = int4(int(t.read(AT) * 65536)); }\n"
	"ONE(ushort) ONE(uint)\n"
	"#endif\n"
	"#endif\n";
// (end of the source)

typedef struct { uint32_t level, m, r, b, w, h; } Params;
typedef struct { const char *type; MTLPixelFormat format; int bytes, channels; uint32_t m, r, b; bool isUint; } Texel;   // bytes: of a channel

static const Texel kInt32 = { "int", MTLPixelFormatRGBA32Sint, 4, 4, 2654435761u, 4294967291u, 2147483645u }, kShort32 = { "short", MTLPixelFormatRGBA32Sint, 4, 4, 40503, 65521, 32760 },
                   kShort16 = { "short", MTLPixelFormatRGBA16Sint, 2, 4, 40503, 65521, 32760 }, kShort8 = { "short", MTLPixelFormatRGBA8Sint, 1, 4, 37, 251, 125 },
                   kInt8 = { "int", MTLPixelFormatRGBA8Sint, 1, 4, 37, 251, 125 }, kUint32 = { "uint", MTLPixelFormatRGBA32Uint, 4, 4, 2654435761u, 4294967291u, 0, true },
                   kUshort32 = { "ushort", MTLPixelFormatRGBA32Uint, 4, 4, 40503, 65521, 0, true }, kUshort16 = { "ushort", MTLPixelFormatRGBA16Uint, 2, 4, 40503, 65521, 0, true },
                   kUshort8 = { "ushort", MTLPixelFormatRGBA8Uint, 1, 4, 37, 251, 0, true }, kHalf16 = { "half", MTLPixelFormatRGBA16Float, 2, 4, 40503, 4001, 2000 },
                   kFloat32 = { "float", MTLPixelFormatRGBA32Float, 4, 4, 40503, 2000001, 1000000 };
static const Texel kShortR = { "short", MTLPixelFormatR32Sint, 4, 1, 40503, 65521, 32760 }, kIntR = { "int", MTLPixelFormatR32Sint, 4, 1, 2654435761u, 4294967291u, 2147483645u },
                   kUshortR = { "ushort", MTLPixelFormatR32Uint, 4, 1, 40503, 65521, 0, true }, kUintR = { "uint", MTLPixelFormatR32Uint, 4, 1, 2654435761u, 4294967291u, 0, true },
                   kFloatR = { "float", MTLPixelFormatR32Float, 4, 1, 40503, 2000001, 1000000 };

typedef struct { int w, h, layers, levels; } Extent;   // layers: slices, faces or depth (each level of a 3D texture has half of it)

static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static int gCase, gFirst = 1, gLast = 1 << 30, gRan, gWrong;

static BOOL isFloat(const Texel *t) { return !strcmp(t->type, "float") || !strcmp(t->type, "half"); }
static int widthOf(Extent s, int l) { return MAX(s.w >> l, 1); }
static int heightOf(Extent s, int l) { return MAX(s.h >> l, 1); }
static int depthOf(int shape, Extent s, int l) { return shape == k3D ? MAX(s.layers >> l, 1) : s.layers; }
static BOOL skipped(int x, int y, int z) { return (x + y + z) % 3 == 0; }

// The value of a channel, as a whole number (a float's is a quarter of it)
static int64_t hash(const Texel *t, int x, int y, int z, int l, int c)
{
	const uint32_t v = (x * 73u + y * 151u + z * 811u + l * 3001u + 5 + 17u * c) * t->m % t->r;
	return (int64_t)v - t->b;
}

static void store(const Texel *t, void *to, int64_t v)
{
	if (isFloat(t) && t->bytes == 2)
		*(_Float16 *)to = (_Float16)(v * 0.25);
	else if (isFloat(t))
		*(float *)to = v * 0.25f;
	else
		memcpy(to, &v, t->bytes);
}

static int32_t readBits(const Texel *t, int64_t v)   // what the reading kernels give for it
{
	const float f = v * 0.25f;
	int32_t bits;
	memcpy(&bits, &f, 4);
	return isFloat(t) ? bits : (int32_t)v;
}

static NSString *finish(id<MTLCommandBuffer> cb)
{
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[cb addCompletedHandler:^(id<MTLCommandBuffer> b) { (void)b; dispatch_semaphore_signal(done); }];
	[cb commit];
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC))) {
		printf("%d: did not finish within 10 s: stopped\n", gCase);
		exit(1);
	}
	return cb.status == MTLCommandBufferStatusCompleted ? nil : cb.error.localizedDescription ?: @"failed";
}

static id<MTLFunction> function(int shape, NSString *name, NSString **why)
{
	static id<MTLLibrary> libraries[kShapes];
	NSError *error = nil;
	if (!libraries[shape]) {
		MTLCompileOptions *o = [MTLCompileOptions new];
		o.languageVersion = MTLLanguageVersion3_2, o.preprocessorMacros = @{ @"SHAPE" : @(shape) };
		libraries[shape] = [gDevice newLibraryWithSource:kSource options:o error:&error];
	}
	id<MTLFunction> f = [libraries[shape] newFunctionWithName:name];
	if (!f)
		*why = error.localizedDescription ?: [@"no function " stringByAppendingString:name];
	return f;
}

static id<MTLComputePipelineState> pipeline(int shape, NSString *name, NSString **why)
{
	static NSMutableDictionary *made;
	made = made ?: [NSMutableDictionary dictionary];
	NSString *key = [NSString stringWithFormat:@"%d %@", shape, name];
	if (made[key])
		return made[key];
	NSError *error = nil;
	id<MTLFunction> f = function(shape, name, why);
	id<MTLComputePipelineState> p = f ? [gDevice newComputePipelineStateWithFunction:f error:&error] : nil;
	if (p)
		made[key] = p;
	else if (f)
		*why = [NSString stringWithFormat:@"no pipeline: %@", error.localizedDescription ?: @"-"];
	return p;
}

static MTLTextureDescriptor *descriptor(int shape, const Texel *t, Extent s, MTLTextureUsage usage)
{
	static const MTLTextureType types[] = { MTLTextureType1D, MTLTextureType1DArray, MTLTextureType2D, MTLTextureType2DArray, MTLTextureType3D, MTLTextureTypeCube, MTLTextureTypeCubeArray };
	MTLTextureDescriptor *d = [MTLTextureDescriptor new];
	d.textureType = types[shape], d.pixelFormat = t->format, d.width = s.w, d.height = s.h, d.mipmapLevelCount = s.levels;
	d.depth = shape == k3D ? s.layers : 1, d.arrayLength = shape == kCubeArray ? s.layers / 6 : shape == k1DArray || shape == k2DArray ? s.layers : 1;
	d.storageMode = MTLStorageModeManaged, d.usage = usage;
	return d;
}

// One level of the texture, slice after slice without gaps, from or to the CPU's memory
static void move(int shape, id<MTLTexture> x, const Texel *t, Extent s, int l, uint8_t *bytes, BOOL up)
{
	const NSUInteger row = (NSUInteger)widthOf(s, l) * t->bytes * t->channels, image = row * heightOf(s, l);
	for (int z = 0; z < depthOf(shape, s, l); z++, bytes += image) {
		const MTLRegion r = MTLRegionMake3D(0, 0, shape == k3D ? z : 0, widthOf(s, l), heightOf(s, l), 1);
		const NSUInteger slice = shape == k3D ? 0 : z;
		if (up)
			[x replaceRegion:r mipmapLevel:l slice:slice withBytes:bytes bytesPerRow:row bytesPerImage:image];
		else
			[x getBytes:bytes bytesPerRow:row bytesPerImage:image fromRegion:r mipmapLevel:l slice:slice];
	}
}

static BOOL asked(void)   // a case's number: whether it was asked for
{
	gCase++;
	return gCase >= gFirst && gCase <= gLast;
}

static void result(NSString *name, NSString *why)
{
	gRan++, gWrong += why != nil;
	printf("%3d %-46s %s%s\n", gCase, name.UTF8String, why ? "WRONG  " : "ok", why ? why.UTF8String : "");
}

// kind: "write", "read", "both" (read, add one, write), "coherent" (the same, memory_coherence_device) or "atomic" (add seven, the old value kept)
static NSString *run(NSString *kind, int shape, const Texel *t, NSString *coord, Extent s)
{
	const BOOL reads = [kind isEqual:@"read"], writes = [kind isEqual:@"write"], atomic = [kind isEqual:@"atomic"], texels = !writes;
	NSString *why = nil;
	const int pixel = t->bytes * t->channels;
	NSUInteger bytes[16] = {}, at[16] = {}, threads[16] = {}, total = 0, outs = 0;
	for (int l = 0; l < s.levels; l++) {
		threads[l] = (NSUInteger)widthOf(s, l) * heightOf(s, l) * depthOf(shape, s, l), bytes[l] = threads[l] * pixel;
		at[l] = total, total += bytes[l], outs += threads[l];
	}
	// before: a texel's own value where the kernel reads, else bytes that no value has
	NSMutableData *before = [NSMutableData dataWithLength:total], *want, *got = [NSMutableData dataWithLength:total];
	memset(before.mutableBytes, 0x5a, total);
	want = [before mutableCopy];
	for (int l = 0; l < s.levels; l++)
		for (int z = 0, i = 0; z < depthOf(shape, s, l); z++)
			for (int y = 0; y < heightOf(s, l); y++)
				for (int x = 0; x < widthOf(s, l); x++, i++)
					for (int c = 0; c < t->channels; c++) {
						const NSUInteger p = at[l] + (NSUInteger)i * pixel + c * t->bytes;
						const int64_t v = hash(t, x, y, z, l, c);
						if (texels)
							store(t, (uint8_t *)before.mutableBytes + p, v);
						if (texels || !skipped(x, y, z))
							store(t, (uint8_t *)want.mutableBytes + p, reads || (texels && skipped(x, y, z)) || writes ? v : v + (atomic ? 7 : isFloat(t) ? 4 : 1));
					}
	const MTLTextureUsage usage = (reads ? 0 : MTLTextureUsageShaderWrite) | (writes ? 0 : MTLTextureUsageShaderRead) | (atomic ? MTLTextureUsageShaderAtomic : 0);
	id<MTLBuffer> back = nil;
	id<MTLTexture> x;
	if (shape == kBuffer) {
		back = [gDevice newBufferWithBytes:before.bytes length:total options:MTLResourceStorageModeShared];
		MTLTextureDescriptor *d = [MTLTextureDescriptor textureBufferDescriptorWithPixelFormat:t->format width:s.w resourceOptions:MTLResourceStorageModeShared usage:usage];
		x = [back newTextureWithDescriptor:d offset:0 bytesPerRow:total];
	} else {
		x = [gDevice newTextureWithDescriptor:descriptor(shape, t, s, usage)];
		for (int l = 0; l < s.levels && x; l++)
			move(shape, x, t, s, l, (uint8_t *)before.mutableBytes + at[l], YES);
	}
	id<MTLBuffer> out = [gDevice newBufferWithLength:outs * 16 options:MTLResourceStorageModeShared];
	if (!x || !out)
		return @"no texture";
	memset(out.contents, 0xa5, out.length);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	NSUInteger outAt = 0;
	for (int l = 0; l < s.levels && !why; l++) {
		id<MTLComputePipelineState> p = pipeline(shape, [NSString stringWithFormat:@"%@%@_%s_%@", kind, l ? @"Level" : @"", t->type, coord], &why);
		if (!p)
			break;
		const Params a = { l, t->m, t->r, t->b, widthOf(s, l), heightOf(s, l) };
		[e setComputePipelineState:p];
		[e setTexture:x atIndex:0];
		[e setBytes:&a length:sizeof a atIndex:0];
		[e setBuffer:out offset:outAt * 16 atIndex:1];
		[e dispatchThreads:MTLSizeMake(widthOf(s, l), heightOf(s, l), depthOf(shape, s, l)) threadsPerThreadgroup:MTLSizeMake(MIN(widthOf(s, l), 8), MIN(heightOf(s, l), 8), 1)];
		outAt += threads[l];
	}
	[e endEncoding];
	if (why)
		return why;
	if (!back && !reads) {
		id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
		[b synchronizeResource:x];
		[b endEncoding];
	}
	if ((why = finish(cb)))
		return why;
	if (back)
		memcpy(got.mutableBytes, back.contents, total);
	for (int l = 0; l < s.levels && !back; l++)
		move(shape, x, t, s, l, (uint8_t *)got.mutableBytes + at[l], NO);
	const int32_t *o = out.contents;
	NSUInteger off = 0;
	for (int l = 0; l < s.levels; l++)
		for (int z = 0, i = 0; z < depthOf(shape, s, l); z++)
			for (int y = 0; y < heightOf(s, l); y++)
				for (int x = 0; x < widthOf(s, l); x++, i++, o += 4)
					for (int c = 0; c < t->channels; c++) {
						const NSUInteger p = at[l] + (NSUInteger)i * pixel + c * t->bytes;
						const uint8_t *g = (const uint8_t *)got.bytes + p, *w = (const uint8_t *)want.bytes + p;
						int32_t a = 0, b = 0;
						BOOL bad = memcmp(g, w, t->bytes) != 0;
						if (bad)
							memcpy(&a, g, t->bytes), memcpy(&b, w, t->bytes);
						else if (reads || atomic) {   // what the kernel read; an atomic's: the red channel, where it wrote
							a = o[c], b = atomic && skipped(x, y, z) ? (int32_t)0xa5a5a5a5 : readBits(t, hash(t, x, y, z, l, c));
							bad = a != b;
						}
						if (bad && !off++)
							why = [NSString stringWithFormat:@"level %d, %d,%d,%d channel %d%s: 0x%x, not 0x%x", l, x, y, z, c, skipped(x, y, z) ? " (not written)" : "", a, b];
					}
	return why ? [why stringByAppendingFormat:@" (%lu values)", (unsigned long)off] : nil;
}

static void one(NSString *kind, int shape, const Texel *t, NSString *coord, Extent s)
{
	NSString *name = [NSString stringWithFormat:@"%@ %@ %@ %s/%d %dx%dx%d", kind, kShapeNames[shape], coord, t->type, 8 * t->bytes, s.w, s.h, s.layers];
	if (asked())
		@autoreleasepool { result(name, run(kind, shape, t, coord, s)); }
}

// Multisampled and depth textures: drawn, then read by a kernel
static void drawn(int shape, const Texel *t, NSString *coord)
{
	enum { kWide = 300, kHigh = 12, kSamples = 4, kSlices = 3 };
	const BOOL depth = shape != kMultisampled;
	const int layers = shape == kDepth ? 1 : shape == kDepthArray ? kSlices : kSamples;
	NSString *name = [NSString stringWithFormat:@"read %@ %@ %s/%d %dx%dx%d", kShapeNames[shape], coord, t->type, 8 * t->bytes, kWide, kHigh, layers], *why = nil;
	if (!asked())
		return;
	@autoreleasepool {
		MTLTextureDescriptor *d = [MTLTextureDescriptor new];
		d.textureType = depth ? shape == kDepth ? MTLTextureType2D : MTLTextureType2DArray : MTLTextureType2DMultisample;
		d.width = kWide, d.height = kHigh, d.arrayLength = shape == kDepthArray ? kSlices : 1, d.sampleCount = depth ? 1 : kSamples;
		d.pixelFormat = depth ? MTLPixelFormatDepth32Float : t->format, d.storageMode = MTLStorageModePrivate;
		d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
		id<MTLTexture> x = [gDevice newTextureWithDescriptor:d];
		MTLRenderPipelineDescriptor *r = [MTLRenderPipelineDescriptor new];
		r.vertexFunction = function(shape, @"full", &why);
		r.fragmentFunction = function(shape, depth ? @"draw_depth" : [NSString stringWithFormat:@"draw_%s", t->type], &why);
		r.rasterSampleCount = d.sampleCount;
		if (depth)
			r.depthAttachmentPixelFormat = d.pixelFormat;
		else
			r.colorAttachments[0].pixelFormat = d.pixelFormat;
		NSError *error = nil;
		id<MTLRenderPipelineState> draw = why ? nil : [gDevice newRenderPipelineStateWithDescriptor:r error:&error];
		id<MTLComputePipelineState> p = why ? nil : pipeline(shape, [NSString stringWithFormat:@"read_%s_%@", t->type, coord], &why);
		id<MTLBuffer> out = [gDevice newBufferWithLength:kWide * kHigh * layers * 16 options:MTLResourceStorageModeShared];
		if (!x || !draw || !p || !out) {
			result(name, why ?: x ? [NSString stringWithFormat:@"no draw pipeline: %@", error.localizedDescription] : @"no texture");
			return;
		}
		MTLDepthStencilDescriptor *z = [MTLDepthStencilDescriptor new];
		z.depthCompareFunction = MTLCompareFunctionAlways, z.depthWriteEnabled = YES;
		id<MTLDepthStencilState> state = [gDevice newDepthStencilStateWithDescriptor:z];
		id<MTLCommandBuffer> cb = [gQueue commandBuffer];
		Params a = { 0, t->m, t->r, t->b, kWide, kHigh };
		for (int s = 0; s < (depth ? layers : 1); s++) {
			MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor new];
			MTLRenderPassAttachmentDescriptor *to = depth ? pass.depthAttachment : (MTLRenderPassAttachmentDescriptor *)pass.colorAttachments[0];
			to.texture = x, to.slice = s, to.loadAction = MTLLoadActionClear, to.storeAction = MTLStoreActionStore;
			id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass];
			[e setRenderPipelineState:draw];
			if (depth)
				[e setDepthStencilState:state], a.b = s;   // (the slice)
			[e setFragmentBytes:&a length:sizeof a atIndex:0];
			[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
			[e endEncoding];
		}
		id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
		[e setComputePipelineState:p];
		[e setTexture:x atIndex:0];
		[e setBytes:&a length:sizeof a atIndex:0];
		[e setBuffer:out offset:0 atIndex:1];
		[e dispatchThreads:MTLSizeMake(kWide, kHigh, layers) threadsPerThreadgroup:MTLSizeMake(8, 4, 1)];
		[e endEncoding];
		why = finish(cb);
		const int32_t *o = out.contents;
		for (int s = 0; s < layers; s++)
			for (int y = 0; y < kHigh; y++)
				for (int i = 0; i < kWide; i++, o += 4)
					for (int c = 0; c < (depth ? 4 : t->channels) && !why; c++) {
						const int32_t w = depth ? i + 512 * y + 8192 * (shape == kDepth ? 0 : s) : readBits(t, hash(t, i, y, 0, 0, c));
						if (o[c] != w)
							why = [NSString stringWithFormat:@"%d,%d,%d channel %d: 0x%x, not 0x%x", i, y, s, c, o[c], w];
					}
		result(name, why);
	}
}

int main(int argc, const char **argv)
{
	setvbuf(stdout, NULL, _IOLBF, 0);
	if (argc > 1)
		gFirst = atoi(argv[1]), gLast = argc > 2 ? atoi(argv[2]) : gFirst;
	@autoreleasepool {
		gDevice = MTLCreateSystemDefaultDevice();
		gQueue = [gDevice newCommandQueue];
		if (!gQueue) {
			printf("no device\n");
			return 1;
		}
		printf("%s\n", gDevice.name.UTF8String);
		static const Extent sizes[] = { { 300, 1, 1, 1 }, { 300, 1, 3, 1 }, { 300, 20, 1, 3 }, { 300, 12, 3, 3 }, { 300, 10, 6, 3 }, { 36, 36, 6, 3 }, { 36, 36, 12, 3 }, { 65536, 1, 1, 1 } };
		NSString *const s = @"ushort", *const u = @"uint";
		const Texel *const all[] = { &kShort32, &kShort16, &kShort8, &kInt32, &kInt8, &kUshort32, &kUshort16, &kUshort8, &kUint32, &kHalf16, &kFloat32 };
		const Texel *const few[] = { &kShort32, &kShort16, &kUshort16, &kHalf16 }, *const single[] = { &kShortR, &kIntR, &kUshortR, &kUintR, &kFloatR };
		for (NSString *kind in @[ @"write", @"read" ])
			for (int shape = k1D; shape <= kBuffer; shape++) {
				for (int t = 0; t < (int)(sizeof all / sizeof *all); t++)
					one(kind, shape, all[t], s, sizes[shape]);
				for (int t = 0; t < (int)(sizeof few / sizeof *few); t++)
					one(kind, shape, few[t], u, sizes[shape]);
			}
		for (int shape = k1D; shape <= kBuffer; shape++) {   // one level: a read_write texture's
			Extent flat = sizes[shape];
			flat.levels = 1;
			for (int t = 0; t < (int)(sizeof single / sizeof *single); t++)
				one(@"both", shape, single[t], s, flat);
			one(@"both", shape, &kShortR, u, flat);
			one(@"coherent", shape, &kShortR, s, flat);
			one(@"coherent", shape, &kFloatR, s, flat);
			if (shape <= k3D)
				one(@"atomic", shape, &kUintR, s, flat), one(@"atomic", shape, &kUintR, u, flat);
		}
		for (int t = 0; t < 4; t++)
			drawn(kMultisampled, (const Texel *[]){ &kShort16, &kUshort16, &kHalf16, &kFloatR }[t], s);
		drawn(kMultisampled, &kShort16, u);
		for (int shape = kDepth; shape <= kDepthArray; shape++)
			drawn(shape, &kFloatR, s), drawn(shape, &kFloatR, u);
		// the largest coordinates a shape has, last (the T#'s fields and row pitches at their ends)
		static const struct { int shape; Extent size; } large[] = {
			{ k1D, { 16384, 1, 1, 1 } }, { k1DArray, { 16384, 1, 2, 1 } }, { k1DArray, { 8, 1, 2048, 1 } }, { k2D, { 16384, 2, 1, 1 } }, { k2D, { 2, 16384, 1, 1 } },
			{ k2DArray, { 16384, 2, 2, 1 } }, { k2DArray, { 2, 16384, 2, 1 } }, { k2DArray, { 4, 4, 2048, 1 } }, { k3D, { 2048, 2, 2, 1 } }, { k3D, { 2, 2048, 2, 1 } },
			{ k3D, { 4, 4, 2048, 1 } }, { kCube, { 264, 264, 6, 1 } }, { kCubeArray, { 264, 264, 12, 1 } },
		};
		for (int i = 0; i < (int)(sizeof large / sizeof *large); i++)
			for (NSString *kind in @[ @"write", @"read" ])
				one(kind, large[i].shape, &kShort16, s, large[i].size);
		printf("%d of %d cases wrong\n", gWrong, gRan);
	}
	return gWrong != 0 || !gRan;
}
