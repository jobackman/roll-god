local _, addon = ...
local day = 86400
local kinds = {"Need", "Greed", "Manual"}
local kindID = {Need = 1, Greed = 2, Manual = 3}

-- Schema 3. Keep exact links (including suffixes) and localized location names
-- even after a visit drops out of the journal. Only the forward lists persist.
local indexes = setmetatable({}, {__mode = "k"})
local function intern(list, value, key)
    if not value then return 0 end
    local index = indexes[list]
    if not index then
        index = {}
        for i, v in ipairs(list) do index[key and key(v) or v] = i end
        indexes[list] = index
    end
    local id = key and key(value) or value
    if not index[id] then
        list[#list+1] = value
        index[id] = #list
    end
    return index[id]
end

local function locationKey(place)
    return table.concat(place, "\031")
end

local outcomes = {"win", "loss", "solo", "priority"}
local codes = {win = 1, loss = 2, solo = 3, priority = 4}

function addon.setResult(row, roll)
    if not roll.handle then return end
    row[6] = row[6] or 0
    row[7] = roll.handle
    if roll.outcome then
        row[8], row[9] = codes[roll.outcome], roll.winning
        row[10], row[11] = roll.competitors, roll.tied and 1 or 0
        row[12], row[13] = roll.runner, roll.players
    end
end

function addon.itemID(item)
    return item and tonumber(item:match("|Hitem:(%d+)"))
end

function addon.rowItem(record, row)
    return record.items and record.items[row[5]]
end

-- Dense arrays avoid repeated field names. Zero means no reference.
function addon.appendRoll(record, roll)
    local location, item = 0, 0
    if roll.instance or roll.zone then
        local place = {roll.instance or "", roll.instanceType or "", roll.instanceID or ""}
        if roll.zone ~= roll.instance then place[4] = roll.zone end
        record.places = record.places or {}
        location = intern(record.places, place, locationKey)
    end
    if roll.item then
        record.items = record.items or {}
        item = intern(record.items, roll.item)
    end
    local row = {roll.at, kindID[roll.kind], roll.value, location, item, roll.runID}
    row.rollOff, row.epicShared, row.itemLevel = roll.rollOff, roll.epicShared, roll.itemLevel
    addon.setResult(row, roll)
    record.history[#record.history+1] = row
    return row
end

function addon.rollFields(row)
    return row[1], kinds[row[2]], row[3], outcomes[row[8]]
end

function addon.readRoll(record, row)
    local at, kind, value = addon.rollFields(row)
    local place = record.places and record.places[row[4]]
    local roll = {at = at, kind = kind, value = value, runID = row[6] ~= 0 and row[6] or nil,
        item = addon.rowItem(record, row), handle = row[7], outcome = outcomes[row[8]], winning = row[9],
        competitors = row[10], tied = row[11] == 1, runner = row[12], players = row[13],
        rollOff = row.rollOff, epicShared = row.epicShared, itemLevel = row.itemLevel}
    if place then
        if place[1] ~= "" then roll.instance = place[1] end
        if place[2] ~= "" then roll.instanceType = place[2] end
        if place[3] ~= "" then roll.instanceID = place[3] end
        roll.zone = place[4] or roll.instance
    end
    return roll
end

-- Rebuild the dictionaries only when expiring rows or upgrading named v1 records.
function addon.pruneHistory(record, now)
    local first = record.history[1]
    local oldest = now - 30 * day
    if not first or (first[1] and first[1] >= oldest) then return end
    local kept = {history = {}}
    for _, row in ipairs(record.history) do
        if (row.at or row[1]) >= oldest then
            addon.appendRoll(kept, row.at and row or addon.readRoll(record, row))
        else
            if addon.archiveFame then addon.archiveFame(record, row) end
            if addon.archiveLuck then addon.archiveLuck(record, row) end
            local result = addon.crownResult(record, row)
            if result then
                local archive = record.rareNeedArchive or {0, 0}
                archive[result] = archive[result] + 1
                record.rareNeedArchive = archive
            elseif addon.crownRollOffWin(record, row) then
                record.crownRollOffArchive = (record.crownRollOffArchive or 0) + 1
            end
            local value = addon.epicNeedLoss(record, row)
            if value then
                local archive = record.epicLossArchive or {0, 0}
                archive[1], archive[2] = archive[1] + 1, archive[2] + value
                record.epicLossArchive = archive
            end
        end
    end
    if addon.trimRivals then addon.trimRivals(record) end
    if #kept.history < #record.history then record.pruned = true end
    record.history, record.places, record.items = kept.history, kept.places, kept.items
end

-- Preserve revision, day and receipt time for sync; each scope holds three count/sum pairs.
function addon.packSnapshot(peer)
    for _, scope in ipairs({"all", "week", "today"}) do
        local s = peer[scope]
        if s and not s[1] then
            local fields = {}
            for i, kind in ipairs(kinds) do
                local v = s[kind] or {}
                fields[2*i-1], fields[2*i] = v.count or 0, v.sum or 0
            end
            peer[scope] = fields
        end
    end
    return peer
end

function addon.peerStats(s)
    if not s[1] then return s end -- named preview fixtures
    local stats = {}
    for i, kind in ipairs(kinds) do stats[kind] = {count = s[2*i-1], sum = s[2*i]} end
    return stats
end

local runFields = {"started", "id", "sent", "needs", "needSum", "greeds", "greedSum",
    "low", "high", "ones", "hundreds", "hot", "cold"}
function addon.packParticipant(peer)
    local row = {}
    for i, field in ipairs(runFields) do row[i] = peer[field] or 0 end
    return row
end

function addon.participant(row)
    if not row then return end
    local peer = {}
    if not row[1] then -- named preview fixtures; never write derived awards into them
        for k, v in pairs(row) do peer[k] = v end
        return peer
    end
    for i, field in ipairs(runFields) do peer[field] = row[i] end
    peer.count, peer.sum = peer.needs + peer.greeds, peer.needSum + peer.greedSum
    return peer
end

function addon.open(db, now)
    if (db.schemaVersion or 1) > 3 then return false end
    db.records, db.peers = db.records or {}, db.peers or {}
    if db.schemaVersion ~= 3 then
        addon.upgradeItems(db)
        -- v1 guild snapshots have no item identity. Never rank those against
        -- filtered v2 reports or let stale revisions block the new protocol.
        db.peers = {}
        for _, run in ipairs(db.runs or {}) do
            for name, peer in pairs(run.peers or {}) do
                if not peer[1] then run.peers[name] = addon.packParticipant(peer) end
            end
        end
        db.schemaVersion = 3
    end
    for _, record in pairs(db.records) do addon.pruneHistory(record, now) end
    return true
end

-- Only called with a complete roster including ourselves. Absence, not the age
-- of a roll, starts the grace period. Never remove personal records or visits.
function addon.prunePeers(db, key, roster, now)
    for guild, peers in pairs(db.peers) do
        for name, peer in pairs(peers) do
            if guild == key and roster[name] then
                peer.absent = nil
            elseif not peer.absent then
                peer.absent = now
            elseif now - peer.absent >= 30 * day then
                peers[name] = nil
            end
        end
        if not next(peers) then db.peers[guild] = nil end
    end
end
