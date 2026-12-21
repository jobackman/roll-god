-- Checkout only. Passive diagnostics; recovery requires an explicit command.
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

local function tracedResult(d)
    if type(d) ~= "table" or type(d.key) ~= "number" or type(d.rolls) ~= "table"
        or type(d.winner) ~= "table" or d.winner.winner ~= true then return end
    local function player(p)
        return {isSelf = p.self, state = p.state, roll = p.roll, isWinner = p.winner,
            playerName = p.name ~= "<protected>" and p.name or nil}
    end
    local rolls = {}
    for i, p in ipairs(d.rolls) do
        if type(p) ~= "table" or type(p.self) ~= "boolean" or type(p.state) ~= "number"
            or (p.roll ~= nil and type(p.roll) ~= "number") then return end
        rolls[i] = player(p)
    end
    return addon.contest({lootListKey = d.key, itemHyperlink = d.item,
        winner = player(d.winner), rollInfos = rolls})
end

-- Legacy chat rows predate saved handles. Only accept a one-to-one match
-- within a completed visit, including the full variant, choice and number.
local function signature(roll)
    local ref = roll.item and roll.item:match("|H(item:[^|]+)|h")
    if ref then return ref .. "/" .. roll.kind .. "/" .. roll.value end
end

local function recoverVisit(run, record, events)
    local rows, results, used, handles, known = {}, {}, {}, {}, {}
    for _, row in ipairs(record.history) do
        if row[6] == run.id then
            local key = signature(addon.readRoll(record, row))
            if key then rows[key] = rows[key] and true or row end
            if row[7] then
                used[row[7]] = true
                if row[8] and not row[13] then known[row[7]] = row end
            end
        end
    end
    local function inspect(d, at, direct)
        local roll = tracedResult(d)
        if not roll then return end
        local existing = known[roll.handle]
        if existing then
            local old = addon.readRoll(record, existing)
            if signature(old) and signature(old) == signature(roll) and old.outcome == roll.outcome
                and old.winning == roll.winning and old.competitors == roll.competitors and roll.players then
                results[existing] = roll
            end
            return
        end
        if roll.value == 0 or used[roll.handle] then return end
        local key = signature(roll)
        local row = rows[key]
        if type(row) ~= "table" or row[7] or row[8] or row[1] > at + 2
            or (direct and at - row[1] > 2) then return end
        if handles[roll.handle] and handles[roll.handle] ~= row then
            used[roll.handle] = true
            return
        end
        handles[roll.handle] = row
        local old = results[row]
        if old and (old.handle ~= roll.handle or old.outcome ~= roll.outcome or old.winning ~= roll.winning) then
            rows[key], results[row] = true, nil
        else
            results[row] = roll
        end
    end
    for _, e in ipairs(events) do
        if e.at >= run.started and e.at <= run.ended then
            if e.drop then inspect(e.drop, e.at, true) end
            if type(e.drops) == "table" then
                for _, d in ipairs(e.drops) do inspect(d, e.at, false) end
            end
        end
    end
    local count, details, touched = 0, 0, {}
    for _, row in ipairs(record.history) do
        local roll = results[row]
        if roll and known[roll.handle] == row then
            row[13] = roll.players
            details = details + 1
        elseif roll and not used[roll.handle] then
            local id = addon.itemID(roll.item)
            if id then
                touched[id] = true
                addon.attachResult(record, row, roll)
                if roll.players then details = details + 1 end
                count = count + 1
            end
        end
    end
    -- Legacy rows precede outcome tracking, so any later streaks for these
    -- items are still in retained history. Rebuild them in chronological order.
    for id in pairs(touched) do
        local item = record.byItem[id]
        item.streak, item.longest = nil, nil
    end
    for _, row in ipairs(record.history) do
        local id = addon.itemID(addon.rowItem(record, row))
        if touched[id] then addon.updateItemStreak(record.byItem[id], addon.readRoll(record, row).outcome) end
    end
    return count, details
end

local function recover()
    if active then return print("Roll God: Stop tracing first.") end
    local count, details = 0, 0
    for _, run in ipairs(RollGodDB.runs or {}) do
        local record = RollGodDB.records[run.key]
        if run.ended and record and RollGodTraceDB then
            local added, filled = recoverVisit(run, record, RollGodTraceDB.events)
            count, details = count + added, details + filled
        end
    end
    if count + details > 0 then addon.invalidateWindow() end
    print(("Roll God: Recovered %d outcomes and %d participant lists. Numeric rolls unchanged."):format(count, details))
end

function addon.command(message)
    local cmd, arg = message:lower():match("^%s*(%S*)%s*(.-)%s*$")
    if cmd ~= "trace" then return command(message) end
    if arg == "recover" then return recover() end
    if arg == "on" then
        if not active then start() end
    elseif arg == "off" or arg == "clear" then
        active = false
        frame:UnregisterAllEvents()
        if arg == "clear" then RollGodTraceDB = nil end
    elseif arg ~= "" and arg ~= "status" then
        return print("Roll God: /rollgod trace [on, off, status, recover, clear]")
    end
    local db = RollGodTraceDB
    print(("Roll God: loot trace %s. %d entries, %d discarded. %s"):format(active and "on" or "off",
        db and #db.events or 0, db and db.discarded or 0,
        active and "Local only; includes player names. Stops on reload." or "Reload to save."))
end
