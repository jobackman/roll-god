local addonName, addon = ...
local button
local defaultAngle = -math.pi / 4 -- opposite Better PallyPower's lower-left position

local function position()
    local angle = RollGodDB.minimapAngle
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER",
        math.cos(angle) * (Minimap:GetWidth() / 2 + 5),
        math.sin(angle) * (Minimap:GetHeight() / 2 + 5))
end

local function drag()
    local cx, cy = Minimap:GetCenter()
    if not cx then return end
    local x, y = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    RollGodDB.minimapAngle = math.atan2(y / scale - cy, x / scale - cx)
    position()
end

function addon.minimapCommand(arg)
    if arg == "reset" then
        RollGodDB.minimapAngle = defaultAngle
        position()
    elseif arg == "" then
        arg = RollGodDB.hideMinimap and "on" or "off"
    elseif arg ~= "on" and arg ~= "off" then
        print("Roll God: /rollgod minimap [on, off, reset]")
        return
    end
    RollGodDB.hideMinimap = arg == "off"
    button:SetShown(not RollGodDB.hideMinimap)
    addon.invalidateWindow()
    if RollGodDB.hideMinimap then print("Roll God: use /rollgod minimap on to restore the icon.") end
end

local function minimap()
    if type(RollGodDB.minimapAngle) ~= "number" then RollGodDB.minimapAngle = defaultAngle end
    button = CreateFrame("Button", "RollGodMinimapButton", Minimap)
    button:SetSize(32, 32)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(Minimap:GetFrameLevel() + 10)
    button:SetHighlightTexture(136477)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(22, 22)
    icon:SetPoint("CENTER")
    icon:SetTexture(237285)
    local mask = button:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(icon)
    icon:AddMaskTexture(mask)
    local ring = button:CreateTexture(nil, "OVERLAY")
    ring:SetTexture(136430)
    ring:SetSize(54, 54)
    ring:SetPoint("TOPLEFT")
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Roll God")
        GameTooltip:AddLine("Left-click: Toggle window\nRight-click: Open settings\nDrag to move", 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", function(_, mouse)
        GameTooltip:Hide()
        if mouse == "RightButton" then addon.openSettings() else addon.toggleWindow() end
    end)
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", function(self)
        GameTooltip:Hide()
        self:SetScript("OnUpdate", drag)
    end)
    local function stop(self) self:SetScript("OnUpdate", nil) end
    button:SetScript("OnDragStop", stop)
    button:SetScript("OnHide", stop)
    Minimap:HookScript("OnSizeChanged", position)
    position()
    button:SetShown(not RollGodDB.hideMinimap)
end

function addon.initLaunchers()
    minimap()
    local panel = CreateFrame("Frame", "RollGodSettingsLauncher", UIParent)
    panel:Hide()
    local function line(font, y, text)
        local label = panel:CreateFontString(nil, "OVERLAY", font)
        label:SetPoint("CENTER", 0, y)
        label:SetText(text)
    end
    local version = C_AddOns.GetAddOnMetadata(addonName, "Version")
    line("GameFontNormalHuge", 60, "Roll God")
    line("GameFontHighlight", 27, version and version:sub(1,1) ~= "@" and "Version " .. version or "Development build")
    line("GameFontHighlightLarge", -6, "Open settings with /rollgod settings")
    local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    open:SetSize(240, 36)
    open:SetPoint("CENTER", 0, -50)
    open:SetNormalFontObject(GameFontNormalLarge)
    open:SetHighlightFontObject(GameFontHighlightLarge)
    open:SetText("Open Settings")
    open:SetScript("OnClick", function()
        if InCombatLockdown() then print("Roll God: open settings out of combat."); return end
        HideUIPanel(SettingsPanel)
        addon.openSettings()
    end)
    panel.open = open
    panel.category = Settings.RegisterCanvasLayoutCategory(panel, "Roll God")
    Settings.RegisterAddOnCategory(panel.category)
end
