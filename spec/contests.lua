local addon = {}
for _, file in ipairs({"src/data/Storage.lua", "src/data/Stats.lua", "src/guild/WeeklyScore.lua", "src/rolls/Contests.lua", "src/guild/AwardRules.lua", "src/guild/Competition.lua"}) do
    assert(loadfile(file))("RollGod", addon)
end
issecretvalue = function(v) return v == "protected" end
local now, db = 21004*86400+30, {}
addon.open(db, now)
local run = {id = 1, key = "guild", started = now, totals = {}}
db.runs = {run}
local examples = dofile("spec/stratholme.lua")
local outcomes = {}
for i, data in ipairs(examples) do
    local drop = {lootListKey = i, itemHyperlink = ("|cnIQ%d:|Hitem:%d|h[Item]|h|r"):format(data[2], data[1]), rollInfos = {}}
    for j = 3, #data do
        local me, state, value, winner = data[j]:match("^(%*?)(%d):([%d%-]+)(!?)$")
        local r = {isSelf = me == "*", state = tonumber(state), roll = tonumber(value), isWinner = winner == "!"}
        drop.rollInfos[#drop.rollInfos+1] = r
        if r.isWinner then drop.winner = r end
    end
    local roll = assert(addon.contest(drop))
    roll.at = now
    outcomes[roll.outcome] = (outcomes[roll.outcome] or 0)+1
    if data[1] == 2776 then assert(roll.tied and roll.winning == 85 and roll.value == 25) end
    local chat = {handle = i, item = roll.item, kind = roll.kind, value = roll.value, at = now}
    if i%2 == 0 and roll.value > 0 then assert(addon.record(db, "guild", chat) == "new") end
    assert(addon.record(db, "guild", roll))
    assert(not addon.record(db, "guild", roll))
    if roll.value > 0 then assert(not addon.record(db, "guild", chat)) end
    drop.currentLeader, drop.winner = drop.winner, nil
    assert(not addon.contest(drop))
    drop.winner = "protected"
    assert(not addon.contest(drop))
end
local r = db.records.guild
addon.open(db, now)
for _, row in ipairs(r.history) do
    local roll = addon.readRoll(r, row)
    assert(#roll.players == 5 and roll.players[1][4] >= 2)
end
assert(#r.history == 23 and r.revision == 18 and r.totals.Loot.count == 18)
assert(outcomes.win == 7 and outcomes.solo == 1 and outcomes.loss == 10 and outcomes.priority == 5)
assert(r.byItem[12735].win == 3 and r.byItem[12735].quality == 2)
assert(r.byItem[12808].longest == 2 and r.byItem[12843].priority == 1)
assert(run.totals.Loot.count == 12)
local recap = addon.runLoot(db, run, now)
assert(recap.Need.attempts == 1 and recap.Need.wins == 1 and #recap.won == 3)
assert(recap.won[1].outcome == "solo" and recap.won[1].row == r.history[23])
assert(not recap.close and not recap.narrow) -- Greed margins and solo wins aren't Need contests.
assert(recap.Greed.attempts == 15 and recap.Greed.losses == 9 and recap.Greed.blocked == 4)
addon.filter(db, 12843, false)
local included = addon.runLoot(db, run, now)
assert(included.narrow.gap == 26 and included.close.gap == 66 and #included.won == 5)
assert(included.Greed.blocked == 5 and run.totals.Loot.count == 12)
addon.filter(db, 12843, true)
local packet = addon.encode(db, "guild", now)
assert(addon.decode(packet, now).revision == 12)
local crown = addon.crownStats(r, now, "week")
assert(crown[1] == 0 and crown[2] == 0) -- solo Need, Greed and default-ignored loot
addon.filter(db, 12843, false)
crown = addon.crownStats(r, now, "week")
assert(crown[1] == 0 and crown[2] == 0) -- personal includes don't alter the crown
addon.filter(db, 12843, true)
local function check(n, at, scope)
    local s = addon.stats(db, "guild", scope, at)
    assert(s.Loot.count == n, tostring(s.Loot.count))
    assert(addon.stats(db, "guild", scope, at, true).Loot.count == 12)
    assert(addon.personalRun(db, run).Loot.count == n)
    return s.Loot
end
check(12, now, "week")
local c = addon.contestStats(db, r, "week", now)
assert(c.win == 2 and c.loss == 9 and c.count == 11 and c.solo == 1 and c.priority == 4)
assert(c.close.gap == 5 and c.narrow.gap == 9 and c.wide.gap == 20)
assert(c.tiesLost == 0 and c.tiesWon == 0 and c.most == 0)
local loot = addon.lootStats(db, r, "week", now)
local green, blue = loot.qualities[2], loot.qualities[3]
assert(green.count == 8 and green.contests == 8 and green.wins == 1)
assert(blue.count == 4 and blue.contests == 3 and blue.wins == 1)
assert(loot.most.count == 2 and not loot.chasing and not loot.finally) -- Essence was Greed
assert(not addon.lootStats(db, r, "today", now+86400).most)
local stories = {records = {}}
local function attempt(i, result, kind)
    addon.record(stories, "guild", {at = now+i, kind = kind or "Need", value = 40, handle = i,
        item = "|cnIQ4:|Hitem:873:" .. i .. "|h[Staff]|h|r", outcome = result,
        competitors = 2, winning = result == "loss" and 80 or 40, runner = 30})
    return addon.lootStats(stories, stories.records.guild, "today", now+10)
end
assert(not attempt(1, "loss").most)
assert(attempt(2, "loss").chasing.count == 2)
addon.filter(stories, 873, true)
local ignored = addon.lootStats(stories, stories.records.guild, "today", now+10)
assert(not ignored.chasing and not ignored.most)
addon.filter(stories, 873, false)
assert(not attempt(3, nil).chasing)
assert(not attempt(4, "win").finally)
attempt(5, "loss")
attempt(6, "loss")
assert(attempt(7, "loss", "Greed").most.count == 6)
local won = attempt(8, "win")
assert(won.finally.count == 3 and not won.chasing and won.most.count == 7)
assert(won.qualities[4].count == 8 and won.qualities[4].contests == 7)
addon.filter(stories, 873, true)
local hidden = addon.lootStats(stories, stories.records.guild, "all", now+10)
assert(not hidden.most and not hidden.finally and not next(hidden.qualities))
for _, scope in ipairs({"today", "all"}) do
    local excluded = addon.contestStats(stories, stories.records.guild, scope, now+10)
    assert(excluded.count == 0 and not excluded.close and not excluded.wide and not excluded.narrow)
end
stories = {records = {}}
attempt(1, "loss", "Greed")
assert(not attempt(2, "loss").chasing)
assert(attempt(3, "loss").chasing.count == 2)
local greedWin = attempt(4, "win", "Greed")
assert(not greedWin.chasing and not greedWin.finally)
assert(not attempt(5, "win").finally)
assert(addon.contestStats(db, r, "today", now + 86400).count == 0)
local ties = {records = {}}
for i, outcome in ipairs({"win", "loss", "loss"}) do
    addon.record(ties, "guild", {at = now, kind = "Need", value = 88, winning = 88, tied = true,
        handle = 500+i, outcome = outcome, item = "|cnIQ3:|Hitem:13368|h[Rare]|h|r", competitors = 2, runner = i == 1 and 88 or 0,
        players = {{i == 2 and "Z" or "A", 0, 88, i == 1 and 3 or 2}}})
end
local crownTie = addon.crownStats(ties.records.guild, now)
assert(crownTie.today[1] == 1 and crownTie.today[2] == 2)
local tied = addon.contestStats(ties, ties.records.guild, "today", now)
assert(tied.tiesWon == 1 and tied.tiesLost == 2 and tied.most == 1)
assert(table.concat(tied.rivals, ",") == "A,Z")
local greed = addon.contestStats(ties, ties.records.guild, "today", now, "Greed")
assert(greed.count == 3 and not greed.close and not greed.narrow and not greed.wide)
assert(greed.most == 0 and greed.tiesWon == 0 and greed.tiesLost == 0)
addon.filter(db, 12735, false)
check(15, now, "today")
addon.filter(db, 12808, true)
local before = check(13, now, "all")
assert(addon.encode(db, "guild", now) == packet)
local best = addon.stats(db, "guild", "all", now, true).Loot.bestHot
local late = now+31*86400
ties.records.guild.crownArchive = {99, 99} -- Legacy totals cannot be filtered by quality.
addon.open(ties, late)
crownTie = addon.crownStats(ties.records.guild, late)
assert(crownTie.all[1] == 1 and crownTie.all[2] == 2 and crownTie.week[1] == 0)
addon.open(db, late)
assert(#r.history == 0 and not r.items)
local after = check(13, late, "all")
assert(addon.stats(db, "guild", "all", late, true).Loot.bestHot == best)
assert(after.sum == before.sum and after.min == before.min and after.max == before.max)
assert(not after.bestHot and table.concat(before.bins) == table.concat(after.bins))
addon.filter(db, 12808, false)
addon.filter(db, 12843, false)
check(18, late, "all")
local lifetime = addon.contestStats(db, r, "all", late)
assert(lifetime.win == 7 and lifetime.loss == 10 and lifetime.priority == 5 and lifetime.solo == 1)
assert(not lifetime.close and not lifetime.wide and lifetime.most == 0)
local allLoot = addon.lootStats(db, r, "all", late)
assert(allLoot.qualities[2].count == 14 and allLoot.qualities[2].wins == 6)
assert(allLoot.qualities[3].count == 4 and not allLoot.most and not allLoot.chasing)
-- Migration indexes still-available history without inventing outcomes.
local old = {schemaVersion = 2, records = {guild = r}}
r.history, r.totals, r.revision = {}, {}, 0
addon.record(old, "guild", {at = now, item = "|Hitem:12735|h[Test]|h", kind = "Greed", value = 99})
addon.open(old, late)
assert(not addon.stats(old, "guild", "all", late).Loot)
addon.filter(old, 12735, false)
assert(addon.stats(old, "guild", "all", late).Loot.sum == 99 and not r.byItem[12735].win)
print("Stratholme replay, contest deduplication, lifetime item filtering and guild isolation passed")
