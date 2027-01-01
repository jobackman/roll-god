#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
lua5.1 spec/storage.lua
lua5.1 spec/fame.lua
lua5.1 spec/stats.lua
lua5.1 spec/weekly-score.lua
lua5.1 scripts/simulate-scores.lua 20 42 > /dev/null
lua5.1 spec/luck.lua
lua5.1 spec/award-rules.lua
lua5.1 spec/contests.lua
lua5.1 spec/roll-off.lua
lua5.1 spec/history-roll-offs.lua
lua5.1 spec/raid-chat.lua
lua5.1 spec/runs.lua
lua5.1 spec/sync.lua
lua5.1 spec/snapshots.lua
lua5.1 spec/epic-loot.lua
exec ./scripts/simulate.sh run-tests RollGod
