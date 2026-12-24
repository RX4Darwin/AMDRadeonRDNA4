// Broken jobs on the video engine's queue, one kind a run, and whether it still works for a new client afterwards (the kext resets it when
// a job does not finish: vcnReset, src/vcn.cpp). The good job is amdgpu's own test, a decoder made and destroyed. A broken one takes the ten
// seconds after which the kext calls work lost. On the card only; it can leave the video engine stuck until a restart.
//
//   clang -arch x86_64 -O2 -Iuserspace/vulkan -Iinclude test/vcn-hang-probe.c -framework IOKit -o vcn-hang-probe
//   vcn-hang-probe [good | garbage | nomessage | badmessage | nobuffers | noise]     (without one: good)
#include "navi48_native_abi.h"
#include "rdna4vulkan.h"
#include <IOKit/IOKitLib.h>
#include <mach/mach.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

enum { BYTES = 1 << 20, IB = 0, MESSAGE = 0x1000, OTHER = 0x10000 };   // a buffer; what lies where in it
static const uint64_t VA = 0x10000000;

struct Client { io_connect_t conn; uint32_t ctx; uint8_t *cpu; };

static kern_return_t call(struct Client *c, uint32_t selector, const uint64_t *in, uint32_t nIn, const void *si, size_t siz, uint64_t *out,
                          uint32_t nOut, void *so, size_t soz)
{
	return IOConnectCallMethod(c->conn, selector, in, nIn, si, siz, out, nOut ? &nOut : NULL, so, soz ? &soz : NULL);
}

static int opened(struct Client *c)
{
	const io_service_t service = IOServiceGetMatchingService(MACH_PORT_NULL, IOServiceMatching(RDNA4_VULKAN_SERVICE));
	const uint64_t hello[2] = { N48N_ABI_VERSION, 0 };
	uint64_t o[4];
	kern_return_t r = service ? IOServiceOpen(service, mach_task_self(), N48N_UC_TYPE, &c->conn) : kIOReturnNotFound;
	const struct n48n_gem_create_in in = { BYTES, 4096, N48N_GEM_DOMAIN_VRAM, N48N_GEM_CPU_ACCESS_REQUIRED };
	if (r || (r = call(c, N48N_SEL_HELLO, hello, 2, NULL, 0, o, 4, NULL, 0)) || (r = call(c, N48N_SEL_BOCREATE, NULL, 0, &in, sizeof in, o, 4, NULL, 0)))
		return printf("no Vulkan client: 0x%x\n", r), 0;
	const uint32_t handle = (uint32_t)o[0];
	struct n48n_gem_va v = { .handle = handle, .operation = N48N_VA_OP_MAP, .va_address = VA, .map_size = BYTES,
		                     .flags = N48N_VM_PAGE_READABLE | N48N_VM_PAGE_WRITEABLE | N48N_VM_PAGE_EXECUTABLE };
	struct n48n_ctx x = { .op = N48N_CTX_OP_ALLOC };
	mach_vm_address_t at = 0;
	mach_vm_size_t size = 0;
	if ((r = call(c, N48N_SEL_GEMVA, NULL, 0, &v, sizeof v, NULL, 0, NULL, 0)) || (r = call(c, N48N_SEL_CTX, NULL, 0, &x, sizeof x, NULL, 0, &x, sizeof x)) ||
	    (r = IOConnectMapMemory64(c->conn, handle, mach_task_self(), &at, &size, kIOMapAnywhere)))
		return printf("no buffer: 0x%x\n", r), 0;
	c->ctx = x.op, c->cpu = (uint8_t *)at;   // (its id comes back in the first field)
	return 1;
}

// amdgpu_vcn_unified_ring_ib_header: the checksum of the `n` dwords after it and which engine (3 decoder)
static void header(uint32_t *ib, uint32_t n)
{
	ib[0] = 0x10, ib[1] = 0x30000002, ib[2] = 0, ib[3] = n, ib[4] = 0x10, ib[5] = 0x30000001, ib[6] = 3, ib[7] = n * 4;
	for (uint32_t i = 0; i < n; i++)
		ib[2] += ib[4 + i];
}

// A job whose message buffer (bit 0 of the valid flags) is at `message`; `more`: also a picture, bitstream and target, at `other`.
static uint32_t decoderJob(uint32_t *ib, uint64_t message, int more, uint64_t other)
{
	memset(ib, 0, 72 * 4);
	ib[8] = 33 * 4 + 8, ib[9] = 1, ib[10] = more ? 0xf : 1, ib[11] = (uint32_t)(message >> 32), ib[12] = (uint32_t)message;
	for (int i = 13; more && i < 19; i += 2)
		ib[i] = (uint32_t)(other >> 32), ib[i + 1] = (uint32_t)other;
	header(ib, 33 + 4 + 2);
	return 8 + 2 + 33;
}

static void message(uint32_t *m, int kind)   // 0 create, 1 destroy, 2 decode a picture (amdgpu_vcn_dec_get_create_msg and _destroy_msg)
{
	static const uint32_t create[] = { 0x28, 0x38, 1, 0, 1, 0, 1, 0x28, 0x10, 0, 7, 0, 0x780, 0x440 }, destroy[] = { 0x28, 0x18, 0, 2, 1, 0 };
	memset(m, 0, 4096);
	memcpy(m, kind == 1 ? destroy : create, kind == 1 ? sizeof destroy : sizeof create);
	if (kind == 2)
		m[3] = 1, m[6] = 2;   // the message says decode, its one part is a decode message (all zero but its size)
}

static double now(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1e6; }

// 1 finished, 0 lost or refused
static int run(struct Client *c, uint32_t dwords, const char *what)
{
	struct { struct n48n_cs_in in; struct n48n_cs_ib ib; } s = { { .abi = N48N_ABI_VERSION, .ctx_id = c->ctx, .num_ibs = 1 },
		                                                         { .va_start = VA + IB, .ib_bytes = dwords * 4, .ip_type = N48N_HW_IP_VCN_ENC } };
	uint64_t seq = 0, o[3] = { 1, 0, 0 };
	const double t = now();
	kern_return_t r = call(c, N48N_SEL_SUBMIT, NULL, 0, &s, sizeof s, &seq, 1, NULL, 0);
	while (!r && o[0] && now() - t < 20000) {
		const uint64_t w[3] = { seq, 1000000000, 0 };
		r = call(c, N48N_SEL_WAITSEQ, w, 3, NULL, 0, o, 3, NULL, 0);
	}
	printf("%-26s %s after %.1f ms (0x%x)\n", what, !r && !o[0] ? "finished" : "did NOT finish", now() - t, r);
	fflush(stdout);
	return !r && !o[0];
}

static int good(const char *who)
{
	struct Client c = { 0 };
	if (!opened(&c))
		return 0;
	uint32_t *ib = (uint32_t *)(c.cpu + IB), *m = (uint32_t *)(c.cpu + MESSAGE);
	message(m, 0);
	int ok = run(&c, decoderJob(ib, VA + MESSAGE, 0, 0), who);
	message(m, 1);
	ok = ok && run(&c, decoderJob(ib, VA + MESSAGE, 0, 0), "  and destroyed");
	IOServiceClose(c.conn);
	return ok;
}

int main(int argc, char **argv)
{
	const char *kind = argc > 1 ? argv[1] : "good";
	int ok = good("a decoder made");
	if (strcmp(kind, "good")) {
		struct Client c = { 0 };
		if (!ok || !opened(&c))
			return 2;
		uint32_t *ib = (uint32_t *)(c.cpu + IB), *m = (uint32_t *)(c.cpu + MESSAGE), n = 0;
		memset(c.cpu + OTHER, 0xa5, BYTES - OTHER);
		message(m, 0);
		if (!strcmp(kind, "garbage"))            // no header at all
			n = 64, memset(ib, 0xa5, n * 4);
		else if (!strcmp(kind, "nomessage"))     // the message at an address nothing is mapped at
			n = decoderJob(ib, VA + (1ull << 32), 0, 0);
		else if (!strcmp(kind, "badmessage"))    // noise for a message
			memset(m, 0xa5, 4096), n = decoderJob(ib, VA + MESSAGE, 0, 0);
		else if (!strcmp(kind, "nobuffers") || !strcmp(kind, "noise")) {   // a picture to decode, without its buffers or out of noise
			run(&c, decoderJob(ib, VA + MESSAGE, 0, 0), "a decoder made");
			message(m, 2);
			n = decoderJob(ib, VA + MESSAGE, 1, kind[1] == 'o' && kind[2] == 'i' ? VA + OTHER : VA + (1ull << 32));
		} else
			return printf("unknown kind %s\n", kind), 2;
		run(&c, n, kind);
		IOServiceClose(c.conn);
		ok = good("a new client's decoder");
	}
	printf(ok ? "PASS\n" : "the video engine does NOT work\n");
	return !ok;
}
