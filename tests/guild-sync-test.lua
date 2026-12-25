test("opt-in guild sync test sends Need rolls regardless of rarity and previews on the dev receiver", function()
    local db, count, roster = RollGodDB, GetNumGuildMembers, GetGuildRosterInfo
    local send, addMessage = C_ChatInfo.SendAddonMessage, DEFAULT_CHAT_FRAME.AddMessage
    local serverTime, getItem = GetServerTime, C_Item.GetItemInfo
    local player, guildmate = GetUnitName("player", true), "Mira"
    local packets, messages = {}, {}
    local now, failSend = math.floor(serverTime()), false
    RollGodDB = {records = {}, peers = {}, celebrations = false, guildCelebrations = false, shareEpicLoot = false}
    GetServerTime = function() return now end
    GetNumGuildMembers = function() return 2 end
    GetGuildRosterInfo = function(i) return i == 1 and player or guildmate end
    DEFAULT_CHAT_FRAME.AddMessage = function(_, text) messages[#messages+1] = text end
    C_ChatInfo.SendAddonMessage = function(prefix, packet, channel)
        if packet:match("^V1:") then
            assertEquals("RollGod2", prefix)
            assertEquals("GUILD", channel)
            packets[#packets+1] = packet
            if failSend then return -1 end
        end
        return Enum.SendAddonMessageResult.Success
    end
    local frame = RollGodEventFrame
    local event = frame:GetScript("OnEvent")
    local ok, err = pcall(function()
        event(frame, "GUILD_ROSTER_UPDATE")
        local function roll(id, quality, template)
            local color = quality and ("|cnIQ%d:"):format(quality) or ""
            local item = color .. "|Hitem:13368|h[Bonescraper]|h|r"
            event(frame, "CHAT_MSG_LOOT", (template or LOOT_ROLL_ROLLED_NEED):format(id, 57, item, player))
        end
        local function deliver(packet, sender)
            event(frame, "CHAT_MSG_ADDON", "RollGod2", packet, "GUILD", sender or guildmate)
        end
        SlashCmdList.ROLLGOD("settings")
        local window = RollGodFrame
        local settings = window.list.settings
        settings.scroll:SetVerticalScroll(settings.scroll:GetVerticalScrollRange())
        assertEquals("Help test guild sync", settings.syncTest:GetText())
        roll(9201, 3) -- not opted in
        settings.syncTest:Click()
        assertEquals("Cancel test", settings.syncTest:GetText())
        roll(9202, 3, LOOT_ROLL_ROLLED_GREED)
        assertEquals(0, #packets)
        local savedTest = RollGodDB.guildSyncTest
        assertEquals(now + 86400, savedTest.expires)
        -- Recreate the guild session and restore the saved opt-in, as after a reload.
        GetNumGuildMembers = function() return 0 end
        event(frame, "GUILD_ROSTER_UPDATE")
        RollGodDB.guildSyncTest = {key = savedTest.key, expires = savedTest.expires}
        GetNumGuildMembers = function() return 2 end
        event(frame, "GUILD_ROSTER_UPDATE")
        now = now + 23 * 3600
        failSend = true
        roll(9204, 3)
        assert(RollGodDB.guildSyncTest)
        failSend = false
        roll(9204, 3) -- duplicate is not an automatic retry
        roll(9205, 2) -- Uncommon
        roll(9206, 3) -- disarmed by the successful send
        assertEquals(2, #packets)
        assert(not RollGodDB.guildSyncTest)
        local packet = packets[2]
        assert(packet:match(("^V1:%d:%%d+:D:13368:0:0$"):format(now)))
        deliver(packet, player) -- no sender echo or regular celebration
        assertEquals(0, #messages)
        window:Hide()

        deliver(packet, "Outsider")
        deliver((packet:gsub(":0$", ":1")))
        assertEquals(0, #messages)
        deliver(packet)
        deliver(packet)
        local banner = RollGodCelebrationBanner
        assert(banner:IsShown() and banner.preview and banner.guild)
        assertEquals("GUILD SYNC TEST", banner.title:GetText())
        assertEquals(1, #messages)
        assert(messages[1]:find("[Roll God Sync Test]|r Mira sent a live Need test", 1, true))
        local text, link = messages[1]:match("(|H(addon:RollGod:celebration:%d+)|h%[Replay%]|h)")
        assert(link)
        banner:Hide()
        SetItemRef(link, text, "LeftButton", DEFAULT_CHAT_FRAME)
        assert(banner:IsShown() and banner.kind == "syncTest")
        assertEquals(1, #messages)
        banner:Hide()

        SlashCmdList.ROLLGOD("settings")
        settings.syncTest:Click()
        settings.syncTest:Click() -- cancel
        roll(9207, 3)
        settings.syncTest:Click()
        C_Item.GetItemInfo = function(id, ...) if id ~= 13368 then return getItem(id, ...) end end
        roll(9208) -- Unknown quality sends immediately, too.
        assertEquals(3, #packets)
        assert(not RollGodDB.guildSyncTest)
        settings.syncTest:Click()
        now = now + 86400
        roll(9209, 3) -- 24-hour arming window expired
        assert(not RollGodDB.guildSyncTest)
        assertEquals(3, #packets)
        assertEquals(1, #messages)
    end)
    if RollGodCelebrationBanner then RollGodCelebrationBanner:Hide() end
    if RollGodFrame then RollGodFrame:Hide() end
    GetServerTime, C_Item.GetItemInfo = serverTime, getItem
    C_ChatInfo.SendAddonMessage, DEFAULT_CHAT_FRAME.AddMessage = send, addMessage
    RollGodDB, GetNumGuildMembers, GetGuildRosterInfo = db, count, roster
    event(frame, "GUILD_ROSTER_UPDATE")
    assert(ok, err)
end)
