local _, addon = ...
local scopes = { "all", "week", "today" }
local kinds = { "Need", "Greed", "Manual" }

-- Native group loot button art, shared by roll trails, standings, and awards.
addon.lootRollIcons = {
    Need = [[Interface\Buttons\UI-GroupLoot-Dice-Up]],
    Greed = [[Interface\Buttons\UI-GroupLoot-Coin-Up]],
}

local function week(day)
    return day - (day + 3) % 7
end

-- RollGod2: H (hello + request) or S (snapshot), UTC day, revision,
-- then count/sum pairs by scope and kind. Never transmit names or history.
function addon.encode(db, key, now, hello)
    -- Revision tracks eligible rolls, never the number of unfiltered records.
    local fields = { hello and "H" or "S", math.floor(now / 86400), 0 }
    for _, scope in ipairs(scopes) do
        local stats = addon.stats(db, key, scope, now, true)
        for _, kind in ipairs(kinds) do
            local s = stats[kind]
            if scope == "all" and s then fields[3] = fields[3] + s.count end
            fields[#fields + 1] = s and s.count or 0
            fields[#fields + 1] = s and s.sum or 0
        end
    end
    return table.concat(fields, ":"), fields[3]
end

-- Independent optional companion to H/S. Older clients simply ignore it.
local qualities = {2, 3, 4}
local function qualityWins(stats)
    local green, blue = stats[2] or {}, stats[3] or {}
    return (green.wins or 0) + (green.solo or 0), blue.wins or 0
end

function addon.encodeQuality(db, key, now, revision)
    local day = math.floor(now / 86400)
    local fields, wins = {"A", day, revision}, {"W", day, revision}
    local any, anyWins = false, false
    for _, scope in ipairs(scopes) do
        local stats = addon.lootStats(db, db.records[key], scope, now, true).qualities
        for _, quality in ipairs(qualities) do
            local q = stats[quality]
            if q then any = true end
            fields[#fields+1] = q and q.count or 0
            fields[#fields+1] = q and q.sum or 0
        end
        local green, blue = qualityWins(stats)
        wins[#wins+1], wins[#wins+2] = green, blue
        anyWins = anyWins or green > 0 or blue > 0
    end
    if any then return table.concat(fields, ":"), anyWins and table.concat(wins, ":") or nil end
end

local function decodePairs(text, now, keys, pattern)
    if type(text) ~= "string" or #text > 220 or not text:match(pattern)
        or text:find("::") or text:sub(-1) == ":" then return end
    local numbers = {}
    for digits in text:gmatch("%d+") do
        if #digits > 10 then return end
        numbers[#numbers + 1] = tonumber(digits)
    end
    if #numbers ~= 2 + 2*#scopes*#keys or numbers[1] ~= math.floor(now / 86400) then return end
    local snapshot = { day = numbers[1], revision = numbers[2], received = now }
    local i, previous, total = 3, nil, 0
    for _, scope in ipairs(scopes) do
        local stats = {}
        for _, kind in ipairs(keys) do
            local count, sum = numbers[i], numbers[i + 1]
            i = i + 2
            if count > 10000000 or sum < count or sum > count * 100 then return end
            if previous then
                local diff = previous[kind].count - count
                local points = previous[kind].sum - sum
                if diff < 0 or points < diff or points > diff * 100 then return end
            else
                total = total + count
            end
            stats[kind] = { count = count, sum = sum }
        end
        snapshot[scope], previous = stats, stats
    end
    return snapshot, total
end

function addon.decode(text, now)
    local snapshot, total = decodePairs(text, now, kinds, "^[HS]:%d[%d:]*$")
    if not snapshot or total ~= snapshot.revision then return end
    return snapshot, text:sub(1, 1) == "H"
end

function addon.acceptQuality(peer, text, now)
    if not peer or peer.quality then return end
    local q = decodePairs(text, now, qualities, "^A:%d[%d:]*$")
    if not q or q.day ~= peer.day or q.revision ~= peer.revision then return end
    -- Unclassified loot must also be a possible set of rolls in each period.
    local packed, previous = {}
    for _, scope in ipairs(scopes) do
        local base = addon.peerStats(peer[scope])
        local n, sum = base.Need.count + base.Greed.count, base.Need.sum + base.Greed.sum
        local fields = {}
        for _, quality in ipairs(qualities) do
            local s = q[scope][quality]
            n, sum = n-s.count, sum-s.sum
            fields[#fields+1], fields[#fields+2] = s.count, s.sum
        end
        if n < 0 or sum < n or sum > n*100 then return end
        if previous then
            local count, points = previous[1]-n, previous[2]-sum
            if count < 0 or points < count or points > count*100 then return end
        end
        previous, packed[scope] = {n, sum}, fields
    end
    peer.quality = packed
    return true
end

-- Optional H/S companion: only count/sum of confirmed Epic Need losses.
-- An outcome can arrive after the numeric roll, at the same revision.
local epicKeys = {"Need"}
function addon.encodeEpicLosses(db, key, now, revision)
    local stats = addon.epicLossStats(db.records[key], now)
    if stats.all[1] == 0 then return end
    local fields = {"E", math.floor(now / 86400), revision}
    for _, scope in ipairs(scopes) do
        fields[#fields+1], fields[#fields+2] = stats[scope][1], stats[scope][2]
    end
    return table.concat(fields, ":")
end

function addon.acceptEpicLosses(peer, text, now)
    if not peer then return end
    local snapshot = decodePairs(text, now, epicKeys, "^E:%d[%d:]*$")
    if not snapshot or snapshot.day ~= peer.day or snapshot.revision ~= peer.revision
        or snapshot.all.Need.count == 0 then return end
    local packed, previous, changed = {}, nil, not peer.epicLosses
    for _, scope in ipairs(scopes) do
        local base, losses = addon.peerStats(peer[scope]).Need, snapshot[scope].Need
        local n, sum = base.count - losses.count, base.sum - losses.sum
        if n < 0 or sum < n or sum > n*100 then return end
        if previous then
            local count, points = previous[1]-n, previous[2]-sum
            if count < 0 or points < count or points > count*100 then return end
        end
        if peer.epicLosses then
            local old = peer.epicLosses[scope]
            local count, points = losses.count-old[1], losses.sum-old[2]
            if count < 0 or points < count or points > count*100 then return end
            if count > 0 then changed = true end
        end
        previous, packed[scope] = {n, sum}, {losses.count, losses.sum}
    end
    if not changed then return end
    peer.epicLosses = packed
    return true
end

-- Independent companion to H/S: confirmed wins/losses only. It can change
-- without a new numeric roll when an outcome arrives after the dice.
function addon.encodeCrown(db, key, now, revision)
    -- C2 is deliberately separate from C, which included lower rarities and roll-offs.
    local fields = {"C2", math.floor(now / 86400), revision}
    local crown = addon.crownStats(db.records[key], now)
    for _, scope in ipairs(scopes) do
        fields[#fields+1], fields[#fields+2] = crown[scope][1], crown[scope][2]
    end
    return table.concat(fields, ":"), crown.week
end

local function companionCounts(peer, text, now, tag)
    if not peer or #text > 100 or not text:match("^" .. tag .. ":%d[%d:]*$")
        or text:find("::") or text:sub(-1) == ":" then return end
    local numbers = {}
    for digits in text:sub(#tag+2):gmatch("%d+") do
        if #digits > 10 then return end
        numbers[#numbers+1] = tonumber(digits)
    end
    if #numbers ~= 8 or numbers[1] ~= math.floor(now / 86400)
        or numbers[1] ~= peer.day or numbers[2] ~= peer.revision then return end
    return numbers
end

-- Uncommon items won (including solo wins) and contested Rare wins. A late
-- outcome can update the counts without a new numeric or quality snapshot.
function addon.acceptQualityWins(peer, text, now)
    if not peer or not peer.quality then return end
    local numbers = companionCounts(peer, text, now, "W")
    if not numbers or numbers[3] + numbers[4] == 0 then return end
    local wins, previous, remaining, changed = {}, nil, nil, not peer.qualityWins
    for i, scope in ipairs(scopes) do
        local counts = {numbers[2*i+1], numbers[2*i+2]}
        local quality = peer.quality[scope]
        local rest = {quality[1] - counts[1], quality[3] - counts[2]}
        for j, count in ipairs(counts) do
            if rest[j] < 0 or previous and (count > previous[j] or rest[j] > remaining[j]) then return end
            if peer.qualityWins then
                local old = peer.qualityWins[scope][j]
                if count < old then return end
                if count > old then changed = true end
            end
        end
        wins[scope], previous, remaining = counts, counts, rest
    end
    if not changed then return end
    peer.qualityWins = wins
    return true
end

function addon.acceptCrown(peer, text, now)
    local numbers = companionCounts(peer, text, now, "C2")
    if not numbers then return end
    local crown, changed = {}, not peer.rareNeed
    local previousWins, previousLosses, previousRolls
    for i, scope in ipairs(scopes) do
        local wins, losses = numbers[2*i+1], numbers[2*i+2]
        local base = addon.peerStats(peer[scope])
        local rolls = base.Need.count
        if wins + losses > rolls then return end
        if previousWins and (wins > previousWins or losses > previousLosses
            or previousWins-wins + previousLosses-losses > previousRolls-rolls) then return end
        if peer.rareNeed then
            local old = peer.rareNeed[scope]
            if wins < old[1] or losses < old[2] then return end
            if wins ~= old[1] or losses ~= old[2] then changed = true end
        end
        previousWins, previousLosses, previousRolls = wins, losses, rolls
        crown[scope] = {wins, losses}
    end
    if not changed then return end
    peer.rareNeed = crown
    return true
end

addon.crownRule = "Most confirmed contested Need wins on Rare or better loot. At least one win to qualify; equal win totals share the crown. Losses, Greed, solo Need and manual roll-offs do not affect rank."

function addon.crownStatus(row)
    if not row.crown then return "No crown report" end
    if row.wins + row.losses == 0 then return "No confirmed eligible contests" end
    return ("%d %s  •  %d %s"):format(row.wins, row.wins == 1 and "win" or "wins",
        row.losses, row.losses == 1 and "loss" or "losses")
end

addon.rollPeasantMinimum = 3

local titleArt = "Interface\\AddOns\\RollGod\\media\\"
addon.guildTitles = {
    {id = "rollGod", title = "Roll God", icon = titleArt .. "WeeklyCrown",
        description = "Most contested Need wins on Rare+ loot", tip = addon.crownRule},
    {id = "lootCursed", title = "Roll Peasant", icon = titleArt .. "WeeklyCurse",
        description = "Most contested Need losses on Rare+ loot",
        tip = "Lose at least three confirmed contested Need rolls on Rare or better loot. Most losses wins; equal loss totals share it. Wins don't cancel losses. The dice owe you an apology."},
}

-- Guild awards use either recorded dice or confirmed outcomes, depending on the rule.
-- All rules are evaluated independently; a period can earn any subset.
function addon.guildAwards(rows, localQuality, scope)
    local today = scope == "today"
    local floors = {Need = today and 3 or 5, Greed = today and 3 or 5}
    local qualityWinFloor = 2
    local rules = {
        addon.guildTitles[1], addon.guildTitles[2],
        {id = "Need", title = "Need Champion", icon = addon.lootRollIcons.Need, description = "Highest Need average"},
        {id = "Greed", title = "Greed Champion", icon = addon.lootRollIcons.Greed, description = "Highest Greed average"},
        {id = 2, title = "King of Greens", category = "Uncommon", icon = "Interface\\Icons\\INV_Misc_Gem_Emerald_02", description = "Most Uncommon items won", tip = ("Win at least %d Uncommon items on Need or Greed. Contested and uncontested wins both count. Most items wins."):format(qualityWinFloor)},
        {id = 3, title = "Blue Ribbon", category = "Rare", icon = "Interface\\Icons\\INV_Misc_Gem_Sapphire_02", description = "Most contested Rare wins", tip = ("Win at least %d contested Need or Greed rolls for Rare loot. Uncontested wins don't count. Most wins takes the ribbon."):format(qualityWinFloor)},
        {id = 4, title = "Epic Curse", category = "Epic", icon = "Interface\\Icons\\Spell_Shadow_CurseOfAchimonde", description = "Most confirmed Epic Need losses", tip = "Lose at least two contested Need rolls for Epic loot. Most losses wins, regardless of the dice. Greed, unconfirmed rolls, and verified roll-offs do not count."},
        {id = "goblin", title = "Loot Goblin", icon = "Interface\\Buttons\\Button-Backpack-Up", description = "Most Need rolls", tip = "Most Need rolls, with at least two recorded."},
        {id = "greedOnly", title = "Greed Only", icon = 133785, description = "Most Greed rolls without rolling Need", tip = "Most Greed rolls among players with no recorded Need rolls. At least three Greed rolls."},
        {id = "vendor", title = "Vendor Luck", icon = 133786, description = "Biggest Greed lead over Need", tip = "Largest positive gap between Greed and Need averages. At least two of each."},
        {id = "perfect", title = "Perfect Dice", icon = 135907, description = "Every loot roll was a 100", tip = "At least two recorded loot rolls, all 100s. Most qualifying rolls wins."},
        {id = "ones", title = "Dice on Strike", icon = 136129, description = "Every loot roll was a 1", tip = "At least two recorded loot rolls, all 1s. Most qualifying rolls wins."},
        {id = "balance", title = "Perfectly Average", icon = 237285, description = "Exactly 50.5 across 10+ loot rolls", tip = "An exact combined Need and Greed average of 50.5 over at least ten loot rolls. Not rounded. Most qualifying rolls wins."},
        {id = "twoHats", title = "Two Hats", icon = 133115, description = "Equal Need and Greed counts", tip = "Roll Need and Greed equally often, at least three times each. Most rolls wins. Your dice like to keep their options open."},
    }
    local entries, reporting = {}, 0
    for _, row in ipairs(rows) do
        local quality = row.isPlayer and localQuality or nil
        local n, g = row.Need.count or 0, row.Greed.count or 0
        local total, sum = n+g, (row.Need.sum or 0)+(row.Greed.sum or 0)
        local green, blue = qualityWins(quality or {})
        if not row.isPlayer and row.qualityWins then green, blue = unpack(row.qualityWins) end
        for i, id in ipairs(qualities) do
            local count = quality and quality[id] and quality[id].count
                or not row.isPlayer and row.quality and row.quality[2*i-1]
            if count and count > 0 then reporting = reporting + 1; break end
        end
        for _, award in ipairs(rules) do
            local id = award.id
            local score, detail
            if floors[id] then
                local s = row[id]
                if (s.count or 0) >= floors[id] then
                    score = s.sum/s.count
                    detail = ("%.1f avg  •  %d rolls"):format(score, s.count)
                end
            elseif id == 4 and row.epicLosses and row.epicLosses[1] >= 2 then
                local count, sum = row.epicLosses[1], row.epicLosses[2]
                score, detail = count, ("%d losses  •  %.1f avg on losses"):format(count, sum/count)
            elseif id == 2 and green >= qualityWinFloor then
                score, detail = green, green .. " Uncommon items won"
            elseif id == 3 and blue >= qualityWinFloor then
                score, detail = blue, blue .. " contested Rare wins"
            elseif id == "twoHats" and n == g and n >= 3 then
                score, detail = n, ("%d Need  •  %d Greed"):format(n, g)
            elseif id == "rollGod" and row.crown and (row.wins or 0) > 0 then
                score = row.wins
                detail = score .. (score == 1 and " confirmed win" or " confirmed wins")
            elseif id == "lootCursed" and row.crown and row.losses >= addon.rollPeasantMinimum then
                score, detail = row.losses, row.losses .. " confirmed losses"
            elseif id == "goblin" and n >= 2 then
                score, detail = n, n .. " Need rolls"
            elseif id == "greedOnly" and n == 0 and g >= 3 then
                score, detail = g, g .. " Greed rolls  •  No Need"
            elseif id == "vendor" and n >= 2 and g >= 2 then
                local gap = (row.Greed.sum*n - row.Need.sum*g)/(g*n)
                if gap > 0 then
                    score, detail = gap, ("Greed avg +%.1f  •  %dG / %dN"):format(gap, g, n)
                end
            elseif id == "perfect" and total >= 2 and sum == total*100 then
                score, detail = total, total .. " natural 100s"
            elseif id == "ones" and total >= 2 and sum == total then
                score, detail = total, total .. " natural 1s"
            elseif id == "balance" and total >= 10 and 2*sum == 101*total then
                score, detail = total, ("50.5 avg  •  %d rolls"):format(total)
            end
            if score then
                local best = entries[id]
                if not best or score > best.score then
                    best = {score = score, winners = {}}
                    entries[id] = best
                end
                if score == best.score then
                    best.winners[#best.winners+1] = {name = row.name, detail = detail}
                end
            end
        end
    end
    local earned = {}
    for _, award in ipairs(rules) do
        local id = award.id
        local best = entries[id]
        if best then
            table.sort(best.winners, function(a, b) return a.name < b.name end)
            local result = {winners = best.winners}
            for k, v in pairs(award) do result[k] = v end
            if floors[id] then
                result.tip = ("Highest average with at least %d %s rolls."):format(floors[id], award.category or id)
            end
            earned[#earned+1] = result
        end
    end
    return earned, reporting
end

function addon.periodAwards(rows, db, key, scope, now)
    local quality = addon.lootStats(db, db.records[key], scope, now, true).qualities
    local awards, qualityReporting = addon.guildAwards(rows, quality, scope)
    local storyReporting
    if scope == "week" then
        storyReporting = addon.appendStoryAwards(awards, rows, addon.storyScores(db.records[key], now))
    end
    return awards, qualityReporting, storyReporting
end

local spotlightGroups = {
    perfect = "dice", ones = "dice", balance = "dice",
    [2] = "quality", [3] = "quality", [4] = "quality",
    twoHats = "playstyle", greedOnly = "playstyle", goblin = "playstyle", vendor = "playstyle",
    lootCursed = "contest", Need = "champion", Greed = "champion",
    storyCrowd = "contest", storyHot = "streak", storyCold = "streak",
    storyRobbed = "achievement", storyTied = "achievement", storyLowWin = "achievement",
    storyChase = "achievement", storyRematch = "achievement",
}
local spotlightOrder = {"lootCursed", "storyTied", "storyCrowd", "storyRematch", "storyChase", "storyLowWin", "storyCold", "storyHot", "storyRobbed",
    "perfect", "ones", "balance", "twoHats", 4, 2, 3, "vendor", "greedOnly", "goblin", "Need", "Greed"}

function addon.featuredAwards(earned)
    local first, second, bestScore
    local byID = {}
    for _, award in ipairs(earned) do byID[award.id] = award end
    for _, id in ipairs(spotlightOrder) do
        local award = byID[id]
        if award then
            if not first then first = award
            else
                -- The card headlines the first listed winner even when the award is tied.
                local distinct = award.winners[1].name ~= first.winners[1].name
                local differentGroup = spotlightGroups[id] ~= spotlightGroups[first.id]
                local score = (distinct and 2 or 0) + (differentGroup and 1 or 0)
                if not second or score > bestScore then second, bestScore = award, score end
            end
        end
    end
    return {first, second}
end

function addon.standings(db, key, player, roster, scope, now)
    local rows, day = {}, math.floor(now / 86400)
    local function add(name, stats, received, quality, crown, epicLosses, winsByQuality)
        local need, greed = stats.Need or {}, stats.Greed or {}
        local count = (need.count or 0) + (greed.count or 0)
        local sum = (need.sum or 0) + (greed.sum or 0)
        local wins, losses = crown and crown[1] or 0, crown and crown[2] or 0
        rows[#rows + 1] = {name = name, quality = quality, isPlayer = name == player, received = received,
            Need = need, Greed = greed, count = count, average = count > 0 and sum / count or 0,
            crown = crown, wins = wins, losses = losses, qualified = wins > 0,
            epicLosses = epicLosses, qualityWins = winsByQuality}
    end
    local record = db.records[key]
    add(player, addon.stats(db, key, scope, now, true), nil, nil, addon.crownStats(record, now, scope),
        addon.epicLossStats(record, now, scope))
    for name, peer in pairs(db.peers[key] or {}) do
        if roster[name] and name ~= player and (scope == "all" or peer.day == day
            or (scope == "week" and week(peer.day) == week(day))) then
            add(name, addon.peerStats(peer[scope]), peer.received, peer.quality and peer.quality[scope],
                peer.rareNeed and peer.rareNeed[scope], peer.epicLosses and peer.epicLosses[scope],
                peer.qualityWins and peer.qualityWins[scope])
            if scope == "week" then rows[#rows].stories = peer.stories end
        end
    end
    table.sort(rows, function(a, b)
        if a.qualified ~= b.qualified then return a.qualified end
        if a.wins ~= b.wins then return a.wins > b.wins end
        if a.count ~= b.count then return a.count > b.count end
        return a.name < b.name
    end)
    -- Assign competition ranks before the UI applies any display sorting.
    for i, row in ipairs(rows) do
        if not row.qualified then break end
        local previous = rows[i-1]
        if previous and previous.wins == row.wins then
            row.rank = previous.rank
            row.tied, previous.tied = true, true
        else
            row.rank = i
        end
    end
    return rows
end
