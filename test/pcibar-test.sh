#!/bin/sh
# src/kext/common/pcibar.hpp on made-up bytes, and on the newest KDK's IOPCIFamily when there is one.
#   test/pcibar-test.sh <pcibar-test binary>
set -eu
T=$1
F=$(ls -d /Library/Developer/KDKs/KDK_*.kdk 2>/dev/null | tail -1)/System/Library/Extensions/IOPCIFamily.kext/Contents/MacOS/IOPCIFamily
if [ ! -f "$F" ]; then echo "pcibar-test: SKIPPED the KDK's IOPCIFamily (no KDK)"; exec "$T"; fi
D=$(mktemp -d); trap 'command rm -rf "$D"' EXIT
lipo -thin x86_64 "$F" -output "$D/IOPCIFamily"
A=$(nm "$D/IOPCIFamily" | awk '$3 == "__ZN17IOPCIConfigurator24probeBaseAddressRegisterEP16IOPCIConfigEntryjj" { print $1 }')
"$T" "$D/IOPCIFamily" "$A"
