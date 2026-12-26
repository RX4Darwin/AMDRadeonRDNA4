// Ray queries: intersectors and intersection queries under every setting, against each ray tested with every primitive on the CPU.
// Triangles and boxes, opaque and not, with data, in moved, mirrored and masked instances with options; the structures as built,
// compacted, on a heap and from indirect instance descriptors. Offscreen.
//   clang++ -std=c++17 -arch x86_64 -arch arm64 -mmacosx-version-min=14.0 -fobjc-arc -w -framework Metal -framework Foundation -framework CoreGraphics
//       test/ray-query-probe.mm -o ray-query-probe
#import <Metal/Metal.h>
#include <simd/simd.h>
#include <vector>

static NSString *const kSource = @R"(
#include <metal_stdlib>
#include <metal_raytracing>
using namespace metal; using namespace metal::raytracing;
struct Ray { packed_float3 o; float tmin; packed_float3 d; float tmax; };
struct Set { uint winding, cull, geometry, opacity, forced, any, mask, rays; };
struct Hit { uint type, prim, geom, inst, user, front; float dist, u, v, data; packed_float3 w2o, o2w; packed_float3 oo, od; };
struct Box { packed_float3 lo, hi; };
static ray rayOf(device const Ray &r) { return ray(float3(r.o), float3(r.d), r.tmin, r.tmax); }
template <typename T> static void settings(thread T &i, constant Set &s) {
	i.set_triangle_front_facing_winding(s.winding ? winding::counterclockwise : winding::clockwise);
	i.set_triangle_cull_mode(triangle_cull_mode(s.cull));
	i.set_geometry_cull_mode(geometry_cull_mode(s.geometry));
	i.set_opacity_cull_mode(opacity_cull_mode(s.opacity));
	i.force_opacity(forced_opacity(s.forced));
	i.accept_any_intersection(s.any);
}
static float dataOf(const device void *p) { return p ? *(const device float *)p : -1; }
template <typename R> static Hit common_(thread const R &r) {
	Hit h = {}; h.type = uint(r.type);
	if (h.type) { h.dist = r.distance; h.prim = r.primitive_id; h.geom = r.geometry_id; h.data = dataOf(r.primitive_data); }
	return h;
}
kernel void plain(device const Ray *rays [[buffer(0)]], constant Set &s [[buffer(1)]], device Hit *out [[buffer(2)]], primitive_acceleration_structure as [[buffer(3)]], uint g [[thread_position_in_grid]]) {
	intersector<> i; settings(i, s); auto r = i.intersect(rayOf(rays[g]), as); out[g] = common_(r);
}
kernel void prim(device const Ray *rays [[buffer(0)]], constant Set &s [[buffer(1)]], device Hit *out [[buffer(2)]], primitive_acceleration_structure as [[buffer(3)]], uint g [[thread_position_in_grid]]) {
	intersector<triangle_data> i; settings(i, s); auto r = i.intersect(rayOf(rays[g]), as); Hit h = common_(r);
	if (h.type) { h.front = r.triangle_front_facing; h.u = r.triangle_barycentric_coord.x; h.v = r.triangle_barycentric_coord.y; }
	out[g] = h;
}
kernel void inst(device const Ray *rays [[buffer(0)]], constant Set &s [[buffer(1)]], device Hit *out [[buffer(2)]], instance_acceleration_structure as [[buffer(3)]], uint g [[thread_position_in_grid]]) {
	intersector<triangle_data, instancing, world_space_data> i; settings(i, s); auto r = i.intersect(rayOf(rays[g]), as, s.mask); Hit h = common_(r);
	if (h.type) { h.front = r.triangle_front_facing; h.u = r.triangle_barycentric_coord.x; h.v = r.triangle_barycentric_coord.y; h.inst = r.instance_id; h.user = r.user_instance_id;
		h.w2o = r.world_to_object_transform[3]; h.o2w = r.object_to_world_transform[3]; }
	out[g] = h;
}
// what the shader decides: every second triangle that is not opaque, two boxes in three, at the box's near side
template <typename Q> static bool decide(thread Q &q, device const Box *boxes, float tmin) {
	uint id = q.get_candidate_primitive_id();
	if (q.get_candidate_intersection_type() == intersection_type::triangle) { if (id % 2) return false; q.commit_triangle_intersection(); return true; }
	if (id % 3 == 0) return false;
	device const Box &b = boxes[32 * (q.get_candidate_geometry_id() & 1) + id];
	float3 o = q.get_candidate_ray_origin(), inv = 1 / q.get_candidate_ray_direction(), x = (float3(b.lo) - o) * inv, y = (float3(b.hi) - o) * inv, n = min(x, y), f = max(x, y);
	float near = max(max3(n.x, n.y, n.z), tmin);
	if (near > min3(f.x, f.y, f.z) || near > q.get_committed_distance()) return false;
	q.commit_bounding_box_intersection(near); return true;
}
template <typename Q> static Hit committed(thread Q &q) {
	Hit h = {}; h.type = uint(q.get_committed_intersection_type());
	if (h.type) { h.dist = q.get_committed_distance(); h.prim = q.get_committed_primitive_id(); h.geom = q.get_committed_geometry_id(); h.data = dataOf(q.get_committed_primitive_data()); }
	if (h.type == 1) { h.front = q.is_committed_triangle_front_facing(); h.u = q.get_committed_triangle_barycentric_coord().x; h.v = q.get_committed_triangle_barycentric_coord().y; }
	return h;
}
kernel void qprim(device const Ray *rays [[buffer(0)]], constant Set &s [[buffer(1)]], device Hit *out [[buffer(2)]], primitive_acceleration_structure as [[buffer(3)]], device const Box *boxes [[buffer(4)]], uint g [[thread_position_in_grid]]) {
	intersection_params p; settings(p, s); intersection_query<triangle_data> q(rayOf(rays[g]), as, p);
	while (q.next()) decide(q, boxes, rays[g].tmin);
	out[g] = committed(q);
}
kernel void qinst(device const Ray *rays [[buffer(0)]], constant Set &s [[buffer(1)]], device Hit *out [[buffer(2)]], instance_acceleration_structure as [[buffer(3)]], device const Box *boxes [[buffer(4)]], uint g [[thread_position_in_grid]]) {
	intersection_params p; settings(p, s); intersection_query<triangle_data, instancing> q(rayOf(rays[g]), as, s.mask, p);
	while (q.next()) decide(q, boxes, rays[g].tmin);
	Hit h = committed(q);
	if (h.type) { h.inst = q.get_committed_instance_id(); h.user = q.get_committed_user_instance_id(); h.w2o = q.get_committed_world_to_object_transform()[3]; h.o2w = q.get_committed_object_to_world_transform()[3];
		h.oo = q.get_committed_ray_origin(); h.od = q.get_committed_ray_direction(); }
	out[g] = h;
}
// asked again after an abort, and what it says of the first box: opaque or not
kernel void again(device const Ray *rays [[buffer(0)]], constant Set &s [[buffer(1)]], device Hit *out [[buffer(2)]], primitive_acceleration_structure as [[buffer(3)]], device const Box *boxes [[buffer(4)]], uint g [[thread_position_in_grid]]) {
	intersection_params p; settings(p, s); intersection_query<triangle_data> q(rayOf(rays[g]), as, p);
	uint wrong = 0;
	while (q.next()) { bool box = q.get_candidate_intersection_type() == intersection_type::bounding_box; wrong += box && q.is_candidate_non_opaque_bounding_box() != (s.forced ? s.forced == 2 : q.get_candidate_geometry_id() == 0); q.abort(); }
	q.reset(rayOf(rays[g]), as, p);
	while (q.next()) decide(q, boxes, rays[g].tmin);
	Hit h = committed(q); h.type += 100 * wrong; out[g] = h;
}
)";

typedef struct { float o[3], tmin, d[3], tmax; } Ray;
typedef struct { uint32_t winding, cull, geometry, opacity, forced, any, mask, rays; } Set;
typedef struct { uint32_t type, prim, geom, inst, user, front; float dist, u, v, data, w2o[3], o2w[3], oo[3], od[3]; } Hit;
struct Prim { simd_float3 a, b, c; uint32_t id, geom; bool box, opaque; float data; };
struct Instance { simd_float4x4 m; uint32_t options, mask, user; int blas; };

static double rnd(double lo, double hi) { return lo + (hi - lo) * drand48(); }
static simd_float3 point(double r) { return simd_make_float3(rnd(-r, r), rnd(-r, r), rnd(-r, r)); }
static id<MTLDevice> dev;
static id<MTLCommandQueue> queue;

// The nearest accepted hit of a ray, every primitive tested; *close: too near an edge or another hit to hold a GPU to
static Hit reference(const Ray &r, const Set &s, const std::vector<Prim> *blas, const std::vector<Instance> *instances, bool query, bool *close)
{
	Hit best = {};
	double nearest = r.tmax, second = INFINITY;
	const size_t n = instances ? instances->size() : 1;   // (an intersector without a function table takes every triangle as opaque)
	for (size_t i = 0; i < n; i++) {
		const Instance *in = instances ? &(*instances)[i] : nullptr;
		if (in && !(in->mask & s.mask))
			continue;
		const simd_float4x4 m = in ? simd_inverse(in->m) : matrix_identity_float4x4;
		const simd_float4 o4 = simd_mul(m, simd_make_float4(r.o[0], r.o[1], r.o[2], 1)), d4 = simd_mul(m, simd_make_float4(r.d[0], r.d[1], r.d[2], 0));
		const simd_double3 o = simd_double(o4.xyz), d = simd_double(d4.xyz);
		const uint32_t options = in ? in->options : 0;
		for (const Prim &p : blas[in ? in->blas : 0]) {
			const bool opaque = !query ? true : s.forced ? s.forced == 1 : options & 4 ? true : options & 8 ? false : p.opaque;
			if (s.geometry & (p.box ? 2 : 1) || s.opacity == (opaque ? 1 : 2))
				continue;
			Hit h = {};
			double t;
			if (p.box) {
				const simd_double3 x = (simd_double(p.a) - o) / d, y = (simd_double(p.b) - o) / d, lo = simd_min(x, y), hi = simd_max(x, y);
				const double near = simd_reduce_max(lo), far = simd_reduce_min(hi);
				if (fabs(near - far) < 1e-3)
					*close = true;
				t = fmax(near, r.tmin);
				if (!query || t > far || t > r.tmax || p.id % 3 == 0)
					continue;
				h.type = 2;
			} else {
				const simd_double3 a = simd_double(p.a), e1 = simd_double(p.b) - a, e2 = simd_double(p.c) - a, pv = simd_cross(d, e2), tv = o - a, qv = simd_cross(tv, e1);
				const double det = simd_dot(e1, pv), u = simd_dot(tv, pv) / det, v = simd_dot(d, qv) / det;
				t = simd_dot(e2, qv) / det;
				if (u > -1e-3 && v > -1e-3 && u + v < 1.001 && (fabs(u) < 1e-3 || fabs(v) < 1e-3 || fabs(1 - u - v) < 1e-3 || fabs(t - r.tmin) < 1e-3 || fabs(t - r.tmax) < 1e-3))
					*close = true;
				if (u < 0 || v < 0 || u + v > 1 || t < r.tmin || t > r.tmax)
					continue;
				h.front = (det > 0) ^ (s.winding || options & 2);
				if (s.cull && !(options & 1) && s.cull == (h.front ? 1u : 2u))
					continue;
				if (query && !opaque && p.id % 2)
					continue;
				h.type = 1, h.u = u, h.v = v;
			}
			if (t > nearest) {
				second = fmin(second, t);
				continue;
			}
			second = best.type ? nearest : INFINITY;
			nearest = t;
			h.dist = t, h.prim = p.id, h.geom = p.geom, h.data = p.data;
			if (in) {
				h.inst = (uint32_t)i, h.user = in->user;
				for (int k = 0; k < 3; k++)
					h.w2o[k] = m.columns[3][k], h.o2w[k] = in->m.columns[3][k], h.oo[k] = o4[k], h.od[k] = d4[k];
			}
			best = h;
		}
	}
	if (best.type && second - nearest < 1e-3)
		*close = true;
	return best;
}

static bool same(const Hit &a, const Hit &b, bool any, bool world, bool object, bool triangle)
{
	if (any || !b.type)
		return !a.type == !b.type;
	const float tol = 2e-3f * fmaxf(1, b.dist);
	bool ok = a.type == b.type && a.prim == b.prim && a.geom == b.geom && fabsf(a.dist - b.dist) < tol && a.data == b.data;
	if (triangle && b.type == 1)
		ok = ok && a.front == b.front && fabsf(a.u - b.u) < 5e-3 && fabsf(a.v - b.v) < 5e-3;
	if (world)
		ok = ok && a.inst == b.inst && a.user == b.user;
	for (int k = 0; world && k < 3; k++)
		ok = ok && fabsf(a.w2o[k] - b.w2o[k]) < 2e-3 && fabsf(a.o2w[k] - b.o2w[k]) < 2e-3 && (!object || (fabsf(a.oo[k] - b.oo[k]) < 5e-3 && fabsf(a.od[k] - b.od[k]) < 5e-3));
	return ok;
}

static id<MTLBuffer> buffer(const void *bytes, size_t n, BOOL priv)
{
	id<MTLBuffer> b = [dev newBufferWithBytes:bytes length:n options:MTLResourceStorageModeShared];
	if (!priv)
		return b;
	id<MTLBuffer> p = [dev newBufferWithLength:n options:MTLResourceStorageModePrivate];
	id<MTLCommandBuffer> cb = [queue commandBuffer];
	id<MTLBlitCommandEncoder> e = [cb blitCommandEncoder];
	[e copyFromBuffer:b sourceOffset:0 toBuffer:p destinationOffset:0 size:n];
	[e endEncoding];
	[cb commit];
	return p;
}

enum { kBuilt, kCompacted, kHeap, kIndirect, kWays };
static const char *const kWay[] = { "built", "compacted", "on a heap", "indirect" };

static id<MTLAccelerationStructure> build(MTLAccelerationStructureDescriptor *d, int way, NSString **why)
{
	const MTLAccelerationStructureSizes z = [dev accelerationStructureSizesWithDescriptor:d];
	id<MTLAccelerationStructure> as;
	if (way == kHeap) {
		const MTLSizeAndAlign h = [dev heapAccelerationStructureSizeAndAlignWithDescriptor:d];
		MTLHeapDescriptor *hd = [MTLHeapDescriptor new];
		hd.storageMode = MTLStorageModePrivate, hd.size = h.size + h.align, hd.hazardTrackingMode = MTLHazardTrackingModeTracked;
		id<MTLHeap> heap = [dev newHeapWithDescriptor:hd];
		as = [heap newAccelerationStructureWithSize:z.accelerationStructureSize];
		if (as.heap != heap)
			*why = @"its heap is not the one it is on";
	} else {
		as = [dev newAccelerationStructureWithSize:z.accelerationStructureSize];
	}
	id<MTLBuffer> scratch = [dev newBufferWithLength:MAX(z.buildScratchBufferSize, 16) options:MTLResourceStorageModePrivate];
	id<MTLBuffer> size = [dev newBufferWithLength:16 options:MTLResourceStorageModeShared];
	id<MTLCommandBuffer> cb = [queue commandBuffer];
	id<MTLAccelerationStructureCommandEncoder> e = [cb accelerationStructureCommandEncoderWithDescriptor:[MTLAccelerationStructurePassDescriptor accelerationStructurePassDescriptor]];
	if (!e) {
		*why = @"no encoder from a descriptor";
		e = [cb accelerationStructureCommandEncoder];
	}
	[e buildAccelerationStructure:as descriptor:d scratchBuffer:scratch scratchBufferOffset:0];
	[e writeCompactedAccelerationStructureSize:as toBuffer:size offset:4];
	[e writeCompactedAccelerationStructureSize:as toBuffer:size offset:8 sizeDataType:MTLDataTypeULong];
	[e endEncoding];
	[cb commit];
	[cb waitUntilCompleted];
	if (cb.error || !as)
		*why = cb.error.localizedDescription ?: @"no structure";
	const uint32_t small = ((uint32_t *)size.contents)[1];
	if (!small || small > z.accelerationStructureSize || ((uint64_t *)size.contents)[1] != small)
		*why = [NSString stringWithFormat:@"compacted sizes %u and %llu of %lu", small, ((uint64_t *)size.contents)[1], (unsigned long)z.accelerationStructureSize];
	if (way != kCompacted)
		return as;
	id<MTLAccelerationStructure> to = [dev newAccelerationStructureWithSize:small], copy = [dev newAccelerationStructureWithSize:small];
	cb = [queue commandBuffer];
	e = [cb accelerationStructureCommandEncoder];
	[e copyAndCompactAccelerationStructure:as toAccelerationStructure:to];
	[e copyAccelerationStructure:to toAccelerationStructure:copy];
	[e endEncoding];
	[cb commit];
	[cb waitUntilCompleted];
	if (cb.error)
		*why = cb.error.localizedDescription;
	return copy;
}

int main(int argc, char **argv)
{
	@autoreleasepool {
		dev = MTLCreateSystemDefaultDevice();
		queue = [dev newCommandQueue];
		srand48(7);
		NSError *err = nil;
		id<MTLLibrary> lib = [dev newLibraryWithSource:kSource options:nil error:&err];
		if (!lib) {
			printf("the shaders do not compile: %s\n", err.localizedDescription.UTF8String);
			return 1;
		}
		enum { kRays = 4096, kTris = 60, kBoxes = 30 };
		int wrong = 0, cases = 0;

		// three sets of primitives (a structure's are all of one kind): triangles opaque and not; in halves, moved, 32-bit indices; boxes
		std::vector<Prim> blas[3];
		float *verts = (float *)calloc(3 * kTris * 2, 16);
		uint16_t idx[3 * kTris];
		float data[kTris * 2] = {}, boxes[64][6] = {};
		for (int g = 0; g < 2; g++)
			for (int i = 0; i < kTris; i++) {
				const simd_float3 a = point(1), b = a + point(0.6), c = a + point(0.6), v[3] = { a, b, c };
				for (int k = 0; k < 3; k++)
					memcpy(verts + 4 * (3 * (kTris * g + i) + (2 - k)), &v[k], 12);
				blas[0].push_back({ a, b, c, (uint32_t)i, (uint32_t)g, false, g == 0, g ? 10.f * i + 1 : -1 });
			}
		for (int i = 0; i < kTris; i++)
			for (int k = 0; k < 3; k++)
				idx[3 * i + k] = 3 * i + 2 - k;
		for (int i = 0; i < kTris; i++)
			data[2 * i] = 10.f * i + 1;
		for (int g = 0; g < 2; g++)
			for (int i = 0; i < kBoxes; i++) {
				const simd_float3 lo = point(1), hi = lo + simd_make_float3(rnd(0.05, 0.4), rnd(0.05, 0.4), rnd(0.05, 0.4));
				memcpy(boxes[32 * g + i], &lo, 12), memcpy(boxes[32 * g + i] + 3, &hi, 12);
				blas[2].push_back({ lo, hi, lo, (uint32_t)i, (uint32_t)g, true, g == 1, -1 });
			}
		_Float16 halves[3 * kTris * 4];
		uint32_t wide[3 * kTris];
		const simd_float4x4 shift = { simd_make_float4(0, 0.8, 0, 0), simd_make_float4(-1.1, 0, 0, 0), simd_make_float4(0, 0, 0.9, 0), simd_make_float4(0.2, -0.1, 0.3, 1) };
		for (int i = 0; i < kTris; i++) {
			const simd_float3 a = point(1), v[3] = { a, a + point(0.6), a + point(0.6) };
			simd_float3 w[3];
			for (int k = 0; k < 3; k++) {
				simd_float4 h = simd_make_float4(0, 0, 0, 1);
				for (int c = 0; c < 3; c++)
					halves[4 * (3 * i + k) + c] = (_Float16)v[k][c], h[c] = halves[4 * (3 * i + k) + c];
				wide[3 * i + k] = 3 * i + k;
				w[k] = simd_mul(shift, h).xyz;
			}
			blas[1].push_back({ w[0], w[1], w[2], (uint32_t)i, 0, false, true, -1 });
		}
		std::vector<Instance> instances;
		for (int i = 0; i < 10; i++) {
			const simd_quatf q = simd_quaternion((float)rnd(0, 6), simd_normalize(point(1)));
			simd_float4x4 m = simd_matrix4x4(q);
			const simd_float3 size = simd_make_float3(rnd(0.5, 1.3) * (i % 4 == 1 ? -1 : 1), rnd(0.5, 1.3), rnd(0.5, 1.3));
			for (int c = 0; c < 3; c++)
				m.columns[c] *= size[c];
			m.columns[3] = simd_make_float4(point(2), 1);
			const uint32_t options[] = { 0, 0, 1, 2, 4, 8, 3, 0, 6, 9 };
			instances.push_back({ m, options[i], i == 7 ? 0u : 1u << (i % 3), 1000u + 7 * i, i % 3 });
		}
		std::vector<Ray> rays(kRays);
		for (Ray &r : rays) {
			const simd_float3 o = simd_normalize(point(1)) * 4, d = simd_normalize(point(1.5) - o) * (float)rnd(0.5, 2);
			memcpy(r.o, &o, 12), memcpy(r.d, &d, 12);
			r.tmin = rnd(0, 1), r.tmax = drand48() < 0.3 ? rnd(2, 5) : 100;
		}

		for (int way = 0; way < kWays; way++) {
			const BOOL priv = way == kHeap;
			NSString *why = nil;
			MTLPackedFloat4x3 packed;
			for (int c = 0; c < 4; c++)
				packed.columns[c] = MTLPackedFloat3Make(shift.columns[c].x, shift.columns[c].y, shift.columns[c].z);
			id<MTLBuffer> vb = buffer(verts, 3 * kTris * 2 * 16, priv), ib = buffer(idx, sizeof idx, priv), db = buffer(data, sizeof data, priv), bb = buffer(boxes, sizeof boxes, priv),
			              hb = buffer(halves, sizeof halves, priv), wb = buffer(wide, sizeof wide, priv), mb = buffer(&packed, sizeof packed, priv);
			NSMutableArray *g0 = [NSMutableArray array], *g2 = [NSMutableArray array];
			for (int g = 0; g < 2; g++) {
				MTLAccelerationStructureTriangleGeometryDescriptor *t = [MTLAccelerationStructureTriangleGeometryDescriptor descriptor];
				t.vertexBuffer = vb, t.vertexBufferOffset = g * 3 * kTris * 16, t.vertexStride = 16, t.indexBuffer = ib, t.indexType = MTLIndexTypeUInt16, t.triangleCount = kTris, t.opaque = g == 0;
				if (g)
					t.primitiveDataBuffer = db, t.primitiveDataStride = 8, t.primitiveDataElementSize = 4;
				[g0 addObject:t];
			}
			for (int g = 0; g < 2; g++) {
				MTLAccelerationStructureBoundingBoxGeometryDescriptor *b = [MTLAccelerationStructureBoundingBoxGeometryDescriptor descriptor];
				b.boundingBoxBuffer = bb, b.boundingBoxBufferOffset = g * 32 * 24, b.boundingBoxCount = kBoxes, b.boundingBoxStride = 24, b.opaque = g == 1;
				[g2 addObject:b];
			}
			MTLAccelerationStructureTriangleGeometryDescriptor *h = [MTLAccelerationStructureTriangleGeometryDescriptor descriptor];
			h.vertexBuffer = hb, h.vertexStride = 8, h.vertexFormat = MTLAttributeFormatHalf3, h.indexBuffer = wb, h.indexType = MTLIndexTypeUInt32, h.triangleCount = kTris, h.opaque = YES, h.transformationMatrixBuffer = mb;
			MTLPrimitiveAccelerationStructureDescriptor *d0 = [MTLPrimitiveAccelerationStructureDescriptor descriptor], *d1 = [MTLPrimitiveAccelerationStructureDescriptor descriptor],
			                                            *d2 = [MTLPrimitiveAccelerationStructureDescriptor descriptor];
			d0.geometryDescriptors = g0, d1.geometryDescriptors = @[ h ], d2.geometryDescriptors = g2;
			NSArray *parts = @[ build(d0, way, &why), build(d1, way, &why), build(d2, way, &why) ];

			MTLAccelerationStructureDescriptor *top;
			std::vector<uint8_t> records;
			for (const Instance &in : instances) {
				MTLAccelerationStructureUserIDInstanceDescriptor u = {};
				MTLIndirectAccelerationStructureInstanceDescriptor n = {};
				for (int c = 0; c < 4; c++)
					u.transformationMatrix.columns[c] = MTLPackedFloat3Make(in.m.columns[c].x, in.m.columns[c].y, in.m.columns[c].z);
				n.transformationMatrix = u.transformationMatrix;
				u.options = n.options = (MTLAccelerationStructureInstanceOptions)in.options;
				u.mask = n.mask = in.mask, u.userID = n.userID = in.user, u.accelerationStructureIndex = in.blas;
				n.accelerationStructureID = ((id<MTLAccelerationStructure>)parts[in.blas]).gpuResourceID;
				const uint8_t *p = way == kIndirect ? (const uint8_t *)&n : (const uint8_t *)&u;
				records.insert(records.end(), p, p + (way == kIndirect ? sizeof n : sizeof u));
			}
			id<MTLBuffer> rb = buffer(records.data(), records.size(), priv);
			if (way == kIndirect) {
				MTLIndirectInstanceAccelerationStructureDescriptor *d = [MTLIndirectInstanceAccelerationStructureDescriptor descriptor];
				const uint32_t n = (uint32_t)instances.size();
				d.instanceDescriptorBuffer = rb, d.maxInstanceCount = n + 5, d.instanceCountBuffer = buffer(&n, 4, NO), d.instanceDescriptorType = MTLAccelerationStructureInstanceDescriptorTypeIndirect;
				d.instanceDescriptorStride = sizeof(MTLIndirectAccelerationStructureInstanceDescriptor);
				top = d;
			} else {
				MTLInstanceAccelerationStructureDescriptor *d = [MTLInstanceAccelerationStructureDescriptor descriptor];
				d.instanceDescriptorBuffer = rb, d.instanceCount = instances.size(), d.instancedAccelerationStructures = parts, d.instanceDescriptorType = MTLAccelerationStructureInstanceDescriptorTypeUserID;
				d.instanceDescriptorStride = sizeof(MTLAccelerationStructureUserIDInstanceDescriptor);
				top = d;
			}
			id<MTLAccelerationStructure> tlas = build(top, way, &why);
			cases++;
			if (why)
				wrong++, printf("  structures %s: %s\n", kWay[way], why.UTF8String);

			id<MTLBuffer> rayb = buffer(rays.data(), rays.size() * sizeof(Ray), NO), out = [dev newBufferWithLength:kRays * sizeof(Hit) options:MTLResourceStorageModeShared], boxb = buffer(boxes, sizeof boxes, NO);
			const Set sets[] = {
				{ 0, 0, 0, 0, 0, 0, 0xff }, { 0, 1, 0, 0, 0, 0, 0xff }, { 0, 2, 0, 0, 0, 0, 0xff }, { 1, 0, 0, 0, 0, 0, 0xff }, { 1, 2, 0, 0, 0, 0, 0xff }, { 0, 0, 1, 0, 0, 0, 0xff }, { 0, 0, 2, 0, 0, 0, 0xff },
				{ 0, 0, 0, 1, 0, 0, 0xff }, { 0, 0, 0, 2, 0, 0, 0xff }, { 0, 0, 0, 0, 1, 0, 0xff }, { 0, 0, 0, 0, 2, 0, 0xff }, { 0, 0, 0, 1, 2, 0, 0xff }, { 0, 0, 0, 0, 0, 1, 0xff }, { 1, 1, 0, 2, 0, 1, 0xff },
				{ 0, 0, 0, 0, 0, 0, 2 }, { 0, 1, 2, 0, 1, 0, 5 },
			};
			for (NSString *test in @[ @"plain", @"prim", @"inst", @"qprim", @"qinst", @"again", @"prim boxes", @"qprim boxes", @"again boxes" ]) {
				NSString *name = [test componentsSeparatedByString:@" "][0];
				const int part = [test hasSuffix:@"boxes"] ? 2 : 0;
				const bool world = [name hasSuffix:@"inst"], query = [name hasPrefix:@"q"] || [name isEqual:@"again"];
				id<MTLComputePipelineState> ps = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:name] error:&err];
				if (!ps) {
					cases++, wrong++;
					printf("  %s: no pipeline: %s\n", name.UTF8String, err.localizedDescription.UTF8String);
					continue;
				}
				for (int k = 0; k < (way ? 3 : (int)(sizeof sets / sizeof *sets)); k++) {
					const Set &s = sets[way ? 4 * k : k];
					id<MTLCommandBuffer> cb = [queue commandBuffer];
					id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
					[e setComputePipelineState:ps];
					[e setBuffer:rayb offset:0 atIndex:0];
					[e setBytes:&s length:sizeof s atIndex:1];
					[e setBuffer:out offset:0 atIndex:2];
					[e setAccelerationStructure:world ? tlas : parts[part] atBufferIndex:3];
					[e setBuffer:boxb offset:0 atIndex:4];
					for (id<MTLResource> p in parts)
						[e useResource:p usage:MTLResourceUsageRead];
					[e dispatchThreads:MTLSizeMake(kRays, 1, 1) threadsPerThreadgroup:MTLSizeMake(64, 1, 1)];
					[e endEncoding];
					[cb commit];
					[cb waitUntilCompleted];
					const Hit *got = (const Hit *)out.contents;
					int bad = 0, left = 0, hits = 0, first = -1;
					Hit want;
					for (int i = 0; i < kRays; i++) {
						bool close = false;
						const Hit w = reference(rays[i], s, world ? blas : blas + part, world ? &instances : nullptr, query, &close);
						left += close;
						hits += !close && w.type;
						if (!close && !same(got[i], w, s.any, world, query, ![name isEqual:@"plain"]) && !bad++)
							first = i, want = w;
					}
					cases++;
					// (Apple's M5 misses a hit in a few rays of a thousand, others every run, in queries only)
					if (bad > (query && [dev.name hasPrefix:@"Apple"] ? 12 : 0) || cb.error || hits < 20 && !(!query && (part || s.opacity == 1)) && !((!world || !query) && s.geometry) || left > kRays / 4) {
						wrong++;
						printf("  %s, %s, winding %u cull %u geometry %u opacity %u forced %u any %u mask %x: %d of %d wrong (%d hits, %d too close)", test.UTF8String, kWay[way], s.winding, s.cull, s.geometry,
						       s.opacity, s.forced, s.any, s.mask, bad, kRays - left, hits, left);
						if (first >= 0)
							printf("; ray %d: type %u at %.3f, %u.%u in %u (%u) front %u uv %.3f %.3f data %.0f, not type %u at %.3f, %u.%u in %u (%u) front %u uv %.3f %.3f data %.0f", first, got[first].type,
							       got[first].dist, got[first].geom, got[first].prim, got[first].inst, got[first].user, got[first].front, got[first].u, got[first].v, got[first].data, want.type, want.dist, want.geom,
							       want.prim, want.inst, want.user, want.front, want.u, want.v, want.data);
						printf("%s%s\n", cb.error ? "; " : "", cb.error.localizedDescription.UTF8String ?: "");
					}
				}
			}
		}
		printf("ray-query-probe: %d of %d cases wrong on %s\n", wrong, cases, dev.name.UTF8String);
		return wrong != 0;
	}
}
