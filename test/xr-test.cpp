// xr-test: the extended-range formats' codes to halves and back (src/gpubundle/driver/RDNA4XR.h). Exit 1 on a failed check.
//
//   c++ -std=c++17 -Isrc/gpubundle/driver test/xr-test.cpp -o xr-test
#include "RDNA4XR.h"

#include <stdio.h>

static int failures;
static void check(bool ok, const char *what) {
	printf("%s: %s\n", ok ? "ok" : "FAILED", what);
	failures += !ok;
}

int main() {
	for (int srgb = 0; srgb < 2; srgb++) {
		int back = 0, off = 0, order = 0;
		for (uint32_t c = 0; c < 1024; c++) {
			const uint16_t h = xr::tables(srgb).half[c];
			const double v = (double(c) - 384) / 510, a = fabs(v);
			const double want = !srgb ? v : copysign(a <= 0.04045 ? a / 12.92 : pow((a + 0.055) / 1.055, 2.4), v);
			back += xr::tables(srgb).code[h] != c;
			off += fabs(xr::ofHalf(h) - want) > 0.0005;   // (half the step of a half between 1 and 2, and a little)
			order += c && xr::ofHalf(h) <= xr::ofHalf(xr::tables(srgb).half[c - 1]);
		}
		check(!back, srgb ? "every sRGB code comes back" : "every code comes back");
		check(!off && !order, srgb ? "the sRGB codes' values" : "the codes' values");
	}
	check(xr::tables(false).half[384] == 0 && xr::tables(false).half[894] == 0x3c00 && xr::tables(true).half[894] == 0x3c00, "384 is 0, 894 is 1");
	check(xr::toHalf(65504) == 0x7bff && xr::toHalf(-0.5f) == 0xb800 && xr::toHalf(0x1p-24f) == 1 && xr::toHalf(0x1.fffp-1f) == 0x3c00, "floats as halves");
	const uint16_t far[4] = { 0x7c00 /* inf */, 0xfc00, 0x7e00 /* NaN */, 0x3c00 };
	uint32_t p;
	xr::fromHalves(554, far, &p, 1);
	check(p == (1023u << 20 | 0u << 10 | 384u), "infinities clamped, NaN as 0");

	const uint32_t w30 = 3u << 30 | 894u << 20 | 384u << 10 | 129u;   // red 1, green 0, blue -0.5, the unused bits set
	uint16_t h[4];
	xr::toHalves(554, &w30, h, 1);
	check(h[0] == 0x3c00 && h[1] == 0 && h[2] == 0xb800 && h[3] == 0x3c00, "BGR10_XR: red highest, alpha 1");
	xr::fromHalves(554, h, &p, 1);
	check(p == (w30 & 0x3fffffffu), "and back");
	const uint16_t w40[4] = { 129 << 6, 384 << 6, 894 << 6, 639 << 6 };
	uint16_t q[4];
	xr::toHalves(552, w40, h, 1);
	check(h[0] == 0x3c00 && h[1] == 0 && h[2] == 0xb800 && h[3] == 0x3800, "BGRA10_XR: blue first, codes in the top bits");
	xr::fromHalves(552, h, q, 1);
	check(!memcmp(q, w40, 8), "and back");
	printf("xr-test: %d failed\n", failures);
	return failures != 0;
}
