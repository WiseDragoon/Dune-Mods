# Better Building (1.1.0)

Its mod id and folder are `DragBuild`.

Single-player building help for Dune: Awakening, Windrose style.

Install: import `BetterBuilding-1.1.0.zip` in the launcher, enable it and launch the game. It has a small native part
(`dlls/main.dll`, sources in `native/`) for one game function its Lua can't call. Needs nothing else.

- **One click builds.** A click builds the piece at once, with no more holding the button for a second. Pieces that
  already place on a click (the sub-fief console...) behave as before.
- **Drag areas.** Hold the click on a piece (a quarter of a second makes it a drag; a quicker click builds just that
  piece) and move your aim: the click builds the first one, and the area between it and where you look is shown as
  solid previews in the build colour. Let go and the whole area is built, on the first piece's grid. No size limit
  of its own: your land claim and your materials are the limits (a very big area appears over a few frames).
  - **Foundations, floors and rooftops** fill the level of the first one. **Foundations stack**, as in Windrose: aim at
    ground on their level and the drag is horizontal; aim at the air and it turns vertical, in a wall facing you: the
    air above them builds up, the air under them builds down (from beside or below them, or looking down over the
    edge of a drop past the clicked one).
  - **Triangle foundations, floors and rooftops** fill an area the same way, in straight rows along your building.
    The mod turns each triangle so that every six make a hexagon with their tips in its middle, and the hexagons lie
    side by side without a gap. The first triangle decides where they are: its tip is the middle of the first
    hexagon. So to carry on a pattern that already stands, turn the first triangle as that pattern has it. An area
    straight across the rows is at least two triangles wide, since a single column would only touch at the tips.
    Triangle foundations stack too, in a wall facing you.
  - **Walls, windows, doors, passages and gates** fill their wall's own plane, in steps of their own size (half walls
    are half as tall, wide doors two tiles wide): along it and up, and down too (built top-down) unless the first one
    stands on a floor or foundation: then never below it. **Railings** and **angled roofs** make a line,
    sideways only.
  - **Stairs and ramps** (half and wide ones too) fill an area on their own slope: sideways on one level, and forward
    and back along the slope. Aim forward and each row is one piece lower than the one before it; aim back and each
    row is one piece higher. For example, drag a ramp three rows forward and you get
    three more ramps, each a storey lower than the one before it (half ramps: half a storey). They can stand on
    floors that are already built.
  - **Pillars, columns and rounded walls** (center and corner columns, pillar bottoms, middles and tops, rounded
    walls and windows, half rounded walls) stack straight up, or down from a raised one, one storey each (half a
    storey for the half rounded wall): aim at the height you want, from any side.
  - Built bottom-up, each piece next to one built before it.
  - You can walk out on the previews while dragging (they are solid to you only), to reach further.
  - Left out, and said so at the end: cells already built, cells not fully inside your land claim, and whatever your
    materials can't pay for (the preview already stops there; at your world's building cost multiplier, as the game
    charges: 0.3.4 and earlier counted the full table cost, so in a world at 0.2 an area stopped at a fifth of what
    your materials paid for; where building is free, a multiplier of 0, materials never limit an area). The game's 20 m build reach doesn't cut an area (it can be 51 m across); your claim is
    the limit.
  - The game checks and charges every piece itself, exactly as for a click, at your world's building cost, and anything it refuses
    is reported with its reason ("not enough materials", "outside your claim"...).
  - Letting go anywhere works: the game only takes a piece while its own preview is snapped to a building, so the
    mod snaps it for each batch with the game's own ghost functions. If that ever fails, it says so and finishes as
    soon as you aim at your building. The game's own preview is hidden while you drag.
- **Fly with F7**, inside your own land claims only (so it can't be used to cheat). Rise and sink with your flying
  vehicles' **Ascend** and **Descend** keys from the game's Controls (Space and Left Ctrl unless you changed them;
  a change applies within a second, even mid-flight); your movement keys move you as usual, at 15 m/s, or 30 m/s
  with **Left Shift** held. You can't take off outside your claim, and flying to its edge stops you there. **F7**
  again brings you down gently and lands you, with the game's speeds back. Moving plays the walking animation.

## Settings

In the launcher's gear, in the game's own Settings menu (Mod Settings) or in the NBS Settings menu (F10); every one
applies at once (the mod also re-reads `mod.ini` within 2 s of any change to it).

| Setting | Default | |
|---|---|---|
| One-click building | on | off: the game's own hold to build (dragging works either way) |
| Drag areas | on | off: every click builds one piece |
| Drag hold time | 250 ms | 100 to 1000 ms: how long a click must be held to become a drag |
| Vertical foundation drags | on | off: foundation drags stay on their level |
| Fly key | F7 | |
| Fly faster key | Left Shift | |
| Flying speed | 15 m/s | 5 to 60 (the game's own flying is 6 m/s) |
| Fast flying speed | 30 m/s | 5 to 100 |

Not settings, on purpose: flying only inside your own claims, and the pace of building (4 pieces a frame: the game
disconnects a player sending more than 10 actions in one frame).

Not dragged (one click each): angled triangle roofs, wedge ramps, the corners of roofs, stairs and ramps, roof
covers, rounded floors.

## How it works

Every piece is built by the game's own build action, the one a click sends, with the cell's position: the game
validates it at that cell (claim, overlaps, permissions, materials), charges it and adds it, all in the same frame.
At most 4 pieces are sent per frame, since the game kicks a player who sends more than 10 actions in a frame. How each
part was found and proven in game: `research/feasibility.md`.

One click uses FastBuild's approach (NckDotCom, public domain): the game's build timers are set near zero while the
mod runs and put back when it stops. Don't run FastBuild alongside.

The previews are the mod's own objects: never saved, gone when you leave the world. Nothing is written to the save
except the pieces the game builds.

The native part is DragBuild's own bridge (`native/bridge.cpp`, from the Storage Sorter's, whose copy is now in WiseCore), built for DragBuild alone: it calls
the game's `SnapToGhost`, which UE4SS 3.0.1's Lua can't call (a by-reference int before another parameter). Without
it, an area waits for you to aim at your building before it is built, and the log says the bridge is missing.

## Building and development

`DragBuild/build.sh` runs the tests, builds `dlls/main.dll` and checks it; `DragBuild/build.sh package` also writes
`~/Downloads/Mods/Dune/BetterBuilding-<version>.zip`. Same toolchain as WiseCore (its `build.sh`).

For quick changes without restarting the game, the scripts can run through DevBridge instead:
`tools/bridge.sh -e "dofile('Z:/home/wisedragoon/Git/dune-mods/DragBuild/Scripts/main.lua')"` (it stops the copy
it started before; reload only while not flying or dragging: `_G.DragBuildApp.busy()`). **Never while the
installed mod is enabled:** two copies would both build every area. In DevBridge, the native functions come from
WiseCore's helper.

## Tests

`lua5.4 DragBuild/tests/plan_test.lua` (the grids, the area, resources; the triangles against 87 pieces the user built
by hand, `tests/fixtures/triangles.lua`) and `lua5.4 DragBuild/tests/main_test.lua` (a
fake game built from the measurements: drag, preview, refusals, flying, stopping).

## Changes

- **1.1.0** (2026-12-26): triangle foundations, floors and rooftops are dragged like the square ones, turned into hexagons.
  Stairs, half stairs, ramps, half ramps and the wide ones drag sideways, and up and down along their own slope.
- **1.0.1** (2026-12-12): where your world builds for free (the building cost multiplier is 0), materials no longer
  limit an area. Before, a multiplier of 0 was taken for an unreadable one and the table's full cost was counted, so
  a drag stopped with "not enough materials" although the game charges nothing. The drag's line in `UE4SS.log` says
  "cost nothing (free)" there.
- **0.3.5** (2026-12-03): what an area can pay for counts your world's building cost multiplier (the game charges the
  build table's cost times it, rounded up: 4 Plastone a foundation at 0.2, not 18), so areas no longer stop at a fifth
  of what your materials pay for. The multiplier is read from the game itself (the table's cost if it can't be). Needs
  no other mod: an area counts what the game counts in the base you build in, with or without Storage Sorter. With its
  "Build with every base's storage" on, that base is kept stocked for 100 pieces (its "Bring materials for" setting):
  a bigger area stops there ("not enough materials"), and the next drag has the rest.
- **0.3.4** (2026-12-03): walls drag down from a top corner (0.3.3's check found the clicked wall itself under it
  and allowed only up); also down beside a wall that stands on another.
- **0.3.3** (2026-12-03): a wall started hanging in the air (a top corner) drags down too, built top-down.
- **0.3.2** (2026-12-03): angled roofs drag sideways only, in a line along the roof.
- **0.3.1** (2026-12-03): settings saved in the NBS Settings menu (F10) apply, and no longer leave Mod Settings
  refusing every later save ("Previous settings change is still being applied"; the shared Mod Settings link 1.1
  answers them); any change to `mod.ini` applies within 2 s. Rounded walls stack straight up or down (snapping finds
  the game's ghost from its list when a piece's body isn't over its pivot).
- **0.3.0** (2026-12-03): settings (the table above), applied at once from the launcher's gear or Mod Settings.
  Rising and sinking follow the flying vehicles' Ascend and Descend keys from the game's Controls. Pillars and columns
  drag straight up or down.
- **0.2.1** (2026-12-03): dragging foundations down works: aiming at the air under the clicked foundation (0.2.0
  stayed horizontal whenever the aim looked down).
- **0.2.0** (2026-12-03): walls, windows, doors, passages, gates (along and up their wall), railings (a line),
  floors and rooftops; foundations stack when you aim at the air. No size cap (0.1 stopped at 10 a side): the claim
  and materials decide. The game's preview is hidden while dragging; a
  preview never keeps parts of another piece (window glass stood on railings). Walls tried in game (12, 9, 3 and 5 of
  each); stacks offline-tested.
- **0.1.0** (2026-12-02): first version: one click, dragging foundations (a 250 ms hold starts a drag; previews in
  the game's build material, drawn without Nanite; areas built on release wherever you look; your claim, not the
  20 m reach, limits them), flying inside claims (15 m/s, 30 with Left Shift). Tried in game through DevBridge: a
  63-foundation area on one release, while flying.
