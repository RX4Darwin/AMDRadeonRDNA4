// RDNA4VAH264: H.264 for VideoToolbox's own H.264 (GVA) decoder (docs/avd-interface.md "H.264"): AppleGVA hands the VA driver a
// picture's slice NAL units in the bitstream buffer and its parameter sets only as parsed structures (avc_seq_parameter_set_t,
// avc_pic_parameter_set_t). The parameter sets are written back as NAL units, in the order and widths AMD's own driver writes
// them from the same structures (AvdUveAvcHeaderEncode::encodeSPS / encodePPS in AMDRadeonVADriver2), and the picture goes to the
// shared H.264 decoder (RDNA4H264Decoder.mm).
#include "RDNA4H264Decoder.h"
#include "RDNA4VASlices.h"
#include "RDNA4VkVideo.h"

#include <algorithm>
#include <mach/mach.h>
#include <string.h>
#include <vector>

#define LOG(...) VKV_LOG("va h264: " __VA_ARGS__)

namespace {

class BitWriter {   // RBSP bits, MSB first; the emulation-prevention bytes are added by nal()
public:
	void u(uint32_t value, int bits) {
		for (int i = bits - 1; i >= 0; i--)
			bit(value >> i & 1);
	}
	void ue(uint32_t value) {
		const uint64_t v = uint64_t(value) + 1;
		int n = 0;
		while (v >> (n + 1))
			n++;
		u(0, n);
		for (int i = n; i >= 0; i--)
			bit(uint32_t(v >> i & 1));
	}
	void se(int32_t value) { ue(value > 0 ? uint32_t(2 * value - 1) : uint32_t(-2 * int64_t(value))); }
	// A NAL unit: its header byte, the RBSP with its trailing bits and emulation prevention.
	std::vector<uint8_t> nal(uint8_t header) {
		bit(1);
		while (count_ % 8)
			bit(0);
		std::vector<uint8_t> out { header };
		int zeros = 0;
		for (uint8_t b : bytes_) {
			if (zeros >= 2 && b <= 3) {
				out.push_back(3);
				zeros = 0;
			}
			out.push_back(b);
			zeros = b ? 0 : zeros + 1;
		}
		return out;
	}

private:
	void bit(uint32_t b) {
		if (count_ % 8 == 0)
			bytes_.push_back(0);
		bytes_.back() |= uint8_t(b << (7 - count_ % 8));
		count_++;
	}
	std::vector<uint8_t> bytes_;
	size_t count_ = 0;
};

int32_t word(const uint8_t *s, uint32_t at) {
	int32_t v;
	memcpy(&v, s + at, 4);
	return v;
}

// scaling_list() (7.3.2.1.1.1) from a list of `n` values (as coded, zig-zag): the deltas against the previous value. Untested:
// none of the test streams has scaling matrices, and AppleGVA's order (coded or raster) is not read yet.
void scalingList(BitWriter &w, const uint8_t *s, uint32_t at, int n) {
	int32_t last = 8;
	for (int i = 0; i < n; i++) {
		const int32_t v = word(s, at + 4 * i);
		int32_t delta = v - last;
		delta = (delta + 384) % 256 - 128;   // (into -128..127)
		w.se(delta);
		last = v;
	}
}

// The scaling block both structures share (SPS +0x44, PPS +0xc0): 8 present flags, the six 4x4 lists, the two 8x8 lists.
void scalingLists(BitWriter &w, const uint8_t *s, uint32_t at, int lists) {
	for (int i = 0; i < lists; i++) {
		const int32_t present = word(s, at + 4 * i);
		w.u(present != 0, 1);
		if (present)
			scalingList(w, s, i < 6 ? at + 0x20 + 64 * i : at + 0x20 + 384 + 256 * (i - 6), i < 6 ? 16 : 64);
	}
}

std::vector<uint8_t> spsNal(const uint8_t *s) {
	BitWriter w;
	const int32_t profile = word(s, 0x4);
	w.u(profile, 8);
	for (uint32_t at = 0x8; at <= 0x14; at += 4)
		w.u(word(s, at) != 0, 1);   // constraint_set0..3_flag
	w.u(word(s, 0x20), 4);              // constraint_set4/5_flag, reserved_zero_2bits (as AMD writes them)
	w.u(word(s, 0x24), 8);              // level_idc
	w.ue(word(s, 0x28));                // seq_parameter_set_id
	if (profile == 100 || profile == 110 || profile == 122 || profile == 244 || profile == 44 || profile == 83 || profile == 86 ||
	    profile == 118 || profile == 128 || profile == 138 || profile == 139 || profile == 134 || profile == 135) {
		const int32_t chroma = word(s, 0x2c);
		w.ue(chroma);
		if (chroma == 3)
			w.u(word(s, 0x30) != 0, 1);   // separate_colour_plane_flag
		w.ue(word(s, 0x34));
		w.ue(word(s, 0x38));
		w.u(word(s, 0x3c) != 0, 1);       // qpprime_y_zero_transform_bypass_flag
		const bool matrix = word(s, 0x40) != 0;
		w.u(matrix, 1);
		if (matrix)
			scalingLists(w, s, 0x44, chroma == 3 ? 12 : 8);
	}
	w.ue(word(s, 0x404));   // log2_max_frame_num_minus4
	const int32_t pocType = word(s, 0x408);
	w.ue(pocType);
	if (pocType == 0) {
		w.ue(word(s, 0x40c));
	} else if (pocType == 1) {
		w.u(word(s, 0x410) != 0, 1);
		w.se(word(s, 0x414));
		w.se(word(s, 0x418));
		const int32_t cycle = std::min(word(s, 0x41c), 255);
		w.ue(cycle);
		for (int32_t i = 0; i < cycle; i++)
			w.se(word(s, 0x420 + 4 * i));
	}
	w.ue(word(s, 0x820));   // max_num_ref_frames
	w.u(word(s, 0x824) != 0, 1);
	w.ue(word(s, 0x828));
	w.ue(word(s, 0x82c));
	const bool frameMbsOnly = word(s, 0x830) != 0;
	w.u(frameMbsOnly, 1);
	if (!frameMbsOnly)
		w.u(word(s, 0x834) != 0, 1);
	w.u(word(s, 0x838) != 0, 1);
	const bool cropping = word(s, 0x83c) != 0;
	w.u(cropping, 1);
	if (cropping)
		for (uint32_t at = 0x840; at <= 0x84c; at += 4)
			w.ue(word(s, at));
	w.u(0, 1);   // vui_parameters_present_flag (nothing the decoder uses)
	return w.nal(0x67);
}

std::vector<uint8_t> ppsNal(const uint8_t *p, int chromaFormat) {
	BitWriter w;
	w.ue(word(p, 0x4));
	w.ue(word(p, 0x8));
	w.u(word(p, 0xc) != 0, 1);
	w.u(word(p, 0x10) != 0, 1);
	if (word(p, 0x14) != 0)
		return {};   // slice groups (Extended profile): not decoded by VCN
	w.ue(0);
	w.ue(word(p, 0x90));
	w.ue(word(p, 0x94));
	w.u(word(p, 0x98) != 0, 1);
	w.u(word(p, 0x9c), 2);
	w.se(word(p, 0xa0));
	w.se(word(p, 0xa4));
	w.se(word(p, 0xa8));
	w.u(word(p, 0xac) != 0, 1);
	w.u(word(p, 0xb0) != 0, 1);
	w.u(word(p, 0xb4) != 0, 1);
	// more_rbsp_data(): AppleGVA keeps the High-profile extension at +0xb8 (transform_8x8_mode_flag), +0xbc (the scaling matrix)
	// and +0x480 (second_chroma_qp_index_offset); written always, equivalent for streams without it (the defaults).
	w.u(word(p, 0xb8) != 0, 1);
	const bool matrix = word(p, 0xbc) != 0;
	w.u(matrix, 1);
	if (matrix)
		scalingLists(w, p, 0xc0, 6 + (chromaFormat == 3 ? 6 : 2) * (word(p, 0xb8) != 0));
	w.se(word(p, 0x480));
	return w.nal(0x68);
}

uint64_t readWord(const uint8_t *base, uint32_t at) {
	uint64_t v;
	memcpy(&v, base + at, 8);
	return v;
}

// `n` bytes of AppleGVA's at `p` into `dst`, false where they are not mapped: its pointers are not all valid (a slice entry past the
// picture's own held a freed-memory pattern, 0x4f545541a1a1a1a1, and the decoder service crashed reading it, 2026-11-29).
bool readIn(uint64_t p, void *dst, size_t n) {
	vm_size_t got = 0;
	return p >= 0x1000 && vm_read_overwrite(mach_task_self(), p, n, reinterpret_cast<vm_address_t>(dst), &got) == KERN_SUCCESS &&
	       got == n;
}

} // namespace

void *h264VaCreate() { return new h264::Decoder; }
void h264VaDestroy(void *decoder) { delete static_cast<h264::Decoder *>(decoder); }

// One picture: AppleGVA's decode data (`data`) and the bitstream buffer it wrote the slices into, into `surface`.
bool h264VaDecode(void *decoder, const uint8_t *data, const uint8_t *bitstream, size_t bitstreamBytes, IOSurfaceRef surface) {
	auto *d = static_cast<h264::Decoder *>(decoder);
	static thread_local uint8_t sps[0x854], pps[0x484];   // (copies: the parameter sets as far as spsNal and ppsNal read)
	if (!d || !bitstream || !surface || !readIn(readWord(data, 0x260), sps, sizeof(sps)) || !readIn(readWord(data, 0x268), pps, sizeof(pps)))
		return false;
	if (word(sps, 0x2c) == 3)   // (4:4:4: not decoded here; its PPS matrices would also reach past the copy)
		return false;
	const std::vector<uint8_t> spsBytes = spsNal(sps), ppsBytes = ppsNal(pps, word(sps, 0x2c));
	if (ppsBytes.empty() || !d->parameterSet(spsBytes.data(), spsBytes.size()) || !d->parameterSet(ppsBytes.data(), ppsBytes.size())) {
		LOG("parameter sets not taken");
		return false;
	}
	const va::Slices slices = va::findSlices(data, bitstream, bitstreamBytes, readIn);
	if (slices.why[0])   // (the slices before it are decoded all the same)
		LOG("%{public}s; %zu taken", slices.why, slices.nals.size());
	if (slices.nals.empty())
		return false;
	return d->decode(slices.nals.data(), slices.sizes.data(), slices.nals.size(), surface) == h264::Decoder::ok;
}
