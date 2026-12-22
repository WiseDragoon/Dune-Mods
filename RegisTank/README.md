# Regis Tank (0.4.0, in development)

Single-player: the Regis Tank, which the game ships but hides, is back in the tech tree. You find it under Vehicles, in Plastanium
Products, beside the Sandcrawler. It has six parts: chassis, hull, cockpit, engine, power supply unit and treads. Its flamethrower
and its shield are entries of their own, right after the tank, and cost 40 intel each.

**Keep the mod on while you own a tank.** The game deletes a tank when it loads a world without this mod.

## How to get a tank

1. Learn the tank in the tech tree, under Vehicles.
2. Craft its parts at the Advanced Vehicle Fabricator, in the tank's own category.
3. Place the chassis and weld the other parts onto it. The tank takes four treads.
4. The flamethrower is optional: learn it, craft it at the same fabricator, and weld it on. It is fired from the turret seat and burns
   Incendiary Gel, which you put into the flamethrower's own inventory once it is welded on.
5. The shield is optional too: learn it, craft it at the same fabricator, and weld it on. The driver switches it on and off with the
   vehicle's ability key.

## Status

- Works in the game (0.1.0, 2026-12-22, build 27483329): learning the tank, all six parts with name and icon, crafting them, welding them,
  the tank's menu (drive, two passenger seats, refuel, manage), refuelling, driving, and the tank still there after a reload and after a restart.
- Works too (0.2.0, the same day): the tank's category in the fabricator's bar, and sound. The game never shipped the tank's own engine
  sound, so the engine, treads, collisions and destruction use the Sandcrawler's.
- Works too (0.3.0, the same day): the flamethrower. Learning, crafting and welding it, filling it with gel, firing it from the turret seat,
  and its sound. The game has no tech tree entry for it, so the mod makes one, and its own two sounds were never shipped, so it uses those
  of the hand-held flamethrower.
- Known: on uneven ground the flame does not always go where you aim. On built foundations it does. The mod does not touch the aiming
  (`research/regis_tank.md`).
- New in 0.4.0, not tried in the game yet: the shield. The mod makes its tech tree entry, brings back its item and its switch, and adds it
  to the parts the welder accepts. Its own sounds were never shipped; it uses those of the personal shield. The game's recipe for it is a
  placeholder: 13 Plastanium Ingots and nothing else.

## How it works

- `WiseCore/rows.lua`: what WiseCore changes at game start. The parts in the game's item table, the tank's own deprecated flag, its
  sounds, the flamethrower's and the shield's, the shield in the tank's part list, and its category in the fabricator's list.
- `Scripts/main.lua`: the tech tree entries (the flamethrower's and the shield's are made there), the names the game knows tech by, the upgrade step that unlearned the tank, and the
  deprecated flag of every tank that is made. All of it is in memory; no game file is changed.
- `research/regis_tank.md`: how the game hides the tank, read from the running game.
- Test: `lua5.4 RegisTank/tests/main_test.lua` from the repository root.

It needs the WiseCore build that reads row files with tag, id, class and asset edits (after 1.1.6).
