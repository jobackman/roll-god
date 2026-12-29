local addon = {isPlayer = function(name) return name == "Me" end}
function issecretvalue() return false end
for _, file in ipairs({"Storage", "RollOff", "Integrations/Gargul", "EpicLoot"}) do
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
local history = {award}
Gargul = {DB = {AwardHistory = history}, playerNamesMatch = function(_, a, b) return a == b end}
local function view(now) return addon.historyRollOffs(db, "guild", now or 1200)[roll] end

-- No sharing, no live association; a timestamped Gargul die still identifies the row.
assert(view().item == item and view().result == "win" and not view().sr)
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
assert(not view(1200 + 8 * 86400).result)
roll.rollOff.winner = "Other"
assert(view().result == "loss" and not view().sr)
print("Personal roll-off history, ambiguity and guild witness fallback passed")
