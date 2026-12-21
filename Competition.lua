local _, addon = ...
local scopes = { "all", "week", "today" }
local kinds = { "Need", "Greed", "Manual" }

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
function addon.encodeQuality(db, key, now, revision)
    local fields = {"A", math.floor(now / 86400), revision}
    local any = false
    for _, scope in ipairs(scopes) do
        local stats = addon.lootStats(db, db.records[key], scope, now, true).qualities
        for _, quality in ipairs(qualities) do
            local q = stats[quality]
            if q then any = true end
            fields[#fields+1] = q and q.count or 0
            fields[#fields+1] = q and q.sum or 0
        end
    end
    if any then return table.concat(fields, ":") end
end

local function decodePairs(text, now, keys, pattern)
    if type(text) ~= "string" or #text > 220 or not text:match(pattern)
        or text:find("::") or text:sub(-1) == ":" then return end
    local numbers = {}
    for digits in text:gmatch("%d+") do
        if #digits > 10 then return end
        numbers[#numbers + 1] = tonumber(digits)
    end
    if #numbers ~= 20 or numbers[1] ~= math.floor(now / 86400) then return end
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

-- Independent companion to H/S: confirmed wins/losses only. It can change
-- without a new numeric roll when an outcome arrives after the dice.
function addon.encodeCrown(db, key, now, revision)
    local fields = {"C", math.floor(now / 86400), revision}
    local crown = addon.crownStats(db.records[key], now)
    for _, scope in ipairs(scopes) do
        fields[#fields+1], fields[#fields+2] = crown[scope][1], crown[scope][2]
    end
    return table.concat(fields, ":")
end

function addon.acceptCrown(peer, text, now)
    if not peer or #text > 100 or not text:match("^C:%d[%d:]*$")
        or text:find("::") or text:sub(-1) == ":" then return end
    local numbers = {}
    for digits in text:gmatch("%d+") do
        if #digits > 10 then return end
        numbers[#numbers+1] = tonumber(digits)
    end
    if #numbers ~= 8 or numbers[1] ~= math.floor(now / 86400)
        or numbers[1] ~= peer.day or numbers[2] ~= peer.revision then return end
    local crown, changed = {}, not peer.crown
    local previousWins, previousLosses, previousRolls
    for i, scope in ipairs(scopes) do
        local wins, losses = numbers[2*i+1], numbers[2*i+2]
        local base = addon.peerStats(peer[scope])
        local rolls = base.Need.count + base.Manual.count
        if wins + losses > rolls then return end
        if previousWins and (wins > previousWins or losses > previousLosses
            or previousWins-wins + previousLosses-losses > previousRolls-rolls) then return end
        if peer.crown then
            local old = peer.crown[scope]
            if wins < old[1] or losses < old[2] then return end
            if wins ~= old[1] or losses ~= old[2] then changed = true end
        end
        previousWins, previousLosses, previousRolls = wins, losses, rolls
        crown[scope] = {wins, losses}
    end
    if not changed then return end
    peer.crown = crown
    return true
end

addon.crownRule = "Win every confirmed contested Need roll and verified loot roll-off you enter. At least one win; the most wins takes the crown, and equal records share it. Greed, solo Need and unconfirmed rolls don't count."

function addon.crownStatus(row)
    if not row.crown then return "No crown report" end
    if row.wins + row.losses == 0 then return "No confirmed eligible contests" end
    return ("%d %s  •  %d %s"):format(row.wins, row.wins == 1 and "win" or "wins",
        row.losses, row.losses == 1 and "loss" or "losses")
end

-- Guild awards use reported rolls, not choices that never produced a number.
-- All rules are evaluated independently; a period can earn any subset.
function addon.guildAwards(rows, localQuality, scope)
    local today = scope == "today"
    local floors = {Need = today and 3 or 5, Greed = today and 3 or 5,
        [2] = today and 2 or 5, [3] = today and 2 or 3, [4] = today and 1 or 2}
    local rules = {
        {id = "Need", title = "Need Champion", icon = 132965, description = "Highest Need average"},
        {id = "Greed", title = "Greed Champion", icon = 133785, description = "Highest Greed average"},
        {id = 2, title = "King of Greens", category = "Uncommon", icon = "Interface\\Icons\\INV_Misc_Gem_Emerald_02", description = "Highest Uncommon loot average"},
        {id = 3, title = "Blue Ribbon", category = "Rare", icon = "Interface\\Icons\\INV_Misc_Gem_Sapphire_02", description = "Highest Rare loot average"},
        {id = 4, title = "Epic Curse", category = "Epic", icon = "Interface\\Icons\\INV_Misc_Gem_Amethyst_02", description = "Lowest Epic loot average below 50.5"},
        {id = "goblin", title = "Loot Goblin", icon = "Interface\\Buttons\\Button-Backpack-Up", description = "Most Need rolls", tip = "Most Need rolls, with at least two recorded."},
        {id = "greedOnly", title = "Greed Only", icon = 133785, description = "Most Greed rolls without rolling Need", tip = "Most Greed rolls among players with no recorded Need rolls. At least three Greed rolls."},
        {id = "vendor", title = "Vendor Luck", icon = 133786, description = "Biggest Greed lead over Need", tip = "Largest positive gap between Greed and Need averages. At least two of each."},
        {id = "perfect", title = "Perfect Dice", icon = 135907, description = "Every loot roll was a 100", tip = "At least two recorded loot rolls, all 100s. Most qualifying rolls wins."},
        {id = "ones", title = "Dice on Strike", icon = 136129, description = "Every loot roll was a 1", tip = "At least two recorded loot rolls, all 1s. Most qualifying rolls wins."},
        {id = "balance", title = "Perfectly Average", icon = 237285, description = "Exactly 50.5 across 10+ loot rolls", tip = "An exact combined Need and Greed average of 50.5 over at least ten loot rolls. Not rounded. Most qualifying rolls wins."},
    }
    local entries, reporting = {}, 0
    for _, row in ipairs(rows) do
        local quality = row.isPlayer and localQuality or nil
        local n, g = row.Need.count or 0, row.Greed.count or 0
        local total, sum = n+g, (row.Need.sum or 0)+(row.Greed.sum or 0)
        local counts = {Need = row.Need, Greed = row.Greed}
        local hasQuality = false
        for i, id in ipairs(qualities) do
            local q = quality and quality[id]
            if not row.isPlayer and row.quality then
                q = {count = row.quality[2*i-1], sum = row.quality[2*i]}
            end
            counts[id] = q
            if q and q.count > 0 then hasQuality = true end
        end
        if hasQuality then reporting = reporting + 1 end
        for _, award in ipairs(rules) do
            local id = award.id
            local s = counts[id]
            local score, detail
            if floors[id] then
                if s and (s.count or 0) >= floors[id] and (id ~= 4 or s.sum < 50.5*s.count) then
                    score = (id == 4 and -1 or 1)*s.sum/s.count
                    detail = ("%s  •  %d %s"):format(s.count == 1 and (s.sum .. " rolled") or ("%.1f avg"):format(math.abs(score)),
                        s.count, s.count == 1 and "roll" or "rolls")
                end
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
            award.winners = best.winners
            if floors[id] then
                award.tip = ("%s with at least %d %s %s."):format(
                    id == 4 and "Lowest average below 50.5" or "Highest average",
                    floors[id], award.category or id, floors[id] == 1 and "roll" or "rolls")
            end
            earned[#earned+1] = award
        end
    end
    return earned, reporting
end

function addon.periodAwards(rows, db, key, scope, now)
    local quality = addon.lootStats(db, db.records[key], scope, now, true).qualities
    return addon.guildAwards(rows, quality, scope)
end

function addon.featuredAwards(earned)
    local first, second, alternative
    -- Prefer stories that aren't already described by the crown or champions.
    local preferred = {"perfect", "ones", "balance", 4, "vendor", "greedOnly", 2, 3, "goblin", "Need", "Greed"}
    local byID = {}
    for _, award in ipairs(earned) do byID[award.id] = award end
    for _, id in ipairs(preferred) do
        local award = byID[id]
        if award then
            if not first then first = award
            else
                alternative = alternative or award
                for _, winner in ipairs(award.winners) do
                    local alreadyShown = false
                    for _, leader in ipairs(first.winners) do
                        if winner.name == leader.name then alreadyShown = true; break end
                    end
                    if not alreadyShown then second = award; break end
                end
                if second then break end
            end
        end
    end
    return {first, second or alternative}
end

function addon.standings(db, key, player, roster, scope, now)
    local rows, day = {}, math.floor(now / 86400)
    local function add(name, stats, received, quality, crown)
        local need, greed = stats.Need or {}, stats.Greed or {}
        local count = (need.count or 0) + (greed.count or 0)
        local sum = (need.sum or 0) + (greed.sum or 0)
        local wins, losses = crown and crown[1] or 0, crown and crown[2] or 0
        rows[#rows + 1] = {name = name, quality = quality, isPlayer = name == player, received = received,
            Need = need, Greed = greed, count = count, average = count > 0 and sum / count or 0,
            crown = crown, wins = wins, losses = losses, qualified = wins > 0 and losses == 0}
    end
    add(player, addon.stats(db, key, scope, now, true), nil, nil, addon.crownStats(db.records[key], now, scope))
    for name, peer in pairs(db.peers[key] or {}) do
        if roster[name] and name ~= player and (scope == "all" or peer.day == day
            or (scope == "week" and week(peer.day) == week(day))) then
            add(name, addon.peerStats(peer[scope]), peer.received, peer.quality and peer.quality[scope],
                peer.crown and peer.crown[scope])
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
