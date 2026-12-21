-- Simulator only: ROLLGOD_LUA="$(<scripts/adventures.lua)" ./scripts/screenshot.sh
local now = math.floor(GetServerTime())
local key = GetRealmName() .. ":" .. GetGuildInfo("player")
local runs = {}
for i, name in ipairs({"Stratholme", "Stratholme", "Molten Core", "Scholomance", "Blackrock Depths", "Zul'Farrak", "The Deadmines"}) do
    local started = now - (i == 1 and 4200 or i == 2 and 8400 or i*86400)
    runs[i] = {key = key, id = 8-i, name = name, kind = i == 3 and "raid" or "party",
        started = started, ended = started + (i == 3 and 8700 or 2400+i*120), totals = {}, peers = {}}
end
local run = runs[1]
run.high = {kind = "Need", item = "|cff0070dd[Mask of the Unforgiven]|r", value = 98}
run.low = {kind = "Greed", item = "|cff1eff00[Traveler's Belt]|r", value = 4}
run.totals = {Loot = {count = 8, sum = 472, min = 4, max = 98, bestHot = 3, bestCold = 1},
    Need = {count = 2, sum = 165}, Greed = {count = 6, sum = 307}}
local function report(name, count, sum, low, high, hot, cold)
    run.peers[name] = {needs = 0, needSum = 0, greeds = count, greedSum = sum, count = count,
        sum = sum, low = low, high = high, hot = hot, cold = cold, ones = low == 1 and 1 or 0,
        hundreds = high == 100 and 1 or 0}
end
report("Lucy On", 9, 562, 17, 100, 3, 1)
report("Thorgrim", 6, 285, 8, 92, 1, 1)
report("Sylvara", 7, 313, 12, 87, 2, 1)
report("Grimjaw", 8, 244, 1, 78, 1, 3)
RollGodDB.runs = runs
RollGodFrame.tabs[4]:OnMouseUp("LeftButton", true)
