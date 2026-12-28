if ShaguDPS_Classic then setfenv(1, ShaguDPS_Classic) end   -- 1.14.2, see Classic.lua
-- Threat of pets, for servers that leave them off the threat list.
--
-- An estimate per mob: one threat for each point of damage, plus what Growl, Torment and
-- the like add. The idea and the list of abilities come from KLHThreatMeter (PetMod by
-- Ghost). Threat.lua adds the pets to the list of the server.

local parser = ShaguDPS.parser
local config = ShaguDPS.config
local data = ShaguDPS.data

local structured = CombatLogGetCurrentEventInfo and true or nil

local pets = CreateFrame("Frame")
ShaguDPS.pets = pets

-- threat[target][pet] = { label, value }. Both are GUIDs, or names without a structured log.
local threat = {}

local function hasbit(value, bit)
  return math.mod(math.floor(value / bit), 2) == 1
end

-- What an ability adds, by rank: spell ids for clients that report them, and the pet
-- levels at which each rank is learned for those that only know the name.
local ranks = {
  { "Growl", { 1, 10, 20, 30, 40, 50, 60 }, { 50, 65, 110, 170, 240, 320, 415 },
    { 2649, 14916, 14917, 14918, 14919, 14920, 14921 } },
  { "Torment", { 10, 20, 30, 40, 50, 60 }, { 45, 75, 125, 215, 300, 395 },
    { 3716, 7809, 7810, 7811, 11774, 11775 } },
  { "Suffering", { 24, 36, 48, 60 }, { 150, 300, 450, 600 }, { 17735, 17750, 17751, 17752 } },
  { "Intimidation", { 1 }, { 580 }, { 24394 } },
}
local by_id, by_name = {}, {}
for _, spell in ipairs(ranks) do
  by_name[spell[1]] = spell
  for rank, id in ipairs(spell[4]) do
    by_id[id] = spell[3][rank]
    local name = GetSpellInfo and GetSpellInfo(id)
    if type(name) == "string" then by_name[name] = spell end
  end
end

local EFFECT_THREAT = 63
local amounts = {}
local function AbilityThreat(id, name)
  if type(id) == "number" and id > 0 then
    if amounts[id] ~= nil then return amounts[id] end
    local amount = by_id[id] or false
    -- ClassicAPI has it from the game's own data, also for custom spells
    local effects = C_Spell and C_Spell.GetSpellEffectInfo and C_Spell.GetSpellEffectInfo(id)
    if type(effects) == "table" then
      local sum = 0
      for _, effect in ipairs(effects) do
        if effect.effect == EFFECT_THREAT then
          sum = sum + (effect.basePoints or 0) + (effect.baseDice or 0)
        end
      end
      if sum ~= 0 then amount = sum end
    end
    amounts[id] = amount
    return amount
  end
  local spell = name and by_name[name]
  if not spell then return nil end
  local level, amount = UnitLevel("pet") or 60, spell[3][1]
  if level <= 0 then level = 60 end
  for rank, needed in ipairs(spell[2]) do
    if level >= needed then amount = spell[3][rank] end
  end
  return amount
end

-- "Wolf (Hunter)", or nil for anything that is no pet of the group. Totems have their
-- own threat too, but would only fill the list.
local function FindLabel(source)
  if string.find(source, "Totem", 1, true) then return nil end
  if not data.classes[source] then parser:ScanName(source) end
  local owner = data.classes[source]
  if not owner or owner == "__other__" then return nil end
  if not data.classes[owner] and parser:ScanName(owner) ~= "PLAYER" then return nil end
  if string.find(source, " (" .. owner .. ")", 1, true) then return source end
  return source .. " (" .. owner .. ")"
end

-- This runs for every hit of the raid, so the answer is kept for a while.
local labels, labels_until = {}, 0
local function PetLabel(source)
  if not source then return nil end
  local now = GetTime()
  if now > labels_until then labels, labels_until = {}, now + 10 end
  local label = labels[source]
  if label == nil then
    label = FindLabel(source) or false
    labels[source] = label
  end
  return label or nil
end

local function Add(target, pet, label, amount)
  if not target or not amount or amount == 0 then return end
  local list = threat[target]
  if not list then list = {}; threat[target] = list end
  local entry = list[pet]
  if not entry then entry = { value = 0 }; list[pet] = entry end
  entry.label = label
  entry.value = math.max(0, entry.value + amount)
  pets:Show()
end

-- the last ability of each pet, to take it back when it misses
local casts = {}
local function Cast(target, pet, label, id, name)
  local amount = AbilityThreat(id, name)
  if not amount then return end
  local last = casts[pet]
  local now = GetTime()
  if last and last.name == name and (not last.target or last.target == target) and now - last.time < 1 then return end
  if not last then last = {}; casts[pet] = last end
  last.name, last.target, last.time, last.amount = name, target, now, amount
  if target then
    Add(target, pet, label, amount)
  else
    -- Suffering has no target: it hits everything the pet is fighting
    for _, list in pairs(threat) do
      if list[pet] then list[pet].value = math.max(0, list[pet].value + amount) end
    end
  end
end

local function Missed(target, pet, name)
  local last = casts[pet]
  if last and last.name == name and last.target == target and last.amount ~= 0 and GetTime() - last.time < 1 then
    Add(target, pet, threat[target] and threat[target][pet] and threat[target][pet].label, -last.amount)
    last.amount = 0
  end
end

-- the pets that fight a mob: { [pet] = { label, value } }
pets.On = function()
  local key = structured and UnitGUID and UnitGUID("target") or UnitName("target")
  return key and threat[key]
end

local spell_damage = { SPELL_DAMAGE = true, SPELL_PERIODIC_DAMAGE = true, RANGE_DAMAGE = true, DAMAGE_SHIELD = true }

local function CombatLog()
  if arg2 == "UNIT_DIED" then
    if not arg8 then return end
    threat[arg8], casts[arg8] = nil, nil
    for _, list in pairs(threat) do list[arg8] = nil end
    return
  end
  -- 4096 is a pet and 8192 a guardian, like a whelp from a staff; players are below
  if not arg6 or arg6 < 4096 or not arg4 or not arg5 then return end
  if not (hasbit(arg6, 4096) or hasbit(arg6, 8192)) then return end

  local target = arg8
  local flags = arg10 or 0
  if flags < 0 or hasbit(flags, 1) or hasbit(flags, 2) or hasbit(flags, 4) then target = nil end

  if arg2 == "SWING_DAMAGE" then
    if target then Add(target, arg4, PetLabel(parser.SourceLabel(arg4, arg5, arg6)), arg12) end
  elseif spell_damage[arg2] then
    if target then Add(target, arg4, PetLabel(parser.SourceLabel(arg4, arg5, arg6)), arg15) end
  elseif arg2 == "SPELL_CAST_SUCCESS" or (arg2 == "SPELL_AURA_APPLIED" and target) then
    if AbilityThreat(arg12, arg13) then
      Cast(target, arg4, PetLabel(parser.SourceLabel(arg4, arg5, arg6)), arg12, arg13)
    end
  elseif arg2 == "SPELL_MISSED" then
    Missed(target, arg4, arg13)
  end
end

-- Without a structured log: the damage as the parser counts it, and Growl from the chat.
local function Hit(source, target, amount)
  if source == UnitName("player") or type(target) ~= "string" then return end
  local label = PetLabel(source)
  if label then Add(target, label, label, tonumber(amount)) end
end

local function Pattern(text)
  text = string.gsub(text, "([%.%-%+%*%?%[%]%^%(%)])", "%%%1")
  text = string.gsub(string.gsub(text, "%%%d?%$?s", "(.+)"), "%%%d?%$?d", "(%%d+)")
  return "^" .. text .. "$"
end

local cast_patterns, death_pattern = {}, nil
if not structured then
  for _, text in pairs({ SPELLCASTGOOTHERTARGETTED or false, SPELLPERFORMGOOTHERTARGETTED or false, SIMPLECASTOTHEROTHER or false }) do
    if text then table.insert(cast_patterns, Pattern(text)) end
  end
  death_pattern = UNITDIESOTHER and Pattern(UNITDIESOTHER)
end

local function Chat()
  if event == "CHAT_MSG_SPELL_PET_DAMAGE" then
    for _, pattern in ipairs(cast_patterns) do
      local _, _, source, spell, target = string.find(arg1, pattern)
      if source and by_name[spell] then
        local label = PetLabel(source)
        if label then Cast(target, label, label, nil, spell) end
        return
      end
    end
  elseif death_pattern then
    local _, _, name = string.find(arg1, death_pattern)
    if name then threat[name] = nil end
  end
end

pets:SetScript("OnEvent", function()
  if event == "COMBAT_LOG_EVENT_UNFILTERED" then
    CombatLog()
  elseif arg1 then
    Chat()
  end
end)

-- everything is forgotten once the group is out of combat
pets:Hide()
pets:SetScript("OnUpdate", function()
  local now = GetTime()
  if (this.tick or 0) > now then return end
  this.tick = now + 1
  if parser.InCombat() then
    this.quiet = nil
  else
    this.quiet = this.quiet or now
    if now - this.quiet >= 3 then
      threat, casts, this.quiet = {}, {}, nil
      this:Hide()
    end
  end
end)

pets.Update = function()
  local on = config.view_threat == 1 and config.threat_pets == 1
  local change = on and pets.RegisterEvent or pets.UnregisterEvent
  if structured then
    change(pets, "COMBAT_LOG_EVENT_UNFILTERED")
  else
    change(pets, "CHAT_MSG_SPELL_PET_DAMAGE")
    change(pets, "CHAT_MSG_COMBAT_HOSTILE_DEATH")
    parser.OnHit = on and Hit or nil
  end
  if not on then threat, casts = {}, {} end
end
