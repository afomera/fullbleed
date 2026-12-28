#!/bin/sh
# Exercise real shaping and selection with a second clipboard client on Xvfb.
set -eu
unset WAYLAND_DISPLAY DISPLAY
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" XDG_RUNTIME_DIR="$tmp" XDG_CONFIG_HOME="$tmp/config" FULLBLEED_SOCKET="$tmp/agent.sock"
mkdir -p "$XDG_CONFIG_HOME/fullbleed"
echo '{"agent":"read","theme":"Light","remote_images":false}' > "$XDG_CONFIG_HOME/fullbleed/settings.json"
printf 'مَرحبا **FullBleed** 42 هنا.\n\nHello שלום' > "$tmp/Mixed.md"
xvfb-run -a -s '-screen 0 1320x880x24 -nolisten tcp' sh -eu <<'SESSION'
app=.build/linux/fullbleed
"$app" "$HOME/Mixed.md" > "$HOME/log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; cat "$HOME/log"' EXIT
id=$(timeout 20 xdotool search --sync --onlyvisible --name 'Mixed.md' | head -1)
xdotool windowfocus --sync "$id"
timeout 15 sh -c 'until [ -S "$FULLBLEED_SOCKET" ]; do sleep .1; done'
copy_selection() {
    xdotool key ctrl+c
    sleep .4
    actual=$(timeout 5 xclip -selection clipboard -o -target UTF8_STRING)
    if [ "$actual" != "$1" ]; then
        echo "Expected [$1], copied [$actual]" >&2
        exit 1
    fi
}
for mode in 1 4; do
    xdotool key --delay 180 "ctrl+$mode" ctrl+Home shift+Left
    copy_selection 'مَ'
    xdotool key --delay 180 x
    sleep .3
    "$app" read | grep -Fq 'xرحبا **FullBleed** 42 هنا.'
    xdotool key ctrl+z
    sleep .4
    "$app" read | grep -Fq 'مَرحبا **FullBleed** 42 هنا.'
    # End belongs to the LTR paragraph. Inside the Hebrew word, Right
    # collapses the selection to its physical right (lower byte offset).
    xdotool key --delay 140 ctrl+End Left shift+Left
    copy_selection 'ל'
    xdotool key --delay 140 Right x
    sleep .3
    "$app" read | grep -Fq 'Hello שxלום'
    xdotool key ctrl+z
    sleep .4
    "$app" read | grep -Fq 'Hello שלום'
done
xdotool key ctrl+3
sleep .8
xdotool mousemove --window "$id" 1236 90 sleep .2 mousedown 1 sleep .2
xdotool mousemove --window "$id" 300 90 sleep .2 mouseup 1 sleep .3
copy_selection 'مَرحبا FullBleed 42 هنا.'
timeout 5 xclip -selection clipboard -o -target text/html | grep -Fq '<strong>FullBleed</strong>'
echo 'PASS RTL Source and Visual selection, replacement, undo and rich Preview copy'
SESSION
