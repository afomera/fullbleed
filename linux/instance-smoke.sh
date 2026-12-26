#!/bin/sh
# File-manager handoff must work with CLI/MCP disabled, including dirty tabs.
set -eu
unset WAYLAND_DISPLAY DISPLAY
tmp=$(mktemp -d)
trap 'rm -rf "$tmp" 2>/dev/null || { sleep .5; rm -rf "$tmp"; }' EXIT
export HOME="$tmp" XDG_CONFIG_HOME="$tmp/config" XDG_RUNTIME_DIR="$tmp" FULLBLEED_SOCKET="$tmp/agent.sock"
mkdir -p "$XDG_CONFIG_HOME/fullbleed"
printf '%s\n' '{"initial":"write","tabs":false,"agent":"off"}' > "$XDG_CONFIG_HOME/fullbleed/settings.json"
printf 'Original\n' > "$tmp/First.md"
printf 'Two\n' > "$tmp/Two #2.md"
printf 'Three\n' > "$tmp/Three.md"
xvfb-run -a -s '-screen 0 1320x880x24 -nolisten tcp' sh -eu <<'SESSION'
app="$PWD/.build/linux/fullbleed"
"$app" open "$HOME/First.md" > "$HOME/app.log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; cat "$HOME/app.log"' EXIT
id=$(timeout 20 xdotool search --sync --onlyvisible --name 'First.md$' | head -1)
test -n "$id"
xdotool windowfocus --sync "$id"
sleep .7
xdotool type --delay 60 Draft
sleep .4
cd "$HOME"
timeout 12 "$app" open "Two #2.md" Three.md
xdotool getwindowname "$id" | grep -F Three.md
xdotool key ctrl+shift+Tab
sleep .4
xdotool getwindowname "$id" | grep -F 'Two #2.md'
timeout 12 "$app" open First.md
xdotool getwindowname "$id" | grep -F First.md
test "$(cat First.md)" = Original
xdotool key ctrl+s
sleep .5
grep -Fq Draft First.md
test ! -e "$FULLBLEED_SOCKET"
if "$app" read >/dev/null 2>&1; then exit 1; fi
echo 'Desktop launches, dirty tab recovery and disabled agent isolation passed'
SESSION
