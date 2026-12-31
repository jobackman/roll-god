-- Three isolated characters, one guild channel, and controlled time. Relay
-- only overlap: A and C never have to be online together.
local epoch = 21004 * 86400
local now, pending, online, packets = epoch, {}, {}, {}
local roster = {"Ana", "Bryn", "Cleo"}
local guild = "Realm:Guild"
local function client(name, db)
    local c, addon = {name = name, db = db or {}}, {}
    online[name] = c
    local env = setmetatable({
        RollGodDB = c.db,
        issecretvalue = function() return false end,
        GetServerTime = function() return now end,
        GetTime = function() return now end,
        GetUnitName = function(unit) if unit == "player" then return name end end,
        GetNormalizedRealmName = function() return "Realm" end,
        GetNumGuildMembers = function() return #roster end,
        GetGuildRosterInfo = function(i) return roster[i] end,
        IsInGuild = function() return true end,
        IsInGroup = function() return false end,
        C_GuildInfo = {GuildRoster = function() end},
        C_Timer = {After = function(delay, fn)
            pending[#pending + 1] = {now + delay, fn, c}
        end},
        Enum = {SendAddonMessageResult = {Success = 0}},
        C_ChatInfo = {
            IsAddonMessagePrefixRegistered = function() return true end,
            SendAddonMessage = function(prefix, text, channel)
                assert(prefix == "RollGod2" and channel == "GUILD" and #text <= 220)
                packets[#packets + 1] = {name, text}
                for peer, target in pairs(online) do
                    if peer ~= name then target:receive(text, name) end
                end
                return 0
            end,
        },
    }, {__index = _G})
    addon.identity = function() return c.guild or guild end
    addon.invalidateWindow = function() end
    for _, file in ipairs({
        "src/data/Storage",
        "src/data/Stats",
        "src/guild/WeeklyScore",
        "src/visits/Runs",
        "src/visits/RunSync",
        "src/rolls/RollOff",
        "src/rolls/Contests",
        "src/guild/AwardRules",
        "src/guild/StoryAwards",
        "src/guild/Competition",
        "src/guild/EpicLoot",
        "src/celebrations/GuildCelebrations",
        "src/guild/Sync",
    }) do
        setfenv(assert(loadfile(file .. ".lua")), env)("RollGod", addon)
    end
    c.addon, c.env = addon, env
    function c:receive(text, sender) return addon.receive("RollGod2", text, "GUILD", sender) end
    function c:rows() return addon.epicRows(self.db, self.guild or guild, math.floor(now)) end
    addon.open(c.db, math.floor(now))
    addon.pruneEpicLoot(c.db, math.floor(now))
    addon.startSync()
    return c
end

local function wait(seconds)
    local untilTime = now + seconds
    while #pending > 0 do
        table.sort(pending, function(a, b) return a[1] < b[1] end)
        if pending[1][1] > untilTime then break end
        local timer = table.remove(pending, 1)
        now = timer[1]
        if online[timer[3].name] == timer[3] then timer[2]() end
    end
    now = untilTime
end

local a, b = client("Ana"), client("Bryn")
a.addon.visit(a.db, guild, now, {signature = "R409.9", name = "Molten Core", kind = "raid"})
wait(12) -- This character's one-time scan runs before later opt-out toggles.
local function award(c, handle, outcome, opts)
    opts = opts or {}
    local roll = {at = opts.at or math.floor(now), item = opts.item or "|cnIQ4:|Hitem:18832|h[Private Item Link]|h|r",
        kind = opts.kind or "Need", outcome = outcome, value = 75, winning = outcome == "loss" and 95 or 75,
        handle = handle, competitors = outcome == "loss" and 4 or 1,
        players = {{"Self", 0, 75, outcome == "loss" and 1 or 3}}}
    if outcome == "loss" then
        local players = roll.players
        players[2] = {"Private Opponent", 0, 95, 2}
        players[3] = {"Private Opponent 2", 0, 60, 0}
        players[4] = {"Private Opponent 3", 0, 60, 0}
        players[5] = {"Other Need tier", 1, 100, 0}
        players[6] = {"Suppressed", 0, 0, 0}
        players[7] = {"Greed", 3, 99, 0}
    end
    local key = opts.key or guild
    local recorded, row = c.addon.record(c.db, key, roll)
    if recorded and not opts.localOnly then
        if opts.legacy then row = nil end
        c.addon.shareEpicResult(key, roll, row)
    end
    return row
end
a.addon.epicSharing(false)
award(a, 100, "win")
assert(#a:rows() == 0) -- Opt-out prevents publishing; re-enabling does not backfill.
a.addon.epicSharing(true)
wait(20)
award(a, 101, nil)
award(a, 101, "loss") -- The confirmed update attaches to an existing roll.
award(a, 101, "loss") -- Duplicate notification.
award(a, 102, "solo") -- Another physical copy of the exact same epic.
award(a, 103, "win", {kind = "Greed"})
award(a, 104, "win", {item = "|cnIQ3:|Hitem:20020|h[Blue item]|h|r"})
award(a, 105, nil)
wait(15)
assert(#a:rows() == 2 and #b:rows() == 2)
local copy, first = unpack(b:rows())
assert(copy.item == first.item and copy.at == first.at and copy.id ~= first.id)
assert(copy.won and not first.won and first.winning == 95 and first.value == 75)
assert(first.place == "Molten Core" and first.signature == "R409.9")
assert(first.opponents == 3 and table.concat(b.addon.epicDice(first), ",") == "95,60,60")
assert(copy.opponents == 0 and #b.addon.epicDice(copy) == 0)
local large = a.addon.encodeEpicLoot({author = ("A"):rep(64), at = math.floor(now), serial = 9999999999,
    item = 2147483647, signature = "R12345678.12345678", won = true, value = 100, winning = 100,
    place = ("P"):rep(80), opponents = 39, dice = ("00"):rep(39)})
assert(#large <= 220 and large:match(":39:%d+:"), "long metadata must keep the count and fit the packet")
local original = a.addon.encodeEpicLoot(first)
assert(not original:find("Private", 1, true) and not original:find("|", 1, true))

online.Ana = nil
-- Reload Bryn from character data: no live transport state is carried over.
b = client("Bryn", b.db)
local c = client("Cleo") -- Default-on catch-up after the original reporter has logged off.
wait(25)
assert(#c:rows() == 2 and c:rows()[2].id == first.id and c:rows()[2].at == first.at)
assert(c:rows()[2].opponents == 3 and c:rows()[2].dice == "956060")
assert(not c:receive(original:gsub(":1:18832:", ":90:18832:"):gsub(":3:956060:", ":2:956060:"), "Bryn"))
assert(not c:receive(original:gsub(":1:18832:", ":90:18832:"):gsub(":3:956060:", ":3:95606:"), "Bryn"))
local relayed
for _, p in ipairs(packets) do
    if p[1] == "Bryn" and p[2] == original then relayed = true end
end
assert(relayed)
-- A direct copy can supersede relay attribution, but neither repeats the row.
c:receive(original, "Ana")
assert(not c:receive(original, "Bryn") and #c:rows() == 2)
assert(not c:receive(original:gsub("Ana", "Stranger", 1), "Bryn"))
assert(not c:receive(original:gsub("Molten Core", "|Hitem:1|h", 1), "Bryn"))
assert(not c:receive(original:gsub("Ana", "Cleo", 1), "Bryn"))
assert(not c:receive(original, "Stranger"))

-- Opting out stops receipt and relay while keeping the cached view.
b.addon.epicSharing(false)
local mark = #packets
b:receive("J?", "Cleo")
wait(12)
assert(#packets == mark and #b:rows() == 2)
c.guild = "Realm:OtherGuild"
c.addon.refreshGuild()
assert(#c:rows() == 0)
c.guild = nil
c.addon.refreshGuild()
local reset = b.addon.historySince("week", first.at)
wait(reset + 14 * 86400 - 1 - now)
assert(#b:rows() == 2)
wait(1)
assert(#b:rows() == 0 and #c:rows() == 0 and not c:receive(original, "Bryn"))
wait(300)
local recent = original:gsub(tostring(first.at), tostring(math.floor(now)), 1)
assert(c:receive(recent, "Ana"))
local winnerReport = recent:gsub("^J2:Ana:", "J2:Bryn:"):gsub(":L:75:95:3:956060:", ":W:95:95:3:756060:")
assert(c:receive(winnerReport, "Bryn"))
assert(#c:rows() == 2) -- The raw reports remain independent.
local matched = c.addon.epicContests(c.db, guild, math.floor(now))
assert(#matched == 1 and #matched[1].reports == 2) -- Only the view matches them.

local time = math.floor(now)
local function grouped(profiles)
    local cache = {}
    for i, p in ipairs(profiles) do
        local r = {author = p[1], at = time - p[2], won = p[3], value = p[3] and 94 or 89,
            dice = p[4] or (p[3] and "898273" or "948273"), opponents = p[5] or 3,
            signature = p[6] or "R409.9", item = p[7] or 18832, winning = p[8] or 94, serial = i, rollOff = p[9]}
        r.id = r.author .. ":" .. r.at .. ":" .. r.serial
        cache[r.id] = r
    end
    return c.addon.epicContests({epicLoot = {[guild] = cache}}, guild, time)
end
-- Each lockout keeps its own newest 250 reports, even when both overflow.
do
    local reset = c.addon.historySince("week", math.floor(now))
    local cache = {}
    for _, at in ipairs({reset, reset - 1}) do
        for serial = 1, 251 do
            local id = "Ana:" .. at .. ":" .. serial
            cache[id] = {id = id, author = "Ana", at = at, serial = serial}
        end
    end
    local rows = c.addon.epicRows({epicLoot = {[guild] = cache}}, guild, math.floor(now))
    assert(#rows == 500 and rows[250].at == reset and rows[251].at == reset - 1)
    assert(rows[250].serial == 2 and rows[500].serial == 2)
end

local win = {"Ana", 0, true}
local group, aliases = grouped({win, {"Bryn", 9, false, "738294"}})
assert(#group == 1 and #group[1].reports == 2)
assert(aliases[group[1].reports[2].id] == group[1]) -- A selected older report survives a match.
assert(#grouped({win, {"Bryn", 11, false}}) == 2) -- Same rolls but too far apart.
assert(#grouped({win, {"Bryn", 1, false, "9473"}}) == 2) -- Incomplete.
assert(#grouped({win, {"Bryn", 1, false, "948274"}}) == 2) -- Different roll.
assert(#grouped({win, {"Bryn", 1, false, nil, nil, "R469.9"}}) == 2) -- Different map.
assert(#grouped({win, {"Bryn", 1, false, nil, nil, nil, 18821}}) == 2) -- Different item.
assert(#grouped({win, {"Bryn", 1, false, nil, nil, nil, nil, 82}}) == 2) -- Different winning roll.
assert(#grouped({win, {"Bryn", 1, false, nil, nil, nil, nil, nil, true}}) == 2) -- Need and roll-off.
assert(#grouped({win, {"Bryn", 1, true}}) == 2) -- Two winners.
assert(#grouped({win, {"Bryn", 2, false}, {"Cleo", 1, false}}) == 3) -- Only one 89 in the pool.
assert(#grouped({win, {"Ana", 2, true}, {"Bryn", 1, false}}) == 3) -- Repeated author.
assert(#grouped({win, {"Bryn", 8, false}, {"Cleo", 16, false}}) == 3) -- Ambiguous time chain.
print("Epic Need capture, offline relay, privacy, expiry and conservative contest matching passed")

local backfiller = client("Ana")
local zone = {signature = "R409.9", name = "Molten Core", kind = "raid"}
local expired, yesterday = math.floor(now) - 8 * 86400, math.floor(now) - 86400
backfiller.addon.visit(backfiller.db, guild, expired, zone)
local old = award(backfiller, 399, "win", {at = expired + 10, localOnly = true})
backfiller.addon.visit(backfiller.db, guild, expired + 20, nil, "end")
backfiller.addon.visit(backfiller.db, guild, yesterday, zone)
local unshared = award(backfiller, 400, "loss", {at = yesterday + 10, localOnly = true})
award(backfiller, 401, "win", {at = yesterday + 20, legacy = true})
local marked = award(backfiller, 402, "solo", {at = yesterday + 30})
local noResult = award(backfiller, 403, nil, {at = yesterday + 40, localOnly = true})
local blue = award(backfiller, 404, "win", {at = yesterday + 50, localOnly = true,
    item = "|cnIQ3:|Hitem:13368|h[Blue item]|h|r"})
backfiller.addon.visit(backfiller.db, guild, yesterday + 60, nil, "end")
local noVisit = award(backfiller, 405, "win", {at = yesterday + 70, localOnly = true})
backfiller.addon.visit(backfiller.db, "Realm:OtherGuild", yesterday + 80, zone)
local otherGuild = award(backfiller, 406, "win", {at = yesterday + 90, localOnly = true, key = "Realm:OtherGuild"})
assert(#backfiller:rows() == 2 and marked.epicShared and not unshared.epicShared)
backfiller.addon.epicSharing(false)
assert(backfiller.addon.shareEpicHistory():find("Enable Epic Loot", 1, true))
assert(not unshared.epicShared)
backfiller.addon.epicSharing(true)
assert(backfiller.addon.shareEpicHistory():find("Queued 1 recent epic loot result", 1, true))
assert(unshared.epicShared and #backfiller:rows() == 3)
assert(not old.epicShared and not noResult.epicShared and not blue.epicShared
    and not noVisit.epicShared and not otherGuild.epicShared)
wait(20)
local found
for _, r in ipairs(c:rows()) do
    if r.author == "Ana" and r.at == yesterday + 10 then found = r; break end
end
assert(found and not found.won and found.dice == "956060")
backfiller = client("Ana", backfiller.db)
assert(backfiller.addon.shareEpicHistory():find("No unshared", 1, true))
local own = 0
for _, r in ipairs(backfiller:rows()) do if r.author == "Ana" then own = own + 1 end end
assert(own == 3)
-- Simulate the old cache expiring a report while its original ID is still retained.
local originalID = marked.epicShared
backfiller.db.epicLoot[guild][originalID] = nil
local restored = backfiller.addon.backfillEpicLoot(backfiller.db, guild, "Ana", math.floor(now))
assert(#restored == 1 and restored[1].id == originalID and backfiller.db.epicLoot[guild][originalID] == restored[1])
print("Explicit epic backfill preserves dates, skips existing reports, and respects guild and retention limits")

-- Simulate an existing character upgrading with only private roll history.
local upgrader = client("Ana")
upgrader.addon.visit(upgrader.db, guild, yesterday, zone)
local pendingOldRoll = award(upgrader, 500, "loss", {at = yesterday + 100, localOnly = true})
upgrader.addon.visit(upgrader.db, guild, yesterday + 110, nil, "end")
upgrader = client("Ana", upgrader.db)
upgrader.addon.epicSharing(false) -- Opting out before the timer fires must cancel the scan.
wait(15)
assert(not pendingOldRoll.epicShared and not upgrader.db.epicBackfilled)
upgrader.addon.epicSharing(true)
wait(15)
assert(pendingOldRoll.epicShared and upgrader.db.epicBackfilled[guild])
local upgradedSerial = upgrader.db.epicSerial
local retro
for _, r in ipairs(upgrader:rows()) do if r.author == "Ana" then retro = r end end
assert(retro and retro.at == yesterday + 100 and not retro.won)
upgrader = client("Ana", upgrader.db)
wait(15)
assert(upgrader.db.epicSerial == upgradedSerial)

local defaultUpgrade = client("Ana")
defaultUpgrade.addon.visit(defaultUpgrade.db, guild, yesterday, zone)
local priorWin = award(defaultUpgrade, 501, "win", {at = yesterday + 150, localOnly = true})
defaultUpgrade.addon.visit(defaultUpgrade.db, guild, yesterday + 160, nil, "end")
defaultUpgrade = client("Ana", defaultUpgrade.db)
wait(15)
assert(priorWin.epicShared and defaultUpgrade.db.epicBackfilled[guild])
print("Upgrade backfill runs automatically once and respects opt-out")

-- Join a verified adapter award to the original visit, even after leaving.
local roller, source = client("Ana"), nil
roller.addon.registerRollOffSource("Gargul", function(sink) source = sink; return true end)
roller.addon.initRollOffs()
local link = "|cffa335ee|Hitem:28830|h[Dragonspine Trophy]|h|r"
local function rollOff(id, winner)
    roller.addon.visit(roller.db, guild, math.floor(now), zone, "start")
    source:start({id = id, item = link})
    source:accept({id = id, item = link, player = "Ana", value = 75, low = 1, high = 100, mine = true})
    source:accept({id = id, item = link, player = "Private Opponent", value = 30, low = 1, high = 100})
    source:accept({id = id, item = link, player = "Cleo", value = 45, low = 1, high = 100})
    source:accept({id = id, item = link, player = "Other Range", value = 8, low = 1, high = 10})
    local roll = {kind = "Manual", value = 75, at = math.floor(now)}
    local _, row = roller.addon.record(roller.db, guild, roll)
    roller.addon.associateManual(roll, roller.db.records[guild], function(recap)
        roller.addon.shareEpicRollOff(guild, row, recap, math.floor(now))
    end)
    assert(row.rollOff and not row.rollOff.crown and not row.epicShared)
    roller.addon.visit(roller.db, guild, math.floor(now), nil, "end")
    source:award({id = id, item = link, winner = winner})
    source:award({id = id, item = link, winner = winner}) -- Replays don't publish a second result.
    return row
end
local live = rollOff(1, "Private Opponent")
assert(live.epicShared)
wait(15)
local result
for _, r in ipairs(c:rows()) do if r.rollOff then result = r; break end end
assert(result and not result.won and result.value == 75 and result.winning == 30 and result.opponents == 2)
local packet = c.addon.encodeEpicLoot(result)
assert(result.dice == "4530" and packet:match("^J3:") and not packet:find("Private", 1, true))
assert(result.observed.Cleo[1] == 45 and not result.observed["Private Opponent"])
roller.addon.epicSharing(false)
local private = rollOff(2, "Ana")
assert(private.rollOff.epic and not private.epicShared)
roller.addon.epicSharing(true)
assert(roller.addon.shareEpicHistory():find("Queued 1 recent epic loot result", 1, true))
assert(private.epicShared)
assert(roller.addon.shareEpicHistory():find("No unshared", 1, true))
print("Verified epic roll-offs survive late awards and backfill without repeats")

-- The observer is the only reporter. Offline guildmates are named, while
-- anyone outside the roster remains an anonymous die. Upgrade the cache in place.
local watcher = client("Ana")
online.Bryn = nil
roster[#roster + 1] = "Guildmate Without Addon"
c.addon.refreshGuild()
local rollAt = math.floor(now) - 60
local run = watcher.addon.visit(watcher.db, guild, rollAt, zone, "start")
local roll = {at = rollAt + 5, kind = "Need", value = 70, winning = 70, outcome = "win",
    item = "|cnIQ4:|Hitem:18832|h[Blade]|h|r", handle = 1001, competitors = 4,
    players = {{"Ana", 0, 70, 3}, {"Bryn-Realm", 0, 43, 0}, {"Guildmate Without Addon", 0, 2, 0},
        {"Outside Guild", 0, 17, 0}, {"Cleo", 3, 92, 0}}}
local _, row = watcher.addon.record(watcher.db, guild, roll)
local oldReport = watcher.addon.recordEpicLoot(watcher.db, guild, "Ana", roll, run, row)
row.epicShared = true -- Older saves linked the local history with a boolean.
watcher.db.epicBackfilled = {[guild] = true}
assert(oldReport and not oldReport.observed)
watcher = client("Ana", watcher.db)
wait(20)
assert(row.epicShared == oldReport.id and oldReport.observed.Bryn[1] == 43)
assert(oldReport.observed["Guildmate Without Addon"][1] == 2 and not oldReport.observed["Outside Guild"])
assert(not oldReport.observed.Cleo)
local cached
for _, r in ipairs(c:rows()) do if r.id == oldReport.id then cached = r; break end end
assert(cached and cached.observed.Bryn[1] == 43 and cached.dice == "431702")
local details = c.addon.epicParticipants({cached, {author = "Bryn", value = 43, won = false}})
assert(#details == 3 and not details[2].observedBy and details[3].observedBy == "Ana")
assert(not c:receive("JN:" .. oldReport.id .. ":L17:Outside Guild", "Ana"))

online.Ana = nil
local later = client("Bryn")
wait(25)
local relayedNames
for _, r in ipairs(later:rows()) do if r.id == oldReport.id then relayedNames = r.observed end end
assert(relayedNames and relayedNames["Guildmate Without Addon"][1] == 2)
for _, p in ipairs(packets) do
    if p[2]:match("^JN:") then assert(not p[2]:find("Outside Guild", 1, true)) end
end

local long, members, sent = {id = oldReport.id, author = "Ana", value = 70, won = true, winning = 70,
    opponents = 20, observed = {}, dice = ("42"):rep(20)}, {}, {}
for i = 1, 20 do
    local name = ("Guildmate-%s%d"):format(("Realm"):rep(6), i)
    long.observed[name], members[name] = {42, false}, true
end
local chunks, total = 0, 0
while true do
    local text, included = later.addon.epicNamePacket(long, members, sent)
    if not text then break end
    assert(#text <= 220)
    for name in pairs(included) do
        assert(not sent[name])
        sent[name], total = true, total + 1
    end
    chunks = chunks + 1
end
assert(chunks > 1 and total == 20)
print("Observed guildmates enrich old Need reports, relay without the observer, and stay packet-bounded")

online, pending, packets = {}, {}, {}
local witness, peer = client("Ana"), client("Bryn")
local start = math.floor(now) - 3600
local link = "|cffa335ee|Hitem:18832|h[Epic]|h|r"
local function entry(id, time, winner, item)
    return {checksum = ("%020d"):format(id), timestamp = time, awardedTo = winner, itemLink = item or link}
end
local handout = entry(1, start + 5, "Cleo")
handout.SR = true
local contested = entry(2, start + 25, "Cleo")
contested.Rolls = {{player = "Cleo", amount = 100, min = 1, max = 100},
    {player = "Bryn", amount = 72, min = 1, max = 100},
    {player = "Outside Guild", amount = 84, min = 1, max = 100}}
local gl = {DB = {AwardHistory = {handout, contested, entry(6, start + 40, "Outside Guild"), entry(3, start - 1, "Cleo"),
    entry(4, start + 30, "Bryn", "|cnIQ3:|Hitem:13368|h[Blue]|h|r"), entry(5, start + 61, "Bryn")}},
    playerNamesMatch = function(_, x, y) return x == y end}
for _, client in ipairs({witness, peer}) do
    client.addon.visit(client.db, guild, start, zone)
    client.addon.visit(client.db, guild, start + 60, nil, "end")
    client.env.Gargul = gl
    setfenv(assert(loadfile("src/integrations/Gargul.lua")), client.env)("RollGod", client.addon)
end
wait(30)
local outsider = client("Cleo")
wait(25)
for _, client in ipairs({witness, peer, outsider}) do
    local rows = client:rows()
    assert(#rows == 2 and not client.db.records[guild])
    assert(rows[1].dice == "8472" and rows[1].winning == 100)
    assert(rows[1].observed.Cleo[2] and rows[1].observed.Bryn[1] == 72)
    assert(rows[2].award == "S" and rows[2].at == handout.timestamp and rows[2].value == 0)
    local people = client.addon.epicParticipants({rows[2]})
    assert(#people == 1 and people[1].author == "Cleo" and people[1].value == 0 and people[1].won)
end
assert(witness.addon.shareEpicHistory():find("No unshared", 1, true))
for _, p in ipairs(packets) do assert(not p[2]:find("Outside Guild", 1, true)) end
local packet = peer.addon.encodeEpicLoot(peer:rows()[2])
assert(not outsider:receive(packet:gsub(handout.checksum, "bad"), "Ana"))
assert(not outsider:receive(packet:gsub(":S:", ":N:"), "Ana"))
assert(not outsider:receive(packet:gsub(":S:", ":W:"), "Ana"))
local function groups(client)
    return client.addon.epicContests(client.db, guild, math.floor(now))
end
local selfReport = ("J3:Bryn:%d:37:18832:R409.9:L:72:100:2:0084:Molten Core"):format(contested.timestamp)
assert(outsider:receive(selfReport, "Bryn") and #groups(outsider) == 2)
local participants = outsider.addon.epicParticipants(groups(outsider)[1].reports)
assert(#participants == 2 and participants[1].won and participants[2].author == "Bryn")
print("Gargul visit backfill, SR handouts, shared identity, private dice and cross-version grouping passed")

local winner = {playerName = "Cleo", isWinner = true, state = 0, isSelf = false, roll = 95}
local drop = {lootListKey = 301, winner = winner, itemHyperlink = link, rollInfos = {
    winner, {state = 5, isSelf = true}, {state = 0, playerName = "Outside Guild", isSelf = false, roll = 84}}}
for _, client in ipairs({witness, peer}) do
    client.addon.visit(client.db, guild, math.floor(now), zone)
    client.env.C_LootHistory = {GetSortedInfoForDrop = function() return drop end}
    local roll, result = client.addon.dropResult(1, 301)
    assert(not roll and result and result.winning == 95)
    result.winner = "Outside Guild"
    client.addon.shareObservedAward(result)
    assert(#client:rows() == 2)
    result.winner = "Cleo"
    client.addon.shareObservedAward(result)
    client.addon.shareObservedAward(result)
    assert(#client:rows() == 3 and not client.db.records[guild])
end
wait(20)
assert(#groups(outsider) == 3 and #groups(outsider)[1].reports == 2)
assert(outsider.addon.epicRecipient(groups(outsider)[1].reports) == "Cleo")
winner.state, drop.lootListKey = 3, 302
local _, greed = witness.addon.dropResult(1, 302)
assert(greed.greed and #greed.others == 0)
witness.addon.epicSharing(false)
witness.addon.shareObservedAward(greed)
assert(#groups(witness) == 3)
drop.winner = nil
assert(not select(2, witness.addon.dropResult(1, 302)))
print("Passive Blizzard capture, duplicate events, multiple witnesses, pass, Greed and opt-out passed")

-- Witness reports from older clients can arrive without any guild names.
local late = client("Ana")
assert(late:receive(packet, "Bryn") and #groups(late) == 0)
local base = late:rows()[1]
assert(late:receive(("JN:%s:W00:Cleo"):format(base.id), "Bryn"))
assert(#groups(late) == 1)

peer.addon.shareObservedAward({handle = 303, item = link, winner = "Outside Guild", winning = 95,
    others = {{player = "Ana", value = 84}}})
assert(#groups(peer) == 4)
assert(peer.addon.epicParticipants(groups(peer)[1].reports)[1].author == "Ana")

-- An updated witness can classify an old award without duplicating it.
online, pending, packets = {}, {}, {}
local source, viewer = client("Ana"), client("Bryn")
source.addon.visit(source.db, guild, start, zone)
source.addon.visit(source.db, guild, start + 60, nil, "end")
source.env.Gargul = gl
setfenv(assert(loadfile("src/integrations/Gargul.lua")), source.env)("RollGod", source.addon)
local mixed = entry(11, start + 10, "Outside Guild")
mixed.Rolls = {{player = "Outside Guild", amount = 90, min = 1, max = 100},
    {player = "Ana", amount = 37, min = 1, max = 100}}
gl.DB.AwardHistory = {mixed}
wait(30)
local unclassified = viewer:rows()[1]
assert(unclassified.award == "G")
local legacy = viewer.addon.encodeEpicLoot(unclassified)
mixed.Rolls[1].classification, mixed.Rolls[2].classification = "MS", "MS"
mixed.Rolls[3] = {player = "Cleo", amount = 98, min = 1, max = 99, classification = "OS"}
local os = entry(12, start + 20, "Outside Guild")
os.Rolls = {{player = "Outside Guild", amount = 81, min = 1, max = 99, classification = "OS"},
    {player = "Ana", amount = 55, min = 1, max = 99, classification = "OS"}}
local gift = entry(13, start + 30, "Bryn")
gift.OS = true
gl.DB.AwardHistory = {mixed, os, gift}
-- Simulate logging in with the previous release's completed scan and cache.
-- Only Ana has Gargul history; Bryn must upgrade the already shared copy.
source.db.epicBackfilled[guild] = 4
source = client("Ana", source.db)
source.env.Gargul = gl
setfenv(assert(loadfile("src/integrations/Gargul.lua")), source.env)("RollGod", source.addon)
wait(30)
assert(source.db.epicBackfilled[guild] ~= 4)
for _, who in ipairs({source, viewer}) do
    local rows = who:rows()
    assert(#rows == 3 and rows[1].award == "O" and rows[1].value == 0)
    assert(rows[2].award == "O" and rows[2].value == 81 and rows[2].dice == "55")
    assert(rows[2].observed.Ana[3] == "O")
    assert(rows[3].award == "M" and rows[3].id == unclassified.id and rows[3].dice == "37")
    local people = who.addon.epicParticipants({rows[3]})
    assert(#people == 2 and people[1].spec == "X" and people[2].spec == "M")
end
viewer:receive(legacy, "Ana")
assert(viewer:rows()[3].award == "M")
-- A guildmate who only rolled OS still makes an MS award relevant.
local fallback = entry(14, start + 40, "Outside Guild")
fallback.Rolls = {mixed.Rolls[1], mixed.Rolls[3]}
gl.DB.AwardHistory = {fallback}
source.addon.shareEpicHistory()
wait(12)
local only = groups(viewer)[1].reports
assert(only[1].award == "M" and only[1].opponents == 0)
assert(viewer.addon.epicParticipants(only)[1].spec == "X")
print("Gargul MS/OS backfill, mixed brackets, OS-only contests and relay upgrades passed")
