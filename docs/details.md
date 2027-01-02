# How it works

The details behind the modes, the data sources and the measurements. Most of this page was
written by OEVG for version 4.6.5. The [README](../README.md) has the short version.

## Features

### Modes

Pick the mode from the title menu of each window; every window can show a different one.

| Mode | Shows |
|------|-------|
| Damage | Total damage, DPS and share on one bar: `37K (2388 DPS) [62.1%]` |
| Heal | Effective healing, HPS and share, with overhealing as the lighter bar behind: `1500 (97 HPS) [100%]` |
| Threat | The threat list of your current target, from the server's threat API |
| Dispels | Successful removals, done or received (choose per window) |
| Taken | Damage each group member took, with the enemies and spells in the tooltip |
| Targets | Damage to each enemy, with the players who did it in the tooltip |
| Interrupts | Interrupted casts per player, with the spells, abilities and enemies in the tooltip |

Threat, Dispels, Damage Taken, Damage by Target and Interrupts are optional. Each has its own
switch under *Modes* in the settings, all off by default. A mode that is off is not in the menu
and records nothing, so it uses no memory; turning it off clears its live data. A window on that
mode shows Damage until it is turned on again. Saved fights keep a mode only if it was on when the
fight started.

Hover a Damage or Heal bar for the details of each spell. With the ClassicAPI data source they
include the crit rate, the average and the biggest hit.

Large numbers are shortened (`37K`, `1.23M`). Chat reports use the same format, add the
overhealing to heal lines and name the boss, kill or wipe and the fight length for saved fights.

### Segments and boss fight history

The segment menu reads *Current*, *Fights*, *Wipes* and *Overall*.

- *Fights* opens the last boss kills, newest first, with their length. A boss that
  surrenders instead of dying, like Majordomo Executus, counts as a kill.
  With ClassicAPI 1.23.5 or newer, a fight with several bosses is a kill only
  when all of them are beaten.
- *Wipes*, below Fights, opens the last boss wipes. Each list has its own limit,
  so wipes cannot evict kills.
- *Saved Fights* and *Saved Wipes* in the settings choose how many of each are kept, up to
  20; the defaults are 12 kills and 4 wipes. Lowering one deletes the oldest fights when the
  slider is released. At 0, *Fights* or *Wipes* also leaves the segment menu.
- A fight counts as a boss fight when someone in the group targeted a raid boss
  (boss classification or skull level) while it ran. Trash fights are not kept.
- A boss that is pulled more than five seconds into another fight starts a new Current segment,
  so the trash before it is only in Overall. Bosses whose fight begins with their adds are left
  whole: Razorgore, Nefarian, General Rajaxx, Gothik and Kel'Thuzad.
- The history is saved per character and survives reloads and logouts. A raid boss fight
  takes roughly 50 KB, and more with the optional modes on; the default 16 saved attempts
  use roughly 0.8 MB at that size, the maximum of 40 roughly 2 MB.
  Actual size varies with fight data. *Reset Data* clears both lists.
- With ClassicAPI, boss deaths are detected by GUID; otherwise the chat death message is used.

### Threat

- Shows each player's threat and percent of their pull threshold, with a red *Pull Aggro*
  line where you would take aggro: 110% of the tank's threat in melee range, 130% at range.
  The number after it, like *(+1.2K)*, is the threat you can still add before you pull.
  The server shows the aggro holder at 100%. Hover a bar to see who has aggro.
- The server lists everyone who has threat on the target. Turn off
  *Show Players Outside Group* to see only your group and whoever has aggro.
- TPS is a rolling five-second average. Switching targets clears the old bars and
  requests fresh data, after a brief guard if a reply was still outstanding.
- Polls up to twice per second with one request pending, while a window shows threat
  or the Near-Pull Warning is on, and you target an engaged elite or boss in a group.
  Timeouts delay retries by one, two, then four seconds. Unmatched replies outside the guard can supply the
  display and temporarily suppress polling when another meter is active.
- Old bars clear when the target dies, combat ends, you leave the group, or no reply
  arrives for three seconds.
- The left name in the title of a threat window picks its list: *Target*, *Tanking* or *Follow*.
  Each window remembers its choice.
- *Tanking* needs an elite or boss of the fight as your target, because the server sends the list
  with its answer.
- *Follow* sends the list of the followed player to the hidden addon channel of the group, about
  twice per second and only while somebody follows. That player sees a chat line when it starts.
  Estimated pets are not sent.
- Pets have their own bar. The server's number is used when it lists the pet. Otherwise the bar
  shows an estimate with a ~: 1 threat per point of damage on your target, plus the threat of
  Growl, Torment, Suffering and Intimidation. Buffs, talents and threat drops like Cower are
  not all in it. It needs an answer from the server, so not while you play alone. Without
  ClassicAPI on 1.12.1, only your own pet's Growl is seen, mobs with the same name share one
  count and a resisted Growl still counts.
- If you are missing from the reply, the threshold shows a raw-threat range of 110% to 130%
  of the tank's threat until your range is known.
- The server payload has no request ID or target GUID. The request guard reduces
  stale replies, but attribution remains approximate when replies arrive late or
  another addon queries at the same time.
- **Near-Pull Warning** under *Threat Warnings* in `/sdps config` defaults to
  Off, with thresholds from 80% to 100%. It shows a screen message on reaching the selected server pull-relative
  percentage, also when another addon asked the server. It skips the aggro holder
  and rearms after dropping more than five percentage points below the threshold
  or changing targets. It also works with the Threat mode off or no Threat window open.
- **Warning Sound** and **Screen Flash** add a sound and red screen edges to that warning. Both
  are off by default, and each plays once when you turn it on.
- Other addons can call `ShaguDPS.threat:Register(func)` to get `func(percent, tanking)` whenever
  your threat on the target changes, and `Unregister(func)` to stop. `percent` is relative to the
  pull threshold and nil without valid data. It works with the Threat mode off.

### Dispels

Turn on *Dispels* in the settings, select it in the mode menu, then open the menu again to choose *Done* or *Received*.
Bars show successful removals and share; tooltips list the top ten removed auras and the
players involved, and the dispelling abilities when ClassicAPI supplies them.

- Curse, disease, poison and magic removals all count, including offensive magic dispels.
  Each aura removed counts once, so one cast that removes several auras can count more than once.
- Failed attempts and casts alone do not count.
- Only aggregate counts are kept, not timestamps. Fights saved before 4.6 have no dispel data
  and say so instead of showing zero.
- Recording needs ClassicAPI with `COMBAT_LOG_EVENT_UNFILTERED` and works independently of
  the selected damage source. Aura-driven dispels and casts the client didn't see show an
  unknown ability.

### Damage Taken, Damage by Target and Interrupts

- Damage Taken and Damage by Target need ClassicAPI as the data source. Interrupts need
  ClassicAPI, with any data source.
- Damage taken includes falling, lava and other environmental damage, and damage from
  mind-controlled members. Absorbed damage is not included.
- Damage taken alone does not start a new Current segment. The blows just before the group's
  first hit are part of the fight.
- An interrupt by a pet, like Spell Lock, counts for its owner.
- Some servers don't report the interrupt of a spell that also deals damage, such as Kick,
  Pummel and Earth Shock. Those can't be counted there.

### Time per second

- *Active Time* (default): each unit's own time spent dealing damage.
- *Fight Duration*: the time from the first to the last blow between the group and an enemy,
  the same for everyone, like Chronicle and most raid parses. Windows keep ticking while a
  fight runs and settle on the last blow when it ends. Fights saved by an older version keep
  the length they were saved with.

Bar tooltips show the active time and, in fight duration mode, the fight time and the share
of it the unit was active.

### Performance

- Unit lookups are cached per GUID, so busy raids cost less.
- Windows showing the same segment share sorted display data and skip repainting unchanged rows.
- Hidden windows don't refresh, and names and labels are cached.

## Data sources

Pick one in the settings or with `/sdps source`. *Auto* takes the best one loaded, and the
settings show which source is in use and why a forced one isn't available.

| Source | Reads | Notes |
|--------|-------|-------|
| **ClassicAPI** (preferred) | `COMBAT_LOG_EVENT_UNFILTERED` | Needs a build that includes the combat log. Units come with GUIDs and group/pet flags, so group members, pets, guardians and totems are found without scanning names, and nothing depends on the client language. |
| **Nampower** | `SPELL_DAMAGE_EVENT_*`, `AUTO_ATTACK_*`, `DAMAGE_SHIELD_*`, `SPELL_HEAL_BY_*` | Needs GUID unit tokens from SuperWoW or ClassicAPI, otherwise it isn't used. Nampower 4.5.0 and later enable the events when ShaguDPS registers them; older versions get `NP_EnableAutoAttackEvents` and `NP_EnableSpellHealEvents` set to `1`. |
| **Chat combat log** | The localized combat log text | The original parser, used when neither of the above is available. |

Pets and totems of group members are matched to their owner through the GUID
(`UnitOwnerGUID` with ClassicAPI, the owner token with SuperWoW).
With pet merging enabled, the owner's breakdown keeps separate pet abilities,
such as `Pet: Gratal - Firebolt`. Existing combined pet entries remain as recorded;
reset data to start a clean breakdown after updating. Pet/ability labels are cached.
With ClassicAPI, current combat-event flags invalidate cached ownership when a
demon turns hostile or returns to your control. Hostile damage is not credited to
the former owner; Track All can still show the creature separately.

### Healing and overhealing

ClassicAPI reports overhealing with each heal. A positive value is used for effective
healing. Zero is ambiguous on older builds, so it is trusted only after positive overhealing
has been seen in the session and only for visible targets with a maximum health above 100;
otherwise effective healing is estimated from the target's health. ClassicAPI predicts
overhealing on the client, so it isn't server-authoritative. Nampower and the chat parser
always use the health-based estimate.

### Shields

Newer ClassicAPI builds name damage shields such as Thorns. Older builds and ambiguous
events show *Reflect (School)*. Damage ownership is the same either way.

## Combat log range

ShaguDPS has no raid syncing between players: it sees what your client is told about, which
is limited by the combat log range (40 yards by default). This applies to every data source.
To raise it to 200:

```
/run for _,n in pairs({"Party", "PartyPet", "FriendlyPlayers", "FriendlyPlayersPets", "HostilePlayers", "HostilePlayersPets", "Creature" }) do SetCVar("CombatLogRange"..n, 200) end
```

Or in your `Config.wtf`:

```
SET CombatLogRangeParty "200"
SET CombatLogRangePartyPet "200"
SET CombatLogRangeFriendlyPlayers "200"
SET CombatLogRangeFriendlyPlayersPets "200"
SET CombatLogRangeHostilePlayers "200"
SET CombatLogRangeHostilePlayersPets "200"
SET CombatLogRangeCreature "200"
```

Some unit frame addons rely on the range being exactly `40` for their range checks, and some
reset it back to `40`.

## Diagnostics

The [4.6.2 validation checklist](validation-4.6.2.md) covers warlock damage/pets,
healing accuracy, native smoothing, and a repeatable in-game performance comparison.

- `/sdps threatdebug` counts threat requests and replies for ten seconds, including
  changed, empty, malformed, ignored, unmatched accepted replies and timeouts.
- `/sdps perf` measures ShaguDPS for ten seconds. Memory is reported in KB with its change;
  garbage collection can change that value. CPU results need a ClassicAPI build with addon
  profiling: run `/console scriptProfile 1` and `/reload` first, and switch it off again with
  `/console scriptProfile 0` and `/reload`, because profiling adds overhead. The values are
  elapsed addon CPU milliseconds and milliseconds per second, not an FPS measurement.
  Builds without profiling report it as unsupported and are otherwise unaffected.

## Notes

- Saved variables are `ShaguDPS_Config` and `ShaguDPS_Fights`, both per character.
- Display caches are not saved with fight history.
- The combat log events and global strings the chat parser uses are listed in
  [combat-log.md](combat-log.md).
- Detailed notes per release are in this folder.
