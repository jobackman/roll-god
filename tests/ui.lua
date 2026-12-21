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
        assertEquals(i == 3, f.luck:IsShown())
        assertEquals(i ~= 1 and i ~= 3, f.list:IsShown())
        assertEquals(i <= 3, f.period:IsShown())
    end
    SlashCmdList.ROLLGOD("")
    assert(not f:IsShown())
    assertEquals(f, openOverview())
    f:Hide()
end)

test("My Luck defaults to manual when appropriate and keeps loot categories separate", function()
    local saved = RollGodDB
    RollGodDB = {records = {}, peers = {}}
    local f = openOverview()
    local v = f.luck
    local ok, err = pcall(function()
        local frame = RollGodEventFrame
        local event = frame:GetScript("OnEvent")
        f.tabs[3]:OnMouseUp("LeftButton", true)
        assert(v.chart.empty:IsShown() and not v.chart.marker:IsShown())
        for _, n in ipairs({1, 10, 11, 100}) do
            event(frame, "CHAT_MSG_SYSTEM", RANDOM_ROLL_RESULT:format(GetUnitName("player", true), n, 1, 100))
        end
        f.tabs[3]:OnMouseUp("LeftButton", true)
        assertEquals("Manual roll distribution", v.chart.title:GetText())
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
        v.cards.Loot.select:Click()
        assert(v.chart.empty:IsShown() and not bins[1].bar:IsShown())
        event(frame, "CHAT_MSG_LOOT", LOOT_ROLL_ROLLED_NEED:format(4101, 25, "[Sword]", YOU))
        event(frame, "CHAT_MSG_LOOT", LOOT_ROLL_ROLLED_GREED:format(4102, 75, "[Sword]", YOU))
        v.cards.Loot.select:Click()
        assertEquals("50.0", v.cards.Loot.average:GetText())
        assertEquals("0", v.hot.value:GetText())
        assertEquals("0", v.cold.value:GetText())
        assertEquals(2, bins[1].total)
        v.cards.Need.select:Click()
        assertEquals(1, bins[3].count)
        assertEquals(0, bins[8].count)
        v.cards.Greed.select:Click()
        assertEquals(0, bins[3].count)
        assertEquals(1, bins[8].count)
        assert(v.chart.marker:IsShown() and not v.chart.empty:IsShown())
        for i = 1, 8 do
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

test("overview distinguishes empty, provisional and shared crowns", function()
    local saved = RollGodDB
    RollGodDB = {records = {}, peers = {}}
    local ok, err = pcall(function()
        local f = openOverview()
        local crown = f.overview.crown
        assertEquals("The crown awaits", crown.name:GetText())
        local function report(index, count)
            local day = math.floor(GetServerTime()/86400)
            local group = (":%d:%d:0:0:0:0"):format(count, count*70)
            local packet = ("S:%d:%d"):format(day, count) .. group:rep(3)
            local frame = RollGodEventFrame
            frame:GetScript("OnEvent")(frame, "CHAT_MSG_ADDON", "RollGod1", packet, "GUILD", GetGuildRosterInfo(index))
            openOverview()
        end
        report(2, 19)
        assertEquals("The crown awaits", crown.name:GetText())
        assertEquals(GetGuildRosterInfo(2), f.overview.Need.name:GetText())
        report(2, 20)
        assertEquals(GetGuildRosterInfo(2), crown.name:GetText())
        report(4, 20)
        assert(crown.detail:GetText():find("Shared by 2", 1, true))
        assert(crown.tip:find(GetGuildRosterInfo(4), 1, true))
        f:Hide()
    end)
    RollGodDB = saved
    assert(ok, err)
end)
