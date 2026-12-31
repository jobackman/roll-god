local _, addon = ...
local day = 86400

local week = 7 * day

-- The countdown is relative to live server time, not necessarily the
-- timestamp being viewed (e.g. demo data or a historical roll).
local function weeklyReset(now)
    local anchor = 4 * day -- Monday UTC fallback for clients without the API
    if C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset and GetServerTime then
        local server = GetServerTime()
        local remaining = C_DateAndTime.GetSecondsUntilWeeklyReset()
        if remaining and remaining >= 0 and remaining <= week then
            anchor = math.floor(server + remaining)
        end
    end
    return now - (now - anchor) % week
end

function addon.epicSince(now)
    return weeklyReset(now) - week
end

local function cutoff(scope, now)
    if scope == "week" then return weeklyReset(now) end
    return math.floor(now / day) * day
end

function addon.historySince(scope, now)
    return scope == "all" and now - 30*day or cutoff(scope, now)
end

-- Both guild awards use the same confirmed, contested Need outcomes.
-- Modern links carry a quality token; older links use standard item colors.
local rareOrBetterColors = {
    ["ff0070dd"] = true, ["ffa335ee"] = true, ["ffff8000"] = true,
    ["ffe6cc80"] = true, ["ff00ccff"] = true,
}
function addon.guildRareItem(record, link, checkCache)
    local id = addon.itemID(link)
    if not id or addon.ignored(nil, id, true) then return end
    local indexed = record.byItem and record.byItem[id]
    local quality = tonumber(link:match("^|cnIQ(%d+):")) or (indexed and indexed.quality)
    local color = not quality and link:match("^|c(%x%x%x%x%x%x%x%x)|Hitem:")
    -- Live celebrations can resolve plain links from the item cache. Crown
    -- totals must remain reproducible from saved data alone.
    if checkCache and not quality and not color and C_Item and C_Item.GetItemInfo then
        local _, _, cached = C_Item.GetItemInfo(id)
        if not issecretvalue(cached) and type(cached) == "number" then quality = cached end
    end
    return (quality and quality >= 3) or (color and rareOrBetterColors[color:lower()])
end

function addon.crownResult(record, row)
    local _, kind, _, outcome = addon.rollFields(row)
    if row.at then kind, outcome = row.kind, row.outcome end
    if kind == "Need" and (outcome == "win" or outcome == "loss")
        and addon.guildRareItem(record, row.item or addon.rowItem(record, row)) then
        return outcome == "win" and 1 or 2
    end
end

function addon.crownRollOffWin(record, row)
    local link = row.rollOff
    if not link or link.contestedWin ~= true then return end
    local _, kind = addon.rollFields(row)
    return (row.kind or kind) == "Manual" and addon.guildRareItem(record, link.item)
end

function addon.crownStats(record, now, scope)
    local all = record and record.rareNeedArchive or {}
    local results = {all = {all[1] or 0, all[2] or 0}, week = {0, 0}, today = {0, 0}}
    local rollOffs = {all = record and record.crownRollOffArchive or 0, week = 0, today = 0}
    local today, week = cutoff("today", now), cutoff("week", now)
    local rows = record and record.history or {}
    local since = scope == "today" and today or scope == "week" and week or 0
    for i = #rows, 1, -1 do
        local row = rows[i]
        if row[1] < since then break end
        local result = addon.crownResult(record, row)
        if result then
            results.all[result] = results.all[result] + 1
            if row[1] >= week then results.week[result] = results.week[result] + 1 end
            if row[1] >= today then results.today[result] = results.today[result] + 1 end
        elseif addon.crownRollOffWin(record, row) then
            rollOffs.all = rollOffs.all + 1
            if row[1] >= week then rollOffs.week = rollOffs.week + 1 end
            if row[1] >= today then rollOffs.today = rollOffs.today + 1 end
        end
    end
    for period, counts in pairs(results) do counts[1] = counts[1] + rollOffs[period] end
    if scope then return results[scope], rollOffs[scope] end
    return results, rollOffs
end

function addon.epicNeedLoss(record, row)
    local _, kind, value, outcome = addon.rollFields(row)
    if row.at then kind, value, outcome = row.kind, row.value, row.outcome end
    if kind ~= "Need" or outcome ~= "loss" or value <= 0 then return end
    local link = row.item or addon.rowItem(record, row)
    local id = addon.itemID(link)
    if not id or addon.ignored(nil, id, true) then return end
    local item = record.byItem and record.byItem[id]
    local quality = item and item.quality or tonumber(link:match("|cnIQ(%d+):"))
    if quality == 4 then return value end
end

function addon.epicLossStats(record, now, scope)
    local archive = record and record.epicLossArchive or {}
    local stats = {all = {archive[1] or 0, archive[2] or 0}, week = {0, 0}, today = {0, 0}}
    local today, week = cutoff("today", now), cutoff("week", now)
    local since = scope == "today" and today or scope == "week" and week or 0
    local rows = record and record.history or {}
    for i = #rows, 1, -1 do
        local row = rows[i]
        if row[1] < since then break end
        local value = addon.epicNeedLoss(record, row)
        if value then
            stats.all[1], stats.all[2] = stats.all[1] + 1, stats.all[2] + value
            if row[1] >= week then stats.week[1], stats.week[2] = stats.week[1] + 1, stats.week[2] + value end
            if row[1] >= today then stats.today[1], stats.today[2] = stats.today[1] + 1, stats.today[2] + value end
        end
    end
    return scope and stats[scope] or stats
end

local function streak(s, value)
    s.hot = value > 75 and s.hot + 1 or 0
    s.cold = value < 25 and s.cold + 1 or 0
    s.bestHot = math.max(s.bestHot, s.hot)
    s.bestCold = math.max(s.bestCold, s.cold)
end

local function add(totals, kind, value)
    local s = totals[kind]
    if not s then
        s = { count = 0, sum = 0, min = value, max = value, ones = 0, hundreds = 0,
            hot = 0, cold = 0, bestHot = 0, bestCold = 0, bins = {0,0,0,0,0,0,0,0,0,0} }
        totals[kind] = s
    end
    s.count = s.count + 1
    s.sum = s.sum + value
    s.min = math.min(s.min, value)
    s.max = math.max(s.max, value)
    if value == 1 then s.ones = s.ones + 1 end
    if value == 100 then s.hundreds = s.hundreds + 1 end
    local bin = math.ceil(value / 10)
    s.bins[bin] = s.bins[bin] + 1
    streak(s, value)
end

addon.addDie = add

local function accumulate(totals, kind, value)
    add(totals, kind, value)
    if kind ~= "Manual" then add(totals, "Loot", value) end
end

-- These two quest/reputation drops were verified in Forever's Stratholme loot.
-- The guild rule is fixed. Personal false overrides explicitly include a default.
addon.defaults = {[12735] = "Frayed Abomination Stitching", [12843] = "Corruptor's Scourgestone"}
function addon.ignored(db, id, guild)
    if not id then return false end
    if not guild and db.filters and db.filters[id] ~= nil then return db.filters[id] end
    return addon.defaults[id] ~= nil
end

function addon.filter(db, id, ignore)
    db.filters = db.filters or {}
    if ignore == (addon.defaults[id] ~= nil) then db.filters[id] = nil else db.filters[id] = ignore end
end

-- Per-item lifetime contribution: count, sum, min, max, ones, hundreds, ten bins.
-- Keep it even when its last link drops out of 30-day history.
local function indexItem(record, roll, resultOnly)
    if roll.kind == "Manual" then return end
    local id = addon.itemID(roll.item) or 0
    -- Preserve exact default streaks independently of raw totals. Arbitrary
    -- personal subsets cannot recover the order of already pruned results.
    if not resultOnly and roll.value > 0 and not addon.defaults[id] then
        record.standard = record.standard or {}
        for _, name in ipairs({roll.kind, "Loot"}) do
            local s = record.standard[name] or {hot = 0, cold = 0, bestHot = 0, bestCold = 0}
            streak(s, roll.value)
            record.standard[name] = s
        end
    end
    record.byItem = record.byItem or {}
    local item = record.byItem[id] or {}
    record.byItem[id] = item
    if id > 0 and not item.quality then item.quality = tonumber(roll.item:match("|cnIQ(%d+):")) end
    if id > 0 and not item.class and C_Item and C_Item.GetItemInfoInstant then
        local _, _, _, _, _, class, subclass = C_Item.GetItemInfoInstant(id)
        item.class, item.subclass = class, subclass
    end
    if roll.value > 0 and not resultOnly then
        local v = roll.value
        local s = item[roll.kind] or {0,0,v,v,0,0,0,0,0,0,0,0,0,0,0,0}
        item[roll.kind] = s
        s[1], s[2] = s[1]+1, s[2]+v
        s[3], s[4] = math.min(s[3], v), math.max(s[4], v)
        if v == 1 then s[5] = s[5]+1 elseif v == 100 then s[6] = s[6]+1 end
        local bin = 6 + math.ceil(v/10)
        s[bin] = s[bin]+1
    end
    if roll.outcome then
        item[roll.outcome] = (item[roll.outcome] or 0) + 1
        addon.updateItemStreak(item, roll.outcome)
    end
end

-- Numeric averages include unresolved rolls. Win rates only use confirmed
-- contested results; never count a priority loss as a roll of zero.
function addon.lootStats(db, record, scope, now, guild)
    local s = {qualities = {}}
    if not record then return s end
    local function add(quality, count, sum, wins, losses, solo)
        if count == 0 then return end
        local key = quality and quality >= 0 and quality <= 8 and quality or "unknown"
        local q = s.qualities[key] or {count = 0, sum = 0, wins = 0, contests = 0, solo = 0}
        q.count, q.sum = q.count + count, q.sum + sum
        q.wins, q.contests, q.solo = q.wins + wins, q.contests + wins + losses, q.solo + solo
        s.qualities[key] = q
    end
    local items = record.byItem or {}
    if scope == "all" then
        for id, item in pairs(items) do
            if not addon.ignored(db, id, guild) then
                local n, g = item.Need or {}, item.Greed or {}
                add(item.quality, (n[1] or 0) + (g[1] or 0), (n[2] or 0) + (g[2] or 0),
                    item.win or 0, item.loss or 0, item.solo or 0)
            end
        end
    end

    -- Stories need ordered evidence, not lifetime sums. Group variants by
    -- item ID but keep the exact row for the highlighted drop. Newest wins ties.
    if guild and scope == "all" then return s end
    local since = addon.historySince(scope, now)
    local attempts = {}
    local function best(key, count, row)
        local old = s[key]
        if not old or count > old.count or (count == old.count and row[1] > old.row[1]) then
            s[key] = {count = count, row = row}
        end
    end
    for _, row in ipairs(record.history or {}) do
        local at, kind, value, outcome = addon.rollFields(row)
        if at >= since and kind ~= "Manual" and value > 0 then
            local link = addon.rowItem(record, row)
            local id = addon.itemID(link)
            if not addon.ignored(db, id, guild) then
                local item = items[id] or {}
                if scope ~= "all" then
                    add(item.quality or (link and tonumber(link:match("|cnIQ(%d+):"))), 1, value,
                        outcome == "win" and 1 or 0, outcome == "loss" and 1 or 0, outcome == "solo" and 1 or 0)
                end
                if id and not guild then
                    local a = attempts[id]
                    if not a then
                        -- Even after pruning, a higher numeric total than known losses
                        -- proves we cannot describe every attempt as a loss.
                        local total = (item.Need and item.Need[1] or 0) + (item.Greed and item.Greed[1] or 0)
                        a = {contests = 0, streak = 0, onlyLosses = scope ~= "all" or total == (item.loss or 0)}
                        attempts[id] = a
                    end
                    if outcome == "loss" or outcome == "win" then
                        a.contests = a.contests + 1
                        if a.contests >= 2 then best("most", a.contests, row) end
                    end
                    if outcome == "loss" then
                        -- Greed losses neither advance nor interrupt a Need chase.
                        if kind == "Need" then a.streak, a.last = a.streak + 1, row end
                    else
                        if kind == "Need" and outcome == "win" and a.streak > 0 then
                            best("finally", a.streak + 1, row)
                        end
                        -- Any win (even Greed or solo) or unknown breaks the chain.
                        a.streak, a.onlyLosses = 0, false
                    end
                end
            end
        end
    end
    for _, a in pairs(attempts) do
        if a.onlyLosses and a.streak >= 2 then best("chasing", a.streak, a.last) end
    end
    return s
end

-- Only summary counts survive history pruning. Keep margins, personal ties
-- and identifiable winners scoped to the retained history, even on All Time.
function addon.contestStats(db, record, scope, now, highlightKind)
    local s = {win = 0, loss = 0, solo = 0, priority = 0, tiesWon = 0, tiesLost = 0,
        rivals = {}, most = 0}
    local since = addon.historySince(scope, now)
    if scope == "all" then
        for id, item in pairs(record and record.byItem or {}) do
            if not addon.ignored(db, id) then
                for _, key in ipairs({"win", "loss", "solo", "priority"}) do
                    s[key] = s[key] + (item[key] or 0)
                end
            end
        end
    end
    local rivals = {}
    local rows = record and record.history or {}
    for i = #rows, 1, -1 do
        local row = rows[i]
        local at, kind, value, outcome = addon.rollFields(row)
        if at >= since and outcome and not addon.ignored(db, addon.itemID(addon.rowItem(record, row))) then
            if scope ~= "all" then s[outcome] = s[outcome] + 1 end
            -- Lifetime counts combine both choices; only filter the dated highlights.
            if (not highlightKind or kind == highlightKind) and (outcome == "win" or outcome == "loss") then
                local roll = addon.readRoll(record, row)
                if outcome == "win" and roll.runner and roll.runner > 0 then
                    local gap = value - roll.runner
                    if gap == 0 then s.tiesWon = s.tiesWon + 1 end
                    if not s.narrow or gap < s.narrow.gap then s.narrow = {gap = gap, roll = roll, row = row} end
                    if not s.wide or gap > s.wide.gap then s.wide = {gap = gap, roll = roll, row = row} end
                elseif outcome == "loss" then
                    local gap = roll.winning - value
                    -- Two other players can tie for first without us.
                    if gap == 0 then s.tiesLost = s.tiesLost + 1 end
                    if not s.close or gap < s.close.gap then s.close = {gap = gap, roll = roll, row = row} end
                    local winner = roll.players and roll.players[1]
                    if winner and winner[4] == 2 and winner[1] ~= "" then
                        local name = winner[1]
                        rivals[name] = (rivals[name] or 0) + 1
                        s.most = math.max(s.most, rivals[name])
                    end
                end
            end
        end
    end
    for name, count in pairs(rivals) do if count == s.most then s.rivals[#s.rivals+1] = name end end
    table.sort(s.rivals)
    s.count = s.win + s.loss
    return s
end

-- The Overview is a snapshot, not another lifetime leaderboard.
function addon.rollStory(db, record, scope, now)
    local since = math.max(addon.historySince(scope, now), addon.historySince("all", now))
    local rows, recent, latest = record and record.history or {}, {}, {}
    for i = #rows, 1, -1 do
        local row = rows[i]
        local at, kind, value = addon.rollFields(row)
        if at < since then break end
        if at <= now and (kind == "Need" or kind == "Greed") and value > 0
            and not addon.ignored(db, addon.itemID(addon.rowItem(record, row))) then
            recent[#recent+1] = row
            if #latest < 5 then table.insert(latest, 1, {kind = kind, value = value}) end
            if #recent == 20 then break end
        end
    end

    local moment, losses, hot = nil, 0, 0
    for i = #recent, 1, -1 do
        local row = recent[i]
        local _, _, value, outcome = addon.rollFields(row)
        hot = value > 75 and hot + 1 or 0
        if outcome == "win" or outcome == "loss" then
            local roll = addon.readRoll(record, row)
            if outcome == "win" then
                if losses >= 3 then
                    moment = {kind = "comeback", roll = roll, count = losses}
                elseif roll.runner and roll.runner > 0 and value - roll.runner == 1 then
                    moment = {kind = "closeWin", roll = roll}
                end
                losses = 0
            else
                if roll.winning and roll.winning - value == 1 then
                    moment = {kind = "closeLoss", roll = roll}
                end
                losses = losses + 1
            end
        end
    end
    if not moment and hot >= 3 then moment = {kind = "hot", count = hot} end
    return moment, latest
end

function addon.updateItemStreak(item, outcome)
    if outcome == "loss" then
        item.streak = (item.streak or 0)+1
        item.longest = math.max(item.longest or 0, item.streak)
    elseif outcome == "win" then
        item.streak = 0
    end
end

-- Attach evidence to an existing numeric roll without changing its totals.
function addon.attachResult(record, row, roll)
    addon.setResult(row, roll)
    indexItem(record, roll, true)
end

local function runRoll(run, roll)
    if roll.value == 0 then return end
    local id = addon.itemID(roll.item)
    if not addon.defaults[id] then accumulate(run.totals, roll.kind, roll.value) end
    if roll.kind == "Manual" then return end
    -- Retained visits can outlive item links in the history dictionary.
    -- Store enough to recalculate personal highlights, never peer details.
    run.dice = run.dice or {}
    run.dice[#run.dice+1] = {id or 0, roll.kind == "Need" and 1 or 2, roll.value}
    local h = {kind = roll.kind, value = roll.value, item = roll.item}
    if not run.high or h.value > run.high.value then run.high = h end
    if not run.low or h.value < run.low.value then run.low = h end
end

-- Only retained outcomes can tell us what was won. Never infer a loss from
-- an unmatched roll or carry player details into a shared run report.
function addon.runLoot(db, run, now)
    local function counts()
        return {attempts = 0, wins = 0, losses = 0, blocked = 0, unknown = 0}
    end
    local s = {Need = counts(), Greed = counts(), won = {}}
    local since = now - 30*day
    s.partial = run.started < since
    s.expired = run.ended and run.ended < since
    local record = db.records[run.key]
    local rows = record and record.history or {}
    for i = #rows, 1, -1 do
        local row = rows[i]
        local at, kind, value, outcome = addon.rollFields(row)
        local c = s[kind]
        if at >= since and row[6] == run.id and c and not addon.ignored(db, addon.itemID(addon.rowItem(record, row))) then
            local roll = addon.readRoll(record, row)
            roll.row = row
            c.attempts = c.attempts + 1
            if outcome == "win" or outcome == "solo" then
                c.wins = c.wins + 1
                s.won[#s.won+1] = roll
            elseif outcome == "loss" then
                c.losses = c.losses + 1
            elseif outcome == "priority" then
                c.blocked = c.blocked + 1
            else
                c.unknown = c.unknown + 1
            end
            if kind == "Need" then
                local lost = outcome == "loss"
                local other = lost and roll.winning or outcome == "win" and roll.runner
                if other and other > 0 then
                    local key = lost and "close" or "narrow"
                    roll.gap = math.abs(value - other)
                    if not s[key] or roll.gap < s[key].gap then s[key] = roll end
                end
            end
        end
    end
    return s
end

function addon.personalRun(db, run)
    if not run.dice then return run.totals, run.high, run.low end
    local totals, high, low = {Manual = run.totals.Manual}
    local record = db.records[run.key]
    local function linkFor(id, kind, value)
        for _, h in ipairs({run.high, run.low}) do
            if h.kind == kind and h.value == value and (addon.itemID(h.item) or 0) == id then return h.item end
        end
        for _, row in ipairs(record and record.history or {}) do
            if row[6] == run.id and row[3] == value then
                local link = addon.rowItem(record, row)
                if addon.itemID(link) == id then return link end
            end
        end
        if id > 0 then return "Item " .. id end
    end
    for _, die in ipairs(run.dice) do
        local id, kind, value = die[1], die[2] == 1 and "Need" or "Greed", die[3]
        if not addon.ignored(db, id) then
            accumulate(totals, kind, value)
            local h = {kind = kind, value = value, id = id}
            if not high or value > high.value then high = h end
            if not low or value < low.value then low = h end
        end
    end
    if high then high.item = linkFor(high.id, high.kind, high.value) end
    if low then low.item = linkFor(low.id, low.kind, low.value) end
    return totals, high, low
end

-- Recover every still-identifiable item before pruning v1/v2 history. Never
-- invent IDs or results for already expired rolls. Only rebuild complete runs.
function addon.upgradeItems(db)
    local visits = {}
    for _, record in pairs(db.records) do
        record.byItem, record.standard = nil, nil
        local numeric = 0
        for _, row in ipairs(record.history) do
            local roll = row.at and row or addon.readRoll(record, row)
            indexItem(record, roll)
            if roll.value > 0 then numeric = numeric+1 end
            if roll.runID then
                local list = visits[roll.runID] or {}
                list[#list+1] = roll
                visits[roll.runID] = list
            end
        end
        record.unindexed = numeric < record.revision or nil
    end
    for _, run in ipairs(db.runs or {}) do
        local list = visits[run.id]
        local totals = run.totals or {}
        if list and #list == (totals.Loot and totals.Loot.count or 0) + (totals.Manual and totals.Manual.count or 0) then
            run.totals, run.high, run.low, run.dice = {}, nil, nil, nil
            for _, roll in ipairs(list) do runRoll(run, roll) end
        end
    end
end

-- The numeric chat line normally precedes the final drop. Enrich its existing
-- row in place; either source may arrive first or repeat, including after reload.
function addon.record(db, key, roll)
    local record = db.records[key]
    if not record then
        record = { history = {}, totals = {}, revision = 0 }
        db.records[key] = record
    end
    if roll.handle then
        for i = #record.history, 1, -1 do
            local row = record.history[i]
            if roll.at - row[1] > 600 then break end
            if row[7] == roll.handle then
                if row[8] or not roll.outcome or row[3] ~= roll.value
                    or addon.itemID(addon.rowItem(record, row)) ~= addon.itemID(roll.item) then return end
                addon.attachResult(record, row, roll)
                return "updated", row
            end
        end
    end
    local previous = record.history[#record.history]
    if previous and addon.rollFields(previous) < cutoff("today", roll.at) then addon.pruneHistory(record, roll.at) end
    local run = db.runs and db.runs[1]
    if run and not run.ended and not run.outside and run.key == key then
        roll.runID = run.id
        runRoll(run, roll)
    end
    indexItem(record, roll)
    local row = addon.appendRoll(record, roll)
    if roll.value == 0 then return "updated", row end -- priority loss, not a bad roll
    accumulate(record.totals, roll.kind, roll.value)
    record.revision = record.revision + 1
    return "new", row
end

local function subtract(totals, kind, contribution)
    local s = totals[kind]
    s.count, s.sum = s.count-contribution[1], s.sum-contribution[2]
    if s.count == 0 then totals[kind] = nil; return end
    s.ones, s.hundreds = s.ones-contribution[5], s.hundreds-contribution[6]
    for i = 1, 10 do s.bins[i] = s.bins[i]-contribution[6+i] end
    -- Exact order no longer exists after pruning.
    s.bestHot, s.bestCold, s.hot, s.cold = nil, nil, nil, nil
    s.min, s.max = nil, nil
end

local function lifetime(db, record, guild)
    local totals = {}
    for kind, raw in pairs(record.totals) do
        local s = {}
        for k, v in pairs(raw) do s[k] = v end
        s.bins = {unpack(raw.bins)}
        totals[kind] = s
    end
    for id, item in pairs(record.byItem) do
        if addon.ignored(db, id, guild) then
            for _, kind in ipairs({"Need", "Greed"}) do
                if item[kind] then
                    subtract(totals, kind, item[kind])
                    subtract(totals, "Loot", item[kind])
                end
            end
        end
    end
    if not record.unindexed then
        if guild or not next(db.filters or {}) then
            for name, s in pairs(record.standard or {}) do
                totals[name].bestHot, totals[name].bestCold = s.bestHot, s.bestCold
            end
        end
        for id, item in pairs(record.byItem) do
            if not addon.ignored(db, id, guild) then
                for _, kind in ipairs({"Need", "Greed"}) do
                    local part = item[kind]
                    if part then
                        for _, name in ipairs({kind, "Loot"}) do
                            local s = totals[name]
                            s.min, s.max = math.min(s.min or 101, part[3]), math.max(s.max or 0, part[4])
                        end
                    end
                end
            end
        end
    end
    return totals
end

function addon.stats(db, key, scope, now, guild)
    local record = db.records[key]
    if not record then return {} end
    local since = cutoff(scope, now)
    if scope == "all" then
        local filtered = false
        for id in pairs(addon.defaults) do
            if record.byItem and record.byItem[id] and addon.ignored(db, id, guild) then filtered = true end
        end
        if not guild then
            for id, ignore in pairs(db.filters or {}) do
                if ignore and record.byItem and record.byItem[id] then filtered = true; break end
            end
        end
        if not filtered then return record.totals end
        if record.pruned or record.unindexed then return lifetime(db, record, guild) end
        since = 0
    end
    local totals = {}
    for _, row in ipairs(record.history) do
        local at, kind, value = addon.rollFields(row)
        if at >= since and value > 0 and not addon.ignored(db, addon.itemID(addon.rowItem(record, row)), guild) then
            accumulate(totals, kind, value)
        end
    end
    return totals
end
