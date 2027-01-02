# Where things are

What each directory and file of the repository is. The project's overview, boot arguments, building and the roadmap
are in the [README](../README.md).

## Directories

| Directory | What |
|---|---|
| `src/` | Everything that is shipped, in three parts: |
| `src/kext/` | The kext, `AMDRadeonRDNA4.kext`. |
| `src/gpubundle/` | The driver's user space, `AMDRadeonRDNA4MTLDriver.bundle`: Metal, Vulkan, video, the shader translator and the helpers. |
| `src/gadget/` | The menu bar app, `RDNA4Gadget.app`. |
| `test/` | Host tests (`make test`) and the probes that run on the card. |
| `tools/` | Development scripts by purpose ([tools/README.md](../tools/README.md)). |
| `emu/` | The emulated card: a QEMU device and the EFI driver of its option ROM. |
| `firmware/` | Where a dump of the card's ROM goes; nothing of it is in the repository ([firmware/README.md](../firmware/README.md)). |
| `lib/` | Other projects' code, as submodules: Lilu and MacKernelSDK (the kext), Linux and linux-firmware (its tables and firmware), Mesa, FidelityFX-SDK and FidelityFX-FSR (the bundle), wine (the gadget's FSR 4), FFmpeg (video tests). |
| `docs/` | Notes, plans and the records of the card tests (listed at the end). |
| `Build/` | Everything that is built (not in the repository). |

At the top: `Makefile` (builds everything, with GNU make or BSD make), `AMDRadeonRDNA4.xcodeproj` (a front for it),
`CHANGELOG.md`, `CONTRIBUTING.md`, `LICENSE`.

What depends on what goes one way: the bundle takes the kext's interface and shared headers from `src/kext/`; the kext
takes nothing from `src/gpubundle/`.

## `src/kext/`

`kext.mk` names the kext's objects and builds them, `dirs.mk` lists the directories below for it and for the `Makefile`,
and `Info.plist` is the Lilu plugin's personality and libraries. File names are unique in the kext: an include names the file alone.

### `include/`: the interface to user space, shared by both sides

| File | Purpose |
|------|---------|
| `rdna4compute.h` | The runtime's user-space ABI: selectors, scalar and struct shapes, the dispatch struct. |
| `rdna4mtlc.h` | The Metal translator's interface: requests to `air2amdgpu --serve`, and what a translated shader's blob holds. |
| `rdna4vulkan.h`, `navi48_native_abi.h` | The Vulkan driver's interface (user client type `'N48N'`), from Navi48-MacOS. |

### `common/`: the plugin and what every part uses

| File | Purpose |
|------|---------|
| `plugin.cpp` | Lilu plugin entry: routes `IONDRVFramebuffer::doDriverIO`, recognises our framebuffers, creates the device state, hands NDRV requests to the translator. Checks the local NDRV record mirrors against the SDK at compile time. |
| `kmod_info.c` | kmod glue pointing at Lilu's plugin start and stop. |
| `trial.{hpp,cpp}` | The options and their defaults: boot-arg, then the `rdna4-settings` NVRAM variable, then built in; and options for one test boot, armed in NVRAM (`rdna4-trial`) and marked used before they act. |
| `klog.{hpp,cpp}` | The kext's own log: every line to IOLog and into a ring that `sysctl debug.rdna4_log` reads (and `rdna4-logd` follows into `/var/log/rdna4`). |
| `machsym.{hpp,cpp}` | Symbols looked up in the running kernel and kexts without Lilu (`docs/lilu-independence.md`). Host-tested. |
| `kextwatch.hpp` | Notices of a kext's load: Lilu's, or our own poll of the kernel's list (`rdna4-kextpoll=1`). |
| `pcibar.{hpp,cpp}` | Lifts IOPCIFamily's 1 GiB limit on a BAR, for the full VRAM window (Resizable BAR). Host-tested. |
| `mmio_guard.hpp` | Whether a register offset lies inside BAR5. Host-tested. |
| `vrambench.{hpp,cpp}` | CPU write and read speed of VRAM through BAR0, per cache mode (`rdna4-vrambench`). |

### `amdgpu/`: the card: firmware, power management, interrupts, registers

| File | Purpose |
|------|---------|
| `ipdiscovery.{hpp,cpp}` | Parser for AMD's IP discovery binary: per-card IP versions and register segment bases (what amdgpu uses instead of hardcoded offsets; the key to ASIC portability). |
| `sku.hpp` | Which card this is (RX 9070 XT, RX 9070, RX 9070 GRE, Radeon AI PRO R9700, RX 9060 XT). |
| `amdfw.{hpp,cpp}` | Freestanding parser for AMD firmware containers: common header, LOAD_IP_FW payloads, the PSP secure-OS package. Host-tested against the real blobs. |
| `fwblobs.S`, `fwset.hpp` | The firmware from `lib/linux-firmware/amdgpu/` embedded into the kext (AMD redistributable license): the Navi 48 set (GC 12.0.1) and the Navi 44 set (GC 12.0.0); and which of the two a card takes. |
| `psp.{hpp,cpp}` | Freestanding PSP driver: bootloader component loading, GPCOM ring, command submission with fences, LOAD_TOC, LOAD_IP_FW. Host-tested against a simulated PSP. |
| `hdcpta.hpp` | The HDCP and DTM trusted applications' shared buffers, for the HDCP handshakes on the link (`docs/hdcp-plan.md`). |
| `ih.{hpp,cpp}`, `ihdecode.cpp` | IH v7 ring setup, PCI MSI filter and action, bounded fence waits, vector decode and source accounting. Host-tested decode and ring arithmetic. |
| `sdma.{hpp,cpp}` | SDMA 7 packet builders (WRITE, FENCE, CONST_FILL, COPY) and ring writer. Host-tested. |
| `gfxregs.hpp` | Register map of the compute side (GC 12.0.1, SDMA 7, GC and MM hubs, NBIF HDP remap, PSP and SMU mailboxes) as segment + dword offset pairs. |
| `smu_metrics.h`, `smu_overdrive.h` | Offsets in SMU 14's metrics table (sensors) and OverDrive table (fan control). |
| `linuxref.hpp` | Linux's GC register values on this card, for the draw's comparison log. |
| `mes_v12_api_def.h`, `v12_structs.h`, `dsc_qp444.h` | amdgpu's own definitions: the MES scheduler's frames, the queue descriptors, the DSC tables (the last generated by `tools/gen/pipegen/mkqp.py`). |

### `atombios/`, `dmub/`, `audio/`

| File | Purpose |
|------|---------|
| `atombios/atombios.{hpp,cpp}` | Freestanding, bounds-checked AtomBIOS parser: data tables (connectors, GPIO LUT, firmwareinfo) and the command-function directory. |
| `dmub/dmub.hpp` | DMUB ring command ABI and builders for the VBIOS-family commands (transmitter control v1.7, set pixel clock v1.7, DIG encoder stream setup v1.5). |
| `dmub/dmubload.{hpp,cpp}` | The display microcontroller on the kext's own firmware (`dcn_4_0_1_dmcub.bin` through the PSP, `rdna4-dmubload`), as amdgpu starts it. Host-tested against Linux's own sequence. |
| `audio/audio.{hpp,cpp}`, `audio/audio_linux.inc` | Audio over HDMI and DisplayPort: a monitor's audio from its EDID, and the registers Linux writes for a stream with sound (`docs/audio-plan.md`). |

### `display/`: scanout, modes, the monitors

| File | Purpose |
|------|---------|
| `device.{hpp,cpp}` | `RDNA4Device`: scanout adoption, BAR5 MMIO, VBIOS and IP discovery, lit pipe, AUX and DC_I2C engines and EDID (all extension blocks, E-DDC segments), DMUB ring, SMU, PSP and IH diagnostics, display power, mode table and mode switches, the cold start (`coldStart`) and the mode-1 reset of a real cold boot (`coldReset`, `rdna4-coldboot`). |
| `ndrv.{hpp,cpp}` | Freestanding NDRV `csc` translator: mode list, video parameters, timings, current mode, connection, EDID blocks, DPMS, mode switch. Host-tested. |
| `edid.{hpp,cpp}` | EDID parsers: base block (all descriptors, range limits, established and standard timings via a DMT table, physical size), CTA-861 extension (DTDs, VICs via a CEA-861 table, HDMI VSDB) and DisplayID timings (Type I and VII, and Type X by the CVT formula). |
| `modes.{hpp,cpp}` | EDID (with its DisplayID blocks) to a deduplicated, filtered, deterministically ordered display-mode table with stable IDs. |
| `otgtiming.{hpp,cpp}` | EDID timing to DCN OTG register images, per amdgpu's `optc1_program_timing`. |
| `pipe.{hpp,cpp}` | Lit-pipe discovery (OTG, DIG, link, OPP, HUBP, DP or HDMI) and OTG image to timing inversion. |
| `modeset.{hpp,cpp}` | The mode-switch plan for the lit pipe: HDMI (PLL and transmitter through DMUB, scrambling above 340 MHz) and DisplayPort (stream retimed on the trained link). |
| `pipe2/pipe2.{hpp,cpp}`, `pipe2/pipe2_linux*.inc` | The plans that light a pipe beside the boot display, one generated table per pipe, connector, stream and start timing (HDMI, DisplayPort, DP++ adapters, QHD, 4K, YCbCr 4:2:0, DSC), each with Linux's request timing for the modes it switches to; `pipe2_linux_p0_dp1_uhd.inc` is pipe 0 itself, for the cold start and the boot display's mode switches (`docs/second-pipe.md`). |
| `tools/gen/pipegen/modes-q27g4zr.txt`, `tools/gen/pipegen/modes-y27qf30.txt` | Extra mode rows for the 241.7 and 244.8 MHz QHD starts in `run.sh`. The EDID timing, not the product ID, selects the plan. |
| `dcninit.{hpp,cpp}`, `dcn_init_linux.inc` | Linux's `dcn401_init_hw` on display hardware with nothing running (168 recorded steps), each timing generator's stop, and the DCHUB global timer: the display half of a cold start. |
| `clk.cpp` | The display clocks through the power-management firmware's display mailbox (DALSMC), as amdgpu's DCN 4.01 clock manager: DPM levels, the hard minimums a 4K pipe needs. |
| `cursor.cpp`, `cursor_linux_ref.inc` | The DCN hardware cursor behind the NDRV cursor calls (`rdna4-cursor=1`), and its registers as Linux leaves them, for the comparison log. |
| `flip.{hpp,cpp}` | Page flips of the boot display: the runtime's Present and Restore, and the smoke test after the compute bring-up. |
| `dsc.{hpp,cpp}` | Display Stream Compression: the configuration amdgpu picks for a sink, a timing and a link, and the picture parameter set it sends (`docs/dsc-plan.md`). Host-tested. |
| `drr.{hpp,cpp}`, `drr_linux.inc` | Variable refresh (FreeSync, DisplayPort Adaptive-Sync) as amdgpu programs it (`docs/freesync-plan.md`). |
| `hdr.hpp` | HDR output on DisplayPort: the metadata packet and where the stream encoder sends it (`docs/hdr-plan.md`). |
| `regsnap.{hpp,cpp}` | Register snapshots of what a plan wrote, compared after display sleep and wake (`rdna4-wakediff`). |
| `bochsvbe.{hpp,cpp}` | `VMTEST` only: mode switches on QEMU's `vmware-svga` through the Bochs VBE interface (the one OVMF's GOP uses on that card). |

### `io/`: the links

| File | Purpose |
|------|---------|
| `io/dp/dptrain.{hpp,cpp}` | DisplayPort link training (clock recovery, channel equalisation, retries), as amdgpu does it; everything the hardware and the monitor do comes through callbacks. Host-tested against `test/ref/dp_train_linux.inc`. |
| `io/dp/dpphy.{hpp,cpp}` | What training asks of DCN 4.01: the link encoder registers behind each training pattern and the DMUB transmitter commands (enable, lane drive, disable). Host-tested against the same reference. |
| `io/dp/hpo.{hpp,cpp}` | DisplayPort 2.1 (128b/132b): the HPO stream encoder, its clocks, the output mux and the payload allocation. Host-tested. |
| `io/hdmi/dpdual.hpp` | What a passive DP++ (DisplayPort to HDMI) adapter carries, from its ID block. |

HDMI's own programming is in `display/modeset.cpp` and `display/pipe2/`.

### `gfx/`: the graphics ring

| File | Purpose |
|------|---------|
| `gfxring.cpp` | The graphics ring (PFP and ME) brought up as amdgpu's gfx_v12_0 does, with Linux's clear-state data (`clearstate_gfx12.h`, compiled from `lib/linux`). |
| `pm4.{hpp,cpp}` | PM4 type-3 packet builders (SET_UCONFIG_REG, SET_SH_REG, WRITE_DATA, ACQUIRE_MEM, RELEASE_MEM, DISPATCH_DIRECT) and compute queue writer. Host-tested. |
| `pmidle.cpp` | Idle accounting and the GFX power items of `docs/power-gfx.md`. |
| `isa.hpp` | The few shader instruction words the kext writes by hand (`make check-isa`). |
| `gfx12tri.h`, `gfx12tricol.h`, `gfx12trirun.h`, `pm4build.h` | Command streams an application records itself (two triangles, a dispatch), in C: used by the kext, the Metal driver, `rdna4-run` and the tests. |
| `gfx12_draw.h`, `gfx12_draw_col.h` | Generated: the draws' register state from Mesa's gfx12 data (`tools/gen/gen-gfx12-draw.py`). |

### `compute/`: bring-up, the runtime, the clients

| File | Purpose |
|------|---------|
| `compute.{hpp,cpp}` | `RDNA4Compute`: staged bring-up next to the display path (`rdna4-compute=<stage>`): survey, PSP and SMU firmware, GC firmware and RLC autoload, GC hub and SDMA, a MEC queue, kernel dispatch; sensors and fan control. |
| `runtime.cpp` | The user-space runtime: buffers and programs per connection, dispatches and graphics work on the queues, hung-queue detection, recovery. |
| `userclient.{hpp,cpp}` | `RDNA4ComputeService` (published once stage 6 or 7 finished) and `RDNA4ComputeClient`, the IOUserClient that checks each call and hands it to the runtime. |
| `codeobj.{hpp,cpp}` | Freestanding AMDGPU code-object reader: a kernel's descriptor (RSRC1/2/3, kernarg size, SGPR requests) and the loadable image. Host-tested against clang's output. |
| `mes.cpp` | MES, the GC 12 scheduler firmware: its two pipes' queues and the frames they take (`docs/mes-plan.md`). |
| `n48n.{hpp,cpp}` | The kernel half of the Vulkan driver's interface: one client's buffers, mappings, contexts, submitted work (what a command buffer may be, sequences, waits, when work counts as lost) and the display it may show pictures on. Freestanding, host-tested, and run under the real driver with `test/n48n-host/`. |
| `n48nkext.cpp` | That engine on the card, a user client on the compute service and on the accelerator: buffers from the runtime's heaps and from system memory, the client's page table, its work on the graphics, video and JPEG queues, its pictures on a display (`docs/vulkan-port.md`, `docs/todo-vulkantest.md`). |
| `clientwork.hpp`, `hostrefusals.hpp` | When clients last had work, for the power profile; repeated refusals summed up into one log line. Host-tested. |
| `gfxwait.hpp` | When a late graphics fence means a hang, and whose: the waiting client's work or another's in front of it. Host-tested. |
| `gputimeline.{hpp,cpp}` | A timeline of the runtime's graphics submissions and of the waits for its lock (`docs/gpu-parallel-plan.md`; read with `tools/rig/gpu-timeline.py`). Host-tested. |

### `gpuvm/`: the GPU's memory

| File | Purpose |
|------|---------|
| `gpuheap.{hpp,cpp}` | The 4 KiB-granule VRAM heap. Host-tested. |
| `gpuvm.{hpp,cpp}`, `gpuvmtable.{hpp,cpp}`, `ptpages.{hpp,cpp}`, `vmid.{hpp,cpp}` | The GPU's page tables for the runtime's clients: entry encoders, the table writer, demand-allocated table pages, the VMID pool. Freestanding and host-tested. |
| `vmtree.{hpp,cpp}` | A Vulkan client's four-level page table. Freestanding and host-tested. |
| `vmshared.cpp`, `vmtest.cpp` | Clients' jobs on kernel-owned compute queues (`rdna4-vmshared`), and the address-space self-test (`rdna4-vmid-test`). |
| `pagewalk.hpp` | Whether an address range has any page mapped, read from the CPU's page tables a table at a time. Host-tested. |

### `vcn/`: the video engine

| File | Purpose |
|------|---------|
| `vcn.cpp` | The video engine (VCN 5.0.0) started as amdgpu starts it, its unified queue for decode and encode, its reset after a hung job (`rdna4-vcn`, `docs/vcn-plan.md`). |
| `jpeg.cpp` | The JPEG decoder beside it and its queue (`docs/jpeg-plan.md`). |

### `accel/`: our own accelerator

| File | Purpose |
|------|---------|
| `rdna4accel.{hpp,cpp}` | Our IOGraphicsAccelerator2, derived from Apple's family at run time, which WindowServer and Metal open (`docs/native-driver-plan.md`, option D). |
| `ioaccel.hpp`, `ioaccel_*.inc`, `ioaccel_thunks.S` | Generated from Apple's Kernel Debug Kit (`tools/gen/accelgen.py`): the family's classes, slots, symbols and kexts, and a jump for each base function ours reach. |
| `iosurface.{hpp,cpp}` | The IOSurface kext's functions, found when it loads. |
| `translator.{hpp,cpp}` | The kext's side of the shader translator's daemon. |
| `accelcensus.{hpp,cpp}` | An IOAccelerator-shaped service that logs what Metal asks of it (`rdna4-accelcensus`, `docs/metal-spike.md`). |

### `pvgpu/`: the paravirtual GPU (`make PVGPU=1`, the default)

| File | Purpose |
|------|---------|
| `pvgpu.{hpp,cpp}` | A PCI device on the card for Apple's `AppleParavirtGPU`, and its host, which carries out the Metal command stream on the card (blits, compute, draws, textures, IOSurfaces). Used with `rdna4-accel=0 rdna4-pvgpu=1` (`docs/m0-pvgpu.md`). |
| `pvstream.{hpp,cpp}`, `pvdraw.hpp`, `pvopcodes.inc`, `pvdevinfo.inc` | The stream's decoder, the arithmetic of its draws (also the Metal driver's), and the generated opcode and device tables. Host-tested. |
| `pvscanout.{hpp,cpp}`, `pvhooks.{hpp,cpp}` | The heads as an accelerator's displays, their frames scanned out by the card, and the hooks that keep WindowServer off the real framebuffers then. The native accelerator uses both too. |
| `mtlkernels.h` | Generated: the Metal kernels translated ahead of time (`src/gpubundle/helpers/air2amdgpu/kernels.metal`), for a host without the translator. |

### `shaders/`

The kext's GPU programs, `*.s` (gfx1201 assembly) and `*.cl` (OpenCL C), and what `tools/gen/build-shaders.sh` makes of
them, committed beside them so that a build needs no LLVM: `*_kernel.h` and `*_codeobj.h` (do not edit; `make check-isa`
compares the first with the assembly). Among them `probe.s` (the bring-up's test kernel), `ngg*.s` and `ps*.s` (the
triangles' stages), `bench.cl` (`rdna4-run bench`: LDS, copies, matrix multiplies, Mandelbrot), `scale.cl` and `fsr1.cl`
(scaling, and AMD's FSR 1).

## `src/gpubundle/`

`build.sh` builds the bundle (`make metal-driver`) and its header says where each part goes in it; `install.sh` puts a
built one in place. What ships it is `tools/package/`.

| Where | What |
|------|---------|
| `driver/` | The Metal driver: `RDNA4MTLDevice.mm` (device, resources, encoders, pipelines, OpenGL's side), `RDNA4Mesh.hpp` and `RDNA4MeshGrid.h` (mesh pipelines), `RDNA4Patches.h` (tessellation), `RDNA4RayTree.h` (the tree rays walk), `RDNA4XR.h` (extended-range formats), `RDNA4FXTemporal.mm` (MetalFX's temporal scaler on FSR 3.1). |
| `metal/` | The driver's own Metal functions: `rdna4.metal`, and `fsr3.metal` beside FSR 3.1's passes (`tools/gen/build-fsr3.sh`). |
| `mlx/` | `gemmlib.c`: matrix multiplies (16-bit on gfx12's matrix units, 32-bit on its plain ones), which the translator puts in place of MLX's own kernels; `gemmlib.h` is its bitcode. |
| `include/`, `lib/` | `librdna4`, the C library over the kext's user client (buffers, programs, dispatches, Present and Restore), shipped as `AMDRadeonRDNA4.framework`. |
| `vcn/` | Video on the card. `RDNA4VkVideo` (decoding through RADV's Vulkan Video) and `RDNA4Encoder` (H.264, HEVC, AV1), which all codecs share, and `RDNA4VA.mm`, the driver AppleGVA opens (`docs/avd-interface.md`). |
| `vcn/av1/`, `vcn/avc/`, `vcn/hevc/`, `vcn/vp9/`, `vcn/jpeg/` | Each codec's parser and decoder. HEVC has no parser: AppleGVA hands it parsed. |
| `vcn/videotoolbox/` | The VideoToolbox plug-in: decoders, and the AV1 encoder. |
| `vulkan/` | RADV, Mesa's Vulkan driver, on macOS: the patches, `build-mesa.sh` (`make mesa`), `radv-app.sh`, and `moltenvk/` for the paravirtual mode ([its README](../src/gpubundle/vulkan/README.md)). |
| `helpers/air2amdgpu/` | The shader translator: Apple's AIR to gfx1201 with LLVM (`air2amdgpu.cpp`), mesh and object functions (`mesh.hpp`), ray tracing (`rtlib.c`, its bitcode in `rtlib.h`, what a query keeps in `rtquery.h`, curves in `rtcurve.h`), a patch to LLVM; `build.sh helper` (`make metal-helper`). |
| `helpers/rdna4-run/` | `rdna4-run`: `info`, `selftest`, `bench`, `show`, `anim`, `load` and the test triangles, over `librdna4`. |
| `helpers/rdna4-logd/` | A daemon that follows the kext's log into `/var/log/rdna4`. |
| `helpers/rdna4-iop/` | Sets CoreDisplay's presentation path up at each boot. |
| `helpers/rdna4-fan-apply.sh` | Applies the gadget's fan settings as root. |

## `src/gadget/`

`main.swift` (the menu bar item), `Views.swift` (the popover), `Model.swift` (its state), `Sensors.swift` (the readings),
`Driver.swift` (versions, updates, installing and removing the driver), `Fan.swift` (fan control), `Fsr4.swift` (FSR 4 for
games under Wine), `Localizable.xcstrings` (the translations), `check.swift` (run by `build.sh` before it builds the app).

## `test/`

| Where | What |
|------|---------|
| `atomdump.cpp` | The kext's parsers and engines on the host: the real ROM and captured EDIDs, pipe discovery, DMUB payloads, the NDRV translator, PSP, page tables, the Vulkan engine. |
| `*-test.cpp`, `test-*` | The other host tests, one subject each, run by `make test`. |
| `check-isa.sh` | Every shader word the kext runs, against LLVM's assembler. |
| `ref/` | The tables taken from Linux that the tests compare against. |
| `*-probe.*`, `fillrate.m`, `metal-bench.m`, `pipeline-bench.m`, `mlx-*.cpp` | Programs for the card, one Metal, OpenGL or OpenCL feature each; the first comment says how to build and run one. |
| `translator-pipe.py` | The translator kept for one function after another against one started for each: the same code, and the time. |
| `native/` | The first native-Metal checks (`docs/native-metal-spike.md`), run by `mtlprobe native`. |
| `vulkan/` | The Vulkan driver's test programs (`n48nprobe`, `vkprobe`, `swapprobe`, `winprobe`, `coopprobe`, the FSR 4 probes) and `build-app.sh` (Khronos's `vkcube`, `make vkcube`). |
| `video/` | Decoding and encoding through VideoToolbox and ImageIO, to compare with a CPU decode. |
| `n48n-host/` | The real RADV driver and `n48nprobe` on the kext's Vulkan engine on a Mac, with no kext: a library that answers their IOKit calls with it (`run.sh`). |

## `docs/`

| Subject | Documents |
|------|---------|
| Installing, shipping | [install-tahoe](install-tahoe.md), [packaging-plan](packaging-plan.md), [licenses](licenses.md), [passthrough-proxmox](passthrough-proxmox.md), [lilu-independence](lilu-independence.md) |
| The Metal driver | [native-driver-plan](native-driver-plan.md), [native-metal-spike](native-metal-spike.md), [fsr1-upscaling-plan](fsr1-upscaling-plan.md), [fsr3-metalfx-plan](fsr3-metalfx-plan.md), [fsr2-fsr4-evaluation](fsr2-fsr4-evaluation.md), [baseline](baseline.md) (measurements) |
| The translator | [m3-air-spike](m3-air-spike.md), [m3-air-census](m3-air-census.md) |
| The paravirtual GPU | [m0-pvgpu](m0-pvgpu.md), [m1-stream](m1-stream.md), [m1-opcodes](m1-opcodes.md) |
| How the Metal work began | [spike-hardware-acceleration](spike-hardware-acceleration.md), [metal-spike](metal-spike.md), [metal-readiness](metal-readiness.md), [metal-phase-plan](metal-phase-plan.md), `e1-census/` |
| Vulkan | [vulkan-port](vulkan-port.md), [todo-vulkantest](todo-vulkantest.md) |
| Video | [vcn-plan](vcn-plan.md), [jpeg-plan](jpeg-plan.md), [avd-interface](avd-interface.md), [vt-encoder-interface](vt-encoder-interface.md) |
| Displays | [second-pipe](second-pipe.md), [second-head-ndrv](second-head-ndrv.md), [dsc-plan](dsc-plan.md), [hdr-plan](hdr-plan.md), [freesync-plan](freesync-plan.md), [audio-plan](audio-plan.md), [hdcp-plan](hdcp-plan.md), [todo-dptest](todo-dptest.md) |
| The hardware cursor | [cursor-audit](cursor-audit.md), [cursor-latch](cursor-latch.md), [cursor-ttu](cursor-ttu.md) |
| Power, scheduling, fans | [power-gfx](power-gfx.md), [power-held-back-plan](power-held-back-plan.md), [gfx-pm-audit](gfx-pm-audit.md), [mes-plan](mes-plan.md), [gpu-parallel-plan](gpu-parallel-plan.md), [fan-control-plan](fan-control-plan.md) |
| Clients and their memory | [w13-vmid](w13-vmid.md), [w13-client-access](w13-client-access.md), [vm-client-rootcause](vm-client-rootcause.md), [todo-vmtest](todo-vmtest.md) |
| The first draws | [gfx-rootcause](gfx-rootcause.md), [gfx-ngg](gfx-ngg.md), [gfx-clip](gfx-clip.md), [gfx-context-audit](gfx-context-audit.md), [gfx-draw-audit](gfx-draw-audit.md), [g4-colour](g4-colour.md), [w12k-gfx-submit](w12k-gfx-submit.md), [linux-replay](linux-replay.md), [linux-radv-triangle](linux-radv-triangle.md) |
| Linux on the same card | [linux-ground-truth](linux-ground-truth.md), [linux-groundtruth-diff](linux-groundtruth-diff.md), `hw-logs/` |
| Virtual machines and the emulator | [emu-linux](emu-linux.md), [emu-full](emu-full.md), [boot9-vm-diagnostic](boot9-vm-diagnostic.md) |
| Card test plans and records | [real-card-plan](real-card-plan.md), [final-test-plan](final-test-plan.md), [todo-metaltest](todo-metaltest.md), [opencore-audit-report](opencore-audit-report.md), `validation/` |
| Older working notes | `rootcause/`, `notes/`, [HANDOFF-linux](HANDOFF-linux.md), `start-here.template.txt` |
| The README in other languages | `translations/` |
