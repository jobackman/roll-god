local _, addon = ...
local banner
local duration, fade = 3.8, .75
local tieDuration, reveal, oneReveal = 4.9, 1.15, .34
local feather = "Interface\\AddOns\\RollGod\\media\\CelebrationFeather"
local needDice = "Interface\\Buttons\\UI-GroupLoot-Dice-Up"
local roller, opponent = "Johan", "Mira Stormhand"
local itemID, itemName = 13368, "Bonescraper"
local itemRef = "item:" .. itemID
local item = "|cff0070dd|H" .. itemRef .. "|h[" .. itemName .. "]|h|r"
local styles = {
    one = {"YOU DIED", .94, .22, .21, "rolled 1"},
    guildOne = {roller, .83, .67, 1},
    hundred = {"NOT EVEN CLOSE", 1, .77, .31, "rolled 100"},
    win = {"NEVER IN DOUBT", 1, .85, .45, "won a tie at 100"},
    loss = {"100 WASN’T ENOUGH", 1, .59, .54, "lost a tie at 100"},
    showdown = {roller:upper() .. " WINS", 1, .85, .45},
}
local tieIntro = {"100 VS 100", .91, .86, .77}
local mySounds, guildSounds = "celebrationSounds", "guildCelebrationSounds"
local humanCry = 540736 -- HumanMaleCry01.ogg
local victoryCue = "UI_ADVENTURES_ADVENTURE_SUCCESS_COMPLETE"
local cues = {
    one = {at = oneReveal, setting = mySounds, file = humanCry},
    guildOne = {at = oneReveal, setting = guildSounds, file = humanCry},
    win = {at = reveal, setting = mySounds, kit = victoryCue},
    loss = {at = reveal, setting = mySounds, kit = "IG_QUEST_LOG_ABANDON_QUEST"},
    showdown = {at = reveal, setting = guildSounds, kit = victoryCue},
}

local function soundEnabled(setting)
    return RollGodDB[setting] ~= false
end

local function playCue(f, t)
    local cue = cues[f.kind]
    if f.playedSound or not cue or t < cue.at then return end
    f.playedSound = true
    if not soundEnabled(cue.setting) then return end
    local played, handle
    if cue.file then
        played, handle = PlaySoundFile(cue.file, "SFX")
    elseif SOUNDKIT and SOUNDKIT[cue.kit] then
        played, handle = PlaySound(SOUNDKIT[cue.kit], "SFX")
    end
    if played then f.soundHandle = handle end
end

local function caption(parent, size)
    local f = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    f:SetFont(GameFontNormalHuge:GetFont(), size, "OUTLINE")
    f:SetShadowOffset(0, -2)
    return f
end

local function die(parent, markPoint)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(48, 48)
    f.glow = f:CreateTexture(nil, "BACKGROUND")
    f.glow:SetTexture(feather)
    f.glow:SetBlendMode("ADD")
    f.glow:SetSize(64, 56)
    f.glow:SetPoint("CENTER", 0, 4)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetTexture(needDice)
    f.icon:SetSize(36, 36)
    f.icon:SetPoint("CENTER", 0, 6)
    f.value = caption(f, 17)
    f.value:SetPoint("CENTER", 0, -13)
    f.value:SetText("100")
    f.mark = caption(f, 20)
    f.mark:SetPoint("CENTER", f, markPoint, 0, -2)
    f.mark:SetText("F")
    f.mark:SetTextColor(1, .40, .35)
    f.mark:Hide()
    return f
end

local function lightDie(f, color)
    f.glow:SetShown(color ~= nil)
    if color == "gold" then
        f.glow:SetVertexColor(1, .58, .18, .34)
        f.icon:SetVertexColor(1, .97, .87)
        f.value:SetTextColor(1, .88, .52)
    elseif color == "red" then
        f.glow:SetVertexColor(1, .16, .08, .28)
        f.icon:SetVertexColor(1, .49, .43)
        f.value:SetTextColor(1, .55, .50)
    else
        f.icon:SetVertexColor(.76, .76, .79)
        f.value:SetTextColor(.89, .87, .83)
    end
end

local function previewItemTooltip(link)
    local _, cached = C_Item.GetItemInfo(itemID)
    local ref = cached and cached:match("|H(item:[^|]+)|h")
    GameTooltip:SetOwner(link, "ANCHOR_RIGHT")
    if ref then
        link.itemRef, link.itemLink = ref, cached
        GameTooltip:SetHyperlink(ref)
    else
        -- Keep a useful tooltip even if the server doesn't return the fixture's stats.
        GameTooltip:SetText(itemName, 0, .44, .87)
        GameTooltip:AddLine("Item stats unavailable.", 1, 1, 1)
    end
    GameTooltip:Show()
    return ref ~= nil
end

local function build()
    local f = CreateFrame("Frame", "RollGodCelebrationBanner", UIParent)
    f:Hide()
    f:SetFrameStrata("HIGH")
    f:EnableMouse(true)
    f:SetPassThroughButtons("LeftButton", "MiddleButton", "Button4", "Button5")
    f:SetScript("OnMouseDown", function(self, button)
        if button == "RightButton" then self:Hide() end
    end)
    f:SetSize(520, 156)
    f:SetPoint("TOP", UIParent, "TOP", 0, -56)
    f.backdrop = f:CreateTexture(nil, "BACKGROUND")
    f.backdrop:SetTexture(feather)
    f.backdrop:SetAllPoints()
    f.backdrop:SetVertexColor(.025, .017, .03, .48)
    f.halo = f:CreateTexture(nil, "ARTWORK")
    f.halo:SetTexture(feather)
    f.halo:SetBlendMode("ADD")
    f.halo:SetSize(350, 78)
    f.halo:SetPoint("CENTER", 0, -4)
    f.rule = f:CreateTexture(nil, "ARTWORK")
    f.rule:SetTexture(feather)
    f.rule:SetSize(300, 3)
    f.rule:SetPoint("CENTER", 0, -30)
    f.headline = CreateFrame("Frame", nil, f)
    f.headline:SetSize(500, 48)
    f.title = caption(f.headline, 34)
    f.title:SetPoint("CENTER")
    f.title:SetWidth(500)
    f.title:SetWordWrap(false)
    f.oneNumber = caption(f, 20)
    f.oneNumber:SetPoint("CENTER", 0, 38)
    f.oneNumber:SetText("1")
    f.oneNumber:SetTextColor(1, .94, .84)
    f.pressF = caption(f, 15)
    f.pressF:SetPoint("CENTER", 0, 38)
    f.pressF:SetText("PRESS F FOR")
    f.pressF:SetTextColor(.91, .84, 1)
    f.subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.subtitle:SetPoint("CENTER", 0, -49)
    f.subtitle:SetWidth(460)
    f.subtitle:SetWordWrap(false)
    local link = CreateFrame("Button", nil, f)
    link:SetPoint("CENTER", f.subtitle, "CENTER")
    link:SetHeight(22)
    link.itemRef, link.itemLink = itemRef, item
    addon.itemButton(link, function() f:Hide() end)
    link:RegisterForClicks("LeftButtonUp", "RightButtonDown")
    link:SetScript("OnEnter", function(self)
        if not previewItemTooltip(self) then
            self:RegisterEvent("ITEM_DATA_LOAD_RESULT")
            C_Item.RequestLoadItemDataByID(itemID)
        end
    end)
    link:SetScript("OnEvent", function(self, _, id, success)
        if id ~= itemID then return end
        self:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
        if success and self:IsVisible() and GameTooltip:GetOwner() == self then
            previewItemTooltip(self)
        end
    end)
    local function stopWaiting(self) self:UnregisterEvent("ITEM_DATA_LOAD_RESULT") end
    link:HookScript("OnLeave", stopWaiting)
    link:HookScript("OnHide", stopWaiting)
    link:Hide()
    f.itemButton = link
    f.badge = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.badge:SetPoint("TOP", 0, -8)
    f.badge:SetText("ROLL GOD  /  PREVIEW")
    f.badge:SetTextColor(.75, .68, .59)
    f.left, f.right = die(f, "TOPLEFT"), die(f, "TOPRIGHT")
    f.leftName, f.rightName = caption(f, 15), caption(f, 15)
    for _, name in ipairs({f.leftName, f.rightName}) do
        name:SetWidth(136)
        name:SetWordWrap(false)
    end
    f.leftName:SetJustifyH("RIGHT")
    f.rightName:SetJustifyH("LEFT")
    f:SetScript("OnHide", function(self)
        self:SetScript("OnUpdate", nil)
        self.itemButton:Hide()
        if self.soundHandle then
            StopSound(self.soundHandle)
            self.soundHandle = nil
        end
    end)
    return f
end

local function position(frame, x, y, scale, alpha)
    frame:SetScale(scale)
    frame:SetPoint("CENTER", frame:GetParent(), "CENTER", x / scale, y / scale)
    frame:SetAlpha(alpha)
end

local function setHeadline(f, style)
    f.title:SetText(style[1])
    f.title:SetTextColor(style[2], style[3], style[4])
    f.halo:SetVertexColor(style[2], style[3], style[4])
    f.rule:SetVertexColor(style[2], style[3], style[4], .8)
end

local function ease(t)
    t = math.max(0, math.min(1, t))
    return t * t * (3 - 2 * t)
end

local function drawOne(f, t)
    local age = t - oneReveal
    local headline = ease(age / 1.25)
    local detail = ease((age - .50) / .95)
    f.oneNumber:SetAlpha(ease(t / .24) * (1 - ease(age / .82)))
    f.pressF:SetAlpha(headline)
    position(f.headline, 0, 4, 1.16, headline)
    f.subtitle:SetAlpha(detail)
    f.halo:SetAlpha(.12 * headline)
    f.rule:SetAlpha(detail)
    f.rule:SetWidth(320)
end

local function rollSummary(result)
    return ("%s needed on %s  •  %s"):format(roller, item, result)
end

local function revealTie(f)
    f.revealed = true
    local style = styles[f.kind]
    setHeadline(f, style)
    if style[5] then f.subtitle:SetText(rollSummary(style[5])) end
    local winner, loser = f.left, f.right
    local winnerName, loserName = f.leftName, f.rightName
    if f.kind == "loss" then
        winner, loser = loser, winner
        winnerName, loserName = loserName, winnerName
    end
    winnerName:SetTextColor(1, .87, .55)
    loserName:SetTextColor(1, .55, .50)
    lightDie(winner, "gold")
    lightDie(loser, "red")
    loser.mark:Show()
end

local function draw(f, t)
    local k = f.kind
    local memorial = k == "one" or k == "guildOne"
    if f.tied and t >= reveal and not f.revealed then revealTie(f) end
    playCue(f, t)
    f:SetAlpha(math.min(1, t / (memorial and .40 or .16),
        (f.duration - t) / f.fadeLength))
    if memorial then return drawOne(f, t) end
    local beat = f.revealed and reveal or .29
    local hit = math.max(0, 1 - math.abs(t - beat) / .16)
    local trail = math.max(0, 1 - (t - beat) / .65)
    if t < beat then trail = hit end
    local windup = not f.revealed and math.max(0, 1 - t / beat) or 0
    position(f.headline, 0, -8 + 6 * windup - 3 * hit, 1 + hit * .12 - windup * .22, 1)
    f.halo:SetAlpha(.11 + .32 * trail^2)
    f.rule:SetWidth(90 + 210 * math.min(1, t / .60) + 35 * hit)
    if k == "hundred" then
        local drop = math.max(0, 1 - t / .22)
        local bump = math.max(0, 1 - math.abs(t - .29) / .07)
        position(f.left, 0, 32 + 22 * drop, 1 + .26 * drop - .09 * bump, 1)
    else
        local spread = 29 + 52 * math.max(0, 1 - t / .27)^2
        local leftStagger = f.revealed and k == "loss" and hit or 0
        local rightStagger = f.revealed and k ~= "loss" and hit or 0
        position(f.left, -spread, 32 - 4 * leftStagger, 1 + .08 * hit - .20 * leftStagger, 1)
        position(f.right, spread, 32 - 4 * rightStagger, 1 + .08 * hit - .20 * rightStagger, 1)
        f.leftName:SetPoint("RIGHT", f, "CENTER", -spread - 36, 32)
        f.rightName:SetPoint("LEFT", f, "CENTER", spread + 36, 32)
    end
end

local function animate(f, elapsed)
    local t = f.elapsed + elapsed
    if t >= f.settledAt and f:IsMouseOver() then
        -- Keep the completed animation readable, even if the fade-out started.
        t = math.max(f.settledAt, math.min(f.elapsed, f.duration - f.fadeLength))
    end
    f.elapsed = t
    if t >= f.duration then
        f:Hide()
        return
    end
    draw(f, t)
    if t >= f.settledAt and not f.itemButton:IsShown() then
        f.itemButton:SetWidth(math.min(f.subtitle:GetWidth(), f.subtitle:GetStringWidth()))
        f.itemButton:Show()
    end
end

-- Fixture only. Deliberately disconnected from capture, storage and sync.
local function previewCelebration(kind)
    local style = styles[kind]
    if not style then return end
    banner = banner or build()
    local f = banner
    f:Hide()
    local showdown = kind == "showdown"
    local tied = showdown or kind == "win" or kind == "loss"
    f.kind, f.elapsed = kind, 0
    f.tied, f.duration, f.revealed = tied, tied and tieDuration or duration, false
    f.playedSound = false
    f.left.mark:Hide()
    f.right.mark:Hide()
    f:SetScale(math.min(1, UIParent:GetWidth() / 540))
    setHeadline(f, tied and tieIntro or style)
    local guildOne = kind == "guildOne"
    local memorial = kind == "one" or guildOne
    f.settledAt = memorial and oneReveal + 1.45 or (tied and reveal or .29) + .65
    f.fadeLength = memorial and .95 or fade
    f.oneNumber:SetShown(kind == "one")
    f.pressF:SetShown(guildOne)
    f.subtitle:SetAlpha(1)
    f.rule:SetAlpha(1)
    f.badge:SetText((guildOne or showdown) and "ROLL GOD  /  GUILD PREVIEW" or "ROLL GOD  /  PREVIEW")
    if tied then
        f.subtitle:SetText("Both rolled 100 on Need for " .. item)
    elseif guildOne then
        f.subtitle:SetText(("Needed on %s  •  rolled 1"):format(item))
    else
        f.subtitle:SetText(rollSummary(style[5]))
    end
    f.left:SetShown(tied or kind == "hundred")
    f.right:SetShown(tied)
    f.leftName:SetShown(tied)
    f.rightName:SetShown(tied)
    if tied then
        f.leftName:SetText(roller)
        f.rightName:SetText(opponent)
        f.leftName:SetTextColor(.84, .83, .89)
        f.rightName:SetTextColor(.84, .83, .89)
    end
    lightDie(f.left, kind == "hundred" and "gold" or nil)
    lightDie(f.right)
    draw(f, 0)
    f:Show()
    f:SetScript("OnUpdate", animate)
end

-- This module and its asset are excluded from release packages.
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
    f.previewSounds = soundCheck(24, "My celebration sounds", mySounds)
    f.previewGuildSounds = soundCheck(235, "Guild celebration sounds", guildSounds)
    f.previews = {}
    local previews = {{"one", "Natural 1", 88}, {"guildOne", "Guildmate 1", 99}, {"hundred", "Natural 100", 102},
        {"win", "Tie win", 77}, {"loss", "Tie loss", 77}, {"showdown", "Showdown", 96}}
    local x = 24
    for _, preview in ipairs(previews) do
        local kind, text, width = unpack(preview)
        f.previews[kind] = button(content, text, x, y+68, width, function()
            previewCelebration(kind)
        end)
        x = x + width + 6
    end
    f:HookScript("OnHide", function()
        if banner then banner:Hide() end
    end)
    return function()
        f.previewSounds:SetChecked(soundEnabled(mySounds))
        f.previewGuildSounds:SetChecked(soundEnabled(guildSounds))
    end, y+145
end
