#!/bin/bash
# The 660 x 420 artwork allows space for the Finder title bar and label baselines.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
source "$root/release/version.sh"
app=${1:?Expected path to FullBleed.app}
read_version "$app/Contents/Info.plist"
volume="FullBleed $label"
out=${2:?Expected new DMG path}
if [[ $(lipo -archs "$app/Contents/MacOS/FullBleed") == x86_64 ]]; then
  volume="$volume Intel"
fi
[[ ! -e "$out" ]] || { echo "Already exists: $out" >&2; exit 1; }
[[ ! -e "/Volumes/$volume" ]] || { echo "Eject $volume in Finder first." >&2; exit 1; }
# Write the layout directly. Driving Finder opens windows over the user's work.
builder="$root/.build/dmg-tools/bin/dmgbuild"
[[ -x "$builder" ]] || { echo 'Set up .build/dmg-tools as described in release/README.md.' >&2; exit 1; }
codesign --verify --strict --deep "$app"
"$builder" -s "$root/release/dmg-settings.py" -D "app=$app" -D "root=$root" "$volume" "$out"
