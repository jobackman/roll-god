local addon = {}
for _, file in ipairs({"Storage.lua", "Stats.lua", "WeeklyScore.lua"}) do
    assert(loadfile(file))("RollGod", addon)
end
local now = 21004*86400 + 100
local reset = addon.historySince("week", now)
local record = {history={}}
local blue = "|cff0070dd|Hitem:30000|h[Blue]|h|r"
local epic = "|cnIQ4:|Hitem:30001|h[Epic]|h|r"
local green = "|cnIQ2:|Hitem:30002|h[Green]|h|r"
local function roll(t, item, outcome, options)
    local o = options or {}
    addon.appendRoll(record, {at=reset+t, kind=o.kind or "Need", item=item, value=o.value or 50,
        outcome=outcome, handle=t, players=o.tier and {{"Me", o.tier, 50, 3}}, instance="Localized instance name", instanceType=o.raid and "raid" or "party",
        instanceID=o.map or 329, rollOff=o.rollOff})
end
roll(-1, epic, "win", {raid=true})
roll(1, blue, "loss")
roll(2, green, "win")
roll(3, blue, "win", {kind="Greed"})
roll(4, blue, "solo")
roll(5, blue, nil)
roll(6, blue, "loss", {map=36})
roll(8, blue, "loss")
roll(7, epic, "loss", {raid=true}) -- Sort by roll time, not insertion order.
roll(9, epic, "win", {raid=true, value=95})
roll(10, nil, nil, {kind="Manual", raid=true, rollOff={item=epic, crown=1, contestedWin=true}}) -- old/unknown bracket
roll(11, nil, nil, {kind="Manual", raid=true, rollOff={item=epic, crown=2, scorePool="SR"}})
roll(12, epic, "win")
roll(13, blue, "win")
roll(101, epic, "win", {raid=true})
local s = addon.weeklyScoreComponents(record, now)
assert(s.raid == 1 and s.dungeon == 1 and s.blue == 1)
assert(s.drought == 3 and s.count == 7 and s.sum == 395)
assert(s.msCount == 0 and s.msSum == 0 and s.srCount == 1 and s.srSum == 50)
local score = addon.weeklyScore(s)
assert(score.loot == 17 and score.dice == 13 and s.favor == 8 and s.curse == 1 and score.losses == 4 and score.total == 170 and score.crown)
assert(not score.peasant)
local dry = {raid=0, dungeon=0, blue=0, drought=5, count=5, sum=310}
assert(s.winRun == 2 and s.bestWin == 2 and s.lossRun == 0)
addon.weeklyStreaks(dry, {{},{},{},{},{}})
local cold = addon.weeklyScore(dry)
assert(cold.peasant and cold.total == -17)
local idle = addon.weeklyScore({raid=0, dungeon=0, blue=0, favor=0, curse=0, count=1, sum=1})
assert(not idle.ranked and not idle.peasant and idle.total == -20)
local function streak(n, sum)
    local report, contests = {raid=0, dungeon=0, blue=0, count=n, sum=sum}, {}
    for i = 1, n do contests[i] = {} end
    addon.weeklyStreaks(report, contests)
    return addon.weeklyScore(report)
end
assert(streak(2, 101).total == -10 and not streak(2, 101).ranked)
assert(not streak(4, 4).ranked and not streak(4, 4).peasant)
local unlucky = addon.weeklyScore({raid=0, dungeon=0, blue=1, favor=0, curse=0, count=5, sum=150})
assert(unlucky.ranked and unlucky.peasant)
assert(not addon.weeklyScore({raid=0, dungeon=0, blue=1, favor=0, curse=0, count=4, sum=100}).ranked)
assert(streak(8, 404).total == -91 and streak(10, 505).total == -164)
assert(streak(10, 340).dice == -50 and streak(10, 670).dice == 50)
assert(streak(10, 10).total == -314 and streak(10, 1000).total == -14)
assert(not streak(5, 500).crown and not streak(5, 500).peasant)
assert(streak(11, 555).cost == 204)
local run = {}
local w = {win="raid"}
addon.weeklyStreaks(run, {w,w,w,w,w,w,{},w})
assert(run.bestWin == 6 and run.winRun == 1 and run.favor == 388 and run.curse == 0)
local rows, reports, low, high = addon.weeklyScoreRows({{scorePreview=s}, {scorePreview=dry}, {scorePreview=dry}, {}})
assert(reports == 3 and low == -17 and high == 170)
assert(rows[1].crown and rows[2].peasant and rows[3].peasant and not rows[4].score)

local packet = addon.encodeWeeklyScore(record, now, 10)
local peer = {lockout=true, day=math.floor(now/86400), revision=10, week={6,345,0,0,4,200}}
assert(addon.acceptWeeklyScore(peer, packet, now))
assert(not addon.acceptWeeklyScore(peer, packet, now))
assert(addon.peerWeeklyScore(peer, now).sum == 395)
assert(not addon.peerWeeklyScore(peer, now+7*86400))
assert(not addon.acceptWeeklyScore(peer, packet:gsub(":10:", ":11:", 1), now))
assert(not addon.acceptWeeklyScore(peer, packet:gsub(":395:", ":545:"), now)) -- impossible remaining dice
assert(not addon.acceptWeeklyScore(peer, packet:gsub(":395:3:", ":395:5:"), now)) -- more drought losses than available
assert(not addon.acceptWeeklyScore(peer, packet:gsub(":1:50:", ":1:1:"), now)) -- impossible Need share
assert(not addon.acceptWeeklyScore(peer, packet:gsub(":8:1$", ":999:1"), now))
local p2 = packet:gsub("^P4:", "P2:"):gsub(":0:0:2:2:0:8:1$", "")
assert(not addon.acceptWeeklyScore(peer, p2, now) and peer.scorePreview.favor)
peer.scorePreview = nil -- a legacy reporter
assert(addon.acceptWeeklyScore(peer, p2, now))
local old = addon.weeklyScoreRows({{scorePreview=peer.scorePreview}})
assert(not old[1].score and old[1].components.srCount == 1)
local p1 = p2:gsub("^P2:", "P1:"):gsub(":0:0:1:50$", "")
assert(addon.acceptWeeklyScore(peer, p1, now) and not addon.peerWeeklyScore(peer, now).srCount)
assert(not addon.acceptWeeklyScore(peer, packet .. ":0", now))
assert(not addon.acceptWeeklyScore(peer, packet, now+86400))
assert(addon.weeklyScoreComponents(nil, now).count == 0)

record = {history={}}
roll(1, epic, "solo", {raid=true, tier=0})
roll(2, epic, "solo", {tier=0})
roll(3, blue, "solo", {tier=0})
roll(4, epic, "solo", {tier=1})
roll(5, epic, "solo", {kind="Greed"})
roll(6, epic, "solo") -- unknown tier
roll(7, epic, "solo", {map=36, tier=0})
roll(8, epic, "win", {tier=1})
local solo = addon.weeklyScoreComponents(record, now)
local preview = addon.weeklyScore(solo)
assert(solo.soloRaid == 1 and solo.soloDungeon == 1 and solo.count == 0)
assert(preview.total == 35 and not preview.ranked and not preview.crown)
roll(9, blue, "loss")
roll(10, nil, nil, {kind="Manual", raid=true, rollOff={item=epic, crown=1, soloPool="SR"}})
roll(11, blue, "loss")
local withSolo = addon.weeklyScoreComponents(record, now)
assert(withSolo.count == 2 and withSolo.drought == 2 and withSolo.srCount == 0)
assert(addon.weeklyScore(withSolo).bonus == 55)
local p4 = addon.encodeWeeklyScore(record, now, 10)
assert(addon.acceptWeeklyScore(peer, p4, now) and addon.weeklyScore(peer.scorePreview).bonus == 55)
peer.scorePreview = nil
local p3 = p4:gsub("^P4:", "P3:"):gsub(":0:0:2:0:0$", "")
assert(p3:match("^P3:") and addon.acceptWeeklyScore(peer, p3, now))
assert(peer.scorePreview.soloRaid == 2)
assert(not addon.acceptWeeklyScore(peer, p3:gsub(":2:1$", ":20:1"), now))
print("weekly score weights, eligibility, ordered droughts, ties, reset and packet validation passed")
