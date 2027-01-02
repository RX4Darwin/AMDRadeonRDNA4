<div align="center">

[English](../../README.md) | [Français](README.fr.md) | [Español](README.es.md) | [Português](README.pt-BR.md) | [Deutsch](README.de.md) | [Dansk](README.da.md) | [Svenska](README.sv.md) | [Íslenska](README.is.md) | [Polski](README.pl.md) | [Türkçe](README.tr.md) | [العربية](README.ar.md) | [فارسی](README.fa.md) | [हिन्दी](README.hi.md) | [Русский](README.ru.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [조선말](README.ko-KP.md)

# AMDRadeonRDNA4

macOS के लिए नेटिव RDNA 4 डिस्प्ले और ग्राफ़िक्स ड्राइवर

समर्थित कार्ड:

Radeon RX 9060 | Radeon RX 9060 XT | Radeon RX 9070 | Radeon RX 9070 XT | Radeon RX 9070 GRE | Radeon AI PRO R9700

[![CI](https://img.shields.io/github/actions/workflow/status/RX4Darwin/AMDRadeonRDNA4/ci.yml?branch=next&label=CI)](https://github.com/RX4Darwin/AMDRadeonRDNA4/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/RX4Darwin/AMDRadeonRDNA4?color=yellow)](../../LICENSE)
[![Arch](https://img.shields.io/badge/arch-x86__64-blue)](#समर्थित-कार्ड)
[![GPU](https://img.shields.io/badge/GPU-AMD%20Radeon%20RDNA4-red?logo=amd&logoColor=white)](#समर्थित-कार्ड)
[![OS](https://img.shields.io/badge/OS-macOS-grey?logo=apple&logoColor=white)](#macos-संस्करण)
[![Issues](https://img.shields.io/github/issues/RX4Darwin/AMDRadeonRDNA4?color=yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/issues)
[![PRs](https://img.shields.io/badge/PRs-welcome-yellow)](https://github.com/RX4Darwin/AMDRadeonRDNA4/pulls)
[![Release](https://img.shields.io/github/v/release/RX4Darwin/AMDRadeonRDNA4?color=orange)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases/latest)
[![Contributors](https://img.shields.io/github/contributors/RX4Darwin/AMDRadeonRDNA4?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/graphs/contributors)
[![Downloads](https://img.shields.io/github/downloads/RX4Darwin/AMDRadeonRDNA4/total?color=green)](https://github.com/RX4Darwin/AMDRadeonRDNA4/releases)
[![Stars](https://img.shields.io/github/stars/RX4Darwin/AMDRadeonRDNA4?style=flat)](https://github.com/RX4Darwin/AMDRadeonRDNA4/stargazers)

![इस Mac का परिचय: macOS Tahoe 26.6.2 पर AMD Radeon RX 9070 XT 16 GB](../images/about-this-mac.webp)

</div>

> यह एक अनुवाद है। अंग्रेज़ी [README](../../README.md) ही आधिकारिक संस्करण है।

x86_64 Hackintosh पर AMD Radeon **RDNA 4** ग्राफ़िक्स कार्ड (Navi 48: RX 9070 XT, RX 9070, RX 9070 GRE, Radeon AI PRO R9700;
Navi 44: RX 9060 XT, RX 9060) के लिए macOS ड्राइवर। यह एक **Lilu प्लगइन** है, जिसे OpenCore इंजेक्ट करता है और जो
MacKernelSDK के साथ बिल्ड होता है; Apple Silicon और Linux/WSL पर इसका क्रॉस-कंपाइल हो जाता है।

macOS में RDNA 3 या RDNA 4 का कोई ड्राइवर नहीं है: Apple का AMD सपोर्ट RDNA 2 पर ख़त्म हो जाता है, और RDNA 2 ड्राइवर को spoof करके
Navi 48 पर नहीं चलाया जा सकता (उसकी कमांड स्ट्रीम दूसरे आर्किटेक्चर की हैं)। AMDRadeonRDNA4 कार्ड को ख़ुद चलाता है:

- **डिस्प्ले**: DisplayPort और HDMI पर अधिकतम चार, मॉनिटर के मोड के साथ, मोड स्विचिंग, हॉट-प्लग,
  डिस्प्ले स्लीप और सिस्टम स्लीप। डिस्प्ले कंट्रोलर (DCN 4.01) को kext प्रोग्राम करता है, `amdgpu` के
  डिस्प्ले कोर के अनुसार।
- डेस्कटॉप और ऐप के लिए **Metal, OpenGL और Vulkan**: ड्राइवर कार्ड के लिए अपना Metal ड्राइवर साथ लाता है, जो उसके
  अपने ऐक्सेलरेटर पर चलता है, इसलिए WindowServer कार्ड पर कंपोज़िट करता है और Metal, OpenGL और Vulkan ऐप (MoltenVK के ज़रिए) उसी पर
  ड्रॉ करते हैं — डिफ़ॉल्ट रूप से, बिना किसी वर्चुअल GPU के (`make PVGPU=1` से बिल्ड करें)। macOS का पैरावर्चुअल GPU ड्राइवर
  विकल्प के तौर पर रखा गया है (`rdna4-accel=0 rdna4-pvgpu=1`)।
- **कंप्यूट**: GFX12 कमांड प्रोसेसर, उसकी रिंग, मेमोरी मैनेजमेंट और gfx1201 कर्नेल के लिए एक कंप्यूट रनटाइम,
  सब शुरू से लिखे गए।

संस्करण और हर एक में क्या बदला, यह [CHANGELOG.md](../../CHANGELOG.md) में है; ब्रांच, संस्करण संख्याएँ और रिलीज़
[CONTRIBUTING.md](../../CONTRIBUTING.md) में। अक्टूबर 2026 तक ड्राइवर का नाम RDNA4FB था, और पुरानी लॉग फ़ाइलों में वही
नाम है।

## समर्थित कार्ड

| कार्ड | चिप | PCI ID (revision) | स्थिति |
|---|---|---|---|
| <sub>Radeon RX 9070 XT</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC0`)</sub> | <sub>**समर्थित।** इसी कार्ड पर सब कुछ डेवलप और टेस्ट होता है।</sub> |
| <sub>Radeon RX 9070</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC3`)</sub> | <sub>**समर्थित, यूज़र चला रहे हैं।** ड्राइवर के अपने ऐक्सेलरेटर पर डेस्कटॉप, Metal और OpenGL के साथ: Sequoia 15.8.2, तीन 4K डिस्प्ले के साथ (एक योगदानकर्ता, PR 45, 61, 119, 125), Tahoe 26.7.3, दो DisplayPort डिस्प्ले और 240 Hz पर एक 5K डिस्प्ले के साथ (issue #106, #124)।</sub> |
| <sub>Radeon RX 9070 GRE</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7550` (`0xC2`)</sub> | <sub>**समर्थित, यूज़र चला रहे हैं।** revision `0xC2` वाले कार्ड पर Tahoe 26.7.2 में 0.4.0 से डेस्कटॉप Metal के साथ कार्ड पर कंपोज़िट होता है (issue #10); Sequoia 15.8.3 में ऐक्सेलरेटेड डेस्कटॉप 0.5.4 पर चलता है, जहाँ Weather.app एक Metal Performance Shaders कर्नेल कंपाइल करते समय abort हो जाता है (issue #108, खुला है)। इसकी 48 कंप्यूट यूनिट रिपोर्ट होती हैं।</sub> |
| <sub>Radeon AI PRO R9700</sub> | <sub>Navi 48 (gfx1201)</sub> | <sub>`1002:7551`</sub> | <sub>**समर्थित, एक योगदानकर्ता चला रहे हैं।** Proxmox VM में Sequoia 15.8.1 को पासथ्रू किया गया: 3440x1440 पर ड्राइवर के अपने ऐक्सेलरेटर पर डेस्कटॉप, Metal गेम, मोड स्विच और बूट डिस्प्ले अपने ख़ुद के रिफ़्रेश रेट पर (PR 46-49, 55, 56)। छोटे vertical blank के लिए मेमोरी क्लॉक को रोके रखना और VM के लिए GFXOFF गार्ड PR 54 (खुला है) में हैं। बिना VM के, सीधे हार्डवेयर पर अभी नहीं चलाया गया।</sub> |
| <sub>Radeon RX 9060 XT</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590` (`0xC0`)</sub> | <sub>**प्रायोगिक: केवल यूज़र ने चलाया है।** एक RX 9060 XT 8 GB पर (Tahoe 26.6.2, दो HDMI डिस्प्ले, issue #34) पूरा bring-up चलता है और WindowServer कार्ड पर कंपोज़िट करता है: Liquid Glass, Metal, 144 और 240 Hz पर HDMI। Intel iGPU वाली मशीन में एक RX 9060 XT 16 GB पर (Tahoe 26.7.2, issue #42) bring-up पूरा हो जाता है, लेकिन डिस्प्ले सेट अप करते समय WindowServer abort हो जाता है (खुला है)। एक और यूज़र का RX 9060 XT, DisplayPort पर MSI MP243X को 75 और 100 Hz पर चलाता है (Tahoe 26.7.4, issue #127)। एक और RX 9060 XT 16 GB 0.5.11 के साथ ऐक्सेलरेशन पर चलता है (issue #162)। kext में कार्ड का अपना फ़र्मवेयर सेट है (PSP 14.0.2, SMU 14.0.2, SDMA 7.0.0, GC 12.0.0), जिसे कार्ड के बताए GC संस्करण से चुना जाता है। Linux में एक RX 9060 XT 16 GB पर मापा गया: RX 9070 XT जैसे ही रजिस्टर बेस और `GB_ADDR_CONFIG`, 2 शेडर इंजन और 32 कंप्यूट यूनिट, इसके VBIOS के डिस्प्ले पाथ (दो DisplayPort, एक HDMI) होस्ट टेस्ट से पार्स हुए, और kext की ट्राएंगल और कलर-ट्राएंगल स्ट्रीम सही ड्रॉ होती हैं; उस कार्ड के VBIOS और फ़र्मवेयर के साथ kext एम्युलेटर में bring-up के हर स्टेज से भी गुज़रता है (PR 17)। kext को यहाँ किसी Navi 44 कार्ड पर नहीं चलाया गया है।</sub> |
| <sub>Radeon RX 9060</sub> | <sub>Navi 44 (gfx1200)</sub> | <sub>`1002:7590`</sub> | <sub>RX 9060 XT जैसा, टेस्ट नहीं किया गया; फ़िलहाल इसका नाम और गिनती RX 9060 XT (32 कंप्यूट यूनिट) की ही दिखाई जाती है।</sub> |

कार्डों के बीच जो कुछ भी अलग है (VRAM का आकार, शेडर इंजन, डिस्प्ले पाथ, कंप्यूट पूल की जगह), वह मान नहीं लिया जाता,
कार्ड से पढ़ा जाता है (`src/kext/amdgpu/sku.hpp` में केवल नाम और कंप्यूट यूनिट की संख्याएँ हैं)। जब `lib/linux-firmware/amdgpu/` में दोनों सेट हों, तो एक ही kext में
दोनों चिप का फ़र्मवेयर होता है (`tools/build/fetch-firmware.sh` दोनों लाता है); जिस कार्ड का सेट बिल्ड में
नहीं है, वह फ़र्मवेयर स्टेज पर रुक जाता है और संदेश में यही बताया जाता है।

Linux में एक RX 9060 XT पर डिस्प्ले इंजन के रजिस्टर एक के बाद एक पढ़ने से (`tools/linux/linux-capture.sh`)
मशीन `ODM_MEM_PWR_CTRL2` पर फ़्रीज़ हो गई; kext इसे कभी नहीं पढ़ता, और विवरण `docs/emu-linux.md` में है।

## macOS संस्करण

| macOS | स्थिति |
|---|---|
| <sub>macOS 27 (x86_64 कर्नेल, जैसे Liberator)</sub> | <sub>**अभी नहीं चलाया गया**। kext Darwin 26 स्वीकार करता है; जब तक कोई Lilu रिलीज़ इसे सपोर्ट नहीं करती, वहाँ ख़ुद Lilu को `-lilubetaall` चाहिए।</sub> |
| <sub>**Tahoe 26.6.2**</sub> | <sub>**टेस्ट किया गया**: मुख्य टेस्ट सिस्टम। *फ़ीचर* में लिखी हर चीज़ यहाँ चलती है, Metal, OpenGL और Vulkan समेत।</sub> |
| <sub>Tahoe 26.7.2 - 26.7.5</sub> | <sub>**यूज़र ने रिपोर्ट किया**: ड्राइवर के ऐक्सेलरेटर पर डेस्कटॉप, RX 9070 XT कार्डों पर (26.7.3, issue #23 और #40 और एक योगदानकर्ता के PR), एक RX 9070 पर (26.7.3, issue #106 और #124), एक RX 9070 GRE पर (26.7.2, issue #10); एक RX 9060 XT के डिस्प्ले (26.7.4, issue #127) और bring-up (26.7.2, issue #42)। यहाँ नहीं चलाया गया।</sub> |
| <sub>Tahoe 26.0 - 26.6.1, 26.8 और बाद के</sub> | <sub>**टेस्टिंग की ज़रूरत है।** डिस्प्ले और कंप्यूट को 26.6.2 की तरह चलना चाहिए। कार्ड पर OpenGL के लिए Tahoe 26.6.2 का रेंडरर चाहिए (लोड होते समय kext उसे पैच करता है; कोई भी दूसरा संस्करण सॉफ़्टवेयर में रहता है), और ड्राइवर का IOSurface लुकअप 26.6.2 के IOSurface की अंदरूनी संरचना पर आधारित है।</sub> |
| <sub>**Sequoia 15.8.2**</sub> | <sub>एक योगदानकर्ता (Jan Claußen) ने RX 9070 पर **टेस्ट किया**: तीन 4K डिस्प्ले (दो पैसिव DP++ अडैप्टर के पीछे) के साथ ड्राइवर के अपने ऐक्सेलरेटर पर डेस्कटॉप, हॉट-प्लग, और ड्राइवर के Metal डिवाइस पर OpenGL विंडो (kitty); GL ऐप (Mixxx) के लिए फ़्रेम पेसिंग, वीडियो वॉलपेपर और हार्डवेयर वीडियो (PR 45)। उस मशीन पर सिस्टम स्लीप इस्तेमाल लायक़ नहीं है (`rdna4-syssleep=0`)।</sub> |
| <sub>Sequoia 15.8.1, 15.8.3</sub> | <sub>**यूज़र ने रिपोर्ट किया**: Proxmox VM में 15.8.1 को पासथ्रू किया गया एक AI PRO R9700 (एक योगदानकर्ता, PR 46-49, 54-56) और 15.8.3 पर एक RX 9070 GRE (issue #108), दोनों में डेस्कटॉप ड्राइवर के ऐक्सेलरेटर पर। यहाँ नहीं चलाया गया।</sub> |
| <sub>Sequoia 15.0 - 15.7</sub> | <sub>**टेस्टिंग की ज़रूरत है।**</sub> |
| <sub>Sonoma 14, Ventura 13, Monterey 12</sub> | <sub>**टेस्टिंग की ज़रूरत है।** kext macOS 11 और बाद के लिए बिल्ड होता है, लेकिन इन पर इसका कुछ भी चलाया नहीं गया है।</sub> |
| <sub>**Big Sur 11.6.6 / 11.7.10**</sub> | <sub>डिस्प्ले (दो डिस्प्ले, मोड स्विचिंग, हॉट-प्लग, डिस्प्ले स्लीप) और कंप्यूट के लिए अक्टूबर 2026 तक **टेस्ट किया गया**। Metal और ड्राइवर का ऐक्सेलरेटर इस पर कभी नहीं चलाए गए।</sub> |

macOS 26 पर Lilu **1.7.1 या नया** चाहिए (पुराना Lilu वहाँ ख़ुद को बंद कर लेता है)।

## फ़ीचर

### डिस्प्ले

- फ़र्मवेयर (GOP) ने जो डिस्प्ले चालू किया था, उसे बिना फ़्लैश या रीसेट के टेकओवर किया जाता है: उसका EDID DisplayPort AUX या
  HDMI DDC से पढ़ा जाता है, उसके मोड macOS को दिए जाते हैं, और मॉनिटर का नाम सिस्टम सेटिंग में दिखता है।
- DisplayPort और HDMI पर **मोड स्विचिंग**, मॉनिटर के EDID मोड से: HDMI 600 MHz तक (HDMI 2.0, scrambled, ऐसे मॉनिटर के लिए जो SCDC
  बताता हो), DisplayPort में फ़र्मवेयर ने जितना ट्रेन किया था उससे ऊपर के मोड के लिए kext लिंक को फिर से ट्रेन करता है (2560x1440,
  144 Hz पर; 3840x2160, 60 Hz पर)। ऊँचे रिफ़्रेश रेट (1920x1080, 120 और 144 Hz पर)। कार्ड के पहले DisplayPort कनेक्टर पर लगे बूट
  डिस्प्ले के लिए kext डिस्प्ले इंजन की टाइमिंग ख़ुद निकालता है, 3840x2160 और 1080 MHz पिक्सेल क्लॉक तक के किसी भी मोड के लिए।
- **कई डिस्प्ले**: बूट डिस्प्ले के अलावा अधिकतम तीन (`rdna4-heads`), एक साथ दो टेस्ट किए गए। अतिरिक्त pipe को kext ख़ुद
  चालू करता है, Linux के अपने DCN 4.01 कोड से जनरेट किए गए रजिस्टर सीक्वेंस से: दोनों में से किसी भी HDMI कनेक्टर पर HDMI,
  kext की अपनी लिंक ट्रेनिंग के साथ DisplayPort (`rdna4-head2dp=1`), पैसिव DP++ अडैप्टर के पीछे HDMI मॉनिटर।
- दूसरे डिस्प्ले का **हॉट-प्लग**: निकालने पर वह macOS में ऑफ़लाइन हो जाता है, लगाने पर फिर चालू हो जाता है, तब भी जब
  उसे दूसरे HDMI कनेक्टर में लगाया जाए। Tahoe पर डिस्प्ले बूट के समय कनेक्ट होना चाहिए ([ज्ञात समस्याएँ](#ज्ञात-समस्याएँ))।
- **HiDPI और स्केल्ड मोड**, मॉनिटर से बड़े भी (4K मॉनिटर पर "2560x1440 जैसा दिखता है"), कार्ड पर स्केल किए जाते हैं।
- हर डिस्प्ले पर **हार्डवेयर कर्सर**, HiDPI समेत (तब पॉइंटर हिलने पर WindowServer कुछ भी दोबारा ड्रॉ नहीं करता)।
- **वेरिएबल रिफ़्रेश (FreeSync)** उन DisplayPort मॉनिटर पर जो इसे लेते हैं (टेस्ट मशीन के दोनों पर 48-144 Hz), मॉनिटर के सबसे ऊँचे
  रिफ़्रेश रेट पर, HDR चालू होने पर भी।
- **HDR** ऐसे DisplayPort बूट डिस्प्ले पर जिसका EDID HDR10 लेता हो: macOS इसे "डिस्प्ले" सेटिंग में दिखाता है, और मॉनिटर को HDR
  मेटाडेटा (PQ) और 10 बिट प्रति कंपोनेंट पर BT.2020 मिलता है, HiDPI "जैसा दिखता है" आकारों में भी (60 Hz और मॉनिटर के सबसे ऊँचे
  रिफ़्रेश पर: दोगुने आकार में ड्रॉ करके छोटा किया जाता है, शार्प)। मॉनिटर के 4K से छोटे आकार में HDR उसी रिफ़्रेश वाले
  4K मोड पर चलता है और बड़ा करके स्केल किया जाता है (थोड़ा सॉफ़्ट)।
- **DisplayPort पर ऑडियो**: हर DisplayPort डिस्प्ले एक साउंड आउटपुट है, जो उसके अपने EDID से, Apple के अपने
  GPU-ऑडियो ड्राइवर के ज़रिए सेट अप होता है।
- **डिस्प्ले स्लीप और सिस्टम स्लीप**: डिस्प्ले स्लीप में जाते और जागते हैं; सिस्टम स्लीप में जाता है और जागता है, और कोई की दबाने के
  एक-दो सेकंड बाद डेस्कटॉप हर डिस्प्ले पर वापस आ जाता है (पावर जाने के बाद कार्ड को बिलकुल शुरू से फिर
  चालू किया जाता है)।
- **कोल्ड स्टार्ट**: डिस्प्ले इंजन को kext के अपने डिस्प्ले फ़र्मवेयर के साथ शुरू करके बिलकुल शुरू से चालू किया जा सकता है,
  कार्ड के रीसेट के बाद भी (`rdna4-dmubload`, `rdna4-dcninit`, `rdna4-coldboot`)।

### Metal

ड्राइवर के पास कार्ड के लिए अपना Metal ड्राइवर है: एक Metal प्लग-इन (`AMDRadeonRDNA4MTLDriver.bundle`) जिसे Apple का
Metal.framework लोड करता है और जो ड्राइवर के अपने ऐक्सेलरेटर और कमांड सबमिशन पर चलता है — नेटिव Metal, कोई वर्चुअल GPU नहीं।
WindowServer और ऐप इसे डिफ़ॉल्ट रूप से इस्तेमाल करते हैं (`src/kext/common/trial.cpp`; `rdna4-accel`, `rdna4-nativews`)। शेडर Apple के
AIR के रूप में आते हैं और एक हेल्पर (`src/gpubundle/helpers/air2amdgpu/air2amdgpu.cpp`, LLVM) उन्हें gfx1201 में ट्रांसलेट करता है।

- डेस्कटॉप: WindowServer कार्ड पर कंपोज़िट करता है और कार्ड का डिस्प्ले इंजन उसे स्कैन आउट करता है। लॉगइन विंडो,
  Dock, धुंधले ग्लास वाला Liquid Glass, ऐप की विंडो, ऐनिमेटेड वॉलपेपर।
- कंप्यूट (इनडायरेक्ट डिस्पैच भी) और blit; हर तरह के ड्रॉ (indexed, instanced, indirect, primitive restart), वर्टेक्स
  डिस्क्रिप्टर (डायनेमिक stride भी), अधिकतम आठ कलर अटैचमेंट, ब्लेंडिंग (dual-source ब्लेंडिंग भी), डेप्थ और स्टेंसिल
  टेस्ट, 2x, 4x और 8x मल्टीसैंपलिंग, sRGB, mip लेवल वाले टेक्सचर, टेक्सचर व्यू और ऐरे, 3D टेक्सचर, IOSurface।
- **रे ट्रेसिंग**: ऐक्सेलरेशन स्ट्रक्चर (त्रिभुज, बाउंडिंग बॉक्स, वक्र और instance), शेडर में ray query और इंटरसेक्शन फ़ंक्शन,
  कार्ड के रे ऐक्सेलरेटर पर — MetalQuake की रे-ट्रेस्ड शैडो।
- 3D गेम: MetalQuake 4K डिस्प्ले पर HDR में, लगभग 160 फ़्रेम प्रति सेकंड।
- mesh और object शेडर, tessellation, फ़ंक्शन पॉइंटर, डायनैमिक लाइब्रेरी, binary archive, इनडायरेक्ट कमांड बफ़र (CPU या
  शेडर से एन्कोड किए गए), occlusion query, raster order group, placement heap, 8x MSAA, BC-कंप्रेस्ड टेक्सचर और GPU
  टाइमस्टैम्प।
- Safari और Chrome में WebGL (Safari की सैंडबॉक्स्ड GPU प्रोसेस को बंडल लोड करने की अनुमति `rdna4-webkitgpu` देता है, जो
  डिफ़ॉल्ट रूप से चालू है)।
- `tools/metal/m1/mtlprobe.m` इसकी जाँच करता है (`mtlprobe all`)।

**Apple का पैरावर्चुअल GPU** (0.4.0 से पहले का डिफ़ॉल्ट; अब `rdna4-accel=0 rdna4-pvgpu=1`) विकल्प के तौर पर रखा गया है:
macOS अपनी वर्चुअल मशीनों के पैरावर्चुअल GPU के लिए एक Metal ड्राइवर (`AppleParavirtGPU`) के साथ आता है, और `make PVGPU=1` के साथ
kext कार्ड पर उसके होस्ट की भूमिका निभाता है (`src/kext/pvgpu/pvgpu.cpp`) और Apple की कमांड स्ट्रीम को RX 9070 पर चलाता है। इसमें रे
ट्रेसिंग, Metal heap, आर्ग्युमेंट बफ़र या इनडायरेक्ट कमांड बफ़र नहीं हैं, और यह शेडर को प्रति स्टेज अधिकतम 16 टेक्सचर देता है, इसलिए
कुछ ऐप (Dawn के ज़रिए Chrome का WebGL) इस पर नहीं चलते।

### OpenGL

macOS का OpenGL 4.1, Metal पर चलता है (`AppleMetalOpenGLRenderer`), और इस तरह ड्राइवर के Metal डिवाइस के ज़रिए कार्ड पर
(`rdna4-accelgl`, डिफ़ॉल्ट रूप से चालू), इसलिए OpenGL प्रोग्राम बिना किसी बदलाव के कार्ड पर ड्रॉ करते हैं: kitty, Mixxx, Sublime Text। केवल Tahoe
26.6.2 का रेंडरर (लोड होते समय kext उसे पैच करता है)।

### Vulkan

- Metal पर **MoltenVK के ज़रिए**: Vulkan ऐप और गेम वैसे ही चलते हैं जैसे किसी भी Mac पर। ड्राइवर के अपने Metal डिवाइस
  में Metal आर्ग्युमेंट बफ़र हैं, इसलिए MoltenVK उस पर बिना बदलाव के चलता है; Apple के पैरावर्चुअल ड्राइवर पर (जिसमें ये
  नहीं हैं) `src/gpubundle/vulkan/moltenvk/install.sh` (हर यूज़र के लिए एक बार) इन्हें बंद कर देता है।
- **RADV**, Mesa का Vulkan ड्राइवर, macOS के लिए बिल्ड किया गया (`make mesa`, `src/gpubundle/vulkan/`): Metal के बिना
  कार्ड पर Vulkan, विंडो में (`VK_EXT_metal_surface`), एक साथ अधिकतम छह प्रोग्राम। Khronos का लोडर इस्तेमाल करने वाले
  प्रोग्राम इसे ड्राइवर बंडल के manifest से ढूँढ लेते हैं (नीचे); `src/gpubundle/vulkan/radv-app.sh` MoltenVK के लिए
  बिल्ड किए गए ऐप की एक कॉपी बनाता है जो RADV पर चलती है।

### वीडियो

कार्ड का वीडियो इंजन (VCN 5.0) और JPEG डिकोडर, RADV के Vulkan Video के ज़रिए:

- **macOS के अपने वीडियो के लिए डिकोडिंग** (VideoToolbox: QuickTime Player, Safari, "तस्वीरें" के प्रीव्यू): H.264, HEVC (Main, Main
  10, HEIC इमेज), VP9 (8 और 10 बिट) और AV1 (8 और 10 बिट), 4K तक, और motion JPEG।
- **एन्कोडिंग** VideoToolbox के अपने हार्डवेयर एन्कोडर ("Apple H.264 (HW)", "Apple HEVC (HW)") और ड्राइवर के अपने
  AV1 एन्कोडर (8-bit 4:2:0, 1080p पर लगभग 500 fps) के ज़रिए, इसलिए AVFoundation एक्सपोर्ट और हार्डवेयर एन्कोडिंग माँगने वाले ऐप
  कार्ड का इस्तेमाल करते हैं। स्क्रीन रिकॉर्डिंग (स्क्रीनशॉट टूलबार, QuickTime, `screencapture -v`) भी कार्ड पर एन्कोड होती हैं।
- `ffmpeg -hwaccel vulkan` RADV के ज़रिए कार्ड पर डिकोड और एन्कोड करता है।

डिफ़ॉल्ट रूप से चालू; `rdna4-vcn=0` वीडियो इंजन को बंद छोड़ देता है, `rdna4-gva=0` macOS के अपने वीडियो को सॉफ़्टवेयर में रखता है। विवरण `docs/vcn-plan.md` और
`docs/jpeg-plan.md` में है।

### अपस्केलिंग और गेम सेटिंग

- कार्ड पर **MetalFX**: इसका spatial अपस्केलर AMD FSR 1 के रूप में और temporal अपस्केलर AMD FSR 3.1 के रूप में (Quake II और
  MetalQuake की MetalFX सेटिंग)।
- [RDNA4 Gadget](#rdna4-gadget) के Tweaks टैब में: **Super Resolution** (स्क्रीन के आकार से नीचे ड्रॉ होने वाले गेम के लिए FSR 1, रेंडर स्केल के साथ),
  **Anti-Lag** (Anti-Lag 2, उन Vulkan गेम के लिए जिनमें यह बिल्ट-इन है)।

### शेड्यूलिंग

हर ऐप का ग्राफ़िक्स काम उसकी अपनी हार्डवेयर queue में जाता है, जिसे कार्ड का MES फ़र्मवेयर शेड्यूल करता है (`rdna4-mes`, डिफ़ॉल्ट रूप से
चालू; `rdna4-mes=0` पहले की तरह हर ऐप को एक ही ग्राफ़िक्स रिंग पर रखता है)। WindowServer की queue छोटी रखी जाती है
(`rdna4-mesdepth=1`), ताकि ऐप का फ़्रेम WindowServer के कई फ़्रेम के पीछे इंतज़ार न करे। एक Vulkan (RADV) ऐप ग्राफ़िक्स रिंग पर एक बार में केवल एक
सबमिशन रखता है (`rdna4-n48ndepth=1`), ताकि डेस्कटॉप किसी गेम की queue के पीछे इंतज़ार न करे; `sudo
sysctl debug.rdna4_n48nmes=1` (या `rdna4-n48nmes`) इसके बजाय Vulkan ऐप को उनकी अपनी MES queue देता है, टेस्ट के तौर पर।
`tools/rig/gpu-timeline.py` रिकॉर्ड करता है कि कार्ड पर क्या और कब चला।

### कंप्यूट

`rdna4-run` और `librdna4` root के रूप में चलाए गए प्रोग्राम से कार्ड पर gfx1201 कर्नेल (जैसे clang उन्हें बिल्ड करता है) चलाते
हैं: VRAM में बफ़र, DMA ट्रांसफ़र, 3-D डिस्पैच, हर क्लाइंट अपने अलग ऐड्रेस स्पेस में। SGEMM 10-12 TFLOPS पर, मैट्रिक्स यूनिट
(WMMA) FP16 में 99 TFLOPS पर। नीचे *कंप्यूट रनटाइम* देखें।

### मशीन लर्निंग (MLX)

**प्रायोगिक, 0.5.10 से।** Apple का [MLX](https://github.com/ml-explore/mlx), जिसे Metal बैकएंड चालू करके x86_64 के लिए बनाया गया
हो (उसकी `CMakeLists.txt` की एक लाइन), ड्राइवर के Metal डिवाइस पर चलता है। `test/mlx-ops.cpp` जिन 72 ऑपरेशन की जाँच करता है, वे
सभी सही नतीजे देते हैं, और रैंडम नंबर (`mx.random`) काम करते हैं। 4096x4096 मैट्रिक्स गुणा FP32 में लगभग 28 TFLOPS पर और कार्ड की
मैट्रिक्स यूनिट पर FP16 में 124 TFLOPS पर चलता है।

BF16 भी मैट्रिक्स यूनिट का इस्तेमाल करता है, और जाँचे गए ऑपरेशन में क्वांटाइज़्ड मैट्रिक्स गुणा भी शामिल हैं। अब तक सिर्फ़
अलग-अलग ऑपरेशन जाँचे गए हैं, भाषा मॉडल जैसा कोई पूरा मॉडल नहीं।

### पावर

- पावर-मैनेजमेंट फ़र्मवेयर अपने फ़ीचर चलाता है: ग्राफ़िक्स क्लॉक लोड के हिसाब से चलता है (लोड में 3.2 GHz, idle में लगभग
  250 MHz), डिस्प्ले क्लॉक उतने पर रखे जाते हैं जितने की डिस्प्ले को ज़रूरत है।
- सेंसर: तापमान, पावर, क्लॉक और activity (`rdna4-run sensors`), ऐक्सेलरेटर के `PerformanceStatistics` में भी, उन्हीं
  key के तहत जो Apple के AMD ड्राइवर इस्तेमाल करते हैं, इसलिए ऐक्टिविटी मॉनिटर की GPU हिस्ट्री, AMD Power Gadget और iStat इन्हें पढ़ते हैं।
- **GFXOFF**: ग्राफ़िक्स ब्लॉक 100 ms तक idle रहने पर पावर डाउन हो जाता है (स्क्रीन स्थिर होने पर लगभग 3 W कम;
  `rdna4-gfxoff=0` इसे बंद करता है), तब भी जब MES ऐप की queue शेड्यूल करता है (`sudo sysctl debug.rdna4_mesgfxoff=0` उस
  स्थिति में ब्लॉक को चालू रखता है)। जब कोई ऐप (WindowServer नहीं) काम करता है, तब यह चालू रहता है: ड्रॉ के बाद 250 ms और कंप्यूट डिस्पैच के बाद 2 s तक
  (`debug.rdna4_gfxoff_gfx_ms`, `debug.rdna4_gfxoff_ms`), और कंप्यूट का काम पावर-मैनेजमेंट फ़र्मवेयर से उसका
  COMPUTE प्रोफ़ाइल माँगता है (`debug.rdna4_workload`)। मेमोरी क्लॉक डिस्प्ले चालू रहते हुए स्केल होता है।
- **पंखे का कंट्रोल**: कार्ड का अपना कर्व या पाँच पॉइंट वाला कस्टम कर्व, ज़ीरो RPM समेत ([RDNA4 Gadget](#rdna4-gadget))।
- टिकने वाली सेटिंग: `sudo sysctl debug.rdna4_settings="on rdna4-gfxcap=2000"` (NVRAM वेरिएबल `rdna4-settings`), जो हर बूट पर
  ली जाती हैं, उसी नाम के boot-arg से कम प्राथमिकता पर, `rdna4-pvcursor`, `rdna4-accelgl`, `rdna4-head2dp`, `rdna4-pvfast`,
  `rdna4-hotplug` और `rdna4-gfxcap` के लिए। जो बूट दो मिनट नहीं टिकता, वह इन्हें बंद कर देता है।

## RDNA4 Gadget

<div align="center">

![RDNA4 Gadget: मेन्यू बार में रीडिंग और Driver, Tweaks, Fans और Gadget टैब](../images/gadget.gif)

</div>

कार्ड और ड्राइवर के लिए एक मेन्यू बार ऐप। इंस्टॉलर `RDNA4Gadget.app` को /Applications में रखता है; `make gadget` इसे
`src/gadget` से बिल्ड करता है। इसके लिए macOS 13 या नया चाहिए।

- **रीडिंग**: मेन्यू बार में कार्ड का तापमान, और चाहें तो उसकी पावर भी। क्लिक करने पर हॉटस्पॉट, GPU और मेमोरी के क्लॉक,
  लोड, पंखा और इस्तेमाल हो रही वीडियो मेमोरी दिखती है, साथ में पिछले दो मिनट के तापमान और पावर के ग्राफ़।
- **Driver**: नवीनतम रिलीज़ के साथ-साथ इंस्टॉल किया गया संस्करण, और नई रिलीज़ आने पर नोटिफ़िकेशन। यह ड्राइवर को इंस्टॉल और अपडेट
  करता है और हटाता है: kext उस EFI में जाता है जिससे OpenCore बूट हुआ, और पुरानी `config.plist` वापस लौटने के लिए रखी
  जाती है। टेस्ट बिल्ड तभी दिखाए जाते हैं जब आप उन्हें माँगें।
- **Tweaks**: रेंडर स्केल और शार्पनेस के साथ Super Resolution (AMD FSR 1), AMD FSR के ज़रिए MetalFX, Wine में चलने वाले
  Windows गेम के लिए FSR 4, Anti-Lag और Anti-Lag 2।
- **Fans**: कार्ड का अपना फ़ैन कर्व या पाँच पॉइंट वाला कस्टम कर्व, और कार्ड ठंडा होने पर पंखा रुके या नहीं (ज़ीरो RPM)।
- **दूसरे GPU प्लग-इन**: जहाँ VirtualSMC GPU प्लग-इन हो, वहाँ उसकी SMC key (`TGDD`, `TG0P`, ...) दिखाई जाती हैं।
- **भाषाएँ**: ऐप macOS की भाषा के अनुसार चलता है, उन्हीं 18 भाषाओं में जिनमें यह README है।

## इंस्टॉल करना

0.6.0 से इंस्टॉलर सब कुछ करता है, EFI पार्टिशन समेत:

1. `Kernel → Add` में **Lilu 1.7.1 या नया** चालू रखें, और `csr-active-config`, `SecureBootModel` और BIOS को [OpenCore
   सेटिंग](#opencore-सेटिंग) के अनुसार सेट करें: पहले दो के बारे में इंस्टॉलर केवल चेतावनी देता है, उन्हें बदलता नहीं।
   अपने EFI की एक काम करती कॉपी USB स्टिक पर रखें।
2. `AMDRadeonRDNA4-<version>.dmg` और उसके अंदर का पैकेज खोलें। यह साइन किया हुआ नहीं है, इसलिए पहली बार macOS उसे मना
   कर देता है: **System Settings → Privacy & Security** में जाएँ और **Open Anyway** पर क्लिक करें। या Terminal में:
   `sudo installer -pkg AMDRadeonRDNA4-<version>.pkg -target /`।
3. यह वह EFI पार्टिशन खोजता है जिससे OpenCore शुरू हुआ था, उसे माउंट करता है, kext वहाँ कॉपी करता है, उसे
   `config.plist` में Lilu के बाद जोड़ता है, दूसरे ग्राफ़िक्स kext बंद करता है और `boot-args`, `NVRAM → Delete` और
   `ResizeAppleGpuBars` सेट करता है। पुराना `config.plist` और kext `EFI/rdna4-backups` में रहते हैं। अगर यह सुरक्षित
   रूप से नहीं हो सकता (Lilu नहीं, vault, या दो पार्टिशन पर OpenCore), तो यह कारण बताता है और कुछ नहीं बदलता।
4. रीस्टार्ट करें।

### हाथ से

1. **Lilu 1.7.1 या नया** इस्तेमाल करें।
2. `AMDRadeonRDNA4.kext` (किसी रिलीज़ से, या `Build/AMDRadeonRDNA4-<version>-RELEASE/`) को `EFI/OC/Kexts/` में कॉपी करें और
   **Lilu के बाद** एक `Kernel → Add` एंट्री जोड़ें:

   | Key | Value |
   |-----|-------|
   | `BundlePath` | `AMDRadeonRDNA4.kext` |
   | `ExecutablePath` | `Contents/MacOS/AMDRadeonRDNA4` |
   | `PlistPath` | `Contents/Info.plist` |
   | `Arch` | `x86_64` |
   | `Enabled` | `true` |

   इसमें कोई कोड साइनिंग, SIP बदलाव या kext अप्रूवल नहीं लगता: OpenCore इसे Lilu की ही तरह बूट कलेक्शन में इंजेक्ट
   करता है।
3. दूसरे GPU kext (WhateverGreen) बंद कर दें, ताकि कोई और कार्ड पर दावा न करे।
4. *(वैकल्पिक)* कार्ड का पूरा 2 MiB फ़्लैश डंप, `DeviceProperties` में GPU के PciRoot पाथ के नीचे `ATY,bin_image` के रूप में।
   इसके बिना ड्राइवर IP discovery को VRAM से और VBIOS को PCI expansion ROM से पढ़ता है (ioreg में `Discovery,Source`
   बताता है कि कौन सा स्रोत था)।
5. **SIP और AMFI को ढीला करें**, ताकि macOS ड्राइवर का यूज़र-स्पेस बंडल लोड करे। kext और बंडल Apple के नहीं, ad hoc साइन किए गए
   हैं, और बंडल `/Library/GPUBundles` में रहता है (एकमात्र जगह जहाँ से Metal थर्ड-पार्टी ड्राइवर लोड करता है), इसलिए
   दो रियायतें चाहिए — वही जो हर तुलनीय ड्राइवर को चाहिए (nullmoth के NVIDIA ड्राइवर समेत):
   - `csr-active-config` में **Filesystem Protections बंद** (बिट `0x2`)। इनके चालू रहते WindowServer जैसी Apple प्लैटफ़ॉर्म बाइनरी
     ग़ैर-Apple लाइब्रेरी को map नहीं करती, और इसी से `amfi_get_out_of_my_way` का कोई असर
     होता है; kext से इसका कोई उपाय नहीं हो सकता (Tahoe 26.6.2 पर पूरी तरह टेस्ट किया गया)। Hackintosh वैसे भी
     kext साइनिंग बंद रखकर चलता है (बिट `0x1`), इसलिए आम तौर पर न्यूनतम `csr-active-config = 03000000` है (nullmoth का ड्राइवर
     ज़्यादा ढीला `0A430000` इस्तेमाल करता है)।
   - **AMFI ढीला किया हुआ**, ताकि ad-hoc सिग्नेचर स्वीकार हों, इनमें से एक तरीक़े से:
     - `boot-args` में `amfi_get_out_of_my_way=0x1` (सबसे आसान, मुख्य टेस्ट सिस्टम यही इस्तेमाल करता है), या
     - `Kernel → Add` में Lilu के बाद [`AMFIPass.kext`](https://github.com/dortania/OpenCore-Legacy-Patcher/blob/main/payloads/Kexts/Acidanthera/AMFIPass-v1.4.1-RELEASE.zip)
       — यह बाक़ी सिस्टम के लिए AMFI का लाइब्रेरी वैलिडेशन चालू रहने देता है। जिस macOS को यह kext बिल्ड नहीं जानता, यानी
       उससे नए पर (v1.4.1 के साथ Tahoe को इसकी ज़रूरत है), `boot-args` में `-amfipassbeta` जोड़ें।
6. यूज़र-स्पेस ड्राइवर (Metal, OpenGL, Vulkan) को kext वाली **उसी रिलीज़** के `AMDRadeonRDNA4-<version>.pkg` से
   इंस्टॉल करें, **Customize** में **Kernel extension** से टिक हटाकर, फिर रीस्टार्ट करें। यह क्या इंस्टॉल करता है:
   [Metal, OpenGL और Vulkan](#metal-opengl-और-vulkan)।

टेस्ट करते समय अपने EFI की एक ऐसी कॉपी USB स्टिक पर रखें जो काम करती हो। `rdna4-off=1` प्लगइन को बंद करता है और `-liluoff` सभी
Lilu प्लगइन को; तब macOS अपना स्टॉक फ़्रेमबफ़र चलाता है।

### OpenCore सेटिंग

**पहले macOS इंस्टॉल करें**, kext को डिसेबल रखकर या `rdna4-off=1` के साथ। macOS इंस्टॉलर और Recovery में पैकेज वाला Metal
ड्राइवर नहीं होता। उसके बाद kext इनेबल करें और पैकेज इंस्टॉल करें।

| सेटिंग | मान | क्यों |
|---|---|---|
| Lilu | 1.7.1 या नया, `Kernel → Add` में इस kext से पहले | पुराना Lilu macOS 26 पर ख़ुद को बंद कर लेता है |
| दूसरे GPU kext | WhateverGreen, NootRX और इस ड्राइवर की पुरानी कॉपियाँ डिसेबल, उनके boot-args हटाए हुए | कार्ड पर केवल एक ड्राइवर दावा कर सकता है |
| `Misc → Security → SecureBootModel` | `Disabled` | Apple Secure Boot उन kext को मना कर देता है जिन्हें Apple ने साइन नहीं किया |
| `csr-active-config` | `03000000` या ज़्यादा ढीला | बिट `0x2` WindowServer को Metal ड्राइवर लोड करने देता है |
| `boot-args` | `amfi_get_out_of_my_way=0x1` (या AMFIPass), कोई पुराना `rdna4-*` विकल्प नहीं | डिफ़ॉल्ट के लिए किसी ड्राइवर विकल्प की ज़रूरत नहीं |
| `NVRAM → Delete → 7C436110-AB2A-4BBB-A880-FE41995C9F82` | `boot-args` और `csr-active-config` को सूची में डालें | नहीं तो OpenCore पहले से सहेजा मान रखता है और `ignored, exists` लॉग करता है |
| BIOS | Above 4G Decoding चालू, CSM बंद | कार्ड के aperture को इसकी ज़रूरत है |
| Resizable BAR | BIOS में चालू या बंद। चालू होने पर, macOS 26.5, 26.6 और 26.7.3 पर `Booter → Quirks → ResizeAppleGpuBars` = `-1` (पूरे 16 GiB), बाक़ी पर `10` (1 GiB); `0` से 256 MiB मिलता है | Apple का PCI ड्राइवर BAR को 1 GiB तक सीमित करता है; kext macOS 26.5, 26.6 और 26.7.3 पर यह सीमा हटा देता है (`rdna4-rebar=0` इसे रहने देता है)। बाक़ी जगह Resizable BAR चालू होने पर `-1` से डेस्कटॉप नहीं आता। पूरे BAR के साथ अपलोड बफ़र VRAM में रहते हैं। 256 MiB, 1 GiB और 16 GiB टेस्ट किए गए हैं |
| USB | एक पोर्ट मैप (Tahoe पर USBToolBox 1.2.0 या नया) | इसके बिना हो सकता है कि कीबोर्ड और माउस बिलकुल काम न करें |
| सिस्टम स्लीप | अगर USB मशीन को नहीं जगाता: USBWakeFixup और आपके बोर्ड के GPE के लिए एक `SSDT-USBW` | कुछ बोर्ड USB को ऐसे GPE से जगाते हैं जिस पर किसी का दावा नहीं होता (मुख्य टेस्ट सिस्टम पर GPE 8) |

`tools/package/efi.sh` (ड्राइवर बंडल के `Contents/Resources` में भी) वही है जिसे इंस्टॉलर चलाता है। यह वह EFI पार्टिशन
खोजकर माउंट करता है जिससे OpenCore शुरू हुआ था, इस टेबल के kext, boot-args, `NVRAM → Delete` और `ResizeAppleGpuBars`
वाले हिस्से उस पर लागू करता है, और बैकअप रखता है; `--efi /Volumes/EFI` इसके बजाय पहले से माउंट किया हुआ EFI बताता है।
SIP और Secure Boot की स्थिति यह केवल बताता है, उन्हें बदलता नहीं। फिर भी अपनी USB कॉपी रखें, और पहले इसे `--dry-run`
के साथ आज़माएँ:

```bash
sudo sh tools/package/efi.sh install --kext AMDRadeonRDNA4.kext --dry-run
```

किसी config को बदले बिना जाँचें:

```bash
sudo sh tools/package/efi.sh check
```

पिछले इंस्टॉल से पहले वाले `config.plist` और kext पर वापस जाएँ:

```bash
sudo sh tools/package/efi.sh remove
```

### 0.3.3 से अपडेट करना

0.4.0 को किसी boot-arg की ज़रूरत नहीं है: 0.3 जो माँगता था वह अब बिल्ट-इन है, और इसका डेस्कटॉप अब ड्राइवर का अपना ऐक्सेलरेटर है
(`rdna4-accel=4`), Apple का पैरावर्चुअल GPU नहीं। `config.plist` के `boot-args` (`NVRAM → Add → 7C436110-AB2A-4BBB-A880-FE41995C9F82`) से **0.3 वाले ड्राइवर boot-args हटा दें**,
और उस GUID के लिए `NVRAM → Delete` में `boot-args` को सूची में रहने दें (या
NVRAM रीसेट करें), ताकि नया मान इस्तेमाल हो। ख़ास तौर पर:

- `rdna4-pvgpu=1`: रहने दिया जाए तो यह नेटिव डेस्कटॉप के साथ-साथ Apple का पैरावर्चुअल GPU भी चालू कर देता है।
- `rdna4-compute=7`, `rdna4-gfx=2`, `rdna4-vm=1`, `rdna4-vmshared=…`, `rdna4-pvgpu-disp=…`, `rdna4-pvgpu-delay=…`, `rdna4-pvfast=1`,
  `rdna4-pvgl=…`, `rdna4-accel=4`, `rdna4-nativews=…`, `rdna4-dmubload=1`, `rdna4-dcninit=1`, `rdna4-head2dp=1`,
  `rdna4-syssleep=1`: अब यही डिफ़ॉल्ट हैं।

केवल वही boot-arg रखें जो जानबूझकर किसी डिफ़ॉल्ट को बदलता हो ([बूट आर्ग्युमेंट](#बूट-आर्ग्युमेंट)), और वे जो ड्राइवर के
नहीं हैं (`amfi_get_out_of_my_way=0x1`, Lilu के)। फिर उसी रिलीज़ का kext और पैकेज इंस्टॉल करें (ऊपर का चरण 6
0.3 की हर कंपोनेंट वाली अलग इंस्टॉल स्क्रिप्ट की जगह लेता है) और रीबूट करें।

0.4.0 `/Library/GPUBundles` में Metal बंडल भी लाता है, जो 0.3.3 में नहीं था, इसलिए **SIP और AMFI को ऊपर के चरण 5 की तरह ढीला करना ज़रूरी है**,
भले ही 0.3.3 इसके बिना चलता था। इसके बिना बूट यूज़र स्पेस तक पहुँचता है और फिर
`disallowing unsupported code signature page shift` और `unable to create a validated cs_blob object` के साथ लूप में फँस जाता है: यह WindowServer का
बंडल को मना करना है, ड्राइवर का क्रैश होना नहीं।

### Metal, OpenGL और Vulkan

`AMDRadeonRDNA4-<version>.pkg` (ऊपर का चरण 6) हर रिलीज़ के साथ आता है; इसे बिल्ड करने के लिए: `make PVGPU=1 all metal-helper mesa
package` (पहली बार शेडर ट्रांसलेटर `Build/llvm` में x86_64 के लिए LLVM बिल्ड करता है, जिसमें समय लगता है)। इंस्टॉलर के
**Customize** पेन में बूट लॉग और Vulkan को छोड़ा जा सकता है। यह इंस्टॉल करता है:

| विकल्प | क्या |
|--------|------|
| Kernel extension (kext) | EFI पार्टिशन पर kext और उसकी सेटिंग; EFI हाथ से करने के लिए इससे टिक हटाएँ |
| Metal ड्राइवर (ज़रूरी) | नीचे वाला ड्राइवर बंडल; LaunchDaemon `org.rdna4.air2amdgpu` (WindowServer के लिए शेडर ट्रांसलेटर, लॉग `/var/log/rdna4-air2amdgpu.log`) और `org.rdna4.iop` (हर बूट के लिए CoreDisplay सेट अप करता है, लॉग `/var/log/rdna4-iop.log`); `/usr/local/bin/rdna4-run` |
| बूट लॉग | LaunchDaemon `org.rdna4.logd`: हर बूट का कर्नेल लॉग `/var/log/rdna4` में |
| Vulkan (RADV) | `/usr/local/share/vulkan/icd.d` में RADV का manifest, जहाँ Khronos का Vulkan लोडर देखता है |

यह 0.3 की हर कंपोनेंट वाली अलग स्क्रिप्ट से इंस्टॉल हुई चीज़ों की जगह लेता है। इसे हटाने के लिए:
`sudo sh /Library/GPUBundles/AMDRadeonRDNA4MTLDriver.bundle/Contents/Resources/uninstall.sh` (यह पहले EFI पर kext बंद करता है)।

यूज़र-स्पेस ड्राइवर एक ही बंडल है, `AMDRadeonRDNA4MTLDriver.bundle`, जो `/Library/GPUBundles` में इंस्टॉल होता है, एकमात्र जगह
जहाँ से Metal थर्ड-पार्टी ड्राइवर लोड करता है:

| `Contents/` में | क्या |
|----------------|------|
| `MacOS/AMDRadeonRDNA4MTLDriver` | Metal ड्राइवर; kext, Metal को इसका नाम बताता है (`MetalPluginName`) |
| `Frameworks/AMDRadeonRDNA4.framework` | `librdna4`, kext का रनटाइम क्लाइंट, अपने हेडर और उस kext ABI के साथ जिसके लिए वह बिल्ड हुआ |
| `Frameworks/libvulkan_radeon.dylib` | RADV; `Resources/radeon_icd.json` Khronos के Vulkan लोडर के लिए इसका manifest है |
| `Helpers/` | शेडर ट्रांसलेटर `air2amdgpu`, `rdna4-run`, `rdna4-iop`, `rdna4-logd`, `rdna4-fan-apply` |
| `PlugIns/RDNA4VideoDecoders.bundle` | वीडियो डिकोडर जिन्हें VideoToolbox लोड करता है |

सब कुछ बंडल के अंदर ही रहता है: WindowServer का सैंडबॉक्स उसे `/Library/Frameworks` से लाइब्रेरी map नहीं करने देता। Metal
`/Library/GPUBundles` से बंडल तभी लोड करता है जब SIP का filesystem protection बंद हो (`csr-active-config` बिट 1)। kext
और बंडल एक ही रिलीज़ के होने चाहिए (0.4.0 में बंडल का नाम `AMDRadeonRDNA4Metal.bundle` से बदला गया)।

डेवलपमेंट के लिए, `sudo src/gpubundle/install.sh <bundle>` केवल ड्राइवर बंडल को किसी बिल्ड वाले बंडल से बदल देता है।

किसी boot-arg की ज़रूरत नहीं है: ड्राइवर के डिफ़ॉल्ट (`src/kext/common/trial.cpp`) ही ऐक्सेलरेटेड डेस्कटॉप हैं, यानी WindowServer और Metal ड्राइवर के
अपने ऐक्सेलरेटर पर। इसके बजाय कार्ड पर Apple का पैरावर्चुअल GPU (0.4.0 से पहले का डेस्कटॉप) चाहिए तो `rdna4-accel=0 rdna4-pvgpu=1` सेट करें।

## बूट आर्ग्युमेंट

सभी आगे बिना डैश के लिखे जाते हैं (`name=1`)। ऊपर के फ़ीचर डिफ़ॉल्ट रूप से चालू हैं; ये उन्हें बंद करते या बदलते हैं (`=0` किसी भी
डिफ़ॉल्ट को बंद करता है)।

| Boot-arg | असर |
|----------|--------|
| `rdna4-off=1` | प्लगइन कुछ भी hook या शुरू नहीं करता, अपना लॉग भी नहीं; macOS अपना स्टॉक फ़्रेमबफ़र चलाता है। |
| `rdna4-modeset=0` | केवल बूट मोड; मोड स्विचिंग नहीं। |
| `rdna4-head2=0` | बूट डिस्प्ले के अलावा कोई डिस्प्ले नहीं। |
| `rdna4-heads=<n>` | बूट डिस्प्ले के अलावा कितने डिस्प्ले (1-3; डिफ़ॉल्ट हर कनेक्टर के लिए एक)। |
| `rdna4-head2dp=0` | बूट डिस्प्ले के अलावा DisplayPort पर कोई डिस्प्ले नहीं (बूट के बाद लगाए गए डिस्प्ले को ऐक्सेलरेटेड डिस्प्ले नहीं मिलता)। |
| `rdna4-hotplug=0` | दूसरे डिस्प्ले का हॉट-प्लग नहीं (`1`: केवल उसका पिन लॉग करें)। |
| `rdna4-syssleep=0` | macOS सिस्टम स्लीप से मना कर देता है (जैसे किसी भी असमर्थित कार्ड के लिए)। |
| `rdna4-vrr=0` | वेरिएबल रिफ़्रेश (FreeSync) नहीं, और उसके साथ HDR भी नहीं (macOS को वह टाइमिंग रेंज चाहिए जो यह लाता है)। |
| `rdna4-hdr=0` | HDR मोड नहीं। |
| `rdna4-audio=0` | DisplayPort पर ऑडियो नहीं (कार्ड का ऑडियो फ़ंक्शन macOS पर छोड़ा जाता है)। |
| `rdna4-gfxoff=0` | idle होने पर ग्राफ़िक्स ब्लॉक पावर डाउन नहीं होता (GFXOFF, स्क्रीन स्थिर होने पर लगभग 3 W कम)। |
| `rdna4-hdcp=0` | HDCP नहीं: DisplayPort मॉनिटर का लिंक एन्क्रिप्ट नहीं होता। |
| `rdna4-nosleep=1` | डिस्प्ले स्लीप कुछ नहीं करता (स्क्रीन चालू रहती है)। |
| `rdna4-rot180=1` | उल्टे लगाए गए पैनल के लिए बूट डिस्प्ले का स्कैनआउट 180 डिग्री घुमाकर पढ़ें (HUBP `DCSURF_SURFACE_CONFIG.ROTATION_ANGLE`) और हार्डवेयर कर्सर को भी उसके साथ मिरर करें (डिफ़ॉल्ट रूप से बंद; `sysctl debug.rdna4_rot180=0/1` इसे चलते-चलते बदलता है)। |
| `rdna4-noedid=1` | EDID नहीं पढ़ा जाता (ऐसे मॉनिटर के लिए जो DDC पर गड़बड़ करता हो)। |
| `rdna4-boot4k=0` | पैसिव DP++ अडैप्टर के पीछे वाला HDMI बूट डिस्प्ले उसी पर रहता है जो फ़र्मवेयर ने चालू किया था। |
| `rdna4-accelbare=<0,1>` | WindowServer को ड्राइवर के बिना मॉनिटर वाले फ़्रेमबफ़र दिखाए जाएँ (`0`, Tahoe से पहले का डिफ़ॉल्ट: बाद में लगाया गया मॉनिटर दिख जाता है) या नहीं (`1`, Tahoe पर डिफ़ॉल्ट)। |
| `rdna4-hpdmask=<bits>` | कौन से हॉट-प्लग पिन low माने जाएँ (बिट 0 HPD1), `sysctl debug.rdna4_hpdmask` से भी: केबल को छुए बिना मॉनिटर निकालना और लगाना, हॉट-प्लग टेस्ट करने के लिए। |
| `rdna4-dpdual-khz=<kHz>` | पैसिव DP++ अडैप्टर कितना TMDS क्लॉक ले जा सकता है, यह मान। |
| `rdna4-accel=0` | WindowServer ड्राइवर के अपने ऐक्सेलरेटर पर नहीं (डिफ़ॉल्ट 4; जिस बूट में वह नहीं टिका, उसके बाद का बूट इसे छोड़ देता है)। |
| `rdna4-earlypresent=0` | WindowServer के commit पहले की तरह तब तक इंतज़ार करते हैं जब तक उसके ड्रॉ रिंग पर न आ जाएँ (डिफ़ॉल्ट: इसके बजाय उसके present इंतज़ार करते हैं, ताकि वह इस बीच अगले डिस्प्ले का फ़्रेम ड्रॉ कर सके)। |
| `rdna4-headvbl=0` या `=1` | ड्राइवर के अपने ऐक्सेलरेटर पर डिस्प्ले के vertical blank से VBL इंटरप्ट, बंद या चालू (चालू होने पर IOFramebuffer का VBL समय, जिससे display link टिक करते हैं, डिस्प्ले के साथ चलता है)। Tahoe से पहले डिफ़ॉल्ट रूप से चालू, Tahoe पर बंद। |
| `rdna4-accelgl=0` | ड्राइवर के अपने ऐक्सेलरेटर पर OpenGL सॉफ़्टवेयर में (डिफ़ॉल्ट 1: ड्राइवर के Metal डिवाइस पर Apple का GL-on-Metal रेंडरर; `sysctl debug.rdna4_accelgl` इसे बाद में शुरू किए गए ऐप के लिए बदलता है)। |
| `rdna4-webkitgpu=0` | Safari की सैंडबॉक्स्ड GPU प्रोसेस को सिस्टम पॉलिसी पर छोड़ें (डिफ़ॉल्ट चालू: उसे ड्राइवर बंडल लोड करने की अनुमति है, इसलिए WebGL कार्ड पर चलता है)। |
| `rdna4-mes=0` | हर ऐप का ग्राफ़िक्स काम एक ही ग्राफ़िक्स रिंग पर, उनकी अपनी MES queue पर नहीं (डिफ़ॉल्ट 6; `rdna4-mesdepth=<n>`: WindowServer के कितने कमांड बफ़र उसकी queue रखती है, डिफ़ॉल्ट 1, 0 = कोई सीमा नहीं; `rdna4-n48ndepth=<n>`: एक Vulkan (RADV) ऐप के कितने सबमिशन ग्राफ़िक्स रिंग एक बार में रखती है, डिफ़ॉल्ट 1, 0 = कोई सीमा नहीं)। |
| `rdna4-appheld=0` | ऐप के विंडो फ़्रेम (CAMetalLayer drawable) VRAM में नहीं, होस्ट मेमोरी में ड्रॉ होते हैं (तब WindowServer उन्हें bus के पार पढ़ता है); `rdna4-nativeheld=0` का भी यही असर है। kext दोनों के बारे में Metal ड्राइवर को बताता है, इसलिए सैंडबॉक्स्ड ऐप भी, जो boot-args नहीं पढ़ सकते, इनका पालन करते हैं। |
| `rdna4-vcn=0`, `rdna4-gva=0` | हार्डवेयर वीडियो नहीं (Vulkan Video के लिए वीडियो इंजन और JPEG डिकोडर, डिफ़ॉल्ट चालू); macOS का अपना वीडियो (VideoToolbox) सॉफ़्टवेयर में (डिफ़ॉल्ट: कार्ड पर)। |
| `rdna4-presentasync=1` | present की कॉपी और स्केलिंग ग्राफ़िक्स रिंग से हटाकर कार्ड के दूसरे DMA इंजन और एक कंप्यूट queue पर (`sysctl debug.rdna4_presentasync` इसे चलते-चलते बदलता है)। |
| `rdna4-gfxcap=<MHz>` | सबसे ऊँचा ग्राफ़िक्स क्लॉक (`0`: कार्ड का अपना; टिकने वाली सेटिंग के रूप में भी, *पावर* देखें)। |
| `rdna4-compute=<0-7>` | कंप्यूट bring-up का स्टेज (डिफ़ॉल्ट 7, रनटाइम के साथ; 3: केवल पावर-मैनेजमेंट फ़र्मवेयर और डिस्प्ले क्लॉक; `0` बंद)। |
| `rdna4-gfx=0`, `rdna4-vm=0` | ग्राफ़िक्स रिंग नहीं; हर क्लाइंट के लिए अलग ऐड्रेस स्पेस नहीं (Metal के लिए दोनों ज़रूरी हैं)। |
| `rdna4-pvgpu=1` | कार्ड पर पैरावर्चुअल GPU (`make PVGPU=1` बिल्ड): Metal, OpenGL, MoltenVK के ज़रिए Vulkan (`rdna4-accel=0` के साथ)। |
| `rdna4-pvgpu-disp=<0-7>` | कौन से डिस्प्ले पैरावर्चुअल GPU के हैं (डिफ़ॉल्ट 7: सभी; WindowServer कार्ड पर कंपोज़िट करता है)। |
| `rdna4-pvgpu-delay=<s>` | प्लगइन शुरू होने के इतने सेकंड बाद पैरावर्चुअल GPU को publish करें (डिफ़ॉल्ट 5)। |
| `rdna4-pvcursor=0` | हार्डवेयर कर्सर नहीं (WindowServer हर फ़्रेम में पॉइंटर ड्रॉ करता है)। |
| `rdna4-pvgl=1` | पैरावर्चुअल GPU के डिवाइस पर OpenGL (डिफ़ॉल्ट बंद: नेटिव डेस्कटॉप पर OpenGL ड्राइवर के अपने ऐक्सेलरेटर पर चलता है, `rdna4-accelgl`)। |
| `rdna4-pvmac2=1` | पैरावर्चुअल डिवाइस Mac GPU family 2 रिपोर्ट करता है: Safari में WebGL (Chrome का अभी नहीं चलता)। |
| `rdna4-pvscaled=0` | मॉनिटर से बड़े स्केल्ड मोड नहीं। |
| `rdna4-pvfast=0` | हर आकार 60 Hz के सबसे नज़दीकी रिफ़्रेश पर, अपने सबसे तेज़ पर नहीं। |
| `rdna4-linkup=1` | जब किसी मोड को ज़रूरत हो, तो बूट डिस्प्ले का DisplayPort लिंक मॉनिटर के सबसे बड़े लिंक (HBR3) तक ट्रेन किया जाता है, 200 और 240 Hz पर 2560x1440 के लिए; `2`: स्टार्ट-अप पर वह लिंक भी जिसे फ़र्मवेयर ने घटी हुई हालत में छोड़ा (डिफ़ॉल्ट रूप से बंद)। |
| `rdna4-qhd2=<1-3>` | 60 Hz से ऊपर दूसरा 2560x1440 DisplayPort मॉनिटर: 1 = 144 Hz तक, 2 = 165 Hz तक, 3 = जितना उसका लिंक संभाल सके (डिफ़ॉल्ट रूप से बंद)। |
| `rdna4-dmubload=0`, `rdna4-dcninit=0`, `rdna4-coldboot=1` | kext का अपना नहीं, फ़र्मवेयर वाला डिस्प्ले फ़र्मवेयर; डिस्प्ले इंजन वैसा ही जैसा फ़र्मवेयर ने छोड़ा, बिलकुल शुरू से शुरू नहीं किया गया; रीसेट किए गए कार्ड से असली कोल्ड स्टार्ट। |
| `rdna4-dispclk=<MHz>`, `rdna4-dcfclk=<MHz>`, `rdna4-uclk=<MHz>`, `rdna4-fclk=<MHz>` | पावर-मैनेजमेंट फ़र्मवेयर से माँगे जाने वाले न्यूनतम क्लॉक (`rdna4-dispclk=0`: क्लॉक को छेड़ा नहीं जाता, 4K नहीं)। |
| `rdna4-vmshared=<0-2>`, `rdna4-hang=0` | कंप्यूट जॉब कहाँ चलते हैं (2, डिफ़ॉल्ट: एक पूल से ऐड्रेस स्पेस, हर ऐप के लिए एक; 1: दो साझा कर्नेल queue और आठ ऐड्रेस स्पेस); हैंग हुए जॉब से रिकवरी बंद। |
| `rdna4-trap=0` | शेडर के लिए trap handler नहीं: जो शेडर ऐसी मेमोरी पढ़े या लिखे जो उसकी नहीं है, या कभी ख़त्म न हो, वह रीस्टार्ट तक ग्राफ़िक्स ring को रोक देता है। |
| `rdna4-client-policy=root` | कंप्यूट रनटाइम का क्लाइंट केवल root के लिए। डिफ़ॉल्ट रूप से लॉग इन यूज़र और WindowServer के लिए भी (नेटिव Metal डिवाइस के ऐप): केवल अपने अलग GPU ऐड्रेस स्पेस में (`rdna4-vm=1`) और डिस्प्ले, सेंसर और पावर कॉल के बिना। |
| `rdna4-nativews=0`, `rdna4-nativeheld=0` | पैरावर्चुअल GPU के साथ: WindowServer के लिए Apple का Metal प्लग-इन (डिफ़ॉल्ट 3: ड्राइवर का अपना); WindowServer के target VRAM में नहीं रखे जाते। |
| `rdna4-cursor=1` | पैरावर्चुअल GPU के बिना हार्डवेयर कर्सर (Apple के फ़्रेमबफ़र ड्राइवर के ज़रिए)। |
| `rdna4-trace=1` | Apple का फ़्रेमबफ़र ड्राइवर हमारे ड्राइवर से जो भी अनुरोध करता है, हर एक को लॉग करें। |
| `rdna4-gputimeline=1` | रिकॉर्ड करें कि हर ग्राफ़िक्स और Vulkan सबमिशन कब चला (`sysctl debug.rdna4_gputimeline` से भी; `tools/rig/gpu-timeline.py` इसे पढ़ता है)। |
| `rdna4-pcidiag=1` | ड्राइवर के attach के आस-पास कार्ड की PCI स्थिति लॉग करें। |
| `-rdna4dbg` | प्लगइन के लिए Lilu की डीबग लॉगिंग (Lilu DEBUG बिल्ड)। |

डायग्नोस्टिक और प्रयोग (`rdna4-modedump`, `rdna4-dmubping`, `rdna4-dmubhist`, `rdna4-dmubver`, `rdna4-smuping`,
`rdna4-ihdump`, `rdna4-ih`, `rdna4-pspdump`, `rdna4-dptrain`, `rdna4-wakediff`, `rdna4-clocks`, `rdna4-coldprobe`,
`rdna4-lutbypass`, `rdna4-8bpc`, `rdna4-keepbpc`, `rdna4-pm`, `rdna4-sleeptest`, `rdna4-gfx*`, `rdna4-vm-*`, `rdna4-cursor*`,
`rdna4-pvgpu-class`, `rdna4-pvgpu-match`, `rdna4-accelcensus`, `rdna4-dscboot`, `rdna4-flip`, `rdna4-vbl`,
`rdna4-faultpage`, `rdna4-sleepkeep`, `rdna4-sleepabort`, `rdna4-steptrace`, `rdna4-ndrvdelay`, `rdna4-kextpoll`, `rdna4-jpegprobe`,
`rdna4-vpanub`, `rdna4-vrambench`, `rdna4-vrrprobe`, `rdna4-nativeapps`, ...) का विवरण `src/` में वहाँ है जहाँ वे इस्तेमाल होते हैं, और
`docs/` में ([docs/index.md](../index.md))।

## यह कैसे काम करता है

जिस कार्ड का macOS ड्राइवर नहीं है, उस पर macOS फ़र्मवेयर के फ़्रेमबफ़र को Apple के जेनेरिक `IONDRVFramebuffer` और
उसके बूट NDRV से चलाता है, जो एक ही मोड जानता है और मॉनिटर के बारे में कुछ नहीं। वह ड्राइवर अपने NDRV से जो भी अनुरोध करता है, वह
`IONDRVFramebuffer::doDriverIO` से होकर जाता है।

1. **Hook** (`src/kext/common/plugin.cpp`): Lilu `doDriverIO` को route करता है; Navi 48 कार्ड के फ़्रेमबफ़र का जवाब kext देता है,
   बाक़ी सबका Apple का कोड। (अलग से बना `IOFramebuffer` kext लोड नहीं हो सकता: उसका framework सिस्टम
   कर्नेल कलेक्शन में है, OpenCore बूट वाले में इंजेक्ट करता है, और Tahoe `/Library/Extensions` को ad-hoc साइन किए गए
   kext के लिए बंद कर देता है।)
2. **डिवाइस** (`src/kext/display/device.cpp`): BAR5 रजिस्टर, VBIOS, IP discovery, फ़र्मवेयर का चालू किया हुआ pipe, मॉनिटर के
   EDID, मोड टेबल।
3. **जवाब** (`src/kext/display/ndrv.cpp`): मोड, टाइमिंग, कनेक्शन की स्थिति, EDID और डिस्प्ले पावर के जवाब kext की अपनी
   स्थिति से दिए जाते हैं; IOFramebuffer वाला हिस्सा (मोड कैशिंग, कंसोल, पावर मैनेजमेंट) Apple के कोड के पास रहता है।
4. **डिस्प्ले**: मोड स्विच, अतिरिक्त pipe, लिंक ट्रेनिंग और स्लीप डिस्प्ले इंजन तक जाते हैं, ज़्यादातर
   डिस्प्ले माइक्रोकंट्रोलर (DMUB) के कमांड के ज़रिए, जैसे `amdgpu` करता है (`src/kext/display/modeset.cpp`, `src/kext/display/pipe2/pipe2.cpp`,
   `src/kext/io/dp/dptrain.cpp`)।
5. **कंप्यूट** (`src/kext/compute/compute.cpp`, `src/kext/compute/runtime.cpp`): PSP फ़र्मवेयर लोड करता है, फिर SMU, ग्राफ़िक्स और
   कंप्यूट इंजन, कॉपी इंजन और GPU के पेज टेबल चालू होते हैं।
6. **Metal** (`make PVGPU=1`): डिफ़ॉल्ट रूप से kext अपना ऐक्सेलरेटर publish करता है (`src/kext/accel/rdna4accel.cpp`,
   `src/kext/accel/ioaccel_thunks.S`) और Metal को अपने Metal ड्राइवर बंडल का नाम बताता है, और WindowServer और ऐप उसी पर चलते हैं; कमांड
   स्ट्रीम kext के रनटाइम (`src/kext/compute/n48nkext.cpp`) से सबमिट होती है और `air2amdgpu` शेडर को AIR से
   ट्रांसलेट करता है। `rdna4-accel=0 rdna4-pvgpu=1` के साथ kext इसके बजाय Apple के `AppleParavirtGPU` का होस्ट बनता है
   (`src/kext/pvgpu/pvgpu.cpp`) और उसकी कमांड स्ट्रीम कार्ड पर चलाता है। दोनों ही स्थितियों में डिस्प्ले को कार्ड का
   डिस्प्ले इंजन स्कैन आउट करता है (`src/kext/pvgpu/pvscanout.hpp`)।

हर लेयर को जो मिला, वह registry में publish होता है (`AtomBIOS,*`, `Discovery,*`, `Pipe,*`, `Modes,Count`,
`VRAM,TotalMB`, ...), और `ioreg` से देखा जा सकता है।

## कंप्यूट रनटाइम

`rdna4-compute=7` के साथ kext `RDNA4ComputeService` publish करता है, और root के रूप में चलाए गए प्रोग्राम gfx1201 कर्नेल वैसे ही चला सकते हैं जैसे
clang उन्हें बिल्ड करता है (`clang -target amdgcn-amd-amdhsa -mcpu=gfx1201`, फिर `ld.lld -shared`):

```sh
sudo rdna4-run info                   # stage, heap, the client's address space
sudo rdna4-run selftest               # kernels with LDS and barriers, every result checked
sudo rdna4-run bench                  # transfers, VRAM bandwidth, SGEMM and WMMA against the CPU
sudo rdna4-run sensors                # temperature, power, clocks
sudo rdna4-run load k.hsaco my_kernel # load a code object, describe a kernel
```

C से, `src/gpubundle/include/librdna4.h`:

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

कर्नेल को उनके kernargs, हर work-group के लिए 64 KiB तक LDS और हर lane के लिए 16 KiB तक scratch मेमोरी मिलती है; जो कर्नेल
dispatch या queue pointer माँगते हैं, उन्हें लोड के समय मना कर दिया जाता है, और कारण कर्नेल लॉग में होता है।

## बिल्ड करना

submodule के साथ clone करें (`git clone --recursive`, या `git submodule update --init`; वे `lib/` में हैं)।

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

नतीजे `Build/AMDRadeonRDNA4-<version>-<RELEASE|DEBUG>/` में जाते हैं (kext, ड्राइवर बंडल, और प्रोग्राम के साथ `bin/`);
`make product-dir` उस डायरेक्टरी का नाम दिखाता है। `Makefile` macOS के साथ आने वाले GNU make 3.81 और BSD make, दोनों के साथ काम करती है;
`AMDRadeonRDNA4.xcodeproj` उसका एक फ़्रंट-एंड है।

Xcode के बिना, `make metal-driver` और `make package GADGET=0` के लिए उसके Command Line Tools काफ़ी हैं: तब macOS में ऐप्स के लिए
मौजूद कंपाइलर बंडल की Metal लाइब्रेरियाँ बनाता है (`tools/metal/metalc.m`)। इस तरह बनी लाइब्रेरियों को वही macOS चाहिए जिस पर वे
बनी थीं, या उससे नया: जो दूसरे लोग इंस्टॉल करेंगे, उसे Xcode से बनाएँ।

**Linux / WSL** पर, macOS SDK से बने [osxcross](https://github.com/tpoechtrager/osxcross) टूलचेन के साथ
(kext बंडल के लिए Apple का ld64 चाहिए): `tools/build/build-osxcross.sh`। `make test` को केवल clang चाहिए।

## VM में टेस्ट करना

`VMTEST=1` बिल्ड QEMU के `vmware-svga` को भी अपना मान लेते हैं (रजिस्टर का कोई काम नहीं, एक fixture EDID, मोड स्विच
VM डिस्प्ले का आकार बदलते हैं), [OSX-KVM](https://github.com/kholia/OSX-KVM) गेस्ट के लिए:

```sh
tools/build/build-osxcross.sh VMTEST=1
tools/vm/vm-opencore.sh --kext "$(make -s product-dir VMTEST=1)"/AMDRadeonRDNA4.kext --lilu ~/kexts/Lilu.kext
```

`emu/` में RX 9070 XT का एक QEMU मॉडल है (उसकी PCI पहचान, BAR, GOP की छोड़ी हुई रजिस्टर स्थिति, kext जिन्हें poll करता है उनके लिए
चालू इंजन, उसके option ROM में एक GOP ड्राइवर), इसलिए असली कार्ड वाला बिल्ड VM में अपने ही कोड पाथ
चलाता है: `tools/vm/emu-build.sh`, फिर `tools/vm/emu-boot.sh`। QEMU डिवाइस GPL-2.0-or-later है और GOP ड्राइवर
BSD-2-Clause-Patent; रिपॉज़िटरी का बाक़ी हिस्सा BSD-3-Clause है।

## डॉक्यूमेंटेशन

हर डायरेक्टरी और सोर्स फ़ाइल क्या है: [docs/index.md](../index.md)। पैरावर्चुअल GPU के डिज़ाइन नोट और माप
`docs/m0-pvgpu.md` और `docs/m1-stream.md` में हैं, नेटिव Metal ड्राइवर के
`docs/native-metal-spike.md` में।

## प्रदर्शन

2026-12-27 को 0.6.0 से मापा गया; Resizable BAR चालू वाले RX 9070 XT, Ryzen 7 9700X और macOS Tahoe 26.6.2 पर। हर आँकड़ा तीन बार
चलाने का माध्यिका (median) है।

**प्रोजेक्ट की टेस्टिंग में Apple M5 वाला Mac संदर्भ है** (8-कोर GPU, 16 GB, macOS 26.5.2): `test/` के Metal टेस्ट उस पर भी चलाए
जाते हैं, और कार्ड के नतीजे Apple के अपने ड्राइवर के नतीजों से मिलाए जाते हैं। तालिकाएँ तुलना के लिए उसकी गति भी देती हैं। एक
डेस्कटॉप ग्राफ़िक्स कार्ड है और दूसरा प्रोसेसर में बना GPU, इसलिए ये दो मशीनों की तुलना है, दो ड्राइवरों की नहीं।

| टेस्ट | RX 9070 XT | Apple M5 |
|---|---|---|
| FP32 में गुणा और जोड़ | 40 TFLOPS | 3.0 TFLOPS |
| 4 MiB के बफ़र पढ़ने और लिखने वाला कर्नेल | 3230 GB/s | 299 GB/s |
| 256 MiB के बफ़र पढ़ने और लिखने वाला कर्नेल | 575 GB/s | 130 GB/s |
| 4 MiB के बफ़र की कॉपी | 2220 GB/s | 300 GB/s |
| 256 MiB के बफ़र की कॉपी | 574 GB/s | 133 GB/s |
| 1000 ड्रॉ कॉल | 1.11 ms | 0.25 ms |
| 10000 ड्रॉ कॉल | 11.2 ms | 0.77 ms |
| 131072 त्रिभुजों की एक्सेलेरेशन स्ट्रक्चर बनाना | 23 ms | 3.9 ms |
| 131072 त्रिभुजों की पहाड़ियों पर किरणें, कैमरे से | 6700 मिलियन/s | 3950 मिलियन/s |
| 131072 त्रिभुजों की पहाड़ियों पर किरणें, रैंडम दिशाओं में | 2080 मिलियन/s | 2650 मिलियन/s |
| 131072 बिखरे त्रिभुजों पर किरणें, कैमरे से | 878 मिलियन/s | 1570 मिलियन/s |
| 131072 बिखरे त्रिभुजों पर किरणें, रैंडम दिशाओं में | 514 मिलियन/s | 340 मिलियन/s |
| एक मेश की 2000 प्रतियों पर किरणें, कैमरे से | 1530 मिलियन/s | 1960 मिलियन/s |
| एक मेश की 2000 प्रतियों पर किरणें, रैंडम दिशाओं में | 721 मिलियन/s | 1040 मिलियन/s |

ट्रांसफ़र की गति में पढ़े और लिखे गए दोनों बाइट गिने जाते हैं। ड्रॉ कॉल में, एक्सेलेरेशन स्ट्रक्चर बनाने में और किरणों के छह में
से चार टेस्ट में M5 आगे है।

| कार्ड पर गेम | नतीजा |
|---|---|
| vkQuake (MoltenVK), `timedemo demo1`, 1920x1080 | 139.5 fps |
| vkQuake2, `timedemo` `demo1.dm2`, 5120x2880 | 247 fps |
| OpenMW RTX, Vulkan में path tracing, 1920x1080, गणना 1280x720 पर | 118.0 fps |

| MLX: मैट्रिक्स गुणा | RX 9070 XT | Apple M5 |
|---|---|---|
| 1024x1024, FP32 | 14.1 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP32 | 25.4 TFLOPS | 2.8 TFLOPS |
| 4096x4096, FP32 | 28.0 TFLOPS | 2.8 TFLOPS |
| 1024x1024, FP16 | 29.7 TFLOPS | 2.3 TFLOPS |
| 2048x2048, FP16 | 84.9 TFLOPS | 2.9 TFLOPS |
| 4096x4096, FP16 | 124.1 TFLOPS | 3.1 TFLOPS |

कार्ड पर MLX 0.34.0 चला। M5 पर MLX 0.32.1 चला, जैसा Homebrew उसे बनाता है, यानी M5 के न्यूरल एक्सेलेरेटर वाले कर्नेल के बिना; जिस
बिल्ड में वे हों, उसे नहीं मापा गया। जब एक या दोनों मैट्रिक्स ट्रांसपोज़ हों, तो FP32 कार्ड पर 14 से 31 TFLOPS पर चलता है।

प्रोग्राम हैं `test/metal-bench.m`, `test/ray-bench.m` और `test/mlx-matmul.cpp`।

## ज्ञात समस्याएँ

### मॉनिटर और मोड

- Tahoe पर जो डिस्प्ले बूट के समय कनेक्ट नहीं था, वह बाद में लगाने पर चालू नहीं होता: उसे कनेक्ट रखकर रीस्टार्ट करें।
  (`rdna4-accelbare=0` WindowServer को ख़ाली पोर्ट दिखाता है, जैसा Tahoe से पहले होता था, जहाँ यह काम करता है; Tahoe पर
  आज़माया नहीं गया।)
- बिना DSC के तेज़ DisplayPort मोड सिर्फ़ कार्ड के पहले DisplayPort कनेक्टर पर लगे बूट डिस्प्ले के लिए निकाले जाते हैं, 3840x2160
  तक। दूसरे कनेक्टरों पर, और ज़्यादा चौड़े मोड में, अगर kext की अपनी टेबल में टाइमिंग न हो तो डिस्प्ले धीमे मोड पर रहता है। मॉनिटर
  के नाम और लॉग की `modes:` लाइनों वाला issue उसे जुड़वाने के लिए काफ़ी है।
- Display Stream Compression (DSC, 120, 144 और 240 Hz पर 3840x2160 जैसे मोड के लिए) केवल DisplayPort बूट डिस्प्ले पर काम
  करता है, कार्ड के पहले DisplayPort कनेक्टर पर, और जब OpenCore कंसोल उसी मोड के आकार का हो। अगर केवल यही डिस्प्ले जुड़ा हो, तो छोटा कंसोल भी काफ़ी है। दूसरे डिस्प्ले के साथ 240 Hz
  पर 4K मोड ग़ायब हो सकता है। DSC दूसरे डिस्प्ले पर काम नहीं करता।
- DisplayPort बूट डिस्प्ले पर OpenCore कंसोल से बड़े मोड केवल तब काम करते हैं, जब वही अकेला कनेक्टेड डिस्प्ले हो। HDMI
  बूट डिस्प्ले कंसोल के आकार पर ही रहता है, पैसिव DP++ अडैप्टर के पीछे लगे 4K मॉनिटर को छोड़कर। OpenCore के
  `Resolution` को `Max` पर सेट करने से दोनों से बचा जा सकता है।
- DisplayPort MST नहीं है (daisy-chain किए गए मॉनिटर, MST हब और डॉक)।
- HDMI 2.1 (FRL) नहीं है: HDMI 600 MHz पर रुक जाता है, यानी 60 Hz पर 3840x2160।
- HDR केवल ऐसे DisplayPort बूट डिस्प्ले पर चलता है जिसका EDID HDR10 लेता हो, और mastering डेटा मॉनिटर पर छोड़ा गया है।
- HDMI पर ऑडियो नहीं है।

### ग्राफ़िक्स, कंप्यूट और वीडियो

- शेडर से एन्कोड किए गए कमांड चलाने पर CPU को कार्ड का इंतज़ार करना पड़ता है, हर बार एक बार। tessellation वाले ड्रॉ पर भी,
  जब तक कार्ड उसके factor लिख रहा हो।
- पैरावर्चुअल मोड (`rdna4-accel=0 rdna4-pvgpu=1`) में रे ट्रेसिंग, Metal heap, आर्ग्युमेंट बफ़र या इनडायरेक्ट कमांड बफ़र नहीं हैं,
  और प्रति स्टेज अधिकतम 16 टेक्सचर हैं, इसलिए Chrome का WebGL नहीं चलता। नेटिव ड्राइवर (डिफ़ॉल्ट) में ये सब हैं।
- कार्ड पर OpenGL के लिए Tahoe 26.6.2 का रेंडरर चाहिए; Tahoe के दूसरे संस्करणों पर OpenGL सॉफ़्टवेयर में चलता है।
- पहले से चल रहे फ़्रेम को बीच में नहीं रोका जा सकता: कार्ड एक ऐप के ग्राफ़िक्स काम से दूसरे के काम पर केवल दो जॉब के बीच जाता है,
  इसलिए भारी गेम से डेस्कटॉप अटक-अटककर चल सकता है। जो ड्रॉ कभी ख़त्म नहीं होता, वह कार्ड को लगभग दो सेकंड रोके
  रखता है, फिर उसे ख़त्म कर दिया जाता है और उसके ऐप को बताया जाता है।
- Chromium और Electron की विंडो में कभी-कभी किसी पुरानी तस्वीर के 64-पिक्सेल ब्लॉक दिखते हैं (issue #114)।
- ब्राउज़र के वीडियो में फ़्रेम छूट सकते हैं, यह एक ही डिस्प्ले के साथ देखा गया है (issue #112); रिपोर्ट करने वाले को
  `rdna4-headvbl=1` से मदद मिली।
- जो VP9 या AV1 स्ट्रीम key फ़्रेम के बीच में आकार बदलती है (reference scaling), वह डिकोड नहीं होती, और न ही AV1 का
  super-resolution। key फ़्रेम पर आकार बदलना काम करता है।
- HDCP: सुरक्षित कॉन्टेंट (Apple TV ऐप की ख़रीदारी और रेंटल, Safari में DRM स्ट्रीम) नहीं चलता। DisplayPort मॉनिटर का लिंक HDCP
  2.2 या 1.4 से एन्क्रिप्ट होता है, अगर मॉनिटर इसे सपोर्ट करता है (`rdna4-hdcp=0` इसे बंद करता है;
  [docs/hdcp-plan.md](../hdcp-plan.md)); HDMI पर HDCP नहीं है। वैसे भी FairPlay के ड्राइवर का अपना वीडियो डिकोड स्वीकार करने की
  संभावना कम है (issue #109)।

### मशीनें और कार्ड

- कार्ड को फ़र्मवेयर का प्राइमरी डिस्प्ले होना चाहिए। जब कोई दूसरा GPU प्राइमरी हो (जैसे Intel iGPU), तो ड्राइवर के कंप्यूट और
  Metal शुरू नहीं होते।
- मेमोरी क्लॉक अपने सबसे ऊँचे लेवल पर रहता है, जिससे idle में पावर ज़्यादा लगती है, जब बूट डिस्प्ले के अलावा कोई डिस्प्ले 4K पर चल
  रहा हो, जब बूट डिस्प्ले का मोड 600 MHz से ऊपर हो (144 Hz पर 4K), और उन मोड में जिनका vertical blank 600 us से छोटा हो (ज़्यादातर
  ऊँचे रिफ़्रेश रेट, और reduced blanking वाले कई 60 Hz मोड)। डिस्प्ले के स्लीप में रहने पर इसे छोड़ दिया जाता है।
- Navi 44 कार्ड (RX 9060 XT, RX 9060) केवल यूज़र की मशीनों पर चले हैं। उनमें से एक पर डिस्प्ले सेट अप करते समय WindowServer
  रुक जाता है (issue #42)।
- Sequoia 15.8.3 में एक RX 9070 GRE पर Weather.app खुलते ही बंद हो जाता है (issue #108)।
- VM को पासथ्रू किए जाने पर (Proxmox, VFIO) कार्ड होस्ट को फ़्रीज़ कर सकता है, जब macOS शट डाउन या रीस्टार्ट हो चुका हो और VM
  फिर से शुरू हो (issue #130)।
- एक RX 9070 XT (Tahoe 26.7.5) पर Resizable BAR चालू होने पर Metal शुरू नहीं होता, और बंद होने पर 4K डिस्प्ले टिमटिमाता
  है। कारण अभी पता नहीं है (issue #201)।

## लाइसेंस

AMDRadeonRDNA4 [BSD 3-Clause License](../../LICENSE) के तहत जारी किया गया है, कॉपीराइट (c) 2026 Sunneva N. Mariu। रिलीज़ में अपने
अलग लाइसेंस वाले कंपोनेंट भी होते हैं, जिनमें AMD का फ़र्मवेयर शामिल है: [docs/licenses.md](../licenses.md) में उनकी सूची है।
`emu/` का QEMU डिवाइस GPL-2.0-or-later है और उसका GOP ड्राइवर BSD-2-Clause-Patent; दोनों में से कोई भी रिलीज़ में नहीं है।
