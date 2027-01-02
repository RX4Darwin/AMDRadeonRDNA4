<div align="center">

[English](../../README.md) | [Français](README.fr.md) | [Español](README.es.md) | [Português](README.pt-BR.md) | [Deutsch](README.de.md) | [Dansk](README.da.md) | [Svenska](README.sv.md) | [Íslenska](README.is.md) | [Polski](README.pl.md) | [Türkçe](README.tr.md) | [العربية](README.ar.md) | [فارسی](README.fa.md) | [हिन्दी](README.hi.md) | [Русский](README.ru.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [조선말](README.ko-KP.md)

# AMDRadeonRDNA4

Pilote d'affichage et graphique natif RDNA 4 pour macOS

Cartes prises en charge :

Radeon RX 9060 | Radeon RX 9060 XT | Radeon RX 9070 | Radeon RX 9070 XT | Radeon RX 9070 GRE | Radeon AI PRO R9700

[![CI](https://img.shields.io/github/actions/workflow/status/RX4Darwin/AMDRadeonRDNA4/ci.yml?branch=next&label=CI)](https://github.com/RX4Darwin/AMDRadeonRDNA4/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/RX4Darwin/AMDRadeonRDNA4?color=yellow)](../../LICENSE)
[![Arch](https://img.shields.io/badge/arch-x86__64-blue)](#cartes-prises-en-charge)
[![GPU](https://img.shields.io/badge/GPU-AMD%20Radeon%20RDNA4-red?logo=amd&logoColor=white)](#cartes-prises-en-charge)
[![OS](https://img.shields.io/badge/OS-macOS-grey?logo=apple&logoColor=white)](#versions-de-macos)
[![Issues](https://img.shields.io/github/issues/RX4Darwin/AMDRadeonRDNA4?color=yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/issues)
[![PRs](https://img.shields.io/badge/PRs-welcome-yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/pulls)
[![Release](https://img.shields.io/github/v/release/RX4Darwin/AMDRadeonRDNA4?color=orange)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases/latest)
[![Contributors](https://img.shields.io/github/contributors/RX4Darwin/AMDRadeonRDNA4?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/graphs/contributors)
[![Downloads](https://img.shields.io/github/downloads/RX4Darwin/AMDRadeonRDNA4/total?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases)
[![Stars](https://img.shields.io/github/stars/RX4Darwin/AMDRadeonRDNA4?style=flat)](https://github.com/RX4Darwin/AMDRadeonRDNA4/stargazers)

![À propos de ce Mac : AMD Radeon RX 9070 XT 16 Go sur macOS Tahoe 26.6.2](../images/about-this-mac.webp)

</div>

> Ceci est une traduction ; en cas de divergence, c'est le [README anglais](../../README.md) qui fait foi.

Un pilote macOS pour les cartes graphiques AMD Radeon **RDNA 4** (Navi 48 : RX 9070 XT, RX 9070, RX 9070 GRE, Radeon AI PRO R9700 ;
Navi 44 : RX 9060 XT, RX 9060) sur Hackintosh x86_64. C'est un **plugin Lilu**, injecté par OpenCore et compilé avec
MacKernelSDK ; il se compile aussi en croisé sur Apple Silicon et sous Linux/WSL.

macOS n'a aucun pilote pour RDNA 3 ou RDNA 4 : la prise en charge AMD d'Apple s'arrête à RDNA 2, et un pilote RDNA 2 ne
peut pas être plaqué sur Navi 48 par usurpation d'identifiant (ses flux de commandes relèvent d'une autre architecture). AMDRadeonRDNA4 pilote la carte lui-même :

- **Écrans** : jusqu'à quatre, en DisplayPort et HDMI, avec les modes du moniteur, le changement de mode, le branchement à chaud,
  la mise en veille de l'écran et la veille du système. Le contrôleur d'affichage (DCN 4.01) est programmé par le kext, d'après le display core
  d'`amdgpu`.
- **Metal, OpenGL et Vulkan** pour le bureau et les applications : le pilote embarque son propre pilote Metal pour la carte, sur son
  propre accélérateur ; WindowServer compose donc sur la carte, et les applications Metal, OpenGL et Vulkan (via MoltenVK) y dessinent
  — par défaut, sans GPU virtuel (compiler avec `make PVGPU=1`). Le pilote de GPU paravirtuel de macOS est conservé comme
  alternative (`rdna4-accel=0 rdna4-pvgpu=1`).
- **Calcul** : le processeur de commandes GFX12, ses rings, la gestion mémoire et un runtime de calcul pour les noyaux gfx1201,
  écrits de zéro.

Les versions et les changements de chacune figurent dans [CHANGELOG.md](../../CHANGELOG.md) ; les branches, numéros de version et releases dans
[CONTRIBUTING.md](../../CONTRIBUTING.md). Jusqu'en octobre 2026, le pilote s'appelait RDNA4FB, et les anciens fichiers journaux portent encore ce
nom.

## Cartes prises en charge

| Carte | Puce | ID PCI (révision) | État |
|---|---|---|---|
| <sub>Radeon RX 9070 XT</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC0`)</sub> | <sub>**Prise en charge.** La carte sur laquelle tout est développé et testé.</sub> |
| <sub>Radeon RX 9070</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC3`)</sub> | <sub>**Prise en charge, utilisée par des utilisateurs.** Le bureau sur l'accélérateur propre du pilote, avec Metal et OpenGL : Sequoia 15.8.2 avec trois écrans 4K (un contributeur, PR 45, 61, 119, 125), Tahoe 26.7.3 avec deux écrans DisplayPort et un écran 5K à 240 Hz (issues #106, #124).</sub> |
| <sub>Radeon RX 9070 GRE</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC2`)</sub> | <sub>**Prise en charge, utilisée par des utilisateurs.** Sur une carte de révision `0xC2` sous Tahoe 26.7.2, le bureau compose sur la carte avec Metal depuis la 0.4.0 (issue #10) ; sous Sequoia 15.8.3, le bureau accéléré tourne en 0.5.4, où Weather.app plante en compilant un noyau Metal Performance Shaders (issue #108, ouverte). Ses 48 unités de calcul sont bien signalées.</sub> |
| <sub>Radeon AI PRO R9700</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7551`</sub> | <sub>**Prise en charge, utilisée par un contributeur.** En passthrough vers Sequoia 15.8.1 dans une VM Proxmox : le bureau sur l'accélérateur propre du pilote en 3440x1440, des jeux Metal, les changements de mode et l'écran de démarrage à sa propre fréquence (PR 46-49, 55, 56). Le maintien de l'horloge mémoire pour les blancs verticaux courts et la protection GFXOFF pour les VM sont dans la PR 54 (ouverte). Pas encore testée sur une machine physique.</sub> |
| <sub>Radeon RX 9060 XT</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590` (`0xC0`)</sub> | <sub>**Expérimentale : utilisée uniquement par des utilisateurs.** Sur une RX 9060 XT 8 Go (Tahoe 26.6.2, deux écrans HDMI, issue #34), toute l'initialisation s'exécute et WindowServer compose sur la carte : Liquid Glass, Metal, HDMI à 144 et 240 Hz. Sur une RX 9060 XT 16 Go dans une machine dotée d'un iGPU Intel (Tahoe 26.7.2, issue #42), l'initialisation se termine mais WindowServer plante pendant la configuration des écrans (ouverte). La RX 9060 XT d'un autre utilisateur pilote un MSI MP243X à 75 et 100 Hz en DisplayPort (Tahoe 26.7.4, issue #127). Une autre RX 9060 XT 16 Go fonctionne avec accélération avec la 0.5.11 (issue #162). Le kext embarque le jeu de firmwares propre à la carte (PSP 14.0.2, SMU 14.0.2, SDMA 7.0.0, GC 12.0.0), choisi d'après la version GC que signale la carte. Mesuré sur une RX 9060 XT 16 Go sous Linux : les mêmes bases de registres et le même `GB_ADDR_CONFIG` que la RX 9070 XT, 2 shader engines et 32 unités de calcul, les chemins d'affichage de son VBIOS (deux DisplayPort, un HDMI) analysés par les tests hôtes, et les flux triangle et triangle coloré du kext dessinés correctement ; le kext franchit aussi toutes les étapes d'initialisation dans l'émulateur avec le VBIOS et les firmwares de cette carte (PR 17). Il n'a pas été exécuté ici sur une carte Navi 44.</sub> |
| <sub>Radeon RX 9060</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590`</sub> | <sub>Comme la RX 9060 XT, non testée ; pour l'instant, elle est nommée et comptée comme une RX 9060 XT (32 unités de calcul).</sub> |

Tout ce qui diffère d'une carte à l'autre (taille de VRAM, shader engines, chemins d'affichage, emplacement du pool de calcul) est lu
sur la carte, jamais supposé (`src/kext/amdgpu/sku.hpp` ne contient que les noms et le nombre d'unités de calcul). Un seul kext embarque les firmwares
des deux puces lorsque les deux jeux sont dans `lib/linux-firmware/amdgpu/` (`tools/build/fetch-firmware.sh` récupère les deux) ; une carte dont le jeu
manque à la compilation s'arrête à l'étape du firmware avec un message explicite.

Sur une RX 9060 XT sous Linux, la lecture séquentielle des registres du moteur d'affichage (`tools/linux/linux-capture.sh`)
a figé la machine sur `ODM_MEM_PWR_CTRL2` ; le kext ne le lit jamais, et `docs/emu-linux.md` donne les détails.

## Versions de macOS

| macOS | État |
|---|---|
| <sub>macOS 27 (noyau x86_64, par ex. Liberator)</sub> | <sub>**Pas encore testé**. Le kext accepte Darwin 26 ; Lilu lui-même y a besoin de `-lilubetaall` tant qu'aucune version de Lilu ne le prend en charge.</sub> |
| <sub>**Tahoe 26.6.2**</sub> | <sub>**Testé** : le système de test principal. Tout ce qui figure dans *Fonctionnalités* tourne ici, Metal, OpenGL et Vulkan compris.</sub> |
| <sub>Tahoe 26.7.2 - 26.7.5</sub> | <sub>**Signalé par des utilisateurs** : le bureau sur l'accélérateur du pilote avec des RX 9070 XT (26.7.3, issues #23 et #40 et les PR d'un contributeur), une RX 9070 (26.7.3, issues #106 et #124), une RX 9070 GRE (26.7.2, issue #10) ; les écrans (26.7.4, issue #127) et l'initialisation (26.7.2, issue #42) d'une RX 9060 XT. Non testé ici.</sub> |
| <sub>Tahoe 26.0 - 26.6.1, 26.8 et ultérieures</sub> | <sub>**À tester.** Les écrans et le calcul devraient fonctionner comme sous 26.6.2. OpenGL sur la carte nécessite le moteur de rendu de Tahoe 26.6.2 (le kext le patche au chargement ; toute autre version reste en logiciel), et la recherche d'IOSurface du pilote suit les structures internes d'IOSurface de la 26.6.2.</sub> |
| <sub>**Sequoia 15.8.2**</sub> | <sub>**Testé** par un contributeur (Jan Claußen) sur une RX 9070 : le bureau sur l'accélérateur propre du pilote avec trois écrans 4K (dont deux derrière des adaptateurs DP++ passifs), le branchement à chaud et des fenêtres OpenGL (kitty) sur le périphérique Metal du pilote ; la cadence d'images des applications GL (Mixxx), le fond d'écran vidéo et la vidéo matérielle (PR 45). La veille du système n'est pas utilisable sur cette machine (`rdna4-syssleep=0`).</sub> |
| <sub>Sequoia 15.8.1, 15.8.3</sub> | <sub>**Signalé par des utilisateurs** : une AI PRO R9700 en passthrough vers la 15.8.1 dans une VM Proxmox (un contributeur, PR 46-49, 54-56) et une RX 9070 GRE sous 15.8.3 (issue #108), toutes deux avec le bureau sur l'accélérateur du pilote. Non testé ici.</sub> |
| <sub>Sequoia 15.0 - 15.7</sub> | <sub>**À tester.**</sub> |
| <sub>Sonoma 14, Ventura 13, Monterey 12</sub> | <sub>**À tester.** Le kext est compilé pour macOS 11 et ultérieur, mais rien n'a encore été exécuté sur ces versions.</sub> |
| <sub>**Big Sur 11.6.6 / 11.7.10**</sub> | <sub>**Testé** pour les écrans (deux écrans, changement de mode, branchement à chaud, veille de l'écran) et le calcul, jusqu'en octobre 2026. Metal et l'accélérateur du pilote n'y ont jamais tourné.</sub> |

Lilu **1.7.1 ou plus récent** est requis sous macOS 26 (les versions antérieures de Lilu s'y désactivent d'elles-mêmes).

## Fonctionnalités

### Écrans

- L'écran allumé par le firmware (GOP) est repris sans flash ni réinitialisation : son EDID est lu via DisplayPort AUX ou
  HDMI DDC, ses modes sont proposés à macOS, et le moniteur apparaît sous son nom dans Réglages Système.
- **Changement de mode** en DisplayPort et HDMI, à partir des modes EDID du moniteur : HDMI jusqu'à 600 MHz (HDMI 2.0, avec
  scrambling, pour un moniteur qui annonce SCDC), DisplayPort avec un lien réentraîné par le kext pour les modes au-delà de ce que
  le firmware a entraîné (2560x1440 à 144 Hz, 3840x2160 à 60 Hz). Fréquences élevées (1920x1080 à 120 et 144 Hz). Pour un écran de
  démarrage sur le premier connecteur DisplayPort de la carte, le kext calcule lui-même les timings du moteur d'affichage, pour
  tout mode jusqu'à 3840x2160 et une horloge pixel de 1080 MHz.
- **Plusieurs écrans** : jusqu'à trois en plus de l'écran de démarrage (`rdna4-heads`), deux testés simultanément. Le kext allume lui-même
  les pipes supplémentaires, avec des séquences de registres générées à partir du code DCN 4.01 de Linux : HDMI sur l'un ou l'autre connecteur HDMI,
  DisplayPort avec l'entraînement de lien propre au kext (`rdna4-head2dp=1`), moniteurs HDMI derrière des adaptateurs DP++ passifs.
- **Branchement à chaud** du deuxième écran : le débrancher le met hors ligne dans macOS, le rebrancher le rallume, y compris quand
  on le déplace vers l'autre connecteur HDMI. Sous Tahoe, l'écran doit être connecté au démarrage ([Problèmes connus](#problèmes-connus)).
- **Modes HiDPI et mis à l'échelle**, plus grands que le moniteur (« comme 2560x1440 » sur un moniteur 4K), mis à l'échelle sur la carte.
- **Curseur matériel** sur chaque écran, HiDPI compris (WindowServer ne redessine alors plus rien quand le pointeur bouge).
- **Fréquence variable (FreeSync)** sur les moniteurs DisplayPort qui la gèrent (48-144 Hz sur les deux de la machine de test), aux fréquences maximales
  du moniteur, y compris avec le HDR activé.
- **HDR** sur un écran de démarrage DisplayPort dont l'EDID accepte le HDR10 : macOS le propose dans Écrans, et le moniteur reçoit les métadonnées
  HDR (PQ) et le BT.2020 en 10 bits par composante, y compris dans les tailles HiDPI « comme » (à 60 Hz et à la fréquence maximale
  du moniteur : rendu au double de la taille puis réduit, net). Le HDR dans une taille inférieure à la 4K du moniteur passe par son mode 4K à la
  même fréquence, agrandi (plus doux).
- **Audio via DisplayPort** : chaque écran DisplayPort est une sortie audio, configurée à partir de son propre EDID, via le pilote
  audio GPU d'Apple.
- **Veille de l'écran et veille du système** : les écrans se mettent en veille et se réveillent ; le système se met en veille et se réveille avec le bureau de retour sur
  chaque écran quelques secondes après l'appui sur une touche (la carte est réinitialisée de zéro après sa coupure
  d'alimentation).
- **Démarrage à froid** : le moteur d'affichage peut être démarré avec le firmware d'affichage propre au kext et allumé de zéro, même
  après une réinitialisation de la carte (`rdna4-dmubload`, `rdna4-dcninit`, `rdna4-coldboot`).

### Metal

Le pilote a son propre pilote Metal pour la carte : un plug-in Metal (`AMDRadeonRDNA4MTLDriver.bundle`) que charge le
Metal.framework d'Apple, tournant sur l'accélérateur et la soumission de commandes propres au pilote — du Metal natif, sans GPU virtuel.
WindowServer et les applications l'utilisent par défaut (`src/kext/common/trial.cpp` ; `rdna4-accel`, `rdna4-nativews`). Les shaders arrivent sous forme
d'AIR d'Apple et sont traduits en gfx1201 par un utilitaire (`src/gpubundle/helpers/air2amdgpu/air2amdgpu.cpp`, LLVM).

- Le bureau : WindowServer compose sur la carte, affiché par le moteur d'affichage de la carte. La fenêtre de connexion, le
  Dock, Liquid Glass et son verre flouté, les fenêtres des applications, les fonds d'écran animés.
- Le calcul (dispatches indirects compris) et les blits ; les draws sous toutes leurs formes (indexés, instanciés,
  indirects, primitive restart), les vertex descriptors (strides dynamiques compris), jusqu'à huit attachements de
  couleur, le blending (dual-source blending compris), les tests de profondeur et de stencil, le multisampling 2x, 4x et
  8x, le sRGB, les textures avec niveaux de mip, les vues et tableaux de textures, les textures 3D, les IOSurfaces.
- **Ray tracing** : structures d'accélération (triangles, boîtes englobantes, courbes et instances), ray queries et fonctions
  d'intersection dans les shaders, sur les accélérateurs de rayons de la carte — les ombres en ray tracing de
  MetalQuake.
- Jeux 3D : MetalQuake en HDR sur un écran 4K à environ 160 images par seconde.
- Mesh shaders et object shaders, tessellation, pointeurs de fonction, bibliothèques dynamiques, binary archives,
  indirect command buffers (encodés par le CPU ou par un shader), requêtes d'occlusion, raster order groups, placement
  heaps, MSAA 8x, textures compressées BC et horodatages GPU.
- WebGL dans Safari et Chrome (le processus GPU sandboxé de Safari est autorisé à charger le bundle grâce à `rdna4-webkitgpu`, activé par
  défaut).
- `tools/metal/m1/mtlprobe.m` le vérifie (`mtlprobe all`).

**Le GPU paravirtuel d'Apple** (le choix par défaut avant la 0.4.0 ; désormais `rdna4-accel=0 rdna4-pvgpu=1`) est conservé comme alternative :
macOS fournit un pilote Metal pour le GPU paravirtuel de ses machines virtuelles (`AppleParavirtGPU`), et avec `make PVGPU=1`
le kext joue le rôle de son hôte sur la carte (`src/kext/pvgpu/pvgpu.cpp`), exécutant le flux de commandes d'Apple sur la RX 9070. Il n'a ni ray
tracing, ni heaps Metal, ni argument buffers, ni indirect command buffers, et limite les shaders à 16 textures par étage ; certaines
applications (le WebGL de Chrome via Dawn) n'y tournent donc pas.

### OpenGL

L'OpenGL 4.1 de macOS tourne sur Metal (`AppleMetalOpenGLRenderer`), et donc sur la carte via le périphérique Metal du pilote
(`rdna4-accelgl`, activé par défaut) : les programmes OpenGL dessinent sur la carte sans modification — kitty, Mixxx, Sublime Text. Uniquement
le moteur de rendu de Tahoe 26.6.2 (le kext le patche au chargement).

### Vulkan

- **Via MoltenVK** sur Metal : les applications et jeux Vulkan tournent comme sur n'importe quel Mac. Le périphérique
  Metal propre au pilote dispose des argument buffers Metal, donc MoltenVK y tourne sans modification ; sur le pilote
  paravirtuel d'Apple (qui en est dépourvu), `src/gpubundle/vulkan/moltenvk/install.sh` (une fois par utilisateur) les
  désactive.
- **RADV**, le pilote Vulkan de Mesa, compilé pour macOS (`make mesa`, `src/gpubundle/vulkan/`) : Vulkan sur la carte
  sans Metal, dans des fenêtres (`VK_EXT_metal_surface`), jusqu'à six programmes simultanément. Les programmes qui
  utilisent le loader de Khronos le trouvent via le manifeste présent dans le bundle du pilote (voir plus bas) ;
  `src/gpubundle/vulkan/radv-app.sh` crée une copie d'une application compilée pour MoltenVK qui tourne sur RADV.

### Vidéo

Le moteur vidéo de la carte (VCN 5.0) et son décodeur JPEG, via Vulkan Video de RADV :

- **Décodage pour la vidéo de macOS** (VideoToolbox : Lecteur QuickTime, Safari, aperçus de Photos) : H.264, HEVC (Main, Main
  10, images HEIC), VP9 (8 et 10 bits) et AV1 (8 et 10 bits), jusqu'en 4K, ainsi que le motion JPEG.
- **Encodage** via les encodeurs matériels de VideoToolbox (« Apple H.264 (HW) », « Apple HEVC (HW) ») et l'encodeur AV1 propre
  au pilote (8 bits 4:2:0, environ 500 fps en 1080p) : les exports AVFoundation et les applications qui demandent l'encodage
  matériel utilisent la carte. Les enregistrements d'écran (barre d'outils Capture d'écran, QuickTime, `screencapture -v`)
  sont eux aussi encodés sur la carte.
- `ffmpeg -hwaccel vulkan` décode et encode sur la carte via RADV.

Activé par défaut ; `rdna4-vcn=0` laisse le moteur vidéo éteint, `rdna4-gva=0` garde la vidéo de macOS en logiciel. `docs/vcn-plan.md` et
`docs/jpeg-plan.md` donnent les détails.

### Mise à l'échelle et réglages des jeux

- **MetalFX** sur la carte : son upscaler spatial sous forme d'AMD FSR 1 et son upscaler temporel sous forme d'AMD FSR 3.1 (les réglages MetalFX de Quake II et
  de MetalQuake).
- Dans l'onglet Tweaks de [RDNA4 Gadget](#rdna4-gadget) : **Super Resolution** (FSR 1 pour les jeux rendus en dessous de la taille de l'écran, avec une échelle de rendu),
  **Anti-Lag** (Anti-Lag 2 pour les jeux Vulkan qui l'intègrent).

### Ordonnancement

Le travail graphique de chaque application va dans une file matérielle qui lui est propre, ordonnancée par le firmware MES de la carte (`rdna4-mes`, activé par
défaut ; `rdna4-mes=0` remet toutes les applications sur l'unique ring graphique, comme avant). La file de WindowServer est maintenue courte
(`rdna4-mesdepth=1`), pour que l'image d'une application n'attende pas derrière plusieurs de celles de WindowServer. Une application Vulkan (RADV) ne garde qu'une
soumission à la fois sur le ring graphique (`rdna4-n48ndepth=1`), pour que le bureau n'attende pas derrière la file d'un jeu ; `sudo
sysctl debug.rdna4_n48nmes=1` (ou `rdna4-n48nmes`) donne à la place aux applications Vulkan leurs propres files MES, à titre de test.
`tools/rig/gpu-timeline.py` enregistre ce qui a tourné sur la carte et quand.

### Calcul

`rdna4-run` et `librdna4` exécutent des noyaux gfx1201 (tels que clang les compile) sur la carte depuis des programmes lancés en
root : buffers en VRAM, transferts DMA, dispatch 3D, chaque client dans son propre espace d'adressage. SGEMM à 10-12 TFLOPS, les
unités matricielles (WMMA) à 99 TFLOPS en FP16. Voir *Runtime de calcul* plus bas.

### Apprentissage automatique (MLX)

**Expérimental, depuis la 0.5.10.** [MLX](https://github.com/ml-explore/mlx) d'Apple, compilé pour x86_64 avec son backend Metal
activé (une ligne de son `CMakeLists.txt`), tourne sur le périphérique Metal du pilote. Les 72 opérations que vérifie
`test/mlx-ops.cpp` donnent les bons résultats, et les nombres aléatoires (`mx.random`) fonctionnent. Une multiplication de
matrices 4096x4096 atteint environ 28 TFLOPS en FP32 et, sur les unités matricielles de la carte, 124 TFLOPS en FP16.

BF16 utilise aussi les unités matricielles, et des multiplications de matrices quantifiées font partie des opérations vérifiées.
Seules des opérations isolées ont été testées jusqu'ici, pas un modèle complet comme un modèle de langage.

### Énergie

- Le firmware de gestion d'énergie fait tourner ses fonctions : l'horloge graphique suit la charge (3,2 GHz en charge, environ
  250 MHz au repos), les horloges d'affichage sont maintenues à ce dont les écrans ont besoin.
- Capteurs : température, puissance, horloges et activité (`rdna4-run sensors`), également dans les `PerformanceStatistics` de l'accélérateur sous
  les clés qu'utilisent les pilotes AMD d'Apple ; l'historique GPU du Moniteur d'activité, AMD Power Gadget et iStat les lisent donc.
- **GFXOFF** : le bloc graphique s'éteint après 100 ms d'inactivité (environ 3 W de moins quand l'image est immobile ;
  `rdna4-gfxoff=0` le désactive), y compris pendant que MES ordonnance les files des applications (`sudo sysctl debug.rdna4_mesgfxoff=0` le garde
  allumé dans ce cas). Tant qu'une application (autre que WindowServer) travaille, il reste allumé : 250 ms après un draw et 2 s après un dispatch de calcul
  (`debug.rdna4_gfxoff_gfx_ms`, `debug.rdna4_gfxoff_ms`), et le travail de calcul demande au firmware de gestion d'énergie son profil
  COMPUTE (`debug.rdna4_workload`). L'horloge mémoire varie sous les écrans.
- **Contrôle des ventilateurs** : la courbe propre à la carte ou une courbe personnalisée à cinq points, zéro RPM compris ([RDNA4 Gadget](#rdna4-gadget)).
- Réglages persistants : `sudo sysctl debug.rdna4_settings="on rdna4-gfxcap=2000"` (la variable NVRAM `rdna4-settings`), appliqués à
  chaque démarrage sauf si un boot-arg du même nom les remplace, pour `rdna4-pvcursor`, `rdna4-accelgl`, `rdna4-head2dp`, `rdna4-pvfast`,
  `rdna4-hotplug` et `rdna4-gfxcap`. Un démarrage qui ne tient pas deux minutes les désactive.

## RDNA4 Gadget

<div align="center">

![RDNA4 Gadget : les mesures dans la barre des menus et les onglets Driver, Tweaks, Fans et Gadget](../images/gadget.gif)

</div>

Une application de barre des menus pour la carte et le pilote. L'installeur place `RDNA4Gadget.app` dans /Applications ; `make gadget` la
compile à partir de `src/gadget`. Elle nécessite macOS 13 ou ultérieur.

- **Mesures** : la température de la carte, et sa puissance si vous le souhaitez, dans la barre des menus. Un clic affiche le point chaud (hotspot),
  les horloges du GPU et de la mémoire, la charge, le ventilateur et la mémoire vidéo utilisée, avec des graphiques de la température et de
  la puissance des deux dernières minutes.
- **Driver** : la version installée à côté de la dernière release, avec une notification quand une nouvelle sort. L'onglet installe, met à jour
  et désinstalle le pilote : le kext va dans l'EFI depuis lequel OpenCore a démarré, et l'ancien `config.plist` est conservé pour pouvoir
  revenir en arrière. Les builds de test ne sont proposés que si vous le demandez.
- **Tweaks** : Super Resolution (AMD FSR 1) avec une échelle de rendu et la netteté, MetalFX via AMD FSR, FSR 4 pour les jeux Windows
  sous Wine, Anti-Lag et Anti-Lag 2.
- **Fans** : la courbe de ventilation propre à la carte ou une courbe personnalisée à cinq points, et l'arrêt ou non du ventilateur quand la carte
  est froide (zéro RPM).
- **Autres plug-ins GPU** : les clés SMC d'un plug-in GPU VirtualSMC (`TGDD`, `TG0P`, ...) sont affichées s'il y en a un.
- **Langues** : l'application suit la langue de macOS, dans les mêmes 18 langues que ce README.

## Installation

À partir de la 0.6.0, l'installeur fait tout, partition EFI comprise :

1. Activez **Lilu 1.7.1 ou plus récent** dans `Kernel → Add`, et réglez `csr-active-config`, `SecureBootModel` et le
   BIOS comme dans [Réglages OpenCore](#réglages-opencore) : l'installeur avertit au sujet des deux premiers et n'en
   modifie aucun. Gardez sur une clé USB une copie de votre EFI qui fonctionne.
2. Ouvrez `AMDRadeonRDNA4-<version>.dmg`, puis le paquet qu'il contient. Il n'est pas signé, donc macOS le refuse la
   première fois : allez dans **Réglages Système → Confidentialité et sécurité** et cliquez sur **Ouvrir quand même**.
   Ou dans le Terminal : `sudo installer -pkg AMDRadeonRDNA4-<version>.pkg -target /`.
3. Il trouve la partition EFI depuis laquelle OpenCore a démarré, la monte, y copie le kext, l'ajoute à `config.plist`
   après Lilu, désactive les autres kexts graphiques et règle `boot-args`, `NVRAM → Delete` et `ResizeAppleGpuBars`.
   L'ancien `config.plist` et l'ancien kext restent dans `EFI/rdna4-backups`. S'il ne peut pas le faire sans risque
   (pas de Lilu, un vault, OpenCore sur deux partitions), il dit pourquoi et ne change rien.
4. Redémarrez.

### À la main

1. Utilisez **Lilu 1.7.1 ou plus récent**.
2. Copiez `AMDRadeonRDNA4.kext` (depuis une release, ou `Build/AMDRadeonRDNA4-<version>-RELEASE/`) dans `EFI/OC/Kexts/` et ajoutez
   une entrée `Kernel → Add` **après Lilu** :

   | Clé | Valeur |
   |-----|-------|
   | `BundlePath` | `AMDRadeonRDNA4.kext` |
   | `ExecutablePath` | `Contents/MacOS/AMDRadeonRDNA4` |
   | `PlistPath` | `Contents/Info.plist` |
   | `Arch` | `x86_64` |
   | `Enabled` | `true` |

   Aucune signature de code, aucune modification du SIP ni aucune approbation de kext n'est nécessaire : OpenCore l'injecte dans la boot collection comme
   Lilu lui-même.
3. Désactivez les autres kexts GPU (WhateverGreen) pour que rien d'autre ne revendique la carte.
4. *(Facultatif)* Le dump complet de 2 Mio de la flash de la carte en tant que `ATY,bin_image` sous le chemin PciRoot du GPU dans `DeviceProperties`.
   Sans lui, le pilote lit l'IP discovery depuis la VRAM et le VBIOS depuis la ROM d'extension PCI (`Discovery,Source` dans
   ioreg indique laquelle).
5. **Assouplissez SIP et AMFI** pour que macOS charge le bundle en espace utilisateur du pilote. Le kext et le bundle sont signés ad hoc, pas
   par Apple, et le bundle se trouve dans `/Library/GPUBundles` (le seul endroit d'où Metal charge un pilote tiers) ; il faut donc
   deux concessions — les mêmes que pour tout pilote comparable (y compris le pilote NVIDIA de nullmoth) :
   - **Filesystem Protections désactivées** dans `csr-active-config` (bit `0x2`). Un binaire de plateforme Apple tel que WindowServer
     ne mappe pas une bibliothèque non Apple tant qu'elles sont actives, et c'est ce qui permet à `amfi_get_out_of_my_way` d'avoir le moindre
     effet ; impossible de contourner cela depuis le kext (testé de manière exhaustive sous Tahoe 26.6.2). Un Hackintosh tourne déjà avec
     la signature des kexts désactivée (bit `0x1`), donc `csr-active-config = 03000000` est le minimum habituel (le pilote de nullmoth utilise la valeur
     plus permissive `0A430000`).
   - **AMFI assoupli** pour que les signatures ad hoc soient acceptées, au choix :
     - `amfi_get_out_of_my_way=0x1` dans `boot-args` (le plus simple, c'est ce qu'utilise le système de test principal), ou
     - [`AMFIPass.kext`](https://github.com/dortania/OpenCore-Legacy-Patcher/blob/main/payloads/Kexts/Acidanthera/AMFIPass-v1.4.1-RELEASE.zip)
       dans `Kernel → Add` après Lilu — il laisse la validation des bibliothèques d'AMFI active pour le reste du système. Sur un macOS
       plus récent que ce que connaît la version du kext (Tahoe en a besoin avec la v1.4.1), ajoutez `-amfipassbeta` à `boot-args`.
6. Installez le pilote en espace utilisateur (Metal, OpenGL, Vulkan) depuis le `AMDRadeonRDNA4-<version>.pkg` de la
   **même release** que le kext, avec **Kernel extension** décoché dans **Personnaliser**, puis redémarrez. Ce qu'il
   installe : [Metal, OpenGL et Vulkan](#metal-opengl-et-vulkan).

Gardez une copie fonctionnelle de votre EFI sur une clé USB pendant les tests. `rdna4-off=1` désactive le plugin et `-liluoff` tous les
plugins Lilu ; macOS utilise alors son framebuffer d'origine.

### Réglages OpenCore

**Installez d'abord macOS**, avec le kext désactivé ou avec `rdna4-off=1`. L'installeur de macOS et la Récupération n'ont pas le pilote
Metal du paquet. Activez ensuite le kext et installez le paquet.

| Réglage | Valeur | Pourquoi |
|---|---|---|
| Lilu | 1.7.1 ou plus récent, dans `Kernel → Add` avant ce kext | Les versions antérieures de Lilu se désactivent sous macOS 26 |
| Autres kexts GPU | WhateverGreen, NootRX et les anciennes copies de ce pilote désactivés, leurs boot-args supprimés | Un seul pilote peut revendiquer la carte |
| `Misc → Security → SecureBootModel` | `Disabled` | Le Secure Boot d'Apple refuse les kexts qu'Apple n'a pas signés |
| `csr-active-config` | `03000000` ou plus permissif | Le bit `0x2` permet à WindowServer de charger le pilote Metal |
| `boot-args` | `amfi_get_out_of_my_way=0x1` (ou AMFIPass), aucune ancienne option `rdna4-*` | Les valeurs par défaut ne nécessitent aucune option du pilote |
| `NVRAM → Delete → 7C436110-AB2A-4BBB-A880-FE41995C9F82` | lister `boot-args` et `csr-active-config` | Sinon OpenCore garde la valeur stockée et journalise `ignored, exists` |
| BIOS | Above 4G Decoding activé, CSM désactivé | Les ouvertures (apertures) de la carte en ont besoin |
| Resizable BAR | Activé ou désactivé dans le BIOS. S'il est activé, `Booter → Quirks → ResizeAppleGpuBars` = `-1` (les 16 Gio complets) sous macOS 26.5, 26.6 et 26.7.3, `10` (1 Gio) sur les autres ; `0` donne 256 Mio | Le pilote PCI d'Apple plafonne une BAR à 1 Gio ; le kext lève ce plafond sous macOS 26.5, 26.6 et 26.7.3 (`rdna4-rebar=0` le laisse en place). Ailleurs, `-1` avec le Resizable BAR activé ne laisse pas de bureau. Avec la BAR complète, les buffers d'envoi résident en VRAM. 256 Mio, 1 Gio et 16 Gio sont testés |
| USB | Un mappage des ports (sous Tahoe, USBToolBox 1.2.0 ou plus récent) | Sans mappage, le clavier et la souris peuvent ne pas fonctionner du tout |
| Veille du système | Si l'USB ne réveille pas la machine : USBWakeFixup et un `SSDT-USBW` pour le GPE de votre carte mère | Certaines cartes mères réveillent l'USB via un GPE que rien ne revendique (GPE 8 sur le système de test principal) |

`tools/package/efi.sh` (également dans les `Contents/Resources` du bundle du pilote) est ce que l'installeur exécute.
Il trouve et monte la partition EFI depuis laquelle OpenCore a démarré, lui applique les parties de ce tableau qui
concernent le kext, les boot-args, `NVRAM → Delete` et `ResizeAppleGpuBars`, et conserve une sauvegarde ; `--efi
/Volumes/EFI` désigne à la place une EFI déjà montée. Il indique l'état du SIP et du Secure Boot sans les modifier.
Gardez tout de même votre copie USB et essayez-le d'abord avec `--dry-run` :

```bash
sudo sh tools/package/efi.sh install --kext AMDRadeonRDNA4.kext --dry-run
```

Vérifier une configuration sans la modifier :

```bash
sudo sh tools/package/efi.sh check
```

Revenir au `config.plist` et au kext d'avant la dernière installation :

```bash
sudo sh tools/package/efi.sh remove
```

### Mise à jour depuis la 0.3.3

La 0.4.0 ne nécessite aucun boot-arg : ce que demandait la 0.3 est intégré, et son bureau tourne désormais sur l'accélérateur propre du pilote
(`rdna4-accel=4`), et non plus sur le GPU paravirtuel d'Apple. **Supprimez les boot-args du pilote hérités de la 0.3** de `boot-args` dans `config.plist`
(`NVRAM → Add → 7C436110-AB2A-4BBB-A880-FE41995C9F82`), et gardez `boot-args` listé sous `NVRAM → Delete` pour ce GUID (ou
réinitialisez la NVRAM) pour que la nouvelle valeur soit prise en compte. En particulier :

- `rdna4-pvgpu=1` : s'il est conservé, il démarre le GPU paravirtuel d'Apple à côté du bureau natif.
- `rdna4-compute=7`, `rdna4-gfx=2`, `rdna4-vm=1`, `rdna4-vmshared=…`, `rdna4-pvgpu-disp=…`, `rdna4-pvgpu-delay=…`, `rdna4-pvfast=1`,
  `rdna4-pvgl=…`, `rdna4-accel=4`, `rdna4-nativews=…`, `rdna4-dmubload=1`, `rdna4-dcninit=1`, `rdna4-head2dp=1`,
  `rdna4-syssleep=1` : désormais les valeurs par défaut.

Ne gardez qu'un boot-arg qui modifie volontairement une valeur par défaut ([Arguments de démarrage](#arguments-de-démarrage)), ainsi que ceux qui
n'appartiennent pas au pilote (`amfi_get_out_of_my_way=0x1`, ceux de Lilu). Installez ensuite le kext et le paquet de la même release (l'étape 6 ci-dessus
remplace les scripts d'installation par composant de la 0.3) et redémarrez.

La 0.4.0 apporte aussi le bundle Metal dans `/Library/GPUBundles`, que la 0.3.3 n'avait pas ; **SIP et AMFI doivent donc être assouplis
comme à l'étape 5 ci-dessus**, même si la 0.3.3 tournait sans cela. Sinon, le démarrage atteint l'espace utilisateur puis boucle avec
`disallowing unsupported code signature page shift` et `unable to create a validated cs_blob object` : c'est WindowServer
qui refuse le bundle, pas le pilote qui plante.

### Metal, OpenGL et Vulkan

`AMDRadeonRDNA4-<version>.pkg` (étape 6 ci-dessus) est fourni avec chaque release ; pour le compiler : `make PVGPU=1 all metal-helper mesa
package` (le traducteur de shaders compile LLVM pour x86_64 dans `Build/llvm` la première fois, ce qui prend un moment). Dans le panneau
**Personnaliser** de l'installeur, les journaux de démarrage et Vulkan peuvent être exclus. Il installe :

| Choix | Contenu |
|--------|------|
| Kernel extension (le kext) | le kext et ses réglages sur la partition EFI ; décochez-le pour faire l'EFI à la main |
| Pilote Metal (obligatoire) | le bundle du pilote décrit plus bas ; les LaunchDaemons `org.rdna4.air2amdgpu` (le traducteur de shaders pour WindowServer, journal `/var/log/rdna4-air2amdgpu.log`) et `org.rdna4.iop` (configure CoreDisplay à chaque démarrage, journal `/var/log/rdna4-iop.log`) ; `/usr/local/bin/rdna4-run` |
| Journaux de démarrage | le LaunchDaemon `org.rdna4.logd` : le journal du noyau de chaque démarrage dans `/var/log/rdna4` |
| Vulkan (RADV) | le manifeste de RADV dans `/usr/local/share/vulkan/icd.d`, là où cherche le loader Vulkan de Khronos |

Il remplace ce qu'installaient les scripts par composant de la 0.3. Pour le désinstaller :
`sudo sh /Library/GPUBundles/AMDRadeonRDNA4MTLDriver.bundle/Contents/Resources/uninstall.sh` (il désactive d'abord le kext sur l'EFI).

Le pilote en espace utilisateur est un seul bundle, `AMDRadeonRDNA4MTLDriver.bundle`, installé dans `/Library/GPUBundles`, le seul endroit
d'où Metal charge un pilote tiers :

| Dans `Contents/` | Contenu |
|----------------|------|
| `MacOS/AMDRadeonRDNA4MTLDriver` | le pilote Metal ; le kext le désigne à Metal (`MetalPluginName`) |
| `Frameworks/AMDRadeonRDNA4.framework` | `librdna4`, le client du runtime du kext, avec ses en-têtes et l'ABI du kext pour laquelle il a été compilé |
| `Frameworks/libvulkan_radeon.dylib` | RADV ; `Resources/radeon_icd.json` est son manifeste pour le loader Vulkan de Khronos |
| `Helpers/` | le traducteur de shaders `air2amdgpu`, `rdna4-run`, `rdna4-iop`, `rdna4-logd`, `rdna4-fan-apply` |
| `PlugIns/RDNA4VideoDecoders.bundle` | les décodeurs vidéo que charge VideoToolbox |

Tout reste à l'intérieur du bundle : le sandbox de WindowServer ne lui permet pas de mapper des bibliothèques depuis `/Library/Frameworks`. Metal
ne charge un bundle depuis `/Library/GPUBundles` que si la protection du système de fichiers du SIP est désactivée (`csr-active-config` bit 1). Le kext
et le bundle doivent provenir de la même release (la 0.4.0 a renommé le bundle, qui s'appelait `AMDRadeonRDNA4Metal.bundle`).

Pour le développement, `sudo src/gpubundle/install.sh <bundle>` remplace uniquement le bundle du pilote par celui d'un build.

Aucun boot-arg n'est nécessaire : les valeurs par défaut du pilote (`src/kext/common/trial.cpp`) donnent le bureau accéléré, avec WindowServer et Metal sur l'accélérateur
propre du pilote. Pour utiliser plutôt le GPU paravirtuel d'Apple sur la carte (le bureau d'avant la 0.4.0), définissez `rdna4-accel=0 rdna4-pvgpu=1`.

## Arguments de démarrage

Tous sans tiret initial (`name=1`). Les fonctionnalités ci-dessus sont activées par défaut ; ces arguments les désactivent ou les modifient (`=0` désactive n'importe quelle
valeur par défaut).

| Boot-arg | Effet |
|----------|--------|
| `rdna4-off=1` | Le plugin n'intercepte rien et ne démarre rien, pas même son journal ; macOS utilise son framebuffer d'origine. |
| `rdna4-modeset=0` | Uniquement le mode de démarrage ; pas de changement de mode. |
| `rdna4-head2=0` | Aucun écran en plus de l'écran de démarrage. |
| `rdna4-heads=<n>` | Nombre d'écrans en plus de l'écran de démarrage (1-3 ; par défaut un par connecteur). |
| `rdna4-head2dp=0` | Aucun écran DisplayPort en plus de l'écran de démarrage (un écran branché après le démarrage n'a pas d'affichage accéléré). |
| `rdna4-hotplug=0` | Pas de branchement à chaud du deuxième écran (`1` : journaliser seulement sa broche). |
| `rdna4-syssleep=0` | macOS refuse la veille du système (comme pour toute carte non prise en charge). |
| `rdna4-vrr=0` | Pas de fréquence variable (FreeSync), et donc pas de HDR (macOS a besoin de la plage de timings qu'elle apporte). |
| `rdna4-hdr=0` | Pas de modes HDR. |
| `rdna4-audio=0` | Pas d'audio via DisplayPort (la fonction audio de la carte est laissée à macOS). |
| `rdna4-gfxoff=0` | Le bloc graphique ne s'éteint pas au repos (GFXOFF, environ 3 W de moins quand l'image est immobile). |
| `rdna4-hdcp=0` | Pas de HDCP : le lien vers les moniteurs DisplayPort n'est pas chiffré. |
| `rdna4-nosleep=1` | La veille de l'écran ne fait rien (l'écran reste allumé). |
| `rdna4-rot180=1` | Lit le scanout de l'écran de démarrage tourné de 180 degrés (HUBP `DCSURF_SURFACE_CONFIG.ROTATION_ANGLE`) et retourne le curseur matériel en conséquence, pour une dalle montée à l'envers (désactivé par défaut ; `sysctl debug.rdna4_rot180=0/1` le bascule à chaud). |
| `rdna4-noedid=1` | Pas de lecture de l'EDID (pour un moniteur qui se comporte mal en DDC). |
| `rdna4-boot4k=0` | Un écran de démarrage HDMI derrière un adaptateur DP++ passif reste dans le mode allumé par le firmware. |
| `rdna4-accelbare=<0,1>` | Si WindowServer voit les framebuffers du pilote sans moniteur (`0`, la valeur par défaut avant Tahoe : un moniteur branché plus tard apparaît) ou non (`1`, la valeur par défaut sous Tahoe). |
| `rdna4-hpdmask=<bits>` | Broches de branchement à chaud considérées comme basses (bit 0 HPD1), aussi via `sysctl debug.rdna4_hpdmask` : un moniteur débranché et rebranché sans toucher au câble, pour tester le branchement à chaud. |
| `rdna4-dpdual-khz=<kHz>` | L'horloge TMDS qu'un adaptateur DP++ passif est censé transporter. |
| `rdna4-accel=0` | WindowServer ne tourne pas sur l'accélérateur propre du pilote (4 par défaut ; après un démarrage où il n'a pas survécu, le démarrage suivant le laisse de côté). |
| `rdna4-earlypresent=0` | Les commits de WindowServer attendent que ses draws soient sur le ring, comme avant (par défaut : ce sont ses presents qui attendent, pour qu'il puisse dessiner entre-temps l'image de l'écran suivant). |
| `rdna4-headvbl=0` ou `=1` | Interruptions VBL issues des blancs verticaux des écrans sur l'accélérateur propre du pilote, désactivées ou activées (le temps VBL d'IOFramebuffer, sur lequel se calent les display links, suit alors l'écran). Activées par défaut avant Tahoe, désactivées sous Tahoe. |
| `rdna4-accelgl=0` | OpenGL en logiciel sur l'accélérateur propre du pilote (1 par défaut : le moteur de rendu GL-sur-Metal d'Apple sur le périphérique Metal du pilote ; `sysctl debug.rdna4_accelgl` le bascule pour les applications lancées ensuite). |
| `rdna4-webkitgpu=0` | Laisse le processus GPU sandboxé de Safari à la politique du système (activé par défaut : il est autorisé à charger le bundle du pilote, donc WebGL tourne sur la carte). |
| `rdna4-mes=0` | Le travail graphique de toutes les applications sur l'unique ring graphique, et non dans leurs propres files MES (6 par défaut ; `rdna4-mesdepth=<n>` : combien de command buffers de WindowServer sa file contient, 1 par défaut, 0 = sans limite ; `rdna4-n48ndepth=<n>` : combien de soumissions d'une application Vulkan (RADV) le ring graphique contient à la fois, 1 par défaut, 0 = sans limite). |
| `rdna4-appheld=0` | Les images des fenêtres des applications (drawables CAMetalLayer) sont rendues en mémoire hôte et non en VRAM (WindowServer les lit alors via le bus) ; `rdna4-nativeheld=0` a le même effet. Le kext communique les deux au pilote Metal, si bien que les applications sandboxées, qui ne peuvent pas lire les boot-args, les suivent aussi. |
| `rdna4-vcn=0`, `rdna4-gva=0` | Pas de vidéo matérielle (le moteur vidéo et le décodeur JPEG pour Vulkan Video, activés par défaut) ; la vidéo de macOS (VideoToolbox) en logiciel (par défaut : sur la carte). |
| `rdna4-presentasync=1` | Les copies et la mise à l'échelle des presents sur le second moteur DMA de la carte et une file de calcul, hors du ring graphique (`sysctl debug.rdna4_presentasync` le bascule à chaud). |
| `rdna4-gfxcap=<MHz>` | L'horloge graphique maximale (`0` : celle de la carte ; également un réglage persistant, voir *Énergie*). |
| `rdna4-compute=<0-7>` | L'étape d'initialisation du calcul (7 par défaut, avec le runtime ; 3 : uniquement le firmware de gestion d'énergie et les horloges d'affichage ; `0` désactivé). |
| `rdna4-gfx=0`, `rdna4-vm=0` | Pas de ring graphique ; pas d'espace d'adressage par client (les deux sont nécessaires pour Metal). |
| `rdna4-pvgpu=1` | Le GPU paravirtuel sur la carte (builds `make PVGPU=1`) : Metal, OpenGL, Vulkan via MoltenVK (avec `rdna4-accel=0`). |
| `rdna4-pvgpu-disp=<0-7>` | Quels écrans appartiennent au GPU paravirtuel (7 par défaut : tous ; WindowServer compose sur la carte). |
| `rdna4-pvgpu-delay=<s>` | Publie le GPU paravirtuel ce nombre de secondes après le démarrage du plugin (5 par défaut). |
| `rdna4-pvcursor=0` | Pas de curseur matériel (WindowServer dessine le pointeur dans chaque image). |
| `rdna4-pvgl=1` | OpenGL sur le périphérique du GPU paravirtuel (désactivé par défaut : sur le bureau natif, OpenGL tourne sur l'accélérateur propre du pilote, `rdna4-accelgl`). |
| `rdna4-pvmac2=1` | Le périphérique paravirtuel se déclare Mac GPU family 2 : WebGL dans Safari (celui de Chrome ne tourne pas encore). |
| `rdna4-pvscaled=0` | Pas de modes mis à l'échelle plus grands que le moniteur. |
| `rdna4-pvfast=0` | Chaque taille à la fréquence la plus proche de 60 Hz, et non à la plus élevée. |
| `rdna4-linkup=1` | Le lien DisplayPort de l'écran de démarrage est entraîné jusqu'au plus grand du moniteur (HBR3) quand un mode en a besoin, pour le 2560x1440 à 200 et 240 Hz ; `2` : aussi, au démarrage, un lien que le firmware a laissé dégradé (désactivé par défaut). |
| `rdna4-qhd2=<1-3>` | Un second moniteur DisplayPort en 2560x1440 au-dessus de 60 Hz : 1 jusqu'à 144 Hz, 2 jusqu'à 165 Hz, 3 jusqu'à ce que son lien permet (désactivé par défaut). |
| `rdna4-dmubload=0`, `rdna4-dcninit=0`, `rdna4-coldboot=1` | Le firmware d'affichage du firmware de la carte, et non celui du kext ; le moteur d'affichage tel que le firmware l'a laissé, sans démarrage de zéro ; un vrai démarrage à froid à partir d'une carte réinitialisée. |
| `rdna4-dispclk=<MHz>`, `rdna4-dcfclk=<MHz>`, `rdna4-uclk=<MHz>`, `rdna4-fclk=<MHz>` | Les minimums d'horloge demandés au firmware de gestion d'énergie (`rdna4-dispclk=0` : horloges laissées telles quelles, pas de 4K). |
| `rdna4-vmshared=<0-2>`, `rdna4-hang=0` | Où tournent les tâches de calcul (2, par défaut : espaces d'adressage pris dans un pool, un par application ; 1 : deux files noyau partagées et huit espaces d'adressage) ; récupération d'une tâche bloquée désactivée. |
| `rdna4-trap=0` | Pas de gestionnaire d'interruption pour les shaders : un shader qui lit ou écrit de la mémoire qu'il n'a pas, ou ne finit jamais, arrête l'anneau graphique jusqu'au redémarrage. |
| `rdna4-client-policy=root` | Le client du runtime de calcul réservé à root. Par défaut, également pour l'utilisateur connecté et WindowServer (les applications du périphérique Metal natif) : uniquement dans un espace d'adressage GPU qui lui est propre (`rdna4-vm=1`) et sans les appels d'affichage, de capteurs et d'énergie. |
| `rdna4-nativews=0`, `rdna4-nativeheld=0` | Avec le GPU paravirtuel : le plug-in Metal d'Apple pour WindowServer (3 par défaut : celui du pilote) ; les cibles de WindowServer ne sont pas maintenues en VRAM. |
| `rdna4-cursor=1` | Un curseur matériel sans le GPU paravirtuel (via le pilote framebuffer d'Apple). |
| `rdna4-trace=1` | Journalise chaque requête que le pilote framebuffer d'Apple adresse au nôtre. |
| `rdna4-gputimeline=1` | Enregistre quand chaque soumission graphique et Vulkan s'est exécutée (aussi via `sysctl debug.rdna4_gputimeline` ; `tools/rig/gpu-timeline.py` le lit). |
| `rdna4-pcidiag=1` | Journalise l'état PCI de la carte autour de l'attachement du pilote. |
| `-rdna4dbg` | La journalisation de débogage de Lilu pour le plugin (builds DEBUG de Lilu). |

Les diagnostics et expérimentations (`rdna4-modedump`, `rdna4-dmubping`, `rdna4-dmubhist`, `rdna4-dmubver`, `rdna4-smuping`,
`rdna4-ihdump`, `rdna4-ih`, `rdna4-pspdump`, `rdna4-dptrain`, `rdna4-wakediff`, `rdna4-clocks`, `rdna4-coldprobe`,
`rdna4-lutbypass`, `rdna4-8bpc`, `rdna4-keepbpc`, `rdna4-pm`, `rdna4-sleeptest`, `rdna4-gfx*`, `rdna4-vm-*`, `rdna4-cursor*`,
`rdna4-pvgpu-class`, `rdna4-pvgpu-match`, `rdna4-accelcensus`, `rdna4-dscboot`, `rdna4-flip`, `rdna4-vbl`,
`rdna4-faultpage`, `rdna4-sleepkeep`, `rdna4-sleepabort`, `rdna4-steptrace`, `rdna4-ndrvdelay`, `rdna4-kextpoll`, `rdna4-jpegprobe`,
`rdna4-vpanub`, `rdna4-vrambench`, `rdna4-vrrprobe`, `rdna4-nativeapps`, ...) sont décrits là où ils sont utilisés dans `src/` et
dans `docs/` ([docs/index.md](../index.md)).

## Fonctionnement

Sur une carte sans pilote macOS, macOS pilote le framebuffer du firmware avec l'`IONDRVFramebuffer` générique d'Apple et
son NDRV de démarrage, qui ne connaît qu'un seul mode et ignore tout du moniteur. Chaque requête que ce pilote adresse à son NDRV passe
par `IONDRVFramebuffer::doDriverIO`.

1. **Hook** (`src/kext/common/plugin.cpp`) : Lilu détourne `doDriverIO` ; les framebuffers d'une carte Navi 48 sont servis par le kext,
   tout le reste par le code d'Apple. (Un kext `IOFramebuffer` autonome ne peut pas se charger : son framework réside dans la system
   kernel collection, OpenCore injecte dans la boot collection, et Tahoe ferme `/Library/Extensions` aux kexts signés
   ad hoc.)
2. **Périphérique** (`src/kext/display/device.cpp`) : les registres de la BAR5, le VBIOS, l'IP discovery, le pipe allumé par le firmware, les EDID
   des moniteurs, la table des modes.
3. **Réponses** (`src/kext/display/ndrv.cpp`) : modes, timings, état de connexion, EDID et alimentation de l'écran sont servis à partir de l'état du
   kext ; le code d'Apple garde le côté IOFramebuffer (cache des modes, console, gestion d'énergie).
4. **Écrans** : changements de mode, pipes supplémentaires, entraînement de lien et veille passent par le moteur d'affichage, principalement via les
   commandes du microcontrôleur d'affichage (DMUB), comme le fait `amdgpu` (`src/kext/display/modeset.cpp`, `src/kext/display/pipe2/pipe2.cpp`,
   `src/kext/io/dp/dptrain.cpp`).
5. **Calcul** (`src/kext/compute/compute.cpp`, `src/kext/compute/runtime.cpp`) : le PSP charge le firmware, puis le SMU, les moteurs graphique et de
   calcul, les moteurs de copie et les tables de pages du GPU démarrent.
6. **Metal** (`make PVGPU=1`) : par défaut, le kext publie son propre accélérateur (`src/kext/accel/rdna4accel.cpp`,
   `src/kext/accel/ioaccel_thunks.S`) et désigne son bundle de pilote Metal à Metal ; WindowServer et les applications tournent dessus, le
   flux de commandes étant soumis via le runtime du kext (`src/kext/compute/n48nkext.cpp`) et les shaders traduits depuis l'AIR par
   `air2amdgpu`. Avec `rdna4-accel=0 rdna4-pvgpu=1`, le kext joue à la place l'hôte de l'`AppleParavirtGPU` d'Apple
   (`src/kext/pvgpu/pvgpu.cpp`), en exécutant son flux de commandes sur la carte. Dans les deux cas, les écrans sont affichés par le moteur
   d'affichage de la carte (`src/kext/pvgpu/pvscanout.hpp`).

Ce que chaque couche a trouvé est publié dans le registre (`AtomBIOS,*`, `Discovery,*`, `Pipe,*`, `Modes,Count`,
`VRAM,TotalMB`, ...), visible avec `ioreg`.

## Runtime de calcul

Avec `rdna4-compute=7`, le kext publie `RDNA4ComputeService`, et les programmes lancés en root peuvent exécuter des noyaux gfx1201 tels que
clang les compile (`clang -target amdgcn-amd-amdhsa -mcpu=gfx1201`, puis `ld.lld -shared`) :

```sh
sudo rdna4-run info                   # étape, tas, espace d'adressage du client
sudo rdna4-run selftest               # noyaux avec LDS et barrières, chaque résultat vérifié
sudo rdna4-run bench                  # transferts, bande passante VRAM, SGEMM et WMMA face au CPU
sudo rdna4-run sensors                # température, puissance, horloges
sudo rdna4-run load k.hsaco my_kernel # charger un code object, décrire un noyau
```

Depuis le C, `src/gpubundle/include/librdna4.h` :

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

Les noyaux reçoivent leurs kernargs, jusqu'à 64 Kio de LDS par work-group et jusqu'à 16 Kio de mémoire scratch par lane ; ceux qui
demandent des pointeurs de dispatch ou de file sont refusés au chargement, avec la raison dans le journal du noyau.

## Compilation

Clonez avec les sous-modules (`git clone --recursive`, ou `git submodule update --init` ; ils se trouvent dans `lib/`).

```sh
tools/build/fetch-linux.sh      # une fois : les parties de Linux à partir desquelles le kext est compilé (lib/linux, sparse)
tools/build/fetch-firmware.sh   # une fois : les firmwares AMD pour l'initialisation du calcul (jeux des deux puces), dans lib/linux-firmware/amdgpu/
make                            # le kext et les programmes (x86_64, macOS 11 et ultérieur)
make PVGPU=1                    # la voie Metal : le pilote Metal propre au pilote par défaut (OpenGL, Vulkan via MoltenVK), paravirtuel avec rdna4-pvgpu=1
make PVGPU=1 metal-helper       # le traducteur de shaders correspondant
make mesa && make vkcube        # RADV et le vkcube de Khronos
make metal-driver               # AMDRadeonRDNA4MTLDriver.bundle : le pilote Metal avec librdna4, RADV et les utilitaires
make package                    # AMDRadeonRDNA4-<version>.pkg et .dmg : le kext, le bundle et ses daemons dans un seul installeur
make package GADGET=0           # la même chose sans l'app de la barre des menus, qui demande Xcode
make CONFIG=DEBUG               # non optimisé, avec DEBUG défini
make test                       # tests côté hôte : parseurs, fixtures EDID, plans des moteurs d'affichage comparés à ceux de Linux
make clean                      # ce que make a produit (make distclean : tout Build/)
tools/build/amdxc64.sh          # facultatif : amdxc64.dll de Proton depuis lib/wine (sparse), pour FSR 4 dans les jeux D3D12 sous Wine
```

Les résultats vont dans `Build/AMDRadeonRDNA4-<version>-<RELEASE|DEBUG>/` (le kext, le bundle du pilote, et `bin/` avec les programmes) ;
`make product-dir` affiche ce répertoire. Le `Makefile` fonctionne avec le GNU make 3.81 fourni par macOS et avec BSD make ;
`AMDRadeonRDNA4.xcodeproj` en est une façade.

Sans Xcode, ses Command Line Tools suffisent pour `make metal-driver` et `make package GADGET=0` : le compilateur que macOS
réserve aux apps produit alors les bibliothèques Metal du bundle (`tools/metal/metalc.m`). Les bibliothèques ainsi produites
demandent le macOS sur lequel elles ont été faites, ou un plus récent : compilez avec Xcode ce que d'autres installeront.

Sous **Linux / WSL**, avec une toolchain [osxcross](https://github.com/tpoechtrager/osxcross) construite à partir d'un SDK macOS
(le ld64 d'Apple est nécessaire pour les bundles de kext) : `tools/build/build-osxcross.sh`. `make test` n'a besoin que de clang.

## Test dans une VM

Les builds `VMTEST=1` prennent aussi en charge le `vmware-svga` de QEMU (sans travail sur les registres, avec un EDID de fixture, les changements de mode redimensionnant
l'affichage de la VM), pour un invité [OSX-KVM](https://github.com/kholia/OSX-KVM) :

```sh
tools/build/build-osxcross.sh VMTEST=1
tools/vm/vm-opencore.sh --kext "$(make -s product-dir VMTEST=1)"/AMDRadeonRDNA4.kext --lilu ~/kexts/Lilu.kext
```

`emu/` contient un modèle QEMU de la RX 9070 XT (son identité PCI, ses BAR, l'état des registres laissé par le GOP, des moteurs actifs
pour ce que le kext interroge, un pilote GOP dans sa ROM optionnelle) ; le build destiné à la vraie carte exécute ainsi ses propres chemins de code dans
la VM : `tools/vm/emu-build.sh`, puis `tools/vm/emu-boot.sh`. Le périphérique QEMU est sous GPL-2.0-or-later et le pilote GOP sous
BSD-2-Clause-Patent ; le reste du dépôt est sous BSD-3-Clause.

## Documentation

Le rôle de chaque répertoire et fichier source : [docs/index.md](../index.md). Les notes de conception et les mesures du
GPU paravirtuel sont dans `docs/m0-pvgpu.md` et `docs/m1-stream.md`, celles du pilote Metal natif dans
`docs/native-metal-spike.md`.

## Performances

Mesurées le 2026-12-27 avec la 0.6.0 sur une RX 9070 XT avec Resizable BAR activé, un Ryzen 7 9700X et macOS Tahoe 26.6.2.
Chaque valeur est la médiane de trois exécutions.

**Un Mac Apple M5 sert de référence dans les tests du projet** (GPU à 8 cœurs, 16 Go, macOS 26.5.2) : les tests Metal de `test/` y
sont aussi exécutés, et les résultats de la carte sont comparés à ceux du pilote d'Apple. Les tableaux donnent sa vitesse à titre
de comparaison. L'une est une carte graphique de bureau, l'autre un GPU intégré au processeur : ils comparent donc les deux
machines, pas les deux pilotes.

| Test | RX 9070 XT | Apple M5 |
|---|---|---|
| Multiplications-additions en FP32 | 40 TFLOPS | 3.0 TFLOPS |
| Un noyau qui lit et écrit des tampons de 4 Mio | 3230 GB/s | 299 GB/s |
| Un noyau qui lit et écrit des tampons de 256 Mio | 575 GB/s | 130 GB/s |
| Copie de tampons de 4 Mio | 2220 GB/s | 300 GB/s |
| Copie de tampons de 256 Mio | 574 GB/s | 133 GB/s |
| 1000 appels de dessin | 1.11 ms | 0.25 ms |
| 10000 appels de dessin | 11.2 ms | 0.77 ms |
| Construction de la structure d'accélération de 131072 triangles | 23 ms | 3.9 ms |
| Rayons sur des collines de 131072 triangles, depuis une caméra | 6700 millions/s | 3950 millions/s |
| Rayons sur des collines de 131072 triangles, dans des directions aléatoires | 2080 millions/s | 2650 millions/s |
| Rayons sur 131072 triangles dispersés, depuis une caméra | 878 millions/s | 1570 millions/s |
| Rayons sur 131072 triangles dispersés, dans des directions aléatoires | 514 millions/s | 340 millions/s |
| Rayons sur 2000 copies d'un maillage, depuis une caméra | 1530 millions/s | 1960 millions/s |
| Rayons sur 2000 copies d'un maillage, dans des directions aléatoires | 721 millions/s | 1040 millions/s |

Les débits comptent les octets lus et les octets écrits. Le M5 est devant pour les appels de dessin, la construction des
structures d'accélération et quatre des six tests de rayons.

| Jeux sur la carte | Résultat |
|---|---|
| vkQuake (MoltenVK), `timedemo demo1`, 1920x1080 | 139.5 fps |
| vkQuake2, `timedemo` `demo1.dm2`, 5120x2880 | 247 fps |
| OpenMW RTX, path tracing en Vulkan, 1920x1080, calculé en 1280x720 | 118.0 fps |

| MLX: Produit de matrices | RX 9070 XT | Apple M5 |
|---|---|---|
| 1024x1024, FP32 | 14.1 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP32 | 25.4 TFLOPS | 2.8 TFLOPS |
| 4096x4096, FP32 | 28.0 TFLOPS | 2.8 TFLOPS |
| 1024x1024, FP16 | 29.7 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP16 | 84.9 TFLOPS | 2.9 TFLOPS |
| 4096x4096, FP16 | 124.1 TFLOPS | 3.1 TFLOPS |

La carte exécutait MLX 0.34.0. Le M5 exécutait MLX 0.32.1 tel que Homebrew le compile, sans les noyaux pour les accélérateurs
neuronaux du M5 ; une version qui les contient n'a pas été mesurée. Quand une des matrices ou les deux sont transposées, le FP32
atteint 14 à 31 TFLOPS sur la carte.

Les programmes sont `test/metal-bench.m`, `test/ray-bench.m` et `test/mlx-matmul.cpp`.

## Problèmes connus

### Moniteurs et modes

- Sous Tahoe, un écran qui n'était pas connecté au démarrage ne s'allume pas quand on le branche plus tard : redémarrez avec l'écran
  connecté. (`rdna4-accelbare=0` montre à WindowServer les ports inutilisés, comme avant Tahoe, où cela fonctionne ; pas essayé sous
  Tahoe.)
- Les modes DisplayPort rapides sans DSC ne sont calculés que pour un écran de démarrage sur le premier connecteur DisplayPort de
  la carte, jusqu'à 3840x2160. Sur les autres connecteurs, et pour les modes plus larges, l'écran reste sur un mode plus lent si
  la table du kext ne contient pas le timing. Une issue avec le nom du moniteur et les lignes `modes:` du journal suffit pour le
  faire ajouter.
- Display Stream Compression (DSC, pour des modes comme 3840x2160 à 120, 144 et 240 Hz) ne fonctionne que sur l'écran de démarrage
  DisplayPort, sur le premier connecteur DisplayPort de la carte, avec la console OpenCore à la taille même du mode. Une console plus petite suffit quand cet écran est le seul connecté. La 4K à 240 Hz peut
  manquer à côté d'un deuxième écran. Le DSC ne fonctionne pas sur un deuxième écran.
- Les modes plus grands que la console OpenCore ne fonctionnent sur un écran de démarrage DisplayPort que s'il est le seul écran connecté.
  Un écran de démarrage HDMI reste à la taille de la console, sauf un moniteur 4K derrière un adaptateur DP++ passif. Régler `Resolution`
  sur `Max` dans OpenCore évite les deux.
- Pas de DisplayPort MST (moniteurs chaînés, hubs et docks MST).
- Pas de HDMI 2.1 (FRL) : le HDMI s'arrête à 600 MHz, soit 3840x2160 à 60 Hz.
- Le HDR ne fonctionne que sur un écran de démarrage DisplayPort dont l'EDID accepte le HDR10, et les données de mastering sont laissées au moniteur.
- Pas d'audio via HDMI.

### Graphismes, calcul et vidéo

- L'exécution de commandes encodées par un shader fait attendre la carte par le CPU, une fois par exécution. Un dessin
  tessellé aussi, tant que la carte écrit encore ses facteurs.
- En mode paravirtuel (`rdna4-accel=0 rdna4-pvgpu=1`), il n'y a ni ray tracing, ni heaps Metal, ni argument buffers, ni indirect
  command buffers, et au plus 16 textures par étage ; le WebGL de Chrome ne tourne donc pas. Le pilote natif (par défaut) dispose
  de tout cela.
- OpenGL sur la carte nécessite le moteur de rendu de Tahoe 26.6.2 ; sur les autres versions de Tahoe, OpenGL tourne en logiciel.
- Une image déjà en cours ne peut pas être interrompue : la carte ne passe du travail graphique d'une application à celui d'une autre qu'entre
  deux tâches, si bien qu'un jeu lourd peut rendre le bureau saccadé. Un draw qui ne finit jamais
  occupe la carte environ deux secondes, puis il est arrêté et son application en est informée.
- Les fenêtres de Chromium et d'Electron affichent parfois des blocs de 64 pixels d'une image plus ancienne (issue #114).
- La vidéo dans les navigateurs peut perdre des images, constaté avec un seul écran (issue #112) ; `rdna4-headvbl=1` a aidé la personne
  qui l'a signalé.
- Un flux VP9 ou AV1 qui change de taille entre deux images clés (reference scaling) n'est pas décodé, pas plus que la super-résolution
  AV1. Un changement de taille sur une image clé est suivi.
- HDCP : le contenu protégé (achats et locations dans l'app Apple TV, flux DRM dans Safari) ne se lit pas. Le lien vers un
  moniteur DisplayPort est chiffré en HDCP 2.2 ou 1.4 si le moniteur le prend en charge (`rdna4-hdcp=0` le désactive ;
  [docs/hdcp-plan.md](../hdcp-plan.md)) ; en HDMI, il n'y a pas de HDCP. De toute façon, il est peu probable que FairPlay accepte
  le décodage vidéo propre au pilote (issue #109).

### Machines et cartes

- La carte doit piloter l'écran principal du firmware. Si c'est un autre GPU qui le pilote (un iGPU Intel, par exemple), le calcul et le
  Metal du pilote ne démarrent pas.
- L'horloge mémoire reste à son niveau maximal, ce qui coûte de l'énergie au repos, tant qu'un écran autre que l'écran de
  démarrage tourne en 4K, tant que le mode de l'écran de démarrage dépasse 600 MHz (4K à 144 Hz), et dans les modes dont le blanc
  vertical dure moins de 600 µs (la plupart des fréquences élevées, et beaucoup de modes à 60 Hz en reduced blanking). Elle est
  relâchée pendant la veille des écrans.
- Les cartes Navi 44 (RX 9060 XT, RX 9060) n'ont tourné que sur des machines d'utilisateurs. Sur l'une d'elles, WindowServer s'arrête pendant
  la configuration des écrans (issue #42).
- Sur une RX 9070 GRE sous Sequoia 15.8.3, Weather.app quitte dès son ouverture (issue #108).
- En passthrough vers une VM (Proxmox, VFIO), la carte peut figer l'hôte quand macOS s'est éteint ou a redémarré et que la VM démarre à nouveau
  (issue #130).
- Sur une RX 9070 XT (Tahoe 26.7.5), Metal ne démarre pas quand Resizable BAR est activé, et un écran 4K scintille quand
  il est désactivé. La cause n'est pas encore connue (issue #201).

## Licence

AMDRadeonRDNA4 est publié sous la [BSD 3-Clause License](../../LICENSE), copyright (c) 2026 Sunneva N. Mariu. Une release contient aussi
des composants sous leurs propres licences, dont les firmwares d'AMD : [docs/licenses.md](../licenses.md) en donne la liste. Le périphérique
QEMU dans `emu/` est sous GPL-2.0-or-later et son pilote GOP sous BSD-2-Clause-Patent ; aucun des deux ne figure dans une release.
