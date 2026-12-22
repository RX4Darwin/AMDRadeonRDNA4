// RDNA4VASlices: where the slices of a picture of VideoToolbox's H.264 (GVA) decoder are (docs/avd-interface.md "H.264"). On its own for
// test/h264va-test.cpp.
#pragma once

#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <vector>

namespace va {

struct Slices {
	std::vector<const uint8_t *> nals;   // behind their start codes
	std::vector<size_t> sizes;
	char why[160];                       // the first slice not taken and why ("": all of them were)
};

// The decode data's slice count is at +0x278; +0x290 points to an array of pointers, one a slice, each to {u32 its size with the start
// code, u32 its offset in the bitstream buffer, u32 its header's bits}. The buffer is a ring that starts again at 0 only when it is empty:
// a picture that comes while another is in flight lies further on. (The array was taken to lie 0x800 bytes behind the slice headers' at
// +0x288, as the allocator mostly places it: one picture of the pool's 8 failed each time round where it did not, issue 133.)
// `read(address, dst, n)`: AppleGVA's memory, false where none is mapped.
template <typename Read>
Slices findSlices(const uint8_t *data, const uint8_t *bitstream, size_t bitstreamBytes, Read read) {
	Slices out {};
	int32_t count;
	uint64_t infos;
	memcpy(&count, data + 0x278, 4);
	memcpy(&infos, data + 0x290, 8);
	if (count < 1 || count > 256)   // (the arrays hold 256)
		snprintf(out.why, sizeof(out.why), "%d slices", count);
	for (int32_t k = 0; !out.why[0] && k < count; k++) {
		uint64_t info = 0;
		uint32_t where[2] = {};   // size, offset
		if (!read(infos + 8 * uint64_t(k), &info, sizeof(info)) || !read(info, where, sizeof(where))) {
			snprintf(out.why, sizeof(out.why), "slice %d of %d: its size is not readable (array 0x%llx, entry 0x%llx)", k, count,
			         static_cast<unsigned long long>(infos), static_cast<unsigned long long>(info));
		} else if (where[0] <= 4 || where[0] > bitstreamBytes || where[1] > bitstreamBytes - where[0]) {
			snprintf(out.why, sizeof(out.why), "slice %d of %d: %u bytes at %u, not in the buffer of %zu", k, count, where[0], where[1], bitstreamBytes);
		} else {
			const uint8_t *nal = bitstream + where[1];
			size_t zeros = 0;   // its start code: 00 00 01 or 00 00 00 01
			while (zeros < 3 && nal[zeros] == 0)
				zeros++;
			if (zeros < 2 || nal[zeros] != 1) {
				snprintf(out.why, sizeof(out.why), "slice %d of %d: no start code at %u (%02x %02x %02x %02x), %u bytes", k, count, where[1], nal[0],
				         nal[1], nal[2], nal[3], where[0]);
			} else {
				out.nals.push_back(nal + zeros + 1);
				out.sizes.push_back(where[0] - zeros - 1);
			}
		}
	}
	return out;
}

} // namespace va
