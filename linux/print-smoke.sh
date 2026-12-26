#!/bin/sh
# Never send events to the user's desktop or accept a printer selection.
set -eu
app="$PWD/.build/linux/fullbleed"
tmp=$(mktemp -d)
pid=
server=
cleanup() {
    if [ -n "$pid" ]; then kill "$pid" 2>/dev/null || true; fi
    if [ -n "$server" ]; then kill "$server" 2>/dev/null || true; fi
    if [ -f "$tmp/log" ]; then tail -10 "$tmp/log"; fi
    rm -rf "$tmp"
}
trap cleanup EXIT
unset DISPLAY WAYLAND_DISPLAY FULLBLEED_SOCKET
export HOME="$tmp" XDG_CONFIG_HOME="$tmp/config" XDG_RUNTIME_DIR="$tmp" XDG_CACHE_HOME="$tmp/cache"
export FULLBLEED_FILE_DIALOG=path XDG_CURRENT_DESKTOP=GNOME GTK_A11Y=none GSK_RENDERER=cairo
mkdir -p "$XDG_CONFIG_HOME/gtk-4.0"
printf '[Settings]\ngtk-print-backends=file\n' > "$XDG_CONFIG_HOME/gtk-4.0/settings.ini"
Xvfb -displayfd 3 -screen 0 1320x880x24 -nolisten tcp 3>"$tmp/display" &
server=$!
timeout 15 sh -c 'until [ -s "$1" ]; do sleep .1; done' sh "$tmp/display"
export DISPLAY=":$(cat "$tmp/display")"
cd "$tmp"
printf '# Print me\n\nA **local** PDF.\n' > Draft.md
"$app" open "$tmp/Draft.md" >log 2>&1 &
pid=$!
id=$(timeout 30 xdotool search --sync --onlyvisible --name FullBleed | head -1)
test -n "$id"
timeout 10 xdotool windowfocus --sync "$id"
sleep 1
xdotool key ctrl+p
# GTK may omit WM_NAME for this dialog. Identify it by owning PID instead.
dialog=$(timeout 45 sh -c 'while :; do
    for w in $(xdotool search --onlyvisible --pid "$1"); do
        if [ "$w" != "$2" ]; then echo "$w"; exit; fi
    done
    sleep .2
done' sh "$pid" "$id")
timeout 10 xdotool windowfocus --sync "$dialog"
sleep .5
xdotool key Escape
timeout 10 sh -c 'while xdotool search --onlyvisible --pid "$1" | grep -qx "$2"; do sleep .2; done' sh "$pid" "$dialog"
test ! -e output.pdf
test ! -e Draft.pdf
timeout 10 xdotool windowfocus --sync "$id"
xdotool key ctrl+shift+y
sleep 1
xdotool key Return
timeout 40 sh -c 'until [ -s Draft.pdf ]; do sleep .2; done'
head -c 5 Draft.pdf | grep -q '%PDF-'
kill -0 "$pid"
echo 'Native print dialog cancellation and direct Save as PDF passed.'
