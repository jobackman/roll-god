local addon = {}
for _, file in ipairs({"src/data/Storage.lua", "src/data/Stats.lua", "src/guild/WeeklyScore.lua"}) do
    assert(loadfile(file))("RollGod", addon)
end
local cachedLevel = 60
C_Item = {GetItemInfo=function() return nil, nil, nil, cachedLevel end}
local now = 21004*86400 + 100
local reset = addon.historySince("week", now)
local record = {history={}}
local blue = "|cff0070dd|Hitem:30000|h[Blue]|h|r"
local epic = "|cnIQ4:|Hitem:30001|h[Epic]|h|r"
local green = "|cnIQ2:|Hitem:30002|h[Green]|h|r"
local function roll(t, item, outcome, options)
    local o = options or {}
    addon.appendRoll(record, {at=reset+t, kind=o.kind or "Need", item=item, value=o.value or 50,
        outcome=outcome, handle=t, players=o.tier and {{"Me", o.tier, 50, 3}}, instance="Localized instance name", instanceType=o.raid and "raid" or o.instanceType or "party",
        competitors=o.field, instanceID=o.map or 329, rollOff=o.rollOff})
end
roll(-1, epic, "win", {raid=true})
roll(1, blue, "loss")
roll(2, green, "win")
roll(3, blue, "win", {kind="Greed"})
roll(4, blue, "solo")
roll(5, blue, nil)
roll(6, blue, "loss", {instanceType="none"})
roll(8, blue, "loss")
roll(7, epic, "loss", {raid=true}) -- Sort by roll time, not insertion order.
roll(9, epic, "win", {raid=true, value=95})
roll(10, nil, nil, {kind="Manual", raid=true, rollOff={item=epic, crown=1, contestedWin=true}}) -- old/unknown bracket
roll(11, nil, nil, {kind="Manual", raid=true, rollOff={item=epic, crown=2, scorePool="SR"}})
roll(12, epic, "win", {map=36}) -- The Deadmines counts too.
roll(13, blue, "win")
roll(101, epic, "win", {raid=true})
local s = addon.weeklyScoreComponents(record, now)
assert(s.raid == 1 and s.dungeon == 1 and s.blue == 1)
assert(s.drought == 3 and s.count == 7 and s.sum == 395)
assert(s.msCount == 0 and s.msSum == 0 and s.srCount == 1 and s.srSum == 50)
local score = addon.weeklyScore(s)
assert(score.loot == 150 and score.dice == 13 and s.favor == 6 and s.curse == 1 and score.losses == 4 and score.total == 132 and score.crown)
assert(not score.peasant)
local dry = {raid=0, dungeon=0, blue=0, drought=5, count=5, sum=310}
assert(s.winRun == 2 and s.bestWin == 2 and s.lossRun == 0)
local loss = {base=3}
addon.weeklyStreaks(dry, {loss,loss,loss,loss,loss})
local cold = addon.weeklyScore(dry)
assert(cold.peasant and cold.total == -21)
local function streak(n, sum)
    local report, contests = {raid=0, dungeon=0, blue=0, count=n, sum=sum}, {}
    for i = 1, n do contests[i] = loss end
    addon.weeklyStreaks(report, contests)
    return addon.weeklyScore(report)
end
assert(streak(1, 1).total == -21 and not streak(1, 1).ranked)
assert(streak(2, 101).total == -12 and not streak(2, 101).ranked)
assert(not streak(4, 4).ranked and not streak(4, 4).peasant)
local unlucky = {raid=0, dungeon=0, blue=1, count=5, sum=150}
local w = {win="raid", base=8}
addon.weeklyStreaks(unlucky, {{win="blue",base=3},loss,loss,loss,loss})
assert(addon.weeklyScore(unlucky).peasant)
unlucky.count = 4
assert(not addon.weeklyScore(unlucky).ranked)
assert(streak(8, 404).total == -83 and streak(10, 505).total == -128)
assert(streak(10, 340).dice == -50 and streak(10, 670).dice == 50)
assert(streak(10, 10).total == -278 and streak(10, 1000).total == 22)
assert(not streak(5, 500).crown and not streak(5, 500).peasant)
assert(streak(11, 555).cost == 152)
local run = {}
addon.weeklyStreaks(run, {w,w,w,w,w,w,loss,w})
assert(run.bestWin == 6 and run.winRun == 1 and run.favor == 264 and run.curse == 0)
local rows, reports, low, high = addon.weeklyScoreRows({{scorePreview=s}, {scorePreview=dry}, {scorePreview=dry}, {}})
assert(reports == 3 and low == -21 and high == 132)
assert(rows[1].crown and rows[2].peasant and rows[3].peasant and not rows[4].score)

-- Preview isolates the current contribution; it doesn't charge for prior streak rolls.
local example, parts = addon.weeklyExample(80, 4, 5, true, 3, 95)
assert(example.total == 159 and parts.loot == 104 and parts.favor == 42 and example.dice == 13)
example, parts = addon.weeklyExample(80, 4, 40, false, 10, 1)
assert(example.total == -47 and parts.penalty == 8 and parts.curse == 24 and example.dice == -15)
assert(addon.weeklyExample(80, 4, 1, false, 10, 1).total == 20)
assert(addon.weeklyExample(80, 3, 1, true, 10, 100).total == 0)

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
assert(not addon.acceptWeeklyScore(peer, packet:gsub(":150:36:0$", ":9999:36:0"), now))
assert(not addon.acceptWeeklyScore(peer, packet:gsub(":6:1:150:", ":999:1:150:"), now))
local legacy = packet:gsub("^P5:", "P4:"):gsub(":150:36:0$", "")
assert(not addon.acceptWeeklyScore(peer, legacy, now))
peer.scorePreview = nil
assert(addon.acceptWeeklyScore(peer, legacy, now))
local old = addon.weeklyScoreRows({{scorePreview=peer.scorePreview}})
assert(not old[1].score and old[1].components.srCount == 1)
local p1 = legacy:gsub("^P4:", "P1:"):gsub(":0:0:1:50:0:0:2:2:0:6:1$", "")
assert(addon.acceptWeeklyScore(peer, p1, now) and not addon.peerWeeklyScore(peer, now).srCount)
assert(not addon.acceptWeeklyScore(peer, packet .. ":0", now))
assert(not addon.acceptWeeklyScore(peer, packet, now+86400))
assert(addon.weeklyScoreComponents(nil, now).count == 0)

record = {history={}}
roll(1, epic, "solo", {raid=true, tier=0})
roll(2, epic, "solo", {map=230, tier=0})
roll(3, blue, "solo", {tier=0})
roll(4, epic, "solo", {tier=1})
roll(5, epic, "solo", {kind="Greed"})
roll(6, epic, "solo") -- unknown tier
roll(7, epic, "solo", {instanceType="none", tier=0})
roll(8, epic, "win", {tier=1})
local solo = addon.weeklyScoreComponents(record, now)
local preview = addon.weeklyScore(solo)
assert(solo.soloRaid == 1 and solo.soloDungeon == 1 and solo.count == 0)
assert(preview.total == 30 and not preview.ranked and not preview.crown)
roll(9, blue, "loss")
roll(10, nil, nil, {kind="Manual", raid=true, rollOff={item=epic, crown=1, soloPool="SR"}})
roll(11, blue, "loss")
local withSolo = addon.weeklyScoreComponents(record, now)
assert(withSolo.count == 2 and withSolo.drought == 2 and withSolo.srCount == 0)
assert(addon.weeklyScore(withSolo).bonus == 45)
local p5 = addon.encodeWeeklyScore(record, now, 10)
assert(addon.acceptWeeklyScore(peer, p5, now) and addon.weeklyScore(peer.scorePreview).bonus == 45)

-- Actual bracket size, not the size of the whole raid or cross-tier field.
record = {history={}}
cachedLevel = 80
roll(1, epic, "win", {field=12})
roll(2, nil, nil, {kind="Manual", rollOff={item=epic, crown=1, scorePool="MS", scoreField=4, field=25}})
roll(3, epic, "loss", {field=40})
roll(4, nil, nil, {kind="Manual", rollOff={item=epic, crown=2, scorePool="SR", scoreField=3}})
local c = addon.weeklyScoreComponents(record, now)
assert(c.loot == 256 and c.favor == 19 and c.penalty == 23 and c.curse == 0)
assert(c.msCount == 1 and c.srCount == 1)
assert(addon.weeklyItemValue(80, 5) == 12 and addon.weeklyItemValue(35, 3) == 1.75)
assert(not addon.weeklyItemValue(80, 2))
local mixed = addon.encodeWeeklyScore(record, now, 11)
local other = {lockout=true, day=peer.day, revision=11, week={2,100,0,0,2,100}}
assert(addon.acceptWeeklyScore(other, mixed, now))
assert(addon.weeklyScore(other.scorePreview).total == addon.weeklyScore(c).total)
assert(not addon.acceptWeeklyScore(other, mixed:gsub(":256:23:0$", ":256:23:1"), now)) -- no solo loot
assert(not addon.acceptWeeklyScore(other, mixed:gsub(":19:0:256:", ":19:1:256:"), now)) -- two losses don't trigger Curse
cachedLevel = nil
roll(5, blue, "win", {map=36, field=2})
assert(addon.weeklyScoreComponents(record, now).count == 4) -- cached awards survive
assert(addon.weeklyItemLoaded(30000) and not addon.weeklyItemLoaded(30000))
cachedLevel = 35
assert(addon.weeklyScoreComponents(record, now).loot == 274)
print("Weekly item values, competition, streaks, eligibility, cache and packet validation passed")
