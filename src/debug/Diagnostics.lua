local _, addon = ...
local pending, nextRequest = nil, 0

function addon.diagnosticTarget(state, target)
    local wanted = target:lower()
    for name in pairs(state.roster) do
        if name ~= state.player and name:lower() == wanted then return name end
    end
end

-- One live request at a time. Bind replies to the guild session, not just the ID.
function addon.requestDiagnostic(kind, target, onReply, onFinish)
    local state = addon.sharingSession()
    if not state then return "Enable guild sharing and wait for the guild roster." end
    local now = GetTime()
    if now < nextRequest then return ("Try again in %d seconds."):format(math.ceil(nextRequest - now)) end
    if target then
        target = addon.diagnosticTarget(state, target)
        if not target then return "Enter another guild member's name." end
    end
    local id = tostring(math.random(10000000, 99999999))
    if not addon.sendDiagnostic("D1:Q:" .. id .. ":" .. kind, target) then return "Request failed to send." end
    nextRequest = now + 15
    local request = {state = state, epoch = state.diagnosticEpoch, id = id, kind = kind, target = target,
        expires = now + 10, seen = {}, onReply = onReply}
    pending = request
    C_Timer.After(10, function()
        if pending ~= request then return end
        pending = nil
        onFinish()
    end)
end

function addon.diagnosticReply(state, name, id, kind, value)
    local r = pending
    if not r or r.state ~= state or r.epoch ~= state.diagnosticEpoch or r.id ~= id or r.kind ~= kind
        or (r.target and r.target ~= name) or r.seen[name] or GetTime() >= r.expires then return end
    r.seen[name] = true
    r.onReply(name, value)
end

function addon.buildDiagnostics(f, content, label, button, divider, y)
    divider(content, y, 598)
    label(content, "GameFontNormalLarge", 20, y+18, 430):SetText("Remote diagnostics")
    label(content, "GameFontHighlightSmall", 25, y+46, 370):SetText("Request a snapshot of a guildmate's Roll God data.")
    label(content, "GameFontHighlightSmall", 25, y+64, 370):SetText("They must approve each request.")
    f.openDiagnostics = button(content, "Open Diagnostics", 407, y+47, 210, function()
        addon.openSnapshotWindow(f.versionTarget:GetText(), label, button)
    end)

    y = y + 96
    divider(content, y, 598)
    label(content, "GameFontNormalLarge", 20, y+18, 430):SetText("Guild version check")
    label(content, "GameFontHighlightSmall", 25, y+46, 594):SetText("Enter a guildmate's name or leave blank to check the whole guild.")
    label(content, "GameFontNormal", 25, y+75, 65):SetText("Player")
    local target = CreateFrame("EditBox", nil, content, "InputBoxTemplate")
    target:SetPoint("TOPLEFT", 94, -y-70)
    target:SetSize(292, 24)
    target:SetAutoFocus(false)
    target:SetMaxLetters(64)
    target:SetScript("OnEscapePressed", target.ClearFocus)
    target:SetScript("OnEnterPressed", target.ClearFocus)
    target:SetScript("OnHide", target.ClearFocus)
    local status = label(content, "GameFontHighlightSmall", 25, y+108, 594)
    status:SetTextColor(.88, .75, .53)
    local rows, results, session, epoch = {}, {}
    local height = y+138
    local function reset()
        for i = 1, #results do rows[i].name:Hide(); rows[i].value:Hide() end
        results = {}
        f.scroll:setContentHeight(height)
    end
    local function showRow(i)
        local row = rows[i]
        if not row then
            local top = height + (i-1)*21
            row = {name = label(content, "GameFontHighlight", 25, top, 300),
                value = label(content, "GameFontNormal", 334, top, 280)}
            rows[i] = row
        end
        row.name:SetText(results[i].name)
        row.value:SetText(results[i].value)
        row.name:Show()
        row.value:Show()
    end
    local function receive(name, value)
        results[#results+1] = {name = name, value = value}
        showRow(#results)
        f.scroll:setContentHeight(height + #results*21)
        status:SetText("Collecting replies…  Received: " .. #results)
    end
    local function finish()
        if not session then return end
        table.sort(results, function(a, b) return a.name < b.name end)
        for i = 1, #results do showRow(i) end
        status:SetText("Check complete.  Replies: " .. #results)
    end
    local function check()
        target:ClearFocus()
        local name = target:GetText():match("^%s*(.-)%s*$")
        local err = addon.requestDiagnostic("version", name ~= "" and name or nil, receive, finish)
        if err then status:SetText(err); return end
        session = addon.sharingSession()
        epoch = session.diagnosticEpoch
        reset()
        status:SetText("Collecting replies for 10 seconds…")
    end
    f.versionCheck = button(content, "Request versions", 407, y+70, 210, check)
    f.versionTarget, f.versionStatus, f.versionRows = target, status, rows
    function f:updateDiagnostics()
        if session and (session ~= addon.sharingSession() or session.diagnosticEpoch ~= epoch) then
            session = nil
            reset()
        end
        if not session then status:SetText("Requires guild sharing. Older builds may not reply.") end
    end
    return height
end
