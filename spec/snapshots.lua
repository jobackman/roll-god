-- The release client has the responder and consent prompt, not the debug UI.
local now, state, sent, timers, prompt = 0, {roster = {Jo = true}}, {}, {}
local notice
local db = {schemaVersion = 3, records = {["Realm:Guild Name"] = {history = {{roll = 91}, {roll = 20}}}}}
local addon = {
    sharingSession = function() return state end,
    sendDiagnostic = function(text, target)
        assert(target == "Jo" and #text <= 220)
        sent[#sent+1] = text
        return true
    end,
}
local env = setmetatable({
    RollGodDB = db, RollGodAccountDB = {alt = false},
    GetTime = function() return now end, InCombatLockdown = function() return false end,
    issecretvalue = function(value) return value == "secret" end,
    C_Timer = {After = function(delay, fn) timers[#timers+1] = {delay, fn} end},
    StaticPopupDialogs = {},
    StaticPopup_Show = function(key, message, _, data)
        prompt = {key = key, message = message, data = data}
        return prompt
    end,
    print = function(message) notice = message end,
}, {__index = _G})
setfenv(assert(loadfile("src/guild/Snapshots.lua")), env)("RollGod", addon)
local function ask(path)
    now, prompt, timers, sent = now+35, nil, {}, {}
    addon.receiveSnapshot(state, "Jo", "D2:Q:12345678:" .. path)
    assert(#sent == 0)
    return prompt
end
local function accept()
    env.StaticPopupDialogs[prompt.key].OnAccept(nil, prompt.data)
end
local function drain()
    for _, timer in ipairs(timers) do
        if timer[1] < 30 then timer[2]() end
    end
end
local function text()
    local parts = {}
    for i, packet in ipairs(sent) do
        parts[i] = assert(packet:match("^D2:R:12345678:" .. i .. ":" .. #sent .. ":(.+)$"))
    end
    return assert(addon.snapshotText(table.concat(parts)))
end
assert(not ask("_G.RollGodDB") and not ask("SomeAddonDB") and not ask("RollGodDB..records"))
assert(not ask("RollGodDB.records()") and not ask("RollGodDB.|Tfoo|t"))
db.bad = {secret = "secret"}
assert(not ask("RollGodDB.bad"))
db.bad = db
assert(not ask("RollGodDB.bad"))
db.bad = ("x"):rep(24000)
assert(not ask("RollGodDB.bad") and notice:find("Too large"))
assert(not ask("RollGodDB.runs.1") and notice:find("Path not found"))
local show = env.StaticPopup_Show
env.StaticPopup_Show = function() error("popup unavailable") end
assert(not ask("RollGodDB.schemaVersion") and notice:find("Could not open"))
env.StaticPopup_Show = show
addon.receiveSnapshot(state, "Jo", "D2:Q:12345678:RollGodDB.schemaVersion")
assert(not prompt and notice:find("Try again in") and #sent == 0)
env.InCombatLockdown = function() return true end
assert(not ask("RollGodDB.schemaVersion") and notice:find("out of combat"))
env.InCombatLockdown = function() return false end
assert(ask("RollGodDB.schemaVersion") and notice:find("Waiting for your approval"))
accept()
assert(#sent == 1 and text() == "3")
db.bad = setmetatable({}, {__index = function() error("must not run") end})
assert(not ask("RollGodDB.bad.inherited"))
local path = "RollGodDB.records.Realm:Guild Name.history.1.roll"
assert(ask(path).message:find(path, 1, true) and prompt.message:find("Jo"))
env.StaticPopupDialogs[prompt.key].OnCancel(nil, prompt.data)
accept()
assert(#sent == 0)
assert(ask(path))
now = now+31
accept()
assert(#sent == 0)
timers[1][2]()
assert(ask(path))
db.records["Realm:Guild Name"].history[1].roll = 5
accept()
assert(text() == "91") -- approval applies to the frozen snapshot
assert(ask("RollGodAccountDB.alt"))
accept()
assert(text() == "false")
assert(ask("RollGodDB.records"))
accept()
assert(text():find('["roll"] = 20', 1, true))
db.sample = {note = 'a"|T~^\n', long = ("ö"):rep(500)}
assert(ask("RollGodDB.sample"))
accept()
assert(#sent == 1)
drain()
assert(#sent > 1 and text():find(db.sample.long, 1, true) and not text():find("|", 1, true))
assert(ask("RollGodDB.sample"))
accept()
state.diagnosticEpoch = 1 -- sharing was disabled and re-enabled
drain()
assert(#sent == 1)
assert(ask(path))
state.roster.Jo = nil
accept()
assert(#sent == 0)
assert(not addon.snapshotText('print("not data")') and not addon.snapshotText('{~1^"broken".."string"~}'))
assert(not addon.snapshotText('{~@1^true~}') and not addon.snapshotText('{~1^|Tfoo|t~}'))
assert(not addon.snapshotText('{' .. ('~1^{'):rep(25) .. ('~}'):rep(26)))
assert(not addon.snapshotText('{~"' .. ('x'):rep(5000) .. '"^1' .. ('~@1^1'):rep(20) .. '~}'))
print("Consent, frozen snapshots, bounded encoding and interrupted sharing passed")
