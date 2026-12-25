# Can AMDRadeonRDNA4 stop being a Lilu plugin?

Written 2026-12-20 against `next` (0.6.0 development, after 0.5.9). This is a reading exercise only: the rig was unavailable, so
nothing here was built differently or run on the card. Counts come from `src/` and from `nm -u` on the 0.5.9 RELEASE and DEBUG kexts in
`Build/`. No driver code was changed.

The question: can the kext drop its dependency on Lilu's plugin API, while `Lilu.kext` can still be loaded from OpenCore's
`Kernel → Add` for other plugins (VirtualSMC, AppleALC, RestrictEvents...)?

Short answer: yes, it is possible, but nothing in Lilu's API can simply be dropped. Lilu does three hard jobs for us: it finds
non-exported symbols in the kernel and in kexts inside kernel collections, it writes inline routes into kernel text, and it tells us
when kexts load. A Lilu-free kext has to do all three itself. The cheap part (load notices) is already half-replaced in our code. The
expensive part (the route writer) has no substitute in IOKit or OpenCore for 26 of our 39 routes. With OpenCore I recommend staying a
Lilu plugin for now and taking only the first, low-risk step. Section 7 covers booting macOS 27 without OpenCore, where the
answer depends on when the loader lets our kext load.

## 1. What the kext takes from Lilu

### 1.1 The link-level picture

`Info.plist` lists `as.vit9696.Lilu` 1.2.0 in `OSBundleLibraries`. Below are the symbols left undefined in the built kext that only
Lilu provides (`nm -u`, the same set in RELEASE and DEBUG, except DEBUG also has `_kern_os_free`):

| Lilu symbol | Used by |
|---|---|
| `KernelPatcher::routeMultiple`, `routeMultipleLong` | all inline routes |
| `KernelPatcher::solveSymbol` | symbol lookup in the kernel and in kexts |
| `KernelPatcher::updateRunningInfo` | the two late paths that act on a kext Lilu never reported |
| `KernelPatcher::getError`, `clearError` | error handling around the calls above |
| `LiluAPI::onKextLoad`, `onPatcherLoad` | kext-load and patcher-ready callbacks (`onKextLoadForce` and `onPatcherLoadForce` are inline wrappers) |
| `LiluAPI::requestAccess`, `releaseAccess`, `shouldLoad`, `_lilu` | Lilu's `plugin_start.cpp`, compiled into our kext |
| `FileIO::readFileData` | one file read in `pvgpu.cpp` |
| `_lilu_os_log` (`_kern_os_free` in DEBUG) | `SYSLOG`/`DBGLOG` inside `plugin_start.cpp` and Lilu headers |

Our own logging (`rdna4Log`, `FBLOG`, `PLOG`) is ours (`src/kext/common/klog.cpp`). Our code never calls `DBGLOG` or `SYSLOG`. `UserPatcher`,
`MachInfo`, `NVStorage`, `Disassembler` and `applyLookupPatch` are not used either.

Only four source files include Lilu headers: `plugin.cpp` (`plugin_start.hpp`, `kern_api.hpp`, `kern_util.hpp`), `pvhooks.cpp`
(`kern_api.hpp`), `rdna4accel.cpp` (`kern_api.hpp`, `kern_patcher.hpp`) and `pvgpu.cpp` (`kern_file.hpp`, `kern_patcher.hpp`).

### 1.2 Call sites in the source

| API | plugin.cpp | pvhooks.cpp | rdna4accel.cpp | pvgpu.cpp | total |
|---|---:|---:|---:|---:|---:|
| `onKextLoadForce(...)` | 5 | 2 | 1 | – | 8 |
| `onPatcherLoadForce(...)` | 1 | – | – | – | 1 |
| `routeMultiple(...)` | 19 | 4 | – | – | 23 |
| `routeMultipleLong(...)` | – | 1 | – | 1 | 2 |
| `solveSymbol(...)` | 13 | 5 | 8 | – | 26 |
| `updateRunningInfo(...)` | 2 | – | – | – | 2 |
| `getError()` / `clearError()` | 13 / 30 | 8 / 10 | 0 / 8 | 0 / 1 | 21 / 49 |
| `FunctionCast(...)` (header template) | 29 | – | – | – | 29 |
| `KernelPatcher::KextInfo` | 5 | 2 | 1 (array of 2) | – | 9 kexts |
| `getKernelVersion()` / `KernelVersion::` | 1 | – | 1 | – | 2 (+2 in the plugin config) |
| `FileIO::readFileData` | – | – | – | 1 | 1 |
| `PluginConfiguration ADDPR(config)` | 1 | – | – | – | 1 |

Things that look like Lilu but are not:

- **Boot-args.** `PE_parse_boot_argn` (94 uses in 16 files) is a kernel KPI. `Trial::bootArg` and `Trial::option` (67 uses) are ours
  (`src/kext/common/trial.cpp`: boot-arg, then the `rdna4-settings` NVRAM variable, then built-in defaults). Lilu's `checkKernelArgument` and
  `lilu_get_boot_args` are called only inside `plugin_start.cpp`.
- **NVRAM.** `compute.cpp` and `trial.cpp` use Lilu's vendor GUID `4D1FDA02-…` as a string constant. They go through
  `IORegistryEntry` directly, not Lilu's `NVStorage`.
- **`getKernelVersion()`** is an inline in `kern_util.hpp` that returns the kernel's exported `version_major` (Libkern KPI).
- **`FunctionCast`** is a header-only `reinterpret_cast` helper.

### 1.3 Grouped by what the code does

**A. Kext-load notification.** 8 `onKextLoadForce` registrations cover 7 distinct kexts:

| Kext | Where | KC on Tahoe | What runs on its load |
|---|---|---|---|
| `com.apple.iokit.IONDRVSupport` | plugin.cpp `processKext` | System | the core display routes (doDriverIO etc.) |
| `com.apple.iokit.IOGraphicsFamily` | plugin.cpp `processGraphics`, pvhooks.cpp `processGraphics` | System | IOFramebuffer/IODisplay routes; kernel `is_io_*` routes are also installed from here |
| `com.apple.iokit.IOAcceleratorFamily2` | pvhooks.cpp `processAccel`, rdna4accel.cpp `familyLoaded(0)` | System | 3 routes; 531 thunk symbols, 468 vtable-slot checks, metaclass links |
| `com.apple.AppleGraphicsDeviceControl` | rdna4accel.cpp `familyLoaded(1)` | System | thunks and metaclass for `RDNA4DeviceControl` |
| `com.apple.iokit.IOSurface` | plugin.cpp `processSurface` (PVGPU) | Boot | 15 IOSurface function addresses |
| `com.apple.iokit.IOPCIFamily` | plugin.cpp (empty callback: only for its `loadIndex`) | Boot | debug.rdna4_hda route installed later |
| `com.apple.driver.AppleGFXHDA` | plugin.cpp `processGfxHda` | System | 4 audio routes (debug.rdna4_hda only) |

Two of these registrations already have our own fallback, which walks the kernel's `kmod` list without waiting for Lilu:
`lateNdrvCheck` (IONDRVSupport: a 20 ms poll from 1 s, `d740b98`, card-verified) and `ensureSurfaceFunctions` (IOSurface,
`b3d747a`). Both exist because Lilu's notice came too late or not at all on real boots. With SimpleHDA, IONDRVSupport loads before
Lilu's first `saveLoadedKextPanicList` notice. IOSurface was missed on Sequoia 15.8.1. These fallbacks still rely on Lilu's patcher for
`_kmod` and for `updateRunningInfo`.

**B. Symbol resolution in other kexts and the kernel (`solveSymbol`).** None of these symbols are KPI exports:

- Kernel: `_kmod`, `_physmap_base`, `_physmap_max`, `_fg_get_vnode` (com.apple.kpi.private), `_proc_best_name` (private),
  `_vn_getpath` and `_current_proc` (both public in BSDKernel; solving them is just belt and braces).
- IONDRVSupport: `getVRAMRange` and `getApertureRange`, resolved here and routed later on demand.
- IOGraphicsFamily: `IOFramebuffer::handleEvent`, `startThread`, `open`, `processConnectChange`, `getGraphicsSystemWorkLoop`,
  `getControllerWorkLoop`.
- IOAcceleratorFamily2: `enableAccelerator`, `getPlaneIOSurface`, `writePerformanceStats`, a reserved slot,
  `IOAccelSysMemory::withMemoryDescriptor`; **531 thunk targets**, **16 vtables** (468 slot checks), **6 base metaclasses**
  (`src/kext/accel/ioaccel_*.inc`, generated from KDK 26.5.2).
- IOSurface: 15 accessor functions.

This is by far the largest use by count. It needs only a symbol reader, not a patcher.

**C. Function routing (inline trampolines).** 39 distinct functions are routed:

| Target | # | Functions | Virtual? |
|---|---:|---|---|
| IONDRVSupport (`IONDRVFramebuffer::`) | 17 | doDriverIO, start, getVRAMRange, getApertureRange, setCursorImage, setCursorState, getAttribute, setAttribute, getAttributeForConnection, getTimingInfoForDisplayMode, registerForInterruptType, unregisterInterrupt, setInterruptState; VSLNewInterruptService, VSLDisposeInterruptService, VSLDoInterruptService, VSLPrepareCursorForHardwareCursor | 13 virtual, 4 static (called by the NDRV library) |
| IOGraphicsFamily | 7 | `IOFramebuffer::` start, setPowerState, open, newUserClient, _extEntry, notifyServer; `IODisplay::readFramebufferEDID` | 5 virtual but routed in the base class (they catch every subclass's `super::` call); 2 non-virtual |
| IOAcceleratorFamily2 | 3 | `IOGraphicsAccelerator2::` newUserClient, disableAccelerator, acceleratorWaitEnabled | routed in the base, for Apple's `AppleParavirtAccelerator` objects |
| AppleGFXHDA | 4 | gfxMatchedHandler, locateAssociatedGraphicsController, createAudioOutputEngineDP, activateAudioEngines | debug only |
| IOPCIFamily | 1 | `IOPCIDevice::extendedConfigRead16` | debug only |
| Kernel | 7 | `cs_validate_page` (Long), `mac_file_check_mmap`, `is_io_service_open_extended`, `is_io_object_get_class` (Long), `is_io_registry_entry_get_property_bin_buf`, `IOService::matchInternal`, `IOService::registerPowerDriver` | non-virtual, or a base-class method called on every service |

**D. Binary patching.** We use none of Lilu's patch APIs. The user-space patches (the AppleMetalOpenGLRenderer vendor test and raster
call, and AppleParavirtGPUMetal's `featureProfile` set to Mac2) are written by our own code in the routed `cs_validate_page`, as pages come
in (`pvgpu.cpp`). They depend on Lilu only through that route. `FileIO::readFileData` checks the renderer's bytes on disk first.

**E. Plain utilities.** `plugin_start.cpp` provides the kmod start function, the `AMDRadeonRDNA4` IOService on IOResources (the
`IOKitPersonalities` entry), and the run-mode, kernel-version and `-rdna4dbg` gating. Also `FunctionCast`, `getKernelVersion`,
`KernelVersion`, `FileIO::readFileData`. All of these are trivial to replace.

## 2. What a standalone replacement takes, per group (macOS 11 to Tahoe 26, x86_64)

### A. Kext-load notification: easy, and largely done

Lilu learns about loads by routing `OSKext::saveLoadedKextPanicList` (and `OSKext::unload`). That is itself an inline kernel route. It
then reads only the newest `kmod` per call, so a kext loaded by another kext at the wrong moment can be missed (the SimpleHDA case).
Replacements, in order of preference:

1. **Poll the `kmod` list**, as `lateNdrvCheck` already does: a 20 ms poll until 60 s, then 2 s until 120 s. It is cheap, card-proven,
   and beat Lilu's own notice by ~20 ms on normal boots. Its only requirement is the address of the kernel's `_kmod`, which is not
   exported. That is the symbol reader of group B. Kexts in the boot KC (IOSurface, IOPCIFamily) are already in the list when we start.
   The System-KC kexts appear once the system KC is ready (18 to 24 s on the rig).
2. **IOService matching notifications** (`addMatchingNotification` with `gIOFirstPublishNotification` and friends, exported IOKit KPI)
   tell us when an object is published, not when a kext loads. For IONDRVSupport that is too late: the routes must be in **before** the
   boot `IONDRVFramebuffer` starts. The 2026-11-21 dead end applies: rematching after an unrouted start never brought the card back. They
   could replace polling for IOSurface or IOAcceleratorFamily2, but polling already covers those.
3. **Loading the kext ourselves** with `OSKextLoadKextWithIdentifier` (Libkern KPI), as SimpleHDA does, gives a synchronous point
   after which the kmod exists. We would still have to wait for the system KC, and SimpleHDA's experience shows that a load can send
   personalities to matching before our routes are in. Not tested, and not obviously better than polling.

Cost: ~100 lines (one generic version of `lateNdrvCheck` driving all seven kexts), plus a card test of the boot order. On its own this
removes the `onKextLoad` dependency and both Lilu races we have hit. It still needs a symbol reader for `_kmod` and the kexts' symbols,
which can stay Lilu's `solveSymbol` and `updateRunningInfo` until group B is replaced.

### B. Symbol lookup: moderate effort, low runtime risk

Since macOS 11, every kernel collection keeps its `__LINKEDIT` in memory (Lilu's `kern_mach.cpp` relies on this). A standalone reader
has to:

- find the boot KC's `MH_FILESET` header and the kernel's own Mach-O header in memory. The kernel's `_mh_execute_header` is not
  exported. One way is to scan down page by page from the address of an exported kernel function to `MH_MAGIC_64`, as Lilu's
  `kcGetRunningAddresses` does in effect. `vm_kernel_slide` is not exported either, so the slide comes from the header's own `__TEXT`
  vmaddr.
- for a kext, start from `kmod_info->address` (its Mach-O header inside the KC). Its `LC_SYMTAB` offsets point into the **KC's**
  `__LINKEDIT`, not the kext's own. This is why `updateRunningInfo` had to be called before `solveSymbol` worked in the late path
  ("no loaded symbols buffer found", 2026-10-22). The system KC is a second `MH_FILESET` with its own `__LINKEDIT` and its own slide.
- look up `nlist_64` entries by name. A linear scan is fine: we resolve ~600 names once per boot. The accel thunks are already one
  pass per kext.

Cost: ~300 to 400 lines of Mach-O parsing. Lilu's `kern_mach.cpp` is 1,156 lines, but much of it is decompression, disk reading,
pre-11 prelinked kernels and 32-bit. The code only reads memory, so a mistake gives "symbol not found" rather than a panic, as long
as the reader bounds-checks every load command. It can be developed as a host test against a kernel collection file (`/System/Library/KernelCollections`),
then checked on the card by comparing its addresses with Lilu's in the same boot.

### C. Inline routing: the hard part

What Lilu's `routeFunctionInternal` and `createTrampoline` do, and what we would have to reproduce:

1. **Instruction-length decoding** of the target's prologue (Lilu: `Disassembler::quickInstructionSize` on `hde64`, ~400 lines, own
   BSD-style licence in `lib/Lilu/hde/LICENSE.txt`). Note that Lilu copies the prologue "assuming it is PIC" and does **not** fix up
   RIP-relative instructions. Its 6-byte "medium" slotted jump exists because 11.0 prologues like `mov rax, <vtable>` follow very
   short prologues. We would inherit the same limits or have to do better.
2. **Trampoline memory that can execute.** Lilu keeps a static array in its own `__TEXT,__text` and writes it with write protection
   off. We would do the same in our `__TEXT`. Allocating fresh executable kernel memory is not something a third-party kext can do
   cleanly on 11+.
3. **Writing kernel text.** On x86_64 there is no KTRR/CTRR (those are Apple Silicon only). Kernel and KC text pages are mapped
   read-only, and Lilu clears `CR0.WP` on the current CPU with interrupts off (`MachInfo::setKernelWriting`, via
   `ml_set_interrupts_enabled`, a Libkern KPI). That still works on Tahoe 26.6.2 x86_64: every Lilu plugin on the rig depends on it.
   An alternative that avoids flipping CR0: translate the address with `pmap_find_phys(kernel_pmap, va)` (both in
   com.apple.kpi.unsupported) and write through the physmap alias (we already find `physmap_base` for PVGPU), or call `ml_phys_write_*`
   (unsupported KPI). The physmap is mapped read-write. Neither method is atomic for a 14-byte jump while other CPUs may be running the
   function. `cmpxchg16b` on a 16-byte-aligned function entry (clang aligns functions to 16) would make the jump appear atomically.
   That is better than Lilu, which writes byte ranges with interrupts off on one CPU only.
4. **Cache and W^X.** x86 keeps instruction caches coherent for self-modifying code on the same CPU. For cross-modifying code
   (another CPU executing the target), Intel recommends a serialising instruction on the other CPUs, and nobody does that today. There
   is no W^X enforcement for kernel text on x86_64 beyond the page bits that the methods above bypass. As far as I know Tahoe x86_64
   does not enable kernel CET shadow stacks. A trampoline that returns normally would be fine under them anyway, but I have not
   verified this.
5. **Coexisting with Lilu, which stays loaded.** This is the requirement that matters most for "Lilu stays in the EFI". Lilu's
   multi-route protocol is **in-band**: `readChain` looks at the first bytes of the target. `FF 25 00000000 <abs64>` is a long jump,
   `FF 25 <disp32>` is a medium (slotted) jump, `E9 <rel32>` is a short jump. Lilu chains onto a long or medium jump it finds there,
   and **panics** on a short one ("previous plugin had short jump type on a multiroute function"). We already hit this once
   (`cs_validate_page`, RestrictEvents and others: our route had to become `routeMultipleLong`). A standalone writer must:
   - always write the 14-byte long form (or Lilu's medium form) on any function another plugin may also route;
   - chain correctly when it finds Lilu's long, medium **or short** jump already there (its trampoline target becomes our "original");
   - never take Lilu's `kernelWriteLock`, which is private, so it cannot serialise against Lilu. The two patchers would race only if
     both write the same function at the same moment. Lilu patches at its policy-init time and on kext loads; we would patch from our
     start and our kmod poll. The windows can overlap for System-KC kexts that both of us watch.

Cost: ~400 to 600 lines, plus `hde64`. This is the code most likely to produce panics with no log: a wrong prologue copy resets the
machine early in boot, before NVRAM can keep a panic, as the `cs_validate_page` short-jump panic did (a reset right after
"console relocated", no panic log). Every one of the 39 routes would
have to be card-verified again.

**Is there an IOKit way around routing?** For some routes, partly:

- The **13 virtual `IONDRVFramebuffer` overrides** could, in principle, become overrides in a class derived at run time from
  `IONDRVFramebuffer`. That is the technique `rdna4accel.cpp` uses for `IOGraphicsAccelerator2`: thunks, solved vtables, and a metaclass
  link patched at load. That class would then need its own personality winning the match on the display nubs. Two things make this
  doubtful. The boot NDRV is used up by the first framebuffer that starts (the 2026-11-21 dead end). And the four `VSL*` statics are
  called through the NDRV library tables, not virtually, so they would still need patching.
- **Vtable-slot patching** (8 aligned bytes in a `__DATA_CONST` vtable) is simpler and atomic, needs no disassembler and no
  trampoline. But it only catches virtual dispatch on that one class. It misses `super::` calls, which is exactly why the
  IOFramebuffer and IOGraphicsAccelerator2 routes are made in the base class. And it misses calls the compiler devirtualised.
- **MAC policy** instead of routing `mac_file_check_mmap`: a policy of our own can only deny more. The framework combines the
  decisions of all policies, so a policy cannot turn the sandbox's deny into an allow. No.
- **`cs_validate_page`, `is_io_*`, `IOService::matchInternal`, `IOFramebuffer::_extEntry` and `notifyServer`** are private,
  non-virtual functions with no KPI or subclass hook.

### D. Binary patching

Nothing to replace: our user-space patches are applied by our own code inside the routed `cs_validate_page`, so they follow group C.
`FileIO::readFileData` becomes ~10 lines around `vn_rdwr` (BSDKernel KPI).

### E. Utilities

The kmod start function and the IOResources IOService replace `plugin_start.cpp` (~50 lines). `src/kext/common/kmod_info.c` already exists by
hand, and `_realmain`/`_antimain` would point at our own functions. `getKernelVersion()` becomes `version_major`, `FunctionCast` becomes
`reinterpret_cast`. The run-mode gating (normal, installer/recovery, safe mode) and the kernel range `BigSur..Tahoe` become our own
checks. One behaviour change to note: Lilu disables itself, and so us, on `-s` single-user boots (issue 22). A standalone kext would
run there unless we add the same check.

## 3. "Lilu stays in OpenCore, but we no longer depend on it": is that meaningful?

- **A soft dependency on the running Lilu** (no `OSBundleLibraries` entry, Lilu's API resolved at run time) is **not** worth it. With
  no dependency, every Lilu symbol must be resolved by us. Our binary may not leave them undefined: OpenCore drops a kext with unbound
  symbols, as `tools/build/check-undefined.py` warns. Resolving Lilu's own symbols needs the group-B reader anyway. On top of that, the
  start order becomes unknown. Without the dependency we may start before Lilu (`requestAccess` returns `Offline`) or after Lilu has
  closed its API at patcher activation (`TooLate`). Either way the hooks are lost, with no fallback. It costs the hard part and gains
  nothing.
- **OpenCore `Kernel → Patch` only.** These are static find/replace byte patches, applied at boot to the kernel and to kexts in the
  **boot** KC. IONDRVSupport, IOGraphicsFamily, IOAcceleratorFamily2, AppleGraphicsDeviceControl and AppleGFXHDA live in the **system**
  KC, which OpenCore does not patch. `Kernel → Force` cannot move them into the boot KC on Tahoe (`own-accelerator-option-d`). A
  byte patch cannot jump into our kext either: the patch syntax has no way to name another kext's symbols. Even inside the boot KC,
  where the jump distance would not change with the slide, OpenCore will not compute it. None of our hooks is a constant change. So
  `Kernel → Patch` replaces none of the 39 routes.
- **A vendored subset of Lilu's patcher compiled into our kext.** This is legal and the cheapest way to drop the dependency.
  Lilu is BSD-3 (`lib/Lilu/LICENSE.txt`, "Copyright (c) 2016-2018, vit9696"), `hde` has its own BSD-style licence, and we already ship
  `Contents/Resources/LICENSE.Lilu` (checked in the 0.5.9 RELEASE bundle). `docs/licenses.md` would need its Lilu row widened from
  "`plugin_start.cpp`, compiled in" to the copied sources, plus an `hde` entry. The subset: `kern_patcher.cpp` (935 lines) without
  `LILU_KEXTPATCH_SUPPORT`, using our kmod poll instead; the parts of `kern_mach.cpp` (1,156) for in-memory KCs; `kern_disasm.cpp`
  (274) with `hde64`; small helpers from `kern_util`. About 2,500 lines, renamed into our own namespace so nothing clashes with the
  real Lilu. What remains is the coexistence point from C.5: two copies of the patcher in one kernel, each with its own write lock.
  The in-band chaining works between them as long as both use long jumps on any function they share.
- **What breaks today if Lilu loads after us or is absent?** Today the kext cannot load at all without Lilu: its dependency is
  unresolved and OpenCore or the kernel refuses it. The order is guaranteed by the dependency, so "Lilu after us" cannot happen. Once
  independent, Lilu's absence would break nothing of ours. Lilu loading later would be fine if our routes use the long form. Lilu
  loading **earlier** with a plugin that short-jumped a function we route would require our writer to chain onto an `E9`.

## 4. Hooks with no route that avoids inline patching

"Lilu-free" can mean two things. **Without Lilu but with our own patcher**: every hook has a route. **Without inline kernel-text
patching at all**: the following 26 of 39 routes have none, so the kext would lose these features:

- Kernel (7): `cs_validate_page` (OpenGL renderer, Mac2), `mac_file_check_mmap` (WebKit GPU process), `is_io_service_open_extended`,
  `is_io_object_get_class`, `is_io_registry_entry_get_property_bin_buf`, `IOService::matchInternal`, `IOService::registerPowerDriver`.
- IOGraphicsFamily (7): the four virtual `IOFramebuffer` base routes (they must catch `super::` calls), `_extEntry`, `notifyServer`,
  `IODisplay::readFramebufferEDID` (routed for all displays).
- IONDRVSupport (4): the `VSL*` statics.
- IOAcceleratorFamily2 (3): the base-class routes that act on Apple's paravirtual accelerator.
- IOPCIFamily and AppleGFXHDA (5): debug-only routes.

The other 13 (virtual `IONDRVFramebuffer` overrides) could become a run-time-derived subclass. That is unproven, and the boot NDRV
ownership puts it in doubt.

## 5. Options

| # | Option | Effort | Risk | What it gains |
|---|---|---|---|---|
| 0 | Stay a Lilu plugin as today | none | none | – |
| 1 | Our kmod poll for **all** kext-load notices; Lilu's `KernelPatcher` kept | 1 to 2 days + one card boot series | low (extends the card-verified `lateNdrvCheck` path) | removes `onKextLoad` (8 registrations) and the class of "Lilu missed the load" races (SimpleHDA, IOSurface); fewer moving parts at boot |
| 2 | Option 1 + **vendor Lilu's patcher** (renamed), drop `as.vit9696.Lilu` | 1 to 2 weeks incl. card re-verification of all 39 routes | medium to high: two patchers in one kernel; early-boot resets with no log if a prologue copy goes wrong | the kext loads with or without Lilu; no `maxKernel`, `-s` or Lilu release coupling |
| 3 | Option 1 + **own reader and route writer** from scratch | 2 to 4 weeks | highest: new disassembler use, trampolines and chaining, all untested | the same as 2, smaller code, atomic jump writes; but it re-learns what Lilu already learned |
| 4 | Turn the 13 virtual `IONDRVFramebuffer` routes into a run-time-derived subclass | 1 to 2 weeks, uncertain | high (NDRV ownership at boot) | 13 fewer inline routes; does not remove the need for a patcher |
| – | Soft run-time dependency on Lilu | as 3 | high | nothing (see section 3) |
| – | OpenCore `Kernel → Patch` | – | – | covers none of the routes (see section 3) |

## 6. Recommendation

**Stay a Lilu plugin, and do option 1 when it is convenient.** Do not start options 2 to 4 without a concrete trigger.

> This recommendation assumes OpenCore. If the target is a macOS 27 boot without OpenCore, read section 7 instead: what
> decides the design there is **when** our kext can load, not whether Lilu is present.

Reasons:

- Every machine that runs this driver already loads Lilu: VirtualSMC needs it on every Hackintosh. "Lilu absent" is not a real
  configuration for our users. The real benefit of independence is decoupling from Lilu's load-notice timing and its gating, not from
  Lilu itself.
- The two Lilu-related boot failures we have actually had were both **load-notice** problems (SimpleHDA with IONDRVSupport, IOSurface
  missed on Sequoia). Both were fixed by walking the `kmod` list ourselves. Option 1 makes that the only path, for all seven kexts, and
  costs little.
- The hard part, the route writer, is mature in Lilu and shared by every plugin on the machine. Replacing it means re-verifying 39
  routes on the card, adding a second patcher that must chain with the first, and taking on the risk of early-boot resets with no log.
  That is a lot of work and risk for something our users would never notice.
- The `cs_validate_page` short-jump panic is the coexistence rule we would have to keep forever, in our own code, if we wrote our own
  patcher.

Triggers that would justify option 2 (vendoring, not option 3):

- Lilu stops supporting a macOS we need, or regresses on Tahoe.
- The `-s` or safe-mode behaviour, or the `maxKernel = Tahoe` gate, becomes a real problem.
- A route turns out to need behaviour Lilu will not offer, for example atomic jump writes.

If option 2 is taken, do it in this order: option 1 first, then the symbol reader, checked against Lilu's `solveSymbol` addresses in the
same boot, then the route writer, one target kext at a time, with Lilu still loaded throughout.

## 7. Update (same day): booting macOS 27 without OpenCore

Sections 1 to 6 assume OpenCore injects both Lilu and our kext into the boot kernel collection. Apple ships no Intel
release of macOS 27, and the projects that start it on x86_64 PCs are moving away from OpenCore. This section looks at
what that changes. It is based on reading third-party material on 2026-12-20; none of it was run here.

### 7.1 What these projects do (December 2026)

- **Liberator** (github.com/nullmoth/liberator, last pushed 2026-12-16). I read its README, `docs/HOW-IT-WORKS.md`, its
  kernel-collection script and its driver installers.
  - macOS 27.2 (26B123) runs on **Apple's Intel kernel and Intel kext builds, taken from the Kernel Debug Kit**.
    `kit/laydown/make-kernel-collections.sh` lays them out and builds the boot and system kernel collections with
    bspatch deltas. The deltas hold the link data and Liberator's own changes. So the kernel is still x86_64, and our
    kext stays x86_64.
  - Third-party drivers go into an **auxiliary kernel collection**. It is linked from Tahoe's kmutil, because macOS 27's
    kmutil links only for Apple silicon. Liberator's own launchd job (`com.nullmoth.auxkcload`) loads it, by their
    measurement **about 56 s** into the start.
  - Today Liberator itself **still boots through OpenCore** and keeps Lilu in it on macOS 27, with `-lilubetaall`
    (`kit/v3-kit.json`, `kit/kept-components.json`). Early drivers come from there, including their RX 9000 bring-up
    kext `Navi48Bringup27.kext`. Its own Rust UEFI loader (`loader/`) is called experimental and tested in QEMU only.
  - Its `docs/COMMUNITY-DRIVERS.md` lists our driver (`AMDRadeonRDNA4.kext`, release 0.5.0, "Lilu plugin") as an
    experimental opt-in. Its RX 9000 package (`kit/driver_rdna4/install-rdna4.sh`) links two card kexts, named
    RDNA4FB and Navi48Accel, into the auxiliary collection.
- **Stela and Stambha** run Apple's **arm64** macOS 27 on x86 PCs. A resident UEFI program translates the whole
  system, kernel included, to x86-64, and models an Apple-silicon Mac (an M2 Mac mini). Stela's author withdrew it on
  2026-11-22, per kextcache.com. **Stambha** (github.com/garvitsurana271/stambha) carries it on: GPL-2.0, release 0.6.6,
  last pushed 2026-12-17. Its README calls AMD graphics experimental: RX 6000 and RX 7000 boot, RX 9000 is "in testing".
  I read its README and its source tree.
  - **The GPU is driven on the host side, by Linux's amdgpu.** The UEFI program vendors Linux's `drivers/gpu/drm/amd`
    (`third_party/linux.sparse`, `crates/stela-linux`). Its own comments name Navi 48 (GC 12.0.1), and amdgpu already
    supports RDNA 4.
  - **Metal also runs on the host.** Metal work is compiled from AIR for AMD with Mesa's ACO and LLVM back ends
    (`crates/stela-driver-gpu/src/amd/hosted`).
  - **macOS sees only a stand-in GPU.** The guest has an **arm64** kext, `StelaGPU` (`guest/stela-gpu/kext`, provider
    `AppleARMIODevice`, links IOGraphicsFamily), and a Metal bundle that forwards to the host.
  - **There is nothing for our kext or for Lilu there.** The kernel is not x86_64, there is no IONDRVSupport, and the
    card belongs to the host, not to macOS.
- **Hao** (lythka/hao-patcher) targets real Intel Macs with Tahoe's Intel kexts and OpenCore Legacy Patcher. It is not
  a PC path.

### 7.2 What changes without OpenCore

Without OpenCore, nothing in `Kernel → Add` injects Lilu or us. Two load paths remain for an x86_64 kext:

1. **A boot kernel collection that the installer builds.** Liberator already builds its own (section 7.1), so a loader
   without OpenCore could link third-party kexts into it. This is as early as OpenCore's injection. It has the same
   link limit: a boot-collection kext cannot depend on system-collection kexts such as IOGraphicsFamily or
   IONDRVSupport. Lilu could be linked in there too, but only if the installer does so.
2. **The auxiliary collection.** It loads late (about 56 s on Liberator). But kmutil links it against the boot **and**
   system collections, so a kext there can link IOGraphicsFamily, IONDRVSupport and IOAcceleratorFamily2 directly.

What each path means for us:

- **Path 1 (early, a boot collection the installer builds):** sections 1 to 6 hold, with one change. Lilu is there only
  if the installer puts it there, so options 1 and 2 (our own load notices, then a vendored patcher) stop being
  optional and become the way to keep working on loaders that leave Lilu out.
- **Path 2 (late, auxiliary collection):** the present design fails **whether Lilu is there or not**. The driver works by
  routing `IONDRVFramebuffer::doDriverIO` and its siblings before the boot framebuffer starts (about 10 to 20 s). At 56 s
  the boot `IONDRVFramebuffer` has long since started with Apple's NDRV. The card result of 2026-11-21 applies: matching
  again afterwards never brings the card back. Lilu loaded from the same auxiliary collection would arrive just as late.
  Lilu is also built to be injected by a bootloader.
- **What path 2 makes possible in return:** linking against the system collection. That allows a real `IOFramebuffer`
  subclass of our own, as the kext was before it became a Lilu plugin (`src/kext/display/device.cpp` header), and a real
  `IOGraphicsAccelerator2` subclass, with no run-time thunks and no `solveSymbol` for public C++ symbols.
- **What stays the same on both paths:** the 26 routes of section 4 still need an inline patcher, our own (option 2 or
  3), because Lilu cannot be counted on there. The private kernel symbols (`_kmod`, `_physmap_base`, `cs_validate_page`
  and the rest) still need a symbol reader.

How to handle the macOS 27 kernel version:

- macOS 27's kernel is Darwin 26. Our `PluginConfiguration` stops at `KernelVersion::Tahoe` (25), and Lilu's header has
  no later value.
- Under Lilu, the kext therefore loads on macOS 27 only with `-lilubetaall` (Liberator sets it).
- A standalone kext needs its own range check (section 2.E).

### 7.3 Revised recommendation

- **What decides it:** if a non-OpenCore macOS 27 boot is a target, the deciding question is which load path the
  loader offers our kext, not Lilu:
  - **Early, in a boot collection the loader builds:** do option 1, then option 2 (vendor Lilu's patcher, drop
    `as.vit9696.Lilu`). The driver's design stays as it is. I would make this the plan once such a loader exists for
    PCs.
  - **Auxiliary collection only:** the IONDRV-extension design cannot work. The answer is a native framebuffer and
    accelerator driver linked against the system collection, plus our own patcher for the kernel routes. That is a
    project of its own, much larger than leaving Lilu. Before anyone starts it, two questions need answers:
    1. Can our framebuffer take the card from the already started boot `IONDRVFramebuffer` at 56 s?
    2. Do WindowServer and the login window wait that long?
- **Do now, whatever the answer:** option 1 (our own `kmod` poll for every kext). It is cheap, it is needed on every
  path above, and it does not change the OpenCore setup.
- **On macOS 27 today:** Liberator still starts the PC with OpenCore and Lilu. Our Lilu plugin therefore keeps working
  there, given `-lilubetaall`, until its loader replaces OpenCore.
- **On the translated arm64 path (Stela, Stambha):** the question of dropping Lilu does not arise. Neither Lilu nor this kext
  can run there. Work for the RX 9070 on that path would go into Stambha's host stack (Rust, Linux's amdgpu, Mesa;
  GPL-2.0). What we know about this card and about Metal on RADV still applies there, but none of the kext's code does.
  Only one of the two paths keeps our kext relevant: an x86_64 kernel, as Liberator has it.

### 7.4 Plan for the x86_64-kernel path (chosen 2026-12-20)

This is the path the driver targets. Liberator's own loader (`loader/src/main.rs`, "replaces OpenCore", QEMU only so
far) answers the load-path question for that future.

**What the loader does.** It starts Apple's APFS driver, finds `\System\Library\CoreServices\boot.efi` and chain-loads it.
It injects nothing and patches nothing. So with OpenCore gone, the kernel starts from Liberator's own boot and system
collections, and the auxiliary collection follows at about 56 s, loaded by their launchd job.

**What must be early.** The kexts that cannot wait for 56 s now come from OpenCore: Lilu, VirtualSMC, Liberator's
platform kexts and the RX 9000 bring-up `Navi48Bringup27.kext`. They will all need a place in the **boot** collection
Liberator builds. That collection is currently pinned byte for byte: bspatch deltas, and an auxiliary collection
"linked against exactly this boot collection". So whether, and how, third-party kexts get into it is Liberator's decision.
I have not checked that `kmutil` will put non-Apple kexts in an x86_64 boot collection.

The plan, in this order:

1. **Ask Liberator** how early kexts will load once their loader replaces OpenCore: in the boot collection they build,
   or not at all. That alone decides between the two designs below, and they have the same problem with VirtualSMC.
2. **Now, either way:** option 1 (our own `kmod` poll for all seven kexts) and the symbol reader of section 2.B, checked
   against Lilu's `solveSymbol` addresses in the same OpenCore boot. Both are needed by design A, the reader by design B
   too (private kernel symbols), and both leave today's OpenCore setup working.
3. **Design A, early (our kext in Liberator's boot collection):** our own patcher. Option 2 is preferred: vendor Lilu's,
   renamed. Then drop `as.vit9696.Lilu` and give the kext its own kernel range check. The driver's design stays: IONDRV
   routes, run-time thunks. The boot-collection link limit is the same as under OpenCore, so no direct links to
   IOGraphicsFamily. Lilu may still be loaded beside us, so the route writer must chain with Lilu's.
4. **Design B, late (auxiliary collection only):** a native `IOFramebuffer` and `IOGraphicsAccelerator2` driver linked
   against the system collection, plus our patcher for the kernel routes of section 4. Before any work on it, check
   these on the card:
   - can our framebuffer take the GPU from the boot `IONDRVFramebuffer` at about 56 s?
   - what has WindowServer done by then?

   Today's driver can show this on the OpenCore rig with the Lilu notices held back (`rdna4-ndrvdelay=56000`). The
   2026-11-21 rematch result predicts no.

Small change made meanwhile (2026-12-20): our `PluginConfiguration` ends at Darwin 26 (macOS 27) instead of
`KernelVersion::Tahoe` (25), as a cast because Lilu's header has no Darwin 26 value. That only lifts our plugin's own
bound: Lilu checks its own too (`kern_start.cpp`), so a Lilu release without Darwin 26 still needs `-lilubetaall`, which
Liberator already sets.

#### Step 2 as written (2026-12-20)

Built (RELEASE and DEBUG) and host-tested; **not card-run**. The default boot is unchanged.

- **Own symbol reader:** `src/kext/common/machsym.cpp`. It follows Lilu's `kern_mach.cpp`: the running kernel's header is found from
  `IOLog` down in 1 MiB steps to the boot collection's `MH_FILESET` header, then at that collection's `__TEXT_EXEC`; a
  kext's header is its `kmod_info` address; symbols come from the image's `__LINKEDIT` with every range bounds-checked.
  `make test` runs `test/machsym-test.sh`, which checks it against `nm` on the newest KDK's kernel and kexts and on this
  Mac's kernel collections when they are x86_64 (2026-12-20, Tahoe 26.5.2: every third exported symbol of the kernel,
  IOSurface, IONDRVSupport, IOGraphicsFamily and IOAcceleratorFamily2, about 18,000 in all, agrees).
- **Card check of the reader:** `sudo sysctl debug.rdna4_symcheck=1` compares it with Lilu's `solveSymbol` on 10 kernel
  symbols we use and 9 in IONDRVSupport, IOGraphicsFamily, IOPCIFamily and IOSurface; the log says
  `symcheck: N of M symbols as Lilu finds them`. It only reads.
- **Own kext-load notices:** boot-arg `rdna4-kextpoll=1`. All eight watches (`rdna4WatchKexts`, `src/kext/common/kextwatch.hpp`) then
  go to one poll of the kernel's `kmod` list, lateNdrvCheck's poll made general: every 20 ms to 60 s, every 2 s to
  120 s, then every 10 s while a watched kext is still missing; a kext is handled on the poll after the one that first
  lists it, oldest first. None goes to Lilu's `onKextLoad`. Indices still come from Lilu's patcher (`loadKinfo`, in our
  patcher callback, as Lilu itself would do right after it), and the routes are still Lilu's.
- **Still Lilu's:** `_kmod` is solved by Lilu's patcher; every route; `updateRunningInfo`.

Card test, in this order (one boot each):

1. Default boot, then `sudo sysctl debug.rdna4_symcheck=1`: expect `19 of 19`.
2. `rdna4-kextpoll=1`: expect a `kextpoll: ... handled at N ms` line for each loaded kext (AppleGFXHDA only after
   `debug.rdna4_hda=1`), both displays, the accelerator, Metal and the PV host as on a default boot, then sleep and wake.
3. `rdna4-kextpoll=1 rdna4-ndrvdelay=56000`: what design B would face (section 7.4, step 4).
