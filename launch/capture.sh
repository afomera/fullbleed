#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
case "${1:-}" in
  dark) theme=Dark; folder=demo ;;
  light) theme=Light; folder=demo-light ;;
  *) echo "Usage: sh launch/capture.sh light|dark" >&2; exit 2 ;;
esac
export FULLBLEED_SITE_THEME="$theme" FULLBLEED_FILM=1 FULLBLEED_CAPTURE_DIR=".build/launch/$folder"
mkdir -p "$FULLBLEED_CAPTURE_DIR"
python3 tests/smoke.py
FULLBLEED_FILM_CODE=1 python3 tests/smoke.py
FULLBLEED_FILM_ACTIONS=1 python3 tests/smoke.py
FULLBLEED_FILM_AGENTS=1 python3 tests/smoke.py
