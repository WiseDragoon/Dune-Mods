# Regis Tank (0.7.7, in development)

Single-player: the Regis Tank, which the game ships but hides, is back in the tech tree. You find it under Vehicles, in Plastanium
Products, beside the Sandcrawler. It has six parts: chassis, hull, cockpit, engine, power supply unit and treads. Its five optional
parts are entries of their own, right after the tank, and cost 40 intel each: the flamethrower, the dart gun, the shield, the turbo boost
and the inventory. Three unique parts, a stronger engine, hull and dart turret, are made from schematics that the vehicle merchants sell.

**Keep the mod on while you own a tank.** The game deletes a tank when it loads a world without this mod.

## How to get a tank

1. Learn the tank in the tech tree, under Vehicles.
2. Craft its parts at the Advanced Vehicle Fabricator, in the tank's own category.
3. Place the chassis and weld the other parts onto it. The tank takes four treads.
4. The other five parts are optional. You learn each one, craft it at the same fabricator and weld it on. The tank has two places for
   them. One takes a weapon: the flamethrower or the dart gun. The other takes the shield, the turbo boost or the inventory. For example, a
   tank can have the dart gun and the shield, but not the shield and the turbo boost.
5. The flamethrower is fired from the turret seat and burns Incendiary Gel, which you put into the flamethrower's own inventory once it is
   welded on. The flame reaches about 10 floor tiles.
6. The dart gun is fired from the turret seat too. It fires Heavy Darts, which you put into its own inventory, five a second. A dart does four times the
   damage the game gave it: 40 on the stats card instead of 10.
7. The driver uses the turbo boost with the vehicle's ability key (Q), the same way as in the buggy. For example, four seconds after setting
   off the tank drives 98 km/h with it and 63 km/h without it. It has no cooldown: it costs power and heat, like every other vehicle's boost.
8. The inventory gives the tank 10 slots that hold a volume of 500, twice what the game gave it.
9. The driver taps the ability key (Q) to switch the shield on or off. It holds 500 energy and does not refill on its own: hold the key for a second to recharge it, which takes
   10 seconds from empty and costs nothing. The shield is off while it recharges and comes back on when you let go of the key. For
   example, a shield that is down to 100 is back at 350 after five seconds of recharging. A tank starts with a full shield each time you
   load the world.
10. The unique parts are in the tech tree with the game's other unique recipes, and you learn them from schematics. They are in the last
    section of the page with the unique recipes, which is in alphabetical order: High-pressure Tank Dart Turret under H, Plated Tank Body
    Hull under P, Regis High-torque Tank Engine under R. Like the game's own unique recipes, each one is a dark outline without a name until you
    learn it, and the tree's search box finds it only after that. Beatriz Luna in Arrakeen and Kahraman Reis
    in Harko Village sell the schematics for 300,000 Solari each. A schematic makes one part. A merchant has one of each, and gets a new
    one at the next restock, once a day.
    Hold Left Alt on a schematic to see the part's stats. You craft the part at the Advanced Vehicle Fabricator and weld it on in place of
    the normal one:
    - Regis High-torque Tank Engine: more power, so the tank picks up speed faster and climbs better.
    - Plated Tank Body Hull: 2500 armor. The normal hull has 1500.
    - High-pressure Tank Dart Turret: 88 damage a dart and 2.5 darts a second. The normal dart gun does 40 with five a second. The turret holds
      60 darts instead of 250, reloads in one second instead of five, and firing it makes no heat.

## Status

- New in 0.7.7: the turret's hatch is open while someone sits in the turret, and the ring around the gunner turns with the gun. The game has both,
  but it never told the tank's hull where its turret is. The user saw the hatch open with the setting made in the running game (2026-12-23);
  the build itself is not tried yet. (0.7.6 made the setting in a place that did not reach the tank.)
- New in 0.7.5, confirmed in the game: with the unique dart turret on, the gun's picture beside the ammunition has the size of the other guns'.
  The game gave it the picture in 256 pixels instead of the small one, and draws a picture as large as it is.
- New in 0.7.4: the flash of both dart guns has no pink square any more. The square was the flash's smoke: the game shipped it without its
  material. It now has the smoke of the game's hand-held guns. Seen in the running game (2026-12-23) with the flash drawn at the tank's gun;
  the build itself is not tried yet.
- New in 0.7.3: both dart guns have the tank's own flash again, which points forward. It made the wrong part of the flash invisible, so the
  pink square stayed.
- Works in the game (0.7.2, 2026-12-23): the tech tree's search box finds the tank and its normal parts, and a merchant's window shows the
  stats of the unique parts. The flash of both dart guns pointed to the side: it was that of a hand-held gun.
- Known: a character that learned the unique parts with 0.7.0 has them as dark outlines in the tech tree, although the parts can be
  crafted. The game marks a recipe as learned in the tree only the first time it is learned, and 0.7.0 had not told the game about these three
  yet. For example, learning one of them again with 0.7.2 gave one more use and left the outline dark. The one character known to have this was
  repaired by hand (2026-12-23). A character that learns them with 0.7.1 or
  later should not have this problem; nobody has tried that yet.
- Works in the game (0.7.1, 2026-12-23): the welding torch lists the unique parts, no part's name there has "[DEPRECATED]" any more, and the
  unique engine has durability.
- Works in the game (0.7.0, 2026-12-23): the schematics at the merchants, learning them, crafting the parts, and the stats on the parts. The
  game has the schematics, the recipes and what the parts do, but it never offered the schematics anywhere and has no item for the parts, so
  they could not be made. The hull and the dart turret are changed too. The game's plated hull had no more armor than the normal one and
  stopped a little less of each hit. The game's turret did 22 damage a dart and had no flash and no visible darts.
- Works in the game (0.1.0, 2026-12-22, build 27483329): learning the tank, all six parts with name and icon, crafting them, welding them,
  the tank's menu (drive, two passenger seats, refuel, manage), refuelling, driving, and the tank still there after a reload and after a restart.
- Works too (0.2.0, the same day): the tank's category in the fabricator's bar, and sound. The game never shipped the tank's own engine
  sound, so the engine, treads, collisions and destruction use the Sandcrawler's.
- Works too (0.3.0, the same day): the flamethrower. Learning, crafting and welding it, filling it with gel, firing it from the turret seat,
  and its sound. The game has no tech tree entry for it, so the mod makes one, and its own two sounds were never shipped, so it uses those
  of the hand-held flamethrower.
- Known: on uneven ground the flame does not always go where you aim. On built foundations it does. The mod does not touch the aiming
  (`research/regis_tank.md`).
- Works too (0.4.0, the same day): learning, crafting and welding the shield. Its own sounds were never shipped; it uses those of the
  personal shield. The game's recipe for it was a placeholder (see 0.6.4). The ability key did nothing in 0.4.0.
- **Do not start the game without this mod while you own a tank.** The game then removes the tank's chassis, hulls, engine and flamethrower
  when it loads your world, and saves it that way. Seen on 2026-12-22 with 0.5.6, which had an error that kept the parts from loading. Do
  not use 0.5.6; 0.5.7 corrects it.
- New in 0.6.4: the shield costs 119 Plastanium Ingots, 138 Particle Capacitors, 88 Cobalt Paste, 44 Improved Holtzman Actuators, 102 Spice
  Melange and 2125 water. The game's own recipe for it was a placeholder of 13 Plastanium Ingots and 500 water. The price is that of the best
  personal shield, multiplied by how much more the tank's power supply unit costs than the best power pack. The
  fabricator shows it (2026-12-22).
- New in 0.6.3: the shield is heard going on and off. Its sounds are those of the personal shield, which fade out within 20 m, and the driver
  looks at the tank from 15 m away. They now come from the tank's camera instead of the middle of the tank. The sound of a breaking shield,
  added in 0.5.2 for going off, never played because of an error; now it does. The user chose these sounds in the running game
  (2026-12-22), and the build works.
- New in 0.6.2: the dart gun does four times the damage, and the inventory has twice the slots and volume. Both work in the game (2026-12-22).
- New in 0.6.1: the turbo boost has no cooldown any more. The game gave the tank a boost of its own, which is every other ground vehicle's
  plus a wait of 60 seconds before the next one. The tank now has the same boost as the others. Works in the game (2026-12-22). A tank that has
  the booster already gets the change too.
- New in 0.6.0: the dart gun, the turbo boost and the inventory. All three were tried in the running game on test tanks (2026-12-22): the
  dart gun reloads, fires and hurts enemies, the boost makes the tank faster, and the inventory holds items. Not tried yet: learning,
  crafting and welding them, their stats cards, and how they sound.
  - The dart gun's own flash has a big pink square in it, because the game never finished it. The gun got the flash of the hand-held machine
    gun instead (until 0.7.3; see 0.7.4).
  - The game never shipped the sounds of the dart gun firing and reloading, nor those of the boost. The gun uses a hand-held rifle's and the
    boost uses the buggy's. The sound of the darts hitting is the tank's own.
- New in 0.5.8: the flame is narrower than in 0.5.7, which burned too many at once. For example, of enemies standing 1 m apart 15 m away, it
  burns three: the one you aim at and the one on each side. The drawn flame is narrower too. Tried in the game (2026-12-22).
- New in 0.5.7: the flame burns the whole width it is set to. In 0.5.4 and 0.5.5 the flame was set wider, but the game first drops every target
  outside a second, thinner area (the one that frightens people), which the mod had not changed. For example, 15 m away only what was within
  about 50 cm of the point you aimed at burned, whatever the flame's width. That second area now covers the whole flame: 15 m away it burns
  what is within about 4 m of the point you aim at. Tried in the game (2026-12-22): of nine enemies in a row 15 m away, the seven within 3.7 m
  of the aim burned and the two at about 5 m did not.
- Known: with the Damage Numbers mod showing the damage you deal, burning many enemies at once is slow. With seven burning, the game ran at 5
  frames a second with the numbers shown and at 46 to 49 with them hidden. The tank itself does not cause it.
- 0.5.5: the flame was set twice as wide again. It changed nothing in the game, for the reason above.
- New in 0.5.4: three stats cards no longer say something wrong. Every number on the tank's cards is the tank's own, but some lines were made for
  another vehicle.
  - Flamethrower: it showed damage 0 and an explosion radius of 0.0, because those lines only know rockets. It now shows its real damage, 6 a
    hit (400 hits a minute), and its seat instead of the radius.
  - Engine and power supply unit: their top speed and heat were worked out on the Sandcrawler's scale. They now show their armor instead.
- Also in 0.5.4: the flame was set more than twice as wide, because it hit like a gun. This did not widen what it burned (see 0.5.7).
- New in 0.5.3: the shield takes the hits. In 0.5.2 it only looked like a shield: the game lets a shield take damage for characters, never for
  vehicles. While the shield is on, what the tank's parts lose is now given back to them and taken from the shield, point for point. The
  shield has 500 points; an empty one goes off, and holding the key fills it again. Tried in the running game under fire (2026-12-22): the parts
  went back to 100% after each hit and the shield went from 500 to 340 in six minutes. The user's shield tests with 0.5.3 passed the same
  day: the shield ran out under fire, went off by itself, and the parts took damage from then on.
  - The number on the screen follows the shield. The game drew it only when the player sat down to drive, so it stood still while the shield went down.
  - A part that still looks shielded once the shield is off is cleaned. A tread kept the look when the shield was taken off the tank while on.
    Works in the game (2026-12-22).
- New in 0.5.2: the ability key really switches the shield. The game dropped a request made in the middle of a frame, which is when a key
  press comes; the mod now waits for the end of the frame. Tried with the real key in the running game (2026-12-22): a tap switches the shield
  on, with its look and sound, another tap switches it off, and letting go after a hold switches it on. Going off made no sound that could be
  heard, so it now also plays the sound of a breaking shield.
- New in 0.5.1: the shield can be seen. In 0.5.0 the ability key switched it on, but nothing showed. The tank now gets the blue shield the
  game's characters have, on its hull, cockpit, treads and weapon, and the key's icon at the bottom of the screen. Tried in the running game
  (2026-12-22): on, off, and taking the shield off the tank while it is on. With the real key it still did nothing (see 0.5.2).
- New in 0.5.0:
  - The ability key works the shield: on, off and recharging.
  - Every part has a description without "[DEPRECATED]", and its card shows its stats, such as the chassis's fuel capacity. Works in the
    game.
  - The flamethrower reaches 50 m instead of 20 m. Works in the game.

## How it works

- `WiseCore/rows.lua`: what WiseCore changes at game start. The parts in the game's item table, the tank's own deprecated flag, its
  sounds and those of its optional parts, the flamethrower's range and width, the shield in the tank's part list, and its
  category in the fabricator's list.
- `Scripts/main.lua`: the tech tree entries (those of the optional parts are made there), the names the game knows tech by, the upgrade step that unlearned the tank, the
  smoke of the dart guns' flash, and the deprecated flag of every tank that is made. All of it is in memory; no game file is changed.
- `Scripts/shield.lua`: what the ability key does. The game's four functions for it are empty; this fills them in with the game's own shield
  system.
- `research/regis_tank.md`: how the game hides the tank, read from the running game.
- `Scripts/cards.lua`: the lines of the stats cards that would otherwise say something about another vehicle.
- Tests: `lua5.4 RegisTank/tests/main_test.lua`, `cards_test.lua` and `shield_test.lua` beside it, from the repository root.

It needs the WiseCore build that reads row files with tag, id (added and replaced), object, class and asset edits (after 1.1.6).
