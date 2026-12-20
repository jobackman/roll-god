local _, addon = ...
local day = 86400

-- Use one calendar across time zones: midnight UTC, weeks start Monday.
local function cutoff(scope, now)
    local today = math.floor(now / day)
    if scope == "week" then today = today - (today + 3) % 7 end
    return today * day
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
    s.hot = value > 75 and s.hot + 1 or 0
    s.cold = value < 25 and s.cold + 1 or 0
    s.bestHot = math.max(s.bestHot, s.hot)
    s.bestCold = math.max(s.bestCold, s.cold)
end

local function accumulate(totals, roll)
    add(totals, roll.kind, roll.value)
    if roll.kind ~= "Manual" then add(totals, "Loot", roll.value) end
end

local function prune(record, now)
    local history = record.history
    local oldest = now - 30 * day
    if not history[1] or history[1].at >= oldest then return end
    local kept = {}
    for _, roll in ipairs(history) do
        if roll.at >= oldest then kept[#kept + 1] = roll end
    end
    record.history = kept
end

function addon.open(db, now)
    db.records = db.records or {}
    for _, record in pairs(db.records) do prune(record, now) end
end

function addon.record(db, key, roll)
    local record = db.records[key]
    if not record then
        record = { history = {}, totals = {}, revision = 0 }
        db.records[key] = record
    end
    -- Once a day is enough during a long session. Also prune on login.
    local previous = record.history[#record.history]
    if previous and previous.at < cutoff("today", roll.at) then prune(record, roll.at) end
    record.history[#record.history + 1] = roll
    accumulate(record.totals, roll)
    local run = db.runs and db.runs[1]
    if run and not run.ended and not run.outside and run.key == key then
        roll.runID = run.id
        accumulate(run.totals, roll)
        if roll.kind ~= "Manual" then
            local highlight = { kind = roll.kind, value = roll.value, item = roll.item }
            if not run.high or roll.value > run.high.value then run.high = highlight end
            if not run.low or roll.value < run.low.value then run.low = highlight end
        end
    end
    record.revision = record.revision + 1
end

function addon.stats(db, key, scope, now)
    local record = db.records[key]
    if not record then return {} end
    if scope == "all" then return record.totals end
    local since = cutoff(scope, now)
    local totals = {}
    for _, roll in ipairs(record.history) do
        if roll.at >= since then accumulate(totals, roll) end
    end
    return totals
end
