local _, addon = ...
local window, pending, nextRequest = nil, nil, 0

local function finish(message, text)
    pending = nil
    window.request:SetEnabled(true)
    window.status:SetText(message)
    window.output:SetText(text or "")
    window.output:SetCursorPosition(0)
    window.scroll:setContentHeight(window.output:GetHeight()+8)
    window.scroll:SetVerticalScroll(0)
    window.selectAll:SetEnabled(text ~= nil)
end

local function check(r)
    if not addon.snapshotValid(r) then finish("Guild sharing or membership changed."); return end
    if GetTime() >= r.expires then
        finish(r.total and "Transfer interrupted. No partial data displayed." or "No reply. Check support, consent and path, or request a smaller section.")
        return
    end
    return true
end

function addon.snapshotChunk(state, name, id, index, total, body)
    local r = pending
    if not r or state ~= r.state or name ~= r.name or id ~= r.id or not check(r) then return end
    if (r.total and r.total ~= total) or r.parts[index] then return end
    r.parts[index], r.count, r.total, r.expires = body, r.count+1, total, GetTime()+10
    window.status:SetText(("Receiving from %s…  %d / %d"):format(name, r.count, total))
    if r.count == total then
        local text = addon.snapshotText(table.concat(r.parts))
        if not text then finish("Invalid snapshot. Nothing displayed."); return end
        finish(("Received %.1f KB from %s  •  %s"):format(#text/1024, name, r.path), text)
    end
end

local function request()
    if pending then return end
    local state = addon.sharingSession()
    local now = GetTime()
    window.player:ClearFocus()
    window.path:ClearFocus()
    if not state then finish("Enable guild sharing and wait for the guild roster."); return end
    if now < nextRequest then finish(("Try again in %d seconds."):format(math.ceil(nextRequest-now))); return end
    local name = addon.diagnosticTarget(state, window.player:GetText():match("^%s*(.-)%s*$"))
    if not name then finish("Enter another guild member's roster name."); return end
    local path = window.path:GetText():match("^%s*(.-)%s*$")
    if not addon.snapshotPath(path) then finish("Use RollGodDB or RollGodAccountDB, optionally followed by dot-separated keys."); return end
    local id = tostring(math.random(10000000, 99999999))
    if not addon.sendDiagnostic("D2:Q:" .. id .. ":" .. path, name) then finish("Request failed to send."); return end
    nextRequest = now + 30
    finish("Request sent to " .. name .. ". Waiting for a reply…")
    window.request:SetEnabled(false)
    local r = {state = state, epoch = state.diagnosticEpoch, name = name, id = id, path = path,
        parts = {}, count = 0, expires = now+40}
    pending = r
    local function poll()
        if pending == r and check(r) then C_Timer.After(1, poll) end
    end
    C_Timer.After(1, poll)
end

local function build(label, button)
    local f = CreateFrame("Frame", "RollGodDiagnosticsFrame", UIParent, "ButtonFrameTemplate")
    f:SetSize(650, 520)
    f:SetPoint("CENTER")
    f:SetTitle("Roll God  •  Remote Diagnostics")
    f:SetPortraitToAsset(136243)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f.CloseButton:SetScript("OnClick", function() f:Hide() end)
    table.insert(UISpecialFrames, f:GetName())
    local function input(title, y, width, limit)
        label(f, "GameFontNormal", 36, y+5, 95):SetText(title)
        local box = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        box:SetPoint("TOPLEFT", 138, -y)
        box:SetSize(width, 24)
        box:SetMaxLetters(limit)
        box:SetAutoFocus(false)
        box:SetScript("OnEscapePressed", box.ClearFocus)
        box:SetScript("OnEnterPressed", box.ClearFocus)
        return box
    end
    f.player = input("Player", 52, 255, 64)
    f.path = input("Variable", 84, 470, 140)
    f.path:SetText("RollGodDB.schemaVersion")
    f.request = button(f, "Request snapshot", 417, 52, 195, request)
    f.status = label(f, "GameFontHighlightSmall", 36, 119, 580)
    f.Inset:ClearAllPoints()
    f.Inset:SetPoint("TOPLEFT", 10, -142)
    f.Inset:SetPoint("BOTTOMRIGHT", -10, 52)
    local scroll, child = addon.scrollRegion(f.Inset, 10, 9, 585, 306, 42)
    f.scroll = scroll
    local output = CreateFrame("EditBox", nil, child)
    f.output = output
    output:SetPoint("TOPLEFT")
    output:SetWidth(580)
    output:SetMultiLine(true)
    output:SetAutoFocus(false)
    output:SetFontObject(ChatFontNormal)
    output:SetJustifyH("LEFT")
    output:SetJustifyV("TOP")
    output:SetMaxLetters(0)
    output:SetScript("OnSizeChanged", function(_, _, height) scroll:setContentHeight(height+8) end)
    output:SetScript("OnEscapePressed", output.ClearFocus)
    local function selectAll()
        output:SetFocus()
        output:HighlightText()
    end
    f.selectAll = button(f, "Select all", 22, 481, 125, selectAll)
    f.selectAll:SetEnabled(false)
    label(f, "GameFontHighlightSmall", 166, 488, 305):SetText("Ctrl+C to copy. Treat snapshots as private.")
    f.clear = button(f, "Clear", 505, 481, 120, function() finish("") end)
    f:SetScript("OnHide", function()
        f.player:ClearFocus()
        f.path:ClearFocus()
        output:ClearFocus()
        finish("")
    end)
    return f
end

function addon.openSnapshotWindow(player, label, button)
    if not window then window = build(label, button) end
    if window:IsShown() and (pending or window.output:GetText() ~= "") then window:Raise(); return end
    window.player:SetText(player)
    window.status:SetText("Ask for a small section, e.g. RollGodDB.runs. The player must approve each request.")
    window:Show()
    window:Raise()
end
