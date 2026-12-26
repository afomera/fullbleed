#!/bin/sh
# Run only on disposable displays. The optional Wayland check requires
# sway, wtype and INPUT_METHOD_XML pointing at wlroots' protocol/
# input-method-unstable-v2.xml. Sway must run as an unprivileged user.
set -eu
unset DISPLAY WAYLAND_DISPLAY FULLBLEED_SOCKET SWAYSOCK
tmp=$(mktemp -d)
export HOME="$tmp" XDG_RUNTIME_DIR="$tmp" XDG_CONFIG_HOME="$tmp/config"
export FULLBLEED_SOCKET="$tmp/editor.sock"
mkdir -p "$XDG_CONFIG_HOME/fullbleed"
app=.build/linux/fullbleed
pid= server= method= keyboard=
cleanup() {
    for process in "$pid" "$method" "$keyboard" "$server"; do
        if [ -n "$process" ]; then kill "$process" 2>/dev/null || true; fi
    done
    rm -rf "$tmp"
}
trap cleanup EXIT
launch() {
    printf '%s\n' '{"agent":"read","initial":"write","remote_images":false}' > "$XDG_CONFIG_HOME/fullbleed/settings.json"
    printf 'Hello 中文' > "$tmp/ime.md"
    "$app" open "$tmp/ime.md" > "$tmp/editor.log" 2>&1 &
    pid=$!
    timeout 25 sh -c 'until [ -S "$FULLBLEED_SOCKET" ]; do sleep .1; done' || { cat "$tmp/editor.log"; exit 1; }
}
check_text() {
    timeout 12 sh -c 'until "$1" read | grep -Fq "$2"; do sleep .15; done' sh "$app" "\"text\":\"$1\""
}

Xvfb -displayfd 3 -screen 0 1320x880x24 -nolisten tcp 3>"$tmp/display" &
server=$!
timeout 10 sh -c 'until [ -s "$HOME/display" ]; do sleep .1; done'
export DISPLAY=":$(cat "$tmp/display")"
launch
id=$(timeout 20 xdotool search --sync --onlyvisible --name FullBleed | head -1)
test -n "$id"
xdotool windowfocus --sync "$id"
xmodmap -e 'keycode 191 = dead_acute' -e 'keycode 192 = Multi_key'
sleep 1
xdotool key --delay 180 dead_acute e Multi_key o e
check_text 'éœHello 中文'
xdotool key --delay 180 ctrl+z ctrl+z
check_text 'Hello 中文'
echo 'X11 dead keys, Compose and undo passed.'

if [ -z "${INPUT_METHOD_XML:-}" ]; then exit 0; fi
kill "$pid" "$server"
wait "$pid" || true
pid= server=
unset DISPLAY
export FULLBLEED_SOCKET="$tmp/wayland.sock"
wayland-scanner client-header "$INPUT_METHOD_XML" "$tmp/input.h"
wayland-scanner private-code "$INPUT_METHOD_XML" "$tmp/input.c"
cc -I"$tmp" linux/test-input-method.c "$tmp/input.c" -lwayland-client -o "$tmp/method"
echo 'output * resolution 1320x880' > "$tmp/sway.conf"
WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 sway -c "$tmp/sway.conf" >"$tmp/sway.log" 2>&1 &
server=$!
timeout 10 sh -c 'until [ -S "$HOME/wayland-1" ]; do sleep .1; done' || { cat "$tmp/sway.log"; exit 1; }
export WAYLAND_DISPLAY=wayland-1
wtype -s 120000 &
keyboard=$!
(cd "$tmp" && exec ./method) &
method=$!
sleep .5
launch
for mode in 1 4; do
    wtype -M ctrl -k "$mode" -m ctrl
    sleep .5
    touch "$tmp/start-$mode"
    timeout 10 sh -c 'until [ -e "$1" ]; do sleep .1; done' sh "$tmp/preedit-$mode"
    sleep .5
    check_text 'Hello 中文'
    "$app" read | grep -q '"dirty":false'
    touch "$tmp/commit-$mode"
    check_text '日本Hello 中文'
    touch "$tmp/replace-$mode"
    check_text '日本語Hello 中文'
    wtype -M ctrl -k z -m ctrl
    check_text '日本Hello 中文'
    wtype -M ctrl -k z -m ctrl
    check_text 'Hello 中文'
done
echo 'Wayland text-input-v3 preedit, commit, reconversion and undo passed in Source and Visual.'
