local _, addon = ...
local size, historySize = 10, 8
local results = {win = "Won", solo = "Uncontested", loss = "Lost", priority = "Need priority"}

local function matches(record, row, link, id, filters)
    local _, kind, _, outcome = addon.rollFields(row)
    if filters.kind and filters.kind ~= kind then return false end
    if filters.result and (kind == "Manual" or filters.result ~= (outcome or "unknown")) then return false end
    if filters.quality then
        if kind == "Manual" then return false end
        local item = record.byItem and record.byItem[id]
        local quality = link and tonumber(link:match("|cnIQ(%d+):")) or (item and item.quality)
        if filters.quality ~= (quality or "unknown") then return false end
    end
    if filters.query then
        local name = link and (link:match("|h%[(.-)%]|h") or link)
        if not name or not (tostring(id) == filters.query or name:lower():find(filters.query, 1, true)) then return false end
    end
    return true
end

local function history(db, record, showIgnored, filters)
    local rows = {}
    local all = record and record.history or {}
    for i = #all, 1, -1 do
        local row = all[i]
        local link = addon.rowItem(record, row)
        local id = addon.itemID(link)
        if (showIgnored or not addon.ignored(db, id)) and (not filters or matches(record, row, link, id, filters)) then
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

local function buildSettings(list, label, button, divider, refresh)
    local f = CreateFrame("Frame", nil, list)
    f:SetAllPoints()
    local function title(y, text)
        label(f, "GameFontNormalLarge", 24, y, 420):SetText(text)
    end
    local function note(y, text)
        local line = label(f, "GameFontHighlightSmall", 29, y, 604)
        line:SetText(text)
        return line
    end
    local function check(y, text, action)
        local box = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
        box:SetPoint("TOPLEFT", 23, -y)
        label(box, "GameFontHighlight", 32, 9, 370):SetText(text)
        box:SetHitRectInsets(0, -200, 0, 0)
        box:SetScript("OnClick", function(self)
            action(self:GetChecked() and "on" or "off")
            refresh()
        end)
        return box
    end
    title(17, "Minimap")
    f.icon = check(41, "Show minimap icon", addon.minimapCommand)
    f.reset = button(f, "Reset icon", 491, 45, 147, function() addon.minimapCommand("reset"); refresh() end)
    note(78, "Drag to move the die. Left-click to open Roll God or right-click for settings.")
    divider(f, 101, 620)

    title(117, "Guild sharing")
    f.sharing = check(140, "Share roll and adventure summaries", addon.syncCommand)
    note(176, "Item links and opponent lists stay private. Turning sharing off stops sending and receiving.")
    f.status = note(196, "")
    f.status:SetTextColor(.88, .75, .53)
    divider(f, 221, 620)

    title(236, "Personal data")
    note(265, "Keep 30 days of rolls, the last 30 visits and lifetime totals.")
    list.manageButton = button(f, "Ignored items", 491, 253, 147, function()
        list.manage, list.offset = true, 0
        refresh()
    end)
    note(285, "Your ignored items never change guild standings or shared recaps.")
    divider(f, 310, 620)

    local name = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    name:SetSize(213, 24)
    name:SetPoint("TOPLEFT", 264, -327)
    name:SetAutoFocus(false)
    name:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    label(f, "GameFontNormal", 29, 333, 224):SetText("Guildmate’s full name")
    local help = "Forget one cached guild report on this character. Future reports can replace it."
    local feedback = note(365, help)
    f.forget = button(f, "Forget report", 491, 327, 147, function()
        local player = name:GetText():match("^%s*(.-)%s*$")
        if player == "" then return end
        local message = addon.syncCommand("forget " .. player:lower())
        name:SetText("")
        name:ClearFocus()
        feedback:SetText(message)
        refresh()
    end)
    f.name = name
    f.forget:Disable()
    name:SetScript("OnTextChanged", function(self)
        f.forget:SetEnabled(self:GetText():find("%S") ~= nil)
        feedback:SetText(help)
    end)
    f:SetScript("OnHide", function()
        name:ClearFocus()
        name:SetText("")
        feedback:SetText(help)
    end)
    function f:update()
        self.icon:SetChecked(not RollGodDB.hideMinimap)
        self.sharing:SetChecked(RollGodDB.sharing ~= false)
        self.status:SetText(addon.syncCommand(""))
    end
    return f
end

local function historyControls(list, label, button, divider, refresh)
    local bar = CreateFrame("Frame", nil, list)
    bar:SetAllPoints()
    bar.filters = {}
    function bar:set(key, value)
        self.filters[key] = value
        list.offset = 0
        refresh()
    end
    local search = CreateFrame("EditBox", nil, bar, "SearchBoxTemplate")
    search:SetPoint("TOPLEFT", 27, -47)
    search:SetSize(154, 22)
    search:SetAutoFocus(false)
    search.Instructions:SetText("Item name or ID")
    search:HookScript("OnTextChanged", function(self)
        local query = self:GetText():lower():match("^%s*(.-)%s*$")
        bar:set("query", query ~= "" and query or nil)
    end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    search:HookScript("OnHide", function(self) self:ClearFocus() end)
    bar.search = search
    local menus = {}
    local function menu(key, x, width, options)
        local dropdown = CreateFrame("DropdownButton", nil, bar, "WowStyle1DropdownTemplate")
        dropdown:SetPoint("TOPLEFT", x, -45)
        dropdown:SetWidth(width)
        dropdown:SetupMenu(function(_, root)
            for _, option in ipairs(options) do
                root:CreateRadio(option[1], function() return bar.filters[key] == option[2] end,
                    function() bar:set(key, option[2]) end)
            end
        end)
        menus[#menus+1] = dropdown
    end
    menu("kind", 189, 111, {{"All rolls"}, {"Need", "Need"}, {"Greed", "Greed"}, {"Manual", "Manual"}})
    local qualities = {{"All qualities"}}
    -- Offer Poor through Epic without excluding other qualities from history.
    for i = 0, 4 do
        local name = _G["ITEM_QUALITY" .. i .. "_DESC"]
        local color = ITEM_QUALITY_COLORS[i]
        if name then qualities[#qualities+1] = {color and (color.hex .. name .. "|r") or name, i} end
    end
    qualities[#qualities+1] = {"Unknown", "unknown"}
    menu("quality", 305, 125, qualities)
    menu("result", 435, 134, {{"All results"}, {"Won", "win"}, {"Lost", "loss"},
        {"Uncontested", "solo"}, {"Need priority", "priority"}, {"Unknown", "unknown"}})
    bar.reset = button(bar, "Reset", 575, 46, 68, function()
        bar.filters = {}
        for _, dropdown in ipairs(menus) do dropdown:GenerateMenu() end
        search:SetText("")
        search:ClearFocus()
        list.offset = 0
        refresh()
    end)
    label(bar, "GameFontNormal", 24, 84, 250):SetText("Item / location")
    for _, column in ipairs({{"Choice", 352}, {"Roll", 396}, {"Result", 511}, {"Date", 639}}) do
        label(bar, "GameFontNormal", column[2]-70, 84, 70, "RIGHT"):SetText(column[1])
    end
    divider(bar, 103, 624)
    return bar
end

function addon.buildList(parent, panel, label, button, divider, currentPage, refresh)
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
    list.bar = historyControls(list, label, button, divider, refresh)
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
            list.offset = math.max(0, math.min(list.last, list.offset + n * (list.manage and size-1 or historySize)))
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
        b:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
        b.cells = {label(b, "GameFontHighlight", 4, 8, 262), label(b, "GameFontHighlight", 268, 8, 64, "RIGHT"),
            label(b, "GameFontHighlight", 334, 8, 42, "RIGHT"), label(b, "GameFontHighlight", 381, 8, 110, "RIGHT"),
            label(b, "GameFontHighlightSmall", 495, 9, 124, "RIGHT")}
        b.action = button(b, "", 507, 3, 110, function() change(b.id) end)
        addon.itemButton(b, function(self)
            if self.id and currentPage() == 5 then change(self.id) end
        end, function(self)
            if not self.hasDetails then return end
            GameTooltip:Hide()
            if list.selected then return collapse() end
            list.selected, list.first = self.row, 0
            refresh()
        end)
        list.entries[i] = b
    end

    local settings = buildSettings(list, label, button, divider, refresh)
    list.settings = settings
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
    button(controls, "Back", 510, 0, 110, function() list.manage, list.offset = false, 0; refresh() end)
    function list:render(db, record)
        local journal = currentPage() == 5
        if journal then self.manage = false end
        self.db, self.record = db, record
        local editing = self.manage == true
        local general = not journal and not editing
        settings:SetShown(general)
        controls:SetShown(editing)
        heading:SetShown(not general)
        heading:SetText(journal and "Personal rolls  •  Last 30 days" or "Ignored items  •  Personal only")
        if general then settings:update() end
        local rows = journal and history(db, record, show:GetChecked(), self.bar.filters) or editing and rules(db) or {}
        local perPage = editing and size-1 or historySize
        self.last = math.max(0, math.floor((#rows-1)/perPage)*perPage)
        self.offset = math.min(self.last, self.offset)
        hint:SetText(journal and (#rows .. " entries  •  Gold results open details  •  Right-click to filter") or editing and "Default exclusions always apply to guild competition." or "")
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
        self.bar:SetShown(journal and not selected)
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
            if journal and i > historySize then row = nil end
            b:SetPoint("TOPLEFT", 20, -(journal and not selected and 110 or 45) - (i-1)*30)
            b.row = journal and row or nil

            b:SetShown(not general and (row ~= nil or (i == 1 and #rows == 0)))
            b.id, b.tip, b.hasDetails = nil, nil, false
            b:SetAlpha(1)
            b.action:SetShown(editing and row ~= nil)
            local link
            local filtered = journal and next(self.bar.filters)
            local cells = {filtered and "No matching rolls." or "Nothing recorded yet."}
            if row and journal then
                local roll = addon.readRoll(record, row)
                link = roll.item
                b.id = addon.itemID(link)
                b.hasDetails = roll.players ~= nil
                b.tip = describe(record, roll, b.id)
                if b.hasDetails then
                    b.tip = b.tip .. (selected and "\nClick to return to history." or "\nClick to see everyone’s rolls.")
                end
                local ignored = addon.ignored(db, b.id)
                if ignored then b:SetAlpha(.5) end
                if b.id then
                    b.tip = b.tip .. (ignored and "\nRight-click to include this item." or "\nRight-click to ignore this item.")
                end
                cells = {roll.item or roll.instance or roll.zone or "Manual roll", roll.kind,
                    roll.value > 0 and roll.value or "—", results[roll.outcome] or (roll.kind == "Manual" and "" or "—"), date("%b %d %H:%M", roll.at)}
            elseif row and editing then
                b.id = row
                local ignored = addon.ignored(db, row)
                cells = {"", row, "", addon.defaults[row] and "Default" or "Personal"}
                b.action:SetText(ignored and "Include" or "Ignore")
            end
            if b.hasDetails and not selected then b.cells[4]:SetTextColor(1, .82, .35)
            else b.cells[4]:SetTextColor(1, 1, 1) end
            cells[1] = addon.itemDisplay(b, link, b.id, 18) or cells[1]
            for j, cell in ipairs(b.cells) do cell:SetText(cells[j] or "") end
        end
    end
    return list
end
