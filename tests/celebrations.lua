test("settings previews roll banners without recording or sharing", function()
    SlashCmdList.ROLLGOD("settings")
    local window = RollGodFrame
    local settings = window.list.settings
    settings.scroll:SetVerticalScroll(settings.scroll:GetVerticalScrollRange())
    local send = C_ChatInfo.SendAddonMessage
    local records = RollGodDB.records
    local trap = setmetatable({}, {
        __index = function() error("preview accessed roll records") end,
        __newindex = function() error("preview wrote a roll record") end,
    })
    local ok, err = pcall(function()
        C_ChatInfo.SendAddonMessage = function() error("preview sent a guild message") end
        RollGodDB.records = trap
        for _, example in ipairs({{"one", "YOU DIED"}, {"guildOne", "Johan"}, {"hundred", "NOT EVEN CLOSE"},
            {"win", "NEVER IN DOUBT", "right"}, {"loss", "100 WASN’T ENOUGH", "left"},
            {"showdown", "JOHAN WINS", "right"}}) do
            settings.previews[example[1]]:Click()
            local f = RollGodCelebrationBanner
            assert(f:IsShown() and not f:IsMouseEnabled())
            local point, parent, relativePoint, x, y = f:GetPoint()
            assertEquals("TOP", point)
            assertEquals(UIParent, parent)
            assertEquals("TOP", relativePoint)
            assertEquals(0, x)
            assert(y < 0)
            local loserSide = example[3]
            local tied = loserSide ~= nil
            assertEquals(tied and "100 VS 100" or example[2], f.title:GetText())
            local subtitle = f.subtitle:GetText()
            assert(subtitle:find("Foo", 1, true))
            assert(not f.left.mark:IsShown() and not f.right.mark:IsShown())
            assertEquals(tied, f.leftName:IsShown())
            assertEquals(tied, f.rightName:IsShown())
            assertEquals(example[1] == "guildOne", f.pressF:IsShown())
            if tied then
                assertEquals("Johan", f.leftName:GetText())
                assertEquals("Mira Stormhand", f.rightName:GetText())
                for _, die in ipairs({f.left, f.right}) do
                    assert(die.icon:GetTexture())
                    assertEquals("100", die.value:GetText())
                end
                assert(not f.left.glow:IsShown() and not f.right.glow:IsShown())
            elseif example[1] == "one" or example[1] == "guildOne" then
                if example[1] == "guildOne" then
                    assertEquals("PRESS F FOR", f.pressF:GetText())
                    assertEquals("Needed on |cffa335eeFoo|r  •  rolled 1", subtitle)
                else
                    assertEquals("Johan needed on |cffa335eeFoo|r  •  rolled 1", subtitle)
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
                tick(f, .65)
                local alpha = f.headline:GetAlpha()
                assert(alpha > 0 and alpha < 1)
                assert(f.subtitle:GetAlpha() < alpha)
                tick(f, 1)
                assertEquals(1, f.headline:GetAlpha())
                if example[1] == "guildOne" then assertEquals(1, f.pressF:GetAlpha()) end
                assertEquals(1, f.subtitle:GetAlpha())
                assertEquals(0, f.oneNumber:GetAlpha())
            else
                tick(f, .8)
                assert(not f.oneNumber:IsShown())
            end
            assertEquals(1, f:GetAlpha())
            if tied then
                assertEquals("100 VS 100", f.title:GetText())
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
        animate(f, .36)
        local scaleAtReveal = f.headline:GetScale()
        animate(f, .44)
        assertEquals(scaleAtReveal, f.headline:GetScale())
        animate(f, 2)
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
    end)
    RollGodDB.records = records
    C_ChatInfo.SendAddonMessage = send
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
        assert(settings.previewSounds:GetChecked() and settings.previewGuildSounds:GetChecked())
        assert(not settings.previewStatic)
        local cues = {}
        local function record(id, channel)
            assertEquals("SFX", channel)
            assert(type(id) == "number", "only use game audio")
            cues[#cues+1] = id
        end
        PlaySoundFile, PlaySound = record, record
        local function preview(kind)
            settings.previews[kind]:Click()
            local f = RollGodCelebrationBanner
            return function(t) f:GetScript("OnUpdate")(f, t) end
        end
        local victory = SOUNDKIT.UI_ADVENTURES_ADVENTURE_SUCCESS_COMPLETE
        for i, example in ipairs({{"one", .30, 540736}, {"guildOne", .30, 540736},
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

        settings.previewSounds:Click()
        assertEquals(false, RollGodDB.celebrationSounds)
        assert(settings.previewGuildSounds:GetChecked())
        preview("one")(1.3)
        preview("loss")(1.3)
        preview("win")(1.3)
        assertEquals(5, #cues)
        preview("showdown")(1.3)
        assertEquals(6, #cues)
        assertEquals(victory, cues[6])

        settings.previewSounds:Click()
        settings.previewGuildSounds:Click()
        assertEquals(false, RollGodDB.guildCelebrationSounds)
        SlashCmdList.ROLLGOD("settings")
        assert(settings.previewSounds:GetChecked() and not settings.previewGuildSounds:GetChecked())
        preview("guildOne")(1.3)
        preview("showdown")(1.3)
        preview("hundred")(1.3)
        assertEquals(6, #cues)
        preview("win")(1.3)
        preview("one")(1.3)
        assertEquals(8, #cues)
        assertEquals(victory, cues[7])
        assertEquals(540736, cues[8])
    end)
    PlaySoundFile, PlaySound = playFile, playSound
    RollGodDB.celebrationSounds, RollGodDB.guildCelebrationSounds = mine, guild
    window:Hide()
    assert(ok, err)
end)
