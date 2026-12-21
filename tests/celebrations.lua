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
        for _, example in ipairs({{"one", "YOU DIED"}, {"guildOne", "RIP Johan"}, {"hundred", "NOT EVEN CLOSE"},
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
            if tied then
                assertEquals("Johan", f.leftName:GetText())
                assertEquals("Mira Stormhand", f.rightName:GetText())
                for _, die in ipairs({f.left, f.right}) do
                    assert(die.icon:GetTexture())
                    assertEquals("100", die.value:GetText())
                end
                assert(not f.left.glow:IsShown() and not f.right.glow:IsShown())
            elseif example[1] == "one" or example[1] == "guildOne" then
                assertEquals("Johan needed on |cffa335eeFoo|r  •  rolled 1", subtitle)
                assert(not f.left:IsShown() and not f.right:IsShown())
            end
            assertEquals(0, f:GetAlpha())
            local tick = f:GetScript("OnUpdate")
            if example[1] == "one" or example[1] == "guildOne" then
                assert(f.oneNumber:IsShown() and f.oneNumber:GetText() == "1")
                tick(f, .20)
                assertEquals(0, f.headline:GetAlpha())
                tick(f, .65)
                local alpha = f.headline:GetAlpha()
                assert(alpha > 0 and alpha < 1)
                assert(f.subtitle:GetAlpha() < alpha)
                tick(f, 1)
                assertEquals(1, f.headline:GetAlpha())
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

        settings.previewStatic:SetChecked(true)
        settings.previews.loss:Click()
        assertEquals("100 WASN’T ENOUGH", f.title:GetText())
        assert(f.left.mark:IsShown() and not f.right.mark:IsShown())
        settings.previews.one:Click()
        assertEquals(1, f:GetAlpha())
        assert(not f.left:IsShown() and not f.right:IsShown())
        assert(not f.leftName:IsShown() and not f.rightName:IsShown())
        assert(not f.oneNumber:IsShown() and f.headline:GetAlpha() == 1)
        local tick = f:GetScript("OnUpdate")
        local scale = f.headline:GetScale()
        tick(f, 2.8)
        assertEquals(1, f:GetAlpha())
        assertEquals(scale, f.headline:GetScale())
        tick(f, 1.1)
        assert(not f:IsShown() and not f:GetScript("OnUpdate"))
        settings.previews.hundred:Click()
        assert(f:IsShown() and not f.left.mark:IsShown() and not f.right:IsShown())
        assert(f.left.glow:IsShown())
        window:Hide()
        assert(not f:IsShown() and not f:GetScript("OnUpdate"))
    end)
    RollGodDB.records = records
    C_ChatInfo.SendAddonMessage = send
    settings.previewStatic:SetChecked(false)
    window:Hide()
    assert(ok, err)
end)

test("optional personal cues play once at impact or reveal and never for guild previews", function()
    SlashCmdList.ROLLGOD("settings")
    local window = RollGodFrame
    local settings = window.list.settings
    settings.scroll:SetVerticalScroll(settings.scroll:GetVerticalScrollRange())
    local opt = RollGodDB.celebrationSounds
    local playFile, playSound = PlaySoundFile, PlaySound
    local ok, err = pcall(function()
        local files, kits = {}, {}
        PlaySoundFile = function(id, channel)
            assertEquals("SFX", channel)
            assert(type(id) == "number", "only use game audio")
            files[#files+1] = id
        end
        PlaySound = function(id, channel)
            assertEquals("SFX", channel)
            kits[#kits+1] = id
        end
        local function preview(kind)
            settings.previews[kind]:Click()
            local f = RollGodCelebrationBanner
            return function(t) f:GetScript("OnUpdate")(f, t) end
        end
        settings.previewSounds:SetChecked(false)
        RollGodDB.celebrationSounds = nil
        preview("one")(.5)
        assertEquals(0, #files)
        settings.previewSounds:Click()
        assert(RollGodDB.celebrationSounds)
        local tick = preview("one")
        tick(.30)
        assertEquals(0, #files)
        tick(.10)
        tick(.40)
        assertEquals(1, #files)
        assertEquals(540736, files[1])
        assertEquals(0, #kits)

        tick = preview("loss")
        tick(.8)
        assertEquals(0, #kits)
        tick(.4)
        tick(.4)
        assertEquals(1, #kits)
        assertEquals(SOUNDKIT.IG_QUEST_LOG_ABANDON_QUEST, kits[1])
        preview("guildOne")(1.3)
        preview("showdown")(1.3)
        preview("win")(1.3)
        preview("hundred")(1.3)
        assertEquals(1, #files)
        assertEquals(1, #kits)
    end)
    PlaySoundFile, PlaySound = playFile, playSound
    RollGodDB.celebrationSounds = opt
    window:Hide()
    assert(ok, err)
end)
