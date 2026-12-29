local _, addon = ...
local columns = {
    {"rank", "Rank", 0, 45}, {"name", "Player", 45, 118},
    {"count", "Rolls", 163, 43}, {"average", "Avg", 206, 43},
    {"Need", "Need", 249, 43, "Sort by average Need roll"},
    {"Greed", "Greed", 292, 43, "Sort by average Greed roll"},
    {"wins", "Won", 335, 50},
}
local medals = {"ffffd159", "ffd2dfed", "ffdf9d67"}
local rule = addon.crownRule

local function rollAverage(stats)
    if (stats.count or 0) > 0 then return stats.sum / stats.count end
end

local function averageText(value)
    return value and ("%.1f"):format(value) or "—"
end

local function sortRows(rows, field, ascending)
    local split = field == "Need" or field == "Greed"
    table.sort(rows, function(a, b)
        if a.qualified ~= b.qualified then return a.qualified end
        local key = field == "rank" and not a.qualified and "wins" or field
        local av, bv = a[key], b[key]
        if split then av, bv = rollAverage(av), rollAverage(bv) end
        if av == bv then
            if a.count ~= b.count then return a.count > b.count end
            return a.name < b.name
        end
        -- Keep players with no rolls of this type last in either direction.
        if not av or not bv then return av ~= nil end
        if ascending then return av < bv end
        return av > bv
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
    view.status, view.note = status, note
    local split = panel(view, 438, 273, 240, 226)
    split.tip = "Bars show the raw average for each roll type on a scale of 0 to 100."
    local average = label(split, "GameFontNormal", 10, 15, 220, "CENTER")
    divider(split, 37, 220)
    local function category(kind, y)
        local art = split:CreateTexture(nil, "ARTWORK")
        art:SetTexture(addon.lootRollIcons[kind])
        art:SetSize(35, 35)
        art:SetPoint("TOPLEFT", 19, -y)
        label(split, "GameFontNormal", 64, y, 80):SetText(kind)
        local count = label(split, "GameFontHighlightSmall", 64, y+21, 100)
        local avg = label(split, "GameFontHighlightLarge", 143, y+7, 78, "RIGHT")
        local bar = meter(split, y+49)
        return function(s)
            local n = s.count or 0
            local raw = rollAverage(s)
            count:SetText(n .. (n == 1 and " roll" or " rolls"))
            avg:SetText(averageText(raw))
            bar((raw or 0)/100)
        end
    end
    local need = category("Need", 58)
    local greed = category("Greed", 143)
    return function(row)
        summary:SetShown(row ~= nil)
        split:SetShown(row ~= nil)
        if not row then return end
        name:SetText(row.name)
        source:SetText(report(row))
        if row.qualified then
            status:SetText((row.tied and "Shared crown rank #" or "Crown rank #") .. row.rank)
        else
            status:SetText("Unranked for the crown")
        end
        value:SetText(row.crown and (row.wins .. " / " .. (row.wins + row.losses)) or "—")
        note:SetText(addon.crownStatus(row))
        average:SetText(row.count > 0 and ("Loot average: %.1f"):format(row.average) or "No loot rolls yet")
        need(row.Need)
        greed(row.Greed)
    end
end

local function buildAwards(parent, panel, label, divider)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints()
    local height, cardHeight, rowGap = 410, 96, 6
    local scroll, child, bar = addon.scrollRegion(f, 13, 90, 648, height, 56)
    f.scroll, f.scrollBar, f.titles, f.cards = scroll, bar, {}, {}
    local heading = label(child, "GameFontNormal", 1, 0, 646)
    heading:SetText("Guild Titles")
    local titlesByID = {}
    for i, title in ipairs(addon.guildTitles) do
        f.titles[i] = addon.awardCard(child, title.title, title.icon, 1, 21, 320, cardHeight)
        titlesByID[title.id] = true
    end
    local line = divider(child, 125, 648)
    local empty = panel(child, 1, 1, 644, height - 2)
    local message = label(empty, "GameFontNormalLarge", 20, 0, 604, "CENTER")
    message:ClearAllPoints()
    message:SetPoint("CENTER", 0, 17)
    local help = label(empty, "GameFontHighlight", 20, 0, 604, "CENTER")
    help:ClearAllPoints()
    help:SetPoint("CENTER", 0, -18)
    function f:render(rows, db, key, scope, now)
        local awards = addon.periodAwards(rows, db, key, scope, now)
        self.earned = awards
        local titles, other = {}, {}
        for _, award in ipairs(awards) do
            if titlesByID[award.id] then titles[award.id] = award
            else other[#other+1] = award end
        end
        local x = 1
        for i, title in ipairs(addon.guildTitles) do
            local card, award = self.titles[i], titles[title.id]
            card:SetShown(award ~= nil)
            if award then
                card:SetPoint("TOPLEFT", x, -21)
                addon.showGuildAward(card, award)
                x = x + 324
            end
        end
        local hasTitles = next(titles) ~= nil
        local otherTop = hasTitles and 137 or 1
        heading:SetShown(hasTitles)
        line:SetShown(hasTitles)
        empty:SetShown(#other == 0)
        if #other == 0 then
            empty:SetPoint("TOPLEFT", 1, -otherTop)
            empty:SetHeight(height - otherTop - 1)
            message:SetText(#rows == 0 and (key == "solo" and "Join a guild to compete" or "Waiting for the guild roster")
                or (hasTitles and "No other awards earned yet" or "No awards earned yet"))
            help:SetText(#rows == 0 and "You can still explore your personal rolls in My Luck."
                or "Try a longer period or check back after more guild rolls.")
        end
        for i = 1, math.max(#other, #self.cards) do
            local award, card = other[i], self.cards[i]
            if award then
                local x = i%2 == 1 and 1 or 325
                local y = otherTop + math.floor((i-1)/2)*(cardHeight+rowGap)
                if not card then
                    card = addon.awardCard(child, "", 237285, x, y, 320, cardHeight)
                    self.cards[i] = card
                else
                    card:SetPoint("TOPLEFT", x, -y)
                end
                addon.showGuildAward(card, award)
                card:Show()
            else
                card:Hide()
                -- Hidden cards can still extend the scroll child's bounds.
                card:ClearAllPoints()
            end
        end
        scroll:setContentHeight(otherTop + math.ceil(#other/2)*(cardHeight+rowGap) - rowGap)
    end
    return f
end

local function buildEpicLoot(view, panel, label, divider, refresh)
    local win, loss = "|cff88dd99", "|cffff9288"
    local f = CreateFrame("Frame", nil, view)
    f:SetAllPoints()
    local list = panel(f, 14, 93, 419, 406)
    local detail = panel(f, 437, 93, 241, 406)
    label(list, "GameFontNormalLarge", 15, 14, 190):SetText("Reported epic loot")
    label(list, "GameFontHighlightSmall", 15, 40, 389):SetText("This week & last week  •  Select an item for details")
    divider(list, 60, 389)
    local empty = label(list, "GameFontDisable", 15, 97, 389, "CENTER")
    local status = label(list, "GameFontHighlightSmall", 15, 374, 389, "CENTER")
    local function makeRow(parent, width)
        local b = selectable(parent, 0, 0, width, 48)
        addon.itemButton(b, nil, function(self) f.selected = self.row; refresh() end)
        b.divider = CreateFrame("Frame", nil, b)
        b.divider:SetAllPoints()
        local title = b.divider:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("CENTER")
        title:SetText("Last Week")
        local span = (width - title:GetStringWidth()) / 2 - 12
        for _, side in ipairs({"LEFT", "RIGHT"}) do
            local line = divider(b.divider, 0, span)
            line:ClearAllPoints()
            line:SetPoint(side)
        end
        b.item = label(b, "GameFontHighlight", 4, 5, width - 172)
        b.reporters = label(b, "GameFontHighlight", width - 165, 6, 160, "RIGHT")
        b.context = label(b, "GameFontHighlightSmall", 4, 29, width - 10)
        b.glow = b:CreateTexture(nil, "BACKGROUND")
        b.glow:SetTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
        b.glow:SetAllPoints()
        b.glow:SetVertexColor(.81, .63, .34, .6)
        return b
    end
    local function updateRow(b, group)
        local divider = group.divider == true
        b.divider:SetShown(divider)
        b:EnableMouse(not divider)
        if divider then
            b.row, b.tip = nil, nil
            addon.itemDisplay(b)
            b.glow:Hide()
            b.item:SetText("")
            b.reporters:SetText("")
            b.context:SetText("")
            return
        end
        local r = group.reports[1]
        b.row = group.id
        b.glow:SetShown(b.row == f.openGroup)
        b.item:SetText(addon.itemDisplay(b, nil, r.item, 18))
        local recipient = addon.epicRecipient(group.reports)
        local names, seen = {}, {}
        if recipient then names[1] = win .. recipient .. "|r"
        elseif r.award then names[1] = "Unknown recipient" end
        for _, report in ipairs(group.reports) do
            if not recipient and not r.award and not seen[report.author] then
                names[#names + 1] = (report.won and win or loss) .. report.author .. "|r"
                seen[report.author] = true
            end
        end
        for n = math.min(2, #names), 1, -1 do
            local extra = #names > n and (" +" .. (#names - n)) or ""
            b.reporters:SetText(table.concat(names, ", ", 1, n) .. extra)
            local measure = b.reporters.GetUnboundedStringWidth or b.reporters.GetStringWidth
            if not measure or measure(b.reporters) <= b.reporters:GetWidth() then break end
        end
        local kind = r.award == "S" and "SR" or r.value == 0 and "Awarded"
            or r.rollOff and "Roll-off" or r.award == "D" and "Greed" or "Need"
        b.context:SetText(r.place .. "  •  " .. date("%b %d %H:%M", r.at) .. "  •  " .. kind)
        b.tip = win .. "Won|r  •  " .. loss .. "Lost|r\nClick to see the contest details. Shift-click to link the item."
    end
    f.scroll, f.entries = addon.scrollRows(list, 12, 67, 379, 292, 49, makeRow, updateRow)
    local heading = label(detail, "GameFontNormalLarge", 13, 14, 214)
    divider(detail, 39, 215)
    local item = CreateFrame("Button", nil, detail)
    item:SetPoint("TOPLEFT", 13, -51)
    item:SetSize(213, 23)
    addon.itemButton(item)
    local itemText = label(item, "GameFontHighlight", 0, 0, 212)
    local place = label(detail, "GameFontHighlight", 13, 80, 214)
    local difficulty = label(detail, "GameFontHighlightSmall", 13, 103, 214)
    divider(detail, 124, 215)
    local rolls = selectable(detail, 13, 130, 212, 43)
    rolls.title = label(rolls, "GameFontNormal", 0, 4, 212)
    rolls.values = label(rolls, "GameFontHighlightSmall", 0, 23, 212)
    f.rolls = rolls
    local function showRolls(r)
        if r.value == 0 then
            rolls.title:SetText("Awarded")
            rolls.values:SetText(addon.epicRecipient({r}) or "Unknown recipient")
            rolls.tip = "No verified roll pool available."
            return
        end
        local dice, total = addon.epicDice(r), r.opponents and r.opponents + 1
        -- A confirmed loss identifies the winning die even if an old or
        -- partial report lacks its opponent list. Don't count it twice.
        if not r.won and (not total or #dice + 1 < total) then
            local present = false
            for _, die in ipairs(dice) do
                if tonumber(die) == r.winning then present = true; break end
            end
            if not present then dice[#dice + 1] = tostring(r.winning) end
        end
        dice[#dice + 1] = tostring(r.value)
        table.sort(dice, function(a, b) return tonumber(a) > tonumber(b) end)
        local title = not total and "Rolls (total unknown)"
            or total == 1 and "Rolls (1, uncontested)"
            or #dice < total and ("Rolls (%d of %d known)"):format(#dice, total)
            or ("Rolls (%d total)"):format(total)
        rolls.title:SetText(title)
        rolls.values:SetText(table.concat(dice, ", ", 1, math.min(8, #dice)) .. (#dice > 8 and " …" or ""))
        rolls.tip = title .. "\n" .. table.concat(dice, ", ")
    end
    divider(detail, 179, 215)
    local function makeReport(parent, width)
        local b = selectable(parent, 0, 0, width, 41)
        b.author = label(b, "GameFontNormal", 0, 3, width - 31)
        b.roll = label(b, "GameFontHighlight", width - 29, 3, 29, "RIGHT")
        b.result = label(b, "GameFontHighlightSmall", 0, 21, width)
        divider(b, 38, width)
        return b
    end
    f.reportScroll, f.reports = addon.scrollRows(detail, 13, 185, 195, 165, 42, makeReport, function(b, r)
        b.author:SetText(r.author)
        b.roll:SetText(r.value == 0 and "" or r.value)
        if r.value == 0 then
            b.result:SetText(win .. "Awarded|r  •  Gargul")
            b.tip = date("%b %d %H:%M", r.at)
        elseif r.observedBy then
            b.result:SetText((r.won and (win .. "Won|r") or (loss .. "Lost|r")) .. "  •  Observed")
            b.tip = "Observed by " .. r.observedBy .. "\n" .. date("%b %d %H:%M", r.at)
        else
            b.result:SetText(r.won and (win .. "Won|r") or (loss .. "Lost|r  •  Winner rolled " .. r.winning))
            b.tip = date("%b %d %H:%M", r.at)
        end
    end)
    local coverage = label(detail, "GameFontHighlightSmall", 13, 362, 214)
    coverage:SetWordWrap(true)

    function f:render(db, key, now)
        if self.key ~= key then
            self.key, self.selected = key, nil
            self.scroll:SetVerticalScroll(0)
        end
        local groups, byID = addon.epicContests(db, key, now)
        local chosen = self.selected and byID[self.selected] or groups[1]
        local openGroup = chosen and chosen.id
        if key ~= self.reportKey or openGroup ~= self.openGroup then
            self.reportKey, self.openGroup = key, openGroup
            self.reportScroll:SetVerticalScroll(0)
        end
        empty:SetShown(not chosen)
        empty:SetText("No confirmed epic loot reports yet.")
        detail:SetShown(chosen ~= nil)
        status:SetText(db.demo and "Demo reports only  •  Nothing is shared"
            or db.sharing == false and "Guild sharing is off  •  Saved reports only"
            or db.shareEpicLoot == false and "Epic Loot sharing is off  •  Saved reports only"
            or "Sharing enabled  •  Manage in Settings")
        local reset = addon.historySince("week", now)
        for i, group in ipairs(groups) do
            if group.reports[1].at < reset then
                table.insert(groups, i, {divider = true})
                break
            end
        end
        self.scroll:render(groups)
        if not chosen then return end
        local latest = chosen.reports[1]
        heading:SetText(latest.award == "S" and "Soft reserve" or latest.award == "G" and "Gargul award"
            or latest.award == "D" and "Greed award" or latest.rollOff and "Roll-off reports" or "Need reports")
        itemText:SetText(addon.itemDisplay(item, nil, latest.item, 18))
        local difficultyID = tonumber(latest.signature:match("%.(%d+)$"))
        local difficultyName = GetDifficultyInfo and GetDifficultyInfo(difficultyID)
        place:SetText(latest.place)
        difficulty:SetText(difficultyName or "")
        coverage:SetText(latest.value == 0 and "Gargul confirmed this award. No verified roll pool available."
            or #chosen.reports > 1 and "Likely same contest: matching dice and time. Hover Rolls for all available dice."
            or "Hover Rolls for all available dice, or a report for its time.")
        showRolls(latest)
        self.reportScroll:render(addon.epicParticipants(chosen.reports))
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
    view.epicTab = tab("Epic Loot", 300, 91)
    view.awards = buildAwards(view, panel, label, divider)
    view.epic = buildEpicLoot(view, panel, label, divider, refresh)
    local list = panel(view, 14, 93, 420, 406)
    local title = label(list, "GameFontNormalLarge", 16, 15, 257)
    local qualified = label(list, "GameFontHighlightSmall", 275, 19, 127, "RIGHT")
    divider(list, 69, 400)
    local showDetails = details(view, panel, label, divider)
    view.field, view.ascending = "wins", false
    view.headers = {}
    for _, column in ipairs(columns) do
        local field, text, x, width, tip = unpack(column)
        local b = selectable(list, 13+x, 39, width, 29)
        local icon = addon.lootRollIcons[field]
        if icon then
            local art = b:CreateTexture(nil, "ARTWORK")
            art:SetTexture(icon)
            art:SetSize(22, 22)
            art:SetPoint("CENTER", -5, 0)
        else
            label(b, "GameFontNormal", 0, 8, width-10, field == "name" and "LEFT" or "CENTER"):SetText(text)
        end
        b.arrow = b:CreateTexture(nil, "ARTWORK")
        b.arrow:SetAtlas("auctionhouse-ui-sortarrow")
        b.arrow:SetSize(9, 9)
        b.arrow:SetPoint("RIGHT", -1, 0)
        b.tip = tip or (field == "wins" and rule or "Sort by " .. text:lower())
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
            b[field] = label(b, "GameFontHighlight", x, 8, width-10, field == "name" and "LEFT" or "CENTER")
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
        b.average:SetText(averageText(r.count > 0 and r.average))
        b.Need:SetText(averageText(rollAverage(r.Need)))
        b.Greed:SetText(averageText(rollAverage(r.Greed)))
        b.wins:SetText(r.crown and (r.wins .. " / " .. (r.wins + r.losses)) or "—")
    end
    view.scroll, view.entries, view.scrollBar = addon.scrollRows(list, 13, 76, 385, 279, 31, makeRow, updateRow)
    local hint = label(list, "GameFontHighlightSmall", 15, 371, 390, "CENTER")
    local empty = panel(view, 14, 93, 664, 406)
    local message = label(empty, "GameFontNormalLarge", 10, 174, 644, "CENTER")
    local help = label(empty, "GameFontHighlight", 10, 207, 644, "CENTER")
    function view:render(rows, key, guild, scope, db, now)
        self.standingsTab:update()
        self.awardsTab:update()
        self.epicTab:update()
        if key ~= self.key or scope ~= self.scope then
            self.key, self.scope, self.selected = key, scope, nil
            self.scroll:SetVerticalScroll(0)
            self.awards.scroll:SetVerticalScroll(0)
        end
        self.total = #rows
        local epic = self.section == "Epic Loot"
        empty:SetShown(#rows == 0 and self.section == "Standings")
        self.epic:SetShown(epic)
        list:SetShown(#rows > 0 and self.section == "Standings")
        self.awards:SetShown(self.section == "Awards")
        if epic then
            showDetails(nil)
            return self.epic:render(db, key, now)
        end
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
        else hint:SetText("Crown: most contested Need or roll-off wins on Rare+ loot") end
    end
    return view
end
