local _, addon = ...
local lifetime, limit, maxDice, packetLimit = 7 * 86400, 100, 39, 220

local function integer(n, low, high)
    return type(n) == "number" and n >= low and n <= high and n == math.floor(n)
end

local function label(s, max)
    return type(s) == "string" and #s > 0 and #s <= max and not s:find("[%c|]")
end

local function reportID(r)
    return r.author .. ":" .. r.at .. ":" .. r.serial
end

local function fresh(r, now)
    return r.at > now - lifetime and r.at <= now + 60
end

local function newer(a, b)
    if a.at ~= b.at then return a.at > b.at end
    if a.serial ~= b.serial then return a.serial > b.serial end
    return a.author < b.author
end

function addon.epicRows(db, key, now)
    local rows = {}
    local cache = db.epicLoot and db.epicLoot[key]
    for id, report in pairs(cache or {}) do
        if fresh(report, now) then rows[#rows + 1] = report else cache[id] = nil end
    end
    table.sort(rows, newer)
    for i = #rows, limit + 1, -1 do
        cache[reportID(rows[i])] = nil
        rows[i] = nil
    end
    return rows
end

function addon.pruneEpicLoot(db, now)
    for key in pairs(db.epicLoot or {}) do
        if #addon.epicRows(db, key, now) == 0 then db.epicLoot[key] = nil end
    end
end

local function save(db, key, r, direct, now)
    db.epicLoot = db.epicLoot or {}
    local cache = db.epicLoot[key] or {}
    db.epicLoot[key] = cache
    local id = reportID(r)
    local previous = cache[id]
    if previous and (previous.direct or not direct) then return end
    r.direct, r.id = direct, id
    cache[id] = r
    addon.epicRows(db, key, now)
    return cache[id]
end

local function packDice(values, count)
    table.sort(values, function(a, b) return a > b end)
    local packed = {}
    for i = 1, math.min(#values, count, maxDice) do
        packed[i] = ("%02d"):format(values[i] % 100)
    end
    return table.concat(packed)
end

-- Copy only the dice from the reporter's Need tier. Names, other choices
-- and values suppressed by the game stay in personal history.
local function opponentDice(roll, count)
    local players, state = roll.players or {}, nil
    for _, p in ipairs(players) do
        if p[4] % 2 == 1 then state = p[2]; break end
    end
    if state ~= 0 and state ~= 1 then return "" end
    local values = {}
    for _, p in ipairs(players) do
        if p[2] == state and p[4] % 2 == 0 and integer(p[3], 1, 100) then
            values[#values + 1] = p[3]
        end
    end
    return packDice(values, count)
end

function addon.epicDice(r)
    local list = {}
    for pair in (r.dice or ""):gmatch("%d%d") do
        list[#list + 1] = pair == "00" and "100" or tostring(tonumber(pair))
    end
    return list
end

-- Match by the whole multiset of dice, including the reporter's own die.
-- A partial (or packet-truncated) list cannot identify a likely contest.
local function fingerprint(r)
    if not r.opponents or r.opponents < 1 or not r.dice or #r.dice ~= r.opponents * 2 then return end
    local dice, hasWinner = {("%02d"):format(r.value % 100)}, r.value == r.winning
    local winning = ("%02d"):format(r.winning % 100)
    for pair in r.dice:gmatch("%d%d") do
        dice[#dice + 1] = pair
        if pair == winning then hasWinner = true end
    end
    if not hasWinner or #dice ~= r.opponents + 1 then return end
    table.sort(dice)
    return (r.rollOff and "R:" or "N:") .. r.signature .. ":" .. r.item .. ":" .. r.winning .. ":" .. table.concat(dice)
end

function addon.epicContests(db, key, now)
    local window = 10
    local rows, buckets, matches = addon.epicRows(db, key, now), {}, {}
    for _, r in ipairs(rows) do
        local signature = fingerprint(r)
        if signature then
            local bucket = buckets[signature] or {}
            buckets[signature] = bucket
            bucket[#bucket + 1] = r
        end
    end
    for _, bucket in pairs(buckets) do
        local first = 1
        while first <= #bucket do
            local last = first
            while bucket[last + 1] and bucket[last].at - bucket[last + 1].at <= window do last = last + 1 end
            -- Don't chain nearby reports across a wider span, or guess which
            -- copies go together if an author repeats or two winners are known.
            if first < last and bucket[first].at - bucket[last].at <= window then
                local reports, authors, sawWinner = {}, {}, false
                local anchor = bucket[first]
                local remaining = {[anchor.value] = 1}
                for _, value in ipairs(addon.epicDice(anchor)) do
                    local die = tonumber(value)
                    remaining[die] = (remaining[die] or 0) + 1
                end
                for i = first, last do
                    local r = bucket[i]
                    if authors[r.author] or (sawWinner and r.won) or (remaining[r.value] or 0) == 0 then break end
                    authors[r.author], sawWinner = true, sawWinner or r.won
                    remaining[r.value] = remaining[r.value] - 1
                    reports[#reports + 1] = r
                end
                if #reports == last - first + 1 then
                    local group = {id = reports[1].id, reports = reports}
                    for _, r in ipairs(reports) do matches[r.id] = group end
                end
            end
            first = last + 1
        end
    end
    -- Group only for presentation. Each report keeps its original identity,
    -- time and data for relaying, and remains a valid selection after matching.
    local groups, byID = {}, {}
    for _, r in ipairs(rows) do
        local group = matches[r.id] or {id = r.id, reports = {r}}
        if not byID[group.id] then groups[#groups + 1] = group end
        byID[r.id] = group
    end
    return groups, byID
end

local function epicItem(db, key, link)
    local item = addon.itemID(link)
    if not integer(item, 1, 2147483647) or addon.defaults[item] then return end
    local record = db.records[key]
    local indexed = record and record.byItem and record.byItem[item]
    local quality = tonumber(link:match("|cnIQ(%d+):")) or (indexed and indexed.quality)
    -- Gargul can provide the standard hex-colored link rather than IQ4.
    if not quality and link:lower():match("^|cffa335ee|hitem:") then quality = 4 end
    if not quality and C_Item and C_Item.GetItemInfo then
        local _, _, cached = C_Item.GetItemInfo(link)
        if not issecretvalue(cached) then quality = cached end
    end
    if quality == 4 then return item end
end

local function reportBase(db, key, author, run, item, at)
    if db.sharing == false or db.shareEpicLoot == false or not label(author, 64)
        or author:find(":", 1, true) or not run or run.key ~= key or not item
        or not run.signature:match("^[RD]%d+%.[1-9]%d*$") or #run.signature > 18 then return end
    return {author = author, at = at, item = item, signature = run.signature,
        place = label(run.name, 80) and run.name or "Unknown instance"}
end

local function prepareReport(db, key, author, roll, run)
    if not roll.handle or roll.kind ~= "Need"
        or not integer(roll.value, 1, 100) or not integer(roll.winning, 1, 100) then return end
    local won = roll.outcome == "win" or roll.outcome == "solo"
    if won and roll.value ~= roll.winning or not won and roll.outcome ~= "loss" then return end
    local r = reportBase(db, key, author, run, epicItem(db, key, roll.item), roll.at)
    if not r then return end
    local opponents = integer(roll.competitors, won and 1 or 2, 100) and roll.competitors - 1 or nil
    r.won, r.value, r.winning, r.opponents = won, roll.value, roll.winning, opponents
    r.dice = opponents and opponentDice(roll, opponents) or nil
    return r
end

function addon.noteEpicRollOff(db, key, row, recap, at)
    local link = row and row.rollOff
    if not row or not row[6] or row[6] == 0 or not link or not link.crown or link.epic then return end
    local item = epicItem(db, key, link.item)
    local count = #recap.values
    if not item or count > 99 then return end
    link.epic = {item = item, at = at, won = recap.won, value = recap.value, winning = recap.winning,
        opponents = count, dice = packDice(recap.values, count)}
    return true
end

local function prepareRollOff(db, key, author, row, run, now)
    local recap = row.rollOff and row.rollOff.epic
    if not recap or not fresh(recap, now) then return end
    local r = reportBase(db, key, author, run, recap.item, recap.at)
    if not r then return end
    r.rollOff, r.won, r.value, r.winning = true, recap.won, recap.value, recap.winning
    r.opponents, r.dice = recap.opponents, recap.dice
    return r
end

local function publish(db, key, report, row, now)
    -- The serial belongs to this character, not the underlying contest.
    db.epicSerial = (db.epicSerial or 0) + 1
    report.serial, report.historyMarked = db.epicSerial, row ~= nil
    local saved = save(db, key, report, true, now)
    if saved and row then row.epicShared = true end
    return saved
end

function addon.recordEpicLoot(db, key, author, roll, run, row)
    if not run or run.outside or run.ended or row and row.epicShared then return end
    if row and row[6] ~= run.id then return end
    local report = prepareReport(db, key, author, roll, run)
    if report then return publish(db, key, report, row, roll.at) end
end

function addon.recordEpicRollOff(db, key, author, row, now)
    if row.epicShared then return end
    for _, run in ipairs(db.runs or {}) do
        if run.key == key and run.id == row[6] then
            local r = prepareRollOff(db, key, author, row, run, now)
            if r then return publish(db, key, r, row, now) end
            return
        end
    end
end

local function previousReport(legacy, report, run)
    local candidate, closest
    for _, old in ipairs(legacy) do
        -- The old live publisher used the confirmation time. If chat had
        -- already saved the numeric roll, that row can be up to 10 min earlier.
        local gap = old.at - report.at
        if not old.historyMarked and old.at >= run.started and (not run.ended or old.at <= run.ended)
            and gap >= 0 and gap <= 600 and (not closest or gap < closest)
            and old.item == report.item and old.signature == report.signature
            and old.value == report.value and old.winning == report.winning and old.won == report.won
            and (not old.opponents or not report.opponents or (old.opponents == report.opponents
                and (old.dice == "" or report.dice == "" or old.dice == report.dice))) then
            candidate, closest = old, gap
        end
    end
    return candidate
end

function addon.backfillEpicLoot(db, key, author, now)
    local record = db.records[key]
    if not record or db.sharing == false or db.shareEpicLoot == false then return {} end
    local runs, legacy, added = {}, {}, {}
    for _, run in ipairs(db.runs or {}) do
        if run.key == key then runs[run.id] = run end
    end
    for _, r in ipairs(addon.epicRows(db, key, now)) do
        if r.direct and r.author == author and not r.historyMarked then legacy[#legacy + 1] = r end
    end
    for i = #record.history, 1, -1 do
        local row = record.history[i]
        -- An award can arrive after the rolling window, including just
        -- after the retention cutoff for the original manual chat roll.
        if row[1] <= now - lifetime - 3600 or #added >= limit then break end
        local _, kind, _, outcome = addon.rollFields(row)
        local run = runs[row[6]]
        if not row.epicShared and run and row[1] >= run.started and row[1] <= now then
            local report
            if kind == "Manual" then
                report = prepareRollOff(db, key, author, row, run, now)
            elseif kind == "Need" and outcome and row[1] > now - lifetime then
                report = prepareReport(db, key, author, addon.readRoll(record, row), run)
            end
            if report then
                local previous = not report.rollOff and previousReport(legacy, report, run)
                if previous then
                    row.epicShared, previous.historyMarked = true, true
                elseif publish(db, key, report, row, now) then
                    added[#added + 1] = report
                end
            end
        end
    end
    -- In a burst at the same timestamp, the cache may evict an older ID.
    local cache = db.epicLoot and db.epicLoot[key]
    for i = #added, 1, -1 do
        if not cache[added[i].id] then table.remove(added, i) end
    end
    return added
end

function addon.encodeEpicLoot(r)
    local header = table.concat({r.rollOff and "J3" or r.opponents and "J2" or "J1", r.author, r.at, r.serial, r.item,
        r.signature, r.won and "W" or "L", r.value, r.winning}, ":")
    if not r.opponents then return header .. ":" .. r.place end
    header = header .. ":" .. r.opponents .. ":"
    -- Keep one packet even for long localized instance and character names.
    local room = math.floor((packetLimit - #header - #r.place - 1) / 2) * 2
    return header .. (r.dice or ""):sub(1, math.max(0, room)) .. ":" .. r.place
end

local function decode(text, now)
    if #text > packetLimit then return end
    local version, author, at, serial, item, signature, result, value, winning, place =
        text:match("^J([123]):([^:]+):(%d+):(%d+):(%d+):([RD]%d+%.[1-9]%d*):([WL]):(%d+):(%d+):(.+)$")
    local opponents, dice
    if version == "2" or version == "3" then
        opponents, dice, place = place:match("^(%d%d?):(%d*):(.+)$")
        opponents = tonumber(opponents)
        if not integer(opponents, result == "W" and 0 or 1, 99) or #dice % 2 ~= 0
            or #dice / 2 > math.min(opponents, maxDice) then return end
    end
    if not label(author, 64) or not label(place, 80) or #signature > 18 then return end
    at, serial, item, value, winning = tonumber(at), tonumber(serial), tonumber(item), tonumber(value), tonumber(winning)
    if not integer(at, 1, 9999999999) or not integer(serial, 1, 9999999999)
        or not integer(item, 1, 2147483647) or not integer(value, 1, 100) or not integer(winning, 1, 100)
        or (result == "W" and value ~= winning) then return end
    local r = {author = author, at = at, serial = serial, item = item, signature = signature,
        place = place, won = result == "W", value = value, winning = winning, opponents = opponents, dice = dice,
        rollOff = version == "3" or nil}
    if fresh(r, now) then return r end
end

function addon.receiveEpicLoot(db, session, from, text, now)
    local r = decode(text, now)
    -- A relay claims a guild reporter; the transport only authenticates the
    -- current sender. Don't accept claims of authorship on our own behalf.
    if not r or r.author == session.player or not session.roster[r.author] then return end
    local id = reportID(r)
    return save(db, session.key, r, r.author == from, now), id
end
