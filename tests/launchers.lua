test("minimap and AddOns launch the same window and settings", function()
    local button = RollGodMinimapButton
    local panel = RollGodSettingsLauncher
    assert(button:IsShown() and panel.category)
    if RollGodFrame then RollGodFrame:Hide() end
    button:Click("LeftButton")
    local frame = RollGodFrame
    assert(frame:IsShown())
    button:Click("RightButton")
    assertEquals("Settings", frame.heading:GetText())
    assert(frame:IsShown())
    button:Click("LeftButton")
    assert(not frame:IsShown())
    panel.open:Click()
    assert(frame:IsShown())
    assertEquals("Settings", frame.heading:GetText())
    frame.tabs[1]:OnMouseUp("LeftButton", true)
    SlashCmdList.ROLLGOD("settings")
    assert(frame:IsShown() and frame.list:IsShown())
    assertEquals("Settings", frame.heading:GetText())
    frame:Hide()
end)

test("settings control the live minimap and sharing and forget only one cached report", function()
    local saved = RollGodDB
    local key = GetRealmName() .. ":" .. GetGuildInfo("player")
    local peers = {["Test Player"] = {received = 1}, ["Other Player"] = {received = 2}}
    RollGodDB = {records = {}, peers = {[key] = peers}, runs = {}}
    local ok, err = pcall(function()
        SlashCmdList.ROLLGOD("settings")
        local f = RollGodFrame.list.settings
        assert(f:IsShown() and f.icon:GetChecked() and f.sharing:GetChecked())
        f.icon:Click()
        assert(RollGodDB.hideMinimap and not RollGodMinimapButton:IsShown())
        f.reset:Click()
        assert(f.icon:GetChecked() and RollGodMinimapButton:IsShown())
        f.sharing:Click()
        assert(RollGodDB.sharing == false)
        f.sharing:Click()
        assert(RollGodDB.sharing)
        assert(not f.forget:IsEnabled())
        f.name:SetText(" test player ")
        f.name:GetScript("OnTextChanged")(f.name, true)
        f.forget:Click()
        assert(not peers["Test Player"] and peers["Other Player"])
        assertEquals("", f.name:GetText())
    end)
    RollGodFrame:Hide()
    RollGodDB = saved
    assert(ok, err)
end)

test("minimap drag stops when hidden and reset restores position and visibility", function()
    local button = RollGodMinimapButton
    local angle = RollGodDB.minimapAngle
    button:GetScript("OnDragStart")(button)
    assert(button:GetScript("OnUpdate"))
    SlashCmdList.ROLLGOD("minimap off")
    assert(not button:IsShown() and RollGodDB.hideMinimap)
    assert(not button:GetScript("OnUpdate"))
    RollGodDB.minimapAngle = 0
    SlashCmdList.ROLLGOD("minimap reset")
    assert(button:IsShown() and not RollGodDB.hideMinimap)
    assertEquals(angle, RollGodDB.minimapAngle)
end)
