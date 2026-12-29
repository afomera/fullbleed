#!/bin/sh
# Follow rendered links with automatic tabs disabled. Read the live caret
# and draft through the local CLI without saving either document.
set -eu
unset WAYLAND_DISPLAY DISPLAY
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" XDG_RUNTIME_DIR="$tmp" XDG_CONFIG_HOME="$tmp/config" FULLBLEED_SOCKET="$tmp/agent.sock"
mkdir -p "$XDG_CONFIG_HOME/fullbleed" "$tmp/Notes" "$tmp/Plans"
echo '{"initial":"read","tabs":false,"agent":"read","theme":"Light","remote_images":false}' > "$XDG_CONFIG_HOME/fullbleed/settings.json"
echo '[Read the weekly plan](../Plans/Week%20%231.md#next-steps)' > "$tmp/Notes/Index.md"
{ printf '# Week\n\n'; yes 'Line' | head -n 90; printf '\n## Next steps\n\nBody\n'; } > "$tmp/Plans/Week #1.md"
xvfb-run -a -s '-screen 0 1320x880x24 -nolisten tcp' sh -eu <<'SESSION'
app=.build/linux/fullbleed
"$app" "$HOME/Notes/Index.md" > "$HOME/log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; cat "$HOME/log"' EXIT
id=$(timeout 20 xdotool search --sync --onlyvisible --name 'Index.md' | head -1)
xdotool windowfocus --sync "$id"
timeout 15 sh -c 'until [ -S "$FULLBLEED_SOCKET" ]; do sleep .1; done'
xdotool key ctrl+3
sleep .6
xdotool mousemove --window "$id" 55 90 sleep .15 click 1
sleep .7
check_plan() {
    "$app" read > "$HOME/state"
    "$app" list > "$HOME/tabs"
    python3 - "$1" <<'PYTEST'
import json, pathlib, sys
home = pathlib.Path.home()
state = json.loads((home / 'state').read_text())
tabs = json.loads((home / 'tabs').read_text())
assert len(tabs['tabs']) == 2 and tabs['active'] == state['id']
assert state['name'] == 'Week #1.md'
assert state['text'] == (home / 'Plans/Week #1.md').read_text() + sys.argv[1]
assert state['dirty'] == bool(sys.argv[1])
assert state['selection']['from'] == state['selection']['to'] == state['text'].index('## Next steps')
PYTEST
}
check_plan ""
# Edit the destination, return to the index and follow the same link in Visual.
xdotool key --delay 200 ctrl+1 ctrl+End x ctrl+Tab ctrl+4
sleep .6
"$app" read | grep -Fq '"name":"Index.md"'
xdotool mousemove --window "$id" 55 128 sleep .15 keydown ctrl click 1 keyup ctrl
sleep .7
check_plan x
echo 'PASS local links in Preview and Visual, heading jumps and dirty tab reuse'
SESSION
