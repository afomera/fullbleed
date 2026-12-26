#!/bin/bash
# Package the native binary built by make linux-package. No system installation.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(sed -n 's/^    version: "\([^"]*\)"$/\1/p' blood/package.blood)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+(-beta\.[1-9][0-9]*)?$ ]]
case "$(dpkg --print-architecture)" in
  amd64) arch=x86_64 ;;
  arm64) arch=arm64 ;;
  *) echo "Unsupported build architecture" >&2; exit 1 ;;
esac
name="FullBleed-$version-linux-$arch"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
out=$PWD/.build/linux/release
mkdir -p "$out"
root="$stage/$name"
docs="$root/share/doc/fullbleed"
install -Dm755 .build/linux/fullbleed "$root/bin/fullbleed"
install -Dm644 /usr/local/lib/libwgpu_native.so "$root/lib/fullbleed/libwgpu_native.so"
patchelf --set-rpath '$ORIGIN/../lib/fullbleed' "$root/bin/fullbleed"
install -Dm644 site/assets/app.png "$root/share/icons/hicolor/64x64/apps/fullbleed.png"
install -Dm644 -t "$root/share/applications" linux/fullbleed*.desktop
install -Dm644 linux/README.md "$docs/README.md"
# Debian's minimal images retain copyright even when other documentation is excluded.
for notice in LICENSE-Blood.txt icons/LICENSE-Material.txt release/LICENSE-wgpu-native.txt .build/ThirdParty.txt; do
  printf '%s\n\n' "${notice##*/}"
  cat "$notice"
  printf '\n\n'
done >"$docs/copyright"
if [[ $version == *-beta.* ]]; then
  sed -i 's/^Name=FullBleed/Name=FullBleed Beta/' "$root/share/applications/"*.desktop
fi
printf 'FullBleed %s for Linux (%s)\n\nRun ./bin/fullbleed from this directory. Keep bin and lib together.\nSee share/doc/fullbleed/README.md for dependencies and keyboard shortcuts.\n' \
    "$version" "$arch" >"$root/README.txt"
tar --owner=0 --group=0 --numeric-owner -czf "$stage/$name.tar.gz" -C "$stage" "$name"

mkdir -p "$stage/deb/DEBIAN"
mkdir "$stage/deb/usr"
mv "$root"/{bin,lib,share} "$stage/deb/usr/"
# Debian sorts ~beta.1 before the stable version.
cat >"$stage/deb/DEBIAN/control" <<EOF
Package: fullbleed
Version: ${version/-beta./~beta.}
Architecture: $(dpkg --print-architecture)
Maintainer: Andrea Fomera <afomera@hey.com>
Section: editors
Priority: optional
Installed-Size: $(du -sk "$stage/deb/usr" | cut -f1)
Depends: libc6 (>= 2.38), libgcc-s1, liblzma5, libcurl4t64, libgdk-pixbuf-2.0-0, libglib2.0-0t64, libatk-bridge2.0-0t64, libatk1.0-0t64, libwayland-client0, libxkbcommon0, libxcb1, libxcb-randr0, libharfbuzz0b, libfontconfig1, libfreetype6, libvulkan1, librsvg2-common, webp-pixbuf-loader
Recommends: mesa-vulkan-drivers | vulkan-icd, zenity | kdialog, weasyprint, libgtk-4-1, libglib2.0-bin, fonts-inter
Homepage: https://fullbleed.app
Description: FullBleed $version Markdown editor
 Edit and preview Markdown on X11 and Wayland. Includes the CLI and MCP server.
EOF
dpkg-deb --root-owner-group --build "$stage/deb" "$stage/$name.deb"
dpkg-deb -x "$stage/$name.deb" "$stage/installed"
tar xzf "$stage/$name.tar.gz" -C "$stage"
for exe in "$root/bin/fullbleed" "$stage/installed/usr/bin/fullbleed"; do
  # The build image also has wgpu installed globally. Catch an incorrect RUNPATH.
  ldd "$exe" | grep -F "libwgpu_native.so => ${exe%/*}/../lib/fullbleed/libwgpu_native.so"
  echo '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"package-check","version":"1"}}}' |
    "$exe" mcp | grep -F "\"version\":\"$version\"" >/dev/null
done
(cd "$stage" && sha256sum "$name.deb" >"$name.deb.sha256" && sha256sum "$name.tar.gz" >"$name.tar.gz.sha256")
mv "$stage/$name."* "$out/"
echo "Packaged $name in $out"
