// api-gaps-probe: what a feature check found missing. The times of a command buffer's scheduling; acceleration structures in heaps, built and
// traced; textures a shader reads and writes, in every format of read-write tier 2 and every shape, with a fence between; the bytes of the
// extended-range formats. What is expected is worked out here on the CPU. Takes a few seconds. `probe <from> <to>` runs those cases only.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/api-gaps-probe.m -o api-gaps-probe
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static int gCase, gRun, gWrong, gFrom = 1, gTo = 1 << 20;

static BOOL wanted(void) { gCase++; return gCase >= gFrom && gCase <= gTo; }
static void result(NSString *name, NSString *why)   // why nil: as expected
{
	gRun++, gWrong += why != nil;
	printf("%3d %s %s%s%s\n", gCase, why ? "WRONG" : "ok   ", name.UTF8String, why ? ": " : "", why ? why.UTF8String : "");
}

// Commits and waits, at most 5 s: with a card that does not answer the probe ends
static NSString *finish(id<MTLCommandBuffer> cb)
{
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[cb addCompletedHandler:^(id<MTLCommandBuffer> b) { dispatch_semaphore_signal(done); }];
	[cb commit];
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC))) {
		printf("a command buffer did not complete in 5 s\n%d of %d cases wrong\n", gWrong + 1, gRun + 1);
		exit(1);
	}
	[cb waitUntilCompleted];
	return cb.status == MTLCommandBufferStatusCompleted ? nil : cb.error.localizedDescription ?: @"the command buffer failed";
}

static id<MTLLibrary> library(NSString *source, NSString **why)
{
	NSError *e = nil;
	id<MTLLibrary> l = [gDevice newLibraryWithSource:[@"#include <metal_stdlib>\nusing namespace metal;\n" stringByAppendingString:source] options:nil error:&e];
	if (!l)
		*why = e.localizedDescription ?: @"no library";
	return l;
}

static id<MTLComputePipelineState> kernel(NSString *source, NSString **why)
{
	NSError *e = nil;
	id<MTLFunction> f = [library(source, why) newFunctionWithName:@"k"];
	id<MTLComputePipelineState> p = f ? [gDevice newComputePipelineStateWithFunction:f error:&e] : nil;
	if (!p && !*why)
		*why = [NSString stringWithFormat:@"no pipeline: %@", e.localizedDescription];
	return p;
}

static id<MTLBuffer> shared(NSUInteger bytes) { return [gDevice newBufferWithLength:bytes options:MTLResourceStorageModeShared]; }

// ---- times

static NSString *ordered(id<MTLCommandBuffer> cb, double before, double after)
{
	const double k0 = cb.kernelStartTime, k1 = cb.kernelEndTime, g0 = cb.GPUStartTime, g1 = cb.GPUEndTime;
	const double slack = 2e-6;   // (whole microseconds)
	return k0 >= before - slack && k0 <= k1 && k1 <= after + slack && k0 <= g0 && g0 <= g1 && g1 <= after + slack ? nil
	     : [NSString stringWithFormat:@"committed 0, kernel %.6f to %.6f, GPU %.6f to %.6f, completed %.6f s", k0 - before, k1 - before, g0 - before, g1 - before, after - before];
}

static id<MTLCommandBuffer> filling(id<MTLBuffer> b)
{
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
	[e fillBuffer:b range:NSMakeRange(0, b.length) value:7];
	[e endEncoding];
	return cb;
}

static void times(void)
{
	id<MTLBuffer> b = shared(1 << 20);
	if (wanted()) {
		id<MTLCommandBuffer> cb = filling(b);
		const BOOL zero = !cb.kernelStartTime && !cb.kernelEndTime;
		const double before = CACurrentMediaTime();
		NSString *why = finish(cb);
		result(@"times: 0 before the commit, then in order within it", why ?: !zero ? @"not 0 before the commit" : ordered(cb, before, CACurrentMediaTime()));
	}
	if (wanted()) {   // two command buffers of a queue, the second committed at once
		id<MTLCommandBuffer> first = filling(b), second = filling(b);
		const double before = CACurrentMediaTime();
		[first commit];
		NSString *why = finish(second);
		const double after = CACurrentMediaTime();
		result(@"times: two command buffers", why ?: ordered(first, before, after) ?: ordered(second, before, after) ?:
		       first.kernelStartTime <= second.kernelStartTime ? nil : @"the second's scheduling began first");
	}
	for (int middle = 0; middle < 2; middle++) {   // scheduled once what it waits for has come, before its work or in the middle of it
		if (!wanted())
			continue;
		id<MTLSharedEvent> event = [gDevice newSharedEvent];
		id<MTLCommandBuffer> cb = middle ? filling(b) : [gQueue commandBuffer];
		[cb encodeWaitForEvent:event value:1];
		id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
		[e fillBuffer:b range:NSMakeRange(0, 4096) value:9];
		[e endEncoding];
		__block double signalled = 0;
		dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 50 * NSEC_PER_MSEC), dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
			signalled = CACurrentMediaTime();
			event.signaledValue = 1;
		});
		const double before = CACurrentMediaTime();
		NSString *why = finish(cb);
		result(middle ? @"times: a wait for an event in the middle" : @"times: a wait for an event first", why ?: ordered(cb, before, CACurrentMediaTime()) ?:
		       cb.kernelEndTime >= signalled - 2e-6 ? nil : @"scheduled before the event it waits for");
	}
}

// ---- acceleration structures in heaps

enum { kRays = 1024 };
typedef struct { float at[3][3]; } Triangle;
typedef struct { float distance; uint32_t primitive, instance, hit; } Hit;

static float unit(void) { return (float)(rand() % 65536) / 65536; }

// Triangles across the z axis, each in a plane of its own: the nearest one a ray along z meets is the lowest that covers it
static id<MTLBuffer> triangles(int n, float from)
{
	id<MTLBuffer> b = shared(n * sizeof(Triangle));
	Triangle *t = b.contents;
	for (int i = 0; i < n; i++) {
		const float z = from + (float)((i * 7919) % n) / n, x = unit(), y = unit(), s = n > 8 ? 0.15f : 1.5f;
		const float at[3][3] = { { x - s, y - s, z }, { x + s, y - s / 2, z }, { x, y + s, z } };
		memcpy(t[i].at, at, sizeof at);
	}
	return b;
}

static float side(const float *a, const float *b, float x, float y) { return (b[0] - a[0]) * (y - a[1]) - (b[1] - a[1]) * (x - a[0]); }

// 1: x, y is in it, 0: outside, -1: too near an edge to tell
static int covers(const Triangle *t, float x, float y)
{
	int in = 1;
	for (int k = 0; k < 3; k++) {
		const float d = side(t->at[k], t->at[(k + 1) % 3], x, y);
		if (fabsf(d) < 1e-5f)
			return -1;
		in &= d > 0;
	}
	return in;
}

static MTLPrimitiveAccelerationStructureDescriptor *described(id<MTLBuffer> t)
{
	MTLAccelerationStructureTriangleGeometryDescriptor *g = [MTLAccelerationStructureTriangleGeometryDescriptor descriptor];
	g.vertexBuffer = t, g.vertexStride = 12, g.triangleCount = t.length / sizeof(Triangle);
	MTLPrimitiveAccelerationStructureDescriptor *d = [MTLPrimitiveAccelerationStructureDescriptor descriptor];
	d.geometryDescriptors = @[ g ];
	return d;
}

static void build(id<MTLCommandBuffer> cb, id<MTLAccelerationStructure> as, MTLAccelerationStructureDescriptor *d)
{
	id<MTLAccelerationStructureCommandEncoder> e = [cb accelerationStructureCommandEncoder];
	[e buildAccelerationStructure:as descriptor:d scratchBuffer:[gDevice newBufferWithLength:MAX([gDevice accelerationStructureSizesWithDescriptor:d].buildScratchBufferSize, 16ul)
	                                                                                 options:MTLResourceStorageModePrivate] scratchBufferOffset:0];
	[e endEncoding];
}

static NSString *const kTrace = @"#include <metal_raytracing>\nusing namespace raytracing;\n"
"struct Hit { float distance; uint primitive, instance, hit; };\n"
"kernel void k(%@ s [[buffer(0)]], device const packed_float2 *from [[buffer(1)]], device Hit *o [[buffer(2)]], uint i [[thread_position_in_grid]]) {\n"
"  ray r(float3(float2(from[i]), 0), float3(0, 0, 1), 0, 100);\n"
"  intersector<%@> x;\n"
"  auto h = x.intersect(r, s%@);\n"
"  o[i] = Hit{h.type == intersection_type::none ? 0 : h.distance, h.type == intersection_type::none ? 0 : h.primitive_id, %@, uint(h.type != intersection_type::none)};\n"
"}\n";

static id<MTLBuffer> rays(void)
{
	id<MTLBuffer> b = shared(8 * kRays);
	for (int i = 0; i < 2 * kRays; i++)
		((float *)b.contents)[i] = unit() * 1.4f - 0.2f;
	return b;
}

static NSString *trace(id<MTLCommandBuffer> cb, id<MTLAccelerationStructure> as, id<MTLHeap> heap, id<MTLBuffer> from, id<MTLBuffer> to, BOOL instances)
{
	static id<MTLComputePipelineState> made[2];
	NSString *why = nil;
	if (!made[instances])
		made[instances] = kernel(instances ? [NSString stringWithFormat:kTrace, @"instance_acceleration_structure", @"triangle_data, instancing", @", 0xff", @"h.type == intersection_type::none ? 0 : h.instance_id"]
		                                   : [NSString stringWithFormat:kTrace, @"primitive_acceleration_structure", @"triangle_data", @"", @"0"], &why);
	if (!made[instances])
		return why;
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	[e setComputePipelineState:made[instances]];
	if (heap)
		[e useHeap:heap];
	[e setAccelerationStructure:as atBufferIndex:0];
	[e setBuffer:from offset:0 atIndex:1];
	[e setBuffer:to offset:0 atIndex:2];
	[e dispatchThreads:MTLSizeMake(kRays, 1, 1) threadsPerThreadgroup:MTLSizeMake(32, 1, 1)];
	[e endEncoding];
	return nil;
}

// The hits, against the CPU's over every triangle of every instance (moved by shift[i] along z)
static NSString *hits(id<MTLBuffer> to, id<MTLBuffer> from, NSArray<id<MTLBuffer>> *scene, const float *shift)
{
	const Hit *h = to.contents;
	int met = 0;
	for (int r = 0; r < kRays; r++) {
		const float x = ((float *)from.contents)[2 * r], y = ((float *)from.contents)[2 * r + 1];
		Hit want = { 0 };
		BOOL unsure = NO;
		for (int s = 0; s < (int)scene.count; s++)
			for (int i = 0; i < (int)(scene[s].length / sizeof(Triangle)); i++) {
				const Triangle *t = (const Triangle *)scene[s].contents + i;
				const int c = covers(t, x, y);
				unsure |= c < 0;
				const float z = t->at[0][2] + shift[s];
				if (c > 0 && (!want.hit || z < want.distance))
					want = (Hit){ z, i, s, 1 };
			}
		if (unsure)
			continue;
		met += want.hit;
		if (h[r].hit != want.hit || fabsf(h[r].distance - want.distance) > 2e-5f || h[r].primitive != want.primitive || h[r].instance != want.instance)
			return [NSString stringWithFormat:@"ray %d: hit %u at %g, triangle %u, instance %u, not %u at %g, %u, %u", r, h[r].hit, h[r].distance, h[r].primitive, h[r].instance,
			                                  want.hit, want.distance, want.primitive, want.instance];
	}
	return met > kRays / 8 && met < kRays ? nil : [NSString stringWithFormat:@"the scene is no test: %d of %d rays hit", met, kRays];
}

static id<MTLHeap> heapOf(MTLHeapType type, MTLStorageMode storage, NSUInteger size)
{
	MTLHeapDescriptor *d = [MTLHeapDescriptor new];
	d.type = type, d.storageMode = storage, d.size = size;
	return [gDevice newHeapWithDescriptor:d];
}

static const float kNoShift[2];

static void structures(void)
{
	for (int private = 0; private < 2; private++)
		for (int placed = 0; placed < 2; placed++) {
			const MTLStorageMode storage = private ? MTLStorageModePrivate : MTLStorageModeShared;
			const MTLHeapType type = placed ? MTLHeapTypePlacement : MTLHeapTypeAutomatic;
			NSString *kind = [NSString stringWithFormat:@"%s %s heap", private ? "private" : "shared", placed ? "placement" : "automatic"];
			for (int big = 0; big < 2; big++) {
				if (!wanted())
					continue;
				srand(10 + big);
				id<MTLBuffer> t = triangles(big ? 1500 : 2, 1), from = rays(), to = shared(sizeof(Hit) * kRays);
				MTLPrimitiveAccelerationStructureDescriptor *d = described(t);
				const NSUInteger size = [gDevice accelerationStructureSizesWithDescriptor:d].accelerationStructureSize;
				const MTLSizeAndAlign needs = [gDevice heapAccelerationStructureSizeAndAlignWithSize:size];
				id<MTLHeap> heap = heapOf(type, storage, 8 << 20);
				id<MTLAccelerationStructure> as = placed ? [heap newAccelerationStructureWithSize:size offset:3 * needs.align] : [heap newAccelerationStructureWithDescriptor:d];
				NSString *why = !as ? @"no structure" : as.size < size || needs.size < size || needs.size % needs.align ? @"too small"
				              : as.heap != heap || (placed && as.heapOffset != 3 * needs.align) ? @"its heap or offset"
				              : heap.usedSize < as.size ? @"the heap's used size" : nil;
				if (!why) {
					id<MTLCommandBuffer> cb = [gQueue commandBuffer];
					build(cb, as, d);
					why = trace(cb, as, heap, from, to, NO) ?: finish(cb) ?: hits(to, from, @[ t ], kNoShift);
				}
				result([NSString stringWithFormat:@"%@: a structure of %d triangles", kind, big ? 1500 : 2], why);
			}
			if (wanted()) {   // two of them and the instances' in one heap, which the app lets go of
				srand(20);
				id<MTLBuffer> a = triangles(300, 1), b = triangles(200, 1), from = rays(), to = shared(sizeof(Hit) * kRays);
				id<MTLHeap> heap = heapOf(type, storage, 8 << 20);
				id<MTLBuffer> list = shared(2 * sizeof(MTLAccelerationStructureInstanceDescriptor));
				const float shift[2] = { 0.5f + 1 / 1200.f, 0 };   // (no plane of the one in a plane of the other)
				for (uint32_t i = 0; i < 2; i++) {
					MTLAccelerationStructureInstanceDescriptor *one = (MTLAccelerationStructureInstanceDescriptor *)list.contents + i;
					*one = (MTLAccelerationStructureInstanceDescriptor){ .options = MTLAccelerationStructureInstanceOptionOpaque, .mask = 0xff, .accelerationStructureIndex = i };
					for (int k = 0; k < 3; k++)
						one->transformationMatrix.columns[k].elements[k] = 1;
					one->transformationMatrix.columns[3].elements[2] = shift[i];
				}
				MTLInstanceAccelerationStructureDescriptor *all = [MTLInstanceAccelerationStructureDescriptor descriptor];
				all.instanceDescriptorBuffer = list, all.instanceCount = 2;
				NSArray *of = @[ described(a), described(b), all ];
				NSMutableArray *made = [NSMutableArray array];
				NSUInteger at = 0;
				for (MTLAccelerationStructureDescriptor *d in of) {
					const MTLSizeAndAlign needs = [gDevice heapAccelerationStructureSizeAndAlignWithDescriptor:d];
					id<MTLAccelerationStructure> as = placed ? [heap newAccelerationStructureWithDescriptor:d offset:at] : [heap newAccelerationStructureWithDescriptor:d];
					if (as)
						[made addObject:as];
					at += needs.size;
				}
				NSString *why = made.count < 3 ? @"no structure" : nil;
				heap = nil;
				if (!why) {
					all.instancedAccelerationStructures = @[ made[0], made[1] ];
					id<MTLCommandBuffer> cb = [gQueue commandBuffer];
					for (int i = 0; i < 3; i++)
						build(cb, made[i], of[i]);
					why = trace(cb, made[2], nil, from, to, YES) ?: finish(cb) ?: hits(to, from, @[ a, b ], shift);
				}
				result([kind stringByAppendingString:@": instances of two structures"], why);
			}
			if (wanted()) {   // the memory given back and taken again: the first is traced before the second is built over it
				srand(30);
				id<MTLBuffer> a = triangles(400, 1), b = triangles(400, 2), from = rays(), one = shared(sizeof(Hit) * kRays), two = shared(sizeof(Hit) * kRays);
				MTLPrimitiveAccelerationStructureDescriptor *da = described(a), *db = described(b);
				const MTLSizeAndAlign needs = [gDevice heapAccelerationStructureSizeAndAlignWithDescriptor:da];
				id<MTLHeap> heap = heapOf(type, storage, needs.size);
				id<MTLAccelerationStructure> first = placed ? [heap newAccelerationStructureWithDescriptor:da offset:0] : [heap newAccelerationStructureWithDescriptor:da];
				NSString *why = !first ? @"no structure" : !placed && [heap maxAvailableSizeWithAlignment:needs.align] < needs.size && [heap newAccelerationStructureWithDescriptor:db] ? @"a second one in a full heap" : nil;
				if (!why) {
					id<MTLCommandBuffer> cb = [gQueue commandBuffer];
					build(cb, first, da);
					why = trace(cb, first, heap, from, one, NO);
					[first makeAliasable];
					id<MTLAccelerationStructure> second = placed ? [heap newAccelerationStructureWithDescriptor:db offset:0] : [heap newAccelerationStructureWithDescriptor:db];
					if (!why && (!first.isAliasable || !second || second.gpuResourceID._impl != first.gpuResourceID._impl))
						why = @"the memory was not given to the second";
					if (!why) {
						build(cb, second, db);
						why = trace(cb, second, heap, from, two, NO) ?: finish(cb) ?: hits(one, from, @[ a ], kNoShift) ?: hits(two, from, @[ b ], kNoShift);
					}
				}
				result([kind stringByAppendingString:@": one after another in the same memory"], why);
			}
			if (wanted()) {
				id<MTLHeap> heap = heapOf(type, storage, 1 << 20);
				NSString *why = !(placed ? [heap newAccelerationStructureWithSize:4096 offset:0] : [heap newAccelerationStructureWithSize:4096]) ? @"none of 4096 bytes either"
				              : (placed ? [heap newAccelerationStructureWithSize:4096 offset:1 << 20] : [heap newAccelerationStructureWithSize:2 << 20])   ? @"one past the heap's end"
				              : (placed ? [heap newAccelerationStructureWithSize:4096] : [heap newAccelerationStructureWithSize:4096 offset:0])            ? @"one of the other heap type's"
				                                                                                                                                            : nil;
				result([kind stringByAppendingString:@": nil where there is no room or no such place"], why);
			}
		}
}

// ---- textures read and written

typedef struct { MTLPixelFormat format; const char *name; char kind; int channels, bits; } Format;   // kind: n unorm, f float, u, i
static const Format kFormats[] = {
	{ MTLPixelFormatR32Float, "R32Float", 'f', 1, 32 }, { MTLPixelFormatR32Uint, "R32Uint", 'u', 1, 32 }, { MTLPixelFormatR32Sint, "R32Sint", 'i', 1, 32 },   // (tier 1)
	{ MTLPixelFormatRGBA32Float, "RGBA32Float", 'f', 4, 32 }, { MTLPixelFormatRGBA32Uint, "RGBA32Uint", 'u', 4, 32 }, { MTLPixelFormatRGBA32Sint, "RGBA32Sint", 'i', 4, 32 },
	{ MTLPixelFormatRGBA16Float, "RGBA16Float", 'f', 4, 16 }, { MTLPixelFormatRGBA16Uint, "RGBA16Uint", 'u', 4, 16 }, { MTLPixelFormatRGBA16Sint, "RGBA16Sint", 'i', 4, 16 },
	{ MTLPixelFormatRGBA8Unorm, "RGBA8Unorm", 'n', 4, 8 }, { MTLPixelFormatRGBA8Uint, "RGBA8Uint", 'u', 4, 8 }, { MTLPixelFormatRGBA8Sint, "RGBA8Sint", 'i', 4, 8 },
	{ MTLPixelFormatR16Float, "R16Float", 'f', 1, 16 }, { MTLPixelFormatR16Uint, "R16Uint", 'u', 1, 16 }, { MTLPixelFormatR16Sint, "R16Sint", 'i', 1, 16 },
	{ MTLPixelFormatR8Unorm, "R8Unorm", 'n', 1, 8 }, { MTLPixelFormatR8Uint, "R8Uint", 'u', 1, 8 }, { MTLPixelFormatR8Sint, "R8Sint", 'i', 1, 8 } };
enum { kFormatCount = sizeof kFormats / sizeof kFormats[0], kSide = 16 };

// Value n of a texture before (0 to 120, signed ones less 60), and what `step` in the shader makes of it, a value every format holds
static double before(const Format *f, int n) { const int v = (n * 37 + n / 7) % 121; return f->kind == 'i' ? v - 60 : f->kind == 'f' ? v / 8.0 : v; }
static double after(const Format *f, double v) { return f->kind == 'n' ? 255 - v : f->kind == 'f' ? v * 2 + 0.5 : f->kind == 'i' ? 5 - v : v + 100; }
static NSString *step(const Format *f) { return f->kind == 'n' ? @"1 - v" : f->kind == 'f' ? @"v * 2 + 0.5" : f->kind == 'i' ? @"5 - v" : @"v + 100"; }
static NSString *typeOf(const Format *f) { return f->kind == 'u' ? @"uint" : f->kind == 'i' ? @"int" : @"float"; }

static uint16_t half(double v)   // (exact ones, 0 or 2^-3 and up)
{
	int e;
	if (!v)
		return 0;
	const double m = frexp(v, &e);
	return (uint16_t)((e + 14) << 10 | (int)(m * 2048 - 1024));
}
static void put(const Format *f, void *at, int n, double v)
{
	uint8_t *p = (uint8_t *)at + n * f->bits / 8;
	const int32_t i = (int32_t)v;
	const float s = (float)v;
	const uint16_t h = half(f->kind == 'f' ? v : 0);
	memcpy(p, f->kind != 'f' ? (const void *)&i : f->bits == 32 ? (const void *)&s : &h, f->bits / 8);
}

typedef struct { MTLTextureType type; const char *name, *at; int width, height, slices; } Shape;   // slices: a 3D one's depth, else layers or a cube's faces
static const Shape kShapes[] = { { MTLTextureType2D, "texture2d", "g.xy", kSide, kSide, 1 }, { MTLTextureType1D, "texture1d", "g.x", kSide, 1, 1 },
	{ MTLTextureType1DArray, "texture1d_array", "g.x, g.z", kSide, 1, 3 }, { MTLTextureType2DArray, "texture2d_array", "g.xy, g.z", kSide, kSide, 3 },
	{ MTLTextureType3D, "texture3d", "g", kSide, kSide, 3 }, { MTLTextureTypeCube, "texturecube", "g.xy, g.z", kSide, kSide, 6 },
	{ MTLTextureTypeCubeArray, "texturecube_array", "g.xy, g.z % 6, g.z / 6", kSide, kSide, 12 } };

static NSUInteger rowOf(const Format *f, const Shape *s) { return (NSUInteger)(s->width * f->channels * f->bits / 8); }

static id<MTLTexture> filled(const Format *f, const Shape *s, MTLStorageMode storage)
{
	MTLTextureDescriptor *d = [MTLTextureDescriptor new];
	d.textureType = s->type, d.pixelFormat = f->format, d.width = s->width, d.height = s->height, d.storageMode = storage;
	d.usage = MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite;
	if (s->type == MTLTextureType3D)
		d.depth = s->slices;
	else if (s->type == MTLTextureTypeCubeArray)
		d.arrayLength = s->slices / 6;
	else if (s->type != MTLTextureTypeCube)
		d.arrayLength = s->slices;
	id<MTLTexture> t = [gDevice newTextureWithDescriptor:d];
	const NSUInteger row = rowOf(f, s), image = row * s->height;
	id<MTLBuffer> bytes = shared(MAX(image * s->slices, 4096ul));
	for (int n = 0; n < s->width * s->height * s->slices * f->channels; n++)
		put(f, bytes.contents, n, before(f, n));
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
	const BOOL deep = s->type == MTLTextureType3D;
	for (int z = 0; t && z < (deep ? 1 : s->slices); z++)
		[e copyFromBuffer:bytes sourceOffset:z * image sourceBytesPerRow:row sourceBytesPerImage:image sourceSize:MTLSizeMake(s->width, s->height, deep ? s->slices : 1)
		        toTexture:t destinationSlice:z destinationLevel:0 destinationOrigin:MTLOriginMake(0, 0, 0)];
	[e endEncoding];
	return finish(cb) ? nil : t;
}

// The texture's bytes and, unless nil, what the shader read back: `steps` steps on from what was there
static NSString *stepped(const Format *f, const Shape *s, id<MTLTexture> t, id<MTLBuffer> seen, int steps)
{
	const NSUInteger row = rowOf(f, s), image = row * s->height;
	id<MTLBuffer> bytes = shared(MAX(image * s->slices, 4096ul));
	NSMutableData *want = [NSMutableData dataWithLength:image * s->slices];
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
	const BOOL deep = s->type == MTLTextureType3D;
	for (int z = 0; z < (deep ? 1 : s->slices); z++)
		[e copyFromTexture:t sourceSlice:z sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(s->width, s->height, deep ? s->slices : 1)
		          toBuffer:bytes destinationOffset:z * image destinationBytesPerRow:row destinationBytesPerImage:image];
	[e endEncoding];
	NSString *why = finish(cb);
	const int texels = s->width * s->height * s->slices;
	for (int n = 0; n < texels * 4 && !why; n++) {
		const int channel = n % 4;
		double v = channel == 3 ? 1 : 0;   // what a format without the channel reads as
		if (channel < f->channels) {
			const int at = n / 4 * f->channels + channel;
			v = before(f, at);
			for (int i = 0; i < steps; i++)
				v = after(f, v);
			put(f, want.mutableBytes, at, v);
			v /= f->kind == 'n' ? 255 : 1;
		}
		const void *p = (const uint32_t *)seen.contents + n;
		const double got = !seen ? v : f->kind == 'u' ? *(const uint32_t *)p : f->kind == 'i' ? *(const int32_t *)p : *(const float *)p;
		if (fabs(got - v) > (f->kind == 'n' ? 1e-6 : 0))
			why = [NSString stringWithFormat:@"texel %d, channel %d read back as %g, not %g", n / 4, channel, got, v];
	}
	const uint8_t *a = bytes.contents, *b = want.bytes;
	for (NSUInteger i = 0; i < want.length && !why; i++)
		if (a[i] != b[i])
			why = [NSString stringWithFormat:@"byte %lu of the texture %u, not %u", i, a[i], b[i]];
	return why;
}

static NSString *changed(const Format *f, const Shape *s, MTLStorageMode storage, int dispatches, BOOL argument)
{
	NSString *why = nil, *type = typeOf(f), *body = [NSString stringWithFormat:@"%@4 v = t.read(%s); t.write(%@4(%@), %s); t.fence(); o[g.x + %du * (g.y + %du * g.z)] = t.read(%s);",
	                                                                           type, s->at, type, step(f), s->at, s->width, s->height, s->at];
	NSString *source = argument ? [NSString stringWithFormat:@"struct A { array<%s<%@, access::read_write>, 2> t; };\nkernel void k(device A &a [[buffer(1)]], device %@4 *o [[buffer(0)]],"
	                                                          " uint3 g [[thread_position_in_grid]]) { %s<%@, access::read_write> t = a.t[1]; %@ }", s->name, type, type, s->name, type, body]
	                            : [NSString stringWithFormat:@"kernel void k(%s<%@, access::read_write> t [[texture(0)]], device %@4 *o [[buffer(0)]], uint3 g [[thread_position_in_grid]]) { %@ }",
	                                                         s->name, type, type, body];
	id<MTLComputePipelineState> p = kernel(source, &why);
	id<MTLTexture> t = p ? filled(f, s, storage) : nil;
	if (!t)
		return why ?: @"no texture";
	id<MTLBuffer> seen = shared((NSUInteger)(16 * s->width * s->height * s->slices)), handles = shared(4096);
	((MTLResourceID *)handles.contents)[0] = ((MTLResourceID *)handles.contents)[1] = t.gpuResourceID;
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	[e setComputePipelineState:p];
	if (argument)
		[e setBuffer:handles offset:0 atIndex:1], [e useResource:t usage:MTLResourceUsageRead | MTLResourceUsageWrite];
	else
		[e setTexture:t atIndex:0];
	[e setBuffer:seen offset:0 atIndex:0];
	for (int i = 0; i < dispatches; i++)
		[e dispatchThreads:MTLSizeMake(s->width, s->height, s->slices) threadsPerThreadgroup:MTLSizeMake(8, s->height > 1 ? 4 : 1, 1)];
	[e endEncoding];
	return finish(cb) ?: stepped(f, s, t, seen, dispatches);
}

// A fragment function that does the same at its pixel, into a target of its own
static NSString *drawn(const Format *f)
{
	NSString *why = nil, *type = typeOf(f);
	id<MTLLibrary> l = library([NSString stringWithFormat:@"vertex float4 v(uint i [[vertex_id]]) { return float4(i == 1 ? 3 : -1, i == 2 ? 3 : -1, 0, 1); }\n"
		"fragment float4 f(float4 at [[position]], texture2d<%@, access::read_write> t [[texture(0)]], device %@4 *o [[buffer(0)]]) {\n"
		"  uint2 g = uint2(at.xy); %@4 v = t.read(g); t.write(%@4(%@), g); t.fence(); o[g.x + %du * g.y] = t.read(g); return 1; }", type, type, type, type, step(f), kSide], &why);
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [l newFunctionWithName:@"v"], d.fragmentFunction = [l newFunctionWithName:@"f"];
	d.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
	NSError *error = nil;
	id<MTLRenderPipelineState> p = l ? [gDevice newRenderPipelineStateWithDescriptor:d error:&error] : nil;
	id<MTLTexture> t = p ? filled(f, &kShapes[0], MTLStorageModePrivate) : nil;
	if (!t)
		return why ?: error.localizedDescription ?: @"no texture";
	MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:kSide height:kSide mipmapped:NO];
	td.usage = MTLTextureUsageRenderTarget, td.storageMode = MTLStorageModePrivate;
	MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor new];
	pass.colorAttachments[0].texture = [gDevice newTextureWithDescriptor:td];
	pass.colorAttachments[0].loadAction = MTLLoadActionClear, pass.colorAttachments[0].storeAction = MTLStoreActionStore;
	id<MTLBuffer> seen = shared(16 * kSide * kSide);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass];
	[e setRenderPipelineState:p];
	[e setFragmentTexture:t atIndex:0];
	[e setFragmentBuffer:seen offset:0 atIndex:0];
	[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
	[e endEncoding];
	return finish(cb) ?: stepped(f, &kShapes[0], t, seen, 1);
}

static void textures(void)
{
	if (wanted())
		result(@"read-write textures: tier 2, asked both ways", gDevice.readWriteTextureSupport == MTLReadWriteTextureTier2 && [gDevice supportsFeatureSet:MTLFeatureSet_macOS_ReadWriteTextureTier2]
		       ? nil : [NSString stringWithFormat:@"tier %lu, feature set %d", (unsigned long)gDevice.readWriteTextureSupport, [gDevice supportsFeatureSet:MTLFeatureSet_macOS_ReadWriteTextureTier2]]);
	for (int i = 0; i < kFormatCount; i++)
		if (wanted())
			result([NSString stringWithFormat:@"%s read and written", kFormats[i].name], changed(&kFormats[i], &kShapes[0], i & 1 ? MTLStorageModePrivate : MTLStorageModeManaged, 1, NO));
	static const int some[] = { 9, 6, 1 };   // RGBA8Unorm, RGBA16Float, R32Uint
	for (int k = 1; k < (int)(sizeof kShapes / sizeof kShapes[0]); k++)
		for (int i = 0; i < 3; i++)
			if (wanted())
				result([NSString stringWithFormat:@"%s, %s", kShapes[k].name, kFormats[some[i]].name], changed(&kFormats[some[i]], &kShapes[k], MTLStorageModePrivate, 1, NO));
	for (int i = 0; i < 3; i++)
		if (wanted())
			result([NSString stringWithFormat:@"%s, three dispatches", kFormats[some[i]].name], changed(&kFormats[some[i]], &kShapes[0], MTLStorageModePrivate, 3, NO));
	for (int i = 0; i < 3; i++)
		if (wanted())
			result([NSString stringWithFormat:@"%s, in an argument buffer", kFormats[some[i]].name], changed(&kFormats[some[i]], &kShapes[0], MTLStorageModePrivate, 1, YES));
	for (int i = 3; i < kFormatCount; i++)
		if (wanted())
			result([NSString stringWithFormat:@"%s, in a fragment function", kFormats[i].name], drawn(&kFormats[i]));
}

// ---- the extended-range formats' bytes: every code comes back, with the padding bits 0 as documented, and reads as (code - 384) / 510

static void extended(void)
{
	static const struct { MTLPixelFormat format; const char *name; BOOL wide, srgb; } kinds[] = { { MTLPixelFormatBGRA10_XR, "BGRA10_XR", YES, NO },
		{ MTLPixelFormatBGRA10_XR_sRGB, "BGRA10_XR_sRGB", YES, YES }, { MTLPixelFormatBGR10_XR, "BGR10_XR", NO, NO }, { MTLPixelFormatBGR10_XR_sRGB, "BGR10_XR_sRGB", NO, YES } };
	for (int n = 0; n < 4; n++) {
		if (!wanted())
			continue;
		enum { kWide = 64, kTexels = 1024 };
		MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:kinds[n].format width:kWide height:kTexels / kWide mipmapped:NO];
		d.storageMode = MTLStorageModeManaged;
		id<MTLTexture> t = [gDevice newTextureWithDescriptor:d];
		const int size = kinds[n].wide ? 8 : 4;
		uint64_t in[kTexels] = { 0 }, out[kTexels] = { 0 };
		for (uint64_t c = 0; c < kTexels; c++) {
			const uint64_t blue = c, green = (c * 5 + 1) & 1023, red = 1023 - c;
			const uint64_t v = kinds[n].wide ? blue << 6 | green << 22 | red << 38 | 894ull << 54 : blue | green << 10 | red << 20;
			memcpy((uint8_t *)in + c * size, &v, size);
		}
		[t replaceRegion:MTLRegionMake2D(0, 0, kWide, kTexels / kWide) mipmapLevel:0 withBytes:in bytesPerRow:kWide * size];
		memset(out, 0xff, sizeof out);
		[t getBytes:out bytesPerRow:kWide * size fromRegion:MTLRegionMake2D(0, 0, kWide, kTexels / kWide) mipmapLevel:0];
		NSString *why = !t ? @"no texture" : memcmp(in, out, kTexels * size) ? @"other bytes came back" : nil;
		id<MTLComputePipelineState> p = why ? nil : kernel(@"kernel void k(texture2d<float> t [[texture(0)]], device float4 *o [[buffer(0)]], uint2 g [[thread_position_in_grid]]) { o[g.x + 64 * g.y] = t.read(g); }", &why);
		if (p) {
			id<MTLBuffer> o = shared(16 * kTexels);
			id<MTLCommandBuffer> cb = [gQueue commandBuffer];
			id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
			[e setComputePipelineState:p];
			[e setTexture:t atIndex:0];
			[e setBuffer:o offset:0 atIndex:0];
			[e dispatchThreads:MTLSizeMake(kWide, kTexels / kWide, 1) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
			[e endEncoding];
			why = finish(cb);
			for (int c = 0; c < kTexels * 4 && !why; c++) {
				const int x = c / 4, code = c % 4 == 0 ? 1023 - x : c % 4 == 1 ? (x * 5 + 1) & 1023 : x;
				const double v = (code - 384) / 510.0, a = fabs(v), linear = a <= 0.04045 ? a / 12.92 : pow((a + 0.055) / 1.055, 2.4);
				const double want = c % 4 == 3 ? 1 : kinds[n].srgb ? copysign(linear, v) : v, got = ((float *)o.contents)[c];
				if (fabs(got - want) > 0.001)   // (halves: 2^-11 of a value under 2)
					why = [NSString stringWithFormat:@"texel %d, channel %d reads as %g, not %g", x, c % 4, got, want];
			}
		}
		result([NSString stringWithFormat:@"%s: 1024 codes there, back and read", kinds[n].name], why);
	}
}

int main(int argc, const char **argv)
{
	@autoreleasepool {
		if (argc > 2)
			gFrom = atoi(argv[1]), gTo = atoi(argv[2]);
		alarm(60);
		gDevice = MTLCreateSystemDefaultDevice();
		gQueue = [gDevice newCommandQueue];
		if (!gQueue)
			return printf("no Metal device\n"), 1;
		printf("%s\n", gDevice.name.UTF8String);
		setvbuf(stdout, NULL, _IOLBF, 0);
		times();
		structures();
		textures();
		extended();
		printf("%d of %d cases wrong\n", gWrong, gRun);
	}
	return gWrong || !gRun;
}
