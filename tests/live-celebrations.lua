test("accepted live Need rolls announce once, preserve tie outcomes, and replay locally", function()
    local db, lootHistory, after, getItem = RollGodDB, C_LootHistory, C_Timer.After, C_Item.GetItemInfo
    local addMessage, getTime = DEFAULT_CHAT_FRAME.AddMessage, GetTime
    local messages = {}
    DEFAULT_CHAT_FRAME.AddMessage = function(_, text) messages[#messages+1] = text end
    RollGodDB = {records = {}, sharing = false, celebrationSounds = false}
    local ok, err = pcall(function()
        local timers, outcomeTimers, drop, cachedQuality = {}, {}, nil, nil
        C_Timer.After = function(delay, fn)
            if delay == 180 then outcomeTimers[#outcomeTimers+1] = fn
            elseif delay == 1.25 or delay == 0 then timers[#timers+1] = fn else after(delay, fn) end
        end
        C_LootHistory = {GetSortedInfoForDrop = function() return drop end}
        local rare = "|cnIQ3:|Hitem:13368::::::::60:1486::1:::::::|h[Bonescraper]|h|r"
        local epic = rare:gsub("IQ3", "IQ4")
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
        local function final(id, win, mine, theirs, extra, item)
            local me = {playerName = player, state = 0, isSelf = true, roll = mine, isWinner = win}
            local other = {playerName = "Rival Test", state = 0, isSelf = false, roll = theirs, isWinner = not win}
            local rolls = theirs and {me, other} or {me}
            if extra then rolls[3] = {playerName = "Third Test", state = 0, isSelf = false, roll = theirs} end
            drop = {lootListKey = id, rollInfos = rolls, winner = win and me or other, itemHyperlink = item or rare}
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

        chat(6017, 1, epic)
        final(6017, true, 1, nil, false, epic) -- solo before the fallback
        final(6018, true, 100) -- solo, history first
        drain()
        hidden()
        assertEquals(0, #messages)

        chat(6005, 1)
        drain()
        local f = shown("YOU DIED")
        assertEquals(1, #messages)
        assert(messages[1]:find("YOU DIED — " .. player .. " rolled 1 on Need for ", 1, true), messages[1])
        assert(messages[1]:find(rare:match("|H.+"), 1, true), messages[1])
        assertEquals("item:13368::::::::60:1486::1:::::::", f.itemButton.itemRef)
        chat(6006, 1, epic) -- same item, distinct loot handles
        drain()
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
        cachedQuality = nil
        chat(6011, 99, epic)
        drain()
        hidden()
        local rolledAt = getTime()
        GetTime = function() return rolledAt + 30 end
        final(6011, true, 99, 99, true, plain) -- delayed outcome with quality known only from chat
        f = shown("3-WAY TIE AT 99")
        assertEquals("99", f.left.value:GetText())
        assertEquals("99", f.right.value:GetText())
        assert(f.subtitle:GetText():find("3 rolled 99", 1, true))
        f:GetScript("OnUpdate")(f, 1.2)
        shown("NO SWEAT")
        assert(f.subtitle:GetText():find("won a tie at 99", 1, true))
        f:Hide()
        local recap, link = messages[7]:match("(|H(addon:RollGod:celebration:%d+)|h%[Replay%]|h)")
        assert(messages[7]:find("won a 3-way Need tie at 99", 1, true) and link)
        SetItemRef(link, recap, "LeftButton", DEFAULT_CHAT_FRAME)
        shown("3-WAY TIE AT 99"):Hide()
        final(6011, true, 99, 99, true, epic)
        GetTime = getTime
        hidden()

        final(6012, false, 99, 99, false, epic)
        f = shown("99 VS 99")
        assertEquals("Rival Test", f.rightName:GetText())
        f:GetScript("OnUpdate")(f, 1.2)
        shown("NOT GOOD ENOUGH"):Hide()
        assert(messages[8]:find("lost a Need tie at 99", 1, true))

        final(6013, false, 98, 99, true, epic) -- others tied; we did not
        chat(6014, 99, epic)
        final(6014, true, 99, 98, false, epic) -- no tie
        chat(6015, 99, epic)
        for _, fn in ipairs(outcomeTimers) do fn() end
        final(6015, true, 99, 99, false, epic) -- expired, not a live celebration
        hidden()
        assertEquals(8, #messages)

        chat(6016, 1, epic)
        final(6016, false, 1, 1, false, epic)
        shown("1 VS 1"):Hide()
        drain()
        hidden()
        assertEquals(9, #messages)
        RollGodDB.celebrations = false
        chat(6010, 1)
        SetItemRef(replayLink, replayText, "LeftButton", DEFAULT_CHAT_FRAME)
        hidden()
        assertEquals(9, #messages)
        local _, record = next(RollGodDB.records)
        assertEquals(19, record.revision)
        assertEquals(1, record.totals.Greed.count)
    end)
    if RollGodCelebrationBanner then RollGodCelebrationBanner:Hide() end
    DEFAULT_CHAT_FRAME.AddMessage, GetTime = addMessage, getTime
    RollGodDB, C_LootHistory, C_Timer.After, C_Item.GetItemInfo = db, lootHistory, after, getItem
    assert(ok, err)
end)
