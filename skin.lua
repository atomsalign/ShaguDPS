if ShaguDPS_Classic then setfenv(1, ShaguDPS_Classic) end   -- 1.14.2, see Classic.lua
-- Classic theme: the stock Blizzard look. Tooltip-style panels in a neutral
-- dark fill with the silver border, gold titles, drop-shadow text instead of
-- outlines, silver rules that fade out at the ends, quest-log hover glow and
-- the marbled dialog box with the gold header plate for the settings.

local skin = {}
ShaguDPS.skin = skin

skin.colors = {
  bg     = { 0.090, 0.085, 0.090 },
  border = { 0.900, 0.850, 0.900 },
  gold   = { 1, 0.82, 0 },
  white  = { 1, 1, 1 },
  rule   = { 0.8, 0.8, 0.8, 0.6 },
}

skin.backdrop_window = {
  bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
  tile = true, tileSize = 16, edgeSize = 16,
  insets = { left = 3, right = 3, top = 3, bottom = 3 }
}

skin.backdrop_border = {
  edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  tile = true, tileSize = 16, edgeSize = 16,
  insets = { left = 3, right = 3, top = 3, bottom = 3 }
}

skin.backdrop_panel = {
  bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
  edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  tile = true, tileSize = 16, edgeSize = 16,
  insets = { left = 4, right = 4, top = 4, bottom = 4 }
}

skin.backdrop_dialog = {
  bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
  edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
  tile = true, tileSize = 32, edgeSize = 32,
  insets = { left = 11, right = 12, top = 12, bottom = 11 }
}

-- Text around the bars: titles, menus and settings. "size" is what it is with a
-- text size of 11, and it follows that setting as far as the rows allow.
local texts = {}
local function ApplyText(fs, size, flags)
  local offset = (ShaguDPS.config.font_size or 11) - 11
  fs:SetFont(STANDARD_TEXT_FONT, math.max(8, math.min(math.max(size, 13), size + offset)), flags)
end

skin.Text = function(fs, size, flags)
  local text = texts[fs]
  if not text then
    text = {}
    texts[fs] = text
  end
  text.size, text.flags = size, flags or ""
  ApplyText(fs, text.size, text.flags)
end

skin.UpdateTexts = function()
  for fs, text in pairs(texts) do ApplyText(fs, text.size, text.flags) end
end

-- The game wraps or cuts a text that has a fixed width, and then also measures the
-- cut one. So texts here get no width at all: they hang from one point, and "Clip"
-- shortens the ones that are too long for their room.
skin.Clip = function(fs, text, room)
  fs:SetText(text)
  if fs:GetStringWidth() <= room then return false end
  local last = string.len(text)
  while last > 0 do
    -- never cut a letter of several bytes in half
    local byte = string.byte(text, last)
    last = last - 1
    if byte < 128 or byte > 191 then
      fs:SetText(string.gsub(string.sub(text, 1, last), "%s+$", "") .. "...")
      if fs:GetStringWidth() <= room then return true end
    end
  end
  fs:SetText("")
  return true
end

-- the caption of a button, in its middle and on one line
skin.Center = function(fs)
  fs:ClearAllPoints()
  fs:SetPoint("CENTER", 0, 0)
end

-- another size for now, until the texts are updated again
skin.Size = function(fs, size)
  fs:SetFont(STANDARD_TEXT_FONT, size, texts[fs] and texts[fs].flags or "")
end

-- the size that skin.Text gave a text
skin.TextSize = function(fs)
  local size = texts[fs] and texts[fs].size or 10
  return math.max(8, math.min(math.max(size, 13), size + (ShaguDPS.config.font_size or 11) - 11))
end

-- stock font with the 1px drop shadow and no outline
skin.Font = function(fs, size)
  skin.Text(fs, size or 10)
  fs:SetShadowColor(0, 0, 0, 1)
  fs:SetShadowOffset(1, -1)
end

-- text on the bars, in the chosen size, but not taller than a row: outlined, except in
-- the classic theme, which has a shadow
skin.BarFont = function(fs, flags)
  fs:SetFont(STANDARD_TEXT_FONT, math.min(ShaguDPS.config.font_size, math.max(8, ShaguDPS.config.height)), flags or ShaguDPS.classic and "" or "OUTLINE")
  if ShaguDPS.classic then
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetShadowOffset(1, -1)
  end
end

-- tooltip-style panel in the neutral dark fill
skin.Panel = function(frame, alpha)
  local c = skin.colors
  frame:SetBackdrop(skin.backdrop_panel)
  frame:SetBackdropColor(c.bg[1], c.bg[2], c.bg[3], alpha or 0.95)
  frame:SetBackdropBorderColor(c.border[1], c.border[2], c.border[3], 1)
end

-- a 1px silver line that fades out toward both ends
skin.Rule = function(parent)
  local c = skin.colors.rule
  local rule = CreateFrame("Frame", nil, parent)
  rule:SetHeight(1)

  local left = rule:CreateTexture(nil, "ARTWORK")
  left:SetTexture("Interface\\Buttons\\WHITE8X8")
  left:SetPoint("TOPLEFT", rule, "TOPLEFT", 0, 0)
  left:SetPoint("BOTTOMRIGHT", rule, "BOTTOM", 0, 0)
  left:SetGradientAlpha("HORIZONTAL", c[1], c[2], c[3], 0, c[1], c[2], c[3], c[4])

  local right = rule:CreateTexture(nil, "ARTWORK")
  right:SetTexture("Interface\\Buttons\\WHITE8X8")
  right:SetPoint("TOPLEFT", rule, "TOP", 0, 0)
  right:SetPoint("BOTTOMRIGHT", rule, "BOTTOMRIGHT", 0, 0)
  right:SetGradientAlpha("HORIZONTAL", c[1], c[2], c[3], c[4], c[1], c[2], c[3], 0)

  rule.left, rule.right = left, right
  return rule
end

-- Use native stone for the default and Golden UI Classic headers.
-- Called at construction/config refresh only, never from an animation driver.
skin.MeterPalette = function(frame)
  if not frame.titleRule then return end
  local tweaks = ShaguTweaks
  local dark = tweaks and tweaks.DarkMode
  local golden = tweaks and tweaks.GoldMode and not dark
  local border = golden and tweaks.UIBorder
  local c = skin.colors.rule
  local r, g, b = c[1], c[2], c[3]
  if border then r, g, b = tonumber(border.r) or r, tonumber(border.g) or g, tonumber(border.b) or b end
  frame.titleRule.left:SetGradientAlpha("HORIZONTAL", r, g, b, 0, r, g, b, c[4])
  frame.titleRule.right:SetGradientAlpha("HORIZONTAL", r, g, b, c[4], r, g, b, 0)

  if not dark and (not golden or tweaks.UITint) and ShaguDPS.config.backdrop == 1 then
    local texture = frame.titleStone
    if not texture then
      texture = frame:CreateTexture(nil, "ARTWORK")
      texture:SetTexture("Interface\\PaperDollInfoFrame\\UI-Character-General-TopLeft")
      texture:SetTexCoord(80/256, 255/256, 18/256, 32/256)
      texture:SetAllPoints(frame.title)
      frame.titleStone = texture
    end
    if golden then
      local mod = tweaks.mods and tweaks.T and tweaks.mods[tweaks.T["Golden UI"]]
      local bar = mod and mod.config and mod.config["goldmode.bar"]
      local tint = tweaks.UITint
      texture:SetVertexColor((tint and tonumber(tint.r) or 1) * (bar and tonumber(bar.r) or .8),
        (tint and tonumber(tint.g) or .78) * (bar and tonumber(bar.g) or .63),
        (tint and tonumber(tint.b) or .4) * (bar and tonumber(bar.b) or .62), 1)
    else
      -- The default Blizzard panels keep the native stone colors.
      texture:SetVertexColor(1, 1, 1, 1)
    end
    texture:Show()
  elseif frame.titleStone then
    frame.titleStone:Hide()
  end
end

-- same line, but only fading out to the right ("Label ———")
skin.TrailingRule = function(parent)
  local c = skin.colors.rule
  local rule = CreateFrame("Frame", nil, parent)
  rule:SetHeight(1)

  local tex = rule:CreateTexture(nil, "ARTWORK")
  tex:SetTexture("Interface\\Buttons\\WHITE8X8")
  tex:SetAllPoints(rule)
  tex:SetGradientAlpha("HORIZONTAL", c[1], c[2], c[3], c[4], c[1], c[2], c[3], 0)

  return rule
end

-- quest-log style hover glow, hidden until shown
skin.Glow = function(parent, layer, alpha)
  local glow = parent:CreateTexture(nil, layer or "HIGHLIGHT")
  glow:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
  glow:SetBlendMode("ADD")
  glow:SetAlpha(alpha or 0.5)
  glow:SetAllPoints(parent)
  return glow
end

-- gold title plate across the top edge of a dialog, like the stock option
-- windows. Three slices of the stock header art (left cap, middle, right cap)
-- so the middle stretches to fit the title without squashing the caps.
skin.HeaderPlate = function(frame, text)
  local file = "Interface\\DialogFrame\\UI-DialogBox-Header"

  local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetText(text)

  local mid = frame:CreateTexture(nil, "ARTWORK")
  mid:SetTexture(file)
  mid:SetTexCoord(0.31, 0.67, 0, 0.63)
  mid:SetHeight(40)
  mid:SetWidth(math.ceil(title:GetStringWidth() or 100) + 16)
  mid:SetPoint("TOP", frame, "TOP", 0, 12)

  local left = frame:CreateTexture(nil, "ARTWORK")
  left:SetTexture(file)
  left:SetTexCoord(0.21, 0.31, 0, 0.63)
  left:SetWidth(30)
  left:SetHeight(40)
  left:SetPoint("RIGHT", mid, "LEFT", 0, 0)

  local right = frame:CreateTexture(nil, "ARTWORK")
  right:SetTexture(file)
  right:SetTexCoord(0.67, 0.77, 0, 0.63)
  right:SetWidth(30)
  right:SetHeight(40)
  right:SetPoint("LEFT", mid, "RIGHT", 0, 0)

  title:SetPoint("TOP", mid, "TOP", 0, -14)
  return title
end

-- small icon button: gold icon that lights up white on hover, no box
skin.IconButton = function(button)
  local c = skin.colors.gold
  button:SetBackdrop(nil)
  if button.tex then
    button.tex:SetWidth(11)
    button.tex:SetHeight(11)
    button.tex:SetVertexColor(c[1], c[2], c[3])
  end

  button.hoverOn = function(self)
    if self.tex then self.tex:SetVertexColor(1, 1, 1) end
  end

  button.hoverOff = function(self)
    if self.tex then self.tex:SetVertexColor(c[1], c[2], c[3]) end
  end
end

-- text button: gold caption that turns white on hover, with the glow behind
skin.TextButton = function(button, size)
  local c = skin.colors.gold
  button:SetBackdrop(nil)
  skin.Font(button.caption, size or 10)
  button.caption:SetTextColor(c[1], c[2], c[3], 1)
  button.glow = button.glow or skin.Glow(button, "BACKGROUND", 0.35)
  button.glow:Hide()

  button.hoverOn = function(self)
    self.caption:SetTextColor(1, 1, 1, 1)
    self.glow:Show()
  end

  button.hoverOff = function(self)
    self.caption:SetTextColor(c[1], c[2], c[3], 1)
    self.glow:Hide()
  end
end

-- entry of a dropdown list: white caption (gold when selected), glow on hover
skin.MenuEntry = function(button)
  button:SetBackdrop(nil)
  skin.Font(button.caption, 10)
  button.glow = button.glow or skin.Glow(button, "BACKGROUND", 0.5)
  button.glow:Hide()

  button.hoverOn = function(self) self.glow:Show() end
  button.hoverOff = function(self) self.glow:Hide() end
end

-------------------------------------------------------------------------------
-- Thin border theme: one pixel lines on near black, with pfUI's default colors
-------------------------------------------------------------------------------

local WHITE = "Interface\\BUTTONS\\WHITE8X8"

skin.pixel = 1
skin.backdrop_pixel = {
  bgFile = WHITE, edgeFile = WHITE, tile = false, tileSize = 0, edgeSize = 1,
  insets = { left = 0, right = 0, top = 0, bottom = 0 }
}

-- size of one screen pixel in UI units; two pixels on very high resolutions
skin.UsePixel = function()
  local height
  if GetPhysicalScreenSize then
    local _, h = GetPhysicalScreenSize()
    height = h
  elseif GetCVar then
    local ok, resolution = pcall(GetCVar, "gxResolution")
    local _, _, h = string.find(ok and resolution or "", "%d+x(%d+)")
    height = tonumber(h)
  end
  local scale = UIParent:GetEffectiveScale()
  if height and height > 0 and scale and scale > 0 then
    skin.pixel = 768 / height / scale * (height > 1600 and 2 or 1)
  end
  skin.backdrop_pixel.edgeSize = skin.pixel
end

-- keep one pixel lines sharp: move a coordinate to the nearest screen pixel
skin.Round = function(value)
  return math.floor(value / skin.pixel + .5) * skin.pixel
end

skin.Box = function(frame, alpha, line)
  frame:SetBackdrop(skin.backdrop_pixel)
  frame:SetBackdropColor(0, 0, 0, alpha or .75)
  frame:SetBackdropBorderColor(line or .4, line or .4, line or .4, 1)
end
