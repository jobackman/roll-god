-- Two independent addon instances with controlled timers and packet delivery.
local now = 21004 * 86400 + 100 -- Monday UTC
local names = { "Lucy On", "Lucy Off" }
local function client(index, db, account)
    -- Epic Loot has its own three-client transport spec.
    local c = { name = names[index], guild = "Realm:Guild", db = db or {shareEpicLoot = false},
        queue = {}, sent = {}, roster = names, celebrations = {} }
    local env = setmetatable({
        RollGodDB = c.db,
        RollGodAccountDB = account,
        issecretvalue = function(value) return c.protected ~= nil and value == c.protected end,
        GetServerTime = function() return now end,
        GetTime = function() return now end,
        GetUnitName = function(unit) return unit == "player" and c.name or names[3 - index] end,
        IsInGroup = function() return c.group end,
        IsInRaid = function() return false end,
        GetNumSubgroupMembers = function() return c.group and 1 or 0 end,
        GetNormalizedRealmName = function() return "Realm" end,
        GetNumGuildMembers = function() return #c.roster end,
        GetGuildRosterInfo = function(i) return c.roster[i] end,
        IsInGuild = function() return true end,
        C_GuildInfo = { GuildRoster = function() end },
        C_Timer = { After = function(delay, fn) table.insert(c.queue, { delay, fn }) end },
        C_Item = { GetItemInfo = function() return nil, nil, nil, 60 end },
        ITEM_QUALITY_COLORS = {[4] = {hex = "|cffa335ee"}},
        Enum = { SendAddonMessageResult = { Success = 0 } },
        C_ChatInfo = {
            IsAddonMessagePrefixRegistered = function() return true end,
            SendAddonMessage = function(prefix, text, channel)
                assert(prefix == "RollGod2" and channel == "GUILD" and #text <= 220)
                table.insert(c.sent, text)
                return 0
            end,
        },
    }, { __index = _G })
    local addon = { identity = function() return c.guild end,
        announceCelebration = function(data) c.celebrations[#c.celebrations+1] = data end }
    for _, file in ipairs({ "src/data/Storage.lua", "src/data/Stats.lua", "src/guild/WeeklyScore.lua", "src/visits/Runs.lua", "src/visits/RunSync.lua", "src/guild/AwardRules.lua", "src/guild/StoryAwards.lua", "src/guild/Competition.lua", "src/celebrations/GuildCelebrations.lua", "src/guild/Sync.lua", "src/celebrations/LiveCelebrations.lua" }) do
        setfenv(assert(loadfile(file)), env)("RollGod", addon)
    end
    c.addon = addon
    addon.open(c.db, now)
    addon.startSync()
    function c:lastPacket(tag)
        for i = #self.sent, 1, -1 do
            if self.sent[i]:match("^" .. tag .. ":") then return self.sent[i] end
        end
    end
    function c:flush()
        assert(#self.queue == 1)
        local timer = table.remove(self.queue, 1)
        now = now + math.ceil(timer[1])
        timer[2]()
        local last = #self.sent
        while self.sent[last]:match("^P[12345]:") or self.sent[last]:match("^C[23]:") or self.sent[last]:match("^T[1234]:") or self.sent[last]:match("^V3:") do
            last = last - 1
        end
        return self.sent[last]
    end
    function c:roll(kind, value)
        addon.record(self.db, self.guild, { kind = kind, value = value, at = now })
        addon.changed(self.guild)
    end
    function c:rows(scope)
        return addon.standings(self.db, self.guild, self.name, { [names[1]]=true, [names[2]]=true }, scope, now)
    end
    return c
end

-- Same account, separate character saves, no guild messages delivered.
do
    local account = {}
    local main = client(1, {sharing = false}, account)
    local guild = main.guild
    assert(account[guild][main.name].revision == 0)
    main:roll("Need", 77)
    main.guild = "unknown" -- guild query no longer works during logout
    main.addon.saveAccountStandings(now)
    assert(account[guild][main.name].revision == 1)
    assert(#main.sent == 0)
    local alt = client(2, nil, account)
    local rows = alt.addon.guildRows("week", now)
    assert(#rows == 2 and rows[1].name == main.name and rows[1].Need.sum == 77)
    assert(not rows[1].isPlayer and rows[2].isPlayer and not next(alt.db.peers))
    alt:roll("Greed", 45)
    alt.addon.saveAccountStandings(now)
    account[guild][main.name] = nil -- upgrade with existing character history
    main = client(1, main.db, account)
    assert(account[guild][main.name].revision == 1)
    main:roll("Need", 88)
    rows = main.addon.guildRows("all", now)
    assert(#rows == 2 and rows[1].isPlayer and rows[1].Need.sum == 165)
    assert(rows[2].name == alt.name and rows[2].Greed.sum == 45)
    assert(#main.addon.guildRows("today", now + 86400) == 1)
    assert(#main.addon.guildRows("week", now + 7 * 86400) == 1)
    main.roster = {main.name}
    main.addon.refreshGuild()
    assert(#main.addon.guildRows("all", now) == 1)
end

local a, b = client(1), client(2)
for i = 1, 19 do a:roll("Need", 65) end
for i = 1, 100 do b:roll("Greed", 60) end
a:roll("Manual", 100)
assert(not a:rows("all")[1].qualified)
local helloA, helloB = a:flush(), b:flush()
local function deliver(c, packet, sender)
    return c.addon.receive("RollGod2", packet, "GUILD", sender)
end
for _, bad in ipairs({ "", "H:1", helloA .. ":0", helloA .. "x", string.rep("0", 221),
    (helloA:gsub(":19:1235", ":19:9999")), (helloA:gsub(":20:", ":99:", 1)) }) do
    assert(not b.addon.decode(bad, now))
end
b.addon.receive("RollGod2", helloA, "PARTY", a.name)
b.addon.receive("Other", helloA, "GUILD", a.name)
deliver(b, helloA, "Stranger")
b.protected = helloA
deliver(b, helloA, a.name)
b.protected = nil
deliver(b, helloA, a.name .. "-Elsewhere")
deliver(b, helloB, b.name)
assert(not next(b.db.peers))
deliver(b, helloA, a.name .. "-Realm")
deliver(b, helloA, a.name)
deliver(a, helloB, b.name)
assert(#b.queue == 1 and b.queue[1][1] >= 10)
a:roll("Need", 65)
local update = a:flush()
deliver(b, update, a.name)
deliver(b, update, a.name)
deliver(b, helloA, a.name)
deliver(a, b:flush(), b.name)
assert(#a.queue == 0 and #b.queue == 0)
for _, c in ipairs({ a, b }) do
    local rows = c:rows("today")
    assert(#rows == 2 and rows[1].name == b.name and not rows[2].qualified)
    assert(rows[2].count == 20 and rows[2].average == 65)
end
now = now + 86400
assert(#b:rows("today") == 1 and #b:rows("week") == 2)
now = now + 7 * 86400
assert(#b:rows("week") == 1 and #b:rows("all") == 2)
assert(not b.addon.decode(helloA, now))
b.addon.syncCommand("forget lucy on")
assert(#b:rows("all") == 1)
for i = 1, 20 do b:roll("Greed", 65); a:roll("Need", 65) end
local packet = a:flush()
deliver(b, packet, a.name)
local ranked = b:rows("week")
assert(#ranked == 2 and not ranked[1].rank and not ranked[2].rank)
local sentBeforeOff = #b.sent
b.addon.syncCommand("off")
b:flush()
assert(#b.sent == sentBeforeOff)
b.addon.syncCommand("on")
b.guild = "Realm:NewGuild"
b:flush()
assert(#b.sent == sentBeforeOff)
b.addon.refreshGuild()
local fresh = b:flush()
assert(b.addon.decode(fresh, now).revision == 0)
assert(#b:rows("all") == 1)
-- A quality companion cannot stand alone, override guild defaults or count
-- manual rolls. A later revision invalidates it until a new companion arrives.
local sender, receiver = client(1), client(2)
local function loot(id, quality, value)
    sender.addon.record(sender.db, sender.guild, {kind = "Need", value = value, at = now,
        item = ("|cnIQ%d:|Hitem:%d|h[Private]|h|r"):format(quality, id)})
    sender.addon.changed(sender.guild)
end
loot(12735, 2, 100)
loot(42, 2, 80)
loot(43, 3, 60)
loot(44, 4, 20)
sender:roll("Manual", 99)
sender.addon.filter(sender.db, 12735, false)
sender.addon.filter(sender.db, 42, true)
local quality = sender:flush()
assert(quality == "A:" .. math.floor(now/86400) .. ":4" .. (":1:80:1:60:1:20"):rep(3))
assert(not deliver(receiver, quality, sender.name))
assert(deliver(receiver, sender.sent[1], sender.name))
assert(not deliver(receiver, quality:gsub(":4:", ":3:", 1), sender.name))
assert(not deliver(receiver, quality:gsub("1:80", "1:79"), sender.name))
assert(not deliver(receiver, quality:gsub("1:80", "2:80"), sender.name))
assert(deliver(receiver, quality, sender.name))
assert(not deliver(receiver, quality, sender.name))
local peer = receiver.db.peers[receiver.guild][sender.name]
assert(peer.quality.week[2] == 80 and peer.quality.all[6] == 20)
loot(42, 2, 30)
local updatedQuality = sender:flush()
assert(deliver(receiver, sender:lastPacket("S"), sender.name))
assert(not receiver.db.peers[receiver.guild][sender.name].quality)
assert(not deliver(receiver, quality, sender.name))
assert(deliver(receiver, updatedQuality, sender.name))
assert(receiver.db.peers[receiver.guild][sender.name].quality.today[2] == 110)
local function awardByID(awards, id)
    for _, award in ipairs(awards) do if award.id == id then return award end end
end
local contenders = {
    {name = "Z", Need = {count = 0}, Greed = {count = 3, sum = 120}},
    {name = "A", Need = {count = 0}, Greed = {count = 3, sum = 100}},
    {name = "B", Need = {count = 2, sum = 60}, Greed = {count = 2, sum = 150},
        quality = {2, 160, 0, 0, 1, 25}},
    {name = "C", Need = {count = 3, sum = 150}, Greed = {count = 0}},
    {name = "D", Need = {count = 0}, Greed = {count = 2, sum = 140}},
}
local daily, reporting = receiver.addon.guildAwards(contenders, {}, "today")
local weekly = receiver.addon.guildAwards(contenders, {}, "week")
assert(reporting == 1 and not awardByID(daily, 4)) -- A low Epic average alone isn't evidence of a loss.
assert(not awardByID(daily, 2) and not awardByID(weekly, 2) and not awardByID(weekly, 4))
assert(awardByID(daily, "Need").winners[1].name == "C" and not awardByID(weekly, "Need"))
local greedOnly = awardByID(daily, "greedOnly").winners
assert(#greedOnly == 2 and greedOnly[1].name == "A" and greedOnly[2].name == "Z")
assert(awardByID(daily, "goblin").winners[1].name == "C")
assert(awardByID(daily, "vendor").winners[1].name == "B")
assert(#receiver.addon.guildAwards({{name = "No rolls", Need = {}, Greed = {}}}, {}, "today") == 0)
local cursed = receiver.addon.guildAwards({
    {name = "One loss", Need = {count = 1, sum = 1}, Greed = {}, epicLosses = {1, 1}},
    {name = "Lower rolls", Need = {count = 2, sum = 3}, Greed = {}, epicLosses = {2, 3}},
    {name = "Z", Need = {count = 3, sum = 290}, Greed = {}, epicLosses = {3, 290}},
    {name = "A", Need = {count = 3, sum = 240}, Greed = {}, epicLosses = {3, 240}},
}, {}, "today")
local epicWinners = awardByID(cursed, 4).winners
assert(#epicWinners == 2 and epicWinners[1].name == "A" and epicWinners[2].name == "Z")
assert(epicWinners[2].detail == "3 losses  •  96.7 avg on losses")

local chaser, observer = client(1), client(2)
local epicLink = "|cnIQ4:|Hitem:873|h[Private Epic]|h|r"
local function contest(handle, kind, value, outcome, link)
    chaser.addon.record(chaser.db, chaser.guild, {kind = kind, value = value, at = now,
        handle = handle, outcome = outcome, item = link or epicLink})
    chaser.addon.changed(chaser.guild)
end
contest(1, "Need", 96, "loss")
contest(2, "Need", 99)
contest(3, "Need", 100, "win")
contest(4, "Greed", 2, "loss")
contest(5, "Need", 1, "loss", "|cnIQ3:|Hitem:44|h[Private Rare]|h|r")
contest(6, "Need", 2, "loss", "|cnIQ4:|Hitem:12735|h[Ignored]|h|r")
local firstEpic = chaser:flush()
assert(firstEpic == ("E:%d:5"):format(math.floor(now/86400)) .. (":1:96"):rep(3))
assert(not deliver(observer, firstEpic, chaser.name))
assert(deliver(observer, chaser.sent[1], chaser.name))
assert(not deliver(observer, firstEpic:gsub(":1:96$", ":1:95"), chaser.name))
assert(not deliver(observer, firstEpic:gsub(":1:96", ":3:300"), chaser.name))
assert(deliver(observer, firstEpic, chaser.name))
assert(not deliver(observer, firstEpic, chaser.name))
assert(not awardByID(observer.addon.guildAwards(observer:rows("week"), {}, "week"), 4))
contest(2, "Need", 99, "loss") -- Late outcome: same numeric snapshot revision.
local updatedEpic = chaser:flush()
assert(updatedEpic == ("E:%d:5"):format(math.floor(now/86400)) .. (":2:195"):rep(3))
assert(deliver(observer, updatedEpic, chaser.name))
assert(not deliver(observer, firstEpic, chaser.name))
for _, c in ipairs({chaser, observer}) do
    local award = awardByID(c.addon.guildAwards(c:rows("week"), {}, "week"), 4)
    assert(award.winners[1].name == chaser.name and award.winners[1].detail == "2 losses  •  97.5 avg on losses")
end
contest(7, "Need", 50) -- A new revision invalidates the old companion.
local firstNewPacket = #chaser.sent + 1
local currentEpic = chaser:flush()
assert(deliver(observer, chaser.sent[firstNewPacket], chaser.name))
assert(not deliver(observer, updatedEpic, chaser.name))
assert(deliver(observer, currentEpic, chaser.name))
local later = now + 31*86400
local record = chaser.db.records[chaser.guild]
chaser.addon.pruneHistory(record, later)
assert(#record.history == 0)
local archived = chaser.addon.epicLossStats(record, later)
assert(archived.all[1] == 2 and archived.all[2] == 195 and archived.week[1] == 0 and archived.today[1] == 0)
local function dice(name, n, ns, g, gs)
    return {name = name, Need = {count = n, sum = ns}, Greed = {count = g, sum = gs},
        Manual = {count = 2, sum = 200}}
end
local guildAwards = receiver.addon.guildAwards
local nearMisses = guildAwards({dice("Single 100", 1, 100, 0, 0), dice("Single 1", 0, 0, 1, 1),
    dice("Rounds to 50.5", 200, 10099, 0, 0), dice("Too few", 8, 404, 0, 0),
    dice("Not all 100s", 1, 100, 1, 99), dice("Not all 1s", 1, 1, 1, 2)}, {}, "today")
for _, id in ipairs({"perfect", "ones", "balance"}) do assert(not awardByID(nearMisses, id)) end
local rare = guildAwards({dice("Z", 3, 300, 0, 0), dice("A", 1, 100, 2, 200),
    dice("Two 100s", 0, 0, 2, 200), dice("Two 1s", 1, 1, 1, 1),
    dice("Balanced", 5, 245, 5, 260)}, {}, "week")
local perfect = awardByID(rare, "perfect")
assert(#perfect.winners == 2 and perfect.winners[1].name == "A" and perfect.winners[2].name == "Z")
assert(awardByID(rare, "ones").winners[1].name == "Two 1s")
assert(awardByID(rare, "balance").winners[1].name == "Balanced")
local featured = receiver.addon.featuredAwards(rare)
assert(featured[1].id == "perfect" and featured[2].id == "twoHats")

local stories = {
    {name = "Busy", Need = {count = 6, sum = 150}, Greed = {count = 12, sum = 300},
        quality = {12, 300, 5, 125, 1, 25}, qualityWins = {3, 2}},
    {name = "Collector", Need = {count = 4, sum = 320}, Greed = {count = 4, sum = 320},
        quality = {4, 320, 2, 160, 2, 160}, qualityWins = {2, 1}, crown = {1, 3}, losses = 3},
    {name = "Unreported", Need = {count = 8, sum = 792}, Greed = {count = 7, sum = 693},
        quality = {13, 1287, 2, 198, 0, 0}, losses = 8},
    {name = "Too few", Need = {count = 2, sum = 100}, Greed = {count = 2, sum = 100},
        crown = {0, 2}, losses = 2},
}
local earned = guildAwards(stories, {}, "all")
assert(awardByID(earned, 2).winners[1].name == "Busy") -- Confirmed wins beat volume and averages.
assert(awardByID(earned, 3).winners[1].detail == "2 contested Rare wins")
assert(awardByID(earned, "twoHats").winners[1].name == "Collector")
assert(awardByID(earned, "lootCursed").winners[1].name == "Collector")
local tieCurse = guildAwards({stories[2], {
    name = "Winless", Need = {count = 3, sum = 150}, Greed = {}, crown = {0, 3}, losses = 3,
}}, {}, "all")
local curseWinners = awardByID(tieCurse, "lootCursed").winners
assert(#curseWinners == 2 and curseWinners[1].name == "Collector" and curseWinners[2].name == "Winless")
local missed = guildAwards({stories[3], stories[4]}, {}, "week")
for _, id in ipairs({"twoHats", "lootCursed"}) do assert(not awardByID(missed, id)) end
featured = receiver.addon.featuredAwards(earned)
assert(featured[1].id == "lootCursed" and featured[2].id == 2)
local winnerClient, watching = client(1), client(2)
local function drop(handle, quality, kind, value, outcome, at, id)
    winnerClient.addon.record(winnerClient.db, winnerClient.guild, {kind = kind, value = value, at = at or now,
        handle = handle, outcome = outcome, item = ("|cnIQ%d:|Hitem:%d|h[Private]|h|r"):format(quality, id or quality)})
    winnerClient.addon.changed(winnerClient.guild)
end
-- Neither rank is based on the number, and only Green includes solo wins.
drop(20, 2, "Greed", 5, "solo", now - 31*86400)
drop(21, 2, "Need", 6, "win")
drop(22, 3, "Need", 22, "win")
drop(23, 3, "Greed", 100, "solo")
drop(24, 3, "Greed", 75)
drop(25, 2, "Need", 85, "loss")
drop(26, 2, "Greed", 0, "priority")
drop(27, 2, "Need", 50, "win", nil, 12735) -- Guild default excludes this item.
local firstWins = winnerClient:flush()
assert(firstWins == ("W:%d:6:2:1:1:1:1:1"):format(math.floor(now/86400)))
assert(not deliver(watching, firstWins, winnerClient.name))
assert(deliver(watching, winnerClient.sent[1], winnerClient.name))
assert(not deliver(watching, firstWins, winnerClient.name)) -- Needs the matching quality report too.
assert(deliver(watching, winnerClient.sent[2], winnerClient.name))
assert(not deliver(watching, firstWins:gsub(":2:1:1:1:1:1$", ":4:1:1:1:1:1"), winnerClient.name))
assert(not deliver(watching, firstWins:gsub(":1:1$", ":1:0"), winnerClient.name)) -- No blue roll predates Today.
assert(deliver(watching, firstWins, winnerClient.name))
assert(not deliver(watching, firstWins, winnerClient.name))
local function qualityAwards(c, scope)
    return c.addon.periodAwards(c:rows(scope), c.db, c.guild, scope, now)
end
for _, c in ipairs({winnerClient, watching}) do
    assert(awardByID(qualityAwards(c, "all"), 2).winners[1].detail == "2 Uncommon items won")
    assert(not awardByID(qualityAwards(c, "week"), 2) and not awardByID(qualityAwards(c, "all"), 3))
end
drop(24, 3, "Greed", 75, "win") -- Same revision: the dice were reported before the result.
local newWins = winnerClient:flush()
assert(newWins == ("W:%d:6:2:2:1:2:1:2"):format(math.floor(now/86400)))
assert(deliver(watching, newWins, winnerClient.name))
assert(not deliver(watching, firstWins, winnerClient.name))
for _, c in ipairs({winnerClient, watching}) do
    assert(awardByID(qualityAwards(c, "today"), 3).winners[1].name == winnerClient.name)
end

local alpha, beta = client(1), client(2)
local function need(client, handle, outcome, link, value)
    client.addon.record(client.db, client.guild, {kind = "Need", value = value or 80, at = now,
        instance="Raid", instanceType="raid", instanceID=409, item = link or "|cFF0070DD|Hitem:13368|h[Rare]|h|r",
        handle = handle, outcome = outcome, winning = outcome and 90 or nil})
    client.addon.changed(client.guild)
end
need(alpha, 1)
need(alpha, 2)
local base = alpha:flush()
local unresolved = alpha:lastPacket("C2")
assert(not deliver(beta, unresolved, alpha.name)) -- companion cannot stand alone
assert(deliver(beta, base, alpha.name))
assert(not beta:rows("today")[1].rank)
assert(deliver(beta, unresolved, alpha.name))
need(alpha, 1, "win")
assert(alpha:flush():match("^S:"))
local won = alpha:lastPacket("C2")
assert(not deliver(beta, (won:gsub("^C2:", "C:")), alpha.name))
assert(not deliver(beta, won .. ":0", alpha.name))
assert(not deliver(beta, won:gsub(":1:0$", ":2:0"), alpha.name))
assert(deliver(beta, won, alpha.name))
assert(not deliver(beta, unresolved, alpha.name))
local winner = beta:rows("today")[1]
assert(winner.name == alpha.name and winner.rank == 1 and winner.wins == 1)
need(beta, 1, "win")
local ties = beta:rows("today")
assert(ties[1].rank == 1 and ties[2].rank == 1 and ties[1].tied and ties[2].tied)
assert(deliver(alpha, beta:flush(), beta.name))
assert(deliver(alpha, beta:lastPacket("C2"), beta.name))
need(alpha, 2, "loss")
alpha:flush()
assert(deliver(beta, alpha:lastPacket("C2"), alpha.name))
local afterLoss = beta:rows("today")
assert(afterLoss[1].name == alpha.name and afterLoss[1].losses == 1)
assert(afterLoss[1].rank == 1 and afterLoss[2].rank == 1)
need(alpha, 3, "win", "|cnIQ2:|Hitem:2776|h[Uncommon]|h|r")
need(alpha, 4, "win", "|Hitem:42|h[Unknown quality]|h")
need(alpha, 5, "solo")
need(alpha, 6, "win", "|cnIQ5:|Hitem:19019|h[Legendary]|h|r")
need(alpha, 7, "loss", epicLink)
need(alpha, 8, "loss")
alpha:roll("Manual", 99)
alpha:flush()
assert(deliver(beta, alpha:lastPacket("S"), alpha.name))
local rare = alpha:lastPacket("C2")
assert(rare:match((":2:3"):rep(3) .. "$"))
assert(not deliver(beta, (rare:gsub((":2:3"):rep(3) .. "$", (":6:3"):rep(3))), alpha.name))
assert(deliver(beta, rare, alpha.name))
for _, c in ipairs({alpha, beta}) do
    local standings = c:rows("today")
    assert(standings[1].name == alpha.name and standings[1].wins == 2 and standings[1].losses == 3)
    assert(standings[1].rank == 1 and standings[2].rank == 2)
    local spotlight = c.addon.featuredAwards(c.addon.guildAwards(standings, {}, "today"))
    assert(spotlight[1].id == "lootCursed" and spotlight[1].winners[1].name == alpha.name)
end
print("Two-client guild sync, crown outcomes, standings and guild awards checks passed")

local ruler, challenger = client(1), client(2)
local function receiveTitles(receiver, sender)
    local snapshot = sender:lastPacket("S") or sender:lastPacket("H")
    deliver(receiver, (snapshot:gsub("^H:", "S:")), sender.name)
    deliver(receiver, sender:lastPacket("C2"), sender.name)
    deliver(receiver, sender:lastPacket("P5"), sender.name)
end
ruler:flush()
challenger:flush()
receiveTitles(ruler, challenger)
receiveTitles(challenger, ruler)
assert(not ruler:lastPacket("V3") and not challenger:lastPacket("V3"))
need(ruler, 1, "win")
ruler:flush()
local throne = assert(ruler:lastPacket("V3"))
assert(throne:match(":39:39:0$") and ruler.celebrations[1].kind == "rollGod" and not ruler.celebrations[1].guild)
assert(not deliver(challenger, throne, ruler.name))
receiveTitles(challenger, ruler)
assert(not deliver(challenger, throne:gsub(":39:0$", ":40:0"), ruler.name))
assert(not deliver(challenger, throne:gsub("^V3:%d+", "V3:" .. (now - 20)), ruler.name))
assert(not deliver(challenger, throne, "Stranger"))
challenger.db.guildCelebrations = false
assert(not deliver(challenger, throne, ruler.name))
challenger.db.guildCelebrations = true
assert(deliver(challenger, throne, ruler.name))
assert(not deliver(challenger, throne, ruler.name))
assert(challenger.celebrations[1].score.wins == 1 and challenger.celebrations[1].guild)
need(challenger, 1, "win")
challenger:flush()
receiveTitles(ruler, challenger)
assert(not challenger:lastPacket("V3")) -- shared lead
assert(ruler:rows("week")[2].rank == 1)
for i = 2, 5 do need(challenger, i, "loss", nil, 1) end
challenger:flush()
local both = assert(challenger:lastPacket("V3"))
receiveTitles(ruler, challenger)
assert(deliver(ruler, both, challenger.name))
assert(not deliver(ruler, both, challenger.name))
assert(#ruler.celebrations == 3 and ruler.celebrations[2].kind == "rollGod" and ruler.celebrations[3].kind == "rollPeasant")
assert(ruler.celebrations[2].roller == ruler.name and ruler.celebrations[3].score.losses == 4)
assert(ruler.celebrations[3].score.wins == 1 and ruler.celebrations[3].score.total < 0)
local awards = ruler.addon.guildAwards(ruler:rows("week"), {}, "week")
assert(awardByID(awards, "rollGod").winners[1].name == ruler.name)
assert(awardByID(awards, "lootCursed").winners[1].name == challenger.name)
-- A one-second drift between server time and the reset countdown isn't a new week.
local reset = challenger.addon.historySince("week", now) + 7 * 86400
now = now + 600
C_DateAndTime = {GetSecondsUntilWeeklyReset = function() return reset + 1 - now end}
challenger.addon.changed(challenger.guild)
challenger:flush()
assert(challenger:lastPacket("V3") == both, "unchanged standings were rebroadcast")
local repeated = both:gsub("^V3:%d+", "V3:" .. now)
assert(not deliver(ruler, repeated, challenger.name))
C_DateAndTime = nil
ruler = client(1, ruler.db)
ruler:flush()
receiveTitles(ruler, challenger)
assert(not deliver(ruler, repeated, challenger.name))
need(challenger, 6, "loss", nil, 1)
challenger:flush()
assert(challenger:lastPacket("V3") == both) -- extending a lead
receiveTitles(ruler, challenger)
for i = 7, 9 do need(challenger, i, "win") end
challenger:flush()
receiveTitles(ruler, challenger)
local reclaim = assert(challenger:lastPacket("V3"))
assert(reclaim ~= both and deliver(ruler, reclaim, challenger.name))
local reloaded = client(1, ruler.db)
reloaded:flush()
assert(not reloaded:lastPacket("V3"))
now = (math.floor(now/86400) + 7) * 86400
assert(not deliver(ruler, reclaim, challenger.name))
need(reloaded, 5, "win")
reloaded:flush()
local newWeek = assert(reloaded:lastPacket("V3"))
assert(newWeek:match(":39:39:0$"))
receiveTitles(challenger, reloaded)
assert(deliver(challenger, newWeek, reloaded.name))
do
    local holder, idle = client(1), client(2)
    need(holder, 1, "win")
    holder:flush()
    receiveTitles(idle, holder)
    need(idle, 1, "win", nil, 60)
    idle:flush()
    receiveTitles(holder, idle)
    assert(holder:rows("week")[1].name == holder.name and not idle:lastPacket("V3"))
    need(holder, 2, "loss", nil, 1)
    holder:flush()
    receiveTitles(idle, holder)
    assert(deliver(idle, holder:lastPacket("V3"), holder.name))
    for _, c in ipairs({holder, idle}) do
        local event = c.celebrations[#c.celebrations]
        assert(event.kind == "rollGod" and event.roller == idle.name)
        assert(event.score.total == 33 and event.score.wins == 1 and event.score.losses == 0)
        assert(c:rows("week")[1].name == idle.name)
    end
end
print("Weekly title handoffs, claim validation, reload and rollover passed")

local roller, spectator = client(1), client(2)
roller.addon.record(roller.db, roller.guild, {kind="Manual", value=95, at=now, instance="Raid", instanceType="raid", instanceID=409})
roller:flush()
receiveTitles(spectator, roller)
assert(not roller:lastPacket("C3") and not spectator:rows("today")[1].qualified)
-- Simulate the verified award arriving at the same numeric revision.
local manual = roller.db.records[roller.guild].history[1]
manual.rollOff = {item = epicLink, contestedWin = true, scorePool="MS", crown=1}
roller.addon.changed(roller.guild)
roller:flush()
local rollOffPacket = assert(roller:lastPacket("C3"))
assert(roller:lastPacket("C2"):match((":0:0"):rep(3) .. "$"))
assert(rollOffPacket:match(":1:1:1$"))
assert(not deliver(spectator, rollOffPacket .. ":0", roller.name))
assert(not deliver(spectator, rollOffPacket:gsub(":1:1:1$", ":2:1:1"), roller.name))
assert(not deliver(spectator, rollOffPacket:gsub(":1:1:1$", ":1:1:0"), roller.name))
local rollOffClaim = assert(roller:lastPacket("V3"))
assert(not deliver(spectator, rollOffClaim, roller.name))
assert(deliver(spectator, rollOffPacket, roller.name))
assert(not deliver(spectator, rollOffPacket, roller.name))
assert(not deliver(spectator, rollOffClaim, roller.name))
assert(deliver(spectator, roller:lastPacket("P5"), roller.name))
assert(deliver(spectator, rollOffClaim, roller.name))
for _, c in ipairs({roller, spectator}) do
    local standings = c:rows("week")
    local leader = standings[1]
    assert(leader.name == roller.name and leader.rank == 1 and leader.wins == 1 and leader.losses == 0)
    assert((leader.Need.count or 0) == 0 and (leader.Greed.count or 0) == 0)
    assert(c.celebrations[1].kind == "rollGod")
end

local left, right = client(1), client(2)
local zone = { name = "Stratholme", kind = "party", signature = "D329.1" }
local function enter(c)
    c.group = true
    local run = c.addon.visit(c.db, c.guild, now, zone, "start")
    run.request = true
    c.addon.changed(c.guild)
    return run
end
local first = enter(left)
left:roll("Need", 100)
left:roll("Manual", 1)
left:flush()
local late = enter(right)
right:roll("Greed", 12)
local hello = right:flush()
assert(hello:sub(1, 2) == "Q:")
left.group = false
deliver(left, hello, right.name)
assert(not next(first.peers))
left.group = true
deliver(left, (hello:gsub("D329", "D111")), right.name)
deliver(left, hello .. ":1", right.name)
assert(not next(first.peers))
deliver(left, hello, right.name)
assert(left.addon.participant(first.peers[right.name]).low == 12)
local reply = left:flush()
deliver(right, reply, left.name)
local report = right.addon.participant(late.peers[left.name])
assert(report.hundreds == 1 and report.count == 1)
left:roll("Greed", 2)
local updated = left:flush()
assert(deliver(right, updated, left.name))
assert(not deliver(right, updated, left.name))
assert(not deliver(right, reply, left.name))
assert(right.addon.participant(late.peers[left.name]).count == 2)
local new = enter(right)
deliver(right, updated, left.name)
assert(not next(new.peers))
enter(left)
left:roll("Need", 1)
deliver(right, left:flush(), left.name)
report = right.addon.participant(new.peers[left.name])
assert(report.ones == 1 and report.count == 1)
print("Run sharing, late joins, separate groups and repeat visits passed")

-- Story awards share only the earned bits and best scores for the UTC week.
local storyteller, audience = client(1), client(2)
local function story(c, id, value, outcome, winning, competitors, item, kind, at)
    c.addon.record(c.db, c.guild, {kind = kind or "Need", at = at or now, handle = id,
        value = value, outcome = outcome, winning = winning, competitors = competitors,
        item = "|cnIQ4:|Hitem:" .. (item or 40) .. "|h[Private Loot]|h|r"})
    c.addon.changed(c.guild)
end
local start = storyteller.addon.historySince("week", now)
story(storyteller, 101, 100, "loss", 100, 4, nil, nil, start - 1) -- Last week.
story(storyteller, 102, 95, "loss", 99, 2)
story(storyteller, 103, 90) -- Unknown: must not bridge to the next loss.
story(storyteller, 104, 85, "loss", 85, 2)
story(storyteller, 105, 99, "loss", 100, 2, 12735) -- Fixed guild exclusion.
story(storyteller, 106, 60, "win", 60, 6)
story(storyteller, 107, 30, "loss", 80, 2, nil, "Greed")
story(storyteller, 108, 25, "solo", 25, 1)
story(storyteller, 109, 55, "win", 55, 4)
storyteller.addon.filter(storyteller.db, 40, true) -- Personal override never changes the report.
assert(storyteller:flush():match("^E:"))
local storyBase, storyFirst = storyteller:lastPacket("H"), storyteller:lastPacket("T3")
assert(storyFirst:match(":3:5:2:1:95:85:0:0:0$") and not storyFirst:find("Private"))
assert(not deliver(audience, storyFirst, storyteller.name))
assert(deliver(audience, storyBase, storyteller.name))
local function storyAwards(c, scope)
    return c.addon.periodAwards(c:rows(scope or "week"), c.db, c.guild, scope or "week", now)
end
local _, _, coverage = storyAwards(audience)
assert(coverage == 1) -- The base snapshot alone doesn't report achievements.
assert(not deliver(audience, storyFirst:gsub(":3:5:2:1:95:85:", ":32:5:2:1:95:85:"), storyteller.name))
assert(not deliver(audience, storyFirst:gsub(":3:5:2:1:95:85:", ":3:5:0:1:95:85:"), storyteller.name))
assert(not deliver(audience, storyFirst:gsub(":3:5:2:1:95:85:", ":3:5:99:1:95:85:"), storyteller.name))
assert(not deliver(audience, storyFirst:gsub(":95:85:", ":94:85:"), storyteller.name))
assert(not deliver(audience, storyFirst:gsub(":95:85:", ":95:0:"), storyteller.name))
assert(not deliver(audience, storyFirst .. ":0", storyteller.name))
local legacy = storyFirst:gsub("^T3:(%d+):(%d+):(%d+):(.+):95:85:0:0:0$", function(utc, rev, sent, scores)
    return ("T1:%s:%s:%d:%s"):format(utc, rev, tonumber(sent)-1, scores)
end)
assert(deliver(audience, legacy, storyteller.name))
assert(awardByID(storyAwards(audience), "storyTied").winners[1].detail == "Matched the winning die and lost")
assert(deliver(audience, storyFirst, storyteller.name))
assert(not deliver(audience, storyFirst, storyteller.name))
local earned, _, covered = storyAwards(audience)
assert(covered == 2)
assert(awardByID(earned, "storyCrowd").winners[1].detail == "5 opponents on one win")
assert(awardByID(earned, "storyHot").winners[1].detail == "2 consecutive wins")
assert(awardByID(earned, "storyRobbed").winners[1].detail == "Lost with a 95")
assert(awardByID(earned, "storyTied").winners[1].detail == "Tied at 85 and lost")
assert(not awardByID(earned, "storyCold"))
assert(not awardByID(storyAwards(audience, "today"), "storyTied"))
assert(not awardByID(storyAwards(audience, "all"), "storyTied"))

story(storyteller, 103, 90, "loss", 96, 2) -- Same revision; reconstruct in original roll order.
storyteller:flush()
local storyLate = storyteller:lastPacket("T3")
assert(storyLate:match(":11:5:2:3:95:85:0:3:0$"))
assert(not deliver(audience, storyteller:lastPacket("S"), storyteller.name))
assert(deliver(audience, storyLate, storyteller.name))
assert(not deliver(audience, storyFirst, storyteller.name))
for _, c in ipairs({storyteller, audience}) do
    assert(awardByID(storyAwards(c), "storyCold").winners[1].detail == "3 consecutive losses")
    assert(awardByID(storyAwards(c), "storyChase").winners[1].detail == "Won it after 3 losses")
end
story(audience, 110, 97, "loss", 99, 3)
story(audience, 111, 65, "win", 65, 6)
local combined = storyAwards(audience)
assert(#awardByID(combined, "storyCrowd").winners == 2) -- Shared ranked title.
local robbers = awardByID(combined, "storyRobbed")
assert(#robbers.winners == 2) -- All achievers, not ranked.
assert(robbers.description == "Example: Lost with a 97") -- Lucy Off sorts first.
assert(robbers.winners[1].detail == "Lost with a 97" and robbers.winners[2].detail == "Lost with a 95")
assert(#awardByID(combined, "storyTied").winners == 1)
now = start + 7 * 86400
assert(not awardByID(storyAwards(storyteller), "storyRobbed"))
assert(not awardByID(storyAwards(audience), "storyCrowd"))
print("Weekly story awards, privacy, coverage, late results and rollover passed")

local underdog, gallery = client(1), client(2)
local function duel(id, kind, value, outcome, otherState, item)
    local won = outcome == "win"
    local me = {underdog.name, kind == "Need" and 0 or 3, value, won and 3 or 1}
    local other = {"Private Rival", otherState, won and value - 1 or 99, won and 0 or 2}
    underdog.addon.record(underdog.db, underdog.guild, {kind = kind, value = value, at = now,
        handle = id, item = "|cnIQ4:|Hitem:" .. item .. "|h[Private Loot]|h|r", outcome = outcome,
        winning = won and value or 99, competitors = 2, players = won and {me, other} or {other, me}})
    underdog.addon.changed(underdog.guild)
end
duel(201, "Need", 85, "loss", 0, 40)
duel(202, "Need", 55, "loss", 0, 40)
duel(203, "Greed", 90, "win", 3, 40) -- After acquiring it on Greed, the chase is over.
duel(204, "Need", 25, "win", 3, 40) -- The old rival Greeded this time, so it isn't a rematch.
local pilot = storyAwards(underdog)
assert(awardByID(pilot, "storyLowWin").winners[1].detail == "Won with a 25")
assert(not awardByID(pilot, "storyChase") and not awardByID(pilot, "storyRematch"))
duel(205, "Need", 85, "loss", 0, 40)
duel(206, "Need", 65, nil, 0, 41) -- Unresolved Need on another item breaks the rematch chain.
duel(207, "Need", 65, "win", 0, 41)
assert(not awardByID(storyAwards(underdog), "storyRematch"))
duel(208, "Need", 78, "loss", 0, 40)
duel(209, "Need", 24, "win", 0, 40)
underdog:flush()
assert(deliver(gallery, underdog:lastPacket("H"), underdog.name))
local report = underdog:lastPacket("T3")
assert(report:match(":28:1:1:2:0:0:24:2:24$") and not report:find("Private"))
assert(not deliver(gallery, report:gsub(":24:2:24$", ":26:2:24"), underdog.name))
assert(not deliver(gallery, report:gsub(":24:2:24$", ":24:1:24"), underdog.name))
assert(deliver(gallery, report, underdog.name))
for _, c in ipairs({underdog, gallery}) do
    local awards = storyAwards(c)
    assert(awardByID(awards, "storyLowWin").winners[1].detail == "Won with a 24")
    assert(awardByID(awards, "storyChase").winners[1].detail == "Won it after 2 losses")
    assert(awardByID(awards, "storyRematch").winners[1].detail == "Won the rematch with a 24")
end
print("Low wins, item chases and rematches share examples without private details")

-- A late login receives the weekly report, not any live celebration packets.
do
    local actor, viewer = client(1), client(2)
    story(actor, 301, 1)
    story(actor, 302, 100, "win", 100, 2)
    local history = actor.db.records[actor.guild].history
    history[2][11] = 1
    actor:flush()
    local packet = actor:lastPacket("T4")
    assert(packet and not packet:find("Private"))
    assert(deliver(viewer, actor:lastPacket("H"), actor.name))
    assert(not deliver(viewer, packet:gsub(":100:0$", ":101:0"), actor.name))
    assert(not deliver(viewer, packet:gsub(":100:0$", ":100:42"), actor.name))
    assert(deliver(viewer, packet, actor.name))
    for _, c in ipairs({actor, viewer}) do
        local awards = storyAwards(c)
        assert(awardByID(awards, "storyOne") and awardByID(awards, "storyHundred"))
        assert(awardByID(awards, "storyShowdown").winners[1].detail == "Tied at 100 and won")
    end
    assert(#viewer.celebrations == 0)
    local manual = client(1)
    manual:roll("Manual", 99)
    manual.db.records[manual.guild].history[1].rollOff = {item = epicLink, tie = "loss"}
    manual:roll("Manual", 1) -- Ordinary manual rolls do not count.
    manual:flush()
    local late = client(2)
    assert(deliver(late, manual:lastPacket("H"), manual.name))
    assert(deliver(late, manual:lastPacket("T4"), manual.name))
    local awards = storyAwards(late)
    assert(awardByID(awards, "storyTied").winners[1].detail == "Tied at 99 and lost")
    assert(not awardByID(awards, "storyRobbed") and not awardByID(awards, "storyOne"))
end

-- Legacy diagnostic packets must not display or consume a live event's serial.
do
    local viewer = client(2)
    deliver(viewer, ("V1:%d:1:D:13368:0:0"):format(now), names[1])
    deliver(viewer, ("V1:%d:1:D:13368:4:0"):format(now), names[1])
    assert(#viewer.celebrations == 0)
    deliver(viewer, ("V1:%d:1:H:13368:4:0"):format(now), names[1])
    assert(#viewer.celebrations == 1 and viewer.celebrations[1].kind == "hundred")
end

-- Awarded roll-offs have a distinct wire event. Only a tied winner sends the
-- showdown; standalone 1s and 100s do not depend on winning the award.
local roller, spectator = client(1), client(2)
local epic = "|cffa335ee|Hitem:13368|h[Epic Item]|h|r"
local function rollOff(value, winning, won, dice, item)
    roller.addon.onRollOffCelebration(roller.guild, item or epic,
        {value = value, winning = winning, won = won, observed = dice})
end
local rival = "Private Rival"
local function relay(suffix, kind, value)
    local packet = assert(roller:lastPacket("V1"))
    assert(packet:sub(-#suffix) == suffix and not packet:find(rival, 1, true))
    deliver(spectator, packet, roller.name)
    local received = spectator.celebrations[#spectator.celebrations]
    assert(received.rollOff and received.kind == kind and received.value == value and not received.opponent)
end
local sent = #roller.sent
rollOff(98, 99, false, {{rival, 99, true}, {"Third", 99, false}})
rollOff(99, 99, false, {{rival, 99, true}})
local loss = roller.celebrations[1]
assert(loss.rollOff and loss.kind == "loss" and loss.opponent == rival and loss.tieCount == 2)
rollOff(1, 1, true, {})
rollOff(100, 100, true, {})
rollOff(100, 100, true, {{rival, 99, false}}, epic:gsub("|cffa335ee", "|cnIQ2:"))
assert(#roller.sent == sent and #roller.celebrations == 1)
rollOff(1, 99, false, {{rival, 99, true}})
relay(":O:13368:4:0:1", "guildOne", 1)
rollOff(100, 99, false, {{rival, 99, true}})
relay(":O:13368:4:0:100", "hundred", 100)
rollOff(99, 99, true, {{rival, 99, false}, {"Third", 99, false}})
relay(":R:13368:4:3:99", "showdown", 99)
rollOff(1, 1, true, {{rival, 1, false}})
relay(":R:13368:4:2:1", "showdown", 1)
rollOff(100, 100, false, {{rival, 100, true}})
assert(roller.celebrations[6].kind == "loss" and #roller.sent == sent + 4 and #spectator.celebrations == 4)
print("Roll-off celebration classification and winner-only guild showdowns passed")

-- Wednesday 07:00 UTC: Today includes rolls from two lockouts.
do
    local reset = 21006 * 86400 + 7 * 3600
    now = reset - 1
    C_DateAndTime = {GetSecondsUntilWeeklyReset = function() return (reset - now) % (7 * 86400) end}
    local source, viewer = client(1), client(2)
    local addon, db, guild = source.addon, source.db, source.guild
    local function need(value)
        addon.record(db, guild, {at = now, handle = value, kind = "Need", value = value, outcome = "win",
            item = "|cnIQ3:|Hitem:13368|h[Blue item]|h|r"})
    end
    local function sync()
        local snapshot, revision = addon.encode(db, guild, now)
        assert(deliver(viewer, snapshot, source.name))
        local quality, wins = addon.encodeQuality(db, guild, now, revision)
        assert(deliver(viewer, quality, source.name))
        assert(deliver(viewer, wins, source.name))
        assert(deliver(viewer, addon.encodeCrown(db, guild, now, revision), source.name))
    end
    need(72)
    sync()
    viewer.db.peers[guild][source.name].lockout = nil -- pre-upgrade Monday snapshot
    assert(#viewer:rows("week") == 1 and #viewer:rows("today") == 2)
    sync()
    assert(#viewer:rows("week") == 2)
    now = reset
    assert(#viewer:rows("week") == 1 and #viewer:rows("today") == 2)
    sync() -- Same revision and UTC day, new lockout.
    assert(viewer:rows("week")[1].wins == 0 and viewer:rows("today")[1].wins == 1)
    need(90)
    sync()
    assert(addon.stats(db, guild, "week", now).Need.sum == 90)
    assert(addon.stats(db, guild, "today", now).Need.sum == 162)
    assert(viewer:rows("week")[1].wins == 1 and viewer:rows("today")[1].wins == 2)
    now = reset + 5 * 86400
    assert(#viewer:rows("week") == 2 and addon.historySince("week", now) == reset)
    C_DateAndTime = nil
end
print("Midday weekly reset, guild snapshot refresh and nested periods passed")

do
    local source, viewer = client(1), client(2)
    local addon, db, guild = source.addon, source.db, source.guild
    addon.record(db, guild, {at=now, handle=999, kind="Need", value=90, outcome="win",
        item="|cnIQ4:|Hitem:30000|h[Raid item]|h|r", instance="Raid", instanceType="raid", instanceID=409})
    addon.record(db, guild, {at=now, handle=1000, kind="Need", value=70, outcome="solo",
        item="|cnIQ4:|Hitem:30001|h[Uncontested]|h|r", instance="Raid", instanceType="raid", instanceID=409,
        players={{source.name, 0, 70, 3}}})
    source:flush()
    local snapshot = source:lastPacket("H") or source:lastPacket("S")
    local packet = source:lastPacket("P5")
    assert(packet and not deliver(viewer, packet, source.name)) -- companion cannot create a peer
    assert(deliver(viewer, snapshot, source.name))
    local function remote()
        for _, row in ipairs(viewer:rows("week")) do if row.name == source.name then return row end end
    end
    assert(remote() and not remote().scorePreview) -- a legacy snapshot isn't a zero score
    assert(deliver(viewer, packet, source.name))
    assert(remote().scorePreview.raid == 1 and remote().scorePreview.soloRaid == 1 and remote().scorePreview.count == 1)
    assert(not deliver(viewer, packet, source.name) and remote().rank == 1)
    source.addon.saveAccountStandings(now)
    assert(getfenv(source.addon.saveAccountStandings).RollGodAccountDB[guild][source.name].scorePreview.raid == 1)
end
print("Weekly score transport and legacy coexistence passed")

-- Only the requester has the debug module; both clients have normal guild sync.
do
    local dev, release = client(1), client(2)
    local function transport(c)
        local env = getfenv(c.addon.receive)
        env.C_ChatInfo.SendAddonMessage = function(prefix, text, channel, target)
            assert(prefix == "RollGod2" and #text <= 220)
            c.packet = {text, channel, target}
            return 0
        end
        c.queue = {} -- discard pending login snapshots
        return env
    end
    transport(release)
    setfenv(assert(loadfile("src/debug/Diagnostics.lua")), transport(dev))("RollGod", dev.addon)
    release.addon.versionLabel = function() return "Version 1.2.3" end
    local replies, finished = {}, false
    local function request(target)
        return dev.addon.requestDiagnostic("version", target, function(name, value)
            replies[#replies+1] = {name, value}
        end, function() finished = true end)
    end
    assert(not dev.packet and not release.packet and not release.addon.requestDiagnostic)
    assert(request("Stranger") and not dev.packet)
    assert(not request())
    local question = dev.packet[1]
    assert(dev.packet[2] == "GUILD" and not dev.packet[3] and request())
    local function ask(text, channel, name)
        release.addon.receive("RollGod2", text, channel or "GUILD", name or dev.name)
    end
    ask(question, "PARTY")
    ask(question, "WHISPER", "Outsider")
    ask(question .. ":extra")
    ask("D1:Q:123:unknown")
    assert(#release.queue == 0)
    ask(question)
    ask(question)
    assert(#release.queue == 1 and not release.packet)
    table.remove(release.queue, 1)[2]()
    local reply = release.packet[1]
    assert(release.packet[2] == "WHISPER" and release.packet[3] == dev.name)
    local function answer(text, channel, name)
        dev.addon.receive("RollGod2", text, channel or "WHISPER", name or release.name)
    end
    answer(reply, "GUILD")
    answer(reply, "WHISPER", "Outsider")
    answer(reply:gsub(":%d+:", ":0:"), "WHISPER")
    answer(reply .. "|Ttexture|t")
    assert(#replies == 0)
    answer(reply)
    answer(reply)
    assert(#replies == 1 and replies[1][1] == release.name and replies[1][2] == "Version 1.2.3")
    table.remove(dev.queue, 1)[2]()
    assert(finished)
    now = now + 16
    dev.roster = {dev.name, release.name, "Third"}
    dev.addon.refreshGuild()
    assert(not request(release.name:lower()))
    assert(dev.packet[2] == "WHISPER" and dev.packet[3] == release.name)
    local targeted = dev.packet[1]:gsub(":Q:", ":R:") .. ":Development build"
    answer(targeted, "WHISPER", "Third")
    answer(reply)
    assert(#replies == 1)
    release.packet = nil
    ask(dev.packet[1], "WHISPER")
    release.addon.syncCommand("off")
    table.remove(release.queue, 1)[2]()
    assert(not release.packet)
    now = now + 16
    answer(targeted)
    assert(#replies == 1) -- timed out, even before the timer callback runs
    ask(question)
    assert(#release.queue == 0)
    dev.addon.syncCommand("off")
    assert(request())
end
print("On-demand guild diagnostics passed")
