local _, addon = ...
local visitsPerPage, playersPerPage = 6, 5

local function duration(run, now)
    local minutes = math.floor(((run.ended or run.outside or now) - run.started) / 60)
    if minutes < 1 then return "< 1 min" end
    if minutes < 60 then return minutes .. " min" end
    return ("%dh %02dm"):format(math.floor(minutes / 60), minutes % 60)
end

local function hover(row)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(row.tip, 1, 1, 1, 1, true)
    GameTooltip:Show()
end

local function row(parent, x, y, w, h)
    local b = CreateFrame("Button", nil, parent)
    b:SetPoint("TOPLEFT", x, -y)
    b:SetSize(w, h)
    b:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
    b:SetScript("OnEnter", hover)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function showExtreme(card, h)
    card.value:SetText(h and h.value or "—")
    card.name:SetText(h and (h.names[1] .. (#h.names > 1 and " +" .. (#h.names-1) or "")) or "No loot rolls")
    card.tip = h and (h.label .. ": " .. h.value .. "\n" .. table.concat(h.names, ", ")) or nil
end

function addon.buildAdventures(parent, panel, label, button, divider, refresh)
    local view = CreateFrame("Frame", nil, parent)
    view:SetAllPoints()
    local journal = panel(view, 14, 93, 210, 406)
    label(journal, "GameFontNormalLarge", 15, 16, 185):SetText("Recent visits")
    divider(journal, 38, 196)
    view.visits = {}
    for i = 1, visitsPerPage do
        local b = row(journal, 8, 46 + (i-1)*51, 194, 49)
        b.glow = b:CreateTexture(nil, "BACKGROUND")
        b.glow:SetAllPoints()
        b.glow:SetTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
        b.glow:SetVertexColor(.81, .63, .34, .6)
        b.name = label(b, "GameFontHighlight", 8, 7, 178)
        b.date = label(b, "GameFontHighlightSmall", 8, 27, 178)
        b.date:SetTextColor(.87, .76, .59)
        b:SetScript("OnClick", function(self) view.selected = self.id; refresh() end)
        view.visits[i] = b
    end
    local function turn(delta)
        local run = view.runs[view.offset + delta * visitsPerPage + 1]
        if run then view.selected = run.id; refresh() end
    end
    local prev = button(journal, "Newer", 12, 365, 89, function() turn(-1) end)
    local nextPage = button(journal, "Older", 109, 365, 89, function() turn(1) end)
    view.older = nextPage
    journal:EnableMouseWheel(true)
    journal:SetScript("OnMouseWheel", function(_, delta) turn(delta > 0 and -1 or 1) end)
    view.empty = label(journal, "GameFontDisable", 15, 60, 180)
    view.empty:SetText("No visits recorded yet.")

    local welcome = panel(view, 228, 93, 450, 406)
    local map = welcome:CreateTexture(nil, "ARTWORK")
    map:SetTexture(134269)
    map:SetSize(64, 64)
    map:SetPoint("TOP", 0, -104)
    label(welcome, "GameFontNormalLarge", 10, 191, 430, "CENTER"):SetText("Your first adventure")
    label(welcome, "GameFontHighlight", 10, 223, 430, "CENTER"):SetText("Enter a dungeon or raid to start a recap.")
    label(welcome, "GameFontHighlightSmall", 10, 248, 430, "CENTER"):SetText("Visits are recorded automatically.")

    local header = panel(view, 228, 93, 450, 82)
    local art = header:CreateTexture(nil, "ARTWORK")
    art:SetSize(46, 46)
    art:SetPoint("LEFT", 17, 0)
    art:SetTexCoord(.07, .93, .07, .93)
    local frame = header:CreateTexture(nil, "OVERLAY")
    frame:SetAtlas("Professions-Slot-Frame")
    frame:SetSize(52, 52)
    frame:SetPoint("CENTER", art)
    view.title = label(header, "GameFontNormalLarge", 79, 12, 355)
    local detail = label(header, "GameFontHighlight", 79, 36, 355)
    local totals = label(header, "GameFontHighlightSmall", 79, 56, 355)
    totals:SetTextColor(.9, .78, .59)
    local function extreme(x, title, icon)
        local c = panel(view, x, 179, 223, 81)
        local img = c:CreateTexture(nil, "ARTWORK")
        img:SetSize(30, 30)
        img:SetPoint("LEFT", 12, 0)
        img:SetTexture(icon)
        label(c, "GameFontNormal", 52, 9, 160):SetText(title)
        c.value = label(c, "GameFontHighlightLarge", 52, 29, 160)
        c.name = label(c, "GameFontHighlight", 52, 54, 160)
        return c
    end
    view.high = extreme(228, "Highest roll", 135907)
    view.low = extreme(455, "Lowest roll", 136129)
    local roster = panel(view, 228, 264, 450, 157)
    local function columns(p, y, font)
        return {label(p, font, 9, y, 142), label(p, font, 153, y, 45, "RIGHT"),
            label(p, font, 201, y, 56, "RIGHT"), label(p, font, 260, y, 73, "RIGHT"),
            label(p, font, 337, y, 88, "RIGHT")}
    end
    local heading = CreateFrame("Frame", nil, roster)
    heading:SetSize(438, 24)
    heading:SetPoint("TOPLEFT", 6, 0)
    local titles = columns(heading, 12, "GameFontNormal")
    for i, t in ipairs({"Participants", "Rolls", "Avg", "Range", "Hot / Cold"}) do titles[i]:SetText(t) end
    divider(roster, 29, 430)
    view.players = {}
    for i = 1, playersPerPage do
        local b = row(roster, 6, 34 + (i-1)*23, 438, 23)
        b.cells = columns(b, 5, "GameFontHighlight")
        view.players[i] = b
    end
    local function scroll(delta)
        view.first = math.max(1, math.min(view.last, view.first + delta * playersPerPage))
        refresh()
    end
    local back = button(roster, "<", 91, 6, 24, function() scroll(-1) end)
    local more = button(roster, ">", 116, 6, 24, function() scroll(1) end)
    roster:EnableMouseWheel(true)
    roster:SetScript("OnMouseWheel", function(_, delta) scroll(delta > 0 and -1 or 1) end)
    view.more = more
    local personal = panel(view, 228, 425, 450, 74)
    label(personal, "GameFontNormal", 14, 10, 170):SetText("My loot highlights")
    local manual = label(personal, "GameFontHighlightSmall", 195, 11, 240, "RIGHT")
    local function highlight(y)
        local b = CreateFrame("Button", nil, personal)
        b:SetPoint("TOPLEFT", 14, -y)
        b:SetSize(420, 19)
        local text = label(b, "GameFontHighlight", 0, 0, 420)
        addon.itemButton(b)
        function b:display(roll, empty)
            local item = addon.itemDisplay(self, roll and roll.item, roll and (roll.id or addon.itemID(roll.item)), 15)
            text:SetText(roll and (roll.value .. "  " .. roll.kind .. "   " .. (item or "")) or empty)
        end
        return b
    end
    view.best, view.worst = highlight(30), highlight(49)

    function view:render(key, now, visits, db)
        local runs, index = {}, 1
        for _, run in ipairs(visits or {}) do
            if run.key == key then
                runs[#runs+1] = run
                if run.id == self.selected then index = #runs end
            end
        end
        self.runs = runs
        self.offset = math.floor((index-1)/visitsPerPage)*visitsPerPage
        local run = runs[index]
        if index == 1 then self.selected = nil end -- follow newest unless browsing older visits
        prev:SetShown(self.offset > 0)
        nextPage:SetShown(self.offset + visitsPerPage < #runs)
        for i, b in ipairs(self.visits) do
            local r = runs[self.offset+i]
            b:SetShown(r ~= nil)
            if r then
                b.id = r.id
                b.name:SetText(r.name)
                local state = r.ended and duration(r, now) or (r.outside and "Outside" or "Active")
                b.date:SetText(date("%b %d  %H:%M", r.started) .. "  •  " .. state)
                b.glow:SetShown(r == run)
                b.tip = r.name .. "\n" .. date("%b %d, %Y  %H:%M", r.started) .. "  •  " .. state
            end
        end
        self.empty:SetShown(not run)
        welcome:SetShown(not run)
        header:SetShown(run ~= nil)
        self.high:SetShown(run ~= nil)
        self.low:SetShown(run ~= nil)
        roster:SetShown(run ~= nil)
        personal:SetShown(run ~= nil)
        if self.current ~= run then
            self.first = 1
            self.current = run
        end
        if not run then return end
        art:SetTexture(run.kind == "raid" and 132768 or 134269)
        local players, names, highlights = addon.runBreakdown(run)
        local count, awards = 0, {}
        for _, name in ipairs(names) do count = count + players[name].count end
        for _, h in ipairs(highlights) do awards[h.field] = h end
        self.title:SetText(run.name)
        local kind = run.kind == "raid" and "Raid" or "Dungeon"
        detail:SetText(kind .. "  •  " .. date("%b %d  %H:%M", run.started) .. "  •  " .. duration(run, now))
        totals:SetText(("%d reporting  •  %d loot rolls"):format(#names, count))
        header.tip = run.name .. "  " .. (run.difficulty or "") .. "\nLast reported Need and Greed rolls only."
        showExtreme(self.high, awards.high)
        showExtreme(self.low, awards.low)
        self.last = math.floor((#names-1)/playersPerPage)*playersPerPage + 1
        self.first = math.min(self.first, self.last)
        titles[1]:SetText(#names > playersPerPage and ("%d–%d of %d"):format(self.first, math.min(self.first+playersPerPage-1, #names), #names) or "Participants")
        back:SetShown(#names > playersPerPage)
        more:SetShown(#names > playersPerPage)
        back:SetEnabled(self.first > 1)
        more:SetEnabled(self.first < self.last)
        for i, b in ipairs(self.players) do
            local name = names[self.first+i-1]
            b:SetShown(name ~= nil)
            if name then
                local s = players[name]
                local cells = {name, s.count, s.average and ("%.1f"):format(s.average) or "—",
                    s.average and s.low .. "–" .. s.high or "—", s.average and s.hot .. " / " .. s.cold or "—"}
                for j, cell in ipairs(b.cells) do cell:SetText(cells[j]) end
                b.tip = ("%s\nNeed: %d    Greed: %d\nNatural 100s: %d    Natural 1s: %d\nLongest streak above 75: %d\nLongest streak below 25: %d")
                    :format(name, s.needs, s.greeds, s.hundreds, s.ones, s.hot, s.cold)
            end
        end
        local m = run.totals.Manual
        manual:SetText(m and ("Manual: %d rolls, %.1f avg"):format(m.count, m.sum/m.count) or "")
        local _, high, low = addon.personalRun(db, run)
        view.best:display(high, "No personal loot rolls this visit.")
        view.worst:display(low and low.value ~= high.value and low, "")
    end
    return view
end
