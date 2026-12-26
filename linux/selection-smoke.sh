#!/bin/sh
# Exercise the actual preview, host clipboard and editor on a private display.
set -eu
unset WAYLAND_DISPLAY DISPLAY FULLBLEED_SOCKET
tmp=$(mktemp -d)
trap 'rm -rf "$tmp" 2>/dev/null || { sleep .5; rm -rf "$tmp"; }' EXIT
export HOME="$tmp" XDG_RUNTIME_DIR="$tmp" XDG_CONFIG_HOME="$tmp/config"
export FULLBLEED_SOCKET="$tmp/agent.sock"
mkdir -p "$XDG_CONFIG_HOME/fullbleed"
echo '{"agent":"read","theme":"Light","remote_images":false}' > "$XDG_CONFIG_HOME/fullbleed/settings.json"
cat > "$tmp/Selection.md" <<'DOC'
Hello **there** [café](Other%20note.md)

Another `paragraph` with ==highlighting==.

| A | B |
| --- | --- |
| 1 | 2 |

```rb
puts 42
```
DOC
echo '# Other' > "$tmp/Other note.md"
xvfb-run -a -s '-screen 0 1320x880x24 -nolisten tcp' sh -eu <<'SESSION'
app=.build/linux/fullbleed
"$app" "$HOME/Selection.md" > "$HOME/log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; cat "$HOME/log"' EXIT
id=$(timeout 20 xdotool search --sync --onlyvisible --name 'Selection.md' | head -1)
test -n "$id"
xdotool windowfocus --sync "$id"
timeout 15 sh -c 'until [ -S "$FULLBLEED_SOCKET" ]; do sleep .1; done'
"$app" read | grep -Fq 'Selection.md'
# Inspect the CLIPBOARD selection from a second X client. A round trip in
# the editor alone only exercises the owner's in-memory plain text buffer.
paste() { timeout 5 xclip -selection clipboard -o -target "$1"; }
check_prose() {
    paste TARGETS > "$HOME/types"
    grep -Fxq text/html "$HOME/types"
    paste text/html > "$HOME/html"
    grep -Fq '<strong>there</strong> café' "$HOME/html"
    grep -Fq '<code>paragraph</code>' "$HOME/html"
    if grep -Eq '<table>|Other%20note' "$HOME/html"; then exit 1; fi
    paste UTF8_STRING | grep -Fq 'Hello there café'
}
xdotool key ctrl+3
sleep .9
xdotool mousemove --window "$id" 25 90 sleep .25 mousedown 1
sleep .3
xdotool mousemove --window "$id" 500 133
sleep .2
xdotool mouseup 1
sleep .25
import -window "$id" .build/linux/preview-selection.png
xdotool key ctrl+c
sleep .4
check_prose
xdotool key --delay 200 ctrl+1 ctrl+End ctrl+v
sleep .4
"$app" read > "$HOME/result"
grep -Fq 'Hello there café\n\nAnother paragraph with highlighting.' "$HOME/result"
xdotool key --delay 200 ctrl+z ctrl+3
sleep .5
# Starting a drag directly on the link must not open it.
xdotool mousemove --window "$id" 111 90 mousedown 1 sleep .25 mousemove --window "$id" 500 133 sleep .25 mouseup 1
sleep .4
xdotool key --delay 200 ctrl+c ctrl+1 ctrl+End ctrl+v
sleep .4
"$app" read > "$HOME/result"
grep -Fq 'café\n\nAnother paragraph with highlighting.' "$HOME/result"
xdotool key --delay 200 ctrl+z ctrl+3 ctrl+a ctrl+c
sleep .4
paste text/html > "$HOME/html"
grep -Fq '<table><tr>' "$HOME/html"
grep -Fq '<pre><code>puts 42</code></pre>' "$HOME/html"
xdotool key --delay 200 ctrl+1 ctrl+End ctrl+v
sleep .4
"$app" read > "$HOME/result"
grep -Fq 'A\tB\n1\t2\n\nputs 42' "$HOME/result"
grep -Fq 'Hello there café\n\nAnother paragraph with highlighting.' "$HOME/result"

# The detached window uses another display connection. Copy there and paste
# back into the original window without relying on a clipboard manager.
xdotool key --delay 200 ctrl+z ctrl+shift+p
pane=$(timeout 10 xdotool search --sync --onlyvisible --name '^Preview' | head -1)
test -n "$pane"
xdotool windowfocus --sync "$pane"
sleep .6
xdotool mousemove --window "$pane" 500 78 sleep .25 mousedown 1
sleep .3
xdotool mousemove --window "$pane" 25 40
sleep .2
xdotool mouseup 1
sleep .25
xdotool key ctrl+c
sleep .4
check_prose
xdotool windowfocus --sync "$id"
sleep .25
xdotool key --delay 200 ctrl+End ctrl+v
sleep .4
"$app" read > "$HOME/result"
grep -Fq 'Hello there café\n\nAnother paragraph with highlighting.' "$HOME/result"
if grep -Fq 'A\tB\n1\t2' "$HOME/result"; then exit 1; fi
xdotool key --delay 250 ctrl+z ctrl+a ctrl+c
sleep .4
paste TARGETS > "$HOME/types"
if grep -Fxq text/html "$HOME/types"; then exit 1; fi
paste UTF8_STRING | cmp "$HOME/Selection.md" -
# Visual Cut offers formatted text to other applications and the exact
# Markdown for lossless paste. Undo must restore the original selection text.
xdotool key --delay 250 ctrl+Home ctrl+shift+d ctrl+4 ctrl+a ctrl+x
sleep .5
paste UTF8_STRING | cmp "$HOME/Selection.md" -
paste text/html > "$HOME/html"
grep -Fq '<strong>there</strong>' "$HOME/html"
grep -Fq '<table><tr>' "$HOME/html"
"$app" read | grep -Fq '"text":""'
xdotool key --delay 250 ctrl+z ctrl+Home ctrl+3
xdotool windowfocus --sync "$id"
sleep .7
xdotool mousemove --window "$id" 120 90 sleep .2 click 1
timeout 8 sh -c 'until xdotool getwindowname "$1" | grep -Fq "Other note.md"; do sleep .2; done' sh "$id"
echo 'Preview selection, clipboard and link activation passed'
SESSION
