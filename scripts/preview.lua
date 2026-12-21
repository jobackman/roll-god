-- Injected with --exec-lua only, never loaded by RollGod.toc.
local now = math.floor(GetServerTime())
local roster = {GetUnitName("player", true), "Lucy On", "Thorgrim", "Sylvara", "Jaina", "Grimjaw"}
GetNumGuildMembers = function() return #roster end
GetGuildRosterInfo = function(i) return roster[i] end
local frame = RollGodEventFrame
local event = frame:GetScript("OnEvent")
event(frame, "GUILD_ROSTER_UPDATE")
local function seed(name, needs, needSum, greeds, greedSum)
    local counts = (":%d:%d:%d:%d:0:0"):format(needs, needSum, greeds, greedSum)
    local packet = ("S:%d:%d"):format(math.floor(now / 86400), needs + greeds) .. counts:rep(2) .. (":0"):rep(6)
    event(frame, "CHAT_MSG_ADDON", "RollGod2", packet, "GUILD", name)
end
seed("Lucy On", 21, 1428, 26, 1690)
seed("Thorgrim", 13, 936, 29, 1305)
seed("Sylvara", 33, 1617, 17, 1241)
seed("Jaina", 24, 1361, 12, 584)
seed("Grimjaw", 6, 431, 3, 137)
for i, value in ipairs({1, 55, 24, 45, 80, 100, 91, 87, 100, 54, 28, 71, 35, 18, 12, 93, 2, 65, 75}) do
    event(frame, "CHAT_MSG_LOOT", LOOT_ROLL_ROLLED_NEED:format(500+i, value, "[Test Sword]", YOU))
end
SlashCmdList.ROLLGOD("")
