local _, addon = ...
local size = 10
local function content(page, rows, stats, key)
    local lines, heading = {}, nil
    if page == 2 then
        heading = {"Latest standings", "Loot rolls", "Average", "Score"}
        local rank
        for i, row in ipairs(rows) do
            if i == 1 or row.score ~= rows[i-1].score then rank = i end
            lines[i] = { (row.qualified and rank .. ".  " or "") .. row.name, row.count,
                row.count > 0 and ("%.1f"):format(row.average) or "—",
                row.qualified and ("%.2f"):format(row.score) or row.count .. " / 20" }
        end
    elseif page == 3 then
        heading = {"Personal statistics", "Rolls", "Average", "Range"}
        for _, kind in ipairs({"Loot", "Need", "Greed", "Manual"}) do
            local s = stats[kind]
            if s then lines[#lines+1] = { kind, s.count, ("%.1f"):format(s.sum / s.count), s.min .. " – " .. s.max } end
        end
    elseif page == 4 then
        heading = "Recent adventures  •  Select a visit for its chat recap"
        for _, run in ipairs(RollGodDB.runs or {}) do
            if run.key == key then
                lines[#lines+1] = {run.name, date("%b %d", run.started), date("%H:%M", run.started),
                    run.ended and date("%H:%M", run.ended) or (run.outside and "Outside" or "Active")}
            end
        end
    elseif page == 5 then
        heading = "Personal rolls  •  Last 30 days"
        local record = RollGodDB.records[key]
        local history = record and record.history or {}
        for i = #history, 1, -1 do
            local roll = history[i]
            lines[#lines+1] = {roll.item or roll.instance or roll.zone or "Manual roll", roll.kind, roll.value, date("%b %d %H:%M", roll.at)}
        end
    else
        heading = "Guild sharing"
        lines[1] = {addon.syncCommand("")}
        lines[2] = {"Share roll summaries with guildmates. Item links and individual rolls stay private."}
        lines[3] = {"Turning sharing off stops sending and receiving. Others may retain earlier summaries."}
    end
    return heading, lines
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
        local b = CreateFrame("Button", nil, list)
        b:SetSize(624, 30)
        b:SetPoint("TOPLEFT", 20, -43 - (i-1)*30)
        b:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
        b:SetScript("OnClick", function() addon.runCommand("run", tostring(list.offset+i)) end)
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
    function list:render(rows, stats, key)
        local page = currentPage()
        local heading, lines = content(page, rows, stats, key)
        if type(heading) == "string" then heading = {heading} end
        for i, t in ipairs(titles) do t:SetText(heading[i] or "") end
        self.last = math.max(0, math.floor((#lines-1)/size)*size)
        self.offset = math.min(self.last, self.offset)
        if #lines == 0 then lines[1] = {page == 2 and "No guild roster available." or "Nothing recorded yet."} end
        for i, b in ipairs(entries) do
            local data = lines[self.offset+i]
            b:SetShown(data ~= nil)
            b:EnableMouse(page == 4 and data ~= nil and data[2] ~= nil)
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
