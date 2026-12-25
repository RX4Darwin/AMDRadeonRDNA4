// pagesMapped (src/kext/gpuvm/pagewalk.hpp) on made-up page tables, against a set of the pages mapped.
#include "../src/kext/gpuvm/pagewalk.hpp"
#include <cassert>
#include <cstdio>
#include <cstdlib>
#include <map>
#include <set>
#include <vector>

static std::map<uint64_t, std::vector<uint64_t>> tables;
static uint64_t next = 0x1000;

static uint64_t make() { tables[next].assign(512, 0); return (next += 0x1000) - 0x1000; }
static uint64_t *pte(uint64_t root, uint64_t va)
{
	uint64_t t = root;
	for (int shift = 39; shift > 12; shift -= 9) {
		if (!(tables[t][va >> shift & 511] & 1)) {
			const uint64_t below = make();
			tables[t][va >> shift & 511] = below | 0x8000000000000067ull;
		}
		t = tables[t][va >> shift & 511] & 0x000ffffffffff000ull;
	}
	return &tables[t][va >> 12 & 511];
}

int main()
{
	const uint64_t root = make(), base = 0x00007f80bfe00000ull, pages = 3000;   // over a page directory's end
	std::set<uint64_t> mapped;
	const auto table = [](uint64_t phys) { const auto t = tables.find(phys); return t == tables.end() ? nullptr : t->second.data(); };
	assert(!pagesMapped(root | 0x5, base, base + pages * 4096, table));
	srand(1);
	for (int round = 0; round < 20000; round++) {
		const uint64_t p = static_cast<uint64_t>(rand()) % pages;
		if (rand() % 3 == 0 || mapped.size() > 6) {
			for (uint64_t m : mapped)
				*pte(root, base + m * 4096) = 0;
			mapped.clear();
		} else {
			*pte(root, base + p * 4096) = 0x123456067ull, mapped.insert(p);
		}
		const uint64_t a = static_cast<uint64_t>(rand()) % pages, b = a + 1 + static_cast<uint64_t>(rand()) % (pages - a);
		const auto in = mapped.lower_bound(a);
		assert(pagesMapped(root | 0x5, base + a * 4096, base + b * 4096, table) == (in != mapped.end() && *in < b));
	}
	// a large page, and a table that cannot be read
	const uint64_t large = 0x40000000000ull;
	*pte(root, large) = 0;
	uint64_t t = tables[root][large >> 39 & 511] & ~0xfffull & 0x000ffffffffff000ull;
	t = tables[t][large >> 30 & 511] & 0x000ffffffffff000ull;
	assert(!pagesMapped(root, large, large + 4096, table));
	tables[t][large >> 21 & 511] = 0xe7;
	assert(pagesMapped(root, large, large + 4096, table));
	tables[t][large >> 21 & 511] = 0xdead000 | 0x67;
	assert(pagesMapped(root, large, large + 4096, table));
	puts("pagewalk: ok");
}
