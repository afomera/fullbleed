#!/bin/bash
# The 660 x 420 artwork allows space for the Finder title bar and label baselines.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
version=$(plutil -extract CFBundleShortVersionString raw -o - "$root/Info.plist")
volume="FullBleed $version"
app=${1:?Expected path to FullBleed.app}
out=${2:?Expected new DMG path}
if [[ $(lipo -archs "$app/Contents/MacOS/FullBleed") == x86_64 ]]; then
  volume="$volume Intel"
fi
[[ ! -e "$out" ]] || { echo "Already exists: $out" >&2; exit 1; }
[[ ! -e "/Volumes/$volume" ]] || { echo "Eject $volume in Finder first." >&2; exit 1; }
command -v create-dmg >/dev/null || { echo 'Install create-dmg with Homebrew.' >&2; exit 1; }
stage=$(mktemp -d "$root/.build/dmg.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
ditto "$app" "$stage/FullBleed.app"
codesign --verify --strict --deep "$stage/FullBleed.app"
create-dmg --volname "$volume" --volicon "$root/.build/icon-output/FullBleed.icns" \
  --background "$root/release/FullBleed.tiff" --window-pos 220 140 --window-size 660 420 \
  --icon-size 108 --text-size 13 --icon FullBleed.app 160 225 \
  --app-drop-link 500 225 --no-internet-enable "$out" "$stage"
