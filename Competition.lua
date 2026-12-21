local _, addon = ...
local scopes = { "all", "week", "today" }
local kinds = { "Need", "Greed", "Manual" }

local function week(day)
    return day - (day + 3) % 7
end

-- RollGod2: H (hello + request) or S (snapshot), UTC day, revision,
-- then count/sum pairs by scope and kind. Never transmit names or history.
function addon.encode(db, key, now, hello)
    -- Revision tracks eligible rolls, never the number of unfiltered records.
    local fields = { hello and "H" or "S", math.floor(now / 86400), 0 }
    for _, scope in ipairs(scopes) do
        local stats = addon.stats(db, key, scope, now, true)
        for _, kind in ipairs(kinds) do
            local s = stats[kind]
            if scope == "all" and s then fields[3] = fields[3] + s.count end
            fields[#fields + 1] = s and s.count or 0
            fields[#fields + 1] = s and s.sum or 0
        end
    end
    return table.concat(fields, ":")
end

function addon.decode(text, now)
    if type(text) ~= "string" or #text > 220 or not text:match("^[HS]:%d[%d:]*$")
        or text:find("::") or text:sub(-1) == ":" then return end
    local numbers = {}
    for digits in text:gmatch("%d+") do
        if #digits > 10 then return end
        numbers[#numbers + 1] = tonumber(digits)
    end
    if #numbers ~= 20 or numbers[1] ~= math.floor(now / 86400) then return end
    local snapshot = { day = numbers[1], revision = numbers[2], received = now }
    local i, previous, total = 3, nil, 0
    for _, scope in ipairs(scopes) do
        local stats = {}
        for _, kind in ipairs(kinds) do
            local count, sum = numbers[i], numbers[i + 1]
            i = i + 2
            if count > 10000000 or sum < count or sum > count * 100 then return end
            if previous then
                local diff = previous[kind].count - count
                local points = previous[kind].sum - sum
                if diff < 0 or points < diff or points > diff * 100 then return end
            else
                total = total + count
            end
            stats[kind] = { count = count, sum = sum }
        end
        snapshot[scope], previous = stats, stats
    end
    if total ~= snapshot.revision then return end
    return snapshot, text:sub(1, 1) == "H"
end

function addon.standings(db, key, player, roster, scope, now)
    local rows, day = {}, math.floor(now / 86400)
    local function add(name, stats, received)
        local need, greed = stats.Need or {}, stats.Greed or {}
        local count = (need.count or 0) + (greed.count or 0)
        local sum = (need.sum or 0) + (greed.sum or 0)
        rows[#rows + 1] = { name = name, isPlayer = name == player, received = received, Need = need, Greed = greed, count = count, average = count > 0 and sum / count or 0,
            score = (sum + 1010) / (count + 20), qualified = count >= 20 }
    end
    add(player, addon.stats(db, key, scope, now, true))
    for name, peer in pairs(db.peers[key] or {}) do
        if roster[name] and name ~= player and (scope == "all" or peer.day == day
            or (scope == "week" and week(peer.day) == week(day))) then
            add(name, addon.peerStats(peer[scope]), peer.received)
        end
    end
    table.sort(rows, function(a, b)
        if a.qualified ~= b.qualified then return a.qualified end
        if a.qualified and a.score ~= b.score then return a.score > b.score end
        if a.count ~= b.count then return a.count > b.count end
        return a.name < b.name
    end)
    -- Assign competition ranks before the UI applies any display sorting.
    for i, row in ipairs(rows) do
        if not row.qualified then break end
        local previous = rows[i-1]
        if previous and previous.score == row.score then
            row.rank = previous.rank
            row.tied, previous.tied = true, true
        else
            row.rank = i
        end
    end
    return rows
end
