if ShaguDPS_Classic then setfenv(1, ShaguDPS_Classic) end   -- 1.14.2, see Classic.lua
-- The button on the minimap.

local config = ShaguDPS.config
local data = ShaguDPS.data
local window = ShaguDPS.window
local settings = ShaguDPS.settings
local round = ShaguDPS.round

local button = CreateFrame("Button", "ShaguDPSMinimapButton", Minimap)
ShaguDPS.minimap = button
button:SetWidth(31)
button:SetHeight(31)
button:SetFrameStrata("MEDIUM")
button:SetFrameLevel(8)
button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
button:RegisterForDrag("LeftButton")
button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

button.icon = button:CreateTexture(nil, "BACKGROUND")
button.icon:SetTexture("Interface\\AddOns\\ShaguDPS\\img\\minimap")
button.icon:SetTexCoord(.06, .94, .06, .94)
button.icon:SetWidth(20)
button.icon:SetHeight(20)
button.icon:SetPoint("TOPLEFT", button, "TOPLEFT", 7, -5)

button.ring = button:CreateTexture(nil, "OVERLAY")
button.ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
button.ring:SetWidth(53)
button.ring:SetHeight(53)
button.ring:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)

-- pfUI and some others make the minimap a square
local function IsSquare()
  if GetMinimapShape then return GetMinimapShape() == "SQUARE" end
  return pfUI and pfUI.minimap and true
end

button.Place = function()
  local angle = math.rad(config.minimap_angle)
  local x, y = math.cos(angle), math.sin(angle)
  local width, height = Minimap:GetWidth() / 2 + 10, Minimap:GetHeight() / 2 + 10
  if IsSquare() then
    -- the same direction, but on the edge of the square
    local far = math.max(math.abs(x), math.abs(y))
    x, y = x / far, y / far
  end
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", x * width, y * height)
end

button.Update = function()
  if config.minimap == 1 then
    button.Place()
    button:Show()
  else
    button:Hide()
  end
end

local function Follow()
  local x, y = Minimap:GetCenter()
  local scale = Minimap:GetEffectiveScale()
  local cx, cy = GetCursorPosition()
  config.minimap_angle = round(math.deg(math.atan2(cy / scale - y, cx / scale - x)), 1)
  button.Place()
end

-- your own numbers in the running or last fight, with your place in the group
local function OwnLine(view, unit)
  local segment = view[1]
  local mine = segment[UnitName("player")]
  if not mine or not mine._sum or mine._sum <= 0 then return end
  local value, place = mine._esum or mine._sum, 1
  for _, entry in pairs(segment) do
    if entry ~= mine and (entry._esum or entry._sum or 0) > value then place = place + 1 end
  end
  GameTooltip:AddDoubleLine("|cffffffff" .. round(value / math.max(1, mine._ctime or 1), 1) .. " " .. unit, "|cffffffff#" .. place)
end

local function Tooltip()
  GameTooltip:SetOwner(button, "ANCHOR_LEFT")
  GameTooltip:AddLine("ShaguDPS")
  OwnLine(data.damage, "DPS")
  OwnLine(data.heal, "HPS")
  GameTooltip:AddDoubleLine("|cffffffffClick", "|cffaaaaaaShow or hide the windows")
  GameTooltip:AddDoubleLine("|cffffffffRight-Click", "|cffaaaaaaSettings")
  GameTooltip:AddDoubleLine("|cffffffffDrag", "|cffaaaaaaMove this button")
  GameTooltip:Show()
end

button:SetScript("OnEnter", Tooltip)
button:SetScript("OnLeave", function() GameTooltip:Hide() end)
button:SetScript("OnClick", function()
  if arg1 == "RightButton" then
    if settings:IsShown() then settings:Hide() else settings:Show() end
  else
    window.Toggle()
  end
end)
button:SetScript("OnDragStart", function()
  GameTooltip:Hide()
  button:SetScript("OnUpdate", Follow)
end)
button:SetScript("OnDragStop", function() button:SetScript("OnUpdate", nil) end)
button:SetScript("OnHide", function() button:SetScript("OnUpdate", nil) end)

-- once the saved settings and the other addons are loaded
button:RegisterEvent("PLAYER_ENTERING_WORLD")
button:SetScript("OnEvent", button.Update)
