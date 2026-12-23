//
//  pagewalk.hpp
//  AMDRadeonRDNA4
//
//  Whether an x86-64 address space maps any 4 KiB page of a range, read from its page tables a table at a time. The kernel's own
//  pmap_is_empty walks down from the top for every page: 195 us for 64 MiB, where a model's weights are gigabytes (RDNA4Compute::rtHostTouched).
//

#pragma once

#include <stdint.h>

// `root`: the top table's physical address (CR3; its low 12 bits are ignored). `table(phys)`: the 512 entries of the table there, or nullptr
// (then the answer is true: not known to be unmapped).
template <typename Table> inline bool pagesMapped(uint64_t root, uint64_t from, uint64_t to, Table table)
{
	constexpr uint64_t kPresent = 1, kLarge = 1 << 7, kAddress = 0x000ffffffffff000ull;
	for (uint64_t at = from; at < to;) {
		uint64_t phys = root & kAddress;
		uint32_t shift = 39;
		for (;; shift -= 9) {   // down to the page table (shift 12) or to a level with nothing below it
			const uint64_t *t = table(phys);
			if (!t)
				return true;
			if (shift == 12) {
				uint64_t any = 0;
				const uint32_t first = at >> 12 & 511;
				const uint64_t left = (to - at + 4095) >> 12;
				const uint32_t end = first + left < 512 ? static_cast<uint32_t>(first + left) : 512;
				for (uint32_t i = first; i < end; i++)
					any |= t[i];
				if (any & kPresent)
					return true;
				shift = 21;
				break;
			}
			const uint64_t entry = t[at >> shift & 511];
			if (!(entry & kPresent))
				break;
			if (shift != 39 && (entry & kLarge))
				return true;
			phys = entry & kAddress;
		}
		at = ((at >> shift) + 1) << shift;   // the next entry of the level reached
	}
	return false;
}
