// The remainders of float, half and bfloat values (fmod, and the patterns MLX and PyTorch make of it), tanpi, nextafter, abs of unsigned
// integers, rotate, min3, max3, median3, mul24, mad24 and the pack and unpack functions, in kernels, scalars and vectors, with fast math and
// without, against values the CPU works out in double precision or in 128-bit integers. Then what the translator has to take or to refuse:
// the size of an array of multisampled textures, functions that call each other.
//
//   clang -fobjc-arc -O2 test/bfloat-math-probe.m -framework Foundation -framework Metal -framework IOKit -o bfloat-math-probe
//   RDNA4_TEST_DRIVER=<bundle>/Contents/MacOS/AMDRadeonRDNA4MTLDriver ./bfloat-math-probe [first [last]]
// RDNA4_TEST_DRIVER names the driver executable to load by path, without it the probe runs on Metal's default device. One line a case, exit
// code 0 only when none is wrong. The last two cases ("calls") must not be run on a translator that does not know such functions: it never
// comes back from them.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <IOKit/IOKitLib.h>
#include <dlfcn.h>
#include <objc/runtime.h>
#include <sys/stat.h>
// the CPU's part: from here to its end plain C
#include <math.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { kCount = 4096 };   // values in a buffer
enum { kFloat, kHalf, kBfloat, kChar, kUchar, kShort, kUshort, kInt, kUint, kLong, kUlong };
static const struct { const char *name; int bits, mantissa, exponent; bool isSigned; } kTypes[] = {
	{ "float", 32, 23, 8, true }, { "half", 16, 10, 5, true }, { "bfloat", 16, 7, 8, true }, { "char", 8, 0, 0, true },
	{ "uchar", 8, 0, 0, false },  { "short", 16, 0, 0, true }, { "ushort", 16, 0, 0, false }, { "int", 32, 0, 0, true },
	{ "uint", 32, 0, 0, false },  { "long", 64, 0, 0, true },  { "ulong", 64, 0, 0, false },
};
enum { kFmod, kRemainder, kDivMod, kTanpi, kNextafter, kAbs, kRotate, kMin3, kMax3, kMedian3, kMul24, kMad24, kPack, kUnpack, kSize, kCalls };
static const char *const kOps[] = { "fmod", "remainder", "divmod", "tanpi", "nextafter", "abs", "rotate", "min3", "max3", "median3", "mul24",
	"mad24", "pack", "unpack", "array size", "calls" };
static const struct { const char *name, *packName; int lanes, widths[4]; bool isSigned, srgb; } kFormats[] = {
	{ "unorm4x8", "unorm4x8", 4, { 8, 8, 8, 8 }, false, false },     { "snorm4x8", "snorm4x8", 4, { 8, 8, 8, 8 }, true, false },
	{ "unorm2x16", "unorm2x16", 2, { 16, 16 }, false, false },       { "snorm2x16", "snorm2x16", 2, { 16, 16 }, true, false },
	{ "unorm10a2", "unorm10a2", 4, { 10, 10, 10, 2 }, false, false },
	{ "unorm565", "unorm565", 3, { 5, 6, 5 }, false, false },        { "unorm4x8_srgb", "srgb_unorm4x8", 4, { 8, 8, 8, 8 }, false, true },
};
typedef struct { int op, type, lanes, format; bool fast; } Case;   // (kSize, kCalls: format is which)

static uint64_t gRandom;
static uint64_t next64(void)
{
	gRandom ^= gRandom << 13, gRandom ^= gRandom >> 7, gRandom ^= gRandom << 17;
	return gRandom * 0x2545f4914f6cdd1dull;
}
static int below(int n) { return (int)((next64() >> 33) % (unsigned)n); }
static double unit(void) { return (double)(next64() >> 11) * 0x1p-53; }

static uint64_t load(int type, const void *p, int i)
{
	uint64_t v = 0;
	memcpy(&v, (const char *)p + i * (kTypes[type].bits / 8), kTypes[type].bits / 8);
	return v;
}
static void store(int type, void *p, int i, uint64_t v) { memcpy((char *)p + i * (kTypes[type].bits / 8), &v, kTypes[type].bits / 8); }

// The value of a float type's bits.
static double value(int type, uint64_t bits)
{
	const int m = kTypes[type].mantissa, e = (int)(bits >> m) & ((1 << kTypes[type].exponent) - 1), bias = (1 << (kTypes[type].exponent - 1)) - 1;
	const double part = (double)(bits & ((1ull << m) - 1)), sign = bits >> (kTypes[type].bits - 1) & 1 ? -1 : 1;
	if (e == (1 << kTypes[type].exponent) - 1)
		return part ? NAN : sign * INFINITY;
	return sign * (e ? ldexp(part + ldexp(1, m), e - bias - m) : ldexp(part, 1 - bias - m));
}
static double smallest(int type) { return ldexp(1, 2 - (1 << (kTypes[type].exponent - 1))); }   // that is not a denormal
// The distance of a type's values at v.
static double ulp(int type, double v)
{
	int e;
	frexp(fmax(fabs(v), smallest(type)), &e);
	return ldexp(1, e - 1 - kTypes[type].mantissa);
}
// v as the type's bits, to the nearest, a tie to the even one.
static uint64_t bitsOf(int type, double v)
{
	const int m = kTypes[type].mantissa;
	const uint64_t sign = (uint64_t)!!signbit(v) << (kTypes[type].bits - 1), infinite = ((1ull << kTypes[type].exponent) - 1) << m;
	if (isnan(v))
		return infinite | 1ull << (m - 1);
	double a = fabs(v);
	if (isinf(a))
		return sign | infinite;
	a = rint(a / ulp(type, a)) * ulp(type, a);
	if (a < smallest(type))
		return sign | (uint64_t)(a / ulp(type, 0));
	int e;
	const double part = frexp(a, &e);   // 1/2 <= part < 1
	const int64_t biased = e - 1 + (1 << (kTypes[type].exponent - 1)) - 1;
	if (biased >= (1 << kTypes[type].exponent) - 1)
		return sign | infinite;
	return sign | (uint64_t)biased << m | (uint64_t)(ldexp(part, m + 1) - ldexp(1, m));
}
static __int128 integer(int type, uint64_t bits)
{
	const int w = 64 - kTypes[type].bits;
	return kTypes[type].isSigned ? (__int128)((int64_t)(bits << w) >> w) : (__int128)bits;
}

// The value the type has next to a, towards b.
static double neighbour(int type, double a, double b)
{
	if (isnan(a) || isnan(b))
		return NAN;
	if (a == b)
		return b;
	const uint64_t bits = bitsOf(type, a), around[] = { bits + 1, bits - 1, bitsOf(type, ulp(type, 0)), bitsOf(type, -ulp(type, 0)) };
	double best = NAN;
	for (int i = a == 0 ? 2 : 0; i < (a == 0 ? 4 : 2); i++) {
		const double v = value(type, around[i]);
		if (b > a ? v > a : v < a)
			best = v;
	}
	return best == 0 ? copysign(0, a) : best;
}

static double tanpiOf(double x)
{
	if (isnan(x) || isinf(x))
		return NAN;
	const double part = x - rint(x), a = fabs(part);   // exact; at a half rint takes the even neighbour, as C's tanpi has the sign
	return copysign(a == 0.5 ? INFINITY : a <= 0.25 ? tan(M_PI * a) : 1 / tan(M_PI * (0.5 - a)), part);
}

// PyTorch's gamma and log_gamma in short: from 12 up the one asks the other, below that the other asks the one.
static double logGammaOf(double x);
static double gammaOf(double x)
{
	if (x < 12) {
		double r = 1;
		for (; x >= 2; x -= 1)
			r *= x - 1;
		return r * (1 + 0.25 * (x - 1) * (x - 2));
	}
	return exp(logGammaOf(x));
}
static double logGammaOf(double x)
{
	const double a = fabs(x);
	return a < 12 ? log(fabs(gammaOf(a))) : (a - 0.5) * log(a) - a + 0.918938533204672742 + 1 / (12 * a);
}
static const char kCallsSource[] =
	"float logGammaOf(float x);\n"
	"float gammaOf(float x) { if (x < 12.0f) { float r[] = { 1, 1 }; for (uint n = 0; x >= 2; x -= 1) r[n++ & 1] *= x - 1;\n"
	"	return r[0] * r[1] * (1 + 0.25f * (x - 1) * (x - 2)); }\n"
	"	return exp(logGammaOf(x)); }\n"
	"float logGammaOf(float x) { const float a = abs(x); if (a < 12.0f) return log(abs(gammaOf(a)));\n"
	"	return (a - 0.5f) * log(a) - a + 0.918938533204672742f + 1 / (12 * a); }\n"
	// ends, but no comparison with a constant says where
	"float odd(float x, uint n);\n"
	"float even(float x, uint n) { return n == 0 ? x : fract(odd(x * 1.7f, n - 1) * x + 0.3f); }\n"
	"float odd(float x, uint n) { return n == 0 ? -x : fract(even(x * 1.3f, n / 2) * x + 0.6f); }\n";

static double toSrgb(double v) { return v < 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055; }
static double fromSrgb(double v) { return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4); }

// What a float operation gives; `flush`: with its arguments' and fmod's denormals taken as 0, as Metal may for a float (and so for a bfloat).
static double expected(const Case *c, double x, double y, bool flush)
{
	const double tiny = smallest(c->type);
	if (flush)
		x = fabs(x) < tiny ? copysign(0, x) : x, y = fabs(y) < tiny ? copysign(0, y) : y;
	switch (c->op) {
	case kTanpi: return tanpiOf(x);
	case kNextafter: return neighbour(c->type, x, y);
	case kCalls: return logGammaOf(x) + gammaOf(y);
	}
	double r = fmod(x, y);
	if (flush && fabs(r) < tiny)
		r = copysign(0, r);
	if (c->op != kFmod && r != 0 && (r < 0) != (y < 0))
		r = r + y;
	return r;
}
static bool isRight(const Case *c, uint64_t got, double want)
{
	static const double kTanpiUlps[] = { 6, 1, 1 };
	const double v = value(c->type, got), tiny = smallest(c->type);
	if (isnan(want))
		return isnan(v);
	const uint64_t bits = bitsOf(c->type, want);
	if (got == bits || (v == 0 && value(c->type, bits) == 0 && (c->fast || c->op == kTanpi)))   // (tanpi: Metal does not say which zero)
		return true;
	if (c->op == kNextafter)
		return false;   // the neighbour itself, a denormal too
	if (c->type != kHalf && fabs(v) < tiny && fabs(want) < tiny && (v == 0 || value(c->type, bits) == 0))   // flushed
		return c->fast || signbit(v) == signbit(want);
	if (c->op == kCalls)
		return fabs(v - want) <= 2e-5 * fabs(want) + 2e-5;
	return c->op == kTanpi && isfinite(want) && fabs(v - want) <= kTanpiUlps[c->type] * ulp(c->type, want);
}

// The arguments of a case: every pair of the values where such functions go wrong first, then random ones. With fast math only what it
// defines: finite values, no pole, and quotients a float division gets right.
static void prepare(const Case *c, void *in[3])
{
	const int t = c->type, words = kTypes[t].bits;
	gRandom = 0x9e3779b97f4a7c15ull + (uint64_t)c->op * 1000003 + (uint64_t)c->type * 10007 + (uint64_t)c->lanes * 101 + (uint64_t)c->format * 7 + c->fast;
	if (c->op == kPack || c->op == kUnpack) {
		for (int i = 0; i < kCount; i++) {
			if (c->op == kUnpack) {
				static const uint32_t some[] = { 0, ~0u, 0x80808080u, 0x7f7f7f7fu, 0x80008000u, 0x7fff7fffu, 0x81818181u, 0x80018001u, 0x60180601u, 0x9ff7fdffu };
				const uint32_t v = i < 10 ? some[i] : i < 266 ? (uint32_t)(i - 10) * 0x01010101u : (uint32_t)(next64() >> 32);
				store(c->lanes == 3 ? kUshort : kUint, in[0], i, v);
				continue;
			}
			static const double some[] = { 0, -0.0, 1, -1, NAN, INFINITY, -INFINITY, 2, -2, 0.5, -0.5, 1e-7, -1e-7, 0.0031, 0.0032, 65504 };
			const int width = kFormats[c->format].widths[i % 4 % c->lanes], top = (1 << (width - kFormats[c->format].isSigned)) - 1;
			// (each value once in each part; then steps of the format; then any)
			store(t, in[0], i, bitsOf(t, i < 256 ? some[(i / 4 + i % 4 * 5) % 16] : i < 2048 ? (below(2 * top + 1) - top) / (double)top : unit() * 2.5 - 1.25));
		}
		return;
	}
	if (t > kBfloat) {
		for (int j = 0; j < 3; j++)
			for (int i = 0; i < kCount; i++) {
				const uint64_t top = 1ull << (words - 1), some[] = { 0, 1, ~0ull, top, top - 1, top + 1, 2, 7, 8, (uint64_t)words, (uint64_t)words + 1 };
				uint64_t v = i < 11 * 11 ? some[(j == 0 ? i : j == 1 ? i / 11 : i / 11 + i) % 11] : next64() >> below(words);
				if (i >= 2048 && i % 5 == 0 && j)
					v = load(t, in[0], i);   // equal ones
				if ((c->op == kMul24 || c->op == kMad24) && j < 2)   // 24 bits, the sign's above them
					v = t == kInt ? (uint64_t)((int64_t)(v << 40) >> 40) : v & 0xffffff;
				store(t, in[j], i, v);
			}
		return;
	}
	const uint64_t infinite = bitsOf(t, INFINITY), sign = 1ull << (words - 1);
	const uint64_t some[] = { 0, 1, 2, bitsOf(t, smallest(t)) - 1, bitsOf(t, smallest(t)), bitsOf(t, smallest(t)) + 1, infinite - 1, infinite,
		bitsOf(t, NAN), bitsOf(t, 0.25), bitsOf(t, 0.5), bitsOf(t, 0.75), bitsOf(t, 1), bitsOf(t, 1) - 1, bitsOf(t, 1) + 1, bitsOf(t, 1.5),
		bitsOf(t, 2), bitsOf(t, 3), bitsOf(t, 5), bitsOf(t, 5) - 1, bitsOf(t, 10), bitsOf(t, 49), bitsOf(t, 100), bitsOf(t, 1000) };
	enum { kSome = 2 * sizeof some / sizeof *some };   // 48, 2304 pairs
	for (int i = 0; i < kCount; i++) {
		uint64_t x = i < kSome * kSome ? some[i % kSome / 2] | (i % kSome & 1 ? sign : 0) : next64() >> (64 - words);
		uint64_t y = i < kSome * kSome ? some[i / kSome / 2] | (i / kSome & 1 ? sign : 0) : next64() >> (64 - words);
		if (i >= kSome * kSome && i % 3 == 0)
			y = c->op == kNextafter ? x + 1 : bitsOf(t, value(t, x) / (1 + below(300)));   // near a whole quotient
		if (c->op == kTanpi && i % 2)
			x = bitsOf(t, i % 4 == 1 ? unit() * 8 - 4 : (below(65) - 32) * 0.25 * (1 + (below(5) - 2) * 0x1p-9));
		if (c->op == kCalls)
			x = bitsOf(t, 1 + unit() * 40), y = bitsOf(t, 1 + unit() * 28);
		if (c->fast) {
			double a = value(t, x), b = value(t, y);
			const bool large = isnan(a) || isinf(a) || (t != kHalf && fabs(a) < smallest(t));
			if (c->op == kTanpi) {
				if (large || fabs(a - rint(a)) == 0.5)
					a = 0.125;
			} else if (c->op == kNextafter) {
				if (large)
					a = 1;
				if (isnan(b) || isinf(b) || (t != kHalf && fabs(b) < smallest(t)))
					b = 2;
			} else if (c->op != kCalls) {
				if (t == kFloat) {   // whole numbers below 2^11, scaled
					const double scale = ldexp(1, below(9) - 4);
					a = (below(4095) - 2047) * scale, b = (1 + below(i % 2 ? 2047 : 100)) * (i & 4 ? -scale : scale);
				} else if (t == kBfloat) {   // a quotient below 2^15
					b = ldexp(128 + below(128), below(40) - 27) * (i & 4 ? -1 : 1);
					a = b * (i % 16 == 0 ? 1 : i % 16 == 1 ? 1 + below(200) : ldexp(1 + unit(), below(24) - 9));
					a = i & 8 ? -a : a;
				} else {
					a = large ? 7 : a, b = isnan(b) || isinf(b) || b == 0 ? 3 : b;
				}
			}
			x = bitsOf(t, a), y = bitsOf(t, b);
		}
		store(t, in[0], i, x), store(t, in[1], i, y);
	}
}

// How many of the results are wrong, and the first one's place.
static int check(const Case *c, void *const in[3], const void *out, int *first, char *what, size_t size)
{
	int wrong = 0;
	const int t = c->type;
	const bool packs = c->op == kPack, unpacks = c->op == kUnpack;
	const int stride = c->lanes == 3 ? 4 : c->lanes, packed = c->lanes == 3 ? kUshort : kUint;
	for (int i = 0; i < kCount; i++) {
		const int l = i % stride;
		if (l == c->lanes)
			continue;   // the fourth of three is nothing
		bool right;
		double x = 0, y = 0, got = 0, want = 0;
		if (packs || unpacks) {
			int at = 0;
			for (int k = 0; k < l; k++)
				at += kFormats[c->format].widths[k];
			const int width = kFormats[c->format].widths[l];
			const bool isSigned = kFormats[c->format].isSigned, curve = kFormats[c->format].srgb && l < 3;
			const double top = (1 << (width - isSigned)) - 1;
			const uint64_t whole = load(packed, unpacks ? in[0] : out, i / stride);
			const int64_t part = (int64_t)(whole << (64 - at - width)) >> (64 - width);   // sign extended
			const double number = isSigned ? (double)part : (double)(part & ((1 << width) - 1));
			if (unpacks) {
				x = number, want = fmax(number / top, -1), want = curve ? fromSrgb(want) : want;
				got = value(t, load(t, out, i));
				right = got == want || fabs(got - want) <= (t == kHalf ? 1 : curve ? 64 : 2) * ulp(t, want);
			} else {
				x = value(t, load(t, in[0], i)), want = isnan(x) ? 0 : fmin(fmax(x, isSigned ? -1 : 0), 1);
				want = (curve ? toSrgb(want) : want) * top, got = number;
				right = fabs(got - want) <= (curve ? 0.6 : 0.504);   // (the product is a float's)
			}
		} else if (t > kBfloat) {
			const __int128 a = integer(t, load(t, in[0], i)), b = integer(t, load(t, in[1], i)), d = integer(t, load(t, in[2], i));
			const __int128 lo = a < b ? a : b, hi = a < b ? b : a;
			const int bits = kTypes[t].bits, by = (int)(load(t, in[1], i) & (uint64_t)(bits - 1));
			const uint64_t mask = ~0ull >> (64 - bits), u = load(t, in[0], i);
			__int128 r = 0;
			switch (c->op) {
			case kAbs: r = a; break;
			case kRotate: r = by ? (__int128)(u << by | u >> (bits - by)) : (__int128)u; break;
			case kMin3: r = lo < d ? lo : d; break;
			case kMax3: r = hi > d ? hi : d; break;
			case kMedian3: r = d < lo ? lo : d > hi ? hi : d; break;
			case kMul24: r = a * b; break;
			case kMad24: r = a * b + d; break;
			}
			right = load(t, out, i) == ((uint64_t)r & mask);
			x = (double)a, y = (double)b, got = (double)integer(t, load(t, out, i)), want = (double)integer(t, (uint64_t)r & mask);
		} else {
			const uint64_t bits = load(t, out, i);
			x = value(t, load(t, in[0], i)), y = value(t, load(t, in[1], i)), got = value(t, bits), want = expected(c, x, y, false);
			right = isRight(c, bits, want) || (t != kHalf && c->op != kNextafter && isRight(c, bits, expected(c, x, y, true)));
		}
		if (!right && !wrong++) {
			*first = i;
			snprintf(what, size, "%.9g, %.9g: %.9g, not %.9g", x, y, got, want);
		}
	}
	return wrong;
}

static int gCases;
static Case gCase[512];
static void add(int op, int type, int lanes, int format, bool fast) { gCase[gCases++] = (Case){ op, type, lanes, format, fast }; }
static void makeCases(void)
{
	for (int fast = 0; fast < 2; fast++) {
		for (int op = kFmod; op <= kNextafter; op++)
			for (int type = kFloat; type <= (op == kNextafter ? kHalf : kBfloat); type++)   // (Metal has no nextafter of bfloats)
				for (int lanes = 1; lanes <= (op == kRemainder || op == kDivMod ? 1 : 4); lanes++)
					add(op, type, lanes, 0, fast);
	}
	for (int op = kAbs; op <= kMad24; op++)
		for (int type = kChar; type <= kUlong; type++)
			for (int lanes = 1; lanes <= 4; lanes += 3)
				if (op == kAbs ? !kTypes[type].isSigned : op < kMul24 || type == kInt || type == kUint)
					add(op, type, lanes, 0, false);
	for (int op = kPack; op <= kUnpack; op++)
		for (int format = 0; format < (int)(sizeof kFormats / sizeof *kFormats); format++)
			for (int type = kFloat; type <= kHalf; type++)
				add(op, type, kFormats[format].lanes, format, false);
	add(kSize, kUint, 1, 0, false), add(kSize, kUint, 1, 1, false);
	add(kCalls, kFloat, 1, 0, false), add(kCalls, kFloat, 1, 1, false);
}
static void nameOf(const Case *c, char *name, size_t size)
{
	char lanes[4] = "";
	if (c->lanes > 1)
		snprintf(lanes, sizeof lanes, "%d", c->lanes);
	if (c->op == kPack || c->op == kUnpack)
		snprintf(name, size, "%s %s %s%s", kOps[c->op], kFormats[c->format].name, kTypes[c->type].name, lanes);
	else if (c->op >= kSize)
		snprintf(name, size, "%s, %s", kOps[c->op], c->op == kSize ? c->format ? "depth2d_ms_array" : "texture2d_ms_array" :
		                                            c->format ? "without a known end: refused" : "gamma and log_gamma");
	else
		snprintf(name, size, "%s %s%s%s", kOps[c->op], kTypes[c->type].name, lanes, c->fast ? " fast" : "");
}
// The kernel of a case, called k<number>.
static void sourceOf(const Case *c, int number, char *s, size_t size)
{
	char type[16], wide[16], x[32], body[256], in[16], out[16];
	const char *lanes = (const char *[]){ "", "", "2", "3", "4" }[c->lanes];
	snprintf(type, sizeof type, "%s%s", kTypes[c->type].name, lanes);
	snprintf(wide, sizeof wide, "%s%s", c->type == kBfloat ? "float" : kTypes[c->type].name, lanes);   // Metal's functions of a bfloat are float's
	snprintf(in, sizeof in, "%s", type), snprintf(out, sizeof out, "%s", type);
	snprintf(x, sizeof x, "%s(a[i])", wide);
	switch (c->op) {
	case kFmod: case kNextafter: snprintf(body, sizeof body, "r[i] = %s(%s(%s, %s(b[i])));", type, kOps[c->op], x, wide); break;
	case kRemainder:   // as MLX and PyTorch write Python's
		snprintf(body, sizeof body, "%s y = b[i], v = %s(fmod(%s, %s(y))); if (v != 0 && (v < 0) != (y < 0)) v += y; r[i] = v;", type, type, x, wide);
		break;
	case kDivMod:   // the quotient beside it, in c
		snprintf(body, sizeof body, "%s w = a[i], y = b[i], v = %s(fmod(%s(w), %s(y))); if (v != 0 && (v < 0) != (y < 0)) v += y; c[i] = %s(trunc(w / y)); r[i] = v;",
		         type, type, wide, wide, type);
		break;
	case kTanpi: snprintf(body, sizeof body, "r[i] = %s(tanpi(%s));", type, x); break;
	case kAbs: snprintf(body, sizeof body, "r[i] = abs(a[i]);"); break;
	case kRotate: case kMul24: snprintf(body, sizeof body, "r[i] = %s(a[i], b[i]);", kOps[c->op]); break;
	case kMin3: case kMax3: case kMedian3: case kMad24: snprintf(body, sizeof body, "r[i] = %s(a[i], b[i], c[i]);", kOps[c->op]); break;
	case kPack:
		snprintf(out, sizeof out, "%s", c->lanes == 3 ? "ushort" : "uint");
		snprintf(body, sizeof body, "r[i] = pack_%s_to_%s(a[i]);", kTypes[c->type].name, kFormats[c->format].packName);
		break;
	case kUnpack:
		snprintf(in, sizeof in, "%s", c->lanes == 3 ? "ushort" : "uint");
		snprintf(body, sizeof body, "r[i] = unpack_%s_to_%s(a[i]);", kFormats[c->format].name, kTypes[c->type].name);
		break;
	case kSize:
		snprintf(s, size, "kernel void k%d(%s<float, access::read> t [[texture(0)]], device uint *r [[buffer(3)]]) { r[0] = t.get_array_size(); }\n", number,
		         c->format ? "depth2d_ms_array" : "texture2d_ms_array");
		return;
	default:
		snprintf(body, sizeof body, "%s", c->format ? "r[i] = even(a[i], uint(b[i]));" : "r[i] = logGammaOf(a[i]) + gammaOf(b[i]);");
		break;
	}
	snprintf(s, size, "kernel void k%d(device const %s *a [[buffer(0)]], device const %s *b [[buffer(1)]], device %s *c [[buffer(2)]], device %s *r [[buffer(3)]],\n"
	         "	uint i [[thread_position_in_grid]]) { %s }\n", number, in, in, in, out, body);
}
// the end of the CPU's part

@protocol ProbeDevice <MTLDevice>
- (instancetype)initNativeWithAcceleratorPort:(io_service_t)service;
@end

// The device the probe runs on: the driver executable RDNA4_TEST_DRIVER names, loaded by path (nothing has to be installed), else Metal's
// default device.
static id<MTLDevice> openDevice(void)
{
	const char *path = getenv("RDNA4_TEST_DRIVER");
	if (!path)
		return MTLCreateSystemDefaultDevice();
	if (!dlopen(path, RTLD_NOW | RTLD_LOCAL)) {
		fprintf(stderr, "load: %s\n", dlerror());
		return nil;
	}
	Class cls = NSClassFromString(@"RDNA4MTLDevice");
	const char *loadedImage = cls ? class_getImageName(cls) : NULL;
	struct stat requested, loaded;
	if (!loadedImage || stat(path, &requested) || stat(loadedImage, &loaded) || requested.st_dev != loaded.st_dev ||
	    requested.st_ino != loaded.st_ino) {
		fprintf(stderr, "the device class did not come from the requested executable\n");
		return nil;
	}
	io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("RDNA4Accelerator"));
	if (!service) {
		fprintf(stderr, "no RDNA4 accelerator service\n");
		return nil;
	}
	id<MTLDevice> device = [(id<ProbeDevice>)[cls alloc] initNativeWithAcceleratorPort:service];
	IOObjectRelease(service);
	return device;
}

// The library a case's kernel is in: without fast math, with it, and the last few cases' own (the compiler may refuse those).
static int libraryOf(const Case *c) { return c->op >= kSize ? 2 : c->fast; }
static id<MTLLibrary> library(id<MTLDevice> device, int which)
{
	NSMutableString *source = [NSMutableString stringWithFormat:@"#include <metal_stdlib>\nusing namespace metal;\n%s", which == 2 ? kCallsSource : ""];
	for (int n = 0; n < gCases; n++)
		if (libraryOf(&gCase[n]) == which) {
			char text[1024];
			sourceOf(&gCase[n], n, text, sizeof text);
			[source appendFormat:@"%s", text];
		}
	MTLCompileOptions *options = [MTLCompileOptions new];
	options.languageVersion = MTLLanguageVersion3_2;
	options.fastMathEnabled = which == 1;
	NSError *error = nil;
	id<MTLLibrary> made = [device newLibraryWithSource:source options:options error:&error];
	if (!made)
		printf("the kernels do not compile: %s\n", error.localizedDescription.UTF8String);
	return made;
}

int main(int argc, const char **argv)
{
	@autoreleasepool {
		setvbuf(stdout, NULL, _IOLBF, 0);
		makeCases();
		const int from = argc > 1 ? atoi(argv[1]) : 0, to = argc > 2 ? atoi(argv[2]) : argc > 1 ? from : gCases - 1;
		id<MTLDevice> device = openDevice();
		id<MTLCommandQueue> queue = [device newCommandQueue];
		if (!queue) {
			printf("no Metal device\n");
			return 1;
		}
		id<MTLLibrary> libraries[] = { library(device, 0), library(device, 1), library(device, 2) };
		const NSUInteger bytes = kCount * 8;
		id<MTLBuffer> buffers[4];
		for (int i = 0; i < 4; i++)
			buffers[i] = [device newBufferWithLength:bytes options:MTLResourceStorageModeShared];
		int bad = 0, ran = 0;
		for (int n = from < 0 ? 0 : from; n <= to && n < gCases; n++) @autoreleasepool {
			const Case *c = &gCase[n];
			char name[96], what[160] = "";
			nameOf(c, name, sizeof name);
			ran++;
			id<MTLFunction> function = [libraries[libraryOf(c)] newFunctionWithName:[NSString stringWithFormat:@"k%d", n]];
			if (!function) {
				printf("%3d %s: WRONG, no function\n", n, name), bad++;
				continue;
			}
			NSError *error = nil;
			id<MTLComputePipelineState> state = [device newComputePipelineStateWithFunction:function error:&error];
			const bool refused = c->op == kCalls && c->format, only = refused || c->op == kSize;   // only whether there is a pipeline
			if (!state != refused || (refused && !error)) {
				printf("%3d %s: %s\n", n, name, state ? "WRONG, there is a pipeline" : error ? error.localizedDescription.UTF8String : "WRONG, no pipeline and no error");
				bad++;
				continue;
			}
			if (only) {
				printf("%3d %s: ok\n", n, name);
				continue;
			}
			void *in[] = { buffers[0].contents, buffers[1].contents, buffers[2].contents };
			for (int i = 0; i < 4; i++)
				memset(buffers[i].contents, i < 3 ? 0 : 0xa5, bytes);
			prepare(c, in);
			id<MTLCommandBuffer> commands = [queue commandBuffer];
			id<MTLComputeCommandEncoder> encoder = [commands computeCommandEncoder];
			[encoder setComputePipelineState:state];
			for (int i = 0; i < 4; i++)
				[encoder setBuffer:buffers[i] offset:0 atIndex:i];
			[encoder dispatchThreads:MTLSizeMake(kCount / (c->lanes == 3 ? 4 : c->lanes), 1, 1) threadsPerThreadgroup:MTLSizeMake(64, 1, 1)];
			[encoder endEncoding];
			dispatch_semaphore_t done = dispatch_semaphore_create(0);
			[commands addCompletedHandler:^(id<MTLCommandBuffer> b) { (void)b; dispatch_semaphore_signal(done); }];
			[commands commit];
			if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC))) {
				printf("%3d %s: not done after 10 s, stopped here\n", n, name);
				_exit(2);
			}
			int first = 0;
			const int wrong = check(c, in, buffers[3].contents, &first, what, sizeof what);
			if (commands.status != MTLCommandBufferStatusCompleted)
				printf("%3d %s: %s\n", n, name, commands.error.localizedDescription.UTF8String), bad++;
			else if (wrong)
				printf("%3d %s: %d of %d WRONG, the first at %d: %s\n", n, name, wrong, kCount, first, what), bad++;
			else
				printf("%3d %s: ok\n", n, name);
		}
		printf("%d of %d cases wrong\n", bad, ran);
		return bad != 0;
	}
}
