# Game Tweaks (0.3.0, beta)

Single-player: small changes to the game's own rules, each one a setting. So far there are three: the vehicle limit,
learning schematics anywhere, and dungeon difficulty unlocks by clear time.

## The vehicle limit

The game lets you own 10 vehicles. At that number it refuses another: "Vehicle limit reached 10/10". With this mod the
limit is a setting, `VehicleLimit`, **10 to 50, 20 unless changed**, in Mod Settings (the game's Settings page), the NBS
Settings menu or the launcher's gear. It applies at once, with no restart.

- **The game's notice moves with it.** The game's vehicle count notice turns from info to a warning 2 vehicles below the
  limit (at 8 of 10) and to an error at the limit. The mod keeps that distance: with the limit at 20 the warning comes at
  18, not from the 8th vehicle on.
- **Your vehicles are never touched.** Lower the setting, or remove the mod, and the game's 10 is back at the next
  start. Every vehicle you own stays where it is; you just can't get another while you have 10 or more.
- **The game's own value is the floor.** The setting never goes under what the game itself uses (10 today). If a patch
  raises the game's limit past the setting, the game's stands. If the game ever has no limit (0), or the variable is
  gone, the mod leaves it alone and says so in the log.

### How it works

The 10 is a console variable of the game's, `Vehicle.MaxVehiclesPerPlayer` ("Limits players to spawn or claim vehicles up
to the number set in this variable. If 0: no limit."). The game reads it with `GetInt()` through the variable's own
object on every check: the server's check that refuses a vehicle once the player has that many, the "Vehicle limit
reached {current}/{max}" message, the vehicle count notice, and a list cut to it. Nothing in the game writes it, and
nothing deletes or moves a vehicle that is over it. So writing it raises the limit at once.

The mod writes it with the console command, `KismetSystemLibrary:ExecuteConsoleCommand(pc, 'Vehicle.MaxVehiclesPerPlayer
50', pc)`, as DragBuild and WiseCore do for other variables, and reads it back with `GetConsoleVariableIntValue` (the
write is only reported once it reads back). The same for `Vehicle.MaxVehiclesWarning`, where the notice turns to a
warning (8). A console variable lives in memory only: nothing is saved, and without the mod the game starts with its own
values.

Every 2 seconds the mod reads the two variables and writes only if the game's value differs (it waits for a player
controller, which exists from the main menu on, and writes again if something puts the game's value back). The cost is
two reads a pass. Mod Settings applies a change at once through the same call.

What the game does with the limit, with the functions and addresses: `research/vehicle_limit.md` and MODDING-NOTES
("Vehicles: the limit per player").

## Learning schematics anywhere

The game stops you from learning (consuming) a schematic unless you stand in a watersealed shelter: anywhere else the
Learn action is refused (the game's message for it has the text key `UI/INVENTORY_CANT_CONSUME_SCHEMATIC_IN_LOCATION`).
That rule is there for worlds where dying costs you items; when your world loses nothing on a death it is only a hassle.
So, with the setting `SchematicsAnywhere` **on (it is, unless you change it)**, the mod lifts the rule **while both of
the world's death settings are set to Nothing**:

- **"Dropped on death"** (`DropEquipmentOnDeath`) is Nothing, and
- **"Lost on sandworm death"** (`SandwormConsequences`) is Nothing.

If either loses something (Backpack or All in the game's own list), the game's rule stays as the game has it. **"Default" does not count
as Nothing** (it is the game's own choice for the difficulty). If the mod can't read the two settings, it leaves the
rule alone and says so in the log. The settings are read every 2 seconds, so a world whose rules change, or another
world you load, is followed within a moment, both ways; turning `SchematicsAnywhere` off in Mod Settings puts the
game's rule back at once.

Only the location rule goes: nothing else about learning a schematic changes (a schematic you already know, or one that
is used up, still says so). As far as the exe shows, the game applies the rule to **unique** schematics (its own switch
says so: "Allow and prohibit consuming unique schematics in an invalid location."), and an ordinary schematic carries no
such rule at all; that part is read from the exe (the tweak itself works in game, see Status).

### How it works

The game has a switch for exactly this: the console variable `AllowConsumeUniqueSchematicsInInvalidLocation`, off (0) at
start. The check that refuses the schematic ends in one decision, shared by the Learn
action's condition and the other places that ask (the item's locked reason), and the last thing that decision does is
read that variable through its own object on every check. Nothing else reads it and nothing writes it, so writing it is
seen by the next check, with no restart.

The mod writes it with the console command (`AllowConsumeUniqueSchematicsInInvalidLocation 1`, through a player
controller, then read back) while the setting is on and both rules read None, and writes the game's own value back
otherwise. The world's rules are read from the settings object the game keeps for the loaded world,
`Default__UserServerCustomSettings` (where DragBuild reads `BuildingCostMultiplier`): both properties are the game's
`EServerCustomEquipmentLossRule` (All, Backpack, Default, None), and None is recognised by its name in the game's own
list of values, not by its number. The cost is a few reads a pass, and a write only when the game's value differs.

The functions, addresses and what the exe shows about the rule: `research/schematic_location.md` and MODDING-NOTES
("Schematics: where the game lets you learn them").

## Dungeon unlocks by clear time

In the game's dungeons (the Testing Stations, the Facility, the Old Quarry) you pick a difficulty, and clearing it unlocks
the next one: one level per clear, in each dungeon. With `DungeonUnlock` **on (it is, unless you change it)**, how fast you
clear decides how many levels you unlock, counted from the difficulty you **ran**, not from the highest you have unlocked:

| Clear time on the dungeon's clock | Levels unlocked above the difficulty you ran |
|---|---|
| up to 15:00 | 10 |
| 15:01 to 17:00 | 9 |
| 17:01 to 19:00 | 8 |
| 19:01 to 21:00 | 7 |
| 21:01 to 23:00 | 6 |
| 23:01 or longer | 5 |

So a run at 5 cleared in 18:50 unlocks up to 13, and a run at 5 cleared in 14 minutes unlocks up to 15 even if you already
had 10 unlocked: the 10 levels are added to the 5 you ran, not to the 10 you had. After 15:00 each 2-minute block costs one
level, and a block counts as soon as it starts: 17:00 still gives 9 levels, 17:01 gives 8. Nothing is ever taken away: a
slow clear at a low difficulty never lowers what you have. The four numbers are settings (15 minutes, 10 levels, 2 minutes
per level lost, at least 5), in Mod Settings, the NBS Settings menu or the launcher's gear.

- **Your runs already in the save count, once.** The first time the mod sees a dungeon's best run in your save, it earns
  that run's unlock by the same rule (a saved best run of 5 in 18:50 is worth up to 13). A better run that the game
  saves later counts too.
- **The clock is the game's own:** the real time from the dungeon's start to the last kill, a pause (Esc menu) included,
  shown on the HUD in whole seconds. The mod reads the same two times the game's own record of the run is made from.
- **Shared by all dungeons** (`GlobalDungeonUnlocks`, **off** unless you turn it on): the highest unlock you have earned
  in any dungeon applies to every dungeon, so one fast clear raises them all. **A dungeon you have never cleared has
  nothing for the mod to raise** (the game keeps no record of it yet and the mod does not add one): it stays at the
  game's own starting level, 3, until its first clear, then follows the rest. Turning it off puts each dungeon back to
  its own. It needs the dungeon unlocks to be on.
- **It applies at once, both ways.** Turning `DungeonUnlock` or the shared setting off puts the game's own unlocks back
  on the spot; removing the mod does the same at the next start. The mod's own record of what it earned stays in
  `dungeon_unlocks.txt` in the mod's folder (one line per dungeon; delete it and the saved runs earn it again).
- **What the mod can't move:** the game also limits a dungeon's difficulty by your faction rank (rank N allows
  difficulty N, up to the top rank, where there is no limit). That limit stays; a higher unlock than your rank allows is
  simply not usable yet. Your save is never written to: the game's own record of the runs is untouched.

### How it works

The game does not store an unlock. On every check it computes it from a list in memory, the best completion of each
dungeon you have cleared (`DungeonCoordinatorComponent.m_BestCompletionStats`, one entry per dungeon: the dungeon, the
difficulty, the time in milliseconds, the player count), which it fills from the save at every load. The unlock is that
entry's difficulty plus one (a dungeon with no entry starts at its minimum plus two: 3). The difficulty dialog and the check
that applies your choice both read that list, so writing a larger difficulty into an entry moves both. Read in the exe and
proven in game on 2026-12-09: an entry written to 6 made the dialog allow 7 and the game accept a run at 5 where the
unmodified game stops at 4; the other six dungeons read exactly what the game's own rule gives.

A finished run is a `DungeonScalingComponent` with the difficulty that was run and two `FDateTime`s, which only the
engine's date getters can take apart: the game's clock is the wall time between them (the span matches the save's
`duration_ms` to the millisecond). Every 2 seconds the mod looks at the dungeons that are loaded, works the run's whole
seconds into levels, and keeps for each dungeon the entry the rule earned (difficulty run + levels - 1: the game adds its
own 1). The entry is brought to the larger of the game's own value and that, and put back to the game's own when a setting
says so. The game's own value is the entry as the mod first saw it, or as last changed by something else (a better run, a
load). The mod never writes the dungeon's name or changes the list's length.

The evidence, tests and addresses: `research/dungeon_unlock.md`.

## Settings

`mod.ini`, edited in the launcher, in Mod Settings or in the NBS Settings menu:

| Setting | Range | Default | |
|---|---|---|---|
| `VehicleLimit` | 10 to 50 | 20 | How many vehicles you can own. 10 is the game's own. |
| `SchematicsAnywhere` | true / false | true | Lift the game's location rule for learning schematics while the world's "Dropped on death" and "Lost on sandworm death" are both Nothing. |
| `DungeonUnlock` | true / false | true | Dungeon difficulty unlocks by clear time (below). Off puts the game's own unlocks back. |
| `DungeonFastMinutes` | 1 to 120 | 15 | A clear within this many minutes earns the full number of levels. |
| `DungeonFastLevels` | 1 to 100 | 10 | The levels above the difficulty you ran that a fast clear unlocks. |
| `DungeonStepMinutes` | 1 to 60 | 2 | After the fast time, each block of this many minutes costs one level (a block counts as soon as it starts). |
| `DungeonMinLevels` | 1 to 100 | 5 | The fewest levels a slow clear earns (never more than the fast clear's). |
| `GlobalDungeonUnlocks` | true / false | false | The highest unlock earned in any dungeon applies to every dungeon that has a record of a clear. |

A version that adds a setting reaches a `mod.ini` the launcher kept: the mod rebuilds it at start from the one the package
ships (`mod.ini.default`), with your values, and says which settings it added in `UE4SS.log`.

## Status

- Offline-tested: 190 checks of the rules and 212 of the mod against a fake game, a fake console and a fake world
  (`lua5.4 GameTweaks/tests/tweaks_test.lua` and `main_test.lua`, from the repository root). They cover, for both
  tweaks: the first write with and without a player controller, a console that refuses the write or throws, a variable
  the game does not have, something putting the game's value back, a change from Mod Settings, settings that are not
  numbers or words, a fresh install, an update from 0.1.0's `mod.ini`, one tweak failing without stopping the other,
  and that the shipped `mod.ini`'s range and defaults are the rules'. For the schematics: both rules None, each of the
  other combinations (Default is not None), the setting off and on, the world's rules changing while playing, and
  rules that can't be read. For the dungeons: the rounding table to the second, the run's time over midnight, a new
  year and a leap day, times that are not a run, the saved runs counted once and not again after a restart, a run at another
  difficulty, the numbers and both switches turned on and off while playing (the game's values back at once), a dungeon
  with no entry, the game changing or reloading an entry, a second list from an earlier world, a refused write, a file that
  can't be written, and an update from 0.2.0's `mod.ini`.
- Live, for the dungeons (2026-12-09, DevBridge tests before the mod was written): the unlock read from the list in seven
  dungeons (7 of 7 as the game's rule gives), a written entry moving the dialog and the game accepting the run, the run's
  times read through the date getters (1130.297 s, the HUD's 18:50, the save's `duration_ms` 1130297).
- Live (2026-12-07, the exe of 2026-12-05): the vehicle variables' values read (10, 8, -1, -1, 400), and the write seen:
  `vehicle limit set: 20 (warning at 18)` in `UE4SS.log` (logged only after the values read back) and
  `Vehicle.MaxVehiclesPerPlayer = "20"` in `DuneSandbox.log`.
- Live, the mod itself (2026-12-09, 0.3.0): at the first start the five saved runs were earned (Electric, Radiation, Poison and Fire up to 13, the Facility up to 14) and the dungeons showed them; a clear of Electric at difficulty 13 in 5:05 unlocked up to 23; Poison stayed at 13 and the Old Quarry at 3 (shared off, never cleared). On that clear the game itself rewrote the Electric entry (5 in 18:50 became 13 in 5:05, a run that beats the entry), which the mod saw as the game's own value, and when the game rebuilt its list on leaving the dungeon the mod raised every entry again.
- **Not yet seen, the dungeons:** what the game does on the first clear of a dungeon that has no entry yet (Station 24, the Old Quarry), and the shared setting turned on in game.
- Live, the vehicle limit and the schematics (the user, 2026-12-09, 0.3.0): 14 vehicles owned, and the game's own message "14/20 vehicles"
  when holding the vehicle backup tool (the limit is the mod's 20); the schematic tweak tested and working. What the game's check does
  for ordinary (not unique) schematics, and what its flags mean, is read from the exe only (`research/probe_schematic_rules.lua` is a
  read-only DevBridge probe that shows the two rules, the variable and the game's names for the values).

## Files

- `Scripts/main.lua`: the settings, the console variable read and write, the world's rules, the 2-second pass of each
  tweak, Mod Settings.
- `Scripts/tweaks.lua`: the rules (the settings' ranges and defaults, the vehicle limit and warning to write, whether a
  rule is None, what the schematic variable is given, the dungeon levels for a clear time and the run's time from the
  engine's dates), tested offline.
- `Scripts/dungeon_records.lua`: the mod's own file of what each dungeon earned (`dungeon_unlocks.txt`).
- `Scripts/settings_upgrade.lua`: puts a new version's settings into the user's mod.ini (the launcher keeps the old file).
- `Scripts/mod_settings_link.lua`: lists the mod in Mod Settings.
- `research/`: the exe findings (`vehicle_limit.md`, `schematic_location.md`) and the DevBridge probes.

## History

- **0.3.0:** dungeon difficulty unlocks by clear time (setting `DungeonUnlock`, on by default; the four numbers of the
  rule are settings too; `GlobalDungeonUnlocks`, off by default, shares the highest unlock with every dungeon that has a
  record). A third pass beside the other two.
- **0.2.0:** learning schematics anywhere (setting `SchematicsAnywhere`, on by default). The two tweaks run as separate
  passes, so one that is not ready or fails does not stop the other.
- **0.1.0:** the vehicle limit.
