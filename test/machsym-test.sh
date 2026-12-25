#!/bin/sh
# src/kext/common/machsym.cpp against nm: the newest KDK's kernel and kexts, and this Mac's kernel collections (the layout a running
# kernel has: kexts whose symbols live in the collection's shared __LINKEDIT). Each input that is missing is skipped, said so.
#   test/machsym-test.sh <machsym-test binary>
set -u
T=$1; fail=0; ran=0
run() {   # <file> [<fileset entry>]: every third exported symbol of it, as nm gives them
	[ -f "$1" ] || { echo "machsym-test: SKIPPED $1 ${2:-} (not there)"; return; }
	if [ $# -gt 1 ]; then
		nm -gU "$1" 2>/dev/null | awk -v id="$2" '/^Symbols for /{on=($3==id":")} on && NF==3' | awk 'NR%3==1' | "$T" "$1" "$2"
	else
		nm -arch x86_64 -gU "$1" 2>/dev/null | awk 'NR%3==1' | "$T" "$1"
	fi || fail=1
	ran=$((ran + 1))
}
K=$(ls -d /Library/Developer/KDKs/KDK_*.kdk 2>/dev/null | tail -1)
if [ -n "$K" ]; then
	E=$K/System/Library/Extensions
	run "$K/System/Library/Kernels/kernel"
	run "$E/IOGraphicsFamily.kext/IOGraphicsFamily"
	run "$E/IOAcceleratorFamily2.kext/Contents/MacOS/IOAcceleratorFamily2"
else
	echo "machsym-test: SKIPPED the KDK files (no KDK in /Library/Developer/KDKs)"
fi
KC=/System/Library/KernelCollections
if file "$KC/BootKernelExtensions.kc" 2>/dev/null | grep -q x86_64; then
	run "$KC/BootKernelExtensions.kc" com.apple.kernel
	run "$KC/BootKernelExtensions.kc" com.apple.iokit.IOSurface
	run "$KC/SystemKernelExtensions.kc" com.apple.iokit.IONDRVSupport
	run "$KC/SystemKernelExtensions.kc" com.apple.iokit.IOGraphicsFamily
else
	echo "machsym-test: SKIPPED the kernel collections (none for x86_64 in $KC)"
fi
[ "$ran" -gt 0 ] || echo "machsym-test: nothing to check against on this Mac"
exit $fail
