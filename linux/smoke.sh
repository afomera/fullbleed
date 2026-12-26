#!/bin/sh
# Never send keys to the developer's own display.
set -eu
tmp=$(mktemp -d)
pid=
server=
cleanup() {
    if [ -n "$pid" ]; then kill "$pid" 2>/dev/null || true; fi
    if [ -n "$server" ]; then kill "$server" 2>/dev/null || true; fi
    rm -rf "$tmp"
}
trap cleanup EXIT
export XDG_RUNTIME_DIR="$tmp"
unset WAYLAND_DISPLAY DISPLAY
Xvfb -displayfd 3 -screen 0 1320x880x24 -nolisten tcp 3>"$tmp/display" &
server=$!
timeout 15 sh -c 'until [ -s "$1" ]; do sleep .1; done' sh "$tmp/display"
export DISPLAY=":$(cat "$tmp/display")"
file="$tmp/First flight.md"
cp linux/example.md "$file"
.build/linux/fullbleed "$file" >"$tmp/log" 2>&1 &
pid=$!
id=$(timeout 20 xdotool search --sync --onlyvisible --name 'FullBleed' | head -1)
if [ -z "$id" ]; then cat "$tmp/log"; exit 1; fi
timeout 10 xdotool windowfocus --sync "$id"
sleep 2
import -window "$id" .build/linux/split.png
xdotool key End
xdotool type --delay 45 ' on Linux'
xdotool key ctrl+s
sleep 2
sed '1s/$/ on Linux/' linux/example.md >"$tmp/expected"
diff -u "$tmp/expected" "$file"

# Exercise the live preview and source history before changing layout.
xdotool mousemove --window "$id" 662 342 click 1
sleep .4
xdotool key ctrl+s
sleep 1
grep -Fxq -- '- [x] Take it for a spin' "$file"
xdotool key ctrl+z ctrl+s
sleep 1
diff -u "$tmp/expected" "$file"
xdotool key ctrl+a
xdotool type --delay 60 'Hello'
xdotool key BackSpace ctrl+z ctrl+s
sleep 2
test "$(cat "$file")" = Hello
xdotool mousemove --window "$id" 202 809 click 1
sleep .5
import -window "$id" .build/linux/preview.png
xdotool mousemove --window "$id" 46 809 click 1
xdotool windowsize "$id" 760 460
sleep .5
xdotool key End Return
xdotool type 'World'
xdotool key ctrl+s
sleep .7
printf 'Hello\nWorld' >"$tmp/expected"
diff -u "$tmp/expected" "$file"
import -window "$id" .build/linux/edit.png

# A conflicting edit outside FullBleed must survive Ctrl+S.
printf 'External change' >"$file"
xdotool type '!'
xdotool key ctrl+s ctrl+q
sleep .5
kill -0 "$pid"
test "$(cat "$file")" = 'External change'
echo 'Linux window, editing, task toggle, undo, save, resize and conflict checks passed.'
