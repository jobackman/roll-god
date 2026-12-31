-- The guild award catalog. Load with dofile("src/guild/AwardRules.lua") in plain Lua;
-- WoW supplies the addon namespace as the second chunk argument.
local _, addon = ...
local catalog = {}
local art = "Interface\\AddOns\\RollGod\\media\\"
catalog.lootRollIcons = {
    Need = [[Interface\Buttons\UI-GroupLoot-Dice-Up]],
    Greed = [[Interface\Buttons\UI-GroupLoot-Coin-Up]],
}

-- A measure returns score, display detail, and (if different from the score)
-- the count to check against the minimum. No score means ineligible.
local function champion(kind)
    return {id = kind, title = kind .. " Champion", icon = catalog.lootRollIcons[kind],
        description = "Highest " .. kind .. " average", minimum = 5, todayMinimum = 3,
        requirement = "Highest average with at least %d " .. kind .. " rolls.",
        measure = function(row)
            local s = row[kind]
            if (s.count or 0) > 0 then
                local average = s.sum/s.count
                return average, ("%.1f avg  •  %d rolls"):format(average, s.count), s.count
            end
        end}
end

local function exactAverage(id, title, icon, minimum, target, description, requirement, detail)
    return {id = id, title = title, icon = icon, minimum = minimum, target = target,
        description = description, requirement = requirement,
        measure = function(row)
            local total = (row.Need.count or 0) + (row.Greed.count or 0)
            local sum = (row.Need.sum or 0) + (row.Greed.sum or 0)
            if sum == total*target then return total, detail:format(total, target) end
        end}
end

catalog.titles = {
    {id = "rollGod", title = "Roll God", icon = art .. "WeeklyCrown", minimum = 1,
        weeklyDescription = "Highest qualifying weekly score",
        weeklyTip = "Highest positive score with at least one scored contested win. Equal scores share the crown.",
        description = "Most Rare+ Need or roll-off wins",
        requirement = "Most confirmed, contested wins on Rare or better loot, from Need or verified 1–100 roll-offs. At least %d win required; equal win totals share the crown. Losses, Greed, solo rolls and ordinary /rolls do not count.",
        measure = function(row)
            local wins = row.wins or 0
            if row.crown then return wins, wins .. (wins == 1 and " confirmed win" or " confirmed wins") end
        end},
    {id = "lootCursed", title = "The Cursed", icon = art .. "WeeklyCurse", minimum = 3,
        weeklyDescription = "Lowest qualifying weekly score",
        weeklyTip = ("Lowest negative score with at least %d scored contests. Equal scores share the curse."):format(
            addon and addon.weeklyRules and addon.weeklyRules.cursedMinimum or 5),
        description = "Most contested Need losses on Rare+ loot",
        requirement = "Lose at least %d confirmed contested Need rolls on Rare or better loot. Most losses wins; equal loss totals share it. Wins don't cancel losses.",
        measure = function(row)
            if row.crown then return row.losses, row.losses .. " confirmed losses" end
        end},
}

catalog.regular = {
    catalog.titles[1], catalog.titles[2], champion("Need"), champion("Greed"),
    {id = 2, title = "King of Greens", category = "Uncommon", icon = "Interface\\Icons\\INV_Misc_Gem_Emerald_02", minimum = 2,
        description = "Most Uncommon items won",
        requirement = "Win at least %d Uncommon items on Need or Greed. Contested and uncontested wins both count. Most items wins.",
        measure = function(_, green) return green, green .. " Uncommon items won" end},
    {id = 3, title = "Blue Ribbon", category = "Rare", icon = "Interface\\Icons\\INV_Misc_Gem_Sapphire_02", minimum = 2,
        description = "Most contested Rare wins",
        requirement = "Win at least %d contested Need or Greed rolls for Rare loot. Uncontested wins don't count. Most wins takes the ribbon.",
        measure = function(_, _, blue) return blue, blue .. " contested Rare wins" end},
    {id = 4, title = "Epic Curse", category = "Epic", icon = "Interface\\Icons\\Spell_Shadow_CurseOfAchimonde", minimum = 2,
        description = "Most confirmed Epic Need losses",
        requirement = "Lose at least %d confirmed contested Need rolls for Epic loot. Most losses wins, regardless of the dice. Greed, unconfirmed rolls, and verified roll-offs do not count.",
        measure = function(row)
            local s = row.epicLosses
            if s and s[1] > 0 then return s[1], ("%d losses  •  %.1f avg on losses"):format(s[1], s[2]/s[1]) end
        end},
    {id = "goblin", title = "Loot Goblin", icon = "Interface\\Buttons\\Button-Backpack-Up", minimum = 2,
        description = "Most Need rolls", requirement = "Most Need rolls, with at least %d recorded.",
        measure = function(row)
            local n = row.Need.count or 0
            return n, n .. " Need rolls"
        end},
    {id = "greedOnly", title = "Greed Only", icon = 133785, minimum = 3,
        description = "Most Greed rolls without rolling Need",
        requirement = "Most Greed rolls among players with no recorded Need rolls. At least %d Greed rolls.",
        measure = function(row)
            local g = row.Greed.count or 0
            if (row.Need.count or 0) == 0 then return g, g .. " Greed rolls  •  No Need" end
        end},
    {id = "vendor", title = "Vendor Luck", icon = 133786, minimum = 2,
        description = "Biggest Greed lead over Need",
        requirement = "Largest positive gap between Greed and Need averages. At least %d rolls of each type.",
        measure = function(row)
            local n, g = row.Need.count or 0, row.Greed.count or 0
            if n > 0 and g > 0 then
                local gap = (row.Greed.sum*n - row.Need.sum*g)/(g*n)
                if gap > 0 then return gap, ("Greed avg +%.1f  •  %dG / %dN"):format(gap, g, n), math.min(n, g) end
            end
        end},
    exactAverage("perfect", "Perfect Dice", 135907, 2, 100, "Every loot roll was a 100",
        "At least %d recorded loot rolls, all %ds. Most qualifying rolls wins.", "%d natural %ds"),
    exactAverage("ones", "Dice on Strike", 136129, 2, 1, "Every loot roll was a 1",
        "At least %d recorded loot rolls, all %ds. Most qualifying rolls wins.", "%d natural %ds"),
    exactAverage("balance", "Perfectly Average", 237285, 10, 50.5, "Exact combined Need and Greed average of 50.5",
        "Across at least %d loot rolls, have an exact combined Need and Greed average of %s. Not rounded. Most qualifying rolls wins.", "50.5 avg  •  %d rolls"),
    {id = "twoHats", title = "Two Hats", icon = 133115, minimum = 3,
        description = "Equal Need and Greed counts",
        requirement = "Roll Need and Greed equally often, at least %d times each. Most rolls wins.",
        measure = function(row)
            local n, g = row.Need.count or 0, row.Greed.count or 0
            if n == g then return n, ("%d Need  •  %d Greed"):format(n, g) end
        end},
}

-- Flags and field positions are part of the T1/T2/T3/T4 guild wire formats.
catalog.stories = {
    {id = "storyCrowd", title = "Against the Crowd", icon = 132965, field = 2, minimum = 3,
        requirement = "Win a contested Need roll against at least %d other rollers. Most opponents on one win takes the award.",
        detail = "%d opponents on one win"},
    {id = "storyHot", title = "On a Heater", icon = 135907, field = 3, minimum = 2,
        requirement = "Longest run of confirmed contested Need wins, at least %d. An unresolved Need roll breaks the streak; solo Need and other roll types don't count.",
        detail = "%d consecutive wins"},
    {id = "storyCold", title = "The Dice Owe You", icon = "Interface\\Icons\\Spell_Frost_Frostbolt02", field = 4, minimum = 2,
        requirement = "Longest run of confirmed contested Need losses, at least %d. An unresolved Need roll breaks the streak; solo Need and other roll types don't count.",
        detail = "%d consecutive losses"},
    {id = "storyRobbed", title = "Robbed", icon = "Interface\\Icons\\INV_Misc_Bag_11", flag = 1, target = 95,
        requirement = "loses a confirmed contested Need roll with a %d or higher.",
        detail = "Lost with a %d or higher", exampleField = 5, example = "Lost with a %d"},
    {id = "storyTied", title = "Same Die, Different Fate", icon = 237285, flag = 2,
        requirement = "matches the winning die but loses a confirmed contested Need roll or a verified Rare+ 1–100 roll-off.",
        detail = "Matched the winning die and lost", exampleField = 6, example = "Tied at %d and lost"},
    {id = "storyShowdown", title = "Showdown Winner", icon = 132269, flag = 32,
        requirement = "wins a tie on Rare or better loot in a Need roll or verified 1–100 roll-off.",
        detail = "Won a tie", exampleField = 10, example = "Tied at %d and won"},
    {id = "storyOne", title = "Natural 1", icon = 136129, flag = 64,
        requirement = "rolls a 1 on Rare or better loot in a Need roll or verified 1–100 roll-off.",
        detail = "Rolled a natural 1"},
    {id = "storyHundred", title = "Natural 100", icon = 135907, flag = 128,
        requirement = "rolls a 100 on Rare or better loot in a Need roll or verified 1–100 roll-off.",
        detail = "Rolled a natural 100"},
    {id = "storyLowWin", title = "That'll Do", icon = 133786, flag = 4, target = 25,
        requirement = "wins a confirmed contested Need roll with a %d or lower.",
        detail = "Won with a %d or lower", exampleField = 7, example = "Won with a %d"},
    {id = "storyChase", title = "It's About Time", icon = 132281, flag = 8, target = 2,
        requirement = "wins a contested Need roll for an item after at least %d confirmed Need losses on it this week. An unresolved Need roll for that item or any earlier acquisition resets the chase.",
        detail = "Finally won a chased item", exampleField = 8, example = "Won it after %d losses"},
    {id = "storyRematch", title = "Revenge Roll", icon = 132221, flag = 16,
        requirement = "loses a contested Need roll, then wins their next contested Need roll against the player who beat them. An unresolved Need roll breaks the chain.",
        detail = "Beat the winner from the last contest", exampleField = 9, example = "Won the rematch with a %d"},
}

catalog.byID = {}
for _, rules in ipairs({catalog.regular, catalog.stories}) do
    for _, rule in ipairs(rules) do catalog.byID[rule.id] = rule end
end

function catalog.minimum(rule, scope)
    return scope == "today" and rule.todayMinimum or rule.minimum
end

function catalog.tip(rule, scope)
    if scope == "week" and rule.weeklyTip then return rule.weeklyTip end
    if rule.flag then
        local tip = rule.requirement:format(rule.target)
        return "Earned by everyone who " .. tip
    end
    return rule.requirement:format(catalog.minimum(rule, scope), rule.target)
end

function catalog.score(rule, scope, row, green, blue)
    if scope == "week" and rule.weeklyTip then
        local s = row.weeklyScore
        if s and rule.id == "rollGod" and s.crown then return s.total, row.scoreDetail end
        if s and rule.id == "lootCursed" and s.peasant then return -s.total, row.scoreDetail end
        return
    end
    local score, detail, count = rule.measure(row, green, blue)
    if score and (count or score) >= catalog.minimum(rule, scope) then return score, detail end
end

if type(addon) == "table" then addon.awardRules = catalog end
return catalog
