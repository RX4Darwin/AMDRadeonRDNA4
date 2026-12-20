//
//  machsym.cpp
//  AMDRadeonRDNA4
//
//  See machsym.hpp. The way to the running kernel's header and its symbols follows Lilu's kern_mach.cpp
//  (MachInfo::findKernelBase, kcGetRunningAddresses, solveSymbol; BSD 3-Clause, vit9696, Contents/Resources/LICENSE.Lilu).
//

#include "machsym.hpp"

#include <string.h>

namespace {

// The Mach-O records read here, written out so the host build needs no SDK header.
constexpr uint32_t kMagic64 = 0xfeedfacf;
[[maybe_unused]] constexpr uint32_t kFileset = 0xc;            // MH_FILESET
constexpr uint32_t kSegment64 = 0x19;         // LC_SEGMENT_64
constexpr uint32_t kSymtab = 0x2;             // LC_SYMTAB
constexpr uint8_t kStab = 0xe0, kType = 0x0e, kUndefined = 0x0;
constexpr uint32_t kMaxCommandBytes = 1u << 20;

struct Header { uint32_t magic, cputype, cpusubtype, filetype, ncmds, sizeofcmds, flags, reserved; };
struct Command { uint32_t cmd, cmdsize; };
struct Segment { uint32_t cmd, cmdsize; char segname[16]; uint64_t vmaddr, vmsize, fileoff, filesize; uint32_t maxprot, initprot, nsects, flags; };
struct Symtab { uint32_t cmd, cmdsize, symoff, nsyms, stroff, strsize; };
struct Nlist { uint32_t strx; uint8_t type, sect; uint16_t desc; uint64_t value; };
static_assert(sizeof(Header) == 32 && sizeof(Segment) == 72 && sizeof(Symtab) == 24 && sizeof(Nlist) == 16, "Mach-O layouts");

// f(command) for each load command until f returns false; false when the header or the commands do not hold together.
template <typename F>
bool eachCommand(uint64_t header, MachSym::At at, void *ctx, F f)
{
	auto *h = static_cast<const Header *>(at(ctx, header, sizeof(Header)));
	if (!h || h->magic != kMagic64 || h->sizeofcmds > kMaxCommandBytes)
		return false;
	auto *cmds = static_cast<const uint8_t *>(at(ctx, header + sizeof(Header), h->sizeofcmds));
	if (!cmds)
		return false;
	for (uint32_t i = 0, off = 0; i < h->ncmds; i++) {
		if (off + sizeof(Command) > h->sizeofcmds)
			return false;
		auto *c = reinterpret_cast<const Command *>(cmds + off);
		if (c->cmdsize < sizeof(Command) || (c->cmdsize & 7) || c->cmdsize > h->sizeofcmds - off)
			return false;
		if (!f(c))
			return true;
		off += c->cmdsize;
	}
	return true;
}

}  // namespace

uint64_t MachSym::find(uint64_t header, const char *name, At at, void *ctx)
{
	const Segment *linkedit = nullptr;
	const Symtab *symtab = nullptr;
	const bool ok = eachCommand(header, at, ctx, [&](const Command *c) {
		if (c->cmd == kSegment64 && c->cmdsize >= sizeof(Segment) && !linkedit &&
		    !strncmp(reinterpret_cast<const Segment *>(c)->segname, "__LINKEDIT", 16))
			linkedit = reinterpret_cast<const Segment *>(c);
		else if (c->cmd == kSymtab && c->cmdsize >= sizeof(Symtab) && !symtab)
			symtab = reinterpret_cast<const Symtab *>(c);
		return !(linkedit && symtab);
	});
	if (!ok || !linkedit || !symtab)
		return 0;
	// The tables' file offsets are the image's (a kernel collection's for a kext in one): moved into __LINKEDIT's range.
	const uint64_t symBytes = uint64_t(symtab->nsyms) * sizeof(Nlist), end = linkedit->fileoff + linkedit->vmsize;
	if (symtab->symoff < linkedit->fileoff || symtab->symoff + symBytes > end || symtab->stroff < linkedit->fileoff ||
	    uint64_t(symtab->stroff) + symtab->strsize > end)
		return 0;
	auto *syms = static_cast<const Nlist *>(at(ctx, linkedit->vmaddr + (symtab->symoff - linkedit->fileoff), symBytes));
	auto *strs = static_cast<const char *>(at(ctx, linkedit->vmaddr + (symtab->stroff - linkedit->fileoff), symtab->strsize));
	if (!syms || !strs)
		return 0;
	const size_t len = strlen(name) + 1;
	for (uint32_t i = 0; i < symtab->nsyms; i++) {
		const Nlist &s = syms[i];
		if ((s.type & kStab) || (s.type & kType) == kUndefined || s.strx >= symtab->strsize || symtab->strsize - s.strx < len)
			continue;
		if (!memcmp(strs + s.strx, name, len))
			return s.value;
	}
	return 0;
}

#ifdef KERNEL
#include <IOKit/IOLib.h>

namespace {

const void *running(void *, uint64_t addr, size_t len)
{
	return addr && addr + len >= addr ? reinterpret_cast<const void *>(addr) : nullptr;
}

}  // namespace

uint64_t MachSym::findRunning(uint64_t header, const char *name)
{
	return find(header, name, running, nullptr);
}

uint64_t MachSym::kernelHeader()
{
	static uint64_t kernel;
	if (kernel)
		return kernel;
	// The boot kernel collection's own header: down from a kernel function in 1 MiB steps (KASLR's alignment), as Lilu.
	constexpr uint64_t kStep = 0x100000, kMaxSteps = 512;   // ponytail: gives up after 512 MiB, Lilu searches without end
	uint64_t at = reinterpret_cast<uint64_t>(&IOLog) & ~(kStep - 1), kc = 0;
	for (uint64_t i = 0; i < kMaxSteps && !kc; i++, at -= kStep) {
		auto *h = reinterpret_cast<const Header *>(at);
		if (h->magic == kMagic64 && h->filetype == kFileset && h->flags == 0 && h->reserved == 0)
			kc = at;
	}
	// The kernel's own header is where the collection's __TEXT_EXEC begins (Lilu's kcGetRunningAddresses).
	uint64_t inner = 0;
	if (kc)
		eachCommand(kc, running, nullptr, [&](const Command *c) {
			if (c->cmd == kSegment64 && c->cmdsize >= sizeof(Segment) &&
			    !strncmp(reinterpret_cast<const Segment *>(c)->segname, "__TEXT_EXEC", 16))
				inner = reinterpret_cast<const Segment *>(c)->vmaddr;
			return !inner;
		});
	if (inner && reinterpret_cast<const Header *>(inner)->magic == kMagic64)
		kernel = inner;
	return kernel;
}
#endif
