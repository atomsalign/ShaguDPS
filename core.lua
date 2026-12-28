if ShaguDPS_Classic then setfenv(1, ShaguDPS_Classic) end   -- 1.14.2, see Classic.lua
ShaguDPS = {}

-- initialize default question dialog
StaticPopupDialogs["SHAGUMETER_QUESTION"] = {
  button1 = YES,
  button2 = NO,
  timeout = 0,
  whileDead = 1,
  hideOnEscape = 1,
}

-- list of available statusbar textures
local textures = {
  "Interface\\BUTTONS\\WHITE8X8",
  "Interface\\TargetingFrame\\UI-StatusBar",
  "Interface\\Tooltips\\UI-Tooltip-Background",
  "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar",
  "Interface\\AddOns\\ShaguDPS\\img\\bars\\Gloss",
  "Interface\\AddOns\\ShaguDPS\\img\\bars\\Velvet",
  "Interface\\AddOns\\ShaguDPS\\img\\bars\\Matte",
  "Interface\\AddOns\\ShaguDPS\\img\\bars\\Satin",
  "Interface\\AddOns\\ShaguDPS\\img\\bars\\Brushed",
  "Interface\\AddOns\\ShaguDPS\\img\\bars\\Sheer",
  "Interface\\AddOns\\ShaguDPS\\img\\bars\\Stripes",
  "Interface\\AddOns\\ShaguDPS\\img\\bars\\Underline",
  "Interface\\AddOns\\ShaguDPS\\img\\bars\\Halo",
  "Interface\\AddOns\\ShaguDPS\\img\\bars\\Ember",
  "Interface\\AddOns\\ShaguDPS\\img\\bars\\Rim",
  "Interface\\AddOns\\ShaguDPS\\img\\bars\\Dusk",
  "Interface\\AddOns\\ShaguDPS\\img\\bars\\Sheen",
  "Interface\\AddOns\\ShaguDPS\\img\\bars\\Mist",
}

-- names of the textures above, as the settings show them
local texture_names = {
  "Flat", "Blizzard", "Tooltip", "Skill Bar",
  "Gloss", "Velvet", "Matte", "Satin",
  "Brushed", "Sheer", "Stripes", "Underline", "Halo", "Ember", "Rim", "Dusk", "Sheen", "Mist",
}

-- a basic rounding function
local function round(input, places)
  if not places then places = 0 end
  if type(input) == "number" and type(places) == "number" then
    local pow = 1
    for i = 1, places do pow = pow * 10 end
    return floor(input * pow + 0.5) / pow
  end
end

local function expansion()
  local _, _, _, client = GetBuildInfo()
  client = client or 11200

  -- detect client expansion
  if client >= 20000 and client <= 20400 then
    return "tbc"
  elseif client >= 30000 and client <= 30300 then
    return "wotlk"
  else
    return "vanilla"
  end
end

-- shared variables
local data = {
  damage = {
    [0] = {}, -- overall
    [1] = {}, -- current
  },

  heal = {
    [0] = {}, -- overall
    [1] = {}, -- current
  },

  classes = {},
}

-- default config
local config = {
  -- size
  height = 15,
  spacing = 0,
  -- text on the bars; titles, menus and settings follow it. 1.14.2 draws text smaller.
  font_size = CLASSIC_CLIENT and 12 or 11,

  -- tracking
  track_all_units = 0,
  merge_pets = 1,
  source = 1,     -- 1: auto, 2: ClassicAPI, 3: Nampower, 4: chat combat log
  time_mode = 0,  -- 0: active time per unit, 1: fight duration for everyone

  -- boss fights kept in the history
  saved_fights = 12,
  saved_wipes = 4,

  -- optional modes; a mode that is off records nothing
  view_threat = 0,
  threat_outsiders = 1, -- also list players outside the group
  view_dispels = 0,
  view_taken = 0,
  view_targets = 0,
  view_interrupts = 0,
  view_deaths = 0,
  view_cc = 0,
  absorbs = 0,       -- damage that shields absorb counts as healing

  -- appearance
  visible = 1,
  backdrop = 1,
  texture = 2,
  pastel = 0,
  class_icons = 1,
  smooth_bars = 0,
  smooth_threat = 0,
  threat_pets = 1,   -- pets on the threat list, estimated when the server leaves them out
  threat_self = 1,   -- your own bar on the threat list: off, or one of own_colors
  threat_warning = 0, -- off, then 80% through 100% in five-point steps
  threat_sound = 0,
  threat_flash = 0,
  lock = 0,       -- 1 when every window is locked; each window has its own lock
  snap = 1,       -- windows dock to each other when dropped close by
  theme = 1,      -- 0: original flat look, 1: classic Blizzard look, 2: thin border
  show_dps = 1,     -- per second values: DPS, HPS and DTPS
  show_tps = 1,     -- threat per second, and the threat left before a pull
  show_percent = 1,
  show_self = 0,     -- you get the last row when you rank below the window
  minimap = 1,       -- the button on the minimap, and its place in degrees
  minimap_angle = 215,
  hide_combat = 0,   -- hide the windows out of combat
  show_in = 0,       -- show the windows 0: always, 1: in a group, 2: in a raid, 3: in an instance
  ask_reset = 0,     -- offer a reset when you join a group
}

local internals = {
  ["_sum"] = true,
  ["_ctime"] = true,
  ["_tick"] = true,
  ["_esum"] = true,
  ["_effective"] = true,
  ["_hits"] = true,
  -- threat view
  ["_perc"] = true,
  ["_tank"] = true,
  ["_melee"] = true,
  ["_tps"] = true,
  ["_pull"] = true,
  ["_minimum"] = true,
  ["_left"] = true,
  ["_auras"] = true,
  ["_abilities"] = true,
  ["_players"] = true,
  -- absorbs and deaths
  ["_absorb"] = true,
  ["_guess"] = true,
  ["_deaths"] = true,
  ["_cause"] = true,
  ["_estimate"] = true,
  -- crowd control
  ["_time"] = true,
}

-- create core component frames
local settings = CreateFrame("Frame", nil, UIParent)
local parser = CreateFrame("Frame")
local window = {}

-- make everything public
ShaguDPS.data = data
ShaguDPS.config = config
ShaguDPS.textures = textures
ShaguDPS.texture_names = texture_names
ShaguDPS.window = window
ShaguDPS.settings = settings
ShaguDPS.internals = internals
ShaguDPS.parser = parser
ShaguDPS.round = round

-- neon colors that no class has, to find yourself on the threat list
ShaguDPS.own_colors = { { 1, 0, 1 }, { .1, 1, 0 }, { 0, 1, 1 }, { .85, 1, 0 } }
ShaguDPS.expansion = expansion

-- the theme is read once when the frames are built, so switching it needs a reload
StaticPopupDialogs["SHAGUDPS_RELOAD"] = {
  text = "ShaguDPS: the new theme needs a UI reload. Reload now?",
  button1 = ACCEPT,
  button2 = CANCEL,
  OnAccept = function() ReloadUI() end,
  timeout = 0,
  whileDead = 1,
  hideOnEscape = 1,
}

-- the active theme: nil until the saved variables are loaded, then true for the
-- classic look. Frames built before that get their skin once it is known.
ShaguDPS.classic = nil
-- true for the thin border look (one pixel lines, like pfUI)
ShaguDPS.pixel = nil
