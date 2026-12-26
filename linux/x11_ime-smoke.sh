#!/bin/sh
# Optional integration test. Requires ibus, ibus-anthy and xvfb-run.
# Keep all keyboard input and engine changes in a private display/session.
set -eu
unset DISPLAY WAYLAND_DISPLAY IBUS_ADDRESS IBUS_USE_PORTAL DBUS_SESSION_BUS_ADDRESS FULLBLEED_SOCKET
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" XDG_RUNTIME_DIR="$tmp" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
export XMODIFIERS=@im=ibus FULLBLEED_SOCKET="$tmp/editor.sock" LANG=C.UTF-8
mkdir -p "$XDG_CONFIG_HOME/fullbleed"
printf '%s\n' '{"agent":"read","initial":"write","remote_images":false}' > "$XDG_CONFIG_HOME/fullbleed/settings.json"
printf 'Hello' > "$tmp/ime.md"
dbus-run-session -- xvfb-run -a -s '-screen 0 1320x880x24 -nolisten tcp' sh -eu <<'SESSION'
export GSETTINGS_BACKEND=keyfile
gsettings set org.freedesktop.ibus.engine.anthy.common input-mode 0
ibus-daemon -d --panel=disable --config=disable --emoji-extension=disable
timeout 10 sh -c 'until ibus list-engine 2>/dev/null | grep -q "anthy -"; do sleep .2; done'
app=.build/linux/fullbleed
"$app" open "$HOME/ime.md" > "$HOME/editor.log" 2>&1 &
pid=$!
cleanup() {
    kill "$pid" 2>/dev/null || true
    ibus exit || true
    cat "$HOME/editor.log"
}
trap cleanup EXIT
id=$(timeout 20 xdotool search --sync --onlyvisible --name FullBleed | head -1)
test -n "$id"
timeout 10 xdotool windowfocus --sync "$id"
sleep 1
ibus engine anthy || test "$(ibus engine)" = anthy
check_text() {
    timeout 8 sh -c 'until "$1" read | grep -Fq "$2"; do sleep .2; done' sh "$app" "\"text\":\"$1\"" || { "$app" read; exit 1; }
}
for mode in 1 4; do
    xdotool key ctrl+"$mode"
    sleep .5
    # Uncommitted input must not follow the user out of a window.
    xdotool type --delay 180 ai
    xdotool windowfocus 0
    sleep .3
    timeout 10 xdotool windowfocus --sync "$id"
    sleep .3
    xdotool type --delay 180 nihon
    sleep .5
    check_text Hello
    "$app" read | grep -q '"dirty":false'
    xdotool key --delay 300 space Return
    check_text 日本Hello
    xdotool key ctrl+z
    check_text Hello
done
echo 'X11 IBus Anthy preedit, conversion, commit and undo passed in Source and Visual.'
SESSION
