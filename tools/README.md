# tools/

Scripts and small programs for working on the driver, sorted by where they run and what they are for. Nothing
here is part of what is shipped. Each file starts with a comment that says how to call it.

What is built and shipped lives in `src/` (the kext, the driver bundle, the menu bar app), the host tests and the
card's probes in `test/`; `docs/index.md` lists both.

| Directory | What is in it | Runs on |
|---|---|---|
| `build/` | What a build needs besides `make`: `fetch-linux.sh` (the parts of Linux the kext and the generators build from, into `lib/linux`), `fetch-firmware.sh` (AMD's firmware into `lib/linux-firmware/amdgpu/`), `build-osxcross.sh` (the build on Linux or WSL), `check-undefined.py` (the kext's undefined symbols against a Kernel Debug Kit, run by the build), `amdxc64.sh` (Proton's FSR 4 shim for the gadget), `ffmpeg-vulkan.sh` (an ffmpeg that decodes through Vulkan, to compare with) | the development machine |
| `gen/` | Generators of files that are committed: `build-shaders.sh` (`src/kext/shaders/` to `src/kext/shaders/*_kernel.h`, `src/kext/shaders/*_codeobj.h`), `gen-gfx12-draw.py` (`src/kext/gfx/gfx12_draw*.h` from Mesa's register database), `pipegen/` (`src/kext/display/pipe2/pipe2_linux*.inc` and `test/ref/dp_*.inc` from Linux's display code), `accelgen.py` (`src/kext/accel/ioaccel*` from Apple's Kernel Debug Kit), `build-fsr3.sh` (FSR 3.1's passes as a Metal library, run by the bundle's build) | Linux, with LLVM or a Linux tree; the last two macOS |
| `package/` | The installer: `package.sh` (`make package`, the `.pkg` with the bundle, its daemons and the gadget), `efi.sh` (the kext on the EFI partition), `uninstall.sh`, `licenses.sh` (each component's licence into what ships) | macOS |
| `rig/` | For the test machine and its OpenCore stick: `diagnostic-log.sh` (the log every card test ends with) `boot-history.sh` (the last boots from the log on disk: which ended young) and `freeze-watch.sh` (a launch daemon that keeps each boot's kernel lines on disk, for a machine that freezes), all three copied into the product directory's `bin/` by `make`, with `cgmodes.c` (the displays and modes CoreGraphics sees, for the diagnostic) built there; `set-boot.sh` (boot-args of one test boot), `stage-stick.sh` (puts a build on the stick), `cgmode.py` (switch a display mode), `spike-bar.sh` (the BAR size experiment), `sleep-check.sh` (one system sleep, before a release), `inspect-opencore.py` (an OpenCore configuration checked), `gpu-timeline.py` and `gpu-timeline-run.sh` (where frames wait behind each other), `add-fan-helper.sh` (the fan job without the package) | the test machine (macOS), `stage-stick.sh` on the development machine |
| `vm/` | Virtual machines: `vm-opencore.sh` and `vm-ocplist.py` (an OpenCore disk with the kext for an OSX-KVM guest), `vm-test.sh` (the emulator regression), `logs-ssh.sh` (a guest's log over SSH), and `emu-*.sh`/`emu-*.py`, which build and drive QEMU with the emulated card of `emu/` | Linux |
| `linux/` | Ground truth from the card under Linux's amdgpu: `linux-capture.sh`, `linux-groundtruth.sh`, `dmub-trace.sh`, `cursor-test.py` (register and command captures), `linux-replay/` (the kext's command streams submitted through amdgpu), `radv-triangle/` (RADV's own triangle for comparison) | Linux, on the card |
| `metal/` | Research for the Metal phase: `accelcensus/` (what Apple's stack asks of an accelerator), `air/` (Metal's AIR to gfx1201), `e2/`, `e3/` (Apple's kernel collection, code objects across generations), `m0/`, `m1/` (the paravirtual GPU's device information and command stream, and `mtlprobe.m`, the general Metal probe), `metalquake/` (its patch for this driver), `webgl/` (a test page) | Linux, macOS and the VM |

The scripts find the repository from their own place in it, so they can be called from anywhere. Those that take
a build's products ask make where they are (`make -s product-dir`).
