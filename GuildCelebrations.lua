local _, addon = ...
local codes = {one = "1", hundred = "H", win = "T", syncTest = "D"}
local kinds = { ["1"] = "guildOne", H = "hundred", T = "showdown" }
local serial = 0
local lifetime, burst = 12, 5

function addon.celebrationPacket(kind, itemID, quality, count, now)
    local code = codes[kind] -- Only the confirmed winner publishes a tie.
    if not code or itemID < 1 or itemID > 2147483647 then return end
    serial = serial + 1
    return ("V1:%d:%d:%s:%d:%d:%d"):format(now, serial, code, itemID, quality,
        code == "T" and count and count <= 40 and count or 0)
end

function addon.receiveCelebration(recent, sender, text, now)
    if #text > 64 or sender:find("[|%c]") then return end
    local at, id, code, item, quality, count = text:match("^V1:(%d+):(%d+):([1HTD]):(%d+):([0-8]):(%d+)$")
    if not at then return end
    local test = code == "D"
    if test then
        if not addon.onGuildSyncTest then return end
    elseif RollGodDB.guildCelebrations == false then
        return
    end
    at, id, item, quality, count = tonumber(at), tonumber(id), tonumber(item), tonumber(quality), tonumber(count)
    if at < now - lifetime or at > now + 3 or id < 1 or id > 2147483647 or item < 1 or item > 2147483647
        or (count ~= 0 and (code ~= "T" or count < 2 or count > 40)) then return end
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
        addon.announceCelebration({guild = true, kind = kinds[code], roller = sender,
            item = link, tieCount = count ~= 0 and count or nil})
    end
end
