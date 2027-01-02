<div align="center">

[English](../../README.md) | [Français](README.fr.md) | [Español](README.es.md) | [Português](README.pt-BR.md) | [Deutsch](README.de.md) | [Dansk](README.da.md) | [Svenska](README.sv.md) | [Íslenska](README.is.md) | [Polski](README.pl.md) | [Türkçe](README.tr.md) | [العربية](README.ar.md) | [فارسی](README.fa.md) | [हिन्दी](README.hi.md) | [Русский](README.ru.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [조선말](README.ko-KP.md)

# AMDRadeonRDNA4

macOS 向けネイティブ RDNA 4 ディスプレイ／グラフィックスドライバー

対応カード：

Radeon RX 9060 | Radeon RX 9060 XT | Radeon RX 9070 | Radeon RX 9070 XT | Radeon RX 9070 GRE | Radeon AI PRO R9700

[![CI](https://img.shields.io/github/actions/workflow/status/RX4Darwin/AMDRadeonRDNA4/ci.yml?branch=next&label=CI)](https://github.com/RX4Darwin/AMDRadeonRDNA4/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/RX4Darwin/AMDRadeonRDNA4?color=yellow)](../../LICENSE)
[![Arch](https://img.shields.io/badge/arch-x86__64-blue)](#対応カード)
[![GPU](https://img.shields.io/badge/GPU-AMD%20Radeon%20RDNA4-red?logo=amd&logoColor=white)](#対応カード)
[![OS](https://img.shields.io/badge/OS-macOS-grey?logo=apple&logoColor=white)](#macos-バージョン)
[![Issues](https://img.shields.io/github/issues/RX4Darwin/AMDRadeonRDNA4?color=yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/issues)
[![PRs](https://img.shields.io/badge/PRs-welcome-yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/pulls)
[![Release](https://img.shields.io/github/v/release/RX4Darwin/AMDRadeonRDNA4?color=orange)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases/latest)
[![Contributors](https://img.shields.io/github/contributors/RX4Darwin/AMDRadeonRDNA4?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/graphs/contributors)
[![Downloads](https://img.shields.io/github/downloads/RX4Darwin/AMDRadeonRDNA4/total?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases)
[![Stars](https://img.shields.io/github/stars/RX4Darwin/AMDRadeonRDNA4?style=flat)](https://github.com/RX4Darwin/AMDRadeonRDNA4/stargazers)

![このMacについて：macOS Tahoe 26.6.2 上の AMD Radeon RX 9070 XT 16 GB](../images/about-this-mac.webp)

</div>

> これは翻訳版です。内容に相違がある場合は、英語版の [README](../../README.md) が正となります。

x86_64 Hackintosh 上で AMD Radeon **RDNA 4** グラフィックスカード（Navi 48：RX 9070 XT、RX 9070、RX 9070 GRE、Radeon AI PRO R9700。Navi 44：RX 9060 XT、RX 9060）を動かす macOS ドライバーです。OpenCore によって注入される **Lilu プラグイン**として実装され、MacKernelSDK を使ってビルドします。Apple Silicon や Linux/WSL からのクロスコンパイルにも対応しています。

macOS には RDNA 3 や RDNA 4 のドライバーがありません。Apple の AMD サポートは RDNA 2 までで、RDNA 2 のドライバーを Navi 48 に偽装して流用することもできません（コマンドストリームのアーキテクチャがまったく異なるため）。AMDRadeonRDNA4 はカードを自前で制御します。

- **ディスプレイ**：DisplayPort と HDMI で最大 4 台。モニターのモード、モード切り替え、ホットプラグ、ディスプレイスリープ、システムスリープに対応します。ディスプレイコントローラー（DCN 4.01）は、`amdgpu` の display core に倣って kext がプログラムします。
- **Metal、OpenGL、Vulkan**（デスクトップとアプリ向け）：ドライバーはカード専用の Metal ドライバーを内蔵し、独自のアクセラレーター上で動作します。これにより WindowServer はカード上で合成を行い、Metal・OpenGL・Vulkan（MoltenVK 経由）のアプリもカード上で描画します。これがデフォルトで、仮想 GPU は使いません（`make PVGPU=1` でビルド）。macOS の準仮想化 GPU ドライバーも代替手段として残してあります（`rdna4-accel=0 rdna4-pvgpu=1`）。
- **コンピュート**：GFX12 コマンドプロセッサー、そのリング、メモリ管理、gfx1201 カーネル用のコンピュートランタイムを、すべてゼロから実装しています。

各バージョンの変更点は [CHANGELOG.md](../../CHANGELOG.md) に、ブランチ・バージョン番号・リリースについては [CONTRIBUTING.md](../../CONTRIBUTING.md) にまとめています。2026 年 10 月まではドライバー名が RDNA4FB だったため、古いログファイルにはその名前が残っています。

## 対応カード

| カード | チップ | PCI ID（リビジョン） | 状態 |
|---|---|---|---|
| <sub>Radeon RX 9070 XT</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC0`)</sub> | <sub>**対応。** すべての開発とテストをこのカードで行っています。</sub> |
| <sub>Radeon RX 9070</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC3`)</sub> | <sub>**対応（ユーザーによる動作報告あり）。** ドライバー独自のアクセラレーター上で Metal と OpenGL を使ったデスクトップが動作：Sequoia 15.8.2 で 4K ディスプレイ 3 台（コントリビューターによる。PR 45、61、119、125）、Tahoe 26.7.3 で DisplayPort ディスプレイ 2 台と 240 Hz の 5K ディスプレイ（issue #106、#124）。</sub> |
| <sub>Radeon RX 9070 GRE</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC2`)</sub> | <sub>**対応（ユーザーによる動作報告あり）。** リビジョン `0xC2` のカードで、Tahoe 26.7.2 では 0.4.0 以降 Metal によるカード上でのデスクトップ合成が動作（issue #10）。Sequoia 15.8.3 では 0.5.4 で高速化デスクトップが動作しますが、Weather.app が Metal Performance Shaders のカーネルのコンパイル中に異常終了します（issue #108、未解決）。48 基のコンピュートユニットが正しく報告されます。</sub> |
| <sub>Radeon AI PRO R9700</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7551`</sub> | <sub>**対応（コントリビューターによる動作報告あり）。** Proxmox VM で Sequoia 15.8.1 にパススルーし、ドライバー独自のアクセラレーター上のデスクトップ（3440x1440）、Metal ゲーム、モード切り替え、ブートディスプレイの本来のリフレッシュレートでの表示を確認（PR 46-49、55、56）。短い垂直ブランク向けのメモリクロック固定と、VM 向けの GFXOFF ガードは PR 54（未マージ）にあります。ベアメタルではまだ動作未確認です。</sub> |
| <sub>Radeon RX 9060 XT</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590` (`0xC0`)</sub> | <sub>**実験的：ユーザー環境でのみ動作。** RX 9060 XT 8 GB（Tahoe 26.6.2、HDMI ディスプレイ 2 台、issue #34）では初期化処理がすべて完了し、WindowServer がカード上で合成します：Liquid Glass、Metal、144 Hz と 240 Hz の HDMI。Intel iGPU を搭載したマシン上の RX 9060 XT 16 GB（Tahoe 26.7.2、issue #42）では初期化は完了するものの、WindowServer がディスプレイのセットアップ中に異常終了します（未解決）。別のユーザーの RX 9060 XT は、MSI MP243X を DisplayPort 経由で 75 Hz と 100 Hz で駆動しています（Tahoe 26.7.4、issue #127）。別の RX 9060 XT 16 GB は 0.5.11 でアクセラレーション付きで動作しています（issue #162）。kext はこのカード専用のファームウェア一式（PSP 14.0.2、SMU 14.0.2、SDMA 7.0.0、GC 12.0.0）を同梱しており、カードが報告する GC バージョンに応じて選択します。Linux 上の RX 9060 XT 16 GB での実測：レジスタベースと `GB_ADDR_CONFIG` は RX 9070 XT と同一、シェーダーエンジン 2 基とコンピュートユニット 32 基。その VBIOS のディスプレイパス（DisplayPort 2 系統、HDMI 1 系統）はホストテストで解析でき、kext の三角形およびカラー三角形のストリームも正しく描画されました。さらに、このカードの VBIOS とファームウェアを使ったエミュレーター上で、kext は初期化の全ステージを通過します（PR 17）。こちらでは Navi 44 カードで動かしたことがありません。</sub> |
| <sub>Radeon RX 9060</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590`</sub> | <sub>RX 9060 XT と同様ですが未テストです。現時点では RX 9060 XT（コンピュートユニット 32 基）として名前付け・カウントされます。</sub> |

カードごとに異なる情報（VRAM 容量、シェーダーエンジン、ディスプレイパス、コンピュートプールの配置）は、決め打ちせずカードから読み取ります（`src/kext/amdgpu/sku.hpp` にあるのは名前とコンピュートユニット数だけです）。`lib/linux-firmware/amdgpu/` に両チップ分のファームウェアがあれば、1 つの kext に両方が同梱されます（`tools/build/fetch-firmware.sh` が両方を取得します）。ビルドに含まれていないファームウェアを必要とするカードは、ファームウェアのステージでその旨のメッセージを出して停止します。

Linux 上の RX 9060 XT でディスプレイエンジンのレジスタを順に読み出したところ（`tools/linux/linux-capture.sh`）、`ODM_MEM_PWR_CTRL2` でマシンがフリーズしました。kext はこのレジスタを読みません。詳細は `docs/emu-linux.md` を参照してください。

## macOS バージョン

| macOS | 状態 |
|---|---|
| <sub>macOS 27（x86_64 カーネル、例：Liberator）</sub> | <sub>**未実行**。kext は Darwin 26 を受け付けます。Lilu 自体は、対応する Lilu のリリースが出るまで、そこでは `-lilubetaall` が必要です。</sub> |
| <sub>**Tahoe 26.6.2**</sub> | <sub>**テスト済み**：メインのテスト環境です。「機能」に挙げたものは、Metal、OpenGL、Vulkan を含めすべてここで動作します。</sub> |
| <sub>Tahoe 26.7.2 - 26.7.5</sub> | <sub>**ユーザーによる動作報告あり**：ドライバーのアクセラレーター上のデスクトップが、RX 9070 XT（26.7.3、issue #23、#40 およびコントリビューターの PR）、RX 9070（26.7.3、issue #106、#124）、RX 9070 GRE（26.7.2、issue #10）で動作。RX 9060 XT のディスプレイ（26.7.4、issue #127）と初期化（26.7.2、issue #42）。こちらでは未確認です。</sub> |
| <sub>Tahoe 26.0 - 26.6.1、26.8 以降</sub> | <sub>**要テスト。** ディスプレイとコンピュートは 26.6.2 と同様に動作するはずです。カード上の OpenGL には Tahoe 26.6.2 のレンダラーが必要です（kext がロード時にパッチを当てます。それ以外のバージョンではソフトウェア描画のまま）。また、ドライバーの IOSurface 検索は 26.6.2 の IOSurface 内部構造に合わせてあります。</sub> |
| <sub>**Sequoia 15.8.2**</sub> | <sub>コントリビューター（Jan Claußen）が RX 9070 で**テスト済み**：ドライバー独自のアクセラレーター上のデスクトップ（4K ディスプレイ 3 台、うち 2 台はパッシブ DP++ アダプター経由）、ホットプラグ、ドライバーの Metal デバイス上の OpenGL ウィンドウ（kitty）。GL アプリ（Mixxx）、動画壁紙、ハードウェアビデオのフレームペーシング（PR 45）。このマシンではシステムスリープは使えません（`rdna4-syssleep=0`）。</sub> |
| <sub>Sequoia 15.8.1、15.8.3</sub> | <sub>**ユーザーによる動作報告あり**：Proxmox VM で 15.8.1 にパススルーした AI PRO R9700（コントリビューターによる。PR 46-49、54-56）と、15.8.3 上の RX 9070 GRE（issue #108）。どちらもドライバーのアクセラレーター上でデスクトップが動作。こちらでは未確認です。</sub> |
| <sub>Sequoia 15.0 - 15.7</sub> | <sub>**要テスト。**</sub> |
| <sub>Sonoma 14、Ventura 13、Monterey 12</sub> | <sub>**要テスト。** kext は macOS 11 以降向けにビルドされますが、これらのバージョンではまったく動かしたことがありません。</sub> |
| <sub>**Big Sur 11.6.6 / 11.7.10**</sub> | <sub>ディスプレイ（2 台表示、モード切り替え、ホットプラグ、ディスプレイスリープ）とコンピュートを 2026 年 10 月まで**テスト済み**。Metal とドライバーのアクセラレーターは一度も動かしていません。</sub> |

macOS 26 では Lilu **1.7.1 以降**が必要です（それより古い Lilu は macOS 26 上で自身を無効化します）。

## 機能

### ディスプレイ

- ファームウェア（GOP）が点灯させたディスプレイを、ちらつきもリセットもなしに引き継ぎます。EDID を DisplayPort AUX または HDMI DDC で読み取り、そのモードを macOS に提示し、システム設定にモニター名を表示します。
- モニターの EDID に含まれるモードによる、DisplayPort と HDMI での**モード切り替え**：HDMI は最大 600 MHz（HDMI 2.0、スクランブリングあり。SCDC 対応を通知するモニター向け）。DisplayPort では、ファームウェアがトレーニングした以上のモード（2560x1440 144 Hz、3840x2160 60 Hz）向けに kext がリンクを再トレーニングします。高リフレッシュレート（1920x1080 120 Hz・144 Hz）にも対応。カードの最初の DisplayPort コネクタに接続したブートディスプレイについては、3840x2160、ピクセルクロック 1080 MHz までのどのモードでも、kext がディスプレイエンジンのタイミングを自ら計算します。
- **マルチディスプレイ**：ブートディスプレイに加えて最大 3 台（`rdna4-heads`）、同時 2 台までテスト済み。追加のパイプは kext 自身が点灯させ、そのレジスタシーケンスは Linux 本体の DCN 4.01 コードから生成しています。HDMI はどちらの HDMI コネクターでも、DisplayPort は kext 独自のリンクトレーニングで（`rdna4-head2dp=1`）、パッシブ DP++ アダプター経由の HDMI モニターにも対応します。
- 2 台目のディスプレイの**ホットプラグ**：抜くと macOS 上でオフラインになり、挿すと再び点灯します。もう一方の HDMI コネクターに差し替えた場合も同様です。Tahoe では、ディスプレイが起動時に接続されている必要があります（[既知の問題](#既知の問題)）。
- モニターより大きい **HiDPI およびスケーリングモード**（4K モニターで「2560x1440 相当」）。スケーリングはカード上で行います。
- すべてのディスプレイで**ハードウェアカーソル**、HiDPI を含む（ポインターを動かしても WindowServer は再描画しません）。
- 対応する DisplayPort モニターでの**可変リフレッシュレート（FreeSync）**（検証機の 2 台では 48-144 Hz）。モニターの最高リフレッシュレートでも、HDR 有効時でも動作します。
- EDID が HDR10 に対応する DisplayPort ブートディスプレイでの **HDR**：macOS の「ディスプレイ」設定に HDR が表示され、モニターには HDR メタデータ（PQ）と BT.2020 が 1 成分あたり 10 ビットで送られます。HiDPI の「相当」サイズでも動作します（60 Hz とモニターの最高リフレッシュレートで、2 倍のサイズで描画して縮小するためシャープです）。モニターの 4K より小さいサイズでの HDR は、同じリフレッシュレートの 4K モードで拡大表示されます（やや甘くなります）。
- **DisplayPort 経由のオーディオ**：各 DisplayPort ディスプレイがそれぞれの EDID に基づいてサウンド出力として設定され、Apple 純正の GPU オーディオドライバーで出力されます。
- **ディスプレイスリープとシステムスリープ**：ディスプレイはスリープと復帰ができます。システムはスリープし、キーを押すと数秒ですべてのディスプレイにデスクトップが戻ります（電源断の後、カードはゼロから再初期化されます）。
- **コールドスタート**：ディスプレイエンジンを kext 独自のディスプレイファームウェアで起動し、ゼロから点灯させることができます。カードのリセット後でも可能です（`rdna4-dmubload`、`rdna4-dcninit`、`rdna4-coldboot`）。

### Metal

ドライバーはカード専用の Metal ドライバーを持っています。Apple の Metal.framework が読み込む Metal プラグイン（`AMDRadeonRDNA4MTLDriver.bundle`）で、ドライバー独自のアクセラレーターとコマンドサブミッション上で動作します。つまり仮想 GPU なしのネイティブ Metal です。WindowServer とアプリはデフォルトでこれを使います（`src/kext/common/trial.cpp`、`rdna4-accel`、`rdna4-nativews`）。シェーダーは Apple の AIR として渡され、ヘルパー（`src/gpubundle/helpers/air2amdgpu/air2amdgpu.cpp`、LLVM）が gfx1201 向けに変換します。

- デスクトップ：WindowServer はカード上で合成し、カードのディスプレイエンジンがスキャンアウトします。ログインウインドウ、Dock、ぼかしガラスを含む Liquid Glass、アプリのウインドウ、アニメーション壁紙。
- コンピュート（間接ディスパッチを含む）とブリット。あらゆる形式の描画（インデックス、インスタンス、間接、プリミティブリスタート）、頂点ディスクリプタ（動的ストライドを含む）、最大 8 個のカラーアタッチメント、ブレンディング（デュアルソースブレンディングを含む）、深度テストとステンシルテスト、2x・4x・8x マルチサンプリング、sRGB、ミップレベル付きテクスチャ、テクスチャビューと配列、3D テクスチャ、IOSurface。
- **レイトレーシング**：アクセラレーション構造（三角形、バウンディングボックス、曲線、インスタンス）と、シェーダー内のレイクエリおよび交差関数。カードのレイアクセラレータで動作します。MetalQuake のレイトレーシングシャドウが動作します。
- 3D ゲーム：MetalQuake が 4K ディスプレイの HDR で約 160 fps。
- メッシュシェーダーとオブジェクトシェーダー、テッセレーション、関数ポインタ、動的ライブラリ、バイナリアーカイブ、間接コマンドバッファ（CPU またはシェーダーがエンコード）、オクルージョンクエリ、ラスターオーダーグループ、プレースメントヒープ、8x MSAA、BC 圧縮テクスチャ、GPU タイムスタンプ。
- Safari と Chrome での WebGL（Safari のサンドボックス化された GPU プロセスは `rdna4-webkitgpu` によってバンドルの読み込みが許可されます。デフォルトで有効）。
- 動作確認には `tools/metal/m1/mtlprobe.m` を使います（`mtlprobe all`）。

**Apple の準仮想化 GPU**（0.4.0 より前のデフォルト。現在は `rdna4-accel=0 rdna4-pvgpu=1`）も代替手段として残してあります。macOS には仮想マシン用の準仮想化 GPU（`AppleParavirtGPU`）向け Metal ドライバーが同梱されており、`make PVGPU=1` でビルドすると kext がカード上でそのホスト役を務め（`src/kext/pvgpu/pvgpu.cpp`）、Apple のコマンドストリームを RX 9070 上で実行します。このモードにはレイトレーシング、Metal ヒープ、引数バッファ、間接コマンドバッファがなく、シェーダーが使えるテクスチャはステージあたり最大 16 枚のため、一部のアプリ（Dawn 経由の Chrome の WebGL）は動作しません。

### OpenGL

macOS の OpenGL 4.1 は Metal 上で動作します（`AppleMetalOpenGLRenderer`）。そのため、ドライバーの Metal デバイスを通じてカード上で動作し（`rdna4-accelgl`、デフォルトで有効）、OpenGL プログラムはそのままカード上で描画します：kitty、Mixxx、Sublime Text。Tahoe 26.6.2 のレンダラーのみ対応です（kext がロード時にパッチを当てます）。

### Vulkan

- Metal 上の **MoltenVK 経由**：Vulkan アプリやゲームは通常の Mac と同じように動作します。ドライバー独自の Metal デバイスは Metal 引数バッファに対応しているため、MoltenVK はそのまま動作します。Apple の準仮想化ドライバー（引数バッファ非対応）上では、`src/gpubundle/vulkan/moltenvk/install.sh`（ユーザーごとに 1 回）で引数バッファを無効にします。
- macOS 向けにビルドした Mesa の Vulkan ドライバー **RADV**（`make mesa`、`src/gpubundle/vulkan/`）：Metal を介さずにカード上で Vulkan が動作し、ウインドウ表示（`VK_EXT_metal_surface`）、最大 6 プログラムの同時実行に対応します。Khronos のローダーを使うプログラムは、ドライバーバンドル内のマニフェスト（後述）から RADV を見つけます。`src/gpubundle/vulkan/radv-app.sh` は、MoltenVK 向けにビルドされたアプリを RADV で動かすコピーを作成します。

### ビデオ

カードのビデオエンジン（VCN 5.0）と JPEG デコーダーを、RADV の Vulkan Video 経由で使用します。

- **macOS 標準のビデオ機能でのデコード**（VideoToolbox：QuickTime Player、Safari、写真のプレビュー）：H.264、HEVC（Main、Main 10、HEIC 画像）、VP9（8 ビット・10 ビット）、AV1（8 ビット・10 ビット）を最大 4K まで、およびモーション JPEG。
- VideoToolbox 自体のハードウェアエンコーダー（「Apple H.264 (HW)」「Apple HEVC (HW)」）と、ドライバー独自の AV1 エンコーダー（8 ビット 4:2:0、1080p で約 500 fps）による**エンコード**。AVFoundation での書き出しや、ハードウェアエンコードを要求するアプリはカードを使います。画面収録（スクリーンショットツールバー、QuickTime、`screencapture -v`）もカード上でエンコードされます。
- `ffmpeg -hwaccel vulkan` は RADV 経由でカード上でデコード・エンコードします。

デフォルトで有効です。`rdna4-vcn=0` でビデオエンジンをオフに、`rdna4-gva=0` で macOS 標準のビデオ機能をソフトウェア処理のままにします。詳細は `docs/vcn-plan.md` と `docs/jpeg-plan.md` を参照してください。

### アップスケーリングとゲーム設定

- カード上の **MetalFX**：空間アップスケーラーを AMD FSR 1、時間アップスケーラーを AMD FSR 3.1 として実装（Quake II と MetalQuake の MetalFX 設定）。
- [RDNA4 Gadget](#rdna4-gadget) の Tweaks タブ：**Super Resolution**（画面サイズより小さく描画するゲーム向けの FSR 1、レンダースケール指定付き）、**Anti-Lag**（Anti-Lag 2 を組み込んだ Vulkan ゲーム向け）。

### スケジューリング

各アプリのグラフィックス処理は、それぞれ専用のハードウェアキューに送られ、カードの MES ファームウェアがスケジューリングします（`rdna4-mes`、デフォルトで有効。`rdna4-mes=0` にすると、従来どおりすべてのアプリが 1 本のグラフィックスリングを共有します）。WindowServer のキューは短く保たれる（`rdna4-mesdepth=1`）ため、アプリのフレームが WindowServer の複数フレームの後ろで待たされることはありません。Vulkan（RADV）アプリはグラフィックスリング上に一度に 1 つのサブミッションしか持たない（`rdna4-n48ndepth=1`）ため、デスクトップがゲームのキューの後ろで待たされることもありません。`sudo sysctl debug.rdna4_n48nmes=1`（または `rdna4-n48nmes`）を使うと、テストとして Vulkan アプリにも専用の MES キューを割り当てられます。`tools/rig/gpu-timeline.py` は、カード上でいつ何が実行されたかを記録します。

### コンピュート

`rdna4-run` と `librdna4` は、root で実行したプログラムからカード上で gfx1201 カーネル（clang でビルドしたもの）を実行します。VRAM 上のバッファ、DMA 転送、3 次元ディスパッチ、クライアントごとに独立したアドレス空間。SGEMM は 10-12 TFLOPS、行列ユニット（WMMA）は FP16 で 99 TFLOPS。後述の「*コンピュートランタイム*」を参照してください。

### 機械学習（MLX）

**実験的機能（0.5.10 以降）。** Apple の [MLX](https://github.com/ml-explore/mlx) を、Metal バックエンドを有効にして（`CMakeLists.txt` の 1 行）x86_64 向けにビルドすると、ドライバーの Metal デバイス上で動作します。`test/mlx-ops.cpp` が検査する 72 の演算はすべて正しい結果になり、乱数（`mx.random`）も動作します。4096x4096 の行列乗算は FP32 で約 28 TFLOPS、カードの行列ユニットを使う FP16 で 124 TFLOPS です。

BF16 も行列ユニットを使い、検査する演算には量子化された行列乗算も含まれます。これまでにテストしたのは個々の演算だけで、言語モデルのような完全なモデルはテストしていません。

### 電源

- 電源管理ファームウェアがその機能を実行します：グラフィックスクロックは負荷に追従し（負荷時 3.2 GHz、アイドル時約 250 MHz）、ディスプレイクロックはディスプレイが必要とする値に保たれます。
- センサー：温度、電力、クロック、使用率（`rdna4-run sensors`）。アクセラレーターの `PerformanceStatistics` にも Apple の AMD ドライバーと同じキーで公開されるため、アクティビティモニタの GPU 履歴、AMD Power Gadget、iStat から読み取れます。
- **GFXOFF**：グラフィックスブロックは 100 ms アイドルが続くと電源が落ちます（画面が静止している間は約 3 W 削減。`rdna4-gfxoff=0` で無効化）。MES がアプリのキューをスケジューリングしている間も同様です（`sudo sysctl debug.rdna4_mesgfxoff=0` でその間は電源を入れたままにします）。アプリ（WindowServer 以外）が処理している間は電源が入ったままで、描画後 250 ms、コンピュートディスパッチ後 2 s 維持されます（`debug.rdna4_gfxoff_gfx_ms`、`debug.rdna4_gfxoff_ms`）。コンピュート処理は電源管理ファームウェアに COMPUTE プロファイルを要求します（`debug.rdna4_workload`）。メモリクロックはディスプレイ使用中もスケーリングします。
- **ファン制御**：カード標準のカーブ、またはゼロ RPM を含む 5 点のカスタムカーブ（[RDNA4 Gadget](#rdna4-gadget)）。
- 永続設定：`sudo sysctl debug.rdna4_settings="on rdna4-gfxcap=2000"`（NVRAM 変数 `rdna4-settings`）。毎回の起動時に読み込まれ、同名のブート引数があればそちらが優先されます。対象は `rdna4-pvcursor`、`rdna4-accelgl`、`rdna4-head2dp`、`rdna4-pvfast`、`rdna4-hotplug`、`rdna4-gfxcap` です。起動後 2 分持たなかった場合、これらの設定は無効になります。

## RDNA4 Gadget

<div align="center">

![RDNA4 Gadget：メニューバーの読み取り値と、Driver、Tweaks、Fans、Gadget の各タブ](../images/gadget.gif)

</div>

カードとドライバーのためのメニューバーアプリです。インストーラーが `RDNA4Gadget.app` を /Applications に入れます。`make gadget` を使うと `src/gadget` からビルドできます。macOS 13 以降が必要です。

- **読み取り値**：メニューバーにカードの温度を表示し、必要なら電力も表示します。クリックすると、ホットスポット温度、GPU とメモリのクロック、負荷、ファン、使用中のビデオメモリと、直近 2 分間の温度と電力のグラフが表示されます。
- **Driver**：インストール済みのバージョンを最新リリースと並べて表示し、新しいリリースが出ると通知します。ドライバーのインストール、アップデート、削除を行えます。kext は OpenCore を起動した EFI に配置され、元に戻せるように古い `config.plist` が残されます。テストビルドは、希望した場合にのみ提示されます。
- **Tweaks**：Super Resolution（AMD FSR 1、レンダースケールとシャープネスの指定付き）、AMD FSR による MetalFX、Wine 上の Windows ゲーム向けの FSR 4、Anti-Lag と Anti-Lag 2。
- **Fans**：カード標準のファンカーブまたは 5 点のカスタムカーブと、カードの温度が低いときにファンを止めるかどうか（ゼロ RPM）。
- **その他の GPU プラグイン**：VirtualSMC の GPU プラグインがある場合は、その SMC キー（`TGDD`、`TG0P` など）を表示します。
- **言語**：アプリは macOS の言語に従い、この README と同じ 18 言語に対応します。

## インストール

0.6.0 以降は、EFI パーティションも含めてすべてインストーラーが行います：

1. `Kernel → Add` で **Lilu 1.7.1 以降**を有効にし、`csr-active-config`、`SecureBootModel`、BIOS を [OpenCore の設定](#opencore-の設定)のとおりに設定します。最初の 2 つについてはインストーラーは警告するだけで変更しません。正常に動作する EFI のコピーを USB メモリに保存しておいてください。
2. `AMDRadeonRDNA4-<version>.dmg` を開き、その中のパッケージを開きます。署名されていないため、初回は macOS に拒否されます。**システム設定 → プライバシーとセキュリティ**を開き、**このまま開く**をクリックしてください。ターミナルからの場合：`sudo installer -pkg AMDRadeonRDNA4-<version>.pkg -target /`。
3. インストーラーは OpenCore が起動した EFI パーティションを見つけてマウントし、kext をコピーして `config.plist` の Lilu の後に追加し、ほかのグラフィックス kext を無効にし、`boot-args`、`NVRAM → Delete`、`ResizeAppleGpuBars` を設定します。以前の `config.plist` と kext は `EFI/rdna4-backups` に残ります。安全に行えない場合（Lilu がない、vault がある、OpenCore が 2 つのパーティションにある）は、理由を示して何も変更しません。
4. 再起動します。

### 手動でのインストール

1. **Lilu 1.7.1 以降**を使用します。
2. `AMDRadeonRDNA4.kext`（リリース版、または `Build/AMDRadeonRDNA4-<version>-RELEASE/`）を `EFI/OC/Kexts/` にコピーし、**Lilu の後に** `Kernel → Add` エントリーを追加します：

   | キー | 値 |
   |-----|-------|
   | `BundlePath` | `AMDRadeonRDNA4.kext` |
   | `ExecutablePath` | `Contents/MacOS/AMDRadeonRDNA4` |
   | `PlistPath` | `Contents/Info.plist` |
   | `Arch` | `x86_64` |
   | `Enabled` | `true` |

   コード署名、SIP の変更、kext の承認はいずれも不要です。OpenCore が Lilu 自体と同じようにブートコレクションへ注入します。
3. 他の GPU 関連 kext（WhateverGreen）を無効にし、カードを他のドライバーが掴まないようにします。
4. *（任意）* カードの 2 MiB のフラッシュ全体のダンプを、`DeviceProperties` の GPU の PciRoot パスの下に `ATY,bin_image` として追加します。これがない場合、ドライバーは IP discovery を VRAM から、VBIOS を PCI 拡張 ROM から読み取ります（どちらを使ったかは ioreg の `Discovery,Source` で確認できます）。
5. macOS がドライバーのユーザー空間バンドルを読み込めるよう、**SIP と AMFI を緩めます**。kext とバンドルは Apple ではなくアドホック署名で、バンドルは `/Library/GPUBundles`（Metal がサードパーティードライバーを読み込む唯一の場所）に置かれるため、次の 2 つの譲歩が必要です。これは同種のドライバー（nullmoth の NVIDIA ドライバーを含む）がいずれも必要とするものと同じです：
   - `csr-active-config` で **Filesystem Protections をオフ**にします（ビット `0x2`）。これがオンのままだと、WindowServer のような Apple プラットフォームバイナリは Apple 以外のライブラリをマップしません。また、`amfi_get_out_of_my_way` がそもそも効くのもこの設定があってこそです。kext 側から回避することはできません（Tahoe 26.6.2 で徹底的に検証済み）。Hackintosh はもともと kext 署名をオフ（ビット `0x1`）で運用しているので、通常の最低ラインは `csr-active-config = 03000000` です（nullmoth のドライバーはより緩い `0A430000` を使用）。
   - アドホック署名が受け入れられるよう **AMFI を緩めます**。次のいずれか：
     - `boot-args` に `amfi_get_out_of_my_way=0x1`（最も簡単で、メインのテスト環境もこれを使用）、または
     - [`AMFIPass.kext`](https://github.com/dortania/OpenCore-Legacy-Patcher/blob/main/payloads/Kexts/Acidanthera/AMFIPass-v1.4.1-RELEASE.zip) を `Kernel → Add` で Lilu の後に追加。こちらはシステムの他の部分では AMFI のライブラリ検証を有効のまま残します。kext のビルドが認識しているより新しい macOS では（Tahoe では v1.4.1 でこれが必要）、`boot-args` に `-amfipassbeta` を追加します。
6. kext と**同じリリース**の `AMDRadeonRDNA4-<version>.pkg` から、**カスタマイズ**で **Kernel extension** のチェックを外してユーザー空間ドライバー（Metal、OpenGL、Vulkan）をインストールし、再起動します。インストールされる内容は「[Metal、OpenGL、Vulkan](#metalopenglvulkan)」を参照してください。

テスト中は、正常に動作する EFI のコピーを USB メモリに保存しておいてください。`rdna4-off=1` でこのプラグインを、`-liluoff` ですべての Lilu プラグインを無効にでき、その場合 macOS は標準のフレームバッファで動作します。

### OpenCore の設定

**先に macOS をインストール**してください。その際は kext を無効にするか、`rdna4-off=1` を指定します。macOS インストーラーと復旧環境には、パッケージに含まれる Metal ドライバーがありません。その後で kext を有効にし、パッケージをインストールします。

| 設定 | 値 | 理由 |
|---|---|---|
| Lilu | 1.7.1 以降、`Kernel → Add` でこの kext より前 | 古い Lilu は macOS 26 で自身を無効化する |
| 他の GPU 関連 kext | WhateverGreen、NootRX、このドライバーの古いコピーを無効化し、それらのブート引数も削除 | カードを掴めるドライバーは 1 つだけ |
| `Misc → Security → SecureBootModel` | `Disabled` | Apple Secure Boot は Apple が署名していない kext を拒否する |
| `csr-active-config` | `03000000` またはそれより緩い値 | ビット `0x2` により WindowServer が Metal ドライバーを読み込める |
| `boot-args` | `amfi_get_out_of_my_way=0x1`（または AMFIPass）、古い `rdna4-*` オプションは削除 | デフォルトのままならドライバーオプションは不要 |
| `NVRAM → Delete → 7C436110-AB2A-4BBB-A880-FE41995C9F82` | `boot-args` と `csr-active-config` を列挙 | そうしないと OpenCore は保存済みの値を使い続け、`ignored, exists` とログに出す |
| BIOS | Above 4G Decoding オン、CSM オフ | カードのアパーチャに必要 |
| Resizable BAR | BIOS でオン・オフどちらでも可。オンの場合は `Booter → Quirks → ResizeAppleGpuBars` = macOS 26.5、26.6 と 26.7.3 では `-1`（16 GiB 全体）、それ以外では `10`（1 GiB）。`0` なら 256 MiB | Apple の PCI ドライバーは BAR を 1 GiB に制限する。kext は macOS 26.5、26.6 と 26.7.3 でこの制限を外す（`rdna4-rebar=0` で外さない）。それ以外のバージョンでは、`-1` で Resizable BAR がオンだとデスクトップが出ない。BAR 全体を使える場合、アップロードバッファは VRAM に置かれる。256 MiB、1 GiB、16 GiB はテスト済み |
| USB | ポートマップ（Tahoe では USBToolBox 1.2.0 以降） | ないとキーボードとマウスがまったく使えないことがある |
| システムスリープ | USB でマシンが復帰しない場合：USBWakeFixup と、使用中のボードの GPE 用の `SSDT-USBW` | 一部のボードは誰も処理しない GPE 経由で USB を復帰させる（メインのテスト環境では GPE 8） |

`tools/package/efi.sh`（ドライバーバンドルの `Contents/Resources` にも同梱）は、インストーラーが実行するスクリプトです。OpenCore が起動した EFI パーティションを見つけてマウントし、この表のうち kext、boot-args、`NVRAM → Delete`、`ResizeAppleGpuBars` の部分を適用して、バックアップを残します。`--efi /Volumes/EFI` を付けると、代わりにマウント済みの EFI を指定できます。SIP と Secure Boot は変更せずに状態を報告するだけです。それでも USB のコピーは手元に残し、まずは `--dry-run` で試してください：

```bash
sudo sh tools/package/efi.sh install --kext AMDRadeonRDNA4.kext --dry-run
```

設定を変更せずにチェックする：

```bash
sudo sh tools/package/efi.sh check
```

前回のインストール前の `config.plist` と kext に戻す：

```bash
sudo sh tools/package/efi.sh remove
```

### 0.3.3 からのアップデート

0.4.0 ではブート引数は不要です。0.3 で指定が必要だったものは組み込み済みで、デスクトップは Apple の準仮想化 GPU ではなく、ドライバー独自のアクセラレーター（`rdna4-accel=4`）上で動作するようになりました。`config.plist` の `boot-args`（`NVRAM → Add → 7C436110-AB2A-4BBB-A880-FE41995C9F82`）から **0.3 のドライバー用ブート引数を削除**し、その GUID の `NVRAM → Delete` に `boot-args` を列挙したままにしておいてください（または NVRAM をリセット）。そうすれば新しい値が使われます。特に注意が必要なもの：

- `rdna4-pvgpu=1`：残しておくと、ネイティブデスクトップと並行して Apple の準仮想化 GPU が立ち上がります。
- `rdna4-compute=7`、`rdna4-gfx=2`、`rdna4-vm=1`、`rdna4-vmshared=…`、`rdna4-pvgpu-disp=…`、`rdna4-pvgpu-delay=…`、`rdna4-pvfast=1`、`rdna4-pvgl=…`、`rdna4-accel=4`、`rdna4-nativews=…`、`rdna4-dmubload=1`、`rdna4-dcninit=1`、`rdna4-head2dp=1`、`rdna4-syssleep=1`：これらは現在のデフォルトです。

残すのは、意図的にデフォルトを変更するブート引数（「[ブート引数](#ブート引数)」）と、ドライバー以外のもの（`amfi_get_out_of_my_way=0x1`、Lilu のもの）だけにしてください。そのうえで同じリリースの kext とパッケージをインストールし（上記の手順 6 が 0.3 のコンポーネント別インストールスクリプトを置き換えます）、再起動します。

0.4.0 では、0.3.3 にはなかった Metal バンドルが `/Library/GPUBundles` に入ります。そのため、0.3.3 がそれなしで動いていたとしても、**上記の手順 5 のとおり SIP と AMFI を緩める必要があります**。緩めないと、起動はユーザー空間まで進んだ後、`disallowing unsupported code signature page shift` と `unable to create a validated cs_blob object` を出してループします。これは WindowServer がバンドルを拒否しているのであって、ドライバーがクラッシュしているわけではありません。

### Metal、OpenGL、Vulkan

`AMDRadeonRDNA4-<version>.pkg`（上記の手順 6）は各リリースに付属しています。自分でビルドする場合：`make PVGPU=1 all metal-helper mesa package`（シェーダートランスレーターは初回に x86_64 向けの LLVM を `Build/llvm` にビルドするため、時間がかかります）。インストーラーの **カスタマイズ**画面で、ブートログと Vulkan を除外できます。インストールされるもの：

| 項目 | 内容 |
|--------|------|
| Kernel extension（kext） | EFI パーティション上の kext とその設定。EFI を手動で行う場合はチェックを外す |
| Metal ドライバー（必須） | 下記のドライバーバンドル。LaunchDaemon の `org.rdna4.air2amdgpu`（WindowServer 用シェーダートランスレーター、ログは `/var/log/rdna4-air2amdgpu.log`）と `org.rdna4.iop`（起動ごとに CoreDisplay を設定、ログは `/var/log/rdna4-iop.log`）。`/usr/local/bin/rdna4-run` |
| ブートログ | LaunchDaemon `org.rdna4.logd`：起動ごとのカーネルログを `/var/log/rdna4` に保存 |
| Vulkan (RADV) | Khronos の Vulkan ローダーが探す `/usr/local/share/vulkan/icd.d` に RADV のマニフェスト |

0.3 のコンポーネント別スクリプトがインストールしたものを置き換えます。削除するには：`sudo sh /Library/GPUBundles/AMDRadeonRDNA4MTLDriver.bundle/Contents/Resources/uninstall.sh`（先に EFI 上の kext を無効にします）。

ユーザー空間ドライバーは `AMDRadeonRDNA4MTLDriver.bundle` という 1 つのバンドルで、Metal がサードパーティードライバーを読み込む唯一の場所である `/Library/GPUBundles` にインストールされます：

| `Contents/` 内 | 内容 |
|----------------|------|
| `MacOS/AMDRadeonRDNA4MTLDriver` | Metal ドライバー本体。kext が Metal にその名前を伝えます（`MetalPluginName`） |
| `Frameworks/AMDRadeonRDNA4.framework` | `librdna4`（kext のランタイムクライアント）。ヘッダーと、ビルド対象の kext ABI を含む |
| `Frameworks/libvulkan_radeon.dylib` | RADV。`Resources/radeon_icd.json` が Khronos の Vulkan ローダー用マニフェスト |
| `Helpers/` | シェーダートランスレーター `air2amdgpu`、`rdna4-run`、`rdna4-iop`、`rdna4-logd`、`rdna4-fan-apply` |
| `PlugIns/RDNA4VideoDecoders.bundle` | VideoToolbox が読み込むビデオデコーダー |

すべてバンドル内に収まっています。WindowServer のサンドボックスでは `/Library/Frameworks` のライブラリをマップできないためです。Metal は SIP のファイルシステム保護がオフ（`csr-active-config` のビット 1）の場合にのみ `/Library/GPUBundles` からバンドルを読み込みます。kext とバンドルは同じリリースのものでなければなりません（0.4.0 でバンドル名が `AMDRadeonRDNA4Metal.bundle` から変わりました）。

開発時は、`sudo src/gpubundle/install.sh <bundle>` でドライバーバンドルだけをビルド成果物に置き換えられます。

ブート引数は不要です。ドライバーのデフォルト（`src/kext/common/trial.cpp`）は高速化デスクトップで、WindowServer と Metal がドライバー独自のアクセラレーター上で動作します。代わりにカード上で Apple の準仮想化 GPU を使う場合（0.4.0 より前のデスクトップ）は、`rdna4-accel=0 rdna4-pvgpu=1` を指定します。

## ブート引数

いずれも先頭にダッシュは付けません（`name=1`）。上記の機能はデフォルトで有効で、以下の引数はそれらを無効化または変更します（`=0` で任意のデフォルトを無効化できます）。

| ブート引数 | 効果 |
|----------|--------|
| `rdna4-off=1` | プラグインは何もフックせず、ログも含め何も起動しません。macOS は標準のフレームバッファで動作します。 |
| `rdna4-modeset=0` | ブート時のモードのみ。モード切り替えなし。 |
| `rdna4-head2=0` | ブートディスプレイ以外のディスプレイなし。 |
| `rdna4-heads=<n>` | ブートディスプレイ以外のディスプレイの台数（1-3。デフォルトはコネクターごとに 1 台）。 |
| `rdna4-head2dp=0` | ブートディスプレイ以外の DisplayPort ディスプレイなし（起動後に接続したものには高速化ディスプレイが割り当てられません）。 |
| `rdna4-hotplug=0` | 2 台目のディスプレイのホットプラグなし（`1`：ピンのログ出力のみ）。 |
| `rdna4-syssleep=0` | macOS がシステムスリープを拒否します（非対応カードと同じ扱い）。 |
| `rdna4-vrr=0` | 可変リフレッシュレート（FreeSync）なし。これに伴い HDR もなし（macOS はそれがもたらすタイミング範囲を必要とするため）。 |
| `rdna4-hdr=0` | HDR モードなし。 |
| `rdna4-audio=0` | DisplayPort 経由のオーディオなし（カードのオーディオ機能は macOS に任せる）。 |
| `rdna4-gfxoff=0` | アイドル時にグラフィックスブロックの電源を落としません（GFXOFF。画面静止時に約 3 W 削減）。 |
| `rdna4-hdcp=0` | HDCP を使いません。DisplayPort モニターとのリンクは暗号化されません。 |
| `rdna4-nosleep=1` | ディスプレイスリープで何もしません（画面は点いたまま）。 |
| `rdna4-rot180=1` | ブートディスプレイのスキャンアウトを 180 度回転して読み出し（HUBP `DCSURF_SURFACE_CONFIG.ROTATION_ANGLE`）、ハードウェアカーソルもそれに合わせて反転します。上下逆に取り付けたパネル向け（デフォルトはオフ。`sysctl debug.rdna4_rot180=0/1` で動作中に切り替え可能）。 |
| `rdna4-noedid=1` | EDID を読みません（DDC で不具合を起こすモニター向け）。 |
| `rdna4-boot4k=0` | パッシブ DP++ アダプター経由の HDMI ブートディスプレイを、ファームウェアが点灯させた状態のままにします。 |
| `rdna4-accelbare=<0,1>` | モニターが接続されていないドライバーのフレームバッファを WindowServer に見せるか（`0`、Tahoe 以前のデフォルト：後から接続したモニターが表示される）、見せないか（`1`、Tahoe でのデフォルト）。 |
| `rdna4-hpdmask=<bits>` | 指定したホットプラグピンを Low として扱います（ビット 0 が HPD1。`sysctl debug.rdna4_hpdmask` でも可）。ケーブルに触れずにモニターの抜き挿しを再現し、ホットプラグをテストするためのもの。 |
| `rdna4-dpdual-khz=<kHz>` | パッシブ DP++ アダプターが伝送できるとみなす TMDS クロック。 |
| `rdna4-accel=0` | WindowServer をドライバー独自のアクセラレーター上で動かしません（デフォルトは 4。それで起動が持たなかった場合、次回の起動では自動的に外されます）。 |
| `rdna4-earlypresent=0` | 従来どおり、WindowServer のコミットは描画がリングに載るまで待ちます（デフォルト：代わりに present が待つため、その間に次のディスプレイのフレームを描画できます）。 |
| `rdna4-headvbl=0` または `=1` | ドライバー独自のアクセラレーター上で、各ディスプレイの垂直ブランクからの VBL 割り込みを無効または有効にします（有効にすると、ディスプレイリンクの刻みの基になる IOFramebuffer の VBL 時刻がディスプレイに追従します）。Tahoe より前ではデフォルトで有効、Tahoe では無効です。 |
| `rdna4-accelgl=0` | ドライバー独自のアクセラレーター上で OpenGL をソフトウェア処理にします（デフォルトは 1：ドライバーの Metal デバイス上で Apple の GL-on-Metal レンダラーを使用。`sysctl debug.rdna4_accelgl` で以降に起動するアプリ向けに切り替え可能）。 |
| `rdna4-webkitgpu=0` | Safari のサンドボックス化された GPU プロセスをシステムのポリシーに任せます（デフォルトは有効：ドライバーバンドルの読み込みを許可し、WebGL がカード上で動作）。 |
| `rdna4-mes=0` | すべてのアプリのグラフィックス処理を、専用の MES キューではなく 1 本のグラフィックスリングで実行します（デフォルトは 6。`rdna4-mesdepth=<n>`：WindowServer のキューが保持するコマンドバッファ数、デフォルト 1、0 = 無制限。`rdna4-n48ndepth=<n>`：グラフィックスリングが同時に保持する Vulkan（RADV）アプリのサブミッション数、デフォルト 1、0 = 無制限）。 |
| `rdna4-appheld=0` | アプリのウインドウフレーム（CAMetalLayer のドローアブル）を VRAM ではなくホストメモリに描画します（WindowServer はバス越しにそれを読み取ります）。`rdna4-nativeheld=0` も同じ効果です。kext が両方を Metal ドライバーに伝えるため、ブート引数を読めないサンドボックス化アプリもこれに従います。 |
| `rdna4-vcn=0`、`rdna4-gva=0` | ハードウェアビデオなし（Vulkan Video 用のビデオエンジンと JPEG デコーダー、デフォルトは有効）。macOS 標準のビデオ機能（VideoToolbox）をソフトウェア処理にします（デフォルト：カード上で処理）。 |
| `rdna4-presentasync=1` | present のコピーとスケーリングを、グラフィックスリングではなくカードの 2 基目の DMA エンジンとコンピュートキューで行います（`sysctl debug.rdna4_presentasync` で動作中に切り替え可能）。 |
| `rdna4-gfxcap=<MHz>` | グラフィックスクロックの上限（`0`：カード標準。永続設定にもできます。「*電源*」を参照）。 |
| `rdna4-compute=<0-7>` | コンピュート初期化のステージ（デフォルトは 7 でランタイムまで。3：電源管理ファームウェアとディスプレイクロックのみ。`0` でオフ）。 |
| `rdna4-gfx=0`、`rdna4-vm=0` | グラフィックスリングなし。クライアントごとのアドレス空間なし（どちらも Metal に必要）。 |
| `rdna4-pvgpu=1` | カード上の準仮想化 GPU（`make PVGPU=1` ビルド）：Metal、OpenGL、MoltenVK 経由の Vulkan（`rdna4-accel=0` と併用）。 |
| `rdna4-pvgpu-disp=<0-7>` | どのディスプレイを準仮想化 GPU に割り当てるか（デフォルトは 7：すべて。WindowServer はカード上で合成）。 |
| `rdna4-pvgpu-delay=<s>` | プラグイン起動の何秒後に準仮想化 GPU を公開するか（デフォルトは 5）。 |
| `rdna4-pvcursor=0` | ハードウェアカーソルなし（WindowServer が各フレームにポインターを描き込みます）。 |
| `rdna4-pvgl=1` | 準仮想化 GPU のデバイス上で OpenGL を動かします（デフォルトはオフ：ネイティブデスクトップでは OpenGL はドライバー独自のアクセラレーター上で動作。`rdna4-accelgl`）。 |
| `rdna4-pvmac2=1` | 準仮想化デバイスが Mac GPU ファミリー 2 を報告します：Safari の WebGL が動作（Chrome のものはまだ動作しません）。 |
| `rdna4-pvscaled=0` | モニターより大きいスケーリングモードなし。 |
| `rdna4-pvfast=0` | 各サイズで、最速ではなく 60 Hz に最も近いリフレッシュレートを使います。 |
| `rdna4-linkup=1` | モードに必要なとき、起動ディスプレイの DisplayPort リンクをモニターの最大（HBR3）までトレーニングします（2560x1440 の 200 Hz と 240 Hz 用）。`2`：ファームウェアが低下した状態で残したリンクも起動時に対象にします（デフォルトはオフ）。 |
| `rdna4-qhd2=<1-3>` | 2 台目の 2560x1440 DisplayPort モニターを 60 Hz より上で使います：1 は 144 Hz まで、2 は 165 Hz まで、3 はリンクが対応する上限まで（デフォルトはオフ）。 |
| `rdna4-dmubload=0`、`rdna4-dcninit=0`、`rdna4-coldboot=1` | kext 独自ではなくファームウェア側のディスプレイファームウェアを使用。ディスプレイエンジンをゼロから起動せず、ファームウェアが残した状態のまま使用。リセットしたカードからの本当のコールドスタート。 |
| `rdna4-dispclk=<MHz>`、`rdna4-dcfclk=<MHz>`、`rdna4-uclk=<MHz>`、`rdna4-fclk=<MHz>` | 電源管理ファームウェアに要求するクロックの最低値（`rdna4-dispclk=0`：クロックには手を付けず、4K なし）。 |
| `rdna4-vmshared=<0-2>`、`rdna4-hang=0` | コンピュートジョブの実行場所（2、デフォルト：プールからアプリごとに 1 つのアドレス空間。1：共有カーネルキュー 2 本とアドレス空間 8 つ）。ハングしたジョブからの回復をオフ。 |
| `rdna4-trap=0` | シェーダーのトラップハンドラーなし。持っていないメモリを読み書きするシェーダーや終わらないシェーダーが、再起動までグラフィックスリングを止める。 |
| `rdna4-client-policy=root` | コンピュートランタイムのクライアントを root のみに限定します。デフォルトではログイン中のユーザーと WindowServer（ネイティブ Metal デバイスのアプリ）も対象ですが、独自の GPU アドレス空間内（`rdna4-vm=1`）に限られ、ディスプレイ・センサー・電源関連の呼び出しは使えません。 |
| `rdna4-nativews=0`、`rdna4-nativeheld=0` | 準仮想化 GPU 使用時：WindowServer に Apple の Metal プラグインを使用（デフォルトは 3：ドライバー独自のもの）。WindowServer の描画先を VRAM に保持しない。 |
| `rdna4-cursor=1` | 準仮想化 GPU なしでのハードウェアカーソル（Apple のフレームバッファドライバー経由）。 |
| `rdna4-trace=1` | Apple のフレームバッファドライバーがこちらのドライバーに出すすべてのリクエストをログに記録します。 |
| `rdna4-gputimeline=1` | 各グラフィックスおよび Vulkan サブミッションの実行時刻を記録します（`sysctl debug.rdna4_gputimeline` でも可。`tools/rig/gpu-timeline.py` で読み取ります）。 |
| `rdna4-pcidiag=1` | ドライバーのアタッチ前後のカードの PCI 状態をログに記録します。 |
| `-rdna4dbg` | このプラグイン向けの Lilu のデバッグログ（Lilu の DEBUG ビルド）。 |

診断用・実験用の引数（`rdna4-modedump`、`rdna4-dmubping`、`rdna4-dmubhist`、`rdna4-dmubver`、`rdna4-smuping`、`rdna4-ihdump`、`rdna4-ih`、`rdna4-pspdump`、`rdna4-dptrain`、`rdna4-wakediff`、`rdna4-clocks`、`rdna4-coldprobe`、`rdna4-lutbypass`、`rdna4-8bpc`、`rdna4-keepbpc`、`rdna4-pm`、`rdna4-sleeptest`、`rdna4-gfx*`、`rdna4-vm-*`、`rdna4-cursor*`、`rdna4-pvgpu-class`、`rdna4-pvgpu-match`、`rdna4-accelcensus`、`rdna4-dscboot`、`rdna4-flip`、`rdna4-vbl`、`rdna4-faultpage`、`rdna4-sleepkeep`、`rdna4-sleepabort`、`rdna4-steptrace`、`rdna4-ndrvdelay`、`rdna4-kextpoll`、`rdna4-jpegprobe`、`rdna4-vpanub`、`rdna4-vrambench`、`rdna4-vrrprobe`、`rdna4-nativeapps` など）は、`src/` 内の使用箇所と `docs/`（[docs/index.md](../index.md)）で説明しています。

## 仕組み

macOS ドライバーのないカードでは、macOS は Apple の汎用 `IONDRVFramebuffer` とそのブート NDRV でファームウェアのフレームバッファを駆動します。この NDRV は 1 つのモードしか知らず、モニターについても何も知りません。このドライバーが NDRV に出すリクエストは、すべて `IONDRVFramebuffer::doDriverIO` を通ります。

1. **フック**（`src/kext/common/plugin.cpp`）：Lilu が `doDriverIO` をルーティングし、Navi 48 カード上のフレームバッファには kext が応答し、それ以外は Apple のコードが処理します。（単体の `IOFramebuffer` kext はロードできません。そのフレームワークはシステムのカーネルコレクションにあり、OpenCore が注入するのはブートコレクションのほうで、さらに Tahoe ではアドホック署名の kext に対して `/Library/Extensions` が閉じられているためです。）
2. **デバイス**（`src/kext/display/device.cpp`）：BAR5 レジスタ、VBIOS、IP discovery、ファームウェアが点灯させたパイプ、モニターの EDID、モードテーブル。
3. **応答**（`src/kext/display/ndrv.cpp`）：モード、タイミング、接続状態、EDID、ディスプレイ電源には kext の状態から応答します。IOFramebuffer 側（モードのキャッシュ、コンソール、電源管理）は Apple のコードが引き続き担当します。
4. **ディスプレイ**：モード切り替え、追加パイプ、リンクトレーニング、スリープはディスプレイエンジンに送られます。その多くはディスプレイマイクロコントローラー（DMUB）のコマンド経由で、`amdgpu` と同じ方法で行います（`src/kext/display/modeset.cpp`、`src/kext/display/pipe2/pipe2.cpp`、`src/kext/io/dp/dptrain.cpp`）。
5. **コンピュート**（`src/kext/compute/compute.cpp`、`src/kext/compute/runtime.cpp`）：PSP がファームウェアを読み込み、続いて SMU、グラフィックスエンジンとコンピュートエンジン、コピーエンジン、GPU のページテーブルが立ち上がります。
6. **Metal**（`make PVGPU=1`）：デフォルトでは kext が独自のアクセラレーター（`src/kext/accel/rdna4accel.cpp`、`src/kext/accel/ioaccel_thunks.S`）を公開し、Metal にその Metal ドライバーバンドルの名前を伝えます。WindowServer とアプリはその上で動作し、コマンドストリームは kext のランタイム（`src/kext/compute/n48nkext.cpp`）経由でサブミットされ、シェーダーは `air2amdgpu` によって AIR から変換されます。`rdna4-accel=0 rdna4-pvgpu=1` の場合は、kext が代わりに Apple の `AppleParavirtGPU` のホスト役を務め（`src/kext/pvgpu/pvgpu.cpp`）、そのコマンドストリームをカード上で実行します。どちらの場合も、ディスプレイのスキャンアウトはカードのディスプレイエンジンが行います（`src/kext/pvgpu/pvscanout.hpp`）。

各レイヤーが取得した情報はレジストリに公開され（`AtomBIOS,*`、`Discovery,*`、`Pipe,*`、`Modes,Count`、`VRAM,TotalMB` など）、`ioreg` で確認できます。

## コンピュートランタイム

`rdna4-compute=7` の場合、kext は `RDNA4ComputeService` を公開し、root で実行したプログラムは clang でビルドした gfx1201 カーネルをそのまま実行できます（`clang -target amdgcn-amd-amdhsa -mcpu=gfx1201` の後に `ld.lld -shared`）：

```sh
sudo rdna4-run info                   # ステージ、ヒープ、クライアントのアドレス空間
sudo rdna4-run selftest               # LDS とバリアを使うカーネル、全結果を検証
sudo rdna4-run bench                  # 転送、VRAM 帯域、SGEMM と WMMA を CPU と比較
sudo rdna4-run sensors                # 温度、電力、クロック
sudo rdna4-run load k.hsaco my_kernel # コードオブジェクトを読み込み、カーネルの情報を表示
```

C からは `src/gpubundle/include/librdna4.h` を使います：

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

カーネルには kernarg と、ワークグループあたり最大 64 KiB の LDS、レーンあたり最大 16 KiB のスクラッチメモリが渡されます。ディスパッチポインターやキューポインターを要求するカーネルはロード時に拒否され、その理由がカーネルログに出力されます。

## ビルド

サブモジュールごとクローンしてください（`git clone --recursive`、または `git submodule update --init`。サブモジュールは `lib/` にあります）。

```sh
tools/build/fetch-linux.sh      # 初回のみ：kext のビルドに使う Linux の一部（lib/linux、スパース）
tools/build/fetch-firmware.sh   # 初回のみ：コンピュート初期化用の AMD ファームウェア（両チップ分）を lib/linux-firmware/amdgpu/ に取得
make                            # kext とプログラム（x86_64、macOS 11 以降）
make PVGPU=1                    # Metal パス：デフォルトはドライバー独自の Metal ドライバー（OpenGL、MoltenVK 経由の Vulkan）、rdna4-pvgpu=1 で準仮想化
make PVGPU=1 metal-helper       # そのためのシェーダートランスレーター
make mesa && make vkcube        # RADV と Khronos の vkcube
make metal-driver               # AMDRadeonRDNA4MTLDriver.bundle：librdna4、RADV、ヘルパーを含む Metal ドライバー
make package                    # AMDRadeonRDNA4-<version>.pkg と .dmg：kext、バンドル、そのデーモンをまとめたインストーラー
make package GADGET=0           # 同上、ただし Xcode が必要なメニューバーアプリを除く
make CONFIG=DEBUG               # 最適化なし、DEBUG を定義
make test                       # ホスト側テスト：パーサー、EDID フィクスチャ、ディスプレイエンジンの計画を Linux のものと比較
make clean                      # make がビルドしたものを削除（make distclean：Build/ 全体）
tools/build/amdxc64.sh          # 任意：lib/wine（スパース）から Proton の amdxc64.dll をビルド。Wine 上の D3D12 ゲームで FSR 4 を使うため
```

成果物は `Build/AMDRadeonRDNA4-<version>-<RELEASE|DEBUG>/` に出力されます（kext、ドライバーバンドル、プログラムを収めた `bin/`）。`make product-dir` でそのディレクトリを表示できます。`Makefile` は macOS 同梱の GNU make 3.81 と BSD make の両方で動作し、`AMDRadeonRDNA4.xcodeproj` はそのフロントエンドです。

Xcode がなくても、その Command Line Tools だけで `make metal-driver` と `make package GADGET=0` を実行できます。その場合は、macOS がアプリ用に備えているコンパイラーがバンドルの Metal ライブラリを作成します（`tools/metal/metalc.m`）。この方法で作成したライブラリには、作成時と同じかそれ以降の macOS が必要です。ほかの人がインストールするものは Xcode でビルドしてください。

**Linux / WSL** では、macOS SDK から作成した [osxcross](https://github.com/tpoechtrager/osxcross) ツールチェーンを使います（kext バンドルには Apple の ld64 が必要です）：`tools/build/build-osxcross.sh`。`make test` に必要なのは clang だけです。

## VM でのテスト

`VMTEST=1` ビルドは QEMU の `vmware-svga` も対象として扱います（レジスタ操作なし、フィクスチャの EDID、モード切り替えで VM のディスプレイがリサイズされます）。[OSX-KVM](https://github.com/kholia/OSX-KVM) のゲスト向けです：

```sh
tools/build/build-osxcross.sh VMTEST=1
tools/vm/vm-opencore.sh --kext "$(make -s product-dir VMTEST=1)"/AMDRadeonRDNA4.kext --lilu ~/kexts/Lilu.kext
```

`emu/` には RX 9070 XT の QEMU モデルがあります（PCI ID、BAR、GOP が残すレジスタ状態、kext がポーリングする部分の動作するエンジン、オプション ROM 内の GOP ドライバー）。これにより、実機向けのビルドが VM 内で自身のコードパスを実行できます：`tools/vm/emu-build.sh` の後に `tools/vm/emu-boot.sh`。QEMU デバイスは GPL-2.0-or-later、GOP ドライバーは BSD-2-Clause-Patent で、リポジトリのその他の部分は BSD-3-Clause です。

## ドキュメント

各ディレクトリとソースファイルの説明：[docs/index.md](../index.md)。準仮想化 GPU の設計メモと計測結果は `docs/m0-pvgpu.md` と `docs/m1-stream.md` に、ネイティブ Metal ドライバーのものは `docs/native-metal-spike.md` にあります。

## 性能

2026-12-27 に、0.6.0 を使い、Resizable BAR を有効にした RX 9070 XT、Ryzen 7 9700X、macOS Tahoe 26.6.2 で測定しました。各値は 3 回の実行の中央値です。

**このプロジェクトのテストでは Apple M5 搭載 Mac を基準にしています**（8 コア GPU、16 GB、macOS 26.5.2）。`test/` の Metal テストはこの Mac でも実行し、カードの結果を Apple 自身のドライバーの結果と照合します。表には比較のためその速度も載せています。一方はデスクトップ用グラフィックスカード、もう一方はプロセッサ内蔵の GPU なので、比べているのは 2 台のマシンであり、2 つのドライバーではありません。

| テスト | RX 9070 XT | Apple M5 |
|---|---|---|
| FP32 の積和演算 | 40 TFLOPS | 3.0 TFLOPS |
| 4 MiB のバッファを読み書きするカーネル | 3230 GB/s | 299 GB/s |
| 256 MiB のバッファを読み書きするカーネル | 575 GB/s | 130 GB/s |
| 4 MiB のバッファのコピー | 2220 GB/s | 300 GB/s |
| 256 MiB のバッファのコピー | 574 GB/s | 133 GB/s |
| 描画呼び出し 1000 回 | 1.11 ms | 0.25 ms |
| 描画呼び出し 10000 回 | 11.2 ms | 0.77 ms |
| 三角形 131072 個のアクセラレーション構造の構築 | 23 ms | 3.9 ms |
| 三角形 131072 個の丘へのレイ, カメラから | 6700 百万本/s | 3950 百万本/s |
| 三角形 131072 個の丘へのレイ, ランダムな方向 | 2080 百万本/s | 2650 百万本/s |
| 散らばった三角形 131072 個へのレイ, カメラから | 878 百万本/s | 1570 百万本/s |
| 散らばった三角形 131072 個へのレイ, ランダムな方向 | 514 百万本/s | 340 百万本/s |
| メッシュのコピー 2000 個へのレイ, カメラから | 1530 百万本/s | 1960 百万本/s |
| メッシュのコピー 2000 個へのレイ, ランダムな方向 | 721 百万本/s | 1040 百万本/s |

転送速度は読み込んだバイト数と書き込んだバイト数の合計です。描画呼び出し、アクセラレーション構造の構築、6 つのレイのテストのうち 4 つでは M5 のほうが高速です。

| カードでのゲーム | 結果 |
|---|---|
| vkQuake (MoltenVK), `timedemo demo1`, 1920x1080 | 139.5 fps |
| vkQuake2, `timedemo` `demo1.dm2`, 5120x2880 | 247 fps |
| OpenMW RTX, Vulkan のパストレーシング、1920x1080、計算は 1280x720 | 118.0 fps |

| MLX: 行列の積 | RX 9070 XT | Apple M5 |
|---|---|---|
| 1024x1024, FP32 | 14.1 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP32 | 25.4 TFLOPS | 2.8 TFLOPS |
| 4096x4096, FP32 | 28.0 TFLOPS | 2.8 TFLOPS |
| 1024x1024, FP16 | 29.7 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP16 | 84.9 TFLOPS | 2.9 TFLOPS |
| 4096x4096, FP16 | 124.1 TFLOPS | 3.1 TFLOPS |

カードでは MLX 0.34.0 を実行しました。M5 では Homebrew がビルドした MLX 0.32.1 を実行しました。これには M5 のニューラルアクセラレータ用カーネルが含まれておらず、それを含むビルドは測定していません。行列の一方または両方が転置されている場合、FP32 はカードで 14〜31 TFLOPS です。

使用したプログラムは `test/metal-bench.m`、`test/ray-bench.m`、`test/mlx-matmul.cpp` です。

## 既知の問題

### モニターとモード

- Tahoe では、起動時に接続されていなかったディスプレイを後から接続しても点灯しません。接続した状態で再起動してください。（`rdna4-accelbare=0` にすると Tahoe より前と同様に未使用ポートを WindowServer に見せます。Tahoe より前ではこれで動作しますが、Tahoe では未試行です。）
- DSC を使わない高速な DisplayPort モードのタイミングを計算できるのは、カードの最初の DisplayPort コネクタに接続したブートディスプレイだけで、3840x2160 までです。ほかのコネクタや、より幅の広いモードでは、kext 自身のテーブルにタイミングがなければ、ディスプレイは低速なモードのままになります。モニター名とログの `modes:` 行を添えた issue があれば追加します。
- Display Stream Compression（DSC。3840x2160 の 120 Hz、144 Hz、240 Hz などのモード向け）は、カードの 1 番目の DisplayPort コネクターに接続した DisplayPort ブートディスプレイで、OpenCore コンソールがそのモードと同じサイズの場合にのみ動作します。接続されているディスプレイがその 1 台だけの場合は、より小さいコンソールでも動作します。2 台目のディスプレイがあると、4K 240 Hz が表示されないことがあります。2 台目のディスプレイでは DSC は動作しません。
- OpenCore コンソールより大きいモードは、DisplayPort ブートディスプレイだけが接続されている場合に限り動作します。HDMI ブートディスプレイは、パッシブ DP++ アダプター経由の 4K モニターを除き、コンソールのサイズのままです。OpenCore の `Resolution` を `Max` に設定すれば、どちらの問題も避けられます。
- DisplayPort MST（デイジーチェーン接続のモニター、MST ハブやドック）には対応していません。
- HDMI 2.1（FRL）には対応していません。HDMI は 600 MHz、3840x2160 60 Hz までです。
- HDR は、EDID が HDR10 に対応する DisplayPort ブートディスプレイでのみ動作し、マスタリングデータはモニター任せです。
- HDMI 経由のオーディオには対応していません。

### グラフィックス、コンピュート、ビデオ

- シェーダーがエンコードしたコマンドを実行すると、実行ごとに 1 回 CPU がカードを待ちます。テッセレーションを使う描画でも、カードがその係数をまだ書き込んでいる間は待ちます。
- 準仮想化モード（`rdna4-accel=0 rdna4-pvgpu=1`）にはレイトレーシング、Metal ヒープ、引数バッファ、間接コマンドバッファがなく、テクスチャはステージあたり最大 16 枚のため、Chrome の WebGL は動作しません。ネイティブドライバー（デフォルト）には、これらすべてがあります。
- カード上の OpenGL には Tahoe 26.6.2 のレンダラーが必要です。それ以外の Tahoe バージョンでは、OpenGL はソフトウェアで動作します。
- すでに実行中のフレームは中断できません。カードがアプリ間でグラフィックス処理を切り替えるのはジョブの合間だけなので、重いゲームによってデスクトップがカクつくことがあります。終わらない描画は約 2 秒間カードを占有したあと打ち切られ、そのアプリに通知されます。
- Chromium や Electron のウインドウに、古い画面の 64 ピクセルのブロックが表示されることがあります（issue #114）。
- ブラウザーのビデオでコマ落ちすることがあります。ディスプレイ 1 台の構成で確認されています（issue #112）。報告者の環境では `rdna4-headvbl=1` で改善しました。
- キーフレームとキーフレームの間でサイズが変わる VP9 や AV1 のストリーム（参照スケーリング）はデコードできません。AV1 の super-resolution も同様です。キーフレームでのサイズ変更には追従します。
- HDCP：保護されたコンテンツ（Apple TV アプリでの購入・レンタル作品、Safari の DRM ストリーム）は再生できません。DisplayPort モニターとのリンクは、モニターが対応していれば HDCP 2.2 または 1.4 で暗号化されます（`rdna4-hdcp=0` で無効化。[docs/hdcp-plan.md](../hdcp-plan.md)）。HDMI では HDCP は使えません。いずれにせよ、FairPlay がドライバー独自のビデオデコードを受け入れる可能性は低いと考えられます（issue #109）。

### マシンとカード

- このカードがファームウェアのプライマリディスプレイになっている必要があります。別の GPU（Intel iGPU など）がプライマリだと、ドライバーのコンピュートと Metal は起動しません。
- 次の場合、メモリクロックは最上位レベルのままになり、アイドル時の消費電力が増えます：ブートディスプレイ以外のディスプレイが 4K で動作しているとき、ブートディスプレイのモードが 600 MHz を超えるとき（4K 144 Hz）、垂直ブランクが 600 us より短いモード（ほとんどの高リフレッシュレートと、リデュースドブランキングの 60 Hz モードの多く）のとき。ディスプレイのスリープ中は解放されます。
- Navi 44 カード（RX 9060 XT、RX 9060）はユーザーのマシンでしか動かしたことがありません。そのうち 1 台では、WindowServer がディスプレイのセットアップ中に停止します（issue #42）。
- Sequoia 15.8.3 の RX 9070 GRE では、Weather.app が開くと同時に終了します（issue #108）。
- VM にパススルーした場合（Proxmox、VFIO）、macOS をシステム終了または再起動した後に VM が再び起動すると、カードが原因でホストがフリーズすることがあります（issue #130）。
- ある RX 9070 XT（Tahoe 26.7.5）では、Resizable BAR が有効だと Metal が起動せず、無効だと 4K ディスプレイがちらつきます。原因はまだわかっていません（issue #201）。

## ライセンス

AMDRadeonRDNA4 は [BSD 3-Clause License](../../LICENSE) のもとで公開されています。Copyright (c) 2026 Sunneva N. Mariu。リリースには、AMD のファームウェアをはじめ、それぞれ独自のライセンスを持つコンポーネントも同梱されており、[docs/licenses.md](../licenses.md) に一覧があります。`emu/` の QEMU デバイスは GPL-2.0-or-later、その GOP ドライバーは BSD-2-Clause-Patent で、どちらもリリースには含まれません。
