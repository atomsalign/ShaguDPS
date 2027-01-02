if ShaguDPS_Classic then setfenv(1, ShaguDPS_Classic) end   -- 1.14.2, see Classic.lua
-- Follow: the threat list on another player's target. From OEVG's ShaguDPS 4.7.
--
-- The server only reports threat for the player's own target, so a healer who
-- targets the group sees nothing. The followed player's addon passes on the
-- lists it receives. The messages are the ones of the octo-addons TWThreat, so
-- the two addons can follow each other. Prefix "TWT", to the group channel:
--   follower -> TWT_HMT:<player>         ask
--   player   -> TWT_HMT_OK:<follower>    accepted
--   player   -> TWTRelayV2:<mob>#<list>  a list in the format of the server
--   follower -> TWT_HMT_REM:<player>     stop

local config = ShaguDPS.config
local data = ShaguDPS.data
local window = ShaguDPS.window
local threat = ShaguDPS.threat

local PREFIX = "TWT"
local MAX_LENGTH = 240      -- addon messages end at 254 characters
local RELAY_INTERVAL = .4
local ANSWER_TIMEOUT = 4
local STALE_TIMEOUT = 3
local RETRY = 10            -- ask again when a fighting player stays silent

local followers = threat.followers
local samples = {}
data.follow = {}

local follow = CreateFrame("Frame")
follow:Hide()
ShaguDPS.follow = follow

-- follow.state: nil (not following), "asking", "ok", "none" (no answer) or
-- "gone" (not in the group). config.follow is the player's name.
follow.state = nil
follow.mob = nil

local function Send(text)
  if GetNumRaidMembers() > 0 then
    SendAddonMessage(PREFIX, text, "RAID")
  elseif GetNumPartyMembers() > 0 then
    SendAddonMessage(PREFIX, text, "PARTY")
  end
end

local function GroupUnit(name)
  local raid = GetNumRaidMembers() > 0
  for i = 1, raid and 40 or 4 do
    local unit = (raid and "raid" or "party") .. i
    if UnitName(unit) == name then return UnitIsConnected(unit) and unit or nil end
  end
end

-- the windows repaint on their next update
local function Redraw()
  for i = 1, 10 do
    local wc = config[i]
    if window[i] and wc and wc.view == 5 and wc.threat == 3 then window[i].needs_refresh = true end
  end
end

local function Clear()
  for name in pairs(data.follow) do data.follow[name] = nil end
  for name in pairs(samples) do samples[name] = nil end
  follow.mob = nil
  Redraw()
end

local function Ask()
  if GroupUnit(config.follow) then
    if follow.state ~= "ok" then follow.state = "asking" end
    follow.asked_at = GetTime()
    Send("TWT_HMT:" .. config.follow)
  else
    follow.state, follow.asked_at = "gone", nil
  end
  follow:Show()
  Redraw()
end

local function Stop()
  if follow.state == "asking" or follow.state == "ok" then Send("TWT_HMT_REM:" .. config.follow) end
  follow.state, follow.asked_at, follow.heard_at = nil, nil, nil
  follow:Hide()
  Clear()
end

-- start or stop when a window switches to Follow or away from it
follow.Update = function(self)
  local wanted
  for i = 1, 10 do
    local wc = config[i]
    if window[i] and wc and wc.view == 5 and wc.threat == 3 then wanted = config.follow end
  end
  if wanted and not self.state then
    Ask()
  elseif not wanted and self.state then
    Stop()
  end
end

-- take the targeted player; without one, keep the last
follow.Pick = function(self)
  local name = UnitIsPlayer("target") and UnitName("target")
  if name and name ~= UnitName("player") and GroupUnit(name) then
    if self.state and name ~= config.follow then Stop() end
    config.follow = name
  end
  if self.state == "none" or self.state == "gone" then self.state = nil end
end

follow.GetStatus = function(self)
  local name = config.follow
  if not name then
    return "Target the tank, then pick Follow in the menu."
  elseif self.state == "gone" then
    return name .. " is not in your group."
  elseif self.state == "none" then
    return name .. " did not answer. They need ShaguDPS 4.7.5 or newer, or a TWThreat with healer mode."
  elseif self.state == "ok" then
    return "Waiting for threat on " .. name .. "'s target."
  end
  return "Asking " .. name .. " for the threat list."
end

-- the followed side: tank first, then the followers, then the highest threat
local message, last_relay
local order, added = {}, {}

local function Add(name)
  local entry = data.threat[name]
  -- pets are a guess of this client, so those stay here
  if not entry or entry._pull or entry._estimate or added[name] then return end
  local row = name .. ":" .. (entry._tank and 1 or 0) .. ":" .. string.format("%.0f", entry._sum) .. ":" ..
    math.floor(entry._perc * 10 + .5) / 10 .. ":" .. (entry._melee and 1 or 0) .. ";"
  if string.len(message) + string.len(row) > MAX_LENGTH then return end
  message = message .. row
  added[name] = true
end

local function ByThreat(a, b)
  return data.threat[a]._sum > data.threat[b]._sum
end

follow.Relay = function(self, mob)
  local now = GetTime()
  if not mob or last_relay and now - last_relay < RELAY_INTERVAL then return end
  last_relay = now

  while table.getn(order) > 0 do table.remove(order) end
  for name in pairs(added) do added[name] = nil end
  message = "TWTRelayV2:" .. mob .. "#"
  for name, entry in pairs(data.threat) do
    if entry._tank then Add(name) end
    if not entry._pull and not entry._estimate then table.insert(order, name) end
  end
  for name in pairs(followers) do Add(name) end
  table.sort(order, ByThreat)
  for _, name in ipairs(order) do Add(name) end
  Send(message)
end

follow:RegisterEvent("CHAT_MSG_ADDON")
follow:RegisterEvent("PLAYER_REGEN_DISABLED")
follow:RegisterEvent("RAID_ROSTER_UPDATE")
follow:RegisterEvent("PARTY_MEMBERS_CHANGED")

local function OnMessage(text, sender)
  local me = UnitName("player")
  local _, _, kind, value = string.find(text, "^(%w[%w_]*):(.+)$")
  if not kind or not sender or sender == me then return end

  if kind == "TWT_HMT" and value == me then
    -- TWThreat answers for itself
    if TWT and TWT.handleHMTRequest or not GroupUnit(sender) then return end
    if not followers[sender] then
      followers[sender] = true
      DEFAULT_CHAT_FRAME:AddMessage("ShaguDPS: " .. sender .. " follows your threat list.")
    end
    Send("TWT_HMT_OK:" .. sender)
  elseif kind == "TWT_HMT_REM" and value == me then
    followers[sender] = nil
    threat:Update()
  elseif not follow.state or sender ~= config.follow then
    return
  elseif kind == "TWT_HMT_OK" and value == me then
    follow.state, follow.asked_at, follow.heard_at = "ok", nil, GetTime()
    Redraw()
  elseif kind == "TWTRelayV2" then
    local _, _, mob, list = string.find(value, "^([^#]*)#(.*)$")
    if not mob then return end
    if mob ~= follow.mob then Clear() end
    if not threat.ParseList(list, GetTime(), data.follow, samples) then return end
    follow.mob = mob
    follow.state, follow.asked_at, follow.heard_at = "ok", nil, GetTime()
    Redraw()
  end
end

follow:SetScript("OnEvent", function()
  if event == "CHAT_MSG_ADDON" then
    if arg1 == PREFIX and arg2 and (arg3 == "RAID" or arg3 == "PARTY") then OnMessage(arg2, arg4) end
  elseif event == "PLAYER_REGEN_DISABLED" then
    if follow.state == "none" then Ask() end
  else
    if next(followers) then
      for name in pairs(followers) do
        if not GroupUnit(name) then followers[name] = nil end
      end
      threat:Update()
    end
    if not follow.state then return end
    local member = GroupUnit(config.follow)
    if follow.state == "gone" and member then
      Ask()
    elseif follow.state ~= "gone" and not member then
      follow.state, follow.asked_at = "gone", nil
      Clear()
    end
  end
end)

follow:SetScript("OnUpdate", function()
  local now = GetTime()
  if (this.tick or 0) > now then return end
  this.tick = now + .5
  this:Update()   -- the window on Follow may be closed
  if not this.state then return end
  local silent = now - (this.heard_at or 0)

  if this.asked_at and now - this.asked_at >= ANSWER_TIMEOUT then
    this.state, this.asked_at = "none", nil
    Redraw()
  elseif this.state == "ok" and not this.asked_at and silent >= RETRY then
    -- the player may have reloaded and forgotten who follows
    local unit = GroupUnit(config.follow)
    if unit and UnitAffectingCombat(unit) then Ask() end
  end
  if silent >= STALE_TIMEOUT and next(data.follow) then Clear() end
end)
