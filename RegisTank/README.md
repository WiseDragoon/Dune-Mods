# Regis Tank (0.1.0, in development)

Single-player: the Regis Tank, which the game ships but hides, is back in the tech tree. You find it under Vehicles, in Plastanium
Products, beside the Sandcrawler. It has six parts: chassis, hull, cockpit, engine, power supply unit and treads.

**Keep the mod on while you own a tank.** The game deletes a tank when it loads a world without this mod.

## How to get a tank

1. Learn the tank in the tech tree, under Vehicles.
2. Craft its parts at the Advanced Vehicle Fabricator.
3. Place the chassis and weld the other parts onto it. The tank takes four treads.

## Status

- Seen in the game on 2026-12-22, build 27483329: the tank's entry shows in the tech tree (added by a test script).
- Not tried yet: this mod itself, learning the tank from the tree, crafting the parts, welding them, and a tank coming back after a restart.
- Not in this version: the flamethrower and the shield. The game has no tech tree entry for them, and the shield has no real recipe.

## How it works

- `WiseCore/rows.lua`: the six parts in the game's item table, restored by WiseCore at game start, and the tank's own deprecated flag.
- `Scripts/main.lua`: the tech tree entry, the names the game knows tech by, the upgrade step that unlearned the tank, and the
  deprecated flag of every tank that is made. All of it is in memory; no game file is changed.
- `research/regis_tank.md`: how the game hides the tank, read from the running game.
- Test: `lua5.4 RegisTank/tests/main_test.lua` from the repository root.

It needs the WiseCore build that reads tag and class edits in row files (after 1.1.6).
