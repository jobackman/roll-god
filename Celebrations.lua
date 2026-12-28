local _, addon = ...
local banner, queue = nil, {}
local show, showNext
local replays, replayID, replayLimit = {}, 0, 100
local replayPrefix = "addon:RollGod:celebration:"
local function displayEnabled(data)
    return RollGodDB[data.guild and "guildCelebrations" or "celebrations"] ~= false
end
local duration, fade = 3.8, .75
local tieDuration, reveal = 4.9, 1.15
local oneReveal, guildOneReveal = .50, .90
local media = "Interface\\AddOns\\RollGod\\media\\"
local feather = media .. "CelebrationFeather"
local weeklyReveal = .76
local weekly = {
    rollGod = {texture = "WeeklyCrown", intro = "is crowned", action = "is crowned Roll God", result = "win", plural = "wins"},
    rollPeasant = {texture = "WeeklyCurse", intro = "is now the", action = "becomes Roll Peasant", result = "loss", plural = "losses"},
}
local needDice = "Interface\\Buttons\\UI-GroupLoot-Dice-Up"
local styles = {
    one = {"YOU DIED", .94, .22, .21, "rolled 1"},
    guildOne = {nil, .83, .67, 1},
    hundred = {"NOT EVEN CLOSE", 1, .77, .31, "rolled 100"},
    win = {"NO SWEAT", 1, .85, .45, "won a tie at %d"},
    loss = {"NOT GOOD ENOUGH", 1, .59, .54, "lost a tie at %d"},
    showdown = {nil, 1, .85, .45},
    syncTest = {"GUILD SYNC TEST", .55, .82, 1, "test received"},
    rollGod = {"ROLL GOD", .94, .72, .36},
    rollPeasant = {"ROLL PEASANT", .81, .60, .98},
}
local tieIntro = {nil, .91, .86, .77}
local pressF = "PRESS F"
local mySounds, guildSounds = "celebrationSounds", "guildCelebrationSounds"
local humanMainDeath = 542372 -- HumanMaleMainDeathA.ogg
local humanCry = 540736 -- HumanMaleCry01.ogg
local victoryCue = "UI_ADVENTURES_ADVENTURE_SUCCESS_COMPLETE"
local cues = {
    one = {at = oneReveal, setting = mySounds, file = humanMainDeath},
    guildOne = {at = guildOneReveal, setting = guildSounds, file = humanMainDeath},
    win = {at = reveal, setting = mySounds, kit = victoryCue},
    loss = {at = reveal, setting = mySounds, kit = "IG_QUEST_LOG_ABANDON_QUEST"},
    showdown = {at = reveal, setting = guildSounds, kit = victoryCue},
    rollGod = {at = weeklyReveal, kit = victoryCue},
    rollPeasant = {at = weeklyReveal, file = humanCry},
}

local function soundEnabled(setting)
    return RollGodDB[setting] ~= false
end

local function playCue(f, t)
    local cue = cues[f.kind]
    if f.playedSound or not cue or t < cue.at then return end
    f.playedSound = true
    if not soundEnabled(cue.setting or (f.guild and guildSounds or mySounds)) then return end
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

local function itemTooltip(link)
    local _, cached = C_Item.GetItemInfo(link.preview and link.itemID or link.itemRef)
    GameTooltip:SetOwner(link, "ANCHOR_RIGHT")
    if cached then
        -- Live drops already carry the exact instance link (including modifiers).
        local display = link.preview and cached or link.itemLink
        link.itemRef = display:match("|H(item:[^|]+)|h") or link.itemRef
        link.itemLink = display
        GameTooltip:SetHyperlink(link.itemRef)
    else
        GameTooltip:SetText(link.itemName)
        GameTooltip:AddLine("Item stats unavailable.", 1, 1, 1)
    end
    GameTooltip:Show()
    return cached ~= nil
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
    f.oneFace = CreateFrame("Frame", nil, f)
    f.oneFace:SetSize(64, 42)
    f.oneNumber = caption(f.oneFace, 26)
    f.oneNumber:SetPoint("CENTER")
    f.oneNumber:SetText("1")
    f.oneNumber:SetTextColor(1, .94, .84)
    f.pressF = caption(f.oneFace, 20)
    f.pressF:SetPoint("CENTER", 0, 7)
    f.pressF:SetText(pressF)
    f.pressF:SetTextColor(.91, .84, 1)
    f.pressFor = caption(f.oneFace, 12)
    f.pressFor:SetPoint("CENTER", 0, -11)
    f.pressFor:SetText("For")
    f.pressFor:SetTextColor(.78, .68, .90)
    f.subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.subtitle:SetPoint("CENTER", 0, -49)
    f.subtitle:SetWidth(460)
    f.subtitle:SetWordWrap(false)
    local link = CreateFrame("Button", nil, f)
    link:SetPoint("CENTER", f.subtitle, "CENTER")
    link:SetHeight(22)
    addon.itemButton(link, function() f:Hide() end)
    link:RegisterForClicks("LeftButtonUp", "RightButtonDown")
    link:SetScript("OnEnter", function(self)
        if not itemTooltip(self) then
            self:RegisterEvent("ITEM_DATA_LOAD_RESULT")
            C_Item.RequestLoadItemDataByID(self.itemID)
        end
    end)
    link:SetScript("OnEvent", function(self, _, id, success)
        if id ~= self.itemID then return end
        self:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
        if success and self:IsVisible() and GameTooltip:GetOwner() == self then
            itemTooltip(self)
        end
    end)
    local function stopWaiting(self) self:UnregisterEvent("ITEM_DATA_LOAD_RESULT") end
    link:HookScript("OnLeave", stopWaiting)
    link:HookScript("OnHide", stopWaiting)
    link:Hide()
    f.itemButton = link
    f.badge = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.badge:SetPoint("TOP", 0, -8)
    f.badge:SetTextColor(.75, .68, .59)
    f.emblem = CreateFrame("Frame", nil, f)
    f.emblem:SetSize(80, 80)
    f.emblem.icon = f.emblem:CreateTexture(nil, "ARTWORK")
    f.emblem.icon:SetAllPoints()
    f.seal = f:CreateTexture(nil, "ARTWORK", nil, -1)
    f.seal:SetTexture(media .. "WeeklySeal")
    f.seal:SetBlendMode("ADD")
    f.veils = {}
    for i = 1, 3 do
        local veil = f:CreateTexture(nil, "ARTWORK", nil, -2)
        veil:SetTexture(feather)
        veil:SetBlendMode("ADD")
        f.veils[i] = veil
    end
    f.titleIntro = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.titleIntro:SetPoint("CENTER", 0, -33)
    f.titleRole = caption(f, 22)
    f.titleRole:SetPoint("CENTER", 0, -54)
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
        if #queue > 0 then C_Timer.After(0, showNext) end
    end)
    return f
end

local function position(frame, x, y, scale, alpha)
    frame:SetScale(scale)
    frame:SetPoint("CENTER", frame:GetParent(), "CENTER", x / scale, y / scale)
    frame:SetAlpha(alpha)
end

local function setHeadline(f, style, text)
    f.title:SetText(text or style[1])
    f.title:SetTextColor(style[2], style[3], style[4])
    f.halo:SetVertexColor(style[2], style[3], style[4])
    f.rule:SetVertexColor(style[2], style[3], style[4], .8)
end

local function ease(t)
    t = math.max(0, math.min(1, t))
    return t * t * (3 - 2 * t)
end

local function positionOneLead(f, arrive, lift)
    position(f.oneFace, 0, 4 + 39 * lift, .88 + .65 * arrive - .58 * lift, 1)
end

local function drawOne(f, t)
    -- The 1 opens alone at center, then moves up to stay above the epitaph.
    local age = t - oneReveal
    local arrive = ease(t / .18)
    local lift = ease((age + .07) / .36)
    positionOneLead(f, arrive, lift)
    f.oneNumber:SetAlpha(arrive)

    local line = ease(age / .46)
    local headline = ease((age - .11) / .34)
    local detail = ease((age - .46) / .38)
    position(f.headline, 0, 4, 1.10, headline)
    f.halo:SetAlpha(.16 * headline + .18 * math.sin(math.pi * line))
    f.rule:SetAlpha(ease(age / .09))
    f.rule:SetWidth(12 + 328 * line)
    f.subtitle:SetAlpha(detail)
end

local function drawGuildOne(f, t)
    -- Give the lead-in center stage, then lift it as the guildmate's name appears.
    local age = t - guildOneReveal
    local intro = ease((t - .12) / .32)
    local lift = ease((age + .07) / .36)
    positionOneLead(f, intro, lift)
    f.pressF:SetAlpha(intro)
    f.pressFor:SetAlpha(ease((t - .24) / .30))
    local name = ease(age / .42)
    local detail = ease((age - .26) / .48)
    position(f.headline, 0, 4 + 7 * (1 - name), .95 + .10 * name, name)
    f.halo:SetAlpha(.08 * intro + .15 * name + .13 * math.sin(math.pi * name))
    f.rule:SetAlpha(detail)
    f.rule:SetWidth(86 + 214 * ease((age - .12) / .62))
    f.subtitle:SetAlpha(detail)
end

local function rollSummary(f, result)
    local action = f.rollOff and "rolled for" or "needed on"
    return ("%s %s %s  •  %s"):format(f.roller, action, f.item, result)
end

local function revealTie(f)
    f.revealed = true
    local style = styles[f.kind]
    setHeadline(f, style, f.kind == "showdown" and (f.roller:upper() .. " WINS") or nil)
    if style[5] then f.subtitle:SetText(rollSummary(f, style[5]:format(f.rollValue))) end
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

local function drawWeekly(f, t)
    local cursed = f.kind == "rollPeasant"
    local age = t - weeklyReveal
    local travel = math.min(1, t / weeklyReveal)
    local settle = ease(age / .55)
    local impact = 1 - ease(math.abs(age) / .30)
    local x, y, scale
    if cursed then
        x = math.sin(t * 11) * 5 * impact
        y = 36 - 17 * (1 - travel) - 5 * settle
        scale = .69 + .29 * ease(travel) - .10 * settle
    else
        local bounce = age > 0 and math.max(0, math.sin(age * 11)) * (1 - settle) * 8 or 0
        x, y, scale = 0, 34 + 63 * (1 - travel^2) + bounce, 1 + .13 * impact
    end
    position(f.emblem, x, y, scale, ease(t / .23))
    local intro = ease((age + .08) / .38)
    position(f.headline, 0, -9 - 3 * impact, 1 + (cursed and -.04 or .08) * impact, intro)
    f.halo:SetAlpha((cursed and .14 or .18) * intro + .27 * impact)
    f.rule:SetAlpha(.8 * intro)
    f.rule:SetWidth(70 + 250 * intro + 28 * impact)
    f.titleIntro:SetAlpha(ease((age - .06) / .34))
    f.titleRole:SetAlpha(ease((age - .19) / .41))
    f.subtitle:SetAlpha(ease((age - .33) / .45))

    local sealIn = ease((age + .22) / .55)
    local sealSize = 84 + 24 * sealIn + 9 * impact
    f.seal:SetPoint("CENTER", 0, cursed and 33 or 36)
    f.seal:SetSize(sealSize, sealSize)
    f.seal:SetRotation((cursed and -.4 or .22) * (1 - sealIn))
    f.seal:SetAlpha(sealIn * (cursed and .36 or .45) + .27 * impact)
    for i, veil in ipairs(f.veils) do
        local drift = ease((age + .12 * i) / (cursed and 1.15 or .65))
        local side = i - 2
        veil:SetPoint("CENTER", f, "CENTER", side * (18 + 46 * drift), 30 - (cursed and 23 or -4) * drift)
        veil:SetSize(64 + drift * (cursed and 42 or 90), 20 + 20 * drift)
        local fade = cursed and (.22 + .18 * (1 - drift)) or (.07 + .22 * impact)
        veil:SetAlpha(sealIn * fade)
    end
end

local function draw(f, t)
    local k = f.kind
    if f.tied and t >= reveal and not f.revealed then revealTie(f) end
    playCue(f, t)
    f:SetAlpha(math.min(1, t / (k == "guildOne" and .34 or .16),
        (f.duration - t) / f.fadeLength))
    if k == "one" then return drawOne(f, t) end
    if k == "guildOne" then return drawGuildOne(f, t) end
    if weekly[k] then return drawWeekly(f, t) end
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
    if t >= f.settledAt and f.itemButton.itemRef and not f.itemButton:IsShown() then
        f.itemButton:SetWidth(math.min(f.subtitle:GetWidth(), f.subtitle:GetStringWidth()))
        f.itemButton:Show()
    end
end

local function weeklyDetail(data, award)
    return ("%d %s this week"):format(data.count, data.count == 1 and award.result or award.plural)
end

show = function(data)
    local kind, item = data.kind, data.item
    local style, award = styles[kind], weekly[kind]
    if not style then return end
    banner = banner or build()
    local f = banner
    f:Hide()
    local showdown = kind == "showdown"
    local tied = showdown or kind == "win" or kind == "loss"
    f.kind, f.elapsed, f.preview, f.guild = kind, 0, data.preview, data.guild
    f.roller, f.item, f.rollOff = data.roller, item, data.rollOff
    local link = f.itemButton
    link.itemID, link.itemLink, link.preview = addon.itemID(item), item, data.preview
    link.itemRef, link.itemName = nil, nil
    if item then link.itemRef, link.itemName = item:match("|H(item:[^|]+)|h(%b[])|h") end
    f.tied, f.duration, f.revealed = tied, tied and tieDuration or duration, false
    f.playedSound = false
    f.left.mark:Hide()
    f.right.mark:Hide()
    f:SetScale(math.min(1, UIParent:GetWidth() / 540))
    local guildOne = kind == "guildOne"
    local count = data.tieCount or (data.preview and 2 or nil)
    local value = data.value or 100
    f.rollValue = value
    local title = guildOne and data.roller or nil
    if tied then
        title = count and count > 2 and ("%d-WAY TIE AT %d"):format(count, value) or ("%d VS %d"):format(value, value)
    end
    setHeadline(f, tied and tieIntro or style, award and data.roller or title)
    if award then
        if kind == "rollPeasant" then f.title:SetTextColor(.95, .88, 1)
        else f.title:SetTextColor(1, .94, .76) end
    end
    f.settledAt = (tied and reveal or .29) + .65
    f.fadeLength = fade
    if kind == "one" then f.settledAt, f.fadeLength = oneReveal + .91, .95 end
    if guildOne then f.settledAt, f.duration, f.fadeLength = guildOneReveal + .83, 4.5, 1 end
    if award then f.settledAt, f.duration, f.fadeLength = weeklyReveal + 1.42, 4.5, .85 end
    f.oneFace:SetShown(kind == "one" or guildOne)
    f.oneNumber:SetShown(kind == "one")
    f.pressF:SetShown(guildOne)
    f.pressFor:SetShown(guildOne)
    f.subtitle:SetAlpha(1)
    f.rule:SetAlpha(1)
    f:SetHeight(award and 180 or 156)
    f.emblem:SetShown(award ~= nil)
    if award then f.emblem.icon:SetTexture(media .. award.texture) end
    f.seal:SetShown(award ~= nil)
    f.titleIntro:SetShown(award ~= nil)
    f.titleRole:SetShown(award ~= nil)
    if award then
        f.seal:SetVertexColor(style[2], style[3], style[4])
        f.titleIntro:SetText(award.intro)
        f.titleIntro:SetTextColor(.82, .78, .74)
        f.titleRole:SetText(style[1])
        f.titleRole:SetTextColor(style[2], style[3], style[4])
    end
    for i, veil in ipairs(f.veils) do
        veil:SetShown(award ~= nil)
        if award then
            veil:SetVertexColor(style[2], style[3], style[4])
            veil:SetRotation((i - 2) * (kind == "rollPeasant" and .47 or .20))
        end
    end
    f.rule:SetPoint("CENTER", 0, award and -69 or -30)
    f.subtitle:SetPoint("CENTER", 0, award and -81 or -49)
    f.badge:ClearAllPoints()
    if award then f.badge:SetPoint("BOTTOM", 0, -7) else f.badge:SetPoint("TOP", 0, -8) end
    f.badge:SetShown(not award or data.preview)
    f.badge:SetText(award and "WEEKLY TITLE  /  PREVIEW" or kind == "syncTest" and "ROLL GOD  /  DEVELOPMENT" or
        data.rollOff and "ROLL GOD  /  ROLL-OFF" or not data.preview and "ROLL GOD" or
        ((guildOne or showdown) and "ROLL GOD  /  GUILD PREVIEW" or "ROLL GOD  /  PREVIEW"))
    if tied then
        local method = data.rollOff and "in a roll-off" or "on Need"
        local intro = count and ("%s rolled %d %s for "):format(count == 2 and "Both" or tostring(count), value, method) or
            ("Tied at %d %s for "):format(value, method)
        f.subtitle:SetText(intro .. item)
    elseif award then
        f.subtitle:SetText(weeklyDetail(data, award))
    elseif guildOne then
        f.subtitle:SetText(("%s %s  •  rolled 1"):format(data.rollOff and "Roll-off for" or "Needed on", item))
    else
        f.subtitle:SetText(rollSummary(f, style[5]))
    end
    f.left:SetShown(tied or kind == "hundred")
    f.right:SetShown(tied)
    f.leftName:SetShown(tied)
    f.rightName:SetShown(tied)
    f.left.value:SetText(tied and tostring(value) or "100")
    if tied then
        f.right.value:SetText(tostring(value))
        f.leftName:SetText(data.roller)
        f.rightName:SetText(data.opponent or "Another roller")
        f.leftName:SetTextColor(.84, .83, .89)
        f.rightName:SetTextColor(.84, .83, .89)
    end
    lightDie(f.left, kind == "hundred" and "gold" or nil)
    lightDie(f.right)
    draw(f, 0)
    f:Show()
    f:SetScript("OnUpdate", animate)
end

showNext = function()
    if banner and banner:IsShown() then return end
    while #queue > 0 do
        local data = table.remove(queue, 1)
        if data.expires >= GetTime() and displayEnabled(data) then return show(data) end
    end
end

function addon.showCelebration(data)
    if data.preview then return show(data) end
    if not displayEnabled(data) then return end
    if #queue == 3 then table.remove(queue, 1) end
    data.expires = GetTime() + (weekly[data.kind] and 15 or 5)
    queue[#queue+1] = data
    showNext()
end

-- Add one local recap for a new celebration or preview, never for a replay.
function addon.announceCelebration(data)
    if not data.preview and not displayEnabled(data) then return end
    local kind = data.kind
    local subject, summary, award = data.roller, nil, weekly[kind]
    if award then
        summary = award.action .. " with " .. weeklyDetail(data, award) .. "!"
    elseif kind == "syncTest" then
        summary = "sent a live Need test for "
    elseif kind == "one" or kind == "guildOne" or kind == "hundred" then
        if kind == "one" then subject = styles.one[1] .. " — " .. subject end
        if kind == "guildOne" then subject = pressF .. " for " .. subject .. " —" end
        summary = ("rolled %d %s for "):format(kind == "hundred" and 100 or 1, data.rollOff and "in a roll-off" or "on Need")
    elseif kind == "win" or kind == "loss" or kind == "showdown" then
        local tie = data.rollOff and "roll-off tie" or "Need tie"
        if data.tieCount and data.tieCount > 2 then tie = data.tieCount .. "-way " .. tie end
        summary = ("%s a %s at %d for "):format(kind == "loss" and "lost" or "won", tie, data.value or 100)
    else
        return
    end
    replayID = replayID + 1
    replays[replayID] = data
    replays[replayID - replayLimit] = nil
    local tag = kind == "syncTest" and "Roll God Sync Test" or data.preview and "Roll God Preview" or "Roll God"
    DEFAULT_CHAT_FRAME:AddMessage(("|cffffd100[%s]|r %s %s%s  |cff66bbff|H%s%d|h[Replay]|h|r")
        :format(tag, subject, summary, data.item or "", replayPrefix, replayID))
    addon.showCelebration(data)
end

EventRegistry:RegisterCallback("SetItemRef", function(_, link, _, button)
    if issecretvalue(link) or type(link) ~= "string" or button ~= "LeftButton" or IsModifiedClick() then return end
    local id = tonumber(link:match("^" .. replayPrefix .. "(%d+)$"))
    if not id or not RollGodDB then return end
    local data = replays[id]
    if data then
        if data.preview or displayEnabled(data) then show(data) end
    elseif id >= 1 and id <= replayID then
        DEFAULT_CHAT_FRAME:AddMessage("|cffffd100[Roll God]|r That replay is no longer available.")
    end
end)

function addon.hideCelebrationPreview()
    if banner and banner.preview then banner:Hide() end
end

function addon.setCelebrationDisplay(enabled, guild)
    RollGodDB[guild and "guildCelebrations" or "celebrations"] = enabled
    if not enabled then
        for i = #queue, 1, -1 do
            if not displayEnabled(queue[i]) then table.remove(queue, i) end
        end
        if banner and not banner.preview and not displayEnabled(banner) then banner:Hide() end
    end
end
