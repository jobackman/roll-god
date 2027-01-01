local addonName, addon = ...
local frame = CreateFrame("Frame", "RollGodEventFrame")
local count, last = 0, nil
local prefix = "|cffffd100Roll God|r "

function addon.versionLabel()
    local version = C_AddOns.GetAddOnMetadata(addonName, "Version")
    if not version or version == "" or version:sub(1, 1) == "@" then return "Development build" end
    return "Version " .. version
end

local function now()
    return math.floor(GetServerTime())
end

function addon.identity()
    local guild = GetGuildInfo("player")
    if guild and guild ~= "" then return GetRealmName() .. ":" .. guild, guild end
    if IsInGuild() then return "unknown", "Guild not yet known" end
    return "solo", "Unguilded"
end

local labels = { all = "All time", today = "Today (UTC)", week = "This week (since weekly reset)" }
local function showStats(scope)
    local key, label = addon.identity()
    local totals = addon.stats(RollGodDB, key, scope, now())
    print(prefix .. labels[scope] .. " — " .. label)
    if not next(totals) then print("No rolls recorded for this period."); return end
    for _, kind in ipairs({ "Loot", "Need", "Greed", "Manual" }) do
        local s = totals[kind]
        if s then
            print(("%s: %d rolls, avg %.1f, range %s–%s, 1s: %d, 100s: %d, best streaks (>75 / <25): %s / %s")
                :format(kind, s.count, s.sum / s.count, s.min or "?", s.max or "?", s.ones, s.hundreds, s.bestHot or "?", s.bestCold or "?"))
        end
    end
end

function addon.command(message)
    local cmd, arg = message:lower():match("^%s*(%S*)%s*(.-)%s*$")
    if cmd == "run" or cmd == "sync" then addon.invalidateWindow() end
    if cmd == "settings" then return addon.openSettings() end
    if cmd == "minimap" then return addon.minimapCommand(arg) end
    if cmd == "runs" or cmd == "run" then return addon.runCommand(cmd, arg) end
    if cmd == "sync" then print(prefix .. addon.syncCommand(arg)); return end
    if cmd == "top" then
        local scope = arg == "" and "all" or arg
        if labels[scope] then return addon.top(scope, labels[scope]) end
    end
    if cmd == "stats" then
        local scope = arg == "" and "all" or arg
        if labels[scope] then return showStats(scope) end
    end
    if cmd == "" or cmd == "ui" then return addon.toggleWindow() end
    if cmd ~= "session" then
        print(prefix .. "Usage: /rollgod opens the window. Commands: session, stats, top, sync, runs, run, settings, minimap.")
        return
    end
    local status = "Rolls this session: " .. count
    if last then
        status = status .. ". Last: " .. last.kind .. " " .. last.value
        if last.item then status = status .. " for " .. last.item end
        if last.rollOff then
            local link = last.rollOff
            status = status .. " for " .. link.item .. " (" .. link.source .. ")"
            if link.winner then status = status .. " — awarded to " .. link.winner end
        end
    end
    print(prefix .. status)
end

frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, message, ...)
    if event == "ADDON_LOADED" then
        if message ~= addonName then return end
        self:UnregisterEvent(event)
        RollGodDB = RollGodDB or {}
        if not addon.open(RollGodDB, now()) then
            print(prefix .. "Newer saved data detected. Update Roll God to continue.")
            return
        end
        RollGodDB.guildSyncTest = nil -- Clear the retired celebration delivery pilot.
        addon.pruneVisitPlaceholders(RollGodDB)
        SLASH_ROLLGOD1 = "/rollgod"
        SlashCmdList.ROLLGOD = addon.command
        self:RegisterEvent("CHAT_MSG_SYSTEM")
        self:RegisterEvent("CHAT_MSG_LOOT")
        self:RegisterEvent("LOOT_HISTORY_UPDATE_DROP")
        self:RegisterEvent("PLAYER_LOGIN")
        return
    elseif event == "PLAYER_LOGIN" then
        self:RegisterEvent("CHAT_MSG_ADDON")
        self:RegisterEvent("GUILD_ROSTER_UPDATE")
        self:RegisterEvent("PLAYER_GUILD_UPDATE")
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("ZONE_CHANGED_NEW_AREA")
        self:RegisterEvent("PLAYER_LOGOUT")
        self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        -- Wait for the server reset clock before expiring saved reports.
        addon.pruneEpicLoot(RollGodDB, now())
        local reset = addon.historySince("week", now())
        C_Timer.NewTicker(60, function()
            addon.snapshotChampions(now())
            local current = addon.historySince("week", now())
            if current ~= reset then
                reset = current
                addon.pruneEpicLoot(RollGodDB, now())
                addon.changed(addon.identity())
                addon.invalidateWindow()
            elseif addon.currentRun(RollGodDB) then
                addon.invalidateWindow()
            end
            addon.checkRun()
        end)
        addon.initRollOffs()
        addon.initRaidChat()
        addon.initLaunchers()
        return addon.startSync()
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        addon.invalidateWindow()
        return addon.checkRun()
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        local success = ...
        if addon.weeklyItemLoaded(message) and success then
            addon.changed(addon.identity())
            addon.invalidateWindow()
        end
        return
    elseif event == "PLAYER_LOGOUT" then
        local run = addon.currentRun(RollGodDB)
        if run and not run.outside then run.seen = now() end
        addon.snapshotChampions(now())
        addon.saveAccountStandings(now())
        return
    elseif event == "CHAT_MSG_ADDON" then
        if addon.receive(message, ...) then
            addon.syncActivity("receive")
            addon.invalidateWindow()
        end
        return
    elseif event == "PLAYER_GUILD_UPDATE" or event == "GUILD_ROSTER_UPDATE" then
        addon.refreshGuild()
        addon.invalidateWindow()
        if event == "PLAYER_GUILD_UPDATE" and IsInGuild() then C_GuildInfo.GuildRoster() end
        return
    end

    -- Forever can protect unrelated chat during combat. Even comparing a
    -- secret message with a reset notice or indexing a string method can fail.
    local roll
    if event == "LOOT_HISTORY_UPDATE_DROP" then
        local ok, result, award = pcall(addon.dropResult, message, ...)
        if ok then
            roll = result
            if award then addon.shareObservedAward(award) end
        end
    else
        if issecretvalue(message) or type(message) ~= "string" then return end
        if event == "CHAT_MSG_SYSTEM" and addon.resetNotice(message) then addon.invalidateWindow() end
        roll = addon.capture(event, message)
    end
    if roll then
        roll.at = now()
        roll.zone = GetRealZoneText()
        local instance, kind, _, _, _, _, _, id = GetInstanceInfo()
        if kind and kind ~= "none" then
            roll.instance, roll.instanceType, roll.instanceID = instance, kind, id
        end
        local key = addon.identity()
        addon.checkRun()
        local recorded, row = addon.record(RollGodDB, key, roll)
        if recorded then addon.invalidateWindow() end
        if recorded == "new" then
            if roll.kind == "Manual" then
                addon.associateManual(roll, RollGodDB.records[key], function(recap)
                    if recap then
                        addon.shareEpicRollOff(key, row, recap, now())
                        addon.onRollOffCelebration(key, row.rollOff.item, recap)
                    end
                    addon.invalidateWindow()
                    addon.changed(key)
                end)
            end
            addon.changed(key)
            count = count + 1
            last = roll
        elseif recorded == "updated" and roll.kind == "Need"
            and (roll.outcome == "win" or roll.outcome == "loss") then
            addon.changed(key)
        end
        if recorded then
            addon.shareEpicResult(key, roll, row)
            addon.onCelebrationRoll(key, roll, recorded)
        end
    end
end)
