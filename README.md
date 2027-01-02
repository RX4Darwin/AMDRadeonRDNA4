<div align="center">

[English](README.md) | [Français](docs/translations/README.fr.md) | [Español](docs/translations/README.es.md) | [Português](docs/translations/README.pt-BR.md) | [Deutsch](docs/translations/README.de.md) | [Dansk](docs/translations/README.da.md) | [Svenska](docs/translations/README.sv.md) | [Íslenska](docs/translations/README.is.md) | [Polski](docs/translations/README.pl.md) | [Türkçe](docs/translations/README.tr.md) | [العربية](docs/translations/README.ar.md) | [فارسی](docs/translations/README.fa.md) | [हिन्दी](docs/translations/README.hi.md) | [Русский](docs/translations/README.ru.md) | [简体中文](docs/translations/README.zh-CN.md) | [日本語](docs/translations/README.ja.md) | [한국어](docs/translations/README.ko.md) | [조선말](docs/translations/README.ko-KP.md)

# AMDRadeonRDNA4

Native RDNA 4 Display and Graphics Driver for macOS

Supported Cards:

Radeon RX 9060 | Radeon RX 9060 XT | Radeon RX 9070 | Radeon RX 9070 XT | Radeon RX 9070 GRE | Radeon AI PRO R9700

[![CI](https://img.shields.io/github/actions/workflow/status/RX4Darwin/AMDRadeonRDNA4/ci.yml?branch=next&label=CI)](https://github.com/RX4Darwin/AMDRadeonRDNA4/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/RX4Darwin/AMDRadeonRDNA4?color=yellow)](LICENSE)
[![Arch](https://img.shields.io/badge/arch-x86__64-blue)](#supported-cards)
[![GPU](https://img.shields.io/badge/GPU-AMD%20Radeon%20RDNA4-red?logo=amd&logoColor=white)](#supported-cards)
[![OS](https://img.shields.io/badge/OS-macOS-grey?logo=apple&logoColor=white)](#macos-versions)
[![Issues](https://img.shields.io/github/issues/RX4Darwin/AMDRadeonRDNA4?color=yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/issues)
[![PRs](https://img.shields.io/badge/PRs-welcome-yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/pulls)
[![Release](https://img.shields.io/github/v/release/RX4Darwin/AMDRadeonRDNA4?color=orange)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases/latest)
[![Contributors](https://img.shields.io/github/contributors/RX4Darwin/AMDRadeonRDNA4?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/graphs/contributors)
[![Downloads](https://img.shields.io/github/downloads/RX4Darwin/AMDRadeonRDNA4/total?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases)
[![Stars](https://img.shields.io/github/stars/RX4Darwin/AMDRadeonRDNA4?style=flat)](https://github.com/RX4Darwin/AMDRadeonRDNA4/stargazers)

![About This Mac: AMD Radeon RX 9070 XT 16 GB on macOS Tahoe 26.6.2](docs/images/about-this-mac.webp)

</div>

A macOS driver for AMD Radeon **RDNA 4** graphics cards (Navi 48: RX 9070 XT, RX 9070, RX 9070 GRE, Radeon AI PRO R9700;
Navi 44: RX 9060 XT, RX 9060) on x86_64 Hackintosh. It is a **Lilu plugin**, injected by OpenCore, built against
MacKernelSDK; it cross-compiles on Apple Silicon and on Linux/WSL.

macOS has no driver for RDNA 3 or RDNA 4: Apple's AMD support ends at RDNA 2, and an RDNA 2 driver cannot be spoofed
onto Navi 48 (its command streams are another architecture's). AMDRadeonRDNA4 drives the card itself:

- **Displays**: up to four, on DisplayPort and HDMI, with the monitor's modes, mode switching, hot-plug,
  display sleep and system sleep. The display controller (DCN 4.01) is programmed by the kext, after `amdgpu`'s
  display core.
- **Metal, OpenGL and Vulkan** for the desktop and apps: the driver carries its own Metal driver for the card, on its
  own accelerator, so WindowServer composites on the card and Metal, OpenGL and Vulkan apps (through MoltenVK) draw on
  it — by default, with no virtual GPU (build with `make PVGPU=1`). macOS's paravirtual GPU driver is kept as an
  alternative (`rdna4-accel=0 rdna4-pvgpu=1`).
- **Compute**: the GFX12 command processor, its rings, memory management and a compute runtime for gfx1201 kernels,
  written from scratch.

Versions and what each one changed are in [CHANGELOG.md](CHANGELOG.md); branches, version numbers and releases in
[CONTRIBUTING.md](CONTRIBUTING.md). Until October 2026 the driver was called RDNA4FB, and older log files carry that
name.

## Supported cards

| Card | Chip | PCI ID (revision) | Status |
|---|---|---|---|
| <sub>Radeon RX 9070 XT</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC0`)</sub> | <sub>**Supported.** The card everything is developed and tested on.</sub> |
| <sub>Radeon RX 9070</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC3`)</sub> | <sub>**Supported, run by users.** The desktop on the driver's own accelerator with Metal and OpenGL: Sequoia 15.8.2 with three 4K displays (a contributor, PRs 45, 61, 119, 125), Tahoe 26.7.3 with two DisplayPort displays and a 5K display at 240 Hz (issues #106, #124).</sub> |
| <sub>Radeon RX 9070 GRE</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC2`)</sub> | <sub>**Supported, run by users.** On a revision `0xC2` card under Tahoe 26.7.2 the desktop composites on the card with Metal from 0.4.0 (issue #10); under Sequoia 15.8.3 the accelerated desktop runs on 0.5.4, where Weather.app aborts compiling a Metal Performance Shaders kernel (issue #108, open). Its 48 compute units are reported.</sub> |
| <sub>Radeon AI PRO R9700</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7551`</sub> | <sub>**Supported, run by a contributor.** Passed through to Sequoia 15.8.1 in a Proxmox VM: the desktop on the driver's own accelerator at 3440x1440, Metal games, mode switches and the boot display at its own refresh rate (PRs 46-49, 55, 56). Its memory clock hold for short vertical blanks and the GFXOFF guard for VMs are in PR 54 (open). Not run on bare metal yet.</sub> |
| <sub>Radeon RX 9060 XT</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590` (`0xC0`)</sub> | <sub>**Experimental: run by users only.** On an RX 9060 XT 8 GB (Tahoe 26.6.2, two HDMI displays, issue #34) the whole bring-up runs and WindowServer composites on the card: Liquid Glass, Metal, HDMI at 144 and 240 Hz. On an RX 9060 XT 16 GB in a machine with an Intel iGPU (Tahoe 26.7.2, issue #42) the bring-up finishes but WindowServer aborts while it sets up the displays (open). Another user's RX 9060 XT drives an MSI MP243X at 75 and 100 Hz over DisplayPort (Tahoe 26.7.4, issue #127). Another RX 9060 XT 16 GB runs accelerated with 0.5.11 (issue #162). The kext carries the card's own firmware set (PSP 14.0.2, SMU 14.0.2, SDMA 7.0.0, GC 12.0.0), chosen from the GC version the card reports. Measured on an RX 9060 XT 16 GB under Linux: the same register bases and `GB_ADDR_CONFIG` as the RX 9070 XT, 2 shader engines and 32 compute units, its VBIOS's display paths (two DisplayPort, one HDMI) parsed by the host tests, and the kext's triangle and colour-triangle streams drawing right; the kext also runs through every bring-up stage in the emulator with that card's VBIOS and firmware (PR 17). It has not been run on a Navi 44 card here.</sub> |
| <sub>Radeon RX 9060</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590`</sub> | <sub>As the RX 9060 XT, untested; it is named and counted as an RX 9060 XT (32 compute units) for now.</sub> |

Everything that differs between the cards (VRAM size, shader engines, display paths, the compute pool's place) is read
from the card, not assumed (`src/kext/amdgpu/sku.hpp` holds only the names and compute-unit counts). One kext carries the firmware of
both chips when both sets are in `lib/linux-firmware/amdgpu/` (`tools/build/fetch-firmware.sh` fetches both); a card whose set the
build lacks stops at the firmware stage with a message that says so.

On an RX 9060 XT under Linux, reading the display engine's registers one after another (`tools/linux/linux-capture.sh`)
froze the machine at `ODM_MEM_PWR_CTRL2`; the kext never reads it, and `docs/emu-linux.md` has the details.

## macOS versions

| macOS | Status |
|---|---|
| <sub>macOS 27 (x86_64 kernel, e.g. Liberator)</sub> | <sub>**Not run yet**. The kext accepts Darwin 26; Lilu itself needs `-lilubetaall` there until a Lilu release supports it.</sub> |
| <sub>**Tahoe 26.6.2**</sub> | <sub>**Tested**: the main test system. Everything in *Features* runs here, Metal, OpenGL and Vulkan included.</sub> |
| <sub>Tahoe 26.7.2 - 26.7.5</sub> | <sub>**Reported by users**: the desktop on the driver's accelerator on RX 9070 XTs (26.7.3, issues #23 and #40 and a contributor's PRs), an RX 9070 (26.7.3, issues #106 and #124), an RX 9070 GRE (26.7.2, issue #10); an RX 9060 XT's displays (26.7.4, issue #127) and bring-up (26.7.2, issue #42). Not run here.</sub> |
| <sub>Tahoe 26.0 - 26.6.1, 26.8 and later</sub> | <sub>**Needs testing.** The displays and compute should run as on 26.6.2. OpenGL on the card needs Tahoe 26.6.2's renderer (the kext patches it as it loads; any other version stays in software), and the driver's IOSurface lookup follows 26.6.2's IOSurface internals.</sub> |
| <sub>**Sequoia 15.8.2**</sub> | <sub>**Tested** by a contributor (Jan Claußen) on an RX 9070: the desktop on the driver's own accelerator with three 4K displays (two behind passive DP++ adapters), hot-plug, and OpenGL windows (kitty) on the driver's Metal device; frame pacing for GL apps (Mixxx), the video wallpaper and hardware video (PR 45). System sleep is not usable on that machine (`rdna4-syssleep=0`).</sub> |
| <sub>Sequoia 15.8.1, 15.8.3</sub> | <sub>**Reported by users**: an AI PRO R9700 passed through to 15.8.1 in a Proxmox VM (a contributor, PRs 46-49, 54-56) and an RX 9070 GRE on 15.8.3 (issue #108), both with the desktop on the driver's accelerator. Not run here.</sub> |
| <sub>Sequoia 15.0 - 15.7</sub> | <sub>**Needs testing.**</sub> |
| <sub>Sonoma 14, Ventura 13, Monterey 12</sub> | <sub>**Needs testing.** The kext builds for macOS 11 and later, but nothing of it has been run on them.</sub> |
| <sub>**Big Sur 11.6.6 / 11.7.10**</sub> | <sub>**Tested** for the displays (two displays, mode switching, hot-plug, display sleep) and compute, until October 2026. Metal and the driver's accelerator were never run on it.</sub> |

Lilu **1.7.1 or newer** is needed on macOS 26 (older Lilu turns itself off there).

## Features

### Displays

- The display the firmware (GOP) lit is taken over without a flash or a reset: its EDID read over DisplayPort AUX or
  HDMI DDC, its modes offered to macOS, the monitor named in System Settings.
- **Mode switching** on DisplayPort and HDMI, from the monitor's EDID modes: HDMI up to 600 MHz (HDMI 2.0, scrambled, for a
  monitor that announces SCDC), DisplayPort with the link retrained by the kext for modes above what the firmware trained
  (2560x1440 at 144 Hz, 3840x2160 at 60 Hz). High refresh rates (1920x1080 at 120 and 144 Hz). For a boot display on the
  card's first DisplayPort connector the kext works out the display engine's timings itself, for any mode up to 3840x2160 and
  a pixel clock of 1080 MHz.
- **Several displays**: up to three beside the boot display (`rdna4-heads`), two tested at once. The kext lights the
  extra pipes itself, with register sequences generated from Linux's own DCN 4.01 code: HDMI on either HDMI connector,
  DisplayPort with the kext's own link training (`rdna4-head2dp=1`), HDMI monitors behind passive DP++ adapters.
- **Hot-plug** of the second display: unplugging takes it offline in macOS, plugging it in lights it again, also when
  it moves to the other HDMI connector. On Tahoe the display has to be connected at boot ([Known issues](#known-issues)).
- **HiDPI and scaled modes**, larger than the monitor ("looks like 2560x1440" on a 4K monitor), scaled on the card.
- **Hardware cursor** on every display, HiDPI included (WindowServer then redraws nothing as the pointer moves).
- **Variable refresh (FreeSync)** on DisplayPort monitors that take it (48-144 Hz on the rig's two), at the monitor's top
  refresh rates, also with HDR on.
- **HDR** on a DisplayPort boot display whose EDID takes HDR10: macOS offers it in Displays, and the monitor gets the HDR
  metadata (PQ) and BT.2020 at 10 bits a component, also in the HiDPI "looks like" sizes (at 60 Hz and the monitor's top
  refresh: drawn at twice the size and scaled down, sharp). HDR in a size below the monitor's 4K runs on its 4K mode of the
  same refresh, scaled up (softer).
- **Audio over DisplayPort**: each DisplayPort display is a sound output, set up from its own EDID, through Apple's own
  GPU-audio driver.
- **Display sleep and system sleep**: the displays sleep and wake; the system sleeps and wakes with the desktop back on
  every display a couple of seconds after a key press (the card is brought up again from nothing after its power
  loss).
- **Cold start**: the display engine can be started with the kext's own display firmware and lit from nothing, even
  after a reset of the card (`rdna4-dmubload`, `rdna4-dcninit`, `rdna4-coldboot`).

### Metal

The driver has its own Metal driver for the card: a Metal plug-in (`AMDRadeonRDNA4MTLDriver.bundle`) that Apple's
Metal.framework loads, running on the driver's own accelerator and command submission — Metal natively, no virtual GPU.
WindowServer and apps use it by default (`src/kext/common/trial.cpp`; `rdna4-accel`, `rdna4-nativews`). Shaders arrive as Apple's
AIR and are translated to gfx1201 by a helper (`src/gpubundle/helpers/air2amdgpu/air2amdgpu.cpp`, LLVM).

- The desktop: WindowServer composites on the card, scanned out by the card's display engine. The login window, the
  Dock, Liquid Glass with its blurred glass, apps' windows, the animated wallpapers.
- Compute (indirect dispatches too) and blits; draws of every form (indexed, instanced, indirect, primitive restart),
  vertex descriptors (dynamic strides too), up to eight colour attachments, blending (dual-source blending too), the
  depth and stencil tests, 2x, 4x and 8x multisampling, sRGB, textures with mip levels, texture views and arrays, 3D
  textures, IOSurfaces.
- **Ray tracing**: acceleration structures (triangles, bounding boxes, curves and instances), ray queries and intersection
  functions in shaders, on the card's ray accelerators — MetalQuake's ray-traced shadows.
- 3D games: MetalQuake in HDR on a 4K display at about 160 frames a second.
- Mesh and object shaders, tessellation, function pointers, dynamic libraries, binary archives, indirect command buffers
  (encoded by the CPU or by a shader), occlusion queries, raster order groups, placement heaps, 8x MSAA, BC-compressed
  textures and GPU timestamps.
- WebGL in Safari and Chrome (Safari's sandboxed GPU process is allowed to load the bundle by `rdna4-webkitgpu`, on by
  default).
- `tools/metal/m1/mtlprobe.m` checks it (`mtlprobe all`).

**Apple's paravirtual GPU** (the default before 0.4.0; now `rdna4-accel=0 rdna4-pvgpu=1`) is kept as an alternative:
macOS ships a Metal driver for the paravirtual GPU of its virtual machines (`AppleParavirtGPU`), and with `make PVGPU=1`
the kext plays its host on the card (`src/kext/pvgpu/pvgpu.cpp`), running Apple's command stream on the RX 9070. It has no ray
tracing, Metal heaps, argument buffers or indirect command buffers, and gives shaders at most 16 textures a stage, so
some apps (Chrome's WebGL via Dawn) do not run on it.

### OpenGL

macOS's OpenGL 4.1 runs on Metal (`AppleMetalOpenGLRenderer`), and so on the card through the driver's Metal device
(`rdna4-accelgl`, on by default), so OpenGL programs draw on the card unchanged: kitty, Mixxx, Sublime Text. Tahoe
26.6.2's renderer only (the kext patches it as it loads).

### Vulkan

- **Through MoltenVK** on Metal: Vulkan apps and games run as on any Mac. The driver's own Metal device has Metal
  argument buffers, so MoltenVK runs on it unchanged; on Apple's paravirtual driver (which lacks them)
  `src/gpubundle/vulkan/moltenvk/install.sh` (once per user) turns them off.
- **RADV**, Mesa's Vulkan driver, built for macOS (`make mesa`, `src/gpubundle/vulkan/`): Vulkan on the card without
  Metal, in windows (`VK_EXT_metal_surface`), up to six programs at once. Programs that use Khronos's loader find it
  through the manifest in the driver bundle (below); `src/gpubundle/vulkan/radv-app.sh` makes a copy of an app built
  against MoltenVK that runs on RADV.

### Video

The card's video engine (VCN 5.0) and JPEG decoder, through RADV's Vulkan Video:

- **Decoding for macOS's own video** (VideoToolbox: QuickTime Player, Safari, Photos' previews): H.264, HEVC (Main, Main
  10, HEIC images), VP9 (8 and 10 bits) and AV1 (8 and 10 bits), up to 4K, and motion JPEG.
- **Encoding** through VideoToolbox's own hardware encoders ("Apple H.264 (HW)", "Apple HEVC (HW)") and the driver's own
  AV1 encoder (8-bit 4:2:0, about 500 fps at 1080p), so AVFoundation exports and apps that ask for hardware encoding use the
  card. Screen recordings (the Screenshot toolbar, QuickTime, `screencapture -v`) are encoded on the card too.
- `ffmpeg -hwaccel vulkan` decodes and encodes on the card through RADV.

On by default; `rdna4-vcn=0` leaves the video engine off, `rdna4-gva=0` keeps macOS's own video in software. `docs/vcn-plan.md` and
`docs/jpeg-plan.md` have the details.

### Upscaling and game settings

- **MetalFX** on the card: its spatial upscaler as AMD FSR 1 and its temporal upscaler as AMD FSR 3.1 (Quake II's and
  MetalQuake's MetalFX settings).
- In [RDNA4 Gadget](#rdna4-gadget)'s Tweaks tab: **Super Resolution** (FSR 1 for games drawn below the screen's size, with a render scale),
  **Anti-Lag** (Anti-Lag 2 for Vulkan games that build it in).

### Scheduling

Each app's graphics work goes to a hardware queue of its own, scheduled by the card's MES firmware (`rdna4-mes`, on by
default; `rdna4-mes=0` puts every app on the one graphics ring as before). WindowServer's queue is kept short
(`rdna4-mesdepth=1`), so an app's frame does not wait behind several of WindowServer's. A Vulkan (RADV) app keeps only one
submission at a time on the graphics ring (`rdna4-n48ndepth=1`), so the desktop does not wait behind a game's queue; `sudo
sysctl debug.rdna4_n48nmes=1` (or `rdna4-n48nmes`) gives Vulkan apps MES queues of their own instead, as a test.
`tools/rig/gpu-timeline.py` records what ran on the card and when.

### Compute

`rdna4-run` and `librdna4` run gfx1201 kernels (as clang builds them) on the card from programs run as root: buffers in VRAM,
DMA transfers, a 3-D dispatch, each client in an address space of its own. SGEMM at 10-12 TFLOPS, the matrix units (WMMA) at
99 TFLOPS in FP16. See *Compute runtime* below.

### Machine learning (MLX)

**Experimental, since 0.5.10.** Apple's [MLX](https://github.com/ml-explore/mlx), built for x86_64 with its Metal backend on
(one line of its `CMakeLists.txt`), runs on the driver's Metal device. All 72 operations that `test/mlx-ops.cpp` checks give
the right results, and random numbers (`mx.random`) work. A 4096x4096 matrix multiply runs at about 28 TFLOPS in FP32 and, on
the card's matrix units, at 124 TFLOPS in FP16.

BF16 uses the matrix units too, and quantized matrix multiplies are among the operations checked. Only single operations have
been tested so far, not a complete model such as a language model.

### Power

- The power-management firmware runs its features: the graphics clock follows the load (3.2 GHz under load, about
  250 MHz idle), the display clocks are held at what the displays need.
- Sensors: temperature, power, clocks and activity (`rdna4-run sensors`), also in the accelerator's `PerformanceStatistics` under
  the keys Apple's AMD drivers use, so Activity Monitor's GPU history, AMD Power Gadget and iStat read them.
- **GFXOFF**: the graphics block powers down when it has been idle for 100 ms (about 3 W less while the screen is still;
  `rdna4-gfxoff=0` turns it off), also while MES schedules the apps' queues (`sudo sysctl debug.rdna4_mesgfxoff=0` keeps
  it on then). While an app (not WindowServer) works it stays on: for 250 ms after a draw and 2 s after a compute dispatch
  (`debug.rdna4_gfxoff_gfx_ms`, `debug.rdna4_gfxoff_ms`), and compute work asks the power-management firmware for its
  COMPUTE profile (`debug.rdna4_workload`). The memory clock scales under the displays.
- **Fan control**: the card's own curve or a custom five-point one, zero RPM included ([RDNA4 Gadget](#rdna4-gadget)).
- Settings that last: `sudo sysctl debug.rdna4_settings="on rdna4-gfxcap=2000"` (the NVRAM variable `rdna4-settings`), taken at
  every boot below a boot-arg of the same name, for `rdna4-pvcursor`, `rdna4-accelgl`, `rdna4-head2dp`, `rdna4-pvfast`,
  `rdna4-hotplug` and `rdna4-gfxcap`. A boot that does not last two minutes turns them off.

## RDNA4 Gadget

<div align="center">

![RDNA4 Gadget: the readings in the menu bar and the Driver, Tweaks, Fans and Gadget tabs](docs/images/gadget.gif)

</div>

A menu bar app for the card and the driver. The installer puts `RDNA4Gadget.app` into /Applications; `make gadget` builds it
from `src/gadget`. It needs macOS 13 or later.

- **Readings**: the card's temperature, and its power if you want it, in the menu bar. A click shows the hotspot, the GPU and
  memory clocks, the load, the fan and the video memory in use, with graphs of the temperature and power of the last two minutes.
- **Driver**: the installed version next to the latest release, with a notification when a new one is out. It installs, updates
  and removes the driver: the kext goes into the EFI that OpenCore booted from, and the old `config.plist` is kept as the way
  back. Test builds are offered only if you ask for them.
- **Tweaks**: Super Resolution (AMD FSR 1) with a render scale and sharpness, MetalFX through AMD FSR, FSR 4 for Windows games
  under Wine, Anti-Lag and Anti-Lag 2.
- **Fans**: the card's own fan curve or a custom one with five points, and whether the fan stops when the card is cool (zero RPM).
- **Other GPU plug-ins**: the SMC keys of a VirtualSMC GPU plug-in (`TGDD`, `TG0P`, ...) are shown where there is one.
- **Languages**: the app follows the macOS language, in the same 18 languages as this README.

## Installing

From 0.6.0 on, the installer does all of it, the EFI partition included:

1. Have **Lilu 1.7.1 or newer** on in `Kernel → Add`, and set `csr-active-config`, `SecureBootModel` and the BIOS as
   under [OpenCore settings](#opencore-settings): the installer warns about the first two and changes neither. Keep a
   known-good copy of your EFI on a USB stick.
2. Open `AMDRadeonRDNA4-<version>.dmg` and the package in it. It is not signed, so macOS refuses it the first time: go
   to **System Settings → Privacy & Security** and click **Open Anyway**. Or in Terminal: `sudo installer -pkg
   AMDRadeonRDNA4-<version>.pkg -target /`.
3. It finds the EFI partition OpenCore started from, mounts it, copies the kext there, adds it to `config.plist` after
   Lilu, turns off other graphics kexts and sets `boot-args`, `NVRAM → Delete` and `ResizeAppleGpuBars`. The old
   `config.plist` and kext stay in `EFI/rdna4-backups`. If it cannot do that safely (no Lilu, a vault, OpenCore on two
   partitions), it says why and changes nothing.
4. Restart.

### By hand

1. Use **Lilu 1.7.1 or newer**.
2. Copy `AMDRadeonRDNA4.kext` (from a release, or `Build/AMDRadeonRDNA4-<version>-RELEASE/`) to `EFI/OC/Kexts/` and add
   a `Kernel → Add` entry **after Lilu**:

   | Key | Value |
   |-----|-------|
   | `BundlePath` | `AMDRadeonRDNA4.kext` |
   | `ExecutablePath` | `Contents/MacOS/AMDRadeonRDNA4` |
   | `PlistPath` | `Contents/Info.plist` |
   | `Arch` | `x86_64` |
   | `Enabled` | `true` |

   No code signing, SIP change or kext approval is involved: OpenCore injects it into the boot collection like Lilu
   itself.
3. Turn off other GPU kexts (WhateverGreen) so that nothing else claims the card.
4. *(Optional)* The card's full 2 MiB flash dump as `ATY,bin_image` under the GPU's PciRoot path in `DeviceProperties`.
   Without it the driver reads IP discovery from VRAM and the VBIOS from the PCI expansion ROM (`Discovery,Source` in
   ioreg says which).
5. **Relax SIP and AMFI** so macOS loads the driver's user-space bundle. The kext and the bundle are signed ad hoc, not
   by Apple, and the bundle lives in `/Library/GPUBundles` (the only place Metal loads a third-party driver from), so
   two concessions are needed — the same ones every comparable driver (including nullmoth's NVIDIA driver) needs:
   - **Filesystem Protections off** in `csr-active-config` (bit `0x2`). An Apple platform binary such as WindowServer
     will not map a non-Apple library while they are on, and this is what makes `amfi_get_out_of_my_way` take effect at
     all; it cannot be worked around from the kext (tested exhaustively on Tahoe 26.6.2). A Hackintosh already runs with
     kext signing off (bit `0x1`), so `csr-active-config = 03000000` is the usual minimum (nullmoth's driver uses the
     looser `0A430000`).
   - **AMFI relaxed** so the ad-hoc signatures are accepted, one of:
     - `amfi_get_out_of_my_way=0x1` in `boot-args` (simplest, what the main test system uses), or
     - [`AMFIPass.kext`](https://github.com/dortania/OpenCore-Legacy-Patcher/blob/main/payloads/Kexts/Acidanthera/AMFIPass-v1.4.1-RELEASE.zip)
       in `Kernel → Add` after Lilu — it leaves AMFI's library validation on for the rest of the system. On a macOS
       newer than the kext build knows (Tahoe needs this with v1.4.1), add `-amfipassbeta` to `boot-args`.
6. Install the user-space driver (Metal, OpenGL, Vulkan) from `AMDRadeonRDNA4-<version>.pkg` of the **same release**
   as the kext, with **Kernel extension** unticked under **Customize**, then restart. What it installs: [Metal, OpenGL
   and Vulkan](#metal-opengl-and-vulkan).

Keep a known-good copy of your EFI on a USB stick while testing. `rdna4-off=1` turns the plugin off and `-liluoff` all
Lilu plugins; macOS then runs its stock framebuffer.

### OpenCore settings

**Install macOS first**, with the kext disabled or with `rdna4-off=1`. The macOS installer and Recovery do not have the Metal
driver from the package. Then enable the kext and install the package.

| Setting | Value | Why |
|---|---|---|
| Lilu | 1.7.1 or newer, in `Kernel → Add` before this kext | Older Lilu turns itself off on macOS 26 |
| Other GPU kexts | WhateverGreen, NootRX and older copies of this driver disabled, their boot-args removed | Only one driver can claim the card |
| `Misc → Security → SecureBootModel` | `Disabled` | Apple Secure Boot refuses kexts Apple did not sign |
| `csr-active-config` | `03000000` or looser | Bit `0x2` lets WindowServer load the Metal driver |
| `boot-args` | `amfi_get_out_of_my_way=0x1` (or AMFIPass), no old `rdna4-*` options | The defaults need no driver options |
| `NVRAM → Delete → 7C436110-AB2A-4BBB-A880-FE41995C9F82` | list `boot-args` and `csr-active-config` | Otherwise OpenCore keeps the stored value and logs `ignored, exists` |
| BIOS | Above 4G Decoding on, CSM off | The card's apertures need it |
| Resizable BAR | On or off in the BIOS. With it on, `Booter → Quirks → ResizeAppleGpuBars` = `-1` (the full 16 GiB) on macOS 26.5, 26.6 and 26.7.3, `10` (1 GiB) on others; `0` gives 256 MiB | Apple's PCI driver caps a BAR at 1 GiB; the kext lifts that cap on macOS 26.5, 26.6 and 26.7.3 (`rdna4-rebar=0` leaves it). Elsewhere `-1` with Resizable BAR on leaves no desktop. With the full BAR, upload buffers live in VRAM. 256 MiB, 1 GiB and 16 GiB are tested |
| USB | A port map (on Tahoe, USBToolBox 1.2.0 or newer) | Without one the keyboard and mouse may not work at all |
| System sleep | If USB does not wake the machine: USBWakeFixup and an `SSDT-USBW` for your board's GPE | Some boards wake USB through a GPE nothing claims (GPE 8 on the main test system) |

`tools/package/efi.sh` (also in the driver bundle's `Contents/Resources`) is what the installer runs. It applies the
kext, boot-args, `NVRAM → Delete` and `ResizeAppleGpuBars` parts of this table to the EFI partition OpenCore started
from, which it finds and mounts, and keeps a backup; `--efi /Volumes/EFI` names a mounted one instead. It reports SIP
and Secure Boot without changing them. Keep your USB copy all the same, and try it with `--dry-run` first:

```bash
sudo sh tools/package/efi.sh install --kext AMDRadeonRDNA4.kext --dry-run
```

Check a config without changing it:

```bash
sudo sh tools/package/efi.sh check
```

Go back to the `config.plist` and kext from before the last install:

```bash
sudo sh tools/package/efi.sh remove
```

### Updating from 0.3.3

0.4.0 needs no boot-args: what 0.3 asked for is built in, and its desktop is now the driver's own accelerator
(`rdna4-accel=4`), not Apple's paravirtual GPU. **Remove the driver's boot-args from 0.3** from `boot-args` in `config.plist`
(`NVRAM → Add → 7C436110-AB2A-4BBB-A880-FE41995C9F82`), and keep `boot-args` listed under `NVRAM → Delete` for that GUID (or
reset NVRAM) so the new value is used. In particular:

- `rdna4-pvgpu=1`: left in, it brings Apple's paravirtual GPU up beside the native desktop.
- `rdna4-compute=7`, `rdna4-gfx=2`, `rdna4-vm=1`, `rdna4-vmshared=…`, `rdna4-pvgpu-disp=…`, `rdna4-pvgpu-delay=…`, `rdna4-pvfast=1`,
  `rdna4-pvgl=…`, `rdna4-accel=4`, `rdna4-nativews=…`, `rdna4-dmubload=1`, `rdna4-dcninit=1`, `rdna4-head2dp=1`,
  `rdna4-syssleep=1`: now the defaults.

Keep only a boot-arg that changes a default on purpose ([Boot arguments](#boot-arguments)), and the ones that are not the
driver's (`amfi_get_out_of_my_way=0x1`, Lilu's). Then install the kext and the package of the same release (step 6 above
replaces 0.3's per-component install scripts) and reboot.

0.4.0 also brings the Metal bundle in `/Library/GPUBundles`, which 0.3.3 did not have, so **SIP and AMFI must be relaxed
as in step 5 above** even if 0.3.3 ran without it. Without it the boot reaches user space and then loops with
`disallowing unsupported code signature page shift` and `unable to create a validated cs_blob object`: WindowServer
refusing the bundle, not the driver crashing.

### Metal, OpenGL and Vulkan

`AMDRadeonRDNA4-<version>.pkg` (step 6 above) comes with each release; to build it: `make PVGPU=1 all metal-helper mesa
package` (the shader translator builds LLVM for x86_64 in `Build/llvm` the first time, which takes a while). In the
installer's **Customize** pane the boot logs and Vulkan can be left out. It installs:

| Choice | What |
|--------|------|
| Kernel extension | the kext and its settings on the EFI partition; untick it to do the EFI by hand |
| Metal driver (required) | the driver bundle below; the LaunchDaemons `org.rdna4.air2amdgpu` (the shader translator for WindowServer, log `/var/log/rdna4-air2amdgpu.log`) and `org.rdna4.iop` (sets CoreDisplay up for each boot, log `/var/log/rdna4-iop.log`); `/usr/local/bin/rdna4-run` |
| Boot logs | the LaunchDaemon `org.rdna4.logd`: each boot's kernel log in `/var/log/rdna4` |
| Vulkan (RADV) | RADV's manifest in `/usr/local/share/vulkan/icd.d`, where Khronos's Vulkan loader looks |

It replaces what 0.3's per-component scripts installed. To remove it:
`sudo sh /Library/GPUBundles/AMDRadeonRDNA4MTLDriver.bundle/Contents/Resources/uninstall.sh` (it turns the kext off on the EFI first).

The user-space driver is one bundle, `AMDRadeonRDNA4MTLDriver.bundle`, installed in `/Library/GPUBundles`, the only place
Metal loads a third-party driver from:

| In `Contents/` | What |
|----------------|------|
| `MacOS/AMDRadeonRDNA4MTLDriver` | the Metal driver; the kext names it to Metal (`MetalPluginName`) |
| `Frameworks/AMDRadeonRDNA4.framework` | `librdna4`, the kext's runtime client, with its headers and the kext ABI it was built for |
| `Frameworks/libvulkan_radeon.dylib` | RADV; `Resources/radeon_icd.json` is its manifest for Khronos's Vulkan loader |
| `Helpers/` | the shader translator `air2amdgpu`, `rdna4-run`, `rdna4-iop`, `rdna4-logd`, `rdna4-fan-apply` |
| `PlugIns/RDNA4VideoDecoders.bundle` | the video decoders that VideoToolbox loads |

Everything stays inside the bundle: WindowServer's sandbox does not let it map libraries from `/Library/Frameworks`. Metal
loads a bundle from `/Library/GPUBundles` only with SIP's filesystem protection off (`csr-active-config` bit 1). The kext
and the bundle must come from the same release (0.4.0 renamed the bundle from `AMDRadeonRDNA4Metal.bundle`).

For development, `sudo src/gpubundle/install.sh <bundle>` replaces just the driver bundle with one from a build.

No boot-args are needed: the driver's defaults (`src/kext/common/trial.cpp`) are the accelerated desktop, WindowServer and Metal on the driver's
own accelerator. For Apple's paravirtual GPU on the card instead (the desktop before 0.4.0), set `rdna4-accel=0 rdna4-pvgpu=1`.

## Boot arguments

All without a leading dash (`name=1`). The features above are on by default; these turn them off or change them (`=0` turns off any
default).

| Boot-arg | Effect |
|----------|--------|
| `rdna4-off=1` | The plugin hooks nothing and starts nothing, not even its log; macOS runs its stock framebuffer. |
| `rdna4-modeset=0` | Only the boot mode; no mode switching. |
| `rdna4-head2=0` | No displays beside the boot display. |
| `rdna4-heads=<n>` | How many displays beside the boot display (1-3; default one per connector). |
| `rdna4-head2dp=0` | No displays on DisplayPort beside the boot display (one plugged in after boot gets no accelerated display). |
| `rdna4-hotplug=0` | No hot-plug of the second display (`1`: only log its pin). |
| `rdna4-syssleep=0` | macOS refuses system sleep (as for any unsupported card). |
| `rdna4-vrr=0` | No variable refresh (FreeSync), and with it no HDR (macOS needs the timing range it brings). |
| `rdna4-hdr=0` | No HDR modes. |
| `rdna4-audio=0` | No audio over DisplayPort (the card's audio function left to macOS). |
| `rdna4-gfxoff=0` | The graphics block is not powered down when idle (GFXOFF, about 3 W less while the screen is still). |
| `rdna4-hdcp=0` | No HDCP: the link to DisplayPort monitors is not encrypted. |
| `rdna4-nosleep=1` | Display sleep does nothing (the screen stays on). |
| `rdna4-rot180=1` | Read the boot display's scanout turned 180 degrees (HUBP `DCSURF_SURFACE_CONFIG.ROTATION_ANGLE`) and mirror the hardware cursor with it, for a panel mounted inverted (off by default; `sysctl debug.rdna4_rot180=0/1` switches it live). |
| `rdna4-noedid=1` | No EDID read (for a monitor that misbehaves on DDC). |
| `rdna4-boot4k=0` | An HDMI boot display behind a passive DP++ adapter stays at what the firmware lit. |
| `rdna4-accelbare=<0,1>` | Whether WindowServer is shown the driver's framebuffers without a monitor (`0`, the default before Tahoe: a monitor plugged in later appears) or not (`1`, the default on Tahoe). |
| `rdna4-hpdmask=<bits>` | Hot-plug pins taken as low (bit 0 HPD1), also `sysctl debug.rdna4_hpdmask`: a monitor unplugged and plugged in without touching its cable, to test hot-plug. |
| `rdna4-dpdual-khz=<kHz>` | The TMDS clock a passive DP++ adapter is taken to carry. |
| `rdna4-accel=0` | WindowServer not on the driver's own accelerator (default 4; after a boot where it did not survive, the next boot leaves it out). |
| `rdna4-earlypresent=0` | WindowServer's commits wait until its draws are on the ring, as before (default: its presents wait instead, so it can draw the next display's frame meanwhile). |
| `rdna4-headvbl=0` or `=1` | VBL interrupts from the displays' vertical blanks on the driver's own accelerator, off or on (IOFramebuffer's VBL time, which display links tick by, then follows the display). On by default before Tahoe, off on Tahoe. |
| `rdna4-accelgl=0` | OpenGL in software on the driver's own accelerator (default 1: Apple's GL-on-Metal renderer on the driver's Metal device; `sysctl debug.rdna4_accelgl` switches it for apps started afterwards). |
| `rdna4-webkitgpu=0` | Leave Safari's sandboxed GPU process to the system policy (default on: it is allowed to load the driver bundle, so WebGL runs on the card). |
| `rdna4-mes=0` | Every app's graphics work on the one graphics ring, not on MES queues of their own (default 6; `rdna4-mesdepth=<n>`: how many of WindowServer's command buffers its queue holds, default 1, 0 = no limit; `rdna4-n48ndepth=<n>`: how many of a Vulkan (RADV) app's submissions the graphics ring holds at once, default 1, 0 = no limit). |
| `rdna4-appheld=0` | Apps' window frames (CAMetalLayer drawables) drawn in host memory, not in VRAM (WindowServer then reads them over the bus); `rdna4-nativeheld=0` has the same effect. The kext tells the Metal driver of both, so sandboxed apps, which cannot read the boot-args, follow them too. |
| `rdna4-vcn=0`, `rdna4-gva=0` | No hardware video (the video engine and JPEG decoder for Vulkan Video, default on); macOS's own video (VideoToolbox) in software (default: on the card). |
| `rdna4-presentasync=1` | The presents' copies and scaling on the card's second DMA engine and a compute queue, off the graphics ring (`sysctl debug.rdna4_presentasync` switches it live). |
| `rdna4-gfxcap=<MHz>` | The highest graphics clock (`0`: the card's own; also a lasting setting, see *Power*). |
| `rdna4-compute=<0-7>` | The compute bring-up stage (default 7, with the runtime; 3: the power-management firmware and the display clocks only; `0` off). |
| `rdna4-gfx=0`, `rdna4-vm=0` | No graphics ring; no address space per client (both needed for Metal). |
| `rdna4-pvgpu=1` | The paravirtual GPU on the card (`make PVGPU=1` builds): Metal, OpenGL, Vulkan through MoltenVK (with `rdna4-accel=0`). |
| `rdna4-pvgpu-disp=<0-7>` | Which of the displays are the paravirtual GPU's (default 7: all; WindowServer composites on the card). |
| `rdna4-pvgpu-delay=<s>` | Publish the paravirtual GPU this many seconds after the plugin starts (default 5). |
| `rdna4-pvcursor=0` | No hardware cursor (WindowServer draws the pointer into each frame). |
| `rdna4-pvgl=1` | OpenGL on the paravirtual GPU's device (default off: on the native desktop OpenGL runs on the driver's own accelerator, `rdna4-accelgl`). |
| `rdna4-pvmac2=1` | The paravirtual device reports Mac GPU family 2: WebGL in Safari (Chrome's does not run yet). |
| `rdna4-pvscaled=0` | No scaled modes larger than the monitor. |
| `rdna4-pvfast=0` | Each size at the refresh nearest 60 Hz, not its fastest. |
| `rdna4-linkup=1` | The boot display's DisplayPort link trained up to the monitor's largest (HBR3) when a mode needs it, for 2560x1440 at 200 and 240 Hz; `2`: also a link the firmware left degraded, at start-up (default off). |
| `rdna4-qhd2=<1-3>` | A second 2560x1440 DisplayPort monitor above 60 Hz: 1 up to 144 Hz, 2 up to 165 Hz, 3 up to what its link carries (default off). |
| `rdna4-dmubload=0`, `rdna4-dcninit=0`, `rdna4-coldboot=1` | The firmware's display firmware, not the kext's own; the display engine as the firmware left it, not started from nothing; a real cold start from a reset card. |
| `rdna4-dispclk=<MHz>`, `rdna4-dcfclk=<MHz>`, `rdna4-uclk=<MHz>`, `rdna4-fclk=<MHz>` | The clock minimums asked of the power-management firmware (`rdna4-dispclk=0`: clocks left alone, no 4K). |
| `rdna4-vmshared=<0-2>`, `rdna4-hang=0` | Where compute jobs run (2, the default: address spaces from a pool, one per app; 1: two shared kernel queues and eight address spaces); recovery from a hung job off. |
| `rdna4-trap=0` | No shader trap handler: a shader that reads or writes memory it does not have, or never ends, stops the graphics ring until a restart. |
| `rdna4-client-policy=root` | The compute runtime's client for root only. By default also for the logged-in user and WindowServer (the native Metal device's apps): only in a GPU address space of its own (`rdna4-vm=1`) and without the display, sensor and power calls. |
| `rdna4-nativews=0`, `rdna4-nativeheld=0` | With the paravirtual GPU: Apple's Metal plug-in for WindowServer (default 3: the driver's own); WindowServer's targets not held in VRAM. |
| `rdna4-cursor=1` | A hardware cursor without the paravirtual GPU (through Apple's framebuffer driver). |
| `rdna4-trace=1` | Log every request Apple's framebuffer driver makes of ours. |
| `rdna4-gputimeline=1` | Record when each graphics and Vulkan submission ran (also `sysctl debug.rdna4_gputimeline`; `tools/rig/gpu-timeline.py` reads it). |
| `rdna4-pcidiag=1` | Log the card's PCI state around the driver's attach. |
| `-rdna4dbg` | Lilu's debug logging for the plugin (Lilu DEBUG builds). |

Diagnostics and experiments (`rdna4-modedump`, `rdna4-dmubping`, `rdna4-dmubhist`, `rdna4-dmubver`, `rdna4-smuping`,
`rdna4-ihdump`, `rdna4-ih`, `rdna4-pspdump`, `rdna4-dptrain`, `rdna4-wakediff`, `rdna4-clocks`, `rdna4-coldprobe`,
`rdna4-lutbypass`, `rdna4-8bpc`, `rdna4-keepbpc`, `rdna4-pm`, `rdna4-sleeptest`, `rdna4-gfx*`, `rdna4-vm-*`, `rdna4-cursor*`,
`rdna4-pvgpu-class`, `rdna4-pvgpu-match`, `rdna4-accelcensus`, `rdna4-dscboot`, `rdna4-flip`, `rdna4-vbl`,
`rdna4-faultpage`, `rdna4-sleepkeep`, `rdna4-sleepabort`, `rdna4-steptrace`, `rdna4-ndrvdelay`, `rdna4-kextpoll`, `rdna4-jpegprobe`,
`rdna4-vpanub`, `rdna4-vrambench`, `rdna4-vrrprobe`, `rdna4-nativeapps`, ...) are described where they are used in `src/` and
in `docs/` ([docs/index.md](docs/index.md)).

## How it works

On a card without a macOS driver, macOS drives the firmware's framebuffer with Apple's generic `IONDRVFramebuffer` and
its boot NDRV, which knows one mode and nothing of the monitor. Every request that driver makes of its NDRV goes
through `IONDRVFramebuffer::doDriverIO`.

1. **Hook** (`src/kext/common/plugin.cpp`): Lilu routes `doDriverIO`; framebuffers on a Navi 48 card are answered by the kext,
   everything else by Apple's code. (A standalone `IOFramebuffer` kext cannot load: its framework lives in the system
   kernel collection, OpenCore injects into the boot one, and Tahoe closes `/Library/Extensions` to ad-hoc signed
   kexts.)
2. **Device** (`src/kext/display/device.cpp`): BAR5 registers, the VBIOS, IP discovery, the pipe the firmware lit, the monitors'
   EDIDs, the mode table.
3. **Answers** (`src/kext/display/ndrv.cpp`): modes, timings, connection state, EDID and display power are answered from the kext's
   state; Apple's code keeps the IOFramebuffer side (mode caching, console, power management).
4. **Displays**: mode switches, extra pipes, link training and sleep go to the display engine, mostly through the
   display microcontroller's (DMUB) commands, as `amdgpu` does them (`src/kext/display/modeset.cpp`, `src/kext/display/pipe2/pipe2.cpp`,
   `src/kext/io/dp/dptrain.cpp`).
5. **Compute** (`src/kext/compute/compute.cpp`, `src/kext/compute/runtime.cpp`): the PSP loads the firmware, then the SMU, the graphics and
   compute engines, the copy engines and the GPU's page tables come up.
6. **Metal** (`make PVGPU=1`): by default the kext publishes its own accelerator (`src/kext/accel/rdna4accel.cpp`,
   `src/kext/accel/ioaccel_thunks.S`) and names its Metal driver bundle to Metal, and WindowServer and apps run on it, with the
   command stream submitted through the kext's runtime (`src/kext/compute/n48nkext.cpp`) and shaders translated from AIR by
   `air2amdgpu`. With `rdna4-accel=0 rdna4-pvgpu=1` the kext instead plays host to Apple's `AppleParavirtGPU`
   (`src/kext/pvgpu/pvgpu.cpp`), running its command stream on the card. Either way the displays are scanned out by the card's
   display engine (`src/kext/pvgpu/pvscanout.hpp`).

What each layer found is published in the registry (`AtomBIOS,*`, `Discovery,*`, `Pipe,*`, `Modes,Count`,
`VRAM,TotalMB`, ...), visible with `ioreg`.

## Compute runtime

With `rdna4-compute=7` the kext publishes `RDNA4ComputeService`, and programs run as root can run gfx1201 kernels as
clang builds them (`clang -target amdgcn-amd-amdhsa -mcpu=gfx1201`, then `ld.lld -shared`):

```sh
sudo rdna4-run info                   # stage, heap, the client's address space
sudo rdna4-run selftest               # kernels with LDS and barriers, every result checked
sudo rdna4-run bench                  # transfers, VRAM bandwidth, SGEMM and WMMA against the CPU
sudo rdna4-run sensors                # temperature, power, clocks
sudo rdna4-run load k.hsaco my_kernel # load a code object, describe a kernel
```

From C, `src/gpubundle/include/librdna4.h`:

```c
rdna4_t gpu;              rdna4_open(&gpu);
rdna4_buffer_t a;         rdna4_alloc(&gpu, n * 4, &a);          // a.gpu -> kernargs
rdna4_write(&gpu, &a, 0, host, n * 4);
rdna4_program_t k;        rdna4_load(&gpu, elf, elfBytes, "vadd", &k);
uint64_t args[3] = { a.gpu, b.gpu, c.gpu };
uint32_t groups[3] = { n / 64, 1, 1 }, size[3] = { 64, 1, 1 };
rdna4_dispatch(&gpu, &k, groups, size, args, sizeof args, 1000, NULL);
rdna4_read(&gpu, &c, 0, host, n * 4);
rdna4_close(&gpu);
```

Kernels get their kernargs, up to 64 KiB of LDS a work-group and up to 16 KiB of scratch memory a lane; those that ask for
dispatch or queue pointers are refused at load, with the reason in the kernel log.

## Building

Clone with the submodules (`git clone --recursive`, or `git submodule update --init`; they are in `lib/`).

```sh
tools/build/fetch-linux.sh      # once: the parts of Linux the kext builds from (lib/linux, sparse)
tools/build/fetch-firmware.sh   # once: AMD's firmware for the compute bring-up (both chips' sets), into lib/linux-firmware/amdgpu/
make                            # the kext and the programs (x86_64, macOS 11 and later)
make PVGPU=1                    # the Metal path: the driver's own Metal driver by default (OpenGL, Vulkan via MoltenVK), paravirtual with rdna4-pvgpu=1
make PVGPU=1 metal-helper       # the shader translator for it
make mesa && make vkcube        # RADV and Khronos's vkcube
make metal-driver               # AMDRadeonRDNA4MTLDriver.bundle: the Metal driver with librdna4, RADV and the helpers
make package                    # AMDRadeonRDNA4-<version>.pkg and .dmg: the kext, the bundle and its daemons in one installer
make package GADGET=0           # the same without the menu bar app, which needs Xcode
make CONFIG=DEBUG               # unoptimised, with DEBUG defined
make test                       # host-side tests: parsers, EDID fixtures, the display engines' plans against Linux's
make clean                      # what make built (make distclean: all of Build/)
tools/build/amdxc64.sh          # optional: Proton's amdxc64.dll from lib/wine (sparse), for FSR 4 in D3D12 games under Wine
```

The results go to `Build/AMDRadeonRDNA4-<version>-<RELEASE|DEBUG>/` (the kext, the driver bundle, and `bin/` with the programs);
`make product-dir` prints that directory. The `Makefile` works with the GNU make 3.81 macOS ships and with BSD make;
`AMDRadeonRDNA4.xcodeproj` is a front for it.

Without Xcode, its Command Line Tools are enough for `make metal-driver` and `make package GADGET=0`: the compiler macOS has for apps
then makes the bundle's Metal libraries (`tools/metal/metalc.m`). Libraries made that way need the macOS they were made on, or a later
one: build with Xcode what others will install.

On **Linux / WSL**, with an [osxcross](https://github.com/tpoechtrager/osxcross) toolchain made from a macOS SDK
(Apple's ld64 is needed for kext bundles): `tools/build/build-osxcross.sh`. `make test` needs only clang.

## Testing in a VM

`VMTEST=1` builds also take QEMU's `vmware-svga` as theirs (no register work, a fixture EDID, mode switches resize the
VM display), for an [OSX-KVM](https://github.com/kholia/OSX-KVM) guest:

```sh
tools/build/build-osxcross.sh VMTEST=1
tools/vm/vm-opencore.sh --kext "$(make -s product-dir VMTEST=1)"/AMDRadeonRDNA4.kext --lilu ~/kexts/Lilu.kext
```

`emu/` holds a QEMU model of the RX 9070 XT (its PCI identity, BARs, the register state the GOP leaves, live engines
for what the kext polls, a GOP driver in its option ROM), so the build for the real card runs its own code paths in
the VM: `tools/vm/emu-build.sh`, then `tools/vm/emu-boot.sh`. The QEMU device is GPL-2.0-or-later and the GOP driver
BSD-2-Clause-Patent; the rest of the repository is BSD-3-Clause.

## Documentation

What each directory and source file is: [docs/index.md](docs/index.md). The design notes and measurements of the
paravirtual GPU are in `docs/m0-pvgpu.md` and `docs/m1-stream.md`, the native Metal driver's in
`docs/native-metal-spike.md`.

## Performance

Measured on 2026-12-27 with 0.6.0 on an RX 9070 XT with Resizable BAR on, a Ryzen 7 9700X and macOS Tahoe 26.6.2. Each figure is
the median of three runs.

**An Apple M5 Mac is the reference in the project's testing** (8-core GPU, 16 GB, macOS 26.5.2): the Metal tests in `test/` run on
it as well, and the card's results are checked against those of Apple's own driver. The tables give its speed for comparison. One
is a desktop graphics card and the other a GPU built into the processor, so they compare the two machines, not the two drivers.

| Test | RX 9070 XT | Apple M5 |
|---|---|---|
| FP32 multiply-adds | 40 TFLOPS | 3.0 TFLOPS |
| A kernel reading and writing 4 MiB buffers | 3230 GB/s | 299 GB/s |
| A kernel reading and writing 256 MiB buffers | 575 GB/s | 130 GB/s |
| Copying 4 MiB buffers | 2220 GB/s | 300 GB/s |
| Copying 256 MiB buffers | 574 GB/s | 133 GB/s |
| 1000 draw calls | 1.11 ms | 0.25 ms |
| 10000 draw calls | 11.2 ms | 0.77 ms |
| Building the acceleration structure of 131072 triangles | 23 ms | 3.9 ms |
| Rays at hills of 131072 triangles, from a camera | 6700 million/s | 3950 million/s |
| Rays at hills of 131072 triangles, in random directions | 2080 million/s | 2650 million/s |
| Rays at 131072 scattered triangles, from a camera | 878 million/s | 1570 million/s |
| Rays at 131072 scattered triangles, in random directions | 514 million/s | 340 million/s |
| Rays at 2000 copies of a mesh, from a camera | 1530 million/s | 1960 million/s |
| Rays at 2000 copies of a mesh, in random directions | 721 million/s | 1040 million/s |

The transfer rates count the bytes read and the bytes written. The M5 is ahead in draw calls, in building acceleration structures
and in four of the six ray tests.

| Games on the card | Result |
|---|---|
| vkQuake (MoltenVK), `timedemo demo1`, 1920x1080 | 139.5 fps |
| vkQuake2, `timedemo` `demo1.dm2`, 5120x2880 | 247 fps |
| OpenMW RTX, path tracing in Vulkan, 1920x1080, traced at 1280x720 | 118.0 fps |

| MLX: Matrix product | RX 9070 XT | Apple M5 |
|---|---|---|
| 1024x1024, FP32 | 14.1 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP32 | 25.4 TFLOPS | 2.8 TFLOPS |
| 4096x4096, FP32 | 28.0 TFLOPS | 2.8 TFLOPS |
| 1024x1024, FP16 | 29.7 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP16 | 84.9 TFLOPS | 2.9 TFLOPS |
| 4096x4096, FP16 | 124.1 TFLOPS | 3.1 TFLOPS |

The card ran MLX 0.34.0. The M5 ran MLX 0.32.1 as Homebrew builds it, without the kernels for the M5's neural accelerators; a
build that has them was not measured. When one or both matrices are transposed, FP32 runs at 14 to 31 TFLOPS on the card.

The programs are `test/metal-bench.m`, `test/ray-bench.m` and `test/mlx-matmul.cpp`.

## Known issues

### Monitors and modes

- On Tahoe, a display that was not connected at boot does not come up when it is plugged in later: restart with it
  connected. (`rdna4-accelbare=0` shows WindowServer the unused ports, as before Tahoe, where this works; not tried on
  Tahoe.)
- Fast DisplayPort modes without DSC are worked out only for a boot display on the card's first DisplayPort connector, up to
  3840x2160. On other connectors, and for wider modes, the display stays at a slower mode unless the kext's own table has the
  timing. An issue with the monitor's name and the log's `modes:` lines gets it added.
- Display Stream Compression (DSC, for modes such as 3840x2160 at 120, 144 and 240 Hz) works only on the DisplayPort boot
  display, on the card's first DisplayPort connector, with the OpenCore console at the mode's own size, or with a smaller
  console when the display is the only one connected (the mode then runs on the larger DP surface). 4K at 240 Hz can be
  missing beside a second display. DSC does not work on a second display.
- Modes larger than the OpenCore console work on a DisplayPort boot display only when it is the only display connected.
  An HDMI boot display stays at the console's size, except a 4K monitor behind a passive DP++ adapter. OpenCore's
  `Resolution` set to `Max` avoids both.
- No DisplayPort MST (daisy-chained monitors, MST hubs and docks).
- No HDMI 2.1 (FRL): HDMI stops at 600 MHz, 3840x2160 at 60 Hz.
- HDR runs only on a DisplayPort boot display whose EDID takes HDR10, and the mastering data is left to the monitor.
- No audio over HDMI.

### Graphics, compute and video

- Executing commands that a shader encoded makes the CPU wait for the card, once each time. So does a tessellated draw
  while the card is still writing its factors.
- In the paravirtual mode (`rdna4-accel=0 rdna4-pvgpu=1`) there is no ray tracing, and there are no Metal heaps, argument
  buffers or indirect command buffers, and at most 16 textures a stage, so Chrome's WebGL does not run. The native driver
  (the default) has all of these.
- OpenGL on the card needs Tahoe 26.6.2's renderer; on other Tahoe versions OpenGL runs in software.
- A frame that is already running cannot be interrupted: the card switches between apps' graphics work only between
  jobs, so a heavy game can make the desktop stutter. A draw that never ends
  holds the card for about two seconds, then it is ended and its app is told.
- Chromium and Electron windows sometimes show 64-pixel blocks of an older picture (issue #114).
- Video in browsers can drop frames, seen with a single display (issue #112); `rdna4-headvbl=1` helped its reporter.
- A VP9 or AV1 stream that changes size between key frames (reference scaling) is not decoded, nor is AV1
  super-resolution. A size change at a key frame is followed.
- HDCP: protected content (Apple TV app purchases and rentals, DRM streams in Safari) does not play. The link to a DisplayPort
  monitor is encrypted with HDCP 2.2 or 1.4 if the monitor supports it (`rdna4-hdcp=0` turns this off;
  [docs/hdcp-plan.md](docs/hdcp-plan.md)); over HDMI there is no HDCP. FairPlay is unlikely to accept the driver's own video
  decode anyway (issue #109).

### Machines and cards

- The card has to be the firmware's primary display. With another GPU as primary (an Intel iGPU, for example) the
  driver's compute and Metal do not start.
- The memory clock stays at its top level, which costs idle power, while a display other than the boot display runs at 4K,
  while the boot display's mode is above 600 MHz (4K at 144 Hz), and in modes whose vertical blank is shorter than 600 us
  (most high refresh rates, and many 60 Hz modes with reduced blanking). It is let go while the displays sleep.
- The Navi 44 cards (RX 9060 XT, RX 9060) have only run on users' machines. On one of them WindowServer stops while it
  sets up the displays (issue #42).
- On an RX 9070 GRE under Sequoia 15.8.3, Weather.app quits as it opens (issue #108).
- Passed through to a VM (Proxmox, VFIO), the card can freeze the host when macOS has shut down or restarted and the VM
  starts again (issue #130).
- On one RX 9070 XT (Tahoe 26.7.5), Metal does not start with Resizable BAR on, and a 4K display flickers with it off.
  The cause is not known yet (issue #201).

## License

AMDRadeonRDNA4 is released under the [BSD 3-Clause License](LICENSE), copyright (c) 2026 Sunneva N. Mariu. A release also
carries components under their own licences, AMD's firmware among them: [docs/licenses.md](docs/licenses.md) lists them. The
QEMU device in `emu/` is GPL-2.0-or-later and its GOP driver BSD-2-Clause-Patent; neither is in a release.
