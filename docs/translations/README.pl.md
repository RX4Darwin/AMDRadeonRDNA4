<div align="center">

[English](../../README.md) | [Français](README.fr.md) | [Español](README.es.md) | [Português](README.pt-BR.md) | [Deutsch](README.de.md) | [Dansk](README.da.md) | [Svenska](README.sv.md) | [Íslenska](README.is.md) | [Polski](README.pl.md) | [Türkçe](README.tr.md) | [العربية](README.ar.md) | [فارسی](README.fa.md) | [हिन्दी](README.hi.md) | [Русский](README.ru.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [조선말](README.ko-KP.md)

# AMDRadeonRDNA4

Natywny sterownik wyświetlania i grafiki RDNA 4 dla macOS

Obsługiwane karty:

Radeon RX 9060 | Radeon RX 9060 XT | Radeon RX 9070 | Radeon RX 9070 XT | Radeon RX 9070 GRE | Radeon AI PRO R9700

[![CI](https://img.shields.io/github/actions/workflow/status/RX4Darwin/AMDRadeonRDNA4/ci.yml?branch=next&label=CI)](https://github.com/RX4Darwin/AMDRadeonRDNA4/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/RX4Darwin/AMDRadeonRDNA4?color=yellow)](../../LICENSE)
[![Arch](https://img.shields.io/badge/arch-x86__64-blue)](#obsługiwane-karty)
[![GPU](https://img.shields.io/badge/GPU-AMD%20Radeon%20RDNA4-red?logo=amd&logoColor=white)](#obsługiwane-karty)
[![OS](https://img.shields.io/badge/OS-macOS-grey?logo=apple&logoColor=white)](#wersje-macos)
[![Issues](https://img.shields.io/github/issues/RX4Darwin/AMDRadeonRDNA4?color=yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/issues)
[![PRs](https://img.shields.io/badge/PRs-welcome-yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/pulls)
[![Release](https://img.shields.io/github/v/release/RX4Darwin/AMDRadeonRDNA4?color=orange)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases/latest)
[![Contributors](https://img.shields.io/github/contributors/RX4Darwin/AMDRadeonRDNA4?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/graphs/contributors)
[![Downloads](https://img.shields.io/github/downloads/RX4Darwin/AMDRadeonRDNA4/total?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases)
[![Stars](https://img.shields.io/github/stars/RX4Darwin/AMDRadeonRDNA4?style=flat)](https://github.com/RX4Darwin/AMDRadeonRDNA4/stargazers)

![Ten Mac: AMD Radeon RX 9070 XT 16 GB w macOS Tahoe 26.6.2](../images/about-this-mac.webp)

</div>

> To jest tłumaczenie. Wiążąca jest angielska wersja [README](../../README.md).

Sterownik macOS dla kart graficznych AMD Radeon **RDNA 4** (Navi 48: RX 9070 XT, RX 9070, RX 9070 GRE, Radeon AI PRO R9700;
Navi 44: RX 9060 XT, RX 9060) na Hackintoshach x86_64. Jest to **wtyczka Lilu**, wstrzykiwana przez OpenCore i budowana
z MacKernelSDK; można ją skompilować skrośnie na Apple Silicon oraz na Linuksie/WSL.

macOS nie ma sterownika dla RDNA 3 ani RDNA 4: obsługa kart AMD przez Apple kończy się na RDNA 2, a sterownika RDNA 2 nie
da się uruchomić na Navi 48 przez podszycie identyfikatora (jej strumienie poleceń należą do innej architektury).
AMDRadeonRDNA4 sam steruje kartą:

- **Wyświetlacze**: do czterech, przez DisplayPort i HDMI, z trybami monitora, przełączaniem trybów, hot-plugiem,
  uśpieniem wyświetlacza i uśpieniem systemu. Kontroler wyświetlania (DCN 4.01) programuje kext, na wzór display core
  sterownika `amdgpu`.
- **Metal, OpenGL i Vulkan** dla pulpitu i aplikacji: sterownik ma własny sterownik Metal dla karty, działający na jego
  własnym akceleratorze, więc WindowServer komponuje obraz na karcie, a aplikacje Metal, OpenGL i Vulkan (przez MoltenVK)
  na niej rysują — domyślnie, bez wirtualnego GPU (budowanie z `make PVGPU=1`). Parawirtualny sterownik GPU z macOS
  pozostaje alternatywą (`rdna4-accel=0 rdna4-pvgpu=1`).
- **Obliczenia (compute)**: procesor poleceń GFX12, jego ringi, zarządzanie pamięcią i środowisko uruchomieniowe obliczeń
  dla kerneli gfx1201, napisane od zera.

Wersje i zmiany w każdej z nich opisuje [CHANGELOG.md](../../CHANGELOG.md); gałęzie, numery wersji i wydania —
[CONTRIBUTING.md](../../CONTRIBUTING.md). Do października 2026 sterownik nazywał się RDNA4FB i starsze pliki logów noszą
tę nazwę.

## Obsługiwane karty

| Karta | Układ | PCI ID (rewizja) | Status |
|---|---|---|---|
| <sub>Radeon RX 9070 XT</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC0`)</sub> | <sub>**Obsługiwana.** Karta, na której wszystko jest rozwijane i testowane.</sub> |
| <sub>Radeon RX 9070</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC3`)</sub> | <sub>**Obsługiwana, uruchamiana przez użytkowników.** Pulpit na własnym akceleratorze sterownika z Metal i OpenGL: Sequoia 15.8.2 z trzema wyświetlaczami 4K (współtwórca, PR-y 45, 61, 119, 125), Tahoe 26.7.3 z dwoma wyświetlaczami DisplayPort i wyświetlaczem 5K przy 240 Hz (zgłoszenia #106, #124).</sub> |
| <sub>Radeon RX 9070 GRE</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC2`)</sub> | <sub>**Obsługiwana, uruchamiana przez użytkowników.** Na karcie w rewizji `0xC2` pod Tahoe 26.7.2 pulpit jest komponowany na karcie z Metal od wersji 0.4.0 (zgłoszenie #10); pod Sequoia 15.8.3 przyspieszony pulpit działa na 0.5.4, a Weather.app przerywa działanie przy kompilacji kernela Metal Performance Shaders (zgłoszenie #108, otwarte). Zgłaszanych jest jej 48 jednostek obliczeniowych.</sub> |
| <sub>Radeon AI PRO R9700</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7551`</sub> | <sub>**Obsługiwana, uruchamiana przez współtwórcę.** Przekazana (passthrough) do Sequoia 15.8.1 w maszynie wirtualnej Proxmox: pulpit na własnym akceleratorze sterownika w 3440x1440, gry Metal, przełączanie trybów i wyświetlacz rozruchowy z jego własną częstotliwością odświeżania (PR-y 46-49, 55, 56). Utrzymywanie zegara pamięci przy krótkich okresach wygaszania pionowego i zabezpieczenie GFXOFF dla maszyn wirtualnych są w PR 54 (otwarty). Jeszcze nie uruchamiana bez wirtualizacji.</sub> |
| <sub>Radeon RX 9060 XT</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590` (`0xC0`)</sub> | <sub>**Eksperymentalna: uruchamiana tylko przez użytkowników.** Na RX 9060 XT 8 GB (Tahoe 26.6.2, dwa wyświetlacze HDMI, zgłoszenie #34) przechodzi cała inicjalizacja, a WindowServer komponuje obraz na karcie: Liquid Glass, Metal, HDMI przy 144 i 240 Hz. Na RX 9060 XT 16 GB w komputerze ze zintegrowanym GPU Intela (Tahoe 26.7.2, zgłoszenie #42) inicjalizacja się kończy, ale WindowServer przerywa działanie podczas konfigurowania wyświetlaczy (otwarte). RX 9060 XT innego użytkownika obsługuje MSI MP243X przy 75 i 100 Hz przez DisplayPort (Tahoe 26.7.4, zgłoszenie #127). Inna karta RX 9060 XT 16 GB działa z akceleracją z wersją 0.5.11 (zgłoszenie #162). Kext zawiera własny zestaw firmware'u tej karty (PSP 14.0.2, SMU 14.0.2, SDMA 7.0.0, GC 12.0.0), wybierany na podstawie wersji GC zgłaszanej przez kartę. Zmierzone na RX 9060 XT 16 GB pod Linuksem: te same bazy rejestrów i `GB_ADDR_CONFIG` co w RX 9070 XT, 2 silniki shaderów i 32 jednostki obliczeniowe, ścieżki wyświetlania z jej VBIOS (dwa DisplayPort, jedno HDMI) sparsowane przez testy po stronie hosta, a strumienie trójkąta i kolorowego trójkąta z kexta rysują się poprawnie; kext przechodzi też każdy etap inicjalizacji w emulatorze z VBIOS i firmware'em tej karty (PR 17). W samym projekcie kext nie był uruchamiany na karcie Navi 44.</sub> |
| <sub>Radeon RX 9060</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590`</sub> | <sub>Jak RX 9060 XT, nieprzetestowana; na razie jest nazywana i liczona jako RX 9060 XT (32 jednostki obliczeniowe).</sub> |

Wszystko, czym karty się różnią (rozmiar VRAM, silniki shaderów, ścieżki wyświetlania, położenie puli obliczeniowej), jest
odczytywane z karty, a nie zakładane (`src/kext/amdgpu/sku.hpp` zawiera tylko nazwy i liczby jednostek obliczeniowych). Jeden kext
zawiera firmware obu układów, gdy oba zestawy są w `lib/linux-firmware/amdgpu/` (`tools/build/fetch-firmware.sh` pobiera
oba); karta, której zestawu brakuje w buildzie, zatrzymuje się na etapie firmware'u z komunikatem, który to mówi.

Na RX 9060 XT pod Linuksem odczytywanie rejestrów silnika wyświetlania jeden po drugim (`tools/linux/linux-capture.sh`)
zamroziło komputer na `ODM_MEM_PWR_CTRL2`; kext nigdy go nie odczytuje, a szczegóły są w `docs/emu-linux.md`.

## Wersje macOS

| macOS | Status |
|---|---|
| <sub>macOS 27 (jądro x86_64, np. Liberator)</sub> | <sub>**Jeszcze nieuruchamiany**. Kext akceptuje Darwin 26; sam Lilu wymaga tam `-lilubetaall`, dopóki któreś wydanie Lilu go nie obsłuży.</sub> |
| <sub>**Tahoe 26.6.2**</sub> | <sub>**Przetestowany**: główny system testowy. Wszystko z sekcji *Funkcje* działa tutaj, w tym Metal, OpenGL i Vulkan.</sub> |
| <sub>Tahoe 26.7.2 - 26.7.5</sub> | <sub>**Zgłaszany przez użytkowników**: pulpit na akceleratorze sterownika na kartach RX 9070 XT (26.7.3, zgłoszenia #23 i #40 oraz PR-y współtwórcy), RX 9070 (26.7.3, zgłoszenia #106 i #124), RX 9070 GRE (26.7.2, zgłoszenie #10); wyświetlacze RX 9060 XT (26.7.4, zgłoszenie #127) i jej inicjalizacja (26.7.2, zgłoszenie #42). Nieuruchamiany tutaj.</sub> |
| <sub>Tahoe 26.0 - 26.6.1, 26.8 i nowsze</sub> | <sub>**Wymaga testów.** Wyświetlacze i obliczenia powinny działać jak na 26.6.2. OpenGL na karcie wymaga renderera z Tahoe 26.6.2 (kext łata go podczas ładowania; przy każdej innej wersji OpenGL pozostaje programowy), a wyszukiwanie IOSurface w sterowniku opiera się na wewnętrznych strukturach IOSurface z 26.6.2.</sub> |
| <sub>**Sequoia 15.8.2**</sub> | <sub>**Przetestowany** przez współtwórcę (Jan Claußen) na RX 9070: pulpit na własnym akceleratorze sterownika z trzema wyświetlaczami 4K (dwa za pasywnymi adapterami DP++), hot-plug i okna OpenGL (kitty) na urządzeniu Metal sterownika; równomierne tempo klatek (frame pacing) dla aplikacji GL (Mixxx), tapeta wideo i sprzętowe wideo (PR 45). Uśpienie systemu nie nadaje się do użytku na tym komputerze (`rdna4-syssleep=0`).</sub> |
| <sub>Sequoia 15.8.1, 15.8.3</sub> | <sub>**Zgłaszany przez użytkowników**: AI PRO R9700 przekazana do 15.8.1 w maszynie wirtualnej Proxmox (współtwórca, PR-y 46-49, 54-56) i RX 9070 GRE na 15.8.3 (zgłoszenie #108), w obu przypadkach z pulpitem na akceleratorze sterownika. Nieuruchamiany tutaj.</sub> |
| <sub>Sequoia 15.0 - 15.7</sub> | <sub>**Wymaga testów.**</sub> |
| <sub>Sonoma 14, Ventura 13, Monterey 12</sub> | <sub>**Wymaga testów.** Kext jest budowany dla macOS 11 i nowszych, ale nic z niego nie zostało na nich uruchomione.</sub> |
| <sub>**Big Sur 11.6.6 / 11.7.10**</sub> | <sub>**Przetestowany** pod kątem wyświetlaczy (dwa wyświetlacze, przełączanie trybów, hot-plug, uśpienie wyświetlacza) i obliczeń, do października 2026. Metal i akcelerator sterownika nigdy na nim nie działały.</sub> |

Na macOS 26 potrzebny jest Lilu **1.7.1 lub nowszy** (starszy Lilu sam się tam wyłącza).

## Funkcje

### Wyświetlacze

- Wyświetlacz włączony przez firmware (GOP) jest przejmowany bez mignięcia i bez resetu: jego EDID jest odczytywany przez
  DisplayPort AUX lub HDMI DDC, jego tryby są oferowane macOS, a monitor pojawia się z nazwą w Ustawieniach systemowych.
- **Przełączanie trybów** przez DisplayPort i HDMI, z trybów w EDID monitora: HDMI do 600 MHz (HDMI 2.0, ze scramblingiem, dla
  monitora, który zgłasza SCDC), DisplayPort z łączem ponownie wytrenowanym przez kext dla trybów powyżej tego, co wytrenował
  firmware (2560x1440 przy 144 Hz, 3840x2160 przy 60 Hz). Wysokie częstotliwości odświeżania (1920x1080 przy 120 i 144 Hz). Dla
  ekranu startowego na pierwszym złączu DisplayPort karty kext sam oblicza czasy silnika wyświetlania, dla każdego trybu do
  3840x2160 i zegara pikseli 1080 MHz.
- **Kilka wyświetlaczy**: do trzech obok wyświetlacza rozruchowego (`rdna4-heads`), dwa przetestowane jednocześnie. Kext sam
  włącza dodatkowe potoki (pipes), sekwencjami rejestrów wygenerowanymi z własnego kodu DCN 4.01 Linuksa: HDMI na dowolnym
  ze złączy HDMI, DisplayPort z własnym trenowaniem łącza kexta (`rdna4-head2dp=1`), monitory HDMI za pasywnymi adapterami
  DP++.
- **Hot-plug** drugiego wyświetlacza: odłączenie wyłącza go w macOS, podłączenie włącza go ponownie, także gdy zostanie
  przełożony na drugie złącze HDMI. Na Tahoe wyświetlacz musi być podłączony już przy rozruchu
  ([Znane problemy](#znane-problemy)).
- **HiDPI i tryby skalowane**, większe niż monitor („wygląda jak 2560x1440” na monitorze 4K), skalowane na karcie.
- **Kursor sprzętowy** na każdym wyświetlaczu, także w HiDPI (WindowServer nie musi wtedy niczego przerysowywać przy ruchu
  wskaźnika).
- **Zmienna częstotliwość odświeżania (FreeSync)** na monitorach DisplayPort, które ją obsługują (48-144 Hz na obu
  monitorach stanowiska testowego), przy najwyższych częstotliwościach odświeżania monitora, także z włączonym HDR.
- **HDR** na rozruchowym wyświetlaczu DisplayPort, którego EDID obsługuje HDR10: macOS oferuje go w ustawieniach
  Wyświetlacze, a monitor dostaje metadane HDR (PQ) i BT.2020 z 10 bitami na składową, także w rozmiarach HiDPI „wygląda
  jak” (przy 60 Hz i najwyższym odświeżaniu monitora: rysowane w podwójnym rozmiarze i pomniejszane, ostre). HDR w rozmiarze
  poniżej 4K monitora działa na jego trybie 4K o tym samym odświeżaniu, przeskalowany w górę (mniej ostry).
- **Dźwięk przez DisplayPort**: każdy wyświetlacz DisplayPort jest wyjściem dźwięku, skonfigurowanym na podstawie własnego
  EDID, przez własny sterownik dźwięku GPU od Apple.
- **Uśpienie wyświetlacza i uśpienie systemu**: wyświetlacze usypiają się i budzą; system usypia się i budzi, a pulpit
  wraca na każdym wyświetlaczu kilka sekund po naciśnięciu klawisza (po utracie zasilania karta jest inicjalizowana od
  zera).
- **Zimny start**: silnik wyświetlania można uruchomić z własnym firmware'em wyświetlania kexta i włączyć od zera, nawet po
  resecie karty (`rdna4-dmubload`, `rdna4-dcninit`, `rdna4-coldboot`).

### Metal

Sterownik ma własny sterownik Metal dla karty: wtyczkę Metal (`AMDRadeonRDNA4MTLDriver.bundle`), którą ładuje Metal.framework
od Apple, działającą na własnym akceleratorze i własnym mechanizmie wysyłania poleceń sterownika — natywny Metal, bez
wirtualnego GPU. WindowServer i aplikacje używają go domyślnie (`src/kext/common/trial.cpp`; `rdna4-accel`, `rdna4-nativews`). Shadery
przychodzą w formacie AIR od Apple i są tłumaczone na gfx1201 przez program pomocniczy (`src/gpubundle/helpers/air2amdgpu/air2amdgpu.cpp`, LLVM).

- Pulpit: WindowServer komponuje obraz na karcie, a silnik wyświetlania karty wysyła go na ekran. Okno logowania, Dock,
  Liquid Glass z rozmytym szkłem, okna aplikacji, animowane tapety.
- Obliczenia (także pośrednie dispatche) i blity; rysowanie w każdej postaci (indeksowane, instancjonowane, pośrednie,
  primitive restart), deskryptory wierzchołków (także z dynamicznymi krokami), do ośmiu załączników kolorów, mieszanie
  kolorów (także dual-source blending), testy głębi i szablonu (stencil), multisampling 2x, 4x i 8x, sRGB, tekstury z
  poziomami mip, widoki i tablice tekstur, tekstury 3D, IOSurface.
- **Ray tracing**: struktury akceleracji (trójkąty, prostopadłościany otaczające, krzywe i instancje), zapytania o promienie
  (ray queries) i funkcje przecięć w shaderach, na akceleratorach promieni karty — cienie liczone metodą ray tracingu w
  MetalQuake.
- Gry 3D: MetalQuake z HDR na ekranie 4K przy około 160 klatkach na sekundę.
- Shadery mesh i object, teselacja, wskaźniki do funkcji, biblioteki dynamiczne, binary archives, pośrednie bufory
  poleceń (kodowane przez CPU lub shader), zapytania o zasłonięcie, raster order groups, placement heaps, MSAA 8x,
  tekstury z kompresją BC i znaczniki czasu GPU.
- WebGL w Safari i Chrome (proces GPU Safari, działający w piaskownicy, może ładować bundle dzięki `rdna4-webkitgpu`,
  domyślnie włączonemu).
- `tools/metal/m1/mtlprobe.m` to sprawdza (`mtlprobe all`).

**Parawirtualne GPU od Apple** (domyślne przed 0.4.0; teraz `rdna4-accel=0 rdna4-pvgpu=1`) pozostaje alternatywą: macOS
zawiera sterownik Metal dla parawirtualnego GPU swoich maszyn wirtualnych (`AppleParavirtGPU`), a przy `make PVGPU=1` kext
odgrywa na karcie rolę jego hosta (`src/kext/pvgpu/pvgpu.cpp`) i wykonuje strumień poleceń Apple na RX 9070. Nie ma ono ray tracingu,
stert Metal (heaps), buforów argumentów ani pośrednich buforów poleceń i daje shaderom najwyżej 16 tekstur na etap, więc
niektóre aplikacje (WebGL w Chrome przez Dawn) na nim nie działają.

### OpenGL

OpenGL 4.1 w macOS działa na Metal (`AppleMetalOpenGLRenderer`), a więc na karcie przez urządzenie Metal sterownika
(`rdna4-accelgl`, domyślnie włączone), dzięki czemu programy OpenGL rysują na karcie bez zmian: kitty, Mixxx, Sublime Text.
Tylko z rendererem z Tahoe 26.6.2 (kext łata go podczas ładowania).

### Vulkan

- **Przez MoltenVK** na Metal: aplikacje i gry Vulkan działają jak na każdym Macu. Własne urządzenie Metal sterownika ma
  bufory argumentów Metal, więc MoltenVK działa na nim bez zmian; na parawirtualnym sterowniku Apple (któremu ich
  brakuje) `src/gpubundle/vulkan/moltenvk/install.sh` (raz na użytkownika) je wyłącza.
- **RADV**, sterownik Vulkan z Mesy, zbudowany dla macOS (`make mesa`, `src/gpubundle/vulkan/`): Vulkan na karcie bez
  Metal, w oknach (`VK_EXT_metal_surface`), do sześciu programów jednocześnie. Programy używające loadera Khronos
  znajdują go przez manifest w bundle sterownika (poniżej); `src/gpubundle/vulkan/radv-app.sh` tworzy kopię aplikacji
  zbudowanej z MoltenVK, która działa na RADV.

### Wideo

Silnik wideo karty (VCN 5.0) i dekoder JPEG, przez Vulkan Video w RADV:

- **Dekodowanie dla wideo w samym macOS** (VideoToolbox: QuickTime Player, Safari, podglądy w Zdjęciach): H.264, HEVC (Main,
  Main 10, obrazy HEIC), VP9 (8 i 10 bitów) i AV1 (8 i 10 bitów), do 4K, oraz Motion JPEG.
- **Kodowanie** przez własne sprzętowe kodery VideoToolbox („Apple H.264 (HW)”, „Apple HEVC (HW)”) i własny koder AV1
  sterownika (8 bitów 4:2:0, około 500 fps w 1080p), więc eksporty AVFoundation i aplikacje, które proszą o kodowanie
  sprzętowe, używają karty. Nagrania ekranu (pasek narzędzi Zrzut ekranu, QuickTime, `screencapture -v`) też są kodowane na
  karcie.
- `ffmpeg -hwaccel vulkan` dekoduje i koduje na karcie przez RADV.

Domyślnie włączone; `rdna4-vcn=0` pozostawia silnik wideo wyłączony, `rdna4-gva=0` pozostawia wideo macOS w trybie
programowym. Szczegóły są w `docs/vcn-plan.md` i `docs/jpeg-plan.md`.

### Skalowanie obrazu i ustawienia gier

- **MetalFX** na karcie: jego przestrzenny upscaler jako AMD FSR 1 i czasowy upscaler jako AMD FSR 3.1 (ustawienia MetalFX
  w Quake II i MetalQuake).
- Na karcie Tweaks w [RDNA4 Gadget](#rdna4-gadget): **Super Resolution** (FSR 1 dla gier renderowanych poniżej rozmiaru
  ekranu, ze skalą renderowania), **Anti-Lag** (Anti-Lag 2 dla gier Vulkan, które mają go wbudowanego).

### Szeregowanie zadań

Praca graficzna każdej aplikacji trafia do jej własnej kolejki sprzętowej, szeregowanej przez firmware MES karty
(`rdna4-mes`, domyślnie włączone; `rdna4-mes=0` umieszcza wszystkie aplikacje na jednym ringu graficznym, jak wcześniej).
Kolejka WindowServera jest utrzymywana krótka (`rdna4-mesdepth=1`), więc klatka aplikacji nie czeka za kilkoma klatkami
WindowServera. Aplikacja Vulkan (RADV) trzyma na ringu graficznym tylko jedno zgłoszenie (submission) naraz
(`rdna4-n48ndepth=1`), więc pulpit nie czeka za kolejką gry; `sudo sysctl debug.rdna4_n48nmes=1` (lub `rdna4-n48nmes`)
daje zamiast tego aplikacjom Vulkan własne kolejki MES, jako test. `tools/rig/gpu-timeline.py` zapisuje, co i kiedy
wykonywało się na karcie.

### Obliczenia

`rdna4-run` i `librdna4` uruchamiają na karcie kernele gfx1201 (w postaci, w jakiej buduje je clang) z programów działających jako
root: bufory w VRAM, transfery DMA, dispatch 3D, każdy klient we własnej przestrzeni adresowej. SGEMM z wydajnością 10-12 TFLOPS,
jednostki macierzowe (WMMA) 99 TFLOPS w FP16. Zobacz *Środowisko uruchomieniowe obliczeń* poniżej.

### Uczenie maszynowe (MLX)

**Eksperymentalnie, od 0.5.10.** [MLX](https://github.com/ml-explore/mlx) firmy Apple, zbudowane dla x86_64 z włączonym backendem
Metal (jedna linia w `CMakeLists.txt`), działa na urządzeniu Metal sterownika. Wszystkie 72 operacje, które sprawdza
`test/mlx-ops.cpp`, dają poprawne wyniki, a liczby losowe (`mx.random`) działają. Mnożenie macierzy 4096x4096 osiąga około 28
TFLOPS w FP32, a na jednostkach macierzowych karty 124 TFLOPS w FP16.

BF16 też korzysta z jednostek macierzowych, a wśród sprawdzanych operacji są mnożenia macierzy skwantyzowanych. Dotąd testowano
tylko pojedyncze operacje, a nie cały model, na przykład językowy.

### Zarządzanie energią

- Firmware zarządzania energią uruchamia swoje funkcje: zegar grafiki podąża za obciążeniem (3,2 GHz pod obciążeniem,
  około 250 MHz w spoczynku), zegary wyświetlania są utrzymywane na poziomie, jakiego potrzebują wyświetlacze.
- Czujniki: temperatura, pobór mocy, zegary i aktywność (`rdna4-run sensors`), także w `PerformanceStatistics` akceleratora
  pod kluczami, których używają sterowniki AMD od Apple, więc historia GPU w Monitorze aktywności, AMD Power Gadget i iStat
  je odczytują.
- **GFXOFF**: blok graficzny wyłącza zasilanie, gdy był bezczynny przez 100 ms (około 3 W mniej przy nieruchomym obrazie;
  `rdna4-gfxoff=0` to wyłącza), także gdy MES szereguje kolejki aplikacji (`sudo sysctl debug.rdna4_mesgfxoff=0` utrzymuje
  go wtedy zasilanym). Gdy pracuje aplikacja (nie WindowServer), pozostaje zasilony: przez 250 ms po rysowaniu i 2 s po
  dispatchu obliczeń (`debug.rdna4_gfxoff_gfx_ms`, `debug.rdna4_gfxoff_ms`), a praca obliczeniowa prosi firmware
  zarządzania energią o jego profil COMPUTE (`debug.rdna4_workload`). Zegar pamięci skaluje się przy włączonych
  wyświetlaczach.
- **Sterowanie wentylatorami**: własna krzywa karty lub niestandardowa, pięciopunktowa, łącznie z zatrzymaniem
  wentylatorów (zero RPM) ([RDNA4 Gadget](#rdna4-gadget)).
- Trwałe ustawienia: `sudo sysctl debug.rdna4_settings="on rdna4-gfxcap=2000"` (zmienna NVRAM `rdna4-settings`), stosowane
  przy każdym rozruchu, z niższym priorytetem niż argument rozruchowy o tej samej nazwie, dla `rdna4-pvcursor`,
  `rdna4-accelgl`, `rdna4-head2dp`, `rdna4-pvfast`, `rdna4-hotplug` i `rdna4-gfxcap`. Rozruch, który nie przetrwa dwóch
  minut, wyłącza je.

## RDNA4 Gadget

<div align="center">

![RDNA4 Gadget: odczyty na pasku menu oraz karty okna Driver, Tweaks, Fans i Gadget](../images/gadget.gif)

</div>

Aplikacja na pasku menu do obsługi karty i sterownika. Instalator umieszcza `RDNA4Gadget.app` w /Applications;
`make gadget` buduje ją z `src/gadget`. Wymaga macOS 13 lub nowszego.

- **Odczyty**: temperatura karty, a na życzenie także jej pobór mocy, na pasku menu. Kliknięcie pokazuje temperaturę
  najgorętszego punktu (hotspot), zegary GPU i pamięci, obciążenie, wentylator i zajętą pamięć wideo, z wykresami
  temperatury i poboru mocy z ostatnich dwóch minut.
- **Driver**: zainstalowana wersja obok najnowszego wydania, z powiadomieniem, gdy wyjdzie nowe. Tu instaluje się,
  aktualizuje i usuwa sterownik: kext trafia na partycję EFI, z której uruchomił się OpenCore, a stary plik `config.plist`
  jest zachowywany, żeby można było do niego wrócić. Buildy testowe są proponowane tylko na życzenie.
- **Tweaks**: Super Resolution (AMD FSR 1) ze skalą renderowania i wyostrzaniem, MetalFX przez AMD FSR, FSR 4 dla gier
  Windows pod Wine, Anti-Lag i Anti-Lag 2.
- **Fans**: własna krzywa wentylatorów karty lub niestandardowa, pięciopunktowa, oraz to, czy wentylatory zatrzymują się,
  gdy karta jest chłodna (zero RPM).
- **Inne wtyczki GPU**: klucze SMC wtyczki GPU dla VirtualSMC (`TGDD`, `TG0P`, ...) są pokazywane, jeśli taka wtyczka
  jest.
- **Języki**: aplikacja używa języka macOS, w tych samych 18 językach co ten README.

## Instalacja

Od wersji 0.6.0 instalator robi wszystko, łącznie z partycją EFI:

1. Włącz **Lilu 1.7.1 lub nowsze** w `Kernel → Add` i ustaw `csr-active-config`, `SecureBootModel` oraz BIOS tak, jak
   opisują [Ustawienia OpenCore](#ustawienia-opencore): o dwóch pierwszych instalator tylko ostrzega i żadnego nie
   zmienia. Trzymaj na pendrivie działającą kopię swojej partycji EFI.
2. Otwórz `AMDRadeonRDNA4-<version>.dmg`, a w nim pakiet. Nie jest podpisany, więc za pierwszym razem macOS go
   odrzuci: wejdź w **Ustawienia systemowe → Prywatność i ochrona** i kliknij **Otwórz mimo to**. Albo w Terminalu:
   `sudo installer -pkg AMDRadeonRDNA4-<version>.pkg -target /`.
3. Instalator znajduje partycję EFI, z której wystartował OpenCore, montuje ją, kopiuje tam kext, dodaje go do
   `config.plist` po Lilu, wyłącza inne kexty graficzne i ustawia `boot-args`, `NVRAM → Delete` oraz
   `ResizeAppleGpuBars`. Poprzedni `config.plist` i kext zostają w `EFI/rdna4-backups`. Jeśli nie może tego zrobić
   bezpiecznie (brak Lilu, vault, OpenCore na dwóch partycjach), podaje powód i niczego nie zmienia.
4. Uruchom komputer ponownie.

### Ręcznie

1. Użyj **Lilu 1.7.1 lub nowszego**.
2. Skopiuj `AMDRadeonRDNA4.kext` (z wydania lub z `Build/AMDRadeonRDNA4-<version>-RELEASE/`) do `EFI/OC/Kexts/` i dodaj
   wpis w `Kernel → Add` **po Lilu**:

   | Klucz | Wartość |
   |-----|-------|
   | `BundlePath` | `AMDRadeonRDNA4.kext` |
   | `ExecutablePath` | `Contents/MacOS/AMDRadeonRDNA4` |
   | `PlistPath` | `Contents/Info.plist` |
   | `Arch` | `x86_64` |
   | `Enabled` | `true` |

   Nie trzeba podpisywać kodu, zmieniać SIP ani zatwierdzać kexta: OpenCore wstrzykuje go do kolekcji rozruchowej (boot
   collection) tak samo jak Lilu.
3. Wyłącz inne kexty GPU (WhateverGreen), żeby nic innego nie przejęło karty.
4. *(Opcjonalnie)* Pełny, 2-MiB zrzut pamięci flash karty jako `ATY,bin_image` pod ścieżką PciRoot GPU w `DeviceProperties`.
   Bez niego sterownik odczytuje IP discovery z VRAM, a VBIOS z rozszerzeniowej pamięci ROM PCI (expansion ROM;
   `Discovery,Source` w ioreg pokazuje, skąd).
5. **Złagodź SIP i AMFI**, żeby macOS załadował bundle sterownika działający w przestrzeni użytkownika. Kext i bundle są
   podpisane ad hoc, a nie przez Apple, a bundle znajduje się w `/Library/GPUBundles` (jedynym miejscu, z którego Metal
   ładuje sterownik innego producenta), więc potrzebne są dwa ustępstwa — te same, których potrzebuje każdy porównywalny
   sterownik (w tym sterownik NVIDIA od nullmoth):
   - **Filesystem Protections wyłączone** w `csr-active-config` (bit `0x2`). Binarka platformy Apple, taka jak WindowServer,
     nie zmapuje biblioteki spoza Apple, dopóki są włączone, i dopiero to sprawia, że `amfi_get_out_of_my_way` w ogóle
     działa; nie da się tego obejść z poziomu kexta (dokładnie przetestowane na Tahoe 26.6.2). Hackintosh i tak działa
     z wyłączonym podpisywaniem kextów (bit `0x1`), więc `csr-active-config = 03000000` to zwykłe minimum (sterownik
     nullmoth używa luźniejszego `0A430000`).
   - **Złagodzone AMFI**, żeby podpisy ad hoc były akceptowane, jedno z:
     - `amfi_get_out_of_my_way=0x1` w `boot-args` (najprościej, tak działa główny system testowy), albo
     - [`AMFIPass.kext`](https://github.com/dortania/OpenCore-Legacy-Patcher/blob/main/payloads/Kexts/Acidanthera/AMFIPass-v1.4.1-RELEASE.zip)
       w `Kernel → Add` po Lilu — pozostawia walidację bibliotek przez AMFI włączoną dla reszty systemu. Na macOS
       nowszym, niż zna build kexta (Tahoe tego wymaga z v1.4.1), dodaj `-amfipassbeta` do `boot-args`.
6. Zainstaluj sterownik przestrzeni użytkownika (Metal, OpenGL, Vulkan) z `AMDRadeonRDNA4-<version>.pkg` z **tego
   samego wydania** co kext, z odznaczonym **Kernel extension** w panelu **Dostosuj**, a potem uruchom komputer
   ponownie. Co instaluje: [Metal, OpenGL i Vulkan](#metal-opengl-i-vulkan).

Podczas testów trzymaj sprawdzoną kopię swojej partycji EFI na pendrivie USB. `rdna4-off=1` wyłącza wtyczkę, a `-liluoff`
wszystkie wtyczki Lilu; macOS działa wtedy na swoim standardowym framebufferze.

### Ustawienia OpenCore

**Najpierw zainstaluj macOS**, z wyłączonym kextem lub z `rdna4-off=1`. Instalator macOS i tryb odzyskiwania (Recovery) nie
mają sterownika Metal z pakietu. Potem włącz kext i zainstaluj pakiet.

| Ustawienie | Wartość | Dlaczego |
|---|---|---|
| Lilu | 1.7.1 lub nowszy, w `Kernel → Add` przed tym kextem | Starszy Lilu sam się wyłącza na macOS 26 |
| Inne kexty GPU | WhateverGreen, NootRX i starsze kopie tego sterownika wyłączone, ich argumenty rozruchowe usunięte | Tylko jeden sterownik może przejąć kartę |
| `Misc → Security → SecureBootModel` | `Disabled` | Apple Secure Boot odrzuca kexty niepodpisane przez Apple |
| `csr-active-config` | `03000000` lub luźniejsze | Bit `0x2` pozwala WindowServerowi załadować sterownik Metal |
| `boot-args` | `amfi_get_out_of_my_way=0x1` (lub AMFIPass), bez starych opcji `rdna4-*` | Ustawienia domyślne nie wymagają opcji sterownika |
| `NVRAM → Delete → 7C436110-AB2A-4BBB-A880-FE41995C9F82` | wpisz `boot-args` i `csr-active-config` | W przeciwnym razie OpenCore zachowuje zapisaną wartość i loguje `ignored, exists` |
| BIOS | Above 4G Decoding włączone, CSM wyłączone | Wymagają tego apertury karty |
| Resizable BAR | Włączony lub wyłączony w BIOS-ie. Gdy jest włączony, `Booter → Quirks → ResizeAppleGpuBars` = `-1` (pełne 16 GiB) na macOS 26.5, 26.6 i 26.7.3, `10` (1 GiB) na innych; `0` daje 256 MiB | Sterownik PCI Apple ogranicza BAR do 1 GiB; kext znosi ten limit na macOS 26.5, 26.6 i 26.7.3 (`rdna4-rebar=0` go pozostawia). Gdzie indziej `-1` z włączonym Resizable BAR kończy się brakiem pulpitu. Z pełnym BAR bufory wysyłania danych (upload) są w VRAM. Przetestowano 256 MiB, 1 GiB i 16 GiB |
| USB | Mapa portów (na Tahoe USBToolBox 1.2.0 lub nowszy) | Bez niej klawiatura i mysz mogą w ogóle nie działać |
| Uśpienie systemu | Jeśli USB nie budzi komputera: USBWakeFixup i `SSDT-USBW` dla GPE twojej płyty głównej | Niektóre płyty budzą USB przez GPE, którego nic nie obsługuje (GPE 8 w głównym systemie testowym) |

`tools/package/efi.sh` (także w `Contents/Resources` bundle sterownika) to skrypt, który uruchamia instalator.
Znajduje i montuje partycję EFI, z której wystartował OpenCore, stosuje do niej te części tabeli, które dotyczą kexta,
argumentów rozruchowych, `NVRAM → Delete` i `ResizeAppleGpuBars`, i tworzy kopię zapasową; `--efi /Volumes/EFI`
wskazuje zamiast niej partycję już zamontowaną. SIP i Secure Boot tylko raportuje, nie zmieniając ich. Mimo to
zachowaj kopię na USB i najpierw spróbuj z `--dry-run`:

```bash
sudo sh tools/package/efi.sh install --kext AMDRadeonRDNA4.kext --dry-run
```

Sprawdzenie konfiguracji bez jej zmieniania:

```bash
sudo sh tools/package/efi.sh check
```

Powrót do `config.plist` i kexta sprzed ostatniej instalacji:

```bash
sudo sh tools/package/efi.sh remove
```

### Aktualizacja z 0.3.3

Wersja 0.4.0 nie wymaga argumentów rozruchowych: to, czego wymagała wersja 0.3, jest wbudowane, a pulpit działa teraz na
własnym akceleratorze sterownika (`rdna4-accel=4`), a nie na parawirtualnym GPU Apple. **Usuń argumenty rozruchowe sterownika
z 0.3** z `boot-args` w `config.plist` (`NVRAM → Add → 7C436110-AB2A-4BBB-A880-FE41995C9F82`) i pozostaw `boot-args` na liście
w `NVRAM → Delete` dla tego GUID (lub zresetuj NVRAM), żeby użyta została nowa wartość. W szczególności:

- `rdna4-pvgpu=1`: pozostawiony uruchamia parawirtualne GPU Apple obok natywnego pulpitu.
- `rdna4-compute=7`, `rdna4-gfx=2`, `rdna4-vm=1`, `rdna4-vmshared=…`, `rdna4-pvgpu-disp=…`, `rdna4-pvgpu-delay=…`, `rdna4-pvfast=1`,
  `rdna4-pvgl=…`, `rdna4-accel=4`, `rdna4-nativews=…`, `rdna4-dmubload=1`, `rdna4-dcninit=1`, `rdna4-head2dp=1`,
  `rdna4-syssleep=1`: teraz są to wartości domyślne.

Zachowaj tylko te argumenty rozruchowe, które celowo zmieniają wartość domyślną ([Argumenty rozruchowe](#argumenty-rozruchowe)),
oraz te, które nie należą do sterownika (`amfi_get_out_of_my_way=0x1`, argumenty Lilu). Potem zainstaluj kext i pakiet z tego
samego wydania (krok 6 powyżej zastępuje skrypty instalacyjne poszczególnych komponentów z 0.3) i uruchom komputer ponownie.

Wersja 0.4.0 wprowadza też bundle Metal w `/Library/GPUBundles`, którego 0.3.3 nie miała, więc **SIP i AMFI muszą być
złagodzone jak w kroku 5 powyżej**, nawet jeśli 0.3.3 działała bez tego. Bez tego rozruch dochodzi do przestrzeni
użytkownika, a potem zapętla się z `disallowing unsupported code signature page shift` i `unable to create a validated
cs_blob object`: to WindowServer odrzuca bundle, a nie awaria sterownika.

### Metal, OpenGL i Vulkan

`AMDRadeonRDNA4-<version>.pkg` (krok 6 powyżej) jest dołączany do każdego wydania; aby go zbudować samodzielnie:
`make PVGPU=1 all metal-helper mesa package` (tłumacz shaderów za pierwszym razem buduje LLVM dla x86_64 w `Build/llvm`, co
trochę trwa). W panelu **Dostosuj** instalatora można pominąć logi rozruchu i Vulkan. Instaluje:

| Wybór | Co |
|--------|------|
| Kernel extension (kext) | kext i jego ustawienia na partycji EFI; odznacz, aby zająć się EFI ręcznie |
| Sterownik Metal (wymagany) | bundle sterownika opisany poniżej; demony LaunchDaemon `org.rdna4.air2amdgpu` (tłumacz shaderów dla WindowServera, log `/var/log/rdna4-air2amdgpu.log`) i `org.rdna4.iop` (konfiguruje CoreDisplay przy każdym rozruchu, log `/var/log/rdna4-iop.log`); `/usr/local/bin/rdna4-run` |
| Logi rozruchu | LaunchDaemon `org.rdna4.logd`: log jądra z każdego rozruchu w `/var/log/rdna4` |
| Vulkan (RADV) | manifest RADV w `/usr/local/share/vulkan/icd.d`, gdzie szuka go loader Vulkan od Khronos |

Zastępuje to, co instalowały skrypty poszczególnych komponentów z 0.3. Aby go usunąć:
`sudo sh /Library/GPUBundles/AMDRadeonRDNA4MTLDriver.bundle/Contents/Resources/uninstall.sh` (najpierw wyłącza kext na partycji EFI).

Sterownik przestrzeni użytkownika to jeden bundle, `AMDRadeonRDNA4MTLDriver.bundle`, instalowany w `/Library/GPUBundles`,
jedynym miejscu, z którego Metal ładuje sterownik innego producenta:

| W `Contents/` | Co |
|----------------|------|
| `MacOS/AMDRadeonRDNA4MTLDriver` | sterownik Metal; kext wskazuje go Metalowi (`MetalPluginName`) |
| `Frameworks/AMDRadeonRDNA4.framework` | `librdna4`, klient środowiska uruchomieniowego kexta, z nagłówkami i ABI kexta, dla którego został zbudowany |
| `Frameworks/libvulkan_radeon.dylib` | RADV; `Resources/radeon_icd.json` to jego manifest dla loadera Vulkan od Khronos |
| `Helpers/` | tłumacz shaderów `air2amdgpu`, `rdna4-run`, `rdna4-iop`, `rdna4-logd`, `rdna4-fan-apply` |
| `PlugIns/RDNA4VideoDecoders.bundle` | dekodery wideo, które ładuje VideoToolbox |

Wszystko pozostaje wewnątrz bundle: piaskownica WindowServera nie pozwala mu mapować bibliotek z `/Library/Frameworks`. Metal
ładuje bundle z `/Library/GPUBundles` tylko przy wyłączonej ochronie systemu plików SIP (`csr-active-config` bit 1). Kext
i bundle muszą pochodzić z tego samego wydania (w 0.4.0 bundle zmienił nazwę z `AMDRadeonRDNA4Metal.bundle`).

Na potrzeby rozwoju `sudo src/gpubundle/install.sh <bundle>` podmienia tylko bundle sterownika na bundle z buildu.

Argumenty rozruchowe nie są potrzebne: ustawienia domyślne sterownika (`src/kext/common/trial.cpp`) to przyspieszony pulpit, WindowServer
i Metal na własnym akceleratorze sterownika. Aby zamiast tego użyć parawirtualnego GPU Apple na karcie (pulpit sprzed 0.4.0),
ustaw `rdna4-accel=0 rdna4-pvgpu=1`.

## Argumenty rozruchowe

Wszystkie bez początkowego myślnika (`name=1`). Opisane wyżej funkcje są domyślnie włączone; te argumenty je wyłączają lub
zmieniają (`=0` wyłącza każdą domyślnie włączoną funkcję).

| Argument rozruchowy | Działanie |
|----------|--------|
| `rdna4-off=1` | Wtyczka niczego nie przechwytuje i niczego nie uruchamia, nawet swojego logu; macOS działa na swoim standardowym framebufferze. |
| `rdna4-modeset=0` | Tylko tryb rozruchowy; bez przełączania trybów. |
| `rdna4-head2=0` | Brak wyświetlaczy obok wyświetlacza rozruchowego. |
| `rdna4-heads=<n>` | Ile wyświetlaczy obok wyświetlacza rozruchowego (1-3; domyślnie jeden na złącze). |
| `rdna4-head2dp=0` | Brak wyświetlaczy DisplayPort obok wyświetlacza rozruchowego (taki podłączony po rozruchu nie dostaje przyspieszanego wyświetlania). |
| `rdna4-hotplug=0` | Brak hot-plugu drugiego wyświetlacza (`1`: tylko logowanie stanu jego pinu). |
| `rdna4-syssleep=0` | macOS odmawia uśpienia systemu (jak przy każdej nieobsługiwanej karcie). |
| `rdna4-vrr=0` | Brak zmiennej częstotliwości odświeżania (FreeSync), a wraz z nią brak HDR (macOS potrzebuje zakresu taktowania, który ona wnosi). |
| `rdna4-hdr=0` | Brak trybów HDR. |
| `rdna4-audio=0` | Brak dźwięku przez DisplayPort (funkcja audio karty pozostawiona macOS). |
| `rdna4-gfxoff=0` | Blok graficzny nie jest wyłączany w spoczynku (GFXOFF, około 3 W mniej przy nieruchomym obrazie). |
| `rdna4-hdcp=0` | Bez HDCP: łącze z monitorami DisplayPort nie jest szyfrowane. |
| `rdna4-nosleep=1` | Uśpienie wyświetlacza nic nie robi (ekran pozostaje włączony). |
| `rdna4-rot180=1` | Odczytywanie scanoutu wyświetlacza rozruchowego obróconego o 180 stopni (HUBP `DCSURF_SURFACE_CONFIG.ROTATION_ANGLE`) i odpowiednie odbicie kursora sprzętowego, dla panelu zamontowanego do góry nogami (domyślnie wyłączone; `sysctl debug.rdna4_rot180=0/1` przełącza to w trakcie działania). |
| `rdna4-noedid=1` | Bez odczytu EDID (dla monitora, który źle się zachowuje na DDC). |
| `rdna4-boot4k=0` | Rozruchowy wyświetlacz HDMI za pasywnym adapterem DP++ pozostaje w trybie włączonym przez firmware. |
| `rdna4-accelbare=<0,1>` | Czy WindowServer widzi framebuffery sterownika bez monitora (`0`, domyślne przed Tahoe: monitor podłączony później się pojawia), czy nie (`1`, domyślne na Tahoe). |
| `rdna4-hpdmask=<bits>` | Piny hot-plug traktowane jako w stanie niskim (bit 0 HPD1), także `sysctl debug.rdna4_hpdmask`: monitor odłączony i podłączony bez dotykania kabla, do testowania hot-plugu. |
| `rdna4-dpdual-khz=<kHz>` | Zegar TMDS, jaki przyjmuje się dla pasywnego adaptera DP++. |
| `rdna4-accel=0` | WindowServer nie na własnym akceleratorze sterownika (domyślnie 4; po rozruchu, w którym go nie przetrwał, następny rozruch go pomija). |
| `rdna4-earlypresent=0` | Commity WindowServera czekają, aż jego rysowanie trafi na ring, jak wcześniej (domyślnie: czekają zamiast tego jego prezentacje (presents), więc w międzyczasie może rysować klatkę następnego wyświetlacza). |
| `rdna4-headvbl=0` lub `=1` | Przerwania VBL z wygaszania pionowego wyświetlaczy na własnym akceleratorze sterownika, wyłączone lub włączone (czas VBL w IOFramebuffer, według którego tykają display links, podąża wtedy za wyświetlaczem). Domyślnie włączone przed Tahoe, wyłączone na Tahoe. |
| `rdna4-accelgl=0` | OpenGL programowo na własnym akceleratorze sterownika (domyślnie 1: renderer GL-on-Metal od Apple na urządzeniu Metal sterownika; `sysctl debug.rdna4_accelgl` przełącza to dla aplikacji uruchomionych później). |
| `rdna4-webkitgpu=0` | Pozostawienie procesu GPU Safari, działającego w piaskownicy, zasadom systemu (domyślnie włączone: może ładować bundle sterownika, więc WebGL działa na karcie). |
| `rdna4-mes=0` | Praca graficzna każdej aplikacji na jednym ringu graficznym, nie we własnych kolejkach MES (domyślnie 6; `rdna4-mesdepth=<n>`: ile buforów poleceń WindowServera mieści jego kolejka, domyślnie 1, 0 = bez limitu; `rdna4-n48ndepth=<n>`: ile zgłoszeń aplikacji Vulkan (RADV) mieści naraz ring graficzny, domyślnie 1, 0 = bez limitu). |
| `rdna4-appheld=0` | Klatki okien aplikacji (drawables CAMetalLayer) rysowane w pamięci hosta, nie w VRAM (WindowServer odczytuje je wtedy przez magistralę); `rdna4-nativeheld=0` działa tak samo. Kext przekazuje oba ustawienia sterownikowi Metal, więc stosują się do nich także aplikacje w piaskownicy, które nie mogą odczytać argumentów rozruchowych. |
| `rdna4-vcn=0`, `rdna4-gva=0` | Brak sprzętowego wideo (silnik wideo i dekoder JPEG dla Vulkan Video, domyślnie włączone); wideo macOS (VideoToolbox) programowo (domyślnie: na karcie). |
| `rdna4-presentasync=1` | Kopiowanie i skalowanie przy prezentacji na drugim silniku DMA karty i w kolejce obliczeniowej, poza ringiem graficznym (`sysctl debug.rdna4_presentasync` przełącza to w trakcie działania). |
| `rdna4-gfxcap=<MHz>` | Najwyższy zegar grafiki (`0`: własny karty; także trwałe ustawienie, zobacz *Zarządzanie energią*). |
| `rdna4-compute=<0-7>` | Etap inicjalizacji obliczeń (domyślnie 7, ze środowiskiem uruchomieniowym; 3: tylko firmware zarządzania energią i zegary wyświetlania; `0` wyłączone). |
| `rdna4-gfx=0`, `rdna4-vm=0` | Brak ringu graficznego; brak osobnej przestrzeni adresowej dla każdego klienta (oba potrzebne dla Metal). |
| `rdna4-pvgpu=1` | Parawirtualne GPU na karcie (buildy `make PVGPU=1`): Metal, OpenGL, Vulkan przez MoltenVK (z `rdna4-accel=0`). |
| `rdna4-pvgpu-disp=<0-7>` | Które wyświetlacze należą do parawirtualnego GPU (domyślnie 7: wszystkie; WindowServer komponuje obraz na karcie). |
| `rdna4-pvgpu-delay=<s>` | Publikowanie parawirtualnego GPU po tylu sekundach od startu wtyczki (domyślnie 5). |
| `rdna4-pvcursor=0` | Brak kursora sprzętowego (WindowServer rysuje wskaźnik w każdej klatce). |
| `rdna4-pvgl=1` | OpenGL na urządzeniu parawirtualnego GPU (domyślnie wyłączone: na natywnym pulpicie OpenGL działa na własnym akceleratorze sterownika, `rdna4-accelgl`). |
| `rdna4-pvmac2=1` | Urządzenie parawirtualne zgłasza rodzinę GPU Mac 2: WebGL w Safari (w Chrome jeszcze nie działa). |
| `rdna4-pvscaled=0` | Brak trybów skalowanych większych niż monitor. |
| `rdna4-pvfast=0` | Każdy rozmiar z odświeżaniem najbliższym 60 Hz, a nie najszybszym. |
| `rdna4-linkup=1` | Łącze DisplayPort ekranu startowego jest trenowane do największego łącza monitora (HBR3), gdy tryb tego wymaga, dla 2560x1440 przy 200 i 240 Hz; `2`: przy starcie także łącze, które firmware pozostawił w obniżonym stanie (domyślnie wyłączone). |
| `rdna4-qhd2=<1-3>` | Drugi monitor DisplayPort 2560x1440 powyżej 60 Hz: 1 do 144 Hz, 2 do 165 Hz, 3 do tego, co przeniesie jego łącze (domyślnie wyłączone). |
| `rdna4-dmubload=0`, `rdna4-dcninit=0`, `rdna4-coldboot=1` | Firmware wyświetlania załadowany przez firmware, a nie własny kexta; silnik wyświetlania w stanie pozostawionym przez firmware, a nie uruchamiany od zera; prawdziwy zimny start ze zresetowanej karty. |
| `rdna4-dispclk=<MHz>`, `rdna4-dcfclk=<MHz>`, `rdna4-uclk=<MHz>`, `rdna4-fclk=<MHz>` | Minimalne zegary, o które prosi się firmware zarządzania energią (`rdna4-dispclk=0`: zegary pozostawione bez zmian, bez 4K). |
| `rdna4-vmshared=<0-2>`, `rdna4-hang=0` | Gdzie działają zadania obliczeniowe (2, domyślnie: przestrzenie adresowe z puli, jedna na aplikację; 1: dwie współdzielone kolejki jądra i osiem przestrzeni adresowych); odzyskiwanie po zawieszonym zadaniu wyłączone. |
| `rdna4-trap=0` | Bez obsługi pułapek shaderów: shader, który czyta lub zapisuje pamięć, której nie ma, albo nigdy się nie kończy, zatrzymuje pierścień graficzny do ponownego uruchomienia. |
| `rdna4-client-policy=root` | Klient środowiska uruchomieniowego obliczeń tylko dla roota. Domyślnie także dla zalogowanego użytkownika i WindowServera (aplikacji natywnego urządzenia Metal): tylko we własnej przestrzeni adresowej GPU (`rdna4-vm=1`) i bez wywołań dotyczących wyświetlania, czujników i zasilania. |
| `rdna4-nativews=0`, `rdna4-nativeheld=0` | Z parawirtualnym GPU: wtyczka Metal od Apple dla WindowServera (domyślnie 3: własna sterownika); cele renderowania WindowServera nie są trzymane w VRAM. |
| `rdna4-cursor=1` | Kursor sprzętowy bez parawirtualnego GPU (przez sterownik framebuffera Apple). |
| `rdna4-trace=1` | Logowanie każdego żądania, które sterownik framebuffera Apple kieruje do naszego. |
| `rdna4-gputimeline=1` | Zapisywanie, kiedy wykonało się każde zgłoszenie grafiki i Vulkan (także `sysctl debug.rdna4_gputimeline`; odczytuje to `tools/rig/gpu-timeline.py`). |
| `rdna4-pcidiag=1` | Logowanie stanu PCI karty przed i po dołączeniu (attach) sterownika. |
| `-rdna4dbg` | Logowanie debugowania Lilu dla wtyczki (buildy DEBUG Lilu). |

Opcje diagnostyczne i eksperymentalne (`rdna4-modedump`, `rdna4-dmubping`, `rdna4-dmubhist`, `rdna4-dmubver`, `rdna4-smuping`,
`rdna4-ihdump`, `rdna4-ih`, `rdna4-pspdump`, `rdna4-dptrain`, `rdna4-wakediff`, `rdna4-clocks`, `rdna4-coldprobe`,
`rdna4-lutbypass`, `rdna4-8bpc`, `rdna4-keepbpc`, `rdna4-pm`, `rdna4-sleeptest`, `rdna4-gfx*`, `rdna4-vm-*`, `rdna4-cursor*`,
`rdna4-pvgpu-class`, `rdna4-pvgpu-match`, `rdna4-accelcensus`, `rdna4-dscboot`, `rdna4-flip`, `rdna4-vbl`,
`rdna4-faultpage`, `rdna4-sleepkeep`, `rdna4-sleepabort`, `rdna4-steptrace`, `rdna4-ndrvdelay`, `rdna4-kextpoll`, `rdna4-jpegprobe`,
`rdna4-vpanub`, `rdna4-vrambench`, `rdna4-vrrprobe`, `rdna4-nativeapps`, ...) są opisane tam, gdzie są używane w `src/`,
oraz w `docs/` ([docs/index.md](../index.md)).

## Jak to działa

Na karcie bez sterownika macOS system steruje framebufferem firmware'u za pomocą ogólnego `IONDRVFramebuffer` od Apple i jego
rozruchowego NDRV, który zna jeden tryb i nic nie wie o monitorze. Każde żądanie, które ten sterownik kieruje do swojego
NDRV, przechodzi przez `IONDRVFramebuffer::doDriverIO`.

1. **Hook** (`src/kext/common/plugin.cpp`): Lilu przekierowuje `doDriverIO`; na żądania framebufferów na karcie Navi 48 odpowiada kext,
   na wszystkie inne kod Apple. (Samodzielny kext `IOFramebuffer` nie może się załadować: jego framework znajduje się
   w systemowej kolekcji jądra (system kernel collection), OpenCore wstrzykuje do rozruchowej, a Tahoe zamyka
   `/Library/Extensions` dla kextów podpisanych ad hoc.)
2. **Urządzenie** (`src/kext/display/device.cpp`): rejestry BAR5, VBIOS, IP discovery, potok włączony przez firmware, EDID monitorów,
   tabela trybów.
3. **Odpowiedzi** (`src/kext/display/ndrv.cpp`): na pytania o tryby, timingi, stan połączenia, EDID i zasilanie wyświetlacza kext
   odpowiada na podstawie własnego stanu; kod Apple zachowuje stronę IOFramebuffer (buforowanie trybów, konsola,
   zarządzanie energią).
4. **Wyświetlacze**: przełączanie trybów, dodatkowe potoki, trenowanie łącza i usypianie trafiają do silnika wyświetlania,
   głównie przez polecenia mikrokontrolera wyświetlania (DMUB), tak jak robi to `amdgpu` (`src/kext/display/modeset.cpp`,
   `src/kext/display/pipe2/pipe2.cpp`, `src/kext/io/dp/dptrain.cpp`).
5. **Obliczenia** (`src/kext/compute/compute.cpp`, `src/kext/compute/runtime.cpp`): PSP ładuje firmware, potem uruchamiają się SMU, silniki grafiki
   i obliczeń, silniki kopiowania i tablice stron GPU.
6. **Metal** (`make PVGPU=1`): domyślnie kext publikuje własny akcelerator (`src/kext/accel/rdna4accel.cpp`,
   `src/kext/accel/ioaccel_thunks.S`) i wskazuje Metalowi swój bundle sterownika Metal, a WindowServer i aplikacje działają na nim;
   strumień poleceń jest wysyłany przez środowisko uruchomieniowe kexta (`src/kext/compute/n48nkext.cpp`), a shadery tłumaczy z AIR
   `air2amdgpu`. Z `rdna4-accel=0 rdna4-pvgpu=1` kext zamiast tego odgrywa rolę hosta dla `AppleParavirtGPU` od Apple
   (`src/kext/pvgpu/pvgpu.cpp`) i wykonuje jego strumień poleceń na karcie. W obu przypadkach obraz na wyświetlacze wysyła silnik
   wyświetlania karty (`src/kext/pvgpu/pvscanout.hpp`).

To, co ustaliła każda warstwa, jest publikowane w rejestrze I/O Kit (`AtomBIOS,*`, `Discovery,*`, `Pipe,*`, `Modes,Count`,
`VRAM,TotalMB`, ...), widocznym przez `ioreg`.

## Środowisko uruchomieniowe obliczeń

Z `rdna4-compute=7` kext publikuje `RDNA4ComputeService`, a programy uruchomione jako root mogą wykonywać kernele gfx1201
w postaci, w jakiej buduje je clang (`clang -target amdgcn-amd-amdhsa -mcpu=gfx1201`, potem `ld.lld -shared`):

```sh
sudo rdna4-run info                   # etap, sterta, przestrzeń adresowa klienta
sudo rdna4-run selftest               # kernele z LDS i barierami, każdy wynik sprawdzany
sudo rdna4-run bench                  # transfery, przepustowość VRAM, SGEMM i WMMA w porównaniu z CPU
sudo rdna4-run sensors                # temperatura, pobór mocy, zegary
sudo rdna4-run load k.hsaco my_kernel # ładuje obiekt kodu, opisuje kernel
```

Z poziomu C, `src/gpubundle/include/librdna4.h`:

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

Kernele dostają swoje kernargs, do 64 KiB LDS na grupę roboczą i do 16 KiB pamięci scratch na linię (lane); te, które żądają
wskaźników dispatch lub kolejki, są odrzucane przy ładowaniu, a powód trafia do logu jądra.

## Budowanie

Sklonuj z podmodułami (`git clone --recursive` lub `git submodule update --init`; znajdują się w `lib/`).

```sh
tools/build/fetch-linux.sh      # jednorazowo: części Linuksa, z których budowany jest kext (lib/linux, sparse)
tools/build/fetch-firmware.sh   # jednorazowo: firmware AMD do inicjalizacji obliczeń (zestawy obu układów), do lib/linux-firmware/amdgpu/
make                            # kext i programy (x86_64, macOS 11 i nowsze)
make PVGPU=1                    # ścieżka Metal: domyślnie własny sterownik Metal (OpenGL, Vulkan przez MoltenVK), parawirtualnie z rdna4-pvgpu=1
make PVGPU=1 metal-helper       # tłumacz shaderów dla niej
make mesa && make vkcube        # RADV i vkcube od Khronos
make metal-driver               # AMDRadeonRDNA4MTLDriver.bundle: sterownik Metal z librdna4, RADV i programami pomocniczymi
make package                    # AMDRadeonRDNA4-<version>.pkg i .dmg: kext, bundle i jego demony w jednym instalatorze
make package GADGET=0           # to samo bez aplikacji paska menu, która wymaga Xcode
make CONFIG=DEBUG               # bez optymalizacji, ze zdefiniowanym DEBUG
make test                       # testy po stronie hosta: parsery, fixtures EDID, plany silników wyświetlania w porównaniu z Linuksem
make clean                      # to, co zbudował make (make distclean: cały Build/)
tools/build/amdxc64.sh          # opcjonalnie: amdxc64.dll z Protona z lib/wine (sparse), dla FSR 4 w grach D3D12 pod Wine
```

Wyniki trafiają do `Build/AMDRadeonRDNA4-<version>-<RELEASE|DEBUG>/` (kext, bundle sterownika i `bin/` z programami);
`make product-dir` wypisuje ten katalog. `Makefile` działa z GNU make 3.81 dostarczanym z macOS i z BSD make;
`AMDRadeonRDNA4.xcodeproj` jest dla niego nakładką.

Bez Xcode do `make metal-driver` i `make package GADGET=0` wystarczą jego Command Line Tools: biblioteki Metal bundle tworzy
wtedy kompilator, który macOS ma dla aplikacji (`tools/metal/metalc.m`). Tak utworzone biblioteki wymagają wersji macOS, na
której powstały, lub nowszej: to, co mają instalować inni, buduj za pomocą Xcode.

Na **Linuksie / WSL**, z toolchainem [osxcross](https://github.com/tpoechtrager/osxcross) zbudowanym z macOS SDK
(ld64 od Apple jest potrzebny do bundle kextów): `tools/build/build-osxcross.sh`. `make test` wymaga tylko clang.

## Testowanie w maszynie wirtualnej

Buildy `VMTEST=1` obsługują też `vmware-svga` z QEMU (bez pracy na rejestrach, EDID z fixture, przełączanie trybów zmienia
rozmiar wyświetlacza maszyny wirtualnej), dla gościa [OSX-KVM](https://github.com/kholia/OSX-KVM):

```sh
tools/build/build-osxcross.sh VMTEST=1
tools/vm/vm-opencore.sh --kext "$(make -s product-dir VMTEST=1)"/AMDRadeonRDNA4.kext --lilu ~/kexts/Lilu.kext
```

`emu/` zawiera model RX 9070 XT dla QEMU (jej tożsamość PCI, BAR-y, stan rejestrów pozostawiony przez GOP, działające
silniki dla tego, co kext odpytuje, sterownik GOP w jej option ROM), więc build dla prawdziwej karty wykonuje w maszynie
wirtualnej własne ścieżki kodu: `tools/vm/emu-build.sh`, potem `tools/vm/emu-boot.sh`. Urządzenie QEMU jest na licencji
GPL-2.0-or-later, a sterownik GOP na licencji BSD-2-Clause-Patent; reszta repozytorium jest na licencji BSD-3-Clause.

## Dokumentacja

Czym jest każdy katalog i plik źródłowy: [docs/index.md](../index.md). Notatki projektowe i pomiary parawirtualnego GPU są
w `docs/m0-pvgpu.md` i `docs/m1-stream.md`, a natywnego sterownika Metal w `docs/native-metal-spike.md`.

## Wydajność

Zmierzono 2026-12-27 z wersją 0.6.0 na karcie RX 9070 XT z włączonym Resizable BAR, z procesorem Ryzen 7 9700X i systemem macOS
Tahoe 26.6.2. Każda wartość to mediana z trzech przebiegów.

**Punktem odniesienia w testach projektu jest Mac z Apple M5** (8-rdzeniowy GPU, 16 GB, macOS 26.5.2): testy Metal z `test/`
uruchamiane są także na nim, a wyniki karty porównuje się z wynikami sterownika Apple. Tabele podają jego szybkość dla porównania.
Jedno to karta graficzna do komputera stacjonarnego, drugie to GPU wbudowany w procesor, więc porównują one dwie maszyny, a nie
dwa sterowniki.

| Test | RX 9070 XT | Apple M5 |
|---|---|---|
| Mnożenie z dodawaniem w FP32 | 40 TFLOPS | 3.0 TFLOPS |
| Program obliczeniowy czytający i zapisujący bufory po 4 MiB | 3230 GB/s | 299 GB/s |
| Program obliczeniowy czytający i zapisujący bufory po 256 MiB | 575 GB/s | 130 GB/s |
| Kopiowanie buforów po 4 MiB | 2220 GB/s | 300 GB/s |
| Kopiowanie buforów po 256 MiB | 574 GB/s | 133 GB/s |
| Wywołania rysowania: 1000 | 1.11 ms | 0.25 ms |
| Wywołania rysowania: 10000 | 11.2 ms | 0.77 ms |
| Budowa struktury przyspieszającej dla 131072 trójkątów | 23 ms | 3.9 ms |
| Promienie na wzgórza ze 131072 trójkątów, z kamery | 6700 mln/s | 3950 mln/s |
| Promienie na wzgórza ze 131072 trójkątów, w losowych kierunkach | 2080 mln/s | 2650 mln/s |
| Promienie na 131072 rozproszone trójkąty, z kamery | 878 mln/s | 1570 mln/s |
| Promienie na 131072 rozproszone trójkąty, w losowych kierunkach | 514 mln/s | 340 mln/s |
| Promienie na 2000 kopii siatki, z kamery | 1530 mln/s | 1960 mln/s |
| Promienie na 2000 kopii siatki, w losowych kierunkach | 721 mln/s | 1040 mln/s |

Szybkości przesyłania liczą bajty odczytane i zapisane. M5 jest szybszy w wywołaniach rysowania, w budowie struktur
przyspieszających i w czterech z sześciu testów promieni.

| Gry na karcie | Wynik |
|---|---|
| vkQuake (MoltenVK), `timedemo demo1`, 1920x1080 | 139.5 fps |
| vkQuake2, `timedemo` `demo1.dm2`, 5120x2880 | 247 fps |
| OpenMW RTX, path tracing w Vulkanie, 1920x1080, liczony w 1280x720 | 118.0 fps |

| MLX: Iloczyn macierzy | RX 9070 XT | Apple M5 |
|---|---|---|
| 1024x1024, FP32 | 14.1 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP32 | 25.4 TFLOPS | 2.8 TFLOPS |
| 4096x4096, FP32 | 28.0 TFLOPS | 2.8 TFLOPS |
| 1024x1024, FP16 | 29.7 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP16 | 84.9 TFLOPS | 2.9 TFLOPS |
| 4096x4096, FP16 | 124.1 TFLOPS | 3.1 TFLOPS |

Na karcie działało MLX 0.34.0. Na M5 działało MLX 0.32.1 w wersji budowanej przez Homebrew, bez programów dla akceleratorów
neuronowych M5; wersji, która je ma, nie mierzono. Gdy jedna lub obie macierze są transponowane, FP32 osiąga na karcie od 14 do 31
TFLOPS.

Programy to `test/metal-bench.m`, `test/ray-bench.m` i `test/mlx-matmul.cpp`.

## Znane problemy

### Monitory i tryby

- Na Tahoe wyświetlacz, który nie był podłączony przy rozruchu, nie włącza się po późniejszym podłączeniu: uruchom
  komputer ponownie z podłączonym wyświetlaczem. (`rdna4-accelbare=0` pokazuje WindowServerowi nieużywane porty jak przed
  Tahoe, gdzie to działa; na Tahoe niesprawdzone).
- Szybkie tryby DisplayPort bez DSC są obliczane tylko dla ekranu startowego na pierwszym złączu DisplayPort karty, do 3840x2160.
  Na innych złączach i w szerszych trybach ekran pozostaje w wolniejszym trybie, jeśli tabela kexta nie zawiera danego czasu.
  Wystarczy zgłoszenie z nazwą monitora i liniami `modes:` z logu, żeby został dodany.
- Display Stream Compression (DSC, dla trybów takich jak 3840x2160 przy 120, 144 i 240 Hz) działa tylko na rozruchowym
  wyświetlaczu DisplayPort, na pierwszym złączu DisplayPort karty, z konsolą OpenCore w rozmiarze samego trybu. Mniejsza konsola wystarczy, gdy jest to jedyny podłączony wyświetlacz. Obok
  drugiego wyświetlacza może brakować trybu 4K przy 240 Hz. DSC nie działa na drugim wyświetlaczu.
- Tryby większe niż konsola OpenCore działają na rozruchowym wyświetlaczu DisplayPort tylko wtedy, gdy jest to jedyny
  podłączony wyświetlacz. Rozruchowy wyświetlacz HDMI pozostaje w rozmiarze konsoli, z wyjątkiem monitora 4K za pasywnym
  adapterem DP++. Ustawienie `Resolution` w OpenCore na `Max` pozwala uniknąć obu ograniczeń.
- Brak DisplayPort MST (monitory połączone łańcuchowo, huby MST i stacje dokujące).
- Brak HDMI 2.1 (FRL): HDMI kończy się na 600 MHz, czyli 3840x2160 przy 60 Hz.
- HDR działa tylko na rozruchowym wyświetlaczu DisplayPort, którego EDID obsługuje HDR10, a dane masteringu pozostawia się
  monitorowi.
- Brak dźwięku przez HDMI.

### Grafika, obliczenia i wideo

- Wykonanie poleceń zakodowanych przez shader sprawia, że CPU czeka na kartę, raz na każde wykonanie. Rysowanie z
  teselacją także, dopóki karta zapisuje jeszcze jego współczynniki.
- W trybie parawirtualnym (`rdna4-accel=0 rdna4-pvgpu=1`) nie ma ray tracingu, stert Metal, buforów argumentów ani pośrednich
  buforów poleceń, a tekstur jest najwyżej 16 na etap, więc WebGL w Chrome nie działa. Natywny sterownik (domyślny) ma to
  wszystko.
- OpenGL na karcie wymaga renderera z Tahoe 26.6.2; w innych wersjach Tahoe OpenGL działa programowo.
- Klatki, która już się wykonuje, nie można przerwać: karta przełącza się między pracą graficzną aplikacji tylko pomiędzy
  zadaniami, więc przy wymagającej grze pulpit może się zacinać. Rysowanie, które nigdy się nie kończy,
  zajmuje kartę przez około dwie sekundy, po czym jest przerywane, a jego aplikacja dostaje o tym informację.
- W oknach Chromium i Electrona czasami widać 64-pikselowe bloki starszego obrazu (zgłoszenie #114).
- Wideo w przeglądarkach może gubić klatki, co zaobserwowano przy jednym wyświetlaczu (zgłoszenie #112); zgłaszającemu
  pomogło `rdna4-headvbl=1`.
- Strumień VP9 lub AV1, który zmienia rozmiar między klatkami kluczowymi (skalowanie klatek referencyjnych), nie jest
  dekodowany, podobnie jak super-resolution w AV1. Zmiana rozmiaru na klatce kluczowej jest obsługiwana.
- HDCP: chronione treści (zakupy i wypożyczenia w aplikacji Apple TV, strumienie z DRM w Safari) nie są odtwarzane. Łącze z
  monitorem DisplayPort jest szyfrowane przez HDCP 2.2 lub 1.4, jeśli monitor to obsługuje (`rdna4-hdcp=0` to wyłącza;
  [docs/hdcp-plan.md](../hdcp-plan.md)); przez HDMI nie ma HDCP. FairPlay i tak raczej nie zaakceptuje własnego dekodowania wideo
  sterownika (zgłoszenie #109).

### Komputery i karty

- Karta musi obsługiwać podstawowy wyświetlacz firmware'u. Gdy podstawowe jest inne GPU (na przykład zintegrowane GPU
  Intela), obliczenia i Metal sterownika się nie uruchamiają.
- Zegar pamięci pozostaje na najwyższym poziomie, co zwiększa pobór mocy w spoczynku, gdy wyświetlacz inny niż rozruchowy działa w
  4K, gdy tryb wyświetlacza rozruchowego przekracza 600 MHz (4K przy 144 Hz) oraz w trybach, których okres wygaszania pionowego
  jest krótszy niż 600 us (większość wysokich częstotliwości odświeżania i wiele trybów 60 Hz z reduced blanking). Gdy ekrany
  śpią, jest zwalniany.
- Karty Navi 44 (RX 9060 XT, RX 9060) działały tylko na komputerach użytkowników. Na jednym z nich WindowServer zatrzymuje
  się podczas konfigurowania wyświetlaczy (zgłoszenie #42).
- Na RX 9070 GRE pod Sequoia 15.8.3 Weather.app kończy działanie przy otwieraniu (zgłoszenie #108).
- Karta przekazana (passthrough) do maszyny wirtualnej (Proxmox, VFIO) może zawiesić hosta, gdy macOS został wyłączony lub
  uruchomiony ponownie i maszyna wirtualna startuje jeszcze raz (zgłoszenie #130).
- Na jednej karcie RX 9070 XT (Tahoe 26.7.5) Metal nie uruchamia się z włączonym Resizable BAR, a z wyłączonym ekran 4K
  migocze. Przyczyna nie jest jeszcze znana (zgłoszenie #201).

## Licencja

AMDRadeonRDNA4 jest udostępniany na licencji [BSD 3-Clause License](../../LICENSE), copyright (c) 2026 Sunneva N. Mariu.
Wydanie zawiera też komponenty na ich własnych licencjach, w tym firmware AMD: wymienia je
[docs/licenses.md](../licenses.md). Urządzenie QEMU w `emu/` jest na licencji GPL-2.0-or-later, a jego sterownik GOP na
licencji BSD-2-Clause-Patent; żadne z nich nie wchodzi w skład wydania.
