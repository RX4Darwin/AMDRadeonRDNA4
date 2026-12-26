/*
 * rtquery.h
 * AMDRadeonRDNA4
 *
 * What a Metal intersection_query keeps between its calls: rtlib.c works on it, air2amdgpu.cpp makes one (an alloca the optimiser turns
 * into registers) and reads its fields for the get_candidate_ and get_committed_ functions. Whole words only, the same on both sides.
 */
#pragma once

typedef struct {
	unsigned type;   // Metal's intersection_type: 0 none, 1 triangle, 2 bounding box
	float distance;
	unsigned primitive, geometry;
	float u, v;
	unsigned front, opaque;
	unsigned instance, user;
	unsigned long long data;   // the primitive's own bytes, 0: none
} RtHit;

typedef struct {
	RtHit candidate, committed;
	float origin[3], direction[3], nearest;   // the ray as given (world space), and its minimum distance
	float o[3], d[3];                         // the ray in the space of the instance being walked
	unsigned mask, how;                       // RtHow
	unsigned long long as, blas;              // the structure asked, and the primitive one being walked (0: the next instance's turn)
	unsigned next, options;                   // the instance after it, its options
	unsigned node, at, end;                   // the next node, and the leaf's primitives left
	unsigned done;
} RtQuery;

// An intersector's or a query's settings in one word (Metal's values, metal_raytracing)
enum { kRtAny = 1, kRtCounterClockwise = 2, kRtCullShift = 2, kRtGeometryShift = 4, kRtOpacityShift = 7, kRtForcedShift = 9 };

// A primitive's last word: its flags, and above them where its data is, in 16 bytes from the structure's start (0: none)
enum { kRtOpaque = 1, kRtBox = 2, kRtDataShift = 4 };

// An instance's options (MTLAccelerationStructureInstanceOptions), in the top four bits of its structure's address
enum { kRtNoCulling = 1, kRtInstanceCounterClockwise = 2, kRtInstanceOpaque = 4, kRtInstanceNonOpaque = 8, kRtOptionsShift = 60 };

// An instance's record in words: its world-to-object transform (3 rows of 4), its structure's address, mask, user ID, the offset it adds in
// an intersection function table, 3 of nothing. (A geometry's offsets are words after a primitive structure's data, from its header's word 3 on.)
enum { kRtInstanceWords = 20 };
