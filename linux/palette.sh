#!/bin/sh
set -eu
printf 'namespace fullbleed\n'
embed() {
    printf 'priv fn %s() -> str {"' "$1"
    tr -d '\n' | sed 's/\\/\\\\/g; s/"/\\"/g'
    printf '"}\n'
}
embed linux_theme < themes/Dark.json
embed linux_light_theme < themes/Light.json
if [ -f site/themes/families.json ]; then
    embed linux_families < site/themes/families.json
else
    printf '{}' | embed linux_families
fi
# Minimal source checkouts can still build with just the two default themes.
if [ -f site/themes/palettes.json ]; then
    embed linux_stock < site/themes/palettes.json
    embed linux_contrast < site/themes/contrast.json
else
    printf '{}' | embed linux_stock
    printf '[]' | embed linux_contrast
fi
