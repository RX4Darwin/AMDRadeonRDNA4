// RDNA4XR: Metal's extended-range formats (BGR10_XR, BGRA10_XR and their sRGB forms; an IOSurface's w30r, w40a). A channel's 10-bit code c is
// (c - 384) / 510, from -0.753 to 1.253, and of an sRGB form that on the sRGB curve, mirrored below zero. The card has no such format and
// a T# neither bias nor scale, so these textures are RGBA16Float on the card (halves tell all codes apart) and are converted where
// their bytes are seen: replaceRegion:, getBytes:, copies from and to buffers, an IOSurface's rows. On its own for test/xr-test.cpp.
#pragma once

#include <math.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>

namespace xr {

// MTLPixelFormatBGRA10_XR 552, BGRA10_XR_sRGB 553: 64 bits, blue first, each code in the top 10 bits of its 16.
// MTLPixelFormatBGR10_XR 554, BGR10_XR_sRGB 555: 32 bits, blue in the lowest 10, green, red, 2 bits unused; alpha reads 1.
static inline bool is(uint32_t format) { return format >= 552 && format <= 555; }
static inline bool hasAlpha(uint32_t format) { return format == 552 || format == 553; }
static inline uint32_t pixelBytes(uint32_t format) { return hasAlpha(format) ? 8 : 4; }

static inline float ofHalf(uint16_t h) {
	const int e = h >> 10 & 31, m = h & 1023;
	const float v = e == 31 ? (m ? NAN : INFINITY) : e ? ldexpf(static_cast<float>(1024 + m), e - 25) : ldexpf(static_cast<float>(m), -24);
	return h >> 15 ? -v : v;
}

// To the nearest half; for magnitudes below 65504.
static inline uint16_t toHalf(float v) {
	const uint16_t sign = signbit(v) ? 0x8000 : 0;
	const float a = fabsf(v);
	if (a < 0x1p-14f)
		return static_cast<uint16_t>(sign | lrintf(a * 0x1p24f));
	const int e = ilogbf(a);
	return static_cast<uint16_t>(sign | (((e + 15) << 10) + lrintf((ldexpf(a, -e) - 1) * 1024)));   // (a mantissa rounded up to 1024 carries into e)
}

static inline float decode(uint32_t code, bool srgb) {
	const float v = (static_cast<float>(code) - 384) / 510, a = fabsf(v);
	return !srgb ? v : copysignf(a <= 0.04045f ? a / 12.92f : powf((a + 0.055f) / 1.055f, 2.4f), v);
}

static inline uint32_t encode(float v, bool srgb) {
	if (isnan(v))
		v = 0;
	const float a = fmin(fabsf(v), 4.f), s = copysignf(!srgb ? a : a <= 0.0031308f ? a * 12.92f : 1.055f * powf(a, 1 / 2.4f) - 0.055f, v);
	return static_cast<uint32_t>(lrintf(fmin(fmax(s * 510 + 384, 0.f), 1023.f)));
}

struct Tables {
	uint16_t half[1024], code[65536];
	explicit Tables(bool srgb) {
		for (uint32_t c = 0; c < 1024; c++)
			half[c] = toHalf(decode(c, srgb));
		for (uint32_t h = 0; h < 65536; h++)
			code[h] = static_cast<uint16_t>(encode(ofHalf(static_cast<uint16_t>(h)), srgb));
	}
};
static inline const Tables &tables(bool srgb) {
	if (srgb) {
		static const Tables curve(true);
		return curve;
	}
	static const Tables plain(false);
	return plain;
}

// A row of `pixels` as the format stores it into RGBA halves, and back.
static inline void toHalves(uint32_t format, const void *from, uint16_t *to, size_t pixels) {
	const uint16_t *colour = tables(format & 1).half, *alpha = tables(false).half;
	const uint8_t *p = static_cast<const uint8_t *>(from);
	if (!hasAlpha(format)) {
		for (size_t x = 0; x < pixels; x++, to += 4) {
			uint32_t v;
			memcpy(&v, p + 4 * x, 4);
			to[0] = colour[v >> 20 & 1023], to[1] = colour[v >> 10 & 1023], to[2] = colour[v & 1023], to[3] = 0x3c00;
		}
		return;
	}
	for (size_t x = 0; x < pixels; x++, to += 4) {
		uint16_t v[4];
		memcpy(v, p + 8 * x, 8);
		to[0] = colour[v[2] >> 6], to[1] = colour[v[1] >> 6], to[2] = colour[v[0] >> 6], to[3] = alpha[v[3] >> 6];
	}
}
static inline void fromHalves(uint32_t format, const uint16_t *from, void *to, size_t pixels) {
	const uint16_t *colour = tables(format & 1).code, *alpha = tables(false).code;
	uint8_t *p = static_cast<uint8_t *>(to);
	if (!hasAlpha(format)) {
		for (size_t x = 0; x < pixels; x++, from += 4) {
			const uint32_t v = static_cast<uint32_t>(colour[from[0]]) << 20 | static_cast<uint32_t>(colour[from[1]]) << 10 | colour[from[2]];
			memcpy(p + 4 * x, &v, 4);
		}
		return;
	}
	for (size_t x = 0; x < pixels; x++, from += 4) {
		const uint16_t v[4] = {static_cast<uint16_t>(colour[from[2]] << 6), static_cast<uint16_t>(colour[from[1]] << 6),
		                       static_cast<uint16_t>(colour[from[0]] << 6), static_cast<uint16_t>(alpha[from[3]] << 6)};
		memcpy(p + 8 * x, v, 8);
	}
}

} // namespace xr
