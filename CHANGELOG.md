# Changelog

All notable changes to ShaguDPS. Release notes with install steps and
validation details for 4.5 and 4.6 are in [docs/](docs/).

Dates reflect the first appearance of each version in this repository's Git history.
Older entries remain undated where that history does not establish a date.

## 4.7.5 — 2027-01-02

New, from OEVG's 4.7. Click the left name in the title of a threat window:

- *Tanking* lists the mobs on you and who is closest to pulling each one.
- *Follow* shows the threat on another player's target. Target the tank first. Both of you need
  this version, OEVG's 4.7 or a TWThreat with healer mode.
- Current and Overall survive a reload, relog or disconnect of up to an hour.

Changed:

- *Hide Out Of Combat* skips dungeons, raids and battlegrounds. Your windows stay between pulls.

Fixes from OEVG's 4.7:

- Threat: the list no longer freezes when you pull up the hook. The server sends 15 players at most.
- Bosses: pull one during trash and it gets its own segment. Needs ClassicAPI on 1.12.1.
- Majordomo Executus: a clear counts as a kill, also when he surrenders after combat.
- Pets: damage a pet does to itself no longer counts, like on Magmadar.
- Healing: heals between two fights stay out of the next one.
- Overhealing: correct from your first heal. Needs ClassicAPI 1.23.2 on 1.12.1.

## 4.7.4 — 2026-12-29

- *Show Windows*: always, or only in a group, in a raid or in an instance. The addon keeps
  counting while they are hidden. Works together with *Hide Out Of Combat*.
- Fix: the S on the minimap button sits in the middle of its ring and no longer touches the edge.

## 4.7.3 — 2026-12-28

### Added

- New mode *Deaths*: who died and to what, with the last hits and heals before it. Feign
  Death does not count.
- New mode *Crowd Control*: who did it and how long it lasted, or whose hits broke it. A Sap
  before the pull counts for the fight that follows.
- Pets on the threat list: every pet of the group has its own bar, like "Wolf (Hunter)". When
  the server leaves a pet out, the addon estimates its threat from its damage and from Growl,
  Torment, Suffering and Intimidation. A ~ marks the estimate. Turn it off with *Show Pets*.
- A minimap button: click to show or hide the windows, right-click for the settings, drag to
  move it. Hover over it for your own numbers. Turn it off under *Windows*.
- *Count Absorbs As Healing*: damage that shields absorb counts for whoever cast the shield.
  Off by default.
- *Your Own Bar*: on the threat list your bar is neon pink, so you find it at a glance. Also in
  green, cyan, yellow or your class color.
- *Always Show Yourself*: when you rank below the last row, that row shows you. Off by default.
- *Hide Out Of Combat*: the windows fade 10 seconds after a fight. Off by default.
- *Offer Reset On Joining*: asks for a reset when you join a group. Off by default.
- Right-click the mode of a window to hide or show DPS, HPS, TPS or percentages in that window
  only. *Same as Settings* undoes it.
- Click the number next to a slider, or at *Bar Height* and *Bar Spacing*, to type one.

## 4.7.1 — 2026-12-27

- Fix: a pet on the threat list had the name of its owner, so that player seemed to be on the
  list twice. It now shows as "Wolf (Hunter)".

## 4.7.0 — 2026-12-27

### Added

- 1.14.2 client support in the same folder. Damage, healing and the optional modes read the
  client's own combat log. Experimental.
- A hook on the title: drag it up to see more of the list, let go to get the old size back.
- Windows dock to each other, take over the size and then move and resize together.
- A lock per window. Shift-click it for all windows.
- Theme *Thin Border*, also for the menus and the settings.
- Fourteen bar textures: *Gloss*, *Velvet*, *Matte*, *Satin*, *Brushed*, *Sheer*, *Stripes*,
  *Underline*, *Halo*, *Ember*, *Rim*, *Dusk*, *Sheen* and *Mist*.
- *Text Size* for the bars. Titles, menus and settings follow it a little.
- *Show DPS / HPS*, *Show TPS* and *Show Percentage*.
- *Show Players Outside Group* for the threat list.
- A *Show Test Bars* button in the settings.

### Changed

- The settings have four tabs and a solid background.
- The title shows the mode and the segment next to each other.
- Names get their room first. A narrow window leaves out the per second numbers, then the
  percentages. Names that are still too long end in "...".
- The title and the columns follow the width while you resize.
- The number columns no longer shift when the numbers change.
- *Show Backdrops* off also hides the strip behind the title in the Flat theme.

### Fixed

- The threat list appears right after your first hit. The addon used to wait a few
  seconds when it had asked in vain before the fight.
- Bars that were empty while you changed a setting kept their old height, texture and text.
- Texts ran into each other in narrow windows, with large text and in the list of fights.
- The position is saved after resizing too.

### Removed

- *Blizzard Retail (Modern)* and the three *Puppeteer* bar textures, because their source or
  license does not allow sharing them. Windows that used them switch to a new one.

## 4.6.5 — 2026-12-23

### Added

- Three new modes: Damage Taken, Damage by Target and Interrupts. Each has its
  own switch in the settings, off by default. A mode that is off records
  nothing and stays out of the mode menu. Modes that are on are saved with the
  boss fights. They need ClassicAPI.
- Damage and Heal tooltips show the crit rate, the average and the biggest hit
  of each spell, and the player's overall crit rate and biggest hit. Periodic
  damage and healing cannot crit, so it is left out of the crit rate. Needs the
  ClassicAPI data source.
- Saved Fights and Saved Wipes sliders in the settings choose how many boss
  kills and wipes are kept, up to 20 each. The defaults are 12 and 4; before,
  15 and 5 were kept. At 0, Fights or Wipes also leaves the segment menu.
- The Pull Aggro line shows how much threat you can still add before you pull.
- The Near-Pull Warning can also play a sound and flash the screen edges. Both
  are off by default and sit in the new Threat Warnings section of the settings.
- Other addons can follow your threat percent on the target with
  `ShaguDPS.threat:Register(func)`. The function gets the percent and whether
  you hold aggro.
- Hovering a mode in the settings describes what it shows.

### Changed

- The Near-Pull Warning no longer needs a visible Threat window, and also works
  while another addon such as TWThreat or ChronicleCompanion asks for threat.
- Threat and Dispels have a switch in the settings too and are now off by
  default. A window that showed one of them shows Damage until the mode is
  turned on. Dispels in fights that are already saved can still be read.
- Fight Duration now runs from the first to the last blow between the group
  and an enemy, like Chronicle. Healing or buffing before the pull, and the
  seconds until the group leaves combat, no longer lower the per-second values.

### Fixed

- Damage to players of your own group, mostly to a mind-controlled raid member,
  no longer counts as damage done. Needs the ClassicAPI data source.
- Power Overwhelming's damage to the warlock's own demon no longer counts as
  damage done. Its remaining ticks after a fight no longer start a new Current
  segment that lists only warlocks.
- Bosses that surrender instead of dying, like Majordomo Executus, are saved
  as kills instead of wipes.
- Fights with several bosses, like the Twin Emperors, the Bug Trio, C'Thun or
  the Four Horsemen, are saved as kills only when every boss is beaten. A wipe
  after the first death was saved as a kill. Needs ClassicAPI 1.23.5 or newer.
- A boss death reported just after the group leaves combat still counts as a
  kill.
- Healing alone near a boss that is still in combat after a wipe is no longer
  saved as another wipe.
- The settings window is wider, so long texture names no longer cover their
  arrow.
- The Fights and Wipes lists stay on the screen when a window is near the
  bottom or the right edge, and the title menus open upward when there is no
  room below the window.

## 4.6.4 — 2026-11-18

### Fixed

- A first hit from a newly seen player or pet now starts the new segment
  before recording damage. The opening hit is retained in Current and Overall.
- Fight Duration meters refresh when combat ends so the bar and tooltip use
  the same final DPS.

## 4.6.3 — 2026-11-12

### Added

- `/sdps test` previews Damage, Heal, Threat and both Dispels views with
  sample rows. Toggle again to return to live data. Test mode pauses threat
  polling, alerts, chat reports and the meter reset button.
- Default Classic meter headers use native silver stone artwork when
  ShaguTweaks uses its default palette or is absent.
- README screenshots show Classic with Golden UI, the default palette and
  Darkened UI, plus the Flat theme.

## 4.6.2 — 2026-11-06

### Fixed

- Threat polling allows one pending request, guards against late replies after
  target swaps/timeouts, backs off on repeated timeouts, and rejects malformed
  snapshots before updating the bars. Threat diagnostics count these outcomes.

- ClassicAPI pet ownership cache now checks each event's current flags. Demons
  that turn hostile stop contributing to the former owner immediately, and
  regained control is recognized without waiting for cache expiry. Track All
  records hostile creatures separately. Includes captured Infernal control-loss
  flag regression cases; Nampower/chat behavior is unchanged.

### Added

- Optional Near-Pull Warning at 80–100% of the server pull threshold. Uses
  replies associated with a local poll and skips the current aggro holder.

- Classic meter headers follow ShaguTweaks Golden UI: gold fading underline and
  an opaque native stone title strip using its configured tint/title palette.
  Darkened UI takes precedence; disabling backdrops hides the strip.
- Options window follows ShaguTweaks Darkened/Golden UI through its optional
  recolor function, applied after controls are built whenever the window opens.
- Separate **Fights** (latest 15 boss kills) and **Wipes** (latest 5 boss wipes)
  submenus, with independent retention limits and automatic separation of existing
  history. Reset Data clears both lists; saved selections retain their IDs.
- Separate opt-in **Smooth Damage / Heal Bars** and **Smooth Threat Bars** settings.
  Uses ClassicAPI native interpolation when available, with immediate bars otherwise.
  Labels and meter data stay immediate; dispel bars remain immediate.
- Lua 5.0 regression coverage for smoothing fallback, independent toggles, recycled
  rows, segment/target changes, and warlock DoT, demon and guardian attribution.
- ClassicAPI 1.20.4 validation checklist in `docs/validation-4.6.2.md`.

### Changed

- Merged pet damage/healing now preserves each ability in the owner's breakdown
  (for example `Pet: Gratal - Firebolt`). Labels are cached per pet and ability,
  avoiding repeated string construction on combat events. Previously recorded
  combined pet entries remain combined; reset data for a clean comparison.
- Reassigned rows and changed views, segments or threat targets snap to their new
  values instead of animating from unrelated data. Both healing layers ease together.

### Documentation

- README shows ClassicAPI, Nampower and SuperWoW badges (all optional) under the title.

## 4.6.1 — 2026-10-31

### Changed

- Nampower 4.5.0 and later enable the auto attack and heal events when ShaguDPS registers
  them, so ShaguDPS no longer changes `NP_EnableAutoAttackEvents` and `NP_EnableSpellHealEvents`
  in your saved settings on those versions. Older Nampower versions still get both set to `1`.

### Documentation

- Rewrote the README: one table of modes, one of data sources, a contents list, and the
  per-version "what's new" text moved here.
- Added this changelog. The Nampower link now points to the brues-code build.

## 4.6.0 — 2026-10-30

### Added

- **Dispels mode** with per-window *Done* and *Received* selections, aura, player and ability
  breakdowns, and Current, Overall and saved-fight data. Requires ClassicAPI combat logging.
- Newer ClassicAPI builds supply named damage shields (for example Thorns) and the dispelling
  ability. Older builds keep *Reflect (School)* names and unknown-ability labels.

### Changed

- Valid positive ClassicAPI overhealing values are used for effective healing. Zero is trusted
  only after positive overhealing was seen in the session and only for visible targets with a
  maximum health above 100; otherwise the health-based estimate remains the fallback.
- Windows showing the same segment share sorted display data and skip repainting unchanged rows.
- Pull-threshold labels are correct, confirmed in game with melee and ranged samples.
  *Pull Aggro* now displays 100%. The raw-threat thresholds and 0.5 second polling are unchanged.

### Fixed

- Missing dispel history is labelled as not recorded instead of showing zero.
- Threat replies to older outstanding requests are discarded using the target GUID and a
  switch generation.

## 4.5.0

### Added

- Class icons in Damage, Heal and Threat (on by default; toggle *Show Class Icons*).
- *Blizzard Retail (Modern)* bar texture with modern colors for all nine classes
  (`/sdps texture 8`).
- `/sdps threatdebug` and `/sdps perf` diagnostics.
- A 110-130% pull-threshold range when your melee or ranged status is unknown.

### Changed

- Totals, rates and percentages align in columns; DPS, HPS and TPS are whole numbers:
  `100K (1000 DPS) [100%]`. Chat reports use the same format.
- Threat: requests on target switch, immediate display of replies, a rolling five-second TPS,
  stale-data clearing, and centered target and mode titles. Polling stays at 0.5 seconds.
- Boss deaths are detected through the destination GUID on ClassicAPI builds with combat
  logging, with the chat message as the fallback.

### Fixed

- Missing players in the threat list caused by decimal threat values and percentages.
- Duplicate wipe entries caused by healing while targeting a boss corpse. Existing duplicate
  entries in saved history are not removed.

## 4.3

### Added

- **Boss fight history**: the segment menu gains *Fights* with the last 10 boss fights, saved
  per character. Chat reports name the boss, kill or wipe and the fight length.

## 4.2

### Added

- **Damage and Heal modes** replace the DPS and HPS views, with total, rate and share on one bar
  and overhealing as the lighter bar behind effective healing.

### Changed

- Large numbers are shortened (`37K`, `1.23M`) in windows and chat reports.

### Fixed

- Lua error when sending the heal report to chat.

## 4.1

### Added

- **Threat mode**: the threat list of your current target from the server's threat API, with a
  *Pull Aggro* line, TPS, and sharing of replies with TWThreat.

## Earlier

Changes from before the versions above were not recorded with a version number.

- **Data sources**: ClassicAPI and Nampower parsers next to the chat combat log, selectable with
  `/sdps source`. Nampower is only used when GUID unit tokens are available.
- *Fight Duration* per-second time mode next to *Active Time*.
- *Classic* theme (default) and the original *Flat* theme.
- Lock button, three Puppeteer-style bar textures, and per-GUID unit caching.
- New windows start with the size and view of the first window; long names no longer run into
  the numbers; unmerged pets show as "Owner - Pet"; the best effective heal value used for the
  heal bar scale was fixed; bars of different windows no longer share global frame names; the
  settings window closes with Escape.
