local _, addon = ...
local kinds = {"Loot", "Need", "Greed", "Manual"}
local descriptions = {
    Loot = "Need and Greed combined", Need = "Need rolls only",
    Greed = "Greed rolls only", Manual = "Standard 1–100 rolls only",
}

local function standing(rows)
    for _, row in ipairs(rows) do
        if row.isPlayer and row.rank then return "Guild rank #" .. row.rank end
    end
end

local function hover(bin)
    GameTooltip:SetOwner(bin, "ANCHOR_RIGHT")
    GameTooltip:SetText(bin.range)
    GameTooltip:AddLine(("%d of %d rolls (%.1f%%)"):format(bin.count, bin.total, 100 * bin.count / bin.total), 1, 1, 1)
    GameTooltip:Show()
end

local function buildChart(p, label)
    p.title = label(p, "GameFontNormalLarge", 19, 16, 300)
    p.expected = label(p, "GameFontHighlight", 300, 19, 340, "RIGHT")
    p.empty = label(p, "GameFontDisable", 12, 100, 640, "CENTER")
    p.bins = {}
    for i = 1, 10 do
        local b = CreateFrame("Frame", nil, p)
        b:SetSize(62, 163)
        b:SetPoint("TOPLEFT", 22 + (i-1)*62, -40)
        b.range = (10*i-9) .. "–" .. (10*i)
        label(b, "GameFontHighlightSmall", 0, 148, 62, "CENTER"):SetText(b.range)
        b.bar = b:CreateTexture(nil, "ARTWORK")
        b.bar:SetPoint("BOTTOM", 0, 28)
        b.bar:SetWidth(39)
        b.bar:SetColorTexture(1, 1, 1)
        b.bar:SetGradient("VERTICAL", CreateColor(.39, .25, .12), CreateColor(.81, .63, .34))
        b.rim = CreateFrame("Frame", nil, b, "BackdropTemplate")
        b.rim:SetPoint("TOPLEFT", b.bar, -3, 3)
        b.rim:SetPoint("BOTTOMRIGHT", b.bar, 3, -3)
        b.rim:SetBackdrop({edgeFile = "Interface/Tooltips/UI-Tooltip-Border", edgeSize = 10})
        b.rim:SetBackdropBorderColor(.73, .53, .3)
        b.value = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        b:SetScript("OnEnter", hover)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        p.bins[i] = b
    end
    -- Leave room below the bar rims for the Professions recipe divider.
    local baseline = p:CreateTexture(nil, "ARTWORK")
    baseline:SetAtlas("RecipeList-Divider")
    baseline:SetSize(640, 5)
    baseline:SetPoint("CENTER", p, "TOP", 0, -181)
    baseline:SetVertexColor(.94, .72, .5, .82)
    p.marker = p:CreateTexture(nil, "ARTWORK")
    p.marker:SetAtlas("perks-divider")
    p.marker:SetSize(640, 3)
    p.marker:SetVertexColor(.68, .87, .96, .72)
    p.expected:SetTextColor(.68, .87, .96)
end

local function drawChart(p, kind, s, rows)
    local rank = kind == "Loot" and standing(rows)
    p.title:SetText(kind .. " roll distribution" .. (rank and "  •  " .. rank or ""))
    p.empty:SetShown(not s)
    p.empty:SetText("No " .. kind:lower() .. " rolls this period.")
    p.expected:SetText(s and ("Expected per range: %.1f"):format(s.count / 10) or "")
    -- Use one zero-based scale for all ten bins and the uniform expectation.
    local scale = s and 112 / math.max(unpack(s.bins)) or 0
    local expected = s and scale * s.count / 10 or 0
    p.marker:SetShown(s ~= nil)
    p.marker:SetPoint("CENTER", p, "TOP", 0, -175 + expected)
    for i, b in ipairs(p.bins) do
        b.count, b.total = s and s.bins[i] or 0, s and s.count or 0
        local height = b.count * scale
        b.bar:SetShown(b.count > 0)
        if b.count > 0 then b.bar:SetHeight(height) end
        -- Two 10px corners need 14px of fill plus the 3px overhang on each end.
        b.rim:SetShown(height >= 14)
        -- Keep the reference line from cutting through counts above short bars.
        local lift = expected > height and expected - height < 16 and expected or height
        b.value:SetPoint("BOTTOM", 0, 31 + lift)
        b.value:SetText(s and b.count or "")
        b:EnableMouse(s ~= nil)
        if GameTooltip:GetOwner() == b then
            if s then hover(b) else GameTooltip:Hide() end
        end
    end
end

local function periodLabel(scope)
    return scope == "all" and "Last 30 days" or scope == "today" and "Today" or "This Week"
end

local function storyItem(b, row, tip)
    b.row = row and row[13] and row or nil
    b.tip = tip
    if b.row then b.tip = tip .. "\nClick for contest details." end
end

local function buildCompetition(parent, panel, label, divider, openContest, refresh)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints()
    local rate = panel(f, 14, 93, 220, 121)
    rate.tip = "Wins divided by contested wins and losses. Unknown outcomes, uncontested wins and priority losses are excluded."
    label(rate, "GameFontNormalLarge", 5, 16, 210, "CENTER"):SetText("Contested win rate")
    f.rate = label(rate, "GameFontHighlightHuge", 5, 45, 210, "CENTER")
    f.rate:SetTextColor(1, .82, .35)
    f.count = label(rate, "GameFontHighlight", 5, 86, 210, "CENTER")
    local totals = panel(f, 238, 93, 440, 121)
    local function total(key, title, x, y)
        label(totals, "GameFontNormal", x, y, 143):SetText(title)
        f[key] = label(totals, "GameFontHighlightLarge", x+143, y-2, 48, "RIGHT")
    end
    total("win", "Contested wins", 18, 24)
    total("loss", "Contested losses", 230, 24)
    divider(totals, 57, 412)
    total("solo", "Uncontested wins", 18, 81)
    total("priority", "Lost to Need", 230, 81)
    totals.tip = "Lost to Need counts Greed choices blocked by Need before a numeric roll."

    local highlights = panel(f, 14, 218, 664, 281)
    label(highlights, "GameFontNormalLarge", 21, 17, 300):SetText("Competition highlights")
    f.period = label(highlights, "GameFontHighlightSmall", 294, 19, 205, "RIGHT")
    local filter = CreateFrame("DropdownButton", nil, highlights, "WowStyle1DropdownTemplate")
    filter:SetPoint("TOPRIGHT", -20, -11)
    filter:SetWidth(132)
    filter:SetupMenu(function(_, root)
        for _, option in ipairs({{"All rolls"}, {"Need", "Need"}, {"Greed", "Greed"}}) do
            root:CreateRadio(option[1], function() return f.kind == option[2] end,
                function() f.kind = option[2]; refresh() end)
        end
    end)
    divider(highlights, 44, 626)
    local function story(key, title, y)
        label(highlights, "GameFontNormal", 22, y+10, 141):SetText(title)
        local b = CreateFrame("Button", nil, highlights)
        b:SetPoint("TOPLEFT", 164, -y)
        b:SetSize(298, 36)
        addon.itemButton(b, nil, openContest)
        b.item = label(b, "GameFontHighlight", 0, 7, 251)
        b.kind = label(b, "GameFontHighlightSmall", 251, 11, 47, "RIGHT")
        b.score = label(highlights, "GameFontHighlight", 465, y+10, 100, "RIGHT")
        b.margin = label(highlights, "GameFontNormal", 570, y+10, 71, "RIGHT")
        function b:update(entry)
            local roll = entry and entry.roll
            local link = roll and roll.item
            local display = addon.itemDisplay(self, link, addon.itemID(link), 22)
            self.item:SetText(display or (roll and "Loot" or "—"))
            self.kind:SetText(roll and roll.kind or "")
            self.score:SetText(roll and (roll.value .. " vs " .. (key == "close" and roll.winning or roll.runner)) or "")
            self.margin:SetText(entry and (entry.gap == 0 and "Tie" or (key == "close" and "−" or "+") .. entry.gap) or "")
            if not entry or entry.gap == 0 then self.margin:SetTextColor(1, .82, .35)
            elseif key == "close" then self.margin:SetTextColor(.94, .54, .48)
            else self.margin:SetTextColor(.57, .83, .52) end
            storyItem(self, entry and entry.row, roll and (roll.kind .. "  •  " .. date("%b %d %H:%M", roll.at)))
        end
        f[key] = b
    end
    story("close", "Closest defeat", 54)
    story("narrow", "Narrowest win", 96)
    story("wide", "Biggest win", 138)
    divider(highlights, 186, 626)
    label(highlights, "GameFontNormal", 22, 204, 230):SetText("Tied for first")
    label(highlights, "GameFontNormal", 271, 204, 364):SetText("Most losses to")
    f.ties = label(highlights, "GameFontHighlightLarge", 22, 231, 234)
    f.rival = label(highlights, "GameFontHighlightLarge", 271, 231, 365)
    function f:render(s, scope)
        self.rate:SetText(s.count > 0 and ("%.1f%%"):format(100*s.win/s.count) or "—")
        self.count:SetText("Need + Greed  •  " .. s.count .. (s.count == 1 and " contest" or " contests"))
        for _, key in ipairs({"win", "loss", "solo", "priority"}) do self[key]:SetText(s[key]) end
        self.period:SetText(periodLabel(scope))
        for _, key in ipairs({"close", "narrow", "wide"}) do self[key]:update(s[key]) end
        self.ties:SetText(("%d won  •  %d lost"):format(s.tiesWon, s.tiesLost))
        local names = table.concat(s.rivals, ", ")
        self.rival:SetText(s.most > 0 and ((#s.rivals > 1 and (#s.rivals .. " players") or names)
            .. "  •  " .. s.most .. (#s.rivals > 1 and " each" or "")) or "—")
        highlights.tip = #s.rivals > 1 and ("Shared by " .. names) or nil
    end
    return f
end

local function buildLoot(parent, panel, label, divider, openContest)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints()
    local tablePanel = panel(f, 14, 93, 664, 202)
    tablePanel.tip = "Rolls and averages include all numeric Need and Greed rolls. Wins and win rate use only confirmed contested results."
    local function columns(parent, y, font)
        local cells = {label(parent, font, 22, y, 150)}
        for i, x in ipairs({238, 336, 445, 532, 640}) do
            cells[i+1] = label(parent, font, x-90, y, 90, "RIGHT")
        end
        return cells
    end
    local header = columns(tablePanel, 18, "GameFontNormal")
    for i, title in ipairs({"Item quality", "Rolls", "Average", "Contests", "Wins", "Win rate"}) do
        header[i]:SetText(title)
    end
    divider(tablePanel, 40, 624)
    f.rows = {}
    local qualities = {0, 1, 2, 3, 4, 5, 6, 7, 8, "unknown"}
    for _, quality in ipairs(qualities) do
        local row = CreateFrame("Frame", nil, tablePanel)
        row:SetSize(664, 15)
        local cells = columns(row, 0, "GameFontHighlight")
        cells.row = row
        local color = ITEM_QUALITY_COLORS[quality]
        local name = _G["ITEM_QUALITY" .. quality .. "_DESC"]
        cells[1]:SetText(color and name and (color.hex .. name .. "|r") or "Unknown")
        f.rows[quality] = cells
    end
    local stories = panel(f, 14, 299, 664, 200)
    label(stories, "GameFontNormalLarge", 22, 16, 300):SetText("Loot stories")
    f.period = label(stories, "GameFontHighlightSmall", 340, 20, 300, "RIGHT")
    divider(stories, 43, 624)
    local function story(key, title, y, unit, empty, help)
        label(stories, "GameFontNormal", 22, y+10, 143):SetText(title)
        local b = CreateFrame("Button", nil, stories)
        b:SetSize(474, 36)
        b:SetPoint("TOPLEFT", 166, -y)
        addon.itemButton(b, nil, openContest)
        b.item = label(b, "GameFontHighlight", 0, 7, 333)
        b.count = label(b, "GameFontHighlight", 335, 10, 139, "RIGHT")
        function b:update(record, entry)
            local row = entry and entry.row
            local link = row and addon.rowItem(record, row)
            local display = addon.itemDisplay(self, link, addon.itemID(link), 22)
            self.item:SetText(display or empty)
            self.item:SetAlpha(display and 1 or .58)
            self.count:SetText(entry and (entry.count .. " " .. unit .. (entry.count == 1 and "" or key == "chasing" and "es" or "s")) or "")
            storyItem(self, row, help)
        end
        f[key] = b
    end
    story("most", "Most contested", 55, "contest", "No repeated contests.",
        "At least two contested Need or Greed rolls for the same item.")
    story("chasing", "Still chasing", 102, "Need loss", "No repeated Need losses.",
        "At least two contested Need losses with no win or unresolved roll. Winning on Greed ends the chase.")
    story("finally", "Finally yours", 149, "Need attempt", "No comeback wins yet.",
        "A contested Need win after one or more Need losses. Greed losses do not count.")
    function f:render(record, s, scope)
        local visible = 0
        for _, key in ipairs(qualities) do
            local show = key == 2 or key == 3 or key == 4 or s.qualities[key] ~= nil
            self.rows[key].row:SetShown(show)
            if show then visible = visible + 1 end
        end
        local step, index = 150 / visible, 0
        for _, key in ipairs(qualities) do
            local cells, q = self.rows[key], s.qualities[key]
            if cells.row:IsShown() then
                cells.row:SetPoint("TOPLEFT", 0, -36 - step*(index + .5))
                index = index + 1
            end
            cells[2]:SetText(q and q.count or "—")
            cells[3]:SetText(q and ("%.1f"):format(q.sum/q.count) or "—")
            cells[4]:SetText(q and q.contests or "—")
            cells[5]:SetText(q and q.wins or "—")
            cells[6]:SetText(q and q.contests > 0 and ("%.1f%%"):format(100*q.wins/q.contests) or "—")
        end
        self.period:SetText(periodLabel(scope))
        for _, key in ipairs({"most", "chasing", "finally"}) do self[key]:update(record, s[key]) end
    end
    return f
end

function addon.buildLuck(parent, panel, label, divider, refresh, openContest)
    local view = CreateFrame("Frame", nil, parent)
    view:SetAllPoints()
    local distribution = CreateFrame("Frame", nil, view)
    distribution:SetAllPoints()
    view.competition = buildCompetition(view, panel, label, divider, openContest, refresh)
    view.loot = buildLoot(view, panel, label, divider, openContest)
    local function tab(title, x, width)
        local b = CreateFrame("Button", nil, view)
        b:SetSize(width, 30)
        b:SetPoint("TOPLEFT", x, -44)
        b:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
        local text = label(b, "GameFontHighlight", 0, 8, width, "CENTER")
        local line = b:CreateTexture(nil, "ARTWORK")
        line:SetAtlas("RecipeList-Divider")
        line:SetPoint("BOTTOM", 0, 0)
        line:SetSize(width, 5)
        text:SetText(title)
        function b:update()
            local active = view.section == title
            line:SetShown(active)
            if active then text:SetTextColor(1, .82, .35) else text:SetTextColor(1, 1, 1) end
        end
        b:SetScript("OnClick", function() view.section = title; refresh() end)
        return b
    end
    view.section = "Distribution"
    view.distributionTab = tab("Distribution", 124, 101)
    view.competitionTab = tab("Competition", 227, 105)
    view.lootTab = tab("Loot", 334, 61)
    view.cards = {}
    for i, kind in ipairs(kinds) do
        local card = panel(distribution, 14 + (i-1)*167, 93, 163, 91)
        card.tip = descriptions[kind] .. "\nAverage of all matching rolls in this period."
        label(card, "GameFontNormal", 4, 12, 155, "CENTER"):SetText(kind)
        card.average = label(card, "GameFontHighlightHuge", 4, 32, 155, "CENTER")
        card.count = label(card, "GameFontHighlightSmall", 4, 64, 155, "CENTER")
        card.select = CreateFrame("Button", nil, card)
        card.select:SetAllPoints()
        card.select:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
        card.select:SetScript("OnClick", function() view.selected = kind; refresh() end)
        card.select:SetScript("OnEnter", function() card:GetScript("OnEnter")(card) end)
        card.select:SetScript("OnLeave", function() GameTooltip:Hide() end)
        view.cards[kind] = card
    end
    view.chart = panel(distribution, 14, 188, 664, 213)
    buildChart(view.chart, label)
    local function record(index, title, icon)
        local p = panel(distribution, 14 + (index-1)*223, 405, 218, 94)
        local art = p:CreateTexture(nil, "ARTWORK")
        art:SetSize(36, 36)
        art:SetPoint("LEFT", 17, 0)
        art:SetTexture(icon)
        label(p, "GameFontNormal", 65, 14, 148):SetText(title)
        p.value = label(p, "GameFontHighlightLarge", 65, 36, 148)
        p.note = label(p, "GameFontHighlightSmall", 65, 62, 148)
        return p
    end
    view.range = record(1, "Roll range", 237285)
    view.hot = record(2, "Best hot streak", 135805)
    view.cold = record(3, "Longest cold streak", 135846)
    view.hot.note:SetText("In a row above 75")
    view.cold.note:SetText("In a row below 25")
    function view:render(stats, rows, db, record, scope, now)
        distribution:SetShown(self.section == "Distribution")
        self.competition:SetShown(self.section == "Competition")
        self.loot:SetShown(self.section == "Loot")
        self.distributionTab:update()
        self.competitionTab:update()
        self.lootTab:update()
        if self.section == "Loot" then
            self.loot:render(record, addon.lootStats(db, record, scope, now), scope)
            return
        elseif self.section == "Competition" then
            self.competition:render(addon.contestStats(db, record, scope, now, self.competition.kind), scope)
            return
        end
        local kind = self.selected or (not stats.Loot and stats.Manual and "Manual" or "Loot")
        for name, card in pairs(self.cards) do
            local data = stats[name]
            local count = data and data.count or 0
            card.average:SetText(data and ("%.1f"):format(data.sum / count) or "—")
            card.count:SetText(data and ("Average  •  " .. count .. (count == 1 and " roll" or " rolls")) or "No rolls")
            if name == kind then
                card:SetBackdropBorderColor(1, .85, .27)
                card.average:SetTextColor(1, .82, 0)
            else
                card:SetBackdropBorderColor(.65, .46, .26)
                card.average:SetTextColor(1, 1, 1)
            end
        end
        local s = stats[kind]
        drawChart(self.chart, kind, s, rows)
        self.range.value:SetText(s and s.min and (s.min .. " – " .. s.max) or "—")
        self.range.note:SetText(s and ("1s: %d    100s: %d"):format(s.ones, s.hundreds) or "Lowest to highest")
        self.hot.value:SetText(s and s.bestHot or "—")
        self.cold.value:SetText(s and s.bestCold or "—")
    end
    return view
end
