test("Forever guild events populate the leaderboard without changing personal rolls", function()
    local frame = RollGodEventFrame
    assert(frame:IsEventRegistered("CHAT_MSG_ADDON"))
    assert(C_ChatInfo.IsAddonMessagePrefixRegistered("RollGod2"))
    local sender = GetGuildRosterInfo(2)
    local key = GetRealmName() .. ":" .. GetGuildInfo("player")
    local originalPeers, originalPrint = RollGodDB.peers, print
    RollGodDB.peers = {}
    local lines = {}
    print = function(line) lines[#lines + 1] = line end
    local ok, err = pcall(function()
        local day = math.floor(GetServerTime() / 86400)
        local text = "S:" .. day .. ":20" .. (":20:1300:0:0:0:0"):rep(3)
        A_Admin.FireEvent("CHAT_MSG_ADDON", "RollGod2", text, "GUILD", sender)
        assertEquals(20, RollGodDB.peers[key][sender].revision)
        if not RollGodFrame or not RollGodFrame:IsShown() then SlashCmdList.ROLLGOD("") end
        local activity = RollGodFrame.activity
        assert(activity:IsShown())
        assertEquals("Receiving guild updates", activity.text:GetText())
        local clock, later = GetTime, GetTime() + 5
        GetTime = function() return later end
        activity:GetScript("OnUpdate")(activity, 0)
        GetTime = clock
        assert(not activity:IsShown())
        A_Admin.FireEvent("CHAT_MSG_ADDON", "RollGod2", text, "GUILD", sender)
        assert(not activity:IsShown()) -- unchanged snapshot
        RollGodFrame:Hide()
        SlashCmdList.ROLLGOD("top week")
        assert(table.concat(lines, "\n"):find(sender .. ": No weekly score report", 1, true))
        A_Admin.FireEvent("CHAT_MSG_ADDON", "RollGod2", "C2:" .. day .. ":20" .. (":2:0"):rep(3), "GUILD", sender)
        local reset = math.floor((GetServerTime() + C_DateAndTime.GetSecondsUntilWeeklyReset() - 604800)/60)
        local score = ("P5:%d:20:%d:0:0:2:2:130:0:0:0:0:0:0:0:2:2:0:6:0:60:0:0"):format(day, reset)
        A_Admin.FireEvent("CHAT_MSG_ADDON", "RollGod2", score, "GUILD", sender)
        SlashCmdList.ROLLGOD("top week")
        assert(table.concat(lines, "\n"):find("Roll God|r " .. sender .. ": +7.5 points • 2 wins", 1, true))
        SlashCmdList.ROLLGOD("sync off")
        assertEquals(false, RollGodDB.sharing)
        SlashCmdList.ROLLGOD("sync on")
        assertEquals(true, RollGodDB.sharing)
    end)
    RollGodDB.peers, print = originalPeers, originalPrint
    assert(ok, err)
end)
