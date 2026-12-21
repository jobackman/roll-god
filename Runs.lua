local _, addon = ...
local limit = 30

local function current(db)
    local run = db.runs and db.runs[1]
    if run and not run.ended then return run end
end
addon.currentRun = current

local function finish(run)
    run.ended = run.seen
    run.outside = nil
end

-- A map ID identifies a dungeon, not a particular visit. Keep an explicit
-- visit ID through reloads and brief exits; never use the lockout as a run.
function addon.visit(db, key, now, zone, action)
    db.runs = db.runs or {}
    local run = current(db)
    if run then
        local grace = run.kind == "raid" and 1800 or 600
        if run.key ~= key or now - (run.outside or run.seen) >= grace then
            finish(run)
            run = nil
        end
    end
    if action == "end" or action == "reset" then
        if run then run.seen = run.outside or now; finish(run) end
        db.stopped = action == "end" and zone and zone.signature or nil
        return
    end
    if not zone then
        db.stopped = nil
        if run and not run.outside then run.outside, run.seen = now, now end
        return
    end
    if db.stopped == zone.signature and action ~= "start" then return end
    db.stopped = nil
    if run and (run.signature ~= zone.signature or action == "start") then
        run.seen = run.outside or now
        finish(run)
        run = nil
    end
    if not run then
        db.visit = (db.visit or 0) + 1
        run = { key = key, id = db.visit, started = now, signature = zone.signature,
            name = zone.name, kind = zone.kind, difficulty = zone.difficulty,
            totals = {}, peers = {} }
        table.insert(db.runs, 1, run)
        db.runs[limit + 1] = nil
    end
    run.seen, run.outside = now, nil
    return run
end

-- Older versions could create a difficulty-0 visit on the way in. Remove
-- it only when it is empty and immediately followed by the confirmed visit.
function addon.pruneVisitPlaceholders(db)
    local runs = db.runs or {}
    for i = #runs, 2, -1 do
        local old, confirmed = runs[i], runs[i - 1]
        local base = old.signature:match("^([RD]%d+)%.0$")
        if base and confirmed.signature:match("^([RD]%d+)%.[1-9]%d*$") == base
            and old.key == confirmed.key and old.ended == confirmed.started and old.ended - old.started < 60
            and not next(old.totals) and not next(old.peers) and not old.dice then
            local record = db.records[old.key]
            local hasRoll
            for _, row in ipairs(record and record.history or {}) do
                if row[6] == old.id then hasRoll = true; break end
            end
            if not hasRoll then table.remove(runs, i) end
        end
    end
end

local function location()
    local inside, kind = IsInInstance()
    if not inside or (kind ~= "party" and kind ~= "raid") then return end
    local name, infoKind, difficulty, label, _, _, _, map = GetInstanceInfo()
    -- During portal entry or reload the instance API can report the map
    -- before its difficulty. That is neither a new visit nor an exit.
    if infoKind ~= kind or not name or name == "" or not map or map <= 0
        or not difficulty or difficulty <= 0 then return nil, true end
    return { name = name, kind = kind, difficulty = label,
        signature = (kind == "raid" and "R" or "D") .. map .. "." .. difficulty }
end

function addon.checkRun(action)
    local key = addon.identity()
    if key == "unknown" then return end
    local before = current(RollGodDB)
    local returning = before and before.outside
    local zone, pending = location()
    if (pending and not action) or (action == "start" and not zone) then return end
    local run = addon.visit(RollGodDB, key, math.floor(GetServerTime()), zone, action)
    if run and (before ~= run or returning) then
        run.request = true
        addon.changed(key)
    end
    return run
end

function addon.resetNotice(message)
    local run = current(RollGodDB)
    if run and run.kind == "party" and INSTANCE_RESET_SUCCESS
        and message == INSTANCE_RESET_SUCCESS:format(run.name) then addon.checkRun("reset"); return true end
end

local function heading(run)
    local difficulty = run.difficulty and run.difficulty ~= "" and " (" .. run.difficulty .. ")" or ""
    local ending = run.ended and date("%H:%M", run.ended) or (run.outside and "outside" or "active")
    return run.name .. difficulty .. "  " .. date("%b %d %H:%M", run.started) .. " - " .. ending
end

local function recap(run)
    print("|cffffd100Roll God|r " .. heading(run))
    local stats, high, low = addon.personalRun(RollGodDB, run)
    if not next(stats) then print("No personal rolls this run.") end
    for _, kind in ipairs({ "Loot", "Need", "Greed", "Manual" }) do
        local s = stats[kind]
        if s then print(("%s: %d rolls, avg %.1f, range %d-%d"):format(kind, s.count, s.sum / s.count, s.min, s.max)) end
    end
    if high then
        print("Best loot roll: " .. high.value .. " " .. high.kind .. " " .. (high.item or ""))
        if low.value ~= high.value then
            print("Worst loot roll: " .. low.value .. " " .. low.kind .. " " .. (low.item or ""))
        end
    end
    addon.runHighlights(run)
end

function addon.runCommand(cmd, arg)
    if cmd == "run" and arg ~= "" and arg ~= "start" and arg ~= "end" and not arg:match("^%d+$") then
        print("Usage: /rollgod run [number, start, end]")
        return
    end
    if cmd == "run" and arg == "end" then
        if not current(RollGodDB) then print("No active run."); return end
        addon.checkRun("end")
    elseif cmd == "run" and arg == "start" then
        if not addon.checkRun("start") then print("Enter a dungeon or raid first."); return end
    else
        addon.checkRun()
    end
    local key = addon.identity()
    local index = 0
    for _, run in ipairs(RollGodDB.runs or {}) do
        if run.key == key then
            index = index + 1
            if cmd == "runs" then
                print(index .. ". " .. heading(run))
            elseif index == (tonumber(arg) or 1) then
                return recap(run)
            end
        end
    end
    if index == 0 then print("No runs recorded yet.")
    elseif cmd == "run" then print("Run not found. Try /rollgod runs.") end
end
