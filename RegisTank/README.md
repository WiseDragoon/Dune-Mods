# Regis Tank (0.2.0, in development)

Single-player: the Regis Tank, which the game ships but hides, is back in the tech tree. You find it under Vehicles, in Plastanium
Products, beside the Sandcrawler. It has six parts: chassis, hull, cockpit, engine, power supply unit and treads.

**Keep the mod on while you own a tank.** The game deletes a tank when it loads a world without this mod.

## How to get a tank

1. Learn the tank in the tech tree, under Vehicles.
2. Craft its parts at the Advanced Vehicle Fabricator, in the tank's own category.
3. Place the chassis and weld the other parts onto it. The tank takes four treads.

## Status

- Works in the game (0.1.0, 2026-12-22, build 27483329): learning the tank, all six parts with name and icon, crafting them, welding them,
  the tank's menu (drive, two passenger seats, refuel, manage), refuelling, driving, and the tank still there after a reload and after a restart.
- Works too (0.2.0, the same day): the tank's category in the fabricator's bar, and sound. The game never shipped the tank's own engine
  sound, so the engine, treads, collisions and destruction use the Sandcrawler's.
- Not in this version: the flamethrower and the shield. The game has no tech tree entry for them, and the shield has no real recipe.

## How it works

- `WiseCore/rows.lua`: what WiseCore changes at game start. The six parts in the game's item table, the tank's own deprecated flag, its
  sounds, and its category in the fabricator's list.
- `Scripts/main.lua`: the tech tree entry, the names the game knows tech by, the upgrade step that unlearned the tank, and the
  deprecated flag of every tank that is made. All of it is in memory; no game file is changed.
- `research/regis_tank.md`: how the game hides the tank, read from the running game.
- Test: `lua5.4 RegisTank/tests/main_test.lua` from the repository root.

It needs the WiseCore build that reads row files with tag, class and asset edits (after 1.1.6).
