-- The rules can be read and used without even a test addon namespace.
assert(not CreateFrame and not RollGodDB)
local rules = dofile("src/guild/AwardRules.lua")
assert(#rules.titles == 2 and #rules.regular == 14 and #rules.stories == 11)

local seen = {}
for _, list in ipairs({rules.regular, rules.stories}) do
    for _, rule in ipairs(list) do
        assert(not seen[rule.id] and rules.byID[rule.id] == rule)
        seen[rule.id] = true
        for _, scope in ipairs({"today", "week", "all"}) do
            local tip = rules.tip(rule, scope)
            assert(#tip > 0 and not tip:find("%%"))
        end
    end
end

local champion = rules.byID.Need
local row = {Need = {count = 3, sum = 270}, Greed = {}}
assert(rules.score(champion, "today", row) == 90)
assert(not rules.score(champion, "week", row))
assert(not rules.score(champion, "all", row))
assert(rules.tip(champion, "today"):find("at least 3 Need rolls", 1, true))
assert(rules.tip(champion, "week"):find("at least 5 Need rolls", 1, true))

local balance = rules.byID.balance
row.Need = {count = 10, sum = 505}
assert(rules.score(balance, "week", row) == 10)
row.Need.sum = 506
assert(not rules.score(balance, "week", row))
assert(rules.tip(balance, "week"):find("50.5", 1, true))

local peasant = rules.byID.lootCursed
row.crown, row.wins, row.losses = {}, 10, 2
assert(not rules.score(peasant, "week", row))
row.losses = 3
assert(rules.score(peasant, "all", row) == 3)
assert(not rules.score(peasant, "week", row))
row.weeklyScore = {peasant=true, total=-51}
assert(rules.score(peasant, "week", row) == 51)
assert(rules.tip(peasant, "week"):find("at least 5", 1, true))

print("Standalone guild award catalog checks passed")
