-- Run from the repository root: lua5.1 scripts/simulate-scores.lua [weeks] [seed] [loss percent]
local addon = {}
for _, file in ipairs({"src/data/Storage.lua", "src/data/Stats.lua", "src/guild/WeeklyScore.lua"}) do
    assert(loadfile(file))("RollGod", addon)
end
local weeks, seed = tonumber(arg[1] or 10000), tonumber(arg[2] or 42)
assert(weeks and weeks >= 1 and weeks%1 == 0, "weeks must be a positive integer")
assert(seed and seed >= 1 and seed < 2147483647 and seed%1 == 0, "invalid seed")
if arg[3] then
    local loss = tonumber(arg[3])
    assert(loss and loss >= 0 and loss <= 100, "loss percent must be 0..100")
    addon.weeklyRules.loss = loss/100
end
-- Stable across Lua runtimes. Use the same seed to compare rule changes.
local function random(n)
    seed = seed * 16807 % 2147483647
    return 1 + math.floor(seed*n/2147483647)
end

local scenarios = {
    {name="Leveling",       quality=3, level=35, rolls=10, field=3},
    {name="Leveling busy",  quality=3, level=35, rolls=30, field=3},
    {name="Dungeon",        quality=3, level=60, rolls=10, field=3},
    {name="Raid duel",      quality=4, level=80, rolls=10, field=2},
    {name="Raid group",     quality=4, level=80, rolls=10, field=5},
    {name="Raid crowded",   quality=4, level=80, rolls=10, field=15},
    {name="Raid + solo",    quality=4, level=80, rolls=10, field=5, solo=2},
}
local now = 21004*86400 + 100
for _, p in ipairs(scenarios) do
    p.totals, p.sum, p.crowns, p.curses, p.negative = {}, 0, 0, 0, 0
    p.record = {history={}}
    for i = 1, p.rolls+(p.solo or 0) do
        local solo = i > p.rolls
        addon.appendRoll(p.record, {kind="Need", at=now, handle=i, value=50,
            item=("|cnIQ%d:|Hitem:30000|h[Test]|h|r"):format(p.quality), itemLevel=p.level,
            instance="Test", instanceType=p.quality == 3 and "party" or "raid",
            outcome=solo and "solo" or "win", competitors=solo and 1 or p.field,
            players=solo and {{"Me",0,50,3}} or nil})
    end
end

local function play(p)
    for i = 1, p.rolls do
        -- Outcome and dice must be correlated. Break a tie at the top uniformly.
        local mine, best, ties = random(100), 0, 0
        for j = 2, p.field do
            local die = random(100)
            if die > best then best = die end
            if die == mine then ties = ties+1 end
        end
        local win = mine > best or (mine == best and random(ties+1) == 1)
        local row = p.record.history[i]
        row[3] = mine
        addon.setResult(row, {handle=i, outcome=win and "win" or "loss", competitors=p.field})
    end
    local s = addon.weeklyScoreComponents(p.record, now)
    assert(s.count == p.rolls and s.soloRaid == (p.solo or 0), "scenario unexpectedly filtered")
    return addon.weeklyScore(s)
end

print(("%d synthetic weeks, seed %d, loss %.1f%%; one independent player per scenario, ties shared"):format(
    weeks, seed, addon.weeklyRules.loss*100))
for week = 1, weeks do
    local rows = {}
    for i, p in ipairs(scenarios) do
        local score = play(p)
        rows[i] = {weeklyScore=score}
        p.totals[week], p.sum = score.total, p.sum+score.total
        if score.total < 0 then p.negative = p.negative+1 end
    end
    for i, entry in ipairs(addon.weeklyScoreRows(rows)) do
        local p = scenarios[i]
        if entry.crown then p.crowns = p.crowns+1 end
        if entry.peasant then p.curses = p.curses+1 end
    end
end
print("Scenario        iLvl Rolls Field   Mean    P10    P50    P90    Neg%   God% Cursed%")
for _, p in ipairs(scenarios) do
    table.sort(p.totals)
    local function quantile(q) return p.totals[math.ceil(weeks*q)]/10 end
    print(("%-15s %4d %5d %5d %6.1f %6.1f %6.1f %6.1f %6.1f%% %5.1f%% %6.1f%%"):format(
        p.name, p.level, p.rolls, p.field, p.sum/weeks/10, quantile(.1), quantile(.5), quantile(.9),
        100*p.negative/weeks, 100*p.crowns/weeks, 100*p.curses/weeks))
end
