# Placement Snap (1.1.0)

Single-player placement help for Dune: Awakening. Three snaps for placeables (chests, stations, furniture, generators...),
each switched on and off at once from the NBS Settings menu:

- **45° to the tiles**: on building tiles, the preview turns in 45° steps of the tiles' grid, so 0°, 90°, 180° and
  270° line up with the walls. The preview always shows the angle the item will be built at. Each **Alt+wheel** notch
  turns one step. Turning your character still turns the preview, one step at a time.
- **Snap to the same items**: aim at the floor where the next one should go, next to a placed item of the same kind
  (two Medium Storage Containers, two Fuel-Powered Generators...). Within the **snap distance** (75 cm unless
  changed) of a spot beside it (in front, behind or to a side), the preview jumps there at its angle. Farther away,
  you place freely. The first one goes where you put it, the next one snaps to it, and so on.
  - Aim at the **floor**: with the crosshair on the existing item itself (its side or top), the game refuses the spot
    ("Invalid surface orientation"), so the mod leaves the preview to the game.
  - Items sit as close as the game allows. Models touch where the game accepts that (small chests). Where the game
    wants more room (wind turbines, water cisterns, medium chests), the first snap on each side steps out 5 cm at a
    time until the game accepts it, which takes about a second. From then on, that distance is used straight away
    until the game is restarted, or until you change any setting in the menu, which also forgets it.
  - Stepping out happens only when the neighbour is what's in the way. With a wall, another item or you in the
    spot, the mod leaves the preview where you aim (the log names what's in the way).
  - With No Placement Block on, the game doesn't check overlaps, so items snap flush and nothing is stepped or
    remembered. Turning it off brings back the distances learned before.

- **Snap to the building grid**: off until you turn it on with the **grid key** (F6 unless changed), in the game or in
  the settings menu. A message on the screen says whether it is on or off.
  A square building tile has nine points: its four corners, the middles of its four sides, and its middle. Your item has
  the same nine points on the box of its model. The mod puts the item's point on the tile's matching point.
  1. **Aim at the bare floor of one tile.** With the crosshair on something standing on the floor (a rug, a crate), or
     on a triangle tile, the mod does nothing and the game decides.
  2. **Where you aim inside the tile picks the point.** Aim near the middle (within a quarter of the tile's width, 128 cm,
     of its centre, both ways) for the middle. Aim toward an edge for the middle of that side, and toward a corner for
     that corner.
  3. **The item's matching point goes there.** Example: you hold a Medium Storage Container and aim at the top right
     corner of a tile. The container's top right corner goes onto the tile's top right corner, so its top side and its
     right side lie along the tile's. "Top" is the side of the tile furthest from your character and "bottom" the
     nearest. "Left" and "right" are your character's, so turning to look another way changes which side is the top.
  4. **If something is in the way**, the item moves in from the corner or side, 5 cm at a time, until it is free.
     - Corner: it moves toward the opposite corner until it is free, then back toward the top side, and then toward the
       right side, for as long as it stays free. It ends as close to your corner as it can get. The other three corners
       work the same, toward their own sides. Example: a crate 40 cm wide stands in the top right corner. The item moves
       40 cm toward the bottom left, comes back up to the top side, and stops against the crate: its top side is on
       the tile's top side, and its right side is 40 cm in from the tile's right side.
     - Side: it moves straight in from that side.
     - Middle: nothing moves, and the game says why.
     - Only things that would stop the game from placing the item count. Your own character does not: the preview waits
       on the point, and you can step aside.
  5. **If there is no room within half a tile (256 cm)**, the item is placed freely there, at the angle of the tile.
  6. **Turning**: on a corner or a side, each Alt+wheel notch is a quarter turn (90°), so the item always lines up with
     the tile. On the middle it turns in 45° steps, as before.

  While this snap is on, **Snap to the same items** is off. Turning the grid snap off brings it back.

  On some stretches of floor the game refuses a spot with "Invalid Position" although nothing is in it (seen with the
  Advanced Vehicle Fabricator: refused over an area wider than 5 m, accepted a metre or two away, and fine when placed
  by hand). The cause was not found. The mod moves the item up to 30 cm further in, and if the game still refuses it,
  the item is placed freely there. If this keeps blocking you, use
  [No Placement Block](https://www.nexusmods.com/duneawakening/mods/87), which turns the game's overlap check off.
  The item then goes onto the point flush.

Hold **Left Shift** to place freely for the moment (all snaps off). It's the same key as No Placement Block's drop
key, so holding it also drops through furniture there, with no snap fighting it.

The game builds, and saves, what the preview shows. Nothing is re-applied when the world loads, so:
- turning a snap on or off never moves anything already placed;
- to build something crooked, turn the snap off (or hold Left Shift), build it, and turn the snap back on: it stays
  crooked;
- removing the mod changes nothing in your base.

Elevator call consoles and platforms are left to the Elevator mod, which shows them at their console's spot.

Moving an item with the build tool's Move works the same way. The item being moved never snaps to itself, but near
its old place it snaps back into its slot between its neighbours.

Left alone, because the game positions them itself: items you can't rotate (banners, wall lamps), items aligned to the
ground (thumpers, stilltents, probes), items that only attach to sockets (doors), and vehicles. Off the tiles (on sand
or rock), the angle is the game's own; snapping to the same items still works there.

No NBS Core and no new items needed. The mod never writes to the save.

## Settings

In the **NBS Settings** menu (F10, with NBS Settings installed), in **Mod Settings** (the game's Settings page, with
NckDotCom's Mod Settings installed; since this version), the launcher's gear, or `mod.ini`. Changes made in either
menu apply at once.

| Setting | Default | Meaning |
|---|---|---|
| Snap rotation to 45 degrees | on | The 45° steps on building tiles. |
| Snap to the same items | on | Beside a placed item of the same kind. |
| Snap distance (cm) | 75 | How close the crosshair must be to a spot beside an item of the same kind to snap there (10 to 500). |
| Place freely key | Left Shift | Hold it to switch all snaps off while placing. |
| Snap to the building grid | off | A point of the tile under the crosshair, with the item's matching point on it. |
| Grid key | F6 | Turns the grid snap on and off in the game, with a message on the screen. It also changes the setting above. |

## How it works

All of this was measured in game first (2026-11-28, through the DevBridge):

- **The preview.** The game keeps the preview's angle and a position offset on the player's build handler
  (`m_FreeRotation`, `m_FreeTranslate` on `BuildingSystemBrushHandler`).
  - The mod rewrites them every frame. The preview glides there in about 0.2 s, and the item is built at that angle
    and spot: a chest set to 35° was built at 35.000°.
  - The game shows the angle rounded to 5°. Building grids sit on 5° steps, so every 45° step is reachable.
- **The 45° step.** Alt+wheel turns by the game's own `m_FreeRotateSpeed` (5° a notch). While the mod turns the
  preview, it sets that to 45° and puts the game's value back after.
- **The angle you're aiming for** is the game's own value: every change the game makes (you turning, Alt+wheel) is
  added to it, and the preview shows its nearest 45° step.
- **The grid** is the building whose tile is under the preview: a line trace down gives the building, and the
  building's yaw is the grid's angle. Rugs and tables in between are looked through.
- **Same kind** means the exact same class (an Elevator call console is a subclass of the small storage container and
  doesn't count).
  - The spacing starts from the wider of the item's model and the game's placement box (+0.5 cm). Small storage
    containers measure 155 cm, against a 150 cm box, so they sit flush.
  - Where you look (the camera's line of sight) picks the spot, never the gliding preview.
    - The spot nearest to the crosshair is taken if it's within the snap distance. The distance is measured to the
      spot at the plain spacing, so a spot stepping out stays in reach.
    - Spots already taken by an item of the kind are skipped.
    - The crosshair must be on a floor (an upward surface that is not an item of the kind), because the game judges
      the surface under the crosshair.
  - The item being moved is never a neighbour: the game flags it `m_bBeingMoved`. It's also skipped by address as
    the brush's linked item, the build component's moved item, and the preview actor itself.
- **The game's verdict.**
  - The game's placement check (`PlaceableCanBePlaced`, these items' only rule) also uses collision shapes and four
    corner probes, and they differ from item to item:
    - small chests: a hidden box;
    - wind turbines: the animated model;
    - water cisterns: corner probes reaching 10 cm past their placement box.

    0.1.0 snapped those items into spots the game refused.
  - The game sends its verdict every frame to the build indicator (`W_CanBuildIndicator`'s `ShowCanPlaceIndicator`
    and `SetBlockedReason` events), and the mod hooks those. The handler's own `OnUpdateBrushCanBePlaced` never
    reaches Lua.
  - **Stepping out.** When a snapped preview has settled and the game refuses it, the mod first lists what is
    inside the game's placement box there. The engine sweeps that box (length 0, every object type), and only parts
    that block the player count: walls, items' collision boxes and models, the player. Trigger and biome volumes,
    base-claim boxes and interaction areas only overlap.
    - If anything but an item of the kind is in it, the spot is skipped and nothing is learned.
    - Otherwise the spot moves out 5 cm and is tried again.
    - The first distance the game accepts is kept for that item and side until the game restarts.
    - A side the game has accepted once is never stepped again: a later refusal means that spot is bad (a wall, an
      edge), and it's skipped until you aim elsewhere.
    - A side never accepted gives up after stepping a quarter of its spacing (at least 30 cm), and forgets those
      steps.
    - Steps interrupted before the game answers (you aim elsewhere, switch item, hold the free key, the rules
      change) are undone.
  - **No Placement Block** takes the game's overlap check (`PlaceableCanBePlaced`) out of the placeable rows while
    it's on. The mod reads the item's rules once a second; without that check, it snaps at the plain spacing and
    neither steps nor learns.
  - Every step and verdict is logged in `UE4SS.log`, for example `the game refuses it 200 cm beside (Invalid
    position): trying 5 cm out on its left`.
- **Clean-up.** After a placement, the game keeps the preview and its offset, so the mod takes its own share of the
  offset back out when it stops snapping. Taking out another item gives a new preview whose offset the game has
  already reset, so then the mod leaves it alone.
- **The grid snap.** It works on the same preview, with three differences.
  - **The tile.** The shared `building_grid.lua` (a copy of the repository's `shared/building_grid.lua`; this mod
    does not need WiseCore for it) gives the middle of the tile under the crosshair and the building's angle.
    Triangle floors are skipped.
  - **The item's box.** It is the model's visible meshes, static and skeletal, measured on the preview once per kind
    (the placement box stands in until a model shows). The item's point goes on the tile's point from that box, and
    the item's angle is the tile's own angle turned by quarter turns (or 45° steps in the middle).
    - The animated models (the wind turbines, the spice refinery) are skeletal, and the only static mesh their preview
      shows is the orange direction arrow, 24 x 24 cm. Measured alone it put the arrow on the tile's point and the
      turbine into the next tile (reported 2026-12-21, found in the log). Now the skeletal model is measured by its
      imported bounds (the other bounds can carry padding), and a mesh under 5% of the placement box's area is left
      out, which is the arrow.
    - A measured box is believed only if its area is between a quarter and four times the placement box's. Otherwise
      the preview is measured again every second, and after five tries the placement box is kept for that kind.
    - The log gives every mesh seen on the preview once (component, mesh, size, and whether it was left out).
  - **The search.** Every position of the search is judged at once by sweeping the game's placement box there (the
    same sweep the stepping out uses), 25 positions a frame, with the preview held on the point meanwhile.
    - When the search has found a spot, the preview goes there and the game's verdict confirms it.
    - If the game still refuses a spot the sweep found free and nothing else is in it, the item goes 5 cm further in,
      up to 30 cm, because corner probes reach a little past the box. Then it gives up and places freely. The log
      then names what each of the item's four corner probes touches, to tell a corner with no floor under it from a
      probe in a wall, how far the item's pivot is from the crosshair and from the player, for each probe the height of the
      floor under it, what the placement box touches, and the same at the spot the game would have chosen without this
      mod's offset (it judges the surface under the crosshair, not under the offset preview). The same line is written
      for the first ten spots per kind that the game accepts, to set against the refused ones. That line starts with
      where the spot is and which way it faces, the tile and the part of it, how far the brush stands from the spot and
      which angle it, the preview and the free rotation have, and how old the game's verdict is. Objects in it are named
      by their own names (the second floor of a class is told from the first), ten at most per list. The Advanced Vehicle
      Fabricator is refused at some corners and sides with nothing in its box, fine at others, and fine placed by hand
      (2026-12-21). Measured so far: it is not the floor height under the probes (+5 cm everywhere), the pivot's distance
      from the crosshair (refused at 532 cm, accepted at 602 cm) or the player's distance (refused at 952 cm, accepted at
      1137 cm); cause not yet known.
    - If something else is in the spot now, the search starts again, up to three times.
  - **The key.** The grid key is read every frame, with or without a preview. The message is the same Communinet
    notification that Better Building's flight message uses.
- **Cost.**
  - No preview out: a player lookup 4 times a second.
  - With one: a few field reads and two 0.02 ms line traces per frame, plus a listing of the item's class every 2 s.
- Tests (`lua5.4`, from the repository root):
  - `lua5.4 PlacementSnap/tests/snap_test.lua`: the geometry, the snap distance, steering against the game's glide,
    the stepping rules, the nine points of a tile, the search order and which measured models are believed, 166 checks.
  - `lua5.4 PlacementSnap/tests/main_test.lua`: the mod against a fake game built from the measurements, 177 checks:
    - angles and Alt+wheel, rugs, off the tiles, the free key;
    - same-kind snapping (the measured chest model, skipping subclasses, dismantled items and the brush's hidden
      copy), the snap distance, moving an item (each of the three ways the game marks it), the player's own height
      offset, item switches;
    - the crosshair on an item, the indicator loading late, a cistern stepping out to the distance the game accepts,
      a refused spot on a known side, a side that is never accepted, a wall in the spot, No Placement Block switched
      on and off, steps interrupted, and a settings change forgetting what was learned;
    - banners, vehicles, the NBS Settings menu;
    - the grid snap: the key, all nine points with a chest and a cistern, the angles, a wall in the way (checked
      against the rule written out in the test), a wall the sweep does not see, no room, the character in the spot,
      a blocked middle, the crosshair off a floor, the same-item snap waiting, an animated model (skeletal, with its
      arrow), a model that is only its arrow, and one far smaller than its placement box.

    It fails on any use of a null object (that crashes the real game) and on any object lookup that misses (tens
    of ms each in the game).

## History

- **0.1.0**: first version (2026-11-28). Written from live measurements of the build handler.
  - In game: the angle snap, the free key, the settings, moving items and same-kind snapping worked.
  - The game refused some snapped spots:
    - "Placement blocked by another object": Medium Storage Container, both wind turbines;
    - "Invalid position": Water Cistern, Medium Water Cistern;
    - "Invalid surface orientation": with the crosshair on the existing item.
- **0.2.0**: snaps only with the crosshair on a floor, and steps a refused spot out until the game accepts it, using
  the game's own verdict. Offline-tested; the verdict hooks were tried in game first (a preview lifted 3 m reported
  "Placement blocked by another object").
- **0.3.0**: the user found the snap "too aggressive": a second Medium Storage Container snapped from more than a
  tile away. The reach was one item width around each spot. It's now the **Snap distance** setting (75 cm by
  default, live).
  - Moving an item could snap it to itself. The moved item is now also recognised by the game's `m_bBeingMoved`
    flag and as the preview actor itself.
  - Offline-tested.
- **0.3.1**: a wall blocked the spot beside a Medium Storage Container, so the mod stepped out sideways. The user
  switched No Placement Block on mid-way, the game accepted the far-out spot, and the mod kept that distance.
  - Now it steps only when nothing but items of the kind stands in the spot.
  - It neither steps nor learns while No Placement Block is on, and snaps flush then.
  - It undoes unfinished steps.
  - A settings change forgets what was learned.
  - Offline-tested. The rules check and the box query ran in the user's game: 7 of their 31 medium containers
    report a wall in their box, and no floor reaches into any.
- **0.3.2**: leaves a preview alone while another mod claims it in the shared variable `PreviewSteeredBy` (the
  Elevator 0.9.0, for its consoles).
  - The game's Alt+wheel step is read once at start and put back from that. Two mods each putting back whatever
    they found could have left 45 behind.
  - 45 is set again if something else changed it.
  - Offline-tested.
- **0.3.4**: the same kind is the item's class *and* its building type (placeable row). WiseCore pieces share a game
  class with their base: Blood Tanks (Improved Blood Purifiers with their own row) were measured by a real purifier
  (514 cm with its power panel) and snapped 514.9 x 306.5 cm apart instead of 252 x 306 (the user, 2026-12-02).
  - Offline-tested: a WiseCore piece on the chest's class beside a chest is not snapped to.
  - Its share of the position offset is taken out axis by axis when it stands down. 0.3.3 took it out only if the
    whole offset was still as written; the Elevator, taking its console's preview back, had already rewritten X and Y,
    so this mod's height stayed in and the console sank (the user, 2026-12-02). Offline-tested.
- **1.0.0**: first release on Nexus: the mod as of 0.3.4.
- **1.1.0**: snap to the building grid, off until you turn it on, with its own setting and key (F6), and a message on
  the screen that says whether it is on or off.
  - The item's own corner, side or middle goes onto the tile's matching point, with the search around a blocked spot.
  - An item is measured by its model, skeletal models included. The direction arrow on a preview is left out: the wind
    turbines and the Spice Refinery, whose model is skeletal, had been measured by their 24 x 24 cm arrow and went on to
    the next tile (the user's first test, 2026-12-21; fixed, and confirmed by the user).
  - If the game refuses a spot nothing is in, the item goes up to 30 cm further in, then is placed freely there. In the
    user's base, the Advanced Vehicle Fabricator was refused ("Invalid Position") over an area wider than 5 m: the cause
    was not found (not an object, not the floors under the corners, not the base's claim areas). No Placement Block is
    the recommended way around it.
  - The log writes down the first ten spots of each kind that the game accepts, and every spot it refuses with nothing
    in it, with where the spot is, what its box and corner probes touch, and how old the game's verdict was.
  - Settings from an older `mod.ini` are kept, and the two new ones are added (`settings_upgrade.lua`).
  - Offline-tested (the grid snap, its search and its logging).
