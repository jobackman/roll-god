local _, addon = ...
local size = 10
local results = {win = "Won", solo = "Uncontested", loss = "Lost", priority = "Need priority"}

local function history(db, record, showIgnored)
    local rows = {}
    local all = record and record.history or {}
    for i = #all, 1, -1 do
        local row = all[i]
        if showIgnored or not addon.ignored(db, addon.itemID(addon.rowItem(record, row))) then
            rows[#rows+1] = row
        end
    end
    return rows
end

local function rules(db)
    local ids = {}
    for id in pairs(addon.defaults) do ids[#ids+1] = id end
    for id in pairs(db.filters or {}) do if not addon.defaults[id] then ids[#ids+1] = id end end
    table.sort(ids)
    return ids
end

local function describe(record, roll, id)
    local lines = {}
    if not id then lines[1] = roll.item or "Manual roll" end
    if roll.instance or roll.zone then lines[#lines+1] = roll.instance or roll.zone end
    if roll.outcome then
        lines[#lines+1] = ("%s  •  Winning roll: %d  •  %d numeric rolls"):format(results[roll.outcome], roll.winning, roll.competitors)
        if roll.outcome == "win" and roll.runner and roll.runner > 0 then
            lines[#lines+1] = "Runner-up: " .. roll.runner
        end
        if roll.tied then lines[#lines+1] = "Tied highest rolls" end
    end
    if id then
        local s = record.byItem and record.byItem[id]
        if s and (s.win or s.loss or s.priority or s.solo) then
            lines[#lines+1] = ("All time: %d contested wins, %d losses"):format(s.win or 0, s.loss or 0)
            lines[#lines+1] = ("%d uncontested wins, %d priority losses"):format(s.solo or 0, s.priority or 0)
            if s.longest then lines[#lines+1] = "Longest competitive losing streak: " .. s.longest end
        end
    end
    return table.concat(lines, "\n")
end

local choices = {[0] = "Need", "Off-spec Need", "Transmog", "Greed", "No roll", "Pass"}
local pageSize = 8

local function verdict(roll)
    if roll.outcome == "priority" then return "Need took priority over Greed" end
    if roll.outcome == "solo" then return "Won without same-priority competition" end
    local margin = roll.outcome == "win" and roll.value - roll.runner or roll.winning - roll.value
    if margin == 0 then return results[roll.outcome] .. " on a tie at " .. roll.value end
    return results[roll.outcome] .. " by " .. margin .. (roll.tied and "  •  Tied highest rolls" or "")
end

-- Ignore excluded items even with Show ignored checked. Never cache names in totals.
local function highlights(record, rows)
    local close, narrow, wide, rivals, most = nil, nil, nil, {}, 0
    for _, row in ipairs(rows) do
        if row[8] then
            local roll = addon.readRoll(record, row)
            if roll.outcome == "win" and roll.runner and roll.runner > 0 then
                local gap = roll.value - roll.runner
                if not narrow or gap < narrow.gap then narrow = {gap = gap, roll = roll} end
                if not wide or gap > wide.gap then wide = {gap = gap, roll = roll} end
            elseif roll.outcome == "loss" then
                local gap = roll.winning - roll.value
                if not close or gap < close.gap then close = {gap = gap, roll = roll} end
                local winner = roll.players and roll.players[1]
                if winner and winner[4] == 2 and winner[1] ~= "" then
                    local name = winner[1]
                    rivals[name] = (rivals[name] or 0) + 1
                    most = math.max(most, rivals[name])
                end
            end
        end
    end
    local function line(title, entry)
        if not entry then return title .. ": —" end
        return title .. ": " .. (entry.roll.item or "Loot") .. "  (" .. verdict(entry.roll) .. ")"
    end
    local names = {}
    for name, count in pairs(rivals) do if count == most then names[#names+1] = name end end
    table.sort(names)
    return table.concat({line("Closest defeat", close), line("Narrowest win", narrow),
        line("Biggest win", wide), "Most losses to: " .. (most > 0 and
            (table.concat(names, ", ") .. "  (" .. most .. ")") or "—")}, "\n")
end

local function breakdown(list, label)
    local f = CreateFrame("Frame", nil, list)
    f:SetPoint("TOPLEFT", 24, -82)
    f:SetSize(616, 274)
    local function columns(y, font)
        return {label(f, font, 0, y, 240), label(f, font, 250, y, 129),
            label(f, font, 382, y, 55, "RIGHT"), label(f, font, 462, y, 150, "RIGHT")}
    end
    local header = columns(6, "GameFontNormal")
    for i, title in ipairs({"Player", "Choice", "Roll", "Result"}) do header[i]:SetText(title) end
    f.rows = {}
    for i = 1, pageSize do f.rows[i] = columns(7+i*29, "GameFontHighlight") end
    function f:render(players, offset)
        for i, cells in ipairs(self.rows) do
            local p = players[offset+i]
            for _, cell in ipairs(cells) do cell:SetShown(p ~= nil) end
            if p then
                local me, won = p[4]%2 == 1, p[4] >= 2
                cells[1]:SetText(p[1] ~= "" and p[1] or (me and "You" or "Unknown"))
                cells[2]:SetText(choices[p[2]] or "Unknown")
                cells[3]:SetText(p[3] > 0 and p[3] or "—")
                cells[4]:SetText(won and (me and "Winner  •  You" or "Winner") or me and "You" or "")
                for _, cell in ipairs(cells) do
                    if won then cell:SetTextColor(1, .82, .35)
                    elseif me then cell:SetTextColor(.55, .85, 1)
                    else cell:SetTextColor(1, 1, 1) end
                end
            end
        end
    end
    return f
end

function addon.buildList(parent, panel, label, button, currentPage, refresh)
    local list = panel(parent, 14, 93, 664, 406)
    list.offset = 0
    local heading = label(list, "GameFontNormalLarge", 24, 17, 430)
    local hint = label(list, "GameFontHighlightSmall", 120, 371, 424, "CENTER")
    local summary = CreateFrame("Frame", nil, list)
    summary:SetSize(112, 26)
    summary:SetPoint("TOPLEFT", 380, -12)
    summary:EnableMouse(true)
    label(summary, "GameFontNormal", 0, 5, 112, "CENTER"):SetText("Highlights  |TInterface/COMMON/help-i:14|t")
    summary:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Competitive rolls  •  Last 30 days")
        GameTooltip:AddLine(highlights(list.record, history(list.db, list.record, false)), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    summary:SetScript("OnLeave", function() GameTooltip:Hide() end)
    list.summary = summary
    local show = CreateFrame("CheckButton", nil, list, "UICheckButtonTemplate")
    show:SetPoint("TOPLEFT", 508, -10)
    label(show, "GameFontHighlight", 30, 9, 118):SetText("Show ignored")
    show:SetScript("OnClick", function() list.offset = 0; refresh() end)
    list.showIgnored = show
    list.detail = breakdown(list, label)
    list:SetScript("OnHide", function(self) self.selected = nil end)
    local function collapse()
        list.selected = nil
        refresh()
    end
    list.back = button(list, "Back to history", 503, 12, 140, collapse)
    local function move(n)
        if list.selected then
            list.first = math.max(0, math.min(list.last, list.first + n * pageSize))
        else
            list.offset = math.max(0, math.min(list.last, list.offset + n * (list.manage and size-1 or size)))
        end
        refresh()
    end
    local prev = button(list, "Previous", 21, 364, 95, function() move(-1) end)
    local nextPage = button(list, "Next", 548, 364, 95, function() move(1) end)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta) move(delta > 0 and -1 or 1) end)
    local function change(id)
        addon.filter(list.db, id, not addon.ignored(list.db, id))
        GameTooltip:Hide()
        refresh()
    end
    list.entries = {}
    for i = 1, size do
        local b = CreateFrame("Button", nil, list)
        b:SetSize(624, 30)
        b:SetPoint("TOPLEFT", 20, -45 - (i-1)*30)
        b:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
        b.cells = {label(b, "GameFontHighlight", 4, 8, 262), label(b, "GameFontHighlight", 268, 8, 64, "RIGHT"),
            label(b, "GameFontHighlight", 334, 8, 42, "RIGHT"), label(b, "GameFontHighlight", 381, 8, 110, "RIGHT"),
            label(b, "GameFontHighlightSmall", 495, 9, 124, "RIGHT")}
        b.action = button(b, "", 507, 3, 110, function() change(b.id) end)
        addon.itemButton(b, function(self)
            if self.id and currentPage() == 5 then change(self.id) end
        end)
        local expand = CreateFrame("Button", nil, b)
        expand:SetPoint("TOPLEFT", 379, 0)
        expand:SetSize(116, 30)
        expand:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
        local mark = expand:CreateTexture(nil, "ARTWORK")
        mark:SetPoint("RIGHT", 0, 0)
        mark:SetSize(16, 16)
        expand:SetScript("OnClick", function()
            if list.selected then return collapse() end
            list.selected, list.first = b.row, 0
            refresh()
        end)
        b.expand, b.mark = expand, mark
        list.entries[i] = b
    end

    local settings = CreateFrame("Frame", nil, list)
    settings:SetAllPoints()
    local toggle = button(settings, "", 24, 165, 165, function()
        addon.syncCommand(RollGodDB.sharing == false and "on" or "off")
        refresh()
    end)
    label(settings, "GameFontNormal", 24, 225, 300):SetText("Minimap")
    local visibility = button(settings, "", 24, 254, 165, function() addon.minimapCommand(""); refresh() end)
    button(settings, "Reset icon", 200, 254, 130, function() addon.minimapCommand("reset"); refresh() end)
    local function manage(enabled)
        list.manage, list.offset = enabled, 0
        refresh()
    end
    list.manageButton = button(settings, "Ignored items", 24, 320, 165, function() manage(true) end)
    label(settings, "GameFontHighlightSmall", 200, 327, 420):SetText("Personal filters never change guild standings.")
    local controls = CreateFrame("Frame", nil, list)
    controls:SetSize(620, 30)
    controls:SetPoint("TOPLEFT", 22, -42)
    local input = CreateFrame("EditBox", nil, controls, "InputBoxTemplate")
    input:SetAutoFocus(false)
    input:SetSize(192, 24)
    input:SetPoint("TOPLEFT", 6, 0)
    input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local function add()
        local text = input:GetText()
        local id = tonumber(text:match("|Hitem:(%d+)") or text:match("^%s*(%d+)%s*$"))
        if not id or id < 1 or id > 2147483647 then hint:SetText("Enter an item ID or link."); return end
        addon.filter(list.db, id, true)
        input:SetText("")
        input:ClearFocus()
        refresh()
    end
    input:SetScript("OnEnterPressed", add)
    input:SetScript("OnReceiveDrag", function()
        local kind, id = GetCursorInfo()
        if kind == "item" then input:SetText(tostring(id)); ClearCursor() end
    end)
    list.input = input
    button(controls, "Ignore ID", 210, 0, 100, add)
    button(controls, "Restore defaults", 330, 0, 156, function() list.db.filters = nil; refresh() end)
    button(controls, "Back", 510, 0, 110, function() manage(false) end)
    function list:render(db, record)
        local journal = currentPage() == 5
        if journal then self.manage = false end
        self.db, self.record = db, record
        local editing = self.manage == true
        local general = not journal and not editing
        settings:SetShown(general)
        controls:SetShown(editing)
        heading:SetText(journal and "Personal rolls  •  Last 30 days" or editing and "Ignored items  •  Personal only" or "Guild sharing")
        visibility:SetText(RollGodDB.hideMinimap and "Show minimap icon" or "Hide minimap icon")
        toggle:SetText(RollGodDB.sharing == false and "Enable sharing" or "Disable sharing")
        local rows = journal and history(db, record, show:GetChecked()) or editing and rules(db) or {
            addon.syncCommand(""), "Share roll summaries with guildmates. Item links and individual rolls stay private.",
            "Turning sharing off stops sending and receiving. Others may retain earlier summaries."}
        local perPage = editing and size-1 or size
        self.last = math.max(0, math.floor((#rows-1)/perPage)*perPage)
        self.offset = math.min(self.last, self.offset)
        hint:SetText(journal and (#rows .. " entries  •  Click + for rolls  •  Right-click to filter") or editing and "Default exclusions always apply to guild competition." or "")
        local selected
        if journal and self.selected then
            for _, row in ipairs(rows) do
                if row == self.selected then selected = addon.readRoll(record, row); break end
            end
        end
        if not selected then self.selected = nil end
        self.detail:SetShown(selected ~= nil)
        self.back:SetShown(selected ~= nil)
        show:SetShown(journal and not selected)
        summary:SetShown(journal and not selected)
        if selected then
            local players = selected.players
            self.last = math.floor((#players-1)/pageSize)*pageSize
            self.detail:render(players, self.first)
            heading:SetText(verdict(selected))
            hint:SetText(("%d–%d of %d players  •  — means no numeric roll"):format(
                self.first+1, math.min(self.first+pageSize, #players), #players))
        end
        local offset = selected and self.first or self.offset
        prev:SetShown(offset > 0)
        nextPage:SetShown(offset < self.last)
        for i, b in ipairs(self.entries) do
            local row = (not editing or i > 1) and rows[self.offset+i-(editing and 1 or 0)] or nil
            if selected then row = i == 1 and self.selected or nil end
            b.row = journal and row or nil
            b.expand:SetShown(b.row ~= nil and b.row[13] ~= nil)
            b.mark:SetTexture(selected and "Interface/Buttons/UI-MinusButton-UP" or "Interface/Buttons/UI-PlusButton-UP")
            b.cells[4]:SetWidth(b.expand:IsShown() and 96 or 110)
            b:SetShown(row ~= nil or (i == 1 and #rows == 0))
            b.id, b.tip = nil, nil
            b:SetAlpha(1)
            b.action:SetShown(editing and row ~= nil)
            b.cells[1]:SetWidth(general and 610 or 262)
            local link
            local cells = {"Nothing recorded yet."}
            if row and journal then
                local roll = addon.readRoll(record, row)
                link = roll.item
                b.id = addon.itemID(link)
                b.tip = describe(record, roll, b.id)
                local ignored = addon.ignored(db, b.id)
                if ignored then b:SetAlpha(.5) end
                if b.id then
                    b.tip = b.tip .. (ignored and "\nRight-click to include this item." or "\nRight-click to ignore this item.")
                end
                cells = {roll.item or roll.instance or roll.zone or "Manual roll", roll.kind,
                    roll.value > 0 and roll.value or "—", results[roll.outcome] or "", date("%b %d %H:%M", roll.at)}
            elseif row and editing then
                b.id = row
                local ignored = addon.ignored(db, row)
                cells = {"", row, "", addon.defaults[row] and "Default" or "Personal"}
                b.action:SetText(ignored and "Include" or "Ignore")
            elseif row then cells = {row} end
            cells[1] = addon.itemDisplay(b, link, b.id, 18) or cells[1]
            for j, cell in ipairs(b.cells) do cell:SetText(cells[j] or "") end
        end
    end
    return list
end
