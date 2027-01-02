-- 1.14.2 layer. Loaded only by ShaguDPS_Vanilla.toc, never on 1.12.1.
--
-- The shared files are written for 1.12.1 with ClassicAPI: scripts read the
-- globals this, event and arg1, and units can be named by their GUID. This file
-- gives those files a private environment that provides the same on 1.14.2.
-- Nothing here changes the game's own globals.

local addonName = ...
local _G = _G
local env = {}
_G[addonName .. "_Classic"] = env

setmetatable(env, {
  __index = _G,
  __newindex = function(_, key, value) _G[key] = value end,
})
local function Define(key, value) rawset(env, key, value) end
local function Fallback(key, value) if _G[key] == nil then Define(key, value) end end

Define("CLASSIC_CLIENT", true)

-------------------------------------------------------------------------------
-- Lua 5.0 names
-------------------------------------------------------------------------------

Define("table", setmetatable({ getn = function(t) return #t end }, { __index = table }))
Define("math", setmetatable({ mod = math.fmod }, { __index = math }))
Define("string", setmetatable({ gfind = string.gmatch }, { __index = string }))
Fallback("mod", math.fmod)
Fallback("setglobal", function(name, value) _G[name] = value end)
Fallback("getglobal", function(name) return _G[name] end)

-------------------------------------------------------------------------------
-- units by GUID
-------------------------------------------------------------------------------

local GetTime, UnitGUID = GetTime, UnitGUID

-- pets come before targets, so a pet is found under its owner
local tokens = { "player", "pet" }
for i = 1, 4 do table.insert(tokens, "party" .. i) table.insert(tokens, "partypet" .. i) end
for i = 1, 40 do table.insert(tokens, "raid" .. i) table.insert(tokens, "raidpet" .. i) end
for _, unit in ipairs({ "target", "targettarget", "focus", "mouseover" }) do table.insert(tokens, unit) end
for i = 1, 4 do table.insert(tokens, "party" .. i .. "target") end
for i = 1, 40 do table.insert(tokens, "raid" .. i .. "target") end
for i = 1, 40 do table.insert(tokens, "nameplate" .. i) end

local byGUID, scanned = {}, -1

-- unit token of a GUID, or nil when nobody has that unit in reach
local function Token(guid)
  local unit = byGUID[guid]
  if unit and UnitGUID(unit) == guid then return unit end
  if GetTime() - scanned < 0.5 then return nil end
  scanned = GetTime()
  wipe(byGUID)
  for _, token in ipairs(tokens) do
    local found = UnitGUID(token)
    if found and not byGUID[found] then byGUID[found] = token end
  end
  return byGUID[guid]
end

-- unit tokens hold no dash; GUIDs look like Player-4395-00D1A2B3
local function IsGUID(unit)
  return type(unit) == "string" and (string.find(unit, "-", 1, true) or string.sub(unit, 1, 2) == "0x")
end

local function Resolve(unit)
  if IsGUID(unit) then return Token(unit) end
  return unit
end

for _, name in ipairs({ "UnitExists", "UnitIsVisible", "UnitIsDead", "UnitIsDeadOrGhost", "UnitIsCharmed",
    "UnitHealth", "UnitHealthMax", "UnitAffectingCombat", "UnitClass", "UnitClassification", "UnitLevel" }) do
  local original = _G[name]
  Define(name, function(unit)
    unit = Resolve(unit)
    if unit then return original(unit) end
  end)
end

Define("UnitIsFriend", function(a, b)
  a, b = Resolve(a), Resolve(b)
  return a and b and _G.UnitIsFriend(a, b)
end)

Define("UnitIsPlayer", function(unit)
  if IsGUID(unit) and string.sub(unit, 1, 7) == "Player-" then return true end
  unit = Resolve(unit)
  return unit and _G.UnitIsPlayer(unit)
end)

Define("UnitName", function(unit)
  local token = Resolve(unit)
  if token then return (_G.UnitName(token)) end
  if unit and GetPlayerInfoByGUID and string.sub(unit, 1, 7) == "Player-" then
    local _, _, _, _, _, name = GetPlayerInfoByGUID(unit)
    return name
  end
end)

-- "Creature-0-4395-409-1234-11502-00D1A2B3": the id is the number before the last
Fallback("UnitCreatureID", function(unit)
  local guid = IsGUID(unit) and unit or UnitGUID(unit)
  local _, _, id = string.find(guid or "", "^%a+%-.*%-(%d+)%-%x+$")
  return id and string.sub(guid, 1, 7) ~= "Player-" and tonumber(id) or nil
end)

-------------------------------------------------------------------------------
-- pet, guardian and totem owners
-------------------------------------------------------------------------------

local summoned, summons = {}, 0

Define("UnitOwnerGUID", function(guid)
  local unit = Token(guid)
  if unit == "pet" then return UnitGUID("player") end
  if unit then
    local _, _, kind, number = string.find(unit, "^(%a+)pet(%d+)$")
    if kind then return UnitGUID(kind .. number) end
  end
  -- a totem can summon too: follow it to the player
  local owner = summoned[guid]
  for _ = 1, 3 do
    if owner and summoned[owner] then owner = summoned[owner] end
  end
  return owner
end)

local summonFrame = CreateFrame("Frame")
summonFrame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
summonFrame:SetScript("OnEvent", function()
  local _, subevent, _, source, _, _, _, target = CombatLogGetCurrentEventInfo()
  if subevent ~= "SPELL_SUMMON" and subevent ~= "SPELL_CREATE" then return end
  if not source or not target or source == target then return end
  if summons > 1000 then wipe(summoned) summons = 0 end
  if not summoned[target] then summons = summons + 1 end
  summoned[target] = source
end)

-------------------------------------------------------------------------------
-- scripts with this, event and arg1
-------------------------------------------------------------------------------

-- run a script with the old names set, then put back what was there before
local function Call(fn, this, event, a1, a2, a3, a4, a5)
  local o0, oe = rawget(env, "this"), rawget(env, "event")
  local o1, o2, o3, o4, o5 = rawget(env, "arg1"), rawget(env, "arg2"), rawget(env, "arg3"), rawget(env, "arg4"), rawget(env, "arg5")
  rawset(env, "this", this) rawset(env, "event", event)
  rawset(env, "arg1", a1) rawset(env, "arg2", a2) rawset(env, "arg3", a3) rawset(env, "arg4", a4) rawset(env, "arg5", a5)
  fn()
  rawset(env, "this", o0) rawset(env, "event", oe)
  rawset(env, "arg1", o1) rawset(env, "arg2", o2) rawset(env, "arg3", o3) rawset(env, "arg4", o4) rawset(env, "arg5", o5)
end

-- The combat log can send hundreds of events a second, so this path creates no
-- tables. The fields have the same order as ClassicAPI's arg1 to arg21.
local function CallCombatLog(fn, frame, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10,
    a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21)
  -- some builds send spell number 0 with a correct name; 0 means "no spell" to us
  if a12 == 0 and type(a13) == "string" and a13 ~= "" then a12 = 1 end
  rawset(env, "this", frame) rawset(env, "event", "COMBAT_LOG_EVENT_UNFILTERED")
  rawset(env, "arg1", a1) rawset(env, "arg2", a2) rawset(env, "arg3", a3) rawset(env, "arg4", a4)
  rawset(env, "arg5", a5) rawset(env, "arg6", a6) rawset(env, "arg7", a7) rawset(env, "arg8", a8)
  rawset(env, "arg9", a9) rawset(env, "arg10", a10) rawset(env, "arg11", a11) rawset(env, "arg12", a12)
  rawset(env, "arg13", a13) rawset(env, "arg14", a14) rawset(env, "arg15", a15) rawset(env, "arg16", a16)
  rawset(env, "arg17", a17) rawset(env, "arg18", a18) rawset(env, "arg19", a19) rawset(env, "arg20", a20)
  rawset(env, "arg21", a21)
  fn()
end

-- VARIABLES_LOADED comes at an unreliable moment on newer clients
local EVENTS = { VARIABLES_LOADED = "PLAYER_LOGIN" }

local function RegisterEvent(self, name)
  local real = EVENTS[name] or name
  -- an event this client does not have raises an error: skip it
  if pcall(getmetatable(self).__index.RegisterEvent, self, real) and real ~= name then
    self.classicEvents = self.classicEvents or {}
    self.classicEvents[real] = name
  end
end

local function SetScript(self, script, fn)
  local set = getmetatable(self).__index.SetScript
  if not fn then return set(self, script, nil) end
  if script == "OnEvent" then
    set(self, script, function(frame, event, a1, a2, a3, a4, ...)
      if event == "COMBAT_LOG_EVENT_UNFILTERED" then
        return CallCombatLog(fn, frame, CombatLogGetCurrentEventInfo())
      end
      -- senders can arrive as Name-Realm
      if event == "CHAT_MSG_ADDON" and a4 then a4 = string.gsub(a4, "%-.*$", "") end
      local old = frame.classicEvents and frame.classicEvents[event]
      Call(fn, frame, old or event, a1, a2, a3, a4, ...)
    end)
  else
    set(self, script, function(frame, ...) Call(fn, frame, nil, ...) end)
  end
end

-------------------------------------------------------------------------------
-- frames, textures and texts
-------------------------------------------------------------------------------

Fallback("GameFontWhite", GameFontHighlight)

local function SetTexture(self, a, b, c, d)
  if type(a) == "number" and b then return self:SetColorTexture(a, b, c, d or 1) end
  return getmetatable(self).__index.SetTexture(self, a)
end

local function SetGradientAlpha(self, direction, r1, g1, b1, a1, r2, g2, b2, a2)
  local original = getmetatable(self).__index.SetGradientAlpha
  if original then return original(self, direction, r1, g1, b1, a1, r2, g2, b2, a2) end
  self:SetGradient(direction, CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2))
end

local function CreateTexture(self, name, layer)
  -- "NORMAL" is no layer here; 1.12.1 treats it as the default one
  if layer == "NORMAL" then layer = "ARTWORK" end
  local texture = getmetatable(self).__index.CreateTexture(self, name, layer)
  texture.SetTexture, texture.SetGradientAlpha = SetTexture, SetGradientAlpha
  return texture
end

local function CreateFontString(self, name, layer, font)
  if font == "GameFontWhite" and not _G.GameFontWhite then font = "GameFontHighlight" end
  return getmetatable(self).__index.CreateFontString(self, name, layer, font)
end

local function StartSizing(self, point)
  return getmetatable(self).__index.StartSizing(self, point or "BOTTOMRIGHT")
end

local BACKDROP = { Frame = true, Button = true, CheckButton = true, Slider = true, EditBox = true }

Define("CreateFrame", function(kind, name, parent, template)
  if not template and BACKDROP[kind] and _G.BackdropTemplateMixin then
    template = "BackdropTemplate"
  elseif template == "OptionsCheckButtonTemplate" then
    template = "UICheckButtonTemplate"   -- exists in every version of this client
  end
  local frame = _G.CreateFrame(kind, name, parent, template)
  frame.SetScript, frame.RegisterEvent = SetScript, RegisterEvent
  frame.CreateTexture, frame.CreateFontString = CreateTexture, CreateFontString
  frame.StartSizing = StartSizing
  if kind == "Slider" and frame.SetObeyStepOnDrag then frame:SetObeyStepOnDrag(true) end
  return frame
end)

-------------------------------------------------------------------------------
-- group, chat and sound
-------------------------------------------------------------------------------

Fallback("GetNumRaidMembers", function() return IsInRaid() and GetNumGroupMembers() or 0 end)
Fallback("GetNumPartyMembers", function() return GetNumSubgroupMembers() end)

local SOUNDS = { RaidWarning = 8959 }
Define("PlaySound", function(sound) return _G.PlaySound(SOUNDS[sound] or sound) end)

if C_ChatInfo and C_ChatInfo.SendAddonMessage then
  Define("SendAddonMessage", function(prefix, text, channel)
    return C_ChatInfo.SendAddonMessage(prefix, text, channel)
  end)
end

-- This client only delivers messages with a registered name. The server answers
-- threat questions as "TWT " with a space at the end. Other servers may not.
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
  C_ChatInfo.RegisterAddonMessagePrefix("TWT ")
  C_ChatInfo.RegisterAddonMessagePrefix("TWT")
end

-- the chat box, with the fields it has on 1.12.1
Define("ChatFrameEditBox", setmetatable({}, { __index = function(_, key)
  local box = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow() or ChatFrame1EditBox
  if not box then return key == "chatType" and "SAY" or nil end
  if key == "language" then return box.languageID end
  return box:GetAttribute(key)
end }))

Define("SendChatMessage", function(text, chatType, language, target)
  if string.sub(chatType, 1, 3) == "BN_" then
    DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00Shagu|cffffffffDPS:|cffffddcc Battle.net whispers can't be used for reports. Pick another chat first.")
    return
  end
  return _G.SendChatMessage(text, chatType, language, target)
end)
