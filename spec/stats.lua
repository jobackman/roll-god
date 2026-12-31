local addon = {}
assert(loadfile("src/data/Storage.lua"))("RollGod", addon)
assert(loadfile("src/data/Stats.lua"))("RollGod", addon)
local day = 86400
local monday = 4 * day + 3000 * 7 * day
local db = { schemaVersion = 1 }
addon.open(db, monday)
local function roll(at, kind, value)
    addon.record(db, "guild", { at = at, kind = kind, value = value })
end

roll(monday - 1, "Need", 100)
roll(monday, "Greed", 76)
roll(monday + 1, "Manual", 1)
roll(monday + 2, "Need", 75)
roll(monday + day, "Need", 1)
roll(monday + day, "Greed", 10)
roll(monday + day, "Greed", 25)

local now = monday + day
local today = addon.stats(db, "guild", "today", now)
assert(today.Loot.count == 3 and today.Loot.bestCold == 2)
assert(today.Loot.bins[1] == 2 and today.Loot.bins[3] == 1)
assert(today.Loot.ones == 1 and not today.Manual)
local week = addon.stats(db, "guild", "week", now)
assert(week.Loot.count == 5 and week.Loot.bestHot == 1)
assert(week.Manual.ones == 1 and week.Need.count == 2)
assert(not next(addon.stats(db, "elsewhere", "all", now)))

-- Round-trip plain SavedVariables data through a fresh Lua chunk.
local function serialize(v)
    if type(v) == "string" then return string.format("%q", v) end
    if type(v) == "number" then return tostring(v) end
    local fields = {}
    for key, value in pairs(v) do
        fields[#fields + 1] = "[" .. serialize(key) .. "]=" .. serialize(value)
    end
    return "{" .. table.concat(fields, ",") .. "}"
end
db = assert(loadstring("return " .. serialize(db)))()
addon.open(db, now)
assert(#db.records.guild.history == 7 and db.records.guild.revision == 7)
addon.open(db, now + 31 * day)
assert(#db.records.guild.history == 0)
local all = addon.stats(db, "guild", "all", now + 31 * day)
assert(all.Loot.count == 6 and all.Loot.sum == 287)
assert(all.Loot.min == 1 and all.Loot.max == 100)
assert(all.Loot.bestHot == 2 and all.Loot.hundreds == 1)
assert(all.Loot.bins[10] == 1 and all.Manual.count == 1)
roll(now + 31 * day, "Need", 11)
assert(all.Loot.count == 7 and #db.records.guild.history == 1)
local storyDB = {records = {}}
local function storyRoll(at, kind, value, outcome, winning, runner, item)
    addon.record(storyDB, "guild", {at = at, kind = kind, value = value, outcome = outcome, handle = at,
        winning = winning, runner = runner, item = item})
end
local function story(scope, at)
    return addon.rollStory(storyDB, storyDB.records.guild, scope or "week", at or monday + 10)
end
storyRoll(monday - 1, "Need", 99, "win", 99, 98)
local moment, latest = story()
assert(not moment and #latest == 0)
storyRoll(monday, "Need", 96, "loss", 97)
moment, latest = story()
assert(moment.kind == "closeLoss" and moment.roll.value == 96 and #latest == 1)
storyRoll(monday + 1, "Greed", 50, "loss", 61)
storyRoll(monday + 2, "Need", 0, "priority", 99)
storyRoll(monday + 3, "Need", 42, "loss", 90)
storyRoll(monday + 4, "Need", 100, "loss", 100, nil, "|Hitem:12735|h[Ignored]|h")
storyRoll(monday + 5, "Manual", 99)
storyRoll(monday + 6, "Need", 90, "win", 90, 60)
storyRoll(monday + 7, "Greed", 91)
storyRoll(monday + 8, "Need", 92)
moment, latest = story()
assert(moment.kind == "comeback" and moment.count == 3)
local function trail(rolls)
    local entries = {}
    for i, r in ipairs(rolls) do entries[i] = r.kind .. r.value end
    return table.concat(entries, ",")
end
assert(trail(latest) == "Greed50,Need42,Need90,Greed91,Need92")
storyRoll(monday + 9, "Greed", 87, "win", 87, 86)
assert(story().kind == "closeWin")
moment, latest = story("all", monday + 31 * day)
assert(not moment and #latest == 0)
for i = 1, 21 do storyRoll(monday + 10 + i, "Need", i > 18 and 80 or 50) end
moment, latest = story("week", monday + 40)
assert(moment.kind == "hot" and moment.count == 3)
assert(trail(latest) == "Need50,Need50,Need80,Need80,Need80")
storyRoll(monday + 41, "Need", 75)
assert(not story("week", monday + 41))
print("Statistics, calendar boundaries, save/load and roll story checks passed")
