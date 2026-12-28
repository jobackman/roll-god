local _, addon = ...
local pending

-- Only recognize whole requests. Strip the item before interpreting keywords.
function addon.raidRequest(message)
    local text = message:gsub('^%s*{rt%d}%s*', ''):gsub('^Gargul%s*:%s*', '')
    text = text:gsub('|cnIQ%d+:', ''):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
    local link = text:match('|Hitem:%d+[^|]*|h[^|]*|h')
    text = text:gsub('|Hitem:%d+[^|]*|h[^|]*|h', '@'):lower():match('^%s*(.-)%s*$')
    if not link then
        if text == 'stop your rolls!' or text == 'stop rolls' then return 'stop' end
        return
    end
    if text == '@' then return 'bare', link end
    local duration = tonumber(text:match('^you have (%d+) seconds to roll on @ %- /roll for ms or /roll 99 for os$'))
    if text == 'roll for @' or text == '@ sr roll now' or text == '@ sr roll' then duration = 30 end
    if duration and duration > 0 and duration <= 120 then return 'start', link, duration end
end

function addon.trustedRaidSender(sender)
    if not sender or not IsInRaid() then return false end
    if GetLootMethod then
        local method, _, master = GetLootMethod()
        if method == 'master' and master and GetUnitName('raid'..master, true) == sender then return true end
    end
    for i = 1, GetNumGroupMembers() do
        local unit = 'raid'..i
        if UnitIsGroupLeader(unit) and GetUnitName(unit, true) == sender then return true end
    end
    return false
end

function addon.clearRaidRequest() pending = nil end

-- Chat suggests an item, not an accepted die, eligibility or a winner.
function addon.raidRequestItem(now)
    if pending and now < pending.deadline then return pending.item end
end

local function observe(_, event, message, sender)
    if event == 'GROUP_LEFT' or event == 'PLAYER_ENTERING_WORLD' then return addon.clearRaidRequest() end
    if issecretvalue(message) or issecretvalue(sender) or type(message) ~= 'string' then return end
    local action, link, duration = addon.raidRequest(message)
    if not action or not addon.trustedRaidSender(sender) then return end
    pending = nil
    if action == 'start' and not addon.nativeRollOffActive(GetTime()) then
        pending = {item=link, deadline=GetTime()+duration}
    end
end

function addon.initRaidChat()
    local frame = CreateFrame('Frame')
    for _, event in ipairs({'CHAT_MSG_RAID', 'CHAT_MSG_RAID_LEADER', 'CHAT_MSG_RAID_WARNING',
        'GROUP_LEFT', 'PLAYER_ENTERING_WORLD'}) do frame:RegisterEvent(event) end
    frame:SetScript('OnEvent', function(...) pcall(observe, ...) end)
end
