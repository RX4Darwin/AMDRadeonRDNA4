<div align="center">

[English](../../README.md) | [Français](README.fr.md) | [Español](README.es.md) | [Português](README.pt-BR.md) | [Deutsch](README.de.md) | [Dansk](README.da.md) | [Svenska](README.sv.md) | [Íslenska](README.is.md) | [Polski](README.pl.md) | [Türkçe](README.tr.md) | [العربية](README.ar.md) | [فارسی](README.fa.md) | [हिन्दी](README.hi.md) | [Русский](README.ru.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [조선말](README.ko-KP.md)

# AMDRadeonRDNA4

macOS için yerel RDNA 4 ekran ve grafik sürücüsü

Desteklenen kartlar:

Radeon RX 9060 | Radeon RX 9060 XT | Radeon RX 9070 | Radeon RX 9070 XT | Radeon RX 9070 GRE | Radeon AI PRO R9700

[![CI](https://img.shields.io/github/actions/workflow/status/RX4Darwin/AMDRadeonRDNA4/ci.yml?branch=next&label=CI)](https://github.com/RX4Darwin/AMDRadeonRDNA4/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/RX4Darwin/AMDRadeonRDNA4?color=yellow)](../../LICENSE)
[![Arch](https://img.shields.io/badge/arch-x86__64-blue)](#desteklenen-kartlar)
[![GPU](https://img.shields.io/badge/GPU-AMD%20Radeon%20RDNA4-red?logo=amd&logoColor=white)](#desteklenen-kartlar)
[![OS](https://img.shields.io/badge/OS-macOS-grey?logo=apple&logoColor=white)](#macos-sürümleri)
[![Issues](https://img.shields.io/github/issues/RX4Darwin/AMDRadeonRDNA4?color=yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/issues)
[![PRs](https://img.shields.io/badge/PRs-welcome-yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/pulls)
[![Release](https://img.shields.io/github/v/release/RX4Darwin/AMDRadeonRDNA4?color=orange)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases/latest)
[![Contributors](https://img.shields.io/github/contributors/RX4Darwin/AMDRadeonRDNA4?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/graphs/contributors)
[![Downloads](https://img.shields.io/github/downloads/RX4Darwin/AMDRadeonRDNA4/total?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases)
[![Stars](https://img.shields.io/github/stars/RX4Darwin/AMDRadeonRDNA4?style=flat)](https://github.com/RX4Darwin/AMDRadeonRDNA4/stargazers)

![Bu Mac Hakkında: macOS Tahoe 26.6.2 üzerinde AMD Radeon RX 9070 XT 16 GB](../images/about-this-mac.webp)

</div>

> Bu bir çeviridir. Geçerli olan İngilizce [README](../../README.md) dosyasıdır.

x86_64 Hackintosh'larda AMD Radeon **RDNA 4** ekran kartları (Navi 48: RX 9070 XT, RX 9070, RX 9070 GRE, Radeon AI PRO R9700;
Navi 44: RX 9060 XT, RX 9060) için bir macOS sürücüsü. OpenCore tarafından enjekte edilen ve MacKernelSDK'ya karşı derlenen bir
**Lilu eklentisidir**; Apple Silicon'da ve Linux/WSL'de çapraz derlenebilir.

macOS'te RDNA 3 veya RDNA 4 için sürücü yoktur: Apple'ın AMD desteği RDNA 2'de biter ve bir RDNA 2 sürücüsü kimlik taklidiyle
(spoofing) Navi 48'e uydurulamaz (Navi 48'in komut akışları başka bir mimariye aittir). AMDRadeonRDNA4 kartı doğrudan kendisi yönetir:

- **Ekranlar**: DisplayPort ve HDMI üzerinden dörde kadar ekran; monitörün modları, mod değiştirme, çalışırken takma (hot-plug),
  ekran uykusu ve sistem uykusu. Ekran denetleyicisini (DCN 4.01) kext, `amdgpu`'nun display core'unu örnek alarak programlar.
- Masaüstü ve uygulamalar için **Metal, OpenGL ve Vulkan**: sürücü, kendi hızlandırıcısı üzerinde çalışan, kart için kendi Metal
  sürücüsünü taşır; böylece WindowServer birleştirmeyi (compositing) kartta yapar ve Metal, OpenGL ve Vulkan uygulamaları (MoltenVK
  üzerinden) kartta çizer — varsayılan olarak, sanal GPU olmadan (`make PVGPU=1` ile derleyin). macOS'in paravirtual GPU sürücüsü
  alternatif olarak korunur (`rdna4-accel=0 rdna4-pvgpu=1`).
- **Hesaplama (compute)**: GFX12 komut işlemcisi, halkaları (ring), bellek yönetimi ve gfx1201 kernel'leri için bir hesaplama
  çalışma zamanı (runtime), sıfırdan yazıldı.

Sürümler ve her birinin neyi değiştirdiği [CHANGELOG.md](../../CHANGELOG.md) dosyasında; dallar, sürüm numaraları ve yayınlar
[CONTRIBUTING.md](../../CONTRIBUTING.md) dosyasındadır. Ekim 2026'ya kadar sürücünün adı RDNA4FB idi ve eski log dosyaları bu adı
taşır.

## Desteklenen kartlar

| Kart | Çip | PCI kimliği (revizyon) | Durum |
|---|---|---|---|
| <sub>Radeon RX 9070 XT</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC0`)</sub> | <sub>**Destekleniyor.** Her şeyin geliştirildiği ve test edildiği kart.</sub> |
| <sub>Radeon RX 9070</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC3`)</sub> | <sub>**Destekleniyor, kullanıcılar çalıştırıyor.** Masaüstü sürücünün kendi hızlandırıcısında, Metal ve OpenGL ile: Sequoia 15.8.2'de üç 4K ekranla (bir katkıda bulunan, PR 45, 61, 119, 125), Tahoe 26.7.3'te iki DisplayPort ekranı ve 240 Hz'de bir 5K ekranla (issue #106, #124).</sub> |
| <sub>Radeon RX 9070 GRE</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC2`)</sub> | <sub>**Destekleniyor, kullanıcılar çalıştırıyor.** Tahoe 26.7.2 altında `0xC2` revizyonlu bir kartta masaüstü 0.4.0'dan itibaren Metal ile kartta birleştiriliyor (issue #10); Sequoia 15.8.3 altında hızlandırılmış masaüstü 0.5.4 ile çalışıyor, burada Weather.app bir Metal Performance Shaders kernel'ini derlerken sonlanıyor (abort) (issue #108, açık). 48 hesaplama birimi bildirilir.</sub> |
| <sub>Radeon AI PRO R9700</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7551`</sub> | <sub>**Destekleniyor, bir katkıda bulunan çalıştırıyor.** Bir Proxmox sanal makinesinde Sequoia 15.8.1'e passthrough ile aktarıldı: sürücünün kendi hızlandırıcısında 3440x1440'ta masaüstü, Metal oyunları, mod değişimleri ve kendi yenileme hızında önyükleme ekranı (PR 46-49, 55, 56). Kısa dikey boşluklar (vertical blank) için bellek saat hızının sabit tutulması ve sanal makineler için GFXOFF koruması PR 54'te (açık). Henüz doğrudan donanım üzerinde (bare metal) çalıştırılmadı.</sub> |
| <sub>Radeon RX 9060 XT</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590` (`0xC0`)</sub> | <sub>**Deneysel: yalnızca kullanıcılar çalıştırdı.** Bir RX 9060 XT 8 GB üzerinde (Tahoe 26.6.2, iki HDMI ekran, issue #34) başlatma (bring-up) baştan sona çalışıyor ve WindowServer kartta birleştirme yapıyor: Liquid Glass, Metal, 144 ve 240 Hz'de HDMI. Intel iGPU'lu bir makinedeki bir RX 9060 XT 16 GB üzerinde (Tahoe 26.7.2, issue #42) başlatma tamamlanıyor, ancak WindowServer ekranları kurarken sonlanıyor (açık). Başka bir kullanıcının RX 9060 XT'si bir MSI MP243X'i DisplayPort üzerinden 75 ve 100 Hz'de sürüyor (Tahoe 26.7.4, issue #127). Başka bir RX 9060 XT 16 GB, 0.5.11 ile hızlandırmalı çalışıyor (issue #162). Kext kartın kendi bellenim setini taşır (PSP 14.0.2, SMU 14.0.2, SDMA 7.0.0, GC 12.0.0); set, kartın bildirdiği GC sürümüne göre seçilir. Linux altında bir RX 9060 XT 16 GB üzerinde ölçüldü: RX 9070 XT ile aynı register tabanları ve `GB_ADDR_CONFIG`, 2 shader motoru ve 32 hesaplama birimi; VBIOS'undaki ekran yolları (iki DisplayPort, bir HDMI) host testlerince ayrıştırıldı ve kext'in üçgen ve renkli üçgen akışları doğru çiziyor; kext ayrıca o kartın VBIOS'u ve bellenimiyle emülatörde her başlatma aşamasından geçiyor (PR 17). Kext, projenin kendi içinde bir Navi 44 kartında çalıştırılmadı.</sub> |
| <sub>Radeon RX 9060</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590`</sub> | <sub>RX 9060 XT gibi, test edilmedi; şimdilik RX 9060 XT olarak adlandırılır ve sayılır (32 hesaplama birimi).</sub> |

Kartlar arasında farklı olan her şey (VRAM boyutu, shader motorları, ekran yolları, hesaplama havuzunun yeri) varsayılmaz, karttan
okunur (`src/kext/amdgpu/sku.hpp` yalnızca adları ve hesaplama birimi sayılarını tutar). Her iki set de `lib/linux-firmware/amdgpu/` içindeyse tek
bir kext iki çipin bellenimini de taşır (`tools/build/fetch-firmware.sh` ikisini de indirir); setini derlemenin içermediği bir kart,
bunu belirten bir mesajla bellenim aşamasında durur.

Linux altında bir RX 9060 XT'de ekran motorunun register'larını art arda okumak (`tools/linux/linux-capture.sh`) makineyi
`ODM_MEM_PWR_CTRL2`'de dondurdu; kext bu register'ı hiç okumaz, ayrıntılar `docs/emu-linux.md` dosyasında.

## macOS sürümleri

| macOS | Durum |
|---|---|
| <sub>macOS 27 (x86_64 çekirdeği, ör. Liberator)</sub> | <sub>**Henüz çalıştırılmadı**. Kext Darwin 26'yı kabul eder; Lilu'nun kendisi, onu destekleyen bir Lilu sürümü çıkana kadar orada `-lilubetaall` gerektirir.</sub> |
| <sub>**Tahoe 26.6.2**</sub> | <sub>**Test edildi**: ana test sistemi. *Özellikler* altındaki her şey, Metal, OpenGL ve Vulkan dahil, burada çalışır.</sub> |
| <sub>Tahoe 26.7.2 - 26.7.5</sub> | <sub>**Kullanıcılar bildirdi**: sürücünün hızlandırıcısında masaüstü; RX 9070 XT'lerde (26.7.3, issue #23 ve #40 ve bir katkıda bulunanın PR'ları), bir RX 9070'te (26.7.3, issue #106 ve #124), bir RX 9070 GRE'de (26.7.2, issue #10); bir RX 9060 XT'nin ekranları (26.7.4, issue #127) ve başlatması (26.7.2, issue #42). Burada çalıştırılmadı.</sub> |
| <sub>Tahoe 26.0 - 26.6.1, 26.8 ve sonrası</sub> | <sub>**Test edilmesi gerekiyor.** Ekranlar ve hesaplama 26.6.2'deki gibi çalışmalı. Kartta OpenGL, Tahoe 26.6.2'nin renderer'ını gerektirir (kext onu yüklenirken yamalar; diğer her sürüm yazılımda kalır) ve sürücünün IOSurface araması 26.6.2'nin IOSurface iç yapısını izler.</sub> |
| <sub>**Sequoia 15.8.2**</sub> | <sub>Bir katkıda bulunan (Jan Claußen) tarafından bir RX 9070'te **test edildi**: sürücünün kendi hızlandırıcısında üç 4K ekranla masaüstü (ikisi pasif DP++ adaptörlerinin arkasında), hot-plug ve sürücünün Metal aygıtında OpenGL pencereleri (kitty); GL uygulamaları için kare zamanlaması (frame pacing) (Mixxx), video duvar kâğıdı ve donanım video (PR 45). Sistem uykusu o makinede kullanılamıyor (`rdna4-syssleep=0`).</sub> |
| <sub>Sequoia 15.8.1, 15.8.3</sub> | <sub>**Kullanıcılar bildirdi**: bir Proxmox sanal makinesinde 15.8.1'e passthrough ile aktarılan bir AI PRO R9700 (bir katkıda bulunan, PR 46-49, 54-56) ve 15.8.3'te bir RX 9070 GRE (issue #108), ikisinde de masaüstü sürücünün hızlandırıcısında. Burada çalıştırılmadı.</sub> |
| <sub>Sequoia 15.0 - 15.7</sub> | <sub>**Test edilmesi gerekiyor.**</sub> |
| <sub>Sonoma 14, Ventura 13, Monterey 12</sub> | <sub>**Test edilmesi gerekiyor.** Kext macOS 11 ve sonrası için derlenir, ancak bunlarda hiçbir kısmı çalıştırılmadı.</sub> |
| <sub>**Big Sur 11.6.6 / 11.7.10**</sub> | <sub>Ekranlar (iki ekran, mod değiştirme, hot-plug, ekran uykusu) ve hesaplama için Ekim 2026'ya kadar **test edildi**. Metal ve sürücünün hızlandırıcısı orada hiç çalıştırılmadı.</sub> |

macOS 26'da Lilu **1.7.1 veya daha yenisi** gerekir (daha eski Lilu orada kendini kapatır).

## Özellikler

### Ekranlar

- Bellenimin (GOP) açtığı ekran, titreme ya da sıfırlama olmadan devralınır: EDID'si DisplayPort AUX veya HDMI DDC üzerinden
  okunur, modları macOS'e sunulur, monitör Sistem Ayarları'nda adıyla görünür.
- DisplayPort ve HDMI üzerinde, monitörün EDID modlarından **mod değiştirme**: HDMI 600 MHz'e kadar (HDMI 2.0, scrambling ile,
  SCDC bildiren monitörler için), DisplayPort'ta bellenimin eğittiğinin üzerindeki modlar için bağlantıyı kext yeniden eğitir (144
  Hz'de 2560x1440, 60 Hz'de 3840x2160). Yüksek yenileme hızları (120 ve 144 Hz'de 1920x1080). Kartın ilk DisplayPort
  konektöründeki açılış ekranı için kext, 3840x2160'a ve 1080 MHz piksel saatine kadar her modda ekran motorunun zamanlamalarını
  kendisi hesaplar.
- **Birden çok ekran**: önyükleme ekranının yanında üçe kadar (`rdna4-heads`), ikisi aynı anda test edildi. Kext ek pipe'ları
  kendisi açar; register dizileri Linux'un kendi DCN 4.01 kodundan üretilir: iki HDMI konnektöründen herhangi birinde HDMI, kext'in
  kendi bağlantı eğitimiyle (link training) DisplayPort (`rdna4-head2dp=1`), pasif DP++ adaptörlerinin arkasında HDMI monitörler.
- İkinci ekranın **hot-plug**'ı: çıkarıldığında macOS'te çevrimdışı olur, takıldığında yeniden açılır; diğer HDMI konnektörüne
  taşındığında da. Tahoe'da ekranın önyüklemede bağlı olması gerekir ([Bilinen sorunlar](#bilinen-sorunlar)).
- Monitörden büyük **HiDPI ve ölçekli modlar** (4K bir monitörde “2560 x 1440 gibi görünür”), kartta ölçeklenir.
- Her ekranda **donanım imleci**, HiDPI dahil (WindowServer bu durumda işaretçi hareket ederken hiçbir şeyi yeniden çizmez).
- Bunu destekleyen DisplayPort monitörlerde **değişken yenileme hızı (FreeSync)** (test düzeneğindeki iki monitörde 48-144 Hz),
  monitörün en yüksek yenileme hızlarında, HDR açıkken de.
- EDID'si HDR10 kabul eden bir DisplayPort önyükleme ekranında **HDR**: macOS bunu Ekranlar'da sunar ve monitör HDR meta verisini
  (PQ) ve BT.2020'yi bileşen başına 10 bit olarak alır; HiDPI “gibi görünür” boyutlarında da (60 Hz'de ve monitörün en yüksek
  yenileme hızında: iki kat boyutta çizilip küçültülür, keskin). Monitörün 4K'sının altındaki bir boyutta HDR, monitörün aynı
  yenileme hızındaki 4K modunda, büyütülerek çalışır (daha yumuşak).
- **DisplayPort üzerinden ses**: her DisplayPort ekranı, kendi EDID'sinden kurulan bir ses çıkışıdır; Apple'ın kendi GPU ses
  sürücüsü üzerinden.
- **Ekran uykusu ve sistem uykusu**: ekranlar uyur ve uyanır; sistem uyur ve uyanır, bir tuşa basıldıktan birkaç saniye sonra
  masaüstü her ekrana geri gelir (kart, güç kaybından sonra sıfırdan yeniden başlatılır).
- **Soğuk başlatma**: ekran motoru kext'in kendi ekran bellenimiyle başlatılıp sıfırdan açılabilir, kart sıfırlandıktan sonra bile
  (`rdna4-dmubload`, `rdna4-dcninit`, `rdna4-coldboot`).

### Metal

Sürücünün kart için kendi Metal sürücüsü vardır: Apple'ın Metal.framework'ünün yüklediği, sürücünün kendi hızlandırıcısı ve komut
gönderimi üzerinde çalışan bir Metal eklentisi (`AMDRadeonRDNA4MTLDriver.bundle`) — yerel Metal, sanal GPU yok. WindowServer ve
uygulamalar varsayılan olarak onu kullanır (`src/kext/common/trial.cpp`; `rdna4-accel`, `rdna4-nativews`). Shader'lar Apple'ın AIR biçiminde
gelir ve bir yardımcı program tarafından gfx1201'e çevrilir (`src/gpubundle/helpers/air2amdgpu/air2amdgpu.cpp`, LLVM).

- Masaüstü: WindowServer kartta birleştirme yapar, görüntüyü kartın ekran motoru tarar (scanout). Giriş penceresi, Dock, bulanık
  camıyla Liquid Glass, uygulama pencereleri, hareketli duvar kâğıtları.
- Hesaplama (dolaylı dispatch'ler de) ve blit'ler; her biçimde çizimler (indeksli, instanced, dolaylı, primitive
  restart), vertex tanımlayıcıları (dinamik stride'lar da), sekize kadar renk eki (color attachment), harmanlama
  (dual-source blending de), derinlik ve stencil testleri, 2x, 4x ve 8x çoklu örnekleme, sRGB, mip seviyeli dokular,
  doku görünümleri ve dizileri, 3D dokular, IOSurface'ler.
- **Işın izleme**: hızlandırma yapıları (üçgenler, sınırlayıcı kutular, eğriler ve instance'lar), shader'larda ışın sorguları
  (ray query) ve kesişim fonksiyonları, kartın ışın hızlandırıcılarında — MetalQuake'in ışın izlemeli gölgeleri.
- 3D oyunlar: 4K ekranda HDR ile saniyede yaklaşık 160 karede MetalQuake.
- Mesh ve object shader'ları, tessellation, fonksiyon işaretçileri, dinamik kitaplıklar, binary archive'lar, dolaylı
  komut arabellekleri (CPU'nun veya bir shader'ın kodladığı), occlusion query'ler, raster order group'lar, placement
  heap'ler, 8x MSAA, BC sıkıştırmalı dokular ve GPU zaman damgaları.
- Safari ve Chrome'da WebGL (Safari'nin sandbox'lı GPU işleminin bundle'ı yüklemesine `rdna4-webkitgpu` izin verir, varsayılan
  olarak açık).
- `tools/metal/m1/mtlprobe.m` bunu denetler (`mtlprobe all`).

**Apple'ın paravirtual GPU'su** (0.4.0'dan önceki varsayılan; artık `rdna4-accel=0 rdna4-pvgpu=1`) alternatif olarak korunur:
macOS, sanal makinelerinin paravirtual GPU'su için bir Metal sürücüsüyle gelir (`AppleParavirtGPU`) ve `make PVGPU=1` ile kext
kartta onun host'u rolünü oynar (`src/kext/pvgpu/pvgpu.cpp`), Apple'ın komut akışını RX 9070 üzerinde çalıştırır. Bu modda ışın izleme, Metal
heap'leri, argument buffer'lar ve dolaylı komut arabellekleri (indirect command buffer) yoktur ve shader'lara aşama başına en fazla
16 doku verilir; bu yüzden bazı uygulamalar (Chrome'un Dawn üzerinden WebGL'i) onda çalışmaz.

### OpenGL

macOS'in OpenGL 4.1'i Metal üzerinde çalışır (`AppleMetalOpenGLRenderer`), dolayısıyla sürücünün Metal aygıtı üzerinden kartta da
(`rdna4-accelgl`, varsayılan olarak açık); böylece OpenGL programları değiştirilmeden kartta çizer: kitty, Mixxx, Sublime Text.
Yalnızca Tahoe 26.6.2'nin renderer'ı ile (kext onu yüklenirken yamalar).

### Vulkan

- Metal üzerinde **MoltenVK aracılığıyla**: Vulkan uygulamaları ve oyunları her Mac'te olduğu gibi çalışır. Sürücünün
  kendi Metal aygıtında Metal argument buffer'ları vardır, bu yüzden MoltenVK onda değiştirilmeden çalışır; Apple'ın
  paravirtual sürücüsünde (bunlar onda yoktur) `src/gpubundle/vulkan/moltenvk/install.sh` (kullanıcı başına bir kez)
  onları kapatır.
- **RADV**, Mesa'nın Vulkan sürücüsü, macOS için derlenmiş (`make mesa`, `src/gpubundle/vulkan/`): Metal olmadan kartta
  Vulkan, pencerelerde (`VK_EXT_metal_surface`), aynı anda altı programa kadar. Khronos'un loader'ını kullanan
  programlar onu sürücü bundle'ındaki manifest aracılığıyla bulur (aşağıda); `src/gpubundle/vulkan/radv-app.sh`,
  MoltenVK'ya karşı derlenmiş bir uygulamanın RADV üzerinde çalışan bir kopyasını oluşturur.

### Video

Kartın video motoru (VCN 5.0) ve JPEG kod çözücüsü, RADV'nin Vulkan Video'su üzerinden:

- **macOS'in kendi videosu için kod çözme** (VideoToolbox: QuickTime Player, Safari, Fotoğraflar'daki önizlemeler): H.264, HEVC
  (Main, Main 10, HEIC görüntüleri), VP9 (8 ve 10 bit) ve AV1 (8 ve 10 bit), 4K'ya kadar, ayrıca motion JPEG.
- VideoToolbox'ın kendi donanım kodlayıcıları (“Apple H.264 (HW)”, “Apple HEVC (HW)”) ve sürücünün kendi AV1 kodlayıcısı (8 bit
  4:2:0, 1080p'de yaklaşık 500 fps) üzerinden **kodlama**; böylece AVFoundation dışa aktarımları ve donanım kodlaması isteyen
  uygulamalar kartı kullanır. Ekran kayıtları (Ekran Resmi araç çubuğu, QuickTime, `screencapture -v`) da kartta kodlanır.
- `ffmpeg -hwaccel vulkan` RADV üzerinden kartta kod çözer ve kodlar.

Varsayılan olarak açık; `rdna4-vcn=0` video motorunu kapalı bırakır, `rdna4-gva=0` macOS'in kendi videosunu yazılımda tutar.
Ayrıntılar `docs/vcn-plan.md` ve `docs/jpeg-plan.md` dosyalarında.

### Ölçek büyütme ve oyun ayarları

- Kartta **MetalFX**: uzamsal ölçekleyicisi AMD FSR 1 olarak, zamansal ölçekleyicisi AMD FSR 3.1 olarak (Quake II'nin ve
  MetalQuake'in MetalFX ayarları).
- [RDNA4 Gadget](#rdna4-gadget)'ın Tweaks sekmesinde: **Super Resolution** (ekran boyutunun altında çizilen oyunlar için FSR 1, bir
  render ölçeğiyle), **Anti-Lag** (bunu yerleşik olarak içeren Vulkan oyunları için Anti-Lag 2).

### Zamanlama

Her uygulamanın grafik işi kendine ait bir donanım kuyruğuna gider ve kartın MES bellenimi tarafından zamanlanır (`rdna4-mes`,
varsayılan olarak açık; `rdna4-mes=0` eskisi gibi her uygulamayı tek grafik halkasına koyar). WindowServer'ın kuyruğu kısa tutulur
(`rdna4-mesdepth=1`), böylece bir uygulamanın karesi WindowServer'ın birkaç karesinin arkasında beklemez. Bir Vulkan (RADV)
uygulaması grafik halkasında aynı anda yalnızca bir gönderim (submission) tutar (`rdna4-n48ndepth=1`), böylece masaüstü bir oyunun
kuyruğunun arkasında beklemez; `sudo sysctl debug.rdna4_n48nmes=1` (veya `rdna4-n48nmes`) bunun yerine Vulkan uygulamalarına deneme
amacıyla kendi MES kuyruklarını verir. `tools/rig/gpu-timeline.py` kartta neyin ne zaman çalıştığını kaydeder.

### Hesaplama

`rdna4-run` ve `librdna4`, root olarak çalışan programlardan kartta gfx1201 kernel'lerini (clang'ın derlediği biçimde) çalıştırır:
VRAM'de arabellekler, DMA aktarımları, 3 boyutlu bir dispatch, her istemci kendi adres alanında. SGEMM 10-12 TFLOPS, matris
birimleri (WMMA) FP16'da 99 TFLOPS. Aşağıdaki *Hesaplama çalışma zamanı* bölümüne bakın.

### Makine öğrenimi (MLX)

**Deneysel, 0.5.10'dan beri.** Apple'ın [MLX](https://github.com/ml-explore/mlx) kitaplığı, Metal arka ucu açık olarak x86_64 için
derlendiğinde (`CMakeLists.txt` dosyasında tek satır), sürücünün Metal aygıtında çalışır. `test/mlx-ops.cpp` ile denetlenen 72
işlemin hepsi doğru sonuç verir ve rastgele sayılar (`mx.random`) çalışır. 4096x4096 matris çarpımı FP32'de yaklaşık 28 TFLOPS,
kartın matris birimlerinde FP16'da 124 TFLOPS hızında çalışır.

BF16 da matris birimlerini kullanır; denetlenen işlemler arasında nicemlenmiş (quantized) matris çarpımları da vardır. Şimdiye
kadar yalnızca tek tek işlemler denendi, dil modeli gibi eksiksiz bir model denenmedi.

### Güç yönetimi

- Güç yönetimi bellenimi kendi özelliklerini çalıştırır: grafik saat hızı yükü izler (yük altında 3,2 GHz, boştayken yaklaşık
  250 MHz), ekran saat hızları ekranların ihtiyaç duyduğu değerde tutulur.
- Sensörler: sıcaklık, güç, saat hızları ve etkinlik (`rdna4-run sensors`); ayrıca hızlandırıcının `PerformanceStatistics` alanında,
  Apple'ın AMD sürücülerinin kullandığı anahtarlar altında, böylece Etkinlik Monitörü'nün GPU geçmişi, AMD Power Gadget ve iStat
  bunları okur.
- **GFXOFF**: grafik bloğu 100 ms boyunca boşta kaldığında kapanır (görüntü durağanken yaklaşık 3 W daha az; `rdna4-gfxoff=0` bunu
  kapatır), MES uygulamaların kuyruklarını zamanlarken de (`sudo sysctl debug.rdna4_mesgfxoff=0` o durumda bloğu açık tutar). Bir
  uygulama (WindowServer değil) çalışırken blok açık kalır: bir çizimden sonra 250 ms, bir hesaplama dispatch'inden sonra 2 s
  (`debug.rdna4_gfxoff_gfx_ms`, `debug.rdna4_gfxoff_ms`), ve hesaplama işi güç yönetimi belleniminden COMPUTE profilini ister
  (`debug.rdna4_workload`). Bellek saat hızı ekranlar çalışırken de ölçeklenir.
- **Fan denetimi**: kartın kendi eğrisi veya beş noktalı özel bir eğri, sıfır RPM dahil ([RDNA4 Gadget](#rdna4-gadget)).
- Kalıcı ayarlar: `sudo sysctl debug.rdna4_settings="on rdna4-gfxcap=2000"` (NVRAM değişkeni `rdna4-settings`), her önyüklemede
  uygulanır, aynı adlı bir boot-arg önceliklidir; `rdna4-pvcursor`, `rdna4-accelgl`, `rdna4-head2dp`, `rdna4-pvfast`,
  `rdna4-hotplug` ve `rdna4-gfxcap` için. İki dakika dayanamayan bir önyükleme bunları kapatır.

## RDNA4 Gadget

<div align="center">

![RDNA4 Gadget: menü çubuğundaki ölçümler ve Driver, Tweaks, Fans ve Gadget sekmeleri](../images/gadget.gif)

</div>

Kart ve sürücü için bir menü çubuğu uygulaması. Yükleyici `RDNA4Gadget.app` uygulamasını /Applications içine koyar; `make gadget`
onu `src/gadget` içinden derler. macOS 13 veya daha yenisi gerekir.

- **Ölçümler**: menü çubuğunda kartın sıcaklığı ve isterseniz gücü. Tıklandığında en sıcak noktanın sıcaklığını (hotspot), GPU ve
  bellek saat hızlarını, yükü, fanı ve kullanılan video belleğini, son iki dakikanın sıcaklık ve güç grafikleriyle birlikte
  gösterir.
- **Driver**: kurulu sürüm, en son sürümün yanında; yeni bir sürüm çıktığında bildirim gelir. Sürücüyü kurar, günceller ve
  kaldırır: kext, OpenCore'un önyüklendiği EFI'ye konur ve geri dönülebilmesi için eski `config.plist` saklanır. Test derlemeleri
  yalnızca siz isterseniz sunulur.
- **Tweaks**: render ölçeği ve keskinlik ayarıyla Super Resolution (AMD FSR 1), AMD FSR üzerinden MetalFX, Wine altındaki Windows
  oyunları için FSR 4, Anti-Lag ve Anti-Lag 2.
- **Fans**: kartın kendi fan eğrisi veya beş noktalı özel bir eğri ve kart serinken fanın durup durmayacağı (sıfır RPM).
- **Diğer GPU eklentileri**: bir VirtualSMC GPU eklentisi varsa onun SMC anahtarları (`TGDD`, `TG0P`, ...) gösterilir.
- **Diller**: uygulama macOS'in dilini izler; bu README ile aynı 18 dilde.

## Kurulum

0.6.0'dan itibaren yükleyici, EFI bölümü dahil her şeyi yapar:

1. `Kernel → Add` içinde **Lilu 1.7.1 veya daha yenisi** açık olsun; `csr-active-config`, `SecureBootModel` ve BIOS'u
   [OpenCore ayarları](#opencore-ayarları) bölümündeki gibi ayarlayın: yükleyici ilk ikisi için yalnızca uyarır,
   ikisini de değiştirmez. EFI'nizin çalıştığını bildiğiniz bir kopyasını USB bellekte tutun.
2. `AMDRadeonRDNA4-<version>.dmg` dosyasını ve içindeki paketi açın. İmzalı olmadığından macOS ilk seferde onu
   reddeder: **Sistem Ayarları → Gizlilik ve Güvenlik** bölümüne gidip **Yine de Aç**'ı tıklayın. Ya da Terminal'de:
   `sudo installer -pkg AMDRadeonRDNA4-<version>.pkg -target /`.
3. Yükleyici, OpenCore'un başladığı EFI bölümünü bulur, bağlar, kext'i oraya kopyalar, `config.plist` içinde Lilu'dan
   sonra ekler, diğer grafik kext'lerini kapatır ve `boot-args`, `NVRAM → Delete` ile `ResizeAppleGpuBars` değerlerini
   ayarlar. Eski `config.plist` ve kext `EFI/rdna4-backups` içinde kalır. Bunu güvenle yapamazsa (Lilu yoksa, vault
   varsa, OpenCore iki bölümdeyse) nedenini söyler ve hiçbir şeyi değiştirmez.
4. Yeniden başlatın.

### Elle

1. **Lilu 1.7.1 veya daha yenisini** kullanın.
2. `AMDRadeonRDNA4.kext` dosyasını (bir sürümden veya `Build/AMDRadeonRDNA4-<version>-RELEASE/` içinden) `EFI/OC/Kexts/` içine
   kopyalayın ve **Lilu'dan sonra** bir `Kernel → Add` girdisi ekleyin:

   | Anahtar | Değer |
   |-----|-------|
   | `BundlePath` | `AMDRadeonRDNA4.kext` |
   | `ExecutablePath` | `Contents/MacOS/AMDRadeonRDNA4` |
   | `PlistPath` | `Contents/Info.plist` |
   | `Arch` | `x86_64` |
   | `Enabled` | `true` |

   Kod imzalama, SIP değişikliği veya kext onayı gerekmez: OpenCore onu Lilu'nun kendisi gibi önyükleme koleksiyonuna (boot
   collection) enjekte eder.
3. Kartı başka bir şeyin sahiplenmemesi için diğer GPU kext'lerini (WhateverGreen) kapatın.
4. *(İsteğe bağlı)* Kartın tam 2 MiB flash dökümü, `DeviceProperties` içinde GPU'nun PciRoot yolu altında `ATY,bin_image` olarak.
   Bu olmadan sürücü IP discovery'yi VRAM'den, VBIOS'u PCI genişletme ROM'undan okur (ioreg'deki `Discovery,Source` hangisi
   olduğunu gösterir).
5. macOS'in sürücünün kullanıcı alanı bundle'ını yüklemesi için **SIP ve AMFI'yi gevşetin**. Kext ve bundle Apple tarafından değil,
   ad hoc imzalıdır ve bundle `/Library/GPUBundles` içinde bulunur (Metal'in üçüncü taraf bir sürücüyü yüklediği tek yer); bu yüzden
   iki taviz gerekir — karşılaştırılabilir her sürücünün (nullmoth'un NVIDIA sürücüsü dahil) ihtiyaç duyduğu tavizlerin aynısı:
   - `csr-active-config` içinde **Filesystem Protections kapalı** (bit `0x2`). WindowServer gibi bir Apple platform ikili dosyası,
     bunlar açıkken Apple'a ait olmayan bir kütüphaneyi belleğe eşlemez (map) ve `amfi_get_out_of_my_way`'in etkili olmasını sağlayan
     da budur; kext tarafından aşılamaz (Tahoe 26.6.2'de kapsamlı biçimde test edildi). Bir Hackintosh zaten kext imzalama kapalı
     çalışır (bit `0x1`), bu yüzden olağan minimum `csr-active-config = 03000000`'dır (nullmoth'un sürücüsü daha gevşek olan
     `0A430000`'ı kullanır).
   - Ad hoc imzaların kabul edilmesi için **AMFI gevşetilmiş**, şunlardan biri:
     - `boot-args` içinde `amfi_get_out_of_my_way=0x1` (en basiti, ana test sisteminin kullandığı) veya
     - [`AMFIPass.kext`](https://github.com/dortania/OpenCore-Legacy-Patcher/blob/main/payloads/Kexts/Acidanthera/AMFIPass-v1.4.1-RELEASE.zip)
       `Kernel → Add` içinde Lilu'dan sonra — AMFI'nin kütüphane doğrulamasını (library validation) sistemin geri kalanı için açık
       bırakır. Kext derlemesinin tanıdığından daha yeni bir macOS'te (Tahoe, v1.4.1 ile bunu gerektirir) `boot-args`'a
       `-amfipassbeta` ekleyin.
6. Kullanıcı alanı sürücüsünü (Metal, OpenGL, Vulkan) kext ile **aynı sürümün** `AMDRadeonRDNA4-<version>.pkg`
   paketinden, **Özelleştir** altında **Kernel extension** işaretini kaldırarak kurun ve yeniden başlatın. Neleri
   kurduğu: [Metal, OpenGL ve Vulkan](#metal-opengl-ve-vulkan).

Test ederken EFI'nizin çalıştığı bilinen bir kopyasını bir USB bellekte tutun. `rdna4-off=1` eklentiyi, `-liluoff` ise tüm Lilu
eklentilerini kapatır; macOS bu durumda kendi standart framebuffer'ı ile çalışır.

### OpenCore ayarları

**Önce macOS'i kurun**, kext devre dışıyken veya `rdna4-off=1` ile. macOS yükleyicisinde ve macOS Kurtarma'da paketteki Metal
sürücüsü yoktur. Ardından kext'i etkinleştirin ve paketi kurun.

| Ayar | Değer | Neden |
|---|---|---|
| Lilu | 1.7.1 veya daha yenisi, `Kernel → Add` içinde bu kext'ten önce | Daha eski Lilu macOS 26'da kendini kapatır |
| Diğer GPU kext'leri | WhateverGreen, NootRX ve bu sürücünün eski kopyaları devre dışı, boot-arg'ları kaldırılmış | Kartı yalnızca bir sürücü sahiplenebilir |
| `Misc → Security → SecureBootModel` | `Disabled` | Apple Secure Boot, Apple'ın imzalamadığı kext'leri reddeder |
| `csr-active-config` | `03000000` veya daha gevşek | Bit `0x2`, WindowServer'ın Metal sürücüsünü yüklemesine izin verir |
| `boot-args` | `amfi_get_out_of_my_way=0x1` (veya AMFIPass), eski `rdna4-*` seçenekleri yok | Varsayılanlar hiçbir sürücü seçeneği gerektirmez |
| `NVRAM → Delete → 7C436110-AB2A-4BBB-A880-FE41995C9F82` | `boot-args` ve `csr-active-config` listelenmeli | Aksi halde OpenCore kayıtlı değeri tutar ve `ignored, exists` loglar |
| BIOS | Above 4G Decoding açık, CSM kapalı | Kartın aperture'ları bunu gerektirir |
| Resizable BAR | BIOS'ta açık veya kapalı. Açıksa `Booter → Quirks → ResizeAppleGpuBars` = macOS 26.5, 26.6 ve 26.7.3'te `-1` (16 GiB'ın tamamı), diğerlerinde `10` (1 GiB); `0` 256 MiB verir | Apple'ın PCI sürücüsü bir BAR'ı 1 GiB ile sınırlar; kext bu sınırı macOS 26.5, 26.6 ve 26.7.3'te kaldırır (`rdna4-rebar=0` sınırı bırakır). Diğer sürümlerde Resizable BAR açıkken `-1` ile masaüstü gelmez. Tam BAR ile yükleme (upload) arabellekleri VRAM'de bulunur. 256 MiB, 1 GiB ve 16 GiB test edildi |
| USB | Bir port haritası (Tahoe'da USBToolBox 1.2.0 veya daha yenisi) | Port haritası olmadan klavye ve fare hiç çalışmayabilir |
| Sistem uykusu | USB makineyi uyandırmıyorsa: USBWakeFixup ve anakartınızın GPE'si için bir `SSDT-USBW` | Bazı anakartlar USB'yi kimsenin sahiplenmediği bir GPE üzerinden uyandırır (ana test sisteminde GPE 8) |

`tools/package/efi.sh` (sürücü bundle'ının `Contents/Resources` klasöründe de bulunur) yükleyicinin çalıştırdığı
betiktir. OpenCore'un başladığı EFI bölümünü bulup bağlar, bu tablonun kext, boot-args, `NVRAM → Delete` ve
`ResizeAppleGpuBars` kısımlarını ona uygular ve bir yedek tutar; `--efi /Volumes/EFI` bunun yerine bağlanmış bir
EFI'yi belirtir. SIP ve Secure Boot durumunu değiştirmeden bildirir. Yine de USB kopyanızı saklayın ve önce
`--dry-run` ile deneyin:

```bash
sudo sh tools/package/efi.sh install --kext AMDRadeonRDNA4.kext --dry-run
```

Bir yapılandırmayı değiştirmeden denetleyin:

```bash
sudo sh tools/package/efi.sh check
```

Son kurulumdan önceki `config.plist` ve kext'e geri dönün:

```bash
sudo sh tools/package/efi.sh remove
```

### 0.3.3'ten güncelleme

0.4.0 boot-arg gerektirmez: 0.3'ün istedikleri yerleşiktir ve masaüstü artık Apple'ın paravirtual GPU'su değil, sürücünün kendi
hızlandırıcısıdır (`rdna4-accel=4`). `config.plist` içindeki `boot-args`'tan (`NVRAM → Add → 7C436110-AB2A-4BBB-A880-FE41995C9F82`)
**0.3'ten kalan sürücü boot-arg'larını kaldırın** ve yeni değerin kullanılması için `boot-args`'ı o GUID'in `NVRAM → Delete`
listesinde tutun (veya NVRAM'i sıfırlayın). Özellikle:

- `rdna4-pvgpu=1`: bırakılırsa Apple'ın paravirtual GPU'sunu yerel masaüstünün yanında başlatır.
- `rdna4-compute=7`, `rdna4-gfx=2`, `rdna4-vm=1`, `rdna4-vmshared=…`, `rdna4-pvgpu-disp=…`, `rdna4-pvgpu-delay=…`, `rdna4-pvfast=1`,
  `rdna4-pvgl=…`, `rdna4-accel=4`, `rdna4-nativews=…`, `rdna4-dmubload=1`, `rdna4-dcninit=1`, `rdna4-head2dp=1`,
  `rdna4-syssleep=1`: artık varsayılan.

Yalnızca bir varsayılanı bilerek değiştiren boot-arg'ları ([Önyükleme argümanları](#önyükleme-argümanları)) ve sürücüye ait
olmayanları (`amfi_get_out_of_my_way=0x1`, Lilu'nunkiler) tutun. Ardından aynı sürümün kext'ini ve paketini kurun (yukarıdaki 6.
adım, 0.3'ün bileşen başına kurulum betiklerinin yerini alır) ve yeniden başlatın.

0.4.0 ayrıca 0.3.3'te olmayan, `/Library/GPUBundles` içindeki Metal bundle'ını getirir; bu yüzden 0.3.3 bunsuz çalışmış olsa bile
**SIP ve AMFI yukarıdaki 5. adımdaki gibi gevşetilmelidir**. Aksi halde önyükleme kullanıcı alanına ulaşır ve ardından
`disallowing unsupported code signature page shift` ve `unable to create a validated cs_blob object` ile döngüye girer: bu,
sürücünün çökmesi değil, WindowServer'ın bundle'ı reddetmesidir.

### Metal, OpenGL ve Vulkan

`AMDRadeonRDNA4-<version>.pkg` (yukarıdaki 6. adım) her sürümle birlikte gelir; kendiniz derlemek için:
`make PVGPU=1 all metal-helper mesa package` (shader çevirici ilk seferde `Build/llvm` içinde x86_64 için LLVM derler, bu biraz zaman
alır). Yükleyicinin **Özelleştir** bölmesinde önyükleme logları ve Vulkan dışarıda bırakılabilir. Şunları kurar:

| Seçenek | Ne |
|--------|------|
| Kernel extension (kext) | EFI bölümündeki kext ve ayarları; EFI'yi elle yapmak için işaretini kaldırın |
| Metal sürücüsü (zorunlu) | aşağıdaki sürücü bundle'ı; LaunchDaemon'lar `org.rdna4.air2amdgpu` (WindowServer için shader çevirici, log `/var/log/rdna4-air2amdgpu.log`) ve `org.rdna4.iop` (CoreDisplay'i her önyükleme için ayarlar, log `/var/log/rdna4-iop.log`); `/usr/local/bin/rdna4-run` |
| Önyükleme logları | LaunchDaemon `org.rdna4.logd`: her önyüklemenin çekirdek logu `/var/log/rdna4` içinde |
| Vulkan (RADV) | RADV'nin manifest'i, Khronos'un Vulkan loader'ının baktığı `/usr/local/share/vulkan/icd.d` içinde |

0.3'ün bileşen başına betiklerinin kurduklarının yerini alır. Kaldırmak için:
`sudo sh /Library/GPUBundles/AMDRadeonRDNA4MTLDriver.bundle/Contents/Resources/uninstall.sh` (önce EFI'deki kext'i kapatır).

Kullanıcı alanı sürücüsü tek bir bundle'dır: `AMDRadeonRDNA4MTLDriver.bundle`; Metal'in üçüncü taraf bir sürücüyü yüklediği tek yer
olan `/Library/GPUBundles` içine kurulur:

| `Contents/` içinde | Ne |
|----------------|------|
| `MacOS/AMDRadeonRDNA4MTLDriver` | Metal sürücüsü; kext onu Metal'e bildirir (`MetalPluginName`) |
| `Frameworks/AMDRadeonRDNA4.framework` | `librdna4`, kext'in çalışma zamanı istemcisi; başlık dosyaları ve derlendiği kext ABI'si ile |
| `Frameworks/libvulkan_radeon.dylib` | RADV; `Resources/radeon_icd.json` onun Khronos'un Vulkan loader'ı için manifest'idir |
| `Helpers/` | shader çevirici `air2amdgpu`, `rdna4-run`, `rdna4-iop`, `rdna4-logd`, `rdna4-fan-apply` |
| `PlugIns/RDNA4VideoDecoders.bundle` | VideoToolbox'ın yüklediği video kod çözücüler |

Her şey bundle'ın içinde kalır: WindowServer'ın sandbox'ı, `/Library/Frameworks` içinden kütüphane eşlemesine izin vermez. Metal,
`/Library/GPUBundles` içinden bir bundle'ı yalnızca SIP'in dosya sistemi koruması kapalıyken yükler (`csr-active-config` bit 1). Kext
ve bundle aynı sürümden gelmelidir (0.4.0 bundle'ın adını `AMDRadeonRDNA4Metal.bundle`'dan değiştirdi).

Geliştirme için `sudo src/gpubundle/install.sh <bundle>` yalnızca sürücü bundle'ını bir derlemeden gelenle değiştirir.

Boot-arg gerekmez: sürücünün varsayılanları (`src/kext/common/trial.cpp`) hızlandırılmış masaüstüdür; WindowServer ve Metal sürücünün kendi
hızlandırıcısında çalışır. Bunun yerine kartta Apple'ın paravirtual GPU'su için (0.4.0 öncesi masaüstü) `rdna4-accel=0 rdna4-pvgpu=1`
ayarlayın.

## Önyükleme argümanları

Hepsi başta tire olmadan (`name=1`). Yukarıdaki özellikler varsayılan olarak açıktır; bunlar onları kapatır veya değiştirir (`=0`
herhangi bir varsayılanı kapatır).

| Boot-arg | Etkisi |
|----------|--------|
| `rdna4-off=1` | Eklenti hiçbir şeyi hook'lamaz ve hiçbir şey başlatmaz, logunu bile; macOS kendi standart framebuffer'ı ile çalışır. |
| `rdna4-modeset=0` | Yalnızca önyükleme modu; mod değiştirme yok. |
| `rdna4-head2=0` | Önyükleme ekranının yanında ekran yok. |
| `rdna4-heads=<n>` | Önyükleme ekranının yanında kaç ekran olacağı (1-3; varsayılan: konnektör başına bir). |
| `rdna4-head2dp=0` | Önyükleme ekranının yanında DisplayPort'ta ekran yok (önyüklemeden sonra takılan bir ekrana hızlandırılmış ekran verilmez). |
| `rdna4-hotplug=0` | İkinci ekranın hot-plug'ı yok (`1`: yalnızca pinini logla). |
| `rdna4-syssleep=0` | macOS sistem uykusunu reddeder (desteklenmeyen her kartta olduğu gibi). |
| `rdna4-vrr=0` | Değişken yenileme hızı (FreeSync) yok ve onunla birlikte HDR de yok (macOS onun getirdiği zamanlama aralığına ihtiyaç duyar). |
| `rdna4-hdr=0` | HDR modları yok. |
| `rdna4-audio=0` | DisplayPort üzerinden ses yok (kartın ses işlevi macOS'e bırakılır). |
| `rdna4-gfxoff=0` | Grafik bloğu boştayken kapatılmaz (GFXOFF, görüntü durağanken yaklaşık 3 W daha az). |
| `rdna4-hdcp=0` | HDCP yok: DisplayPort monitörlerine giden bağlantı şifrelenmez. |
| `rdna4-nosleep=1` | Ekran uykusu hiçbir şey yapmaz (ekran açık kalır). |
| `rdna4-rot180=1` | Önyükleme ekranının tarama çıkışını (scanout) 180 derece döndürülmüş olarak oku (HUBP `DCSURF_SURFACE_CONFIG.ROTATION_ANGLE`) ve donanım imlecini de buna göre aynala; ters monte edilmiş bir panel için (varsayılan olarak kapalı; `sysctl debug.rdna4_rot180=0/1` çalışırken değiştirir). |
| `rdna4-noedid=1` | EDID okunmaz (DDC'de sorun çıkaran bir monitör için). |
| `rdna4-boot4k=0` | Pasif bir DP++ adaptörünün arkasındaki HDMI önyükleme ekranı, bellenimin açtığı modda kalır. |
| `rdna4-accelbare=<0,1>` | WindowServer'a sürücünün framebuffer'larının monitör olmadan gösterilip (`0`, Tahoe öncesi varsayılan: sonradan takılan bir monitör görünür) gösterilmeyeceği (`1`, Tahoe'daki varsayılan). |
| `rdna4-hpdmask=<bits>` | Düşük (low) kabul edilen hot-plug pinleri (bit 0 HPD1), ayrıca `sysctl debug.rdna4_hpdmask`: hot-plug'ı test etmek için, kablosuna dokunmadan bir monitörün çıkarılıp takılması. |
| `rdna4-dpdual-khz=<kHz>` | Pasif bir DP++ adaptörünün taşıdığı varsayılan TMDS saat hızı. |
| `rdna4-accel=0` | WindowServer sürücünün kendi hızlandırıcısında çalışmaz (varsayılan 4; hızlandırıcının ayakta kalmadığı bir önyüklemeden sonra, sonraki önyükleme onu dışarıda bırakır). |
| `rdna4-earlypresent=0` | WindowServer'ın commit'leri, eskisi gibi çizimleri halkaya ulaşana kadar bekler (varsayılan: bunun yerine present'leri bekler, böylece WindowServer bu arada bir sonraki ekranın karesini çizebilir). |
| `rdna4-headvbl=0` veya `=1` | Sürücünün kendi hızlandırıcısında ekranların dikey boşluklarından VBL kesmeleri, kapalı veya açık (açıkken display link'lerin tik attığı IOFramebuffer VBL zamanı ekranı izler). Varsayılan olarak Tahoe öncesinde açık, Tahoe'da kapalı. |
| `rdna4-accelgl=0` | Sürücünün kendi hızlandırıcısında OpenGL yazılımda çalışır (varsayılan 1: sürücünün Metal aygıtında Apple'ın GL-on-Metal renderer'ı; `sysctl debug.rdna4_accelgl` bunu sonradan başlatılan uygulamalar için değiştirir). |
| `rdna4-webkitgpu=0` | Safari'nin sandbox'lı GPU işlemini sistem politikasına bırak (varsayılan açık: sürücü bundle'ını yüklemesine izin verilir, böylece WebGL kartta çalışır). |
| `rdna4-mes=0` | Her uygulamanın grafik işi kendi MES kuyruklarında değil, tek grafik halkasında (varsayılan 6; `rdna4-mesdepth=<n>`: WindowServer'ın kuyruğunun tuttuğu komut arabelleği sayısı, varsayılan 1, 0 = sınırsız; `rdna4-n48ndepth=<n>`: grafik halkasının bir Vulkan (RADV) uygulamasının gönderimlerinden aynı anda kaçını tuttuğu, varsayılan 1, 0 = sınırsız). |
| `rdna4-appheld=0` | Uygulamaların pencere kareleri (CAMetalLayer drawable'ları) VRAM'de değil, host belleğinde çizilir (WindowServer bunları bu durumda veri yolu üzerinden okur); `rdna4-nativeheld=0` aynı etkiye sahiptir. Kext ikisini de Metal sürücüsüne bildirir, böylece boot-arg'ları okuyamayan sandbox'lı uygulamalar da bunlara uyar. |
| `rdna4-vcn=0`, `rdna4-gva=0` | Donanım video yok (Vulkan Video için video motoru ve JPEG kod çözücüsü, varsayılan açık); macOS'in kendi videosu (VideoToolbox) yazılımda (varsayılan: kartta). |
| `rdna4-presentasync=1` | Present'lerin kopyalama ve ölçekleme işleri grafik halkası yerine kartın ikinci DMA motorunda ve bir hesaplama kuyruğunda (`sysctl debug.rdna4_presentasync` çalışırken değiştirir). |
| `rdna4-gfxcap=<MHz>` | En yüksek grafik saat hızı (`0`: kartın kendi değeri; ayrıca kalıcı bir ayar, bkz. *Güç yönetimi*). |
| `rdna4-compute=<0-7>` | Hesaplama başlatma aşaması (varsayılan 7, çalışma zamanıyla; 3: yalnızca güç yönetimi bellenimi ve ekran saat hızları; `0` kapalı). |
| `rdna4-gfx=0`, `rdna4-vm=0` | Grafik halkası yok; istemci başına adres alanı yok (ikisi de Metal için gerekli). |
| `rdna4-pvgpu=1` | Kartta paravirtual GPU (`make PVGPU=1` derlemeleri): Metal, OpenGL, MoltenVK üzerinden Vulkan (`rdna4-accel=0` ile). |
| `rdna4-pvgpu-disp=<0-7>` | Ekranlardan hangilerinin paravirtual GPU'ya ait olduğu (varsayılan 7: hepsi; WindowServer kartta birleştirme yapar). |
| `rdna4-pvgpu-delay=<s>` | Paravirtual GPU'yu eklenti başladıktan bu kadar saniye sonra yayımla (varsayılan 5). |
| `rdna4-pvcursor=0` | Donanım imleci yok (WindowServer işaretçiyi her kareye çizer). |
| `rdna4-pvgl=1` | Paravirtual GPU'nun aygıtında OpenGL (varsayılan kapalı: yerel masaüstünde OpenGL sürücünün kendi hızlandırıcısında çalışır, `rdna4-accelgl`). |
| `rdna4-pvmac2=1` | Paravirtual aygıt Mac GPU ailesi 2'yi bildirir: Safari'de WebGL (Chrome'unki henüz çalışmıyor). |
| `rdna4-pvscaled=0` | Monitörden büyük ölçekli modlar yok. |
| `rdna4-pvfast=0` | Her boyut en hızlı yenileme hızında değil, 60 Hz'e en yakın yenileme hızında. |
| `rdna4-linkup=1` | Bir kip gerektirdiğinde açılış ekranının DisplayPort bağlantısı monitörün en büyüğüne (HBR3) kadar eğitilir, 200 ve 240 Hz'de 2560x1440 için; `2`: başlangıçta, bellenimin düşük durumda bıraktığı bir bağlantı da (varsayılan olarak kapalı). |
| `rdna4-qhd2=<1-3>` | 60 Hz'in üzerinde ikinci bir 2560x1440 DisplayPort monitörü: 1 en çok 144 Hz, 2 en çok 165 Hz, 3 bağlantısının taşıdığı kadar (varsayılan olarak kapalı). |
| `rdna4-dmubload=0`, `rdna4-dcninit=0`, `rdna4-coldboot=1` | Kext'in kendi ekran bellenimi yerine bellenimin getirdiği ekran bellenimi; ekran motoru sıfırdan başlatılmaz, bellenimin bıraktığı gibi kalır; sıfırlanmış bir karttan gerçek bir soğuk başlatma. |
| `rdna4-dispclk=<MHz>`, `rdna4-dcfclk=<MHz>`, `rdna4-uclk=<MHz>`, `rdna4-fclk=<MHz>` | Güç yönetimi belleniminden istenen minimum saat hızları (`rdna4-dispclk=0`: saat hızlarına dokunulmaz, 4K yok). |
| `rdna4-vmshared=<0-2>`, `rdna4-hang=0` | Hesaplama işlerinin nerede çalıştığı (2, varsayılan: bir havuzdan adres alanları, uygulama başına bir; 1: iki paylaşılan çekirdek kuyruğu ve sekiz adres alanı); takılan bir işten kurtarma kapalı. |
| `rdna4-trap=0` | Shader'lar için tuzak işleyicisi yok: kendisine ait olmayan belleği okuyan ya da yazan veya hiç bitmeyen bir shader, yeniden başlatmaya kadar grafik halkasını durdurur. |
| `rdna4-client-policy=root` | Hesaplama çalışma zamanının istemcisi yalnızca root için. Varsayılan olarak oturum açmış kullanıcı ve WindowServer (yerel Metal aygıtının uygulamaları) için de: yalnızca kendine ait bir GPU adres alanında (`rdna4-vm=1`) ve ekran, sensör ve güç çağrıları olmadan. |
| `rdna4-nativews=0`, `rdna4-nativeheld=0` | Paravirtual GPU ile: WindowServer için Apple'ın Metal eklentisi (varsayılan 3: sürücünün kendisininki); WindowServer'ın hedefleri VRAM'de tutulmaz. |
| `rdna4-cursor=1` | Paravirtual GPU olmadan bir donanım imleci (Apple'ın framebuffer sürücüsü üzerinden). |
| `rdna4-trace=1` | Apple'ın framebuffer sürücüsünün bizimkine yaptığı her isteği logla. |
| `rdna4-gputimeline=1` | Her grafik ve Vulkan gönderiminin ne zaman çalıştığını kaydet (ayrıca `sysctl debug.rdna4_gputimeline`; `tools/rig/gpu-timeline.py` bunu okur). |
| `rdna4-pcidiag=1` | Sürücünün karta bağlanması (attach) sırasında kartın PCI durumunu logla. |
| `-rdna4dbg` | Eklenti için Lilu'nun hata ayıklama logları (Lilu DEBUG derlemeleri). |

Tanılama ve deney seçenekleri (`rdna4-modedump`, `rdna4-dmubping`, `rdna4-dmubhist`, `rdna4-dmubver`, `rdna4-smuping`,
`rdna4-ihdump`, `rdna4-ih`, `rdna4-pspdump`, `rdna4-dptrain`, `rdna4-wakediff`, `rdna4-clocks`, `rdna4-coldprobe`,
`rdna4-lutbypass`, `rdna4-8bpc`, `rdna4-keepbpc`, `rdna4-pm`, `rdna4-sleeptest`, `rdna4-gfx*`, `rdna4-vm-*`, `rdna4-cursor*`,
`rdna4-pvgpu-class`, `rdna4-pvgpu-match`, `rdna4-accelcensus`, `rdna4-dscboot`, `rdna4-flip`, `rdna4-vbl`,
`rdna4-faultpage`, `rdna4-sleepkeep`, `rdna4-sleepabort`, `rdna4-steptrace`, `rdna4-ndrvdelay`, `rdna4-kextpoll`, `rdna4-jpegprobe`,
`rdna4-vpanub`, `rdna4-vrambench`, `rdna4-vrrprobe`, `rdna4-nativeapps`, ...) `src/` içinde kullanıldıkları yerde ve `docs/`
içinde ([docs/index.md](../index.md)) açıklanmıştır.

## Nasıl çalışır

macOS sürücüsü olmayan bir kartta macOS, bellenimin framebuffer'ını Apple'ın genel `IONDRVFramebuffer`'ı ve onun önyükleme NDRV'si
ile sürer; bu NDRV tek bir mod bilir ve monitör hakkında hiçbir şey bilmez. Bu sürücünün NDRV'sine yaptığı her istek
`IONDRVFramebuffer::doDriverIO` üzerinden geçer.

1. **Hook** (`src/kext/common/plugin.cpp`): Lilu `doDriverIO`'yu yönlendirir; bir Navi 48 kartındaki framebuffer'ları kext yanıtlar, diğer her
   şeyi Apple'ın kodu. (Bağımsız bir `IOFramebuffer` kext'i yüklenemez: framework'ü sistem çekirdek koleksiyonunda (system kernel
   collection) bulunur, OpenCore ise önyükleme koleksiyonuna enjekte eder ve Tahoe `/Library/Extensions`'ı ad hoc imzalı kext'lere
   kapatır.)
2. **Aygıt** (`src/kext/display/device.cpp`): BAR5 register'ları, VBIOS, IP discovery, bellenimin açtığı pipe, monitörlerin EDID'leri, mod
   tablosu.
3. **Yanıtlar** (`src/kext/display/ndrv.cpp`): modlar, zamanlamalar, bağlantı durumu, EDID ve ekran gücü kext'in durumundan yanıtlanır; Apple'ın
   kodu IOFramebuffer tarafını korur (mod önbelleği, konsol, güç yönetimi).
4. **Ekranlar**: mod değişimleri, ek pipe'lar, bağlantı eğitimi ve uyku, `amdgpu`'nun yaptığı gibi, çoğunlukla ekran
   mikrodenetleyicisinin (DMUB) komutları üzerinden ekran motoruna gider (`src/kext/display/modeset.cpp`, `src/kext/display/pipe2/pipe2.cpp`,
   `src/kext/io/dp/dptrain.cpp`).
5. **Hesaplama** (`src/kext/compute/compute.cpp`, `src/kext/compute/runtime.cpp`): PSP bellenimi yükler, ardından SMU, grafik ve hesaplama motorları,
   kopyalama motorları ve GPU'nun sayfa tabloları ayağa kalkar.
6. **Metal** (`make PVGPU=1`): varsayılan olarak kext kendi hızlandırıcısını yayımlar (`src/kext/accel/rdna4accel.cpp`,
   `src/kext/accel/ioaccel_thunks.S`) ve Metal sürücü bundle'ını Metal'e bildirir; WindowServer ve uygulamalar bunun üzerinde çalışır, komut
   akışı kext'in çalışma zamanı üzerinden gönderilir (`src/kext/compute/n48nkext.cpp`) ve shader'lar `air2amdgpu` tarafından AIR'den çevrilir.
   `rdna4-accel=0 rdna4-pvgpu=1` ile kext bunun yerine Apple'ın `AppleParavirtGPU`'su için host rolünü oynar (`src/kext/pvgpu/pvgpu.cpp`) ve
   onun komut akışını kartta çalıştırır. Her iki durumda da ekranları kartın ekran motoru tarar (`src/kext/pvgpu/pvscanout.hpp`).

Her katmanın bulduğu şey registry'de yayımlanır (`AtomBIOS,*`, `Discovery,*`, `Pipe,*`, `Modes,Count`, `VRAM,TotalMB`, ...),
`ioreg` ile görülebilir.

## Hesaplama çalışma zamanı

`rdna4-compute=7` ile kext `RDNA4ComputeService`'i yayımlar ve root olarak çalışan programlar gfx1201 kernel'lerini clang'ın
derlediği biçimde çalıştırabilir (`clang -target amdgcn-amd-amdhsa -mcpu=gfx1201`, ardından `ld.lld -shared`):

```sh
sudo rdna4-run info                   # aşama, heap, istemcinin adres alanı
sudo rdna4-run selftest               # LDS ve bariyer kullanan kernel'ler, her sonuç denetlenir
sudo rdna4-run bench                  # aktarımlar, VRAM bant genişliği, CPU'ya karşı SGEMM ve WMMA
sudo rdna4-run sensors                # sıcaklık, güç, saat hızları
sudo rdna4-run load k.hsaco my_kernel # bir kod nesnesi yükle, bir kernel'i tanımla
```

C'den, `src/gpubundle/include/librdna4.h`:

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

Kernel'ler kernarg'larını, iş grubu (work-group) başına 64 KiB'a kadar LDS ve lane başına 16 KiB'a kadar scratch belleği alır;
dispatch veya kuyruk işaretçisi isteyenler yüklenirken reddedilir, nedeni çekirdek logunda yazar.

## Derleme

Alt modüllerle birlikte klonlayın (`git clone --recursive` veya `git submodule update --init`; `lib/` içindedirler).

```sh
tools/build/fetch-linux.sh      # bir kez: kext'in derlendiği Linux parçaları (lib/linux, sparse)
tools/build/fetch-firmware.sh   # bir kez: hesaplama başlatması için AMD'nin bellenimi (iki çipin setleri), lib/linux-firmware/amdgpu/ içine
make                            # kext ve programlar (x86_64, macOS 11 ve sonrası)
make PVGPU=1                    # Metal yolu: varsayılan olarak sürücünün kendi Metal sürücüsü (OpenGL, MoltenVK üzerinden Vulkan), rdna4-pvgpu=1 ile paravirtual
make PVGPU=1 metal-helper       # bunun için shader çevirici
make mesa && make vkcube        # RADV ve Khronos'un vkcube'ü
make metal-driver               # AMDRadeonRDNA4MTLDriver.bundle: librdna4, RADV ve yardımcı programlarla birlikte Metal sürücüsü
make package                    # AMDRadeonRDNA4-<version>.pkg ve .dmg: kext, bundle ve daemon'ları tek bir yükleyicide
make package GADGET=0           # Xcode gerektiren menü çubuğu uygulaması olmadan aynısı
make CONFIG=DEBUG               # optimizasyonsuz, DEBUG tanımlı
make test                       # host tarafı testler: ayrıştırıcılar, EDID fixture'ları, ekran motorlarının planları Linux'unkilere karşı
make clean                      # make'in derledikleri (make distclean: Build/'in tamamı)
tools/build/amdxc64.sh          # isteğe bağlı: lib/wine'dan (sparse) Proton'un amdxc64.dll'i, Wine altında D3D12 oyunlarında FSR 4 için
```

Sonuçlar `Build/AMDRadeonRDNA4-<version>-<RELEASE|DEBUG>/` içine gider (kext, sürücü bundle'ı ve programlarla birlikte `bin/`);
`make product-dir` bu dizini yazdırır. `Makefile`, macOS ile gelen GNU make 3.81 ile ve BSD make ile çalışır;
`AMDRadeonRDNA4.xcodeproj` onun için bir ön yüzdür.

Xcode olmadan, `make metal-driver` ve `make package GADGET=0` için onun Command Line Tools'u yeterlidir: bundle'ın Metal
kitaplıklarını o zaman macOS'in uygulamalar için bulundurduğu derleyici oluşturur (`tools/metal/metalc.m`). Bu şekilde
oluşturulan kitaplıklar, oluşturuldukları macOS sürümünü veya daha yenisini gerektirir: başkalarının kuracaklarını Xcode ile
derleyin.

**Linux / WSL** üzerinde, bir macOS SDK'sından oluşturulmuş bir [osxcross](https://github.com/tpoechtrager/osxcross) araç zinciriyle
(kext bundle'ları için Apple'ın ld64'ü gerekir): `tools/build/build-osxcross.sh`. `make test` yalnızca clang gerektirir.

## Sanal makinede test

`VMTEST=1` derlemeleri ayrıca QEMU'nun `vmware-svga` aygıtını da sahiplenir (register işi yok, bir fixture EDID, mod değişimleri VM
ekranını yeniden boyutlandırır); bir [OSX-KVM](https://github.com/kholia/OSX-KVM) konuğu için:

```sh
tools/build/build-osxcross.sh VMTEST=1
tools/vm/vm-opencore.sh --kext "$(make -s product-dir VMTEST=1)"/AMDRadeonRDNA4.kext --lilu ~/kexts/Lilu.kext
```

`emu/`, RX 9070 XT'nin bir QEMU modelini içerir (PCI kimliği, BAR'ları, GOP'un bıraktığı register durumu, kext'in yokladığı şeyler
için canlı motorlar, option ROM'unda bir GOP sürücüsü); böylece gerçek kart için yapılan derleme kendi kod yollarını VM'de
çalıştırır: `tools/vm/emu-build.sh`, ardından `tools/vm/emu-boot.sh`. QEMU aygıtı GPL-2.0-or-later, GOP sürücüsü
BSD-2-Clause-Patent lisanslıdır; deponun geri kalanı BSD-3-Clause'dur.

## Belgeler

Her dizinin ve kaynak dosyanın ne olduğu: [docs/index.md](../index.md). Paravirtual GPU'nun tasarım notları ve ölçümleri
`docs/m0-pvgpu.md` ve `docs/m1-stream.md` dosyalarında, yerel Metal sürücüsününkiler `docs/native-metal-spike.md` dosyasında.

## Performans

2026-12-27 tarihinde, 0.6.0 ile, Resizable BAR açık bir RX 9070 XT, Ryzen 7 9700X ve macOS Tahoe 26.6.2 üzerinde ölçüldü. Her
değer üç çalıştırmanın ortancasıdır.

**Projenin testlerinde referans, Apple M5'li bir Mac'tir** (8 çekirdekli GPU, 16 GB, macOS 26.5.2): `test/` içindeki Metal
testleri onda da çalıştırılır ve kartın sonuçları Apple'ın kendi sürücüsünün sonuçlarıyla karşılaştırılır. Tablolar karşılaştırma
için onun hızını da verir. Biri masaüstü ekran kartı, öteki işlemciye gömülü bir GPU'dur; dolayısıyla tablolar iki sürücüyü değil,
iki makineyi karşılaştırır.

| Test | RX 9070 XT | Apple M5 |
|---|---|---|
| FP32'de çarpma ve toplama | 40 TFLOPS | 3.0 TFLOPS |
| 4 MiB arabellekleri okuyup yazan bir çekirdek | 3230 GB/s | 299 GB/s |
| 256 MiB arabellekleri okuyup yazan bir çekirdek | 575 GB/s | 130 GB/s |
| 4 MiB arabelleklerin kopyalanması | 2220 GB/s | 300 GB/s |
| 256 MiB arabelleklerin kopyalanması | 574 GB/s | 133 GB/s |
| 1000 çizim çağrısı | 1.11 ms | 0.25 ms |
| 10000 çizim çağrısı | 11.2 ms | 0.77 ms |
| 131072 üçgenin hızlandırma yapısının kurulması | 23 ms | 3.9 ms |
| 131072 üçgenlik tepelere ışınlar, kameradan | 6700 milyon/sn | 3950 milyon/sn |
| 131072 üçgenlik tepelere ışınlar, rastgele yönlerde | 2080 milyon/sn | 2650 milyon/sn |
| 131072 dağınık üçgene ışınlar, kameradan | 878 milyon/sn | 1570 milyon/sn |
| 131072 dağınık üçgene ışınlar, rastgele yönlerde | 514 milyon/sn | 340 milyon/sn |
| Bir ağın 2000 kopyasına ışınlar, kameradan | 1530 milyon/sn | 1960 milyon/sn |
| Bir ağın 2000 kopyasına ışınlar, rastgele yönlerde | 721 milyon/sn | 1040 milyon/sn |

Aktarım hızları okunan ve yazılan baytları birlikte sayar. M5, çizim çağrılarında, hızlandırma yapılarının kurulmasında ve altı
ışın testinin dördünde öndedir.

| Kartta oyunlar | Sonuç |
|---|---|
| vkQuake (MoltenVK), `timedemo demo1`, 1920x1080 | 139.5 fps |
| vkQuake2, `timedemo` `demo1.dm2`, 5120x2880 | 247 fps |
| OpenMW RTX, Vulkan'da path tracing, 1920x1080, 1280x720'de hesaplanır | 118.0 fps |

| MLX: Matris çarpımı | RX 9070 XT | Apple M5 |
|---|---|---|
| 1024x1024, FP32 | 14.1 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP32 | 25.4 TFLOPS | 2.8 TFLOPS |
| 4096x4096, FP32 | 28.0 TFLOPS | 2.8 TFLOPS |
| 1024x1024, FP16 | 29.7 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP16 | 84.9 TFLOPS | 2.9 TFLOPS |
| 4096x4096, FP16 | 124.1 TFLOPS | 3.1 TFLOPS |

Kartta MLX 0.34.0 çalıştı. M5'te MLX 0.32.1, Homebrew'un derlediği haliyle, M5'in sinirsel hızlandırıcılarına yönelik çekirdekler
olmadan çalıştı; bunları içeren bir derleme ölçülmedi. Matrislerden biri veya ikisi devrik olduğunda FP32 kartta 14 ile 31 TFLOPS
arasında çalışır.

Programlar: `test/metal-bench.m`, `test/ray-bench.m` ve `test/mlx-matmul.cpp`.

## Bilinen sorunlar

### Monitörler ve modlar

- Tahoe'da önyüklemede bağlı olmayan bir ekran, sonradan takıldığında açılmaz: ekran bağlıyken yeniden başlatın.
  (`rdna4-accelbare=0` WindowServer'a kullanılmayan bağlantı noktalarını Tahoe öncesindeki gibi gösterir, orada bu çalışır;
  Tahoe'da denenmedi.)
- DSC'siz hızlı DisplayPort modları yalnızca kartın ilk DisplayPort konektöründeki açılış ekranı için, 3840x2160'a kadar
  hesaplanır. Diğer konektörlerde ve daha geniş modlarda, kext'in kendi tablosunda zamanlama yoksa ekran daha yavaş bir modda
  kalır. Monitörün adını ve logdaki `modes:` satırlarını içeren bir issue, eklenmesi için yeterlidir.
- Display Stream Compression (DSC; 120, 144 ve 240 Hz'de 3840x2160 gibi modlar için) yalnızca DisplayPort önyükleme ekranında,
  kartın ilk DisplayPort konnektöründe ve OpenCore konsolu modun kendi boyutundayken çalışır. Bağlı tek ekran buysa daha küçük bir konsol da yeterlidir. İkinci bir ekranın yanında 240 Hz'de
  4K eksik olabilir. DSC ikinci bir ekranda çalışmaz.
- OpenCore konsolundan büyük modlar DisplayPort önyükleme ekranında yalnızca bağlı tek ekran o olduğunda çalışır. HDMI önyükleme
  ekranı, pasif bir DP++ adaptörünün arkasındaki 4K monitör dışında, konsolun boyutunda kalır. OpenCore'un `Resolution` ayarını
  `Max` yapmak ikisini de önler.
- DisplayPort MST yok (zincirleme bağlanan monitörler, MST hub'ları ve dock'lar).
- HDMI 2.1 (FRL) yok: HDMI'nin üst sınırı 600 MHz, yani 60 Hz'de 3840x2160'tır.
- HDR yalnızca EDID'si HDR10 kabul eden bir DisplayPort önyükleme ekranında çalışır ve mastering verisi monitöre bırakılır.
- HDMI üzerinden ses yok.

### Grafik, hesaplama ve video

- Bir shader'ın kodladığı komutların yürütülmesi CPU'yu kartı beklemek zorunda bırakır, her seferinde bir kez.
  Tessellation kullanan bir çizim de kart onun katsayılarını hâlâ yazarken bekletir.
- Paravirtual modda (`rdna4-accel=0 rdna4-pvgpu=1`) ışın izleme, Metal heap'leri, argument buffer'lar ve dolaylı komut
  arabellekleri yoktur ve aşama başına en fazla 16 doku vardır; bu yüzden Chrome'un WebGL'i çalışmaz. Yerel sürücüde (varsayılan)
  bunların hepsi var.
- Kartta OpenGL, Tahoe 26.6.2'nin renderer'ını gerektirir; diğer Tahoe sürümlerinde OpenGL yazılımda çalışır.
- Zaten çalışmakta olan bir kare kesilemez: kart bir uygulamanın grafik işinden diğerininkine yalnızca bir iş (job) bittiğinde
  geçer, bu yüzden ağır bir oyun masaüstünün takılmasına yol açabilir. Hiç bitmeyen bir çizim kartı yaklaşık iki
  saniye meşgul eder, sonra sonlandırılır ve uygulamasına bildirilir.
- Chromium ve Electron pencereleri bazen daha eski bir görüntünün 64 piksellik bloklarını gösterir (issue #114).
- Tarayıcılardaki video kare atlayabilir; bu, tek ekranla görüldü (issue #112); `rdna4-headvbl=1` bildiren kişide işe yaradı.
- Anahtar kareler arasında boyut değiştiren bir VP9 veya AV1 akışının (referans ölçekleme) kodu çözülmez; AV1 super-resolution için
  de aynısı geçerlidir. Bir anahtar karede boyut değişikliği izlenir.
- HDCP: korumalı içerik (Apple TV uygulamasındaki satın almalar ve kiralamalar, Safari'deki DRM yayınları) oynatılmaz. Bir
  DisplayPort monitörüne giden bağlantı, monitör destekliyorsa HDCP 2.2 veya 1.4 ile şifrelenir (`rdna4-hdcp=0` bunu kapatır;
  [docs/hdcp-plan.md](../hdcp-plan.md)); HDMI üzerinden HDCP yoktur. FairPlay'in sürücünün kendi video kod çözmesini kabul etmesi
  zaten pek olası değil (issue #109).

### Makineler ve kartlar

- Kartın, bellenimin birincil ekranı olması gerekir. Birincil olan başka bir GPU ise (örneğin bir Intel iGPU) sürücünün
  hesaplaması ve Metal'i başlamaz.
- Bellek saat hızı şu durumlarda en üst seviyesinde kalır ve bu, boşta güç tüketimini artırır: önyükleme ekranı dışındaki bir
  ekran 4K'da çalışırken, önyükleme ekranının modu 600 MHz'in üzerindeyken (144 Hz'de 4K) ve dikey boşluğu 600 µs'den kısa
  modlarda (çoğu yüksek yenileme hızı ve reduced blanking kullanan birçok 60 Hz modu). Ekranlar uyurken serbest bırakılır.
- Navi 44 kartları (RX 9060 XT, RX 9060) yalnızca kullanıcıların makinelerinde çalıştı. Bunlardan birinde WindowServer ekranları
  kurarken duruyor (issue #42).
- Sequoia 15.8.3 altında bir RX 9070 GRE üzerinde Weather.app açılırken kapanıyor (issue #108).
- Bir sanal makineye (Proxmox, VFIO) passthrough ile aktarıldığında kart, macOS kapatıldıktan veya yeniden başlatıldıktan sonra
  sanal makine tekrar başlarken host'u dondurabilir (issue #130).
- Bir RX 9070 XT'de (Tahoe 26.7.5) Resizable BAR açıkken Metal başlamıyor, kapalıyken de 4K ekran titriyor. Nedeni henüz
  bilinmiyor (issue #201).

## Lisans

AMDRadeonRDNA4, [BSD 3-Clause License](../../LICENSE) altında yayımlanır, copyright (c) 2026 Sunneva N. Mariu. Bir sürüm ayrıca,
AMD'nin bellenimi de dahil olmak üzere, kendi lisansları altındaki bileşenleri içerir: bunlar [docs/licenses.md](../licenses.md)
dosyasında listelenir. `emu/` içindeki QEMU aygıtı GPL-2.0-or-later, onun GOP sürücüsü BSD-2-Clause-Patent lisanslıdır; ikisi de
sürümlerde yer almaz.
