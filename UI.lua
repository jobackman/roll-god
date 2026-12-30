local _, addon = ...
local window, page, scope = nil, 1, "week"
local periods = {
    {"today", "Today", "Since midnight UTC."},
    {"week", "This Week", "Since the last WoW weekly reset."},
    {"all", "All Time", "Lifetime totals. Detailed highlights cover the last 30 days."},
}
local pages = {
    {"Overview", 132768}, {"Guild", 133740}, {"Hall of Fame", addon.awardRules.byID.rollGod.icon},
    {"My Luck", 237285}, {"Roll History", 134939}, {"Settings", 136243},
}
local function label(parent, font, x, y, width, align)
    local f = parent:CreateFontString(nil, "OVERLAY", font)
    f:SetPoint("TOPLEFT", x, -y)
    f:SetWidth(width)
    f:SetJustifyH(align or "LEFT")
    f:SetWordWrap(false)
    return f
end

local function button(parent, title, x, y, width, click)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 24)
    b:SetPoint("TOPLEFT", x, -y)
    b:SetText(title)
    b:SetScript("OnClick", click)
    return b
end

function addon.sectionTabs(view, label, refresh)
    return function(title, x, width)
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
end

function addon.scrollRegion(parent, x, y, width, height, step)
    -- The template creates its own bar; wire up exactly one ourselves.
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    scroll:SetPoint("TOPLEFT", x, -y)
    scroll:SetSize(width, height)
    scroll:EnableMouseWheel(true)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(width, height)
    scroll:SetScrollChild(child)
    local bar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
    bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 3, -2)
    bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 3, 2)
    ScrollUtil.InitScrollFrameWithScrollBar(scroll, bar)
    scroll:SetPanExtent(step)
    bar:Hide()
    function scroll:setContentHeight(extent)
        local size = math.max(height, extent)
        local offset = math.min(self:GetVerticalScroll(), size-height)
        child:SetHeight(size)
        self:UpdateScrollChildRect()
        self:SetVerticalScroll(offset)
        bar:SetShown(size > height)
    end
    return scroll, child, bar
end

function addon.scrollRows(parent, x, y, width, height, step, makeRow, updateRow)
    local scroll, child, bar = addon.scrollRegion(parent, x, y, width, height, step)
    local slots, items, previous = {}, {}
    for i = 1, math.ceil(height/step)+1 do slots[i] = makeRow(child, width) end
    local function draw(offset, force)
        local first = math.floor(offset/step)+1
        if not force and first == previous then return end
        previous = first
        for i, slot in ipairs(slots) do
            local index = first+i-1
            local item = items[index]
            if not force and GameTooltip:IsOwned(slot) then GameTooltip:Hide() end
            slot:SetShown(item ~= nil)
            if item then
                slot:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -(index-1)*step)
                updateRow(slot, item)
            end
        end
    end
    scroll:HookScript("OnVerticalScroll", function(_, offset) draw(offset) end)
    function scroll:render(list)
        items = list
        self:setContentHeight(#items*step)
        draw(self:GetVerticalScroll(), true)
    end
    return scroll, slots, bar
end

local function tooltip(self)
    if not self.tip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
    GameTooltip:Show()
end

-- FontStrings display link text but don't handle chat-link interactions.
-- Prefer the actual drop (suffix, bonuses, etc.) over the generic item ID.
local function itemHover(b)
    if not b.itemRef then return tooltip(b) end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(b.itemRef)
    if b.tip then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(b.tip, 1, .82, 0, true)
    end
    GameTooltip:Show()
end

function addon.itemButton(b, rightClick, rowClick)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, mouse)
        if mouse == "RightButton" then
            if rightClick then rightClick(self) end
        elseif rowClick and self.row and not IsModifiedClick() then
            rowClick(self)
        elseif self.itemRef then
            SetItemRef(self.itemRef, self.itemLink, mouse)
        end
    end)
    b:SetScript("OnEnter", itemHover)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnHide", function(self)
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end)
    b:SetScript("OnEvent", function(self, _, id, success)
        if self.pending == id then
            self:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
            if success then addon.invalidateWindow() end
        end
    end)
end

function addon.itemDisplay(b, link, id, size)
    if b.pending then b:UnregisterEvent("GET_ITEM_INFO_RECEIVED") end
    b.pending, b.itemRef, b.itemLink = nil, nil, nil
    if not id or id == 0 then return link end
    if not addon.itemID(link) then
        local name, cached = C_Item.GetItemInfo(id)
        if not cached then
            b.pending = id
            b:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        end
        local fallback = addon.defaults[id] or ("Item " .. id)
        link = name ~= "Unknown" and cached or ("|Hitem:%d|h[%s]|h"):format(id, fallback)
    end
    -- Chat capture strips color resets, including those after named colors.
    if link:match("^|cnIQ%d+:") and not link:match("|r$") then link = link .. "|r" end
    b.itemRef, b.itemLink = link:match("|H(item:[^|]+)|h"), link
    -- Render a normal quality color even on FontStrings without named colors.
    -- Keep the original link untouched for chat and modified clicks.
    local quality = tonumber(link:match("|cnIQ(%d+):"))
    local color = quality and ITEM_QUALITY_COLORS[quality]
    local display = color and (color.hex .. (link:match("|h(.-)|h") or link) .. "|r") or link
    local icon = C_Item.GetItemIconByID(id)
    return icon and ("|T%d:%d:%d|t  %s"):format(icon, size, size, display) or display
end

local cardAtlas = "Profession-overview-Card"
local card = C_Texture.GetAtlasInfo(cardAtlas)
-- Exclude the baked-in frame and bevel before stretching the artwork.
-- Only the backdrop should draw a border, regardless of panel size.
local function cardBackground(p)
    if not card then return end
    local dx = (card.rightTexCoord - card.leftTexCoord) * 16 / card.width
    local dy = (card.bottomTexCoord - card.topTexCoord) * 16 / card.height
    local bg = p:CreateTexture(nil, "BORDER")
    bg:SetPoint("TOPLEFT", 3, -3)
    bg:SetPoint("BOTTOMRIGHT", -3, 3)
    -- Use the sheet directly: these coordinates are absolute, not atlas-relative.
    bg:SetTexture(card.file or card.filename)
    bg:SetTexCoord(card.leftTexCoord + dx, card.rightTexCoord - dx,
        card.topTexCoord + dy, card.bottomTexCoord - dy)
end

local function panel(parent, x, y, w, h)
    local p = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    p:SetPoint("TOPLEFT", x, -y)
    p:SetSize(w, h)
    p:SetBackdrop({bgFile = "Interface/Tooltips/UI-Tooltip-Background",
        edgeFile = "Interface/Tooltips/UI-Tooltip-Border", edgeSize = 12,
        insets = { left = 2, right = 2, top = 2, bottom = 2 }})
    p:SetBackdropColor(.16, .105, .068, .8)
    p:SetBackdropBorderColor(.65, .46, .26)
    cardBackground(p)
    p:SetScript("OnEnter", tooltip)
    p:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return p
end

local function divider(parent, y, width)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetAtlas("RecipeList-Divider")
    t:SetSize(width, 5)
    t:SetPoint("TOP", 0, -y)
    t:SetVertexColor(.94, .72, .5, .82)
    return t
end

function addon.awardCard(parent, title, icon, x, y, width, height, hero)
    local p = panel(parent, x, y, width, height)
    local size = hero and 68 or 46
    if hero then
        local mark = p:CreateTexture(nil, "BORDER")
        mark:SetPoint("RIGHT", -30, 0)
        mark:SetSize(128, 128)
        mark:SetTexture(icon)
        mark:SetDesaturated(true)
        mark:SetBlendMode("ADD")
        mark:SetVertexColor(1, .76, .38, .16)
    end
    local art = p:CreateTexture(nil, "ARTWORK")
    art:SetSize(size, size)
    art:SetPoint("LEFT", hero and 34 or 18, 0)
    art:SetTexture(icon)
    -- The painted crown already has transparent padding.
    if not hero then art:SetTexCoord(.07, .93, .07, .93) end
    local edge = p:CreateTexture(nil, "OVERLAY")
    edge:SetPoint("CENTER", art)
    edge:SetSize(size + 6, size + 6)
    edge:SetAtlas("Professions-Slot-Frame")
    local left = hero and 126 or 79
    local w = width - left - 12
    p.icon = art
    p.title = label(p, hero and "GameFontNormalLarge" or "GameFontNormal", left, hero and 27 or 13, w)
    p.title:SetText(title)
    p.name = label(p, hero and "GameFontHighlightHuge" or "GameFontHighlightLarge", left, hero and 54 or 32, w)
    p.detail = label(p, "GameFontHighlight", left, hero and 91 or 55, w)
    p.detail:SetTextColor(.9, .78, .59)
    p.description = label(p, "GameFontHighlightSmall", left, hero and 113 or 73, w)
    return p
end

function addon.showGuildAward(card, award)
    local title = award.title
    if award.category then
        title = title .. "  •  " .. ITEM_QUALITY_COLORS[award.id].hex .. award.category .. "|r"
    end
    local winners, lines = award.winners, {award.tip}
    card.title:SetText(title)
    card.description:SetText(award.description)
    card.icon:SetTexture(award.icon)
    local extra = award.achievement and " + %d" or " + %d tied"
    local shared = award.achievement and "Earned by %d players" or "Shared by %d players"
    card.name:SetText(winners[1].name .. (#winners > 1 and extra:format(#winners-1) or ""))
    card.detail:SetText(#winners > 1 and shared:format(#winners) or winners[1].detail)
    for _, winner in ipairs(winners) do
        lines[#lines+1] = winner.name .. ": " .. winner.detail
    end
    card.tip = table.concat(lines, "\n")
end

local function buildOverview(f, openAwards, openLuck)
    local o = CreateFrame("Frame", nil, f)
    o:SetPoint("TOPLEFT", 0, -12)
    o:SetPoint("BOTTOMRIGHT")
    local crown = addon.awardRules.byID.rollGod
    o.crown = addon.awardCard(o, "The " .. crown.title, crown.icon, 14, 81, 664, 142, true)
    o.crown.description:SetText(crown.description)
    o.spotlight = label(o, "GameFontNormalLarge", 19, 236, 410)
    o.featured = {}
    for i, x in ipairs({14, 348}) do
        local card = addon.awardCard(o, "", 237285, x, 259, 330, 92)
        o.featured[i] = card
        local link = CreateFrame("Button", nil, card)
        link:SetAllPoints()
        link:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
        link:SetScript("OnEnter", function() tooltip(card) end)
        link:SetScript("OnLeave", function() GameTooltip:Hide() end)
        link:SetScript("OnClick", openAwards)
        card.link = link
    end
    label(o, "GameFontNormalLarge", 19, 365, 400):SetText("Your Roll Story")
    o.openLuck = button(o, "My Luck", 582, 360, 96, openLuck)
    local p = panel(o, 14, 388, 664, 99)
    p.title = label(p, "GameFontNormalLarge", 20, 15, 624)
    p.detail = label(p, "GameFontHighlight", 20, 41, 624)
    p.latest = label(p, "GameFontHighlightSmall", 20, 71, 624)
    o.rollStory = p
    return o
end

local function personalStory(loot)
    if not loot then return end
    if loot.ones > 0 and loot.hundreds > 0 then
        return {136129, "Dice Whiplash", "Both extremes in one period", "1 & 100",
            ("%d rolled 1  •  %d rolled 100"):format(loot.ones, loot.hundreds),
            "At least one natural 1 and one natural 100 on Need or Greed. The dice contain multitudes."}
    end
    if (loot.bestCold or 0) >= 2 then
        return {135846, "Cold Snap", "Longest streak below 25", tostring(loot.bestCold),
            loot.bestCold .. " consecutive loot rolls", "Consecutive Need or Greed rolls below 25. Someone thaw these dice."}
    end
end

local function showRollStory(p, moment, latest, count)
    local rolls = {}
    for i, roll in ipairs(latest) do
        local value = roll.value
        local color = value > 75 and "|cffffd479" or (value < 25 and "|cffff9285" or "|cffffffff")
        rolls[i] = ("|T%s:16:16|t %s%d|r"):format(addon.lootRollIcons[roll.kind], color, value)
    end
    local trail = table.concat(rolls, "     ")
    p.latest:SetShown(moment ~= nil or (#latest > 0 and scope == "all"))
    if not moment then
        p.title:SetText(#latest > 0 and "Latest Loot Rolls" or
            (count > 0 and "No recent loot rolls" or "No loot rolls yet"))
        p.latest:SetText("Last 30 days")
        local empty = scope == "today" and "No Need or Greed rolls today."
            or (scope == "week" and "No Need or Greed rolls this week."
            or "No Need or Greed rolls in the last 30 days.")
        p.detail:SetText(#latest > 0 and trail or empty)
        return
    end
    local roll = moment.roll
    if moment.kind == "hot" then
        p.title:SetText("Heating Up")
        p.detail:SetText(("Your last %d loot rolls were all above 75."):format(moment.count))
    else
        local item = roll.item and (" on " .. roll.item) or ""
        if moment.kind == "comeback" then
            p.title:SetText("The Drought Is Over")
            p.detail:SetText(("After %d contested losses, you won with a %d (%s)%s."):format(
                moment.count, roll.value, roll.kind, item))
        else
            local won = moment.kind == "closeWin"
            p.title:SetText(won and "By a Hair" or "So Close!")
            p.detail:SetText(("Rolled %d (%s) and %s by 1%s."):format(
                roll.value, roll.kind, won and "won" or "lost", item))
        end
    end
    local recent = scope == "all" and "Latest (last 30 days)" or "Latest loot rolls"
    p.latest:SetText(recent .. "   •   " .. trail)
end

local function overview(o, rows, stats, db, key, now)
    local loot = stats.Loot
    local count = loot and loot.count or 0
    local leaders, entries, leader, player = {}, {}, nil, nil
    for _, row in ipairs(rows) do
        if row.isPlayer then player = row end
        if row.rank == 1 then
            leader = leader or row
            leaders[#leaders+1] = row.name
            entries[#entries+1] = row.name .. ": " .. addon.crownStatus(row)
        end
    end
    local fallback = key == "solo" and "Join a guild to compete" or (#rows == 0 and "Waiting for guild roster" or "The crown awaits")
    o.crown.name:SetText(#leaders > 1 and (leaders[1] .. " + " .. (#leaders-1) .. " tied") or leaders[1] or fallback)
    local detail = leader and addon.crownStatus(leader) or (scope == "week" and "Positive score and a contested win required" or "One eligible win to qualify")
    if #leaders > 1 then
        detail = scope == "week" and ("%+.1f points each  •  Shared by %d"):format(leader.rankValue/10, #leaders)
            or ("%d %s each  •  Shared by %d"):format(leader.wins, leader.wins == 1 and "win" or "wins", #leaders)
    end
    if not leader and player then detail = "You: " .. addon.crownStatus(player) end
    o.crown.detail:SetText(detail)
    local rule = addon.awardRules.byID.rollGod
    o.crown.description:SetText(scope == "week" and rule.weeklyDescription or rule.description)
    o.crown.tip = addon.awardRules.tip(rule, scope) .. (#entries > 0 and "\n\n" .. table.concat(entries, "\n") or "")

    local awards = addon.featuredAwards(addon.periodAwards(rows, db, key, scope, now))
    o.spotlight:SetText(awards[1] and "Guild Spotlight" or "Personal Spotlight")
    local story = not awards[2] and personalStory(loot)
    for i, card in ipairs(o.featured) do
        local award = awards[i]
        card.link:SetShown(award ~= nil)
        if award then
            addon.showGuildAward(card, award)
            card.tip = card.tip .. "\n\nClick to see all guild awards."
        elseif story and (i == 1 or awards[1]) then
            card.icon:SetTexture(story[1])
            card.title:SetText(story[2])
            card.description:SetText(story[3])
            card.name:SetText(story[4])
            card.detail:SetText(story[5])
            card.tip = story[6]
        else
            local best = i == 2
            card.icon:SetTexture(best and 135907 or 237285)
            card.title:SetText(best and "Best loot roll" or "My loot average")
            card.description:SetText(best and "Highest Need or Greed roll" or "Mean of your Need and Greed rolls")
            card.name:SetText(count > 0 and (best and tostring(loot.max or "—") or ("%.1f"):format(loot.sum/count)) or "—")
            card.detail:SetText(count == 0 and "No loot rolls this period" or count .. (count == 1 and " loot roll" or " loot rolls"))
            card.tip = nil
        end
    end
    local moment, latest = addon.rollStory(db, db.records[key], scope, now)
    showRollStory(o.rollStory, moment, latest, count)
end

function addon.windowData(period)
    local key, guild = addon.identity()
    local now = math.floor(GetServerTime())
    return RollGodDB, key, guild, now, addon.guildRows(period, now)
end

-- Remember recent traffic even if the window hasn't been opened yet.
local receivingUntil, sharingUntil = 0, 0
local function updateActivity(indicator)
    local now = GetTime()
    if RollGodDB.sharing == false then receivingUntil, sharingUntil = 0, 0 end
    local remaining = math.max(receivingUntil, sharingUntil) - now
    if remaining <= 0 then indicator:Hide(); return end

    local receiving = now < receivingUntil
    if indicator.receiving ~= receiving then
        indicator.receiving = receiving
        indicator.text:SetText(receiving and "Receiving guild updates" or "Sharing guild updates")
    end
    indicator.dot:SetAlpha(.65 + .35 * math.sin(now * 5))
    indicator:SetAlpha(math.min(1, remaining * 3))
    indicator:Show()
end

function addon.syncActivity(direction)
    local expires = GetTime() + 4
    if direction == "receive" then receivingUntil = expires else sharingUntil = expires end
    if window and window:IsShown() then updateActivity(window.activity) end
end

local function refresh()
    local f = window
    local weeklyView = page == 3 and f.hall.section == "Champions"
    local db, key, guild, now, rows = addon.windowData(weeklyView and "week" or scope, page)
    local stats = addon.stats(db, key, scope, now)
    f.heading:SetText(page == 1 and guild or pages[page][1])
    for i, tab in ipairs(f.tabs) do tab:SetChecked(i == page) end
    -- A highlight opens its exact retained row, independently of History filters.
    local detail = page == f.list.origin
    if detail and f.list.group then
        local group = f.list.group
        local entries = addon.personalLuck(db, db.records[key], stats, scope, now).rows[group.key]
        detail = entries ~= nil
        if entries then
            group.rows = {}
            for i = #entries,1,-1 do group.rows[#group.rows+1] = entries[i] end
        end
    elseif detail then
        local found = false
        for _, row in ipairs(db.records[key] and db.records[key].history or {}) do
            if row == f.list.selected then found = true; break end
        end
        detail = found
    end
    if f.list.origin and not detail then f.list.origin, f.list.group, f.list.selected = nil, nil, nil end
    f.period:SetShown((page <= 2 or page == 4 or page == 3 and f.hall.section == "Awards") and not detail
        and not (page == 2 and f.guild.section ~= "Standings"))
    f.overview:SetShown(page == 1)
    f.luck:SetShown(page == 4 and not detail)
    f.hall:SetShown(page == 3 and not detail)
    f.guild:SetShown(page == 2)
    f.list:SetShown(detail or page >= 5)
    if detail then
        f.list:render(db, key, pages[page][1], now)
    elseif page == 1 then
        overview(f.overview, rows, stats, db, key, now)
    elseif page == 2 then
        f.guild:render(rows, key, guild, scope, db, now)
    elseif page == 3 then
        f.hall:render(rows, db, key, scope, now)
    elseif page == 4 then
        f.luck:render(stats, db, db.records[key], scope, now)
    else
        f.list:render(db, key, nil, now)
    end
    f.historyPeriod:SetShown(page == 5 and not f.list.selected)
    local total = 0
    for _, r in ipairs(rows) do total = total + r.count end
    local status = #rows == 0 and (key == "solo" and "Personal rolls only" or "Waiting for guild reports") or ("%d reporting  •  %d guild loot rolls"):format(#rows, total)
    if db.sharing == false then status = status .. "  •  Sync off" end
    f.footer:SetText(page <= 2 and status or guild)
    updateActivity(f.activity)
end

local function periodTabs(f, options, initial, selectPeriod)
    local tabs = CreateFrame("Frame", nil, f, "TabSystemTemplate")
    tabs:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 22, 2)
    tabs.minTabWidth = 100
    local selected
    for _, period in ipairs(options) do
        local id = tabs:AddTab(period[2])
        local tab = tabs:GetTabButton(id)
        tab:SetTooltipText(period[3])
        -- Keep the native inactive baseline even when the gold highlight moves.
        function tab:GetTextYOffset() return 2 end
        if period[1] == initial then selected = id end
    end
    tabs:SetTabVisuallySelected(selected)
    tabs:SetTabSelectedCallback(function(id)
        selectPeriod(options[id][1])
        refresh()
    end)
    return tabs
end

local function build()
    local f = CreateFrame("Frame", "RollGodFrame", UIParent, "ButtonFrameTemplate")
    f:Hide()
    f:SetSize(692, 552)
    f:SetPoint("CENTER", -25, 0)
    f.Inset:ClearAllPoints()
    f.Inset:SetPoint("TOPLEFT", 5, -81)
    f.Inset:SetPoint("BOTTOMRIGHT", -5, 37)
    f:SetTitle("Roll God")
    f:SetPortraitToAsset(237285)
    f:SetMovable(true)
    f:SetClampRectInsets(0, 52, 0, -34)
    f:SetClampedToScreen(true)
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    -- This is a standalone frame; the template's HideUIPanel is blocked in combat.
    f.CloseButton:SetScript("OnClick", function() f:Hide() end)
    table.insert(UISpecialFrames, f:GetName())
    f.heading = label(f, "GameFontNormalLarge", 46, 51, 435)
    f.footer = label(f, "GameFontHighlightSmall", 19, 528, 650, "CENTER")
    local activity = CreateFrame("Frame", nil, f)
    f.activity = activity
    activity:SetSize(165, 18)
    activity:SetPoint("TOPRIGHT", -22, -528)
    activity.text = activity:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    activity.text:SetPoint("TOPRIGHT")
    activity.dot = activity:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    activity.dot:SetText("•")
    activity.dot:SetPoint("RIGHT", activity.text, "LEFT", -5, 0)
    activity:SetScript("OnUpdate", updateActivity)
    activity:Hide()
    f.overview = buildOverview(f, function()
        GameTooltip:Hide()
        page, f.hall.section = 3, "Awards"
        f.hall.awards.scroll:SetVerticalScroll(0)
        refresh()
    end, function()
        page, f.luck.section, f.luck.selected = 4, "Distribution", "All"
        refresh()
    end)
    f.guild = addon.buildGuild(f, panel, label, button, divider, refresh)
    local function openContest(b)
        GameTooltip:Hide()
        f.list.origin, f.list.selected = page, b.row
        if b.entries then
            f.list.group = {key=b.key, title=b.title .. "  •  " .. (scope == "all" and "Last 30 days" or scope == "today" and "Today" or "This Week")}
            f.list.scroll:SetVerticalScroll(0)
        end
        f.list.detail.scroll:SetVerticalScroll(0)
        refresh()
    end
    f.luck = addon.buildLuck(f, panel, label, divider, refresh, openContest)
    local function openEpic(b)
        GameTooltip:Hide()
        page, f.guild.section = 2, "Epic Loot"
        local epic = f.guild.epic
        epic.key, epic.selected, epic.focus = f.hall.key, b.row, true
        epic.scroll:SetVerticalScroll(0)
        refresh()
    end
    f.hall = addon.buildHall(f, panel, label, button, divider, refresh, openContest, openEpic)
    f.list = addon.buildList(f, panel, label, button, divider, function() return page end, refresh)
    f.period = periodTabs(f, periods, scope, function(value) scope = value end)
    local historyPeriods = {periods[1], periods[2], {"all", "Last 30 Days", "All retained roll details."}}
    f.list.scope = "all"
    f.historyPeriod = periodTabs(f, historyPeriods, f.list.scope, function(value)
        f.list.scope = value
        f.list.scroll:SetVerticalScroll(0)
    end)
    f.tabs = {}
    for i, data in ipairs(pages) do
        local t = CreateFrame("Frame", nil, f, "LargeSideTabButtonTemplate")
        t:SetPoint("TOPLEFT", f, "TOPRIGHT", -3, i == 6 and -484 or -73 - (i-1)*56)
        t.Icon:SetSize(40, 40)
        t.Icon:SetTexture(data[2])
        t.tooltipText = data[1]
        t:SetCustomOnMouseUpHandler(function(_, mouse, inside)
            if mouse == "LeftButton" and inside then
                page = i
                if i == 5 then f.list.scroll:SetVerticalScroll(0) end
                refresh()
            end
        end)
        f.tabs[i] = t
    end
    f:SetScript("OnShow", refresh)
    return f
end

-- Coalesce actual roll and guild changes, not unrelated chat traffic.
function addon.invalidateWindow()
    if not window or not window:IsShown() or window.pending then return end
    window.pending = true
    C_Timer.After(.3, function()
        window.pending = nil
        if window:IsShown() then refresh() end
    end)
end

function addon.showWindow()
    window = window or build()
    window.list.scroll:SetVerticalScroll(0)
    if window:IsShown() then refresh() else window:Show() end
    return window
end

function addon.openSettings()
    page = #pages
    addon.showWindow()
end

function addon.toggleWindow()
    window = window or build()
    window:SetShown(not window:IsShown())
end
