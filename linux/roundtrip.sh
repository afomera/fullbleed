#!/bin/sh
# Exercise the same Markdown fixtures as the Mac app on a private desktop.
set -eu
unset DISPLAY WAYLAND_DISPLAY FULLBLEED_SOCKET
tmp=$(mktemp -d)
pid=
server=
cleanup() {
    if [ -n "$pid" ]; then kill "$pid" 2>/dev/null || true; fi
    if [ -n "$server" ]; then kill "$server" 2>/dev/null || true; fi
    rm -rf "$tmp"
}
trap cleanup EXIT
export XDG_RUNTIME_DIR="$tmp" XDG_CONFIG_HOME="$tmp/config" FULLBLEED_SOCKET="$tmp/agent.sock"
Xvfb -displayfd 3 -screen 0 1320x880x24 -nolisten tcp 3>"$tmp/display" &
server=$!
timeout 15 sh -c 'until [ -s "$1" ]; do sleep .1; done' sh "$tmp/display"
export DISPLAY=":$(cat "$tmp/display")"
mkdir -p "$XDG_CONFIG_HOME/fullbleed" "$tmp/notes"
printf '%s\n' '{"agent":"edit","remote_images":false,"initial":"split"}' > "$XDG_CONFIG_HOME/fullbleed/settings.json"
cp examples/*.md "$tmp/notes/"
printf '%b' '# Café 🩸\r\n\r\n- [x] Task\r\n' > "$tmp/crlf.md"
cp "$tmp/crlf.md" "$tmp/notes/"
app=.build/linux/fullbleed
"$app" open "$tmp"/notes/*.md >"$tmp/log" 2>&1 &
pid=$!
id=$(timeout 30 xdotool search --sync --onlyvisible --name FullBleed | head -1)
if [ -z "$id" ]; then cat "$tmp/log"; exit 1; fi
timeout 10 xdotool windowfocus --sync "$id"
timeout 15 sh -c 'until [ -S "$FULLBLEED_SOCKET" ]; do sleep .1; done'
tab=0
for doc in "$tmp"/notes/*.md; do
    tab=$((tab+1))
    name=${doc##*/}
    original=examples/$name
    if [ "$name" = crlf.md ]; then original=$tmp/crlf.md; fi
    "$app" activate "$tab" | grep -Fq "$name"
    xdotool key --delay 140 ctrl+4 ctrl+3 ctrl+2
    rev=$("$app" read | sed -n 's/.*"revision":"\([^"]*\)".*/\1/p')
    test -n "$rev"
    "$app" append --revision "$rev" --text 'temporary edit' >/dev/null
    cat "$original" > "$tmp/expected"
    printf %s 'temporary edit' >> "$tmp/expected"
    xdotool key ctrl+s
    timeout 10 sh -c 'until cmp -s "$1" "$2"; do sleep .1; done' sh "$doc" "$tmp/expected"
    xdotool key --delay 140 ctrl+z ctrl+s
    timeout 10 sh -c 'until cmp -s "$1" "$2"; do sleep .1; done' sh "$doc" "$original"
    echo "$name passed edit, save, undo and byte-for-byte restore."
done
