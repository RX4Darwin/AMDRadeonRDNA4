<div align="center">

[English](../../README.md) | [Français](README.fr.md) | [Español](README.es.md) | [Português](README.pt-BR.md) | [Deutsch](README.de.md) | [Dansk](README.da.md) | [Svenska](README.sv.md) | [Íslenska](README.is.md) | [Polski](README.pl.md) | [Türkçe](README.tr.md) | [العربية](README.ar.md) | [فارسی](README.fa.md) | [हिन्दी](README.hi.md) | [Русский](README.ru.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [조선말](README.ko-KP.md)

# AMDRadeonRDNA4

Nativer Display- und Grafiktreiber für RDNA 4 unter macOS

Unterstützte Karten:

Radeon RX 9060 | Radeon RX 9060 XT | Radeon RX 9070 | Radeon RX 9070 XT | Radeon RX 9070 GRE | Radeon AI PRO R9700

[![CI](https://img.shields.io/github/actions/workflow/status/RX4Darwin/AMDRadeonRDNA4/ci.yml?branch=next&label=CI)](https://github.com/RX4Darwin/AMDRadeonRDNA4/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/RX4Darwin/AMDRadeonRDNA4?color=yellow)](../../LICENSE)
[![Arch](https://img.shields.io/badge/arch-x86__64-blue)](#unterstützte-karten)
[![GPU](https://img.shields.io/badge/GPU-AMD%20Radeon%20RDNA4-red?logo=amd&logoColor=white)](#unterstützte-karten)
[![OS](https://img.shields.io/badge/OS-macOS-grey?logo=apple&logoColor=white)](#macos-versionen)
[![Issues](https://img.shields.io/github/issues/RX4Darwin/AMDRadeonRDNA4?color=yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/issues)
[![PRs](https://img.shields.io/badge/PRs-welcome-yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/pulls)
[![Release](https://img.shields.io/github/v/release/RX4Darwin/AMDRadeonRDNA4?color=orange)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases/latest)
[![Contributors](https://img.shields.io/github/contributors/RX4Darwin/AMDRadeonRDNA4?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/graphs/contributors)
[![Downloads](https://img.shields.io/github/downloads/RX4Darwin/AMDRadeonRDNA4/total?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases)
[![Stars](https://img.shields.io/github/stars/RX4Darwin/AMDRadeonRDNA4?style=flat)](https://github.com/RX4Darwin/AMDRadeonRDNA4/stargazers)

![Über diesen Mac: AMD Radeon RX 9070 XT 16 GB unter macOS Tahoe 26.6.2](../images/about-this-mac.webp)

</div>

> Dies ist eine Übersetzung. Maßgeblich ist die englische [README](../../README.md).

Ein macOS-Treiber für AMD-Radeon-Grafikkarten mit **RDNA 4** (Navi 48: RX 9070 XT, RX 9070, RX 9070 GRE, Radeon AI PRO R9700;
Navi 44: RX 9060 XT, RX 9060) auf x86_64-Hackintoshs. Er ist ein **Lilu-Plugin**, wird von OpenCore injiziert und gegen
das MacKernelSDK gebaut; Cross-Kompilierung funktioniert auf Apple Silicon sowie unter Linux/WSL.

macOS hat keinen Treiber für RDNA 3 oder RDNA 4: Apples AMD-Unterstützung endet bei RDNA 2, und ein RDNA-2-Treiber lässt sich
nicht per Spoofing auf Navi 48 bringen (dessen Command-Streams gehören zu einer anderen Architektur). AMDRadeonRDNA4 steuert die Karte selbst:

- **Displays**: bis zu vier, über DisplayPort und HDMI, mit den Modi des Monitors, Moduswechsel, Hot-Plug,
  Display-Ruhezustand und System-Ruhezustand. Der Display-Controller (DCN 4.01) wird vom Kext programmiert, nach dem Vorbild
  des Display-Cores von `amdgpu`.
- **Metal, OpenGL und Vulkan** für Desktop und Apps: Der Treiber bringt einen eigenen Metal-Treiber für die Karte mit, auf
  einem eigenen Accelerator, sodass WindowServer auf der Karte composited und Metal-, OpenGL- und Vulkan-Apps (über MoltenVK)
  auf ihr zeichnen — standardmäßig, ohne virtuelle GPU (bauen mit `make PVGPU=1`). Der paravirtuelle GPU-Treiber von macOS
  bleibt als Alternative erhalten (`rdna4-accel=0 rdna4-pvgpu=1`).
- **Compute**: der Command Processor von GFX12, seine Ringe, die Speicherverwaltung und eine Compute-Laufzeit für
  gfx1201-Kernels, von Grund auf neu geschrieben.

Die Versionen und was sich jeweils geändert hat, stehen in [CHANGELOG.md](../../CHANGELOG.md); Branches, Versionsnummern und Releases in
[CONTRIBUTING.md](../../CONTRIBUTING.md). Bis Oktober 2026 hieß der Treiber RDNA4FB, und ältere Logdateien tragen noch diesen
Namen.

## Unterstützte Karten

| Karte | Chip | PCI-ID (Revision) | Status |
|---|---|---|---|
| <sub>Radeon RX 9070 XT</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC0`)</sub> | <sub>**Unterstützt.** Die Karte, auf der alles entwickelt und getestet wird.</sub> |
| <sub>Radeon RX 9070</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC3`)</sub> | <sub>**Unterstützt, von Nutzern betrieben.** Der Desktop auf dem eigenen Accelerator des Treibers mit Metal und OpenGL: Sequoia 15.8.2 mit drei 4K-Displays (ein Contributor, PRs 45, 61, 119, 125), Tahoe 26.7.3 mit zwei DisplayPort-Displays und einem 5K-Display mit 240 Hz (Issues #106, #124).</sub> |
| <sub>Radeon RX 9070 GRE</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC2`)</sub> | <sub>**Unterstützt, von Nutzern betrieben.** Auf einer Karte mit Revision `0xC2` unter Tahoe 26.7.2 composited der Desktop ab 0.4.0 mit Metal auf der Karte (Issue #10); unter Sequoia 15.8.3 läuft der beschleunigte Desktop mit 0.5.4, wobei Weather.app beim Kompilieren eines Metal-Performance-Shaders-Kernels abbricht (Issue #108, offen). Ihre 48 Compute Units werden gemeldet.</sub> |
| <sub>Radeon AI PRO R9700</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7551`</sub> | <sub>**Unterstützt, von einem Contributor betrieben.** Per Passthrough an Sequoia 15.8.1 in einer Proxmox-VM: der Desktop auf dem eigenen Accelerator des Treibers mit 3440x1440, Metal-Spiele, Moduswechsel und das Boot-Display mit seiner eigenen Bildwiederholrate (PRs 46-49, 55, 56). Das Festhalten des Speichertakts bei kurzen vertikalen Austastlücken und der GFXOFF-Schutz für VMs stecken in PR 54 (offen). Noch nicht auf echter Hardware ohne VM betrieben.</sub> |
| <sub>Radeon RX 9060 XT</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590` (`0xC0`)</sub> | <sub>**Experimentell: nur von Nutzern betrieben.** Auf einer RX 9060 XT 8 GB (Tahoe 26.6.2, zwei HDMI-Displays, Issue #34) läuft die komplette Initialisierung durch und WindowServer composited auf der Karte: Liquid Glass, Metal, HDMI mit 144 und 240 Hz. Auf einer RX 9060 XT 16 GB in einem Rechner mit Intel-iGPU (Tahoe 26.7.2, Issue #42) wird die Initialisierung abgeschlossen, aber WindowServer bricht beim Einrichten der Displays ab (offen). Die RX 9060 XT eines anderen Nutzers steuert ein MSI MP243X mit 75 und 100 Hz über DisplayPort an (Tahoe 26.7.4, Issue #127). Eine weitere RX 9060 XT 16 GB läuft mit 0.5.11 beschleunigt (Issue #162). Der Kext bringt den eigenen Firmware-Satz der Karte mit (PSP 14.0.2, SMU 14.0.2, SDMA 7.0.0, GC 12.0.0), ausgewählt anhand der GC-Version, die die Karte meldet. Gemessen auf einer RX 9060 XT 16 GB unter Linux: dieselben Registerbasen und dasselbe `GB_ADDR_CONFIG` wie bei der RX 9070 XT, 2 Shader Engines und 32 Compute Units, die Display-Pfade ihres VBIOS (zweimal DisplayPort, einmal HDMI) von den Host-Tests geparst, und die Dreiecks- und Farbdreiecks-Streams des Kexts werden korrekt gezeichnet; außerdem durchläuft der Kext mit VBIOS und Firmware dieser Karte jede Initialisierungsstufe im Emulator (PR 17). Hier wurde er auf keiner Navi-44-Karte betrieben.</sub> |
| <sub>Radeon RX 9060</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590`</sub> | <sub>Wie die RX 9060 XT, ungetestet; sie wird vorerst als RX 9060 XT benannt und gezählt (32 Compute Units).</sub> |

Alles, worin sich die Karten unterscheiden (VRAM-Größe, Shader Engines, Display-Pfade, Lage des Compute-Pools), wird
von der Karte gelesen, nicht angenommen (`src/kext/amdgpu/sku.hpp` enthält nur die Namen und die Anzahl der Compute Units). Ein Kext enthält die Firmware
beider Chips, wenn beide Sätze in `lib/linux-firmware/amdgpu/` liegen (`tools/build/fetch-firmware.sh` holt beide); eine Karte, deren Satz dem
Build fehlt, bleibt in der Firmware-Stufe stehen, mit einer Meldung, die genau das sagt.

Auf einer RX 9060 XT unter Linux hat das Auslesen der Register der Display-Engine nacheinander (`tools/linux/linux-capture.sh`)
den Rechner bei `ODM_MEM_PWR_CTRL2` einfrieren lassen; der Kext liest dieses Register nie, Details stehen in `docs/emu-linux.md`.

## macOS-Versionen

| macOS | Status |
|---|---|
| <sub>macOS 27 (x86_64-Kernel, z. B. Liberator)</sub> | <sub>**Noch nicht betrieben**. Der Kext akzeptiert Darwin 26; Lilu selbst braucht dort `-lilubetaall`, bis ein Lilu-Release es unterstützt.</sub> |
| <sub>**Tahoe 26.6.2**</sub> | <sub>**Getestet**: das Haupttestsystem. Alles unter *Funktionen* läuft hier, einschließlich Metal, OpenGL und Vulkan.</sub> |
| <sub>Tahoe 26.7.2 - 26.7.5</sub> | <sub>**Von Nutzern gemeldet**: der Desktop auf dem Accelerator des Treibers auf RX 9070 XTs (26.7.3, Issues #23 und #40 sowie die PRs eines Contributors), einer RX 9070 (26.7.3, Issues #106 und #124), einer RX 9070 GRE (26.7.2, Issue #10); die Displays einer RX 9060 XT (26.7.4, Issue #127) und ihre Initialisierung (26.7.2, Issue #42). Hier nicht selbst betrieben.</sub> |
| <sub>Tahoe 26.0 - 26.6.1, 26.8 und neuer</sub> | <sub>**Tests nötig.** Displays und Compute sollten wie unter 26.6.2 laufen. OpenGL auf der Karte braucht den Renderer von Tahoe 26.6.2 (der Kext patcht ihn beim Laden; jede andere Version bleibt in Software), und die IOSurface-Suche des Treibers folgt den IOSurface-Interna von 26.6.2.</sub> |
| <sub>**Sequoia 15.8.2**</sub> | <sub>**Getestet** von einem Contributor (Jan Claußen) auf einer RX 9070: der Desktop auf dem eigenen Accelerator des Treibers mit drei 4K-Displays (zwei hinter passiven DP++-Adaptern), Hot-Plug und OpenGL-Fenster (kitty) auf dem Metal-Device des Treibers; Frame-Pacing für GL-Apps (Mixxx), das Video-Hintergrundbild und Hardware-Video (PR 45). Der System-Ruhezustand ist auf diesem Rechner nicht nutzbar (`rdna4-syssleep=0`).</sub> |
| <sub>Sequoia 15.8.1, 15.8.3</sub> | <sub>**Von Nutzern gemeldet**: eine AI PRO R9700 per Passthrough an 15.8.1 in einer Proxmox-VM (ein Contributor, PRs 46-49, 54-56) und eine RX 9070 GRE unter 15.8.3 (Issue #108), beide mit dem Desktop auf dem Accelerator des Treibers. Hier nicht selbst betrieben.</sub> |
| <sub>Sequoia 15.0 - 15.7</sub> | <sub>**Tests nötig.**</sub> |
| <sub>Sonoma 14, Ventura 13, Monterey 12</sub> | <sub>**Tests nötig.** Der Kext wird für macOS 11 und neuer gebaut, aber nichts davon wurde dort ausgeführt.</sub> |
| <sub>**Big Sur 11.6.6 / 11.7.10**</sub> | <sub>**Getestet** für die Displays (zwei Displays, Moduswechsel, Hot-Plug, Display-Ruhezustand) und Compute, bis Oktober 2026. Metal und der Accelerator des Treibers liefen dort nie.</sub> |

Unter macOS 26 wird Lilu **1.7.1 oder neuer** benötigt (ältere Lilu-Versionen deaktivieren sich dort selbst).

## Funktionen

### Displays

- Das Display, das die Firmware (GOP) eingeschaltet hat, wird ohne Flackern oder Reset übernommen: seine EDID wird über DisplayPort-AUX oder
  HDMI-DDC gelesen, seine Modi werden macOS angeboten, der Monitor erscheint mit Namen in den Systemeinstellungen.
- **Moduswechsel** über DisplayPort und HDMI, aus den EDID-Modi des Monitors: HDMI bis 600 MHz (HDMI 2.0, mit Scrambling, für
  Monitore, die SCDC melden), DisplayPort mit vom Kext neu trainiertem Link für Modi oberhalb dessen, was die Firmware trainiert
  hat (2560x1440 mit 144 Hz, 3840x2160 mit 60 Hz). Hohe Bildwiederholraten (1920x1080 mit 120 und 144 Hz). Für einen
  Boot-Bildschirm am ersten DisplayPort-Anschluss der Karte berechnet der Kext die Timings der Display-Engine selbst, für jeden
  Modus bis 3840x2160 und einen Pixeltakt von 1080 MHz.
- **Mehrere Displays**: bis zu drei neben dem Boot-Display (`rdna4-heads`), zwei gleichzeitig getestet. Der Kext schaltet die
  zusätzlichen Pipes selbst ein, mit Registersequenzen, die aus Linux' eigenem DCN-4.01-Code generiert werden: HDMI an beiden HDMI-Anschlüssen,
  DisplayPort mit dem eigenen Link-Training des Kexts (`rdna4-head2dp=1`), HDMI-Monitore hinter passiven DP++-Adaptern.
- **Hot-Plug** des zweiten Displays: Abziehen nimmt es in macOS offline, Anstecken schaltet es wieder ein, auch wenn
  es an den anderen HDMI-Anschluss wandert. Unter Tahoe muss das Display beim Boot angeschlossen sein ([Bekannte Probleme](#bekannte-probleme)).
- **HiDPI und skalierte Modi**, größer als der Monitor („sieht aus wie 2560x1440“ auf einem 4K-Monitor), auf der Karte skaliert.
- **Hardware-Cursor** auf jedem Display, auch mit HiDPI (WindowServer muss dann beim Bewegen des Mauszeigers nichts neu zeichnen).
- **Variable Bildwiederholrate (FreeSync)** auf DisplayPort-Monitoren, die sie unterstützen (48-144 Hz auf den beiden des Test-Rigs), bei den höchsten
  Bildwiederholraten des Monitors, auch mit aktiviertem HDR.
- **HDR** auf einem DisplayPort-Boot-Display, dessen EDID HDR10 unterstützt: macOS bietet es unter „Displays“ an, und der Monitor erhält die HDR-Metadaten
  (PQ) und BT.2020 mit 10 Bit pro Komponente, auch in den HiDPI-Größen „sieht aus wie“ (bei 60 Hz und der höchsten Bildwiederholrate
  des Monitors: in doppelter Größe gezeichnet und herunterskaliert, scharf). HDR in einer Größe unterhalb des 4K des Monitors läuft auf dessen 4K-Modus mit
  derselben Bildwiederholrate, hochskaliert (weicher).
- **Audio über DisplayPort**: Jedes DisplayPort-Display ist ein Tonausgang, eingerichtet anhand seiner eigenen EDID, über Apples eigenen
  GPU-Audiotreiber.
- **Display-Ruhezustand und System-Ruhezustand**: Die Displays gehen in den Ruhezustand und wachen wieder auf; das System schläft und wacht auf, und der Desktop ist
  ein paar Sekunden nach einem Tastendruck auf jedem Display zurück (die Karte wird nach dem Stromverlust von Grund auf neu
  initialisiert).
- **Kaltstart**: Die Display-Engine kann mit der eigenen Display-Firmware des Kexts gestartet und aus dem Nichts eingeschaltet werden, sogar
  nach einem Reset der Karte (`rdna4-dmubload`, `rdna4-dcninit`, `rdna4-coldboot`).

### Metal

Der Treiber hat einen eigenen Metal-Treiber für die Karte: ein Metal-Plug-in (`AMDRadeonRDNA4MTLDriver.bundle`), das Apples
Metal.framework lädt und das auf dem eigenen Accelerator und der eigenen Command-Submission des Treibers läuft — Metal nativ, ohne virtuelle GPU.
WindowServer und Apps nutzen ihn standardmäßig (`src/kext/common/trial.cpp`; `rdna4-accel`, `rdna4-nativews`). Shader kommen als Apples
AIR an und werden von einem Hilfsprogramm nach gfx1201 übersetzt (`src/gpubundle/helpers/air2amdgpu/air2amdgpu.cpp`, LLVM).

- Der Desktop: WindowServer composited auf der Karte, ausgegeben von der Display-Engine der Karte. Das Anmeldefenster, das
  Dock, Liquid Glass mit seinem unscharfen Glas, die Fenster der Apps, die animierten Hintergrundbilder.
- Compute (auch indirekte Dispatches) und Blits; Draws in jeder Form (indiziert, instanziert, indirekt, Primitive
  Restart), Vertex-Deskriptoren (auch mit dynamischen Strides), bis zu acht Farb-Attachments, Blending (auch
  Dual-Source-Blending), Tiefen- und Stencil-Tests, 2x-, 4x- und 8x-Multisampling, sRGB, Texturen mit Mip-Levels,
  Textur-Views und -Arrays, 3D-Texturen, IOSurfaces.
- **Raytracing**: Beschleunigungsstrukturen (Dreiecke, Bounding Boxes, Kurven und Instanzen), Ray Queries und Intersection
  Functions in Shadern, auf den Ray Accelerators der Karte — die per Raytracing berechneten Schatten von MetalQuake.
- 3D-Spiele: MetalQuake in HDR auf einem 4K-Bildschirm mit etwa 160 Bildern pro Sekunde.
- Mesh- und Object-Shader, Tessellation, Funktionszeiger, dynamische Bibliotheken, Binary Archives, Indirect Command
  Buffer (von der CPU oder einem Shader kodiert), Occlusion Queries, Raster Order Groups, Placement Heaps, 8x MSAA,
  BC-komprimierte Texturen und GPU-Zeitstempel.
- WebGL in Safari und Chrome (der sandboxed GPU-Prozess von Safari darf das Bundle laden, dank `rdna4-webkitgpu`, standardmäßig
  aktiv).
- `tools/metal/m1/mtlprobe.m` prüft das (`mtlprobe all`).

**Apples paravirtuelle GPU** (der Standard vor 0.4.0; jetzt `rdna4-accel=0 rdna4-pvgpu=1`) bleibt als Alternative erhalten:
macOS liefert einen Metal-Treiber für die paravirtuelle GPU seiner virtuellen Maschinen mit (`AppleParavirtGPU`), und mit `make PVGPU=1`
spielt der Kext deren Host auf der Karte (`src/kext/pvgpu/pvgpu.cpp`) und führt Apples Command-Stream auf der RX 9070 aus. Sie hat kein Raytracing,
keine Metal-Heaps, Argument-Buffer oder Indirect Command Buffer und gibt Shadern höchstens 16 Texturen pro Stufe, sodass
manche Apps (Chromes WebGL über Dawn) darauf nicht laufen.

### OpenGL

OpenGL 4.1 läuft unter macOS auf Metal (`AppleMetalOpenGLRenderer`) und damit über das Metal-Device des Treibers auf der Karte
(`rdna4-accelgl`, standardmäßig aktiv), sodass OpenGL-Programme unverändert auf der Karte zeichnen: kitty, Mixxx, Sublime Text. Nur
mit dem Renderer von Tahoe 26.6.2 (der Kext patcht ihn beim Laden).

### Vulkan

- **Über MoltenVK** auf Metal: Vulkan-Apps und -Spiele laufen wie auf jedem Mac. Das eigene Metal-Device des Treibers
  hat Metal-Argument-Buffer, daher läuft MoltenVK unverändert darauf; auf Apples paravirtuellem Treiber (dem sie fehlen)
  schaltet `src/gpubundle/vulkan/moltenvk/install.sh` (einmal pro Benutzer) sie ab.
- **RADV**, der Vulkan-Treiber von Mesa, gebaut für macOS (`make mesa`, `src/gpubundle/vulkan/`): Vulkan auf der Karte
  ohne Metal, in Fenstern (`VK_EXT_metal_surface`), bis zu sechs Programme gleichzeitig. Programme, die den Loader von
  Khronos nutzen, finden ihn über das Manifest im Treiber-Bundle (siehe unten); `src/gpubundle/vulkan/radv-app.sh`
  erstellt aus einer gegen MoltenVK gebauten App eine Kopie, die auf RADV läuft.

### Video

Die Video-Engine der Karte (VCN 5.0) und ihr JPEG-Decoder, über Vulkan Video von RADV:

- **Dekodierung für das macOS-eigene Video** (VideoToolbox: QuickTime Player, Safari, Vorschauen in Fotos): H.264, HEVC (Main, Main
  10, HEIC-Bilder), VP9 (8 und 10 Bit) und AV1 (8 und 10 Bit), bis 4K, sowie Motion JPEG.
- **Kodierung** über die eigenen Hardware-Encoder von VideoToolbox („Apple H.264 (HW)“, „Apple HEVC (HW)“) und den eigenen
  AV1-Encoder des Treibers (8 Bit 4:2:0, etwa 500 fps bei 1080p), sodass AVFoundation-Exporte und Apps, die Hardware-Kodierung
  anfordern, die Karte nutzen. Bildschirmaufnahmen (die Bildschirmfoto-Leiste, QuickTime, `screencapture -v`) werden ebenfalls
  auf der Karte kodiert.
- `ffmpeg -hwaccel vulkan` dekodiert und kodiert über RADV auf der Karte.

Standardmäßig aktiv; `rdna4-vcn=0` lässt die Video-Engine aus, `rdna4-gva=0` belässt das macOS-eigene Video in Software. Details stehen in `docs/vcn-plan.md` und
`docs/jpeg-plan.md`.

### Upscaling und Spieleinstellungen

- **MetalFX** auf der Karte: sein räumlicher Upscaler als AMD FSR 1 und sein temporaler Upscaler als AMD FSR 3.1 (die MetalFX-Einstellungen
  von Quake II und MetalQuake).
- Im Tab „Tweaks“ von [RDNA4 Gadget](#rdna4-gadget): **Super Resolution** (FSR 1 für Spiele, die unterhalb der Bildschirmgröße gerendert werden, mit Render-Skalierung),
  **Anti-Lag** (Anti-Lag 2 für Vulkan-Spiele, die es eingebaut haben).

### Scheduling

Die Grafikarbeit jeder App landet in einer eigenen Hardware-Queue, die von der MES-Firmware der Karte gescheduled wird (`rdna4-mes`, standardmäßig
aktiv; `rdna4-mes=0` setzt wie früher alle Apps auf den einen Grafikring). Die Queue von WindowServer wird kurz gehalten
(`rdna4-mesdepth=1`), damit ein Frame einer App nicht hinter mehreren von WindowServer warten muss. Eine Vulkan-App (RADV) hält immer nur eine
Submission gleichzeitig auf dem Grafikring (`rdna4-n48ndepth=1`), damit der Desktop nicht hinter der Queue eines Spiels wartet; `sudo
sysctl debug.rdna4_n48nmes=1` (oder `rdna4-n48nmes`) gibt Vulkan-Apps stattdessen testweise eigene MES-Queues.
`tools/rig/gpu-timeline.py` zeichnet auf, was wann auf der Karte lief.

### Compute

`rdna4-run` und `librdna4` führen gfx1201-Kernels (so, wie clang sie baut) auf der Karte aus, aus Programmen, die als root laufen:
Buffer im VRAM, DMA-Transfers, ein 3D-Dispatch, jeder Client in einem eigenen Adressraum. SGEMM mit 10-12 TFLOPS, die
Matrix-Einheiten (WMMA) mit 99 TFLOPS in FP16. Siehe *Compute-Laufzeit* weiter unten.

### Maschinelles Lernen (MLX)

**Experimentell, seit 0.5.10.** Apples [MLX](https://github.com/ml-explore/mlx), für x86_64 mit eingeschaltetem Metal-Backend
gebaut (eine Zeile in seiner `CMakeLists.txt`), läuft auf dem Metal-Gerät des Treibers. Alle 72 Operationen, die
`test/mlx-ops.cpp` prüft, liefern die richtigen Ergebnisse, und Zufallszahlen (`mx.random`) funktionieren. Eine
4096x4096-Matrixmultiplikation läuft mit etwa 28 TFLOPS in FP32 und, auf den Matrixeinheiten der Karte, mit 124 TFLOPS in FP16.

Auch BF16 nutzt die Matrixeinheiten, und quantisierte Matrixmultiplikationen gehören zu den geprüften Operationen. Bisher wurden
nur einzelne Operationen getestet, kein vollständiges Modell wie etwa ein Sprachmodell.

### Energieverwaltung

- Die Power-Management-Firmware führt ihre Funktionen aus: Der Grafiktakt folgt der Last (3,2 GHz unter Last, etwa
  250 MHz im Leerlauf), die Display-Takte werden auf dem gehalten, was die Displays brauchen.
- Sensoren: Temperatur, Leistung, Takte und Auslastung (`rdna4-run sensors`), auch in den `PerformanceStatistics` des Accelerators unter
  den Schlüsseln, die Apples AMD-Treiber verwenden, sodass der GPU-Verlauf der Aktivitätsanzeige, AMD Power Gadget und iStat sie lesen.
- **GFXOFF**: Der Grafikblock schaltet ab, wenn er 100 ms lang untätig war (etwa 3 W weniger bei stehendem Bild;
  `rdna4-gfxoff=0` deaktiviert das), auch während MES die Queues der Apps scheduled (`sudo sysctl debug.rdna4_mesgfxoff=0` hält ihn
  dann an). Solange eine App (nicht WindowServer) arbeitet, bleibt er an: 250 ms nach einem Draw und 2 s nach einem Compute-Dispatch
  (`debug.rdna4_gfxoff_gfx_ms`, `debug.rdna4_gfxoff_ms`), und Compute-Arbeit fordert bei der Power-Management-Firmware deren
  COMPUTE-Profil an (`debug.rdna4_workload`). Der Speichertakt skaliert unter den Displays.
- **Lüftersteuerung**: die eigene Kurve der Karte oder eine benutzerdefinierte mit fünf Punkten, einschließlich Zero RPM ([RDNA4 Gadget](#rdna4-gadget)).
- Dauerhafte Einstellungen: `sudo sysctl debug.rdna4_settings="on rdna4-gfxcap=2000"` (die NVRAM-Variable `rdna4-settings`), bei
  jedem Boot übernommen, nachrangig zu einem gleichnamigen Boot-Arg, für `rdna4-pvcursor`, `rdna4-accelgl`, `rdna4-head2dp`, `rdna4-pvfast`,
  `rdna4-hotplug` und `rdna4-gfxcap`. Ein Boot, der keine zwei Minuten durchhält, schaltet sie ab.

## RDNA4 Gadget

<div align="center">

![RDNA4 Gadget: die Messwerte in der Menüleiste und die Tabs „Driver“, „Tweaks“, „Fans“ und „Gadget“](../images/gadget.gif)

</div>

Eine Menüleisten-App für die Karte und den Treiber. Der Installer legt `RDNA4Gadget.app` in /Applications ab; `make gadget` baut sie
aus `src/gadget`. Sie benötigt macOS 13 oder neuer.

- **Messwerte**: die Temperatur der Karte und auf Wunsch ihre Leistung in der Menüleiste. Ein Klick zeigt die Hotspot-Temperatur, GPU- und
  Speichertakt, die Auslastung, den Lüfter und den belegten Videospeicher, dazu Verlaufskurven von Temperatur und Leistung der letzten zwei Minuten.
- **Driver**: die installierte Version neben dem neuesten Release, mit einer Mitteilung, wenn ein neues erscheint. Der Tab installiert, aktualisiert
  und entfernt den Treiber: Der Kext kommt in die EFI, von der OpenCore gebootet hat, und die alte `config.plist` wird für den Rückweg
  aufbewahrt. Test-Builds werden nur auf Wunsch angeboten.
- **Tweaks**: Super Resolution (AMD FSR 1) mit Render-Skalierung und Schärfe, MetalFX über AMD FSR, FSR 4 für Windows-Spiele
  unter Wine, Anti-Lag und Anti-Lag 2.
- **Fans**: die eigene Lüfterkurve der Karte oder eine benutzerdefinierte mit fünf Punkten, und ob der Lüfter stillsteht, wenn die Karte kühl ist (Zero RPM).
- **Andere GPU-Plug-ins**: Die SMC-Schlüssel eines VirtualSMC-GPU-Plug-ins (`TGDD`, `TG0P`, ...) werden angezeigt, wo eines vorhanden ist.
- **Sprachen**: Die App folgt der Sprache von macOS, in denselben 18 Sprachen wie diese README.

## Installation

Ab 0.6.0 erledigt der Installer alles, auch die EFI-Partition:

1. **Lilu 1.7.1 oder neuer** muss unter `Kernel → Add` aktiv sein; stelle `csr-active-config`, `SecureBootModel` und
   das BIOS wie unter [OpenCore-Einstellungen](#opencore-einstellungen) ein: Bei den ersten beiden warnt der Installer
   nur und ändert nichts. Bewahre eine funktionierende Kopie deiner EFI auf einem USB-Stick auf.
2. Öffne `AMDRadeonRDNA4-<version>.dmg` und das Paket darin. Es ist nicht signiert, daher verweigert macOS es beim
   ersten Mal: Öffne **Systemeinstellungen → Datenschutz & Sicherheit** und klicke auf **Dennoch öffnen**. Oder im
   Terminal: `sudo installer -pkg AMDRadeonRDNA4-<version>.pkg -target /`.
3. Er findet die EFI-Partition, von der OpenCore gestartet ist, hängt sie ein, kopiert den Kext dorthin, trägt ihn in
   `config.plist` nach Lilu ein, schaltet andere Grafik-Kexts ab und setzt `boot-args`, `NVRAM → Delete` und
   `ResizeAppleGpuBars`. Die alte `config.plist` und der alte Kext bleiben in `EFI/rdna4-backups`. Geht das nicht
   sicher (kein Lilu, ein Vault, OpenCore auf zwei Partitionen), nennt er den Grund und ändert nichts.
4. Starte neu.

### Von Hand

1. Verwende **Lilu 1.7.1 oder neuer**.
2. Kopiere `AMDRadeonRDNA4.kext` (aus einem Release oder aus `Build/AMDRadeonRDNA4-<version>-RELEASE/`) nach `EFI/OC/Kexts/` und füge
   einen Eintrag unter `Kernel → Add` **nach Lilu** hinzu:

   | Schlüssel | Wert |
   |-----|-------|
   | `BundlePath` | `AMDRadeonRDNA4.kext` |
   | `ExecutablePath` | `Contents/MacOS/AMDRadeonRDNA4` |
   | `PlistPath` | `Contents/Info.plist` |
   | `Arch` | `x86_64` |
   | `Enabled` | `true` |

   Weder Code-Signierung noch eine SIP-Änderung oder Kext-Freigabe ist nötig: OpenCore injiziert ihn wie Lilu selbst in die
   Boot-Collection.
3. Deaktiviere andere GPU-Kexts (WhateverGreen), damit nichts anderes die Karte beansprucht.
4. *(Optional)* Der vollständige 2-MiB-Flash-Dump der Karte als `ATY,bin_image` unter dem PciRoot-Pfad der GPU in `DeviceProperties`.
   Ohne ihn liest der Treiber die IP Discovery aus dem VRAM und das VBIOS aus dem PCI-Expansion-ROM (`Discovery,Source` in
   ioreg zeigt, woher).
5. **Lockere SIP und AMFI**, damit macOS das Userspace-Bundle des Treibers lädt. Kext und Bundle sind ad hoc signiert, nicht
   von Apple, und das Bundle liegt in `/Library/GPUBundles` (dem einzigen Ort, von dem Metal einen Treiber von Drittanbietern lädt), daher
   sind zwei Zugeständnisse nötig — dieselben, die jeder vergleichbare Treiber braucht (auch der NVIDIA-Treiber von nullmoth):
   - **Filesystem Protections aus** in `csr-active-config` (Bit `0x2`). Ein Apple-Plattform-Binary wie WindowServer
     mappt keine Nicht-Apple-Bibliothek, solange sie aktiv sind, und erst dadurch greift `amfi_get_out_of_my_way` überhaupt;
     vom Kext aus lässt sich das nicht umgehen (unter Tahoe 26.6.2 erschöpfend getestet). Ein Hackintosh läuft ohnehin schon mit
     deaktivierter Kext-Signierung (Bit `0x1`), daher ist `csr-active-config = 03000000` das übliche Minimum (der Treiber von nullmoth verwendet das
     lockerere `0A430000`).
   - **AMFI gelockert**, damit die Ad-hoc-Signaturen akzeptiert werden, eines von beiden:
     - `amfi_get_out_of_my_way=0x1` in `boot-args` (am einfachsten, so läuft das Haupttestsystem), oder
     - [`AMFIPass.kext`](https://github.com/dortania/OpenCore-Legacy-Patcher/blob/main/payloads/Kexts/Acidanthera/AMFIPass-v1.4.1-RELEASE.zip)
       in `Kernel → Add` nach Lilu — es lässt die Library Validation von AMFI für den Rest des Systems aktiv. Auf einem macOS,
       das neuer ist, als der Build des Kexts kennt (Tahoe braucht das mit v1.4.1), füge `-amfipassbeta` zu `boot-args` hinzu.
6. Installiere den Userspace-Treiber (Metal, OpenGL, Vulkan) aus `AMDRadeonRDNA4-<version>.pkg` **desselben Release**
   wie der Kext, mit abgewähltem **Kernel extension** unter **Anpassen**, und starte dann neu. Was es installiert:
   [Metal, OpenGL und Vulkan](#metal-opengl-und-vulkan).

Bewahre beim Testen eine funktionierende Kopie deiner EFI auf einem USB-Stick auf. `rdna4-off=1` schaltet das Plugin ab und `-liluoff` alle
Lilu-Plugins; macOS läuft dann mit seinem Standard-Framebuffer.

### OpenCore-Einstellungen

**Installiere zuerst macOS**, mit deaktiviertem Kext oder mit `rdna4-off=1`. Der macOS-Installer und Recovery haben den Metal-
Treiber aus dem Paket nicht. Aktiviere danach den Kext und installiere das Paket.

| Einstellung | Wert | Warum |
|---|---|---|
| Lilu | 1.7.1 oder neuer, in `Kernel → Add` vor diesem Kext | Ältere Lilu-Versionen deaktivieren sich unter macOS 26 selbst |
| Andere GPU-Kexts | WhateverGreen, NootRX und ältere Kopien dieses Treibers deaktiviert, ihre Boot-Args entfernt | Nur ein Treiber kann die Karte beanspruchen |
| `Misc → Security → SecureBootModel` | `Disabled` | Apple Secure Boot verweigert Kexts, die Apple nicht signiert hat |
| `csr-active-config` | `03000000` oder lockerer | Bit `0x2` erlaubt WindowServer, den Metal-Treiber zu laden |
| `boot-args` | `amfi_get_out_of_my_way=0x1` (oder AMFIPass), keine alten `rdna4-*`-Optionen | Die Standardwerte brauchen keine Treiberoptionen |
| `NVRAM → Delete → 7C436110-AB2A-4BBB-A880-FE41995C9F82` | `boot-args` und `csr-active-config` eintragen | Sonst behält OpenCore den gespeicherten Wert und loggt `ignored, exists` |
| BIOS | Above 4G Decoding an, CSM aus | Die Aperturen der Karte brauchen das |
| Resizable BAR | Im BIOS an oder aus. Wenn an: `Booter → Quirks → ResizeAppleGpuBars` = `-1` (die vollen 16 GiB) unter macOS 26.5, 26.6 und 26.7.3, `10` (1 GiB) unter anderen Versionen; `0` ergibt 256 MiB | Apples PCI-Treiber begrenzt eine BAR auf 1 GiB; der Kext hebt diese Grenze unter macOS 26.5, 26.6 und 26.7.3 auf (`rdna4-rebar=0` belässt sie). Anderswo gibt es mit `-1` und aktiviertem Resizable BAR keinen Desktop. Mit der vollen BAR liegen Upload-Buffer im VRAM. 256 MiB, 1 GiB und 16 GiB sind getestet |
| USB | Eine Port-Map (unter Tahoe USBToolBox 1.2.0 oder neuer) | Ohne sie funktionieren Tastatur und Maus womöglich gar nicht |
| System-Ruhezustand | Falls USB den Rechner nicht weckt: USBWakeFixup und eine `SSDT-USBW` für den GPE deines Boards | Manche Boards wecken USB über einen GPE, den niemand beansprucht (GPE 8 auf dem Haupttestsystem) |

`tools/package/efi.sh` (auch in `Contents/Resources` des Treiber-Bundles) ist das, was der Installer ausführt. Es
findet die EFI-Partition, von der OpenCore gestartet ist, hängt sie ein, wendet die Teile dieser Tabelle zu Kext,
Boot-Args, `NVRAM → Delete` und `ResizeAppleGpuBars` darauf an und legt ein Backup an; `--efi /Volumes/EFI` nennt
stattdessen eine eingehängte. SIP und Secure Boot meldet es, ohne sie zu ändern. Behalte deine USB-Kopie trotzdem und
probiere es zuerst mit `--dry-run` aus:

```bash
sudo sh tools/package/efi.sh install --kext AMDRadeonRDNA4.kext --dry-run
```

Eine Config prüfen, ohne sie zu ändern:

```bash
sudo sh tools/package/efi.sh check
```

Zur `config.plist` und zum Kext von vor der letzten Installation zurückkehren:

```bash
sudo sh tools/package/efi.sh remove
```

### Aktualisieren von 0.3.3

0.4.0 braucht keine Boot-Args: Was 0.3 verlangt hat, ist eingebaut, und sein Desktop ist jetzt der eigene Accelerator des Treibers
(`rdna4-accel=4`), nicht Apples paravirtuelle GPU. **Entferne die Boot-Args des Treibers aus 0.3** aus `boot-args` in `config.plist`
(`NVRAM → Add → 7C436110-AB2A-4BBB-A880-FE41995C9F82`) und lass `boot-args` unter `NVRAM → Delete` für diese GUID eingetragen (oder
setze das NVRAM zurück), damit der neue Wert verwendet wird. Insbesondere:

- `rdna4-pvgpu=1`: Bleibt es drin, startet es Apples paravirtuelle GPU neben dem nativen Desktop.
- `rdna4-compute=7`, `rdna4-gfx=2`, `rdna4-vm=1`, `rdna4-vmshared=…`, `rdna4-pvgpu-disp=…`, `rdna4-pvgpu-delay=…`, `rdna4-pvfast=1`,
  `rdna4-pvgl=…`, `rdna4-accel=4`, `rdna4-nativews=…`, `rdna4-dmubload=1`, `rdna4-dcninit=1`, `rdna4-head2dp=1`,
  `rdna4-syssleep=1`: jetzt die Standardwerte.

Behalte nur Boot-Args, die bewusst einen Standardwert ändern ([Boot-Argumente](#boot-argumente)), sowie die, die nicht zum
Treiber gehören (`amfi_get_out_of_my_way=0x1`, die von Lilu). Installiere dann Kext und Paket desselben Release (Schritt 6 oben
ersetzt die komponentenweisen Installationsskripte von 0.3) und starte neu.

0.4.0 bringt außerdem das Metal-Bundle in `/Library/GPUBundles` mit, das 0.3.3 nicht hatte, daher **müssen SIP und AMFI
wie in Schritt 5 oben gelockert werden**, auch wenn 0.3.3 ohne das lief. Andernfalls erreicht der Boot den Userspace und hängt dann in einer Schleife mit
`disallowing unsupported code signature page shift` und `unable to create a validated cs_blob object`: Das ist WindowServer, der
das Bundle ablehnt, kein Absturz des Treibers.

### Metal, OpenGL und Vulkan

`AMDRadeonRDNA4-<version>.pkg` (Schritt 6 oben) liegt jedem Release bei; zum Selbstbauen: `make PVGPU=1 all metal-helper mesa
package` (der Shader-Übersetzer baut beim ersten Mal LLVM für x86_64 in `Build/llvm`, was eine Weile dauert). Im Bereich
**Anpassen** des Installers lassen sich die Boot-Logs und Vulkan abwählen. Er installiert:

| Auswahl | Was |
|--------|------|
| Kernel extension (der Kext) | der Kext und seine Einstellungen auf der EFI-Partition; abwählen, um die EFI von Hand zu machen |
| Metal-Treiber (erforderlich) | das Treiber-Bundle unten; die LaunchDaemons `org.rdna4.air2amdgpu` (der Shader-Übersetzer für WindowServer, Log `/var/log/rdna4-air2amdgpu.log`) und `org.rdna4.iop` (richtet CoreDisplay für jeden Boot ein, Log `/var/log/rdna4-iop.log`); `/usr/local/bin/rdna4-run` |
| Boot-Logs | der LaunchDaemon `org.rdna4.logd`: das Kernel-Log jedes Boots in `/var/log/rdna4` |
| Vulkan (RADV) | das Manifest von RADV in `/usr/local/share/vulkan/icd.d`, wo der Vulkan-Loader von Khronos sucht |

Es ersetzt, was die komponentenweisen Skripte von 0.3 installiert haben. Zum Entfernen:
`sudo sh /Library/GPUBundles/AMDRadeonRDNA4MTLDriver.bundle/Contents/Resources/uninstall.sh` (es schaltet zuerst den Kext auf der EFI ab).

Der Userspace-Treiber ist ein einziges Bundle, `AMDRadeonRDNA4MTLDriver.bundle`, installiert in `/Library/GPUBundles`, dem einzigen Ort,
von dem Metal einen Treiber von Drittanbietern lädt:

| In `Contents/` | Was |
|----------------|------|
| `MacOS/AMDRadeonRDNA4MTLDriver` | der Metal-Treiber; der Kext nennt ihn Metal (`MetalPluginName`) |
| `Frameworks/AMDRadeonRDNA4.framework` | `librdna4`, der Runtime-Client des Kexts, mit seinen Headern und der Kext-ABI, für die er gebaut wurde |
| `Frameworks/libvulkan_radeon.dylib` | RADV; `Resources/radeon_icd.json` ist sein Manifest für den Vulkan-Loader von Khronos |
| `Helpers/` | der Shader-Übersetzer `air2amdgpu`, `rdna4-run`, `rdna4-iop`, `rdna4-logd`, `rdna4-fan-apply` |
| `PlugIns/RDNA4VideoDecoders.bundle` | die Videodecoder, die VideoToolbox lädt |

Alles bleibt innerhalb des Bundles: Die Sandbox von WindowServer erlaubt ihm nicht, Bibliotheken aus `/Library/Frameworks` zu mappen. Metal
lädt ein Bundle aus `/Library/GPUBundles` nur bei deaktiviertem Dateisystemschutz von SIP (`csr-active-config` Bit 1). Kext
und Bundle müssen aus demselben Release stammen (0.4.0 hat das Bundle von `AMDRadeonRDNA4Metal.bundle` umbenannt).

Für die Entwicklung ersetzt `sudo src/gpubundle/install.sh <bundle>` nur das Treiber-Bundle durch eines aus einem Build.

Es sind keine Boot-Args nötig: Die Standardwerte des Treibers (`src/kext/common/trial.cpp`) sind der beschleunigte Desktop, WindowServer und Metal auf dem eigenen
Accelerator des Treibers. Für Apples paravirtuelle GPU auf der Karte stattdessen (der Desktop vor 0.4.0) setze `rdna4-accel=0 rdna4-pvgpu=1`.

## Boot-Argumente

Alle ohne führenden Bindestrich (`name=1`). Die oben beschriebenen Funktionen sind standardmäßig aktiv; diese Argumente schalten sie ab oder ändern sie (`=0` schaltet jeden
Standard ab).

| Boot-Arg | Wirkung |
|----------|--------|
| `rdna4-off=1` | Das Plugin hookt nichts und startet nichts, nicht einmal sein Log; macOS läuft mit seinem Standard-Framebuffer. |
| `rdna4-modeset=0` | Nur der Boot-Modus; keine Moduswechsel. |
| `rdna4-head2=0` | Keine Displays neben dem Boot-Display. |
| `rdna4-heads=<n>` | Wie viele Displays neben dem Boot-Display (1-3; standardmäßig eines pro Anschluss). |
| `rdna4-head2dp=0` | Keine DisplayPort-Displays neben dem Boot-Display (ein nach dem Boot angeschlossenes bekommt kein beschleunigtes Display). |
| `rdna4-hotplug=0` | Kein Hot-Plug des zweiten Displays (`1`: nur seinen Pin loggen). |
| `rdna4-syssleep=0` | macOS verweigert den System-Ruhezustand (wie bei jeder nicht unterstützten Karte). |
| `rdna4-vrr=0` | Keine variable Bildwiederholrate (FreeSync) und damit auch kein HDR (macOS braucht den Timing-Bereich, den sie mitbringt). |
| `rdna4-hdr=0` | Keine HDR-Modi. |
| `rdna4-audio=0` | Kein Audio über DisplayPort (die Audiofunktion der Karte bleibt macOS überlassen). |
| `rdna4-gfxoff=0` | Der Grafikblock wird im Leerlauf nicht abgeschaltet (GFXOFF, etwa 3 W weniger bei stehendem Bild). |
| `rdna4-hdcp=0` | Kein HDCP: Der Link zu DisplayPort-Monitoren wird nicht verschlüsselt. |
| `rdna4-nosleep=1` | Der Display-Ruhezustand tut nichts (der Bildschirm bleibt an). |
| `rdna4-rot180=1` | Den Scanout des Boot-Displays um 180 Grad gedreht auslesen (HUBP `DCSURF_SURFACE_CONFIG.ROTATION_ANGLE`) und den Hardware-Cursor entsprechend spiegeln, für ein kopfüber montiertes Panel (standardmäßig aus; `sysctl debug.rdna4_rot180=0/1` schaltet es im laufenden Betrieb um). |
| `rdna4-noedid=1` | Kein Auslesen der EDID (für einen Monitor, der sich bei DDC danebenbenimmt). |
| `rdna4-boot4k=0` | Ein HDMI-Boot-Display hinter einem passiven DP++-Adapter bleibt bei dem, was die Firmware eingeschaltet hat. |
| `rdna4-accelbare=<0,1>` | Ob WindowServer die Framebuffer des Treibers ohne Monitor angezeigt bekommt (`0`, der Standard vor Tahoe: ein später angeschlossener Monitor erscheint) oder nicht (`1`, der Standard unter Tahoe). |
| `rdna4-hpdmask=<bits>` | Hot-Plug-Pins, die als low gelten (Bit 0 HPD1), auch `sysctl debug.rdna4_hpdmask`: ein Monitor wird ab- und angesteckt, ohne sein Kabel anzufassen, um Hot-Plug zu testen. |
| `rdna4-dpdual-khz=<kHz>` | Der TMDS-Takt, den ein passiver DP++-Adapter angeblich überträgt. |
| `rdna4-accel=0` | WindowServer nicht auf dem eigenen Accelerator des Treibers (Standard 4; nach einem Boot, bei dem er nicht überlebt hat, lässt der nächste Boot ihn weg). |
| `rdna4-earlypresent=0` | Die Commits von WindowServer warten wie früher, bis seine Draws auf dem Ring sind (Standard: stattdessen warten seine Presents, sodass er in der Zwischenzeit den Frame des nächsten Displays zeichnen kann). |
| `rdna4-headvbl=0` oder `=1` | VBL-Interrupts aus den vertikalen Austastlücken der Displays auf dem eigenen Accelerator des Treibers, aus oder an (die VBL-Zeit von IOFramebuffer, nach der Display-Links ticken, folgt dann dem Display). Vor Tahoe standardmäßig an, unter Tahoe aus. |
| `rdna4-accelgl=0` | OpenGL in Software auf dem eigenen Accelerator des Treibers (Standard 1: Apples GL-on-Metal-Renderer auf dem Metal-Device des Treibers; `sysctl debug.rdna4_accelgl` schaltet es für danach gestartete Apps um). |
| `rdna4-webkitgpu=0` | Den sandboxed GPU-Prozess von Safari der System-Policy überlassen (Standard an: er darf das Treiber-Bundle laden, sodass WebGL auf der Karte läuft). |
| `rdna4-mes=0` | Die Grafikarbeit jeder App auf dem einen Grafikring, nicht auf eigenen MES-Queues (Standard 6; `rdna4-mesdepth=<n>`: wie viele Command Buffer von WindowServer seine Queue aufnimmt, Standard 1, 0 = kein Limit; `rdna4-n48ndepth=<n>`: wie viele Submissions einer Vulkan-App (RADV) der Grafikring gleichzeitig aufnimmt, Standard 1, 0 = kein Limit). |
| `rdna4-appheld=0` | Fenster-Frames von Apps (CAMetalLayer-Drawables) werden im Host-Speicher gezeichnet, nicht im VRAM (WindowServer liest sie dann über den Bus); `rdna4-nativeheld=0` hat dieselbe Wirkung. Der Kext teilt dem Metal-Treiber beides mit, sodass auch sandboxed Apps, die die Boot-Args nicht lesen können, ihnen folgen. |
| `rdna4-vcn=0`, `rdna4-gva=0` | Kein Hardware-Video (die Video-Engine und der JPEG-Decoder für Vulkan Video, standardmäßig an); macOS-eigenes Video (VideoToolbox) in Software (Standard: auf der Karte). |
| `rdna4-presentasync=1` | Die Kopien und die Skalierung der Presents auf der zweiten DMA-Engine der Karte und einer Compute-Queue, abseits des Grafikrings (`sysctl debug.rdna4_presentasync` schaltet es im laufenden Betrieb um). |
| `rdna4-gfxcap=<MHz>` | Der höchste Grafiktakt (`0`: der eigene der Karte; auch eine dauerhafte Einstellung, siehe *Energieverwaltung*). |
| `rdna4-compute=<0-7>` | Die Stufe der Compute-Initialisierung (Standard 7, mit der Laufzeit; 3: nur die Power-Management-Firmware und die Display-Takte; `0` aus). |
| `rdna4-gfx=0`, `rdna4-vm=0` | Kein Grafikring; kein eigener Adressraum pro Client (beides wird für Metal gebraucht). |
| `rdna4-pvgpu=1` | Die paravirtuelle GPU auf der Karte (Builds mit `make PVGPU=1`): Metal, OpenGL, Vulkan über MoltenVK (mit `rdna4-accel=0`). |
| `rdna4-pvgpu-disp=<0-7>` | Welche der Displays zur paravirtuellen GPU gehören (Standard 7: alle; WindowServer composited auf der Karte). |
| `rdna4-pvgpu-delay=<s>` | Die paravirtuelle GPU so viele Sekunden nach dem Start des Plugins veröffentlichen (Standard 5). |
| `rdna4-pvcursor=0` | Kein Hardware-Cursor (WindowServer zeichnet den Mauszeiger in jeden Frame). |
| `rdna4-pvgl=1` | OpenGL auf dem Device der paravirtuellen GPU (standardmäßig aus: auf dem nativen Desktop läuft OpenGL auf dem eigenen Accelerator des Treibers, `rdna4-accelgl`). |
| `rdna4-pvmac2=1` | Das paravirtuelle Device meldet Mac-GPU-Familie 2: WebGL in Safari (das von Chrome läuft noch nicht). |
| `rdna4-pvscaled=0` | Keine skalierten Modi, die größer als der Monitor sind. |
| `rdna4-pvfast=0` | Jede Größe mit der Bildwiederholrate, die 60 Hz am nächsten liegt, nicht mit ihrer höchsten. |
| `rdna4-linkup=1` | Der DisplayPort-Link des Boot-Displays wird auf den größten des Monitors (HBR3) hochtrainiert, wenn ein Modus ihn braucht, für 2560x1440 mit 200 und 240 Hz; `2`: beim Start auch ein Link, den die Firmware herabgesetzt hinterlassen hat (standardmäßig aus). |
| `rdna4-qhd2=<1-3>` | Ein zweiter 2560x1440-Monitor an DisplayPort mit mehr als 60 Hz: 1 bis 144 Hz, 2 bis 165 Hz, 3 bis zu dem, was sein Link trägt (standardmäßig aus). |
| `rdna4-dmubload=0`, `rdna4-dcninit=0`, `rdna4-coldboot=1` | Die Display-Firmware der Firmware statt der eigenen des Kexts; die Display-Engine so, wie die Firmware sie hinterlassen hat, nicht von Grund auf gestartet; ein echter Kaltstart aus einer zurückgesetzten Karte. |
| `rdna4-dispclk=<MHz>`, `rdna4-dcfclk=<MHz>`, `rdna4-uclk=<MHz>`, `rdna4-fclk=<MHz>` | Die bei der Power-Management-Firmware angeforderten Mindesttakte (`rdna4-dispclk=0`: Takte unangetastet, kein 4K). |
| `rdna4-vmshared=<0-2>`, `rdna4-hang=0` | Wo Compute-Jobs laufen (2, der Standard: Adressräume aus einem Pool, einer pro App; 1: zwei gemeinsame Kernel-Queues und acht Adressräume); Wiederherstellung nach einem hängenden Job aus. |
| `rdna4-trap=0` | Kein Trap-Handler für Shader: Ein Shader, der fremden Speicher liest oder beschreibt oder nie endet, hält den Grafik-Ring bis zu einem Neustart an. |
| `rdna4-client-policy=root` | Der Client der Compute-Laufzeit nur für root. Standardmäßig auch für den angemeldeten Benutzer und WindowServer (die Apps des nativen Metal-Device): nur in einem eigenen GPU-Adressraum (`rdna4-vm=1`) und ohne die Display-, Sensor- und Power-Aufrufe. |
| `rdna4-nativews=0`, `rdna4-nativeheld=0` | Mit der paravirtuellen GPU: Apples Metal-Plug-in für WindowServer (Standard 3: das eigene des Treibers); die Render-Targets von WindowServer nicht im VRAM gehalten. |
| `rdna4-cursor=1` | Ein Hardware-Cursor ohne die paravirtuelle GPU (über Apples Framebuffer-Treiber). |
| `rdna4-trace=1` | Jede Anfrage loggen, die Apples Framebuffer-Treiber an unseren stellt. |
| `rdna4-gputimeline=1` | Aufzeichnen, wann jede Grafik- und Vulkan-Submission lief (auch `sysctl debug.rdna4_gputimeline`; `tools/rig/gpu-timeline.py` liest es). |
| `rdna4-pcidiag=1` | Den PCI-Zustand der Karte rund um das Attach des Treibers loggen. |
| `-rdna4dbg` | Das Debug-Logging von Lilu für das Plugin (Lilu-DEBUG-Builds). |

Diagnose- und Experimentier-Optionen (`rdna4-modedump`, `rdna4-dmubping`, `rdna4-dmubhist`, `rdna4-dmubver`, `rdna4-smuping`,
`rdna4-ihdump`, `rdna4-ih`, `rdna4-pspdump`, `rdna4-dptrain`, `rdna4-wakediff`, `rdna4-clocks`, `rdna4-coldprobe`,
`rdna4-lutbypass`, `rdna4-8bpc`, `rdna4-keepbpc`, `rdna4-pm`, `rdna4-sleeptest`, `rdna4-gfx*`, `rdna4-vm-*`, `rdna4-cursor*`,
`rdna4-pvgpu-class`, `rdna4-pvgpu-match`, `rdna4-accelcensus`, `rdna4-dscboot`, `rdna4-flip`, `rdna4-vbl`,
`rdna4-faultpage`, `rdna4-sleepkeep`, `rdna4-sleepabort`, `rdna4-steptrace`, `rdna4-ndrvdelay`, `rdna4-kextpoll`, `rdna4-jpegprobe`,
`rdna4-vpanub`, `rdna4-vrambench`, `rdna4-vrrprobe`, `rdna4-nativeapps`, ...) sind dort beschrieben, wo sie in `src/` verwendet werden, und
in `docs/` ([docs/index.md](../index.md)).

## Funktionsweise

Auf einer Karte ohne macOS-Treiber steuert macOS den Framebuffer der Firmware mit Apples generischem `IONDRVFramebuffer` und
dessen Boot-NDRV, der einen einzigen Modus kennt und nichts über den Monitor weiß. Jede Anfrage, die dieser Treiber an seinen NDRV stellt, läuft
über `IONDRVFramebuffer::doDriverIO`.

1. **Hook** (`src/kext/common/plugin.cpp`): Lilu leitet `doDriverIO` um; Framebuffer auf einer Navi-48-Karte beantwortet der Kext,
   alles andere Apples Code. (Ein eigenständiger `IOFramebuffer`-Kext kann nicht laden: Sein Framework liegt in der System-
   Kernel-Collection, OpenCore injiziert in die Boot-Collection, und Tahoe sperrt `/Library/Extensions` für ad hoc signierte
   Kexts.)
2. **Device** (`src/kext/display/device.cpp`): BAR5-Register, das VBIOS, IP Discovery, die Pipe, die die Firmware eingeschaltet hat, die EDIDs
   der Monitore, die Modustabelle.
3. **Antworten** (`src/kext/display/ndrv.cpp`): Modi, Timings, Verbindungsstatus, EDID und Display-Power werden aus dem Zustand des Kexts
   beantwortet; Apples Code behält die IOFramebuffer-Seite (Modus-Caching, Konsole, Power-Management).
4. **Displays**: Moduswechsel, zusätzliche Pipes, Link-Training und Ruhezustand gehen an die Display-Engine, größtenteils über die
   Befehle des Display-Mikrocontrollers (DMUB), so wie `amdgpu` es macht (`src/kext/display/modeset.cpp`, `src/kext/display/pipe2/pipe2.cpp`,
   `src/kext/io/dp/dptrain.cpp`).
5. **Compute** (`src/kext/compute/compute.cpp`, `src/kext/compute/runtime.cpp`): Der PSP lädt die Firmware, danach kommen die SMU, die Grafik- und
   Compute-Engines, die Copy-Engines und die Seitentabellen der GPU hoch.
6. **Metal** (`make PVGPU=1`): Standardmäßig veröffentlicht der Kext seinen eigenen Accelerator (`src/kext/accel/rdna4accel.cpp`,
   `src/kext/accel/ioaccel_thunks.S`) und nennt Metal sein Metal-Treiber-Bundle, und WindowServer und Apps laufen darauf, wobei der
   Command-Stream über die Laufzeit des Kexts eingereicht wird (`src/kext/compute/n48nkext.cpp`) und Shader von
   `air2amdgpu` aus AIR übersetzt werden. Mit `rdna4-accel=0 rdna4-pvgpu=1` spielt der Kext stattdessen den Host für Apples `AppleParavirtGPU`
   (`src/kext/pvgpu/pvgpu.cpp`) und führt dessen Command-Stream auf der Karte aus. In beiden Fällen gibt die Display-Engine der Karte
   die Displays aus (`src/kext/pvgpu/pvscanout.hpp`).

Was jede Schicht ermittelt hat, wird in der Registry veröffentlicht (`AtomBIOS,*`, `Discovery,*`, `Pipe,*`, `Modes,Count`,
`VRAM,TotalMB`, ...), sichtbar mit `ioreg`.

## Compute-Laufzeit

Mit `rdna4-compute=7` veröffentlicht der Kext `RDNA4ComputeService`, und als root laufende Programme können gfx1201-Kernels so ausführen,
wie clang sie baut (`clang -target amdgcn-amd-amdhsa -mcpu=gfx1201`, dann `ld.lld -shared`):

```sh
sudo rdna4-run info                   # Stufe, Heap, der Adressraum des Clients
sudo rdna4-run selftest               # Kernels mit LDS und Barriers, jedes Ergebnis geprüft
sudo rdna4-run bench                  # Transfers, VRAM-Bandbreite, SGEMM und WMMA gegen die CPU
sudo rdna4-run sensors                # Temperatur, Leistung, Takte
sudo rdna4-run load k.hsaco my_kernel # ein Code-Objekt laden, einen Kernel beschreiben
```

Aus C, `src/gpubundle/include/librdna4.h`:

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

Kernels erhalten ihre Kernargs, bis zu 64 KiB LDS pro Workgroup und bis zu 16 KiB Scratch-Speicher pro Lane; Kernels, die
Dispatch- oder Queue-Pointer verlangen, werden beim Laden abgelehnt, mit dem Grund im Kernel-Log.

## Bauen

Mit den Submodulen klonen (`git clone --recursive` oder `git submodule update --init`; sie liegen in `lib/`).

```sh
tools/build/fetch-linux.sh      # einmalig: die Teile von Linux, aus denen der Kext gebaut wird (lib/linux, sparse)
tools/build/fetch-firmware.sh   # einmalig: AMDs Firmware für die Compute-Initialisierung (die Sätze beider Chips), nach lib/linux-firmware/amdgpu/
make                            # der Kext und die Programme (x86_64, macOS 11 und neuer)
make PVGPU=1                    # der Metal-Pfad: standardmäßig der eigene Metal-Treiber (OpenGL, Vulkan über MoltenVK), paravirtuell mit rdna4-pvgpu=1
make PVGPU=1 metal-helper       # der Shader-Übersetzer dafür
make mesa && make vkcube        # RADV und vkcube von Khronos
make metal-driver               # AMDRadeonRDNA4MTLDriver.bundle: der Metal-Treiber mit librdna4, RADV und den Hilfsprogrammen
make package                    # AMDRadeonRDNA4-<version>.pkg und .dmg: der Kext, das Bundle und seine Daemons in einem Installer
make package GADGET=0           # dasselbe ohne die Menüleisten-App, die Xcode braucht
make CONFIG=DEBUG               # unoptimiert, mit definiertem DEBUG
make test                       # Host-Tests: Parser, EDID-Fixtures, die Pläne der Display-Engines gegen die von Linux
make clean                      # was make gebaut hat (make distclean: ganz Build/)
tools/build/amdxc64.sh          # optional: Protons amdxc64.dll aus lib/wine (sparse), für FSR 4 in D3D12-Spielen unter Wine
```

Die Ergebnisse landen in `Build/AMDRadeonRDNA4-<version>-<RELEASE|DEBUG>/` (der Kext, das Treiber-Bundle und `bin/` mit den Programmen);
`make product-dir` gibt dieses Verzeichnis aus. Das `Makefile` funktioniert mit dem GNU make 3.81, das macOS mitliefert, und mit BSD make;
`AMDRadeonRDNA4.xcodeproj` ist ein Frontend dafür.

Ohne Xcode genügen dessen Command Line Tools für `make metal-driver` und `make package GADGET=0`: Dann erzeugt der Compiler, den
macOS für Apps mitbringt, die Metal-Bibliotheken des Bundles (`tools/metal/metalc.m`). So erzeugte Bibliotheken brauchen das
macOS, auf dem sie entstanden sind, oder ein neueres: Was andere installieren sollen, mit Xcode bauen.

Unter **Linux / WSL**, mit einer aus einem macOS-SDK erstellten [osxcross](https://github.com/tpoechtrager/osxcross)-Toolchain
(Apples ld64 wird für Kext-Bundles benötigt): `tools/build/build-osxcross.sh`. `make test` braucht nur clang.

## Testen in einer VM

`VMTEST=1`-Builds übernehmen zusätzlich QEMUs `vmware-svga` (keine Registerarbeit, eine Fixture-EDID, Moduswechsel ändern die Größe des
VM-Displays), für einen [OSX-KVM](https://github.com/kholia/OSX-KVM)-Gast:

```sh
tools/build/build-osxcross.sh VMTEST=1
tools/vm/vm-opencore.sh --kext "$(make -s product-dir VMTEST=1)"/AMDRadeonRDNA4.kext --lilu ~/kexts/Lilu.kext
```

`emu/` enthält ein QEMU-Modell der RX 9070 XT (ihre PCI-Identität, BARs, den Registerzustand, den der GOP hinterlässt, aktive Engines
für das, was der Kext pollt, einen GOP-Treiber in ihrem Option-ROM), sodass der Build für die echte Karte seine eigenen Codepfade in
der VM durchläuft: `tools/vm/emu-build.sh`, dann `tools/vm/emu-boot.sh`. Das QEMU-Device steht unter GPL-2.0-or-later und der GOP-Treiber unter
BSD-2-Clause-Patent; der Rest des Repositorys steht unter BSD-3-Clause.

## Dokumentation

Was jedes Verzeichnis und jede Quelldatei ist: [docs/index.md](../index.md). Die Designnotizen und Messungen zur
paravirtuellen GPU stehen in `docs/m0-pvgpu.md` und `docs/m1-stream.md`, die zum nativen Metal-Treiber in
`docs/native-metal-spike.md`.

## Leistung

Gemessen am 2026-12-27 mit 0.6.0 auf einer RX 9070 XT mit eingeschaltetem Resizable BAR, einem Ryzen 7 9700X und macOS Tahoe
26.6.2. Jeder Wert ist der Median aus drei Läufen.

**Ein Mac mit Apple M5 ist die Referenz beim Testen des Projekts** (GPU mit 8 Kernen, 16 GB, macOS 26.5.2): Die Metal-Tests in
`test/` laufen auch auf ihm, und die Ergebnisse der Karte werden mit denen von Apples eigenem Treiber verglichen. Die Tabellen
nennen seine Geschwindigkeit zum Vergleich. Das eine ist eine Desktop-Grafikkarte, das andere eine in den Prozessor eingebaute
GPU; verglichen werden also die beiden Rechner, nicht die beiden Treiber.

| Test | RX 9070 XT | Apple M5 |
|---|---|---|
| Multiplikation mit Addition in FP32 | 40 TFLOPS | 3.0 TFLOPS |
| Ein Kernel, der Puffer von 4 MiB liest und schreibt | 3230 GB/s | 299 GB/s |
| Ein Kernel, der Puffer von 256 MiB liest und schreibt | 575 GB/s | 130 GB/s |
| Kopieren von Puffern mit 4 MiB | 2220 GB/s | 300 GB/s |
| Kopieren von Puffern mit 256 MiB | 574 GB/s | 133 GB/s |
| 1000 Zeichenaufrufe | 1.11 ms | 0.25 ms |
| 10000 Zeichenaufrufe | 11.2 ms | 0.77 ms |
| Aufbau der Beschleunigungsstruktur für 131072 Dreiecke | 23 ms | 3.9 ms |
| Strahlen auf Hügel aus 131072 Dreiecken, von einer Kamera | 6700 Millionen/s | 3950 Millionen/s |
| Strahlen auf Hügel aus 131072 Dreiecken, in zufällige Richtungen | 2080 Millionen/s | 2650 Millionen/s |
| Strahlen auf 131072 verstreute Dreiecke, von einer Kamera | 878 Millionen/s | 1570 Millionen/s |
| Strahlen auf 131072 verstreute Dreiecke, in zufällige Richtungen | 514 Millionen/s | 340 Millionen/s |
| Strahlen auf 2000 Kopien eines Netzes, von einer Kamera | 1530 Millionen/s | 1960 Millionen/s |
| Strahlen auf 2000 Kopien eines Netzes, in zufällige Richtungen | 721 Millionen/s | 1040 Millionen/s |

Die Übertragungsraten zählen gelesene und geschriebene Bytes. Der M5 liegt bei Zeichenaufrufen, beim Aufbau von
Beschleunigungsstrukturen und in vier der sechs Strahlentests vorn.

| Spiele auf der Karte | Ergebnis |
|---|---|
| vkQuake (MoltenVK), `timedemo demo1`, 1920x1080 | 139.5 fps |
| vkQuake2, `timedemo` `demo1.dm2`, 5120x2880 | 247 fps |
| OpenMW RTX, Path Tracing in Vulkan, 1920x1080, berechnet in 1280x720 | 118.0 fps |

| MLX: Matrixprodukt | RX 9070 XT | Apple M5 |
|---|---|---|
| 1024x1024, FP32 | 14.1 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP32 | 25.4 TFLOPS | 2.8 TFLOPS |
| 4096x4096, FP32 | 28.0 TFLOPS | 2.8 TFLOPS |
| 1024x1024, FP16 | 29.7 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP16 | 84.9 TFLOPS | 2.9 TFLOPS |
| 4096x4096, FP16 | 124.1 TFLOPS | 3.1 TFLOPS |

Auf der Karte lief MLX 0.34.0. Auf dem M5 lief MLX 0.32.1, wie Homebrew es baut, ohne die Kernel für die neuronalen Beschleuniger
des M5; ein Build mit ihnen wurde nicht gemessen. Ist eine der Matrizen oder sind beide transponiert, läuft FP32 auf der Karte mit
14 bis 31 TFLOPS.

Die Programme sind `test/metal-bench.m`, `test/ray-bench.m` und `test/mlx-matmul.cpp`.

## Bekannte Probleme

### Monitore und Modi

- Unter Tahoe geht ein Display, das beim Boot nicht angeschlossen war, nicht an, wenn es später angesteckt wird: Dann ist ein
  Neustart mit angeschlossenem Display nötig. (`rdna4-accelbare=0` zeigt WindowServer die unbenutzten Anschlüsse wie vor Tahoe, wo das funktioniert; unter
  Tahoe nicht ausprobiert.)
- Schnelle DisplayPort-Modi ohne DSC werden nur für einen Boot-Bildschirm am ersten DisplayPort-Anschluss der Karte berechnet, bis
  3840x2160. An anderen Anschlüssen und bei breiteren Modi bleibt der Bildschirm bei einem langsameren Modus, wenn die Tabelle des
  Kexts das Timing nicht enthält. Ein Issue mit dem Namen des Monitors und den `modes:`-Zeilen des Logs genügt, damit es
  aufgenommen wird.
- Display Stream Compression (DSC, für Modi wie 3840x2160 mit 120, 144 und 240 Hz) funktioniert nur auf dem DisplayPort-Boot-Display,
  am ersten DisplayPort-Anschluss der Karte, mit der OpenCore-Konsole in der Größe des Modus selbst. Eine kleinere Konsole genügt, wenn kein anderes Display angeschlossen ist. 4K mit 240 Hz kann neben einem zweiten
  Display fehlen. DSC funktioniert nicht auf einem zweiten Display.
- Modi, die größer als die OpenCore-Konsole sind, funktionieren auf einem DisplayPort-Boot-Display nur, wenn es das einzige angeschlossene
  Display ist. Ein HDMI-Boot-Display bleibt bei der Größe der Konsole, außer bei einem 4K-Monitor hinter einem passiven DP++-Adapter. Steht
  `Resolution` in OpenCore auf `Max`, tritt beides nicht auf.
- Kein DisplayPort MST (verkettete Monitore, MST-Hubs und -Docks).
- Kein HDMI 2.1 (FRL): HDMI endet bei 600 MHz, also 3840x2160 mit 60 Hz.
- HDR läuft nur auf einem DisplayPort-Boot-Display, dessen EDID HDR10 unterstützt, und die Mastering-Daten bleiben dem Monitor überlassen.
- Kein Audio über HDMI.

### Grafik, Compute und Video

- Das Ausführen von Befehlen, die ein Shader kodiert hat, lässt die CPU auf die Karte warten, einmal pro Ausführung. Ein
  tessellierter Draw tut das ebenfalls, solange die Karte noch seine Faktoren schreibt.
- Im paravirtuellen Modus (`rdna4-accel=0 rdna4-pvgpu=1`) gibt es kein Raytracing, keine Metal-Heaps, Argument-Buffer oder
  Indirect Command Buffer und höchstens 16 Texturen pro Stufe, daher läuft Chromes WebGL nicht. Der native Treiber (der Standard)
  hat all das.
- OpenGL auf der Karte braucht den Renderer von Tahoe 26.6.2; unter anderen Tahoe-Versionen läuft OpenGL in Software.
- Ein bereits laufender Frame lässt sich nicht unterbrechen: Die Karte wechselt nur zwischen Jobs von der Grafikarbeit einer App zu der einer anderen,
  daher kann ein forderndes Spiel den Desktop ruckeln lassen. Ein Draw, der nie endet, hält die Karte etwa zwei Sekunden auf,
  dann wird er beendet und seine App erfährt davon.
- Fenster von Chromium und Electron zeigen manchmal 64-Pixel-Blöcke eines älteren Bildes (Issue #114).
- Bei Video in Browsern können Frames ausfallen, beobachtet mit einem einzelnen Display (Issue #112); `rdna4-headvbl=1` half dem Melder.
- Ein VP9- oder AV1-Stream, der seine Größe zwischen Keyframes ändert (Referenzskalierung), wird nicht dekodiert, ebenso wenig
  Super-Resolution bei AV1. Einem Größenwechsel an einem Keyframe wird gefolgt.
- HDCP: Geschützte Inhalte (Käufe und Leihen in der Apple TV App, DRM-Streams in Safari) werden nicht abgespielt. Der Link zu
  einem DisplayPort-Monitor wird mit HDCP 2.2 oder 1.4 verschlüsselt, wenn der Monitor es unterstützt (`rdna4-hdcp=0` schaltet das
  ab; [docs/hdcp-plan.md](../hdcp-plan.md)); über HDMI gibt es kein HDCP. FairPlay würde die eigene Video-Dekodierung des Treibers
  ohnehin kaum akzeptieren (Issue #109).

### Rechner und Karten

- Die Karte muss das primäre Display der Firmware ansteuern. Ist eine andere GPU primär (zum Beispiel eine Intel-iGPU), starten
  Compute und Metal des Treibers nicht.
- Der Speichertakt bleibt auf seiner höchsten Stufe, was im Leerlauf Strom kostet, solange ein anderes Display als das
  Boot-Display mit 4K läuft, solange der Modus des Boot-Displays über 600 MHz liegt (4K mit 144 Hz), und in Modi, deren vertikale
  Austastlücke kürzer als 600 µs ist (die meisten hohen Bildwiederholraten und viele 60-Hz-Modi mit Reduced Blanking). Während die
  Bildschirme schlafen, wird er freigegeben.
- Die Navi-44-Karten (RX 9060 XT, RX 9060) liefen bisher nur auf Rechnern von Nutzern. Auf einem davon bleibt WindowServer stehen, während es
  die Displays einrichtet (Issue #42).
- Auf einer RX 9070 GRE unter Sequoia 15.8.3 beendet sich Weather.app beim Öffnen (Issue #108).
- Per Passthrough an eine VM durchgereicht (Proxmox, VFIO), kann die Karte den Host einfrieren, wenn macOS heruntergefahren oder neu gestartet wurde und die VM
  wieder startet (Issue #130).
- Auf einer RX 9070 XT (Tahoe 26.7.5) startet Metal mit eingeschaltetem Resizable BAR nicht, und mit ausgeschaltetem
  flackert ein 4K-Bildschirm. Die Ursache ist noch nicht bekannt (Issue #201).

## Lizenz

AMDRadeonRDNA4 wird unter der [BSD 3-Clause License](../../LICENSE) veröffentlicht, Copyright (c) 2026 Sunneva N. Mariu. Ein Release enthält
außerdem Komponenten unter eigenen Lizenzen, darunter die Firmware von AMD: [docs/licenses.md](../licenses.md) führt sie auf. Das
QEMU-Device in `emu/` steht unter GPL-2.0-or-later und sein GOP-Treiber unter BSD-2-Clause-Patent; keines von beiden ist in einem Release enthalten.
