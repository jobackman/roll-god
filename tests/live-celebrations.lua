test("accepted live Need rolls announce once, preserve tie outcomes, and replay locally", function()
    local db, lootHistory, after, getItem = RollGodDB, C_LootHistory, C_Timer.After, C_Item.GetItemInfo
    local addMessage = DEFAULT_CHAT_FRAME.AddMessage
    local messages = {}
    DEFAULT_CHAT_FRAME.AddMessage = function(_, text) messages[#messages+1] = text end
    RollGodDB = {records = {}, sharing = false, celebrationSounds = false}
    local ok, err = pcall(function()
        local timers, drop, cachedQuality = {}, nil, nil
        C_Timer.After = function(delay, fn)
            if delay == 1.25 or delay == 0 then timers[#timers+1] = fn else after(delay, fn) end
        end
        C_LootHistory = {GetSortedInfoForDrop = function() return drop end}
        local rare = "|cnIQ3:|Hitem:13368::::::::60:1486::1:::::::|h[Bonescraper]|h|r"
        local plain = "|Hitem:13368|h[Bonescraper]|h"
        local player = GetUnitName("player", true)
        C_Item.GetItemInfo = function(id, ...)
            if id == 13368 then return nil, nil, cachedQuality end
            return getItem(id, ...)
        end
        local frame = RollGodEventFrame
        local event = frame:GetScript("OnEvent")
        local function chat(id, value, item, template, name)
            event(frame, "CHAT_MSG_LOOT", (template or LOOT_ROLL_ROLLED_NEED):format(id, value, item or rare, name or player))
        end
        local function final(id, win, mine, theirs, extra)
            local me = {playerName = player, state = 0, isSelf = true, roll = mine, isWinner = win}
            local other = {playerName = "Rival Test", state = 0, isSelf = false, roll = theirs, isWinner = not win}
            local rolls = {me, other}
            if extra then rolls[3] = {playerName = "Third Test", state = 0, isSelf = false, roll = 100} end
            drop = {lootListKey = id, rollInfos = rolls, winner = win and me or other, itemHyperlink = rare}
            event(frame, "LOOT_HISTORY_UPDATE_DROP", 1, id)
        end
        local function drain()
            while #timers > 0 do table.remove(timers, 1)() end
        end
        local function hidden()
            assert(not RollGodCelebrationBanner or not RollGodCelebrationBanner:IsShown())
        end
        local function shown(title)
            local f = RollGodCelebrationBanner
            assert(f and f:IsShown() and not f.preview, "Missing live banner: " .. title)
            assertEquals(title, f.title:GetText())
            return f
        end

        event(frame, "CHAT_MSG_SYSTEM", RANDOM_ROLL_RESULT:format(player, 1, 1, 100))
        chat(6001, 100, rare, LOOT_ROLL_ROLLED_GREED)
        chat(6002, 1, rare, LOOT_ROLL_ROLLED_NEED, "Someone Else")
        chat(6003, 1, (rare:gsub("IQ3", "IQ2")))
        chat(6004, 1, plain)
        drain()
        hidden()
        assertEquals(0, #messages)

        chat(6005, 1)
        local f = shown("YOU DIED")
        assertEquals(1, #messages)
        assert(messages[1]:find("YOU DIED — " .. player .. " rolled 1 on Need for ", 1, true), messages[1])
        assert(messages[1]:find(rare:match("|H.+"), 1, true), messages[1])
        assertEquals("item:13368::::::::60:1486::1:::::::", f.itemButton.itemRef)
        chat(6006, 1, (rare:gsub("IQ3", "IQ4"))) -- same item, distinct loot handles
        assertEquals(0, f.elapsed)
        f:Hide()
        drain()
        shown("YOU DIED"):Hide()
        final(6005, false, 1, 43)
        chat(6005, 1)
        hidden()

        chat(6007, 100)
        hidden()
        final(6007, true, 100, 100, true)
        f = shown("3-WAY TIE AT 100")
        assertEquals("Rival Test", f.rightName:GetText())
        f:GetScript("OnUpdate")(f, 1.2)
        shown("NO SWEAT"):Hide()
        drain()
        final(6007, true, 100, 100, true)
        hidden()
        assertEquals(3, #messages)
        assert(messages[3]:find("won a 3-way Need tie at 100", 1, true))
        local replayText, replayLink = messages[3]:match("(|H(addon:RollGod:celebration:%d+)|h%[Replay%]|h)")
        assert(replayLink, messages[3])
        SetItemRef(replayLink, replayText, "LeftButton", DEFAULT_CHAT_FRAME)
        f = shown("3-WAY TIE AT 100")
        assertEquals("Rival Test", f.rightName:GetText())
        f:Hide()
        assertEquals(3, #messages)

        final(6008, false, 100, 100)
        f = shown("100 VS 100")
        chat(6008, 100)
        f:GetScript("OnUpdate")(f, 1.2)
        shown("NOT GOOD ENOUGH"):Hide()
        hidden()
        assertEquals(4, #messages)
        assert(messages[4]:find("lost a Need tie at 100", 1, true))

        chat(6009, 100, plain)
        cachedQuality = 3
        drain()
        shown("NOT EVEN CLOSE"):Hide()
        final(6009, true, 100, 100)
        hidden()
        chat(0, 100)
        shown("NOT EVEN CLOSE"):Hide()

        assertEquals(6, #messages)
        RollGodDB.celebrations = false
        chat(6010, 1)
        SetItemRef(replayLink, replayText, "LeftButton", DEFAULT_CHAT_FRAME)
        hidden()
        assertEquals(6, #messages)
        local _, record = next(RollGodDB.records)
        assertEquals(11, record.revision)
        assertEquals(1, record.totals.Greed.count)
    end)
    if RollGodCelebrationBanner then RollGodCelebrationBanner:Hide() end
    DEFAULT_CHAT_FRAME.AddMessage = addMessage
    RollGodDB, C_LootHistory, C_Timer.After, C_Item.GetItemInfo = db, lootHistory, after, getItem
    assert(ok, err)
end)
