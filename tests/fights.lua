-- Run from the repository root using Lua 5.0: lua tests/fights.lua
local now, in_combat, dead = 0, true, false
function GetTime() return now end
function GetNumRaidMembers() return 2 end
function GetNumPartyMembers() return 0 end
function UnitExists(unit) return unit == 'target' or unit == 'player' or unit == 'raid1' or unit == 'raid2' end
function UnitIsPlayer(unit) return UnitExists(unit) and unit ~= 'target' end
function UnitIsFriend(_, unit) return unit ~= 'target' end
function UnitIsDead(unit) return unit == 'target' and dead end
function UnitAffectingCombat(unit) return UnitExists(unit) and in_combat and not UnitIsDead(unit) end
function UnitClassification() return 'worldboss' end
function UnitLevel() return -1 end
function UnitName(unit)
  if unit == 'target' then return 'Hakkar' end
  if unit == 'player' or unit == 'raid1' then return 'Tester' end
  if unit == 'raid2' then return 'Healer' end
end
function UnitClass() return 'Priest', 'PRIEST' end
function UnitHealth() return 50 end
function UnitHealthMax() return 100 end
function CreateFrame()
  return {scripts={},RegisterEvent=function() end,SetScript=function(self,k,fn) self.scripts[k]=fn end}
end
gsub,strsub=string.gsub,string.sub
UNITDIESOTHER='%s dies.'
ShaguDPS={parser={},config={merge_pets=1,saved_fights=15,saved_wipes=5},data={damage={[0]={},[1]={}},heal={[0]={},[1]={}},classes={Tester='PRIEST',Healer='PRIEST'}}}
dofile('parser.lua')
dofile('fights.lua')
local parser, fights = ShaguDPS.parser, ShaguDPS.fights
local function scan()
  this=fights
  fights.scripts.OnUpdate()
end
local function heal()
  parser:AddData('Healer','Heal','Tester',100,2,'heal')
end
parser.combat:UpdateState()
parser:AddData('Tester','Smite','Hakkar',1000,2,'damage')
scan()
now=60
event,arg1='CHAT_MSG_COMBAT_HOSTILE_DEATH','Hakkar dies.'
fights.scripts.OnEvent()
dead,in_combat=true,false
parser.combat:UpdateState()
assert(table.getn(fights.list)==1 and fights.list[1].kill, 'save real boss kill')
-- Healing after combat starts a small parser segment while the corpse remains targeted.
now=61
heal()
scan()
now=67
heal()
now=73
parser.combat:UpdateState()
assert(table.getn(fights.list)==1, 'post-kill healing with a boss corpse must not create a duplicate wipe')
assert(fights.list[1].damage.Tester._sum==1000, 'preserve original kill data')
-- An alive but unengaged boss must not turn pre-pull healing into a wipe either.
now,dead=75,false
heal()
scan()
now=81
heal()
now=87
parser.combat:UpdateState()
assert(table.getn(fights.list)==1, 'pre-pull healing must not save a boss attempt')
-- A genuine subsequent pull and wipe should still be kept separately.
now,in_combat=90,true
parser.combat:UpdateState()
parser:AddData('Tester','Smite','Hakkar',200,2,'damage')
scan()
now=99
parser:AddData('Tester','Smite','Hakkar',200,2,'damage')
now,in_combat=100,false
parser.combat:UpdateState()
assert(table.getn(fights.list)==2 and not fights.list[1].kill, 'retain a genuine new wipe')
assert(fights.list[1].name=='Hakkar' and fights.list[2].kill)
assert(fights.list[2].duration==60 and fights.list[1].duration==9, 'fights end at the kill or the last blow')
-- Saved history must be a snapshot, independent of later segment edits.
ShaguDPS.data.damage[1].Tester._sum=9999
assert(fights.list[2].damage.Tester._sum==1000)
-- Unseen pets can open a pull, even if their first hit precedes combat flags.
local damage = ShaguDPS.data.damage
for _, merge in ipairs({1, 0}) do
  ShaguDPS.config.merge_pets = merge
  local pet = (merge == 1 and 'Infernal' or 'Felguard') .. ' (Tester)'
  local row = merge == 1 and 'Tester' or pet
  local before = damage[0][row] and damage[0][row]._sum or 0
  local previous = damage[1]
  now = now + 1
  ShaguDPS.config.track_all_units = 1
  parser:AddData('Outsider','Attack','Hakkar',50,1,'damage')
  assert(damage[1]==previous and not parser.fight.active, 'outsiders cannot start a pending segment')
  ShaguDPS.config.track_all_units = 0
  parser:AddData(pet,'Immolation','Hakkar',40,4,'damage')
  assert(damage[1]~=previous and damage[1][row]._sum==40, 'first pet hit starts the segment')
  in_combat=true
  parser.combat:UpdateState()
  scan()
  parser:AddData(pet,'Auto Hit','Hakkar',392,1,'damage')
  assert(damage[1][row]._sum==432 and damage[0][row]._sum==before+432, 'both views keep both hits')
  local finalDuration
  ShaguDPS.config.time_mode = 1
  parser.callbacks.refresh[1] = function()
    finalDuration = parser:GetFightTime(1)
  end
  now=now+8
  parser:AddData(pet,'Auto Hit','Hakkar',0,1,'damage')
  now,in_combat=now+6,false
  parser.combat:UpdateState()
  assert(finalDuration==8, 'combat end refreshes the bar with the final fight duration')
  parser.callbacks.refresh[1] = nil
  assert(fights.list[1].damage[row]._sum==432, 'saved fight keeps the opening hit')
end
ShaguDPS.config.merge_pets = 1
-- Power Overwhelming keeps hurting the caster's own demon after the fight.
local finished, history = damage[1], table.getn(fights.list)
local overall = damage[0].Tester._sum
for i = 1, 5 do
  now = now + 1
  parser:AddData('Tester','Power Overwhelming','Infernal',60,1,'damage')
  parser.combat:UpdateState()
end
assert(damage[1]==finished and not parser.fight.active, 'demon upkeep damage must not start a segment')
assert(damage[0].Tester._sum==overall, 'demon upkeep damage is not damage done')
now,in_combat = now+1,true
parser:AddData('Tester','Shadow Bolt','Hakkar',500,32,'damage')
parser.combat:UpdateState()
parser:AddData('Tester','Power Overwhelming','Infernal',60,1,'damage')
assert(damage[1]~=finished and damage[1].Tester._sum==500, 'a real hit still starts the next segment')
now,in_combat = now+2,false
parser.combat:UpdateState()
assert(table.getn(fights.list)==history, 'short fights stay out of the history')
-- Healing before the pull and leaving combat late don't count as fight time.
now = now+10
heal()
now,in_combat = now+4,true
parser:AddData('Tester','Smite','Hakkar',100,2,'damage')
parser.combat:UpdateState()
now = now+20
parser:AddData('Tester','Smite','Hakkar',100,2,'damage')
now = now+3
heal()
now,in_combat = now+9,false
parser.combat:UpdateState()
assert(parser:GetFightTime(1)==20, 'fight time runs from the first to the last blow')
-- An enemy's opening blow starts the clock before the group's first damage.
now = now+10
parser:Engage()
now,in_combat = now+2,true
parser:AddData('Tester','Smite','Hakkar',100,2,'damage')
parser.combat:UpdateState()
now = now+10
parser:AddData('Tester','Smite','Hakkar',100,2,'damage')
now,in_combat = now+5,false
parser.combat:UpdateState()
assert(parser:GetFightTime(1)==12, 'an incoming opening blow counts')
-- A blow that no fight followed is forgotten.
parser:Engage()
now = now+8
parser.combat:UpdateState()
assert(not parser.fight.pending, 'stale opening blows expire')
-- The next fixture starts its own clock and scan state.
-- Modern ClassicAPI: destination GUID, not localized text or source, decides kills.
CombatLogGetCurrentEventInfo = function() end
local guid = '0xBOSS1'
UnitGUID = function() return guid end
dofile('fights.lua')
fights = ShaguDPS.fights
now, in_combat, dead = 110, true, false
parser.fight.active = true
parser.OnFightStart()
scan()
event, arg1 = 'CHAT_MSG_COMBAT_HOSTILE_DEATH', 'Hakkar dies.'
fights.scripts.OnEvent()
event, arg2, arg8 = 'COMBAT_LOG_EVENT_UNFILTERED', 'UNIT_DIED', '0xOTHER'
fights.scripts.OnEvent()
parser.OnFightEnd(10)
assert(not fights.list[1].kill, 'ignore a same-name mob or unrelated death')
now = 120
parser.OnFightStart()
scan()
event, arg2, arg3, arg8 = 'COMBAT_LOG_EVENT_UNFILTERED', 'UNIT_DIED', true, guid
fights.scripts.OnEvent()
parser.OnFightEnd(10)
assert(fights.list[1].kill, 'source-less GUID death marks the boss kill')
now, guid = 130, nil
parser.OnFightStart()
scan()
event, arg1 = 'CHAT_MSG_COMBAT_HOSTILE_DEATH', 'Hakkar dies.'
fights.scripts.OnEvent()
parser.OnFightEnd(10)
assert(fights.list[1].kill, 'chat fallback when boss GUID cannot be resolved')
-- Majordomo Executus turns friendly instead of dying.
guid = '0xBOSS2'
local friendly, charmed, fallen = false, false, {}
local exists, isfriend = UnitExists, UnitIsFriend
function UnitExists(unit) return unit == guid or exists(unit) end
function UnitIsFriend(player, unit)
  if unit == guid or unit == 'target' then return friendly end
  return isfriend(player, unit)
end
function UnitIsCharmed(unit) return unit == guid and charmed end
function UnitIsDeadOrGhost(unit) return fallen[unit] end
local function attempt(during, after)
  now = now + 20
  friendly, charmed, fallen = false, false, {}
  parser.OnFightStart()
  scan()
  if during then during() end
  now = now + 2
  scan()
  if after then after() end
  parser.OnFightEnd(10)
  return fights.list[1]
end
assert(attempt(function() friendly = true end).kill, 'a surrender during the fight is a kill')
assert(attempt(nil, function() friendly = true end).kill, 'a surrender that ends the fight is a kill')
assert(not attempt(function() friendly, charmed = true, true end, function() friendly = false end).kill,
  'a mind controlled boss has not surrendered')
assert(not attempt(nil, function() friendly, fallen = true, {raid1=true, raid2=true} end).kill,
  'a boss that resets to friendly after a wipe has not surrendered')
-- The group can leave combat before the death is reported.
event, arg2, arg8 = 'COMBAT_LOG_EVENT_UNFILTERED', 'UNIT_DIED', guid
local late = attempt()
now = now + 1
fights.scripts.OnEvent()
assert(late.kill, 'a death right after the fight makes it a kill')
late = attempt()
now = now + 30
fights.scripts.OnEvent()
assert(not late.kill, 'a later death belongs to another attempt')
-- Healing alone next to an engaged boss is no attempt.
local count, current = table.getn(fights.list), damage[1]
damage[1] = {}
attempt()
damage[1] = current
assert(table.getn(fights.list) == count, 'healing alone is no attempt')

-- Encounters with several bosses are kills only once all of them are beaten.
C_InstanceEncounter = {}
local units, seen, corpse, turned = {}, {}, {}, {}
UnitGUID = function(unit) return unit == 'target' and '0xONE' or units[unit] end
function UnitExists(unit) return seen[unit] or exists(unit) end
function UnitIsDead(unit) return corpse[unit] end
function UnitIsFriend(player, unit)
  if string.find(unit, '^0x') then return turned[unit] end
  return isfriend(player, unit)
end
dofile('fights.lua')
fights = ShaguDPS.fights
local function dies(id, hidden)
  corpse[id] = not hidden
  event, arg2, arg8 = 'COMBAT_LOG_EVENT_UNFILTERED', 'UNIT_DIED', id
  fights.scripts.OnEvent()
end
local function tick() now = now + 1; scan() end
local function pull(one, two)
  now, corpse, turned, fallen = now + 20, {}, {}, {}
  units = {boss1=one, boss2=two}
  seen = {[one]=true}
  if two then seen[two] = true end
  parser.OnFightStart()
  tick(); tick()
end
local function finish() parser.OnFightEnd(10); units = {}; return fights.list[1] end
local everyone = {raid1=true, raid2=true}
pull('0xONE', '0xTWO'); dies('0xONE'); tick(); fallen = everyone
assert(not finish().kill, 'a wipe after the first of two bosses died is a wipe')
pull('0xONE', '0xTWO'); dies('0xONE'); tick(); dies('0xTWO')
assert(finish().kill, 'both bosses dead is a kill')
pull('0xONE'); dies('0xONE'); tick(); units.boss2, seen['0xTWO'] = '0xTWO', true; tick(); fallen = everyone
assert(not finish().kill, 'a wipe on a boss that joined after the first death is a wipe')
pull('0xONE', '0xTWO'); seen['0xTWO'] = nil; dies('0xONE'); fallen = everyone
assert(finish().kill, 'a boss that left before the last death does not prevent the kill')
pull('0xONE', '0xTWO'); seen['0xTWO'] = nil; dies('0xONE'); seen['0xTWO'] = true; tick()
assert(not finish().kill, 'a boss that was only out of sight still has to be beaten')
pull('0xONE', '0xTWO'); dies('0xONE'); seen['0xTWO'] = nil; tick()
assert(finish().kill, 'a boss that vanishes while the group stands was beaten')
pull('0xONE', '0xTWO'); dies('0xONE'); tick(); seen['0xTWO'] = nil; fallen = everyone
assert(not finish().kill, 'a boss out of sight of a dead group was not beaten')
pull('0xONE', '0xTWO'); dies('0xONE'); turned['0xTWO'] = true; tick()
assert(finish().kill, 'one dead and one surrendered boss is a kill')
pull('0xREAL'); dies('0xREAL')
assert(finish().kill, 'the encounter bosses decide, not the skull level add that was targeted')
pull('0xONE', '0xTWO'); dies('0xONE'); local close = finish()
assert(not close.kill); now = now + 1; dies('0xTWO')
assert(close.kill, 'the last death reported after the fight completes the kill')
C_InstanceEncounter = nil
UnitExists, UnitIsFriend = exists, isfriend
print('Fight history regression checks passed (Lua 5.0)')

-- Existing mixed saved history migrates without changing IDs or snapshots.
local saved = {}
for id = 40, 1, -1 do
 table.insert(saved, {id=id,kill=math.mod(id,2)==0,name='Boss '..id,classes={},damage={},heal={}})
end
ShaguDPS_Fights=saved
event='VARIABLES_LOADED'
fights.scripts.OnEvent()
assert(table.getn(fights.list)==40,'nothing is dropped before the settings are loaded')
fights:Trim()
local kills,wipes=0,0
for _, fight in ipairs(fights.list) do
 if fight.kill then kills=kills+1 else wipes=wipes+1 end
end
assert(kills==15 and wipes==5 and table.getn(fights.list)==20,'independent history limits')
assert(fights.list==saved and fights.next_id==41,'preserve saved table and monotonic IDs')
assert(fights:Get(40) and fights:Get(12) and not fights:Get(10),'newest fifteen kills retained')
assert(fights:Get(39) and fights:Get(31) and not fights:Get(29),'newest five wipes retained')
table.insert(fights.list,1,{id=41,kill=false})
fights:Trim()
assert(fights:Get(12) and not fights:Get(31),'new wipe cannot evict a kill')
table.insert(fights.list,1,{id=42,kill=true})
fights:Trim()
assert(fights:Get(41) and not fights:Get(12),'new kill cannot evict a wipe')
ShaguDPS.config.saved_fights,ShaguDPS.config.saved_wipes=3,0
fights:Trim()
assert(table.getn(fights.list)==3 and fights:Get(42) and fights:Get(38) and not fights:Get(41),'lower limits drop the oldest')
fights:Reset()
assert(table.getn(saved)==0,'reset clears kills and wipes')
print('15 kill / 5 wipe retention, migration and reset checks passed (Lua 5.0)')
