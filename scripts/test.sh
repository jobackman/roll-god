#!/usr/bin/env bash
set -euo pipefail
exec "$(dirname "$0")/simulate.sh" run-tests RollGod
