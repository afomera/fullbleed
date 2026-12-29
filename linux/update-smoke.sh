#!/bin/sh
# Use a cached future release in an isolated profile. No network or live install.
set -eu
unset WAYLAND_DISPLAY DISPLAY FULLBLEED_SOCKET
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" XDG_RUNTIME_DIR="$tmp" XDG_CONFIG_HOME="$tmp/config"
mkdir -p "$XDG_CONFIG_HOME/fullbleed"
app=.build/linux/fullbleed
version=$("$app" --version | cut -d' ' -f2)
cat > "$XDG_CONFIG_HOME/fullbleed/settings.json" <<JSON
{"initial":"write","theme":"Light","updates":{"last":$(date +%s),"checked":"$version","available":"v9.0.0-beta.1","channel":"stable"}}
JSON
printf '# FullBleed\n\nA quiet update indicator.\n' > "$HOME/Notebook.md"
xvfb-run -a -s '-screen 0 1320x880x24 -nolisten tcp' sh -eu <<'SESSION'
.build/linux/fullbleed "$HOME/Notebook.md" &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true' EXIT
id=$(timeout 20 xdotool search --sync --onlyvisible --name 'Notebook.md' | head -1)
xdotool windowfocus --sync "$id"
eval "$(xdotool getwindowgeometry --shell "$id")"
sleep 6
import -window "$id" .build/linux/update-notice.png
test -z "$(xdotool search --onlyvisible --name '^FullBleed Settings$' || true)"
xdotool mousemove --window "$id" "$((WIDTH-150))" 26 click 1
settings=$(timeout 6 xdotool search --sync --onlyvisible --name '^FullBleed Settings$' | head -1)
test -n "$settings"
xdotool windowfocus --sync "$settings"
sleep 1
import -window "$settings" .build/linux/update-settings.png
echo "PASS background availability stays quiet until the indicator opens Settings"
SESSION
