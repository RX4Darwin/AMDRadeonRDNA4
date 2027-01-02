<div align="center">

[English](../../README.md) | [Français](README.fr.md) | [Español](README.es.md) | [Português](README.pt-BR.md) | [Deutsch](README.de.md) | [Dansk](README.da.md) | [Svenska](README.sv.md) | [Íslenska](README.is.md) | [Polski](README.pl.md) | [Türkçe](README.tr.md) | [العربية](README.ar.md) | [فارسی](README.fa.md) | [हिन्दी](README.hi.md) | [Русский](README.ru.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [조선말](README.ko-KP.md)

# AMDRadeonRDNA4

适用于 macOS 的原生 RDNA 4 显示与图形驱动

支持的显卡：

Radeon RX 9060 | Radeon RX 9060 XT | Radeon RX 9070 | Radeon RX 9070 XT | Radeon RX 9070 GRE | Radeon AI PRO R9700

[![CI](https://img.shields.io/github/actions/workflow/status/RX4Darwin/AMDRadeonRDNA4/ci.yml?branch=next&label=CI)](https://github.com/RX4Darwin/AMDRadeonRDNA4/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/RX4Darwin/AMDRadeonRDNA4?color=yellow)](../../LICENSE)
[![Arch](https://img.shields.io/badge/arch-x86__64-blue)](#支持的显卡)
[![GPU](https://img.shields.io/badge/GPU-AMD%20Radeon%20RDNA4-red?logo=amd&logoColor=white)](#支持的显卡)
[![OS](https://img.shields.io/badge/OS-macOS-grey?logo=apple&logoColor=white)](#macos-版本)
[![Issues](https://img.shields.io/github/issues/RX4Darwin/AMDRadeonRDNA4?color=yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/issues)
[![PRs](https://img.shields.io/badge/PRs-welcome-yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/pulls)
[![Release](https://img.shields.io/github/v/release/RX4Darwin/AMDRadeonRDNA4?color=orange)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases/latest)
[![Contributors](https://img.shields.io/github/contributors/RX4Darwin/AMDRadeonRDNA4?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/graphs/contributors)
[![Downloads](https://img.shields.io/github/downloads/RX4Darwin/AMDRadeonRDNA4/total?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases)
[![Stars](https://img.shields.io/github/stars/RX4Darwin/AMDRadeonRDNA4?style=flat)](https://github.com/RX4Darwin/AMDRadeonRDNA4/stargazers)

![关于本机：macOS Tahoe 26.6.2 上的 AMD Radeon RX 9070 XT 16 GB](../images/about-this-mac.webp)

</div>

> 本文为译文，内容以[英文版 README](../../README.md) 为准。

这是一个面向 AMD Radeon **RDNA 4** 显卡的 macOS 驱动（Navi 48：RX 9070 XT、RX 9070、RX 9070 GRE、Radeon AI PRO R9700；Navi 44：RX 9060 XT、RX 9060），运行于 x86_64 黑苹果。它是一个 **Lilu 插件**，由 OpenCore 注入，基于 MacKernelSDK 构建；可以在 Apple Silicon 以及 Linux/WSL 上交叉编译。

macOS 没有 RDNA 3 或 RDNA 4 的驱动：Apple 对 AMD 的支持止步于 RDNA 2，而 RDNA 2 的驱动也无法通过仿冒 ID 套用到 Navi 48 上（它的命令流属于另一种架构）。AMDRadeonRDNA4 自己驱动这张显卡：

- **显示**：最多四台显示器，支持 DisplayPort 和 HDMI，提供显示器自身的模式，支持切换分辨率、热插拔、显示器睡眠和系统睡眠。显示控制器（DCN 4.01）由内核扩展（kext）参照 `amdgpu` 的 display core 自行编程。
- **Metal、OpenGL 和 Vulkan**，覆盖桌面与应用：驱动自带一个针对这张显卡的 Metal 驱动，运行在它自己的加速器上，因此 WindowServer 在显卡上合成画面，Metal、OpenGL 和 Vulkan 应用（通过 MoltenVK）也在显卡上绘制——默认如此，无需虚拟 GPU（使用 `make PVGPU=1` 构建）。macOS 的半虚拟化 GPU 驱动作为备选方案保留（`rdna4-accel=0 rdna4-pvgpu=1`）。
- **计算**：GFX12 命令处理器、它的环形缓冲区（ring）、内存管理，以及一个运行 gfx1201 内核的计算运行时，全部从零写成。

各版本及其改动见 [CHANGELOG.md](../../CHANGELOG.md)；分支、版本号与发布流程见 [CONTRIBUTING.md](../../CONTRIBUTING.md)。2026 年 10 月之前本驱动名为 RDNA4FB，较早的日志文件中仍是这个名字。

## 支持的显卡

| 显卡 | 芯片 | PCI ID（修订版本） | 状态 |
|---|---|---|---|
| <sub>Radeon RX 9070 XT</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC0`)</sub> | <sub>**已支持。** 所有开发和测试都在这张卡上进行。</sub> |
| <sub>Radeon RX 9070</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC3`)</sub> | <sub>**已支持，已有用户运行。** 桌面运行在驱动自己的加速器上，Metal 和 OpenGL 可用：Sequoia 15.8.2 搭配三台 4K 显示器（一位贡献者，PR 45、61、119、125），Tahoe 26.7.3 搭配两台 DisplayPort 显示器以及一台 240 Hz 的 5K 显示器（issue #106、#124）。</sub> |
| <sub>Radeon RX 9070 GRE</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC2`)</sub> | <sub>**已支持，已有用户运行。** 在一张修订版本 `0xC2` 的卡上，Tahoe 26.7.2 自 0.4.0 起桌面即通过 Metal 在显卡上合成（issue #10）；在 Sequoia 15.8.3 上，0.5.4 的加速桌面可以运行，但 Weather.app 在编译 Metal Performance Shaders 内核时会中止（issue #108，未解决）。它的 48 个计算单元能被正确报告。</sub> |
| <sub>Radeon AI PRO R9700</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7551`</sub> | <sub>**已支持，已有贡献者运行。** 在 Proxmox 虚拟机中直通给 Sequoia 15.8.1：桌面以 3440x1440 运行在驱动自己的加速器上，Metal 游戏、分辨率切换、启动显示器以其自身刷新率运行均可用（PR 46-49、55、56）。针对短垂直消隐的显存频率保持，以及虚拟机下的 GFXOFF 防护，在 PR 54 中（未合并）。尚未在实体机上运行过。</sub> |
| <sub>Radeon RX 9060 XT</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590` (`0xC0`)</sub> | <sub>**实验性：仅有用户运行。** 在一张 RX 9060 XT 8 GB 上（Tahoe 26.6.2，两台 HDMI 显示器，issue #34），整个初始化流程跑通，WindowServer 在显卡上合成：Liquid Glass、Metal、144 Hz 与 240 Hz 的 HDMI。在一台带 Intel 核显的机器中的 RX 9060 XT 16 GB 上（Tahoe 26.7.2，issue #42），初始化可以完成，但 WindowServer 在设置显示器时中止（未解决）。另一位用户的 RX 9060 XT 通过 DisplayPort 以 75 Hz 和 100 Hz 驱动一台 MSI MP243X（Tahoe 26.7.4，issue #127）。另一张 RX 9060 XT 16 GB 在 0.5.11 下可以加速运行（issue #162）。kext 自带这张卡的整套固件（PSP 14.0.2、SMU 14.0.2、SDMA 7.0.0、GC 12.0.0），根据显卡报告的 GC 版本选用。在 Linux 下对一张 RX 9060 XT 16 GB 的实测：寄存器基址和 `GB_ADDR_CONFIG` 与 RX 9070 XT 相同，2 个着色器引擎、32 个计算单元，其 VBIOS 中的显示通路（两个 DisplayPort、一个 HDMI）可被主机端测试正确解析，kext 的三角形与彩色三角形命令流绘制正确；kext 还能在模拟器中用这张卡的 VBIOS 和固件跑完每个初始化阶段（PR 17）。本项目未在 Navi 44 显卡上运行过它。</sub> |
| <sub>Radeon RX 9060</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590`</sub> | <sub>同 RX 9060 XT，未经测试；目前按 RX 9060 XT 命名和计数（32 个计算单元）。</sub> |

各张卡之间的所有差异（显存容量、着色器引擎、显示通路、计算内存池的位置）都从显卡上读取，而不是预设（`src/kext/amdgpu/sku.hpp` 只保存名称和计算单元数量）。当 `lib/linux-firmware/amdgpu/` 中同时有两种芯片的固件时，一个 kext 会同时带上两套固件（`tools/build/fetch-firmware.sh` 会把两套都下载下来）；如果构建时缺少某张卡的固件，该卡会停在固件阶段，并给出相应提示。

在 Linux 下的一张 RX 9060 XT 上，逐个读取显示引擎的寄存器（`tools/linux/linux-capture.sh`）时，机器在 `ODM_MEM_PWR_CTRL2` 处死机；kext 从不读取这个寄存器，详见 `docs/emu-linux.md`。

## macOS 版本

| macOS | 状态 |
|---|---|
| <sub>macOS 27（x86_64 内核，例如 Liberator）</sub> | <sub>**尚未运行**。kext 接受 Darwin 26；在 Lilu 发布支持它的版本之前，Lilu 本身在那里需要 `-lilubetaall`。</sub> |
| <sub>**Tahoe 26.6.2**</sub> | <sub>**已测试**：主要测试系统。*功能* 中的一切都在这里运行，包括 Metal、OpenGL 和 Vulkan。</sub> |
| <sub>Tahoe 26.7.2 - 26.7.5</sub> | <sub>**用户反馈可用**：桌面运行在驱动的加速器上，涉及多张 RX 9070 XT（26.7.3，issue #23、#40 以及一位贡献者的 PR）、一张 RX 9070（26.7.3，issue #106、#124）、一张 RX 9070 GRE（26.7.2，issue #10）；一张 RX 9060 XT 的显示输出（26.7.4，issue #127）和初始化（26.7.2，issue #42）。本项目未在这些版本上运行过。</sub> |
| <sub>Tahoe 26.0 - 26.6.1、26.8 及更高版本</sub> | <sub>**有待测试。** 显示和计算应当与 26.6.2 上一样可用。显卡上的 OpenGL 需要 Tahoe 26.6.2 的渲染器（kext 在其加载时打补丁；其他版本仍走软件渲染），驱动的 IOSurface 查找也依赖 26.6.2 的 IOSurface 内部实现。</sub> |
| <sub>**Sequoia 15.8.2**</sub> | <sub>由一位贡献者（Jan Claußen）在 RX 9070 上**测试**：桌面运行在驱动自己的加速器上，三台 4K 显示器（其中两台接在被动 DP++ 转接头后面）、热插拔，以及在驱动的 Metal 设备上运行的 OpenGL 窗口（kitty）；GL 应用（Mixxx）的帧节奏、视频壁纸和硬件视频（PR 45）。该机器上系统睡眠不可用（`rdna4-syssleep=0`）。</sub> |
| <sub>Sequoia 15.8.1、15.8.3</sub> | <sub>**用户反馈可用**：一张在 Proxmox 虚拟机中直通给 15.8.1 的 AI PRO R9700（一位贡献者，PR 46-49、54-56），以及一张运行 15.8.3 的 RX 9070 GRE（issue #108），两者的桌面都运行在驱动的加速器上。本项目未在这些版本上运行过。</sub> |
| <sub>Sequoia 15.0 - 15.7</sub> | <sub>**有待测试。**</sub> |
| <sub>Sonoma 14、Ventura 13、Monterey 12</sub> | <sub>**有待测试。** kext 面向 macOS 11 及更高版本构建，但还没有在这些系统上运行过。</sub> |
| <sub>**Big Sur 11.6.6 / 11.7.10**</sub> | <sub>显示（双显示器、分辨率切换、热插拔、显示器睡眠）和计算**已测试**，截至 2026 年 10 月。Metal 和驱动的加速器从未在其上运行过。</sub> |

在 macOS 26 上需要 Lilu **1.7.1 或更新版本**（旧版 Lilu 在该系统上会自行禁用）。

## 功能

### 显示

- 固件（GOP）点亮的显示器会被无闪屏、无重置地接管：通过 DisplayPort AUX 或 HDMI DDC 读取其 EDID，将其模式提供给 macOS，并在系统设置中显示显示器名称。
- 在 DisplayPort 和 HDMI 上根据显示器 EDID 中的模式**切换分辨率**：HDMI 最高 600 MHz（HDMI 2.0，加扰，适用于声明支持 SCDC 的显示器）；DisplayPort 上，对于超出固件链路训练能力的模式，由 kext 重新训练链路（2560x1440 144 Hz、3840x2160 60 Hz）。支持高刷新率（1920x1080 120 Hz 与 144 Hz）。对于接在显卡第一个 DisplayPort 接口上的启动显示器，kext 会自行计算显示引擎的时序，适用于 3840x2160、像素时钟 1080 MHz 以内的任何模式。
- **多显示器**：除启动显示器外最多再接三台（`rdna4-heads`），已测试同时使用两台。kext 自行点亮额外的 pipe，所用寄存器序列由 Linux 自身的 DCN 4.01 代码生成：任一 HDMI 接口上的 HDMI、使用 kext 自己的链路训练的 DisplayPort（`rdna4-head2dp=1`），以及接在被动 DP++ 转接头后面的 HDMI 显示器。
- 第二台显示器的**热插拔**：拔出后它在 macOS 中下线，插回后重新点亮，换到另一个 HDMI 接口也一样。在 Tahoe 上，显示器必须在启动时就已接好（[已知问题](#已知问题)）。
- **HiDPI 和缩放模式**，可大于显示器原生分辨率（在 4K 显示器上"看起来像 2560x1440"），在显卡上缩放。
- 每台显示器都有**硬件光标**，HiDPI 下也是（指针移动时 WindowServer 无需重绘任何内容）。
- **可变刷新率（FreeSync）**，适用于支持它的 DisplayPort 显示器（测试机的两台为 48-144 Hz），可在显示器的最高刷新率下使用，开启 HDR 时也可用。
- **HDR**，适用于 EDID 声明支持 HDR10 的 DisplayPort 启动显示器：macOS 会在"显示器"设置中提供该选项，显示器收到 HDR 元数据（PQ）和每分量 10 位的 BT.2020，HiDPI"看起来像"尺寸下同样可用（60 Hz 及显示器最高刷新率下：以两倍尺寸绘制再缩小，画面锐利）。低于显示器 4K 的尺寸开启 HDR 时，会使用同刷新率的 4K 模式并放大显示（略显柔和）。
- **DisplayPort 音频**：每台 DisplayPort 显示器都是一个声音输出设备，根据其自身的 EDID 设置，通过 Apple 自己的 GPU 音频驱动工作。
- **显示器睡眠和系统睡眠**：显示器可以睡眠和唤醒；系统睡眠唤醒后，按下按键几秒钟内每台显示器都会恢复桌面（显卡断电后会被从零重新初始化）。
- **冷启动**：显示引擎可以用 kext 自带的显示固件启动并从零点亮，即使在显卡重置之后也可以（`rdna4-dmubload`、`rdna4-dcninit`、`rdna4-coldboot`）。

### Metal

驱动为这张显卡自带了一个 Metal 驱动：一个由 Apple 的 Metal.framework 加载的 Metal 插件（`AMDRadeonRDNA4MTLDriver.bundle`），运行在驱动自己的加速器和命令提交机制之上——原生 Metal，无需虚拟 GPU。WindowServer 和应用默认使用它（`src/kext/common/trial.cpp`；`rdna4-accel`、`rdna4-nativews`）。着色器以 Apple 的 AIR 形式送达，由一个辅助程序（`src/gpubundle/helpers/air2amdgpu/air2amdgpu.cpp`，基于 LLVM）翻译为 gfx1201 代码。

- 桌面：WindowServer 在显卡上合成，由显卡的显示引擎扫描输出。登录窗口、程序坞、带模糊玻璃效果的 Liquid Glass、应用窗口、动态壁纸。
- 计算（包括间接调度）和 blit；各种形式的绘制（索引、实例化、间接、图元重启），顶点描述符（包括动态步长），最多八个颜色附件，混合（包括双源混合），深度和模板测试，2x、4x 与 8x 多重采样，sRGB，带 mip 层级的纹理，纹理视图和纹理数组，3D 纹理，IOSurface。
- **光线追踪**：加速结构（三角形、包围盒、曲线和实例），以及着色器中的光线查询和相交函数，由显卡的光线加速器执行——MetalQuake 的光线追踪阴影。
- 3D 游戏：MetalQuake 在 4K 显示器上以 HDR、每秒约 160 帧运行。
- 网格着色器和对象着色器、曲面细分、函数指针、动态库、二进制归档（binary archive）、间接命令缓冲区（由 CPU 或着色器编码）、遮挡查询、光栅顺序组、placement heap、8x MSAA、BC 压缩纹理以及 GPU 时间戳。
- Safari 和 Chrome 中的 WebGL（`rdna4-webkitgpu` 允许 Safari 沙盒化的 GPU 进程加载该 bundle，默认开启）。
- 用 `tools/metal/m1/mtlprobe.m` 进行检查（`mtlprobe all`）。

**Apple 的半虚拟化 GPU**（0.4.0 之前的默认方案；现在是 `rdna4-accel=0 rdna4-pvgpu=1`）作为备选保留：macOS 为其虚拟机的半虚拟化 GPU 自带一个 Metal 驱动（`AppleParavirtGPU`），使用 `make PVGPU=1` 构建时，kext 在显卡上扮演它的宿主（`src/kext/pvgpu/pvgpu.cpp`），在 RX 9070 上执行 Apple 的命令流。它不支持光线追踪、Metal 堆、参数缓冲区或间接命令缓冲区，每个着色器阶段最多只有 16 个纹理，因此部分应用（通过 Dawn 实现的 Chrome WebGL）无法在其上运行。

### OpenGL

macOS 的 OpenGL 4.1 运行在 Metal 之上（`AppleMetalOpenGLRenderer`），因此借助驱动的 Metal 设备也运行在显卡上（`rdna4-accelgl`，默认开启），OpenGL 程序无需任何修改即可在显卡上绘制：kitty、Mixxx、Sublime Text。仅支持 Tahoe 26.6.2 的渲染器（kext 在其加载时打补丁）。

### Vulkan

- **通过 MoltenVK** 运行在 Metal 上：Vulkan 应用和游戏的运行方式与在任何 Mac 上相同。驱动自己的 Metal 设备支持 Metal 参数缓冲区，因此 MoltenVK 可以不加修改地在其上运行；在 Apple 的半虚拟化驱动上（它不支持参数缓冲区），`src/gpubundle/vulkan/moltenvk/install.sh`（每个用户运行一次）会将其关闭。
- **RADV**，Mesa 的 Vulkan 驱动，为 macOS 构建（`make mesa`、`src/gpubundle/vulkan/`）：不经 Metal 直接在显卡上运行 Vulkan，可以在窗口中运行（`VK_EXT_metal_surface`），最多同时运行六个程序。使用 Khronos 加载器的程序通过驱动 bundle 中的清单文件找到它（见下文）；`src/gpubundle/vulkan/radv-app.sh` 可以为一个基于 MoltenVK 构建的应用制作一份运行在 RADV 上的副本。

### 视频

显卡的视频引擎（VCN 5.0）和 JPEG 解码器，通过 RADV 的 Vulkan Video 使用：

- **为 macOS 自身的视频解码**（VideoToolbox：QuickTime Player、Safari、照片的预览）：H.264、HEVC（Main、Main 10、HEIC 图像）、VP9（8 位和 10 位）以及 AV1（8 位和 10 位），最高 4K，还有 motion JPEG。
- **编码**通过 VideoToolbox 自己的硬件编码器（"Apple H.264 (HW)"、"Apple HEVC (HW)"）以及驱动自己的 AV1 编码器（8 位 4:2:0，1080p 下约 500 fps）进行，因此 AVFoundation 导出以及请求硬件编码的应用都会使用显卡。屏幕录制（截屏工具栏、QuickTime、`screencapture -v`）同样在显卡上编码。
- `ffmpeg -hwaccel vulkan` 通过 RADV 在显卡上解码和编码。

默认开启；`rdna4-vcn=0` 不启用视频引擎，`rdna4-gva=0` 让 macOS 自身的视频保持软件处理。详见 `docs/vcn-plan.md` 和 `docs/jpeg-plan.md`。

### 超分辨率与游戏设置

- 显卡上的 **MetalFX**：其空间超分以 AMD FSR 1 实现，时间超分以 AMD FSR 3.1 实现（Quake II 和 MetalQuake 中的 MetalFX 设置）。
- [RDNA4 Gadget](#rdna4-gadget) 的 Tweaks 标签页中：**Super Resolution**（为以低于屏幕尺寸绘制的游戏提供 FSR 1，可设置渲染比例），**Anti-Lag**（为内置支持 Anti-Lag 2 的 Vulkan 游戏提供 Anti-Lag 2）。

### 调度

每个应用的图形任务都进入它自己的硬件队列，由显卡的 MES 固件调度（`rdna4-mes`，默认开启；`rdna4-mes=0` 则像以前一样把所有应用都放在同一个图形 ring 上）。WindowServer 的队列保持较短（`rdna4-mesdepth=1`），这样应用的帧不必排在 WindowServer 的好几帧后面。Vulkan（RADV）应用在图形 ring 上同时只保留一次提交（`rdna4-n48ndepth=1`），这样桌面不必排在游戏的队列后面；`sudo sysctl debug.rdna4_n48nmes=1`（或 `rdna4-n48nmes`）则改为给 Vulkan 应用分配各自的 MES 队列，作为测试用途。`tools/rig/gpu-timeline.py` 记录显卡上运行了什么以及何时运行。

### 计算

`rdna4-run` 和 `librdna4` 可以从以 root 身份运行的程序在显卡上执行 gfx1201 内核（即 clang 构建的形式）：缓冲区位于显存中，DMA 传输，三维调度，每个客户端拥有独立的地址空间。SGEMM 可达 10-12 TFLOPS，矩阵单元（WMMA）在 FP16 下可达 99 TFLOPS。见下文 *计算运行时*。

### 机器学习（MLX）

**实验性功能，自 0.5.10 起。** Apple 的 [MLX](https://github.com/ml-explore/mlx) 在启用 Metal 后端（`CMakeLists.txt` 中的一行）并为 x86_64 构建后，可在驱动的 Metal 设备上运行。`test/mlx-ops.cpp` 检查的 72 种运算全部给出正确结果，随机数（`mx.random`）也可用。4096x4096 矩阵乘法在 FP32 下约为 28 TFLOPS，在 FP16 下使用显卡的矩阵单元可达 124 TFLOPS。

BF16 同样使用矩阵单元，检查的运算中也包括量化矩阵乘法。目前只测试过单个运算，尚未测试语言模型之类的完整模型。

### 电源

- 电源管理固件运行其各项功能：图形频率随负载变化（负载下 3.2 GHz，空闲时约 250 MHz），显示相关频率保持在显示器所需的水平。
- 传感器：温度、功耗、频率和占用率（`rdna4-run sensors`），也会以 Apple 的 AMD 驱动所用的键名出现在加速器的 `PerformanceStatistics` 中，因此活动监视器的 GPU 历史记录、AMD Power Gadget 和 iStat 都能读取。
- **GFXOFF**：图形模块空闲 100 ms 后断电（画面静止时约省 3 W；`rdna4-gfxoff=0` 关闭此功能），在 MES 调度应用队列时也是如此（`sudo sysctl debug.rdna4_mesgfxoff=0` 则让它在此时保持通电）。当某个应用（而非 WindowServer）在工作时它保持通电：绘制后 250 ms、计算调度后 2 s（`debug.rdna4_gfxoff_gfx_ms`、`debug.rdna4_gfxoff_ms`），并且计算任务会向电源管理固件请求其 COMPUTE 配置（`debug.rdna4_workload`）。在显示器负载下显存频率可以调节。
- **风扇控制**：使用显卡自带的曲线，或自定义五点曲线，支持零转速停转（[RDNA4 Gadget](#rdna4-gadget)）。
- 持久设置：`sudo sysctl debug.rdna4_settings="on rdna4-gfxcap=2000"`（NVRAM 变量 `rdna4-settings`），每次启动时读取，优先级低于同名的启动参数，适用于 `rdna4-pvcursor`、`rdna4-accelgl`、`rdna4-head2dp`、`rdna4-pvfast`、`rdna4-hotplug` 和 `rdna4-gfxcap`。如果一次启动撑不过两分钟，这些设置会被关闭。

## RDNA4 Gadget

<div align="center">

![RDNA4 Gadget：菜单栏中的读数，以及 Driver、Tweaks、Fans 和 Gadget 标签页](../images/gadget.gif)

</div>

一个用于显卡和驱动的菜单栏应用。安装包会将 `RDNA4Gadget.app` 装到 /Applications；`make gadget` 则从 `src/gadget` 构建它。需要 macOS 13 或更高版本。

- **读数**：在菜单栏中显示显卡的温度，也可以选择同时显示功耗。点击后会显示热点温度、GPU 和显存频率、负载、风扇以及已用显存，并附有最近两分钟的温度和功耗曲线图。
- **Driver**：并列显示已安装的版本与最新发布版本，有新版本时发送通知。它负责安装、更新和卸载驱动：kext 会装进 OpenCore 启动时所用的 EFI，旧的 `config.plist` 会保留下来以便恢复。只有在你主动要求时才会提供测试版本。
- **Tweaks**：Super Resolution（AMD FSR 1），可设置渲染比例和锐度；通过 AMD FSR 实现的 MetalFX；用于 Wine 下 Windows 游戏的 FSR 4；Anti-Lag 和 Anti-Lag 2。
- **Fans**：使用显卡自带的风扇曲线或自定义五点曲线，并可设置显卡温度较低时风扇是否停转（零转速）。
- **其他 GPU 插件**：如果有 VirtualSMC GPU 插件，会显示它的 SMC 键（`TGDD`、`TG0P` 等）。
- **语言**：应用跟随 macOS 的语言，支持与本 README 相同的 18 种语言。

## 安装

从 0.6.0 起，安装器会完成全部步骤，包括 EFI 分区：

1. 在 `Kernel → Add` 中启用 **Lilu 1.7.1 或更新版本**，并按照 [OpenCore 设置](#opencore-设置)配置 `csr-active-config`、`SecureBootModel` 和 BIOS：对前两项安装器只会警告，不会修改。请在 U 盘上保留一份确认可用的 EFI。
2. 打开 `AMDRadeonRDNA4-<version>.dmg`，再打开其中的安装包。它未签名，因此第一次 macOS 会拒绝打开：前往**系统设置 → 隐私与安全性**，点按**仍要打开**。或在终端中运行：`sudo installer -pkg AMDRadeonRDNA4-<version>.pkg -target /`。
3. 安装器会找到 OpenCore 启动所用的 EFI 分区并挂载它，把 kext 复制进去，在 `config.plist` 中将其添加到 Lilu 之后，关闭其他显卡 kext，并设置 `boot-args`、`NVRAM → Delete` 和 `ResizeAppleGpuBars`。旧的 `config.plist` 和 kext 保留在 `EFI/rdna4-backups` 中。如果无法安全完成（没有 Lilu、启用了 vault、两个分区上都有 OpenCore），它会说明原因，不做任何改动。
4. 重新启动。

### 手动安装

1. 使用 **Lilu 1.7.1 或更新版本**。
2. 将 `AMDRadeonRDNA4.kext`（来自发布版本，或 `Build/AMDRadeonRDNA4-<version>-RELEASE/`）复制到 `EFI/OC/Kexts/`，并在 **Lilu 之后**添加一条 `Kernel → Add` 条目：

   | 键 | 值 |
   |-----|-------|
   | `BundlePath` | `AMDRadeonRDNA4.kext` |
   | `ExecutablePath` | `Contents/MacOS/AMDRadeonRDNA4` |
   | `PlistPath` | `Contents/Info.plist` |
   | `Arch` | `x86_64` |
   | `Enabled` | `true` |

   不涉及代码签名、SIP 修改或 kext 授权：OpenCore 会像注入 Lilu 本身一样把它注入启动内核集合（boot collection）。
3. 禁用其他显卡 kext（WhateverGreen），确保没有其他驱动认领这张卡。
4. *（可选）* 将显卡完整的 2 MiB 闪存转储作为 `ATY,bin_image`，放在 `DeviceProperties` 中该 GPU 的 PciRoot 路径下。没有它时，驱动从显存读取 IP discovery，从 PCI 扩展 ROM 读取 VBIOS（ioreg 中的 `Discovery,Source` 会显示来源）。
5. **放宽 SIP 和 AMFI**，以便 macOS 加载驱动的用户空间 bundle。kext 和 bundle 都是 ad hoc 签名，而非 Apple 签名，并且 bundle 位于 `/Library/GPUBundles`（Metal 只会从这里加载第三方驱动），因此需要做两处让步——与所有同类驱动（包括 nullmoth 的 NVIDIA 驱动）所需的一样：
   - 在 `csr-active-config` 中**关闭文件系统保护**（位 `0x2`）。在它开启时，像 WindowServer 这样的 Apple 平台二进制不会映射非 Apple 的库，而且正是它决定了 `amfi_get_out_of_my_way` 能否生效；这一点无法从 kext 层面绕过（已在 Tahoe 26.6.2 上做过详尽测试）。黑苹果本来就关闭了 kext 签名（位 `0x1`），所以 `csr-active-config = 03000000` 是通常的最低要求（nullmoth 的驱动使用更宽松的 `0A430000`）。
   - **放宽 AMFI**，使 ad hoc 签名被接受，二选一：
     - 在 `boot-args` 中加入 `amfi_get_out_of_my_way=0x1`（最简单，主要测试系统使用此方式），或
     - 在 `Kernel → Add` 中 Lilu 之后加入 [`AMFIPass.kext`](https://github.com/dortania/OpenCore-Legacy-Patcher/blob/main/payloads/Kexts/Acidanthera/AMFIPass-v1.4.1-RELEASE.zip) ——它会让系统其余部分的 AMFI 库验证保持开启。如果 macOS 版本比该 kext 构建时已知的更新（Tahoe 搭配 v1.4.1 时需要），请在 `boot-args` 中加入 `-amfipassbeta`。
6. 从与 kext **同一发布版本**的 `AMDRadeonRDNA4-<version>.pkg` 安装用户空间驱动（Metal、OpenGL、Vulkan），安装时在**自定**中取消勾选 **Kernel extension**，然后重新启动。它安装的内容见：[Metal、OpenGL 与 Vulkan](#metalopengl-与-vulkan)。

测试期间请在 U 盘上保留一份确认可用的 EFI。`rdna4-off=1` 会关闭本插件，`-liluoff` 会关闭所有 Lilu 插件；此时 macOS 使用其默认的帧缓冲。

### OpenCore 设置

**先安装 macOS**，安装时禁用 kext 或使用 `rdna4-off=1`。macOS 安装器和恢复模式中没有安装包里的 Metal 驱动。之后再启用 kext 并安装安装包。

| 设置 | 值 | 原因 |
|---|---|---|
| Lilu | 1.7.1 或更新版本，在 `Kernel → Add` 中位于本 kext 之前 | 旧版 Lilu 在 macOS 26 上会自行禁用 |
| 其他显卡 kext | 禁用 WhateverGreen、NootRX 以及本驱动的旧版本，并移除它们的启动参数 | 只能有一个驱动认领这张卡 |
| `Misc → Security → SecureBootModel` | `Disabled` | Apple 安全启动会拒绝未经 Apple 签名的 kext |
| `csr-active-config` | `03000000` 或更宽松 | 位 `0x2` 让 WindowServer 能加载 Metal 驱动 |
| `boot-args` | `amfi_get_out_of_my_way=0x1`（或 AMFIPass），不要保留旧的 `rdna4-*` 选项 | 默认设置无需任何驱动选项 |
| `NVRAM → Delete → 7C436110-AB2A-4BBB-A880-FE41995C9F82` | 列入 `boot-args` 和 `csr-active-config` | 否则 OpenCore 会保留已存储的值，并记录 `ignored, exists` |
| BIOS | 开启 Above 4G Decoding，关闭 CSM | 显卡的地址窗口需要它 |
| Resizable BAR | BIOS 中开启或关闭均可。开启时，在 macOS 26.5、26.6 和 26.7.3 上设置 `Booter → Quirks → ResizeAppleGpuBars` = `-1`（完整的 16 GiB），其他版本上设为 `10`（1 GiB）；`0` 为 256 MiB | Apple 的 PCI 驱动把 BAR 限制在 1 GiB；在 macOS 26.5、26.6 和 26.7.3 上 kext 会解除这一限制（`rdna4-rebar=0` 则保留它）。在其他版本上，设为 `-1` 且开启 Resizable BAR 时没有桌面。使用完整 BAR 时，上传缓冲区位于显存中。已测试 256 MiB、1 GiB 和 16 GiB |
| USB | 一份 USB 端口映射（在 Tahoe 上需 USBToolBox 1.2.0 或更新版本） | 没有它，键盘和鼠标可能完全无法使用 |
| 系统睡眠 | 如果 USB 无法唤醒机器：使用 USBWakeFixup，并为你主板的 GPE 添加 `SSDT-USBW` | 部分主板通过一个无人认领的 GPE 唤醒 USB（主要测试系统上是 GPE 8） |

`tools/package/efi.sh`（也位于驱动 bundle 的 `Contents/Resources` 中）就是安装器所运行的脚本。它会找到并挂载 OpenCore 启动所用的 EFI 分区，把上表中 kext、启动参数、`NVRAM → Delete` 和 `ResizeAppleGpuBars` 这几部分应用到其中，并保留备份；也可以用 `--efi /Volumes/EFI` 指定一个已挂载的 EFI。它会报告 SIP 和安全启动的状态，但不会修改它们。仍请保留好 U 盘上的副本，并先用 `--dry-run` 试一下：

```bash
sudo sh tools/package/efi.sh install --kext AMDRadeonRDNA4.kext --dry-run
```

检查配置而不做修改：

```bash
sudo sh tools/package/efi.sh check
```

恢复到上次安装之前的 `config.plist` 和 kext：

```bash
sudo sh tools/package/efi.sh remove
```

### 从 0.3.3 升级

0.4.0 不需要任何启动参数：0.3 所要求的参数已经内置，桌面现在运行在驱动自己的加速器上（`rdna4-accel=4`），而不是 Apple 的半虚拟化 GPU。请从 `config.plist` 的 `boot-args` 中**移除 0.3 的驱动启动参数**（`NVRAM → Add → 7C436110-AB2A-4BBB-A880-FE41995C9F82`），并保持 `boot-args` 列在该 GUID 的 `NVRAM → Delete` 下（或重置 NVRAM），以便使用新的值。尤其是：

- `rdna4-pvgpu=1`：如果保留，它会在原生桌面旁边额外启用 Apple 的半虚拟化 GPU。
- `rdna4-compute=7`、`rdna4-gfx=2`、`rdna4-vm=1`、`rdna4-vmshared=…`、`rdna4-pvgpu-disp=…`、`rdna4-pvgpu-delay=…`、`rdna4-pvfast=1`、`rdna4-pvgl=…`、`rdna4-accel=4`、`rdna4-nativews=…`、`rdna4-dmubload=1`、`rdna4-dcninit=1`、`rdna4-head2dp=1`、`rdna4-syssleep=1`：现在都是默认值。

只保留有意修改默认值的启动参数（[启动参数](#启动参数)），以及不属于本驱动的参数（`amfi_get_out_of_my_way=0x1`、Lilu 的参数）。然后安装同一发布版本的 kext 和安装包（上面的第 6 步取代了 0.3 中按组件安装的脚本），并重启。

0.4.0 还新增了位于 `/Library/GPUBundles` 的 Metal bundle，而 0.3.3 没有，因此**必须按上面第 5 步放宽 SIP 和 AMFI**，即使 0.3.3 不需要这样做也能运行。否则启动进入用户空间后会循环，日志中出现 `disallowing unsupported code signature page shift` 和 `unable to create a validated cs_blob object`：这是 WindowServer 拒绝加载该 bundle，而不是驱动崩溃。

### Metal、OpenGL 与 Vulkan

每个发布版本都附带 `AMDRadeonRDNA4-<version>.pkg`（上面的第 6 步）；自行构建：`make PVGPU=1 all metal-helper mesa package`（着色器翻译器第一次构建时会在 `Build/llvm` 中为 x86_64 编译 LLVM，需要一段时间）。在安装器的**自定**面板中可以不安装启动日志和 Vulkan。它会安装：

| 选项 | 内容 |
|--------|------|
| Kernel extension（kext） | EFI 分区上的 kext 及其设置；如需手动处理 EFI，请取消勾选 |
| Metal 驱动（必需） | 下文所述的驱动 bundle；LaunchDaemon `org.rdna4.air2amdgpu`（WindowServer 的着色器翻译器，日志 `/var/log/rdna4-air2amdgpu.log`）和 `org.rdna4.iop`（每次启动时为 CoreDisplay 做设置，日志 `/var/log/rdna4-iop.log`）；`/usr/local/bin/rdna4-run` |
| 启动日志 | LaunchDaemon `org.rdna4.logd`：每次启动的内核日志保存在 `/var/log/rdna4` |
| Vulkan（RADV） | RADV 的清单文件，位于 `/usr/local/share/vulkan/icd.d`，即 Khronos Vulkan 加载器查找的位置 |

它会替换 0.3 的按组件脚本所安装的内容。卸载方法：`sudo sh /Library/GPUBundles/AMDRadeonRDNA4MTLDriver.bundle/Contents/Resources/uninstall.sh`（会先在 EFI 中关闭 kext）。

用户空间驱动是一个 bundle，即 `AMDRadeonRDNA4MTLDriver.bundle`，安装在 `/Library/GPUBundles`，这是 Metal 加载第三方驱动的唯一位置：

| 位于 `Contents/` 中 | 内容 |
|----------------|------|
| `MacOS/AMDRadeonRDNA4MTLDriver` | Metal 驱动；kext 会把它告知 Metal（`MetalPluginName`） |
| `Frameworks/AMDRadeonRDNA4.framework` | `librdna4`，kext 运行时的客户端，附带头文件以及它所针对的 kext ABI |
| `Frameworks/libvulkan_radeon.dylib` | RADV；`Resources/radeon_icd.json` 是它供 Khronos Vulkan 加载器使用的清单文件 |
| `Helpers/` | 着色器翻译器 `air2amdgpu`、`rdna4-run`、`rdna4-iop`、`rdna4-logd`、`rdna4-fan-apply` |
| `PlugIns/RDNA4VideoDecoders.bundle` | 供 VideoToolbox 加载的视频解码器 |

所有内容都放在 bundle 内部：WindowServer 的沙盒不允许它从 `/Library/Frameworks` 映射库。Metal 只有在 SIP 的文件系统保护关闭时（`csr-active-config` 位 1）才会从 `/Library/GPUBundles` 加载 bundle。kext 和 bundle 必须来自同一发布版本（0.4.0 将 bundle 从 `AMDRadeonRDNA4Metal.bundle` 改了名）。

开发时，`sudo src/gpubundle/install.sh <bundle>` 只会用构建产物替换驱动 bundle。

无需任何启动参数：驱动的默认设置（`src/kext/common/trial.cpp`）就是加速桌面，WindowServer 和 Metal 运行在驱动自己的加速器上。如果想改用显卡上的 Apple 半虚拟化 GPU（0.4.0 之前的桌面方案），请设置 `rdna4-accel=0 rdna4-pvgpu=1`。

## 启动参数

均不带前导短横线（`name=1`）。上述功能默认开启；下面这些参数用于关闭或修改它们（`=0` 可关闭任何默认功能）。

| 启动参数 | 作用 |
|----------|--------|
| `rdna4-off=1` | 插件不挂钩任何东西，也不启动任何东西，连日志都不启动；macOS 使用其默认的帧缓冲。 |
| `rdna4-modeset=0` | 只使用启动时的模式；不切换分辨率。 |
| `rdna4-head2=0` | 除启动显示器外不使用其他显示器。 |
| `rdna4-heads=<n>` | 启动显示器之外的显示器数量（1-3；默认每个接口一台）。 |
| `rdna4-head2dp=0` | 除启动显示器外不使用 DisplayPort 上的显示器（启动后接入的显示器得不到加速显示）。 |
| `rdna4-hotplug=0` | 第二台显示器不支持热插拔（`1`：只记录其引脚状态）。 |
| `rdna4-syssleep=0` | macOS 拒绝系统睡眠（与任何不受支持的显卡一样）。 |
| `rdna4-vrr=0` | 不启用可变刷新率（FreeSync），连带也没有 HDR（macOS 需要它提供的时序范围）。 |
| `rdna4-hdr=0` | 不提供 HDR 模式。 |
| `rdna4-audio=0` | 不启用 DisplayPort 音频（显卡的音频功能交给 macOS）。 |
| `rdna4-gfxoff=0` | 图形模块空闲时不断电（GFXOFF，画面静止时约省 3 W）。 |
| `rdna4-hdcp=0` | 不使用 HDCP：与 DisplayPort 显示器之间的链路不加密。 |
| `rdna4-nosleep=1` | 显示器睡眠不起作用（屏幕保持开启）。 |
| `rdna4-rot180=1` | 将启动显示器的扫描输出旋转 180 度读取（HUBP `DCSURF_SURFACE_CONFIG.ROTATION_ANGLE`），并相应镜像硬件光标，适用于倒装的面板（默认关闭；`sysctl debug.rdna4_rot180=0/1` 可实时切换）。 |
| `rdna4-noedid=1` | 不读取 EDID（适用于在 DDC 上行为异常的显示器）。 |
| `rdna4-boot4k=0` | 接在被动 DP++ 转接头后面的 HDMI 启动显示器保持固件点亮时的状态。 |
| `rdna4-accelbare=<0,1>` | 是否在没有显示器时向 WindowServer 展示驱动的帧缓冲：`0` 为展示（Tahoe 之前的默认值：之后接入的显示器会出现），`1` 为不展示（Tahoe 上的默认值）。 |
| `rdna4-hpdmask=<bits>` | 视为低电平的热插拔引脚（位 0 为 HPD1），也可通过 `sysctl debug.rdna4_hpdmask` 设置：不碰线缆即可模拟显示器拔出和插入，用于测试热插拔。 |
| `rdna4-dpdual-khz=<kHz>` | 假定被动 DP++ 转接头所能承载的 TMDS 时钟。 |
| `rdna4-accel=0` | WindowServer 不运行在驱动自己的加速器上（默认 4；如果某次启动中它未能存活，下次启动会跳过它）。 |
| `rdna4-earlypresent=0` | WindowServer 的提交像以前一样等到其绘制命令进入 ring 后才进行（默认：改为让其 present 等待，这样它可以同时绘制下一台显示器的帧）。 |
| `rdna4-headvbl=0` 或 `=1` | 在驱动自己的加速器上，关闭或开启来自各显示器垂直消隐的 VBL 中断（开启后，IOFramebuffer 的 VBL 时间——display link 依此计时——跟随显示器）。Tahoe 之前的系统默认开启，Tahoe 上默认关闭。 |
| `rdna4-accelgl=0` | 在驱动自己的加速器上 OpenGL 使用软件渲染（默认 1：Apple 的 GL-on-Metal 渲染器运行在驱动的 Metal 设备上；`sysctl debug.rdna4_accelgl` 可为之后启动的应用切换）。 |
| `rdna4-webkitgpu=0` | Safari 沙盒化的 GPU 进程交由系统策略处理（默认开启：允许其加载驱动 bundle，从而让 WebGL 在显卡上运行）。 |
| `rdna4-mes=0` | 所有应用的图形任务都在同一个图形 ring 上，而不是各自的 MES 队列（默认 6；`rdna4-mesdepth=<n>`：WindowServer 的队列可容纳多少个命令缓冲区，默认 1，0 = 不限制；`rdna4-n48ndepth=<n>`：图形 ring 同时可容纳多少个 Vulkan（RADV）应用的提交，默认 1，0 = 不限制）。 |
| `rdna4-appheld=0` | 应用的窗口帧（CAMetalLayer drawable）绘制在主机内存而非显存中（此时 WindowServer 通过总线读取）；`rdna4-nativeheld=0` 效果相同。kext 会把两者告知 Metal 驱动，因此无法读取启动参数的沙盒应用也会遵循。 |
| `rdna4-vcn=0`、`rdna4-gva=0` | 不使用硬件视频（用于 Vulkan Video 的视频引擎和 JPEG 解码器，默认开启）；macOS 自身的视频（VideoToolbox）使用软件处理（默认：在显卡上）。 |
| `rdna4-presentasync=1` | present 的复制和缩放在显卡的第二个 DMA 引擎和一个计算队列上进行，不占用图形 ring（`sysctl debug.rdna4_presentasync` 可实时切换）。 |
| `rdna4-gfxcap=<MHz>` | 图形频率上限（`0`：使用显卡自身的值；也可作为持久设置，见 *电源*）。 |
| `rdna4-compute=<0-7>` | 计算初始化阶段（默认 7，包含运行时；3：仅电源管理固件和显示相关频率；`0` 关闭）。 |
| `rdna4-gfx=0`、`rdna4-vm=0` | 不启用图形 ring；不为每个客户端提供独立地址空间（两者都是 Metal 所必需的）。 |
| `rdna4-pvgpu=1` | 在显卡上启用半虚拟化 GPU（需 `make PVGPU=1` 构建）：Metal、OpenGL、通过 MoltenVK 的 Vulkan（配合 `rdna4-accel=0`）。 |
| `rdna4-pvgpu-disp=<0-7>` | 哪些显示器归半虚拟化 GPU 管理（默认 7：全部；WindowServer 在显卡上合成）。 |
| `rdna4-pvgpu-delay=<s>` | 插件启动后延迟多少秒发布半虚拟化 GPU（默认 5）。 |
| `rdna4-pvcursor=0` | 不使用硬件光标（WindowServer 把指针绘制进每一帧）。 |
| `rdna4-pvgl=1` | OpenGL 运行在半虚拟化 GPU 的设备上（默认关闭：在原生桌面上 OpenGL 运行在驱动自己的加速器上，见 `rdna4-accelgl`）。 |
| `rdna4-pvmac2=1` | 半虚拟化设备报告 Mac GPU family 2：Safari 中的 WebGL 可用（Chrome 的尚不可用）。 |
| `rdna4-pvscaled=0` | 不提供大于显示器的缩放模式。 |
| `rdna4-pvfast=0` | 每种尺寸使用最接近 60 Hz 的刷新率，而不是最高刷新率。 |
| `rdna4-linkup=1` | 当某个模式需要时，将启动显示器的 DisplayPort 链路训练到显示器支持的最大链路（HBR3），用于 200 Hz 和 240 Hz 的 2560x1440；`2`：启动时也会训练固件留下的降级链路（默认关闭）。 |
| `rdna4-qhd2=<1-3>` | 第二台 2560x1440 DisplayPort 显示器以高于 60 Hz 运行：1 最高 144 Hz，2 最高 165 Hz，3 最高到其链路所能承载的刷新率（默认关闭）。 |
| `rdna4-dmubload=0`、`rdna4-dcninit=0`、`rdna4-coldboot=1` | 使用固件自带的显示固件，而非 kext 自己的；显示引擎保持固件留下的状态，而非从零启动；从重置后的显卡真正冷启动。 |
| `rdna4-dispclk=<MHz>`、`rdna4-dcfclk=<MHz>`、`rdna4-uclk=<MHz>`、`rdna4-fclk=<MHz>` | 向电源管理固件请求的频率下限（`rdna4-dispclk=0`：不干预频率，没有 4K）。 |
| `rdna4-vmshared=<0-2>`、`rdna4-hang=0` | 计算任务在哪里运行（2，默认：从地址空间池中分配，每个应用一个；1：两个共享内核队列和八个地址空间）；关闭挂起任务的恢复。 |
| `rdna4-trap=0` | 不使用着色器陷阱处理程序：读写不属于自己的内存或永不结束的着色器会使图形环停住，直到重启。 |
| `rdna4-client-policy=root` | 计算运行时的客户端仅限 root。默认情况下也对已登录用户和 WindowServer（原生 Metal 设备的应用）开放：仅在其独立的 GPU 地址空间中（`rdna4-vm=1`），且不提供显示、传感器和电源相关调用。 |
| `rdna4-nativews=0`、`rdna4-nativeheld=0` | 使用半虚拟化 GPU 时：WindowServer 使用 Apple 的 Metal 插件（默认 3：驱动自己的）；WindowServer 的渲染目标不保留在显存中。 |
| `rdna4-cursor=1` | 不使用半虚拟化 GPU 时启用硬件光标（通过 Apple 的帧缓冲驱动）。 |
| `rdna4-trace=1` | 记录 Apple 的帧缓冲驱动向本驱动发出的每个请求。 |
| `rdna4-gputimeline=1` | 记录每次图形和 Vulkan 提交的运行时间（也可通过 `sysctl debug.rdna4_gputimeline` 开启；由 `tools/rig/gpu-timeline.py` 读取）。 |
| `rdna4-pcidiag=1` | 记录驱动挂载前后显卡的 PCI 状态。 |
| `-rdna4dbg` | 为本插件启用 Lilu 的调试日志（Lilu DEBUG 构建）。 |

诊断和实验用参数（`rdna4-modedump`、`rdna4-dmubping`、`rdna4-dmubhist`、`rdna4-dmubver`、`rdna4-smuping`、`rdna4-ihdump`、`rdna4-ih`、`rdna4-pspdump`、`rdna4-dptrain`、`rdna4-wakediff`、`rdna4-clocks`、`rdna4-coldprobe`、`rdna4-lutbypass`、`rdna4-8bpc`、`rdna4-keepbpc`、`rdna4-pm`、`rdna4-sleeptest`、`rdna4-gfx*`、`rdna4-vm-*`、`rdna4-cursor*`、`rdna4-pvgpu-class`、`rdna4-pvgpu-match`、`rdna4-accelcensus`、`rdna4-dscboot`、`rdna4-flip`、`rdna4-vbl`、`rdna4-faultpage`、`rdna4-sleepkeep`、`rdna4-sleepabort`、`rdna4-steptrace`、`rdna4-ndrvdelay`、`rdna4-kextpoll`、`rdna4-jpegprobe`、`rdna4-vpanub`、`rdna4-vrambench`、`rdna4-vrrprobe`、`rdna4-nativeapps` 等）的说明位于 `src/` 中使用它们的地方以及 `docs/` 中（[docs/index.md](../index.md)）。

## 工作原理

在没有 macOS 驱动的显卡上，macOS 用 Apple 通用的 `IONDRVFramebuffer` 及其启动 NDRV 驱动固件的帧缓冲，而这个 NDRV 只知道一种模式，对显示器一无所知。该驱动向其 NDRV 发出的每个请求都会经过 `IONDRVFramebuffer::doDriverIO`。

1. **挂钩**（`src/kext/common/plugin.cpp`）：Lilu 接管 `doDriverIO` 的路由；Navi 48 显卡上的帧缓冲由 kext 应答，其余一切仍由 Apple 的代码处理。（独立的 `IOFramebuffer` kext 无法加载：它的框架位于系统内核集合中，而 OpenCore 注入的是启动内核集合，并且 Tahoe 不再允许 ad hoc 签名的 kext 从 `/Library/Extensions` 加载。）
2. **设备**（`src/kext/display/device.cpp`）：BAR5 寄存器、VBIOS、IP discovery、固件点亮的 pipe、各显示器的 EDID、模式表。
3. **应答**（`src/kext/display/ndrv.cpp`）：模式、时序、连接状态、EDID 和显示器电源都根据 kext 的状态应答；IOFramebuffer 这一侧（模式缓存、控制台、电源管理）仍由 Apple 的代码负责。
4. **显示**：分辨率切换、额外的 pipe、链路训练和睡眠交由显示引擎处理，主要通过显示微控制器（DMUB）的命令，做法与 `amdgpu` 相同（`src/kext/display/modeset.cpp`、`src/kext/display/pipe2/pipe2.cpp`、`src/kext/io/dp/dptrain.cpp`）。
5. **计算**（`src/kext/compute/compute.cpp`、`src/kext/compute/runtime.cpp`）：PSP 加载固件，随后 SMU、图形和计算引擎、复制引擎以及 GPU 的页表依次启动。
6. **Metal**（`make PVGPU=1`）：默认情况下，kext 发布它自己的加速器（`src/kext/accel/rdna4accel.cpp`、`src/kext/accel/ioaccel_thunks.S`），并把它的 Metal 驱动 bundle 告知 Metal，WindowServer 和应用都运行在其上，命令流通过 kext 的运行时提交（`src/kext/compute/n48nkext.cpp`），着色器由 `air2amdgpu` 从 AIR 翻译。使用 `rdna4-accel=0 rdna4-pvgpu=1` 时，kext 则改为充当 Apple 的 `AppleParavirtGPU` 的宿主（`src/kext/pvgpu/pvgpu.cpp`），在显卡上执行它的命令流。无论哪种方式，显示画面都由显卡的显示引擎扫描输出（`src/kext/pvgpu/pvscanout.hpp`）。

每一层探测到的信息都发布在注册表中（`AtomBIOS,*`、`Discovery,*`、`Pipe,*`、`Modes,Count`、`VRAM,TotalMB` 等），可以用 `ioreg` 查看。

## 计算运行时

使用 `rdna4-compute=7` 时，kext 会发布 `RDNA4ComputeService`，以 root 身份运行的程序可以执行 clang 构建的 gfx1201 内核（`clang -target amdgcn-amd-amdhsa -mcpu=gfx1201`，然后 `ld.lld -shared`）：

```sh
sudo rdna4-run info                   # 阶段、堆、客户端的地址空间
sudo rdna4-run selftest               # 使用 LDS 和屏障的内核，逐一校验每个结果
sudo rdna4-run bench                  # 传输、显存带宽、SGEMM 和 WMMA，与 CPU 对比
sudo rdna4-run sensors                # 温度、功耗、频率
sudo rdna4-run load k.hsaco my_kernel # 加载代码对象，描述一个内核
```

在 C 中使用 `src/gpubundle/include/librdna4.h`：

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

内核可以获得其 kernargs、每个工作组最多 64 KiB 的 LDS，以及每个通道（lane）最多 16 KiB 的 scratch 内存；要求调度指针或队列指针的内核会在加载时被拒绝，原因记录在内核日志中。

## 构建

连同子模块一起克隆（`git clone --recursive`，或 `git submodule update --init`；子模块位于 `lib/`）。

```sh
tools/build/fetch-linux.sh      # 仅需一次：kext 构建所需的 Linux 部分（lib/linux，稀疏检出）
tools/build/fetch-firmware.sh   # 仅需一次：计算初始化所需的 AMD 固件（两种芯片的固件），放入 lib/linux-firmware/amdgpu/
make                            # kext 和各程序（x86_64，macOS 11 及更高版本）
make PVGPU=1                    # Metal 路径：默认使用驱动自己的 Metal 驱动（OpenGL、通过 MoltenVK 的 Vulkan），rdna4-pvgpu=1 时为半虚拟化
make PVGPU=1 metal-helper       # 配套的着色器翻译器
make mesa && make vkcube        # RADV 和 Khronos 的 vkcube
make metal-driver               # AMDRadeonRDNA4MTLDriver.bundle：包含 librdna4、RADV 和辅助程序的 Metal 驱动
make package                    # AMDRadeonRDNA4-<version>.pkg 和 .dmg：kext、bundle 及其守护进程打包为一个安装包
make package GADGET=0           # 同上，但不含需要 Xcode 的菜单栏应用
make CONFIG=DEBUG               # 不优化，定义 DEBUG
make test                       # 主机端测试：解析器、EDID 样例、对照 Linux 检验显示引擎的执行计划
make clean                      # 清除 make 构建的内容（make distclean：清除整个 Build/）
tools/build/amdxc64.sh          # 可选：从 lib/wine（稀疏检出）构建 Proton 的 amdxc64.dll，用于 Wine 下 D3D12 游戏的 FSR 4
```

构建结果位于 `Build/AMDRadeonRDNA4-<version>-<RELEASE|DEBUG>/`（kext、驱动 bundle，以及存放程序的 `bin/`）；`make product-dir` 会打印该目录。`Makefile` 兼容 macOS 自带的 GNU make 3.81 以及 BSD make；`AMDRadeonRDNA4.xcodeproj` 只是它的一个前端。

没有 Xcode 时，只需其 Command Line Tools 即可运行 `make metal-driver` 和 `make package GADGET=0`：此时由 macOS 为应用提供的编译器生成 bundle 的 Metal
库（`tools/metal/metalc.m`）。以这种方式生成的库需要生成时所用的 macOS 版本或更高版本：要给他人安装的内容，请用 Xcode 构建。

在 **Linux / WSL** 上，使用基于 macOS SDK 制作的 [osxcross](https://github.com/tpoechtrager/osxcross) 工具链（kext bundle 需要 Apple 的 ld64）：`tools/build/build-osxcross.sh`。`make test` 只需要 clang。

## 在虚拟机中测试

`VMTEST=1` 构建还会接管 QEMU 的 `vmware-svga`（不操作寄存器，使用样例 EDID，切换分辨率时调整虚拟机显示尺寸），用于 [OSX-KVM](https://github.com/kholia/OSX-KVM) 客户机：

```sh
tools/build/build-osxcross.sh VMTEST=1
tools/vm/vm-opencore.sh --kext "$(make -s product-dir VMTEST=1)"/AMDRadeonRDNA4.kext --lilu ~/kexts/Lilu.kext
```

`emu/` 中有一个 RX 9070 XT 的 QEMU 模型（它的 PCI 身份、BAR、GOP 留下的寄存器状态、为 kext 轮询的部分提供的活动引擎、位于其 option ROM 中的 GOP 驱动），因此为真实显卡构建的版本可以在虚拟机中运行它自己的代码路径：先运行 `tools/vm/emu-build.sh`，再运行 `tools/vm/emu-boot.sh`。QEMU 设备采用 GPL-2.0-or-later 许可，GOP 驱动采用 BSD-2-Clause-Patent 许可；仓库的其余部分采用 BSD-3-Clause 许可。

## 文档

各目录和源文件的说明：[docs/index.md](../index.md)。半虚拟化 GPU 的设计笔记和测量数据位于 `docs/m0-pvgpu.md` 和 `docs/m1-stream.md`，原生 Metal 驱动的则位于 `docs/native-metal-spike.md`。

## 性能

于 2026-12-27 使用 0.6.0 测得，环境为启用 Resizable BAR 的 RX 9070 XT、Ryzen 7 9700X 和 macOS Tahoe 26.6.2。每个数值均为三次运行的中位数。

**本项目的测试以一台 Apple M5 Mac 为参照**（8 核 GPU、16 GB、macOS 26.5.2）：`test/` 中的 Metal 测试也在它上面运行，显卡的结果会与 Apple 自家驱动的结果核对。表格同时列出它的速度以供比较。一个是台式机显卡，另一个是集成在处理器中的 GPU，因此比较的是两台机器，而不是两个驱动。

| 测试 | RX 9070 XT | Apple M5 |
|---|---|---|
| FP32 乘加运算 | 40 TFLOPS | 3.0 TFLOPS |
| 读写 4 MiB 缓冲区的计算内核 | 3230 GB/s | 299 GB/s |
| 读写 256 MiB 缓冲区的计算内核 | 575 GB/s | 130 GB/s |
| 复制 4 MiB 缓冲区 | 2220 GB/s | 300 GB/s |
| 复制 256 MiB 缓冲区 | 574 GB/s | 133 GB/s |
| 1000 次绘制调用 | 1.11 ms | 0.25 ms |
| 10000 次绘制调用 | 11.2 ms | 0.77 ms |
| 构建 131072 个三角形的加速结构 | 23 ms | 3.9 ms |
| 射向由 131072 个三角形组成的山丘的光线, 从相机发出 | 6700 百万条/s | 3950 百万条/s |
| 射向由 131072 个三角形组成的山丘的光线, 随机方向 | 2080 百万条/s | 2650 百万条/s |
| 射向 131072 个分散三角形的光线, 从相机发出 | 878 百万条/s | 1570 百万条/s |
| 射向 131072 个分散三角形的光线, 随机方向 | 514 百万条/s | 340 百万条/s |
| 射向一个网格的 2000 份副本的光线, 从相机发出 | 1530 百万条/s | 1960 百万条/s |
| 射向一个网格的 2000 份副本的光线, 随机方向 | 721 百万条/s | 1040 百万条/s |

传输速率同时计入读取和写入的字节。M5 在绘制调用、构建加速结构以及六项光线测试中的四项上领先。

| 显卡上的游戏 | 结果 |
|---|---|
| vkQuake (MoltenVK), `timedemo demo1`, 1920x1080 | 139.5 fps |
| vkQuake2, `timedemo` `demo1.dm2`, 5120x2880 | 247 fps |
| OpenMW RTX, Vulkan 路径追踪，1920x1080，以 1280x720 计算 | 118.0 fps |

| MLX: 矩阵乘积 | RX 9070 XT | Apple M5 |
|---|---|---|
| 1024x1024, FP32 | 14.1 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP32 | 25.4 TFLOPS | 2.8 TFLOPS |
| 4096x4096, FP32 | 28.0 TFLOPS | 2.8 TFLOPS |
| 1024x1024, FP16 | 29.7 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP16 | 84.9 TFLOPS | 2.9 TFLOPS |
| 4096x4096, FP16 | 124.1 TFLOPS | 3.1 TFLOPS |

显卡运行的是 MLX 0.34.0。M5 运行的是 Homebrew 构建的 MLX 0.32.1，其中没有面向 M5 神经加速器的内核；未测量包含这些内核的构建。当一个或两个矩阵被转置时，FP32 在显卡上为 14 到 31 TFLOPS。

所用程序为 `test/metal-bench.m`、`test/ray-bench.m` 和 `test/mlx-matmul.cpp`。

## 已知问题

### 显示器与模式

- 在 Tahoe 上，启动时未连接的显示器在之后接入时不会点亮：请接好它再重启。（`rdna4-accelbare=0` 会像 Tahoe 之前那样把未使用的端口展示给 WindowServer，那时这样是可行的；尚未在 Tahoe 上尝试。）
- 不使用 DSC 的高速 DisplayPort 模式只会为接在显卡第一个 DisplayPort 接口上的启动显示器计算，最高 3840x2160。在其他接口上，或使用更宽的模式时，如果 kext 自己的表中没有相应时序，显示器会停留在较慢的模式。提交一个包含显示器名称和日志中 `modes:` 行的 issue，即可添加。
- 显示流压缩（DSC，用于 3840x2160 120 Hz、144 Hz 和 240 Hz 等模式）只能在 DisplayPort 启动显示器上工作，该显示器须接在显卡的第一个 DisplayPort 接口上，且 OpenCore 控制台的尺寸须与该模式一致。如果只连接了这一台显示器，较小的控制台也可以。接有第二台显示器时，4K 240 Hz 可能不会出现。DSC 在第二台显示器上不可用。
- DisplayPort 启动显示器上大于 OpenCore 控制台的模式仅在它是唯一连接的显示器时可用。HDMI 启动显示器保持控制台的尺寸，接在被动 DP++ 转接头后面的 4K 显示器除外。将 OpenCore 的 `Resolution` 设为 `Max` 可以避免这两个问题。
- 不支持 DisplayPort MST（菊花链显示器、MST 集线器和扩展坞）。
- 不支持 HDMI 2.1（FRL）：HDMI 最高 600 MHz，即 3840x2160 60 Hz。
- HDR 只能在 EDID 声明支持 HDR10 的 DisplayPort 启动显示器上运行，mastering 数据交由显示器处理。
- 不支持 HDMI 音频。

### 图形、计算与视频

- 执行由着色器编码的命令时，CPU 会等待显卡，每次执行一次。显卡仍在写入细分因子时，使用曲面细分的绘制也会让 CPU 等待。
- 半虚拟化模式下（`rdna4-accel=0 rdna4-pvgpu=1`）不支持光线追踪、Metal 堆、参数缓冲区和间接命令缓冲区，每个阶段最多 16 个纹理，因此 Chrome 的 WebGL 无法运行。原生驱动（默认）支持以上全部功能。
- 显卡上的 OpenGL 需要 Tahoe 26.6.2 的渲染器；在其他 Tahoe 版本上，OpenGL 以软件方式运行。
- 已经在运行的帧无法中断：显卡只能在任务与任务之间切换各应用的图形工作，因此负载很重的游戏可能使桌面卡顿。永不结束的绘制会占用显卡约两秒，随后被终止并通知其应用。
- Chromium 和 Electron 窗口有时会出现 64 像素的方块，显示较早的画面（issue #114）。
- 浏览器中的视频可能丢帧，见于只接一台显示器的情况（issue #112）；`rdna4-headvbl=1` 对报告者有所帮助。
- 在关键帧之间改变尺寸的 VP9 或 AV1 码流（参考帧缩放）无法解码，AV1 super-resolution 也无法解码。在关键帧处改变尺寸则已支持。
- HDCP：受保护内容（Apple TV 应用中购买和租借的内容、Safari 中的 DRM 流）无法播放。与 DisplayPort 显示器之间的链路，只要显示器支持，就会用 HDCP 2.2 或 1.4 加密（`rdna4-hdcp=0` 关闭此功能；[docs/hdcp-plan.md](../hdcp-plan.md)）；HDMI 上没有 HDCP。而且无论如何 FairPlay 都不太可能接受驱动自己的视频解码（issue #109）。

### 机器与显卡

- 这张显卡必须是固件的主显示设备。如果以另一块 GPU（例如 Intel 核显）为主显示设备，驱动的计算和 Metal 不会启动。
- 在以下情况下显存频率保持在最高档，从而增加空闲功耗：启动显示器以外的某台显示器以 4K 运行时；启动显示器的模式超过 600 MHz 时（4K 144 Hz）；以及使用垂直消隐短于 600 us 的模式时（大多数高刷新率，以及许多带缩减消隐的 60 Hz 模式）。显示器睡眠期间会释放。
- Navi 44 显卡（RX 9060 XT、RX 9060）只在用户的机器上运行过。在其中一台上，WindowServer 在设置显示器时停止（issue #42）。
- 在 Sequoia 15.8.3 下的 RX 9070 GRE 上，Weather.app 一打开就会退出（issue #108）。
- 直通给虚拟机（Proxmox、VFIO）时，如果 macOS 关机或重启后虚拟机再次启动，显卡可能使宿主机死机（issue #130）。
- 在一张 RX 9070 XT（Tahoe 26.7.5）上，启用 Resizable BAR 时 Metal 无法启动，关闭时 4K 显示器会闪烁。原因尚不清楚（issue #201）。

## 许可证

AMDRadeonRDNA4 以 [BSD 3-Clause License](../../LICENSE) 发布，版权所有 (c) 2026 Sunneva N. Mariu。发布版本还附带采用各自许可证的组件，其中包括 AMD 的固件：[docs/licenses.md](../licenses.md) 列出了这些组件。`emu/` 中的 QEMU 设备采用 GPL-2.0-or-later 许可，其 GOP 驱动采用 BSD-2-Clause-Patent 许可；两者都不包含在发布版本中。
