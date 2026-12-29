local _, addon = ...
local off = "Roll-off"

-- Probability a fresh set of n fair dice sums to strictly less than ours.
-- Convolve short runs exactly; use a continuity-corrected normal CDF for long runs.
function addon.luckPercent(n, sum)
    if n <= 16 then
        local p = {[0] = 1}
        for k = 1, n do
            local nextP, window = {}, 0
            for i = k, 100*k do
                window = window + (p[i-1] or 0) - (p[i-101] or 0)
                nextP[i] = window / 100
            end
            p = nextP
        end
        local less = 0
        for i = n, sum-1 do less = less + p[i] end
        return 100 * math.min(1, less)
    end
    local z = (sum - .5 - 50.5*n) / math.sqrt(833.25*n)
    local t = 1 / (1 + .2316419 * math.abs(z))
    local tail = .39894228 * math.exp(-z*z/2) * t * (.31938153 + t * (-.356563782 + t * (1.781477937 + t * (-1.821255978 + t * 1.330274429))))
    return 100 * (z < 0 and tail or 1-tail)
end

local colors = {ff9d9d9d=0, ffffffff=1, ff1eff00=2, ff0070dd=3, ffa335ee=4, ffff8000=5}
local function quality(record, id, link)
    local item = record.byItem and record.byItem[id]
    local color = (link or ""):match("^|c(%x%x%x%x%x%x%x%x)|Hitem:")
    return tonumber((link or ""):match("|cnIQ(%d+):")) or (item and item.quality)
        or (color and colors[color:lower()]) or "unknown"
end

local function result(row, kind, outcome)
    local r = row.rollOff
    if kind == "Manual" then
        if not r then return end
        if r.contestedWin then outcome = "win"
        elseif r.contested and r.crown == 2 then outcome = "loss" end
        return off, outcome, r.field, r.best
    end
    return kind, outcome, row[10], outcome == "win" and row[12] or row[9]
end

local function bucket(t, key)
    if not t[key] then t[key] = {count=0, sum=0, contests=0, wins=0} end
    return t[key]
end

local function merge(dst, src)
    for _, key in ipairs({"count", "sum", "contests", "wins"}) do dst[key] = dst[key] + src[key] end
end

local function tally(q, value, outcome)
    q.count, q.sum = q.count+1, q.sum+value
    if outcome == "win" or outcome == "loss" then q.contests = q.contests+1 end
    if outcome == "win" then q.wins = q.wins+1 end
end

local function odds(groups, n, won)
    local g = bucket(groups, math.min(4, n-1))
    g.contests, g.wins, g.sum = g.contests+1, g.wins+(won and 1 or 0), g.sum+1/n
end

-- Archive only aggregate evidence as the underlying detail expires. No names,
-- links or guild fields. Keep item IDs so personal exclusions remain reversible.
function addon.archiveLuck(record, row)
    local _, kind, value, outcome = addon.rollFields(row)
    if row.at then kind, value, outcome = row.kind, row.value, row.outcome end
    if value <= 0 then return end
    local a = record.luckArchive or {items={}}
    record.luckArchive = a
    local link = row.rollOff and row.rollOff.item or row.item or addon.rowItem(record, row)
    local id = addon.itemID(link) or 0
    if kind == "Manual" or not addon.defaults[id] then addon.addDie(a, "All", value) end
    local name, outcome, n = result(row, kind, outcome)
    if not name then return end
    if name == off then addon.addDie(a, off, value) end
    local item = a.items[id] or {quality=quality(record, id, link)}
    a.items[id] = item
    local q = bucket(item, name)
    tally(q, value, outcome)
    if n and n > 1 and (outcome == "win" or outcome == "loss") then
        q.odds = q.odds or {}
        odds(q.odds, n, outcome == "win")
    end
end

local function copyDice(s)
    if not s then return end
    local copy = {}
    for k,v in pairs(s) do copy[k] = v end
    copy.bins = {unpack(s.bins)}
    return copy
end

function addon.distribution(db, record, stats, scope, now)
    local a = scope == "all" and record and record.luckArchive or {}
    local t = {Need=stats.Need, Greed=stats.Greed, Manual=stats.Manual,
        All=copyDice(a.All), [off]=copyDice(a[off])}
    local since = scope == "all" and 0 or addon.historySince(scope, now)
    for _, row in ipairs(record and record.history or {}) do
        local at, kind, v = addon.rollFields(row)
        if at >= since and v > 0 then
            if kind == "Manual" or not addon.ignored(db, addon.itemID(addon.rowItem(record,row))) then
                addon.addDie(t, "All", v)
            end
            if row.rollOff then addon.addDie(t, off, v) end
        end
    end
    -- Older saves and custom exclusions can preserve totals but not roll order.
    if scope == "all" and record and (record.pruned or record.unindexed) and
        (next(db.filters or {}) or (t.All and t.All.count or 0) ~= (stats.Loot and stats.Loot.count or 0) + (stats.Manual and stats.Manual.count or 0)) then
        t.All = nil
        for _, name in ipairs({"Loot", "Manual"}) do
            local s = stats[name]
            if s then
                if not t.All then t.All = copyDice(s) else
                    local all = t.All
                    for _, k in ipairs({"sum", "count", "ones", "hundreds"}) do all[k] = all[k]+s[k] end
                    for i=1,10 do all.bins[i] = all.bins[i]+s.bins[i] end
                    all.min = all.min and s.min and math.min(all.min, s.min)
                    all.max = all.max and s.max and math.max(all.max, s.max)
                    all.bestHot, all.bestCold = nil, nil
                end
            end
        end
    end
    return t
end

local function nominate(s, title, score, row, name, link, won, detail)
    local old = s.candidates[title]
    score = score + (name == "Greed" and 0 or 20)
    if not old or old.score <= score then
        s.candidates[title] = {title=title, score=score, row=row, kind=name, link=link, won=won, detail=detail}
    end
end

local function highlights(s, row, name, link, won, n, other)
    local v = row[3]
    local score = other and other > 0 and (v .. " vs " .. other) or tostring(v)
    if won then
        if n >= 4 then nominate(s,"Against the odds",60+n,row,name,link,won,"1 in "..n) end
        if v <= 50 then nominate(s,"How did I win?",80-v,row,name,link,won,score) end
    elseif v >= 95 then nominate(s,"Robbed",v+10,row,name,link,won,score)
    elseif v >= 80 then nominate(s,"Heartbreaker",v-10,row,name,link,won,score) end
    if v == other then nominate(s,"Photo finish",75,row,name,link,won,score) end
end

-- Only compare head-to-head contests. In larger fields a third player
-- winning doesn't tell us which of the two would have won a tie.
local function duel(rivals, row, name, link, won)
    local players = row[13]
    if not players then return end
    for _, player in ipairs(players) do
        if player[1] ~= "" and player[3] > 0 and player[4] == (won and 0 or 2)
            and (name == "Greed" and player[2] == 3 or name == "Need" and player[2] ~= 3) then
            local rival = rivals[player[1]] or {wins=0, losses=0}
            rivals[player[1]] = rival
            if won then rival.losses = rival.losses+1 else
                rival.wins = rival.wins+1
                rival.row, rival.name, rival.link = row, name, link
            end
            return
        end
    end
end

local function insight(s)
    local need, greed, raid = s.types.Need, s.types.Greed, s.types[off]
    if need and greed and math.min(need.count,greed.count) >= 5 then
        local gap = greed.sum/greed.count - need.sum/need.count
        if math.abs(gap) >= 10 then
            return gap > 0 and ("Wrong priorities: Greed averages %.1f points above Need."):format(gap)
                or ("Clutch rolls: Need averages %.1f points above Greed."):format(-gap)
        end
    end
    if s.comeback then return s.comeback end
    if raid and raid.contests >= 3 then return ("Raid rolls: You won %d of %d contested roll-offs."):format(raid.wins,raid.contests) end
    local epic, green = s.qualities[4], s.qualities[2]
    if epic and green and math.min(epic.count,green.count) >= 5 then
        local gap = epic.sum/epic.count-green.sum/green.count
        if gap >= 10 then return ("Clutch rolls: Epic averages %.1f points above Uncommon."):format(gap) end
    end
    if s.highLoss >= 2 then return ("So close: You lost %d contests rolling 90 or higher in recent history."):format(s.highLoss) end
    return "Select a row to explore recorded rolls and contest details."
end

function addon.personalLuck(db, record, stats, scope, now, filter)
    local s = {types={}, qualities={}, groups={}, candidates={}, highlights={}, highLoss=0, rows={}}
    local since = addon.historySince(scope, now)
    local all = scope == "all"
    local rivals = {}
    local loot = addon.lootStats(db, record, scope, now)
    s.qualities = loot.qualities
    if loot.finally and loot.finally.count >= 3 then
        local link = addon.rowItem(record, loot.finally.row)
        local item = link and link:match("|h(%[.-%])|h")
        if item then s.comeback = ("Persistence pays: You won %s after %d Need losses."):format(item, loot.finally.count-1) end
    end
    if all and record then
        -- Older lifetime totals do not split outcomes by type.
        for id, item in pairs(record.luckArchive and record.luckArchive.items or {}) do
            if not addon.ignored(db,id) then
                for _, name in ipairs({"Need","Greed",off}) do
                    local q = item[name]
                    if q then
                        merge(bucket(s.types,name),q)
                        if name == off then merge(bucket(s.qualities,item.quality),q) end
                        if not filter or filter == name then
                            for i,g in pairs(q.odds or {}) do merge(bucket(s.groups,i),g) end
                        end
                    end
                end
            end
        end
    end
    for _, row in ipairs(record and record.history or {}) do
        local at, kind, v, outcome = addon.rollFields(row)
        if (all or at >= since) and v > 0 then
            local name, outcome, n, other = result(row,kind,outcome)
            local link = row.rollOff and row.rollOff.item or addon.rowItem(record,row)
            local id = addon.itemID(link)
            if name and not addon.ignored(db,id) then
                local item = record.byItem and record.byItem[id]
                local key = name == off and quality(record,id,link) or (item and item.quality) or "unknown"
                tally(bucket(s.types,name),v,outcome)
                if name == off then tally(bucket(s.qualities,key),v,outcome) end
                if at >= since then
                    for _, group in ipairs({key,name}) do
                        local rows = s.rows[group] or {}
                        s.rows[group], rows[#rows+1] = rows, row
                    end
                    if outcome == "loss" and v >= 90 then s.highLoss = s.highLoss+1 end
                end
                if (not filter or filter == name) and n and n > 1 and (outcome == "win" or outcome == "loss") then
                    odds(s.groups,n,outcome == "win")
                    if at >= since then
                        highlights(s,row,name,link,outcome == "win",n,other)
                        if n == 2 then duel(rivals,row,name,link,outcome == "win") end
                    end
                end
            end
        end
    end
    if all then
        for _, name in ipairs({"Need","Greed"}) do
            if stats[name] then
                local q = bucket(s.types,name)
                q.count, q.sum = stats[name].count, stats[name].sum
            end
        end
    end
    s.total = bucket({},1)
    for _,g in pairs(s.groups) do merge(s.total,g) end
    for player,rival in pairs(rivals) do
        local margin = rival.wins-rival.losses
        if margin >= 3 then
            local detail = rival.wins .. " – " .. rival.losses
            nominate(s,"Nemesis",45+margin,rival.row,rival.name,rival.link,false,detail)
            local entry = s.candidates.Nemesis
            if entry.row == rival.row then entry.player = player end
        end
    end
    local used = {}
    for _, entry in pairs(s.candidates) do
        local old = used[entry.row]
        if not old or old.score < entry.score or old.score == entry.score and old.title > entry.title then used[entry.row] = entry end
    end
    for _, entry in pairs(used) do s.highlights[#s.highlights+1] = entry end
    table.sort(s.highlights,function(a,b) if a.score == b.score then return a.title < b.title end return a.score > b.score end)
    s.insight = insight(s)
    return s
end
