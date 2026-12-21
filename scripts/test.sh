#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
lua5.1 spec/storage.lua
lua5.1 spec/stats.lua
lua5.1 spec/contests.lua
lua5.1 spec/roll-off.lua
lua5.1 spec/runs.lua
lua5.1 spec/sync.lua
exec ./scripts/simulate.sh run-tests RollGod
