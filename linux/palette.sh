#!/bin/sh
set -eu
printf 'namespace fullbleed\npriv fn linux_theme() -> str {"'
tr -d '\n' < themes/Dark.json | sed 's/"/\\"/g'
printf '"}\n'
