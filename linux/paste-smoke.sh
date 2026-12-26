#!/bin/sh
# Transfer real selections from another process, including X11 INCR chunks.
set -eu
unset WAYLAND_DISPLAY DISPLAY FULLBLEED_SOCKET
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" XDG_RUNTIME_DIR="$tmp" XDG_CONFIG_HOME="$tmp/config"
export FULLBLEED_SOCKET="$tmp/agent.sock"
mkdir -p "$XDG_CONFIG_HOME/fullbleed"
echo '{"agent":"read","theme":"Light","remote_images":false}' > "$XDG_CONFIG_HOME/fullbleed/settings.json"
echo 'Original' > "$tmp/Paste.md"
convert -size 650x480 xc: +noise Random -depth 8 "$tmp/photo.png"
xvfb-run -a -s '-screen 0 1320x880x24 -nolisten tcp' sh -eu <<'SESSION'
app=.build/linux/fullbleed
"$app" "$HOME/Paste.md" > "$HOME/log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; cat "$HOME/log"' EXIT
id=$(timeout 20 xdotool search --sync --onlyvisible --name 'Paste.md' | head -1)
test -n "$id"
xdotool windowfocus --sync "$id"
timeout 15 sh -c 'until [ -S "$FULLBLEED_SOCKET" ]; do sleep .1; done'
check() { "$app" read > "$HOME/read"; grep -Fq "$1" "$HOME/read" || { cat "$HOME/read"; exit 1; }; }
copy() { xclip -selection clipboard -i -target "$1" 2>>"$HOME/xclip.log"; sleep .25; }
keys() { xdotool key --delay 200 "$@"; sleep .55; }
keys ctrl+1 ctrl+a
copy image/png < "$HOME/photo.png"
keys ctrl+v
check '![Pasted image](pasted-'
set -- "$HOME"/pasted-*.png
test "$#" -eq 1
cmp "$HOME/photo.png" "$1"
check "$(basename "$1")"
keys ctrl+z
check Original
keys ctrl+y
check "$(basename "$1")"
keys ctrl+3
printf sentinel | copy UTF8_STRING
sleep .6
xdotool mousemove --window "$id" 275 220 click 1
sleep .5
keys ctrl+c
timeout 5 xclip -selection clipboard -o -target image/png > "$HOME/copied.png"
test "$(identify -format '%wx%h' "$HOME/copied.png")" = 650x480
timeout 5 xclip -selection clipboard -o -target TARGETS > "$HOME/types"
if grep -Eq 'text/|UTF8_STRING' "$HOME/types"; then exit 1; fi
keys Escape ctrl+1 ctrl+z ctrl+4
copy image/png < "$HOME/photo.png"
keys ctrl+End ctrl+v
check '![Pasted image](pasted-'
set -- "$HOME"/pasted-*.png
test "$#" -eq 2
keys ctrl+z ctrl+1 ctrl+a
printf 'not a png' | copy image/png
keys ctrl+v
check Original
set -- "$HOME"/pasted-*.png
test "$#" -eq 2
echo 'X11 clipboard images, replacement, repeated paste, undo/redo and invalid data passed.'
printf '<p>Hello <strong>café</strong>!</p><script>oops</script>' | copy text/html
keys ctrl+v
check 'Hello **café**!'
if grep -Fq 'oops' "$HOME/read"; then exit 1; fi
keys ctrl+z ctrl+4 ctrl+End
printf '<h2>Visual</h2><p><i>text</i></p>' | copy text/html
keys ctrl+v
check '## Visual\n\n*text*'
keys ctrl+1 ctrl+a
printf 'Plain text' | copy UTF8_STRING
keys ctrl+shift+v
check 'Plain text'
# Serve HTML and plain text at once, as a browser or office app would.
GDK_BACKEND=x11 /usr/bin/python3 - <<'PYGTK' &
import gi
gi.require_version('Gdk','4.0')
gi.require_version('Gtk','4.0')
from gi.repository import Gdk, GLib, Gtk
Gtk.init()
display = Gdk.Display.get_default()
clipboard = display.get_clipboard()
clipboard.set_content(Gdk.ContentProvider.new_union([
    Gdk.ContentProvider.new_for_bytes('text/html', GLib.Bytes.new(b'<strong>formatted</strong>')),
    Gdk.ContentProvider.new_for_bytes('text/plain;charset=utf-8', GLib.Bytes.new(b'literal')),
]))
GLib.timeout_add_seconds(15, lambda: loop.quit())
loop=GLib.MainLoop()
loop.run()
PYGTK
owner=$!
sleep .8
keys ctrl+a ctrl+v
check '**formatted**'
keys ctrl+a ctrl+shift+v
check literal
keys ctrl+a grave grave grave Return ctrl+v
check '```\nliteral'
kill "$owner"
echo 'X11 image copy, HTML paste and plain-text shortcut passed.'
SESSION
