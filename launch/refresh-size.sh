#!/bin/sh
# Refresh the size teaser from the original 60 fps master and the approved
# site's AAC stream. Only the final eight seconds need a fresh render.
set -eu
cd "$(dirname "$0")/.."
case "${1:-}" in
  dark) source=site/assets/launch.mp4 ;;
  light) source=site/assets/launch-film-light.mp4 ;;
  *) echo 'Usage: sh launch/refresh-size.sh dark|light' >&2; exit 2 ;;
esac
out=.build/launch
master="$out/FullBleed-review-$1.mp4"
web="$out/web-$1.mp4"
test "$(ffprobe -v error -select_streams v:0 -show_entries stream=nb_frames -of csv=p=0 "$master")" = 4620
FILM_THEME="$1" FPS=60 WIDTH=1920 node launch/render.mjs --ending
ffmpeg -v error -y -i "$master" -i "$out/Size-ending-bleep.mp4" -i "$source" \
  -filter_complex '[0:v]trim=end_frame=4140,setpts=PTS-STARTPTS,setsar=1[main];[1:v]trim=start_frame=240,setpts=PTS-STARTPTS,setsar=1[tail];[main][tail]concat=n=2:v=1:a=0,fps=30[film]' \
  -map '[film]' -map 2:a:0 -c:a copy -c:v libx264 -preset slow -crf 23 -pix_fmt yuv420p \
  -colorspace bt709 -color_primaries bt709 -color_trc bt709 -movflags +faststart "$web"
test "$(ffprobe -v error -select_streams v:0 -show_entries stream=nb_frames -of csv=p=0 "$web")" = 2310
audio_hash() { ffmpeg -v error -i "$1" -map 0:a:0 -c copy -f hash -; }
test "$(audio_hash "$source")" = "$(audio_hash "$web")"
node launch/check-cut.mjs "$web"
