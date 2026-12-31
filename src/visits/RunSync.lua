local _, addon = ...

-- Match a pair of overlapping visits, not just map names. A sender's visit
-- can bind to only one retained local run, and vice versa for that sender.
local function inGroup(name)
    local raid = IsInRaid()
    local count = raid and GetNumGroupMembers() or GetNumSubgroupMembers()
    for i = 1, count do
        local unit = (raid and "raid" or "party") .. i
        if GetUnitName(unit, true) == name then return true end
    end
end

local function summary(run)
    local loot = run.totals.Loot or {}
    local need, greed = run.totals.Need or {}, run.totals.Greed or {}
    return { count = loot.count or 0, sum = loot.sum or 0, low = loot.min or 0, high = loot.max or 0,
        ones = loot.ones or 0, hundreds = loot.hundreds or 0, hot = loot.bestHot or 0, cold = loot.bestCold or 0,
        needs = need.count or 0, needSum = need.sum or 0, greeds = greed.count or 0, greedSum = greed.sum or 0 }
end

local function shareable(key)
    local run = addon.currentRun(RollGodDB)
    if run and run.key == key and not run.outside and not run.signature:match("^.0%.") then return run end
end

function addon.runPacket(key, now, hello)
    local run = shareable(key)
    if not run or not IsInGroup() then return end
    local s = summary(run)
    return table.concat({ (hello or run.request) and "Q" or "R", run.signature, run.started, run.id, now,
        s.needs, s.needSum, s.greeds, s.greedSum, s.low, s.high, s.ones, s.hundreds, s.hot, s.cold }, ":")
end

local function decode(text, signature, now)
    if #text > 180 then return end
    local op, map, body = text:match("^([QR]):([RD]%d+%.%d+):([%d:]+)$")
    if map ~= signature or body:find("::") or body:match("^:") or body:match(":$") then return end
    local n = {}
    for value in body:gmatch("%d+") do
        if #value > 10 then return end
        n[#n + 1] = tonumber(value)
    end
    if #n ~= 13 or n[1] > n[3] or n[2] == 0 or math.abs(n[3] - now) > 60 then return end
    local s = { started = n[1], id = n[2], sent = n[3], needs = n[4], needSum = n[5], greeds = n[6],
        greedSum = n[7], low = n[8], high = n[9], ones = n[10], hundreds = n[11], hot = n[12], cold = n[13] }
    s.count, s.sum = s.needs + s.greeds, s.needSum + s.greedSum
    if s.count > 100000 or s.high > 100 or s.low > s.high or (s.count > 0 and s.low == 0)
        or (s.count == 0 and s.high ~= 0) or s.ones + s.hundreds > s.count or s.hot + s.cold > s.count
        or s.needSum < s.needs * s.low or s.needSum > s.needs * s.high
        or s.greedSum < s.greeds * s.low or s.greedSum > s.greeds * s.high
        or (s.low == 1) ~= (s.ones > 0) or (s.high == 100) ~= (s.hundreds > 0)
        or s.sum < (s.count - 1) * s.low + s.high
        or s.sum > (s.count - 1) * s.high + s.low then return end
    return s, op == "Q"
end

function addon.receiveRun(key, name, text, now)
    local run = shareable(key)
    if not run then return end
    local s, request = decode(text, run.signature, now)
    if not s or s.sent < run.started or not inGroup(name) then return end
    local previous = addon.participant(run.peers[name])
    if previous then
        if previous.started ~= s.started or previous.id ~= s.id then return end
    else
        for i = 2, #RollGodDB.runs do
            local old = RollGodDB.runs[i]
            local peer = addon.participant(old.peers[name])
            if old.key == key and peer and peer.started == s.started and peer.id == s.id then return end
        end
    end
    local changed = not previous or s.count > previous.count
    if changed then run.peers[name] = addon.packParticipant(s) end
    return request, changed
end

local awards = {
    { "Luckiest average", "average", false, "Highest loot average" },
    { "Unluckiest average", "average", true, "Lowest loot average" },
    { "Highest roll", "high", false, "Highest recorded loot roll" },
    { "Lowest roll", "low", true, "Lowest recorded loot roll" },
    { "Natural 100s", "hundreds", false, "Most rolls of exactly 100" },
    { "Natural 1s", "ones", false, "Most rolls of exactly 1" },
    { "Hot streak (>75)", "hot", false, "Longest streak above 75" },
    { "Cold streak (<25)", "cold", false, "Longest streak below 25" },
    { "Greed over Need", "gap", false, "Largest positive Greed minus Need average" },
}

function addon.runBreakdown(run)
    local players = { [GetUnitName("player", true)] = summary(run) }
    for name, peer in pairs(run.peers) do
        players[name] = addon.participant(peer)
    end
    local participants, rollers, highlights = {}, 0, {}
    for name, s in pairs(players) do
        participants[#participants + 1] = name
        if s.count > 0 then
            rollers = rollers + 1
            s.average = s.sum / s.count
            if s.greeds > 0 and s.needs > 0 then s.gap = s.greedSum / s.greeds - s.needSum / s.needs end
        end
    end
    table.sort(participants)
    for _, award in ipairs(awards) do
        local label, field, lowest, description = unpack(award)
        local best, names = nil, {}
        for name, s in pairs(players) do
            local value = s[field]
            if value and value > 0 and (field ~= "average" or rollers > 1) then
                if not best or (lowest and value < best) or (not lowest and value > best) then
                    best, names = value, {}
                end
                if value == best then names[#names + 1] = name end
            end
        end
        if best and (#names < rollers or field ~= "average") then
            table.sort(names)
            highlights[#highlights + 1] = {label = label, field = field, names = names, value = best, description = description}
        end
    end
    return players, participants, highlights
end

function addon.runHighlights(run)
    local players, participants, highlights = addon.runBreakdown(run)
    local labels = {}
    for i, name in ipairs(participants) do labels[i] = name .. " (" .. players[name].count .. ")" end
    print("Participants (loot rolls): " .. table.concat(labels, ", "))
    for _, h in ipairs(highlights) do
        print(h.label .. ": " .. table.concat(h.names, ", ") .. " (" .. ("%.1f"):format(h.value) .. ")")
    end
end
