local addonName, addon = ...
local frame = CreateFrame("Frame", "RollGodEventFrame")
local count, last = 0, nil

local function showStatus()
    local status = "Rolls this session: " .. count
    if last then
        status = status .. ". Last: " .. last.kind .. " " .. last.value
        if last.item then status = status .. " for " .. last.item end
    end
    print("|cffffd100Roll God|r " .. status)
end

frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, message)
    if event == "ADDON_LOADED" then
        if message ~= addonName then return end
        self:UnregisterEvent(event)
        RollGodDB = RollGodDB or { schemaVersion = 1 }
        SLASH_ROLLGOD1 = "/rollgod"
        SlashCmdList.ROLLGOD = showStatus
        self:RegisterEvent("CHAT_MSG_SYSTEM")
        self:RegisterEvent("CHAT_MSG_LOOT")
        return
    end

    local roll = addon.capture(event, message)
    if roll then
        count = count + 1
        last = roll
    end
end)
