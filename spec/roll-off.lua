-- Exercise the adapter contract without loading Gargul, WoW or the tracer.
local addon = {}
for _, file in ipairs({"src/data/Storage.lua", "src/data/Stats.lua", "src/rolls/RollOff.lua", "src/guild/AwardRules.lua", "src/guild/StoryAwards.lua"}) do
    assert(loadfile(file))("RollGod", addon)
end
local now, pending = 0, {}
function GetTime() return now end
C_Timer = {After = function(delay, fn)
    assert(delay == 0)
    pending[#pending+1] = fn
end}
local function advance(seconds)
    now = now + seconds
    for _, fn in ipairs(pending) do fn() end
    pending = {}
end

local a, b
addon.registerRollOffSource("Alpha", function(api) a = api; return true end)
addon.registerRollOffSource("Beta", function(api) b = api; return true end)
addon.registerRollOffSource("Unavailable", function() error("optional addon missing") end)
addon.initRollOffs()
local db, count, resolved, lastRecap = {records = {}}, 0, 0, nil
local item = "|cFF0070DD|Hitem:123|h[Ring]|h|r"
local function manual(value)
    count = count + 1
    local roll = {at = 2000000000 + now, kind = "Manual", value = value or 42}
    assert(addon.record(db, "solo", roll) == "new")
    addon.associateManual(roll, db.records.solo, function(recap)
        resolved, lastRecap = resolved + 1, recap
    end)
    return roll
end
local function die(id, mine, high)
    return {item = item, id = id, mine = mine, player = mine and "Me" or "Bob",
        value = 42, low = 1, high = high or 100, time = 100 + now}
end

assert(not manual().rollOff)
a:start({item = item, duration = 10})
local first = manual()
a:accept(die(nil, false))
a:accept(die(nil, true, 99))
assert(not first.rollOff)
local snapshot = {die(nil, false), die(nil, true, 99), die(nil, true), die(nil, true)}
a:accept(snapshot[3])
a:accept(snapshot[4])
local second = manual()
assert(first.rollOff.index == 3 and second.rollOff.index == 4)
assert(first.rollOff.first == second.rollOff.first and first.rollOff.source == "Alpha")
assert(not manual().rollOff) -- accepted dice are consumed only once
advance(1)
a:stop()
a:accept(die(nil, true))
assert(not manual().rollOff)

-- A second source can open the same item before the first award arrives.
b:start({id = 7, item = item})
b:accept(die(7, true))
local third = manual()
assert(third.rollOff.source == "Beta")
a:award({item = item, winner = "Bob"})
a:award({item = item, winner = "Bob", dice = {snapshot[1]}})
assert(not first.rollOff.winner)
a:award({item = item, winner = "Bob", dice = snapshot})
a:award({item = item, winner = "Me", dice = snapshot})
assert(first.rollOff.winner == "Bob" and second.rollOff.winner == "Bob")
assert(not lastRecap) -- Multiple accepted dice for one player are ambiguous for Epic Loot.
b:award({item = item, id = 8, winner = "Bob"})
assert(not third.rollOff.winner)
b:award({item = item, id = 7, winner = "Me"})
assert(third.rollOff.winner == "Me" and resolved == 2)
assert(lastRecap.won and lastRecap.value == 42 and lastRecap.winning == 42 and #lastRecap.values == 0)
local totals = addon.crownStats(db.records.solo, third.at)
assert(totals.all[1] == 0 and totals.all[2] == 0) -- Solo win and ambiguous loss.
third.rollOff.crown = 1 -- Old data records a win, but not whether it was contested.
assert(addon.crownStats(db.records.solo, third.at, "all")[1] == 0)

-- Unmatched observations expire on the next frame, not at handout.
a:start({item = item, duration = 2})
a:accept(die(nil, true))
advance(1)
local unrelated = manual()
advance(1)
a:accept(die(nil, true))
assert(not unrelated.rollOff and not manual().rollOff)

-- Overlap is ambiguous. A stale stop from another contest cannot close this one.
a:start({item = item, id = 9})
b:start({item = item, id = 10})
a:accept(die(9, true))
b:accept(die(10, true))
assert(not manual().rollOff)
a:stop(9)
b:stop(9)
b:accept(die(10, true))
assert(manual().rollOff.source == "Beta")
b:stop(10)

-- Indistinguishable duplicate drops stay unresolved even with a winner.
local same = die(nil, true)
local copies = {}
for i = 1, 2 do
    a:start({item = item})
    a:accept(same)
    copies[i] = manual()
    a:stop()
end
a:award({item = item, winner = "Me", dice = {same}})
assert(not copies[1].rollOff.winner and not copies[2].rollOff.winner)
-- Organizer timestamps can lead or lag by one second. The whole ordered
-- pool, including nonstandard brackets, still has to agree.
local function shifted(d, seconds)
    local copy = {}
    for k, v in pairs(d) do copy[k] = v end
    copy.time = d.time + seconds
    return copy
end
for _, offset in ipairs({-1, 1}) do
    advance(10)
    a:start({item = item})
    local own = die(nil, true)
    a:accept(own)
    local roll = manual()
    advance(2)
    local other = die(nil, false, 99)
    a:accept(other)
    a:stop()
    local x, y = shifted(own, offset), shifted(other, offset)
    local untimed = shifted(other, offset)
    untimed.time = nil
    for _, invalid in ipairs({{y, x}, {x}, {x, untimed},
        {x, shifted(other, -offset)}, {shifted(own, 2), shifted(other, 2)}}) do
        a:award({item = item, winner = "Me", dice = invalid})
        assert(not roll.rollOff.winner)
    end
    a:award({item = item, winner = "Me", dice = {x, y}})
    assert(roll.rollOff.winner == "Me" and lastRecap.won and #lastRecap.values == 0)
end

-- Don't prefer an exact hit over a plausible nearby contest, even if
-- that nearby contest is already resolved (this could be a replay).
advance(10)
a:start({item = item})
local earlier = die(nil, true)
a:accept(earlier)
local awarded = manual()
a:stop()
a:award({item = item, winner = "Me", dice = {earlier}})
assert(awarded.rollOff.winner == "Me")
advance(1)
a:start({item = item})
local later = die(nil, true)
a:accept(later)
local unresolved = manual()
a:stop()
a:award({item = item, winner = "Me", dice = {later}})
assert(not unresolved.rollOff.winner)

local function classified(id, mineClass, winnerClass, sr, lowerWinner, won)
    a:start({item = item, id = id})
    local mine, other = die(id, true), die(id, false)
    mine.classification, other.classification = mineClass, winnerClass
    other.value = lowerWinner and 41 or 90
    a:accept(mine)
    local roll = manual()
    a:accept(other)
    a:award({item=item, id=id, winner=won and "Me" or "Bob", sr=sr})
    return roll.rollOff
end
local ms = classified(101, "MS", "MS")
assert(ms.scorePool == "MS" and ms.scoreField == 2)
assert(classified(102, "SR", "SR", true).scorePool == "SR")
assert(not classified(103, "MS", "MS", true).scorePool) -- winner's reserve is a different bracket
assert(not classified(104, nil, "SR", true).scorePool) -- no proof of the local roller's reserve
assert(not classified(105, "OS", "MS").scorePool)
assert(not classified(106, "MS", "MS", false, true).scorePool) -- not decided by the top die

local rare = item
local function contest(id, winner, opponents, link)
    item = link or rare
    a:start({item = item, id = id})
    a:accept(die(id, true))
    local roll = manual()
    for _, high in ipairs(opponents) do a:accept(die(id, false, high)) end
    a:award({item = item, id = id, winner = winner})
    return roll
end
local victory = contest(30, "Me", {100})
assert(victory.rollOff.field == 2 and victory.rollOff.best == 42)
assert(victory.rollOff.contestedWin and victory.rollOff.tie == "win")
a:award({item = item, id = 30, winner = "Me"}) -- replay
local defeat = contest(31, "Bob", {100})
assert(defeat.rollOff.opponents[1][1] == "Bob" and defeat.rollOff.awardDie == 42)
assert(defeat.rollOff.field == 2 and defeat.rollOff.contested)
assert(not defeat.rollOff.contestedWin and defeat.rollOff.tie == "loss")
assert(not contest(32, "Me", {99}).rollOff.contestedWin)
local ambiguous = contest(33, "Me", {100, 100})
assert(not ambiguous.rollOff.field)
assert(not ambiguous.rollOff.contestedWin and not ambiguous.rollOff.tie) -- ambiguous pool
contest(34, "Me", {100}, "|cnIQ2:|Hitem:456|h[Green]|h|r")
contest(35, "Me", {100}, "|Hitem:789|h[Unknown quality]|h")
local record = db.records.solo
local current, rollOffs = addon.crownStats(record, victory.at)
for _, scope in ipairs({"all", "week", "today"}) do
    assert(current[scope][1] == 1 and current[scope][2] == 0 and rollOffs[scope] == 1)
end
assert(#record.history == count and record.revision == count)
assert(record.totals.Manual.count == count and not record.totals.Loot)
local recovered = addon.readRoll(record, record.history[2])
assert(recovered.rollOff.winner == "Bob" and not recovered.outcome and not recovered.item)
local rebuilt = {history = {}}
addon.appendRoll(rebuilt, recovered)
assert(rebuilt.history[1].rollOff.source == "Alpha")
addon.pruneHistory(record, third.at + 31*86400)
local archived = addon.crownStats(record, third.at + 31*86400)
assert(#record.history == 0 and archived.all[1] == 1 and archived.all[2] == 0)
assert(archived.week[1] == 0 and archived.today[1] == 0)
-- Only the verified award unlocks roll-off stories, independent of banner settings.
local function natural(id, link)
    item = link
    a:start({item = link, id = id})
    local mine = die(id, true)
    mine.value = 100
    a:accept(mine)
    local roll = manual(100)
    a:accept(die(id, false))
    return roll
end
local function stories(roll)
    local awards = {}
    addon.appendStoryAwards(awards, {{name = "Me", isPlayer = true}}, addon.storyScores(record, roll.at))
    local byID = {}
    for _, award in ipairs(awards) do byID[award.id] = award end
    return byID
end
local green = natural(40, "|cnIQ2:|Hitem:456|h[Green]|h|r")
a:award({item = item, id = 40, winner = "Me"})
assert(not stories(green).storyHundred)
local perfect = natural(41, rare)
assert(not stories(perfect).storyHundred)
a:award({item = item, id = 41, winner = "Me"})
assert(stories(perfect).storyHundred and not stories(perfect).storyShowdown)
local tied = contest(42, "Me", {100})
assert(stories(tied).storyShowdown.winners[1].detail == "Tied at 42 and won")
-- Confirmed outcomes are not necessarily equal-odds pools.
local reserved = natural(43, rare)
a:award({item=item, id=43, winner="Me", sr=true})
assert(reserved.rollOff.contestedWin and not reserved.rollOff.field)
local mixed = contest(44, "Me", {100, 99})
assert(mixed.rollOff.contestedWin and not mixed.rollOff.field)
local override = natural(45, rare)
a:award({item=item, id=45, winner="Bob"})
assert(override.rollOff.contested and not override.rollOff.field)
local soloMS = classified(107, "MS", "OS", false, true, true)
assert(soloMS.contestedWin and soloMS.soloPool == "MS" and not soloMS.scorePool) -- legacy result, but no MS opponent
a:start({item=item, id=108})
local only = die(108, true)
only.classification = "SR"
a:accept(only)
local reservedSolo = manual()
a:award({item=item, id=108, winner="Me", sr=true})
assert(reservedSolo.rollOff.soloPool == "SR" and not reservedSolo.rollOff.contestedWin)
print("Roll-off source isolation, association, expiry and delayed awards passed")
