# Regis Tank (1.1.0)

**New in 1.1.0: the tank is ready for the Polar Cap, burns hotter and boosts harder.** A tank you already own gets all four changes.

- The power supply unit works in the Polar Cap. Before, the tank did not run there.
- The cockpit gives 35 cold protection to everyone in the tank, in every seat. For example, if you have 30 on foot, you have 65 in the
  tank, and the cold builds up at a little over half the speed.
- The flamethrower does 60 damage a hit instead of 6, which is 400 a second instead of 40.
- The turbo boost pushes twice as hard. With it, the tank reaches about 135 km/h.

Single-player: the Regis Tank, which the game ships but hides, is back in the tech tree. You find it under Vehicles, in Plastanium
Products, beside the Sandcrawler. It has six parts: chassis, hull, cockpit, engine, power supply unit and treads. Its five optional
parts are entries of their own, right after the tank, and cost 40 intel each: the flamethrower, the dart gun, the shield, the turbo boost
and the inventory. Three unique parts, a stronger engine, hull and dart turret, are made from schematics that the vehicle merchants sell.

It needs [WiseCore](https://www.nexusmods.com/duneawakening/mods/109) 1.1.7 or newer.

**Keep this mod and WiseCore on while you own a tank.** If your world loads without one of them, the game deletes the tank and saves the
world that way. You can get a new one for free: set the crafting costs to 0 in the single-player settings and craft the parts again. The
unique parts also need a new schematic each.

## How to get a tank

1. Learn the tank in the tech tree, under Vehicles.
2. Craft its parts at the Advanced Vehicle Fabricator, in the tank's own category.
3. Place the chassis and weld the other parts onto it. The tank takes four treads.
4. The other five parts are optional. You learn each one, craft it at the same fabricator and weld it on. The tank has two places for
   them. The turret takes a weapon: the flamethrower or the dart gun. The back takes the shield, the turbo boost or the inventory. For
   example, a tank can have the dart gun and the shield, but not the shield and the turbo boost.

## The optional parts

- **Flamethrower.** Fired from the turret seat. It burns Incendiary Gel, which you put into the flamethrower's own inventory once it is
  welded on. The flame reaches about 10 floor tiles and does 60 damage about seven times a second, 400 a second in all. The hand-held
  flamethrowers do 96 to 157 a second.
- **Dart gun.** Fired from the turret seat. It fires Heavy Darts, which you put into its own inventory: five a second, 40 damage each.
- **Shield.** The driver taps the vehicle's ability key (Q) to switch it on or off. While it is on, it takes the damage instead of the
  tank's parts. It holds 500 energy and does not refill on its own: hold the key for a second to recharge it, which takes 10 seconds from
  empty and costs nothing. The shield is off while it recharges and comes back on when you let go of the key. For example, a shield that is
  down to 100 is back at 350 after five seconds of recharging. A tank starts with a full shield each time you load the world.
- **Turbo boost.** The driver uses it with the same key, as in the buggy. With it, the tank reaches about 135 km/h. It has
  no cooldown: it costs power and heat, like every other vehicle's boost.
- **Inventory.** It gives the tank 10 slots that hold a volume of 500.

## The unique parts

Beatriz Luna in Arrakeen and Kahraman Reis in Harko Village sell the schematics for 300,000 Solari each. A schematic makes one part. A
merchant has one of each, and gets a new one at the next restock, once a day. Hold Left Alt on a schematic to see the part's stats. You craft
the part at the Advanced Vehicle Fabricator and weld it on in place of the normal one:

- Regis High-torque Tank Engine: more power, so the tank picks up speed faster and climbs better.
- Plated Tank Body Hull: 2500 armor. The normal hull has 1500.
- High-pressure Tank Dart Turret: 88 damage a dart and 2.5 darts a second. The normal dart gun does 40 with five a second. The turret holds
  60 darts instead of 250, reloads in one second instead of five, and firing it makes no heat.

In the tech tree they are in the last section of the page with the unique recipes, which is in alphabetical order. Like the game's own unique
recipes, each one is a dark outline without a name until you learn it, and the tree's search box finds it only after that.

## What is different from the tank in the game's files

- The dart gun does 40 damage a dart instead of 10, and the unique one 88 instead of 22.
- The power supply unit works in the Polar Cap. The game has polar units for the other vehicles, but none for the tank.
- The cockpit gives 35 cold protection to everyone in the tank, in every seat. That is what the insulated hulls of the other vehicles give.
- The flamethrower does 60 damage a hit instead of 6. It reaches 50 m instead of 20 m, and its flame is wider.
- The inventory has twice the slots and twice the volume.
- The turbo boost pushes twice as hard, and has no wait of 60 seconds before the next one.
- The shield takes hits. In the game's files it only looks like a shield, because the game lets a shield protect characters and never vehicles.
- The shield costs 119 Plastanium Ingots, 138 Particle Capacitors, 88 Cobalt Paste, 44 Improved Holtzman Actuators, 102 Spice Melange and
  2125 water. The game's own recipe was a placeholder of 13 Plastanium Ingots and 500 water.
- The plated hull has more armor than the normal one. In the game's files it has the same.
- The turret's hatch opens while someone sits in the turret, and the ring around the gunner turns with the gun. The game has both, but it
  never told the tank's hull where its turret is.
- Sounds. The game never shipped the tank's own engine, weapon, shield and boost sounds. The tank uses those of the Sandcrawler, the buggy, the
  hand-held weapons and the personal shield.

## Known

- With the Damage Numbers mod showing the damage you deal, burning many enemies at once is slow. With seven burning, the game ran at 5
  frames a second with the numbers shown and at 46 to 49 with them hidden. The tank itself does not cause it.
- On uneven ground the flame does not always go where you aim. The mod does not touch the aiming.
- The Portals mod takes the tank through its portals from version 1.0.5 on, for 35 Spice Residue, when you sit in the driver's seat. From the turret
  seat a portal does not take it.

## How it works

- `WiseCore/rows.lua`: what WiseCore changes at game start. The parts in the game's item table, the tank's own deprecated flag, its
  sounds and those of its optional parts, the flamethrower's damage, range and width, the boost's force, the power supply unit's polar
  grade, the cockpit's cold protection, the shield in the tank's part list, and its category in the fabricator's list.
- `Scripts/main.lua`: the tech tree entries (those of the optional and unique parts are made there), the names the game knows tech by, the
  upgrade step that unlearned the tank, the merchants' schematics, the smoke of the dart guns' flash, the turret's hatch, and the deprecated
  flag of every tank that is made. All of it is in memory; no game file is changed.
- `Scripts/shield.lua`: what the ability key does. The game's four functions for it are empty; this fills them in with the game's own shield
  system.
- `Scripts/cards.lua`: the lines of the stats cards that would otherwise say something about another vehicle.
- In the repository only: `research/regis_tank.md` (how the game hides the tank, and everything that was read or measured) and the tests
  (`lua5.4 RegisTank/tests/main_test.lua`, `cards_test.lua` and `shield_test.lua` beside it, from the repository root).
