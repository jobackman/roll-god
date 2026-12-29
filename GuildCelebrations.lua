local _, addon = ...
local codes = {one = "1", hundred = "H", win = "T", syncTest = "D"}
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
    if #text > 64 or sender:find("[|%c]") then return end
    local at, id, code, item, quality, count = text:match("^V1:(%d+):(%d+):([1HTD]):(%d+):([0-8]):(%d+)$")
    local value = code == "T" and 100 or nil
    if not at then
        at, id, code, item, quality, count, value = text:match("^V1:(%d+):(%d+):([SRO]):(%d+):([0-8]):(%d+):(%d%d?%d?)$")
        value = tonumber(value)
        if not value or value < 1 or value > 100 or (code == "S" and value == 100)
            or (code == "O" and value ~= 1 and value ~= 100) then return end
    end
    local test = code == "D"
    if test then
        if not addon.onGuildSyncTest then return end
    elseif RollGodDB.guildCelebrations == false then
        return
    end
    at, id, item, quality, count = tonumber(at), tonumber(id), tonumber(item), tonumber(quality), tonumber(count)
    if at < now - lifetime or at > now + 3 or id < 1 or id > 2147483647 or item < 1 or item > 2147483647
        or (count ~= 0 and (kinds[code] ~= "showdown" or count < 2 or count > 40)) then return end
    local color = not test and quality >= 3 and ITEM_QUALITY_COLORS[quality]
    if not test and not color then return end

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
    link = (color and color.hex or "|cffffffff") .. link .. "|r"
    if test then
        addon.onGuildSyncTest(sender, link)
    else
        local kind = kinds[code] or (value == 1 and "guildOne" or "hundred") -- O is a roll-off extreme.
        addon.announceCelebration({guild = true, kind = kind, roller = sender,
            item = link, tieCount = count ~= 0 and count or nil, value = value, rollOff = code == "O" or code == "R"})
    end
end

local titleKinds = {"rollGod", "rollPeasant"}
local titles = addon.awardRules.byID
local titleMinima = {titles.rollGod.minimum, titles.lootCursed.minimum}
local titleBits = {1, 2}

local function titleWeek(state, now)
    local start = addon.historySince("week", now)
    -- Server time and the reset countdown are sampled separately. Keep both
    -- send and receive history across small clock shifts or a backward jump.
    if not state.titleWeek or start > state.titleWeek + 60 then
        state.titleWeek, state.publishedTitles, state.seenTitles = start, {0, 0}, {}
    end
    return start
end

function addon.seedWeeklyCelebrations(state, now)
    titleWeek(state, now)
    -- Login, guild changes and re-enabling sharing are not new outcomes.
    state.publishedTitles = addon.crownStats(RollGodDB.records[state.key], now, "week")
    -- A reconnect loses the live deduplication cache. A fresh claim for a
    -- score already in our saved standings isn't a new title handoff.
    for name, peer in pairs(RollGodDB.peers[state.key] or {}) do
        local counts = addon.currentLockout(peer, state.titleWeek) and addon.peerCrown(peer, "week")
        if counts then
            local seen = state.seenTitles[name] or {}
            for i in ipairs(titleKinds) do seen[i] = math.max(seen[i] or 0, counts[i]) end
            state.seenTitles[name] = seen
        end
    end
end

local function weeklyRivals(state, except, now)
    local best = except == state.player and {0, 0} or addon.crownStats(RollGodDB.records[state.key], now, "week")
    for name, peer in pairs(RollGodDB.peers[state.key] or {}) do
        if name ~= except and name ~= state.player and state.roster[name] and addon.currentLockout(peer, state.titleWeek) then
            local counts = addon.peerCrown(peer, "week")
            if counts then best[1], best[2] = math.max(best[1], counts[1]), math.max(best[2], counts[2]) end
        end
    end
    return best
end

local function announceTitle(kind, player, count, guild)
    addon.announceCelebration({kind = kind, roller = player, count = count, guild = guild})
end

-- Only the character whose own result just took the sole lead can publish.
-- Other clients may see different standings until their guild cache catches up.
function addon.weeklyCelebrationClaim(state, now, revision, counts)
    titleWeek(state, now)
    local previous = state.publishedTitles
    state.publishedTitles = counts
    local rivals, mask = nil, 0
    for i, kind in ipairs(titleKinds) do
        if counts[i] >= titleMinima[i] and counts[i] > previous[i] then
            rivals = rivals or weeklyRivals(state, state.player, now)
            if counts[i] > rivals[i] and (previous[i] < titleMinima[i] or previous[i] <= rivals[i]) then
                announceTitle(kind, state.player, counts[i], false)
                mask = mask + titleBits[i]
            end
        end
    end
    if mask > 0 then return ("V2:%d:%d:%d:%d:%d"):format(now, revision, mask, counts[1], counts[2]) end
end

function addon.receiveWeeklyCelebration(state, sender, text, now)
    if RollGodDB.guildCelebrations == false or #text > 64 or sender:find("[|%c]") then return end
    local at, revision, mask, wins, losses = text:match("^V2:(%d+):(%d+):([123]):(%d+):(%d+)$")
    if not at then return end
    at, revision, mask = tonumber(at), tonumber(revision), tonumber(mask)
    if at < now - lifetime or at > now + 3 or at < titleWeek(state, now) then return end
    local peer = (RollGodDB.peers[state.key] or {})[sender]
    local counts = addon.peerCrown(peer, "week")
    if not counts or not addon.currentLockout(peer, state.titleWeek) or peer.revision ~= revision or peer.day ~= math.floor(now / 86400)
        or counts[1] ~= tonumber(wins) or counts[2] ~= tonumber(losses) then return end

    local rivals = weeklyRivals(state, sender, now)
    local seen = state.seenTitles[sender] or {}
    local shown
    for i, kind in ipairs(titleKinds) do
        if (mask == 3 or mask == titleBits[i]) and counts[i] >= titleMinima[i]
            and counts[i] > rivals[i] and counts[i] > (seen[i] or 0) then
            seen[i], shown = counts[i], true
            announceTitle(kind, sender, counts[i], true)
        end
    end
    if shown then state.seenTitles[sender] = seen end
    return shown
end
