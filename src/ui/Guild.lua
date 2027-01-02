local _, addon = ...
local function className(key, name)
    local class = addon.guildClass(key, name)
    local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    return color and color.colorStr and "|c" .. color.colorStr .. name .. "|r" or name
end
addon.className = className

local function rollAverage(stats)
    if (stats.count or 0) > 0 then return stats.sum / stats.count end
end

local function averageText(value)
    return value and ("%.1f"):format(value) or "—"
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

local scoreSheen = "loottoast-sheen"
local function scoreTexture(parent)
    local t = parent:CreateTexture(nil, "BACKGROUND")
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(scoreSheen) then
        t:SetAtlas(scoreSheen)
    else
        t:SetTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
    end
    t:SetBlendMode("ADD")
    return t
end

local function buildEpicLoot(view, panel, label, divider, refresh)
    local unnamedRecipient = "Not listed"
    local recipientPrivacy = "Non-guild names stay private. Guildmate names may arrive separately."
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
        if recipient then names[1] = className(f.key, recipient)
        elseif r.award then names[1] = unnamedRecipient end
        for _, report in ipairs(group.reports) do
            if not recipient and not r.award and not seen[report.author] then
                names[#names + 1] = className(f.key, report.author)
                seen[report.author] = true
            end
        end
        for n = math.min(2, #names), 1, -1 do
            local extra = #names > n and (" +" .. (#names - n)) or ""
            b.reporters:SetText(table.concat(names, ", ", 1, n) .. extra)
            local measure = b.reporters.GetUnboundedStringWidth or b.reporters.GetStringWidth
            if not measure or measure(b.reporters) <= b.reporters:GetWidth() then break end
        end
        local kind = r.award == "S" and "SR" or r.award == "M" and "MS" or r.award == "O" and "OS"
            or r.value == 0 and "Awarded"
            or r.rollOff and "Roll-off" or r.award == "D" and "Greed" or "Need"
        b.context:SetText(r.place .. "  •  " .. date("%b %d %H:%M", r.at) .. "  •  " .. kind)
        b.tip = "Click to see the contest details. Shift-click to link the item."
        if r.award and not recipient then b.tip = b.tip .. "\n" .. recipientPrivacy end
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
    local function showRolls(r, recipient)
        if r.value == 0 then
            rolls.title:SetText("Awarded")
            rolls.values:SetText(recipient and className(f.key, recipient) or unnamedRecipient)
            rolls.tip = "No verified roll pool available."
            if not recipient then rolls.tip = rolls.tip .. "\n" .. recipientPrivacy end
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
        local b = selectable(parent, 0, 0, width, 26)
        b.tint = scoreTexture(b)
        b.tint:SetSize(width, 27)
        b.tint:SetPoint("CENTER", b, "CENTER", 28, -1)
        b.tint:SetVertexColor(.29, .20, .08)
        b.author = label(b, "GameFontNormal", 0, 7, width - 63)
        b.spec = label(b, "GameFontHighlightSmall", width - 61, 8, 24)
        b.roll = label(b, "GameFontHighlight", width - 35, 7, 29, "RIGHT")
        divider(b, 25, width)
        return b
    end
    f.reportScroll, f.reports = addon.scrollRows(detail, 13, 182, 195, 165, 27, makeReport, function(b, r)
        b.tint:SetShown(r.won)
        b.author:SetText(className(f.key, r.author))
        b.roll:SetText(r.value == 0 and "" or r.value)
        local spec = r.spec == "M" and "MS" or r.spec and "OS"
        b.spec:SetText(spec or "")
        b.tip = date("%b %d %H:%M", r.at)
        if r.observedBy then b.tip = "Observed by " .. r.observedBy .. "\n" .. b.tip end
        if r.spec == "X" then b.tip = b.tip .. "\nOff-spec roll outside the winning pool." end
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
        if self.focus then
            for i,group in ipairs(groups) do
                if group == chosen then self.scroll:SetVerticalScroll(math.min((i-1)*48, self.scroll:GetVerticalScrollRange())) end
            end
            self.focus = nil
        end
        if not chosen then return end
        local latest = chosen.reports[1]
        heading:SetText(latest.award == "S" and "Soft reserve" or latest.award == "M" and "Main spec"
            or latest.award == "O" and "Off spec" or latest.award == "G" and "Gargul award"
            or latest.award == "D" and "Greed award" or latest.rollOff and "Roll-off reports" or "Need reports")
        itemText:SetText(addon.itemDisplay(item, nil, latest.item, 18))
        local difficultyID = tonumber(latest.signature:match("%.(%d+)$"))
        local difficultyName = GetDifficultyInfo and GetDifficultyInfo(difficultyID)
        place:SetText(latest.place)
        difficulty:SetText(difficultyName or "")
        coverage:SetText(latest.value == 0 and "Gargul confirmed this award. No verified roll pool available."
            or #chosen.reports > 1 and "Likely same contest: matching dice and time. Hover Rolls for all available dice."
            or "Hover Rolls for all available dice, or a report for its time.")
        showRolls(latest, addon.epicRecipient(chosen.reports))
        self.reportScroll:render(addon.epicParticipants(chosen.reports))
    end
    return f
end

local function signed(value)
    return value == 0 and "0.0" or ("%+.1f"):format(value/10)
end

local function streakText(run)
    if not run or run == 0 then return "—" end
    return run > 0 and ("|cffffd159W%d|r"):format(run) or ("|cffd3a6ffL%d|r"):format(-run)
end

local function scoreBreakdown(entry)
    local s, score = entry.components, entry.score
    if not s then return "No weekly score report. Older clients can still share Need and Greed averages." end
    if not score then return "Older report: item-level scoring unavailable." end
    local dice = s.count > 0 and ("%.1f average across %d eligible rolls"):format(s.sum/s.count, s.count)
        or "No eligible dice"
    return ("Contested incl. competition: %s (%d wins)\nUncontested epics: %s\nDice: %s (%s)\nLosses incl. competition: %s (%d losses)\nDivine Favor: %s (best W%d)\nThe Curse: %s (worst L%d)"):format(
        signed(score.loot), score.wins, signed(score.bonus), signed(score.dice), dice,
        signed(-s.penalty), score.losses, signed(s.favor), s.bestWin, signed(-s.curse), s.drought)
end

local columns = {
    -- Shared layout; the weekly-only columns become legacy stats in other periods.
    {10, 174, "name", "Player"},
    {184, 77, "score", "Score", "rank", "Rank"},
    {261, 65, "need", "Need"},
    {326, 65, "greed", "Greed"},
    {391, 82, "ms", "MS", "count", "Rolls"},
    {473, 82, "sr", "SR", "average", "Loot avg"},
    {555, 79, "streak", "Streak", "wins", "Wins"},
}

local tips = {
    score = "Weekly points. * = provisional. Click to reverse sorting. See How to score for an example.",
    need = "Average of recorded Need dice, including rolls that don't count toward the score.",
    greed = "Average of recorded Greed dice. Greed does not affect the weekly score.",
    ms = "Average on verified contested Rare+ main-spec roll-offs in dungeons and raids.",
    sr = "Average on verified contested Rare+ soft-reserve roll-offs in dungeons and raids.",
    streak = "Current consecutive contested wins (W) or losses (L). Click to switch between longest winning and losing streaks.",
    wins = addon.crownRule,
}

local function weeklyTitle(entry)
    local id = entry.crown and "rollGod" or entry.peasant and "lootCursed"
    if id then return addon.awardRules.byID[id] end
end

local function avg(count, sum)
    if count and count > 0 then return sum/count end
end

local function weeklyTotal(entry)
    local s = entry.score
    if s and (s.ranked or s.bonus > 0 or entry.components.count > 0) then return s.total end
end

local function values(entry)
    local r, s = entry.row, entry.components
    return {
        name=r.name, need=rollAverage(r.Need), greed=rollAverage(r.Greed),
        score=weeklyTotal(entry), ms=s and avg(s.msCount, s.msSum), sr=s and avg(s.srCount, s.srSum),
        streak=entry.score and s.winRun-s.lossRun, rank=r.rank, count=r.count, average=r.count > 0 and r.average or nil,
        wins=r.crown and r.wins or nil,
    }
end

local function scoreGlow(entry, low, high)
    local score = entry.score
    if not score or not score.ranked or score.total == 0 then return end
    -- Normalize each side separately so the purple peak isn't washed out by
    -- a larger positive score. Strength follows score, not visible row.
    return score.total / (score.total > 0 and high or -low)
end

local function buildPlayerDetail(detail, body, panel, label, divider)
    local name = label(detail, "GameFontNormalLarge", 20, 19, 255)
    local source = label(detail, "GameFontHighlightSmall", 20, 44, 255)
    local sheen = scoreTexture(detail)
    -- Panel artwork occupies BORDER; keep the glow above it and below the labels.
    sheen:SetDrawLayer("ARTWORK")
    sheen:SetSize(410, 65)
    sheen:SetPoint("TOP", 66, -5)
    local headline = label(detail, "GameFontNormalLarge", 267, 16, 262, "CENTER")
    local subtitle = label(detail, "GameFontHighlight", 267, 43, 262, "CENTER")
    detail.subtitle = subtitle
    local mathPanel = panel(body, 15, 5, 345, 221)
    local rolls = panel(body, 368, 5, 281, 221)
    local heading = mathPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    heading:SetPoint("TOPLEFT", 16, -14)
    local unit = label(mathPanel, "GameFontNormal", 247, 14, 82, "RIGHT")
    divider(mathPanel, 35, 319)
    local parts = {}
    for i = 1, 6 do
        local y = 49 + (i-1)*28
        parts[i] = {
            title = label(mathPanel, "GameFontHighlight", 17, y, 215),
            value = label(mathPanel, "GameFontNormalLarge", 239, y, 89, "RIGHT"),
            note = label(mathPanel, "GameFontHighlightSmall", 17, y+21, 312),
        }
    end
    label(rolls, "GameFontNormal", 15, 14, 99):SetText("Roll type")
    label(rolls, "GameFontNormal", 116, 14, 77, "RIGHT"):SetText("Average")
    label(rolls, "GameFontNormal", 198, 14, 65, "RIGHT"):SetText("Rolls")
    divider(rolls, 35, 255)
    local dice = {}
    for i, kind in ipairs({"Need", "Greed", "MS", "SR"}) do
        local row = selectable(rolls, 9, 44+(i-1)*41, 263, 38)
        row.tip = tips[kind:lower()]
        local icon = addon.lootRollIcons[kind]
        if icon then
            local t = row:CreateTexture(nil, "ARTWORK")
            t:SetTexture(icon)
            t:SetSize(24, 24)
            t:SetPoint("LEFT", 4, 0)
        end
        label(row, "GameFontHighlight", 34, 12, 72):SetText(kind)
        row.average = label(row, "GameFontHighlightLarge", 108, 10, 76, "RIGHT")
        row.count = label(row, "GameFontHighlight", 190, 12, 64, "RIGHT")
        dice[i] = row
    end
    local status = label(body, "GameFontNormal", 19, 240, 626, "CENTER")
    local eligibility = label(body, "GameFontHighlightSmall", 19, 263, 626, "CENTER")
    divider(body, 283, 622)
    local legacy = label(body, "GameFontHighlight", 19, 296, 626, "CENTER")

    local function part(i, title, value, note)
        local p = parts[i]
        p.title:SetText(title or "")
        p.value:SetText(value or "")
        if tostring(value):sub(1, 1) == "-" then p.value:SetTextColor(.83, .65, 1)
        else p.value:SetTextColor(1, .82, 0) end
        p.note:SetText(note or "")
    end
    function detail:render(entry, key, weekly)
        local r, s, score, v = entry.row, entry.components, entry.score, entry.values
        name:SetText(className(key, r.name))
        source:SetText(report(r))
        if not score then s = nil end
        local award = weeklyTitle(entry)
        local cold = v.score and v.score < 0
        if cold then
            sheen:SetVertexColor(.17, .10, .29)
            headline:SetTextColor(.83, .65, 1)
        else
            sheen:SetVertexColor(.29, .20, .08)
            headline:SetTextColor(1, .82, 0)
        end
        headline:SetText(not weekly and "Loot average" or not s and "No score report"
            or not v.score and "Unranked this week" or signed(v.score) .. " weekly points")
        subtitle:SetText(not weekly and averageText(v.average)
            or award and ("|T%s:18:18|t %s"):format(award.icon, award.title)
            or v.score and not score.ranked and "Provisional" or "Weekly score")
        heading:SetText(weekly and "Score breakdown" or "Loot rolls")
        unit:SetText(weekly and "Points" or "Rolls")
        if weekly then
            part(1, "Contested wins", s and signed(score.loot) or "—")
            part(2, "Solo awards", s and signed(score.bonus) or "—")
            part(3, "Divine Favor", s and signed(s.favor) or "—")
            part(4, "Contested losses", s and signed(-s.penalty) or "—")
            part(5, "The Curse", s and signed(-s.curse) or "—")
            part(6, "Dice", s and signed(score.dice) or "—")
            status:SetText(s and ("Eligible rolls: %d   •   Average: %s   •   Solo awards: %d"):format(
                s.count, averageText(avg(s.count, s.sum)), (s.soloRaid or 0)+(s.soloDungeon or 0))
                or "Waiting for a current weekly report.")
            eligibility:SetText(s and ("Current streak: %s   •   Best win streak: %d   •   Worst losing streak: %d"):format(
                streakText(v.streak), s.bestWin, s.drought) or "")
        else
            for i = 2, 6, 2 do part(i) end
            part(1, "Total", r.count, "Recorded loot rolls")
            part(3, "Need", r.Need.count, "Includes rolls outside weekly scoring")
            part(5, "Greed", r.Greed.count, "Does not affect weekly scoring")
            status:SetText("Select This Week to see the weekly score breakdown.")
            eligibility:SetText("Verified MS and SR averages are available in weekly reports.")
        end
        local report = entry.components
        local counts = {r.Need.count, r.Greed.count, report and report.msCount, report and report.srCount}
        for i, field in ipairs({"need", "greed", "ms", "sr"}) do
            dice[i].average:SetText(averageText(v[field]))
            dice[i].count:SetText(counts[i] or "—")
        end
        local rank = r.rank and ((r.tied and "Shared live crown rank #" or "Live crown rank #") .. r.rank)
            or "Unranked for the live crown"
        legacy:SetText(rank .. "  •  " .. addon.crownStatus(r))
    end
    return name, headline, legacy, heading
end

local specType = {M = "Main spec", O = "Off-spec", X = "Off-spec"}
local shortRollType = {["Main spec"] = "MS", ["Off-spec"] = "OS", ["Soft reserve"] = "SR"}
local function activityRollType(drop, player)
    if player.value == 0 then return "—" end
    if player.spec == "X" then return specType.X end
    if drop.award == "S" then return "Soft reserve" end
    return specType[player.spec] or specType[drop.award] or (drop.award == "D" and "Greed")
        or (drop.rollOff and "Roll-off" or "Need")
end

local function buildEpicActivity(view, detail, label, divider)
    local function makeRow(parent, width)
        local b = selectable(parent, 0, 0, width, 42)
        addon.itemButton(b, nil, function(self) view:openEpic(detail.activityKey, self.row) end)
        b.item = label(b, "GameFontHighlight", 19, 3, 362)
        b.context = label(b, "GameFontHighlightSmall", 19, 24, 362)
        b.kind = label(b, "GameFontHighlight", 392, 11, 103, "CENTER")
        b.result = label(b, "GameFontHighlight", 501, 11, 65)
        b.roll = label(b, "GameFontHighlight", 564, 11, 54, "RIGHT")
        b.section = label(b, "GameFontNormal", 19, 12, 610)
        b.empty = label(b, "GameFontDisable", 19, 12, 610)
        divider(b, 41, width - 26)
        return b
    end
    local function updateRow(b, entry)
        local isDrop = entry.group ~= nil
        b:EnableMouse(isDrop)
        b.item:SetShown(isDrop)
        b.context:SetShown(isDrop)
        b.kind:SetShown(isDrop)
        b.result:SetShown(isDrop)
        b.roll:SetShown(isDrop)
        b.section:SetShown(entry.section ~= nil)
        b.empty:SetShown(entry.empty == true)
        if not isDrop then
            b.row, b.tip = nil, nil
            addon.itemDisplay(b)
            b.section:SetText(entry.section or "")
            b.empty:SetText("No epic loot activity reported for this player.")
            return
        end
        local drop, player = entry.group.reports[1], entry.player
        b.row = entry.group.id
        b.item:SetText(addon.itemDisplay(b, nil, drop.item, 18))
        b.context:SetText(drop.place .. "  •  " .. date("%b %d %H:%M", drop.at))
        local kind = activityRollType(drop, player)
        local icon = addon.lootRollIcons[kind]
        b.kind:SetText(icon and ("|T%s:18:18|t"):format(icon) or shortRollType[kind] or kind)
        b.result:SetText(player.spec == "X" and "Not in pool" or player.value == 0 and "Awarded"
            or player.won and "|cffffd159Won|r" or "Lost")
        b.roll:SetText(player.value > 0 and player.value or "—")
        b.tip = "Click to see who won and who rolled. Shift-click to link the item."
        if kind ~= "—" then b.tip = "Roll type: " .. kind .. "\n" .. b.tip end
        if player.spec == "X" then b.tip = b.tip .. "\nOff-spec roll outside the winning pool." end
    end
    local scroll, rows, _, body = addon.scrollRows(detail, 0, 72, 651, 330, 43, makeRow, updateRow)
    local heading = CreateFrame("Frame", nil, body)
    heading:SetAllPoints()
    divider(heading, 331, 622)
    label(heading, "GameFontNormalLarge", 19, 341, 362):SetText("Epic loot this week")
    label(heading, "GameFontNormal", 392, 344, 103, "CENTER"):SetText("Roll type")
    label(heading, "GameFontNormal", 501, 344, 65):SetText("Result")
    label(heading, "GameFontNormal", 564, 344, 54, "RIGHT"):SetText("Roll")
    label(heading, "GameFontHighlightSmall", 19, 367, 615):SetText(
        "Reported drops only  •  Not every roll counts toward the score")
    divider(heading, 385, 622)

    detail.scroll, detail.epicRows = scroll, rows
    function detail:renderActivity(db, key, now, name, weekly)
        local reset = addon.historySince("week", now)
        if key ~= self.activityKey or name ~= self.activityPlayer or reset ~= self.activityReset or not weekly then
            scroll:SetVerticalScroll(0)
        end
        self.activityKey, self.activityPlayer, self.activityReset = key, name, reset
        heading:SetShown(weekly)
        if not weekly then return scroll:render({}) end
        local weeks = {{}, {section="Last week • Does not affect this week's standings"}}
        local groups = addon.epicContests(db, key, now)
        for _, group in ipairs(groups) do
            for _, player in ipairs(addon.epicParticipants(group.reports)) do
                if player.author == name then
                    local week = weeks[group.reports[1].at >= reset and 1 or 2]
                    week[#week+1] = {group=group, player=player}
                    break
                end
            end
        end
        local entries = {}
        for _, week in ipairs(weeks) do
            if week.section then entries[#entries+1] = {section=week.section} end
            if #week == 0 then entries[#entries+1] = {empty=true} end
            for _, entry in ipairs(week) do entries[#entries+1] = entry end
        end
        scroll:render(entries, 388)
    end
    return body
end

local function buildStandings(view, panel, label, button, divider, refresh)
    local f = CreateFrame("Frame", nil, view)
    f:SetAllPoints()
    local list = panel(f, 14, 93, 664, 406)
    local title = label(list, "GameFontNormalLarge", 16, 15, 285)
    local coverage = label(list, "GameFontHighlightSmall", 283, 19, 364, "RIGHT")
    divider(list, 69, 632)
    local hint = label(list, "GameFontHighlightSmall", 50, 373, 564, "CENTER")

    local detail = panel(f, 14, 93, 664, 406)
    local back = button(detail, "Back", 557, 13, 88, function() f.selected = nil; refresh() end)
    local body = buildEpicActivity(view, detail, label, divider)
    local name, headline, legacy, heading = buildPlayerDetail(detail, body, panel, label, divider)
    f.guide = addon.buildScoreGuide(f, panel, label, button, divider, signed, function()
        f.guide:Hide()
        refresh()
    end)
    f.guide:Hide()
    local function explain()
        GameTooltip:Hide()
        list:Hide()
        detail:Hide()
        f.guide:Show()
    end
    local function helpButton(parent)
        local b = CreateFrame("Button", nil, parent)
        b:SetSize(26, 26)
        local ring = b:CreateTexture(nil, "BACKGROUND")
        ring:SetPoint("CENTER")
        ring:SetSize(30, 30) -- The reward border includes a transparent margin.
        local border = "honorsystem-bar-rewardborder-circle"
        ring:SetAtlas(border)
        local mark = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        mark:SetPoint("CENTER", 0, 1)
        mark:SetText("?")
        local highlight = b:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints(ring)
        highlight:SetAtlas(border)
        highlight:SetBlendMode("ADD")
        highlight:SetAlpha(.55)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("How to score")
            GameTooltip:AddLine("Try a roll and see how weekly points add up.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", explain)
        return b
    end
    f.how = helpButton(list)
    f.how:SetPoint("TOPLEFT", 620, -365)
    detail.how = helpButton(heading:GetParent())
    detail.how:SetPoint("LEFT", heading, "RIGHT", 6, 0)

    local headers, scroll = {}, nil
    local badgeSpace = 23
    for i, c in ipairs(columns) do
        local x, width = c[1], c[2]
        local b = selectable(list, 13+x, 39, width, 29)
        local offset = i == 1 and badgeSpace or 0
        local icon = addon.lootRollIcons[c[4]]
        if icon then
            b.icon = b:CreateTexture(nil, "ARTWORK")
            b.icon:SetTexture(icon)
            b.icon:SetSize(22, 22)
            b.icon:SetPoint("CENTER")
        else
            b.label = label(b, "GameFontNormal", offset, 8, width-offset-16, i == 1 and "LEFT" or "CENTER")
        end
        b.arrow = b:CreateTexture(nil, "ARTWORK")
        b.arrow:SetAtlas("auctionhouse-ui-sortarrow")
        b.arrow:SetSize(9, 9)
        b.arrow:SetPoint("RIGHT", -6, 0)
        b:SetScript("OnClick", function(self)
            if f.field == self.field then f.ascending = not f.ascending
            else f.ascending = self.field == "name" or self.field == "rank" end
            f.field = self.field
            scroll:SetVerticalScroll(0)
            refresh()
        end)
        headers[i] = b
    end

    local function makeRow(parent, width)
        local b = selectable(parent, 0, 0, width, 30)
        b.tint = scoreTexture(b)
        -- Center the soft streak under Player and Score, leaving the dice legible.
        b.tint:SetPoint("TOPLEFT", -111, 0)
        b.tint:SetPoint("BOTTOMRIGHT", -209, 0)
        b.playerMark = b:CreateTexture(nil, "ARTWORK")
        b.playerMark:SetPoint("LEFT", 1, 0)
        b.playerMark:SetSize(2, 20)
        b.playerMark:SetColorTexture(.9, .88, .83, .8)
        b.badge = b:CreateTexture(nil, "ARTWORK")
        b.badge:SetSize(19, 19)
        b.badge:SetPoint("LEFT", columns[1][1], 0)
        b.cells = {}
        for i, c in ipairs(columns) do
            local offset = i == 1 and badgeSpace or 0
            b.cells[i] = label(b, "GameFontHighlight", c[1]+offset, 8, c[2]-offset, i == 1 and "LEFT" or "CENTER")
        end
        b:SetScript("OnClick", function(self) f.selected = self.player; refresh() end)
        return b
    end

    local function updateRow(b, e)
        local r, score, info = e.row, e.score, e.values
        b.player, b.tip = r.name, r.name .. "\n" .. report(r)
        b.playerMark:SetShown(r.isPlayer)
        local award = weeklyTitle(e)
        b.badge:SetShown(award ~= nil)
        if award then
            b.badge:SetTexture(award.icon)
            b.tip = b.tip .. "\n" .. award.title
        end
        local glow = e.glow
        b.tint:SetShown(glow ~= nil)
        if glow then
            local light = .025 + .26 * math.abs(glow)^1.2
            if glow > 0 then b.tint:SetVertexColor(light, .72*light, .34*light)
            else b.tint:SetVertexColor(.71*light, .48*light, light) end
        end
        b.cells[1]:SetText(className(f.key, r.name) .. (r.isPlayer and " (you)" or ""))
        b.cells[3]:SetText(averageText(info.need))
        b.cells[4]:SetText(averageText(info.greed))
        if f.scope == "week" then
            b.tip = b.tip .. "\n" .. scoreBreakdown(e)
            local number = info.score
            local color = score and not score.ranked and "|cff9f9a91"
                or number and number < 0 and "|cffd3a6ff" or number and number > 0 and "|cffffd159" or "|cffffffff"
            local mark = score and not score.ranked and "*" or ""
            b.cells[2]:SetText(number and color .. signed(number) .. mark .. "|r" or "—")
            b.cells[5]:SetText(averageText(info.ms))
            b.cells[6]:SetText(averageText(info.sr))
            b.cells[7]:SetText(streakText(info.streak))
        else
            b.cells[2]:SetText(r.rank or "—")
            b.cells[5]:SetText(r.count)
            b.cells[6]:SetText(averageText(info.average))
            b.cells[7]:SetText(r.crown and (r.wins .. " / " .. (r.wins + r.losses)) or "—")
        end
    end

    scroll, f.entries, f.scrollBar = addon.scrollRows(list, 13, 76, 634, 279, 31, makeRow, updateRow)
    function f:render(rows, key, guild, scope, db, now)
        local weekly = scope == "week"
        if self.key ~= key or self.scope ~= scope then
            self.key, self.scope, self.selected = key, scope, nil
            self.field, self.ascending = weekly and "score" or "rank", not weekly
            self.guide:Hide()
            self.how:SetShown(weekly)
            detail.how:SetShown(weekly)
            scroll:SetVerticalScroll(0)
        end
        if self.guide:IsShown() then return end
        local entries, reports, low, high
        if weekly then entries, reports, low, high = addon.weeklyScoreRows(rows)
        else
            entries = {}
            for _, r in ipairs(rows) do entries[#entries+1] = {row=r} end
        end
        local selected
        for _, entry in ipairs(entries) do
            entry.values = values(entry)
            if entry.row.name == self.selected then selected = entry end
        end
        if not selected then self.selected, detail.activityPlayer = nil, nil end
        detail:SetShown(selected ~= nil)
        list:SetShown(not selected)
        if selected then
            detail:renderActivity(db, key, now, selected.row.name, weekly)
            return detail:render(selected, key, weekly)
        end
        title:SetText(guild)
        coverage:SetText(weekly and ("%d / %d score reports  •  %s"):format(reports, #rows,
            low and (signed(low) .. " to " .. signed(high) .. " ranked") or "No ranked scores") or #rows .. " reporting")
        hint:SetText(#rows == 0 and "Join a guild or wait for the guild roster."
            or weekly and "* Provisional score  •  Click a player for details"
            or "Weekly scores are under This Week  •  Click a player for details")
        if #rows > 0 and db.sharing == false then hint:SetText(hint:GetText() .. "  •  Sync off") end
        for i, c in ipairs(columns) do
            local b, field, labelText = headers[i], c[3], c[4]
            if not weekly and c[5] then field, labelText = c[5], c[6] end
            b.field = field
            if b.label then b.label:SetText(labelText) end
            b.tip = tips[field] or "Sort by " .. labelText:lower()
            b.arrow:SetShown(field == self.field)
            if self.ascending then b.arrow:SetTexCoord(0, 1, 1, 0) else b.arrow:SetTexCoord(0, 1, 0, 1) end
        end
        table.sort(entries, function(a, b)
            local av, bv = a.values[self.field], b.values[self.field]
            if av == bv then
                if av == nil and self.field == "score" and a.row.wins ~= b.row.wins then return a.row.wins > b.row.wins end
                return a.row.name < b.row.name
            end
            if av == nil or bv == nil then return av ~= nil end
            if self.ascending then return av < bv end
            return av > bv
        end)
        if weekly then
            for _, entry in ipairs(entries) do entry.glow = scoreGlow(entry, low, high) end
        end
        scroll:render(entries)
    end
    f.coverage, f.detail, f.back, f.headline, f.scoreHeader = coverage, detail, back, headline, headers[2]
    f.scroll, f.headers, f.playerName, f.legacy = scroll, headers, name, legacy
    return f
end

function addon.buildGuild(parent, panel, label, button, divider, refresh)
    local view = CreateFrame("Frame", nil, parent)
    view:SetAllPoints()
    local tab = addon.sectionTabs(view, label, refresh)
    view.section = "Standings"
    view.standingsTab = tab("Standings", 115, 98)
    view.epicTab = tab("Epic Loot", 215, 91)
    view.epic = buildEpicLoot(view, panel, label, divider, refresh)
    view.standings = buildStandings(view, panel, label, button, divider, refresh)
    function view:openEpic(key, id)
        GameTooltip:Hide()
        self.section = "Epic Loot"
        self.epic.key, self.epic.selected, self.epic.focus = key, id, true
        self.epic.scroll:SetVerticalScroll(0)
        refresh()
    end
    function view:render(rows, key, guild, scope, db, now)
        self.standingsTab:update()
        self.epicTab:update()
        local epic = self.section == "Epic Loot"
        self.epic:SetShown(epic)
        self.standings:SetShown(not epic)
        if epic then return self.epic:render(db, key, now) end
        self.standings:render(rows, key, guild, scope, db, now)
    end
    return view
end
