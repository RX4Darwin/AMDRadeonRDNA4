//
//  kextwatch.hpp
//  AMDRadeonRDNA4
//
//  Kext-load notices (plugin.cpp). By default Lilu's (onKextLoadForce). With rdna4-kextpoll=1 our own poll of the kernel's
//  kext list alone, the first step away from Lilu's plugin API (docs/lilu-independence.md section 7.4, step 2); Lilu's
//  patcher still solves and routes either way.
//

#pragma once

#include <Headers/kern_api.hpp>

// handler(user, patcher, the info's loadIndex, the kext's address, its size) once for each of `infos` that loads.
void rdna4WatchKexts(KernelPatcher::KextInfo *infos, size_t num, LiluAPI::t_kextLoaded handler, void *user);
