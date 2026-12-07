# Game Tweaks (0.2.0)

Single-player: small changes to the game's own rules, each one a setting. So far there are two: the vehicle limit, and
learning schematics anywhere.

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
such rule at all; this is read from the exe, not yet seen in game.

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

## Settings

`mod.ini`, edited in the launcher, in Mod Settings or in the NBS Settings menu:

| Setting | Range | Default | |
|---|---|---|---|
| `VehicleLimit` | 10 to 50 | 20 | How many vehicles you can own. 10 is the game's own. |
| `SchematicsAnywhere` | true / false | true | Lift the game's location rule for learning schematics while the world's "Dropped on death" and "Lost on sandworm death" are both Nothing. |

A version that adds a setting reaches a `mod.ini` the launcher kept: the mod rebuilds it at start from the one the package
ships (`mod.ini.default`), with your values, and says which settings it added in `UE4SS.log`.

## Status

- Offline-tested: 81 checks of the rules and 120 of the mod against a fake game, a fake console and a fake world
  (`lua5.4 GameTweaks/tests/tweaks_test.lua` and `main_test.lua`, from the repository root). They cover, for both
  tweaks: the first write with and without a player controller, a console that refuses the write or throws, a variable
  the game does not have, something putting the game's value back, a change from Mod Settings, settings that are not
  numbers or words, a fresh install, an update from 0.1.0's `mod.ini`, one tweak failing without stopping the other,
  and that the shipped `mod.ini`'s range and defaults are the rules'. For the schematics: both rules None, each of the
  other combinations (Default is not None), the setting off and on, the world's rules changing while playing, and
  rules that can't be read.
- Live (2026-12-07, the exe of 2026-12-05): the vehicle variables' values read (10, 8, -1, -1, 400), and the write seen:
  `vehicle limit set: 20 (warning at 18)` in `UE4SS.log` (logged only after the values read back) and
  `Vehicle.MaxVehiclesPerPlayer = "20"` in `DuneSandbox.log`.
- **Not yet seen:** an 11th vehicle assembled or restored with the limit raised; and everything about the schematics: the
  variable taking the write, and a unique schematic learned outside a watersealed shelter with both rules at Nothing
  (`research/probe_schematic_rules.lua` is a read-only DevBridge probe that shows the two rules, the variable and the
  game's names for the values). What the game's check does for other schematics, and what its flags mean, is read from the
  exe only.

## Files

- `Scripts/main.lua`: the settings, the console variable read and write, the world's rules, the 2-second pass of each
  tweak, Mod Settings.
- `Scripts/tweaks.lua`: the rules (the settings' ranges and defaults, the vehicle limit and warning to write, whether a
  rule is None, what the schematic variable is given), tested offline.
- `Scripts/settings_upgrade.lua`: puts a new version's settings into the user's mod.ini (the launcher keeps the old file).
- `Scripts/mod_settings_link.lua`: lists the mod in Mod Settings.
- `research/`: the exe findings (`vehicle_limit.md`, `schematic_location.md`) and the DevBridge probes.

## History

- **0.2.0:** learning schematics anywhere (setting `SchematicsAnywhere`, on by default). The two tweaks run as separate
  passes, so one that is not ready or fails does not stop the other.
- **0.1.0:** the vehicle limit.
