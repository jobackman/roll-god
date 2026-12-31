local _, addon = ...

-- All point calculations use these rules, including the offline simulator.
local rules = {
    divisor=10, quality={[3]=0.5, [4]=1, [5]=1.5},
    minLevel=1, minSoloQuality=4, solo=0.25, loss=0.20,
    winStep=0.10, winCap=2, lossStep=0.05, lossFloor=0.50,
    favor={1, 1.2, 1.4, 1.7, 2},
    curse={1, 1, 1.2, 1.4, 1.7, 2, 2.5, 3, 3.5, 4},
    diceMax=1.5, cursedMinimum=5,
}
addon.weeklyRules = rules

function addon.weeklyItemValue(level, quality)
    if level and level >= rules.minLevel and rules.quality[quality] then
        return level / rules.divisor * rules.quality[quality]
    end
end

local qualities = {ff0070dd=3, ffa335ee=4, ffff8000=5}
local pending = {}
function addon.weeklyItemLoaded(id)
    if pending[id] then
        pending[id] = nil
        return true
    end
end

local function prize(record, row, link)
    local place = record.places and record.places[row[4]]
    if not place or (place[2] ~= "raid" and place[2] ~= "party") then return end
    local id = addon.itemID(link)
    if not id or addon.ignored(nil, id, true) then return end
    local item = record.byItem and record.byItem[id]
    local color = link:match("^|c(%x%x%x%x%x%x%x%x)|Hitem:")
    local quality = tonumber(link:match("^|cnIQ(%d+):")) or (item and item.quality)
        or (color and qualities[color:lower()])
    if quality and not rules.quality[quality] then return end
    -- Keep resolved metadata on the actual award (manual associations can change).
    local award = row.rollOff or row
    quality = quality or award.scoreQuality
    if (not award.itemLevel or not quality) and C_Item and C_Item.GetItemInfo then
        local _, _, cached, level = C_Item.GetItemInfo(link)
        if not (issecretvalue and (issecretvalue(level) or issecretvalue(cached))) then
            if type(level) == "number" and level > 0 then award.itemLevel = level end
            if not quality and type(cached) == "number" then
                quality, award.scoreQuality = cached, cached
            end
        end
        if not award.itemLevel or not quality then pending[id] = true end
    end
    local base = addon.weeklyItemValue(award.itemLevel, quality)
    if not base then return end
    return quality == 3 and "blue" or place[2] == "raid" and "raid" or "dungeon", base, quality
end

local fields = {"raid", "dungeon", "blue", "count", "sum", "drought", "msCount", "msSum", "srCount", "srSum", "soloRaid", "soloDungeon",
    "bestWin", "winRun", "lossRun", "favor", "curse", "loot", "penalty", "bonus"}

local function tenths(points)
    return math.floor(points*10 + 0.500000001)
end

local function multiplier(curve, run)
    return curve[math.min(run, #curve)]
end

local function contestValue(base, win, field, run)
    local extra = math.max(0, (field or 2)-2)
    local crowd = win and math.min(rules.winCap, 1+rules.winStep*extra)
        or math.max(rules.lossFloor, 1-rules.lossStep*extra)
    local streak = multiplier(win and rules.favor or rules.curse, run)
    local value = base * (win and 1 or rules.loss) * crowd
    return value, value * (streak-1), crowd, streak
end

local function soloValue(base, quality)
    if quality >= rules.minSoloQuality then return base*rules.solo end
end

-- Input is chronological. Keep full precision until each weekly component
-- is complete; the displayed components then add up to the ranked total.
function addon.weeklyStreaks(s, contests)
    local loot, penalty, gain, cost = 0, 0, 0, 0
    s.winRun, s.lossRun, s.bestWin, s.drought = 0, 0, 0, 0
    for _, c in ipairs(contests) do
        local run = (c.win and s.winRun or s.lossRun) + 1
        local value, effect = contestValue(c.base, c.win, c.field, run)
        if c.win then
            s.winRun, s.lossRun = run, 0
            s.bestWin = math.max(s.bestWin, run)
            loot, gain = loot + value, gain + effect
        else
            s.lossRun, s.winRun = run, 0
            s.drought = math.max(s.drought, run)
            penalty, cost = penalty + value, cost + effect
        end
    end
    s.loot, s.penalty = tenths(loot), tenths(penalty)
    s.favor, s.curse = tenths(gain), tenths(cost)
    s.bonus = s.bonus or 0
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
    local s, contests, solo = {}, {}, 0
    for _, field in ipairs(fields) do s[field] = 0 end
    for i, row in ipairs(record and record.history or {}) do
        local at, kind, value, outcome = addon.rollFields(row)
        if at >= reset and at <= now and value >= 1 and value <= 100 then
            local link = addon.rowItem(record, row)
            local pool
            local field = row[10]
            if kind == "Manual" and row.rollOff then
                local off = row.rollOff
                link, pool, field = off.item, pools[off.scorePool], off.scoreField
                outcome = pool and (off.crown == 1 and "win" or off.crown == 2 and "loss")
                    or off.crown == 1 and pools[off.soloPool] and "solo" or nil
            elseif kind == "Need" then
                local tier = needTier(row)
                if tier == 1 or (outcome == "solo" and tier ~= 0) then outcome = nil end
            else
                outcome = nil
            end
            if outcome == "solo" or outcome == "win" or outcome == "loss" then
                local tier, base, quality = prize(record, row, link)
                if tier and outcome == "solo" then
                    local points = soloValue(base, quality)
                    if points then
                        local key = tier == "raid" and "soloRaid" or "soloDungeon"
                        s[key] = s[key]+1
                        solo = solo + points
                    end
                elseif tier then
                    contests[#contests+1] = {at=at, index=i, win=outcome == "win" and tier,
                        value=value, pool=pool, base=base, field=field}
                end
            end
        end
    end
    s.bonus = tenths(solo)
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
    local loot, bonus = s.loot, s.bonus
    local raw = rules.diceMax * (s.sum-50.5*s.count) / 49.5
    local dice = tenths(math.abs(raw)) * (raw < 0 and -1 or 1)
    local losses = s.count-wins
    local cost = s.penalty + s.curse
    local total = loot + s.favor + bonus + dice - cost
    local crown = wins > 0 and total > 0
    local enough = s.count >= rules.cursedMinimum
    local peasant = enough and total < 0
    local ranked = crown or peasant or (total == 0 and (wins > 0 or enough))
    return {wins=wins, loot=loot, bonus=bonus, dice=dice, losses=losses, cost=cost, total=total,
        ranked=ranked, crown=crown, peasant=peasant}
end

-- Price one hypothetical result, not the preceding rolls in its streak.
-- Round each component as if it were the only contribution this week.
function addon.weeklyExample(level, quality, field, win, run, die)
    local base = addon.weeklyItemValue(level, quality)
    local s = {raid=0, dungeon=0, blue=0, count=0, sum=0, loot=0, bonus=0, penalty=0, favor=0, curse=0}
    local crowd, streak
    if field == 1 then
        s.bonus = tenths(soloValue(base, quality) or 0)
    else
        local value, effect
        value, effect, crowd, streak = contestValue(base, win, field, run)
        s.count, s.sum = 1, die
        if win then
            s.raid, s.loot, s.favor = 1, tenths(value), tenths(effect)
        else
            s.penalty, s.curse = tenths(value), tenths(effect)
        end
    end
    return addon.weeklyScore(s), s, base, crowd, streak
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
        -- Older reports lack item-level and competition-adjusted points.
        local score = row.weeklyScore or (s and s.loot and addon.weeklyScore(s))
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
    local packet = {"P5", math.floor(now/86400), revision, resetMinute(now)}
    for _, field in ipairs(fields) do packet[#packet+1] = s[field] end
    return table.concat(packet, ":"), s
end

local function possibleDice(count, sum)
    return count >= 0 and sum >= count and sum <= 100*count
end

function addon.acceptWeeklyScore(peer, text, now)
    if not peer or not peer.lockout or type(text) ~= "string" or #text > 240
        or not text:match("^P[12345]:%d[%d:]*%d$") or text:find("::", 1, true) then return end
    local version = tonumber(text:sub(2, 2))
    local values = {}
    for value in text:sub(4):gmatch("%d+") do
        if #value > 10 then return end
        values[#values+1] = tonumber(value)
    end
    if #values ~= ({9, 13, 15, 20, 3+#fields})[version] or values[1] ~= peer.day or values[1] ~= math.floor(now/86400)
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
    if version == 5 then
        local wins = s.raid+s.dungeon+s.blue
        local losses = s.count-wins
        -- Bound aggregate claims even though peers never share item links.
        local maxBase = 1000 * math.max(rules.quality[3], rules.quality[4], rules.quality[5]) / rules.divisor
        if s.bestWin > wins or (wins > 0 and s.bestWin == 0) or (losses > 0 and s.drought == 0)
            or s.winRun > s.bestWin or s.lossRun > s.drought or s.winRun*s.lossRun > 0
            or (s.count > 0 and s.winRun+s.lossRun == 0)
            or s.loot > tenths(wins*maxBase*rules.winCap)
            or s.penalty > tenths(losses*maxBase*rules.loss)
            or s.bonus > tenths((s.soloRaid+s.soloDungeon)*maxBase*rules.solo)
            or s.favor > math.ceil(s.loot*(multiplier(rules.favor, math.max(1,s.bestWin))-1))
            or s.curse > math.ceil((s.penalty+0.5)*(multiplier(rules.curse, math.max(1,s.drought))-1))
            then return end
    end
    local old = peer.scorePreview
    if old and old.loot and math.abs(old.reset-resetMinute(now)) <= 1 and version < 5 then return end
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
