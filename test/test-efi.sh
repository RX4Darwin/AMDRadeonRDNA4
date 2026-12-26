#!/bin/sh
# tools/package/efi.sh against throwaway EFIs: install, its way back, and what it must refuse.
set -eu
EFISH=$(cd "$(dirname "$0")/.." && pwd)/tools/package/efi.sh
T=$(mktemp -d "${TMPDIR:-/tmp}/rdna4-efi-test.XXXXXX")
DISKS=
trap 'for d in $DISKS; do hdiutil detach -force -quiet "/dev/${d%s*}"; done; rm -rf "$T"' EXIT
GUID=7C436110-AB2A-4BBB-A880-FE41995C9F82
PB=/usr/libexec/PlistBuddy
n=0
pass() { n=$((n + 1)); }
fail() { echo "test-efi: FAIL: $*" >&2; exit 1; }
get() { "$PB" -c "Print :$2" "$1" 2> /dev/null; }

fake_kext() {   # dir, version
	mkdir -p "$1/Contents/MacOS"
	"$PB" -c "Add :CFBundleVersion string $2" "$1/Contents/Info.plist" > /dev/null
	echo "$2" > "$1/Contents/MacOS/$(basename "$1" .kext)"
}
add_kext() {   # config, bundle, enabled
	i=$("$PB" -c "Print :Kernel:Add" "$1" | grep -c 'BundlePath' || true)
	"$PB" -c "Add :Kernel:Add:$i dict" -c "Add :Kernel:Add:$i:BundlePath string $2" -c "Add :Kernel:Add:$i:Enabled bool $3" "$1" > /dev/null
}
make_efi() {   # dir
	mkdir -p "$1/EFI/OC/Kexts"
	c=$1/EFI/OC/config.plist
	"$PB" -c "Add :Kernel:Add array" -c "Add :NVRAM:Add:$GUID dict" -c "Add :NVRAM:Delete:$GUID array" \
	      -c "Add :NVRAM:Add:$GUID:boot-args string -v keepsyms=1 rdna4-compute=3 rdna4-trace=1 rdna4-hdcp=1 agdpmod=pikera" \
	      -c "Add :NVRAM:Delete:$GUID: string csr-active-config" -c "Add :Misc:Security:SecureBootModel string Disabled" "$c" > /dev/null
	plutil -insert "NVRAM.Add.$GUID.csr-active-config" -data AwAAAA== "$c"   # (PlistBuddy would store the text itself)
	add_kext "$c" Lilu.kext true
	add_kext "$c" VirtualSMC.kext true
	add_kext "$c" WhateverGreen.kext true
	fake_kext "$1/EFI/OC/Kexts/Lilu.kext" 1.7.2
}
index() { i=0; while b=$(get "$1" "Kernel:Add:$i:BundlePath"); do [ "$b" = "$2" ] && { echo "$i"; return; }; i=$((i + 1)); done; echo none; }

mkdir "$T/new" "$T/newer"
fake_kext "$T/new/AMDRadeonRDNA4.kext" 1.0
fake_kext "$T/newer/AMDRadeonRDNA4.kext" 2.0
E=$T/efi; C=$E/EFI/OC/config.plist
make_efi "$E"
cp "$C" "$T/original.plist"

# A dry run writes nothing
sh "$EFISH" install --efi "$E" --kext "$T/new/AMDRadeonRDNA4.kext" --dry-run > /dev/null
cmp -s "$C" "$T/original.plist" && [ ! -e "$E/EFI/OC/Kexts/AMDRadeonRDNA4.kext" ] && [ ! -e "$E/rdna4-backups" ] || fail "the dry run wrote something"; pass

# A full EFI: refused before anything is written, the dry run included
for d in "" --dry-run; do
	if EFI_FREE_KB=100 sh "$EFISH" install --efi "$E" --kext "$T/new/AMDRadeonRDNA4.kext" $d > /dev/null 2> "$T/err"; then fail "install on a full EFI$d"; fi
	grep -q "KB free" "$T/err" || fail "no space message: $(cat "$T/err")"
	cmp -s "$C" "$T/original.plist" && [ ! -e "$E/EFI/OC/Kexts/AMDRadeonRDNA4.kext" ] && [ ! -e "$E/rdna4-backups" ] || fail "a full EFI got written to"; pass
done

# check on the untouched config fails
if sh "$EFISH" check --efi "$E" > /dev/null; then fail "check passed without the kext"; fi; pass

# install
sh "$EFISH" install --efi "$E" --kext "$T/new/AMDRadeonRDNA4.kext" > /dev/null
[ "$(index "$C" AMDRadeonRDNA4.kext)" = 1 ] || fail "the kext is not right after Lilu"; pass
[ "$(get "$C" "Kernel:Add:1:ExecutablePath")" = Contents/MacOS/AMDRadeonRDNA4 ] || fail "the entry's executable path"; pass
[ "$(get "$C" "Kernel:Add:$(index "$C" WhateverGreen.kext):Enabled")" = false ] || fail "WhateverGreen is still on"; pass
[ "$(get "$C" "NVRAM:Add:$GUID:boot-args")" = "-v keepsyms=1 rdna4-trace=1 rdna4-hdcp=1 amfi_get_out_of_my_way=0x1" ] || fail "boot-args: $(get "$C" "NVRAM:Add:$GUID:boot-args")"; pass
get "$C" "NVRAM:Delete:$GUID" | grep -q boot-args || fail "boot-args is not under NVRAM Delete"; pass
[ "$(plutil -extract "NVRAM.Add.$GUID.csr-active-config" raw -o - "$C")" = "AwAAAA==" ] || fail "csr-active-config changed"; pass
[ "$(get "$C" "Booter:Quirks:ResizeAppleGpuBars")" = 10 ] || fail "ResizeAppleGpuBars not set to 10"; pass
sh "$EFISH" check --efi "$E" > /dev/null || fail "check fails after the install"; pass
cp "$C" "$T/installed.plist"

# A second install changes nothing in the config, replaces the kext, and its way back returns to the first
sleep 1
sh "$EFISH" install --efi "$E" --kext "$T/newer/AMDRadeonRDNA4.kext" > /dev/null
[ "$("$PB" -c 'Print :Kernel:Add' "$C" | grep -c 'BundlePath = AMDRadeonRDNA4.kext')" = 1 ] || fail "a second entry"; pass
[ "$(cat "$E/EFI/OC/Kexts/AMDRadeonRDNA4.kext/Contents/MacOS/AMDRadeonRDNA4")" = 2.0 ] || fail "the kext was not replaced"; pass
cp "$C" "$T/before-full.plist"
if EFI_FREE_KB=10 sh "$EFISH" remove --efi "$E" > /dev/null 2>&1; then fail "remove on a full EFI"; fi
cmp -s "$C" "$T/before-full.plist" && [ -e "$E/rdna4-backups/latest" ] || fail "remove on a full EFI changed something"; pass
sh "$EFISH" remove --efi "$E" > /dev/null
cmp -s "$C" "$T/installed.plist" || fail "remove did not restore the first install's config"; pass
[ "$(cat "$E/EFI/OC/Kexts/AMDRadeonRDNA4.kext/Contents/MacOS/AMDRadeonRDNA4")" = 1.0 ] || fail "remove did not put the old kext back"; pass
if sh "$EFISH" remove --efi "$E" > /dev/null 2>&1; then fail "a second remove ran"; fi; pass

# The way back from a first install: the config byte for byte, no kext left in Kexts
E2=$T/efi2; C2=$E2/EFI/OC/config.plist
make_efi "$E2"
cp "$C2" "$T/original2.plist"
sh "$EFISH" install --efi "$E2" --kext "$T/new/AMDRadeonRDNA4.kext" > /dev/null
sh "$EFISH" remove --efi "$E2" > /dev/null
cmp -s "$C2" "$T/original2.plist" || fail "remove did not restore config.plist exactly"; pass
[ ! -e "$E2/EFI/OC/Kexts/AMDRadeonRDNA4.kext" ] || fail "the kext stayed in Kexts"; pass

# An entry before Lilu is moved after it
E3=$T/efi3; C3=$E3/EFI/OC/config.plist
make_efi "$E3"
"$PB" -c "Add :Kernel:Add:0 dict" -c "Add :Kernel:Add:0:BundlePath string AMDRadeonRDNA4.kext" -c "Add :Kernel:Add:0:Enabled bool false" "$C3" > /dev/null
sh "$EFISH" install --efi "$E3" --kext "$T/new/AMDRadeonRDNA4.kext" > /dev/null
[ "$(index "$C3" Lilu.kext)" = 0 ] && [ "$(index "$C3" AMDRadeonRDNA4.kext)" = 1 ] || fail "the entry before Lilu was not moved"; pass

# Refused, and nothing written: no Lilu; Lilu too old
E4=$T/efi4; C4=$E4/EFI/OC/config.plist
make_efi "$E4"
"$PB" -c "Delete :Kernel:Add:0" "$C4"
cp "$C4" "$T/nolilu.plist"
if sh "$EFISH" install --efi "$E4" --kext "$T/new/AMDRadeonRDNA4.kext" > /dev/null 2>&1; then fail "installed without Lilu"; fi
cmp -s "$C4" "$T/nolilu.plist" && [ ! -e "$E4/rdna4-backups" ] || fail "a refused install wrote something"; pass
E5=$T/efi5; C5=$E5/EFI/OC/config.plist
make_efi "$E5"
"$PB" -c "Set :CFBundleVersion 1.6.9" "$E5/EFI/OC/Kexts/Lilu.kext/Contents/Info.plist"
cp "$C5" "$T/oldlilu.plist"
if sh "$EFISH" install --efi "$E5" --kext "$T/new/AMDRadeonRDNA4.kext" > /dev/null 2>&1; then fail "installed with Lilu 1.6.9"; fi
cmp -s "$C5" "$T/oldlilu.plist" || fail "a refused install changed config.plist"; pass

# AMFIPass on: no amfi_get_out_of_my_way added
E6=$T/efi6; C6=$E6/EFI/OC/config.plist
make_efi "$E6"
add_kext "$C6" AMFIPass.kext true
sh "$EFISH" install --efi "$E6" --kext "$T/new/AMDRadeonRDNA4.kext" > /dev/null
case " $(get "$C6" "NVRAM:Add:$GUID:boot-args") " in *amfi_get_out*) fail "AMFI boot-arg added beside AMFIPass" ;; esac; pass

# Nothing left in boot-args is still a valid install
E7=$T/efi7; C7=$E7/EFI/OC/config.plist
make_efi "$E7"
add_kext "$C7" AMFIPass.kext true
"$PB" -c "Set :NVRAM:Add:$GUID:boot-args rdna4-compute=3" "$C7"
sh "$EFISH" install --efi "$E7" --kext "$T/new/AMDRadeonRDNA4.kext" > /dev/null || fail "an empty boot-args stopped the install"
[ -z "$(get "$C7" "NVRAM:Add:$GUID:boot-args")" ] || fail "boot-args should be empty"; pass

# Resizable BAR: 0 to 10 kept, -1 kept on macOS 26.5/26.6 (the kext lifts the 1 GiB cap) and set to 10 elsewhere, anything above 1 GiB
# set to 10; check refuses above 10 (macOS version:value:expected)
for r in 15.0:8:8 15.0:-1:10 26.6.2:-1:-1 26.6.2:13:10; do
	v=${r%%:*}; r=${r#*:}
	E8=$T/efi8-$v${r%%:*}; C8=$E8/EFI/OC/config.plist
	make_efi "$E8"
	"$PB" -c "Add :Booter:Quirks:ResizeAppleGpuBars integer ${r%%:*}" "$C8"
	[ "${r%%:*}" != 13 ] || RDNA4_EFI_MACOS=$v sh "$EFISH" check --efi "$E8" 2>&1 | grep -q "FAIL  ResizeAppleGpuBars is 13" || fail "check did not refuse ResizeAppleGpuBars 13"
	RDNA4_EFI_MACOS=$v sh "$EFISH" install --efi "$E8" --kext "$T/new/AMDRadeonRDNA4.kext" > /dev/null
	[ "$(get "$C8" "Booter:Quirks:ResizeAppleGpuBars")" = "${r#*:}" ] || fail "ResizeAppleGpuBars ${r%%:*} on macOS $v became $(get "$C8" "Booter:Quirks:ResizeAppleGpuBars")"; pass
done

# Installed again as it is: nothing written, so the way back stays the one from before the driver
E9=$T/efi9; C9=$E9/EFI/OC/config.plist
make_efi "$E9"
cp "$C9" "$T/original9.plist"
sh "$EFISH" install --efi "$E9" --kext "$T/new/AMDRadeonRDNA4.kext" > /dev/null
sleep 1
sh "$EFISH" install --efi "$E9" --kext "$T/new/AMDRadeonRDNA4.kext" | grep -q "already there" || fail "the same install was done twice"; pass
sh "$EFISH" remove --efi "$E9" > /dev/null
cmp -s "$C9" "$T/original9.plist" || fail "a repeated install lost the way back"; pass

# A vaulted EFI is refused
E10=$T/efi10
make_efi "$E10"
echo x > "$E10/EFI/OC/vault.plist"
if sh "$EFISH" install --efi "$E10" --kext "$T/new/AMDRadeonRDNA4.kext" > /dev/null 2>&1; then fail "installed on a vaulted EFI"; fi
[ ! -e "$E10/rdna4-backups" ] || fail "a vaulted EFI got written to"; pass

# Finding the EFI, on real FAT partitions (disk images): by OpenCore's boot-path, else the only one with an OpenCore; two are refused.
# Nothing stays mounted.
image() {   # name; sets DEV
	hdiutil create -quiet -size 24m -fs MS-DOS -volname "$1" -layout GPTSPUD "$T/$1.dmg"
	DEV=$(hdiutil attach -nomount "$T/$1.dmg" | awk '/Microsoft Basic Data/ { sub("/dev/", "", $1); print $1 }')
	[ -n "$DEV" ] || fail "no test disk"
	DISKS="$DISKS $DEV"
}
fill() { mkdir -p "$T/m"; diskutil mount -mountPoint "$T/m" "$1" > /dev/null; make_efi "$T/m"; diskutil unmount "$1" > /dev/null; }   # an OpenCore on it
unmounted() { for d in $DISKS; do [ -z "$(diskutil info -plist "$d" | plutil -extract MountPoint raw -o - -)" ] || fail "$d is still mounted"; done; }
image ONE; one=$DEV
image TWO; two=$DEV
export RDNA4_EFI_DISKS="$one $two" RDNA4_EFI_BOOT_PATH=
if sh "$EFISH" find > /dev/null 2>&1; then fail "found an OpenCore where there is none"; fi; pass
fill "$two"
[ "$(sh "$EFISH" find)" = "$two" ] || fail "the only OpenCore was not found"; pass
fill "$one"
if sh "$EFISH" install --kext "$T/new/AMDRadeonRDNA4.kext" > /dev/null 2> "$T/err"; then fail "one of two OpenCores was picked"; fi
grep -q "more than one" "$T/err" || fail "two OpenCores: $(cat "$T/err")"; pass
u=$(diskutil info -plist "$one" | plutil -extract DiskUUID raw -o - -)
export RDNA4_EFI_BOOT_PATH="PciRoot(0x0)/Pci(0x2,0x1)/NVMe(0x1,06-D8)/HD(1,GPT,$u,0x28,0x64000)/EFI\\OC\\OpenCore.efi%00"
[ "$(sh "$EFISH" find)" = "$one" ] || fail "boot-path's partition was not taken"; pass
sh "$EFISH" install --kext "$T/new/AMDRadeonRDNA4.kext" > /dev/null || fail "the install on a found EFI"
unmounted; pass
sh "$EFISH" check > /dev/null || fail "the found EFI's config does not check"; pass
sh "$EFISH" remove > /dev/null || fail "remove on a found EFI"
if sh "$EFISH" check > /dev/null; then fail "remove left the kext on"; fi
unmounted; pass

# off: the entry off, everything else as it was; again: nothing to do
sh "$EFISH" install --kext "$T/new/AMDRadeonRDNA4.kext" > /dev/null
sh "$EFISH" off > /dev/null || fail "off"
sh "$EFISH" off | grep -q "nothing was written" || fail "off twice"
diskutil mount readOnly -mountPoint "$T/m" "$one" > /dev/null
c=$T/m/EFI/OC/config.plist
[ "$(get "$c" "Kernel:Add:1:BundlePath"):$(get "$c" "Kernel:Add:1:Enabled")" = AMDRadeonRDNA4.kext:false ] || fail "off left the kext on"
[ "$(get "$c" "Kernel:Add:0:Enabled")" = true ] || fail "off turned Lilu off"
diskutil unmount "$one" > /dev/null
unmounted; pass

# The package's preinstall and postinstall, as package.sh puts them together: the first writes nothing, the second installs; on an EFI that
# cannot take the kext the first one fails
P=$T/scripts
mkdir "$P"
cp "$(dirname "$EFISH")/kext-scripts.sh" "$P/preinstall"
cp "$(dirname "$EFISH")/kext-scripts.sh" "$P/postinstall"
cp "$EFISH" "$P/"
cp -R "$T/newer/AMDRadeonRDNA4.kext" "$P/"
export COMMAND_LINE_INSTALL=1 RDNA4_EFI_LOG="$T/log"
sh "$P/preinstall" > /dev/null || fail "the package's preinstall"
if sh "$EFISH" check > /dev/null; then fail "the preinstall wrote something"; fi; pass
sh "$P/postinstall" > /dev/null || fail "the package's postinstall"
sh "$EFISH" check > /dev/null || fail "the package did not install the kext"
grep -q "Installed" "$T/log" || fail "no log"; pass
if RDNA4_EFI_BOOT_PATH= sh "$P/preinstall" > /dev/null; then fail "the preinstall passed with two OpenCores"; fi
unmounted; pass

echo "all $n EFI script tests passed"
