local addon = {}
for _, file in ipairs({"src/data/Storage.lua", "src/data/Stats.lua", "src/guild/WeeklyScore.lua", "src/guild/AwardRules.lua", "src/guild/Competition.lua"}) do assert(loadfile(file))("RollGod", addon) end
local day, now = 86400, 21004 * 86400 + 4000
local item = "|cff1eff00|Hitem:123:0:0:0:0:0:42|h[Ring of the Bear]|h|r"
local function roll(age, link, zone)
    return {at = now-age, kind = "Need", value = 66, zone = zone or "Library", instance = "Library",
        instanceID = 189, instanceType = "party", item = link, runID = 3}
end
local record = {revision = 50, totals = {Need = {count = 50, sum = 3300}}, history = {
    roll(31*day, "expired"), roll(30*day, "other", "Courtyard"), roll(1, item), roll(0, item)}}
local peer = {revision = 20, day = 21004, received = now, all = {Need = {count = 20, sum = 1800}}, week = {}, today = {}}
local run = {id = 3, peers = {Ada = {started = 80, id = 4, sent = 99, needs = 1, needSum = 9, greeds = 2,
    greedSum = 121, low = 9, high = 100, ones = 0, hundreds = 1, hot = 1, cold = 1, count = 3, sum = 130}}}
local db = {schemaVersion = 1, records = {guild = record}, peers = {guild = {Ada = peer}, old = {B = {}}},
    runs = {run}, sharing = false, hideMinimap = true}
assert(addon.open(db, now) and addon.open(db, now))
assert(db.schemaVersion == 3 and db.sharing == false and db.hideMinimap)
assert(#record.history == 3 and record.revision == 50 and record.totals.Need.sum == 3300)
assert(#record.items == 2 and #record.places == 2 and not record.history[1].item)
local first = addon.readRoll(record, record.history[1])
assert(first.zone == "Courtyard" and first.instance == "Library" and first.instanceType == "party")
assert(addon.stats(db, "guild", "today", now).Need.sum == 132)
assert(not next(db.peers)) -- incompatible pre-filter snapshots require a fresh report
db.peers = {guild = {Ada = addon.packSnapshot(peer)}, old = {B = {}}}
local rows = addon.standings(db, "guild", "Me", {Ada = true}, "all", now)
assert(rows[2].name == "Ada" and rows[2].average == 90 and rows[2].received == now and not rows[2].crown)
local s = addon.participant(run.peers.Ada)
assert(s.id == 4 and s.started == 80 and s.high == 100 and s.count == 3 and s.sum == 130)
addon.open(db, now+1)
assert(#record.items == 1 and #record.places == 1 and #record.history == 2)
local kept = addon.readRoll(record, record.history[1])
assert(kept.item == item and kept.runID == 3 and kept.instanceID == 189 and kept.zone == "Library")
addon.prunePeers(db, "guild", {}, now)
addon.prunePeers(db, "guild", {Ada = true}, now+29*day)
addon.prunePeers(db, "guild", {}, now+30*day)
assert(not db.peers.old and db.peers.guild.Ada)
addon.prunePeers(db, "guild", {}, now+60*day)
assert(not db.peers.guild and db.runs[1].peers.Ada and db.records.guild == record)
local newer = {schemaVersion = 99}
assert(not addon.open(newer, now) and not newer.records)
print("Storage migration, dictionary pruning and roster grace checks passed")
