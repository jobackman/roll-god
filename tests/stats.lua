test("persists manual results and reports scoped averages", function()
    local originalDB, originalPrint = RollGodDB, print
    RollGodDB = { schemaVersion = 2, records = {} }
    local lines = {}
    print = function(line) lines[#lines + 1] = line end
    local ok, err = pcall(function()
        local frame = RollGodEventFrame
        for _, value in ipairs({ 7, 62 }) do
            local message = RANDOM_ROLL_RESULT:format(GetUnitName("player", true), value, 1, 100)
            frame:GetScript("OnEvent")(frame, "CHAT_MSG_SYSTEM", message)
        end
        local _, record = next(RollGodDB.records)
        assertEquals(2, #record.history)
        assertEquals(62, record.history[2][3])
        assert(record.history[1][1] > 0 and record.places[record.history[1][4]])
        for _, cmd in ipairs({ "stats", "stats week", "stats today" }) do
            SlashCmdList.ROLLGOD(cmd)
            assert(lines[#lines]:find("Manual: 2 rolls, avg 34.5", 1, true), lines[#lines])
        end
    end)
    RollGodDB, print = originalDB, originalPrint
    assert(ok, err)
end)
