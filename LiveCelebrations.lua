local _, addon = ...
local pending = {}
local wait = 1.25

local function quality(r, id)
    local marker = tonumber(r.item:match("|cnIQ(%d+):"))
    if marker then return marker end
    local _, _, cached = C_Item.GetItemInfo(id)
    if not issecretvalue(cached) and type(cached) == "number" then return cached end
end

local function tieDetails(roll)
    if not roll.tied or roll.winning ~= 100 or (roll.outcome ~= "win" and roll.outcome ~= "loss") then return end
    local players = roll.players or {}
    local state, opponent, count = nil, nil, 0
    for _, player in ipairs(players) do
        if player[4] % 2 == 1 then state = player[2]; break end
    end
    for _, player in ipairs(players) do
        local name, choice, value, flags = unpack(player)
        if choice == state and value == 100 then
            count = count + 1
            if flags % 2 == 0 and not opponent and (roll.outcome == "win" or flags == 2)
                and name ~= "" and not name:find("|", 1, true) then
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
        local unresolved = not q or (q >= 3 and r.value == 100 and r.handle and not r.outcome)
        if unresolved then return false end
    end
    if r.handle and pending[r.handle] == entry then pending[r.handle] = nil end
    local color = q and q >= 3 and q <= 8 and ITEM_QUALITY_COLORS[q]
    if expired or not color then return true end
    local kind, opponent, tieCount
    if r.value == 100 then kind, opponent, tieCount = tieDetails(r) end
    kind = kind or (r.value == 1 and "one" or "hundred")
    addon.shareCelebration(entry.key, kind, id, q, tieCount)
    local hyperlink = r.item:match("(|Hitem:[^|]+|h%b[]|h)")
    if hyperlink then
        addon.announceCelebration({kind = kind,
            roller = GetUnitName("player", true) or YOU, opponent = opponent, tieCount = tieCount,
            item = color.hex .. hyperlink .. "|r"})
    end
    return true
end

function addon.onCelebrationRoll(key, roll, recorded)
    if roll.kind ~= "Need" then return end
    local live = (roll.value == 1 or roll.value == 100)
        and (RollGodDB.celebrations ~= false or RollGodDB.sharing ~= false)
    local test = recorded == "new" and addon.guildSyncTestToken(key)
    if not live and not test then return end
    local id = addon.itemID(roll.item)
    if not id or id <= 0 then return end
    if recorded == "updated" then
        -- An old record can be enriched after the fallback or after a reload; never replay it.
        local entry = pending[roll.handle]
        if entry and entry.key == key and entry.id == id and entry.roll.value == roll.value then
            if GetTime() - entry.started >= wait then
                resolve(entry, true)
                return
            end
            entry.roll = roll
            entry.quality = quality(roll, id) or entry.quality
            resolve(entry)
        end
    elseif recorded == "new" then
        local entry = {key = key, roll = roll, id = id, started = GetTime(), quality = quality(roll, id)}
        if test then
            if entry.quality then
                addon.shareGuildSyncTest(key, test, id, entry.quality)
            else
                C_Timer.After(wait, function()
                    if GetTime() - entry.started <= wait + 1 and addon.guildSyncTestToken(key) == test then
                        addon.shareGuildSyncTest(key, test, id, quality(entry.roll, id))
                    end
                end)
            end
        end
        if not live or resolve(entry) then return end
        entry.waiting = true
        if roll.handle then pending[roll.handle] = entry end
        C_Timer.After(wait, function() resolve(entry, true) end)
    end
end
