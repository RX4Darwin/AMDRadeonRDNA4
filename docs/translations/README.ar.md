<div align="center">

[English](../../README.md) | [Français](README.fr.md) | [Español](README.es.md) | [Português](README.pt-BR.md) | [Deutsch](README.de.md) | [Dansk](README.da.md) | [Svenska](README.sv.md) | [Íslenska](README.is.md) | [Polski](README.pl.md) | [Türkçe](README.tr.md) | [العربية](README.ar.md) | [فارسی](README.fa.md) | [हिन्दी](README.hi.md) | [Русский](README.ru.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [조선말](README.ko-KP.md)

# AMDRadeonRDNA4

برنامج تشغيل أصلي للعرض والرسوميات لبطاقات RDNA 4 على macOS

البطاقات المدعومة:

Radeon RX 9060 | Radeon RX 9060 XT | Radeon RX 9070 | Radeon RX 9070 XT | Radeon RX 9070 GRE | Radeon AI PRO R9700

[![CI](https://img.shields.io/github/actions/workflow/status/RX4Darwin/AMDRadeonRDNA4/ci.yml?branch=next&label=CI)](https://github.com/RX4Darwin/AMDRadeonRDNA4/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/RX4Darwin/AMDRadeonRDNA4?color=yellow)](../../LICENSE)
[![Arch](https://img.shields.io/badge/arch-x86__64-blue)](#البطاقات-المدعومة)
[![GPU](https://img.shields.io/badge/GPU-AMD%20Radeon%20RDNA4-red?logo=amd&logoColor=white)](#البطاقات-المدعومة)
[![OS](https://img.shields.io/badge/OS-macOS-grey?logo=apple&logoColor=white)](#إصدارات-macos)
[![Issues](https://img.shields.io/github/issues/RX4Darwin/AMDRadeonRDNA4?color=yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/issues)
[![PRs](https://img.shields.io/badge/PRs-welcome-yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/pulls)
[![Release](https://img.shields.io/github/v/release/RX4Darwin/AMDRadeonRDNA4?color=orange)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases/latest)
[![Contributors](https://img.shields.io/github/contributors/RX4Darwin/AMDRadeonRDNA4?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/graphs/contributors)
[![Downloads](https://img.shields.io/github/downloads/RX4Darwin/AMDRadeonRDNA4/total?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases)
[![Stars](https://img.shields.io/github/stars/RX4Darwin/AMDRadeonRDNA4?style=flat)](https://github.com/RX4Darwin/AMDRadeonRDNA4/stargazers)

![حول هذا الـMac: بطاقة AMD Radeon RX 9070 XT 16 GB على macOS Tahoe 26.6.2](../images/about-this-mac.webp)

</div>

> هذه ترجمة. المرجع المعتمد هو ملف [README](../../README.md) الإنجليزي.

برنامج تشغيل لنظام macOS لبطاقات الرسوميات AMD Radeon ذات معمارية **RDNA 4** ‏(Navi 48: RX 9070 XT وRX 9070 وRX 9070 GRE وRadeon AI PRO R9700؛ Navi 44: RX 9060 XT وRX 9060) على أجهزة Hackintosh بمعمارية x86_64. وهو **إضافة Lilu** ‏(Lilu plugin) يحقنها OpenCore، ويُبنى مقابل MacKernelSDK؛ ويمكن بناؤه بالترجمة المتقاطعة (cross-compile) على Apple Silicon وعلى Linux/WSL.

لا يوجد في macOS برنامج تشغيل لمعماريتي RDNA 3 أو RDNA 4: يتوقف دعم Apple لبطاقات AMD عند RDNA 2، ولا يمكن تشغيل برنامج تشغيل RDNA 2 على Navi 48 بانتحال هوية البطاقة (spoofing)، فتدفقات الأوامر فيها تخص معمارية أخرى. يتولى AMDRadeonRDNA4 تشغيل البطاقة بنفسه:

- **الشاشات**: حتى أربع شاشات عبر DisplayPort وHDMI، بأوضاع العرض الخاصة بالشاشة، مع تبديل الأوضاع والتوصيل الساخن (hot-plug) وسكون الشاشة وسكون النظام. يبرمج امتداد النواة (kext) وحدة التحكم في العرض (DCN 4.01) على غرار نواة العرض (display core) في `amdgpu`.
- **دعم Metal وOpenGL وVulkan** لسطح المكتب والتطبيقات: يحمل برنامج التشغيل برنامج تشغيل Metal خاصاً به للبطاقة، على مسرّعه الخاص (accelerator)، فيجري WindowServer التركيب (compositing) على البطاقة، وترسم تطبيقات Metal وOpenGL وVulkan (عبر MoltenVK) عليها — وهذا هو الوضع الافتراضي، دون وحدة GPU افتراضية (البناء بالأمر `make PVGPU=1`). ويبقى برنامج تشغيل GPU شبه الافتراضي (paravirtual) في macOS متاحاً بديلاً (`rdna4-accel=0 rdna4-pvgpu=1`).
- **الحوسبة**: معالج الأوامر في GFX12 وحلقاته (rings) وإدارة الذاكرة وبيئة تشغيل (runtime) للحوسبة لنوى gfx1201 ‏(kernels)، مكتوبة كلها من الصفر.

الإصدارات وما غيّره كل منها في [CHANGELOG.md](../../CHANGELOG.md)؛ والفروع وأرقام الإصدارات والإصدارات المنشورة في [CONTRIBUTING.md](../../CONTRIBUTING.md). حتى أكتوبر 2026 كان اسم برنامج التشغيل RDNA4FB، وما زالت ملفات السجل الأقدم تحمل هذا الاسم.

## البطاقات المدعومة

| البطاقة | الشريحة | معرّف PCI (المراجعة) | الحالة |
|---|---|---|---|
| <sub>Radeon RX 9070 XT</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC0`)</sub> | <sub>**مدعومة.** البطاقة التي يجري عليها كل التطوير والاختبار.</sub> |
| <sub>Radeon RX 9070</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC3`)</sub> | <sub>**مدعومة، يشغّلها مستخدمون.** سطح المكتب على المسرّع الخاص ببرنامج التشغيل مع Metal وOpenGL: على Sequoia 15.8.2 مع ثلاث شاشات 4K (مساهم، طلبات الدمج 45 و61 و119 و125)، وعلى Tahoe 26.7.3 مع شاشتي DisplayPort وشاشة 5K بتردد 240 Hz (المشكلتان #106 و#124).</sub> |
| <sub>Radeon RX 9070 GRE</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC2`)</sub> | <sub>**مدعومة، يشغّلها مستخدمون.** على بطاقة بالمراجعة `0xC2` تحت Tahoe 26.7.2 يجري تركيب سطح المكتب على البطاقة باستخدام Metal بدءاً من 0.4.0 (المشكلة #10)؛ وتحت Sequoia 15.8.3 يعمل سطح المكتب المسرَّع على 0.5.4، حيث يتوقف Weather.app بخطأ أثناء تصريف نواة من Metal Performance Shaders (المشكلة #108، مفتوحة). ويُبلَّغ عن وحدات الحوسبة الـ48 فيها.</sub> |
| <sub>Radeon AI PRO R9700</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7551`</sub> | <sub>**مدعومة، يشغّلها مساهم.** ممرَّرة (passthrough) إلى Sequoia 15.8.1 في آلة افتراضية على Proxmox: سطح المكتب على المسرّع الخاص ببرنامج التشغيل بدقة 3440x1440، وألعاب Metal، وتبديل الأوضاع، وشاشة الإقلاع بمعدل تحديثها الأصلي (طلبات الدمج 46-49 و55 و56). أما تثبيت تردد الذاكرة لفترات الإخماد الرأسي القصيرة وحماية GFXOFF للآلات الافتراضية ففي طلب الدمج 54 (مفتوح). لم تُشغَّل بعد على عتاد فعلي دون آلة افتراضية (bare metal).</sub> |
| <sub>Radeon RX 9060 XT</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590` (`0xC0`)</sub> | <sub>**تجريبية: يشغّلها مستخدمون فقط.** على RX 9060 XT 8 GB ‏(Tahoe 26.6.2، شاشتا HDMI، المشكلة #34) تكتمل التهيئة (bring-up) بأكملها ويجري WindowServer التركيب على البطاقة: Liquid Glass وMetal وHDMI بتردد 144 و240 Hz. وعلى RX 9060 XT 16 GB في جهاز فيه معالج رسوميات مدمج من Intel ‏(Tahoe 26.7.2، المشكلة #42) تكتمل التهيئة لكن WindowServer يتوقف بخطأ أثناء إعداد الشاشات (مفتوحة). وتشغّل بطاقة RX 9060 XT لدى مستخدم آخر شاشة MSI MP243X بتردد 75 و100 Hz عبر DisplayPort ‏(Tahoe 26.7.4، المشكلة #127). وتعمل بطاقة RX 9060 XT أخرى بسعة 16 GB مع التسريع بالإصدار 0.5.11 (المشكلة #162). يحمل الـkext مجموعة البرامج الثابتة الخاصة بهذه البطاقة (PSP 14.0.2 وSMU 14.0.2 وSDMA 7.0.0 وGC 12.0.0)، ويختارها حسب إصدار GC الذي تبلّغ عنه البطاقة. القياسات على RX 9060 XT 16 GB تحت Linux: عناوين أساس المسجلات نفسها و`GB_ADDR_CONFIG` نفسه كما في RX 9070 XT، ومحركا تظليل (shader engines) و32 وحدة حوسبة، ومسارات العرض في VBIOS الخاص بها (منفذا DisplayPort ومنفذ HDMI واحد) حللتها اختبارات المضيف، وتدفقا المثلث والمثلث الملوّن من الـkext يُرسمان بشكل صحيح؛ كما يجتاز الـkext كل مراحل التهيئة في المحاكي باستخدام VBIOS هذه البطاقة وبرامجها الثابتة (طلب الدمج 17). لم يُشغَّل الـkext هنا على بطاقة Navi 44.</sub> |
| <sub>Radeon RX 9060</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590`</sub> | <sub>مثل RX 9060 XT، دون اختبار؛ تُسمّى وتُحسب حالياً على أنها RX 9060 XT ‏(32 وحدة حوسبة).</sub> |

كل ما يختلف بين البطاقات (حجم VRAM ومحركات التظليل ومسارات العرض وموقع مجمّع الحوسبة) يُقرأ من البطاقة ولا يُفترض (لا يحتوي `src/kext/amdgpu/sku.hpp` إلا على الأسماء وأعداد وحدات الحوسبة). ويحمل kext واحد البرامج الثابتة للشريحتين عندما تكون المجموعتان في `lib/linux-firmware/amdgpu/` (يجلب `tools/build/fetch-firmware.sh` كلتيهما)؛ والبطاقة التي تنقص مجموعتها في البناء تتوقف عند مرحلة البرامج الثابتة برسالة تقول ذلك.

على RX 9060 XT تحت Linux، أدت قراءة مسجلات محرك العرض واحداً تلو الآخر (`tools/linux/linux-capture.sh`) إلى تجمّد الجهاز عند `ODM_MEM_PWR_CTRL2`؛ لا يقرأ الـkext هذا المسجل أبداً، والتفاصيل في `docs/emu-linux.md`.

## إصدارات macOS

| macOS | الحالة |
|---|---|
| <sub>macOS 27 (نواة x86_64، مثل Liberator)</sub> | <sub>**لم يُشغَّل بعد**. يقبل الـkext نظام Darwin 26؛ ويحتاج Lilu نفسه هناك إلى `-lilubetaall` حتى يصدر إصدار من Lilu يدعمه.</sub> |
| <sub>**Tahoe 26.6.2**</sub> | <sub>**مُختبَر**: نظام الاختبار الرئيسي. كل ما في *الميزات* يعمل هنا، بما في ذلك Metal وOpenGL وVulkan.</sub> |
| <sub>Tahoe 26.7.2 - 26.7.5</sub> | <sub>**أبلغ عنه مستخدمون**: سطح المكتب على مسرّع برنامج التشغيل على بطاقات RX 9070 XT ‏(26.7.3، المشكلتان #23 و#40 وطلبات دمج من مساهم)، وRX 9070 ‏(26.7.3، المشكلتان #106 و#124)، وRX 9070 GRE ‏(26.7.2، المشكلة #10)؛ وشاشات RX 9060 XT ‏(26.7.4، المشكلة #127) وتهيئتها (26.7.2، المشكلة #42). لم يُشغَّل هنا.</sub> |
| <sub>Tahoe 26.0 - 26.6.1، و26.8 وما بعده</sub> | <sub>**يحتاج إلى اختبار.** يُتوقع أن تعمل الشاشات والحوسبة كما على 26.6.2. يحتاج OpenGL على البطاقة إلى مُصيِّر (renderer) ‏Tahoe 26.6.2 (يرقّعه الـkext عند تحميله؛ وأي إصدار آخر يبقى برمجياً)، ويتبع بحث برنامج التشغيل عن IOSurface البنية الداخلية لـ IOSurface في 26.6.2.</sub> |
| <sub>**Sequoia 15.8.2**</sub> | <sub>**مُختبَر** من قِبل مساهم (Jan Claußen) على RX 9070: سطح المكتب على المسرّع الخاص ببرنامج التشغيل مع ثلاث شاشات 4K (اثنتان خلف محوّلات DP++ سلبية)، والتوصيل الساخن، ونوافذ OpenGL ‏(kitty) على جهاز Metal الخاص ببرنامج التشغيل؛ وضبط توقيت الإطارات (frame pacing) لتطبيقات GL ‏(Mixxx)، وخلفية الفيديو، والفيديو بالعتاد (طلب الدمج 45). سكون النظام غير قابل للاستخدام على ذلك الجهاز (`rdna4-syssleep=0`).</sub> |
| <sub>Sequoia 15.8.1، 15.8.3</sub> | <sub>**أبلغ عنه مستخدمون**: بطاقة AI PRO R9700 ممرَّرة إلى 15.8.1 في آلة افتراضية على Proxmox (مساهم، طلبات الدمج 46-49 و54-56)، وRX 9070 GRE على 15.8.3 (المشكلة #108)، وكلتاهما مع سطح المكتب على مسرّع برنامج التشغيل. لم يُشغَّل هنا.</sub> |
| <sub>Sequoia 15.0 - 15.7</sub> | <sub>**يحتاج إلى اختبار.**</sub> |
| <sub>Sonoma 14، Ventura 13، Monterey 12</sub> | <sub>**يحتاج إلى اختبار.** يُبنى الـkext لنظام macOS 11 وما بعده، لكن لم يُشغَّل شيء منه على هذه الإصدارات.</sub> |
| <sub>**Big Sur 11.6.6 / 11.7.10**</sub> | <sub>**مُختبَر** للشاشات (شاشتان، وتبديل الأوضاع، والتوصيل الساخن، وسكون الشاشة) والحوسبة، حتى أكتوبر 2026. لم يُشغَّل Metal ولا مسرّع برنامج التشغيل عليه قط.</sub> |

يحتاج macOS 26 إلى Lilu **1.7.1 أو أحدث** (إصدارات Lilu الأقدم تعطّل نفسها هناك).

## الميزات

### الشاشات

- تُستلم الشاشة التي أضاءها البرنامج الثابت (GOP) دون وميض أو إعادة ضبط: تُقرأ بيانات EDID الخاصة بها عبر DisplayPort AUX أو HDMI DDC، وتُعرض أوضاعها على macOS، ويظهر اسم الشاشة في «إعدادات النظام».
- **تبديل الأوضاع** عبر DisplayPort وHDMI، من أوضاع EDID الخاصة بالشاشة: HDMI حتى 600 MHz ‏(HDMI 2.0 مع الخلط (scrambling)، للشاشة التي تعلن دعم SCDC)، وDisplayPort مع إعادة تدريب الوصلة (link) بواسطة الـkext للأوضاع التي تتجاوز ما درّبه البرنامج الثابت (2560x1440 بتردد 144 Hz، و3840x2160 بتردد 60 Hz). ومعدلات تحديث عالية (1920x1080 بتردد 120 و144 Hz). ولشاشة الإقلاع الموصولة بأول منفذ DisplayPort في البطاقة يحسب الـkext بنفسه توقيتات محرك العرض، لأي وضع حتى 3840x2160 وساعة بكسل قدرها 1080 MHz.
- **عدة شاشات**: حتى ثلاث بجانب شاشة الإقلاع (`rdna4-heads`)، واختُبرت اثنتان معاً. يضيء الـkext مسارات العرض الإضافية (pipes) بنفسه، بتسلسلات مسجلات مولَّدة من شيفرة DCN 4.01 في Linux نفسه: HDMI على أي من موصلي HDMI، وDisplayPort مع تدريب الوصلة الخاص بالـkext ‏(`rdna4-head2dp=1`)، وشاشات HDMI خلف محوّلات DP++ سلبية.
- **التوصيل الساخن** للشاشة الثانية: فصلها يجعلها غير متصلة في macOS، ووصلها يضيئها من جديد، حتى عندما تنتقل إلى موصل HDMI الآخر. وعلى Tahoe يجب أن تكون الشاشة موصولة عند الإقلاع ([المشكلات المعروفة](#المشكلات-المعروفة)).
- **أوضاع HiDPI والأوضاع المُحجَّمة**، أكبر من الشاشة («يبدو مثل 2560x1440» على شاشة 4K)، ويجري التحجيم على البطاقة.
- **مؤشر بالعتاد** (hardware cursor) على كل شاشة، بما في ذلك HiDPI (فلا يعيد WindowServer عندها رسم أي شيء عند تحريك المؤشر).
- **معدل التحديث المتغير (FreeSync)** على شاشات DisplayPort التي تدعمه (48-144 Hz على شاشتي جهاز الاختبار)، عند أعلى معدلات تحديث الشاشة، ومع تشغيل HDR أيضاً.
- **دعم HDR** على شاشة إقلاع DisplayPort تدعم بيانات EDID فيها HDR10: يعرضه macOS في «شاشات العرض»، وتتلقى الشاشة بيانات HDR الوصفية (PQ) وBT.2020 بعمق 10 بت لكل مكوّن، وكذلك في أحجام HiDPI «يبدو مثل» (عند 60 Hz وأعلى معدل تحديث للشاشة: تُرسم بضعف الحجم ثم تُصغَّر، فتبقى حادة). أما HDR في حجم أصغر من دقة 4K للشاشة فيعمل على وضع 4K بمعدل التحديث نفسه، مع التكبير (أقل حدة).
- **الصوت عبر DisplayPort**: كل شاشة DisplayPort مخرج صوت، يُعدّ من بيانات EDID الخاصة بها، عبر برنامج تشغيل الصوت للـGPU من Apple نفسها.
- **سكون الشاشة وسكون النظام**: تنام الشاشات وتستيقظ؛ وينام النظام ويستيقظ مع عودة سطح المكتب على كل شاشة بعد ثانيتين تقريباً من الضغط على مفتاح (إذ تُهيّأ البطاقة من جديد من لا شيء بعد انقطاع الطاقة عنها).
- **الإقلاع البارد**: يمكن تشغيل محرك العرض بالبرنامج الثابت للعرض الخاص بالـkext وإضاءته من لا شيء، حتى بعد إعادة ضبط البطاقة (`rdna4-dmubload` و`rdna4-dcninit` و`rdna4-coldboot`).

### Metal

لبرنامج التشغيل برنامج تشغيل Metal خاص به للبطاقة: إضافة Metal ‏(plug-in) باسم `AMDRadeonRDNA4MTLDriver.bundle` يحمّلها Metal.framework من Apple، وتعمل على المسرّع الخاص ببرنامج التشغيل وآلية إرسال الأوامر الخاصة به — Metal أصلياً، دون GPU افتراضي. يستخدمه WindowServer والتطبيقات افتراضياً (`src/kext/common/trial.cpp`؛ `rdna4-accel`، `rdna4-nativews`). تصل المظللات (shaders) بصيغة AIR من Apple، ويترجمها برنامج مساعد إلى gfx1201 ‏(`src/gpubundle/helpers/air2amdgpu/air2amdgpu.cpp`، LLVM).

- سطح المكتب: يجري WindowServer التركيب على البطاقة، ويعرض محرك العرض في البطاقة الناتج. نافذة تسجيل الدخول، وشريط Dock، وLiquid Glass بزجاجه الضبابي، ونوافذ التطبيقات، والخلفيات المتحركة.
- الحوسبة (والإرسال غير المباشر (indirect dispatch) أيضاً) وعمليات النسخ الكتلي (blits)؛ وعمليات الرسم بكل أشكالها (المفهرسة، والمتعددة النسخ (instanced)، وغير المباشرة، وإعادة بدء البدائيات (primitive restart))، وواصفات الرؤوس (vertex descriptors) (بخطوات ديناميكية أيضاً)، وحتى ثمانية مرفقات لونية، والمزج (والمزج ثنائي المصدر أيضاً)، واختبارات العمق والاستنسل (stencil)، وأخذ العينات المتعددة 2x و4x و8x، وsRGB، والخامات (textures) بمستويات mip، وطرق عرض الخامات ومصفوفاتها، والخامات ثلاثية الأبعاد، وIOSurfaces.
- **تتبع الأشعة**: هياكل التسريع (للمثلثات وللصناديق المحيطة وللمنحنيات وللنسخ (instances)) واستعلامات الأشعة ودوال التقاطع في المظللات، على مسرّعات الأشعة في البطاقة — ظلال MetalQuake المحسوبة بتتبع الأشعة.
- الألعاب ثلاثية الأبعاد: MetalQuake مع HDR على شاشة 4K بمعدل نحو 160 إطار في الثانية.
- مظلّلات mesh وobject، والتقسيم الفسيفسائي (tessellation)، ومؤشرات الدوال، والمكتبات الديناميكية، وbinary archives، ومخازن الأوامر غير المباشرة (يرمّزها المعالج أو مظلّل)، واستعلامات الحجب (occlusion queries)، وraster order groups، وplacement heaps، وMSAA 8x، والخامات المضغوطة بصيغ BC، والطوابع الزمنية للـGPU.
- دعم WebGL في Safari وChrome (يُسمح لعملية GPU المعزولة (sandboxed) في Safari بتحميل الحزمة بفضل `rdna4-webkitgpu`، المفعّل افتراضياً).
- يتحقق منه `tools/metal/m1/mtlprobe.m` ‏(`mtlprobe all`).

**وحدة GPU شبه الافتراضية من Apple** (الخيار الافتراضي قبل 0.4.0؛ والآن `rdna4-accel=0 rdna4-pvgpu=1`) باقية بديلاً: يشحن macOS برنامج تشغيل Metal لوحدة GPU شبه الافتراضية في آلاته الافتراضية (`AppleParavirtGPU`)، ومع `make PVGPU=1` يؤدي الـkext دور المضيف لها على البطاقة (`src/kext/pvgpu/pvgpu.cpp`)، مشغّلاً تدفق أوامر Apple على RX 9070. لا يدعم هذا الوضع تتبع الأشعة ولا كتل ذاكرة Metal ‏(heaps) ولا مخازن الوسائط (argument buffers) ولا مخازن الأوامر غير المباشرة (indirect command buffers)، ويعطي المظللات 16 خامة كحد أقصى لكل مرحلة، لذا لا تعمل عليه بعض التطبيقات (WebGL في Chrome عبر Dawn).

### OpenGL

يعمل OpenGL 4.1 في macOS فوق Metal ‏(`AppleMetalOpenGLRenderer`)، وبالتالي على البطاقة عبر جهاز Metal الخاص ببرنامج التشغيل (`rdna4-accelgl`، مفعّل افتراضياً)، فترسم برامج OpenGL على البطاقة دون تعديل: kitty وMixxx وSublime Text. مع مُصيِّر Tahoe 26.6.2 فقط (يرقّعه الـkext عند تحميله).

### Vulkan

- **عبر MoltenVK** فوق Metal: تعمل تطبيقات Vulkan وألعابه كما على أي Mac. يدعم جهاز Metal الخاص ببرنامج التشغيل مخازن وسائط Metal ‏(argument buffers)، لذا يعمل MoltenVK عليه دون تعديل؛ أما على برنامج التشغيل شبه الافتراضي من Apple (الذي يفتقر إليها) فيعطّلها `src/gpubundle/vulkan/moltenvk/install.sh` (مرة واحدة لكل مستخدم).
- برنامج **RADV**، وهو برنامج تشغيل Vulkan من Mesa، مبني لنظام macOS ‏(`make mesa`، `src/gpubundle/vulkan/`): Vulkan على البطاقة دون Metal، في نوافذ (`VK_EXT_metal_surface`)، حتى ستة برامج في آن واحد. تجده البرامج التي تستخدم محمّل Khronos ‏(loader) عبر ملف التعريف (manifest) في حزمة برنامج التشغيل (انظر أدناه)؛ ويصنع `src/gpubundle/vulkan/radv-app.sh` من تطبيق مبني مقابل MoltenVK نسخة تعمل على RADV.

### الفيديو

محرك الفيديو في البطاقة (VCN 5.0) ومفكك ترميز JPEG فيها، عبر Vulkan Video في RADV:

- **فك الترميز لفيديو macOS نفسه** (VideoToolbox: مشغّل QuickTime وSafari والمعاينات في تطبيق الصور): H.264 وHEVC ‏(Main وMain 10 وصور HEIC) وVP9 ‏(8 و10 بت) وAV1 ‏(8 و10 بت)، حتى 4K، وMotion JPEG.
- **الترميز** عبر مرمِّزات العتاد الخاصة بـ VideoToolbox ‏(«Apple H.264 (HW)» و«Apple HEVC (HW)») ومرمِّز AV1 الخاص ببرنامج التشغيل (8 بت 4:2:0، نحو 500 fps بدقة 1080p)، فتستخدم البطاقةَ عملياتُ التصدير في AVFoundation والتطبيقاتُ التي تطلب الترميز بالعتاد. وتُرمَّز تسجيلات الشاشة (شريط أدوات لقطة الشاشة، وQuickTime، و`screencapture -v`) على البطاقة أيضاً.
- يفك `ffmpeg -hwaccel vulkan` الترميز ويرمّز على البطاقة عبر RADV.

مفعّل افتراضياً؛ يترك `rdna4-vcn=0` محرك الفيديو متوقفاً، ويُبقي `rdna4-gva=0` فيديو macOS نفسه برمجياً. التفاصيل في `docs/vcn-plan.md` و`docs/jpeg-plan.md`.

### رفع الدقة وإعدادات الألعاب

- تقنية **MetalFX** على البطاقة: أداة رفع الدقة المكانية فيها بوصفها AMD FSR 1، وأداة رفع الدقة الزمنية بوصفها AMD FSR 3.1 (إعدادات MetalFX في Quake II وMetalQuake).
- في تبويب Tweaks في [RDNA4 Gadget](#rdna4-gadget): **Super Resolution** ‏(FSR 1 للألعاب المرسومة بأقل من حجم الشاشة، مع مقياس للتصيير (render scale))، و**Anti-Lag** ‏(Anti-Lag 2 لألعاب Vulkan التي تدمجه).

### الجدولة

يذهب العمل الرسومي لكل تطبيق إلى طابور عتادي (hardware queue) خاص به، تجدوله البرامج الثابتة MES في البطاقة (`rdna4-mes`، مفعّل افتراضياً؛ ويضع `rdna4-mes=0` كل التطبيقات على حلقة الرسوميات الوحيدة كما كان سابقاً). ويُبقى طابور WindowServer قصيراً (`rdna4-mesdepth=1`)، فلا ينتظر إطار التطبيق خلف عدة إطارات لـ WindowServer. ويُبقي تطبيق Vulkan ‏(RADV) إرسالاً (submission) واحداً فقط في كل مرة على حلقة الرسوميات (`rdna4-n48ndepth=1`)، فلا ينتظر سطح المكتب خلف طابور لعبة؛ ويعطي `sudo sysctl debug.rdna4_n48nmes=1` (أو `rdna4-n48nmes`) تطبيقات Vulkan بدلاً من ذلك طوابير MES خاصة بها، على سبيل الاختبار. ويسجّل `tools/rig/gpu-timeline.py` ما جرى تشغيله على البطاقة ومتى.

### الحوسبة

يشغّل `rdna4-run` و`librdna4` نوى gfx1201 (كما يبنيها clang) على البطاقة من برامج تعمل بصلاحيات root: مخازن (buffers) في VRAM، ونقل بيانات عبر DMA، وإرسال ثلاثي الأبعاد (3-D dispatch)، وكل عميل في فضاء عناوين خاص به. يبلغ أداء SGEMM ‏10-12 TFLOPS، وأداء وحدات المصفوفات (WMMA) ‏99 TFLOPS بدقة FP16. انظر *بيئة تشغيل الحوسبة* أدناه.

### تعلم الآلة (MLX)

**تجريبي، منذ 0.5.10.** تعمل مكتبة [MLX](https://github.com/ml-explore/mlx) من Apple، المبنية لـx86_64 مع تفعيل واجهة Metal الخلفية (سطر واحد في `CMakeLists.txt`)، على جهاز Metal الخاص ببرنامج التشغيل. تعطي العمليات الـ72 التي يفحصها `test/mlx-ops.cpp` النتائج الصحيحة كلها، وتعمل الأعداد العشوائية (`mx.random`). ويبلغ ضرب مصفوفتين بحجم 4096x4096 نحو 28 TFLOPS بدقة FP32، و124 TFLOPS بدقة FP16 على وحدات المصفوفات في البطاقة.

تستخدم BF16 وحدات المصفوفات أيضًا، ومن بين العمليات المفحوصة ضرب المصفوفات المكمّاة (quantized). ولم تُختبر حتى الآن إلا عمليات منفردة، لا نموذج كامل مثل نموذج لغوي.

### إدارة الطاقة

- تُشغّل البرامج الثابتة لإدارة الطاقة ميزاتها: يتبع تردد الرسوميات الحمل (3.2 GHz تحت الحمل، ونحو 250 MHz في الخمول)، وتُثبَّت ترددات العرض عند ما تحتاجه الشاشات.
- المستشعرات: درجة الحرارة والقدرة والترددات ونسبة النشاط (`rdna4-run sensors`)، وأيضاً في `PerformanceStatistics` الخاصة بالمسرّع تحت المفاتيح التي تستخدمها برامج تشغيل AMD من Apple، فيقرؤها سجل GPU في «مراقب النشاط» وAMD Power Gadget وiStat.
- تقنية **GFXOFF**: تُطفأ كتلة الرسوميات عندما تبقى خاملة لمدة 100 ms (نحو 3 W أقل حين تكون الصورة ثابتة؛ ويعطّلها `rdna4-gfxoff=0`)، وكذلك أثناء جدولة MES لطوابير التطبيقات (ويُبقيها `sudo sysctl debug.rdna4_mesgfxoff=0` عاملة حينئذ). وما دام تطبيق (غير WindowServer) يعمل تبقى عاملة: لمدة 250 ms بعد عملية رسم و2 s بعد إرسال حوسبة (`debug.rdna4_gfxoff_gfx_ms`، `debug.rdna4_gfxoff_ms`)، ويطلب عمل الحوسبة من البرامج الثابتة لإدارة الطاقة ملف التعريف COMPUTE ‏(`debug.rdna4_workload`). ويتدرج تردد الذاكرة أيضاً مع تشغيل الشاشات.
- **التحكم في المراوح**: منحنى البطاقة نفسها أو منحنى مخصص من خمس نقاط، بما في ذلك إيقاف المراوح (Zero RPM) ([RDNA4 Gadget](#rdna4-gadget)).
- إعدادات دائمة: `sudo sysctl debug.rdna4_settings="on rdna4-gfxcap=2000"` (متغير NVRAM باسم `rdna4-settings`)، تؤخذ عند كل إقلاع بأولوية أدنى من معامل إقلاع بالاسم نفسه، للمعاملات `rdna4-pvcursor` و`rdna4-accelgl` و`rdna4-head2dp` و`rdna4-pvfast` و`rdna4-hotplug` و`rdna4-gfxcap`. والإقلاع الذي لا يصمد دقيقتين يعطّلها.

## RDNA4 Gadget

<div align="center">

![RDNA4 Gadget: القراءات في شريط القائمة وتبويبات Driver وTweaks وFans وGadget](../images/gadget.gif)

</div>

تطبيق في شريط القائمة للبطاقة وبرنامج التشغيل. يضع المثبّت `RDNA4Gadget.app` في /Applications؛ ويبنيه `make gadget` من `src/gadget`. يحتاج إلى macOS 13 أو أحدث.

- **القراءات**: درجة حرارة البطاقة، وقدرتها إن أردت، في شريط القائمة. وبنقرة تظهر حرارة النقطة الأسخن (hotspot)، وترددا الـGPU والذاكرة، والحمل، والمروحة، وذاكرة الفيديو المستخدمة، مع رسمين بيانيين لدرجة الحرارة والقدرة في آخر دقيقتين.
- تبويب **Driver**: الإصدار المثبّت بجانب أحدث إصدار منشور، مع إشعار عند صدور إصدار جديد. ومنه يُثبَّت برنامج التشغيل ويُحدَّث ويُزال: يوضع الـkext في قسم EFI الذي أقلع منه OpenCore، ويُحتفظ بملف `config.plist` القديم للرجوع إليه. ولا تُعرض البناءات الاختبارية إلا إذا طلبتها.
- تبويب **Tweaks**: تقنية Super Resolution ‏(AMD FSR 1) مع مقياس للتصيير ودرجة للحدّة (sharpness)، وMetalFX عبر AMD FSR، وFSR 4 لألعاب Windows تحت Wine، وAnti-Lag وAnti-Lag 2.
- تبويب **Fans**: منحنى المروحة الخاص بالبطاقة نفسها أو منحنى مخصص من خمس نقاط، وما إذا كانت المروحة تتوقف حين تكون البطاقة باردة (Zero RPM).
- **إضافات GPU الأخرى**: تُعرض مفاتيح SMC لإضافة GPU في VirtualSMC ‏(`TGDD`، `TG0P`، ...) حيثما وُجدت.
- **اللغات**: يتبع التطبيق لغة macOS، باللغات الـ18 نفسها التي يتوفر بها ملف README هذا.

## التثبيت

بدءاً من 0.6.0 يتولى المثبّت كل شيء، بما في ذلك قسم EFI:

1. فعّل **Lilu 1.7.1 أو أحدث** في `Kernel → Add`، واضبط `csr-active-config` و`SecureBootModel` والـBIOS كما في [إعدادات OpenCore](#إعدادات-opencore): يحذّر المثبّت بشأن الأولين ولا يغيّر أياً منهما. احتفظ بنسخة سليمة معروفة من قسم EFI على ذاكرة USB.
2. افتح `AMDRadeonRDNA4-<version>.dmg` ثم الحزمة التي بداخله. الحزمة غير موقّعة، لذا يرفضها macOS في المرة الأولى: انتقل إلى **إعدادات النظام → الخصوصية والأمن** وانقر على **فتح على أي حال**. أو في الطرفية: `sudo installer -pkg AMDRadeonRDNA4-<version>.pkg -target /`.
3. يعثر المثبّت على قسم EFI الذي أقلع منه OpenCore ويركّبه، وينسخ الـkext إليه، ويضيفه إلى `config.plist` بعد Lilu، ويعطّل امتدادات الرسوميات الأخرى، ويضبط `boot-args` و`NVRAM → Delete` و`ResizeAppleGpuBars`. ويبقى `config.plist` والـkext القديمان في `EFI/rdna4-backups`. وإذا تعذّر ذلك بأمان (لا يوجد Lilu، أو EFI محمي بـvault، أو OpenCore على قسمين) يذكر السبب ولا يغيّر شيئاً.
4. أعد التشغيل.

### يدوياً

1. استخدم **Lilu 1.7.1 أو أحدث**.
2. انسخ `AMDRadeonRDNA4.kext` (من إصدار منشور، أو من `Build/AMDRadeonRDNA4-<version>-RELEASE/`) إلى `EFI/OC/Kexts/` وأضف مدخلاً في `Kernel → Add` **بعد Lilu**:

   | المفتاح | القيمة |
   |-----|-------|
   | `BundlePath` | `AMDRadeonRDNA4.kext` |
   | `ExecutablePath` | `Contents/MacOS/AMDRadeonRDNA4` |
   | `PlistPath` | `Contents/Info.plist` |
   | `Arch` | `x86_64` |
   | `Enabled` | `true` |

   لا يلزم توقيع الشيفرة ولا تغيير SIP ولا الموافقة على الـkext: يحقنه OpenCore في مجموعة الإقلاع (boot collection) مثل Lilu نفسه.
3. عطّل امتدادات GPU الأخرى (WhateverGreen) حتى لا يستحوذ شيء آخر على البطاقة.
4. *(اختياري)* نسخة كاملة من ذاكرة الفلاش للبطاقة بحجم 2 MiB بصيغة `ATY,bin_image` تحت مسار PciRoot الخاص بالـGPU في `DeviceProperties`. بدونها يقرأ برنامج التشغيل بيانات اكتشاف IP ‏(IP discovery) من VRAM، ويقرأ VBIOS من ذاكرة ROM التوسعية لـ PCI ‏(expansion ROM) (ويبيّن `Discovery,Source` في ioreg المصدر).
5. **خفّف قيود SIP وAMFI** ليحمّل macOS حزمة برنامج التشغيل في مساحة المستخدم. الـkext والحزمة موقّعان توقيعاً مخصصاً (ad hoc)، لا من Apple، وتوجد الحزمة في `/Library/GPUBundles` (المكان الوحيد الذي يحمّل منه Metal برنامج تشغيل من طرف ثالث)، لذا يلزم تنازلان — هما نفسهما ما يحتاجه كل برنامج تشغيل مماثل (بما في ذلك برنامج تشغيل NVIDIA من nullmoth):
   - **تعطيل حماية نظام الملفات (Filesystem Protections)** في `csr-active-config` (البت `0x2`). لا يربط ملف تنفيذي من منصة Apple مثل WindowServer مكتبةً من غير Apple في ذاكرته ما دامت هذه الحماية مفعّلة، وهذا ما يجعل `amfi_get_out_of_my_way` يسري أصلاً؛ ولا يمكن الالتفاف على ذلك من الـkext (اختُبر ذلك بشكل مستفيض على Tahoe 26.6.2). يعمل جهاز Hackintosh أصلاً مع تعطيل توقيع امتدادات النواة (البت `0x1`)، لذا فإن `csr-active-config = 03000000` هو الحد الأدنى المعتاد (يستخدم برنامج تشغيل nullmoth القيمة الأكثر تساهلاً `0A430000`).
   - **تخفيف AMFI** لقبول التواقيع المخصصة، بأحد الخيارين:
     - إضافة `amfi_get_out_of_my_way=0x1` إلى `boot-args` (الأبسط، وهو ما يستخدمه نظام الاختبار الرئيسي)، أو
     - الامتداد [`AMFIPass.kext`](https://github.com/dortania/OpenCore-Legacy-Patcher/blob/main/payloads/Kexts/Acidanthera/AMFIPass-v1.4.1-RELEASE.zip) في `Kernel → Add` بعد Lilu — يُبقي التحقق من المكتبات (library validation) في AMFI مفعّلاً لبقية النظام. على إصدار macOS أحدث مما يعرفه بناء الـkext (يحتاج Tahoe ذلك مع v1.4.1)، أضف `-amfipassbeta` إلى `boot-args`.
6. ثبّت برنامج التشغيل في مساحة المستخدم (Metal وOpenGL وVulkan) من `AMDRadeonRDNA4-<version>.pkg` من **الإصدار نفسه** الذي أُخذ منه الـkext، مع إلغاء تحديد **Kernel extension** في لوحة **تخصيص**، ثم أعد التشغيل. ما تثبّته: [دعم Metal وOpenGL وVulkan](#دعم-metal-وopengl-وvulkan).

احتفظ بنسخة سليمة معروفة من قسم EFI على ذاكرة USB أثناء الاختبار. يعطّل `rdna4-off=1` الإضافة، ويعطّل `-liluoff` كل إضافات Lilu؛ فيعمل macOS حينئذ بمخزن الإطارات (framebuffer) الافتراضي.

### إعدادات OpenCore

**ثبّت macOS أولاً**، مع تعطيل الـkext أو مع `rdna4-off=1`. لا يتضمن مثبّت macOS ولا وضع الاسترداد (Recovery) برنامج تشغيل Metal الموجود في الحزمة. ثم فعّل الـkext وثبّت الحزمة.

| الإعداد | القيمة | السبب |
|---|---|---|
| Lilu | 1.7.1 أو أحدث، في `Kernel → Add` قبل هذا الـkext | إصدارات Lilu الأقدم تعطّل نفسها على macOS 26 |
| امتدادات GPU الأخرى | تعطيل WhateverGreen وNootRX والنسخ الأقدم من برنامج التشغيل هذا، وإزالة معاملات الإقلاع الخاصة بها | لا يمكن إلا لبرنامج تشغيل واحد الاستحواذ على البطاقة |
| `Misc → Security → SecureBootModel` | `Disabled` | يرفض Apple Secure Boot امتدادات النواة التي لم توقّعها Apple |
| `csr-active-config` | `03000000` أو أكثر تساهلاً | يتيح البت `0x2` لـ WindowServer تحميل برنامج تشغيل Metal |
| `boot-args` | `amfi_get_out_of_my_way=0x1` (أو AMFIPass)، دون خيارات `rdna4-*` القديمة | الإعدادات الافتراضية لا تحتاج إلى خيارات لبرنامج التشغيل |
| `NVRAM → Delete → 7C436110-AB2A-4BBB-A880-FE41995C9F82` | أدرج `boot-args` و`csr-active-config` | وإلا احتفظ OpenCore بالقيمة المخزنة وسجّل `ignored, exists` |
| BIOS | تفعيل Above 4G Decoding، وتعطيل CSM | تحتاج إليه فتحات الذاكرة (apertures) في البطاقة |
| Resizable BAR | مفعّل أو معطّل في BIOS. عند تفعيله: `Booter → Quirks → ResizeAppleGpuBars` = `-1` (كامل 16 GiB) على macOS 26.5، 26.6 و26.7.3، و`10` ‏(1 GiB) على غيرهما؛ والقيمة `0` تعطي 256 MiB | يحدّ برنامج تشغيل PCI من Apple حجم BAR بـ 1 GiB؛ ويرفع الـkext هذا الحد على macOS 26.5، 26.6 و26.7.3 (ويتركه `rdna4-rebar=0` كما هو). وفي غيرهما لا يظهر سطح مكتب مع `-1` وتفعيل Resizable BAR. ومع BAR الكامل توضع مخازن الرفع (upload buffers) في VRAM. اختُبرت الأحجام 256 MiB و1 GiB و16 GiB |
| USB | خريطة منافذ (port map) (على Tahoe: USBToolBox 1.2.0 أو أحدث) | بدونها قد لا تعمل لوحة المفاتيح والفأرة إطلاقاً |
| سكون النظام | إذا لم يوقظ USB الجهاز: USBWakeFixup و`SSDT-USBW` لحدث GPE الخاص بلوحتك الأم | بعض اللوحات توقظ USB عبر GPE لا يستحوذ عليه شيء (GPE 8 على نظام الاختبار الرئيسي) |

`tools/package/efi.sh` (الموجود أيضاً في `Contents/Resources` داخل حزمة برنامج التشغيل) هو ما يشغّله المثبّت. يعثر على قسم EFI الذي أقلع منه OpenCore ويركّبه، ويطبّق عليه أجزاء هذا الجدول الخاصة بالـkext ومعاملات الإقلاع و`NVRAM → Delete` و`ResizeAppleGpuBars`، ويحتفظ بنسخة احتياطية؛ ويحدّد `--efi /Volumes/EFI` قسماً مركَّباً بدلاً من ذلك. ويبلّغ عن حالة SIP وSecure Boot دون تغييرهما. احتفظ بنسخة USB مع ذلك، وجرّبه أولاً مع `--dry-run`:

```bash
sudo sh tools/package/efi.sh install --kext AMDRadeonRDNA4.kext --dry-run
```

افحص ملف إعداد دون تغييره:

```bash
sudo sh tools/package/efi.sh check
```

ارجع إلى `config.plist` والـkext من قبل آخر تثبيت:

```bash
sudo sh tools/package/efi.sh remove
```

### التحديث من 0.3.3

لا يحتاج 0.4.0 إلى معاملات إقلاع: ما كان 0.3 يطلبه أصبح مدمجاً، وسطح مكتبه الآن هو المسرّع الخاص ببرنامج التشغيل (`rdna4-accel=4`)، لا وحدة GPU شبه الافتراضية من Apple. **أزل معاملات إقلاع برنامج التشغيل الخاصة بـ 0.3** من `boot-args` في `config.plist` ‏(`NVRAM → Add → 7C436110-AB2A-4BBB-A880-FE41995C9F82`)، وأبقِ `boot-args` مدرجاً تحت `NVRAM → Delete` لهذا المعرّف GUID (أو أعد ضبط NVRAM) لتُستخدم القيمة الجديدة. وعلى وجه الخصوص:

- المعامل `rdna4-pvgpu=1`: إن تُرك، فإنه يشغّل وحدة GPU شبه الافتراضية من Apple بجانب سطح المكتب الأصلي.
- المعاملات `rdna4-compute=7` و`rdna4-gfx=2` و`rdna4-vm=1` و`rdna4-vmshared=…` و`rdna4-pvgpu-disp=…` و`rdna4-pvgpu-delay=…` و`rdna4-pvfast=1` و`rdna4-pvgl=…` و`rdna4-accel=4` و`rdna4-nativews=…` و`rdna4-dmubload=1` و`rdna4-dcninit=1` و`rdna4-head2dp=1` و`rdna4-syssleep=1`: صارت الآن هي القيم الافتراضية.

لا تُبقِ إلا معامل الإقلاع الذي يغيّر قيمة افتراضية عن قصد ([معاملات الإقلاع](#معاملات-الإقلاع))، والمعاملات التي لا تخص برنامج التشغيل (`amfi_get_out_of_my_way=0x1`، ومعاملات Lilu). ثم ثبّت الـkext والحزمة من الإصدار نفسه (تحلّ الخطوة 6 أعلاه محل نصوص التثبيت لكل مكوّن في 0.3) وأعد التشغيل.

ويأتي 0.4.0 أيضاً بحزمة Metal في `/Library/GPUBundles`، التي لم تكن في 0.3.3، لذا **يجب تخفيف SIP وAMFI كما في الخطوة 5 أعلاه** حتى لو كان 0.3.3 يعمل دون ذلك. بدونه يصل الإقلاع إلى مساحة المستخدم ثم يدخل في حلقة مع `disallowing unsupported code signature page shift` و`unable to create a validated cs_blob object`: وهذا WindowServer يرفض الحزمة، لا انهيار في برنامج التشغيل.

### دعم Metal وOpenGL وVulkan

تأتي الحزمة `AMDRadeonRDNA4-<version>.pkg` (الخطوة 6 أعلاه) مع كل إصدار؛ ولبنائها: `make PVGPU=1 all metal-helper mesa package` (يبني مترجم المظللات LLVM لمعمارية x86_64 في `Build/llvm` في المرة الأولى، وهذا يستغرق وقتاً). وفي لوحة **تخصيص** في المثبّت يمكن استبعاد سجلات الإقلاع وVulkan. وتثبّت الحزمة:

| الخيار | المحتوى |
|--------|------|
| الـkext ‏(Kernel extension) | الـkext وإعداداته على قسم EFI؛ ألغِ تحديده لتتولى قسم EFI يدوياً |
| برنامج تشغيل Metal (مطلوب) | حزمة برنامج التشغيل أدناه؛ وخدمتا LaunchDaemon هما `org.rdna4.air2amdgpu` (مترجم المظللات لـ WindowServer، السجل `/var/log/rdna4-air2amdgpu.log`) و`org.rdna4.iop` (يُعدّ CoreDisplay لكل إقلاع، السجل `/var/log/rdna4-iop.log`)؛ و`/usr/local/bin/rdna4-run` |
| سجلات الإقلاع | خدمة LaunchDaemon باسم `org.rdna4.logd`: سجل النواة لكل إقلاع في `/var/log/rdna4` |
| Vulkan (RADV) | ملف تعريف RADV في `/usr/local/share/vulkan/icd.d`، حيث يبحث محمّل Vulkan من Khronos |

وهي تحل محل ما كانت نصوص 0.3 لكل مكوّن تثبّته. لإزالتها: `sudo sh /Library/GPUBundles/AMDRadeonRDNA4MTLDriver.bundle/Contents/Resources/uninstall.sh` (يعطّل الـkext على قسم EFI أولاً).

برنامج التشغيل في مساحة المستخدم حزمة واحدة، `AMDRadeonRDNA4MTLDriver.bundle`، مثبّتة في `/Library/GPUBundles`، وهو المكان الوحيد الذي يحمّل منه Metal برنامج تشغيل من طرف ثالث:

| داخل `Contents/` | المحتوى |
|----------------|------|
| `MacOS/AMDRadeonRDNA4MTLDriver` | برنامج تشغيل Metal؛ يسمّيه الـkext لـ Metal ‏(`MetalPluginName`) |
| `Frameworks/AMDRadeonRDNA4.framework` | المكتبة `librdna4`، عميل بيئة التشغيل الخاصة بالـkext، مع ترويساتها وواجهة ABI للـkext التي بُنيت لها |
| `Frameworks/libvulkan_radeon.dylib` | برنامج RADV؛ و`Resources/radeon_icd.json` هو ملف تعريفه لمحمّل Vulkan من Khronos |
| `Helpers/` | مترجم المظللات `air2amdgpu`، و`rdna4-run`، و`rdna4-iop`، و`rdna4-logd`، و`rdna4-fan-apply` |
| `PlugIns/RDNA4VideoDecoders.bundle` | مفككات ترميز الفيديو التي يحمّلها VideoToolbox |

يبقى كل شيء داخل الحزمة: لا تسمح البيئة المعزولة (sandbox) لـ WindowServer بربط مكتبات من `/Library/Frameworks`. ولا يحمّل Metal حزمة من `/Library/GPUBundles` إلا مع تعطيل حماية نظام الملفات في SIP (البت 1 في `csr-active-config`). ويجب أن يأتي الـkext والحزمة من الإصدار نفسه (غيّر 0.4.0 اسم الحزمة من `AMDRadeonRDNA4Metal.bundle`).

لأغراض التطوير، يستبدل `sudo src/gpubundle/install.sh <bundle>` حزمة برنامج التشغيل وحدها بأخرى من بناء محلي.

لا حاجة إلى معاملات إقلاع: الإعدادات الافتراضية لبرنامج التشغيل (`src/kext/common/trial.cpp`) هي سطح المكتب المسرَّع، وWindowServer وMetal على المسرّع الخاص ببرنامج التشغيل. ولاستخدام وحدة GPU شبه الافتراضية من Apple على البطاقة بدلاً من ذلك (سطح المكتب قبل 0.4.0)، اضبط `rdna4-accel=0 rdna4-pvgpu=1`.

## معاملات الإقلاع

كلها دون شرطة في البداية (`name=1`). الميزات المذكورة أعلاه مفعّلة افتراضياً؛ وهذه المعاملات تعطّلها أو تغيّرها (`=0` يعطّل أي قيمة افتراضية).

| معامل الإقلاع | الأثر |
|----------|--------|
| `rdna4-off=1` | لا تعترض الإضافة شيئاً ولا تشغّل شيئاً، ولا حتى سجلها؛ ويعمل macOS بمخزن الإطارات الافتراضي. |
| `rdna4-modeset=0` | وضع الإقلاع فقط؛ دون تبديل الأوضاع. |
| `rdna4-head2=0` | لا شاشات بجانب شاشة الإقلاع. |
| `rdna4-heads=<n>` | عدد الشاشات بجانب شاشة الإقلاع (1-3؛ الافتراضي شاشة لكل موصل). |
| `rdna4-head2dp=0` | لا شاشات DisplayPort بجانب شاشة الإقلاع (والشاشة الموصولة بعد الإقلاع لا تحصل على عرض مسرَّع). |
| `rdna4-hotplug=0` | لا توصيل ساخن للشاشة الثانية (`1`: تسجيل حالة طرفها (pin) فقط). |
| `rdna4-syssleep=0` | يرفض macOS سكون النظام (كما مع أي بطاقة غير مدعومة). |
| `rdna4-vrr=0` | لا معدل تحديث متغير (FreeSync)، ومعه لا HDR (يحتاج macOS نطاق التوقيت الذي يأتي به). |
| `rdna4-hdr=0` | لا أوضاع HDR. |
| `rdna4-audio=0` | لا صوت عبر DisplayPort (تُترك وظيفة الصوت في البطاقة لـ macOS). |
| `rdna4-gfxoff=0` | لا تُطفأ كتلة الرسوميات عند الخمول (GFXOFF، نحو 3 W أقل حين تكون الصورة ثابتة). |
| `rdna4-hdcp=0` | بلا HDCP: لا تُشفَّر الوصلة إلى شاشات DisplayPort. |
| `rdna4-nosleep=1` | لا يفعل سكون الشاشة شيئاً (تبقى الشاشة مضاءة). |
| `rdna4-rot180=1` | قراءة مسح شاشة الإقلاع (scanout) مدوَّراً 180 درجة (HUBP `DCSURF_SURFACE_CONFIG.ROTATION_ANGLE`) وعكس المؤشر العتادي معه، للوحة مركّبة مقلوبة (معطّل افتراضياً؛ يبدّله `sysctl debug.rdna4_rot180=0/1` أثناء التشغيل). |
| `rdna4-noedid=1` | لا قراءة لبيانات EDID (لشاشة تسيء التصرف على DDC). |
| `rdna4-boot4k=0` | تبقى شاشة إقلاع HDMI خلف محوّل DP++ سلبي على ما أضاءه البرنامج الثابت. |
| `rdna4-accelbare=<0,1>` | هل تُعرض على WindowServer مخازن إطارات برنامج التشغيل دون شاشة (`0`، الافتراضي قبل Tahoe: تظهر الشاشة الموصولة لاحقاً) أم لا (`1`، الافتراضي على Tahoe). |
| `rdna4-hpdmask=<bits>` | أطراف التوصيل الساخن التي تُعامل على أنها منخفضة (البت 0 هو HPD1)، وأيضاً `sysctl debug.rdna4_hpdmask`: فصل شاشة ووصلها دون لمس كابلها، لاختبار التوصيل الساخن. |
| `rdna4-dpdual-khz=<kHz>` | تردد TMDS الذي يُفترض أن يحمله محوّل DP++ سلبي. |
| `rdna4-accel=0` | لا يعمل WindowServer على المسرّع الخاص ببرنامج التشغيل (الافتراضي 4؛ وبعد إقلاع لم يصمد فيه، يستبعده الإقلاع التالي). |
| `rdna4-earlypresent=0` | تنتظر عمليات الإيداع (commits) في WindowServer حتى تصبح عمليات الرسم الخاصة به على الحلقة، كما كان سابقاً (الافتراضي: تنتظر عمليات العرض (presents) بدلاً من ذلك، فيستطيع رسم إطار الشاشة التالية في الأثناء). |
| `rdna4-headvbl=0` أو `=1` | مقاطعات VBL من فترات الإخماد الرأسي للشاشات على المسرّع الخاص ببرنامج التشغيل، معطّلة أو مفعّلة (عند تفعيلها يتبع توقيت VBL في IOFramebuffer، الذي تنبض عليه روابط العرض (display links)، الشاشةَ). مفعّلة افتراضياً قبل Tahoe، ومعطّلة على Tahoe. |
| `rdna4-accelgl=0` | تشغيل OpenGL برمجياً على المسرّع الخاص ببرنامج التشغيل (الافتراضي 1: مُصيِّر GL-on-Metal من Apple على جهاز Metal الخاص ببرنامج التشغيل؛ ويبدّله `sysctl debug.rdna4_accelgl` للتطبيقات التي تبدأ بعد ذلك). |
| `rdna4-webkitgpu=0` | ترك عملية GPU المعزولة في Safari لسياسة النظام (مفعّل افتراضياً: يُسمح لها بتحميل حزمة برنامج التشغيل، فيعمل WebGL على البطاقة). |
| `rdna4-mes=0` | العمل الرسومي لكل تطبيق على حلقة الرسوميات الوحيدة، لا على طوابير MES خاصة به (الافتراضي 6؛ `rdna4-mesdepth=<n>`: عدد مخازن الأوامر (command buffers) من WindowServer التي يتسع لها طابوره، الافتراضي 1، و0 = بلا حد؛ `rdna4-n48ndepth=<n>`: عدد إرسالات تطبيق Vulkan ‏(RADV) التي تتسع لها حلقة الرسوميات في آن واحد، الافتراضي 1، و0 = بلا حد). |
| `rdna4-appheld=0` | تُرسم إطارات نوافذ التطبيقات (CAMetalLayer drawables) في ذاكرة المضيف، لا في VRAM (فيقرؤها WindowServer عندئذ عبر الناقل)؛ و`rdna4-nativeheld=0` له الأثر نفسه. يُبلغ الـkext برنامج تشغيل Metal بكليهما، فتتبعهما أيضاً التطبيقات المعزولة التي لا تستطيع قراءة معاملات الإقلاع. |
| `rdna4-vcn=0`, `rdna4-gva=0` | لا فيديو بالعتاد (محرك الفيديو ومفكك ترميز JPEG لـ Vulkan Video، مفعّل افتراضياً)؛ فيديو macOS نفسه (VideoToolbox) برمجياً (الافتراضي: على البطاقة). |
| `rdna4-presentasync=1` | نسخ عمليات العرض وتحجيمها على محرك DMA الثاني في البطاقة وطابور حوسبة، بعيداً عن حلقة الرسوميات (يبدّله `sysctl debug.rdna4_presentasync` أثناء التشغيل). |
| `rdna4-gfxcap=<MHz>` | أعلى تردد للرسوميات (`0`: تردد البطاقة نفسها؛ وهو أيضاً إعداد دائم، انظر *إدارة الطاقة*). |
| `rdna4-compute=<0-7>` | مرحلة تهيئة الحوسبة (الافتراضي 7، مع بيئة التشغيل؛ 3: البرامج الثابتة لإدارة الطاقة وترددات العرض فقط؛ `0` معطّل). |
| `rdna4-gfx=0`, `rdna4-vm=0` | لا حلقة رسوميات؛ لا فضاء عناوين لكل عميل (كلاهما لازم لـ Metal). |
| `rdna4-pvgpu=1` | وحدة GPU شبه الافتراضية على البطاقة (بناءات `make PVGPU=1`): Metal وOpenGL وVulkan عبر MoltenVK (مع `rdna4-accel=0`). |
| `rdna4-pvgpu-disp=<0-7>` | أي الشاشات تتبع وحدة GPU شبه الافتراضية (الافتراضي 7: كلها؛ ويجري WindowServer التركيب على البطاقة). |
| `rdna4-pvgpu-delay=<s>` | نشر وحدة GPU شبه الافتراضية بعد هذا العدد من الثواني من بدء الإضافة (الافتراضي 5). |
| `rdna4-pvcursor=0` | لا مؤشر بالعتاد (يرسم WindowServer المؤشر في كل إطار). |
| `rdna4-pvgl=1` | تشغيل OpenGL على جهاز وحدة GPU شبه الافتراضية (معطّل افتراضياً: على سطح المكتب الأصلي يعمل OpenGL على المسرّع الخاص ببرنامج التشغيل، `rdna4-accelgl`). |
| `rdna4-pvmac2=1` | يُبلغ الجهاز شبه الافتراضي عن عائلة GPU من نوع Mac 2 ‏(Mac GPU family 2): WebGL في Safari (أما في Chrome فلا يعمل بعد). |
| `rdna4-pvscaled=0` | لا أوضاع مُحجَّمة أكبر من الشاشة. |
| `rdna4-pvfast=0` | كل حجم بمعدل التحديث الأقرب إلى 60 Hz، لا بأسرع معدل له. |
| `rdna4-linkup=1` | يُدرَّب رابط DisplayPort لشاشة الإقلاع حتى أكبر ما تدعمه الشاشة (HBR3) حين يحتاج إليه وضع ما، مثل 2560x1440 عند 200 و240 Hz؛ و`2`: كذلك رابط تركه البرنامج الثابت متدنيًا، عند بدء التشغيل (معطّل افتراضيًا). |
| `rdna4-qhd2=<1-3>` | شاشة DisplayPort ثانية بدقة 2560x1440 فوق 60 Hz: 1 حتى 144 Hz، و2 حتى 165 Hz، و3 حتى ما يحمله رابطها (معطّل افتراضيًا). |
| `rdna4-dmubload=0`, `rdna4-dcninit=0`, `rdna4-coldboot=1` | البرنامج الثابت للعرض الذي يحمّله البرنامج الثابت للبطاقة، لا الخاص بالـkext؛ ومحرك العرض كما تركه البرنامج الثابت، دون تشغيله من لا شيء؛ وإقلاع بارد حقيقي من بطاقة أُعيد ضبطها. |
| `rdna4-dispclk=<MHz>`, `rdna4-dcfclk=<MHz>`, `rdna4-uclk=<MHz>`, `rdna4-fclk=<MHz>` | الحدود الدنيا للترددات المطلوبة من البرامج الثابتة لإدارة الطاقة (`rdna4-dispclk=0`: تُترك الترددات كما هي، دون 4K). |
| `rdna4-vmshared=<0-2>`, `rdna4-hang=0` | مكان تشغيل مهام الحوسبة (2، الافتراضي: فضاءات عناوين من مجمّع، واحد لكل تطبيق؛ 1: طابورا نواة مشتركان وثمانية فضاءات عناوين)؛ وتعطيل التعافي من مهمة معلّقة. |
| `rdna4-trap=0` | بلا معالج مصائد للمظلِّلات: أي مظلِّل يقرأ أو يكتب ذاكرة ليست له، أو لا ينتهي أبدًا، يوقف حلقة الرسوميات حتى إعادة التشغيل. |
| `rdna4-client-policy=root` | عميل بيئة تشغيل الحوسبة لـ root فقط. افتراضياً يُتاح أيضاً للمستخدم المسجّل دخوله ولـ WindowServer (تطبيقات جهاز Metal الأصلي): فقط في فضاء عناوين GPU خاص به (`rdna4-vm=1`) ودون استدعاءات العرض والمستشعرات والطاقة. |
| `rdna4-nativews=0`, `rdna4-nativeheld=0` | مع وحدة GPU شبه الافتراضية: إضافة Metal من Apple لـ WindowServer (الافتراضي 3: إضافة برنامج التشغيل نفسه)؛ وأهداف الرسم في WindowServer غير محفوظة في VRAM. |
| `rdna4-cursor=1` | مؤشر بالعتاد دون وحدة GPU شبه الافتراضية (عبر برنامج تشغيل مخزن الإطارات من Apple). |
| `rdna4-trace=1` | تسجيل كل طلب يوجهه برنامج تشغيل مخزن الإطارات من Apple إلى برنامجنا. |
| `rdna4-gputimeline=1` | تسجيل وقت تشغيل كل إرسال رسومي وإرسال Vulkan (وأيضاً `sysctl debug.rdna4_gputimeline`؛ ويقرؤه `tools/rig/gpu-timeline.py`). |
| `rdna4-pcidiag=1` | تسجيل حالة PCI للبطاقة حول ارتباط (attach) برنامج التشغيل بها. |
| `-rdna4dbg` | تسجيل التصحيح من Lilu للإضافة (بناءات DEBUG من Lilu). |

خيارات التشخيص والتجارب (`rdna4-modedump`، `rdna4-dmubping`، `rdna4-dmubhist`، `rdna4-dmubver`، `rdna4-smuping`، `rdna4-ihdump`، `rdna4-ih`، `rdna4-pspdump`، `rdna4-dptrain`، `rdna4-wakediff`، `rdna4-clocks`، `rdna4-coldprobe`، `rdna4-lutbypass`، `rdna4-8bpc`، `rdna4-keepbpc`، `rdna4-pm`، `rdna4-sleeptest`، `rdna4-gfx*`، `rdna4-vm-*`، `rdna4-cursor*`، `rdna4-pvgpu-class`، `rdna4-pvgpu-match`، `rdna4-accelcensus`، `rdna4-dscboot`، `rdna4-flip`، `rdna4-vbl`، `rdna4-faultpage`، `rdna4-sleepkeep`، `rdna4-sleepabort`، `rdna4-steptrace`، `rdna4-ndrvdelay`، `rdna4-kextpoll`، `rdna4-jpegprobe`، `rdna4-vpanub`، `rdna4-vrambench`، `rdna4-vrrprobe`، `rdna4-nativeapps`، ...) موصوفة حيث تُستخدم في `src/` وفي `docs/` ‏([docs/index.md](../index.md)).

## آلية العمل

على بطاقة لا يوجد لها برنامج تشغيل في macOS، يشغّل macOS مخزن الإطارات الخاص بالبرنامج الثابت باستخدام `IONDRVFramebuffer` العام من Apple وبرنامج NDRV الخاص بالإقلاع، الذي لا يعرف إلا وضعاً واحداً ولا يعرف شيئاً عن الشاشة. وكل طلب يوجهه برنامج التشغيل هذا إلى NDRV الخاص به يمر عبر `IONDRVFramebuffer::doDriverIO`.

1. **الاعتراض (Hook)** ‏(`src/kext/common/plugin.cpp`): يعيد Lilu توجيه `doDriverIO`؛ فيجيب الـkext عن مخازن الإطارات على بطاقة Navi 48، وتجيب شيفرة Apple عن كل ما عداها. (لا يمكن تحميل kext مستقل من نوع `IOFramebuffer`: فإطار عمله يقع في مجموعة نواة النظام (system kernel collection)، بينما يحقن OpenCore في مجموعة الإقلاع، ويغلق Tahoe المجلد `/Library/Extensions` أمام امتدادات النواة الموقّعة توقيعاً مخصصاً.)
2. **الجهاز (Device)** ‏(`src/kext/display/device.cpp`): مسجلات BAR5، وVBIOS، واكتشاف IP، ومسار العرض الذي أضاءه البرنامج الثابت، وبيانات EDID للشاشات، وجدول الأوضاع.
3. **الإجابات** (`src/kext/display/ndrv.cpp`): يُجاب عن الأوضاع والتوقيتات وحالة الاتصال وEDID وطاقة العرض من حالة الـkext؛ وتحتفظ شيفرة Apple بجانب IOFramebuffer (تخزين الأوضاع مؤقتاً، ووحدة التحكم النصية (console)، وإدارة الطاقة).
4. **الشاشات**: تذهب عمليات تبديل الأوضاع، ومسارات العرض الإضافية، وتدريب الوصلة، والسكون إلى محرك العرض، ومعظمها عبر أوامر متحكم العرض الدقيق (DMUB)، كما يفعل `amdgpu` ‏(`src/kext/display/modeset.cpp`، `src/kext/display/pipe2/pipe2.cpp`، `src/kext/io/dp/dptrain.cpp`).
5. **الحوسبة** (`src/kext/compute/compute.cpp`، `src/kext/compute/runtime.cpp`): يحمّل PSP البرامج الثابتة، ثم تبدأ SMU ومحركات الرسوميات والحوسبة ومحركات النسخ وجداول صفحات GPU.
6. **مسار Metal** ‏(`make PVGPU=1`): افتراضياً ينشر الـkext مسرّعه الخاص (`src/kext/accel/rdna4accel.cpp`، `src/kext/accel/ioaccel_thunks.S`) ويسمّي حزمة برنامج تشغيل Metal الخاصة به لـ Metal، فيعمل عليه WindowServer والتطبيقات، مع إرسال تدفق الأوامر عبر بيئة تشغيل الـkext ‏(`src/kext/compute/n48nkext.cpp`) وترجمة المظللات من AIR بواسطة `air2amdgpu`. ومع `rdna4-accel=0 rdna4-pvgpu=1` يؤدي الـkext بدلاً من ذلك دور المضيف لـ `AppleParavirtGPU` من Apple ‏(`src/kext/pvgpu/pvgpu.cpp`)، مشغّلاً تدفق أوامره على البطاقة. وفي الحالتين يعرض محرك العرض في البطاقة الشاشات (`src/kext/pvgpu/pvscanout.hpp`).

ما تجده كل طبقة يُنشر في السجل (registry) ‏(`AtomBIOS,*`، `Discovery,*`، `Pipe,*`، `Modes,Count`، `VRAM,TotalMB`، ...)، ويمكن رؤيته بالأمر `ioreg`.

## بيئة تشغيل الحوسبة

مع `rdna4-compute=7` ينشر الـkext الخدمة `RDNA4ComputeService`، وتستطيع البرامج العاملة بصلاحيات root تشغيل نوى gfx1201 كما يبنيها clang ‏(`clang -target amdgcn-amd-amdhsa -mcpu=gfx1201`، ثم `ld.lld -shared`):

```sh
sudo rdna4-run info                   # المرحلة، الكومة (heap)، فضاء عناوين العميل
sudo rdna4-run selftest               # نوى مع LDS وحواجز (barriers)، والتحقق من كل نتيجة
sudo rdna4-run bench                  # النقل، عرض نطاق VRAM، وSGEMM وWMMA مقارنة بالمعالج المركزي
sudo rdna4-run sensors                # درجة الحرارة، القدرة، الترددات
sudo rdna4-run load k.hsaco my_kernel # تحميل كائن شيفرة، ووصف نواة
```

من لغة C، عبر `src/gpubundle/include/librdna4.h`:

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

تحصل النوى على وسائطها (kernargs)، وعلى ما يصل إلى 64 KiB من LDS لكل مجموعة عمل (work-group)، وما يصل إلى 16 KiB من ذاكرة scratch لكل مسار (lane)؛ أما النوى التي تطلب مؤشرات dispatch أو queue فتُرفض عند التحميل، مع ذكر السبب في سجل النواة.

## البناء

استنسخ المستودع مع الوحدات الفرعية (`git clone --recursive`، أو `git submodule update --init`؛ وهي في `lib/`).

```sh
tools/build/fetch-linux.sh      # مرة واحدة: أجزاء Linux التي يُبنى منها الـkext (lib/linux, sparse)
tools/build/fetch-firmware.sh   # مرة واحدة: البرامج الثابتة من AMD لتهيئة الحوسبة (مجموعتا الشريحتين)، إلى lib/linux-firmware/amdgpu/
make                            # الـkext والبرامج (x86_64، macOS 11 وما بعده)
make PVGPU=1                    # مسار Metal: برنامج تشغيل Metal الخاص افتراضياً (OpenGL، Vulkan عبر MoltenVK)، وشبه الافتراضي مع rdna4-pvgpu=1
make PVGPU=1 metal-helper       # مترجم المظللات له
make mesa && make vkcube        # RADV وvkcube من Khronos
make metal-driver               # AMDRadeonRDNA4MTLDriver.bundle: برنامج تشغيل Metal مع librdna4 وRADV والبرامج المساعدة
make package                    # AMDRadeonRDNA4-<version>.pkg و.dmg: الـkext والحزمة وخدماتها في مثبّت واحد
make package GADGET=0           # الشيء نفسه دون تطبيق شريط القوائم، الذي يحتاج إلى Xcode
make CONFIG=DEBUG               # دون تحسين، مع تعريف DEBUG
make test                       # اختبارات على المضيف: المحللات، وملفات EDID للاختبار، وخطط محركات العرض مقارنة بخطط Linux
make clean                      # ما بناه make (make distclean: كل Build/)
tools/build/amdxc64.sh          # اختياري: amdxc64.dll من Proton من lib/wine (sparse)، لـ FSR 4 في ألعاب D3D12 تحت Wine
```

تذهب النتائج إلى `Build/AMDRadeonRDNA4-<version>-<RELEASE|DEBUG>/` (الـkext، وحزمة برنامج التشغيل، و`bin/` مع البرامج)؛ ويطبع `make product-dir` هذا المجلد. يعمل `Makefile` مع GNU make 3.81 الذي يشحنه macOS ومع BSD make؛ و`AMDRadeonRDNA4.xcodeproj` واجهة أمامية له.

من دون Xcode، تكفي أدوات سطر الأوامر الخاصة به (Command Line Tools) لتنفيذ `make metal-driver` و`make package GADGET=0`: عندها يبني المصرّف الذي يوفره macOS للتطبيقات مكتبات Metal الخاصة بالحزمة (`tools/metal/metalc.m`). المكتبات المبنية بهذه الطريقة تحتاج إلى إصدار macOS الذي بُنيت عليه أو إصدار أحدث: استخدم Xcode لبناء ما سيثبّته الآخرون.

على **Linux / WSL**، مع سلسلة أدوات [osxcross](https://github.com/tpoechtrager/osxcross) مصنوعة من macOS SDK (يلزم ld64 من Apple لحزم امتدادات النواة): `tools/build/build-osxcross.sh`. ولا يحتاج `make test` إلا إلى clang.

## الاختبار في آلة افتراضية

بناءات `VMTEST=1` تتولى أيضاً `vmware-svga` في QEMU (دون عمل على المسجلات، مع EDID ثابت للاختبار، وتبديل الأوضاع يغيّر حجم شاشة الآلة الافتراضية)، لضيف [OSX-KVM](https://github.com/kholia/OSX-KVM):

```sh
tools/build/build-osxcross.sh VMTEST=1
tools/vm/vm-opencore.sh --kext "$(make -s product-dir VMTEST=1)"/AMDRadeonRDNA4.kext --lilu ~/kexts/Lilu.kext
```

يحتوي `emu/` على نموذج QEMU لبطاقة RX 9070 XT (هويتها في PCI، وBARs، وحالة المسجلات التي يتركها GOP، ومحركات حية لما يستطلعه الـkext، وبرنامج تشغيل GOP في ذاكرة option ROM الخاصة بها)، فيشغّل البناء المخصص للبطاقة الحقيقية مسارات شيفرته نفسها في الآلة الافتراضية: `tools/vm/emu-build.sh`، ثم `tools/vm/emu-boot.sh`. جهاز QEMU مرخّص بـ GPL-2.0-or-later وبرنامج تشغيل GOP بـ BSD-2-Clause-Patent؛ وبقية المستودع بـ BSD-3-Clause.

## التوثيق

ما يمثله كل مجلد وكل ملف مصدري: [docs/index.md](../index.md). ملاحظات التصميم والقياسات الخاصة بوحدة GPU شبه الافتراضية في `docs/m0-pvgpu.md` و`docs/m1-stream.md`، والخاصة ببرنامج تشغيل Metal الأصلي في `docs/native-metal-spike.md`.

## الأداء

قيست في 2026-12-27 بالإصدار 0.6.0 على بطاقة RX 9070 XT مع تفعيل Resizable BAR ومعالج Ryzen 7 9700X ونظام macOS Tahoe 26.6.2. كل رقم هو وسيط ثلاث مرات تشغيل.

**المرجع في اختبارات المشروع جهاز Mac بشريحة Apple M5** (معالج رسوميات بثماني أنوية، 16 GB، ‏macOS 26.5.2): تُشغَّل اختبارات Metal الموجودة في `test/` عليه أيضًا، وتُقارن نتائج البطاقة بنتائج برنامج تشغيل Apple نفسه. وتورد الجداول سرعته للمقارنة. الأولى بطاقة رسوميات مكتبية والثاني معالج رسوميات مدمج في المعالج، فالمقارنة بين الجهازين لا بين برنامجي التشغيل.

| الاختبار | RX 9070 XT | Apple M5 |
|---|---|---|
| الضرب مع الجمع بدقة FP32 | 40 TFLOPS | 3.0 TFLOPS |
| نواة تقرأ وتكتب مخازن بحجم 4 MiB | 3230 GB/s | 299 GB/s |
| نواة تقرأ وتكتب مخازن بحجم 256 MiB | 575 GB/s | 130 GB/s |
| نسخ مخازن بحجم 4 MiB | 2220 GB/s | 300 GB/s |
| نسخ مخازن بحجم 256 MiB | 574 GB/s | 133 GB/s |
| 1000 استدعاء رسم | 1.11 ms | 0.25 ms |
| 10000 استدعاء رسم | 11.2 ms | 0.77 ms |
| بناء بنية التسريع لـ131072 مثلثًا | 23 ms | 3.9 ms |
| أشعة نحو تلال من 131072 مثلثًا, من كاميرا | 6700 مليون/s | 3950 مليون/s |
| أشعة نحو تلال من 131072 مثلثًا, في اتجاهات عشوائية | 2080 مليون/s | 2650 مليون/s |
| أشعة نحو 131072 مثلثًا متناثرًا, من كاميرا | 878 مليون/s | 1570 مليون/s |
| أشعة نحو 131072 مثلثًا متناثرًا, في اتجاهات عشوائية | 514 مليون/s | 340 مليون/s |
| أشعة نحو 2000 نسخة من شبكة, من كاميرا | 1530 مليون/s | 1960 مليون/s |
| أشعة نحو 2000 نسخة من شبكة, في اتجاهات عشوائية | 721 مليون/s | 1040 مليون/s |

تحسب معدلات النقل البايتات المقروءة والمكتوبة معًا. ويتقدم M5 في استدعاءات الرسم وفي بناء بنى التسريع وفي أربعة من اختبارات الأشعة الستة.

| الألعاب على البطاقة | النتيجة |
|---|---|
| vkQuake (MoltenVK), `timedemo demo1`, 1920x1080 | 139.5 fps |
| vkQuake2, `timedemo` `demo1.dm2`, 5120x2880 | 247 fps |
| OpenMW RTX, ‏path tracing في Vulkan، ‏1920x1080، محسوبة بدقة 1280x720 | 118.0 fps |

| MLX: ضرب مصفوفتين | RX 9070 XT | Apple M5 |
|---|---|---|
| 1024x1024, FP32 | 14.1 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP32 | 25.4 TFLOPS | 2.8 TFLOPS |
| 4096x4096, FP32 | 28.0 TFLOPS | 2.8 TFLOPS |
| 1024x1024, FP16 | 29.7 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP16 | 84.9 TFLOPS | 2.9 TFLOPS |
| 4096x4096, FP16 | 124.1 TFLOPS | 3.1 TFLOPS |

شغّلت البطاقة MLX 0.34.0. وشغّل M5 الإصدار MLX 0.32.1 كما يبنيه Homebrew، دون النوى المخصصة للمسرّعات العصبية في M5؛ ولم يُقَس بناء يتضمنها. وحين تكون إحدى المصفوفتين أو كلتاهما منقولة، يعمل FP32 على البطاقة بسرعة 14 إلى 31 TFLOPS.

البرامج هي `test/metal-bench.m` و`test/ray-bench.m` و`test/mlx-matmul.cpp`.

## المشكلات المعروفة

### الشاشات والأوضاع

- على Tahoe، الشاشة التي لم تكن موصولة عند الإقلاع لا تعمل عند وصلها لاحقاً: أعد التشغيل وهي موصولة. (يُظهر `rdna4-accelbare=0` لـ WindowServer المنافذ غير المستخدمة كما قبل Tahoe، حيث يعمل ذلك؛ لم يُجرَّب على Tahoe.)
- لا تُحسب أوضاع DisplayPort السريعة دون DSC إلا لشاشة إقلاع موصولة بأول منفذ DisplayPort في البطاقة، حتى 3840x2160. أما على المنافذ الأخرى وفي الأوضاع الأعرض فتبقى الشاشة على وضع أبطأ ما لم يكن التوقيت في جدول الـkext نفسه. ويكفي فتح issue باسم الشاشة وأسطر `modes:` من السجل لإضافته.
- لا يعمل ضغط تدفق العرض (DSC، لأوضاع مثل 3840x2160 بتردد 120 و144 و240 Hz) إلا على شاشة إقلاع DisplayPort، على موصل DisplayPort الأول في البطاقة، مع وحدة تحكم OpenCore ‏(console) بحجم الوضع نفسه. وتكفي وحدة تحكم أصغر عندما تكون الشاشة هي الوحيدة الموصولة. وقد يغيب وضع 4K بتردد 240 Hz بوجود شاشة ثانية. ولا يعمل DSC على شاشة ثانية.
- لا تعمل الأوضاع الأكبر من وحدة تحكم OpenCore على شاشة إقلاع DisplayPort إلا عندما تكون الشاشة الوحيدة المتصلة. وتبقى شاشة إقلاع HDMI بحجم وحدة التحكم، ما عدا شاشة 4K خلف محوّل DP++ سلبي. وضبط `Resolution` في OpenCore على `Max` يجنّبك الأمرين.
- لا دعم لتقنية DisplayPort MST ‏(الشاشات الموصولة على التسلسل (daisy chain)، وموزّعات MST ومحطات الإرساء).
- لا دعم لـ HDMI 2.1 ‏(FRL): يتوقف HDMI عند 600 MHz، أي 3840x2160 بتردد 60 Hz.
- لا يعمل HDR إلا على شاشة إقلاع DisplayPort تدعم بيانات EDID فيها HDR10، وتُترك بيانات الإتقان (mastering data) للشاشة.
- لا صوت عبر HDMI.

### الرسوميات والحوسبة والفيديو

- تنفيذ الأوامر التي رمّزها مظلّل يجعل المعالج ينتظر البطاقة، مرة في كل تنفيذ. وينتظر كذلك مع الرسم بالتقسيم الفسيفسائي (tessellation) ما دامت البطاقة تكتب معاملاته.
- في الوضع شبه الافتراضي (`rdna4-accel=0 rdna4-pvgpu=1`) لا تتبع أشعة ولا كتل ذاكرة Metal ‏(heaps) ولا مخازن وسائط ولا مخازن أوامر غير مباشرة، و16 خامة كحد أقصى لكل مرحلة، لذا لا يعمل WebGL في Chrome. أما برنامج التشغيل الأصلي (الافتراضي) فيدعم كل ذلك.
- يحتاج OpenGL على البطاقة إلى مُصيِّر Tahoe 26.6.2؛ وعلى إصدارات Tahoe الأخرى يعمل OpenGL برمجياً.
- لا يمكن مقاطعة إطار قيد التشغيل: لا تنتقل البطاقة بين الأعمال الرسومية للتطبيقات إلا بين مهمة وأخرى، لذا قد تجعل لعبة ثقيلة سطح المكتب يتقطع. وعملية الرسم التي لا تنتهي تشغل البطاقة نحو ثانيتين، ثم تُنهى ويُبلَّغ تطبيقها.
- تُظهر نوافذ Chromium وElectron أحياناً مربعات بحجم 64 بكسل من صورة أقدم (المشكلة #114).
- قد يُسقط الفيديو في المتصفحات إطارات، وقد لوحظ ذلك مع شاشة واحدة (المشكلة #112)؛ وقد ساعد `rdna4-headvbl=1` صاحبَ البلاغ.
- لا يُفك ترميز تدفق VP9 أو AV1 يتغير حجمه بين الإطارات المفتاحية (تحجيم المرجع (reference scaling))، ولا الدقة الفائقة (super-resolution) في AV1. أما تغيير الحجم عند إطار مفتاحي فمتّبع.
- بروتوكول HDCP: لا يُشغَّل المحتوى المحمي (المشتريات والمستأجرات في تطبيق Apple TV، وتدفقات DRM في Safari). تُشفَّر الوصلة إلى شاشة DisplayPort باستخدام HDCP 2.2 أو 1.4 إذا كانت الشاشة تدعمه (يعطّل `rdna4-hdcp=0` ذلك؛ [docs/hdcp-plan.md](../hdcp-plan.md))، ولا يوجد HDCP عبر HDMI. ومن غير المرجح على أي حال أن يقبل FairPlay فك ترميز الفيديو الخاص ببرنامج التشغيل (المشكلة #109).

### الأجهزة والبطاقات

- يجب أن تكون البطاقة هي العرض الأساسي للبرنامج الثابت. فإذا كان GPU آخر هو الأساسي (معالج رسوميات مدمج من Intel مثلاً) لا تبدأ الحوسبة ولا Metal في برنامج التشغيل.
- يبقى تردد الذاكرة عند أعلى مستوياته، وهو ما يزيد استهلاك الطاقة في الخمول، ما دامت شاشة غير شاشة الإقلاع تعمل بدقة 4K، وما دام وضع شاشة الإقلاع أعلى من 600 MHz ‏(4K بتردد 144 Hz)، وفي الأوضاع التي تكون فترة الإخماد الرأسي فيها أقصر من 600 us ‏(معظم معدلات التحديث العالية، وكثير من أوضاع 60 Hz ذات الإخماد المختصر (reduced blanking)). ويُحرَّر أثناء سكون الشاشات.
- بطاقات Navi 44 ‏(RX 9060 XT وRX 9060) لم تعمل إلا على أجهزة مستخدمين. وعلى أحدها يتوقف WindowServer أثناء إعداد الشاشات (المشكلة #42).
- على RX 9070 GRE تحت Sequoia 15.8.3، يُغلَق تطبيق Weather.app فور فتحه (المشكلة #108).
- عند تمرير البطاقة إلى آلة افتراضية (Proxmox، VFIO)، قد تجمّد الجهاز المضيف إذا أُوقف macOS أو أُعيد تشغيله ثم بدأت الآلة الافتراضية من جديد (المشكلة #130).
- على بطاقة RX 9070 XT واحدة (Tahoe 26.7.5) لا يبدأ Metal عند تفعيل Resizable BAR، وتومض شاشة 4K عند تعطيله. السبب غير معروف بعد (المشكلة #201).

## الترخيص

يُنشر AMDRadeonRDNA4 بموجب ترخيص [BSD 3-Clause License](../../LICENSE)، حقوق النشر (c) 2026 Sunneva N. Mariu. ويحمل الإصدار المنشور أيضاً مكوّنات بتراخيصها الخاصة، ومنها البرامج الثابتة من AMD: وهي مدرجة في [docs/licenses.md](../licenses.md). جهاز QEMU في `emu/` مرخّص بـ GPL-2.0-or-later وبرنامج تشغيل GOP الخاص به بـ BSD-2-Clause-Patent؛ ولا يتضمن أي إصدار منشور أياً منهما.
