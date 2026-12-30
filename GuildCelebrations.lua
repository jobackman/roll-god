local _, addon = ...
local codes = {one = "1", hundred = "H", win = "T"}
local kinds = { ["1"] = "guildOne", H = "hundred", T = "showdown", S = "showdown", R = "showdown" }
local serial = 0
local lifetime, burst = 12, 5

function addon.celebrationPacket(kind, itemID, quality, count, now, value, rollOff)
    local code = codes[kind] -- Only the confirmed winner publishes a tie.
    if not code or itemID < 1 or itemID > 2147483647 then return end
    -- Older clients must not interpret a roll-off as a Need roll.
    if rollOff then
        if kind == "win" then
            if not value or value < 1 or value > 100 or value % 1 ~= 0 then return end
            code = "R"
        elseif (kind == "one" and value == 1) or (kind == "hundred" and value == 100) then
            code = "O"
        else
            return
        end
    elseif code == "T" and value ~= 100 then
        if not value or value < 1 or value > 99 or value % 1 ~= 0 then return end
        code = "S"
    end
    serial = serial + 1
    local packet = ("V1:%d:%d:%s:%d:%d:%d"):format(now, serial, code, itemID, quality,
        kind == "win" and count and count <= 40 and count or 0)
    return (rollOff or code == "S") and (packet .. ":" .. value) or packet
end

function addon.receiveCelebration(recent, sender, text, now)
    if RollGodDB.guildCelebrations == false or #text > 64 or sender:find("[|%c]") then return end
    local at, id, code, item, quality, count = text:match("^V1:(%d+):(%d+):([1HT]):(%d+):([3-8]):(%d+)$")
    local value = code == "T" and 100 or nil
    if not at then
        at, id, code, item, quality, count, value = text:match("^V1:(%d+):(%d+):([SRO]):(%d+):([3-8]):(%d+):(%d%d?%d?)$")
        value = tonumber(value)
        if not value or value < 1 or value > 100 or (code == "S" and value == 100)
            or (code == "O" and value ~= 1 and value ~= 100) then return end
    end
    at, id, item, quality, count = tonumber(at), tonumber(id), tonumber(item), tonumber(quality), tonumber(count)
    if at < now - lifetime or at > now + 3 or id < 1 or id > 2147483647 or item < 1 or item > 2147483647
        or (count ~= 0 and (kinds[code] ~= "showdown" or count < 2 or count > 40)) then return end
    local color = ITEM_QUALITY_COLORS[quality]
    if not color then return end

    local seen = recent[sender] or {}
    recent[sender] = seen
    local key, n = at .. ":" .. id, 0
    for k, time in pairs(seen) do
        if time < now - lifetime then seen[k] = nil else n = n + 1 end
    end
    if seen[key] or n >= burst then return end
    seen[key] = at

    -- Keep the payload free of player-supplied links and names. A cold cache
    -- still gets a clickable item immediately rather than delaying the moment.
    local _, cached = C_Item.GetItemInfo(item)
    local link = not issecretvalue(cached) and type(cached) == "string" and cached:match("(|Hitem:[^|]+|h%b[]|h)")
    if not link then link = ("|Hitem:%d|h[Item %d]|h"):format(item, item) end
    local kind = kinds[code] or (value == 1 and "guildOne" or "hundred") -- O is a roll-off extreme.
    addon.announceCelebration({guild = true, kind = kind, roller = sender,
        item = color.hex .. link .. "|r", tieCount = count ~= 0 and count or nil, value = value, rollOff = code == "O" or code == "R"})
end

local titleKinds = {"rollGod", "rollPeasant"}
local function titleWeek(state, now)
    local start = addon.historySince("week", now)
    if not state.titleWeek or start > state.titleWeek + 60 then
        state.titleWeek, state.titleScores, state.pendingTitles = start, {}, {}
    end
    return start
end

function addon.seedWeeklyCelebrations(state, now)
    titleWeek(state, now)
    state.pendingTitles = {}
    for _, row in ipairs(addon.guildRows("week", now)) do
        state.titleScores[row.name] = row.weeklyScore
    end
end

-- Keep the previous score across the gap between a base snapshot and P4.
-- Scores can fall as well as rise, so a high-water mark cannot deduplicate them.
local function changedScore(state, name, score, now)
    titleWeek(state, now)
    local old = state.titleScores[name]
    state.titleScores[name] = score
    if not old or old.total ~= score.total or old.crown ~= score.crown or old.peasant ~= score.peasant then
        return {old=old, score=score, at=now}
    end
end

function addon.observeWeeklyScore(state, name, peer, now)
    local s = peer.scorePreview
    if not s.favor then return end
    local change = changedScore(state, name, addon.weeklyScore(s), now)
    if change then
        change.revision = peer.revision
        state.pendingTitles[name] = change
    end
end

-- Compare the same roster before and after just the sender's change. A
-- declining leader can hand the title to a guildmate who didn't roll.
local function soleLeader(rows, rule, sender, score)
    local best, leader
    for _, row in ipairs(rows) do
        local candidate = row
        if row.name == sender then candidate = {weeklyScore=score} end
        local value = addon.awardRules.score(rule, "week", candidate)
        if value and (not best or value > best) then
            best, leader = value, row
        elseif value and value == best then
            leader = nil
        end
    end
    return leader
end

local function handoffs(sender, change, now, expected)
    local rows = addon.guildRows("week", now)
    local totals = {0, 0}
    local shown
    for i, rule in ipairs(addon.guildTitles) do
        local leader = soleLeader(rows, rule, sender, change.score)
        if leader and leader ~= soleLeader(rows, rule, sender, change.old)
            and (not expected or leader.weeklyScore.total == expected[i]) then
            totals[i], shown = leader.weeklyScore.total, true
            addon.announceCelebration({kind=titleKinds[i], roller=leader.name,
                score=leader.weeklyScore, guild=expected ~= nil})
        end
    end
    if shown then return totals end
end

function addon.weeklyCelebrationClaim(state, now, revision, components)
    local change = changedScore(state, state.player, addon.weeklyScore(components), now)
    if not change then return end
    local totals = handoffs(state.player, change, now)
    if totals then
        return ("V3:%d:%d:%d:%d:%d"):format(now, revision, change.score.total, totals[1], totals[2])
    end
end

function addon.receiveWeeklyCelebration(state, sender, text, now)
    if RollGodDB.guildCelebrations == false or #text > 80 or sender:find("[|%c]") then return end
    local at, rev, total, crown, curse = text:match("^V3:(%d+):(%d+):(%-?%d+):(%d+):(%-?%d+)$")
    at = tonumber(at)
    if not at or at < now-lifetime or at > now+3 or at < titleWeek(state, now) then return end
    local change = state.pendingTitles[sender]
    local peer = (RollGodDB.peers[state.key] or {})[sender]
    if not change or change.at < now-lifetime or change.revision ~= tonumber(rev)
        or change.score.total ~= tonumber(total) or not peer or peer.revision ~= change.revision
        or not addon.currentLockout(peer, state.titleWeek) or not peer.scorePreview or not peer.scorePreview.favor
        or (RollGodAccountDB[state.key] or {})[sender] then return end
    if handoffs(sender, change, now, {tonumber(crown), tonumber(curse)}) then
        state.pendingTitles[sender] = nil
        return true
    end
end
