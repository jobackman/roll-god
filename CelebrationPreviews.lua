local _, addon = ...
local itemID = 13368
local item = "|cff0070dd|Hitem:13368|h[Bonescraper]|h|r"

-- Only a development checkout renders an incoming opt-in guild sync test.
function addon.onGuildSyncTest(sender, link)
    addon.announceCelebration({kind = "syncTest", roller = sender, item = link, guild = true, preview = true})
end

-- Fixtures only; no capture, storage or guild delivery.
function addon.buildCelebrationPreviews(f, content, label, button, divider, y)
    if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
    divider(content, y, 598)
    label(content, "GameFontNormalLarge", 20, y+18, 430):SetText("Celebration previews")
    label(content, "GameFontHighlightSmall", 25, y+44, 594):SetText("Development only. Try the Replay link in chat; nothing is recorded or shared.")
    f.previews = {}
    local previews = {{"one", "Natural 1", 88}, {"guildOne", "Guildmate 1", 99}, {"hundred", "Natural 100", 102},
        {"win", "Tie win", 77}, {"loss", "Tie loss", 77}, {"showdown", "Showdown", 96}}
    local x = 24
    for _, preview in ipairs(previews) do
        local kind, text, width = unpack(preview)
        f.previews[kind] = button(content, text, x, y+68, width, function()
            addon.announceCelebration({kind = kind, roller = "Johan", opponent = "Mira Stormhand",
                item = item, preview = true, value = (kind == "win" or kind == "loss" or kind == "showdown") and 99 or nil})
        end)
        x = x + width + 6
    end
    local titles = {{"rollGod", "Roll God", "Johan", 7}, {"rollPeasant", "Roll Peasant", "Mira Stormhand", 12}}
    for i, preview in ipairs(titles) do
        local kind, text, player, count = unpack(preview)
        f.previews[kind] = button(content, text, 24 + (i-1)*131, y+102, 125, function()
            addon.announceCelebration({kind = kind, roller = player, count = count, preview = true})
        end)
    end
    f:HookScript("OnHide", function()
        addon.hideCelebrationPreview()
    end)
    return y+144
end
