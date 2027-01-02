if ShaguDPS_Classic then setfenv(1, ShaguDPS_Classic) end   -- 1.14.2, see Classic.lua
-- load public variables into local
local parser = ShaguDPS.parser

local data = ShaguDPS.data
local config = ShaguDPS.config

-- populate all valid player units
local validUnits = { ["player"] = true }
for i=1,4 do validUnits["party" .. i] = true end
for i=1,40 do validUnits["raid" .. i] = true end

-- populate all valid player pets
local validPets = { ["pet"] = true }
for i=1,4 do validPets["partypet" .. i] = true end
for i=1,40 do validPets["raidpet" .. i] = true end

-- find unitstr by name
local unit_cache = {}
local function UnitByName(name)
  -- skip all scans if cache is still valid
  if unit_cache[name] and UnitName(unit_cache[name]) == name then
    return unit_cache[name]
  end

  -- scan players for current name
  for unit in pairs(validUnits) do
    if UnitName(unit) == name then
      unit_cache[name] = unit
      return unit
    end
  end

  -- scan pets for current name
  for unit in pairs(validPets) do
    if UnitName(unit) == name then
      unit_cache[name] = unit
      return unit
    end
  end
end

parser.UnitByName = UnitByName

-- trim leading and trailing spaces; names repeat on every hit, so remember
-- the results instead of building new strings each time
local trim_cache, trim_count = {}, 0
local function trim(str)
  local clean = trim_cache[str]
  if not clean then
    clean = gsub(str, "^%s*(.-)%s*$", "%1")
    if trim_count > 1000 then trim_cache, trim_count = {}, 0 end
    trim_cache[str] = clean
    trim_count = trim_count + 1
  end
  return clean
end

-- Cache labels per pet and spell; repeated hits only perform table lookups.
local pet_actions = {}
local function PetAction(source, action)
  local pet = pet_actions[source]
  if not pet then
    pet = { prefix = "Pet: " .. gsub(source, "%s%(.-%)$", "") .. " - ", spells = {} }
    pet_actions[source] = pet
  end
  action = action or UNKNOWN or "Unknown"
  local label = pet.spells[action]
  if not label then
    label = pet.prefix .. action
    pet.spells[action] = label
  end
  return label
end

local function combat()
  -- check if in combat
  if UnitAffectingCombat("player") or UnitAffectingCombat("pet") then
    return true
  end

  local raid = GetNumRaidMembers()
  local group = GetNumPartyMembers()

  if raid >= 1 then
    for i = 1, raid do
      -- check if any raid member is infight
      if UnitAffectingCombat("raid"..i) or UnitAffectingCombat("raidpet"..i) then return true end
    end
  else
    for i = 1, group do
      -- check if any group member is infight
      if UnitAffectingCombat("party"..i) or UnitAffectingCombat("partypet"..i) then return true end
    end
  end

  return nil
end

parser.InCombat = combat

local start_next_segment = nil

-- fight timer: the time a fight lasted, shared by everyone in it. Used for the
-- "Fight Duration" time mode instead of each unit's own active time.
local fight = { active = nil, start = 0, last = 0, current = 0, total = 0 }
parser.fight = fight

local function RefreshWindows()
  for _, callback in pairs(parser.callbacks.refresh) do callback() end
end

-- the enemy of the blow that opened the pending fight
local opener

local function FightStart(now)
  fight.active = true
  fight.start = fight.pending or now
  fight.last = now
  fight.hit = nil
  fight.current = 0
  if parser.OnFightStart then parser.OnFightStart() end
  if opener and parser.OnBlow then parser.OnBlow(opener) end
  fight.hit = fight.pending
  fight.pending, opener = nil, nil
end

-- Every blow between the group and an enemy. The first one starts the fight's
-- clock and the last one stops it, so heals and the wait for everyone to leave
-- combat don't count.
parser.Engage = function(self, enemy)
  local now = GetTime()
  if enemy and fight.active and parser.OnBlow then parser.OnBlow(enemy) end
  if not fight.active then
    if not fight.pending then fight.pending, opener = now, enemy end
    return
  end
  if not fight.hit then fight.start = now end
  fight.hit = now
end

local function FightStop(now)
  if not fight.active then return end
  local duration = math.max(0, (fight.hit or now) - fight.start)
  fight.active = nil
  fight.current = duration
  fight.total = fight.total + duration
  parser.ended, parser.saved = GetTime(), nil
  if parser.OnFightEnd then parser.OnFightEnd(duration) end
  -- The final duration can change after the last damage event.
  if config.time_mode == 1 then RefreshWindows() end
end

-- duration of a segment (0: overall, 1: current) in seconds, never below 1
parser.GetFightTime = function(self, segment)
  local running = fight.active and (GetTime() - fight.start) or 0
  local time
  if segment == 0 then
    time = fight.total + running
  else
    time = fight.active and running or fight.current
  end
  return math.max(1, time)
end

parser.ResetFight = function(self, overall)
  fight.active = nil
  fight.pending, opener = nil, nil
  fight.current = 0
  if overall then fight.total = 0 end
end

parser.combat = CreateFrame("Frame", "ShaguDPSCombatState", UIParent)
parser.combat:RegisterEvent("PLAYER_REGEN_DISABLED")
parser.combat:RegisterEvent("PLAYER_REGEN_ENABLED")

-- scan and trigger combat state changes
parser.combat.UpdateState = function(self)
  local state = combat() == true and "COMBAT" or "NO_COMBAT"
  if not self.oldstate or self.oldstate ~= state then
    self.oldstate = state

    if state == "NO_COMBAT" then
      start_next_segment = true
      FightStop(GetTime())
    end
  elseif state == "NO_COMBAT" and fight.active and fight.last + 5 < GetTime() then
    -- data that came in while nobody was in combat (a heal or a dot after the
    -- fight): close that short segment at its last event
    FightStop(fight.last)
    -- the heals between two fights don't belong to the next one
    start_next_segment = true
  end

  -- a blow that no fight followed
  if state == "NO_COMBAT" and fight.pending and fight.pending + 5 < GetTime() then
    fight.pending, opener = nil, nil
  end
end

-- check when player leaves/enters combat
parser.combat:SetScript("OnEvent", function()
  this:UpdateState()
end)

-- check each second
parser.combat:SetScript("OnUpdate", function()
  if ( this.tick or 1) > GetTime() then return else this.tick = GetTime() + 1 end
  this:UpdateState()

  -- keep "fight duration" windows ticking while a fight runs
  if fight.active and config.time_mode == 1 then RefreshWindows() end
end)

parser.ScanName = function(self, name)
  -- ignore invalid messages
  if not name then return end

  -- check if name matches a real player
  for unit, _ in pairs(validUnits) do
    if UnitExists(unit) and UnitName(unit) == name then
      if UnitIsPlayer(unit) then
        local _, class = UnitClass(unit)
        data["classes"][name] = class
        return "PLAYER"
      end
    end
  end

  -- detect SuperWoW pet owner
  local match, _, owner = string.find(name, "%((.*)%)", 1)
  if match and owner then
    if parser:ScanName(owner) == "PLAYER" then
      data["classes"][name] = owner
      return "PET"
    end
  end

  -- check if name matches a player pet
  for unit, _ in pairs(validPets) do
    if UnitExists(unit) and UnitName(unit) == name then
      -- parse and set pet owners
      if strsub(unit,0,3) == "pet" then
        data["classes"][name] = UnitName("player")
      elseif strsub(unit,0,8) == "partypet" then
        data["classes"][name] = UnitName("party" .. strsub(unit,9))
      elseif strsub(unit,0,7) == "raidpet" then
        data["classes"][name] = UnitName("raid" .. strsub(unit,8))
      end

      return "PET"
    end
  end

  -- assign class other if tracking of all units is set
  if config.track_all_units == 1 then
    data["classes"][name] = data["classes"][name] or "__other__"
    return "OTHER"
  else
    return nil
  end
end

-- Modes that can be turned off, by their setting, and the data they record.
-- They share segment boundaries with damage and healing, without timelines.
local views = {
  view_dispels = { "dispels_done", "dispels_received" },
  view_taken = { "taken" },
  view_targets = { "targets" },
  view_interrupts = { "interrupts" },
  view_deaths = { "deaths" },
  view_cc = { "cc_done", "cc_broken" },
}
parser.views = views

for _, keys in pairs(views) do
  for _, key in ipairs(keys) do data[key] = { [0] = {}, [1] = {} } end
end

-- Damage taken before the group's first hit. It doesn't start a segment, or a
-- fall and the last ticks after a fight would replace the finished one.
local early, early_time = nil, 0

-- crowd control before the pull, like a Sap, counts for the fight that follows
local early_cc, EARLY_CC = {}, 20
local Count

-- the same for someone who died before the group's first hit
local function EarlyDeaths()
  local kept = {}
  for name, entry in pairs(data.deaths[1]) do
    local death = entry._deaths[table.getn(entry._deaths)]
    if death and death.early and death.id + 5 > GetTime() then
      kept[name] = { _sum = 1, _ctime = 1, _cause = entry._cause, _deaths = { death } }
    end
  end
  return kept
end

local function ClearSegment()
  data.damage[1], data.heal[1] = {}, {}
  for _, keys in pairs(views) do
    for _, key in ipairs(keys) do data[key][1] = {} end
  end
end

-- end the running fight and start the next one without leaving combat
parser.SplitFight = function(self)
  FightStop(GetTime())
  ClearSegment()
  start_next_segment = nil
  FightStart(GetTime())
end

-- Continue the fight of the last session after a quick reload, or close it.
parser.RestoreFight = function(self, saved)
  fight.total, fight.current = saved.total or 0, saved.current or 0
  local since = saved.active and GetTime() - saved.last
  if since and since >= 0 and since < 120 then
    fight.active = true
    fight.start, fight.last, fight.hit = saved.start, saved.last, saved.hit
    if parser.OnFightResume then parser.OnFightResume() end
    return
  end
  if saved.active then
    fight.current = math.max(0, (saved.hit or saved.last) - saved.start)
    fight.total = fight.total + fight.current
  end
  start_next_segment = true
end

local function PrepareSegment(grouped)
  if start_next_segment and grouped then
    local deaths = EarlyDeaths()
    ClearSegment()
    if early and early_time + 5 > GetTime() then data.taken[1] = early end
    early = nil
    data.deaths[1] = deaths
    for _, cc in ipairs(early_cc) do
      if cc.time + EARLY_CC > GetTime() then
        Count(data.cc_done, cc.name, cc.target, cc.spell, cc.spell, 1)
      end
    end
    early_cc = {}
    start_next_segment = nil
    FightStart(GetTime())
  end
end

-- A death of someone in the group, with the hits before it as one text. It belongs to
-- the running or last fight and never starts one. Returns the id of the death.
parser.AddDeath = function(self, name, hits, cause)
  local death = {
    id = GetTime(), at = date and date("%H:%M") or "", hits = hits,
    into = fight.active and math.max(0, math.floor(GetTime() - fight.start)) or nil,
    early = start_next_segment and true or nil,
  }
  local segments = { data.deaths[0], data.deaths[1] }
  -- the last one to die in a wipe can be reported just after the fight was saved
  local saved = not fight.active and parser.saved
  if saved and saved.deaths and GetTime() - parser.ended < 3 then
    saved.classes[name] = data.classes[name]
    table.insert(segments, saved.deaths)
  end
  for _, segment in ipairs(segments) do
    local entry = segment[name]
    if not entry then
      entry = { _sum = 0, _ctime = 1, _deaths = {} }
      segment[name] = entry
    end
    entry._sum = entry._sum + 1
    entry._cause = cause
    table.insert(entry._deaths, death)
    if table.getn(entry._deaths) > 5 then table.remove(entry._deaths, 1) end
  end
  RefreshWindows()
  return death.id
end

-- it was no death after all; the fight may already have been saved with it
parser.RemoveDeath = function(self, name, id)
  local saved = ShaguDPS.fights and ShaguDPS.fights.list[1]
  for _, segment in pairs({ data.deaths[0], data.deaths[1], saved and saved.deaths or {} }) do
    local entry = segment[name]
    for i = entry and table.getn(entry._deaths) or 0, 1, -1 do
      if entry._deaths[i].id == id then
        table.remove(entry._deaths, i)
        entry._sum = entry._sum - 1
        entry._cause = nil
      end
    end
    if entry and entry._sum <= 0 then segment[name] = nil end
  end
  RefreshWindows()
end

-- a dispel or an interrupt, with the removed aura or interrupted spell
Count = function(view, name, other, aura, ability, from, to)
  for segment = from or 0, to or 1 do
    local entry = view[segment][name]
    if not entry then
      entry = { _sum = 0, _ctime = 1, _auras = {}, _players = {}, _abilities = {} }
      view[segment][name] = entry
    end
    entry._abilities = entry._abilities or {}
    local spell = ability or "Unknown ability"
    entry._abilities[spell] = (entry._abilities[spell] or 0) + 1
    entry._sum = entry._sum + 1
    entry._auras[aura] = (entry._auras[aura] or 0) + 1
    entry._players[other] = (entry._players[other] or 0) + 1
  end
end

-- Crowd control on an enemy, or one that somebody's hit ended. Neither starts a fight.
parser.AddCC = function(self, name, target, spell)
  if self:ScanName(name) ~= "PLAYER" then return end
  if start_next_segment then
    Count(data.cc_done, name, target, spell, spell, 0, 0)
    if table.getn(early_cc) >= 20 then table.remove(early_cc, 1) end
    table.insert(early_cc, { name = name, target = target, spell = spell, time = GetTime() })
  else
    Count(data.cc_done, name, target, spell, spell)
  end
  RefreshWindows()
end

parser.AddCCBreak = function(self, name, target, spell, ability)
  if self:ScanName(name) ~= "PLAYER" then return end
  Count(data.cc_broken, name, target, spell, ability)
  for segment = 0, 1 do data.cc_broken[segment][name]._cause = spell end
  RefreshWindows()
end

-- how long it lasted, added when it ends
parser.AddCCTime = function(self, name, seconds)
  for segment = 0, 1 do
    local entry = data.cc_done[segment][name]
    if entry then entry._time = (entry._time or 0) + seconds end
  end
  RefreshWindows()
end

local function Counted()
  if not fight.active then FightStart(GetTime()) end
  fight.last = GetTime()
  RefreshWindows()
end

parser.AddDispel = function(self, source, target, aura, ability)
  if type(source) ~= "string" or type(target) ~= "string" or type(aura) ~= "string" then return end
  local done = self:ScanName(source) == "PLAYER"
  local received = self:ScanName(target) == "PLAYER"
  if not done and not received then return end
  PrepareSegment(true)
  if done then Count(data.dispels_done, source, target, aura, ability) end
  if received then Count(data.dispels_received, target, source, aura, ability) end
  Counted()
end

-- An interrupt by a pet (Spell Lock) counts for its owner.
parser.AddInterrupt = function(self, source, guid, target, spell, ability)
  if type(source) ~= "string" or type(target) ~= "string" or type(spell) ~= "string" then return end
  local name = source
  if self:ScanName(name) ~= "PLAYER" then
    local owner = guid and UnitOwnerGUID and UnitOwnerGUID(guid)
    name = owner and UnitName(owner)
    if self:ScanName(name) ~= "PLAYER" then return end
    ability = PetAction(source, ability)
  end
  PrepareSegment(true)
  Count(data.interrupts, name, target, spell, ability)
  Counted()
end

-- Listen for dispels and interrupts independently of the selected damage
-- parser; never count failed casts.
local dispels = CreateFrame("Frame")
ShaguDPS.dispels = dispels
dispels.available = CombatLogGetCurrentEventInfo and true or nil
dispels:SetScript("OnEvent", function()
  if event ~= "COMBAT_LOG_EVENT_UNFILTERED" or arg3 then return end
  if arg2 ~= "SPELL_DISPEL" and arg2 ~= "SPELL_INTERRUPT" then return end

  local ability = type(arg12) == "number" and arg12 > 0 and type(arg13) == "string" and arg13 or nil
  if arg2 == "SPELL_DISPEL" and config.view_dispels == 1 then
    parser:AddDispel(arg5, arg9, arg16 or (arg15 and ("Aura #" .. arg15)), ability)
  elseif arg2 == "SPELL_INTERRUPT" and config.view_interrupts == 1 then
    parser:AddInterrupt(arg5, arg4, arg9, arg16 or (arg15 and ("Spell #" .. arg15)), ability)
  end
end)

-- can the current clients and data source feed this mode?
parser.CanRecord = function(self, setting)
  if setting == "view_dispels" or setting == "view_interrupts" then return dispels.available end
  if setting == "view_deaths" then return true end
  if setting == "view_cc" then return dispels.available end
  return self.active_source == "classicapi" or nil
end

parser.ClearView = function(self, setting)
  -- keep the tables themselves: session.lua saves them
  for _, key in ipairs(views[setting]) do data[key][0], data[key][1] = {}, {} end
  if setting == "view_taken" then early = nil end
end

-- stop listening for the modes that are off, and free what they recorded
parser.UpdateViews = function(self)
  for setting in pairs(views) do
    if config[setting] ~= 1 then self:ClearView(setting) end
  end
  if ShaguDPS.events then ShaguDPS.events.Update() end
  if ShaguDPS.pets then ShaguDPS.pets.Update() end
  if not dispels.available then return end
  if config.view_dispels == 1 or config.view_interrupts == 1 then
    dispels:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
  else
    dispels:UnregisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
  end
end
parser:UpdateViews()

local power_overwhelming = GetSpellInfo and GetSpellInfo(51714)
  or SpellInfo and SpellInfo(51714) or "Power Overwhelming"

-- active time: gaps of more than five seconds between hits don't count
local function CountTime(entry)
  local now = GetTime()
  local tick = entry._tick or now
  entry._ctime = (entry._ctime or 1) + (tick + 5 < now and 5 or now - tick)
  entry._tick = now
end

local function CountDamage(segment, name, detail, value)
  local entry = segment[name]
  if not entry then
    entry = { _sum = 0, _ctime = 1 }
    segment[name] = entry
  end
  entry._sum = entry._sum + value
  entry[detail] = (entry[detail] or 0) + value
  CountTime(entry)
end

-- "Ragnaros: Wrath of Ragnaros", built once for each pair
local taken_labels, taken_count = {}, 0
local function TakenLabel(source, action)
  local labels = taken_labels[source]
  if not labels then
    if taken_count > 500 then taken_labels, taken_count = {}, 0 end
    labels = {}
    taken_labels[source] = labels
    taken_count = taken_count + 1
  end
  labels[action] = labels[action] or source .. ": " .. action
  return labels[action]
end

-- damage to a player of the group; the environment (falling, lava) has no source
parser.AddTaken = function(self, name, source, action, value)
  value = tonumber(value)
  if type(name) ~= "string" or not value then return end
  if not data.classes[name] then self:ScanName(name) end

  local detail = action
  if source then detail = TakenLabel(source == name and "Self" or source, action) end

  local current = data.taken[1]
  if start_next_segment then
    local now = GetTime()
    if not early or early_time + 5 <= now then early = {} end
    early_time = now
    current = early
  end
  CountDamage(data.taken[0], name, detail, value)
  CountDamage(current, name, detail, value)
  RefreshWindows()
end

-- damage to an enemy, by who did it; follows the AddData call for the same hit
parser.AddTarget = function(self, target, source, value)
  local owner = config.merge_pets == 1 and data.classes[source]
  if owner and data.classes[owner] then source = owner end
  CountDamage(data.targets[0], target, source, tonumber(value))
  CountDamage(data.targets[1], target, source, tonumber(value))
end

-- What each spell's hits were made of: { hits, hits that could crit, crits,
-- biggest hit }. "kind" is "hit", "crit" or "tick" (periodic, can't crit).
local function CountHit(entry, action, value, kind)
  local hits = entry._hits
  if not hits then
    hits = {}
    entry._hits = hits
  end
  local hit = hits[action]
  if not hit then
    hit = { 0, 0, 0, 0 }
    hits[action] = hit
  end
  hit[1] = hit[1] + 1
  if kind ~= "tick" then hit[2] = hit[2] + 1 end
  if kind == "crit" then hit[3] = hit[3] + 1 end
  if value > hit[4] then hit[4] = value end
end

parser.AddData = function(self, source, action, target, value, school, datatype, effective_override, kind, absorb)
  -- abort on invalid input
  if type(source) ~= "string" then return end
  if not tonumber(value) then return end

  -- trim leading and trailing spaces
  source = trim(source)

  -- prevent self-damage from being tracked
  if datatype == "damage" and (source == target or action == power_overwhelming) then
    return
  end

  if datatype == "damage" and self.OnHit then self.OnHit(source, target, value) end

  -- Classify the opening source before writing to either segment. A new pet
  -- may not have an entry in data.classes until its first hit.
  local sourceType
  if start_next_segment then
    sourceType = self:ScanName(source)
    if not sourceType then return end
    PrepareSegment(sourceType == "PLAYER" or sourceType == "PET")
  end

  -- calculate effective value (heal)
  local effective = 0
  if datatype == "heal" then
    local unitstr
    local override = type(effective_override) == "number" and effective_override >= 0 and effective_override <= tonumber(value)
    if override then
      effective = effective_override
    else
      unitstr = UnitByName(target)
    end

    if unitstr then
      -- calculate the effective healing of the current data
      effective = math.max(0, math.min(UnitHealthMax(unitstr) - UnitHealth(unitstr), value))
    end
  end

  -- write both (overall and current segment)
  for segment = 0, 1 do
    local entry = data[datatype][segment]

    -- detect source and write initial table
    if not entry[source] then
      sourceType = sourceType or self:ScanName(source)
      if sourceType == "PET" then
        -- create owner table if not yet existing
        local owner = data["classes"][source]
        if not entry[owner] and parser:ScanName(owner) then
          entry[owner] = { ["_sum"] = 0, ["_ctime"] = 1 }
        end
      elseif not sourceType then
        -- invalid or disabled unit type
        break
      end

      -- create base damage table
      entry[source] = { ["_sum"] = 0, ["_ctime"] = 1 }
    end

    -- write pet damage into owners data if enabled
    local action, source = action, source
    if config.merge_pets == 1 and                 -- merge pets?
      data["classes"][source] ~= "__other__" and  -- valid unit?
      entry[data["classes"][source]]              -- has owner?
    then
      -- remove pet data
      entry[source] = nil

      action = PetAction(source, action)
      source = data["classes"][source]

      -- write data into owner
      if not entry[source] then
        entry[source] = { ["_sum"] = 0, ["_ctime"] = 1 }
      end
    end

    if entry[source] then
      -- write overall value and per spell
      entry[source][action] = (entry[source][action] or 0) + tonumber(value)
      entry[source]["_sum"] = (entry[source]["_sum"] or 0) + tonumber(value)
      if kind then CountHit(entry[source], action, tonumber(value), kind) end

      if datatype == "heal" then
        -- write effective healing sumary
        entry[source]["_esum"] = (entry[source]["_esum"] or 0) + tonumber(effective)

        -- damage a shield absorbed, and the part of it that is a guess
        if absorb then
          entry[source]["_absorb"] = (entry[source]["_absorb"] or 0) + tonumber(value)
          if absorb == "guess" then entry[source]["_guess"] = (entry[source]["_guess"] or 0) + tonumber(value) end
        end

        -- write effective healing per spell
        entry[source]["_effective"] = entry[source]["_effective"] or {}
        entry[source]["_effective"][action] = (entry[source]["_effective"][action] or 0) + tonumber(effective)
      end

      -- the first data of a session starts the fight timer too
      if segment == 1 and not start_next_segment then
        if not fight.active then FightStart(GetTime()) end
        fight.last = GetTime()
        if datatype == "damage" and data["classes"][source] ~= "__other__" then
          parser:Engage()
        end
      end

      CountTime(entry[source])
    end
  end

  RefreshWindows()
  return true
end

parser.callbacks = {
  ["refresh"] = {}
}

-- data sources: each parser file registers one. Only one is active at a time,
-- picked by the "source" setting (1: best available, then a forced one).
--   available() returns true when the client can feed it
--   enable() registers its events and sets parser's OnEvent handler
local source_order = { "classicapi", "nampower", "combatlog" }
local source_ids = { classicapi = 2, nampower = 3, combatlog = 4 }

parser.sources = {}
parser.source_labels = {
  classicapi = "ClassicAPI",
  nampower = "Nampower",
  combatlog = "Chat Combat Log",
}

parser.RegisterSource = function(self, name, source)
  self.sources[name] = source
end

parser.SelectSource = function(self)
  local wanted = config.source or 1
  local pick

  for _, name in pairs(source_order) do
    local src = self.sources[name]
    if src and (wanted == 1 or source_ids[name] == wanted) and src.available() then
      pick = name
      break
    end
  end

  -- a forced source that is missing falls back to the best available one,
  -- and says why it couldn't be used
  self.unavailable = nil
  if not pick and wanted ~= 1 then
    for name, id in pairs(source_ids) do
      if id == wanted then
        local src = self.sources[name]
        self.unavailable = name
        self.unavailable_reason = src and src.why and src.why() or "not loaded"
      end
    end
  end

  if not pick then
    for _, name in pairs(source_order) do
      local src = self.sources[name]
      if src and src.available() then pick = name break end
    end
  end

  if pick == self.active_source then return pick end

  self:UnregisterAllEvents()
  self:SetScript("OnEvent", nil)
  if self.active_source and self.sources[self.active_source].disable then
    self.sources[self.active_source].disable()
  end

  self.active_source = pick
  if pick then self.sources[pick].enable() end
  return pick
end
