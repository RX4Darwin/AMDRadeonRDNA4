<div align="center">

[English](../../README.md) | [Français](README.fr.md) | [Español](README.es.md) | [Português](README.pt-BR.md) | [Deutsch](README.de.md) | [Dansk](README.da.md) | [Svenska](README.sv.md) | [Íslenska](README.is.md) | [Polski](README.pl.md) | [Türkçe](README.tr.md) | [العربية](README.ar.md) | [فارسی](README.fa.md) | [हिन्दी](README.hi.md) | [Русский](README.ru.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [조선말](README.ko-KP.md)

# AMDRadeonRDNA4

Nativ skärm- och grafikdrivrutin för RDNA 4 på macOS

Kort som stöds:

Radeon RX 9060 | Radeon RX 9060 XT | Radeon RX 9070 | Radeon RX 9070 XT | Radeon RX 9070 GRE | Radeon AI PRO R9700

[![CI](https://img.shields.io/github/actions/workflow/status/RX4Darwin/AMDRadeonRDNA4/ci.yml?branch=next&label=CI)](https://github.com/RX4Darwin/AMDRadeonRDNA4/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/RX4Darwin/AMDRadeonRDNA4?color=yellow)](../../LICENSE)
[![Arch](https://img.shields.io/badge/arch-x86__64-blue)](#kort-som-stöds)
[![GPU](https://img.shields.io/badge/GPU-AMD%20Radeon%20RDNA4-red?logo=amd&logoColor=white)](#kort-som-stöds)
[![OS](https://img.shields.io/badge/OS-macOS-grey?logo=apple&logoColor=white)](#macos-versioner)
[![Issues](https://img.shields.io/github/issues/RX4Darwin/AMDRadeonRDNA4?color=yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/issues)
[![PRs](https://img.shields.io/badge/PRs-welcome-yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/pulls)
[![Release](https://img.shields.io/github/v/release/RX4Darwin/AMDRadeonRDNA4?color=orange)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases/latest)
[![Contributors](https://img.shields.io/github/contributors/RX4Darwin/AMDRadeonRDNA4?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/graphs/contributors)
[![Downloads](https://img.shields.io/github/downloads/RX4Darwin/AMDRadeonRDNA4/total?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases)
[![Stars](https://img.shields.io/github/stars/RX4Darwin/AMDRadeonRDNA4?style=flat)](https://github.com/RX4Darwin/AMDRadeonRDNA4/stargazers)

![Om den här datorn: AMD Radeon RX 9070 XT 16 GB på macOS Tahoe 26.6.2](../images/about-this-mac.webp)

</div>

> Detta är en översättning. Det är den engelska [README](../../README.md) som gäller.

En macOS-drivrutin för AMD Radeon-grafikkort med **RDNA 4** (Navi 48: RX 9070 XT, RX 9070, RX 9070 GRE, Radeon AI PRO R9700;
Navi 44: RX 9060 XT, RX 9060) på x86_64-Hackintosh. Den är ett **Lilu-plugin**, injiceras av OpenCore och byggs mot
MacKernelSDK; den kan korskompileras på Apple Silicon och på Linux/WSL.

macOS har ingen drivrutin för RDNA 3 eller RDNA 4: Apples AMD-stöd slutar vid RDNA 2, och en RDNA 2-drivrutin går inte att
spoofa över till Navi 48 (dess kommandoströmmar hör till en annan arkitektur). AMDRadeonRDNA4 styr kortet själv:

- **Skärmar**: upp till fyra, via DisplayPort och HDMI, med bildskärmens lägen, lägesbyten, hot-plug,
  skärmviloläge och systemviloläge. Skärmstyrenheten (DCN 4.01) programmeras av kexten, med `amdgpu`:s display core som
  förebild.
- **Metal, OpenGL och Vulkan** för skrivbordet och appar: drivrutinen har en egen Metal-drivrutin för kortet, på en egen
  accelerator, så att WindowServer kompositerar på kortet och Metal-, OpenGL- och Vulkan-appar (via MoltenVK) ritar på det
  — som standard, utan virtuell GPU (bygg med `make PVGPU=1`). macOS paravirtuella GPU-drivrutin finns kvar som alternativ
  (`rdna4-accel=0 rdna4-pvgpu=1`).
- **Compute**: GFX12:s kommandoprocessor, dess ringar, minneshantering och en compute-körmiljö för gfx1201-kernels,
  skrivna från grunden.

Versionerna och vad var och en ändrade finns i [CHANGELOG.md](../../CHANGELOG.md); grenar, versionsnummer och releaser i
[CONTRIBUTING.md](../../CONTRIBUTING.md). Fram till oktober 2026 hette drivrutinen RDNA4FB, och äldre loggfiler bär det
namnet.

## Kort som stöds

| Kort | Krets | PCI-ID (revision) | Status |
|---|---|---|---|
| <sub>Radeon RX 9070 XT</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC0`)</sub> | <sub>**Stöds.** Kortet som allt utvecklas och testas på.</sub> |
| <sub>Radeon RX 9070</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC3`)</sub> | <sub>**Stöds, körs av användare.** Skrivbordet på drivrutinens egen accelerator med Metal och OpenGL: Sequoia 15.8.2 med tre 4K-skärmar (en bidragsgivare, PR 45, 61, 119, 125), Tahoe 26.7.3 med två DisplayPort-skärmar och en 5K-skärm i 240 Hz (issues #106, #124).</sub> |
| <sub>Radeon RX 9070 GRE</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC2`)</sub> | <sub>**Stöds, körs av användare.** På ett kort med revision `0xC2` under Tahoe 26.7.2 kompositeras skrivbordet på kortet med Metal från och med 0.4.0 (issue #10); under Sequoia 15.8.3 körs det accelererade skrivbordet på 0.5.4, där Weather.app avbryts när den kompilerar en Metal Performance Shaders-kernel (issue #108, öppen). Kortets 48 beräkningsenheter rapporteras.</sub> |
| <sub>Radeon AI PRO R9700</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7551`</sub> | <sub>**Stöds, körs av en bidragsgivare.** Vidarebefordrat (passthrough) till Sequoia 15.8.1 i en Proxmox-VM: skrivbordet på drivrutinens egen accelerator i 3440x1440, Metal-spel, lägesbyten och boot-skärmen i sin egen uppdateringsfrekvens (PR 46-49, 55, 56). Fasthållandet av minnesklockan vid korta vertikala släckintervall och GFXOFF-skyddet för VM:ar finns i PR 54 (öppen). Ännu inte kört direkt på hårdvaran.</sub> |
| <sub>Radeon RX 9060 XT</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590` (`0xC0`)</sub> | <sub>**Experimentellt: körs bara av användare.** På ett RX 9060 XT 8 GB (Tahoe 26.6.2, två HDMI-skärmar, issue #34) går hela uppstarten igenom och WindowServer kompositerar på kortet: Liquid Glass, Metal, HDMI i 144 och 240 Hz. På ett RX 9060 XT 16 GB i en dator med Intel-iGPU (Tahoe 26.7.2, issue #42) slutförs uppstarten, men WindowServer avbryts medan den sätter upp skärmarna (öppen). En annan användares RX 9060 XT driver en MSI MP243X i 75 och 100 Hz över DisplayPort (Tahoe 26.7.4, issue #127). Ett annat RX 9060 XT 16 GB körs accelererat med 0.5.11 (issue #162). Kexten har med sig kortets egen firmwareuppsättning (PSP 14.0.2, SMU 14.0.2, SDMA 7.0.0, GC 12.0.0), vald utifrån den GC-version kortet rapporterar. Uppmätt på ett RX 9060 XT 16 GB under Linux: samma registerbaser och samma `GB_ADDR_CONFIG` som på RX 9070 XT, 2 shader engines och 32 beräkningsenheter, VBIOS:ets skärmvägar (två DisplayPort, en HDMI) tolkade av värdtesterna, och kextens triangel- och färgtriangelströmmar ritas rätt; kexten går också igenom alla uppstartssteg i emulatorn med det kortets VBIOS och firmware (PR 17). Här har den inte körts på något Navi 44-kort.</sub> |
| <sub>Radeon RX 9060</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590`</sub> | <sub>Som RX 9060 XT, otestat; det benämns och räknas tills vidare som ett RX 9060 XT (32 beräkningsenheter).</sub> |

Allt som skiljer korten åt (VRAM-storlek, shader engines, skärmvägar, compute-poolens placering) läses från kortet, det
antas inte (`src/kext/amdgpu/sku.hpp` innehåller bara namnen och antalet beräkningsenheter). En kext har med sig firmware för båda
kretsarna när båda uppsättningarna ligger i `lib/linux-firmware/amdgpu/` (`tools/build/fetch-firmware.sh` hämtar båda);
ett kort vars uppsättning saknas i bygget stannar i firmwaresteget med ett meddelande som säger just det.

På ett RX 9060 XT under Linux frös datorn vid `ODM_MEM_PWR_CTRL2` när skärmmotorns register lästes ett efter ett
(`tools/linux/linux-capture.sh`); kexten läser aldrig det registret, och `docs/emu-linux.md` har detaljerna.

## macOS-versioner

| macOS | Status |
|---|---|
| <sub>macOS 27 (x86_64-kernel, t.ex. Liberator)</sub> | <sub>**Ännu inte kört**. Kexten accepterar Darwin 26; Lilu självt behöver `-lilubetaall` där tills en Lilu-release stöder det.</sub> |
| <sub>**Tahoe 26.6.2**</sub> | <sub>**Testat**: huvudtestsystemet. Allt under *Funktioner* körs här, även Metal, OpenGL och Vulkan.</sub> |
| <sub>Tahoe 26.7.2 - 26.7.5</sub> | <sub>**Rapporterat av användare**: skrivbordet på drivrutinens accelerator på RX 9070 XT-kort (26.7.3, issues #23 och #40 samt en bidragsgivares PR), ett RX 9070 (26.7.3, issues #106 och #124), ett RX 9070 GRE (26.7.2, issue #10); ett RX 9060 XT:s skärmar (26.7.4, issue #127) och uppstart (26.7.2, issue #42). Inte kört här.</sub> |
| <sub>Tahoe 26.0 - 26.6.1, 26.8 och senare</sub> | <sub>**Behöver testas.** Skärmarna och compute bör fungera som på 26.6.2. OpenGL på kortet kräver renderaren i Tahoe 26.6.2 (kexten patchar den när den laddas; alla andra versioner stannar i mjukvara), och drivrutinens IOSurface-uppslagning följer IOSurface-internerna i 26.6.2.</sub> |
| <sub>**Sequoia 15.8.2**</sub> | <sub>**Testat** av en bidragsgivare (Jan Claußen) på ett RX 9070: skrivbordet på drivrutinens egen accelerator med tre 4K-skärmar (två bakom passiva DP++-adaptrar), hot-plug och OpenGL-fönster (kitty) på drivrutinens Metal-enhet; bildtakt för GL-appar (Mixxx), videobakgrunden och hårdvaruvideo (PR 45). Systemviloläge går inte att använda på den datorn (`rdna4-syssleep=0`).</sub> |
| <sub>Sequoia 15.8.1, 15.8.3</sub> | <sub>**Rapporterat av användare**: ett AI PRO R9700 vidarebefordrat till 15.8.1 i en Proxmox-VM (en bidragsgivare, PR 46-49, 54-56) och ett RX 9070 GRE på 15.8.3 (issue #108), båda med skrivbordet på drivrutinens accelerator. Inte kört här.</sub> |
| <sub>Sequoia 15.0 - 15.7</sub> | <sub>**Behöver testas.**</sub> |
| <sub>Sonoma 14, Ventura 13, Monterey 12</sub> | <sub>**Behöver testas.** Kexten byggs för macOS 11 och senare, men inget av den har körts på dem.</sub> |
| <sub>**Big Sur 11.6.6 / 11.7.10**</sub> | <sub>**Testat** för skärmarna (två skärmar, lägesbyten, hot-plug, skärmviloläge) och compute, fram till oktober 2026. Metal och drivrutinens accelerator kördes aldrig där.</sub> |

Lilu **1.7.1 eller senare** krävs på macOS 26 (äldre Lilu stänger av sig självt där).

## Funktioner

### Skärmar

- Skärmen som firmware (GOP) tände tas över utan blinkning eller återställning: dess EDID läses via DisplayPort AUX eller
  HDMI DDC, dess lägen erbjuds macOS, bildskärmen visas med namn i Systeminställningar.
- **Lägesbyten** via DisplayPort och HDMI, från bildskärmens EDID-lägen: HDMI upp till 600 MHz (HDMI 2.0, med scrambling, för en
  bildskärm som annonserar SCDC), DisplayPort med länken omtränad av kexten för lägen över det som firmware tränade (2560x1440 i
  144 Hz, 3840x2160 i 60 Hz). Höga uppdateringsfrekvenser (1920x1080 i 120 och 144 Hz). För en boot-skärm på kortets första
  DisplayPort-kontakt räknar kexten själv ut skärmmotorns timingar, för alla lägen upp till 3840x2160 och en pixelklocka på 1080
  MHz.
- **Flera skärmar**: upp till tre utöver boot-skärmen (`rdna4-heads`), två testade samtidigt. Kexten tänder de extra
  pipes själv, med registersekvenser genererade från Linux egen DCN 4.01-kod: HDMI på båda HDMI-kontakterna, DisplayPort
  med kextens egen länkträning (`rdna4-head2dp=1`), HDMI-bildskärmar bakom passiva DP++-adaptrar.
- **Hot-plug** av den andra skärmen: när den kopplas ur tas den offline i macOS, när den kopplas in tänds den igen, även
  när den flyttas till den andra HDMI-kontakten. På Tahoe måste skärmen vara ansluten vid uppstart
  ([Kända problem](#kända-problem)).
- **HiDPI och skalade lägen**, större än bildskärmen ("ser ut som 2560x1440" på en 4K-bildskärm), skalade på kortet.
- **Hårdvarupekare** på varje skärm, även med HiDPI (WindowServer ritar då ingenting om när pekaren flyttas).
- **Variabel uppdateringsfrekvens (FreeSync)** på DisplayPort-bildskärmar som klarar det (48-144 Hz på testriggens två),
  vid bildskärmens högsta uppdateringsfrekvenser, även med HDR påslaget.
- **HDR** på en DisplayPort-boot-skärm vars EDID anger HDR10: macOS erbjuder det under Skärmar, och bildskärmen får
  HDR-metadata (PQ) och BT.2020 med 10 bitar per komponent, även i HiDPI-storlekarna "ser ut som" (i 60 Hz och
  bildskärmens högsta uppdateringsfrekvens: ritat i dubbel storlek och nedskalat, skarpt). HDR i en storlek under
  bildskärmens 4K körs på dess 4K-läge med samma uppdateringsfrekvens, uppskalat (mjukare).
- **Ljud över DisplayPort**: varje DisplayPort-skärm är en ljudutgång, inställd utifrån sin egen EDID, via Apples egen
  GPU-ljuddrivrutin.
- **Skärmviloläge och systemviloläge**: skärmarna går i viloläge och vaknar; systemet går i viloläge och vaknar med
  skrivbordet tillbaka på varje skärm ett par sekunder efter en tangenttryckning (kortet startas upp igen från ingenting
  efter att ha tappat strömmen).
- **Kallstart**: skärmmotorn kan startas med kextens egen skärmfirmware och tändas från ingenting, även efter en
  återställning av kortet (`rdna4-dmubload`, `rdna4-dcninit`, `rdna4-coldboot`).

### Metal

Drivrutinen har en egen Metal-drivrutin för kortet: ett Metal-plugin (`AMDRadeonRDNA4MTLDriver.bundle`) som Apples
Metal.framework laddar och som körs på drivrutinens egen accelerator och kommandoinlämning — Metal nativt, utan virtuell
GPU. WindowServer och appar använder den som standard (`src/kext/common/trial.cpp`; `rdna4-accel`, `rdna4-nativews`). Shaders kommer
som Apples AIR och översätts till gfx1201 av ett hjälpprogram (`src/gpubundle/helpers/air2amdgpu/air2amdgpu.cpp`, LLVM).

- Skrivbordet: WindowServer kompositerar på kortet, med scanout från kortets skärmmotor. Inloggningsfönstret, Dock,
  Liquid Glass med sitt suddiga glas, apparnas fönster, de animerade skrivbordsbakgrunderna.
- Compute (även indirekta dispatcher) och blits; ritanrop av alla slag (indexerade, instansierade, indirekta, primitive
  restart), vertex descriptors (även med dynamiska strides), upp till åtta färgbilagor (colour attachments), blending
  (även dual-source blending), djup- och stenciltester, 2x, 4x och 8x multisampling, sRGB, texturer med mip-nivåer,
  texturvyer och -arrayer, 3D-texturer, IOSurfaces.
- **Ray tracing**: accelerationsstrukturer (trianglar, bounding boxes, kurvor och instanser), ray queries och intersection
  functions i shaders, på kortets ray accelerators — MetalQuakes ray-tracade skuggor.
- 3D-spel: MetalQuake med HDR på en 4K-skärm i omkring 160 bildrutor per sekund.
- Mesh- och object-shaders, tessellering, funktionspekare, dynamiska bibliotek, binary archives, indirect command
  buffers (kodade av processorn eller en shader), occlusion queries, raster order groups, placement heaps, 8x MSAA,
  BC-komprimerade texturer och GPU-tidsstämplar.
- WebGL i Safari och Chrome (Safaris sandlådade GPU-process får ladda bundlen tack vare `rdna4-webkitgpu`, påslaget som
  standard).
- `tools/metal/m1/mtlprobe.m` kontrollerar det (`mtlprobe all`).

**Apples paravirtuella GPU** (standard före 0.4.0; nu `rdna4-accel=0 rdna4-pvgpu=1`) finns kvar som alternativ: macOS
levereras med en Metal-drivrutin för den paravirtuella GPU:n i sina virtuella maskiner (`AppleParavirtGPU`), och med
`make PVGPU=1` spelar kexten dess värd på kortet (`src/kext/pvgpu/pvgpu.cpp`) och kör Apples kommandoström på RX 9070. Den har ingen
ray tracing, inga Metal heaps, argument buffers eller indirect command buffers, och ger shaders högst 16 texturer per
steg, så vissa appar (Chromes WebGL via Dawn) körs inte på den.

### OpenGL

macOS OpenGL 4.1 körs på Metal (`AppleMetalOpenGLRenderer`), och därmed på kortet via drivrutinens Metal-enhet
(`rdna4-accelgl`, påslaget som standard), så OpenGL-program ritar på kortet utan ändringar: kitty, Mixxx, Sublime Text.
Bara med renderaren i Tahoe 26.6.2 (kexten patchar den när den laddas).

### Vulkan

- **Via MoltenVK** på Metal: Vulkan-appar och -spel körs som på vilken Mac som helst. Drivrutinens egen Metal-enhet har
  Metal argument buffers, så MoltenVK körs på den utan ändringar; på Apples paravirtuella drivrutin (som saknar dem)
  stänger `src/gpubundle/vulkan/moltenvk/install.sh` (en gång per användare) av dem.
- **RADV**, Mesas Vulkan-drivrutin, byggd för macOS (`make mesa`, `src/gpubundle/vulkan/`): Vulkan på kortet utan Metal,
  i fönster (`VK_EXT_metal_surface`), upp till sex program samtidigt. Program som använder Khronos loader hittar den via
  manifestet i drivrutinsbundlen (se nedan); `src/gpubundle/vulkan/radv-app.sh` gör en kopia av en app byggd mot
  MoltenVK som körs på RADV.

### Video

Kortets videomotor (VCN 5.0) och JPEG-avkodare, via RADV:s Vulkan Video:

- **Avkodning för macOS egen video** (VideoToolbox: QuickTime Player, Safari, förhandsvisningar i Bilder): H.264, HEVC
  (Main, Main 10, HEIC-bilder), VP9 (8 och 10 bitar) och AV1 (8 och 10 bitar), upp till 4K, samt Motion JPEG.
- **Kodning** via VideoToolbox egna hårdvarukodare ("Apple H.264 (HW)", "Apple HEVC (HW)") och drivrutinens egen
  AV1-kodare (8 bitar 4:2:0, ungefär 500 fps i 1080p), så att AVFoundation-exporter och appar som ber om hårdvarukodning
  använder kortet. Skärminspelningar (verktygsfältet Skärmavbild, QuickTime, `screencapture -v`) kodas också på kortet.
- `ffmpeg -hwaccel vulkan` avkodar och kodar på kortet via RADV.

Påslaget som standard; `rdna4-vcn=0` lämnar videomotorn avstängd, `rdna4-gva=0` behåller macOS egen video i mjukvara.
`docs/vcn-plan.md` och `docs/jpeg-plan.md` har detaljerna.

### Uppskalning och spelinställningar

- **MetalFX** på kortet: dess spatiala uppskalare som AMD FSR 1 och dess temporala uppskalare som AMD FSR 3.1 (MetalFX-
  inställningarna i Quake II och MetalQuake).
- I fliken Tweaks i [RDNA4 Gadget](#rdna4-gadget): **Super Resolution** (FSR 1 för spel som ritas i en storlek under skärmens, med en
  renderingsskala), **Anti-Lag** (Anti-Lag 2 för Vulkan-spel som har det inbyggt).

### Schemaläggning

Varje apps grafikarbete går till en egen hårdvarukö, schemalagd av kortets MES-firmware (`rdna4-mes`, påslaget som
standard; `rdna4-mes=0` lägger alla appar på den enda grafikringen som förut). WindowServers kö hålls kort
(`rdna4-mesdepth=1`), så att en apps bildruta inte väntar bakom flera av WindowServers. En Vulkan-app (RADV) har bara en
inlämning åt gången på grafikringen (`rdna4-n48ndepth=1`), så att skrivbordet inte väntar bakom ett spels kö; `sudo
sysctl debug.rdna4_n48nmes=1` (eller `rdna4-n48nmes`) ger i stället Vulkan-appar egna MES-köer, som ett test.
`tools/rig/gpu-timeline.py` registrerar vad som kördes på kortet och när.

### Compute

`rdna4-run` och `librdna4` kör gfx1201-kernels (så som clang bygger dem) på kortet från program som körs som root: buffertar i
VRAM, DMA-överföringar, en 3D-dispatch, varje klient i ett eget adressutrymme. SGEMM med 10-12 TFLOPS, matrisenheterna (WMMA) med
99 TFLOPS i FP16. Se *Compute-körmiljö* nedan.

### Maskininlärning (MLX)

**Experimentellt, sedan 0.5.10.** Apples [MLX](https://github.com/ml-explore/mlx), byggt för x86_64 med Metal-backenden påslagen
(en rad i dess `CMakeLists.txt`), körs på drivrutinens Metal-enhet. Alla 72 operationer som `test/mlx-ops.cpp` kontrollerar ger
rätt resultat, och slumptal (`mx.random`) fungerar. En matrismultiplikation på 4096x4096 går i omkring 28 TFLOPS i FP32 och, på
kortets matrisenheter, i 124 TFLOPS i FP16.

BF16 använder också matrisenheterna, och kvantiserade matrismultiplikationer finns bland de kontrollerade operationerna.
Hittills har bara enskilda operationer testats, inte en hel modell som till exempel en språkmodell.

### Energihantering

- Strömhanteringsfirmwaren kör sina funktioner: grafikklockan följer belastningen (3,2 GHz under belastning, ungefär
  250 MHz i viloläge), skärmklockorna hålls på det som skärmarna behöver.
- Sensorer: temperatur, effekt, klockfrekvenser och aktivitet (`rdna4-run sensors`), även i acceleratorns
  `PerformanceStatistics` under de nycklar som Apples AMD-drivrutiner använder, så att GPU-historiken i Aktivitetskontroll,
  AMD Power Gadget och iStat läser dem.
- **GFXOFF**: grafikblocket stängs av när det har varit overksamt i 100 ms (ungefär 3 W mindre när bilden står still;
  `rdna4-gfxoff=0` stänger av det), även medan MES schemalägger apparnas köer (`sudo sysctl debug.rdna4_mesgfxoff=0`
  håller det påslaget då). Medan en app (inte WindowServer) arbetar förblir det påslaget: i 250 ms efter ett ritanrop och
  2 s efter en compute-dispatch (`debug.rdna4_gfxoff_gfx_ms`, `debug.rdna4_gfxoff_ms`), och compute-arbete begär
  strömhanteringsfirmwarens COMPUTE-profil (`debug.rdna4_workload`). Minnesklockan skalas under skärmarna.
- **Fläktstyrning**: kortets egen kurva eller en anpassad med fem punkter, noll varvtal (zero RPM) inräknat
  ([RDNA4 Gadget](#rdna4-gadget)).
- Bestående inställningar: `sudo sysctl debug.rdna4_settings="on rdna4-gfxcap=2000"` (NVRAM-variabeln `rdna4-settings`),
  som läses vid varje uppstart med lägre prioritet än ett boot-arg med samma namn, för `rdna4-pvcursor`, `rdna4-accelgl`,
  `rdna4-head2dp`, `rdna4-pvfast`, `rdna4-hotplug` och `rdna4-gfxcap`. En uppstart som inte håller i två minuter stänger
  av dem.

## RDNA4 Gadget

<div align="center">

![RDNA4 Gadget: mätvärdena i menyraden och flikarna Driver, Tweaks, Fans och Gadget](../images/gadget.gif)

</div>

En menyradsapp för kortet och drivrutinen. Installationsprogrammet lägger `RDNA4Gadget.app` i /Applications; `make gadget`
bygger den från `src/gadget`. Den kräver macOS 13 eller senare.

- **Mätvärden**: kortets temperatur, och dess effekt om du vill ha den, i menyraden. Ett klick visar hotspot-temperaturen,
  GPU- och minnesklockan, belastningen, fläkten och hur mycket videominne som används, med diagram över temperaturen och
  effekten under de senaste två minuterna.
- **Driver**: den installerade versionen bredvid den senaste releasen, med en notis när en ny kommer ut. Fliken installerar,
  uppdaterar och tar bort drivrutinen: kexten läggs i den EFI som OpenCore startade från, och den gamla `config.plist`
  sparas som vägen tillbaka. Testbyggen erbjuds bara om du ber om dem.
- **Tweaks**: Super Resolution (AMD FSR 1) med renderingsskala och skärpa, MetalFX via AMD FSR, FSR 4 för Windows-spel
  under Wine, Anti-Lag och Anti-Lag 2.
- **Fans**: kortets egen fläktkurva eller en anpassad med fem punkter, och om fläkten stannar när kortet är svalt (zero RPM).
- **Andra GPU-plugin**: SMC-nycklarna från ett VirtualSMC GPU-plugin (`TGDD`, `TG0P`, ...) visas där det finns ett.
- **Språk**: appen följer språket i macOS, på samma 18 språk som denna README.

## Installation

Från och med 0.6.0 gör installationsprogrammet allt, även EFI-partitionen:

1. Ha **Lilu 1.7.1 eller nyare** påslaget i `Kernel → Add` och ställ in `csr-active-config`, `SecureBootModel` och
   BIOS enligt [OpenCore-inställningar](#opencore-inställningar): installationsprogrammet varnar för de två första och
   ändrar ingen av dem. Ha en kopia av din EFI som du vet fungerar på ett USB-minne.
2. Öppna `AMDRadeonRDNA4-<version>.dmg` och paketet i den. Det är inte signerat, så första gången vägrar macOS: gå
   till **Systeminställningar → Integritet och säkerhet** och klicka på **Öppna ändå**. Eller i Terminal: `sudo
   installer -pkg AMDRadeonRDNA4-<version>.pkg -target /`.
3. Det hittar EFI-partitionen som OpenCore startade från, monterar den, kopierar dit kexten, lägger till den i
   `config.plist` efter Lilu, stänger av andra grafik-kexts och ställer in `boot-args`, `NVRAM → Delete` och
   `ResizeAppleGpuBars`. Den gamla `config.plist` och kexten finns kvar i `EFI/rdna4-backups`. Går det inte att göra
   säkert (ingen Lilu, ett vault, OpenCore på två partitioner) säger det varför och ändrar ingenting.
4. Starta om.

### För hand

1. Använd **Lilu 1.7.1 eller senare**.
2. Kopiera `AMDRadeonRDNA4.kext` (från en release, eller `Build/AMDRadeonRDNA4-<version>-RELEASE/`) till `EFI/OC/Kexts/`
   och lägg till en `Kernel → Add`-post **efter Lilu**:

   | Nyckel | Värde |
   |-----|-------|
   | `BundlePath` | `AMDRadeonRDNA4.kext` |
   | `ExecutablePath` | `Contents/MacOS/AMDRadeonRDNA4` |
   | `PlistPath` | `Contents/Info.plist` |
   | `Arch` | `x86_64` |
   | `Enabled` | `true` |

   Ingen kodsignering, SIP-ändring eller kext-godkännande behövs: OpenCore injicerar den i boot-samlingen precis som Lilu
   självt.
3. Stäng av andra GPU-kextar (WhateverGreen) så att inget annat gör anspråk på kortet.
4. *(Valfritt)* Kortets fullständiga flashdump på 2 MiB som `ATY,bin_image` under GPU:ns PciRoot-sökväg i
   `DeviceProperties`. Utan den läser drivrutinen IP discovery från VRAM och VBIOS från PCI-expansions-ROM:et
   (`Discovery,Source` i ioreg visar vilket).
5. **Lätta på SIP och AMFI** så att macOS laddar drivrutinens bundle i användarutrymmet. Kexten och bundlen är ad hoc-
   signerade, inte av Apple, och bundlen ligger i `/Library/GPUBundles` (det enda ställe som Metal laddar en drivrutin från
   tredje part från), så två eftergifter behövs — samma som varje jämförbar drivrutin (även nullmoths NVIDIA-drivrutin)
   behöver:
   - **Filesystem Protections av** i `csr-active-config` (bit `0x2`). En Apple-plattformsbinär som WindowServer mappar
     inte ett bibliotek som inte är Apples medan de är på, och det är detta som över huvud taget får
     `amfi_get_out_of_my_way` att verka; det går inte att komma runt från kexten (uttömmande testat på Tahoe 26.6.2). En
     Hackintosh kör redan med kext-signering avstängd (bit `0x1`), så `csr-active-config = 03000000` är det vanliga
     minimumet (nullmoths drivrutin använder det lösare `0A430000`).
   - **AMFI lättat** så att ad hoc-signaturerna godtas, ett av:
     - `amfi_get_out_of_my_way=0x1` i `boot-args` (enklast, det som huvudtestsystemet använder), eller
     - [`AMFIPass.kext`](https://github.com/dortania/OpenCore-Legacy-Patcher/blob/main/payloads/Kexts/Acidanthera/AMFIPass-v1.4.1-RELEASE.zip)
       i `Kernel → Add` efter Lilu — den lämnar AMFI:s library validation påslagen för resten av systemet. På en macOS-
       version nyare än kextens bygge känner till (Tahoe kräver detta med v1.4.1), lägg till `-amfipassbeta` i `boot-args`.
6. Installera drivrutinen i användarrymden (Metal, OpenGL, Vulkan) från `AMDRadeonRDNA4-<version>.pkg` från **samma
   release** som kexten, med **Kernel extension** avmarkerat under **Anpassa**, och starta sedan om. Vad det
   installerar: [Metal, OpenGL och Vulkan](#metal-opengl-och-vulkan).

Ha en fungerande kopia av din EFI på ett USB-minne medan du testar. `rdna4-off=1` stänger av pluginet och `-liluoff` alla
Lilu-plugin; macOS kör då sin vanliga framebuffer.

### OpenCore-inställningar

**Installera macOS först**, med kexten avstängd eller med `rdna4-off=1`. macOS-installationsprogrammet och Recovery har inte
Metal-drivrutinen från paketet. Aktivera sedan kexten och installera paketet.

| Inställning | Värde | Varför |
|---|---|---|
| Lilu | 1.7.1 eller senare, i `Kernel → Add` före denna kext | Äldre Lilu stänger av sig självt på macOS 26 |
| Andra GPU-kextar | WhateverGreen, NootRX och äldre kopior av denna drivrutin avstängda, deras boot-args borttagna | Bara en drivrutin kan göra anspråk på kortet |
| `Misc → Security → SecureBootModel` | `Disabled` | Apple Secure Boot vägrar kextar som Apple inte har signerat |
| `csr-active-config` | `03000000` eller lösare | Bit `0x2` låter WindowServer ladda Metal-drivrutinen |
| `boot-args` | `amfi_get_out_of_my_way=0x1` (eller AMFIPass), inga gamla `rdna4-*`-alternativ | Standardinställningarna behöver inga drivrutinsalternativ |
| `NVRAM → Delete → 7C436110-AB2A-4BBB-A880-FE41995C9F82` | lista `boot-args` och `csr-active-config` | Annars behåller OpenCore det lagrade värdet och loggar `ignored, exists` |
| BIOS | Above 4G Decoding på, CSM av | Kortets aperturer kräver det |
| Resizable BAR | På eller av i BIOS. Med det påslaget: `Booter → Quirks → ResizeAppleGpuBars` = `-1` (hela 16 GiB) på macOS 26.5, 26.6 och 26.7.3, `10` (1 GiB) på andra; `0` ger 256 MiB | Apples PCI-drivrutin begränsar en BAR till 1 GiB; kexten lyfter den gränsen på macOS 26.5, 26.6 och 26.7.3 (`rdna4-rebar=0` lämnar den). På andra versioner ger `-1` med Resizable BAR påslaget inget skrivbord. Med hela BAR:en ligger uppladdningsbuffertar i VRAM. 256 MiB, 1 GiB och 16 GiB är testade |
| USB | En portkarta (på Tahoe USBToolBox 1.2.0 eller senare) | Utan en kanske tangentbord och mus inte fungerar alls |
| Systemviloläge | Om USB inte väcker datorn: USBWakeFixup och en `SSDT-USBW` för ditt moderkorts GPE | Vissa moderkort väcker USB via en GPE som ingen gör anspråk på (GPE 8 på huvudtestsystemet) |

`tools/package/efi.sh` (även i drivrutinsbundlens `Contents/Resources`) är det som installationsprogrammet kör. Det
hittar och monterar EFI-partitionen som OpenCore startade från, tillämpar tabellens delar för kext, boot-args, `NVRAM
→ Delete` och `ResizeAppleGpuBars` på den och sparar en säkerhetskopia; `--efi /Volumes/EFI` anger i stället en redan
monterad. Det rapporterar SIP och Secure Boot utan att ändra dem. Behåll ändå din USB-kopia och prova det först med
`--dry-run`:

```bash
sudo sh tools/package/efi.sh install --kext AMDRadeonRDNA4.kext --dry-run
```

Kontrollera en konfiguration utan att ändra den:

```bash
sudo sh tools/package/efi.sh check
```

Gå tillbaka till `config.plist` och kexten från före den senaste installationen:

```bash
sudo sh tools/package/efi.sh remove
```

### Uppdatera från 0.3.3

0.4.0 behöver inga boot-args: det som 0.3 krävde är inbyggt, och dess skrivbord är nu drivrutinens egen accelerator
(`rdna4-accel=4`), inte Apples paravirtuella GPU. **Ta bort drivrutinens boot-args från 0.3** ur `boot-args` i
`config.plist` (`NVRAM → Add → 7C436110-AB2A-4BBB-A880-FE41995C9F82`), och behåll `boot-args` listat under
`NVRAM → Delete` för det GUID:t (eller återställ NVRAM) så att det nya värdet används. Särskilt:

- `rdna4-pvgpu=1`: om det lämnas kvar startar det Apples paravirtuella GPU bredvid det nativa skrivbordet.
- `rdna4-compute=7`, `rdna4-gfx=2`, `rdna4-vm=1`, `rdna4-vmshared=…`, `rdna4-pvgpu-disp=…`, `rdna4-pvgpu-delay=…`, `rdna4-pvfast=1`,
  `rdna4-pvgl=…`, `rdna4-accel=4`, `rdna4-nativews=…`, `rdna4-dmubload=1`, `rdna4-dcninit=1`, `rdna4-head2dp=1`,
  `rdna4-syssleep=1`: nu standard.

Behåll bara ett boot-arg som avsiktligt ändrar en standardinställning ([Boot-argument](#boot-argument)), och de som inte
hör till drivrutinen (`amfi_get_out_of_my_way=0x1`, Lilus). Installera sedan kexten och paketet från samma release (steg 6
ovan ersätter 0.3:s installationsskript per komponent) och starta om.

0.4.0 har också Metal-bundlen i `/Library/GPUBundles`, som 0.3.3 inte hade, så **SIP och AMFI måste lättas som i steg 5
ovan** även om 0.3.3 kördes utan det. Utan det når uppstarten användarutrymmet och går sedan i en loop med
`disallowing unsupported code signature page shift` och `unable to create a validated cs_blob object`: det är WindowServer
som vägrar bundlen, inte drivrutinen som kraschar.

### Metal, OpenGL och Vulkan

`AMDRadeonRDNA4-<version>.pkg` (steg 6 ovan) följer med varje release; för att bygga det: `make PVGPU=1 all metal-helper mesa
package` (shaderöversättaren bygger LLVM för x86_64 i `Build/llvm` första gången, vilket tar en stund). I
installationsprogrammets panel **Anpassa** kan boot-loggarna och Vulkan väljas bort. Det installerar:

| Val | Vad |
|--------|------|
| Kernel extension (kexten) | kexten och dess inställningar på EFI-partitionen; avmarkera för att göra EFI:n för hand |
| Metal-drivrutin (krävs) | drivrutinsbundlen nedan; LaunchDaemons `org.rdna4.air2amdgpu` (shaderöversättaren för WindowServer, logg `/var/log/rdna4-air2amdgpu.log`) och `org.rdna4.iop` (ställer in CoreDisplay för varje uppstart, logg `/var/log/rdna4-iop.log`); `/usr/local/bin/rdna4-run` |
| Boot-loggar | LaunchDaemon `org.rdna4.logd`: varje uppstarts kernellogg i `/var/log/rdna4` |
| Vulkan (RADV) | RADV:s manifest i `/usr/local/share/vulkan/icd.d`, där Khronos Vulkan-loader letar |

Det ersätter det som 0.3:s skript per komponent installerade. För att ta bort det:
`sudo sh /Library/GPUBundles/AMDRadeonRDNA4MTLDriver.bundle/Contents/Resources/uninstall.sh` (det stänger först av kexten på EFI:n).

Drivrutinen för användarutrymmet är en enda bundle, `AMDRadeonRDNA4MTLDriver.bundle`, installerad i `/Library/GPUBundles`,
det enda ställe som Metal laddar en drivrutin från tredje part från:

| I `Contents/` | Vad |
|----------------|------|
| `MacOS/AMDRadeonRDNA4MTLDriver` | Metal-drivrutinen; kexten anger den för Metal (`MetalPluginName`) |
| `Frameworks/AMDRadeonRDNA4.framework` | `librdna4`, kextens körmiljöklient, med sina headerfiler och det kext-ABI den byggdes för |
| `Frameworks/libvulkan_radeon.dylib` | RADV; `Resources/radeon_icd.json` är dess manifest för Khronos Vulkan-loader |
| `Helpers/` | shaderöversättaren `air2amdgpu`, `rdna4-run`, `rdna4-iop`, `rdna4-logd`, `rdna4-fan-apply` |
| `PlugIns/RDNA4VideoDecoders.bundle` | videoavkodarna som VideoToolbox läser in |

Allt stannar inuti bundlen: WindowServers sandlåda låter den inte mappa bibliotek från `/Library/Frameworks`. Metal laddar
en bundle från `/Library/GPUBundles` bara med SIP:s filsystemskydd avstängt (`csr-active-config` bit 1). Kexten och bundlen
måste komma från samma release (0.4.0 döpte om bundlen från `AMDRadeonRDNA4Metal.bundle`).

För utveckling ersätter `sudo src/gpubundle/install.sh <bundle>` bara drivrutinsbundlen med en från ett bygge.

Inga boot-args behövs: drivrutinens standardinställningar (`src/kext/common/trial.cpp`) är det accelererade skrivbordet, WindowServer
och Metal på drivrutinens egen accelerator. För Apples paravirtuella GPU på kortet i stället (skrivbordet före 0.4.0),
sätt `rdna4-accel=0 rdna4-pvgpu=1`.

## Boot-argument

Alla utan inledande bindestreck (`name=1`). Funktionerna ovan är påslagna som standard; dessa stänger av eller ändrar dem
(`=0` stänger av vilken standardinställning som helst).

| Boot-arg | Effekt |
|----------|--------|
| `rdna4-off=1` | Pluginet hakar inte in i något och startar ingenting, inte ens sin logg; macOS kör sin vanliga framebuffer. |
| `rdna4-modeset=0` | Bara uppstartsläget; inga lägesbyten. |
| `rdna4-head2=0` | Inga skärmar utöver boot-skärmen. |
| `rdna4-heads=<n>` | Hur många skärmar utöver boot-skärmen (1-3; standard en per kontakt). |
| `rdna4-head2dp=0` | Inga skärmar på DisplayPort utöver boot-skärmen (en som kopplas in efter uppstart får ingen accelererad skärm). |
| `rdna4-hotplug=0` | Ingen hot-plug av den andra skärmen (`1`: logga bara dess stift). |
| `rdna4-syssleep=0` | macOS vägrar systemviloläge (som för vilket kort som helst som inte stöds). |
| `rdna4-vrr=0` | Ingen variabel uppdateringsfrekvens (FreeSync), och därmed ingen HDR (macOS behöver det tidsintervall som den ger). |
| `rdna4-hdr=0` | Inga HDR-lägen. |
| `rdna4-audio=0` | Inget ljud över DisplayPort (kortets ljudfunktion lämnas åt macOS). |
| `rdna4-gfxoff=0` | Grafikblocket stängs inte av vid inaktivitet (GFXOFF, ungefär 3 W mindre när bilden står still). |
| `rdna4-hdcp=0` | Ingen HDCP: länken till DisplayPort-skärmar krypteras inte. |
| `rdna4-nosleep=1` | Skärmviloläge gör ingenting (skärmen förblir påslagen). |
| `rdna4-rot180=1` | Läs boot-skärmens scanout vriden 180 grader (HUBP `DCSURF_SURFACE_CONFIG.ROTATION_ANGLE`) och spegla hårdvarupekaren med den, för en panel som är monterad upp och ner (avstängt som standard; `sysctl debug.rdna4_rot180=0/1` växlar det under drift). |
| `rdna4-noedid=1` | Ingen EDID-läsning (för en bildskärm som beter sig illa på DDC). |
| `rdna4-boot4k=0` | En HDMI-boot-skärm bakom en passiv DP++-adapter stannar vid det som firmware tände. |
| `rdna4-accelbare=<0,1>` | Om WindowServer får se drivrutinens framebuffers utan bildskärm (`0`, standard före Tahoe: en bildskärm som kopplas in senare dyker upp) eller inte (`1`, standard på Tahoe). |
| `rdna4-hpdmask=<bits>` | Hot-plug-stift som betraktas som låga (bit 0 HPD1), även `sysctl debug.rdna4_hpdmask`: en bildskärm kopplas ur och in utan att man rör kabeln, för att testa hot-plug. |
| `rdna4-dpdual-khz=<kHz>` | Den TMDS-klocka som en passiv DP++-adapter antas klara. |
| `rdna4-accel=0` | WindowServer inte på drivrutinens egen accelerator (standard 4; efter en uppstart där den inte överlevde utelämnar nästa uppstart den). |
| `rdna4-earlypresent=0` | WindowServers commits väntar tills dess ritanrop är på ringen, som förut (standard: dess presents väntar i stället, så att den kan rita nästa skärms bildruta under tiden). |
| `rdna4-headvbl=0` eller `=1` | VBL-avbrott från skärmarnas vertikala släckintervall på drivrutinens egen accelerator, av eller på (IOFramebuffers VBL-tid, som display links tickar efter, följer då skärmen). På som standard före Tahoe, av på Tahoe. |
| `rdna4-accelgl=0` | OpenGL i mjukvara på drivrutinens egen accelerator (standard 1: Apples GL-on-Metal-renderare på drivrutinens Metal-enhet; `sysctl debug.rdna4_accelgl` växlar det för appar som startas efteråt). |
| `rdna4-webkitgpu=0` | Lämna Safaris sandlådade GPU-process åt systemets policy (standard på: den får ladda drivrutinsbundlen, så att WebGL körs på kortet). |
| `rdna4-mes=0` | Varje apps grafikarbete på den enda grafikringen, inte på egna MES-köer (standard 6; `rdna4-mesdepth=<n>`: hur många av WindowServers kommandobuffertar dess kö rymmer, standard 1, 0 = ingen gräns; `rdna4-n48ndepth=<n>`: hur många av en Vulkan-apps (RADV) inlämningar grafikringen rymmer samtidigt, standard 1, 0 = ingen gräns). |
| `rdna4-appheld=0` | Apparnas fönsterbildrutor (CAMetalLayer-drawables) ritas i värdminnet, inte i VRAM (WindowServer läser dem då över bussen); `rdna4-nativeheld=0` har samma effekt. Kexten meddelar Metal-drivrutinen båda, så att sandlådade appar, som inte kan läsa boot-args, också följer dem. |
| `rdna4-vcn=0`, `rdna4-gva=0` | Ingen hårdvaruvideo (videomotorn och JPEG-avkodaren för Vulkan Video, påslaget som standard); macOS egen video (VideoToolbox) i mjukvara (standard: på kortet). |
| `rdna4-presentasync=1` | Presents kopiering och skalning på kortets andra DMA-motor och en compute-kö, utanför grafikringen (`sysctl debug.rdna4_presentasync` växlar det under drift). |
| `rdna4-gfxcap=<MHz>` | Den högsta grafikklockan (`0`: kortets egen; även en bestående inställning, se *Energihantering*). |
| `rdna4-compute=<0-7>` | Uppstartssteget för compute (standard 7, med körmiljön; 3: bara strömhanteringsfirmwaren och skärmklockorna; `0` av). |
| `rdna4-gfx=0`, `rdna4-vm=0` | Ingen grafikring; inget adressutrymme per klient (båda behövs för Metal). |
| `rdna4-pvgpu=1` | Den paravirtuella GPU:n på kortet (byggen med `make PVGPU=1`): Metal, OpenGL, Vulkan via MoltenVK (med `rdna4-accel=0`). |
| `rdna4-pvgpu-disp=<0-7>` | Vilka av skärmarna som hör till den paravirtuella GPU:n (standard 7: alla; WindowServer kompositerar på kortet). |
| `rdna4-pvgpu-delay=<s>` | Publicera den paravirtuella GPU:n så många sekunder efter att pluginet startar (standard 5). |
| `rdna4-pvcursor=0` | Ingen hårdvarupekare (WindowServer ritar pekaren i varje bildruta). |
| `rdna4-pvgl=1` | OpenGL på den paravirtuella GPU:ns enhet (avstängt som standard: på det nativa skrivbordet körs OpenGL på drivrutinens egen accelerator, `rdna4-accelgl`). |
| `rdna4-pvmac2=1` | Den paravirtuella enheten rapporterar Mac GPU family 2: WebGL i Safari (Chromes körs inte än). |
| `rdna4-pvscaled=0` | Inga skalade lägen större än bildskärmen. |
| `rdna4-pvfast=0` | Varje storlek med den uppdateringsfrekvens som ligger närmast 60 Hz, inte dess snabbaste. |
| `rdna4-linkup=1` | Startskärmens DisplayPort-länk tränas upp till skärmens största (HBR3) när ett läge behöver det, för 2560x1440 vid 200 och 240 Hz; `2`: även en länk som firmware lämnade försämrad, vid start (av som standard). |
| `rdna4-qhd2=<1-3>` | En andra 2560x1440-skärm på DisplayPort över 60 Hz: 1 upp till 144 Hz, 2 upp till 165 Hz, 3 upp till vad dess länk klarar (av som standard). |
| `rdna4-dmubload=0`, `rdna4-dcninit=0`, `rdna4-coldboot=1` | Skärmfirmwaren som firmware laddade, inte kextens egen; skärmmotorn så som firmware lämnade den, inte startad från ingenting; en riktig kallstart från ett återställt kort. |
| `rdna4-dispclk=<MHz>`, `rdna4-dcfclk=<MHz>`, `rdna4-uclk=<MHz>`, `rdna4-fclk=<MHz>` | De lägsta klockfrekvenser som begärs av strömhanteringsfirmwaren (`rdna4-dispclk=0`: klockorna lämnas orörda, ingen 4K). |
| `rdna4-vmshared=<0-2>`, `rdna4-hang=0` | Var compute-jobb körs (2, standard: adressutrymmen från en pool, ett per app; 1: två delade kernelköer och åtta adressutrymmen); återhämtning från ett jobb som hängt sig avstängd. |
| `rdna4-trap=0` | Ingen trap-hanterare för shaders: en shader som läser eller skriver minne den inte har, eller aldrig tar slut, stoppar grafikringen tills datorn startas om. |
| `rdna4-client-policy=root` | Compute-körmiljöns klient bara för root. Som standard även för den inloggade användaren och WindowServer (den nativa Metal-enhetens appar): bara i ett eget GPU-adressutrymme (`rdna4-vm=1`) och utan anropen för skärm, sensorer och strömhantering. |
| `rdna4-nativews=0`, `rdna4-nativeheld=0` | Med den paravirtuella GPU:n: Apples Metal-plugin för WindowServer (standard 3: drivrutinens eget); WindowServers mål hålls inte i VRAM. |
| `rdna4-cursor=1` | En hårdvarupekare utan den paravirtuella GPU:n (via Apples framebuffer-drivrutin). |
| `rdna4-trace=1` | Logga varje anrop som Apples framebuffer-drivrutin gör till vår. |
| `rdna4-gputimeline=1` | Registrera när varje grafik- och Vulkan-inlämning kördes (även `sysctl debug.rdna4_gputimeline`; `tools/rig/gpu-timeline.py` läser det). |
| `rdna4-pcidiag=1` | Logga kortets PCI-tillstånd kring drivrutinens attach. |
| `-rdna4dbg` | Lilus felsökningsloggning för pluginet (Lilu DEBUG-byggen). |

Diagnostik och experiment (`rdna4-modedump`, `rdna4-dmubping`, `rdna4-dmubhist`, `rdna4-dmubver`, `rdna4-smuping`,
`rdna4-ihdump`, `rdna4-ih`, `rdna4-pspdump`, `rdna4-dptrain`, `rdna4-wakediff`, `rdna4-clocks`, `rdna4-coldprobe`,
`rdna4-lutbypass`, `rdna4-8bpc`, `rdna4-keepbpc`, `rdna4-pm`, `rdna4-sleeptest`, `rdna4-gfx*`, `rdna4-vm-*`, `rdna4-cursor*`,
`rdna4-pvgpu-class`, `rdna4-pvgpu-match`, `rdna4-accelcensus`, `rdna4-dscboot`, `rdna4-flip`, `rdna4-vbl`,
`rdna4-faultpage`, `rdna4-sleepkeep`, `rdna4-sleepabort`, `rdna4-steptrace`, `rdna4-ndrvdelay`, `rdna4-kextpoll`, `rdna4-jpegprobe`,
`rdna4-vpanub`, `rdna4-vrambench`, `rdna4-vrrprobe`, `rdna4-nativeapps`, ...) beskrivs där de används i `src/` och
i `docs/` ([docs/index.md](../index.md)).

## Så fungerar det

På ett kort utan macOS-drivrutin driver macOS firmwarens framebuffer med Apples generiska `IONDRVFramebuffer` och dess
boot-NDRV, som känner till ett enda läge och ingenting om bildskärmen. Varje anrop som den drivrutinen gör till sin NDRV
går genom `IONDRVFramebuffer::doDriverIO`.

1. **Hook** (`src/kext/common/plugin.cpp`): Lilu dirigerar om `doDriverIO`; framebuffers på ett Navi 48-kort besvaras av kexten,
   allt annat av Apples kod. (En fristående `IOFramebuffer`-kext kan inte laddas: dess ramverk ligger i systemets
   kernel collection, OpenCore injicerar i boot collection, och Tahoe stänger `/Library/Extensions` för ad hoc-signerade
   kextar.)
2. **Enhet** (`src/kext/display/device.cpp`): BAR5-register, VBIOS, IP discovery, den pipe som firmware tände, bildskärmarnas
   EDID, lägestabellen.
3. **Svar** (`src/kext/display/ndrv.cpp`): lägen, timings, anslutningsstatus, EDID och skärmens strömläge besvaras från kextens
   tillstånd; Apples kod behåller IOFramebuffer-sidan (lägescache, konsol, strömhantering).
4. **Skärmar**: lägesbyten, extra pipes, länkträning och viloläge går till skärmmotorn, mestadels via skärmens
   mikrokontrollers (DMUB) kommandon, så som `amdgpu` gör dem (`src/kext/display/modeset.cpp`, `src/kext/display/pipe2/pipe2.cpp`,
   `src/kext/io/dp/dptrain.cpp`).
5. **Compute** (`src/kext/compute/compute.cpp`, `src/kext/compute/runtime.cpp`): PSP:n laddar firmware, sedan startas SMU:n, grafik- och
   compute-motorerna, kopieringsmotorerna och GPU:ns sidtabeller.
6. **Metal** (`make PVGPU=1`): som standard publicerar kexten sin egen accelerator (`src/kext/accel/rdna4accel.cpp`,
   `src/kext/accel/ioaccel_thunks.S`) och anger sin Metal-drivrutinsbundle för Metal, och WindowServer och appar körs på den, med
   kommandoströmmen inlämnad via kextens körmiljö (`src/kext/compute/n48nkext.cpp`) och shaders översatta från AIR av
   `air2amdgpu`. Med `rdna4-accel=0 rdna4-pvgpu=1` spelar kexten i stället värd åt Apples `AppleParavirtGPU`
   (`src/kext/pvgpu/pvgpu.cpp`) och kör dess kommandoström på kortet. I båda fallen sker skärmarnas scanout från kortets
   skärmmotor (`src/kext/pvgpu/pvscanout.hpp`).

Vad varje lager har hittat publiceras i registret (`AtomBIOS,*`, `Discovery,*`, `Pipe,*`, `Modes,Count`,
`VRAM,TotalMB`, ...), synligt med `ioreg`.

## Compute-körmiljö

Med `rdna4-compute=7` publicerar kexten `RDNA4ComputeService`, och program som körs som root kan köra gfx1201-kernels så
som clang bygger dem (`clang -target amdgcn-amd-amdhsa -mcpu=gfx1201`, sedan `ld.lld -shared`):

```sh
sudo rdna4-run info                   # steg, heap, klientens adressutrymme
sudo rdna4-run selftest               # kernels med LDS och barriärer, varje resultat kontrollerat
sudo rdna4-run bench                  # överföringar, VRAM-bandbredd, SGEMM och WMMA jämfört med CPU:n
sudo rdna4-run sensors                # temperatur, effekt, klockfrekvenser
sudo rdna4-run load k.hsaco my_kernel # ladda ett kodobjekt, beskriv en kernel
```

Från C, `src/gpubundle/include/librdna4.h`:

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

Kernels får sina kernargs, upp till 64 KiB LDS per arbetsgrupp och upp till 16 KiB scratch-minne per lane; de som begär dispatch-
eller kö-pekare vägras vid laddning, med orsaken i kernelloggen.

## Bygga

Klona med undermodulerna (`git clone --recursive`, eller `git submodule update --init`; de ligger i `lib/`).

```sh
tools/build/fetch-linux.sh      # en gång: de delar av Linux som kexten byggs från (lib/linux, sparse)
tools/build/fetch-firmware.sh   # en gång: AMD:s firmware för compute-uppstarten (båda kretsarnas uppsättningar), till lib/linux-firmware/amdgpu/
make                            # kexten och programmen (x86_64, macOS 11 och senare)
make PVGPU=1                    # Metal-vägen: drivrutinens egen Metal-drivrutin som standard (OpenGL, Vulkan via MoltenVK), paravirtuell med rdna4-pvgpu=1
make PVGPU=1 metal-helper       # shaderöversättaren för den
make mesa && make vkcube        # RADV och Khronos vkcube
make metal-driver               # AMDRadeonRDNA4MTLDriver.bundle: Metal-drivrutinen med librdna4, RADV och hjälpprogrammen
make package                    # AMDRadeonRDNA4-<version>.pkg och .dmg: kexten, bundlen och dess daemoner i ett installationsprogram
make package GADGET=0           # samma sak utan menyradsappen, som kräver Xcode
make CONFIG=DEBUG               # ooptimerat, med DEBUG definierat
make test                       # tester på värden: parsers, EDID-fixturer, skärmmotorernas planer jämförda med Linux
make clean                      # det som make byggde (make distclean: hela Build/)
tools/build/amdxc64.sh          # valfritt: Protons amdxc64.dll från lib/wine (sparse), för FSR 4 i D3D12-spel under Wine
```

Resultaten hamnar i `Build/AMDRadeonRDNA4-<version>-<RELEASE|DEBUG>/` (kexten, drivrutinsbundlen och `bin/` med
programmen); `make product-dir` skriver ut den katalogen. `Makefile` fungerar med den GNU make 3.81 som följer med macOS
och med BSD make; `AMDRadeonRDNA4.xcodeproj` är ett gränssnitt till den.

Utan Xcode räcker dess Command Line Tools för `make metal-driver` och `make package GADGET=0`: då gör kompilatorn som macOS har
för appar bundlens Metal-bibliotek (`tools/metal/metalc.m`). Bibliotek som görs så kräver den macOS de gjordes på, eller en
senare: bygg med Xcode det som andra ska installera.

På **Linux / WSL**, med en [osxcross](https://github.com/tpoechtrager/osxcross)-verktygskedja gjord från ett macOS SDK
(Apples ld64 behövs för kext-bundles): `tools/build/build-osxcross.sh`. `make test` behöver bara clang.

## Testa i en VM

`VMTEST=1`-byggen tar också QEMU:s `vmware-svga` som sin (inget registerarbete, en EDID från en fixtur, lägesbyten ändrar
storleken på VM:ens skärm), för en [OSX-KVM](https://github.com/kholia/OSX-KVM)-gäst:

```sh
tools/build/build-osxcross.sh VMTEST=1
tools/vm/vm-opencore.sh --kext "$(make -s product-dir VMTEST=1)"/AMDRadeonRDNA4.kext --lilu ~/kexts/Lilu.kext
```

`emu/` innehåller en QEMU-modell av RX 9070 XT (dess PCI-identitet, BAR:er, det registertillstånd som GOP lämnar, levande
motorer för det som kexten pollar, en GOP-drivrutin i dess options-ROM), så att bygget för det riktiga kortet kör sina egna
kodvägar i VM:en: `tools/vm/emu-build.sh`, sedan `tools/vm/emu-boot.sh`. QEMU-enheten är GPL-2.0-or-later och
GOP-drivrutinen BSD-2-Clause-Patent; resten av repositoriet är BSD-3-Clause.

## Dokumentation

Vad varje katalog och källfil är: [docs/index.md](../index.md). Designanteckningarna och mätningarna för den
paravirtuella GPU:n finns i `docs/m0-pvgpu.md` och `docs/m1-stream.md`, den nativa Metal-drivrutinens i
`docs/native-metal-spike.md`.

## Prestanda

Uppmätt 2026-12-27 med 0.6.0 på ett RX 9070 XT med Resizable BAR på, en Ryzen 7 9700X och macOS Tahoe 26.6.2. Varje siffra är
medianen av tre körningar.

**En Mac med Apple M5 är referensen i projektets tester** (GPU med 8 kärnor, 16 GB, macOS 26.5.2): Metal-testerna i `test/` körs
även på den, och kortets resultat jämförs med dem från Apples egen drivrutin. Tabellerna visar dess hastighet som jämförelse. Det
ena är ett grafikkort för stationära datorer och det andra en GPU inbyggd i processorn, så de jämför de två maskinerna, inte de
två drivrutinerna.

| Test | RX 9070 XT | Apple M5 |
|---|---|---|
| Multiplikation med addition i FP32 | 40 TFLOPS | 3.0 TFLOPS |
| En kärna som läser och skriver buffertar på 4 MiB | 3230 GB/s | 299 GB/s |
| En kärna som läser och skriver buffertar på 256 MiB | 575 GB/s | 130 GB/s |
| Kopiering av buffertar på 4 MiB | 2220 GB/s | 300 GB/s |
| Kopiering av buffertar på 256 MiB | 574 GB/s | 133 GB/s |
| 1000 ritanrop | 1.11 ms | 0.25 ms |
| 10000 ritanrop | 11.2 ms | 0.77 ms |
| Bygga accelerationsstrukturen för 131072 trianglar | 23 ms | 3.9 ms |
| Strålar mot kullar av 131072 trianglar, från en kamera | 6700 miljoner/s | 3950 miljoner/s |
| Strålar mot kullar av 131072 trianglar, i slumpmässiga riktningar | 2080 miljoner/s | 2650 miljoner/s |
| Strålar mot 131072 utspridda trianglar, från en kamera | 878 miljoner/s | 1570 miljoner/s |
| Strålar mot 131072 utspridda trianglar, i slumpmässiga riktningar | 514 miljoner/s | 340 miljoner/s |
| Strålar mot 2000 kopior av ett nät, från en kamera | 1530 miljoner/s | 1960 miljoner/s |
| Strålar mot 2000 kopior av ett nät, i slumpmässiga riktningar | 721 miljoner/s | 1040 miljoner/s |

Överföringshastigheterna räknar både lästa och skrivna byte. M5 är snabbare på ritanrop, på att bygga accelerationsstrukturer och
i fyra av de sex stråltesterna.

| Spel på kortet | Resultat |
|---|---|
| vkQuake (MoltenVK), `timedemo demo1`, 1920x1080 | 139.5 fps |
| vkQuake2, `timedemo` `demo1.dm2`, 5120x2880 | 247 fps |
| OpenMW RTX, path tracing i Vulkan, 1920x1080, beräknat i 1280x720 | 118.0 fps |

| MLX: Matrisprodukt | RX 9070 XT | Apple M5 |
|---|---|---|
| 1024x1024, FP32 | 14.1 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP32 | 25.4 TFLOPS | 2.8 TFLOPS |
| 4096x4096, FP32 | 28.0 TFLOPS | 2.8 TFLOPS |
| 1024x1024, FP16 | 29.7 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP16 | 84.9 TFLOPS | 2.9 TFLOPS |
| 4096x4096, FP16 | 124.1 TFLOPS | 3.1 TFLOPS |

Kortet körde MLX 0.34.0. M5 körde MLX 0.32.1 så som Homebrew bygger det, utan kärnorna för M5:s neurala acceleratorer; ett bygge
som har dem har inte mätts. När en eller båda matriserna är transponerade går FP32 i 14 till 31 TFLOPS på kortet.

Programmen är `test/metal-bench.m`, `test/ray-bench.m` och `test/mlx-matmul.cpp`.

## Kända problem

### Bildskärmar och lägen

- På Tahoe tänds inte en skärm som inte var ansluten vid uppstart när den kopplas in senare: starta om med den ansluten.
  (`rdna4-accelbare=0` visar WindowServer de oanvända portarna som före Tahoe, där detta fungerar; inte provat på Tahoe.)
- Snabba DisplayPort-lägen utan DSC räknas ut bara för en boot-skärm på kortets första DisplayPort-kontakt, upp till 3840x2160. På
  andra kontakter, och i bredare lägen, stannar skärmen i ett långsammare läge om kextens egen tabell saknar timingen. Ett issue
  med skärmens namn och loggens `modes:`-rader räcker för att få den tillagd.
- Display Stream Compression (DSC, för lägen som 3840x2160 i 120, 144 och 240 Hz) fungerar bara på DisplayPort-boot-skärmen,
  på kortets första DisplayPort-kontakt, med OpenCore-konsolen i lägets egen storlek. En mindre konsol räcker när skärmen är den enda anslutna. 4K i 240 Hz kan saknas bredvid en
  andra skärm. DSC fungerar inte på en andra skärm.
- Lägen större än OpenCore-konsolen fungerar på en DisplayPort-boot-skärm bara när den är den enda anslutna skärmen. En
  HDMI-boot-skärm stannar i konsolens storlek, utom en 4K-bildskärm bakom en passiv DP++-adapter. Med OpenCores `Resolution`
  satt till `Max` undviks båda.
- Ingen DisplayPort MST (seriekopplade bildskärmar, MST-hubbar och -dockor).
- Ingen HDMI 2.1 (FRL): HDMI tar slut vid 600 MHz, 3840x2160 i 60 Hz.
- HDR körs bara på en DisplayPort-boot-skärm vars EDID anger HDR10, och mastering-data lämnas åt bildskärmen.
- Inget ljud över HDMI.

### Grafik, compute och video

- Körningen av kommandon som en shader har kodat får processorn att vänta på kortet, en gång per körning. Det gör även en
  tessellerad ritning medan kortet fortfarande skriver dess faktorer.
- I det paravirtuella läget (`rdna4-accel=0 rdna4-pvgpu=1`) finns ingen ray tracing, inga Metal heaps, argument buffers eller
  indirect command buffers, och högst 16 texturer per steg, så Chromes WebGL körs inte. Den nativa drivrutinen (standard) har alla
  dessa.
- OpenGL på kortet kräver renderaren i Tahoe 26.6.2; på andra Tahoe-versioner körs OpenGL i mjukvara.
- En bildruta som redan körs kan inte avbrytas: kortet växlar mellan apparnas grafikarbete bara mellan jobb, så ett tungt
  spel kan få skrivbordet att hacka. Ett ritanrop som aldrig blir klart upptar kortet i ungefär två
  sekunder; sedan avslutas det och appen får veta det.
- Chromium- och Electron-fönster visar ibland block på 64 pixlar från en äldre bild (issue #114).
- Video i webbläsare kan tappa bildrutor, sett med en enda skärm (issue #112); `rdna4-headvbl=1` hjälpte den som rapporterade
  det.
- En VP9- eller AV1-ström som byter storlek mellan nyckelbildrutor (referensskalning) avkodas inte, och inte heller AV1
  super-resolution. En storleksändring vid en nyckelbildruta följs.
- HDCP: skyddat innehåll (köp och hyrfilmer i Apple TV-appen, DRM-strömmar i Safari) spelas inte upp. Länken till en
  DisplayPort-skärm krypteras med HDCP 2.2 eller 1.4 om skärmen stöder det (`rdna4-hdcp=0` stänger av det;
  [docs/hdcp-plan.md](../hdcp-plan.md)); över HDMI finns ingen HDCP. FairPlay lär ändå knappast godta drivrutinens egen
  videoavkodning (issue #109).

### Datorer och kort

- Kortet måste driva firmwarens primära skärm. Med en annan GPU som primär (till exempel en Intel-iGPU) startar inte
  drivrutinens compute och Metal.
- Minnesklockan stannar på sin högsta nivå, vilket kostar effekt i viloläge, medan en annan skärm än boot-skärmen körs i 4K, medan
  boot-skärmens läge ligger över 600 MHz (4K i 144 Hz), och i lägen vars vertikala släckintervall är kortare än 600 us (de flesta
  höga uppdateringsfrekvenser, och många 60 Hz-lägen med reducerad blanking). Den släpps medan skärmarna sover.
- Navi 44-korten (RX 9060 XT, RX 9060) har bara körts på användares datorer. På en av dem stannar WindowServer medan den
  sätter upp skärmarna (issue #42).
- På ett RX 9070 GRE under Sequoia 15.8.3 avslutas Weather.app när den öppnas (issue #108).
- När kortet är vidarebefordrat (passthrough) till en VM (Proxmox, VFIO) kan det få värddatorn att frysa när macOS har
  stängts av eller startats om och VM:en startar igen (issue #130).
- På ett RX 9070 XT (Tahoe 26.7.5) startar inte Metal med Resizable BAR på, och en 4K-skärm flimrar med det av. Orsaken
  är ännu inte känd (issue #201).

## Licens

AMDRadeonRDNA4 släpps under [BSD 3-Clause License](../../LICENSE), copyright (c) 2026 Sunneva N. Mariu. En release innehåller
också komponenter under egna licenser, bland dem AMD:s firmware: [docs/licenses.md](../licenses.md) listar dem. QEMU-enheten
i `emu/` är GPL-2.0-or-later och dess GOP-drivrutin BSD-2-Clause-Patent; ingen av dem ingår i en release.
