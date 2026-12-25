# Elevator (1.5.0)

**New in 1.5.0: you choose the car's tiles from pictures.** Hold E on a car's console, and a window shows every kind of tile the car can have, with the
picture the build menu has for it. Click one, and the whole car changes. Close the window, or press Escape, and nothing changes. Before, each hold of E
gave the next kind. For example, to go from Observer Floor to Sardaukar Floor you had to hold E 13 times; now you hold it once and click. This version
needs WiseCore 1.1.9 or newer.

Single-player elevators for Dune: Awakening, built from game models (WiseCore build tab, Structural section). Everything works through the
game's own interaction prompts and keys.

- **Elevator Platform** (1×1), **2×2**, **3×3**, **3×4**, **3×5** and **5×9**: place one on the bottom floor of a
  shaft. A moving car appears there, that many floor tiles (5.12 m each way), snapped to the building grid, filling
  the shaft (see [Where the car goes](#where-the-car-goes)). The platform's console rides on the car.
  - Prompt: **Elevator (current floor)** with the car's floors listed (the top one first) and numbered, then **E Up**,
    **F Down**, **hold E Change tiles (current tiles)**.
  - **1–9**: while you look at the car's console, a number key sends the car to that floor of the list (1 is the
    lowest). Meanwhile your hotbar's 1–8 are off, so the key does not also use a hotbar slot. A 10th floor and
    above are listed without a number; Up and Down reach them.
  - As the car comes to a stop, it plays the sound of a CHOAM Facility door opening: half before it stops, half
    after.
  - **Doors and hatches in the shaft** (see [Shaft doors](#shaft-doors)): the doors and hatches of the shaft on the
    floor where the car stops open as it arrives and stay open until it leaves, then they close.
  - The car stays where you left it: when the world loads, it comes back at the floor where it last stopped.
  - Vehicles ride the car too (sandbikes, buggies, ornithopters...): parked on it, or with you in them. They stay
    exactly on the car at any speed, instead of hanging in the air or bouncing, and pass the pentashields across the
    shaft, as you do. Get out once the car has stopped:
    while it moves, the game does not let you back in. Getting out on the way up still lands you on the car (the
    camera dips under it for a moment).
- **Elevator Platform 1 Triangle**, **2 Triangles** and **4 Triangles**: the same, for a shaft of triangle floors.
  Place one on a triangle foundation or floor on the bottom floor of the shaft. The car is made of triangle tiles
  (side 5.12 m): one triangle, two triangles side by side (a rhombus), or four triangles (a triangle twice as big).
  The triangle under the platform is always one of them (see
  [Where the car goes on triangles](#where-the-car-goes-on-triangles)). Prompt, number keys, vehicles and sound are
  the same as on the square platforms.
- **Elevator Platform (variable)**: one platform for any shaft. Place it on the bottom floor of the shaft and its car takes
  the shape of the shaft: from one tile up to 60 (6×10, 4×14...), and not only rectangles: a C, an L or a ring of tiles all
  work, on square floors, on triangle floors, or on a base that has both (a shaft of squares and triangles together). With no shaft
  around it, the car is one tile. Once built, the car keeps its
  shape until the platform is demolished or moved (see [The variable platform](#the-variable-platform)). Prompt, number
  keys, vehicles and sound are the same as on the other platforms.
- **Elevator Call Console**: put one on each floor beside the shaft, including the bottom floor. The car stops level
  with the floor each console stands on.
  - Prompt: the floor's name, **E Call the elevator**, **hold F Manage**.
  - Rename a floor in **Manage → General Settings**; the game saves the name.
  - Unnamed floors are called **Base** (the platform's floor), **1st Floor**, **2nd Floor**… above it and
    **Basement 1**, **Basement 2**… below it.
- **Teleporter** (kept from 0.1): call consoles with no car in their column show **E Up / F Down** and teleport
  between floors, named Floor 1, Floor 2…

Consoles snap to one of 8 spots of their grid cell (a side's middle or a corner), whichever is nearest to where you put
them. They keep the angle you built them at, rounded to 45° of the building's grid. On a triangle floor a console
snaps to one of the 3 corners of that triangle (never the middle of an edge) and keeps its angle rounded to 30° of
the triangle. A call console on a triangle floor beside a square car still goes by that car's grid, as before 1.1.

The build preview already shows the console where it will stand. Aim at the floor: the preview of a call console or a
platform jumps to the spot and angle its console will have, and each Alt+wheel notch turns it one direction (45°, or
30° on a triangle floor). The game then builds, and saves, the piece right there. With the crosshair
elsewhere than on a floor, or off a building, the preview is the game's, and the console still snaps once built.

The preview of a **platform** also shows its car: green, see-through tiles, drawn like the game's own build preview,
where the car will stand once the platform is built, by the same rules as the built car (see
[Where the car goes](#where-the-car-goes)). They are the tiles you chose for a platform at that spot before, else
Observer Floor (Duneman Triangle Floor on a triangle car). A spot where a car already stands shows no car. A big car, like
the 5×9, comes in over a few frames. Example 1: you aim a 3×4 platform at a cell of a building that has no shaft cut
around it. The preview jumps to the console's spot, and twelve green squares show the car running 4 tiles the way the
console faces. Turning the console with Alt+wheel turns the car with it. Where a shaft is cut, the car fills the shaft
and turning the console does not move it. Example 2: you aim a 2 Triangles platform at a corner of a triangle floor. The
preview jumps to that corner, and two green triangles show where the car will be, the floor's triangle and the one across
its opposite edge. Turning the console does not move them, and aiming at another corner moves them to grow away from that
one. When you place the platform, the car appears exactly there. While you move a platform with the build tool's Move, its
car is hidden (tiles and collision) and the preview shows the ghost of the car at the new spot; the car comes back where you put the platform
down, or where it was if you cancel. (Before 2026-12-13 the real car followed the platform with its collision, and raised it every few seconds.)

The keys are the game's own: E is its Interact, and F is its tap and hold actions. While you look at a console, the
game sends F to the prompt (no drinking). The mod's own keys are 1–9, and they only act while you look at a car's
console.

Needs **WiseCore** (1.1.9 or newer; the pieces are WiseCore pieces, and the Elevator also reads WiseCore's shared Lua files, its building grid among them, and uses its native helper). It no longer needs NBS Core. **Updating from
0.9.x:** pieces placed with 0.9.x are NBS pieces; dismantle them before updating (with NBS Core still installed), then
build them again. Tile choices in `tiles.txt` are kept per platform spot, so a platform rebuilt where it stood gets
its tiles back.

## Tiles

Hold E on a car's console and click one of these 17 game pieces in the window that opens (the prompt line and the window name the
current ones). Nothing opens while the car moves:

| Set | Pieces |
|---|---|
| CHOAM Facility | Rooftop, Floor, **Observer Floor** (the default) |
| CHOAM Shelter | Rooftop, Floor |
| Harkonnen Stronghold | Rooftop, Floor |
| Atreides Stronghold | Rooftop, Floor, Caladan Palace Ceiling |
| Duneman | Floor |
| Smuggler | Floor |
| Water Shipper | Floor, Floor 2 |
| Sardaukar | Rooftop, Floor, Floor 2 |

The game spells it Sardaukar. A car of triangles has these 13 triangle pieces instead, in the same window:

| Set | Pieces |
|---|---|
| Duneman | Triangle Floor (the default) |
| Atreides Stronghold | Triangle Rooftop, Triangle Floor |
| CHOAM Facility | Triangle Rooftop, Triangle Floor |
| CHOAM Shelter | Triangle Rooftop, Triangle Floor |
| Harkonnen Stronghold | Triangle Rooftop, Triangle Floor |
| Sardaukar | Triangle Rooftop, Triangle Floor |
| Smuggler | Triangle Rooftop, Triangle Floor |

A variable platform whose shaft is made of squares and triangles together (see [The variable platform](#the-variable-platform))
shows a square piece on each square and a triangle piece on each triangle, so it wears a pair, and the window shows the square piece of each. These 14 pairs are the
ones that exist in both lists; the square piece names the pair:

| Pair | Square | Triangle |
|---|---|---|
| CHOAM Facility Rooftop | Rooftop | Triangle Rooftop |
| CHOAM Facility Floor | Floor | Triangle Floor |
| CHOAM Shelter Rooftop | Rooftop | Triangle Rooftop |
| CHOAM Shelter Floor | Floor | Triangle Floor |
| Harkonnen Stronghold Rooftop | Rooftop | Triangle Rooftop |
| Harkonnen Stronghold Floor | Floor | Triangle Floor |
| Atreides Stronghold Rooftop | Rooftop | Triangle Rooftop |
| Atreides Stronghold Floor | Floor | Triangle Floor |
| Caladan Palace Ceiling | Caladan Palace Ceiling | Atreides Stronghold Triangle Floor |
| Duneman (the default) | Floor | Triangle Floor |
| Smuggler | Floor | Triangle Floor |
| Sardaukar Rooftop | Rooftop | Triangle Rooftop |
| Sardaukar Floor | Floor | Triangle Floor |
| Sardaukar Floor 2 | Floor 2 | Triangle Floor |

A piece with no partner in the other list is left out of that window: Observer Floor, Water Shipper Floor and Floor 2 (squares
only), and Smuggler Triangle Rooftop (triangles only). A car of squares only has the 17 square pieces, and a car of
triangles only the 13 triangle pieces, as before. The pair is saved in `tiles.txt` under its square piece's name.

- Each piece's walk surface is set level with the floors, so you can change tiles while standing on the car.
- The choice is per elevator and saved at once in `tiles.txt` in the mod's folder, by where the platform stands.
  The launcher keeps that file when it updates the mod.
- To go back to the default (Observer Floor; Duneman Triangle Floor on a triangle car; Duneman Floor with its Triangle Floor on a car of both), choose it in the window, or delete the
  elevator's line from `tiles.txt`.

## Where the car goes

The platform's console stands where you built it (its tile's spot and facing; it faces the way its screen does). Its
tile is always one of the car's. The car goes, in this order:

1. **Into the shaft, when the building shows one.** A shaft is a place the car's size closed on at least 3 of its 4
   sides: by the floors above the platform around an opening cut in them, or at the platform's level by walls,
   railings, windows or doors along the sides, or pillars at both ends of a side. Nothing may stand inside it. A long
   car turns to fit. The console can then be anywhere on the car, facing any way. One wall or floor edge beside the
   car is not a shaft.
2. **Otherwise, the way the console faces**, from its tile:
   - **console at a corner of its tile:** its tile is a corner tile of the car. Facing diagonally, the car spreads both
     ways it faces; facing straight, that way and, across, away from the console's corner.
   - **console at the middle of a side of its tile:** its tile is the middle tile of a side of the car, and the car
     runs the way the console faces (on a 2×2, which has no middle tile: its tile and the one on its right, looking
     the way the car runs). Facing diagonally, it runs across the side of the tile the console stands at.
   - A long car (3×4, 3×5, 5×9) runs lengthwise the way the console faces, so the console is on a short side. From a
     corner facing diagonally, the length goes 45° to the right of its facing (turn the console straight to choose).

The car is placed when it appears: when the platform is built, and every time the world loads. Building the shaft
after the platform? Reload, or build the platform again. (The variable platform works differently: it keeps the shape it
had when it was built, see [The variable platform](#the-variable-platform).)

## Where the car goes on triangles

A triangle platform's own triangle is the car's first tile. The car's console stands at the nearest of that triangle's 3
corners (never the middle of an edge), and the car's corner is there. A 1 Triangle car is just the platform's triangle.
A 2 or 4 Triangles car goes, in this order:

1. **Into the opening, when the floors above show one.** If the floors above the platform are cut open over some of
   the places the car could take, and not over others, the car takes the opening, and the console can be anywhere on
   it. (With the floors above covering every place, or no floors above, nothing is known and the next rule decides.)
2. **Otherwise, away from the console's corner**, whichever way the console faces:
   - **2 Triangles:** the platform's triangle and the one across the edge opposite the console's corner, so the car
     is a rhombus with its sharp corner at the console.
   - **4 Triangles:** a triangle twice as big, with its corner at the console. The platform's triangle is the corner
     triangle there, and the triangle across its opposite edge is the middle one.

Example, a 4 Triangles platform on a triangle floor, with the point of the triangle toward you and its base away from
you:

1. Put its console at the point, and the big triangle has its corner there, growing away from you. The triangle across
   the base is the middle one, and the two beside it complete the car.
2. Put the console at the corner on the right of the base instead, and the car grows the other way, away from that
   corner.
3. Turn the console any way before building: the car stays the same.

If there is no triangle floor under the platform (a square floor, or no building), the car's first triangle is put on
the platform's grid cell with its point toward where the console faces, and the rest follows the same rules. The log
says "not on a triangle floor".

## The variable platform

The **Elevator Platform (variable)** has no size of its own: its car is the shape of the shaft it stands in, from one
tile up to 60 tiles. The floor under the platform decides the kind of tile: a square floor gives square tiles, a triangle
floor gives triangle tiles. In a base that has both, a shaft can be made of both: see **On squares and triangles together**
below. Its console stands on the platform's own tile, as on the other platforms.

**On a square floor,** the shaft is every tile joined to the platform's tile that has no floor above it and is closed on at
least 3 of its 4 sides. Looking along one of a tile's 4 directions, that direction is closed when, within 60 tiles, you
reach a floor above the next tile, a wall, railing, window or door along a side, or pillars at both ends of a side. So the
shaft can be an opening cut in the floors above, or a frame of walls at the platform's level with one open side, and its
shape is free: a rectangle, a C, an L, a ring. A wall along a side stops the car there. Nothing may stand inside the shaft:
a wall or a pillar inside it, a floor above the platform itself, or a shaft of more than 60 tiles gives a car of one tile.

**On a triangle floor,** the shaft is the opening cut in the floors above: every triangle joined to the platform's across
an edge that has no floor above it, closed all round by floors above. Walls are not looked at. An opening that is open all
round (no floors above around it), or of more than 60 triangles, gives one triangle.

**On squares and triangles together,** the squares of such a base stand turned to the angle of the triangles round them, so no
grid holds them. The shaft is then found piece by piece: from the floor piece the platform stands on (a square or a triangle),
every floor piece at the same level that touches it along a side, and so on, as long as no floor is above the piece. A side
with a wall on it stops the car there, and so does a piece with a floor above it. Example 1: a ring of 5 squares and 8
triangles in a Sardaukar base, with floors above all round it: the car is those 13 pieces, a square tile on each square and a
triangle tile on each triangle, whichever of the 13 the platform stands on. This is tried first; it is used only when it finds
both kinds, so a shaft of squares only or of triangles only is read as described above. The shaft is refused (and the other
ways tried) when a side of it is open (no wall and no floor piece beyond it), when a wall stands on a side between two of its
pieces or a pillar on a corner that is inside it, and for more than 60 pieces. The floor pieces of one level are told apart by
their height: they must stand within 60 cm of the platform's floor piece (measured on that base: 0.1 cm).

**With no shaft** (or no building at all) the car is one tile: the platform's own tile on its floor, or at the platform's
own place off every building. The log says why ("no shaft found: ...").

**The shape is kept.** The first time the car is placed, the mod reads the shaft once and writes the shape to `shapes.txt` in
the mod's folder, by where the platform stands (like `tiles.txt`). From then on the car has those tiles whatever happens to
the shaft: a floor above taken out, a wall built, the world loaded again. Only two things change it:

- **Demolishing the platform** forgets the shape, when you are within about 60 metres of it as it goes. A platform built
  there later is a new one and reads the shaft as it is then. A platform that vanishes while you are far away has only
  streamed out of the world, and quitting the game or travelling takes every piece away at once: in both cases the shape
  stays.
- **Moving the platform** with the build tool (Move) forgets the shape of the old place. While you carry it the car is
  hidden and the preview shows the ghost of the car it would have where you aim. Put down at the same place (a cancelled
  move), the car keeps its shape. Put down elsewhere, it reads the shaft there, and its tiles grow or shrink to fit.

Because of that, a platform built before its shaft stays one tile. To give it the shaft, pick it up with Move and put it down
inside the shaft (even a tile away), or demolish it and build it again. To make one car read its shaft again by hand, close
the game and delete that platform's line from `shapes.txt`.

Example, a C of 7 squares:

1. On the floor above, cut an opening in the shape of a C: 3 tiles wide and 3 tall, with the two tiles right of the middle
   one left as floor.
2. On the bottom floor, build the **Elevator Platform (variable)** on the middle tile of the C's back. The car appears, 7
   tiles, one on each square of the C. The platform's tile is the car's first.
3. Call consoles beside the shaft work as with any car, and a vehicle on any of the 7 squares rides with it. One parked in the
   notch of the C, inside the C's bounding box but on none of its squares, stays. The same goes for doors and hatches: those
   beside the car or over one of its squares open and close with it, those in the notch are left alone.
4. Fill the opening with floor again, or knock it all down: the car keeps its 7 tiles.
5. Pick the platform up with Move and put it down in a 2×3 shaft elsewhere: the car becomes 6 tiles there, and `shapes.txt`
   keeps the new shape only.

## Building a shaft

1. Pick a column of building-grid cells the car's size. On the bottom floor, keep the floor tiles. On every floor
   above, leave that column open, so the car can pass.
2. Place the **Elevator Platform** on the bottom floor, inside the column, where its console should be.
3. Place an **Elevator Call Console** on each floor next to the opening, including the bottom one. It must stand
   no more than one tile from the car's edge (the Shaft reach setting).
4. Step on the car, look at its console, and press E.

The car does not check the shaft for obstacles: if the column above is not open, the car passes through the floor and
you hit it. Openings are fall hazards when the car is elsewhere. Railings or the Observer Railing Gate help.

## Shaft doors

Doors in the walls of the shaft and hatches over it work with the car, on the floors where it stops:

- When the car leaves a floor, the doors and hatches of the shaft on that floor close. When it is about to stop at a
  floor (2.5 seconds before), the doors and hatches of the shaft on that floor open. They stay open while the car is
  parked there.
- **The mod only works doors while a car is moving.** A parked car touches no door, so a door you close or open by hand
  stays as you left it, whatever the car does. Nothing is locked: you can open, close or build at any door at any time.
- A door belongs to a stop when it stands on that floor (within 30 cm of the car's walk surface) and no more than the
  Shaft reach (1 tile by default) from the car's edge, measured from the car's real outline: a square, a rectangle or a
  car of triangles are all measured the same way. A hatch belongs to it when it is inside the car's outline. If two cars
  would both claim a door, the nearer one has it. Doors of other floors and of other shafts are never touched. There is
  no limit on how far from you a door may be.
- The mod opens and closes them like a hand does (the same press as holding E at the door), so the game's own sounds,
  animation and rules apply: a door with someone standing in its doorway does not close until they step out (the mod
  asks again every half second until the car has stopped).
- The mod reads each door's state from the game (the same state the game saves in the world), so it presses a door only
  when it is not already as wanted, and it knows when the door has followed. It was checked on the 32 kinds of door and
  hatch that can be built so far (wide, tall and small doors, hatches, outpost, shelter and Level 2 doors, garage doors,
  and the Twitch, Sardaukar, Smuggler, Water Shippers and Desert Mechanic ones). A door laid out differently (a kind the
  game adds later) is skipped with a log line saying why.
- While a car holds a door open, that door's own **close automatically** setting is switched off, because the game would
  close it after about 10 seconds. The setting goes back when the car leaves that floor. A door whose setting you had
  switched off yourself is never touched that way. The doors the mod switched off are listed in `doors.txt` in the mod's
  folder, so the setting is restored by the next car that leaves that floor even if the game was quit meanwhile.
  The game takes that setting only when your character is within about 10 metres of the door (opening and closing reach
  much farther). So for a door more than 9 metres from you the mod moves your character next to it for that one call and
  puts it straight back at the same spot, facing the same way, in the same instant: nothing is drawn in between. This
  is done only in a short moment after the car has stopped (0.6 seconds after it, when the floor key is normally
  up and you have landed), never at the start of a ride and never while any car moves: moving the character then made
  riders fall or jump. In practice you are hardly ever moved: the doors of the floor being left get their setting
  back at the very start of the ride, while you stand next to them on the car, and the doors of the floor being
  reached are next to you when the car stops, so both are sent from where you stand. Only a door more than about 9
  metres from you at that moment (a big car, or you standing away from the car) needs the move.
  Opening and closing are pressed during the ride
  (the doors of the floor being left shut at the start, the doors of the floor being reached open 2.5 seconds before
  the stop) and reach far, so they move nobody. The settings are sent in that moment after the stop: the doors of the
  floor being reached get theirs switched off (they are open by
  then, and the game would shut them about 10 seconds after they opened). If a car leaves again before that moment
  ends, nothing is sent while it moves: the next stop does what is left. While you drive a vehicle the character is
  never moved, and a door farther than 10 metres then keeps its setting: the game shuts it after about 10 seconds, and
  the log says so once.
- Prudence doors are Pentashield doors, not hinged doors: they have no open or closed state, so the mod leaves them alone.
- It needs WiseCore for its native helper and for the Lua files several of our mods share. The Elevator ships no copies of them: it reads
  `native.lua`, `settings_upgrade.lua`, `mod_settings_link.lua`, `prompt_title.lua`, `building_grid.lua`, `ghost.lua` and `window.lua` from `WiseCore/Scripts/shared/`
  (WiseCore's `NativeSharedFolder()` gives the folder), so WiseCore must be updated, and the game restarted after updating it, to a version that
  carries them (this mod's requirements name it). If WiseCore has no `building_grid.lua`, `ghost.lua` or `window.lua`, or one too old for this version, the Elevator does not
  start and the log says why. With a WiseCore that has those but not the other files, the log names what is missing: the doors stay as the
  game has them, mod.ini is not updated with new settings, the Mod Settings entry is missing, and a changed title on a console shows only after you
  look away and back. The **Open shaft doors** setting turns the feature off, and gives back the setting of every door the mod had switched off.
- The log (`UE4SS.log`) lists each stop's doors, how far each is from the car, and when each one is open or closed. A
  door the mod cannot work (or whose state it cannot read) is skipped with one line saying why.

## Railings

While a car moves, the game's own railings stand round it: they rise out of the floor as the car sets off, and sink back into it in
the last half second before the car stops. A railing stands on every side of
the car's tiles that has no other tile of the car beside it, so a 3x3 car gets 12, a ring or a C also gets railings round its hole
or its gap, and a car of squares and triangles gets one on each outer side of either kind. Each railing's outside face points
away from the car, the way the game's own railings stand along the edge of a floor. A railing stands on its tile, with its outside
face on the tile's edge line, so it is on the car and not half out of it: the walls of a shaft do not hide it.

Every set of tiles has the railing of its own set:

| Tiles | Railing |
|---|---|
| CHOAM Facility (Rooftop, Floor, and their triangles) | CHOAM Facility Railing |
| Observer Floor | CHOAM Facility Observer Railing |
| CHOAM Shelter (Rooftop, Floor, and their triangles) | CHOAM Shelter Railing |
| Harkonnen (Rooftop, Floor, and their triangles) | Harkonnen Railing |
| Atreides (Rooftop, Floor, their triangles, and Caladan Palace Ceiling) | Atreides Railing |
| Duneman (Floor and Triangle Floor) | Duneman Railing |
| Smuggler (Floor, Triangle Floor, Triangle Rooftop) | Smuggler Railing |
| Sardaukar (Rooftop, Floor, Floor 2, and their triangles) | Sardaukar Railing |
| Water Shipper (Floor, Floor 2) | Water Shipper Railing |

Example 1: a 2x2 car with Atreides Floor tiles starts a ride. Eight Atreides Railings rise out of the floor round it, two on each side, ride up
with it, and sink back into the floor before it stops. Example 2: you hold E and change the car's tiles to Smuggler Floor. The next ride shows
Smuggler Railings. A railing is set to be solid only to a player on foot; every other kind of object is set to ignore it, so the build tool
and the console's own look should go through it. Not tried in game: a vehicle whose root counts as a pawn would be stopped by a
railing too. Turn them off with the **Railings** setting and the
car moves bare, as it did before 1.4.0.

## Saves

- A world loaded without this mod or WiseCore still loads: placed pieces come back as Small Storage Containers, their
  base (the game's own recovery), and stay so once saved. Disabling only this mod in the launcher keeps them as
  Elevator pieces: cars and prompts stop.
- The game does not save cars: the mod rebuilds each one every time the world loads, with the tiles chosen for it,
  at the floor where it last stopped. That floor is written to `parked.txt` in the mod's folder whenever a car
  stops (the launcher keeps it when it updates the mod). If that floor's call console is gone, the car starts at its
  platform.
- Tile choices, where the cars stopped and the shape of each variable car are not in the game's save but in the mod's
  `tiles.txt`, `parked.txt` and `shapes.txt`, so a save backup does not include them: after loading an older backup, the
  cars are where they last stopped, and a variable car keeps the shape it had when the mod last saved it.
- The game saves a parked vehicle's place only every 5 minutes (a driven one every 10 s). Quit within a few minutes
  after a ride and a vehicle may come back where it was before the ride while the car comes back where it stopped:
  a vehicle above the car then hangs over the shaft until you get in. Not tested: whether quitting saves vehicles
  at once.
- Pieces of 0.9.x and before were NBS items: they need NBS Core to load. Dismantle them before updating.
- To remove the mod: remove it in the launcher; placed pieces become Small Storage Containers (see above).

## Settings

In the **NBS Settings** menu (F10, with NBS Settings installed), in **Mod Settings** (the game's Settings page, with
NckDotCom's Mod Settings installed; since this version), the launcher's gear, or `mod.ini`. Changes made in either
menu apply at once.

| Setting | Default | Meaning |
|---|---|---|
| Shaft reach | 1 tile | How many floor tiles beside a car's edge a call console, door or hatch may stand and still belong to that car's shaft (measured from the car's real outline, so it is the same for any size or shape). Teleporting consoles (no car) within this many tiles of each other, along the building's rows, form one column. It replaces the old Shaft radius setting in cm: a value you had set is converted to whole tiles the first time this version starts (800 cm gives 1 tile, 1500 cm gives 2). |
| Minimum floor height | 200 cm | Consoles closer than this in height count as the same floor. Keep it under your floor-to-floor height: a wall is 3.84 m, a half wall 1.92 m. |
| Car speed | 250 cm/s | About 1.5 s per wall height (3.84 m), with a smooth start and stop. Every ride takes at least 1 s. |
| Corner spot inset | 110 cm | How far in from both sides of its tile a console snapped to a corner stands. 110 clears the corner columns of most sets (up to 80 cm into the tile); Observer columns reach 112–220 cm and need about 160. On a triangle, a corner spot is as far from its corner as on a square tile (the inset times 1.41), but never nearer the triangle's middle than 74 cm. Live in NBS Settings: consoles move at once. |
| Fade | on | Fades the screen while teleporting. |
| Open shaft doors | on | Opens the doors and hatches of the shaft when a car stops at their floor and closes them when it leaves (see [Shaft doors](#shaft-doors)). |
| Railings | on | Puts the game's railings round a car while it moves, and takes them away when it stops (see [Railings](#railings)). |

If the gear still shows **Up** and **Down** keys, it is showing 0.1's settings: the launcher keeps a `mod.ini` that
was saved from its gear when it updates a mod. Replace that file with this version's `mod.ini`.

## How it works

- **Pieces** (`WiseCore/pieces.lua`; actors of the Small Storage Container's class `BP_SpiceSiloContainer_C`, told
  apart by their building type: `WC_Elevator_CallConsole`, `WC_Elevator_Lift1x1`, `..._Lift2x2`, `..._Lift3x3`,
  `..._Lift3x4`, `..._Lift3x5`, `..._Lift5x9`, for triangles `..._Lift1T`, `..._Lift2T`, `..._Lift4T`, and the variable
  one, `..._LiftVariable`):
  - The call console is the game's **Small Storage Container**, because that kind can be renamed in General
    Settings. Its crate is swapped for the BeneT recruitment console (picked with the Model Viewer), and its
    storage has 0 slots.
  - That console has no collision of its own. The mod adds two parts to every console at runtime, attached to its
    model so they follow it when it snaps or rides: buttons on top (`SM_Env_Prop_Neut_Button_03`: one on a call
    console, two side by side on a car's, for up and down), and a box
    the console's size with the model's own collision profile (`PlaceableStructure`), so the console is solid and
    the construction tool can aim at it. Added parts are not saved; the scan adds them again after every load.
  - The platforms are the same container, since its prompts are proven. The 0.4.0 chair-based platforms are retired.
- **Prompts** (`Scripts/prompts.lua`): each prompt line is an interaction class.
  - The mod borrows four native interactions that nothing in the world uses (Pet Animal, Play Shigawire Reel, the
    native Quick Deposit, and a vehicle's Enter Turret seat for hold E) and gives our pieces' lines our texts. Their
    texts are set on the game's per-look objects, because class defaults never reach them.
  - Its hook on `CanActivateInteraction` answers *true* for those lines on our pieces only, and its hook on
    `OnCompleteInteraction` acts on them.
  - Manage is the game's own line.
  - A prompt line can only show the game's E and F keys (a line given any other input is not drawn), so the floor
    list is in the title box, which takes several lines. The number keys are UE4SS key binds that act only while
    the game is asking for a car console's prompt. While they do, the mod adds the game's own
    `RadialShortcutsBlacklist` input context, which switches off the hotbar's keys, and removes it after. Two things can end the lock while you still look at the console, so both are covered: after the character was moved for a
    door setting the game stops reporting the console (then the crosshair is checked with a line trace from the
    camera, and the lock stays while it is on the console; this is only started within 5 seconds of such a move,
    because the game also stops reporting the console when the inventory or the map opens, and then the hotbar must
    work), and the game drops the input context (it is asked for every tenth of a second and set again; the log says
    so once). The log says "the game had dropped the lock" or "the game stopped polling the console" when that happened.
- **Cars** (`Scripts/main.lua`, `Scripts/game.lua`): once a second, one `FindAllOf` of the pieces' class.
  - Where a car goes (`floors.fit`, `floors.consoleRule`): when a car bigger than 1×1 appears, the mod reads the
    building pieces around its platform once (`game.shaftPieces`, about 19 ms on the user's base). Every building's
    pieces sit on the grid in the middle of a tile (floors, stairs), on a tile's side (walls, railings, windows,
    doors) or on its corner (pillars), so they are told apart by where they stand (measured on the user's 2×2
    shaft, 2026-12-02: pillars, walls and windows around it, floors 766 cm up around it and none over it).
  - The variable car (`planVariable` in `main.lua`, `floors.shaftCells` and `floors.triShaft`, pure Lua): the same readings, but
    the shape is what the shaft is. Squares: from the platform's cell, a flood over the cells with no floor above and 3 of 4 rays
    closed within 60 cells (by a floor above the next cell, a wall on a side, or pillars at both ends of a side), stopped by
    walls on the sides between cells, and refused (one tile) for more than 60 cells, a floor above the platform, or a wall or
    pillar inside the region. Triangles: a flood over `floors.triNeighbour` through the triangles whose middle no floor above
    covers (`floors.coverIndex` makes that lookup cheap for 60 triangles). Squares and triangles together (`floors.mixedShaft`,
    tried first; the other two stay for a shaft of one kind): a flood over the floor pieces at the platform's level, joined side to
    side (a side's middle is 256 cm from a square's pivot and 147.8 from a triangle's, and two touching pieces share it, the
    normals opposite, within 3 cm), through the pieces with no floor above their middle; a side with a wall (within 20 cm of its
    middle) is shut, a side with neither a wall nor a piece across is open (no shaft). The pieces come from one raw read
    (`game.shaftInstances`, now also with the triangles and each piece's own yaw, and reaching 1000 cm below the platform for the
    foundation it stands on), turned into the pieces of a level by `game.levelAround`, and into the floors above by `game.over`. The car's tiles are then `n` spawned tiles taken from
    the hidden ones first, and shrinking hides the spare ones. The shape is saved at once in `shapes.txt` (`Scripts/shapes.lua`,
    one line per platform: `square`, `triangle` or `mixed`, where the platform stands, and each tile's x, y and yaw (and for `mixed`, 1 for a triangle); the by-position lookup
    with a 5 cm tolerance is `Scripts/spots.lua`, which `tiles.txt` and `parked.txt` use too). A saved shape wins over reading the
    shaft: the plan is made from the line, so a world still streaming in, or a shaft taken apart, changes nothing. A platform that
    moves (the scan sees its place change, or a hidden car shown again at another place) forgets the old line and reads the shaft
    where it stands; one that vanishes with the player within 60 m of it (`DEMOLISH_NEAR`) forgets its line too. A rider is on a
    variable car by `floors.cellsDistance`, the distance to the nearest tile, so a notch of a C is not the car; the doors, hatches
    and call consoles of a stop are measured the same way, because they all go through `beside` in `main.lua`. (The pentashields
    a ride lets the vehicles through are looked for around the car's box, so one standing in the notch of a C is let through too:
    harmless.) When the game refuses to make a tile, nothing is kept, and the next scan tries the whole car again. One piece
    vanishing with the player near is a demolish; every piece of the mod vanishing in the same scan is a quit or a trip, and
    the shapes stay.
  - Car tiles are spawned `StaticMeshActor`s (Movable, BlockAll), moved every frame while riding: one moves, the
    others ride on it (45 for a 5×9: 0.08 ms a frame, measured). The engine's based movement carries the player.
  - Vehicles on the car are moved with it every frame by the mod (`Scripts/game.lua`, measured in game 2026-12-02).
    The game's vehicle physics (Funcom's, 20 steps a second, gravity 1500 cm/s²) takes the tiles for still ground,
    and a vehicle goes to sleep 10 s after it stops. A sleeping vehicle stayed in the air when the car left; an awake
    one fell behind a car going down faster than 1.5 g (a short ride at 500 cm/s starts at 2.3 g), then landed and
    bounced. `TeleportTo` moves a vehicle together with its physics; setting its location does not (the physics puts
    it back). With someone seated, `TeleportTo` refuses (the seated character is in the way), so that character's
    collision is off for the call. A vehicle wedged against something for 30 frames is let go (logged). About 1 ms
    per vehicle per frame, only while a car moves.
  - Pentashields (and Prudence doors, the same kind) block vehicles; the game lets those with access through by its
    own means, which `TeleportTo` knows nothing of, so it refused to move a vehicle into a shield across the shaft.
    For a ride, the vehicles' colliding parts (19 to 31 of them; `TeleportTo` tests each) ignore the shields across
    the car's column when moving (`IgnoreActorWhenMoving`), set when the ride starts and cleared when it ends (about
    2 ms each for the transport ornithopter).
  - Getting out of a vehicle on a rising car, the game puts the player where the car was 0.2 s before: 111 to 117 cm
    under its floor at 650 cm/s (measured), and the player fell down the shaft. While a car rises, a player on foot
    inside its square whose feet are more than 30 cm plus two frames of travel under its floor (and at most 4 m) is
    put back on it.
  - Changing tiles swaps their mesh and moves them by the difference in walk-surface height
    (`Scripts/styles.lua`, measured in game), so the walk surface stays put.
  - The platform's console model and its prompt box stay in the platform's own actor. They are placed on the car and
    moved with it every frame while riding. Attached to a tile (another actor), the game no longer offered the
    prompt (0.4.0).
  - The placed pieces themselves never move.
  - Tiles of removed platforms are hidden and reused. A reused tile is detached first, every one of them: a tile left
    attached to another (by an earlier start of the mod in the same world) could otherwise end up attached in a loop.
  - Where a car stops is written to `parked.txt` (`Scripts/parked.lua`: its height, and where its platform stands,
    like `tiles.txt`). When the world loads, the car goes there as soon as a call console at that height is found in
    its shaft (it may stream in after the platform: 10 scans are given); otherwise it stays at its platform.
  - The arrival sound is a game sound event, played at the car through the game's audio system. It starts half
    its length before the car stops (1 s of the 2 s the game reports), whatever the speed.
- **The building grid** (`game.grid`, used by the scan and the preview alike): a line trace down from a piece to the
  building piece under it, through anything that is not a building (a new car's tiles, stacked on its platform, too).
  The grid runs through the middle of a tile-sized piece (a floor, foundation or stairs, 400–700 cm each way, its
  pivot in its middle): the one hit, else one of its building's. Its angle is its building's, unless the piece hit is
  turned off the building's grid (not a multiple of 90° from it): then the piece's own, as in a base of squares and
  triangles, where each square stands at its own angle. A triangle floor under the piece (a mesh 509 × 442 cm, its
  pivot at its middle, its point toward the piece's −Y) is reported too, as the answer's `tri`: its middle and its own
  angle. Not through the building's origin: the game keeps a
  base as building objects anchored on 100 m squares of the map, and while all their pieces share one grid, only the
  anchors in the base's first square are on it. Nor through a bigger piece's pivot: a Carthag floor's is on a tile
  corner (the user's base, 2026-12-02).
- **Building pieces are told apart by their size** (their mesh's bounds) and where their pivot stands: tile-sized in
  a tile's middle (floors), a tile long and thin on a side (walls, windows, doors, railings), thin both ways on a
  corner (pillars). Anything else (bigger floors, half ramps, wide door frames) is left out of the shaft check.
- **Triangles** (`Scripts/floors.lua`, tested offline; `game.floorsAbove`, `meshKind` 'wedge'): a triangle floor is
  equilateral, 512 cm a side, its pivot at its middle (inradius 147.8 cm), its point toward its local −Y. The
  neighbour across an edge is 295.6 cm away along that edge's outward normal, turned half a turn (checked on 128 real
  neighbouring pairs of the user's base, 2026-12-09, to 0.01 cm). Triangles have no grid, so a triangle car is its
  list of triangles, and its riders and shaft consoles are told by their distance to those triangles, not a
  rectangle. The pentashield test uses a circle around the car.
- **Floors** (`Scripts/floors.lua`, pure Lua): building-grid snap (512 cm cells), the 8 console spots, where a car
  goes (its shaft or its console), floor steps by real height, automatic names. `consoleSpot` is where a console stands: the scan places
  built consoles with it, and the preview shows new ones there.
- **Preview** (`Scripts/preview.lua`): steers the game's build preview of call consoles and platforms onto their
  console's spot. It uses the technique measured for Placement Snap (MODDING-NOTES "The build preview"):
  - the build handler's position offset, steered against the preview's glide, and its free rotation;
  - the game's Alt+wheel step, set to 45 while steering (30 on a triangle floor);
  - the crosshair's point on a floor as the player's spot;
  - a line trace down to the building there: its grid is the scan's (see The building grid below), so the preview
    and the built piece always agree.

  An Elevator preview is looked for 4 times a second; while one is out, it is steered every frame. While it
  steers, the shared variable `PreviewSteeredBy` holds the preview's address, and Placement Snap leaves that
  preview alone.

  For a platform the preview also asks `main.lua`'s `car` for the tiles of its car, only when the console's
  spot, angle or height changes or a car is built or goes (not every frame), and hands them to the ghost. `car` runs
  the scan's own planner (`planCar`, which `placeCar` applies as well) with the grid found from the spot the same way,
  so the ghost and the car built there cannot disagree (`main_test.lua` checks every case, triangles and squares, a 2×2 in
  its shaft, a 3×3 in a shaft with walls and pillars, a 3×4 with no shaft, a 3×4 on a square turned 30° off its building:
  tiles, meshes and heights;
  a platform built a few cm off the spot, by a click while the preview still glides, gets the same car and no ghost over it).
  The floors above and the shaft's pieces (`game.shaftInstances`, the raw read; `game.shaftPick`, the pure filter that
  `game.shaftPieces` applies too) are read once for an area 20 m wider than asked and 3 m higher and lower, and kept 4
  seconds, because a read costs 11 to 39 ms (measured on the user's base); each spot's own height and grid then picks from
  that list what a fresh read there would give. Without that, the crosshair crossing a built console (its top and sides: the spot's height
  changes every frame) read the floors again every frame, and the game stuttered for half a second (the user, 2026-12-09).
  A platform standing at the spot already gets no plan at all, and the ghost waits 0.25 s before it hides when the
  crosshair leaves a floor, so it does not blink. An update of the ghost that takes over 8 ms is logged with where the time
  went (`ghost: an update took ...`), at most 5 times.
- **Ghost** (WiseCore's `Scripts/shared/ghost.lua`, which the Storage Sorter's crane preview uses too; `preview.lua` also finds the player's build preview through it): the car's tiles in the game's translucent build material. Spawned StaticMeshActors,
  as the car's own tiles are (Movable, no collision, never saved), reused when hidden. The look is the recipe DragBuild
  uses: a copy of the build handler's material with both colours the game's "can build" green on every slot of the
  mesh, Nanite off before the mesh is set. All 30 tile meshes drew as clean translucent green in game (the user,
  2026-12-09). Hiding only turns the visibility off and keeps the mesh (setting a mesh again is far dearer); when the
  preview is gone the ghost is released, with no mesh left, so the start-up pass that takes back left-over car tiles
  cannot take it.
- **Railings** (`floors.railSpots`, `main.lua` layRails/showRails, `game.spawnRail`, `styles.RAILS`): every side of every tile
  (`sidesOf`, the same sides the mixed shaft joins) that no other tile of the car touches (the middles within 3 cm, the outward
  normals opposed) is a railing's spot: its yaw is the side's outward direction minus 90, so its +Y face is the outside, and its pivot is
  the side's middle moved in against the outward normal by how far its mesh reaches toward +Y (`styles.RAIL_REACH`.y, the mesh bounds read in
  game: 29.3 CHOAM Facility, 29.4 Shelter, 35.8 Harkonnen, 31.3 Atreides, 83.9 Duneman, 60.9 Smuggler, 46.2 Sardaukar, 52.7 Water
  Shipper, 56.6 Observer), so the outer face is on the edge line. (The game's own stand on the edge line, half out of it; the first
  build did the same, and a shaft's walls hid the railings from the car.) That is how the game's railings stand along a floor: of the 488 plain railings read in the game
  (2026-12-21), the ones along a floor edge (Atreides Outpost, Sardaukar, Water Shipper, CHOAM Facility) have +Y away from the
  floor, at the floor tile's pivot height and exactly on its side's middle, scale 1 (only a far-off Atreides rooftop has them
  turned in). The other five (CHOAM Shelter, Harkonnen, Observer, Duneman, Smuggler) had no sample beside a floor to measure; they
  are assumed to stand the same, and the Duneman, Smuggler and Water Shipper meshes extend toward +Y from the pivot, which fits an
  outside face there. Their meshes are the nine plain `..._Railing` pieces (`styles.RAILS`, named by the pattern of the floors' paths
  and all loaded in game), and each tile style names one. They are made when the car is laid (and again when its tiles change),
  hidden, attached to the car's first tile, so a ride only has to raise them; the spare ones of a car that needs fewer, and the ones left
  in a world by an earlier run, wait in a pool (`state.rails`, found by their mesh names like the tiles). A car laid with the
  setting off makes them at its next ride. They come and go by rising and sinking, not by showing and hiding: when a ride starts each
  is put with its top level with the car's floor (the mesh's height above its pivot, `styles.RAIL_REACH`.z, 112 to 134 cm by set, less
  the 1 to 2 cm the pivot stands under the floor surface), so it is out of sight under it, shown, and lifted by the ride's loop every
  frame to the place `layRails` put it, over `RAIL_S` (0.5 s) with the same ease as the car. Over the last `RAIL_S` of the ride
  (`floors.railRise` gives both) the same loop lowers it, so the railings are down when the car stops, and then hides them at their
  resting place. In a ride of the shortest length, 1 s, the rise and the sink meet: fully up for an instant at the middle. The loop works
  on the actors it found when the ride started (a find costs more than a move) and only in those two spans. Collision: every channel ignores a railing but Pawn (2, what the player's capsule is;
  the tiles are BlockAll), so a player on foot meets it. A vehicle's root object type was not read: if it is Pawn, a vehicle hanging over the edge is stopped too.
- **Settings menu**: `Scripts/nbs_settings_client.lua` is NBS Settings' client, shipped unchanged as its header
  allows. The mod calls it once a second from its own loop.
- Tests (`lua5.4`, from the repository root):
  - `lua5.4 -e 'print(dofile("Elevator/tests/floors_test.lua"))'`: the geometry, 331 checks: the user's drawing of the
    console rule (all five squares), long cars, shafts found by floors above, pillars or railings, a wall inside, the
    user's rooftop (one wall beside it: no shaft), and that a piece built at its console spot stays there. Also the variable
    car's shafts: rectangles of 60 tiles (6×10, 4×14) and 61 (refused), a C, an L, a ring, walls and pillars on the outline and
    inside, and for triangles an opening, a ring around a hub, and the open ground. And the shaft of squares and triangles
    together, on the real pieces of the user's Sardaukar shaft (`tests/fixtures/sardaukar_shaft.lua`: 105 pieces read in game):
    13 pieces (5 squares, 8 triangles) from each of them, a wall on any of the 16 sides between two of them, a pillar inside
    and at the edge, the cap, an open side, and the distance and reach of a car of both kinds.
  - `lua5.4 Elevator/tests/shapes_test.lua`: `spots.lua` and `shapes.lua`, 28 checks: the by-position lookup (5 cm), the files
    written and read back (a mixed car's line has a fourth number a tile: 1 for a triangle), 60 tiles at most, lines that do not read left out, forgetting a shape.
  - `lua5.4 Elevator/tests/preview_test.lua`: the build preview against a fake build handler that glides and rounds
    like the game's, 53 checks (with the scan's own grid lookup, game.lua):
    - call consoles and a 2×2 platform, Alt+wheel, a rug, a wall under the crosshair, off the grid, and a triangle floor
      (its triangle reaches the target, the console stands at its spot, one notch is 30°);
    - the Alt step set again if changed, item switches, a chest left alone, Placement Snap told;
    - the car's ghost of a platform: asked for once per spot, angle, height and epoch (not per frame), the
      brush's height unless the brush is still parked, kept for 0.25 s when the crosshair leaves the floor, then hidden,
      released when the preview ends, a big car shown over a few frames, a slow update logged, and a failing plan told once
      without stopping the preview.
  - `lua5.4 tools/ghost_test.lua` (the shared ghost): the ghost against a fake world, 53 checks, among them a tile's scale, the lookup of the build preview, the pieces the build tool carries and the game's placement verdict: one actor per tile, the build
    material on every slot, moved and not spawned again, repainted when the mesh changes, hiding by visibility only
    and a release that takes the meshes off, a world change (new actors, and no lookup of the gone ones: that costs ~34 ms
    each in game), a 30-tile car coming in a dozen actors at a time, and no build material (nothing shown, said once).
  - `lua5.4 Elevator/tests/main_test.lua`: cars, tiles, sounds, prompts, riding vehicles, the player put back on
    the car, a 3×5 car filling its shaft (on a building whose origin is off its grid), a 3×4 placed by its console and the
    settings menu against a fake UE4SS and
    a fake world made from in-game measurements, 345 checks (the triangle cars and the ghosts of every car among them, and the
    variable car: a C-shaped shaft, kept after the shaft is taken apart and after a reload, a Move cancelled and a Move to another
    shaft, demolished near and far, one tile with no shaft and growing to four when moved into one, 61 tiles refused, a triangle
    opening, its ghost equal to the built car, riders and doors on the squares and not in the notch, every piece gone at once with the player beside the platform, and the game
    refusing to make tiles; and the car of squares and triangles on the real Sardaukar shaft: from a square and from a triangle,
    each tile its own mesh and height, hold E through the 14 pairs, built through the build preview on a square and on a triangle (the ghost equal to the built car, the console staying on the previewed spot), a reload, riders, a vehicle
    inside the car's box but off its pieces left alone, call consoles on a triangle and a square beside it, a setting applied,
    and a shaft of squares only left to its lattice):
    also the car coming back where it stopped after a reload
    (its floor's console a scan late, or gone), a 3×5 platform on a big floor (its pivot on a tile corner) with its new
    tiles stacked on it, a vehicle riding through a pentashield across the shaft (only that shield ignored, and
    only for the ride), and that the whole run logs no scan error. It
    includes null objects, which crash the real game if any UE4SS method touches them.

## History

- **0.1**: the teleporter works in game (2026-11-26).
- **0.2**: the moving car works in game.
  - 0.2.0 crashed on load: `GetFName()` on a null mesh.
  - 0.2.1 checks every object first.
- **0.3**: consoles snap to their cell and ride the car.
  - 0.3.1 steps floors by real height and keeps the built angle rounded to 45°.
- **0.4.0**: game prompts, the game's keys, floor names (Manage, or automatic), and the 2×2 car. The prompt mechanics
  were proven in game first, on test chairs (`research/chair_experiment*.lua`).
- **0.4.1**: the 0.4.0 call consoles, names and teleporters worked in game, but the car's console showed no prompt.
  Its model hung off the car tile. The platforms are now chest-based like the call console, and the console moves
  with the car instead of hanging off it. Worked in game (2026-11-27).
  - Open: a one-off crash (2026-11-27 03:23) after dismantling a teleporting call console: `GetFName()` on a null
    object, from some mod's Lua; not reproducible. Our lookups are all checked first. WPS's container service runs
    unchecked lookups on every inventory, and these consoles are containers. The launcher keeps each session's
    UE4SS log in `State/logs`.
- **0.5.0**: 14 tile styles per car (hold E), the CHOAM door sound on arrival, the NBS Settings menu with live
  settings, and no more 0.1 key settings in the launcher.
  - Heights now follow the measured walk surfaces. The car rests 2 cm (was 1) above its home floor, so no piece's
    trims show through it.
  - Worked in game (2026-11-27), hold E included.
- **0.5.1**: the door sound plays as the car comes to a stop and ends as it stops, instead of after.
- **0.5.2**: the door sound is centred on the stop (half before, half after): ending exactly on it felt off. The
  settings' descriptions now give the wall height (3.84 m) instead of the test tower's two-wall floors.
- **0.6.0**: the car console lists its floors in its title, and keys 1–9 pick one, with the hotbar off meanwhile.
  The layout was chosen in game from three tries: the list in the last line (its key icon centres on the whole
  list), a line of its own (not drawn: lines need an E or F input), and the title (chosen).
- **0.6.1**: number keys count from the lowest floor (1), not from the top. The list still shows the top floor
  first. Everything worked in game (2026-11-27): tiles, sound, settings menu, floor list and keys, hotbar off.
- **0.7.0**: the consoles are the BeneT recruitment console with a button on top, as mocked up in game with the
  user (button 113.9 cm up). Pieces already built change at the next start. Offline-tested; adding parts to a piece
  was tried in game on a mock-up.
- **0.7.1**: the car's console has two buttons side by side (up and down), 18 cm apart; a call console keeps one.
  The layout was previewed on the user's own car console in game.
- **0.7.2**: the two buttons run the other way (along the console's X), as the user chose in the preview: the
  console's panel faces its Y axis.
- **0.8.0**: corner spots moved in, from 61 to 110 cm, since consoles clipped into corner columns; the inset is a
  setting (live in NBS Settings). The game's corner columns reach 45 to 220 cm into a tile (measured in game).

- **0.9.0**: the build preview of call consoles and platforms shows the console where it will stand, and the piece
  is built and saved there. It reuses Placement Snap's measurements. Offline-tested.
- **0.10.0**: the pieces are WiseCore pieces (no NBS Core); told apart by their building type.
- **0.10.1**: the preview stays claimed the whole time it is out. 0.10.0 let go of it whenever the crosshair left a
  floor for a frame; Placement Snap then snapped the console beside another at that one's height, and the height
  stayed: after placing a call console, the next preview sank into the floor (the user, 2026-12-02; a frame-by-frame
  probe showed the claim dropping and the height offset changing in that frame). Placement Snap 0.3.4 also takes its
  height back out now.
- **0.11.0**: vehicles ride the car. Reported by the user (2026-12-02): vehicles got stuck in mid-air or, going down
  fast, bounced. The cause was measured live through DevBridge on the user's 2x2 car (`research/vehicle_ride.lua`).
  A sandbike asleep (10 s after its driver got out) stayed at the Rooftop while the car went down. An awake one fell
  up to 38 cm behind a 2.3 g drop and hit the floor hard. Carried by teleport every frame, the full Garage-Rooftop
  rides at 500 cm/s kept it within 0.01 cm of the car: asleep, awake, driven, and with the driver getting out on the
  way. A driven vehicle fed the car's speed as impulses instead lagged up to 1.8 m. Getting out on the way up dropped
  the player through the floor (a stale exit spot), so the player is put back on the car (caught once, at 111 cm).
  These steps ran in game from DevBridge; the mod itself is offline-tested. Worked in game (the user, 2026-12-02: at
  the top speed, with two vehicles on the car).
- **1.5.0**: hold E opens a window with the pictures of the tiles (the user, 2026-12-25), instead of stepping to the next. The window is WiseCore's
  shared `window.lua`; each style in `Scripts/styles.lua` names its picture, the one the game's building tables give the piece (all 30 found and
  looked at in the files of build 27483329). A car of both kinds is shown the square piece of each pair.
- **1.4.0**: a new platform, the **Elevator Platform (variable)**, whose car takes the shape of its shaft (the
  user, 2026-12-21: "using the technique we already have for detecting elevators shafts, add a new variable elevator ... up to 60
  tiles ... a C made of squares, or a ring made of triangles, anything goes ... if the shaft is destroyed or modified after the elevator is
  built, the elevator maintains its shape until demolished or moved"). See [The variable platform](#the-variable-platform). It reads
  shafts of squares, of triangles and of both together (the user's Sardaukar shaft, a ring of 5 squares and 8 triangles: "if there are
  triangles in the mix ... the tiles that are square only need to not show up on the tiles rotation"), so a car of both kinds has a
  square tile on each square and a triangle tile on each triangle and cycles through 14 pairs of tiles (the table under
  [Tiles](#tiles)). Tried in game by the user on 2026-12-21: shafts of squares only and of triangles only, from 3 to 60 tiles, and the
  13-piece shaft of both kinds; the log of that session shows no Elevator error. Also fixed: the console's tile line (hold E) said
  "Observer Floor", the square default, on every car of triangles, whatever triangle tiles it had; it now names the tiles the car
  shows. The pieces list gains a row, so the game must be restarted once after updating. A platform whose shape was saved before
  the shaft was understood keeps that shape: demolish it or move it to read the shaft again. Also in this version (the user,
  2026-12-21: "rails that spawn around the car when moving, and go away when it stops ... behind a on/off setting (default on)"):
  **railings** round a moving car, the game's railing of each tile set (see [Railings](#railings)), with their outside face out,
  on a new **Railings** setting (on by default; the settings file gets the new line by itself). The railings rise out of the floor as the ride
  starts and sink into it half a second before the stop (the user, 2026-12-21: "instead of popping in and out of existence, can we
  animate them? ... they spawn with their top part at ground level and move upwards until their bottom part reaches the position
  they spawn at today, then when the car is stopping, before it fully stops, it does the reverse animation"). They stand on their tile, their
  outside face on the tile's edge (the user, 2026-12-21, after trying the first build, whose railings stood on the edge line: "they
  need to be moved inward, sitting on top of the tile edge, because if a shaft exists you can't even see them"). Tried in game by the
  user on 2026-12-21: the railings of the first build, then moved inward, then rising and sinking ("love it"). The Rails line is added to
  an older `mod.ini` by the settings upgrade, so the setting shows in the menus; nothing needs WiseCore newer than 1.1.3.
- **1.3.3**: the Elevator no longer looks for the game's Manage window class in a map where no platform and no call console stands. That
  class is only loaded in a map with a base, so in a map such as Arrakeen or Smuggler's Run the lookup failed twice every second, about
  28 milliseconds each time, and in the Storage Sorter it showed as a stutter once a second. The Elevator did the same lookup in its
  scan, so it now does it only where one of its pieces stands. Nothing else changed.
- **1.3.2**: moving a platform no longer drags its real car along, and the chest lid is gone from a moved console (the user,
  2026-12-13: "the fixes worked", and the lid "working", in game).
  - **A platform moved with the build tool keeps its car out of the way.** The Move tool makes the placed platform its own preview, so
    the scan took it for a platform just placed and laid the real car under it, with collision. The game's placement check met the car's
    tiles, raised the platform, and the car followed it, every scan: the car showed in place of the preview and kept rising. Now the
    scan leaves a carried platform alone and hides its car (tiles and collision), the preview shows the green ghost of the car at the
    new spot, and the car is laid out again where the platform is put down, or where it was if the move is cancelled. The scan knows
    a platform is carried from the build tool (the preview's piece, the piece the brush is linked to, the piece the build character is
    moving: `ghost.carried()` in WiseCore's `ghost.lua`) and from the game's own `m_bBeingMoved` flag on the piece.
  - **The chest lid no longer shows on a moved console or platform.** That is WiseCore 1.1.3's change (its `looks.lua` keeps the lid hidden in
    game on every pass).
  - **WiseCore 1.1.3 or newer is needed.** The Elevator finds the player's build preview through WiseCore's `ghost.lua`, which now lives
    in WiseCore (it was the Elevator's own `ghost.lua`; the Storage Sorter's crane preview uses it too). Without it the log says
    "Elevator: WiseCore's shared ghost.lua is not available" and the mod stops before it registers anything.
- **1.3.1**: a changed title shows at once, and the building grid is WiseCore's (the user, 2026-12-13: "everything seems to
  be working" in game).
  - **The title of a console redraws at once.** A floor name or a car's text that changed while you were looking at the console
    showed only after you looked away and back. WiseCore's `prompt_title.lua` now writes the new text on the prompt that is on
    screen.
  - **The building grid is WiseCore's.** The Elevator's own copy of the grid code (about 160 lines in `game.lua`, the same code as
    WiseCore's `building_grid.lua`) is gone: `game.lua` reads WiseCore's file, and the helpers the shaft reading uses
    (`STEP`, `meshKind`, `instanceYaw`, `components`) come from it too.
  - **WiseCore 1.1.2 or newer is needed, and without it the Elevator does not start.** The released WiseCore 1.1.1 has no such
    grid exports, and with it (or with a WiseCore that has no `building_grid.lua`) the log says "Elevator: WiseCore's shared
    building_grid.lua is not available" and the mod stops before it registers anything. Before 1.3.1 an older WiseCore left the
    elevator running without doors.
- **1.3.0**: shaft doors and hatches, and the Elevator reads WiseCore's shared files (the user, 2026-12-13: "working great
  now" for the doors, after four test builds).
  - **Doors and hatches in the shaft** open when a car stops at their floor and close when it leaves (see
    [Shaft doors](#shaft-doors)): pressed like a hand does, only while a car moves, the door's own "close automatically"
    setting held off while the car holds it open (a short, rare hop of the character next to a far door for that call),
    and the **Open shaft doors** setting (on by default). Checked on the 32 kinds of door and hatch of the game.
  - **The hotbar stays off while you look at the console** through the moment of such a hop and after it (the number
    keys no longer use a hotbar item).
  - **Shaft radius (cm) became Shaft reach (tiles)**: the distance is counted in floor tiles beside the car's real
    outline, the same for every car shape. Your old value is converted once when the new version starts, and the new
    setting is added to your `mod.ini`.
  - **WiseCore 1.1.1 or newer is needed.** The Elevator no longer ships its own copies of `native.lua`,
    `settings_upgrade.lua` and `mod_settings_link.lua`: it reads them from WiseCore's `Scripts/shared` folder (found with
    WiseCore's `NativeSharedFolder()`), and the native helper it uses is WiseCore's.
  - A decal of the base piece that would not hide (seen once in game: the scan stopped with "bad argument #2 to 'for
    iterator'") no longer stops the scan; it is tried again at the next one.
- **1.2.0**: the build preview of every platform shows its car (the user, 2026-12-09: "the preview showing where the
  car will be, following the same rules that are applied once the console is placed").
  - A green, see-through ghost of the car's tiles, where the car will stand, for all nine platforms. The scan that
    places the car and the preview share one planner (`planCar`), so the ghost and the built car cannot disagree;
    `main_test.lua` checks it case by case. How it is drawn and kept cheap is under Preview and Ghost in How it works.
  - Built in three steps, each tried in game by the user (2026-12-09): the game's build material on all 30 tile
    meshes, then the triangle cars, then the square cars. For the squares the user's checklist was: a 2×2 or 3×3 in a
    cut shaft, a 3×4 with no shaft turning with the console, a 5×9 coming in over a few frames, no ghost over a
    platform already built, and a square turned 30° in the mixed base. The user's answer: "all tests pass".
  - Frame drops while aiming a piece were not the Elevator's. The user turned the Hitch Meter on (2026-12-09: "the
    frame chuggs are getting worse"). The WiseCore 1.0.2 debug build, which was still installed, writes a snapshot each
    time a preview's verdict changes, and every 10 s while a preview is out. Each snapshot held the game thread for a
    median of 110 ms (90% took 120 ms or less). All 303 of its verdict lines had a hitch ending within 20 ms after
    them, and about 84% of the hitches of 100 ms or more were its. Without them the rate was about 5 a minute while
    previewing and 3.4 with no preview. The ghost's own cost is a 22–25 ms refresh of its cache about every 4.5 s.
    After the user went back to the release WiseCore they wrote: "hitches gone now". The half-second drop that had
    been put down to the game's own switching between buildable and not buildable came from the debug build as well.
  - A review found, before release, that a ghost pool kept across a world change would look up every gone ghost (about
    34 ms each, 45 of them for a 5×9). It now forgets them when it sees another world.
- **1.1.0**: triangle platforms and the Sardaukar tiles (the user, 2026-12-09: "can we add triangular elevators?").
  - **1 Triangle**, **2 Triangles** and **4 Triangles** platforms (10, 20 and 40 Stone), for shafts of triangle floors.
    The car is made of triangle tiles: the platform's own triangle, plus one across an edge (2) or three more making a
    bigger triangle (4). It fills the opening the floors above show, else grows away from the console's corner,
    whichever way the console faces (the user, 2026-12-09, after the first in-game try: the side spots and a car that
    followed the console's facing were "not intuitive").
  - Consoles on a triangle floor snap to the triangle's 3 corners, in steps of 30° (the build preview too: Alt+wheel
    turns 30° there). A call console on a triangle floor beside a square car still goes by that car's grid.
  - 13 triangle tile styles (Duneman, Atreides, CHOAM Facility, CHOAM Shelter, Harkonnen, Sardaukar, Smuggler), and the
    Sardaukar Rooftop, Floor and Floor 2 added to the 14 square ones.
  - A triangle floor is found as the trace's hit, with its own angle; the measurements were read off the user's
    base (the Choam foundation wedge, 509 × 442 cm, its pivot 73 cm off its middle: not a tile, so square cars
    never take it for one). Run on the user's base from DevBridge: all 23 platforms and call consoles keep their grid, and
    the 40 triangle foundations tried were found exactly. Offline-tested (triangle cars of 1, 2 and 4 with the
    floors above, a console on a triangle floor, tiles). Not yet tried in game.
- **1.0.1**: a car went to the wrong place in a base of squares and triangles (the user, 2026-12-09: a 1×1 platform on
  the central square of five, with triangular foundations between them, put its car partly over a triangle). The
  square there is the Smuggler foundation, 659 cm across (its sides flare past its 512 cm cell), and a tile-sized
  piece was taken to be 600 cm at most, so the mod ignored the square under the platform and took the grid from
  another tile of the same building. In that base the squares are not on one grid: they stand 30° apart. Now a piece
  up to 700 cm counts as a tile, and a square turned off its building's grid gives the car its own angle. Run on the
  user's base from DevBridge: the platform's car moves to its square (its grid came from a tile 81 m away before); the other
  seven platforms, including the 2×2, 3×4, 3×5 and 5×9 shafts, keep their grids and their shafts. Offline-tested
  (a base with a far-off first tile and a square turned 30°). A platform on a triangle still takes the grid from some
  other tile of its building.
- **0.13.2**: vehicles pass the pentashields across a shaft (the user, 2026-12-03: their ornithopter shafts each have a
  pentashield hatch, and a ride up left the ornithopter under it: "a vehicle on the car is stuck"). Proven with a test
  block of the mod's own (spawned and destroyed in one frame): a teleport into the shield is refused, and accepted
  with the shield on the block's ignore-when-moving list. Run on the user's base: each big shaft finds its hatch, and
  the ignores go on the ornithopter's 31 colliding parts and come off again. Offline-tested.
- **0.13.1**: three fixes from the user's screenshots (2026-12-02).
  - On the user's Carthag floor, the preview put consoles half a tile off, on the tile lines: 0.12.1 took the pivot of
    any piece under the crosshair for a tile's middle, and that floor's pivot is on a tile corner. The grid now comes
    from tile-sized pieces only, the same for the scan and the preview.
  - A 3x3 car went the opposite way of its console's facing: the shaft check took a raised section's walls beside it
    for a shaft. A shaft is now closed on at least 3 sides, and pieces are told apart by their size.
  - The console rule spread the car away from the console's spot; the user's drawing has it spread the way the
    console faces (the 3rd and 5th squares: a console at the far side of its tile, facing in).
  - Also: new car tiles, spawned stacked on their platform, hid the floor from the grid lookup ("no floor found under
    the platform" for the user's 3x3 cars): they are looked through now. Offline-tested; run on the user's base from
    DevBridge (every platform on its tiles, the 2x2 still in its shaft).
- **0.13.0**: a car remembers where it stopped (the user: "I almost fell down the shaft many times after a reload").
  Its height is written to `parked.txt` at every stop and restored at load once that floor is found in its shaft.
  Also: a reused tile is detached even when it is a car's first tile (the offline test of a reload found tiles
  attached in a loop). Offline-tested.
- **0.12.1**: the grid comes from the floor tile under a piece. On the user's rooftop (2026-12-02), the preview
  showed a platform's console between its tile's spots and the car stood off the tiles. The game keeps a base as
  building objects anchored on 100 m squares of the map; all their pieces share one grid, but the anchors of every
  square but the first are off it (0.23 × 0.39 tiles in the user's next square), and the mod took an anchor for the
  grid (since 0.3). The east end of the rooftop is in the next square, and these were the first pieces built there.
  The user's second base (2.6 km away) was not involved. Run on the user's base from DevBridge: every piece finds its tile, the old
  ones keep their spots, and two rooftop platforms built off the grid get their console moved about 1 m to the
  nearest spot. Offline-tested (a building with an origin off its grid, in both tests).
- **0.12.0**: 3×3, 3×4, 3×5 and 5×9 platforms (the user, for vehicles). The car fills the shaft the building shows
  around the platform, else goes by its console; both rules are the user's (2026-12-02, with a drawing of the console
  spots). The platform's console now snaps to its own tile's spots, like a call console (a 2×2's could stand between
  two tiles before). Call consoles belong to a car by their distance from its sides (they went by its middle). Run
  against the user's base from DevBridge: both rules put the 2×2 and 1×1 cars exactly where they stood. Offline-tested.

Next: a shaft obstacle check and the teleporter tweaks. Getting into a vehicle while the car moves (refused by the
game since 0.11.0; not needed, said the user).

Development note: never call UE4SS `RestartMod` while playing. Restarting DevBridge from inside itself froze the game
(2026-11-27).
