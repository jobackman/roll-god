local fixtureID, fixtureName = 13368, "Bonescraper"
local fixtureRef = "item:" .. fixtureID
local fixtureLink = "|cff0070dd|H" .. fixtureRef .. "|h[" .. fixtureName .. "]|h|r"

test("settings previews add local replays without recording or sharing", function()
    SlashCmdList.ROLLGOD("settings")
    local window = RollGodFrame
    local settings = window.list.settings
    settings.scroll:SetVerticalScroll(settings.scroll:GetVerticalScrollRange())
    local send, addMessage = C_ChatInfo.SendAddonMessage, DEFAULT_CHAT_FRAME.AddMessage
    local records, personal, guild = RollGodDB.records, RollGodDB.celebrations, RollGodDB.guildCelebrations
    local messages = {}
    local trap = setmetatable({}, {
        __index = function() error("preview accessed roll records") end,
        __newindex = function() error("preview wrote a roll record") end,
    })
    local ok, err = pcall(function()
        C_ChatInfo.SendAddonMessage = function() error("preview sent a guild message") end
        DEFAULT_CHAT_FRAME.AddMessage = function(_, text) messages[#messages+1] = text end
        RollGodDB.records, RollGodDB.celebrations, RollGodDB.guildCelebrations = trap, false, false
        for i, example in ipairs({{"one", "YOU DIED"}, {"guildOne", "Johan"}, {"hundred", "NOT EVEN CLOSE"},
            {"win", "NO SWEAT", "right"}, {"loss", "NOT GOOD ENOUGH", "left"},
            {"showdown", "JOHAN WINS", "right"}}) do
            settings.previews[example[1]]:Click()
            assertEquals(i, #messages)
            assert(messages[i]:find("[Roll God Preview]", 1, true))
            assert(messages[i]:find(fixtureLink, 1, true))
            local f = RollGodCelebrationBanner
            assert(f:IsShown() and f:IsMouseEnabled())
            local point, parent, relativePoint, x, y = f:GetPoint()
            assertEquals("TOP", point)
            assertEquals(UIParent, parent)
            assertEquals("TOP", relativePoint)
            assertEquals(0, x)
            assert(y < 0)
            local loserSide = example[3]
            local tied = loserSide ~= nil
            assertEquals(tied and "99 VS 99" or example[2], f.title:GetText())
            local subtitle = f.subtitle:GetText()
            assert(subtitle:find(fixtureLink, 1, true))
            assert(not f.itemButton:IsShown())
            assert(not f.left.mark:IsShown() and not f.right.mark:IsShown())
            assertEquals(tied, f.leftName:IsShown())
            assertEquals(tied, f.rightName:IsShown())
            assertEquals(example[1] == "guildOne", f.pressF:IsShown())
            assertEquals(example[1] == "guildOne", f.pressFor:IsShown())
            if tied then
                assertEquals("Johan", f.leftName:GetText())
                assertEquals("Mira Stormhand", f.rightName:GetText())
                for _, die in ipairs({f.left, f.right}) do
                    assert(die.icon:GetTexture())
                    assertEquals("99", die.value:GetText())
                end
                assert(not f.left.glow:IsShown() and not f.right.glow:IsShown())
            elseif example[1] == "one" or example[1] == "guildOne" then
                if example[1] == "guildOne" then
                    assertEquals("PRESS F", f.pressF:GetText())
                    assertEquals("For", f.pressFor:GetText())
                    local _, pressSize = f.pressF:GetFont()
                    local _, forSize = f.pressFor:GetFont()
                    assert(forSize < pressSize)
                    assertEquals("Needed on " .. fixtureLink .. "  •  rolled 1", subtitle)
                else
                    assertEquals("Johan needed on " .. fixtureLink .. "  •  rolled 1", subtitle)
                end
                assert(not f.left:IsShown() and not f.right:IsShown())
            end
            assertEquals(0, f:GetAlpha())
            local tick = f:GetScript("OnUpdate")
            if example[1] == "one" or example[1] == "guildOne" then
                assertEquals(example[1] == "one", f.oneNumber:IsShown())
                assertEquals("1", f.oneNumber:GetText())
                tick(f, .20)
                assertEquals(0, f.headline:GetAlpha())
                if example[1] == "guildOne" then
                    assert(f.pressF:GetAlpha() > 0)
                    assertEquals(0, f.pressFor:GetAlpha())
                    tick(f, .52)
                    assertEquals(1, f.pressF:GetAlpha())
                    assertEquals(1, f.pressFor:GetAlpha())
                    assertEquals(0, f.headline:GetAlpha())
                    local _, _, _, _, centerY = f.oneFace:GetPoint()
                    local centerScale = f.oneFace:GetScale()
                    tick(f, .31)
                    local _, _, _, _, raisedY = f.oneFace:GetPoint()
                    assert(raisedY > centerY and f.oneFace:GetScale() < centerScale)
                    assertEquals(1, f.pressF:GetAlpha())
                else
                    assertEquals(1, f.oneNumber:GetAlpha())
                    tick(f, .27)
                    assertEquals(0, f.headline:GetAlpha())
                    local startWidth = f.rule:GetWidth()
                    tick(f, .10)
                    assert(f.rule:GetWidth() > startWidth)
                    assertEquals(0, f.headline:GetAlpha())
                    tick(f, .20)
                end
                assert(f.headline:GetAlpha() > 0 and f.headline:GetAlpha() < 1)
                assertEquals(0, f.subtitle:GetAlpha())
                tick(f, 1.25)
                assertEquals(1, f.headline:GetAlpha())
                assertEquals(1, f.subtitle:GetAlpha())
                if example[1] == "one" then assertEquals(1, f.oneNumber:GetAlpha()) end
            else
                tick(f, .8)
                assert(not f.oneNumber:IsShown())
            end
            assertEquals(1, f:GetAlpha())
            if tied then
                assertEquals("99 VS 99", f.title:GetText())
                assert(not f.left.mark:IsShown() and not f.right.mark:IsShown())
                tick(f, .4)
                assertEquals(example[2], f.title:GetText())
                local loser = f[loserSide]
                local winner = loserSide == "left" and f.right or f.left
                assert(loser.mark:IsShown() and not winner.mark:IsShown())
                assertEquals("F", loser.mark:GetText())
                assert(loser.glow:IsShown() and winner.glow:IsShown())
                local _, goldGreen = winner.value:GetTextColor()
                local _, redGreen = loser.value:GetTextColor()
                assert(goldGreen > redGreen)
                tick(f, 2.8)
                assert(f:IsShown())
                assertEquals(1, loser:GetAlpha())
                tick(f, 1)
                assert(not f:IsShown())
            end
        end
        local f = RollGodCelebrationBanner
        settings.previews.one:Click()
        assert(not f.left.mark:IsShown() and not f.right.mark:IsShown())
        local animate = f:GetScript("OnUpdate")
        animate(f, .22)
        local _, _, _, _, centerY = f.oneFace:GetPoint()
        local centerScale = f.oneFace:GetScale()
        animate(f, .38)
        local lineWidth = f.rule:GetWidth()
        assertEquals(0, f.headline:GetAlpha())
        animate(f, .55)
        local _, _, _, _, raisedY = f.oneFace:GetPoint()
        assert(raisedY > centerY and f.oneFace:GetScale() < centerScale)
        assert(f.rule:GetWidth() > lineWidth)
        assertEquals(1, f.oneNumber:GetAlpha())
        assertEquals(1, f.headline:GetAlpha())
        animate(f, 1.65)
        assert(f:IsShown())
        assertEquals(1, f:GetAlpha())
        animate(f, .6)
        assert(f:GetAlpha() > 0 and f:GetAlpha() < 1)

        animate(f, .5)
        assert(not f:IsShown() and not f:GetScript("OnUpdate"))
        settings.previews.hundred:Click()
        assert(f:IsShown() and not f.left.mark:IsShown() and not f.right:IsShown())
        assert(f.left.glow:IsShown())
        window:Hide()
        assert(not f:IsShown() and not f:GetScript("OnUpdate"))
        local count = #messages
        local text, link = messages[count]:match("(|H(addon:RollGod:celebration:%d+)|h%[Replay%]|h)")
        assert(link)
        SetItemRef(link, text, "LeftButton", DEFAULT_CHAT_FRAME)
        assert(f:IsShown() and f.preview)
        assertEquals("hundred", f.kind)
        assertEquals(count, #messages)
        f:Hide()

        RollGodDB.records = records
        window:Show()
        RollGodDB.records = trap
        for _, title in ipairs({{"rollGod", "ROLL GOD", "The crown belongs to Johan.", "+24.6 points • 5 wins, 2 losses", "WeeklyCrown", "Johan", "is crowned"},
            {"rollPeasant", "THE CURSED", "The curse has claimed Mira Stormhand.", "-12.3 points • 1 win, 8 losses", "WeeklyCurse", "Mira Stormhand", "is now"}}) do
            settings.previews[title[1]]:Click()
            assert(f:IsShown() and f.preview and f.emblem:IsShown())
            assertEquals(title[6], f.title:GetText())
            assertEquals(title[7], f.titleIntro:GetText())
            assertEquals(title[2], f.titleRole:GetText())
            assert(f.titleIntro:IsShown() and f.titleRole:IsShown() and f.seal:IsShown())
            assert(f.emblem.icon:GetTexture():find(title[5], 1, true))
            assert(not f.itemButton:IsShown() and not f.itemButton.itemRef and not f.left:IsShown())
            assertEquals(0, f.headline:GetAlpha())
            local tick = f:GetScript("OnUpdate")
            tick(f, .95)
            assert(f.headline:GetAlpha() > 0 and f.seal:GetAlpha() > 0 and f.veils[1]:GetAlpha() > 0)
            tick(f, 1.4)
            assertEquals(1, f.headline:GetAlpha())
            assertEquals(1, f.titleRole:GetAlpha())
            assertEquals(title[4], f.subtitle:GetText())
            assert(not f.itemButton:IsShown())
            count = count + 1
            assertEquals(count, #messages)
            assert(messages[count]:find(title[3] .. " " .. title[4], 1, true) and not messages[count]:find("|Hitem:"))
            local replayText, token = messages[count]:match("(|H(addon:RollGod:celebration:%d+)|h%[Replay%]|h)")
            f:Hide()
            SetItemRef(token, replayText, "LeftButton", DEFAULT_CHAT_FRAME)
            assert(f:IsShown() and f.preview and f.kind == title[1])
            assertEquals(count, #messages)
        end
        settings.previews.hundred:Click()
        assert(not f.emblem:IsShown() and not f.seal:IsShown() and not f.titleIntro:IsShown() and not f.titleRole:IsShown())
    end)
    RollGodDB.records, RollGodDB.celebrations, RollGodDB.guildCelebrations = records, personal, guild
    C_ChatInfo.SendAddonMessage, DEFAULT_CHAT_FRAME.AddMessage = send, addMessage
    window:Hide()
    assert(ok, err)
end)

test("hover holds the fully revealed banner and exposes its item link; right-click dismisses it", function()
    SlashCmdList.ROLLGOD("settings")
    local window = RollGodFrame
    local settings = window.list.settings
    settings.scroll:SetVerticalScroll(settings.scroll:GetVerticalScrollRange())
    local playFile, playSound, stopSound = PlaySoundFile, PlaySound, StopSound
    local setItemRef, setHyperlink = SetItemRef, GameTooltip.SetHyperlink
    local getItemInfo, requestItem = C_Item.GetItemInfo, C_Item.RequestLoadItemDataByID
    local mine, guild = RollGodDB.celebrationSounds, RollGodDB.guildCelebrationSounds
    local f, wasMouseOver
    local ok, err = pcall(function()
        local hovering, played, stopped = true, 0, 0
        RollGodDB.celebrationSounds, RollGodDB.guildCelebrationSounds = true, true
        local function play()
            played = played + 1
            return true, played
        end
        PlaySoundFile, PlaySound = play, play
        StopSound = function(handle) assertEquals(stopped + 1, handle); stopped = stopped + 1 end
        settings.previews.one:Click()
        f = RollGodCelebrationBanner
        wasMouseOver = f.IsMouseOver
        f.IsMouseOver = function() return hovering end
        f:GetScript("OnMouseDown")(f, "RightButton")
        assert(not f:IsShown() and not f:GetScript("OnUpdate"))
        assertEquals(0, played)

        settings.previews.showdown:Click()
        local tick = f:GetScript("OnUpdate")
        tick(f, .8)
        assertEquals("99 VS 99", f.title:GetText())
        assert(not f.itemButton:IsShown())
        tick(f, 1.1)
        tick(f, 10)
        assert(f:IsShown() and f.itemButton:IsShown())
        assertEquals("JOHAN WINS", f.title:GetText())
        assertEquals(1, f:GetAlpha())
        assertEquals(1, played)

        local tooltipItem, openedItem, itemLoaded, requested
        local resolvedRef = fixtureRef .. "::::::::60:1486::1:::::::"
        local resolvedLink = "|cnIQ3:|H" .. resolvedRef .. "|h[" .. fixtureName .. "]|h|r"
        C_Item.GetItemInfo = function(id)
            assertEquals(fixtureID, id)
            if itemLoaded then return fixtureName, resolvedLink end
        end
        C_Item.RequestLoadItemDataByID = function(id) requested = id end
        GameTooltip.SetHyperlink = function(_, ref) tooltipItem = ref end
        SetItemRef = function(ref, link, mouse)
            assertEquals(resolvedLink, link)
            assertEquals("LeftButton", mouse)
            openedItem = ref
        end
        local link = f.itemButton
        link:GetScript("OnEnter")(link)
        assertEquals(fixtureID, requested)
        assert(link:IsEventRegistered("ITEM_DATA_LOAD_RESULT") and not tooltipItem)
        link:GetScript("OnLeave")(link)
        assert(not link:IsEventRegistered("ITEM_DATA_LOAD_RESULT"))
        link:GetScript("OnEnter")(link)
        local onEvent = link:GetScript("OnEvent")
        onEvent(link, "ITEM_DATA_LOAD_RESULT", 999, true)
        assert(link:IsEventRegistered("ITEM_DATA_LOAD_RESULT") and not tooltipItem)
        itemLoaded = true
        onEvent(link, "ITEM_DATA_LOAD_RESULT", fixtureID, true)
        assert(not link:IsEventRegistered("ITEM_DATA_LOAD_RESULT"))
        assertEquals(resolvedRef, tooltipItem)
        link:Click("LeftButton")
        assertEquals(resolvedRef, openedItem)
        link:Click("RightButton", true)
        assert(not f:IsShown() and not GameTooltip:IsShown())
        assertEquals(1, stopped)

        hovering = false
        settings.previews.one:Click()
        tick = f:GetScript("OnUpdate")
        tick(f, 3.2)
        assert(f:GetAlpha() < 1 and f.itemButton:IsShown())
        hovering = true
        tick(f, 2)
        assert(f:IsShown())
        assertEquals(1, f:GetAlpha())
        hovering = false
        tick(f, .5)
        assert(f:IsShown() and f:GetAlpha() < 1)
        tick(f, .5)
        assert(not f:IsShown() and not f.itemButton:IsShown())
        assertEquals(2, stopped)
    end)
    if f then
        f:Hide()
        f.IsMouseOver = wasMouseOver
    end
    PlaySoundFile, PlaySound, StopSound = playFile, playSound, stopSound
    SetItemRef, GameTooltip.SetHyperlink = setItemRef, setHyperlink
    C_Item.GetItemInfo, C_Item.RequestLoadItemDataByID = getItemInfo, requestItem
    RollGodDB.celebrationSounds, RollGodDB.guildCelebrationSounds = mine, guild
    window:Hide()
    assert(ok, err)
end)

test("personal and guild cues default on, play once at reveal and mute independently", function()
    local mine, guild = RollGodDB.celebrationSounds, RollGodDB.guildCelebrationSounds
    RollGodDB.celebrationSounds, RollGodDB.guildCelebrationSounds = nil, nil
    SlashCmdList.ROLLGOD("settings")
    local window = RollGodFrame
    local settings = window.list.settings
    settings.scroll:SetVerticalScroll(settings.scroll:GetVerticalScrollRange())
    local playFile, playSound = PlaySoundFile, PlaySound
    local ok, err = pcall(function()
        assert(settings.personalSounds:GetChecked() and settings.guildSounds:GetChecked())
        assert(not settings.previewStatic)
        local cues = {}
        local function record(id, channel)
            assertEquals("SFX", channel)
            assert(type(id) == "number", "only use game audio")
            cues[#cues+1] = id
            return true
        end
        PlaySoundFile, PlaySound = record, record
        local function preview(kind, forGuild)
            settings.previews[kind]:Click()
            local f = RollGodCelebrationBanner
            if forGuild then f.guild = true end
            return function(t) f:GetScript("OnUpdate")(f, t) end
        end
        local victory = SOUNDKIT.UI_ADVENTURES_ADVENTURE_SUCCESS_COMPLETE
        local death = 542372
        for i, example in ipairs({{"one", .44, death}, {"guildOne", .80, death},
            {"win", 1, victory}, {"loss", 1, SOUNDKIT.IG_QUEST_LOG_ABANDON_QUEST},
            {"showdown", 1, victory}}) do
            local tick = preview(example[1])
            tick(example[2])
            assertEquals(i-1, #cues)
            tick(.2)
            tick(.4)
            assertEquals(i, #cues)
            assertEquals(example[3], cues[i])
        end

        settings.personalSounds:Click()
        assertEquals(false, RollGodDB.celebrationSounds)
        assert(settings.guildSounds:GetChecked())
        preview("one")(1.3)
        preview("loss")(1.3)
        preview("win")(1.3)
        assertEquals(5, #cues)
        preview("showdown")(1.3)
        assertEquals(6, #cues)
        assertEquals(victory, cues[6])

        settings.personalSounds:Click()
        settings.guildSounds:Click()
        assertEquals(false, RollGodDB.guildCelebrationSounds)
        SlashCmdList.ROLLGOD("settings")
        assert(settings.personalSounds:GetChecked() and not settings.guildSounds:GetChecked())
        preview("guildOne")(1.3)
        preview("showdown")(1.3)
        preview("hundred")(1.3)
        assertEquals(6, #cues)
        preview("win")(1.3)
        preview("one")(1.3)
        assertEquals(8, #cues)
        assertEquals(victory, cues[7])
        assertEquals(death, cues[8])

        for i, example in ipairs({{"rollGod", victory}, {"rollPeasant", 540736}}) do
            preview(example[1], true)(1.3) -- Guild cues are still muted.
            local tick = preview(example[1])
            tick(.75)
            assertEquals(7+i, #cues)
            tick(.02)
            tick(.50)
            assertEquals(8+i, #cues)
            assertEquals(example[2], cues[8+i])
        end

        settings.guildSounds:Click()
        settings.personalSounds:Click()
        preview("rollGod")(1.3)
        preview("rollPeasant")(1.3)
        assertEquals(10, #cues)
        preview("rollGod", true)(1.3)
        assertEquals(victory, cues[11])
        preview("rollPeasant", true)(1.3)
        assertEquals(12, #cues)
        assertEquals(540736, cues[12])
    end)
    PlaySoundFile, PlaySound = playFile, playSound
    RollGodDB.celebrationSounds, RollGodDB.guildCelebrationSounds = mine, guild
    window:Hide()
    assert(ok, err)
end)
