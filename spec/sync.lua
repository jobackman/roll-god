-- Two independent addon instances with controlled timers and packet delivery.
local now = 21004 * 86400 + 100 -- Monday UTC
local names = { "Lucy On", "Lucy Off" }
local function client(index)
    local c = { name = names[index], guild = "Realm:Guild", db = {}, queue = {}, sent = {}, roster = names }
    local env = setmetatable({
        RollGodDB = c.db,
        GetServerTime = function() return now end,
        GetTime = function() return now end,
        GetUnitName = function() return c.name end,
        GetNormalizedRealmName = function() return "Realm" end,
        GetNumGuildMembers = function() return #c.roster end,
        GetGuildRosterInfo = function(i) return c.roster[i] end,
        IsInGuild = function() return true end,
        C_GuildInfo = { GuildRoster = function() end },
        C_Timer = { After = function(delay, fn) table.insert(c.queue, { delay, fn }) end },
        Enum = { SendAddonMessageResult = { Success = 0 } },
        C_ChatInfo = {
            IsAddonMessagePrefixRegistered = function() return true end,
            SendAddonMessage = function(prefix, text, channel)
                assert(prefix == "RollGod1" and channel == "GUILD" and #text <= 220)
                table.insert(c.sent, text)
                return 0
            end,
        },
    }, { __index = _G })
    local addon = { identity = function() return c.guild end }
    for _, file in ipairs({ "Stats.lua", "Competition.lua", "Sync.lua" }) do
        setfenv(assert(loadfile(file)), env)("RollGod", addon)
    end
    c.addon = addon
    addon.open(c.db, now)
    addon.startSync()
    function c:flush()
        assert(#self.queue == 1)
        local timer = table.remove(self.queue, 1)
        now = now + math.ceil(timer[1])
        timer[2]()
        return self.sent[#self.sent]
    end
    function c:roll(kind, value)
        addon.record(self.db, self.guild, { kind = kind, value = value, at = now })
        addon.changed(self.guild)
    end
    function c:rows(scope)
        return addon.standings(self.db, self.guild, self.name, { [names[1]]=true, [names[2]]=true }, scope, now)
    end
    return c
end

local a, b = client(1), client(2)
for i = 1, 19 do a:roll("Need", 65) end
for i = 1, 100 do b:roll("Greed", 60) end
a:roll("Manual", 100)
assert(not a:rows("all")[1].qualified)
local helloA, helloB = a:flush(), b:flush()
local function deliver(c, packet, sender)
    c.addon.receive("RollGod1", packet, "GUILD", sender)
end
for _, bad in ipairs({ "", "H:1", helloA .. ":0", helloA .. "x", string.rep("0", 221),
    (helloA:gsub(":19:1235", ":19:9999")), (helloA:gsub(":20:", ":99:", 1)) }) do
    assert(not b.addon.decode(bad, now))
end
b.addon.receive("RollGod1", helloA, "PARTY", a.name)
b.addon.receive("Other", helloA, "GUILD", a.name)
deliver(b, helloA, "Stranger")
deliver(b, helloA, a.name .. "-Elsewhere")
deliver(b, helloB, b.name)
assert(not next(b.db.peers))
deliver(b, helloA, a.name .. "-Realm")
deliver(b, helloA, a.name)
deliver(a, helloB, b.name)
assert(#b.queue == 1 and b.queue[1][1] >= 10)
a:roll("Need", 65)
local update = a:flush()
deliver(b, update, a.name)
deliver(b, update, a.name)
deliver(b, helloA, a.name)
deliver(a, b:flush(), b.name)
assert(#a.queue == 0 and #b.queue == 0)
for _, c in ipairs({ a, b }) do
    local rows = c:rows("today")
    assert(#rows == 2 and rows[1].name == b.name and rows[2].qualified)
    assert(rows[2].count == 20 and rows[2].score == 57.75)
end
now = now + 86400
assert(#b:rows("today") == 1 and #b:rows("week") == 2)
now = now + 7 * 86400
assert(#b:rows("week") == 1 and #b:rows("all") == 2)
assert(not b.addon.decode(helloA, now))
b.addon.syncCommand("forget lucy on")
assert(#b:rows("all") == 1)
for i = 1, 20 do b:roll("Greed", 65); a:roll("Need", 65) end
local packet = a:flush()
deliver(b, packet, a.name)
local tied = b:rows("week")
assert(#tied == 2 and tied[1].score == tied[2].score)
b.addon.syncCommand("off")
b:flush()
assert(#b.sent == 2)
b.addon.syncCommand("on")
b.guild = "Realm:NewGuild"
b:flush()
assert(#b.sent == 2)
b.addon.refreshGuild()
local fresh = b:flush()
assert(b.addon.decode(fresh, now).revision == 0)
assert(#b:rows("all") == 1)
print("Two-client guild sync and standings checks passed")
