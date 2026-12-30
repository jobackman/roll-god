#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd -P)
mkdir -p "$root/screenshots"
lua=$(<"$root/scripts/preview.lua")
exec "$root/scripts/simulate.sh" --exec-lua="$lua
$(<"$root/scripts/screenshot-frame.lua")
${ROLLGOD_LUA:-}" screenshot --png --width 1152 --height 768 -o "$root/screenshots/preview.png" "$@"
