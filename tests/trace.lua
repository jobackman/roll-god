test("loot trace is opt-in, bounded, protected and separate from real statistics", function()
    local frame, cmd = RollGodTraceFrame, SlashCmdList.ROLLGOD
    local history, info, link = C_LootHistory, GetLootRollItemInfo, GetLootRollItemLink
    local secret, saved = issecretvalue, RollGodTraceDB
    local db = RollGodDB
    local function emit(event, ...)
        frame:GetScript("OnEvent")(frame, event, ...)
    end
    assert(not frame:IsEventRegistered("CHAT_MSG_LOOT"))
    local ok, err = pcall(function()
        cmd("trace clear")
        cmd("trace on")
        assert(frame:IsEventRegistered("LOOT_HISTORY_UPDATE_DROP"))
        local events = RollGodTraceDB.events
        assertEquals("TRACE_START", events[1].event)
        GetLootRollItemInfo = function() return 1, "Ring", 1, 4 end
        GetLootRollItemLink = function() return "|Hitem:123|h[Ring]|h" end
        local me = {playerName = "Example", isSelf = true, state = 0, roll = 98}
        local other = {playerName = "hidden", isSelf = false, state = 0, roll = 99, isWinner = true}
        local drop = {lootListKey = 7, rollInfos = {me, other}, currentLeader = me, isTied = false}
        C_LootHistory = {
            GetSortedDropsForEncounter = function() return {drop} end,
            GetSortedInfoForDrop = function(id, key)
                assert(id == 11 and key == 7)
                return drop
            end,
        }
        issecretvalue = function(value) return secret(value) or value == "hidden" end
        emit("START_LOOT_ROLL", 77, 60000, 55)
        assertEquals(4, events[2].quality)
        assertEquals(55, events[2].lootHandle)
        emit("LOOT_HISTORY_UPDATE_ENCOUNTER", 11)
        drop.winner = other
        emit("LOOT_HISTORY_UPDATE_DROP", 11, 7)
        assert(not events[3].drops[1].winner and events[3].drops[1].leader.self)
        assertEquals(99, events[4].drop.winner.roll)
        assertEquals("<protected>", events[4].drop.winner.name)
        assertEquals(98, events[4].drop.rolls[1].roll)
        assert(events[4].drop.tied == false)
        emit("CHAT_MSG_LOOT", "hidden")
        assertEquals("<protected>", events[5].message)
        C_LootHistory.GetSortedInfoForDrop = function() error("unavailable") end
        emit("LOOT_HISTORY_UPDATE_DROP", 11, 7)
        assert(events[6].inspectFailed)
        local d = events[4].drop
        for i = 1, 400 do emit("LOOT_ROLLS_COMPLETE", i) end
        assertEquals(400, #events)
        assertEquals(6, RollGodTraceDB.discarded)
        assertEquals(1, events[1].lootHandle)
        cmd("trace off")
        assert(not frame:IsEventRegistered("CHAT_MSG_LOOT"))
        emit("CHAT_MSG_LOOT", "ignored")
        assertEquals(400, events[400].lootHandle)
        cmd("trace clear")
        assert(not RollGodTraceDB and RollGodDB == db)

        local link = "|Hitem:123:4|h[Ring]|h"
        local row = {101, 1, 98, 0, 1, 9}
        local record = {items = {link}, history = {row}, revision = 1}
        RollGodDB = {records = {solo = record}, runs = {{key = "solo", id = 9, started = 100, ended = 200}}}
        d.item = link
        RollGodTraceDB = {events = {{at = 150, drops = {d, d}}}, discarded = 0}
        -- Repeated identical rows cannot be reliably disambiguated.
        record.history[2] = {102, 1, 98, 0, 1, 9}
        cmd("trace recover")
        assert(not row[7])
        record.history[2] = nil
        cmd("trace recover")
        cmd("trace recover")
        assertEquals(2, #row[13])
        row[13] = nil -- previously recovered with summary-only build
        cmd("trace recover")
        assertEquals(99, row[13][1][3])
        assertEquals("", row[13][1][1])
        assertEquals("Example", row[13][2][1])
        assertEquals(7, row[7])
        assertEquals(99, row[9])
        assertEquals(1, record.byItem[123].loss)
        assertEquals(1, record.revision)
        assertEquals(1, #record.history)
    end)
    C_LootHistory, GetLootRollItemInfo, GetLootRollItemLink = history, info, link
    issecretvalue = secret
    cmd("trace off")
    RollGodDB, RollGodTraceDB = db, saved
    assert(ok, err)
end)

test("SR trace filters chat, observes Gargul and keeps rolls separate", function()
    local frame, cmd = RollGodTraceFrame, SlashCmdList.ROLLGOD
    local saved, gl, secret = RollGodTraceDB, Gargul, issecretvalue
    local function emit(event, ...)
        frame:GetScript("OnEvent")(frame, event, ...)
    end
    local callbacks = {}
    local link = "|Hitem:123|h[Ring]|h"
    local ok, err = pcall(function()
        Gargul = {
            Events = {
                register = function(_, id, event, fn) callbacks[id] = fn; return true end,
                unregister = function(_, id) callbacks[id] = nil end,
            },
            RollOff = {CurrentRollOff = {itemLink = link, time = 20,
                Rolls = {{player = "Bob", amount = 87, min = 1, max = 99}}}},
        }
        cmd("trace clear")
        cmd("trace sr")
        cmd("trace sr")
        local rows = RollGodTraceDB.events
        assertEquals("sr", rows[1].mode)
        assertEquals(4, #rows[1].listeners)
        assert(frame:IsEventRegistered("CHAT_MSG_SYSTEM"))
        assert(not frame:IsEventRegistered("LOOT_HISTORY_UPDATE_DROP"))
        issecretvalue = function(value) return secret(value) or value == "hidden" end
        emit("CHAT_MSG_SYSTEM", "hidden")
        emit("CHAT_MSG_SYSTEM", "Not a roll")
        emit("CHAT_MSG_PARTY", "I like " .. link, "Bob")
        emit("CHAT_MSG_RAID_WARNING", "Move out")
        emit("CHAT_MSG_ADDON", "Other", "data", "RAID", "Bob")
        emit("CHAT_MSG_ADDON", "LootReserve", "4|-3|abc", "RAID", "Bob")
        emit("CHAT_MSG_ADDON", "GargulComm2", "data", "WHISPER", "Bob")
        assertEquals(1, #rows)
        emit("CHAT_MSG_RAID_WARNING", "Roll for " .. link, "Lead")
        assertEquals("Lead", rows[2].sender)
        local roll = RANDOM_ROLL_RESULT:format("Bob", 87, 1, 99)
        emit("CHAT_MSG_SYSTEM", roll)
        emit("CHAT_MSG_SYSTEM", roll)
        assertEquals("Bob", rows[3].player)
        assertEquals(87, rows[3].value)
        assertEquals(1, rows[4].low)
        assertEquals(99, rows[4].high)
        emit("CHAT_MSG_ADDON", "LootReserve", "12|-4|123|", "RAID", "Bob")
        assertEquals("123|", rows[5].body)
        emit("CHAT_MSG_ADDON", "LootReserve", "12|24|compressed", "RAID", "Bob")
        assert(rows[6].opcode == 12 and not rows[6].body)
        emit("CHAT_MSG_ADDON", "GargulComm2", "data", "RAID", "Bob")
        assert(rows[7].bytes == 4 and not rows[7].body)
        callbacks["RollGodTrace.GL.ROLLOFF_ROLL_ACCEPTED"]("GL.ROLLOFF_ROLL_ACCEPTED")
        assert(rows[8].value == 87 and rows[8].item == link)
        callbacks["RollGodTrace.GL.ITEM_AWARDED"]("GL.ITEM_AWARDED", {itemLink = link, awardedTo = "Bob"})
        assertEquals("Bob", rows[9].winner)
        emit("CHAT_MSG_LOOT", "Bob receives loot: " .. link)
        assertEquals("CHAT_MSG_LOOT", rows[10].event)
        emit("CHAT_MSG_RAID", "5 seconds to roll", "Lead")
        emit("CHAT_MSG_RAID_WARNING", "Stop your rolls!", "Lead")
        assertEquals(12, #rows)
        for i = 1, 1989 do emit("CHAT_MSG_SYSTEM", roll) end
        assertEquals(2000, #rows)
        assertEquals(1, RollGodTraceDB.discarded)
        cmd("trace on")
        assert(not next(callbacks) and not frame:IsEventRegistered("CHAT_MSG_SYSTEM"))
        assertEquals(2000, #rows)
        assertEquals(2, RollGodTraceDB.discarded)
        cmd("trace sr")
        cmd("trace off")
        assert(not next(callbacks) and not frame:IsEventRegistered("CHAT_MSG_RAID"))
        emit("CHAT_MSG_SYSTEM", roll)
        assertEquals(3, RollGodTraceDB.discarded)
    end)
    cmd("trace off")
    RollGodTraceDB, Gargul, issecretvalue = saved, gl, secret
    assert(ok, err)
end)
