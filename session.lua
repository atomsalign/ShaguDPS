if ShaguDPS_Classic then setfenv(1, ShaguDPS_Classic) end   -- 1.14.2, see Classic.lua
-- Keeps Current and Overall over a reload, a relog and a disconnect. From OEVG's ShaguDPS
-- 4.7. Data from longer ago is dropped, or Overall would grow for days.

local parser = ShaguDPS.parser
local data = ShaguDPS.data
local fights = ShaguDPS.fights

local KEEP = 3600   -- seconds away

local session = CreateFrame("Frame")
ShaguDPS.session = session

-- the recorded data to keep
local keys = { "damage", "heal" }
for _, view in pairs(parser.views) do
  for _, key in ipairs(view) do table.insert(keys, key) end
end

local function Restore(saved)
  if not saved.fight or not saved.classes or not saved.time or not time then return end
  local away = time() - saved.time
  if away < 0 or away > KEEP then return end

  local segments = {}
  for _, key in ipairs(keys) do
    for segment = 0, 1 do
      local entries = saved[key] and saved[key][segment] or {}
      for _, entry in pairs(entries) do
        -- the game's clock can start again, so these times mean nothing now
        entry._tick = nil
        for _, death in ipairs(entry._deaths or {}) do death.early = nil end
      end
      data[key][segment] = entries
      table.insert(segments, entries)
    end
  end

  for name, class in pairs(saved.classes) do data.classes[name] = class end
  for name, class in pairs(data.classes) do saved.classes[name] = class end
  local needed = fights.Classes(segments)
  for name in pairs(saved.classes) do data.classes[name] = needed[name] end
  parser:RestoreFight(saved.fight)
end

-- The saved variable refers to the live tables, so the client writes their latest
-- state whenever it saves.
local function Link()
  ShaguDPS_Session = { classes = data.classes, fight = parser.fight }
  for _, key in ipairs(keys) do ShaguDPS_Session[key] = data[key] end
end

session:RegisterEvent("VARIABLES_LOADED")
session:RegisterEvent("PLAYER_LOGOUT")
session:SetScript("OnEvent", function()
  if event == "PLAYER_LOGOUT" then
    if ShaguDPS_Session and time then ShaguDPS_Session.time = time() end
    return
  end
  if type(ShaguDPS_Session) == "table" then Restore(ShaguDPS_Session) end
  Link()
  for _, callback in pairs(parser.callbacks.refresh) do callback() end
end)
