// ray-query-triangle-probe: Metal's intersection_query over triangles, stepped by kernels, vertex and fragment functions. Every hit and every
// candidate (distance, ids, barycentrics, facing, the ray and the transforms of its instance) is compared with a ray tracer on the CPU below,
// which tests all triangles in double precision. Prints one line a case; exit 1 when one is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/ray-query-triangle-probe.m -o ray-query-triangle-probe
//   ./ray-query-triangle-probe [first case [last case]]   (all of them without one)
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

enum { kMaxCandidates = 24 };
// What a query is asked, and what it answers: as the shaders below declare them
typedef struct { float o[3], tmin, d[3], tmax; uint32_t mask, winding, cull, opacityCull, forced, any, mode, zero; } Ray;
typedef struct { uint32_t type, prim, geom, inst, user, front; float t, u, v, o[3], d[3], toObject[12], toWorld[12]; } Hit;
typedef struct { uint32_t candidates, zero[3]; Hit committed, candidate[kMaxCandidates]; } Answer;
enum { kCommitAll, kCommitNone, kCommitOdd, kAbortFirst };   // Ray.mode: which candidates the shader commits

static NSString *const kSource = @"#include <metal_stdlib>\n#include <metal_raytracing>\n"
"using namespace metal; using namespace metal::raytracing;\n"
"struct Ray { packed_float3 o; float tmin; packed_float3 d; float tmax; uint mask, winding, cull, opacityCull, forced, any, mode, zero; };\n"
"struct Hit { uint type, prim, geom, inst, user, front; float t, u, v; packed_float3 o, d; packed_float3 toObject[4], toWorld[4]; };\n"
"struct Answer { uint candidates, zero[3]; Hit committed, candidate[24]; };\n"
"static intersection_params asked(Ray r) { intersection_params p;\n"
"  p.set_triangle_front_facing_winding(r.winding ? winding::counterclockwise : winding::clockwise);\n"
"  p.set_triangle_cull_mode(triangle_cull_mode(r.cull)); p.set_opacity_cull_mode(opacity_cull_mode(r.opacityCull));\n"
"  p.force_opacity(forced_opacity(r.forced)); p.accept_any_intersection(r.any != 0); return p; }\n"
"static ray of(Ray r) { return ray(float3(r.o), float3(r.d), r.tmin, r.tmax); }\n"
"typedef intersection_query<instancing, triangle_data> Q;\n"
"typedef intersection_query<triangle_data> Q1;\n"
"static void committedIds(thread Hit &h, thread Q &q) { h.inst = q.get_committed_instance_id(); h.user = q.get_committed_user_instance_id();\n"
"  float4x3 a = q.get_committed_world_to_object_transform(), b = q.get_committed_object_to_world_transform();\n"
"  for (int i = 0; i < 4; i++) { h.toObject[i] = a[i]; h.toWorld[i] = b[i]; } }\n"
"static void committedIds(thread Hit &h, thread Q1 &q) {}\n"
"static void candidateIds(thread Hit &h, thread Q &q) { h.inst = q.get_candidate_instance_id(); h.user = q.get_candidate_user_instance_id();\n"
"  float4x3 a = q.get_candidate_world_to_object_transform(), b = q.get_candidate_object_to_world_transform();\n"
"  for (int i = 0; i < 4; i++) { h.toObject[i] = a[i]; h.toWorld[i] = b[i]; } }\n"
"static void candidateIds(thread Hit &h, thread Q1 &q) {}\n"
"template <typename T> static Hit committedHit(thread T &q) { Hit h = {}; h.type = uint(q.get_committed_intersection_type()); h.t = q.get_committed_distance();\n"
"  if (!h.type) return h;\n"
"  h.prim = q.get_committed_primitive_id(); h.geom = q.get_committed_geometry_id(); h.front = q.is_committed_triangle_front_facing();\n"
"  float2 b = q.get_committed_triangle_barycentric_coord(); h.u = b.x; h.v = b.y; h.o = q.get_committed_ray_origin(); h.d = q.get_committed_ray_direction();\n"
"  committedIds(h, q); return h; }\n"
"template <typename T> static Hit candidateHit(thread T &q) { Hit h = {}; h.type = uint(q.get_candidate_intersection_type()); h.t = q.get_candidate_triangle_distance();\n"
"  h.prim = q.get_candidate_primitive_id(); h.geom = q.get_candidate_geometry_id(); h.front = q.is_candidate_triangle_front_facing();\n"
"  float2 b = q.get_candidate_triangle_barycentric_coord(); h.u = b.x; h.v = b.y; h.o = q.get_candidate_ray_origin(); h.d = q.get_candidate_ray_direction();\n"
"  candidateIds(h, q); return h; }\n"
"template <typename T> static void step(thread T &q, Ray r, device Answer &a) {\n"
"  uint n = 0; while (q.next()) { Hit h = candidateHit(q); if (n < 24) a.candidate[n] = h; n++;\n"
"    if (q.is_candidate_non_opaque_bounding_box()) q.commit_bounding_box_intersection(0);\n"
"    if (r.mode == 0 || (r.mode == 2 && (h.prim & 1))) q.commit_triangle_intersection(); if (r.mode == 3) q.abort(); }\n"
"  a.candidates = n; a.committed = committedHit(q);\n"
"  if (any(q.get_world_space_ray_origin() != float3(r.o)) || any(q.get_world_space_ray_direction() != float3(r.d)) || q.get_ray_min_distance() != r.tmin) a.candidates = 1000; }\n"
"kernel void instances(instance_acceleration_structure s [[buffer(0)]], device const Ray *r [[buffer(1)]], device Answer *a [[buffer(2)]], uint i [[thread_position_in_grid]]) {\n"
"  Q q(of(r[i]), s, r[i].mask, asked(r[i])); step(q, r[i], a[i]); }\n"
"kernel void triangles(primitive_acceleration_structure s [[buffer(0)]], device const Ray *r [[buffer(1)]], device Answer *a [[buffer(2)]], uint i [[thread_position_in_grid]]) {\n"
"  Q1 q(of(r[i]), s, asked(r[i])); step(q, r[i], a[i]); }\n"
"struct Table { instance_acceleration_structure s [[id(0)]]; device const Ray *r [[id(1)]]; };\n"
"kernel void table(constant Table &t [[buffer(0)]], device Answer *a [[buffer(2)]], uint i [[thread_position_in_grid]]) {\n"
"  Q q; q.reset(of(t.r[i]), t.s, t.r[i].mask, asked(t.r[i])); step(q, t.r[i], a[i]); }\n"
// one query used again for each ray, never reset before the first next
"kernel void again(instance_acceleration_structure s [[buffer(0)]], device const Ray *r [[buffer(1)]], device Answer *a [[buffer(2)]], constant uint &n [[buffer(3)]], uint i [[thread_position_in_grid]]) {\n"
"  Q q; if (q.next()) a[i].candidates = 2000; for (uint k = i; k < n; k += 64) { q.reset(of(r[k]), s, r[k].mask, asked(r[k])); step(q, r[k], a[k]); } }\n"
// a second query runs between two steps of the first
"kernel void nested(instance_acceleration_structure s [[buffer(0)]], device const Ray *r [[buffer(1)]], device Answer *a [[buffer(2)]], constant uint &n [[buffer(3)]], device Hit *b [[buffer(4)]], uint i [[thread_position_in_grid]]) {\n"
"  Ray one = r[i], two = r[n - 1 - i]; Q p(of(one), s, one.mask, asked(one)), q(of(two), s, two.mask, asked(two)); uint m = 0; bool more = true;\n"
"  while (p.next()) { Hit h = candidateHit(p); if (m < 24) a[i].candidate[m] = h; m++;\n"
"    if (more) { more = q.next(); if (more && (two.mode == 0 || (two.mode == 2 && (q.get_candidate_primitive_id() & 1)))) q.commit_triangle_intersection(); }\n"
"    if (one.mode == 0 || (one.mode == 2 && (h.prim & 1))) p.commit_triangle_intersection(); }\n"
"  while (more) { more = q.next(); if (more && (two.mode == 0 || (two.mode == 2 && (q.get_candidate_primitive_id() & 1)))) q.commit_triangle_intersection(); }\n"
"  a[i].candidates = m; a[i].committed = committedHit(p); b[n - 1 - i] = committedHit(q); }\n"
"kernel void plain(instance_acceleration_structure s [[buffer(0)]], device const Ray *r [[buffer(1)]], device Answer *a [[buffer(2)]], uint i [[thread_position_in_grid]]) {\n"
"  intersection_query<instancing> q(of(r[i]), s, r[i].mask, asked(r[i])); while (q.next()) q.commit_triangle_intersection(); Hit h = {};\n"
"  h.type = uint(q.get_committed_intersection_type()); h.t = q.get_committed_distance(); h.prim = q.get_committed_primitive_id(); h.inst = q.get_committed_instance_id(); a[i].committed = h; }\n"
"kernel void plain1(primitive_acceleration_structure s [[buffer(0)]], device const Ray *r [[buffer(1)]], device Answer *a [[buffer(2)]], uint i [[thread_position_in_grid]]) {\n"
"  intersection_query<> q(of(r[i]), s, asked(r[i])); while (q.next()) q.commit_triangle_intersection(); Hit h = {};\n"
"  h.type = uint(q.get_committed_intersection_type()); h.t = q.get_committed_distance(); h.prim = q.get_committed_primitive_id(); a[i].committed = h; }\n"
"kernel void intersects(instance_acceleration_structure s [[buffer(0)]], device const Ray *r [[buffer(1)]], device Answer *a [[buffer(2)]], uint i [[thread_position_in_grid]]) {\n"
"  intersector<instancing, triangle_data> x; auto g = x.intersect(of(r[i]), s, r[i].mask); Hit h = {}; h.type = uint(g.type); h.t = g.distance;\n"
"  if (h.type) { h.prim = g.primitive_id; h.geom = g.geometry_id; h.inst = g.instance_id; h.front = g.triangle_front_facing; h.u = g.triangle_barycentric_coord.x; h.v = g.triangle_barycentric_coord.y; }\n"
"  a[i].committed = h; }\n"
// In the render stages: ray i at pixel i, its hit in two targets of four words
"struct Seen { uint4 a [[color(0)]]; uint4 b [[color(1)]]; };\n"
"static Seen seen(instance_acceleration_structure s, Ray r) { Q q(of(r), s, r.mask, asked(r));\n"
"  while (q.next()) if (r.mode == 0 || (r.mode == 2 && (q.get_candidate_primitive_id() & 1))) q.commit_triangle_intersection();\n"
"  Hit h = committedHit(q); return { uint4(h.type | h.front << 8, as_type<uint3>(float3(h.t, h.u, h.v))), uint4(h.prim, h.geom, h.inst, h.user) }; }\n"
"struct All { float4 position [[position]]; float2 at; };\n"
"vertex All everywhere(uint i [[vertex_id]]) { float2 p = float2((i << 1) & 2, i & 2); return { float4(p * 2 - 1, 0, 1), p }; }\n"
"fragment Seen inFragment(All in [[stage_in]], instance_acceleration_structure s [[buffer(0)]], device const Ray *r [[buffer(1)]], constant uint2 &n [[buffer(3)]]) {\n"
"  uint i = uint(in.position.y) * n.x + uint(in.position.x); if (i >= n.y) discard_fragment(); return seen(s, r[min(i, n.y - 1)]); }\n"
"fragment Seen inFragmentTable(All in [[stage_in]], constant Table &t [[buffer(0)]], constant uint2 &n [[buffer(3)]]) {\n"
"  uint i = uint(in.position.y) * n.x + uint(in.position.x); if (i >= n.y) discard_fragment(); return seen(t.s, t.r[min(i, n.y - 1)]); }\n"
"struct Point { float4 position [[position]]; float size [[point_size]]; uint4 a [[flat]]; uint4 b [[flat]]; };\n"
"vertex Point inVertex(uint i [[vertex_id]], instance_acceleration_structure s [[buffer(0)]], device const Ray *r [[buffer(1)]], constant uint2 &n [[buffer(3)]]) {\n"
"  Seen h = seen(s, r[i]); float2 p = (float2(i % n.x, i / n.x) + 0.5) / float(n.x) * 2 - 1; return { float4(p.x, -p.y, 0, 1), 1, h.a, h.b }; }\n"
"vertex Point inVertexTable(uint i [[vertex_id]], constant Table &t [[buffer(0)]], constant uint2 &n [[buffer(3)]]) {\n"
"  Seen h = seen(t.s, t.r[i]); float2 p = (float2(i % n.x, i / n.x) + 0.5) / float(n.x) * 2 - 1; return { float4(p.x, -p.y, 0, 1), 1, h.a, h.b }; }\n"
"fragment Seen passed(Point in [[stage_in]]) { return { in.a, in.b }; }\n"
// the distance to a sloping plane and its derivatives: the helper pixels beside the triangle's edge trace too
"fragment float4 slope(All in [[stage_in]], instance_acceleration_structure s [[buffer(0)]]) { if (in.at.x < 0.3) discard_fragment();\n"
"  Q q(ray(float3(in.at, 0), float3(0, 0, 1), 0, INFINITY), s, ~0u); while (q.next()) q.commit_triangle_intersection();\n"
"  float t = q.get_committed_distance(); return float4(t, dfdx(t), dfdy(t), 1); }\n";

static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLLibrary> gLibrary;
static BOOL gRefits;   // structures are built to be refitted
static int gCase, gRun, gWrong, gFrom = 1, gTo = 1 << 30;

// ---- the scene, and a ray tracer for it

typedef struct { float v[9]; } Tri;
typedef struct { Tri *tri; int count; BOOL opaque; float move[12]; BOOL moved; uint32_t index; } Geometry;   // index: 0, or 2 or 4 bytes
typedef struct { Geometry g[4]; int count; } Mesh;
typedef struct { float m[12]; uint32_t options, mask, user; int mesh; } Instance;   // m: object to world, 4 columns of 3
typedef struct { Mesh mesh[3]; int meshes; Instance inst[8]; int count; BOOL primitive; } Scene;   // primitive: mesh[0] without instances
typedef struct { double t, u, v, o[3], d[3], toObject[12]; uint32_t prim, geom, inst; BOOL front, opaque; } Found;

static uint32_t gSeed;
static uint32_t rnd(void) { gSeed ^= gSeed << 13, gSeed ^= gSeed >> 17, gSeed ^= gSeed << 5; return gSeed; }
static float between(float a, float b) { return a + (b - a) * (float)((rnd() >> 8) / 16777216.0); }

static void place(const double m[12], const double p[3], double w, double out[3]) {
	for (int r = 0; r < 3; r++)
		out[r] = m[r] * p[0] + m[3 + r] * p[1] + m[6 + r] * p[2] + m[9 + r] * w;
}
static void invert(const float m[12], double out[12]) {
	const double a = m[0], b = m[3], c = m[6], d = m[1], e = m[4], f = m[7], g = m[2], h = m[5], i = m[8];
	const double det = a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g);
	const double rows[9] = { e * i - f * h, c * h - b * i, b * f - c * e, f * g - d * i, a * i - c * g, c * d - a * f, d * h - e * g, b * g - a * h, a * e - b * d };
	for (int r = 0; r < 3; r++) {
		for (int k = 0; k < 3; k++)
			out[3 * k + r] = rows[3 * r + k] / det;
		out[9 + r] = -(rows[3 * r] * m[9] + rows[3 * r + 1] * m[10] + rows[3 * r + 2] * m[11]) / det;
	}
}

enum { kMaxFound = 64 };
// All the triangles a ray meets that its culling leaves, in `found`; -1: too close to a triangle's edge, to its plane or to an end of the
// ray for single precision to say (or more than fit). The bound: coordinates up to 8 carry about 5e-7, a barycentric coordinate loses the
// sine of the angles between ray and edges (g) on top, some tens of operations; 1e-4 / g is well past that.
static int trace(const Scene *s, const Ray *r, Found *found) {
	int n = 0;
	double o[3], d[3], length = 0;
	for (int k = 0; k < 3; k++) {
		o[k] = r->o[k], d[k] = r->d[k], length += d[k] * d[k];
		if (!isfinite(o[k]) || !isfinite(d[k]))
			return 0;
	}
	if (length == 0 || !(r->tmin >= 0) || isinf(r->tmin) || !(r->tmax > r->tmin))
		return 0;
	for (int i = 0; i < (s->primitive ? 1 : s->count); i++) {
		static const Instance same = { { 1, 0, 0, 0, 1, 0, 0, 0, 1 }, 0, ~0u, 0, 0 };
		const Instance *inst = s->primitive ? &same : &s->inst[i];
		if (!(inst->mask & r->mask) && !s->primitive)
			continue;
		Found f = { .inst = (uint32_t)i };
		invert(inst->m, f.toObject);
		place(f.toObject, o, 1, f.o);
		place(f.toObject, d, 0, f.d);
		const Mesh *mesh = &s->mesh[inst->mesh];
		for (int g = 0; g < mesh->count; g++)
			for (int p = 0; p < mesh->g[g].count; p++) {
				double v[3][3], e1[3], e2[3], a[3];
				for (int c = 0; c < 3; c++) {
					for (int k = 0; k < 3; k++)
						v[c][k] = mesh->g[g].tri[p].v[3 * c + k];
					if (mesh->g[g].moved) {
						double m[12], from[3] = { v[c][0], v[c][1], v[c][2] };
						for (int k = 0; k < 12; k++)
							m[k] = mesh->g[g].move[k];
						place(m, from, 1, v[c]);
					}
				}
				for (int k = 0; k < 3; k++)
					e1[k] = v[1][k] - v[0][k], e2[k] = v[2][k] - v[0][k], a[k] = f.o[k] - v[0][k];
				const double *D = f.d, c1[3] = { D[1] * e2[2] - D[2] * e2[1], D[2] * e2[0] - D[0] * e2[2], D[0] * e2[1] - D[1] * e2[0] };
				const double det = e1[0] * c1[0] + e1[1] * c1[1] + e1[2] * c1[2];
				const double size = sqrt((D[0] * D[0] + D[1] * D[1] + D[2] * D[2]) * (e1[0] * e1[0] + e1[1] * e1[1] + e1[2] * e1[2]) *
				                         (e2[0] * e2[0] + e2[1] * e2[1] + e2[2] * e2[2]));
				if (size == 0)
					continue;   // a triangle without area is met by no ray
				const double sine = fabs(det) / size, slack = 1e-4 / MAX(sine, 1e-9);
				const double c2[3] = { a[1] * e1[2] - a[2] * e1[1], a[2] * e1[0] - a[0] * e1[2], a[0] * e1[1] - a[1] * e1[0] };
				f.u = (a[0] * c1[0] + a[1] * c1[1] + a[2] * c1[2]) / det, f.v = (D[0] * c2[0] + D[1] * c2[1] + D[2] * c2[2]) / det;
				f.t = (e2[0] * c2[0] + e2[1] * c2[1] + e2[2] * c2[2]) / det;
				const double inside = MIN(MIN(f.u, f.v), 1 - f.u - f.v);
				if (inside < -slack || f.t < r->tmin - slack || f.t > r->tmax + slack)
					continue;
				if (sine < 1e-3 || inside < slack || f.t < r->tmin + slack || f.t > r->tmax - slack || n == kMaxFound)
					return -1;
				// clockwise is the front as seen from the ray's origin in left-handed space: det > 0
				f.front = (r->winding || (inst->options & 2)) ? det < 0 : det > 0;
				f.opaque = r->forced ? r->forced == 1 : inst->options & 4 ? YES : inst->options & 8 ? NO : mesh->g[g].opaque;
				if (r->cull && !(inst->options & 1) && r->cull == (f.front ? 1 : 2))
					continue;
				if (r->opacityCull == (f.opaque ? 1 : 2))
					continue;
				f.prim = (uint32_t)p, f.geom = (uint32_t)g;
				found[n++] = f;
			}
	}
	return n;
}

static BOOL committed(const Ray *r, const Found *f) { return f->opaque || r->mode == kCommitAll || (r->mode == kCommitOdd && (f->prim & 1)); }
static BOOL near(double a, double b) { return fabs(a - b) <= 2e-3 * (1 + fabs(b)); }

enum { kIds = 1, kBary = 2, kUser = 4, kSpaces = 8, kEverything = 15 };   // what of a Hit is compared beyond type, distance, primitive and instance
static BOOL sameHit(const Scene *s, const Found *f, const Hit *h, int what) {
	if (h->type != 1 || h->prim != f->prim || h->inst != f->inst || !near(h->t, f->t))
		return NO;
	if ((what & kIds) && (h->geom != f->geom || !h->front != !f->front))
		return NO;
	if ((what & kBary) && (!near(h->u, f->u) || !near(h->v, f->v)))
		return NO;
	if ((what & kUser) && !s->primitive && h->user != s->inst[f->inst].user)
		return NO;
	for (int k = 0; (what & kSpaces) && k < 3; k++)
		if (!near(h->o[k], f->o[k]) || !near(h->d[k], f->d[k]))
			return NO;
	for (int k = 0; (what & kSpaces) && !s->primitive && k < 12; k++)
		if (!near(h->toObject[k], f->toObject[k]) || !near(h->toWorld[k], s->inst[f->inst].m[k]))
			return NO;
	return YES;
}

// Rays that count, and how many of them meet something
typedef struct { int compared, met, candidates; } Tally;

// One ray's answer against the CPU's: nil, or what is wrong. candidates: the answer has them
static NSString *check(const Scene *s, const Ray *r, const Answer *a, int what, BOOL candidates, Tally *tally) {
	Found found[kMaxFound];
	const int n = trace(s, r, found);
	if (n < 0)
		return nil;
	const Found *best = NULL;
	for (int i = 0; i < n; i++)
		if (committed(r, &found[i]) && (!best || found[i].t < best->t))
			best = &found[i];
	for (int i = 0; best && i < n; i++)   // two at one distance: either may be the answer
		if (&found[i] != best && committed(r, &found[i]) && near(found[i].t, best->t))
			return nil;
	tally->compared++, tally->met += n > 0;
	const Hit *h = &a->committed;
	if (r->mode == kAbortFirst && candidates && a->candidates) {
		if (a->candidates != 1)
			return [NSString stringWithFormat:@"%u candidates after an abort", a->candidates];
	} else if (r->any) {
		BOOL right = !best && !h->type;
		for (int i = 0; i < n; i++)
			right |= committed(r, &found[i]) && sameHit(s, &found[i], h, what);
		if (!right)
			return [NSString stringWithFormat:@"any hit: type %u, distance %g, not one of the %d there", h->type, h->t, n];
	} else if (best ? !sameHit(s, best, h, what) : h->type != 0) {
		return [NSString stringWithFormat:@"type %u, triangle %u.%u.%u, distance %g, (%g, %g), front %u; the CPU: %s%u.%u.%u, %g, (%g, %g), %d", h->type, h->inst,
		                                  h->geom, h->prim, h->t, h->u, h->v, h->front, best ? "" : "none ", best ? best->inst : 0, best ? best->geom : 0,
		                                  best ? best->prim : 0, best ? best->t : 0, best ? best->u : 0, best ? best->v : 0, best ? best->front : 0];
	}
	if (!best && !h->type && what == kEverything && !isnan(r->tmax) && h->t != r->tmax)
		return [NSString stringWithFormat:@"no hit, but a distance of %g, not the ray's end %g", h->t, r->tmax];
	if (!candidates)
		return nil;
	// each candidate is one of the triangles that are not opaque, once; none nearer than the answer is left out
	BOOL told[kMaxFound] = {};
	if (a->candidates > kMaxCandidates)
		return [NSString stringWithFormat:@"%u candidates", a->candidates];
	for (uint32_t c = 0; c < a->candidates; c++) {
		int at = -1;
		for (int i = 0; i < n; i++)
			if (!found[i].opaque && !told[i] && sameHit(s, &found[i], &a->candidate[c], what))
				at = i;
		if (at < 0)
			return [NSString stringWithFormat:@"candidate %u of %u (triangle %u.%u.%u, distance %g) is not there, or twice", c, a->candidates, a->candidate[c].inst,
			                                  a->candidate[c].geom, a->candidate[c].prim, a->candidate[c].t];
		told[at] = YES;
	}
	tally->candidates += a->candidates;
	for (int i = 0; i < n && !r->any && r->mode != kAbortFirst; i++)
		if (!found[i].opaque && !told[i] && (!best || (found[i].t < best->t && !near(found[i].t, best->t))))
			return [NSString stringWithFormat:@"the candidate %u.%u.%u at %g was left out", found[i].inst, found[i].geom, found[i].prim, found[i].t];
	return nil;
}

// ---- the card's structures

@interface Built : NSObject
@property id<MTLAccelerationStructure> top;
@property NSArray<id<MTLAccelerationStructure>> *all;   // the meshes'
@property NSArray<MTLAccelerationStructureDescriptor *> *descriptors;
@property NSArray<id<MTLBuffer>> *vertices;             // of each mesh's first geometry
@end
@implementation Built
@end

static NSString *finished(id<MTLCommandBuffer> cb) {
	[cb commit];
	[cb waitUntilCompleted];
	return cb.status == MTLCommandBufferStatusCompleted ? nil : [@"command buffer: " stringByAppendingString:cb.error.localizedDescription ?: @"failed"];
}

enum { kByIndex, kByUser, kById };   // the instance descriptors: default, with a user id, naming the structure by its gpuResourceID
typedef struct { float m[12]; uint32_t options, mask, table, user; uint64_t structure; } ById;   // MTLIndirectAccelerationStructureInstanceDescriptor (macOS 14)

static id<MTLBuffer> instanceBuffer(const Scene *s, NSArray<id<MTLAccelerationStructure>> *all, int kind) {
	id<MTLBuffer> b = [gDevice newBufferWithLength:MAX(1, s->count) * 128 options:MTLResourceStorageModeShared];
	for (int i = 0; i < s->count; i++) {
		const Instance *n = &s->inst[i];
		if (kind == kById) {
			ById *d = (ById *)b.contents + i;
			memcpy(d->m, n->m, sizeof n->m);
			d->options = n->options, d->mask = n->mask, d->user = n->user, d->structure = 0;
			if (@available(macOS 13.0, *))
				d->structure = all[n->mesh].gpuResourceID._impl;
		} else {
			MTLAccelerationStructureUserIDInstanceDescriptor d = { .options = n->options, .mask = n->mask, .accelerationStructureIndex = (uint32_t)n->mesh, .userID = n->user };
			memcpy(&d.transformationMatrix, n->m, sizeof n->m);
			const size_t size = kind == kByUser ? sizeof d : sizeof(MTLAccelerationStructureInstanceDescriptor);   // the same but for the user id at its end
			memcpy((uint8_t *)b.contents + i * size, &d, size);
		}
	}
	return b;
}

static MTLPrimitiveAccelerationStructureDescriptor *describe(const Mesh *m, NSMutableArray *vertices) {
	NSMutableArray *geometries = [NSMutableArray array];
	for (int g = 0; g < m->count; g++) {
		const Geometry *e = &m->g[g];
		MTLAccelerationStructureTriangleGeometryDescriptor *t = [MTLAccelerationStructureTriangleGeometryDescriptor descriptor];
		const NSUInteger stride = e->index ? 20 : 12, start = e->index ? 256 : 0;
		id<MTLBuffer> v = [gDevice newBufferWithLength:start + MAX(1, 3 * e->count) * stride options:MTLResourceStorageModeShared];
		id<MTLBuffer> ix = e->index ? [gDevice newBufferWithLength:256 + 3 * MAX(1, e->count) * e->index options:MTLResourceStorageModeShared] : nil;
		for (int i = 0; i < 3 * e->count; i++) {
			const int to = e->index ? 3 * e->count - 1 - i : i;   // (indexed: the vertices backwards)
			memcpy((uint8_t *)v.contents + start + to * stride, (const float *)e->tri + 3 * i, 12);
			if (e->index == 2)
				((uint16_t *)((uint8_t *)ix.contents + 256))[i] = (uint16_t)to;
			else if (e->index)
				((uint32_t *)((uint8_t *)ix.contents + 256))[i] = (uint32_t)to;
		}
		t.vertexBuffer = v, t.vertexBufferOffset = start, t.vertexStride = stride, t.triangleCount = e->count, t.opaque = e->opaque;
		if (ix)
			t.indexBuffer = ix, t.indexBufferOffset = 256, t.indexType = e->index == 2 ? MTLIndexTypeUInt16 : MTLIndexTypeUInt32;
		if (e->moved) {
			if (@available(macOS 13.0, *))
				t.transformationMatrixBuffer = [gDevice newBufferWithBytes:e->move length:48 options:MTLResourceStorageModeShared];
		}
		[geometries addObject:t];
		if (!g)
			[vertices addObject:v];
	}
	MTLPrimitiveAccelerationStructureDescriptor *d = [MTLPrimitiveAccelerationStructureDescriptor descriptor];
	d.geometryDescriptors = geometries;
	d.usage = gRefits ? MTLAccelerationStructureUsageRefit : MTLAccelerationStructureUsageNone;
	return d;
}

static id<MTLAccelerationStructure> build(id<MTLCommandBuffer> cb, MTLAccelerationStructureDescriptor *d) {
	const MTLAccelerationStructureSizes sizes = [gDevice accelerationStructureSizesWithDescriptor:d];
	id<MTLAccelerationStructure> as = [gDevice newAccelerationStructureWithSize:sizes.accelerationStructureSize];
	id<MTLBuffer> scratch = [gDevice newBufferWithLength:MAX(16, sizes.buildScratchBufferSize) options:MTLResourceStorageModePrivate];
	id<MTLAccelerationStructureCommandEncoder> e = [cb accelerationStructureCommandEncoder];
	[e buildAccelerationStructure:as descriptor:d scratchBuffer:scratch scratchBufferOffset:0];
	[e endEncoding];
	return as;
}

static MTLInstanceAccelerationStructureDescriptor *describeTop(const Scene *s, NSArray *all, int kind) {
	MTLInstanceAccelerationStructureDescriptor *d = [MTLInstanceAccelerationStructureDescriptor descriptor];
	d.instancedAccelerationStructures = all;
	d.instanceCount = s->count;
	d.instanceDescriptorBuffer = instanceBuffer(s, all, kind);
	d.instanceDescriptorType = kind == kById ? (MTLAccelerationStructureInstanceDescriptorType)3 : kind == kByUser ? MTLAccelerationStructureInstanceDescriptorTypeUserID : MTLAccelerationStructureInstanceDescriptorTypeDefault;
	d.instanceDescriptorStride = kind == kById ? sizeof(ById) : kind == kByUser ? sizeof(MTLAccelerationStructureUserIDInstanceDescriptor) : sizeof(MTLAccelerationStructureInstanceDescriptor);
	return d;
}

static NSString *make(const Scene *s, int kind, Built *b) {
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	NSMutableArray *all = [NSMutableArray array], *descriptors = [NSMutableArray array], *vertices = [NSMutableArray array];
	for (int m = 0; m < s->meshes; m++) {
		[descriptors addObject:describe(&s->mesh[m], vertices)];
		[all addObject:build(cb, descriptors[m])];
	}
	NSString *why = finished(cb);   // (the meshes' structures are complete before the instances' is built)
	b.all = all, b.descriptors = descriptors, b.vertices = vertices;
	b.top = all.firstObject;
	if (why || s->primitive)
		return why;
	cb = [gQueue commandBuffer];
	b.top = build(cb, describeTop(s, all, kind));
	return finished(cb);
}

// ---- running rays

static id<MTLComputePipelineState> kernelOf(NSString *name, NSString **why) {
	NSError *error = nil;
	id<MTLComputePipelineState> p = [gDevice newComputePipelineStateWithFunction:[gLibrary newFunctionWithName:name] error:&error];
	if (!p)
		*why = [NSString stringWithFormat:@"no pipeline of %@: %@", name, error.localizedDescription];
	return p;
}

static id<MTLBuffer> tableOf(NSString *function, id<MTLAccelerationStructure> as, id<MTLBuffer> rays) {
	id<MTLArgumentEncoder> e = [[gLibrary newFunctionWithName:function] newArgumentEncoderWithBufferIndex:0];
	id<MTLBuffer> t = [gDevice newBufferWithLength:MAX(16, e.encodedLength) options:MTLResourceStorageModeShared];
	[e setArgumentBuffer:t offset:0];
	[e setAccelerationStructure:as atIndex:0];
	[e setBuffer:rays offset:0 atIndex:1];
	return t;
}

// `count` answers of a kernel; second: nested's other hits
static NSString *answers(Built *b, NSString *kernel, const Ray *rays, int count, Answer *out, Hit *second) {
	NSString *why = nil;
	id<MTLComputePipelineState> p = kernelOf(kernel, &why);
	if (!p)
		return why;
	const BOOL table = [kernel isEqual:@"table"], again = [kernel isEqual:@"again"];
	id<MTLBuffer> r = [gDevice newBufferWithBytes:rays length:count * sizeof *rays options:MTLResourceStorageModeShared];
	id<MTLBuffer> a = [gDevice newBufferWithLength:count * sizeof *out options:MTLResourceStorageModeShared];
	id<MTLBuffer> h = [gDevice newBufferWithLength:count * sizeof(Hit) options:MTLResourceStorageModeShared];
	const uint32_t n = (uint32_t)count;
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLComputeCommandEncoder> e = [cb computeCommandEncoder];
	[e setComputePipelineState:p];
	if (table) {
		[e setBuffer:tableOf(kernel, b.top, r) offset:0 atIndex:0];
		[e useResource:b.top usage:MTLResourceUsageRead];
		[e useResource:r usage:MTLResourceUsageRead];
	} else {
		[e setAccelerationStructure:b.top atBufferIndex:0];
		[e setBuffer:r offset:0 atIndex:1];
	}
	for (id<MTLAccelerationStructure> one in b.all)
		[e useResource:one usage:MTLResourceUsageRead];
	[e setBuffer:a offset:0 atIndex:2];
	[e setBytes:&n length:4 atIndex:3];
	[e setBuffer:h offset:0 atIndex:4];
	[e dispatchThreads:MTLSizeMake(again ? MIN(64, count) : count, 1, 1) threadsPerThreadgroup:MTLSizeMake(MIN(64, p.maxTotalThreadsPerThreadgroup), 1, 1)];
	[e endEncoding];
	if ((why = finished(cb)))
		return why;
	memcpy(out, a.contents, count * sizeof *out);
	if (second)
		memcpy(second, h.contents, count * sizeof *second);
	return nil;
}

// The hits of the same rays in a render stage: side * side pixels
static NSString *drawn(Built *b, NSString *function, const Ray *rays, int count, Answer *out) {
	const BOOL vertex = [function hasPrefix:@"inVertex"], table = [function hasSuffix:@"Table"];
	const uint32_t side = (uint32_t)ceil(sqrt(count)), n[2] = { side, (uint32_t)count };
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [gLibrary newFunctionWithName:vertex ? function : @"everywhere"];
	d.fragmentFunction = [gLibrary newFunctionWithName:vertex ? @"passed" : function];
	d.inputPrimitiveTopology = vertex ? MTLPrimitiveTopologyClassPoint : MTLPrimitiveTopologyClassTriangle;
	d.colorAttachments[0].pixelFormat = d.colorAttachments[1].pixelFormat = MTLPixelFormatRGBA32Uint;
	NSError *error = nil;
	id<MTLRenderPipelineState> p = [gDevice newRenderPipelineStateWithDescriptor:d error:&error];
	if (!p)
		return [NSString stringWithFormat:@"no pipeline of %@: %@", function, error.localizedDescription];
	MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA32Uint width:side height:side mipmapped:NO];
	td.usage = MTLTextureUsageRenderTarget;
	td.storageMode = MTLStorageModePrivate;
	id<MTLTexture> t[2] = { [gDevice newTextureWithDescriptor:td], [gDevice newTextureWithDescriptor:td] };
	id<MTLBuffer> r = [gDevice newBufferWithBytes:rays length:count * sizeof *rays options:MTLResourceStorageModeShared];
	const NSUInteger row = ((NSUInteger)side * 16 + 255) & ~255ul;
	id<MTLBuffer> back = [gDevice newBufferWithLength:2 * row * side options:MTLResourceStorageModeShared];
	MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
	for (int i = 0; i < 2; i++) {
		pass.colorAttachments[i].texture = t[i];
		pass.colorAttachments[i].loadAction = MTLLoadActionClear;
		pass.colorAttachments[i].clearColor = MTLClearColorMake(77, 77, 77, 77);
		pass.colorAttachments[i].storeAction = MTLStoreActionStore;
	}
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass];
	[e setRenderPipelineState:p];
	const MTLRenderStages stage = vertex ? MTLRenderStageVertex : MTLRenderStageFragment;
	id<MTLBuffer> args = table ? tableOf(function, b.top, r) : nil;
	if (vertex) {
		table ? [e setVertexBuffer:args offset:0 atIndex:0] : [e setVertexAccelerationStructure:b.top atBufferIndex:0];
		[e setVertexBuffer:r offset:0 atIndex:1];
		[e setVertexBytes:n length:sizeof n atIndex:3];
	} else {
		table ? [e setFragmentBuffer:args offset:0 atIndex:0] : [e setFragmentAccelerationStructure:b.top atBufferIndex:0];
		[e setFragmentBuffer:r offset:0 atIndex:1];
		[e setFragmentBytes:n length:sizeof n atIndex:3];
	}
	[e useResource:b.top usage:MTLResourceUsageRead stages:stage];
	[e useResource:r usage:MTLResourceUsageRead stages:stage];
	for (id<MTLAccelerationStructure> one in b.all)
		[e useResource:one usage:MTLResourceUsageRead stages:stage];
	[e drawPrimitives:vertex ? MTLPrimitiveTypePoint : MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:vertex ? count : 3];
	[e endEncoding];
	id<MTLBlitCommandEncoder> c = [cb blitCommandEncoder];
	for (int i = 0; i < 2; i++)
		[c copyFromTexture:t[i] sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(side, side, 1) toBuffer:back
		           destinationOffset:i * row * side destinationBytesPerRow:row destinationBytesPerImage:row * side];
	[c endEncoding];
	NSString *why = finished(cb);
	for (int i = 0; !why && i < count; i++) {
		const uint32_t *x = (const uint32_t *)((const uint8_t *)back.contents + i / side * row) + i % side * 4, *y = x + row * side / 4;
		Hit *h = &out[i].committed;
		*h = (Hit) { .type = x[0] & 255, .front = x[0] >> 8, .prim = y[0], .geom = y[1], .inst = y[2], .user = y[3] };
		memcpy(&h->t, x + 1, 12);
	}
	return why;
}

// ---- scenes and rays

static Tri *trianglesOf(int n, float size) {
	Tri *t = calloc(MAX(1, n), sizeof *t);   // (kept: a few a run)
	for (int i = 0; i < n; i++) {
		const float c[3] = { between(-1, 1), between(-1, 1), between(-1, 1) };
		for (int k = 0; k < 9; k++)
			t[i].v[k] = c[k % 3] + between(-size, size);
	}
	return t;
}
static void turn(float m[12], const float scale[3], BOOL mirrored) {   // a random rotation of a scaling, moved
	float q[4], l = 0;
	for (int k = 0; k < 4; k++)
		q[k] = between(-1, 1), l += q[k] * q[k];
	for (int k = 0; k < 4; k++)
		q[k] /= sqrtf(l);
	const float x = q[0], y = q[1], z = q[2], w = q[3];
	const float r[9] = { 1 - 2 * (y * y + z * z), 2 * (x * y + z * w), 2 * (x * z - y * w), 2 * (x * y - z * w), 1 - 2 * (x * x + z * z), 2 * (y * z + x * w),
		                 2 * (x * z + y * w), 2 * (y * z - x * w), 1 - 2 * (x * x + y * y) };
	for (int k = 0; k < 9; k++)
		m[k] = r[k] * scale[k / 3] * (mirrored && k < 3 ? -1 : 1);
	for (int k = 9; k < 12; k++)
		m[k] = between(-1, 1);
}

enum { kPrimitive = 1, kMixed = 2, kMirrored = 4, kOptions = 8, kMasks = 16, kMoved = 32, kIndex16 = 64, kIndex32 = 128 };
static Scene sceneOf(uint32_t seed, int perGeometry, int what) {
	gSeed = seed * 2654435769u + 1;
	Scene s = { .meshes = what & kPrimitive ? 1 : 3, .primitive = what & kPrimitive };
	for (int m = 0; m < s.meshes; m++) {
		s.mesh[m].count = what & kMixed ? 3 : 1;
		for (int g = 0; g < s.mesh[m].count; g++) {
			Geometry *e = &s.mesh[m].g[g];
			e->count = perGeometry + g, e->tri = trianglesOf(e->count, perGeometry > 100 ? 0.15f : 0.8f);
			e->opaque = !(what & kMixed) || g == 1, e->index = what & kIndex16 ? 2 : what & kIndex32 ? 4 : 0;
			if ((e->moved = (what & kMoved) != 0))
				turn(e->move, (const float[3]) { 0.7f, 1.2f, 0.9f }, g == 1);
		}
	}
	s.count = s.primitive ? 0 : 7;
	for (int i = 0; i < s.count; i++) {
		Instance *n = &s.inst[i];
		turn(n->m, (const float[3]) { between(0.4f, 1.5f), between(0.4f, 1.5f), between(0.4f, 1.5f) }, (what & kMirrored) && (i & 1));
		n->mesh = i % 3, n->user = 0;   // (as the default descriptors, which have none)
		n->mask = what & kMasks ? 1u << (i % 4) : 0xff;
		n->options = what & kOptions ? (uint32_t[]) { 0, 1, 2, 4, 8, 3, 10 }[i] : 0;
	}
	return s;
}

enum { kPlainRays = 0, kCulls = 1, kOpacity = 2, kAny = 4, kEnds = 8, kModes = 16, kRayMasks = 32, kAxes = 64 };
static void raysOf(Ray *r, int count, int what) {
	for (int i = 0; i < count; i++) {
		r[i] = (Ray) { .tmax = INFINITY, .mask = 0xff };
		for (int k = 0; k < 3; k++)
			r[i].o[k] = between(-3, 3), r[i].d[k] = between(-1.2f, 1.2f) - r[i].o[k];
		if (what & kAxes)   // along an axis, or in a plane of two
			r[i].d[i % 3] = 0, r[i].d[(i + 1) % 3] *= i % 2, r[i].o[i % 3] = between(-1, 1), r[i].o[(i + 1) % 3] = i % 2 ? r[i].o[(i + 1) % 3] : between(-1, 1);
		if (what & kCulls)
			r[i].cull = i % 3, r[i].winding = i / 3 % 2;
		if (what & kOpacity)
			r[i].opacityCull = i % 3, r[i].forced = i / 3 % 3;
		if (what & kEnds)
			r[i].tmin = between(0, 0.8f), r[i].tmax = i % 4 ? r[i].tmin + between(0.1f, 1) : INFINITY;
		if (what & kModes)
			r[i].mode = i / 9 % 4;
		if (what & kRayMasks)
			r[i].mask = i % 16;
		r[i].any = what & kAny ? 1 : 0;
	}
}

// ---- cases

static void run(NSString *name, NSString * (^body)(void)) {
	if (++gCase < gFrom || gCase > gTo)
		return;
	@autoreleasepool {
		gRun++;
		alarm(20);   // a query that does not end: the probe does
		NSString *why = body();
		gWrong += why && ![why hasPrefix:@"ok"];
		printf("%2d %-78s %s\n", gCase, name.UTF8String, why.UTF8String ?: "ok");
		fflush(stdout);
	}
}

// Rays through a structure that is there, by a kernel or a render function; least: how many of them have to meet something
static NSString *shoot(const Scene *s, Built *b, NSString *function, const Ray *rays, int count, int least) {
	Answer *a = calloc(count, sizeof *a);
	Hit *second = calloc(count, sizeof *second);
	const BOOL render = [function hasPrefix:@"in"] && ![function isEqual:@"instances"] && ![function isEqual:@"intersects"];
	NSString *why = render ? drawn(b, function, rays, count, a) : answers(b, function, rays, count, a, second);
	const BOOL candidates = [@[ @"instances", @"triangles", @"table", @"again", @"nested" ] containsObject:function];
	const int what = candidates ? kEverything : render ? kIds | kBary | kUser : [function isEqual:@"intersects"] ? kIds | kBary : 0;
	Tally tally = {};
	int wrong = 0;
	NSString *first = nil;
	for (int i = 0; !why && i < count; i++) {
		NSString *one = check(s, &rays[i], &a[i], what, candidates, &tally);
		if (!one && [function isEqual:@"nested"]) {
			Tally other = {};
			const Answer reversed = { .committed = second[i] };
			one = check(s, &rays[i], &reversed, what, NO, &other);
		}
		if (one && !wrong++)
			first = [NSString stringWithFormat:@"ray %d: %@", i, one];
	}
	free(a), free(second);
	if (why)
		return why;
	if (wrong)
		return [NSString stringWithFormat:@"%d of %d rays wrong; %@", wrong, tally.compared, first];
	if (tally.met < least || tally.compared < count / 2)
		return [NSString stringWithFormat:@"only %d of %d rays compared, %d meet something: no test", tally.compared, count, tally.met];
	return [NSString stringWithFormat:@"ok (%d rays, %d met, %d candidates)", tally.compared, tally.met, tally.candidates];
}

static NSString *sceneCase(Scene s, NSString *function, int rayKind, int count, int kind) {
	if (kind != kByIndex)
		for (int i = 0; i < s.count; i++)
			s.inst[i].user = 0x9e3779b9u * (uint32_t)(i + 1);
	Built *b = [Built new];
	NSString *why = make(&s, kind, b);
	if (why)
		return why;
	Ray *rays = calloc(count, sizeof *rays);
	raysOf(rays, count, rayKind);
	why = shoot(&s, b, function, rays, count, count / 20);
	free(rays);
	return why;
}

// No triangles, no instances, triangles without area, instances without volume: nothing to meet, and an end
static NSString *empty(int which) {
	Scene s = sceneOf(90, 6, which == 0 || which == 2 ? kPrimitive : 0);
	if (which == 0)
		s.mesh[0].g[0].count = 0;
	if (which == 1)
		s.count = 0;
	if (which == 2)
		for (int i = 0; i < s.mesh[0].g[0].count; i++)
			memcpy(&s.mesh[0].g[0].tri[i].v[3], &s.mesh[0].g[0].tri[i].v[0], 12);
	if (which == 3)   // (the CPU's side: no instances)
		for (int i = 0; i < s.count; i++)
			memset(s.inst[i].m, 0, 36);
	Built *b = [Built new];
	NSString *why = make(&s, kByIndex, b);
	if (why)
		return why;
	if (which == 3)
		s.count = 0;
	Ray rays[256];
	raysOf(rays, 256, kModes);
	return shoot(&s, b, s.primitive ? @"triangles" : @"instances", rays, 256, 0);
}

static NSString *strange(NSString *function) {   // rays Metal says meet nothing, among good ones
	Scene s = sceneOf(91, 12, kMixed);
	Built *b = [Built new];
	NSString *why = make(&s, kByIndex, b);
	if (why)
		return why;
	Ray rays[512];
	raysOf(rays, 512, 0);
	for (int i = 0; i < 512; i++)
		switch (i % 12) {
			case 0: rays[i].d[i / 12 % 3] = NAN; break;
			case 1: rays[i].o[i / 12 % 3] = NAN; break;
			case 2: rays[i].d[0] = rays[i].d[1] = rays[i].d[2] = 0; break;
			case 3: rays[i].d[i / 12 % 3] = INFINITY; break;
			case 4: rays[i].o[i / 12 % 3] = -INFINITY; break;
			case 5: rays[i].tmin = 2, rays[i].tmax = 1; break;
			case 6: rays[i].tmax = NAN; break;
			case 7: rays[i].tmin = -1; break;
			case 8: rays[i].tmin = INFINITY; break;
			default: break;
		}
	return shoot(&s, b, function, rays, 512, 20);
}

// The compacted sizes of structures, as the card writes them (32 and 64 bits), and copies of those sizes
static NSString *shrink(NSArray<id<MTLAccelerationStructure>> *all, NSMutableArray *small) {
	id<MTLBuffer> sizes = [gDevice newBufferWithLength:64 options:MTLResourceStorageModeShared];
	memset(sizes.contents, 0xff, 64);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLAccelerationStructureCommandEncoder> e = [cb accelerationStructureCommandEncoder];
	for (NSUInteger m = 0; m < all.count; m++) {
		[e writeCompactedAccelerationStructureSize:all[m] toBuffer:sizes offset:4 * m];
		[e writeCompactedAccelerationStructureSize:all[m] toBuffer:sizes offset:16 + 8 * m sizeDataType:MTLDataTypeULong];
	}
	[e endEncoding];
	NSString *why = finished(cb);
	if (why)
		return why;
	cb = [gQueue commandBuffer];
	e = [cb accelerationStructureCommandEncoder];
	for (NSUInteger m = 0; m < all.count; m++) {
		const uint32_t size = ((const uint32_t *)sizes.contents)[m];
		const uint64_t wide = ((const uint64_t *)sizes.contents)[2 + m];
		if (!size || size > all[m].size || wide != size) {
			[e endEncoding];
			return [NSString stringWithFormat:@"a compacted size of %u (%llu as 64 bits) for %lu bytes", size, wide, (unsigned long)all[m].size];
		}
		[small addObject:[gDevice newAccelerationStructureWithSize:size]];
		[e copyAndCompactAccelerationStructure:all[m] toAccelerationStructure:small[m]];
	}
	[e endEncoding];
	return finished(cb);
}

enum { kInPlace, kElsewhere, kCompacted };
// Traced, its vertices moved, refitted (in place, into another structure, or in place in its compacted copy) and traced again
static NSString *refit(int where) {
	Scene s = sceneOf(92, 40, kPrimitive);
	gRefits = YES;
	Built *b = [Built new];
	NSString *why = make(&s, kByIndex, b);
	gRefits = NO;
	Ray rays[1024];
	raysOf(rays, 1024, 0);
	why = why ?: shoot(&s, b, @"triangles", rays, 1024, 100);
	if (![why hasPrefix:@"ok"])
		return why;
	for (int i = 0; i < s.mesh[0].g[0].count; i++)
		for (int k = 0; k < 9; k++)
			s.mesh[0].g[0].tri[i].v[k] += between(-0.4f, 0.4f);
	memcpy(b.vertices[0].contents, s.mesh[0].g[0].tri, s.mesh[0].g[0].count * sizeof(Tri));
	NSMutableArray *small = [NSMutableArray array];
	if (where == kCompacted && (why = shrink(b.all, small)))
		return why;
	if (where == kCompacted)
		b.all = small, b.top = small[0];
	const BOOL inPlace = where != kElsewhere;
	const MTLAccelerationStructureSizes sizes = [gDevice accelerationStructureSizesWithDescriptor:b.descriptors[0]];
	id<MTLAccelerationStructure> to = inPlace ? b.top : [gDevice newAccelerationStructureWithSize:sizes.accelerationStructureSize];
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLAccelerationStructureCommandEncoder> e = [cb accelerationStructureCommandEncoder];
	[e refitAccelerationStructure:b.top descriptor:b.descriptors[0] destination:inPlace ? nil : to
	                scratchBuffer:[gDevice newBufferWithLength:MAX(16, sizes.refitScratchBufferSize) options:MTLResourceStorageModePrivate] scratchBufferOffset:0];
	[e endEncoding];
	if ((why = finished(cb)))
		return why;
	b.top = to;
	return shoot(&s, b, @"triangles", rays, 1024, 100);
}

// The meshes' structures copied into ones of the size written for them, the originals gone, the instances' built over the copies and copied too
static NSString *compacted(int perGeometry) {
	Scene s = sceneOf(93, perGeometry, kMixed);
	Built *b = [Built new];
	NSString *why = make(&s, kByIndex, b);
	if (why)
		return why;
	NSMutableArray *small = [NSMutableArray array];
	if ((why = shrink(b.all, small)))
		return why;
	b.all = small;
	MTLInstanceAccelerationStructureDescriptor *d = describeTop(&s, small, kByIndex);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLAccelerationStructure> top = build(cb, d), copy = [gDevice newAccelerationStructureWithSize:top.size];
	id<MTLAccelerationStructureCommandEncoder> e = [cb accelerationStructureCommandEncoder];
	[e copyAccelerationStructure:top toAccelerationStructure:copy];
	[e endEncoding];
	if ((why = finished(cb)))
		return why;
	b.top = copy;
	Ray rays[1024];
	raysOf(rays, 1024, 0);
	return shoot(&s, b, @"instances", rays, 1024, 100);
}

// A plane z = 1 + x / 2 + y / 4 seen along z: its distance is linear over the target, also for the helper pixels
static NSString *derivatives(void) {
	Tri t = { { -4, -4, -2, 12, -4, 6, -4, 12, 2 } };
	Scene s = { .mesh = { { .g = { { &t, 1, NO } }, .count = 1 } }, .meshes = 1, .inst = { { { 1, 0, 0, 0, 1, 0, 0, 0, 1 }, 0, 0xff, 0, 0 } }, .count = 1 };
	Built *b = [Built new];
	NSString *why = make(&s, kByIndex, b);
	if (why)
		return why;
	enum { N = 32 };
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [gLibrary newFunctionWithName:@"everywhere"], d.fragmentFunction = [gLibrary newFunctionWithName:@"slope"];
	d.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA32Float;
	NSError *error = nil;
	id<MTLRenderPipelineState> p = [gDevice newRenderPipelineStateWithDescriptor:d error:&error];
	if (!p)
		return [@"no pipeline: " stringByAppendingString:error.localizedDescription];
	MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA32Float width:N height:N mipmapped:NO];
	td.usage = MTLTextureUsageRenderTarget, td.storageMode = MTLStorageModePrivate;
	id<MTLTexture> target = [gDevice newTextureWithDescriptor:td];
	id<MTLBuffer> back = [gDevice newBufferWithLength:N * N * 16 options:MTLResourceStorageModeShared];
	MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
	pass.colorAttachments[0].texture = target, pass.colorAttachments[0].loadAction = MTLLoadActionClear, pass.colorAttachments[0].storeAction = MTLStoreActionStore;
	pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
	id<MTLCommandBuffer> cb = [gQueue commandBuffer];
	id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:pass];
	[e setRenderPipelineState:p];
	[e setFragmentAccelerationStructure:b.top atBufferIndex:0];
	[e useResource:b.all[0] usage:MTLResourceUsageRead stages:MTLRenderStageFragment];
	[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
	[e endEncoding];
	id<MTLBlitCommandEncoder> c = [cb blitCommandEncoder];
	[c copyFromTexture:target sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(N, N, 1) toBuffer:back destinationOffset:0 destinationBytesPerRow:N * 16 destinationBytesPerImage:N * N * 16];
	[c endEncoding];
	if ((why = finished(cb)))
		return why;
	for (int y = 0; y < N; y++)
		for (int x = 0; x < N; x++) {
			const float *got = (const float *)back.contents + 4 * (y * N + x);
			const float u = (x + 0.5f) / N, v = 1 - (y + 0.5f) / N;   // `at`: (0, 0) at the lower left corner
			const float want[4] = { 1 + u / 2 + v / 4, 0.5f / N, -0.25f / N, 1 };
			for (int k = 0; k < 4; k++)
				if (fabsf(got[k] - (u < 0.3f ? 0 : want[k])) > 1e-5f)
					return [NSString stringWithFormat:@"pixel (%d, %d) component %d: %g, not %g", x, y, k, got[k], u < 0.3f ? 0 : want[k]];
		}
	return nil;
}

int main(int argc, char **argv) {
	@autoreleasepool {
		if (argc > 1)
			gFrom = atoi(argv[1]), gTo = argc > 2 ? atoi(argv[2]) : gFrom;
		gDevice = MTLCreateSystemDefaultDevice();
		gQueue = [gDevice newCommandQueue];
		NSError *error = nil;
		gLibrary = [gDevice newLibraryWithSource:kSource options:nil error:&error];
		printf("%s\n", gDevice.name.UTF8String);
		if (!gLibrary) {
			printf("no library: %s\n", error.localizedDescription.UTF8String);
			return 1;
		}
		static const struct { const char *name; int scene, rays; } both[] = {
			{ "opaque triangles", 0, 0 },
			{ "three geometries, two not opaque: all, none, odd ones committed, aborted", kMixed, kModes },
			{ "rays along axes", kMixed, kAxes | kModes },
			{ "culling and winding", kMixed, kCulls },
			{ "opacity forced and culled", kMixed, kOpacity | kModes },
			{ "any hit", kMixed, kAny | kModes },
			{ "minimum and maximum distance", kMixed, kEnds | kModes },
		};
		for (int top = 0; top < 2; top++)
			for (unsigned i = 0; i < sizeof both / sizeof *both; i++)
				run([NSString stringWithFormat:@"%s, %s", top ? "instances" : "one structure", both[i].name], ^{
					return sceneCase(sceneOf(i + 1, 9, both[i].scene | (top ? 0 : kPrimitive)), top ? @"instances" : @"triangles", both[i].rays, 2304, kByIndex);
				});
		run(@"16-bit indices, offsets and a stride", ^{ return sceneCase(sceneOf(20, 14, kPrimitive | kMixed | kIndex16), @"triangles", kModes, 2304, kByIndex); });
		run(@"32-bit indices", ^{ return sceneCase(sceneOf(21, 14, kPrimitive | kMixed | kIndex32), @"triangles", kModes, 2304, kByIndex); });
		run(@"geometries with a transform, one mirrored", ^{ return sceneCase(sceneOf(22, 14, kPrimitive | kMixed | kMoved), @"triangles", kModes | kCulls, 2304, kByIndex); });
		run(@"mirrored instances, culling", ^{ return sceneCase(sceneOf(23, 9, kMixed | kMirrored), @"instances", kCulls | kModes, 2304, kByIndex); });
		run(@"instance options: no culling, winding, opaque, not opaque", ^{ return sceneCase(sceneOf(24, 9, kMixed | kMirrored | kOptions), @"instances", kCulls | kModes, 2304, kByIndex); });
		run(@"instance options under forced and culled opacity", ^{ return sceneCase(sceneOf(25, 9, kMixed | kOptions), @"instances", kOpacity | kModes, 2304, kByIndex); });
		run(@"instance masks", ^{ return sceneCase(sceneOf(26, 9, kMixed | kMasks), @"instances", kRayMasks | kModes, 2304, kByIndex); });
		run(@"user ids", ^{ return sceneCase(sceneOf(27, 9, kMixed), @"instances", kModes, 2304, kByUser); });
		run(@"instances by gpuResourceID, with user ids and options", ^{ return sceneCase(sceneOf(28, 9, kMixed | kOptions), @"instances", kModes, 2304, kById); });
		run(@"30000 triangles", ^{ return sceneCase(sceneOf(29, 30000, kPrimitive), @"triangles", 0, 1024, kByIndex); });
		run(@"a structure and its rays in an argument buffer", ^{ return sceneCase(sceneOf(30, 9, kMixed), @"table", kModes, 2304, kByIndex); });
		run(@"one query for many rays, next before the first reset", ^{ return sceneCase(sceneOf(31, 9, kMixed), @"again", kModes, 2304, kByIndex); });
		run(@"two queries at once", ^{ return sceneCase(sceneOf(32, 9, kMixed), @"nested", 0, 2304, kByIndex); });
		run(@"intersection_query<instancing>", ^{ return sceneCase(sceneOf(33, 9, kMixed), @"plain", 0, 2304, kByIndex); });
		run(@"intersection_query<>", ^{ return sceneCase(sceneOf(34, 9, kPrimitive | kMixed), @"plain1", 0, 2304, kByIndex); });
		run(@"intersector's facing, mirrored instances", ^{ return sceneCase(sceneOf(35, 9, kMirrored), @"intersects", 0, 2304, kByIndex); });
		run(@"no triangles", ^{ return empty(0); });
		run(@"no instances", ^{ return empty(1); });
		run(@"triangles without area", ^{ return empty(2); });
		run(@"instances scaled to nothing", ^{ return empty(3); });
		run(@"rays with NaN, infinity, no direction, no length", ^{ return strange(@"instances"); });
		run(@"refitted in place", ^{ return refit(kInPlace); });
		run(@"refitted into another structure", ^{ return refit(kElsewhere); });
		run(@"a compacted structure refitted", ^{ return refit(kCompacted); });
		run(@"compacted and copied", ^{ return compacted(9); });
		run(@"compacted, large", ^{ return compacted(900); });

		run(@"supportsRaytracingFromRender", ^{ return gDevice.supportsRaytracingFromRender ? (NSString *)nil : @"no"; });
		for (int v = 0; v < 2; v++) {
			NSString *stage = v ? @"inVertex" : @"inFragment", *said = v ? @"vertex function" : @"fragment function";
			run([said stringByAppendingString:@": odd candidates committed"], ^{ return sceneCase(sceneOf(40, 9, kMixed | kMirrored), stage, kModes, 2304, kByUser); });
			run([said stringByAppendingString:@": culling, opacity, any hit"], ^{ return sceneCase(sceneOf(41, 9, kMixed | kOptions), stage, kCulls | kOpacity | kAny, 2304, kByUser); });
			run([said stringByAppendingString:@": a structure in an argument buffer"], ^{ return sceneCase(sceneOf(42, 9, kMixed), [stage stringByAppendingString:@"Table"], kEnds, 2304, kById); });
			run([said stringByAppendingString:@": rays with NaN, infinity, no direction, no length"], ^{ return strange(stage); });
		}
		run(@"fragment function: derivatives of a distance, beside discarded pixels", ^{ return derivatives(); });
		printf("%d of %d cases wrong\n", gWrong, gRun);
	}
	return gWrong != 0;
}
