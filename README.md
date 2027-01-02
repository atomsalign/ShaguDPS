# ShaguDPS

ShaguDPS shows damage, healing and threat in windows you arrange the way you like. It remembers your boss kills and wipes. One folder runs on the 1.12.1 and the 1.14.2 client.

![Damage, threat and healing in three docked windows](images/shagudps.png)

*Thin Border theme with the Velvet texture. The pictures on this page are drawn from the addon with sample players.*

## Changes in this fork

### Pull up the list

Small window, big raid? Move the mouse to the title and a hook appears. Drag it up as far as you like to see the rest. Let go and the window is back to normal.

![The hook, before and while you drag it](images/hook.png)

- It works on locked windows too.
- A window above it makes room until you let go.

### Windows that stick together

![A threat window docks to a damage window](images/docking.png)

- Docked windows move and resize together.
- Hold Shift while you drop a window to keep it loose.
- Each window has its own lock. Shift-click the lock for all of them.

### Find yourself, and your pet

![The threat list with a neon pink bar and a pet](images/threat.png)

- Your own bar on the threat list is neon pink. Pick green, cyan, yellow or your class color under Modes.
- Every pet in the group gets its own bar, with its owner behind the name.
- A ~ means the server left the pet out. The addon then estimates its threat from its damage and abilities like Growl.

### Every mob on the tank

![The mobs you are tanking, and the menu to pick a list](images/tanking.png)

Click the left name in the title of a threat window to pick a list.

- **Tanking:** the mobs on you, with the player closest to pulling each one. Red means soon.
- **Follow:** the threat on the tank's target, for healers. Target the tank, then pick Follow. The tank needs this addon too.
- OEVG made both for ShaguDPS 4.7.

### Fourteen new bar textures

![All fourteen textures](images/textures.png)

- Sheer, Underline and Mist let the game shine through.
- Satin comes with modern class colors.

### Everything else

- **Thin Border theme:** one pixel lines on near black, inspired by pfUI.
- **Text size:** from 8 to 20. Names get their room first. A narrow window drops the DPS, then the percentage.
- **Less on your bars:** turn off DPS, TPS or percentages, everywhere or in one window. Right-click the mode of a window for that.
- **Test bars:** one button fills every window, so you set up your screen outside a raid.
- **Deaths and crowd control:** two new modes. See who died to what, and who broke the sheep.
- **Always show yourself:** number 14 in a window of 8? You get the last row, with your own place. Turn it on under Bars.
- **Minimap button:** click to show or hide the windows, right-click for the settings. Hover for your own DPS and place.
- **Absorbs:** count Power Word: Shield and other shields as healing. Turn it on under Data.
- **Hide out of combat:** the windows fade 10 seconds after a fight. Inside a dungeon or raid they stay, so you can read the numbers between pulls. The minimap button brings them back.
- **Show windows where you need them:** always, or only in a group, a raid or an instance. The addon keeps counting.
- **Relog without losing data:** Current and Overall stay for an hour after a reload, relog or disconnect.
- **Fresh start:** let the addon offer a reset when you join a group. Saved boss fights stay.
- **Light:** a simulated raid fight of 5 minutes with 40 players takes less than 1 MB for all numbers.
- **Faster threat:** the list appears right after your first hit. It used to take a few seconds.
- **1.14.2:** the same modes, without extra mods.

See the [changelog](CHANGELOG.md) for the full list.

## What it does

| Mode | What you see |
|---|---|
| Damage | Damage, DPS and share. Hover for spells |
| Heal | Healing and HPS, with overhealing as the lighter bar |
| Threat | Threat on your target. The red line shows how much you have left before you pull |
| Taken | Damage each player took, by enemy and spell |
| Targets | Damage on each enemy, by player |
| Interrupts | Who interrupted what |
| Dispels | Dispels done or received |
| Deaths | Who died and to what. Hover for the last hits and heals before it |
| CC | Stuns, sheep, roots and the like: who did it and for how long, or who broke it |

- Damage and Heal are always there. Turn on the others under Modes in the settings.
- Fights and Wipes bring back your last boss attempts, also after you log out.
- A warning with a sound or red screen edges tells you when you get close to pulling.

![The settings](images/settings.png)

## Works better with

Nothing is required. On 1.12.1, these give more exact numbers than the chat log:

- [ClassicAPI](https://github.com/brues-code/ClassicAPI): the best source. Taken, Targets, Interrupts, Dispels, CC and absorbs need it. Without it, Deaths only counts.
- [Nampower](https://github.com/brues-code/nampower) with [SuperWoW](https://github.com/balakethelock/SuperWoW): for damage and healing.

## Commands

| Command | What it does |
|---|---|
| `/sdps` | List all commands with your current settings |
| `/sdps config` | Open the settings |
| `/sdps test` | Test bars on or off |
| `/sdps toggle` | Show or hide the main window |
| `/sdps theme <0-2>` | 0 is Flat, 1 is Classic, 2 is Thin Border. Needs a reload |
| `/sdps texture <1-18>` | Bar texture |
| `/sdps textsize <8-20>` | Text size |
| `/sdps height <px>` | Bar height |
| `/sdps snap <0\|1>` | Docking on or off |
| `/sdps lock <0\|1>` | Unlock or lock all windows |
| `/sdps outsiders <0\|1>` | Threat: list players outside your group |
| `/sdps pets <0\|1>` | Threat: show pets |
| `/sdps time <0\|1>` | DPS over your active time or over the whole fight |

## Good to know

- The first theme you see is Classic. Pick Thin Border under Windows in the settings.
- The server sends at most 15 players for the threat list. Your own row is always in it.
- Threat comes from the server. It only answers for elites and bosses, while you are in a group.
- Pull aggro at 110% in melee range, at 130% from further away. The red line uses the right one for you.
- Pet threat with a ~ is a guide, not an exact number.
- The addon counts what your own game sees. Players far away are missing. [This is how you raise the range](docs/details.md#combat-log-range).
- DPS uses your active time by default, so pauses do not lower it. Compare with a raid log? Set Per Second Time to Fight Duration.
- On 1.14.2, CC only knows the original spells. Custom ones are missing. On 1.12.1, ClassicAPI knows them all.
- With several shields on one player, the addon has to guess which one took the hit. Hover over a bar to see how much is an estimate.
- Smooth bars need ClassicAPI and do nothing on 1.14.2.
- Tanking, Follow and the saved data after a relog are new and not tested in the game yet.
- Deaths, CC, absorbs and pets on the threat list are new and hardly tested in raids. Does something look wrong? [Open an issue](../../issues/new) with a screenshot.
- [How it works](docs/details.md) explains every mode and number.

## Tested on both clients

Damage, healing and threat work in game on 1.12.1 and 1.14.2. Long raids and boss kills are hardly tested yet, so expect a bug or two. Type `/console scriptErrors 1` to show errors. Report them on GitHub or Discord with the error text or a screenshot.

## Credits

- [Shagu](https://github.com/shagu/ShaguDPS) created ShaguDPS.
- [OEVG](https://octowow.st/git/OEVG/ShaguDPS) maintains the version this fork is based on, with threat, saved fights, class icons, Tanking, Follow and most optional modes.
- [Duciel](https://github.com/Duciel/ShaguDPS) wrote the Nampower support.
- Valsha made the switches for DPS, TPS and percentages and the new title bar, came up with many of the ideas here and tested on 1.14.2.
- [brues-code](https://github.com/brues-code/ClassicAPI) develops ClassicAPI.
- [TWThreat](https://github.com/MarcelineVQ/TWThreat) and [CawDPSMeter](https://github.com/NovaElysium/CawDPSMeter) were the reference for server threat.
- [KLHThreatMeter](https://github.com/mycoursehqazsedc00-boop/KLHThreatMeter) and its PetMod by Ghost showed how to estimate the threat of pets.
