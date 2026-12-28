if ShaguDPS_Classic then setfenv(1, ShaguDPS_Classic) end   -- 1.14.2, see Classic.lua
-- Deaths, absorbs and crowd control. They read the structured combat log next to whichever parser
-- counts the damage, and only listen while they are turned on.

local parser = ShaguDPS.parser
local config = ShaguDPS.config
local data = ShaguDPS.data

local autohit = "Auto Hit"
local structured = CombatLogGetCurrentEventInfo and true or nil

local events = CreateFrame("Frame")
ShaguDPS.events = events

local function hasbit(value, bit)
  return math.mod(math.floor(value / bit), 2) == 1
end

-- a player of the group: affiliation mine, party or raid, and type player
local function IsGroupPlayer(flags)
  return flags and flags >= 0 and hasbit(flags, 1024) and (hasbit(flags, 1) or hasbit(flags, 2) or hasbit(flags, 4))
end

-------------------------------------------------------------------------------
-- deaths
-------------------------------------------------------------------------------

-- the last hits and heals of each player, in a ring of reused tables
local HITS, SECONDS = 8, 20
local recent = {}

local function NoteHit(name, source, action, amount)
  if type(name) ~= "string" or type(amount) ~= "number" or amount == 0 then return end
  local ring = recent[name]
  if not ring then ring = { at = 0 }; recent[name] = ring end
  ring.at = ring.at + 1
  if ring.at > HITS then ring.at = 1 end
  local hit = ring[ring.at]
  if not hit then hit = {}; ring[ring.at] = hit end
  hit.time, hit.source, hit.action, hit.amount = GetTime(), source, action or UNKNOWN or "Unknown", amount
end

-- The hits of a death as one short text, newest first: "seconds~amount~label;...".
-- A table for each hit would make the saved fights a lot bigger.
local function ReadHits(name, now)
  local ring, lines, cause = recent[name], {}, nil
  for i = 0, HITS - 1 do
    local at = ring and math.mod(ring.at - i - 1 + HITS * 2, HITS) + 1
    local hit = at and ring[at]
    if hit and hit.time and now - hit.time <= SECONDS then
      local label = hit.source and hit.source .. ": " .. hit.action or hit.action
      label = string.gsub(label, "[~;]", " ")
      table.insert(lines, string.format("%.1f~%d~%s", now - hit.time, hit.amount, label))
      if not cause and hit.amount > 0 then
        cause = hit.action == autohit and hit.source or hit.action
      end
    end
  end
  recent[name] = nil
  return table.concat(lines, ";"), cause
end

-- Feign Death can look like a real death to the others.
local feign = GetSpellInfo and GetSpellInfo(5384) or "Feign Death"
local function IsFeigning(name)
  if data.classes[name] ~= "HUNTER" then return nil end
  local unit = parser.UnitByName(name)
  if not unit then return nil end
  if UnitIsFeignDeath and UnitIsFeignDeath(unit) then return true end
  for i = 1, 32 do
    local buff = UnitBuff(unit, i)
    if not buff then break end
    if buff == feign or (type(buff) == "string" and string.find(buff, "FeignDeath", 1, true)) then return true end
  end
  if UnitIsVisible(unit) and not UnitIsDeadOrGhost(unit) then return true end
end

local died, waiting = {}, {}
local function Died(name)
  local now = GetTime()
  if parser:ScanName(name) ~= "PLAYER" then return end
  -- a priest's Spirit of Redemption ends with a second death
  if died[name] and now - died[name] < 20 then return end
  if IsFeigning(name) then return end
  died[name] = now
  local hits, cause = ReadHits(name, now)
  local id = parser:AddDeath(name, hits, cause)
  -- the client may only know about the feign a moment later
  if data.classes[name] == "HUNTER" then
    table.insert(waiting, { name = name, id = id, time = now + .5 })
    events:SetScript("OnUpdate", events.CheckFeign)
  end
end

events.CheckFeign = function()
  local now = GetTime()
  for i = table.getn(waiting), 1, -1 do
    local death = waiting[i]
    if death.time <= now then
      table.remove(waiting, i)
      if IsFeigning(death.name) then
        parser:RemoveDeath(death.name, death.id)
        died[death.name] = nil
      end
    end
  end
  if table.getn(waiting) == 0 then events:SetScript("OnUpdate", nil) end
end

-------------------------------------------------------------------------------
-- absorbs
-------------------------------------------------------------------------------

-- The auras that absorb damage. ClassicAPI reads them from the game's own data, which
-- includes custom spells. Without it there is a list: spell id, English name, the
-- schools it absorbs (127: all) and whether it uses mana.
local ALL_SCHOOLS = 127
local known = {
  { 17, "Power Word: Shield", ALL_SCHOOLS },
  { 11426, "Ice Barrier", ALL_SCHOOLS },
  { 7812, "Sacrifice", ALL_SCHOOLS },
  { 1463, "Mana Shield", 1, true },
  { 543, "Fire Ward", 4 }, { 6143, "Frost Ward", 16 }, { 6229, "Shadow Ward", 32 },
  { 17543, "Fire Protection", 4 }, { 17544, "Frost Protection", 16 },
  { 17545, "Holy Protection", 2 }, { 17546, "Nature Protection", 8 },
  { 17548, "Shadow Protection", 32 }, { 17549, "Arcane Protection", 64 },
}
local by_name = {}
for _, shield in ipairs(known) do
  -- a priest buff has the same name as the shadow potion, but only gives resistance
  if shield[1] ~= 17548 then
    by_name[shield[2]] = shield
    local name = GetSpellInfo and GetSpellInfo(shield[1])
    if type(name) == "string" then by_name[name] = shield end
  end
end
local by_id = { [17548] = known[12] }

local AURA_ABSORB, AURA_MANA_SHIELD = 69, 97
local kinds = {}
local function ShieldKind(id, name)
  local key = type(id) == "number" and id > 0 and id or name
  if not key then return nil end
  if kinds[key] ~= nil then return kinds[key] end
  local kind = false
  local effects = type(key) == "number" and C_Spell and C_Spell.GetSpellEffectInfo and C_Spell.GetSpellEffectInfo(key)
  if type(effects) == "table" then
    for _, effect in ipairs(effects) do
      if effect.auraName == AURA_ABSORB or effect.auraName == AURA_MANA_SHIELD then
        kind = { schools = effect.miscValue and effect.miscValue > 0 and effect.miscValue or ALL_SCHOOLS,
          mana = effect.auraName == AURA_MANA_SHIELD }
      end
    end
  else
    local entry = by_id[key] or by_name[name or ""]
    if entry then kind = { schools = entry[3], mana = entry[4] } end
  end
  kinds[key] = kind
  return kind
end

-- the shields on each player: { spell, caster, kind, removed }, oldest first
local shields = {}
local priest_shield = GetSpellInfo and GetSpellInfo(17) or "Power Word: Shield"

local function ShieldUp(target, target_name, target_flags, id, spell, source, source_name, source_flags)
  local kind = ShieldKind(id, spell)
  if not kind or type(spell) ~= "string" then return end
  local caster = source and parser.SourceLabel(source, source_name, source_flags)
  -- nearly all shields are cast on oneself; only the priest's needs a known caster
  if not source and spell ~= priest_shield then
    caster = parser.SourceLabel(target, target_name, target_flags)
  end
  local list = shields[target]
  if not list then list = {}; shields[target] = list end
  for i = table.getn(list), 1, -1 do
    if list[i].spell == spell or list[i].removed then
      -- a refresh without a source keeps the caster
      if list[i].spell == spell and not source and not list[i].removed then caster = list[i].caster end
      table.remove(list, i)
    end
  end
  table.insert(list, { spell = spell, caster = caster, kind = kind })
end

-- A shield that breaks is gone before the hit that broke it is reported.
local LATE = .5
local function ShieldDown(target, spell)
  for _, shield in pairs(shields[target] or {}) do
    if shield.spell == spell and not shield.removed then shield.removed = GetTime() end
  end
end

local function Matches(kind, school)
  if kind.schools >= ALL_SCHOOLS or type(school) ~= "number" or school <= 0 then return true end
  for bit = 0, 6 do
    if hasbit(school, 2 ^ bit) and hasbit(kind.schools, 2 ^ bit) then return true end
  end
end

-- With more than one shield up, a ward for that school goes first and Mana Shield
-- last. Between the others the oldest one is a guess, and is marked as one.
local function Absorbed(target, name, amount, school)
  amount = tonumber(amount)
  if not amount or amount <= 0 then return end
  local list = shields[target]
  if not list then return end

  local pick, rank, guess
  local now = GetTime()
  for i = table.getn(list), 1, -1 do
    local shield = list[i]
    if shield.removed and now - shield.removed > LATE then
      table.remove(list, i)
    elseif Matches(shield.kind, school) then
      local order = shield.kind.mana and 3 or shield.kind.schools < ALL_SCHOOLS and 1 or 2
      if pick and pick.caster ~= shield.caster then guess = true end
      if not pick or order <= rank then pick, rank = shield, order end
    end
  end
  if table.getn(list) == 0 then shields[target] = nil end
  if not pick or not pick.caster then return end
  parser:AddData(pick.caster, pick.spell, name, amount, "Physical", "heal", amount, nil, guess and "guess" or "sure")
end

-------------------------------------------------------------------------------
-- crowd control
-------------------------------------------------------------------------------

-- ClassicAPI knows the mechanic of every spell, also of custom ones: true counts, and
-- "break" can also be ended by a hit. Fears and roots only end that way by chance, so
-- nobody gets the blame for those.
local mechanics = {
  [1] = true, [5] = true, [7] = true, [12] = true, [18] = true, [23] = true, [24] = true,
  [2] = "break", [10] = "break", [13] = "break", [14] = "break", [17] = "break", [20] = "break", [22] = "break",
}

-- the list for clients without that data, by spell id and English name
local cc_names = {}
for kind, list in pairs({
  ["break"] = {
    [118] = "Polymorph", [28271] = "Polymorph: Turtle", [28272] = "Polymorph: Pig", [6770] = "Sap",
    [1776] = "Gouge", [2094] = "Blind", [20066] = "Repentance", [9484] = "Shackle Undead",
    [2637] = "Hibernate", [19503] = "Scatter Shot", [19386] = "Wyvern Sting",
    [3355] = "Freezing Trap Effect", [6358] = "Seduction",
  },
  [1] = {
    [1833] = "Cheap Shot", [408] = "Kidney Shot", [853] = "Hammer of Justice", [2878] = "Turn Undead",
    [5782] = "Fear", [5484] = "Howl of Terror", [6789] = "Death Coil", [710] = "Banish",
    [18093] = "Pyroclasm", [8122] = "Psychic Scream", [605] = "Mind Control", [15269] = "Blackout",
    [5211] = "Bash", [9005] = "Pounce", [339] = "Entangling Roots", [122] = "Frost Nova",
    [12494] = "Frostbite", [12355] = "Impact", [24394] = "Intimidation", [19185] = "Entrapment",
    [1513] = "Scare Beast", [20549] = "War Stomp", [12809] = "Concussion Blow", [7922] = "Charge Stun",
    [20253] = "Intercept Stun", [5246] = "Intimidating Shout", [835] = "Tidal Charm", [13327] = "Reckless Charge",
  },
}) do
  for id, name in pairs(list) do
    cc_names[name] = kind
    local localized = GetSpellInfo and GetSpellInfo(id)
    if type(localized) == "string" then cc_names[localized] = kind end
  end
end

local cc_kinds = {}
local function CCKind(id, name)
  local key = type(id) == "number" and id > 0 and id or name
  if not key then return nil end
  if cc_kinds[key] ~= nil then return cc_kinds[key] end
  local kind
  local spell = C_Spell
  if type(key) == "number" and spell and spell.GetSpellMechanicByID then
    kind = mechanics[spell.GetSpellMechanicByID(key) or 0]
    -- some spells, like Frost Nova, only name it on one of their effects
    local effects = not kind and spell.GetSpellEffectMechanics and spell.GetSpellEffectMechanics(key)
    for _, mechanic in ipairs(type(effects) == "table" and effects or {}) do
      kind = kind or mechanics[mechanic]
    end
  else
    kind = cc_names[name or ""]
  end
  cc_kinds[key] = kind or false
  return kind
end

-- crowd control that runs: cc[target][spell] = { name, time, kind }
local cc, last_hit, broken = {}, {}, {}
local TOGETHER = .3   -- a hit and the end of an aura this close belong together

local function PlayerOf(guid, name, flags)
  local label = guid and parser.SourceLabel(guid, name, flags)
  if not label then return nil end
  if not data.classes[label] then parser:ScanName(label) end
  local owner = data.classes[label]
  return owner and data.classes[owner] and owner or label
end

local function CCUp(target, target_name, id, spell, source, source_name, source_flags)
  local kind = type(spell) == "string" and CCKind(id, spell)
  if not kind then return end
  local name = PlayerOf(source, source_name, source_flags)
  if not name then return end
  local list = cc[target]
  if not list then list = {}; cc[target] = list end
  local now = GetTime()
  if list[spell] then parser:AddCCTime(list[spell].name, now - list[spell].time) end
  list[spell] = { name = name, time = now, kind = kind }
  parser:AddCC(name, target_name or UNKNOWN, spell)
end

-- The log doesn't say who broke it on every client, so wait a moment for the hit. A
-- target that died broke nothing.
events.CheckBreaks = function()
  local now = GetTime()
  for i = table.getn(broken), 1, -1 do
    local one = broken[i]
    local hit = last_hit[one.target]
    if one.dead then
      table.remove(broken, i)
    elseif hit and math.abs(hit.time - one.time) <= TOGETHER then
      -- a deadly hit can come before the death
      if now - one.time > TOGETHER then
        parser:AddCCBreak(hit.name, one.target_name, one.spell, hit.spell)
        table.remove(broken, i)
      end
    elseif now - one.time > TOGETHER then
      table.remove(broken, i)
    end
  end
  if table.getn(broken) == 0 then events.breaks:Hide() end
end
events.breaks = CreateFrame("Frame")
events.breaks:Hide()
events.breaks:SetScript("OnUpdate", events.CheckBreaks)

local function CCDown(target, target_name, spell)
  local one = cc[target] and cc[target][spell]
  if not one then return end
  cc[target][spell] = nil
  if not next(cc[target]) then cc[target] = nil end
  parser:AddCCTime(one.name, GetTime() - one.time)
  if one.kind == "break" then
    table.insert(broken, { target = target, target_name = target_name or UNKNOWN, spell = spell, time = GetTime() })
    events.breaks:Show()
  end
end

local function EnemyHit(target, source, source_name, source_flags, spell)
  -- only targets under crowd control matter, or ones that just came out of it
  local wanted = cc[target]
  for _, one in ipairs(broken) do wanted = wanted or one.target == target end
  if not wanted then return end
  local name = PlayerOf(source, source_name, source_flags)
  if not name then return end
  local hit = last_hit[target]
  if not hit then hit = {}; last_hit[target] = hit end
  hit.time, hit.name, hit.spell = GetTime(), name, spell or autohit
end

local function EnemyDied(target)
  for spell, one in pairs(cc[target] or {}) do parser:AddCCTime(one.name, GetTime() - one.time) end
  cc[target], last_hit[target] = nil, nil
  for _, one in ipairs(broken) do if one.target == target then one.dead = true end end
end

-------------------------------------------------------------------------------
-- the combat log
-------------------------------------------------------------------------------

local spell_damage = { SPELL_DAMAGE = true, SPELL_PERIODIC_DAMAGE = true, RANGE_DAMAGE = true,
  DAMAGE_SHIELD = true, DAMAGE_SPLIT = true }
local spell_missed = { SPELL_MISSED = true, SPELL_PERIODIC_MISSED = true, RANGE_MISSED = true,
  DAMAGE_SHIELD_MISSED = true }

local function EnemyLog()
  if arg2 == "SWING_DAMAGE" then
    EnemyHit(arg8, arg4, arg5, arg6, autohit)
  elseif spell_damage[arg2] then
    EnemyHit(arg8, arg4, arg5, arg6, arg13)
  elseif arg2 == "SPELL_AURA_APPLIED" or arg2 == "SPELL_AURA_REFRESH" then
    if arg15 == "DEBUFF" then CCUp(arg8, arg9, arg12, arg13, arg4, arg5, arg6) end
  elseif arg2 == "SPELL_AURA_REMOVED" then
    CCDown(arg8, arg9, arg13)
  elseif arg2 == "UNIT_DIED" then
    EnemyDied(arg8)
  end
end

local function CombatLog()
  local deaths, absorbs = config.view_deaths == 1, config.absorbs == 1
  if not arg8 or not arg10 then return end
  if config.view_cc == 1 and arg10 >= 0
    and not (hasbit(arg10, 1) or hasbit(arg10, 2) or hasbit(arg10, 4)) then EnemyLog() end
  if not IsGroupPlayer(arg10) then return end

  if arg2 == "SWING_DAMAGE" then
    if deaths then NoteHit(arg9, arg5 or UNKNOWN, autohit, arg12) end
    if absorbs then Absorbed(arg8, arg9, arg17, arg14 or 1) end
  elseif spell_damage[arg2] then
    if deaths then NoteHit(arg9, arg5 or UNKNOWN, arg13, arg15) end
    if absorbs then Absorbed(arg8, arg9, arg20, arg14) end
  elseif arg2 == "ENVIRONMENTAL_DAMAGE" then
    if deaths then NoteHit(arg9, nil, arg12, arg13) end
    if absorbs then Absorbed(arg8, arg9, arg18, arg15) end
  elseif arg2 == "SPELL_HEAL" or arg2 == "SPELL_PERIODIC_HEAL" then
    if deaths and type(arg15) == "number" then NoteHit(arg9, arg5 or UNKNOWN, arg13, -arg15) end
  elseif arg2 == "UNIT_DIED" then
    if deaths then Died(arg9) end
    shields[arg8] = nil
  elseif not absorbs then
    return
  elseif arg2 == "SWING_MISSED" then
    if arg12 == "ABSORB" then Absorbed(arg8, arg9, arg14, 1) end
  elseif spell_missed[arg2] then
    if arg15 == "ABSORB" then Absorbed(arg8, arg9, arg17, arg14) end
  elseif arg2 == "SPELL_AURA_APPLIED" or arg2 == "SPELL_AURA_REFRESH" then
    if arg15 == "BUFF" then ShieldUp(arg8, arg9, arg10, arg12, arg13, arg4, arg5, arg6) end
  elseif arg2 == "SPELL_AURA_REMOVED" then
    if shields[arg8] then ShieldDown(arg8, arg13) end
  end
end

-- without a structured log, the chat still says who died
local death_pattern
if not structured and UNITDIESOTHER then
  death_pattern = string.gsub(UNITDIESOTHER, "([%.%-%+%*%?%[%]%^%$%(%)])", "%%%1")
  death_pattern = "^" .. string.gsub(death_pattern, "%%s", "(.+)") .. "$"
end

events:SetScript("OnEvent", function()
  if event == "COMBAT_LOG_EVENT_UNFILTERED" then
    CombatLog()
  elseif event == "CHAT_MSG_COMBAT_FRIENDLY_DEATH" and arg1 then
    if UNITDIESSELF and arg1 == UNITDIESSELF then return Died(UnitName("player")) end
    local _, _, name = string.find(arg1, death_pattern or "^$")
    if name then Died(name) end
  end
end)

events.Update = function()
  if structured then
    if config.view_deaths == 1 or config.absorbs == 1 or config.view_cc == 1 then
      events:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
    else
      events:UnregisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
    end
  elseif config.view_deaths == 1 then
    events:RegisterEvent("CHAT_MSG_COMBAT_FRIENDLY_DEATH")
  else
    events:UnregisterEvent("CHAT_MSG_COMBAT_FRIENDLY_DEATH")
  end
  if config.view_deaths ~= 1 then recent = {} end
  if config.absorbs ~= 1 then shields = {} end
  if config.view_cc ~= 1 then cc, last_hit, broken = {}, {}, {} end
end
