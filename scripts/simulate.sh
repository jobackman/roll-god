#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd -P)
sim=${WOW_SIM_BIN:-${XDG_DATA_HOME:-$HOME/.local/share}/wow-ui-sim/forever-v0.1.42/wow-sim}
if [[ ! -x "$sim" ]]; then
    echo "Install wow-ui-sim Forever or set WOW_SIM_BIN (see DEVELOPMENT.md)." >&2
    exit 1
fi

session=$(mktemp -d)
trap 'rm -rf "$session"' EXIT
mkdir -p "$session/AddOns" "$session/WTF"
ln -s "$root" "$session/AddOns/RollGod"

"$sim" --addons-path "$session/AddOns" --session-wtf-path "$session/WTF" \
    --no-saved-vars --allow-ui-version-mismatch "$@"
