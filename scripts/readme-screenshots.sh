#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd -P)
out="$root/screenshots"
mkdir -p "$out"

render() {
    local name=$1 tab=$2 extra=${3:-}
    if [[ -n ${ONLY:-} && $name != "$ONLY"* ]]; then return; fi
    "$root/scripts/simulate.sh" --exec-lua="
        $(<"$root/scripts/demo-items.lua")
        SlashCmdList.ROLLGOD('demo full')
        $(<"$root/scripts/screenshot-frame.lua")
        local f = RollGodFrame
        f.tabs[$tab]:OnMouseUp('LeftButton', true)
        $extra
    " screenshot --png --width 1152 --height 768 --ui-scale 1 \
        --filter RollGodFrame --crop 778x606+180+90 -o "$out/$name.png"
}

render overview 1
render guild 2
render scoring 2 'f.guild.standings.how:Click()'
render epic-loot 2 'f.guild.epicTab:Click()'
render hall-awards 3 'f.hall.awardsTab:Click()'
render hall-records 3 'f.hall.recordsTab:Click()'
render hall-records-personal 3 'f.hall.recordsTab:Click(); f.hall.records.personal:Click()'
render hall-rivalries 3 'f.hall.rivalriesTab:Click()'
render hall-champions 3 'f.hall.championsTab:Click()'
render my-luck 4
render competition 4 'f.luck.oddsTab:Click()'
render loot 4 'f.luck.lootTab:Click()'
render roll-history 5 'f.historyPeriod:GetTabButton(1):Click()'
