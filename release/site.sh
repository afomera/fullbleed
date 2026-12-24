#!/bin/bash
# Stage only web files and the single installer named by the homepage.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(plutil -extract CFBundleShortVersionString raw -o - Info.plist)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
dmg="FullBleed-$version-arm64.dmg"
if [[ $(grep -Fc "href=\"downloads/$dmg\"" site/index.html) != 2 ]]; then
  echo "Homepage download links must both point to $dmg" >&2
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
cp "site/downloads/$dmg.sha256" "$stage/downloads/"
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
)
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
