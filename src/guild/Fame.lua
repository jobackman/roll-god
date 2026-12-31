local _, addon = ...

-- Keep expired evidence separate from live rows: a late winner or roll-off
-- can change a retained contest, and repainting must never count it twice.
local function snapshot(e)
    return {name=e.name, value=e.value, field=e.field, at=e.at, place=e.place,
        item=e.item, link=e.link, kind=e.kind, winning=e.winning, score=e.score, runner=e.runner}
end

local function offer(board, key, e, score)
    local old = board[key]
    if old and score <= old.score then return end
    local best = snapshot(e)
    best.score, best.row, best.previous = score, e.row, old and snapshot(old)
    board[key] = best
end

-- Use the full comparable pool, not just named guildmates. The reporter
-- need not be the winner. Remove exactly one winning die, even in a tie.
local function fieldRecords(board, e, dice)
    if not dice or #dice ~= e.field or e.value ~= e.winning then return end
    local runner, lowest, ties = 0, 100, 0
    for _,die in ipairs(dice) do
        local n = tonumber(die)
        if not n or n < 1 or n > e.value then return end
        if n == e.value then ties = ties+1 end
        if n ~= e.value or ties > 1 then runner = math.max(runner, n) end
        lowest = math.min(lowest, n)
    end
    if ties == 0 then return end
    e.runner = runner
    local margin = e.value-runner
    if margin > 0 then offer(board, 'landslide', e, margin) end
    if margin == 1 then offer(board, 'hair', e, e.field) end
    if ties > 1 then offer(board, 'tie', e, ties) end
    if e.field >= 3 then offer(board, 'strong', e, lowest) end
end

local function result(board, e, won, dice)
    if won then
        offer(board, 'crowd', e, e.field)
        offer(board, 'low', e, -e.value)
        if e.value <= 25 then offer(board, 'miracle', e, e.field) end
        fieldRecords(board, e, dice)
    else
        offer(board, 'loss', e, e.value)
    end
end

-- A guild record needs a named roller, not a guess from an anonymous die.
-- Duplicate witnesses cannot improve a high-water mark with an equal score.
local function report(board, r, retained)
    if r.award == "O" or not r.opponents or r.opponents < 1 or r.winning < 1 then return end
    local e = {field=r.opponents+1, at=r.at, place=r.place, item=r.item, winning=r.winning,
        kind=r.award == 'S' and 'SR' or r.rollOff and 'Roll-off' or r.award == 'D' and 'Greed' or 'Need',
        row=retained and r.id or nil}
    local dice = addon.epicDice(r)
    dice[#dice+1] = r.value
    for _, p in ipairs(addon.epicParticipants({r})) do
        if p.value > 0 and p.spec ~= "X" then
            e.value, e.name = p.value, p.author
            result(board, e, p.won, dice)
        end
    end
end

function addon.archiveEpicRecord(db, key, r)
    db.epicRecords = db.epicRecords or {}
    db.epicRecords[key] = db.epicRecords[key] or {}
    report(db.epicRecords[key], r)
end

local function copy(t)
    local out = {}
    for k,v in pairs(t or {}) do out[k] = v end
    return out
end

function addon.guildRecords(db, key, now)
    local rows = addon.epicRows(db, key, now)
    local board = copy(db.epicRecords and db.epicRecords[key])
    for i=#rows,1,-1 do report(board, rows[i], true) end
    return board
end

local function duel(rivals, name, other, won, e)
    if not name or name == '' or not other or other < 1 then return end
    name = name:match('|Hplayer:([^:|]+)') or name
    local base, realm = name:match('^(.+)%-(.+)$')
    if realm and GetNormalizedRealmName and realm == GetNormalizedRealmName() then name = base end
    local r = rivals[name] or {name=name, wins=0, losses=0, streak=0}
    rivals[name] = r
    r.at = e.at
    if won then
        r.wins, r.streak = r.wins+1, math.max(0, r.streak)+1
    else
        r.losses, r.streak = r.losses+1, math.min(0, r.streak)-1
    end
    local key = won and 'biggest' or 'closest'
    local gap = math.abs(e.value-other)
    if not r[key] or (won and gap > r[key].gap) or (not won and gap < r[key].gap) then
        r[key] = {gap=gap, mine=e.value, other=other}
    end
    if e.row then
        r.recent = r.recent or {}
        table.insert(r.recent, 1, {row=e.row, link=e.link, item=e.item, at=e.at,
            mine=e.value, other=other, won=won, kind=e.kind, place=e.place})
        if #r.recent > 5 then table.remove(r.recent) end
    end
end

local function personal(board, rivals, roll, row)
    local off = roll.rollOff
    local won, field, winning, link, kind = roll.outcome == 'win', roll.competitors, roll.winning, roll.item, roll.kind
    if off then
        if not off.contested or not off.crown then return end
        won, link, kind = off.crown == 1, off.item, off.sr and 'SR' or 'Roll-off'
        field = off.opponents and #off.opponents+1 or off.field or (off.epic and off.epic.opponents+1)
        winning = won and roll.value or off.awardDie or off.best or (off.epic and off.epic.winning)
    elseif not won and roll.outcome ~= 'loss' then return end
    local id = addon.itemID(link)
    if not field or field < 2 or not id or addon.ignored(nil, id, true) or not winning then return end
    local e = {row=row, value=roll.value, field=field, winning=winning, at=roll.at,
        item=id, link=link, place=roll.instance or roll.zone, kind=kind}
    local state, dice
    if not off then
        for _,p in ipairs(roll.players or {}) do if p[4]%2 == 1 then state = p[2] end end
    end
    if won then
        dice = {}
        if off then
            if off.opponents then
                for _,p in ipairs(off.opponents) do dice[#dice+1] = p[2] end
            elseif off.epic then
                dice = addon.epicDice(off.epic)
            end
            dice[#dice+1] = roll.value
        else
            for _,p in ipairs(roll.players or {}) do
                if p[2] == state and p[3] > 0 then dice[#dice+1] = p[3] end
            end
        end
    end
    result(board, e, won, dice)
    if not rivals then return end
    -- Count only contests where one of the pair actually took the item.
    if off then
        if not won then
            duel(rivals, off.winner, winning, false, e)
        elseif off.opponents then
            for _,p in ipairs(off.opponents) do duel(rivals, p[1], p[2], true, e) end
        elseif off.epic then
            for name,p in pairs(off.epic.observed or {}) do duel(rivals, name, p[1], true, e) end
        end
    else
        for _,p in ipairs(roll.players or {}) do
            if p[2] == state and p[4] == (won and 0 or 2) then duel(rivals, p[1], p[3], won, e) end
        end
    end
end

function addon.archiveFame(record, row)
    local a = record.fame or {board={}, rivals={}}
    record.fame = a
    personal(a.board, a.rivals, row.at and row or addon.readRoll(record, row))
end

function addon.trimRivals(record)
    if not record.fame then return end
    local list = {}
    for _,r in pairs(record.fame.rivals) do list[#list+1] = r end
    table.sort(list, function(a,b)
        if a.at ~= b.at then return a.at > b.at end
        return a.name < b.name
    end)
    for i=201,#list do record.fame.rivals[list[i].name] = nil end
end

function addon.personalFame(record, recordsOnly)
    local archive = record and record.fame or {}
    local board, rivals, list = copy(archive.board), {}, {}
    if recordsOnly then rivals = nil
    else
        for name,r in pairs(archive.rivals or {}) do rivals[name] = copy(r) end
    end
    for _,row in ipairs(record and record.history or {}) do
        if row[8] or row.rollOff then personal(board, rivals, addon.readRoll(record, row), row) end
    end
    if recordsOnly then return board end
    for _,r in pairs(rivals) do
        r.total = r.wins+r.losses
        list[#list+1] = r
    end
    table.sort(list, function(a,b)
        if a.total ~= b.total then return a.total > b.total end
        if a.losses ~= b.losses then return a.losses > b.losses end
        return a.name < b.name
    end)
    return board, list, rivals
end

-- These are local observations, never a new guild protocol or an inferred
-- result for a week the character missed. Reuse the actual title rules.
function addon.noteChampions(db, key, now, rows)
    if key == 'solo' or #rows == 0 then return end
    local reset = addon.historySince('week', now)
    local week = {at=reset, seen=now}
    for _,rule in ipairs(addon.guildTitles) do
        local best, names = 0, {}
        for _,r in ipairs(rows) do
            local n = addon.awardRules.score(rule, 'week', r)
            if n and n > best then best, names = n, {} end
            if n == best then names[#names+1] = r.name end
        end
        table.sort(names)
        week[rule.id] = names
    end
    local old = db.champions and db.champions[key] and db.champions[key][1]
    local current = old and math.abs(old.at-reset) < 86400
    if #week.rollGod == 0 and #week.lootCursed == 0 then
        if current then table.remove(db.champions[key], 1) end
        return
    end
    db.champions = db.champions or {}
    local weeks = db.champions[key] or {}
    db.champions[key] = weeks
    if current then weeks[1] = week
    else table.insert(weeks, 1, week) end
end

function addon.championLeaders(weeks, now)
    local totals, streaks, crowns, reign = {}, {}, {score=0}, {score=0}
    local function lead(best, name, score)
        if score > best.score then best.names, best.score = {}, score end
        if score == best.score then best.names[name] = true end
    end
    local previous, reset = nil, addon.historySince('week', now)
    for _,week in ipairs(weeks) do
        if week.at < reset-86400 then
            if previous and previous-week.at > 8*86400 then streaks = {} end
            local nextStreaks = {}
            for _,name in ipairs(week.rollGod) do
                totals[name] = (totals[name] or 0)+1
                nextStreaks[name] = (streaks[name] or 0)+1
                lead(crowns, name, totals[name])
                lead(reign, name, nextStreaks[name])
            end
            streaks, previous = nextStreaks, week.at
        end
    end
    for _,best in ipairs({crowns, reign}) do
        local names = {}
        for name in pairs(best.names or {}) do names[#names+1] = name end
        table.sort(names)
        best.name = names[1]
        if #names > 1 then
            best.name = best.name .. ' + ' .. (#names-1)
            best.tip = table.concat(names, ', ')
        end
    end
    return crowns, reign
end
