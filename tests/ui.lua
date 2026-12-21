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
        assertEquals(i ~= 1, f.list:IsShown())
        assertEquals(i <= 3, f.period:IsShown())
    end
    SlashCmdList.ROLLGOD("")
    assert(not f:IsShown())
    assertEquals(f, openOverview())
    f:Hide()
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
