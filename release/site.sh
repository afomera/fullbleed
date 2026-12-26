#!/bin/bash
# Stage web files and keep older versioned installer URLs working.
set -euo pipefail
cd "$(dirname "$0")/.."
source release/version.sh
read_version Info.plist
if [[ -n $channel ]]; then
  # During a beta, keep serving the last stable version shown on the homepage.
  version=$(sed -nE 's/.*<span data-version>v([0-9.]+)<\/span>.*/\1/p' site/index.html | sort -u)
fi
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
releases=https://github.com/afomera/fullbleed/releases
if [[ $(grep -Fc "<span data-version>v$version</span>" site/index.html) != 2 ]]; then
  echo "Expected both homepage version labels to show v$version" >&2
  exit 1
fi
mkdir -p .build
stage=$(mktemp -d .build/site.XXXXXXXX)
trap 'rm -rf "$stage"' EXIT
mkdir "$stage"/{assets,docs,downloads,fonts,privacy,themes}
cp site/{index.html,_headers,*.css,*.js} "$stage/"
cp site/assets/*.{svg,png,webp,mp4,vtt} "$stage/assets/"
cp site/fonts/{*.ttf,OFL.txt} "$stage/fonts/"
cp site/themes/{index.html,*.css,*.js,*.json} "$stage/themes/"
cp site/docs/index.html "$stage/docs/"
cp site/privacy/index.html "$stage/privacy/"
for arch in arm64 x86_64; do
  dmg="FullBleed-$version-$arch.dmg"
  latest="$releases/latest/download/FullBleed-$arch.dmg"
  if [[ $(grep -Fc "href=\"$latest\"" site/index.html) != 2 ]]; then
    echo "Expected two homepage links to $latest" >&2
    exit 1
  fi
  for checksum in site/downloads/FullBleed-*-"$arch".dmg.sha256; do
    cp "$checksum" "$stage/downloads/"
    asset=$(basename "$checksum" .sha256)
    [[ $asset == "$dmg" ]] && continue
    old=${asset#FullBleed-}
    echo "/downloads/$asset $releases/download/v${old%-$arch.dmg}/$asset 302" >> "$stage/_redirects"
  done
  if [[ -f "site/downloads/$dmg" ]]; then
    cp "site/downloads/$dmg" "$stage/downloads/"
  else
    gh release download "v$version" --repo afomera/fullbleed --pattern "$dmg" --dir "$stage/downloads"
  fi
  (
    cd "$stage/downloads"
    shasum -a 256 -c "$dmg.sha256"
    codesign --verify --strict "$dmg"
    xcrun stapler validate "$dmg"
    if [[ ${1:-} == --check-live ]]; then
      curl --fail --silent --show-error --location --retry 3 "$latest" | cmp "$dmg" -
    fi
  )
done
rm -rf .build/site
mv "$stage" .build/site
# The static asset binding can omit Content-Length. Keep video sizes outside
# the public directory so the Worker can stream ranges without buffering.
node --input-type=module > .build/video-sizes.json <<'JS'
import { readdirSync, statSync } from 'node:fs'
const sizes = {}
for (const name of readdirSync('.build/site/assets')) {
  if (name.endsWith('.mp4')) sizes['/assets/' + name] = statSync('.build/site/assets/' + name).size
}
console.log(JSON.stringify(sizes))
JS
