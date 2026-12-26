#!/bin/sh
# Exercise native window restoration without interacting with a user's display.
set -eu
tmp=$(mktemp -d)
pid=
server=
cleanup() {
    if [ -n "$pid" ]; then kill "$pid" 2>/dev/null || true; fi
    if [ -n "$server" ]; then kill "$server" 2>/dev/null || true; fi
    # A session helper may finish a cache write as Xvfb shuts down.
    rm -rf "$tmp" 2>/dev/null || { sleep .5; rm -rf "$tmp"; }
}
trap cleanup EXIT
export XDG_RUNTIME_DIR="$tmp" XDG_CONFIG_HOME="$tmp/config" HOME="$tmp"
unset WAYLAND_DISPLAY DISPLAY FULLBLEED_SOCKET
Xvfb -displayfd 3 -screen 0 1024x720x24 -nolisten tcp 3>"$tmp/display" &
server=$!
timeout 15 sh -c 'until [ -s "$1" ]; do sleep .1; done' sh "$tmp/display"
export DISPLAY=":$(cat "$tmp/display")"

find_window() {
    id=$(timeout 15 xdotool search --sync --onlyvisible --name "$1" | head -1)
    test -n "$id"
    timeout 5 xdotool windowfocus --sync "$id"
    sleep .5
    echo "$id"
}
check_size() {
    xdotool getwindowgeometry "$1" | grep -F "Geometry: $2"
}
launch() {
    .build/linux/fullbleed "$tmp/Test.md" >"$tmp/log" 2>&1 &
    pid=$!
    main=$(find_window 'Test.md$')
}
quit() {
    xdotool windowfocus --sync "$main" key ctrl+q
    wait "$pid"
    pid=
}

printf '# Hello\n' > "$tmp/Test.md"
launch
check_size "$main" 1000x672
xdotool windowsize "$main" 900 600
sleep .3
xdotool key ctrl+equal
sleep .4
check_size "$main" 900x600
xdotool key ctrl+comma
prefs=$(find_window '^FullBleed Settings$')
xdotool windowsize "$prefs" 810 510
sleep .4
xdotool key Escape
xdotool windowfocus --sync "$main" key ctrl+shift+p
pane=$(find_window '^Preview')
xdotool windowsize "$pane" 550 460
sleep .2
quit

launch
check_size "$main" 900x600
xdotool key ctrl+comma
prefs=$(find_window '^FullBleed Settings$')
check_size "$prefs" 810x510
xdotool key Escape
xdotool windowfocus --sync "$main" key ctrl+shift+w
pane=$(find_window '^Source')
check_size "$pane" 550x460
quit
echo 'Window fit, independent sizes, app restart and detached pane checks passed.'
