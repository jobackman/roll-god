test("loads on WoW Forever", function()
    local _, _, _, interface = GetBuildInfo()
    assertEquals(16001, interface)
    assertEquals(1, RollGodDB.schemaVersion)
end)

test("registers /rollgod and leaves character data intact", function()
    assertEquals("/rollgod", SLASH_ROLLGOD1)
    local db = RollGodDB
    A_Admin.FireEvent("ADDON_LOADED", "AnotherAddon")
    SlashCmdList.ROLLGOD("")
    assertEquals(db, RollGodDB)
end)
