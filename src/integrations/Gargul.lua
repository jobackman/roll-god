local _, addon = ...
local events = {"GL.ROLLOFF_STARTED", "GL.ROLLOFF_ROLL_ACCEPTED", "GL.ROLLOFF_STOPPED", "GL.ITEM_AWARDED"}

-- Keep optional addon failures outside the normal capture path. The checkout
-- tracer subscribes separately so turning it off never stops live tracking.
function addon.observeGargul(prefix, callback, listeners, registered)
    local bus = Gargul and Gargul.Events
    if not bus or not bus.register or not bus.unregister then return end
    local connected = false
    for _, event in ipairs(events) do
        local id = prefix..event
        local ok, success = pcall(bus.register, bus, id, event, function(...)
            pcall(callback, ...)
        end)
        if ok and success then
            connected = true
            if listeners then listeners[id] = bus end
            if registered then registered[#registered+1] = event end
        end
    end
    return connected
end

local function text(value)
    if not issecretvalue(value) and type(value) == "string" and value ~= "" then return value end
end

local function number(value)
    if not issecretvalue(value) and type(value) == "number" then return value end
end

-- Copy scalars only. Gargul can mutate and reuse its roll table on a reroll.
local function snapshot(roll)
    if issecretvalue(roll) or type(roll) ~= "table" then return end
    local player, value = text(roll.player), number(roll.amount)
    local low, high = number(roll.min), number(roll.max)
    if player and low and high and value and value >= low and value <= high then
        return {player = player, value = value, low = low, high = high, time = number(roll.time),
            classification = text(roll.classification)}
    end
end

-- Award history is separate from local roll attribution. Keep the award even
-- when the winner didn't roll or the dice can't be interpreted unambiguously.
local function awardPool(entry, result, personal)
    local winner = result.winner
    if type(entry.Rolls) ~= "table" then return end
    local others, seen, winning, mine = {}, {}
    local dice, recipient = {}
    for _, raw in ipairs(entry.Rolls) do
        local die = snapshot(raw)
        if not die then return end
        dice[#dice+1] = die
        if not personal and Gargul:playerNamesMatch(winner, die.player) then
            if recipient then return end
            recipient = die
        end
    end
    -- History matches Manual 1–100 rolls only. For Epic Loot, use the
    -- recipient's actual bracket, never infer a spec from the range alone.
    local spec, high, off = nil, 100, {}
    if recipient then
        local class = recipient.classification
        if result.spec == "O" or class == "OS" then spec = "O"
        elseif class == "MS" then spec = "M" end
        if spec == "O" and not result.sr then high = recipient.high end
        if recipient.low ~= 1 or high > 100 or high < 1 then return end
    end
    for _, die in ipairs(dice) do
        local outside = not personal and spec ~= "O" and die ~= recipient and die.classification == "OS"
        if outside and die.low == 1 and die.high <= 100 and die.value == math.floor(die.value) then
            if seen[die.player] or #off >= 99 then return end
            seen[die.player] = true
            off[#off+1] = die
        elseif die.low == 1 and die.high == high and not outside
            and not (spec == "O" and die ~= recipient and die.classification == "MS") then
            if seen[die.player] or die.value ~= math.floor(die.value) then return end
            seen[die.player] = true
            if personal and addon.isPlayer(die.player) then
                if mine then return end
                mine = die
            end
            if Gargul:playerNamesMatch(winner, die.player) then
                if winning then return end
                die.won = true
                winning = die.value
            else
                others[#others+1] = die
            end
        end
    end
    if not winning then return end
    result.winning, result.others = winning, others
    if personal then result.mine, result.dice = mine, dice
    else result.spec, result.off = spec, off end
end

local function observed(entry, personal)
    local winner, item = text(entry.awardedTo), text(entry.itemLink)
    local checksum, at = text(entry.checksum), number(entry.timestamp)
    if not winner or not item or not checksum or not at then return end
    local result = {winner = winner, item = item, checksum = checksum, at = math.floor(at),
        sr = entry.SR == true, spec = entry.OS == true and "O" or nil}
    awardPool(entry, result, personal)
    return result
end

function addon.gargulHistory(now, accept, personal)
    local history = Gargul and Gargul.DB and Gargul.DB.AwardHistory
    if type(history) ~= "table" then return end
    local since = personal and now - 30 * 86400 or addon.epicSince(now)
    for _, entry in pairs(history) do
        if type(entry) == "table" and number(entry.timestamp) and entry.timestamp >= since then
            local ok, result = pcall(observed, entry, personal)
            if ok and result then accept(result) end
        end
    end
end

local function award(sink, entry)
    local item, winner = text(entry.itemLink), text(entry.awardedTo)
    if not item or not winner or type(entry.Rolls) ~= "table" then return end
    local dice, recipient = {}
    for i, roll in ipairs(entry.Rolls) do
        local die = snapshot(roll)
        if not die then return end
        dice[i] = die
        if Gargul:playerNamesMatch(winner, die.player) then recipient = die.player end
    end
    if recipient then sink:award({item = item, winner = recipient, dice = dice, sr = entry.SR == true}) end
end

addon.registerRollOffSource("Gargul", function(sink)
    if not Gargul or not Gargul.RollOff then return end
    local source, previous
    return addon.observeGargul("RollGod.", function(event, entry)
        if event == "GL.ITEM_AWARDED" then
            -- Remote awards are fired before Gargul finishes hydrating a cold link.
            local function resolve(attempt)
                if not text(entry.itemLink) and attempt < 4 then
                    C_Timer.After(2 ^ attempt, function() pcall(resolve, attempt + 1) end)
                    return
                end
                pcall(award, sink, entry)
                local result = observed(entry)
                if result then addon.shareObservedAward(result) end
            end
            return resolve(0)
        end
        if event == "GL.ROLLOFF_STOPPED" then return sink:stop() end
        local current = Gargul.RollOff.CurrentRollOff
        if event == "GL.ROLLOFF_STARTED" then
            sink:stop()
            source, previous = current, nil
            sink:start({item = text(current.itemLink), duration = number(current.time)})
        elseif current == source and current.Rolls then
            local raw = current.Rolls[#current.Rolls]
            if raw == previous then return end
            previous = raw
            local die = snapshot(raw)
            if die then
                die.item, die.mine = text(current.itemLink), addon.isPlayer(die.player)
                sink:accept(die)
            end
        end
    end)
end)
