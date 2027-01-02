if ShaguDPS_Classic then setfenv(1, ShaguDPS_Classic) end   -- 1.14.2, see Classic.lua
-- check for expansion
local tbc = ShaguDPS.expansion() == "tbc" and true or nil

-- load public variables into local
local window = ShaguDPS.window
local parser = ShaguDPS.parser

local data = ShaguDPS.data
local config = ShaguDPS.config
local internals = ShaguDPS.internals

local textures = ShaguDPS.textures
local round = ShaguDPS.round
local skin = ShaguDPS.skin

-- Native interpolation only; no Lua animation driver. Recycled rows and
-- changed segments/targets snap immediately instead of borrowing old fills.
window.SetBarValues = function(bar, name, segment, view, target, maximum, value, lowerMaximum, lowerValue, force)
  local modes = Enum and Enum.StatusBarInterpolation
  local native = modes and type(modes.ExponentialEaseOut) == "number"
    and bar.GetInterpolatedValue and bar.SetToTargetValue
    and bar.lowerBar.GetInterpolatedValue and bar.lowerBar.SetToTargetValue
  local enabled = (view == 5 and config.smooth_threat == 1)
    or ((view == 1 or view == 3 or view == 7 or view == 8) and config.smooth_bars == 1)
  local same = bar.wasShown and bar.smoothName == name and bar.smoothSegment == segment
    and bar.smoothView == view and bar.smoothTarget == target
  local interpolation = native and enabled and same and not force and modes.ExponentialEaseOut or 0

  if native then
    bar:SetMinMaxValues(0, maximum, interpolation)
    bar:SetValue(value, interpolation)
    if lowerMaximum and lowerValue then
      bar.lowerBar:SetMinMaxValues(0, lowerMaximum, interpolation)
      bar.lowerBar:SetValue(lowerValue, interpolation)
    end
  else
    bar:SetMinMaxValues(0, maximum)
    bar:SetValue(value)
    if lowerMaximum and lowerValue then
      bar.lowerBar:SetMinMaxValues(0, lowerMaximum)
      bar.lowerBar:SetValue(lowerValue)
    end
  end
  bar.smoothName, bar.smoothSegment = name, segment
  bar.smoothView, bar.smoothTarget = view, target
end

-- time used for "per second" values: each unit's own active time, or with the
-- "Fight Duration" time mode the time the whole segment lasted (set by Refresh)
local fight_time = nil
local preview, previewClasses

local function PreviewSegment(view, received, broken, tanking)
  if not preview then
    preview = { [1] = {}, [3] = {}, [5] = {}, [6] = {}, [7] = {}, [8] = {}, [9] = {}, [10] = {}, [11] = {}, received = {}, broken = {}, tanking = {} }
    previewClasses = {}
    local names = { "Aldric", "Brighthammer", "Cinderweaver", "Dawnkeeper", "Evergreen",
      "Frostwhisper", "Grimfang", "Hazelwind", "Ironwood", "Juniper", "Kestrel", "Lightwarden" }
    local tokens = { "WARRIOR", "PALADIN", "WARLOCK", "PRIEST", "DRUID",
      "MAGE", "ROGUE", "HUNTER", "SHAMAN", "DRUID", "HUNTER", "PRIEST" }
    for i, name in ipairs(names) do
      local damage = 38400 - i * 2750
      local healing = 29000 - i * 2100
      local effective = math.floor(healing * .72)
      local count = 14 - i
      previewClasses[name] = tokens[i]
      preview[1][name] = { _sum = damage, _ctime = 48 + i, ["Sample attack"] = damage,
        _hits = { ["Sample attack"] = { 50, 50, 8 + i, math.floor(damage / 25) } } }
      preview[3][name] = { _sum = healing, _esum = effective, _ctime = 48 + i,
        ["Sample heal"] = healing, _effective = { ["Sample heal"] = effective } }
      preview[5][name] = { _sum = 16500 - i * 1000, _ctime = 60, _tps = 480 - i * 30,
        _perc = i == 1 and 100 or 110 - i * 8, _tank = i == 1, _melee = i < 5 }
      preview[6][name] = { _sum = count, _ctime = 60,
        _auras = { ["Sample curse"] = count }, _abilities = { ["Remove Curse"] = count } }
      preview[7][name] = { _sum = damage / 2, _ctime = 48 + i, ["Sample Boss: Auto Hit"] = damage / 2 }
      preview[8]["Sample Enemy " .. i] = { _sum = damage, _ctime = 48 + i, [name] = damage }
      preview[9][name] = { _sum = count, _ctime = 60, _players = { ["Sample Enemy"] = count },
        _auras = { ["Sample bolt"] = count }, _abilities = { ["Kick"] = count } }
      if i > 4 and i < 9 then
        preview[10][name] = { _sum = math.floor((i - 3) / 2), _ctime = 60, _cause = "Sample Breath", _deaths = {
          { id = i, at = "20:15", into = 40 + i * 9, hits = "0.0~2410~Sample Boss: Sample Breath;0.8~-650~Dawnkeeper: Flash Heal;1.6~1120~Sample Boss: Auto Hit" } } }
      end
      if i > 2 and i < 9 then
        preview[11][name] = { _sum = 10 - i, _ctime = 60, _time = (10 - i) * 17, _auras = { ["Sample sheep"] = 10 - i }, _players = { ["Sample Enemy"] = 10 - i } }
      end
      if i < 4 then
        preview.broken[name] = { _sum = 4 - i, _ctime = 60, _cause = "Sample sheep", _auras = { ["Sample sheep"] = 4 - i },
          _abilities = { ["Auto Hit"] = 4 - i }, _players = { ["Sample Enemy"] = 4 - i } }
      end
      preview.received[name] = { _sum = i, _ctime = 60,
        _auras = { ["Sample curse"] = i }, _abilities = { ["Remove Curse"] = i } }
    end
    for i = 1, 4 do
      preview.tanking[i] = { _sum = 115 - i * 25, _perc = 115 - i * 25, _ctime = 60, _mob = "Sample Enemy " .. i, _next = names[i + 4] }
    end
    -- you are on the threat list too, to see your own color
    local me = UnitName("player")
    local _, class = UnitClass("player")
    if me and not preview[5][me] then
      preview[5][me], preview[5][names[4]] = preview[5][names[4]], nil
      previewClasses[me] = previewClasses[me] or class
    end
    preview[5]["Pull Aggro"] = { _sum = 20150, _ctime = 60, _perc = 100, _pull = true, _left = 6650 }
  end
  if view == 5 and tanking then return preview.tanking end
  if view == 6 and received then return preview.received end
  if view == 11 and broken then return preview.broken end
  return preview[view]
end
local function ctime(unitdata)
  return fight_time or unitdata["_ctime"]
end

-- title row: two icons and the two text buttons left, three icons right, so the
-- window needs this much width
local MIN_WIDTH = 200

local function SetFightTime(segment, wconfig)
  if config.time_mode ~= 1 then
    fight_time = nil
  elseif ShaguDPS.testMode then
    fight_time = 60
  elseif segment == 2 then
    -- a fight of the history: the time it lasted
    local fight = ShaguDPS.fights and wconfig and ShaguDPS.fights:Get(wconfig.fight)
    fight_time = fight and math.max(1, fight.duration) or nil
  else
    fight_time = parser:GetFightTime(segment or 1)
  end
end

-- caption of a window's segment: Current, Overall or the fight's name
local function SegmentName(wconfig)
  if ShaguDPS.testMode then return "Test" end
  if wconfig.segment == 2 then
    local fight = ShaguDPS.fights and ShaguDPS.fights:Get(wconfig.fight)
    if fight then return fight.name end
  end
  return wconfig.segment == 0 and "Overall" or "Current"
end

-- all known classes
local classes = {
  WARRIOR = true, MAGE = true, ROGUE = true, DRUID = true, HUNTER = true,
  SHAMAN = true, PRIEST = true, WARLOCK = true, PALADIN = true,
}

-- Modern class palette for the Satin texture, independent of other addons.
local modern_colors = {
  WARRIOR = {.78, .61, .43}, MAGE = {.25, .78, .92},
  ROGUE = {1, .96, .41}, DRUID = {1, .49, .04},
  HUNTER = {.67, .83, .45}, SHAMAN = {0, .44, .87},
  PRIEST = {1, 1, 1}, WARLOCK = {.53, .53, .93},
  PALADIN = {.96, .55, .73},
}

-- Format display values explicitly to avoid Lua exposing float precision noise.
window.FormatThreatPercent = function(value)
  if type(value) ~= "number" then return value or "0" end
  return (string.gsub(string.format("%.1f", value), "%.0$", ""))
end

window.FormatRate = function(value)
  return string.format("%.0f", value or 0)
end

window.FormatTotal = function(value)
  value = value or 0
  local divisor, suffix, precision = 1, "", 0
  if value >= 1000000 then
    divisor, suffix, precision = 1000000, "M", 2
  elseif value >= 10000 then
    divisor, suffix, precision = 1000, "K", 1
  end
  local text = string.format("%." .. precision .. "f", value / divisor)
  if precision > 0 then
    text = string.gsub(text, "0+$", "")
    text = string.gsub(text, "%.$", "")
  end
  return text .. suffix
end

-- The built-in class atlas is also used by GreedMeter; no extra assets needed.
local class_icons = {
  WARRIOR = {0, .25, 0, .25}, MAGE = {.25, .5, 0, .25},
  ROGUE = {.5, .75, 0, .25}, DRUID = {.75, 1, 0, .25},
  HUNTER = {0, .25, .25, .5}, SHAMAN = {.25, .5, .25, .5},
  PRIEST = {.5, .75, .25, .5}, WARLOCK = {.75, 1, .25, .5},
  PALADIN = {0, .25, .5, .75},
}

window.UpdateClassIcon = function(bar, class)
  local coords = config.class_icons == 1 and class_icons[class]
  local offset = 5
  if coords then
    bar.classIcon = bar.classIcon or bar:CreateTexture(nil, "OVERLAY")
    local size = math.max(1, config.height - config.spacing - 2)
    bar.classIcon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
    bar.classIcon:SetTexCoord(unpack(coords))
    bar.classIcon:SetWidth(size)
    bar.classIcon:SetHeight(size)
    bar.classIcon:SetPoint("LEFT", bar, "LEFT", 2, 0)
    bar.classIcon:Show()
    offset = size + 5
  elseif bar.classIcon then
    bar.classIcon:Hide()
  end
  bar.textLeft:SetPoint("LEFT", bar, "LEFT", offset, .5)
  bar.nameLeft = offset
end

-- Share measured column widths across the visible rows of one window. A column
-- that is empty in every row has no width and takes no space.
window.AlignValueColumns = function(bars, count, widths)
  for i = 1, count do
    local bar = bars[i]
    if bar and bar:IsShown() then
      local offset = 5
      local columns = { bar.textRight, bar.textRate, bar.textPercent }
      for column = 3, 1, -1 do
        local text = columns[column]
        text:ClearAllPoints()
        text:SetPoint("RIGHT", bar, "RIGHT", -offset, .5)
        if widths[column] > 0 then offset = offset + widths[column] + 6 end
      end
      bar.nameRight = offset
    end
  end
end

-- names end before the numbers begin
window.ClipNames = function(self, count)
  local width = self:GetWidth() - 4
  for i = 1, count do
    local bar = self.bars[i]
    if bar and bar:IsShown() and bar.label then
      skin.Clip(bar.textLeft, bar.label, width - (bar.nameLeft or 5) - (bar.nameRight or 5))
    end
  end
end

-- Numbers change all the time. A column grows when it has to, but only gets narrower
-- when that saves about two digits, so the texts don't shiver from side to side.
window.HoldColumns = function(self, widths, reset)
  local held = self.held or { 0, 0, 0 }
  self.held = held
  for column = 1, 3 do
    local width = widths[column]
    if not reset and width > 0 and held[column] > width and held[column] - width < config.font_size * 1.2 then
      widths[column] = held[column]
    end
    held[column] = widths[column]
  end
end

-- The title row: the mode and the segment share what the icons leave. When that is
-- tight, the space around the names goes first, then the text gets a bit smaller, and
-- only then a long name is cut.
window.FitTitle = function(self, segment, mode, force)
  local room = self:GetWidth() - 16 - 5 * self.btnAnnounce:GetWidth()
  local key = room .. "|" .. segment .. "|" .. mode .. "|" .. config.font_size
  if not force and self.titleKey == key then return end
  self.titleKey = key

  local a, b = self.btnSegment.caption, self.btnMode.caption
  local size = skin.TextSize(b)
  local wantA, wantB
  while true do
    for _, caption in pairs({ a, b }) do skin.Size(caption, size) end
    a:SetText(segment)
    b:SetText(mode)
    wantA, wantB = math.ceil(a:GetStringWidth()), math.ceil(b:GetStringWidth())
    if size <= 9 or math.min(wantA, size * 4.5) + wantB + 8 <= room then break end
    size = size - 1
  end

  local space = math.max(4, math.min(12, (room - wantA - wantB) / 2))
  local widthB = math.min(wantB + space, room - math.min(wantA + space, room * .4))
  local widthA = math.min(wantA + space, room - widthB)
  if widthA + widthB < room then
    -- short names still get a button that is easy to hit
    widthB = math.max(widthB, math.min(50, room - widthA))
    widthA = math.max(widthA, math.min(50, room - widthB))
  end
  self.btnSegment:SetWidth(widthA)
  self.btnMode:SetWidth(widthB)
  skin.Clip(b, mode, widthB - 3)
  local cut = skin.Clip(a, segment, widthA - 3)
  self.btnSegment.tooltip[1] = cut and segment or "Select Segment"
end

-- Text below the title while there are no bars. It may use several lines, as many as
-- fit in the window.
window.SetHint = function(self, text)
  local hint, room = self.hint, self:GetWidth() - 16
  local bars = self.peek or config[self:GetID()].bars
  local lines = math.floor((config.height * bars - 2) / (skin.TextSize(hint) * 1.2))
  hint:SetWidth(0)
  if lines <= 1 then
    skin.Clip(hint, text, room)
  else
    -- words don't fill the lines completely
    skin.Clip(hint, text, room * lines * .8)
    hint:SetWidth(room)
  end
end

-- Names need room for about ten letters, or less when nobody has a longer one. When
-- large text or a narrow window leaves less, drop the per second values first and the
-- percentages next.
window.FitColumns = function(self, count, widths)
  local longest, left = 0, 5
  for i = 1, count do
    local bar = self.bars[i]
    if bar and bar:IsShown() and bar.label then
      bar.textLeft:SetText(bar.label)
      longest = math.max(longest, bar.textLeft:GetStringWidth())
      left = math.max(left, bar.nameLeft or 5)
    end
  end
  local room = self:GetWidth() - 4 - left - 5 - math.min(longest, config.font_size * 7)
  for column = 1, 3 do
    if widths[column] > 0 then room = room - widths[column] - 6 end
  end
  for column, field in ipairs({ false, "textRate", "textPercent" }) do
    if field and room < 0 and widths[column] > 0 then
      room = room + widths[column] + 6
      widths[column] = 0
      for i = 1, count do
        if self.bars[i] then self.bars[i][field]:SetText("") end
      end
    end
  end
end

local empty_segment = {}
window.CCSegment = function(wconfig, fight)
  local key = wconfig.cc_broken == 1 and "cc_broken" or "cc_done"
  if fight then return fight[key] or empty_segment end
  return data[key][wconfig.segment or 0]
end

-- "Done: " or "Broken: " in front of the segment
window.CCSide = function(wconfig)
  return wconfig.view == 11 and (wconfig.cc_broken == 1 and "Broken" or "Done") or nil
end

window.GetDispelSegment = function(wconfig, fight)
  local key = wconfig.dispels_received == 1 and "dispels_received" or "dispels_done"
  if fight then return fight[key] or empty_segment end
  return data[key][wconfig.segment or 0]
end

window.DispelStatus = function(wconfig, fight, available)
  local key = wconfig.dispels_received == 1 and "dispels_received" or "dispels_done"
  if fight and (fight[key] == nil or fight.dispels_recorded == false) then
    return "Dispel data was not recorded for this fight."
  elseif not fight and not available then
    return "Dispel tracking requires ClassicAPI with combat logging."
  end
end

-- why an optional mode has no data, if it can't have any
window.ViewStatus = function(template, wconfig, fight)
  if not template.empty then return end
  if template.setting == "view_dispels" then
    return window.DispelStatus(wconfig, fight, parser:CanRecord(template.setting))
  elseif fight and not fight[template.data] then
    return template.name .. " was not recorded for this fight."
  elseif not fight and not parser:CanRecord(template.setting) then
    return template.name .. " needs ClassicAPI's combat log."
  end
end

-- default backdrops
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

-- templates describing the window contents
--   button   name of the menu entry
--   data     the recorded data it shows
--   setting  the option that turns it on
--   rate     unit of the per second value
--   empty    shown when nothing was recorded
local view_templates = {
  [6] = {
    name = "Dispels", button = "Dispels", setting = "view_dispels",
    empty = "No successful dispels recorded for this segment.",
    sort = "normal", bar_max = "best", bar_val = "value",
    chat_string = "%s [%s%%]", bar_string = "%s [%s%%]",
    bar_string_params = { "value_short", "percent_display", "percent_display" },
    chat_string_params = { "value_short", "percent_display", "percent_display" },
  },
  [7] = { -- damage taken by the group, by enemy and spell
    name = "Damage Taken", button = "Taken", setting = "view_taken",
    data = "taken", rate = "DTPS", empty = "No damage taken in this segment.",
    sort = "normal", bar_max = "best", bar_val = "value",
    chat_string = "%s (%s DTPS) [%s%%]", bar_string = "%s (%s DTPS) [%s%%]",
    bar_string_params = { "value_short", "persecond_short", "percent_display" },
    chat_string_params = { "value_short", "persecond_short", "percent_display" },
  },
  [8] = { -- one bar per enemy, with the group's damage to it
    name = "Damage by Target", button = "Targets", setting = "view_targets",
    data = "targets", rate = "DPS", empty = "No damage done in this segment.",
    sort = "normal", bar_max = "best", bar_val = "value",
    chat_string = "%s (%s DPS) [%s%%]", bar_string = "%s (%s DPS) [%s%%]",
    bar_string_params = { "value_short", "persecond_short", "percent_display" },
    chat_string_params = { "value_short", "persecond_short", "percent_display" },
  },
  [9] = {
    name = "Interrupts", button = "Interrupts", setting = "view_interrupts",
    data = "interrupts", empty = "No interrupts recorded for this segment.",
    sort = "normal", bar_max = "best", bar_val = "value",
    chat_string = "%s [%s%%]", bar_string = "%s [%s%%]",
    bar_string_params = { "value_short", "percent_display", "percent_display" },
    chat_string_params = { "value_short", "percent_display", "percent_display" },
  },
  [10] = { -- one bar per player, with what killed them last
    name = "Deaths", button = "Deaths", setting = "view_deaths", cause = true,
    data = "deaths", empty = "Nobody died in this segment.",
    sort = "normal", bar_max = "best", bar_val = "value",
    chat_string = "%s (%s)", bar_string = "%s (%s)",
    bar_string_params = { "value_short", "percent_display", "percent_display" },
    chat_string_params = { "value_short", "cause" },
  },
  [11] = { -- crowd control: done, with how long it lasted, or broken
    name = "Crowd Control", button = "CC", setting = "view_cc", cause = true,
    data = "cc_done", empty = "No crowd control in this segment.",
    sort = "normal", bar_max = "best", bar_val = "value",
    chat_string = "%s (%s)", bar_string = "%s (%s)",
    bar_string_params = { "value_short", "percent_display", "percent_display" },
    chat_string_params = { "value_short", "cause" },
  },
  [1] = { -- damage: total, per second and share in one bar
    name = "Damage", button = "Damage", data = "damage", rate = "DPS",
    sort = "normal",
    bar_max = "best",
    bar_val = "value",
    bar_lower_max = nil,
    bar_lower_val = nil,
    chat_string = "%s (%s DPS) [%s%%]",
    bar_string = "%s (%s DPS) [%s%%]",
    bar_string_params = { "value_short", "persecond_short", "percent_display" },
    chat_string_params = { "value_short", "persecond_short", "percent_display" },
  },
  [3] = { -- heal: effective total, per second and share; overheal as the light bar
    name = "Heal", button = "Heal", data = "heal", rate = "HPS",
    sort = "normal",
    bar_max = "best",
    bar_val = "effective_value",
    bar_lower_max = "best",
    bar_lower_val = "value",
    chat_string = "%s (%s HPS) [%s%%] [+%s overheal]",
    bar_string = "%s (%s HPS) [%s%%]",
    bar_string_params = { "effective_short", "effective_persecond_short", "effective_percent_display" },
    chat_string_params = { "effective_short", "effective_persecond_short", "effective_percent_display", "uneffective_short" },
  },
  [5] = { -- threat on the current target
    name = "Threat", button = "Threat", setting = "view_threat", rate = "TPS",
    sort = "normal",
    bar_max = "best",
    bar_val = "value",
    bar_lower_max = nil,
    bar_lower_val = nil,
    chat_string = "%s (%s TPS) [%s%%]",
    bar_string = "%s (%s TPS) [%s%%]",
    bar_string_params = { "value_short", "threat_tps_short", "threat_perc" },
    chat_string_params = { "value_short", "threat_tps_short", "threat_perc" },
  },
}

-- views of older versions: DPS (2) and HPS (4) are part of Damage and Heal now
local view_merged = { [2] = 1, [4] = 3 }

local short = window.FormatTotal

-- menu entries: value, title, tooltip and the window setting they change
local menubuttons = {
  -- segments
  ["Current"]  = { 1, "Current Segment",  "|cffffffffShow current fight",    "segment" },
  ["Fights"]   = { 2, "Boss Fights",      "|cffffffffPick a past boss fight", "segment" },
  ["Wipes"]    = { 2, "Boss Wipes",       "|cffffffffPick a past boss wipe",  "segment" },
  ["Overall"]  = { 0, "Overall Segment",  "|cffffffffShow all fights",       "segment" },

  -- the lists of the threat mode
  ["Target"]   = { 1, "Threat on Your Target", "|cffffffffThe threat list of your own target", "threat" },
  ["Tanking"]  = { 2, "Mobs You Are Tanking", "|cffffffffWho is closest to pulling each mob on you", "threat" },
  ["Follow"]   = { 3, "Follow a Player",  "|cffffffffThe threat on someone else's target; target the tank first", "threat" },

  -- modes
  ["Damage"]   = { 1, "Damage Mode",      "|cffffffffDamage done and damage per second", "view" },
  ["Heal"]     = { 3, "Heal Mode",        "|cffffffffHealing done and heal per second",  "view" },
  ["Threat"]   = { 5, "Threat Mode",      "|cffffffffThreat on your target",             "view" },
  ["Dispels"]  = { 6, "Dispels",          "|cffffffffSuccessful removals; select Done or Received", "view" },
  ["Taken"]    = { 7, "Damage Taken",     "|cffffffffDamage the group took, by enemy and spell", "view" },
  ["Targets"]  = { 8, "Damage by Target", "|cffffffffDamage to each enemy, by player",   "view" },
  ["Interrupts"] = { 9, "Interrupts",     "|cffffffffPlayers interrupting casts",        "view" },
  ["Deaths"]   = { 10, "Deaths",          "|cffffffffWho died, and the last hits before it", "view" },
  ["CC"]       = { 11, "Crowd Control",   "|cffffffffStuns, sheep, roots and the like; select Done or Broken", "view" },
  ["CCDone"]   = { 0, "Crowd Control Done", "|cffffffffShow who did it, and how long it lasted", "cc_broken", "Done" },
  ["CCBroken"] = { 1, "Crowd Control Broken", "|cffffffffShow whose hits ended it", "cc_broken", "Broken" },
  ["Done"]     = { 0, "Dispels Done",     "|cffffffffShow players removing auras",       "dispels_received" },
  ["Received"] = { 1, "Dispels Received", "|cffffffffShow players whose auras were removed", "dispels_received" },

  -- numbers on the bars of one window, with a right-click on the mode
  ["Rate"]     = { nil, "This Window",    "|cffffffffThe number per second on the bars",  "numbers" },
  ["Percent"]  = { nil, "This Window",    "|cffffffffThe percentage on the bars",         "numbers" },
  ["Default"]  = { nil, "This Window",    "|cffffffffFollow the switches in the settings again", "numbers" },
}

local function SegmentMenu(wconfig)
  if wconfig.view == 5 then return { "Target", "Tanking", "Follow" } end
  local menu = { "Current" }
  if config.saved_fights > 0 then table.insert(menu, "Fights") end
  if config.saved_wipes > 0 then table.insert(menu, "Wipes") end
  table.insert(menu, "Overall")
  return menu
end

local function ViewMenu(wconfig)
  local menu = {}
  for _, name in ipairs({ "Damage", "Heal", "Threat", "Dispels", "Taken", "Targets", "Interrupts", "Deaths", "CC" }) do
    local view = menubuttons[name][1]
    local setting = view_templates[view].setting
    if not setting or config[setting] == 1 then
      table.insert(menu, name)
      if view == 6 and wconfig.view == 6 then
        table.insert(menu, "Done")
        table.insert(menu, "Received")
      elseif view == 11 and wconfig.view == 11 then
        table.insert(menu, "CCDone")
        table.insert(menu, "CCBroken")
      end
    end
  end
  return menu
end

-- The menus hang from the middle of the title row. Offsets are computed from
-- the window, since entries that were just shown have no position yet.
local TITLE_CENTER = 12

-- list the entries below the title, or above it where the screen ends too soon
local function OpenMenu(self, names, anchor, panel)
  local count = table.getn(names)
  local above = self:GetTop() - TITLE_CENTER - 17 - (count - 1) * 14 - 14 < 0

  for i, name in ipairs(names) do
    local button = self["btn" .. name]
    button.offset = above and 17 + (count - i) * 14 or -17 - (i - 1) * 14
    button:ClearAllPoints()
    button:SetPoint("CENTER", anchor, "CENTER", 0, button.offset)
    button:Show()
  end

  if panel then
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", self["btn" .. names[1]], "TOPLEFT", -6, 6)
    panel:SetPoint("BOTTOMRIGHT", self["btn" .. names[count]], "BOTTOMRIGHT", 6, -6)
  end
end

-- entries of a menu are as wide as its longest name
window.FitMenus = function(self)
  local widest = { segment = 50, threat = 50, view = 68, numbers = 68 }
  for name, entry in pairs(menubuttons) do
    local kind = widest[entry[4]] and entry[4] or "view"
    widest[kind] = math.max(widest[kind], self["btn" .. name].caption:GetStringWidth() + 12)
  end
  for name, entry in pairs(menubuttons) do
    self["btn" .. name]:SetWidth(widest[entry[4]] or widest.view)
  end
end

local function CloseMenus(self)
  for name in pairs(menubuttons) do self["btn" .. name]:Hide() end
end

-- What the bars of a window show: its own choice, or else the switches in the settings.
window.ShowsNumbers = function(wconfig)
  local rate = wconfig.show_rate or (wconfig.view == 5 and config.show_tps or wconfig.view >= 10 and 1 or config.show_dps)
  return rate == 1, (wconfig.show_percent or config.show_percent) == 1
end

-- the menu of a right-click on the mode
window.ToggleNumbers = function(self)
  local open = self.btnPercent:IsShown() or self.btnRate:IsShown()
  CloseMenus(self)
  if open then return end

  local wconfig = config[self:GetID()]
  local rate, percent = window.ShowsNumbers(wconfig)
  local template = view_templates[wconfig.view]
  local unit = template.rate or window.CCSide(wconfig) == "Done" and "Time" or template.cause and "Cause"
  local menu = {}
  if unit then table.insert(menu, "Rate") end
  if not template.cause then table.insert(menu, "Percent") end
  if wconfig.show_rate or wconfig.show_percent then table.insert(menu, "Default") end

  self.btnRate.caption:SetText((rate and "Hide " or "Show ") .. (unit or "DPS"))
  self.btnPercent.caption:SetText((percent and "Hide" or "Show") .. " Percentage")
  self.btnDefault.caption:SetText("Same as Settings")
  window.FitMenus(self)
  OpenMenu(self, menu, self.btnMode, self.menuNumbers)
end

window.SetNumbers = function(self, name)
  local wconfig = config[self:GetID()]
  local rate, percent = window.ShowsNumbers(wconfig)
  if name == "Rate" then
    wconfig.show_rate = rate and 0 or 1
  elseif name == "Percent" then
    wconfig.show_percent = percent and 0 or 1
  else
    wconfig.show_rate, wconfig.show_percent = nil, nil
  end
  CloseMenus(self)
  self:Refresh(true)
end

-- default colors of chat types
local chatcolors = {
  ["SAY"] = "|cffFFFFFF",
  ["EMOTE"] = "|cffFF7E40",
  ["YELL"] = "|cffFF3F40",
  ["PARTY"] = "|cffAAABFE",
  ["GUILD"] = "|cff3CE13F",
  ["OFFICER"] = "|cff40BC40",
  ["RAID"] = "|cffFF7D01",
  ["RAID_WARNING"] = "|cffFF4700",
  ["BATTLEGROUND"] = "|cffFF7D01",
  ["WHISPER"] = "|cffFF7EFF",
  ["CHANNEL"] = "|cffFEC1C0"
}

local sort_algorithms = {
  normal = function(t,a,b)
    if t[a]["_esum"] and t[b]["_esum"] and t[a]["_esum"] ~= t[b]["_esum"] then
      return t[b]["_esum"] < t[a]["_esum"]
    else
      return t[b]["_sum"] < t[a]["_sum"]
    end
  end,
  per_second = function(t,a,b)
    if t[a]["_esum"] and t[b]["_esum"] and t[a]["_esum"] ~= t[b]["_esum"] then
      return t[b]["_esum"] / ctime(t[b]) < t[a]["_esum"] / ctime(t[a])
    else
      return t[b]["_sum"] / ctime(t[b]) < t[a]["_sum"] / ctime(t[a])
    end
  end,
  single_spell = function(t,a,b)
    if t["_effective"] and t["_effective"][a] and t["_effective"][b] and t["_effective"][a] ~= t["_effective"][b] then
      return t["_effective"][b] < t["_effective"][a]
    else
      if tonumber(t[b]) and tonumber(t[a]) then return t[b] < t[a] end
    end
  end
}

local rgbcache = {}
local function str2rgb(text)
  if not text then return 1, 1, 1 end
  if rgbcache[text] then return unpack(rgbcache[text]) end
  local counter = 1
  local l = string.len(text)
  for i = 1, l, 3 do
    counter = mod(counter*8161, 4294967279) +
        (string.byte(text,i)*16776193) +
        ((string.byte(text,i+1) or (l-i+256))*8372226) +
        ((string.byte(text,i+2) or (l-i+256))*3932164)
  end
  local hash = mod(mod(counter, 4294967291),16777216)
  local r = (hash - (mod(hash,65536))) / 65536
  local g = ((hash - r*65536) - ( mod((hash - r*65536),256)) ) / 256
  local b = hash - r*65536 - g*256
  rgbcache[text] = { r / 255, g / 255, b / 255 }
  return unpack(rgbcache[text])
end

local function spairs(t, order)
  -- collect the keys
  local keys = {}
  for k in pairs(t) do keys[table.getn(keys)+1] = k end

  -- if order function given, sort by it by passing the table and keys a, b,
  -- otherwise just sort the keys
  if order then
    table.sort(keys, function(a,b) return order(t, a, b) end)
  else
    table.sort(keys)
  end

  -- return the iterator function
  local i = 0
  return function()
    i = i + 1
    if keys[i] then
      return keys[i], t[keys[i]]
    end
  end
end

-- Shared, display-only caches. Weak keys let discarded fight tables expire.
local displayCaches = setmetatable({}, {__mode = "k"})
local paintOptions = {"height", "spacing", "font_size", "texture", "class_icons", "pastel", "merge_pets", "time_mode", "backdrop", "theme", "show_dps", "show_tps", "show_percent", "show_self", "threat_self"}
window.DisplaySnapshot = function(t, order)
  local modes = displayCaches[t]
  if not modes then modes = {}; displayCaches[t] = modes end
  local c = modes[order]
  if not c then
    c = {rows = {}, keys = {}, revision = 0, sorts = 0}
    c.compare = function(a, b)
      if order(c.rows, a, b) then return true end
      if order(c.rows, b, a) then return false end
      return a < b
    end
    modes[order] = c
  end
  local changed, ranking = false, false
  local count = 0
  for name, entry in pairs(t) do
    count = count + 1
    local row = c.rows[name]
    if not row then row = {}; c.rows[name] = row; changed, ranking = true, true end
    if row._time ~= entry._time or row._cause ~= entry._cause then changed = true end
    row._time, row._cause = entry._time, entry._cause
    if row._sum ~= entry._sum or row._esum ~= entry._esum or row._ctime ~= entry._ctime then
      ranking = true; changed = true
    end
    row._sum, row._esum, row._ctime = entry._sum, entry._esum, entry._ctime
    local class = data.classes[name]
    local ownerClass = class and data.classes[class]
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[ownerClass or class]
    local r, g, b = color and color.r, color and color.g, color and color.b
    if row.class ~= class or row.ownerClass ~= ownerClass or row.r ~= r or row.g ~= g or row.b ~= b then changed = true end
    row.class, row.ownerClass, row.r, row.g, row.b = class, ownerClass, r, g, b
  end
  for name in pairs(c.rows) do
    if not t[name] then c.rows[name] = nil; changed, ranking = true, true end
  end
  if ranking then
    local n = 0
    for name in pairs(c.rows) do n = n + 1; c.keys[n] = name end
    for i = n + 1, table.getn(c.keys) do c.keys[i] = nil end
    table.sort(c.keys, c.compare)
    c.sorts = c.sorts + 1
  end
  if changed then c.revision = c.revision + 1 end
  c.count = count
  return c
end

window.PaintUnchanged = function(self, cache, duration, force, report)
  local state = self.paintState
  local wc = config[self:GetID()]
  local same = not force and not report and wc.view ~= 5 and state and
    state.cache == cache and state.revision == cache.revision and
    state.duration == duration and state.scroll == self.scroll and
    state.view == wc.view and state.bars == (self.peek or wc.bars) and
    state.direction == wc.dispels_received and state.broken == wc.cc_broken and state.width == self:GetWidth() and state.height == self:GetHeight()
  state = state or {}; self.paintState = state
  for _, key in pairs(paintOptions) do
    if state["option_" .. key] ~= config[key] then same = false end
    state["option_" .. key] = config[key]
  end
  state.cache, state.revision, state.duration = cache, cache.revision, duration
  state.scroll, state.view, state.bars = self.scroll, wc.view, self.peek or wc.bars
  state.broken = wc.cc_broken
  state.direction, state.width, state.height = wc.dispels_received, self:GetWidth(), self:GetHeight()
  return same and true or false
end

-- "25% crit, avg 900, max 2100" for a spell's hit counts
window.HitText = function(hit, total)
  if not hit or hit[1] == 0 then return "" end
  local text = hit[2] > 0 and string.format("%.0f%% crit, ", hit[3] / hit[2] * 100) or ""
  return string.format("  |cffaaaaaa%savg %.0f, max %.0f", text, total / hit[1], hit[4])
end

-- crit rate of all spells together, and the biggest hit with its spell
window.HitSummary = function(hits)
  local direct, crits, biggest, spell = 0, 0, 0, nil
  for name, hit in pairs(hits) do
    direct, crits = direct + hit[2], crits + hit[3]
    if hit[4] > biggest then biggest, spell = hit[4], name end
  end
  return direct > 0 and crits / direct * 100 or nil, biggest, spell
end

-- the last deaths of a player, newest first, each with the hits before it
window.DeathTooltip = function(title, entry)
  GameTooltip:AddLine(title .. ": " .. entry._sum .. (entry._sum == 1 and " death" or " deaths"))
  local first = table.getn(entry._deaths)
  for i = first, math.max(1, first - 1), -1 do
    local death = entry._deaths[i]
    local into = death.into and string.format("%d:%02d into the fight", math.floor(death.into / 60), math.mod(death.into, 60)) or "out of a fight"
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("|cffffd100" .. death.at, "|cffaaaaaa" .. into)
    if not death.hits or death.hits == "" then
      GameTooltip:AddLine("|cffaaaaaaNo hits were seen before it.")
    else
      for ago, amount, label in string.gfind(death.hits, "([%d%.]+)~(%-?%d+)~([^;]+)") do
        amount = tonumber(amount)
        GameTooltip:AddDoubleLine("|cffaaaaaa" .. ago .. "s  |cffffffff" .. label,
          amount > 0 and "|cffff6060-" .. amount or "|cff60ff60+" .. -amount)
      end
    end
  end
  if first > 2 then GameTooltip:AddLine("...") end
  GameTooltip:Show()
end

local function barTooltipShow()
  GameTooltip:SetOwner(this, "ANCHOR_RIGHT")

  local segment = this.parent.segment
  local wid = this.parent:GetID()
  if not segment[this.unit] then return end

  if this.glow then this.glow:Show() end

  if config[wid].view == 6 or config[wid].view == 9 or config[wid].view == 11 then
    local entry = segment[this.unit]
    local interrupts = config[wid].view == 9
    local side = window.CCSide(config[wid])
    GameTooltip:AddLine(this.title .. ": " .. entry._sum .. (side and (side == "Done" and " crowd control" or " broken") or interrupts and " interrupts" or " dispels"))
    local function Breakdown(title, counts)
      GameTooltip:AddLine(title)
      local count = 0
      for name, value in spairs(counts or {}, sort_algorithms.single_spell) do
        count = count + 1
        if count > 10 then GameTooltip:AddLine("..."); break end
        GameTooltip:AddDoubleLine(name, tostring(value))
      end
    end
    if side then
      if side == "Done" and entry._time then GameTooltip:AddDoubleLine("|cffffffffTotal time", "|cffffffff" .. SecondsToTime(math.floor(entry._time))) end
      Breakdown(side == "Done" and "Spells" or "What was broken", entry._auras)
      if side == "Broken" then Breakdown("Broken with", entry._abilities) end
      Breakdown("Enemies", entry._players)
    elseif interrupts then
      Breakdown("Interrupted spells", entry._auras)
      Breakdown("Interrupt abilities", entry._abilities)
      Breakdown("Interrupted enemies", entry._players)
    else
      Breakdown("Removed auras", entry._auras)
      if entry._abilities then Breakdown("Dispel abilities", entry._abilities) end
      Breakdown(config[wid].dispels_received == 1 and "Dispelled by" or "Dispelled from", entry._players)
    end
    GameTooltip:Show()
    return
  end

  if config[wid].view == 10 then return window.DeathTooltip(this.title, segment[this.unit]) end

  -- threat: the server's numbers for the current target
  if config[wid].view == 5 then
    local entry = segment[this.unit]
    GameTooltip:AddLine(this.title .. ":")
    if entry._mob then
      GameTooltip:AddDoubleLine("|cffffffffClosest to pulling it", "|cffffffff" .. entry._next)
      GameTooltip:AddDoubleLine("|cffffffffOf pull threshold", "|cffffffff" .. window.FormatThreatPercent(entry._perc) .. "%")
    elseif entry._pull then
      local threshold = entry._minimum and (entry._minimum .. "-" .. entry._sum) or entry._sum
      GameTooltip:AddDoubleLine("|cffffffffYou pull aggro at", "|cffff4040" .. threshold)
      if entry._left then
        GameTooltip:AddDoubleLine("|cffffffffThreat left before you pull", "|cffffffff+" .. math.floor(entry._left))
      end
      if entry._minimum then
        GameTooltip:AddLine("|cffaaaaaaYour range is unknown: 110% melee, 130% ranged.")
        GameTooltip:AddLine("|cffaaaaaaThe bar marks the upper end of this range.")
      end
      GameTooltip:AddDoubleLine("|cffaaaaaaOf pull threshold", "|cffaaaaaa" .. window.FormatThreatPercent(entry._perc) .. "%")
    else
      GameTooltip:AddDoubleLine("|cffffffffThreat", "|cffffffff" .. entry._sum)
      GameTooltip:AddDoubleLine("|cffffffffOf pull threshold", "|cffffffff" .. window.FormatThreatPercent(entry._perc) .. "%")
      GameTooltip:AddDoubleLine("|cffffffffThreat Per Second", "|cffffffff" .. window.FormatRate(entry._tps))
      if entry._tank then GameTooltip:AddLine("|cffffd100Has aggro (server displays 100%)") end
      if entry._estimate then
        GameTooltip:AddLine("|cffaaaaaaAn estimate from its damage and abilities like Growl.")
        GameTooltip:AddLine("|cffaaaaaaThe server doesn't list this pet.")
      else
        GameTooltip:AddLine(entry._melee and "|cffaaaaaaMelee range: pulls at 110%" or "|cffaaaaaaRanged: pulls at 130%")
      end
    end
    GameTooltip:Show()
    return
  end

  SetFightTime(config[wid].segment, config[wid])
  local time = ctime(segment[this.unit])
  local value = segment[this.unit]["_sum"]
  local persec = round(value / time, 0)

  if this.glow then this.glow:Show() end

  GameTooltip:AddLine(this.title .. ":")

  if config[wid].view ~= 3 then
    local what = config[wid].view == 7 and "Damage Taken" or "Damage"
    GameTooltip:AddDoubleLine("|cffffffff" .. what, "|cffffffff" .. value)
    GameTooltip:AddDoubleLine("|cffffffff" .. what .. " Per Second", "|cffffffff" .. persec)
  else
    local evalue = segment[this.unit]["_esum"]
    local epersec = round(evalue / time, 0)

    GameTooltip:AddDoubleLine("|cffffffffHealing", "|cffffffff" .. evalue)
    GameTooltip:AddDoubleLine("|cffaaaaaaOverheal", "|cffcc8888+" .. value - evalue)
    local absorb, guess = segment[this.unit]._absorb, segment[this.unit]._guess
    if absorb then GameTooltip:AddDoubleLine("|cffaaaaaaAbsorbed by shields", "|cffaaaaaa" .. absorb) end
    if guess then GameTooltip:AddDoubleLine("|cffaaaaaaEstimated, several shields", "|cffaaaaaa" .. guess) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("|cffffffffHealing Per Second", "|cffffffff" .. epersec)
    GameTooltip:AddDoubleLine("|cffaaaaaaOverheal Per Second", "|cffcc8888+" .. persec - epersec)
  end

  -- only ClassicAPI reports crits
  local hits = ShaguDPS.fights.Hits(segment[this.unit])
  if hits then
    local what = config[wid].view == 3 and "Heal" or "Hit"
    local crit, biggest, spell = window.HitSummary(hits)
    if crit then
      GameTooltip:AddDoubleLine("|cffffffffCritical " .. what .. "s", string.format("|cffffffff%.1f%%", crit))
    end
    if spell then
      GameTooltip:AddDoubleLine("|cffffffffBiggest " .. what, "|cffffffff" .. biggest .. " (" .. spell .. ")")
    end
  end

  -- active time vs. fight duration
  local active = segment[this.unit]["_ctime"] or 1
  if config.time_mode == 1 then
    GameTooltip:AddDoubleLine("|cffaaaaaaFight Duration", "|cffaaaaaa" .. SecondsToTime(math.floor(time)))
    GameTooltip:AddDoubleLine("|cffaaaaaaActive Time", "|cffaaaaaa" .. SecondsToTime(math.floor(active)) ..
      string.format(" (%d%%)", math.min(100, active / time * 100)))
  else
    GameTooltip:AddDoubleLine("|cffaaaaaaActive Time", "|cffaaaaaa" .. SecondsToTime(math.floor(active)))
  end

  GameTooltip:AddLine(" ")
  GameTooltip:AddLine("Details:")

  local lines = 0
  for attack, damage in spairs(segment[this.unit], sort_algorithms.single_spell) do
    if attack and not internals[attack] then
      -- a boss can have a whole raid in its list
      lines = lines + 1
      if lines > 20 and config[wid].view >= 7 then GameTooltip:AddLine("..."); break end

      local percent = damage == 0 and 0 or round(damage / segment[this.unit]["_sum"] * 100,1)
      local name = "|cffffffff" .. attack .. window.HitText(hits and hits[attack], damage)
      if segment[this.unit]["_effective"] and segment[this.unit]["_effective"][attack] then
        -- heal / effective heal
        local effective = segment[this.unit]["_effective"][attack]
        local epercent = effective == 0 and 0 or round(effective / segment[this.unit]["_esum"] * 100,1)

        local str = string.format("|cffcc8888+%s|cffffffff %s (%.1f%%)", damage - effective, effective, epercent)
        GameTooltip:AddDoubleLine(name, str)
      else
        -- damage
        local str = string.format("|cffffffff %s (%.1f%%)", damage, percent)
        GameTooltip:AddDoubleLine(name, str)
      end
    end
  end
  GameTooltip:Show()
end

local function barTooltipHide()
  if this.glow then this.glow:Hide() end
  GameTooltip:Hide()
end

local function barScrollWheel()
  if this.peek then return end
  this.scroll = arg1 > 0 and this.scroll - 1 or this.scroll
  this.scroll = arg1 < 0 and this.scroll + 1 or this.scroll

  local count = 0
  for k,v in pairs(this.segment) do
    count = count + 1
  end

  this.scroll = math.min(this.scroll, count + 1 - config[this:GetID()].bars)
  this.scroll = math.max(this.scroll, 0)

  this:Refresh()
end

local function ResetData(keep_fights)
  for setting in pairs(parser.views) do parser:ClearView(setting) end

  -- clear overall damage data
  for k, v in pairs(data.damage[0]) do
    data.damage[0][k] = nil
  end

  -- clear current damage data
  for k, v in pairs(data.damage[1]) do
    data.damage[1][k] = nil
  end

  -- clear overall heal data
  for k, v in pairs(data.heal[0]) do
    data.heal[0][k] = nil
  end

  -- clear current heal data
  for k, v in pairs(data.heal[1]) do
    data.heal[1][k] = nil
  end

  for i=1,10 do
    if window[i] then window[i].scroll = 0 end
  end

  -- reset the fight timers too
  parser:ResetFight(true)
  if ShaguDPS.fights and keep_fights ~= true then ShaguDPS.fights:Reset() end

  -- reload all windows
  window.Refresh()
end

window.ResetData = ResetData

-- The color of a bar: the class, or your own neon one on the threat list. That one is
-- drawn without the bar texture, which would darken it, and its text always has an
-- outline to stay readable.
window.PaintBar = function(bar, view, name, color)
  local own = view == 5 and name == UnitName("player") and ShaguDPS.own_colors[config.threat_self] or nil
  if (own and true or nil) ~= bar.neon then
    bar.neon = own and true or nil
    bar:SetStatusBarTexture(own and "Interface\\BUTTONS\\WHITE8X8" or textures[config.texture] or textures[1])
    for _, field in pairs({ "textLeft", "textRight", "textRate", "textPercent" }) do
      skin.BarFont(bar[field], own and "OUTLINE")
    end
  end
  if own then
    bar:SetStatusBarColor(own[1], own[2], own[3], 1)
  else
    bar:SetStatusBarColor(color.r, color.g, color.b, 1)
  end
end

-- the windows can be hidden by hand, or out of combat (see extras.lua)
window.Visible = function()
  return config.visible == 1 and not window.away
end

-- which list a threat window shows: nil for the own target, or "tanking" or "follow"
window.ThreatList = function(wconfig)
  if wconfig.view ~= 5 then return end
  return wconfig.threat == 2 and "tanking" or wconfig.threat == 3 and "follow" or nil
end

window.ThreatCaption = function(list)
  if list == "tanking" then return "Tanking" end
  if ShaguDPS.testMode then return "Test Target" end
  if list == "follow" then return config.follow and "Follow: " .. config.follow or "Follow" end
  return ShaguDPS.threat and ShaguDPS.threat.target or "No Target"
end

window.ThreatHint = function(list)
  if list == "tanking" then return ShaguDPS.threat:GetTankingStatus() end
  return (list == "follow" and ShaguDPS.follow or ShaguDPS.threat):GetStatus()
end

-- a tanked mob: its name, the closest player and a color from green to red
window.TankedMob = function(values, entry)
  local color, part = values.color, math.min(1, entry._perc / 100)
  color.r, color.g, color.b = math.min(.9, part * 1.8), math.min(.75, (1 - part) * 1.5), .1
  values.name, values.class, values.value_short = entry._mob, nil, entry._next
  values.best = 100
end

-- your place when you rank below the last row, which then becomes yours
window.OwnRow = function(self, keys, last, count)
  local wconfig = config[self:GetID()]
  if config.show_self ~= 1 or self.peek or self.scroll ~= 0 or last < 2 or wconfig.view == 8 then return end
  local me = UnitName("player")
  for i = last + 1, count do
    if keys[i] == me then return i end
  end
end

local function CreateBar(parent, i, background)
  local prefix = "ShaguDPS" .. (parent:GetID() == 1 and "" or parent:GetID())
  parent.bars[i] = parent.bars[i] or CreateFrame("StatusBar", prefix .. "Bar" .. i, parent)
  parent.bars[i].parent = parent

  parent.bars[i].neon = nil
  parent.bars[i]:SetStatusBarTexture(textures[config.texture] or textures[1])
  parent.bars[i]:SetPoint("TOPLEFT", parent, "TOPLEFT", 2, -config.height * (i-1) - 22)
  parent.bars[i]:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -2, -config.height * (i-1) - 22)
  parent.bars[i]:SetHeight(config.height - config.spacing)
  parent.bars[i]:SetFrameLevel(4)

  parent.bars[i].lowerBar = parent.bars[i].lowerBar or CreateFrame("StatusBar", prefix .. "LowerBar" .. i, parent)
  parent.bars[i].lowerBar:SetStatusBarTexture(textures[config.texture] or textures[1])
  parent.bars[i].lowerBar:SetPoint("TOPLEFT", parent, "TOPLEFT", 2, -config.height * (i-1) - 22)
  parent.bars[i].lowerBar:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -2, -config.height * (i-1) - 22)
  parent.bars[i].lowerBar:SetStatusBarColor(1, 1, 1, .4)
  parent.bars[i].lowerBar:SetHeight(config.height - config.spacing)
  parent.bars[i].lowerBar:SetFrameLevel(2)

  parent.bars[i].textLeft = parent.bars[i].textLeft or parent.bars[i]:CreateFontString("Status", "OVERLAY", "GameFontNormal")
  parent.bars[i].textLeft:SetJustifyH("LEFT")
  parent.bars[i].textLeft:SetFontObject(GameFontWhite)
  skin.BarFont(parent.bars[i].textLeft)
  parent.bars[i].textLeft:SetParent(parent.bars[i])
  parent.bars[i].textLeft:ClearAllPoints()
  parent.bars[i].textLeft:SetPoint("LEFT", parent.bars[i], "LEFT", 5, .5)

  parent.bars[i].textRight = parent.bars[i].textRight or parent.bars[i]:CreateFontString("Status", "OVERLAY", "GameFontNormal")
  parent.bars[i].textRight:SetJustifyH("RIGHT")
  parent.bars[i].textRight:SetFontObject(GameFontWhite)
  skin.BarFont(parent.bars[i].textRight)
  parent.bars[i].textRight:SetParent(parent.bars[i])
  parent.bars[i].textRight:ClearAllPoints()
  parent.bars[i].textRight:SetPoint("RIGHT", parent.bars[i], "RIGHT", -5, .5)

  for _, field in pairs({"textRate", "textPercent"}) do
    local bar = parent.bars[i]
    bar[field] = bar[field] or bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    bar[field]:SetFontObject(GameFontWhite)
    skin.BarFont(bar[field])
    bar[field]:SetJustifyH("RIGHT")
    if ShaguDPS.classic then
      bar[field]:SetTextColor(1, 1, 1)
    end
  end

  -- classic: shadowed text, a dark track behind the bar and a hover glow
  local bar = parent.bars[i]
  if ShaguDPS.classic then
    bar.textLeft:SetTextColor(1, 1, 1)
    bar.textRight:SetTextColor(1, 1, 1)

    -- the track sits below the overheal bar, and follows the bar's visibility
    if not bar.track then
      bar.track = CreateFrame("Frame", nil, parent)
      bar.track:SetFrameLevel(1)
      bar.track.tex = bar.track:CreateTexture(nil, "BACKGROUND")
      bar.track.tex:SetAllPoints(bar.track)
      bar:SetScript("OnShow", function() this.track:Show() end)
      bar:SetScript("OnHide", function() this.track:Hide() end)
    end
    bar.track:SetAllPoints(bar)
    bar.track.tex:SetTexture(textures[config.texture] or textures[1])
    bar.track.tex:SetVertexColor(0.2, 0.2, 0.2, 0.35)
    if not bar:IsShown() then bar.track:Hide() end

    bar.glow = bar.glow or skin.Glow(bar, "OVERLAY", 0.35)
    bar.glow:Hide()
  end

  parent.bars[i]:EnableMouse(true)
  parent.bars[i]:SetScript("OnEnter", barTooltipShow)
  parent.bars[i]:SetScript("OnLeave", barTooltipHide)

  return parent.bars[i]
end

local function btnEnter()
  if this.tooltip then
    GameTooltip_SetDefaultAnchor(GameTooltip, this)
    for i, data in pairs(this.tooltip) do
      if type(data) == "string" then
        GameTooltip:AddLine(data)
      elseif type(data) == "table" then
        GameTooltip:AddDoubleLine(data[1], data[2])
      end
    end
    GameTooltip:Show()
  end

  if this.hoverOn then return this:hoverOn() end
  this:SetBackdropBorderColor(1,.8,0,1)
end

local function btnLeave()
  if this.tooltip then
    GameTooltip:Hide()
  end

  if this.hoverOff then return this:hoverOff() end
  this:SetBackdropBorderColor(.4,.4,.4,1)
end

local function announce(text)
  local type = tbc and ChatFrameEditBox:GetAttribute("chatType") or ChatFrameEditBox.chatType
  local language = tbc and ChatFrameEditBox:GetAttribute("language") or ChatFrameEditBox.language
  local channel = tbc and ChatFrameEditBox:GetAttribute("channelTarget") or ChatFrameEditBox.channelTarget
  local target = tbc and ChatFrameEditBox:GetAttribute("tellTarget") or ChatFrameEditBox.tellTarget

  if type == "WHISPER" then
    SendChatMessage(text, type, language, target)
  elseif type == "CHANNEL" then
    SendChatMessage(text, type, language, channel);
  else
    SendChatMessage(text, type, language);
  end
end

local function GetCaps(view, values)
  local values = values or {}

  -- reset/empty values
  values.best = 0
  values.all = 0
  values.persecond_best = 0
  values.persecond_all = 0
  values.effective_best = 0
  values.effective_all = 0
  values.effective_persecond_best = 0
  values.effective_persecond_all = 0

  for name, data in pairs(view) do
    local val = 0

    -- calculate normal values
    if data["_sum"] and data["_ctime"] then
      local time = ctime(data)
      values.all = values.all + data["_sum"]
      if data["_sum"] > values.best then
        values.best = data["_sum"]
      end

      values.persecond_all = values.persecond_all + data["_sum"] / time
      if data["_sum"] / time > values.persecond_best then
        values.persecond_best = data["_sum"] / time
      end
    end

    -- calculate effective values
    if data["_esum"] and data["_ctime"] then
      local time = ctime(data)
      values.effective_all = values.effective_all + data["_esum"]
      if data["_esum"] > values.effective_best then
        values.effective_best = data["_esum"]
      end

      values.effective_persecond_all = values.effective_persecond_all + data["_esum"] / time
      if data["_esum"] / time > values.effective_persecond_best then
        values.effective_persecond_best = data["_esum"] / time
      end
    end
  end

  return values
end

local function GetData(unitdata, values)
  local values = values or {}

  -- read normal values
  values.value = unitdata["_sum"]
  values.value_persecond = round(values.value / ctime(unitdata), 1)
  values.percent = values.value == 0 and 0 or round(values.value / values.all * 100,1)
  values.percent_persecond = values.value_persecond == 0 and 0 or round(values.value_persecond / values.persecond_all * 100, 1)

  -- read effective values
  if unitdata["_esum"] then
    values.effective_value = unitdata["_esum"]
    values.effective_value_persecond = round(values.effective_value / ctime(unitdata), 1)
    values.effective_percent = values.effective_value == 0 and 0 or round(values.effective_value / values.effective_all * 100, 1)
    values.effective_percent_persecond = values.effective_value_persecond == 0 and 0 or round(values.effective_value_persecond / values.effective_persecond_all * 100,1)
    values.uneffective_value = values.value - values.effective_value
    values.uneffective_value_persecond = values.value_persecond - values.effective_value_persecond
  else
    values.effective_value = 0
    values.effective_value_persecond = 0
    values.effective_percent = 0
    values.effective_percent_persecond = 0
    values.uneffective_value = 0
    values.uneffective_value_persecond = 0
  end

  -- threat percent of the tank
  values.threat_perc = window.FormatThreatPercent(unitdata["_perc"])
  values.threat_tps_short = window.FormatRate(unitdata["_tps"])
  values.percent_display = window.FormatThreatPercent(values.percent)
  values.effective_percent_display = window.FormatThreatPercent(values.effective_percent)

  -- short numbers for the bars
  values.value_short = short(values.value)
  if unitdata._minimum then
    values.value_short = short(unitdata._minimum) .. "-" .. values.value_short
  end
  values.persecond_short = window.FormatRate(values.value / ctime(unitdata))
  values.effective_short = short(values.effective_value)
  values.effective_persecond_short = window.FormatRate(values.effective_value / ctime(unitdata))
  values.uneffective_short = short(values.uneffective_value)
  local time = unitdata._time and math.floor(unitdata._time + .5)
  values.cause = unitdata._cause or time and string.format("%d:%02d", math.floor(time / 60), math.mod(time, 60)) or "-"

  -- check pet and detect owner/unit names
  local unitClasses = ShaguDPS.testMode and previewClasses or data.classes
  local class = unitClasses[values.name]
  local pet = class and not classes[class] and class ~= "__other__"
  local unit = pet and unitClasses[values.name] or values.name

  -- merge pet/owner strings if option is set
  if pet and unitdata._perc then
    -- a pet has its own threat, so it keeps its name there, merged or not
    values.name = string.gsub(values.name, "%s%(.-%)$", "") .. " (" .. unit .. ")"
  elseif config.merge_pets == 0 then
    -- "Wolf (Hunter)" becomes "Hunter - Wolf"
    local petname = pet and string.gsub(values.name, "%s%(.-%)$", "") or nil
    values.name = pet and unit .. " - " .. petname or unit
  else
    values.name = unit
  end

  values.class = not unitdata._pull and unitClasses[unit] or nil

  -- write color into view
  -- default to faded name colors
  local r, g, b = str2rgb(values.name)
  values.color = values.color or {}
  values.color.r = r / 4 + .4
  values.color.g = g / 4 + .4
  values.color.b = b / 4 + .4

  -- the pull aggro line is red
  if unitdata["_pull"] then
    values.color.r, values.color.g, values.color.b = .9, .15, .15
  end

  -- replace color by class colors if possible
  if classes[unitClasses[unit]] then
    -- set color to player class colors
    values.color.r = RAID_CLASS_COLORS[unitClasses[unit]].r
    values.color.g = RAID_CLASS_COLORS[unitClasses[unit]].g
    values.color.b = RAID_CLASS_COLORS[unitClasses[unit]].b

    if config.texture == 8 then
      local color = modern_colors[unitClasses[unit]]
      values.color.r, values.color.g, values.color.b = color[1], color[2], color[3]
    elseif config.pastel == 1 then
      values.color.r = (values.color.r + .5) * .5
      values.color.g = (values.color.g + .5) * .5
      values.color.b = (values.color.b + .5) * .5
    end
  end

  return values
end

local function Refresh(self, force, report)
  -- skip refreshs on legacy calls
  if not self or type(self) == "boolean" then return end
  if report and ShaguDPS.testMode then return end

  -- assign shortcuts
  local buttons = self.buttons
  local wid = self:GetID()
  -- rows to show; the hook on the title bar shows more for a moment
  local bars = self.peek or config[wid].bars or 8

  -- DPS and HPS windows of older versions become Damage and Heal
  local view = config[wid].view
  if view_merged[view] then config[wid].view = view_merged[view] end
  local template = view_templates[config[wid].view]
  local resume = view_templates[config[wid].resume]
  if resume and config[resume.setting] == 1 then
    config[wid].view, config[wid].resume = config[wid].resume, nil
    template = resume
  elseif not template then
    config[wid].view = 1
    template = view_templates[1]
  elseif template.setting and config[template.setting] ~= 1 then
    -- show Damage until the mode is turned on again
    config[wid].resume, config[wid].view = config[wid].view, 1
    template = view_templates[1]
  end

  -- config changes
  if force then
    skin.MeterPalette(self)
    if window.Visible() then
      self:Show()
    else
      self:Hide()
    end

    for _, button in pairs(buttons) do
      button.caption:SetTextColor(1,1,1,1)
    end

    if self.titleRule then
      if config.backdrop == 1 then self.titleRule:Show() else self.titleRule:Hide() end
    end

    -- update backdrop borders
    -- the strip behind the title goes with the backdrop
    if config.backdrop == 1 and not ShaguDPS.pixel then self.title:Show() else self.title:Hide() end

    if config.backdrop == 1 and ShaguDPS.pixel then
      self:SetBackdrop(skin.backdrop_pixel)
      self:SetBackdropColor(0, 0, 0, .8)
      self:SetBackdropBorderColor(.2, .2, .2, 1)
      self.border:SetBackdrop(nil)
    elseif config.backdrop == 1 and ShaguDPS.classic then
      local c = skin.colors
      self:SetBackdrop(skin.backdrop_window)
      self:SetBackdropColor(c.bg[1], c.bg[2], c.bg[3], .9)

      self.border:SetBackdrop(skin.backdrop_border)
      self.border:SetBackdropBorderColor(c.border[1], c.border[2], c.border[3], 1)
    elseif config.backdrop == 1 then
      -- window background
      self:SetBackdrop(backdrop_window)
      self:SetBackdropColor(.5,.5,.5,.5)

      -- window border
      self.border:SetBackdrop(backdrop_border)
      self.border:SetBackdropBorderColor(.7,.7,.7,1)
    else
      self:SetBackdrop(nil)
      self.border:SetBackdrop(nil)
    end

    -- update panel button appearance
    self["btn" .. template.button].caption:SetTextColor(1,.9,0,1)
    if config[wid].view == 6 then
      self[config[wid].dispels_received == 1 and "btnReceived" or "btnDone"].caption:SetTextColor(1,.9,0,1)
    elseif config[wid].view == 11 then
      self["btnCC" .. window.CCSide(config[wid])].caption:SetTextColor(1,.9,0,1)
    end

    -- a history fight that was dropped from the list falls back to current
    if config[wid].segment == 2 and not (ShaguDPS.fights and ShaguDPS.fights:Get(config[wid].fight)) then
      config[wid].segment = 1
    end

    if config[wid].segment == 0 then
      self.btnOverall.caption:SetTextColor(1,.9,0,1)
    elseif config[wid].segment == 1 then
      self.btnCurrent.caption:SetTextColor(1,.9,0,1)
    elseif config[wid].segment == 2 then
      local saved = ShaguDPS.fights:Get(config[wid].fight)
      self[saved.kill and "btnFights" or "btnWipes"].caption:SetTextColor(1,.9,0,1)
    end

    -- lock icon of the title row
    if self.btnLock then
      local locked = window.IsLocked(wid)
      self.btnLock.tex:SetTexture("Interface\\AddOns\\ShaguDPS\\img\\" .. (locked and "lock" or "unlock"))
      self.btnLock.tooltip = {
        locked and "Unlock Window" or "Lock Window",
        { "|cffffffffClick", "|cffaaaaaa" .. (locked and "Allow moving and resizing" or "Prevent moving and resizing") },
        { "|cffffffffShift-Click", "|cffaaaaaaDo this for all windows" },
      }
    end

    -- every bar gets the new looks, also the ones that are empty right now
    for i in pairs(self.bars) do CreateBar(self, i) end
    window.FitMenus(self)
    if config[wid].view == 5 then
      self[({ [2] = "btnTanking", [3] = "btnFollow" })[config[wid].threat] or "btnTarget"].caption:SetTextColor(1,.9,0,1)
    end
    if ShaguDPS.follow then ShaguDPS.follow:Update() end

    self:SetWidth(math.max(MIN_WIDTH, config[wid].width or MIN_WIDTH))
    self:SetHeight(config.height * bars + 22 + (bars == 0 and 2 or 3))
  end

  -- hidden windows catch up when they are shown again
  if not force and not report and not self:IsVisible() then
    self.needs_refresh = true
    return
  end

  -- pick the data of the view and segment
  local fight = config[wid].segment == 2 and ShaguDPS.fights and ShaguDPS.fights:ForWindow(config[wid])
  if config[wid].segment == 2 and not fight then config[wid].segment = 1 end

  local list = window.ThreatList(config[wid])
  if ShaguDPS.testMode then
    self.segment = PreviewSegment(config[wid].view, config[wid].dispels_received == 1, config[wid].cc_broken == 1, list == "tanking")
  elseif config[wid].view == 11 then
    self.segment = window.CCSegment(config[wid], fight)
  elseif config[wid].view == 6 then
    self.segment = window.GetDispelSegment(config[wid], fight)
  elseif template.data and fight then
    self.segment = fight[template.data] or empty_segment
  elseif template.data then
    self.segment = data[template.data][(config[wid].segment or 0)]
  elseif config[wid].view == 5 then
    self.segment = list and data[list] or data.threat
  end

  -- threat has no segments: the segment button names the target or the list instead
  local caption = SegmentName(config[wid])
  if config[wid].view == 5 then
    caption = window.ThreatCaption(list)
  elseif config[wid].view == 6 then
    caption = (config[wid].dispels_received == 1 and "Received: " or "Done: ") .. caption
  elseif config[wid].view == 11 then
    caption = window.CCSide(config[wid]) .. ": " .. caption
  end
  window.FitTitle(self, caption, template.button, force)

  -- hint while the list is empty
  if template.setting and not next(self.segment) then
    self.hint = self.hint or self:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    self.hint:SetPoint("TOPLEFT", self, "TOPLEFT", 8, -26)
    self.hint:SetJustifyH("LEFT")
    skin.Text(self.hint, 10)
    if template.empty then
      window.SetHint(self, window.ViewStatus(template, config[wid], fight) or template.empty)
    else
      window.SetHint(self, window.ThreatHint(list))
    end
    self.hint:Show()
  elseif self.hint then
    self.hint:Hide()
  end

  local sort = sort_algorithms[template.sort]

  -- report to chat if flag is set
  if report then
    local name = template.name
    if config[wid].view == 6 then name = name .. (config[wid].dispels_received == 1 and " Received" or " Done") end
    if config[wid].view == 11 then name = name .. " " .. window.CCSide(config[wid]) end
    local seg = list == "tanking" and "Tanking" or list == "follow" and (ShaguDPS.follow.mob or "Follow") or SegmentName(config[wid])
    if not list and config[wid].segment == 2 then
      local f = ShaguDPS.fights:Get(config[wid].fight)
      seg = seg .. (f.kill and " (kill, " or " (wipe, ") .. SecondsToTime(math.floor(f.duration)) .. ")"
    end
    announce("ShaguDPS - " .. seg .. " " .. name .. ":")
    local status = window.ViewStatus(template, config[wid], fight)
    if status then announce(status) end
  end

  -- load caps of the current view
  SetFightTime(config[wid].segment, config[wid])
  local cache
  if config[wid].view ~= 5 then
    cache = window.DisplaySnapshot(self.segment, sort)
    if window.PaintUnchanged(self, cache, fight_time, force, report) then return end
  else
    self.paintState = nil
  end
  -- clear previous results
  for id, bar in pairs(self.bars) do
    bar.wasShown = bar:IsShown()
    bar.lowerBar:Hide()
    bar:Hide()
  end

  self.values = self.GetCaps(self.segment, self.values)
  if list == "tanking" then self.values.best = 100 end
  -- Threat bypasses paint caching; its percentages/TPS can change independently.
  local keys, count
  if cache then keys, count = cache.keys, cache.count else
    cache = window.DisplaySnapshot(self.segment, sort)
    keys, count = cache.keys, cache.count
  end
  local first = self.scroll + 1
  local last = math.min(count, self.scroll + bars)
  if report then first, last = 1, math.min(count, math.max(last, 10)) end

  local columnWidths = {0, 0, 0}
  local smoothTarget
  if config[wid].view == 5 then
    smoothTarget = list or UnitGUID and UnitGUID("target") or UnitName("target")
  end

  -- only the units that get a bar (or a chat line) need their values read
  local own = not report and window.OwnRow(self, keys, last, count)
  for i = first, last do
    local place = i == last and own or i
    local name = keys[place]
    local unitdata = self.segment[name]

    -- attach name to values
    self.values.name = name

    -- load data values of the current unit
    self.values = self.GetData(unitdata, self.values)
    if unitdata._mob then window.TankedMob(self.values, unitdata) end

    local a = template.bar_string_params
    local bar = i - self.scroll
    if bar >= 1 and bar <= bars then
      self.bars[bar] = self.bars[bar] or CreateBar(self, bar)

      -- attach unit and titles to bar
      self.bars[bar].title = self.values.name
      self.bars[bar].unit = name

      window.SetBarValues(self.bars[bar], name, self.segment, config[wid].view, smoothTarget,
        self.values[template.bar_max], self.values[template.bar_val],
        template.bar_lower_max and self.values[template.bar_lower_max],
        template.bar_lower_val and self.values[template.bar_lower_val], force)

      -- enable lower bar if template requires it
      if template.bar_lower_max and template.bar_lower_val then
        self.bars[bar].lowerBar:Show()
      else
        self.bars[bar].lowerBar:Hide()
      end

      window.PaintBar(self.bars[bar], config[wid].view, name, self.values.color)
      self.bars[bar].label = place .. ". " .. self.values.name
      window.UpdateClassIcon(self.bars[bar], self.values.class)

      local row = self.bars[bar]
      local view = config[wid].view
      local showRate, showPct = window.ShowsNumbers(config[wid])

      row.textRight:SetText((unitdata._estimate and "~" or "") .. self.values[a[1]])
      local rate = (template.rate and showRate) and "(" .. self.values[a[2]] .. " " .. template.rate .. ")" or ""
      if unitdata._pull then rate = (unitdata._left and showRate) and "(+" .. short(unitdata._left) .. ")" or "" end
      if template.cause then rate = showRate and self.values.cause ~= "-" and "(" .. self.values.cause .. ")" or "" end
      if unitdata._mob then rate, showPct = "", true end
      row.textRate:SetText(rate)
      local percentage = (unitdata._pull or unitdata._mob) and self.values.threat_perc or self.values[a[3]]
      row.textPercent:SetText(showPct and not template.cause and ("[" .. percentage .. "%]") or "")
      for column, field in pairs({"textRight", "textRate", "textPercent"}) do
        local w = math.ceil(row[field]:GetStringWidth())
        if w > 0 then columnWidths[column] = math.max(columnWidths[column], w + 1) end
      end

      self.bars[bar]:Show()
    end

    -- report to chat if flag is set
    if report and i <= 10 then
      local c = template.chat_string_params or a
      local chat = string.format(template.chat_string,
        self.values[c[1]], self.values[c[2]], self.values[c[3]], self.values[c[4]], self.values[c[5]])
      if config[wid].view == 5 and unitdata._pull then
        chat = string.format("%s%s [%s%%]", self.values.value_short,
          unitdata._left and " (+" .. short(unitdata._left) .. ")" or "", self.values.threat_perc)
      end

      if unitdata._mob then chat = string.format("%s [%s%%]", unitdata._next, self.values.threat_perc) end

      announce(i .. ". " .. self.values.name .. " " .. chat)
    end
  end
  window.HoldColumns(self, columnWidths, force)
  window.FitColumns(self, bars, columnWidths)
  window.AlignValueColumns(self.bars, bars, columnWidths)
  window.ClipNames(self, bars)
end

local function Resize(self)
  local wid = self:GetID()
  local width = self:GetWidth()
  local height = self:GetTop() - self:GetBottom()
  local bars = (height - 22) / config.height
  bars = math.floor(bars)

  local changed = config[wid].width ~= width or config[wid].bars ~= bars
  config[wid].width = width
  config[wid].bars = bars
  -- the title and the columns follow the width right away
  if changed then self:Refresh() end
  return changed, width, height
end

-- docked windows follow while this one is resized
local function ResizeDocked(self)
  local changed, width, height = self:Resize()
  if self.sizedHeight == height and not changed then return end
  self.sizedHeight = height
  window.ShareSize(self:GetID())
  window.EachDocked(self:GetID(), function(i)
    if not window[i] then return end
    window[i]:SetWidth(width)
    window[i]:SetHeight(height)
    window[i]:Refresh()
  end)
end

-------------------------------------------------------------------------------
-- locks and docking
--
-- config[wid].locked is each window's own lock. config[wid].snap = { to, side }
-- docks a window to another one: it hangs from that window, so it moves along,
-- and all docked windows keep the same size.
-------------------------------------------------------------------------------

local SNAP_RANGE = 16
local opposite = { LEFT = "RIGHT", RIGHT = "LEFT", TOP = "BOTTOM", BOTTOM = "TOP" }

window.IsLocked = function(wid)
  return config[wid] and config[wid].locked == 1
end

-- config.lock tells if all of them are locked, for the settings and old versions
window.SyncLocks = function()
  local all = 1
  for i = 1, 10 do
    if config[i] and config[i].locked ~= 1 then all = 0 end
  end
  config.lock = all
  local check = ShaguDPS.settings.checks and ShaguDPS.settings.checks.lock
  if check then check:SetChecked(all == 1) end
end

window.LockAll = function(locked)
  for i = 1, 10 do
    if config[i] then config[i].locked = locked end
  end
  window.SyncLocks()
end

-- does this window hang from the other one, directly or through others?
local function HangsFrom(wid, other)
  for _ = 1, 10 do
    local snap = config[wid] and config[wid].snap
    if not snap then return nil end
    if snap.to == other then return true end
    wid = snap.to
  end
  return true
end

local function SideTaken(wid, side, ignore)
  local snap = config[wid].snap
  if snap and opposite[snap.side] == side then return true end
  for i = 1, 10 do
    local other = config[i] and i ~= ignore and config[i].snap
    if other and other.to == wid and other.side == side then return true end
  end
end

local function SavePosition(frame)
  local x, y = frame:GetCenter()
  if not x then return end
  if ShaguDPS.pixel and frame:GetLeft() and frame:GetTop() then
    x = x + skin.Round(frame:GetLeft()) - frame:GetLeft()
    y = y + skin.Round(frame:GetTop()) - frame:GetTop()
  end
  config[frame:GetID()].pos = { x, y }
end

local function Hang(frame, target, side)
  -- thin borders share one line; the others stand side by side
  local gap = ShaguDPS.pixel and config.backdrop == 1 and -skin.pixel or 0
  frame:ClearAllPoints()
  if side == "RIGHT" then
    frame:SetPoint("TOPLEFT", target, "TOPRIGHT", gap, 0)
  elseif side == "LEFT" then
    frame:SetPoint("TOPRIGHT", target, "TOPLEFT", -gap, 0)
  elseif side == "BOTTOM" then
    frame:SetPoint("TOPLEFT", target, "BOTTOMLEFT", 0, -gap)
  else
    frame:SetPoint("BOTTOMLEFT", target, "TOPLEFT", 0, gap)
  end
end

-- Go through everything docked to a window, near or far. "visit" gets the next
-- window, the one before it, and the side it is on.
local function EachDocked(wid, visit)
  local done = { [wid] = true }
  for _ = 1, 10 do
    for i = 1, 10 do
      local snap = config[i] and config[i].snap
      if snap and config[snap.to] then
        if done[snap.to] and not done[i] then
          done[i] = true
          visit(i, snap.to, snap.side)
        elseif done[i] and not done[snap.to] then
          done[snap.to] = true
          visit(snap.to, i, opposite[snap.side])
        end
      end
    end
  end
end

-- Hang every docked window on its neighbour. While one of them is resized, all
-- others hang from that one instead, so its corner stays under the mouse.
local sizing
window.Arrange = function()
  for i = 1, 10 do
    local snap = config[i] and config[i].snap
    if snap and window[i] then
      if not window[snap.to] or not config[snap.to] or not opposite[snap.side] or HangsFrom(snap.to, i) then
        config[i].snap = nil
      end
    end
  end

  if sizing then
    EachDocked(sizing, function(i) if window[i] then window[i]:ClearAllPoints() end end)
    EachDocked(sizing, function(i, to, side) if window[i] and window[to] then Hang(window[i], window[to], side) end end)
    return
  end

  -- let go of all of them first: two windows may never hang from each other
  for i = 1, 10 do
    if window[i] and config[i] and config[i].snap then window[i]:ClearAllPoints() end
  end
  for i = 1, 10 do
    local snap = window[i] and config[i] and config[i].snap
    if snap then Hang(window[i], window[snap.to], snap.side) end
  end
end

-- docked windows all have the size of this one
local function ShareSize(wid)
  EachDocked(wid, function(i)
    config[i].width, config[i].bars = config[wid].width, config[wid].bars
  end)
end

window.ShareSize, window.EachDocked = ShareSize, EachDocked

-- docks saved by an older version can still differ in size
window.MatchSizes = function()
  for i = 1, 10 do
    if config[i] and not config[i].snap then ShareSize(i) end
  end
end

local function PinTopLeft(frame)
  local left, top = frame:GetLeft(), frame:GetTop()
  if not left then return end
  frame:ClearAllPoints()
  frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
end

-- the closest free side of another window within reach of a dragged one
local function FindSnap(frame)
  if config.snap ~= 1 or IsShiftKeyDown() then return end
  local wid, best, to, side = frame:GetID(), SNAP_RANGE, nil, nil
  local left, right, top, bottom = frame:GetLeft(), frame:GetRight(), frame:GetTop(), frame:GetBottom()
  if not left then return end

  local function Try(i, name, distance, overlap)
    distance = math.abs(distance)
    -- both sides must be free: the other window's, and the one we dock with
    if overlap and distance < best and not SideTaken(i, name, wid) and not SideTaken(wid, opposite[name]) then best, to, side = distance, i, name end
  end

  for i = 1, 10 do
    local other = window[i]
    if other and i ~= wid and config[i] and other:IsVisible() and not HangsFrom(i, wid) then
      local l, r, t, b = other:GetLeft(), other:GetRight(), other:GetTop(), other:GetBottom()
      if l then
        local beside, above = top > b and bottom < t, right > l and left < r
        Try(i, "RIGHT", left - r, beside)
        Try(i, "LEFT", right - l, beside)
        Try(i, "BOTTOM", top - b, above)
        Try(i, "TOP", bottom - t, above)
      end
    end
  end
  return to, side
end

-- a gold line where the dragged window will dock
local snapHint
local function ShowSnapHint(to, side)
  if not to then
    if snapHint then snapHint:Hide() end
    return
  end
  if not snapHint then
    snapHint = CreateFrame("Frame", nil, UIParent)
    snapHint:SetFrameStrata("HIGH")
    snapHint.tex = snapHint:CreateTexture(nil, "OVERLAY")
    snapHint.tex:SetTexture("Interface\\BUTTONS\\WHITE8X8")
    snapHint.tex:SetVertexColor(1, .8, 0, .9)
    snapHint.tex:SetAllPoints(snapHint)
  end
  local target = window[to]
  snapHint:ClearAllPoints()
  if side == "LEFT" or side == "RIGHT" then
    snapHint:SetWidth(3)
    snapHint:SetPoint("TOP" .. side, target, "TOP" .. side, 0, 0)
    snapHint:SetPoint("BOTTOM" .. side, target, "BOTTOM" .. side, 0, 0)
  else
    snapHint:SetHeight(3)
    snapHint:SetPoint(side .. "LEFT", target, side .. "LEFT", 0, 0)
    snapHint:SetPoint(side .. "RIGHT", target, side .. "RIGHT", 0, 0)
  end
  snapHint:Show()
end

-- positions of all windows, so an undocked one stays where it was
local function SavePositions()
  for i = 1, 10 do
    if window[i] and config[i] then SavePosition(window[i]) end
  end
end

local function Dock(wid, to, side)
  config[wid].snap = { to = to, side = side }
  ShareSize(to)
  window.Refresh(true)
  SavePositions()
end

window.StartResize = function(frame)
  sizing = frame:GetID()
  PinTopLeft(frame)
  window.Arrange()
  frame.sizing = true
  frame:StartSizing("BOTTOMRIGHT")
end

window.StopResize = function(frame)
  frame:Resize()
  frame.sizing, frame.sizedHeight = nil, nil
  frame:StopMovingOrSizing()
  PinTopLeft(frame)
  ShareSize(frame:GetID())
  window.Refresh(true)
  SavePositions()
  -- back to hanging from the window they were docked to
  sizing = nil
  for i = 1, 10 do
    if window[i] and config[i] and not config[i].snap then window[i].LoadPosition() end
  end
  window.Arrange()
end

-------------------------------------------------------------------------------
-- the hook: drag it up from the title bar to see more of the list, let go and the
-- window is as it was. Nothing is saved, so it works on locked windows too.
-------------------------------------------------------------------------------

local function CountRows(frame)
  local count = 0
  for _ in pairs(frame.segment or {}) do count = count + 1 end
  return count
end

local function CursorPosition(frame)
  local x, y = GetCursorPosition()
  local scale = frame:GetEffectiveScale()
  return x / scale, y / scale
end

-- show the hook while the mouse is near the title and rows are out of sight
window.UpdateHook = function(frame)
  if frame.peek then return end
  local show
  local left = frame:GetLeft()
  if left and not frame.dragging and not frame.sizing and not frame.btnCurrent:IsShown() and not frame.btnTarget:IsShown() and not frame.btnDamage:IsShown() and not frame.btnPercent:IsShown() and not frame.btnRate:IsShown() then
    local x, y = CursorPosition(frame)
    local top = frame:GetTop()
    if x >= left and x <= frame:GetRight() and y >= top - 22 and y <= top + 14 then
      local wconfig = config[frame:GetID()]
      local count = CountRows(frame)
      -- the threat list only holds the rows we asked for, so a full one may have more
      show = count > wconfig.bars or (wconfig.view == 5 and count > 0 and count >= wconfig.bars)
    end
  end
  if show then frame.hook:Show() else frame.hook:Hide() end
end

window.StartPeek = function(frame)
  if frame.peek or not frame:GetLeft() then return end
  local _, y = CursorPosition(frame)
  frame.peek = config[frame:GetID()].bars
  frame.peekFrom, frame.peekBottom = y - frame:GetTop(), frame:GetBottom()
  frame.peekScroll, frame.scroll = frame.scroll, 0

  -- everything stays in place, only this window grows, from its bottom edge
  for i = 1, 10 do
    if window[i] and window[i] ~= frame then PinTopLeft(window[i]) end
  end
  local left = frame:GetLeft()
  frame:ClearAllPoints()
  frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, frame.peekBottom)
  frame:Refresh()
end

window.Peek = function(frame)
  local _, y = CursorPosition(frame)
  local lowest = config.height * config[frame:GetID()].bars + 25
  local all = config.height * CountRows(frame) + 25
  local screen = (UIParent:GetTop() or 768) - frame.peekBottom

  -- the top edge glides with the mouse, and a row shows as soon as it fits; past
  -- the last player there is nothing more to see
  local height = math.max(lowest, math.min(y - frame.peekFrom - frame.peekBottom, all, screen))
  if height == frame.peekHeight then return end
  frame.peekHeight = height
  frame:SetHeight(height)

  local rows = math.floor((height - 25) / config.height + .01)
  if rows ~= frame.peek then
    frame.peek = rows
    frame:Refresh()
  end

  -- a window above this one would shine through
  local left, right, top = frame:GetLeft(), frame:GetRight(), frame:GetTop()
  for i = 1, 10 do
    local other = window[i]
    if other and other ~= frame and other:GetLeft() then
      local covered = other:GetBottom() < top - 2 and other:GetBottom() > frame.peekBottom + 2
        and other:GetRight() > left + 2 and other:GetLeft() < right - 2
      other:SetAlpha(covered and 0 or 1)
    end
  end
end

window.StopPeek = function(frame)
  if not frame.peek then return end
  frame.peek, frame.peekHeight = nil, nil
  frame.scroll = frame.peekScroll or 0
  for i = 1, 10 do
    if window[i] then window[i]:SetAlpha(1) end
  end
  frame:Refresh(true)
  for i = 1, 10 do
    if window[i] and config[i] and not config[i].snap then window[i].LoadPosition() end
  end
  window.Arrange()
end

window.CreateHook = function(frame)
  local hook = CreateFrame("Button", nil, frame)
  frame.hook = hook
  hook:SetFrameStrata("HIGH")
  hook:SetWidth(44)
  hook:SetHeight(12)
  hook:SetPoint("BOTTOM", frame, "TOP", 0, -1)
  if ShaguDPS.pixel then
    skin.Box(hook, .95)
  else
    hook:SetBackdrop(backdrop)
    hook:SetBackdropColor(.1, .1, .1, 1)
    hook:SetBackdropBorderColor(.4, .4, .4, 1)
  end
  hook.lines = {}
  for i = 1, 2 do
    local line = hook:CreateTexture(nil, "OVERLAY")
    line:SetTexture("Interface\\BUTTONS\\WHITE8X8")
    line:SetVertexColor(.7, .7, .7, 1)
    line:SetWidth(18)
    line:SetHeight(1)
    line:SetPoint("CENTER", hook, "CENTER", 0, i == 1 and 1.5 or -1.5)
    hook.lines[i] = line
  end
  local function Paint(gold)
    for _, line in ipairs(hook.lines) do
      line:SetVertexColor(gold and 1 or .7, gold and .8 or .7, gold and 0 or .7, 1)
    end
  end
  hook:SetScript("OnEnter", function()
    Paint(true)
    if frame.peek then return end
    GameTooltip_SetDefaultAnchor(GameTooltip, hook)
    GameTooltip:AddLine("Show More")
    GameTooltip:AddLine("|cffffffffHold and drag up to see more players")
    GameTooltip:Show()
  end)
  hook:SetScript("OnLeave", function()
    if not frame.peek then Paint() end
    GameTooltip:Hide()
  end)
  hook:SetScript("OnMouseDown", function()
    GameTooltip:Hide()
    window.StartPeek(frame)
  end)
  hook:SetScript("OnMouseUp", function()
    window.StopPeek(frame)
    Paint()
  end)
  -- the window was hidden while someone held the hook
  hook:SetScript("OnHide", function() window.StopPeek(frame) end)
  hook:Hide()
end

-- a new window docks to the last one, on a side with room for it
local function DockNew(wid)
  if config.snap ~= 1 then return end
  local to
  for i = 1, 10 do
    if i ~= wid and window[i] and config[i] then to = i end
  end
  local target = to and window[to]
  if not target or not target:GetLeft() then return end
  local width, height = target:GetWidth(), target:GetHeight()
  local room = {
    { "BOTTOM", target:GetBottom() - height },
    { "LEFT", target:GetLeft() - width },
    { "RIGHT", (UIParent:GetRight() or 0) - target:GetRight() - width },
    { "TOP", (UIParent:GetTop() or 0) - target:GetTop() - height },
  }
  for _, side in ipairs(room) do
    if side[2] >= 0 and not SideTaken(to, side[1], wid) then
      config[wid].snap = { to = to, side = side[1] }
      return ShareSize(to)
    end
  end
end

local function CreateWindow(wid)
  -- create default config
  config[wid] = config[wid] or {}
  config[wid].bars = config[wid].bars or 8
  config[wid].width = math.max(MIN_WIDTH, config[wid].width or MIN_WIDTH)
  config[wid].segment = config[wid].segment or 1
  config[wid].view = config[wid].view or 1

  local frame = CreateFrame("Frame", "ShaguDPSWindow" .. (wid == 1 and "" or wid), UIParent)
  frame.scroll = 0
  frame.GetCaps = GetCaps
  frame.GetData = GetData
  frame.Refresh = Refresh
  frame.Resize = Resize

  frame.LoadPosition = function()
    if ShaguDPS_Config and ShaguDPS_Config[frame:GetID()] and ShaguDPS_Config[frame:GetID()].pos then
      -- load config position if existing
      frame:ClearAllPoints()
      frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", unpack(ShaguDPS_Config[frame:GetID()].pos))
    else
      -- use default window position
      frame:ClearAllPoints()
      frame:SetPoint("RIGHT", UIParent, "RIGHT", -100, -100)
    end
  end

  frame:SetID(wid)
  frame:EnableMouse(true)
  frame:EnableMouseWheel(1)
  frame:SetResizable(true)
  frame:SetMinResize(MIN_WIDTH, 22)
  frame:RegisterForDrag("LeftButton")
  frame:SetMovable(true)
  frame:SetScript("OnDragStart", function()
    if window.IsLocked(frame:GetID()) then return end
    -- windows docked to this one move along; this one comes loose
    config[frame:GetID()].snap = nil
    frame.dragging = true
    frame:StartMoving()
  end)

  frame:SetScript("OnDragStop", function()
    if not frame.dragging then return end
    frame.dragging = nil
    frame:StopMovingOrSizing()
    ShowSnapHint()
    local to, side = FindSnap(frame)
    if to then
      Dock(frame:GetID(), to, side)
    else
      SavePosition(frame)
      frame.LoadPosition()
      SavePositions()
    end
  end)

  frame:SetScript("OnMouseWheel", barScrollWheel)
  frame:SetClampedToScreen(true)

  frame:SetScript("OnUpdate", function()
    -- update config on resize
    if this.sizing then ResizeDocked(this) end

    if this.dragging then ShowSnapHint(FindSnap(this)) end
    if this.peek then window.Peek(this) end

    -- only check for updates every .2 seconds
    if ( this.tick or 1) > GetTime() then return else this.tick = GetTime() + .2 end

    window.UpdateHook(this)

    -- check for resize button
    if not window.IsLocked(this:GetID()) and MouseIsOver(this) then
      this.btnResize:SetAlpha(.5)
    else
      this.btnResize:SetAlpha(0)
    end

    -- refresh window if needed
    if this.needs_refresh then
      this.needs_refresh = nil
      this:Refresh()
    end
  end)

  frame:RegisterEvent("PLAYER_LOGIN")
  frame:SetScript("OnEvent", frame.LoadPosition)
  frame.LoadPosition()

  frame.title = frame:CreateTexture(nil, "NORMAL")
  frame.title:SetTexture(0,0,0,.6)
  frame.title:SetHeight(20)
  frame.title:SetPoint("TOPLEFT", 2, -2)
  frame.title:SetPoint("TOPRIGHT", -2, -2)

  frame.btnSegment = CreateFrame("Button", "ShaguDPSDamage", frame)
  frame.btnSegment:SetFrameStrata("MEDIUM")
  frame.btnSegment:SetHeight(16)
  frame.btnSegment:SetWidth(50)
  frame.btnSegment:SetBackdrop(backdrop)
  frame.btnSegment:SetBackdropColor(.2,.2,.2,1)
  frame.btnSegment:SetBackdropBorderColor(.4,.4,.4,1)

  frame.btnSegment.caption = frame.btnSegment:CreateFontString("ShaguDPSTitle", "OVERLAY", "GameFontWhite")
  skin.Text(frame.btnSegment.caption, 9)
  frame.btnSegment.caption:SetText("Overall")
  skin.Center(frame.btnSegment.caption)
  frame.btnSegment.tooltip = { "Select Segment", "|cffffffffPick what to show" }
  frame.btnSegment:SetScript("OnEnter", btnEnter)
  frame.btnSegment:SetScript("OnLeave", btnLeave)
  frame.btnSegment:SetScript("OnClick", function()
    local open = frame.btnCurrent:IsShown() or frame.btnTarget:IsShown()
    CloseMenus(frame)
    if not open then
      local wconfig = config[frame:GetID()]
      OpenMenu(frame, SegmentMenu(wconfig), frame.btnSegment, wconfig.view == 5 and frame.menuThreat or frame.menuSegment)
    end
  end)

  frame.btnMode = CreateFrame("Button", "ShaguDPSDamage", frame)
  frame.btnMode:SetPoint("LEFT", frame.btnSegment, "RIGHT", 1, 0)
  frame.btnMode:SetFrameStrata("MEDIUM")
  frame.btnMode:SetHeight(16)
  frame.btnMode:SetWidth(50)
  frame.btnMode:SetBackdrop(backdrop)
  frame.btnMode:SetBackdropColor(.2,.2,.2,1)
  frame.btnMode:SetBackdropBorderColor(.4,.4,.4,1)

  frame.btnMode.caption = frame.btnMode:CreateFontString("ShaguDPSTitle", "OVERLAY", "GameFontWhite")
  skin.Text(frame.btnMode.caption, 9)
  frame.btnMode.caption:SetText("Mode: Damage")
  skin.Center(frame.btnMode.caption)
  frame.btnMode.tooltip = {
    "Select Mode",
    { "|cffffffffClick", "|cffaaaaaaMore modes can be turned on in the settings" },
    { "|cffffffffRight-Click", "|cffaaaaaaNumbers on the bars of this window" },
  }
  frame.btnMode:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  frame.btnMode:SetScript("OnEnter", btnEnter)
  frame.btnMode:SetScript("OnLeave", btnLeave)
  frame.btnMode:SetScript("OnClick", function()
    if arg1 == "RightButton" then return window.ToggleNumbers(frame) end
    local open = frame.btnDamage:IsShown()
    CloseMenus(frame)
    if not open then
      OpenMenu(frame, ViewMenu(config[frame:GetID()]), frame.btnMode, frame.menuView)
    end
  end)

  for name, template in pairs(menubuttons) do
    frame["btn"..name] = CreateFrame("Button", "ShaguDPS" .. name, frame)

    local button = frame["btn"..name]
    local template = template
    local name = name

    button:SetFrameStrata("HIGH")
    button:SetHeight(16)
    button:SetWidth((template[4] == "segment" or template[4] == "threat") and 50 or 68)
    button:SetBackdrop(backdrop)
    button:SetBackdropColor(.2,.2,.2,1)
    button:SetBackdropBorderColor(.4,.4,.4,1)
    button:Hide()

    button.caption = button:CreateFontString("ShaguDPS"..name.."Title", "OVERLAY", "GameFontWhite")
    skin.Text(button.caption, 9)
    button.caption:SetText(template[5] or name)
    skin.Center(button.caption)
    button.tooltip = { template[2], template[3] }
    button:SetScript("OnEnter", btnEnter)
    button:SetScript("OnLeave", btnLeave)
    button:SetScript("OnClick", function()
      if name == "Fights" or name == "Wipes" then return frame:ToggleFightList(name == "Wipes") end
      if template[4] == "numbers" then return window.SetNumbers(frame, name) end

      config[frame:GetID()][template[4]] = template[1]
      if template[4] == "view" then config[frame:GetID()].resume = nil end
      if name == "Follow" then ShaguDPS.follow:Pick() end
      if template[4] == "dispels_received" then config[frame:GetID()].view = 6 end
      if template[4] == "cc_broken" then config[frame:GetID()].view = 11 end

      frame.scroll = 0
      frame:Refresh(true)
      CloseMenus(frame)
    end)
  end

  frame.btnAnnounce = CreateFrame("Button", "ShaguDPSReset", frame)
  frame.btnAnnounce:SetPoint("LEFT", frame.title, "LEFT", 2, 0)
  frame.btnAnnounce:SetFrameStrata("MEDIUM")
  frame.btnAnnounce:SetHeight(16)
  frame.btnAnnounce:SetWidth(16)
  frame.btnAnnounce:SetBackdrop(backdrop)
  frame.btnAnnounce:SetBackdropColor(.2,.2,.2,1)
  frame.btnAnnounce:SetBackdropBorderColor(.4,.4,.4,1)
  frame.btnAnnounce.tooltip = {
    "Send to Chat",
    { "|cffffffffClick", "|cffaaaaaaAsk to anounce all data."},
    { "|cffffffffShift-Click", "|cffaaaaaaAnnounce all data."},
  }

  frame.btnAnnounce.tex = frame.btnAnnounce:CreateTexture()
  frame.btnAnnounce.tex:SetWidth(10)
  frame.btnAnnounce.tex:SetHeight(10)
  frame.btnAnnounce.tex:SetPoint("CENTER", 0, 0)
  frame.btnAnnounce.tex:SetTexture("Interface\\AddOns\\ShaguDPS" .. (tbc and "-tbc" or "") .. "\\img\\announce")
  frame.btnAnnounce:SetScript("OnEnter", btnEnter)
  frame.btnAnnounce:SetScript("OnLeave", btnLeave)
  frame.btnAnnounce:SetScript("OnClick", function()
    if ShaguDPS.testMode then return end
    if IsShiftKeyDown() then
      -- reload / anounce
      frame:Refresh(nil, true)
    else
      local ctype = tbc and ChatFrameEditBox:GetAttribute("chatType") or ChatFrameEditBox.chatType
      local color = chatcolors[ctype]
      if not color then color = "|cff00FAF6" end

      local name = view_templates[config[frame:GetID()].view].name
      local text = "Post |cffffdd00" .. name .. "|r data into /" .. color..string.lower(ctype) .. "|r?"

      local dialog = StaticPopupDialogs["SHAGUMETER_QUESTION"]
      dialog.text = text

      dialog.OnAccept = function() frame:Refresh(nil, true) end
      StaticPopup_Show("SHAGUMETER_QUESTION")
    end
  end)

  frame.btnSettings = CreateFrame("Button", "ShaguDPSReset", frame)
  frame.btnSettings:SetPoint("LEFT", frame.btnAnnounce, "RIGHT", 1, 0)
  frame.btnSettings:SetFrameStrata("MEDIUM")
  frame.btnSettings:SetHeight(16)
  frame.btnSettings:SetWidth(16)
  frame.btnSettings:SetBackdrop(backdrop)
  frame.btnSettings:SetBackdropColor(.2,.2,.2,1)
  frame.btnSettings:SetBackdropBorderColor(.4,.4,.4,1)
  frame.btnSettings.tooltip = {
    "Settings",
    "|cffffffffShow Configuration Window"
  }

  frame.btnSegment:SetPoint("LEFT", frame.btnSettings, "RIGHT", 2, 0)

  frame.btnSettings.tex = frame.btnSettings:CreateTexture()
  frame.btnSettings.tex:SetWidth(10)
  frame.btnSettings.tex:SetHeight(10)
  frame.btnSettings.tex:SetPoint("CENTER", 0, 0)
  frame.btnSettings.tex:SetTexture("Interface\\AddOns\\ShaguDPS" .. (tbc and "-tbc" or "") .. "\\img\\settings")
  frame.btnSettings:SetScript("OnEnter", btnEnter)
  frame.btnSettings:SetScript("OnLeave", btnLeave)
  frame.btnSettings:SetScript("OnClick", function()
    if ShaguDPS.settings:IsShown() then
      ShaguDPS.settings:Hide()
    else
      ShaguDPS.settings:Show()
    end
  end)

  frame.btnReset = CreateFrame("Button", "ShaguDPSReset", frame)
  frame.btnReset:SetPoint("RIGHT", frame.title, "RIGHT", -2, 0)
  frame.btnReset:SetFrameStrata("MEDIUM")
  frame.btnReset:SetHeight(16)
  frame.btnReset:SetWidth(16)
  frame.btnReset:SetBackdrop(backdrop)
  frame.btnReset:SetBackdropColor(.2,.2,.2,1)
  frame.btnReset:SetBackdropBorderColor(.4,.4,.4,1)
  frame.btnReset.tooltip = {
    "Reset Data",
    { "|cffffffffClick", "|cffaaaaaaAsk to reset all data."},
    { "|cffffffffShift-Click", "|cffaaaaaaReset all data."},
  }

  frame.btnReset.tex = frame.btnReset:CreateTexture()
  frame.btnReset.tex:SetWidth(10)
  frame.btnReset.tex:SetHeight(10)
  frame.btnReset.tex:SetPoint("CENTER", 0, 0)
  frame.btnReset.tex:SetTexture("Interface\\AddOns\\ShaguDPS" .. (tbc and "-tbc" or "") .. "\\img\\reset")
  frame.btnReset:SetScript("OnEnter", btnEnter)
  frame.btnReset:SetScript("OnLeave", btnLeave)
  frame.btnReset:SetScript("OnClick", function()
    if ShaguDPS.testMode then return end
    if IsShiftKeyDown() then
      ResetData()
    else
      local dialog = StaticPopupDialogs["SHAGUMETER_QUESTION"]
      dialog.text = "Do you wish to reset the data?"
      dialog.OnAccept = ResetData
      StaticPopup_Show("SHAGUMETER_QUESTION")
    end
  end)

  frame.btnWindow = CreateFrame("Button", "ShaguDPSReset", frame)
  frame.btnWindow:SetPoint("RIGHT", frame.btnReset, "LEFT", -1, 0)
  frame.btnWindow:SetFrameStrata("MEDIUM")
  frame.btnWindow:SetHeight(16)
  frame.btnWindow:SetWidth(16)
  frame.btnWindow:SetBackdrop(backdrop)
  frame.btnWindow:SetBackdropColor(.2,.2,.2,1)
  frame.btnWindow:SetBackdropBorderColor(.4,.4,.4,1)

  frame.btnWindow.tex = frame.btnWindow:CreateTexture()
  frame.btnWindow.tex:SetWidth(10)
  frame.btnWindow.tex:SetHeight(10)
  frame.btnWindow.tex:SetPoint("CENTER", 0, 0)

  if frame:GetID() == 1 then
    frame.btnWindow.tex:SetTexture("Interface\\AddOns\\ShaguDPS" .. (tbc and "-tbc" or "") .. "\\img\\plus")
    frame.btnWindow.tooltip = {
      "New Window",
      "|cffffffffCreate a new window"
    }

    frame.btnWindow:SetScript("OnClick", function()
      for i=1,10 do
        if not ShaguDPS.window[i] then
          -- new windows start with the size and view of the first one
          config[i] = {
            width = config[1].width, bars = config[1].bars,
            view = config[1].view, segment = config[1].segment,
            dispels_received = config[1].dispels_received, cc_broken = config[1].cc_broken,
            threat = config[1].threat,
          }

          ShaguDPS.window[i] = CreateWindow(i)
          DockNew(i)
          window.SyncLocks()
          ShaguDPS.window.Refresh(true)
          SavePositions()
          return
        end
      end
    end)
  else
    frame.btnWindow.tex:SetTexture("Interface\\AddOns\\ShaguDPS" .. (tbc and "-tbc" or "") .. "\\img\\minus")
    frame.btnWindow.tooltip = {
      "Remove Window",
      "|cffffffffDelete this window"
    }

    frame.btnWindow:SetScript("OnClick", function()
      local wid = frame:GetID()
      -- windows docked to this one stay where they are
      SavePositions()
      for i = 1, 10 do
        if config[i] and config[i].snap and config[i].snap.to == wid then
          config[i].snap = nil
          if window[i] then window[i].LoadPosition() end
        end
      end
      window[wid]:Hide()
      window[wid] = nil
      config[wid] = nil
      window.SyncLocks()
      window.Refresh(true)
    end)
  end

  frame.btnWindow:SetScript("OnEnter", btnEnter)
  frame.btnWindow:SetScript("OnLeave", btnLeave)

  -- lock / unlock this window, or all of them
  frame.btnLock = CreateFrame("Button", nil, frame)
  frame.btnLock:SetPoint("RIGHT", frame.btnWindow, "LEFT", -1, 0)
  frame.btnLock:SetFrameStrata("MEDIUM")
  frame.btnLock:SetHeight(16)
  frame.btnLock:SetWidth(16)
  frame.btnLock:SetBackdrop(backdrop)
  frame.btnLock:SetBackdropColor(.2,.2,.2,1)
  frame.btnLock:SetBackdropBorderColor(.4,.4,.4,1)

  frame.btnLock.tex = frame.btnLock:CreateTexture()
  frame.btnLock.tex:SetWidth(10)
  frame.btnLock.tex:SetHeight(10)
  frame.btnLock.tex:SetPoint("CENTER", 0, 0)
  frame.btnLock.tex:SetTexture("Interface\\AddOns\\ShaguDPS\\img\\unlock")
  frame.btnLock:SetScript("OnEnter", btnEnter)
  frame.btnLock:SetScript("OnLeave", btnLeave)
  frame.btnLock:SetScript("OnClick", function()
    local locked = window.IsLocked(frame:GetID()) and 0 or 1
    if IsShiftKeyDown() then
      window.LockAll(locked)
    else
      config[frame:GetID()].locked = locked
      window.SyncLocks()
    end
    window.Refresh(true)

    -- show the new state right away while the mouse is still on it
    GameTooltip:Hide()
    btnEnter()
  end)

  -- list of past boss fights, opened from the "Fights" entry
  frame.fightList = CreateFrame("Frame", nil, frame)
  frame.fightList:SetFrameStrata("HIGH")
  frame.fightList:SetWidth(150)
  frame.fightList:Hide()
  frame.fightList.entries = {}
  frame.fightList.fights = {}
  frame.btnFights:SetScript("OnHide", function() frame.fightList:Hide() end)
  frame.btnWipes:SetScript("OnHide", function() frame.fightList:Hide() end)

  frame.ToggleFightList = function(self, wipes)
    local list = self.fightList
    if list:IsShown() and list.wipes == wipes then return list:Hide() end
    list.wipes = wipes

    local fights = list.fights
    while table.getn(fights) > 0 do table.remove(fights) end
    if ShaguDPS.fights then
      for _, fight in ipairs(ShaguDPS.fights.list) do
        if (not fight.kill) == wipes then table.insert(fights, fight) end
      end
    end
    local count = math.max(1, table.getn(fights))

    for i = 1, math.max(count, table.getn(list.entries)) do
      local entry = list.entries[i]
      if not entry and i <= count then
        entry = CreateFrame("Button", nil, list)
        entry:SetHeight(14)
        entry:SetPoint("TOPLEFT", list, "TOPLEFT", 6, -6 - (i - 1) * 14)
        entry:SetPoint("TOPRIGHT", list, "TOPRIGHT", -6, -6 - (i - 1) * 14)
        entry.caption = entry:CreateFontString(nil, "OVERLAY", "GameFontWhite")
        skin.Text(entry.caption, 9)
        entry.caption:SetPoint("LEFT", entry, "LEFT", 2, 0)
        entry.caption:SetJustifyH("LEFT")
        entry.time = entry:CreateFontString(nil, "OVERLAY", "GameFontWhite")
        skin.Text(entry.time, 9)
        entry.time:SetPoint("RIGHT", entry, "RIGHT", -2, 0)
        entry.time:SetJustifyH("RIGHT")
        if ShaguDPS.classic then
          skin.Font(entry.caption, 9)
          skin.Font(entry.time, 9)
          skin.MenuEntry(entry)
        end
        entry:SetScript("OnEnter", btnEnter)
        entry:SetScript("OnLeave", btnLeave)
        entry:SetScript("OnClick", function()
          if not this.id then return end
          config[self:GetID()].segment = 2
          config[self:GetID()].fight = this.id
          self.scroll = 0
          CloseMenus(self)
          self:Refresh(true)
        end)
        list.entries[i] = entry
      end

      if entry then
        local fight = fights[i]
        if i > count then
          entry:Hide()
        elseif not fight then
          entry.id = nil
          entry.tooltip = nil
          entry.caption:SetText(wipes and "|cff888888No boss wipes yet" or "|cff888888No boss kills yet")
          entry.time:SetText("")
          entry:Show()
        else
          local selected = config[self:GetID()].segment == 2 and config[self:GetID()].fight == fight.id
          local color = selected and "|cffffd100" or (fight.kill and "|cffffffff" or "|cffaaaaaa")
          entry.id = fight.id
          entry.caption:SetText(color .. fight.name .. (fight.kill and "" or " |cff888888(wipe)"))
          entry.time:SetText("|cffaaaaaa" .. string.format("%d:%02d", math.floor(fight.duration / 60), math.mod(math.floor(fight.duration), 60)))
          entry.tooltip = { fight.name, { "|cffffffff" .. (fight.kill and "Kill" or "Wipe"), "|cffaaaaaaended " .. (fight.ended or "") } }
          entry:Show()
        end
      end
    end

    -- as wide as the longest name with its time
    local widest = 138
    for i = 1, count do
      local entry = list.entries[i]
      widest = math.max(widest, entry.caption:GetStringWidth() + entry.time:GetStringWidth() + 14)
    end
    list:SetWidth(widest + 12)

    local height = count * 14 + 12
    list:SetHeight(height)

    -- keep the whole list on the screen: move it up when it would end below
    -- the screen, and open it to the left when there is no room on the right
    local button = wipes and self.btnWipes or self.btnFights
    local bottom = self:GetTop() - TITLE_CENTER + button.offset + 10 - height
    local y = 2 + math.max(0, 4 - bottom)
    -- UIParent:GetWidth() ignores the UI scale, GetRight() doesn't
    local right = self.btnSegment:GetCenter() + button:GetWidth() / 2 + 4 + list:GetWidth()
    list:ClearAllPoints()
    if right > math.max(UIParent:GetRight() or 0, self:GetRight()) then
      list:SetPoint("TOPRIGHT", button, "TOPLEFT", -4, y)
    else
      list:SetPoint("TOPLEFT", button, "TOPRIGHT", 4, y)
    end

    if ShaguDPS.classic then
      skin.Panel(list)
    elseif ShaguDPS.pixel then
      skin.Box(list, .95)
    else
      list:SetBackdrop(backdrop)
      list:SetBackdropColor(.2,.2,.2,1)
      list:SetBackdropBorderColor(.4,.4,.4,1)
    end
    list:Show()
  end

  frame.btnResize = CreateFrame("Frame", nil, frame)
  frame.btnResize:SetPoint("BOTTOMRIGHT", -3, 3)
  frame.btnResize:SetWidth(12)
  frame.btnResize:SetHeight(12)
  frame.btnResize:EnableMouse(1)
  frame.btnResize.tex = frame.btnResize:CreateTexture(nil, "BACKGROUND")
  frame.btnResize.tex:SetAllPoints()
  frame.btnResize.tex:SetTexture("Interface\\AddOns\\ShaguDPS" .. (tbc and "-tbc" or "") .. "\\img\\resize")
  frame.btnResize:SetFrameLevel(50)
  frame.btnResize:SetScript("OnMouseDown", function()
    if not this:GetParent().sizing and not window.IsLocked(frame:GetID()) then
      window.StartResize(frame)
    end
  end)

  frame.btnResize:SetScript("OnMouseUp", function()
    if frame.sizing then window.StopResize(frame) end
  end)

  frame.border = CreateFrame("Frame", "ShaguDPSBorder", frame)
  frame.border:ClearAllPoints()
  frame.border:SetPoint("TOPLEFT", frame, "TOPLEFT", -1,1)
  frame.border:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 1,-1)
  frame.border:SetFrameLevel(100)

  window.CreateHook(frame)

  frame.bars = {}
  frame.values = {}
  frame.buttons = {}
  for name in pairs(menubuttons) do
    table.insert(frame.buttons, frame["btn" .. name])
  end

  table.insert(parser.callbacks.refresh, function()
    frame.needs_refresh = true
  end)

  if ShaguDPS.classic then window.ApplyClassic(frame) end
  if ShaguDPS.pixel then window.ApplyPixel(frame) end

  return frame
end

-- classic theme: no boxes around the title buttons, gold text and icons,
-- a silver rule under the title and the dropdown lists as tooltip panels
window.ApplyClassic = function(frame)
  if frame.classic then return end
  frame.classic = true

  frame.title:SetTexture(0, 0, 0, 0)

  frame.titleRule = skin.Rule(frame)
  frame.titleRule:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -21)
  frame.titleRule:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -6, -21)
  frame.titleRule:SetFrameLevel(frame:GetFrameLevel() + 3)
  skin.MeterPalette(frame)

  skin.IconButton(frame.btnAnnounce)
  skin.IconButton(frame.btnSettings)
  skin.IconButton(frame.btnReset)
  skin.IconButton(frame.btnWindow)
  skin.IconButton(frame.btnLock)
  skin.TextButton(frame.btnSegment, 10)
  skin.TextButton(frame.btnMode, 10)

  -- one tooltip panel behind each dropdown list
  local function MenuPanel(first)
    local panel = CreateFrame("Frame", nil, frame)
    panel:SetFrameStrata("HIGH")
    panel:SetFrameLevel(first:GetFrameLevel() > 1 and first:GetFrameLevel() - 1 or 1)
    skin.Panel(panel)
    panel:Hide()

    first:SetScript("OnShow", function() panel:Show() end)
    first:SetScript("OnHide", function() panel:Hide() end)
    return panel
  end

  frame.menuSegment = MenuPanel(frame.btnCurrent)
  frame.menuThreat = MenuPanel(frame.btnTarget)
  frame.menuView = MenuPanel(frame.btnDamage)
  frame.menuNumbers = MenuPanel(frame.btnPercent)
  frame.btnRate:SetScript("OnShow", function() frame.menuNumbers:Show() end)
  frame.btnRate:SetScript("OnHide", function() frame.menuNumbers:Hide() end)

  for name in pairs(menubuttons) do
    local button = frame["btn" .. name]
    button:SetFrameLevel(frame.menuView:GetFrameLevel() + 2)
    skin.MenuEntry(button)
  end
end

-- thin border theme: small boxed buttons, and menu entries that share their lines
window.ApplyPixel = function(frame)
  if frame.pixel then return end
  frame.pixel = true
  skin.Box(frame.hook, .95)

  for _, name in ipairs({ "Announce", "Settings", "Reset", "Window", "Lock", "Segment", "Mode" }) do
    local button = frame["btn" .. name]
    button:SetHeight(14)
    if button.tex then button:SetWidth(14) end
    skin.Box(button)
  end

  for name in pairs(menubuttons) do
    frame["btn" .. name]:SetHeight(14 + skin.pixel)
    skin.Box(frame["btn" .. name], .95)
  end
end

-- the theme is known once the saved variables are loaded
window.ApplyTheme = function()
  if ShaguDPS.pixel then skin.UsePixel() end
  for i=1,10 do
    if window[i] and ShaguDPS.classic then window.ApplyClassic(window[i]) end
    if window[i] and ShaguDPS.pixel then window.ApplyPixel(window[i]) end
  end
end

-- make sure to always create first window
window[1] = window[1] or CreateWindow(1)

-- update all available windows
window.Refresh = function(force, report)
  for i=1,10 do
    if config[i] then
      window[i] = window[i] or CreateWindow(i)
      window[i]:Refresh(force, report)
    end
  end
  if force then window.Arrange() end
end

window.Refresh(true)
