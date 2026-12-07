# Placement Snap (1.0.0)

Single-player placement help for Dune: Awakening. Two snaps for placeables (chests, stations, furniture, generators...),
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

Hold **Left Shift** to place freely for the moment (both snaps off). It's the same key as No Placement Block's drop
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
| Place freely key | Left Shift | Hold it to switch both snaps off while placing. |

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
- **Cost.**
  - No preview out: a player lookup 4 times a second.
  - With one: a few field reads and two 0.02 ms line traces per frame, plus a listing of the item's class every 2 s.
- Tests (`lua5.4`, from the repository root):
  - `lua5.4 PlacementSnap/tests/snap_test.lua`: the geometry, the snap distance, steering against the game's glide,
    and the stepping rules, 46 checks.
  - `lua5.4 PlacementSnap/tests/main_test.lua`: the mod against a fake game built from the measurements, 73 checks:
    - angles and Alt+wheel, rugs, off the tiles, the free key;
    - same-kind snapping (the measured chest model, skipping subclasses, dismantled items and the brush's hidden
      copy), the snap distance, moving an item (each of the three ways the game marks it), the player's own height
      offset, item switches;
    - the crosshair on an item, the indicator loading late, a cistern stepping out to the distance the game accepts,
      a refused spot on a known side, a side that is never accepted, a wall in the spot, No Placement Block switched
      on and off, steps interrupted, and a settings change forgetting what was learned;
    - banners, vehicles, the NBS Settings menu.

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
