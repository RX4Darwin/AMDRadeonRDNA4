<div align="center">

[English](../../README.md) | [Français](README.fr.md) | [Español](README.es.md) | [Português](README.pt-BR.md) | [Deutsch](README.de.md) | [Dansk](README.da.md) | [Svenska](README.sv.md) | [Íslenska](README.is.md) | [Polski](README.pl.md) | [Türkçe](README.tr.md) | [العربية](README.ar.md) | [فارسی](README.fa.md) | [हिन्दी](README.hi.md) | [Русский](README.ru.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [조선말](README.ko-KP.md)

# AMDRadeonRDNA4

macOS를 위한 고유 RDNA 4 현시 및 그라픽 구동프로그람

지원하는 카드:

Radeon RX 9060 | Radeon RX 9060 XT | Radeon RX 9070 | Radeon RX 9070 XT | Radeon RX 9070 GRE | Radeon AI PRO R9700

[![CI](https://img.shields.io/github/actions/workflow/status/RX4Darwin/AMDRadeonRDNA4/ci.yml?branch=next&label=CI)](https://github.com/RX4Darwin/AMDRadeonRDNA4/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/RX4Darwin/AMDRadeonRDNA4?color=yellow)](../../LICENSE)
[![Arch](https://img.shields.io/badge/arch-x86__64-blue)](#지원하는-카드)
[![GPU](https://img.shields.io/badge/GPU-AMD%20Radeon%20RDNA4-red?logo=amd&logoColor=white)](#지원하는-카드)
[![OS](https://img.shields.io/badge/OS-macOS-grey?logo=apple&logoColor=white)](#macos-판본)
[![Issues](https://img.shields.io/github/issues/RX4Darwin/AMDRadeonRDNA4?color=yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/issues)
[![PRs](https://img.shields.io/badge/PRs-welcome-yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/pulls)
[![Release](https://img.shields.io/github/v/release/RX4Darwin/AMDRadeonRDNA4?color=orange)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases/latest)
[![Contributors](https://img.shields.io/github/contributors/RX4Darwin/AMDRadeonRDNA4?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/graphs/contributors)
[![Downloads](https://img.shields.io/github/downloads/RX4Darwin/AMDRadeonRDNA4/total?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases)
[![Stars](https://img.shields.io/github/stars/RX4Darwin/AMDRadeonRDNA4?style=flat)](https://github.com/RX4Darwin/AMDRadeonRDNA4/stargazers)

![이 Mac에 관하여: macOS Tahoe 26.6.2에서의 AMD Radeon RX 9070 XT 16 GB](../images/about-this-mac.webp)

</div>

> 이것은 번역본이다. 내용이 서로 다를 경우에는 영어판 [README](../../README.md)를 기준으로 한다.

x86_64 Hackintosh에서 AMD Radeon **RDNA 4** 그라픽카드(Navi 48: RX 9070 XT, RX 9070, RX 9070 GRE, Radeon AI PRO R9700;
Navi 44: RX 9060 XT, RX 9060)를 구동하는 macOS 구동프로그람이다. OpenCore가 주입하는 **Lilu 플러그인**이며
MacKernelSDK를 리용하여 구축한다. Apple Silicon과 Linux/WSL에서 교차콤파일할수 있다.

macOS에는 RDNA 3이나 RDNA 4를 위한 구동프로그람이 없다. Apple의 AMD 지원은 RDNA 2에서 끝나며 RDNA 2 구동프로그람을
Navi 48로 위장하여 쓸수도 없다(그 명령흐름은 다른 구조의것이기때문이다). AMDRadeonRDNA4는 카드를 직접 구동한다:

- **현시장치**: DisplayPort와 HDMI로 4대까지, 모니터의 방식, 방식절환, 가동중련결(hot-plug),
  현시장치휴면과 체계휴면을 지원한다. 현시조종기(DCN 4.01)는 `amdgpu`의 display core를 본따서 kext가
  설정한다.
- **Metal, OpenGL 및 Vulkan**(탁상화면과 응용프로그람용): 구동프로그람은 자체 가속기우에서 동작하는 카드전용
  Metal 구동프로그람을 가지고있으므로 WindowServer가 카드에서 화면을 합성하고 Metal, OpenGL, Vulkan(MoltenVK를
  통하여) 응용프로그람들이 카드에서 그린다. 이것이 기정동작이며 가상 GPU는 쓰지 않는다(`make PVGPU=1`로 구축).
  macOS의 준가상 GPU 구동프로그람은 대안으로 남겨두었다(`rdna4-accel=0 rdna4-pvgpu=1`).
- **계산**: GFX12 명령처리기와 그 링들, 기억기관리, gfx1201 커널을 위한 계산실행환경을 모두 처음부터 새로
  작성하였다.

판본별 변경내용은 [CHANGELOG.md](../../CHANGELOG.md)에, 분기, 판번호와 발행에 대해서는
[CONTRIBUTING.md](../../CONTRIBUTING.md)에 있다. 2026년 10월까지 이 구동프로그람의 이름은 RDNA4FB였으며 오래된
기록화일들에는 그 이름이 남아있다.

## 지원하는 카드

| 카드 | 칩 | PCI ID (개정번호) | 상태 |
|---|---|---|---|
| <sub>Radeon RX 9070 XT</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC0`)</sub> | <sub>**지원.** 모든 개발과 시험을 이 카드에서 진행한다.</sub> |
| <sub>Radeon RX 9070</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC3`)</sub> | <sub>**지원, 리용자들이 실행.** 구동프로그람 자체 가속기우에서 Metal과 OpenGL로 동작하는 탁상화면: Sequoia 15.8.2에서 4K 현시장치 3대(기여자 한명, PR 45, 61, 119, 125), Tahoe 26.7.3에서 DisplayPort 현시장치 2대와 240 Hz의 5K 현시장치(issue #106, #124).</sub> |
| <sub>Radeon RX 9070 GRE</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC2`)</sub> | <sub>**지원, 리용자들이 실행.** 개정번호 `0xC2` 카드의 Tahoe 26.7.2에서는 0.4.0부터 탁상화면이 Metal로 카드에서 합성된다(issue #10). Sequoia 15.8.3에서는 0.5.4로 가속탁상화면이 동작하지만 Weather.app이 Metal Performance Shaders 커널을 콤파일하다가 비정상종료한다(issue #108, 미해결). 48개의 계산단위가 보고된다.</sub> |
| <sub>Radeon AI PRO R9700</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7551`</sub> | <sub>**지원, 기여자가 실행.** Proxmox 가상기계에서 Sequoia 15.8.1에 직통련결(pass-through)하여 3440x1440의 구동프로그람 자체 가속기우 탁상화면, Metal 유희, 방식절환, 자체 갱신률에서의 기동현시장치를 확인하였다(PR 46-49, 55, 56). 짧은 수직공백을 위한 기억기 클로크고정과 가상기계용 GFXOFF 보호는 PR 54(미해결)에 있다. 실기계(bare metal)에서는 아직 실행해보지 않았다.</sub> |
| <sub>Radeon RX 9060 XT</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590` (`0xC0`)</sub> | <sub>**시험단계: 리용자들만 실행.** RX 9060 XT 8 GB(Tahoe 26.6.2, HDMI 현시장치 2대, issue #34)에서는 전체 초기화가 진행되고 WindowServer가 카드에서 합성한다: Liquid Glass, Metal, 144 및 240 Hz의 HDMI. Intel iGPU가 있는 기계의 RX 9060 XT 16 GB(Tahoe 26.7.2, issue #42)에서는 초기화는 끝나지만 WindowServer가 현시장치들을 설정하는 도중에 비정상종료한다(미해결). 다른 리용자의 RX 9060 XT는 DisplayPort로 MSI MP243X를 75 및 100 Hz로 구동한다(Tahoe 26.7.4, issue #127). 다른 RX 9060 XT 16 GB는 0.5.11에서 가속으로 동작한다(issue #162). kext는 이 카드 고유의 내장프로그람묶음(PSP 14.0.2, SMU 14.0.2, SDMA 7.0.0, GC 12.0.0)을 포함하고있으며 카드가 보고하는 GC 판에 따라 선택한다. Linux에서 RX 9060 XT 16 GB로 측정한 결과: 등록기 기준주소와 `GB_ADDR_CONFIG`는 RX 9070 XT와 같고 쉐이더엔진 2개와 계산단위 32개이며, 그 VBIOS의 현시경로(DisplayPort 2개, HDMI 1개)는 주콤퓨터시험에서 해석되였고 kext의 3각형 및 색3각형 명령흐름이 옳게 그려졌다. 또한 kext는 그 카드의 VBIOS와 내장프로그람을 리용하여 에뮬레이터에서 모든 초기화단계를 통과한다(PR 17). 여기서는 Navi 44 카드에서 실행해보지 않았다.</sub> |
| <sub>Radeon RX 9060</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590`</sub> | <sub>RX 9060 XT와 같으나 시험하지 않았다. 당분간은 RX 9060 XT(계산단위 32개)로 이름붙이고 계산한다.</sub> |

카드마다 다른것(VRAM 용량, 쉐이더엔진, 현시경로, 계산용 기억기구역의 위치)은 가정하지 않고 카드에서 읽어들인다
(`src/kext/amdgpu/sku.hpp`에는 이름과 계산단위수만 있다). `lib/linux-firmware/amdgpu/`에 두 칩의 내장프로그람묶음이 다 있으면
하나의 kext가 둘다 포함한다(`tools/build/fetch-firmware.sh`가 둘다 내려받는다). 구축에 자기 내장프로그람묶음이 없는
카드는 내장프로그람단계에서 그렇다는 통보를 내고 멈춘다.

Linux에서 RX 9060 XT의 현시엔진 등록기들을 차례로 읽었더니(`tools/linux/linux-capture.sh`) `ODM_MEM_PWR_CTRL2`에서
기계가 멎었다. kext는 그 등록기를 읽지 않으며 자세한 내용은 `docs/emu-linux.md`에 있다.

## macOS 판본

| macOS | 상태 |
|---|---|
| <sub>macOS 27(x86_64 핵심부, 실례로 Liberator)</sub> | <sub>**아직 실행해보지 않았다**. kext는 Darwin 26을 받아들인다. Lilu 자체는 그것을 지원하는 Lilu 발행판이 나올 때까지 거기서 `-lilubetaall`이 필요하다.</sub> |
| <sub>**Tahoe 26.6.2**</sub> | <sub>**시험됨**: 주시험체계이다. *기능*에 있는 모든것이 Metal, OpenGL, Vulkan을 포함하여 여기서 동작한다.</sub> |
| <sub>Tahoe 26.7.2 - 26.7.5</sub> | <sub>**리용자 보고**: RX 9070 XT들(26.7.3, issue #23, #40, 기여자의 PR들), RX 9070(26.7.3, issue #106, #124), RX 9070 GRE(26.7.2, issue #10)에서 구동프로그람 가속기우의 탁상화면; RX 9060 XT의 현시장치(26.7.4, issue #127)와 초기화(26.7.2, issue #42). 여기서는 실행해보지 않았다.</sub> |
| <sub>Tahoe 26.0 - 26.6.1, 26.8 이후</sub> | <sub>**시험 필요.** 현시장치와 계산은 26.6.2에서처럼 동작할것이다. 카드에서의 OpenGL에는 Tahoe 26.6.2의 묘화기가 필요하며(kext가 적재될 때 그것을 수정한다. 다른 판에서는 쏘프트웨어로 남는다) 구동프로그람의 IOSurface 검색은 26.6.2의 IOSurface 내부구조를 따른다.</sub> |
| <sub>**Sequoia 15.8.2**</sub> | <sub>기여자(Jan Claußen)가 RX 9070에서 **시험함**: 4K 현시장치 3대(2대는 수동형 DP++ 변환기뒤)를 련결한 구동프로그람 자체 가속기우의 탁상화면, 가동중련결, 구동프로그람의 Metal 장치우의 OpenGL 창(kitty); GL 응용프로그람(Mixxx)의 프레임조절, 동영상배경화면과 하드웨어비데오(PR 45). 그 기계에서는 체계휴면을 쓸수 없다(`rdna4-syssleep=0`).</sub> |
| <sub>Sequoia 15.8.1, 15.8.3</sub> | <sub>**리용자 보고**: Proxmox 가상기계에서 15.8.1에 직통련결한 AI PRO R9700(기여자, PR 46-49, 54-56)과 15.8.3의 RX 9070 GRE(issue #108), 둘다 구동프로그람 가속기우의 탁상화면. 여기서는 실행해보지 않았다.</sub> |
| <sub>Sequoia 15.0 - 15.7</sub> | <sub>**시험 필요.**</sub> |
| <sub>Sonoma 14, Ventura 13, Monterey 12</sub> | <sub>**시험 필요.** kext는 macOS 11 이후를 대상으로 구축되지만 그것들에서는 아무것도 실행해보지 않았다.</sub> |
| <sub>**Big Sur 11.6.6 / 11.7.10**</sub> | <sub>현시장치(현시장치 2대, 방식절환, 가동중련결, 현시장치휴면)와 계산에 대하여 2026년 10월까지 **시험됨**. Metal과 구동프로그람의 가속기는 거기서 실행해본적이 없다.</sub> |

macOS 26에서는 Lilu **1.7.1 또는 그 이상**이 필요하다(오래된 Lilu는 거기서 스스로 꺼진다).

## 기능

### 현시장치

- 내장프로그람(GOP)이 켠 현시장치를 화면깜박임이나 재설정없이 넘겨받는다: 그 EDID를 DisplayPort AUX 또는
  HDMI DDC로 읽고 그 방식들을 macOS에 제공하며 체계설정(System Settings)에 모니터이름이 나타난다.
- DisplayPort와 HDMI에서 모니터의 EDID 방식들에 따른 **방식절환**: HDMI는 600 MHz까지(HDMI 2.0, 스크램블링, SCDC를 알리는 모니터의 경우), DisplayPort는 내장프로그람이 훈련한것보다
  높은 방식(144 Hz의 2560x1440, 60 Hz의 3840x2160)을 위하여 kext가 련결을 재훈련한다. 높은 갱신률(120 및 144 Hz의 1920x1080). 카드의 첫번째 DisplayPort 접속구에 련결된
  기동현시장치에 대해서는 3840x2160과 화소박자주파수 1080 MHz까지의 모든 방식에서 kext가 현시기관의 시간값들을 직접 계산한다.
- **여러대의 현시장치**: 기동현시장치외에 3대까지(`rdna4-heads`), 2대를 동시에 시험하였다. kext는 Linux 자체의
  DCN 4.01 코드로부터 생성한 등록기순차로 추가관로(pipe)들을 직접 켠다: 어느 HDMI 련결구에서나 HDMI, kext 자체의
  련결훈련에 의한 DisplayPort(`rdna4-head2dp=1`), 수동형 DP++ 변환기뒤의 HDMI 모니터.
- 두번째 현시장치의 **가동중련결**: 뽑으면 macOS에서 련결해제상태로 되고 꽂으면 다시 켜진다. 다른 HDMI 련결구로
  옮겨도 마찬가지이다. Tahoe에서는 기동할 때 현시장치가 련결되여있어야 한다([알려진 문제](#알려진-문제)).
- 모니터보다 큰 **HiDPI 및 확대축소방식**(4K 모니터에서 "2560x1440처럼 보임"), 카드에서 확대축소한다.
- 모든 현시장치에서 **하드웨어유표**, HiDPI 포함(그러면 WindowServer는 지시자가 움직일 때 아무것도 다시 그리지
  않는다).
- 그것을 받아들이는 DisplayPort 모니터에서 **가변갱신률(FreeSync)**(시험기의 두 모니터에서 48-144 Hz), 모니터의
  최고갱신률에서, HDR을 켠 상태에서도.
- EDID가 HDR10을 받아들이는 DisplayPort 기동현시장치에서 **HDR**: macOS가 현시장치설정에서 그것을 제공하며
  모니터는 HDR 메타자료(PQ)와 BT.2020을 성분당 10bit로 받는다. HiDPI "처럼 보임" 크기에서도 그러하다(60 Hz와
  모니터의 최고갱신률에서: 두배 크기로 그려서 축소하므로 선명하다). 모니터의 4K보다 작은 크기의 HDR은 같은 갱신률의
  4K 방식에서 확대하여 동작한다(덜 선명하다).
- **DisplayPort를 통한 음향**: 각 DisplayPort 현시장치는 자체 EDID에 따라 설정되는 소리출력이 되며 Apple 자체의
  GPU음향 구동프로그람을 거친다.
- **현시장치휴면과 체계휴면**: 현시장치들이 휴면하고 깨여난다. 체계는 휴면하였다가 깨여나며 건을 누르고 몇초후에
  모든 현시장치에 탁상화면이 돌아온다(카드는 전원을 잃은 다음 아무것도 없는 상태에서 다시 초기화된다).
- **랭기동**: 현시엔진을 kext 자체의 현시내장프로그람으로 시작하고 아무것도 없는 상태에서 켤수 있다. 카드를
  재설정한 후에도 된다(`rdna4-dmubload`, `rdna4-dcninit`, `rdna4-coldboot`).

### Metal

구동프로그람은 카드를 위한 자체 Metal 구동프로그람을 가지고있다: Apple의 Metal.framework가 적재하는 Metal
플러그인(`AMDRadeonRDNA4MTLDriver.bundle`)으로서 구동프로그람 자체의 가속기와 명령제출우에서 동작한다. 가상 GPU가
없는 고유한 Metal이다. WindowServer와 응용프로그람들은 기정으로 그것을 리용한다(`src/kext/common/trial.cpp`; `rdna4-accel`,
`rdna4-nativews`). 쉐이더는 Apple의 AIR로 들어오며 보조프로그람(`src/gpubundle/helpers/air2amdgpu/air2amdgpu.cpp`, LLVM)이 gfx1201용으로
번역한다.

- 탁상화면: WindowServer가 카드에서 합성하고 카드의 현시엔진이 주사출력한다. 가입창, Dock, 흐린 유리효과를 가진
  Liquid Glass, 응용프로그람창들, 움직이는 배경화면.
- 계산(간접 dispatch 포함)과 블리트; 모든 형태의 그리기(색인, 실례화, 간접, 원시도형재시작), 정점서술자(동적보폭 포함), 8개까지의 색첨부물, 혼합(이중원천혼합 포함), 깊이 및 스텐실 검사, 2x,
  4x와 8x 다중표본화, sRGB, 밉준위를 가진 텍스쳐, 텍스쳐보기와 배렬, 3D 텍스쳐, IOSurface.
- **광선추적**: 가속구조(3각형, 경계통, 곡선, 실례)와 쉐이더에서의 광선질의 및 사귐함수, 카드의 광선가속기에서 — MetalQuake의 광선추적그림자.
- 3D 유희: 4K 현시장치의 HDR에서 초당 약 160프레임으로 동작하는 MetalQuake.
- mesh 및 object 쉐이더, tessellation, 함수지적자, 동적서고, binary archive, 간접명령완충기(CPU나 쉐이더가 부호화), 가림질문(occlusion query), raster
  order group, placement heap, 8x MSAA, BC압축텍스쳐, GPU 시간표식.
- Safari와 Chrome에서의 WebGL(Safari의 격리된 GPU 프로쎄스는 `rdna4-webkitgpu`에 의하여 번들적재가 허용된다. 기정으로
  켜져있다).
- `tools/metal/m1/mtlprobe.m`이 그것을 검사한다(`mtlprobe all`).

**Apple의 준가상 GPU**(0.4.0이전의 기정; 지금은 `rdna4-accel=0 rdna4-pvgpu=1`)는 대안으로 남겨두었다: macOS는 자기
가상기계들의 준가상 GPU를 위한 Metal 구동프로그람(`AppleParavirtGPU`)을 포함하고있으며 `make PVGPU=1`로 구축하면
kext가 카드에서 그 호스트역할을 하여(`src/kext/pvgpu/pvgpu.cpp`) Apple의 명령흐름을 RX 9070에서 실행한다. 여기에는 광선추적,
Metal 더미, 인수완충기, 간접명령완충기가 없으며 쉐이더에 단계당 최대 16개의 텍스쳐만 주므로 일부 응용프로그람
(Dawn을 통한 Chrome의 WebGL)은 그우에서 동작하지 않는다.

### OpenGL

macOS의 OpenGL 4.1은 Metal우에서 동작하며(`AppleMetalOpenGLRenderer`), 따라서 구동프로그람의 Metal 장치를 통하여
카드에서 동작한다(`rdna4-accelgl`, 기정으로 켜짐). 그러므로 OpenGL 프로그람들은 변경없이 카드에서 그린다: kitty,
Mixxx, Sublime Text. Tahoe 26.6.2의 묘화기에서만 된다(kext가 적재될 때 그것을 수정한다).

### Vulkan

- Metal우의 **MoltenVK를 통하여**: Vulkan 응용프로그람과 유희는 여느 Mac에서처럼 동작한다. 구동프로그람 자체의 Metal 장치에는 Metal 인수완충기가 있으므로 MoltenVK가 변경없이
  그우에서 동작한다. Apple의 준가상 구동프로그람(그것이 없다)에서는 `src/gpubundle/vulkan/moltenvk/install.sh`(리용자마다 한번)가 그것을 끈다.
- Mesa의 Vulkan 구동프로그람인 **RADV**를 macOS용으로 구축(`make mesa`, `src/gpubundle/vulkan/`): Metal없이 카드에서의 Vulkan,
  창안에서(`VK_EXT_metal_surface`), 동시에 6개 프로그람까지. Khronos의 적재기를 쓰는 프로그람들은 구동프로그람번들안의 명세화일(아래)을 통하여 그것을 찾는다.
  `src/gpubundle/vulkan/radv-app.sh`는 MoltenVK를 대상으로 구축된 응용프로그람의 사본을 만들어 RADV에서 동작하게 한다.

### 비데오

카드의 비데오엔진(VCN 5.0)과 JPEG 복호기를 RADV의 Vulkan Video를 통하여 리용한다:

- **macOS 자체 비데오의 복호화**(VideoToolbox: QuickTime Player, Safari, Photos의 미리보기): H.264, HEVC(Main, Main
  10, HEIC 화상), VP9(8 및 10bit), AV1(8 및 10bit), 4K까지, 그리고 motion JPEG.
- VideoToolbox 자체의 하드웨어부호기("Apple H.264 (HW)", "Apple HEVC (HW)")와 구동프로그람 자체의 AV1 부호기
  (8bit 4:2:0, 1080p에서 약 500 fps)를 통한 **부호화**. 따라서 AVFoundation 내보내기와 하드웨어부호화를 요구하는
  응용프로그람들이 카드를 리용한다. 화면록화(Screenshot 도구띠, QuickTime, `screencapture -v`)도 카드에서 부호화된다.
- `ffmpeg -hwaccel vulkan`은 RADV를 통하여 카드에서 복호화와 부호화를 한다.

기정으로 켜져있다. `rdna4-vcn=0`은 비데오엔진을 꺼둔채로 두고 `rdna4-gva=0`은 macOS 자체 비데오를 쏘프트웨어로
처리하게 한다. 자세한것은 `docs/vcn-plan.md`와 `docs/jpeg-plan.md`에 있다.

### 확대와 유희설정

- 카드에서의 **MetalFX**: 그 공간확대기는 AMD FSR 1로, 시간확대기는 AMD FSR 3.1로 동작한다(Quake II와
  MetalQuake의 MetalFX 설정).
- [RDNA4 Gadget](#rdna4-gadget)의 Tweaks 탭에서: **Super Resolution**(화면크기보다 작게 그려지는 유희를 위한 FSR 1,
  묘화배률 지정가능), **Anti-Lag**(그것을 내장한 Vulkan 유희를 위한 Anti-Lag 2).

### 작업배정

각 응용프로그람의 그라픽작업은 자기 하드웨어대기렬로 가며 카드의 MES 내장프로그람이 그 순서를 정한다(`rdna4-mes`,
기정으로 켜짐; `rdna4-mes=0`은 이전처럼 모든 응용프로그람을 하나의 그라픽링에 놓는다). WindowServer의 대기렬은 짧게
유지되므로(`rdna4-mesdepth=1`) 응용프로그람의 프레임이 WindowServer의 여러 프레임뒤에서 기다리지 않는다. Vulkan(RADV)
응용프로그람은 그라픽링에 한번에 하나의 제출만 둔다(`rdna4-n48ndepth=1`). 따라서 탁상화면이 유희의 대기렬뒤에서
기다리지 않는다. `sudo sysctl debug.rdna4_n48nmes=1`(또는 `rdna4-n48nmes`)은 시험으로서 그대신 Vulkan
응용프로그람들에 자체 MES 대기렬을 준다. `tools/rig/gpu-timeline.py`는 카드에서 무엇이 언제 실행되였는가를 기록한다.

### 계산

`rdna4-run`과 `librdna4`는 root로 실행되는 프로그람에서 gfx1201 커널(clang이 구축하는 그대로)을 카드에서 실행한다: VRAM의 완충기, DMA 전송, 3차원 dispatch, 의뢰기마다 자체 주소공간.
SGEMM은 10-12 TFLOPS, 행렬연산단위(WMMA)는 FP16에서 99 TFLOPS. 아래의 *계산실행환경*을 보라.

### 기계학습(MLX)

**시험적기능, 0.5.10부터.** Apple의 [MLX](https://github.com/ml-explore/mlx)를 Metal 후단부를 켜고(`CMakeLists.txt`의 한 행) x86_64용으로 구축하면 구동프로그람의
Metal 장치에서 동작한다. `test/mlx-ops.cpp`가 검사하는 72개 연산은 모두 옳은 결과를 내며 우연수(`mx.random`)도 동작한다. 4096x4096 행렬곱하기는 FP32에서 약 28 TFLOPS, 카드의
행렬장치를 쓰는 FP16에서 124 TFLOPS로 실행된다.

BF16도 행렬장치를 쓰며, 검사하는 연산에는 량자화된 행렬곱하기도 들어있다. 지금까지는 개별적인 연산만 시험하였으며 언어모형과 같은 완전한 모형은 시험하지 않았다.

### 전력

- 전력관리 내장프로그람이 자기 기능들을 실행한다: 그라픽 클로크는 부하를 따라가며(부하시 3.2 GHz, 무부하시 약
  250 MHz) 현시 클로크들은 현시장치가 요구하는 값으로 유지된다.
- 수감부: 온도, 전력, 클로크, 활동률(`rdna4-run sensors`). 또한 가속기의 `PerformanceStatistics`에 Apple의 AMD
  구동프로그람들이 쓰는 열쇠이름으로 들어있으므로 Activity Monitor의 GPU 력사, AMD Power Gadget, iStat가 그것을
  읽는다.
- **GFXOFF**: 그라픽블로크는 100 ms동안 놀고있으면 전원이 내려간다(화면이 정지해있을 때 약 3 W 적게;
  `rdna4-gfxoff=0`으로 끈다). MES가 응용프로그람들의 대기렬을 배정하는 동안에도 그러하다(`sudo sysctl
  debug.rdna4_mesgfxoff=0`은 그때 켜진채로 둔다). 응용프로그람(WindowServer가 아닌)이 작업하는 동안에는 켜진채로
  있다: 그리기후 250 ms, 계산 dispatch후 2 s동안(`debug.rdna4_gfxoff_gfx_ms`, `debug.rdna4_gfxoff_ms`). 그리고
  계산작업은 전력관리 내장프로그람에 COMPUTE 프로필을 요청한다(`debug.rdna4_workload`). 기억기 클로크는 현시장치가
  켜져있는 동안에도 조절된다.
- **송풍기조종**: 카드 자체의 곡선 또는 사용자정의 5점곡선, 0 RPM 포함([RDNA4 Gadget](#rdna4-gadget)).
- 유지되는 설정: `sudo sysctl debug.rdna4_settings="on rdna4-gfxcap=2000"`(NVRAM 변수 `rdna4-settings`)은 매번
  기동할 때 적용되며 같은 이름의 boot-arg보다 우선순위가 낮다. `rdna4-pvcursor`, `rdna4-accelgl`, `rdna4-head2dp`,
  `rdna4-pvfast`, `rdna4-hotplug`, `rdna4-gfxcap`에 쓰인다. 2분을 넘기지 못한 기동은 그것들을 끈다.

## RDNA4 Gadget

<div align="center">

![RDNA4 Gadget: 차림표띠의 측정값과 Driver, Tweaks, Fans, Gadget 탭](../images/gadget.gif)

</div>

카드와 구동프로그람을 위한 차림표띠 응용프로그람이다. 설치프로그람이 `RDNA4Gadget.app`을 /Applications에 넣으며
`make gadget`은 `src/gadget`에서 그것을 구축한다. macOS 13 또는 그 이상이 필요하다.

- **측정값**: 차림표띠에 카드의 온도를 보여주며 원하면 전력도 보여준다. 찰칵하면 열점(hotspot)온도, GPU와 기억기의
  클로크, 부하, 송풍기, 사용중인 비데오기억기가 최근 2분간의 온도 및 전력그라프와 함께 나타난다.
- **Driver**: 설치된 판을 최신 발행판과 나란히 보여주며 새 판이 나오면 통지한다. 구동프로그람의 설치, 갱신 및 제거를
  한다: kext는 OpenCore가 기동한 EFI에 들어가며 되돌릴수 있도록 이전 `config.plist`를 남겨둔다. 시험구축은 요구한
  경우에만 제공한다.
- **Tweaks**: 묘화배률과 선명도를 지정할수 있는 Super Resolution(AMD FSR 1), AMD FSR을 통한 MetalFX, Wine에서
  실행하는 Windows 유희를 위한 FSR 4, Anti-Lag와 Anti-Lag 2.
- **Fans**: 카드 자체의 송풍기곡선 또는 사용자정의 5점곡선, 그리고 카드의 온도가 낮을 때 송풍기를 멈추겠는지의 여부(0 RPM).
- **다른 GPU 플러그인**: VirtualSMC GPU 플러그인이 있으면 그 SMC 열쇠(`TGDD`, `TG0P`, ...)를 보여준다.
- **언어**: 응용프로그람은 macOS의 언어를 따르며 이 README와 같은 18개 언어를 지원한다.

## 설치

0.6.0부터는 EFI 구획까지 포함하여 설치프로그람이 모든것을 한다:

1. `Kernel → Add`에서 **Lilu 1.7.1 이상**을 켜고 `csr-active-config`, `SecureBootModel`, BIOS를 [OpenCore 설정](#opencore-설정)대로
   설정한다. 앞의 두가지에 대해서는 설치프로그람이 경고만 하고 바꾸지 않는다. 동작이 확인된 EFI 사본을 USB 기억기에 보관해두라.
2. `AMDRadeonRDNA4-<version>.dmg`를 열고 그안의 설치묶음을 연다. 서명되지 않았으므로 처음에는 macOS가 거부한다: **System Settings → Privacy &
   Security**로 가서 **Open Anyway**를 찰칵한다. 또는 Terminal에서: `sudo installer -pkg AMDRadeonRDNA4-<version>.pkg -target /`.
3. 설치프로그람은 OpenCore가 기동한 EFI 구획을 찾아 탑재하고 거기에 kext를 복사하며 `config.plist`의 Lilu 다음에 추가하고 다른 그라픽스 kext들을 끄며 `boot-args`,
   `NVRAM → Delete`, `ResizeAppleGpuBars`를 설정한다. 이전의 `config.plist`와 kext는 `EFI/rdna4-backups`에 남는다. 안전하게 할수 없으면(Lilu가
   없거나 vault가 있거나 OpenCore가 두 구획에 있는 경우) 리유를 알리고 아무것도 바꾸지 않는다.
4. 재기동한다.

### 손으로 설치하기

1. **Lilu 1.7.1 또는 그 이상**을 리용한다.
2. `AMDRadeonRDNA4.kext`(발행판 또는 `Build/AMDRadeonRDNA4-<version>-RELEASE/`에서)를 `EFI/OC/Kexts/`에 복사하고
   `Kernel → Add` 항목을 **Lilu 다음에** 추가한다:

   | 열쇠 | 값 |
   |-----|-------|
   | `BundlePath` | `AMDRadeonRDNA4.kext` |
   | `ExecutablePath` | `Contents/MacOS/AMDRadeonRDNA4` |
   | `PlistPath` | `Contents/Info.plist` |
   | `Arch` | `x86_64` |
   | `Enabled` | `true` |

   코드서명, SIP 변경, kext 승인은 필요없다: OpenCore가 Lilu 자체와 마찬가지로 그것을 기동모음에 주입한다.
3. 다른 GPU kext(WhateverGreen)를 꺼서 다른것이 카드를 차지하지 않게 한다.
4. *(선택)* 카드의 완전한 2 MiB 플래시덤프를 `DeviceProperties`의 GPU PciRoot 경로밑에 `ATY,bin_image`로 넣는다.
   그것이 없으면 구동프로그람은 IP 발견정보를 VRAM에서, VBIOS를 PCI 확장 ROM에서 읽는다(ioreg의
   `Discovery,Source`가 어느것인지 알려준다).
5. macOS가 구동프로그람의 리용자공간 번들을 적재하도록 **SIP와 AMFI를 완화한다**. kext와 번들은 Apple이 아니라
   임시(ad hoc)로 서명되였으며 번들은 `/Library/GPUBundles`(Metal이 제3자 구동프로그람을 적재하는 유일한 장소)에
   있으므로 두가지 양보가 필요하다 — 비교할만한 모든 구동프로그람(nullmoth의 NVIDIA 구동프로그람 포함)이 요구하는것과
   같다:
   - `csr-active-config`에서 **화일체계보호 끄기**(bit `0x2`). WindowServer와 같은 Apple 플랫폼 2진화일은 그것이
     켜져있는 동안 Apple의것이 아닌 서고를 기억공간에 사상(map)하지 않으며, 바로 이것이 `amfi_get_out_of_my_way`가 효과를 내게
     한다. kext로는 이것을 우회할수 없다(Tahoe 26.6.2에서 철저히 시험하였다). Hackintosh는 이미 kext 서명을 끄고
     (bit `0x1`) 실행되므로 보통 최소값은 `csr-active-config = 03000000`이다(nullmoth의 구동프로그람은 더 느슨한
     `0A430000`을 쓴다).
   - 임시서명이 받아들여지도록 **AMFI 완화**, 다음중 하나:
     - `boot-args`에 `amfi_get_out_of_my_way=0x1`(가장 간단하며 주시험체계가 쓰는것), 또는
     - `Kernel → Add`에서 Lilu 다음에 [`AMFIPass.kext`](https://github.com/dortania/OpenCore-Legacy-Patcher/blob/main/payloads/Kexts/Acidanthera/AMFIPass-v1.4.1-RELEASE.zip)
       — 이것은 체계의 나머지 부분에 대해서는 AMFI의 서고검증을 켜둔다. kext 구축이 아는것보다 새로운
       macOS(Tahoe는 v1.4.1에서 이것이 필요하다)에서는 `boot-args`에 `-amfipassbeta`를 추가한다.
6. kext와 **같은 발행판**의 `AMDRadeonRDNA4-<version>.pkg`에서 **Customize**의 **Kernel extension** 표식을 지우고 사용자공간구동프로그람(Metal,
   OpenGL, Vulkan)을 설치한 다음 재기동한다. 설치되는 내용: [Metal, OpenGL, Vulkan](#metal-opengl-vulkan).

시험하는 동안 USB 기억기에 정상동작하는 EFI 사본을 보관해두라. `rdna4-off=1`은 플러그인을 끄고 `-liluoff`는 모든
Lilu 플러그인을 끈다. 그러면 macOS는 기본 프레임완충기를 실행한다.

### OpenCore 설정

**먼저 macOS를 설치한다.** kext를 끄거나 `rdna4-off=1`을 지정한 상태로 한다. macOS 설치프로그람과 Recovery에는
설치묶음의 Metal 구동프로그람이 없다. 그다음 kext를 켜고 설치묶음을 설치한다.

| 설정 | 값 | 리유 |
|---|---|---|
| Lilu | 1.7.1 또는 그 이상, `Kernel → Add`에서 이 kext보다 앞에 | 오래된 Lilu는 macOS 26에서 스스로 꺼진다 |
| 다른 GPU kext | WhateverGreen, NootRX와 이 구동프로그람의 이전 사본들을 끄고 그것들의 boot-args를 지운다 | 하나의 구동프로그람만 카드를 차지할수 있다 |
| `Misc → Security → SecureBootModel` | `Disabled` | Apple 보안기동은 Apple이 서명하지 않은 kext를 거부한다 |
| `csr-active-config` | `03000000` 또는 더 느슨하게 | bit `0x2`는 WindowServer가 Metal 구동프로그람을 적재하게 한다 |
| `boot-args` | `amfi_get_out_of_my_way=0x1`(또는 AMFIPass), 오래된 `rdna4-*` 선택항목 없음 | 기정값에는 구동프로그람 선택항목이 필요없다 |
| `NVRAM → Delete → 7C436110-AB2A-4BBB-A880-FE41995C9F82` | `boot-args`와 `csr-active-config`를 목록에 넣는다 | 그렇지 않으면 OpenCore가 저장된 값을 유지하고 `ignored, exists`를 기록한다 |
| BIOS | Above 4G Decoding 켜기, CSM 끄기 | 카드의 구멍(aperture)들에 그것이 필요하다 |
| Resizable BAR | BIOS에서 켜거나 끈다. 켠 경우에는 `Booter → Quirks → ResizeAppleGpuBars` = macOS 26.5, 26.6와 26.7.3에서는 `-1`(16 GiB 전부), 그밖에서는 `10`(1 GiB); `0`은 256 MiB | Apple의 PCI 구동프로그람은 BAR를 1 GiB로 제한한다; kext는 macOS 26.5, 26.6와 26.7.3에서 그 제한을 없앤다(`rdna4-rebar=0`은 그대로 둔다). 그밖의 판에서는 `-1`이고 Resizable BAR가 켜져있으면 탁상화면이 나오지 않는다. BAR 전부를 쓰면 올리적재완충기들이 VRAM에 놓인다. 256 MiB, 1 GiB와 16 GiB가 시험되였다 |
| USB | 포구지도(Tahoe에서는 USBToolBox 1.2.0 또는 그 이상) | 그것이 없으면 건반과 마우스가 전혀 동작하지 않을수 있다 |
| 체계휴면 | USB가 기계를 깨우지 못하면: USBWakeFixup과 주기판의 GPE를 위한 `SSDT-USBW` | 일부 주기판은 아무것도 차지하지 않는 GPE를 통하여 USB를 깨운다(주시험체계에서는 GPE 8) |

`tools/package/efi.sh`(구동프로그람번들의 `Contents/Resources`에도 있다)는 설치프로그람이 실행하는 스크립트이다. OpenCore가 기동한 EFI 구획을 찾아 탑재하고 이 표의
kext, boot-args, `NVRAM → Delete`, `ResizeAppleGpuBars` 부분을 거기에 적용하며 예비복사를 남긴다. `--efi /Volumes/EFI`는 그대신 이미 탑재된 EFI를
지정한다. SIP와 보안기동은 바꾸지 않고 보고만 한다. 그래도 USB 사본을 보관해두고 먼저 `--dry-run`으로 시험해보라:

```bash
sudo sh tools/package/efi.sh install --kext AMDRadeonRDNA4.kext --dry-run
```

설정을 바꾸지 않고 검사한다:

```bash
sudo sh tools/package/efi.sh check
```

마지막 설치이전의 `config.plist`와 kext로 되돌린다:

```bash
sudo sh tools/package/efi.sh remove
```

### 0.3.3에서 갱신하기

0.4.0에는 boot-args가 필요없다: 0.3이 요구하던것은 내장되였으며 그 탁상화면은 이제 Apple의 준가상 GPU가 아니라
구동프로그람 자체의 가속기(`rdna4-accel=4`)이다. `config.plist`의 `boot-args`
(`NVRAM → Add → 7C436110-AB2A-4BBB-A880-FE41995C9F82`)에서 **0.3의 구동프로그람 boot-args를 지우고**, 새 값이 쓰이도록
그 GUID에 대하여 `NVRAM → Delete`밑에 `boot-args`를 목록에 남겨둔다(또는 NVRAM을 재설정한다). 특히:

- `rdna4-pvgpu=1`: 남겨두면 고유탁상화면옆에 Apple의 준가상 GPU를 올린다.
- `rdna4-compute=7`, `rdna4-gfx=2`, `rdna4-vm=1`, `rdna4-vmshared=…`, `rdna4-pvgpu-disp=…`, `rdna4-pvgpu-delay=…`, `rdna4-pvfast=1`,
  `rdna4-pvgl=…`, `rdna4-accel=4`, `rdna4-nativews=…`, `rdna4-dmubload=1`, `rdna4-dcninit=1`, `rdna4-head2dp=1`,
  `rdna4-syssleep=1`: 이제는 기정값이다.

의도적으로 기정값을 바꾸는 boot-arg([기동인수](#기동인수))와 구동프로그람의것이 아닌것(`amfi_get_out_of_my_way=0x1`,
Lilu의것)만 남겨둔다. 그다음 같은 발행판의 kext와 설치묶음을 설치하고(우의 6단계가 0.3의 구성요소별 설치스크립트를
대신한다) 재기동한다.

0.4.0은 또한 0.3.3에는 없던 `/Library/GPUBundles`의 Metal 번들을 가져오므로 0.3.3이 그것없이 동작하였더라도 **우의
5단계에서처럼 SIP와 AMFI를 완화하여야 한다**. 그렇지 않으면 기동이 리용자공간까지 이르렀다가
`disallowing unsupported code signature page shift`와 `unable to create a validated cs_blob object`를 내면서
되풀이된다: 이것은 구동프로그람이 붕괴한것이 아니라 WindowServer가 번들을 거부하는것이다.

### Metal, OpenGL, Vulkan

`AMDRadeonRDNA4-<version>.pkg`(우의 6단계)는 매 발행판과 함께 나온다. 구축하려면:
`make PVGPU=1 all metal-helper mesa package`(쉐이더번역기는 처음에 `Build/llvm`에 x86_64용 LLVM을 구축하므로 시간이
좀 걸린다). 설치프로그람의 **Customize** 창에서 기동기록과 Vulkan을 빼놓을수 있다. 설치하는것:

| 선택 | 내용 |
|--------|------|
| Kernel extension(kext) | EFI 구획의 kext와 그 설정; EFI를 손으로 하려면 표식을 지운다 |
| Metal 구동프로그람(필수) | 아래의 구동프로그람번들; LaunchDaemon `org.rdna4.air2amdgpu`(WindowServer를 위한 쉐이더번역기, 기록 `/var/log/rdna4-air2amdgpu.log`)와 `org.rdna4.iop`(매 기동마다 CoreDisplay를 설정, 기록 `/var/log/rdna4-iop.log`); `/usr/local/bin/rdna4-run` |
| 기동기록 | LaunchDaemon `org.rdna4.logd`: 매 기동의 핵심부기록을 `/var/log/rdna4`에 |
| Vulkan (RADV) | Khronos의 Vulkan 적재기가 찾는 `/usr/local/share/vulkan/icd.d`에 RADV의 명세화일 |

이것은 0.3의 구성요소별 스크립트가 설치하던것을 대신한다. 제거하려면:
`sudo sh /Library/GPUBundles/AMDRadeonRDNA4MTLDriver.bundle/Contents/Resources/uninstall.sh`(먼저 EFI에서 kext를 끈다).

리용자공간 구동프로그람은 하나의 번들 `AMDRadeonRDNA4MTLDriver.bundle`이며 Metal이 제3자 구동프로그람을 적재하는
유일한 장소인 `/Library/GPUBundles`에 설치된다:

| `Contents/`안의것 | 내용 |
|----------------|------|
| `MacOS/AMDRadeonRDNA4MTLDriver` | Metal 구동프로그람; kext가 Metal에 그 이름을 알려준다(`MetalPluginName`) |
| `Frameworks/AMDRadeonRDNA4.framework` | `librdna4`, kext의 실행환경의뢰기, 그 머리부화일들과 그것이 구축된 대상 kext ABI 포함 |
| `Frameworks/libvulkan_radeon.dylib` | RADV; `Resources/radeon_icd.json`은 Khronos의 Vulkan 적재기를 위한 그 명세화일이다 |
| `Helpers/` | 쉐이더번역기 `air2amdgpu`, `rdna4-run`, `rdna4-iop`, `rdna4-logd`, `rdna4-fan-apply` |
| `PlugIns/RDNA4VideoDecoders.bundle` | VideoToolbox가 적재하는 비데오복호기 |

모든것이 번들안에 있다: WindowServer의 격리환경(sandbox)은 `/Library/Frameworks`의 서고를 기억공간에 사상하지 못하게 한다. Metal은
SIP의 화일체계보호가 꺼져있을 때만(`csr-active-config` bit 1) `/Library/GPUBundles`에서 번들을 적재한다. kext와 번들은
같은 발행판의것이여야 한다(0.4.0에서 번들이름이 `AMDRadeonRDNA4Metal.bundle`에서 바뀌였다).

개발용으로는 `sudo src/gpubundle/install.sh <bundle>`이 구동프로그람번들만 구축결과의것으로 교체한다.

boot-args는 필요없다: 구동프로그람의 기정값(`src/kext/common/trial.cpp`)은 가속탁상화면, 즉 구동프로그람 자체 가속기우의
WindowServer와 Metal이다. 그대신 카드에서 Apple의 준가상 GPU를 쓰려면(0.4.0이전의 탁상화면)
`rdna4-accel=0 rdna4-pvgpu=1`을 설정한다.

## 기동인수

모두 앞에 줄표없이 쓴다(`name=1`). 우의 기능들은 기정으로 켜져있으며 이것들은 그것을 끄거나 바꾼다(`=0`은 어떤
기정값이든 끈다).

| 기동인수 | 효과 |
|----------|--------|
| `rdna4-off=1` | 플러그인은 아무것도 갈구리걸지 않고 아무것도 시작하지 않으며 자기 기록조차 남기지 않는다. macOS는 기본 프레임완충기를 실행한다. |
| `rdna4-modeset=0` | 기동방식만; 방식절환 없음. |
| `rdna4-head2=0` | 기동현시장치외의 현시장치 없음. |
| `rdna4-heads=<n>` | 기동현시장치외에 몇대의 현시장치를 쓰는가(1-3; 기정은 련결구마다 1대). |
| `rdna4-head2dp=0` | 기동현시장치외에 DisplayPort의 현시장치 없음(기동후에 꽂은것은 가속현시를 받지 못한다). |
| `rdna4-hotplug=0` | 두번째 현시장치의 가동중련결 없음(`1`: 그 핀만 기록). |
| `rdna4-syssleep=0` | macOS가 체계휴면을 거부한다(지원되지 않는 여느 카드에서처럼). |
| `rdna4-vrr=0` | 가변갱신률(FreeSync) 없음, 그와 함께 HDR도 없음(macOS에는 그것이 가져오는 시간범위가 필요하다). |
| `rdna4-hdr=0` | HDR 방식 없음. |
| `rdna4-audio=0` | DisplayPort를 통한 음향 없음(카드의 음향기능은 macOS에 맡긴다). |
| `rdna4-gfxoff=0` | 놀고있을 때 그라픽블로크의 전원을 내리지 않는다(GFXOFF, 화면이 정지해있을 때 약 3 W 적게). |
| `rdna4-hdcp=0` | HDCP를 쓰지 않는다. DisplayPort현시장치와의 련결은 암호화되지 않는다. |
| `rdna4-nosleep=1` | 현시장치휴면이 아무것도 하지 않는다(화면이 켜진채로 있다). |
| `rdna4-rot180=1` | 거꾸로 설치된 판넬을 위하여 기동현시장치의 주사출력을 180도 돌려 읽고(HUBP `DCSURF_SURFACE_CONFIG.ROTATION_ANGLE`) 하드웨어유표도 그에 맞추어 반사한다(기정으로 꺼짐; `sysctl debug.rdna4_rot180=0/1`로 실행중에 절환한다). |
| `rdna4-noedid=1` | EDID를 읽지 않는다(DDC에서 이상하게 동작하는 모니터를 위하여). |
| `rdna4-boot4k=0` | 수동형 DP++ 변환기뒤의 HDMI 기동현시장치를 내장프로그람이 켠 상태로 둔다. |
| `rdna4-accelbare=<0,1>` | 모니터가 없는 구동프로그람의 프레임완충기들을 WindowServer에 보여줄지(`0`, Tahoe이전의 기정: 나중에 꽂은 모니터가 나타난다) 말지(`1`, Tahoe에서의 기정). |
| `rdna4-hpdmask=<bits>` | 낮음으로 간주하는 가동중련결핀(bit 0 HPD1), `sysctl debug.rdna4_hpdmask`로도: 케블을 건드리지 않고 모니터를 뽑았다 꽂은것처럼 하여 가동중련결을 시험한다. |
| `rdna4-dpdual-khz=<kHz>` | 수동형 DP++ 변환기가 나른다고 간주하는 TMDS 클로크. |
| `rdna4-accel=0` | WindowServer를 구동프로그람 자체 가속기우에서 실행하지 않는다(기정 4; 그것이 살아남지 못한 기동후에는 다음 기동에서 그것을 뺀다). |
| `rdna4-earlypresent=0` | WindowServer의 확정(commit)은 이전처럼 그 그리기가 링에 오를 때까지 기다린다(기정: 대신 현시요청(present)이 기다리므로 그사이에 다음 현시장치의 프레임을 그릴수 있다). |
| `rdna4-headvbl=0` 또는 `=1` | 구동프로그람 자체 가속기에서 현시장치들의 수직공백으로부터 받는 VBL 새치기를 끄거나 켠다(켜면 현시련결(display link)들이 박자를 맞추는 IOFramebuffer의 VBL 시간이 현시장치를 따른다). Tahoe이전에는 기정으로 켜져있고 Tahoe에서는 꺼져있다. |
| `rdna4-accelgl=0` | 구동프로그람 자체 가속기우에서 OpenGL을 쏘프트웨어로 처리한다(기정 1: 구동프로그람의 Metal 장치우의 Apple의 GL-on-Metal 묘화기; `sysctl debug.rdna4_accelgl`은 그후에 시작되는 응용프로그람들에 대하여 그것을 절환한다). |
| `rdna4-webkitgpu=0` | Safari의 격리된 GPU 프로쎄스를 체계정책에 맡긴다(기정 켜짐: 구동프로그람번들 적재가 허용되여 WebGL이 카드에서 동작한다). |
| `rdna4-mes=0` | 모든 응용프로그람의 그라픽작업을 자체 MES 대기렬이 아니라 하나의 그라픽링에서 처리한다(기정 6; `rdna4-mesdepth=<n>`: WindowServer의 대기렬이 담는 명령완충기수, 기정 1, 0 = 제한없음; `rdna4-n48ndepth=<n>`: 그라픽링이 한번에 담는 Vulkan(RADV) 응용프로그람의 제출수, 기정 1, 0 = 제한없음). |
| `rdna4-appheld=0` | 응용프로그람의 창프레임(CAMetalLayer drawable)을 VRAM이 아니라 호스트기억기에 그린다(그러면 WindowServer는 그것을 모선을 통하여 읽는다). `rdna4-nativeheld=0`도 같은 효과를 낸다. kext가 두가지를 다 Metal 구동프로그람에 알려주므로 boot-args를 읽을수 없는 격리된 응용프로그람들도 그것을 따른다. |
| `rdna4-vcn=0`, `rdna4-gva=0` | 하드웨어비데오 없음(Vulkan Video를 위한 비데오엔진과 JPEG 복호기, 기정 켜짐); macOS 자체 비데오(VideoToolbox)를 쏘프트웨어로(기정: 카드에서). |
| `rdna4-presentasync=1` | 현시요청의 복사와 확대축소를 그라픽링이 아니라 카드의 두번째 DMA 엔진과 계산대기렬에서 처리한다(`sysctl debug.rdna4_presentasync`로 실행중에 절환한다). |
| `rdna4-gfxcap=<MHz>` | 최고 그라픽클로크(`0`: 카드 자체의것; 유지되는 설정이기도 하다. *전력* 참고). |
| `rdna4-compute=<0-7>` | 계산초기화단계(기정 7, 실행환경 포함; 3: 전력관리 내장프로그람과 현시클로크만; `0` 끔). |
| `rdna4-gfx=0`, `rdna4-vm=0` | 그라픽링 없음; 의뢰기별 주소공간 없음(둘다 Metal에 필요하다). |
| `rdna4-pvgpu=1` | 카드에서 준가상 GPU(`make PVGPU=1` 구축): Metal, OpenGL, MoltenVK를 통한 Vulkan(`rdna4-accel=0`과 함께). |
| `rdna4-pvgpu-disp=<0-7>` | 어느 현시장치들을 준가상 GPU의것으로 하는가(기정 7: 모두; WindowServer가 카드에서 합성한다). |
| `rdna4-pvgpu-delay=<s>` | 플러그인이 시작된 후 이 초수만큼 지나서 준가상 GPU를 공개한다(기정 5). |
| `rdna4-pvcursor=0` | 하드웨어유표 없음(WindowServer가 매 프레임에 지시자를 그려넣는다). |
| `rdna4-pvgl=1` | 준가상 GPU 장치우의 OpenGL(기정 꺼짐: 고유탁상화면에서는 OpenGL이 구동프로그람 자체 가속기우에서 동작한다, `rdna4-accelgl`). |
| `rdna4-pvmac2=1` | 준가상장치가 Mac GPU family 2를 보고한다: Safari에서의 WebGL(Chrome의것은 아직 동작하지 않는다). |
| `rdna4-pvscaled=0` | 모니터보다 큰 확대축소방식 없음. |
| `rdna4-pvfast=0` | 각 크기를 가장 빠른 갱신률이 아니라 60 Hz에 가장 가까운 갱신률로. |
| `rdna4-linkup=1` | 방식이 요구할 때 기동현시장치의 DisplayPort련결을 현시장치의 최대(HBR3)까지 훈련시킨다(200과 240 Hz의 2560x1440용); `2`: 내장프로그람이 낮아진 상태로 남겨둔 련결도 기동할 때 훈련시킨다(기정으로 꺼짐). |
| `rdna4-qhd2=<1-3>` | 두번째 2560x1440 DisplayPort현시장치를 60 Hz보다 높게 쓴다: 1은 144 Hz까지, 2는 165 Hz까지, 3은 련결이 감당하는데까지(기정으로 꺼짐). |
| `rdna4-dmubload=0`, `rdna4-dcninit=0`, `rdna4-coldboot=1` | kext 자체의것이 아니라 카드 내장프로그람(GOP)이 쓰는 현시내장프로그람; 아무것도 없는 상태에서 시작하지 않고 내장프로그람이 남겨둔대로의 현시엔진; 재설정된 카드로부터의 실제 랭기동. |
| `rdna4-dispclk=<MHz>`, `rdna4-dcfclk=<MHz>`, `rdna4-uclk=<MHz>`, `rdna4-fclk=<MHz>` | 전력관리 내장프로그람에 요구하는 클로크최소값(`rdna4-dispclk=0`: 클로크를 그대로 두며 4K 없음). |
| `rdna4-vmshared=<0-2>`, `rdna4-hang=0` | 계산작업이 실행되는 곳(2, 기정: 저장소에서 할당되는 주소공간, 응용프로그람마다 하나; 1: 공유되는 핵심부대기렬 2개와 주소공간 8개); 멎은 작업으로부터의 복구 끔. |
| `rdna4-trap=0` | 셰이더의 트랩처리기 없음: 자기것이 아닌 기억기를 읽거나 쓰는 셰이더, 또는 끝나지 않는 셰이더가 재기동할 때까지 도형처리고리를 멈춘다. |
| `rdna4-client-policy=root` | 계산실행환경의 의뢰기를 root에게만 허용한다. 기정으로는 가입한 리용자와 WindowServer(고유 Metal 장치의 응용프로그람들)에게도 허용하되 자체 GPU 주소공간(`rdna4-vm=1`)에서만, 그리고 현시, 수감부, 전력 호출은 없이 허용한다. |
| `rdna4-nativews=0`, `rdna4-nativeheld=0` | 준가상 GPU와 함께: WindowServer를 위한 Apple의 Metal 플러그인(기정 3: 구동프로그람 자체의것); WindowServer의 대상을 VRAM에 두지 않음. |
| `rdna4-cursor=1` | 준가상 GPU없이 하드웨어유표(Apple의 프레임완충기 구동프로그람을 통하여). |
| `rdna4-trace=1` | Apple의 프레임완충기 구동프로그람이 우리 구동프로그람에 하는 모든 요청을 기록한다. |
| `rdna4-gputimeline=1` | 각 그라픽 및 Vulkan 제출이 언제 실행되였는가를 기록한다(`sysctl debug.rdna4_gputimeline`로도; `tools/rig/gpu-timeline.py`가 그것을 읽는다). |
| `rdna4-pcidiag=1` | 구동프로그람이 붙는 전후의 카드 PCI 상태를 기록한다. |
| `-rdna4dbg` | 플러그인을 위한 Lilu의 오유수정기록(Lilu DEBUG 구축). |

진단 및 실험용 인수(`rdna4-modedump`, `rdna4-dmubping`, `rdna4-dmubhist`, `rdna4-dmubver`, `rdna4-smuping`,
`rdna4-ihdump`, `rdna4-ih`, `rdna4-pspdump`, `rdna4-dptrain`, `rdna4-wakediff`, `rdna4-clocks`, `rdna4-coldprobe`,
`rdna4-lutbypass`, `rdna4-8bpc`, `rdna4-keepbpc`, `rdna4-pm`, `rdna4-sleeptest`, `rdna4-gfx*`, `rdna4-vm-*`, `rdna4-cursor*`,
`rdna4-pvgpu-class`, `rdna4-pvgpu-match`, `rdna4-accelcensus`, `rdna4-dscboot`, `rdna4-flip`, `rdna4-vbl`,
`rdna4-faultpage`, `rdna4-sleepkeep`, `rdna4-sleepabort`, `rdna4-steptrace`, `rdna4-ndrvdelay`, `rdna4-kextpoll`,
`rdna4-jpegprobe`, `rdna4-vpanub`, `rdna4-vrambench`, `rdna4-vrrprobe`, `rdna4-nativeapps`, ...)는 `src/`안의 그것이 쓰이는 곳과
`docs/`([docs/index.md](../index.md))에 설명되여있다.

## 동작원리

macOS 구동프로그람이 없는 카드에서 macOS는 Apple의 일반 `IONDRVFramebuffer`와 그 기동 NDRV로 내장프로그람의
프레임완충기를 구동하는데 그것은 한가지 방식만 알고 모니터에 대해서는 아무것도 모른다. 그 구동프로그람이 NDRV에
하는 모든 요청은 `IONDRVFramebuffer::doDriverIO`를 거친다.

1. **갈구리**(`src/kext/common/plugin.cpp`): Lilu가 `doDriverIO`의 경로를 바꾼다. Navi 48 카드의 프레임완충기에는 kext가
   대답하고 그밖의 모든것에는 Apple의 코드가 대답한다. (독립형 `IOFramebuffer` kext는 적재될수 없다: 그
   기본틀은 체계핵심부모음에 있고 OpenCore는 기동모음에 주입하며 Tahoe는 임시서명된 kext에
   `/Library/Extensions`를 닫는다.)
2. **장치**(`src/kext/display/device.cpp`): BAR5 등록기, VBIOS, IP 발견정보, 내장프로그람이 켠 관로, 모니터들의 EDID,
   방식표.
3. **대답**(`src/kext/display/ndrv.cpp`): 방식, 시간설정, 련결상태, EDID, 현시전원은 kext의 상태로부터 대답한다. Apple의
   코드는 IOFramebuffer쪽(방식캐쉬, 조종탁, 전력관리)을 맡는다.
4. **현시장치**: 방식절환, 추가관로, 련결훈련, 휴면은 현시엔진으로 가는데 대부분 `amdgpu`가 하는것처럼
   현시마이크로조종기(DMUB)의 명령을 통한다(`src/kext/display/modeset.cpp`, `src/kext/display/pipe2/pipe2.cpp`, `src/kext/io/dp/dptrain.cpp`).
5. **계산**(`src/kext/compute/compute.cpp`, `src/kext/compute/runtime.cpp`): PSP가 내장프로그람을 적재하고 그다음 SMU, 그라픽 및
   계산엔진, 복사엔진, GPU의 페지표들이 올라온다.
6. **Metal**(`make PVGPU=1`): 기정으로 kext는 자체 가속기를 공개하고(`src/kext/accel/rdna4accel.cpp`,
   `src/kext/accel/ioaccel_thunks.S`) 자기 Metal 구동프로그람번들의 이름을 Metal에 알려주며 WindowServer와 응용프로그람들이
   그우에서 동작한다. 명령흐름은 kext의 실행환경(`src/kext/compute/n48nkext.cpp`)을 통하여 제출되고 쉐이더는 `air2amdgpu`가
   AIR로부터 번역한다. `rdna4-accel=0 rdna4-pvgpu=1`이면 kext는 그대신 Apple의 `AppleParavirtGPU`의 호스트역할을
   하여(`src/kext/pvgpu/pvgpu.cpp`) 그 명령흐름을 카드에서 실행한다. 어느 경우에나 현시장치들은 카드의 현시엔진이
   주사출력한다(`src/kext/pvgpu/pvscanout.hpp`).

각 층이 찾아낸것은 레지스트리(registry)에 공개되며(`AtomBIOS,*`, `Discovery,*`, `Pipe,*`, `Modes,Count`,
`VRAM,TotalMB`, ...) `ioreg`로 볼수 있다.

## 계산실행환경

`rdna4-compute=7`이면 kext는 `RDNA4ComputeService`를 공개하며 root로 실행되는 프로그람들은 clang이 구축하는 그대로의
gfx1201 커널을 실행할수 있다(`clang -target amdgcn-amd-amdhsa -mcpu=gfx1201`, 그다음 `ld.lld -shared`):

```sh
sudo rdna4-run info                   # stage, heap, the client's address space
sudo rdna4-run selftest               # kernels with LDS and barriers, every result checked
sudo rdna4-run bench                  # transfers, VRAM bandwidth, SGEMM and WMMA against the CPU
sudo rdna4-run sensors                # temperature, power, clocks
sudo rdna4-run load k.hsaco my_kernel # load a code object, describe a kernel
```

C에서는 `src/gpubundle/include/librdna4.h`를 리용한다:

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

커널은 자기 kernarg와 작업그룹당 최대 64 KiB의 LDS, lane당 최대 16 KiB의 스크래치기억기를 받는다. dispatch지시자나 대기렬지시자를 요구하는 커널은 적재시에 거부되며 그 리유는 핵심부기록에 남는다.

## 구축

하위모듈과 함께 복제한다(`git clone --recursive` 또는 `git submodule update --init`; 그것들은 `lib/`에 있다).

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

결과물은 `Build/AMDRadeonRDNA4-<version>-<RELEASE|DEBUG>/`(kext, 구동프로그람번들, 프로그람들이 있는 `bin/`)로 간다.
`make product-dir`는 그 등록부를 출력한다. `Makefile`은 macOS에 들어있는 GNU make 3.81과 BSD make에서 동작한다.
`AMDRadeonRDNA4.xcodeproj`는 그것의 앞단이다.

Xcode가 없어도 그것의 Command Line Tools만 있으면 `make metal-driver`와 `make package GADGET=0`을 실행할수 있다. 이때에는 macOS가 응용프로그람용으로 가지고있는 콤파일러가
번들의 Metal 서고들을 만든다(`tools/metal/metalc.m`). 이렇게 만든 서고들에는 그것을 만든 macOS나 그보다 새로운 판본이 필요하다. 다른 사람들이 설치할것은 Xcode로 만들어야 한다.

**Linux / WSL**에서는 macOS SDK로 만든 [osxcross](https://github.com/tpoechtrager/osxcross) 도구사슬을 리용한다(kext
번들에는 Apple의 ld64가 필요하다): `tools/build/build-osxcross.sh`. `make test`에는 clang만 있으면 된다.

## 가상기계에서의 시험

`VMTEST=1` 구축은 QEMU의 `vmware-svga`도 자기것으로 받아들인다(등록기작업 없음, 시험용 고정 EDID, 방식절환은
가상기계현시화면의 크기를 바꾼다). [OSX-KVM](https://github.com/kholia/OSX-KVM) 손님체계를 위한것이다:

```sh
tools/build/build-osxcross.sh VMTEST=1
tools/vm/vm-opencore.sh --kext "$(make -s product-dir VMTEST=1)"/AMDRadeonRDNA4.kext --lilu ~/kexts/Lilu.kext
```

`emu/`에는 RX 9070 XT의 QEMU 모형(그 PCI 식별정보, BAR, GOP가 남기는 등록기상태, kext가 순환조사하는것을 위한
살아있는 엔진, 선택 ROM안의 GOP 구동프로그람)이 있으므로 실제 카드용 구축이 가상기계에서 자체 코드경로를 실행한다:
`tools/vm/emu-build.sh`, 그다음 `tools/vm/emu-boot.sh`. QEMU 장치는 GPL-2.0-or-later이고 GOP 구동프로그람은
BSD-2-Clause-Patent이며 저장소의 나머지는 BSD-3-Clause이다.

## 문서

각 등록부와 원천화일이 무엇인지: [docs/index.md](../index.md). 준가상 GPU의 설계메모와 측정결과는
`docs/m0-pvgpu.md`와 `docs/m1-stream.md`에, 고유 Metal 구동프로그람의것은 `docs/native-metal-spike.md`에 있다.

## 성능

2026-12-27에 0.6.0으로 Resizable BAR를 켠 RX 9070 XT, Ryzen 7 9700X, macOS Tahoe 26.6.2에서 측정하였다. 매 수값은 세번 실행한 결과의 가운데값이다.

**이 프로젝트의 시험에서는 Apple M5 Mac을 기준으로 삼는다**(8핵심 GPU, 16 GB, macOS 26.5.2). `test/`의 Metal 시험을 이 Mac에서도 실행하고 카드의 결과를 Apple 자체 구동프로그람의
결과와 대조한다. 표에는 비교를 위하여 그 속도도 함께 주었다. 하나는 탁상형콤퓨터용 도형카드이고 다른 하나는 처리기에 내장된 GPU이므로 두 구동프로그람이 아니라 두 기계를 비교한것이다.

| 시험 | RX 9070 XT | Apple M5 |
|---|---|---|
| FP32 곱하기-더하기 | 40 TFLOPS | 3.0 TFLOPS |
| 4 MiB 완충기를 읽고 쓰는 핵심부 | 3230 GB/s | 299 GB/s |
| 256 MiB 완충기를 읽고 쓰는 핵심부 | 575 GB/s | 130 GB/s |
| 4 MiB 완충기의 복사 | 2220 GB/s | 300 GB/s |
| 256 MiB 완충기의 복사 | 574 GB/s | 133 GB/s |
| 그리기호출 1000번 | 1.11 ms | 0.25 ms |
| 그리기호출 10000번 | 11.2 ms | 0.77 ms |
| 3각형 131072개의 가속구조 만들기 | 23 ms | 3.9 ms |
| 3각형 131072개로 된 언덕을 향한 광선, 카메라에서 | 6700 백만개/s | 3950 백만개/s |
| 3각형 131072개로 된 언덕을 향한 광선, 우연방향 | 2080 백만개/s | 2650 백만개/s |
| 흩어진 3각형 131072개를 향한 광선, 카메라에서 | 878 백만개/s | 1570 백만개/s |
| 흩어진 3각형 131072개를 향한 광선, 우연방향 | 514 백만개/s | 340 백만개/s |
| 그물 사본 2000개를 향한 광선, 카메라에서 | 1530 백만개/s | 1960 백만개/s |
| 그물 사본 2000개를 향한 광선, 우연방향 | 721 백만개/s | 1040 백만개/s |

전송속도는 읽은 바이트와 쓴 바이트를 다 센 값이다. 그리기호출과 가속구조 만들기, 그리고 광선시험 여섯개가운데서 네개에서는 M5가 앞선다.

| 카드에서 실행한 유희 | 결과 |
|---|---|
| vkQuake (MoltenVK), `timedemo demo1`, 1920x1080 | 139.5 fps |
| vkQuake2, `timedemo` `demo1.dm2`, 5120x2880 | 247 fps |
| OpenMW RTX, Vulkan 경로추적, 1920x1080, 계산은 1280x720 | 118.0 fps |

| MLX: 행렬곱하기 | RX 9070 XT | Apple M5 |
|---|---|---|
| 1024x1024, FP32 | 14.1 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP32 | 25.4 TFLOPS | 2.8 TFLOPS |
| 4096x4096, FP32 | 28.0 TFLOPS | 2.8 TFLOPS |
| 1024x1024, FP16 | 29.7 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP16 | 84.9 TFLOPS | 2.9 TFLOPS |
| 4096x4096, FP16 | 124.1 TFLOPS | 3.1 TFLOPS |

카드에서는 MLX 0.34.0을 실행하였다. M5에서는 Homebrew가 구축한 MLX 0.32.1을 실행하였는데 여기에는 M5의 신경망가속기용 핵심부가 없다. 그것이 있는 구축판은 측정하지 않았다. 행렬 하나 또는 둘 다 전치된
경우 FP32는 카드에서 14~31 TFLOPS로 실행된다.

사용한 프로그람은 `test/metal-bench.m`, `test/ray-bench.m`, `test/mlx-matmul.cpp`이다.

## 알려진 문제

### 모니터와 방식

- Tahoe에서는 기동할 때 련결되여있지 않던 현시장치를 후에 꽂아도 켜지지 않는다: 련결한 상태에서 재기동하라.
  (`rdna4-accelbare=0`은 Tahoe이전처럼 WindowServer에 사용되지 않는 포구들을 보여주며 거기서는 동작한다. Tahoe에서는
  시험해보지 않았다.)
- DSC를 쓰지 않는 빠른 DisplayPort 방식은 카드의 첫번째 DisplayPort 접속구에 련결된 기동현시장치에 대해서만 3840x2160까지 계산된다. 다른 접속구나 더 넓은 방식에서는 kext 자체의 표에 시간값이
  없으면 현시장치가 더 느린 방식에 머무른다. 현시장치의 이름과 기록의 `modes:` 행들을 담은 issue를 내면 추가된다.
- 현시흐름압축(DSC, 120, 144 및 240 Hz의 3840x2160과 같은 방식용)은 카드의 첫번째 DisplayPort 련결구에 련결된
  DisplayPort 기동현시장치에서, OpenCore 조종탁이 그 방식과 같은 크기일 때만 동작한다. 련결된 현시장치가 그것 하나뿐이면 더 작은 조종탁으로도 된다. 두번째 현시장치가 옆에 있으면
  240 Hz의 4K가 나타나지 않을수 있다. DSC는 두번째 현시장치에서는 동작하지 않는다.
- OpenCore 조종탁보다 큰 방식은 DisplayPort 기동현시장치에서 그것이 련결된 유일한 현시장치일 때만 동작한다. HDMI
  기동현시장치는 수동형 DP++ 변환기뒤의 4K 모니터를 제외하고는 조종탁크기에 머문다. OpenCore의 `Resolution`을 `Max`로
  설정하면 두가지를 다 피할수 있다.
- DisplayPort MST(사슬식으로 련결한 모니터, MST 집선기와 도크)는 지원하지 않는다.
- HDMI 2.1(FRL)은 지원하지 않는다: HDMI는 600 MHz, 60 Hz의 3840x2160까지이다.
- HDR은 EDID가 HDR10을 받아들이는 DisplayPort 기동현시장치에서만 동작하며 마스터링자료는 모니터에 맡긴다.
- HDMI를 통한 음향은 지원하지 않는다.

### 그라픽, 계산과 비데오

- 쉐이더가 부호화한 명령을 실행하면 실행마다 한번 CPU가 카드를 기다린다. tessellation을 쓰는 그리기에서도 카드가 그 결수를 아직 쓰고있는 동안 기다린다.
- 준가상방식(`rdna4-accel=0 rdna4-pvgpu=1`)에는 광선추적, Metal 더미, 인수완충기, 간접명령완충기가 없으며 단계당 최대 16개의 텍스쳐만 있으므로 Chrome의 WebGL은 동작하지 않는다.
  고유구동프로그람(기정)에는 이것들이 다 있다.
- 카드에서의 OpenGL에는 Tahoe 26.6.2의 묘화기가 필요하다. 다른 Tahoe 판들에서는 OpenGL이 쏘프트웨어로 동작한다.
- 이미 실행중인 프레임은 중단시킬수 없다: 카드는 작업과 작업사이에서만 응용프로그람들의 그라픽작업을 절환하므로 무거운
  유희는 탁상화면을 끊기게 할수 있다. 끝나지 않는 그리기는 약 2초동안 카드를
  차지한 다음 끝내여지고 해당 응용프로그람에 통지된다.
- Chromium과 Electron 창들에 이전 화면의 64화소블로크들이 때때로 나타난다(issue #114).
- 열람기의 비데오에서 프레임이 빠질수 있으며 현시장치가 1대일 때 관찰되였다(issue #112). 보고자에게는
  `rdna4-headvbl=1`이 도움이 되였다.
- 열쇠프레임들사이에서 크기가 바뀌는 VP9 또는 AV1 흐름(참조확대축소)은 복호화되지 않으며 AV1 super-resolution도
  마찬가지이다. 열쇠프레임에서의 크기변경은 따라간다.
- HDCP: 보호된 내용(Apple TV 응용프로그람의 구입 및 대여물, Safari의 DRM 흐름)은 재생되지 않는다. DisplayPort현시장치와의 련결은 현시장치가 지원하면 HDCP 2.2 또는 1.4로
  암호화된다(`rdna4-hdcp=0`으로 끈다, [docs/hdcp-plan.md](../hdcp-plan.md)). HDMI에는 HDCP가 없다. 어쨌든 FairPlay가 구동프로그람 자체의 비데오복호화를 받아들일 가능성은
  적다(issue #109).

### 기계와 카드

- 카드는 내장프로그람의 기본현시장치여야 한다. 다른 GPU(실례로 Intel iGPU)가 기본현시장치이면 구동프로그람의 계산과
  Metal이 시작되지 않는다.
- 다음의 경우에 기억기 클로크는 최고준위에 머물며 그로 하여 무부하시 전력이 늘어난다: 기동현시장치가 아닌 현시장치가 4K로 동작할 때, 기동현시장치의 방식이 600 MHz를 넘을 때(144 Hz의 4K), 그리고 수직공백이 600
  us보다 짧은 방식일 때 (대부분의 높은 갱신률, 그리고 축소공백을 쓰는 많은 60 Hz 방식). 현시장치들이 잠자는 동안에는 풀린다.
- Navi 44 카드들(RX 9060 XT, RX 9060)은 리용자들의 기계에서만 실행되였다. 그중 하나에서는 WindowServer가 현시장치들을
  설정하는 도중에 멈춘다(issue #42).
- Sequoia 15.8.3의 RX 9070 GRE에서는 Weather.app이 열리자마자 종료한다(issue #108).
- 가상기계에 직통련결한 경우(Proxmox, VFIO) macOS가 종료되였거나 재기동된 다음 가상기계가 다시 시작되면 카드가 호스트를
  멎게 할수 있다(issue #130).
- 한 RX 9070 XT(Tahoe 26.7.5)에서는 Resizable BAR를 켜면 Metal이 시동되지 않고 끄면 4K 현시장치가 깜빡인다. 원인은 아직 모른다(issue #201).

## 사용허가

AMDRadeonRDNA4는 [BSD 3-Clause License](../../LICENSE)에 따라 발행된다. Copyright (c) 2026 Sunneva N. Mariu. 발행판에는
AMD의 내장프로그람을 비롯하여 자체의 사용허가를 가진 구성요소들도 들어있다: [docs/licenses.md](../licenses.md)에 그
목록이 있다. `emu/`의 QEMU 장치는 GPL-2.0-or-later이고 그 GOP 구동프로그람은 BSD-2-Clause-Patent이며 둘다 발행판에는
들어있지 않다.
