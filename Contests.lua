local _, addon = ...

-- The live Forever trace uses lootListKey == chat lootHistory ID, NOT rollID.
-- Never match by item, player name, timestamp, or currentLeader.
local function kind(state)
    if state == 0 or state == 1 then return "Need" end
    if state == 3 then return "Greed" end
end

local function valid(n)
    return not issecretvalue(n) and type(n) == "number" and n >= 1 and n <= 100 and n == math.floor(n)
end

-- Private history only: name, choice, numeric roll (0 if suppressed),
-- flags (1 = self, 2 = winner). Never break a tie by sorting on value.
local function participants(rolls, winner)
    local list = {}
    for _, r in ipairs(rolls) do
        if issecretvalue(r.playerName) or issecretvalue(r.isWinner)
            or type(r.state) ~= "number" or type(r.isSelf) ~= "boolean" then return end
        local name = type(r.playerName) == "string" and r.playerName or ""
        local won = r.isWinner == true or (winner.isSelf and r.isSelf)
        list[#list+1] = {name, r.state, valid(r.roll) and r.roll or 0,
            (r.isSelf and 1 or 0) + (won and 2 or 0)}
    end
    table.sort(list, function(a, b)
        if (a[4] >= 2) ~= (b[4] >= 2) then return a[4] >= 2 end
        if a[2] ~= b[2] then return a[2] < b[2] end
        if a[3] ~= b[3] then return a[3] > b[3] end
        return a[1] < b[1]
    end)
    return list
end

function addon.contest(drop)
    if issecretvalue(drop) or not drop then return end
    local winner, rolls, item, id = drop.winner, drop.rollInfos, drop.itemHyperlink, drop.lootListKey
    if issecretvalue(winner) or not winner or issecretvalue(rolls) or not rolls
        or issecretvalue(item) or type(item) ~= "string" or issecretvalue(id) or not id or id <= 0
        or issecretvalue(winner.isSelf) or type(winner.isSelf) ~= "boolean"
        or issecretvalue(winner.state) or not kind(winner.state) or not valid(winner.roll) then return end
    local me, competitors, tied, runner = nil, 0, 0, 0
    for _, r in ipairs(rolls) do
        if issecretvalue(r) or issecretvalue(r.isSelf) or issecretvalue(r.state) or issecretvalue(r.roll) then return end
        if r.isSelf then me = r end
        if r.state == winner.state and valid(r.roll) then
            competitors = competitors + 1
            if r.roll == winner.roll then tied = tied + 1 end
            if not r.isSelf then runner = math.max(runner, r.roll) end
        end
    end
    if not me or not kind(me.state) or tied == 0 then return end
    local outcome
    if winner.isSelf then
        if me.roll ~= winner.roll or me.state ~= winner.state then return end
        outcome = competitors > 1 and "win" or "solo"
    elseif me.state == 3 and kind(winner.state) == "Need" and me.roll == nil then
        outcome = "priority"
    elseif me.state == winner.state and valid(me.roll) and competitors > 1 then
        outcome = "loss"
    else
        return
    end
    return {kind = kind(me.state), value = me.roll or 0, item = item, handle = id,
        outcome = outcome, winning = winner.roll, competitors = competitors, tied = tied > 1,
        runner = winner.isSelf and runner or 0, players = participants(rolls, winner)}
end

function addon.dropResult(encounter, id)
    if issecretvalue(encounter) or issecretvalue(id) or type(encounter) ~= "number" or type(id) ~= "number"
        or not C_LootHistory or not C_LootHistory.GetSortedInfoForDrop then return end
    local drop = C_LootHistory.GetSortedInfoForDrop(encounter, id)
    local roll = addon.contest(drop)
    if roll and roll.handle == id then return roll end
end
