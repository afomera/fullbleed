#!/bin/sh
# Isolated display and profile. Reading selection through the CLI also checks
# that a read-only agent cannot pull a scrolled document back to the caret.
set -eu
unset DISPLAY WAYLAND_DISPLAY
tmp=$(mktemp -d)
trap 'rm -rf "$tmp" 2>/dev/null || { sleep .5; rm -rf "$tmp"; }' EXIT
export HOME="$tmp" XDG_CONFIG_HOME="$tmp/config" XDG_RUNTIME_DIR="$tmp" FULLBLEED_SOCKET="$tmp/agent.sock"
mkdir -p "$XDG_CONFIG_HOME/fullbleed"
echo '{"agent":"read","initial":"write","wrap":false,"theme":"Dark"}' > "$XDG_CONFIG_HOME/fullbleed/settings.json"
awk 'BEGIN{ for (i=1;i<=120;i++) {for (j=1;j<=25;j++) printf "line%03d-%03d ", i,j; printf "\n"} }' > "$HOME/list.md"
xvfb-run -a -s '-screen 0 1320x880x24 -nolisten tcp' sh -eu <<'SESSION'
app=.build/linux/fullbleed
"$app" open "$HOME/list.md" > "$HOME/log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; cat "$HOME/log"' EXIT
id=$(timeout 20 xdotool search --sync --onlyvisible --name FullBleed | head -1)
test -n "$id"
xdotool windowfocus --sync "$id"
xdotool windowsize "$id" 900 650
sleep 1
selection() {
    "$app" read | python3 -c 'import json,sys; s=json.load(sys.stdin)["selection"]; print(s["from"],s["to"])'
}
move() { xdotool mousemove --window "$id" "$1" "$2"; sleep .2; }
down() { move "$1" "$2"; xdotool mousedown 1; sleep .2; }
up() { xdotool mouseup 1; sleep .2; }
edge_drag() {
    down 61 98
    move 170 602
    set -- $(selection)
    test "$1" -ge "$lower"
    test "$1" -lt 301
    anchor=$1
    first=$2
    sleep .8
    up
    set -- $(selection)
    test "$anchor" -eq "$1"
    test "$2" -gt "$first"
    sleep .4
    test "$(selection)" = "$1 $2"
}

# Jump down, click a row, grab the thumb off-center and drag past the top.
down 893 550
up
test "$(selection)" = "0 0"
xdotool type --delay 60 T
sleep .5
"$app" read | grep -Fq '"text":"Tline001'
xdotool key ctrl+z
sleep .5
down 893 550
up
down 62 98
up
set -- $(selection)
test "$1" -gt 27000
down 893 535
move 800 5
up
# Jump right on a long unwrapped row, then drag past the last visible row.
down 800 602
up
test "$(selection)" = "$1 $2"
lower=140
edge_drag
xdotool key ctrl+4
sleep .6
down 893 56
up
lower=0
edge_drag
echo 'Source and Visual scroll tracks, read-only viewport stability and edge selection passed'

# Page through rendered text, return to the top using the track, then hold
# a drag against the bottom edge. More than one screen should be copied.
seq -f 'Line%03g' 80 | sed G > "$HOME/reading.md"
timeout 12 "$app" open "$HOME/reading.md"
xdotool key ctrl+3
sleep .6
xdotool key --delay 250 Next End
sleep .5
down 894 80
up
down 24 87
move 130 608
sleep 1.5
up
xdotool key --delay 200 ctrl+c ctrl+1 ctrl+End ctrl+v
sleep .5
"$app" read | python3 -c '
import json,sys
copy=json.load(sys.stdin)["text"].split("Line080",1)[1].strip()
assert copy.startswith("Line001") and "Line020" in copy, copy
'
echo 'Rendered selection keeps scrolling while held at the edge'
SESSION
