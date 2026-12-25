// pcibar-test: src/kext/common/pcibar.hpp's search for IOPCIFamily's 1 GiB BAR cap, on made-up bytes and, given one, on the probe
// function of a real IOPCIFamily (x86_64 slice, whose __TEXT starts at file offset 0):
//   pcibar-test [<IOPCIFamily x86_64 file> <hex offset of probeBaseAddressRegister>]
#include "pcibar.hpp"

#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <iterator>
#include <vector>

static int fails;
#define CHECK(c) ((c) ? (void)0 : (void)(fails++, fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c)))

int main(int argc, char **argv)
{
	const std::vector<uint8_t> prologue = { 0x55, 0x48, 0x89, 0xe5 }, cmp = { 0x48, 0x3d, 0x01, 0x00, 0x00, 0x40 };
	auto make = [&](int caps) {
		std::vector<uint8_t> fn(prologue);
		for (int i = 0; i < caps; i++) {
			fn.insert(fn.end(), 7, 0x90);
			fn.insert(fn.end(), cmp.begin(), cmp.end());
		}
		fn.insert(fn.end(), 9, 0xc3);
		return fn;
	};
	size_t sites[2] = {};
	std::vector<uint8_t> two = make(2);
	CHECK(pciBarCapSites(two.data(), two.size(), sites) && sites[0] == 4 + 7 + 2 && sites[1] == 4 + 7 + 6 + 7 + 2);
	std::vector<uint8_t> one = make(1), three = make(3), none = make(0);
	CHECK(!pciBarCapSites(one.data(), one.size(), sites));
	CHECK(!pciBarCapSites(three.data(), three.size(), sites));
	CHECK(!pciBarCapSites(none.data(), none.size(), sites));
	two[0] = 0xc3;   // not a function start
	CHECK(!pciBarCapSites(two.data(), two.size(), sites));
	two = make(2);
	CHECK(!pciBarCapSites(two.data(), two.size() - 10, sites));   // the second cap past the scanned length

	if (argc > 2) {
		std::ifstream f(argv[1], std::ios::binary);
		std::vector<uint8_t> file((std::istreambuf_iterator<char>(f)), std::istreambuf_iterator<char>());
		const size_t off = strtoull(argv[2], nullptr, 16);
		CHECK(off + kPciBarProbeScan <= file.size());
		if (off + kPciBarProbeScan <= file.size()) {
			const bool found = pciBarCapSites(file.data() + off, kPciBarProbeScan, sites);
			CHECK(found);
			if (found)
				printf("pcibar-test: %s: cap at +0x%zx and +0x%zx\n", argv[1], sites[0], sites[1]);
		}
	}
	printf("pcibar-test: %s\n", fails ? "FAILED" : "ok");
	return fails != 0;
}
