#!/bin/sh
# Build the Metal driver bundle (x86_64, macOS 13+: MTLBuffer.gpuAddress), everything of the driver's user space in one place
# (docs/packaging-plan.md), into the product dir:
#   AMDRadeonRDNA4MTLDriver.bundle/Contents/
#       MacOS/AMDRadeonRDNA4MTLDriver     the Metal driver (Metal's loader finds it by the kext's MetalPluginName)
#       Frameworks/AMDRadeonRDNA4.framework  librdna4, the kext's runtime client, linked by the driver (@rpath), with the user-space
#                                         headers and its Info.plist (version, the kext ABI it was built for)
#       Frameworks/libvulkan_radeon.dylib RADV, when `make mesa` built it; Resources/radeon_icd.json names it where it is installed
#       PlugIns/RDNA4VideoDecoders.bundle the VideoToolbox decoder plug-in (H.264, VP9, AV1 on the VCN, motion JPEG on the JPEG decoder)
#       and the AV1 encoder (RDNA4VTEncoder.mm)
#       Helpers/                          air2amdgpu (when `make metal-helper` built it), rdna4-run, rdna4-iop, rdna4-logd
#       Resources/rdna4.metallib          the driver's own functions (rdna4.metal)
#       Resources/fsr3.metallib           AMD FSR 3.1's upscaler for MetalFX's temporal scaler (tools/gen/build-fsr3.sh)
# Everything stays inside /Library/GPUBundles: WindowServer's sandbox maps libraries from there but not from /Library/Frameworks
# ("file system sandbox blocked mmap()", 2026-11-22: no desktop with the driver linked against a framework there).
# Also the test functions Build/native/probe.metallib. Signed ad hoc. The Command Line Tools are enough (tools/metal/metalc.m).
set -eu
cd "$(dirname "$0")/../.."
make -s userspace
dir=$(make -s product-dir)
version=$(sed -n 's/^VERSION *= *//p' Makefile)
name=AMDRadeonRDNA4MTLDriver
inc='-Isrc/kext/include -Isrc/kext/gfx -Isrc/kext/pvgpu -Isrc/kext/shaders -Isrc/gpubundle/include -Isrc/gpubundle/driver -Isrc/gpubundle/helpers/air2amdgpu -Isrc/gpubundle/vcn -Isrc/gpubundle/vcn/av1 -Isrc/gpubundle/vcn/avc -Isrc/gpubundle/vcn/jpeg -Isrc/gpubundle/vcn/vp9'
installed=/Library/GPUBundles/$name.bundle
out=$dir/$name.bundle
c=$out/Contents
rm -rf "$out"
mkdir -p "$c/MacOS" "$c/Frameworks" "$c/Helpers" "$c/Resources" Build/native
sed "s/@VERSION@/$version/" src/gpubundle/driver/Info.plist > "$c/Info.plist"

# AMDRadeonRDNA4.framework, embedded: Versions/A/{AMDRadeonRDNA4, Headers, Resources/Info.plist}, the usual symlinks
fw=$c/Frameworks/AMDRadeonRDNA4.framework
a=$fw/Versions/A
abi=$(sed -n 's/^#define RDNA4_COMPUTE_ABI[^0-9]*\([0-9]*\)u.*/\1/p' src/kext/include/rdna4compute.h)
mkdir -p "$a/Headers" "$a/Resources"
clang -x c -arch x86_64 -mmacosx-version-min=13.0 -std=c11 -O3 -flto=thin -Wall $inc -dynamiclib \
	-install_name @rpath/AMDRadeonRDNA4.framework/Versions/A/AMDRadeonRDNA4 -current_version "$version" -compatibility_version 1 \
	src/gpubundle/lib/librdna4.c -framework IOKit -framework CoreFoundation -o "$a/AMDRadeonRDNA4"
cp src/gpubundle/include/librdna4.h src/kext/include/rdna4compute.h src/kext/include/rdna4vulkan.h "$a/Headers/"
sed -i '' 's/#include "rdna4compute.h"/#include <AMDRadeonRDNA4\/rdna4compute.h>/' "$a/Headers/librdna4.h"
echo '#include <AMDRadeonRDNA4/librdna4.h>   /* the kext runtime client (librdna4.h) and its user-space ABI (rdna4compute.h) */' > "$a/Headers/AMDRadeonRDNA4.h"
sed -e "s/@VERSION@/$version/" -e "s/@ABI@/$abi/" src/gpubundle/lib/Framework-Info.plist > "$a/Resources/Info.plist"
ln -s A "$fw/Versions/Current"
for l in AMDRadeonRDNA4 Headers Resources; do
	ln -s "Versions/Current/$l" "$fw/$l"
done
clang++ -std=c++17 -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -O3 -flto=thin -Wall -Wno-protocol -Wno-objc-protocol-property-synthesis -Wno-objc-protocol-method-implementation -bundle \
	$inc -Ilib/Mesa/include -Ilib/Mesa/src -Ilib/Mesa/src/gallium/auxiliary lib/Mesa/src/gallium/auxiliary/tessellator/tessellator.cpp src/gpubundle/driver/RDNA4MTLDevice.mm src/gpubundle/driver/RDNA4FXTemporal.mm src/gpubundle/vcn/RDNA4VA.mm src/gpubundle/vcn/hevc/RDNA4VAHevc.mm src/gpubundle/vcn/avc/RDNA4VAH264.mm src/gpubundle/vcn/avc/RDNA4H264Decoder.mm src/gpubundle/vcn/avc/RDNA4H264.cpp src/gpubundle/vcn/vp9/RDNA4VP9.cpp src/gpubundle/vcn/vp9/RDNA4VP9Decoder.mm src/gpubundle/vcn/RDNA4Encoder.mm src/gpubundle/vcn/RDNA4VkVideo.mm src/gpubundle/vcn/jpeg/RDNA4JPEG.cpp src/gpubundle/vcn/jpeg/RDNA4JpegDecoder.mm -F"$c/Frameworks" -framework AMDRadeonRDNA4 -Wl,-rpath,@loader_path/../Frameworks \
	-framework Foundation -framework Metal -framework IOKit -framework IOSurface -framework QuartzCore -framework CoreVideo -o "$c/MacOS/$name"

# The VideoToolbox decoder plug-in (route 4, docs/vcn-plan.md): H.264, VP9 and AV1 on the card's VCN through RADV, motion JPEG
# on its JPEG decoder (docs/jpeg-plan.md). VideoToolbox looks for it in
# /Library/Video/Plug-Ins (the package links it there); its interface is private, its symbols found when it is loaded.
p=$c/PlugIns/RDNA4VideoDecoders.bundle/Contents
mkdir -p "$p/MacOS"
sed "s/@VERSION@/$version/" src/gpubundle/vcn/videotoolbox/VTDecoder-Info.plist > "$p/Info.plist"
clang++ -std=c++17 -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -O2 -Wall -bundle -undefined dynamic_lookup $inc -Ilib/Mesa/include \
	src/gpubundle/vcn/videotoolbox/RDNA4VTDecoder.mm src/gpubundle/vcn/videotoolbox/RDNA4VTEncoder.mm src/gpubundle/vcn/RDNA4Encoder.mm src/gpubundle/vcn/avc/RDNA4H264.cpp src/gpubundle/vcn/avc/RDNA4H264Decoder.mm src/gpubundle/vcn/vp9/RDNA4VP9.cpp src/gpubundle/vcn/vp9/RDNA4VP9Decoder.mm src/gpubundle/vcn/av1/RDNA4AV1.cpp src/gpubundle/vcn/RDNA4VkVideo.mm \
	src/gpubundle/vcn/jpeg/RDNA4JPEG.cpp src/gpubundle/vcn/jpeg/RDNA4JpegDecoder.mm \
	-framework Foundation -framework CoreMedia -framework CoreVideo -framework VideoToolbox -framework IOSurface -framework IOKit -o "$p/MacOS/RDNA4VideoDecoders"

for p in "$dir/bin/rdna4-run" "$dir/bin/rdna4-iop" "$dir/bin/rdna4-logd" Build/m3/x86_64/air2amdgpu; do
	if [ -x "$p" ]; then cp "$p" "$c/Helpers/"; else echo "build.sh: $p not built, left out of Helpers/" >&2; fi
done
cp src/gpubundle/helpers/rdna4-fan-apply.sh "$c/Helpers/rdna4-fan-apply"   # (RDNA4Gadget's fan settings, as root: the LaunchDaemon org.rdna4.fan)
if [ -f "$dir/bin/libvulkan_radeon.dylib" ]; then
	cp "$dir/bin/libvulkan_radeon.dylib" "$c/Frameworks/"
	cat > "$c/Resources/radeon_icd.json" <<EOF
{
	"file_format_version": "1.0.1",
	"ICD": { "library_path": "$installed/Contents/Frameworks/libvulkan_radeon.dylib", "api_version": "1.4.363" }
}
EOF
else
	echo "build.sh: $dir/bin/libvulkan_radeon.dylib not built (make mesa), left out" >&2
fi
# Mesa's Anti-Lag layer (Anti-Lag 2 for Vulkan games): its manifest is an implicit layer's, loaded while ENABLE_LAYER_MESA_ANTI_LAG=1
# (RDNA4Gadget sets it for the session); the package puts it where Khronos's loader looks
if [ -f "$dir/bin/libVkLayer_MESA_anti_lag.dylib" ]; then
	cp "$dir/bin/libVkLayer_MESA_anti_lag.dylib" "$c/Frameworks/"
	sed "s|@library_path@|$installed/Contents/Frameworks/libVkLayer_MESA_anti_lag.dylib|" \
		lib/Mesa/src/vulkan/anti-lag-layer/VkLayer_MESA_anti_lag.json.in > "$c/Resources/VkLayer_MESA_anti_lag.json"
fi

# Apple's metal compiler comes with Xcode, not with the Command Line Tools: without it the compiler macOS has for apps makes the
# shader files (tools/metal/metalc.m), for this macOS and later ones.
metalc=
if ! xcrun -sdk macosx metal --version > /dev/null 2>&1; then
	metalc=Build/native/metalc
	xcrun -sdk macosx clang -O2 -fobjc-arc -undefined dynamic_lookup tools/metal/metalc.m -framework Foundation -framework Metal -o "$metalc"
fi
metallib() {   # <in.metal> <out.metallib>
	if [ -n "$metalc" ]; then
		"$metalc" "$1" "$2"
	else
		air=Build/native/$(basename "$1" .metal).air
		xcrun -sdk macosx metal -c "$1" -o "$air"
		xcrun -sdk macosx metallib "$air" -o "$2"
	fi
}
metallib src/gpubundle/metal/rdna4.metal "$c/Resources/rdna4.metallib"
# FSR 3.1's passes for the MetalFX temporal scaler (needs glslang and spirv-cross; without them the scaler is left out: nil)
if command -v glslangValidator > /dev/null && command -v spirv-cross > /dev/null; then
	METALC=$metalc sh tools/gen/build-fsr3.sh "$c/Resources/fsr3.metallib"
else
	echo "build.sh: glslangValidator or spirv-cross missing (brew install glslang spirv-cross): fsr3.metallib left out" >&2
fi
sh tools/package/licenses.sh bundle "$out"
for f in "$c/Frameworks/"* "$c/Helpers/"* "$c/PlugIns/"*; do
	[ -e "$f" ] && codesign -s - -f "$f" > /dev/null 2>&1
done
codesign -s - -f "$out" > /dev/null
metallib test/native/probe.metal Build/native/probe.metallib
echo "built $out ($version) and Build/native/probe.metallib"
