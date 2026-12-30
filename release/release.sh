#!/bin/bash
# Separate, resumable Developer ID release. Never sign the local development app.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
source release/version.sh
read_version Info.plist
grep -Fqx "    version: \"$release_id\"" blood/package.blood || { echo "Package version must be $release_id" >&2; exit 1; }
folder=".build/release/$release_id-$build"
arch=arm64
dist_target=build-dist
case "${1:-}" in
  sign-intel|notarize-intel)
    arch=x86_64
    dist_target=build-dist-intel
    folder="$folder-$arch" ;;
esac
file="FullBleed-$release_id-$arch"
app=FullBleed.app
dmg="$file.dmg"
identity=${SIGN_IDENTITY:-"Developer ID Application: Andrea Fomera (TU4485Z3KR)"}
profile=${NOTARY_KEYCHAIN_PROFILE:-fullbleed-notary}
timeout=${NOTARY_TIMEOUT:-30m}
fail() { echo "$*" >&2; exit 1; }

check_signature() {
  codesign --verify --strict --deep "$1"
  local details
  details=$(codesign -dvv "$1" 2>&1)
  grep -Fqx "Authority=$identity" <<<"$details" || fail "Wrong Developer ID for $1"
  grep -q '^Timestamp=' <<<"$details" || fail "Missing secure timestamp on $1"
  if [[ "$1" == *.app ]]; then
    grep -q '(runtime)' <<<"$details" || fail 'Missing hardened runtime'
    [[ $(read_version "$1/Contents/Info.plist" && echo "$release_id-$build") == "$release_id-$build" ]] || fail "Wrong version in $1"
    [[ $(lipo -archs "$1/Contents/MacOS/FullBleed") == "$arch" ]] || fail "Expected $arch executable"
  fi
}

sign_app() {
  [[ ! -e $folder ]] || fail "$folder exists. Resume notarization for this architecture or increment CFBundleVersion for a new build."
  mkdir -p "$folder"
  make "$dist_target" APP="$folder/$app"
  (
    cd "$folder"
    codesign --force --options runtime --timestamp --sign "$identity" "$app"
    check_signature "$app"
    ditto -c -k --keepParent "$app" "$file.zip"
  )
}

# Keep each submission ID and the hash Apple received. A timeout can be
# resumed without signing or uploading the payload a second time.
notarize() {
  local kind=$1 payload=$2 target=$3 id status
  if [[ ! -s "$kind-submission.json" ]]; then
    shasum -a 256 "$payload" > "$kind.sha256"
    xcrun notarytool submit "$payload" --keychain-profile "$profile" \
      --output-format json > "$kind-submission.tmp"
    mv "$kind-submission.tmp" "$kind-submission.json"
  fi
  id=$(plutil -extract id raw -o - "$kind-submission.json")
  echo "$kind submission $id"
  if [[ ! -s "$kind-result.json" ]]; then
    shasum -a 256 -c "$kind.sha256"
    xcrun notarytool wait "$id" --keychain-profile "$profile" --timeout "$timeout" \
      --output-format json > "$kind-result.tmp" || fail "Check $id with notarytool info. Run make notarize to resume."
    mv "$kind-result.tmp" "$kind-result.json"
  fi
  [[ $(plutil -extract id raw -o - "$kind-result.json") == "$id" ]] || fail "Mismatched $kind submission ID"
  status=$(plutil -extract status raw -o - "$kind-result.json")
  if [[ $status != Accepted ]]; then
    xcrun notarytool log "$id" --keychain-profile "$profile" "$kind-log.json" || true
    fail "Apple returned $status. Inspect $folder/$kind-log.json."
  fi
  if ! xcrun stapler validate "$target" >/dev/null 2>&1; then
    shasum -a 256 -c "$kind.sha256"
    xcrun stapler staple "$target"
  fi
  xcrun stapler validate "$target"
  check_signature "$target"
}

verify_disk() (
  check_signature "$dmg"
  xcrun stapler validate "$dmg"
  spctl --assess --type open --context context:primary-signature -vv "$dmg"
  hdiutil verify -quiet "$dmg"
  mount=$(mktemp -d "$root/.build/verify.XXXXXXXX")
  hdiutil attach -quiet -readonly -nobrowse -noautoopen -mountpoint "$mount" "$dmg"
  trap 'hdiutil detach -quiet "$mount" && rmdir "$mount"' EXIT
  [[ $(readlink "$mount/Applications") == /Applications && -s "$mount/.DS_Store" ]] || fail 'Incomplete drag-install layout'
  # Previously signed create-dmg images store the same art in a subdirectory.
  local art="$mount/.background.tiff"
  [[ -f "$art" ]] || art="$mount/.background/FullBleed.tiff"
  cmp "$art" "$root/release/FullBleed.tiff"
  check_signature "$mount/$app"
  xcrun stapler validate "$mount/$app"
  spctl --assess --type execute -vv "$mount/$app"
  cmp "$mount/$app/Contents/MacOS/FullBleed" "$app/Contents/MacOS/FullBleed"
  shasum -a 256 "$dmg" > "$dmg.sha256"
)

finish_release() (
  cd "$folder"
  check_signature "$app"
  notarize app "$file.zip" "$app"
  spctl --assess --type execute -vv "$app"
  if [[ ! -e "$dmg" ]]; then
    [[ ! -e dmg-submission.json ]] || fail 'Missing submitted DMG. Recover it before continuing.'
    bash "$root/release/dmg.sh" "$app" "$dmg"
    codesign --sign "$identity" --timestamp --identifier app.fullbleed.installer "$dmg"
  fi
  check_signature "$dmg"
  notarize dmg "$dmg" "$dmg"
  verify_disk
)

stage_download() {
  (cd "$folder" && shasum -a 256 -c "$dmg.sha256" && verify_disk)
  if [[ -n $channel ]]; then
    echo "Prerelease only. Keeping $folder/$dmg out of stable downloads."
    return
  fi
  mkdir -p site/downloads
  cp "$folder/$dmg" "$folder/$dmg.sha256" site/downloads/
  # GitHub's latest/download URL needs the same asset name on every release.
  cp "$folder/$dmg" "$folder/FullBleed-$arch.dmg"
  (cd "$folder" && shasum -a 256 "FullBleed-$arch.dmg" > "FullBleed-$arch.dmg.sha256")
  python3 app_size.py "$folder/$app" "$dmg" "$arch"
}

case "${1:-}" in
  dmg)
    mkdir -p .build
    dir=$(mktemp -d .build/preview.XXXXXXXX)
    make build APP="$dir/$app"
    bash release/dmg.sh "$dir/$app" "$dir/FullBleed-preview.dmg"
    echo "Local preview only: $dir/FullBleed-preview.dmg" ;;
  sign|sign-intel) sign_app ;;
  notarize) finish_release ;;
  notarize-intel) finish_release; stage_download ;;
  release) sign_app; finish_release; stage_download ;;
  download) stage_download ;;
  *) fail 'Use make dmg, sign, notarize, sign-intel, notarize-intel, release or download.' ;;
esac
