<div align="center">

[English](../../README.md) | [Français](README.fr.md) | [Español](README.es.md) | [Português](README.pt-BR.md) | [Deutsch](README.de.md) | [Dansk](README.da.md) | [Svenska](README.sv.md) | [Íslenska](README.is.md) | [Polski](README.pl.md) | [Türkçe](README.tr.md) | [العربية](README.ar.md) | [فارسی](README.fa.md) | [हिन्दी](README.hi.md) | [Русский](README.ru.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [조선말](README.ko-KP.md)

# AMDRadeonRDNA4

Controlador nativo de pantalla y gráficos RDNA 4 para macOS

Tarjetas compatibles:

Radeon RX 9060 | Radeon RX 9060 XT | Radeon RX 9070 | Radeon RX 9070 XT | Radeon RX 9070 GRE | Radeon AI PRO R9700

[![CI](https://img.shields.io/github/actions/workflow/status/RX4Darwin/AMDRadeonRDNA4/ci.yml?branch=next&label=CI)](https://github.com/RX4Darwin/AMDRadeonRDNA4/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/RX4Darwin/AMDRadeonRDNA4?color=yellow)](../../LICENSE)
[![Arch](https://img.shields.io/badge/arch-x86__64-blue)](#tarjetas-compatibles)
[![GPU](https://img.shields.io/badge/GPU-AMD%20Radeon%20RDNA4-red?logo=amd&logoColor=white)](#tarjetas-compatibles)
[![OS](https://img.shields.io/badge/OS-macOS-grey?logo=apple&logoColor=white)](#versiones-de-macos)
[![Issues](https://img.shields.io/github/issues/RX4Darwin/AMDRadeonRDNA4?color=yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/issues)
[![PRs](https://img.shields.io/badge/PRs-welcome-yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/pulls)
[![Release](https://img.shields.io/github/v/release/RX4Darwin/AMDRadeonRDNA4?color=orange)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases/latest)
[![Contributors](https://img.shields.io/github/contributors/RX4Darwin/AMDRadeonRDNA4?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/graphs/contributors)
[![Downloads](https://img.shields.io/github/downloads/RX4Darwin/AMDRadeonRDNA4/total?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases)
[![Stars](https://img.shields.io/github/stars/RX4Darwin/AMDRadeonRDNA4?style=flat)](https://github.com/RX4Darwin/AMDRadeonRDNA4/stargazers)

![Acerca de este Mac: AMD Radeon RX 9070 XT 16 GB en macOS Tahoe 26.6.2](../images/about-this-mac.webp)

</div>

> Esta es una traducción; si difiere del original, prevalece el [README en inglés](../../README.md).

Un controlador de macOS para las tarjetas gráficas AMD Radeon **RDNA 4** (Navi 48: RX 9070 XT, RX 9070, RX 9070 GRE, Radeon AI PRO R9700;
Navi 44: RX 9060 XT, RX 9060) en Hackintosh x86_64. Es un **plugin de Lilu**, inyectado por OpenCore y compilado con
MacKernelSDK; también se compila de forma cruzada en Apple Silicon y en Linux/WSL.

macOS no tiene ningún controlador para RDNA 3 ni RDNA 4: la compatibilidad de Apple con AMD termina en RDNA 2, y un controlador de RDNA 2 no puede
hacerse pasar por uno de Navi 48 falseando identificadores (sus flujos de comandos son de otra arquitectura). AMDRadeonRDNA4 controla la tarjeta por sí mismo:

- **Pantallas**: hasta cuatro, por DisplayPort y HDMI, con los modos del monitor, cambio de modo, conexión en caliente,
  reposo de la pantalla y reposo del sistema. El controlador de pantalla (DCN 4.01) lo programa el kext, siguiendo el display core
  de `amdgpu`.
- **Metal, OpenGL y Vulkan** para el escritorio y las aplicaciones: el controlador incluye su propio controlador Metal para la tarjeta, sobre su
  propio acelerador, de modo que WindowServer compone en la tarjeta y las aplicaciones Metal, OpenGL y Vulkan (a través de MoltenVK) dibujan en
  ella, de forma predeterminada y sin GPU virtual (compilar con `make PVGPU=1`). El controlador de GPU paravirtual de macOS se conserva como
  alternativa (`rdna4-accel=0 rdna4-pvgpu=1`).
- **Cómputo**: el procesador de comandos GFX12, sus anillos, la gestión de memoria y un entorno de ejecución de cómputo para kernels gfx1201,
  escritos desde cero.

Las versiones y lo que cambió cada una están en [CHANGELOG.md](../../CHANGELOG.md); las ramas, los números de versión y las publicaciones, en
[CONTRIBUTING.md](../../CONTRIBUTING.md). Hasta octubre de 2026 el controlador se llamaba RDNA4FB, y los archivos de registro antiguos llevan ese
nombre.

## Tarjetas compatibles

| Tarjeta | Chip | ID PCI (revisión) | Estado |
|---|---|---|---|
| <sub>Radeon RX 9070 XT</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC0`)</sub> | <sub>**Compatible.** La tarjeta en la que se desarrolla y prueba todo.</sub> |
| <sub>Radeon RX 9070</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC3`)</sub> | <sub>**Compatible, usada por usuarios.** El escritorio sobre el acelerador propio del controlador con Metal y OpenGL: Sequoia 15.8.2 con tres pantallas 4K (un colaborador, PR 45, 61, 119, 125), Tahoe 26.7.3 con dos pantallas DisplayPort y una pantalla 5K a 240 Hz (issues #106, #124).</sub> |
| <sub>Radeon RX 9070 GRE</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC2`)</sub> | <sub>**Compatible, usada por usuarios.** En una tarjeta de revisión `0xC2` con Tahoe 26.7.2 el escritorio se compone en la tarjeta con Metal desde la 0.4.0 (issue #10); con Sequoia 15.8.3 el escritorio acelerado funciona en la 0.5.4, donde Weather.app aborta al compilar un kernel de Metal Performance Shaders (issue #108, abierto). Se informan sus 48 unidades de cómputo.</sub> |
| <sub>Radeon AI PRO R9700</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7551`</sub> | <sub>**Compatible, usada por un colaborador.** Pasada a Sequoia 15.8.1 en una VM de Proxmox: el escritorio sobre el acelerador propio del controlador a 3440x1440, juegos Metal, cambios de modo y la pantalla de arranque a su propia frecuencia de actualización (PR 46-49, 55, 56). La retención del reloj de memoria para intervalos de borrado vertical cortos y la protección de GFXOFF para VM están en el PR 54 (abierto). Aún no se ha ejecutado en hardware físico.</sub> |
| <sub>Radeon RX 9060 XT</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590` (`0xC0`)</sub> | <sub>**Experimental: solo usada por usuarios.** En una RX 9060 XT de 8 GB (Tahoe 26.6.2, dos pantallas HDMI, issue #34) se completa toda la puesta en marcha y WindowServer compone en la tarjeta: Liquid Glass, Metal, HDMI a 144 y 240 Hz. En una RX 9060 XT de 16 GB en un equipo con iGPU de Intel (Tahoe 26.7.2, issue #42) la puesta en marcha termina, pero WindowServer aborta mientras configura las pantallas (abierto). La RX 9060 XT de otro usuario maneja un MSI MP243X a 75 y 100 Hz por DisplayPort (Tahoe 26.7.4, issue #127). Otra RX 9060 XT de 16 GB funciona con aceleración con la 0.5.11 (issue #162). El kext lleva el conjunto de firmware propio de la tarjeta (PSP 14.0.2, SMU 14.0.2, SDMA 7.0.0, GC 12.0.0), elegido según la versión de GC que informa la tarjeta. Medido en una RX 9060 XT de 16 GB con Linux: las mismas bases de registros y el mismo `GB_ADDR_CONFIG` que la RX 9070 XT, 2 motores de sombreado y 32 unidades de cómputo, las rutas de pantalla de su VBIOS (dos DisplayPort, una HDMI) analizadas por las pruebas del host, y los flujos del triángulo y del triángulo de color del kext dibujando correctamente; el kext también recorre todas las etapas de la puesta en marcha en el emulador con la VBIOS y el firmware de esa tarjeta (PR 17). No se ha ejecutado aquí en una tarjeta Navi 44.</sub> |
| <sub>Radeon RX 9060</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590`</sub> | <sub>Como la RX 9060 XT, sin probar; por ahora se nombra y se cuenta como una RX 9060 XT (32 unidades de cómputo).</sub> |

Todo lo que difiere entre las tarjetas (tamaño de la VRAM, motores de sombreado, rutas de pantalla, ubicación del grupo de cómputo) se lee
de la tarjeta, no se supone (`src/kext/amdgpu/sku.hpp` solo contiene los nombres y el número de unidades de cómputo). Un solo kext lleva el firmware de
ambos chips cuando los dos conjuntos están en `lib/linux-firmware/amdgpu/` (`tools/build/fetch-firmware.sh` descarga ambos); una tarjeta cuyo conjunto
falte en la compilación se detiene en la etapa del firmware con un mensaje que lo indica.

En una RX 9060 XT con Linux, leer los registros del motor de pantalla uno tras otro (`tools/linux/linux-capture.sh`)
congeló el equipo en `ODM_MEM_PWR_CTRL2`; el kext nunca lo lee, y `docs/emu-linux.md` tiene los detalles.

## Versiones de macOS

| macOS | Estado |
|---|---|
| <sub>macOS 27 (kernel x86_64, p. ej. Liberator)</sub> | <sub>**Aún no ejecutado**. El kext acepta Darwin 26; el propio Lilu necesita ahí `-lilubetaall` hasta que una versión de Lilu lo admita.</sub> |
| <sub>**Tahoe 26.6.2**</sub> | <sub>**Probado**: el sistema de pruebas principal. Todo lo de *Funciones* funciona aquí, incluidos Metal, OpenGL y Vulkan.</sub> |
| <sub>Tahoe 26.7.2 - 26.7.5</sub> | <sub>**Informado por usuarios**: el escritorio sobre el acelerador del controlador en RX 9070 XT (26.7.3, issues #23 y #40 y los PR de un colaborador), una RX 9070 (26.7.3, issues #106 y #124), una RX 9070 GRE (26.7.2, issue #10); las pantallas de una RX 9060 XT (26.7.4, issue #127) y su puesta en marcha (26.7.2, issue #42). No ejecutado aquí.</sub> |
| <sub>Tahoe 26.0 - 26.6.1, 26.8 y posteriores</sub> | <sub>**Falta probar.** Las pantallas y el cómputo deberían funcionar como en 26.6.2. OpenGL en la tarjeta necesita el renderizador de Tahoe 26.6.2 (el kext lo parchea al cargarse; cualquier otra versión se queda en software), y la búsqueda de IOSurface del controlador sigue los detalles internos de IOSurface de 26.6.2.</sub> |
| <sub>**Sequoia 15.8.2**</sub> | <sub>**Probado** por un colaborador (Jan Claußen) en una RX 9070: el escritorio sobre el acelerador propio del controlador con tres pantallas 4K (dos detrás de adaptadores DP++ pasivos), conexión en caliente y ventanas OpenGL (kitty) sobre el dispositivo Metal del controlador; ritmo de fotogramas para aplicaciones GL (Mixxx), el fondo de pantalla de video y el video por hardware (PR 45). El reposo del sistema no es utilizable en ese equipo (`rdna4-syssleep=0`).</sub> |
| <sub>Sequoia 15.8.1, 15.8.3</sub> | <sub>**Informado por usuarios**: una AI PRO R9700 pasada a 15.8.1 en una VM de Proxmox (un colaborador, PR 46-49, 54-56) y una RX 9070 GRE con 15.8.3 (issue #108), ambas con el escritorio sobre el acelerador del controlador. No ejecutado aquí.</sub> |
| <sub>Sequoia 15.0 - 15.7</sub> | <sub>**Falta probar.**</sub> |
| <sub>Sonoma 14, Ventura 13, Monterey 12</sub> | <sub>**Falta probar.** El kext se compila para macOS 11 y posteriores, pero nada de él se ha ejecutado en estas versiones.</sub> |
| <sub>**Big Sur 11.6.6 / 11.7.10**</sub> | <sub>**Probado** para las pantallas (dos pantallas, cambio de modo, conexión en caliente, reposo de la pantalla) y el cómputo, hasta octubre de 2026. Metal y el acelerador del controlador nunca se ejecutaron en él.</sub> |

En macOS 26 se necesita Lilu **1.7.1 o posterior** (las versiones anteriores de Lilu se desactivan solas allí).

## Funciones

### Pantallas

- La pantalla que encendió el firmware (GOP) se toma sin parpadeo ni reinicio: su EDID se lee por DisplayPort AUX o
  HDMI DDC, sus modos se ofrecen a macOS y el monitor aparece con su nombre en Ajustes del Sistema.
- **Cambio de modo** en DisplayPort y HDMI, a partir de los modos del EDID del monitor: HDMI hasta 600 MHz (HDMI 2.0, con
  scrambling, para un monitor que anuncia SCDC), DisplayPort con el enlace reentrenado por el kext para modos por encima de lo que
  entrenó el firmware (2560x1440 a 144 Hz, 3840x2160 a 60 Hz). Frecuencias de actualización altas (1920x1080 a 120 y 144 Hz). Para
  una pantalla de arranque en el primer conector DisplayPort de la tarjeta, el kext calcula por sí mismo los tiempos del motor de
  pantalla, para cualquier modo de hasta 3840x2160 y un reloj de píxel de 1080 MHz.
- **Varias pantallas**: hasta tres además de la pantalla de arranque (`rdna4-heads`), dos probadas a la vez. El kext enciende
  por sí mismo las canalizaciones adicionales, con secuencias de registros generadas a partir del propio código DCN 4.01 de Linux: HDMI en cualquiera de los conectores HDMI,
  DisplayPort con el entrenamiento de enlace propio del kext (`rdna4-head2dp=1`), monitores HDMI detrás de adaptadores DP++ pasivos.
- **Conexión en caliente** de la segunda pantalla: al desconectarla queda fuera de línea en macOS, al conectarla se enciende de nuevo, también cuando
  pasa al otro conector HDMI. En Tahoe la pantalla tiene que estar conectada en el arranque ([Problemas conocidos](#problemas-conocidos)).
- **HiDPI y modos escalados**, mayores que el monitor ("parece 2560x1440" en un monitor 4K), escalados en la tarjeta.
- **Cursor por hardware** en todas las pantallas, HiDPI incluido (así WindowServer no redibuja nada cuando se mueve el puntero).
- **Frecuencia de actualización variable (FreeSync)** en los monitores DisplayPort que la admiten (48-144 Hz en los dos del equipo de pruebas), a las frecuencias
  máximas del monitor, también con HDR activado.
- **HDR** en una pantalla de arranque DisplayPort cuyo EDID admite HDR10: macOS lo ofrece en Pantallas, y el monitor recibe los metadatos
  HDR (PQ) y BT.2020 a 10 bits por componente, también en los tamaños HiDPI "parece" (a 60 Hz y a la frecuencia máxima del
  monitor: dibujado al doble de tamaño y reducido, nítido). HDR en un tamaño menor que el 4K del monitor funciona sobre su modo 4K de la
  misma frecuencia, ampliado (más suave).
- **Audio por DisplayPort**: cada pantalla DisplayPort es una salida de sonido, configurada a partir de su propio EDID, a través del propio
  controlador de audio de GPU de Apple.
- **Reposo de la pantalla y reposo del sistema**: las pantallas entran en reposo y se reactivan; el sistema entra en reposo y se reactiva con el escritorio de nuevo en
  todas las pantallas un par de segundos después de pulsar una tecla (la tarjeta se pone en marcha de nuevo desde cero tras perder la
  alimentación).
- **Arranque en frío**: el motor de pantalla puede iniciarse con el firmware de pantalla propio del kext y encenderse desde cero, incluso
  después de un reinicio de la tarjeta (`rdna4-dmubload`, `rdna4-dcninit`, `rdna4-coldboot`).

### Metal

El controlador tiene su propio controlador Metal para la tarjeta: un plug-in de Metal (`AMDRadeonRDNA4MTLDriver.bundle`) que carga el
Metal.framework de Apple, ejecutándose sobre el acelerador y el envío de comandos propios del controlador: Metal de forma nativa, sin GPU virtual.
WindowServer y las aplicaciones lo usan de forma predeterminada (`src/kext/common/trial.cpp`; `rdna4-accel`, `rdna4-nativews`). Los shaders llegan en el formato
AIR de Apple y un programa auxiliar los traduce a gfx1201 (`src/gpubundle/helpers/air2amdgpu/air2amdgpu.cpp`, LLVM).

- El escritorio: WindowServer compone en la tarjeta, y el motor de pantalla de la tarjeta envía la imagen a las pantallas. La ventana de inicio de sesión, el
  Dock, Liquid Glass con su vidrio desenfocado, las ventanas de las aplicaciones, los fondos de pantalla animados.
- Cómputo (también despachos indirectos) y copias de bloques (blits); dibujados de todas las formas (indexados,
  instanciados, indirectos, reinicio de primitivas), descriptores de vértices (también con pasos dinámicos), hasta ocho
  adjuntos de color, fusión (también fusión de doble fuente), las pruebas de profundidad y de stencil, multimuestreo 2x,
  4x y 8x, sRGB, texturas con niveles de mip, vistas y arreglos de texturas, texturas 3D, IOSurfaces.
- **Trazado de rayos**: estructuras de aceleración (triángulos, cajas delimitadoras, curvas e instancias), consultas de rayos y
  funciones de intersección en los shaders, con los aceleradores de rayos de la tarjeta: las sombras con trazado de
  rayos de MetalQuake.
- Juegos 3D: MetalQuake en HDR en una pantalla 4K a unos 160 fotogramas por segundo.
- Shaders de malla y de objeto, teselación, punteros a función, bibliotecas dinámicas, archivos binarios (binary
  archives), búferes de comandos indirectos (codificados por la CPU o por un shader), consultas de oclusión, raster
  order groups, placement heaps, MSAA 8x, texturas comprimidas BC y marcas de tiempo de la GPU.
- WebGL en Safari y Chrome (`rdna4-webkitgpu`, activado de forma predeterminada, permite al proceso de GPU aislado de Safari cargar el bundle).
- `tools/metal/m1/mtlprobe.m` lo comprueba (`mtlprobe all`).

**La GPU paravirtual de Apple** (la opción predeterminada antes de la 0.4.0; ahora `rdna4-accel=0 rdna4-pvgpu=1`) se conserva como alternativa:
macOS incluye un controlador Metal para la GPU paravirtual de sus máquinas virtuales (`AppleParavirtGPU`), y con `make PVGPU=1`
el kext hace de anfitrión de esa GPU en la tarjeta (`src/kext/pvgpu/pvgpu.cpp`), ejecutando el flujo de comandos de Apple en la RX 9070. No tiene trazado
de rayos, heaps de Metal, búferes de argumentos ni búferes de comandos indirectos, y da a los shaders como máximo 16 texturas por etapa, por lo que
algunas aplicaciones (el WebGL de Chrome mediante Dawn) no funcionan con ella.

### OpenGL

El OpenGL 4.1 de macOS funciona sobre Metal (`AppleMetalOpenGLRenderer`) y, por tanto, en la tarjeta a través del dispositivo Metal del controlador
(`rdna4-accelgl`, activado de forma predeterminada), de modo que los programas OpenGL dibujan en la tarjeta sin cambios: kitty, Mixxx, Sublime Text. Solo con el renderizador de Tahoe
26.6.2 (el kext lo parchea al cargarse).

### Vulkan

- **A través de MoltenVK** sobre Metal: las aplicaciones y juegos Vulkan funcionan como en cualquier Mac. El dispositivo
  Metal propio del controlador tiene búferes de argumentos de Metal, así que MoltenVK funciona sobre él sin cambios; en
  el controlador paravirtual de Apple (que carece de ellos) `src/gpubundle/vulkan/moltenvk/install.sh` (una vez por
  usuario) los desactiva.
- **RADV**, el controlador Vulkan de Mesa, compilado para macOS (`make mesa`, `src/gpubundle/vulkan/`): Vulkan en la
  tarjeta sin Metal, en ventanas (`VK_EXT_metal_surface`), hasta seis programas a la vez. Los programas que usan el
  cargador de Khronos lo encuentran a través del manifiesto del bundle del controlador (ver más abajo);
  `src/gpubundle/vulkan/radv-app.sh` crea una copia de una aplicación compilada para MoltenVK que funciona con RADV.

### Video

El motor de video de la tarjeta (VCN 5.0) y el decodificador JPEG, a través de Vulkan Video de RADV:

- **Decodificación para el video propio de macOS** (VideoToolbox: QuickTime Player, Safari, las vistas previas de Fotos): H.264, HEVC (Main, Main
  10, imágenes HEIC), VP9 (8 y 10 bits) y AV1 (8 y 10 bits), hasta 4K, y motion JPEG.
- **Codificación** a través de los propios codificadores por hardware de VideoToolbox ("Apple H.264 (HW)", "Apple HEVC (HW)") y el codificador AV1 propio
  del controlador (8 bits 4:2:0, unos 500 fps a 1080p), de modo que las exportaciones de AVFoundation y las aplicaciones que
  piden codificación por hardware usan la tarjeta. Las grabaciones de pantalla (la barra de Captura de pantalla, QuickTime,
  `screencapture -v`) también se codifican en la tarjeta.
- `ffmpeg -hwaccel vulkan` decodifica y codifica en la tarjeta a través de RADV.

Activado de forma predeterminada; `rdna4-vcn=0` deja apagado el motor de video, `rdna4-gva=0` mantiene en software el video propio de macOS. `docs/vcn-plan.md` y
`docs/jpeg-plan.md` tienen los detalles.

### Escalado y ajustes de juegos

- **MetalFX** en la tarjeta: su escalador espacial como AMD FSR 1 y su escalador temporal como AMD FSR 3.1 (los ajustes de MetalFX de Quake II y
  de MetalQuake).
- En la pestaña Tweaks de [RDNA4 Gadget](#rdna4-gadget): **Super Resolution** (FSR 1 para juegos dibujados por debajo del tamaño de la pantalla, con una escala de renderizado),
  **Anti-Lag** (Anti-Lag 2 para los juegos Vulkan que lo integran).

### Planificación

El trabajo gráfico de cada aplicación va a una cola de hardware propia, planificada por el firmware MES de la tarjeta (`rdna4-mes`, activado de forma
predeterminada; `rdna4-mes=0` pone todas las aplicaciones en el único anillo gráfico, como antes). La cola de WindowServer se mantiene corta
(`rdna4-mesdepth=1`), para que un fotograma de una aplicación no espere detrás de varios de WindowServer. Una aplicación Vulkan (RADV) mantiene solo un
envío a la vez en el anillo gráfico (`rdna4-n48ndepth=1`), para que el escritorio no espere detrás de la cola de un juego; `sudo
sysctl debug.rdna4_n48nmes=1` (o `rdna4-n48nmes`) da en cambio a las aplicaciones Vulkan colas MES propias, como prueba.
`tools/rig/gpu-timeline.py` registra qué se ejecutó en la tarjeta y cuándo.

### Cómputo

`rdna4-run` y `librdna4` ejecutan kernels gfx1201 (tal como los compila clang) en la tarjeta desde programas ejecutados como root:
búferes en VRAM, transferencias DMA, un despacho 3D, cada cliente en un espacio de direcciones propio. SGEMM a 10-12 TFLOPS, las
unidades matriciales (WMMA) a 99 TFLOPS en FP16. Ver *Entorno de ejecución de cómputo* más abajo.

### Aprendizaje automático (MLX)

**Experimental, desde la 0.5.10.** [MLX](https://github.com/ml-explore/mlx) de Apple, compilado para x86_64 con su backend de
Metal activado (una línea de su `CMakeLists.txt`), funciona en el dispositivo Metal del controlador. Las 72 operaciones que
comprueba `test/mlx-ops.cpp` dan los resultados correctos, y los números aleatorios (`mx.random`) funcionan. Una multiplicación de
matrices de 4096x4096 alcanza unos 28 TFLOPS en FP32 y, en las unidades de matrices de la tarjeta, 124 TFLOPS en FP16.

BF16 también usa las unidades de matrices, y entre las operaciones comprobadas hay multiplicaciones de matrices cuantizadas.
Hasta ahora solo se han probado operaciones sueltas, no un modelo completo como un modelo de lenguaje.

### Energía

- El firmware de gestión de energía ejecuta sus funciones: el reloj gráfico sigue la carga (3,2 GHz bajo carga, unos
  250 MHz en reposo), y los relojes de pantalla se mantienen en lo que necesitan las pantallas.
- Sensores: temperatura, potencia, relojes y actividad (`rdna4-run sensors`), también en las `PerformanceStatistics` del acelerador con
  las claves que usan los controladores AMD de Apple, de modo que el historial de GPU del Monitor de Actividad, AMD Power Gadget e iStat los leen.
- **GFXOFF**: el bloque gráfico se apaga cuando ha estado inactivo durante 100 ms (unos 3 W menos mientras la imagen está quieta;
  `rdna4-gfxoff=0` lo desactiva), también mientras MES planifica las colas de las aplicaciones (`sudo sysctl debug.rdna4_mesgfxoff=0` lo mantiene
  encendido en ese caso). Mientras una aplicación (no WindowServer) trabaja, permanece encendido: durante 250 ms después de un dibujado y 2 s después de un despacho de cómputo
  (`debug.rdna4_gfxoff_gfx_ms`, `debug.rdna4_gfxoff_ms`), y el trabajo de cómputo pide al firmware de gestión de energía su perfil
  COMPUTE (`debug.rdna4_workload`). El reloj de memoria se escala según las pantallas.
- **Control de ventiladores**: la curva propia de la tarjeta o una personalizada de cinco puntos, con cero RPM incluido ([RDNA4 Gadget](#rdna4-gadget)).
- Ajustes persistentes: `sudo sysctl debug.rdna4_settings="on rdna4-gfxcap=2000"` (la variable de NVRAM `rdna4-settings`), aplicados en
  cada arranque por debajo de un argumento de arranque del mismo nombre, para `rdna4-pvcursor`, `rdna4-accelgl`, `rdna4-head2dp`, `rdna4-pvfast`,
  `rdna4-hotplug` y `rdna4-gfxcap`. Un arranque que no dura dos minutos los desactiva.

## RDNA4 Gadget

<div align="center">

![RDNA4 Gadget: las lecturas en la barra de menús y las pestañas Driver, Tweaks, Fans y Gadget](../images/gadget.gif)

</div>

Una aplicación de la barra de menús para la tarjeta y el controlador. El instalador coloca `RDNA4Gadget.app` en /Applications; `make gadget` la
compila a partir de `src/gadget`. Necesita macOS 13 o posterior.

- **Lecturas**: la temperatura de la tarjeta, y su potencia si lo deseas, en la barra de menús. Un clic muestra el punto más caliente (hotspot), los
  relojes de la GPU y de la memoria, la carga, el ventilador y la memoria de video en uso, con gráficas de la temperatura y la potencia de los
  dos últimos minutos.
- **Driver**: la versión instalada junto a la última versión publicada, con una notificación cuando sale una nueva. Instala, actualiza
  y elimina el controlador: el kext va a la EFI desde la que arrancó OpenCore, y el `config.plist` anterior se conserva para poder
  volver atrás. Las compilaciones de prueba solo se ofrecen si las pides.
- **Tweaks**: Super Resolution (AMD FSR 1) con una escala de renderizado y nitidez, MetalFX mediante AMD FSR, FSR 4 para juegos de Windows
  con Wine, Anti-Lag y Anti-Lag 2.
- **Fans**: la curva de ventilador propia de la tarjeta o una personalizada de cinco puntos, y si el ventilador se detiene cuando la tarjeta está
  fría (cero RPM).
- **Otros plug-ins de GPU**: se muestran las claves SMC de un plug-in de GPU de VirtualSMC (`TGDD`, `TG0P`, ...) cuando lo hay.
- **Idiomas**: la aplicación sigue el idioma de macOS, en los mismos 18 idiomas que este README.

## Instalación

Desde la 0.6.0, el instalador lo hace todo, incluida la partición EFI:

1. Ten **Lilu 1.7.1 o posterior** activado en `Kernel → Add`, y ajusta `csr-active-config`, `SecureBootModel` y la
   BIOS como en [Ajustes de OpenCore](#ajustes-de-opencore): el instalador avisa sobre los dos primeros y no cambia
   ninguno. Guarda una copia de tu EFI que sepas que funciona en una memoria USB.
2. Abre `AMDRadeonRDNA4-<version>.dmg` y el paquete que contiene. No está firmado, así que macOS lo rechaza la primera
   vez: ve a **Ajustes del Sistema → Privacidad y seguridad** y haz clic en **Abrir igualmente**. O en Terminal: `sudo
   installer -pkg AMDRadeonRDNA4-<version>.pkg -target /`.
3. Encuentra la partición EFI desde la que arrancó OpenCore, la monta, copia allí el kext, lo añade a `config.plist`
   después de Lilu, desactiva otros kexts gráficos y ajusta `boot-args`, `NVRAM → Delete` y `ResizeAppleGpuBars`. El
   `config.plist` y el kext anteriores quedan en `EFI/rdna4-backups`. Si no puede hacerlo con seguridad (sin Lilu, con
   vault, OpenCore en dos particiones), dice por qué y no cambia nada.
4. Reinicia.

### A mano

1. Usa **Lilu 1.7.1 o posterior**.
2. Copia `AMDRadeonRDNA4.kext` (de una versión publicada, o de `Build/AMDRadeonRDNA4-<version>-RELEASE/`) a `EFI/OC/Kexts/` y añade
   una entrada en `Kernel → Add` **después de Lilu**:

   | Clave | Valor |
   |-----|-------|
   | `BundlePath` | `AMDRadeonRDNA4.kext` |
   | `ExecutablePath` | `Contents/MacOS/AMDRadeonRDNA4` |
   | `PlistPath` | `Contents/Info.plist` |
   | `Arch` | `x86_64` |
   | `Enabled` | `true` |

   No hace falta firma de código, cambio de SIP ni aprobación del kext: OpenCore lo inyecta en la colección de arranque igual que a Lilu
   mismo.
3. Desactiva los demás kexts de GPU (WhateverGreen) para que nada más reclame la tarjeta.
4. *(Opcional)* El volcado completo de 2 MiB de la memoria flash de la tarjeta como `ATY,bin_image` bajo la ruta PciRoot de la GPU en `DeviceProperties`.
   Sin él, el controlador lee el IP discovery de la VRAM y la VBIOS de la ROM de expansión PCI (`Discovery,Source` en
   ioreg indica cuál).
5. **Relaja SIP y AMFI** para que macOS cargue el bundle de espacio de usuario del controlador. El kext y el bundle tienen firma ad hoc, no
   de Apple, y el bundle está en `/Library/GPUBundles` (el único lugar desde el que Metal carga un controlador de terceros), así que
   hacen falta dos concesiones, las mismas que necesita cualquier controlador comparable (incluido el controlador NVIDIA de nullmoth):
   - **Protecciones del sistema de archivos desactivadas** en `csr-active-config` (bit `0x2`). Un binario de plataforma de Apple como WindowServer
     no mapea una biblioteca que no sea de Apple mientras están activadas, y esto es lo que hace que `amfi_get_out_of_my_way` tenga efecto
     en absoluto; no se puede sortear desde el kext (probado exhaustivamente en Tahoe 26.6.2). Un Hackintosh ya funciona con
     la firma de kexts desactivada (bit `0x1`), así que `csr-active-config = 03000000` es el mínimo habitual (el controlador de nullmoth usa el
     más permisivo `0A430000`).
   - **AMFI relajado** para que se acepten las firmas ad hoc, con una de estas opciones:
     - `amfi_get_out_of_my_way=0x1` en `boot-args` (lo más sencillo, lo que usa el sistema de pruebas principal), o
     - [`AMFIPass.kext`](https://github.com/dortania/OpenCore-Legacy-Patcher/blob/main/payloads/Kexts/Acidanthera/AMFIPass-v1.4.1-RELEASE.zip)
       en `Kernel → Add` después de Lilu: deja activada la validación de bibliotecas de AMFI para el resto del sistema. En un macOS
       más reciente de lo que conoce la compilación del kext (Tahoe lo necesita con la v1.4.1), añade `-amfipassbeta` a `boot-args`.
6. Instala el controlador de espacio de usuario (Metal, OpenGL, Vulkan) desde `AMDRadeonRDNA4-<version>.pkg` de la
   **misma versión** que el kext, con **Kernel extension** desmarcado en **Personalizar**, y luego reinicia. Lo que
   instala: [Metal, OpenGL y Vulkan](#metal-opengl-y-vulkan).

Guarda una copia de tu EFI que sepas que funciona en una memoria USB mientras pruebas. `rdna4-off=1` desactiva el plugin y `-liluoff` todos los
plugins de Lilu; macOS usa entonces su framebuffer estándar.

### Ajustes de OpenCore

**Instala macOS primero**, con el kext desactivado o con `rdna4-off=1`. El instalador de macOS y Recovery no tienen el controlador
Metal del paquete. Después activa el kext e instala el paquete.

| Ajuste | Valor | Por qué |
|---|---|---|
| Lilu | 1.7.1 o posterior, en `Kernel → Add` antes de este kext | Las versiones anteriores de Lilu se desactivan solas en macOS 26 |
| Otros kexts de GPU | WhateverGreen, NootRX y copias antiguas de este controlador desactivados, con sus argumentos de arranque eliminados | Solo un controlador puede reclamar la tarjeta |
| `Misc → Security → SecureBootModel` | `Disabled` | Apple Secure Boot rechaza los kexts que Apple no firmó |
| `csr-active-config` | `03000000` o más permisivo | El bit `0x2` permite a WindowServer cargar el controlador Metal |
| `boot-args` | `amfi_get_out_of_my_way=0x1` (o AMFIPass), sin opciones `rdna4-*` antiguas | Los valores predeterminados no necesitan opciones del controlador |
| `NVRAM → Delete → 7C436110-AB2A-4BBB-A880-FE41995C9F82` | incluir `boot-args` y `csr-active-config` | Si no, OpenCore conserva el valor guardado y registra `ignored, exists` |
| BIOS | Above 4G Decoding activado, CSM desactivado | Las aperturas de la tarjeta lo necesitan |
| Resizable BAR | Activado o desactivado en la BIOS. Si está activado, `Booter → Quirks → ResizeAppleGpuBars` = `-1` (los 16 GiB completos) en macOS 26.5, 26.6 y 26.7.3, `10` (1 GiB) en los demás; `0` da 256 MiB | El controlador PCI de Apple limita un BAR a 1 GiB; el kext quita ese límite en macOS 26.5, 26.6 y 26.7.3 (`rdna4-rebar=0` lo deja). En otras versiones, `-1` con Resizable BAR activado deja sin escritorio. Con el BAR completo, los búferes de subida residen en VRAM. 256 MiB, 1 GiB y 16 GiB están probados |
| USB | Un mapa de puertos (en Tahoe, USBToolBox 1.2.0 o posterior) | Sin él, el teclado y el ratón pueden no funcionar en absoluto |
| Reposo del sistema | Si USB no reactiva el equipo: USBWakeFixup y un `SSDT-USBW` para el GPE de tu placa | Algunas placas reactivan USB a través de un GPE que nada reclama (GPE 8 en el sistema de pruebas principal) |

`tools/package/efi.sh` (también en `Contents/Resources` del bundle del controlador) es lo que ejecuta el instalador.
Encuentra y monta la partición EFI desde la que arrancó OpenCore, le aplica las partes de esta tabla relativas al
kext, los argumentos de arranque, `NVRAM → Delete` y `ResizeAppleGpuBars`, y guarda una copia de seguridad; `--efi
/Volumes/EFI` indica en su lugar una ya montada. Informa del estado de SIP y Secure Boot sin cambiarlos. Conserva de
todos modos tu copia en USB y pruébalo primero con `--dry-run`:

```bash
sudo sh tools/package/efi.sh install --kext AMDRadeonRDNA4.kext --dry-run
```

Comprobar una configuración sin cambiarla:

```bash
sudo sh tools/package/efi.sh check
```

Volver al `config.plist` y al kext de antes de la última instalación:

```bash
sudo sh tools/package/efi.sh remove
```

### Actualizar desde 0.3.3

La 0.4.0 no necesita argumentos de arranque: lo que pedía la 0.3 está integrado, y su escritorio es ahora el acelerador propio del controlador
(`rdna4-accel=4`), no la GPU paravirtual de Apple. **Elimina los argumentos de arranque del controlador de la 0.3** de `boot-args` en `config.plist`
(`NVRAM → Add → 7C436110-AB2A-4BBB-A880-FE41995C9F82`), y mantén `boot-args` en la lista de `NVRAM → Delete` para ese GUID (o
restablece la NVRAM) para que se use el nuevo valor. En particular:

- `rdna4-pvgpu=1`: si se deja, pone en marcha la GPU paravirtual de Apple junto al escritorio nativo.
- `rdna4-compute=7`, `rdna4-gfx=2`, `rdna4-vm=1`, `rdna4-vmshared=…`, `rdna4-pvgpu-disp=…`, `rdna4-pvgpu-delay=…`, `rdna4-pvfast=1`,
  `rdna4-pvgl=…`, `rdna4-accel=4`, `rdna4-nativews=…`, `rdna4-dmubload=1`, `rdna4-dcninit=1`, `rdna4-head2dp=1`,
  `rdna4-syssleep=1`: ahora son los valores predeterminados.

Conserva solo un argumento de arranque que cambie un valor predeterminado a propósito ([Argumentos de arranque](#argumentos-de-arranque)), y los que no son del
controlador (`amfi_get_out_of_my_way=0x1`, los de Lilu). Después instala el kext y el paquete de la misma versión (el paso 6 de arriba
sustituye a los scripts de instalación por componente de la 0.3) y reinicia.

La 0.4.0 también trae el bundle de Metal en `/Library/GPUBundles`, que la 0.3.3 no tenía, así que **SIP y AMFI deben relajarse
como en el paso 5 de arriba** aunque la 0.3.3 funcionara sin ello. Sin esto, el arranque llega al espacio de usuario y luego entra en un bucle con
`disallowing unsupported code signature page shift` y `unable to create a validated cs_blob object`: es WindowServer
rechazando el bundle, no el controlador fallando.

### Metal, OpenGL y Vulkan

`AMDRadeonRDNA4-<version>.pkg` (paso 6 de arriba) viene con cada versión publicada; para compilarlo: `make PVGPU=1 all metal-helper mesa
package` (el traductor de shaders compila LLVM para x86_64 en `Build/llvm` la primera vez, lo que tarda un rato). En el panel
**Personalizar** del instalador se pueden omitir los registros de arranque y Vulkan. Instala:

| Opción | Qué |
|--------|------|
| Kernel extension (el kext) | el kext y sus ajustes en la partición EFI; desmárcalo para hacer la EFI a mano |
| Controlador Metal (obligatorio) | el bundle del controlador descrito abajo; los LaunchDaemons `org.rdna4.air2amdgpu` (el traductor de shaders para WindowServer, registro `/var/log/rdna4-air2amdgpu.log`) y `org.rdna4.iop` (configura CoreDisplay en cada arranque, registro `/var/log/rdna4-iop.log`); `/usr/local/bin/rdna4-run` |
| Registros de arranque | el LaunchDaemon `org.rdna4.logd`: el registro del kernel de cada arranque en `/var/log/rdna4` |
| Vulkan (RADV) | el manifiesto de RADV en `/usr/local/share/vulkan/icd.d`, donde busca el cargador Vulkan de Khronos |

Sustituye lo que instalaban los scripts por componente de la 0.3. Para eliminarlo:
`sudo sh /Library/GPUBundles/AMDRadeonRDNA4MTLDriver.bundle/Contents/Resources/uninstall.sh` (antes desactiva el kext en la EFI).

El controlador de espacio de usuario es un solo bundle, `AMDRadeonRDNA4MTLDriver.bundle`, instalado en `/Library/GPUBundles`, el único lugar
desde el que Metal carga un controlador de terceros:

| En `Contents/` | Qué |
|----------------|------|
| `MacOS/AMDRadeonRDNA4MTLDriver` | el controlador Metal; el kext se lo indica a Metal (`MetalPluginName`) |
| `Frameworks/AMDRadeonRDNA4.framework` | `librdna4`, el cliente del entorno de ejecución del kext, con sus cabeceras y la ABI del kext para la que se compiló |
| `Frameworks/libvulkan_radeon.dylib` | RADV; `Resources/radeon_icd.json` es su manifiesto para el cargador Vulkan de Khronos |
| `Helpers/` | el traductor de shaders `air2amdgpu`, `rdna4-run`, `rdna4-iop`, `rdna4-logd`, `rdna4-fan-apply` |
| `PlugIns/RDNA4VideoDecoders.bundle` | los decodificadores de video que carga VideoToolbox |

Todo se queda dentro del bundle: el sandbox de WindowServer no le permite mapear bibliotecas de `/Library/Frameworks`. Metal
carga un bundle de `/Library/GPUBundles` solo con la protección del sistema de archivos de SIP desactivada (bit 1 de `csr-active-config`). El kext
y el bundle deben ser de la misma versión (la 0.4.0 renombró el bundle, que antes era `AMDRadeonRDNA4Metal.bundle`).

Para desarrollo, `sudo src/gpubundle/install.sh <bundle>` sustituye solo el bundle del controlador por uno de una compilación.

No hacen falta argumentos de arranque: los valores predeterminados del controlador (`src/kext/common/trial.cpp`) son el escritorio acelerado, con WindowServer y Metal sobre el
acelerador propio del controlador. Para usar en su lugar la GPU paravirtual de Apple en la tarjeta (el escritorio antes de la 0.4.0), define `rdna4-accel=0 rdna4-pvgpu=1`.

## Argumentos de arranque

Todos sin guion inicial (`name=1`). Las funciones anteriores están activadas de forma predeterminada; estos argumentos las desactivan o las modifican (`=0` desactiva cualquier
opción predeterminada).

| Argumento de arranque | Efecto |
|----------|--------|
| `rdna4-off=1` | El plugin no engancha nada ni inicia nada, ni siquiera su registro; macOS usa su framebuffer estándar. |
| `rdna4-modeset=0` | Solo el modo de arranque; sin cambio de modo. |
| `rdna4-head2=0` | Ninguna pantalla además de la pantalla de arranque. |
| `rdna4-heads=<n>` | Cuántas pantallas además de la pantalla de arranque (1-3; por defecto una por conector). |
| `rdna4-head2dp=0` | Ninguna pantalla DisplayPort además de la pantalla de arranque (una conectada después del arranque no obtiene una pantalla acelerada). |
| `rdna4-hotplug=0` | Sin conexión en caliente de la segunda pantalla (`1`: solo registrar su pin). |
| `rdna4-syssleep=0` | macOS rechaza el reposo del sistema (como con cualquier tarjeta no compatible). |
| `rdna4-vrr=0` | Sin frecuencia de actualización variable (FreeSync) y, con ella, sin HDR (macOS necesita el rango de temporización que aporta). |
| `rdna4-hdr=0` | Sin modos HDR. |
| `rdna4-audio=0` | Sin audio por DisplayPort (la función de audio de la tarjeta se deja a macOS). |
| `rdna4-gfxoff=0` | El bloque gráfico no se apaga en reposo (GFXOFF, unos 3 W menos mientras la imagen está quieta). |
| `rdna4-hdcp=0` | Sin HDCP: el enlace con los monitores DisplayPort no se cifra. |
| `rdna4-nosleep=1` | El reposo de la pantalla no hace nada (la pantalla sigue encendida). |
| `rdna4-rot180=1` | Leer la imagen de la pantalla de arranque girada 180 grados (HUBP `DCSURF_SURFACE_CONFIG.ROTATION_ANGLE`) y reflejar con ella el cursor por hardware, para un panel montado al revés (desactivado de forma predeterminada; `sysctl debug.rdna4_rot180=0/1` lo cambia en vivo). |
| `rdna4-noedid=1` | Sin lectura del EDID (para un monitor que se comporta mal por DDC). |
| `rdna4-boot4k=0` | Una pantalla de arranque HDMI detrás de un adaptador DP++ pasivo se queda en lo que encendió el firmware. |
| `rdna4-accelbare=<0,1>` | Si a WindowServer se le muestran los framebuffers del controlador sin monitor (`0`, el valor predeterminado antes de Tahoe: aparece un monitor conectado más tarde) o no (`1`, el valor predeterminado en Tahoe). |
| `rdna4-hpdmask=<bits>` | Pines de conexión en caliente que se toman como bajos (bit 0 HPD1), también `sysctl debug.rdna4_hpdmask`: un monitor desconectado y conectado sin tocar su cable, para probar la conexión en caliente. |
| `rdna4-dpdual-khz=<kHz>` | El reloj TMDS que se supone que transporta un adaptador DP++ pasivo. |
| `rdna4-accel=0` | WindowServer no usa el acelerador propio del controlador (por defecto 4; después de un arranque en el que no sobrevivió, el siguiente arranque lo omite). |
| `rdna4-earlypresent=0` | Los commits de WindowServer esperan a que sus dibujados estén en el anillo, como antes (por defecto: esperan sus presentaciones, para que pueda dibujar mientras tanto el fotograma de la siguiente pantalla). |
| `rdna4-headvbl=0` o `=1` | Interrupciones VBL de los borrados verticales de las pantallas en el acelerador propio del controlador, desactivadas o activadas (el tiempo de VBL de IOFramebuffer, por el que avanzan los display links, sigue entonces a la pantalla). Activadas por defecto antes de Tahoe, desactivadas en Tahoe. |
| `rdna4-accelgl=0` | OpenGL en software sobre el acelerador propio del controlador (por defecto 1: el renderizador GL sobre Metal de Apple en el dispositivo Metal del controlador; `sysctl debug.rdna4_accelgl` lo cambia para las aplicaciones iniciadas después). |
| `rdna4-webkitgpu=0` | Dejar el proceso de GPU aislado de Safari a la política del sistema (activado por defecto: se le permite cargar el bundle del controlador, para que WebGL funcione en la tarjeta). |
| `rdna4-mes=0` | El trabajo gráfico de todas las aplicaciones en el único anillo gráfico, no en colas MES propias (por defecto 6; `rdna4-mesdepth=<n>`: cuántos búferes de comandos de WindowServer contiene su cola, por defecto 1, 0 = sin límite; `rdna4-n48ndepth=<n>`: cuántos envíos de una aplicación Vulkan (RADV) contiene a la vez el anillo gráfico, por defecto 1, 0 = sin límite). |
| `rdna4-appheld=0` | Los fotogramas de las ventanas de las aplicaciones (drawables de CAMetalLayer) se dibujan en memoria del host, no en VRAM (WindowServer los lee entonces por el bus); `rdna4-nativeheld=0` tiene el mismo efecto. El kext informa de ambos al controlador Metal, de modo que las aplicaciones en sandbox, que no pueden leer los argumentos de arranque, también los siguen. |
| `rdna4-vcn=0`, `rdna4-gva=0` | Sin video por hardware (el motor de video y el decodificador JPEG para Vulkan Video, activados por defecto); el video propio de macOS (VideoToolbox) en software (por defecto: en la tarjeta). |
| `rdna4-presentasync=1` | Las copias y el escalado de las presentaciones en el segundo motor DMA de la tarjeta y una cola de cómputo, fuera del anillo gráfico (`sysctl debug.rdna4_presentasync` lo cambia en vivo). |
| `rdna4-gfxcap=<MHz>` | El reloj gráfico máximo (`0`: el propio de la tarjeta; también un ajuste persistente, ver *Energía*). |
| `rdna4-compute=<0-7>` | La etapa de puesta en marcha del cómputo (por defecto 7, con el entorno de ejecución; 3: solo el firmware de gestión de energía y los relojes de pantalla; `0` desactivado). |
| `rdna4-gfx=0`, `rdna4-vm=0` | Sin anillo gráfico; sin espacio de direcciones por cliente (ambos necesarios para Metal). |
| `rdna4-pvgpu=1` | La GPU paravirtual en la tarjeta (compilaciones `make PVGPU=1`): Metal, OpenGL, Vulkan mediante MoltenVK (con `rdna4-accel=0`). |
| `rdna4-pvgpu-disp=<0-7>` | Qué pantallas son de la GPU paravirtual (por defecto 7: todas; WindowServer compone en la tarjeta). |
| `rdna4-pvgpu-delay=<s>` | Publicar la GPU paravirtual tantos segundos después de que arranque el plugin (por defecto 5). |
| `rdna4-pvcursor=0` | Sin cursor por hardware (WindowServer dibuja el puntero en cada fotograma). |
| `rdna4-pvgl=1` | OpenGL en el dispositivo de la GPU paravirtual (desactivado por defecto: en el escritorio nativo OpenGL funciona sobre el acelerador propio del controlador, `rdna4-accelgl`). |
| `rdna4-pvmac2=1` | El dispositivo paravirtual informa la familia de GPU Mac 2: WebGL en Safari (el de Chrome aún no funciona). |
| `rdna4-pvscaled=0` | Sin modos escalados mayores que el monitor. |
| `rdna4-pvfast=0` | Cada tamaño a la frecuencia más cercana a 60 Hz, no a la más rápida. |
| `rdna4-linkup=1` | El enlace DisplayPort de la pantalla de arranque se entrena hasta el mayor del monitor (HBR3) cuando un modo lo necesita, para 2560x1440 a 200 y 240 Hz; `2`: también, al arrancar, un enlace que el firmware dejó degradado (desactivado por defecto). |
| `rdna4-qhd2=<1-3>` | Un segundo monitor DisplayPort de 2560x1440 por encima de 60 Hz: 1 hasta 144 Hz, 2 hasta 165 Hz, 3 hasta lo que admite su enlace (desactivado por defecto). |
| `rdna4-dmubload=0`, `rdna4-dcninit=0`, `rdna4-coldboot=1` | El firmware de pantalla del firmware, no el propio del kext; el motor de pantalla tal como lo dejó el firmware, no iniciado desde cero; un arranque en frío real desde una tarjeta reiniciada. |
| `rdna4-dispclk=<MHz>`, `rdna4-dcfclk=<MHz>`, `rdna4-uclk=<MHz>`, `rdna4-fclk=<MHz>` | Los mínimos de reloj que se piden al firmware de gestión de energía (`rdna4-dispclk=0`: relojes sin tocar, sin 4K). |
| `rdna4-vmshared=<0-2>`, `rdna4-hang=0` | Dónde se ejecutan los trabajos de cómputo (2, el predeterminado: espacios de direcciones de un grupo, uno por aplicación; 1: dos colas de kernel compartidas y ocho espacios de direcciones); recuperación de un trabajo colgado desactivada. |
| `rdna4-trap=0` | Sin manejador de trampas para shaders: un shader que lee o escribe memoria que no tiene, o que nunca termina, detiene el anillo gráfico hasta reiniciar. |
| `rdna4-client-policy=root` | El cliente del entorno de ejecución de cómputo solo para root. Por defecto también para el usuario con sesión iniciada y para WindowServer (las aplicaciones del dispositivo Metal nativo): solo en un espacio de direcciones de GPU propio (`rdna4-vm=1`) y sin las llamadas de pantalla, sensores y energía. |
| `rdna4-nativews=0`, `rdna4-nativeheld=0` | Con la GPU paravirtual: el plug-in de Metal de Apple para WindowServer (por defecto 3: el propio del controlador); los destinos de WindowServer no se mantienen en VRAM. |
| `rdna4-cursor=1` | Un cursor por hardware sin la GPU paravirtual (a través del controlador de framebuffer de Apple). |
| `rdna4-trace=1` | Registrar cada petición que el controlador de framebuffer de Apple hace al nuestro. |
| `rdna4-gputimeline=1` | Registrar cuándo se ejecutó cada envío gráfico y de Vulkan (también `sysctl debug.rdna4_gputimeline`; `tools/rig/gpu-timeline.py` lo lee). |
| `rdna4-pcidiag=1` | Registrar el estado PCI de la tarjeta en torno a la conexión del controlador. |
| `-rdna4dbg` | El registro de depuración de Lilu para el plugin (compilaciones DEBUG de Lilu). |

Los diagnósticos y experimentos (`rdna4-modedump`, `rdna4-dmubping`, `rdna4-dmubhist`, `rdna4-dmubver`, `rdna4-smuping`,
`rdna4-ihdump`, `rdna4-ih`, `rdna4-pspdump`, `rdna4-dptrain`, `rdna4-wakediff`, `rdna4-clocks`, `rdna4-coldprobe`,
`rdna4-lutbypass`, `rdna4-8bpc`, `rdna4-keepbpc`, `rdna4-pm`, `rdna4-sleeptest`, `rdna4-gfx*`, `rdna4-vm-*`, `rdna4-cursor*`,
`rdna4-pvgpu-class`, `rdna4-pvgpu-match`, `rdna4-accelcensus`, `rdna4-dscboot`, `rdna4-flip`, `rdna4-vbl`,
`rdna4-faultpage`, `rdna4-sleepkeep`, `rdna4-sleepabort`, `rdna4-steptrace`, `rdna4-ndrvdelay`, `rdna4-kextpoll`, `rdna4-jpegprobe`,
`rdna4-vpanub`, `rdna4-vrambench`, `rdna4-vrrprobe`, `rdna4-nativeapps`, ...) se describen donde se usan en `src/` y
en `docs/` ([docs/index.md](../index.md)).

## Cómo funciona

En una tarjeta sin controlador de macOS, macOS maneja el framebuffer del firmware con el `IONDRVFramebuffer` genérico de Apple y
su NDRV de arranque, que conoce un solo modo y nada del monitor. Cada petición que ese controlador hace a su NDRV pasa
por `IONDRVFramebuffer::doDriverIO`.

1. **Enganche** (`src/kext/common/plugin.cpp`): Lilu redirige `doDriverIO`; a los framebuffers de una tarjeta Navi 48 les responde el kext,
   a todo lo demás el código de Apple. (Un kext `IOFramebuffer` independiente no puede cargarse: su framework está en la colección
   de kernel del sistema, OpenCore inyecta en la de arranque, y Tahoe cierra `/Library/Extensions` a los kexts con firma
   ad hoc.)
2. **Dispositivo** (`src/kext/display/device.cpp`): los registros del BAR5, la VBIOS, el IP discovery, la canalización que encendió el firmware, los EDID
   de los monitores, la tabla de modos.
3. **Respuestas** (`src/kext/display/ndrv.cpp`): los modos, las temporizaciones, el estado de conexión, el EDID y la energía de la pantalla se responden desde el estado
   del kext; el código de Apple conserva la parte de IOFramebuffer (caché de modos, consola, gestión de energía).
4. **Pantallas**: los cambios de modo, las canalizaciones adicionales, el entrenamiento de enlace y el reposo van al motor de pantalla, sobre todo mediante los
   comandos del microcontrolador de pantalla (DMUB), tal como los hace `amdgpu` (`src/kext/display/modeset.cpp`, `src/kext/display/pipe2/pipe2.cpp`,
   `src/kext/io/dp/dptrain.cpp`).
5. **Cómputo** (`src/kext/compute/compute.cpp`, `src/kext/compute/runtime.cpp`): el PSP carga el firmware, y luego se ponen en marcha el SMU, los motores gráficos y
   de cómputo, los motores de copia y las tablas de páginas de la GPU.
6. **Metal** (`make PVGPU=1`): de forma predeterminada el kext publica su propio acelerador (`src/kext/accel/rdna4accel.cpp`,
   `src/kext/accel/ioaccel_thunks.S`) e indica a Metal su bundle de controlador Metal, y WindowServer y las aplicaciones se ejecutan sobre él, con el
   flujo de comandos enviado a través del entorno de ejecución del kext (`src/kext/compute/n48nkext.cpp`) y los shaders traducidos desde AIR por
   `air2amdgpu`. Con `rdna4-accel=0 rdna4-pvgpu=1` el kext hace en cambio de anfitrión del `AppleParavirtGPU` de Apple
   (`src/kext/pvgpu/pvgpu.cpp`), ejecutando su flujo de comandos en la tarjeta. En ambos casos, el motor de pantalla de la tarjeta envía la imagen a las
   pantallas (`src/kext/pvgpu/pvscanout.hpp`).

Lo que encontró cada capa se publica en el registro (`AtomBIOS,*`, `Discovery,*`, `Pipe,*`, `Modes,Count`,
`VRAM,TotalMB`, ...), visible con `ioreg`.

## Entorno de ejecución de cómputo

Con `rdna4-compute=7` el kext publica `RDNA4ComputeService`, y los programas ejecutados como root pueden ejecutar kernels gfx1201 tal como
los compila clang (`clang -target amdgcn-amd-amdhsa -mcpu=gfx1201`, y después `ld.lld -shared`):

```sh
sudo rdna4-run info                   # stage, heap, the client's address space
sudo rdna4-run selftest               # kernels with LDS and barriers, every result checked
sudo rdna4-run bench                  # transfers, VRAM bandwidth, SGEMM and WMMA against the CPU
sudo rdna4-run sensors                # temperature, power, clocks
sudo rdna4-run load k.hsaco my_kernel # load a code object, describe a kernel
```

Desde C, `src/gpubundle/include/librdna4.h`:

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

Los kernels reciben sus kernargs, hasta 64 KiB de LDS por grupo de trabajo y hasta 16 KiB de memoria scratch por carril; los que
piden punteros de despacho o de cola se rechazan al cargarlos, con el motivo en el registro del kernel.

## Compilación

Clona con los submódulos (`git clone --recursive`, o `git submodule update --init`; están en `lib/`).

```sh
tools/build/fetch-linux.sh      # once: the parts of Linux the kext builds from (lib/linux, sparse)
tools/build/fetch-firmware.sh   # once: AMD's firmware for the compute bring-up (both chips' sets), into lib/linux-firmware/amdgpu/
make                            # the kext and the programs (x86_64, macOS 11 and later)
make PVGPU=1                    # the Metal path: the driver's own Metal driver by default (OpenGL, Vulkan via MoltenVK), paravirtual with rdna4-pvgpu=1
make PVGPU=1 metal-helper       # the shader translator for it
make mesa && make vkcube        # RADV and Khronos's vkcube
make metal-driver               # AMDRadeonRDNA4MTLDriver.bundle: the Metal driver with librdna4, RADV and the helpers
make package                    # AMDRadeonRDNA4-<version>.pkg y .dmg: el kext, el bundle y sus daemons en un solo instalador
make package GADGET=0           # the same without the menu bar app, which needs Xcode
make CONFIG=DEBUG               # unoptimised, with DEBUG defined
make test                       # host-side tests: parsers, EDID fixtures, the display engines' plans against Linux's
make clean                      # what make built (make distclean: all of Build/)
tools/build/amdxc64.sh          # optional: Proton's amdxc64.dll from lib/wine (sparse), for FSR 4 in D3D12 games under Wine
```

Los resultados van a `Build/AMDRadeonRDNA4-<version>-<RELEASE|DEBUG>/` (el kext, el bundle del controlador y `bin/` con los programas);
`make product-dir` muestra ese directorio. El `Makefile` funciona con el GNU make 3.81 que incluye macOS y con BSD make;
`AMDRadeonRDNA4.xcodeproj` es una interfaz para él.

Sin Xcode, sus Command Line Tools bastan para `make metal-driver` y `make package GADGET=0`: el compilador que macOS tiene para
las apps crea entonces las bibliotecas Metal del bundle (`tools/metal/metalc.m`). Las bibliotecas creadas así necesitan el macOS
en el que se crearon, o uno posterior: compila con Xcode lo que vayan a instalar otros.

En **Linux / WSL**, con una cadena de herramientas [osxcross](https://github.com/tpoechtrager/osxcross) creada a partir de un SDK de macOS
(hace falta el ld64 de Apple para los bundles de kext): `tools/build/build-osxcross.sh`. `make test` solo necesita clang.

## Pruebas en una máquina virtual

Las compilaciones con `VMTEST=1` también toman como propio el `vmware-svga` de QEMU (sin trabajo de registros, un EDID de prueba, los cambios de modo redimensionan la
pantalla de la VM), para un invitado de [OSX-KVM](https://github.com/kholia/OSX-KVM):

```sh
tools/build/build-osxcross.sh VMTEST=1
tools/vm/vm-opencore.sh --kext "$(make -s product-dir VMTEST=1)"/AMDRadeonRDNA4.kext --lilu ~/kexts/Lilu.kext
```

`emu/` contiene un modelo de QEMU de la RX 9070 XT (su identidad PCI, sus BAR, el estado de registros que deja el GOP, motores activos
para lo que sondea el kext, un controlador GOP en su ROM opcional), de modo que la compilación para la tarjeta real ejecuta sus propias rutas de código en
la VM: `tools/vm/emu-build.sh`, y después `tools/vm/emu-boot.sh`. El dispositivo de QEMU es GPL-2.0-or-later y el controlador GOP
BSD-2-Clause-Patent; el resto del repositorio es BSD-3-Clause.

## Documentación

Qué es cada directorio y archivo fuente: [docs/index.md](../index.md). Las notas de diseño y las mediciones de la
GPU paravirtual están en `docs/m0-pvgpu.md` y `docs/m1-stream.md`, las del controlador Metal nativo en
`docs/native-metal-spike.md`.

## Rendimiento

Medido el 2026-12-27 con la 0.6.0 en una RX 9070 XT con Resizable BAR activado, un Ryzen 7 9700X y macOS Tahoe 26.6.2. Cada
cifra es la mediana de tres ejecuciones.

**Un Mac con Apple M5 es la referencia en las pruebas del proyecto** (GPU de 8 núcleos, 16 GB, macOS 26.5.2): las pruebas de Metal
de `test/` también se ejecutan en él, y los resultados de la tarjeta se comparan con los del controlador de Apple. Las tablas dan
su velocidad como comparación. Una es una tarjeta gráfica de escritorio y la otra una GPU integrada en el procesador, así que
comparan las dos máquinas, no los dos controladores.

| Prueba | RX 9070 XT | Apple M5 |
|---|---|---|
| Multiplicaciones con suma en FP32 | 40 TFLOPS | 3.0 TFLOPS |
| Un kernel que lee y escribe búferes de 4 MiB | 3230 GB/s | 299 GB/s |
| Un kernel que lee y escribe búferes de 256 MiB | 575 GB/s | 130 GB/s |
| Copia de búferes de 4 MiB | 2220 GB/s | 300 GB/s |
| Copia de búferes de 256 MiB | 574 GB/s | 133 GB/s |
| 1000 llamadas de dibujo | 1.11 ms | 0.25 ms |
| 10000 llamadas de dibujo | 11.2 ms | 0.77 ms |
| Construcción de la estructura de aceleración de 131072 triángulos | 23 ms | 3.9 ms |
| Rayos contra colinas de 131072 triángulos, desde una cámara | 6700 millones/s | 3950 millones/s |
| Rayos contra colinas de 131072 triángulos, en direcciones aleatorias | 2080 millones/s | 2650 millones/s |
| Rayos contra 131072 triángulos dispersos, desde una cámara | 878 millones/s | 1570 millones/s |
| Rayos contra 131072 triángulos dispersos, en direcciones aleatorias | 514 millones/s | 340 millones/s |
| Rayos contra 2000 copias de una malla, desde una cámara | 1530 millones/s | 1960 millones/s |
| Rayos contra 2000 copias de una malla, en direcciones aleatorias | 721 millones/s | 1040 millones/s |

Las tasas de transferencia cuentan los bytes leídos y los escritos. El M5 va por delante en las llamadas de dibujo, en la
construcción de estructuras de aceleración y en cuatro de las seis pruebas de rayos.

| Juegos en la tarjeta | Resultado |
|---|---|
| vkQuake (MoltenVK), `timedemo demo1`, 1920x1080 | 139.5 fps |
| vkQuake2, `timedemo` `demo1.dm2`, 5120x2880 | 247 fps |
| OpenMW RTX, path tracing en Vulkan, 1920x1080, calculado a 1280x720 | 118.0 fps |

| MLX: Producto de matrices | RX 9070 XT | Apple M5 |
|---|---|---|
| 1024x1024, FP32 | 14.1 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP32 | 25.4 TFLOPS | 2.8 TFLOPS |
| 4096x4096, FP32 | 28.0 TFLOPS | 2.8 TFLOPS |
| 1024x1024, FP16 | 29.7 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP16 | 84.9 TFLOPS | 2.9 TFLOPS |
| 4096x4096, FP16 | 124.1 TFLOPS | 3.1 TFLOPS |

La tarjeta ejecutó MLX 0.34.0. El M5 ejecutó MLX 0.32.1 tal como lo compila Homebrew, sin los kernels para los aceleradores
neuronales del M5; no se ha medido una compilación que los tenga. Cuando una o ambas matrices están transpuestas, FP32 va de 14 a
31 TFLOPS en la tarjeta.

Los programas son `test/metal-bench.m`, `test/ray-bench.m` y `test/mlx-matmul.cpp`.

## Problemas conocidos

### Monitores y modos

- En Tahoe, una pantalla que no estaba conectada en el arranque no se enciende al conectarla más tarde: reinicia con ella
  conectada. (`rdna4-accelbare=0` muestra a WindowServer los puertos sin usar, como antes de Tahoe, donde esto funciona; no probado en
  Tahoe.)
- Los modos DisplayPort rápidos sin DSC solo se calculan para una pantalla de arranque en el primer conector DisplayPort de la
  tarjeta, hasta 3840x2160. En otros conectores, y con modos más anchos, la pantalla se queda en un modo más lento si la tabla del
  kext no tiene ese tiempo. Un issue con el nombre del monitor y las líneas `modes:` del registro basta para que se añada.
- Display Stream Compression (DSC, para modos como 3840x2160 a 120, 144 y 240 Hz) solo funciona en la pantalla de arranque DisplayPort,
  en el primer conector DisplayPort de la tarjeta, con la consola de OpenCore al tamaño del propio modo. Basta una consola más pequeña cuando la pantalla es la única conectada. El 4K a 240 Hz puede
  faltar junto a una segunda pantalla. DSC no funciona en una segunda pantalla.
- Los modos mayores que la consola de OpenCore funcionan en una pantalla de arranque DisplayPort solo cuando es la única pantalla conectada.
  Una pantalla de arranque HDMI se queda en el tamaño de la consola, salvo un monitor 4K detrás de un adaptador DP++ pasivo. Poner
  `Resolution` de OpenCore en `Max` evita ambas cosas.
- Sin DisplayPort MST (monitores en cadena, hubs y docks MST).
- Sin HDMI 2.1 (FRL): HDMI llega como máximo a 600 MHz, 3840x2160 a 60 Hz.
- HDR solo funciona en una pantalla de arranque DisplayPort cuyo EDID admite HDR10, y los datos de masterización se dejan al monitor.
- Sin audio por HDMI.

### Gráficos, cómputo y video

- Ejecutar comandos codificados por un shader hace que la CPU espere a la tarjeta, una vez por ejecución. Un dibujo
  teselado también, mientras la tarjeta aún escribe sus factores.
- En el modo paravirtual (`rdna4-accel=0 rdna4-pvgpu=1`) no hay trazado de rayos, heaps de Metal, búferes de argumentos ni búferes
  de comandos indirectos, y hay como máximo 16 texturas por etapa, por lo que el WebGL de Chrome no funciona. El controlador
  nativo (el predeterminado) tiene todo esto.
- OpenGL en la tarjeta necesita el renderizador de Tahoe 26.6.2; en otras versiones de Tahoe, OpenGL funciona en software.
- Un fotograma que ya se está ejecutando no se puede interrumpir: la tarjeta solo pasa del trabajo gráfico de una aplicación al de otra entre
  una tarea y la siguiente, así que un juego pesado puede hacer que el escritorio vaya a tirones. Un dibujado que nunca termina
  ocupa la tarjeta unos dos segundos; después se finaliza y se avisa a su aplicación.
- Las ventanas de Chromium y Electron muestran a veces bloques de 64 píxeles de una imagen anterior (issue #114).
- El video en los navegadores puede perder fotogramas, visto con una sola pantalla (issue #112); `rdna4-headvbl=1` ayudó a quien lo informó.
- Un flujo VP9 o AV1 que cambia de tamaño entre fotogramas clave (escalado de referencias) no se decodifica, ni tampoco la superresolución
  de AV1. Un cambio de tamaño en un fotograma clave sí se sigue.
- HDCP: el contenido protegido (compras y alquileres de la app Apple TV, streams con DRM en Safari) no se reproduce. El enlace con
  un monitor DisplayPort se cifra con HDCP 2.2 o 1.4 si el monitor lo admite (`rdna4-hdcp=0` lo desactiva;
  [docs/hdcp-plan.md](../hdcp-plan.md)); por HDMI no hay HDCP. De todos modos es poco probable que FairPlay acepte la
  decodificación de video propia del controlador (issue #109).

### Equipos y tarjetas

- La tarjeta tiene que manejar la pantalla principal del firmware. Si la maneja otra GPU (una iGPU de Intel, por ejemplo), el cómputo y el
  Metal del controlador no arrancan.
- El reloj de memoria se queda en su nivel máximo, lo que cuesta energía en reposo, mientras una pantalla distinta de la de
  arranque funciona a 4K, mientras el modo de la pantalla de arranque está por encima de 600 MHz (4K a 144 Hz), y en los modos
  cuyo borrado vertical dura menos de 600 us (la mayoría de las frecuencias altas, y muchos modos de 60 Hz con borrado reducido).
  Se libera mientras las pantallas duermen.
- Las tarjetas Navi 44 (RX 9060 XT, RX 9060) solo se han ejecutado en equipos de usuarios. En uno de ellos WindowServer se detiene mientras
  configura las pantallas (issue #42).
- En una RX 9070 GRE con Sequoia 15.8.3, Weather.app se cierra al abrirse (issue #108).
- Pasada a una VM (Proxmox, VFIO), la tarjeta puede congelar el anfitrión cuando macOS se ha apagado o reiniciado y la VM vuelve a arrancar
  (issue #130).
- En una RX 9070 XT (Tahoe 26.7.5), Metal no arranca con Resizable BAR activado, y una pantalla 4K parpadea con él
  desactivado. Aún no se conoce la causa (issue #201).

## Licencia

AMDRadeonRDNA4 se publica bajo la [BSD 3-Clause License](../../LICENSE), copyright (c) 2026 Sunneva N. Mariu. Una versión publicada incluye
además componentes con sus propias licencias, entre ellos el firmware de AMD: [docs/licenses.md](../licenses.md) los enumera. El dispositivo de
QEMU en `emu/` es GPL-2.0-or-later y su controlador GOP BSD-2-Clause-Patent; ninguno de los dos está en una versión publicada.
