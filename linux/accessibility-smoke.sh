#!/bin/sh
# A real AT-SPI session scoped to a disposable desktop and document.
set -eu
tmp=$(mktemp -d)
# D-Bus helpers may finish a cache write as the private session shuts down.
cleanup() {
    rm -rf "$tmp" 2>/dev/null || { sleep .5; rm -rf "$tmp"; }
}
trap cleanup EXIT
export HOME="$tmp" XDG_RUNTIME_DIR="$tmp" XDG_CONFIG_HOME="$tmp/config"
unset DISPLAY WAYLAND_DISPLAY DBUS_SESSION_BUS_ADDRESS AT_SPI_BUS_ADDRESS NO_AT_BRIDGE
printf '# Café 🩸\n\nSecond line\n' > "$tmp/Screen reader.md"
dbus-run-session -- xvfb-run -a -s '-screen 0 1320x880x24 -nolisten tcp' sh -eu <<'SESSION'
gdbus call --session --dest org.a11y.Bus --object-path /org/a11y/bus --method org.freedesktop.DBus.Properties.Set org.a11y.Status IsEnabled '<true>'
.build/linux/fullbleed open "$HOME/Screen reader.md" &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
id=$(timeout 20 xdotool search --sync --onlyvisible --name 'Screen reader' | head -1)
xdotool windowfocus --sync "$id"
sleep 1
/usr/bin/python3 - <<'PY'
import pyatspi as at
from gi.repository import GLib
events=[]
at.Registry.registerEventListener(lambda event: events.append(event.type), 'object:text-caret-moved','object:text-changed','object:text-selection-changed')
import time
import pathlib
import subprocess

def wait(predicate):
    for _ in range(80):
        while GLib.MainContext.default().iteration(False): pass
        if predicate():
            return
        time.sleep(.12)
    raise AssertionError('Timed out waiting for an accessibility event')

desktop=at.Registry.getDesktop(0)
wait(lambda: any(app.name=='FullBleed' for app in desktop))
app=next(app for app in desktop if app.name=='FullBleed')
document=app[0][0]
print(document.name,document.get_interfaces(),flush=True)
text=document.queryText()
body=(pathlib.Path.home()/'Screen reader.md').read_text()
assert text.getText(0,-1)==body
assert text.characterCount==len(body)
assert text.getTextAtOffset(3,at.TEXT_BOUNDARY_LINE_START)[0]=='# Café 🩸\n'
assert text.setCaretOffset(8)
wait(lambda: text.caretOffset==8)
assert text.addSelection(2,8)
wait(lambda: text.getNSelections()==1)
assert text.getText(*text.getSelection(0))=='Café 🩸'
subprocess.run(['xdotool','type','--delay','50','FullBleed'],check=True)
wait(lambda: text.getText(0,-1)=='# FullBleed\n\nSecond line\n')
def invoke(label):
    actions=document.queryAction()
    i=next(i for i in range(actions.nActions) if actions.getName(i)==label)
    assert actions.doAction(i)
invoke('Visual')
wait(lambda: 'Visual' in document.name)
required={'object:text-caret-moved','object:text-selection-changed','object:text-changed:insert','object:text-changed:delete'}
wait(lambda: required.issubset(events))
invoke('Settings')
w=subprocess.check_output(['timeout','10','xdotool','search','--sync','--onlyvisible','--name','FullBleed Settings']).decode().split()[0]
subprocess.run(['xdotool','windowfocus','--sync',w],check=True)
wait(lambda: document.name=='General settings')
invoke('Show Editor')
wait(lambda: document.name=='Editor settings')
label='Show line numbers in Source'
wait(lambda: label+' on' in text.getText(0,-1))
invoke('Toggle '+label)
wait(lambda: label+' off' in text.getText(0,-1))
invoke('Close settings')
wait(lambda: 'Visual' in document.name)
assert (pathlib.Path.home()/'Screen reader.md').read_text()==body
subprocess.run(['gdbus','call','--session','--dest','org.a11y.Bus','--object-path','/org/a11y/bus',
                '--method','org.freedesktop.DBus.Properties.Set','org.a11y.Status','IsEnabled','<false>'],check=True)
wait(lambda: text.characterCount==0 and document.queryAction().nActions==0)
print('AT-SPI discovery, Unicode caret, selection, edit events, setting changes and deactivation passed.')
PY
SESSION
