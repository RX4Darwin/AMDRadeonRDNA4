<div align="center">

[English](../../README.md) | [Français](README.fr.md) | [Español](README.es.md) | [Português](README.pt-BR.md) | [Deutsch](README.de.md) | [Dansk](README.da.md) | [Svenska](README.sv.md) | [Íslenska](README.is.md) | [Polski](README.pl.md) | [Türkçe](README.tr.md) | [العربية](README.ar.md) | [فارسی](README.fa.md) | [हिन्दी](README.hi.md) | [Русский](README.ru.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [조선말](README.ko-KP.md)

# AMDRadeonRDNA4

Innfæddur skjá- og grafíkrekill fyrir RDNA 4 á macOS

Studd skjákort:

Radeon RX 9060 | Radeon RX 9060 XT | Radeon RX 9070 | Radeon RX 9070 XT | Radeon RX 9070 GRE | Radeon AI PRO R9700

[![CI](https://img.shields.io/github/actions/workflow/status/RX4Darwin/AMDRadeonRDNA4/ci.yml?branch=next&label=CI)](https://github.com/RX4Darwin/AMDRadeonRDNA4/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/RX4Darwin/AMDRadeonRDNA4?color=yellow)](../../LICENSE)
[![Arch](https://img.shields.io/badge/arch-x86__64-blue)](#studd-skjákort)
[![GPU](https://img.shields.io/badge/GPU-AMD%20Radeon%20RDNA4-red?logo=amd&logoColor=white)](#studd-skjákort)
[![OS](https://img.shields.io/badge/OS-macOS-grey?logo=apple&logoColor=white)](#macos-útgáfur)
[![Issues](https://img.shields.io/github/issues/RX4Darwin/AMDRadeonRDNA4?color=yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/issues)
[![PRs](https://img.shields.io/badge/PRs-welcome-yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/pulls)
[![Release](https://img.shields.io/github/v/release/RX4Darwin/AMDRadeonRDNA4?color=orange)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases/latest)
[![Contributors](https://img.shields.io/github/contributors/RX4Darwin/AMDRadeonRDNA4?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/graphs/contributors)
[![Downloads](https://img.shields.io/github/downloads/RX4Darwin/AMDRadeonRDNA4/total?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases)
[![Stars](https://img.shields.io/github/stars/RX4Darwin/AMDRadeonRDNA4?style=flat)](https://github.com/RX4Darwin/AMDRadeonRDNA4/stargazers)

![Um þennan Mac: AMD Radeon RX 9070 XT 16 GB á macOS Tahoe 26.6.2](../images/about-this-mac.webp)

</div>

> Þetta er þýðing. Það er enska [README](../../README.md)-skráin sem gildir.

Rekill fyrir macOS fyrir AMD Radeon-skjákort með **RDNA 4** (Navi 48: RX 9070 XT, RX 9070, RX 9070 GRE, Radeon AI PRO R9700;
Navi 44: RX 9060 XT, RX 9060) á x86_64-Hackintosh-vélum. Hann er **Lilu-viðbót** sem OpenCore hleður inn (injects), smíðaður
gegn MacKernelSDK; hann má krosssmíða (cross-compile) á Apple Silicon og á Linux/WSL.

macOS hefur engan rekil fyrir RDNA 3 eða RDNA 4: AMD-stuðningur Apple nær aðeins til RDNA 2, og ekki er hægt að falsa auðkenni
Navi 48 svo að RDNA 2-rekill taki við því (spoofing), því skipanastraumar Navi 48 tilheyra annarri högun. AMDRadeonRDNA4 stýrir
kortinu sjálfur:

- **Skjáir**: allt að fjórir, á DisplayPort og HDMI, með skjáhömum skjásins, skiptum milli skjáhama, heittengingu
  (hot-plug), skjásvefni og kerfissvefni. Kextið forritar skjástýringuna (DCN 4.01) að fyrirmynd skjákjarna `amdgpu` (display
  core).
- **Metal, OpenGL og Vulkan** fyrir skjáborðið og forrit: rekillinn hefur með sér eigin Metal-rekil fyrir kortið, á eigin hraðli
  (accelerator), svo WindowServer setur skjámyndina saman á kortinu og Metal-, OpenGL- og Vulkan-forrit (í gegnum MoltenVK) teikna
  á því — sjálfgefið, án sýndar-GPU (smíðað með `make PVGPU=1`). Hálfsýndar-GPU-rekill macOS (paravirtual GPU) er áfram til
  staðar sem valkostur (`rdna4-accel=0 rdna4-pvgpu=1`).
- **Reiknivinnsla (compute)**: skipanaörgjörvi GFX12 (command processor), hringir hans, minnisstjórnun og keyrsluumhverfi fyrir
  gfx1201-reiknikjarna (kernels), skrifað frá grunni.

Útgáfurnar og hverju hver þeirra breytti eru í [CHANGELOG.md](../../CHANGELOG.md); greinar (branches), útgáfunúmer og útgáfur
(releases) í [CONTRIBUTING.md](../../CONTRIBUTING.md). Fram í október 2026 hét rekillinn RDNA4FB, og eldri annálaskrár bera það
nafn.

## Studd skjákort

| Skjákort | Kubbur | PCI-auðkenni (útgáfa) | Staða |
|---|---|---|---|
| <sub>Radeon RX 9070 XT</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC0`)</sub> | <sub>**Stutt.** Kortið sem allt er þróað og prófað á.</sub> |
| <sub>Radeon RX 9070</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC3`)</sub> | <sub>**Stutt, keyrt af notendum.** Skjáborðið á eigin hraðli rekilsins með Metal og OpenGL: Sequoia 15.8.2 með þremur 4K-skjáum (þátttakandi, PR 45, 61, 119, 125), Tahoe 26.7.3 með tveimur DisplayPort-skjáum og 5K-skjá á 240 Hz (issues #106, #124).</sub> |
| <sub>Radeon RX 9070 GRE</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC2`)</sub> | <sub>**Stutt, keyrt af notendum.** Á korti af útgáfu `0xC2` undir Tahoe 26.7.2 er skjáborðið sett saman á kortinu með Metal frá og með 0.4.0 (issue #10); undir Sequoia 15.8.3 keyrir hraðaða skjáborðið á 0.5.4, þar sem Weather.app stöðvast með villu (abort) þegar það þýðir reiknikjarna úr Metal Performance Shaders (issue #108, opið). Tilkynnt er um 48 reiknieiningar þess.</sub> |
| <sub>Radeon AI PRO R9700</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7551`</sub> | <sub>**Stutt, keyrt af þátttakanda.** Framsent (passthrough) til Sequoia 15.8.1 í Proxmox-sýndarvél: skjáborðið á eigin hraðli rekilsins í 3440x1440, Metal-leikir, skipti milli skjáhama og ræsiskjárinn á eigin endurnýjunartíðni (PR 46-49, 55, 56). Að halda minnisklukkunni fastri við stutt lóðrétt auðbil (vertical blank) og GFXOFF-vörnin fyrir sýndarvélar eru í PR 54 (opið). Ekki enn keyrt beint á vélbúnaði (bare metal).</sub> |
| <sub>Radeon RX 9060 XT</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590` (`0xC0`)</sub> | <sub>**Tilraunastig: aðeins keyrt af notendum.** Á RX 9060 XT 8 GB (Tahoe 26.6.2, tveir HDMI-skjáir, issue #34) keyrir öll gangsetningin (bring-up) og WindowServer setur skjámyndina saman á kortinu: Liquid Glass, Metal, HDMI á 144 og 240 Hz. Á RX 9060 XT 16 GB í vél með innbyggðum Intel-skjákjarna (iGPU) (Tahoe 26.7.2, issue #42) lýkur gangsetningunni en WindowServer stöðvast með villu meðan það setur upp skjáina (opið). RX 9060 XT annars notanda stýrir MSI MP243X á 75 og 100 Hz yfir DisplayPort (Tahoe 26.7.4, issue #127). Annað RX 9060 XT 16 GB keyrir með hröðun með 0.5.11 (issue #162). Kextið hefur með sér eigið fastbúnaðarsett kortsins (PSP 14.0.2, SMU 14.0.2, SDMA 7.0.0, GC 12.0.0), valið eftir GC-útgáfunni sem kortið gefur upp. Mælt á RX 9060 XT 16 GB undir Linux: sömu grunnvistföng gista (registers) og sama `GB_ADDR_CONFIG` og á RX 9070 XT, 2 shader-vélar (shader engines) og 32 reiknieiningar, skjáleiðir VBIOS þess (tvær DisplayPort, ein HDMI) þáttaðar af hýsilprófunum, og þríhyrnings- og litaþríhyrningsstraumar kextsins teiknast rétt; kextið fer einnig í gegnum öll stig gangsetningar í herminum með VBIOS og fastbúnaði þess korts (PR 17). Hér hefur kextið ekki verið keyrt á Navi 44-korti.</sub> |
| <sub>Radeon RX 9060</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590`</sub> | <sub>Eins og RX 9060 XT, óprófað; það er í bili nefnt og talið sem RX 9060 XT (32 reiknieiningar).</sub> |

Allt sem er ólíkt milli kortanna (stærð VRAM, shader-vélar, skjáleiðir, staðsetning reiknisafnsins (compute pool)) er lesið af
kortinu, ekki gefið fyrirfram (`src/kext/amdgpu/sku.hpp` geymir aðeins nöfnin og fjölda reiknieininga). Eitt kext ber fastbúnað beggja kubba
þegar bæði settin eru í `lib/linux-firmware/amdgpu/` (`tools/build/fetch-firmware.sh` sækir bæði); kort sem smíðin inniheldur
ekki fastbúnaðarsett fyrir stöðvast á fastbúnaðarstiginu með skilaboðum sem segja það.

Á RX 9060 XT undir Linux fraus vélin við `ODM_MEM_PWR_CTRL2` þegar gisti skjávélarinnar (display engine) voru lesin hvert á eftir
öðru (`tools/linux/linux-capture.sh`); kextið les það gisti aldrei, og nánar er sagt frá því í `docs/emu-linux.md`.

## macOS-útgáfur

| macOS | Staða |
|---|---|
| <sub>macOS 27 (x86_64-kjarni, t.d. Liberator)</sub> | <sub>**Ekki enn keyrt**. Kextið samþykkir Darwin 26; Lilu sjálft þarf `-lilubetaall` þar þangað til Lilu-útgáfa styður það.</sub> |
| <sub>**Tahoe 26.6.2**</sub> | <sub>**Prófað**: aðalprófunarkerfið. Allt í *Eiginleikum* keyrir hér, Metal, OpenGL og Vulkan meðtalin.</sub> |
| <sub>Tahoe 26.7.2 - 26.7.5</sub> | <sub>**Tilkynnt af notendum**: skjáborðið á hraðli rekilsins á RX 9070 XT-kortum (26.7.3, issues #23 og #40 og PR þátttakanda), RX 9070 (26.7.3, issues #106 og #124), RX 9070 GRE (26.7.2, issue #10); skjáir RX 9060 XT (26.7.4, issue #127) og gangsetning þess (26.7.2, issue #42). Ekki keyrt hér.</sub> |
| <sub>Tahoe 26.0 - 26.6.1, 26.8 og síðar</sub> | <sub>**Þarfnast prófunar.** Skjáirnir og reiknivinnslan ættu að keyra eins og á 26.6.2. OpenGL á kortinu þarf teiknara (renderer) Tahoe 26.6.2 (kextið plástrar hann við hleðslu; með öllum öðrum útgáfum helst OpenGL í hugbúnaði), og IOSurface-uppfletting rekilsins fylgir innri gerð IOSurface í 26.6.2.</sub> |
| <sub>**Sequoia 15.8.2**</sub> | <sub>**Prófað** af þátttakanda (Jan Claußen) á RX 9070: skjáborðið á eigin hraðli rekilsins með þremur 4K-skjáum (tveimur á bak við óvirk DP++-millistykki), heittenging og OpenGL-gluggar (kitty) á Metal-tæki rekilsins; rammataktur (frame pacing) fyrir GL-forrit (Mixxx), myndskeiðsbakgrunnurinn og vélbúnaðarmyndskeið (PR 45). Kerfissvefn er ekki nothæfur á þeirri vél (`rdna4-syssleep=0`).</sub> |
| <sub>Sequoia 15.8.1, 15.8.3</sub> | <sub>**Tilkynnt af notendum**: AI PRO R9700 framsent til 15.8.1 í Proxmox-sýndarvél (þátttakandi, PR 46-49, 54-56) og RX 9070 GRE á 15.8.3 (issue #108), bæði með skjáborðið á hraðli rekilsins. Ekki keyrt hér.</sub> |
| <sub>Sequoia 15.0 - 15.7</sub> | <sub>**Þarfnast prófunar.**</sub> |
| <sub>Sonoma 14, Ventura 13, Monterey 12</sub> | <sub>**Þarfnast prófunar.** Kextið er smíðað fyrir macOS 11 og síðar, en ekkert af því hefur verið keyrt á þessum útgáfum.</sub> |
| <sub>**Big Sur 11.6.6 / 11.7.10**</sub> | <sub>**Prófað** fyrir skjáina (tveir skjáir, skipti milli skjáhama, heittenging, skjásvefn) og reiknivinnslu, fram í október 2026. Metal og hraðall rekilsins voru aldrei keyrð á því.</sub> |

Lilu **1.7.1 eða nýrra** þarf á macOS 26 (eldra Lilu slekkur á sjálfu sér þar).

## Eiginleikar

### Skjáir

- Skjárinn sem fastbúnaðurinn (GOP) kveikti á er tekinn yfir án blikks eða endurstillingar: EDID hans er lesið yfir DisplayPort
  AUX eða HDMI DDC, skjáhamir hans boðnir macOS og skjárinn nefndur með nafni í Kerfisstillingum.
- **Skipti milli skjáhama** á DisplayPort og HDMI, úr EDID-skjáhömum skjásins: HDMI upp í 600 MHz (HDMI 2.0, með ruglun
  (scrambling), fyrir skjá sem gefur upp SCDC), DisplayPort með tenginguna (link) endurþjálfaða af kextinu fyrir skjáhami umfram
  það sem fastbúnaðurinn þjálfaði (2560x1440 á 144 Hz, 3840x2160 á 60 Hz). Háar endurnýjunartíðnir (1920x1080 á 120 og 144 Hz).
  Fyrir ræsiskjá á fyrsta DisplayPort-tengi kortsins reiknar kext-inn sjálfur tímasetningar skjávélarinnar, fyrir hvaða skjáham
  sem er upp að 3840x2160 og 1080 MHz pixlaklukku.
- **Fleiri skjáir**: allt að þrír auk ræsiskjásins (`rdna4-heads`), tveir prófaðir í einu. Kextið kveikir sjálft á aukapípunum
  (pipes), með gistaröðum sem eru búnar til úr DCN 4.01-kóða Linux sjálfs: HDMI á hvoru HDMI-tenginu sem er, DisplayPort með eigin
  tengiþjálfun kextsins (link training) (`rdna4-head2dp=1`), HDMI-skjáir á bak við óvirk DP++-millistykki.
- **Heittenging** seinni skjásins: þegar hann er tekinn úr sambandi aftengir macOS hann, og þegar honum er stungið aftur í
  samband kviknar á honum aftur, líka þegar hann er færður í hitt HDMI-tengið. Á Tahoe þarf skjárinn að vera tengdur við ræsingu
  ([Þekkt vandamál](#þekkt-vandamál)).
- **HiDPI og skalaðir skjáhamir**, stærri en skjárinn („lítur út eins og 2560x1440“ á 4K-skjá), skalaðir á kortinu.
- **Vélbúnaðarbendill** á hverjum skjá, HiDPI meðtalið (WindowServer endurteiknar þá ekkert þegar bendillinn hreyfist).
- **Breytileg endurnýjunartíðni (FreeSync)** á DisplayPort-skjáum sem styðja hana (48-144 Hz á báðum skjáum prófunarvélarinnar),
  á hæstu endurnýjunartíðnum skjásins, líka með HDR á.
- **HDR** á DisplayPort-ræsiskjá þar sem EDID styður HDR10: macOS býður það í stillingunum Skjáir, og skjárinn fær HDR-lýsigögnin
  (PQ) og BT.2020 með 10 bitum á hvern litþátt, líka í HiDPI-stærðunum „lítur út eins og“ (á 60 Hz og hæstu endurnýjunartíðni
  skjásins: teiknað í tvöfaldri stærð og skalað niður, skarpt). HDR í stærð undir 4K skjásins keyrir á 4K-skjáham hans með sömu
  endurnýjunartíðni, skalað upp (mýkra).
- **Hljóð yfir DisplayPort**: hver DisplayPort-skjár er hljóðúttak, sett upp út frá hans eigin EDID, í gegnum GPU-hljóðrekil Apple
  sjálfs.
- **Skjásvefn og kerfissvefn**: skjáirnir sofna og vakna; kerfið sefur og vaknar og skjáborðið birtist aftur á hverjum skjá
  nokkrum sekúndum eftir að ýtt er á takka (kortið er gangsett aftur frá grunni eftir að það missir straum).
- **Kaldræsing**: skjávélina má ræsa með eigin skjáfastbúnaði kextsins og kveikja á henni frá grunni, jafnvel eftir endurstillingu
  kortsins (`rdna4-dmubload`, `rdna4-dcninit`, `rdna4-coldboot`).

### Metal

Rekillinn hefur eigin Metal-rekil fyrir kortið: Metal-viðbót (`AMDRadeonRDNA4MTLDriver.bundle`) sem Metal.framework frá Apple
hleður inn, og hún keyrir á eigin hraðli og eigin skipanasendingu (command submission) rekilsins — Metal innfætt, án sýndar-GPU.
WindowServer og forrit nota hann sjálfgefið (`src/kext/common/trial.cpp`; `rdna4-accel`, `rdna4-nativews`). Shaderar berast sem AIR frá Apple
og hjálparforrit þýðir þá yfir í gfx1201 (`src/gpubundle/helpers/air2amdgpu/air2amdgpu.cpp`, LLVM).

- Skjáborðið: WindowServer setur skjámyndina saman á kortinu og skjávél kortsins sendir hana út á skjáinn. Innskráningarglugginn,
  Dokkan, Liquid Glass með móðukennda glerinu, gluggar forrita, hreyfanlegu skjáborðsmyndirnar.
- Reiknivinnsla (líka óbeinar sendingar, indirect dispatches) og blit-afritanir; teikningar af öllum gerðum (indexed,
  instanced, óbeinar, primitive restart), hnútalýsingar (vertex descriptors, líka með breytilegum skrefum), allt að átta
  litaviðhengi (colour attachments), blöndun (líka dual-source blending), dýptar- og stencil-prófanir, 2x, 4x og 8x
  fjölsýnataka (multisampling), sRGB, áferðir (textures) með mip-stigum, áferðarsýnir og -fylki, þrívíðar áferðir,
  IOSurfaces.
- **Geislarakning**: hröðunarformgerðir (acceleration structures, fyrir þríhyrninga, afmörkunarkassa, ferla og tilvik),
  geislafyrirspurnir (ray queries) og skurðföll (intersection functions) í shaderum, á geislahröðlum kortsins —
  geislaraktir skuggar MetalQuake.
- Þrívíddarleikir: MetalQuake með HDR á 4K-skjá á um 160 römmum á sekúndu.
- Mesh- og object-skyggingarforrit, tessellation, fallabendar, kvik söfn (dynamic libraries), binary archives, indirect
  command buffers (kóðaðir af örgjörvanum eða skyggingarforriti), occlusion queries, raster order groups, placement
  heaps, 8x MSAA, BC-þjappaðar áferðir og tímastimplar GPU.
- WebGL í Safari og Chrome (GPU-ferli Safari í sandkassa fær að hlaða knippið (bundle) inn þökk sé `rdna4-webkitgpu`, sem er
  sjálfgefið á).
- `tools/metal/m1/mtlprobe.m` prófar þetta (`mtlprobe all`).

**Hálfsýndar-GPU Apple** (sjálfgefið fyrir 0.4.0; nú `rdna4-accel=0 rdna4-pvgpu=1`) er áfram til staðar sem valkostur: macOS kemur
með Metal-rekil fyrir hálfsýndar-GPU sýndarvéla sinna (`AppleParavirtGPU`), og með `make PVGPU=1` leikur kextið hýsil hans á
kortinu (`src/kext/pvgpu/pvgpu.cpp`) og keyrir skipanastraum Apple á RX 9070. Hann styður hvorki geislarakningu, Metal heaps, argument buffers
né indirect command buffers, og leyfir shaderum mest 16 áferðir á hvert stig, svo sum forrit (WebGL Chrome í gegnum Dawn) keyra
ekki á honum.

### OpenGL

OpenGL 4.1 í macOS keyrir á Metal (`AppleMetalOpenGLRenderer`), og þar með á kortinu í gegnum Metal-tæki rekilsins
(`rdna4-accelgl`, sjálfgefið á), svo OpenGL-forrit teikna óbreytt á kortinu: kitty, Mixxx, Sublime Text. Aðeins með teiknara Tahoe
26.6.2 (kextið plástrar hann við hleðslu).

### Vulkan

- **Í gegnum MoltenVK** á Metal: Vulkan-forrit og -leikir keyra eins og á hvaða Mac sem er. Eigið Metal-tæki rekilsins
  hefur Metal argument buffers, svo MoltenVK keyrir óbreytt á því; á hálfsýndarrekli Apple (sem vantar þá) slekkur
  `src/gpubundle/vulkan/moltenvk/install.sh` (einu sinni fyrir hvern notanda) á þeim.
- **RADV**, Vulkan-rekill Mesa, smíðaður fyrir macOS (`make mesa`, `src/gpubundle/vulkan/`): Vulkan á kortinu án Metal,
  í gluggum (`VK_EXT_metal_surface`), allt að sex forrit í einu. Forrit sem nota hleðsluforrit Khronos (loader) finna
  hann í gegnum lýsiskrána (manifest) í rekilsknippinu (sjá neðar); `src/gpubundle/vulkan/radv-app.sh` býr til afrit af
  forriti sem smíðað er gegn MoltenVK og keyrir afritið á RADV.

### Myndskeið

Myndskeiðavél kortsins (VCN 5.0) og JPEG-afkóðari þess, í gegnum Vulkan Video í RADV:

- **Afkóðun fyrir myndskeið macOS sjálfs** (VideoToolbox: QuickTime Player, Safari, forskoðanir í Myndum): H.264, HEVC (Main, Main
  10, HEIC-myndir), VP9 (8 og 10 bitar) og AV1 (8 og 10 bitar), upp í 4K, og motion JPEG.
- **Kóðun** í gegnum eigin vélbúnaðarkóðara VideoToolbox („Apple H.264 (HW)“, „Apple HEVC (HW)“) og eigin AV1-kóðara rekilsins
  (8 bita 4:2:0, um 500 fps í 1080p), svo AVFoundation-útflutningur og forrit sem biðja um vélbúnaðarkóðun nota kortið.
  Skjáupptökur (Skjámynd-tækjastikan, QuickTime, `screencapture -v`) eru líka kóðaðar á kortinu.
- `ffmpeg -hwaccel vulkan` afkóðar og kóðar á kortinu í gegnum RADV.

Sjálfgefið á; `rdna4-vcn=0` lætur myndskeiðavélina vera slökkta, `rdna4-gva=0` heldur myndskeiðum macOS sjálfs í hugbúnaði. Nánar í
`docs/vcn-plan.md` og `docs/jpeg-plan.md`.

### Uppskölun og leikjastillingar

- **MetalFX** á kortinu: rúmlegi uppskalari þess (spatial) sem AMD FSR 1 og tímaháði uppskalari þess (temporal) sem AMD FSR 3.1
  (MetalFX-stillingar Quake II og MetalQuake).
- Í Tweaks-flipa [RDNA4 Gadget](#rdna4-gadget): **Super Resolution** (FSR 1 fyrir leiki sem teiknaðir eru undir stærð skjásins, með teiknikvarða),
  **Anti-Lag** (Anti-Lag 2 fyrir Vulkan-leiki sem hafa það innbyggt).

### Verkröðun

Grafíkvinna hvers forrits fer í eigin vélbúnaðarbiðröð, sem MES-fastbúnaður kortsins raðar niður (schedules) (`rdna4-mes`,
sjálfgefið á; `rdna4-mes=0` setur öll forrit á sama grafíkhringinn (ring) eins og áður). Biðröð WindowServer er höfð stutt
(`rdna4-mesdepth=1`), svo rammi forrits bíður ekki á eftir mörgum römmum WindowServer. Vulkan-forrit (RADV) hefur aðeins eina
sendingu í einu á grafíkhringnum (`rdna4-n48ndepth=1`), svo skjáborðið bíður ekki á eftir biðröð leiks; `sudo
sysctl debug.rdna4_n48nmes=1` (eða `rdna4-n48nmes`) gefur Vulkan-forritum eigin MES-biðraðir í staðinn, til prófunar.
`tools/rig/gpu-timeline.py` skráir hvað keyrði á kortinu og hvenær.

### Reiknivinnsla

`rdna4-run` og `librdna4` keyra gfx1201-reiknikjarna (eins og clang smíðar þá) á kortinu úr forritum sem keyrð eru sem root:
biðminni (buffers) í VRAM, DMA-flutningar, þrívíð sending (3-D dispatch), hver biðlari í eigin vistfangarými. SGEMM á 10-12
TFLOPS, fylkjaeiningarnar (WMMA) á 99 TFLOPS í FP16. Sjá *Keyrsluumhverfi fyrir reiknivinnslu* hér að neðan.

### Vélnám (MLX)

**Á tilraunastigi, frá 0.5.10.** [MLX](https://github.com/ml-explore/mlx) frá Apple, byggt fyrir x86_64 með Metal-bakendann virkan
(ein lína í `CMakeLists.txt`), keyrir á Metal-tæki rekilsins. Allar 72 aðgerðirnar sem `test/mlx-ops.cpp` prófar gefa réttar
niðurstöður og slembitölur (`mx.random`) virka. 4096x4096 fylkjamargföldun keyrir á um 28 TFLOPS í FP32 og, á fylkjaeiningum
kortsins, á 124 TFLOPS í FP16.

BF16 notar líka fylkjaeiningarnar og skammtaðar (quantized) fylkjamargfaldanir eru meðal aðgerðanna sem eru prófaðar. Hingað til
hafa aðeins stakar aðgerðir verið prófaðar, ekki heilt líkan á borð við mállíkan.

### Orkustjórnun

- Orkustjórnunarfastbúnaðurinn keyrir eiginleika sína: grafíkklukkan fylgir álaginu (3,2 GHz undir álagi, um 250 MHz í
  lausagangi), skjáklukkunum er haldið við það sem skjáirnir þurfa.
- Skynjarar: hiti, afl, klukkur og virkni (`rdna4-run sensors`), líka í `PerformanceStatistics` hraðalsins undir lyklunum sem
  AMD-reklar Apple nota, svo GPU-saga Activity Monitor, AMD Power Gadget og iStat lesa þá.
- **GFXOFF**: grafíkhlutinn slekkur á sér þegar hann hefur verið aðgerðalaus í 100 ms (um 3 W minna meðan myndin er kyrr;
  `rdna4-gfxoff=0` slekkur á þessu), líka meðan MES raðar biðröðum forritanna (`sudo sysctl debug.rdna4_mesgfxoff=0` heldur honum
  þá í gangi). Meðan forrit (ekki WindowServer) vinnur helst hann í gangi: í 250 ms eftir teikningu og 2 s eftir reiknisendingu
  (`debug.rdna4_gfxoff_gfx_ms`, `debug.rdna4_gfxoff_ms`), og reiknivinna biður orkustjórnunarfastbúnaðinn um COMPUTE-snið hans
  (`debug.rdna4_workload`). Minnisklukkan lagar sig að álaginu líka meðan skjáir eru í gangi.
- **Viftustýring**: eigin kúrfa kortsins eða sérsniðin fimm punkta kúrfa, núll snúningar (zero RPM) meðtaldir
  ([RDNA4 Gadget](#rdna4-gadget)).
- Varanlegar stillingar: `sudo sysctl debug.rdna4_settings="on rdna4-gfxcap=2000"` (NVRAM-breytan `rdna4-settings`), teknar upp
  við hverja ræsingu en víkja fyrir ræsibreytu með sama nafni, fyrir `rdna4-pvcursor`, `rdna4-accelgl`, `rdna4-head2dp`,
  `rdna4-pvfast`, `rdna4-hotplug` og `rdna4-gfxcap`. Ræsing sem endist ekki í tvær mínútur slekkur á þeim.

## RDNA4 Gadget

<div align="center">

![RDNA4 Gadget: mæligildin í valmyndastikunni og fliparnir Driver, Tweaks, Fans og Gadget](../images/gadget.gif)

</div>

Valmyndastikuforrit fyrir kortið og rekilinn. Uppsetningarforritið setur `RDNA4Gadget.app` í /Applications; `make gadget` smíðar
það úr `src/gadget`. Það þarf macOS 13 eða nýrra.

- **Mæligildi**: hiti kortsins, og afl þess ef óskað er, í valmyndastikunni. Smellur sýnir heitasta punktinn (hotspot), GPU- og
  minnisklukkuna, álagið, viftuna og skjáminnið sem er í notkun, með línuritum yfir hita og afl síðustu tveggja mínútna.
- **Driver**: uppsetta útgáfan við hlið þeirrar nýjustu, með tilkynningu þegar ný kemur út. Flipinn setur rekilinn upp, uppfærir
  hann og fjarlægir: kextið fer inn á EFI-svæðið sem OpenCore ræsti af, og gamla `config.plist` er geymd sem leiðin til baka.
  Prófunarútgáfur eru aðeins boðnar ef beðið er um þær.
- **Tweaks**: Super Resolution (AMD FSR 1) með teiknikvarða og skerpu, MetalFX í gegnum AMD FSR, FSR 4 fyrir Windows-leiki undir
  Wine, Anti-Lag og Anti-Lag 2.
- **Fans**: eigin viftukúrfa kortsins eða sérsniðin fimm punkta kúrfa, og hvort viftan stöðvast þegar kortið er svalt (zero RPM).
- **Aðrar GPU-viðbætur**: SMC-lyklar (`TGDD`, `TG0P`, ...) GPU-viðbótar fyrir VirtualSMC eru sýndir þar sem slík viðbót er til
  staðar.
- **Tungumál**: forritið fylgir tungumáli macOS, á sömu 18 tungumálum og þessi README-skrá.

## Uppsetning

Frá og með 0.6.0 sér uppsetningarforritið um allt, líka EFI-svæðið:

1. Hafðu **Lilu 1.7.1 eða nýrra** virkt í `Kernel → Add` og stilltu `csr-active-config`, `SecureBootModel` og BIOS
   eins og undir [OpenCore-stillingar](#opencore-stillingar): uppsetningarforritið varar við þeim tveimur fyrstu og
   breytir hvorugu. Geymdu afrit af EFI-svæðinu sem þú veist að virkar á USB-lykli.
2. Opnaðu `AMDRadeonRDNA4-<version>.dmg` og pakkann í honum. Hann er ekki undirritaður, svo macOS hafnar honum í
   fyrsta sinn: farðu í **System Settings → Privacy & Security** og smelltu á **Open Anyway**. Eða í Terminal: `sudo
   installer -pkg AMDRadeonRDNA4-<version>.pkg -target /`.
3. Það finnur EFI-svæðið sem OpenCore ræsti af, tengir það, afritar kextið þangað, bætir því við í `config.plist` á
   eftir Lilu, slekkur á öðrum skjákorta-kextum og stillir `boot-args`, `NVRAM → Delete` og `ResizeAppleGpuBars`.
   Gamla `config.plist` og kextið geymast í `EFI/rdna4-backups`. Ef það er ekki hægt á öruggan hátt (ekkert Lilu,
   vault, OpenCore á tveimur svæðum) segir það hvers vegna og breytir engu.
4. Endurræstu.

### Handvirkt

1. Notaðu **Lilu 1.7.1 eða nýrra**.
2. Afritaðu `AMDRadeonRDNA4.kext` (úr útgáfu, eða `Build/AMDRadeonRDNA4-<version>-RELEASE/`) í `EFI/OC/Kexts/` og bættu við færslu
   í `Kernel → Add` **á eftir Lilu**:

   | Lykill | Gildi |
   |-----|-------|
   | `BundlePath` | `AMDRadeonRDNA4.kext` |
   | `ExecutablePath` | `Contents/MacOS/AMDRadeonRDNA4` |
   | `PlistPath` | `Contents/Info.plist` |
   | `Arch` | `x86_64` |
   | `Enabled` | `true` |

   Engin kóðaundirritun, SIP-breyting eða samþykki kexts kemur við sögu: OpenCore hleður því inn í ræsisafnið (boot collection)
   eins og Lilu sjálfu.
3. Slökktu á öðrum GPU-kextum (WhateverGreen) svo að ekkert annað taki kortið.
4. *(Valfrjálst)* Heildarafrit af 2 MiB flassminni kortsins sem `ATY,bin_image` undir PciRoot-slóð GPU-sins í `DeviceProperties`.
   Án þess les rekillinn IP discovery úr VRAM og VBIOS úr PCI expansion ROM (`Discovery,Source` í ioreg segir hvort er notað).
5. **Slakaðu á SIP og AMFI** svo macOS hlaði inn notendasvæðisknippi rekilsins. Kextið og knippið eru undirrituð ad hoc, ekki af
   Apple, og knippið er í `/Library/GPUBundles` (eina staðnum sem Metal hleður inn rekil frá þriðja aðila úr), svo tvær
   tilslakanir þarf — þær sömu og allir sambærilegir reklar (þar á meðal NVIDIA-rekill nullmoth) þurfa:
   - **Filesystem Protections af** í `csr-active-config` (biti `0x2`). Kerfisforrit frá Apple (platform binary) eins og
     WindowServer varpar (map) ekki forritasafni sem er ekki frá Apple meðan þær eru á, og það er þetta sem lætur
     `amfi_get_out_of_my_way` virka yfirhöfuð; ekki er hægt að komast fram hjá því úr kextinu (prófað rækilega á Tahoe 26.6.2).
     Hackintosh keyrir þegar með undirritun kexta af (biti `0x1`), svo `csr-active-config = 03000000` er venjulega lágmarkið
     (rekill nullmoth notar lausara gildið `0A430000`).
   - **AMFI slakað** svo ad hoc-undirritanirnar séu samþykktar, með öðru af þessu:
     - `amfi_get_out_of_my_way=0x1` í `boot-args` (einfaldast, það sem aðalprófunarkerfið notar), eða
     - [`AMFIPass.kext`](https://github.com/dortania/OpenCore-Legacy-Patcher/blob/main/payloads/Kexts/Acidanthera/AMFIPass-v1.4.1-RELEASE.zip)
       í `Kernel → Add` á eftir Lilu — það heldur library validation AMFI virku fyrir restina af kerfinu. Á macOS sem er nýrra en
       smíði kextsins þekkir (Tahoe þarf þetta með v1.4.1), bættu `-amfipassbeta` við `boot-args`.
6. Settu upp notendarýmisrekilinn (Metal, OpenGL, Vulkan) úr `AMDRadeonRDNA4-<version>.pkg` úr **sömu útgáfu** og
   kextið, með ekkert hak við **Kernel extension** undir **Sérsníða**, og endurræstu svo. Hvað hann setur upp: [Metal,
   OpenGL og Vulkan](#metal-opengl-og-vulkan).

Geymdu þekkt, virkt afrit af EFI-svæðinu þínu á USB-lykli meðan þú prófar. `rdna4-off=1` slekkur á viðbótinni og `-liluoff` á öllum
Lilu-viðbótum; macOS keyrir þá sitt staðlaða rammabiðminni (framebuffer).

### OpenCore-stillingar

**Settu upp macOS fyrst**, með kextið óvirkt eða með `rdna4-off=1`. Uppsetningarforrit macOS og Recovery hafa ekki Metal-rekilinn
úr pakkanum. Virkjaðu svo kextið og settu pakkann upp.

| Stilling | Gildi | Ástæða |
|---|---|---|
| Lilu | 1.7.1 eða nýrra, í `Kernel → Add` á undan þessu kexti | Eldra Lilu slekkur á sjálfu sér á macOS 26 |
| Aðrir GPU-kextar | WhateverGreen, NootRX og eldri afrit af þessum rekli óvirk, ræsibreytur þeirra fjarlægðar | Aðeins einn rekill getur tekið kortið |
| `Misc → Security → SecureBootModel` | `Disabled` | Apple Secure Boot hafnar kextum sem Apple undirritaði ekki |
| `csr-active-config` | `03000000` eða lausara | Biti `0x2` leyfir WindowServer að hlaða inn Metal-reklinum |
| `boot-args` | `amfi_get_out_of_my_way=0x1` (eða AMFIPass), engir gamlir `rdna4-*`-valkostir | Sjálfgefnu gildin þurfa enga rekilsvalkosti |
| `NVRAM → Delete → 7C436110-AB2A-4BBB-A880-FE41995C9F82` | skráðu `boot-args` og `csr-active-config` | Annars heldur OpenCore geymda gildinu og skráir `ignored, exists` í annál |
| BIOS | Above 4G Decoding á, CSM af | Gluggar kortsins (apertures) þurfa það |
| Resizable BAR | Á eða af í BIOS. Þegar það er á: `Booter → Quirks → ResizeAppleGpuBars` = `-1` (full 16 GiB) á macOS 26.5, 26.6 og 26.7.3, `10` (1 GiB) á öðrum útgáfum; `0` gefur 256 MiB | PCI-rekill Apple takmarkar BAR við 1 GiB; kextið lyftir því þaki á macOS 26.5, 26.6 og 26.7.3 (`rdna4-rebar=0` lætur það vera). Annars staðar verður ekkert skjáborð með `-1` og Resizable BAR á. Með fullu BAR eru upphleðslubiðminni (upload buffers) í VRAM. 256 MiB, 1 GiB og 16 GiB eru prófuð |
| USB | Portakort (port map) (á Tahoe USBToolBox 1.2.0 eða nýrra) | Án þess virka lyklaborð og mús hugsanlega alls ekki |
| Kerfissvefn | Ef USB vekur ekki vélina: USBWakeFixup og `SSDT-USBW` fyrir GPE móðurborðsins þíns | Sum móðurborð vekja USB í gegnum GPE sem ekkert tekur að sér (GPE 8 á aðalprófunarkerfinu) |

`tools/package/efi.sh` (líka í `Contents/Resources` rekilsknippisins) er það sem uppsetningarforritið keyrir. Það
finnur og tengir EFI-svæðið sem OpenCore ræsti af, beitir kext-, ræsibreytu-, `NVRAM → Delete`- og
`ResizeAppleGpuBars`-hlutum þessarar töflu á það og geymir öryggisafrit; `--efi /Volumes/EFI` tilgreinir í staðinn
svæði sem er þegar tengt. Það greinir frá SIP og Secure Boot án þess að breyta þeim. Haltu samt USB-afritinu þínu og
prófaðu það fyrst með `--dry-run`:

```bash
sudo sh tools/package/efi.sh install --kext AMDRadeonRDNA4.kext --dry-run
```

Athugaðu stillingaskrá án þess að breyta henni:

```bash
sudo sh tools/package/efi.sh check
```

Farðu aftur í `config.plist` og kextið frá því fyrir síðustu uppsetningu:

```bash
sudo sh tools/package/efi.sh remove
```

### Uppfærsla frá 0.3.3

0.4.0 þarf engar ræsibreytur: það sem 0.3 bað um er innbyggt, og skjáborð þess er nú á eigin hraðli rekilsins (`rdna4-accel=4`),
ekki á hálfsýndar-GPU Apple. **Fjarlægðu ræsibreytur rekilsins frá 0.3** úr `boot-args` í `config.plist`
(`NVRAM → Add → 7C436110-AB2A-4BBB-A880-FE41995C9F82`), og hafðu `boot-args` áfram skráð undir `NVRAM → Delete` fyrir það GUID
(eða endurstilltu NVRAM) svo nýja gildið sé notað. Sérstaklega:

- `rdna4-pvgpu=1`: ef það er skilið eftir kemur það hálfsýndar-GPU Apple upp við hlið innfædda skjáborðsins.
- `rdna4-compute=7`, `rdna4-gfx=2`, `rdna4-vm=1`, `rdna4-vmshared=…`, `rdna4-pvgpu-disp=…`, `rdna4-pvgpu-delay=…`, `rdna4-pvfast=1`,
  `rdna4-pvgl=…`, `rdna4-accel=4`, `rdna4-nativews=…`, `rdna4-dmubload=1`, `rdna4-dcninit=1`, `rdna4-head2dp=1`,
  `rdna4-syssleep=1`: nú sjálfgefin gildi.

Haltu aðeins ræsibreytu sem breytir sjálfgefnu gildi viljandi ([Ræsibreytur](#ræsibreytur)), og þeim sem tilheyra ekki reklinum
(`amfi_get_out_of_my_way=0x1`, ræsibreytum Lilu). Settu svo upp kextið og pakkann úr sömu útgáfu (skref 6 hér að ofan kemur í stað
uppsetningarskrifta 0.3 fyrir hvern hluta) og endurræstu.

0.4.0 kemur líka með Metal-knippið í `/Library/GPUBundles`, sem 0.3.3 hafði ekki, svo **slaka þarf á SIP og AMFI eins og í skrefi 5
hér að ofan** jafnvel þótt 0.3.3 hafi keyrt án þess. Án þess nær ræsingin notendasvæðinu og fer svo í lykkju með
`disallowing unsupported code signature page shift` og `unable to create a validated cs_blob object`: þar er WindowServer að hafna
knippinu, ekki rekillinn að hrynja.

### Metal, OpenGL og Vulkan

`AMDRadeonRDNA4-<version>.pkg` (skref 6 hér að ofan) fylgir hverri útgáfu; til að smíða hann: `make PVGPU=1 all metal-helper mesa
package` (shader-þýðandinn smíðar LLVM fyrir x86_64 í `Build/llvm` í fyrsta sinn, sem tekur sinn tíma). Í **Sérsníða**-glugga
uppsetningarforritsins má sleppa ræsiannálunum og Vulkan. Hann setur upp:

| Val | Hvað |
|--------|------|
| Kernel extension (kextið) | kextið og stillingar þess á EFI-svæðinu; taktu hakið af til að sjá um EFI-svæðið handvirkt |
| Metal-rekill (nauðsynlegur) | rekilsknippið hér að neðan; LaunchDaemons `org.rdna4.air2amdgpu` (shader-þýðandinn fyrir WindowServer, annáll `/var/log/rdna4-air2amdgpu.log`) og `org.rdna4.iop` (setur CoreDisplay upp fyrir hverja ræsingu, annáll `/var/log/rdna4-iop.log`); `/usr/local/bin/rdna4-run` |
| Ræsiannálar | LaunchDaemon `org.rdna4.logd`: kjarnaannáll hverrar ræsingar í `/var/log/rdna4` |
| Vulkan (RADV) | lýsiskrá RADV í `/usr/local/share/vulkan/icd.d`, þar sem Vulkan-hleðsluforrit Khronos leitar |

Hann kemur í stað þess sem skriftur 0.3 fyrir hvern hluta settu upp. Til að fjarlægja hann:
`sudo sh /Library/GPUBundles/AMDRadeonRDNA4MTLDriver.bundle/Contents/Resources/uninstall.sh` (það slekkur fyrst á kextinu á EFI-svæðinu).

Notendasvæðisrekillinn er eitt knippi, `AMDRadeonRDNA4MTLDriver.bundle`, sett upp í `/Library/GPUBundles`, eina staðnum sem Metal
hleður inn rekil frá þriðja aðila úr:

| Í `Contents/` | Hvað |
|----------------|------|
| `MacOS/AMDRadeonRDNA4MTLDriver` | Metal-rekillinn; kextið vísar Metal á hann (`MetalPluginName`) |
| `Frameworks/AMDRadeonRDNA4.framework` | `librdna4`, keyrsluumhverfisbiðlari kextsins, með hausskrám sínum og kext-ABI-inu sem hann var smíðaður fyrir |
| `Frameworks/libvulkan_radeon.dylib` | RADV; `Resources/radeon_icd.json` er lýsiskrá hans fyrir Vulkan-hleðsluforrit Khronos |
| `Helpers/` | shader-þýðandinn `air2amdgpu`, `rdna4-run`, `rdna4-iop`, `rdna4-logd`, `rdna4-fan-apply` |
| `PlugIns/RDNA4VideoDecoders.bundle` | myndskeiðaafkóðararnir sem VideoToolbox hleður |

Allt helst inni í knippinu: sandkassi WindowServer leyfir því ekki að varpa forritasöfnum úr `/Library/Frameworks`. Metal hleður
knippi úr `/Library/GPUBundles` aðeins þegar skráakerfisvörn SIP er af (`csr-active-config` biti 1). Kextið og knippið verða að
koma úr sömu útgáfu (0.4.0 endurnefndi knippið úr `AMDRadeonRDNA4Metal.bundle`).

Við þróun skiptir `sudo src/gpubundle/install.sh <bundle>` aðeins rekilsknippinu út fyrir knippi úr smíði.

Engar ræsibreytur þarf: sjálfgefin gildi rekilsins (`src/kext/common/trial.cpp`) eru hraðaða skjáborðið, WindowServer og Metal á eigin hraðli
rekilsins. Fyrir hálfsýndar-GPU Apple á kortinu í staðinn (skjáborðið fyrir 0.4.0), stilltu `rdna4-accel=0 rdna4-pvgpu=1`.

## Ræsibreytur

Allar án bandstriks í byrjun (`name=1`). Eiginleikarnir hér að ofan eru sjálfgefið á; þessar breytur slökkva á þeim eða breyta þeim
(`=0` slekkur á hvaða sjálfgefna eiginleika sem er).

| Ræsibreyta | Áhrif |
|----------|--------|
| `rdna4-off=1` | Viðbótin krækir (hooks) í ekkert og ræsir ekkert, ekki einu sinni annálinn sinn; macOS keyrir sitt staðlaða rammabiðminni. |
| `rdna4-modeset=0` | Aðeins ræsiskjáhamurinn; engin skipti milli skjáhama. |
| `rdna4-head2=0` | Engir skjáir við hlið ræsiskjásins. |
| `rdna4-heads=<n>` | Hve margir skjáir við hlið ræsiskjásins (1-3; sjálfgefið einn á hvert tengi). |
| `rdna4-head2dp=0` | Engir DisplayPort-skjáir við hlið ræsiskjásins (skjár sem tengdur er eftir ræsingu fær engan hraðaðan skjá). |
| `rdna4-hotplug=0` | Engin heittenging seinni skjásins (`1`: aðeins skrá pinna hans í annál). |
| `rdna4-syssleep=0` | macOS hafnar kerfissvefni (eins og fyrir hvert óstutt kort). |
| `rdna4-vrr=0` | Engin breytileg endurnýjunartíðni (FreeSync), og þar með ekkert HDR (macOS þarf tímasetningarbilið sem hún gefur). |
| `rdna4-hdr=0` | Engir HDR-skjáhamir. |
| `rdna4-audio=0` | Ekkert hljóð yfir DisplayPort (hljóðvirkni kortsins látin macOS eftir). |
| `rdna4-gfxoff=0` | Ekki er slökkt á grafíkhlutanum í lausagangi (GFXOFF, um 3 W minna meðan myndin er kyrr). |
| `rdna4-hdcp=0` | Ekkert HDCP: tengingin við DisplayPort-skjái er ekki dulkóðuð. |
| `rdna4-nosleep=1` | Skjásvefn gerir ekkert (skjárinn helst á). |
| `rdna4-rot180=1` | Lesa skjáúttak (scanout) ræsiskjásins snúið um 180 gráður (HUBP `DCSURF_SURFACE_CONFIG.ROTATION_ANGLE`) og spegla vélbúnaðarbendilinn með, fyrir skjá sem er festur á hvolfi (sjálfgefið af; `sysctl debug.rdna4_rot180=0/1` skiptir um meðan kerfið keyrir). |
| `rdna4-noedid=1` | EDID ekki lesið (fyrir skjá sem hegðar sér illa á DDC). |
| `rdna4-boot4k=0` | HDMI-ræsiskjár á bak við óvirkt DP++-millistykki helst í því sem fastbúnaðurinn kveikti á. |
| `rdna4-accelbare=<0,1>` | Hvort WindowServer eru sýnd rammabiðminni rekilsins án skjás (`0`, sjálfgefið fyrir Tahoe: skjár sem er tengdur síðar birtist) eða ekki (`1`, sjálfgefið á Tahoe). |
| `rdna4-hpdmask=<bits>` | Heittengingarpinnar sem teljast lágir (biti 0 HPD1), líka `sysctl debug.rdna4_hpdmask`: skjár tekinn úr sambandi og tengdur aftur án þess að snerta snúruna, til að prófa heittengingu. |
| `rdna4-dpdual-khz=<kHz>` | TMDS-klukkan sem óvirkt DP++-millistykki er talið bera. |
| `rdna4-accel=0` | WindowServer ekki á eigin hraðli rekilsins (sjálfgefið 4; eftir ræsingu þar sem það lifði ekki af sleppir næsta ræsing því). |
| `rdna4-earlypresent=0` | Staðfestingar (commits) WindowServer bíða þar til teikningar þess eru komnar á hringinn, eins og áður (sjálfgefið: birtingar (presents) þess bíða í staðinn, svo það getur teiknað ramma næsta skjás á meðan). |
| `rdna4-headvbl=0` eða `=1` | VBL-truflanir (interrupts) frá lóðréttum auðbilum skjánna á eigin hraðli rekilsins, af eða á (VBL-tími IOFramebuffer, sem display links tifa eftir, fylgir þá skjánum). Sjálfgefið á fyrir daga Tahoe, af á Tahoe. |
| `rdna4-accelgl=0` | OpenGL í hugbúnaði á eigin hraðli rekilsins (sjálfgefið 1: GL-á-Metal-teiknari Apple á Metal-tæki rekilsins; `sysctl debug.rdna4_accelgl` skiptir um fyrir forrit sem ræst eru eftir það). |
| `rdna4-webkitgpu=0` | GPU-ferli Safari í sandkassa látið lúta kerfisreglunum (sjálfgefið á: það fær að hlaða inn rekilsknippinu, svo WebGL keyrir á kortinu). |
| `rdna4-mes=0` | Grafíkvinna hvers forrits á sama grafíkhringnum, ekki í eigin MES-biðröðum (sjálfgefið 6; `rdna4-mesdepth=<n>`: hve mörg skipanabiðminni WindowServer biðröð þess rúmar, sjálfgefið 1, 0 = engin takmörk; `rdna4-n48ndepth=<n>`: hve margar sendingar Vulkan-forrits (RADV) grafíkhringurinn rúmar í einu, sjálfgefið 1, 0 = engin takmörk). |
| `rdna4-appheld=0` | Gluggarammar forrita (CAMetalLayer drawables) teiknaðir í hýsilminni, ekki í VRAM (WindowServer les þá síðan yfir brautina (bus)); `rdna4-nativeheld=0` hefur sömu áhrif. Kextið lætur Metal-rekilinn vita af hvoru tveggja, svo forrit í sandkassa, sem geta ekki lesið ræsibreyturnar, fylgja þeim líka. |
| `rdna4-vcn=0`, `rdna4-gva=0` | Ekkert vélbúnaðarmyndskeið (myndskeiðavélin og JPEG-afkóðarinn fyrir Vulkan Video, sjálfgefið á); myndskeið macOS sjálfs (VideoToolbox) í hugbúnaði (sjálfgefið: á kortinu). |
| `rdna4-presentasync=1` | Afritanir og skölun birtinganna á seinni DMA-vél kortsins og reiknibiðröð, utan grafíkhringsins (`sysctl debug.rdna4_presentasync` skiptir um meðan kerfið keyrir). |
| `rdna4-gfxcap=<MHz>` | Hæsta grafíkklukka (`0`: eigin klukka kortsins; líka varanleg stilling, sjá *Orkustjórnun*). |
| `rdna4-compute=<0-7>` | Gangsetningarstig reiknivinnslunnar (sjálfgefið 7, með keyrsluumhverfinu; 3: aðeins orkustjórnunarfastbúnaðurinn og skjáklukkurnar; `0` af). |
| `rdna4-gfx=0`, `rdna4-vm=0` | Enginn grafíkhringur; ekkert vistfangarými á hvern biðlara (hvort tveggja þarf fyrir Metal). |
| `rdna4-pvgpu=1` | Hálfsýndar-GPU á kortinu (smíðar með `make PVGPU=1`): Metal, OpenGL, Vulkan í gegnum MoltenVK (með `rdna4-accel=0`). |
| `rdna4-pvgpu-disp=<0-7>` | Hvaða skjáir tilheyra hálfsýndar-GPU (sjálfgefið 7: allir; WindowServer setur skjámyndina saman á kortinu). |
| `rdna4-pvgpu-delay=<s>` | Birta (publish) hálfsýndar-GPU svona mörgum sekúndum eftir að viðbótin ræsist (sjálfgefið 5). |
| `rdna4-pvcursor=0` | Enginn vélbúnaðarbendill (WindowServer teiknar bendilinn inn í hvern ramma). |
| `rdna4-pvgl=1` | OpenGL á tæki hálfsýndar-GPU (sjálfgefið af: á innfædda skjáborðinu keyrir OpenGL á eigin hraðli rekilsins, `rdna4-accelgl`). |
| `rdna4-pvmac2=1` | Hálfsýndartækið gefur upp Mac GPU family 2: WebGL í Safari (WebGL Chrome keyrir ekki enn). |
| `rdna4-pvscaled=0` | Engir skalaðir skjáhamir stærri en skjárinn. |
| `rdna4-pvfast=0` | Hver stærð á þeirri endurnýjunartíðni sem næst er 60 Hz, ekki þeirri hröðustu. |
| `rdna4-linkup=1` | DisplayPort-tengill ræsiskjásins þjálfaður upp í þann stærsta sem skjárinn styður (HBR3) þegar hamur þarf á því að halda, fyrir 2560x1440 á 200 og 240 Hz; `2`: einnig, við ræsingu, tengill sem fastbúnaðurinn skildi eftir skertan (sjálfgefið slökkt). |
| `rdna4-qhd2=<1-3>` | Annar 2560x1440-skjár á DisplayPort yfir 60 Hz: 1 upp í 144 Hz, 2 upp í 165 Hz, 3 upp í það sem tengillinn ber (sjálfgefið slökkt). |
| `rdna4-dmubload=0`, `rdna4-dcninit=0`, `rdna4-coldboot=1` | Skjáfastbúnaðurinn úr fastbúnaði kortsins, ekki eigin skjáfastbúnaður kextsins; skjávélin eins og fastbúnaðurinn skildi við hana, ekki ræst frá grunni; raunveruleg kaldræsing frá endurstilltu korti. |
| `rdna4-dispclk=<MHz>`, `rdna4-dcfclk=<MHz>`, `rdna4-uclk=<MHz>`, `rdna4-fclk=<MHz>` | Lágmarksklukkur sem orkustjórnunarfastbúnaðurinn er beðinn um (`rdna4-dispclk=0`: klukkurnar látnar óhreyfðar, ekkert 4K). |
| `rdna4-vmshared=<0-2>`, `rdna4-hang=0` | Hvar reiknivinnslur (jobs) keyra (2, sjálfgefið: vistfangarými úr safni, eitt á hvert forrit; 1: tvær sameiginlegar kjarnabiðraðir og átta vistfangarými); endurheimt eftir vinnslu sem hangir af. |
| `rdna4-trap=0` | Enginn gildruhöndlari (trap handler) fyrir skyggingarforrit: skyggingarforrit sem les eða skrifar minni sem það á ekki, eða endar aldrei, stöðvar grafíkhringinn þar til endurræst er. |
| `rdna4-client-policy=root` | Biðlaraaðgangur að keyrsluumhverfi reiknivinnslunnar aðeins fyrir root. Sjálfgefið líka fyrir innskráðan notanda og WindowServer (forrit innfædda Metal-tækisins): aðeins í eigin GPU-vistfangarými (`rdna4-vm=1`) og án skjá-, skynjara- og orkukallanna. |
| `rdna4-nativews=0`, `rdna4-nativeheld=0` | Með hálfsýndar-GPU: Metal-viðbót Apple fyrir WindowServer (sjálfgefið 3: viðbót rekilsins sjálfs); teiknimörk (targets) WindowServer ekki geymd í VRAM. |
| `rdna4-cursor=1` | Vélbúnaðarbendill án hálfsýndar-GPU (í gegnum rammabiðminnisrekil Apple). |
| `rdna4-trace=1` | Skrá í annál hverja beiðni sem rammabiðminnisrekill Apple gerir til okkar rekils. |
| `rdna4-gputimeline=1` | Skrá hvenær hver grafík- og Vulkan-sending keyrði (líka `sysctl debug.rdna4_gputimeline`; `tools/rig/gpu-timeline.py` les það). |
| `rdna4-pcidiag=1` | Skrá PCI-stöðu kortsins í annál í kringum tengingu (attach) rekilsins. |
| `-rdna4dbg` | Villuleitarannáll Lilu fyrir viðbótina (DEBUG-smíðar Lilu). |

Greiningar- og tilraunavalkostum (`rdna4-modedump`, `rdna4-dmubping`, `rdna4-dmubhist`, `rdna4-dmubver`, `rdna4-smuping`,
`rdna4-ihdump`, `rdna4-ih`, `rdna4-pspdump`, `rdna4-dptrain`, `rdna4-wakediff`, `rdna4-clocks`, `rdna4-coldprobe`,
`rdna4-lutbypass`, `rdna4-8bpc`, `rdna4-keepbpc`, `rdna4-pm`, `rdna4-sleeptest`, `rdna4-gfx*`, `rdna4-vm-*`, `rdna4-cursor*`,
`rdna4-pvgpu-class`, `rdna4-pvgpu-match`, `rdna4-accelcensus`, `rdna4-dscboot`, `rdna4-flip`, `rdna4-vbl`,
`rdna4-faultpage`, `rdna4-sleepkeep`, `rdna4-sleepabort`, `rdna4-steptrace`, `rdna4-ndrvdelay`, `rdna4-kextpoll`, `rdna4-jpegprobe`,
`rdna4-vpanub`, `rdna4-vrambench`, `rdna4-vrrprobe`, `rdna4-nativeapps`, ...) er lýst þar sem þeir eru notaðir í `src/` og
í `docs/` ([docs/index.md](../index.md)).

## Hvernig það virkar

Á korti án macOS-rekils stýrir macOS rammabiðminni fastbúnaðarins með almenna `IONDRVFramebuffer` frá Apple og ræsi-NDRV þess, sem
þekkir einn skjáham og ekkert um skjáinn. Hver beiðni sem sá rekill gerir til NDRV síns fer í gegnum
`IONDRVFramebuffer::doDriverIO`.

1. **Krókur** (`src/kext/common/plugin.cpp`): Lilu beinir `doDriverIO` um; kextið svarar fyrir rammabiðminni á Navi 48-korti, kóði Apple fyrir
   allt annað. (Sjálfstætt `IOFramebuffer`-kext getur ekki hlaðist: rammaverk (framework) þess er í kjarnasafni kerfisins (system
   kernel collection), OpenCore hleður inn í ræsisafnið, og Tahoe lokar `/Library/Extensions` fyrir ad hoc-undirrituðum
   kextum.)
2. **Tæki** (`src/kext/display/device.cpp`): BAR5-gisti, VBIOS, IP discovery, pípan sem fastbúnaðurinn kveikti á, EDID-gögn skjáanna,
   skjáhamataflan.
3. **Svör** (`src/kext/display/ndrv.cpp`): skjáhamir, tímasetningar, tengistaða, EDID og skjáafl eru svöruð út frá stöðu kextsins; kóði Apple
   sér áfram um IOFramebuffer-hliðina (skyndiminni skjáhama, stjórnborð, orkustjórnun).
4. **Skjáir**: skipti milli skjáhama, aukapípur, tengiþjálfun og svefn fara til skjávélarinnar, aðallega í gegnum skipanir
   skjáörstýringarinnar (DMUB), eins og `amdgpu` gerir þær (`src/kext/display/modeset.cpp`, `src/kext/display/pipe2/pipe2.cpp`,
   `src/kext/io/dp/dptrain.cpp`).
5. **Reiknivinnsla** (`src/kext/compute/compute.cpp`, `src/kext/compute/runtime.cpp`): PSP hleður inn fastbúnaðinum, svo koma SMU, grafík- og reiknivélarnar,
   afritunarvélarnar og síðutöflur GPU-sins upp.
6. **Metal** (`make PVGPU=1`): sjálfgefið birtir kextið eigin hraðal (`src/kext/accel/rdna4accel.cpp`, `src/kext/accel/ioaccel_thunks.S`) og vísar
   Metal á Metal-rekilsknippi sitt, og WindowServer og forrit keyra á honum, þar sem skipanastraumurinn er sendur í gegnum
   keyrsluumhverfi kextsins (`src/kext/compute/n48nkext.cpp`) og `air2amdgpu` þýðir shaderana úr AIR. Með `rdna4-accel=0 rdna4-pvgpu=1` leikur
   kextið í staðinn hýsil fyrir `AppleParavirtGPU` frá Apple (`src/kext/pvgpu/pvgpu.cpp`) og keyrir skipanastraum hans á kortinu. Í báðum
   tilvikum sendir skjávél kortsins myndina út á skjáina (`src/kext/pvgpu/pvscanout.hpp`).

Það sem hvert lag fann er birt í I/O Registry (`AtomBIOS,*`, `Discovery,*`, `Pipe,*`, `Modes,Count`, `VRAM,TotalMB`, ...),
sýnilegt með `ioreg`.

## Keyrsluumhverfi fyrir reiknivinnslu

Með `rdna4-compute=7` birtir kextið `RDNA4ComputeService`, og forrit sem keyrð eru sem root geta keyrt gfx1201-reiknikjarna eins og
clang smíðar þá (`clang -target amdgcn-amd-amdhsa -mcpu=gfx1201`, svo `ld.lld -shared`):

```sh
sudo rdna4-run info                   # stig, heap, vistfangarými biðlarans
sudo rdna4-run selftest               # reiknikjarnar með LDS og barriers, hver niðurstaða athuguð
sudo rdna4-run bench                  # flutningar, VRAM-bandvídd, SGEMM og WMMA borið saman við örgjörvann
sudo rdna4-run sensors                # hiti, afl, klukkur
sudo rdna4-run load k.hsaco my_kernel # hlaða inn kóðahlut, lýsa reiknikjarna
```

Úr C, `src/gpubundle/include/librdna4.h`:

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

Reiknikjarnar fá kernargs sín, allt að 64 KiB af LDS á hvern vinnuhóp (work-group) og allt að 16 KiB af scratch-minni á hverja
braut (lane); þeim sem biðja um dispatch- eða queue-bendla er hafnað við hleðslu, með ástæðuna í kjarnaannálnum.

## Smíði

Klónaðu með undireiningunum (submodules) (`git clone --recursive`, eða `git submodule update --init`; þær eru í `lib/`).

```sh
tools/build/fetch-linux.sh      # einu sinni: hlutar Linux sem kextið er smíðað úr (lib/linux, sparse)
tools/build/fetch-firmware.sh   # einu sinni: fastbúnaður AMD fyrir gangsetningu reiknivinnslu (sett beggja kubba), í lib/linux-firmware/amdgpu/
make                            # kextið og forritin (x86_64, macOS 11 og síðar)
make PVGPU=1                    # Metal-leiðin: eigin Metal-rekill rekilsins sjálfgefið (OpenGL, Vulkan í gegnum MoltenVK), hálfsýndar með rdna4-pvgpu=1
make PVGPU=1 metal-helper       # shader-þýðandinn fyrir hana
make mesa && make vkcube        # RADV og vkcube frá Khronos
make metal-driver               # AMDRadeonRDNA4MTLDriver.bundle: Metal-rekillinn með librdna4, RADV og hjálparforritunum
make package                    # AMDRadeonRDNA4-<version>.pkg og .dmg: kextið, knippið og þjónustur (daemons) þess í einu uppsetningarforriti
make package GADGET=0           # það sama án valmyndarstikuforritsins, sem þarf Xcode
make CONFIG=DEBUG               # óbestað, með DEBUG skilgreint
make test                       # hýsilprófanir: þáttarar, EDID-prófunargögn, áætlanir skjávélanna bornar saman við Linux
make clean                      # það sem make smíðaði (make distclean: allt Build/)
tools/build/amdxc64.sh          # valfrjálst: amdxc64.dll úr Proton úr lib/wine (sparse), fyrir FSR 4 í D3D12-leikjum undir Wine
```

Niðurstöðurnar fara í `Build/AMDRadeonRDNA4-<version>-<RELEASE|DEBUG>/` (kextið, rekilsknippið, og `bin/` með forritunum);
`make product-dir` prentar þá möppu. `Makefile` virkar með GNU make 3.81 sem fylgir macOS og með BSD make;
`AMDRadeonRDNA4.xcodeproj` er framhlið fyrir hana.

Án Xcode duga Command Line Tools þess fyrir `make metal-driver` og `make package GADGET=0`: þá býr þýðandinn sem macOS hefur
fyrir forrit til Metal-söfn knippisins (`tools/metal/metalc.m`). Söfn sem eru gerð þannig þurfa það macOS sem þau voru gerð á,
eða nýrra: byggið með Xcode það sem aðrir eiga að setja upp.

Á **Linux / WSL**, með [osxcross](https://github.com/tpoechtrager/osxcross)-verkfærakeðju sem gerð er úr macOS SDK (ld64 frá Apple
þarf fyrir kext-knippi): `tools/build/build-osxcross.sh`. `make test` þarf aðeins clang.

## Prófun í sýndarvél

`VMTEST=1`-smíðar taka líka `vmware-svga` frá QEMU að sér (engin gistavinna, EDID úr prófunargögnum, skipti milli skjáhama breyta
stærð skjás sýndarvélarinnar), fyrir [OSX-KVM](https://github.com/kholia/OSX-KVM)-gest:

```sh
tools/build/build-osxcross.sh VMTEST=1
tools/vm/vm-opencore.sh --kext "$(make -s product-dir VMTEST=1)"/AMDRadeonRDNA4.kext --lilu ~/kexts/Lilu.kext
```

`emu/` geymir QEMU-líkan af RX 9070 XT (PCI-auðkenni þess, BAR-svæði, gistastöðuna sem GOP skilur eftir, virkar vélar fyrir það
sem kextið spyr reglulega um (polls), GOP-rekil í option ROM þess), svo smíðin fyrir raunverulega kortið keyrir eigin kóðaleiðir í
sýndarvélinni: `tools/vm/emu-build.sh`, svo `tools/vm/emu-boot.sh`. QEMU-tækið er undir GPL-2.0-or-later og GOP-rekillinn undir
BSD-2-Clause-Patent; afgangurinn af hugbúnaðarsafninu (repository) er undir BSD-3-Clause.

## Skjölun

Hvað hver mappa og hver frumkóðaskrá er: [docs/index.md](../index.md). Hönnunarnótur og mælingar fyrir hálfsýndar-GPU eru í
`docs/m0-pvgpu.md` og `docs/m1-stream.md`, nótur innfædda Metal-rekilsins í `docs/native-metal-spike.md`.

## Afköst

Mælt 2026-12-27 með 0.6.0 á RX 9070 XT með Resizable BAR virkt, Ryzen 7 9700X og macOS Tahoe 26.6.2. Hver tala er miðgildi
þriggja keyrslna.

**Mac með Apple M5 er viðmiðið í prófunum verkefnisins** (8 kjarna GPU, 16 GB, macOS 26.5.2): Metal-prófin í `test/` eru líka
keyrð á henni og niðurstöður kortsins bornar saman við niðurstöður rekils Apple. Töflurnar sýna hraða hennar til samanburðar.
Annað er skjákort fyrir borðtölvu og hitt GPU sem er innbyggt í örgjörvann, svo þær bera saman vélarnar tvær en ekki reklana tvo.

| Próf | RX 9070 XT | Apple M5 |
|---|---|---|
| Margföldun með samlagningu í FP32 | 40 TFLOPS | 3.0 TFLOPS |
| Kjarni sem les og skrifar 4 MiB biðminni | 3230 GB/s | 299 GB/s |
| Kjarni sem les og skrifar 256 MiB biðminni | 575 GB/s | 130 GB/s |
| Afritun 4 MiB biðminna | 2220 GB/s | 300 GB/s |
| Afritun 256 MiB biðminna | 574 GB/s | 133 GB/s |
| 1000 teikniköll | 1.11 ms | 0.25 ms |
| 10000 teikniköll | 11.2 ms | 0.77 ms |
| Smíði hröðunargrindar fyrir 131072 þríhyrninga | 23 ms | 3.9 ms |
| Geislar á hæðir úr 131072 þríhyrningum, frá myndavél | 6700 milljónir/s | 3950 milljónir/s |
| Geislar á hæðir úr 131072 þríhyrningum, í slembnar áttir | 2080 milljónir/s | 2650 milljónir/s |
| Geislar á 131072 dreifða þríhyrninga, frá myndavél | 878 milljónir/s | 1570 milljónir/s |
| Geislar á 131072 dreifða þríhyrninga, í slembnar áttir | 514 milljónir/s | 340 milljónir/s |
| Geislar á 2000 afrit af neti, frá myndavél | 1530 milljónir/s | 1960 milljónir/s |
| Geislar á 2000 afrit af neti, í slembnar áttir | 721 milljónir/s | 1040 milljónir/s |

Flutningshraðinn telur bæði lesin og skrifuð bæti. M5 er á undan í teikniköllum, í smíði hröðunargrinda og í fjórum af
geislaprófunum sex.

| Leikir á kortinu | Niðurstaða |
|---|---|
| vkQuake (MoltenVK), `timedemo demo1`, 1920x1080 | 139.5 fps |
| vkQuake2, `timedemo` `demo1.dm2`, 5120x2880 | 247 fps |
| OpenMW RTX, path tracing í Vulkan, 1920x1080, reiknað í 1280x720 | 118.0 fps |

| MLX: Fylkjamargföldun | RX 9070 XT | Apple M5 |
|---|---|---|
| 1024x1024, FP32 | 14.1 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP32 | 25.4 TFLOPS | 2.8 TFLOPS |
| 4096x4096, FP32 | 28.0 TFLOPS | 2.8 TFLOPS |
| 1024x1024, FP16 | 29.7 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP16 | 84.9 TFLOPS | 2.9 TFLOPS |
| 4096x4096, FP16 | 124.1 TFLOPS | 3.1 TFLOPS |

Kortið keyrði MLX 0.34.0. M5 keyrði MLX 0.32.1 eins og Homebrew byggir það, án kjarnanna fyrir taugahraðla M5; útgáfa sem hefur þá
var ekki mæld. Þegar öðru fylkinu eða báðum er bylt keyrir FP32 á 14 til 31 TFLOPS á kortinu.

Forritin eru `test/metal-bench.m`, `test/ray-bench.m` og `test/mlx-matmul.cpp`.

## Þekkt vandamál

### Skjáir og skjáhamir

- Á Tahoe kviknar ekki á skjá sem var ótengdur við ræsingu þegar honum er stungið í samband síðar: endurræsið með hann tengdan.
  (`rdna4-accelbare=0` sýnir WindowServer ónotuðu tengin eins og fyrir daga Tahoe, þar sem þetta virkar; ekki prófað á Tahoe.)
- Hraðir DisplayPort-skjáhamir án DSC eru aðeins reiknaðir fyrir ræsiskjá á fyrsta DisplayPort-tengi kortsins, upp að 3840x2160. Á
  öðrum tengjum, og í breiðari skjáhömum, helst skjárinn í hægari ham nema tímasetningin sé í töflu kext-ins. Issue með nafni
  skjásins og `modes:`-línum annálsins nægir til að fá henni bætt við.
- Display Stream Compression (DSC, fyrir skjáhami eins og 3840x2160 á 120, 144 og 240 Hz) virkar aðeins á DisplayPort-ræsiskjánum,
  á fyrsta DisplayPort-tengi kortsins, með OpenCore-stjórnborðið (console) í sömu stærð og skjáhamurinn. Minna stjórnborð nægir þegar enginn annar skjár er tengdur. 4K á 240 Hz getur vantað
  þegar annar skjár er tengdur. DSC virkar ekki á öðrum skjánum.
- Skjáhamir stærri en OpenCore-stjórnborðið virka á DisplayPort-ræsiskjá aðeins þegar hann er eini tengdi skjárinn. HDMI-ræsiskjár
  helst í stærð stjórnborðsins, nema 4K-skjár á bak við óvirkt DP++-millistykki. Sé `Resolution` í OpenCore stillt á `Max` er
  komist hjá hvoru tveggja.
- Ekkert DisplayPort MST (raðtengdir skjáir, MST-fjöltengi og -tengikvíar).
- Ekkert HDMI 2.1 (FRL): HDMI nær aðeins upp í 600 MHz, 3840x2160 á 60 Hz.
- HDR keyrir aðeins á DisplayPort-ræsiskjá þar sem EDID styður HDR10, og mastering-gögnin eru látin skjánum eftir.
- Ekkert hljóð yfir HDMI.

### Grafík, reiknivinnsla og myndskeið

- Keyrsla skipana sem skyggingarforrit kóðaði lætur örgjörvann bíða eftir kortinu, einu sinni í hvert skipti. Það gerir
  teikning með tessellation líka á meðan kortið er enn að skrifa stuðla hennar.
- Í hálfsýndarhamnum (`rdna4-accel=0 rdna4-pvgpu=1`) er engin geislarakning, og þar eru engin Metal heaps, argument buffers eða
  indirect command buffers, og mest 16 áferðir á hvert stig, svo WebGL Chrome keyrir ekki. Innfæddi rekillinn (sjálfgefinn) hefur
  allt þetta.
- OpenGL á kortinu þarf teiknara (renderer) Tahoe 26.6.2; á öðrum útgáfum Tahoe keyrir OpenGL í hugbúnaði.
- Ekki er hægt að grípa fram í fyrir ramma sem þegar er í keyrslu: kortið skiptir aðeins milli grafíkvinnu forrita á milli verka
  (jobs), svo þungur leikur getur látið skjáborðið hiksta. Teikning sem lýkur aldrei heldur kortinu uppteknu í um tvær sekúndur;
  þá er henni lokið og forritið látið vita.
- Gluggar Chromium og Electron sýna stundum 64 pixla kubba úr eldri mynd (issue #114).
- Myndskeið í vöfrum geta misst ramma, sem sást með einn skjá (issue #112); `rdna4-headvbl=1` hjálpaði þeim sem tilkynnti það.
- VP9- eða AV1-straumur sem breytir um stærð milli lykilramma (tilvísunarskölun) er ekki afkóðaður, og AV1 super-resolution ekki
  heldur. Stærðarbreytingu við lykilramma er fylgt.
- HDCP: varið efni (kaup og leiga í Apple TV-forritinu, DRM-straumar í Safari) spilast ekki. Tengingin við DisplayPort-skjá er
  dulkóðuð með HDCP 2.2 eða 1.4 ef skjárinn styður það (`rdna4-hdcp=0` slekkur á því; [docs/hdcp-plan.md](../hdcp-plan.md)); yfir
  HDMI er ekkert HDCP. Ólíklegt er hvort sem er að FairPlay samþykki eigin myndskeiðaafkóðun rekilsins (issue #109).

### Vélar og kort

- Kortið þarf að stýra aðalskjá fastbúnaðarins. Þegar annar GPU er aðal-GPU (til dæmis innbyggður Intel-skjákjarni (iGPU)) fara
  reiknivinnsla og Metal rekilsins ekki í gang.
- Minnisklukkan helst í efsta þrepi, sem kostar afl í lausagangi, meðan annar skjár en ræsiskjárinn keyrir í 4K, meðan skjáhamur
  ræsiskjásins er yfir 600 MHz (4K á 144 Hz), og í skjáhömum þar sem lóðrétta auðbilið er styttra en 600 µs (flestar háar
  endurnýjunartíðnir, og margir 60 Hz-skjáhamir með reduced blanking). Henni er sleppt meðan skjáirnir sofa.
- Navi 44-kortin (RX 9060 XT, RX 9060) hafa aðeins keyrt á vélum notenda. Á einni þeirra stöðvast WindowServer meðan það setur upp
  skjáina (issue #42).
- Á RX 9070 GRE undir Sequoia 15.8.3 lokast Weather.app um leið og það er opnað (issue #108).
- Þegar kortið er framsent (passthrough) til sýndarvélar (Proxmox, VFIO) getur það fryst hýsilinn þegar slökkt hefur verið á macOS
  eða það endurræst og sýndarvélin fer aftur í gang (issue #130).
- Á einu RX 9070 XT (Tahoe 26.7.5) ræsist Metal ekki með Resizable BAR virkt og 4K-skjár flöktir þegar slökkt er á því.
  Orsökin er ekki enn þekkt (issue #201).

## Leyfi

AMDRadeonRDNA4 er gefið út undir [BSD 3-Clause License](../../LICENSE), copyright (c) 2026 Sunneva N. Mariu. Útgáfa inniheldur
einnig íhluti undir eigin leyfum, þar á meðal fastbúnað AMD: [docs/licenses.md](../licenses.md) telur þá upp. QEMU-tækið í `emu/`
er undir GPL-2.0-or-later og GOP-rekill þess undir BSD-2-Clause-Patent; hvorugt er í útgáfu.
