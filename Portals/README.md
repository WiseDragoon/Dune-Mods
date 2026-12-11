# Portals (0.0.1, work in progress)

Portals for single-player Dune: Awakening: two pillars with arcs over them make a portal frame, and a console links portals together.
This is an early version: the frame, the shield, the destination choice, the walk-through teleport, the fuel and the vehicles (not yet tried in game) are built; the map-to-map trip is not.
It needs WiseCore, and a WiseCore newer than 1.0.2 that has the `placementGate` piece field. The native helper in WiseCore
reads the Portal Console's storage and takes the fuel out of it; with a WiseCore that does not have it every portal stays red and
the title says so.

- **Portal Pillar** (WiseCore build tab, Foundations): a stone column one storey tall (3.84 m). Aim at a floor and it snaps to the
  nearest of the 4 corners and the middle of that floor tile (the 3 corners and the middle on a triangle floor); aim at a pillar and it stands on top of it. It is always upright
  and takes the angle of the floor. On a triangle floor the alt + wheel turns it to the three directions. In the air it is refused. Where Portals has no spot (the snapped spot has a chest or you in
  it, a slope, or the ground outside a building) the pillar is the game's own: the game's rules for a placeable
  apply, so it may go on any flat ground that is free.
- **Portal Arc** (same tab): the same column lying down, one floor tile long. Aim at the side of a pillar and it lies across the top of
  it, toward the side you aim at; aim at an arc and the next arc goes on from its end. It needs a pillar or an arc to hang on.
- **Portal Console** (same tab): it draws 500 power, can be renamed in Manage, and its storage takes only Spice Residue. Its
  prompts are E for the next portal, F for the previous portal, hold E to open the storage and hold F for Manage. The title shows the
  console's name, or its place in metres until it has a name, and the portal it goes to.

**How a portal is made**

1. Build two pillars the same number of floor tiles apart (1 to 4 tiles), on the same floor.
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
   speed it had turns with it, so a vehicle keeps going the way it now faces.
6. The trip costs fuel, in Spice Residue: 10 on foot, a Sandbike or a Treadwheel 15, a Buggy or a Scout Ornithopter 20, an Assault
   Ornithopter 30, a Sandcrawler 35, and a Carrier Ornithopter 50 plus the price of what hangs from it (40 for a Cargo or Water
   Container, or the price of the vehicle it carries). Put Spice Residue in a Portal Console (hold E to open its storage; it
   takes nothing else). Every Portal Console on the map that the game has loaded holds fuel for all of them (one far away may not be loaded): the trip takes its price from the console you left
   from first, and the rest from the other consoles, by name. With less than 10 in the whole network the shield is red and the title
   says "needs 10 Spice Residue, 4 in the network"; a vehicle that costs more crosses, and is told "not enough Spice Residue (15
   needed, 12 in the network)" and stays where it is. The fuel is taken when you arrive: if the way out is blocked you stay and keep it.
   Walk or drive into a red shield and it tells you why it does not work, in the same on-screen message that names the destination when you pick
   one (for example "Alpha: not enough Spice Residue (10 needed, 4 in the network)"), at most every 3 seconds.
   Only the vehicle you drive travels: a drone or a harvester is not moved, and a passenger in somebody else's vehicle is not handled.

A portal never changes its destination by itself. With nothing picked it goes to the first other portal by name; if that one is
shut, this one turns red and its title says "(not working)", it does not go to the next. Press E or F to pick another. If the portal
it goes to is gone, the title says "(not found)". Only the portals that stand are listed for E and F. A portal whose opening is not clear is not a portal: anything standing in the
opening (a wall, a chest) shuts it, and the title says so. You and your vehicles do not count. One frame has one console, the nearest
one.

Pillars and arcs are placeable pieces of their own, not building pieces, so walls cannot snap to them.

The log (UE4SS.log, lines starting with `[Portals]`) says where the spot is, when the placement is allowed and where each
pillar was built, and each console says what it sees: its frame, its front, the power and the colour of its shield.
