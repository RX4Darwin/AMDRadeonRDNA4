#!/bin/sh
# package.sh <product dir> <version> [1|0]: AMDRadeonRDNA4-<version>.pkg in the product dir (`make package`; docs/packaging-plan.md), from the
# driver bundle `make metal-driver` and the kext `make kext` built, and AMDRadeonRDNA4-<version>.dmg with that package and a read-me on it.
# The components of the one installer:
#   kext    (chosen)    AMDRadeonRDNA4.kext into the EFI partition OpenCore booted from, with its settings in config.plist: efi.sh finds the
#                       partition, mounts it, keeps a backup on it (kext-scripts.sh). First in the installer: what it cannot do on this
#                       EFI stops the installation before anything else has changed
#   core    (required)  /Library/GPUBundles/AMDRadeonRDNA4MTLDriver.bundle; the LaunchDaemons org.rdna4.air2amdgpu (the shader translator
#                       for WindowServer, whose sandbox cannot start it), org.rdna4.iop (CoreDisplay's setup each boot) and org.rdna4.fan
#                       (RDNA4Gadget's fan settings, at boot and when /Library/Application Support/AMDRadeonRDNA4/fan.conf changes), all run
#                       from the bundle's Contents/Helpers; /usr/local/bin/rdna4-run
#   logd    (chosen)    the LaunchDaemon org.rdna4.logd: each boot's kernel log in /var/log/rdna4
#   vulkan  (chosen)    RADV's manifest in /usr/local/share/vulkan/icd.d, where Khronos's Vulkan loader looks, and Mesa's Anti-Lag
#                       layer's in implicit_layer.d
#   gadget  (chosen)    /Applications/RDNA4Gadget.app, the menu bar app (`make gadget`); left out by a third argument of 0
#                       (`make package GADGET=0`), for a Mac without Xcode, which the app needs
# The scripts stop and remove what the per-component install.sh scripts of 0.3 put in place first. Unsigned (packaging-plan.md:
# no Developer ID while the driver needs AMFI relaxed).
set -eu
dir=${1:?usage: package.sh <product dir> <version>}
version=${2:?usage: package.sh <product dir> <version>}
case ${3:-1} in   # (the Makefile's GADGET)
	1) gadget=gadget ;;
	0) gadget= ;;
	*) echo "package.sh: GADGET is 1, or 0 for a package without the menu bar app, not $3" >&2; exit 1 ;;
esac
bundle=AMDRadeonRDNA4MTLDriver.bundle
installed=/Library/GPUBundles/$bundle
helpers=$installed/Contents/Helpers
id=com.rx4darwin.AMDRadeonRDNA4
[ -f "$dir/$bundle/Contents/MacOS/AMDRadeonRDNA4MTLDriver" ] || { echo "no $dir/$bundle: make metal-driver" >&2; exit 1; }
[ -x "$dir/$bundle/Contents/Helpers/air2amdgpu" ] || { echo "the bundle has no translator: make metal-helper, then make metal-driver" >&2; exit 1; }
kext=$dir/AMDRadeonRDNA4.kext
[ -f "$kext/Contents/MacOS/AMDRadeonRDNA4" ] || { echo "no $kext: make kext" >&2; exit 1; }
[ -f "$kext/Contents/Resources/LICENSE.amdgpu" ] || { echo "the kext was built without AMD's firmware: tools/build/fetch-firmware.sh, then make kext" >&2; exit 1; }
# (build.sh signs the app last: one that a failed build left behind does not verify)
[ -z "$gadget" ] || codesign --verify "$dir/RDNA4Gadget.app" 2> /dev/null || { echo "no finished $dir/RDNA4Gadget.app: make gadget" >&2; exit 1; }

w=$dir/pkg
rm -rf "$w"
mkdir -p "$w"

# A LaunchDaemon plist: daemon <file> <label> <program args...> -- <extra keys>
daemon() {
	file=$1 label=$2
	shift 2
	{
		echo '<?xml version="1.0" encoding="UTF-8"?>'
		echo '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">'
		echo '<plist version="1.0">'
		echo '<dict>'
		echo "	<key>Label</key><string>$label</string>"
		printf '	<key>ProgramArguments</key><array>'
		while [ "$1" != -- ]; do
			printf '<string>%s</string>' "$1"
			shift
		done
		shift
		echo '</array>'
		echo '	<key>RunAtLoad</key><true/>'
		for k in "$@"; do
			echo "	$k"
		done
		echo '</dict>'
		echo '</plist>'
	} > "$file"
	plutil -lint -s "$file"
}

# core
r=$w/core-root
mkdir -p "$r/Library/GPUBundles" "$r/Library/LaunchDaemons" "$r/usr/local/bin"
cp -R "$dir/$bundle" "$r/Library/GPUBundles/"
cp tools/package/uninstall.sh tools/package/efi.sh "$r/Library/GPUBundles/$bundle/Contents/Resources/"
codesign -s - -f "$r/Library/GPUBundles/$bundle" > /dev/null 2>&1   # (the scripts are part of its resources)
daemon "$r/Library/LaunchDaemons/org.rdna4.air2amdgpu.plist" org.rdna4.air2amdgpu "$helpers/air2amdgpu" --serve -- \
	'<key>KeepAlive</key><true/>' '<key>ProcessType</key><string>Interactive</string>' '<key>ThrottleInterval</key><integer>10</integer>' \
	'<key>StandardErrorPath</key><string>/var/log/rdna4-air2amdgpu.log</string>'
daemon "$r/Library/LaunchDaemons/org.rdna4.fan.plist" org.rdna4.fan "$helpers/rdna4-fan-apply" -- \
	'<key>WatchPaths</key><array><string>/Library/Application Support/AMDRadeonRDNA4/fan.conf</string></array>' \
	'<key>StandardErrorPath</key><string>/var/log/rdna4-fan.log</string>' '<key>StandardOutPath</key><string>/var/log/rdna4-fan.log</string>'
daemon "$r/Library/LaunchDaemons/org.rdna4.iop.plist" org.rdna4.iop "$helpers/rdna4-iop" -- \
	'<key>StandardOutPath</key><string>/var/log/rdna4-iop.log</string>' '<key>StandardErrorPath</key><string>/var/log/rdna4-iop.log</string>'
ln -s "$helpers/rdna4-run" "$r/usr/local/bin/rdna4-run"
# VideoToolbox's HEVC encoder loads an AMD accelerator's driver from this fixed path (src/gpubundle/install.sh)
mkdir -p "$r/Library/GPUBundles/AMDRadeonVADriver2.bundle/Contents/MacOS"
ln -s "$installed/Contents/MacOS/AMDRadeonRDNA4MTLDriver" "$r/Library/GPUBundles/AMDRadeonVADriver2.bundle/Contents/MacOS/AMDRadeonVADriver2"
# (No /Library/Video/Plug-Ins link for the VideoToolbox decoder plug-in: macOS loads plug-ins from there only when Apple signed
# them; the Metal driver registers the plug-in's decoders itself, docs/vcn-plan.md route 4.)

# logd
r=$w/logd-root
mkdir -p "$r/Library/LaunchDaemons"
daemon "$r/Library/LaunchDaemons/org.rdna4.logd.plist" org.rdna4.logd "$helpers/rdna4-logd" -- \
	'<key>KeepAlive</key><true/>' '<key>ThrottleInterval</key><integer>30</integer>'

# vulkan
r=$w/vulkan-root
mkdir -p "$r/usr/local/share/vulkan/icd.d"
cp "$dir/$bundle/Contents/Resources/radeon_icd.json" "$r/usr/local/share/vulkan/icd.d/radeon_icd.json"
if [ -f "$dir/$bundle/Contents/Resources/VkLayer_MESA_anti_lag.json" ]; then   # (Anti-Lag 2: loaded while RDNA4Gadget's switch is on)
	mkdir -p "$r/usr/local/share/vulkan/implicit_layer.d"
	cp "$dir/$bundle/Contents/Resources/VkLayer_MESA_anti_lag.json" "$r/usr/local/share/vulkan/implicit_layer.d/"
fi

# gadget
if [ -n "$gadget" ]; then
r=$w/gadget-root
mkdir -p "$r/Applications"
cp -R "$dir/RDNA4Gadget.app" "$r/Applications/"
# in /Applications even where another copy of it is (pkgbuild makes an app relocatable: the installer would update that one instead)
pkgbuild --analyze --root "$r" "$w/gadget-components.plist" > /dev/null
plutil -replace 0.BundleIsRelocatable -bool NO "$w/gadget-components.plist"
fi

# scripts: preinstall stops and removes the old pieces and this component's daemons, postinstall starts them
script() {
	mkdir -p "$w/$1-scripts"
	printf '#!/bin/sh\n# %s %s (tools/package/package.sh)\n%s\nexit 0\n' "$1" "$2" "$3" > "$w/$1-scripts/$2"
	chmod 755 "$w/$1-scripts/$2"
}
script core preinstall '
for l in org.rdna4.air2amdgpu org.rdna4.iop org.rdna4.fan com.hackintosh.AMDRadeonRDNA4.air2amdgpu; do launchctl bootout system/$l 2> /dev/null; done
rm -f /Library/LaunchDaemons/com.hackintosh.AMDRadeonRDNA4.air2amdgpu.plist /usr/local/libexec/rdna4-air2amdgpu /usr/local/libexec/rdna4-iop
rm -rf /Library/GPUBundles/AMDRadeonRDNA4Metal.bundle /Library/Frameworks/AMDRadeonRDNA4.framework '"$installed"
script core postinstall '
# RDNA4Gadget writes the fan settings here as an administrator (group admin), org.rdna4.fan applies them as root
d="/Library/Application Support/AMDRadeonRDNA4"
mkdir -p "$d" && touch "$d/fan.conf" && chown root:admin "$d" "$d/fan.conf" && chmod 775 "$d" && chmod 664 "$d/fan.conf"
for l in org.rdna4.air2amdgpu org.rdna4.iop org.rdna4.fan; do launchctl bootstrap system /Library/LaunchDaemons/$l.plist; done'
mkdir -p "$w/kext-scripts"
cp tools/package/kext-scripts.sh "$w/kext-scripts/preinstall"
cp tools/package/kext-scripts.sh "$w/kext-scripts/postinstall"
chmod 755 "$w/kext-scripts/preinstall" "$w/kext-scripts/postinstall"
cp tools/package/efi.sh "$w/kext-scripts/"
cp -R "$kext" "$w/kext-scripts/"
script logd preinstall '
launchctl bootout system/org.rdna4.logd 2> /dev/null
rm -f /usr/local/libexec/rdna4-logd'
script logd postinstall '
launchctl bootstrap system /Library/LaunchDaemons/org.rdna4.logd.plist'
script gadget preinstall '
rm -rf "/Applications/RDNA4 Gadget.app"'   # (its name before 0.5.0)

# (pkgutil lists ._ entries: the files' com.apple.provenance attribute, which macOS sets again at once; the installer writes them back
# as attributes, not as files)
pkgbuild --quiet --nopayload --scripts "$w/kext-scripts" --identifier "$id.kext" --version "$version" "$w/kext.pkg"
for c in core logd vulkan $gadget; do
	scripts= components=
	[ -d "$w/$c-scripts" ] && scripts="--scripts $w/$c-scripts"
	[ -f "$w/$c-components.plist" ] && components="--component-plist $w/$c-components.plist"
	# shellcheck disable=SC2086
	pkgbuild --quiet --root "$w/$c-root" $scripts $components --identifier "$id.$c" --version "$version" --install-location / \
		--ownership recommended "$w/$c.pkg"
done

mkdir -p "$w/resources" "$w/dmg"
sed "s/@VERSION@/$version/g" tools/package/after-install.txt > "$w/resources/after-install.txt"
cat > "$w/distribution.xml" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
	<title>AMDRadeonRDNA4 $version</title>
	<options customize="allow" require-scripts="true" hostArchitectures="x86_64" rootVolumeOnly="true"/>
	<os-version min="26.0"/>
	<conclusion file="after-install.txt" mime-type="text/plain"/>
	<choices-outline>
		<line choice="kext"/>
		<line choice="core"/>
		<line choice="logd"/>
		<line choice="vulkan"/>
		<line choice="gadget"/>
	</choices-outline>
	<choice id="kext" title="Kernel extension" description="AMDRadeonRDNA4.kext on the EFI partition OpenCore started from, with its settings in config.plist. The installer finds and mounts the partition and keeps a backup of config.plist and of the old kext on it. Untick it to install the kext by hand: see the README." selected="true">
		<pkg-ref id="$id.kext"/>
	</choice>
	<choice id="core" title="Metal driver" description="The Metal driver with the kext's runtime client, the shader translator and the display setup (required)." enabled="false" selected="true">
		<pkg-ref id="$id.core"/>
	</choice>
	<choice id="logd" title="Boot logs" description="Each boot's kernel log in /var/log/rdna4, for bug reports." selected="true">
		<pkg-ref id="$id.logd"/>
	</choice>
	<choice id="vulkan" title="Vulkan (RADV)" description="Mesa's Vulkan driver for programs that use Khronos's Vulkan loader." selected="true">
		<pkg-ref id="$id.vulkan"/>
	</choice>
	<choice id="gadget" title="RDNA4Gadget" description="A menu bar app with the card's temperature and power, and driver updates. In /Applications." selected="true">
		<pkg-ref id="$id.gadget"/>
	</choice>
	<pkg-ref id="$id.kext" version="$version">kext.pkg</pkg-ref>
	<pkg-ref id="$id.core" version="$version" onConclusion="RequireRestart">core.pkg</pkg-ref>
	<pkg-ref id="$id.logd" version="$version">logd.pkg</pkg-ref>
	<pkg-ref id="$id.vulkan" version="$version">vulkan.pkg</pkg-ref>
	<pkg-ref id="$id.gadget" version="$version">gadget.pkg</pkg-ref>
</installer-gui-script>
EOF
if [ -z "$gadget" ]; then   # (without the app: its line, its choice and its package go)
	sed -e '/<line choice="gadget"\/>/d' -e '/<choice id="gadget"/,/<\/choice>/d' -e '/gadget\.pkg/d' "$w/distribution.xml" > "$w/d.xml"
	mv "$w/d.xml" "$w/distribution.xml"
fi
productbuild --quiet --distribution "$w/distribution.xml" --package-path "$w" --resources "$w/resources" "$dir/AMDRadeonRDNA4-$version.pkg"

# the disk image
cp "$dir/AMDRadeonRDNA4-$version.pkg" LICENSE "$w/dmg/"
sed "s/@VERSION@/$version/g" tools/package/read-me.txt > "$w/dmg/Read Me.txt"
rm -f "$dir/AMDRadeonRDNA4-$version.dmg"
hdiutil create -quiet -volname "AMDRadeonRDNA4 $version" -srcfolder "$w/dmg" -fs HFS+ -format UDZO "$dir/AMDRadeonRDNA4-$version.dmg"
echo "Built $dir/AMDRadeonRDNA4-$version.pkg and .dmg"
