#!/bin/sh
# Blood 0.0.27's Linux host detects these optional bindings by filename.
# Generate into the staged package only, using the distribution's XML.
set -eu
base="$(pkg-config --variable=pkgdatadir wayland-protocols)"
for protocol in unstable/text-input/text-input-unstable-v3 staging/xdg-activation/xdg-activation-v1 \
    stable/viewporter/viewporter staging/fractional-scale/fractional-scale-v1; do
    xml="$base/$protocol.xml"
    prefix=pkg/ui/linux/third_party/${protocol##*/}
    if ! command -v wayland-scanner >/dev/null || [ ! -r "$xml" ]; then
        echo "Install wayland-scanner and wayland-protocols with $protocol." >&2
        exit 1
    fi
    if [ ! -s "$prefix-client-protocol.h" ] || [ ! -s "$prefix-protocol.c" ] ||
        [ "$xml" -nt "$prefix-client-protocol.h" ]; then
        wayland-scanner client-header "$xml" "$prefix-client-protocol.h"
        wayland-scanner private-code "$xml" "$prefix-protocol.c"
    fi
done
