local _, addon = ...
local chunkSize, maxChunks, maxText = 180, 128, 65536
local popup = "ROLLGOD_SHARE_SNAPSHOT"
local busy, nextPrompt, nextNotice = nil, 0, 0

-- Never resolve user input through _G, metatables or a Lua evaluator.
local roots = {
    RollGodDB = function() return RollGodDB end,
    RollGodAccountDB = function() return RollGodAccountDB end,
}

function addon.snapshotPath(path)
    if #path > 140 or path:find("[^%w_%. :'%-\128-\255]") or path:find("..", 1, true) or path:sub(-1) == "." then return end
    return roots[path:match("^[^.]+")] ~= nil
end

local function lookup(path)
    local value = roots[path:match("^[^.]+")]()
    for key in path:gmatch("%.([^.]+)") do
        if issecretvalue(value) or type(value) ~= "table" then return end
        local child = rawget(value, key)
        if issecretvalue(child) then return end
        if child == nil and key:match("^%d+$") then child = rawget(value, tonumber(key)) end
        value = child
    end
    return value
end

-- Compact text, not executable Lua. Omit indentation and refer to repeated
-- keys by index. Escape separators, control bytes and WoW markup in strings.
local function literal(value)
    if issecretvalue(value) then error("private") end
    local kind = type(value)
    if kind == "number" or kind == "boolean" then return tostring(value) end
    if kind ~= "string" then error("unsupported") end
    if #value > maxText then error("too large", 0) end
    return '"' .. value:gsub('[%c"\\~^|]', function(c) return ("\\%03d"):format(c:byte()) end) .. '"'
end

local function pack(value)
    local lines, keys, visiting = {}, {}, {}
    local size, count = 0, 0
    local function emit(text)
        size = size + #text + 1
        if size > chunkSize * maxChunks then error("too large", 0) end
        lines[#lines+1] = text
    end
    local function walk(v, prefix, depth)
        if issecretvalue(v) or depth > 20 then error("unsupported") end
        if type(v) ~= "table" then emit(prefix .. literal(v)); return end
        if visiting[v] then error("cycle") end
        visiting[v] = true
        emit(prefix .. "{")
        for k, child in next, v do
            local key = literal(k)
            if keys[key] then key = "@" .. keys[key]
            else count = count + 1; keys[key] = count end
            walk(child, key .. "^", depth+1)
        end
        emit("}")
        visiting[v] = nil
    end
    walk(value, "", 0)
    return table.concat(lines, "~")
end

-- Accept only scalar literals emitted by the writer, never expressions.
local function scalar(text)
    if text == "true" or text == "false" or tonumber(text) then return true end
    if not text:match('^"[^"]*"$') then return false end
    return not text:gsub("\\%d%d%d", ""):find("\\", 1, true)
end

-- Bound expansion even for a malformed whisper. The result is display text only.
function addon.snapshotText(data)
    if #data > chunkSize * maxChunks or data:find("[|%c]") then return end
    local lines, keys, depth, size = {}, {}, 0, 0
    for token in (data .. "~"):gmatch("(.-)~") do
        if token == "" or (#lines > 0 and depth == 0) then return end
        local key, value = token:match("^([^^]+)%^(.+)$")
        local prefix = ""
        if key then
            if depth == 0 then return end
            if key:sub(1,1) == "@" then
                key = keys[tonumber(key:sub(2))]
                if not key then return end
            elseif scalar(key) then
                keys[#keys+1] = key
            else
                return
            end
            prefix = "[" .. key .. "] = "
        else
            if depth > 0 and token ~= "}" then return end
            value = token
        end
        if value == "}" then
            if key or depth == 0 then return end
            depth = depth - 1
        end
        if value ~= "{" and value ~= "}" and not scalar(value) then return end
        local line = ("  "):rep(depth) .. prefix .. value
        if depth > 0 and value ~= "{" then line = line .. "," end
        size = size + #line + 1
        if size > maxText then return end
        lines[#lines+1] = line
        if value == "{" then
            depth = depth + 1
            if depth > 20 then return end
        end
    end
    if depth == 0 then return table.concat(lines, "\n") end
end

local function prepare(path)
    local value = lookup(path)
    if issecretvalue(value) then error("private") end
    if value == nil then error("missing", 0) end
    local data = pack(value)
    local text = addon.snapshotText(data)
    if not text then error("too large", 0) end
    local chunks, pos = {}, 1
    while pos <= #data do
        local stop = math.min(pos + chunkSize, #data + 1)
        -- Keep a UTF-8 character in one addon message.
        while stop > pos and (data:byte(stop) or 0) >= 128 and data:byte(stop) < 192 do stop = stop - 1 end
        if stop == pos or #chunks == maxChunks then error("too large", 0) end
        chunks[#chunks+1] = data:sub(pos, stop-1)
        pos = stop
    end
    return chunks, #text
end

function addon.snapshotValid(r)
    return addon.sharingSession() == r.state and r.epoch == r.state.diagnosticEpoch and r.state.roster[r.name]
end

local function accept(_, r)
    if not r or busy ~= r or r.approved or GetTime() >= r.expires then return end
    r.approved = true
    local index = 1
    local function send()
        if busy ~= r then return end
        if not addon.snapshotValid(r) then busy = nil; return end
        local packet = ("D2:R:%s:%d:%d:"):format(r.id, index, #r.chunks) .. r.chunks[index]
        if not addon.sendDiagnostic(packet, r.name) then
            print("Roll God: snapshot transfer to " .. r.name .. " failed.")
            busy = nil
            return
        end
        if index == #r.chunks then busy = nil; return end
        index = index + 1
        C_Timer.After(.3, send)
    end
    send()
end

local function decline(_, r)
    if busy == r and r and not r.approved then busy = nil end
end

StaticPopupDialogs[popup] = {
    text = "%s", button1 = "Share snapshot", button2 = "Decline",
    OnAccept = accept, OnCancel = decline, timeout = 30, hideOnEscape = true,
    preferredIndex = 3, whileDead = true,
}

function addon.receiveSnapshot(state, name, text)
    local id, path = text:match("^D2:Q:(%d+):(.+)$")
    if not id then
        if addon.snapshotChunk then
            local request, index, total, body = text:match("^D2:R:(%d+):(%d+):(%d+):(.+)$")
            index, total = tonumber(index), tonumber(total)
            if request and index >= 1 and index <= total and total <= maxChunks and #body <= chunkSize then
                addon.snapshotChunk(state, name, request, index, total, body)
            end
        end
        return
    end
    if #id ~= 8 or not addon.snapshotPath(path) then return end
    local now = GetTime()
    local notice = "Roll God: " .. name .. " requested " .. path .. ". "
    if busy or now < nextPrompt or InCombatLockdown() then
        if now >= nextNotice then
            nextNotice = now + 15
            local reason = busy and "Another snapshot is pending." or InCombatLockdown() and "Try again out of combat."
                or ("Try again in %d seconds."):format(math.ceil(nextPrompt - now))
            print(notice .. reason .. " Nothing sent.")
        end
        return
    end
    nextPrompt = now + 30
    -- Freeze exactly what the player is asked to approve. No reply on failure, decline or timeout.
    local ok, chunks, bytes = pcall(prepare, path)
    if not ok or not chunks then
        local reason = chunks == "missing" and "Path not found." or chunks == "too large" and "Too large. Request a smaller section."
            or "Could not read this data."
        print(notice .. reason .. " Nothing sent.")
        return
    end
    local r = {state = state, epoch = state.diagnosticEpoch, name = name, id = id, chunks = chunks, expires = GetTime()+30}
    local message = ("%s requests a Roll God snapshot:\n%s (%d bytes)\n\nMay include character and guild names, alts and loot history. Share privately with this player once?"):format(name, path, bytes)
    -- A failed popup must not leave the responder locked until /reload.
    local shown, dialog = pcall(StaticPopup_Show, popup, message, nil, r)
    if not shown or not dialog then
        print(notice .. "Could not open the approval dialog. Nothing sent.")
        return
    end
    busy = r
    C_Timer.After(30, function() decline(nil, r) end)
    print(notice .. "Waiting for your approval. Nothing sent yet.")
end
