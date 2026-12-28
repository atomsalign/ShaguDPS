if ShaguDPS_Classic then setfenv(1, ShaguDPS_Classic) end   -- 1.14.2, see Classic.lua
-- Hides the windows out of combat, and offers a reset when you join a group.

local config = ShaguDPS.config
local data = ShaguDPS.data
local parser = ShaguDPS.parser
local window = ShaguDPS.window
local settings = ShaguDPS.settings

local WAIT, FADE = 10, .4   -- seconds after combat, and to fade out

StaticPopupDialogs["SHAGUDPS_JOINED"] = {
  text = "You joined a group. Reset the ShaguDPS data?\n\nYour saved boss fights stay.",
  button1 = "Reset",
  button2 = "Keep",
  OnAccept = function() window.ResetData(true) end,
  timeout = 0,
  whileDead = 1,
  hideOnEscape = 1,
}

local extras = CreateFrame("Frame")
ShaguDPS.extras = extras
extras:RegisterEvent("PLAYER_REGEN_DISABLED")

local quiet            -- since when nobody fights
local held             -- shown by hand until the next fight
local fading           -- since when the windows fade out
local solo             -- since when you are alone; nil in a group

local function EachWindow(run)
  for i = 1, 10 do
    if window[i] then run(window[i]) end
  end
end

local function ShowAgain()
  if fading then
    fading = nil
    EachWindow(function(frame) frame:SetAlpha(1) end)
  end
  if window.away then
    window.away = nil
    window.Refresh(true)
  end
end

-- reasons to stay: a fight, test bars, open settings, or the mouse on a window
local function Needed(now)
  if config.hide_combat ~= 1 or config.visible ~= 1 or held then return true end
  if ShaguDPS.testMode or settings:IsShown() or now - (quiet or now) < WAIT then return true end
  local over
  EachWindow(function(frame) if frame:IsVisible() and MouseIsOver(frame) then over = true end end)
  return over
end

-- /sdps toggle brings hidden windows back until the next fight
window.Toggle = function()
  if window.away or fading then
    held = true
    ShowAgain()
    return true
  end
  if held and config.hide_combat == 1 then
    held, window.away = nil, true
    window.Refresh(true)
    return nil
  end
  config.visible = config.visible == 1 and 0 or 1
  window.Refresh(true)
  return config.visible == 1
end

local function CheckGroup(now)
  if GetNumRaidMembers() == 0 and GetNumPartyMembers() == 0 then
    solo = solo or now
    return
  end
  -- a loading screen can look like a moment alone
  local joined = solo and now - solo >= 5
  solo = nil
  if joined and config.ask_reset == 1 and not parser.InCombat()
    and (next(data.damage[0]) or next(data.heal[0])) then
    StaticPopup_Show("SHAGUDPS_JOINED")
  end
end

extras:SetScript("OnEvent", function()
  quiet, held = nil, nil
  ShowAgain()
end)

extras:SetScript("OnUpdate", function()
  local now = GetTime()
  if fading then
    local left = 1 - (now - fading) / FADE
    if left > 0 then
      EachWindow(function(frame) frame:SetAlpha(left) end)
    else
      fading, window.away = nil, true
      window.Refresh(true)
      EachWindow(function(frame) frame:SetAlpha(1) end)
    end
  end

  if (this.tick or 0) > now then return end
  this.tick = now + .5
  CheckGroup(now)
  if parser.InCombat() then
    quiet, held = nil, nil
    ShowAgain()
    return
  end
  quiet = quiet or now
  if Needed(now) then
    ShowAgain()
  elseif not window.away and not fading then
    fading = now
  end
end)
