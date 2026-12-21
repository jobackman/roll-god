test("dungeon recap, reset and manual controls work through Forever events", function()
    local saved, instance, inInstance, output = RollGodDB, GetInstanceInfo, IsInInstance, print
    local lines, inside = {}, true
    RollGodDB = { records = {}, sharing = false }
    IsInInstance = function() return inside, inside and "party" or "none" end
    GetInstanceInfo = function()
        if inside then return "Stratholme", "party", 1, "Normal", 5, false, false, 329 end
        return "", "none", 0, "", 0, false, false, 0
    end
    print = function(line) lines[#lines + 1] = line end
    local ok, err = pcall(function()
        local frame = RollGodEventFrame
        local event = frame:GetScript("OnEvent")
        local command = SlashCmdList.ROLLGOD
        event(frame, "PLAYER_ENTERING_WORLD")
        event(frame, "CHAT_MSG_LOOT", LOOT_ROLL_ROLLED_NEED:format(551, 100, "[Sword]", YOU))
        event(frame, "CHAT_MSG_LOOT", LOOT_ROLL_ROLLED_GREED:format(552, 3, "[Bow]", YOU))
        command("run")
        local recap = table.concat(lines, "\n")
        assert(recap:find("Stratholme", 1, true) and recap:find("Best loot roll: 100 Need [Sword]", 1, true), recap)
        assert(recap:find("Worst loot roll: 3 Greed [Bow]", 1, true), recap)
        inside = false
        event(frame, "ZONE_CHANGED_NEW_AREA")
        event(frame, "CHAT_MSG_SYSTEM", INSTANCE_RESET_SUCCESS:format("Stratholme"))
        inside = true
        event(frame, "PLAYER_ENTERING_WORLD")
        assertEquals(2, #RollGodDB.runs)
        command("run end")
        command("runs")
        assertEquals(2, #RollGodDB.runs)
        command("run start")
        command("run 3")
        assertEquals(3, #RollGodDB.runs)
        assertEquals(2, RollGodDB.runs[3].totals.Loot.count)
    end)
    RollGodDB, GetInstanceInfo, IsInInstance, print = saved, instance, inInstance, output
    assert(ok, err)
end)

test("portal entry and reload wait for confirmed raid info without splitting a visit", function()
    local saved, instance, inInstance = RollGodDB, GetInstanceInfo, IsInInstance
    local inside, map, difficulty = false, 249, 9
    RollGodDB = { records = {}, sharing = false }
    IsInInstance = function() return inside, inside and "raid" or "none" end
    GetInstanceInfo = function()
        return "Onyxia's Lair", "raid", difficulty, difficulty == 9 and "40 Player" or "", 40, false, false, map
    end
    local ok, err = pcall(function()
        local frame = RollGodEventFrame
        local event = frame:GetScript("OnEvent")
        event(frame, "ZONE_CHANGED_NEW_AREA") -- raid metadata alone is not portal entry
        assertEquals(0, #(RollGodDB.runs or {}))

        inside, difficulty = true, 0
        event(frame, "PLAYER_ENTERING_WORLD")
        assertEquals(0, #(RollGodDB.runs or {}))
        difficulty, map = 9, 0
        event(frame, "ZONE_CHANGED_NEW_AREA")
        assertEquals(0, #(RollGodDB.runs or {}))

        map = 249
        event(frame, "ZONE_CHANGED_NEW_AREA")
        local run = RollGodDB.runs[1]
        assertEquals("R249.9", run.signature)
        difficulty = 0
        event(frame, "PLAYER_ENTERING_WORLD", false, true)
        assert(not run.ended and not run.outside)
        difficulty = 9
        event(frame, "ZONE_CHANGED_NEW_AREA")
        assertEquals(1, #RollGodDB.runs)
        assertEquals(run, RollGodDB.runs[1])
    end)
    RollGodDB, GetInstanceInfo, IsInInstance = saved, instance, inInstance
    assert(ok, err)
end)
