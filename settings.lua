if ShaguDPS_Classic then setfenv(1, ShaguDPS_Classic) end   -- 1.14.2, see Classic.lua
-- load public variables into local
local settings = ShaguDPS.settings
local window = ShaguDPS.window
local parser = ShaguDPS.parser
local skin = ShaguDPS.skin

local config = ShaguDPS.config
local textures = ShaguDPS.textures

-- default backdrops (flat theme)
local backdrop = {
  bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
  edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  tile = true, tileSize = 16, edgeSize = 8,
  insets = { left = 2, right = 2, top = 2, bottom = 2 }
}

local backdrop_window = {
  bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
  tile = true, tileSize = 16, edgeSize = 16,
  insets = { left = 3, right = 3, top = 3, bottom = 3 }
}

local backdrop_border = {
  edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  tile = true, tileSize = 16, edgeSize = 16,
  insets = { left = 3, right = 3, top = 3, bottom = 3 }
}

-- labels of the selectors that aren't plain numbers or textures
local labels = {
  source = CLASSIC_CLIENT and { "Auto", "Combat Log" } or { "Auto", "ClassicAPI", "Nampower", "Chat Log" },
  time_mode = { [0] = "Active Time", [1] = "Fight Duration" },
  theme = { [0] = "Flat", [1] = "Classic", [2] = "Thin Border" },
}

-- 1.14.2 has a detailed combat log of its own
local needs = CLASSIC_CLIENT and "" or " Needs ClassicAPI."

local function p(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00Shagu|cffffffffDPS:|cffffddcc " .. msg)
end

-- name of the data source in use
local function ActiveSource()
  local name = parser.active_source
  return name and parser.source_labels[name] or "none"
end

-- why the selected source isn't the one in use, if it isn't
local function SourceProblem()
  if not parser.unavailable then return end
  return parser.source_labels[parser.unavailable] .. ": " .. (parser.unavailable_reason or "not available")
end

-- things that need more than a window refresh when they change
local function OnConfigChanged(entry)
  if entry == "source" then
    parser:SelectSource()
    if settings.status then settings.status:Update() end
    local problem = SourceProblem()
    if problem then
      p("|cffff6060" .. problem .. "|cffffddcc, using " .. ActiveSource() .. " instead.")
    else
      p("Data source: " .. ActiveSource())
    end
  elseif entry == "theme" then
    StaticPopup_Show("SHAGUDPS_RELOAD")
  elseif entry == "font_size" then
    -- the bars grow when the text no longer fits
    config.height = math.max(config.height, config.font_size + 3 + config.spacing)
    skin.UpdateTexts()
    window.Refresh(true)
    if settings.sliders then settings.sliders.font_size:SetValue(config.font_size) end
    if settings.selectors then settings.selectors.height:change() end
  elseif entry == "minimap" then
    ShaguDPS.minimap.Update()
  elseif entry == "lock" then
    window.LockAll(config.lock)
  elseif entry == "view_threat" or entry == "threat_warning" then
    ShaguDPS.threat:Update()
  elseif entry == "threat_sound" or entry == "threat_flash" then
    -- play it once when it is turned on
    ShaguDPS.threat:Alert(entry == "threat_sound" and config[entry], entry == "threat_flash" and config[entry])
  elseif parser.views[entry] or entry == "absorbs" or entry == "threat_pets" then
    parser:UpdateViews()
  elseif entry == "saved_fights" or entry == "saved_wipes" then
    ShaguDPS.fights:Trim()
    if settings.sliders then settings.sliders[entry]:SetValue(config[entry]) end
  end
end

-- row layout
local ROW = 20

local function RowY(self)
  return -self.top - (self.entries - 1) * ROW
end

-- A number to type in. Enter or a click elsewhere keeps it, Escape puts the old one
-- back, and a number outside the limits becomes the nearest one that is allowed.
local limits = { height = { 1, 99 }, spacing = { 0, 20 } }
local function CreateNumber(parent, minimum, maximum, get, set)
  local box = CreateFrame("EditBox", nil, parent)
  box:SetAutoFocus(false)
  box:SetNumeric(true)
  box:SetMaxLetters(3)
  box:SetWidth(28)
  box:SetHeight(16)
  box:SetJustifyH("CENTER")
  skin.Text(box, 10)
  box:SetTextColor(1, 1, 1, 1)

  local typing
  box:SetScript("OnEditFocusGained", function()
    typing = true
    box:SetTextColor(1, .82, 0, 1)
    box:HighlightText()
  end)
  box:SetScript("OnEditFocusLost", function()
    local value = typing and tonumber(box:GetText())
    typing = nil
    box:SetTextColor(1, 1, 1, 1)
    box:HighlightText(0, 0)
    if value then set(math.max(minimum, math.min(maximum, math.floor(value)))) end
    box:SetText(get())
  end)
  box:SetScript("OnEnterPressed", function() box:ClearFocus() end)
  box:SetScript("OnTabPressed", function() box:ClearFocus() end)
  box:SetScript("OnEscapePressed", function()
    typing = nil
    box:ClearFocus()
  end)
  box:SetScript("OnHide", function() box:ClearFocus() end)
  return box
end

local function CreateSelector(self, values, entry)
  local classic = ShaguDPS.classic
  local input = CreateFrame("Frame", nil, self)
  input.values = values
  input.entry = entry
  settings.selectors = settings.selectors or {}
  settings.selectors[entry] = input

  input:Hide()
  input:SetHeight(18)
  input:SetWidth(values and 176 or classic and 66 or 54)
  input:SetPoint("TOPRIGHT", self, "TOPRIGHT", classic and -16 or -8, RowY(self) - 1)
  input:SetScript("OnShow", function() input:change() end)

  if not classic then
    input:SetBackdrop(backdrop)
    input:SetBackdropColor(.2,.2,.2,1)
    input:SetBackdropBorderColor(.4,.4,.4,1)
  end

  input.texture = input:CreateTexture(nil, "ARTWORK")
  input.texture:SetPoint("TOPLEFT", input, "TOPLEFT", classic and 18 or 13, -3)
  input.texture:SetPoint("BOTTOMRIGHT", input, "BOTTOMRIGHT", classic and -18 or -13, 3)
  input.texture:SetVertexColor(.8, .4, .2)

  local low, high = limits[entry] and limits[entry][1], limits[entry] and limits[entry][2]
  if values then
    input.caption = input:CreateFontString(nil, "OVERLAY", "GameFontWhite")
    input.caption:SetPoint("TOPLEFT", input, "TOPLEFT", classic and 18 or 13, 0)
    input.caption:SetPoint("BOTTOMRIGHT", input, "BOTTOMRIGHT", classic and -18 or -13, 0)
    if classic then skin.Font(input.caption, 10) else skin.Text(input.caption, 10) end
    input.caption:SetText("Select")
  else
    input.caption = CreateNumber(input, low, high, function() return config[entry] end, function(value)
      if value == config[entry] then return end
      config[entry] = value
      input:change()
      OnConfigChanged(entry)
    end)
    input.caption:SetPoint("CENTER", input, "CENTER", 0, 0)
  end

  local function Arrow(dir)
    local button = CreateFrame("Button", nil, input)
    button:SetPoint(dir < 0 and "LEFT" or "RIGHT", input, dir < 0 and "LEFT" or "RIGHT", dir < 0 and 1 or -1, 0)

    if classic then
      -- the stock spellbook page arrows
      local file = dir < 0 and "PrevPage" or "NextPage"
      button:SetWidth(18)
      button:SetHeight(18)
      button:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. file .. "-Up")
      button:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. file .. "-Down")
      button:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. file .. "-Disabled")
      button:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    else
      button:SetWidth(12)
      button:SetHeight(16)
      button:SetBackdrop(backdrop)
      button:SetBackdropColor(.2,.2,.2,1)
      button:SetBackdropBorderColor(.4,.4,.4,1)
      button:SetScript("OnEnter", function() this:SetBackdropBorderColor(1.0, 0.8, 0.0, 1) end)
      button:SetScript("OnLeave", function() this:SetBackdropBorderColor(0.4, 0.4, 0.4, 1) end)
      button.caption = button:CreateFontString(nil, "OVERLAY", "GameFontWhite")
      skin.Text(button.caption, 10)
      button.caption:SetText(dir < 0 and "<" or ">")
      skin.Center(button.caption)
    end

    button:SetScript("OnClick", function() input:change(dir) end)
    return button
  end

  input.left = Arrow(-1)
  input.right = Arrow(1)

  local function SetEnabled(button, enabled)
    if classic then
      if enabled then button:Enable() else button:Disable() end
    else
      button:SetAlpha(enabled and 1 or .25)
    end
  end

  input.change = function(self, mod)
    local value = config[self.entry] or 1

    local function Allowed(number)
      if self.values then return self.values[number] end
      return number >= low and number <= high
    end
    if mod and Allowed(value + mod) then
      config[self.entry] = math.ceil(value + mod)
    end

    local current = config[self.entry]
    if self.values and self.values[current] then
      local _, _, clean = string.find(self.values[current], ".+\\(.+)")
      self.caption:SetText(clean or self.values[current])
    else
      self.caption:SetText(current)
    end

    SetEnabled(self.right, Allowed(current + 1))
    SetEnabled(self.left, Allowed(current - 1))

    if self.entry == "texture" then
      local texture = textures[current]
      if texture then
        self.texture:SetTexture(texture)
      else
        self.texture:SetTexture()
      end
    end

    if self.entry == "threat_self" then
      local color = ShaguDPS.own_colors[current]
      self.texture:SetTexture(color and "Interface\\BUTTONS\\WHITE8X8" or nil)
      if color then self.texture:SetVertexColor(color[1], color[2], color[3]) end
    end

    window.Refresh(true)
    if mod then OnConfigChanged(self.entry) end
  end

  return input
end

-- describe a setting while the mouse is over its name or its control
local function AddTooltip(control, label, title, text)
  local function Show()
    GameTooltip:SetOwner(control, "ANCHOR_RIGHT")
    GameTooltip:AddLine(title)
    GameTooltip:AddLine(text, 1, 1, 1, 1)
    GameTooltip:Show()
  end
  local function Hide() GameTooltip:Hide() end

  local area = CreateFrame("Frame", nil, control:GetParent())
  area:SetAllPoints(label)
  area:EnableMouse(true)
  -- the names still drag the window
  area:RegisterForDrag("LeftButton")
  area:SetScript("OnDragStart", function() settings:StartMoving() end)
  area:SetScript("OnDragStop", function() settings:StopMovingOrSizing() end)
  area:SetScript("OnEnter", Show)
  area:SetScript("OnLeave", Hide)
  control:SetScript("OnEnter", Show)
  control:SetScript("OnLeave", Hide)
  control.label = area
end

-- A slider for whole numbers from "minimum" (or 0) to "maximum". The setting changes
-- when the mouse is released, so passing over a low number while dragging does
-- nothing. With "live" it changes right away.
local function CreateSlider(self, title, entry, maximum, tooltip, minimum, live)
  local label = self:CreateConfig(title, entry)
  local classic = ShaguDPS.classic
  local slider = CreateFrame("Slider", nil, self)
  slider:SetOrientation("HORIZONTAL")
  slider:SetPoint("TOPRIGHT", self, "TOPRIGHT", classic and -18 or ShaguDPS.pixel and -8 or -10, RowY(self) - (ShaguDPS.pixel and 4 or 2))
  slider:SetWidth(140)
  slider:SetHeight(16)
  slider:EnableMouse(true)
  slider:SetBackdrop(ShaguDPS.pixel and backdrop or {
    bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
    edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
    tile = true, tileSize = 8, edgeSize = 8,
    insets = { left = 3, right = 3, top = 6, bottom = 6 }
  })
  if ShaguDPS.pixel then
    slider:SetHeight(12)
    slider:SetBackdropColor(.1, .1, .1, 1)
    slider:SetBackdropBorderColor(.4, .4, .4, 1)
    slider:SetThumbTexture("Interface\\BUTTONS\\WHITE8X8")
    local thumb = slider:GetThumbTexture()
    thumb:SetWidth(8)
    thumb:SetHeight(10)
    thumb:SetVertexColor(1, .8, 0, 1)
  else
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
  end
  slider:SetMinMaxValues(minimum or 0, maximum)
  slider:SetValueStep(1)

  local Apply
  slider.caption = CreateNumber(self, minimum or 0, maximum, function() return config[entry] end, function(value)
    slider:SetValue(value)
    Apply()
  end)
  slider.caption:SetPoint("RIGHT", slider, "LEFT", -6, 0)
  slider.caption:SetBackdrop(backdrop)
  slider.caption:SetBackdropColor(.1, .1, .1, 1)
  slider.caption:SetBackdropBorderColor(.4, .4, .4, 1)

  local function Load()
    slider:SetValue(config[entry])
    slider.caption:SetText(config[entry])
  end

  Apply = function()
    local value = math.floor(slider:GetValue() + .5)
    if value == config[entry] then return end
    config[entry] = value
    OnConfigChanged(entry)
    window.Refresh(true)
  end

  slider:SetScript("OnValueChanged", function()
    slider.caption:SetText(math.floor(slider:GetValue() + .5))
    if live and slider.ready then Apply() end
  end)
  slider:SetScript("OnShow", Load)
  slider:SetScript("OnMouseUp", Apply)
  slider:SetScript("OnHide", Apply)
  AddTooltip(slider, label, title, tooltip)
  Load()
  slider.ready = true

  settings.sliders = settings.sliders or {}
  settings.sliders[entry] = slider
end

local function CreateConfig(self, caption, entry, check, tooltip)
  local classic = ShaguDPS.classic
  self.entries = self.entries and self.entries + 1 or 1
  local y = RowY(self)

  local text = self:CreateFontString(nil, "OVERLAY", "GameFontWhite")
  text:SetPoint("TOPLEFT", self, "TOPLEFT", classic and 20 or 10, y)
  text:SetWidth(190)
  text:SetHeight(ROW)
  text:SetJustifyH("LEFT")
  text:SetText(caption)

  if classic then
    skin.Font(text, 10)
    text:SetTextColor(1, 1, 1)
  else
    skin.Text(text, 10, "THINOUTLINE")
  end

  if check == "header" then
    text:SetPoint("TOPLEFT", self, "TOPLEFT", classic and 16 or 8, y - 3)

    if classic then
      -- "Header ———" in gold, the rule trailing the text
      skin.Font(text, 11)
      text:SetTextColor(1, .82, 0)
      text:SetWidth(text:GetStringWidth() + 2)

      local rule = skin.TrailingRule(self)
      rule:SetPoint("LEFT", text, "RIGHT", 6, 0)
      rule:SetPoint("RIGHT", self, "TOPRIGHT", -18, y - 3 - ROW / 2)
    else
      skin.Text(text, 11, "OUTLINE")
      text:SetTextColor(1, .8, 0)
    end
  elseif check == "status" then
    -- read-only line below the setting it belongs to
    text:SetPoint("TOPLEFT", self, "TOPLEFT", classic and 28 or 18, y + 4)
    text:SetWidth(classic and 280 or 270)
    text:SetTextColor(.6, .6, .6)
    text.Update = function(self)
      if parser.unavailable then
        -- the selected source can't be used: say why
        self:SetText("|cffff6060" .. parser.source_labels[parser.unavailable] .. " unavailable|r, using |cffffffff" .. ActiveSource())
      else
        self:SetText("Active: |cffffffff" .. ActiveSource())
      end
    end
    text:Update()
    return text
  elseif check == "boolean" then
    local input
    if ShaguDPS.pixel then
      input = CreateFrame("CheckButton", nil, self)
      input:SetBackdrop(backdrop)
      input:SetBackdropColor(.1, .1, .1, 1)
      input:SetBackdropBorderColor(.4, .4, .4, 1)
      input:SetCheckedTexture("Interface\\BUTTONS\\WHITE8X8")
      local mark = input:GetCheckedTexture()
      mark:SetVertexColor(1, .8, 0, 1)
      mark:ClearAllPoints()
      mark:SetPoint("TOPLEFT", input, "TOPLEFT", 3, -3)
      mark:SetPoint("BOTTOMRIGHT", input, "BOTTOMRIGHT", -3, 3)
    else
      input = CreateFrame("CheckButton", nil, self, "OptionsCheckButtonTemplate")
    end
    input:Hide()
    local size = classic and 22 or ShaguDPS.pixel and 14 or 18
    input:SetHeight(size)
    input:SetWidth(size)
    input:SetPoint("TOPRIGHT", self, "TOPRIGHT", classic and -16 or -8, classic and y + 1 or ShaguDPS.pixel and y - 3 or y - 1)
    input:SetScript("OnShow", function()
      this:SetChecked(config[entry] == 1)
    end)

    input:SetScript("OnClick", function()
      config[entry] = this:GetChecked() and 1 or 0
      OnConfigChanged(entry)
      window.Refresh(true)
    end)

    settings.checks = settings.checks or {}
    settings.checks[entry] = input
    if tooltip then AddTooltip(input, text, caption, tooltip) end

    input:Show()
  elseif check == "number" then
    self:CreateSelector(nil, entry):Show()
  elseif type(check) == "table" then
    self:CreateSelector(check, entry):Show()
  end

  return text
end

-- sample rows in every window, to see the looks without a fight
local function ToggleTest()
  ShaguDPS.testMode = not ShaguDPS.testMode
  for i = 1, 10 do
    if window[i] then window[i].scroll = 0 end
  end
  window.Refresh(true)
  if settings.btnTest then settings.btnTest:Update() end
end

-- text button in the style of the theme, for the tabs and the test button
local function CreateButton(parent, caption, width)
  local button = CreateFrame("Button", nil, parent)
  button:SetWidth(width)
  button:SetHeight(20)
  button.caption = button:CreateFontString(nil, "OVERLAY", "GameFontWhite")
  skin.Text(button.caption, 10)
  skin.Center(button.caption)
  button.caption:SetText(caption)

  if ShaguDPS.classic then
    skin.Font(button.caption, 11)
    button:SetBackdrop(skin.backdrop_panel)
  else
    button:SetBackdrop(backdrop)
  end

  -- a chosen button is lighter, with a gold name
  button.Paint = function(self, chosen, hover)
    local shade = chosen and .25 or .1
    self:SetBackdropColor(shade, shade, shade, 1)
    self:SetBackdropBorderColor(hover and 1 or .4, hover and .8 or .4, hover and 0 or .4, 1)
    self.caption:SetTextColor(1, chosen and .82 or 1, chosen and 0 or 1, 1)
    self.chosen = chosen
  end
  button:SetScript("OnEnter", function() this:Paint(this.chosen, true) end)
  button:SetScript("OnLeave", function() this:Paint(this.chosen) end)
  button:Paint()
  return button
end

local TABS = 28   -- height of the tab row
local FOOTER = 32 -- height of the row with the test button

local function ShowTab(name)
  for _, tab in ipairs(settings.tabs) do
    tab.button:Paint(tab.name == name)
    if tab.name == name then tab:Show() else tab:Hide() end
  end
end

-- a page with its own rows; all of them are built at once
local function CreateTab(name)
  local page = CreateFrame("Frame", nil, settings)
  page.name = name
  page:SetAllPoints(settings)
  page:SetFrameLevel(settings:GetFrameLevel() + 1)
  page.CreateConfig = CreateConfig
  page.CreateSelector = CreateSelector
  page.top = settings.top + TABS
  page.entries = 0
  table.insert(settings.tabs, page)
  page.button = CreateButton(settings, name, 60)
  page.button:SetFrameLevel(settings:GetFrameLevel() + 3)
  page.button:SetScript("OnClick", function() ShowTab(name) end)
  return page
end

-- the settings window is built the first time it opens, when the theme is known
local function Build()
  local classic, pixel = ShaguDPS.classic, ShaguDPS.pixel
  settings.top = classic and 34 or 26
  settings.tabs = {}
  if pixel then backdrop = skin.backdrop_pixel end

  -- a solid floor, so the text stays readable over the game; the thin border
  -- theme has a solid background of its own
  if not pixel then
    local inset = classic and 11 or 3
    settings.floor = settings:CreateTexture(nil, "BACKGROUND")
    settings.floor:SetTexture("Interface\\BUTTONS\\WHITE8X8")
    settings.floor:SetVertexColor(.06, .06, .06, 1)
    settings.floor:SetPoint("TOPLEFT", settings, "TOPLEFT", inset, -inset)
    settings.floor:SetPoint("BOTTOMRIGHT", settings, "BOTTOMRIGHT", -inset, inset)
  end

  if classic then
    settings:SetBackdrop(skin.backdrop_dialog)
    skin.HeaderPlate(settings, "ShaguDPS")

    local close = CreateFrame("Button", nil, settings, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", settings, "TOPRIGHT", -5, -5)
    close:SetScript("OnClick", function() settings:Hide() end)
  else
    if pixel then
      skin.Box(settings, 1, .2)
    else
      -- window background
      settings:SetBackdrop(backdrop_window)
      settings:SetBackdropColor(.5,.5,.5,.9)

      -- window border
      settings.border = CreateFrame("Frame", nil, settings)
      settings.border:ClearAllPoints()
      settings.border:SetPoint("TOPLEFT", settings, "TOPLEFT", -1,1)
      settings.border:SetPoint("BOTTOMRIGHT", settings, "BOTTOMRIGHT", 1,-1)
      settings.border:SetFrameLevel(100)
      settings.border:SetBackdrop(backdrop_border)
      settings.border:SetBackdropBorderColor(.7,.7,.7,1)
    end

    settings.title = settings:CreateTexture(nil, "ARTWORK")
    settings.title:SetTexture(0,0,0,.6)
    settings.title:SetHeight(20)
    settings.title:SetPoint("TOPLEFT", 2, -2)
    settings.title:SetPoint("TOPRIGHT", -2, -2)

    settings.caption = settings:CreateFontString(nil, "OVERLAY", "GameFontWhite")
    skin.Text(settings.caption, 10, "OUTLINE")
    settings.caption:SetText("|cffffcc00Shagu|cffffffffDPS")
    settings.caption:SetAllPoints(settings.title)

    settings.btnClose = CreateFrame("Button", nil, settings)
    settings.btnClose:SetPoint("RIGHT", settings.title, "RIGHT", -4, 0)
    settings.btnClose:SetHeight(pixel and 14 or 16)
    settings.btnClose:SetWidth(pixel and 14 or 16)
    settings.btnClose:SetFrameLevel(settings:GetFrameLevel() + 3)
    settings.btnClose:SetBackdrop(backdrop)
    settings.btnClose:SetBackdropColor(.2,.2,.2,1)
    settings.btnClose:SetBackdropBorderColor(.4,.4,.4,1)

    settings.btnClose.caption = settings.btnClose:CreateFontString(nil, "OVERLAY", "GameFontWhite")
    settings.btnClose.caption:SetFont(STANDARD_TEXT_FONT, pixel and 11 or 14)
    settings.btnClose.caption:SetText("x")
    skin.Center(settings.btnClose.caption)
    settings.btnClose:SetScript("OnEnter", function() this:SetBackdropBorderColor(1.0, 0.8, 0.0, 1) end)
    settings.btnClose:SetScript("OnLeave", function() this:SetBackdropBorderColor(0.4, 0.4, 0.4, 1) end)
    settings.btnClose:SetScript("OnClick", function() settings:Hide() end)
  end

  local modes = CreateTab("Modes")
  modes:CreateConfig("Extra Modes", nil, "header")
  modes:CreateConfig("Threat", "view_threat", "boolean",
    "The threat list of your target, and how close each player is to pulling it. Works in a group, on elites and bosses.")
  modes:CreateConfig("Dispels", "view_dispels", "boolean",
    "How many debuffs and other auras each player removed, or had removed from them.")
  modes:CreateConfig("Damage Taken", "view_taken", "boolean",
    "The damage each player took, by enemy and spell." .. needs)
  modes:CreateConfig("Damage by Target", "view_targets", "boolean",
    "The damage done to each enemy, by player." .. needs)
  modes:CreateConfig("Interrupts", "view_interrupts", "boolean",
    "How many casts each player interrupted, and which spells." .. needs)
  modes:CreateConfig("Deaths", "view_deaths", "boolean",
    "Who died, and the last hits and heals before it." .. (CLASSIC_CLIENT and "" or " Without ClassicAPI it only counts the deaths."))
  modes:CreateConfig("Crowd Control", "view_cc", "boolean",
    "Stuns, sheep, roots and the like on enemies: who did it and for how long, or whose hits broke it." .. needs)
  modes:CreateConfig("Threat Options", nil, "header")
  modes:CreateConfig("Your Own Bar", "threat_self", { [0] = "Class Color", "Neon Pink", "Neon Green", "Neon Cyan", "Neon Yellow" },
    "A neon color for yourself on the threat list, so one glance is enough to find your bar.")
  modes:CreateConfig("Show Pets", "threat_pets", "boolean",
    "Every pet of the group gets its own bar on the threat list, with its owner behind the name. A ~ marks an estimate, for when the server doesn't list the pet.")
  modes:CreateConfig("Show Players Outside Group", "threat_outsiders", "boolean",
    "Lists everyone who has threat on your target, like the server sends it. Turn it off to see only your group and whoever has aggro.")
  modes:CreateConfig("Near-Pull Warning", "threat_warning", { [0] = "Off", "80%", "85%", "90%", "95%", "100%" })
  modes:CreateConfig("Warning Sound", "threat_sound", "boolean",
    "Plays a sound with the Near-Pull Warning, which must be on.")
  modes:CreateConfig("Screen Flash", "threat_flash", "boolean",
    "Flashes the screen edges red with the Near-Pull Warning, which must be on.")

  local bars = CreateTab("Bars")
  bars:CreateConfig("Bar Texture", "texture", ShaguDPS.texture_names)
  CreateSlider(bars, "Text Size", "font_size", 20,
    "Drag the slider or click the number to type one. Titles, menus and these settings follow it a little. The bars grow with large text, and a narrow window leaves out numbers to keep the names readable.", 8, true)
  bars:CreateConfig("Bar Height", "height", "number")
  bars:CreateConfig("Bar Spacing", "spacing", "number")
  bars:CreateConfig("Always Show Yourself", "show_self", "boolean",
    "When you rank below the last row, that row shows you, with your own place.")
  bars:CreateConfig("Show Class Icons", "class_icons", "boolean")
  bars:CreateConfig("Show DPS / HPS", "show_dps", "boolean",
    "The number per second on each bar. Chat reports always include it.")
  bars:CreateConfig("Show TPS", "show_tps", "boolean",
    "Threat per second on each bar, and the threat you have left on the Pull Aggro line.")
  bars:CreateConfig("Show Percentage", "show_percent", "boolean",
    "The percentage on each bar. Chat reports always include it.")
  bars:CreateConfig("Pastel Colors", "pastel", "boolean")
  bars:CreateConfig("Smooth Damage / Heal Bars", "smooth_bars", "boolean")
  bars:CreateConfig("Smooth Threat Bars", "smooth_threat", "boolean")

  local windows = CreateTab("Windows")
  windows:CreateConfig("Theme", "theme", labels.theme)
  windows:CreateConfig("Show Backdrops", "backdrop", "boolean",
    "The background and border of the windows, and the strip behind their title.")
  windows:CreateConfig("Snap Windows", "snap", "boolean",
    "Drop a window next to another one to dock it. It takes over that window's size, and from then on they move and resize together. Drag a docked window to pull it loose. Hold Shift while dropping to place it freely.")
  windows:CreateConfig("Lock All Windows", "lock", "boolean",
    "Prevents moving and resizing. The lock icon of a window locks only that window.")

  windows:CreateConfig("Minimap Button", "minimap", "boolean",
    "Click it to show or hide the windows, right-click it for the settings.")
  windows:CreateConfig("Hide Out Of Combat", "hide_combat", "boolean",
    "Hides the windows 10 seconds after a fight. Inside a dungeon, raid or battleground they always stay. They also stay while the mouse is on one of them. Click the minimap button or type /sdps toggle to bring them back until the next fight.")
  windows:CreateConfig("Show Windows", "show_in", { [0] = "Always", "In a Group", "In a Raid", "In an Instance" },
    "Hides the windows everywhere else. A raid is also a group, and an instance is a dungeon, a raid or a battleground. The addon keeps counting. Click the minimap button or type /sdps toggle to bring them back.")

  local general = CreateTab("Data")
  general:CreateConfig("Data Source", "source", labels.source)
  settings.status = general:CreateConfig(nil, nil, "status")
  general:CreateConfig("Per Second Time", "time_mode", labels.time_mode)
  general:CreateConfig("Track All Nearby Units", "track_all_units", "boolean",
    "Also counts damage and healing of players outside your group.")
  general:CreateConfig("Merge Pets With Owner", "merge_pets", "boolean")
  general:CreateConfig("Count Absorbs As Healing", "absorbs", "boolean",
    "Damage that Power Word: Shield and other shields absorb counts for whoever cast the shield. With several shields on one player it can be an estimate; hover over a bar to see how much." .. needs)
  general:CreateConfig("Offer Reset On Joining", "ask_reset", "boolean",
    "Asks if you want to start with empty data when you join a group. Saved boss fights stay.")
  CreateSlider(general, "Saved Fights", "saved_fights", 20,
    "How many boss kills to keep. More fights use more memory. Lowering this deletes the oldest ones.")
  CreateSlider(general, "Saved Wipes", "saved_wipes", 20,
    "How many boss wipes to keep. More fights use more memory. Lowering this deletes the oldest ones.")

  -- the tabs fill the width, and the longest page sets the height
  local width, side, rows = classic and 404 or 380, classic and 18 or 8, 0
  local count = table.getn(settings.tabs)
  local each = (width - side * 2 - (count - 1) * 4) / count
  for i, tab in ipairs(settings.tabs) do
    rows = math.max(rows, tab.entries)
    tab.button:SetWidth(each)
    tab.button:SetPoint("TOPLEFT", settings, "TOPLEFT", side + (i - 1) * (each + 4), -settings.top + 2)
  end
  settings:SetWidth(width)
  settings:SetHeight(settings.top + TABS + rows * ROW + FOOTER + (classic and 14 or 6))

  settings.btnTest = CreateButton(settings, "", 150)
  settings.btnTest:SetFrameLevel(settings:GetFrameLevel() + 3)
  settings.btnTest:SetPoint("BOTTOM", settings, "BOTTOM", 0, classic and 18 or 8)
  settings.btnTest.Update = function(self)
    self.caption:SetText(ShaguDPS.testMode and "Hide Test Bars" or "Show Test Bars")
    self:Paint(ShaguDPS.testMode)
  end
  settings.btnTest:SetScript("OnClick", ToggleTest)
  settings.btnTest:Update()

  ShowTab("Modes")
end

-- Load settings on Login
settings:RegisterEvent("PLAYER_ENTERING_WORLD")
settings:SetScript("OnEvent", function()
  if not this.loaded then
    this.loaded = true

    if ShaguDPS_Config then
      -- the text size came from the bar height before
      if not ShaguDPS_Config.font_size then
        local height = ShaguDPS_Config.height or config.height
        config.font_size = math.max(8, math.min(13, height - 4 + (CLASSIC_CLIENT and 1 or 0)))
      end
      ShaguDPS_Config.threat_group = nil -- of a test version
      for k, v in pairs(ShaguDPS_Config) do
        config[k] = v
      end
    end

    ShaguDPS_Config = config

    -- one lock for all windows became a lock for each window
    for i = 1, 10 do
      if config[i] and config[i].locked == nil then config[i].locked = config.lock end
    end
    window.SyncLocks()
    window.MatchSizes()

    -- the theme is fixed for the session; skin the frames built so far
    ShaguDPS.classic = config.theme == 1
    ShaguDPS.pixel = config.theme == 2
    window.ApplyTheme()
    skin.UpdateTexts()
  end

  parser:SelectSource()
  parser:UpdateViews()
  ShaguDPS.fights:Trim()
  if settings.status then settings.status:Update() end
  window.Refresh(true)
end)

settings:Hide()
settings:SetPoint("CENTER", UIParent, "CENTER", 0, 32)
settings:SetWidth(252)
settings:SetHeight(300)
settings:SetMovable(true)
settings:EnableMouse(true)
settings:SetClampedToScreen(true)
settings:RegisterForDrag("LeftButton")
settings:SetScript("OnDragStart", function() this:StartMoving() end)
settings:SetScript("OnDragStop", function() this:StopMovingOrSizing() end)
settings:SetFrameStrata("DIALOG")
settings:SetScript("OnShow", function()
  if not this.built then
    this.built = true
    Build()
  end
  -- ShaguTweaks owns its palette and texture exclusions. Recolor only when
  -- opening, after lazy-built controls exist; no polling or hard dependency.
  if ShaguTweaks and type(ShaguTweaks.DarkenFrame) == "function" then
    ShaguTweaks.DarkenFrame(this)
  end
end)

-- close with escape
setglobal("ShaguDPSSettings", settings)
table.insert(UISpecialFrames, "ShaguDPSSettings")

-- Profiling is opt-in. Take only two snapshots; never reset global counters.
local perfFrame
local function MeasurePerformance()
  local function out(text) DEFAULT_CHAT_FRAME:AddMessage("ShaguDPS performance: " .. text) end
  local memory = UpdateAddOnMemoryUsage and GetAddOnMemoryUsage
  local cpu = UpdateAddOnCPUUsage and GetAddOnCPUUsage
  if not memory and not cpu then
    out("This build has no addon profiling APIs. A newer ClassicAPI build is required.")
    return
  end
  local enabled = false
  if cpu and GetCVar then
    local ok, value = pcall(GetCVar, "scriptProfile")
    enabled = ok and tonumber(value) == 1
  end
  if not enabled then
    out("CPU profiling is off. For CPU results use /console scriptProfile 1, then /reload. Turn it off and reload after testing; profiling adds overhead.")
  end
  local initialMemory, initialCPU
  if memory then UpdateAddOnMemoryUsage(); initialMemory = GetAddOnMemoryUsage("ShaguDPS") end
  if enabled then UpdateAddOnCPUUsage(); initialCPU = GetAddOnCPUUsage("ShaguDPS") end
  local start = GetTime()
  perfFrame = perfFrame or CreateFrame("Frame")
  perfFrame:SetScript("OnUpdate", function()
    local elapsed = GetTime() - start
    if elapsed < 10 then return end
    perfFrame:SetScript("OnUpdate", nil)
    if memory then
      UpdateAddOnMemoryUsage()
      local current = GetAddOnMemoryUsage("ShaguDPS")
      out(string.format("Memory: %.1f KB (%+.1f KB over %.1fs; garbage collection affects this).", current, current - initialMemory, elapsed))
    end
    if enabled then
      UpdateAddOnCPUUsage()
      local delta = GetAddOnCPUUsage("ShaguDPS") - initialCPU
      if delta < 0 then
        out("CPU counters were reset during measurement; run /sdps perf again.")
      else
        out(string.format("CPU: %.2f ms over %.1fs (%.2f ms/s).", delta, elapsed, delta / elapsed))
      end
    end
  end)
  out("Measuring for 10 seconds. Play normally during the sample.")
end

-- Provide Slash Commands
SLASH_SHAGUMETER1, SLASH_SHAGUMETER2, SLASH_SHAGUMETER3 = "/shagudps", "/sdps", "/sd"
SlashCmdList["SHAGUMETER"] = function(msg, editbox)
  local function out(msg)
    DEFAULT_CHAT_FRAME:AddMessage(msg)
  end

  if (msg == "" or msg == nil) then
    out("|cffffcc00Shagu|cffffffffDPS: |cffaaaaaa(data source: " .. ActiveSource() .. ")")
    out("  /sdps perf |cffcccccc- Measure addon CPU/memory for 10 seconds")
    out("  /sdps config |cffcccccc- Open the settings")
    out("  /sdps visible " .. config.visible .. " |cffcccccc- Show main window")
    out("  /sdps height " .. config.height .. " |cffcccccc- Bar height")
    out("  /sdps textsize " .. config.font_size .. " |cffcccccc- Text size (8 to 20)")
    out("  /sdps spacing " .. config.spacing .. " |cffcccccc- Bar spacing")
    out("  /sdps trackall " .. config.track_all_units .. " |cffcccccc- Track all nearby units")
    out("  /sdps mergepet " .. config.merge_pets .. " |cffcccccc- Merge pets into owner data")
    out("  /sdps source " .. config.source .. " |cffcccccc- Data source (1 auto, 2 ClassicAPI, 3 Nampower, 4 chat log)")
    out("  /sdps time " .. config.time_mode .. " |cffcccccc- Per second time (0 active time, 1 fight duration)")
    out("  /sdps fights " .. config.saved_fights .. " |cffcccccc- Boss kills to keep (0 to 20)")
    out("  /sdps wipes " .. config.saved_wipes .. " |cffcccccc- Boss wipes to keep (0 to 20)")
    out("  /sdps threat " .. config.view_threat .. " |cffcccccc- Threat mode")
    out("  /sdps outsiders " .. config.threat_outsiders .. " |cffcccccc- Threat: also list players outside your group")
    out("  /sdps dispels " .. config.view_dispels .. " |cffcccccc- Dispels mode")
    out("  /sdps taken " .. config.view_taken .. " |cffcccccc- Damage Taken mode")
    out("  /sdps targets " .. config.view_targets .. " |cffcccccc- Damage by Target mode")
    out("  /sdps interrupts " .. config.view_interrupts .. " |cffcccccc- Interrupts mode")
    out("  /sdps deaths " .. config.view_deaths .. " |cffcccccc- Deaths mode")
    out("  /sdps cc " .. config.view_cc .. " |cffcccccc- Crowd Control mode")
    out("  /sdps absorbs " .. config.absorbs .. " |cffcccccc- Count absorbs as healing")
    out("  /sdps pets " .. config.threat_pets .. " |cffcccccc- Threat: show pets")
    out("  /sdps owncolor " .. config.threat_self .. " |cffcccccc- Threat: your own bar in neon pink, green, cyan or yellow (0: class color)")
    out("  /sdps self " .. config.show_self .. " |cffcccccc- Always show yourself")
    out("  /sdps minimap " .. config.minimap .. " |cffcccccc- Button on the minimap")
    out("  /sdps hide " .. config.hide_combat .. " |cffcccccc- Hide the windows out of combat")
    out("  /sdps showin " .. config.show_in .. " |cffcccccc- Show the windows 0: always, 1: in a group, 2: in a raid, 3: in an instance")
    out("  /sdps askreset " .. config.ask_reset .. " |cffcccccc- Offer a reset when you join a group")
    out("  /sdps texture " .. config.texture .. " |cffcccccc- Set the statusbar texture")
    out("  /sdps pastel " .. config.pastel .. " |cffcccccc- Use pastel colors")
    out("  /sdps dps " .. config.show_dps .. " |cffcccccc- Show DPS and HPS on the bars")
    out("  /sdps tps " .. config.show_tps .. " |cffcccccc- Show TPS on the threat bars")
    out("  /sdps percent " .. config.show_percent .. " |cffcccccc- Show percentages on the bars")
    out("  /sdps backdrop " .. config.backdrop .. " |cffcccccc- Show window backdrop and border")
    out("  /sdps theme " .. config.theme .. " |cffcccccc- Theme (0 flat, 1 classic, 2 thin border, needs a reload)")
    out("  /sdps lock " .. config.lock .. " |cffcccccc- Lock all windows")
    out("  /sdps snap " .. config.snap .. " |cffcccccc- Snap windows together")
    out("  /sdps toggle |cffcccccc- Toggle window")
    out("  /sdps test |cffcccccc- Toggle sample meter rows")
    return
  end

  local _, _, cmd, args = string.find(msg, "%s?(%w+)%s?(.*)")
  cmd = strlower(cmd or "")
  local num = tonumber(args)

  -- options: command -> config entry, min, max, caption
  local options = {
    visible  = { "visible", 0, 1, "Visible" },
    lock     = { "lock", 0, 1, "Lock all windows" },
    snap     = { "snap", 0, 1, "Snap windows" },
    trackall = { "track_all_units", 0, 1, "Track all units" },
    mergepet = { "merge_pets", 0, 1, "Merge pet" },
    pastel   = { "pastel", 0, 1, "Use pastel colors" },
    backdrop = { "backdrop", 0, 1, "Show window backdrop" },
    dps      = { "show_dps", 0, 1, "Show DPS / HPS" },
    tps      = { "show_tps", 0, 1, "Show TPS" },
    percent  = { "show_percent", 0, 1, "Show percentage" },
    time     = { "time_mode", 0, 1, "Per second time" },
    theme    = { "theme", 0, 2, "Theme" },
    source   = { "source", 1, 4, "Data source" },
    fights   = { "saved_fights", 0, 20, "Saved fights" },
    wipes    = { "saved_wipes", 0, 20, "Saved wipes" },
    threat   = { "view_threat", 0, 1, "Threat mode" },
    outsiders = { "threat_outsiders", 0, 1, "Threat: players outside the group" },
    dispels  = { "view_dispels", 0, 1, "Dispels mode" },
    taken    = { "view_taken", 0, 1, "Damage Taken mode" },
    targets  = { "view_targets", 0, 1, "Damage by Target mode" },
    interrupts = { "view_interrupts", 0, 1, "Interrupts mode" },
    deaths   = { "view_deaths", 0, 1, "Deaths mode" },
    cc       = { "view_cc", 0, 1, "Crowd Control mode" },
    absorbs  = { "absorbs", 0, 1, "Count absorbs as healing" },
    pets     = { "threat_pets", 0, 1, "Threat: pets" },
    owncolor = { "threat_self", 0, 4, "Threat: color of your own bar" },
    self     = { "show_self", 0, 1, "Always show yourself" },
    minimap  = { "minimap", 0, 1, "Minimap button" },
    hide     = { "hide_combat", 0, 1, "Hide out of combat" },
    showin   = { "show_in", 0, 3, "Show windows (0: always, 1: group, 2: raid, 3: instance)" },
    askreset = { "ask_reset", 0, 1, "Offer a reset when joining a group" },
    texture  = { "texture", 1, table.getn(textures), "Texture" },
    height   = { "height", 1, 999, "Bar height" },
    textsize = { "font_size", 8, 20, "Text size" },
    spacing  = { "spacing", 0, config.height, "Bar spacing" },
  }

  if cmd == "perf" then
    MeasurePerformance()
  elseif cmd == "threatdebug" then
    ShaguDPS.threat:Measure()
  elseif cmd == "test" then
    ToggleTest()
    p(ShaguDPS.testMode and "Test mode on" or "Test mode off")
  elseif cmd == "toggle" then
    p("Visible: " .. (window.Toggle() and 1 or 0))
  elseif cmd == "config" or cmd == "settings" then
    if settings:IsShown() then settings:Hide() else settings:Show() end
  elseif options[cmd] then
    local o = options[cmd]
    if num and num >= o[2] and num <= o[3] and math.floor(num) == num then
      config[o[1]] = num
      window.Refresh(true)
      p(o[4] .. ": " .. num)
      OnConfigChanged(o[1])
    else
      DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00Shagu|cffffffffDPS:|cffff5511 Valid Options are " .. o[2] .. "-" .. o[3])
    end
  end
end
