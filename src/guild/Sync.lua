local _, addon = ...
local prefix = "RollGod2"
local active, registered
local epicBackfillVersion = 5

local function guildKey()
    local key = addon.identity()
    if key ~= "unknown" and key ~= "solo" then return key end
end

local function canonical(name)
    if type(name) ~= "string" then return end
    local base, realm = name:match("^(.+)%-(.+)$")
    if realm and realm == GetNormalizedRealmName() then return base end
    return name
end

local function guildObserver(state, includeSelf)
    return function(name)
        if type(name) ~= "string" then return end
        name = canonical(name:match("|Hplayer:([^:|]+)") or name)
        if (includeSelf or name ~= state.player) and state.roster[name] then return name end
    end
end

local function epicEnabled(state)
    return state and registered and active == state and state.key == guildKey()
        and RollGodDB.sharing ~= false and RollGodDB.shareEpicLoot ~= false
end

local function epicSend(text)
    return C_ChatInfo.SendAddonMessage(prefix, text, "GUILD") == Enum.SendAddonMessageResult.Success
end

local function queueEpic(state, id)
    if not state.epicQueue[id] then state.epicQueue[id] = {base = true, sent = {}} end
end

-- Pace the base and optional name chunks separately. Overhearing either part
-- suppresses that part without discarding names an older client cannot relay.
local function pumpEpic(state, delay)
    if state.epicPending or not next(state.epicQueue) then return end
    state.epicPending = true
    C_Timer.After(delay, function()
        state.epicPending = false
        if not epicEnabled(state) then state.epicQueue = {}; return end
        local now = math.floor(GetServerTime())
        local text, names, sending
        for _, r in ipairs(addon.epicRows(RollGodDB, state.key, now)) do
            local entry = state.epicQueue[r.id]
            if entry and (r.serial == 0 or state.roster[r.author]) then
                if entry.base then text = addon.encodeEpicLoot(r)
                else text, names = addon.epicNamePacket(r, state.roster, entry.sent) end
                if text then sending = entry; break end
                state.epicQueue[r.id] = nil
            end
        end
        if not sending then state.epicQueue = {}; return end
        local retried = sending.retry
        local sent = epicSend(text)
        if sent and addon.syncActivity then addon.syncActivity("send") end
        if sent or retried then
            if names then for name in pairs(names) do sending.sent[name] = true end
            else sending.base = false end
            sending.retry = nil
        else
            sending.retry = true
        end
        pumpEpic(state, retried and 4 or 2)
    end)
end

local function requestEpic(state)
    if not epicEnabled(state) then return end
    C_Timer.After(6 + math.random() * 4, function()
        if epicEnabled(state) then epicSend("J?") end
    end)
end

local function saveAward(state, award, now, historical)
    local run = addon.currentRun(RollGodDB)
    if historical then
        run = nil
        -- Gargul history can span characters. Only import inside one recorded
        -- visit on this character; never attribute the gap after leaving.
        for _, visit in ipairs(RollGodDB.runs or {}) do
            if award.at >= visit.started and award.at <= (visit.ended or visit.outside or visit.seen) then
                if run then return end
                run = visit
            end
        end
    elseif not run or run.outside or award.at < run.started then return end
    if not run or run.key ~= state.key then return end
    return addon.recordObservedAward(RollGodDB, state.key, state.player, run, award, guildObserver(state, true), now)
end

function addon.shareObservedAward(award)
    if not epicEnabled(active) then return end
    local now = math.floor(GetServerTime())
    award.at = award.at or now
    local report = saveAward(active, award, now)
    if report then
        queueEpic(active, report.id)
        pumpEpic(active, 2 + math.random() * 3)
        addon.invalidateWindow()
    end
end

local function queueEpicHistory(state)
    local now = math.floor(GetServerTime())
    local reports = addon.backfillEpicLoot(RollGodDB, state.key, state.player, now, guildObserver(state))
    if addon.gargulHistory then
        addon.gargulHistory(now, function(award)
            local report = saveAward(state, award, now, true)
            if report then reports[#reports+1] = report end
        end)
    end
    RollGodDB.epicBackfilled = RollGodDB.epicBackfilled or {}
    RollGodDB.epicBackfilled[state.key] = epicBackfillVersion
    for _, r in ipairs(reports) do queueEpic(state, r.id) end
    pumpEpic(state, 2)
    return #reports
end

local function backfillOnce(state)
    if not epicEnabled(state) or state.epicBackfillPending
        or (RollGodDB.epicBackfilled and RollGodDB.epicBackfilled[state.key] == epicBackfillVersion) then return end
    state.epicBackfillPending = true
    C_Timer.After(5 + math.random() * 3, function()
        state.epicBackfillPending = false
        if epicEnabled(state) and not (RollGodDB.epicBackfilled
            and RollGodDB.epicBackfilled[state.key] == epicBackfillVersion) then
            if queueEpicHistory(state) > 0 then addon.invalidateWindow() end
        end
    end)
end

function addon.epicSharing(enabled)
    RollGodDB.shareEpicLoot = enabled
    if enabled then
        requestEpic(active)
        backfillOnce(active)
    elseif active then active.epicQueue = {} end
end

local function queueEpicReport(state, report)
    if not report then return end
    queueEpic(state, report.id)
    pumpEpic(state, 2)
end

function addon.shareCelebration(key, kind, id, quality, count, value, rollOff)
    if not registered or not active or key ~= active.key or key ~= guildKey()
        or RollGodDB.sharing == false then return end
    local packet = addon.celebrationPacket(kind, id, quality, count, math.floor(GetServerTime()), value, rollOff)
    if packet then C_ChatInfo.SendAddonMessage(prefix, packet, "GUILD") end
end

function addon.shareEpicResult(key, roll, row)
    if not epicEnabled(active) or key ~= active.key then return end
    queueEpicReport(active, addon.recordEpicLoot(RollGodDB, key, active.player, roll,
        addon.currentRun(RollGodDB), row, guildObserver(active)))
end

function addon.shareEpicRollOff(key, row, recap, at)
    local observer = active and active.key == key and guildObserver(active)
    if not addon.noteEpicRollOff(RollGodDB, key, row, recap, at, observer) then return end
    if not epicEnabled(active) or key ~= active.key then return end
    queueEpicReport(active, addon.recordEpicRollOff(RollGodDB, key, active.player, row, at))
end

function addon.shareEpicHistory()
    if RollGodDB.sharing == false or RollGodDB.shareEpicLoot == false then
        return "Enable Epic Loot sharing first."
    end
    if not epicEnabled(active) then return "Guild sync isn't ready yet." end
    local count = queueEpicHistory(active)
    if count == 0 then return "No unshared epic results from recorded visits this week or last week." end
    return ("Queued %d recent epic loot %s for guild sharing."):format(count, count == 1 and "result" or "results")
end

-- A queued send belongs to one guild session. Build the packet at send time
-- so a burst of rolls, login requests or both costs only one snapshot.
local function schedule(state, delay)
    if state.pending or RollGodDB.sharing == false then return end
    state.pending = true
    delay = math.max(delay, state.nextSend - GetTime())
    C_Timer.After(delay, function()
        state.pending = false
        if active ~= state or guildKey() ~= state.key or RollGodDB.sharing == false then return end
        local now = math.floor(GetServerTime())
        local text, revision = addon.encode(RollGodDB, state.key, now, state.hello)
        state.nextSend = GetTime() + 10
        local result = C_ChatInfo.SendAddonMessage(prefix, text, "GUILD")
        if result == Enum.SendAddonMessageResult.Success then
            if addon.syncActivity then addon.syncActivity("send") end
            local packet = addon.runPacket(state.key, now, state.hello)
            state.hello = false
            if packet then
                result = C_ChatInfo.SendAddonMessage(prefix, packet, "GUILD")
                if result == Enum.SendAddonMessageResult.Success then
                    addon.currentRun(RollGodDB).request = nil
                end
            end
        end
        if result == Enum.SendAddonMessageResult.Success then
            local quality, wins = addon.encodeQuality(RollGodDB, state.key, now, revision)
            if quality then result = C_ChatInfo.SendAddonMessage(prefix, quality, "GUILD") end
            if wins and result == Enum.SendAddonMessageResult.Success then
                result = C_ChatInfo.SendAddonMessage(prefix, wins, "GUILD")
            end
        end
        if result == Enum.SendAddonMessageResult.Success then
            local epicLosses = addon.encodeEpicLosses(RollGodDB, state.key, now, revision)
            if epicLosses then result = C_ChatInfo.SendAddonMessage(prefix, epicLosses, "GUILD") end
        end
        if result == Enum.SendAddonMessageResult.Success then
            local crown, _, rollOffs = addon.encodeCrown(RollGodDB, state.key, now, revision)
            result = C_ChatInfo.SendAddonMessage(prefix, crown, "GUILD")
            if rollOffs and result == Enum.SendAddonMessageResult.Success then
                result = C_ChatInfo.SendAddonMessage(prefix, rollOffs, "GUILD")
            end
        end
        if result == Enum.SendAddonMessageResult.Success then
            local stories = addon.encodeStories(RollGodDB.records[state.key], now, revision)
            result = C_ChatInfo.SendAddonMessage(prefix, stories, "GUILD")
        end
        if result == Enum.SendAddonMessageResult.Success then
            local packet, components = addon.encodeWeeklyScore(RollGodDB.records[state.key], now, revision)
            result = C_ChatInfo.SendAddonMessage(prefix, packet, "GUILD")
            if result == Enum.SendAddonMessageResult.Success then
                local claim = addon.weeklyCelebrationClaim(state, now, revision, components)
                if claim then C_ChatInfo.SendAddonMessage(prefix, claim, "GUILD") end
            end
        end
        if result == Enum.SendAddonMessageResult.Success then
            state.failed = false
        elseif not state.failed then
            state.failed = true
            schedule(state, 10)
        end
    end)
end

function addon.refreshGuild()
    local key = guildKey()
    if not key then active = nil; return end
    local player = canonical(GetUnitName("player", true))
    local roster, classes, complete = {}, {}, true
    for i = 1, GetNumGuildMembers() do
        local fullName, _, _, _, _, _, _, _, _, _, classFile = GetGuildRosterInfo(i)
        local name = canonical(fullName)
        if name then
            roster[name], classes[name] = true, classFile
        else
            complete = false
        end
    end
    if not roster[player] then active = nil; return end
    if complete then addon.prunePeers(RollGodDB, key, roster, math.floor(GetServerTime())) end
    if active and active.key == key then
        active.roster, active.classes = roster, classes
        if complete then
            for name in pairs(active.celebrations) do
                if not roster[name] then active.celebrations[name] = nil end
            end
        end
        return
    end
    active = { key = key, player = player, roster = roster, classes = classes, hello = true, nextSend = 0,
        epicQueue = {}, epicAnswered = {}, celebrations = {} }
    local now = math.floor(GetServerTime())
    addon.saveAccountStandings(now)
    addon.seedWeeklyCelebrations(active, now)
    if registered then schedule(active, 1 + math.random() * 3) end
    requestEpic(active)
    backfillOnce(active)
end

-- Seed when the roster is ready, then refresh on logout for any last rolls.
-- Live guild/player queries may no longer work during client teardown.
function addon.saveAccountStandings(now)
    local key = active and active.key or guildKey()
    local player = active and active.player or canonical(GetUnitName("player", true))
    if not key or not player then return end
    local text, revision = addon.encode(RollGodDB, key, now)
    local snapshot = addon.decode(text, now)
    if not snapshot then return end
    local peer = addon.packSnapshot(snapshot)
    local quality, wins = addon.encodeQuality(RollGodDB, key, now, revision)
    if quality then addon.acceptQuality(peer, quality, now) end
    if wins then addon.acceptQualityWins(peer, wins, now) end
    local losses = addon.encodeEpicLosses(RollGodDB, key, now, revision)
    if losses then addon.acceptEpicLosses(peer, losses, now) end
    local crown, _, rollOffs = addon.encodeCrown(RollGodDB, key, now, revision)
    addon.acceptCrown(peer, crown, now)
    if rollOffs then addon.acceptCrownRollOffs(peer, rollOffs, now) end
    addon.acceptStories(peer, addon.encodeStories(RollGodDB.records[key], now, revision), now)
    addon.acceptWeeklyScore(peer, addon.encodeWeeklyScore(RollGodDB.records[key], now, revision), now)

    RollGodAccountDB[key] = RollGodAccountDB[key] or {}
    RollGodAccountDB[key][player] = peer
end

function addon.startSync()
    RollGodAccountDB = RollGodAccountDB or {}
    RollGodDB.peers = RollGodDB.peers or {}
    if not C_ChatInfo.IsAddonMessagePrefixRegistered(prefix) then
        C_ChatInfo.RegisterAddonMessagePrefix(prefix)
    end
    registered = C_ChatInfo.IsAddonMessagePrefixRegistered(prefix)
    addon.refreshGuild()
    if IsInGuild() then C_GuildInfo.GuildRoster() end
end

function addon.changed(key)
    if registered and active and key == active.key then schedule(active, 3) end
end

-- Only explicitly public, single-packet diagnostics belong here. Any guild
-- member can send a request, regardless of which build they run.
local automatic = {
    version = function() return addon.versionLabel() end,
}

function addon.sharingSession()
    if registered and active and RollGodDB.sharing ~= false and active.key == guildKey() then
        return active
    end
end

function addon.sendDiagnostic(text, target)
    local channel = target and "WHISPER" or "GUILD"
    return C_ChatInfo.SendAddonMessage(prefix, text, channel, target) == Enum.SendAddonMessageResult.Success
end

local function diagnostic(state, name, text, channel)
    local id, kind = text:match("^D1:Q:(%d+):(%l+)$")
    if not id then
        if channel == "WHISPER" and addon.diagnosticReply then
            local request, key, value = text:match("^D1:R:(%d+):(%l+):([^|%c]+)$")
            if request then addon.diagnosticReply(state, name, request, key, value) end
        end
        return
    end
    local handler = automatic[kind]
    if not handler or #id > 12 then return end
    local now = GetTime()
    if now < (state.nextDiagnosticReply or 0) then return end
    state.nextDiagnosticReply = now + 15
    local epoch = state.diagnosticEpoch
    C_Timer.After(.2 + math.random() * 2, function()
        if addon.sharingSession() ~= state or not state.roster[name] or epoch ~= state.diagnosticEpoch then return end
        local reply = "D1:R:" .. id .. ":" .. kind .. ":" .. handler()
        if #reply <= 220 then addon.sendDiagnostic(reply, name) end
    end)
end

function addon.receive(channelPrefix, text, channel, sender)
    if issecretvalue(channelPrefix) or issecretvalue(text) or issecretvalue(channel) or issecretvalue(sender) then return end
    if channelPrefix ~= prefix or (channel ~= "GUILD" and channel ~= "WHISPER") then return end
    if not addon.sharingSession() then return end
    local name = canonical(sender)
    if not active.roster[name] or name == active.player then return end
    if channel == "WHISPER" and type(text) == "string" and text:sub(1, 3) == "D2:" then
        if #text <= 220 then addon.receiveSnapshot(active, name, text) end
        return
    end
    if type(text) == "string" and text:sub(1, 3) == "D1:" then
        if #text <= 220 then diagnostic(active, name, text, channel) end
        return
    end
    if channel ~= "GUILD" then return end
    local now = math.floor(GetServerTime())
    if type(text) == "string" and text:match("^V3:") then
        return addon.receiveWeeklyCelebration(active, name, text, now)
    end
    if type(text) == "string" and text:match("^V1:") then
        addon.receiveCelebration(active.celebrations, name, text, now)
        return
    end
    if type(text) == "string" and (text == "J?" or text:match("^J[1234N]:")) then
        if not epicEnabled(active) then return end
        if text == "J?" then
            local answered = active.epicAnswered[name]
            if answered and now - answered < 45 then return end
            active.epicAnswered[name] = now
            for _, r in ipairs(addon.epicRows(RollGodDB, active.key, now)) do
                if addon.epicInvolvesGuild(r) and (r.serial == 0 or (r.author ~= name and active.roster[r.author])) then
                    queueEpic(active, r.id)
                end
            end
            pumpEpic(active, 2 + math.random() * 5)
            return
        end
        if text:sub(1, 3) == "JN:" then
            local changed, id, heard = addon.receiveEpicNames(RollGodDB, active, text, now)
            local entry = id and active.epicQueue[id]
            if entry then for player in pairs(heard) do entry.sent[player] = true end end
            return changed
        end
        local report, id = addon.receiveEpicLoot(RollGodDB, active, name, text, now)
        local entry = id and active.epicQueue[id]
        if entry then entry.base, entry.retry = false, nil end
        return report ~= nil
    end
    if type(text) == "string" and text:match("^[QR]:") then
        local request, changed = addon.receiveRun(active.key, name, text, now)
        if request then schedule(active, 1 + math.random() * 4) end
        return changed
    end
    if type(text) == "string" and text:match("^P[12345]:") then
        local peers = RollGodDB.peers[active.key]
        if addon.acceptWeeklyScore(peers and peers[name], text, now) then
            addon.observeWeeklyScore(active, name, peers[name], now)
            return true
        end
        return
    end
    if type(text) == "string" and text:match("^T[1234]:") then
        local peers = RollGodDB.peers[active.key]
        return addon.acceptStories(peers and peers[name], text, now)
    end
    if type(text) == "string" and (text:match("^[AEW]:") or text:match("^C[23]:")) then
        local peers = RollGodDB.peers[active.key]
        local peer = peers and peers[name]
        if text:sub(1, 3) == "C2:" then return addon.acceptCrown(peer, text, now) end
        if text:sub(1, 3) == "C3:" then return addon.acceptCrownRollOffs(peer, text, now) end
        if text:sub(1, 1) == "E" then return addon.acceptEpicLosses(peer, text, now) end
        if text:sub(1, 1) == "W" then return addon.acceptQualityWins(peer, text, now) end
        return addon.acceptQuality(peer, text, now)
    end
    local snapshot, hello = addon.decode(text, now)
    if not snapshot then return end
    local peers = RollGodDB.peers[active.key] or {}
    RollGodDB.peers[active.key] = peers
    local old = peers[name]
    local changed = not old or snapshot.revision > old.revision
        or (snapshot.revision == old.revision and (snapshot.day > old.day
            or not addon.currentLockout(old, addon.historySince("week", now))))
    if changed then peers[name] = addon.packSnapshot(snapshot) end
    if hello then schedule(active, 1 + math.random() * 4) end
    return changed
end

function addon.guildClass(key, name)
    if active and active.key == key then return active.classes[canonical(name)] end
end

function addon.guildRows(scope, now)
    if active and active.key == guildKey() then
        return addon.standings(RollGodDB, active.key, active.player, active.roster, scope, now,
            RollGodAccountDB[active.key])
    end
    return {}
end

function addon.snapshotChampions(now)
    if not active then return end
    -- At logout the live player/guild APIs may already be unavailable.
    local rows = addon.standings(RollGodDB, active.key, active.player, active.roster, "week", now,
        RollGodAccountDB[active.key])
    addon.noteChampions(RollGodDB, active.key, now, rows)
end

function addon.syncCommand(arg)
    if arg == "off" then
        RollGodDB.sharing = false
        if active then active.diagnosticEpoch = (active.diagnosticEpoch or 0) + 1 end
    elseif arg == "on" then
        local wasOff = RollGodDB.sharing == false
        RollGodDB.sharing = true
        addon.refreshGuild()
        if active and registered then
            if wasOff then addon.seedWeeklyCelebrations(active, math.floor(GetServerTime())) end
            active.hello = true
            schedule(active, 1)
        end
        requestEpic(active)
        backfillOnce(active)
    elseif arg:match("^forget .+") then
        local peers = RollGodDB.peers[guildKey()] or {}
        for name in pairs(peers) do
            if name:lower() == arg:sub(8) then
                peers[name] = nil
                return "Forgot cached stats for " .. name .. "."
            end
        end
        return "No matching cached player."
    elseif arg ~= "" then
        return "Usage: /rollgod sync [on, off, forget Full Name]"
    end
    if RollGodDB.sharing == false then return "Guild sync off. Previously shared stats may remain cached." end
    if not registered then return "Guild sync unavailable: prefix registration failed." end
    if not active then return "Guild sync waiting for a guild roster." end
    if active.failed then return "Last guild send failed." end
    local peers, latest = 0, nil
    for name, peer in pairs(RollGodDB.peers[active.key] or {}) do
        if active.roster[name] then
            peers = peers + 1
            if not latest or peer.received > latest then latest = peer.received end
        end
    end
    local status = active.hello and "Guild sync starting." or "Guild sync on."
    status = status .. " Cached guildmates: " .. peers .. "."
    if latest then
        local age = math.max(0, math.floor(GetServerTime()) - latest)
        status = status .. " Last new snapshot: " .. age .. "s ago."
    end
    return status
end

function addon.top(scope, title)
    if not active or active.key ~= guildKey() then print("Roll God: waiting for a guild roster."); return end
    local rows = addon.guildRows(scope, math.floor(GetServerTime()))
    print("|cffffd100Roll God|r — " .. title .. " (last known standings)")
    if not rows[1].qualified then print(scope == "week" and "Crown vacant — earn positive points with a contested win." or "Crown vacant — no confirmed contested Need or roll-off wins on Rare or better loot.") end
    for _, row in ipairs(rows) do
        local crown = row.rank == 1 and "|cffffd100Roll God|r " or ""
        print(crown .. row.name .. ": " .. addon.crownStatus(row))
    end
end
