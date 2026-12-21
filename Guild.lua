local _, addon = ...
local pageSize = 9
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

local function buildAwards(parent, panel, label, divider)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints()
    f.Need = addon.awardCard(f, "Need Champion", 132965, 14, 93, 330, 108)
    f.Greed = addon.awardCard(f, "Greed Champion", 133785, 348, 93, 330, 108)
    label(f, "GameFontNormalLarge", 20, 220, 280):SetText("Item quality awards")
    f.coverage = label(f, "GameFontHighlightSmall", 300, 224, 370, "RIGHT")
    divider(f, 245, 654)
    local rules = {
        {2, "King of Greens", "Uncommon", "Interface\\Icons\\INV_Misc_Gem_Emerald_02", 10},
        {3, "Blue Ribbon", "Rare", "Interface\\Icons\\INV_Misc_Gem_Sapphire_02", 5},
        {4, "Epic Curse", "Epic", "Interface\\Icons\\INV_Misc_Gem_Amethyst_02", 3, true},
    }
    for i, rule in ipairs(rules) do
        local color = ITEM_QUALITY_COLORS[rule[1]]
        local title = rule[2] .. "  •  " .. color.hex .. rule[3] .. "|r"
        f[rule[1]] = addon.awardCard(f, title, rule[4], i == 2 and 348 or 14, i == 3 and 378 or 266, 330, 108)
    end
    local notes = panel(f, 348, 378, 330, 108)
    label(notes, "GameFontNormal", 16, 16, 300):SetText("How to qualify")
    label(notes, "GameFontHighlight", 16, 40, 300):SetText("Highest average: 10 greens or 5 blues.")
    label(notes, "GameFontHighlight", 16, 63, 300):SetText("Epic Curse: lowest average below 50.5")
    label(notes, "GameFontHighlight", 16, 81, 300):SetText("with at least 3 Epic rolls.")
    function f:render(rows, db, key, scope, now)
        local reporting = 0
        for _, r in ipairs(rows) do
            if r.isPlayer then
                local q = addon.lootStats(db, db.records[key], scope, now, true).qualities
                for _, rule in ipairs(rules) do r[rule[1]] = q[rule[1]] end
            elseif r.quality then
                for i, rule in ipairs(rules) do
                    r[rule[1]] = {count = r.quality[2*i-1], sum = r.quality[2*i]}
                end
            end
            for _, rule in ipairs(rules) do
                local q = r[rule[1]]
                if q and q.count > 0 then reporting = reporting + 1; break end
            end
        end
        self.coverage:SetText(("Quality data: %d of %d players"):format(reporting, #rows))
        for _, kind in ipairs({"Need", "Greed"}) do addon.showAward(self[kind], rows, kind, "Unclaimed") end
        for _, rule in ipairs(rules) do
            addon.showAward(self[rule[1]], rows, rule[1], "Unclaimed", rule[5], rule[6], rule[3])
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
    view.awards = buildAwards(view, panel, label, divider)
    local list = panel(view, 14, 93, 420, 406)
    local title = label(list, "GameFontNormalLarge", 16, 15, 257)
    local qualified = label(list, "GameFontHighlightSmall", 275, 19, 127, "RIGHT")
    divider(list, 69, 400)
    local showDetails = details(view, panel, label, divider)
    view.field, view.ascending = "score", false
    view.headers, view.entries = {}, {}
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
            view.field, view.offset = field, 0
            refresh()
        end)
        view.headers[field] = b
    end
    for i = 1, pageSize do
        local b = selectable(list, 13, 76+(i-1)*31, 394, 30)
        b.glow = b:CreateTexture(nil, "BACKGROUND")
        b.glow:SetTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
        b.glow:SetAllPoints()
        b.glow:SetVertexColor(.81, .63, .34, .6)
        for _, column in ipairs(columns) do
            local field, _, x, width = unpack(column)
            b[field] = label(b, "GameFontHighlight", x, 8, width-13, field == "name" and "LEFT" or "CENTER")
        end
        b:SetScript("OnClick", function(self) view.selected = self.player; refresh() end)
        view.entries[i] = b
    end
    local function move(direction)
        local offset = view.offset + direction*pageSize
        if offset < 0 or offset >= view.total then return end
        view.offset, view.selected = offset, nil
        refresh()
    end
    local prev = button(list, "Previous", 14, 365, 85, function() move(-1) end)
    local nextPage = button(list, "Next", 321, 365, 85, function() move(1) end)
    view.nextPage = nextPage
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta) move(delta > 0 and -1 or 1) end)
    local hint = label(list, "GameFontHighlightSmall", 100, 371, 220, "CENTER")
    local empty = panel(view, 14, 93, 664, 406)
    local message = label(empty, "GameFontNormalLarge", 10, 174, 644, "CENTER")
    local help = label(empty, "GameFontHighlight", 10, 207, 644, "CENTER")
    function view:render(rows, key, guild, scope, db, now)
        self.standingsTab:update()
        self.awardsTab:update()
        if key ~= self.key or scope ~= self.scope then
            self.key, self.scope, self.selected, self.offset = key, scope, nil, 0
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
        self.offset = math.min(self.offset, math.floor((#rows-1)/pageSize)*pageSize)
        local selected = rows[self.offset+1]
        for i, row in ipairs(rows) do
            if row.name == self.selected then
                selected = row
                self.offset = math.floor((i-1)/pageSize)*pageSize
                break
            end
        end
        self.selected = selected.name
        showDetails(selected)
        for i, b in ipairs(self.entries) do
            local r = rows[self.offset+i]
            b:SetShown(r ~= nil)
            if r then
                b.player, b.tip = r.name, r.name .. "\n" .. report(r)
                b.glow:SetShown(r == selected)
                b.rank:SetText(r.rank and ("|c" .. (medals[r.rank] or "ffffffff") .. r.rank .. "|r") or "—")
                b.name:SetText(r.isPlayer and "|cff88dd99" .. r.name .. " (you)|r" or r.name)
                b.count:SetText(r.count)
                b.average:SetText(r.count > 0 and ("%.1f"):format(r.average) or "—")
                b.score:SetText(r.qualified and ("%.2f"):format(r.score) or "|cffc2aa85" .. r.count .. " / 20|r")
            end
        end
        prev:SetShown(self.offset > 0)
        nextPage:SetShown(self.offset + pageSize < #rows)
        if #rows > pageSize then
            hint:SetText(("%d–%d of %d"):format(self.offset+1, math.min(self.offset+pageSize, #rows), #rows))
        elseif db.sharing == false then hint:SetText("Sharing off  •  Saved reports only")
        elseif #rows == 1 then hint:SetText("No guildmate reports this period")
        else hint:SetText("20 loot rolls to qualify") end
    end
    return view
end
