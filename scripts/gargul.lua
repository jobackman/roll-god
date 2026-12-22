-- Loaded only by test-gargul.sh. Supply the missing server inputs, not GL.* events.
test("Gargul roll-off and award reach the SR trace and Guild Epic Loot", function()
    local gl = assert(Gargul, "Gargul did not load")
    local link = "|cffa335ee|Hitem:28830::::::::60:::::::::|h[Dragonspine Trophy]|h|r"
    local cmd = SlashCmdList.ROLLGOD
    local me = GetUnitName("player", true)
    IsInInstance = function() return true, "raid" end
    GetInstanceInfo = function() return "Gruul's Lair", "raid", 9, "40 Player", 40, 0, false, 565 end
    local key = GetRealmName() .. ":" .. GetGuildInfo("player")
    local function epic(item)
        for _, report in pairs(RollGodDB.epicLoot and RollGodDB.epicLoot[key] or {}) do
            if report.item == item then return report end
        end
    end
    cmd("trace sr")
    local rows = RollGodTraceDB.events
    assertEquals(4, #rows[1].listeners)

    -- No item server or raid roster. Simulate a member receiving a decoded
    -- start message from another player. Disable the interactive roll popup.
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
    local loss = assert(epic(28830))
    assert(loss.rollOff and not loss.won and loss.value == 42 and loss.winning == 20)
    assertEquals(1, loss.opponents)
    assertEquals("20", loss.dice) -- Outsider's visible but unaccepted 99 never enters the pool.
    cmd("trace off")

    -- Use a different drop: Gargul keeps the earlier dice on same-item rerolls.
    -- The production listener must work without the checkout tracer.
    link = "|cffa335ee|Hitem:28789::::::::60:::::::::|h[Eye of Magtheridon]|h|r"
    gl.RollOff:start({
        Sender = {id = "master", fqn = "Master", isSelf = false},
        content = {item = link, time = 20, SupportedRolls = {{"SR", 1, 100}}},
    })
    roll(me, 12)
    gl.RollOff:stop()
    assertEquals(9, #rows)
    assertEquals(2, #record.history)
    assertEquals(link, record.history[2].rollOff.item)
    local later = record.history[2].rollOff
    assert(not later.winner and not later.crown)
    gl.AwardedLoot:addWinner({winner = me, itemLink = link, announce = false,
        Rolls = gl.RollOff.CurrentRollOff.Rolls,
        broadcast = false, automaticallyAwarded = true})
    assertEquals(me, later.winner)
    assertEquals(1, later.crown) -- confirmed win
    local win = assert(epic(28789))
    assert(win.rollOff and win.won and win.value == 12 and win.winning == 12 and win.opponents == 0)
    assertEquals(2, record.totals.Manual.count)
end)
