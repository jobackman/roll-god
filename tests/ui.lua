local function openOverview()
    if not RollGodFrame or not RollGodFrame:IsShown() then SlashCmdList.ROLLGOD("") end
    RollGodFrame.tabs[1]:OnMouseUp("LeftButton", true)
    return RollGodFrame
end

test("all six tabs reuse the same window and show the appropriate period control", function()
    local f = openOverview()
    for i = 1, 6 do
        f.tabs[i]:OnMouseUp("LeftButton", true)
        assertEquals(i == 1, f.overview:IsShown())
        assertEquals(i == 4, f.luck:IsShown())
        assertEquals(i == 3, f.hall:IsShown())
        assertEquals(i == 2, f.guild:IsShown())
        assertEquals(i >= 5, f.list:IsShown())
        assertEquals(i <= 2 or i == 4 or i == 3 and f.hall.section == "Awards", f.period:IsShown())
        assertEquals(i == 5, f.historyPeriod:IsShown())
    end
    SlashCmdList.ROLLGOD("")
    assert(not f:IsShown())
    assertEquals(f, openOverview())
    f:Hide()
end)

test("the close button hides the window in combat and it can be reopened", function()
    local f = openOverview()
    local lockdown, hidePanel = InCombatLockdown, HideUIPanel
    InCombatLockdown = function() return true end
    -- The simulator doesn't enforce the live client's UIPanel combat restriction.
    HideUIPanel = function(...)
        if not InCombatLockdown() then return hidePanel(...) end
    end
    local ok, err = pcall(function()
        f.CloseButton:Click()
        assert(not f:IsShown())
        RollGodMinimapButton:Click("LeftButton")
        assert(f:IsShown())
        SlashCmdList.ROLLGOD("")
        assert(not f:IsShown())
        SlashCmdList.ROLLGOD("")
        assert(f:IsShown())
    end)
    InCombatLockdown, HideUIPanel = lockdown, hidePanel
    f:Hide()
    assert(ok, err)
end)

test("tall and short panels use only the interior of the Professions card", function()
    local f = openOverview()
    local a = C_Texture.GetAtlasInfo("Profession-overview-Card")
    for _, panel in ipairs({f.list, f.luck.chart, f.overview.crown}) do
        local found = false
        for _, t in ipairs({panel:GetRegions()}) do
            if t.GetTexture and t:GetTexture() == (a.file or a.filename) then
                local left, top, _, bottom, right = t:GetTexCoord()
                local dx = (a.rightTexCoord - a.leftTexCoord) * 16 / a.width
                local dy = (a.bottomTexCoord - a.topTexCoord) * 16 / a.height
                assert(math.abs(left - a.leftTexCoord - dx) < .0001 and math.abs(right - a.rightTexCoord + dx) < .0001)
                assert(math.abs(top - a.topTexCoord - dy) < .0001 and math.abs(bottom - a.bottomTexCoord + dy) < .0001)
                found = true
            end
        end
        assert(found)
    end
    f:Hide()
end)

test("Roll History finds linked manual dice by item, quality, result and roll-off", function()
    local saved, getItem = RollGodDB, C_Item.GetItemInfo
    RollGodDB = {records = {}, peers = {}, sharing = false}
    local f = openOverview()
    local bar, first = f.list.bar, f.list.entries[1]
    local ok, err = pcall(function()
        local frame, player = RollGodEventFrame, GetUnitName("player", true)
        local event = frame:GetScript("OnEvent")
        event(frame, "CHAT_MSG_SYSTEM", RANDOM_ROLL_RESULT:format(player, 14, 1, 100))
        local _, record = next(RollGodDB.records)
        local row = record.history[1]
        row.rollOff = {source = "Gargul", winner = player,
            item = "|cnIQ4:|Hitem:278297|h[Thundercrest Pauldrons]|h|r"}
        event(frame, "CHAT_MSG_SYSTEM", RANDOM_ROLL_RESULT:format(player, 14, 1, 100))
        f.tabs[5]:OnMouseUp("LeftButton", true)
        bar.reset:Click()
        assertEquals("Manual", first.cells[2]:GetText())
        bar:set("kind", "Roll-off")
        assertEquals(row, first.row)
        bar:set("kind", "Manual")
        bar:set("query", "thundercrest")
        bar:set("quality", 4)
        bar:set("result", "win")
        assertEquals(278297, first.id)
        assertEquals("Roll-off", first.cells[2]:GetText())
        assertEquals("Won", first.cells[4]:GetText())
        assert(first.tip:find("Awarded to " .. player, 1, true))
        row.rollOff.sr = true
        bar:set("query", "278297")
        assertEquals("SR", first.cells[2]:GetText())
        row.rollOff.winner = "Other"
        bar:set("result", "loss")
        assertEquals("Roll-off", first.cells[2]:GetText())
        assertEquals("Lost", first.cells[4]:GetText())
        assert(not row[8] and record.totals.Manual.count == 2)

        -- A guild witness supplies only an item ID, not a local hyperlink.
        local key, link = next(RollGodDB.records), row.rollOff.item
        C_Item.GetItemInfo = function(id)
            if id == 278297 then return "Thundercrest Pauldrons", link, 4 end
            return getItem(id)
        end
        row.rollOff, row[6] = nil, 11
        local signature = "R2981.242"
        RollGodDB.runs = {{key = key, id = 11, started = row[1] - 60, signature = signature}}
        RollGodDB.epicLoot = {[key] = {{award = "G", author = "12345678901234567890", at = row[1],
            signature = signature, winning = 14, observed = {[player] = {14, true}}, item = 278297}}}
        bar:set("result", "win")
        assertEquals(278297, first.id)
        bar:set("query", "pauldrons")
        assertEquals(row, first.row)
        assertEquals(link, first.itemLink)
        assert(first.tip:find("Inferred", 1, true))
        local report = RollGodDB.epicLoot[key][1]
        report.observed.Friend = {55, false}
        report.opponents, report.dice = 10, "55554443332221111009"
        first:Click("LeftButton")
        local detail = f.list.detail
        assert(detail:IsShown() and not bar:IsShown())
        assertEquals("Winner  •  You", detail.rows[1].cells[4]:GetText())
        assertEquals("Unknown", detail.rows[2].cells[1]:GetText())
        assertEquals("Friend", detail.rows[3].cells[1]:GetText())
        assertEquals("55", detail.rows[3].cells[3]:GetText())
        assert(detail.scrollBar:IsVisible())
        f.list:GetScript("OnMouseWheel")(f.list, -1)
        assertEquals(29, detail.scroll:GetVerticalScroll())
        assertEquals("Unknown", detail.rows[1].cells[1]:GetText())
        detail.scroll:SetVerticalScroll(detail.scroll:GetVerticalScrollRange())
        assertEquals("9", detail.rows[8].cells[3]:GetText())
        assert(f.list.summary.row == row and f.list.summary:IsVisible())
        f.list.back:Click()
        assert(bar:IsShown() and first.row == row and not row.rollOff and not row[13])
        first:Click("LeftButton")
        assertEquals(0, detail.scroll:GetVerticalScroll())
        RollGodDB.epicLoot = nil
        bar.reset:Click()
        assert(not detail:IsShown() and bar:IsShown())
    end)
    C_Item.GetItemInfo = getItem
    bar.reset:Click()
    f:Hide()
    RollGodDB = saved
    assert(ok, err)
end)

test("My Luck defaults to all rolls and keeps loot categories separate", function()
    local saved = RollGodDB
    RollGodDB = {records = {}, peers = {}}
    local f = openOverview()
    local v = f.luck
    local ok, err = pcall(function()
        local frame = RollGodEventFrame
        local event = frame:GetScript("OnEvent")
        f.tabs[4]:OnMouseUp("LeftButton", true)
        assert(v.chart.empty:IsShown() and not v.chart.marker:IsShown())
        for _, n in ipairs({1, 10, 11, 100}) do
            event(frame, "CHAT_MSG_SYSTEM", RANDOM_ROLL_RESULT:format(GetUnitName("player", true), n, 1, 100))
        end
        f.tabs[4]:OnMouseUp("LeftButton", true)
        assertEquals("All rolls", v.chart.title:GetText())
        assertEquals("30.5", v.cards.Manual.average:GetText())
        assertEquals("3", v.cold.value:GetText())
        assertEquals("1", v.hot.value:GetText())
        local bins = v.chart.bins
        assertEquals(2, bins[1].count)
        assertEquals(1, bins[2].count)
        assertEquals(1, bins[10].count)
        assert(bins[1].rim:IsShown())
        assert(not bins[3].bar:IsShown() and not bins[3].rim:IsShown())
        bins[1]:GetScript("OnEnter")(bins[1])
        assertEquals(bins[1], GameTooltip:GetOwner())
        bins[1]:GetScript("OnLeave")(bins[1])
        v.cards.Need.select:Click()
        assert(v.chart.empty:IsShown() and not bins[1].bar:IsShown())
        event(frame, "CHAT_MSG_LOOT", LOOT_ROLL_ROLLED_NEED:format(4101, 25, "[Sword]", YOU))
        event(frame, "CHAT_MSG_LOOT", LOOT_ROLL_ROLLED_GREED:format(4102, 75, "[Sword]", YOU))
        v.cards.All.select:Click()
        assertEquals("37.0", v.cards.All.average:GetText())
        assertEquals("1", v.hot.value:GetText())
        assertEquals("3", v.cold.value:GetText())
        assertEquals(6, bins[1].total)
        v.cards.Need.select:Click()
        assertEquals(1, bins[3].count)
        assertEquals(0, bins[8].count)
        v.cards.Greed.select:Click()
        assertEquals(0, bins[3].count)
        assertEquals(1, bins[8].count)
        assert(v.chart.marker:IsShown() and not v.chart.empty:IsShown())
        for i = 1, 7 do
            event(frame, "CHAT_MSG_LOOT", LOOT_ROLL_ROLLED_GREED:format(4200+i, 99, "[Sword]", YOU))
        end
        v.cards.Greed.select:Click()
        assert(bins[8].rim:IsShown())
        event(frame, "CHAT_MSG_LOOT", LOOT_ROLL_ROLLED_GREED:format(4209, 99, "[Sword]", YOU))
        v.cards.Greed.select:Click()
        assert(bins[8].bar:IsShown() and not bins[8].rim:IsShown())
    end)
    v.selected = nil
    f:Hide()
    RollGodDB = saved
    assert(ok, err)
end)

test("Guild sorting keeps crown ranks, records, selection and cached reports", function()
    local saved, count, info = RollGodDB, GetNumGuildMembers, GetGuildRosterInfo
    RollGodDB = {records = {}, peers = {}, sharing = false}
    local names = {GetUnitName("player", true), "Zara", "Ada", "Borin", "Cora"}
    GetNumGuildMembers = function() return #names end
    local mage = "|c" .. RAID_CLASS_COLORS.MAGE.colorStr .. "Ada|r"
    GetGuildRosterInfo = function(i)
        if names[i] == "Ada" then
            return "Ada-" .. GetNormalizedRealmName(), nil, nil, nil, nil, nil, nil, nil, nil, nil, "MAGE"
        end
        return names[i]
    end
    local frame = RollGodEventFrame
    local function roster() frame:GetScript("OnEvent")(frame, "GUILD_ROSTER_UPDATE") end
    local f = openOverview()
    local v = f.guild.standings
    local ok, err = pcall(function()
        local key = GetRealmName() .. ":" .. GetGuildInfo("player")
        local peers = {}
        RollGodDB.peers[key] = peers
        local function seed(name, n, avg, wins, losses, greedAvg)
            local now = math.floor(GetServerTime())
            local stats = {Need = {count = n, sum = n*avg}}
            if greedAvg then stats.Greed = {count = 4, sum = 4*greedAvg} end
            local record = {wins or 0, losses or 0}
            peers[name] = {lockout = true, day = math.floor(now/86400), received = now, week = stats, today = stats, all = stats,
                rareNeed = {week = record, today = record, all = record}}
        end
        seed("Zara", 20, 80, 2, 0)
        seed("Ada", 20, 80, 2, 1, 60.5)
        seed("Borin", 35, 40, 1, 0, 84)
        seed("Cora", 19, 99, 0, 1)
        roster()
        f.tabs[2]:OnMouseUp("LeftButton", true)
        f.period:GetTabButton(2):Click()
        assertEquals("Ada", v.entries[1].player)
        assertEquals(mage, v.entries[1].cells[1]:GetText())
        assertEquals("Zara", v.entries[2].player)
        assertEquals("—", v.entries[1].cells[2]:GetText()) -- legacy reporter has no score
        assert(not v.entries[1].tint:IsShown() and not v.entries[1].badge:IsShown())
        assertEquals("80.0", v.entries[1].cells[3]:GetText())
        assertEquals("60.5", v.entries[1].cells[4]:GetText())
        assertEquals("—", v.entries[2].cells[4]:GetText())
        assert(v.entries[1].tip:find("Received"))
        v.entries[1]:Click()
        assert(v.detail:IsVisible())
        assertEquals(mage, v.playerName:GetText())
        assert(v.legacy:GetText():find("No weekly score report", 1, true))
        v.back:Click()
        v.headers[3]:Click() -- Need average descending
        assertEquals("Cora", v.entries[1].player)
        v.headers[3]:Click()
        assertEquals("Borin", v.entries[1].player)
        v.headers[4]:Click() -- Greed average descending, then ascending
        assertEquals("Borin", v.entries[1].player)
        assertEquals("Ada", v.entries[2].player)
        v.headers[4]:Click()
        assertEquals("Ada", v.entries[1].player)
        assertEquals("Borin", v.entries[2].player)
        for i = 1, 8 do
            names[#names+1] = "Guildmate " .. i
            seed(names[#names], 4, 25)
        end
        roster()
        v.headers[1]:Click()
        assert(v.scrollBar:IsShown())
        local first = v.entries[1].player
        v.scroll:GetScript("OnMouseWheel")(v.scroll, -1)
        local offset = v.scroll:GetVerticalScroll()
        assert(offset > 0 and v.entries[1].player ~= first)
        v.how:Click()
        v.guide.back:Click()
        assertEquals(offset, v.scroll:GetVerticalScroll())
        local clicked = v.entries[2].cells[1]:GetText()
        v.entries[2]:Click()
        assertEquals(clicked, v.playerName:GetText())
        v.back:Click()
        assertEquals(offset, v.scroll:GetVerticalScroll())
        f.period:GetTabButton(3):Click()
        assert(not v.how:IsShown() and not v.guide:IsShown())
        assertEquals("Rank", v.headers[2].label:GetText())
        assertEquals("Loot avg", v.headers[6].label:GetText())
        assertEquals("1", v.entries[1].cells[2]:GetText())
        f.period:GetTabButton(2):Click()
    end)
    GetNumGuildMembers, GetGuildRosterInfo = count, info
    RollGodDB = saved
    v.key = nil
    f:Hide()
    roster()
    assert(ok, err)
end)

test("Guild Epic Loot shares by default and can be turned off independently", function()
    local originalDB, info = RollGodDB, GetGuildRosterInfo
    RollGodDB = {records = {}, peers = {}}
    local function roster() A_Admin.FireEvent("GUILD_ROSTER_UPDATE") end
    GetGuildRosterInfo = function(i)
        if i == 2 then return info(i), nil, nil, nil, nil, nil, nil, nil, nil, nil, "HUNTER" end
        return info(i)
    end
    roster()
    local f = openOverview()
    local ok, err = pcall(function()
        local sender = GetGuildRosterInfo(2)
        local colored = "|c" .. RAID_CLASS_COLORS.HUNTER.colorStr .. sender .. "|r"
        local epic = f.guild.epic
        f.tabs[2]:OnMouseUp("LeftButton", true)
        f.guild.epicTab:Click()
        assert(epic:IsShown() and not f.period:IsShown())
        local at = math.floor(GetServerTime())
        local function report(serial, result, otherInstance)
            A_Admin.FireEvent("CHAT_MSG_ADDON", "RollGod2",
                ("J1:%s:%d:%d:18832:%s:%s:75:%d:%s"):format(sender, otherInstance and at - 60 or at,
                    serial, otherInstance and "R469.9" or "R409.9", result, result == "W" and 75 or 89,
                    otherInstance and "Blackwing Lair" or "Molten Core"),
                "GUILD", sender)
        end
        -- First day of a lockout: only last week's loot is available.
        at = at - 7 * 86400
        report(6, "W")
        f.guild.epicTab:Click()
        assert(epic.entries[1].divider:IsShown() and not epic.entries[1].row)
        assert(epic.entries[2].row and epic.reports[1].roll:GetText() == "75")
        at = at + 7 * 86400
        report(1, "W")
        assert(RollGodDB.epicLoot)
        report(2, "L")
        report(3, "W", true)
        A_Admin.FireEvent("CHAT_MSG_ADDON", "RollGod2",
            ("J3:%s:%d:4:18832:R409.9:L:75:30:1:30:Molten Core"):format(sender, at - 120), "GUILD", sender)
        f.guild.epicTab:Click()
        assertEquals(colored, epic.entries[1].reporters:GetText())
        assertEquals(colored, epic.entries[2].reporters:GetText())
        assertEquals(colored, epic.reports[1].author:GetText())
        -- The same item, place, time and reporter are not enough to merge two awards.
        assertEquals(epic.entries[1].context:GetText(), epic.entries[2].context:GetText())
        assertEquals(epic.entries[1].itemRef, epic.entries[2].itemRef)
        assert(epic.entries[1].row ~= epic.entries[2].row)
        assertEquals("75", epic.reports[1].roll:GetText())
        assert(not epic.reports[1].tint:IsShown())
        assertEquals("Rolls (total unknown)", epic.rolls.title:GetText())
        assertEquals("89, 75", epic.rolls.values:GetText())
        assert(not epic.reports[2]:IsShown())
        epic.entries[2]:Click("LeftButton")
        assert(epic.reports[1].tint:IsShown())
        assertEquals("75", epic.reports[1].roll:GetText())
        assert(epic.entries[4].context:GetText():find("Roll-off", 1, true))
        epic.entries[4]:Click("LeftButton")
        assertEquals("75, 30", epic.rolls.values:GetText())
        local id = "12345678901234567890:" .. (at - 180) .. ":0"
        A_Admin.FireEvent("CHAT_MSG_ADDON", "RollGod2",
            "J4:" .. id .. ":18832:R409.9:S:0:0:0::Molten Core", "GUILD", sender)
        f.guild.epicTab:Click()
        assert(epic.entries[5].divider:IsShown() and not epic.entries[5].row)
        A_Admin.FireEvent("CHAT_MSG_ADDON", "RollGod2", "JN:" .. id .. ":W00:" .. sender, "GUILD", sender)
        f.guild.epicTab:Click()
        epic.entries[5]:Click("LeftButton")
        assert(epic.entries[5].context:GetText():find("SR", 1, true))
        assertEquals(colored, epic.entries[5].reporters:GetText())
        assertEquals("Awarded", epic.rolls.title:GetText())
        assertEquals(colored, epic.rolls.values:GetText())
        assertEquals(colored, epic.reports[1].author:GetText())
        assert(not epic.reports[2]:IsShown())
        SlashCmdList.ROLLGOD("settings")
        local sharing = f.list.settings.epicSharing
        assert(sharing:GetChecked())
        sharing:Click()
        assert(RollGodDB.shareEpicLoot == false and f.list.settings.sharing:GetChecked())
        report(5, "W")
        f.tabs[2]:OnMouseUp("LeftButton", true)
        assert(epic.entries[6].divider:IsShown() and not epic.entries[6].itemRef)
        assert(epic.entries[7].row and not epic.entries[7].divider:IsShown())
        sharing:Click()
        for i, mode in ipairs({"M", "O"}) do
            local award = "1234567890123456789" .. i .. ":" .. (at + i) .. ":0"
            A_Admin.FireEvent("CHAT_MSG_ADDON", "RollGod2",
                "J4:" .. award .. ":18832:R409.9:" .. mode .. ":90:90:1:37:Molten Core", "GUILD", sender)
            A_Admin.FireEvent("CHAT_MSG_ADDON", "RollGod2", "JN:" .. award .. ":L37" .. mode .. ":" .. sender, "GUILD", sender)
            f.guild.epicTab:Click()
            epic.entries[1]:Click("LeftButton")
            assert(epic.entries[1].context:GetText():find(mode .. "S", 1, true))
            assert(epic.reports[1].spec:GetText():find(mode .. "S", 1, true))
        end
        f.guild.standingsTab:Click()
        assert(f.period:IsShown() and not epic:IsShown())
    end)
    RollGodDB, GetGuildRosterInfo = originalDB, info
    f.guild.section = "Standings"
    f:Hide()
    roster()
    assert(ok, err)
end)

test("overview distinguishes vacant, earned and shared crowns", function()
    local saved = RollGodDB
    RollGodDB = {records = {}, peers = {}}
    local ok, err = pcall(function()
        local f = openOverview()
        local crown = f.overview.crown
        assertEquals("The crown awaits", crown.name:GetText())
        assertEquals("Personal Spotlight", f.overview.spotlight:GetText())
        assert(not f.overview.featured[1].link:IsShown())
        assertEquals("No loot rolls yet", f.overview.rollStory.title:GetText())
        local frame = RollGodEventFrame
        local event = frame:GetScript("OnEvent")
        event(frame, "CHAT_MSG_LOOT", LOOT_ROLL_ROLLED_NEED:format(5101, 25, "[Sword]", YOU))
        event(frame, "CHAT_MSG_LOOT", LOOT_ROLL_ROLLED_GREED:format(5102, 75, "[Sword]", YOU))
        openOverview()
        assertEquals("50.0", f.overview.featured[1].name:GetText())
        assertEquals("75", f.overview.featured[2].name:GetText())
        assertEquals("Latest Loot Rolls", f.overview.rollStory.title:GetText())
        local trail = f.overview.rollStory.detail:GetText()
        local need = trail:find("UI-GroupLoot-Dice-Up:16:16|t |cffffffff25|r", 1, true)
        local greed = trail:find("UI-GroupLoot-Coin-Up:16:16|t |cffffffff75|r", 1, true)
        assert(need and greed and need < greed)
        f.overview.openLuck:Click()
        assert(f.luck:IsShown() and f.period:IsShown())
        assertEquals("All rolls", f.luck.chart.title:GetText())
        f.luck.selected = nil
        openOverview()
        local function report(index, count, wins, losses)
            local day = math.floor(GetServerTime()/86400)
            local group = (":%d:%d:0:0:0:0"):format(count, count*70)
            local packet = ("S:%d:%d"):format(day, count) .. group:rep(3)
            local frame = RollGodEventFrame
            local sender = GetGuildRosterInfo(index)
            frame:GetScript("OnEvent")(frame, "CHAT_MSG_ADDON", "RollGod2", packet, "GUILD", sender)
            if wins then
                local outcome = ("C2:%d:%d"):format(day, count) .. ((":%d:%d"):format(wins, losses)):rep(3)
                frame:GetScript("OnEvent")(frame, "CHAT_MSG_ADDON", "RollGod2", outcome, "GUILD", sender)
                local reset = math.floor((GetServerTime() + C_DateAndTime.GetSecondsUntilWeeklyReset() - 604800)/60)
                local p = ("P5:%d:%d:%d:0:0:%d:%d:%d:%d:0:0:0:0:0:0:%d:%d:%d:0:0"):format(
                    day, count, reset, wins, wins+losses, 70*(wins+losses), losses, wins, losses == 0 and wins or 0, losses)
                local cost = losses == 5 and 8 or 5
                if losses == 5 then p = p:gsub(":0:0$", ":0:10") end
                p = p .. (":%d:%d:0"):format(wins*25, losses*cost)
                frame:GetScript("OnEvent")(frame, "CHAT_MSG_ADDON", "RollGod2", p, "GUILD", sender)
            end
            openOverview()
        end
        report(2, 2)
        assertEquals(GetGuildRosterInfo(2), f.overview.featured[1].name:GetText())
        assertEquals("75", f.overview.featured[2].name:GetText())
        assert(not f.overview.featured[2].link:IsShown())
        report(2, 19)
        assertEquals("The crown awaits", crown.name:GetText())
        report(2, 19, 1, 0)
        assertEquals(GetGuildRosterInfo(2), crown.name:GetText())
        report(4, 2, 1, 0)
        assert(crown.detail:GetText():find("Shared by 2", 1, true))
        assert(crown.tip:find(GetGuildRosterInfo(4), 1, true))
        report(2, 19, 1, 1)
        assertEquals(GetGuildRosterInfo(2), crown.name:GetText())
        report(2, 19, 2, 3)
        report(4, 5, 0, 5)
        assertEquals(GetGuildRosterInfo(2), crown.name:GetText())
        assertEquals("The Cursed", f.overview.featured[1].title:GetText())

        RollGodDB = {records = {}, peers = {}}
        event(frame, "CHAT_MSG_LOOT", LOOT_ROLL_ROLLED_NEED:format(5103, 1, "[Sword]", YOU))
        event(frame, "CHAT_MSG_LOOT", LOOT_ROLL_ROLLED_GREED:format(5104, 24, "[Sword]", YOU))
        openOverview()
        local cards = f.overview.featured
        assertEquals("Cold Snap", cards[1].title:GetText())
        assertEquals("2 consecutive loot rolls", cards[1].detail:GetText())
        event(frame, "CHAT_MSG_LOOT", LOOT_ROLL_ROLLED_GREED:format(5105, 100, "[Sword]", YOU))
        openOverview()
        assertEquals("Dice Whiplash", cards[1].title:GetText())
        assertEquals("1 & 100", cards[1].name:GetText())
        assertEquals("100", cards[2].name:GetText())
        report(2, 2)
        assertEquals("Dice Whiplash", cards[2].title:GetText())
        assert(not cards[2].link:IsShown())
        f:Hide()
    end)
    RollGodDB = saved
    assert(ok, err)
end)
