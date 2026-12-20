//
//  machsym.hpp
//  AMDRadeonRDNA4
//
//  Symbols looked up in a running Mach-O image without Lilu (docs/lilu-independence.md section 2.B and 7.4 step 2): the
//  kernel and kexts inside kernel collections, whose __LINKEDIT stays in memory since macOS 11. The lookup reads memory
//  only through `at`, which says whether a range may be read, so the host test can run it on files and the kext on memory.
//

#pragma once

#include <stddef.h>
#include <stdint.h>

namespace MachSym {

// A pointer to `len` readable bytes at address `addr`, or null.
using At = const void *(*)(void *ctx, uint64_t addr, size_t len);

// The value of the defined, non-debug symbol `name` of the 64-bit Mach-O image whose header is at `header`, or 0 when it
// is not there or the image's load commands do not hold together. The value is n_value as stored: running kernel
// collections hold slid values (as Lilu's kern_mach.cpp reads them), files hold unslid ones.
uint64_t find(uint64_t header, const char *name, At at, void *ctx);

#ifdef KERNEL
// The running kernel's own Mach-O header (inside the boot kernel collection), found as Lilu's MachInfo::findKernelBase
// and kcGetRunningAddresses find it, or 0.
uint64_t kernelHeader();

// `find` on running memory.
uint64_t findRunning(uint64_t header, const char *name);
#endif

}  // namespace MachSym
