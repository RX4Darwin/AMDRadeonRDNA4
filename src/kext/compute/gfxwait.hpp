#ifndef RDNA4GfxWait_hpp
#define RDNA4GfxWait_hpp

#include <stdint.h>

// What gfxClientWait (runtime.cpp) goes by once a client's graphics fence is late: whether its work hangs, or only waits behind another
// client's. All of them share one graphics pipe, and one long dispatch on it moves neither the CP nor anybody's fence until it ends.

// Whose shader waves the graphics pipe runs.
struct GfxWaves {
	uint32_t pasid, vmid;          // the waiting client's (pasid 0: it has none, its address space tells)
	bool mine { false };
	uint32_t mineVmid { 0 };       // the address space its waves run in: MES gives a queue one of its own choice
	uint32_t otherVmid { 0 }, otherPasid { 0 };   // the first wave's that is another client's (otherVmid 0: there is none)

	// A valid wave: its HW_ID2 (gc_12_0_0: ME [9:8], VM_ID [27:24]) and the PASID its address space is bound to. A compute queue's (ME not 0)
	// keep nobody off the graphics pipe; address space 0 is the kernel's own.
	void note(uint32_t hw2, uint32_t wavePasid) {
		const uint32_t v = hw2 >> 24 & 0xf;
		if ((hw2 >> 8 & 3) || !v)
			return;
		if (pasid && wavePasid ? wavePasid == pasid : v == vmid)
			mine = true, mineVmid = v;
		else if (!otherVmid)
			otherVmid = v, otherPasid = wavePasid;
	}
	bool onlyOthers() const { return otherVmid && !mine; }
	bool onlyMine() const { return mine && !otherVmid; }
	bool none() const { return !mine && !otherVmid; }
};

// One wait, in any unit of time: past `patience` it goes on while something moves, and it ends after `most`. Both count from the client's last
// fence or the CP's last step; the steps alone, which may be another client's, keep it up for `longest`. Counted from the wait's start, they
// ended healthy work: llama.cpp's prompts of 512 tokens, one command buffer of 2.1 s (issue 228).
struct GfxStall {
	uint64_t start, patience, most, still, longest;
	uint64_t movedAt { 0 }, where { 0 }, stepAt { 0 };
	uint32_t seen { 0 }, empty { 0 };
	static constexpr uint32_t kEmpty = 4;

	enum class Next {
		Wait,
		Look,   // nothing moved for `still`: look whose waves run, and ask hung()
		End,    // `most` or `longest` is over
	};
	// Another client's hung work, ended at `at`, is what this wait stood behind: it has its whole time again
	void again(uint64_t at) { start = at > start ? at : start; }
	// at: where the CP is (0: not looked); fence: the client's last one reached; busy: work is known that moves neither
	Next step(uint64_t now, uint64_t at, uint32_t fence, bool busy) {
		const bool stepped = at && at != where, fenced = fence != seen;
		if (fenced)
			start = now;
		else if (stepped && where)
			stepAt = now;
		if (at)
			where = at;
		seen = fence;
		const uint64_t quiet = now - (stepAt > start ? stepAt : start);
		if (now - start > longest || quiet > most)
			return Next::End;
		if (quiet <= patience)
			return Next::Wait;
		if (stepped || fenced || !movedAt || busy) {
			movedAt = now;
			empty = 0;
			return Next::Wait;
		}
		return now - movedAt > still ? Next::Look : Next::Wait;
	}
	// After a look: the client's own waves, and nobody else's, hang. With nobody's at all the pipe may just be between two dispatches (one's
	// caches written back, the next queue put on): that is a hang only when it was so in kEmpty looks, `still` apart, with nothing moving.
	bool hung(uint64_t now, const GfxWaves &waves) {
		if (waves.onlyMine())
			return true;
		movedAt = now;
		empty = waves.otherVmid ? 0 : empty + 1;
		return empty >= kEmpty;
	}
};

#endif
