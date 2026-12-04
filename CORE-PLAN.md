# Our own buildables core: the plan (replacing NBS Core)

Started 2026-12-01 (game build 26983797). Status: **research**. Nothing is built yet.

## Why

NBS Core is closed. Its author is slow to update and doesn't answer bug reports, and nobody else can pick it up. Six of
our mods (Elevator, Storage Sorter with the Trash Bin, Blood Tanks, ATM, Model Viewer, Damage Numbers' Training Dummy)
need it only to put pieces in the build menu; everything the pieces do is our own Lua. The replacement must be open,
in this repository, so the community can carry it on.

## Rules

- **Clean room.** No NBS code, binaries, caches or internals: not read, decompiled or imitated (see MODDING-NOTES,
  "Licenses"). We work from the game's reflection, the game's exe, the save file and Unreal Engine's public source.
  Our item files get a format of our own, not a copy of NBS's `item.ini`.
- **Open.** C++ and Lua in this repository, built with the toolchain we already have (`StorageSorter/build.sh`,
  clang-cl + xwin).
- **Survives game updates without us.** Engine addresses are found at start-up from things that rarely change
  (strings, reflection), never hard-coded per build, and refused cleanly when not found: our pieces then stay
  hidden from the build menu, and the game still loads.

## What the mods use today, and how we'd do it

| Need | Today (NBS) | Ours |
|---|---|---|
| A placeable row (`CDT_PlaceableData`): class, placement box, health... | `[base]`, `[placement]`, `[rows]` | A copy of a game row with our changes, built by the engine's own JSON importer (found in the exe: MODDING-NOTES "Building data tables from JSON") |
| Its own build group, cost, section and tab | `[clone]`, `[cost]`, `[item] category/faction` | The same importer, on `CDT_BuildableGroupData`, `DT_DuneBuildableUiSubcategory`, `DT_BuildableUiCategory` |
| A class of its own (how our Lua finds pieces; what the save names) | `[class]`, made at run time | **Plan A:** none. The piece uses the game's own class (the Spice Silo container for 7 of the 9 items in use; the other two are the Improved
Blood Purifier and the CHOAM side table) and our row; our Lua tells pieces apart by `m_BuildingType.Name`. **Plan B** (only if A fails): a class made at run time |
| Models and parts | `[part.X]` on the class | Per piece at run time, placed pieces and the build preview (we already do this for most items) |
| Icon | `icon_file` | `ImportFileAsTexture2D` (reflected, in the exe) |
| Settings menu | NBS Settings client | Mod Settings link (done, `shared/mod_settings_link.lua`); NBS Settings stays optional |

**Why plan A is worth trying first:** the save stores each piece's class path *and* its row name (MODDING-NOTES "The
save file"). With a game class, a world whose mod is missing or broken still finds the class; at worst the piece
loads as a plain silo, or the game drops it. No run-time classes means much less native code to break on updates.

## Research results so far (2026-12-01, live through DevBridge; probes in `WiseCore/research/`)

- **Step 1, done:** every build table is a `CompositeDataTable` built from parent `DataTable`s, and Funcom adds a
  parent per patch (`DT_PlaceableData_Functional_1510`, `..._PolarCap`). `ParentTables` is reflected and writable.
  Neither class has a callable function, so filling our table and making the composite rebuild are native work
  (the exe search is in `WiseCore/research/exe-functions.md`).
- **Step 2, done:** `PlaceableDataRowBase.m_Placeable` (a soft class reference) names the piece's class; display
  name, icon (`m_BuildableIcon`), build group, faction (tab), placement boxes and even `m_InventoryMaxItemCount` are
  row fields. Of 1,090 game classes only one is used by two rows (two hidden Treadwheel Engine rows), so two rows per
  class is legal but rare: plan A still needs its live test.
- **Step 5, done:** a piece is unlocked by its row name in an *unlockable set* (`DT_BuildableUnlockableSetsData`,
  `m_Buildables`, a TSet that UE4SS Lua can `Add` to); `BasicContainer_Patent` already lists the modded pieces. A
  build-menu section (`DT_DuneBuildableUiSubcategory`, `m_Buildables`) is an array of build-group names that Lua can
  append to. Both are plain tables: **only `CDT_PlaceableData` and `CDT_BuildableGroupData` need native rows.**
  Placeables need no item-table row.

- **Steps 1 and 4, the native side (exe-functions.md):** the composite's rebuild (`OnParentTablesUpdated`) frees and
  reallocates *every* row, so a pointer the game cached would dangle. WiseCore therefore does not rebuild: it calls
  the plain `UDataTable::AddRow` (slot 106 of a plain table's vtable) on the composite itself, which deep-copies one
  row under a new name and leaves the others where they are. A clone of a game row plus a few field edits from Lua
  replaces NBS's item files; the JSON importer (slot 107) stays for tables of our own. WiseCore 0.0.1 (`WiseCore/`)
  is this core; experiment 1 (`WiseCore/research/exp1_atm_row.lua`) clones the Small Storage Container as `WC_ATM`.

- **Experiment 1, plan A works (2026-12-01, in game):** `WC_ATM`, a clone of `SpiceSilo_Placeable` added by
  WiseCore 0.0.1 at the main menu, showed in the build menu's Storage section as its own entry ("WC ATM (test)", the
  container's icon and cost), was placed and behaved as the container. The save wrote `actors.class` =
  `BP_SpiceSiloContainer_C` (the game's class) and `placeables.building_type` = `WC_ATM`. Reloaded in the same session
  (row present): back as "WC ATM (test)".
- **Experiment 1, WiseCore missing:** after a game restart without the row, the piece loaded as a plain Small Storage
  Container. The game logs `LogPlaceablePersistenceComponent: Warning: Loaded a placeable whose BuildingType has no
  Placeables DataTable row, recovered it from its class.` and sets `m_BuildingType` to the class's own row; the title
  field keeps `##WC_ATM`. **So a world with WiseCore pieces always loads**: without WiseCore they become their base
  game piece, and stay so once saved. Consequences for WiseCore: its rows must be in place before any world loads
  (from its start-up, not later); and a piece whose title still reads `##WC_<row>` but whose type is the base row
  could be recognised and restored (optional, for a world loaded once without WiseCore).

- **Experiment 2, our own tab:** a "WiseCore" tab (a copy of the Placeables tab row) holds pieces whose
  `m_BuildableFaction` is `WiseCore`; it appears after the next world load. Tabs are memory only: no save risk.
- **Experiment 3, icons:** a PNG imported at run time, rooted (`WC_Root`) and written into the tab's and the
  piece's icon fields (`WC_SetSoftObject`) shows in game (WiseCore 0.0.2). The first try, assigning the texture from
  Lua, crashed the game inside UE4SS: never do that.

**Research is complete for WiseCore 0.1** (rows, tab, sections, unlocks, costs via map edits, icons).

- **Experiments 4 and 5:** the row's `m_StaticMesh` does not make the piece's model (it only picks the decal overlay,
  `SM_Base_MeshDecals`); a per-piece `SM_Base:SetStaticMesh` works (Movable), and the base's animated crate
  (`SkeletalMeshComponent`) must be hidden too. A build group of our own (copy + Tier0 cost map edited from Lua)
  gives the piece its own cost (20 Aluminum + 10 Iron showed as 4 + 2 under the user's 1/5 cost setting).
- **WiseCore 0.1.0 and ATM 0.4.0 built (2026-12-01, offline-tested, packaged):** WiseCore reads each enabled mod's
  `WiseCore/pieces.lua` at game start and adds the pieces (row, own group and cost, section, WiseCore tab, unlock,
  icon), then dresses every piece once when it appears (model, hidden parts). The ATM is the first converted mod:
  `ATM/WiseCore/pieces.lua` replaces `NBS/item.ini`, and its Lua finds ATMs as `BP_SpiceSiloContainer_C` actors whose
  building type is `WC_ATM`. Next: the in-game test, then the other mods one at a time.
- **In game (2026-12-02):** WiseCore 0.1.0 found and added the ATM at start (about 8 s after launch; that start was
  slow because Funcom's PlayFab login timed out for 30 s, not WiseCore). The tab, the ATM's entry, its icon and cost
  (4 + 2 under the 1/5 setting) were right; placed ATMs showed the terminal, E opened the bank, model swapping worked,
  and the earlier test pieces became working ATMs. Two problems:
  - The tab icon showed darker and orange: **the menu tints tab icons gold**, so the glyph must be white (fixed in
    0.1.1: `Icons/WiseCore.png` is the user's dragon in white).
  - **The build preview was broken** (a flat plate and floating bits). Measured with screenshots (the user allowed
    captures of the game monitor): the game's hologram material (`M_Building_Materialization`) draws its own
    placeable models (the crate, the medium storage container) but **not the bodies of decorative props** (the
    Harkonnen terminal, the Faction Console): only their decal layer and light/screen slots show, plus the crate's
    animated body as a plate. Not fixed by: the swap's timing, a fresh preview built from the class template with the
    terminal, the parent material, the mesh's own materials (the game re-applies preview materials and visibility
    every frame), `SetForceDisableNanite`, or the row's model field. Suspected: the material needs mesh data that
    placeable models have and props lack (vertex colours or a UV set). **0.1.1 leaves previews as their base piece**
    (the ATM's preview is a Small Storage Container).
  - **Solved the same night (0.1.2):** the user's hunch ("registered at startup") was right. The game throws away
    a Nanite mesh's non-Nanite geometry when it loads it, unless the asset was cooked with Funcom's
    `bLoadNaniteFallbackMeshGeometry` or `r.Nanite.LoadFallbackMeshGeometryInCookedBuilds` is 1 during the load
    (found in the exe). Previews draw from that geometry. WiseCore 0.1.2 loads each piece's model at the main menu
    with the variable on for that one load, and shows it on previews again: a proper green terminal (live, with the
    CHOAM terminal). MODDING-NOTES "Build previews" has the details and the dead ends.
  - **Confirmed in game (WiseCore 0.1.2, 2026-12-02 01:12):** rows at +9 s, models at the main menu 3.6 s later
    ("models loaded: 1 piece(s) show their model on build previews"); the ATM preview is the green Harkonnen terminal
    (the user: "perfect!"). **The ATM is fully off NBS Core.**

## Status (2026-12-02, 02:30): every mod converted

All six mods are WiseCore pieces now, packaged, and none needs NBS Core (each `mod.json` requires WiseCore;
`WiseCore/tests/pieces_test.lua` checks it): ATM 0.4.0, Damage Numbers 0.3.0 (Training Dummy), Storage Sorter 0.6.1
(sorter, Trash Bin), Model Viewer 0.4.4, Elevator 0.10.0 (call console, 1x1 and 2x2 platforms), Blood Tanks 0.3.0,
on WiseCore 0.2.2. Confirmed in game: everything ("all systems nominal", 02:55), after Elevator 0.10.1 and
Placement Snap 0.3.4 (kind = class + row; per-axis release of its offset).
**Blood restored (02:56):** 543,133 ml deposited into one of the base's 10 Blood Tanks (backup first:
save-backups/20261202-025651-before-blood-restore); the mod spread it: 541,887 ml pool, 1,246 ml topped up the 11
Improved Blood Purifiers (now 24,000 each).

Things learned on the way (MODDING-NOTES "Build previews"): a prop model needs its non-Nanite geometry kept at load
for previews; the base's decal layer and other material slots must be dealt with after a model swap; preview
visibility is reset by the game, `SetHiddenInGame` is not.

## Backlog (the user's notes, 2026-12-02)

- **Storage Sorter: unload vehicles** (built 2026-12-02; the user chose "once after each trip"). **Confirmed in game
  with 0.7.1** (03:34): stones left in the buggy survived the restart and laps around the base; ammo added while
  seated stayed; getting out unloaded both stacks ("Buggy unloaded (2 stacks)"). 0.7.0 had unloaded the parked buggy
  at load (vehicles appear seconds after the world); nothing lost. Not yet tried in game: a Cargo Container carried
  in by a Carrier Ornithopter (offline-tested only).
  The mod that did it ("bene gasoline") broke with the update. The sorter could
  empty the inventories of vehicles parked inside its base with no player in them, like it empties refineries.
- Repurposed containers have no storage (done 2026-12-02): every piece built on a container but not a storage (ATM,
  Elevator pieces, Model Viewer, Storage Sorter) has 0 slots, 0 volume and stays out of the base's shared storage;
  NBS call consoles had been found with items in them. The Trash Bin keeps its 100 slots, out of the shared storage.
- **WPS_Inventory vs no-storage pieces:** since they have 0 slots (2026-12-02), WPS_Inventory errors on them every
  few seconds ("Invalid capacity or occupied-item bounds": Elevator call console, ATM). Not linked to the stutters
  by timing, but noise and retries. Options: a token capacity (WPS then multiplies it: they'd hold items again), or
  ask WPS's author to skip containers whose row isn't the class's game row (WPS already reads `m_BuildingType`).
- Asked: does a base with several sorters sort more often? No: `StorageSorter/Scripts/main.lua` sorts each base once
  per pass (`seen[sorter.totem]`), and passes come once per `Interval`.

## Next: the other mods, one at a time

Training Dummy (Damage Numbers), Storage Sorter with the Trash Bin, Model Viewer, Elevator, Blood Tanks (then put the
user's 543,133 ml of blood back into the new tanks). Each: a `WiseCore/pieces.lua` replacing `NBS/*.ini`, its Lua
finding pieces by row on the base class, `requires` WiseCore instead of NBSCore, tests, an in-game check. The user
dismantled all old NBS pieces on 2026-12-01, so no save migration is needed.

## Research (in order; each answer decides the next step)

1. **Are the `CDT_*` tables `CompositeDataTable`s?** Live: the class of `CDT_PlaceableData`, its `ParentTables`. If
   yes, our rows may go in a table of our own added as a parent, instead of into the game's table.
2. **The placeable row:** which field names the Blueprint class; do any game rows share a class (proof that two rows
   per class work)? Live dump of `CDT_PlaceableData`.
3. **An unknown row in a save:** on a *copy* of the save (game closed, original backed up), set one vanilla chest's
   `building_type` to a made-up name, load, and see what the game does. This is what happens when our mod is missing.
4. **The JSON importer:** find it from its strings (cross-reference, `.pdata` function start), learn its arguments
   from Unreal's source, call it from our DLL at start-up, *before* the save loads. First target: one row, the ATM.
5. **Build menu and unlocks:** how a piece reaches a tab and section, and how a player learns it
   (`building_progression_*` tables in the save; the game's tech tree data).
6. **Per-piece looks on a shared class:** the build preview and placed pieces, found by row name
   (`NotifyOnNewObject` + `m_BuildingType`).
7. **Icons:** a run-time texture in the row's icon field (a soft reference to an in-memory object).

## Moving our existing pieces

**Done by hand on 2026-12-01:** the user dismantled every one of our placed pieces. **To restore later:** the Blood
Tanks held **543,133 ml** of blood in all; the user wants it put back into the new tanks once they exist. Save backup
from before the WiseCore experiments: `~/Downloads/Mods/Dune/save-backups/20261201-211802-before-WiseCore-exp1/`.

The options considered before that:

NBS Core stays installed until our core works. Two ways to move the 32 placed pieces:
- **Dismantle and rebuild** (simple; elevator floor names and tile styles are keyed by piece and would need carrying
  over).
- **An offline save tool** (Python, game closed, save backed up first): rewrite each piece's `actors.class`,
  `placeables.building_type` and the class name at the start of `actors.properties`, in the decompressed SQLite, then
  re-wrap it. Pieces, their ids and our per-piece data all stay. Needs research step 3 first.

## Milestones

1. Research steps 1 to 4: one ATM row built by our DLL, placeable, saved, reloaded, and loaded again with our mod
   disabled. **Stop and rethink if plan A fails here.**
2. Build menu, cost, unlock and icon for that one item.
3. Convert the mods one at a time (ATM, Training Dummy, Storage Sorter and Trash Bin, Model Viewer, Elevator, Blood
   Tanks), each tested in game, each dropping `NBSCore` from its `requires`.
4. The save tool, or the rebuild, for the user's world.

## Name (decided 2026-12-01)

**WiseCore**, row prefix **`WC_`** (e.g. placeable row `WC_ATM`, build group `WC_ATM_Group`). Row names are written
into saves (`building_type`), so they never change once a piece is placed. The mod's folder and id: `WiseCore`.
