local player = GetUnitName("player", true)
local item = "|Hitem:123|h[Test Sword]|h"

local function status()
    local previous, output = print
    print = function(line) output = line end
    local ok, err = pcall(SlashCmdList.ROLLGOD, "session")
    print = previous
    assert(ok, err)
    return tonumber(output:match("session: (%d+)")), output
end

local function check(event, message, expected)
    local before = status()
    -- Target our listener only: the simulator lacks Blizzard's Discord chat enums.
    assert(RollGodEventFrame:IsEventRegistered(event))
    RollGodEventFrame:GetScript("OnEvent")(RollGodEventFrame, event, message)
    local after, output = status()
    assertEquals(before + (expected and 1 or 0), after)
    if expected then assert(output:find(expected, 1, true), output) end
end

test("skips protected chat and still captures readable rolls", function()
    local original = issecretvalue
    local system = RANDOM_ROLL_RESULT:format(player, 37, 1, 100)
    local loot = LOOT_ROLL_ROLLED_NEED:format(991, 37, item, player)
    issecretvalue = function(value)
        return value == system or value == loot or original(value)
    end
    local ok, err = pcall(function()
        check("CHAT_MSG_SYSTEM", system)
        check("CHAT_MSG_LOOT", loot)
        check("CHAT_MSG_SYSTEM", RANDOM_ROLL_RESULT:format(player, 38, 1, 100), "Manual 38")
    end)
    issecretvalue = original
    assert(ok, err)
end)

test("manual rolls require local player and exact 1-100 bounds", function()
    local function roll(name, value, low, high, expected)
        check("CHAT_MSG_SYSTEM", RANDOM_ROLL_RESULT:format(name, value, low, high), expected)
    end
    roll(player, 1, 1, 100, "Manual 1")
    roll(player, 100, 1, 100, "Manual 100")
    roll(player, 100, 1, 100, "Manual 100")
    roll(player, 20, 0, 100)
    roll(player, 20, 1, 99)
    roll(player, 101, 1, 100)
    roll("SomeoneElse", 20, 1, 100)
    roll(player .. "-OtherRealm", 20, 1, 100)
end)

test("matches the full Forever name for system and loot rolls", function()
    local original = UnitName
    UnitName = function(unit)
        if unit == "player" then return "Lucy", "On" end
        return original(unit)
    end
    local ok, err = pcall(function()
        check("CHAT_MSG_SYSTEM", "Lucy On rolls 88 (1-100)", "Manual 88")
        check("CHAT_MSG_SYSTEM", "Lucy Off rolls 29 (1-100)")
        check("CHAT_MSG_SYSTEM", "Lucy rolls 99 (1-100)")
        check("CHAT_MSG_LOOT", LOOT_ROLL_ROLLED_NEED:format(31, 61, item, "Lucy On"), "Need 61")
    end)
    UnitName = original
    assert(ok, err)
end)

test("loot results count once per history ID, not per item or value", function()
    local function loot(id, who, expected)
        check("CHAT_MSG_LOOT", LOOT_ROLL_ROLLED_NEED:format(id, 42, item, who), expected)
    end
    loot(15, "SomeoneElse")
    loot(15, player, "Need 42 for " .. item)
    loot(15, player)
    loot(16, YOU, "Need 42 for " .. item)
    check("CHAT_MSG_LOOT", LOOT_ROLL_ROLLED_GREED:format(17, 7, item, player), "Greed 7")
    check("CHAT_MSG_LOOT", LOOT_ROLL_ROLLED_NEED_ROLE_BONUS:format(83, item, player), "Need 83")
end)

test("choices and winner announcements are not additional results", function()
    check("CHAT_MSG_LOOT", LOOT_ROLL_NEED_SELF:format(20, item))
    check("CHAT_MSG_LOOT", LOOT_ROLL_YOU_WON_NO_SPAM_NEED:format(20, 93, item))
    check("CHAT_MSG_LOOT", LOOT_ROLL_ROLLED_GREED:format(21, 0, item, player))
end)
