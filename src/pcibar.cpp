//
//  pcibar.cpp
//  AMDRadeonRDNA4
//
//  Lifts IOPCIFamily's 1 GiB BAR cap (see pcibar.hpp) from the kext's start, which runs before PCI configuration (0.30 s
//  against 0.53 s on the rig). The probe function is found by its symbol in IOPCIFamily's running image; nothing is
//  written unless its bytes are as expected, and not once PCI devices exist. rdna4-rebar=0 turns it off.
//

#include <IOKit/IOLib.h>
#include <IOKit/pci/IOPCIDevice.h>
#include <i386/machine_routines.h>
#include <mach/kmod.h>
#include <pexpert/pexpert.h>
#include <string.h>

#include "machsym.hpp"
#include "pcibar.hpp"

namespace {

const char *gStatus = "not run";

// Writes into read-only kernel text: interrupts off and CR0.WP cleared only around the stores.
void writeText(uint8_t *dst, const uint8_t *src, size_t len)
{
	const boolean_t ints = ml_set_interrupts_enabled(FALSE);
	uint64_t cr0;
	__asm__ volatile("movq %%cr0, %0" : "=r"(cr0));
	__asm__ volatile("movq %0, %%cr0" : : "r"(cr0 & ~(1ull << 16)) : "memory");
	for (size_t i = 0; i < len; i++)
		reinterpret_cast<volatile uint8_t *>(dst)[i] = src[i];
	__asm__ volatile("movq %0, %%cr0" : : "r"(cr0) : "memory");
	ml_set_interrupts_enabled(ints);
}

uint64_t iopciHeader()
{
	auto **kmods = reinterpret_cast<kmod_info_t **>(MachSym::findRunning(MachSym::kernelHeader(), "_kmod"));
	for (kmod_info_t *k = kmods ? *kmods : nullptr; k; k = k->next)
		if (!strncmp(k->name, "com.apple.iokit.IOPCIFamily", sizeof k->name))
			return k->address;
	return 0;
}

}  // namespace

void pciBarCompatStart()
{
	uint32_t on = 1;
	if (PE_parse_boot_argn("rdna4-rebar", &on, sizeof on) && !on) {
		gStatus = "off (rdna4-rebar=0)";
		return;
	}
	if (IOPCIDevice::metaClass->getInstanceCount()) {   // probed already: a later re-probe must not differ from the first
		gStatus = "too late (PCI devices exist)";
		return;
	}
	const uint64_t header = iopciHeader();
	auto *fn = reinterpret_cast<uint8_t *>(
	    header ? MachSym::findRunning(header, "__ZN17IOPCIConfigurator24probeBaseAddressRegisterEP16IOPCIConfigEntryjj") : 0);
	size_t sites[2];
	if (!fn || !pciBarCapSites(fn, kPciBarProbeScan, sites)) {
		gStatus = fn ? "not patched (probe function not as expected)" : "not patched (probe function not found)";
		IOLog("AMDRadeonRDNA4: pcibar: %s: a BAR above 1 GiB will be lost\n", gStatus);
		return;
	}
	static const uint8_t noCap[4] = { 0xff, 0xff, 0xff, 0xff };   // cmp rax, -1: every size is below it
	for (size_t s : sites)
		writeText(fn + s, noCap, sizeof noCap);
	gStatus = "patched";
	IOLog("AMDRadeonRDNA4: pcibar: IOPCIFamily's 1 GiB BAR cap lifted (+0x%zx, +0x%zx)\n", sites[0], sites[1]);
}

const char *pciBarCompatStatus() { return gStatus; }
