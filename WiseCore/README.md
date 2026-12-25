# WiseCore (1.1.9)

**New in 1.1.9:**

1. One new shared Lua file, `window.lua`. It shows a window of a mod's own, with the game's look, and lets you pick something in it with the
   mouse or read a list. It can also show a mod's own pictures, from PNG files in the mod's folder. For example, Portals 1.1.0 shows your portals
   in it as a list of buttons, Elevator 1.5.0 shows the pictures of the floor tiles, Storage Sorter 1.10.0 shows its storage report and a picture
   of each of its 130 looks, and the ATM 1.1.0 shows a picture of each of its nine models. Those four versions need WiseCore 1.1.9 or newer.
   Pieces, and the mods that add them, work as before.
2. One fix. The Storage Sorter is built on one of the game's storage containers, and the black stripes painted on that container could show
   around the sorter as thin lines. It happened when you gave the sorter a character and then chose the container again. The stripes now stay
   hidden.

**New in 1.1.8:**

1. Models that a mod draws beside its piece no longer hum. The game plays a humming sound beside some of its models, and it kept playing
   for as long as the world was loaded, even when the model was only in a build preview. My mods draw such models with a kind of part that
   the game does not use for them, and WiseCore now adds that kind of part to the list of parts the game's ambient sound leaves alone.
2. Four new shared Lua files for mods with a station: `station.lua`, `silent_view.lua`, `piece_preview.lua` and `talk.lua` ("How it
   works" below says what each one does). The ghosts of `ghost.lua` can now lean and be silent. The Landsraad Hotline uses all of them, and
   the ATM uses `talk.lua` since 1.0.3, so both need WiseCore 1.1.8 or newer.

Pieces, and the mods that add them, work as before.

**New in 1.1.7:** row files. A mod can now change the game's own data, not only add pieces: it ships `WiseCore/rows.lua`, a list of changes to
rows of the game's data tables, to the default values of its classes and to its data assets, and WiseCore makes them at game start and
puts them back if the game rebuilds a table (see "Row files" below). The Regis Tank is the first mod to use it, so it needs WiseCore 1.1.7
or newer. Pieces, and the mods that add them, work as before.

**New in 1.1.6:**

1. A piece is now added whole or not at all. WiseCore used to put a piece's row, build group, build-menu entry and unlock into the
   game's tables first, and look up the last row the piece is copied from at the very end. When that last row was missing, the piece was
   left in the build menu half made, with the model of the game piece it is based on and without the rest of its own setup. This
   happened on an older game build that has no Sand Silo row in its container table, which Portals copies for the Portal Console: the
   menu offered a Spice Silo named "Portal Console". WiseCore now looks up every row, section, unlock set and icon a piece needs before
   it writes anything. A piece that cannot be completed is left out, and the log says which table and which row are missing, for
   example `Portals piece WC_PortalConsole NOT added: DT_ItemTableContainerItems: no row SandContainer_Placeable to copy`. A piece
   whose rows are all there is added as before.

**New in 1.1.5:** a fix in the shared building grid file that Portals (and the Elevator) read from WiseCore. When you aimed at a piece of
your base that is not the size of a floor tile, such as the observer foundation (541 by 737 cm), the file answered with the first floor
tile it knew of that base, which can be many metres away from where you aim. Portals then snapped its pillar to a corner of that far tile,
and built it there when you placed it. The file now counts whole tiles from that known tile to the tile you are aiming at, so the answer is
always the tile under your crosshair. Aiming at a piece that is the size of a tile works as before. Portals needs WiseCore 1.1.5 or newer for
this. Nothing else changed.

**New in 1.1.4:** a short hitch every five seconds is gone. Every five seconds WiseCore checks that the rows of its pieces are still
in the game's tables (a world load can rebuild a table and lose them), and it did the whole check at once, which took about 60
milliseconds with 21 pieces. It now looks at a few rows each time it dresses the pieces, so no single moment holds the game up and
one pass still takes five seconds at most, and it asks the game for the number of each row's name only once. What the check finds,
and what WiseCore does when a row is missing, did not change. Nothing else changed.

**New in 1.1.3:** two changes. First, a piece file can list `previewMeshes`, extra meshes that WiseCore loads at the main menu so a mod can
draw them as ghosts beside the build preview, and the shared folder gets a `ghost.lua` for that (the Storage Sorter's crane preview and
the Elevator's car preview use it). Second, the chest's lid no longer shows on a piece you are moving with the build tool: the lid
of the Elevator's call consoles and platforms, the ATM and the other pieces is hidden in the game's own way, which the game leaves alone while it
turns a placed piece into its own preview. The Elevator and the Storage Sorter now need WiseCore 1.1.3 or newer. Nothing else changed.

An open-source core for new buildable pieces in Dune: Awakening, written to replace NBS Core for our mods. Clean
room: built from the game's reflection, its exe and Unreal Engine's public source, with no NBS code. The plan and the
research behind it are in `../CORE-PLAN.md`.

## For players

Install it like any mod and restart the game: at game start it adds the pieces of every enabled mod that has a
`WiseCore/pieces.lua` to the build menu, in a **WiseCore** tab. Each piece has its own name, cost, section, unlock and
icon there.

**Your world is safe without it.** A placed WiseCore piece is saved as the game piece it is built on (its *base*, for
example a Small Storage Container) plus its WiseCore name. Loaded without WiseCore, or without the mod that defines
it, it comes back as that game piece (the game's own recovery: it logs "Loaded a placeable whose BuildingType has no
Placeables DataTable row, recovered it from its class"), and stays one once the world is saved. Nothing crashes.

The exception is the Regis Tank, which is a game vehicle and not a piece: without WiseCore or the Regis Tank mod the game deletes the tank
when the world loads.

## For mod authors

Ship `<YourMod>/WiseCore/pieces.lua`, a file that returns a list of pieces (plain data: it runs with no globals). The
format is documented at the top of `Scripts/pieces.lua`; `../ATM/WiseCore/pieces.lua` is a complete example:

```lua
return {
    {
        row = 'WC_ATM',                     -- written into saves: never change it once pieces are placed
        base = 'SpiceSilo_Placeable',       -- the game piece copied (here the Small Storage Container)
        name = 'ATM',
        section = 'Storage',                -- the build-menu section in the WiseCore tab
        unlock = 'BasicContainer_Patent',   -- learned with the basic storage container
        cost = { AluminiumBar = 20, IronBar = 10 },
        icon = 'Icons/ATM.png',             -- in your mod folder; plain sRGB (tools/srgb_png.py)
        model = { part = 'SM_Base', mesh = '/Game/.../SM_Thing.SM_Thing' },
        hide = { 'SkeletalMeshComponent' }, -- parts of the base hidden on every piece
        values = { m_InventoryMaxItemCount = 0 },
        placement = { box = { offset = { 0, 7, 105 }, extent = { 65, 39, 95 } }, corners = { { -65, -32 }, ... } },
        placementGate = true, -- optional: its mod can open the placement gate (see below)
    },
}
```

`previewMeshes = { '/Game/.../SM_Arm.SM_Arm', ... }` (since 1.1.3; up to 16): meshes your mod draws itself beside the build preview, as translucent
ghosts (the Storage Sorter's crane shows its arm, claws and props that way, with `Scripts/shared/ghost.lua`). Like `model`, they
are loaded at the main menu with the engine keeping their non-Nanite geometry, which a preview needs: a prop mesh loaded the normal
way draws nothing there. The log says how many were ready (`WC_...: 5 of 5 preview mesh(es) ready for ghosts`) and names any that
something else had loaded first.

`placementGate = true` (since 1.1.0): the piece's row keeps the game's strict placement check. While the piece's own mod holds the gate
open, that check is swapped for "inside your base" only, so the piece can go on top of other pieces, through walls and in
mid-air (the technique of the No Placement Block mod, applied to this piece only). The mod opens and closes the gate with a UE4SS
shared variable, `ModRef:SetSharedVariable('WiseCore.PlacementGate.<row>', 1)` to open and `0` to close (nothing set means closed);
WiseCore applies it within a frame, and runs nothing at all when no piece has a gate. With the gate open the game says yes to
anything, so the mod must close it whenever its preview is not on a spot it accepts: the game's own refusal ("not enough support")
then does the rest.

`setting('Name', default, min, max)` (since 1.1.0): the one function a piece file may call. It is the whole number under that name in the
`[<mod id>]` section of the mod's own `mod.ini` (the file the launcher's gear and the mod's settings menus edit), kept between min
and max, and the default when the file, the section or the key is missing or is not a number. So a number in a piece can be a
setting of its mod: `values = { m_PowerConsumption = setting('ConsolePower', 500, 0, 1000) }`. Piece files are read once, when the
game starts, so a changed setting applies at the next start. A WiseCore older than this one has no `setting`, and skips a piece file
that calls it.

Since 0.2.0: `iconFrom = 'GameRow'` uses a game piece's icon instead of a PNG (the Training Dummy), and `tables = { {
path = '/Game/...DT.DT', from = 'GameRow', values = { ... } } }` adds the piece's row to other tables the game reads by
row name (the Blood Tank's blood settings). Since 0.2.3 such a table is kept loaded: before, every world load dropped
the row (the game loaded the table again without it), so the Blood Tank ran without its blood settings. Since 1.0.2 the
five build tables WiseCore adds rows to (placeables, build groups, tabs, sections, unlocks) are kept loaded the same way,
and every few seconds WiseCore checks that the game still reads them with our rows in. Before, on one computer the game's
build groups table lost WiseCore's groups between the main menu and the world, so the game could not read any piece's
group and refused every WiseCore piece with "Place a Sub-fief Console first", even inside the player's own base. How the
groups were lost is not known: the table may have been freed and loaded again, or rebuilt in place. If a table is ever
replaced or loses our rows, WiseCore finds the table the game reads now and adds the pieces again, so such a refusal
lasts a few seconds at most.

**Row files** (since 1.1.7): a mod that changes rows of the game's own data tables, with no piece to hang them on, ships
`<YourMod>/WiseCore/rows.lua`, a list of edits. WiseCore applies them at game start with the pieces, keeps the tables alive, and puts
the rows back if the game rebuilds a table. `../RegisTank/WiseCore/rows.lua` is a complete example:

```lua
local CATEGORIES = '/Game/Dune/GUI/Data/ItemCategories/'
return {
    -- a new item: a copy of another row, with its own name, flag and tag (a row name may end in _<digits>)
    { tables = { '/Game/Dune/Systems/Items/CDT_BaseItems.CDT_BaseItems' }, row = 'TankGenerator_6', from = 'D_TankGenerator_6',
      values = { bIsDeprecated = false }, text = { ['StaticData.Name'] = 'Regis Tank Power Supply Unit' },
      tags = { ['StaticData.ItemTags'] = { 'Items.Holsters.Deployables.VehicleBase.TankChoam' } },
      -- a plain object reference: the stats card
      objects = { ['StaticData.InfoCard'] = '/Game/Dune/GUI/Data/InfoCardData/Items/DA_Vehicle_Module_Hull.DA_Vehicle_Module_Hull' } },
    -- a number in one of the row's structs
    { tables = { '/Game/Dune/Weapons/CDT_WeaponsAndMods.CDT_WeaponsAndMods' }, row = 'TankChoam_Flamethrower_Frame',
      values = { ['StaticWeaponData.m_MaximumRange'] = 5000 } },
    -- an id in a list: the tank's slot that takes the boost takes the shield too
    { tables = { '/Game/Dune/Systems/Vehicles/DT_VehicleSchematics.DT_VehicleSchematics' }, row = 'Tank',
      ids = { ['m_CraftingSchematic.m_VehicleSlots'] = { list = 'm_ModuleList', add = 'TankChoamShield', with = 'TankBoost_6' } } },
    -- a default value of a game class, for what is made from it later. A plain value the blueprint had in common with its native class may not
    -- reach new objects (seen with an animation class, 2026-12-23): then set it on each object as it is made
    { class = '/Game/Dune/Systems/Vehicles/Blueprints/GroundVehicles/BP_Tank_CHOAM.BP_Tank_CHOAM_C', values = { m_bIsDeprecated = false } },
    -- a data asset: an entry put in one of its lists, after another entry
    { asset = CATEGORIES .. 'DA_AdvVehiclesCategoryTree.DA_AdvVehiclesCategoryTree',
      lists = { SubCategories = { add = CATEGORIES .. 'Categories/DA_Category_Tank.DA_Category_Tank',
                                  after = CATEGORIES .. 'Categories/DA_Category_Sandcrawler.DA_Category_Sandcrawler' } } },
}
```

The format is documented at the top of `Scripts/pieces.lua`. The log says once what happened to each edit, and an edit that could not be
done yet (a table or row that isn't there, a class that is still loading) is tried again every few seconds at most.

Your mod's own Lua finds its pieces as actors of the base's class whose building type is your row:
`FindAllOf('BP_SpiceSiloContainer_C')`, then `actor.m_BuildingType.Name:ToString() == 'WC_ATM'` (skip
`m_bIsHologram`, the build preview). WiseCore dresses each placed piece (model, hidden parts) once, when it appears;
after that the piece is yours to change. **Build previews show the model too** (0.1.2): WiseCore loads each piece's
model at the main menu with the engine keeping its non-Nanite geometry, which previews need (a model loaded the
normal way shows only its decals and lights there). This only works if nothing loaded that model earlier in the
session; WiseCore logs it when that happens, and that piece's preview shows its base piece.

The tab icon (`Icons/WiseCore.png`) is a white glyph: the menu tints tab icons gold.

## How it works

- `dlls/main.dll` (`native/core.cpp`), the native core: copies a game row under a new name with the engine's own
  `UDataTable::AddRow` (existing rows are never moved), keeps run-time textures alive, and writes icon fields. Its
  functions, for WiseCore's Lua (and DevBridge's): `WC_Version`, `WC_FindRow`, `WC_RowCount`, `WC_AddRow`,
  `WC_ImportJSON`, `WC_Root`, `WC_SetSoftObject`. The engine functions it relies on are in
  `research/exe-functions.md` (re-check them after a game patch: `python3 research/re/anchors.py`). Every read is
  guarded, every call runs under SEH, and after a fault no further call is made until the game restarts. Log:
  `dlls/core.log`.
- `native/bridge.hpp` (since 1.1.0), the same DLL's **native helper for Lua mods**: `NativeBridgeVersion` (4), `NativeRead`, `NativeWrite`,
  `NativeCall`, `NativeName`, `NativeSize`, `NativeRealloc`. Lua cannot read an inventory's items (the game keeps them in native
  data) or call a function with a raw parameter block; these can, with the same guards (a bad address or a failing call answers
  nil, and after a fault no call is made until the game restarts). Since 1.1.1 they are registered into the Lua state
  of every mod except DragBuild (`bridge::Allowed` in `native/bridge.hpp`; DragBuild carries its own copy and does not require
  WiseCore), so a mod that needs them is not added to any list. One DLL serves any number of mods. Their Lua side is
  `Scripts/shared/native.lua` (below). Log: `dlls/bridge.log`.
- `Scripts/shared/` (since 1.1.1; the repository's `shared/`, copied in by `build.sh`): the Lua files several of our mods use, so
  a mod can read them from here instead of shipping its own copy: `native.lua` (the Lua side of the native helper),
  `settings_upgrade.lua` (a new version's settings merged into the user's mod.ini), `mod_settings_link.lua` (lists the mod in
  Mod Settings), `building_grid.lua` and `prompt_title.lua` (sets a piece's prompt title and redraws it at once when the player is
  looking at it, instead of after a look away and back), and `ghost.lua` (since 1.1.3: translucent ghost meshes beside the build preview, in the game's
  own build material, the lookup of the player's build preview, the pieces the build tool is carrying and the game's placement verdict: the Elevator's car and the Storage Sorter's crane).
  Since 1.1.8, for the Landsraad Hotline: `station.lua` (what every station does: its placed pieces, whether its base gives it power, its own
  lines on the prompt, a message on screen), `silent_view.lua` (models drawn beside a piece without the hum the game plays for some),
  `piece_preview.lua` (the whole of a piece in its build preview, with `ghost.lua`, whose ghosts can now lean and be silent) and `talk.lua` (one of
  the game's conversations with a character of ours). Since 1.1.9: `window.lua` (a window of our own to pick from or to read: a grid of icons, a list of
  wide buttons, or rows of text, in the game's own dialog; Portals, the Elevator, the Storage Sorter and the Landsraad Hotline use it). Since 1.1.2 the folder holds `prompt_title.lua`, and `building_grid.lua`
  also gives the Elevator what it reads from the grid (`STEP`, `meshKind`, `instanceYaw`, `components`). The helper's `NativeSharedFolder()` answers the path of that folder (forward slashes,
  no trailing slash), so a mod loads one with `dofile(NativeSharedFolder() .. '/native.lua')`. It is in every Lua state that
  gets the helper, and it is not a bridge change: `NativeBridgeVersion` stays 4, so the copies of `native.lua` that other mods
  ship keep working. The Elevator, Model Viewer, Storage Sorter and Portals read the files they use from here and ship no copy (ATM uses only
  `prompt_title.lua`); a mod that does not keeps shipping its own.
- `Scripts/pieces.lua`: finds and checks the piece files of the enabled mods (`State/active-mods.txt`).
- `Scripts/tables.lua`: the rows (placeable, build group with its cost, the section, the unlock set, the tab, rows in
  other tables, whose tables it keeps loaded).
- `Scripts/looks.lua`: models and hidden parts, on placed pieces and the build preview; a piece with a colour swatch keeps
  its model's own materials (the swatch would put the base piece's on it: magenta).
- `Scripts/main.lua`: waits for the build tables at game start (before any world loads), applies everything, then
  dresses pieces every 250 ms and checks every 5 s that its rows are still there (in every table they went in), a few rows at a time.
- Tests: `lua5.4 WiseCore/tests/pieces_test.lua`, `lua5.4 WiseCore/tests/main_test.lua` (a fake game).
- Build: `./build.sh` (the core and its guard test under Proton Wine), `./build.sh package` (tests, then the zip).
