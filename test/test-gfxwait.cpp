// Host test of gfxwait.hpp: waits of gfxClientWait played through in milliseconds.
#include "gfxwait.hpp"
#include <cassert>
#include <cstdio>
#include <initializer_list>

static uint32_t hw2(uint32_t vmid, uint32_t me = 0) { return vmid << 24 | me << 8; }

struct Outcome { uint64_t at; bool done, othersHeld; };

// A client (PASID 3, address space 2) waits with `patience`. Another one's dispatch (PASID 26, address space 10) is on the pipe until
// `otherEnds`, without the CP moving; the client's own work then takes `own` ms (~0: it never ends, with waves on the pipe if `waves`).
static Outcome wait(uint64_t patience, uint64_t otherEnds, uint64_t own, bool waves = true) {
	const uint64_t start = 5000;
	GfxStall stall { start, patience, 2000, 30, 10000 };
	stall.seen = 7;
	for (uint64_t now = start;; now++) {
		const uint64_t t = now - start;
		const bool other = t < otherEnds;
		if (!other && own != ~0ull && t >= otherEnds + own)
			return { t, true, false };
		const auto next = stall.step(now, other ? 0x101c28000 : 0x200000, 7, false);
		if (next == GfxStall::Next::Wait)
			continue;
		GfxWaves w { 3, 2 };
		if (other)
			w.note(hw2(10), 26);
		else if (waves)
			w.note(hw2(2), 3);
		if (next == GfxStall::Next::Look && !stall.hung(now, w))
			continue;
		return { t, false, w.onlyOthers() };
	}
}

int main() {
	// Another client's dispatch of 0.7 s in front, a patience of 50 ms: given up on after 81 ms before, now it comes through
	for (uint64_t other : { 0, 40, 81, 300, 700, 1500, 1990 }) {
		const Outcome o = wait(50, other, 5);
		assert(o.done && o.at == other + 5);
	}
	// It never ends: at 2 s, and it is the other one's
	Outcome o = wait(50, ~0ull, 5);
	assert(!o.done && o.at == 2001 && o.othersHeld);
	o = wait(2000, ~0ull, 5);
	assert(!o.done && o.at == 2001 && o.othersHeld);
	// The client's own work hangs: as soon as before with its waves on the pipe, and 0.1 s later without any
	o = wait(50, 0, ~0ull);
	assert(!o.done && !o.othersHeld && o.at == 82);
	o = wait(50, 0, ~0ull, false);
	assert(!o.done && !o.othersHeld && o.at >= 170 && o.at <= 180);
	// One dispatch of 80 ms after another in front, with 3 ms between them when nobody's waves run and the CP has not moved yet: wherever a
	// look falls, the wait goes on (WindowServer lost its queue to one that fell between them, 2026-12-26)
	unsigned between = 0;
	for (uint64_t shift = 0; shift < 83; shift++) {
		GfxStall s { 0, 50, 2000, 30, 10000 };
		for (uint64_t now = 0; now <= 1900; now++) {
			const uint64_t t = now + shift;
			const auto next = s.step(now, t / 83, 7, false);
			assert(next != GfxStall::Next::End);
			if (next != GfxStall::Next::Look)
				continue;
			GfxWaves w { 3, 2 };
			if (t % 83 < 80)
				w.note(hw2(10), 26);
			between += w.none();
			assert(!s.hung(now, w));
		}
	}
	assert(between > 0);
	// ... or behind another one's: its patience after that ended
	o = wait(50, 500, ~0ull);
	assert(!o.done && !o.othersHeld && o.at >= 550 && o.at <= 582);

	// What keeps a wait up, whatever its patience: work known to be there for 2 s, a CP that moves for 10 s, the client's own fences for good
	for (uint64_t patience : { 50, 2000 })
		for (int kind = 0; kind < 3; kind++) {
			GfxStall s { 0, patience, 2000, 30, 10000 };
			uint64_t now = 1;
			while (now < 60000 && s.step(now, kind == 0 ? 1 + now / 20 : 1, kind == 1 ? static_cast<uint32_t>(now / 20) : 0, kind == 2) == GfxStall::Next::Wait)
				now++;
			assert(now == (kind == 0 ? 10001 : kind == 1 ? 60000 : patience == 2000 || kind == 2 ? 2001 : 0));
		}
	// llama.cpp's prompt (issue 228): one command buffer of 2.1 s, its kernels 70 ms each. Ended at 2001 before; if one hangs, 2 s after the last step
	for (uint64_t hangs : { ~0ull, 1970ull }) {
		GfxStall s { 0, 2000, 2000, 30, 10000 };
		uint64_t now = 1;
		while (now < 2100 + (hangs == 1970 ? 3000 : 0) && s.step(now, 1 + (now < hangs ? now : hangs) / 70, 0, false) == GfxStall::Next::Wait)
			now++;
		assert(now == (hangs == 1970 ? 1960 + 2001 : 2100));
	}
	// A caller that holds the lock all along: 2 s, as ever
	GfxStall held { 0, 2000, 2000, 30, 2000 };
	for (uint64_t now = 1; now <= 2000; now++)
		assert(held.step(now, now, 0, false) == GfxStall::Next::Wait);
	assert(held.step(2001, 2001, 0, false) == GfxStall::Next::End);

	// Behind a hang that was ended at 1900: not over at 2001, but 2 s after it
	GfxStall r { 0, 50, 2000, 30, 10000 };
	r.seen = 1;
	r.again(1900);
	r.again(100);
	assert(r.step(2001, 1, 1, true) == GfxStall::Next::Wait && r.step(3901, 1, 1, true) == GfxStall::Next::End);

	// Whose waves
	GfxWaves a { 3, 2 };
	a.note(hw2(0), 0);          // the kernel's
	a.note(hw2(9, 1), 40);      // a compute queue's
	assert(!a.mine && !a.onlyOthers());
	a.note(hw2(11), 3);         // its own, on a scheduler queue: another address space, the same PASID
	assert(a.mine && a.mineVmid == 11 && !a.onlyOthers());   // (what is reset is where the waves run, not the client's own number)
	a.note(hw2(10), 26);
	assert(!a.onlyOthers() && a.otherVmid == 10 && a.otherPasid == 26);
	GfxWaves b { 3, 2 };
	b.note(hw2(2), 26);         // its address space number, but bound to another client
	assert(b.onlyOthers() && b.otherPasid == 26);
	GfxWaves c { 0, 8 };        // no PASIDs (rdna4-vmshared off): the address space
	c.note(hw2(8), 0);
	assert(c.mine);
	GfxWaves d { 0, 8 };
	d.note(hw2(9), 0);
	assert(d.onlyOthers() && d.otherVmid == 9);

	puts("test-gfxwait: ok");
	return 0;
}
