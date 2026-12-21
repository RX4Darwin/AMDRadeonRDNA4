//
//  pcibar.hpp
//  AMDRadeonRDNA4
//
//  The full VRAM BAR (OpenCore ResizeAppleGpuBars = -1). Apple's IOPCIConfigurator::probeBaseAddressRegister caps a BAR at
//  1 GiB (IOPCIConfigurator.cpp: `if (size > MAX_BAR_SIZE)` with MAX_BAR_SIZE 1 GiB): a larger 64-bit BAR is cut to its low
//  32 bits and its upper register probed as a BAR of its own, so the card's 16 GiB BAR0 was lost (no desktop, 2026-11-24).
//  The compiled function tests the cap as `cmp rax, 0x40000001` (48 3d 01 00 00 40) in two places (IOPCIFamily of macOS
//  26.5.2 and 26.6.2); pcibar.cpp makes both constants -1, so no size is above the cap.
//

#ifndef RDNA4PciBar_hpp
#define RDNA4PciBar_hpp

#include <stddef.h>
#include <stdint.h>

// How far into the probe function the cap is looked for (it is 0x45c bytes long in macOS 26).
constexpr size_t kPciBarProbeScan = 0x600;

// The offsets of the 32-bit cap constant in the probe function's first `len` bytes, when it holds exactly two
// `cmp rax, 0x40000001` and starts with a frame push (`push rbp; mov rbp, rsp`); otherwise false.
inline bool pciBarCapSites(const uint8_t *fn, size_t len, size_t sites[2])
{
	static const uint8_t prologue[] = { 0x55, 0x48, 0x89, 0xe5 }, cmp[] = { 0x48, 0x3d, 0x01, 0x00, 0x00, 0x40 };
	if (len < sizeof prologue)
		return false;
	for (size_t i = 0; i < sizeof prologue; i++)
		if (fn[i] != prologue[i])
			return false;
	size_t n = 0;
	for (size_t at = 0; at + sizeof cmp <= len; at++) {
		size_t i = 0;
		while (i < sizeof cmp && fn[at + i] == cmp[i])
			i++;
		if (i < sizeof cmp)
			continue;
		if (n == 2)
			return false;
		sites[n++] = at + 2;
	}
	return n == 2;
}

#ifdef KERNEL
// From the kext's start, before PCI configuration: lift the cap if IOPCIFamily's probe function is found and as expected.
void pciBarCompatStart();
// What it did, for the log: "patched", "off", "too late", "not found", ...
const char *pciBarCompatStatus();
#endif

#endif
