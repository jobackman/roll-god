local _, addon = ...
local pending = {}
local wait, outcomeWait = 1.25, 180
local extremes = {[1] = "one", [100] = "hundred"}

local function quality(r, id)
    local marker = tonumber(r.item:match("|cnIQ(%d+):"))
    if marker then return marker end
    local _, _, cached = C_Item.GetItemInfo(id)
    if not issecretvalue(cached) and type(cached) == "number" then return cached end
    if r.rollOff then
        -- Gargul may provide a standard quality-colored link with no IQ marker.
        local hex = r.item:match("^(|c%x%x%x%x%x%x%x%x)|Hitem:")
        if hex then
            for q = 3, 8 do
                local color = ITEM_QUALITY_COLORS[q]
                if color and color.hex:lower() == hex:lower() then return q end
            end
        end
    end
end

local function usableName(name)
    return name ~= "" and not name:find("[|%c]")
end

local function isTie(roll)
    return roll.tied and roll.winning == roll.value and (roll.outcome == "win" or roll.outcome == "loss")
end

local function tieDetails(roll)
    if not isTie(roll) then return end
    local players = roll.players or {}
    local state, opponent, count = nil, nil, 0
    for _, player in ipairs(players) do
        if player[4] % 2 == 1 then state = player[2]; break end
    end
    for _, player in ipairs(players) do
        local name, choice, value, flags = unpack(player)
        if choice == state and value == roll.value then
            count = count + 1
            if flags % 2 == 0 and not opponent and (roll.outcome == "win" or flags == 2)
                and usableName(name) then
                opponent = name
            end
        end
    end
    return roll.outcome, opponent, count >= 2 and count or nil
end

local function resolve(entry, deadline)
    local r, id = entry.roll, entry.id
    if r.handle and pending[r.handle] ~= entry and entry.waiting then return end
    local q = entry.quality or quality(r, id)
    local expired = GetTime() - entry.started > wait + 1
    if not deadline and not expired then
        local unresolved = not q or (q >= 3 and r.handle and not r.outcome)
        if unresolved then return false end
    end
    if r.handle and pending[r.handle] == entry then pending[r.handle] = nil end
    local color = q and q >= 3 and q <= 8 and ITEM_QUALITY_COLORS[q]
    if expired or not color then return true end
    local kind, opponent, tieCount
    if entry.result then
        kind, opponent, tieCount = entry.result.kind, entry.result.opponent, entry.result.tieCount
    else
        kind, opponent, tieCount = tieDetails(r)
        kind = kind or extremes[r.value]
    end
    if not kind then return true end
    addon.shareCelebration(entry.key, kind, id, q, tieCount, r.value, r.rollOff)
    local hyperlink = r.item:match("(|Hitem:[^|]+|h%b[]|h)")
    if hyperlink then
        addon.announceCelebration({kind = kind,
            roller = GetUnitName("player", true) or YOU, opponent = opponent, tieCount = tieCount, value = r.value,
            item = color.hex .. hyperlink .. "|r", rollOff = r.rollOff})
    end
    return true
end

local function start(key, roll, id, knownQuality)
    if roll.outcome == "solo" then return end
    local awaiting = not extremes[roll.value] and not roll.outcome and roll.handle ~= nil
    if not awaiting and not extremes[roll.value] and not isTie(roll) then return end
    local q = quality(roll, id) or knownQuality
    if q and (q < 3 or q > 8) then return end
    local entry = {key = key, roll = roll, id = id, started = GetTime(), quality = q, awaiting = awaiting}
    if not awaiting and resolve(entry) then return end
    entry.waiting = true
    if roll.handle then pending[roll.handle] = entry end
    if awaiting then
        -- Most rolls have no standalone banner. Give the group time to finish rolling.
        C_Timer.After(outcomeWait, function()
            if pending[roll.handle] == entry then pending[roll.handle] = nil end
        end)
    else
        C_Timer.After(wait, function() resolve(entry, true) end)
    end
end

-- A roll-off is classified once, at the verified award, using the accepted 1–100 pool.
function addon.onRollOffCelebration(key, item, recap)
    if RollGodDB.celebrations == false and RollGodDB.sharing == false then return end
    if #recap.observed == 0 then return end
    local id = addon.itemID(item)
    if not id or id <= 0 then return end
    local value = recap.value
    local result = {kind = extremes[value]}
    if value == recap.winning then
        local count, opponent = 1, nil
        for _, die in ipairs(recap.observed) do
            if die[2] == value then
                count = count + 1
                if not opponent and (recap.won or die[3]) and usableName(die[1]) then opponent = die[1] end
            end
        end
        if count >= 2 then
            result.kind, result.opponent, result.tieCount = recap.won and "win" or "loss", opponent, count
        end
    end
    if not result.kind then return end
    local entry = {key = key, id = id, started = GetTime(), result = result,
        roll = {item = item, value = value, rollOff = true}}
    if not resolve(entry) then C_Timer.After(wait, function() resolve(entry, true) end) end
end

function addon.onCelebrationRoll(key, roll, recorded)
    if roll.kind ~= "Need" then return end
    local live = RollGodDB.celebrations ~= false or RollGodDB.sharing ~= false
    local test = recorded == "new" and addon.guildSyncTestToken(key)
    if not live and not test then return end
    local id = addon.itemID(roll.item)
    if not id or id <= 0 then return end
    if recorded == "updated" then
        -- An old record can be enriched after the fallback or after a reload; never replay it.
        local entry = pending[roll.handle]
        if entry and entry.key == key and entry.id == id and entry.roll.value == roll.value then
            -- Cancel even if the fallback timer is due but hasn't run yet.
            if roll.outcome == "solo" then
                pending[roll.handle] = nil
                return
            end
            if entry.awaiting then
                pending[roll.handle] = nil
                if GetTime() - entry.started < outcomeWait then start(key, roll, id, entry.quality) end
                return
            end
            if GetTime() - entry.started >= wait then
                resolve(entry, true)
                return
            end
            entry.roll = roll
            entry.quality = quality(roll, id) or entry.quality
            resolve(entry)
        end
    elseif recorded == "new" then
        if test then addon.shareGuildSyncTest(key, test, id) end
        if live then start(key, roll, id) end
    end
end
