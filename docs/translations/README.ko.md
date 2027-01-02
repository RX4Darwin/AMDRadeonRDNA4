<div align="center">

[English](../../README.md) | [Français](README.fr.md) | [Español](README.es.md) | [Português](README.pt-BR.md) | [Deutsch](README.de.md) | [Dansk](README.da.md) | [Svenska](README.sv.md) | [Íslenska](README.is.md) | [Polski](README.pl.md) | [Türkçe](README.tr.md) | [العربية](README.ar.md) | [فارسی](README.fa.md) | [हिन्दी](README.hi.md) | [Русский](README.ru.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [조선말](README.ko-KP.md)

# AMDRadeonRDNA4

macOS용 네이티브 RDNA 4 디스플레이 및 그래픽 드라이버

지원 카드:

Radeon RX 9060 | Radeon RX 9060 XT | Radeon RX 9070 | Radeon RX 9070 XT | Radeon RX 9070 GRE | Radeon AI PRO R9700

[![CI](https://img.shields.io/github/actions/workflow/status/RX4Darwin/AMDRadeonRDNA4/ci.yml?branch=next&label=CI)](https://github.com/RX4Darwin/AMDRadeonRDNA4/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/RX4Darwin/AMDRadeonRDNA4?color=yellow)](../../LICENSE)
[![Arch](https://img.shields.io/badge/arch-x86__64-blue)](#지원-카드)
[![GPU](https://img.shields.io/badge/GPU-AMD%20Radeon%20RDNA4-red?logo=amd&logoColor=white)](#지원-카드)
[![OS](https://img.shields.io/badge/OS-macOS-grey?logo=apple&logoColor=white)](#macos-버전)
[![Issues](https://img.shields.io/github/issues/RX4Darwin/AMDRadeonRDNA4?color=yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/issues)
[![PRs](https://img.shields.io/badge/PRs-welcome-yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/pulls)
[![Release](https://img.shields.io/github/v/release/RX4Darwin/AMDRadeonRDNA4?color=orange)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases/latest)
[![Contributors](https://img.shields.io/github/contributors/RX4Darwin/AMDRadeonRDNA4?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/graphs/contributors)
[![Downloads](https://img.shields.io/github/downloads/RX4Darwin/AMDRadeonRDNA4/total?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases)
[![Stars](https://img.shields.io/github/stars/RX4Darwin/AMDRadeonRDNA4?style=flat)](https://github.com/RX4Darwin/AMDRadeonRDNA4/stargazers)

![이 Mac에 관하여: macOS Tahoe 26.6.2의 AMD Radeon RX 9070 XT 16 GB](../images/about-this-mac.webp)

</div>

> 이 문서는 번역본이다. 내용이 서로 다를 경우 영어 [README](../../README.md)가 우선한다.

x86_64 해킨토시에서 AMD Radeon **RDNA 4** 그래픽 카드(Navi 48: RX 9070 XT, RX 9070, RX 9070 GRE, Radeon AI PRO R9700; Navi 44: RX 9060 XT, RX 9060)를 구동하는 macOS 드라이버다. OpenCore가 주입하는 **Lilu 플러그인**이며, MacKernelSDK를 기반으로 빌드한다. Apple Silicon과 Linux/WSL에서 크로스 컴파일할 수 있다.

macOS에는 RDNA 3나 RDNA 4용 드라이버가 없다. Apple의 AMD 지원은 RDNA 2에서 끝나며, RDNA 2 드라이버를 Navi 48로 속여(spoof) 쓸 수도 없다(명령 스트림이 다른 아키텍처의 것이기 때문이다). AMDRadeonRDNA4는 카드를 직접 구동한다.

- **디스플레이**: DisplayPort와 HDMI로 최대 4대. 모니터의 모드, 모드 전환, 핫플러그, 디스플레이 잠자기와 시스템 잠자기를 지원한다. 디스플레이 컨트롤러(DCN 4.01)는 `amdgpu`의 display core를 따라 커널 확장(kext)이 직접 프로그래밍한다.
- **Metal, OpenGL, Vulkan**(데스크톱과 앱용): 드라이버는 카드용 자체 Metal 드라이버를 자체 가속기(accelerator) 위에서 제공한다. 그래서 WindowServer가 카드에서 화면을 합성하고, Metal, OpenGL, Vulkan 앱(MoltenVK를 통해)이 카드에서 그린다. 이것이 기본 동작이며 가상 GPU는 쓰지 않는다(`make PVGPU=1`로 빌드). macOS의 반가상화(paravirtual) GPU 드라이버는 대안으로 남겨 두었다(`rdna4-accel=0 rdna4-pvgpu=1`).
- **컴퓨트**: GFX12 커맨드 프로세서, 그 링(ring), 메모리 관리, gfx1201 커널용 컴퓨트 런타임을 처음부터 새로 작성했다.

버전과 각 버전의 변경 사항은 [CHANGELOG.md](../../CHANGELOG.md)에, 브랜치, 버전 번호, 릴리스에 관한 내용은 [CONTRIBUTING.md](../../CONTRIBUTING.md)에 있다. 2026년 10월까지 이 드라이버의 이름은 RDNA4FB였으며, 오래된 로그 파일에는 그 이름이 남아 있다.

## 지원 카드

| 카드 | 칩 | PCI ID(리비전) | 상태 |
|---|---|---|---|
| <sub>Radeon RX 9070 XT</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC0`)</sub> | <sub>**지원.** 모든 개발과 테스트가 이루어지는 카드다.</sub> |
| <sub>Radeon RX 9070</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC3`)</sub> | <sub>**지원, 사용자가 실행.** 드라이버 자체 가속기 위에서 Metal과 OpenGL로 구동되는 데스크톱: Sequoia 15.8.2에서 4K 디스플레이 3대(기여자, PR 45, 61, 119, 125), Tahoe 26.7.3에서 DisplayPort 디스플레이 2대와 240 Hz 5K 디스플레이(issue #106, #124).</sub> |
| <sub>Radeon RX 9070 GRE</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC2`)</sub> | <sub>**지원, 사용자가 실행.** 리비전 `0xC2` 카드에서 Tahoe 26.7.2 기준 0.4.0부터 데스크톱이 Metal로 카드에서 합성된다(issue #10). Sequoia 15.8.3에서는 0.5.4로 가속 데스크톱이 동작하지만, Weather.app이 Metal Performance Shaders 커널을 컴파일하다가 중단된다(issue #108, 미해결). 48개의 컴퓨트 유닛이 보고된다.</sub> |
| <sub>Radeon AI PRO R9700</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7551`</sub> | <sub>**지원, 기여자가 실행.** Proxmox VM에서 Sequoia 15.8.1로 패스스루: 3440x1440에서 드라이버 자체 가속기 위의 데스크톱, Metal 게임, 모드 전환, 부트 디스플레이의 원래 주사율(PR 46-49, 55, 56). 짧은 수직 블랭크를 위한 메모리 클럭 고정과 VM용 GFXOFF 가드는 PR 54(미병합)에 있다. 베어 메탈에서는 아직 실행해 보지 않았다.</sub> |
| <sub>Radeon RX 9060 XT</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590` (`0xC0`)</sub> | <sub>**실험적: 사용자 환경에서만 실행됨.** RX 9060 XT 8 GB(Tahoe 26.6.2, HDMI 디스플레이 2대, issue #34)에서는 초기화(bring-up) 전체가 완료되고 WindowServer가 카드에서 합성한다: Liquid Glass, Metal, 144 Hz와 240 Hz의 HDMI. Intel iGPU가 있는 머신의 RX 9060 XT 16 GB(Tahoe 26.7.2, issue #42)에서는 초기화는 끝나지만 WindowServer가 디스플레이를 설정하는 도중에 중단된다(미해결). 다른 사용자의 RX 9060 XT는 DisplayPort로 MSI MP243X를 75 Hz와 100 Hz로 구동한다(Tahoe 26.7.4, issue #127). 또 다른 RX 9060 XT 16 GB는 0.5.11에서 가속으로 동작한다(issue #162). kext에는 이 카드 전용 펌웨어 세트(PSP 14.0.2, SMU 14.0.2, SDMA 7.0.0, GC 12.0.0)가 들어 있으며, 카드가 보고하는 GC 버전에 따라 선택된다. Linux에서 RX 9060 XT 16 GB로 측정한 결과: 레지스터 베이스와 `GB_ADDR_CONFIG`는 RX 9070 XT와 같고, 셰이더 엔진 2개와 컴퓨트 유닛 32개이며, 이 카드 VBIOS의 디스플레이 경로(DisplayPort 2개, HDMI 1개)를 호스트 테스트가 파싱하고, kext의 삼각형 및 컬러 삼각형 스트림이 올바르게 그려진다. kext는 또한 이 카드의 VBIOS와 펌웨어로 에뮬레이터에서 모든 초기화 단계를 통과한다(PR 17). 여기서는 Navi 44 카드에서 실행해 보지 않았다.</sub> |
| <sub>Radeon RX 9060</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590`</sub> | <sub>RX 9060 XT와 같으며 테스트되지 않았다. 현재로서는 RX 9060 XT(컴퓨트 유닛 32개)로 이름이 붙고 집계된다.</sub> |

카드마다 다른 정보(VRAM 크기, 셰이더 엔진, 디스플레이 경로, 컴퓨트 풀의 위치)는 가정하지 않고 카드에서 읽는다(`src/kext/amdgpu/sku.hpp`에는 이름과 컴퓨트 유닛 수만 있다). `lib/linux-firmware/amdgpu/`에 두 칩의 펌웨어 세트가 모두 있으면 하나의 kext에 둘 다 들어간다(`tools/build/fetch-firmware.sh`가 둘 다 받아 온다). 빌드에 해당 펌웨어 세트가 없는 카드는 펌웨어 단계에서 그 사실을 알리는 메시지와 함께 멈춘다.

Linux에서 RX 9060 XT의 디스플레이 엔진 레지스터를 차례로 읽었더니(`tools/linux/linux-capture.sh`) `ODM_MEM_PWR_CTRL2`에서 머신이 멈췄다. kext는 이 레지스터를 절대 읽지 않으며, 자세한 내용은 `docs/emu-linux.md`에 있다.

## macOS 버전

| macOS | 상태 |
|---|---|
| <sub>macOS 27(x86_64 커널, 예: Liberator)</sub> | <sub>**아직 실행하지 않음**. kext는 Darwin 26을 받아들인다. Lilu 자체는 이를 지원하는 Lilu 릴리스가 나올 때까지 여기서 `-lilubetaall`이 필요하다.</sub> |
| <sub>**Tahoe 26.6.2**</sub> | <sub>**테스트됨**: 주 테스트 시스템. *기능*에 있는 모든 것이 여기서 동작하며, Metal, OpenGL, Vulkan도 포함된다.</sub> |
| <sub>Tahoe 26.7.2 - 26.7.5</sub> | <sub>**사용자 보고**: 드라이버 가속기 위의 데스크톱이 RX 9070 XT(26.7.3, issue #23, #40 및 한 기여자의 PR), RX 9070(26.7.3, issue #106, #124), RX 9070 GRE(26.7.2, issue #10)에서 동작한다. RX 9060 XT의 디스플레이(26.7.4, issue #127)와 초기화(26.7.2, issue #42). 여기서는 실행해 보지 않았다.</sub> |
| <sub>Tahoe 26.0 - 26.6.1, 26.8 이후</sub> | <sub>**테스트 필요.** 디스플레이와 컴퓨트는 26.6.2에서처럼 동작할 것이다. 카드에서의 OpenGL은 Tahoe 26.6.2의 렌더러가 필요하다(kext가 로드될 때 이를 패치하며, 다른 버전은 소프트웨어로 남는다). 또한 드라이버의 IOSurface 조회는 26.6.2의 IOSurface 내부 구조를 따른다.</sub> |
| <sub>**Sequoia 15.8.2**</sub> | <sub>기여자(Jan Claußen)가 RX 9070에서 **테스트함**: 4K 디스플레이 3대(2대는 패시브 DP++ 어댑터 경유)로 드라이버 자체 가속기 위의 데스크톱, 핫플러그, 드라이버 Metal 장치 위의 OpenGL 창(kitty). GL 앱(Mixxx)의 프레임 페이싱, 비디오 배경화면, 하드웨어 비디오(PR 45). 그 머신에서는 시스템 잠자기를 쓸 수 없다(`rdna4-syssleep=0`).</sub> |
| <sub>Sequoia 15.8.1, 15.8.3</sub> | <sub>**사용자 보고**: Proxmox VM에서 15.8.1로 패스스루한 AI PRO R9700(기여자, PR 46-49, 54-56)과 15.8.3의 RX 9070 GRE(issue #108). 둘 다 드라이버 가속기 위의 데스크톱으로 동작한다. 여기서는 실행해 보지 않았다.</sub> |
| <sub>Sequoia 15.0 - 15.7</sub> | <sub>**테스트 필요.**</sub> |
| <sub>Sonoma 14, Ventura 13, Monterey 12</sub> | <sub>**테스트 필요.** kext는 macOS 11 이후용으로 빌드되지만, 이 버전들에서는 어떤 부분도 실행해 보지 않았다.</sub> |
| <sub>**Big Sur 11.6.6 / 11.7.10**</sub> | <sub>2026년 10월까지 디스플레이(디스플레이 2대, 모드 전환, 핫플러그, 디스플레이 잠자기)와 컴퓨트를 **테스트함**. Metal과 드라이버 가속기는 여기서 실행된 적이 없다.</sub> |

macOS 26에서는 Lilu **1.7.1 이상**이 필요하다(그보다 오래된 Lilu는 macOS 26에서 스스로 꺼진다).

## 기능

### 디스플레이

- 펌웨어(GOP)가 켠 디스플레이를 깜빡임이나 리셋 없이 넘겨받는다. EDID는 DisplayPort AUX나 HDMI DDC로 읽고, 그 모드를 macOS에 제공하며, 시스템 설정에 모니터 이름이 표시된다.
- DisplayPort와 HDMI에서 모니터 EDID 모드를 이용한 **모드 전환**: HDMI는 최대 600 MHz(HDMI 2.0, SCDC를 알리는 모니터에서는 스크램블링 적용), DisplayPort는 펌웨어가 트레이닝한 것보다 높은 모드(144 Hz의 2560x1440, 60 Hz의 3840x2160)를 위해 kext가 링크를 다시 트레이닝한다. 높은 주사율(120 Hz와 144 Hz의 1920x1080). 카드의 첫 번째 DisplayPort 커넥터에 연결된 부트 디스플레이에 대해서는 3840x2160과 픽셀 클럭 1080 MHz까지의 모든 모드에서 kext가 디스플레이 엔진의 타이밍을 직접 계산한다.
- **여러 디스플레이**: 부트 디스플레이 외에 최대 3대(`rdna4-heads`), 동시에 2대까지 테스트했다. kext는 Linux의 DCN 4.01 코드에서 생성한 레지스터 시퀀스로 추가 파이프를 직접 켠다. 두 HDMI 커넥터 어느 쪽이든 HDMI, kext 자체 링크 트레이닝을 쓰는 DisplayPort(`rdna4-head2dp=1`), 패시브 DP++ 어댑터 뒤의 HDMI 모니터를 지원한다.
- 두 번째 디스플레이의 **핫플러그**: 케이블을 뽑으면 macOS에서 오프라인이 되고, 다시 꽂으면 다시 켜진다. 다른 HDMI 커넥터로 옮겨 꽂아도 마찬가지다. Tahoe에서는 부팅할 때 디스플레이가 연결되어 있어야 한다([알려진 문제](#알려진-문제)).
- 모니터보다 큰 **HiDPI 및 스케일 모드**(4K 모니터에서 "2560x1440처럼 보임"), 카드에서 스케일링한다.
- HiDPI를 포함한 모든 디스플레이에서 **하드웨어 커서**(포인터가 움직여도 WindowServer가 아무것도 다시 그리지 않는다).
- 이를 지원하는 DisplayPort 모니터에서 **가변 주사율(FreeSync)**(테스트 장비의 두 모니터에서 48-144 Hz), 모니터의 최고 주사율에서도, HDR을 켠 상태에서도 동작한다.
- EDID가 HDR10을 지원하는 DisplayPort 부트 디스플레이에서 **HDR**: macOS가 디스플레이 설정에서 이를 제공하고, 모니터는 HDR 메타데이터(PQ)와 컴포넌트당 10비트의 BT.2020을 받는다. HiDPI "처럼 보임" 크기에서도 동작한다(60 Hz와 모니터의 최고 주사율에서: 두 배 크기로 그린 뒤 축소하므로 선명하다). 모니터의 4K보다 작은 크기의 HDR은 같은 주사율의 4K 모드에서 확대해 표시한다(덜 선명하다).
- **DisplayPort 오디오**: 각 DisplayPort 디스플레이가 자체 EDID에 따라 설정된 사운드 출력이 되며, Apple의 GPU 오디오 드라이버를 거친다.
- **디스플레이 잠자기와 시스템 잠자기**: 디스플레이가 잠들고 깨어난다. 시스템이 잠들었다 깨어나면 키를 누르고 몇 초 뒤 모든 디스플레이에 데스크톱이 돌아온다(전원이 끊겼던 카드를 처음부터 다시 초기화한다).
- **콜드 스타트**: 디스플레이 엔진을 kext 자체 디스플레이 펌웨어로 시작해 아무것도 없는 상태에서 켤 수 있으며, 카드를 리셋한 뒤에도 가능하다(`rdna4-dmubload`, `rdna4-dcninit`, `rdna4-coldboot`).

### Metal

드라이버에는 카드용 자체 Metal 드라이버가 있다. Apple의 Metal.framework가 로드하는 Metal 플러그인(`AMDRadeonRDNA4MTLDriver.bundle`)으로, 드라이버 자체의 가속기와 명령 제출 위에서 동작한다. 즉 가상 GPU 없이 네이티브로 Metal을 실행한다. WindowServer와 앱은 기본적으로 이를 사용한다(`src/kext/common/trial.cpp`; `rdna4-accel`, `rdna4-nativews`). 셰이더는 Apple의 AIR 형식으로 들어오며, 헬퍼(`src/gpubundle/helpers/air2amdgpu/air2amdgpu.cpp`, LLVM)가 gfx1201용으로 변환한다.

- 데스크톱: WindowServer가 카드에서 합성하고, 카드의 디스플레이 엔진이 스캔아웃한다. 로그인 창, Dock, 흐림 효과가 있는 Liquid Glass, 앱 창, 애니메이션 배경화면.
- 컴퓨트(간접 디스패치 포함)와 블릿(blit). 모든 형태의 드로우(인덱스, 인스턴스, 간접, 프리미티브 재시작), 버텍스 디스크립터(동적 스트라이드 포함), 최대 8개의 컬러 어태치먼트, 블렌딩(듀얼 소스 블렌딩 포함), 깊이 및 스텐실 테스트, 2x, 4x와 8x 멀티샘플링, sRGB, 밉 레벨이 있는 텍스처, 텍스처 뷰와 배열, 3D 텍스처, IOSurface.
- **레이 트레이싱**: 가속 구조(삼각형, 바운딩 박스, 곡선, 인스턴스)와 셰이더 내 레이 쿼리 및 교차 함수. 카드의 레이 가속기에서 실행된다. MetalQuake의 레이 트레이싱 그림자.
- 3D 게임: 4K 디스플레이의 HDR에서 초당 약 160프레임으로 실행되는 MetalQuake.
- 메시 셰이더와 오브젝트 셰이더, 테셀레이션, 함수 포인터, 동적 라이브러리, 바이너리 아카이브, 간접 명령 버퍼(CPU나 셰이더가 인코딩), 오클루전 쿼리, 래스터 순서 그룹, 배치 힙, 8x MSAA, BC 압축 텍스처, GPU 타임스탬프.
- Safari와 Chrome의 WebGL(Safari의 샌드박스된 GPU 프로세스가 번들을 로드하도록 `rdna4-webkitgpu`가 허용하며, 기본으로 켜져 있다).
- `tools/metal/m1/mtlprobe.m`으로 확인한다(`mtlprobe all`).

**Apple의 반가상화 GPU**(0.4.0 이전의 기본값, 현재는 `rdna4-accel=0 rdna4-pvgpu=1`)는 대안으로 남아 있다. macOS에는 가상 머신의 반가상화 GPU(`AppleParavirtGPU`)를 위한 Metal 드라이버가 들어 있으며, `make PVGPU=1`로 빌드하면 kext가 카드 위에서 그 호스트 역할을 하여(`src/kext/pvgpu/pvgpu.cpp`) Apple의 명령 스트림을 RX 9070에서 실행한다. 이 모드에는 레이 트레이싱, Metal 힙, 인자 버퍼(argument buffer), 간접 명령 버퍼가 없고, 셰이더 단계당 텍스처가 최대 16개이므로 일부 앱(Dawn을 통한 Chrome의 WebGL)은 실행되지 않는다.

### OpenGL

macOS의 OpenGL 4.1은 Metal 위에서 동작하므로(`AppleMetalOpenGLRenderer`), 드라이버의 Metal 장치를 통해 카드에서 실행된다(`rdna4-accelgl`, 기본으로 켜짐). 따라서 OpenGL 프로그램은 수정 없이 카드에서 그린다: kitty, Mixxx, Sublime Text. Tahoe 26.6.2의 렌더러만 해당한다(kext가 로드될 때 이를 패치한다).

### Vulkan

- Metal 위의 **MoltenVK를 통해**: Vulkan 앱과 게임이 일반 Mac에서처럼 실행된다. 드라이버 자체 Metal 장치에는 Metal 인자 버퍼가 있으므로 MoltenVK가 수정 없이 동작한다. 인자 버퍼가 없는 Apple의 반가상화 드라이버에서는 `src/gpubundle/vulkan/moltenvk/install.sh`(사용자당 한 번)로 이를 끈다.
- Mesa의 Vulkan 드라이버인 **RADV**를 macOS용으로 빌드(`make mesa`, `src/gpubundle/vulkan/`): Metal 없이 카드에서 Vulkan을 실행하며, 창에서도 동작하고(`VK_EXT_metal_surface`), 최대 여섯 프로그램을 동시에 실행한다. Khronos 로더를 쓰는 프로그램은 드라이버 번들의 매니페스트(아래 참고)를 통해 이를 찾는다. `src/gpubundle/vulkan/radv-app.sh`는 MoltenVK로 빌드된 앱의 사본을 만들어 RADV에서 실행되게 한다.

### 비디오

카드의 비디오 엔진(VCN 5.0)과 JPEG 디코더를 RADV의 Vulkan Video를 통해 사용한다.

- **macOS 자체 비디오의 디코딩**(VideoToolbox: QuickTime Player, Safari, 사진 앱의 미리보기): H.264, HEVC(Main, Main 10, HEIC 이미지), VP9(8비트와 10비트), AV1(8비트와 10비트), 최대 4K, 그리고 모션 JPEG.
- VideoToolbox의 하드웨어 인코더("Apple H.264 (HW)", "Apple HEVC (HW)")와 드라이버 자체의 AV1 인코더(8비트 4:2:0, 1080p에서 약 500 fps)를 통한 **인코딩**. 따라서 AVFoundation 내보내기와 하드웨어 인코딩을 요청하는 앱이 카드를 사용한다. 화면 녹화(스크린샷 도구 막대, QuickTime, `screencapture -v`)도 카드에서 인코딩된다.
- `ffmpeg -hwaccel vulkan`은 RADV를 통해 카드에서 디코딩과 인코딩을 한다.

기본으로 켜져 있다. `rdna4-vcn=0`은 비디오 엔진을 끄고, `rdna4-gva=0`은 macOS 자체 비디오를 소프트웨어로 처리하게 한다. 자세한 내용은 `docs/vcn-plan.md`와 `docs/jpeg-plan.md`에 있다.

### 업스케일링과 게임 설정

- 카드에서의 **MetalFX**: 공간 업스케일러는 AMD FSR 1로, 시간 업스케일러는 AMD FSR 3.1로 동작한다(Quake II와 MetalQuake의 MetalFX 설정).
- [RDNA4 Gadget](#rdna4-gadget)의 Tweaks 탭: **Super Resolution**(화면 크기보다 작게 그려지는 게임을 위한 FSR 1, 렌더 스케일 지정 가능), **Anti-Lag**(이를 내장한 Vulkan 게임을 위한 Anti-Lag 2).

### 스케줄링

각 앱의 그래픽 작업은 자체 하드웨어 큐로 가며, 카드의 MES 펌웨어가 스케줄링한다(`rdna4-mes`, 기본으로 켜짐; `rdna4-mes=0`은 이전처럼 모든 앱을 하나의 그래픽 링에 둔다). WindowServer의 큐는 짧게 유지되므로(`rdna4-mesdepth=1`) 앱의 프레임이 WindowServer의 여러 프레임 뒤에서 기다리지 않는다. Vulkan(RADV) 앱은 그래픽 링에 한 번에 하나의 제출만 유지하므로(`rdna4-n48ndepth=1`) 데스크톱이 게임의 큐 뒤에서 기다리지 않는다. `sudo sysctl debug.rdna4_n48nmes=1`(또는 `rdna4-n48nmes`)은 테스트 목적으로 Vulkan 앱에 대신 자체 MES 큐를 준다. `tools/rig/gpu-timeline.py`는 카드에서 무엇이 언제 실행되었는지 기록한다.

### 컴퓨트

`rdna4-run`과 `librdna4`는 root로 실행된 프로그램에서 gfx1201 커널(clang이 빌드한 그대로)을 카드에서 실행한다. VRAM의 버퍼, DMA 전송, 3차원 디스패치를 지원하며, 각 클라이언트는 자체 주소 공간을 가진다. SGEMM은 10-12 TFLOPS, 행렬 유닛(WMMA)은 FP16에서 99 TFLOPS. 아래 *컴퓨트 런타임*을 참고한다.

### 머신 러닝(MLX)

**실험적 기능, 0.5.10부터.** Apple의 [MLX](https://github.com/ml-explore/mlx)를 Metal 백엔드를 켜고(`CMakeLists.txt`의 한 줄) x86_64용으로 빌드하면 드라이버의 Metal 장치에서 실행된다. `test/mlx-ops.cpp`가 검사하는 72개 연산은 모두 올바른 결과를 내며, 난수(`mx.random`)도 동작한다. 4096x4096 행렬 곱셈은 FP32에서 약 28 TFLOPS, 카드의 행렬 유닛을 쓰는 FP16에서 124 TFLOPS로 실행된다.

BF16도 행렬 유닛을 쓰며, 검사하는 연산에는 양자화된 행렬 곱셈도 포함된다. 지금까지는 개별 연산만 테스트했으며, 언어 모델 같은 완전한 모델은 테스트하지 않았다.

### 전원

- 전원 관리 펌웨어가 자체 기능을 수행한다. 그래픽 클럭은 부하를 따라가고(부하 시 3.2 GHz, 유휴 시 약 250 MHz), 디스플레이 클럭은 디스플레이에 필요한 수준으로 유지된다.
- 센서: 온도, 전력, 클럭, 사용률(`rdna4-run sensors`). Apple의 AMD 드라이버가 쓰는 키로 가속기의 `PerformanceStatistics`에도 제공되므로, 활성 상태 보기의 GPU 기록, AMD Power Gadget, iStat이 이를 읽는다.
- **GFXOFF**: 그래픽 블록은 100 ms 동안 유휴 상태이면 전원이 꺼진다(화면이 정지해 있는 동안 약 3 W 절감; `rdna4-gfxoff=0`으로 끈다). MES가 앱의 큐를 스케줄링하는 동안에도 동작한다(`sudo sysctl debug.rdna4_mesgfxoff=0`은 그동안 블록을 켜 둔다). 앱(WindowServer 제외)이 작업하는 동안에는 켜진 상태로 남는다. 드로우 후 250 ms, 컴퓨트 디스패치 후 2초 동안이며(`debug.rdna4_gfxoff_gfx_ms`, `debug.rdna4_gfxoff_ms`), 컴퓨트 작업은 전원 관리 펌웨어에 COMPUTE 프로필을 요청한다(`debug.rdna4_workload`). 메모리 클럭은 디스플레이 구성에 따라 조절된다.
- **팬 제어**: 카드 자체의 곡선 또는 사용자 정의 5점 곡선, 0 RPM 포함([RDNA4 Gadget](#rdna4-gadget)).
- 유지되는 설정: `sudo sysctl debug.rdna4_settings="on rdna4-gfxcap=2000"`(NVRAM 변수 `rdna4-settings`). 매 부팅마다 적용되며 같은 이름의 부트 인자가 우선한다. `rdna4-pvcursor`, `rdna4-accelgl`, `rdna4-head2dp`, `rdna4-pvfast`, `rdna4-hotplug`, `rdna4-gfxcap`에 쓸 수 있다. 2분을 버티지 못한 부팅이 있으면 이 설정들은 꺼진다.

## RDNA4 Gadget

<div align="center">

![RDNA4 Gadget: 메뉴 막대의 측정값과 Driver, Tweaks, Fans, Gadget 탭](../images/gadget.gif)

</div>

카드와 드라이버를 위한 메뉴 막대 앱이다. 설치 프로그램이 `RDNA4Gadget.app`을 /Applications에 넣으며, `make gadget`은 `src/gadget`에서 이를 빌드한다. macOS 13 이상이 필요하다.

- **측정값**: 메뉴 막대에 카드의 온도를 표시하고, 원하면 전력도 표시한다. 클릭하면 핫스팟 온도, GPU와 메모리 클럭, 부하, 팬, 사용 중인 비디오 메모리가 최근 2분간의 온도 및 전력 그래프와 함께 나타난다.
- **Driver**: 설치된 버전을 최신 릴리스와 나란히 표시하고, 새 릴리스가 나오면 알린다. 드라이버의 설치, 업데이트, 제거를 수행한다. kext는 OpenCore가 부팅한 EFI에 들어가며, 되돌릴 수 있도록 이전 `config.plist`를 보관한다. 테스트 빌드는 요청한 경우에만 제공된다.
- **Tweaks**: 렌더 스케일과 선명도를 지정할 수 있는 Super Resolution(AMD FSR 1), AMD FSR을 통한 MetalFX, Wine에서 실행하는 Windows 게임을 위한 FSR 4, Anti-Lag와 Anti-Lag 2.
- **Fans**: 카드 자체의 팬 곡선 또는 사용자 정의 5점 곡선, 그리고 카드 온도가 낮을 때 팬을 멈출지 여부(0 RPM).
- **다른 GPU 플러그인**: VirtualSMC GPU 플러그인이 있으면 그 SMC 키(`TGDD`, `TG0P`, ...)를 표시한다.
- **언어**: 앱이 macOS의 언어를 따르며, 이 README와 같은 18개 언어를 지원한다.

## 설치

0.6.0부터는 EFI 파티션까지 포함해 설치 프로그램이 모두 처리한다.

1. `Kernel → Add`에서 **Lilu 1.7.1 이상**을 켜고, `csr-active-config`, `SecureBootModel`, BIOS를 [OpenCore 설정](#opencore-설정)에 따라 설정한다. 앞의 두 가지는 설치 프로그램이 경고만 하고 변경하지 않는다. 정상 동작하는 EFI 사본을 USB 메모리에 보관한다.
2. `AMDRadeonRDNA4-<version>.dmg`를 열고 그 안의 패키지를 연다. 서명되어 있지 않으므로 처음에는 macOS가 거부한다. **시스템 설정 → 개인정보 보호 및 보안**으로 가서 **그래도 열기**를 클릭한다. 터미널에서는 `sudo installer -pkg AMDRadeonRDNA4-<version>.pkg -target /`를 실행한다.
3. 설치 프로그램은 OpenCore가 시작된 EFI 파티션을 찾아 마운트하고, kext를 복사해 `config.plist`의 Lilu 뒤에 추가하며, 다른 그래픽 kext를 끄고 `boot-args`, `NVRAM → Delete`, `ResizeAppleGpuBars`를 설정한다. 이전 `config.plist`와 kext는 `EFI/rdna4-backups`에 남는다. 안전하게 할 수 없으면(Lilu가 없거나, vault가 있거나, OpenCore가 두 파티션에 있는 경우) 이유를 알리고 아무것도 변경하지 않는다.
4. 재시동한다.

### 직접 설치하기

1. **Lilu 1.7.1 이상**을 사용한다.
2. `AMDRadeonRDNA4.kext`(릴리스 또는 `Build/AMDRadeonRDNA4-<version>-RELEASE/`에서)를 `EFI/OC/Kexts/`에 복사하고 **Lilu 다음에** `Kernel → Add` 항목을 추가한다.

   | 키 | 값 |
   |-----|-------|
   | `BundlePath` | `AMDRadeonRDNA4.kext` |
   | `ExecutablePath` | `Contents/MacOS/AMDRadeonRDNA4` |
   | `PlistPath` | `Contents/Info.plist` |
   | `Arch` | `x86_64` |
   | `Enabled` | `true` |

   코드 서명, SIP 변경, kext 승인은 필요 없다. OpenCore가 Lilu와 마찬가지로 이를 부트 컬렉션에 주입한다.
3. 다른 GPU kext(WhateverGreen)를 꺼서 다른 무엇도 카드를 차지하지 않게 한다.
4. *(선택)* 카드의 2 MiB 플래시 전체 덤프를 `DeviceProperties`의 GPU PciRoot 경로 아래에 `ATY,bin_image`로 넣는다. 이것이 없으면 드라이버는 VRAM에서 IP discovery를, PCI 확장 ROM에서 VBIOS를 읽는다(ioreg의 `Discovery,Source`가 어느 쪽인지 알려 준다).
5. macOS가 드라이버의 사용자 공간 번들을 로드하도록 **SIP와 AMFI를 완화**한다. kext와 번들은 Apple이 아닌 애드혹(ad hoc) 서명이며, 번들은 `/Library/GPUBundles`(Metal이 서드파티 드라이버를 로드하는 유일한 위치)에 있으므로 두 가지 양보가 필요하다. 비슷한 모든 드라이버(nullmoth의 NVIDIA 드라이버 포함)에 필요한 것과 같다.
   - `csr-active-config`에서 **파일 시스템 보호 끄기**(비트 `0x2`). 이것이 켜져 있으면 WindowServer 같은 Apple 플랫폼 바이너리는 Apple이 아닌 라이브러리를 매핑하지 않으며, 이것이 꺼져 있어야 `amfi_get_out_of_my_way`가 비로소 효력을 가진다. kext에서 우회할 수는 없다(Tahoe 26.6.2에서 철저히 테스트했다). 해킨토시는 이미 kext 서명을 끈 상태(비트 `0x1`)로 동작하므로, 보통 최소 설정은 `csr-active-config = 03000000`이다(nullmoth의 드라이버는 더 느슨한 `0A430000`을 쓴다).
   - 애드혹 서명이 받아들여지도록 **AMFI 완화**, 다음 중 하나:
     - `boot-args`에 `amfi_get_out_of_my_way=0x1`(가장 간단하며, 주 테스트 시스템이 쓰는 방식), 또는
     - Lilu 다음에 `Kernel → Add`에 [`AMFIPass.kext`](https://github.com/dortania/OpenCore-Legacy-Patcher/blob/main/payloads/Kexts/Acidanthera/AMFIPass-v1.4.1-RELEASE.zip). 시스템의 나머지 부분에는 AMFI의 라이브러리 검증을 켜 둔 채로 둔다. kext 빌드가 아는 것보다 새로운 macOS에서는(v1.4.1에서는 Tahoe가 해당) `boot-args`에 `-amfipassbeta`를 추가한다.
6. kext와 **같은 릴리스**의 `AMDRadeonRDNA4-<version>.pkg`에서 **사용자화**의 **Kernel extension**을 선택 해제하고 사용자 공간 드라이버(Metal, OpenGL, Vulkan)를 설치한 다음 재시동한다. 설치되는 항목: [Metal, OpenGL, Vulkan](#metal-opengl-vulkan).

테스트하는 동안에는 정상 동작하는 EFI 사본을 USB 메모리에 보관한다. `rdna4-off=1`은 플러그인을 끄고 `-liluoff`는 모든 Lilu 플러그인을 끈다. 그러면 macOS는 기본 프레임버퍼로 동작한다.

### OpenCore 설정

kext를 비활성화하거나 `rdna4-off=1`을 지정한 상태로 **macOS를 먼저 설치한다**. macOS 설치 프로그램과 복구 모드에는 패키지의 Metal 드라이버가 없다. 그다음 kext를 활성화하고 패키지를 설치한다.

| 설정 | 값 | 이유 |
|---|---|---|
| Lilu | 1.7.1 이상, `Kernel → Add`에서 이 kext보다 앞에 | 오래된 Lilu는 macOS 26에서 스스로 꺼진다 |
| 다른 GPU kext | WhateverGreen, NootRX, 이 드라이버의 이전 사본을 비활성화하고 그 부트 인자를 제거 | 하나의 드라이버만 카드를 차지할 수 있다 |
| `Misc → Security → SecureBootModel` | `Disabled` | Apple Secure Boot는 Apple이 서명하지 않은 kext를 거부한다 |
| `csr-active-config` | `03000000` 또는 더 느슨하게 | 비트 `0x2`가 있어야 WindowServer가 Metal 드라이버를 로드한다 |
| `boot-args` | `amfi_get_out_of_my_way=0x1`(또는 AMFIPass), 예전 `rdna4-*` 옵션은 없이 | 기본값에는 드라이버 옵션이 필요 없다 |
| `NVRAM → Delete → 7C436110-AB2A-4BBB-A880-FE41995C9F82` | `boot-args`와 `csr-active-config`를 나열 | 그렇지 않으면 OpenCore가 저장된 값을 유지하고 `ignored, exists`를 로그에 남긴다 |
| BIOS | Above 4G Decoding 켜기, CSM 끄기 | 카드의 aperture에 필요하다 |
| Resizable BAR | BIOS에서 켜거나 끈다. 켠 경우 `Booter → Quirks → ResizeAppleGpuBars` = macOS 26.5, 26.6와 26.7.3에서는 `-1`(16 GiB 전체), 그 밖에서는 `10`(1 GiB); `0`은 256 MiB | Apple의 PCI 드라이버는 BAR를 1 GiB로 제한한다. kext는 macOS 26.5, 26.6와 26.7.3에서 이 제한을 푼다(`rdna4-rebar=0`이면 그대로 둔다). 그 밖의 버전에서는 `-1`에 Resizable BAR를 켜면 데스크톱이 나오지 않는다. BAR 전체를 쓰면 업로드 버퍼가 VRAM에 놓인다. 256 MiB, 1 GiB, 16 GiB를 테스트했다 |
| USB | 포트 맵(Tahoe에서는 USBToolBox 1.2.0 이상) | 포트 맵이 없으면 키보드와 마우스가 아예 동작하지 않을 수 있다 |
| 시스템 잠자기 | USB로 머신이 깨어나지 않으면: USBWakeFixup과 보드의 GPE에 맞는 `SSDT-USBW` | 일부 보드는 아무도 처리하지 않는 GPE를 통해 USB를 깨운다(주 테스트 시스템에서는 GPE 8) |

`tools/package/efi.sh`(드라이버 번들의 `Contents/Resources`에도 있다)는 설치 프로그램이 실행하는 스크립트다. OpenCore가 시작된 EFI 파티션을 찾아 마운트하고, 이 표의 kext, 부트 인자, `NVRAM → Delete`, `ResizeAppleGpuBars` 부분을 적용하고 백업을 남긴다. `--efi /Volumes/EFI`를 주면 대신 이미 마운트된 EFI를 지정한다. SIP와 Secure Boot는 변경하지 않고 상태만 보고한다. 그래도 USB 사본은 보관하고, 먼저 `--dry-run`으로 시험해 본다.

```bash
sudo sh tools/package/efi.sh install --kext AMDRadeonRDNA4.kext --dry-run
```

변경하지 않고 설정을 검사하려면:

```bash
sudo sh tools/package/efi.sh check
```

마지막 설치 이전의 `config.plist`와 kext로 되돌리려면:

```bash
sudo sh tools/package/efi.sh remove
```

### 0.3.3에서 업데이트

0.4.0에는 부트 인자가 필요 없다. 0.3에서 요구하던 것은 내장되었고, 데스크톱은 이제 Apple의 반가상화 GPU가 아니라 드라이버 자체 가속기(`rdna4-accel=4`)에서 동작한다. `config.plist`의 `boot-args`(`NVRAM → Add → 7C436110-AB2A-4BBB-A880-FE41995C9F82`)에서 **0.3의 드라이버 부트 인자를 제거**하고, 새 값이 사용되도록 해당 GUID의 `NVRAM → Delete`에 `boot-args`를 계속 나열해 둔다(또는 NVRAM을 초기화한다). 특히 다음과 같다.

- `rdna4-pvgpu=1`: 남겨 두면 네이티브 데스크톱 옆에 Apple의 반가상화 GPU도 함께 올라온다.
- `rdna4-compute=7`, `rdna4-gfx=2`, `rdna4-vm=1`, `rdna4-vmshared=…`, `rdna4-pvgpu-disp=…`, `rdna4-pvgpu-delay=…`, `rdna4-pvfast=1`, `rdna4-pvgl=…`, `rdna4-accel=4`, `rdna4-nativews=…`, `rdna4-dmubload=1`, `rdna4-dcninit=1`, `rdna4-head2dp=1`, `rdna4-syssleep=1`: 이제 기본값이다.

의도적으로 기본값을 바꾸는 부트 인자([부트 인자](#부트-인자))와 드라이버의 것이 아닌 부트 인자(`amfi_get_out_of_my_way=0x1`, Lilu의 것)만 남긴다. 그런 다음 같은 릴리스의 kext와 패키지를 설치하고(위의 6단계가 0.3의 구성 요소별 설치 스크립트를 대신한다) 재부팅한다.

0.4.0은 또한 0.3.3에는 없던 Metal 번들을 `/Library/GPUBundles`에 넣으므로, 0.3.3이 SIP와 AMFI 완화 없이 동작했더라도 **위의 5단계처럼 SIP와 AMFI를 완화해야 한다**. 그러지 않으면 부팅이 사용자 공간까지 간 뒤 `disallowing unsupported code signature page shift`와 `unable to create a validated cs_blob object`를 출력하며 반복된다. 이는 드라이버가 충돌한 것이 아니라 WindowServer가 번들을 거부하는 것이다.

### Metal, OpenGL, Vulkan

`AMDRadeonRDNA4-<version>.pkg`(위의 6단계)는 각 릴리스에 함께 제공된다. 직접 빌드하려면 `make PVGPU=1 all metal-helper mesa package`를 실행한다(셰이더 변환기는 처음 빌드할 때 `Build/llvm`에 x86_64용 LLVM을 빌드하므로 시간이 걸린다). 설치 프로그램의 **사용자화** 화면에서 부트 로그와 Vulkan은 제외할 수 있다. 설치되는 항목은 다음과 같다.

| 선택 항목 | 내용 |
|--------|------|
| Kernel extension(kext) | EFI 파티션의 kext와 그 설정; EFI를 직접 처리하려면 선택 해제한다 |
| Metal 드라이버(필수) | 아래의 드라이버 번들; LaunchDaemon `org.rdna4.air2amdgpu`(WindowServer용 셰이더 변환기, 로그 `/var/log/rdna4-air2amdgpu.log`)와 `org.rdna4.iop`(매 부팅마다 CoreDisplay를 설정, 로그 `/var/log/rdna4-iop.log`); `/usr/local/bin/rdna4-run` |
| 부트 로그 | LaunchDaemon `org.rdna4.logd`: 각 부팅의 커널 로그를 `/var/log/rdna4`에 저장 |
| Vulkan (RADV) | Khronos의 Vulkan 로더가 찾는 위치인 `/usr/local/share/vulkan/icd.d`에 RADV의 매니페스트 |

이 패키지는 0.3의 구성 요소별 스크립트가 설치한 것을 대체한다. 제거하려면 다음을 실행한다.
`sudo sh /Library/GPUBundles/AMDRadeonRDNA4MTLDriver.bundle/Contents/Resources/uninstall.sh`(먼저 EFI에서 kext를 끈다).

사용자 공간 드라이버는 하나의 번들 `AMDRadeonRDNA4MTLDriver.bundle`이며, Metal이 서드파티 드라이버를 로드하는 유일한 위치인 `/Library/GPUBundles`에 설치된다.

| `Contents/` 안의 항목 | 내용 |
|----------------|------|
| `MacOS/AMDRadeonRDNA4MTLDriver` | Metal 드라이버; kext가 이를 Metal에 알려 준다(`MetalPluginName`) |
| `Frameworks/AMDRadeonRDNA4.framework` | kext의 런타임 클라이언트인 `librdna4`와 그 헤더, 빌드 대상인 kext ABI |
| `Frameworks/libvulkan_radeon.dylib` | RADV; `Resources/radeon_icd.json`이 Khronos Vulkan 로더용 매니페스트다 |
| `Helpers/` | 셰이더 변환기 `air2amdgpu`, `rdna4-run`, `rdna4-iop`, `rdna4-logd`, `rdna4-fan-apply` |
| `PlugIns/RDNA4VideoDecoders.bundle` | VideoToolbox가 로드하는 비디오 디코더 |

모든 것이 번들 안에 있다. WindowServer의 샌드박스는 `/Library/Frameworks`의 라이브러리를 매핑하지 못하게 한다. Metal은 SIP의 파일 시스템 보호가 꺼져 있을 때(`csr-active-config` 비트 1)만 `/Library/GPUBundles`에서 번들을 로드한다. kext와 번들은 같은 릴리스의 것이어야 한다(0.4.0에서 번들 이름이 `AMDRadeonRDNA4Metal.bundle`에서 바뀌었다).

개발할 때는 `sudo src/gpubundle/install.sh <bundle>`로 드라이버 번들만 빌드 결과물로 교체할 수 있다.

부트 인자는 필요 없다. 드라이버의 기본값(`src/kext/common/trial.cpp`)은 가속 데스크톱, 즉 드라이버 자체 가속기 위의 WindowServer와 Metal이다. 대신 카드에서 Apple의 반가상화 GPU(0.4.0 이전의 데스크톱)를 쓰려면 `rdna4-accel=0 rdna4-pvgpu=1`을 지정한다.

## 부트 인자

모두 앞에 대시를 붙이지 않는다(`name=1`). 위의 기능은 기본으로 켜져 있으며, 아래 인자들은 이를 끄거나 바꾼다(`=0`은 어떤 기본값이든 끈다).

| 부트 인자 | 효과 |
|----------|--------|
| `rdna4-off=1` | 플러그인이 아무것도 후킹하지 않고 아무것도 시작하지 않으며 로그조차 남기지 않는다. macOS는 기본 프레임버퍼로 동작한다. |
| `rdna4-modeset=0` | 부트 모드만 사용하며 모드 전환을 하지 않는다. |
| `rdna4-head2=0` | 부트 디스플레이 외의 디스플레이를 쓰지 않는다. |
| `rdna4-heads=<n>` | 부트 디스플레이 외에 몇 대의 디스플레이를 쓸지(1-3; 기본값은 커넥터당 하나). |
| `rdna4-head2dp=0` | 부트 디스플레이 외에 DisplayPort 디스플레이를 쓰지 않는다(부팅 후 연결한 디스플레이에는 가속 디스플레이가 제공되지 않는다). |
| `rdna4-hotplug=0` | 두 번째 디스플레이의 핫플러그를 쓰지 않는다(`1`: 그 핀만 로그에 기록). |
| `rdna4-syssleep=0` | macOS가 시스템 잠자기를 거부한다(지원되지 않는 카드에서처럼). |
| `rdna4-vrr=0` | 가변 주사율(FreeSync)을 쓰지 않으며, 그에 따라 HDR도 쓰지 않는다(macOS는 VRR이 제공하는 타이밍 범위를 필요로 한다). |
| `rdna4-hdr=0` | HDR 모드를 쓰지 않는다. |
| `rdna4-audio=0` | DisplayPort 오디오를 쓰지 않는다(카드의 오디오 기능은 macOS에 맡긴다). |
| `rdna4-gfxoff=0` | 유휴 시 그래픽 블록의 전원을 끄지 않는다(GFXOFF, 화면이 정지해 있는 동안 약 3 W 절감). |
| `rdna4-hdcp=0` | HDCP를 쓰지 않는다. DisplayPort 모니터와의 링크는 암호화되지 않는다. |
| `rdna4-nosleep=1` | 디스플레이 잠자기가 아무것도 하지 않는다(화면이 켜진 채로 있다). |
| `rdna4-rot180=1` | 거꾸로 장착된 패널을 위해 부트 디스플레이의 스캔아웃을 180도 돌려 읽고(HUBP `DCSURF_SURFACE_CONFIG.ROTATION_ANGLE`) 하드웨어 커서도 함께 뒤집는다(기본값은 꺼짐; `sysctl debug.rdna4_rot180=0/1`로 실행 중에 전환). |
| `rdna4-noedid=1` | EDID를 읽지 않는다(DDC에서 오동작하는 모니터용). |
| `rdna4-boot4k=0` | 패시브 DP++ 어댑터 뒤의 HDMI 부트 디스플레이를 펌웨어가 켠 상태 그대로 둔다. |
| `rdna4-accelbare=<0,1>` | 모니터가 없는 드라이버 프레임버퍼를 WindowServer에 보여 줄지(`0`, Tahoe 이전의 기본값: 나중에 연결한 모니터가 나타난다) 아닌지(`1`, Tahoe의 기본값). |
| `rdna4-hpdmask=<bits>` | low로 간주할 핫플러그 핀(비트 0이 HPD1), `sysctl debug.rdna4_hpdmask`로도 가능: 케이블을 건드리지 않고 모니터를 뽑았다 꽂은 것처럼 만들어 핫플러그를 테스트한다. |
| `rdna4-dpdual-khz=<kHz>` | 패시브 DP++ 어댑터가 전달한다고 간주할 TMDS 클럭. |
| `rdna4-accel=0` | WindowServer를 드라이버 자체 가속기에서 실행하지 않는다(기본값 4; 가속기가 살아남지 못한 부팅 다음의 부팅에서는 이를 제외한다). |
| `rdna4-earlypresent=0` | 이전처럼 WindowServer의 커밋이 드로우가 링에 올라갈 때까지 기다린다(기본값: 대신 프레젠트가 기다리므로, 그동안 다음 디스플레이의 프레임을 그릴 수 있다). |
| `rdna4-headvbl=0` 또는 `=1` | 드라이버 자체 가속기에서 디스플레이의 수직 블랭크로부터 받는 VBL 인터럽트를 끄거나 켠다(켜면 디스플레이 링크가 기준으로 삼는 IOFramebuffer의 VBL 시간이 디스플레이를 따라간다). Tahoe 이전에는 기본으로 켜져 있고, Tahoe에서는 꺼져 있다. |
| `rdna4-accelgl=0` | 드라이버 자체 가속기에서 OpenGL을 소프트웨어로 처리한다(기본값 1: 드라이버의 Metal 장치 위에서 Apple의 GL-on-Metal 렌더러; `sysctl debug.rdna4_accelgl`은 이후에 시작하는 앱에 대해 전환한다). |
| `rdna4-webkitgpu=0` | Safari의 샌드박스된 GPU 프로세스를 시스템 정책에 맡긴다(기본값은 켜짐: 드라이버 번들을 로드하도록 허용되어 WebGL이 카드에서 실행된다). |
| `rdna4-mes=0` | 모든 앱의 그래픽 작업을 앱별 MES 큐가 아니라 하나의 그래픽 링에 둔다(기본값 6; `rdna4-mesdepth=<n>`: WindowServer의 큐가 담는 명령 버퍼 수, 기본값 1, 0 = 제한 없음; `rdna4-n48ndepth=<n>`: 그래픽 링이 한 번에 담는 Vulkan(RADV) 앱의 제출 수, 기본값 1, 0 = 제한 없음). |
| `rdna4-appheld=0` | 앱의 창 프레임(CAMetalLayer 드로어블)을 VRAM이 아닌 호스트 메모리에 그린다(그러면 WindowServer가 버스를 통해 읽는다). `rdna4-nativeheld=0`도 같은 효과가 있다. kext가 이 두 값을 Metal 드라이버에 알려 주므로, 부트 인자를 읽을 수 없는 샌드박스 앱도 이를 따른다. |
| `rdna4-vcn=0`, `rdna4-gva=0` | 하드웨어 비디오를 쓰지 않는다(Vulkan Video용 비디오 엔진과 JPEG 디코더, 기본값은 켜짐); macOS 자체 비디오(VideoToolbox)를 소프트웨어로 처리한다(기본값: 카드에서). |
| `rdna4-presentasync=1` | 프레젠트의 복사와 스케일링을 그래픽 링이 아닌 카드의 두 번째 DMA 엔진과 컴퓨트 큐에서 수행한다(`sysctl debug.rdna4_presentasync`로 실행 중에 전환). |
| `rdna4-gfxcap=<MHz>` | 최고 그래픽 클럭(`0`: 카드 자체의 값; 유지되는 설정으로도 쓸 수 있다, *전원* 참고). |
| `rdna4-compute=<0-7>` | 컴퓨트 초기화 단계(기본값 7, 런타임 포함; 3: 전원 관리 펌웨어와 디스플레이 클럭만; `0`은 끔). |
| `rdna4-gfx=0`, `rdna4-vm=0` | 그래픽 링을 쓰지 않는다; 클라이언트별 주소 공간을 쓰지 않는다(둘 다 Metal에 필요하다). |
| `rdna4-pvgpu=1` | 카드 위의 반가상화 GPU(`make PVGPU=1` 빌드): Metal, OpenGL, MoltenVK를 통한 Vulkan(`rdna4-accel=0`과 함께). |
| `rdna4-pvgpu-disp=<0-7>` | 어느 디스플레이를 반가상화 GPU가 맡을지(기본값 7: 전부; WindowServer가 카드에서 합성한다). |
| `rdna4-pvgpu-delay=<s>` | 플러그인이 시작되고 이 초만큼 지난 뒤 반가상화 GPU를 공개한다(기본값 5). |
| `rdna4-pvcursor=0` | 하드웨어 커서를 쓰지 않는다(WindowServer가 각 프레임에 포인터를 그린다). |
| `rdna4-pvgl=1` | 반가상화 GPU의 장치에서 OpenGL을 실행한다(기본값은 꺼짐: 네이티브 데스크톱에서 OpenGL은 드라이버 자체 가속기에서 실행된다, `rdna4-accelgl`). |
| `rdna4-pvmac2=1` | 반가상화 장치가 Mac GPU family 2를 보고한다: Safari의 WebGL(Chrome의 WebGL은 아직 실행되지 않는다). |
| `rdna4-pvscaled=0` | 모니터보다 큰 스케일 모드를 쓰지 않는다. |
| `rdna4-pvfast=0` | 각 크기를 가장 빠른 주사율이 아니라 60 Hz에 가장 가까운 주사율로 쓴다. |
| `rdna4-linkup=1` | 모드에 필요할 때 부팅 디스플레이의 DisplayPort 링크를 모니터의 최대(HBR3)까지 트레이닝한다(200 Hz와 240 Hz의 2560x1440용); `2`: 펌웨어가 저하된 상태로 남긴 링크도 시작할 때 트레이닝한다(기본값: 꺼짐). |
| `rdna4-qhd2=<1-3>` | 두 번째 2560x1440 DisplayPort 모니터를 60 Hz보다 높게 사용한다: 1은 144 Hz까지, 2는 165 Hz까지, 3은 링크가 감당하는 만큼(기본값: 꺼짐). |
| `rdna4-dmubload=0`, `rdna4-dcninit=0`, `rdna4-coldboot=1` | kext 자체가 아닌 펌웨어의 디스플레이 펌웨어를 쓴다; 디스플레이 엔진을 처음부터 시작하지 않고 펌웨어가 남긴 상태 그대로 쓴다; 리셋된 카드에서 실제 콜드 스타트를 한다. |
| `rdna4-dispclk=<MHz>`, `rdna4-dcfclk=<MHz>`, `rdna4-uclk=<MHz>`, `rdna4-fclk=<MHz>` | 전원 관리 펌웨어에 요청하는 클럭 최솟값(`rdna4-dispclk=0`: 클럭을 건드리지 않으며 4K는 쓸 수 없다). |
| `rdna4-vmshared=<0-2>`, `rdna4-hang=0` | 컴퓨트 작업이 실행되는 위치(2, 기본값: 풀에서 할당한 주소 공간, 앱마다 하나; 1: 공유 커널 큐 2개와 주소 공간 8개); 멈춘 작업으로부터의 복구를 끈다. |
| `rdna4-trap=0` | 셰이더 트랩 핸들러 없음: 자기 것이 아닌 메모리를 읽거나 쓰는 셰이더, 또는 끝나지 않는 셰이더가 재시동할 때까지 그래픽 링을 멈춘다. |
| `rdna4-client-policy=root` | 컴퓨트 런타임의 클라이언트를 root로만 제한한다. 기본적으로는 로그인한 사용자와 WindowServer(네이티브 Metal 장치의 앱)도 허용하되, 자체 GPU 주소 공간(`rdna4-vm=1`)에서만, 디스플레이, 센서, 전원 호출 없이 허용한다. |
| `rdna4-nativews=0`, `rdna4-nativeheld=0` | 반가상화 GPU 사용 시: WindowServer에 Apple의 Metal 플러그인을 쓴다(기본값 3: 드라이버 자체의 것); WindowServer의 대상을 VRAM에 두지 않는다. |
| `rdna4-cursor=1` | 반가상화 GPU 없이 하드웨어 커서를 쓴다(Apple의 프레임버퍼 드라이버를 통해). |
| `rdna4-trace=1` | Apple의 프레임버퍼 드라이버가 이 드라이버에 보내는 모든 요청을 로그에 기록한다. |
| `rdna4-gputimeline=1` | 각 그래픽 및 Vulkan 제출이 언제 실행되었는지 기록한다(`sysctl debug.rdna4_gputimeline`으로도 가능; `tools/rig/gpu-timeline.py`가 이를 읽는다). |
| `rdna4-pcidiag=1` | 드라이버가 붙는 시점 전후로 카드의 PCI 상태를 로그에 기록한다. |
| `-rdna4dbg` | 플러그인에 대한 Lilu의 디버그 로깅(Lilu DEBUG 빌드). |

진단 및 실험용 인자(`rdna4-modedump`, `rdna4-dmubping`, `rdna4-dmubhist`, `rdna4-dmubver`, `rdna4-smuping`, `rdna4-ihdump`, `rdna4-ih`, `rdna4-pspdump`, `rdna4-dptrain`, `rdna4-wakediff`, `rdna4-clocks`, `rdna4-coldprobe`, `rdna4-lutbypass`, `rdna4-8bpc`, `rdna4-keepbpc`, `rdna4-pm`, `rdna4-sleeptest`, `rdna4-gfx*`, `rdna4-vm-*`, `rdna4-cursor*`, `rdna4-pvgpu-class`, `rdna4-pvgpu-match`, `rdna4-accelcensus`, `rdna4-dscboot`, `rdna4-flip`, `rdna4-vbl`, `rdna4-faultpage`, `rdna4-sleepkeep`, `rdna4-sleepabort`, `rdna4-steptrace`, `rdna4-ndrvdelay`, `rdna4-kextpoll`, `rdna4-jpegprobe`, `rdna4-vpanub`, `rdna4-vrambench`, `rdna4-vrrprobe`, `rdna4-nativeapps`, ...)는 `src/`에서 사용되는 위치와 `docs/`([docs/index.md](../../docs/index.md))에 설명되어 있다.

## 작동 방식

macOS 드라이버가 없는 카드에서는 macOS가 Apple의 범용 `IONDRVFramebuffer`와 그 부트 NDRV로 펌웨어의 프레임버퍼를 구동한다. 이 NDRV는 한 가지 모드만 알고 모니터에 대해서는 아무것도 모른다. 이 드라이버가 NDRV에 보내는 모든 요청은 `IONDRVFramebuffer::doDriverIO`를 거친다.

1. **후킹**(`src/kext/common/plugin.cpp`): Lilu가 `doDriverIO`를 가로채 Navi 48 카드의 프레임버퍼는 kext가 응답하고, 나머지는 모두 Apple의 코드가 응답한다. (독립형 `IOFramebuffer` kext는 로드될 수 없다. 그 프레임워크는 시스템 커널 컬렉션에 있는데 OpenCore는 부트 컬렉션에 주입하며, Tahoe는 애드혹 서명된 kext에 `/Library/Extensions`를 막아 두었기 때문이다.)
2. **장치**(`src/kext/display/device.cpp`): BAR5 레지스터, VBIOS, IP discovery, 펌웨어가 켠 파이프, 모니터의 EDID, 모드 테이블.
3. **응답**(`src/kext/display/ndrv.cpp`): 모드, 타이밍, 연결 상태, EDID, 디스플레이 전원은 kext의 상태로부터 응답한다. Apple의 코드는 IOFramebuffer 쪽(모드 캐싱, 콘솔, 전원 관리)을 유지한다.
4. **디스플레이**: 모드 전환, 추가 파이프, 링크 트레이닝, 잠자기는 디스플레이 엔진으로 가며, 대부분 `amdgpu`가 하는 방식대로 디스플레이 마이크로컨트롤러(DMUB) 명령을 통해 처리된다(`src/kext/display/modeset.cpp`, `src/kext/display/pipe2/pipe2.cpp`, `src/kext/io/dp/dptrain.cpp`).
5. **컴퓨트**(`src/kext/compute/compute.cpp`, `src/kext/compute/runtime.cpp`): PSP가 펌웨어를 로드한 뒤, SMU, 그래픽 및 컴퓨트 엔진, 복사 엔진, GPU 페이지 테이블이 차례로 올라온다.
6. **Metal**(`make PVGPU=1`): 기본적으로 kext는 자체 가속기를 공개하고(`src/kext/accel/rdna4accel.cpp`, `src/kext/accel/ioaccel_thunks.S`) Metal 드라이버 번들을 Metal에 알려 준다. WindowServer와 앱은 그 위에서 실행되며, 명령 스트림은 kext의 런타임(`src/kext/compute/n48nkext.cpp`)을 통해 제출되고 셰이더는 `air2amdgpu`가 AIR에서 변환한다. `rdna4-accel=0 rdna4-pvgpu=1`로 지정하면 kext는 대신 Apple의 `AppleParavirtGPU`의 호스트 역할을 하여(`src/kext/pvgpu/pvgpu.cpp`) 그 명령 스트림을 카드에서 실행한다. 어느 쪽이든 디스플레이는 카드의 디스플레이 엔진이 스캔아웃한다(`src/kext/pvgpu/pvscanout.hpp`).

각 계층이 알아낸 정보는 레지스트리(`AtomBIOS,*`, `Discovery,*`, `Pipe,*`, `Modes,Count`, `VRAM,TotalMB`, ...)에 공개되며, `ioreg`로 볼 수 있다.

## 컴퓨트 런타임

`rdna4-compute=7`이면 kext가 `RDNA4ComputeService`를 공개하며, root로 실행된 프로그램은 clang이 빌드한 그대로의 gfx1201 커널(`clang -target amdgcn-amd-amdhsa -mcpu=gfx1201` 후 `ld.lld -shared`)을 실행할 수 있다.

```sh
sudo rdna4-run info                   # stage, heap, the client's address space
sudo rdna4-run selftest               # kernels with LDS and barriers, every result checked
sudo rdna4-run bench                  # transfers, VRAM bandwidth, SGEMM and WMMA against the CPU
sudo rdna4-run sensors                # temperature, power, clocks
sudo rdna4-run load k.hsaco my_kernel # load a code object, describe a kernel
```

C에서는 `src/gpubundle/include/librdna4.h`를 쓴다.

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

커널은 kernarg와 워크 그룹당 최대 64 KiB의 LDS, 레인당 최대 16 KiB의 스크래치 메모리를 받는다. 디스패치 포인터나 큐 포인터를 요구하는 커널은 로드 시점에 거부되며, 그 이유는 커널 로그에 남는다.

## 빌드

서브모듈과 함께 클론한다(`git clone --recursive` 또는 `git submodule update --init`; 서브모듈은 `lib/`에 있다).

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

결과물은 `Build/AMDRadeonRDNA4-<version>-<RELEASE|DEBUG>/`에 생성된다(kext, 드라이버 번들, 프로그램이 든 `bin/`). `make product-dir`는 그 디렉터리를 출력한다. `Makefile`은 macOS에 포함된 GNU make 3.81과 BSD make 모두에서 동작하며, `AMDRadeonRDNA4.xcodeproj`는 그 프런트엔드다.

Xcode가 없어도 Command Line Tools만 있으면 `make metal-driver`와 `make package GADGET=0`을 실행할 수 있다. 이때는 macOS가 앱용으로 갖추고 있는 컴파일러가 번들의 Metal 라이브러리를 만든다(`tools/metal/metalc.m`). 이렇게 만든 라이브러리에는 그것을 만든 macOS나 그 이후 버전이 필요하다. 다른 사람이 설치할 것은 Xcode로 빌드한다.

**Linux / WSL**에서는 macOS SDK로 만든 [osxcross](https://github.com/tpoechtrager/osxcross) 툴체인(kext 번들에는 Apple의 ld64가 필요하다)으로 `tools/build/build-osxcross.sh`를 실행한다. `make test`에는 clang만 있으면 된다.

## VM에서 테스트

`VMTEST=1` 빌드는 QEMU의 `vmware-svga`도 자기 장치로 받아들인다(레지스터 작업 없음, 고정 EDID, 모드 전환 시 VM 디스플레이 크기 변경). [OSX-KVM](https://github.com/kholia/OSX-KVM) 게스트용이다.

```sh
tools/build/build-osxcross.sh VMTEST=1
tools/vm/vm-opencore.sh --kext "$(make -s product-dir VMTEST=1)"/AMDRadeonRDNA4.kext --lilu ~/kexts/Lilu.kext
```

`emu/`에는 RX 9070 XT의 QEMU 모델(PCI ID, BAR, GOP가 남기는 레지스터 상태, kext가 폴링하는 대상을 위한 실시간 엔진, 옵션 ROM 안의 GOP 드라이버)이 있어서, 실제 카드용 빌드가 VM에서 자체 코드 경로를 그대로 실행한다. `tools/vm/emu-build.sh`를 실행한 뒤 `tools/vm/emu-boot.sh`를 실행한다. QEMU 장치는 GPL-2.0-or-later, GOP 드라이버는 BSD-2-Clause-Patent이며, 저장소의 나머지는 BSD-3-Clause다.

## 문서

각 디렉터리와 소스 파일의 설명: [docs/index.md](../../docs/index.md). 반가상화 GPU의 설계 노트와 측정 결과는 `docs/m0-pvgpu.md`와 `docs/m1-stream.md`에, 네이티브 Metal 드라이버의 것은 `docs/native-metal-spike.md`에 있다.

## 성능

2026-12-27에 0.6.0으로, Resizable BAR를 켠 RX 9070 XT, Ryzen 7 9700X, macOS Tahoe 26.6.2에서 측정했다. 각 수치는 세 번 실행한 결과의 중앙값이다.

**이 프로젝트의 테스트에서는 Apple M5 Mac을 기준으로 삼는다**(8코어 GPU, 16 GB, macOS 26.5.2). `test/`의 Metal 테스트를 이 Mac에서도 실행하고, 카드의 결과를 Apple 자체 드라이버의 결과와 대조한다. 표에는 비교를 위해 그 속도도 함께 실었다. 하나는 데스크톱 그래픽 카드이고 다른 하나는 프로세서에 내장된 GPU이므로, 두 드라이버가 아니라 두 기기를 비교한 것이다.

| 테스트 | RX 9070 XT | Apple M5 |
|---|---|---|
| FP32 곱셈-덧셈 | 40 TFLOPS | 3.0 TFLOPS |
| 4 MiB 버퍼를 읽고 쓰는 커널 | 3230 GB/s | 299 GB/s |
| 256 MiB 버퍼를 읽고 쓰는 커널 | 575 GB/s | 130 GB/s |
| 4 MiB 버퍼 복사 | 2220 GB/s | 300 GB/s |
| 256 MiB 버퍼 복사 | 574 GB/s | 133 GB/s |
| 드로 콜 1000회 | 1.11 ms | 0.25 ms |
| 드로 콜 10000회 | 11.2 ms | 0.77 ms |
| 삼각형 131072개의 가속 구조 생성 | 23 ms | 3.9 ms |
| 삼각형 131072개로 된 언덕을 향한 광선, 카메라에서 | 6700 백만 개/s | 3950 백만 개/s |
| 삼각형 131072개로 된 언덕을 향한 광선, 무작위 방향 | 2080 백만 개/s | 2650 백만 개/s |
| 흩어진 삼각형 131072개를 향한 광선, 카메라에서 | 878 백만 개/s | 1570 백만 개/s |
| 흩어진 삼각형 131072개를 향한 광선, 무작위 방향 | 514 백만 개/s | 340 백만 개/s |
| 메시 사본 2000개를 향한 광선, 카메라에서 | 1530 백만 개/s | 1960 백만 개/s |
| 메시 사본 2000개를 향한 광선, 무작위 방향 | 721 백만 개/s | 1040 백만 개/s |

전송 속도는 읽은 바이트와 쓴 바이트를 모두 센 값이다. 드로 콜, 가속 구조 생성, 그리고 광선 테스트 여섯 개 중 네 개에서는 M5가 앞선다.

| 카드에서 실행한 게임 | 결과 |
|---|---|
| vkQuake (MoltenVK), `timedemo demo1`, 1920x1080 | 139.5 fps |
| vkQuake2, `timedemo` `demo1.dm2`, 5120x2880 | 247 fps |
| OpenMW RTX, Vulkan 패스 트레이싱, 1920x1080, 계산은 1280x720 | 118.0 fps |

| MLX: 행렬 곱 | RX 9070 XT | Apple M5 |
|---|---|---|
| 1024x1024, FP32 | 14.1 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP32 | 25.4 TFLOPS | 2.8 TFLOPS |
| 4096x4096, FP32 | 28.0 TFLOPS | 2.8 TFLOPS |
| 1024x1024, FP16 | 29.7 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP16 | 84.9 TFLOPS | 2.9 TFLOPS |
| 4096x4096, FP16 | 124.1 TFLOPS | 3.1 TFLOPS |

카드에서는 MLX 0.34.0을 실행했다. M5에서는 Homebrew가 빌드한 MLX 0.32.1을 실행했는데, 여기에는 M5의 신경망 가속기용 커널이 없다. 그 커널이 있는 빌드는 측정하지 않았다. 행렬 하나 또는 둘 다 전치된 경우 FP32는 카드에서 14~31 TFLOPS로 실행된다.

사용한 프로그램은 `test/metal-bench.m`, `test/ray-bench.m`, `test/mlx-matmul.cpp`이다.

## 알려진 문제

### 모니터와 모드

- Tahoe에서는 부팅할 때 연결되어 있지 않던 디스플레이를 나중에 꽂아도 켜지지 않는다. 연결한 상태로 재부팅해야 한다. (`rdna4-accelbare=0`은 Tahoe 이전처럼 사용하지 않는 포트를 WindowServer에 보여 준다. Tahoe 이전에는 이렇게 하면 동작하지만, Tahoe에서는 시도해 보지 않았다.)
- DSC를 쓰지 않는 빠른 DisplayPort 모드는 카드의 첫 번째 DisplayPort 커넥터에 연결된 부트 디스플레이에 대해서만 3840x2160까지 계산된다. 다른 커넥터나 더 넓은 모드에서는 kext 자체 표에 타이밍이 없으면 디스플레이가 더 느린 모드에 머문다. 모니터 이름과 로그의 `modes:` 줄을 담은 issue를 올리면 추가된다.
- Display Stream Compression(DSC, 120, 144, 240 Hz의 3840x2160 같은 모드용)은 카드의 첫 번째 DisplayPort 커넥터에 연결된 DisplayPort 부트 디스플레이에서, OpenCore 콘솔이 그 모드와 같은 크기일 때만 동작한다. 연결된 디스플레이가 그것 하나뿐이면 더 작은 콘솔로도 된다. 두 번째 디스플레이가 함께 있으면 240 Hz의 4K가 나타나지 않을 수 있다. DSC는 두 번째 디스플레이에서는 동작하지 않는다.
- OpenCore 콘솔보다 큰 모드는 DisplayPort 부트 디스플레이 하나만 연결되어 있을 때만 그 디스플레이에서 동작한다. HDMI 부트 디스플레이는 패시브 DP++ 어댑터 뒤의 4K 모니터를 제외하면 콘솔 크기로 유지된다. OpenCore의 `Resolution`을 `Max`로 설정하면 두 문제를 모두 피할 수 있다.
- DisplayPort MST(데이지 체인 모니터, MST 허브와 독)를 지원하지 않는다.
- HDMI 2.1(FRL)을 지원하지 않는다. HDMI는 600 MHz, 즉 60 Hz의 3840x2160까지다.
- HDR은 EDID가 HDR10을 지원하는 DisplayPort 부트 디스플레이에서만 동작하며, 마스터링 데이터는 모니터에 맡긴다.
- HDMI 오디오를 지원하지 않는다.

### 그래픽, 컴퓨트, 비디오

- 셰이더가 인코딩한 명령을 실행하면 실행마다 한 번 CPU가 카드를 기다린다. 테셀레이션을 쓰는 드로우에서도 카드가 그 계수를 아직 쓰는 동안에는 기다린다.
- 반가상화 모드(`rdna4-accel=0 rdna4-pvgpu=1`)에서는 레이 트레이싱, Metal 힙, 인자 버퍼, 간접 명령 버퍼가 없고 단계당 텍스처가 최대 16개이므로 Chrome의 WebGL이 실행되지 않는다. 네이티브 드라이버(기본값)에는 이 모든 것이 있다.
- 카드에서의 OpenGL은 Tahoe 26.6.2의 렌더러가 필요하다. 다른 Tahoe 버전에서는 OpenGL이 소프트웨어로 동작한다.
- 이미 실행 중인 프레임은 중단시킬 수 없다. 카드는 작업과 작업 사이에서만 앱들의 그래픽 작업을 전환하므로, 무거운 게임은 데스크톱을 버벅이게 할 수 있다. 끝나지 않는 드로우는 약 2초 동안 카드를 차지한 뒤 종료되고 해당 앱에 알려진다.
- Chromium과 Electron 창에 이전 화면의 64픽셀 블록이 가끔 나타난다(issue #114).
- 브라우저의 비디오에서 프레임이 누락될 수 있으며, 디스플레이가 하나일 때 확인되었다(issue #112). 보고자에게는 `rdna4-headvbl=1`이 도움이 되었다.
- 키 프레임 사이에서 크기가 바뀌는 VP9나 AV1 스트림(참조 스케일링)은 디코딩되지 않으며, AV1 super-resolution도 마찬가지다. 키 프레임에서의 크기 변경은 따라간다.
- HDCP: 보호된 콘텐츠(Apple TV 앱의 구매 및 대여 콘텐츠, Safari의 DRM 스트림)는 재생되지 않는다. DisplayPort 모니터와의 링크는 모니터가 지원하면 HDCP 2.2 또는 1.4로 암호화된다(`rdna4-hdcp=0`으로 끈다, [docs/hdcp-plan.md](../hdcp-plan.md)). HDMI에는 HDCP가 없다. 어차피 FairPlay가 드라이버 자체의 비디오 디코딩을 받아들일 가능성은 낮다(issue #109).

### 머신과 카드

- 카드가 펌웨어의 주 디스플레이여야 한다. 다른 GPU(예: Intel iGPU)가 주 디스플레이이면 드라이버의 컴퓨트와 Metal이 시작되지 않는다.
- 다음 경우에는 메모리 클럭이 최고 단계에 머물러 유휴 전력이 늘어난다: 부트 디스플레이가 아닌 디스플레이가 4K로 동작할 때, 부트 디스플레이의 모드가 600 MHz를 넘을 때(144 Hz의 4K), 수직 블랭크가 600 us보다 짧은 모드일 때(대부분의 높은 주사율, 그리고 축소 블랭킹을 쓰는 많은 60 Hz 모드). 디스플레이가 잠자는 동안에는 풀린다.
- Navi 44 카드(RX 9060 XT, RX 9060)는 사용자 머신에서만 실행되었다. 그중 하나에서는 WindowServer가 디스플레이를 설정하는 도중에 멈춘다(issue #42).
- Sequoia 15.8.3의 RX 9070 GRE에서는 Weather.app이 열리자마자 종료된다(issue #108).
- VM에 패스스루한 경우(Proxmox, VFIO), macOS가 종료되거나 재부팅된 뒤 VM이 다시 시작되면 카드 때문에 호스트가 멈출 수 있다(issue #130).
- 한 RX 9070 XT(Tahoe 26.7.5)에서는 Resizable BAR를 켜면 Metal이 시작되지 않고, 끄면 4K 디스플레이가 깜박인다. 원인은 아직 알 수 없다(issue #201).

## 라이선스

AMDRadeonRDNA4는 [BSD 3-Clause License](../../LICENSE)로 배포된다. Copyright (c) 2026 Sunneva N. Mariu. 릴리스에는 AMD의 펌웨어를 비롯해 각자의 라이선스를 따르는 구성 요소도 들어 있으며, [docs/licenses.md](../licenses.md)에 그 목록이 있다. `emu/`의 QEMU 장치는 GPL-2.0-or-later, 그 GOP 드라이버는 BSD-2-Clause-Patent이며, 둘 다 릴리스에는 들어 있지 않다.
