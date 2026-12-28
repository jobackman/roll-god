test("guild celebrations broadcast once and play with a local chat replay for recipients", function()
    local db, count, roster = RollGodDB, GetNumGuildMembers, GetGuildRosterInfo
    local send, addMessage = C_ChatInfo.SendAddonMessage, DEFAULT_CHAT_FRAME.AddMessage
    local lootHistory, getItem, after = C_LootHistory, C_Item.GetItemInfo, C_Timer.After
    local deferred = {}
    local player, guildmate, rollOfficer = GetUnitName("player", true), "Mira", "Bob"
    local messages, packets = {}, {}
    local item = "|cnIQ3:|Hitem:13368|h[Bonescraper]|h|r"
    RollGodDB = {records = {}, peers = {}, celebrations = false, shareEpicLoot = false}
    local members = {player, guildmate, rollOfficer}
    GetNumGuildMembers = function() return #members end
    GetGuildRosterInfo = function(i) return members[i] end
    DEFAULT_CHAT_FRAME.AddMessage = function(_, text) messages[#messages+1] = text end
    C_ChatInfo.SendAddonMessage = function(prefix, text, channel)
        assertEquals("RollGod2", prefix)
        assertEquals("GUILD", channel)
        packets[#packets+1] = text
        return Enum.SendAddonMessageResult.Success
    end
    local frame = RollGodEventFrame
    local event = frame:GetScript("OnEvent")
    local ok, err = pcall(function()
        local deadlines = {}
        C_Timer.After = function(delay, fn)
            if delay == 1.25 or delay == 180 then deadlines[#deadlines+1] = fn
            elseif delay == 0 then deferred[#deferred+1] = fn else after(delay, fn) end
        end
        event(frame, "GUILD_ROSTER_UPDATE")
        local function chat(id, value)
            event(frame, "CHAT_MSG_LOOT", LOOT_ROLL_ROLLED_NEED:format(id, value, item, player))
        end
        local function deliver(packet, sender, channel)
            event(frame, "CHAT_MSG_ADDON", "RollGod2", packet, channel or "GUILD", sender or guildmate)
        end
        chat(8201, 1)
        chat(8201, 1)
        deadlines[1]()
        assertEquals(1, #packets)
        assert(packets[1]:match("^V1:%d+:%d+:1:13368:3:0$"))
        assertEquals(0, #messages) -- turning off personal display does not turn off sharing
        deliver(packets[1], player)
        deliver(packets[1], "Outsider")
        deliver(packets[1], guildmate, "PARTY")
        assertEquals(0, #messages)

        C_Item.GetItemInfo = function(id, ...)
            if id == 13368 then return end -- uncached on this client
            return getItem(id, ...)
        end
        deliver(packets[1])
        deliver(packets[1])
        local f = RollGodCelebrationBanner
        assert(f:IsShown() and f.guild and not f.preview)
        assertEquals("guildOne", f.kind)
        assertEquals(guildmate, f.title:GetText())
        assertEquals("item:13368", f.itemButton.itemRef)
        assertEquals(1, #messages)
        assert(messages[1]:find("PRESS F for " .. guildmate .. " — rolled 1 on Need for ", 1, true))
        assert(messages[1]:find("[Item 13368]", 1, true))
        local replayText, replayLink = messages[1]:match("(|H(addon:RollGod:celebration:%d+)|h%[Replay%]|h)")
        assert(replayLink)
        f:Hide()
        SetItemRef(replayLink, replayText, "LeftButton", DEFAULT_CHAT_FRAME)
        assert(f:IsShown() and f.guild)
        assertEquals(1, #messages)
        assertEquals(1, #packets)
        f:Hide()

        local function tie(id, won, value)
            local me = {playerName = player, state = 0, isSelf = true, roll = value, isWinner = won}
            local other = {playerName = guildmate, state = 0, isSelf = false, roll = value, isWinner = not won}
            C_LootHistory = {GetSortedInfoForDrop = function()
                return {lootListKey = id, rollInfos = {me, other}, winner = won and me or other, itemHyperlink = item}
            end}
            event(frame, "LOOT_HISTORY_UPDATE_DROP", 1, id)
        end
        tie(8202, false, 99)
        assertEquals(1, #packets) -- only the confirmed winner publishes a showdown
        chat(8203, 100)
        assertEquals(1, #packets) -- wait for the outcome
        tie(8203, true, 100)
        assertEquals(2, #packets)
        assert(packets[2]:match("^V1:%d+:%d+:T:13368:3:2$"))
        local now = math.floor(GetServerTime())
        deliver(("V1:%d:90:T:13368:3:2"):format(now - 20))
        deliver(("V1:%d:91:T:13368:3:41"):format(now))
        assertEquals(1, #messages)
        deliver(packets[2])
        assertEquals("showdown", f.kind)
        assertEquals(guildmate, f.leftName:GetText())
        assertEquals("Another roller", f.rightName:GetText())
        assert(messages[2]:find("won a Need tie at 100", 1, true))
        f:Hide()

        chat(8205, 99)
        assertEquals(2, #packets)
        tie(8205, true, 99)
        assertEquals(3, #packets)
        assert(packets[3]:match("^V1:%d+:%d+:S:13368:3:2:99$"))
        deliver(("V1:%d:92:S:13368:3:2:0"):format(now))
        deliver(("V1:%d:93:S:13368:3:2:100"):format(now))
        deliver(("V1:%d:94:S:13368:3:1:99"):format(now))
        assertEquals(2, #messages)
        deliver(packets[3])
        deliver(packets[3])
        assertEquals("showdown", f.kind)
        assertEquals("99 VS 99", f.title:GetText())
        assertEquals("99", f.right.value:GetText())
        assert(messages[3]:find("won a Need tie at 99", 1, true))
        f:Hide()

        RollGodDB.guildCelebrations = false
        deliver(("V1:%d:99:H:13368:3:0"):format(now))
        SetItemRef(replayLink, replayText, "LeftButton", DEFAULT_CHAT_FRAME)
        assert(not f:IsShown())
        assertEquals(3, #messages)
        RollGodDB.guildCelebrations = true
        RollGodDB.sharing = false
        deliver(("V1:%d:100:H:13368:3:0"):format(now))
        chat(8204, 1)
        assertEquals(3, #messages)
        assertEquals(3, #packets)

        RollGodDB.sharing = true
        deliver(("V1:%d:100:H:13368:3:0"):format(now))
        assertEquals("hundred", f.kind)
        assert(messages[4]:find("rolled 100 on Need for ", 1, true))
        assertEquals("100", f.left.value:GetText())
        f:Hide()
        for id = 101, 105 do
            deliver(("V1:%d:%d:H:13368:3:0"):format(now, id))
            if f:IsShown() then f:Hide() end
        end
        assertEquals(5, #messages) -- three tie/one events plus two hundreds from this sender
        for id, suffix in ipairs({"O:13368:3:0:99", "O:13368:3:2:1", "R:13368:3:2:101", "R:13368:3:1:99"}) do
            deliver(("V1:%d:%d:%s"):format(now, id, suffix), rollOfficer)
        end
        assertEquals(5, #messages)
        local single = ("V1:%d:5:O:13368:3:0:1"):format(now)
        deliver(single, rollOfficer)
        deliver(single, rollOfficer)
        assertEquals("guildOne", f.kind)
        assertEquals("ROLL GOD  /  ROLL-OFF", f.badge:GetText())
        assert(messages[6]:find("rolled 1 in a roll-off", 1, true))
        f:Hide()
        deliver(("V1:%d:6:O:13368:3:0:100"):format(now), rollOfficer)
        assertEquals("hundred", f.kind)
        assert(messages[7]:find("rolled 100 in a roll-off", 1, true))
        f:Hide()
        deliver(("V1:%d:7:R:13368:3:2:100"):format(now), rollOfficer)
        assertEquals("100 VS 100", f.title:GetText())
        assert(f.subtitle:GetText():find("in a roll-off", 1, true))
        assert(messages[8]:find("won a roll-off tie at 100", 1, true))
        assertEquals(8, #messages)
        assertEquals(3, #packets) -- received events never relay
        local _, record = next(RollGodDB.records)
        assertEquals(5, record.revision) -- received events and replays never record rolls
    end)
    RollGodDB.guildCelebrations = false
    if RollGodCelebrationBanner then RollGodCelebrationBanner:Hide() end
    for _, fn in ipairs(deferred) do fn() end
    C_LootHistory, C_Item.GetItemInfo, C_Timer.After = lootHistory, getItem, after
    C_ChatInfo.SendAddonMessage, DEFAULT_CHAT_FRAME.AddMessage = send, addMessage
    RollGodDB, GetNumGuildMembers, GetGuildRosterInfo = db, count, roster
    event(frame, "GUILD_ROSTER_UPDATE")
    assert(ok, err)
end)
