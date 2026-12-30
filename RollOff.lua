local _, addon = ...

-- Adapters register a connector at file load. Only the connector sees its
-- source-bound event sink. No adapter reads history or writes statistics.
local connectors, sources = {}, {}
local Source = {}
Source.__index = Source

function addon.registerRollOffSource(name, connect)
    assert(type(name) == "string" and name ~= "" and not connectors[name])
    connectors[name] = connect
end

function addon.initRollOffs()
    for name, connect in pairs(connectors) do
        local source = setmetatable({name = name, recent = {}}, Source)
        local ok, connected = pcall(connect, source)
        if ok and connected then sources[#sources+1] = source end
    end
end

function Source:stop(id)
    local current = self.current
    if current and current.id == id then
        current.unmatched = nil
        self.current = nil
    end
end

local function active(source, now)
    local current = source.current
    if current and now >= current.deadline then source:stop(current.id) end
    return source.current
end

-- Only one open request per source. Independent sources cannot safely claim
-- the same system message. Suppress association while their windows overlap.
local function exclusive(source, now)
    for _, other in ipairs(sources) do
        if source ~= other and active(other, now) then return false end
    end
    return true
end

function addon.nativeRollOffActive(now)
    for _, source in ipairs(sources) do
        if active(source, now) then return true end
    end
    return false
end

function Source:start(request)
    local now = GetTime()
    if self.current then self:stop(self.current.id) end
    if type(request.item) ~= "string" or not addon.itemID(request.item) then return end
    local duration = request.duration
    if type(duration) ~= "number" or not (duration > 0) then duration = 30 end
    local contest = {source = self.name, id = request.id, item = request.item,
        deadline = now + duration, dice = {}, links = {}}
    if addon.clearRaidRequest then addon.clearRaidRequest() end
    self.current = contest
    local recent = self.recent
    recent[#recent+1] = contest
    if #recent > 64 then table.remove(recent, 1) end
end

-- The two CHAT_MSG_SYSTEM listeners can run in either order. Join only local
-- 1-100 results within the same frame and consume each observation once.
local function pair(contest, value, side, observation)
    if not contest.unmatched then
        contest.unmatched = {}
        C_Timer.After(0, function() contest.unmatched = nil end)
    end
    local pending = contest.unmatched[value]
    if not pending or pending.side == side then
        pending = pending or {side = side}
        pending[#pending+1] = observation
        contest.unmatched[value] = pending
        return
    end
    local other = table.remove(pending, 1)
    if #pending == 0 then contest.unmatched[value] = nil end
    local manual = side == "manual" and observation or other
    local index = side == "accepted" and observation or other
    if not contest.first then
        contest.first, contest.onResolved = manual.revision, manual.onResolved
    end
    local link = {source = contest.source, item = contest.item, first = contest.first, index = index}
    manual.row.rollOff, manual.roll.rollOff = link, link
    contest.links[#contest.links+1] = link
end

-- Only Core calls this, after recording the original local Manual result.
function addon.associateManual(roll, record, onResolved)
    local now = GetTime()
    if addon.raidRequestItem then
        local item = addon.raidRequestItem(now)
        if item and not addon.nativeRollOffActive(now) then
            local link = {item=item, source="Raid chat", first=record.revision}
            record.history[#record.history].rollOff, roll.rollOff = link, link
            return
        end
    end
    for _, source in ipairs(sources) do
        local contest = active(source, now)
        if contest and exclusive(source, now) then
            pair(contest, roll.value, "manual", {roll = roll,
                row = record.history[#record.history], revision = record.revision, onResolved = onResolved})
            return
        end
    end
end

function Source:accept(die)
    local now = GetTime()
    local contest = active(self, now)
    if not contest or contest.id ~= die.id or contest.item ~= die.item then return end
    local dice = contest.dice
    if #dice >= 400 then return self:stop(contest.id) end
    dice[#dice+1] = die
    if die.mine and die.low == 1 and die.high == 100 and exclusive(self, now) then
        pair(contest, die.value, "accepted", #dice)
    end
end

-- Require a stable contest ID or a complete ordered snapshot including times.
-- An item, a receipt or a high roll alone doesn't identify an award. Keep
-- resolved candidates in the search so replay cannot resolve a second copy.
local function matches(contest, award)
    if award.item ~= contest.item or award.id ~= contest.id then return false end
    if award.id ~= nil then return true end
    local dice = award.dice
    if not dice or #dice == 0 or #dice ~= #contest.dice then return false end
    -- The organizer and observer timestamp the same rolls independently.
    -- Allow one shared clock offset, not a separate tolerance for each die.
    local offset
    for i, d in ipairs(dice) do
        local old = contest.dice[i]
        if d.player ~= old.player or d.value ~= old.value
            or d.low ~= old.low or d.high ~= old.high
            or type(d.time) ~= "number" or type(old.time) ~= "number" then return false end
        local delta = d.time - old.time
        if not (delta >= -1 and delta <= 1) or (offset ~= nil and delta ~= offset) then return false end
        offset = delta
    end
    return true
end

-- Share comparable dice only. An award with multiple accepted 1–100 rolls
-- for one player can still be matched to an award, but is not a clean Epic Loot pool.
local function recap(contest, winner)
    local mine = contest.dice[contest.links[1].index]
    local values, players, observed, winning = {}, {}, {}, nil
    for _, die in ipairs(contest.dice) do
        if die.low == 1 and die.high == 100 then
            local value = die.value
            if value < 1 or value > 100 or value ~= math.floor(value) or players[die.player] then return end
            players[die.player] = true
            if die.player == winner then winning = value end
            if die ~= mine then
                values[#values + 1] = value
                observed[#observed + 1] = {die.player, value, die.player == winner}
            end
        end
    end
    if winning then
        return {value = mine.value, winning = winning, won = mine.player == winner, values = values, observed = observed}
    end
end

-- A recipient's SR flag is not proof that the other rollers were eligible.
-- Require explicit same-bracket evidence and a top-die award for the preview.
local function scorePool(found, award)
    local dice = award.id == nil and award.dice or found.dice
    local mine = dice[found.links[1].index]
    local bracket = award.sr and "SR" or "MS"
    if mine.classification ~= bracket then return end
    local best, winning, field = 0, nil, 0
    for _, die in ipairs(dice) do
        if die.low == 1 and die.high == 100 then
            local class = die.classification
            if class ~= "MS" and class ~= "SR" and class ~= "OS" then return end
            if class == bracket then
                field = field + 1
                best = math.max(best, die.value)
                if die.player == award.winner then winning = die.value end
            end
        end
    end
    if winning == best then return bracket, field end
end

function Source:award(award)
    if type(award.winner) ~= "string" or award.winner == "" then return end
    local now, found = GetTime()
    for _, contest in ipairs(self.recent) do
        if now <= contest.deadline + 3600 and matches(contest, award) then
            if found then return end
            found = contest
        end
    end
    if not found or found.winner then return end
    if self.current == found then self:stop(found.id) end
    found.winner = award.winner
    local won = false
    for _, link in ipairs(found.links) do
        link.winner = award.winner
        if award.sr then link.sr = true end
        if found.dice[link.index].player == award.winner then won = true end
    end
    local first = found.links[1]
    if first then
        first.crown = won and 1 or 2 -- Existing award marker used by Epic Loot.
        local result = recap(found, award.winner)
        if result then
            local bracket, field = scorePool(found, award)
            if field == 1 and result.won then first.soloPool = bracket
            elseif field and field >= 2 then first.scorePool, first.scoreField = bracket, field end
            if result.won and #result.values > 0 then first.contestedWin = true end
            -- Only model equal odds for a single, comparable pool with a top-die award.
            if #result.values > 0 then
                first.contested = true
                -- Local evidence for head-to-head award results, including SR.
                first.opponents, first.awardDie = result.observed, result.winning
                local best = math.max(unpack(result.values))
                if not award.sr and #result.values + 1 == #found.dice
                    and result.winning == math.max(best, result.value) then
                    first.field, first.best = #found.dice, best
                end
            end
            -- Keep only verified story evidence, even when live banners are off.
            if result.value == 1 or result.value == 100 then first.extreme = true end
            if result.value == result.winning then
                for _, other in ipairs(result.values) do
                    if other == result.value then
                        first.tie = result.won and "win" or "loss"
                        break
                    end
                end
            end
        end
        if found.onResolved then found.onResolved(result) end
    end
end

-- History-only annotations. Never feed an observed award into the live award
-- path, statistics, or sync. Build before filtering so hidden dice still count
-- when checking whether a match is unique in both directions.
function addon.historyRollOffs(db, key, now)
    local record = db.records[key]
    local display, runs, dice = {}, {}, {}
    if not record then return display end
    for _, run in ipairs(db.runs or {}) do
        if run.key == key then runs[run.id] = run end
    end
    for _, row in ipairs(record.history) do
        local _, kind, value = addon.rollFields(row)
        if kind == "Manual" then
            local link = row.rollOff
            if link then
                local result
                if link.winner then result = (link.crown == 1 or not link.crown and addon.isPlayer(link.winner)) and "win" or "loss" end
                display[row] = {item = link.item, source = link.source, winner = link.winner,
                    result = result, sr = link.sr}
            end
            if runs[row[6]] then
                local bucket = dice[value] or {}
                dice[value] = bucket
                bucket[#bucket + 1] = row
            end
        end
    end
    if not next(dice) or db.demo then return display end

    local candidates, inferred, known = {}, {}, {}
    local function compatible(row, award)
        local run, original = runs[row[6]], row.rollOff
        local elapsed = award.at - row[1]
        if elapsed < -1 or elapsed > 3600 or row[1] < run.started or award.at < run.started
            or award.at > (run.ended or run.outside or now) then return false end
        if original and addon.itemID(original.item) ~= award.id then return false end
        if award.dieTime then return math.abs(award.dieTime - row[1]) <= 1 end
        if award.signature ~= run.signature then return false end
        -- J4 has award time, not die time. Only infer a missing item during
        -- a raid and close to the award, regardless of when it was relayed.
        return original or (run.signature:match("^R") and elapsed <= 120)
    end
    local function consider(value, award)
        local matches, linked = {}, {}
        for _, row in ipairs(dice[value] or {}) do
            if compatible(row, award) then
                local pool = not award.dieTime and row.rollOff and linked or matches
                pool[#pool + 1] = row
            end
        end
        -- A matching item is stronger evidence than timing alone. Never
        -- let another nearby /roll steal an already linked guild award.
        if #linked > 0 then matches = linked end
        local pool = not award.dieTime and #linked == 0 and inferred or candidates
        for _, row in ipairs(matches) do
            if pool[row] ~= nil or #matches > 1 then
                pool[row] = false
            else
                award.item = award.item or (row.rollOff and row.rollOff.item)
                award.inferred = pool == inferred
                pool[row] = award
            end
        end
    end
    if addon.gargulHistory then
        addon.gargulHistory(now, function(award)
            known[award.checksum] = true
            local mine, item = award.mine, addon.itemID(award.item)
            if mine and mine.time and item then
                consider(mine.value, {source = "Gargul history", at = award.at, dieTime = mine.time,
                    item = award.item, id = item, winner = award.winner, sr = award.sr,
                    dice = award.dice, mine = mine, result = mine.won and "win" or "loss"})
            end
        end, true)
    end
    for _, report in pairs(db.epicLoot and db.epicLoot[key] or {}) do
        if (report.award == "G" or report.award == "S" or report.award == "M") and not known[report.author]
            and report.at >= addon.epicSince(now) and report.winning > 0 then
            for name, die in pairs(report.observed or {}) do
                if die[3] ~= "X" and addon.isPlayer(name) then
                    consider(die[1], {source = "Guild Epic Loot", at = report.at, id = report.item,
                        report = report, signature = report.signature, winner = addon.epicRecipient({report}),
                        sr = report.award == "S", result = die[2] and "win" or "loss"})
                end
            end
        end
    end
    for row, award in pairs(inferred) do
        if award and candidates[row] == nil then display[row] = award end
    end
    for row, award in pairs(candidates) do
        local live = display[row]
        if award and (not live or not live.winner) then
            display[row] = award
        elseif award and award.winner == live.winner and award.result == live.result then
            if award.dieTime then live.sr = live.sr or award.sr end
            live.dice, live.mine, live.report = award.dice, award.mine, award.report
        end
    end
    return display
end

-- Use the same player/choice/value/flags layout as the Blizzard inspector,
-- but only on the transient view. A roll-off is decided by the award, not rank.
function addon.rollOffPlayers(row, info)
    local players = {}
    local function add(name, choice, value, me, won)
        players[#players+1] = {name or "", choice, value or 0, (me and 1 or 0) + (won and 2 or 0)}
    end
    if info.dice then
        for _, die in ipairs(info.dice) do
            local choice = die.classification
            if choice ~= "MS" and choice ~= "OS" then choice = die.low .. "–" .. die.high end
            add(die.player, choice, die.value, die == info.mine, die.won)
        end
        return players, false
    end

    local link = row.rollOff
    if link and link.opponents and link.crown then
        add(link.crown == 1 and link.winner or nil, "Roll-off", row[3], true, link.crown == 1)
        for _,p in ipairs(link.opponents) do add(p[1], "Roll-off", p[2], false, p[3]) end
        table.sort(players, function(a,b)
            if (a[4] >= 2) ~= (b[4] >= 2) then return a[4] >= 2 end
            return a[3] > b[3]
        end)
        return players, true -- only the verified 1–100 pool
    end
    local report = info.report or (link and link.epic)
    local won = info.result == "win"
    if report or info.winner then
        add(info.winner, "Roll-off", report and report.winning or won and row[3] or (row.rollOff and row.rollOff.best), won, true)
    end
    if not won then add(nil, "Roll-off", row[3], true, false) end
    if not report then
        local link = row.rollOff
        if won and link and link.best then add(nil, "Roll-off", link.best, false, false) end
        return players, not (link and link.field == 2)
    end

    -- Guild awards pack everyone except the winner. Private recaps instead
    -- omit our own die. Consume each named opponent once, including ties.
    local used = {}
    local function consume(value) used[value] = (used[value] or 0) + 1 end
    if not won then consume(info.report and row[3] or report.winning) end
    for name, die in pairs(report.observed or {}) do
        if not die[2] and die[3] ~= "X" and not addon.isPlayer(name) then
            add(name, "Roll-off", die[1], false, false)
            consume(die[1])
        end
    end
    for _, value in ipairs(addon.epicDice(report)) do
        local n = tonumber(value)
        if (used[n] or 0) > 0 then used[n] = used[n] - 1
        elseif #players <= report.opponents then add(nil, "Roll-off", n, false, false) end
    end
    table.sort(players, function(a, b)
        if a[4] ~= b[4] then return a[4] > b[4] end
        if a[3] ~= b[3] then return a[3] > b[3] end
        return a[1] < b[1]
    end)
    return players, true
end
