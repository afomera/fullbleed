#!/bin/sh
# Xvfb delivers pointer events to nested Weston. Neither client is allowed
# an X11 connection, so the file transfer must go through wl_data_device.
set -eu
unset WAYLAND_DISPLAY DISPLAY FULLBLEED_SOCKET
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" XDG_CONFIG_HOME="$tmp/config" XDG_RUNTIME_DIR="$tmp"
export GSK_RENDERER=cairo GTK_A11Y=none
mkdir -p "$XDG_CONFIG_HOME/fullbleed"
echo '{"agent":"read","theme":"Dark","remote_images":false}' > "$XDG_CONFIG_HOME/fullbleed/settings.json"
echo '# Before' > "$tmp/Before.md"
echo '# Wayland file drop' > "$tmp/After drop.md"
dbus-run-session -- xvfb-run -a -s '-screen 0 1500x1020x24 -nolisten tcp' sh -eu <<'SESSION'
weston --backend=x11-backend.so --renderer=pixman --socket=fullbleed-check --width=1430 --height=950 --idle-time=0 --no-config >"$HOME/weston.log" 2>&1 &
compositor=$!
trap 'kill "$compositor" 2>/dev/null || true' EXIT
export WAYLAND_DISPLAY=fullbleed-check
timeout 10 sh -c 'until [ -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ]; do sleep .1; done' || { cat "$HOME/weston.log"; exit 1; }
# Weston does not always set WM_NAME. It is the only X window besides root.
host=$(timeout 10 sh -c 'while :; do
    set -- $(xdotool search --onlyvisible --name ".*")
    if [ "$#" -gt 1 ]; then echo "$2"; break; fi
    sleep .1
done')
test -n "$host"
xdotool windowfocus --sync "$host"
app=.build/linux/fullbleed
env -u DISPLAY WAYLAND_DEBUG=1 "$app" open "$HOME/Before.md" >"$HOME/app.log" 2>&1 &
pid=$!
trap 'kill "$pid" "$compositor" 2>/dev/null || true' EXIT
timeout 20 sh -c 'until [ -S "$XDG_RUNTIME_DIR/fullbleed/agent.sock" ]; do sleep .1; done'
sleep 2
"$app" read | grep -q 'Before.md'
# GTK provides a real native drag source. The green handle can be anywhere
# on the desktop because each compositor chooses its own initial placement.
env -u DISPLAY GDK_BACKEND=wayland /usr/bin/python3 - <<'PY' &
import gi, pathlib
gi.require_version('Gtk','4.0')
gi.require_version('Gdk','4.0')
from gi.repository import Gdk, Gtk, GLib
window = Gtk.Window(title='Markdown file', default_width=190, default_height=130)
css = Gtk.CssProvider()
css.load_from_data(b'window { background: #00ff00; }')
Gtk.StyleContext.add_provider_for_display(window.get_display(), css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
drag = Gtk.DragSource(actions=Gdk.DragAction.COPY)
uri = (pathlib.Path.home() / 'After drop.md').as_uri() + '\r\n'
drag.set_content(Gdk.ContentProvider.new_for_bytes('text/uri-list', GLib.Bytes.new(uri.encode())))
window.add_controller(drag)
window.present()
GLib.MainLoop().run()
PY
source=$!
trap 'kill "$source" "$pid" "$compositor" 2>/dev/null || true' EXIT
sleep 2
import -window "$host" "$HOME/desktop.png"
# Locate client interiors without relying on screen positions or title bars.
convert "$HOME/desktop.png" -depth 8 rgb:"$HOME/pixels"
width=$(identify -format '%w' "$HOME/desktop.png")
/usr/bin/python3 - "$host" "$width" <<'PY'
import pathlib, sys, subprocess, time
pixels=(pathlib.Path.home()/'pixels').read_bytes()
width=int(sys.argv[2])
def point(color):
    i=pixels.find(bytes.fromhex(color)*60)
    if i<0: raise RuntimeError('No '+color+' on desktop')
    return (i//3%width+30,i//3//width+12)
x,y=point('00ff00')
u,v=point('1e1d24')
def mouse(*args):
    subprocess.run(['xdotool', *map(str,args)],check=True)
mouse('mousemove','--window',sys.argv[1],x,y)
time.sleep(.25)
mouse('mousedown',1)
for i in range(1,31):
    mouse('mousemove','--window',sys.argv[1],x+(u-x)*i//30,y+(v-y)*i//30)
    time.sleep(.04)
mouse('mouseup',1)
PY
sleep 2
grep 'wl_data_offer.*receive.*text/uri-list' "$HOME/app.log" || { tail -20 "$HOME/app.log"; exit 1; }
"$app" read | grep -q 'Wayland file drop'
echo 'Wayland file drop and opening a path with spaces passed.'
SESSION
