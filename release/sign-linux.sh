#!/bin/bash
# The updater verifies the detached signature before opening the tar archive.
set -euo pipefail
cd "$(dirname "$0")/.."
source release/version.sh
read_version Info.plist
key=${FULLBLEED_LINUX_SIGNING_KEY:-"$HOME/.config/fullbleed-release/linux-update.pem"}
pub=release/linux-update.pub
test -s "$key" || { echo "Missing Linux release key at $key" >&2; exit 1; }
# Refuse a signing key that does not match the verification key in the app.
grep -Fq -- "$(awk '{printf "%s\\n",$0}' "$pub")" linux/update_linux.blood
for arch in arm64 x86_64; do
  folder=.build/linux/release
  if [[ $arch == x86_64 ]]; then folder=.build/linux-amd64/release; fi
  archive=FullBleed-$release_id-linux-$arch.tar.gz
  (cd "$folder" && shasum -a 256 -c "$archive.sha256")
  file="$folder/$archive"
  openssl dgst -sha256 -sign "$key" -out "$file.sig" "$file"
  openssl dgst -sha256 -verify "$pub" -signature "$file.sig" "$file"
done
