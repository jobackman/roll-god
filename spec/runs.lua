local addon = {}
for _, file in ipairs({ "Storage.lua", "Stats.lua", "Runs.lua" }) do assert(loadfile(file))("RollGod", addon) end
local db, guild = {}, "Realm:Guild"
addon.open(db, 1000)
local dungeon = { name = "Stratholme", kind = "party", signature = "D329.1" }
local raid = { name = "Molten Core", kind = "raid", signature = "R409.9" }
local function enter(t, where, action) return addon.visit(db, guild, t, where, action) end
local first = enter(1000, dungeon)
addon.record(db, guild, { at = 1001, kind = "Need", value = 99, item = "Sword" })
assert(first.high.item == "Sword" and addon.readRoll(db.records[guild], db.records[guild].history[1]).runID == first.id)
assert(not enter(1100))
addon.record(db, guild, { at = 1110, kind = "Manual", value = 20 })
assert(not first.totals.Manual)
assert(enter(1200, dungeon) == first)
enter(1201)
enter(1202, nil, "reset")
local second = enter(1203, dungeon)
assert(second ~= first and first.ended == 1201 and not next(second.totals))
enter(1210)
assert(not enter(1810) and second.ended == 1210)
local night = enter(2000, raid)
addon.open(db, 2010)
assert(enter(2010, raid) == night)
enter(2100)
assert(enter(3600, raid) == night)
local nextNight = enter(88400, raid)
assert(nextNight ~= night and night.ended == 3600)
enter(88401, raid, "end")
assert(not enter(88402, raid))
local fresh = enter(88403, raid, "start")
assert(fresh and fresh ~= nextNight)
assert(enter(88404, raid, "start") ~= fresh)
assert(addon.visit(db, "Realm:Other", 88405, raid).key == "Realm:Other")
for i = 1, 40 do enter(88500 + i, dungeon, "start") end
assert(#db.runs == 30)
print("Run boundaries, reloads, resets, controls and history checks passed")
