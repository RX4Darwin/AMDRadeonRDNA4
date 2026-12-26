// Kernels whose helper functions are called often, call themselves, or keep tables in local arrays, as PyTorch's special functions do
// (igamma, bessel_j1): each pipeline has to come within ten seconds, and what the kernel computes is compared with the CPU's: integers and
// exact fractions bit for bit, the incomplete gamma function and erf with double precision.
//
//   clang -fobjc-arc -O2 test/slow-inline-probe.m -framework Foundation -framework Metal -framework IOKit -o slow-inline-probe
//   RDNA4_TEST_DRIVER=<bundle>/Contents/MacOS/AMDRadeonRDNA4MTLDriver ./slow-inline-probe [first [last]]
// RDNA4_TEST_DRIVER names the driver executable to load by path, without it the probe runs on Metal's default device. One line a case, exit
// code 0 only when none is wrong. Even cases are without fast math, odd ones with it. From kSelf (case 20) on the functions call themselves:
// a translator that does not know those never comes back from them, so they must not be run on one.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <IOKit/IOKitLib.h>
#include <dlfcn.h>
#include <math.h>
#include <objc/runtime.h>
#include <sys/stat.h>
#include <unistd.h>

enum { kCount = 4096 };
enum { kNested, kPointers, kTable, kFloatTable, kPartTable, kChanged, kRefilled, kStructs, kGammaP, kGammaQ,
	   kSelf, kErf = kSelf, kEven, kPastTwo, kTwoCalls, kHalving, kOps };
static const char *const kNames[kOps] = { "nested helpers, 243 calls", "pointers to thread memory", "int[25][25] table", "float[25][25] table, eight calls",
	"uchar[200] table, partly given", "table changed after filling", "table filled again in a loop", "table of structs", "incomplete gamma P",
	"incomplete gamma Q, half", "erf, calls itself below 0", "even function of halves", "calls itself above 2", "two calls of itself",
	"calls itself with half the value" };

// The kernels: r[i] of a[i], b[i] (floats) and n[i] (an integer).
static NSString *const kHead = @"#include <metal_stdlib>\nusing namespace metal;\n"
	"#define KERNEL(name, ...) kernel void name(device const float *a [[buffer(0)]], device const float *b [[buffer(1)]], \\\n"
	"	device const uint *n [[buffer(2)]], device uint *r [[buffer(3)]], uint i [[thread_position_in_grid]]) { __VA_ARGS__ }\n";
static NSString *const kSource = @
	"static uint mix0(uint x, uint k) { return ((x ^ k) * 0x01000193u) ^ (x >> 15); }\n"
	"static uint mix1(uint x, uint k) { x = mix0(x, k); x = mix0(x, k + 1); return mix0(x, k + 2) + 1; }\n"
	"static uint mix2(uint x, uint k) { x = mix1(x, k); x = mix1(x, k + 3); return mix1(x, k + 6) + 2; }\n"
	"static uint mix3(uint x, uint k) { x = mix2(x, k); x = mix2(x, k + 9); return mix2(x, k + 18) + 3; }\n"
	"static uint mix4(uint x, uint k) { x = mix3(x, k); x = mix3(x, k + 27); return mix3(x, k + 54) + 4; }\n"
	"KERNEL(k0, uint x = mix4(n[i], 0); x = mix4(x, 81); r[i] = mix4(x, 162);)\n"

	"static void turn(thread uint *s, thread uint &last, uint by) { last = s[0]; for (uint k = 0; k < 7; k++) s[k] = s[k + 1] + by; s[7] = last; }\n"
	"static uint gather(thread const uint *s, uint count) { uint sum = 0; for (uint k = 0; k < count; k++) sum = sum * 31 + s[k]; return sum; }\n"
	"KERNEL(k1, uint s[8]; uint last = 0; for (uint k = 0; k < 8; k++) s[k] = n[i] + k * k; for (uint k = 0; k < (n[i] & 15); k++) turn(s, last, k);\n"
	"	r[i] = gather(s, 8) ^ last ^ gather(s + (n[i] & 3), 3);)\n"

	"static uint tableAt(uint row, uint column) { const int t[25][25] = TABLE; return uint(t[row][column]); }\n"
	"KERNEL(k2, uint sum = 0; for (uint k = 0; k < 25; k++) sum = sum * 3 + tableAt(k, (n[i] + k) % 25); r[i] = sum + tableAt(n[i] % 25, n[i] / 25 % 25);)\n"

	"static float polynomial(uint row, float x) { const float t[25][25] = FTABLE; float y = 0; for (uint k = 0; k < 25; k++) y += t[row][k] * x; return y; }\n"
	"KERNEL(k3, float y = 0; uint m = n[i]; y += polynomial(m % 25, 1.0f); if (m & 32) y += polynomial((m + 1) % 25, 2.0f); y -= polynomial((m + 2) % 25, 0.5f);\n"
	"	if (m & 64) y += polynomial((m + 3) % 25, 4.0f); y += polynomial((m + 5) % 25, 1.0f); y -= polynomial((m + 7) % 25, 2.0f);\n"
	"	y += polynomial((m + 11) % 25, 0.25f); if (m & 128) y -= polynomial((m + 13) % 25, 1.0f); r[i] = as_type<uint>(y);)\n"

	"KERNEL(k4, const uchar t[200] = {7, 1, 8, 2, 8, 1, 8, 2, 8, 4, 5, 9, 0, 4, 5, 2, 3, 5, 3, 6, 0, 2, 8, 7, 4, 7, 1, 3, 5, 2, 6, 6, 2, 4, 9, 7, 7, 5, 7, 2};\n"
	"	r[i] = t[n[i] % 200] | t[n[i] % 41] << 8 | t[39 - n[i] % 40] << 16;)\n"

	"KERNEL(k5, int t[25][25] = TABLE; t[n[i] % 25][3] = 1000; t[4][n[i] % 25] += 5; uint sum = 0; for (uint k = 0; k < 25; k++) sum = sum * 3 + uint(t[k][(n[i] + k) % 25]);\n"
	"	r[i] = sum;)\n"

	"KERNEL(k6, uint sum = 0; for (uint k = 0; k < (n[i] & 7); k++) { int t[25][25] = TABLE; sum = sum * 5 + uint(t[(n[i] + k) % 25][(n[i] >> 3) % 25]); } r[i] = sum;)\n"

	"struct Entry { int count; short2 at; half scale; };\n"
	"KERNEL(k7, const Entry t[20] = ENTRIES; Entry e = t[n[i] % 20]; r[i] = uint(e.count + e.at.x * 7 + e.at.y * 49 + int(e.scale * 4.0h)) + uint(t[n[i] / 20 % 20].at.y);)\n"

	// Gamma(a, x) in the usual two ways: the series below a + 1, the continued fraction (Lentz) from there on.
	"static float logGammaOf(float a) { float p = 1; for (int k = 0; k < 8 && a < 8; k++) { p *= a; a += 1; } const float v = 1 / (a * a);\n"
	"	return (a - 0.5f) * log(a) - a + 0.918938533f + (1.0f / 12 - v * (1.0f / 360 - v * (1.0f / 1260))) / a - log(p); }\n"
	"static float front(float a, float x) { return exp(a * log(x) - x - logGammaOf(a)); }\n"
	"static float series(float a, float x) { float term = 1 / a, sum = term; for (int k = 1; k < 200; k++) { term *= x / (a + k); sum += term;\n"
	"	if (term < sum * 1e-8f) break; } return front(a, x) * sum; }\n"
	"static float fraction(float a, float x) { float b = x + 1 - a, c = 1e30f, d = 1 / b, h = d; for (int k = 1; k < 200; k++) { const float an = -k * (k - a); b += 2;\n"
	"	d = 1 / (an * d + b); c = b + an / c; const float by = d * c; h *= by; if (abs(by - 1) < 1e-7f) break; } return front(a, x) * h; }\n"
	"static float gammaP(float a, float x) { return x < a + 1 ? series(a, x) : 1 - fraction(a, x); }\n"
	"static float gammaQ(float a, float x) { return x < a + 1 ? 1 - series(a, x) : fraction(a, x); }\n"
	"KERNEL(k8, r[i] = as_type<uint>(gammaP(a[i], b[i]));)\n"
	"KERNEL(k9, r[i] = as_type<uint>(float(half(gammaQ(float(half(a[i])), float(half(b[i]))))));)\n";
static NSString *const kSelfSource = @
	"static float erfOf(float x) { if (x < 0) return -erfOf(-x); if (x > 4) return 1; float term = 1, sum = 1;\n"
	"	for (int k = 1; k < 90; k++) { term *= 2 * x * x / (2 * k + 1); sum += term; } return 1.12837917f * x * exp(-x * x) * sum; }\n"
	"KERNEL(k10, r[i] = as_type<uint>(erfOf(a[i] - 15.0f + b[i] * 0.125f));)\n"
	"static half evenOf(half x) { if (x < 0) return evenOf(-x); return half(int(x)) * 0.5h + 3.0h; }\n"
	"KERNEL(k11, r[i] = uint(evenOf(half(int(n[i] % 1001) - 500)) * 2.0h);)\n"
	"static float pastTwo(float x) { if (x > 2.0f) return 1.0f + pastTwo(-x); return x * 0.5f; }\n"
	"KERNEL(k12, r[i] = as_type<uint>(pastTwo(float(int(n[i] % 65) - 32) * 0.25f));)\n"
	"static float twoCalls(float x, uint m) { if (x < 0) { if (m & 1) return 3.0f - twoCalls(-x, m >> 1); return 5.0f - twoCalls(-x, m >> 2); } return x + float(m & 7); }\n"
	"KERNEL(k13, r[i] = as_type<uint>(twoCalls(float(int(n[i] % 65) - 32), n[i] >> 7));)\n";
static NSString *const kHalvingSource = @
	"static float halving(float x) { if (x > 1.0f) return halving(x * 0.5f) + 3.0f; return x; }\n"
	"KERNEL(k14, r[i] = as_type<uint>(halving(float(n[i] % 1000)));)\n";

static int tableEntry(uint32_t row, uint32_t column) { return (int)(row * 7919 + column * 104729) % 2003 - 1000; }
typedef struct { int count, x, y; double scale; } Entry;
static Entry entryAt(uint32_t k) { return (Entry){ (int)(k * k) - 90, 3 - (int)k, (int)(k * 37 % 41), k * 0.25 }; }

static NSString *tables(void)
{
	NSMutableString *s = [NSMutableString stringWithString:@"#define TABLE {"], *f = [NSMutableString stringWithString:@"\n#define FTABLE {"];
	for (uint32_t k = 0; k < 25; k++) {
		[s appendString:@"{"], [f appendString:@"{"];
		for (uint32_t c = 0; c < 25; c++)
			[s appendFormat:@"%d,", tableEntry(k, c)], [f appendFormat:@"%.3ff,", tableEntry(k, c) / 8.0];
		[s appendString:@"},"], [f appendString:@"},"];
	}
	[s appendFormat:@"}%@}\n#define ENTRIES {", f];
	for (uint32_t k = 0; k < 20; k++) {
		const Entry e = entryAt(k);
		[s appendFormat:@"{%d, short2(%d, %d), %.2fh},", e.count, e.x, e.y, e.scale];
	}
	[s appendString:@"}\n"];
	return s;
}

static float asFloat(uint32_t bits) { float f; memcpy(&f, &bits, 4); return f; }
static uint32_t bitsOf(float f) { uint32_t u; memcpy(&u, &f, 4); return u; }

static double polynomialOf(uint32_t row, double x)
{
	int sum = 0;
	for (uint32_t k = 0; k < 25; k++)
		sum += tableEntry(row, k);
	return sum * x / 8;
}

// P(a, x), or 1 - P: the series alone, all its terms positive. `off`: how far a float may be from it. Each step of the exponent
// a log x - x - log Gamma(a) rounds by up to 2^-24 of its size (the logarithms by some ulp of their own), which the exponential makes the
// result's relative error, eight steps at most; the sum's or the fraction's are 64 ulp more. The part worked out is P below a + 1 and 1 - P
// from there on; the other is 1 less it.
static double gammaPart(double a, double x, bool upper, double *off)
{
	double term = 1 / a, sum = term;
	for (int k = 1; k < 2000 && term > sum * 1e-18; k++)
		sum += term *= x / (a + k);
	const double p = exp(a * log(x) - x - lgamma(a)) * sum, big = a < 8 ? 8 : a;
	const double size = a * (1 + fabs(log(x))) + x + big * (1 + log(big)) + fabs(lgamma(a));
	*off = 0x1p-24 * (2 + (8 * size + 64) * (x < a + 1 ? p : 1 - p));
	return upper ? 1 - p : p;
}

static uint32_t mixOf(uint32_t x)
{
	for (uint32_t k = 0; k < 243; k++) {
		x = ((x ^ k) * 0x01000193u) ^ (x >> 15);
		for (uint32_t level = 1, calls = 3; level <= 4; level++, calls *= 3)   // what each finished helper adds
			if ((k + 1) % calls == 0)
				x += level;
	}
	return x;
}

// What the kernel should give for these inputs: its bits, or a value and how far off it may be (> 0).
static uint32_t expected(int op, float a, float b, uint32_t n, double *value, double *off)
{
	uint32_t sum = 0;
	*off = 0;
	switch (op) {
	case kNested:
		return mixOf(n);
	case kPointers: {
		uint32_t s[8], last = 0, first = 0, second = 0;
		for (uint32_t k = 0; k < 8; k++)
			s[k] = n + k * k;
		for (uint32_t k = 0; k < (n & 15); k++) {
			last = s[0];
			for (int j = 0; j < 7; j++)
				s[j] = s[j + 1] + k;
			s[7] = last;
		}
		for (int k = 0; k < 8; k++)
			first = first * 31 + s[k];
		for (int k = 0; k < 3; k++)
			second = second * 31 + s[(n & 3) + k];
		return first ^ last ^ second;
	}
	case kTable:
		for (uint32_t k = 0; k < 25; k++)
			sum = sum * 3 + (uint32_t)tableEntry(k, (n + k) % 25);
		return sum + (uint32_t)tableEntry(n % 25, n / 25 % 25);
	case kFloatTable: {
		double y = polynomialOf(n % 25, 1) - polynomialOf((n + 2) % 25, 0.5) + polynomialOf((n + 5) % 25, 1) - polynomialOf((n + 7) % 25, 2) +
		           polynomialOf((n + 11) % 25, 0.25);
		y += n & 32 ? polynomialOf((n + 1) % 25, 2) : 0;
		y += n & 64 ? polynomialOf((n + 3) % 25, 4) : 0;
		y -= n & 128 ? polynomialOf((n + 13) % 25, 1) : 0;
		return bitsOf((float)y);
	}
	case kPartTable: {
		static const char digits[] = "7182818284590452353602874713526624977572";
		const uint32_t at[] = { n % 200, n % 41, 39 - n % 40 };
		for (int k = 0; k < 3; k++)
			sum |= (at[k] < 40 ? (uint32_t)(digits[at[k]] - '0') : 0) << 8 * k;
		return sum;
	}
	case kChanged:
		for (uint32_t k = 0; k < 25; k++) {
			const uint32_t c = (n + k) % 25;
			sum = sum * 3 + (uint32_t)((c == 3 && k == n % 25 ? 1000 : tableEntry(k, c)) + (k == 4 && c == n % 25 ? 5 : 0));
		}
		return sum;
	case kRefilled:
		for (uint32_t k = 0; k < (n & 7); k++)
			sum = sum * 5 + (uint32_t)tableEntry((n + k) % 25, (n >> 3) % 25);
		return sum;
	case kStructs: {
		const Entry e = entryAt(n % 20);
		return (uint32_t)(e.count + e.x * 7 + e.y * 49 + (int)(e.scale * 4)) + (uint32_t)entryAt(n / 20 % 20).y;
	}
	case kGammaP:
		*value = gammaPart(a, b, false, off);
		return 0;
	case kGammaQ:   // (the inputs are halves already; then the result rounded to one: 2^-11 of it, or half its smallest step)
		*value = gammaPart(a, b, true, off);
		*off += fmax(*value * 0x1p-11, 0x1p-25) * 1.001;
		if (*value < 0x1p-14)   // (a denormal half: may be flushed)
			*off = 0x1p-14;
		return 0;
	case kErf: {
		const double x = (float)((float)(a - 15.0f) + b * 0.125f);
		*value = erf(x);
		*off = 0x1p-24 * ((8 * x * x + 160) * fabs(*value) + 1);   // (90 sums and products, and the exponential's x * x)
		return 0;
	}
	case kEven:
		return (uint32_t)(abs((int)(n % 1001) - 500) + 6);
	case kPastTwo: {
		const float x = ((int)(n % 65) - 32) * 0.25f;
		return bitsOf(x > 2 ? 1 - x / 2 : x / 2);
	}
	case kTwoCalls: {
		const int x = (int)(n % 65) - 32;
		const uint32_t m = n >> 7;
		return bitsOf(x >= 0 ? x + (int)(m & 7) : m & 1 ? 3 + x - (int)(m >> 1 & 7) : 5 + x - (int)(m >> 2 & 7));
	}
	default: {
		float x = n % 1000, more = 0;
		for (; x > 1; x /= 2)
			more += 3;
		*value = x + more;   // (3 at a time from the inside: a few sums, each rounded)
		*off = 1e-5;
		return 0;
	}
	}
}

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

static void tooLong(int s)
{
	(void)s;
	static const char what[] = "not done after 10 s, stopped here\n";
	write(1, what, sizeof what - 1);
	_exit(2);
}

int main(int argc, const char **argv)
{
	@autoreleasepool {
		setvbuf(stdout, NULL, _IOLBF, 0);
		const int from = argc > 1 ? atoi(argv[1]) : 0, to = argc > 2 ? atoi(argv[2]) : argc > 1 ? from : 2 * kOps - 1;
		if (argc > 1 && !strcmp(argv[1], "-source")) {   // (to translate the kernels without a card)
			printf("%s%s%s%s%s", kHead.UTF8String, tables().UTF8String, kSource.UTF8String, kSelfSource.UTF8String, kHalvingSource.UTF8String);
			return 0;
		}
		id<MTLDevice> device = openDevice();
		id<MTLCommandQueue> queue = [device newCommandQueue];
		if (!queue) {
			printf("no Metal device\n");
			return 1;
		}
		id<MTLBuffer> buffers[4];
		for (int i = 0; i < 4; i++)
			buffers[i] = [device newBufferWithLength:kCount * 4 options:MTLResourceStorageModeShared];
		float *a = buffers[0].contents, *b = buffers[1].contents;
		uint32_t *n = buffers[2].contents, *r = buffers[3].contents, seed = 1;
		for (int i = 0; i < kCount; i++) {
			seed = seed * 1664525 + 1013904223;
			a[i] = ((seed >> 8) % 1920 + 4) / 64.0f;    // 1/16 to 30, both halves too
			n[i] = seed >> 11;
			seed = seed * 1664525 + 1013904223;
			b[i] = ((seed >> 8) % 1024 + 1) * (i & 1 ? 1 / 16.0f : 1 / 128.0f);   // to 64 or 8
		}
		signal(SIGALRM, tooLong);
		int bad = 0, ran = 0, skipped = 0;
		for (int c = from < 0 ? 0 : from; c <= to && c < 2 * kOps; c++) @autoreleasepool {
			const int op = c / 2;
			ran++;
			printf("%2d %s%s: ", c, kNames[op], c & 1 ? ", fast math" : "");
			fflush(stdout);
			MTLCompileOptions *options = [MTLCompileOptions new];
			options.fastMathEnabled = c & 1;
			NSError *error = nil;
			NSString *source = [NSString stringWithFormat:@"%@%@%@", kHead, tables(), op < kSelf ? kSource : op < kHalving ? kSelfSource : kHalvingSource];
			id<MTLFunction> function = [[device newLibraryWithSource:source options:options error:&error] newFunctionWithName:[NSString stringWithFormat:@"k%d", op]];
			if (!function) {
				printf("WRONG, no function: %s\n", error.localizedDescription.UTF8String), bad++;
				continue;
			}
			alarm(10);
			const CFAbsoluteTime start = CFAbsoluteTimeGetCurrent();
			error = nil;
			id<MTLComputePipelineState> state = [device newComputePipelineStateWithFunction:function error:&error];
			const double ms = (CFAbsoluteTimeGetCurrent() - start) * 1e3;
			if (!state) {
				// (a depth known only at run time: refused with a reason, unless Metal's compiler made a loop of it)
				const bool refused = op == kHalving && error.localizedDescription.length;
				// (these arrays stay in scratch memory, which a kext without RDNA4_FLAG_SCRATCH does not give a kernel)
				if ((op == 4 || op == 5 || op == 7) && [error.localizedDescription containsString:@"bytes of scratch memory (a local array"]) {
					printf("skipped, the kext runs no kernels with scratch memory\n"), skipped++;
					alarm(0);
					continue;
				}
				printf("%sno pipeline after %.0f ms: %s\n", refused ? "ok, " : "WRONG, ", ms, error.localizedDescription.UTF8String), bad += !refused;
				alarm(0);
				continue;
			}
			memset(r, 0xa5, kCount * 4);
			id<MTLCommandBuffer> commands = [queue commandBuffer];
			id<MTLComputeCommandEncoder> encoder = [commands computeCommandEncoder];
			[encoder setComputePipelineState:state];
			for (int i = 0; i < 4; i++)
				[encoder setBuffer:buffers[i] offset:0 atIndex:i];
			[encoder dispatchThreads:MTLSizeMake(kCount, 1, 1) threadsPerThreadgroup:MTLSizeMake(64, 1, 1)];
			[encoder endEncoding];
			[commands commit];
			[commands waitUntilCompleted];
			alarm(0);
			if (commands.status != MTLCommandBufferStatusCompleted) {
				printf("WRONG, %s\n", commands.error.localizedDescription.UTF8String), bad++;
				continue;
			}
			int wrong = 0, first = -1;
			double worst = 0;   // of what is allowed
			for (int i = 0; i < kCount; i++) {
				double value = 0, off = 0;
				const uint32_t want = expected(op, a[i], b[i], n[i], &value, &off);
				const double part = off > 0 ? fabs(asFloat(r[i]) - value) / off : r[i] == want || (op > kSelf && asFloat(r[i]) == asFloat(want)) ? 0 : INFINITY;
				if (!(part <= 1) && !wrong++)
					first = i;
				worst = fmax(worst, part);
			}
			if (wrong) {
				double value = 0, off = 0;
				const uint32_t want = expected(op, a[first], b[first], n[first], &value, &off);
				printf("%d of %d WRONG, the first at %d (a %g, b %g, n %u): 0x%08x (%.9g), expected ", wrong, kCount, first, a[first], b[first], n[first], r[first],
				       asFloat(r[first]));
				off > 0 ? printf("%.9g +- %.3g\n", value, off) : printf("0x%08x (%.9g)\n", want, asFloat(want));
				bad++;
			} else if (worst > 0) {
				printf("ok, pipeline %.0f ms, error up to %.2f of what is allowed\n", ms, worst);
			} else {
				printf("ok, pipeline %.0f ms\n", ms);
			}
		}
		printf("%d of %d cases wrong, %d skipped\n", bad, ran, skipped);
		return bad != 0;
	}
}
