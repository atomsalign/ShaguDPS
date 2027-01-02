-- Run from the repository root with Lua 5.0: lua tests/follow.lua
-- Two clients in one group: Heal follows Tank. Messages go through a queue.
local now, queue, clients, group = 100, {}, {}, {'Tank', 'Heal', 'Mage'}
local offline = {}

local function client(name)
  local env, frames, printed = {}, {}, {}
  setmetatable(env, {__index=_G})
  env.unit = {player=name}
  env.GetTime = function() return now end
  env.GetNumRaidMembers = function() return table.getn(group) end
  env.GetNumPartyMembers = function() return 0 end
  env.UnitGUID = function(unit) return env.UnitName(unit) end
  env.UnitName = function(unit)
    local _, _, i = string.find(unit, '^raid(%d+)$')
    if i then return group[tonumber(i)] end
    return env.unit[unit]
  end
  env.UnitExists = function(unit) return env.UnitName(unit) ~= nil end
  env.UnitIsPlayer = function(unit)
    for _, member in ipairs(group) do if env.UnitName(unit) == member then return 1 end end
  end
  env.UnitIsConnected = function(unit) return not offline[env.UnitName(unit)] end
  env.UnitIsDead = function() end
  env.UnitClassification = function() return 'worldboss' end
  env.UnitAffectingCombat = function() return env.combat end
  env.SendAddonMessage = function(prefix, text, channel)
    assert(string.len(prefix) + string.len(text) <= 254, 'message too long')
    table.insert(queue, {prefix, text, channel, name})
  end
  env.DEFAULT_CHAT_FRAME = {AddMessage=function(_, text) table.insert(printed, text) end}
  env.CreateFrame = function()
    local frame = {scripts={}, events={}, shown=true}
    frame.Show = function(self) self.shown = true end
    frame.Hide = function(self) self.shown = false end
    frame.RegisterEvent = function(self, key) self.events[key] = true end
    frame.SetScript = function(self, key, fn) self.scripts[key] = fn end
    table.insert(frames, frame)
    return frame
  end
  env.hooksecurefunc = function() end
  env.GetNetStats = function() return 0, 0, 50 end
  env.combat = true
  env.ShaguDPS = {
    config = {view_threat=0},
    data = {classes={}}, parser = {ScanName=function() end},
    window = {{IsVisible=function() return true end, Refresh=function() end}},
  }
  env.ShaguDPS.config[1] = {view=1, bars=8}
  for _, file in ipairs({'threat.lua', 'follow.lua'}) do
    local chunk = assert(loadfile(file))
    setfenv(chunk, env)
    chunk()
  end
  local c = {env=env, printed=printed, addon=env.ShaguDPS, follow=env.ShaguDPS.follow, config=env.ShaguDPS.config, name=name}
  c.emit = function(kind, a, b, ch, d)
    env.event, env.arg1, env.arg2, env.arg3, env.arg4 = kind, a, b, ch, d
    for _, frame in ipairs(frames) do
      if frame.events[kind] then env.this = frame; frame.scripts.OnEvent() end
    end
  end
  c.update = function()
    for _, frame in ipairs(frames) do
      if frame.shown and frame.scripts.OnUpdate then env.this = frame; frame.scripts.OnUpdate() end
    end
  end
  clients[name] = c
  return c
end

-- deliver the queue; the server answers threat requests of up to 15 rows
local server, limits, log = nil, {}, {}
local function deliver()
  while queue[1] do
    local message = table.remove(queue, 1)
    if message[1] == 'TWT_UDTSv4' then
      local _, _, limit = string.find(message[2], '^limit=(%d+)$')
      limits[message[4]] = tonumber(limit)
      if server and limits[message[4]] <= 15 then clients[message[4]].emit('CHAT_MSG_ADDON', 'SERVER', 'TWTv4=' .. server, 'RAID', '') end
    else
      table.insert(log, message[2])
      for _, c in pairs(clients) do c.emit('CHAT_MSG_ADDON', unpack(message)) end
    end
  end
end
local function step(seconds)
  for i = 1, seconds * 2 do
    now = now + .5
    for _, c in pairs(clients) do c.update() end
    deliver()
  end
end
local function count(prefix)
  local found = 0
  for _, text in ipairs(log) do if string.find(text, prefix, 1, true) == 1 then found = found + 1 end end
  return found
end

local tank, heal = client('Tank'), client('Heal')
tank.env.unit.target = 'Ragnaros'
server = 'Tank:1:10000:100:1;Mage:0:9000:69.2:0;Heal:0:2000:15.4:0;'

-- Nothing is sent before someone follows.
step(5)
assert(table.getn(log) == 0 and not limits.Tank and not limits.Heal)

-- The healer targets the tank and picks Follow.
heal.config.view_threat = 1
local wc = heal.config[1]
local function follow(target)
  heal.env.unit.target = target
  heal.follow:Pick()
  wc.view, wc.threat = 5, 3
  heal.follow:Update()
  deliver()
end
follow(nil)
assert(heal.follow.state == nil and string.find(heal.follow:GetStatus(), '^Target the tank'))
follow('Ragnaros')
assert(heal.config.follow == nil, 'only group members can be followed')
follow('Tank')
assert(heal.config.follow == 'Tank' and heal.follow.state == 'ok' and log[1] == 'TWT_HMT:Tank' and log[2] == 'TWT_HMT_OK:Heal')
assert(table.getn(tank.printed) == 1)
step(2)
assert(limits.Tank == 15 and not limits.Heal, 'only the tank asks the server, without a window or the Threat mode')
local list = heal.addon.data.follow
assert(heal.follow.mob == 'Ragnaros' and list.Tank._tank and list.Mage._sum == 9000 and list.Mage._perc == 69.2)
assert(list.Heal._sum == 2000 and list['Pull Aggro']._left == 11000)
assert(not next(heal.addon.data.threat), 'the own list stays separate')
assert(wc and heal.addon.window[1].needs_refresh)

-- A silent tank clears the list, and a new mob starts a new one.
server = nil; step(4)
assert(not next(list) and heal.follow.state == 'ok')
server = 'Tank:1:500:100:1;'; tank.env.unit.target = 'Son of Flame'; tank.emit('PLAYER_TARGET_CHANGED')
step(4)
assert(heal.follow.mob == 'Son of Flame' and not list.Mage and list.Tank._sum == 500)
assert(list['Pull Aggro']._minimum == 550 and not list['Pull Aggro']._left)

-- In a big raid the list holds the tank and the follower first, then the highest threat.
server = ''
for i = 1, 38 do server = server .. string.format('Raidmember%s%s:0:%d:%.1f:0;', string.char(97 + math.mod(i, 26)), string.char(97 + math.floor(i / 26)), 90000 - i * 1000, 60 - i) end
server = server .. 'Tank:1:100000:100:1;'
step(3)
assert(limits.Tank == 15 and list.Tank and not list.Heal, 'a follower below the last row')
server = server .. 'Heal:0:10:0:0;'
step(2)
assert(list.Tank and list.Heal and list.Raidmemberba and not list.Raidmembermb)
local last = log[table.getn(log)]
assert(string.find(last, '^TWTRelayV2:Son of Flame#Tank:1:100000:100:1;Heal:0:10:0:0;Raidmemberba:0:89000:59:0;'))
assert(string.len(last) <= 240)

-- The tank reloads and forgets; the healer asks again by itself.
tank.addon.threat.followers.Heal = nil
step(12)
assert(tank.addon.threat.followers.Heal and heal.follow.state == 'ok')

-- Leaving the group, coming back.
group[1] = 'Other'
tank.emit('RAID_ROSTER_UPDATE'); heal.emit('RAID_ROSTER_UPDATE')
assert(heal.follow.state == 'gone' and string.find(heal.follow:GetStatus(), 'not in your group') and not next(list))
group[1] = 'Tank'
heal.emit('RAID_ROSTER_UPDATE'); deliver()
assert(heal.follow.state == 'ok')
offline.Heal = true; tank.emit('RAID_ROSTER_UPDATE')
assert(not next(tank.addon.threat.followers), 'nothing is sent to a follower who is offline')
offline.Heal = nil

-- Without a compatible addon the window says so, and asks again in the next fight.
follow('Mage')
assert(count('TWT_HMT_REM:Tank') == 1 and heal.follow.state == 'asking')
step(5)
assert(heal.follow.state == 'none' and string.find(heal.follow:GetStatus(), '^Mage did not answer'))
local asked = count('TWT_HMT:Mage')
heal.emit('PLAYER_REGEN_DISABLED'); deliver()
assert(count('TWT_HMT:Mage') == asked + 1)

-- The octo-addons TWThreat as the followed player, and an answer from someone else.
heal.emit('CHAT_MSG_ADDON', 'TWT', 'TWT_HMT_OK:Heal', 'RAID', 'Tank')
heal.emit('CHAT_MSG_ADDON', 'TWT', 'TWTRelayV2:Baron Geddon#Tank:1:7:100:1;', 'RAID', 'Tank')
assert(heal.follow.state == 'asking' and not next(list))
heal.emit('CHAT_MSG_ADDON', 'TWT', 'TWT_HMT_OK:Heal', 'RAID', 'Mage')
heal.emit('CHAT_MSG_ADDON', 'TWT', 'TWTRelayV2:Baron Geddon#Mage:0:1000:76.9:0;Tank:1:1000:100:1;', 'RAID', 'Mage')
assert(heal.follow.mob == 'Baron Geddon' and list.Mage._perc == 76.9)
heal.emit('CHAT_MSG_ADDON', 'TWT', 'TWTRelayV2:Baron Geddon#Mage:0:10', 'RAID', 'Mage')
assert(list.Mage._sum == 1000, 'a broken list is ignored')

-- With TWThreat loaded too, only that addon answers.
tank.env.TWT = {handleHMTRequest=function() end}
follow('Tank'); step(5)
assert(heal.follow.state == 'none' and not next(tank.addon.threat.followers))
tank.env.TWT = nil

-- Leaving Follow stops the messages.
follow('Tank'); step(1)
assert(heal.follow.state == 'ok' and next(tank.addon.threat.followers))
wc.threat = 1; heal.follow:Update(); deliver()
assert(heal.follow.state == nil and not heal.follow.shown and not next(list) and not next(tank.addon.threat.followers))
local sent = table.getn(log)
heal.env.unit.target = nil
limits.Tank = nil; step(5)
assert(table.getn(log) == sent and not limits.Tank and not next(tank.addon.data.threat))
print('Follow: ask, relay, limits, reloads and fallbacks passed (Lua 5.0)')
