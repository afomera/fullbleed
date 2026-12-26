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
export XDG_CONFIG_HOME="$tmp/config"
unset WAYLAND_DISPLAY DISPLAY FULLBLEED_SOCKET
Xvfb -displayfd 3 -screen 0 1320x880x24 -nolisten tcp 3>"$tmp/display" &
server=$!
timeout 15 sh -c 'until [ -s "$1" ]; do sleep .1; done' sh "$tmp/display"
export DISPLAY=":$(cat "$tmp/display")"
file="$tmp/First flight.md"
cp linux/example.md "$file"
# Exercise the no-argument launcher with a fresh profile and no recents.
FULLBLEED_FILE_DIALOG=path .build/linux/fullbleed >"$tmp/start.log" 2>&1 &
pid=$!
id=$(timeout 20 xdotool search --sync --onlyvisible --name '^FullBleed$' | head -1)
if [ -z "$id" ]; then cat "$tmp/start.log"; exit 1; fi
timeout 10 xdotool windowfocus --sync "$id"
sleep 1
import -window "$id" .build/linux/start.png
xdotool key Return
timeout 10 sh -c 'until xdotool getwindowname "$1" | grep -q Untitled; do sleep .2; done' sh "$id"
xdotool key ctrl+q
wait "$pid"
pid=

# Isolate the real Unix socket and exercise the same CLI and MCP commands as macOS.
mkdir -p "$XDG_CONFIG_HOME/fullbleed"
prefs="$XDG_CONFIG_HOME/fullbleed/settings.json"
printf '%s\n' '{"agent":"edit"}' > "$prefs"
app=.build/linux/fullbleed
"$app" open "$file" >"$tmp/agents.log" 2>&1 &
pid=$!
timeout 20 sh -c 'until [ -S "$XDG_RUNTIME_DIR/fullbleed/agent.sock" ]; do sleep .1; done'
"$app" list | grep -Fq 'First flight.md'
rev=$("$app" read | sed -n 's/.*"revision":"\([^"]*\)".*/\1/p')
test -n "$rev"
"$app" append --revision "$rev" --text 'Unsaved 🩸' > "$tmp/append"
if "$app" append --revision "$rev" --text 'stale' 2>"$tmp/stale"; then exit 1; fi
grep -q 'Stale revision' "$tmp/stale"
init='{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}'
list='{"jsonrpc":"2.0","id":2,"method":"tools/list"}'
read='{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"fullbleed_read","arguments":{}}}'
printf '%s\n' "$init" "$list" "$read" | "$app" mcp >"$tmp/readonly"
grep -q 'Unsaved 🩸' "$tmp/readonly"
if grep -q fullbleed_append "$tmp/readonly"; then exit 1; fi
rev=$(sed -n 's/.*"revision":"\([^"]*\)".*/\1/p' "$tmp/append")
"$app" mcp --edit >"$tmp/edit" <<EOF
$init
$list
{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"fullbleed_replace","arguments":{"revision":"$rev","find":"Unsaved 🩸","text":"Edited by MCP"}}}
EOF
grep -q fullbleed_append "$tmp/edit"
"$app" read | grep -Fq 'Edited by MCP'
cmp linux/example.md "$file"
"$app" theme-pair --light Light --dark Dark | grep -Fq '"appearance":"System"'
"$app" theme-use --name Dark | grep -Fq '"appearance":"Dark"'
kill "$pid"
wait "$pid" || true
pid=
printf '%s\n' '{}' > "$prefs"
echo 'Linux CLI, read-only MCP, revision-checked edits and theme pairing passed.'

FULLBLEED_FILE_DIALOG=path .build/linux/fullbleed "$file" >"$tmp/log" 2>&1 &
pid=$!
id=$(timeout 20 xdotool search --sync --onlyvisible --name 'FullBleed' | head -1)
if [ -z "$id" ]; then cat "$tmp/log"; exit 1; fi
timeout 10 xdotool windowfocus --sync "$id"
sleep 2
import -window "$id" .build/linux/split.png
# Open the enclosing folder, customize its icon, and verify XDG storage.
xdotool key ctrl+shift+o
sleep .7
xdotool key Return
sleep .7
grep -Fq "$tmp" "$XDG_CONFIG_HOME/fullbleed/locations.json"
xdotool mousemove --window "$id" 39 114 click 1
sleep .5
xdotool mousemove --window "$id" 420 129 click 1
sleep .6
grep -Fq '#38aeae' "$XDG_CONFIG_HOME/fullbleed/locations.json"
xdotool mousemove --window "$id" 739 333 click 1
sleep .5
import -window "$id" .build/linux/sidebar-smoke.png
xdotool mousemove --window "$id" 60 810 click 1
settings=$(timeout 20 xdotool search --sync --onlyvisible --name '^FullBleed Settings$' | head -1)
test -n "$settings"
test "$settings" != "$id"
xdotool windowfocus --sync "$settings"
xdotool windowsize "$settings" 810 510
sleep .8
xdotool key ctrl+2
sleep .6
import -window "$settings" .build/linux/settings-smoke.png
# The document keeps its own shortcuts and caret while Settings is open.
xdotool windowfocus --sync "$id"
xdotool key ctrl+1 ctrl+2
xdotool windowfocus --sync "$settings"
xdotool key ctrl+w
# Wait for this exact window to be destroyed. A tree search can race its
# removal between enumerating the window and reading its attributes.
wait_settings_closed() {
    timeout 10 sh -c 'while xdotool getwindowname "$1" >/dev/null 2>&1; do sleep .1; done' sh "$settings"
    kill -0 "$pid"
}
wait_settings_closed
xdotool windowfocus --sync "$id"
xdotool key ctrl+comma
settings=$(timeout 20 xdotool search --sync --onlyvisible --name '^FullBleed Settings$' | head -1)
test -n "$settings"
xdotool windowfocus --sync "$settings"
sleep .5
xdotool key Escape
wait_settings_closed
xdotool windowfocus --sync "$id"
sleep .5
xdotool mousemove --window "$id" 26 27 click 1
sleep .5

# Visual heading edits must retain the hidden source marker through a save.
xdotool key ctrl+4
sleep .7
xdotool mousemove --window "$id" 98 96 click 1
sleep .3
xdotool key Home shift+End
xdotool type --delay 60 'Test title'
xdotool key ctrl+s
sleep .8
grep -Fxq '# Test title' "$file"
import -window "$id" .build/linux/visual-smoke.png
xdotool key ctrl+2
sleep .5
xdotool mousemove --window "$id" 91 92 click 1
sleep .3
xdotool key Home Right Right shift+End
xdotool type --delay 50 'Bloody good Markdown'
xdotool key End
xdotool type --delay 45 ' on Linux'
xdotool key ctrl+s
sleep 2
sed '1s/$/ on Linux/' linux/example.md >"$tmp/expected"
diff -u "$tmp/expected" "$file"

# Case-insensitive Find should preserve its selection on Escape. Ctrl+Shift+X
# must format that selection rather than cutting the word from the document.
xdotool key ctrl+f
sleep .5
xdotool type --delay 80 'on linux'
sleep .4
xdotool key Escape
sleep .4
xdotool key ctrl+shift+x
sleep .4
xdotool key ctrl+s
sleep .6
grep -Fxq '# Bloody good Markdown ~~on Linux~~' "$file"
xdotool key ctrl+z ctrl+s
sleep .6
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

# Opening and closing a tab must not change the active document's contents.
xdotool key ctrl+t
sleep .6
xdotool getwindowname "$id" | grep -q Untitled
xdotool key ctrl+w
sleep .6
xdotool getwindowname "$id" | grep -q 'First flight'
xdotool key ctrl+shift+t
sleep .6
xdotool getwindowname "$id" | grep -q Untitled
xdotool key ctrl+w
sleep .6

# A conflicting edit outside FullBleed must survive Ctrl+S.
printf 'External change' >"$file"
xdotool type '!'
xdotool key ctrl+s ctrl+q
sleep .5
kill -0 "$pid"
test "$(cat "$file")" = 'External change'
echo 'Linux sidebar, Visual and source editing, tabs, tasks, undo, save, resize and conflict checks passed.'

# Exercise a real GTK chooser in the Docker image. Keep a separate HOME
# so the helper cannot add fixtures to a developer's recent files.
if command -v zenity >/dev/null; then
    kill "$pid"
    wait "$pid" || true
    pid=
    mkdir -p "$tmp/home"
    export HOME="$tmp/home" XDG_DATA_HOME="$tmp/home/data" XDG_CACHE_HOME="$tmp/home/cache"
    export GSK_RENDERER=cairo GTK_A11Y=none XDG_CURRENT_DESKTOP=GNOME
    unset FULLBLEED_FILE_DIALOG
    .build/linux/fullbleed "$file" >"$tmp/gtk.log" 2>&1 &
    pid=$!
    id=$(timeout 20 xdotool search --sync --onlyvisible --name 'First flight' | head -1)
    xdotool windowfocus --sync "$id"
    sleep 1
    xdotool key ctrl+o
    panel=$(timeout 15 xdotool search --sync --onlyvisible --name '^Open Markdown$' | head -1)
    xdotool windowfocus --sync "$panel"
    sleep .7
    xdotool key Escape
    sleep .8
    xdotool windowfocus --sync "$id"
    xdotool getwindowname "$id" | grep -q 'First flight'
    xdotool key ctrl+shift+s
    panel=$(timeout 15 xdotool search --sync --onlyvisible --name '^Save Markdown As$' | head -1)
    xdotool windowfocus --sync "$panel"
    sleep 1
    xdotool key ctrl+a
    xdotool type --delay 55 'Second flight.md'
    xdotool key Return
    timeout 15 sh -c 'until [ -s "$1" ]; do sleep .2; done' sh "$tmp/Second flight.md"
    cmp "$file" "$tmp/Second flight.md"
    echo 'Native GTK Open cancellation and Save As passed.'
fi
