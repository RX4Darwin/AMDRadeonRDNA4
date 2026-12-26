// Intersection function tables: rays through triangles and boxes whose hits are up to functions the table has for them, picked by a
// geometry's and an instance's offset, with payloads, buffers and a visible function table of their own; from kernels, from a fragment
// function, and with the table in an argument buffer. Each ray against every primitive on the CPU. Offscreen.
//   clang++ -std=c++17 -arch x86_64 -arch arm64 -mmacosx-version-min=14.0 -fobjc-arc -w -framework Metal -framework Foundation -framework CoreGraphics
//       test/intersection-function-probe.mm -o intersection-function-probe
#import <Metal/Metal.h>
#include <simd/simd.h>
#include <vector>

static NSString *const kSource = @R"(
#include <metal_stdlib>
#include <metal_raytracing>
using namespace metal; using namespace metal::raytracing;
struct Ray { packed_float3 o; float tmin; packed_float3 d; float tmax; };
struct Hit { uint type, prim, geom, inst; float dist, seen; };
struct Box { packed_float3 lo, hi; };
struct Pay { float limit, seen; };
struct BR { bool accept [[accept_intersection]]; float distance [[distance]]; };
struct BS { bool accept [[accept_intersection]]; bool more [[continue_search]]; float distance [[distance]]; };
struct TS { bool accept [[accept_intersection]]; bool more [[continue_search]]; };
[[visible]] float half_(float x) { return x * 0.5; }
[[visible]] float twice(float x) { return x * 2; }
static bool side(Box b, float3 o, float3 d, float mn, float mx, thread float &t) {
	float3 x = (float3(b.lo) - o) / d, y = (float3(b.hi) - o) / d, n = min(x, y), f = max(x, y);
	t = max(max3(n.x, n.y, n.z), mn); return t <= min3(f.x, f.y, f.z) && t <= mx;
}
#define FUNCTIONS(P, ...) \
[[intersection(triangle, __VA_ARGS__)]] bool P##even(uint p [[primitive_id]], ray_data Pay &pay [[payload]]) { pay.seen = 1; return p % 2 == 0; } \
[[intersection(triangle, __VA_ARGS__)]] bool P##left(float2 uv [[barycentric_coord]], float t [[distance]], float mn [[min_distance]], ray_data Pay &pay [[payload]]) { pay.seen = 1; return uv.x < pay.limit && t >= mn; } \
[[intersection(triangle, __VA_ARGS__)]] bool P##data(uint p [[primitive_id]], const device float *pd [[primitive_data]], uint g [[geometry_id]], ray_data Pay &pay [[payload]]) { pay.seen = 1; return pd && g == 1 && *pd == 10 * p + 1 && p % 3 == 0; } \
[[intersection(triangle, __VA_ARGS__)]] TS P##stop() { return {true, false}; } \
[[intersection(bounding_box, __VA_ARGS__)]] BR P##near(float3 o [[origin]], float3 d [[direction]], float mn [[min_distance]], float mx [[max_distance]], uint p [[primitive_id]], uint g [[geometry_id]], bool op [[opaque]], device const Box *boxes [[buffer(0)]], ray_data Pay &pay [[payload]]) { \
	BR r; pay.seen = 1; r.accept = op == (g == 0) && p % 3 && side(boxes[32 * g + p], o, d, mn, mx, r.distance); return r; } \
[[intersection(bounding_box, __VA_ARGS__)]] BR P##later(float3 o [[origin]], float3 d [[direction]], float mn [[min_distance]], float mx [[max_distance]], uint p [[primitive_id]], uint g [[geometry_id]], uint go [[geometry_intersection_function_table_offset]], device const Box *boxes [[buffer(0)]], constant float *by [[buffer(7)]], visible_function_table<float(float)> t [[buffer(2)]]) { \
	BR r; r.accept = side(boxes[32 * g + p], o, d, mn, mx, r.distance) && go == g + 2; r.distance += t[p % 2](by[1]); r.accept = r.accept && r.distance <= mx; return r; } \
[[intersection(bounding_box, __VA_ARGS__)]] BS P##boxstop(float3 o [[origin]], float3 d [[direction]], float mn [[min_distance]], float mx [[max_distance]], uint p [[primitive_id]], uint g [[geometry_id]], device const Box *boxes [[buffer(0)]]) { \
	BS r; r.accept = side(boxes[32 * g + p], o, d, mn, mx, r.distance); r.more = !r.accept; return r; }
FUNCTIONS(p_, triangle_data)
FUNCTIONS(i_, triangle_data, instancing, world_space_data)
[[intersection(triangle, triangle_data, instancing, world_space_data)]] bool i_world(float3 o [[origin]], float3 d [[direction]], float3 wo [[world_space_origin]], float3 wd [[world_space_direction]], float4x3 m [[object_to_world_transform]], float4x3 n [[world_to_object_transform]], uint i [[instance_id]], uint u [[user_instance_id]], uint io [[instance_intersection_function_table_offset]], uint p [[primitive_id]], ray_data Pay &pay [[payload]]) {
	pay.seen = 1; return distance(m * float4(o, 1), wo) < 1e-2 && distance(m * float4(d, 0), wd) < 1e-2 && distance(n * float4(wo, 1), o) < 1e-2 && u == 100 + i && io == 4 * (i % 3) && p % 2 == 1; }
typedef intersection_function_table<triangle_data> PTable;
typedef intersection_function_table<triangle_data, instancing, world_space_data> ITable;
template <typename R> static Hit from(R r, Pay pay) { Hit h = {}; h.type = uint(r.type); h.seen = pay.seen; if (h.type) { h.prim = r.primitive_id; h.geom = r.geometry_id; h.dist = r.distance; } return h; }
static Hit askP(device const Ray &r, primitive_acceleration_structure as, PTable t, uint any) {
	intersector<triangle_data> i; i.accept_any_intersection(any); Pay pay = {0.5, 0}; auto h = i.intersect(ray(r.o, r.d, r.tmin, r.tmax), as, t, pay); return from(h, pay); }
static Hit askI(device const Ray &r, instance_acceleration_structure as, ITable t, uint any) {
	intersector<triangle_data, instancing, world_space_data> i; i.accept_any_intersection(any); Pay pay = {0.5, 0}; auto h = i.intersect(ray(r.o, r.d, r.tmin, r.tmax), as, 0xff, t, pay); Hit o = from(h, pay); if (o.type) o.inst = h.instance_id; return o; }
kernel void prim(device const Ray *rays [[buffer(0)]], constant uint &any [[buffer(1)]], device Hit *out [[buffer(2)]], primitive_acceleration_structure as [[buffer(3)]], PTable t [[buffer(4)]], uint g [[thread_position_in_grid]]) { out[g] = askP(rays[g], as, t, any); }
kernel void inst(device const Ray *rays [[buffer(0)]], constant uint &any [[buffer(1)]], device Hit *out [[buffer(2)]], instance_acceleration_structure as [[buffer(3)]], ITable t [[buffer(4)]], uint g [[thread_position_in_grid]]) { out[g] = askI(rays[g], as, t, any); }
struct Args { instance_acceleration_structure as; ITable t; device Hit *out; };
kernel void args(device const Ray *rays [[buffer(0)]], constant uint &any [[buffer(1)]], constant Args &a [[buffer(5)]], uint g [[thread_position_in_grid]]) { a.out[g] = askI(rays[g], a.as, a.t, any); }
struct Funs { visible_function_table<float(float)> t, no; };
kernel void size(device uint *out [[buffer(2)]], PTable t [[buffer(4)]], constant Funs &f [[buffer(5)]], primitive_acceleration_structure as [[buffer(3)]], instance_acceleration_structure noas [[buffer(6)]], PTable no [[buffer(7)]]) {
	out[4] = is_null_intersection_function_table(t) | is_null_intersection_function_table(no) << 1 | is_null_visible_function_table(f.t) << 2 | is_null_visible_function_table(f.no) << 3 | is_null_primitive_acceleration_structure(as) << 4 | is_null_instance_acceleration_structure(noas) << 5;
	t.set_buffer(out, 12); out[5] = t.get_buffer<device uint *>(12)[4]; out[3] = as_type<uint>(f.t[1](4.0)); out[0] = t.size(); out[1] = as_type<uint>(t.get_buffer<constant float *>(7)[1]); out[2] = as_type<uint>(t.get_visible_function_table<float(float)>(2)[1](3.0)); }
struct V { float4 at [[position]]; };
vertex V all(uint i [[vertex_id]]) { return {float4(i == 1 ? 3 : -1, i == 2 ? 3 : -1, 0, 1)}; }
fragment void frag(V v [[stage_in]], device const Ray *rays [[buffer(0)]], constant uint &any [[buffer(1)]], device Hit *out [[buffer(2)]], instance_acceleration_structure as [[buffer(3)]], ITable t [[buffer(4)]]) {
	uint g = uint(v.at.y) * 64 + uint(v.at.x); out[g] = askI(rays[g], as, t, any); }
// a fragment function that calls through a visible function table
fragment float4 calls(V v [[stage_in]], visible_function_table<float(float)> t [[buffer(6)]]) { return float4(t[uint(v.at.x) % 2](v.at.y)); }
)";

typedef struct { float o[3], tmin, d[3], tmax; } Ray;
typedef struct { uint32_t type, prim, geom, inst; float dist, seen; } Hit;
struct Prim { simd_float3 a, b, c; uint32_t id, geom; bool box, opaque; };

static double rnd(double lo, double hi) { return lo + (hi - lo) * drand48(); }
static simd_float3 point(double r) { return simd_make_float3(rnd(-r, r), rnd(-r, r), rnd(-r, r)); }
static id<MTLDevice> dev;
static id<MTLCommandQueue> queue;

enum Fn { kNone, kEven, kLeft, kData, kStop, kNear, kLater, kBoxStop, kWorld, kOpaque };
static NSString *const kNames[] = { @"", @"even", @"left", @"data", @"stop", @"near", @"later", @"boxstop", @"world" };
static const float kBy = 0.02f;

// What function `fn` says of a hit of `p`: whether it is one, and a box's distance
static bool says(Fn fn, const Prim &p, double u, double *t, double tmax)
{
	switch (fn) {
	case kEven: return p.id % 2 == 0;
	case kLeft: return u < 0.5;
	case kData: return p.geom == 1 && p.id % 3 == 0;
	case kStop: case kBoxStop: case kOpaque: return true;
	case kNone: return !p.box;   // (what Apple's GPUs do without a function)
	case kNear: return p.id % 3 != 0;
	case kLater: *t += kBy * (p.id % 2 ? 2 : 0.5); return *t <= tmax;
	case kWorld: return p.id % 2 == 1;
	default: return false;
	}
}

static Hit reference(const Ray &r, const std::vector<Prim> *blas, const std::vector<simd_float4x4> *instances, const Fn *table, bool *close)
{
	Hit best = {};
	double nearest = r.tmax, second = INFINITY;
	for (size_t i = 0; i < (instances ? instances->size() : 1); i++) {
		const simd_float4x4 m = instances ? simd_inverse((*instances)[i]) : matrix_identity_float4x4;
		const simd_double3 o = simd_double(simd_mul(m, simd_make_float4(r.o[0], r.o[1], r.o[2], 1)).xyz), d = simd_double(simd_mul(m, simd_make_float4(r.d[0], r.d[1], r.d[2], 0)).xyz);
		for (const Prim &p : blas[instances ? i % 2 : 0]) {
			const Fn fn = table[(p.box ? 2 : 0) + p.geom + (instances ? 4 * (i % 3) : 0)];
			double t, u = 0;
			if (p.box) {
				const simd_double3 x = (simd_double(p.a) - o) / d, y = (simd_double(p.b) - o) / d;
				const double near = simd_reduce_max(simd_min(x, y)), far = simd_reduce_min(simd_max(x, y));
				if (fabs(near - far) < 1e-3 || fabs(near - r.tmax) < 1e-3 || fabs(far - r.tmin) < 1e-3)
					*close = true;
				t = fmax(near, r.tmin);
				if (t > far || t > r.tmax)
					continue;
			} else {
				const simd_double3 a = simd_double(p.a), e1 = simd_double(p.b) - a, e2 = simd_double(p.c) - a, pv = simd_cross(d, e2), tv = o - a, qv = simd_cross(tv, e1);
				const double det = simd_dot(e1, pv), v = simd_dot(d, qv) / det;
				u = simd_dot(tv, pv) / det, t = simd_dot(e2, qv) / det;
				if (u > -1e-3 && v > -1e-3 && u + v < 1.001 && (fabs(u) < 1e-3 || fabs(v) < 1e-3 || fabs(1 - u - v) < 1e-3 || fabs(u - 0.5) < 1e-3 || fabs(t - r.tmin) < 1e-3 || fabs(t - r.tmax) < 1e-3))
					*close = true;
				if (u < 0 || v < 0 || u + v > 1 || t < r.tmin || t > r.tmax)
					continue;
			}
			if ((p.box || !p.opaque) && !says(fn, p, u, &t, r.tmax))
				continue;
			if (t > nearest) {
				second = fmin(second, t);
				continue;
			}
			second = best.type ? nearest : INFINITY;
			nearest = t;
			best = { p.box ? 2u : 1u, p.id, p.geom, instances ? (uint32_t)i : 0, (float)t, (p.box ? fn == kNear : !p.opaque && fn != kStop && fn != kOpaque && fn != kNone) ? 1.f : 0.f };
		}
	}
	if (best.type && second - nearest < 1e-3)
		*close = true;
	return best;
}

static id<MTLAccelerationStructure> build(MTLAccelerationStructureDescriptor *d)
{
	const MTLAccelerationStructureSizes z = [dev accelerationStructureSizesWithDescriptor:d];
	id<MTLAccelerationStructure> as = [dev newAccelerationStructureWithSize:z.accelerationStructureSize];
	id<MTLCommandBuffer> cb = [queue commandBuffer];
	id<MTLAccelerationStructureCommandEncoder> e = [cb accelerationStructureCommandEncoder];
	[e buildAccelerationStructure:as descriptor:d scratchBuffer:[dev newBufferWithLength:MAX(z.buildScratchBufferSize, 16) options:MTLResourceStorageModePrivate] scratchBufferOffset:0];
	[e endEncoding];
	[cb commit];
	[cb waitUntilCompleted];
	return as;
}

int main(int argc, char **argv)
{
	@autoreleasepool {
		dev = MTLCreateSystemDefaultDevice();
		queue = [dev newCommandQueue];
		srand48(11);
		NSError *err = nil;
		id<MTLLibrary> lib = [dev newLibraryWithSource:kSource options:nil error:&err];
		if (!lib) {
			printf("the shaders do not compile: %s\n", err.localizedDescription.UTF8String);
			return 1;
		}
		enum { kRays = 4096, kTris = 50, kBoxes = 30 };
		const bool apple = [dev.name hasPrefix:@"Apple"];
		std::vector<Prim> blas[2];   // triangles, boxes; each in an opaque and another geometry
		std::vector<float> verts;
		float data[kTris], boxes[64][6] = {};
		NSMutableArray *g0 = [NSMutableArray array], *g1 = [NSMutableArray array];
		for (int g = 0; g < 2; g++)
			for (int i = 0; i < kTris; i++) {
				const simd_float3 a = point(1), v[3] = { a, a + point(0.7), a + point(0.7) };
				for (const simd_float3 &p : v)
					verts.insert(verts.end(), { p.x, p.y, p.z });
				blas[0].push_back({ v[0], v[1], v[2], (uint32_t)i, (uint32_t)g, false, false });
				data[i] = 10.f * i + 1;
			}
		for (int g = 0; g < 2; g++)
			for (int i = 0; i < kBoxes; i++) {
				const simd_float3 lo = point(1), hi = lo + simd_make_float3(rnd(0.05, 0.4), rnd(0.05, 0.4), rnd(0.05, 0.4));
				memcpy(boxes[32 * g + i], &lo, 12), memcpy(boxes[32 * g + i] + 3, &hi, 12);
				blas[1].push_back({ lo, hi, lo, (uint32_t)i, (uint32_t)g, true, g == 0 });
			}
		id<MTLBuffer> vb = [dev newBufferWithBytes:verts.data() length:verts.size() * 4 options:0], db = [dev newBufferWithBytes:data length:sizeof data options:0], bb = [dev newBufferWithBytes:boxes length:sizeof boxes options:0];
		for (int g = 0; g < 2; g++) {
			MTLAccelerationStructureTriangleGeometryDescriptor *t = [MTLAccelerationStructureTriangleGeometryDescriptor descriptor];
			t.vertexBuffer = vb, t.vertexBufferOffset = g * kTris * 36, t.vertexStride = 12, t.triangleCount = kTris, t.opaque = NO, t.intersectionFunctionTableOffset = g;
			if (g)
				t.primitiveDataBuffer = db, t.primitiveDataStride = 4, t.primitiveDataElementSize = 4;
			[g0 addObject:t];
			MTLAccelerationStructureBoundingBoxGeometryDescriptor *b = [MTLAccelerationStructureBoundingBoxGeometryDescriptor descriptor];
			b.boundingBoxBuffer = bb, b.boundingBoxBufferOffset = g * 32 * 24, b.boundingBoxCount = kBoxes, b.boundingBoxStride = 24, b.opaque = g == 0, b.intersectionFunctionTableOffset = 2 + g;
			[g1 addObject:b];
		}
		MTLPrimitiveAccelerationStructureDescriptor *d0 = [MTLPrimitiveAccelerationStructureDescriptor descriptor], *d1 = [MTLPrimitiveAccelerationStructureDescriptor descriptor];
		d0.geometryDescriptors = g0, d1.geometryDescriptors = g1;
		NSArray *parts = @[ build(d0), build(d1) ];

		std::vector<simd_float4x4> instances;
		std::vector<MTLAccelerationStructureUserIDInstanceDescriptor> records;
		for (int i = 0; i < 9; i++) {
			simd_float4x4 m = simd_matrix4x4(simd_quaternion((float)rnd(0, 6), simd_normalize(point(1))));
			for (int c = 0; c < 3; c++)
				m.columns[c] *= rnd(0.5, 1.2) * (i % 4 == 1 && !c ? -1 : 1);
			m.columns[3] = simd_make_float4(point(2), 1);
			instances.push_back(m);
			MTLAccelerationStructureUserIDInstanceDescriptor u = {};
			for (int c = 0; c < 4; c++)
				u.transformationMatrix.columns[c] = MTLPackedFloat3Make(m.columns[c].x, m.columns[c].y, m.columns[c].z);
			u.mask = 0xff, u.userID = 100 + i, u.accelerationStructureIndex = i % 2, u.intersectionFunctionTableOffset = 4 * (i % 3);
			records.push_back(u);
		}
		MTLInstanceAccelerationStructureDescriptor *di = [MTLInstanceAccelerationStructureDescriptor descriptor];
		di.instanceDescriptorBuffer = [dev newBufferWithBytes:records.data() length:records.size() * sizeof records[0] options:0], di.instanceCount = records.size(), di.instancedAccelerationStructures = parts;
		di.instanceDescriptorType = MTLAccelerationStructureInstanceDescriptorTypeUserID, di.instanceDescriptorStride = sizeof records[0];
		id<MTLAccelerationStructure> tlas = build(di);

		std::vector<Ray> rays(kRays);
		for (Ray &r : rays) {
			const simd_float3 o = simd_normalize(point(1)) * 4, d = simd_normalize(point(1.5) - o) * (float)rnd(0.5, 2);
			memcpy(r.o, &o, 12), memcpy(r.d, &d, 12);
			r.tmin = rnd(0, 1), r.tmax = drand48() < 0.3 ? rnd(2, 5) : 100;
		}
		id<MTLBuffer> rayb = [dev newBufferWithBytes:rays.data() length:kRays * sizeof(Ray) options:0], out = [dev newBufferWithLength:kRays * sizeof(Hit) options:0];
		const float by[2] = { 9, kBy };
		id<MTLBuffer> byb = [dev newBufferWithBytes:by length:8 options:0];
		int wrong = 0, cases = 0;

		// a table's functions: by (geometry's offset + 4 x the instance's kind)
		static const Fn tables[][12] = {
			{ kEven, kLeft, kNear, kLater, kLeft, kData, kLater, kNear, kOpaque, kEven, kNear, kNear },
			{ kOpaque, kOpaque, kLater, kLater, kOpaque, kEven, kNear, kLater, kData, kData, kLater, kNear },
			{ kStop, kStop, kBoxStop, kBoxStop, kStop, kStop, kBoxStop, kBoxStop, kStop, kStop, kBoxStop, kBoxStop },
			{ kWorld, kEven, kNear, kLater, kWorld, kWorld, kNear, kNear, kLeft, kWorld, kLater, kLater },
			{ kNone, kEven, kNone, kNear, kLeft, kNone, kNear, kNone, kNone, kNone, kNone, kNone },
		};
		MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
		pass.colorAttachments[0].texture = [dev newTextureWithDescriptor:({ MTLTextureDescriptor *t = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR32Float width:64 height:64 mipmapped:NO]; t.usage = MTLTextureUsageRenderTarget; t.storageMode = MTLStorageModePrivate; t; })];
		pass.colorAttachments[0].loadAction = MTLLoadActionClear, pass.colorAttachments[0].storeAction = MTLStoreActionStore;
		for (NSString *test in @[ @"prim", @"prim boxes", @"inst", @"args", @"frag" ]) {
			NSString *name = [test componentsSeparatedByString:@" "][0];
			const int part = [test hasSuffix:@"boxes"];
			const bool single = [name isEqual:@"prim"], drawn = [name isEqual:@"frag"];
			MTLLinkedFunctions *linked = [MTLLinkedFunctions linkedFunctions];
			NSMutableArray *functions = [NSMutableArray arrayWithObjects:[lib newFunctionWithName:@"half_"], [lib newFunctionWithName:@"twice"], nil];
			for (int f = 1; f < (single ? kWorld : kWorld + 1); f++)
				[functions addObject:[lib newFunctionWithName:[(single ? @"p_" : @"i_") stringByAppendingString:kNames[f]]]];
			linked.functions = functions;
			id<MTLComputePipelineState> ps;
			id<MTLRenderPipelineState> rs;
			if (drawn) {
				MTLRenderPipelineDescriptor *rd = [MTLRenderPipelineDescriptor new];
				rd.vertexFunction = [lib newFunctionWithName:@"all"], rd.fragmentFunction = [lib newFunctionWithName:name], rd.fragmentLinkedFunctions = linked;
				rd.colorAttachments[0].pixelFormat = MTLPixelFormatR32Float;
				rs = [dev newRenderPipelineStateWithDescriptor:rd error:&err];
			} else {
				MTLComputePipelineDescriptor *cd = [MTLComputePipelineDescriptor new];
				cd.computeFunction = [lib newFunctionWithName:name], cd.linkedFunctions = linked;
				ps = [dev newComputePipelineStateWithDescriptor:cd options:0 reflection:nil error:&err];
			}
			if (!ps && !rs) {
				cases++, wrong++;
				printf("  %s: no pipeline: %s\n", test.UTF8String, err.localizedDescription.UTF8String);
				continue;
			}
			MTLIntersectionFunctionTableDescriptor *td = [MTLIntersectionFunctionTableDescriptor intersectionFunctionTableDescriptor];
			MTLVisibleFunctionTableDescriptor *vd = [MTLVisibleFunctionTableDescriptor visibleFunctionTableDescriptor];
			td.functionCount = 12, vd.functionCount = 2;
			id<MTLFunctionHandle> (^handle)(NSUInteger) = ^(NSUInteger i) { return drawn ? [rs functionHandleWithFunction:functions[i] stage:MTLRenderStageFragment] : [ps functionHandleWithFunction:functions[i]]; };
			for (int k = 0; k < (int)(sizeof tables / sizeof *tables); k++)
				for (uint32_t any = 0; any < 2; any++) {
					if (single && k == 3)
						continue;   // (the world's: instances only)
					id<MTLIntersectionFunctionTable> table = drawn ? [rs newIntersectionFunctionTableWithDescriptor:td stage:MTLRenderStageFragment] : [ps newIntersectionFunctionTableWithDescriptor:td];
					id<MTLVisibleFunctionTable> visible = drawn ? [rs newVisibleFunctionTableWithDescriptor:vd stage:MTLRenderStageFragment] : [ps newVisibleFunctionTableWithDescriptor:vd];
					[visible setFunction:handle(0) atIndex:0];
					[visible setFunction:handle(1) atIndex:1];
					for (int i = 0; i < 12; i++)
						if (tables[k][i] == kOpaque)
							[table setOpaqueTriangleIntersectionFunctionWithSignature:MTLIntersectionFunctionSignatureTriangleData | (single ? 0 : MTLIntersectionFunctionSignatureInstancing | MTLIntersectionFunctionSignatureWorldSpaceData) atIndex:i];
						else if (tables[k][i])
							[table setFunction:handle(1 + tables[k][i]) atIndex:i];
					[table setBuffer:bb offset:0 atIndex:0];
					[table setBuffer:byb offset:0 atIndex:7];
					[table setVisibleFunctionTable:visible atBufferIndex:2];
					memset(out.contents, 0xee, out.length);
					id<MTLCommandBuffer> cb = [queue commandBuffer];
					if (drawn) {
						id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass];
						[e setRenderPipelineState:rs];
						[e setFragmentBuffer:rayb offset:0 atIndex:0];
						[e setFragmentBytes:&any length:4 atIndex:1];
						[e setFragmentBuffer:out offset:0 atIndex:2];
						[e setFragmentAccelerationStructure:tlas atBufferIndex:3];
						[e setFragmentIntersectionFunctionTable:table atBufferIndex:4];
						for (id<MTLResource> r in @[ parts[0], parts[1], bb, byb, visible ])
							[e useResource:r usage:MTLResourceUsageRead stages:MTLRenderStageFragment];
						[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
						[e endEncoding];
					} else {
						id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
						[e setComputePipelineState:ps];
						[e setBuffer:rayb offset:0 atIndex:0];
						[e setBytes:&any length:4 atIndex:1];
						[e setBuffer:out offset:0 atIndex:2];
						if ([name isEqual:@"args"]) {
							struct { MTLResourceID as, t; uint64_t out; } a = { tlas.gpuResourceID, table.gpuResourceID, out.gpuAddress };
							[e setBytes:&a length:sizeof a atIndex:5];
							[e useResource:tlas usage:MTLResourceUsageRead];
							[e useResource:table usage:MTLResourceUsageRead];
							[e useResource:out usage:MTLResourceUsageWrite];
						} else {
							[e setAccelerationStructure:single ? parts[part] : tlas atBufferIndex:3];
							[e setIntersectionFunctionTable:table atBufferIndex:4];
						}
						for (id<MTLResource> r in @[ parts[0], parts[1], bb, byb, visible ])
							[e useResource:r usage:MTLResourceUsageRead];
						[e dispatchThreads:MTLSizeMake(kRays, 1, 1) threadsPerThreadgroup:MTLSizeMake(64, 1, 1)];
						[e endEncoding];
					}
					[cb commit];
					[cb waitUntilCompleted];
					const Hit *got = (const Hit *)out.contents;
					const bool first = any || tables[k][0] == kStop;   // any hit will do: only whether there is one
					int bad = 0, left = 0, hits = 0, at = -1;
					Hit want = {};
					for (int i = 0; i < kRays; i++) {
						bool close = false;
						const Hit w = reference(rays[i], single ? blas + part : blas, single ? nullptr : &instances, tables[k], &close), g = got[i];
						left += close;
						hits += !close && w.type;
						const bool ok = first || !w.type ? !g.type == !w.type : g.type == w.type && g.prim == w.prim && g.geom == w.geom && g.inst == w.inst &&
						                fabsf(g.dist - w.dist) < 2e-3f * fmaxf(1, w.dist) && (!w.seen || g.seen == 1);
						if (!close && !ok && !bad++)
							at = i, want = w;
					}
					cases++;
					if (bad > (apple ? 12 : 0) || cb.error || hits < 20 || left > kRays / 4) {
						wrong++;
						printf("  %s, table %d, any %u: %d of %d wrong (%d hits, %d too close)", test.UTF8String, k, any, bad, kRays - left, hits, left);
						if (at >= 0)
							printf("; ray %d: type %u at %.3f, %u.%u in %u seen %g, not type %u at %.3f, %u.%u in %u seen %g", at, got[at].type, got[at].dist, got[at].geom, got[at].prim, got[at].inst, got[at].seen, want.type,
							       want.dist, want.geom, want.prim, want.inst, want.seen);
						printf("%s%s\n", cb.error ? "; " : "", cb.error.localizedDescription.UTF8String ?: "");
					}
				}
		}

		{   // what a kernel reads of a table
			MTLComputePipelineDescriptor *cd = [MTLComputePipelineDescriptor new];
			MTLLinkedFunctions *linked = [MTLLinkedFunctions linkedFunctions];
			id<MTLFunction> twice = [lib newFunctionWithName:@"twice"];
			linked.functions = @[ twice ];
			cd.computeFunction = [lib newFunctionWithName:@"size"], cd.linkedFunctions = linked;
			id<MTLComputePipelineState> ps = [dev newComputePipelineStateWithDescriptor:cd options:0 reflection:nil error:&err];
			MTLIntersectionFunctionTableDescriptor *td = [MTLIntersectionFunctionTableDescriptor intersectionFunctionTableDescriptor];
			MTLVisibleFunctionTableDescriptor *vd = [MTLVisibleFunctionTableDescriptor visibleFunctionTableDescriptor];
			td.functionCount = 7, vd.functionCount = 2;
			id<MTLIntersectionFunctionTable> table = [ps newIntersectionFunctionTableWithDescriptor:td];
			id<MTLVisibleFunctionTable> visible = [ps newVisibleFunctionTableWithDescriptor:vd];
			[visible setFunction:[ps functionHandleWithFunction:twice] atIndex:1];
			[table setBuffer:byb offset:0 atIndex:7];
			[table setVisibleFunctionTable:visible atBufferIndex:2];
			id<MTLCommandBuffer> cb = [queue commandBuffer];
			id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
			if (ps)
				[e setComputePipelineState:ps];
			[e setBuffer:out offset:0 atIndex:2];
			[e setIntersectionFunctionTable:table atBufferIndex:4];
			const MTLResourceID inBuffer[2] = { visible.gpuResourceID };
			[e setBytes:inBuffer length:16 atIndex:5];
			[e setAccelerationStructure:parts[0] atBufferIndex:3];
			[e useResource:table usage:MTLResourceUsageRead | MTLResourceUsageWrite];
			[e useResource:byb usage:MTLResourceUsageRead];
			[e useResource:visible usage:MTLResourceUsageRead];
			if (ps)
				[e dispatchThreads:MTLSizeMake(1, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
			[e endEncoding];
			[cb commit];
			[cb waitUntilCompleted];
			const uint32_t *o = (const uint32_t *)out.contents;
			const float *f = (const float *)out.contents;
			cases++;
			if (!ps || o[0] != 7 || f[1] != kBy || f[2] != 6 || f[3] != 8 || o[4] != 0x2a || o[5] != 0x2a)
				wrong++, printf("  a table's size, buffer and functions: %u %g %g %g %x %x, not 7 %g 6 8 2a 2a %s\n", o[0], f[1], f[2], f[3], o[4], o[5], kBy, err.localizedDescription.UTF8String ?: "");
		}
		for (int later = 0; later < 2; later++) {   // visible functions from a fragment function, linked at once or one of them added
			MTLRenderPipelineDescriptor *rd = [MTLRenderPipelineDescriptor new];
			MTLLinkedFunctions *linked = [MTLLinkedFunctions linkedFunctions];
			MTLFunctionDescriptor *fd = [MTLFunctionDescriptor functionDescriptor];
			fd.name = @"twice", fd.options = MTLFunctionOptionCompileToBinary;
			NSArray *both = @[ [lib newFunctionWithName:@"half_"], later ? [lib newFunctionWithDescriptor:fd error:&err] : [lib newFunctionWithName:@"twice"] ];
			linked.functions = later ? @[ both[0] ] : both;
			rd.supportAddingFragmentBinaryFunctions = later;
			rd.vertexFunction = [lib newFunctionWithName:@"all"], rd.fragmentFunction = [lib newFunctionWithName:@"calls"], rd.fragmentLinkedFunctions = linked;
			rd.colorAttachments[0].pixelFormat = MTLPixelFormatR32Float;
			id<MTLRenderPipelineState> rs = [dev newRenderPipelineStateWithDescriptor:rd error:&err];
			if (later) {
				MTLRenderPipelineFunctionsDescriptor *more = [MTLRenderPipelineFunctionsDescriptor new];
				more.fragmentAdditionalBinaryFunctions = @[ both[1] ];
				rs = [rs newRenderPipelineStateWithAdditionalBinaryFunctions:more error:&err];
			}
			MTLVisibleFunctionTableDescriptor *vd = [MTLVisibleFunctionTableDescriptor visibleFunctionTableDescriptor];
			vd.functionCount = 2;
			id<MTLVisibleFunctionTable> visible = [rs newVisibleFunctionTableWithDescriptor:vd stage:MTLRenderStageFragment];
			for (int i = 0; i < 2; i++)
				[visible setFunction:[rs functionHandleWithFunction:both[i] stage:MTLRenderStageFragment] atIndex:i];
			id<MTLCommandBuffer> cb = [queue commandBuffer];
			id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass];
			if (rs) {
				[e setRenderPipelineState:rs];
				[e setFragmentVisibleFunctionTable:visible atBufferIndex:6];
				[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
			}
			[e endEncoding];
			id<MTLBlitCommandEncoder> blit = [cb blitCommandEncoder];
			[blit copyFromTexture:pass.colorAttachments[0].texture sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(64, 64, 1) toBuffer:out destinationOffset:0 destinationBytesPerRow:256
			        destinationBytesPerImage:0];
			[blit endEncoding];
			[cb commit];
			[cb waitUntilCompleted];
			int bad = 0;
			for (int i = 0; i < 4096; i++)
				bad += ((const float *)out.contents)[i] != (i / 64 + 0.5f) * (i % 2 ? 2 : 0.5f);
			cases++;
			if (bad)
				wrong++, printf("  a fragment function's visible functions%s: %d of 4096 pixels wrong %s\n", later ? ", one added" : "", bad, err.localizedDescription.UTF8String ?: "");
		}
		printf("intersection-function-probe: %d of %d cases wrong on %s\n", wrong, cases, dev.name.UTF8String);
		return wrong != 0;
	}
}
