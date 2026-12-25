// machsym-test: src/kext/common/machsym.cpp's lookup checked against nm on real Mach-O files (the KDK's kernel and kexts, a kernel
// collection's entries).
//
//   nm -gU <file> | machsym-test <file> [<fileset entry id>]     the lines are "<value> <type> <name>"; every name must
//                                                                resolve to its value, and junk must not resolve
// A universal file is read at its x86_64 slice.
#include "machsym.hpp"

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <iostream>
#include <iterator>
#include <sstream>
#include <string>
#include <vector>

namespace {

struct Seg { uint64_t vmaddr, filesize, fileoff; };
struct Image { const uint8_t *base; size_t size; std::vector<Seg> segs; };

uint32_t be32(const uint8_t *p) { return uint32_t(p[0]) << 24 | p[1] << 16 | p[2] << 8 | p[3]; }
template <typename T> T rd(const uint8_t *p) { T v; memcpy(&v, p, sizeof v); return v; }

// A range of the image by address, through the segment that holds it, within the file.
const void *at(void *ctx, uint64_t addr, size_t len)
{
	auto *img = static_cast<Image *>(ctx);
	for (const Seg &s : img->segs)
		if (addr >= s.vmaddr && addr - s.vmaddr + len <= s.filesize && s.fileoff + (addr - s.vmaddr) + len <= img->size)
			return img->base + s.fileoff + (addr - s.vmaddr);
	return nullptr;
}

// The segments of the header at file offset `off`, and the address its __TEXT gives the header.
uint64_t load(Image &img, size_t off)
{
	const uint8_t *h = img.base + off;
	const uint32_t ncmds = rd<uint32_t>(h + 16);
	uint64_t header = 0;
	const uint8_t *c = h + 32;
	for (uint32_t i = 0; i < ncmds; i++, c += rd<uint32_t>(c + 4)) {
		if (rd<uint32_t>(c) != 0x19)
			continue;
		Seg s { rd<uint64_t>(c + 24), rd<uint64_t>(c + 48), rd<uint64_t>(c + 40) };
		img.segs.push_back(s);
		if (s.fileoff == off || (off == 0 && !strncmp(reinterpret_cast<const char *>(c + 8), "__TEXT", 16)))
			header = s.vmaddr;
	}
	return header;
}

}  // namespace

int main(int argc, char **argv)
{
	if (argc < 2)
		return fprintf(stderr, "usage: nm -gU <file> | machsym-test <file> [<fileset entry id>]\n"), 2;
	std::ifstream f(argv[1], std::ios::binary);
	std::vector<uint8_t> file((std::istreambuf_iterator<char>(f)), std::istreambuf_iterator<char>());
	if (file.size() < 32)
		return fprintf(stderr, "machsym-test: cannot read %s\n", argv[1]), 2;
	Image img { file.data(), file.size(), {} };
	if (be32(img.base) == 0xcafebabe) {   // universal: the x86_64 slice
		const uint8_t *arch = img.base + 8;
		bool found = false;
		for (uint32_t i = 0, n = be32(img.base + 4); i < n && !found; i++, arch += 20)
			if (be32(arch) == 0x01000007) {
				img.base += be32(arch + 8), img.size = be32(arch + 12), found = true;
			}
		if (!found)
			return fprintf(stderr, "machsym-test: no x86_64 slice in %s\n", argv[1]), 2;
	}
	size_t off = 0;
	if (argc > 2) {   // a kernel collection's entry: its header's file offset from LC_FILESET_ENTRY
		const uint8_t *c = img.base + 32;
		off = SIZE_MAX;
		for (uint32_t i = 0, n = rd<uint32_t>(img.base + 16); i < n && off == SIZE_MAX; i++, c += rd<uint32_t>(c + 4))
			if (rd<uint32_t>(c) == 0x80000035 && !strcmp(reinterpret_cast<const char *>(c + rd<uint32_t>(c + 24)), argv[2]))
				off = rd<uint64_t>(c + 16);
		if (off == SIZE_MAX)
			return fprintf(stderr, "machsym-test: no entry %s in %s\n", argv[2], argv[1]), 2;
	}
	const uint64_t header = load(img, off);

	unsigned checked = 0, wrong = 0;
	for (std::string line; std::getline(std::cin, line);) {
		std::istringstream in(line);
		std::string value, type, name;
		if (!(in >> value >> type >> name) || type == "I" || type == "i")
			continue;
		const uint64_t want = strtoull(value.c_str(), nullptr, 16), got = MachSym::find(header, name.c_str(), at, &img);
		checked++;
		if (got != want && wrong++ < 10)
			fprintf(stderr, "machsym-test: %s: got 0x%llx, nm says 0x%llx\n", name.c_str(), (unsigned long long)got,
			        (unsigned long long)want);
	}
	// junk: a name that is not there, and a header address that is not one
	if (MachSym::find(header, "_rdna4_no_such_symbol", at, &img) || MachSym::find(header + 8, "_IOLog", at, &img))
		return fprintf(stderr, "machsym-test: junk resolved\n"), 1;
	printf("machsym-test: %s%s%s: %u of %u symbols as nm says\n", argv[1], argc > 2 ? " " : "", argc > 2 ? argv[2] : "",
	       checked - wrong, checked);
	return checked && !wrong ? 0 : 1;
}
