-- Checkout only. Passive, local diagnostics; never feeds statistics or sync.
local _, addon = ...
local command = addon.command
local frame = CreateFrame("Frame", "RollGodTraceFrame")
local active, limit = false, 400
local events = {
    "CHAT_MSG_LOOT", "START_LOOT_ROLL", "CANCEL_LOOT_ROLL", "CANCEL_ALL_LOOT_ROLLS",
    "LOOT_ITEM_ROLL_WON", "LOOT_ROLLS_COMPLETE", "LOOT_HISTORY_CLEAR_HISTORY",
    "LOOT_HISTORY_UPDATE_ENCOUNTER", "LOOT_HISTORY_UPDATE_DROP", "LOOT_HISTORY_ONE_HUNDRED_ROLL",
}
local fields = {
    CHAT_MSG_LOOT = {"message"}, START_LOOT_ROLL = {"rollID", "rollTime", "lootHandle"},
    CANCEL_LOOT_ROLL = {"rollID"}, LOOT_ROLLS_COMPLETE = {"lootHandle"},
    LOOT_ITEM_ROLL_WON = {"itemLink", "quantity", "rollType", "roll", "upgraded"},
    LOOT_HISTORY_UPDATE_ENCOUNTER = {"encounterID"},
    LOOT_HISTORY_UPDATE_DROP = {"encounterID", "lootListKey"},
    LOOT_HISTORY_ONE_HUNDRED_ROLL = {"encounterID", "lootListKey"},
}

-- Keep only documented scalar fields. Never stringify protected values or save API tables.
local function scalar(value)
    if issecretvalue(value) then return "<protected>" end
    local kind = type(value)
    if kind == "string" or kind == "number" or kind == "boolean" then return value end
end

local function participant(info)
    if issecretvalue(info) then return "<protected>" end
    if type(info) ~= "table" then return end
    return {name = scalar(info.playerName), self = scalar(info.isSelf), state = scalar(info.state),
        roll = scalar(info.roll), winner = scalar(info.isWinner)}
end

local function drop(info)
    if issecretvalue(info) then return "<protected>" end
    if type(info) ~= "table" then return "<unavailable>" end
    local result = {key = scalar(info.lootListKey), item = scalar(info.itemHyperlink),
        state = scalar(info.playerRollState), tied = scalar(info.isTied), allPassed = scalar(info.allPassed),
        leader = participant(info.currentLeader), winner = participant(info.winner)}
    local rolls = info.rollInfos
    if issecretvalue(rolls) then
        result.rolls = "<protected>"
    elseif type(rolls) == "table" then
        result.rolls = {}
        for i = 1, math.min(#rolls, 40) do result.rolls[i] = participant(rolls[i]) end
    end
    return result
end

local function inspect(row)
    if row.event == "START_LOOT_ROLL" and type(row.rollID) == "number" then
        if GetLootRollItemLink then row.item = scalar(GetLootRollItemLink(row.rollID)) end
        if GetLootRollItemInfo then
            local _, name, count, quality = GetLootRollItemInfo(row.rollID)
            row.name, row.count, row.quality = scalar(name), scalar(count), scalar(quality)
        end
    elseif type(row.encounterID) == "number" and C_LootHistory then
        if type(row.lootListKey) == "number" and C_LootHistory.GetSortedInfoForDrop then
            row.drop = drop(C_LootHistory.GetSortedInfoForDrop(row.encounterID, row.lootListKey))
        elseif row.event == "LOOT_HISTORY_UPDATE_ENCOUNTER" and C_LootHistory.GetSortedDropsForEncounter then
            local drops = C_LootHistory.GetSortedDropsForEncounter(row.encounterID)
            if issecretvalue(drops) then row.drops = "<protected>"; return end
            if type(drops) ~= "table" then row.drops = "<unavailable>"; return end
            row.drops = {}
            for i = 1, math.min(#drops, 10) do row.drops[i] = drop(drops[i]) end
        end
    end
end

local function append(row)
    local db = RollGodTraceDB
    row.at = math.floor(GetServerTime())
    row.time = GetTime()
    db.events[#db.events+1] = row
    if #db.events > limit then
        table.remove(db.events, 1)
        db.discarded = db.discarded + 1
    end
end

frame:SetScript("OnEvent", function(_, event, ...)
    if not active then return end
    local row = {event = event}
    for i, key in ipairs(fields[event] or {}) do row[key] = scalar(select(i, ...)) end
    if not pcall(inspect, row) then row.inspectFailed = true end
    append(row)
end)

local function start()
    RollGodTraceDB = RollGodTraceDB or {events = {}, discarded = 0}
    local db = RollGodTraceDB
    db.unsupported = {}
    for _, event in ipairs(events) do
        if not pcall(frame.RegisterEvent, frame, event) or not frame:IsEventRegistered(event) then
            db.unsupported[#db.unsupported+1] = event
        end
    end
    active = true
    local version, build = GetBuildInfo()
    append({event = "TRACE_START", version = version, build = build, locale = GetLocale(),
        player = scalar(GetUnitName("player", true)), history = type(C_LootHistory and C_LootHistory.GetSortedInfoForDrop),
        itemInfo = type(GetLootRollItemInfo), itemLink = type(GetLootRollItemLink)})
end

function addon.command(message)
    local cmd, arg = message:lower():match("^%s*(%S*)%s*(.-)%s*$")
    if cmd ~= "trace" then return command(message) end
    if arg == "on" then
        if not active then start() end
    elseif arg == "off" or arg == "clear" then
        active = false
        frame:UnregisterAllEvents()
        if arg == "clear" then RollGodTraceDB = nil end
    elseif arg ~= "" and arg ~= "status" then
        return print("Roll God: /rollgod trace [on, off, status, clear]")
    end
    local db = RollGodTraceDB
    print(("Roll God: loot trace %s. %d entries, %d discarded. %s"):format(active and "on" or "off",
        db and #db.events or 0, db and db.discarded or 0,
        active and "Local only; includes player names. Stops on reload." or "Reload to save."))
end
