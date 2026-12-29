#!/bin/bash
# Assemble only the verified prerelease downloads. No tagging or publishing.
set -euo pipefail
cd "$(dirname "$0")/.."
source release/version.sh
read_version Info.plist
[[ -n $channel && -s release/notes/$release_id.md ]] || { echo "Expected beta metadata and release notes" >&2; exit 1; }
base=".build/release/$release_id-$build"
out="$base/assets"
mkdir -p "$out"
collect() {
  local dir=$1 file=$2
  (cd "$dir" && shasum -a 256 -c "$file.sha256")
  if [[ $file == *.dmg ]]; then
    codesign --verify --strict "$dir/$file"
    xcrun stapler validate "$dir/$file"
  fi
  cp "$dir/$file" "$dir/$file.sha256" "$out/"
}
for arch in arm64 x86_64; do
  mac=$base
  linux=.build/linux
  if [[ $arch == x86_64 ]]; then mac="$base-$arch"; linux=.build/linux-amd64; fi
  collect "$mac" "FullBleed-$release_id-$arch.dmg"
  for ext in deb tar.gz; do
    collect "$linux/release" "FullBleed-$release_id-linux-$arch.$ext"
    if [[ $ext == tar.gz ]]; then cp "$linux/release/FullBleed-$release_id-linux-$arch.$ext.sig" "$out/"; fi
  done
done
(cd "$out" && shasum -a 256 -c *.sha256)
echo "FullBleed $label (build $build) ready in $out"
echo "GitHub prerelease v$release_id requires --prerelease --latest=false"
