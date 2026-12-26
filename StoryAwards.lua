local _, addon = ...
local day = 86400

-- New wire versions append fields without changing earlier meanings.
local robbed, tiedLoss, lowWin, chase, rematch = 1, 2, 4, 8, 16
local maxOpponents = 99
local function has(bits, flag)
    return math.floor(bits / flag) % 2 == 1
end

local function beatRival(players, rival)
    if not players or not rival then return false end
    local ownState
    for _, p in ipairs(players) do
        if p[4] == 3 then ownState = p[2]; break end
    end
    for _, p in ipairs(players) do
        if p[4] == 0 and p[1] == rival and p[2] == ownState and p[3] > 0 then return true end
    end
    return false
end

function addon.storyScores(record, now)
    local bits, crowd, wins, losses = 0, 0, 0, 0
    local highLoss, highTie, lowestWin, bestChase, bestRematch = 0, 0, 0, 0, 0
    local streak, previous, rival = 0, nil, nil
    local chases = {}
    local rows = record and record.history or {}
    local since = addon.historySince("week", now)
    local first = #rows + 1
    while first > 1 and rows[first - 1][1] >= since do first = first - 1 end
    for i = first, #rows do
        local row = rows[i]
        local _, kind, value, outcome = addon.rollFields(row)
        local id = addon.itemID(addon.rowItem(record, row))
        if not addon.ignored(nil, id, true) then
            if kind == "Need" and value > 0 then
                if outcome == "win" or outcome == "loss" then
                    streak = outcome == previous and streak + 1 or 1
                    previous = outcome
                    if outcome == "win" then
                        wins = math.max(wins, streak)
                        local opponents = (row[10] or 1) - 1
                        if opponents <= maxOpponents then crowd = math.max(crowd, opponents) end
                        if value <= 25 and (lowestWin == 0 or value < lowestWin) then lowestWin = value end
                        if beatRival(row[13], rival) then bestRematch = math.max(bestRematch, value) end
                        rival = nil
                        if id and (chases[id] or 0) >= 2 then bestChase = math.max(bestChase, chases[id]) end
                    else
                        losses = math.max(losses, streak)
                        if value >= 95 then highLoss = math.max(highLoss, value) end
                        if row[9] == value then highTie = math.max(highTie, value) end
                        local winner = row[13] and row[13][1] -- Capture stores the winner first.
                        rival = winner and winner[4] == 2 and winner[1] ~= "" and winner[1] or nil
                        if id then chases[id] = (chases[id] or 0) + 1 end
                    end
                elseif not outcome then
                    -- An unknown Need result might be a contest, so don't bridge it.
                    streak, previous, rival = 0, nil, nil
                    if id then chases[id] = nil end
                end
            end
            -- Any confirmed acquisition, including solo or Greed, ends a chase.
            if id and (outcome == "win" or outcome == "solo") then chases[id] = nil end
        end
    end
    if highLoss > 0 then bits = bits + robbed end
    if highTie > 0 then bits = bits + tiedLoss end
    if lowestWin > 0 then bits = bits + lowWin end
    if bestChase > 0 then bits = bits + chase end
    if bestRematch > 0 then bits = bits + rematch end
    return {bits, crowd, wins, losses, highLoss, highTie, lowestWin, bestChase, bestRematch}
end

function addon.encodeStories(record, now, revision)
    local scores = addon.storyScores(record, now)
    return ("T3:%d:%d:%d:"):format(math.floor(now / day), revision, now) .. table.concat(scores, ":")
end

function addon.acceptStories(peer, text, now)
    if not peer or #text > 100 then return end
    local version, utc, rev, sent, bits, crowd, wins, losses, tail = text:match(
        "^T([123]):(%d+):(%d+):(%d+):(%d+):(%d+):(%d+):(%d+)(.*)$")
    utc, rev, sent = tonumber(utc), tonumber(rev), tonumber(sent)
    if utc ~= math.floor(now / day) or utc ~= peer.day or rev ~= peer.revision
        or math.floor(sent / day) ~= utc or sent > now + 60
        or (peer.stories and sent <= peer.storySent) then return end
    bits, crowd, wins, losses = tonumber(bits), tonumber(crowd), tonumber(wins), tonumber(losses)
    local need = addon.peerStats(peer.week).Need.count
    local maxBits = version == "3" and 31 or 3
    if bits > maxBits or crowd > maxOpponents or wins + losses > need
        or (crowd > 0 and wins == 0) or (bits % 4 > 0 and losses == 0) then return end
    local highLoss, highTie, lowestWin, bestChase, bestRematch
    if version == "3" then
        local a, b, c, d, e = tail:match("^:(%d+):(%d+):(%d+):(%d+):(%d+)$")
        highLoss, highTie, lowestWin, bestChase, bestRematch = tonumber(a), tonumber(b), tonumber(c), tonumber(d), tonumber(e)
        if not lowestWin or lowestWin > 25 or (bestChase > 0 and bestChase + 1 > need) or bestRematch > 100
            or (lowestWin > 0) ~= has(bits, lowWin) or (bestChase > 0) ~= has(bits, chase)
            or (bestRematch > 0) ~= has(bits, rematch) or (bits >= 4 and wins == 0)
            or (bestChase > 0 and (bestChase < 2 or losses == 0))
            or (bestRematch > 0 and losses == 0) then return end
    elseif version == "2" then
        local a, b = tail:match("^:(%d+):(%d+)$")
        highLoss, highTie = tonumber(a), tonumber(b)
        if not highLoss then return end
    elseif tail ~= "" then return end
    if highLoss then
        if highLoss > 100 or highTie > 100
            or (has(bits, robbed) and highLoss < 95) or (not has(bits, robbed) and highLoss ~= 0)
            or (highTie > 0) ~= has(bits, tiedLoss)
            or (highTie >= 95 and highTie > highLoss) then return end
    end
    peer.storySent = sent
    local scores = {bits, crowd, wins, losses, highLoss, highTie, lowestWin, bestChase, bestRematch}
    if peer.stories then
        local changed = false
        for i = 1, 9 do
            if scores[i] ~= peer.stories[i] then changed = true; break end
        end
        if not changed then return end
    end
    peer.stories = scores
    return true
end

local rules = {
    {id = "storyCrowd", title = "Against the Crowd", icon = 132965, field = 2, minimum = 3,
        tip = "Win a contested Need roll against at least three other rollers. Most opponents on one win takes the title.",
        detail = "%d opponents on one win"},
    {id = "storyHot", title = "On a Heater", icon = 135907, field = 3, minimum = 2,
        tip = "Longest run of confirmed contested Need wins. An unresolved Need roll breaks the streak; solo Need and other roll types don't count.",
        detail = "%d consecutive wins"},
    {id = "storyCold", title = "The Dice Owe You", icon = "Interface\\Icons\\Spell_Frost_Frostbolt02", field = 4, minimum = 2,
        tip = "Longest run of confirmed contested Need losses. An unresolved Need roll breaks the streak; solo Need and other roll types don't count.",
        detail = "%d consecutive losses"},
    {id = "storyRobbed", title = "Robbed", icon = "Interface\\Icons\\INV_Misc_Bag_11", flag = robbed,
        tip = "Earned by everyone who loses a confirmed contested Need roll with a 95 or higher.",
        detail = "Lost with a 95 or higher", exampleField = 5, example = "Lost with a %d"},
    {id = "storyTied", title = "Same Die, Different Fate", icon = 237285, flag = tiedLoss,
        tip = "Earned by everyone who matches the winning die but loses a confirmed contested Need roll.",
        detail = "Matched the winning die and lost", exampleField = 6, example = "Tied at %d and lost"},
    {id = "storyLowWin", title = "That'll Do", icon = 133786, flag = lowWin,
        tip = "Win a confirmed contested Need roll with a 25 or lower.",
        detail = "Won with a 25 or lower", exampleField = 7, example = "Won with a %d"},
    {id = "storyChase", title = "It's About Time", icon = 132281, flag = chase,
        tip = "Win a contested Need roll for an item after at least two confirmed Need losses on it this week. An unresolved Need roll for that item or any earlier win resets the chase.",
        detail = "Finally won a chased item", exampleField = 8, example = "Won it after %d losses"},
    {id = "storyRematch", title = "Revenge Roll", icon = 132223, flag = rematch,
        tip = "Lose a contested Need roll, then win your next contested Need roll against the player who beat you. An unresolved Need roll breaks the chain.",
        detail = "Beat the winner from the last contest", exampleField = 9, example = "Won the rematch with a %d"},
}

function addon.appendStoryAwards(awards, rows, localScores)
    local reporting = 0
    for _, row in ipairs(rows) do
        if row.isPlayer or row.stories then reporting = reporting + 1 end
    end
    for _, rule in ipairs(rules) do
        local best, winners = 0, {}
        for _, row in ipairs(rows) do
            local s = row.isPlayer and localScores or row.stories
            if s then
                local score, detail, example
                if rule.flag then
                    if has(s[1], rule.flag) then
                        local die = s[rule.exampleField]
                        example = die and die > 0 and rule.example:format(die) or nil
                        score, detail = 1, example or rule.detail
                    end
                elseif s[rule.field] >= rule.minimum then
                    score = s[rule.field]
                    detail = rule.detail:format(score)
                end
                if score and score >= best then
                    if score > best then best, winners = score, {} end
                    winners[#winners + 1] = {name = row.name, detail = detail, example = example}
                end
            end
        end
        if #winners > 0 then
            table.sort(winners, function(a, b) return a.name < b.name end)
            local description
            if rule.flag and #winners > 1 then
                for _, winner in ipairs(winners) do
                    if winner.example then description = "Example: " .. winner.example; break end
                end
            end
            awards[#awards + 1] = {id = rule.id, title = rule.title, icon = rule.icon,
                tip = rule.tip, achievement = rule.flag ~= nil, description = description, winners = winners}
        end
    end
    return reporting
end
