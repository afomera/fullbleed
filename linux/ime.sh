#!/bin/sh
# Blood 0.0.23's Linux host detects these optional bindings by filename.
# Generate into the staged package only, using the distribution's XML.
set -eu
xml="$(pkg-config --variable=pkgdatadir wayland-protocols || true)/unstable/text-input/text-input-unstable-v3.xml"
prefix=pkg/ui/linux/third_party/text-input-unstable-v3
if ! command -v wayland-scanner >/dev/null || [ ! -r "$xml" ]; then
    echo 'Install wayland-protocols and wayland-scanner to build Linux text input support.' >&2
    exit 1
fi
if [ ! -s "$prefix-client-protocol.h" ] || [ ! -s "$prefix-protocol.c" ] ||
    [ "$xml" -nt "$prefix-client-protocol.h" ]; then
    wayland-scanner client-header "$xml" "$prefix-client-protocol.h"
    wayland-scanner private-code "$xml" "$prefix-protocol.c"
fi

xml="$(pkg-config --variable=pkgdatadir wayland-protocols)/staging/xdg-activation/xdg-activation-v1.xml"
prefix=pkg/ui/linux/third_party/xdg-activation-v1
if [ ! -s "$prefix-client-protocol.h" ] || [ ! -s "$prefix-protocol.c" ] ||
    [ "$xml" -nt "$prefix-client-protocol.h" ]; then
    wayland-scanner client-header "$xml" "$prefix-client-protocol.h"
    wayland-scanner private-code "$xml" "$prefix-protocol.c"
fi
