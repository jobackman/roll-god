local _, addon = ...
local size = 10
local function lastPage(count)
    return math.max(0, math.floor((count-1)/size)*size)
end

local function content(page, record, offset)
    local lines, heading = {}, nil
    if page == 5 then
        heading = "Personal rolls  •  Last 30 days"
        local history = record and record.history or {}
        offset = math.min(offset, lastPage(#history))
        for i = #history-offset, math.max(1, #history-offset-size+1), -1 do
            local roll = addon.readRoll(record, history[i])
            lines[#lines+1] = {roll.item or roll.instance or roll.zone or "Manual roll", roll.kind, roll.value, date("%b %d %H:%M", roll.at)}
        end
        return heading, lines, #history, offset
    else
        heading = "Guild sharing"
        lines[1] = {addon.syncCommand("")}
        lines[2] = {"Share roll summaries with guildmates. Item links and individual rolls stay private."}
        lines[3] = {"Turning sharing off stops sending and receiving. Others may retain earlier summaries."}
    end
    return heading, lines, #lines, 0
end

function addon.buildList(parent, panel, label, button, currentPage, refresh)
    local list = panel(parent, 14, 93, 664, 406)
    list.offset = 0
    local titles = {label(list, "GameFontNormal", 24, 21, 610),
        label(list, "GameFontNormal", 306, 21, 85, "RIGHT"),
        label(list, "GameFontNormal", 395, 21, 104, "RIGHT"),
        label(list, "GameFontNormal", 506, 21, 130, "RIGHT")}
    local entries = {}
    for i = 1, size do
        local b = CreateFrame("Frame", nil, list)
        b:SetSize(624, 30)
        b:SetPoint("TOPLEFT", 20, -43 - (i-1)*30)
        b.cells = {label(b, "GameFontHighlight", 4, 8, 280), label(b, "GameFontHighlight", 286, 8, 85, "RIGHT"),
            label(b, "GameFontHighlight", 375, 8, 104, "RIGHT"), label(b, "GameFontHighlight", 486, 8, 130, "RIGHT")}
        entries[i] = b
    end
    local function move(n)
        list.offset = math.max(0, math.min(list.last, list.offset + n * size))
        refresh()
    end
    local prev = button(list, "Previous", 21, 364, 95, function() move(-1) end)
    local nextPage = button(list, "Next", 548, 364, 95, function() move(1) end)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta) move(delta > 0 and -1 or 1) end)
    local toggle = button(list, "", 24, 165, 165, function()
        addon.syncCommand(RollGodDB.sharing == false and "on" or "off")
        refresh()
    end)
    local minimap = label(list, "GameFontNormal", 24, 225, 300)
    minimap:SetText("Minimap")
    local visibility = button(list, "", 24, 254, 165, function()
        addon.minimapCommand("")
        refresh()
    end)
    local reset = button(list, "Reset icon", 200, 254, 130, function()
        addon.minimapCommand("reset")
        refresh()
    end)
    function list:render(record)
        local page = currentPage()
        local heading, lines, total, offset = content(page, record, self.offset)
        if type(heading) == "string" then heading = {heading} end
        for i, t in ipairs(titles) do t:SetText(heading[i] or "") end
        self.last = lastPage(total)
        self.offset = offset
        if #lines == 0 then lines[1] = {"Nothing recorded yet."} end
        for i, b in ipairs(entries) do
            local data = lines[i]
            b:SetShown(data ~= nil)
            b.cells[1]:SetWidth(data and data[2] and 280 or 610)
            for j, cell in ipairs(b.cells) do cell:SetText(data and data[j] or "") end
        end
        prev:SetShown(self.offset > 0)
        nextPage:SetShown(self.offset < self.last)
        minimap:SetShown(page == 6)
        visibility:SetShown(page == 6)
        reset:SetShown(page == 6)
        visibility:SetText(RollGodDB.hideMinimap and "Show minimap icon" or "Hide minimap icon")
        toggle:SetShown(page == 6)
        toggle:SetText(RollGodDB.sharing == false and "Enable sharing" or "Disable sharing")
    end
    return list
end
