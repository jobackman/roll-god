local _, addon = ...
local day = 86400

local awardRules = addon.awardRules
local rules = awardRules.byID
local robbed, tiedLoss = rules.storyRobbed.flag, rules.storyTied.flag
local showdown, one, hundred = rules.storyShowdown.flag, rules.storyOne.flag, rules.storyHundred.flag
local lowWin, chase, rematch = rules.storyLowWin.flag, rules.storyChase.flag, rules.storyRematch.flag
local highLossFloor, lowWinCeiling, chaseFloor = rules.storyRobbed.target, rules.storyLowWin.target, rules.storyChase.target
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
    local tieWin, rollOffLoss, naturalOne, naturalHundred = 0, 0, false, false
    local streak, previous, rival = 0, nil, nil
    local chases = {}
    local rows = record and record.history or {}
    local since = addon.historySince("week", now)
    local first = #rows + 1
    while first > 1 and rows[first - 1][1] >= since do first = first - 1 end
    for i = first, #rows do
        local row = rows[i]
        local _, kind, value, outcome = addon.rollFields(row)
        local item = addon.rowItem(record, row)
        local id = addon.itemID(item)
        local link = kind == "Manual" and row.rollOff
        local needTie = kind == "Need" and outcome == "win" and row[11] == 1 and row[9] == value
        if ((kind == "Need" and (needTie or value == 1 or value == 100))
            or (link and (link.tie or link.extreme))) and addon.guildRareItem(record, link and link.item or item, true) then
            if value == 1 then naturalOne = true end
            if value == 100 then naturalHundred = true end
            if needTie or (link and link.tie == "win") then tieWin = math.max(tieWin, value) end
            if link and link.tie == "loss" then rollOffLoss = math.max(rollOffLoss, value) end
        end
        if not addon.ignored(nil, id, true) then
            if kind == "Need" and value > 0 then
                if outcome == "win" or outcome == "loss" then
                    streak = outcome == previous and streak + 1 or 1
                    previous = outcome
                    if outcome == "win" then
                        wins = math.max(wins, streak)
                        local opponents = (row[10] or 1) - 1
                        if opponents <= maxOpponents then crowd = math.max(crowd, opponents) end
                        if value <= lowWinCeiling and (lowestWin == 0 or value < lowestWin) then lowestWin = value end
                        if beatRival(row[13], rival) then bestRematch = math.max(bestRematch, value) end
                        rival = nil
                        if id and (chases[id] or 0) >= chaseFloor then bestChase = math.max(bestChase, chases[id]) end
                    else
                        losses = math.max(losses, streak)
                        if value >= highLossFloor then highLoss = math.max(highLoss, value) end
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
    if tieWin > 0 then bits = bits + showdown end
    if naturalOne then bits = bits + one end
    if naturalHundred then bits = bits + hundred end
    local scores = {bits, crowd, wins, losses, highLoss, highTie, lowestWin, bestChase, bestRematch}
    -- Keep T3 when possible. A roll-off loss must not imply a Need loss or Robbed.
    if bits >= showdown or rollOffLoss > 0 then scores[10], scores[11] = tieWin, rollOffLoss end
    return scores
end

function addon.encodeStories(record, now, revision)
    local scores = addon.storyScores(record, now)
    return ("T%d:%d:%d:%d:"):format(scores[10] and 4 or 3, math.floor(now / day), revision, now) .. table.concat(scores, ":")
end

function addon.acceptStories(peer, text, now)
    if not peer or #text > 100 then return end
    local version, utc, rev, sent, bits, crowd, wins, losses, tail = text:match(
        "^T([1234]):(%d+):(%d+):(%d+):(%d+):(%d+):(%d+):(%d+)(.*)$")
    utc, rev, sent = tonumber(utc), tonumber(rev), tonumber(sent)
    if utc ~= math.floor(now / day) or utc ~= peer.day or rev ~= peer.revision
        or sent < addon.historySince("week", now) or math.floor(sent / day) ~= utc or sent > now + 60
        or (peer.stories and sent <= peer.storySent) then return end
    bits, crowd, wins, losses = tonumber(bits), tonumber(crowd), tonumber(wins), tonumber(losses)
    local stats = addon.peerStats(peer.week)
    local need = stats.Need.count
    local maxBits = version == "4" and 255 or version == "3" and 31 or 3
    if bits > maxBits or crowd > maxOpponents or wins + losses > need
        or (crowd > 0 and wins == 0) or (bits % 4 > 0 and losses == 0) then return end
    local highLoss, highTie, lowestWin, bestChase, bestRematch
    local tieWin, rollOffLoss
    if version == "4" then
        local prefix, win, loss = tail:match("^(.*):(%d+):(%d+)$")
        tieWin, rollOffLoss = tonumber(win), tonumber(loss)
        local manual = stats.Manual.count
        if not tieWin or tieWin > 100 or rollOffLoss > 100
            or (tieWin > 0) ~= has(bits, showdown)
            or (rollOffLoss > 0 and manual == 0) or (tieWin > 0 and manual + wins == 0)
            or need + manual < (has(bits, one) and 1 or 0) + (has(bits, hundred) and 1 or 0) then return end
        tail = prefix
    end
    if version == "3" or version == "4" then
        local a, b, c, d, e = tail:match("^:(%d+):(%d+):(%d+):(%d+):(%d+)$")
        highLoss, highTie, lowestWin, bestChase, bestRematch = tonumber(a), tonumber(b), tonumber(c), tonumber(d), tonumber(e)
        if not lowestWin or lowestWin > lowWinCeiling or (bestChase > 0 and bestChase + 1 > need) or bestRematch > 100
            or (lowestWin > 0) ~= has(bits, lowWin) or (bestChase > 0) ~= has(bits, chase)
            or (bestRematch > 0) ~= has(bits, rematch) or (bits % showdown >= lowWin and wins == 0)
            or (bestChase > 0 and (bestChase < chaseFloor or losses == 0))
            or (bestRematch > 0 and losses == 0) then return end
    elseif version == "2" then
        local a, b = tail:match("^:(%d+):(%d+)$")
        highLoss, highTie = tonumber(a), tonumber(b)
        if not highLoss then return end
    elseif tail ~= "" then return end
    if highLoss then
        if highLoss > 100 or highTie > 100
            or (has(bits, robbed) and highLoss < highLossFloor) or (not has(bits, robbed) and highLoss ~= 0)
            or (highTie > 0) ~= has(bits, tiedLoss)
            or (highTie >= highLossFloor and highTie > highLoss) then return end
    end
    peer.storySent = sent
    local scores = {bits, crowd, wins, losses, highLoss, highTie, lowestWin, bestChase, bestRematch, tieWin, rollOffLoss}
    if peer.stories then
        local changed = false
        for i = 1, 11 do
            if scores[i] ~= peer.stories[i] then changed = true; break end
        end
        if not changed then return end
    end
    peer.stories = scores
    return true
end

function addon.appendStoryAwards(awards, rows, localScores)
    local reporting = 0
    for _, row in ipairs(rows) do
        if row.isPlayer or row.stories then reporting = reporting + 1 end
    end
    for _, rule in ipairs(awardRules.stories) do
        local best, winners = 0, {}
        for _, row in ipairs(rows) do
            local s = row.isPlayer and localScores or row.stories
            if s then
                local score, detail, example
                if rule.flag then
                    local rollOffLoss = rule.flag == tiedLoss and s[11] or 0
                    if has(s[1], rule.flag) or rollOffLoss > 0 then
                        local die = s[rule.exampleField]
                        if rollOffLoss > 0 then die = math.max(die, rollOffLoss) end
                        example = die and die > 0 and rule.example:format(die) or nil
                        score, detail = 1, example or rule.detail:format(rule.target)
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
                tip = awardRules.tip(rule, "week"), achievement = rule.flag ~= nil, description = description, winners = winners}
        end
    end
    return reporting
end
