test("demo scenarios change only the window and real rolls still reach the live record", function()
    local saved = RollGodDB
    local live = {records = {}, peers = {}, runs = {}, sharing = false}
    RollGodDB = live
    local cmd = SlashCmdList.ROLLGOD
    local ok, err = pcall(function()
        cmd("demo")
        local f = RollGodFrame
        local function tab(i) f.tabs[i]:OnMouseUp("LeftButton", true) end
        assert(f:IsShown())
        tab(1)
        assertEquals("The Lucky Few", f.heading:GetText())
        tab(2)
        assert(f.guild.total > 9 and f.guild.nextPage:IsShown())
        tab(3)
        assert(f.luck.chart.bins[1].total > 20)
        tab(4)
        assertEquals(9, #f.adventures.runs)
        local raid = f.adventures.current
        assert(raid.ended - raid.started == 8100 and f.adventures.more:IsShown())
        tab(5)
        assert(f.list.last > 10)
        tab(6)
        assert(f.list:IsShown() and RollGodDB.sharing == false)
        tab(1)
        cmd("demo tie")
        assert(f.overview.crown.detail:GetText():find("Shared by 2", 1, true))
        cmd("demo close")
        assert(f.overview.crown.detail:GetText():find("19 / 20", 1, true))
        cmd("demo empty")
        tab(4)
        assert(f.adventures.empty:IsShown())
        tab(3)
        assert(f.luck.chart.empty:IsShown())
        assert(RollGodDB == live and not next(live.records) and not next(live.peers) and not next(live.runs))
        local frame = RollGodEventFrame
        frame:GetScript("OnEvent")(frame, "CHAT_MSG_SYSTEM", RANDOM_ROLL_RESULT:format(GetUnitName("player", true), 67, 1, 100))
        local record = live.records[GetRealmName() .. ":" .. GetGuildInfo("player")]
        assertEquals(1, #record.history)
        assertEquals(67, record.history[1].value)
        tab(3)
        assert(f.luck.chart.empty:IsShown())
        cmd("demo off")
        assertEquals(1, f.luck.chart.bins[7].count)
        cmd("demo")
        cmd("demo")
        assertEquals(1, f.luck.chart.bins[7].count)
        assert(not next(live.peers) and not next(live.runs))
    end)
    RollGodDB = saved
    cmd("demo off")
    RollGodFrame:Hide()
    assert(ok, err)
end)
