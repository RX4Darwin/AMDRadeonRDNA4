// h264va-test: the slices of VideoToolbox's H.264 pictures found in AppleGVA's structures (src/gpubundle/vcn/avc/RDNA4VASlices.h), laid out
// here as it lays them out. Exit 1 on a failed check.
//
//   c++ -std=c++17 -Isrc/gpubundle/driver test/h264va-test.cpp -o h264va-test
#include "RDNA4VASlices.h"

#include <cstdlib>

static int failures;
static void check(bool ok, const char *what) {
	printf("%s: %s\n", ok ? "ok" : "FAILED", what);
	failures += !ok;
}

int main() {
	// The sizes' array somewhere else than behind the headers' one, as the picture that failed in issue 133 had it.
	uint64_t headers[256] {}, gap[64] {}, infos[256] {};
	(void)gap;
	uint32_t entry[2][3] = { { 9, 0, 0 }, { 6, 9, 0 } };
	uint8_t data[0x2b0] {}, buffer[64] {};
	const uint8_t two[] = { 0, 0, 0, 1, 0x65, 1, 2, 3, 4, 0, 0, 1, 0x65, 7, 8 };
	memcpy(buffer, two, sizeof(two));
	auto put = [&](size_t at, uint64_t v, size_t n) { memcpy(data + at, &v, n); };
	auto set = [&](int32_t count) {
		put(0x278, uint32_t(count), 4);
		put(0x288, reinterpret_cast<uint64_t>(headers), 8);
		put(0x290, reinterpret_cast<uint64_t>(infos), 8);
		infos[0] = reinterpret_cast<uint64_t>(entry[0]), infos[1] = reinterpret_cast<uint64_t>(entry[1]);
	};
	auto read = [](uint64_t p, void *dst, size_t n) { return p >= 0x1000 && p != 0x4f545541a1a1a1a1 && (memcpy(dst, reinterpret_cast<void *>(p), n), true); };
	set(2);
	va::Slices s = va::findSlices(data, buffer, sizeof(buffer), read);
	check(!s.why[0] && s.nals.size() == 2 && s.nals[0] == buffer + 4 && s.sizes[0] == 5 && s.nals[1] == buffer + 12 && s.sizes[1] == 3,
	      "two slices, start codes of 4 and 3 bytes");

	// a second picture while the first is in flight: further on in the ring
	memcpy(buffer + 32, "\0\0\0\1\x41\x55", 6);
	entry[0][0] = 6, entry[0][1] = 32;
	set(1);
	s = va::findSlices(data, buffer, sizeof(buffer), read);
	check(!s.why[0] && s.nals.size() == 1 && s.nals[0] == buffer + 36 && s.sizes[0] == 2 && s.nals[0][0] == 0x41, "a picture that does not start at 0");

	entry[0][1] = 60;
	s = va::findSlices(data, buffer, sizeof(buffer), read);
	check(s.nals.empty() && strstr(s.why, "not in the buffer"), "a slice past the buffer's end refused");
	entry[0][0] = 0xfffffff0, entry[0][1] = 0x20;
	check(va::findSlices(data, buffer, sizeof(buffer), read).nals.empty(), "a size that wraps refused");
	entry[0][0] = 6, entry[0][1] = 20;
	s = va::findSlices(data, buffer, sizeof(buffer), read);
	check(s.nals.empty() && strstr(s.why, "no start code"), "no start code");
	infos[0] = 0x4f545541a1a1a1a1;   // (freed memory's pattern)
	s = va::findSlices(data, buffer, sizeof(buffer), read);
	check(s.nals.empty() && strstr(s.why, "not readable"), "an entry that is not mapped");
	set(0);
	check(va::findSlices(data, buffer, sizeof(buffer), read).why[0], "no slices");
	set(257);
	check(va::findSlices(data, buffer, sizeof(buffer), read).why[0], "more slices than the arrays hold");
	printf("h264va-test: %d failed\n", failures);
	return failures != 0;
}
