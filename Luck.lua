local _, addon = ...
local kinds = {"Loot", "Need", "Greed", "Manual"}
local descriptions = {
    Loot = "Need and Greed combined", Need = "Need rolls only",
    Greed = "Greed rolls only", Manual = "Standard 1–100 rolls only",
}

local function standing(rows)
    local rank
    for i, row in ipairs(rows) do
        if not row.qualified then break end
        if i == 1 or row.score ~= rows[i-1].score then rank = i end
        if row.isPlayer then return "Guild rank #" .. rank end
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
        b.bar:SetGradient("VERTICAL", CreateColor(.49, .26, .055), CreateColor(.98, .72, .24))
        b.rim = CreateFrame("Frame", nil, b, "BackdropTemplate")
        b.rim:SetPoint("TOPLEFT", b.bar, -3, 3)
        b.rim:SetPoint("BOTTOMRIGHT", b.bar, 3, -3)
        b.rim:SetBackdrop({edgeFile = "Interface/Tooltips/UI-Tooltip-Border", edgeSize = 10})
        b.rim:SetBackdropBorderColor(.85, .58, .25)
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

function addon.buildLuck(parent, panel, label, refresh)
    local view = CreateFrame("Frame", nil, parent)
    view:SetAllPoints()
    view.cards = {}
    for i, kind in ipairs(kinds) do
        local card = panel(view, 14 + (i-1)*167, 93, 163, 91)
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
    view.chart = panel(view, 14, 188, 664, 213)
    buildChart(view.chart, label)
    local function record(index, title, icon)
        local p = panel(view, 14 + (index-1)*223, 405, 218, 94)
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
    function view:render(stats, rows)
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
        self.range.value:SetText(s and (s.min .. " – " .. s.max) or "—")
        self.range.note:SetText(s and ("1s: %d    100s: %d"):format(s.ones, s.hundreds) or "Lowest to highest")
        self.hot.value:SetText(s and s.bestHot or "—")
        self.cold.value:SetText(s and s.bestCold or "—")
    end
    return view
end
