local _, addon = ...
local itemID = 13368
local item = "|cff0070dd|Hitem:13368|h[Bonescraper]|h|r"
local guildSounds = "guildCelebrationSounds"

-- Fixtures only; no capture, storage or guild delivery.
function addon.buildCelebrationPreviews(f, content, label, button, divider, y)
    if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
    divider(content, y, 598)
    label(content, "GameFontNormalLarge", 20, y+18, 430):SetText("Celebration previews")
    label(content, "GameFontHighlightSmall", 25, y+44, 594):SetText("Development only. Previews never record a roll or send a guild message.")
    local function soundCheck(x, text, setting)
        local check = CreateFrame("CheckButton", nil, content, "UICheckButtonTemplate")
        check:SetSize(24, 24)
        check:SetPoint("TOPLEFT", x, -(y+103))
        check:SetHitRectInsets(0, -165, 0, 0)
        label(check, "GameFontHighlight", 27, 5, 166):SetText(text)
        check:SetScript("OnClick", function(self)
            RollGodDB[setting] = self:GetChecked() and true or false
        end)
        return check
    end
    f.previewGuildSounds = soundCheck(24, "Guild celebration sounds", guildSounds)
    f.previews = {}
    local previews = {{"one", "Natural 1", 88}, {"guildOne", "Guildmate 1", 99}, {"hundred", "Natural 100", 102},
        {"win", "Tie win", 77}, {"loss", "Tie loss", 77}, {"showdown", "Showdown", 96}}
    local x = 24
    for _, preview in ipairs(previews) do
        local kind, text, width = unpack(preview)
        f.previews[kind] = button(content, text, x, y+68, width, function()
            addon.showCelebration({kind = kind, roller = "Johan", opponent = "Mira Stormhand",
                item = item, preview = true})
        end)
        x = x + width + 6
    end
    f:HookScript("OnHide", function()
        addon.hideCelebrationPreview()
    end)
    return function()
        f.previewGuildSounds:SetChecked(RollGodDB[guildSounds] ~= false)
    end, y+145
end
