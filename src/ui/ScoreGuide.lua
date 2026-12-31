local _, addon = ...
local rules = addon.weeklyRules
local qualities = {[3]="|cff0070ddRare|r", [4]="|cffa335eeEpic|r", [5]="|cffff8000Legendary|r"}

-- Local controls only: changing the example never refreshes the standings or records a roll.
function addon.buildScoreGuide(parent, panel, label, button, divider, signed, close)
    local f = panel(parent, 14, 93, 664, 406)
    label(f, "GameFontNormalLarge", 18, 15, 450):SetText("How to score  •  Weekly competition")
    f.back = button(f, "Back", 547, 13, 98, close)
    label(f, "GameFontHighlightSmall", 18, 44, 630):SetText(
        "Rare or better dungeon and raid loot: Need or verified main-spec and soft-reserve roll-offs.")

    local inputs = panel(f, 13, 65, 295, 261)
    local points = panel(f, 316, 65, 335, 261)
    label(inputs, "GameFontNormal", 14, 13, 255):SetText("Try a roll")
    label(inputs, "GameFontHighlightSmall", 92, 15, 188, "RIGHT"):SetText("Scroll or click  •  Shift ×10")
    divider(inputs, 34, 269)
    local update
    local win = true
    local function stepper(i, title, initial, low, high)
        local y = 44 + (i-1)*35
        local row = CreateFrame("Frame", nil, inputs)
        row:SetPoint("TOPLEFT", 14, -(y-5))
        row:SetSize(267, 35)
        local control = {value=initial, row=row}
        control.title = label(row, "GameFontHighlight", 0, 10, 120)
        control.title:SetText(title)
        control.text = label(row, "GameFontHighlight", 154, 10, 75, "CENTER")
        local function change(delta)
            if control.disabled then return end
            if IsShiftKeyDown() and high-low >= 10 then delta = delta*10 end
            local value = math.max(low, math.min(high, control.value+delta))
            if value == control.value then return end
            control.value = value
            update(control)
        end
        control.minus = button(row, "-", 116, 5, 38, function() change(-1) end)
        control.plus = button(row, "+", 229, 5, 38, function() change(1) end)
        local function wheel(_, delta)
            if delta ~= 0 then change(delta > 0 and 1 or -1) end
        end
        for _, target in ipairs({row, control.minus, control.plus}) do
            target:EnableMouseWheel(true)
            target:SetScript("OnMouseWheel", wheel)
        end
        function control:showValue(text, disabled)
            self.disabled = disabled
            self.text:SetText(text or self.value)
            self.minus:SetEnabled(not disabled and self.value > low)
            self.plus:SetEnabled(not disabled and self.value < high)
        end
        return control
    end
    f.quality = stepper(1, "Item quality", 4, 3, 5)
    f.level = stepper(2, "Item level", 80, rules.minLevel, 1000)
    f.field = stepper(3, "Rollers incl. you", 5, 1, 40)
    label(inputs, "GameFontHighlight", 14, 154, 110):SetText("Outcome")
    f.win = button(inputs, "Win", 130, 149, 74, function() win = true; update() end)
    f.loss = button(inputs, "Loss", 207, 149, 74, function() win = false; update() end)
    f.run = stepper(5, "Streak", 3, 1, math.max(#rules.favor, #rules.curse))
    f.die = stepper(6, "Your roll", 95, 1, 100)

    label(points, "GameFontNormal", 14, 13, 200):SetText("Points for this roll")
    local function line(y)
        local title = label(points, "GameFontHighlight", 14, y, 225)
        local amount = label(points, "GameFontNormal", 240, y, 79, "RIGHT")
        return function(text, value)
            title:SetText(text)
            amount:SetText(value)
        end
    end
    divider(points, 34, 309)
    local item, outcome, competition, streak, dice = line(47), line(73), line(106), line(132), line(158)
    divider(points, 93, 309)
    divider(points, 182, 309)
    label(points, "GameFontNormalLarge", 14, 195, 190):SetText("Example total")
    f.total = label(points, "GameFontNormalLarge", 205, 195, 114, "RIGHT")
    local note = label(points, "GameFontHighlightSmall", 14, 219, 307)
    label(points, "GameFontHighlightSmall", 14, 237, 307):SetText("Weekly totals round after combining rolls.")

    update = function(changed)
        local solo = f.field.value == 1
        local score, s, base, crowd, scale = addon.weeklyExample(f.level.value, f.quality.value,
            f.field.value, win, f.run.value, f.die.value)
        f.quality:showValue(qualities[f.quality.value])
        f.level:showValue()
        f.field:showValue()
        f.win:SetEnabled(not solo)
        f.loss:SetEnabled(not solo)
        if win and not solo then f.win:LockHighlight() else f.win:UnlockHighlight() end
        if not win and not solo then f.loss:LockHighlight() else f.loss:UnlockHighlight() end
        f.run.title:SetText(solo and "Streak" or win and "Win streak" or "Loss streak")
        f.run:showValue(solo and "—" or nil, solo)
        f.die:showValue(solo and "—" or nil, solo)
        item(("Item level × %g"):format(rules.quality[f.quality.value]/rules.divisor), ("%.2f"):format(base))
        if solo then
            outcome("Solo award", f.quality.value < rules.minSoloQuality and "0%" or ("%g%%"):format(100*rules.solo))
            competition("Solo points", signed(score.bonus))
            streak("Streak unchanged", "—")
            dice("No eligible die", "—")
            note:SetText("Only solo epics and legendaries earn points.")
        else
            outcome(win and "Win: full value" or "Loss: partial cost", win and "100%" or ("-%g%%"):format(100*rules.loss))
            competition(((win and "Contested win" or "Contested loss") .. "  ×%.2f"):format(crowd), signed(s.loot-s.penalty))
            streak(((win and "Divine Favor" or "The Curse") .. "  ×%g"):format(scale), signed(s.favor-s.curse))
            dice(("Dice  (%d rolled, ±%g max)"):format(f.die.value, rules.diceMax), signed(score.dice))
            if changed == f.field then
                note:SetText("More rollers: bigger wins, smaller losses.")
            elseif changed == f.run then
                note:SetText("Only this roll gets the current multiplier.")
            elseif changed == f.die then
                note:SetText("High rolls help even when you lose.")
            else
                note:SetText("Try changing the number of rollers.")
            end
        end
        f.total:SetText(signed(score.total))
        if score.total < 0 then f.total:SetTextColor(.83, .65, 1) else f.total:SetTextColor(1, .82, 0) end
    end
    update()
    label(f, "GameFontNormal", 19, 340, 300):SetText("Roll God")
    label(f, "GameFontNormal", 330, 340, 300):SetText("|cffd3a6ffThe Cursed|r")
    label(f, "GameFontHighlightSmall", 19, 365, 306):SetText("Highest positive score with a contested win.")
    label(f, "GameFontHighlightSmall", 330, 365, 319):SetText(
        ("Lowest negative score with at least %d contests."):format(rules.cursedMinimum))
    return f
end
