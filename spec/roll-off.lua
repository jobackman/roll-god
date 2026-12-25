-- Exercise the adapter contract without loading Gargul, WoW or the tracer.
local addon = {}
for _, file in ipairs({"Storage.lua", "Stats.lua", "RollOff.lua"}) do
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
local item = "|Hitem:123|h[Ring]|h"
local function manual()
    count = count + 1
    local roll = {at = 2000000000 + now, kind = "Manual", value = 42}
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
assert(totals.all[1] == 0 and totals.all[2] == 0) -- Verified manual rolls are not Need.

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
local record = db.records.solo
assert(#record.history == count and record.revision == count)
assert(record.totals.Manual.count == count and not record.totals.Loot)
local recovered = addon.readRoll(record, record.history[2])
assert(recovered.rollOff.winner == "Bob" and not recovered.outcome and not recovered.item)
local rebuilt = {history = {}}
addon.appendRoll(rebuilt, recovered)
assert(rebuilt.history[1].rollOff.source == "Alpha")
addon.pruneHistory(record, third.at + 31*86400)
local archived = addon.crownStats(record, third.at + 31*86400)
assert(#record.history == 0 and archived.all[1] == 0 and archived.all[2] == 0)
assert(archived.week[1] == 0 and archived.today[2] == 0)
print("Roll-off source isolation, association, expiry and delayed awards passed")
