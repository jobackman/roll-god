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
    assert(not frame.list.settings.version:IsVisible())
    SlashCmdList.ROLLGOD("settings")
    assert(frame:IsShown() and frame.list:IsShown())
    assertEquals("Settings", frame.heading:GetText())
    local version = C_AddOns.GetAddOnMetadata("RollGod", "Version")
    local expected = version and version ~= "" and version:sub(1, 1) ~= "@"
        and "Version " .. version or "Development build"
    assert(frame.list.settings.version:IsVisible())
    assertEquals(expected, frame.list.settings.version:GetText())
    frame:Hide()
end)

test("development settings request and display guild versions on demand", function()
    local send, after = C_ChatInfo.SendAddonMessage, C_Timer.After
    local sender = GetGuildRosterInfo(2)
    local question, finish
    local ok, err = pcall(function()
        C_ChatInfo.SendAddonMessage = function(prefix, text, channel, target)
            if text:match("^D1:") then
                assert(prefix == "RollGod2" and channel == "WHISPER" and target == sender)
                question = text
            end
            return Enum.SendAddonMessageResult.Success
        end
        C_Timer.After = function(delay, fn)
            if delay == 10 then finish = fn else after(delay, fn) end
        end
        SlashCmdList.ROLLGOD("settings")
        local f = RollGodFrame.list.settings
        assert(f.versionCheck and not question)
        f.versionTarget:SetText(sender)
        f.versionCheck:Click()
        assert(question and finish, f.versionStatus:GetText())
        local reply = question:gsub(":Q:", ":R:") .. ":Version v1.2.3"
        A_Admin.FireEvent("CHAT_MSG_ADDON", "RollGod2", reply, "WHISPER", sender)
        finish()
        assertEquals("Check complete.  Replies: 1", f.versionStatus:GetText())
        assertEquals(sender, f.versionRows[1].name:GetText())
        assertEquals("Version v1.2.3", f.versionRows[1].value:GetText())
        f.versionTarget:SetText("")
    end)
    C_ChatInfo.SendAddonMessage, C_Timer.After = send, after
    RollGodFrame:Hide()
    assert(ok, err)
end)

test("settings control the live minimap and sharing", function()
    local saved = RollGodDB
    RollGodDB = {records = {}, peers = {}, runs = {}}
    local ok, err = pcall(function()
        SlashCmdList.ROLLGOD("settings")
        local f = RollGodFrame.list.settings
        assert(f:IsShown() and f.icon:GetChecked() and f.sharing:GetChecked())
        assert(f.backfill:IsEnabled())
        f.backfill:Click()
        assert(f.status:GetText():find("No unshared", 1, true))
        f.icon:Click()
        assert(RollGodDB.hideMinimap and not RollGodMinimapButton:IsShown())
        f.reset:Click()
        assert(f.icon:GetChecked() and RollGodMinimapButton:IsShown())
        f.sharing:Click()
        assert(RollGodDB.sharing == false and not f.epicSharing:IsEnabled() and not f.backfill:IsEnabled())
        f.sharing:Click()
        assert(RollGodDB.sharing and f.epicSharing:IsEnabled())
    end)
    RollGodFrame:Hide()
    RollGodDB = saved
    assert(ok, err)
end)

test("settings scroll independently of history and keep their position on refresh", function()
    SlashCmdList.ROLLGOD("settings")
    local window = RollGodFrame
    local list, settings = window.list, window.list.settings
    local scroll = settings.scroll
    assert(settings.scrollBar:IsShown() and scroll:GetVerticalScrollRange() > 0)
    scroll:SetVerticalScroll(0)
    scroll:GetScript("OnMouseWheel")(scroll, -1)
    local first = scroll:GetVerticalScroll()
    assert(first > 0)
    list:GetScript("OnMouseWheel")(list, -1)
    local offset = scroll:GetVerticalScroll()
    assert(offset > first or offset == scroll:GetVerticalScrollRange())
    assertEquals(0, list.scroll:GetVerticalScroll())
    SlashCmdList.ROLLGOD("settings")
    assertEquals(offset, scroll:GetVerticalScroll())

    window.tabs[5]:OnMouseUp("LeftButton", true)
    assert(not settings:IsShown())
    list:GetScript("OnMouseWheel")(list, -1)
    assertEquals(offset, scroll:GetVerticalScroll())
    SlashCmdList.ROLLGOD("settings")
    assert(settings:IsShown())
    assertEquals(offset, scroll:GetVerticalScroll())
    scroll:SetVerticalScroll(0)
    window:Hide()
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
