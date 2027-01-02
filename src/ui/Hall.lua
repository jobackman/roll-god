local _, addon = ...
local green, red = "|cff88dd99", "|cffff9288"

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


local function section(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints()
    return f
end

local function line(parent, width, height)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height)
    b:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
    return b
end

local function feat(key, e)
    local rivals = (e.field-1) .. (e.field == 2 and " rival" or " rivals")
    if key == "crowd" then return rivals end
    if key == "low" then return "Won on " .. e.value end
    if key == "loss" then return e.value .. " vs " .. e.winning end
    if key == "landslide" then return "+" .. e.score .. (e.score == 1 and " point" or " points") end
    if key == "hair" then return rivals end
    if key == "tie" then return e.score .. " tied at " .. e.value end
    if key == "strong" then return "All rolled " .. e.score .. "+" end
    if key == "miracle" then return rivals .. " on " .. e.value end
end

local categories = {
    {"crowd", "Against the odds", "Most opponents beaten"},
    {"low", "Lowest winning roll", "Lowest die to win contested loot"},
    {"loss", "Highest losing roll", "Highest die to miss out"},
    {"landslide", "The landslide", "Biggest lead over second place"},
    {"hair", "By a hair", "Largest field won by a single point"},
    {"tie", "Down to the wire", "Most players tied for first in a win"},
    {"strong", "Toughest field", "Highest minimum die in a win with 3+ rollers"},
    {"miracle", "The miracle", "Most rivals beaten on a 25 or lower"},
}

local function buildRecords(parent, panel, label, button, divider, openContest, openEpic)
    local f = section(parent)
    local scroll, child, bar = addon.scrollRegion(f, 13, 90, 648, 379, 41)
    f.scroll, f.scrollBar = scroll, bar
    local function sectionBoard(personal, action)
        local board = panel(child, 1, 0, 645, 100)
        local r, g, b = 1, .82, .35
        if personal then
            r, g, b = .43, .93, .86
            board:SetBackdropColor(.035, .13, .15, .9)
            board:SetBackdropBorderColor(.3, .65, .63)
        end
        local banner = board:CreateTexture(nil, "ARTWORK")
        banner:SetPoint("TOPLEFT", 5, -5)
        banner:SetPoint("TOPRIGHT", -5, -5)
        banner:SetHeight(40)
        banner:SetColorTexture(r, g, b, .09)
        local icon = board:CreateTexture(nil, "OVERLAY")
        icon:SetPoint("TOPLEFT", 14, -8)
        icon:SetSize(35, 35)
        icon:SetTexture(personal and 237285 or addon.guildTitles[1].icon)
        local title = label(board, "GameFontNormalLarge", 60, 16, 245)
        title:SetTextColor(r, g, b)
        title:SetText(personal and "Your personal bests" or "Guild records")
        local subtitle = label(board, "GameFontHighlightSmall", 306, 19, 319, "RIGHT")
        subtitle:SetText(personal and (GetUnitName("player", false) .. "  •  All contested loot") or "Reported epic loot")
        local blank = label(board, "GameFontHighlight", 20, 60, 605, "CENTER")
        blank:SetText(personal and "Compete for loot with Need, Greed or a verified roll-off to set your first record."
            or "Named rolls from contested guild Epic Loot reports will appear here.")
        local cards = {blank=blank, board=board}
        for i,rule in ipairs(categories) do
            local row = line(board, 635, 41)
            divider(row, 0, 615):SetVertexColor(r, g, b, .6)
            addon.itemButton(row, nil, action)
            label(row, "GameFontHighlight", 12, 6, 185):SetText(rule[2])
            row.name = label(row, "GameFontHighlightSmall", 12, 23, 185)
            row.name:SetTextColor(r, g, b)
            row.item = label(row, "GameFontHighlight", 204, 3, 259)
            row.where = label(row, "GameFontHighlightSmall", 204, 24, 259)
            row.where:SetTextColor(.82, .82, .82)
            row.score = label(row, "GameFontNormal", 464, 6, 157, "RIGHT")
            row.score:SetTextColor(r, g, b)
            row.dice = label(row, "GameFontHighlightSmall", 464, 24, 157, "RIGHT")
            cards[i] = row
        end
        return cards
    end
    f.guild = sectionBoard(false, openEpic)
    f.mine = sectionBoard(true, openContest)
    f.top = button(f, "Guild records", 14, 477, 128, function() scroll:SetVerticalScroll(0) end)
    f.personal = button(f, "Personal bests", 146, 477, 134, function()
        scroll:SetVerticalScroll(math.min(f.mine.offset, scroll:GetVerticalScrollRange()))
    end)
    label(f, "GameFontHighlightSmall", 283, 484, 391, "RIGHT"):SetText("Hover for record rules  •  Click for retained details")
    local function display(cards, board, now, offset)
        cards.offset = offset
        cards.board:SetPoint("TOPLEFT", 1, -offset)
        local count, missing = 0, {}
        for i,rule in ipairs(categories) do
            local key, b = rule[1], cards[i]
            local e = board[key]
            b:SetShown(e ~= nil)
            b.row = e and e.row
            if e then
                b:SetPoint("TOPLEFT", 5, -45-count*41)
                count = count+1
                b.name:SetText((e.name or "You") .. "  •  " .. e.kind)
                b.score:SetText(feat(key, e))
                b.item:SetText(addon.itemDisplay(b, e.link, e.item, 18))
                b.where:SetText((e.place or "Unknown location") .. "  •  " .. date("%b %d, %Y", e.at))
                local age = math.max(0, math.floor((now-e.at)/86400))
                local previous = e.previous
                local dice = e.runner and (e.value .. " vs " .. e.runner) or ("Rolled " .. e.value)
                b.dice:SetText((key == "landslide" or key == "hair") and dice or
                    key == "crowd" and "Won on " .. e.value or e.field .. " rollers")
                b.tip = rule[3] .. ("\n%s  •  %d rollers  •  Winning die: %d\n%s"):format(e.kind, e.field, e.winning,
                    age == 0 and "Set in the last day" or "Standing for " .. age .. (age == 1 and " day" or " days"))
                if previous then
                    b.tip = b.tip .. "\nPrevious: " .. (previous.name or previous.kind) .. "  •  " .. feat(key, previous)
                        .. "  •  " .. date("%b %d, %Y", previous.at)
                end
                b.tip = b.tip .. (e.row and "\nClick to inspect the contest." or "\nArchived record • Contest expired")
            else
                b:ClearAllPoints()
                missing[#missing+1] = rule[2] .. ": " .. rule[3]
            end
        end
        cards.board.tip = #missing > 0 and ("Unclaimed records\n" .. table.concat(missing, "\n")) or nil
        cards.blank:SetShown(count == 0)
        local height = 51+math.max(1, count)*41
        cards.board:SetHeight(height)
        return offset+height
    end
    function f:render(db, key, now)
        if self.key ~= key then self.key = key; scroll:SetVerticalScroll(0) end
        local bottom = display(self.guild, addon.guildRecords(db, key, now), now, 0)
        bottom = display(self.mine, addon.personalFame(db.records[key], true), now, bottom+9)
        scroll:setContentHeight(bottom)
        self.top:SetEnabled(bar:IsShown())
        self.personal:SetEnabled(bar:IsShown())
    end
    return f
end

local function buildRivalries(parent, panel, label, divider, refresh, openContest)
    local f = section(parent)
    local list = panel(f, 14, 93, 262, 406)
    local detail = panel(f, 283, 93, 395, 406)
    local empty = label(f, "GameFontHighlight", 20, 267, 650, "CENTER")
    empty:SetText("Rivalries begin when you or a named opponent wins contested loot.")
    f.empty = empty
    label(list, "GameFontNormalLarge", 14, 14, 228):SetText("Head to head")
    label(list, "GameFontNormal", 14, 47, 105):SetText("Opponent")
    label(list, "GameFontNormal", 122, 47, 49, "RIGHT"):SetText("W – L")
    label(list, "GameFontNormal", 184, 47, 45, "RIGHT"):SetText("Win %")
    divider(list, 66, 234)
    local function make(parent, width)
        local b = line(parent, width, 33)
        b.name = label(b, "GameFontHighlight", 4, 8, 109)
        b.score = label(b, "GameFontHighlight", 112, 8, 50, "RIGHT")
        b.rate = label(b, "GameFontHighlight", 172, 8, 48, "RIGHT")
        b.glow = b:CreateTexture(nil, "BACKGROUND")
        b.glow:SetTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
        b.glow:SetAllPoints()
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(addon.className(parent.key, self.player))
            GameTooltip:AddLine("Only awards won by you or this opponent count.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self) f.selected = self.player; refresh() end)
        return b
    end
    local function update(b, r)
        b.player = r.name
        b.glow:SetShown(r.name == f.selected)
        b.name:SetText(addon.className(parent.key, r.name))
        b.score:SetText(r.wins .. " – " .. r.losses)
        b.rate:SetText(("%s%.0f%%|r"):format(r.wins >= r.losses and green or red, 100*r.wins/r.total))
    end
    f.scroll, f.entries = addon.scrollRows(list, 10, 74, 222, 316, 34, make, update)
    local name = label(detail, "GameFontNormalLarge", 16, 15, 360, "CENTER")
    local score = label(detail, "GameFontHighlightLarge", 16, 44, 360, "CENTER")
    local streak = label(detail, "GameFontHighlight", 16, 71, 360, "CENTER")
    divider(detail, 96, 367)
    local function stat(y, title)
        label(detail, "GameFontNormal", 18, y, 192):SetText(title)
        return label(detail, "GameFontHighlight", 212, y, 163, "RIGHT")
    end
    local biggest, closest = stat(110, "Biggest victory"), stat(133, "Closest defeat")
    local last = stat(156, "Last encounter")
    divider(detail, 180, 367)
    label(detail, "GameFontNormal", 18, 194, 350):SetText("Recent encounters  •  Last 30 days")
    local none = label(detail, "GameFontHighlightSmall", 18, 238, 352)
    none:SetText("Older contests are included in your score.")
    f.recent = {}
    for i=1,5 do
        local b = line(detail, 365, 34)
        b:SetPoint("TOPLEFT", 15, -218-(i-1)*34)
        addon.itemButton(b, nil, openContest)
        b.item = label(b, "GameFontHighlight", 4, 6, 230)
        b.dice = label(b, "GameFontHighlight", 235, 9, 75, "RIGHT")
        b.result = label(b, "GameFontHighlight", 310, 9, 51, "RIGHT")
        f.recent[i] = b
    end
    local function versus(d)
        return d and d.mine .. " vs " .. d.other or "—"
    end
    function f:render(record)
        local _, rows, rivals = addon.personalFame(record)
        local nemesis
        for _,opponent in ipairs(rows) do
            local deficit = opponent.losses-opponent.wins
            if deficit > 0 and (not nemesis or deficit > nemesis.losses-nemesis.wins) then nemesis = opponent end
        end
        local r = rivals[self.selected] or nemesis or rows[1]
        list:SetShown(r ~= nil)
        detail:SetShown(r ~= nil)
        empty:SetShown(not r)
        if not r then return end
        local first = not rivals[self.selected]
        self.selected = r.name
        self.scroll:render(rows)
        if first then
            for i,entry in ipairs(rows) do
                if entry == r and i > 9 then self.scroll:SetVerticalScroll((i-9)*34) end
            end
        end
        name:SetText((r == nemesis and "Nemesis  •  " or "") .. addon.className(parent.key, r.name))
        score:SetText("You  " .. green .. r.wins .. "|r    :    " .. red .. r.losses .. "|r  Rival")
        streak:SetText(r.total .. (r.total == 1 and " encounter  •  " or " encounters  •  ") .. math.abs(r.streak) .. (r.streak > 0 and " won" or " lost") .. " in a row")
        biggest:SetText(versus(r.biggest))
        closest:SetText(versus(r.closest))
        last:SetText(date("%b %d, %Y", r.at))
        none:SetShown(not r.recent)
        for i,b in ipairs(self.recent) do
            local e = r.recent and r.recent[i]
            b:SetShown(e ~= nil)
            if e then
                b.row = e.row
                b.item:SetText(addon.itemDisplay(b, e.link, e.item, 19))
                b.dice:SetText(versus(e))
                b.result:SetText(e.won and green .. "Win|r" or red .. "Loss|r")
                b.tip = date("%b %d %H:%M", e.at) .. "  •  " .. e.kind .. "  •  " .. (e.place or "Unknown location")
            end
        end
    end
    return f
end

local function buildChampions(parent, panel, label, divider)
    local f = section(parent)
    local crowns = addon.awardCard(f, "Most decorated", addon.guildTitles[1].icon, 14, 93, 328, 97)
    local reign = addon.awardCard(f, "Longest reign", 135907, 350, 93, 328, 97)
    local list = panel(f, 14, 197, 664, 302)
    label(list, "GameFontNormal", 18, 15, 149):SetText("Week starting")
    label(list, "GameFontNormal", 170, 15, 209):SetText("Roll God")
    label(list, "GameFontNormal", 404, 15, 213):SetText("The Cursed")
    divider(list, 37, 633)
    local empty = label(list, "GameFontHighlight", 15, 136, 634, "CENTER")
    empty:SetText("Earn a weekly title to start your guild’s local archive.")
    label(list, "GameFontHighlightSmall", 15, 273, 634, "CENTER"):SetText("Last known guild standings  •  Only completed weeks count toward records")
    local function make(parent, width)
        local b = line(parent, width, 31)
        b.when = label(b, "GameFontHighlight", 4, 7, 147)
        b.god = label(b, "GameFontHighlight", 156, 7, 222)
        b.peasant = label(b, "GameFontHighlight", 390, 7, 225)
        addon.itemButton(b)
        return b
    end
    local function names(t)
        return #t > 0 and table.concat(t, ", ") or "—"
    end
    local function display(b, w)
        b.when:SetText(w.at >= f.reset-86400 and green .. "This week|r" or date("%b %d, %Y", w.at))
        b.god:SetText(names(w.rollGod))
        b.peasant:SetText(names(w.lootCursed))
        b.tip = "Last seen " .. date("%b %d, %Y %H:%M", w.seen) .. "\nRoll God: " .. names(w.rollGod)
            .. "\nThe Cursed: " .. names(w.lootCursed)
    end
    f.scroll, f.entries = addon.scrollRows(list, 14, 44, 617, 217, 31, make, display)
    function f:render(db, key, now, rows)
        addon.noteChampions(db, key, now, rows)
        self.reset = addon.historySince("week", now)
        local weeks = db.champions and db.champions[key] or {}
        local most, longest = addon.championLeaders(weeks, now)
        local function show(card, leader, unit, hint)
            card.tip = leader.tip
            card.name:SetText(leader.name or "Unclaimed")
            card.detail:SetText(leader.name and leader.score .. " " .. unit .. (leader.score == 1 and "" or "s") or "Awaiting a completed week")
            card.description:SetText(hint)
        end
        show(crowns, most, "crown", "Shared crowns count for each winner")
        show(reign, longest, "consecutive week", "Missing weeks break a reign")
        empty:SetShown(#weeks == 0)
        self.scroll:render(weeks)
    end
    return f
end

function addon.buildHall(parent, panel, label, button, divider, refresh, openContest, openEpic)
    local f = section(parent)
    f.section = "Awards"
    local tab = addon.sectionTabs(f, label, refresh)
    f.awardsTab = tab("Awards", 169, 79)
    f.recordsTab = tab("Records", 250, 81)
    f.rivalriesTab = tab("Rivalries", 333, 85)
    f.championsTab = tab("Champions", 420, 105)
    f.awards = buildAwards(f, panel, label, divider)
    f.records = buildRecords(f, panel, label, button, divider, openContest, openEpic)
    f.rivalries = buildRivalries(f, panel, label, divider, refresh, openContest)
    f.champions = buildChampions(f, panel, label, divider)
    function f:render(rows, db, key, scope, now)
        for _,id in ipairs({"awards", "records", "rivalries", "champions"}) do
            self[id .. "Tab"]:update()
            self[id]:SetShown(self.section:lower() == id)
        end
        if key ~= self.key or scope ~= self.scope then self.awards.scroll:SetVerticalScroll(0) end
        if key ~= self.key then
            self.rivalries.selected = nil
            self.rivalries.scroll:SetVerticalScroll(0)
            self.champions.scroll:SetVerticalScroll(0)
        end
        self.key, self.scope = key, scope
        if self.section == "Awards" then self.awards:render(rows, db, key, scope, now)
        elseif self.section == "Records" then self.records:render(db, key, now)
        elseif self.section == "Rivalries" then self.rivalries:render(db.records[key])
        else self.champions:render(db, key, now, rows) end
    end
    return f
end
