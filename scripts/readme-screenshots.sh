#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd -P)
out="$root/screenshots"
mkdir -p "$out"

render() {
    local name=$1 tab=$2 extra=${3:-}
    "$root/scripts/simulate.sh" --exec-lua="
        SlashCmdList.ROLLGOD('demo full')
        local f = RollGodFrame
        f.tabs[$tab]:OnMouseUp('LeftButton', true)
        $extra
    " screenshot --png --width 1152 --height 768 --ui-scale 1 \
        --filter RollGodFrame --crop 778x606+180+90 -o "$out/$name.png"
}

render overview 1
render guild 2
render guild-awards 2 'f.guild.awardsTab:Click()'
render my-luck 3
render competition 3 'f.luck.competitionTab:Click()'
render loot 3 'f.luck.lootTab:Click()'
render adventures 4 'f.adventures.lootTab:Click()'
render roll-history 5 'f.historyPeriod:GetTabButton(1):Click()'
