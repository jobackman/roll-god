local _, addon = ...
local limit, maxDice, packetLimit = 250, 39, 220
local addObservation, mergeNames

local function integer(n, low, high)
    return type(n) == "number" and n >= low and n <= high and n == math.floor(n)
end

local function label(s, max)
    return type(s) == "string" and #s > 0 and #s <= max and not s:find("[%c|]")
end

local function reportID(r)
    return r.author .. ":" .. r.at .. ":" .. r.serial
end

local function fresh(r, now, since)
    return r.at >= (since or addon.epicSince(now)) and r.at <= now + 60
end

local function newer(a, b)
    if a.at ~= b.at then return a.at > b.at end
    if a.serial ~= b.serial then return a.serial > b.serial end
    return a.author < b.author
end

function addon.epicRows(db, key, now)
    local rows, expired = {}, {}
    local since, reset = addon.epicSince(now), addon.historySince("week", now)
    local cache = db.epicLoot and db.epicLoot[key]
    for id, report in pairs(cache or {}) do
        if fresh(report, now, since) then rows[#rows + 1] = report
        else
            if report.at < since then expired[#expired+1] = report end
            cache[id] = nil
        end
    end
    table.sort(rows, newer)
    -- A busy current lockout must not evict last week's reports.
    local kept, counts = {}, {[true] = 0, [false] = 0}
    for _, report in ipairs(rows) do
        local current = report.at >= reset
        if counts[current] < limit then
            counts[current] = counts[current] + 1
            kept[#kept + 1] = report
        else
            expired[#expired+1] = report
            cache[reportID(report)] = nil
        end
    end
    if addon.archiveEpicRecord and #expired > 0 then
        table.sort(expired, newer)
        for i=#expired,1,-1 do addon.archiveEpicRecord(db, key, expired[i]) end
    end
    return kept
end

function addon.pruneEpicLoot(db, now)
    for key in pairs(db.epicLoot or {}) do
        if #addon.epicRows(db, key, now) == 0 then db.epicLoot[key] = nil end
    end
end

-- A newer witness can classify an old generic Gargul award. Never
-- downgrade a classified report when an older peer relays its copy.
local function upgrade(old, r)
    return old.award == "G" and (r.award == "M" or r.award == "O")
        and old.item == r.item and old.signature == r.signature
        and (old.winning == 0 or old.winning == r.winning)
end

local function save(db, key, r, direct, now)
    db.epicLoot = db.epicLoot or {}
    local cache = db.epicLoot[key] or {}
    db.epicLoot[key] = cache
    local id = reportID(r)
    local previous = cache[id]
    if previous and (previous.direct or not direct) then
        if not upgrade(previous, r) then return end
        if not direct and previous.winning ~= 0 and (previous.winning ~= r.winning or previous.dice ~= r.dice
            or previous.opponents ~= r.opponents) then return end
        direct = direct or previous.direct
    end
    if previous and previous.item == r.item and previous.signature == r.signature and previous.rollOff == r.rollOff
        and previous.value == r.value and previous.won == r.won and previous.winning == r.winning
        and previous.opponents == r.opponents and previous.dice == r.dice then
        mergeNames(r, previous)
    end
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

local function observedName(name)
    return label(name, 64) and not name:find("[:,]")
end

-- Keep only visible dice in the reporter's tier. Only exact guild roster
-- matches can leave private history as named observations.
local function opponentDice(roll, count, member)
    local players, state = roll.players or {}, nil
    for _, p in ipairs(players) do
        if p[4] % 2 == 1 then state = p[2]; break end
    end
    if state ~= 0 and state ~= 1 then return "" end
    local values, observed, names = {}, {}, {}
    for _, p in ipairs(players) do
        if p[2] == state and p[4] % 2 == 0 and integer(p[3], 1, 100) then
            values[#values + 1] = p[3]
            local name = member and member(p[1])
            if observedName(name) then
                if names[name] then observed[name] = nil
                else observed[name] = {p[3], p[4] >= 2}; names[name] = true end
            end
        end
    end
    return packDice(values, count), next(observed) and observed or nil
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
    if not r.opponents or r.value == 0 or not r.dice or #r.dice ~= r.opponents * 2 then return end
    local dice, hasWinner = {("%02d"):format(r.value % 100)}, r.value == r.winning
    local winning = ("%02d"):format(r.winning % 100)
    for pair in r.dice:gmatch("%d%d") do
        dice[#dice + 1] = pair
        if pair == winning then hasWinner = true end
    end
    if not hasWinner or #dice ~= r.opponents + 1 then return end
    table.sort(dice)
    if r.award == "O" then return end
    return (r.rollOff and "R:" or r.award == "D" and "D:" or "N:") .. r.signature .. ":" .. r.item .. ":" .. r.winning .. ":" .. table.concat(dice)
end

-- A witness isn't a participant. Keep incoming base packets in the cache
-- until the separate guild name packet can establish involvement.
function addon.epicInvolvesGuild(r)
    return not r.award or (r.observed and next(r.observed) ~= nil)
end

function addon.epicContests(db, key, now)
    local window, reset = 10, addon.historySince("week", now)
    local rows, buckets, matches = {}, {}, {}
    for _, r in ipairs(addon.epicRows(db, key, now)) do
        if addon.epicInvolvesGuild(r) then rows[#rows + 1] = r end
    end
    for _, r in ipairs(rows) do
        local signature = fingerprint(r)
        if signature then
            if r.at < reset then signature = "previous:" .. signature end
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
                local gargul, recipient
                for i = first, last do
                    local r = bucket[i]
                    if r.award then
                        -- Witnesses don't consume a die. Distinct Gargul IDs always mean distinct copies.
                        if (r.rollOff and gargul) or authors[r.author] then break end
                        gargul = gargul or r.rollOff
                        local winner = addon.epicRecipient({r})
                        if winner and recipient and winner ~= recipient then break end
                        recipient = winner or recipient
                        authors[r.author] = true
                    else
                        if authors[r.author] or (sawWinner and r.won) or (remaining[r.value] or 0) == 0 then break end
                        if r.won and recipient and r.author ~= recipient then break end
                        if r.won then recipient = r.author end
                        authors[r.author], sawWinner = true, sawWinner or r.won
                        remaining[r.value] = remaining[r.value] - 1
                    end
                    reports[#reports + 1] = r
                end
                if #reports == last - first + 1 then
                    for i, r in ipairs(reports) do
                        if r.award then reports[1], reports[i] = r, reports[1]; break end
                    end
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
        if not byID[group.id] then
            groups[#groups + 1] = group
            byID[group.id] = group
        end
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

local function prepareReport(db, key, author, roll, run, member)
    if not roll.handle or roll.kind ~= "Need"
        or not integer(roll.value, 1, 100) or not integer(roll.winning, 1, 100) then return end
    local won = roll.outcome == "win" or roll.outcome == "solo"
    if won and roll.value ~= roll.winning or not won and roll.outcome ~= "loss" then return end
    local r = reportBase(db, key, author, run, epicItem(db, key, roll.item), roll.at)
    if not r then return end
    local opponents = integer(roll.competitors, won and 1 or 2, 100) and roll.competitors - 1 or nil
    r.won, r.value, r.winning, r.opponents = won, roll.value, roll.winning, opponents
    if opponents and opponents > 0 then r.dice, r.observed = opponentDice(roll, opponents, member)
    elseif opponents == 0 then r.dice = "" end
    return r
end

function addon.noteEpicRollOff(db, key, row, recap, at, member)
    local link = row and row.rollOff
    if not row or not row[6] or row[6] == 0 or not link or not link.crown or link.epic then return end
    local item = epicItem(db, key, link.item)
    local count = #recap.values
    if not item or count > 99 then return end
    local observed = {}
    for _, p in ipairs(recap.observed or {}) do
        local name = member and member(p[1])
        if observedName(name) then observed[name] = {p[2], p[3]} end
    end
    link.epic = {item = item, at = at, won = recap.won, value = recap.value, winning = recap.winning,
        opponents = count, dice = packDice(recap.values, count), observed = next(observed) and observed or nil}
    return true
end

local function prepareRollOff(db, key, author, row, run, now)
    local recap = row.rollOff and row.rollOff.epic
    if not recap or not fresh(recap, now) then return end
    local r = reportBase(db, key, author, run, recap.item, recap.at)
    if not r then return end
    r.rollOff, r.won, r.value, r.winning = true, recap.won, recap.value, recap.winning
    r.opponents, r.dice, r.observed = recap.opponents, recap.dice, recap.observed
    return r
end

local function publish(db, key, report, row, now)
    -- The serial belongs to this character, not the underlying contest.
    db.epicSerial = (db.epicSerial or 0) + 1
    report.serial, report.historyMarked = db.epicSerial, row ~= nil
    local saved = save(db, key, report, true, now)
    if saved and row then row.epicShared = saved.id end
    return saved
end

-- A witness supplies the winning die as the anchor, not a personal result.
-- Gargul's shared checksum occupies the author slot with reserved serial 0.
-- Blizzard handles are client-local, so use normal reporter serials there.
function addon.recordObservedAward(db, key, author, run, award, member, now)
    if not integer(award.at, 1, now + 60) or not fresh(award, now) then return end
    local checksum = award.checksum
    if checksum then
        if type(checksum) ~= "string" or #checksum ~= 20 or not checksum:match("^%d+$") then return end
        author = checksum
    elseif not award.handle or run.outside or run.ended then return end
    local r = reportBase(db, key, author, run, epicItem(db, key, award.item), award.at)
    if not r then return end
    local cache = db.epicLoot and db.epicLoot[key]
    if not checksum then
        for _, old in pairs(cache or {}) do
            if old.run == run.id and old.handle == award.handle and old.item == r.item then return end
        end
        r.run, r.handle = run.id, award.handle
    end
    r.award = checksum and (award.sr and "S" or award.spec or "G") or (award.greed and "D" or "N")
    r.rollOff = checksum and true or nil
    r.value, r.winning = award.winning or 0, award.winning or 0
    local values, observed = {}, {}
    local recipient = member(award.winner)
    if observedName(recipient) then observed[recipient] = {r.value, true} end
    for _, die in ipairs(award.others or {}) do
        values[#values+1] = die.value
        local name = member(die.player)
        if observedName(name) and name ~= recipient then
            local spec = checksum and (die.classification == "MS" and "M" or die.classification == "OS" and "O")
            observed[name] = {die.value, false, spec or nil}
        end
    end
    -- X is a named off-spec roll outside the winning pool. Never count
    -- it as an opponent or compare its value to a main-spec die.
    for _, die in ipairs(award.off or {}) do
        local name = member(die.player)
        if observedName(name) and not observed[name] then observed[name] = {die.value, false, "X"} end
    end
    if not next(observed) or #values > 99 then return end
    r.opponents, r.dice = #values, packDice(values, #values)
    r.observed = observed
    if not checksum then return publish(db, key, r, nil, now) end
    r.serial = 0
    local old = cache and cache[reportID(r)]
    if old and not upgrade(old, r) then
        if old.item == r.item and old.signature == r.signature and old.winning == r.winning
            and old.dice == r.dice and mergeNames(old, r) then return old end
        return
    end
    return save(db, key, r, true, now)
end

function addon.recordEpicLoot(db, key, author, roll, run, row, member)
    if not run or run.outside or run.ended or row and row.epicShared then return end
    if row and row[6] ~= run.id then return end
    local report = prepareReport(db, key, author, roll, run, member)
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

local function previousReport(own, report, run, claimed, marked)
    local candidate, closest
    for _, old in ipairs(own) do
        -- The old live publisher used the confirmation time. If chat had
        -- already saved the numeric roll, that row can be up to 10 min earlier.
        local gap = old.at - report.at
        if not claimed[old.id] and (marked or not old.historyMarked) and not old.rollOff and not old.award
            and old.at >= run.started and (not run.ended or old.at <= run.ended)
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

mergeNames = function(previous, report)
    local names, changed = previous.observed or {}, false
    for name, p in pairs(report.observed or {}) do
        local old = names[name]
        if old and not old[3] and p[3] and p[3] ~= "X" and old[1] == p[1] and old[2] == p[2] then
            old[3], changed = p[3], true
        elseif addObservation(previous, names, name, p) then changed = true end
    end
    if changed then previous.observed = names end
    return changed
end

function addon.backfillEpicLoot(db, key, author, now, member)
    local record = db.records[key]
    if not record or db.sharing == false or db.shareEpicLoot == false then return {} end
    local runs, own, added, claimed = {}, {}, {}, {}
    local since = addon.epicSince(now)
    for _, run in ipairs(db.runs or {}) do
        if run.key == key then runs[run.id] = run end
    end
    for _, r in ipairs(addon.epicRows(db, key, now)) do
        if r.direct and r.author == author then own[#own + 1] = r end
    end
    local cache = db.epicLoot and db.epicLoot[key] or {}
    for i = #record.history, 1, -1 do
        local row = record.history[i]
        -- An award can arrive after the rolling window, including just
        -- after the retention cutoff for the original manual chat roll.
        if row[1] < since - 3600 or #added >= 2 * limit then break end
        local _, kind, _, outcome = addon.rollFields(row)
        local run = runs[row[6]]
        if run and row[1] >= run.started and row[1] <= now then
            local report
            if kind == "Manual" then
                report = prepareRollOff(db, key, author, row, run, now)
            elseif kind == "Need" and outcome and row[1] >= since then
                report = prepareReport(db, key, author, addon.readRoll(record, row), run, member)
            end
            if report then
                local marker = row.epicShared
                local previous = type(marker) == "string" and cache[marker]
                if not previous and type(marker) ~= "string" and not report.rollOff then
                    previous = previousReport(own, report, run, claimed, marker)
                end
                if previous then
                    row.epicShared, previous.historyMarked, claimed[previous.id] = previous.id, true, true
                    if mergeNames(previous, report) then added[#added + 1] = previous end
                elseif type(marker) == "string" then
                    -- The old seven-day cache may have expired a report still
                    -- in last week's history. Restore only its exact original ID.
                    report.serial = tonumber(marker:match(":(%d+)$"))
                    if report.serial and reportID(report) == marker then
                        report.historyMarked = true
                        if save(db, key, report, true, now) then added[#added + 1] = report end
                    end
                elseif not marker and publish(db, key, report, row, now) then
                    added[#added + 1] = report
                end
            end
        end
    end
    -- In a burst at the same timestamp, the cache may evict an older ID.
    cache = db.epicLoot and db.epicLoot[key]
    for i = #added, 1, -1 do
        if not cache[added[i].id] then table.remove(added, i) end
    end
    return added
end

function addon.encodeEpicLoot(r)
    local version = r.award and "J4" or r.rollOff and "J3" or r.opponents and "J2" or "J1"
    local header = table.concat({version, r.author, r.at, r.serial, r.item,
        r.signature, r.award or (r.won and "W" or "L"), r.value, r.winning}, ":")
    if not r.opponents then return header .. ":" .. r.place end
    header = header .. ":" .. r.opponents .. ":"
    -- Keep one packet even for long localized instance and character names.
    local room = math.floor((packetLimit - #header - #r.place - 1) / 2) * 2
    return header .. (r.dice or ""):sub(1, math.max(0, room)) .. ":" .. r.place
end

local function decode(text, now)
    if #text > packetLimit then return end
    local version, author, at, serial, item, signature, result, value, winning, place =
        text:match("^J([1234]):([^:]+):(%d+):(%d+):(%d+):([RD]%d+%.[1-9]%d*):([WLGSDNMO]):(%d+):(%d+):(.+)$")
    local opponents, dice
    local award = version == "4" and result or nil
    local personal = result == "W" or result == "L"
    if not version or (award and personal) or (not award and not personal) then return end
    local gargul = award == "G" or award == "S" or award == "M" or award == "O"
    if gargul and (#author ~= 20 or not author:match("^%d+$") or serial ~= "0") then return end
    if version ~= "1" then
        opponents, dice, place = place:match("^(%d%d?):(%d*):(.+)$")
        opponents = tonumber(opponents)
        if not integer(opponents, result == "L" and 1 or 0, 99) or #dice % 2 ~= 0
            or #dice / 2 > math.min(opponents, maxDice) then return end
    end
    if not label(author, 64) or not label(place, 80) or #signature > 18 then return end
    at, serial, item, value, winning = tonumber(at), tonumber(serial), tonumber(item), tonumber(value), tonumber(winning)
    if not integer(at, 1, 9999999999) or not integer(serial, gargul and 0 or 1, 9999999999)
        or not integer(item, 1, 2147483647) or not integer(value, gargul and 0 or 1, 100)
        or not integer(winning, gargul and 0 or 1, 100) or (value == 0 and opponents ~= 0)
        or (result ~= "L" and value ~= winning) then return end
    local r = {author = author, at = at, serial = serial, item = item, signature = signature,
        place = place, won = result == "W", value = value, winning = winning, opponents = opponents, dice = dice,
        award = award, rollOff = version == "3" or gargul or nil}
    if fresh(r, now) then return r end
end

-- Names are optional paced supplements so the original report remains
-- readable by old clients and long rosters do not exceed the packet limit.
addObservation = function(r, observed, name, p)
    if (not r.award and name == r.author) or observed[name] or not r.opponents
        or (p[2] and (r.won or p[1] ~= r.winning)) then return end
    if p[3] and (r.serial ~= 0 or p[2]) then return end
    local count, equal, outside = 0, 0, 0
    if r.award and not p[2] and r.value == 0 then return end
    for _, old in pairs(observed) do
        if p[2] and old[2] then return end
        if old[3] == "X" then outside = outside + 1
        elseif not (r.award and old[2]) then
            count = count + 1
            if old[1] == p[1] then equal = equal + 1 end
        end
    end
    if p[3] == "X" then
        if r.award == "O" or outside >= 99 then return end
        observed[name] = p
        return true
    end
    if r.award and p[2] then observed[name] = p; return true end
    if count >= r.opponents then return end
    if r.dice and #r.dice == r.opponents * 2 then
        local remaining = 0
        for _, die in ipairs(addon.epicDice(r)) do
            if tonumber(die) == p[1] then remaining = remaining + 1 end
        end
        if equal >= remaining then return end
    end
    observed[name] = p
    return true
end

function addon.epicNamePacket(r, roster, sent)
    local names, checked, entries = {}, {}, {}
    for name in pairs(r.observed or {}) do
        if roster[name] then names[#names + 1] = name end
    end
    table.sort(names)
    local text = "JN:" .. r.id .. ":"
    for _, name in ipairs(names) do
        local p = r.observed[name]
        if addObservation(r, checked, name, p) and not sent[name] then
            local entry = (p[2] and "W" or "L") .. ("%02d"):format(p[1] % 100) .. (p[3] or "") .. ":" .. name
            local separator = next(entries) and "," or ""
            if #text + #separator + #entry > packetLimit then break end
            text = text .. separator .. entry
            entries[name] = true
        end
    end
    if next(entries) then return text, entries end
end

function addon.receiveEpicNames(db, session, text, now)
    if #text > packetLimit then return end
    local author, at, serial, body = text:match("^JN:([^:]+):(%d+):(%d+):(.+)$")
    if not observedName(author) or (serial ~= "0" and (author == session.player or not session.roster[author]))
        or not body or body:match("^,") or body:match(",$") or body:find(",,", 1, true) then return end
    local cache = db.epicLoot and db.epicLoot[session.key]
    local id = author .. ":" .. at .. ":" .. serial
    local r = cache and cache[id]
    if not r or not fresh(r, now) or not r.opponents then return end
    local entries, seen = {}, {}
    for entry in body:gmatch("[^,]+") do
        local outcome, score, spec, name = entry:match("^([WL])(%d%d)([MOX]?):(.+)$")
        if spec == "" then spec = nil end
        if spec and (r.serial ~= 0 or outcome ~= "L") then return end
        if not observedName(name) or seen[name] or (not r.award and name == author) then return end
        seen[name] = true
        if session.roster[name] then
            entries[#entries + 1] = {name, {score == "00" and (r.value == 0 and 0 or 100) or tonumber(score), outcome == "W", spec}}
        end
    end
    local observed, heard, changed = r.observed or {}, {}, false
    for _, item in ipairs(entries) do
        local name, p = item[1], item[2]
        local previous = observed[name]
        if previous then
            if previous[1] == p[1] and previous[2] == p[2] then
                if not previous[3] and p[3] and p[3] ~= "X" then previous[3], changed = p[3], true end
                if previous[3] == p[3] then heard[name] = true end
            end
        elseif addObservation(r, observed, name, p) then
            changed, heard[name] = true, true
        end
    end
    if changed then r.observed = observed end
    return changed, id, heard
end

function addon.epicRecipient(reports)
    local winner
    for _, r in ipairs(reports) do
        if r.won then return r.author end
        for name, p in pairs(r.observed or {}) do
            if p[2] then
                if winner and winner ~= name then return end
                winner = name
            end
        end
    end
    return winner
end

-- Self-reports take precedence. Show an opponent once when several
-- observers know their roll; don't attach a name to conflicting dice.
function addon.epicParticipants(reports)
    local list, selfReported, observations, ordered = {}, {}, {}, {}
    local first, winnerSeen = reports[1], false
    local remaining
    if first and first.opponents and first.dice and #first.dice == first.opponents * 2 then
        remaining = {[first.value] = 1}
        for _, die in ipairs(addon.epicDice(first)) do
            local value = tonumber(die)
            remaining[value] = (remaining[value] or 0) + 1
        end
    end
    for _, r in ipairs(reports) do
        if not r.award then
            -- A matched Gargul witness can supply the bracket missing
            -- from a personal report. Annotate the view, not the cache.
            local p = first.observed and first.observed[r.author]
            if first.serial == 0 and p and p[1] == r.value and p[3] and p[3] ~= "X" then
                list[#list + 1] = setmetatable({spec = p[3]}, {__index = r})
            else
                list[#list + 1] = r
            end
            selfReported[r.author], winnerSeen = true, winnerSeen or r.won
            if remaining then remaining[r.value] = (remaining[r.value] or 0) - 1 end
        end
    end
    for _, r in ipairs(reports) do
        for name, p in pairs(r.observed or {}) do
            if not selfReported[name] then
                local previous = observations[name]
                if previous == nil then
                    observations[name] = {author = name, value = p[1], won = p[2], spec = p[3], observedBy = r.serial == 0 and "Gargul" or r.author, at = r.at}
                elseif previous and (previous.value ~= p[1] or previous.won ~= p[2]) then
                    observations[name] = false
                end
            end
        end
    end
    local claims, winners = {}, 0
    for _, r in pairs(observations) do
        if r and r.spec ~= "X" then
            claims[r.value] = (claims[r.value] or 0) + 1
            if r.won then winners = winners + 1 end
        end
    end
    for _, r in pairs(observations) do
        if r and (not r.won or not winnerSeen and winners == 1)
            and (r.spec == "X" or not remaining or (remaining[r.value] or 0) >= claims[r.value]) then
            ordered[#ordered + 1] = r
        end
    end
    table.sort(ordered, function(a, b)
        if a.won ~= b.won then return a.won end
        if a.value ~= b.value then return a.value > b.value end
        return a.author < b.author
    end)
    for _, r in ipairs(ordered) do list[#list + 1] = r end
    return list
end

function addon.receiveEpicLoot(db, session, from, text, now)
    local r = decode(text, now)
    -- A relay claims a guild reporter; the transport only authenticates the
    -- current sender. Don't accept claims of authorship on our own behalf.
    if not r or (r.serial ~= 0 and (r.author == session.player or not session.roster[r.author])) then return end
    local id = reportID(r)
    local saved = save(db, session.key, r, r.author == from, now)
    -- An overheard legacy copy must not suppress a queued upgrade.
    local current = db.epicLoot[session.key][id]
    if current and current.award ~= r.award then return saved end
    return saved, id
end
