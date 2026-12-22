local _, addon = ...
local prefix = "RollGod2"
local active, registered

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
            result = C_ChatInfo.SendAddonMessage(prefix, addon.encodeCrown(RollGodDB, state.key, now, revision), "GUILD")
        end
        if result == Enum.SendAddonMessageResult.Success then
            local stories = addon.encodeStories(RollGodDB.records[state.key], now, revision)
            result = C_ChatInfo.SendAddonMessage(prefix, stories, "GUILD")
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
    local roster, complete = {}, true
    for i = 1, GetNumGuildMembers() do
        local name = canonical(GetGuildRosterInfo(i))
        if name then roster[name] = true else complete = false end
    end
    if not roster[player] then active = nil; return end
    if complete then addon.prunePeers(RollGodDB, key, roster, math.floor(GetServerTime())) end
    if active and active.key == key then
        active.roster = roster
        return
    end
    active = { key = key, player = player, roster = roster, hello = true, nextSend = 0 }
    if registered then schedule(active, 1 + math.random() * 3) end
end

function addon.startSync()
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

function addon.receive(channelPrefix, text, channel, sender)
    if issecretvalue(channelPrefix) or issecretvalue(text) or issecretvalue(channel) or issecretvalue(sender) then return end
    if not registered or channelPrefix ~= prefix or channel ~= "GUILD" or not active
        or RollGodDB.sharing == false or active.key ~= guildKey() then return end
    local name = canonical(sender)
    if not active.roster[name] or name == active.player then return end
    local now = math.floor(GetServerTime())
    if type(text) == "string" and text:match("^[QR]:") then
        local request, changed = addon.receiveRun(active.key, name, text, now)
        if request then schedule(active, 1 + math.random() * 4) end
        return changed
    end
    if type(text) == "string" and text:match("^T[123]:") then
        local peers = RollGodDB.peers[active.key]
        return addon.acceptStories(peers and peers[name], text, now)
    end
    if type(text) == "string" and text:match("^[ACEW]:") then
        local peers = RollGodDB.peers[active.key]
        local peer = peers and peers[name]
        if text:sub(1, 1) == "C" then return addon.acceptCrown(peer, text, now) end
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
        or (snapshot.revision == old.revision and snapshot.day > old.day)
    if changed then peers[name] = addon.packSnapshot(snapshot) end
    if hello then schedule(active, 1 + math.random() * 4) end
    return changed
end

function addon.guildRows(scope, now)
    if active and active.key == guildKey() then
        return addon.standings(RollGodDB, active.key, active.player, active.roster, scope, now)
    end
    return {}
end

function addon.syncCommand(arg)
    if arg == "off" then
        RollGodDB.sharing = false
    elseif arg == "on" then
        RollGodDB.sharing = true
        addon.refreshGuild()
        if active and registered then active.hello = true; schedule(active, 1) end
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
    local rows = addon.standings(RollGodDB, active.key, active.player, active.roster, scope, math.floor(GetServerTime()))
    print("|cffffd100Roll God|r — " .. title .. " (last known standings)")
    if not rows[1].qualified then print("Crown vacant — no undefeated player with a confirmed win.") end
    for _, row in ipairs(rows) do
        local crown = row.rank == 1 and "|cffffd100Roll God|r " or ""
        print(crown .. row.name .. ": " .. addon.crownStatus(row))
    end
end
