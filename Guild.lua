local _, addon = ...
local columns = {
    {"rank", "Rank", 0, 52}, {"name", "Player", 54, 142},
    {"count", "Rolls", 198, 60}, {"average", "Avg", 260, 56}, {"score", "Score", 318, 76},
}
local medals = {"ffffd159", "ffd2dfed", "ffdf9d67"}
local rule = "The crown requires 20 Need and Greed rolls combined. The score weights your average with 20 extra rolls at 50.5. Manual rolls never count."

local function sortRows(rows, field, ascending)
    table.sort(rows, function(a, b)
        if a.qualified ~= b.qualified then return a.qualified end
        -- Unranked players have progress, not a public score or rank.
        local key = field
        if not a.qualified and (key == "score" or key == "rank") then key = "count" end
        if a[key] == b[key] then
            if a.count ~= b.count then return a.count > b.count end
            return a.name < b.name
        end
        if ascending then return a[key] < b[key] end
        return a[key] > b[key]
    end)
end

local function report(row)
    if row.isPlayer then return "Your character" end
    return row.received and date("Received %b %d at %H:%M", row.received) or "Cached report"
end

local function selectable(parent, x, y, width, height)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height)
    b:SetPoint("TOPLEFT", x, -y)
    b:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
    b:SetScript("OnEnter", function(self)
        if not self.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function meter(parent, y)
    local track = parent:CreateTexture(nil, "ARTWORK")
    track:SetPoint("TOPLEFT", 19, -y)
    track:SetSize(202, 7)
    track:SetColorTexture(.06, .04, .025, 1)
    local fill = parent:CreateTexture(nil, "OVERLAY")
    fill:SetPoint("LEFT", track)
    fill:SetHeight(7)
    fill:SetColorTexture(1, 1, 1)
    fill:SetGradient("VERTICAL", CreateColor(.39, .25, .12), CreateColor(.81, .63, .34))
    return function(fraction)
        track:SetShown(fraction ~= nil)
        fill:SetShown(fraction ~= nil and fraction > 0)
        if fraction then fill:SetWidth(202 * fraction) end
    end
end

local function details(view, panel, label, divider)
    local summary = panel(view, 438, 93, 240, 176)
    summary.tip = rule
    local name = label(summary, "GameFontNormalLarge", 10, 17, 220, "CENTER")
    view.playerName = name
    local source = label(summary, "GameFontHighlightSmall", 10, 42, 220, "CENTER")
    divider(summary, 62, 220)
    local status = label(summary, "GameFontNormal", 10, 79, 220, "CENTER")
    local value = label(summary, "GameFontHighlightHuge", 10, 101, 220, "CENTER")
    local note = label(summary, "GameFontHighlightSmall", 10, 135, 220, "CENTER")
    local progress = meter(summary, 155)
    view.status, view.note = status, note
    local split = panel(view, 438, 273, 240, 226)
    split.tip = "Bars show the raw average for each roll type on a scale of 0 to 100."
    local average = label(split, "GameFontNormal", 10, 15, 220, "CENTER")
    divider(split, 37, 220)
    local function category(kind, icon, y)
        local art = split:CreateTexture(nil, "ARTWORK")
        art:SetTexture(icon)
        art:SetSize(35, 35)
        art:SetPoint("TOPLEFT", 19, -y)
        label(split, "GameFontNormal", 64, y, 80):SetText(kind)
        local count = label(split, "GameFontHighlightSmall", 64, y+21, 100)
        local avg = label(split, "GameFontHighlightLarge", 143, y+7, 78, "RIGHT")
        local bar = meter(split, y+49)
        return function(s)
            local n = s.count or 0
            local raw = n > 0 and s.sum/n or 0
            count:SetText(n .. (n == 1 and " roll" or " rolls"))
            avg:SetText(n > 0 and ("%.1f"):format(raw) or "—")
            bar(raw/100)
        end
    end
    local need = category("Need", 132965, 58)
    local greed = category("Greed", 133785, 143)
    return function(row)
        summary:SetShown(row ~= nil)
        split:SetShown(row ~= nil)
        if not row then return end
        name:SetText(row.name)
        source:SetText(report(row))
        if row.qualified then
            status:SetText((row.tied and "Shared rank #" or "Guild rank #") .. row.rank)
            value:SetText(("%.2f"):format(row.score))
            note:SetText("Score  •  " .. row.count .. " loot rolls")
            progress(nil)
        else
            status:SetText("Crown qualification")
            value:SetText(row.count .. " / 20")
            local left = 20 - row.count
            note:SetText(left .. (left == 1 and " more loot roll" or " more loot rolls"))
            progress(row.count/20)
        end
        average:SetText(row.count > 0 and ("Loot average: %.1f"):format(row.average) or "No loot rolls yet")
        need(row.Need)
        greed(row.Greed)
    end
end

local function buildAwards(parent, panel, label)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints()
    local scroll, child, bar = addon.scrollRegion(f, 13, 92, 648, 334, 56)
    f.scroll, f.scrollBar, f.cards = scroll, bar, {}
    local empty = panel(f, 14, 93, 664, 332)
    label(empty, "GameFontNormalLarge", 20, 130, 624, "CENTER"):SetText("No awards earned yet")
    label(empty, "GameFontHighlight", 20, 165, 624, "CENTER"):SetText("Try a longer period or check back after more guild rolls.")
    local status = panel(f, 14, 433, 664, 66)
    label(status, "GameFontNormal", 15, 13, 420):SetText("Earned awards  •  Reporting players only")
    f.coverage = label(status, "GameFontHighlightSmall", 15, 37, 365)
    local count = label(status, "GameFontHighlightSmall", 450, 24, 198, "RIGHT")
    function f:render(rows, db, key, scope, now)
        local quality = addon.lootStats(db, db.records[key], scope, now, true).qualities
        local awards, reporting = addon.guildAwards(rows, quality, scope)
        self.earned = awards
        empty:SetShown(#awards == 0)
        scroll:SetShown(#awards > 0)
        count:SetText(#awards == 1 and "1 award" or #awards .. " awards")
        for i = #self.cards+1, #awards do
            self.cards[i] = addon.awardCard(child, "", 237285, i%2 == 1 and 1 or 325,
                1 + math.floor((i-1)/2)*112, 320, 108)
        end
        scroll:setContentHeight(math.ceil(#awards/2)*112-2)
        self.coverage:SetText(("Quality data: %d of %d players"):format(reporting, #rows))
        for i, card in ipairs(self.cards) do
            local award = awards[i]
            card:SetShown(award ~= nil)
            if award then
                local title = award.title
                if award.category then
                    title = title .. "  •  " .. ITEM_QUALITY_COLORS[award.id].hex .. award.category .. "|r"
                end
                local winners, lines = award.winners, {award.tip}
                card.title:SetText(title)
                card.icon:SetTexture(award.icon)
                card.name:SetText(winners[1].name .. (#winners > 1 and (" + %d tied"):format(#winners-1) or ""))
                card.detail:SetText(#winners > 1 and ("Shared by %d players"):format(#winners) or winners[1].detail)
                for _, winner in ipairs(winners) do
                    lines[#lines+1] = winner.name .. ": " .. winner.detail
                end
                card.tip = table.concat(lines, "\n")
            end
        end
    end
    return f
end

function addon.buildGuild(parent, panel, label, button, divider, refresh)
    local view = CreateFrame("Frame", nil, parent)
    view:SetAllPoints()
    local tab = addon.sectionTabs(view, label, refresh)
    view.section = "Standings"
    view.standingsTab = tab("Standings", 115, 98)
    view.awardsTab = tab("Awards", 215, 83)
    view.awards = buildAwards(view, panel, label)
    local list = panel(view, 14, 93, 420, 406)
    local title = label(list, "GameFontNormalLarge", 16, 15, 257)
    local qualified = label(list, "GameFontHighlightSmall", 275, 19, 127, "RIGHT")
    divider(list, 69, 400)
    local showDetails = details(view, panel, label, divider)
    view.field, view.ascending = "score", false
    view.headers = {}
    for _, column in ipairs(columns) do
        local field, text, x, width = unpack(column)
        local b = selectable(list, 13+x, 39, width, 29)
        label(b, "GameFontNormal", 0, 8, width-13, field == "name" and "LEFT" or "CENTER"):SetText(text)
        b.arrow = b:CreateTexture(nil, "ARTWORK")
        b.arrow:SetAtlas("auctionhouse-ui-sortarrow")
        b.arrow:SetSize(12, 12)
        b.arrow:SetPoint("RIGHT", -1, 0)
        b.tip = field == "score" and rule or "Sort by " .. text:lower()
        b:SetScript("OnClick", function()
            if view.field == field then view.ascending = not view.ascending
            else view.ascending = field == "name" or field == "rank" end
            view.field = field
            view.scroll:SetVerticalScroll(0)
            refresh()
        end)
        view.headers[field] = b
    end
    local function makeRow(parent, width)
        local b = selectable(parent, 0, 0, width, 30)
        b.glow = b:CreateTexture(nil, "BACKGROUND")
        b.glow:SetTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
        b.glow:SetAllPoints()
        b.glow:SetVertexColor(.81, .63, .34, .6)
        for _, column in ipairs(columns) do
            local field, _, x, width = unpack(column)
            b[field] = label(b, "GameFontHighlight", x, 8, width-13, field == "name" and "LEFT" or "CENTER")
        end
        b:SetScript("OnClick", function(self) view.selected = self.player; refresh() end)
        return b
    end
    local function updateRow(b, r)
        b.player, b.tip = r.name, r.name .. "\n" .. report(r)
        b.glow:SetShown(r.name == view.selected)
        b.rank:SetText(r.rank and ("|c" .. (medals[r.rank] or "ffffffff") .. r.rank .. "|r") or "—")
        b.name:SetText(r.isPlayer and "|cff88dd99" .. r.name .. " (you)|r" or r.name)
        b.count:SetText(r.count)
        b.average:SetText(r.count > 0 and ("%.1f"):format(r.average) or "—")
        b.score:SetText(r.qualified and ("%.2f"):format(r.score) or "|cffc2aa85" .. r.count .. " / 20|r")
    end
    view.scroll, view.entries, view.scrollBar = addon.scrollRows(list, 13, 76, 385, 279, 31, makeRow, updateRow)
    local hint = label(list, "GameFontHighlightSmall", 15, 371, 390, "CENTER")
    local empty = panel(view, 14, 93, 664, 406)
    local message = label(empty, "GameFontNormalLarge", 10, 174, 644, "CENTER")
    local help = label(empty, "GameFontHighlight", 10, 207, 644, "CENTER")
    function view:render(rows, key, guild, scope, db, now)
        self.standingsTab:update()
        self.awardsTab:update()
        if key ~= self.key or scope ~= self.scope then
            self.key, self.scope, self.selected = key, scope, nil
            self.scroll:SetVerticalScroll(0)
            self.awards.scroll:SetVerticalScroll(0)
        end
        self.total = #rows
        empty:SetShown(#rows == 0)
        list:SetShown(#rows > 0 and self.section == "Standings")
        self.awards:SetShown(#rows > 0 and self.section == "Awards")
        if self.awards:IsShown() then
            showDetails(nil)
            return self.awards:render(rows, db, key, scope, now)
        end
        if #rows == 0 then
            showDetails(nil)
            message:SetText(key == "solo" and "Join a guild to compete" or "Waiting for the guild roster")
            help:SetText("You can still explore your personal rolls in My Luck.")
            return
        end
        title:SetText(guild)
        local n = 0
        for _, r in ipairs(rows) do if r.qualified then n = n+1 end end
        qualified:SetText(n .. " qualified")
        for field, b in pairs(self.headers) do
            b.arrow:SetShown(field == self.field)
            if self.ascending then b.arrow:SetTexCoord(0, 1, 1, 0) else b.arrow:SetTexCoord(0, 1, 0, 1) end
        end
        sortRows(rows, self.field, self.ascending)
        local selected = rows[1]
        for _, row in ipairs(rows) do
            if row.name == self.selected then selected = row; break end
        end
        self.selected = selected.name
        showDetails(selected)
        self.scroll:render(rows)
        if db.sharing == false then hint:SetText("Sharing off  •  Saved reports only")
        elseif #rows == 1 then hint:SetText("No guildmate reports this period")
        else hint:SetText("20 loot rolls to qualify") end
    end
    return view
end
