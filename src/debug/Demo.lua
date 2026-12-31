-- Development checkout only. The TOC debug block and .pkgmeta exclude this from releases.
-- Only the window reads this data. Never swap RollGodDB or feed synthetic events to sync.
local _, addon = ...
local liveData, command = addon.windowData, addon.command
local scenarios = {"full", "tie", "close", "empty", "off"}
local labels = {full = "Full guild", tie = "Tied crown", close = "Crown vacant", empty = "Empty", off = "Return to live data"}
local names = {"Aldric Ashford", "Mira Goldleaf", "Thorin", "Sable", "Femtio Cent", "Bramble", "Elara Wren",
    "Gromm", "Rowan", "Evangeline Silverbrook", "Pippin", "Iona", "Silas", "Vera", "Old Tom"}
local instances = {"Molten Core", "Stratholme", "Stratholme", "Blackrock Depths", "Zul'Farrak",
    "Scholomance", "Blackwing Lair", "Dire Maul", "The Deadmines"}
local items = {"|cnIQ3:|Hitem:13368|h[Bonescraper]|h|r", "|cnIQ2:|Hitem:2776|h[Gold Ore]|h|r",
    "|cnIQ3:|Hitem:16709|h[Shadowcraft Pants]|h|r", "|cnIQ3:|Hitem:22411|h[Helm of the Executioner]|h|r",
    "|cnIQ2:|Hitem:12808|h[Essence of Undeath]|h|r"}
-- Hours ago, item ID, reporter, instance, signature, Need roll, winning roll,
-- won, opponent count, packed anonymous rolls, and whether it was a roll-off.
local epicReports = {
    -- Two guildmates independently reporting the same Brutality Blade drop.
    {1, 18832, 3, "Molten Core", "R409.9", 89, 94, false, 5, "9482736240"},
    {1, 18832, 2, "Molten Core", "R409.9", 94, 94, true, 5, "8982736240"},
    -- A different copy from a previous evening, in a separate contest.
    {26, 18832, 2, "Molten Core", "R409.9", 91, 91, true, 2, "8056"},
    {1.2, 17063, 3, "Molten Core", "R409.9", 81, 93, false, 3, "937652"},
    {1.5, 17103, 1, "Molten Core", "R409.9", 99, 99, true, 2, "9855"},
    {2, 18821, 4, "Molten Core", "R409.9", 68, 96, false, 4, "96857247"},
    {23, 13505, 11, "Stratholme", "D329.1", 87, 87, true, 2, "7961"},
    {25, 13335, 7, "Stratholme", "D329.1", 92, 92, true, 0, ""},
    {194, 19395, 5, "Blackwing Lair", "R469.9", 99, 100, false, 5, "0093715842", true},
    {195, 19379, 6, "Blackwing Lair", "R469.9", 97, 97, true, 9, "929188807369644830"},
    {210, 13505, 11, "Stratholme", "D329.1", 95, 95, true, 1, "61", true},
    {76, 17063, 9, "Molten Core", "R409.9", 88, 88, true, 3, "888831"},
    {74, 11726, 8, "Blackrock Depths", "D230.1", 7, 7, true, 1, "04"},
}
local active, menu

local function build(mode)
    local player = GetUnitName("player", true)
    local key = "demo:" .. mode
    local db = {demo = true, records = {}, peers = {[key] = {}}, runs = {}, epicLoot = {[key] = {}}}
    local roster = {}
    -- Use the last full UTC day before reset so Today has a full evening.
    local day = math.floor(addon.historySince("week", GetServerTime()) / 86400) - 1
    local now = day * 86400 + 22*3600
    local data = {mode = mode, db = db, player = player, key = key, now = now, roster = roster}
    if mode == "empty" then return data end

    local small = mode == "close"
    for i, name in ipairs(names) do
        if name ~= player and (not small or i <= 3) then
            roster[name] = true
            local peer = {lockout = true, day = day, received = now - i*120, quality = {}, rareNeed = {}, qualityWins = {}}
            db.peers[key][name] = peer
            for j, period in ipairs({"today", "week", "all"}) do
                local count = small and i*4 or (i == 15 and 19 or (17-i)*j+7)
                local needs = i == 14 and 0 or math.floor(count*.4)
                local avg = 41 + (i*13)%21
                local greed = avg-3
                if mode == "tie" and i <= 2 then
                    count, needs, avg, greed = 30*j, 12*j, 83, 75
                end
                local greens, blues = math.floor(count*.5), math.floor(count*.36)
                local epics = count - greens - blues
                peer.quality[period] = {greens, greens*avg, blues, blues*greed,
                    epics, (needs-greens)*avg + (count-needs-blues)*greed}
                peer.qualityWins[period] = {math.floor(greens*.55), math.floor(blues*.35)}
                local contender = i == 1 or (mode == "tie" and i == 2)
                local losses = math.min(needs, i == 6 and 4 or (i == 5 and 2 or 1))
                local wins = small and 0 or math.min(needs-losses, contender and (mode == "tie" and 10*j or j+7) or i % 4)
                peer.rareNeed[period] = {wins, losses}
                peer[period] = {Need = {count = needs, sum = needs*avg},
                    Greed = {count = count-needs, sum = (count-needs)*greed}}
                if period == "week" then
                    -- Synthetic score reports let the standings show a spread, even offline.
                    local drought = i == 6 and 8 or i == 8 and 5 or i % 4
                    local raidWins = not small and contender and (mode == "tie" and 5 or 2) or 0
                    local dungeonWins = not small and not contender and i % 2 or 0
                    local blueWins = not small and i ~= 6 and i ~= 14 and i % 4 or 0
                    if i ~= 15 then
                        local wins = raidWins+dungeonWins+blueWins
                        local sample = math.min(math.max(needs, wins+drought), wins+(wins+1)*drought)
                        local ms = i == 14 and sample or sample >= 4 and i % 4 or 0
                        local sr = sample >= 4 and math.min(sample-ms, i % 3) or 0
                        local diceAvg = i == 6 and 27 or i == 14 and 20 or avg
                        peer.scorePreview = {reset=math.floor(addon.historySince("week", now)/60),
                            raid=raidWins, dungeon=dungeonWins, blue=blueWins,
                            count=sample, sum=sample*diceAvg, drought=drought,
                            msCount=ms, msSum=ms*(diceAvg+5), srCount=sr, srSum=sr*(diceAvg-5)}
                        local contests, remaining = {}, sample-wins
                        for n = 1, wins+1 do
                            local batch = math.min(remaining, drought)
                            for k = 1, batch do contests[#contests+1] = {base=3, field=3} end
                            remaining = remaining-batch
                            if n <= wins then
                                contests[#contests+1] = {win=true, field=mode == "tie" and contender and 12 or 4,
                                    base=n <= raidWins and 8 or n <= raidWins+dungeonWins and 6 or 3}
                            end
                        end
                        addon.weeklyStreaks(peer.scorePreview, contests)
                        if mode == "tie" and i == 2 then peer.scorePreview = db.peers[key][names[1]].scorePreview end
                    end
                    local tied = losses > 0 and i == 3
                    local low = i == 2 and wins > 0
                    local chase = i == 5 and wins > 0 and losses >= 2
                    local rematch = tied and wins > 0
                    local flags = (tied and 2 or 0) + (low and 4 or 0) + (chase and 8 or 0) + (rematch and 16 or 0)
                    peer.stories = {flags, wins > 0 and i == 2 and 6 or 0, wins, losses, 0, tied and 88 or 0,
                        low and 19 or 0, chase and 2 or 0, rematch and 84 or 0}
                end
            end
        end
    end
    for serial, sample in ipairs(epicReports) do
        local hours, item, reporter, place, signature, value, winning, won, opponents, dice, rollOff = unpack(sample)
        local author, at = names[reporter], math.floor(now - hours*3600)
        if roster[author] then
            local id = author .. ":" .. at .. ":" .. serial
            db.epicLoot[key][id] = {id = id, author = author, at = at, serial = serial, item = item,
                place = place, signature = signature, value = value, winning = winning, won = won == true,
                opponents = opponents, dice = dice, rollOff = rollOff}
            if item == 17063 then
                local observed = {}
                for _, p in ipairs({{2, 93, true}, {1, 76, false}, {11, 52, false}}) do
                    local name = names[p[1]]
                    if roster[name] then observed[name] = {p[2], p[3]} end
                end
                db.epicLoot[key][id].observed = observed
            end
        end
    end
    local offsets = {0, 1, 1, 2, 4, 6, 9, 14, 21}
    for i = small and 1 or #instances, 1, -1 do
        local raid = i == 1 or i == 7
        local instanceType = raid and "raid" or "party"
        local map = ({409, 329, 329, 230, 209, 289, 469, 429, 36})[i]
        local finish = now - offsets[i]*86400 - (i == 3 and 4800 or 0)
        local start = finish - (raid and 8100 or 2100 + 90*i)
        local run = addon.visit(db, key, start, {name = instances[i], kind = raid and "raid" or "party",
            signature = "demo" .. i}, "start")
        local n = small and 19 or (raid and 26 or 9+i)
        for k = 1, n do
            local v = (k*37 + i*11 + k*k*3) % 100 + 1
            if k == 1 then v = 1 elseif k == 2 then v = 100 elseif k <= 5 then v = 80+k end
            local won = not small and v > 68
            local link = items[(k-1)%#items+1]
            if not won and (k == 1 or k == 7) then link = "|cnIQ4:|Hitem:873|h[Staff of Jordan]|h|r" end
            local state = (k%3 == 0 or k == 1 or k == 7 or k == 11) and 0 or 3
            local me = {player, state, v, won and 3 or 1}
            local gap = (k*11+i*3)%29+1
            if k == 4 or k == 7 then gap = 0 end
            local rival = {names[1+(k+3*i)%9], state, won and v-gap or v+gap, won and 0 or 2}
            local field = small and 4 or 2+(k+i)%4
            local players = {won and me or rival, won and rival or me}
            for j=3,field do
                local index = 1+(k+3*i+j-2)%9
                players[j] = {names[index],state,math.max(1,v-gap-j),0}
            end
            if field < 5 then players[#players+1] = {names[10],5,0,0} end
            addon.record(db, key, {kind = state == 0 and "Need" or "Greed", value = v,
                instance = run.name, instanceType = instanceType, instanceID = map,
                players = players, handle = i*100+k, outcome = won and "win" or "loss", competitors = field,
                winning = won and v or v+gap, runner = won and v-gap or 0, tied = gap == 0,
                at = start + k*60, item = link, itemLevel=raid and 75 or 55})
        end
        if i == 1 then
            addon.record(db, key, {kind = "Greed", value = 85, at = finish-8, handle = 190,
                item = "|cnIQ2:|Hitem:12735|h[Frayed Abomination Stitching]|h|r",
                players = {{player, 3, 85, 3}, {names[2], 3, 71, 0}},
                outcome = "win", winning = 85, runner = 71, competitors = 2})
            addon.record(db, key, {kind = "Greed", value = 0, at = finish-7, handle = 191,
                item = "|cnIQ3:|Hitem:13373|h[Band of Flesh]|h|r",
                players = {{names[2], 0, 24, 2}, {player, 3, 0, 1}, {names[1], 5, 0, 0}},
                outcome = "priority", winning = 24, competitors = 1})
        end
        for k = 1, 4 do
            local roll = {kind = "Manual", value = (k*19+i*7)%100+1, at = finish-5+k,
                instance = run.name, instanceType = instanceType, instanceID = map}
            if not small and raid and k > 1 then
                local win = k == 4
                if k == 3 then roll.value = 95 end
                if win then roll.value = 84 end
                roll.rollOff = {source="Gargul", item=items[k], field=4+k*2, scoreField=4+k*2, itemLevel=75, best=win and 73 or 96,
                    contested=true, contestedWin=win, crown=win and 1 or 2, winner=win and player or names[5], scorePool=k == 3 and "SR" or "MS"}
            end
            addon.record(db,key,roll)
        end
        for index = 1, (small and 3 or raid and 12 or 4) do
            local name = names[index]
            if roster[name] then
                local high, low = index == 1 and 100 or 96-index, index+2
                local sum = 260+index*7
                run.peers[name] = {count = 6, sum = sum, needs = 2, needSum = 110, greeds = 4, greedSum = sum-110,
                    high = high, low = low, hundreds = high == 100 and 1 or 0, ones = 0, hot = 1, cold = 1}
            end
        end
        -- Simulate the last in-instance heartbeat before closing a long visit.
        run.seen = finish
        addon.visit(db, key, finish, nil, "end")
    end
    if not small then
        addon.archiveFame(db.records[key], {at=now-38*86400, kind="Need", item=items[1], instance="Stratholme",
            value=12, winning=12, competitors=3, outcome="win"})
        for i=1,10 do
            addon.archiveFame(db.records[key], {at=now-(38-i/2)*86400, kind="Need", item=items[3],
                instance="Scholomance", value=50+i, winning=81, competitors=2, outcome="loss",
                players={{names[5],0,81,2},{player,0,50+i,1}}})
        end
        for i=12,1,-1 do
            local at = now-i*7*86400
            local winner = ({1, 2, 1, 1, 1, 5, 2, 3, 5, 5, 1, 3})[i]
            local rows = {{name=names[winner], weeklyScore={crown=true, total=70}},
                {name=names[6+i%4], weeklyScore={peasant=true, total=-40}}}
            if i == 2 then rows[3] = {name=names[3], weeklyScore={crown=true, total=70}} end
            addon.noteChampions(db, key, at, rows)
        end
    end
    return data
end

function addon.windowData(scope, page)
    if not active then return liveData(scope) end
    -- Settings and slash commands always act on the real character.
    RollGodFrame:SetTitle(page == 6 and "Roll God — Live settings" or "Roll God — Demo")
    if page == 6 then return liveData(scope) end
    local d = active
    return d.db, d.key, "The Lucky Few", d.now, addon.standings(d.db, d.key, d.player, d.roster, scope, d.now)
end

local function switch(mode)
    if mode == "off" then active = nil else active = build(mode) end
    if RollGodFrame then
        RollGodFrame.luck.selected = nil
        RollGodFrame.hall.rivalries.selected = nil
        RollGodFrame.guild.standings.key = nil
    end
    local f = addon.showWindow()
    if not menu then
        menu = CreateFrame("DropdownButton", nil, f, "WowStyle1DropdownTemplate")
        menu:SetPoint("TOPRIGHT", -18, -45)
        menu:SetWidth(145)
        menu:SetupMenu(function(_, root)
            for _, id in ipairs(scenarios) do
                root:CreateRadio(labels[id], function() return active and active.mode == id end, function() switch(id) end)
            end
        end)
    end
    f.heading:SetWidth(active and 270 or 435)
    menu:SetShown(active ~= nil)
    if active then menu:GenerateMenu() else f:SetTitle("Roll God") end
end

function addon.command(message)
    local cmd, arg = message:lower():match("^%s*(%S*)%s*(.-)%s*$")
    if cmd ~= "demo" then return command(message) end
    if arg == "" then arg = active and "off" or "full" end
    if not labels[arg] then return print("Roll God: /rollgod demo [full, tie, close, empty, off]") end
    switch(arg)
end
