if ShaguDPS_Classic then setfenv(1, ShaguDPS_Classic) end   -- 1.14.2, see Classic.lua
-- Threat view: the server's threat list for the current target.
--
-- 1.18.1 servers answer a threat query sent as an addon message with the
-- prefix "TWT_UDTSv4" and the text "limit=<n>" to the group channel. The
-- answer arrives as CHAT_MSG_ADDON whose text holds
--   "TWTv4=name:tank:threat:percent:melee;name:tank:threat:percent:melee;..."
-- for the target of the player who asked: tank is 1 for the unit's current
-- victim, percent is relative to the pull threshold (the victim shows 100),
-- melee is 1 for players in melee
-- range. Melee players pull aggro at 110% of the tank's threat, ranged ones
-- at 130%. Only works in a party or raid, on elite and boss targets.
--
-- With the prefix "TWT_UDTSv4_TM" the answer goes on with
--   "#TMTv1=creature:id:player:percent;..."
-- one entry per mob the asking player is tanking, with the next player on its
-- threat list. The server leaves this part out below two such mobs.
--
-- This is the same server API TWThreat uses. Unmatched replies can supply
-- display data and temporarily suppress polling outside the reply guard.

local parser = ShaguDPS.parser
local config = ShaguDPS.config
local data = ShaguDPS.data
local window = ShaguDPS.window

local QUERY_PREFIX = "TWT_UDTSv4"
local ANSWER_TAG = "TWTv4="
local TANK_TAG = "TMTv1="
local INTERVAL = 0.5
local STALE_TIMEOUT = 3
local TPS_WINDOW = 5
local FOREIGN_TIMEOUT = 1 -- allow slower polling addons to keep supplying data
local REPLY_TIMEOUT = 1.25
local REPLY_GUARD = 0.75
local pending_key, pending_at
local guard_until, retry_at, failures = 0, 0, 0
local target_at = 0
local warned

-- The server ignores requests for more than 15 rows. A player below the last row
-- still gets their own in its place, so 10 rows do when only that one matters.
local MIN_ROWS, MAX_ROWS = 10, 15
local most, asked = MAX_ROWS, 0   -- fewer after a reply that arrived cut off

-- Opt-in, short measurement; no per-packet chat output or retained log.
local measurement
local function DiagnosticMessage(text)
  DEFAULT_CHAT_FRAME:AddMessage("ShaguDPS threat: " .. text)
end

local function DiagnosticTick(now)
  if not measurement or now - measurement.start < 10 then return end
  local elapsed = now - measurement.start
  DiagnosticMessage(string.format("%.1fs: %d requests (%.2f/s), %d replies (%.2f/s), %d changed replies, %d target switches. %d timeouts, %d ignored, %d malformed, %d empty, %d unmatched accepted. Healthy interval: %.2fs.",
    elapsed, measurement.sent, measurement.sent / elapsed, measurement.received,
    measurement.received / elapsed, measurement.changed, measurement.switches,
    measurement.timeouts, measurement.ignored, measurement.malformed, measurement.empty,
    measurement.unmatched, INTERVAL))
  measurement = nil
end

local PULL = "Pull Aggro"
local function TargetKey()
  local guid = UnitGUID and UnitGUID("target")
  if not guid and GetUnitGUID then guid = GetUnitGUID("target") end
  if not guid then local _, value = UnitExists("target"); guid = value end
  if type(guid) == "string" and guid ~= "" then return guid end
  return UnitName("target")
end
-- view 5 shows data.threat: one entry per player, rebuilt on every answer
data.threat = {}
data.tanking = {}         -- one entry per mob on you, for a window on Tanking
local tanking_at, tanking_shown

local threat = CreateFrame("Frame")
ShaguDPS.threat = threat

threat.Measure = function()
  measurement = { start = GetTime(), sent = 0, received = 0, changed = 0, switches = 0,
    timeouts = 0, ignored = 0, malformed = 0, empty = 0, unmatched = 0 }
  DiagnosticMessage("Measuring for 10 seconds. Keep one engaged elite/boss targeted, stay grouped, and keep the threat window visible. Disable other threat addons for an isolated test.")
end

threat.target = nil      -- name of the unit the list belongs to
threat.followers = {}    -- group members who get this list, see follow.lua
threat.pending = nil     -- we asked and wait for our answer
threat.last_foreign = nil  -- last answer to a question another addon asked

local function RetireRequest(now)
  if pending_at then guard_until = now + REPLY_GUARD end
  pending_at, pending_key, threat.pending = nil, nil, nil
end

local function ExpireRequest(now)
  if not pending_at or now - pending_at < REPLY_TIMEOUT then return end
  RetireRequest(now)
  failures = math.min(3, failures + 1)
  retry_at = now + 2 ^ (failures - 1)
  if measurement then measurement.timeouts = measurement.timeouts + 1 end
end

-- Recent timestamped samples per player, bounded to the rolling TPS window.
local history = {}

local function Wipe(t)
  for k in pairs(t) do t[k] = nil end
end

local function Clear()
  Wipe(data.threat)
  Wipe(history)
  warned = nil
end

-- Other addons can follow the player's threat on the current target:
--   ShaguDPS.threat:Register(func)    func(percent, tanking) on every change
--   ShaguDPS.threat:Unregister(func)
--   ShaguDPS.threat:GetPercent()      percent, tanking
-- percent is relative to the pull threshold (100 = you pull), nil without
-- valid data; tanking is true for the aggro holder. Works without a Threat
-- window and with the Threat mode off. Nothing is asked for without listeners.
local listeners = {}
local last_percent, last_tanking

threat.GetPercent = function(self)
  local entry = data.threat[UnitName("player")]
  if entry then return entry._perc, entry._tank and true or false end
end

local function Notify()
  local percent, tanking = threat:GetPercent()
  if percent == last_percent and tanking == last_tanking then return end
  last_percent, last_tanking = percent, tanking
  for func in pairs(listeners) do func(percent, tanking) end
end

threat.Register = function(self, func)
  if type(func) ~= "function" then return end
  listeners[func] = true
  func(self:GetPercent())
end

threat.Unregister = function(self, func)
  if not func then return end
  listeners[func] = nil
  self:Update()
end

local function ClearTanking()
  Wipe(data.tanking)
  tanking_at = nil
end

-- nothing is asked or read while no option, addon or follower needs the data
local function OwnRowNeeded()
  return (config.threat_warning or 0) > 0 or next(listeners) ~= nil or next(threat.followers) ~= nil
end

local function Enabled()
  return config.view_threat == 1 or OwnRowNeeded()
end

threat.Update = function(self)
  if Enabled() then return end
  Clear()
  ClearTanking()
  RetireRequest(GetTime())
  self.last_answer, self.requested_at, self.last_foreign = nil, nil, nil
  Notify()
end

local function TPS(history, name, value, now)
  local h = history[name]
  local last = h and h[table.getn(h)]
  if not last or value < last.value or now - last.time >= STALE_TIMEOUT then
    history[name] = { { time = now, value = value } }
    return 0
  end
  if now == last.time then
    last.value = value
  else
    table.insert(h, { time = now, value = value })
  end
  local cutoff = now - TPS_WINDOW
  -- Retain one sample before the boundary so it can be interpolated.
  while table.getn(h) > 1 and h[2].time <= cutoff do table.remove(h, 1) end
  local first = h[1]
  local start, baseline = first.time, first.value
  if start < cutoff and h[2] then
    local nextSample = h[2]
    baseline = baseline + (nextSample.value - baseline) * (cutoff - start) / (nextSample.time - start)
    start = cutoff
  end
  return now > start and math.max(0, (value - baseline) / (now - start)) or 0
end

local function Entry(list, name)
  local entry = list[name]
  if not entry then
    entry = { _ctime = 1 }
    list[name] = entry
  end
  return entry
end

-- The server lists everyone who has threat on the target, also strangers. These
-- are the names that stay when only the group is shown: members and their pets.
local members, hidden = {}, 0
local function AddMember(unit)
  local name = UnitName(unit)
  if name then members[name] = true end
end

local function ReadMembers()
  Wipe(members)
  AddMember("player")
  AddMember("pet")
  local raid = GetNumRaidMembers()
  for i = 1, raid do AddMember("raid" .. i) AddMember("raidpet" .. i) end
  if raid == 0 then
    for i = 1, GetNumPartyMembers() do AddMember("party" .. i) AddMember("partypet" .. i) end
  end
end

-- "name:tank:threat:percent:melee;..."
local row_pattern = "([^:;]+):([01]):([^:;]+):([^:;]+):([01])"
local function ValidPayload(list)
  local offset, length = 1, string.len(list)
  while offset <= length do
    local first, last, _, _, value, perc = string.find(list, row_pattern, offset)
    value, perc = tonumber(value), tonumber(perc)
    if first ~= offset or not value or not perc or value < 0 or perc < 0
      or value - value ~= 0 or perc - perc ~= 0 then return end
    if last < length and string.sub(list, last + 1, last + 1) ~= ";" then return end
    offset = last + 2
  end
  return true
end

-- Fill entries from a server list, keeping TPS samples in history. The list of a player
-- you follow has its own two tables. Returns nil if the list is malformed.
threat.ParseList = function(list, now, entries, history)
  if not ValidPayload(list) then return end
  local mine = entries == data.threat
  local seen = {}
  local tank_threat, my_threat, my_melee = 0, nil, nil
  local me = UnitName("player")
  local group_only = config.threat_outsiders == 0
  if group_only then ReadMembers() end
  if mine then hidden = 0 end

  -- Accept decimal numeric fields, just like the reference addon. Match fields
  -- first, then validate them as TWThreat does instead of requiring integers.
  for name, tank, value, perc, melee in string.gfind(list, row_pattern) do
    value, perc = tonumber(value), tonumber(perc)
    if tank == "1" then tank_threat = value end

    -- whoever has aggro stays: that threat decides when you pull
    if group_only and tank ~= "1" and not members[name] then
      if mine then hidden = hidden + 1 end
    else
      local entry = Entry(entries, name)
      entry._sum = value
      entry._perc = perc
      entry._tank = tank == "1" or nil
      entry._melee = melee == "1" or nil
      entry._tps = TPS(history, name, value, now)
      seen[name] = true

      if name == me then
        my_melee = entry._melee
        my_threat = not entry._tank and value or nil
      end

      -- class colors for group members
      if not data.classes[name] then parser:ScanName(name) end
    end
  end

  -- pets the server left out, with what we saw them do to this mob
  local pet_tanks
  local estimates = mine and config.threat_pets == 1 and ShaguDPS.pets and ShaguDPS.pets.On()
  for _, pet in pairs(estimates or {}) do
    local name = pet.label and string.gsub(pet.label, "%s%(.-%)$", "")
    if name and pet.value > 0 and not seen[name] and not seen[pet.label] then
      if not data.classes[pet.label] then parser:ScanName(pet.label) end
      -- the server names nobody as the tank while a pet has the mob
      local tanks = tank_threat == 0 and UnitExists("targettarget") and not UnitIsPlayer("targettarget")
        and UnitName("targettarget") == name
      local entry = Entry(entries, pet.label)
      entry._sum = math.floor(pet.value)
      entry._tank = tanks or nil
      entry._melee = true
      entry._estimate = true
      entry._tps = TPS(history, pet.label, entry._sum, now)
      seen[pet.label] = true
      if tanks then pet_tanks = entry._sum end
    end
  end
  if pet_tanks then tank_threat = pet_tanks end
  for name, entry in pairs(entries) do
    if entry._estimate and name ~= PULL and seen[name] then
      entry._perc = entry._tank and 100 or tank_threat > 0 and entry._sum / (tank_threat * 1.1) * 100 or 0
    end
  end

  -- drop players that left the list
  for name in pairs(entries) do
    if not seen[name] and name ~= PULL then
      entries[name] = nil
      history[name] = nil
    end
  end

  -- where you'd pull aggro: 110% of the tank in melee range, 130% at range
  if tank_threat > 0 then
    local pull = Entry(entries, PULL)
    pull._sum = math.floor(tank_threat * (my_melee and 1.1 or 1.3))
    pull._perc = 100
    pull._pull = true
    pull._minimum = nil
    pull._estimate = pet_tanks and true or nil
    -- what the player can still add; nothing to show while tanking
    pull._left = my_threat and math.max(0, pull._sum - my_threat) or nil
    if not seen[me] then
      pull._minimum = math.floor(tank_threat * 1.1)
    end
  else
    entries[PULL] = nil
  end
  return seen
end

local function AddTanked(key, mob, player, percent)
  data.tanking[key] = { _ctime = 1, _sum = percent, _perc = percent, _mob = mob, _next = player }
end

local function ParseTanking(list, now)
  Wipe(data.tanking)
  tanking_at = now
  for mob, id, player, percent in string.gfind(list, "([^:;]+):([^:;]+):([^:;]+):([^:;]+)") do
    percent = tonumber(percent)
    if percent then AddTanked(id, mob, player, percent) end
  end
end

-- the server lists nothing for a single mob: take it from the target's list
local function TankingTarget(now)
  local me = data.threat[UnitName("player")]
  Wipe(data.tanking)
  tanking_at = now
  if not me or not me._tank then return end
  local player, percent
  for name, entry in pairs(data.threat) do
    if entry ~= me and not entry._pull and (not percent or entry._perc > percent) then
      player, percent = name, entry._perc
    end
  end
  if player then AddTanked("target", threat.target, player, percent) end
end

-- red glow at the screen edges, two pulses of half a second
local glow
local function Flash()
  if not glow then
    glow = CreateFrame("Frame", nil, UIParent)
    glow:SetFrameStrata("FULLSCREEN_DIALOG")
    glow:SetAllPoints(UIParent)
    for _, side in pairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
      local edge = glow:CreateTexture(nil, "BACKGROUND")
      edge:SetTexture(1, 1, 1, 1)
      if side == "TOP" or side == "BOTTOM" then
        edge:SetPoint(side .. "LEFT", glow, side .. "LEFT", 0, 0)
        edge:SetPoint(side .. "RIGHT", glow, side .. "RIGHT", 0, 0)
        edge:SetHeight(120)
      else
        edge:SetPoint("TOP" .. side, glow, "TOP" .. side, 0, 0)
        edge:SetPoint("BOTTOM" .. side, glow, "BOTTOM" .. side, 0, 0)
        edge:SetWidth(120)
      end
      -- gradients run from the bottom up and from left to right
      local first = (side == "BOTTOM" or side == "LEFT") and .7 or 0
      edge:SetGradientAlpha((side == "TOP" or side == "BOTTOM") and "VERTICAL" or "HORIZONTAL",
        1, 0, 0, first, 1, 0, 0, .7 - first)
    end
    glow:SetScript("OnUpdate", function()
      local elapsed = GetTime() - this.start
      if elapsed >= 1 then this:Hide() return end
      this:SetAlpha(math.abs(math.sin(elapsed * 2 * math.pi)))
    end)
  end
  glow.start = GetTime()
  glow:SetAlpha(0)
  glow:Show()
end

threat.Alert = function(self, sound, flash)
  if sound == 1 then PlaySound("RaidWarning") end
  if flash == 1 then Flash() end
end

local function WarnNearPull()
  if ShaguDPS.testMode then return end
  local setting = config.threat_warning or 0
  local entry = data.threat[UnitName("player")]
  if setting < 1 or setting > 5 or not entry or entry._tank then
    warned = nil
    return
  end
  local threshold = 75 + setting * 5
  if entry._perc < threshold - 5 then
    warned = nil
  elseif not warned and entry._perc >= threshold then
    warned = true
    local message = string.format("ShaguDPS: %.0f%% to pull aggro on %s", entry._perc, threat.target)
    if UIErrorsFrame then
      UIErrorsFrame:AddMessage(message, 1, .25, .1, 1)
    else
      DEFAULT_CHAT_FRAME:AddMessage(message)
    end
    threat:Alert(config.threat_sound, config.threat_flash)
  end
end

-- does the window show a list the server sends to this player?
local function ShowsOwnList(wconfig)
  return wconfig and wconfig.view == 5 and wconfig.threat ~= 3
end

-- rows to ask for: the most bars a visible threat window shows. The warning
-- and other addons need the player's own row, also without a window.
local function RowsNeeded()
  tanking_shown = nil
  if ShaguDPS.testMode then return end
  local bars = next(threat.followers) and MAX_ROWS or OwnRowNeeded() and MIN_ROWS or nil
  for i = 1, 10 do
    local w = window[i]
    if w and ShowsOwnList(config[i]) and w:IsVisible() then
      if config[i].threat == 2 then tanking_shown = true end
      -- while the hook of the window is pulled up, it shows all the server sends
      bars = math.max(bars or 0, w.peek and MAX_ROWS or config[i].bars or 8)
    end
  end
  return bars
end

local function TargetUsable()
  if not UnitExists("target") or UnitIsPlayer("target") or UnitIsDead("target") then return nil end
  local class = UnitClassification("target")
  return class == "elite" or class == "worldboss" or class == "rareelite"
end

-- Explain why an empty view is empty, rather than implying every target works.
threat.GetStatus = function(self)
  if GetNumRaidMembers() == 0 and GetNumPartyMembers() == 0 then
    return "Join a party or raid to receive threat data."
  elseif not TargetUsable() then
    return "Select a living elite or boss target to view threat."
  elseif not UnitAffectingCombat("target") then
    return "Waiting for the target to enter combat."
  elseif self.stale then
    return "Threat data stopped arriving. Waiting for a fresh reply."
  elseif self.last_answer then
    return "The server returned no threat entries for this target."
  elseif self.requested_at and GetTime() - self.requested_at >= 3 and not UnitAffectingCombat("player") then
    return "Attack the target to see its threat list."
  elseif self.requested_at and GetTime() - self.requested_at >= 3 and GetTime() - self.requested_at < 12 then
    return "No threat reply yet. Trying again..."
  elseif self.requested_at and GetTime() - self.requested_at >= 12 then
    return "No threat reply received. This view requires the server threat API."
  end
  return "Waiting for threat data from the server."
end

threat.GetTankingStatus = function(self)
  if GetNumRaidMembers() == 0 and GetNumPartyMembers() == 0 then
    return self:GetStatus()
  elseif not TargetUsable() or not UnitAffectingCombat("target") then
    return "Target an elite or boss you are fighting to list the mobs on you."
  elseif tanking_at then
    return "No other player has threat on a mob you are tanking."
  end
  return self:GetStatus()
end

local function Refresh()
  -- Threat packets already arrive at a bounded rate. Display them immediately
  -- instead of waiting for the regular 0.2-second window refresh timer.
  for i = 1, 10 do
    local w = window[i]
    if w and ShowsOwnList(config[i]) then
      w.needs_refresh = true
      if w:IsVisible() then
        w.needs_refresh = nil
        w:Refresh()
      end
    end
  end
end

local function Query(now)
  if pending_at or now < guard_until or now < retry_at then return end
  if GetNumRaidMembers() == 0 and GetNumPartyMembers() == 0 then return end
  if not TargetUsable() or not UnitAffectingCombat("target") then return end

  local bars = RowsNeeded()
  if not bars then return end

  -- another addon (TWThreat) is already asking: just listen to its answers
  if threat.last_foreign and now - threat.last_foreign < FOREIGN_TIMEOUT then return end

  threat.tick = now + INTERVAL
  threat.pending = true
  threat.requested_at = threat.requested_at or now
  local channel = GetNumRaidMembers() > 0 and "RAID" or "PARTY"
  pending_key, pending_at = TargetKey(), now
  if measurement then measurement.sent = measurement.sent + 1 end
  -- hidden strangers take up rows too, so ask for that many more
  asked = math.min(most, bars + hidden)
  SendAddonMessage(QUERY_PREFIX .. (tanking_shown and "_TM" or ""), "limit=" .. asked, channel)
end

-- a valid reply about the current target
local function ShowReply(payload, tanked, matched, now)
  threat.ParseList(payload, now, data.threat, history)
  if tanked then
    ParseTanking(tanked, now)
  elseif matched and tanking_shown then
    TankingTarget(now)
  end
  -- a reply right after a target change can still be about the old target
  if matched or now - target_at >= REPLY_GUARD then WarnNearPull() end
  if next(threat.followers) then ShaguDPS.follow:Relay(threat.target) end
  Refresh()
  Notify()
end

threat:RegisterEvent("CHAT_MSG_ADDON")
threat:RegisterEvent("PLAYER_TARGET_CHANGED")
threat:RegisterEvent("PLAYER_REGEN_DISABLED")
threat:RegisterEvent("PLAYER_REGEN_ENABLED")

threat:SetScript("OnEvent", function()
  if not Enabled() then return end
  if event == "CHAT_MSG_ADDON" then
    if not arg2 then return end
    local _, start = string.find(arg2, ANSWER_TAG, 1, true)
    if not start then return end
    local now = GetTime()
    ExpireRequest(now)
    local payload = string.sub(arg2, start + 1)
    local cut = string.find(payload, "#", 1, true)
    local tanked
    if cut then
      local _, from = string.find(payload, TANK_TAG, cut, true)
      tanked = from and string.sub(payload, from + 1)
      payload = string.sub(payload, 1, cut - 1)
    end
    if measurement then
      measurement.received = measurement.received + 1
    end
    if now < guard_until or not TargetUsable() or not UnitAffectingCombat("target")
      or (GetNumRaidMembers() == 0 and GetNumPartyMembers() == 0)
      or (pending_at and pending_key ~= TargetKey()) then
      if measurement then measurement.ignored = measurement.ignored + 1 end
      return
    end
    if not ValidPayload(payload) then
      if measurement then measurement.malformed = measurement.malformed + 1 end
      if pending_at and asked > MIN_ROWS then
        -- the list doesn't fit in one message: ask again for fewer rows
        most = MIN_ROWS
        pending_at, pending_key, threat.pending = nil, nil, nil
        threat.tick = 0
      end
      return
    end
    local matched = pending_at ~= nil
    if matched then
      pending_at, pending_key, threat.pending = nil, nil, nil
      failures, retry_at = 0, 0
    elseif now < retry_at then
      if measurement then measurement.ignored = measurement.ignored + 1 end
      return
    else
      -- another addon asked; replies always belong to the player's own target.
      -- Without the tanked mobs this one still has to ask.
      if tanked or not tanking_shown then threat.last_foreign = now end
    end
    if measurement then
      if not matched then measurement.unmatched = measurement.unmatched + 1 end
      if payload == "" then measurement.empty = measurement.empty + 1 end
      if measurement.previous and payload ~= measurement.previous then
        measurement.changed = measurement.changed + 1
      end
      measurement.previous = payload
    end

    threat.stale = nil
    threat.target = UnitName("target")
    threat.last_answer = now
    ShowReply(payload, tanked, matched, now)
  elseif event == "PLAYER_TARGET_CHANGED" then
    local now = GetTime()
    target_at = now
    RetireRequest(now)
    retry_at, failures = 0, 0
    if measurement then
      measurement.switches = measurement.switches + 1
      measurement.previous = nil
    end
    -- the list belongs to the old target
    Clear()
    threat.pending, threat.requested_at, threat.last_answer = nil, nil, nil
    threat.target = TargetUsable() and UnitName("target") or nil
    threat.stale = nil
    threat.tick = 0
    -- Replies for the previous target must not delay the new target query.
    threat.last_foreign = nil
    most, hidden = MAX_ROWS, 0
    Refresh()
    Notify()
    Query(now)
  elseif event == "PLAYER_REGEN_DISABLED" then
    -- The server can stay silent until the player is on the target's list. Don't
    -- sit out the pause that built up while only looking at the target.
    if not threat.last_answer then
      pending_at, pending_key, threat.pending = nil, nil, nil
      threat.requested_at = nil
      guard_until, retry_at, failures = 0, 0, -1
      threat.tick = GetTime() + .3
    end
  elseif event == "PLAYER_REGEN_ENABLED" then
    Wipe(history)
  end
end)

-- ask the server twice a second while a window or the warning needs it
threat:SetScript("OnUpdate", function()
  local now = GetTime()
  DiagnosticTick(now)
  if (this.tick or 0) > now then return end
  this.tick = now + INTERVAL
  if not Enabled() then return end
  ExpireRequest(now)

  local usable = TargetUsable()
  local active = usable and UnitAffectingCombat("target") and
    (GetNumRaidMembers() > 0 or GetNumPartyMembers() > 0)
  local expired = threat.last_answer and now - threat.last_answer >= STALE_TIMEOUT
  local cleared
  if not active or expired then
    cleared = next(data.threat) ~= nil
    Clear()
    Notify()
    threat.stale = active and expired or nil
    if not active then
      RetireRequest(now)
      retry_at, failures = 0, 0
      threat.last_answer, threat.requested_at, threat.pending, threat.last_foreign = nil, nil, nil, nil
    end
  end
  if tanking_at and now - tanking_at >= STALE_TIMEOUT then
    cleared = cleared or next(data.tanking) ~= nil
    ClearTanking()
  end
  threat.target = usable and UnitName("target") or nil
  local status = threat:GetStatus()
  if cleared or status ~= threat.status then
    threat.status = status
    Refresh()
  end

  Query(now)
end)
