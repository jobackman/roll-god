test("loads on WoW Forever", function()
    local _, _, _, interface = GetBuildInfo()
    assertEquals(16001, interface)
    assertEquals(2, RollGodDB.schemaVersion)
end)

test("registers /rollgod and leaves character data intact", function()
    assertEquals("/rollgod", SLASH_ROLLGOD1)
    local db = RollGodDB
    A_Admin.FireEvent("ADDON_LOADED", "AnotherAddon")
    SlashCmdList.ROLLGOD("")
    assertEquals(db, RollGodDB)
end)

test("invalid commands print one usage line without chat escape sequences", function()
    for _, input in ipairs({ "typo", "top typo", "sync typo" }) do
        local previous, lines = print, {}
        print = function(line) lines[#lines + 1] = line end
        local ok, err = pcall(SlashCmdList.ROLLGOD, input)
        print = previous
        assert(ok, err)
        assertEquals(1, #lines)
        local usage = lines[1]:match("Usage: (.+)")
        assert(usage and not usage:find("|", 1, true), lines[1])
    end
end)
