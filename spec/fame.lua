local addon = {}
for _,file in ipairs({'src/data/Storage', 'src/data/Stats', 'src/guild/AwardRules', 'src/guild/Competition', 'src/guild/EpicLoot', 'src/rolls/RollOff', 'src/guild/Fame'}) do
    assert(loadfile(file .. '.lua'))('RollGod', addon)
end
local day, now = 86400, 21004*86400+4000
local item = '|cnIQ4:|Hitem:18832|h[Brutality Blade]|h|r'
local record = {history={}}
local function need(age, value, won)
    return addon.appendRoll(record, {at=now-age*day, kind='Need', item=item, instance='Molten Core',
        value=value, winning=won and value or 100, handle=age, outcome=won and 'win' or 'loss', competitors=3,
        players={{'Me',0,value,won and 3 or 1},{'Ada',0,won and 4 or 100,won and 0 or 2},
            {'Bob',0,1,0},{'Greed',3,95,0},{'Pass',5,0,0}}})
end
need(33, 99, false)
need(32, 13, true)
need(31, 8, true)
need(2, 100, false)
local off = addon.appendRoll(record, {at=now, kind='Manual', value=80, rollOff={winner='Ada', awardDie=65,
    crown=2, sr=true, item=item, contested=true, opponents={{'Ada',65,true},{'Bob',72,false}}}})
addon.appendRoll(record, {at=now, kind='Manual', value=100, rollOff={item=item, source='Raid chat'}})
local function check(expired)
    local board, list, rivals = addon.personalFame(record)
    assert(board.low.value == 8 and board.low.previous.value == 13 and board.loss.value == 100)
    assert(board.loss.previous.value == 99 and board.crowd.field == 3)
    assert(board.landslide.score == 9 and board.landslide.runner == 4)
    assert(board.miracle.value == 13 and board.strong.score == 1)
    assert(not board.tie and not board.hair)
    assert(#list == 2 and list[1].name == 'Ada' and rivals.Bob.wins == 2 and rivals.Bob.losses == 0)
    local r = rivals.Ada
    assert(r.wins == 2 and r.losses == 3 and r.streak == -2 and r.closest.gap == 0 and r.biggest.gap == 9)
    if expired then assert(not r.recent and not board.loss.row)
    else assert(r.recent[1].kind == 'SR' and r.recent[1].other == 65) end
end
check()
local players = addon.rollOffPlayers(off, {winner='Ada', result='loss'})
assert(#players == 3 and players[1][1] == 'Ada' and players[1][3] == 65)
addon.pruneHistory(record, now)
check()
check() -- never mutate archived rivalry totals while rendering
addon.pruneHistory(record, now+31*day)
check(true)
assert(#record.history == 0 and not record.fame.rivals.Ada.recent)

local db = {epicLoot={g={}}}
local function report(id, at, n, value, winner)
    db.epicLoot.g[id] = {id=id, author=id, serial=1, item=18832, at=at, opponents=n, value=value,
        winning=value, won=winner, place='Molten Core'}
end
report('Ada',now-3600,3,7,true)
report('Bob',now,5,97,true)
report('Solo',now,0,1,true)
local board = addon.guildRecords(db,'g',now)
assert(board.low.name == 'Ada' and board.crowd.row == 'Bob' and board.crowd.previous.name == 'Ada')
addon.pruneEpicLoot(db, now+21*day)
local old = addon.guildRecords(db,'g',now+21*day)
assert(old.low.name == 'Ada' and old.crowd.previous.name == 'Ada' and not old.crowd.row)
assert(not db.epicLoot.g and not next(addon.guildRecords(db,'other',now)))

-- Personal roll-offs can include a verified SR winner below another die.
-- Keep the award, but never invent a margin, top tie or strongest field.
local sr = {history={}}
addon.appendRoll(sr, {at=now, kind='Manual', value=25, rollOff={winner='Me', crown=1,
    sr=true, item=item, contested=true, opponents={{'Ada',99,false},{'Bob',25,false}}}})
local srBoard = addon.personalFame(sr, true)
assert(srBoard.miracle.field == 3 and not srBoard.tie and not srBoard.strong and not srBoard.landslide)

-- Losing witness, named winner. Include the reporter in the pool exactly once.
local function witnessed(at, value, dice, opponents)
    addon.archiveEpicRecord(db, 'seen', {at=at, item=18832, author='Bob', value=value,
        won=false, winning=92, opponents=opponents, dice=dice, observed={Ada={92,true}}})
    return db.epicRecords.seen
end
local seen = witnessed(now, 91, '9287', 2)
assert(seen.hair.name == 'Ada' and seen.hair.field == 3 and seen.strong.score == 87)
witnessed(now+1, 92, '929240', 3)
assert(seen.tie.score == 3 and seen.landslide.score == 1)
witnessed(now+2, 1, '92', 4) -- truncated report
assert(seen.crowd.field == 5 and seen.landslide.score == 1 and seen.hair.field == 3)
witnessed(now+3, 10, '9220', 2)
assert(seen.landslide.score == 72 and seen.landslide.previous.score == 1)

local rows = {{name='Bob', weeklyScore={crown=true,total=40}},
    {name='Ada', weeklyScore={crown=true,total=40}},
    {name='Cy', weeklyScore={peasant=true,total=-30}}}
local function week(n) addon.noteChampions(db, 'g', now-n*7*day, rows) end
week(4); week(2); week(2)
local weeks = db.champions.g
assert(#weeks == 2 and table.concat(weeks[1].rollGod, ',') == 'Ada,Bob' and #weeks[1].lootCursed == 1)
local crowns, reign = addon.championLeaders(weeks, now)
assert(crowns.score == 2 and crowns.tip == 'Ada, Bob' and reign.score == 1)
rows[1].weeklyScore.total = 41
week(1); week(0)
crowns, reign = addon.championLeaders(weeks, now)
assert(crowns.name == 'Bob' and crowns.score == 3 and reign.score == 2)
print('Hall of Fame records, rivalry archives and weekly snapshots passed')
