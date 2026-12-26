#!/bin/sh
# The package's kext component: package.sh puts this in as its preinstall and as its postinstall, beside efi.sh and the kext.
# The preinstall goes through the whole EFI install without writing (is there one OpenCore EFI, is Lilu new enough, is there room, ...) and
# stops the installer before anything on this Mac has changed; the postinstall does it. Both write to /var/log/rdna4-efi.log, and in the
# Installer app they say what is wrong in a dialog, since the app itself only says that the installation failed.
here=$(cd "$(dirname "$0")" && pwd)
log=${RDNA4_EFI_LOG:-/var/log/rdna4-efi.log}

say() {   # in the Installer app only: `installer` in a terminal prints the output
	[ -z "$COMMAND_LINE_INSTALL" ] || return 0
	uid=$(stat -f %u /dev/console)
	[ "$uid" -ne 0 ] || return 0   # (nobody is logged in)
	launchctl asuser "$uid" sudo -u "#$uid" osascript - "$1" > /dev/null 2>&1 <<'A'
on run argv
	display dialog (item 1 of argv) with title "AMDRadeonRDNA4" buttons {"OK"} default button 1 with icon caution giving up after 600
end run
A
}

case ${0##*/} in
preinstall) dry=--dry-run ;;
*) dry= ;;
esac
# shellcheck disable=SC2086
out=$(sh "$here/efi.sh" install --kext "$here/AMDRadeonRDNA4.kext" $dry 2>&1)
rc=$?
printf '== %s, %s\n%s\n' "$(date)" "${0##*/}" "$out" >> "$log"
printf '%s\n' "$out"

if [ $rc -ne 0 ]; then
	if [ -n "$dry" ]; then changed="Nothing was changed."; else changed="The Metal driver is installed, the kernel extension is not."; fi
	say "The kernel extension cannot be installed on the EFI partition.

$(printf '%s\n' "$out" | sed -n -e 's/^  FAIL  //p' -e 's/^efi.sh: //p' -e '/^efi.sh: /,$ { /^  /p; }')

$changed To install without it, click Customize in the installer and untick Kernel extension."
	exit 1
fi
warnings=$(printf '%s\n' "$out" | sed -n 's/^  WARN  //p')
if [ -z "$dry" ] && [ -n "$warnings" ]; then
	say "The kernel extension is on the EFI partition. Look at these OpenCore settings before you restart:

$warnings"
fi
exit 0
