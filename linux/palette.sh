#!/bin/sh
set -eu
printf 'namespace fullbleed\n'
for name in Dark Light; do
    fn=linux_theme
    if [ "$name" = Light ]; then fn=linux_light_theme; fi
    printf 'priv fn %s() -> str {"' "$fn"
    tr -d '\n' < "themes/$name.json" | sed 's/\\/\\\\/g; s/"/\\"/g'
    printf '"}\n'
done
