local addonName = ...
local frame = CreateFrame("Frame")

local function showStatus()
    print("|cffffd100Roll God|r loaded. Roll tracking is not enabled yet.")
end

frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, name)
    if name ~= addonName then return end
    self:UnregisterEvent(event)

    RollGodDB = RollGodDB or { schemaVersion = 1 }
    SLASH_ROLLGOD1 = "/rollgod"
    SlashCmdList.ROLLGOD = showStatus
end)
