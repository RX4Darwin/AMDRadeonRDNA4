<div align="center">

[English](../../README.md) | [Français](README.fr.md) | [Español](README.es.md) | [Português](README.pt-BR.md) | [Deutsch](README.de.md) | [Dansk](README.da.md) | [Svenska](README.sv.md) | [Íslenska](README.is.md) | [Polski](README.pl.md) | [Türkçe](README.tr.md) | [العربية](README.ar.md) | [فارسی](README.fa.md) | [हिन्दी](README.hi.md) | [Русский](README.ru.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [조선말](README.ko-KP.md)

# AMDRadeonRDNA4

Nativ skærm- og grafikdriver til RDNA 4 på macOS

Understøttede kort:

Radeon RX 9060 | Radeon RX 9060 XT | Radeon RX 9070 | Radeon RX 9070 XT | Radeon RX 9070 GRE | Radeon AI PRO R9700

[![CI](https://img.shields.io/github/actions/workflow/status/RX4Darwin/AMDRadeonRDNA4/ci.yml?branch=next&label=CI)](https://github.com/RX4Darwin/AMDRadeonRDNA4/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/RX4Darwin/AMDRadeonRDNA4?color=yellow)](../../LICENSE)
[![Arch](https://img.shields.io/badge/arch-x86__64-blue)](#understøttede-kort)
[![GPU](https://img.shields.io/badge/GPU-AMD%20Radeon%20RDNA4-red?logo=amd&logoColor=white)](#understøttede-kort)
[![OS](https://img.shields.io/badge/OS-macOS-grey?logo=apple&logoColor=white)](#macos-versioner)
[![Issues](https://img.shields.io/github/issues/RX4Darwin/AMDRadeonRDNA4?color=yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/issues)
[![PRs](https://img.shields.io/badge/PRs-welcome-yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/pulls)
[![Release](https://img.shields.io/github/v/release/RX4Darwin/AMDRadeonRDNA4?color=orange)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases/latest)
[![Contributors](https://img.shields.io/github/contributors/RX4Darwin/AMDRadeonRDNA4?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/graphs/contributors)
[![Downloads](https://img.shields.io/github/downloads/RX4Darwin/AMDRadeonRDNA4/total?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases)
[![Stars](https://img.shields.io/github/stars/RX4Darwin/AMDRadeonRDNA4?style=flat)](https://github.com/RX4Darwin/AMDRadeonRDNA4/stargazers)

![Om denne Mac: AMD Radeon RX 9070 XT 16 GB på macOS Tahoe 26.6.2](../images/about-this-mac.webp)

</div>

> Dette er en oversættelse. Den engelske [README](../../README.md) er den gældende.

En macOS-driver til AMD Radeon-grafikkort med **RDNA 4** (Navi 48: RX 9070 XT, RX 9070, RX 9070 GRE, Radeon AI PRO R9700;
Navi 44: RX 9060 XT, RX 9060) på x86_64-Hackintosh. Den er et **Lilu-plugin**, injiceres af OpenCore og bygges mod
MacKernelSDK; den kan krydskompileres på Apple Silicon og på Linux/WSL.

macOS har ingen driver til RDNA 3 eller RDNA 4: Apples AMD-understøttelse slutter ved RDNA 2, og en RDNA 2-driver kan ikke
spoofes over på Navi 48 (dens command streams hører til en anden arkitektur). AMDRadeonRDNA4 styrer selv kortet:

- **Skærme**: op til fire, på DisplayPort og HDMI, med skærmens tilstande, skift af skærmtilstand, hot-plug,
  skærmdvale og systemdvale. Skærmcontrolleren (DCN 4.01) programmeres af kexten efter forbillede af display core i
  `amdgpu`.
- **Metal, OpenGL og Vulkan** til skrivebordet og apps: driveren har sin egen Metal-driver til kortet, på sin egen
  accelerator, så WindowServer laver compositing på kortet, og Metal-, OpenGL- og Vulkan-apps (via MoltenVK) tegner på
  det — som standard, uden virtuel GPU (byg med `make PVGPU=1`). macOS' paravirtuelle GPU-driver er bevaret som
  alternativ (`rdna4-accel=0 rdna4-pvgpu=1`).
- **Compute**: GFX12's command processor, dens ringe, hukommelsesstyringen og en compute-runtime til gfx1201-kernels,
  skrevet fra bunden.

Versionerne, og hvad hver af dem ændrede, står i [CHANGELOG.md](../../CHANGELOG.md); branches, versionsnumre og releases i
[CONTRIBUTING.md](../../CONTRIBUTING.md). Indtil oktober 2026 hed driveren RDNA4FB, og ældre logfiler bærer stadig det
navn.

## Understøttede kort

| Kort | Chip | PCI-ID (revision) | Status |
|---|---|---|---|
| <sub>Radeon RX 9070 XT</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC0`)</sub> | <sub>**Understøttet.** Kortet, som alt udvikles og testes på.</sub> |
| <sub>Radeon RX 9070</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC3`)</sub> | <sub>**Understøttet, kørt af brugere.** Skrivebordet på driverens egen accelerator med Metal og OpenGL: Sequoia 15.8.2 med tre 4K-skærme (en bidragyder, PRs 45, 61, 119, 125), Tahoe 26.7.3 med to DisplayPort-skærme og en 5K-skærm ved 240 Hz (issues #106, #124).</sub> |
| <sub>Radeon RX 9070 GRE</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC2`)</sub> | <sub>**Understøttet, kørt af brugere.** På et kort med revision `0xC2` under Tahoe 26.7.2 laver skrivebordet compositing på kortet med Metal fra 0.4.0 (issue #10); under Sequoia 15.8.3 kører det accelererede skrivebord på 0.5.4, hvor Weather.app afbryder under kompileringen af en Metal Performance Shaders-kernel (issue #108, åben). Kortets 48 compute units rapporteres.</sub> |
| <sub>Radeon AI PRO R9700</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7551`</sub> | <sub>**Understøttet, kørt af en bidragyder.** Videregivet via passthrough til Sequoia 15.8.1 i en Proxmox-VM: skrivebordet på driverens egen accelerator ved 3440x1440, Metal-spil, skift af skærmtilstand og boot-skærmen ved dens egen opdateringsfrekvens (PRs 46-49, 55, 56). Fastholdelsen af hukommelsesclocken ved korte vertikale blankingintervaller og GFXOFF-beskyttelsen til VM'er ligger i PR 54 (åben). Endnu ikke kørt direkte på hardwaren uden VM.</sub> |
| <sub>Radeon RX 9060 XT</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590` (`0xC0`)</sub> | <sub>**Eksperimentel: kun kørt af brugere.** På et RX 9060 XT 8 GB (Tahoe 26.6.2, to HDMI-skærme, issue #34) kører hele initialiseringen, og WindowServer laver compositing på kortet: Liquid Glass, Metal, HDMI ved 144 og 240 Hz. På et RX 9060 XT 16 GB i en maskine med en Intel-iGPU (Tahoe 26.7.2, issue #42) gennemføres initialiseringen, men WindowServer afbryder, mens den sætter skærmene op (åben). En anden brugers RX 9060 XT driver en MSI MP243X ved 75 og 100 Hz over DisplayPort (Tahoe 26.7.4, issue #127). Et andet RX 9060 XT 16 GB kører accelereret med 0.5.11 (issue #162). Kexten har kortets eget firmwaresæt med (PSP 14.0.2, SMU 14.0.2, SDMA 7.0.0, GC 12.0.0), valgt ud fra den GC-version, kortet rapporterer. Målt på et RX 9060 XT 16 GB under Linux: de samme registerbaser og samme `GB_ADDR_CONFIG` som på RX 9070 XT, 2 shader engines og 32 compute units, skærmstierne i kortets VBIOS (to DisplayPort, én HDMI) parset af host-testene, og kextens trekant- og farvetrekant-streams tegner korrekt; kexten kører også gennem alle initialiseringstrin i emulatoren med det korts VBIOS og firmware (PR 17). Her er den ikke blevet kørt på et Navi 44-kort.</sub> |
| <sub>Radeon RX 9060</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590`</sub> | <sub>Som RX 9060 XT, utestet; det navngives og tælles indtil videre som et RX 9060 XT (32 compute units).</sub> |

Alt, hvad der adskiller kortene (VRAM-størrelse, shader engines, skærmstier, compute-puljens placering), læses fra
kortet og antages ikke (`src/kext/amdgpu/sku.hpp` indeholder kun navnene og antallet af compute units). Én kext indeholder firmwaren til
begge chips, når begge sæt ligger i `lib/linux-firmware/amdgpu/` (`tools/build/fetch-firmware.sh` henter begge); et kort, hvis sæt
buildet mangler, stopper på firmwaretrinnet med en meddelelse, der siger det.

På et RX 9060 XT under Linux frøs maskinen ved `ODM_MEM_PWR_CTRL2`, da display-enginens registre blev læst ét efter ét
(`tools/linux/linux-capture.sh`); kexten læser aldrig det register, og `docs/emu-linux.md` har detaljerne.

## macOS-versioner

| macOS | Status |
|---|---|
| <sub>macOS 27 (x86_64-kerne, f.eks. Liberator)</sub> | <sub>**Endnu ikke kørt**. Kexten accepterer Darwin 26; Lilu selv har brug for `-lilubetaall` der, indtil en Lilu-release understøtter det.</sub> |
| <sub>**Tahoe 26.6.2**</sub> | <sub>**Testet**: det primære testsystem. Alt under *Funktioner* kører her, også Metal, OpenGL og Vulkan.</sub> |
| <sub>Tahoe 26.7.2 - 26.7.5</sub> | <sub>**Rapporteret af brugere**: skrivebordet på driverens accelerator på RX 9070 XT-kort (26.7.3, issues #23 og #40 og en bidragyders PRs), et RX 9070 (26.7.3, issues #106 og #124), et RX 9070 GRE (26.7.2, issue #10); et RX 9060 XT's skærme (26.7.4, issue #127) og initialisering (26.7.2, issue #42). Ikke kørt her.</sub> |
| <sub>Tahoe 26.0 - 26.6.1, 26.8 og senere</sub> | <sub>**Skal testes.** Skærmene og compute bør køre som på 26.6.2. OpenGL på kortet kræver rendereren fra Tahoe 26.6.2 (kexten patcher den, når den indlæses; alle andre versioner forbliver i software), og driverens IOSurface-opslag følger IOSurface-internals i 26.6.2.</sub> |
| <sub>**Sequoia 15.8.2**</sub> | <sub>**Testet** af en bidragyder (Jan Claußen) på et RX 9070: skrivebordet på driverens egen accelerator med tre 4K-skærme (to bag passive DP++-adaptere), hot-plug og OpenGL-vinduer (kitty) på driverens Metal-device; frame pacing for GL-apps (Mixxx), video-baggrundsbilledet og hardwarevideo (PR 45). Systemdvale kan ikke bruges på den maskine (`rdna4-syssleep=0`).</sub> |
| <sub>Sequoia 15.8.1, 15.8.3</sub> | <sub>**Rapporteret af brugere**: et AI PRO R9700 videregivet via passthrough til 15.8.1 i en Proxmox-VM (en bidragyder, PRs 46-49, 54-56) og et RX 9070 GRE på 15.8.3 (issue #108), begge med skrivebordet på driverens accelerator. Ikke kørt her.</sub> |
| <sub>Sequoia 15.0 - 15.7</sub> | <sub>**Skal testes.**</sub> |
| <sub>Sonoma 14, Ventura 13, Monterey 12</sub> | <sub>**Skal testes.** Kexten bygges til macOS 11 og senere, men intet af den er blevet kørt på dem.</sub> |
| <sub>**Big Sur 11.6.6 / 11.7.10**</sub> | <sub>**Testet** for skærmene (to skærme, skift af skærmtilstand, hot-plug, skærmdvale) og compute, indtil oktober 2026. Metal og driverens accelerator blev aldrig kørt på det.</sub> |

Lilu **1.7.1 eller nyere** kræves på macOS 26 (ældre Lilu slår sig selv fra der).

## Funktioner

### Skærme

- Den skærm, som firmwaren (GOP) tændte, overtages uden blink eller reset: dens EDID læses over DisplayPort AUX eller
  HDMI DDC, dens tilstande tilbydes macOS, og skærmen vises med navn i Systemindstillinger.
- **Skift af skærmtilstand** på DisplayPort og HDMI, ud fra skærmens EDID-tilstande: HDMI op til 600 MHz (HDMI 2.0, scramblet, til
  en skærm, der annoncerer SCDC), DisplayPort med linket gentrænet af kexten til tilstande over det, firmwaren trænede (2560x1440
  ved 144 Hz, 3840x2160 ved 60 Hz). Høje opdateringsfrekvenser (1920x1080 ved 120 og 144 Hz). For en boot-skærm på kortets første
  DisplayPort-stik beregner kext'en selv skærmmotorens timinger, for enhver tilstand op til 3840x2160 og en pixelclock på 1080
  MHz.
- **Flere skærme**: op til tre ved siden af boot-skærmen (`rdna4-heads`), to testet samtidig. Kexten tænder selv de
  ekstra pipes med registersekvenser genereret fra Linux' egen DCN 4.01-kode: HDMI på begge HDMI-stik,
  DisplayPort med kextens egen link training (`rdna4-head2dp=1`), HDMI-skærme bag passive DP++-adaptere.
- **Hot-plug** af den anden skærm: frakobling tager den offline i macOS, tilkobling tænder den igen, også når
  den flyttes til det andet HDMI-stik. På Tahoe skal skærmen være tilsluttet ved opstart ([Kendte problemer](#kendte-problemer)).
- **HiDPI og skalerede tilstande**, større end skærmen ("ligner 2560x1440" på en 4K-skærm), skaleret på kortet.
- **Hardwarecursor** på alle skærme, også med HiDPI (WindowServer gentegner så intet, når markøren flyttes).
- **Variabel opdateringsfrekvens (FreeSync)** på DisplayPort-skærme, der understøtter det (48-144 Hz på riggens to), ved
  skærmens højeste opdateringsfrekvenser, også med HDR slået til.
- **HDR** på en DisplayPort-boot-skærm, hvis EDID understøtter HDR10: macOS tilbyder det under Skærme, og skærmen får
  HDR-metadataene (PQ) og BT.2020 med 10 bit pr. komponent, også i HiDPI-størrelserne "ligner" (ved 60 Hz og skærmens
  højeste opdateringsfrekvens: tegnet i dobbelt størrelse og skaleret ned, skarpt). HDR i en størrelse under skærmens 4K kører på
  dens 4K-tilstand med samme opdateringsfrekvens, skaleret op (blødere).
- **Lyd over DisplayPort**: hver DisplayPort-skærm er en lydudgang, sat op ud fra dens egen EDID, via Apples egen
  GPU-lyddriver.
- **Skærmdvale og systemdvale**: skærmene går i dvale og vågner; systemet går i dvale og vågner med skrivebordet tilbage på
  alle skærme et par sekunder efter et tastetryk (kortet initialiseres igen fra bunden efter strømtabet).
- **Koldstart**: display-enginen kan startes med kextens egen skærmfirmware og tændes fra ingenting, selv efter et
  reset af kortet (`rdna4-dmubload`, `rdna4-dcninit`, `rdna4-coldboot`).

### Metal

Driveren har sin egen Metal-driver til kortet: et Metal-plug-in (`AMDRadeonRDNA4MTLDriver.bundle`), som Apples
Metal.framework indlæser, og som kører på driverens egen accelerator og command submission — Metal nativt, uden virtuel GPU.
WindowServer og apps bruger det som standard (`src/kext/common/trial.cpp`; `rdna4-accel`, `rdna4-nativews`). Shadere ankommer som Apples
AIR og oversættes til gfx1201 af et hjælpeprogram (`src/gpubundle/helpers/air2amdgpu/air2amdgpu.cpp`, LLVM).

- Skrivebordet: WindowServer laver compositing på kortet, og billedet sendes ud af kortets display engine. Login-vinduet,
  Dock, Liquid Glass med dets slørede glas, apps' vinduer, de animerede baggrundsbilleder.
- Compute (også indirekte dispatches) og blits; draws i alle former (indekseret, instanseret, indirekte, primitive
  restart), vertex descriptors (også med dynamiske strides), op til otte farve-attachments, blending (også dual-source
  blending), dybde- og stenciltest, 2x, 4x og 8x multisampling, sRGB, teksturer med mip-niveauer, teksturvisninger og
  -arrays, 3D-teksturer, IOSurfaces.
- **Ray tracing**: accelerationsstrukturer (trekanter, bounding boxes, kurver og instanser), ray queries og intersection
  functions i shadere, på kortets ray accelerators — MetalQuakes ray-tracede skygger.
- 3D-spil: MetalQuake i HDR på en 4K-skærm med omkring 160 billeder i sekundet.
- Mesh- og object-shadere, tessellation, funktionspointere, dynamiske biblioteker, binary archives, indirect command
  buffers (kodet af CPU'en eller en shader), occlusion queries, raster order groups, placement heaps, 8x MSAA,
  BC-komprimerede teksturer og GPU-tidsstempler.
- WebGL i Safari og Chrome (Safaris sandboxede GPU-proces får lov at indlæse bundlet via `rdna4-webkitgpu`, slået til som
  standard).
- `tools/metal/m1/mtlprobe.m` tjekker det (`mtlprobe all`).

**Apples paravirtuelle GPU** (standarden før 0.4.0; nu `rdna4-accel=0 rdna4-pvgpu=1`) er bevaret som alternativ:
macOS leveres med en Metal-driver til den paravirtuelle GPU i sine virtuelle maskiner (`AppleParavirtGPU`), og med `make PVGPU=1`
optræder kexten som dens host på kortet (`src/kext/pvgpu/pvgpu.cpp`) og kører Apples command stream på RX 9070. Den har ingen ray
tracing, Metal-heaps, argument buffers eller indirect command buffers og giver shadere højst 16 teksturer pr. trin, så
nogle apps (Chromes WebGL via Dawn) kører ikke på den.

### OpenGL

macOS' OpenGL 4.1 kører på Metal (`AppleMetalOpenGLRenderer`) og dermed på kortet via driverens Metal-device
(`rdna4-accelgl`, slået til som standard), så OpenGL-programmer tegner uændret på kortet: kitty, Mixxx, Sublime Text. Kun
med rendereren fra Tahoe 26.6.2 (kexten patcher den, når den indlæses).

### Vulkan

- **Via MoltenVK** på Metal: Vulkan-apps og -spil kører som på enhver Mac. Driverens egen Metal-device har Metal
  argument buffers, så MoltenVK kører uændret på den; på Apples paravirtuelle driver (som mangler dem) slår
  `src/gpubundle/vulkan/moltenvk/install.sh` (én gang pr. bruger) dem fra.
- **RADV**, Mesas Vulkan-driver, bygget til macOS (`make mesa`, `src/gpubundle/vulkan/`): Vulkan på kortet uden Metal, i
  vinduer (`VK_EXT_metal_surface`), op til seks programmer ad gangen. Programmer, der bruger Khronos' loader, finder den
  via manifestet i driver-bundlet (se nedenfor); `src/gpubundle/vulkan/radv-app.sh` laver en kopi af en app bygget mod
  MoltenVK, som kører på RADV.

### Video

Kortets videoengine (VCN 5.0) og JPEG-dekoder, via RADV's Vulkan Video:

- **Afkodning til macOS' egen video** (VideoToolbox: QuickTime Player, Safari, forhåndsvisninger i Fotos): H.264, HEVC (Main, Main
  10, HEIC-billeder), VP9 (8 og 10 bit) og AV1 (8 og 10 bit), op til 4K, samt motion JPEG.
- **Kodning** via VideoToolbox' egne hardware-encodere ("Apple H.264 (HW)", "Apple HEVC (HW)") og driverens egen
  AV1-encoder (8-bit 4:2:0, omkring 500 fps ved 1080p), så AVFoundation-eksporter og apps, der beder om hardwarekodning, bruger
  kortet. Skærmoptagelser (værktøjslinjen i Skærmbillede, QuickTime, `screencapture -v`) kodes også på kortet.
- `ffmpeg -hwaccel vulkan` afkoder og koder på kortet via RADV.

Slået til som standard; `rdna4-vcn=0` lader videoenginen være slukket, `rdna4-gva=0` holder macOS' egen video i software.
`docs/vcn-plan.md` og `docs/jpeg-plan.md` har detaljerne.

### Opskalering og spilindstillinger

- **MetalFX** på kortet: dens spatiale opskalering som AMD FSR 1 og dens temporale opskalering som AMD FSR 3.1
  (MetalFX-indstillingerne i Quake II og MetalQuake).
- I fanen Tweaks i [RDNA4 Gadget](#rdna4-gadget): **Super Resolution** (FSR 1 til spil, der tegnes under skærmens størrelse, med en renderskala),
  **Anti-Lag** (Anti-Lag 2 til Vulkan-spil, der har det indbygget).

### Scheduling

Hver apps grafikarbejde går til sin egen hardwarekø, som planlægges af kortets MES-firmware (`rdna4-mes`, slået til som
standard; `rdna4-mes=0` lægger alle apps på den ene grafikring som før). WindowServers kø holdes kort
(`rdna4-mesdepth=1`), så en apps frame ikke venter bag flere af WindowServers. En Vulkan-app (RADV) har kun én
submission ad gangen på grafikringen (`rdna4-n48ndepth=1`), så skrivebordet ikke venter bag et spils kø; `sudo
sysctl debug.rdna4_n48nmes=1` (eller `rdna4-n48nmes`) giver i stedet Vulkan-apps deres egne MES-køer, som en test.
`tools/rig/gpu-timeline.py` registrerer, hvad der kørte på kortet, og hvornår.

### Compute

`rdna4-run` og `librdna4` kører gfx1201-kernels (som clang bygger dem) på kortet fra programmer, der kører som root: buffere i
VRAM, DMA-overførsler, en 3D-dispatch, hver klient i sit eget adresserum. SGEMM med 10-12 TFLOPS, matrixenhederne (WMMA) med 99
TFLOPS i FP16. Se *Compute-runtime* nedenfor.

### Maskinlæring (MLX)

**Eksperimentelt, siden 0.5.10.** Apples [MLX](https://github.com/ml-explore/mlx), bygget til x86_64 med Metal-backenden slået til
(én linje i dens `CMakeLists.txt`), kører på driverens Metal-enhed. Alle 72 operationer, som `test/mlx-ops.cpp` kontrollerer,
giver de rigtige resultater, og tilfældige tal (`mx.random`) virker. En matrixmultiplikation på 4096x4096 kører med omkring 28
TFLOPS i FP32 og, på kortets matrixenheder, med 124 TFLOPS i FP16.

BF16 bruger også matrixenhederne, og kvantiserede matrixmultiplikationer er blandt de kontrollerede operationer. Indtil nu er
kun enkelte operationer testet, ikke en hel model som f.eks. en sprogmodel.

### Strømstyring

- Strømstyringsfirmwaren kører sine funktioner: grafikclocken følger belastningen (3,2 GHz under belastning, omkring
  250 MHz i tomgang), skærmclockene holdes på det, skærmene har brug for.
- Sensorer: temperatur, strømforbrug, clocks og aktivitet (`rdna4-run sensors`), også i acceleratorens `PerformanceStatistics`
  under de nøgler, Apples AMD-drivere bruger, så GPU-historikken i Aktivitetsovervågning, AMD Power Gadget og iStat kan læse dem.
- **GFXOFF**: grafikblokken slukkes, når den har været inaktiv i 100 ms (omkring 3 W mindre, mens skærmbilledet står stille;
  `rdna4-gfxoff=0` slår det fra), også mens MES planlægger apps' køer (`sudo sysctl debug.rdna4_mesgfxoff=0` holder den
  tændt i det tilfælde). Mens en app (ikke WindowServer) arbejder, forbliver den tændt: i 250 ms efter et draw og 2 s efter en
  compute-dispatch (`debug.rdna4_gfxoff_gfx_ms`, `debug.rdna4_gfxoff_ms`), og compute-arbejde beder strømstyringsfirmwaren om
  dens COMPUTE-profil (`debug.rdna4_workload`). Hukommelsesclocken skalerer under skærmene.
- **Blæserstyring**: kortets egen kurve eller en brugerdefineret med fem punkter, inklusive zero RPM ([RDNA4 Gadget](#rdna4-gadget)).
- Varige indstillinger: `sudo sysctl debug.rdna4_settings="on rdna4-gfxcap=2000"` (NVRAM-variablen `rdna4-settings`), som læses ved
  hver opstart med lavere prioritet end et boot-arg med samme navn, for `rdna4-pvcursor`, `rdna4-accelgl`, `rdna4-head2dp`, `rdna4-pvfast`,
  `rdna4-hotplug` og `rdna4-gfxcap`. En opstart, der ikke holder i to minutter, slår dem fra.

## RDNA4 Gadget

<div align="center">

![RDNA4 Gadget: målingerne i menulinjen og fanerne Driver, Tweaks, Fans og Gadget](../images/gadget.gif)

</div>

En menulinje-app til kortet og driveren. Installeren lægger `RDNA4Gadget.app` i /Applications; `make gadget` bygger den
fra `src/gadget`. Den kræver macOS 13 eller nyere.

- **Målinger**: kortets temperatur, og dets strømforbrug, hvis du vil have det, i menulinjen. Et klik viser hotspot-temperaturen, GPU- og
  hukommelsesclocken, belastningen, blæseren og den videohukommelse, der er i brug, med grafer over de seneste to minutters
  temperatur og strømforbrug.
- **Driver**: den installerede version ved siden af den nyeste release, med en notifikation, når en ny er ude. Fanen installerer, opdaterer
  og fjerner driveren: kexten lægges i den EFI, OpenCore bootede fra, og den gamle `config.plist` gemmes som vejen
  tilbage. Testbuilds tilbydes kun, hvis du beder om dem.
- **Tweaks**: Super Resolution (AMD FSR 1) med en renderskala og skarphed, MetalFX via AMD FSR, FSR 4 til Windows-spil
  under Wine, Anti-Lag og Anti-Lag 2.
- **Fans**: kortets egen blæserkurve eller en brugerdefineret med fem punkter, og om blæseren stopper, når kortet er køligt (zero RPM).
- **Andre GPU-plug-ins**: SMC-nøglerne fra et VirtualSMC-GPU-plug-in (`TGDD`, `TG0P`, ...) vises, hvor der er et.
- **Sprog**: appen følger sproget i macOS, på de samme 18 sprog som denne README.

## Installation

Fra 0.6.0 klarer installeren det hele, også EFI-partitionen:

1. Hav **Lilu 1.7.1 eller nyere** slået til i `Kernel → Add`, og sæt `csr-active-config`, `SecureBootModel` og BIOS
   som under [OpenCore-indstillinger](#opencore-indstillinger): installeren advarer om de to første og ændrer ingen af
   dem. Hav en kendt fungerende kopi af din EFI på en USB-nøgle.
2. Åbn `AMDRadeonRDNA4-<version>.dmg` og pakken i den. Den er ikke signeret, så første gang afviser macOS den: gå til
   **Systemindstillinger → Anonymitet & sikkerhed**, og klik på **Åbn alligevel**. Eller i Terminal: `sudo installer
   -pkg AMDRadeonRDNA4-<version>.pkg -target /`.
3. Den finder den EFI-partition, OpenCore startede fra, monterer den, kopierer kexten dertil, tilføjer den i
   `config.plist` efter Lilu, slår andre grafik-kexts fra og sætter `boot-args`, `NVRAM → Delete` og
   `ResizeAppleGpuBars`. Den gamle `config.plist` og kext bliver i `EFI/rdna4-backups`. Kan det ikke gøres sikkert
   (ingen Lilu, en vault, OpenCore på to partitioner), siger den hvorfor og ændrer intet.
4. Genstart.

### Manuelt

1. Brug **Lilu 1.7.1 eller nyere**.
2. Kopiér `AMDRadeonRDNA4.kext` (fra en release eller fra `Build/AMDRadeonRDNA4-<version>-RELEASE/`) til `EFI/OC/Kexts/` og
   tilføj en post under `Kernel → Add` **efter Lilu**:

   | Nøgle | Værdi |
   |-----|-------|
   | `BundlePath` | `AMDRadeonRDNA4.kext` |
   | `ExecutablePath` | `Contents/MacOS/AMDRadeonRDNA4` |
   | `PlistPath` | `Contents/Info.plist` |
   | `Arch` | `x86_64` |
   | `Enabled` | `true` |

   Der er hverken kodesignering, SIP-ændring eller kext-godkendelse involveret: OpenCore injicerer den i boot collection
   ligesom Lilu selv.
3. Slå andre GPU-kexts fra (WhateverGreen), så intet andet gør krav på kortet.
4. *(Valgfrit)* Kortets fulde flash-dump på 2 MiB som `ATY,bin_image` under GPU'ens PciRoot-sti i `DeviceProperties`.
   Uden den læser driveren IP discovery fra VRAM og VBIOS'et fra PCI expansion ROM'en (`Discovery,Source` i
   ioreg viser hvilken).
5. **Løsn SIP og AMFI**, så macOS indlæser driverens user space-bundle. Kexten og bundlet er ad hoc-signeret, ikke
   af Apple, og bundlet ligger i `/Library/GPUBundles` (det eneste sted, Metal indlæser en tredjepartsdriver fra), så der
   kræves to indrømmelser — de samme, som enhver sammenlignelig driver (inklusive nullmoths NVIDIA-driver) kræver:
   - **Filesystem Protections slået fra** i `csr-active-config` (bit `0x2`). En Apple-platform-binary som WindowServer
     mapper ikke et bibliotek, der ikke er fra Apple, mens de er slået til, og det er det, der overhovedet får
     `amfi_get_out_of_my_way` til at virke; det kan ikke omgås fra kexten (udtømmende testet på Tahoe 26.6.2). En
     Hackintosh kører allerede med kext-signering slået fra (bit `0x1`), så `csr-active-config = 03000000` er det
     sædvanlige minimum (nullmoths driver bruger det løsere `0A430000`).
   - **AMFI løsnet**, så ad hoc-signaturerne accepteres, med en af:
     - `amfi_get_out_of_my_way=0x1` i `boot-args` (enklest, det bruger det primære testsystem), eller
     - [`AMFIPass.kext`](https://github.com/dortania/OpenCore-Legacy-Patcher/blob/main/payloads/Kexts/Acidanthera/AMFIPass-v1.4.1-RELEASE.zip)
       i `Kernel → Add` efter Lilu — den lader AMFI's library validation være slået til for resten af systemet. På en
       macOS-version, der er nyere end den, kext-buildet kender (Tahoe kræver det med v1.4.1), tilføjes `-amfipassbeta` til `boot-args`.
6. Installér user space-driveren (Metal, OpenGL, Vulkan) fra `AMDRadeonRDNA4-<version>.pkg` fra **samme release** som
   kexten, med **Kernel extension** fravalgt under **Tilpas**, og genstart derefter. Hvad den installerer: [Metal,
   OpenGL og Vulkan](#metal-opengl-og-vulkan).

Hav en kendt fungerende kopi af din EFI på en USB-nøgle, mens du tester. `rdna4-off=1` slår plugin'et fra og `-liluoff` alle
Lilu-plugins; macOS kører så sin standard-framebuffer.

### OpenCore-indstillinger

**Installér macOS først**, med kexten slået fra eller med `rdna4-off=1`. macOS-installeren og Recovery har ikke
Metal-driveren fra pakken. Slå derefter kexten til, og installér pakken.

| Indstilling | Værdi | Hvorfor |
|---|---|---|
| Lilu | 1.7.1 eller nyere, i `Kernel → Add` før denne kext | Ældre Lilu slår sig selv fra på macOS 26 |
| Andre GPU-kexts | WhateverGreen, NootRX og ældre kopier af denne driver slået fra, deres boot-args fjernet | Kun én driver kan gøre krav på kortet |
| `Misc → Security → SecureBootModel` | `Disabled` | Apple Secure Boot afviser kexts, som Apple ikke har signeret |
| `csr-active-config` | `03000000` eller løsere | Bit `0x2` lader WindowServer indlæse Metal-driveren |
| `boot-args` | `amfi_get_out_of_my_way=0x1` (eller AMFIPass), ingen gamle `rdna4-*`-indstillinger | Standardværdierne kræver ingen driverindstillinger |
| `NVRAM → Delete → 7C436110-AB2A-4BBB-A880-FE41995C9F82` | angiv `boot-args` og `csr-active-config` | Ellers beholder OpenCore den gemte værdi og logger `ignored, exists` |
| BIOS | Above 4G Decoding slået til, CSM slået fra | Kortets aperturer kræver det |
| Resizable BAR | Til eller fra i BIOS. Når den er slået til: `Booter → Quirks → ResizeAppleGpuBars` = `-1` (de fulde 16 GiB) på macOS 26.5, 26.6 og 26.7.3, `10` (1 GiB) på andre; `0` giver 256 MiB | Apples PCI-driver begrænser en BAR til 1 GiB; kexten ophæver den grænse på macOS 26.5, 26.6 og 26.7.3 (`rdna4-rebar=0` lader den blive). Andre steder giver `-1` med Resizable BAR slået til intet skrivebord. Med den fulde BAR ligger upload-buffere i VRAM. 256 MiB, 1 GiB og 16 GiB er testet |
| USB | Et port map (på Tahoe USBToolBox 1.2.0 eller nyere) | Uden et virker tastatur og mus måske slet ikke |
| Systemdvale | Hvis USB ikke vækker maskinen: USBWakeFixup og en `SSDT-USBW` til dit bundkorts GPE | Nogle bundkort vækker USB via en GPE, som intet gør krav på (GPE 8 på det primære testsystem) |

`tools/package/efi.sh` (også i driver-bundlets `Contents/Resources`) er det, installeren kører. Det finder og monterer
den EFI-partition, OpenCore startede fra, anvender de dele af tabellen, der handler om kext, boot-args, `NVRAM →
Delete` og `ResizeAppleGpuBars`, på den og gemmer en backup; `--efi /Volumes/EFI` angiver i stedet en monteret. Det
rapporterer SIP og Secure Boot uden at ændre dem. Behold alligevel din USB-kopi, og prøv det først med `--dry-run`:

```bash
sudo sh tools/package/efi.sh install --kext AMDRadeonRDNA4.kext --dry-run
```

Tjek en config uden at ændre den:

```bash
sudo sh tools/package/efi.sh check
```

Gå tilbage til `config.plist` og kexten fra før den seneste installation:

```bash
sudo sh tools/package/efi.sh remove
```

### Opdatering fra 0.3.3

0.4.0 kræver ingen boot-args: det, 0.3 bad om, er indbygget, og skrivebordet kører nu på driverens egen accelerator
(`rdna4-accel=4`), ikke på Apples paravirtuelle GPU. **Fjern driverens boot-args fra 0.3** fra `boot-args` i `config.plist`
(`NVRAM → Add → 7C436110-AB2A-4BBB-A880-FE41995C9F82`), og behold `boot-args` angivet under `NVRAM → Delete` for den GUID (eller
nulstil NVRAM), så den nye værdi bruges. Især:

- `rdna4-pvgpu=1`: bliver den stående, starter den Apples paravirtuelle GPU ved siden af det native skrivebord.
- `rdna4-compute=7`, `rdna4-gfx=2`, `rdna4-vm=1`, `rdna4-vmshared=…`, `rdna4-pvgpu-disp=…`, `rdna4-pvgpu-delay=…`, `rdna4-pvfast=1`,
  `rdna4-pvgl=…`, `rdna4-accel=4`, `rdna4-nativews=…`, `rdna4-dmubload=1`, `rdna4-dcninit=1`, `rdna4-head2dp=1`,
  `rdna4-syssleep=1`: nu standardværdierne.

Behold kun et boot-arg, der bevidst ændrer en standardværdi ([Boot-argumenter](#boot-argumenter)), og dem, der ikke hører til
driveren (`amfi_get_out_of_my_way=0x1`, Lilus). Installér derefter kexten og pakken fra samme release (trin 6 ovenfor
erstatter 0.3's installationsscripts pr. komponent), og genstart.

0.4.0 bringer også Metal-bundlet i `/Library/GPUBundles`, som 0.3.3 ikke havde, så **SIP og AMFI skal løsnes som i trin 5
ovenfor**, selv hvis 0.3.3 kørte uden det. Uden det når opstarten user space og går derefter i løkke med
`disallowing unsupported code signature page shift` og `unable to create a validated cs_blob object`: det er WindowServer, der
afviser bundlet, ikke driveren, der crasher.

### Metal, OpenGL og Vulkan

`AMDRadeonRDNA4-<version>.pkg` (trin 6 ovenfor) følger med hver release; for selv at bygge den: `make PVGPU=1 all metal-helper mesa
package` (shader-oversætteren bygger LLVM til x86_64 i `Build/llvm` første gang, hvilket tager et stykke tid). I installerens
panel **Tilpas** kan boot-logs og Vulkan fravælges. Den installerer:

| Valg | Hvad |
|--------|------|
| Kernel extension (kexten) | kexten og dens indstillinger på EFI-partitionen; fravælg den for at klare EFI'en manuelt |
| Metal-driver (påkrævet) | driver-bundlet nedenfor; LaunchDaemons `org.rdna4.air2amdgpu` (shader-oversætteren til WindowServer, log `/var/log/rdna4-air2amdgpu.log`) og `org.rdna4.iop` (sætter CoreDisplay op ved hver opstart, log `/var/log/rdna4-iop.log`); `/usr/local/bin/rdna4-run` |
| Boot-logs | LaunchDaemon `org.rdna4.logd`: kerneloggen fra hver opstart i `/var/log/rdna4` |
| Vulkan (RADV) | RADV's manifest i `/usr/local/share/vulkan/icd.d`, hvor Khronos' Vulkan-loader leder |

Den erstatter det, 0.3's scripts pr. komponent installerede. Sådan fjernes den:
`sudo sh /Library/GPUBundles/AMDRadeonRDNA4MTLDriver.bundle/Contents/Resources/uninstall.sh` (den slår først kexten fra på EFI'en).

User space-driveren er ét bundle, `AMDRadeonRDNA4MTLDriver.bundle`, installeret i `/Library/GPUBundles`, det eneste sted,
Metal indlæser en tredjepartsdriver fra:

| I `Contents/` | Hvad |
|----------------|------|
| `MacOS/AMDRadeonRDNA4MTLDriver` | Metal-driveren; kexten oplyser den til Metal (`MetalPluginName`) |
| `Frameworks/AMDRadeonRDNA4.framework` | `librdna4`, kextens runtime-klient, med dens headers og den kext-ABI, den er bygget til |
| `Frameworks/libvulkan_radeon.dylib` | RADV; `Resources/radeon_icd.json` er dens manifest til Khronos' Vulkan-loader |
| `Helpers/` | shader-oversætteren `air2amdgpu`, `rdna4-run`, `rdna4-iop`, `rdna4-logd`, `rdna4-fan-apply` |
| `PlugIns/RDNA4VideoDecoders.bundle` | videodekoderne, som VideoToolbox indlæser |

Alt bliver inde i bundlet: WindowServers sandbox lader den ikke mappe biblioteker fra `/Library/Frameworks`. Metal indlæser
kun et bundle fra `/Library/GPUBundles`, når SIP's filsystembeskyttelse er slået fra (`csr-active-config` bit 1). Kexten
og bundlet skal komme fra samme release (0.4.0 omdøbte bundlet fra `AMDRadeonRDNA4Metal.bundle`).

Til udvikling erstatter `sudo src/gpubundle/install.sh <bundle>` kun driver-bundlet med et fra et build.

Der kræves ingen boot-args: driverens standardværdier (`src/kext/common/trial.cpp`) er det accelererede skrivebord, WindowServer og Metal på
driverens egen accelerator. Vil du i stedet bruge Apples paravirtuelle GPU på kortet (skrivebordet før 0.4.0), så sæt
`rdna4-accel=0 rdna4-pvgpu=1`.

## Boot-argumenter

Alle uden indledende bindestreg (`name=1`). Funktionerne ovenfor er slået til som standard; disse slår dem fra eller ændrer dem
(`=0` slår enhver standard fra).

| Boot-arg | Virkning |
|----------|--------|
| `rdna4-off=1` | Plugin'et hooker intet og starter intet, ikke engang sin log; macOS kører sin standard-framebuffer. |
| `rdna4-modeset=0` | Kun boot-tilstanden; intet skift af skærmtilstand. |
| `rdna4-head2=0` | Ingen skærme ved siden af boot-skærmen. |
| `rdna4-heads=<n>` | Hvor mange skærme ved siden af boot-skærmen (1-3; standard én pr. stik). |
| `rdna4-head2dp=0` | Ingen DisplayPort-skærme ved siden af boot-skærmen (en, der tilsluttes efter opstart, får ingen accelereret skærm). |
| `rdna4-hotplug=0` | Intet hot-plug af den anden skærm (`1`: log kun dens pin). |
| `rdna4-syssleep=0` | macOS nægter systemdvale (som for ethvert ikke-understøttet kort). |
| `rdna4-vrr=0` | Ingen variabel opdateringsfrekvens (FreeSync) og dermed heller ingen HDR (macOS kræver det timing-interval, den medfører). |
| `rdna4-hdr=0` | Ingen HDR-tilstande. |
| `rdna4-audio=0` | Ingen lyd over DisplayPort (kortets lydfunktion overlades til macOS). |
| `rdna4-gfxoff=0` | Grafikblokken slukkes ikke i tomgang (GFXOFF, omkring 3 W mindre, mens skærmbilledet står stille). |
| `rdna4-hdcp=0` | Ingen HDCP: linket til DisplayPort-skærme krypteres ikke. |
| `rdna4-nosleep=1` | Skærmdvale gør intet (skærmen forbliver tændt). |
| `rdna4-rot180=1` | Læs boot-skærmens scanout drejet 180 grader (HUBP `DCSURF_SURFACE_CONFIG.ROTATION_ANGLE`), og spejl hardwarecursoren med, til et panel monteret på hovedet (slået fra som standard; `sysctl debug.rdna4_rot180=0/1` skifter det live). |
| `rdna4-noedid=1` | Ingen EDID-læsning (til en skærm, der opfører sig forkert på DDC). |
| `rdna4-boot4k=0` | En HDMI-boot-skærm bag en passiv DP++-adapter bliver ved det, firmwaren tændte. |
| `rdna4-accelbare=<0,1>` | Om WindowServer får vist driverens framebuffere uden en skærm (`0`, standarden før Tahoe: en skærm, der tilsluttes senere, dukker op) eller ej (`1`, standarden på Tahoe). |
| `rdna4-hpdmask=<bits>` | Hot-plug-pins, der behandles som lave (bit 0 HPD1), også `sysctl debug.rdna4_hpdmask`: en skærm frakoblet og tilsluttet uden at røre dens kabel, for at teste hot-plug. |
| `rdna4-dpdual-khz=<kHz>` | Den TMDS-clock, en passiv DP++-adapter antages at bære. |
| `rdna4-accel=0` | WindowServer ikke på driverens egen accelerator (standard 4; efter en opstart, hvor den ikke overlevede, udelader den næste opstart den). |
| `rdna4-earlypresent=0` | WindowServers commits venter, til dens draws er på ringen, som før (standard: dens presents venter i stedet, så den kan tegne den næste skærms frame imens). |
| `rdna4-headvbl=0` eller `=1` | VBL-interrupts fra skærmenes vertikale blanking på driverens egen accelerator, slået fra eller til (IOFramebuffers VBL-tid, som display links tikker efter, følger så skærmen). Slået til som standard før Tahoe, slået fra på Tahoe. |
| `rdna4-accelgl=0` | OpenGL i software på driverens egen accelerator (standard 1: Apples GL-on-Metal-renderer på driverens Metal-device; `sysctl debug.rdna4_accelgl` skifter det for apps, der startes bagefter). |
| `rdna4-webkitgpu=0` | Overlad Safaris sandboxede GPU-proces til systemets politik (standard slået til: den får lov at indlæse driver-bundlet, så WebGL kører på kortet). |
| `rdna4-mes=0` | Hver apps grafikarbejde på den ene grafikring, ikke på egne MES-køer (standard 6; `rdna4-mesdepth=<n>`: hvor mange af WindowServers command buffers dens kø rummer, standard 1, 0 = ingen grænse; `rdna4-n48ndepth=<n>`: hvor mange af en Vulkan-apps (RADV) submissions grafikringen rummer ad gangen, standard 1, 0 = ingen grænse). |
| `rdna4-appheld=0` | Apps' vinduesframes (CAMetalLayer-drawables) tegnes i værtens hukommelse, ikke i VRAM (WindowServer læser dem så over bussen); `rdna4-nativeheld=0` har samme virkning. Kexten fortæller Metal-driveren om begge, så sandboxede apps, som ikke kan læse boot-args, også følger dem. |
| `rdna4-vcn=0`, `rdna4-gva=0` | Ingen hardwarevideo (videoenginen og JPEG-dekoderen til Vulkan Video, standard slået til); macOS' egen video (VideoToolbox) i software (standard: på kortet). |
| `rdna4-presentasync=1` | Presents' kopier og skalering på kortets anden DMA-engine og en compute-kø, væk fra grafikringen (`sysctl debug.rdna4_presentasync` skifter det live). |
| `rdna4-gfxcap=<MHz>` | Den højeste grafikclock (`0`: kortets egen; også en varig indstilling, se *Strømstyring*). |
| `rdna4-compute=<0-7>` | Trinnet for compute-initialiseringen (standard 7, med runtimen; 3: kun strømstyringsfirmwaren og skærmclockene; `0` slået fra). |
| `rdna4-gfx=0`, `rdna4-vm=0` | Ingen grafikring; intet adresserum pr. klient (begge kræves til Metal). |
| `rdna4-pvgpu=1` | Den paravirtuelle GPU på kortet (builds med `make PVGPU=1`): Metal, OpenGL, Vulkan via MoltenVK (med `rdna4-accel=0`). |
| `rdna4-pvgpu-disp=<0-7>` | Hvilke af skærmene der hører til den paravirtuelle GPU (standard 7: alle; WindowServer laver compositing på kortet). |
| `rdna4-pvgpu-delay=<s>` | Publicér den paravirtuelle GPU så mange sekunder efter, at plugin'et starter (standard 5). |
| `rdna4-pvcursor=0` | Ingen hardwarecursor (WindowServer tegner markøren ind i hver frame). |
| `rdna4-pvgl=1` | OpenGL på den paravirtuelle GPU's device (standard slået fra: på det native skrivebord kører OpenGL på driverens egen accelerator, `rdna4-accelgl`). |
| `rdna4-pvmac2=1` | Den paravirtuelle device rapporterer Mac GPU family 2: WebGL i Safari (Chromes kører endnu ikke). |
| `rdna4-pvscaled=0` | Ingen skalerede tilstande større end skærmen. |
| `rdna4-pvfast=0` | Hver størrelse ved den opdateringsfrekvens, der ligger nærmest 60 Hz, ikke ved dens hurtigste. |
| `rdna4-linkup=1` | Startskærmens DisplayPort-link trænes op til skærmens største (HBR3), når en tilstand kræver det, til 2560x1440 ved 200 og 240 Hz; `2`: også et link, som firmwaren efterlod forringet, ved opstart (som standard slået fra). |
| `rdna4-qhd2=<1-3>` | En anden 2560x1440-skærm på DisplayPort over 60 Hz: 1 op til 144 Hz, 2 op til 165 Hz, 3 op til det, dens link kan bære (som standard slået fra). |
| `rdna4-dmubload=0`, `rdna4-dcninit=0`, `rdna4-coldboot=1` | Firmwarens skærmfirmware, ikke kextens egen; display-enginen, som firmwaren efterlod den, ikke startet fra ingenting; en rigtig koldstart fra et nulstillet kort. |
| `rdna4-dispclk=<MHz>`, `rdna4-dcfclk=<MHz>`, `rdna4-uclk=<MHz>`, `rdna4-fclk=<MHz>` | De minimumsclocks, der bedes om hos strømstyringsfirmwaren (`rdna4-dispclk=0`: clocks uberørt, ingen 4K). |
| `rdna4-vmshared=<0-2>`, `rdna4-hang=0` | Hvor compute-jobs kører (2, standarden: adresserum fra en pulje, ét pr. app; 1: to delte kernel-køer og otte adresserum); gendannelse efter et hængt job slået fra. |
| `rdna4-trap=0` | Ingen trap-handler til shadere: en shader, der læser eller skriver hukommelse, den ikke har, eller aldrig slutter, stopper grafikringen indtil en genstart. |
| `rdna4-client-policy=root` | Compute-runtimens klient kun for root. Som standard også for den indloggede bruger og WindowServer (den native Metal-devices apps): kun i sit eget GPU-adresserum (`rdna4-vm=1`) og uden kaldene til skærm, sensorer og strømstyring. |
| `rdna4-nativews=0`, `rdna4-nativeheld=0` | Med den paravirtuelle GPU: Apples Metal-plug-in til WindowServer (standard 3: driverens eget); WindowServers render targets holdes ikke i VRAM. |
| `rdna4-cursor=1` | En hardwarecursor uden den paravirtuelle GPU (via Apples framebuffer-driver). |
| `rdna4-trace=1` | Log hver forespørgsel, Apples framebuffer-driver sender til vores. |
| `rdna4-gputimeline=1` | Registrér, hvornår hver grafik- og Vulkan-submission kørte (også `sysctl debug.rdna4_gputimeline`; `tools/rig/gpu-timeline.py` læser det). |
| `rdna4-pcidiag=1` | Log kortets PCI-tilstand omkring driverens attach. |
| `-rdna4dbg` | Lilus debug-logning for plugin'et (Lilu DEBUG-builds). |

Diagnostik og eksperimenter (`rdna4-modedump`, `rdna4-dmubping`, `rdna4-dmubhist`, `rdna4-dmubver`, `rdna4-smuping`,
`rdna4-ihdump`, `rdna4-ih`, `rdna4-pspdump`, `rdna4-dptrain`, `rdna4-wakediff`, `rdna4-clocks`, `rdna4-coldprobe`,
`rdna4-lutbypass`, `rdna4-8bpc`, `rdna4-keepbpc`, `rdna4-pm`, `rdna4-sleeptest`, `rdna4-gfx*`, `rdna4-vm-*`, `rdna4-cursor*`,
`rdna4-pvgpu-class`, `rdna4-pvgpu-match`, `rdna4-accelcensus`, `rdna4-dscboot`, `rdna4-flip`, `rdna4-vbl`,
`rdna4-faultpage`, `rdna4-sleepkeep`, `rdna4-sleepabort`, `rdna4-steptrace`, `rdna4-ndrvdelay`, `rdna4-kextpoll`, `rdna4-jpegprobe`,
`rdna4-vpanub`, `rdna4-vrambench`, `rdna4-vrrprobe`, `rdna4-nativeapps`, ...) er beskrevet der, hvor de bruges i `src/`, og
i `docs/` ([docs/index.md](../index.md)).

## Sådan virker det

På et kort uden macOS-driver styrer macOS firmwarens framebuffer med Apples generiske `IONDRVFramebuffer` og dens
boot-NDRV, som kender én tilstand og intet ved om skærmen. Hver forespørgsel, den driver sender til sin NDRV, går
gennem `IONDRVFramebuffer::doDriverIO`.

1. **Hook** (`src/kext/common/plugin.cpp`): Lilu omdirigerer `doDriverIO`; framebuffere på et Navi 48-kort besvares af kexten,
   alt andet af Apples kode. (En selvstændig `IOFramebuffer`-kext kan ikke indlæses: dens framework ligger i system
   kernel collection, OpenCore injicerer i boot collection, og Tahoe lukker `/Library/Extensions` for ad hoc-signerede
   kexts.)
2. **Device** (`src/kext/display/device.cpp`): BAR5-registre, VBIOS'et, IP discovery, den pipe, firmwaren tændte, skærmenes
   EDID'er, tilstandstabellen.
3. **Svar** (`src/kext/display/ndrv.cpp`): tilstande, timings, forbindelsesstatus, EDID og skærmens strømtilstand besvares ud fra kextens
   egne data; Apples kode beholder IOFramebuffer-siden (caching af tilstande, konsol, strømstyring).
4. **Skærme**: skift af skærmtilstand, ekstra pipes, link training og dvale går til display-enginen, mest via
   display-mikrocontrollerens (DMUB) kommandoer, sådan som `amdgpu` gør det (`src/kext/display/modeset.cpp`, `src/kext/display/pipe2/pipe2.cpp`,
   `src/kext/io/dp/dptrain.cpp`).
5. **Compute** (`src/kext/compute/compute.cpp`, `src/kext/compute/runtime.cpp`): PSP'en indlæser firmwaren, derefter kommer SMU'en, grafik- og
   compute-enginerne, kopi-enginerne og GPU'ens sidetabeller op.
6. **Metal** (`make PVGPU=1`): som standard publicerer kexten sin egen accelerator (`src/kext/accel/rdna4accel.cpp`,
   `src/kext/accel/ioaccel_thunks.S`) og oplyser sit Metal-driver-bundle til Metal, og WindowServer og apps kører på den, mens
   command streamen sendes gennem kextens runtime (`src/kext/compute/n48nkext.cpp`), og shadere oversættes fra AIR af
   `air2amdgpu`. Med `rdna4-accel=0 rdna4-pvgpu=1` optræder kexten i stedet som host for Apples `AppleParavirtGPU`
   (`src/kext/pvgpu/pvgpu.cpp`) og kører dens command stream på kortet. I begge tilfælde sendes skærmbilledet ud af kortets
   display engine (`src/kext/pvgpu/pvscanout.hpp`).

Det, hvert lag fandt, publiceres i registryet (`AtomBIOS,*`, `Discovery,*`, `Pipe,*`, `Modes,Count`,
`VRAM,TotalMB`, ...), synligt med `ioreg`.

## Compute-runtime

Med `rdna4-compute=7` publicerer kexten `RDNA4ComputeService`, og programmer, der kører som root, kan køre gfx1201-kernels,
som clang bygger dem (`clang -target amdgcn-amd-amdhsa -mcpu=gfx1201`, derefter `ld.lld -shared`):

```sh
sudo rdna4-run info                   # trin, heap, klientens adresserum
sudo rdna4-run selftest               # kernels med LDS og barriers, hvert resultat tjekket
sudo rdna4-run bench                  # overførsler, VRAM-båndbredde, SGEMM og WMMA mod CPU'en
sudo rdna4-run sensors                # temperatur, strømforbrug, clocks
sudo rdna4-run load k.hsaco my_kernel # indlæs et code object, beskriv en kernel
```

Fra C, `src/gpubundle/include/librdna4.h`:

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

Kernels får deres kernargs, op til 64 KiB LDS pr. work-group og op til 16 KiB scratch-hukommelse pr. lane; dem, der beder om
dispatch- eller queue-pointere, afvises ved indlæsning med årsagen i kerneloggen.

## Kompilering

Klon med submodulerne (`git clone --recursive` eller `git submodule update --init`; de ligger i `lib/`).

```sh
tools/build/fetch-linux.sh      # én gang: de dele af Linux, kexten bygges ud fra (lib/linux, sparse)
tools/build/fetch-firmware.sh   # én gang: AMD's firmware til compute-initialiseringen (begge chips' sæt), ind i lib/linux-firmware/amdgpu/
make                            # kexten og programmerne (x86_64, macOS 11 og senere)
make PVGPU=1                    # Metal-stien: driverens egen Metal-driver som standard (OpenGL, Vulkan via MoltenVK), paravirtuel med rdna4-pvgpu=1
make PVGPU=1 metal-helper       # shader-oversætteren til den
make mesa && make vkcube        # RADV og Khronos' vkcube
make metal-driver               # AMDRadeonRDNA4MTLDriver.bundle: Metal-driveren med librdna4, RADV og hjælpeprogrammerne
make package                    # AMDRadeonRDNA4-<version>.pkg og .dmg: kexten, bundlet og dets daemons i én installer
make package GADGET=0           # det samme uden menulinje-appen, som kræver Xcode
make CONFIG=DEBUG               # uoptimeret, med DEBUG defineret
make test                       # host-tests: parsere, EDID-fixtures, display-enginernes planer mod Linux'
make clean                      # det, make byggede (make distclean: hele Build/)
tools/build/amdxc64.sh          # valgfrit: Protons amdxc64.dll fra lib/wine (sparse), til FSR 4 i D3D12-spil under Wine
```

Resultaterne havner i `Build/AMDRadeonRDNA4-<version>-<RELEASE|DEBUG>/` (kexten, driver-bundlet og `bin/` med programmerne);
`make product-dir` udskriver den mappe. `Makefile` virker med den GNU make 3.81, som macOS leveres med, og med BSD make;
`AMDRadeonRDNA4.xcodeproj` er en front-end til den.

Uden Xcode er dets Command Line Tools nok til `make metal-driver` og `make package GADGET=0`: den compiler, som macOS har til
apps, laver så bundlets Metal-biblioteker (`tools/metal/metalc.m`). Biblioteker lavet på den måde kræver den macOS, de blev
lavet på, eller en nyere: byg med Xcode det, som andre skal installere.

På **Linux / WSL**, med en [osxcross](https://github.com/tpoechtrager/osxcross)-toolchain lavet ud fra et macOS SDK
(Apples ld64 kræves til kext-bundles): `tools/build/build-osxcross.sh`. `make test` kræver kun clang.

## Test i en VM

`VMTEST=1`-builds tager også QEMU's `vmware-svga` som deres eget (intet registerarbejde, en fixture-EDID, skift af skærmtilstand
ændrer VM-skærmens størrelse), til en [OSX-KVM](https://github.com/kholia/OSX-KVM)-gæst:

```sh
tools/build/build-osxcross.sh VMTEST=1
tools/vm/vm-opencore.sh --kext "$(make -s product-dir VMTEST=1)"/AMDRadeonRDNA4.kext --lilu ~/kexts/Lilu.kext
```

`emu/` indeholder en QEMU-model af RX 9070 XT (kortets PCI-identitet, BAR'er, den registertilstand, GOP'en efterlader, aktive
engines til det, kexten poller, en GOP-driver i kortets option ROM), så buildet til det rigtige kort kører sine egne kodestier i
VM'en: `tools/vm/emu-build.sh`, derefter `tools/vm/emu-boot.sh`. QEMU-devicet er GPL-2.0-or-later og GOP-driveren
BSD-2-Clause-Patent; resten af repositoriet er BSD-3-Clause.

## Dokumentation

Hvad hver mappe og kildefil er: [docs/index.md](../index.md). Designnoterne og målingerne for den paravirtuelle GPU står i
`docs/m0-pvgpu.md` og `docs/m1-stream.md`, dem for den native Metal-driver i `docs/native-metal-spike.md`.

## Ydelse

Målt 2026-12-27 med 0.6.0 på et RX 9070 XT med Resizable BAR slået til, en Ryzen 7 9700X og macOS Tahoe 26.6.2. Hvert tal er
medianen af tre kørsler.

**En Mac med Apple M5 er referencen i projektets test** (GPU med 8 kerner, 16 GB, macOS 26.5.2): Metal-testene i `test/` køres
også på den, og kortets resultater sammenlignes med dem fra Apples egen driver. Tabellerne viser dens hastighed til sammenligning.
Det ene er et grafikkort til stationære computere og det andet en GPU indbygget i processoren, så de sammenligner de to maskiner,
ikke de to drivere.

| Test | RX 9070 XT | Apple M5 |
|---|---|---|
| Multiplikation med addition i FP32 | 40 TFLOPS | 3.0 TFLOPS |
| En kerne, der læser og skriver buffere på 4 MiB | 3230 GB/s | 299 GB/s |
| En kerne, der læser og skriver buffere på 256 MiB | 575 GB/s | 130 GB/s |
| Kopiering af buffere på 4 MiB | 2220 GB/s | 300 GB/s |
| Kopiering af buffere på 256 MiB | 574 GB/s | 133 GB/s |
| 1000 tegnekald | 1.11 ms | 0.25 ms |
| 10000 tegnekald | 11.2 ms | 0.77 ms |
| Bygning af accelerationsstrukturen for 131072 trekanter | 23 ms | 3.9 ms |
| Stråler mod bakker af 131072 trekanter, fra et kamera | 6700 millioner/s | 3950 millioner/s |
| Stråler mod bakker af 131072 trekanter, i tilfældige retninger | 2080 millioner/s | 2650 millioner/s |
| Stråler mod 131072 spredte trekanter, fra et kamera | 878 millioner/s | 1570 millioner/s |
| Stråler mod 131072 spredte trekanter, i tilfældige retninger | 514 millioner/s | 340 millioner/s |
| Stråler mod 2000 kopier af et net, fra et kamera | 1530 millioner/s | 1960 millioner/s |
| Stråler mod 2000 kopier af et net, i tilfældige retninger | 721 millioner/s | 1040 millioner/s |

Overførselshastighederne tæller både læste og skrevne byte. M5 er hurtigere til tegnekald, til at bygge accelerationsstrukturer og
i fire af de seks stråletest.

| Spil på kortet | Resultat |
|---|---|
| vkQuake (MoltenVK), `timedemo demo1`, 1920x1080 | 139.5 fps |
| vkQuake2, `timedemo` `demo1.dm2`, 5120x2880 | 247 fps |
| OpenMW RTX, path tracing i Vulkan, 1920x1080, beregnet i 1280x720 | 118.0 fps |

| MLX: Matrixprodukt | RX 9070 XT | Apple M5 |
|---|---|---|
| 1024x1024, FP32 | 14.1 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP32 | 25.4 TFLOPS | 2.8 TFLOPS |
| 4096x4096, FP32 | 28.0 TFLOPS | 2.8 TFLOPS |
| 1024x1024, FP16 | 29.7 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP16 | 84.9 TFLOPS | 2.9 TFLOPS |
| 4096x4096, FP16 | 124.1 TFLOPS | 3.1 TFLOPS |

Kortet kørte MLX 0.34.0. M5 kørte MLX 0.32.1, som Homebrew bygger det, uden kernerne til M5's neurale acceleratorer; et build, der
har dem, er ikke målt. Når en eller begge matricer er transponeret, kører FP32 med 14 til 31 TFLOPS på kortet.

Programmerne er `test/metal-bench.m`, `test/ray-bench.m` og `test/mlx-matmul.cpp`.

## Kendte problemer

### Skærme og tilstande

- På Tahoe tænder en skærm, der ikke var tilsluttet ved opstart, ikke, når den tilsluttes senere: genstart med den
  tilsluttet. (`rdna4-accelbare=0` viser WindowServer de ubrugte porte som før Tahoe, hvor det virker; ikke prøvet på
  Tahoe.)
- Hurtige DisplayPort-tilstande uden DSC beregnes kun for en boot-skærm på kortets første DisplayPort-stik, op til 3840x2160. På
  andre stik, og ved bredere tilstande, bliver skærmen på en langsommere tilstand, medmindre kext'ens egen tabel har timingen. Et
  issue med skærmens navn og loggens `modes:`-linjer får den tilføjet.
- Display Stream Compression (DSC, til tilstande som 3840x2160 ved 120, 144 og 240 Hz) virker kun på DisplayPort-boot-skærmen,
  på kortets første DisplayPort-stik, med OpenCore-konsollen i tilstandens egen størrelse. En mindre konsol er nok, når skærmen er den eneste tilsluttede. 4K ved 240 Hz kan mangle
  ved siden af en anden skærm. DSC virker ikke på en anden skærm.
- Tilstande større end OpenCore-konsollen virker på en DisplayPort-boot-skærm kun, når den er den eneste tilsluttede skærm.
  En HDMI-boot-skærm forbliver ved konsollens størrelse, undtagen en 4K-skærm bag en passiv DP++-adapter. Med OpenCores
  `Resolution` sat til `Max` undgås begge dele.
- Ingen DisplayPort MST (skærme i kæde, MST-hubs og -docks).
- Ingen HDMI 2.1 (FRL): HDMI stopper ved 600 MHz, 3840x2160 ved 60 Hz.
- HDR kører kun på en DisplayPort-boot-skærm, hvis EDID understøtter HDR10, og mastering-dataene overlades til skærmen.
- Ingen lyd over HDMI.

### Grafik, compute og video

- Udførelsen af kommandoer, som en shader har kodet, får CPU'en til at vente på kortet, én gang pr. udførelse. Det gør en
  tesselleret tegning også, mens kortet stadig skriver dens faktorer.
- I den paravirtuelle tilstand (`rdna4-accel=0 rdna4-pvgpu=1`) er der ingen ray tracing, Metal-heaps, argument buffers eller
  indirect command buffers, og højst 16 teksturer pr. trin, så Chromes WebGL kører ikke. Den native driver (standarden) har alle
  disse.
- OpenGL på kortet kræver rendereren fra Tahoe 26.6.2; på andre Tahoe-versioner kører OpenGL i software.
- En frame, der allerede kører, kan ikke afbrydes: kortet skifter kun fra én apps grafikarbejde til en
  andens mellem to jobs, så et tungt spil kan få skrivebordet til at hakke. Et draw, der aldrig
  bliver færdigt, optager kortet i cirka to sekunder; så afsluttes det, og dets app får besked.
- Chromium- og Electron-vinduer viser nogle gange blokke på 64 pixels af et ældre billede (issue #114).
- Video i browsere kan tabe frames, set med en enkelt skærm (issue #112); `rdna4-headvbl=1` hjalp den, der rapporterede det.
- En VP9- eller AV1-stream, der skifter størrelse mellem keyframes (reference scaling), afkodes ikke, og det gør AV1
  super-resolution heller ikke. Et størrelsesskift ved et keyframe følges.
- HDCP: beskyttet indhold (køb og leje i Apple TV-appen, DRM-streams i Safari) afspilles ikke. Linket til en DisplayPort-skærm
  krypteres med HDCP 2.2 eller 1.4, hvis skærmen understøtter det (`rdna4-hdcp=0` slår det fra;
  [docs/hdcp-plan.md](../hdcp-plan.md)); over HDMI er der ingen HDCP. FairPlay vil næppe acceptere driverens egen videoafkodning
  alligevel (issue #109).

### Maskiner og kort

- Kortet skal drive firmwarens primære skærm. Med en anden GPU som den primære (for eksempel en Intel-iGPU) starter
  driverens compute og Metal ikke.
- Hukommelsesclocken bliver på sit øverste niveau, hvilket koster strøm i tomgang, mens en anden skærm end boot-skærmen kører i
  4K, mens boot-skærmens tilstand er over 600 MHz (4K ved 144 Hz), og i tilstande, hvis vertikale blankinginterval er kortere end
  600 µs (de fleste høje opdateringsfrekvenser og mange 60 Hz-tilstande med reduced blanking). Den slippes, mens skærmene sover.
- Navi 44-kortene (RX 9060 XT, RX 9060) har kun kørt på brugeres maskiner. På én af dem stopper WindowServer, mens den
  sætter skærmene op (issue #42).
- På et RX 9070 GRE under Sequoia 15.8.3 lukker Weather.app ned, når den åbnes (issue #108).
- Når kortet er videregivet til en VM via passthrough (Proxmox, VFIO), kan det få værten til at fryse, når macOS har lukket ned eller
  genstartet, og VM'en starter igen (issue #130).
- På ét RX 9070 XT (Tahoe 26.7.5) starter Metal ikke med Resizable BAR slået til, og en 4K-skærm flimrer, når det er
  slået fra. Årsagen er endnu ikke kendt (issue #201).

## Licens

AMDRadeonRDNA4 udgives under [BSD 3-Clause License](../../LICENSE), copyright (c) 2026 Sunneva N. Mariu. En release indeholder
også komponenter under deres egne licenser, blandt andet AMD's firmware: [docs/licenses.md](../licenses.md) opregner dem.
QEMU-devicet i `emu/` er GPL-2.0-or-later og dets GOP-driver BSD-2-Clause-Patent; ingen af dem er med i en release.
