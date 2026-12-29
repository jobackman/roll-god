local _, addon = ...
local kinds = {"All", "Need", "Greed", "Roll-off", "Manual"}
local descriptions = {
    All = "Need, Greed and manual dice, counted once each.", Need = "Need rolls only.",
    Greed = "Greed rolls only.", Manual = "All standard 1–100 rolls, including roll-offs.",
    ["Roll-off"] = "Manual dice linked to items, including raid chat labels. Not all have confirmed awards.",
}

local function hover(bin)
    GameTooltip:SetOwner(bin, "ANCHOR_RIGHT")
    GameTooltip:SetText(bin.range)
    GameTooltip:AddLine(("%d of %d rolls (%.1f%%)"):format(bin.count, bin.total, 100 * bin.count / bin.total), 1, 1, 1)
    GameTooltip:Show()
end

local function buildChart(p, label)
    p.title = label(p, "GameFontNormalLarge", 19, 12, 300)
    p.percent = label(p, "GameFontHighlight", 19, 34, 625)
    p.percent:SetTextColor(.93,.79,.53)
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

local function drawChart(p, kind, s)
    p.title:SetText(kind == "All" and "All rolls" or kind .. " roll distribution")
    p.empty:SetShown(not s)
    p.empty:SetText(kind == "All" and "No rolls this period." or "No " .. kind:lower() .. " rolls this period.")
    if s then
        local pct = addon.luckPercent(s.count, s.sum)
        local text = pct < .1 and "under 0.1%" or pct > 99.9 and "over 99.9%" or ("about %.1f%%"):format(pct)
        p.percent:SetText("Your average beats " .. text .. " of random sets of " .. s.count .. (s.count == 1 and " roll." or " rolls."))
    else p.percent:SetText("") end
    p.expected:SetText(s and ("Expected per range: %.1f"):format(s.count / 10) or "")
    -- Use one zero-based scale for all ten bins and the uniform expectation.
    local scale = s and 100 / math.max(unpack(s.bins)) or 0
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

local function rate(w, n)
    return n > 0 and ("%.1f%%"):format(100*w/n) or "—"
end

local function buildOdds(parent, panel, label, divider, openContest, refresh)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints()
    f.cards, f.groups, f.stories = {}, {}, {}
    for i, title in ipairs({"Actual wins","Expected wins","Luck surplus"}) do
        local p = panel(f, 14+(i-1)*223, 93, 218, 86)
        label(p,"GameFontNormal",5,11,208,"CENTER"):SetText(title)
        p.value = label(p,"GameFontHighlightHuge",5,29,208,"CENTER")
        p.note = label(p,"GameFontHighlightSmall",5,60,208,"CENTER")
        p.tip = "Only confirmed contests with comparable dice and a known field. Each of N rollers has a 1/N chance. Expected wins add those chances together."
        f.cards[i] = p
    end
    local tablePanel = panel(f,14,183,664,164)
    label(tablePanel,"GameFontNormalLarge",20,12,300):SetText("Wins by field size")
    local filter = CreateFrame("DropdownButton",nil,tablePanel,"WowStyle1DropdownTemplate")
    filter:SetPoint("TOPRIGHT",-18,-6)
    filter:SetWidth(135)
    filter:SetupMenu(function(_,root)
        for _, name in ipairs({"All rolls","Need","Greed","Roll-off"}) do
            local kind = name ~= "All rolls" and name or nil
            root:CreateRadio(name,function() return f.kind == kind end,function() f.kind = kind; refresh() end)
        end
    end)
    local function columns(y,font)
        local cells = {label(tablePanel,font,21,y,135)}
        for i,x in ipairs({238,350,490,641}) do cells[i+1] = label(tablePanel,font,x-110,y,110,"RIGHT") end
        return cells
    end
    local header = columns(40,"GameFontNormal")
    for i,t in ipairs({"Opponents","Contests","Wins","Win rate","Expected rate"}) do header[i]:SetText(t) end
    divider(tablePanel,58,626)
    for i=1,4 do
        local cells = columns(44+i*22,"GameFontHighlight")
        cells[1]:SetText(i == 4 and "4+" or i)
        f.groups[i] = cells
    end
    local p = panel(f,14,351,664,148)
    label(p,"GameFontNormalLarge",20,12,300):SetText("Memorable rolls")
    f.period = label(p,"GameFontHighlightSmall",350,16,291,"RIGHT")
    divider(p,35,626)
    f.empty = label(p,"GameFontDisable",20,79,624,"CENTER")
    for i=1,3 do
        local b = CreateFrame("Button",nil,p)
        b:SetSize(628,34)
        b:SetPoint("TOPLEFT",18,-41-(i-1)*34)
        b:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
        addon.itemButton(b,nil,openContest)
        b.title = label(b,"GameFontNormal",3,10,140)
        b.item = label(b,"GameFontHighlight",144,6,252)
        b.kind = label(b,"GameFontHighlightSmall",398,11,65,"RIGHT")
        b.score = label(b,"GameFontHighlight",465,10,94,"RIGHT")
        b.result = label(b,"GameFontHighlight",561,10,62,"RIGHT")
        f.stories[i] = b
    end
    function f:render(s,scope)
        local t = s.total
        local n, delta = t.contests, t.wins-t.sum
        self.cards[1].value:SetText(n > 0 and t.wins or "—")
        self.cards[1].note:SetText(n .. (n == 1 and " eligible contest" or " eligible contests"))
        self.cards[2].value:SetText(n > 0 and ("%.1f"):format(t.sum) or "—")
        self.cards[2].note:SetText("Based on field size")
        local surplus = self.cards[3]
        if math.abs(delta) < .05 then delta = 0 end
        surplus.value:SetText(n > 0 and (delta == 0 and "0.0" or ("%+.1f"):format(delta)) or "—")
        surplus.value:SetTextColor(delta < 0 and 1 or .64,delta < 0 and .54 or .9,.56)
        surplus.note:SetText(delta > 0 and "Above expected" or delta < 0 and "Below expected" or "Actual minus expected")
        for i,cells in ipairs(self.groups) do
            local g = s.groups[i]
            cells[2]:SetText(g and g.contests or "—")
            cells[3]:SetText(g and g.wins or "—")
            cells[4]:SetText(g and rate(g.wins,g.contests) or "—")
            cells[5]:SetText(g and rate(g.sum,g.contests) or "—")
        end
        self.period:SetText(periodLabel(scope))
        self.empty:SetText(n == 0 and "No eligible contests yet." or "No standout rolls in this period.")
        self.empty:SetShown(#s.highlights == 0)
        for i,b in ipairs(self.stories) do
            local entry = s.highlights[i]
            b:SetShown(entry ~= nil)
            b.row = entry and entry.row
            if entry then
                local link = entry.link
                local item = addon.itemDisplay(b,link,addon.itemID(link),22)
                b.item:SetText(entry.player or item or "Loot")
                b.title:SetText(entry.title)
                b.kind:SetText(entry.kind)
                b.score:SetText(entry.detail)
                b.result:SetText(entry.won and "|cff9fe08bWon|r" or "|cffff9485Lost|r")
                b.tip = date("%b %d %H:%M", b.row[1])
                if entry.player then b.tip = entry.player .. "’s head-to-head record against you.\n" .. b.tip end
                if not b.row[13] and not b.row.rollOff then b.row = nil end
            end
        end
    end
    return f
end

local function buildLoot(parent,panel,label,divider,openContest)
    local f = CreateFrame("Frame",nil,parent)
    f:SetAllPoints()
    local qualities = {0,1,2,3,4,5,6,7,8,"unknown"}
    local types = {"Need","Greed","Roll-off"}
    local function grid(y,height,title,keys)
        local p = panel(f,14,y,664,height)
        p.tip = "Averages include numeric rolls. Win rates use confirmed contested outcomes only. Older totals may lack per-type results."
        local function columns(parent,y,font)
            local cells = {label(parent,font,22,y,142)}
            for i,x in ipairs({238,336,445,532,640}) do cells[i+1] = label(parent,font,x-88,y,88,"RIGHT") end
            return cells
        end
        local header = columns(p,15,"GameFontNormal")
        for i,t in ipairs({title,"Rolls","Average","Contests","Wins","Win rate"}) do header[i]:SetText(t) end
        divider(p,36,624)
        local rows = {}
        for _,key in ipairs(keys) do
            local row = CreateFrame("Button",nil,p)
            row:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
            local cells = columns(row,0,"GameFontHighlight")
            cells.row = row
            local color = ITEM_QUALITY_COLORS[key]
            local name = _G["ITEM_QUALITY"..key.."_DESC"]
            row.key = key
            row.title = color and name or (key == "unknown" and "Unknown" or tostring(key))
            cells[1]:SetText(color and name and color.hex..name.."|r" or row.title)
            row:SetScript("OnClick",function(self) if self.entries then openContest(self) end end)
            row:SetScript("OnEnter",function(self)
                GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
                GameTooltip:SetText(self.title)
                GameTooltip:AddLine(p.tip,1,1,1,true)
                GameTooltip:AddLine(self.entries and "Click for retained roll details." or "No retained details.",1,.82,.35)
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave",function() GameTooltip:Hide() end)
            rows[key] = cells
        end
        local function update(data,entries)
            local visible = 0
            for _,key in ipairs(keys) do
                local show = keys == types or key == 2 or key == 3 or key == 4 or data[key] ~= nil
                rows[key].row:SetShown(show)
                if show then visible = visible+1 end
            end
            local step, index = (height-50)/visible,0
            for _,key in ipairs(keys) do
                local cells,q = rows[key],data[key]
                local row = cells.row
                row.entries = entries[key]
                if row:IsShown() then
                    row:SetSize(664,step)
                    row:SetPoint("TOPLEFT",0,-41-step*index)
                    for _,cell in ipairs(cells) do
                        local _,_,_,x = cell:GetPoint()
                        cell:SetPoint("TOPLEFT",x,7-step/2)
                    end
                    index = index+1
                end
                cells[2]:SetText(q and q.count or "—")
                cells[3]:SetText(q and ("%.1f"):format(q.sum/q.count) or "—")
                cells[4]:SetText(q and q.contests or "—")
                cells[5]:SetText(q and q.wins or "—")
                cells[6]:SetText(q and rate(q.wins,q.contests) or "—")
            end
        end
        return rows,update
    end
    local updateQuality,updateTypes
    f.rows,updateQuality = grid(93,201,"Item quality",qualities)
    f.types,updateTypes = grid(298,154,"Roll type",types)
    local insight = panel(f,14,456,664,43)
    f.insight = label(insight,"GameFontNormal",14,14,636,"CENTER")
    function f:render(s)
        updateQuality(s.qualities,s.rows)
        updateTypes(s.types,s.rows)
        self.insight:SetText(s.insight)
    end
    return f
end

function addon.buildLuck(parent, panel, label, divider, refresh, openContest)
    local view = CreateFrame("Frame", nil, parent)
    view:SetAllPoints()
    local distribution = CreateFrame("Frame", nil, view)
    distribution:SetAllPoints()
    view.odds = buildOdds(view, panel, label, divider, openContest, refresh)
    view.loot = buildLoot(view, panel, label, divider, openContest)
    local tab = addon.sectionTabs(view, label, refresh)
    view.section = "Distribution"
    view.distributionTab = tab("Distribution", 124, 101)
    view.oddsTab = tab("Odds", 227, 65)
    view.lootTab = tab("Loot", 294, 61)
    view.cards = {}
    for i, kind in ipairs(kinds) do
        local card = panel(distribution, 14 + (i-1)*133.6, 93, 129.6, 91)
        card.tip = descriptions[kind] .. "\nAverage of matching rolls. A dash means no data or unavailable roll order."
        label(card, "GameFontNormal", 4, 12, 121, "CENTER"):SetText(kind)
        card.average = label(card, "GameFontHighlightHuge", 4, 32, 121, "CENTER")
        card.count = label(card, "GameFontHighlightSmall", 4, 64, 121, "CENTER")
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
    function view:render(stats, db, record, scope, now)
        distribution:SetShown(self.section == "Distribution")
        self.odds:SetShown(self.section == "Odds")
        self.loot:SetShown(self.section == "Loot")
        self.distributionTab:update()
        self.oddsTab:update()
        self.lootTab:update()
        if self.section == "Loot" then
            self.loot:render(addon.personalLuck(db,record,stats,scope,now))
            return
        elseif self.section == "Odds" then
            self.odds:render(addon.personalLuck(db,record,stats,scope,now,self.odds.kind),scope)
            return
        end
        stats = addon.distribution(db,record,stats,scope,now)
        local kind = self.selected or "All"
        for name, card in pairs(self.cards) do
            local data = stats[name]
            local count = data and data.count or 0
            card.average:SetText(data and ("%.1f"):format(data.sum / count) or "—")
            card.count:SetText(data and (count .. (count == 1 and " roll" or " rolls")) or "No rolls")
            if name == kind then
                card:SetBackdropBorderColor(1, .85, .27)
                card.average:SetTextColor(1, .82, 0)
            else
                card:SetBackdropBorderColor(.65, .46, .26)
                card.average:SetTextColor(1, 1, 1)
            end
        end
        local s = stats[kind]
        drawChart(self.chart, kind, s)
        self.range.value:SetText(s and s.min and (s.min .. " – " .. s.max) or "—")
        self.range.note:SetText(s and ("1s: %d    100s: %d"):format(s.ones, s.hundreds) or "Lowest to highest")
        self.hot.value:SetText(s and s.bestHot or "—")
        self.cold.value:SetText(s and s.bestCold or "—")
    end
    return view
end
