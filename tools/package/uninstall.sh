#!/bin/sh
# Remove what AMDRadeonRDNA4's package installed (run as root):
#   sudo sh /Library/GPUBundles/AMDRadeonRDNA4MTLDriver.bundle/Contents/Resources/uninstall.sh
# Stops and removes the LaunchDaemons, removes the driver bundle, its VideoToolbox plug-in link, the HEVC encoder's link to it, RADV's manifest, the rdna4-run link and RDNA4Gadget.app, and forgets
# the package receipts. First it turns the kext off in the EFI's config.plist (efi.sh off): with the kext on, macOS would look for the driver
# at the next boot. An EFI it cannot find is left to you, and it says so.
set -eu
[ "$(id -u)" -eq 0 ] || { echo "run with sudo" >&2; exit 1; }
kext=off
sh "$(dirname "$0")/efi.sh" off || kext=on
for l in org.rdna4.air2amdgpu org.rdna4.iop org.rdna4.logd org.rdna4.fan; do
	launchctl bootout "system/$l" 2> /dev/null || true
	rm -f "/Library/LaunchDaemons/$l.plist"
done
rm -f /Library/Video/Plug-Ins/RDNA4VideoDecoders.bundle
rm -f /usr/local/share/vulkan/icd.d/radeon_icd.json /usr/local/share/vulkan/implicit_layer.d/VkLayer_MESA_anti_lag.json /usr/local/bin/rdna4-run
rm -rf /Library/GPUBundles/AMDRadeonRDNA4MTLDriver.bundle /Library/GPUBundles/AMDRadeonVADriver2.bundle /Applications/RDNA4Gadget.app "/Library/Application Support/AMDRadeonRDNA4"
for c in core logd vulkan gadget; do
	pkgutil --forget "com.rx4darwin.AMDRadeonRDNA4.$c" > /dev/null 2>&1 || true
done
echo "AMDRadeonRDNA4's user space removed."
if [ $kext = on ]; then
	echo "The kext is still on in the EFI: turn off its Kernel -> Add entry (AMDRadeonRDNA4.kext in EFI/OC/config.plist) before the next boot,"
	echo "or put the package of a matching release back."
fi
