local addon = {isPlayer = function(name) return name == "Me" end}
function issecretvalue() return false end
for _, file in ipairs({"src/data/Storage", "src/data/Stats", "src/rolls/RollOff", "src/integrations/Gargul", "src/guild/EpicLoot"}) do
    assert(loadfile(file .. ".lua"))("RollGod", addon)
end

local item = "|cnIQ4:|Hitem:278297|h[Thundercrest Pauldrons]|h|r"
local roll = {1000, 3, 14, 1, 0, 11}
local record = {history = {roll}}
local run = {key = "guild", id = 11, started = 900, ended = 1100, signature = "R2981.242"}
local cache = {}
local db = {records = {guild = record}, runs = {run}, sharing = false, epicLoot = {guild = cache}}
local mine = {player = "Me", time = 999, amount = 14, min = 1, max = 100}
local other = {player = "Other", time = 1001, amount = 93, min = 1, max = 99}
local award = {itemLink = item, timestamp = 1038, checksum = "12345678901234567890",
    awardedTo = "Me", Rolls = {mine, other}, SR = false}
mine.classification, other.classification = "MS", "OS"
local history = {award}
Gargul = {DB = {AwardHistory = history}, playerNamesMatch = function(_, a, b) return a == b end}
local function view(now) return addon.historyRollOffs(db, "guild", now or 1200)[roll] end

-- No sharing, no live association; a timestamped Gargul die still identifies the row.
assert(view().item == item and view().result == "win" and not view().sr)
local players, partial = addon.rollOffPlayers(roll, view())
assert(not partial and #players == 2)
assert(players[1][2] == "MS" and players[1][3] == 14 and players[1][4] == 3)
assert(players[2][2] == "OS" and players[2][3] == 93 and players[2][4] == 0)
roll.rollOff = {source = "Gargul", item = item, winner = "Me"}
assert(view().dice and not roll.rollOff.dice)
roll.rollOff = nil
assert(view(1200 + 8 * 86400).result == "win")
assert(not roll.rollOff and not roll[8] and roll[5] == 0 and not next(cache))
mine.time = 998
assert(not view())
mine.time = 999
mine.max = 99
assert(not view())
mine.max = 100
run.ended = 1037
assert(not view())
run.ended = 1100
record.history[2] = {999, 3, 14, 1, 0, 11}
assert(not view())
record.history[2] = nil
history[2] = {itemLink = item, timestamp = 1039, checksum = "22345678901234567890",
    awardedTo = "Me", Rolls = {mine}}
assert(not view())
history[2] = nil
other.max, award.awardedTo, award.SR = 100, "Other", true
assert(view().result == "loss" and view().winner == "Other" and view().sr)

-- A relayed copy of a local award cannot change or duplicate it.
local report = {award = "S", author = award.checksum, at = 1038, signature = run.signature,
    winning = 14, observed = {Me = {14, true}}, item = 278297}
cache.one = report
roll.rollOff = {source = "Gargul", item = item}
assert(view().result == "loss" and view().source == "Gargul history")
Gargul = nil
assert(view().result == "win" and view().source == "Guild Epic Loot" and view().sr)
assert(not roll.rollOff.winner and not roll.rollOff.contestedWin)
roll.rollOff = nil
-- No Gargul, no raid request. Match a named die in a recorded raid even
-- when the guild copy is received much later. Never rewrite the Manual row.
assert(view(1200 + 86400).inferred and view().id == 278297 and view().sr and view().result == "win")
assert(not roll.rollOff and not roll[8] and roll[5] == 0)
report.observed, report.winning = {Me = {14, false}, Other = {72, true}}, 72
assert(view().winner == "Other" and view().result == "loss")
report.dice, report.opponents = "001414", 3
players, partial = addon.rollOffPlayers(roll, view())
assert(partial and #players == 4 and players[1][1] == "Other" and players[1][4] == 2)
assert(players[2][4] == 1 and players[2][3] == 14)
assert(players[3][1] == "" and players[3][3] == 100 and players[4][3] == 14)
report.observed.Other = nil
players = addon.rollOffPlayers(roll, view())
assert(players[1][1] == "" and players[1][3] == 72 and players[1][4] == 2)
report.dice, report.opponents = nil, nil
report.observed, report.winning = {Me = {14, true}}, 14
for field, wrong in pairs({signature = "R2981.1", at = 998, award = "N", winning = 0,
    observed = {Other = {14, true}}}) do
    local old = report[field]
    report[field] = wrong
    assert(not view(), field)
    report[field] = old
end
report.observed.Me[1] = 15
assert(not view())
report.observed.Me[1] = 14
run.ended = 1037
assert(not view())
run.ended = 1200
report.at = 1120
assert(view().inferred)
report.at = 1121
assert(not view())
report.at = 1038
run.signature, report.signature = "D2981.242", "D2981.242"
assert(not view())
run.signature, report.signature = "R2981.242", "R2981.242"
cache.two = {award = "G", author = "22345678901234567890", at = 1040, signature = run.signature,
    winning = 14, observed = {Me = {14, true}}, item = 278298}
assert(not view())
cache.two = nil
record.history[2] = {1010, 3, 14, 1, 0, 11}
assert(not view() and not addon.historyRollOffs(db, "guild", 1200)[record.history[2]])
record.history[2].rollOff = {source = "Raid chat", item = item}
assert(not view() and addon.historyRollOffs(db, "guild", 1200)[record.history[2]].result == "win")
record.history[2] = nil
roll.rollOff = {source = "Raid chat", item = item}
for field, wrong in pairs({signature = "R2981.1", item = 1, at = 9999, award = "N", winning = 0,
    observed = {Other = {14, true}}}) do
    local old = report[field]
    report[field] = wrong
    assert(not view().result, field)
    report[field] = old
end
assert(view(1200 + 8 * 86400).result)
assert(not view(1200 + 14 * 86400).result)
roll.rollOff.winner = "Other"
assert(view().result == "loss" and not view().sr)
-- A private recap omits our own die rather than the winner's.
roll.rollOff.epic = {winning = 71, opponents = 3, dice = "717125", observed = {Other = {71, true}, Friend = {25, false}}}
players, partial = addon.rollOffPlayers(roll, view())
assert(partial and #players == 4 and players[1][1] == "Other" and players[1][3] == 71)
assert(players[3][1] == "" and players[3][3] == 71 and players[4][1] == "Friend")
print("Personal roll-off history, ambiguity and guild witness fallback passed")
