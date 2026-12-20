local addonName, addon = ...
local frame = CreateFrame("Frame", "RollGodEventFrame")
local count, last = 0, nil
local prefix = "|cffffd100Roll God|r "

local function now()
    return math.floor(GetServerTime())
end

local function identity()
    local guild = GetGuildInfo("player")
    if guild and guild ~= "" then return GetRealmName() .. ":" .. guild, guild end
    if IsInGuild() then return "unknown", "Guild not yet known" end
    return "solo", "Unguilded"
end

local labels = { all = "All time", today = "Today (UTC)", week = "This week (Monday UTC)" }
local function showStats(scope)
    local key, label = identity()
    local totals = addon.stats(RollGodDB, key, scope, now())
    print(prefix .. labels[scope] .. " — " .. label)
    if not next(totals) then print("No rolls recorded for this period."); return end
    for _, kind in ipairs({ "Loot", "Need", "Greed", "Manual" }) do
        local s = totals[kind]
        if s then
            print(("%s: %d rolls, avg %.1f, range %d–%d, 1s: %d, 100s: %d, best streaks (>75 / <25): %d / %d")
                :format(kind, s.count, s.sum / s.count, s.min, s.max, s.ones, s.hundreds, s.bestHot, s.bestCold))
        end
    end
end

local function command(message)
    local cmd, arg = message:lower():match("^%s*(%S*)%s*(.-)%s*$")
    if cmd == "stats" then
        local scope = arg == "" and "all" or arg
        if labels[scope] then return showStats(scope) end
    end
    if cmd ~= "" then print(prefix .. "Usage: /rollgod stats [today|week|all]"); return end
    local status = "Rolls this session: " .. count
    if last then
        status = status .. ". Last: " .. last.kind .. " " .. last.value
        if last.item then status = status .. " for " .. last.item end
    end
    print(prefix .. status)
end

frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, message)
    if event == "ADDON_LOADED" then
        if message ~= addonName then return end
        self:UnregisterEvent(event)
        RollGodDB = RollGodDB or { schemaVersion = 1 }
        addon.open(RollGodDB, now())
        SLASH_ROLLGOD1 = "/rollgod"
        SlashCmdList.ROLLGOD = command
        self:RegisterEvent("CHAT_MSG_SYSTEM")
        self:RegisterEvent("CHAT_MSG_LOOT")
        return
    end

    local roll = addon.capture(event, message)
    if roll then
        roll.at = now()
        roll.zone = GetRealZoneText()
        local instance, kind, _, _, _, _, _, id = GetInstanceInfo()
        if kind and kind ~= "none" then
            roll.instance, roll.instanceType, roll.instanceID = instance, kind, id
        end
        addon.record(RollGodDB, identity(), roll)
        count = count + 1
        last = roll
    end
end)
