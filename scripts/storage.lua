-- Run with lua5.1 scripts/storage.lua. No game files or SavedVariables are read.
local addon = {}
for _, file in ipairs({"src/data/Storage.lua", "src/data/Stats.lua", "src/guild/WeeklyScore.lua", "src/guild/AwardRules.lua", "src/guild/Competition.lua"}) do assert(loadfile(file))("RollGod", addon) end
local now = 21004*86400 + 3600
local record = {revision = 0, totals = {}, history = {}}
local db = {schemaVersion = 1, records = {guild = record}, peers = {guild = {}}, runs = {}}
local places = {"Scarlet Monastery", "Stratholme", "Molten Core", "Zul'Farrak", "Blackrock Depths"}
-- Build actual totals but retain the named history layout until migration.
local scratch = {records = {}}
for i = 1, 5000 do
    local name = places[1 + math.floor((i-1)/100)%#places]
    local roll = {at = now-(5000-i)*480, kind = ({"Need", "Greed", "Manual"})[i%3+1], value = i%100+1,
        zone = name, instance = name, instanceID = 100+#name, instanceType = "party", runID = math.ceil(i/100)}
    if roll.kind ~= "Manual" then
        roll.item = ("|cff0070dd|Hitem:%d:0:0:0:0:0:0:0|h[Traveler's Compass]|h|r"):format(10000+i%500)
    end
    record.history[i] = roll
    addon.record(scratch, "guild", roll)
end
record.totals, record.revision = scratch.records.guild.totals, #record.history
local packet = addon.encode(scratch, "guild", now)
for i = 1, 1000 do db.peers.guild["Member " .. i] = addon.decode(packet, now) end
for i = 1, 30 do
    local run = {id = i, key = "guild", name = "Molten Core", kind = "raid", signature = "R409.0",
        started = now-i*86400, ended = now-i*86400+7200, totals = record.totals, peers = {}}
    for j = 1, 39 do
        run.peers["Member " .. j] = {started = run.started, id = i, sent = run.ended, needs = 5, needSum = 250,
            greeds = 12, greedSum = 600, count = 17, sum = 850, low = 1, high = 100, ones = 1, hundreds = 1, hot = 2, cold = 2}
    end
    db.runs[i] = run
end

-- Model Forever's unindented CRLF SavedVariables output, including implicit array keys.
local function serialize(v)
    if type(v) == "string" then return ("%q"):format(v) end
    if type(v) ~= "table" then return tostring(v) end
    local fields = {"{\r\n"}
    local n = 0
    for i, value in ipairs(v) do n = i; fields[#fields+1] = serialize(value) .. ",\r\n" end
    for k, value in pairs(v) do
        if type(k) ~= "number" or k > n then fields[#fields+1] = "[" .. serialize(k) .. "] = " .. serialize(value) .. ",\r\n" end
    end
    return table.concat(fields) .. "}"
end
local function sizes()
    return {#serialize(db.records), #serialize(db.peers), #serialize(db.runs), #serialize(db)}
end
local before = sizes()
local peers = db.peers
assert(addon.open(db, now))
-- Compare equal populations after fresh reports under the new rules.
db.peers = peers
for _, peer in pairs(peers.guild) do addon.packSnapshot(peer) end
local after = sizes()
for i, label in ipairs({"5,000 rolls", "1,000 snapshots", "30 raids", "Total"}) do
    print(("%-16s %8d -> %8d bytes (%5.1f%% smaller)"):format(label, before[i], after[i], 100*(1-after[i]/before[i])))
end
local loaded = assert(loadstring("return " .. serialize(db)))()
assert(addon.open(loaded, now) and addon.encode(loaded, "guild", now) == packet)
assert(addon.participant(loaded.runs[30].peers["Member 39"]).sum == 850)
assert(addon.peerStats(loaded.peers.guild["Member 1000"].all).Need.sum == record.totals.Need.sum)
