#!/bin/sh
# Optional X11 integration test with fcitx5, libfcitx5gclient2 and fcitx5-pinyin.
# Use a private home, D-Bus session and X server for the engine and its profile.
set -eu
unset DISPLAY WAYLAND_DISPLAY IBUS_ADDRESS DBUS_SESSION_BUS_ADDRESS
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" XDG_RUNTIME_DIR="$tmp" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
export GTK_IM_MODULE=fcitx XMODIFIERS=@im=fcitx FULLBLEED_SOCKET="$tmp/editor.sock" LANG=C.UTF-8
mkdir -p "$XDG_CONFIG_HOME/fullbleed" "$XDG_CONFIG_HOME/fcitx5"
printf '%s\n' '{"agent":"read","initial":"write","remote_images":false}' > "$XDG_CONFIG_HOME/fullbleed/settings.json"
printf 'Hello' > "$tmp/ime.md"
cat > "$XDG_CONFIG_HOME/fcitx5/profile" <<'PROFILE'
[Groups/0]
Name=Default
Default Layout=us
DefaultIM=pinyin

[Groups/0/Items/0]
Name=keyboard-us
Layout=

[Groups/0/Items/1]
Name=pinyin
Layout=

[GroupOrder]
0=Default
PROFILE
dbus-run-session -- xvfb-run -a -s '-screen 0 1320x880x24 -nolisten tcp' sh -eu <<'SESSION'
fcitx5 -D > "$HOME/fcitx.log" 2>&1 &
engine=$!
cleanup() {
    if [ -n "${pid:-}" ]; then kill "$pid" 2>/dev/null || true; fi
    if [ -n "${watch:-}" ]; then kill "$watch" 2>/dev/null || true; fi
    timeout 3 fcitx5-remote -e || kill "$engine" 2>/dev/null || true
    wait "$engine" || true
    cat "$HOME/editor.log" 2>/dev/null || true
}
trap cleanup EXIT
timeout 10 gdbus wait --session org.fcitx.Fcitx5 || { cat "$HOME/fcitx.log"; exit 1; }
# Inspect just the synthetic document sent to the test input method.
dbus-monitor --session "type='method_call',interface='org.fcitx.Fcitx.InputContext1',member='SetSurroundingText'" \
    > "$HOME/context.log" &
watch=$!
app=.build/linux/fullbleed
G_DEBUG=fatal-criticals "$app" open "$HOME/ime.md" > "$HOME/editor.log" 2>&1 &
pid=$!
id=$(timeout 20 xdotool search --sync --onlyvisible --name FullBleed | head -1)
test -n "$id"
timeout 10 xdotool windowfocus --sync "$id"
check_text() {
    timeout 8 sh -c 'until "$1" read | grep -Fq "$2"; do sleep .2; done' sh "$app" "\"text\":\"$1\"" || { "$app" read; exit 1; }
}
check_text Hello
for mode in 1 4; do
    xdotool key ctrl+"$mode"
    timeout 10 sh -c 'until fcitx5-remote -o && test "$(fcitx5-remote -n)" = pinyin; do sleep .2; done'
    # Escape cancels the first phrase without changing the draft.
    xdotool type --delay 120 ai
    xdotool key Escape
    xdotool type --delay 120 nihao
    sleep .3
    check_text Hello
    "$app" read | grep -q '"dirty":false'
    xdotool key space
    check_text 你好Hello
    xdotool key ctrl+z
    check_text Hello
done
# Two Chinese characters, six UTF-8 bytes. Both cursor and anchor must be 2.
awk '/string "你好Hello"/ {getline; cursor=$2; getline; if(cursor==2 && $2==2) ok++} END {exit ok<2}' "$HOME/context.log"
echo 'X11 Fcitx5 Pinyin preedit, cancellation, conversion, commit, surrounding text and undo passed in Source and Visual.'
SESSION
