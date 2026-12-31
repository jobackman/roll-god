local addon = {}
for _, file in ipairs({"src/data/Storage.lua", "src/data/Stats.lua", "src/data/LuckStats.lua"}) do
    assert(loadfile(file))("RollGod", addon)
end
local function near(a,b) assert(math.abs(a-b) < .00001) end
near(addon.luckPercent(1,1),0)
near(addon.luckPercent(1,100),99)
near(addon.luckPercent(2,101),49.5)
near(addon.luckPercent(2,200),99.99)
near(addon.luckPercent(101,5101),50)
assert(addon.luckPercent(500,32500) > addon.luckPercent(5,325))

local db, now = {records={}}, 2000000000
local item = "|cnIQ4:|Hitem:123|h[Staff]|h|r"
local function roll(kind,value,outcome,n,link)
    now = now+1
    addon.record(db,"me",{at=now,kind=kind,value=value,item=kind ~= "Manual" and item or nil,
        handle=outcome and now,outcome=outcome,competitors=n,rollOff=link,winning=99,runner=77})
end
roll("Need",99,"win",2)
roll("Greed",96,"loss",4)
roll("Need",80,"solo",1)
roll("Greed",0,"priority",2)
roll("Need",80)
roll("Manual",81)
roll("Manual",82,nil,nil,{item=item,source="Raid chat"})
roll("Manual",83,nil,nil,{item=item,crown=2,contested=true,field=8,best=90})
roll("Manual",84,nil,nil,{item=item,crown=1,contestedWin=true,sr=true})
local r = db.records.me
local function check(scope,expired)
    local stats = addon.stats(db,"me",scope,now)
    local d = addon.distribution(db,r,stats,scope,now)
    assert(d.All.count == 8 and d.All.bestHot == 8 and d.Manual.count == 4 and d["Roll-off"].count == 3)
    local s = addon.personalLuck(db,r,stats,scope,now)
    assert(s.total.contests == 3 and s.total.wins == 1 and s.total.sum == .875)
    assert(s.types.Need.count == 3 and s.types.Need.contests == 1)
    assert(s.types["Roll-off"].contests == 2 and s.types["Roll-off"].wins == 1)
    assert(s.qualities[4].count == 7 and s.qualities[4].contests == 4)
    assert(expired and not s.rows[4] or not expired and #s.rows[4] == 7)
    local raid = addon.personalLuck(db,r,stats,scope,now,"Roll-off")
    assert(raid.total.contests == 1 and raid.total.sum == .125 and raid.total.wins == 0)
    assert(not stats.All and not stats["Roll-off"])
end
check("today",false)
check("all",false)
now = now+31*86400
addon.pruneHistory(r,now)
check("all",true)
check("all",true)
addon.filter(db,123,true)
local stats = addon.stats(db,"me","all",now)
assert(addon.distribution(db,r,stats,"all",now).All.count == 4)
assert(addon.personalLuck(db,r,stats,"all",now).total.contests == 0)
addon.filter(db,123,false)
check("all",true)
r.luckArchive = nil -- Legacy saves preserve dice, but not order or field sizes.
local legacy = addon.distribution(db,r,addon.stats(db,"me","all",now),"all",now)
assert(legacy.All.count == 8 and not legacy.All.bestHot and not legacy["Roll-off"])
print("personal luck OK")
