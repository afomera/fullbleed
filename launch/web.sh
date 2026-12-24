#!/bin/sh
set -eu
cd "$(dirname "$0")/../.build/launch"
case "${1:-}" in
  light|dark) mode=$1 ;;
  *) echo 'Usage: sh launch/web.sh light|dark' >&2; exit 2 ;;
esac
movie="FullBleed-review-$mode.mp4"
web="web-$mode.mp4"

# The finished mix includes the Finder comparison and bleep. Reject a
# short render before publishing a film that doesn't match the captions.
ffprobe -v error -show_entries format=duration -of csv=p=0 "$movie" |
  awk '$1 >= 76.95 && $1 <= 77.05 { ok=1 } END { exit !ok }' ||
  { echo "Expected the full 77-second film in $movie" >&2; exit 1; }
ffmpeg -v error -y -ss 2.5 -i "$movie" -frames:v 1 -q:v 2 "poster-$mode.jpg"
ffmpeg -v error -y -ss 65.5 -i "$movie" -frames:v 1 -q:v 2 "reveal-$mode.jpg"
ffmpeg -v error -y -i "$movie" -map 0:v:0 -map 0:a:0 -vf fps=30 \
  -c:v libx264 -preset slow -crf 23 -pix_fmt yuv420p \
  -colorspace bt709 -color_primaries bt709 -color_trc bt709 \
  -c:a copy -movflags +faststart "$web"
# Pick frames on the 30 fps timeline. The final row covers the entire aside.
ffmpeg -v error -i "$web" -vf "select='eq(n,75)+eq(n,155)+eq(n,267)+eq(n,320)+eq(n,429)+eq(n,498)+eq(n,644)+eq(n,680)+eq(n,807)+eq(n,900)+eq(n,1007)+eq(n,1106)+eq(n,1143)+eq(n,1250)+eq(n,1344)+eq(n,1394)+eq(n,1426)+eq(n,1455)+eq(n,1488)+eq(n,1575)+eq(n,1635)+eq(n,1714)+eq(n,1794)+eq(n,1965)+eq(n,2105)+eq(n,2156)+eq(n,2234)+eq(n,2294)',scale=480:-2,tile=4x7:padding=3:color=black" -frames:v 1 -q:v 2 -y "contact-$mode.jpg"
