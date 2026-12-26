#!/bin/sh
# Use a private display, profile and session bus. Intercept ShowItems without
# launching the user's file manager or an application associated with a file.
set -eu
unset WAYLAND_DISPLAY DISPLAY FULLBLEED_SOCKET
tmp=$(mktemp -d)
trap 'rm -rf "$tmp" 2>/dev/null || { sleep .5; rm -rf "$tmp"; }' EXIT
export HOME="$tmp" XDG_RUNTIME_DIR="$tmp" XDG_CONFIG_HOME="$tmp/config"
export FULLBLEED_FILE_DIALOG=path FULLBLEED_SOCKET="$tmp/agent.sock"
mkdir -p "$XDG_CONFIG_HOME/fullbleed" "$tmp/Writing"
export file="$tmp/Writing/It's #1 筆.md"
cp linux/example.md "$file"
touch "$tmp/Writing/photo.png"
echo '{"agent":"read","theme":"Dark","remote_images":false}' > "$XDG_CONFIG_HOME/fullbleed/settings.json"
dbus-run-session -- xvfb-run -a -s '-screen 0 1320x880x24 -nolisten tcp' sh -eu <<'SESSION'
/usr/bin/python3 - <<'PY' &
from gi.repository import Gio, GLib
from pathlib import Path
home=Path.home()
name="org.freedesktop.FileManager1"
info=Gio.DBusNodeInfo.new_for_xml("""<node><interface name="org.freedesktop.FileManager1">
<method name="ShowItems"><arg type="as" direction="in"/><arg type="s" direction="in"/></method>
</interface></node>""")
def show(bus,sender,path,interface,method,args,reply):
    uris, token=args.unpack()
    assert len(uris)==1 and not token
    (home/'shown').write_text(Gio.File.new_for_uri(uris[0]).get_path())
    reply.return_value(None)
bus=Gio.bus_get_sync(Gio.BusType.SESSION,None)
bus.register_object('/org/freedesktop/FileManager1',info.interfaces[0],show,None,None)
Gio.bus_own_name_on_connection(bus,name,Gio.BusNameOwnerFlags.NONE,None,None)
GLib.MainLoop().run()
PY
manager=$!
app=.build/linux/fullbleed
"$app" open "$file" > "$HOME/app.log" 2>&1 &
pid=$!
trap 'kill "$pid" "$manager" 2>/dev/null || true' EXIT
id=$(timeout 20 xdotool search --sync --onlyvisible --name FullBleed | head -1)
test -n "$id"
xdotool windowfocus --sync "$id"
sleep 1
xdotool key F10
sleep .5
xdotool type --delay 60 callout
sleep .5
xdotool key --delay 200 Down Return
sleep .5
"$app" read | grep -Fq '"text":"> [!TIP]\n> Add your text here'
xdotool key ctrl+z
sleep .4
"$app" read | grep -Fq '"dirty":false'
xdotool mousemove --window "$id" 1224 27 click 1
sleep .5
xdotool type --delay 60 "file manager"
sleep .4
xdotool key Return
timeout 8 sh -c 'until [ -s "$HOME/shown" ]; do sleep .2; done'
test "$(cat "$HOME/shown")" = "$file"
rm "$HOME/shown"
xdotool key ctrl+shift+o
sleep .5
xdotool key Return
sleep .6
# The root and Markdown file come before photo.png.
xdotool mousemove --window "$id" 80 176 click 1
timeout 8 sh -c 'until [ -s "$HOME/shown" ]; do sleep .2; done'
test "$(cat "$HOME/shown")" = "$HOME/Writing/photo.png"
rm "$HOME/shown"
xdotool mousemove --window "$id" 80 145 click 3
sleep .5
xdotool mousemove --window "$id" 360 136 click 1
timeout 8 sh -c 'until [ -s "$HOME/shown" ]; do sleep .2; done'
test "$(cat "$HOME/shown")" = "$file"
xdotool mousemove --window "$id" 80 114 click 3
sleep .6
import -window "$id" .build/linux/location-menu.png
xdotool mousemove --window "$id" 360 183 click 1
sleep .6
grep -q '"roots":\[\]' "$XDG_CONFIG_HOME/fullbleed/locations.json"
test -f "$HOME/Writing/photo.png"
cmp "$file" linux/example.md
echo 'Command menu, undo, file-manager reveal and non-destructive sidebar removal passed.'
SESSION
