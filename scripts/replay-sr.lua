-- Offline experiment. Run with Lua 5.1 on your own trusted SavedVariables only.
local addon = {}
assert(loadfile("src/integrations/RaidChat.lua"))("RollGod", addon)
local function item(text)
    return text and text:match('|Hitem:(%d+)')
end

local function roll(row)
    return table.concat({row.player, row.value, row.low, row.high}, ':')
end

-- Replace each recognized request with just its link; hide timers, stops and awards.
local function strip(rows)
    local result = {}
    for _, r in ipairs(rows) do
        if r.event == 'CHAT_MSG_SYSTEM' then
            table.insert(result, r)
        elseif r.message:find('seconds to roll on ', 1, true) then
            local link = r.message:match('(|Hitem:[^|]*|h.-|h)')
            if link then table.insert(result, {time=r.time, message=link}) end
        end
    end
    return result
end

-- Only raid chat and localized system-roll fields enter here.
local function replay(rows, bare)
    local contests, awards, current = {}, {}, nil
    for _, r in ipairs(rows) do
        if current and r.time >= current.deadline then current = nil end
        if r.event == 'CHAT_MSG_SYSTEM' then
            if current and r.low == 1 and (r.high == 100 or not bare and r.high == 99) then
                if bare and #current.rolls == 0 and r.time - current.time > 10 then
                    current = nil
                else
                    table.insert(current.rolls, roll(r))
                    if bare and not current.confirmed then
                        if not current.first then
                            current.first = r.player
                        elseif current.first ~= r.player then
                            current.confirmed = true
                            table.insert(contests, current)
                        end
                    end
                end
            end
        else
            local msg = r.message:gsub('|cnIQ%d+:', ''):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
            local id = item(msg)
            local text, links = msg:gsub('|Hitem:[^|]*|h.-|h', 'ITEM')
            local action, _, duration = addon.raidRequest(r.message)
            local winner = text:match('ITEM was awarded to (.-)%. Congrats!$')
            if action == 'start' or bare and action == 'bare' then
                current = {item=id, time=r.time, deadline=r.time + (bare and 30 or tonumber(duration)), rolls={}}
                if not bare then table.insert(contests, current) end
            elseif not bare and action == 'stop' then
                current = nil
            elseif not bare and links == 1 and winner then
                table.insert(awards, {item=id, time=r.time, winner=winner})
            end
        end
    end
    return contests, awards
end

-- Match each observation once; repeated copies must not match by item alone.
local function score(label, actual, reference, tolerance)
    local matched, exact, dice, total, observed = {}, 0, 0, 0, 0
    local hits = 0
    for _, ref in ipairs(reference) do total = total + #(ref.rolls or {}) end
    for _, a in ipairs(actual) do
        observed = observed + #(a.rolls or {})
        for _, b in ipairs(reference) do
            if not matched[b] and a.item == b.item and math.abs(a.time-b.time) <= tolerance and a.winner == b.winner then
                matched[b], hits = true, hits+1
                if a.rolls then
                    if table.concat(a.rolls, '|') == table.concat(b.rolls, '|') then exact = exact+1 end
                    local counts = {}
                    for _, key in ipairs(b.rolls) do counts[key] = (counts[key] or 0)+1 end
                    for _, key in ipairs(a.rolls) do
                        if (counts[key] or 0) > 0 then dice, counts[key] = dice+1, counts[key]-1 end
                    end
                end
                break
            end
        end
    end
    print(('%s: %d/%d matched, %d extra'):format(label, hits, #reference, #actual-hits))
    if total > 0 then print(('  exact pools: %d; rolls: %d/%d matched, %d extra'):format(exact, dice, total, observed-dice)) end
    for _, ref in ipairs(reference) do
        if ref.winner and not matched[ref] then print('  missing award for item ' .. ref.item) end
    end
end

local function run(events)
    local chat, native, awards, context, current = {}, {}, {}, nil, nil
    for _, r in ipairs(events) do
        if r.event == 'TRACE_START' then
            context, current = r.mode == 'sr' and r or nil, nil
            chat, native, awards = {}, {}, {}
        elseif context then
            if r.event == 'CHAT_MSG_SYSTEM' or (r.event:match('^CHAT_MSG_RAID') and r.sender
                and (r.sender == context.leader or r.sender == context.master)) then
                table.insert(chat, r)
            elseif r.event == 'GL.ROLLOFF_STARTED' then
                current = {item=item(r.item), time=r.time, rolls={}}
                table.insert(native, current)
            elseif r.event == 'GL.ROLLOFF_ROLL_ACCEPTED' and current then
                table.insert(current.rolls, roll(r))
            elseif r.event == 'GL.ROLLOFF_STOPPED' then
                current = nil
            elseif r.event == 'GL.ITEM_AWARDED' then
                table.insert(awards, {item=item(r.item), time=r.time, winner=r.winner})
            end
        end
    end
    assert(context and #native > 0, 'Last recording must be an SR trace with Gargul starts')
    local explicit, announced = replay(chat, false)
    score('Announcements', explicit, native, 2)
    score('Award announcements', announced, awards, 3)
    score('Simulated bare links (1-100 only)', replay(strip(chat), true), native, 2)
end

local env = {}
setfenv(assert(loadfile(assert(arg[1], 'Expected path to RollGod.lua'))), env)()
run(env.RollGodTraceDB.events)
