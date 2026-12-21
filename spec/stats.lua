local addon = {}
assert(loadfile("Storage.lua"))("RollGod", addon)
assert(loadfile("Stats.lua"))("RollGod", addon)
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
print("Statistics, calendar boundaries and save/load checks passed")
