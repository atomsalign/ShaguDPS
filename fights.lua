if ShaguDPS_Classic then setfenv(1, ShaguDPS_Classic) end   -- 1.14.2, see Classic.lua
-- Fight history: a copy of the "current" segment of each boss fight, kept
-- in ShaguDPS_Fights (per character, so it survives a reload or logout).
--
-- A fight counts as a boss fight when somebody in the group targeted a boss
-- (classification "worldboss" or a skull level) while it ran. It is named
-- after that boss, and marked as a kill when every boss of the fight died or
-- surrendered.

local parser = ShaguDPS.parser
local data = ShaguDPS.data
local config = ShaguDPS.config

local fights = CreateFrame("Frame")
ShaguDPS.fights = fights

-- newest first: { id, name, kill, duration, ended, damage, heal, classes } and
-- the data of the optional modes that were on
fights.list = {}
fights.next_id = 1

-- Keep the existing saved list/IDs, with independent retention per result.
-- Called once the settings are loaded, when they change and for a new fight.
fights.Trim = function(self)
  local kills, wipes, i = 0, 0, 1
  while i <= table.getn(self.list) do
    local fight = self.list[i]
    if fight.kill then kills = kills + 1 else wipes = wipes + 1 end
    if (fight.kill and kills > config.saved_fights) or (not fight.kill and wipes > config.saved_wipes) then
      table.remove(self.list, i)
    else
      i = i + 1
    end
  end
end

local boss, boss_dead
-- GUID of each boss of the fight: true once it is beaten
local bosses = {}
-- the boss found by its unit's target, until ClassicAPI names the bosses
local scanned
-- the last wipe saved, while its bosses may still turn out to be dead
local wipe, wipe_bosses, wipe_time
-- the optional modes that were on when the fight started
local recorded = {}
local structured_deaths = CombatLogGetCurrentEventInfo and UnitGUID
-- did a boss join the fight, and when to look at an enemy again to find out
local joined
local met = {}

-- A boss that joins later than this, in seconds, was pulled during trash.
-- Adds that are pulled with their boss are hit within two seconds of it.
local PULL = 5

-- bosses whose fight begins with their adds
local late_bosses = {
  [12435] = true, -- Razorgore
  [10162] = true, -- Lord Victor Nefarius
  [11583] = true, -- Nefarian
  [15341] = true, -- General Rajaxx
  [15990] = true, -- Kel'Thuzad
  [16060] = true, -- Gothik
}

-- ClassicAPI keeps every boss of an encounter in these units until it ends
local boss_units = C_InstanceEncounter and UnitGUID
  and { "boss1", "boss2", "boss3", "boss4", "boss5" } or {}

local function HasBossRank(unit)
  return UnitClassification(unit) == "worldboss" or UnitLevel(unit) == -1
end

local function IsBoss(unit)
  if not UnitExists(unit) or UnitIsPlayer(unit) or UnitIsFriend("player", unit) then return nil end
  -- Post-fight heals can open another parser segment while someone still
  -- targets the corpse. Only an engaged, living boss identifies a new attempt.
  if UnitIsDead(unit) or not UnitAffectingCombat(unit) then return nil end
  return HasBossRank(unit)
end

local function GroupStanding()
  local unit, count = "raid", GetNumRaidMembers()
  if count == 0 then unit, count = "party", GetNumPartyMembers() end
  local alive = 0
  for i = 1, count do
    if not UnitIsDeadOrGhost(unit .. i) then alive = alive + 1 end
  end
  if unit == "party" then
    count = count + 1
    if not UnitIsDeadOrGhost("player") then alive = alive + 1 end
  end
  return alive * 4 > count
end

-- Bosses like Majordomo Executus turn friendly instead of dying. A mind
-- controlled boss (Razorgore) is friendly too, and so is one that resets to
-- its friendly state after a wipe (Vaelastrasz).
local function Surrendered(guid)
  return UnitIsFriend("player", guid) and not UnitIsCharmed(guid) and GroupStanding()
end

local function ReadBosses()
  for _, unit in ipairs(boss_units) do
    local guid = UnitGUID(unit)
    if guid then
      if scanned then
        bosses[scanned] = nil
        scanned = nil
      end
      bosses[guid] = bosses[guid] or false
    end
  end
end

-- mark the bosses that are seen dead or surrendered
local function MarkBeaten()
  local marked
  for guid, beaten in pairs(bosses) do
    if not beaten and UnitExists(guid) and (UnitIsDead(guid) or Surrendered(guid)) then
      bosses[guid] = true
      marked = true
    end
  end
  return marked
end

-- Some bosses leave instead of dying (Lord Victor Nefarius). With "gone", a
-- boss out of sight doesn't stand in the way of a kill.
local function AllBeaten(list, gone)
  local any
  for guid, beaten in pairs(list) do
    if beaten then
      any = true
    elseif not gone or UnitExists(guid) then
      return nil
    end
  end
  return any
end

-- The group can leave combat just before the boss dies or surrenders.
local function LateKill(limit)
  if GetTime() - wipe_time <= limit then
    wipe.kill = true
    if not fights:Get(wipe.id) then table.insert(fights.list, 1, wipe) end
    fights:Trim()
  end
  wipe = nil
end

-- Majordomo Executus leaves combat at once, but turns friendly a while later
-- and stays for half a minute.
local SURRENDER = 35
local function LateSurrender()
  if GetTime() - wipe_time > SURRENDER then return end
  for guid, beaten in pairs(wipe_bosses) do
    if not beaten and UnitExists(guid) and Surrendered(guid) then wipe_bosses[guid] = true end
  end
  if AllBeaten(wipe_bosses, true) then LateKill(SURRENDER) end
end

-- the units whose targets are checked for a boss
local scan_units = { "target", "targettarget" }
for i = 1, 4 do table.insert(scan_units, "party" .. i .. "target") end
for i = 1, 40 do table.insert(scan_units, "raid" .. i .. "target") end

local function ScanForBoss()
  local raid = GetNumRaidMembers()
  for _, unit in pairs(scan_units) do
    -- skip raid units of a smaller raid
    local _, _, n = string.find(unit, "^raid(%d+)")
    if not n or tonumber(n) <= raid then
      if IsBoss(unit) then
        local guid = UnitGUID and UnitGUID(unit)
        if type(guid) ~= "string" or guid == "" then guid = nil end
        return UnitName(unit), guid
      end
    end
  end
end

-- The first boss of a fight starts a new segment when the group was already
-- fighting something else. The trash stays in Overall. Without creature ids
-- there is no telling which bosses begin with their adds: those fights stay whole.
local function Join(guid)
  if joined then return end
  local fight = parser.fight
  local id = guid and UnitCreatureID and UnitCreatureID(guid)
  if id and fight.hit and GetTime() - fight.start > PULL and not late_bosses[id] then
    parser:SplitFight()
  end
  joined = true
end

parser.OnBlow = function(enemy)
  if joined or not UnitCreatureID or (met[enemy] or 0) > GetTime() then return end
  if not UnitExists(enemy) then
    -- 1.14.2 only knows a unit while somebody targets it
    met[enemy] = GetTime() + .5
    return
  end
  met[enemy] = 1e9
  if not UnitIsPlayer(enemy) and not UnitIsDead(enemy) and HasBossRank(enemy) then Join(enemy) end
end

local function Copy(t)
  local c = {}
  for k, v in pairs(t) do
    c[k] = type(v) == "table" and Copy(v) or v
  end
  return c
end

local function Spells(entry)
  local names = {}
  for name in pairs(entry) do
    if string.sub(name, 1, 1) ~= "_" then table.insert(names, name) end
  end
  table.sort(names)
  return names
end

-- A saved player keeps the hit counts of all spells in one text, in the order
-- of the spell names. A table for each spell would double the saved history.
local function CopySegment(segment)
  local copy = Copy(segment)
  for _, entry in pairs(copy) do
    if entry._hits then
      local counts = {}
      for i, name in ipairs(Spells(entry)) do
        local hit = entry._hits[name]
        counts[i] = hit and table.concat(hit, ",") or "0,0,0,0"
      end
      entry._hits = table.concat(counts, ";")
    end
  end
  return copy
end

-- hit counts by spell of a live or a saved player
fights.Hits = function(entry)
  if type(entry._hits) ~= "string" then return entry._hits end
  local hits, names, i = {}, Spells(entry), 0
  for count, direct, crits, biggest in string.gfind(entry._hits, "(%d+),(%d+),(%d+),([%d%.]+)") do
    i = i + 1
    if names[i] then
      hits[names[i]] = { tonumber(count), tonumber(direct), tonumber(crits), tonumber(biggest) }
    end
  end
  return hits
end

-- class and pet owner of everyone in the fight, so colors and pet names
-- still work after a reload
fights.Classes = function(segments)
  local c = {}
  for _, segment in pairs(segments) do
    for name in pairs(segment) do
      c[name] = data.classes[name]
      local owner = data.classes[name]
      if owner and data.classes[owner] then c[owner] = data.classes[owner] end
    end
  end
  return c
end

fights.Get = function(self, id)
  for _, fight in pairs(self.list) do
    if fight.id == id then return fight end
  end
end

fights.Reset = function(self)
  while table.getn(self.list) > 0 do table.remove(self.list) end
end

-- the fight shown by a window: segment 2 with config.fight = id
fights.ForWindow = function(self, wconfig)
  local fight = self:Get(wconfig.fight)
  if fight then
    -- restore class colors of fights from an earlier session
    for name, class in pairs(fight.classes) do
      if not data.classes[name] then data.classes[name] = class end
    end
  end
  return fight
end

parser.OnFightStart = function()
  for setting in pairs(parser.views) do
    recorded[setting] = config[setting] == 1 and parser:CanRecord(setting)
  end
  boss, boss_dead, scanned, joined = nil, nil, nil, nil
  bosses, met = {}, {}
end

-- after a reload, the boss may have been in the fight for long
parser.OnFightResume = function()
  parser.OnFightStart()
  joined = true
end

parser.OnFightEnd = function(duration)
  if not boss or duration < 5 then return end
  -- healing alone, near a boss that is still in combat after a wipe, is no attempt
  if not next(data.damage[1])
    and not next(data.dispels_done[1]) and not next(data.dispels_received[1]) then return end
  if next(bosses) then
    MarkBeaten()
    boss_dead = AllBeaten(bosses, true)
      and (boss_dead or AllBeaten(bosses) or GroupStanding()) or nil
  end

  local fight = {
    id = fights.next_id,
    name = boss,
    kill = boss_dead,
    duration = duration,
    ended = date and date("%H:%M") or "",
    damage = CopySegment(data.damage[1]),
    heal = CopySegment(data.heal[1]),
  }
  local segments = { fight.damage, fight.heal }
  for setting, keys in pairs(parser.views) do
    if recorded[setting] and config[setting] == 1 then
      for _, key in ipairs(keys) do
        fight[key] = Copy(data[key][1])
        table.insert(segments, fight[key])
      end
    end
  end
  fight.classes = fights.Classes(segments)

  parser.saved = fight
  fights.next_id = fights.next_id + 1
  table.insert(fights.list, 1, fight)
  fights:Trim()

  wipe = not boss_dead and fight or nil
  wipe_bosses, wipe_time = bosses, GetTime()
  boss, boss_dead, scanned = nil, nil, nil
  bosses = {}
end

-- look for the bosses once a second while a fight runs
fights:SetScript("OnUpdate", function()
  if (this.tick or 0) > GetTime() then return end
  this.tick = GetTime() + 1
  if wipe then LateSurrender() end
  if not parser.fight.active then return end
  if not boss then
    local name, guid = ScanForBoss()
    if name then Join(guid) end
    ReadBosses()
    boss = name
    if guid and not next(bosses) then
      bosses[guid] = false
      scanned = guid
    end
  else
    ReadBosses()
    if not next(bosses) then return end
    -- another boss can join after the first one died (C'Thun)
    if MarkBeaten() then parser:Engage() end
    boss_dead = AllBeaten(bosses, boss_dead)
  end
end)

-- "Onyxia dies."
local death_pattern
if UNITDIESOTHER then
  -- escape the pattern characters of the text, then turn "%s" into a capture
  death_pattern = string.gsub(UNITDIESOTHER, "([%.%-%+%*%?%[%]%^%$%(%)])", "%%%1")
  death_pattern = "^" .. string.gsub(death_pattern, "%%s", "(.+)") .. "$"
end

fights:RegisterEvent("CHAT_MSG_COMBAT_HOSTILE_DEATH")
fights:RegisterEvent("VARIABLES_LOADED")
if structured_deaths then fights:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED") end
fights:SetScript("OnEvent", function()
  if event == "VARIABLES_LOADED" then
    ShaguDPS_Fights = ShaguDPS_Fights or {}
    fights.list = ShaguDPS_Fights
    for _, fight in pairs(fights.list) do
      if fight.id >= fights.next_id then fights.next_id = fight.id + 1 end
    end
  elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
    -- Death events often have no source; match the destination GUID directly.
    if arg2 ~= "UNIT_DIED" or not arg8 then return end
    if bosses[arg8] == false then
      bosses[arg8] = true
      parser:Engage()
      ReadBosses()
      MarkBeaten()
      boss_dead = AllBeaten(bosses, true)
    elseif wipe and wipe_bosses[arg8] == false then
      wipe_bosses[arg8] = true
      if AllBeaten(wipe_bosses, true) then LateKill(5) end
    end
  elseif event == "CHAT_MSG_COMBAT_HOSTILE_DEATH" and death_pattern and arg1 then
    local _, _, name = string.find(arg1, death_pattern)
    if not name then return end
    if name == boss and not (structured_deaths and next(bosses)) then
      -- some bosses die by script, after the last blow
      boss_dead = true
      parser:Engage()
    elseif wipe and name == wipe.name and not (structured_deaths and next(wipe_bosses)) then
      LateKill(5)
    end
  end
end)
