<div align="center">

[English](../../README.md) | [Français](README.fr.md) | [Español](README.es.md) | [Português](README.pt-BR.md) | [Deutsch](README.de.md) | [Dansk](README.da.md) | [Svenska](README.sv.md) | [Íslenska](README.is.md) | [Polski](README.pl.md) | [Türkçe](README.tr.md) | [العربية](README.ar.md) | [فارسی](README.fa.md) | [हिन्दी](README.hi.md) | [Русский](README.ru.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [조선말](README.ko-KP.md)

# AMDRadeonRDNA4

Driver nativo de vídeo e gráficos RDNA 4 para macOS

Placas suportadas:

Radeon RX 9060 | Radeon RX 9060 XT | Radeon RX 9070 | Radeon RX 9070 XT | Radeon RX 9070 GRE | Radeon AI PRO R9700

[![CI](https://img.shields.io/github/actions/workflow/status/RX4Darwin/AMDRadeonRDNA4/ci.yml?branch=next&label=CI)](https://github.com/RX4Darwin/AMDRadeonRDNA4/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/RX4Darwin/AMDRadeonRDNA4?color=yellow)](../../LICENSE)
[![Arch](https://img.shields.io/badge/arch-x86__64-blue)](#placas-suportadas)
[![GPU](https://img.shields.io/badge/GPU-AMD%20Radeon%20RDNA4-red?logo=amd&logoColor=white)](#placas-suportadas)
[![OS](https://img.shields.io/badge/OS-macOS-grey?logo=apple&logoColor=white)](#versões-do-macos)
[![Issues](https://img.shields.io/github/issues/RX4Darwin/AMDRadeonRDNA4?color=yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/issues)
[![PRs](https://img.shields.io/badge/PRs-welcome-yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/pulls)
[![Release](https://img.shields.io/github/v/release/RX4Darwin/AMDRadeonRDNA4?color=orange)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases/latest)
[![Contributors](https://img.shields.io/github/contributors/RX4Darwin/AMDRadeonRDNA4?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/graphs/contributors)
[![Downloads](https://img.shields.io/github/downloads/RX4Darwin/AMDRadeonRDNA4/total?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases)
[![Stars](https://img.shields.io/github/stars/RX4Darwin/AMDRadeonRDNA4?style=flat)](https://github.com/RX4Darwin/AMDRadeonRDNA4/stargazers)

![Sobre Este Mac: AMD Radeon RX 9070 XT 16 GB no macOS Tahoe 26.6.2](../images/about-this-mac.webp)

</div>

> Esta é uma tradução; em caso de divergência, vale o [README em inglês](../../README.md).

Um driver macOS para placas de vídeo AMD Radeon **RDNA 4** (Navi 48: RX 9070 XT, RX 9070, RX 9070 GRE, Radeon AI PRO R9700;
Navi 44: RX 9060 XT, RX 9060) em Hackintosh x86_64. É um **plugin do Lilu**, injetado pelo OpenCore e compilado com o
MacKernelSDK; também pode ser compilado de forma cruzada no Apple Silicon e no Linux/WSL.

O macOS não tem driver para RDNA 3 nem RDNA 4: o suporte da Apple a placas AMD termina no RDNA 2, e um driver RDNA 2 não pode ser
aplicado à Navi 48 falsificando o ID (seus fluxos de comandos são de outra arquitetura). O AMDRadeonRDNA4 controla a própria placa:

- **Telas**: até quatro, em DisplayPort e HDMI, com os modos do monitor, troca de modo, hot-plug,
  repouso da tela e repouso do sistema. O controlador de vídeo (DCN 4.01) é programado pelo kext, com base no display core
  do `amdgpu`.
- **Metal, OpenGL e Vulkan** para a área de trabalho e os apps: o driver traz seu próprio driver Metal para a placa, em seu
  próprio acelerador, de modo que o WindowServer compõe na placa e os apps Metal, OpenGL e Vulkan (via MoltenVK) desenham
  nela — por padrão, sem GPU virtual (compile com `make PVGPU=1`). O driver de GPU paravirtual do macOS é mantido como
  alternativa (`rdna4-accel=0 rdna4-pvgpu=1`).
- **Computação**: o processador de comandos GFX12, seus rings, o gerenciamento de memória e um runtime de computação para kernels gfx1201,
  escritos do zero.

As versões e o que cada uma mudou estão no [CHANGELOG.md](../../CHANGELOG.md); branches, números de versão e releases no
[CONTRIBUTING.md](../../CONTRIBUTING.md). Até outubro de 2026 o driver se chamava RDNA4FB, e arquivos de log mais antigos trazem esse
nome.

## Placas suportadas

| Placa | Chip | PCI ID (revisão) | Status |
|---|---|---|---|
| <sub>Radeon RX 9070 XT</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC0`)</sub> | <sub>**Suportada.** A placa em que tudo é desenvolvido e testado.</sub> |
| <sub>Radeon RX 9070</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC3`)</sub> | <sub>**Suportada, usada por usuários.** A área de trabalho no acelerador próprio do driver com Metal e OpenGL: Sequoia 15.8.2 com três telas 4K (um colaborador, PRs 45, 61, 119, 125), Tahoe 26.7.3 com duas telas DisplayPort e uma tela 5K a 240 Hz (issues #106, #124).</sub> |
| <sub>Radeon RX 9070 GRE</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC2`)</sub> | <sub>**Suportada, usada por usuários.** Numa placa de revisão `0xC2` no Tahoe 26.7.2, a área de trabalho é composta na placa com Metal desde a 0.4.0 (issue #10); no Sequoia 15.8.3 a área de trabalho acelerada roda na 0.5.4, onde o Weather.app aborta ao compilar um kernel do Metal Performance Shaders (issue #108, aberta). Suas 48 unidades de computação são informadas.</sub> |
| <sub>Radeon AI PRO R9700</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7551`</sub> | <sub>**Suportada, usada por um colaborador.** Repassada (passthrough) ao Sequoia 15.8.1 numa VM Proxmox: a área de trabalho no acelerador próprio do driver a 3440x1440, jogos Metal, trocas de modo e a tela de inicialização na sua própria taxa de atualização (PRs 46-49, 55, 56). A fixação do clock de memória para blanks verticais curtos e a proteção do GFXOFF para VMs estão na PR 54 (aberta). Ainda não rodou em bare metal.</sub> |
| <sub>Radeon RX 9060 XT</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590` (`0xC0`)</sub> | <sub>**Experimental: usada só por usuários.** Numa RX 9060 XT 8 GB (Tahoe 26.6.2, duas telas HDMI, issue #34) toda a inicialização roda e o WindowServer compõe na placa: Liquid Glass, Metal, HDMI a 144 e 240 Hz. Numa RX 9060 XT 16 GB em uma máquina com iGPU Intel (Tahoe 26.7.2, issue #42) a inicialização termina, mas o WindowServer aborta ao configurar as telas (aberta). A RX 9060 XT de outro usuário controla um MSI MP243X a 75 e 100 Hz por DisplayPort (Tahoe 26.7.4, issue #127). Outra RX 9060 XT de 16 GB roda com aceleração na 0.5.11 (issue #162). O kext traz o conjunto de firmware próprio da placa (PSP 14.0.2, SMU 14.0.2, SDMA 7.0.0, GC 12.0.0), escolhido pela versão de GC que a placa informa. Medido numa RX 9060 XT 16 GB no Linux: as mesmas bases de registradores e o mesmo `GB_ADDR_CONFIG` da RX 9070 XT, 2 shader engines e 32 unidades de computação, os caminhos de vídeo da sua VBIOS (dois DisplayPort, um HDMI) interpretados pelos testes no host, e os fluxos de triângulo e de triângulo colorido do kext desenhando corretamente; o kext também passa por todas as etapas da inicialização no emulador com a VBIOS e o firmware dessa placa (PR 17). Ele não foi rodado aqui numa placa Navi 44.</sub> |
| <sub>Radeon RX 9060</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590`</sub> | <sub>Como a RX 9060 XT, não testada; por enquanto é nomeada e contada como uma RX 9060 XT (32 unidades de computação).</sub> |

Tudo o que difere entre as placas (tamanho da VRAM, shader engines, caminhos de vídeo, a posição do pool de computação) é lido
da placa, não presumido (`src/kext/amdgpu/sku.hpp` contém apenas os nomes e as contagens de unidades de computação). Um único kext traz o firmware dos
dois chips quando os dois conjuntos estão em `lib/linux-firmware/amdgpu/` (`tools/build/fetch-firmware.sh` baixa ambos); uma placa cujo conjunto falte
na compilação para na etapa de firmware com uma mensagem dizendo isso.

Numa RX 9060 XT no Linux, ler os registradores do display engine um após o outro (`tools/linux/linux-capture.sh`)
travou a máquina em `ODM_MEM_PWR_CTRL2`; o kext nunca o lê, e `docs/emu-linux.md` tem os detalhes.

## Versões do macOS

| macOS | Status |
|---|---|
| <sub>macOS 27 (kernel x86_64, p. ex. Liberator)</sub> | <sub>**Ainda não rodado**. O kext aceita o Darwin 26; o próprio Lilu precisa de `-lilubetaall` ali até que uma versão do Lilu dê suporte a ele.</sub> |
| <sub>**Tahoe 26.6.2**</sub> | <sub>**Testado**: o principal sistema de testes. Tudo em *Recursos* roda aqui, incluindo Metal, OpenGL e Vulkan.</sub> |
| <sub>Tahoe 26.7.2 - 26.7.5</sub> | <sub>**Relatado por usuários**: a área de trabalho no acelerador do driver em RX 9070 XTs (26.7.3, issues #23 e #40 e PRs de um colaborador), uma RX 9070 (26.7.3, issues #106 e #124), uma RX 9070 GRE (26.7.2, issue #10); as telas de uma RX 9060 XT (26.7.4, issue #127) e a inicialização (26.7.2, issue #42). Não rodado aqui.</sub> |
| <sub>Tahoe 26.0 - 26.6.1, 26.8 e posteriores</sub> | <sub>**Precisa de testes.** As telas e a computação devem rodar como no 26.6.2. O OpenGL na placa precisa do renderizador do Tahoe 26.6.2 (o kext o corrige ao carregar; qualquer outra versão fica em software), e a busca de IOSurface do driver segue a estrutura interna do IOSurface do 26.6.2.</sub> |
| <sub>**Sequoia 15.8.2**</sub> | <sub>**Testado** por um colaborador (Jan Claußen) numa RX 9070: a área de trabalho no acelerador próprio do driver com três telas 4K (duas atrás de adaptadores DP++ passivos), hot-plug e janelas OpenGL (kitty) no dispositivo Metal do driver; ritmo de quadros para apps GL (Mixxx), o papel de parede em vídeo e vídeo por hardware (PR 45). O repouso do sistema não é utilizável nessa máquina (`rdna4-syssleep=0`).</sub> |
| <sub>Sequoia 15.8.1, 15.8.3</sub> | <sub>**Relatado por usuários**: uma AI PRO R9700 repassada ao 15.8.1 numa VM Proxmox (um colaborador, PRs 46-49, 54-56) e uma RX 9070 GRE no 15.8.3 (issue #108), ambas com a área de trabalho no acelerador do driver. Não rodado aqui.</sub> |
| <sub>Sequoia 15.0 - 15.7</sub> | <sub>**Precisa de testes.**</sub> |
| <sub>Sonoma 14, Ventura 13, Monterey 12</sub> | <sub>**Precisa de testes.** O kext é compilado para o macOS 11 e posteriores, mas nada dele foi rodado nessas versões.</sub> |
| <sub>**Big Sur 11.6.6 / 11.7.10**</sub> | <sub>**Testado** quanto às telas (duas telas, troca de modo, hot-plug, repouso da tela) e à computação, até outubro de 2026. O Metal e o acelerador do driver nunca foram rodados nele.</sub> |

É necessário o Lilu **1.7.1 ou mais recente** no macOS 26 (versões mais antigas do Lilu se desativam ali).

## Recursos

### Telas

- A tela que o firmware (GOP) acendeu é assumida sem piscar nem reiniciar: seu EDID é lido via DisplayPort AUX ou
  HDMI DDC, seus modos são oferecidos ao macOS e o monitor aparece com seu nome nos Ajustes do Sistema.
- **Troca de modo** em DisplayPort e HDMI, a partir dos modos do EDID do monitor: HDMI até 600 MHz (HDMI 2.0, com scrambling, para
  um monitor que anuncia SCDC), DisplayPort com o link retreinado pelo kext para modos acima do que o firmware treinou (2560x1440
  a 144 Hz, 3840x2160 a 60 Hz). Altas taxas de atualização (1920x1080 a 120 e 144 Hz). Para uma tela de boot no primeiro conector
  DisplayPort da placa, o kext calcula sozinho os timings do mecanismo de vídeo, para qualquer modo até 3840x2160 e um clock de
  pixel de 1080 MHz.
- **Várias telas**: até três além da tela de inicialização (`rdna4-heads`), duas testadas ao mesmo tempo. O próprio kext acende os
  pipes extras, com sequências de registradores geradas a partir do próprio código DCN 4.01 do Linux: HDMI em qualquer conector HDMI,
  DisplayPort com o treinamento de link próprio do kext (`rdna4-head2dp=1`), monitores HDMI atrás de adaptadores DP++ passivos.
- **Hot-plug** da segunda tela: desconectá-la a deixa offline no macOS, conectá-la a acende de novo, inclusive quando
  ela passa para o outro conector HDMI. No Tahoe a tela precisa estar conectada na inicialização ([Problemas conhecidos](#problemas-conhecidos)).
- **HiDPI e modos escalados**, maiores que o monitor ("parece 2560x1440" num monitor 4K), escalados na placa.
- **Cursor por hardware** em todas as telas, inclusive HiDPI (o WindowServer então não redesenha nada quando o ponteiro se move).
- **Taxa de atualização variável (FreeSync)** em monitores DisplayPort que a aceitam (48-144 Hz nos dois da máquina de testes), nas taxas de atualização
  mais altas do monitor, inclusive com HDR ativado.
- **HDR** numa tela de inicialização DisplayPort cujo EDID aceita HDR10: o macOS o oferece em Telas, e o monitor recebe os metadados
  HDR (PQ) e BT.2020 a 10 bits por componente, também nos tamanhos HiDPI "parece" (a 60 Hz e na taxa de atualização máxima do monitor:
  desenhado com o dobro do tamanho e reduzido, nítido). HDR num tamanho abaixo do 4K do monitor roda no modo 4K dele com a
  mesma taxa de atualização, ampliado (mais suave).
- **Áudio via DisplayPort**: cada tela DisplayPort é uma saída de som, configurada a partir do seu próprio EDID, pelo próprio
  driver de áudio de GPU da Apple.
- **Repouso da tela e repouso do sistema**: as telas entram em repouso e acordam; o sistema entra em repouso e acorda com a área de trabalho de volta em
  todas as telas poucos segundos depois de apertar uma tecla (a placa é inicializada de novo do zero após a perda de
  energia).
- **Partida a frio**: o display engine pode ser iniciado com o firmware de vídeo próprio do kext e aceso do zero, mesmo
  após um reset da placa (`rdna4-dmubload`, `rdna4-dcninit`, `rdna4-coldboot`).

### Metal

O driver tem seu próprio driver Metal para a placa: um plug-in Metal (`AMDRadeonRDNA4MTLDriver.bundle`) que o
Metal.framework da Apple carrega, rodando no acelerador e no envio de comandos próprios do driver — Metal nativo, sem GPU virtual.
O WindowServer e os apps o usam por padrão (`src/kext/common/trial.cpp`; `rdna4-accel`, `rdna4-nativews`). Os shaders chegam como AIR da
Apple e são traduzidos para gfx1201 por um auxiliar (`src/gpubundle/helpers/air2amdgpu/air2amdgpu.cpp`, LLVM).

- A área de trabalho: o WindowServer compõe na placa, com a varredura (scanout) feita pelo display engine da placa. A janela de login, o
  Dock, o Liquid Glass com seu vidro desfocado, as janelas dos apps, os papéis de parede animados.
- Computação (inclusive dispatches indiretos) e blits; desenhos de todas as formas (indexados, instanciados, indiretos,
  primitive restart), vertex descriptors (inclusive strides dinâmicos), até oito colour attachments, blending (inclusive
  dual-source blending), os testes de profundidade e de stencil, multisampling 2x, 4x e 8x, sRGB, texturas com níveis de
  mip, texture views e arrays, texturas 3D, IOSurfaces.
- **Ray tracing**: estruturas de aceleração (triângulos, caixas delimitadoras, curvas e instâncias), ray queries e funções de
  interseção em shaders, nos aceleradores de raios da placa — as sombras com ray tracing do MetalQuake.
- Jogos 3D: MetalQuake em HDR em uma tela 4K a cerca de 160 quadros por segundo.
- Mesh shaders e object shaders, tesselação, ponteiros de função, bibliotecas dinâmicas, binary archives, indirect
  command buffers (codificados pela CPU ou por um shader), occlusion queries, raster order groups, placement heaps, MSAA
  8x, texturas comprimidas em BC e timestamps da GPU.
- WebGL no Safari e no Chrome (o processo de GPU em sandbox do Safari tem permissão para carregar o bundle graças a `rdna4-webkitgpu`, ativado por
  padrão).
- `tools/metal/m1/mtlprobe.m` o verifica (`mtlprobe all`).

**A GPU paravirtual da Apple** (o padrão antes da 0.4.0; agora `rdna4-accel=0 rdna4-pvgpu=1`) é mantida como alternativa:
o macOS traz um driver Metal para a GPU paravirtual das suas máquinas virtuais (`AppleParavirtGPU`), e com `make PVGPU=1`
o kext faz o papel de host dela na placa (`src/kext/pvgpu/pvgpu.cpp`), rodando o fluxo de comandos da Apple na RX 9070. Ela não tem ray
tracing, Metal heaps, argument buffers nem indirect command buffers, e dá aos shaders no máximo 16 texturas por estágio, então
alguns apps (o WebGL do Chrome via Dawn) não rodam nela.

### OpenGL

O OpenGL 4.1 do macOS roda sobre Metal (`AppleMetalOpenGLRenderer`), e portanto na placa pelo dispositivo Metal do driver
(`rdna4-accelgl`, ativado por padrão), de modo que programas OpenGL desenham na placa sem alterações: kitty, Mixxx, Sublime Text. Somente
o renderizador do Tahoe 26.6.2 (o kext o corrige ao carregar).

### Vulkan

- **Via MoltenVK** sobre Metal: apps e jogos Vulkan rodam como em qualquer Mac. O dispositivo Metal próprio do driver
  tem Metal argument buffers, então o MoltenVK roda nele sem alterações; no driver paravirtual da Apple (que não os tem)
  `src/gpubundle/vulkan/moltenvk/install.sh` (uma vez por usuário) os desativa.
- **RADV**, o driver Vulkan do Mesa, compilado para macOS (`make mesa`, `src/gpubundle/vulkan/`): Vulkan na placa sem
  Metal, em janelas (`VK_EXT_metal_surface`), até seis programas ao mesmo tempo. Programas que usam o loader do Khronos
  o encontram pelo manifesto no bundle do driver (abaixo); `src/gpubundle/vulkan/radv-app.sh` cria uma cópia de um app
  compilado com MoltenVK que roda no RADV.

### Vídeo

O motor de vídeo da placa (VCN 5.0) e o decodificador JPEG, pelo Vulkan Video do RADV:

- **Decodificação para o vídeo do próprio macOS** (VideoToolbox: QuickTime Player, Safari, as pré-visualizações do Fotos): H.264, HEVC (Main, Main
  10, imagens HEIC), VP9 (8 e 10 bits) e AV1 (8 e 10 bits), até 4K, e motion JPEG.
- **Codificação** pelos próprios codificadores por hardware do VideoToolbox ("Apple H.264 (HW)", "Apple HEVC (HW)") e pelo codificador AV1 próprio
  do driver (8 bits 4:2:0, cerca de 500 fps em 1080p), de modo que as exportações do AVFoundation e os apps que pedem
  codificação por hardware usam a placa. As gravações de tela (a barra do Captura de Tela, QuickTime, `screencapture -v`)
  também são codificadas na placa.
- `ffmpeg -hwaccel vulkan` decodifica e codifica na placa pelo RADV.

Ativado por padrão; `rdna4-vcn=0` deixa o motor de vídeo desligado, `rdna4-gva=0` mantém o vídeo do próprio macOS em software. `docs/vcn-plan.md` e
`docs/jpeg-plan.md` têm os detalhes.

### Upscaling e configurações de jogos

- **MetalFX** na placa: seu upscaler espacial como AMD FSR 1 e seu upscaler temporal como AMD FSR 3.1 (as configurações de MetalFX do Quake II e do
  MetalQuake).
- Na aba Tweaks do [RDNA4 Gadget](#rdna4-gadget): **Super Resolution** (FSR 1 para jogos desenhados abaixo do tamanho da tela, com uma escala de renderização),
  **Anti-Lag** (Anti-Lag 2 para jogos Vulkan que o incorporam).

### Escalonamento

O trabalho gráfico de cada app vai para uma fila de hardware própria, escalonada pelo firmware MES da placa (`rdna4-mes`, ativado por
padrão; `rdna4-mes=0` coloca todos os apps no único ring gráfico, como antes). A fila do WindowServer é mantida curta
(`rdna4-mesdepth=1`), para que o quadro de um app não espere atrás de vários do WindowServer. Um app Vulkan (RADV) mantém apenas um
envio por vez no ring gráfico (`rdna4-n48ndepth=1`), para que a área de trabalho não espere atrás da fila de um jogo; `sudo
sysctl debug.rdna4_n48nmes=1` (ou `rdna4-n48nmes`) dá aos apps Vulkan filas MES próprias em vez disso, como teste.
`tools/rig/gpu-timeline.py` registra o que rodou na placa e quando.

### Computação

`rdna4-run` e `librdna4` rodam kernels gfx1201 (como o clang os compila) na placa a partir de programas executados como root:
buffers na VRAM, transferências DMA, um dispatch 3-D, cada cliente num espaço de endereçamento próprio. SGEMM a 10-12 TFLOPS, as
unidades de matriz (WMMA) a 99 TFLOPS em FP16. Veja *Runtime de computação* abaixo.

### Aprendizado de máquina (MLX)

**Experimental, desde a 0.5.10.** O [MLX](https://github.com/ml-explore/mlx) da Apple, compilado para x86_64 com o backend Metal
ativado (uma linha do seu `CMakeLists.txt`), roda no dispositivo Metal do driver. Todas as 72 operações que `test/mlx-ops.cpp`
verifica dão os resultados corretos, e os números aleatórios (`mx.random`) funcionam. Uma multiplicação de matrizes 4096x4096
chega a cerca de 28 TFLOPS em FP32 e, nas unidades de matriz da placa, a 124 TFLOPS em FP16.

BF16 também usa as unidades de matriz, e multiplicações de matrizes quantizadas estão entre as operações verificadas. Até agora
só operações isoladas foram testadas, não um modelo completo, como um modelo de linguagem.

### Energia

- O firmware de gerenciamento de energia executa seus recursos: o clock gráfico acompanha a carga (3,2 GHz sob carga, cerca de
  250 MHz ocioso), e os clocks de vídeo são mantidos no que as telas precisam.
- Sensores: temperatura, potência, clocks e atividade (`rdna4-run sensors`), também nas `PerformanceStatistics` do acelerador sob
  as chaves que os drivers AMD da Apple usam, de modo que o histórico de GPU do Monitor de Atividade, o AMD Power Gadget e o iStat os leem.
- **GFXOFF**: o bloco gráfico é desligado quando fica ocioso por 100 ms (cerca de 3 W a menos enquanto a tela está parada;
  `rdna4-gfxoff=0` o desativa), também enquanto o MES escalona as filas dos apps (`sudo sysctl debug.rdna4_mesgfxoff=0` o mantém
  ligado nesse caso). Enquanto um app (não o WindowServer) trabalha, ele fica ligado: por 250 ms após um desenho e 2 s após um dispatch de computação
  (`debug.rdna4_gfxoff_gfx_ms`, `debug.rdna4_gfxoff_ms`), e o trabalho de computação pede ao firmware de gerenciamento de energia seu
  perfil COMPUTE (`debug.rdna4_workload`). O clock de memória escala com as telas ligadas.
- **Controle das ventoinhas**: a curva da própria placa ou uma personalizada de cinco pontos, incluindo zero RPM ([RDNA4 Gadget](#rdna4-gadget)).
- Configurações persistentes: `sudo sysctl debug.rdna4_settings="on rdna4-gfxcap=2000"` (a variável NVRAM `rdna4-settings`), aplicadas a
  cada inicialização com prioridade menor que um argumento de boot de mesmo nome, para `rdna4-pvcursor`, `rdna4-accelgl`, `rdna4-head2dp`, `rdna4-pvfast`,
  `rdna4-hotplug` e `rdna4-gfxcap`. Uma inicialização que não dura dois minutos as desativa.

## RDNA4 Gadget

<div align="center">

![RDNA4 Gadget: as leituras na barra de menus e as abas Driver, Tweaks, Fans e Gadget](../images/gadget.gif)

</div>

Um app de barra de menus para a placa e o driver. O instalador coloca o `RDNA4Gadget.app` em /Applications; `make gadget` o compila
a partir de `src/gadget`. Ele precisa do macOS 13 ou posterior.

- **Leituras**: a temperatura da placa, e sua potência se você quiser, na barra de menus. Um clique mostra o hotspot, os clocks da GPU e
  da memória, a carga, a ventoinha e a memória de vídeo em uso, com gráficos da temperatura e da potência dos últimos dois minutos.
- **Driver**: a versão instalada ao lado da release mais recente, com uma notificação quando sai uma nova. Ele instala, atualiza
  e remove o driver: o kext vai para a EFI pela qual o OpenCore inicializou, e o `config.plist` antigo é guardado para que se possa
  voltar atrás. Builds de teste só são oferecidas se você pedir.
- **Tweaks**: Super Resolution (AMD FSR 1) com uma escala de renderização e nitidez, MetalFX via AMD FSR, FSR 4 para jogos do Windows
  no Wine, Anti-Lag e Anti-Lag 2.
- **Fans**: a curva de ventoinha da própria placa ou uma personalizada de cinco pontos, e se a ventoinha para quando a placa está fria (zero RPM).
- **Outros plug-ins de GPU**: as chaves SMC de um plug-in de GPU do VirtualSMC (`TGDD`, `TG0P`, ...) são mostradas quando existe um.
- **Idiomas**: o app segue o idioma do macOS, nos mesmos 18 idiomas deste README.

## Instalação

A partir da 0.6.0, o instalador faz tudo, inclusive a partição EFI:

1. Deixe o **Lilu 1.7.1 ou mais recente** ativado em `Kernel → Add` e ajuste `csr-active-config`, `SecureBootModel` e
   a BIOS como em [Configurações do OpenCore](#configurações-do-opencore): o instalador avisa sobre os dois primeiros
   e não altera nenhum. Mantenha num pendrive uma cópia da sua EFI que você sabe que funciona.
2. Abra o `AMDRadeonRDNA4-<version>.dmg` e o pacote dentro dele. Ele não é assinado, então o macOS o recusa na
   primeira vez: vá em **Ajustes do Sistema → Privacidade e Segurança** e clique em **Abrir Mesmo Assim**. Ou no
   Terminal: `sudo installer -pkg AMDRadeonRDNA4-<version>.pkg -target /`.
3. Ele encontra a partição EFI de onde o OpenCore iniciou, monta-a, copia o kext para lá, adiciona-o ao `config.plist`
   depois do Lilu, desativa outros kexts gráficos e ajusta `boot-args`, `NVRAM → Delete` e `ResizeAppleGpuBars`. O
   `config.plist` e o kext antigos ficam em `EFI/rdna4-backups`. Se não puder fazer isso com segurança (sem Lilu, com
   vault, OpenCore em duas partições), ele diz o motivo e não altera nada.
4. Reinicie.

### Manualmente

1. Use o **Lilu 1.7.1 ou mais recente**.
2. Copie `AMDRadeonRDNA4.kext` (de uma release, ou de `Build/AMDRadeonRDNA4-<version>-RELEASE/`) para `EFI/OC/Kexts/` e adicione
   uma entrada em `Kernel → Add` **depois do Lilu**:

   | Chave | Valor |
   |-----|-------|
   | `BundlePath` | `AMDRadeonRDNA4.kext` |
   | `ExecutablePath` | `Contents/MacOS/AMDRadeonRDNA4` |
   | `PlistPath` | `Contents/Info.plist` |
   | `Arch` | `x86_64` |
   | `Enabled` | `true` |

   Não há assinatura de código, alteração do SIP nem aprovação de kext envolvida: o OpenCore o injeta na boot collection como o próprio
   Lilu.
3. Desative outros kexts de GPU (WhateverGreen) para que nada mais reivindique a placa.
4. *(Opcional)* O dump completo de 2 MiB da flash da placa como `ATY,bin_image` sob o caminho PciRoot da GPU em `DeviceProperties`.
   Sem ele, o driver lê o IP discovery da VRAM e a VBIOS da ROM de expansão PCI (`Discovery,Source` no
   ioreg indica qual).
5. **Afrouxe o SIP e o AMFI** para que o macOS carregue o bundle de espaço de usuário do driver. O kext e o bundle são assinados ad hoc, não
   pela Apple, e o bundle fica em `/Library/GPUBundles` (o único lugar de onde o Metal carrega um driver de terceiros), então
   duas concessões são necessárias — as mesmas de que todo driver comparável (incluindo o driver NVIDIA do nullmoth) precisa:
   - **Filesystem Protections desativadas** em `csr-active-config` (bit `0x2`). Um binário de plataforma da Apple como o WindowServer
     não mapeia uma biblioteca que não seja da Apple enquanto elas estão ativas, e é isso que faz o `amfi_get_out_of_my_way` ter efeito
     de fato; não dá para contornar isso a partir do kext (testado exaustivamente no Tahoe 26.6.2). Um Hackintosh já roda com
     a assinatura de kexts desativada (bit `0x1`), então `csr-active-config = 03000000` é o mínimo habitual (o driver do nullmoth usa o
     mais permissivo `0A430000`).
   - **AMFI afrouxado** para que as assinaturas ad hoc sejam aceitas, de uma destas formas:
     - `amfi_get_out_of_my_way=0x1` em `boot-args` (o mais simples, o que o principal sistema de testes usa), ou
     - [`AMFIPass.kext`](https://github.com/dortania/OpenCore-Legacy-Patcher/blob/main/payloads/Kexts/Acidanthera/AMFIPass-v1.4.1-RELEASE.zip)
       em `Kernel → Add` depois do Lilu — ele mantém a validação de bibliotecas do AMFI ativa no resto do sistema. Num macOS
       mais novo do que a compilação do kext conhece (o Tahoe precisa disso com a v1.4.1), adicione `-amfipassbeta` a `boot-args`.
6. Instale o driver de espaço de usuário (Metal, OpenGL, Vulkan) a partir do `AMDRadeonRDNA4-<version>.pkg` da **mesma
   release** do kext, com **Kernel extension** desmarcado em **Personalizar**, e depois reinicie. O que ele instala:
   [Metal, OpenGL e Vulkan](#metal-opengl-e-vulkan).

Mantenha uma cópia funcional da sua EFI num pendrive enquanto testa. `rdna4-off=1` desativa o plugin e `-liluoff` todos os
plugins do Lilu; o macOS então roda seu framebuffer padrão.

### Configurações do OpenCore

**Instale o macOS primeiro**, com o kext desativado ou com `rdna4-off=1`. O instalador do macOS e o Recovery não têm o driver
Metal do pacote. Depois ative o kext e instale o pacote.

| Configuração | Valor | Por quê |
|---|---|---|
| Lilu | 1.7.1 ou mais recente, em `Kernel → Add` antes deste kext | Versões mais antigas do Lilu se desativam no macOS 26 |
| Outros kexts de GPU | WhateverGreen, NootRX e cópias antigas deste driver desativados, com seus boot-args removidos | Só um driver pode reivindicar a placa |
| `Misc → Security → SecureBootModel` | `Disabled` | O Apple Secure Boot recusa kexts que a Apple não assinou |
| `csr-active-config` | `03000000` ou mais permissivo | O bit `0x2` permite que o WindowServer carregue o driver Metal |
| `boot-args` | `amfi_get_out_of_my_way=0x1` (ou AMFIPass), sem opções `rdna4-*` antigas | Os padrões não precisam de opções do driver |
| `NVRAM → Delete → 7C436110-AB2A-4BBB-A880-FE41995C9F82` | liste `boot-args` e `csr-active-config` | Caso contrário, o OpenCore mantém o valor armazenado e registra `ignored, exists` |
| BIOS | Above 4G Decoding ativado, CSM desativado | As aberturas da placa precisam disso |
| Resizable BAR | Ativado ou desativado na BIOS. Com ele ativado, `Booter → Quirks → ResizeAppleGpuBars` = `-1` (os 16 GiB completos) no macOS 26.5, 26.6 e 26.7.3, `10` (1 GiB) nos demais; `0` dá 256 MiB | O driver PCI da Apple limita um BAR a 1 GiB; o kext remove esse limite no macOS 26.5, 26.6 e 26.7.3 (`rdna4-rebar=0` o mantém). Nas outras versões, `-1` com o Resizable BAR ativado deixa sem área de trabalho. Com o BAR completo, os buffers de upload ficam na VRAM. 256 MiB, 1 GiB e 16 GiB foram testados |
| USB | Um mapa de portas (no Tahoe, USBToolBox 1.2.0 ou mais recente) | Sem um, o teclado e o mouse podem nem funcionar |
| Repouso do sistema | Se o USB não acordar a máquina: USBWakeFixup e um `SSDT-USBW` para o GPE da sua placa-mãe | Algumas placas-mãe acordam o USB por um GPE que nada reivindica (GPE 8 no principal sistema de testes) |

`tools/package/efi.sh` (também em `Contents/Resources` do bundle do driver) é o que o instalador executa. Ele encontra
e monta a partição EFI de onde o OpenCore iniciou, aplica a ela as partes de kext, boot-args, `NVRAM → Delete` e
`ResizeAppleGpuBars` desta tabela, e mantém um backup; `--efi /Volumes/EFI` indica, em vez dela, uma já montada. Ele
informa o SIP e o Secure Boot sem alterá-los. Mesmo assim, mantenha sua cópia no pendrive e experimente primeiro com
`--dry-run`:

```bash
sudo sh tools/package/efi.sh install --kext AMDRadeonRDNA4.kext --dry-run
```

Verificar uma config sem alterá-la:

```bash
sudo sh tools/package/efi.sh check
```

Voltar ao `config.plist` e ao kext de antes da última instalação:

```bash
sudo sh tools/package/efi.sh remove
```

### Atualizando a partir da 0.3.3

A 0.4.0 não precisa de boot-args: o que a 0.3 pedia está embutido, e sua área de trabalho agora fica no acelerador próprio do driver
(`rdna4-accel=4`), não na GPU paravirtual da Apple. **Remova os boot-args do driver da 0.3** de `boot-args` no `config.plist`
(`NVRAM → Add → 7C436110-AB2A-4BBB-A880-FE41995C9F82`), e mantenha `boot-args` listado em `NVRAM → Delete` para esse GUID (ou
resete a NVRAM) para que o novo valor seja usado. Em particular:

- `rdna4-pvgpu=1`: se deixado, ele sobe a GPU paravirtual da Apple ao lado da área de trabalho nativa.
- `rdna4-compute=7`, `rdna4-gfx=2`, `rdna4-vm=1`, `rdna4-vmshared=…`, `rdna4-pvgpu-disp=…`, `rdna4-pvgpu-delay=…`, `rdna4-pvfast=1`,
  `rdna4-pvgl=…`, `rdna4-accel=4`, `rdna4-nativews=…`, `rdna4-dmubload=1`, `rdna4-dcninit=1`, `rdna4-head2dp=1`,
  `rdna4-syssleep=1`: agora são os padrões.

Mantenha apenas um boot-arg que altere um padrão de propósito ([Argumentos de boot](#argumentos-de-boot)), e os que não são do
driver (`amfi_get_out_of_my_way=0x1`, os do Lilu). Depois instale o kext e o pacote da mesma release (o passo 6 acima
substitui os scripts de instalação por componente da 0.3) e reinicie.

A 0.4.0 também traz o bundle Metal em `/Library/GPUBundles`, que a 0.3.3 não tinha, então **o SIP e o AMFI precisam ser afrouxados
como no passo 5 acima** mesmo que a 0.3.3 rodasse sem isso. Sem isso, a inicialização chega ao espaço de usuário e então entra em loop com
`disallowing unsupported code signature page shift` e `unable to create a validated cs_blob object`: é o WindowServer
recusando o bundle, não o driver travando.

### Metal, OpenGL e Vulkan

O `AMDRadeonRDNA4-<version>.pkg` (passo 6 acima) acompanha cada release; para compilá-lo: `make PVGPU=1 all metal-helper mesa
package` (o tradutor de shaders compila o LLVM para x86_64 em `Build/llvm` na primeira vez, o que leva um tempo). No painel
**Personalizar** do instalador, os logs de inicialização e o Vulkan podem ser deixados de fora. Ele instala:

| Opção | O quê |
|--------|------|
| Kernel extension (o kext) | o kext e suas configurações na partição EFI; desmarque para fazer a EFI manualmente |
| Driver Metal (obrigatório) | o bundle do driver abaixo; os LaunchDaemons `org.rdna4.air2amdgpu` (o tradutor de shaders para o WindowServer, log `/var/log/rdna4-air2amdgpu.log`) e `org.rdna4.iop` (configura o CoreDisplay a cada inicialização, log `/var/log/rdna4-iop.log`); `/usr/local/bin/rdna4-run` |
| Logs de inicialização | o LaunchDaemon `org.rdna4.logd`: o log do kernel de cada inicialização em `/var/log/rdna4` |
| Vulkan (RADV) | o manifesto do RADV em `/usr/local/share/vulkan/icd.d`, onde o loader Vulkan do Khronos procura |

Ele substitui o que os scripts por componente da 0.3 instalavam. Para removê-lo:
`sudo sh /Library/GPUBundles/AMDRadeonRDNA4MTLDriver.bundle/Contents/Resources/uninstall.sh` (antes, ele desativa o kext na EFI).

O driver de espaço de usuário é um único bundle, `AMDRadeonRDNA4MTLDriver.bundle`, instalado em `/Library/GPUBundles`, o único lugar
de onde o Metal carrega um driver de terceiros:

| Em `Contents/` | O quê |
|----------------|------|
| `MacOS/AMDRadeonRDNA4MTLDriver` | o driver Metal; o kext o indica ao Metal (`MetalPluginName`) |
| `Frameworks/AMDRadeonRDNA4.framework` | `librdna4`, o cliente do runtime do kext, com seus headers e a ABI do kext para a qual foi compilado |
| `Frameworks/libvulkan_radeon.dylib` | RADV; `Resources/radeon_icd.json` é seu manifesto para o loader Vulkan do Khronos |
| `Helpers/` | o tradutor de shaders `air2amdgpu`, `rdna4-run`, `rdna4-iop`, `rdna4-logd`, `rdna4-fan-apply` |
| `PlugIns/RDNA4VideoDecoders.bundle` | os decodificadores de vídeo que o VideoToolbox carrega |

Tudo fica dentro do bundle: o sandbox do WindowServer não permite que ele mapeie bibliotecas de `/Library/Frameworks`. O Metal
só carrega um bundle de `/Library/GPUBundles` com a proteção do sistema de arquivos do SIP desativada (`csr-active-config` bit 1). O kext
e o bundle precisam vir da mesma release (a 0.4.0 renomeou o bundle de `AMDRadeonRDNA4Metal.bundle`).

Para desenvolvimento, `sudo src/gpubundle/install.sh <bundle>` substitui apenas o bundle do driver por um de uma compilação.

Nenhum boot-arg é necessário: os padrões do driver (`src/kext/common/trial.cpp`) são a área de trabalho acelerada, com o WindowServer e o Metal no acelerador
próprio do driver. Para usar a GPU paravirtual da Apple na placa (a área de trabalho de antes da 0.4.0), defina `rdna4-accel=0 rdna4-pvgpu=1`.

## Argumentos de boot

Todos sem hífen inicial (`name=1`). Os recursos acima são ativados por padrão; estes os desativam ou os alteram (`=0` desativa qualquer
padrão).

| Boot-arg | Efeito |
|----------|--------|
| `rdna4-off=1` | O plugin não intercepta nada e não inicia nada, nem mesmo seu log; o macOS roda seu framebuffer padrão. |
| `rdna4-modeset=0` | Apenas o modo de inicialização; sem troca de modo. |
| `rdna4-head2=0` | Nenhuma tela além da tela de inicialização. |
| `rdna4-heads=<n>` | Quantas telas além da tela de inicialização (1-3; padrão: uma por conector). |
| `rdna4-head2dp=0` | Nenhuma tela em DisplayPort além da tela de inicialização (uma conectada após a inicialização não recebe tela acelerada). |
| `rdna4-hotplug=0` | Sem hot-plug da segunda tela (`1`: apenas registra no log seu pino). |
| `rdna4-syssleep=0` | O macOS recusa o repouso do sistema (como para qualquer placa não suportada). |
| `rdna4-vrr=0` | Sem taxa de atualização variável (FreeSync), e com isso sem HDR (o macOS precisa da faixa de timing que ela traz). |
| `rdna4-hdr=0` | Sem modos HDR. |
| `rdna4-audio=0` | Sem áudio via DisplayPort (a função de áudio da placa fica com o macOS). |
| `rdna4-gfxoff=0` | O bloco gráfico não é desligado quando ocioso (GFXOFF, cerca de 3 W a menos enquanto a tela está parada). |
| `rdna4-hdcp=0` | Sem HDCP: o link com os monitores DisplayPort não é criptografado. |
| `rdna4-nosleep=1` | O repouso da tela não faz nada (a tela continua ligada). |
| `rdna4-rot180=1` | Lê o scanout da tela de inicialização girado 180 graus (HUBP `DCSURF_SURFACE_CONFIG.ROTATION_ANGLE`) e espelha o cursor por hardware junto, para um painel montado invertido (desativado por padrão; `sysctl debug.rdna4_rot180=0/1` alterna em tempo real). |
| `rdna4-noedid=1` | Sem leitura de EDID (para um monitor que se comporta mal no DDC). |
| `rdna4-boot4k=0` | Uma tela de inicialização HDMI atrás de um adaptador DP++ passivo fica no que o firmware acendeu. |
| `rdna4-accelbare=<0,1>` | Se o WindowServer vê os framebuffers do driver sem monitor (`0`, o padrão antes do Tahoe: um monitor conectado depois aparece) ou não (`1`, o padrão no Tahoe). |
| `rdna4-hpdmask=<bits>` | Pinos de hot-plug tidos como baixos (bit 0 HPD1), também `sysctl debug.rdna4_hpdmask`: um monitor desconectado e reconectado sem mexer no cabo, para testar o hot-plug. |
| `rdna4-dpdual-khz=<kHz>` | O clock TMDS que se considera que um adaptador DP++ passivo suporta. |
| `rdna4-accel=0` | O WindowServer não fica no acelerador próprio do driver (padrão 4; após uma inicialização em que ele não sobreviveu, a próxima o deixa de fora). |
| `rdna4-earlypresent=0` | Os commits do WindowServer esperam até que seus desenhos estejam no ring, como antes (padrão: em vez disso, seus presents esperam, para que ele possa desenhar o quadro da próxima tela enquanto isso). |
| `rdna4-headvbl=0` ou `=1` | Interrupções VBL dos blanks verticais das telas no acelerador próprio do driver, desativadas ou ativadas (o tempo de VBL do IOFramebuffer, pelo qual os display links avançam, acompanha então a tela). Ativadas por padrão antes do Tahoe, desativadas no Tahoe. |
| `rdna4-accelgl=0` | OpenGL em software no acelerador próprio do driver (padrão 1: o renderizador GL-on-Metal da Apple no dispositivo Metal do driver; `sysctl debug.rdna4_accelgl` o alterna para apps iniciados depois). |
| `rdna4-webkitgpu=0` | Deixa o processo de GPU em sandbox do Safari com a política do sistema (padrão ativado: ele tem permissão para carregar o bundle do driver, então o WebGL roda na placa). |
| `rdna4-mes=0` | O trabalho gráfico de todos os apps no único ring gráfico, não em filas MES próprias (padrão 6; `rdna4-mesdepth=<n>`: quantos command buffers do WindowServer sua fila comporta, padrão 1, 0 = sem limite; `rdna4-n48ndepth=<n>`: quantos envios de um app Vulkan (RADV) o ring gráfico comporta de uma vez, padrão 1, 0 = sem limite). |
| `rdna4-appheld=0` | Os quadros das janelas dos apps (drawables de CAMetalLayer) desenhados na memória do host, não na VRAM (o WindowServer então os lê pelo barramento); `rdna4-nativeheld=0` tem o mesmo efeito. O kext informa ambos ao driver Metal, de modo que apps em sandbox, que não conseguem ler os boot-args, também os seguem. |
| `rdna4-vcn=0`, `rdna4-gva=0` | Sem vídeo por hardware (o motor de vídeo e o decodificador JPEG para o Vulkan Video, padrão ativado); o vídeo do próprio macOS (VideoToolbox) em software (padrão: na placa). |
| `rdna4-presentasync=1` | As cópias e o escalonamento dos presents no segundo motor DMA da placa e numa fila de computação, fora do ring gráfico (`sysctl debug.rdna4_presentasync` alterna em tempo real). |
| `rdna4-gfxcap=<MHz>` | O clock gráfico máximo (`0`: o da própria placa; também uma configuração persistente, veja *Energia*). |
| `rdna4-compute=<0-7>` | A etapa de inicialização da computação (padrão 7, com o runtime; 3: apenas o firmware de gerenciamento de energia e os clocks de vídeo; `0` desativado). |
| `rdna4-gfx=0`, `rdna4-vm=0` | Sem ring gráfico; sem espaço de endereçamento por cliente (ambos necessários para o Metal). |
| `rdna4-pvgpu=1` | A GPU paravirtual na placa (compilações com `make PVGPU=1`): Metal, OpenGL, Vulkan via MoltenVK (com `rdna4-accel=0`). |
| `rdna4-pvgpu-disp=<0-7>` | Quais telas são da GPU paravirtual (padrão 7: todas; o WindowServer compõe na placa). |
| `rdna4-pvgpu-delay=<s>` | Publica a GPU paravirtual este número de segundos após o plugin iniciar (padrão 5). |
| `rdna4-pvcursor=0` | Sem cursor por hardware (o WindowServer desenha o ponteiro em cada quadro). |
| `rdna4-pvgl=1` | OpenGL no dispositivo da GPU paravirtual (padrão desativado: na área de trabalho nativa o OpenGL roda no acelerador próprio do driver, `rdna4-accelgl`). |
| `rdna4-pvmac2=1` | O dispositivo paravirtual informa a família de GPU Mac 2: WebGL no Safari (o do Chrome ainda não roda). |
| `rdna4-pvscaled=0` | Sem modos escalados maiores que o monitor. |
| `rdna4-pvfast=0` | Cada tamanho na taxa de atualização mais próxima de 60 Hz, não na mais rápida. |
| `rdna4-linkup=1` | O link DisplayPort da tela de inicialização é treinado até o maior do monitor (HBR3) quando um modo precisa dele, para 2560x1440 a 200 e 240 Hz; `2`: também, na inicialização, um link que o firmware deixou degradado (desativado por padrão). |
| `rdna4-qhd2=<1-3>` | Um segundo monitor DisplayPort de 2560x1440 acima de 60 Hz: 1 até 144 Hz, 2 até 165 Hz, 3 até o que o link dele suporta (desativado por padrão). |
| `rdna4-dmubload=0`, `rdna4-dcninit=0`, `rdna4-coldboot=1` | O firmware de vídeo do firmware, não o próprio do kext; o display engine como o firmware o deixou, não iniciado do zero; uma partida a frio real a partir de uma placa resetada. |
| `rdna4-dispclk=<MHz>`, `rdna4-dcfclk=<MHz>`, `rdna4-uclk=<MHz>`, `rdna4-fclk=<MHz>` | Os mínimos de clock pedidos ao firmware de gerenciamento de energia (`rdna4-dispclk=0`: clocks inalterados, sem 4K). |
| `rdna4-vmshared=<0-2>`, `rdna4-hang=0` | Onde os jobs de computação rodam (2, o padrão: espaços de endereçamento de um pool, um por app; 1: duas filas de kernel compartilhadas e oito espaços de endereçamento); recuperação de um job travado desativada. |
| `rdna4-trap=0` | Sem tratador de traps para shaders: um shader que lê ou grava memória que não tem, ou que nunca termina, para o anel gráfico até reiniciar. |
| `rdna4-client-policy=root` | O cliente do runtime de computação apenas para root. Por padrão, também para o usuário logado e o WindowServer (os apps do dispositivo Metal nativo): só num espaço de endereçamento de GPU próprio (`rdna4-vm=1`) e sem as chamadas de vídeo, sensores e energia. |
| `rdna4-nativews=0`, `rdna4-nativeheld=0` | Com a GPU paravirtual: o plug-in Metal da Apple para o WindowServer (padrão 3: o próprio do driver); os alvos do WindowServer não mantidos na VRAM. |
| `rdna4-cursor=1` | Um cursor por hardware sem a GPU paravirtual (pelo driver de framebuffer da Apple). |
| `rdna4-trace=1` | Registra no log cada requisição que o driver de framebuffer da Apple faz ao nosso. |
| `rdna4-gputimeline=1` | Registra quando cada envio gráfico e Vulkan rodou (também `sysctl debug.rdna4_gputimeline`; `tools/rig/gpu-timeline.py` o lê). |
| `rdna4-pcidiag=1` | Registra no log o estado PCI da placa em torno do attach do driver. |
| `-rdna4dbg` | Log de depuração do Lilu para o plugin (compilações DEBUG do Lilu). |

Diagnósticos e experimentos (`rdna4-modedump`, `rdna4-dmubping`, `rdna4-dmubhist`, `rdna4-dmubver`, `rdna4-smuping`,
`rdna4-ihdump`, `rdna4-ih`, `rdna4-pspdump`, `rdna4-dptrain`, `rdna4-wakediff`, `rdna4-clocks`, `rdna4-coldprobe`,
`rdna4-lutbypass`, `rdna4-8bpc`, `rdna4-keepbpc`, `rdna4-pm`, `rdna4-sleeptest`, `rdna4-gfx*`, `rdna4-vm-*`, `rdna4-cursor*`,
`rdna4-pvgpu-class`, `rdna4-pvgpu-match`, `rdna4-accelcensus`, `rdna4-dscboot`, `rdna4-flip`, `rdna4-vbl`,
`rdna4-faultpage`, `rdna4-sleepkeep`, `rdna4-sleepabort`, `rdna4-steptrace`, `rdna4-ndrvdelay`, `rdna4-kextpoll`, `rdna4-jpegprobe`,
`rdna4-vpanub`, `rdna4-vrambench`, `rdna4-vrrprobe`, `rdna4-nativeapps`, ...) são descritos onde são usados em `src/` e
em `docs/` ([docs/index.md](../index.md)).

## Como funciona

Numa placa sem driver para macOS, o macOS controla o framebuffer do firmware com o `IONDRVFramebuffer` genérico da Apple e
seu NDRV de inicialização, que conhece um único modo e nada do monitor. Toda requisição que esse driver faz ao seu NDRV passa
por `IONDRVFramebuffer::doDriverIO`.

1. **Hook** (`src/kext/common/plugin.cpp`): o Lilu redireciona `doDriverIO`; framebuffers numa placa Navi 48 são respondidos pelo kext,
   todo o resto pelo código da Apple. (Um kext `IOFramebuffer` independente não consegue carregar: seu framework fica na
   kernel collection do sistema, o OpenCore injeta na de inicialização, e o Tahoe fecha `/Library/Extensions` para kexts
   assinados ad hoc.)
2. **Dispositivo** (`src/kext/display/device.cpp`): os registradores do BAR5, a VBIOS, o IP discovery, o pipe que o firmware acendeu, os
   EDIDs dos monitores, a tabela de modos.
3. **Respostas** (`src/kext/display/ndrv.cpp`): modos, timings, estado de conexão, EDID e energia da tela são respondidos a partir do estado
   do kext; o código da Apple mantém o lado do IOFramebuffer (cache de modos, console, gerenciamento de energia).
4. **Telas**: trocas de modo, pipes extras, treinamento de link e repouso vão para o display engine, principalmente por meio dos
   comandos do microcontrolador de vídeo (DMUB), como o `amdgpu` os faz (`src/kext/display/modeset.cpp`, `src/kext/display/pipe2/pipe2.cpp`,
   `src/kext/io/dp/dptrain.cpp`).
5. **Computação** (`src/kext/compute/compute.cpp`, `src/kext/compute/runtime.cpp`): o PSP carrega o firmware, e então o SMU, os motores gráfico e de
   computação, os motores de cópia e as tabelas de páginas da GPU sobem.
6. **Metal** (`make PVGPU=1`): por padrão, o kext publica seu próprio acelerador (`src/kext/accel/rdna4accel.cpp`,
   `src/kext/accel/ioaccel_thunks.S`) e indica ao Metal seu bundle de driver Metal, e o WindowServer e os apps rodam nele, com o
   fluxo de comandos enviado pelo runtime do kext (`src/kext/compute/n48nkext.cpp`) e os shaders traduzidos de AIR pelo
   `air2amdgpu`. Com `rdna4-accel=0 rdna4-pvgpu=1`, o kext faz em vez disso o papel de host do `AppleParavirtGPU` da Apple
   (`src/kext/pvgpu/pvgpu.cpp`), rodando seu fluxo de comandos na placa. De qualquer forma, o scanout das telas é feito pelo
   display engine da placa (`src/kext/pvgpu/pvscanout.hpp`).

O que cada camada encontrou é publicado no registro (`AtomBIOS,*`, `Discovery,*`, `Pipe,*`, `Modes,Count`,
`VRAM,TotalMB`, ...), visível com `ioreg`.

## Runtime de computação

Com `rdna4-compute=7` o kext publica `RDNA4ComputeService`, e programas executados como root podem rodar kernels gfx1201 como o
clang os compila (`clang -target amdgcn-amd-amdhsa -mcpu=gfx1201`, depois `ld.lld -shared`):

```sh
sudo rdna4-run info                   # stage, heap, the client's address space
sudo rdna4-run selftest               # kernels with LDS and barriers, every result checked
sudo rdna4-run bench                  # transfers, VRAM bandwidth, SGEMM and WMMA against the CPU
sudo rdna4-run sensors                # temperature, power, clocks
sudo rdna4-run load k.hsaco my_kernel # load a code object, describe a kernel
```

Em C, `src/gpubundle/include/librdna4.h`:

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

Os kernels recebem seus kernargs, até 64 KiB de LDS por work-group e até 16 KiB de memória scratch por lane; os que pedem
ponteiros de dispatch ou de fila são recusados no carregamento, com o motivo no log do kernel.

## Compilação

Clone com os submódulos (`git clone --recursive`, ou `git submodule update --init`; eles ficam em `lib/`).

```sh
tools/build/fetch-linux.sh      # once: the parts of Linux the kext builds from (lib/linux, sparse)
tools/build/fetch-firmware.sh   # once: AMD's firmware for the compute bring-up (both chips' sets), into lib/linux-firmware/amdgpu/
make                            # the kext and the programs (x86_64, macOS 11 and later)
make PVGPU=1                    # the Metal path: the driver's own Metal driver by default (OpenGL, Vulkan via MoltenVK), paravirtual with rdna4-pvgpu=1
make PVGPU=1 metal-helper       # the shader translator for it
make mesa && make vkcube        # RADV and Khronos's vkcube
make metal-driver               # AMDRadeonRDNA4MTLDriver.bundle: the Metal driver with librdna4, RADV and the helpers
make package                    # AMDRadeonRDNA4-<version>.pkg e .dmg: o kext, o bundle e seus daemons em um só instalador
make package GADGET=0           # the same without the menu bar app, which needs Xcode
make CONFIG=DEBUG               # unoptimised, with DEBUG defined
make test                       # host-side tests: parsers, EDID fixtures, the display engines' plans against Linux's
make clean                      # what make built (make distclean: all of Build/)
tools/build/amdxc64.sh          # optional: Proton's amdxc64.dll from lib/wine (sparse), for FSR 4 in D3D12 games under Wine
```

Os resultados vão para `Build/AMDRadeonRDNA4-<version>-<RELEASE|DEBUG>/` (o kext, o bundle do driver e `bin/` com os programas);
`make product-dir` imprime esse diretório. O `Makefile` funciona com o GNU make 3.81 que vem com o macOS e com o BSD make;
`AMDRadeonRDNA4.xcodeproj` é uma fachada para ele.

Sem o Xcode, as Command Line Tools dele bastam para `make metal-driver` e `make package GADGET=0`: o compilador que o macOS tem
para os apps cria então as bibliotecas Metal do bundle (`tools/metal/metalc.m`). Bibliotecas criadas assim precisam do macOS em
que foram criadas, ou de um mais recente: compile com o Xcode o que outras pessoas vão instalar.

No **Linux / WSL**, com um toolchain [osxcross](https://github.com/tpoechtrager/osxcross) feito a partir de um SDK do macOS
(o ld64 da Apple é necessário para bundles de kext): `tools/build/build-osxcross.sh`. `make test` só precisa do clang.

## Testes em uma VM

Compilações com `VMTEST=1` também assumem o `vmware-svga` do QEMU como seu (sem trabalho com registradores, um EDID de fixture, trocas de modo redimensionam a
tela da VM), para um guest [OSX-KVM](https://github.com/kholia/OSX-KVM):

```sh
tools/build/build-osxcross.sh VMTEST=1
tools/vm/vm-opencore.sh --kext "$(make -s product-dir VMTEST=1)"/AMDRadeonRDNA4.kext --lilu ~/kexts/Lilu.kext
```

`emu/` contém um modelo QEMU da RX 9070 XT (sua identidade PCI, BARs, o estado dos registradores que o GOP deixa, motores ativos
para o que o kext consulta, um driver GOP na sua option ROM), de modo que a compilação para a placa real roda seus próprios caminhos de código na
VM: `tools/vm/emu-build.sh`, depois `tools/vm/emu-boot.sh`. O dispositivo QEMU é GPL-2.0-or-later e o driver GOP
BSD-2-Clause-Patent; o resto do repositório é BSD-3-Clause.

## Documentação

O que é cada diretório e arquivo-fonte: [docs/index.md](../index.md). As notas de projeto e as medições da
GPU paravirtual estão em `docs/m0-pvgpu.md` e `docs/m1-stream.md`, as do driver Metal nativo em
`docs/native-metal-spike.md`.

## Desempenho

Medido em 2026-12-27 com a 0.6.0 em uma RX 9070 XT com Resizable BAR ativado, um Ryzen 7 9700X e o macOS Tahoe 26.6.2. Cada
valor é a mediana de três execuções.

**Um Mac com Apple M5 é a referência nos testes do projeto** (GPU de 8 núcleos, 16 GB, macOS 26.5.2): os testes de Metal em
`test/` também rodam nele, e os resultados da placa são comparados com os do driver da própria Apple. As tabelas trazem a
velocidade dele para comparação. Uma é uma placa de vídeo de desktop e a outra uma GPU embutida no processador, então elas
comparam as duas máquinas, não os dois drivers.

| Teste | RX 9070 XT | Apple M5 |
|---|---|---|
| Multiplicações com soma em FP32 | 40 TFLOPS | 3.0 TFLOPS |
| Um kernel que lê e grava buffers de 4 MiB | 3230 GB/s | 299 GB/s |
| Um kernel que lê e grava buffers de 256 MiB | 575 GB/s | 130 GB/s |
| Cópia de buffers de 4 MiB | 2220 GB/s | 300 GB/s |
| Cópia de buffers de 256 MiB | 574 GB/s | 133 GB/s |
| 1000 chamadas de desenho | 1.11 ms | 0.25 ms |
| 10000 chamadas de desenho | 11.2 ms | 0.77 ms |
| Construção da estrutura de aceleração de 131072 triângulos | 23 ms | 3.9 ms |
| Raios em colinas de 131072 triângulos, a partir de uma câmera | 6700 milhões/s | 3950 milhões/s |
| Raios em colinas de 131072 triângulos, em direções aleatórias | 2080 milhões/s | 2650 milhões/s |
| Raios em 131072 triângulos espalhados, a partir de uma câmera | 878 milhões/s | 1570 milhões/s |
| Raios em 131072 triângulos espalhados, em direções aleatórias | 514 milhões/s | 340 milhões/s |
| Raios em 2000 cópias de uma malha, a partir de uma câmera | 1530 milhões/s | 1960 milhões/s |
| Raios em 2000 cópias de uma malha, em direções aleatórias | 721 milhões/s | 1040 milhões/s |

As taxas de transferência contam os bytes lidos e os gravados. O M5 está à frente nas chamadas de desenho, na construção de
estruturas de aceleração e em quatro dos seis testes de raios.

| Jogos na placa | Resultado |
|---|---|
| vkQuake (MoltenVK), `timedemo demo1`, 1920x1080 | 139.5 fps |
| vkQuake2, `timedemo` `demo1.dm2`, 5120x2880 | 247 fps |
| OpenMW RTX, path tracing em Vulkan, 1920x1080, calculado em 1280x720 | 118.0 fps |

| MLX: Produto de matrizes | RX 9070 XT | Apple M5 |
|---|---|---|
| 1024x1024, FP32 | 14.1 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP32 | 25.4 TFLOPS | 2.8 TFLOPS |
| 4096x4096, FP32 | 28.0 TFLOPS | 2.8 TFLOPS |
| 1024x1024, FP16 | 29.7 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP16 | 84.9 TFLOPS | 2.9 TFLOPS |
| 4096x4096, FP16 | 124.1 TFLOPS | 3.1 TFLOPS |

A placa rodou o MLX 0.34.0. O M5 rodou o MLX 0.32.1 como o Homebrew o compila, sem os kernels para os aceleradores neurais do M5;
uma compilação que os tenha não foi medida. Quando uma das matrizes ou ambas são transpostas, FP32 roda de 14 a 31 TFLOPS na placa.

Os programas são `test/metal-bench.m`, `test/ray-bench.m` e `test/mlx-matmul.cpp`.

## Problemas conhecidos

### Monitores e modos

- No Tahoe, uma tela que não estava conectada na inicialização não acende quando é conectada depois: reinicie com ela
  conectada. (`rdna4-accelbare=0` mostra ao WindowServer as portas não usadas, como antes do Tahoe, onde isso funciona; não testado no
  Tahoe.)
- Os modos DisplayPort rápidos sem DSC só são calculados para uma tela de boot no primeiro conector DisplayPort da placa, até
  3840x2160. Em outros conectores, e em modos mais largos, a tela fica em um modo mais lento se a tabela do kext não tiver o
  timing. Uma issue com o nome do monitor e as linhas `modes:` do log basta para que ele seja adicionado.
- O Display Stream Compression (DSC, para modos como 3840x2160 a 120, 144 e 240 Hz) só funciona na tela de inicialização DisplayPort,
  no primeiro conector DisplayPort da placa, com o console do OpenCore no tamanho do próprio modo. Um console menor basta quando a tela é a única conectada. O 4K a 240 Hz pode
  faltar ao lado de uma segunda tela. O DSC não funciona numa segunda tela.
- Modos maiores que o console do OpenCore só funcionam numa tela de inicialização DisplayPort quando ela é a única tela conectada.
  Uma tela de inicialização HDMI fica no tamanho do console, exceto um monitor 4K atrás de um adaptador DP++ passivo. Definir
  `Resolution` do OpenCore como `Max` evita os dois casos.
- Sem DisplayPort MST (monitores em cadeia, hubs e docks MST).
- Sem HDMI 2.1 (FRL): o HDMI vai só até 600 MHz, 3840x2160 a 60 Hz.
- O HDR só roda numa tela de inicialização DisplayPort cujo EDID aceita HDR10, e os dados de masterização ficam a cargo do monitor.
- Sem áudio via HDMI.

### Gráficos, computação e vídeo

- Executar comandos codificados por um shader faz a CPU esperar pela placa, uma vez por execução. Um desenho com
  tesselação também, enquanto a placa ainda grava seus fatores.
- No modo paravirtual (`rdna4-accel=0 rdna4-pvgpu=1`) não há ray tracing, Metal heaps, argument buffers nem indirect command
  buffers, e há no máximo 16 texturas por estágio, por isso o WebGL do Chrome não roda. O driver nativo (o padrão) tem tudo isso.
- O OpenGL na placa precisa do renderizador do Tahoe 26.6.2; em outras versões do Tahoe, o OpenGL roda em software.
- Um quadro que já está rodando não pode ser interrompido: a placa só passa do trabalho gráfico de um app para o de outro entre
  um job e o seguinte, então um jogo pesado pode fazer a área de trabalho engasgar. Um desenho que nunca
  termina ocupa a placa por cerca de dois segundos; depois é encerrado e o app é avisado.
- Janelas do Chromium e do Electron às vezes mostram blocos de 64 pixels de uma imagem mais antiga (issue #114).
- O vídeo em navegadores pode perder quadros, visto com uma única tela (issue #112); `rdna4-headvbl=1` ajudou quem relatou o problema.
- Um stream VP9 ou AV1 que muda de tamanho entre quadros-chave (escalonamento de referência) não é decodificado, nem a super-resolução
  do AV1. Uma mudança de tamanho num quadro-chave é acompanhada.
- HDCP: conteúdo protegido (compras e aluguéis no app Apple TV, streams com DRM no Safari) não é reproduzido. O link com um
  monitor DisplayPort é criptografado com HDCP 2.2 ou 1.4 se o monitor for compatível (`rdna4-hdcp=0` desativa isso;
  [docs/hdcp-plan.md](../hdcp-plan.md)); via HDMI não há HDCP. De qualquer forma, é improvável que o FairPlay aceite a
  decodificação de vídeo própria do driver (issue #109).

### Máquinas e placas

- A placa precisa controlar a tela principal do firmware. Se outra GPU a controla (uma iGPU Intel, por exemplo), a computação e o
  Metal do driver não iniciam.
- O clock de memória fica no nível máximo, o que custa energia em repouso, enquanto uma tela que não a de inicialização roda em
  4K, enquanto o modo da tela de inicialização está acima de 600 MHz (4K a 144 Hz), e em modos cujo blank vertical é menor que 600
  us (a maioria das altas taxas de atualização, e muitos modos de 60 Hz com reduced blanking). Ele é liberado enquanto as telas
  dormem.
- As placas Navi 44 (RX 9060 XT, RX 9060) só rodaram em máquinas de usuários. Numa delas o WindowServer para enquanto
  configura as telas (issue #42).
- Numa RX 9070 GRE no Sequoia 15.8.3, o Weather.app fecha ao abrir (issue #108).
- Repassada (passthrough) a uma VM (Proxmox, VFIO), a placa pode congelar o host quando o macOS foi desligado ou reiniciado e a VM
  inicia de novo (issue #130).
- Em uma RX 9070 XT (Tahoe 26.7.5), o Metal não inicia com o Resizable BAR ativado, e uma tela 4K cintila com ele
  desativado. A causa ainda não é conhecida (issue #201).

## Licença

O AMDRadeonRDNA4 é distribuído sob a [BSD 3-Clause License](../../LICENSE), copyright (c) 2026 Sunneva N. Mariu. Uma release também
traz componentes sob suas próprias licenças, entre eles o firmware da AMD: [docs/licenses.md](../licenses.md) os lista. O dispositivo
QEMU em `emu/` é GPL-2.0-or-later e seu driver GOP, BSD-2-Clause-Patent; nenhum dos dois está numa release.
