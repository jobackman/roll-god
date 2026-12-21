#!/usr/bin/env bash
# Optional integration test. Never edit the user's addon or load real SavedVariables.
set -euo pipefail
cd "$(dirname "$0")/.."
rev=9f3aa64a8bccebb4329b394cf6dbbae01ccd1eca
session=$(mktemp -d)
trap 'rm -rf "$session"' EXIT
addons="$session/AddOns"
gl="$addons/Gargul"
mkdir -p "$gl" "$addons/RollGodIntegration/tests"

if [[ ${1:-} == --fetch ]]; then
    curl -fsSL --max-time 90 "https://api.github.com/repos/papa-smurf/Gargul/tarball/$rev" |
        tar -xz --strip-components=1 -C "$gl"
elif [[ -f "${1:-}/Gargul.toc" ]]; then
    cp -R "$1/." "$gl/"
else
    echo "Usage: $0 /path/to/Gargul | --fetch" >&2
    exit 1
fi

# Forever sim v0.1.42: work around its multiline call parser, missing
# IsMasterLooter and non-5.1 gsub replacement escaping. No RollOff edits.
python3 - "$gl" <<'PY'
import pathlib, sys
root = pathlib.Path(sys.argv[1])
for name, old, new in [
    ("Classes/Base64.lua", "extract = load[[", "extract = load([["),
    ("Classes/Base64.lua", "end]]()", "end]])()"),
    ("Classes/User.lua", "IsMasterLooter() == true", "(IsMasterLooter and IsMasterLooter()) == true"),
    ("Utils/Strings.lua", '"%(%%d-%)"', '"(%%d-)"'),
]:
    path = root / name
    if path.resolve().is_relative_to(root.resolve()) and path.is_file():
        source = path.read_text()
        if old in source:
            path.write_text(source.replace(old, new))
PY

printf '## Interface: 16001\n## Title: Roll God Integration\n' > "$addons/RollGodIntegration/RollGodIntegration.toc"
cp scripts/gargul.lua "$addons/RollGodIntegration/tests/"
./scripts/simulate.sh --addons-path "$addons" run-tests RollGodIntegration
