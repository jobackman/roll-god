local addon, now, emit, native = {}, 0
function GetTime() return now end
function IsInRaid() return true end
function GetNumGroupMembers() return 3 end
function UnitIsGroupLeader(unit) return unit == 'raid1' end
function GetUnitName(unit) return unit end
function GetLootMethod() return 'master', nil, 2 end
function issecretvalue(value) return value == 'secret' end
function CreateFrame()
    return {RegisterEvent=function() end, SetScript=function(_, _, callback) emit = callback end}
end
C_Timer = {After=function() end}
function addon.itemID(link) return link:match('item:(%d+)') end
assert(loadfile('src/rolls/RollOff.lua'))('RollGod', addon)
assert(loadfile('src/integrations/RaidChat.lua'))('RollGod', addon)
addon.registerRollOffSource('Native', function(source) native=source; return true end)
addon.initRollOffs()
addon.initRaidChat()
local link = '|Hitem:123:4|h[Ring]|h'
local request = '{rt3} Gargul : You have 30 seconds to roll on |cnIQ4:'..link..'|r - /roll for MS or /roll 99 for OS'
local function chat(msg, sender) emit(nil, 'CHAT_MSG_RAID_WARNING', msg, sender or 'raid1') end
local function roll()
    local die, row = {value=42}, {}
    addon.associateManual(die, {history={row}, revision=1})
    assert(die.rollOff == row.rollOff)
    return row
end
chat(request, 'raid3'); chat(request, 'secret'); chat(link); chat('Roll for '..link..link)
assert(not roll().rollOff)
chat(request)
local info = roll().rollOff
assert(info.item == link and info.source == 'Raid chat' and not info.winner and not info.crown)
chat('{rt3} Gargul : Stop your rolls!')
assert(not roll().rollOff)
chat('Roll for '..link, 'raid2')
assert(roll().rollOff)
now = 30
assert(not roll().rollOff)
chat(link..' SR roll now')
assert(roll().rollOff)
emit(nil, 'GROUP_LEFT')
assert(not roll().rollOff)
chat(request)
native:start({id=1, item=link})
chat(request)
local row = roll()
assert(not row.rollOff)
native:accept({id=1, item=link, mine=true, value=42, low=1, high=100})
assert(row.rollOff.source == 'Native')
native:stop(1)
assert(not roll().rollOff)
print('Raid chat fallback passed')
