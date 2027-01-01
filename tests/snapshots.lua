test("remote snapshots require consent and show complete, copyable text only", function()
    SlashCmdList.ROLLGOD("settings")
    local settings = RollGodFrame.list.settings
    local sender = GetGuildRosterInfo(2)
    local originalSend, after = C_ChatInfo.SendAddonMessage, C_Timer.After
    local packets, timers = {}, {}
    local function receive(text, channel, name)
        A_Admin.FireEvent("CHAT_MSG_ADDON", "RollGod2", text, channel or "WHISPER", name or sender)
    end
    local popup = "ROLLGOD_SHARE_SNAPSHOT"
    local ok, err = pcall(function()
        C_ChatInfo.SendAddonMessage = function(prefix, text, channel, target)
            if text:sub(1,3) == "D2:" then
                assert(prefix == "RollGod2" and channel == "WHISPER" and target == sender)
                packets[#packets+1] = text
            end
            return Enum.SendAddonMessageResult.Success
        end
        C_Timer.After = function(delay, fn)
            if delay == .3 then timers[#timers+1] = fn else after(delay, fn) end
        end
        settings.openDiagnostics:Click()
        local f = RollGodDiagnosticsFrame
        assert(f:IsShown() and #packets == 0)
        f.player:SetText(sender)
        f.path:SetText("SomeOtherDB")
        f.request:Click()
        assert(#packets == 0)
        RollGodDB.snapshotTest = {}
        for i = 1, 45 do RollGodDB.snapshotTest[i] = {roll = i} end
        f.path:SetText("RollGodDB.snapshotTest")
        f.request:Click()
        local question = packets[1]
        assert(question and question:match("^D2:Q:%d+:RollGodDB.snapshotTest$"))
        receive(question, "GUILD")
        receive(question, "WHISPER", "Outsider")
        assert(not StaticPopup_FindVisible(popup))
        receive(question)
        local dialog = StaticPopup_FindVisible(popup)
        assert(dialog and #packets == 1)
        dialog.button1:Click()
        for _, fn in ipairs(timers) do fn() end
        assert(#packets > 2)
        receive(packets[2], "GUILD")
        receive(packets[2], "WHISPER", "Outsider")
        receive(packets[2]:gsub("D2:R:%d+:", "D2:R:0:"), "WHISPER")
        for i = #packets, 3, -1 do receive(packets[i]); receive(packets[i]) end
        assertEquals("", f.output:GetText())
        receive(packets[2])
        assert(f.output:GetText():find('["roll"] = 45', 1, true))
        assert(f.scroll:GetVerticalScrollRange() > 0)
        f.selectAll:Click()
        assert(f.output:HasFocus())
        f.clear:Click()
        assertEquals("", f.output:GetText())
        assert(not f.selectAll:IsEnabled())
    end)
    C_ChatInfo.SendAddonMessage, C_Timer.After = originalSend, after
    RollGodDB.snapshotTest = nil
    StaticPopup_Hide(popup)
    if RollGodDiagnosticsFrame then RollGodDiagnosticsFrame:Hide() end
    RollGodFrame:Hide()
    assert(ok, err)
end)
