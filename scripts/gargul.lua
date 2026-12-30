-- Loaded only by test-gargul.sh. Supply the missing server inputs, not GL.* events.
test("Gargul awards reach the SR trace, Guild Epic Loot and roll celebrations", function()
    local gl = assert(Gargul, "Gargul did not load")
    local link = "|cffa335ee|Hitem:28830::::::::60:::::::::|h[Dragonspine Trophy]|h|r"
    local cmd = SlashCmdList.ROLLGOD
    local me = GetUnitName("player", true)
    RollGodDB.celebrationSounds = false
    local function hidden()
        local f = RollGodCelebrationBanner
        assert(not f or not f:IsShown(), "Unexpected celebration: " .. tostring(f and f.title:GetText()))
    end
    local function banner(title)
        local f = RollGodCelebrationBanner
        assert(f and f:IsShown(), "Missing celebration: " .. title)
        assertEquals(title, f.title:GetText())
        assertEquals("ROLL GOD  /  ROLL-OFF", f.badge:GetText())
        return f
    end
    IsInInstance = function() return true, "raid" end
    GetInstanceInfo = function() return "Gruul's Lair", "raid", 9, "40 Player", 40, 0, false, 565 end
    local key = GetRealmName() .. ":" .. GetGuildInfo("player")
    local function epic(item)
        for _, report in pairs(RollGodDB.epicLoot and RollGodDB.epicLoot[key] or {}) do
            if report.item == item and not report.award then return report end
        end
    end
    cmd("trace sr")
    local rows = RollGodTraceDB.events
    assertEquals(4, #rows[1].listeners)

    -- No item server or raid roster. Simulate a cold item cache and a member
    -- receiving a decoded start message. Disable the interactive roll popup.
    local getItem = C_Item.GetItemInfo
    C_Item.GetItemInfo = function(id, ...)
        if id == tonumber(link:match("|Hitem:(%d+)")) then return end
        return getItem(id, ...)
    end
    gl.hydrateItemLink = function(_, _, callback) callback(link) end
    gl.onItemLoadDo = function(_, _, callback)
        callback({id = tonumber(link:match("|Hitem:(%d+)")), link = link, name = "Test item", icon = 134400})
    end
    gl.User.groupMembers = function()
        return {{name = "Bob", fqn = "Bob", class = "warrior"},
                {name = me, fqn = me, class = "mage"}}
    end
    gl.Settings:set("Rolling.showRollOffWindow", false)
    gl.RollOff:start({
        Sender = {id = "master", fqn = "Master", isSelf = false},
        content = {item = link, time = 20, SupportedRolls = {{"SR", 1, 100}}},
    })
    assertEquals("GL.ROLLOFF_STARTED", rows[2].event)
    assertEquals(link, rows[2].item)
    assertEquals(20, rows[2].duration)

    local function roll(name, amount)
        local text = RANDOM_ROLL_RESULT:format(name, amount, 1, 100)
        RollGodTraceFrame:GetScript("OnEvent")(RollGodTraceFrame, "CHAT_MSG_SYSTEM", text)
        gl.Events:fire("CHAT_MSG_SYSTEM", text)
        RollGodEventFrame:GetScript("OnEvent")(RollGodEventFrame, "CHAT_MSG_SYSTEM", text)
    end
    roll("Bob", 20) -- Awarded to Bob despite the reporter rolling higher.
    roll(me, 42)
    for i = 3, 5, 2 do
        local raw, accepted = rows[i], rows[i+1]
        assertEquals("CHAT_MSG_SYSTEM", raw.event)
        assertEquals("GL.ROLLOFF_ROLL_ACCEPTED", accepted.event)
        assertEquals(link, accepted.item)
        assertEquals(raw.player, accepted.player)
        assertEquals(raw.value, accepted.value)
        assertEquals(raw.low, accepted.low)
        assertEquals(raw.high, accepted.high)
    end
    -- Visible system text alone does not mean Gargul accepted the roll.
    roll("Outsider", 99)
    assertEquals(7, #rows)
    assertEquals("Outsider", rows[7].player)
    gl.RollOff:stop()
    assertEquals("GL.ROLLOFF_STOPPED", rows[8].event)
    local _, record = next(RollGodDB.records)
    assertEquals(1, #record.history)
    local association = assert(record.history[1].rollOff, "no local association for " .. me)
    assertEquals("Gargul", association.source)
    assertEquals(link, association.item)
    assert(not association.winner and not epic(28830))
    gl.AwardedLoot:addWinner({winner = "Bob", itemLink = link, announce = false,
        Rolls = gl.RollOff.CurrentRollOff.Rolls,
        broadcast = false, automaticallyAwarded = true})
    assertEquals("GL.ITEM_AWARDED", rows[9].event)
    assertEquals(link, rows[9].item)
    assert(gl:playerNamesMatch(rows[9].winner, "Bob"))
    assertEquals("Bob", association.winner)
    assertEquals(2, association.crown) -- confirmed loss
    assert(not association.contestedWin)
    local loss = assert(epic(28830))
    assert(loss.rollOff and not loss.won and loss.value == 42 and loss.winning == 20)
    assertEquals(1, loss.opponents)
    assertEquals("20", loss.dice) -- Outsider's visible but unaccepted 99 never enters the pool.
    hidden()
    cmd("trace off")

    -- Use a different drop: Gargul keeps the earlier dice on same-item rerolls.
    -- The production listener must work without the checkout tracer.
    link = "|cffa335ee|Hitem:28789::::::::60:::::::::|h[Eye of Magtheridon]|h|r"
    gl.RollOff:start({
        Sender = {id = "master", fqn = "Master", isSelf = false},
        content = {item = link, time = 20, SupportedRolls = {{"SR", 1, 100}}},
    })
    roll(me, 100)
    gl.RollOff:stop()
    hidden() -- even an accepted 100 waits for its award
    assertEquals(9, #rows)
    assertEquals(2, #record.history)
    assertEquals(link, record.history[2].rollOff.item)
    local later = record.history[2].rollOff
    assert(not later.winner and not later.crown and not later.contestedWin)
    gl.AwardedLoot:addWinner({winner = me, itemLink = link, announce = false,
        Rolls = gl.RollOff.CurrentRollOff.Rolls,
        broadcast = false, automaticallyAwarded = true})
    assertEquals(me, later.winner)
    assertEquals(1, later.crown) -- confirmed solo win
    assert(not later.contestedWin)
    local win = assert(epic(28789))
    assert(win.rollOff and win.won and win.value == 100 and win.winning == 100 and win.opponents == 0)
    hidden() -- confirmed solo 100s don't trigger live celebrations

    local function awardDrop(item, mine, bob, winner)
        link = item
        gl.RollOff:start({
            Sender = {id = "master", fqn = "Master", isSelf = false},
            content = {item = link, time = 20, SupportedRolls = {{"SR", 1, 100}}},
        })
        roll("Bob", bob)
        roll(me, mine)
        gl.RollOff:stop()
        hidden()
        local award = {winner = winner, itemLink = link, announce = false,
            Rolls = gl.RollOff.CurrentRollOff.Rolls, broadcast = false, automaticallyAwarded = true}
        assertEquals(2, #award.Rolls)
        local linked = assert(record.history[#record.history].rollOff, "Roll not associated: " .. item)
        assert(gl.AwardedLoot:addWinner(award), "Gargul rejected fixture award: " .. item)
        assert(linked.winner, "Award not matched: " .. item)
        return award
    end
    local tie = awardDrop("|cffa335ee|Hitem:28800::::::::60:::::::::|h[Hammer of the Naaru]|h|r", 99, 99, "Bob")
    local f = banner("99 VS 99")
    assertEquals("Bob", f.rightName:GetText())
    f:GetScript("OnUpdate")(f, 1.2)
    banner("NOT GOOD ENOUGH"):Hide()
    gl.Events:fire("GL.ITEM_AWARDED", {itemLink = tie.itemLink, awardedTo = "Bob", Rolls = tie.Rolls})
    hidden() -- duplicate award does not replay the banner
    awardDrop("|cffa335ee|Hitem:28802::::::::60:::::::::|h[Bloodmaw Magus-Blade]|h|r", 1, 73, "Bob")
    banner("YOU DIED"):Hide()
    awardDrop("|cffa335ee|Hitem:28795::::::::60:::::::::|h[Bladespire Warbands]|h|r", 100, 70, me)
    assert(record.history[#record.history].rollOff.contestedWin)
    banner("NOT EVEN CLOSE"):Hide()
    roll(me, 100) -- raw, unassociated /roll
    hidden()
    assertEquals(6, record.totals.Manual.count)
    -- Exercise the real remote award receiver. No local roll, no local history
    -- row, no synthetic GL event and no requirement that the winner rolled.
    local function awards()
        local result = {}
        for _, r in pairs(RollGodDB.epicLoot[key]) do
            if r.serial == 0 then result[r.author] = r end
        end
        return result
    end
    local localAwards = awards()
    for checksum, entry in pairs(gl.DB.AwardHistory) do
        assert(localAwards[checksum], "missing local Gargul award " .. tostring(checksum))
    end
    link = "|cffa335ee|Hitem:28804::::::::60:::::::::|h[Collar of Cho'gall]|h|r"
    local remote = {checksum = "11111111112222222222", timestamp = math.floor(GetServerTime()),
        itemLink = gl:dehydrateItemLink(link), awardedTo = me, SR = true}
    gl.AwardedLoot:receiveAwardedItem(remote, {fqn = "Master", isSelf = false})
    local passive = assert(awards()[remote.checksum], "missing remote award")
    assert(passive.item == 28804 and passive.value == 0 and passive.award == "S")
    assertEquals(6, record.totals.Manual.count)
    hidden()
    C_Item.GetItemInfo = getItem
end)
