local _, addon = ...

-- Deliberately exclude mixed-level dungeons, world loot and
-- unknown locations. These are instance map IDs, not localized names.
local endgameDungeon = {[229]=true, [289]=true, [329]=true, [429]=true}
local qualities = {ff0070dd=3, ffa335ee=4, ffff8000=5}
local function prize(record, row, link)
    local id = addon.itemID(link)
    if not id or addon.ignored(nil, id, true) then return end
    local item = record.byItem and record.byItem[id]
    local color = link:match("^|c(%x%x%x%x%x%x%x%x)|Hitem:")
    local quality = tonumber(link:match("^|cnIQ(%d+):")) or (item and item.quality)
        or (color and qualities[color:lower()])
    if not quality or quality < 3 then return end
    local place = record.places and record.places[row[4]]
    if not place or not (place[2] == "raid" or place[2] == "party" and endgameDungeon[tonumber(place[3])]) then return end
    return quality == 3 and "blue" or place[2] == "raid" and "raid" or "dungeon"
end

local fields = {"raid", "dungeon", "blue", "count", "sum", "drought", "msCount", "msSum", "srCount", "srSum", "soloRaid", "soloDungeon",
    "bestWin", "winRun", "lossRun", "favor", "curse"}

local prizes = {raid=8, dungeon=6, blue=3}
-- Percent multipliers. Accumulate hundredths of a tenth, then round each
-- weekly adjustment once so short streaks don't lose fractional points.
local favor = {100, 125, 160, 200, 250}
local curse = {100, 100, 125, 150, 200, 275, 375, 500, 650, 800}
local function extra(curve, run, base)
    return (curve[math.min(run, #curve)]-100)*base
end

function addon.weeklyStreaks(s, contests)
    local gain, cost = 0, 0
    s.winRun, s.lossRun, s.bestWin, s.drought = 0, 0, 0, 0
    for _, c in ipairs(contests) do
        if c.win then
            s.winRun, s.lossRun = s.winRun+1, 0
            s.bestWin = math.max(s.bestWin, s.winRun)
            gain = gain + extra(favor, s.winRun, 10*prizes[c.win])
        else
            s.lossRun, s.winRun = s.lossRun+1, 0
            s.drought = math.max(s.drought, s.lossRun)
            cost = cost + extra(curse, s.lossRun, 5)
        end
    end
    s.favor, s.curse = math.floor((gain+50)/100), math.floor((cost+50)/100)
end
local pools = {MS="ms", SR="sr"}
-- Loot history groups main-spec and off-spec under Need. Only award a
-- solo bonus when the local winner is explicitly in the main-spec tier.
local function needTier(row)
    for _, player in ipairs(row[13] or {}) do
        if player[4] == 1 or player[4] == 3 then return player[2] end
    end
end

function addon.weeklyScoreComponents(record, now)
    local reset = addon.historySince("week", now)
    local s, contests = {}, {}
    for _, field in ipairs(fields) do s[field] = 0 end
    for i, row in ipairs(record and record.history or {}) do
        local at, kind, value, outcome = addon.rollFields(row)
        if at >= reset and at <= now and value >= 1 and value <= 100 then
            local link = addon.rowItem(record, row)
            local pool
            if kind == "Manual" and row.rollOff then
                local off = row.rollOff
                link, pool = off.item, pools[off.scorePool]
                outcome = pool and (off.crown == 1 and "win" or off.crown == 2 and "loss")
                    or off.crown == 1 and pools[off.soloPool] and "solo" or nil
            elseif kind == "Need" then
                local tier = needTier(row)
                if tier == 1 or (outcome == "solo" and tier ~= 0) then outcome = nil end
            else
                outcome = nil
            end
            if outcome == "solo" then
                local tier = prize(record, row, link)
                if tier == "raid" then s.soloRaid = s.soloRaid+1
                elseif tier == "dungeon" then s.soloDungeon = s.soloDungeon+1 end
            elseif outcome == "win" or outcome == "loss" then
                local tier = prize(record, row, link)
                if tier then
                    contests[#contests+1] = {at=at, index=i, win=outcome == "win" and tier, value=value, pool=pool}
                end
            end
        end
    end
    table.sort(contests, function(a, b) return a.at < b.at or a.at == b.at and a.index < b.index end)
    addon.weeklyStreaks(s, contests)
    for _, c in ipairs(contests) do
        s.count, s.sum = s.count+1, s.sum+c.value
        if c.pool then
            local count, sum = c.pool .. "Count", c.pool .. "Sum"
            s[count], s[sum] = s[count]+1, s[sum]+c.value
        end
        if c.win then s[c.win] = s[c.win]+1 end
    end
    return s
end

-- Use integer tenths throughout ranking so the displayed ties are real ties.
function addon.weeklyScore(s)
    local wins = s.raid+s.dungeon+s.blue
    local loot = prizes.raid*s.raid+prizes.dungeon*s.dungeon+prizes.blue*s.blue
    -- Each die contributes -1.5 to +1.5 points. Round only the weekly sum.
    local raw = 15 * (s.sum-50.5*s.count) / 49.5
    local dice = math.floor(math.abs(raw)+.5) * (raw < 0 and -1 or 1)
    local losses = s.count-wins
    local cost = 5*losses + s.curse
    local bonus = 20*(s.soloRaid or 0) + 15*(s.soloDungeon or 0)
    local total = 10*loot + s.favor + bonus + dice - cost
    local crown = wins > 0 and total > 0
    local peasant = s.count >= 5 and total < 0
    local ranked = crown or peasant or (total == 0 and (wins > 0 or s.count >= 5))
    return {wins=wins, loot=loot, bonus=bonus, dice=dice, losses=losses, cost=cost, total=total,
        ranked=ranked, crown=crown, peasant=peasant}
end

function addon.scoreRecord(score)
    return ("%+.1f points • %d %s, %d %s"):format(score.total/10,
        score.wins, score.wins == 1 and "win" or "wins",
        score.losses, score.losses == 1 and "loss" or "losses")
end

function addon.weeklyScoreRows(rows)
    local entries, reports, best, worst, crown, peasant = {}, 0
    for _, row in ipairs(rows) do
        local s = row.scorePreview
        -- Earlier reports retain averages but cannot reconstruct ordered streaks.
        local score = row.weeklyScore or (s and s.favor and addon.weeklyScore(s))
        entries[#entries+1] = {row=row, components=s, score=score}
        if score then
            reports = reports+1
            local total = score.total
            if score.ranked then
                best = math.max(best or total, total)
                worst = math.min(worst or total, total)
            end
            if score.crown then crown = math.max(crown or total, total) end
            if score.peasant then peasant = math.min(peasant or total, total) end
        end
    end
    for _, entry in ipairs(entries) do
        local s = entry.score
        if s then
            entry.crown = s.crown and s.total == crown
            entry.peasant = s.peasant and s.total == peasant
        end
    end
    return entries, reports, worst, best
end

local function resetMinute(now)
    return math.floor(addon.historySince("week", now)/60)
end

function addon.encodeWeeklyScore(record, now, revision)
    local s = addon.weeklyScoreComponents(record, now)
    local packet = {"P4", math.floor(now/86400), revision, resetMinute(now)}
    for _, field in ipairs(fields) do packet[#packet+1] = s[field] end
    return table.concat(packet, ":"), s
end

local function possibleDice(count, sum)
    return count >= 0 and sum >= count and sum <= 100*count
end

function addon.acceptWeeklyScore(peer, text, now)
    if not peer or not peer.lockout or type(text) ~= "string" or #text > 128
        or not text:match("^P[1234]:%d[%d:]*%d$") or text:find("::", 1, true) then return end
    local version = tonumber(text:sub(2, 2))
    local values = {}
    for value in text:sub(4):gmatch("%d+") do
        if #value > 10 then return end
        values[#values+1] = tonumber(value)
    end
    if #values ~= ({9, 13, 15, 3+#fields})[version] or values[1] ~= peer.day or values[1] ~= math.floor(now/86400)
        or values[2] ~= peer.revision or math.abs(values[3]-resetMinute(now)) > 1 then return end
    local s = {reset=values[3]}
    for i, field in ipairs(fields) do s[field] = values[i+3] end
    local base = addon.peerStats(peer.week)
    local count, sum = base.Need.count+base.Manual.count, base.Need.sum+base.Manual.sum
    if not possibleDice(s.count, s.sum) or not possibleDice(count-s.count, sum-s.sum)
        or s.raid+s.dungeon+s.blue+s.drought > s.count then return end
    if version >= 2 then
        local manualCount, manualSum = s.msCount+s.srCount, s.msSum+s.srSum
        if version >= 3 and s.soloRaid+s.soloDungeon > count-s.count then return end
        if not possibleDice(s.msCount, s.msSum) or not possibleDice(s.srCount, s.srSum)
            or not possibleDice(base.Manual.count-manualCount, base.Manual.sum-manualSum)
            or not possibleDice(base.Need.count-(s.count-manualCount), base.Need.sum-(s.sum-manualSum))
            or not possibleDice(s.count-manualCount, s.sum-manualSum) then return end
    end
    if version == 4 then
        local wins = s.raid+s.dungeon+s.blue
        local losses = s.count-wins
        if s.bestWin > wins or (wins > 0 and s.bestWin == 0) or (losses > 0 and s.drought == 0)
            or s.winRun > s.bestWin or s.lossRun > s.drought or s.winRun*s.lossRun > 0
            or (s.count > 0 and s.winRun+s.lossRun == 0)
            or s.favor > (s.bestWin > 1 and (wins-1)*extra(favor, s.bestWin, 80)/100 or 0)
            or s.curse > (s.drought > 2 and math.ceil((losses-2)*extra(curse, s.drought, 5)/100) or 0)
            then return end
    end
    local old = peer.scorePreview
    -- A legacy companion cannot supersede a complete report for this snapshot.
    if old and old.favor and version < 4 then return end
    if old and old.reset == s.reset then
        local same = true
        for _, field in ipairs(fields) do if old[field] ~= s[field] then same = false; break end end
        if same then return end
    end
    peer.scorePreview = s
    return true
end

function addon.peerWeeklyScore(peer, now)
    local s = peer.scorePreview
    if s and math.abs(s.reset-resetMinute(now)) <= 1 then return s end
end
