#!/bin/sh
# Optional live reconversion test. Requires ibus, gir1.2-ibus-1.0, python3-gi.
# Everything, including engine registration, stays on a disposable bus/display.
set -eu
unset DISPLAY WAYLAND_DISPLAY IBUS_ADDRESS IBUS_USE_PORTAL DBUS_SESSION_BUS_ADDRESS
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" XDG_RUNTIME_DIR="$tmp" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
export GTK_IM_MODULE=ibus XMODIFIERS=@im=ibus FULLBLEED_SOCKET="$tmp/editor.sock" LANG=C.UTF-8
mkdir -p "$XDG_CONFIG_HOME/fullbleed"
printf '%s\n' '{"agent":"read","initial":"write","remote_images":false}' > "$XDG_CONFIG_HOME/fullbleed/settings.json"
printf 'a🌿に' > "$tmp/context.md"
dbus-run-session -- xvfb-run -a -s '-screen 0 1320x880x24 -nolisten tcp' sh -eu <<'SESSION'
ibus-daemon -d --panel=disable --config=disable --emoji-extension=disable
cleanup() {
    if [ -n "${pid:-}" ]; then kill "$pid" 2>/dev/null || true; fi
    if [ -n "${engine:-}" ]; then kill "$engine" 2>/dev/null || true; fi
    ibus exit || true
    cat "$HOME/editor.log" 2>/dev/null || true
}
trap cleanup EXIT
timeout 10 sh -c 'until ibus list-engine >/dev/null 2>&1; do sleep .2; done'
python3 - <<'ENGINE' &
import gi
import os
gi.require_version("IBus", "1.0")
from gi.repository import IBus, GLib

IBus.init()

class TestEngine(IBus.Engine):
    __gtype_name__ = "FullBleedContextTest"

    def do_enable(self):
        self.get_surrounding_text()

    def do_process_key_event(self, sym, code, state):
        if state & (1 << 30) or sym not in (ord("x"), ord("y")):
            return False
        # Only act on the expected three characters, eight bytes, no selection.
        text, cursor, anchor = self.get_surrounding_text()
        if (text.get_text(), cursor, anchor) != ("a🌿に", 3, 3):
            return False
        if sym == ord("x"):
            self.delete_surrounding_text(-2, 2)
        else:
            self.delete_surrounding_text(-1, 1)
            self.commit_text(IBus.Text.new_from_string("え"))
        return True

bus = IBus.Bus()
factory = IBus.Factory.new(bus.get_connection())
factory.add_engine("fb-test", TestEngine.__gtype__)
component = IBus.Component.new("org.freedesktop.IBus.FullBleedTest", "Test", "0.1", "MIT", "FullBleed", "", "", "")
component.add_engine(IBus.EngineDesc.new("fb-test", "Test", "Test", "ja", "MIT", "FullBleed", "", "us"))
if not bus.register_component(component):
    raise RuntimeError("Could not register test input method")
open(os.path.expanduser("~/ready"), "w").close()
GLib.MainLoop().run()
ENGINE
engine=$!
timeout 10 sh -c 'until test -f "$HOME/ready"; do sleep .2; done'
app=.build/linux/fullbleed
G_DEBUG=fatal-criticals "$app" open "$HOME/context.md" > "$HOME/editor.log" 2>&1 &
pid=$!
id=$(timeout 20 xdotool search --sync --onlyvisible --name FullBleed | head -1)
test -n "$id"
timeout 10 xdotool windowfocus --sync "$id"
check_text() {
    timeout 5 sh -c 'until "$1" read | grep -Fq "$2"; do sleep .2; done' sh "$app" "\"text\":\"$1\"" || { "$app" read; exit 1; }
}
check_text a🌿に
ibus engine fb-test || test "$(ibus engine)" = fb-test
for mode in 1 4; do
    xdotool key ctrl+"$mode"
    sleep .3
    for key in x y; do
        xdotool key End
        sleep .3
        xdotool key "$key"
        if [ "$key" = x ]; then check_text a; else check_text a🌿え; fi
        xdotool key ctrl+z
        check_text a🌿に
        "$app" read | grep -q '"dirty":false'
    done
done
echo 'X11 IBus Unicode context, deletion, replacement and single-step undo passed in Source and Visual.'
SESSION
