#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
lua5.1 spec/stats.lua
exec ./scripts/simulate.sh run-tests RollGod
