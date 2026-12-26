#!/bin/sh
# Xvfb delivers pointer events to nested Weston. Neither client is allowed
# an X11 connection, so the file transfer must go through wl_data_device.
set -eu
unset WAYLAND_DISPLAY DISPLAY FULLBLEED_SOCKET
tmp=$(mktemp -d)
# D-Bus helpers may finish a cache write as the private session shuts down.
cleanup() {
    rm -rf "$tmp" 2>/dev/null || { sleep .5; rm -rf "$tmp"; }
}
trap cleanup EXIT
export HOME="$tmp" XDG_CONFIG_HOME="$tmp/config" XDG_RUNTIME_DIR="$tmp"
export GSK_RENDERER=cairo GTK_A11Y=none
mkdir -p "$XDG_CONFIG_HOME/fullbleed"
echo '{"agent":"read","theme":"Dark","remote_images":false}' > "$XDG_CONFIG_HOME/fullbleed/settings.json"
echo 'Hello **café**' > "$tmp/Before.md"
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
# Weston leaves decoration to the client. Locate the top right corner
# independently after each configure, checking the actual surface width
# as well as the requests. Weston delegates the restore size to the app.
window_action() {
    import -window "$host" "$HOME/window.png"
    convert "$HOME/window.png" -depth 8 rgb:"$HOME/window.rgb"
    /usr/bin/python3 - "$host" "$(identify -format '%w' "$HOME/window.png")" "$1" <<'PY'
import pathlib, subprocess, sys
pixels=(pathlib.Path.home()/'window.rgb').read_bytes()
width=int(sys.argv[2])
i=pixels.find(bytes.fromhex('1c1b21')*400)
assert i>=0, 'Missing title bar'
y=i//3//width
row=pixels[y*width*3:(y+1)*width*3]
left=i//3%width
right=row.rfind(bytes.fromhex('1c1b21')*12)//3+12
expected=width if sys.argv[3]=='restore' else 1260
assert right-left==expected, (sys.argv[3],right-left,expected)
def mouse(x,y,*args):
    subprocess.run(['xdotool','mousemove','--window',sys.argv[1],str(x),str(y),'sleep','0.3',*args],check=True)
if sys.argv[3]=='maximize':
    # Visit a neutral area, the sidebar button, the editor and the frame.
    # Entering away from the edge must not select a corner resize cursor.
    for dx,dy in [(400,65),(28,65),(130,160),(1259,250),(400,65)]:
        mouse(left+dx,y+dy)
if sys.argv[3]=='resize':
    mouse(right-2,y+250,'mousedown','1','sleep','0.2','mousemove_relative','--','-100','0','sleep','0.2','mouseup','1')
else:
    mouse(right-56,y+19,'click','1')
PY
    sleep 1
}
window_action maximize
if grep -q 'wp_cursor_shape_manager_v1.*get_pointer' "$HOME/app.log"; then
    for shape in 1 4 9 26; do
        grep -Eq "wp_cursor_shape_device_v1.*set_shape\([0-9]+, $shape\)" "$HOME/app.log" || {
            grep 'set_shape' "$HOME/app.log"
            exit 1
        }
    done
    echo 'Wayland default, pointer, text and resize cursor transitions passed.'
fi
grep -q 'xdg_toplevel.*\.set_maximized(' "$HOME/app.log"
window_action restore
grep -q 'xdg_toplevel.*\.unset_maximized(' "$HOME/app.log"
window_action resize
grep -q 'xdg_toplevel.*\.resize(' "$HOME/app.log"
echo 'Wayland maximize, restore and edge resize passed.'
# The two windows have independent Wayland connections. Click inside each
# surface by its theme color, since Weston chooses the initial locations.
focus_pane() {
    import -window "$host" "$HOME/window.png"
    convert "$HOME/window.png" -depth 8 rgb:"$HOME/window.rgb"
    /usr/bin/python3 - "$host" "$(identify -format '%w' "$HOME/window.png")" "$1" <<'PY'
import pathlib, subprocess, sys
pixels=(pathlib.Path.home()/'window.rgb').read_bytes()
width=int(sys.argv[2])
i=pixels.find(bytes.fromhex(sys.argv[3])*140)
assert i>=0, 'Missing pane '+sys.argv[3]
x,y=i//3%width+35,i//3//width+34
subprocess.run(['xdotool','mousemove','--window',sys.argv[1],str(x),str(y),'sleep','.3','click','1'],check=True)
PY
    sleep .4
}
paste() { timeout 6 env -u DISPLAY wl-paste "$@"; }
xdotool key --delay 250 ctrl+1 ctrl+shift+p
sleep 1.5
focus_pane 222128
xdotool key --delay 250 ctrl+a ctrl+c
sleep .5
paste -n -t text/html | grep -Fq 'Hello <strong>café</strong>'
paste -n -t text/plain | grep -Fxq 'Hello café'
focus_pane 1e1d24
xdotool key --delay 250 ctrl+End ctrl+v
sleep .5
"$app" read | grep -Fq 'Hello **café**\nHello café'
xdotool key --delay 250 ctrl+z ctrl+a ctrl+c
sleep .5
paste --list-types > "$HOME/types"
if grep -Fxq text/html "$HOME/types"; then exit 1; fi
paste -n -t text/plain | cmp "$HOME/Before.md" -
focus_pane 1e1d24
xdotool key --delay 250 ctrl+Home ctrl+shift+d ctrl+1
sleep .5
echo 'Wayland detached Preview, rich clipboard and plain copy reset passed.'
# Supply external formats without giving either client an X11 connection.
convert -size 260x180 xc:tomato "$HOME/image.png"
timeout 8 env -u DISPLAY wl-copy --type image/png < "$HOME/image.png"
sleep .6
focus_pane 1e1d24
xdotool key --delay 250 ctrl+End ctrl+v
sleep .7
"$app" read | grep -Fq '![Pasted image](pasted-'
cmp "$HOME/image.png" "$HOME"/pasted-*.png
printf sentinel | timeout 8 env -u DISPLAY wl-copy --type text/plain
sleep .6
focus_pane 1e1d24
xdotool key ctrl+3
sleep 1
focus_pane ff6347
xdotool key ctrl+c
sleep .6
paste -n -t image/png > "$HOME/copied.png"
test "$(identify -format '%wx%h' "$HOME/copied.png")" = 260x180
xdotool key --delay 250 Escape ctrl+1 ctrl+z
printf '<p>A <b>Wayland</b> paste</p>' | timeout 8 env -u DISPLAY wl-copy --type text/html
sleep .6
focus_pane 1e1d24
xdotool key --delay 250 ctrl+End ctrl+v
sleep .7
"$app" read | grep -Fq 'A **Wayland** paste'
xdotool key ctrl+z
sleep .4
echo 'Wayland clipboard PNG and HTML imports passed.'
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
timeout 12 env -u DISPLAY "$app" open "$HOME/Before.md"
"$app" read | grep -q 'Before.md'
echo 'Second Wayland launch opened the document in the original process.'
SESSION
