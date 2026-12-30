local _, addon = ...
local scopes = { "all", "week", "today" }
local kinds = { "Need", "Greed", "Manual" }

local awardRules = addon.awardRules
addon.lootRollIcons = awardRules.lootRollIcons

-- Validate from largest to smallest period without changing wire positions.
-- Between reset and midnight UTC, Today contains This Week instead.
local function validationScopes(now)
    local resetToday = addon.historySince("week", now) > addon.historySince("today", now)
    local order = resetToday and {1, 3, 2} or {1, 2, 3}
    local position = 0
    return function()
        position = position + 1
        local i = order[position]
        if i then return i, scopes[i] end
    end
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
    local previous, total = nil, 0
    for index, scope in validationScopes(now) do
        local i = 3 + (index - 1) * 2 * #keys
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
    -- Saved Monday-based snapshots remain useful for Today and All Time,
    -- but need a fresh report before they can compete in a lockout.
    snapshot.lockout = true
    return snapshot, text:sub(1, 1) == "H"
end

function addon.acceptQuality(peer, text, now)
    if not peer or peer.quality then return end
    local q = decodePairs(text, now, qualities, "^A:%d[%d:]*$")
    if not q or q.day ~= peer.day or q.revision ~= peer.revision then return end
    -- Unclassified loot must also be a possible set of rolls in each period.
    local packed, previous = {}
    for _, scope in validationScopes(now) do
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
    for _, scope in validationScopes(now) do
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
    -- C2 remains Need-only so older clients can still read it.
    local day = math.floor(now / 86400)
    local fields, extra = {"C2", day, revision}, {"C3", day, revision}
    local crown, rollOffs = addon.crownStats(db.records[key], now)
    for _, scope in ipairs(scopes) do
        fields[#fields+1], fields[#fields+2] = crown[scope][1] - rollOffs[scope], crown[scope][2]
        extra[#extra+1] = rollOffs[scope]
    end
    return table.concat(fields, ":"), crown.week, rollOffs.all > 0 and table.concat(extra, ":") or nil
end

local function companionCounts(peer, text, now, tag, count)
    if not peer or #text > 100 or not text:match("^" .. tag .. ":%d[%d:]*$")
        or text:find("::") or text:sub(-1) == ":" then return end
    local numbers = {}
    for digits in text:sub(#tag+2):gmatch("%d+") do
        if #digits > 10 then return end
        numbers[#numbers+1] = tonumber(digits)
    end
    if #numbers ~= 2 + (count or 6) or numbers[1] ~= math.floor(now / 86400)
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
    for i, scope in validationScopes(now) do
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
    for i, scope in validationScopes(now) do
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

-- C3 adds only verified roll-off wins; it never changes the Need loss count.
function addon.acceptCrownRollOffs(peer, text, now)
    local numbers = companionCounts(peer, text, now, "C3", 3)
    if not numbers or not peer.rareNeed or numbers[3] == 0 then return end
    local wins, old = {}, peer.crownRollOffs
    local previous, previousRolls, changed
    for i, scope in validationScopes(now) do
        local count, rolls = numbers[i+2], addon.peerStats(peer[scope]).Manual.count
        if count > rolls or previous and (count > previous or previous-count > previousRolls-rolls) then return end
        if old and count < old[scope] then return end
        if not old or count > old[scope] then changed = true end
        wins[scope], previous, previousRolls = count, count, rolls
    end
    if not changed then return end
    peer.crownRollOffs = wins
    return true
end

function addon.peerCrown(peer, scope)
    local need = peer and peer.rareNeed and peer.rareNeed[scope]
    if not need or not peer.crownRollOffs then return need end
    return {need[1] + peer.crownRollOffs[scope], need[2]}
end

local crown = awardRules.byID.rollGod
addon.crownRule = awardRules.tip(crown)

function addon.crownStatus(row)
    if row.weekly then return row.scoreDetail or "No weekly score report" end
    if not row.crown then return "No crown report" end
    if row.wins + row.losses == 0 then return "No confirmed eligible contests" end
    return ("%d %s  •  %d %s"):format(row.wins, row.wins == 1 and "win" or "wins",
        row.losses, row.losses == 1 and "Need loss" or "Need losses")
end

addon.guildTitles = awardRules.titles

-- Gather local and synced inputs; the catalog owns qualification and scoring.
function addon.guildAwards(rows, localQuality, scope)
    local rules = awardRules.regular
    local entries, reporting = {}, 0
    for _, row in ipairs(rows) do
        local quality = row.isPlayer and localQuality or nil
        local green, blue = qualityWins(quality or {})
        if not row.isPlayer and row.qualityWins then green, blue = unpack(row.qualityWins) end
        for i, id in ipairs(qualities) do
            local count = quality and quality[id] and quality[id].count
                or not row.isPlayer and row.quality and row.quality[2*i-1]
            if count and count > 0 then reporting = reporting + 1; break end
        end
        for _, award in ipairs(rules) do
            local id = award.id
            local score, detail = awardRules.score(award, scope, row, green, blue)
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
            earned[#earned+1] = {
                id = id, title = award.title, icon = award.icon, category = award.category,
                description = scope == "week" and award.weeklyDescription or award.description, tip = awardRules.tip(award, scope), winners = best.winners,
            }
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
    storyShowdown = "achievement", storyOne = "dice", storyHundred = "dice",
    storyChase = "achievement", storyRematch = "achievement",
}
local spotlightOrder = {"lootCursed", "storyTied", "storyShowdown", "storyCrowd", "storyRematch", "storyChase", "storyLowWin", "storyCold", "storyHot", "storyRobbed",
    "perfect", "ones", "storyHundred", "storyOne", "balance", "twoHats", 4, 2, 3, "vendor", "greedOnly", "goblin", "Need", "Greed"}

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

function addon.currentLockout(peer, reset)
    return peer.lockout and peer.received >= reset
end

function addon.standings(db, key, player, roster, scope, now, alts)
    local rows, day = {}, math.floor(now / 86400)
    local reset = addon.historySince("week", now)
    local crownMinimum = awardRules.minimum(crown, scope)
    local function add(name, stats, received, quality, crown, epicLosses, winsByQuality)
        local need, greed = stats.Need or {}, stats.Greed or {}
        local count = (need.count or 0) + (greed.count or 0)
        local sum = (need.sum or 0) + (greed.sum or 0)
        local wins, losses = crown and crown[1] or 0, crown and crown[2] or 0
        rows[#rows + 1] = {name = name, quality = quality, isPlayer = name == player, received = received,
            Need = need, Greed = greed, count = count, average = count > 0 and sum / count or 0,
            crown = crown, wins = wins, losses = losses, qualified = wins >= crownMinimum,
            epicLosses = epicLosses, qualityWins = winsByQuality}
    end
    local record = db.records[key]
    add(player, addon.stats(db, key, scope, now, true), nil, nil, addon.crownStats(record, now, scope),
        addon.epicLossStats(record, now, scope))
    if scope == "week" then rows[1].scorePreview = addon.weeklyScoreComponents(record, now) end
    local function addReport(name, peer)
        if roster[name] and name ~= player and (scope == "all"
            or (scope == "today" and peer.day == day)
            or (scope == "week" and addon.currentLockout(peer, reset))) then
            add(name, addon.peerStats(peer[scope]), peer.received, peer.quality and peer.quality[scope],
                addon.peerCrown(peer, scope), peer.epicLosses and peer.epicLosses[scope],
                peer.qualityWins and peer.qualityWins[scope])
            if scope == "week" then
                rows[#rows].stories = peer.stories
                rows[#rows].scorePreview = addon.peerWeeklyScore(peer, now)
            end
        end
    end
    for name, peer in pairs(db.peers[key] or {}) do
        if not (alts and alts[name]) then addReport(name, peer) end
    end
    for name, peer in pairs(alts or {}) do addReport(name, peer) end
    for _, row in ipairs(rows) do
        row.weekly = scope == "week"
        if row.weekly then
            local s = row.scorePreview
            local score = s and s.favor and addon.weeklyScore(s)
            row.weeklyScore = score
            row.scoreDetail = score and addon.scoreRecord(score)
            row.qualified = score and score.crown or false
        end
        row.rankValue = row.weekly and (row.weeklyScore and row.weeklyScore.total or 0) or row.wins
    end
    table.sort(rows, function(a, b)
        if a.qualified ~= b.qualified then return a.qualified end
        if a.rankValue ~= b.rankValue then return a.rankValue > b.rankValue end
        if a.count ~= b.count then return a.count > b.count end
        return a.name < b.name
    end)
    -- Assign competition ranks before the UI applies any display sorting.
    for i, row in ipairs(rows) do
        if not row.qualified then break end
        local previous = rows[i-1]
        if previous and previous.rankValue == row.rankValue then
            row.rank = previous.rank
            row.tied, previous.tied = true, true
        else
            row.rank = i
        end
    end
    return rows
end
