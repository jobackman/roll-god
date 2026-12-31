local addon = {}
for _, file in ipairs({ "src/data/Storage.lua", "src/data/Stats.lua", "src/visits/Runs.lua" }) do assert(loadfile(file))("RollGod", addon) end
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
local recap = addon.runLoot(db, first, 1203)
assert(recap.Need.unknown == 1 and not recap.close and #recap.won == 0)
assert(addon.runLoot(db, second, 1203).Need.attempts == 0)
assert(addon.runLoot(db, first, 30*86400+1001).partial)
local expired = addon.runLoot(db, first, 31*86400)
assert(expired.expired and expired.Need.attempts == 0)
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
local confirmed = {id = 4, key = guild, signature = "R249.9", started = 116}
local placeholder = {id = 3, key = guild, signature = "R249.0", started = 100, ended = 116, totals = {}, peers = {}}
local other = {id = 2, key = guild, signature = "R249.9", started = 90, ended = 95}
local saved = {visit = 4, runs = {confirmed, placeholder, other}, records = {[guild] = {history = {{105, 1, 0, 0, 0, 3}}}}}
addon.pruneVisitPlaceholders(saved)
assert(#saved.runs == 3) -- preserve even priority-only rolls that do not affect totals
saved.records[guild].history = {}
placeholder.ended = 115
addon.pruneVisitPlaceholders(saved)
assert(#saved.runs == 3) -- not the direct predecessor
placeholder.ended = 116
addon.pruneVisitPlaceholders(saved)
assert(#saved.runs == 2 and saved.runs[1] == confirmed and saved.runs[2] == other and saved.visit == 4)
print("Run boundaries, reloads, resets, controls and history checks passed")
