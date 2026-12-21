test("chat and loot history merge; personal ignore is reversible from History and Settings", function()
    local saved, old, setRef = RollGodDB, C_LootHistory, SetItemRef
    RollGodDB = {records = {}, peers = {}, sharing = false}
    local ok, err = pcall(function()
        local f = RollGodEventFrame
        local event = f:GetScript("OnEvent")
        local link = "|cnIQ3:|Hitem:13368::::::::60:1486::1:::::::|h[Bonescraper]|h|r"
        local me = {playerName = "Me", state = 3, isSelf = true, roll = 69}
        local winner = {playerName = "Other", isWinner = true, state = 3, isSelf = false, roll = 76}
        local drop = {lootListKey = 91234, rollInfos = {winner, me}, winner = winner, itemHyperlink = link}
        C_LootHistory = {GetSortedInfoForDrop = function() return drop end}
        assert(f:IsEventRegistered("LOOT_HISTORY_UPDATE_DROP"))
        event(f, "CHAT_MSG_LOOT", LOOT_ROLL_ROLLED_GREED:format(91234, 69, link, GetUnitName("player", true)))
        event(f, "LOOT_HISTORY_UPDATE_DROP", 484, 91234)
        event(f, "LOOT_HISTORY_UPDATE_DROP", 484, 91234)
        local _, record = next(RollGodDB.records)
        assertEquals(1, #record.history)
        assertEquals(1, record.byItem[13368].loss)
        assertEquals(3, record.byItem[13368].quality)
        me.roll, winner.state, drop.lootListKey = nil, 0, 91235
        event(f, "LOOT_HISTORY_UPDATE_DROP", 484, 91235)
        assertEquals(2, #record.history)
        assertEquals(1, record.totals.Greed.count)
        SlashCmdList.ROLLGOD("settings")
        local window = RollGodFrame
        local list = window.list
        window.tabs[5]:OnMouseUp("LeftButton", true)
        assertEquals("Need priority", list.entries[1].cells[4]:GetText())
        assertEquals("Lost", list.entries[2].cells[4]:GetText())
        list.entries[2].expand:Click()
        assert(list.detail:IsShown())
        assertEquals("Other", list.detail.rows[1][1]:GetText())
        assertEquals("Winner", list.detail.rows[1][4]:GetText())
        assertEquals("69", list.detail.rows[2][3]:GetText())
        assertEquals("You", list.detail.rows[2][4]:GetText())
        list.back:Click()
        list.entries[1].expand:Click()
        assertEquals("Need", list.detail.rows[1][2]:GetText())
        assertEquals("—", list.detail.rows[2][3]:GetText())
        list.entries[1].expand:Click()
        assert(not list.detail:IsShown())
        local item = list.entries[2]
        local ref, text, mouse
        SetItemRef = function(...) ref, text, mouse = ... end
        item:GetScript("OnEnter")(item)
        assert(GameTooltip:GetOwner() == item)
        item:GetScript("OnLeave")(item)
        item:Click("LeftButton")
        assertEquals("item:13368::::::::60:1486::1:::::::", ref)
        assertEquals(link, text)
        assertEquals("LeftButton", mouse)
        item:Click("RightButton")
        assert(RollGodDB.filters[13368])
        assertEquals("Nothing recorded yet.", list.entries[1].cells[1]:GetText())
        assert(not list.entries[1].itemRef)
        list.showIgnored:Click()
        assertEquals(13368, list.entries[1].id)
        list.entries[1]:Click("RightButton")
        assert(not RollGodDB.filters[13368])
        list.showIgnored:Click()
        window.tabs[6]:OnMouseUp("LeftButton", true)
        list.manageButton:Click()
        assertEquals(12735, list.entries[2].id)
        list.entries[2]:Click("LeftButton")
        assert(ref:match("^item:12735"))
        list.entries[2].action:Click()
        assert(RollGodDB.filters[12735] == false)
        list.input:SetText("13368")
        list.input:GetScript("OnEnterPressed")(list.input)
        assert(RollGodDB.filters[13368])
        assertEquals(2, #record.history)
        window.tabs[5]:OnMouseUp("LeftButton", true)
    end)
    RollGodDB, C_LootHistory, SetItemRef = saved, old, setRef
    if RollGodFrame then RollGodFrame:Hide() end
    assert(ok, err)
end)
