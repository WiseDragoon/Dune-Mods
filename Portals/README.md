# Portals (1.1.0)

**New in 1.1.0: you choose the destination in a list.** Press E at a Portal Console, and a window shows every other portal that stands. The portals of
the map you are in come first, and each of your other maps has its own heading. Click one, and the console goes there. The list marks the portal the
console goes to now with "(current)" and the ones without power with "(no power)". Close the window, or press Escape, and nothing changes. Before, E
went to the next portal and F to the previous one. For example, with 12 portals you could need 5 presses to reach the one you wanted; now it takes one
press and one click. F alone does nothing at a console any more. Hold E still opens the storage, and hold F still opens Manage. This version needs
WiseCore 1.1.9 or newer.

**New in 1.0.6:** three fixes. First, when something stands in the way out, you come out at the nearest free place, up to 60 m around the portal, instead of being
sent back. In 1.0.5 a vehicle whose way out was blocked could even be put under the floor: the game pushes a vehicle out of whatever is in its way and reports that it
arrived, and the mod believed it. The mod now checks where you really are after every move. Example: walls stand in front of a portal and a Regis Tank does not fit
between them. In 1.0.5 it ended up 8 m under the floor; in 1.0.6 it comes out 16 m from the portal, on the same floor. Second, after a trip to another map your vehicle
is always brought near you. In 1.0.5 it could stay behind at the edge of the map, more than a kilometre away, when it did not fit in front of the portal. Third, trips
are always paid for. In 1.0.5, after some trips between maps, the game could refuse the payment, so the trip was free.

**New in 1.0.5:** two changes. First, the Regis Tank from the Regis Tank mod goes through portals, for 35 Spice Residue. You have to sit in the driver's
seat: from the turret seat a portal does not take the tank. Second, you no longer fall through terrain that is still loading. The game needs a few
seconds to load the terrain round a portal that is far away, and in 1.0.4 you and your vehicle could fall through it as soon as you came out. The mod now
holds you where you came out until the ground is there, for 20 seconds at most, and if you fall through all the same it puts you back. Floors and
foundations are solid from the start, so build some in front of your portals (step 5 of "How a portal is made" says how much). Example: a portal stands half
on floor and half on sand. In 1.0.4 a vehicle that came out there could fall far under the base; in 1.0.5 a Regis Tank is held there for 8 to 9
seconds and then drives on.

**New in 1.0.4:** arcs now snap to pillars on low ground. Portals used to leave out every pillar and arc standing more than 10 metres under the
map's zero height, so in a low part of the map the arc preview found no pillar to snap to ("no pillar stack or arc under the aim" in the log), and a
Portal Console there could not find a finished portal either. Pieces are now counted at every height. Example: you build a pillar 170 metres under the
zero height. In 1.0.3 an arc aimed at its top found nothing; in 1.0.4 it snaps one storey above the pillar's foot, as it does anywhere else. Nothing
else changed.

**New in 1.0.3:** Portals no longer looks for the game's Manage window class in a map where no Portal Console stands. That class is only
loaded in a map with a base, so in a map such as Arrakeen or Smuggler's Run the lookup failed twice every second, about 28 milliseconds
each time, and in the Storage Sorter it showed as a stutter once a second. Portals did the same lookup every second, so it now does it
only where a Portal Console stands. Nothing else changed.

**New in 1.0.2:** a portal built in the Deep Desert is now listed in your other maps even when you appeared in the Deep Desert far from its three
arrival points. The game unloads those points a few seconds after a map loads when you are far from them, and the mod used to read them only while they
were loaded, so it never published a portal built there and Hagga Basin and the Polar Sink never listed it. The mod now ships the arrival points of Hagga
Basin, the Polar Sink and the Deep Desert, looks for them again every time you load into a map, and keeps the list it read last. A portal uses that list
first and the shipped one when there is none. Example: you appear in the Deep Desert 13 km from its nearest arrival point and build a portal. In 1.0.1 your
other maps never listed it. In 1.0.2 they do, and a trip to it lands you at the arrival point nearest to it and then at the portal.

Portals for single-player Dune: Awakening: two pillars with arcs over them make a portal frame, and a console links portals
together. A pentashield fills the frame, and you walk or drive through it to come out of the portal you picked, in the same map or in
another one (Hagga Basin, Polar Sink and Deep Desert). Every trip costs Spice Residue.

It needs WiseCore 1.1.9 or newer: the `placementGate` piece field lets a pillar stand on another pillar, the native helper in
WiseCore reads the Portal Console's storage and takes the fuel out of it, and since 1.0.1 the Lua files Portals shares with other
mods (the building grid, the native helper's Lua side, the settings upgrade, the Mod Settings link, the title redraw and, since 1.1.0, the list's window) are
WiseCore's too, in its `Scripts/shared` folder, so Portals carries no copy of them. Its `mod.json` asks for WiseCore 1.1.9 or newer.

- **Portal Pillar** (WiseCore build tab, Special section): a stone column one storey tall (3.84 m). Aim at a floor and it snaps to the
  nearest of the 4 corners and the middle of that floor tile (the 3 corners and the middle on a triangle floor); aim at a pillar and it stands on top of it. It is always upright
  and takes the angle of the floor. On a triangle floor the alt + wheel turns it to the three directions. In the air it is refused. Where Portals has no spot (the snapped spot has a chest or you in
  it, a slope, or the ground outside a building) the pillar is the game's own: the game's rules for a placeable
  apply, so it may go on any flat ground that is free.
- **Portal Arc** (same tab): the same column lying down, one floor tile long. Aim at the side of a pillar and it lies across the top of
  it, toward the side you aim at; aim at an arc and the next arc goes on from its end. It needs a pillar or an arc to hang on.
- **Portal Console** (same tab): it draws 500 power (a setting, below), can be renamed in Manage, and its storage takes only Spice Residue. Its
  prompts are E to choose the portal it goes to, hold E to open the storage and hold F for Manage. The title shows the
  console's name, or its place in metres until it has a name, and the portal it goes to.

**Settings** (the launcher's gear, or Mod Settings when it is installed; `mod.ini`)

- **Console power draw** (0 to 1000, default 500): how much power one Portal Console adds to its base's power use. WiseCore writes it
  into the console's row when the game starts, so a change applies at the next start. Example: with 250, two consoles add 500 power together.
- **Fuel price (multiplier)** (0.5 to 5, default 1): what a trip costs in Spice Residue, as a multiple of the standard price: 0.5 is half the
  price, 1 the standard price and 5 five times the price. The price of a whole trip (a Carrier and what it carries) is rounded once, to a
  whole number, and is never under 1. It applies within a few seconds, without a restart. Example: with 1.5, a trip on foot costs 15 Spice
  Residue instead of 10, and a Scout Ornithopter 30 instead of 20. The console's title, the shield's colour and the message at a red shield
  use the new price too.

**How a portal is made**

1. Build two pillars the same number of floor tiles apart (1 to 16 tiles, so a frame can be as wide as a Carrier Ornithopter needs), on the same floor.
2. Put an arc on top of the pillars over every tile of the gap. Pillars may be stacked on pillars: the arcs go on top of the
   pillars at the same height on both sides.
3. Build a Portal Console within 8 m of the frame. The direction of its build arrow is the front of the portal: things that are
   teleported to this portal will appear on that side.
4. A pentashield fills the opening. It is off when the console is switched off or the base has too little power. It is red when
   the portal has no other portal to go to, or the portal it goes to has no power or is shut (an arc broken, something standing in
   its opening, no frame), or the network has no fuel. It is green otherwise.

5. Walk or drive through a green shield, from either side. You come out of the portal it goes to, on its front side, moving away
   from it, and your view turns with you. A red or off shield takes nobody. After you come out, move away from the portal before you
   go back in. A vehicle comes out as far from the portal as its own half-size plus 60 cm (at least as far as a walker), and the sideways
   speed it had turns with it, so a vehicle keeps going the way it now faces. An Ornithopter keeps its own flight direction apart from your view, so that is
   turned too. A tall vehicle may pass a little above or below the opening (as far as its body is high) and still be taken; one that goes
   through further out is not, and the log says where it went through. What hangs from a Carrier is teleported with it, kept where it hung.
   The game takes a moment to load the terrain round a place that was far away, and until then you would fall through it. So the mod
   holds you and your vehicle where you came out until the ground is there, then lets you go at the speed you had. For example, a portal whose
   front is half floor and half sand holds you until the sand is loaded, and one in the middle of a large floor does not hold you at all. After a
   second it says "waiting for the ground to load". It waits 20 seconds at most. If you fall through the ground all the same, the mod puts you back
   where you came out and waits again. A portal whose front hangs over a drop of more than 10 m holds you for about 6 seconds, because the mod cannot
   tell a drop from ground that is still loading.

   **Build floors or foundations in front of your portals.** They are solid from the start, so a portal with enough floor around it lets you go at once.
   For example, a Regis Tank waited 8 to 9 seconds at a portal that stands half on floor and half on sand, and did not wait at all at a portal with floor all
   around it. On foot you need about 2 tiles of floor out from the front of the portal and 2 tiles to each side of its middle. A Buggy needs about 3 tiles out,
   2 to each side and 1 behind the portal, and a Regis Tank about 5 tiles out, 3 to each side and 1.5 behind the portal. A portal takes a vehicle when
   the middle of the vehicle passes through it, so half of the vehicle needs room behind the portal: the tank is about 3 tiles long, so it needs 1.5.

   **When something stands in the way out, you come out at a free place near the portal.** The mod tries the exact spot first, then a little further out, then the middle of
   the opening. When you or your vehicle fit in none of them, it looks for the nearest free place up to 60 m around the portal: first on the same floor, which can be another
   room, then on a higher or lower level, then on a roof, and at last on uneven ground or a rock. It never takes a place under the ground. For example, with walls in front of the portal
   your Regis Tank can come out 20 m away in the next room, and you may have to take down a wall to drive it out. A message tells you how far from the portal you are.
   When the terrain there is not loaded yet, you wait high in the air above the front of the portal for a few seconds, and then you are put down. Stay in your vehicle until then.
   If there is no free place at all, you go back to where you went in, and the trip costs nothing.

   **Your vehicle is never left far from you.** On a trip to another map the game first puts you and your vehicle at the edge of that map, and the mod brings you both
   to the portal. When there is no room for the vehicle in front of the portal, you go ahead to the portal, the mod puts the vehicle on the nearest free place in the same way,
   and then puts you back in its seat. If there is no free place at all, you go back to your vehicle at the edge of the map, so that you are not left without it.
6. The trip costs fuel, in Spice Residue (the standard prices, which the Fuel price setting scales): 10 on foot, a Sandbike or a Treadwheel 15, a Buggy or a Scout Ornithopter 20, an Assault
   Ornithopter 30, a Sandcrawler or a Regis Tank (from the Regis Tank mod) 35, and a Carrier Ornithopter 50 plus the price of what hangs from it (40 for a Cargo or Water
   Container, or the price of the vehicle it carries). Put Spice Residue in a Portal Console (hold E to open its storage; it
   takes nothing else), or let the Storage Sorter do it: with its "Refill generators" setting on, a Sorter in the same base fills every Portal Console of that base from the base's storage. Every Portal Console on the map that the game has loaded holds fuel for all of them (one far away may not be loaded): the trip takes its price from the console you left
   from first, and the rest from the other consoles, by name. With less than 10 in the whole network the shield is red and the title
   says "needs 10 Spice Residue, 4 in the network"; a vehicle that costs more crosses, and is told "not enough Spice Residue (15
   needed, 12 in the network)" and stays where it is. The fuel is taken when you arrive: if there is no free place for you near the other portal, you stay and keep it.
   Walk or drive into a red shield and it tells you why it does not work, in the same on-screen message that names the destination when you pick
   one (for example "Alpha: not enough Spice Residue (10 needed, 4 in the network)"), at most every 3 seconds.
   Only the vehicles in this price list travel. For any other vehicle you drive the portal does nothing, and the log says "a portal does not move this kind of vehicle".
   Taken through in game so far: on foot, a Sandbike, a Buggy, a Regis Tank, a Scout Ornithopter, and a Carrier Ornithopter with a Cargo Container
   or a Scout hanging from it. The other vehicles have their price and go through the same code, but have not been tried yet.

**Going to another map (Hagga Basin, Polar Sink and Deep Desert)**

Every map keeps its own portals, and each map writes the list of its portals and its arrival points to `maps.txt` in the mod's folder while you are in it. A console lists the portals of the other maps too, after the ones of its own map in alphabetical order of their titles, with the map's name in front: for example "To: Polar Sink: Ice base". What you see is what that map showed when you last left it, because nothing can change in a map you are not in. A console with nothing picked still goes to a portal of its own map, so building a portal in another map changes nothing until you pick it.

The Deep Desert works the same way as the Polar Sink: its portals are listed with "Deep Desert" in front, and the game takes you in at the Deep Desert's arrival point nearest to the portal you picked (it has three, far apart). A trip from Hagga Basin to a portal built in the Deep Desert and back worked in game.

The arrival points of each map (the places where the game puts you when you travel into that map) come with the mod, so a trip never depends on having seen them. The game unloads them a few seconds after a map loads when you are far from them, which is what happens when you appear in the Deep Desert 13 km from its nearest arrival point, so the mod could not always read them. Every time you load into a map the mod looks for its arrival points. When it finds any, it writes the whole list for that map to `maps.txt`. When it finds none, it leaves the list as it was. A portal uses the list in `maps.txt` first, and the list that comes with the mod when `maps.txt` has none for that map. Example: you appear in the Deep Desert 13 km from its nearest arrival point and build a portal there. Nothing is loaded, so `maps.txt` gets the portal but no arrival points. The portal is still listed in Hagga Basin, and the trip to it uses the Deep Desert's list that comes with the mod.

1. Build a portal and a console in each map, and give them names.
2. Press E at the console in Hagga Basin and click "Ice base" under Polar Sink. The title then says "To: Polar Sink: Ice base".
3. Walk or fly through the green shield. The game asks "Are you sure you want to travel to Polar Sink?": press Confirm.
4. The game takes you to the Polar Sink, and a few seconds later the mod moves you to the front of the portal you picked. Cancel costs nothing and puts you back where you stood; the shield waits a moment before it asks again.

The price is the same as inside a map, and it is taken from the consoles of the map you leave, when you press Confirm. Every kind of traveller is asked, a ground vehicle and a Carrier with a load too, and the log says what came. A vehicle comes out in front of the portal, and a second later the mod sits you back in it by running the game's own "get in" action for you (it worked in game after a trip with a Scout and with a Sandbike); if the game refuses, you stand beyond the vehicle's nose, the mod tells you, and you get in yourself. A Carrier's load that the game brings is put back under it, where it hung but at least 3 m down (the Carrier comes out a little higher for that, so the load is not in the floor), because the game lets go of it on a map change. Once you sit in the Carrier again the mod presses the Carrier's harness key for you (a second down, then up, as the game's own key does) and the Carrier takes the load up again. This worked in game after a real trip with a Carrier and a Cargo Container: the container came out about 10 m under the Carrier and was taken up again 3 seconds after the key went up. If the load is not held a few seconds after that, the mod tells you and you grab it yourself; do not press the harness key yourself until the log or the message says so, because the key lets go of a load the Carrier already holds. If you press Cancel, or the dialog is closed in some other way, nothing is taken and the next step through the shield asks again (after 8 seconds). The portal you go to has to be loaded when you arrive: if it is not found within a minute the mod says so and leaves you where the game put you.

A portal never changes its destination by itself. With nothing picked it goes to the first other portal by name; if that one is
shut, this one turns red and its title says "(not working)", it does not go to the next. Press E to pick another. If the portal
it goes to is gone, the title says "(not found)". Only the portals that stand are in the list. A portal whose opening is not clear is not a portal: anything standing in the
opening (a wall, a chest) shuts it, and the title says so. You and your vehicles do not count. One frame has one console, the nearest
one.

Pillars and arcs are placeable pieces of their own, not building pieces, so walls cannot snap to them.

The log (UE4SS.log, lines starting with `[Portals]`) says where the spot is, when the placement is allowed and where each
pillar was built, and each console says what it sees: its frame, its front, the power and the colour of its shield.
