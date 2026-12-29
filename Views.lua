local _, addon = ...
local results = {win = "Won", solo = "Uncontested", loss = "Lost", priority = "Need priority"}

local function matches(record, row, link, id, filters, rollOff)
    local _, kind, _, outcome = addon.rollFields(row)
    if filters.kind == "Roll-off" then
        if not rollOff then return false end
    elseif filters.kind and filters.kind ~= kind then return false end
    if rollOff then outcome = rollOff.result end
    if filters.result and ((kind == "Manual" and not rollOff) or filters.result ~= (outcome or "unknown")) then return false end
    if filters.quality then
        if kind == "Manual" and not rollOff then return false end
        local item = record.byItem and record.byItem[id]
        local quality = link and tonumber(link:match("|cnIQ(%d+):")) or (item and item.quality)
        if rollOff and rollOff.source == "Guild Epic Loot" then quality = 4 end
        if filters.quality ~= (quality or "unknown") then return false end
    end
    if filters.query and not (id and tostring(id) == filters.query) then
        local name = link and (link:match("|h%[(.-)%]|h") or link)
        if not name and id then name = C_Item.GetItemInfo(id) end
        if not name or not name:lower():find(filters.query, 1, true) then return false end
    end
    return true
end

local function history(db, record, showIgnored, filters, since, rollOffs)
    local rows = {}
    local all = record and record.history or {}
    for i = #all, 1, -1 do
        local row = all[i]
        local rollOff = rollOffs[row]
        local link = rollOff and rollOff.item or addon.rowItem(record, row)
        local id = rollOff and rollOff.id or addon.itemID(link)
        if row[1] >= since and (showIgnored or not addon.ignored(db, id)) and matches(record, row, link, id, filters, rollOff) then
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

local function describe(record, roll, id, rollOff)
    local lines = {}
    if not id then lines[1] = roll.item or "Manual roll" end
    if roll.instance or roll.zone then lines[#lines+1] = roll.instance or roll.zone end
    if rollOff then
        lines[#lines+1] = "Manual roll  •  " .. rollOff.source
        if rollOff.inferred then lines[#lines+1] = "Inferred from your reported roll and award time." end
        if rollOff.winner then lines[#lines+1] = "Awarded to " .. rollOff.winner end
        if rollOff.sr then lines[#lines+1] = "Gargul marked the recipient as soft-reserved." end
        if rollOff.source == "Raid chat" then lines[#lines+1] = "Item inferred from a raid request." end
        return table.concat(lines, "\n")
    end
    if addon.lootRollIcons[roll.kind] then lines[#lines+1] = "Choice: " .. roll.kind end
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

local function verdict(roll)
    if roll.outcome == "priority" then return "Need took priority over Greed" end
    if roll.outcome == "solo" then return "Won without same-priority competition" end
    local margin = roll.outcome == "win" and roll.value - roll.runner or roll.winning - roll.value
    if margin == 0 then return results[roll.outcome] .. " on a tie at " .. roll.value end
    return results[roll.outcome] .. " by " .. margin .. (roll.tied and "  •  Tied highest rolls" or "")
end

local function breakdown(list, label)
    local f = CreateFrame("Frame", nil, list)
    f:SetPoint("TOPLEFT", 24, -82)
    f:SetSize(616, 274)
    local function columns(parent, y, font)
        return {label(parent, font, 0, y, 240), label(parent, font, 250, y, 129),
            label(parent, font, 382, y, 55, "RIGHT"), label(parent, font, 462, y, 150, "RIGHT")}
    end
    local header = columns(f, 6, "GameFontNormal")
    for i, title in ipairs({"Player", "Choice", "Roll", "Result"}) do header[i]:SetText(title) end
    local function makeRow(parent, width)
        local row = CreateFrame("Frame", nil, parent)
        row:SetSize(width, 29)
        row.cells = columns(row, 7, "GameFontHighlight")
        return row
    end
    local function updateRow(row, p)
        local cells = row.cells
        local me, won = p[4]%2 == 1, p[4] >= 2
        cells[1]:SetText(p[1] ~= "" and p[1] or (me and "You" or "Unknown"))
        cells[2]:SetText(type(p[2]) == "string" and p[2] or choices[p[2]] or "Unknown")
        cells[3]:SetText(p[3] > 0 and p[3] or "—")
        cells[4]:SetText(won and (me and "Winner  •  You" or "Winner") or me and "You" or "")
        for _, cell in ipairs(cells) do
            if won then cell:SetTextColor(1, .82, .35)
            elseif me then cell:SetTextColor(.55, .85, 1)
            else cell:SetTextColor(1, 1, 1) end
        end
    end
    f.scroll, f.rows, f.scrollBar = addon.scrollRows(f, 0, 29, 616, 232, 29, makeRow, updateRow)
    return f
end

local function buildSettings(list, label, button, divider, refresh)
    local f = CreateFrame("Frame", nil, list)
    f:SetAllPoints()
    local scroll, content, bar = addon.scrollRegion(f, 4, 8, 638, 390, 46)
    f.scroll, f.scrollBar = scroll, bar
    local function title(y, text)
        label(content, "GameFontNormalLarge", 20, y, 420):SetText(text)
    end
    local function note(y, text)
        local line = label(content, "GameFontHighlightSmall", 25, y, 594)
        line:SetText(text)
        return line
    end
    local function check(y, text, action)
        local box = CreateFrame("CheckButton", nil, content, "UICheckButtonTemplate")
        box:SetPoint("TOPLEFT", 19, -y)
        label(box, "GameFontHighlight", 32, 9, 370):SetText(text)
        box:SetHitRectInsets(0, -200, 0, 0)
        box:SetScript("OnClick", function(self)
            action(self:GetChecked() and "on" or "off")
            refresh()
        end)
        return box
    end
    title(12, "Minimap")
    f.icon = check(38, "Show minimap icon", addon.minimapCommand)
    f.reset = button(content, "Reset icon", 470, 42, 147, function() addon.minimapCommand("reset"); refresh() end)
    note(77, "Drag to move the die. Left-click to open Roll God or right-click for settings.")
    divider(content, 104, 598)

    title(122, "Guild sharing")
    f.sharing = check(148, "Enable guild sharing", function(value)
        f.epicFeedback = nil
        addon.syncCommand(value)
    end)
    f.epicSharing = check(182, "Share Epic Loot reports", function(value)
        f.epicFeedback = nil
        addon.epicSharing(value == "on")
    end)
    f.backfill = button(content, "Share recent epic results", 407, 186, 210, function()
        f.epicFeedback = addon.shareEpicHistory()
        refresh()
    end)
    note(221, "Includes observed awards and rolls. Non-guild names stay private.")
    f.status = note(242, "")
    f.status:SetTextColor(.88, .75, .53)
    divider(content, 269, 598)

    title(287, "Personal data")
    note(317, "Keep 30 days of rolls, the last 30 visits and lifetime totals.")
    list.manageButton = button(content, "Ignored items", 470, 307, 147, function()
        list.manage = true
        list.ruleScroll:SetVerticalScroll(0)
        refresh()
    end)
    note(338, "Your ignored items never change guild standings or shared recaps.")
    divider(content, 365, 598)

    title(383, "Cached guild reports")
    local name = CreateFrame("EditBox", nil, content, "InputBoxTemplate")
    name:SetSize(213, 24)
    name:SetPoint("TOPLEFT", 242, -412)
    name:SetAutoFocus(false)
    name:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    label(content, "GameFontNormal", 25, 418, 206):SetText("Guildmate’s full name")
    local help = "Forget one cached guild report on this character. Future reports can replace it."
    local feedback = note(449, help)
    f.forget = button(content, "Forget report", 470, 412, 147, function()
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
        f.epicFeedback = nil
    end)
    divider(content, 476, 598)
    title(494, "Roll celebrations")
    f.personalCelebrations = check(520, "Show my roll celebrations", function(value)
        addon.setCelebrationDisplay(value == "on")
    end)
    f.personalSounds = check(554, "My celebration sounds", function(value)
        RollGodDB.celebrationSounds = value == "on"
    end)
    f.guildCelebrations = check(588, "Show guildmate roll celebrations", function(value)
        addon.setCelebrationDisplay(value == "on", true)
    end)
    f.guildSounds = check(622, "Guild celebration sounds", function(value)
        RollGodDB.guildCelebrationSounds = value == "on"
    end)
    divider(content, 662, 598)
    title(680, "Guild sync test")
    note(708, "Send the item ID of your next Need roll to your guild, regardless of rarity.")
    f.syncTestStatus = note(735, "")
    f.syncTest = button(content, "Help test guild sync", 427, 729, 190, function()
        f.syncTestFeedback = addon.toggleGuildSyncTest()
        refresh()
    end)
    local height = 771
    if addon.buildCelebrationPreviews then
        height = addon.buildCelebrationPreviews(f, content, label, button, divider, height)
    end
    scroll:setContentHeight(height)
    function f:update()
        self.icon:SetChecked(not RollGodDB.hideMinimap)
        self.sharing:SetChecked(RollGodDB.sharing ~= false)
        self.epicSharing:SetChecked(RollGodDB.shareEpicLoot ~= false)
        self.epicSharing:SetEnabled(RollGodDB.sharing ~= false)
        self.backfill:SetEnabled(RollGodDB.sharing ~= false and RollGodDB.shareEpicLoot ~= false)
        self.personalCelebrations:SetChecked(RollGodDB.celebrations ~= false)
        self.personalSounds:SetChecked(RollGodDB.celebrationSounds ~= false)
        self.status:SetText(self.epicFeedback or addon.syncCommand(""))
        self.guildCelebrations:SetChecked(RollGodDB.guildCelebrations ~= false)
        self.guildSounds:SetChecked(RollGodDB.guildCelebrationSounds ~= false)
        local armed = addon.guildSyncTestToken()
        self.syncTest:SetEnabled(RollGodDB.sharing ~= false)
        self.syncTest:SetText(armed and "Cancel test" or "Help test guild sync")
        self.syncTestStatus:SetText(armed and "Armed for one roll, for up to 24 hours."
            or self.syncTestFeedback or "Optional, one-time test. No die value is sent.")
    end
    return f
end

local function historyControls(list, label, button, divider, refresh)
    local bar = CreateFrame("Frame", nil, list)
    bar:SetAllPoints()
    bar.filters = {}
    function bar:set(key, value)
        self.filters[key] = value
        list.scroll:SetVerticalScroll(0)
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
    menu("kind", 189, 111, {{"All rolls"}, {"Need", "Need"}, {"Greed", "Greed"}, {"Manual", "Manual"}, {"Roll-off", "Roll-off"}})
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
        list.scroll:SetVerticalScroll(0)
        refresh()
    end)
    local note = label(bar,"GameFontHighlight",24,51,615)
    note:SetText("Only retained rolls are shown. Select a gold result to see the contest.")
    function bar:setGroup(group)
        note:SetShown(group ~= nil)
        self.reset:SetShown(not group)
        search:SetShown(not group)
        for _, menu in ipairs(menus) do menu:SetShown(not group) end
    end
    label(bar, "GameFontNormal", 24, 84, 250):SetText("Item / location")
    label(bar, "GameFontNormal", 288, 84, 64, "CENTER"):SetText("Choice")
    for _, column in ipairs({{"Roll", 396}, {"Result", 511}, {"Date", 639}}) do
        label(bar, "GameFontNormal", column[2]-70, 84, 70, "RIGHT"):SetText(column[1])
    end
    divider(bar, 103, 624)
    return bar
end

function addon.buildList(parent, panel, label, button, divider, currentPage, refresh)
    local list = panel(parent, 14, 93, 664, 406)
    local heading = label(list, "GameFontNormalLarge", 24, 17, 430)
    local hint = label(list, "GameFontHighlightSmall", 120, 371, 424, "CENTER")
    local show = CreateFrame("CheckButton", nil, list, "UICheckButtonTemplate")
    show:SetPoint("TOPLEFT", 508, -10)
    label(show, "GameFontHighlight", 30, 9, 118):SetText("Show ignored")
    show:SetScript("OnClick", function() list.scroll:SetVerticalScroll(0); refresh() end)
    list.showIgnored = show
    list.detail = breakdown(list, label)
    list.bar = historyControls(list, label, button, divider, refresh)
    list:SetScript("OnHide", function(self) self.selected = nil end)
    local function collapse()
        if not list.selected then list.group = nil end
        list.selected = nil
        refresh()
    end
    list.back = button(list, "Back to history", 503, 12, 140, collapse)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(self, delta)
        local scroll = self.settings:IsShown() and self.settings.scroll
            or self.manage and self.ruleScroll or self.selected and self.detail.scroll or self.scroll
        scroll:GetScript("OnMouseWheel")(scroll, delta)
    end)
    local function change(id)
        addon.filter(list.db, id, not addon.ignored(list.db, id))
        GameTooltip:Hide()
        refresh()
    end
    local function makeRow(parent)
        local b = CreateFrame("Button", nil, parent)
        b:SetSize(624, 30)
        b:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
        b.cells = {label(b, "GameFontHighlight", 4, 8, 262), label(b, "GameFontHighlight", 268, 8, 64, "CENTER"),
            label(b, "GameFontHighlight", 334, 8, 42, "RIGHT"), label(b, "GameFontHighlight", 381, 8, 110, "RIGHT"),
            label(b, "GameFontHighlightSmall", 495, 9, 124, "RIGHT")}
        addon.itemButton(b, function(self)
            if self.id and currentPage() == 5 then change(self.id) end
        end, function(self)
            if not self.hasDetails then return end
            GameTooltip:Hide()
            if list.selected then return collapse() end
            list.selected = self.row
            list.detail.scroll:SetVerticalScroll(0)
            refresh()
        end)
        return b
    end
    local function updateRow(b, row)
        b.row = row
        b:SetAlpha(1)
        local roll = addon.readRoll(list.record, row)
        local rollOff = list.rollOffs[row]
        local link = rollOff and rollOff.item or roll.item
        b.id = rollOff and rollOff.id or addon.itemID(link)
        b.hasDetails = roll.players ~= nil or rollOff ~= nil
        b.tip = describe(list.record, roll, b.id, rollOff)
        if b.hasDetails then
            b.tip = b.tip .. (list.selected and "\nClick to return to " .. (list.originLabel or "history") .. "." or "\nClick to see recorded rolls.")
        end
        local ignored = addon.ignored(list.db, b.id)
        if ignored then b:SetAlpha(.5) end
        if b.id and not list.origin then
            b.tip = b.tip .. (ignored and "\nRight-click to include this item." or "\nRight-click to ignore this item.")
        end
        local icon = addon.lootRollIcons[roll.kind]
        local choice = icon and ("|T%s:18:18|t"):format(icon) or roll.kind
        local result = results[roll.outcome] or (roll.kind == "Manual" and "" or "—")
        if rollOff then
            choice = rollOff.sr and rollOff.result == "win" and "SR" or "Roll-off"
            result = results[rollOff.result] or "—"
        end
        local cells = {link or roll.instance or roll.zone or "Manual roll", choice,
            roll.value > 0 and roll.value or "—", result, date("%b %d %H:%M", roll.at)}
        if b.hasDetails and not list.selected then b.cells[4]:SetTextColor(1, .82, .35)
        else b.cells[4]:SetTextColor(1, 1, 1) end
        cells[1] = addon.itemDisplay(b, link, b.id, 18) or cells[1]
        for j, cell in ipairs(b.cells) do cell:SetText(cells[j] or "") end
    end
    list.scroll, list.entries, list.scrollBar = addon.scrollRows(list.bar, 20, 110, 624, 240, 30, makeRow, updateRow)
    list.empty = label(list.bar, "GameFontHighlight", 24, 118, 600)
    list.summary = makeRow(list)
    list.summary:SetPoint("TOPLEFT", 20, -45)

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
    button(controls, "Back", 510, 0, 110, function() list.manage = false; refresh() end)
    local function makeRule(parent, width)
        local b = CreateFrame("Button", nil, parent)
        b:SetSize(width, 30)
        b:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
        b.item = label(b, "GameFontHighlight", 4, 8, 262)
        b.number = label(b, "GameFontHighlight", 268, 8, 64, "CENTER")
        b.source = label(b, "GameFontHighlight", 381, 8, 110, "RIGHT")
        b.action = button(b, "", 507, 3, 110, function() change(b.id) end)
        addon.itemButton(b)
        return b
    end
    local function updateRule(b, id)
        b.id = id
        b.item:SetText(addon.itemDisplay(b, nil, id, 18))
        b.number:SetText(id)
        b.source:SetText(addon.defaults[id] and "Default" or "Personal")
        b.action:SetText(addon.ignored(list.db, id) and "Include" or "Ignore")
    end
    list.ruleScroll, list.rules, list.ruleScrollBar = addon.scrollRows(controls, -2, 33, 624, 270, 30, makeRule, updateRule)

    function list:render(db, key, origin, now)
        local record = db.records[key]
        local journal = origin ~= nil or currentPage() == 5
        self.back:SetText(self.group and self.selected and "Back to rolls" or origin and "Back to " .. origin or "Back to history")
        if journal then self.manage = false end
        self.db, self.originLabel = db, origin
        local editing = self.manage == true
        local general = not journal and not editing
        settings:SetShown(general)
        controls:SetShown(editing)
        heading:SetShown(not general)
        local period = self.scope == "today" and "Today" or self.scope == "week" and "This Week" or "Last 30 days"
        heading:SetText(journal and "Personal rolls  •  " .. period or "Ignored items  •  Personal only")
        if general then settings:update() end
        local rollOffs = journal and (not origin or self.group or self.selected and self.selected.rollOff) and addon.historyRollOffs(db, key, now) or {}
        if journal then self.record, self.rollOffs = record, rollOffs end
        local rows = self.group and self.group.rows or origin and {self.selected} or journal and history(db, record, show:GetChecked(),
            self.bar.filters, addon.historySince(self.scope, now), rollOffs) or {}
        hint:SetText(journal and (#rows .. " entries  •  Gold results open details  •  Right-click to filter") or editing and "Default exclusions always apply to guild competition." or "")
        if self.group then
            heading:SetText(self.group.title)
            hint:SetText(#rows .. " entries  •  Gold results open details")
        end
        local selected, rollOff, partial
        if journal and self.selected then
            for _, row in ipairs(rows) do
                if row == self.selected then
                    local roll = addon.readRoll(record, row)
                    rollOff = rollOffs[row]
                    if rollOff then roll.players, partial = addon.rollOffPlayers(row, rollOff) end
                    -- An inferred match can disappear when a report expires.
                    if roll.players then selected = roll end
                    break
                end
            end
        end
        if not selected then self.selected = nil end
        self.detail:SetShown(selected ~= nil)
        self.back:SetShown(selected ~= nil or self.group ~= nil)
        show:SetShown(journal and not selected and not origin)
        self.bar:SetShown(journal and not selected)
        self.bar:setGroup(self.group)
        self.summary:SetShown(selected ~= nil)
        if selected then
            updateRow(self.summary, self.selected)
            local players = selected.players
            self.detail.scroll:render(players)
            local note = "— means no numeric roll"
            if rollOff then
                local title = rollOff.sr and "Soft reserve (SR)" or "Roll-off"
                heading:SetText(title .. "  •  " .. (results[rollOff.result] or "Award unknown"))
                note = partial and "Partial roll data" or "Gargul rolls"
            else
                heading:SetText(verdict(selected))
            end
            hint:SetText(("%d %s  •  %s"):format(#players, #players == 1 and "player" or "players", note))
        elseif journal then
            local filtered = self.scope ~= "all" or next(self.bar.filters)
            self.empty:SetShown(#rows == 0)
            self.empty:SetText(filtered and "No matching rolls." or "Nothing recorded yet.")
            self.scroll:render(rows)
        elseif editing then
            self.ruleScroll:render(rules(db))
        end
    end
    return list
end
