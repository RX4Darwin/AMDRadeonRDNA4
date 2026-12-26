#!/bin/sh
# AMDRadeonRDNA4 in an OpenCore EFI, with a way back. The package's installer runs it (package.sh, component kext).
#
#   sudo sh efi.sh find                                  the partition with the running OpenCore's EFI; changes nothing
#   sudo sh efi.sh check                                 what is set and what is wrong; changes nothing
#   sudo sh efi.sh install --kext AMDRadeonRDNA4.kext [--pkg AMDRadeonRDNA4-x.y.z.pkg] [--dry-run]
#   sudo sh efi.sh remove                                back to the config.plist and kext from before the last install
#   sudo sh efi.sh off                                   turns the kext's entry off and leaves the rest (uninstall.sh)
#
# --efi /Volumes/EFI names a mounted EFI, which needs no root. Without it the EFI is found (find_efi below), mounted if it is not, and
# unmounted again at the end.
#
# install keeps the old config.plist (and kext) in EFI/rdna4-backups/efi-<time>/, adds the kext after Lilu, turns off the kexts
# that claim the card, removes the boot-args 0.3 needed (README, Updating from 0.3.3), rdna4-off and WhateverGreen's, adds amfi_get_out_of_my_way=0x1 unless
# AMFIPass is on, lists boot-args under NVRAM -> Delete so that OpenCore applies them, and sets ResizeAppleGpuBars to 10 unless it
# is 0 to 10, or -1 on macOS 26.5 and 26.6, where the kext lifts the PCI driver's 1 GiB BAR cap (elsewhere macOS gives a larger VRAM BAR
# no address: Resizable BAR on would leave it without a desktop). SIP is reported, never changed.
# An install that would change nothing writes nothing, so the backup stays the one from before the driver's last change. --pkg installs
# the package too, without its own kext component, and needs root. --dry-run prints the result and writes nothing.
set -eu
set -f   # (boot-args are split on spaces, never expanded)

GUID=7C436110-AB2A-4BBB-A880-FE41995C9F82
OPENCORE=4D1FDA02-38C7-4A6A-9CC6-4BCCA8B30102   # (OpenCore's own NVRAM variables)
KEXT_NAME=AMDRadeonRDNA4.kext
OTHERS="WhateverGreen.kext NootRX.kext RDNA4FB.kext Navi48Bringup.kext"

die() { echo "efi.sh: $*" >&2; exit 1; }
pb() { /usr/libexec/PlistBuddy -c "$2" "$1" 2> /dev/null; }

OWN= WORK= CHOICES=   # what cleanup undoes: the partition mounted here, the temporary files
cleanup() {
	[ -z "$WORK$CHOICES" ] || rm -f "$WORK" "$CHOICES"
	WORK= CHOICES=
	[ -n "$OWN" ] || return 0
	diskutil unmount "$OWN" > /dev/null 2>&1 || diskutil unmount force "$OWN" > /dev/null 2>&1 || echo "efi.sh: $OWN is still mounted at $MNT" >&2
	rmdir "$MNT" 2> /dev/null || true
	OWN=
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

disk_info() { diskutil info -plist "$1" 2> /dev/null | plutil -extract "$2" raw -o - - 2> /dev/null; }
# Mounts partition $1 (unless it is mounted; $2: readOnly, to look only) and sets EFI to where it is.
mount_efi() {
	EFI=$(disk_info "$1" MountPoint) || EFI=
	[ -z "$EFI" ] || return 0
	MNT=$(mktemp -d /tmp/rdna4-efi.XXXXXX)
	# shellcheck disable=SC2086
	if diskutil mount ${2:-} -mountPoint "$MNT" "$1" > /dev/null 2>&1; then OWN=$1 EFI=$MNT; return 0; fi
	rmdir "$MNT"
	return 1
}
# The FAT partitions: an OpenCore EFI is on one, whatever its partition type says (Microsoft Basic Data on some dual-boot disks).
# RDNA4_EFI_DISKS stands in for the machine's (tests).
fat_disks() {
	for d in ${RDNA4_EFI_DISKS-$(diskutil list | awk '$NF ~ /^disk[0-9]+s[0-9]+$/ { print $NF }')}; do
		[ "$(disk_info "$d" FilesystemType)" != msdos ] || echo "$d"
	done
}
# The partition with the running OpenCore: its boot-path in NVRAM names it ("...HD(1,GPT,<partition's UUID>,...)", there when
# Misc -> Security -> ExposeSensitiveData has bit 0x1); without that, the only FAT partition with an EFI/OC/config.plist. Two or more
# of them: refused, since the wrong one would be changed for nothing. RDNA4_EFI_BOOT_PATH stands in for NVRAM's (tests).
find_efi() {
	u=$(printf '%s' "${RDNA4_EFI_BOOT_PATH-$(nvram "$OPENCORE:boot-path" 2> /dev/null)}" | sed -n 's/.*GPT,\([0-9A-Fa-f-]\{36\}\).*/\1/p')
	if [ -n "$u" ] && DISK=$(disk_info "$u" DeviceNode); then DISK=${DISK#/dev/}; return 0; fi
	DISK= many= unread=
	for d in $(fat_disks); do
		if mount_efi "$d" readOnly; then
			if [ -f "$EFI/EFI/OC/config.plist" ]; then many="$many $d"; fi
		else
			unread="$unread $d"
		fi
		cleanup
	done
	EFI=
	# shellcheck disable=SC2086
	set -- $many
	[ -z "$unread" ] || [ $# -eq 1 ] || die "could not mount$unread to look for OpenCore: run this with sudo"
	[ $# -ne 0 ] || die "no OpenCore found: no FAT partition here has an EFI/OC/config.plist"
	[ $# -eq 1 ] || die "OpenCore is on more than one partition ($*) and NVRAM does not say which one booted.
  Mount the one you start from and name it: --efi /Volumes/EFI. Or set Misc -> Security -> ExposeSensitiveData to 7 in its config.plist,
  restart, and run this again."
	DISK=$1
}

# The running macOS, and whether the kext lifts its PCI driver's 1 GiB BAR cap (src/kext/common/pcibar.cpp finds it in 26.5 and 26.6), so that
# ResizeAppleGpuBars -1 gives the full VRAM BAR. RDNA4_EFI_MACOS stands in for the running version (tests).
macos() { echo "${RDNA4_EFI_MACOS:-$(sw_vers -productVersion 2> /dev/null)}"; }
full_bar_ok() { case $(macos) in 26.5|26.5.*|26.6|26.6.*) true ;; *) false ;; esac; }
set_bar10() {
	pb "$1" "Delete :Booter:Quirks:ResizeAppleGpuBars" || true
	pb "$1" "Add :Booter:Quirks:ResizeAppleGpuBars integer 10" || die "could not set ResizeAppleGpuBars"
	echo "  ResizeAppleGpuBars: ${2:-missing} -> 10 (macOS's VRAM BAR at most 1 GiB, also with Resizable BAR on)"
}

# The index of the Kernel -> Add entry with this BundlePath; fails when there is none.
entry() {
	_i=0
	while _b=$(pb "$1" "Print :Kernel:Add:$_i:BundlePath"); do
		if [ "$_b" = "$2" ]; then echo "$_i"; return 0; fi
		_i=$((_i + 1))
	done
	return 1
}
enabled() { _n=$(entry "$1" "$2") && [ "$(pb "$1" "Print :Kernel:Add:$_n:Enabled")" = true ]; }
in_delete() { pb "$1" "Print :NVRAM:Delete:$GUID" | sed 's/^ *//' | grep -qx "$2"; }

kb() { du -sk "$1" | cut -f1; }
# Room on the EFI for $1 KB (with a cluster's rounding per file and a margin) before anything is written: a full EFI stopped an install
# halfway (issue 77). EFI_FREE_KB stands in for df's answer in test/test-efi.sh.
need_space() {
	_need=$(($1 + $1 / 10 + 512))
	_free=${EFI_FREE_KB:-$(df -k "$EFI" | awk 'NR == 2 { print $4 }')}
	[ -z "$_free" ] || [ "$_free" -ge "$_need" ] || die "the EFI has $_free KB free and $2 needs about $_need KB: nothing was changed.
  Make room on it first, for example old OpenCore logs ($EFI/opencore-*.txt) or old copies in $EFI/rdna4-backups (each install
  keeps the kext it replaced there), then run it again."
}
ok() { echo "  ok    $*"; }
warn() { echo "  WARN  $*"; }
bad() { echo "  FAIL  $*"; FAILS=$((FAILS + 1)); }

# What a config needs. $1 the config, $2 our kext (where it is or will be), $3 EFI/OC/Kexts.
check_config() {
	FAILS=0
	if plutil -lint -s "$1" > /dev/null; then ok "config.plist is a valid plist"; else bad "config.plist is not a valid plist"; return 0; fi

	if l=$(entry "$1" Lilu.kext) && enabled "$1" Lilu.kext; then
		v=$(pb "$3/Lilu.kext/Contents/Info.plist" "Print :CFBundleVersion") || v=
		if [ -z "$v" ]; then bad "Lilu.kext is not in EFI/OC/Kexts"
		elif [ "$(printf '%s\n1.7.1\n' "$v" | sort -t. -k1,1n -k2,2n -k3,3n | head -1)" = 1.7.1 ]; then ok "Lilu $v"
		else bad "Lilu $v: 1.7.1 or newer is needed"; fi
	else
		l=; bad "Lilu.kext is not enabled in Kernel -> Add"
	fi

	if n=$(entry "$1" "$KEXT_NAME") && enabled "$1" "$KEXT_NAME"; then
		if [ -n "$l" ] && [ "$n" -gt "$l" ]; then ok "$KEXT_NAME is enabled, after Lilu"; else bad "$KEXT_NAME must come after Lilu"; fi
		if [ -f "$2/Contents/Info.plist" ] && [ -f "$2/Contents/MacOS/AMDRadeonRDNA4" ]; then ok "the kext's files are there"
		else bad "$2 is not a complete kext"; fi
	else
		bad "$KEXT_NAME is not enabled in Kernel -> Add"
	fi

	for k in $OTHERS; do
		if enabled "$1" "$k"; then bad "$k is enabled and claims the card"; fi
	done

	if [ -e "$3/../vault.plist" ]; then bad "the EFI is vaulted (EFI/OC/vault.plist): OpenCore will not start from it once a file changed.
        Install the kext by hand and sign the vault again"; fi

	if in_delete "$1" boot-args; then ok "boot-args is under NVRAM -> Delete: OpenCore applies it"
	else bad "boot-args is not under NVRAM -> Delete: OpenCore keeps the old value (\"ignored, exists\")"; fi

	# SIP: Filesystem Protections off (bit 0x2), or WindowServer will not load the Metal driver
	csr=$(plutil -extract "NVRAM.Add.$GUID.csr-active-config" raw -o - "$1" 2> /dev/null | base64 -D | od -An -tu1 -N1 | tr -d ' ') || csr=
	if [ -n "$csr" ] && [ $((csr & 2)) -ne 0 ]; then ok "csr-active-config has Filesystem Protections off"
	else warn "csr-active-config needs bit 0x2 (usually 03000000) for the Metal driver; not changed here"; fi
	if ! in_delete "$1" csr-active-config; then warn "csr-active-config is not under NVRAM -> Delete: a stored value wins"; fi

	s=$(pb "$1" "Print :Misc:Security:SecureBootModel") || s=
	if [ "$s" = Disabled ]; then ok "SecureBootModel is Disabled"; else warn "SecureBootModel is ${s:-missing}: Apple Secure Boot refuses this kext (use Disabled)"; fi

	# Resizable BAR: Apple's PCI driver gives a VRAM BAR above 1 GiB no address (no desktop) unless the kext lifts that cap (src/kext/common/pcibar.cpp,
	# macOS 26.5 and 26.6); 10 caps it at 1 GiB for macOS only
	r=$(pb "$1" "Print :Booter:Quirks:ResizeAppleGpuBars") || r=-1
	case $r in
	-1) if full_bar_ok; then ok "ResizeAppleGpuBars is -1: the full VRAM BAR (the kext lifts macOS $(macos)'s 1 GiB cap)"
	    else warn "ResizeAppleGpuBars is -1: with Resizable BAR on in the BIOS, macOS $(macos) gets no VRAM BAR and no desktop (use 10, 1 GiB)"; fi ;;
	[0-9]|10) ok "ResizeAppleGpuBars is $r: macOS gets a VRAM BAR of at most $(( r < 8 ? 256 : 1 << r )) MiB" ;;
	*) bad "ResizeAppleGpuBars is $r: macOS gives a VRAM BAR above 1 GiB no address (use 10)" ;;
	esac
}

# The config's changes for an install, in place.
edit_config() {
	l=$(entry "$1" Lilu.kext) || die "no Lilu.kext in Kernel -> Add: add Lilu first"
	enabled "$1" Lilu.kext || die "Lilu.kext is disabled in Kernel -> Add"

	for k in $OTHERS; do
		if enabled "$1" "$k"; then
			pb "$1" "Set :Kernel:Add:$(entry "$1" "$k"):Enabled false"
			echo "  turned off $k"
		fi
	done

	n=$(entry "$1" "$KEXT_NAME") || n=
	if [ -n "$n" ] && [ "$n" -lt "$l" ]; then   # before Lilu: taken out and put back below
		pb "$1" "Delete :Kernel:Add:$n"
		l=$((l - 1)); n=
		echo "  moved $KEXT_NAME after Lilu"
	fi
	if [ -z "$n" ]; then
		n=$((l + 1))
		pb "$1" "Add :Kernel:Add:$n dict" || die "could not add the Kernel -> Add entry"
		pb "$1" "Add :Kernel:Add:$n:Arch string x86_64"
		pb "$1" "Add :Kernel:Add:$n:BundlePath string $KEXT_NAME"
		pb "$1" "Add :Kernel:Add:$n:Comment string AMDRadeonRDNA4"
		pb "$1" "Add :Kernel:Add:$n:Enabled bool true"
		pb "$1" "Add :Kernel:Add:$n:ExecutablePath string Contents/MacOS/AMDRadeonRDNA4"
		pb "$1" "Add :Kernel:Add:$n:MaxKernel string"
		pb "$1" "Add :Kernel:Add:$n:MinKernel string"
		pb "$1" "Add :Kernel:Add:$n:PlistPath string Contents/Info.plist"
		echo "  added $KEXT_NAME after Lilu"
	fi
	pb "$1" "Set :Kernel:Add:$n:Enabled true"

	pb "$1" "Print :NVRAM:Add:$GUID" > /dev/null || die "no NVRAM -> Add -> $GUID in config.plist"
	old=$(pb "$1" "Print :NVRAM:Add:$GUID:boot-args") || old=
	new= dropped=
	for a in $old; do
		case $a in
		rdna4-pvgpu=*|rdna4-pvgpu-*=*|rdna4-pvfast=*|rdna4-pvgl=*|rdna4-compute=*|rdna4-gfx=*|rdna4-vm=*|rdna4-vmshared=*|rdna4-accel=*|\
		rdna4-nativews=*|rdna4-dmubload=*|rdna4-dcninit=*|rdna4-head2dp=*|rdna4-syssleep=*|rdna4-off=*|\
		agdpmod=*|shikigva=*|-wegnoegpu) dropped="$dropped $a" ;;
		*) new="$new $a" ;;
		esac
	done
	case " $new " in
	*" amfi_get_out_of_my_way="*) ;;
	*) enabled "$1" AMFIPass.kext || new="$new amfi_get_out_of_my_way=0x1" ;;
	esac
	new=${new# }
	[ -z "$dropped" ] || echo "  removed boot-args:$dropped"
	pb "$1" "Delete :NVRAM:Add:$GUID:boot-args" || true   # (replaced: Set refuses an empty value)
	pb "$1" "Add :NVRAM:Add:$GUID:boot-args string $new" || die "could not set boot-args"
	echo "  boot-args: $new"

	r=$(pb "$1" "Print :Booter:Quirks:ResizeAppleGpuBars") || r=
	case $r in
	[0-9]|10) ;;
	-1) full_bar_ok && echo "  ResizeAppleGpuBars: -1 kept (the kext lifts macOS $(macos)'s 1 GiB BAR cap)" || set_bar10 "$1" "$r" ;;
	*) set_bar10 "$1" "$r" ;;
	esac

	pb "$1" "Print :NVRAM:Delete:$GUID" > /dev/null || pb "$1" "Add :NVRAM:Delete:$GUID array" || die "could not add NVRAM -> Delete -> $GUID"
	if ! in_delete "$1" boot-args; then
		pb "$1" "Add :NVRAM:Delete:$GUID: string boot-args" || die "could not list boot-args under NVRAM -> Delete"
		echo "  listed boot-args under NVRAM -> Delete"
	fi
}

do_install() {
	[ -n "$KEXT" ] || die "install needs --kext"
	[ -f "$KEXT/Contents/MacOS/AMDRadeonRDNA4" ] || die "$KEXT is not the driver's kext"
	if [ -n "$PKG" ]; then
		[ -f "$PKG" ] || die "no package at $PKG"
		[ "$(id -u)" -eq 0 ] || [ "$DRY" = 1 ] || die "--pkg needs root: run with sudo"
	fi
	WORK=$(mktemp "${TMPDIR:-/tmp}/rdna4-config.XXXXXX")
	work=$WORK
	cp "$CFG" "$work"
	echo "Changes:"
	edit_config "$work"
	echo "Result:"
	check_config "$work" "$KEXT" "$KEXTS"
	[ "$FAILS" -eq 0 ] || die "$FAILS problem(s) above: nothing was written"
	if cmp -s "$work" "$CFG" && diff -rq "$KEXT" "$KEXTS/$KEXT_NAME" > /dev/null 2>&1; then
		echo "This kext and its settings are already there: nothing was written."
		install_pkg
		return 0
	fi
	need_space $(($(kb "$CFG") * 2 + $(kb "$KEXT"))) "the install"   # (config.plist's backup and its new copy, the kext)
	if [ "$DRY" = 1 ]; then echo "Dry run: nothing was written."; return 0; fi

	back=$EFI/rdna4-backups/efi-$(date -u +%Y%m%d-%H%M%S)
	[ ! -e "$back" ] || die "$back already exists"
	mkdir -p "$back"
	cp "$CFG" "$back/config.plist"
	cmp -s "$CFG" "$back/config.plist" || die "the backup of config.plist does not match: nothing was changed"

	rm -rf "$KEXTS/.$KEXT_NAME.new"
	COPYFILE_DISABLE=1 cp -R "$KEXT" "$KEXTS/.$KEXT_NAME.new" || { rm -rf "$KEXTS/.$KEXT_NAME.new"; die "copying the kext failed: \
nothing was changed (config.plist's backup is in $back)"; }
	if [ -e "$KEXTS/$KEXT_NAME" ]; then mv "$KEXTS/$KEXT_NAME" "$back/$KEXT_NAME"; fi
	mv "$KEXTS/.$KEXT_NAME.new" "$KEXTS/$KEXT_NAME"
	cp "$work" "$CFG.new"
	mv "$CFG.new" "$CFG"
	echo "${back##*/}" > "$EFI/rdna4-backups/latest"
	echo "Installed. The way back: efi.sh remove (backup in ${back#"$EFI"/} on the EFI)"
	install_pkg
}

# The package, without its kext component: the kext is on the EFI that was asked for, which need not be the one that booted
install_pkg() {
	[ -n "$PKG" ] && [ "$DRY" = 0 ] || return 0
	CHOICES=$(mktemp "${TMPDIR:-/tmp}/rdna4-choices.XXXXXX")
	plutil -create xml1 "$CHOICES"
	pb "$CHOICES" "Clear array"
	pb "$CHOICES" "Add :0:choiceIdentifier string kext"
	pb "$CHOICES" "Add :0:choiceAttribute string selected"
	pb "$CHOICES" "Add :0:attributeSetting integer 0"
	installer -pkg "$PKG" -applyChoiceChangesXML "$CHOICES" -target /
}

do_remove() {
	latest=$EFI/rdna4-backups/latest
	[ -f "$latest" ] || die "no install of this script to undo (no $latest)"
	back=$EFI/rdna4-backups/$(cat "$latest")
	[ -f "$back/config.plist" ] || die "the backup $back has no config.plist"
	plutil -lint -s "$back/config.plist" > /dev/null || die "the backup config.plist is not valid: nothing was changed"

	need_space $(($(kb "$CFG") * 2)) "the way back"
	cp "$CFG" "$back/config.plist.replaced"
	cp "$back/config.plist" "$CFG.new"
	cmp -s "$back/config.plist" "$CFG.new" || die "could not copy the backup: nothing was changed"
	if [ -e "$KEXTS/$KEXT_NAME" ]; then mv "$KEXTS/$KEXT_NAME" "$back/$KEXT_NAME.removed"; fi
	if [ -e "$back/$KEXT_NAME" ]; then mv "$back/$KEXT_NAME" "$KEXTS/$KEXT_NAME"; fi
	mv "$CFG.new" "$CFG"
	mv "$latest" "$latest.used"
	echo "Back to the config.plist from before the install (${back#"$EFI"/} on the EFI)."
}

do_off() {
	if ! enabled "$CFG" "$KEXT_NAME"; then echo "$KEXT_NAME is not on in this config.plist: nothing was written."; return 0; fi
	need_space $(($(kb "$CFG") * 2)) "this"
	back=$EFI/rdna4-backups/off-$(date -u +%Y%m%d-%H%M%S)
	[ ! -e "$back" ] || die "$back already exists"
	mkdir -p "$back"
	cp "$CFG" "$back/config.plist"
	cp "$CFG" "$CFG.new"
	pb "$CFG.new" "Set :Kernel:Add:$(entry "$CFG" "$KEXT_NAME"):Enabled false" && plutil -lint -s "$CFG.new" > /dev/null || {
		rm -f "$CFG.new"; die "could not turn $KEXT_NAME off: nothing was changed"; }
	mv "$CFG.new" "$CFG"
	echo "$KEXT_NAME is off (config.plist from before: ${back#"$EFI"/} on the EFI)."
}

[ $# -ge 1 ] || die "usage: efi.sh find|check|install|remove|off [--efi <mounted EFI>] [--kext <kext>] [--pkg <pkg>] [--dry-run]"
CMD=$1; shift
EFI= KEXT= PKG= DRY=0
while [ $# -gt 0 ]; do
	case $1 in
	--efi) [ $# -ge 2 ] || die "--efi needs a path"; EFI=${2%/}; shift 2 ;;
	--kext) [ $# -ge 2 ] || die "--kext needs a path"; KEXT=${2%/}; shift 2 ;;
	--pkg) [ $# -ge 2 ] || die "--pkg needs a path"; PKG=$2; shift 2 ;;
	--dry-run) DRY=1; shift ;;
	*) die "unknown argument $1" ;;
	esac
done
case $CMD in find|check|install|remove|off) ;; *) die "unknown command $CMD" ;; esac
if [ -z "$EFI" ]; then
	find_efi
	if [ "$CMD" = find ]; then echo "$DISK"; exit 0; fi
	mount_efi "$DISK" || die "could not mount the EFI ($DISK): run this with sudo"
	echo "EFI: $DISK"
fi
CFG=$EFI/EFI/OC/config.plist
KEXTS=$EFI/EFI/OC/Kexts
[ -f "$CFG" ] || die "no config.plist at $CFG"

case $CMD in
check)
	check_config "$CFG" "$KEXTS/$KEXT_NAME" "$KEXTS"
	[ "$FAILS" -eq 0 ] || exit 1
	;;
install) do_install ;;
remove) do_remove ;;
off) do_off ;;
esac
