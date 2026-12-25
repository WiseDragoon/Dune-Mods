# Dune: Awakening modding notes (Linux / Proton)

Everything learned while porting the WPS launcher to Linux, fixing a start-up crash under Proton, building our own mods
and hunting the WPS stutter. Written 2026-11-25 for game build **26592269** (2026-11-12, game 1.5.20) and UE4SS
**3.0.1-1140-gf58e8f84**. Offsets, RVAs and class layouts are build-specific: re-check them after a game patch.

Each mod folder in this repository has its own README with the full story. This file is the overview and the
cheat sheet.

---

## 1. Where things are

| What | Path |
|---|---|
| Game | `~/Games/Steam/steamapps/common/DuneAwakening`; exe `DuneSandbox/Binaries/Win64/DuneSandbox-Win64-Shipping.exe` (212 MB) |
| Proton prefix | `~/Games/Steam/steamapps/compatdata/1172710/pfx` (Steam app id **1172710**) |
| Game log | `<pfx>/drive_c/users/steamuser/AppData/Local/DuneSandbox/Saved/Logs/DuneSandbox.log` |
| Launcher the user runs | `~/Downloads/Mods/Dune/Dune Launcher` (our Linux port, `dune-launcher` binary) |
| UE4SS log | `~/Downloads/Mods/Dune/Dune Launcher/UE4SS.log` (UE4SS runs from the launcher folder, not the game folder) |
| Installed mods | `~/Downloads/Mods/Dune/Dune Launcher/Mods/<id>/` |
| Enabled mods | `Dune Launcher/State/active-mods.txt` (`<id> : 1/0`, load order = file order) |
| UE4SS settings | `Dune Launcher/UE4SS-settings.ini` (identical to WPS 2.1.3's) |
| Original WPS download | `~/Downloads/Mods/Dune/WPS Dune Launcher` (`Runtime/`, original `Mods/`) |
| Launcher source | `~/Git/Dune-Launcher` (.NET 10 / Avalonia 12) |
| Our mods | `~/Git/dune-mods` (this folder) |
| UE4SS source clone | `~/Git/ue4ss-probe` (public part only; the `UEPseudo` submodule is private) |
| Windows SDK/CRT for cross builds | `~/Git/dune-mods/.xwin` (xwin splat) |

**Timestamps:** `UE4SS.log` and `DuneSandbox.log` are in **UTC**. The user is UTC-3, so a chug the user reports at
16:32 is at 19:32 in the logs.

---

## 2. The game

- Unreal Engine **5.2** (UE4SS: `Found EngineVersion: 5.2`). Game module `/Script/DuneSandbox`, assets under
  `/Game/Dune/...`.
- **Single-player is an in-process listen server** (`Survival_1?listen`). The local game has authority:
  `owner.Role == 3` (ROLE_Authority) on world actors. Multiplayer check: exactly one entry in
  `GameState.PlayerArray`.
- **Funcom FastGameLogic (FGL)** (`Engine/Plugins/Funcom/FastGameLogic`): an ECS-style system that runs world game
  logic every tick on worker threads (`FProcessorGraphTask::DoTask` → `TryDispatchProcessors`, RVAs 0x1b92520 /
  0x1bacc80 in this build). The game thread waits for it in `UFGLWorldSubsystem_OnTickgroupEnd` / `WaitForTick`.
- **Time dilation does nothing.** `SetGlobalTimeDilation` reads back 1.0. Writing `WorldSettings.TimeDilation`
  sticks, but game time still runs 1:1.
- **A plain `SetGamePaused` freezes the game on resume.** FGL builds up a backlog while paused, and the stall grows
  faster than the pause: 13.6 s paused gave a 15.7 s freeze, 43 s paused gave about 5 min. The fix is to let one tick
  through every 500 ms (see `SinglePlayerPause`). "Very long time between ticks" and "Exceeded MaxNumSteps" in the
  game log are symptoms of a long frame, not causes.
- `UObject::ProcessConsoleExec` is at RVA `0xDE48D0` (VTableLayout slot 88, offset `0x2C0`).

### Launching (Linux)

- Launch with `steam://launch/1172710/Option2` ("Dune without BattlEye", which adds `-nobattleye`).
  - **Never use `steam -applaunch`.** It always runs option 0 and adds `-battleye`. WPS Framework refuses any command
    line that contains `-battleye`, even next to `-nobattleye`.
  - The game must always run without BattlEye. UE4SS mods require it.
- Option2 ignores extra arguments. Skip-intro arguments must go in the user's Steam launch options.
- `winetricks dotnet40/dotnet48` in the prefix leaves HKLM reporting Windows 7, and UE then says "DirectX 12 is not
  supported". The launcher forces AppDefaults `Version=win10` for the Dune exes.
- "Failed to find console variable 'BattlEye.Enabled'" lines are **not** a BattlEye signal. They come from the
  startup screen and from WPS_Framework's `App:session()` (`api.lua`), which calls
  `GetConsoleVariableIntValue('BattlEye.Enabled')` on every gate check. Bursts of these lines mark WPS activity.
- Proton: GE-Proton-latest (Wine 11) and GE-Proton10-34 behave the same. The prefix uses Microsoft's
  msvcp140/vcruntime140 14.51 with Wine's builtin ucrtbase.

### Useful classes and properties (DuneSandbox)

These were seen in WPS's code and our own mods. Offsets are this build's, as asserted by WPS.

| Class / object | Members |
|---|---|
| `/Script/DuneSandbox.ItemInventory` | `m_OwningComponent`; `m_bIsSubInventory` (Bool @707); `m_InitialMaxItemCount` (Int @652); `m_MaxItemVolume` (Float @660); `m_InitialInventoryType` (Enum @648); `m_VolumeTracker`; `IsInitialContentReceived()` |
| Inventory component (outer of the inventory) | `m_Inventory` (Object @392); `m_InitialMaxItemCount` (@436); `m_MaxItemVolume` (@440); `m_InitialInventoryType` (@434). Inventory type: 3 = base, 4 = chest, 12 = crafting |
| Placeable actors | `m_ContainerInventoryComponent`, `m_ItemCraftingComponent` (has `m_OutcomeInventory` @704), `m_OutcomeInventoryComponent`, `m_BuildingType.Name` (row name), `m_bIsHologram`, `m_TotemOwnerEntityId.m_Id` |
| Vehicles | `m_VehicleInventoryComponent`, `m_InventorySize`, `m_InventoryVolume` (offsets 0xf78/0x14f8/0x14fc or 0xf90/0x1510/0x1514, depending on the vehicle class) |
| `/Script/DuneSandbox.DunePlaceableTotem` | base totem (base ownership) |
| `/Script/DuneSandbox.FuelPoweredPlaceable` | generators and other fuel-powered placeables |
| `/Script/DuneSandbox.InGameMenuWidget` | the Escape menu (Blueprint `W_EscapeMenu_C`). It stays alive and collapsed while closed: use `IsVisible()` |

Storage placeable Blueprints, with their base slots/volume:

| Blueprint | Slots | Volume |
|---|---|---|
| `BP_ItemContainerBase` (GenericContainer) | 20 | 750 |
| `BP_StorageContainer` | 45 | 1750 |
| `BP_MediumStorageContainer` | 100 | 4000 |
| `BP_SpiceSiloContainer` | 10 | 250 |

The full table of base equipment and crafting stations is the `placeables` table at the top of
`WPS_Framework/Scripts/services/container_source.lua`.

A loaded world holds **hundreds to thousands of `ItemInventory` objects**: NPCs, loot, every placeable and vehicle.
Many of them are short-lived, since NPCs and loot stream in and out as you move. WPS saw 3000+ distinct inventory
paths per world in one session.

---

## 3. UE4SS (3.0.1-1140-gf58e8f84, the WPS build)

- Runs from the launcher folder and loads mods straight from its `Mods` folder (`ModsFolderPath` empty). Mods are
  listed in `State/active-mods.txt` (`ControllingModsTxt`). Hot reload is off. A mod's own folder is therefore
  writable and lasts: Elevator keeps its `tiles.txt` there.
- Notable settings: `DefaultExecuteInGameThreadMethod = EngineTick` (works in Dune), `bUseUObjectArrayCache = false`,
  `UseCache = 1`. The console and GUI are disabled, so all output goes to `UE4SS.log`.
- Each Lua mod gets **its own `lua_State`**, so globals are not shared between mods. Lua is 5.4. `print()` goes to
  `UE4SS.log` and needs a trailing `\n`.
- All Lua callbacks run on the **game thread**. Anything slow in Lua shows up directly as a frame hitch.

### Lua API facts that matter

| Call | Notes |
|---|---|
| `LoopInGameThreadWithDelay(1, fn)` | runs once per engine tick; good for frame timing |
| `ExecuteInGameThreadAfterFrames(n, fn)` | exists in this build (needs the EngineTick hook, which works) |
| `ExecuteInGameThreadWithDelay(ms, fn)` | WPS's pump is built on this |
| `NotifyOnNewObject('/Script/Mod.Class', fn)` | fires on construction, **matches subclasses**; return `true` to unregister |
| `FindAllOf('ShortClassName')` | returns a table or **`nil`** when there are none; for `ItemInventory` it costs about 1–5 ms |
| `StaticFindObject(path)` | **a hit costs about 0.005 ms; a miss costs 35–55 ms, rising as the session goes on** (see §5). Never look up paths that may no longer exist in a loop |
| `LoadAsset(path)` | the way to get an asset (mesh, sound event): ~0 ms when it is loaded, ~3 ms when not, and an invalid result (no error, no delay) for a wrong path. Assets nothing references are garbage collected, so a mesh used once is often gone later, and a `StaticFindObject` of it misses (34 ms) |
| `obj:IsValid()`, `obj:GetFullName()` (`"Class /Path.To.Obj"`), `obj:GetAddress()`, `obj:GetClass()`, `obj:GetOuter()`, `obj:IsA(class)` | standard |
| `RegisterKeyBind(Key.PAUSE, fn)` | runs off the game thread: wrap the work in `ExecuteInGameThread` |
| `RegisterLoadMapPreHook(fn)`, `RegisterLoadMapPostHook(fn)` | exist in this build and fire around every world load: going back to the main menu, Continue, travel (DuneUnveiled's TRAVEL_FENCE lines show each one). Mods that remember anything about the world drop it there; StorageSorter and BloodTanks also skip their passes between the two |
| `os.clock()` | wall-clock time since the process started, under the MSVC/Wine CRT, not CPU time |
| `FName(text)`, `fname:ToString()` | FNames compare **case-insensitively**, and `ToString()` gives the casing of the name's **first registration**, which depends on what loaded first: the Healkits read back as `healthpack_channeled` in this game, `HealthPack_Channeled` in SpiceVendor's author's (it stopped the mod, see §4). Match item and row names case-insensitively |

Never keep a `UObject` userdata across frames and dereference it later: the object may have been freed. Keep paths or
addresses instead. Addresses may only be **compared**, never dereferenced.

Console variables: `KismetSystemLibrary:GetConsoleVariableIntValue(name)` (a static function on
`/Script/Engine.Default__KismetSystemLibrary`; **0 for a variable the game does not have**) reads one, and
`ExecuteConsoleCommand(pc, 'name value', pc)` writes it (read it back to know it took).

The `call(f)` helper the mods use (`local ok, v = pcall(f) if ok then return v end`) returns *no values* when `f` fails,
not nil, so `tonumber(call(...))` raises "value expected" exactly when the call failed: assign to a local first.

### C++ mods

- UE4SS's `UEPseudo` (Unreal) submodule is private, so the official headers don't build. `ConsoleHookDeferral`
  carries a hand-written ABI header (`src/ue4ss_abi.hpp`): the `CppUserModBase` layout, `FCallbackOptions` as 72 raw
  bytes, and the `Register*Callback` exports.
- They are built on Linux with clang-cl, `xwin` (MSVC CRT and Windows SDK in `.xwin/`) and rust-lld, linked against
  `UE4SS.dll`'s exports. See `ConsoleHookDeferral/build.sh`.
- Every C++ mod constructor (`start_mod`) runs at process start, before any mod's `on_unreal_init`.
- **Known crash under Proton:** calling `RegisterProcessConsoleExecCallback` during `on_unreal_init` makes UE4SS
  inline-patch `UObject::ProcessConsoleExec` while the game is still starting. About 30 ms later the game dies with
  "Ran out of memory allocating 64/80/128 GB" (a garbage `TArray` count). The same registration at the menu is fine.
  NBS Core did this for its `nbs` command until 1.6.17 (2026-12-02), which no longer registers it during start-up.
  `ConsoleHookDeferral` fixes it by queueing these registrations until 2 s after the first `on_update`. Never register
  console hooks early in your own C++ mods.

---

## 4. Mod ecosystem

### Packaging (WPS launcher format)

- A zip containing a `<Id>/` folder with `mod.json`, plus `Scripts/main.lua` (Lua) or `dlls/main.dll` (native).
- `mod.json` uses schemaVersion 2. Copy one of ours, for example `HitchMeter/mod.json`.
  - Fields: `id`, `name`, `version`, `type: "lua"|"native"`, `description`.
  - `game.editions[].supportedBuilds: ["26592269"]`.
  - `requires`: `wps-launcher` ≥ 2.1.1, and `ue4ss` pinned to `3.0.1-1140-gf58e8f84`.
- Optional `mod.ini` settings use annotated comments that the launcher turns into UI: `; @label`, `; @description`,
  `; @type integer`, `; @min`, `; @max`, `; @step`, `; @apply restart`. See `WPS_Inventory/mod.ini`.
  - The launcher's parser throws on a repeated annotation (several `@description` lines) and wants JSON choices for
    `enum`, so keep one line per annotation and avoid `enum`. It stores `@apply` as text, so `live` is fine.
  - **On an update, the launcher keeps every settings file the user changed** (saving from its gear counts) and every
    data file the mod wrote itself (in neither package). A kept `mod.ini` stays exactly as it was: settings a new
    version drops still show in the gear, and new ones never appear. Elevator 0.1's key settings outlived three
    updates this way; the fix was to replace the installed `mod.ini` by hand (2026-11-27).
- **NBS Settings menu (F10):** copy `NBS_Settings/Template/nbs_settings_client.lua` into `Scripts/` unchanged (its
  header permits shipping it), annotate `mod.ini` (the same `; @` lines), and call `client:step()` from the mod's
  existing loop. `@apply live` makes the menu call `onApply` (in that loop pass) after it rewrites the file.
  Elevator 0.5.0 does this; its offline test plays the menu's side through `ModRef` shared variables.
- **Mod Settings (NckDotCom, public domain, added 2026-12-01):** a settings page inside the game's own Settings menu,
  installed as `Mods/ModSettings`. It reads the same annotated `mod.ini` (types `integer`, `number`, `boolean`,
  `keybind` only; `@menu main|ingame`; it rejects any annotation it doesn't know, and every `mod.ini` of ours parses).
  It writes the file itself (backup `mod.ini.modsettings.bak`), then calls the mod's `onSave`.
  - Its public API is `ModSettings/Scripts/api.lua` `register(app, source, { onSave })`, where `app` is a WPS
    Framework app. Our mods have none, so `shared/mod_settings_link.lua` (ours, shipped unchanged in every mod with a
    `mod.ini`) builds the few calls api.lua 1.0.0 makes (`id`, `log`, `status`, `ready`, `gate('reflected')`,
    `defer`, `retry`, `hook`) on plain UE4SS, loads the API from Mod Settings' own folder (`dofile`, never copied)
    and routes `onSave` to the mod's existing `applySettings`. Without Mod Settings installed it does nothing.
  - Transport: UE4SS shared variables `NckDotCom/ModSettings/v2/<id>/...` (`descriptor`, `request`,
    `request-payload`, `reply`, `ack`), and a native hook on `/Script/DuneSandbox.ButtonWidget:HandleClicked` that
    wakes the mod when one of the menu's Apply buttons is clicked. `changed` lists values changed since the last
    *successful* callback, so a refused save is offered again on the next one.
  - NBS's `nbs_settings_client.lua` 1.1 can also announce a mod to Mod Settings (`modsettings = true`). We keep that
    off: it would route Mod Settings through NBS code, and two registrations of one id are refused ("Settings already
    registered").
  - **NBS Settings (F10) lists Mod Settings' mods too** (`via = 'modsettings'`): after writing their `mod.ini` it sends
    a request through Mod Settings' shared variables with `request-menu = 'nbs'` and no payload. Mod Settings' provider
    answers only after a click on one of its own Apply buttons, then refuses that menu (`api.lua:55` "Invalid settings
    menu"); the request stays open and every later Mod Settings save is refused ("Previous settings change is still
    being applied"; DragBuild 0.3.0, 2026-12-03: request 5, ack 1). Only mods with no NBS registration of their own
    are affected (MorePlots, DragBuild). Link 1.1 answers such requests itself (onApply('nbs'), reply, ack) every
    250 ms; mods ship it at their next release.
  - Test: `lua5.4 tools/mod_settings_link_test.lua` runs the installed Mod Settings' real api/transport/store against
    mocked UE4SS for each of our mods (92 checks; a mutant that ignores a refused apply fails 15).
  - **Works in game** (2026-12-01, Mod Settings 0.4.3; the user: "native settings working"): DamageNumbers 0.2.2,
    Elevator 0.9.2, ModelViewer 0.3.2, PlacementSnap 0.3.3 and StorageSorter 0.5.4 log "Settings registered" about
    2 s after start, next to NBS Settings.
- To package: `tools/package.sh <Id>...` (Lua mods: runs the mod's tests, ships mod.json, mod.ini, README, Scripts,
  NBS, Icons), or the mod's own `package.sh` / `build.sh package` (ATM, BloodTanks, StorageSorter: the latter builds
  its DLL, which the repository doesn't keep). Then import the zip in the launcher.

### Installed mods (2026-11-25)

| Mod | Version | Type | Notes |
|---|---|---|---|
| ConsoleHookDeferral | 1.0.0 | native | ours; required for NBS Core under Proton |
| WPS_Framework | 1.7.6 | native + Lua | WPS services. **Locally patched** (see §5) |
| WPS_Inventory | 2.0.5 | Lua | backpack ×2, base storage ×10, vehicle storage ×10 |
| WPS_Stacks | 1.1.5 | Lua | stack sizes |
| NBSCore | 1.6.15 | native | resolves game addresses itself (cached in `NBS/anchors.cache`) |
| NBS_* (VehiclePad, DeathstillAutoFill, MiningDrill, StashMustFlow, Settings, ImprovedMining, Minimap) | various | Lua | depend on NBSCore |
| DuneUnveiled | 1.0.080 | native | disabled |
| HitchMeter | 1.0.0 | Lua | ours, diagnostics |
| SpiceVendor ("Thirteen Vendor Bundle", by Joseph) | 0.6.32 since 2026-12-04 17:03 (0.6.16 when this table was made) | Lua | thirteen buildable vendors. **Locally patched** (2026-12-04, game build 27097626): 0.6.26 and later only run here with our name-case fix (see "SpiceVendor 0.6.26 to 0.6.32" below); augment schematics, and the Schematic Vendor's 136 graded plastanium and Blood and Ice armor and weapon schematics (85 until 2026-12-07), are sold at grade 5, and 18 schematics the mod never sold, which the game's vendors sell, were added (see "SpiceVendor's augment grades" below) |

### New buildables and custom content (researched 2026-11-26 for `Elevator`)

- **The game's paks are signed.** An unsigned IoStore container fails with `Missing signature` (WPS Modder Kit
  `ue-contract.md`). We can't ship our own assets, Blueprints or UMG widgets. Everything must reuse existing game
  classes, meshes and widgets.
- **New buildables come from NBS Core** (`NBS/item.ini`, documented in `NBSCore/README.txt`). NBS creates the item's
  class at run time under its `[class] name`. `[part.<Component>]` swaps a base part's mesh or transform. A world with
  placed NBS items crashes on load without NBS Core and the item mod installed.
- **How SpiceVendor gets a working console:** its NBS item (`Choam_SideTable_Placeable` base, model swapped for
  `SM_Env_Prop_Choam_Exchange_Console`) is only an anchor. Its Lua spawns the game's real
  `BP_DuneChoamExchangeTerminal_C` there, which brings the "E Shop" interaction. It sets the terminal's persistence
  component to SkipSaving, hides the anchor's duplicate mesh, and writes the hover name into the terminal's reflected
  name fields.
- **SpiceVendor's augment grades (our local edit: 2026-11-29 for 0.6.16, redone 2026-12-04 for 0.6.31):** learning a
  schematic adds a limited-use permit, at the schematic item's grade, to the player's
  `CraftingRecipesLibraryActorComponent.m_KnownItemRecipes` (`BaseRecipeId`, `m_bIsLimitedUseRecipe`,
  `m_QualityLevel` 0–5, `m_NumberOfRecipeUses`, `m_Source` 4 on all; one entry per recipe and grade, kept at 0 uses).
  A schematic's item row (`DT_ItemTableSchematics`, `SchematicItemTableRow.MultiSchematicStat.SchematicRecipes[]`:
  `SchematicRecipeId`, limited, uses) has no grade.
  - Costs per grade: `/Game/Dune/Systems/Crafting/DT_ItemsCraftingRecipes` (`ItemCraftingRecipeRowBase`),
    `Recipe.IngredientsPerQuality`, an array of 6 (grades 0–5; Lua index grade+1) of `Ingredients` (a map item ->
    `CraftingRecipeIngredient.Amount`, plus `m_WaterIngredientAmount`). A grade the recipe doesn't have holds
    `MelangeSpice` and `T6RefinedResourceA` at 9999 (the "9,999 materials" in the crafting window). Read live: grade 5
    is real for all the vendors' augment recipes (104 in 0.6.16, each with `T6SchematicFragmentQL5`; 160 in 0.6.31,
    build 27097626); grade 1 was a placeholder for 91 of the 104.
  - Vendor offers have grades since game 1.6.0 (build 26983797): `VendorIndividualItemData` is `DataPerQualityLevel`
    (a map grade -> price factor, stock, currency) plus `QualityLevelRange` (an array of `{Min, Max}`: none for an
    ungraded offer, else one `q..q` per grade sold). The game's own vendors sell graded schematics this way (Landsraad:
    1..1 to 5..5; the Blood and Ice vendor `B1C4_PolarCap_Ice_Vendor`: thermal stillsuit schematics at 5..5).
    SpiceVendor 0.6.26+ sells augments and augment schematics at their recipe's first valid grade
    (`vendor_item_qualities.lua`, 160 of each), and keeps its 0.6.12 repair, run in its 2 s loop: limited permits below
    the recipe's first valid grade (`augment_permit_qualities.lua`) go up to it.
  - The Schematic Vendor (read live 2026-11-29, again 2026-12-04): 85 of its recipes, the plastanium (T6) armor,
    stillsuits and weapons, have six real grades (0 to 5: no placeholder, no schematic fragments). In the 4 recipes
    compared, grade 5 costs 2 to 3 times grade 0's materials and about 6 times its water, with
    `T6LandsraadCraftedComponent` in place of Silicone. Its other offers (T1 to T5, and T6 vehicle modules, tools,
    belts...) have grade 0 only. Each of the 85 schematics is its recipe id with `_recipe`/`_Recipe` -> `_Schematic`
    (checked against `DT_ItemTableSchematics`).
  - **That count of 85 was incomplete (found 2026-12-07):** it was taken when the vendor sold 355 recipes. The mod's
    0.6.20+ Blood and Ice catalog added more, and 51 of them have six real grades too: Hannivar's Insulated Stillsuit
    (`ExplorationSuit_Choam_06_Unique_*`), Larik's (`InsulatedCryo_Combat_*06_Unique_*`), the Auditor and Liquidator
    sets (`Insulated_Combat_Choam_*06_Unique_*`), the thermal stillsuit (`Stillsuit_Unique_ThermalSuit_06_*`) and 22
    `B1C4_`/`B1C6_Unique_*` weapons. They were sold ungraded, so the user's Hannivar's set came out at rank 0. The
    Schematic Vendor now has 136 graded schematics (545 offers whose id ends in `_Schematic`, 296 graded in all). 37 of
    its older offers have other names (`Schematic_UniqueForge...`, `Flamethrower1Schematic`...); the live check
    (check 5 matches any id containing "schematic") shows none of them has a real grade above 0.
  - **Schematics the mod did not sell at all (found 2026-12-07, the user could not find the "Coldstart Scout Generator
    Mk6" schematic):** the game has 1636 rows in `DT_ItemTableSchematics` or tagged as schematics; the mod sold 582.
    Of the 1054 left, 765 are not items (`CDT_BaseItems` has no row: old recipe rows), 140 are the "D_" legacy item
    rows (not in `DT_ItemTableSchematics`), and 48 of the other 149 are cut or placeholder content (names starting
    `XX_`, `PH_`, `NA_`, `xx_notplayerfacing`, untranslated keys, the `_FastRefinery_` and `T6SchematicFragmentQL`
    rows, `QualityLevelTest`). The other 101 are real, named items, but they include starter and tutorial schematics
    (Healkit, Stilltent, Cutteray, Damaged Stillsuit, the Manual of the Friendly Desert, the Landsraad contract
    schematics...) and unreleased vehicle sets, which the user called trash ("Healkit should not be there"). The
    original catalog is loot-table schematics only, so a schematic is added only if a player can really get it. I
    first added all 101 (minus a tutorial duplicate): wrong. Now only the 18 that the game's own vendors sell
    (`B1C4_PolarCap_Ice_Vendor`, `LandsraadVendor`, `LandsraadVendor_Utilities`, read from `DT_VendorTable`) and the
    mod's catalog lacks: the Coldstart generators (scout, assault, carrier, buggy, sandbike, treadwheel), the Longhaul
    sandcrawler generator, the Deepwell water storages, the Carrier water container, Ironhide Sandcrawler Cabin,
    Dampened Sandcrawler Treads, Upgraded Regis Spice Container, Prospectors Power Pack, The Last Joint, Sentinel
    Belt, Flickering Aegis. Schematic Vendor 440 offers; the Augment Schematic Vendor is as the author made it.
  - **Chest (loot table) schematics: nothing to add (read live 2026-12-07).** The game has 1285 `LootTableRow` /
    `LootWeightedTableRow` data tables (6079 rows). A row's item is `row.ItemTemplateId.Name` (the row names are
    `NewRow_N`; 3585 rows have no item and point to other tables through `row.LootTable`). 581 schematics appear in
    some loot table and the mod already sold every one of them, so the original catalog is complete for chests. The 19
    offers that are in no loot table are the 18 we added (11 of them tagged `Items.ExcludeFromLootSystem`) and 1 of
    the author's (`SandbikeEngine_Unique_Speed_5_Schematic`). None of the 101 other schematics from the first audit
    (the starter, tutorial, contract and unreleased ones, 3 of them `bIsDeprecated`) is in any loot table, and we do
    not add them. Do not walk `RowStruct:GetSuperStruct()` to find fields: it crashed the game
    (2026-12-04 04:51); read by name instead.
  - **New or changed offers show in the vendor window only after the next restock (2026-12-07).** After a restart
    with changed offers, the Schematic Vendor window listed 435 of 521, then 389 of 440 (the Blood and Ice schematics
    that had become graded, Hannivar's among them, were missing from the alphabetical list). Once the vendor
    restocked (the window's "Time Until Restock" timer read 1h 56m 40s at 05:03, so the restock was about 05:00) it
    listed 440 of 440 and the Hannivar's showed. The cause is
    probably the vendor's stock for the running cycle being keyed by offer and grade, so a new or regraded offer waits
    for the next cycle; the evidence is the counts and the timer, not the game's code. After a grade or catalog change,
    restart, then wait for the next restock before concluding an offer is missing. Offline test 1547 checks.
  - Our edit (0.6.31, again for 0.6.32; `quality_items.lua` `M.grade`, in the local diff below): every graded schematic is sold at grade 5,
    the 160 augment schematics and those 136 schematics, appended to `vendor_item_qualities.lua` at 5. Finished augments
    keep the author's grade. Grade 5 is real for all 296 recipes (read live, build 27097626). Not yet confirmed by a
    purchase: buy one (they are free) and check its permit's grade. Permits already learned at grade 0 stay; a new
    purchase adds the grade-5 permit (the file is read at game start, so restart first).
  - After a mod or game update, `tools/spicevendor_live_check.lua` check 5 lists every sold schematic whose recipe has a
    real grade above 0 but is not sold at its highest: the list is by hand and that is how the 51 were missed.
  - Retired: the 0.6.16 edit (`~/Downloads/Mods/Dune/SpiceVendor-augment-grade5.diff`) made the repair send permits at
    grade 1, or below the first valid grade, to grade 5 (`GRADE=5`, `VENDOR_GRADE=1`), because 0.6.16's offers had no
    grade and the game made those schematics at grade 1. Confirmed in game then: Armor17 schematics learned at grade 5
    (the user: "they are good"). On 0.6.31 it still applies, but would only lift grade-1 permits.
- **SpiceVendor 0.6.26 to 0.6.32 never ran here; fixed locally 2026-12-04 (game build 27097626):** every session since
  0.6.26 (2026-12-01) stopped the mod's tick at its catalog set-up (`STOP:` in UE4SS.log and in the mod's own
  `console-test.log`), so no console got its shop: the anchors stand, with no "E Shop". Two causes, found live with
  DevBridge:
  - Builds before 27097626 (0.6.26 from 2026-12-01, 0.6.31 from 2026-12-02):
    `catalog_items.lua:61: Unexpected owned catalog key during initialization`. The Healkits read back as
    `healthpack_channeled*` here (see the FName row in §3), but the Consumables catalog says `HealthPack_Channeled*`,
    and the mod compared exact strings.
  - Build 27097626 (2026-12-03): `quality_items.lua:33: Owned native range template changed`. Lua can't create a
    range element (UE4SS), so the mod copies a native offer that has exactly one (its "typed template") into each
    graded offer and rewrites the bounds. NBS clones that template row, `VendorBundle_QualityTemplate`, from
    `TradingPost_Vendor1`, whose `Schematic_UniqueLiterjon` had the range 1..2; this build sells it ungraded.
  - Our 0.6.31 fix (`tools/patches/SpiceVendor-0.6.31-local.diff`, 0.6.31 only): `NBS/item.ini` cloned
    `B1C4_PolarCap_Ice_Vendor` instead, `quality_items.lua` took any offer with exactly one range from it, and the
    name-case fix below; plus the grade-5 edit. It ran in game (its `console-test.log`, kept in the launcher's backup
    of 0.6.31: `OWNED_CATALOGS_READY: initialized=13`, then all 13 placed consoles connected, on two world loads).
  - **0.6.32 (2026-12-04, the author's "Vendor menu recovery")** fixed the template itself, the same way: it clones
    `B1C4_PolarCap_Ice_Vendor` and takes `Stillsuit_Unique_ThermalSuit_06_Boots_Schematic` (must be 5..5). The name
    casing is still broken there (`STOP` on `Unexpected owned catalog key` again), so the fix left is the name-case one:
    `quality_items.lua` `M.id` resolves a native key to the catalog id case-insensitively, used by `catalog_items.lua`,
    `stock.lua` and `pricing.lua`.
  - **For the author**, the fix alone: `tools/patches/SpiceVendor-0.6.32-name-case-fix.diff` (a copy in
    `~/Downloads/Mods/Dune/`; neutral comments, paths `a/Scripts/...`, apply in the mod folder with `patch -p1`; the
    files keep their CRLF line ends, so does the diff). It has no grade-5 edit.
  - **Ours**, the fix plus the grade-5 edit: `tools/patches/SpiceVendor-0.6.32-local.diff`. A launcher update of the mod
    overwrites it all; re-apply in the mod's folder with
    `patch -b -p0 < ~/Git/dune-mods/tools/patches/SpiceVendor-0.6.32-local.diff` (`-b` keeps the originals as
    `*.orig`, which the test also runs), unless the new version fixes the casing itself. 0.6.32 changed only
    `item.ini`, `quality_items.lua` (now CRLF) and `main.lua`, so a later version may need the diff redone by hand.
  - Offline test: `lua5.4 tools/spicevendor_catalog_test.lua` (1476 checks, on the installed files, with a mocked UE4SS
    and `DT_VendorTable` rows read live): the author's files must stop exactly as they did here and pass with the
    author's casing; the edited files set up all 13 catalogs (1005 offers) with their grades and prices, and keep the
    mod's tripwires (an unknown offer, a wrong stock, a changed template). `... <folder> fix-only` expects the author's
    grades: a fresh 0.6.32 with only the author diff passes it (1391 checks); without the diff it stops on the Healkits.
  - After a game update: `tools/bridge.sh tools/spicevendor_live_check.lua` (read-only; holds the game thread about
    2.5 s): the template row, the owned rows, every offer an item whose name resolves, the recipe grades.
  - Expected at a game start: NBS's `native.log` `VendorBundle_QualityTemplate <- B1C4_PolarCap_Ice_Vendor: created`,
    then in `console-test.log` `OWNED_CATALOGS_READY: initialized=13` and one `PLACED MACHINE SHOP INITIALIZED` per
    placed console.
- Placeables have an `InteractionsComponent` (the Use/Manage prompts; `m_InteractionFeedbackUIWorldOffset`) and a
  "General Settings" menu. NBS adds switches there natively.
- WPS Framework has no interaction, menu, text-input or teleport API. `app:creation` buildables are beta and
  unverified for save/reload.
- UE4SS Lua (this build) also has `UWorld:SpawnActor(class, {X,Y,Z}, {Pitch,Yaw,Roll})`, `RegisterBeginPlayPostHook`,
  `RegisterEndPlayPreHook`, `RestartMod(name)` and the dumpers (`GenerateUHTCompatibleHeaders()`, `DumpAllObjects()`).
- **Never use `RestartMod` while playing: it can freeze the game.** `LuaMod::uninstall` does remove the mod's hooks,
  key binds and pending game-thread actions, but a reinstall races with the game thread.
  - On 2026-11-27, DevBridge restarted itself through `RestartMod`. The first time worked; the second time, the game
    thread froze for good right after "Mod 'DevBridge' reinstalled".
  - winedbg showed the GameThread blocked on a lock in `ue4ss+0xc60eda`, called from a Lua C function in the middle of
    a Lua callback, with every UE4SS thread idle.
  - Restart the game to load changed Lua.
- The launcher's `keybind` setting type stores Unreal key names (`PageUp`, `Up`, `Zero`, `SpaceBar`...), not UE4SS
  `Key` names. Map them (see `Elevator/Scripts/main.lua`).

### Live findings (DevBridge, 2026-11-26)

- **The player:** `BP_DunePlayerController_C`, pawn `BP_DunePlayerCharacter_C`. It's a `Character` and has authority
  in single-player. `K2_TeleportTo` works: Elevator 0.1 rides confirmed by the user.
- **NBS item classes** are found by their `[class] name`: `FindAllOf('BP_Elevator_Console_C')`. `FindAllOf` follows
  class hierarchy, so `BP_Choam_SideTable_Placeable_C` also finds every NBS console built on it. The build-mode ghost is
  an instance with `m_bIsHologram = true`.
- **Interaction prompts ("E Use / F Manage")**, proven in game on 2026-11-27 (`Elevator/research/chair_experiment*.lua`):
  - A piece's `InteractableBaseComponent` (`m_InteractionsComponent` on `DuneInteractablePlaceableBase`) holds
    `m_InteractableDisplayName` (the title line, per object), `m_InteractionList` (interaction classes, one per line)
    and `m_MaxNumInteractionsWithoutWheel` (any more lines fold into the game's wheel). A plain Actor with this
    component gets prompts too: SpiceVendor's terminal is `DuneExchangeTerminal < Actor`.
  - Looking at an object makes one interaction object per line, owned by the player with its target set, and polls
    `CanActivateInteraction` about 10 times a second. Using a line calls `OnStartInteraction` then
    `OnCompleteInteraction` on that object. These are BlueprintNativeEvents and can be hooked on
    `/Script/DuneSandbox.Interaction:<name>`. `PlayerInteractionComponent:ServerRequest*` never fired in single-player.
  - **Class-default edits (`m_DisplayName`, `m_InputContext`) do not reach the per-look objects.** Set the text on
    the object itself, for example in a `CanActivateInteraction` post-hook.
  - A post-hook's returned value **overrides a native function's result** (UE4SS `process_return_value`). Returning
    `true` from `CanActivateInteraction` shows a line whose own check would hide it, such as PetAnimal on a non-animal.
  - Input contexts are named (`EInputContext.Name`): `InteractRelease` is tap E, `SecondaryInteractHold` is hold F
    (Manage), and `InteractHoldQuickDeposit` is tap F. All 130 interaction classes and their contexts can be listed
    with `FindObjects(0, 'Class', nil, 0, 0, true)` filtered by `IsChildOf`.
  - Unused native classes that are harmless on our pieces: `PetAnimalInteraction`, `PlayShigawireReelInteraction`
    (E), and the native `StoragePlaceableQuickDepositInteraction` (F tap; chests use a Blueprint copy). Manage is
    `/Game/Dune/Characters/Player/Interactions/Objects/BP_OpenPlaceableGUISecondaryInteraction.BP_OpenPlaceableGUISecondaryInteraction_C`.
  - **A line's key is its input context, a row of `/Game/Dune/Input/Interactions/DT_IMC_Interactions`** (16 rows,
    E and F variants: each an input mapping context, gameplay tags, a priority and a blacklist of other contexts).
    A line whose context is not a row there is not drawn at all (tried `VehicleManagementConsole` on a per-look
    object, 2026-11-27), so a line cannot show a number key. Texts with line breaks show as several lines, both in
    the title and in a line (whose key icon then centres on the whole block).
  - Hold E is `InteractHold`. Its native classes include the vehicle seats (`EnterDriverSeat`, `EnterPassengerSeat`,
    `EnterTurretSeat`; vehicles use Blueprint copies, so nothing lists the natives), `StartRefuelVehicle`,
    `FillItemsFromWaterCistern` (cisterns use it directly) and `TakeAllLootInActor`. The seats have
    `m_bCallOnInteractOnComplete` and `m_bAllowPrimaryInteraction` false, like their Blueprint copies that vehicles
    show. Elevator 0.5.0 borrows `EnterTurretSeatInteraction` for hold E: it shows, completes, and does nothing of
    its own on our pieces (2026-11-27).
  - **A title changed while the player looks at the piece does not redraw** (the game writes it once, when the look starts). The
    prompt is `W_InteractionFeedbackView_C` (native `FeedbackListView`; `FindAllOf` gives a hidden template with no fields and the live
    views in the base UMG layer, the one with `#m_CurrentFeedbackItems > 0` and `IsVisible()` is the prompt on screen):
    `m_TargetName` is a `CommonTextBlock` holding the title. **`m_TargetName:SetText(FText(new))` redraws it at once and it stays**
    (live 2026-12-11: set on the live view, read back every half second for 2.5 s, unchanged). Change only a text block that still
    shows the title you replaced (`GetText():ToString() == old`). This is `shared/prompt_title.lua` (WiseCore carries it in `Scripts/shared`;
    a mod loads it with `dofile(NativeSharedFolder() .. '/prompt_title.lua')` and calls `.set(interactionsComponent, text)`): ATM, Model Viewer,
    Storage Sorter, Elevator and Portals use it from their `G.setHeader`. Prints from a delayed callback
    of a DevBridge call do not reach the reply or UE4SS.log: write to a file.
  - **A prompt box must stay in its own actor's attachment tree.** Elevator 0.4.0 attached a platform's console model,
    and with it the prompt component and box, to a spawned tile (another actor). The game then offered no prompt. In
    0.4.1 the model stays in its own actor and is moved every frame instead.
- **The player's key bindings (live 2026-12-03, DragBuild 0.3):** Dune's Controls menu edits
  `/Script/DuneSandbox.Default__KeybindSettings` `.Keybinds`, 125 `KeybindSetting { Name, PrimaryKey, SecondaryKey }`
  (keys are `FKey`s: `.KeyName`). Names are `KB_MKB_*` (mouse and keyboard) and `KB_PAD_*`; they are the
  `PlayerMappableKeySettings.Name` of the Enhanced Input mappings, e.g. flying vehicles (`IMC_FlyingVehiclePilot`, one
  action `IA_FlyingVehicleMovementDirectional`, the axis by modifiers) `KB_MKB_AirVehicle_Ascend` SpaceBar (Swizzle ZYX)
  and `_Descend` LeftControl (ZYX + Negate), `_Move_Forward` W..., `_VultureMode` and `_HarnessRelease` Left Shift.
  Untouched bindings are not written to `Input.ini`. In vehicles F1-F8 are seat changes (`IMC_VehicleSeat`). There is
  also the engine's own cheat flight input, `IMC_CheatFly` / `IA_CheatFly` (Space, Left Ctrl).
- **Input contexts** in general are rows of `/Game/Dune/Input/CDT_InputContexts` (230), handled by
  `/Script/DuneSandbox.Default__InputSystemUtils`: `AddInputContext(pc, { Name = FName(row) }, {})`, `Remove...`,
  `HasInputContext`, `IsInputContextEnabled`. The hotbar's keys 1-8 are `RadialShortcuts` (`IMC_RadialShortcuts`:
  `IA_ShortcutSlot1`-`8` on One-Eight, plus Tab for the radial menu). Adding the game's own `RadialShortcutsBlacklist`
  removes that mapping on the next frame (a mapping rebuild); removing it brings it back. Elevator 0.6 does this
  while the player looks at a car console, so its 1-9 floor keys do not also use hotbar slots (works in game).
- **Corner columns** (`CDT_BuildingData` rows `*_Column_Corner`, placed on a grid corner) reach into each tile by
  their half-size: Duneman 45-57, Lattice 51, Smuggler 58-61, Atreides 62, Blockout 64, Sardaukar 72 (132 one
  way), Harkonnen 80, CHOAM Facility 56 x 101, Shelter 44-47 x 114-116, Observer 112 x 137 or 112 x 220 cm.
- **Adding parts to an actor at runtime:** `actor:AddComponentByClass(StaticFindObject('/Script/Engine.StaticMeshComponent'),
  true, { Translation = {X=0,Y=0,Z=0}, Rotation = {X=0,Y=0,Z=0,W=1}, Scale3D = {X=1,Y=1,Z=1} }, false)` works (also
  `BoxComponent`); then `K2_AttachToComponent(model, NAME_None, 0, 0, 0, false)` and
  `K2_SetRelativeLocationAndRotation`. A part attached to a placed piece's model follows it and goes with the piece.
  Elevator 0.7 gives its consoles a button and a collision box this way.
- **`LoadAsset` returns two values.** `f(LoadAsset(p))` passes both and a one-parameter UFunction errors ("expected 1
  parameters, received 3"). Take the first: `local m = LoadAsset(p)`.
- **Some models have no collision**, like `SM_Arch_BeneT_RecruitmentCinematic_Console_01` (traces miss it). The
  Elevator consoles' model has `PlaceableStructure` collision.
- **Never clean up actors by position.** Distant scenery (vista proxies such as
  `SM_PROXY_CB_Arrakis_ShieldWall_VistaNonShadowed_*`, in `/Temp/Cb/..._Vista_...` levels) sits far below the world;
  a cleanup of "everything under -900 m" destroyed one (2026-11-27; it comes back on the next load). Track what
  you spawn and remove only that.
- **Sounds:** `StaticFindObject('/Script/DuneSandbox.Default__DuneAudioStatics'):PlayAudioEvent(worldContext,
  event, followComponent)` plays an `FcAudioEvent` (Funcom FcAudio; `/Script/FcAudio.AudioSystemStatics` has the same
  call plus a context override). Events are under `/Game/Dune/Audio/Events/`. The CHOAM Facility door opening is
  `AAA_NEW/BuildingCrafting/BAC_Building/BAC_Building_Doors/AD_BAC_Choam_Door_Tier2_Open`.
  - `DuneAudioStatics:GetEventDuration(event)` gives a sound's length in seconds: the longest variant of the Wwise
    event it wraps (`event.m_AudioEvent`, an `AkAudioEvent` with `MinimumDuration` / `MaximumDuration`). The CHOAM
    door gives 2.0 (variants 1.56 to 2.0 s).
  - `PlayAudioEventWithDelay(context, softEventPtr, delay, follow)` also exists; it takes a soft pointer.
- **Placeables and the save:** our NBS pieces have no `m_PlaceablePersistenceComponent` or
  `m_ActorPersistenceComponent` (both null), and no reflected function marks a piece for saving. A value set from Lua
  on a piece (its name, say) is not known to be saved, so Elevator keeps per-piece choices in its own file.
- **Placeable names:**
  - The name lives in `m_PlaceableDisplayCustomName` (a string). Never-renamed pieces hold `##<placeable row>`.
  - `OnRep_DisplayCustomName()` updates the title from it, and Lua can set both.
  - The rename box in Manage > General Settings (3 characters minimum) only takes effect on some kinds: storage
    containers (proven), the sub-fief console and vehicles. On a chair it is ignored. No reflected function carries
    the rename.
  - Interactable kinds without storage: `PlaceableInteractableChair`. `BP_Choam_Chair_1_Placeable_C` has only "Sit".
- **UE4SS Lua traps:**
  - `FindAllOf` never returns class objects; use `FindObjects(0, 'Class'|'BlueprintGeneratedClass', nil, 0, 0, true)`.
  - **Reflection getters must match the property's kind.** `p:GetPropertyClass()` (object properties), `p:GetStruct()`
    (struct properties), `p:GetInner()` (arrays) and `p:GetEnum()` (enum/byte) cast the property without checking. On
    another kind they read a wrong pointer, and the game dies with an access violation inside `UE4SS.dll`, which
    `pcall` cannot catch. Check `p:GetClass():GetFName():ToString()` first. A search over every function's
    parameters that called `GetPropertyClass()` on all of them crashed the game on 2026-11-28 (06:45 local; read
    address 0x27ff010019). DevBridge's `props`/`funcs` helpers check the kind first.
  - **Never assign to a soft object property (`TSoftObjectPtr`, e.g. a row's icon) from Lua.** On 2026-12-01
    (22:48 local) a chunk that imported a PNG as a texture and did `row.m_FactionIcon = tex` crashed the game inside
    UE4SS's `process_lua_function` (EXCEPTION_ACCESS_VIOLATION reading 0x5980); pcall cannot catch it. Reading one
    through `KismetSystemLibrary:Conv_SoftObjectReferenceToString` is fine. WiseCore writes such fields natively
    (`WC_SetSoftObject`).
  - **`(comp.StaticMesh or comp.SkeletalMesh):GetFName()` crashed the game** (2026-12-01 23:59 local, reading 0x18 in
    UE4SS): a mesh component with no mesh gives a null wrapper, which is truthy, so `or` never falls back, and
    `GetFName` on it is not catchable. **Check `valid(x)` before ANY access to x, property or method, every time**:
    DevBridge's `fname(o)` only wraps the call in `pcall`, which does not catch these, so it is NOT null-safe.
    The same crash came again on 2026-12-02 (00:39 local, reading 0x18): a probe listed every `StaticMeshActor`
    and read `a.StaticMeshComponent.StaticMesh` inside `pcall` *before* checking the component was valid; some
    actors have none. Order matters: `valid(c) and c.StaticMesh`, never `pcall(c.StaticMesh)` then `valid(c)`.
  - A failed `StaticFindObject` returns a **null wrapper, which is truthy**, so `x or fallback` never falls back.
    Check `IsValid()`. A miss also costs about 35 ms.
  - `NotifyOnNewObject` also fires for subclasses (UE4SS walks the class's supers), and returning `true` unregisters
    the callback, but only on its next call. A watcher stopped with a flag keeps running until an object of that
    class appears; one restarted meanwhile runs alongside the new one. Give each watcher a token
    (`if S.token ~= mine then return true end`).
  - Reading or writing a TArray past its end **grows** it (`AddZeroed`).
  - Lua 5.4 randomizes string hashing per run, so `pairs()` order varies between runs. Iterate ordered lists where
    the order matters.
- **Building pieces** are rows of `CDT_BuildingData` (`m_DisplayName`, `m_StaticMesh`). The Observer set is the Twitch
  reward set `MTX_Choam_TwitchReward_*`, with meshes under `/Game/DLC/MTX/Environment/PlayerBuilt/Choam/TwitchReward/Meshes/`.
  For example, `SM_MTX_Env_PB_Choam_TwitchReward_Floor` is 518 x 518 cm, with its frame down to -80.8 cm. Placeable
  rows are in `CDT_PlaceableData`.
- **Grid sizes:** cells are 512 cm. Floor meshes are 512 to 540 cm wide and overlap their neighbours a little.
  Walls are 384 cm high (bounds top 383.7 to 385.5 in the CHOAM Facility, Observer, Harkonnen and Atreides sets)
  and half walls 192 cm, so a floor built on one wall is 384 cm over the one below. The user's Observer test tower
  has floors 768 cm apart: two walls per floor.
- **The game's models, from its asset registry** (works at runtime): `StaticFindObject('/Script/AssetRegistry.Default__AssetRegistryHelpers'):GetAssetRegistry()`,
  then `GetAssetsByClass({ PackageName = FName('/Script/Engine'), AssetName = FName('StaticMesh') }, out, false)`:
  24,181 static meshes (half under `Dune/Maps`, 7,000 under `Dune/Environment`). The call takes ~30 ms; reading
  `PackageName` / `AssetName` / `PackagePath` of every `out[i]:get()` ~140 ms. `PackageName .. '.' .. AssetName` is
  the path `LoadAsset` and NBS parts take; `mesh:GetBoundingBox()` gives its size. `ModelViewer` is built on this.
- **The game's containers** (`Content/Paks`, 39 GB): IoStore v5 (`.utoc`/`.ucas`) plus `.pak`, signed and
  Oodle-compressed, **not encrypted** (no AES key needed). External viewers (FModel, CUE4Parse) also need a `.usmap`;
  UE4SS's `DumpUSMAP()` (a Lua global in this build) writes one.
- **A piece's walk surface is not the top of its bounds.** Measured on 2026-11-27 by spawning each mesh 200 m above the
  player and tracing down on the next call (`KismetSystemLibrary:LineTraceSingle(pawn, start, end, 0, complex, {}, 0,
  hit, true, color, color, 0)`, the `hit` table is filled): the Observer Floor's floor is at +1.81, while its trims
  reach +3.66. Simple and complex collision agree. The 14 floor and rooftop pieces Elevator uses are in
  `Elevator/Scripts/styles.lua`, from +0.69 (Smuggler Floor) to +16.55 (Atreides Rooftop, a raised slab).
- **Spawning:** `World:SpawnActor(StaticMeshActor, loc, rot)`, then `SetMobility(2)`, `SetStaticMesh`, and
  `K2_SetActorLocation` all work. Collision is BlockAll. They are not saved, and they vanish on world reload.
- **CHOAM exchange console mesh** (`SM_Env_Prop_Choam_Exchange_Console`): its pivot is its bottom, it is 53 x 90 x
  132.5 cm (X ±26.55, Y ±44.9), and its front is assumed to be +X. On pieces built on `BP_Choam_SideTable_Placeable_C`,
  the model is the child `SM_Env_Prop_Hark_SideTable` of a `Root` scene component, and it is already **Movable**. A
  placed piece's pivot sits on the floor's walk surface, 0 to 1 cm over it (on Observer floors, 1.81 to 2.78 over the
  tile's pivot, whose floor is at +1.81).
- **Moving a placed piece's model, not the piece:** `model:K2_SetWorldLocationAndRotation(...)` or
  `model:K2_AttachToComponent(otherActorsComponent, NAME_None, 1, 1, 1, false)` (keep world). The piece's actor, and
  so its saved transform, stays put. The construction tool targets the model wherever it is. Elevator snaps consoles
  and lets the platform's console ride the car this way (0.3.0), and re-applies it every second, since a reload
  resets it.
- **`K2_DestroyActor` works, but the UObject lingers.** UE5 runs with PendingKill disabled: the actor leaves the world
  at once (its location then reads 0,0,0), but `IsValid` (UE4SS and `KismetSystemLibrary`) stays true, and `FindAllOf`
  keeps listing it, until the next garbage collection. After that, its path misses (35 ms). Calls on it in between do
  nothing (`SetLifeSpan`, `SetActorHiddenInGame`). For parts you'll need again, hide and reuse them instead
  (`StaticMeshComponent:SetVisibility(false, true)`, `SetActorEnableCollision(false)`).
- **Check `IsValid()` before using any object from a property, a lookup or a UFunction's return.** A null object
  comes back as a userdata wrapping nullptr, and it is truthy (`a:GetParent() and a:GetParent():GetFName()` does not
  stop). UFunction calls on it raise a catchable Lua error ("the UObject instance is nullptr"). Some of UE4SS's own
  methods dereference it and crash the game instead, and `pcall` cannot catch that. Per UE4SS's source
  (`LuaUObject.hpp`), `GetFName`, `GetClass` and `GetOuter` have no null check: they read +0x18, +0x10 and +0x20 of
  the null object. `GetFullName` does check and returns nil.
  - Elevator 0.2.0 crashed on load this way: `StaticMesh:GetFName()` on a Movable StaticMeshActor whose mesh was not
    set yet, giving EXCEPTION_ACCESS_VIOLATION reading 0x18 (the UObject's name).
  - A DevBridge probe crashed the game the same way (2026-11-29): `w:GetParent():GetFName()` on a pooled damage number
    widget that had left its canvas, so `GetParent()` returned null.
  - `Elevator/tests/main_test.lua` models null objects and fails on any use of them.
- UE4SS quirks: a UFunction's TArray return arrives as a Lua table of `RemoteUnrealParam` (use `:get()`). A UFunction
  with an out parameter needs a table in its place (`subsystem:HasMappingContext(imc, {})`), or the call errors.
  `DataTable:GetRowStruct()` returns a bare wrapper, so get the struct with `StaticFindObject('/Script/...RowStruct')`.
  `NAME_None` is a global.

### The build preview (measured 2026-11-28 for `PlacementSnap`)

- **The handler:** `pawn.m_DuneBuildSystemComponent.m_BrushHandler` (`BuildingSystemBrushHandler`) has no
  UFunctions, only fields:
  - `m_BuildableBrush`: the preview's brush. `PlaceableBrush` for placeables (`VehiclePlaceableBrush` is a subclass);
    its `m_PlaceableBlueprint` is the hologram, `m_LinkedPlaceable` the item being moved.
  - `m_FreeRotation`: the preview's angle. The game changes its yaw continuously as the player turns, and by
    ±`m_FreeRotateSpeed` per Alt+wheel notch. It shows the yaw rounded to 5°, so every placed yaw is a multiple of 5.
  - `m_FreeTranslate`: a world-space offset (cm) added to the game's own spot. Not limited (`m_FreeTranslateMax`
    100 only bounds the player's Ctrl+wheel).
  - `m_SnappedToBuildable`: null for placeables.
- **Writing:**
  - Writing the rotation or the offset moves the preview, which glides there (44 % of the way per frame, settled in
    about 0.2 s).
  - The item is built where the preview stands, at its angle: a chest set to 35° was built at 35.000°.
  - After a placement, the same brush stays out with its offset. Another item gets a new brush with the offset reset
    to 0. The rotation is kept across both.
- **Rotation settings:** `Default__BuildingSettings`: `m_FreeRotateSpeed` 5 (the Alt+wheel step; set to 45, one notch
  turned 45° live), `m_FreeRotateMax` 45 (meaning unknown).
  - Rotation mode: `[Settings.Building] m_PlaceableRotationBuildingMode` in `WindowsClient/Game.ini`, 0 on the user's
    machine. The `UserDefaultSettings` default is 1.
- **Placeable rows** (`CDT_PlaceableData`, reachable as `BuildingSubsystem.m_PlaceableDataTable`):
  - Flags: `m_AllowRotationByPlayer` (61 of 1055 rows false: banners, wall lamps), `m_bForceAutoAlign` (132:
    thumpers, stilltents, probes), `m_bMustBeAttachedToSocket` (48: doors).
  - `m_PlaceableBoxesData.m_PlacementCheckBox`: the overlap check's box, `{ m_LocalOffset, m_Extent, m_LocalRotation }`
    (small storage container: extent 75 × 75 × 75, but its model measures 155 × 155 cm).
- **Line traces:** `hit.HitObjectHandle.Actor:Get()` gives the hit actor, and `hit.Component:Get()` the component.
  Building floors are `DuneInstancedBuildingComponent`s (profile `BuildingStructure`) owned by
  `BP_DuneBuildingBase_C` (a `BuildingBase`), whose yaw is the grid's. One trace costs about 0.02 ms.
- **Costs:** `FindFirstOf('DunePlayerController')` 0.3 ms, a `StaticFindObject` hit 0.01 ms.
- **The placement verdict** reaches Lua through the build indicator's Blueprint events, called every frame while a
  preview is out:
  - `/Game/Dune/Systems/Building/Widgets/W_CanBuildIndicator.W_CanBuildIndicator_C:ShowCanPlaceIndicator(CanBePlaced)`
  - `:SetBlockedReason(BlockedReason)`

  Hook them once the widget's class is loaded. The handler's `OnUpdateBrushCanBePlaced` and `UpdateCanBePlacedWidget`
  never fire Lua hooks, and `m_CurrentCanBePlacedResultString` stays empty.
- **`PlaceableCanBePlaced` judges three things:**
  - the placement box against collision ("Placement blocked by another object");
  - the four `m_Corners` probes, small boxes at the base, which can reach past the box (10 cm on the Medium Water
    Cistern): "Invalid position";
  - the surface under the player's crosshair, not under an offset preview: "Invalid surface orientation" when it's
    an item's side.
- **Moving a placed item:** the game sets `m_bBeingMoved` on the item (`DunePlaceableBase`, with `OnRep_BeingMoved`).
  How `PlaceableBrush.m_LinkedPlaceable` and `BuildingPlayerCharacterComponent.m_PlaceableBeingMoved` relate to a
  move was not seen live; both are null while building a new item.
- **What stands in a spot:**
  - Use `KismetSystemLibrary:BoxTraceMultiForObjects` with start == end (+0.1 cm), the placement box's extent and
    yaw, and all 32 object types. It lists what the box starts inside (`bStartPenetrating`), and the hits come as
    `e:get()`.
  - It also lists audio splines, `BiomeVolume`, story triggers, the totem's claim box and interaction areas. Keep
    only parts whose `GetCollisionResponseToChannel(2)` (Pawn) is 2 (Block): walls (`BuildingStructure`), items'
    collision (`PlaceableStructure`) and the player.
  - The placement box starts 5 to 15 cm above the item's base, so the floor isn't in it.
  - **An NBS item's `[placement]` box must start that high too** (2026-11-29). The Trash Bin's, 0 to 140 cm, was
    "Placement blocked by another object" almost everywhere on the user's floors; raising the preview with
    Ctrl+wheel cleared it, and so did No Placement Block. The game's Small Storage Container runs 10 to 100 cm, the
    Elevator's pieces start 8-9 cm up. The sorter's (-1 cm) and the Blood Tank's (+1 cm) had the same mistake.
    The row is `CDT_PlaceableData` `m_PlaceableBoxesData`: `m_PlacementCheckBox` (`m_LocalOffset`, `m_Extent`)
    and four `m_Corners` (offset at z 0, extent 5 x 5 x 15: probes reaching into the floor on purpose).
  - NBS puts its rows back: a live edit of the bin's box was undone within minutes, so a placement test needs the
    item file and a restart.
- **Build-menu sections (2026-11-29):** `DT_BuildableUiCategory` holds the tabs (CHOAM, Atreides, ..., Placeables, NBS;
  `m_Subcategories`). `DT_DuneBuildableUiSubcategory` holds the sections, each a display name and `m_Buildables`, a list
  of **build groups**: Foundations "Structural", Decorative "Special", Storage, Refineries, Utilities, Fabricators...
  NBS's `[item] category` (missing from its README; its own Vehicle Pad uses Foundations) adds the item's own build
  group to that section. An item that keeps a game group stays where the game lists that group: the Blood Tank,
  in the purifiers' `BloodWaterExtractor`, showed under Refineries with `category = Storage`. Give an item its own
  group: `[clone] X_BuildGroup@...CDT_BuildableGroupData = <template group>`, `[rows] ...|X|m_BuildableGroupType.Name`,
  **and** `[cost] group = X_BuildGroup`: NBS takes the item's group from `[cost]`. Blood Tanks 0.2.4 had the clone and
  the row but no `[cost]`, and showed only under "All". Every item of ours listed in a section names its group there.
- **A build group's cost:** `CDT_BuildableGroupData` `m_BuildableTierData` maps Tier0, Tier1... to `BuildableTierData`
  (`m_PlacementCosts` item -> amount, `m_InitialHealth`, `m_MaxHealth`). Blood purifiers: Tier0 70 Scrap Metal; Tier1
  (the Improved) 50 Iron Ingots, 16 Silicone, 20 T2MachineComponent. NBS's `[cost]` goes into Tier0 (the bin's group:
  10 Stone, 5 Iron Ingots).
- **Some models have no collision for traces:** the Ecolab canister (`SM_Env_Prop_Ecolabs_DragonBossCannister_A`,
  "complex as simple" with nothing behind it): the construction tool aimed through the Trash Bin. The BeneT body-parts
  container (the sorter's) is hit. A runtime `BoxComponent` with the model's profile (the Elevator's way) fixes it.
  **Trace trap:** a Kismet trace with a piece as its world context and `bIgnoreSelf` true skips that piece. Pass false
  (or another context) when testing a piece's own collision; that mistake first said neither model had collision.
- **Two mods steering previews:** the one that steers a preview itself sets the UE4SS shared variable
  `PreviewSteeredBy` to the brush's address (0 when done), and the other leaves that preview alone. That's the
  Elevator (its consoles) and Placement Snap. Both read the game's `m_FreeRotateSpeed` once at start and restore
  that value.
- **No Placement Block's state:** read the row's `m_CanBePlacedFunctions` for `PlaceableCanBePlaced`. NoPlacementBlock
  overwrites that entry in place while it's on, and puts it back when it's off.
- **Collision differs per item:** the small chest's is a hidden `BoxComponent` (PlaceableStructure, 76 × 73 × 83
  at 11,-1), the directional wind turbine's is its `SkeletalMeshComponent`, and the Large Water Cistern's is its
  lopsided static mesh (Y -151..182).

### Damage numbers (researched 2026-11-29, live and in the exe)

The game ships floating damage numbers, switched off; only two developer cheats turn them on.
- **The widget:** `W_DamageNumberControllerWidget_C` (native `DamageNumberControllerWidget`), in every HUD layer
  (`W_DuneHUDLayer_C`, in its grid `m_MainHUDPanel`). A new HUD layer is built at every map load (the controller and
  HUD are new too), with the numbers off. The live one is the instance whose `m_PlayerController` (weak) is the local
  controller; old layers linger in `FindAllOf`.
  - `AddDamageNumber(InDamageNumber, InHitLocation, InColor, bInWasCrit, bInWasShielded, ShieldDamageColor,
    InShieldDamageAmount, bIncomingDamage)` (BlueprintImplementableEvent) makes a `W_SingleDamageNumber_C` in its
    `Canvas`. That widget re-projects its own `WorldLocation` every frame and has `MinScale`, `MaxScale`,
    `MaxDistance` (doubles), `NumberText`, `CritText`, `IncomingText`.
- **The data comes from the game:** the widget binds two native multicast events of `DunePlayerController`, +0x12a0
  (damage dealt) and +0x12b8 (damage taken), to handlers (exe 0x1441778c0 and 0x144177a40). Each handler checks
  `IsVisible()` (exe 0x146a21590, the Slate visibility & 0x19), then an unreflected widget flag (+0x440 dealt,
  +0x441 taken). It takes the color from the damage type's `DuneDamageType.m_DamageNumberColor` (FColor @0x70), then
  calls `AddDamageNumber`. Live: 14 calls from real hits (648.75 damage; shield hits 105 with `bInWasShielded`).
- **The switches:** `DuneCheatManager:ToggleOverheadDebugInfoAndDamageNumbers()` gets the HUD (`MyHUD`, PC+0x3f8,
  checked as `DuneHUD`). It broadcasts the HUD's native event +0x728 and flips an unreflected HUD byte +0x5d0.
  `ToggleIncomingDamageNumbers()` broadcasts HUD +0x740. The widget's handlers (bound when it is constructed, exe
  0x14416c3a0) flip +0x440 and +0x441, then `SetVisibility(3 HitTestInvisible)` if either flag is on, else
  `1 Collapsed`.
  - The cheats work from Lua on a `DuneCheatManager` built with `StaticConstructObject(class, pc)` (the thunk wants
    a non-CDO object whose outer is the controller).
  - The HUD byte +0x5d0 had no visible effect: characters name a `BP_CharacterOverheadDebugComponent_C`, but none was
    created.
- **Ultrawide offset:** the HUD's root `Overlay_1` holds a `DuneSizeBox` with `MaxAspectRatio` 1.7778. On the
  user's 5120×1440 screen (DPI scale 1.333, 3840×1080 units), the HUD sits in the middle 1920 units, while the
  numbers are placed in full-screen coordinates. So they appeared about 960 units right of their target.
  - Fix, verified live: `widget:RemoveFromParent()`, then `Overlay_1:AddChildToOverlay(widget)` with the slot's
    alignments set to 0 (Fill). The numbers then landed on target. The move re-runs the widget's construct (new event
    handles); the flags stay.
- **A UE4SS crash while probing it:** see "Check `IsValid()`" above (`GetParent()` returned null on a pooled number).
- **The text:** `W_SingleDamageNumber_C:SetNumberData(InDamageNumber (double), InHitLocation, InTextColor, InCrit,
  InShielded, IncomingDamage)` makes `NumberText` with grouping and up to three decimals, plus "!" on crits and a
  trailing space ("2,509.04 ", "9,102.145! "). Number widgets are pooled.
  - **UE4SS hooks get a copy of a Blueprint function's parameters** (2026-11-30): `param:set(v)` in a pre-hook reads
    back changed, and later hooks on that function see it, but the Blueprint runs with the original. That held for
    `SetNumberData` (called from Blueprint) and for the controller's `AddDamageNumber` (a BlueprintImplementableEvent
    called from native code). A post-callback on `SetNumberData` never ran.
  - Whole numbers (DamageNumbers 0.2.1): a hook on `SetNumberData` marks the widget, and a hook on its Blueprint `Tick`
    (it runs before the number is drawn) rewrites `NumberText` with `SetText(FText(s))`. `FText(string)` is a global
    in this UE4SS. Tested live: "2,509.04 " became "2,509 ", "9,102.145! " became "9,102! ". Register them once the
    class is loaded: `RegisterHook` on a Blueprint function needs its class loaded, and this one loads with the HUD.
    (Replaced on 2026-12-23: the text has no decimals when the amount is whole, so the amount is rounded instead.)
- **Many numbers kill the frame rate, and why (2026-12-23, build 27483329; read from the widgets' Blueprint code, then
  measured).** The numbers are not pooled: `AddDamageNumber` first walks every child of `Canvas` (`GetAllChildren`, a copy
  of the whole list, twice a step) and calls `NewNumberAdded` on it, then `CreateDamageNumberWidget(Damage Color, Damage
  Amount, Offset)` makes a new `W_SingleDamageNumber_C` for the amount (offset 30) and one for the shield's (-30; none
  for 0). Each lives 2.5 s and rises 5 cm a frame. With the three bindings, one hit is three such walks and three numbers.
  - Nine people under the tank's flame: 130 to 150 hits a second, about 400 calls and up to 860 numbers up: from 52
    frames a second to between 3 and 12. The same rate made by hand (`AddDamageNumber` three times a hit): 1 a second. One
    `CreateDamageNumberWidget` a hit: 45. At 35 hits a second even the game's way costs only 5 frames.
  - **What the mod does now:** the two flags stay off (the widget is shown with `SetVisibility(3)`), and native hooks on
    `DunePlayerController:ClientDealtDamage` and `ClientReceiveDamage` `(InHitLocation, InDamageAmount, bInWasCrit,
    bInWasShielded, InDamageTypeClass, InShieldDamageAmount)` draw each hit once: set the widget's `LocalHitLocation`,
    `Local Was Crit`, `Local Was Shielded` and `Local Incoming Damage`, then call `CreateDamageNumberWidget` (0.07 ms).
    The nine people then: 37 to 45 frames a second, with 370 numbers up.
  - Colors: `InDamageTypeClass:GetCDO().m_DamageNumberColor` divided by 255 (no gamma), and (0, 0, 1) for the shield's.
    The table for a `SlateColor` needs both spellings of the channels (`r` and `R`...): with all four in small letters
    only the red arrived.

### A training dummy (researched 2026-11-30, live and in the exe)

The user wants a dummy to hit for damage numbers, with the model
`/Game/Dune/Environment/Props/Ecolabs/Common/Dummy/Meshes/SM_Env_Prop_Eco_Common_Dummy_01` (64 x 64 x 219 cm, pivot
at its feet, one capsule collider, `CollisionTraceFlag` 2 = simple as complex).
- **How a hit becomes a number:** weapons call `DamageableActorComponent:ServerApplyPointDamage(ServerDealDamageInfo)`
  on the target's component (seen for darts, the AoE rifle's splash, and direct hits; `m_HitInfo.BoneName` is the
  body part hit). The implementation (vtable +0x5f8) forwards to a static function (exe 0x144babfb0) that runs a
  gate (0x142d8e0c0), then the damage step (0x144bb0920). Hits are batched into
  `MulticastDamageDealtUnreliable(FrameDamageInfo)` about 0.5 s later, and from that the game calls
  `DunePlayerController:ClientDealtDamage(location, amount, crit, shielded, damageType, shieldAmount)` on the
  instigator (callers 0x1434dfc8a and 0x144c512b3). Its implementation (PC vtable +0x14a8) only broadcasts PC +0x12a0,
  the event the number widget listens to.
- **`DuneDamageableDummy`** (native, `Actor` with an `m_DamageableActorComponent`, no AI, and a prototype Blueprint
  `BP_Prototype_DamageableBlocker` built on it) takes the call, but no damage batch or number ever comes from it.
  Not usable.
- **The gate for NPC targets:** an NPC (`DuneNpcCharacter`) can be damaged only if it owns the gameplay tag
  `Character.Type.NPC.Combat` (a static tag at exe 0x14becb658) or `NPC.Hostility.Hostile` (`DuneAISettings` default
  +0x73c), or a console variable (pointer at 0x14becc608) is set. Field soldiers carry 19 tags (faction, archetype,
  rank, tier...); a soldier spawned with no AI or spawner carries only `CharacterState.State.Exploration`, and every
  hit on it was dropped.
  - `DuneBlueprintFunctionLibrary:MakeNpcHostile(npc)` only works through the NPC's AI controller (`npc+0x380`).
  - UE4SS can't hand a `FGameplayTagContainer` to `AddLooseGameplayTags`: a TArray nested in a struct table arrives
    empty (its array writer reads the length of the wrong stack slot, `lua_rawlen(L, 1)`). A top-level TArray
    parameter works (`MakeGameplayTagContainerFromArray`), but the container comes back as a Lua table and goes in
    empty again.
  - For the player's character `DuneCheatManager:AddCharacterLooseGameplayTag('Rules.Block.Attack')` takes one tag by name
    (`Remove...` lifts it; counted, not saved; read in the exe 2026-12-25, used by `ImprovedMovement`). The game's rule tags:
    `Rules.Block.` + `Attack`, `ADS`, `Reload`, `ItemSwitch`, `HolsterUnholsterInput`, `Healing`, `Interaction`,
    `GameplayAction`, `Dash`, `Jump`, `Sprint`, `Crouch`, `Climb`, `Suspensor`, `Movement`, `Stagger`.
  - What works: `asc:BP_ApplyGameplayEffectToSelf(GE_NPC_Hostile_C, 1.0, {})`
    (`/Game/Dune/Effects/NPC/GE_NPC_Hostile`: infinite, no modifiers, grants `NPC.Hostility.Hostile`). The user then
    got numbers on every hit.
- **The test dummy that worked:** `BP_Npc_SoldierBase_Character_Baked_C` spawned with
  `BeginDeferredActorSpawnFromClass`, `AutoPossessAI = 0` set before `FinishSpawningActor` (no AI controller: it just
  stands), then the hostile effect.
  - **The game kills it without touching health (live 2026-12-08).** With a rapier combo (and, the user thinks, a finishing move
    on a kneeling target) the game calls `DuneCharacter:KillCharacter` on the body, then `DamageableActorComponent:MulticastHandleDeath`
    and `ReceiveMulticastDeathOrDefeat`: no damage, so no number, and `CurrentHealth` stays at 1e12. The body then reads
    `IsDead()` true, its capsule collision 0 (none), a `GetLifeSpan()` of about 120 s, and `m_bUseDownButNotOutState` true
    (the kneeling state; `KillCharacter(InstigatorInfo, bShouldEnterDbno, bIsDeath, ...)`). A UE4SS hook can't cancel it.
    DamageNumbers 1.0.1 checks `IsDead()` on every pass and replaces the body. Not known: what the kill's flags were.
    Works in game (the user, 2026-12-08: "revives instantly").
  - **XP from killing it (fixed in 1.0.2; 20 XP and a message per kill):** the game pays it from
    `DamageableActorComponent.m_XPEventTriggeredOnKilled`, a `GameplayTag` (@1524) that reads `XP.Combat.KilledEnemy.NPC`
    on the soldier. `dc.m_XPEventTriggeredOnKilled.TagName = NAME_None` clears it: kills then pay nothing (tested live, both
    dummies, no message). The payout does not go through `DuneCharacter:AwardXPByEventTag` / `AwardXP` as far as a UE4SS hook
    can see (neither fired on a kill; `KillCharacter` did), and `m_bShouldSendDeathEventMessage = false` changed nothing.
    **UE4SS crashes if an FName property is set from a Lua string** (`TagName = 'None'`: 2026-12-08 03:18:43 and 03:28:52,
    `EXCEPTION_ACCESS_VIOLATION` reading 0x70 in `push_nameproperty`). Disassembled: the setter calls a get-userdata helper on
    the Lua value and reads the FName at `[result+0x70]`; a string gives a null result. Assign an FName object (`NAME_None`,
    `FName('x')`), which is the documented way. Reading an FName property is fine. Not checked: the soldier's loot
    components (`m_LootInventoryComponent`, `m_PerPlayerLootComponent`), another possible payout.
  - **Health** is in its `DuneCharacterAttributeSet` (`asc.SpawnedAttributes`): `CurrentHealth`, `MaxHealth`
    (`FGameplayAttributeData`, written through UE4SS: `set.CurrentHealth.BaseValue = v`, `.CurrentValue = v`).
    `DamageableActorComponent:InitializeHealth` set only `MaxHealth`.
  - `m_bKillable = false` did not stop its death: the user killed it at 216 health. The user's sword hits for
    millions, so the test dummy used 1e12 health, refilled every 100 ms.
  - Its armor reduces damage: a 100 melee hit landed as 25.2.
  - Hits, gravity grenades and status effects move and turn it. `CharacterMovement:DisableMovement()` plus
    `SetComponentTickEnabled(false)` stopped the moving, not all turning: snap it back.
  - **The blood-harvest prompt** shows on it while it lives. `BloodSourceComponent.m_bIsBloodAvailable = false` (and
    `m_Amount = 0`) removed it.
  - Its body, hidden with `Mesh:SetVisibility(false, true)`, became visible again later; `SetHiddenInGame` is the
    other flag.
  - A `StaticMeshComponent` added at run time and attached to the capsule did not follow a teleport of the actor until
    its relative location was set again.
  - **Hit zones:** with `BlockAll`, the attached dummy model takes the hits (bone `None`, no headshots). Without
    collision on it, hits reach the hidden soldier (`head` gives headshots), but the soldier is shorter than the
    dummy. `Mesh:SetRelativeScale3D` scales its hitboxes; ×1.15 was still too short.
  - `Mesh:SetAnimClass(nil)` removes its animation (rest pose).
- **Teams (lock-on abilities and area weapons):** Weirding Step's targeting (`DuneGameplayAbilityTargetActor_TraceCustom`,
  `m_TargetingSystemParams`) looks for objects of type Pawn (2) of class `DuneCharacter`, checks line of sight on
  Trace_Combat (18), and keeps hostile NPCs only. "Hostile" is `GameplayApplicationFunctions:IsTargetHostileNpc`: the
  `NPC.Hostility.Hostile` tag **and** the player's `GenericTeamAgentInterface` attitude toward it being Hostile (2).
  Teams live: the player 127, field soldiers 12, a soldier with no AI 255 (no team, Neutral).
  `npc:SetGenericTeamId({ TeamID = 12 })` (`DuneTeamAgentInterface`) made Weirding Step lock on, and the area rifle's
  shots, which never reached the neutral soldier, then hit it too. `DuneGameplayUtilities:GetTeamAttitudeBetween(a, b)`
  checks it.
- **Armor:** the soldier's `DuneDamageMitigationAttributeSet` holds `DartMitigation`, `HeavyDartMitigation`,
  `EnergyMitigation`, `ExplosiveMitigation`, `HeatMitigation`, `MeleeMitigation`, `PhysicalMitigation` and
  `RadiationMitigation`, all 0.44. Setting them to 0 (Base and Current) took the armor off: its bleed ticks went from
  16.8 to 30.0 (exactly 1/0.56). Melee hits vary too much (attack, position) to compare one with another. A simulated
  `ServerApplyPointDamage` from Lua gave numbers before the team change and none after it; real hits did.
- **Flamethrowers and the dummy (2026-12-23):** the flame searches on channel 12, `Trace_Flamer`, then draws a line on
  it from the nozzle to each person found, and what the line meets first takes the hit. The dummy's model blocked 12, so
  no flame, hand-held or the tank's, ever reached the soldier in it (whose mesh blocks 12, as it should). With 12 set to
  Ignore on the model: 106 a hit, four a second, and the burn's 45 a second.
- **Collision channels:** the engine's numbering, not the trace-type one: 0 WorldStatic, 1 WorldDynamic, 2 Pawn,
  3 Visibility, 4 Camera, 5 PhysicsBody; the game's custom channels from 12 (`CollisionProfile` default object,
  `DefaultChannelResponses`): 12 Trace_Flamer, 13 Trace_Shelter_Buildables, 14 Building_Structure, 15 Trace_BuildingGhost,
  16 Trace_Interactable, 18 Trace_Combat, 19 Trace_BuildingOverlap, 20 Weapon_Projectile, 22 Trace_BuildingStructure,
  26 Trace_Shelter. A placed piece's `PlaceableStructure` blocks combat traces and projectiles; with 3, 18 and 20 set
  to Ignore on a model around the soldier, swords, darts and the area rifle all reached the soldier (the area rifle
  needed the team too). That profile already ignores 15 and 16 and blocks 13, 14, 22 and 26.
- **The build-menu piece (DamageNumbers 0.2.0, works in game):** an NBS item on the CHOAM side table
  (`BP_Choam_SideTable_Placeable_C` < `TablePlaceable`, no interactions component; its one model part
  `SM_Env_Prop_Hark_SideTable` hangs under a native `Root`, so the model can be attached to the soldier while the piece
  stays put). The statues (`BP_Neut_Statue_*_Placeable`) have their model as the root: attaching it would move the
  piece. The build menu's Special section is the subcategory `Decorative` (the game's decorations are in groups
  SmallDeco, MediumDeco, LargeDeco, Table, ...; there is no `Decorative` group).
- **Crash (2026-11-30 04:46 UTC):** `Mesh:HideBoneByName('upperarm_l', 1)` (PBO_Term, which removes the bone's
  physics bodies) on the live soldier, after `SetAnimClass(nil)`, ended in a crash in a game worker thread
  (EXCEPTION_ACCESS_VIOLATION reading 0x38, exe frames 0x1462d569a, 0x14747850e, 0x1460a8669...). Never terminate
  bodies on a live character.

### The bank (researched 2026-11-30 for `ATM`, live at the Arrakeen banker and at the user's base)

- **Money:** carried Solaris are items in the backpack ("Solari coin"); banked ones are the player's virtual wallet
  (`EVirtualWallet::Solaris` = 0, House Credit = 1; saved in the player database). Read both with
  `/Script/DuneSandbox.Default__CurrencyUtilities`: `GetCurrencyInInventory(pc, { Name = FName('Solaris') })` and
  `GetCurrencyInVirtualWallet(pc, ...)` (an `ECurrency` is a `StringEnumValue` struct, `{ Name }`). The player's
  `PlayerBankInventory` (500 slots) is the bank storage; `DunePlayerCharacter.m_PlayerBankAccessBankerSearchRadius` is
  500.
- **A banker is an ordinary NPC** (Arrakeen's: Urbano Montag, `BP_Baked_IdleCivilian_C` < ... < `DuneNpcCharacterCivilian`,
  mesh `SK_Urbano_Montag_...`, anim `AB_StaticCivilian_C`, an AI controller). Its `DialogueInteractionComponent` (a
  capsule, 55 x 110, blocking only `Trace_Interactable`; `m_Interaction` = `DialogueTalkInteraction`, 4 m) holds the
  conversation in `m_DialogueToStart` = `/Game/Dune/NPCs/Dialogue/Generated/DA_Dialogue_nf7w0`. Placed NPCs get this
  component from the level: a spawned copy of the class has none (`m_DialogueInteractionComponent` null).
- **The conversation asset** (`Dialogue`: `Name` (text, the name shown over the lines), `Data` = `DialogueNode`s with
  `ID`, `Text`, `bPlayerNode`, `Links`, `Events`, `ConditionContainer`, `bDoRangeChecks`...) is readable from Lua. The
  bank's work is in its events: node 61 "Select amount to deposit" `DepositSolarisEvent` (the game's amount box,
  `W_MetaDialog` + `W_MetaDialogAmountSetterContent`: slider and number field), 3 `DepositAllSolarisEvent`, 60 / 4 the
  withdraw ones, 62 "I just want to store some items." `OpenBankInventoryGuiEvent` (`W_LootContainerWindow` on the bank
  inventory; the conversation waits for it to close).
- **The actions:** confirming the amount makes `PlayerActionDepositSolaris` / `PlayerActionWithdrawSolaris`
  (`m_Value` int64, `m_TargetActor` = the conversation's speaker). Their validation messages (UTF-16 in the exe): "Npc is
  not valid", "Too far from Npc", "Not in a dialogue with a banker", "Trying to withdraw more solaris than available or
  that can fit in backpack". The same action sent from Lua was refused out of a conversation and at the welcome node; the
  game wants the conversation at the amount node. **Any speaker passes**: a deposit with a `StaticMeshActor` or a spawned
  NPC copy as the speaker worked, also at the user's base in the Hagga Basin (`Survival_1`), a map with no banker in it
  at all (deposit, withdraw and the storage all tested).
- **Starting it from Lua:** `pc.m_DialoguePlayerComponent:StartDialogueFromData(actor, softPtr)` (the component lives on
  the controller; `StartDialogue(npc)` needs the NPC's dialogue component; `StartDialogueFromDataWithoutActor` exists).
  - **Soft pointers in UE4SS:** a `TSoftObjectPtr` property reads as an opaque `TSoftObjectPtrUserdata` (no methods,
    protected metatable), but such a value can be assigned and passed. Make one in pure Lua:
    `ksl:Conv_SoftObjPathToSoftObjRef(ksl:MakeSoftObjectPath(path))` (`Default__KismetSystemLibrary`;
    `MakeSoftObjectPath` returns a Lua table `{ AssetPath = { PackageName, AssetName }, SubPathString }`). Raw bytes
    (48: weak pointer 8, tag 4 + 4, package and asset FNames, sub-path FString) read with the native bridge's `NativeName`.
  - **The speaker decides the scene.** One of the game's NPCs: the scene plays in place (the camera's level sequence
    `DIA_Generic_Sitting_OTS_Player_LongShot_NPC` binds it; your stand-in `BP_PlayerDummy` stands where you are). Any
    other actor: the scene plays on a stage at the world origin (under the map) with a spawned `BP_NpcDummy_C`
    (`/Game/Dune/Cinematics/CharacterPreviews/BP_NpcDummy`, a Mutable body, default look a generic person in a T-pose;
    dressing it with `SetSkeletalMeshAsset` + `PlayAnimation(idle)` works). A plain engine `Character` is refused.
    An NPC copy (`BeginDeferredActorSpawnFromClass` with `AutoPossessAI = 0`, as for the training dummy) plays in place.
  - The name over the lines is the asset's `Name`, not the speaker's `m_Name`.
  - All of this is in `shared/talk.lua` (from the ATM; the Landsraad Hotline uses it).
- **The Landsraad representatives (2026-12-24, `LandsraadHotline`, live at the user's base):** 25, one per house
  (`LandsraadHotline/Scripts/representatives.lua`: conversation and body of each). A copy talks at a base like the real one. With a copy the
  reply that claims the reward did nothing: its event (`OpenLandsraadRewardClaimGuiEvent`) has an empty `HouseName` in the asset. With
  `FName('DA_House<id>')` written into it before the start, the window opens and the claim arrives (Graem Candis, Lupino Ord).
  `LandsraadRevealTaskEvent` and `GiveLandsraadRewardToPlayerEvent` have the same field (written too, not seen at work). 23 have a baked
  body (`Characters/BakedCOIs/NamedNPCs/SK_Landsraad_<id>_Landsraad_<id>_BodyType_<1|2>`, from `DT_NPCConfigs_Named`); Argosaz and Wydras are put
  together from parts by the game and have none.
- **Landsraad vendors (2026-12-24, from the files; the shops tested by the user on copies: they open, and a purchase went through):** Arrakeen and Harko Village each have six (armor, cosmetic,
  crafting, tools, vehicle, weapons), with the same six shops. The conversation's reply that opens the shop holds an empty `TradingEvent`: which
  shop it is comes from the character. `/Game/Dune/NPCs/Dialogue/DA_NPCDialogues` (`m_Data`, a map by `ENpcDialoguesRowID`) has for each named
  character `Dialogue`, `VendorId` (`EVendorId`, a row of `DT_VendorTable`), `Faction` and `House` (so this is where a real representative's house
  comes from); `DT_NPCConfigs_Named`'s `m_DialogueRow` names the row. A copy gets its shop from the character's
  `m_VendorIdOverride.Name`, written before it enters the world; `m_DialogueRow` could not be written from Lua, and is not needed.
- **Velma Udec's own bank conversation** is `DA_Dialogue_smwql` (Harko Village; 25 voiced lines, the same bank events; welcome node 29, small
  talk reply 5), Urbano Montag's `DA_Dialogue_nf7w0` (welcome 5, small talk 8). Read offline: the files `retoc to-legacy` writes hold tagged
  properties, `Data` being the array of nodes.
- **A copy speaks with its mouth shut** unless `npc.Mesh.bDisableMorphTarget = false` (2026-12-24, live). Every spoken line has a face
  animation (`/Game/Dune/Animations/Humans/Common/NPC/Dialog/Face/...`, named in the conversation's nodes) that holds only curves (`V_Open`,
  `V_Lip_Open`, ...), which are morph targets of the body. They reach a copy too (`AnimInstance:GetCurveValue` moves), but the civilians'
  classes have morph targets off; on a real speaker they were on. `shared/talk.lua` turns them on at the start of a conversation.
  `mesh:SetMorphTarget(FName('V_Open'), 0.9, false)` opens a mouth by hand, for a picture; a layer that follows the body (the hologram)
  opens its mouth with it.
- **A character as a hologram:** `LandsraadHotline/Scripts/hologram.lua` (the real character, and a second skeletal mesh component in
  `MI_VFX_BPHologram_Complex_RevMother` over it; the values and what to leave out are explained there).
- **The stuck state (a game bug):** a window opening in the same instant as a start ("dialogue state became irrelevant
  while awaiting the start node reply") leaves every later start refused ("client-side action validation failed"), the
  bankers' too, until the world reloads. The cause: unreflected bytes of `DialoguePlayerComponent` right after
  `m_PlayerCharacter` (@568): +9 client state, +10 server state (`EDialogueComponentClientState` / `ServerState`, Idle =
  1 in declaration order). Stuck: client 1, server 3 (`WaitingForReplyStartedAction`) with no conversation;
  `EndDialogue`, `ClientEndDialogueInternal` and `ServerEndDialogueInternal` changed nothing; writing 1 to the server
  byte fixed it at once. In a healthy open conversation both read 3.
- **A conversation's replies are its nodes' `Links`** (a `TArray<int32>` of node IDs, plain Lua numbers in UE4SS): the
  server's `AllowedReplyIds` for the welcome line were exactly node 5's `Links` (1, 2, 62, 8, 63). `Empty()` then
  `links[j] = v` refills one (read back identical, live). Struct elements of an array (`tree.Data[i]`) raise an error on an
  unknown field: unwrap them with `pcall(function() return e:get() end)`, not `e.get and ...`.
- **Where the reasons are:** the game log (`LogDialoguePlayerComponent: Warning: UDialoguePlayerComponent::StartDialogueAsync -
  failed to start: ...`) names every failed start; nothing logs the bank actions.
- **Research technique that paid off:** `ATM/research/bank_trace.lua` hooks every own function of a list of classes
  (rate-limited per function) and watches `NotifyOnNewObject('/Script/DuneSandbox.PlayerActionSystemMessage')` (every
  action, its fields read on the next tick) and new `UserWidget`s, while the user does the thing by hand. The pak
  indexes (`Content/Paks/*.utoc`) hold every asset's file name in plain text: `strings | grep -i` finds assets offline.
- **Keys for DevBridge test binds:** Ctrl+Shift+B and +U also opened the game's crafting and customization windows (the
  game reads the letter), which interrupted a start (the stuck state above). Home, End and Insert are free.

### Ambient sounds: models that hum (researched 2026-11-30 for `ATM`, live and in the exe)

- **What hums:** the FcAudio plugin (`/Script/FcAudio`) plays a loop near visible static meshes of listed models. The
  rules are data assets `/Game/Dune/Audio/ProceduralEnvironmentRules/PE_*` (102 loaded; class
  `FcAudioAmbientRuleMatchMesh`: `m_StaticMeshMatches` = `{ MeshMatch (soft pointer to a mesh), NameMatch (a piece of a
  mesh name), LocalTransform }`, `m_CheckRadius`, `m_MaxInstancesWithinRadius`, `m_bOnlyVisibleMeshes`, `m_AudioEvents`
  (soft pointers to `AD_*` events)). The settings are the class default of
  `/Game/Dune/Audio/Settings/BP_ProceduralEnvironmentSettings` (named by `Default__FcAudioSettings.m_AmbientSettings`, a
  soft class; `Default__FcAudioAmbientSettings` itself is empty).
- **Terminals:** `PE_Props_Terminal_FactionTrainer` (the Faction Console), `PE_Prop_Terminal` (CHOAM Comms01, Harkonnen
  Comms03, Smuggler Comms01, Atreides Comms_01; events `AD_ENV_Props_Terminal`, `AD_ENV_Graben_NPCBases_Terminal`),
  `PE_Props_Terminal_HarkComms01`: all 5 m, at most one at a time, visible meshes only. Harkonnen `Comms02` is in no rule.
  `ATM/research/ambient_rules.lua` lists the rules that hit a list of meshes (soft pointers read as text with
  `KismetSystemLibrary:Conv_SoftObjectReferenceToString`).
- **The trap:** the system looks at an actor's static mesh components once, when the actor appears (only classes in
  `m_ActorsClassesWithDynamicUpdate` are followed: just `Landscape`), and the loop it starts outlives the actor: ATM
  0.2.0, built as the Faction Console, hummed on after its mesh was changed and after it was dismantled, until the world
  was loaded again. A buildable whose part or build preview is a listed model leaves a hum behind.
- **The way out:** `m_IgnoredStaticMeshClasses` = `InstancedBuildingComponent`, `InstancedBlockoutBuildingComponent`,
  `InstancedBlueprintBuildingBrushComponent`, `BuildingSocketComponent`, `BuildableStaticSocketComponent` (DuneSandbox) and
  `/Script/Landscape.ControlPointMeshComponent`, a plain `UStaticMeshComponent` subclass. A Faction Console drawn by a
  `ControlPointMeshComponent` (`AddComponentByClass`, Movable, `NoCollision`) was silent next to the player. NBS Core
  draws its `[props]` that way too (StaticMeshActors with one: Vehicle Pad, Fly Me To The Moon, Stash Must Flow).
- **That class is NOT on the game's own list (read from the files 2026-12-24, both settings, `BP_ProceduralEnvironmentSettings` and
  `..._PolarCap`: only the five DuneSandbox classes).** The Landsraad Hotline's projector, drawn that way, hummed in the build preview,
  placed, and after a reload. Whether a game update took it off, or another mod had put it there on 2026-11-30, is unknown. WiseCore puts
  it on the list at the main menu since then (`silenceParts` in its main.lua): the station and the ATM are silent (heard in game, 2026-12-24).
- **But not on a base piece.** About a second after a load, a base's Sub-Fief Console (`BP_Totem_C`) hangs a plain
  `StaticMeshComponent` copy of every static mesh component of the base's pieces on that component (it owns them; for
  the game's pieces they are hidden). ATM 0.3.2 drew its terminal with a `ControlPointMeshComponent` on the piece: the
  console's copy of it was plain and visible, and hummed. NBS's props (separate StaticMeshActors, there before the
  copies were made, by the objects' numbering) got no copy, nor did a component added to a piece mid-session. Draw on
  an actor of your own (ATM 0.3.3), and look for children of what you draw (`GetAttachParent()` on every
  `StaticMeshComponent`): that is how the copy was found.
- The engine hangs a `StaticMeshDecalsComponent` (`<component>_MeshDecals_<n>`) on any component showing a mesh that
  has decals: it shows the mesh's `_MD` overlay (`SM_..._MD`, another asset, in no rule), on our components too.
- **NBS Stash Must Flow's Atreides Stash Terminal hums:** one of its props is a StaticMeshActor showing the Atreides
  terminal on its own (plain) mesh component.
- **Never destroy actors found by a broad query.** On 2026-11-30 a cleanup meant for one test actor destroyed every
  StaticMeshActor owning a `ControlPointMeshComponent`: 46 of NBS's display props (hangar racks, barrels, consoles, floor
  plates of 7 pieces). They are display-only and rebuilt at load, so a world reload restored them. Keep the path of what
  you spawn and destroy only that, after checking its class.
- `LoadAsset` returns two values: `c:SetStaticMesh(LoadAsset(p))` passes both ("UFunction expected 1 parameters,
  received 3"). Write `(LoadAsset(p))`.
- **Attach added components yourself.** `actor:AddComponentByClass(cls, false, transform, false)` (no manual attachment:
  meant to hang it on the root) left the component attached to nothing, at the world's origin (live, 2026-11-30, ATM
  0.3.0 on an NBS piece: `GetAttachParent()` null, world location 0, 0, 0). Pass `true`, then
  `c:K2_AttachToComponent(actor:K2_GetRootComponent(), NAME_None, 0, 0, 0, false)` (KeepRelative) and set the relative
  location, as the Storage Sorter's collision boxes do; check `GetAttachParent()` afterwards.

### Inventories and items (researched 2026-11-28 for `StorageSorter`)

- **Placeable rows** (by display name): Chest `GenericContainer_Placeable`, Small Storage Container
  `SpiceSilo_Placeable` (the Elevator's base too, so match exact rows or classes), Storage Container
  `StorageContainer_Placeable`, Medium Storage Container `MediumStorageContainer_Placeable`, Recycler
  `Recycler_Placeable`, `Small/Medium/LargeOreRefinery_Placeable`, `Small/MediumChemicalRefinery_Placeable`,
  `Spice/MediumSpice/LargeSpiceRefinery_Placeable`.
- **Finding storages (live, 2026-11-28):** `FindAllOf` on `BP_ItemContainerBase_C`, `BP_StorageContainer_C`,
  `BP_MediumStorageContainer_C` and `BP_SpiceSiloContainer_C` also returns the Elevator's lifts and consoles
  (subclasses, rows `Elevator_*`). Match the row in `m_BuildingType.Name`. The player's name is in
  `m_PlaceableDisplayCustomName` (`##<row>` if never renamed), and the inventory is
  `m_ContainerInventoryComponent.m_Inventory`. 71 storages within 60 m took 4 ms to list.
- **Items are FGL entities, not objects.**
  - `ItemInventory` has `EntityId` (@56), signals and a few queries, but no item list.
  - The FGL accessors (`*_BlueprintAcessLibrary:FglGet<Component>(WorldContextObject, InEntityId, Out…, ReturnValue)`)
    read an entity's components. `ItemInventoryComponent` (an inventory's content) has no reflected fields, and
    neither do `EntityId` and `PersistenceItemId`, so Lua cannot build or read them.
- **An item's data:** `FglGetGameItemStaticDataComponent` gives `GameItemStaticData`:
  - `Name` (FText, as shown), `TemplateId` @96, `DatabaseId` @112, `ItemTags` @128;
  - `MaxQuantity` @172, `OwnerInventory` @272, `ItemSize` @288.

  The item tables (`/Game/Dune/Systems/Items/BaseItems/DT_BaseItems_*` and `DT_ItemTable*`, row struct
  `BaseItemTableRow`) carry the same `StaticData` per row: 4244 items.
- **Categories are item tags:**
  - `Items.RawResources.{Metal,Fuel,Spice,Support,Misc}`, `Items.RefinedResources.{Metal,Fuel,Spice,Support}`,
    `Items.CraftedResources` (components);
  - `Items.Ammo.*`, `Items.Consumables.{Health,Spice,BuildableSets,Customizations,...}`;
  - `Items.Clothes.{HeavyArmor,ScoutArmor,Stillsuit,Social,Utility}.*`, `Items.Augment.*`, `Items.Schematics.*`;
  - `Items.Holsters.*` (tools, vehicle parts under `Deployables.VehicleBase`).

  Not every item has one.
- **Moving a whole stack (verified live 2026-11-28):** `InventoryCheatManager:InventoryMoveItem(UInt64 item,
  UInt64 targetInventoryEntityId, Int targetIndex)`. It's a console command with a real server-side body, and Lua
  calls it directly (plain parameters).
  - It reads the item's static data, which gives the owner inventory, then the item's index in it. It resolves the
    target from its entity id (checking it is an `ItemInventory`) and runs the game's internal move with details
    "InventoryMoveItem". No access checks.
  - Its object must sit in a `CheatManager` inside the player controller. Its `GetWorld` is `GetOuter()->GetWorld()`,
    and its player lookup for error messages is `GetOuter()->GetOuter()`; with the controller as its direct outer,
    an error would treat the level as a player controller. A plain `/Script/Engine.CheatManager` built with
    `StaticConstructObject(class, pc)` works as that container (never installed or initialised).
  - `targetIndex` -1: the game picks a free slot (like the E key). It never merges into an existing stack, and an
    occupied index is refused (nothing moves).
- **Split, join and move actions (verified live):** `InventoryActionSplitItem`, `...JoinItems` and `...MoveItem`,
  sent with `PlayerActionSystemHandler:ServerPerformAction({ m_ActionMessage = action })`. That's the RPC a
  multiplayer client sends; in single-player it runs at once on the server side.
  - The server validates every field as untrusted input: slots, the items' database ids (from static data @112,
    written with the bridge since `PersistenceItemId` is opaque), and each inventory's checksum. It compares those
    with the uint32 the inventory keeps at **+0x32c** (when its validation flag is on; it is), which changes with
    every change to the content. Reasons (`EInventoryItemAddReason`): Transfer 22, StackMerge 24, StackSplit 25.
  - Join fields: `m_SrcInventory`, `m_DstInventory`, `m_SrcItemIndex`, `m_DstItemIndex`, `m_SrcItemDatabaseId`,
    `m_DstItemDatabaseId`, `m_Quantity`, `m_ItemAddReason`, `m_ItemAddDetails`, two checksums. Split: `m_SrcIndex`,
    `m_DstIndex`, `m_ItemDatabaseId`, `m_Quantity`, `m_NewItemDatabaseId` (left zero), and the rest the same.
  - **Access:** validation also checks that the instigator has access to both inventories ("Instigator lack
    source/destination inventory access"). The check is `0x1445f4960(inventory, player, 0)`, which returns 3 for
    full access and 1 for denied. It asks a delegate stored on the inventory (+0x50) first, then ownership and
    permission.
    - Split and join worked inside the container the user had opened last, even after it was closed. They were
      refused in another container 2 m away, and across containers.
    - `PlaceableActionSubscribeInteracting`, `InventoryCoordinator:ServerRegisterInventory` (it didn't even set
      `m_RegisteredCoordinator`) and `ServerMarkInventoryAsUsed` did not grant access.
    - **Decoded:** `access(inventory, character)` (character, not controller):
      - 3 (full) if the inventory has no owning component or owner actor, or the owner actor's `Role` (+0x1d8) is
        not `ROLE_Authority`. So clients always pass; only the server checks.
      - The delegate at inventory +0x50, if bound, returns 1 or 3.
      - 3 if the character is the owning component's owner: **the player's own inventories** (backpack...).
      - Else 3 only if one of the owner actor's `InteractableBaseComponent` interactions (one flagged to grant
        access) passes the character's `m_PlayerInteractionComponent` (+0x1e98) "can interact now" check
        (`0x144560fe0`). That's the range-and-view test behind the E prompt, so effectively only a container the
        player is using. Otherwise 1 (denied).
    - Move, split, join and distribute-all need 3 on both inventories. `PlaceableActionStorageQuickDeposit`'s
      validation has no access check (it deposits from the player's inventory, merging, via internal routines).
- **Merging without access (verified live): stage in the player's backpack.** To merge stack S into stack E in
  container T: cheat-move E into the backpack, cheat-move S into the backpack, join S onto E there (owner access),
  then cheat-move E back into T. Splits work the same way. The whole round trip took 6 ms; on a failure the items
  stay in the backpack, where the player can see them.
  - Find the backpack exactly: `FindAllOf('ItemInventory')`, the name containing the pawn's name and ending in
    `BackpackInventory.BackpackInventory_Inner`. Its sub-inventories are named `...BackpackInventory_Inner.
    SubInventory_<n>` (200 slots, type 24), and the cheat move will put items there too.
  - The player also owns a `PlayerBankInventory` (500 slots, 30000 volume) with owner access. Unused: something
    stranded there might not be reachable.
- **Better staging (verified live):** the player's `P2pTradingInventory` (10 slots, volume 0 = no limit, owner
  access, unused in single-player) took an 8096 Fuel Cell stack (1619 volume) and allowed split and join. The
  Storage Sorter stages merges there, with the backpack as the fallback. The cheat move does enforce the target's
  volume: a move into a container without room is refused (the stack stays where it was).
- **Moving a placed piece (2026-11-28):** the game keeps the piece's actor (its object number predates the move)
  and its `Actor.EntityId`; only the location changes. Anything keyed by position (the sorter's looks.txt) must
  follow it. Moves (and the build menu) leave copies of the piece's class behind: one hidden at (0, 0, -5000), and
  others visible at (0, 0, 0). All have `EntityId` 0 and no totem, while a placed piece has both.
- **The volume check (corrected 2026-11-29):** the cheat move refuses what doesn't fit by double-precision arithmetic
  on the float sizes: 3042 Fuel Cells (ItemSize 0.2 = 0.2000000030; 608.4000091) into a container with 608.4 free
  (3391.6000088 used of 4000) were refused; 3041 fit. An earlier note here claimed single precision from a 20000
  Plastone stack sitting in a 4000 container: the player had put it there, which proves nothing about the check.
- **The Recycler** (`Recycler_Placeable`, `BP_Recycler_C`) has no `m_OutcomeInventoryComponent`: its one inventory,
  `m_ContainerInventoryComponent` (25 slots, 300 volume), is its output. It has no input inventory (what it recycles
  comes from the player's inventory), and it gives out more than components (the user, 2026-11-29).
- **Recycling from Lua (live, 2026-11-29, for the Trash Bin):** `PlaceableActionRecycleItem` (own fields
  `m_ItemDatabaseId` (PersistenceItemId, written with the bridge) and `m_Quantity`; `m_Placeable` = the Recycler,
  `m_Instigator` = the player controller), sent with `PlayerActionSystemHandler:ServerPerformAction` like the join and
  split. It is the window's Recycle / Recycle Stack.
  - It recycles **only from the backpack** (`BackpackInventory_Inner`): with the stack in a storage or in the
    trading inventory it was refused.
  - It works **only with the player near the Recycler**, actor to actor: 3.5, 4.3 (looking at another chest) and 7.1 m
    worked; 12.2, 14.2, 25 and 44 m were refused. These made no difference: raising every interaction distance for the
    one call (the player's `m_PlayerInteractionComponent`: `m_InteractionMaximumDistance` 500, `m_SweepInteractionDistance`
    1000, `m_DiegeticMaximumDistance` 2500, `m_InteractionRadius` 20; the Recycler's `InteractableBaseComponent`:
    `m_MaxInteractionDistance` 200, `m_SphereRadius` 120, `m_InteractionDistanceScaler` 1), marking the Recycler
    non-authority for the call (the access check's shortcut), `m_bForceDebugActionsCheat`, or the character as
    instigator.
  - It doesn't answer (nothing in either log). The outputs are in the Recycler's output within a second: one Radiation
    Shielded Latticing made 3 Plasteel Composite Armor Plating, 4 Spice-infused Plastanium Dust and 3 Ballistic Weave
    Fabric. `m_RecyclingDurationInSec` is 5. Whether a second request right after is accepted is unknown (bin.lua
    treats a refusal within that time as "busy").
  - `IsPlaceableOn()` tells whether a piece is switched on. No reflected power-supply flag was found.
- **Generators, wind turbines, windtraps (live 2026-12-06, for the Storage Sorter's refills):** all
  `FuelPoweredPlaceable` (rows `WindTurbineOmnidirectional_Placeable`, `WindTurbineDirectional_Placeable`,
  `Windtrap_Placeable`, `LargeWindtrap_Placeable`, `Generator_Placeable`, `SpiceGenerator_Placeable`, in
  `DT_PlaceableData_Functional`; `IsotopeGenerator_Placeable` in the PolarCap table, 5 slots / 100 volume, fuel
  `IsotopeFuel` (0.27); `SuperCooler_Placeable`, the Industrial Cooling System, `BP_SuperCooler_Placeable_C` (a
  `SuperCoolerPlaceable`, itself a `FuelPoweredPlaceable`), 5 slots / 25 volume, fuel `ProcessedIce` (0.001)). Both
  classes' defaults name their own rows (read after `LoadAsset('<pkg>.<BP name>')`). Their fuel is in
  `m_ContainerInventoryComponent.m_Inventory`, a plain 5-slot inventory: 100 volume on a Directional Wind Turbine (499
  Industrial-grade Lubricant fill it: 500 x 0.2000000030 is over 100), 25 on a Large Windtrap (5 filters of 5). The
  cheat move and the staging split/join work on it as on a chest, and the machine's own
  `OnNonCircuitGeneratorItemAdded`/`Removed` fire for those moves. `m_SupportedFuelTypes` (a TSet) read empty through
  UE4SS; `m_Replicator` has no reflected fields. `G.freeVolume`'s tracker read returns nil for these inventories.
  Templates: `WindTurbineLubricant1`/`2` (Low-grade/Industrial-grade Lubricant), `WindTrapFilter1`-`4` (Makeshift,
  Standard, Particulate, Advanced Particulate; size 5), `Oil` (Fuel Cell), `SpicedFuelCell`. Also there, unused:
  `PlaceableActionFuelPoweredPlaceableAddFromBackpack` (`m_SpecificFuelId`) and `PlaceableActionTotemRefuelGenerators`.
- **Deathstills (live 2026-12-06):** `DeathstillPlaceable` (`BP_Deathstill_C`; rows `Deathstill_Placeable`,
  `Fremen_Deathstill_Placeable`) has no inventory: `m_bIsCorpseDeposited` (one corpse at a time), `m_DeathstillState`,
  `m_TotalConversionTimeInSeconds` 3000, `m_ConversionYield` 45000. The item `Corpse` (size 75, max stack 1) sits in
  storage like any item. `PlaceableActionDepositCorpse` has no fields of its own (`m_Placeable`, `m_Instigator`): with a
  corpse in the backpack it did nothing from 33-50 m (no log line), and took the corpse at once from 3 m (Storage
  Sorter 1.1.0, 2026-12-06: two deposits the moment the user walked up): handled when sent, within reach only, like
  the Recycler's request. The exact reach is unknown. **From anywhere:** the character teleported 2 m from the
  deathstill (`K2_SetActorLocation(spot, false, {}, true)`), the request sent, and teleported back in the same call:
  taken from 79 m, the character back within 0.0 cm (Storage Sorter `game.withPlayerNear`). Untried on the Recycler.
  **`m_DeathstillState` is `EDeathstillState`:** Inactive 0, Paused_NoPower 1, Paused_WaterStorageFull 2, Processing 3
  (read by name with `UEnum:ForEachName`; the enum object is `/Script/DuneSandbox.EDeathstillState`). With the base's
  water storage full a deathstill reads state 2, `m_bIsCorpseDeposited` false, `m_ActiveConversionTimeInSeconds` 0 (so
  it looks idle), and the game refuses every corpse; the state clears once water is used (the 4 deposits of 2026-12-06
  23:03 came 8 minutes after the first refusals). Storage Sorter 1.3.1 skips such a deathstill. Not verified: which
  states beyond 2 refuse (Paused_NoPower on an empty one).
- **Scrap:** the 12 recyclable scraps carry `Items.Recyclables.1`-`12` (Salvaged Plastic, Chromium Scraps, Scrap
  Specialty Kit `RecyclableComponents1`, Machinery `2`, Military Cache `3`, Textile Shipment `4`, Service Parts `5`,
  Scrap Iron, Steel, Aluminum, Duraluminum, Plastanium).
- **A piece in use: `m_PlayersInteracting`** (DunePlaceableBase, int8) went 0 -> 1 when the user opened a Medium Storage
  Container and back to 0 when they closed it (live 2026-11-29).
- **A storage's size comes from its placeable row:** `CDT_PlaceableData` `m_InventoryMaxItemCount` and
  `m_InventoryMaxItemVolume` (Small Storage Container 10 / 250, Chest 20 / 750, Medium Storage Container 100 / 4000,
  Recycler 25 / 300, live with WPS_Inventory; the Medium's class default reads 75 / 3500). Also there:
  `m_bCanConnectToInventoryCircuit` (the base's shared storage that crafting draws from). NBS can't set the inventory
  part: native.log says `ContainerInventory.m_InitialMaxItemCount not set` (the Storage Sorter tried, 0.1-0.4).
- **Prompt lists:** a placed Small Storage Container, Storage Container, Medium Storage Container and Chest each offer Use (E),
  `BP_StoragePlaceableQuickDepositInteraction_C` (Quick Deposit, F tap) and Manage (hold F), live 2026-12-10 (see "Quick Deposit"
  below). Only the hidden build-menu copies of the classes (at the world origin) list Use and Manage alone: an older note here took
  that for the placed Small Storage Container, which was wrong.
- **Other mods put items in a base's storages:** NBS's Stash Must Flow ("only plain storage chests of the base") and
  vehicle pads (unloading into the base's chests). A Radiation Shielded Latticing turned up in the Storage Sorter's
  hidden storage (2026-11-29), which nobody could open. So a piece built on a storage base may receive items it never
  asked for.
- **Stack limits change minutes after loading:** right after a load, `FglGetItemStackAndDurabilityComponent` gives the
  game's default limits, and the game enforces them: it refused joining 35 Aluminum Ingots onto 1341 (and Fuel Cells
  5959 onto 8500) 30 s after loading. A few minutes later WPS Stacks raises them (2147483647) and the same merges
  work. Stacks bigger than the default, made in an earlier session, don't prove the limit wrong.
- **Blood purifiers (found 2026-11-29, for `BloodTanks`):** `BloodWaterExtractorPlaceable` (rows
  `BloodWaterExtractor_Placeable`, Blood Purifier, and `BloodWaterExtractionAdvanced_Placeable`, Improved; class
  `/Game/Dune/Systems/Building/Pieces/BP_BloodWaterExtractor_Advanced`) keeps its blood in `m_CurrentAmount` (float,
  ml) up to `m_Capacity` (int, a class default: 24000 on the Improved). Rate and efficiency come from
  `/Game/Dune/Systems/Building/Data/PlaceableData/DT_PlaceableBlood_Settings`, one row per placeable row (5 / 0.2 and
  8 / 0.4; the Deathstills have 0 / 0 and corpse settings). Water goes to the base's water circuit.
  - **Setting `m_CurrentAmount` from Lua works, once the purifier runs:** 200 ml set on one that was then switched on
    was processed (it stalls while the base's water is full, with `m_ProcessingIsRunning` true). But a purifier given
    blood that way while on stays idle (`m_ProcessingIsRunning` false): the game starts processing only on its own
    events (a deposit, switching it on). **Calling its native `TurnedOnStateChanged(false)` starts it** (nine idle,
    full purifiers started at once, 2026-11-29). Setting `m_ProcessingIsRunning` true does nothing, and
    `PlaceableActionTogglePlaceablePower` (the switch; it only names the piece) is refused when sent from Lua. `FindAllOf('BloodWaterExtractorPlaceable')` returns the Blueprint subclasses too,
    including a hidden copy at (0, 0, -5000) with no entity: filter on `EntityId` and the totem.
  - The window (`PlaceableBloodWaterExtractorWidget`) has `DepositBlood()` and `DepositAllBlood()`; they send
    `PlaceableActionTransferBloodPlaceablePlayer` (`m_Placeable`, `m_DepositAll`) through the action handler.
  - The actor's `m_InteractionsComponent` and `m_InteractionComponents` read null on the server copy.
- **Showing text on screen (found 2026-11-29): Communinet messages.** The storm warnings are rows of
  `/Game/Dune/Systems/Communinet/Datatables/DT_CommuninetMessages` (`CommuninetMessageRowBase`: `m_Channel`,
  `m_Text` with `{0}` arguments, title, priority, icon, audio) on the WeatherChannel: `SandstormSpawnedWarning`,
  `SandstormBuiltUpWarning` ("Sandstorm due in sector in {0} minutes"), the Coriolis warnings.
  - `CommuninetComponent` (on the player's `DunePlayerState`) `ClientCommuninetMessage(MessageId, Channel,
    SenderUniqueId, MessageTimestamp, ActionData, MessageArgs)` called from Lua shows a message at once:
    `comm:ClientCommuninetMessage({ Name = FName('DACNotification') }, { Name = FName('WeatherChannel') }, {},
    os.time(), {}, { text })`. `DACNotification` (and `Checkpoint_2`) have the text `{0}`, so any text shows, line
    breaks included. The look is the Communinet overlay; the template or channel didn't change it (the user compared).
  - Showed nothing from Lua in single-player: `ServiceMessageComponent:ClientGenericNotification` (server
    announcements), `DunePlayerController:ClientHUDShowNotificationInMenu`, notifications appended to
    `HUDNotificationSubsystem` / `ServiceMessageNotificationSubsystem` queues (they stay queued: the native add does the
    rest), and chat (`TextChatUtils:SendErrorTextMessage`; chat is off in single-player). The user was in the build
    menu during some of these, so they aren't conclusively dead.
  - Toasts (`ToastNotificationSettingsData` `/Game/Dune/GUI/Data/ToastNotificationData/ToastNotificationsDataSettings`,
    42 types: Location Discovered, Level Up, contracts...) have no storm type.
- **The categories the game shows (found 2026-11-28):** `ItemCategoryData` data assets under
  `/Game/Dune/GUI/Data/ItemCategories/Categories` (186 loaded), each a `DisplayName` (text), an `ItemFilter`
  (`FGameplayTagQuery`) and `SubCategories`. `ItemCategoryTree` assets arrange them: `DA_ExchangeCategoryTree` (the
  Exchange: Garments, Weapons, Vehicles, Utility, Augmentations, Misc) and the fabricators' trees
  (`DA_WeaponsCategoryTree`, `DA_AdvWearablesCategoryTree`, ...: Sidearms, Light Armor..., the names in item
  tooltips such as "GARMENTS - LIGHT ARMOR"). `FindAllOf('ItemCategoryTree')` lists them.
  - Read a query from `TagDictionary` (the tags) and `QueryTokenStream` (bytes): version, has-root, then an
    expression: type (1 ANY tags, 2 ALL tags, 3 NONE tags, 4 ANY expr, 5 ALL expr, 6 NO expr), a count, then tag
    indices or sub-expressions. `AutoDescription` is empty at runtime.
  - Notable: Sidearms = Light.Pistol, Heavy.Pistol (disruptors) and Light.SMG; Scatterguns include the Drillshot
    (Heavy.Shotgun); One Man Groundcar includes the Treadwheel; Utility Tools include Welding Wire (Ammo.Repair); the
    game's Consumables include RefinedResources.Fuel; its "Spice" is spiced food and drink only.
  - Item static data has no category field (`ShortDesc` is a description, `Location` where it's found). About a
    hundred schematics are named exactly like a real item ("Sandbike", "Suspensor Belt", "Radiation Suit"); some have
    no `Items.Schematics` tag, but their `ShortDesc` starts with "Schematic".
- **Item categories are the game's tags:** `Fuel Cell` is `Items.RawResources.Fuel` (a raw resource, read live
  2026-11-28); `Titanium Ore` is `Items.RawResources.Metal`. Tags outside `Items.` (`LootTier.6`) are no categories.
- **NBS item bases:** `Choam_SideTable_Placeable` actors have only a scene and a mesh component: no
  `InteractableBaseComponent`, so no prompt, no name on look, no Manage. `SpiceSilo_Placeable` (with
  `[part.ContainerInventory]` set to 0 slots and its prompt list set to Manage only) gives a named, manageable piece.
- **Characters as display pieces (2026-11-28):** the game builds most humans at runtime (Mutable), but the asset
  registry holds ~500 finished skeletal meshes: `/Game/Dune/Characters/BakedCOIs/{NamedNPCs,CivilianNPCs,CombatNPCs}`
  and `/Game/Dune/NPCs/StaticCivilian/MutableInstances` (2,423 skeletal meshes in all, beside 24,000 static ones).
  - They use `SKEL_SK_Mannequin_Skeleton_Update`, and so do standing idles such as
    `/Game/Dune/Animations/Humans/Common/NPC/Dialog/Body/A_Human_NpcDialogue_Confident_Idle`.
  - Shown with a spawned `SkeletalMeshActor`: `SetSkeletalMeshAsset(mesh)`, then `PlayAnimation(idle, true)` when
    `mesh.Skeleton` is the idle's `Skeleton`. `mesh:GetBounds()` works (feet at z 0). At a piece's own yaw the
    character faces the way the Storage Sorter's container front faces (a -90 guess stood 90 degrees off).
  - **Correction (2026-12-01):** a plain `BP_SpiceSiloContainer_C` (the Small Storage Container) *does* have a
    `SkeletalMeshComponent` (class `SkeletalMeshComponentBudgeted`, mesh `SK_Env_Prop_Neut_Crate_Spice_01`, the
    animated crate body) beside `SM_Base`. It is not a reflected property of the actor: get it with
    `K2_GetComponentsByClass(SkeletalMeshComponent)`. A model swap on `SM_Base` alone leaves the crate showing inside
    the new model; hide it (`SetVisibility(false, true)`, `SetCollisionEnabled(0)`), as the NBS items did with
    `[part.SkeletalMeshComponent]`. The earlier note here ("no SkeletalMeshComponent") was wrong. The sorter shows
    its character as a separate display-only actor and hides `SM_Base`.
  - `SM_VAT_ArenaCrowd_01..16` (`/Game/Dune/NPCs/VATCrowd`) are static meshes animated by their material
    (`M_VAT_Crowd_Base`, bone-animation textures, "BoneWeightsRowsPerFrame"), normally driven by the arena's crowd
    system.
- **Producer outputs:** a refinery's or recycler's output is `m_OutcomeInventoryComponent.m_Inventory` (the same
  object as `m_ItemCraftingComponent.m_OutcomeInventory`).
- **Base membership:** every placeable of a base (NBS pieces too) has the same `m_TotemOwnerEntityId.m_Id`.
  `FindAllOf('DunePlaceableBase')` gave 207 placeables in 3 ms.
- **Display names:** 21 item tables load with `RowStruct` `BaseItemTableRow`, and
  `dt:FindRow(template).StaticData.Name:ToString()` gives the display name.
  - In single-player the UI creates no inventory actions (it calls the inventory code directly), so a UI action
    cannot be copied. Near a chest the game creates `PlaceableActionStorageQuickDeposit` actions all the time.
- **More item facts:**
  - The item list @448 is indexed by slot: 0 = an empty slot, and trailing empty slots are trimmed.
  - The stack count is the unreflected int at `GameItemStaticData` +492 (matched four stacks exactly). Under
    WPS_Stacks' "maximum" the stack limit reads 2147483647, and `MaxQuantity` reads -1.
  - Item entity ids last one session (their top 32 bits change on restart). An inventory's entity id and an item's
    database id persist.
- **The item list (layout fact from WPS_Framework's `profile.lua`, verified live):** `ItemInventory` keeps
  its items as a `TArray<int64>` of item entity ids, one entry per slot (0 = empty), at the offset of `m_VolumeTracker`
  minus 144.
  - WPS reads it only once `IsInitialContentReceived()` is true.
  - The inventory's volume: `InventoryVolumeTracker` max @56, used @60 (floats).
  - Item ids are 8 bytes. An inventory's own `EntityId` (@56) reads like `b0d100008617f77d`: a 32-bit counter, then a
    32-bit value shared by pieces built in the same session.
  - **Item ids last one world.** They are handed out at load, counting up from the same number, in load order (one
    storage's items read -8402732669967126534 ... -521 in a row), so after a reload in the same session (main menu,
    Continue) a remembered id names another item. Live 2026-11-29: StorageSorter 0.4.1 cached id -> item, the user
    reloaded, and it read armor as weapons and ammo as armor and moved them there; its splits and joins, given the
    old items' database ids, were all refused. Actor names change too (`BP_DunePlayerCharacter_C_<n>` was different
    after each load), so paths don't carry over either. A placed piece's `EntityId` and its base's totem id do
    persist (across reloads and restarts: BloodTanks' `converted.txt` kept its one totem).
- **Look the FGL accessors up when a map has loaded, not while the mods load** (a reporter's log, 2026-12-22, the Microsoft Store game): at one
  start the lookup of the libraries (`Default__*_BlueprintAcessLibrary`, their functions and layouts) failed while the mods loaded, and passed
  69 s later in the same run (Portals) and at the next start of the same game file. Hooks on `/Script/DuneSandbox` functions registered fine at
  that same moment. Which object was missing was not logged; the default objects are the likely ones (the engine makes them last).
- **Calling the FGL item accessors (read from the game's code, 2026-11-28):**
  - Each `FglGet<X>Component(WorldContextObject, InEntityId, Out)` follows one pattern:
    `GEngine->GetWorldFromContextObject(ctx, ReturnNull)`, then the world's registry, a scoped access, a `Has(entity)`
    (vtable +0xa0), a `Get` (+0xf8), a copy into `Out`, and the end of the scope.
    Return enum: 0 = found, 1 = no world or no component. `EntityId` is `/Script/CoreUObject.EntityId` (`m_Id`,
    uint64), so an item id from the inventory array is passed as is.
  - `GameItemStaticDataComponent_BlueprintWrapper` (512 bytes) is `{ GameItemStaticData (504 bytes); pointer @504 }`.
    After the implementation, the **thunk copies `Out` to that pointer**. Its own callers point it at `Out` itself
    (the thunk sets `[temp + 0x1f8] = &temp`). A zero-filled block leaves it null, and the copy writes to address 0,
    which made the game fault twice. Set it to the output's own address (bridge 3 has pointer patches for this).
  - `ItemStackAndDurabilityComponent_BlueprintWrapper` (80 bytes) is a `TStatGroupData<FItemStackAndDurabilityStats>`:
    a TArray of 24-byte modifiers (each owns a pointer) @0x08, an FNV-1a hash of the type name @0x18, base stats
    @0x20 and current stats @0x30, then the reflected copy @0x40 (= current). The stats are MaxStackSize and the
    durabilities: the stack *limit*, not the count. The implementation only assigns into `Out`.
  - `ItemInventoryComponent` is 4 bytes: a refcounted pool handle (20-bit index). Don't copy it into a block that is
    never destroyed.
  - Finding a native: a UFunction's name string has three references in the exe. The `.rdata` table pairs
    `{ name, exec thunk }` (`FNameNativePtrPair`), and the other pairs `{ Z_Construct function, name }`. The thunk calls
    the implementation with (context, id, out address).
- `InventoryCoordinator:ServerRegisterInventory` gives no `ClientReplyInventoryItems` in single-player. The client and
  server share the data.
- **NBS licence:** NBS mods (NBS Core, Bene Gasoline's pads, The Stash Must Flow) move items too, but AI tools may not
  read NBS code to re-create it. Work only from the game's own reflection.

### Specialized storages of Ice and Blood (read 2026-12-07, for `StorageSorter` 1.4.0)

- **The six storages** are ordinary placeables (`DunePlaceableBase`, `m_ContainerInventoryComponent.m_Inventory`, 150
  slots), so the sorter finds them by row like the chests: `AmmoContainer_Placeable` (Ammunition Chest, volume 5000),
  `MedicalContainer_Placeable` (Medical Storage Bin, 6000), `OreContainer_Placeable` (Mineral Vault, 24000),
  `ComponentsContainer_Placeable` (Salvage Locker, 7500), `SandContainer_Placeable` (Sand Silo, 7500),
  `SchematicContainer_Placeable` (Schematic Archive, volume 150). The Rapid Refinery is `FastRefinery_Placeable`
  (`BP_FastRefinery_C`), its output `m_OutcomeInventoryComponent` like the other refineries (the Ice Refinery is
  `IceRefinery_Placeable`, an output since 1.4.1; its output inventory has NOT been read yet: the sorter takes
  `m_OutcomeInventoryComponent` and leaves the machine alone if there is none, since only the Recycler's container is
  its output). `m_InitialInventoryType` reads 4 for every placed storage, chests included:
  the type doesn't tell the specialized ones apart.
- **What each takes is data, not a property:** `/Game/Dune/Systems/Items/DT_ItemTableContainerItems` (row struct
  `ContainerItemTableRow` > `ContainerItemStats`), one row per placeable, keyed by the row name above (the key is
  `PlaceableBase.m_BuildingType.Name`, actor +0x5a0). A row has `AllowedItems` (a set of structs with a `Name`: item
  templates), `AllowedTags` (`FGameplayTagContainer`) and `bInvertListLogic` (false in all six). Through UE4SS Lua:
  `dt:FindRow(row).ContainerItemStats`; `AllowedItems:ForEach(function(elem) elem:get().Name:ToString() end)` (a set: the
  callback gets the element first), `AllowedTags.GameplayTags:ForEach(function(i, t) t:get().TagName:ToString() end)`.
- **The test** is the function at RVA 0x46930d0 (build of 2026-12-07; no row for the building = takes everything):
  the item's template is in `AllowedItems`, or any tag of the item's container (its tags and their parents) equals an
  allowed tag, XOR `bInvertListLogic`. An item with the tag `Items.Ammo.Light` is taken by `Items.Ammo` (the parents are
  tested too); `Items.Consumables` is not taken by `Items.Consumables.Health`. It goes by tags only: the description is
  never looked at. Called from `UItemInventory::SpawnItem`/`SpawnAndDistributeItem` (log: "Item %s not allowed in inventory
  %s") and from callers near `UGameItemUtils::CanItemMoveTo` (RVA 0x471c140); whether the cheat `InventoryMoveItem` goes
  through it is NOT verified.
- **The rules** (live, 2026-12-07; item counts by distinct template in the item tables): Ammunition Chest: templates
  `WeldingMaterial`, `SurveyProbe_1`, tag `Items.Ammo` (7 items: Heavy/Light Darts, Incendiary Gel, Missile, Rocket, Survey
  Probe, Welding Wire). Medical Storage Bin: `AntiRadiationPill`, `B1C4_ThermalNeutralizer`, `B1C4_Unique_Consumable`,
  `B1C4_Unique_Consumable_T2`, `Halloween_Consumable`, `HeatConsumable`, tag `Items.Consumables.Health` (10 items,
  9 names: Healkit, Mk2, Mk4, Mk6, Iodine Pill, Potent Thermo-cap, Thermo-cap twice, Thermal Stabilizer, Vial of Pestilent Mien). Mineral Vault: `AluminiumBar`,
  `Basalt`, `ChromiumIngot`, `CobaltBar`, `CopperBar`, `Deuterium`, `DuraluminumRod`, `ErythriteCrystal`, `IronBar`,
  `Silicone`, `SteelBar`, `Stone`, `T6RefinedResourceA`, `T6RefinedResourceB`, `T6ResourceB`, tag
  `Items.RawResources.Metal` (29 items). Salvage Locker: tags `Items.CraftedResources` and `Loot.Component` (77 items,
  the components, the Spice-infused dusts, the Schematic Patterns and the scrap kits `RecyclableComponents1-5`). Sand Silo:
  `SpiceSand`, `SpiceResidue`, `FlourSand`, `MelangeSpice`, no tags. Schematic Archive: tag `Items.Schematics` (639 items;
  38 real items the sorter's category calls schematics by description, such as `HealthPackSchematic` "Healkit", carry no
  schematic tag and are not taken). No item is taken by two of them. Of the user's scrap list, the metal scraps
  (`ScrapIron`, ...) go to the Mineral Vault and `RecyclableComponents1-5` to the Salvage Locker; no generator fuel and no
  corpse is taken by any.
- **Checks:** `tools/specialized_live_check.lua` (read-only, through DevBridge) loads the repository's modules and checks
  the rules, the storages found, the stacks' tags against the item tables', and a dry-run plan. It also writes the
  names each storage takes, in full, to `StorageSorter/research/specialized_items.txt` (766 items; the Salvage Locker's
  77 and the Schematic Archive's 639 are too long for this page). Run on 2026-12-07 in a base with all six storages
  (empty) and a Rapid Refinery: the rules read, the tags of 115 stacks equal the item tables', no item is taken by two
  storages, and the plan makes 86 moves (the Rapid Refinery's Chromium Ingot to the Mineral Vault among them).
- **Open:** no item has been moved into one of them yet (all six were empty, and the probes were read-only). Whether the
  cheat move refuses an item the storage doesn't take is not known (the sorter never asks for one). If it refuses the
  ones the rule says it takes, the log shows `FAILED, ...` lines naming the storage: each refused pair is remembered
  for 5 minutes (the empty storage's content doesn't change) and a round stops after 3 refusals, so sorting slows
  down for as long as that goes on. Whether the world's `InventoryVolumeMultiplier` (10 on the user's world) applies to
  these storages' windows as it does to chests is not known either: the sorter counts their nominal volume and moves
  into them without raising their limit (`volumes()` in game.lua leaves them out), so it can under-fill, never over-fill.

### A C++ mod giving Lua native functions (written in `StorageSorter/native`, 2026-11-28; now `WiseCore/native` and `DragBuild/native`)

- **Where the helper lives (2026-12-12):** the bridge (`NativeRead`, `NativeWrite`, `NativeCall`, `NativeName`, `NativeSize`, `NativeRealloc`)
  is registered only into the Lua states of the mods its allowlist names. It was written in the Storage Sorter (`StorageSorter/native`, the
  rest of this section); since 2026-12-11 the same code sits in WiseCore (`WiseCore/native/bridge.hpp`, included by `core.cpp`) with
  `bridge::AllowedMods = { Portals, StorageSorter, DevBridge }`, and on 2026-12-12 the Storage Sorter dropped its own DLL, so it is a plain
  Lua mod that requires WiseCore. One DLL serves any number of mods: it registers into each mod's own Lua state. DragBuild does not
  require WiseCore and keeps its own copy (`DragBuild/native/bridge.cpp`, allowlist DragBuild); the two copies must be changed together.
  (While both DLLs named the Storage Sorter, the second registration replaced the first: `Lua::register_function` is `lua_pushcclosure` +
  `lua_setglobal`, LuaMadeSimple.cpp, and both were the same code.)
- **Hybrid mods:** a folder can hold both `dlls/main.dll` and `Scripts/main.lua`; its `mod.json` says
  `"type": "native"` (WPS_Framework does the same). UE4SS starts C++ mods before Lua mods.
- **Registering functions:** for every Lua mod that starts, UE4SS calls each C++ mod's
  `on_lua_start(modName, lua, mainLua, asyncLua, hookLua)` (and the `std::vector<Lua*>` form) before that mod's
  `main.lua` runs.
  - `Lua::register_function(name, int(*)(const Lua&))` makes a global there.
  - `get_integer()`/`get_string()` read and remove argument 1, so successive calls read arguments in order.
    `get_string` stops at a zero byte, so pass binary data as hex.
  - `get_stack_size()` counts the remaining arguments (a missing one is "none", not nil).
  - `set_string(ptr, len)` returns binary data.
  - All are `RC::LuaMadeSimple` exports of `UE4SS.dll`. Their public, MIT headers are in `~/Git/ue4ss-probe/ue4ss/deps/first/LuaMadeSimple`.
- **Engine calls from C++:** use only these UE4SS exports: `UObject::ProcessEvent(UFunction*, void*)`,
  `UFunction::GetParmsSize()`, `UStruct::GetStructureSize()` (member reads) and `FName::ToString()`.
  - Build the parameter block the way UE4SS's own Lua does (`LuaUObject.cpp`): a zero-filled buffer, inputs written
    at their reflected offsets, no struct constructors. Zero is a valid empty TArray/FString, and the game's
    assignment into a zeroed FText or TArray output is safe. The memory an output owns (array data, text) leaks,
    because nothing destroys it.
  - Give every input, with exactly its reflected size. UE4SS's Lua has no size or flag getters, but the FProperty
    members are known: ArrayDim @0x38, ElementSize @0x3C, PropertyFlags @0x40, Offset_Internal @0x4C (UE4SS.log at
    start-up). Read them with the bridge and cross-check `Offset_Internal` against `GetOffset_Internal()`.
    `shared/native.lua` (WiseCore carries it) does this. Inputs: `CPF_Parm`, not `CPF_ReturnParm`, and not `CPF_OutParm`
    unless `CPF_ConstParm` (const references are out parameters too).
  - Some outputs hold a pointer to themselves that the game's callers set up (see "Calling the FGL item accessors").
    Read the thunk before calling an accessor whose output has unreflected bytes.
- **Never call UE4SS's virtual-function wrappers for UField, UStruct or any class the ini doesn't list.**
  - `Runtime/ue4ss/VTableLayout.ini` (WPS's) has only `[UObjectBase]`, `[UObjectBaseUtility]`, `[UObject]` (89
    slots, more than stock) and `[UEngine]`. UE4SS fills every other class's slots from stock defaults (UVTD's
    "emplace if missing"). Dune's longer UObject table shifts all of them, so a stock slot is another function.
  - `UStruct::InitializeStruct`/`DestroyStruct` are such virtuals. Storage Sorter 0.0.1 called `InitializeStruct` on
    a UFunction before `ProcessEvent` (2026-11-28, 15:09 local). Whatever that slot really was, it damaged the
    function. `ProcessEvent` then faulted, and SEH caught it.
  - 40 s later DevBridge listed that function's parameters, and the game died inside UE4SS:
    `FFieldClassVariant::GetClassCastFlags` read 0xffffffffffffffff. `tools/crashstack.py` names such frames.
- **Guard every game memory access and call** with `__try/__except` in small functions with no C++ objects. A bad
  address then returns nil to Lua instead of killing the game at once.
  - **Never `memcpy` inside the `__try` under Proton.** A fault inside the C runtime's `memcpy` (or an inlined copy)
    is not caught there. The game died on a `NativeRead` of address 0x50 (2026-11-28 19:12; stack: VCRUNTIME140
    `memcpy` ← `main.dll`).
  - `WiseCore/native/guarded.hpp` (and DragBuild's copy) does it properly: it checks every page with `VirtualQuery` first, then
    copies with its own `noinline` volatile loop. `guarded_test.cpp` proves it under the game's GE-Proton Wine, and
    a `memcpy` mutant fails that test. Faults inside game code (which has unwind tables) were caught fine. But a fault inside game code can leave the
  game broken (a lock held, half-done work, a damaged object), so the bridge refuses every call after the first
  fault until the game restarts. Only call the game with values it gave out itself.
- `WiseCore/build.sh` and `DragBuild/build.sh` build it and check that every UE4SS symbol the DLL imports is in `UE4SS.dll`'s export
  table.

### The save file (read 2026-12-01, game build 26983797)

- **Where:** `<pfx>/drive_c/users/steamuser/AppData/Local/DuneSandbox/Saved/Cloud/PlayerClientStorage/FLS_retail/<steam id>/game.db`
  (`autosave/0-9.bak` are older ones, one every 5.4 min, so about the last 54 minutes). `game_prepatch.db` beside it
  is **not** a backup: it is rewritten with every save, the same content as `game.db` (2026-12-04, build 27097626).
- **Format:** a 4-byte version (1), the 4-byte uncompressed size, then one zlib stream of a **SQLite 3 database**.
  Read it offline: `zlib.decompress(raw[8:])` into a file, open with `sqlite3`, read-only. Never write the live
  file while the game runs.
- **A placed piece** is a row of `actors` (`class` = the full class path, `map`, location, rotation quaternion,
  `properties` = a binary blob that starts with the class's short name, then saved fields such as
  `m_CurrentSwatchCustomization`, `DamageableActorComponent.m_CurrentMaxHealth`), plus a row of `placeables` with the
  same id (`building_type` = its `CDT_PlaceableData` row name, `owner_entity_id` = the base's totem entity, `health`,
  `is_hologram`). Its FGL entities (`Actor`, `ContainerInventory`...) are in `actor_fgl_entities` / `fgl_entities`.
- **NBS pieces** are saved like any other: `class = /NBS/Buildables/BP_ATM.BP_ATM_C`, `building_type = ATM`. The
  class path is why a world with NBS pieces can't load without NBS Core: the game loads each piece by that path. The
  user's world (2026-12-01) holds 32 of ours: 10 Blood Tanks, 9 Training Dummies, 8 call consoles, 2 lifts, an ATM, a
  Storage Sorter, a Trash Bin (plus 13 others: SpiceVendor's 10 vendors, NBS's drill, taxi and stash terminal).
- Other tables worth knowing: `building_instances` (walls, floors: `building_type` per instance),
  `building_progression_learned_building_sets` and `building_progression_new_buildable_pieces` (what the player has
  unlocked), `building_favorites`, `inventories` / `items` (`template_id`, `stack_size`, `position_index`).

### Building data tables from JSON (checked 2026-12-01 in the exe, build 26983797)

- The engine's DataTable **JSON importer** is compiled into the shipping exe: its messages are there as UTF-16
  strings ("Failed to parse the JSON data. Error: %s", "Row '%d' is not a valid JSON object.", "Duplicate row name
  '%s'.", "No RowStruct specified.", "Missing RowStruct while loading DataTable '%s'!"). It is not reflected (no
  UFunction): finding it means a string cross-reference to the function that uses it, as for the FGL accessors.
  A row built by it is constructed by the engine (struct defaults, arrays, strings): no hand-made memory layout.
- `KismetRenderingLibrary:ImportFileAsTexture2D` (reflected) is in the exe: a PNG on disk can become a texture at
  run time. `ParentTables` (the composite tables' list of source tables) is a reflected name too; whether the game's
  `CDT_*` tables are `CompositeDataTable`s is still to check live.

### The build tables (live 2026-12-01, build 26983797, for WiseCore)

- `CDT_PlaceableData`, `CDT_BuildableGroupData`, `CDT_BuildingData`, `CDT_InputContexts` are **CompositeDataTables**:
  `ParentTables` (@0xd0, `OldParentTables` @0xe0) lists plain `DataTable`s (and composites) whose rows they merge.
  `CDT_PlaceableData` = `CDT_PlaceableData_Functional` (`DT_PlaceableData_Functional`, `_PolarCap`, `_1510`) +
  `DT_PlaceableData_Vehicle` + `DT_PlaceableData_Decoration`; 1123 rows. `BuildingSubsystem.m_PlaceableDataTable` is
  this composite. DataTable and CompositeDataTable have no reflected functions.
- Row structs: `PlaceableDataRowBase` < `BuildableDataRowBase` < `TableRowBase` (`m_Placeable` soft class @704,
  `m_PlaceableBoxesData` @608, `m_InventoryMaxItemCount` @1144; base: `m_BuildableGroupType` @16, `m_BuildableFaction`
  @36, `m_DisplayName` @216, `m_BuildableIcon` soft object @240, `m_bShowInList` @208). `BuildableGroupDataRowBase`:
  `m_BuildableTierData` map @16.
- Soft class values: `KismetSystemLibrary:Conv_SoftClassReferenceToString(row.m_Placeable):ToString()` gives the
  path (the userdata has no methods of its own).
- **Unlocks:** `DT_BuildableUnlockableSetsData` (351 rows, plain table) `m_Buildables` is a TSet of placeable row
  names (`{ Name }`), plus `m_bRequiresLearning`, `m_bGroupInTechTree`. UE4SS Lua's TSet has `ForEach(fn(elem))`
  (`elem:get().Name`), `Contains`, `Add`, `Remove`, `Empty`. `BasicContainer_Patent` lists `GenericContainer_Placeable`
  plus every modded piece. The save stores learned sets (`building_progression_learned_building_sets`).
- **Build menu:** `DT_BuildableUiCategory` (14 tabs: `m_Subcategories`, `m_FactionIcon`) and
  `DT_DuneBuildableUiSubcategory` (19 sections, `m_Buildables` = array of build-group names). Plain tables.
- **A row added to a table only game pieces look up is lost at every world load (found 2026-12-04, WiseCore 0.2.3):**
  `DT_PlaceableBlood_Settings` is looked up by path as a blood purifier starts, and nothing holds it at the main menu.
  The Blood Tank's `WC_BloodTank` row, added there at the main menu, was missing in every world on builds 26983797 and
  27097626 (21 `requested row 'WC_BloodTank' not in DataTable` warnings per world load): the world load's garbage
  collection frees the table and the game loads it again from its package. WiseCore 0.2.3 roots such a table
  (`WC_Root`) once its row is in, and its 5 s check covers these rows. To confirm in game: no such warning in
  `DuneSandbox.log` after a world load with 0.2.3.
- **Build-menu tabs ("sets", 2026-12-01):** a tab is a `DT_BuildableUiCategory` row (`m_DisplayName`,
  `m_Subcategories` = section names, `m_FactionIcon`); a piece is in the tab its row's `m_BuildableFaction.Name`
  names (a plain FName, any value). A new tab row (WiseCore experiment 2: a copy of `Placeables`) shows after the
  next world load: the menu reads its tabs when a world loads. Tabs are not saved.
- **Icons from PNG files (WiseCore experiment 3, 2026-12-01):** `KismetRenderingLibrary:ImportFileAsTexture2D(pc,
  'Z:/path/file.png')` gives `/Engine/Transient.Texture2D_N` (works at the main menu with the
  `MainMenuPlayerController`). Unreferenced, it is freed by the next garbage collection (proven with a control
  texture); `WC_Root` (UE4SS's exported `UObject::SetRootSet`) keeps it. Written into a row's soft reference
  (`m_FactionIcon` @56 of the tab row, `m_BuildableIcon` @240 of a placeable row) by `WC_SetSoftObject`, it shows in
  game as the tab icon and the piece icon. **Tab icons are tinted** by the menu (gold, about `#C0985A` on screen; the
  selected tab too): make them a **white** glyph on transparency, about the middle 55% of the square (inside the
  diamond frame the menu draws). A gold glyph came out darker and more orange (the WiseCore dragon, 2026-12-01).
  Game tab icons are 80x80 or 512x512 BC7 sRGB. **Piece icons are drawn as they are** (full colour, 256x256).
  `FSoftObjectPtr` layout (48 bytes): weak pointer (8), TagAtLastTest (4, +4 pad), `FSoftObjectPath` = package FName
  (8) + asset FName (8) + SubPathString FString (16).
- **Build previews (holograms, solved 2026-12-02 with screenshots and the exe):** the preview is the piece's own
  class with `m_bIsHologram` (`brush.m_PlaceableBlueprint`); previews are pooled (old ones wait at the world's
  origin). Their `SM_Base` has `bDisallowNanite` and slot 0 a dynamic copy of
  `/Game/Dune/Systems/Building/Materials/MI_Building_Materialization_Brush` (translucent, `M_Building_Materialization`).
  The game resets their materials and visibility every frame, but keeps a mesh swapped on them.
  - **Why a prop model shows only decals and lights on a preview:** a preview draws without Nanite, from the mesh's
    non-Nanite ("fallback") geometry, and **the game throws that geometry away when it loads a Nanite mesh**, unless
    the asset was cooked with Funcom's `UStaticMesh.bLoadNaniteFallbackMeshGeometry` (byte @389 bit 0; all 43 game
    placeable row models have it, props don't) **or the console variable
    `r.Nanite.LoadFallbackMeshGeometryInCookedBuilds` is non-zero while the mesh loads** (exe: the LOD loading function
    at RVA 0x7807010 tests the variable at 0x78071e7 and the flag at 0x7807201, before reading or skipping the
    vertex/index buffers; the variable's name is the string the registration at 0xd477f0 uses). Setting the flag on
    a loaded mesh, or on `Default__StaticMesh` before loading, does nothing; Nanite allowed on the preview draws the
    model magenta (the translucent material can't go through Nanite).
  - **The fix (WiseCore 0.1.2):** load the model while the variable is 1, then put it back (only that load keeps the
    geometry): `ExecuteConsoleCommand(pc, 'r.Nanite.LoadFallbackMeshGeometryInCookedBuilds 1', pc)`, `LoadAsset`,
    then `... 0`. Then `SetStaticMesh` on the preview's `SM_Base`: a proper green ghost (the CHOAM terminal, live).
    It must be the first load of that mesh in the session: an already loaded mesh can't get its geometry back.
    This is also why the NBS ATM's preview drew the terminal (it was loaded with its geometry while NBS's item
    existed) and stopped drawing after ATM 0.4.0.
  - **Ghosts beside a preview (Elevator's car, Storage Sorter's crane; `shared/ghost.lua`):** StaticMeshActors we spawn, in a
    copy of the brush handler's material with both colours the "can build" green, Nanite off. A building piece's mesh draws
    that way as it is (the car's tiles); **a prop mesh draws nothing unless it was loaded with the console variable on**, so a
    piece lists the props it draws itself in `previewMeshes` (WiseCore loads them at the main menu like `model`; WiseCores up to 1.1.2 have
    no such field). A ghost takes a `scale` (`SetActorScale3D`: the crane's parts are at 0.75). The crane's ghosts are laid out from the
    same list as the placed crane's components (`game.craneLayout`), on the hologram's `SM_Base` world transform
    (`K2_GetComponentLocation/Rotation/Scale`), every frame while `m_BuildableBrush.m_PlaceableBlueprint` is the crane's row.
    `shared/piece_preview.lua` is that code for any piece (the Landsraad Hotline).
    The ghosts go when the game refuses the spot: `ghost.verdict()` (the `ShowCanPlaceIndicator` hook, above) is false for 0.25 s. A
    refused spot ("Not enough support") leaves the game's preview drawn, red, and the ghosts stayed with only the hologram's `bHidden` /
    `IsVisible` as the guard (live 2026-12-13), so the verdict is the signal.
  - **Moving a placed piece (the Move tool): the piece itself is the preview** (Placement Snap's finding; the Elevator's symptom 2026-12-13
    fits: not a hologram (`m_bIsHologram` false, not hidden), so a scan of placed pieces takes it for one and acts on it where the player aims. The Elevator laid its
    car under it with collision: the game's placement check met the tiles, raised the preview, the car followed, every scan). A mod
    that scans pieces asks `ghost.carried()` for the addresses the build tool carries (the brush's `m_PlaceableBlueprint` and
    `m_LinkedPlaceable`, and the handler's `m_BuildingPlayerCharacterComponent.m_PlaceableBeingMoved`) and leaves those alone.
  - **Materials after a model swap:** a preview's part gets the build material on slot 0 only; the other slots of a
    swapped model get copies of their own materials and draw opaque (the BeneT container's metal frame, the canister's
    emissive band, the hand scanner's side panels, 2026-12-02). Setting every slot to slot 0's material stays until
    the game rebuilds the preview (15 s measured while moving it); WiseCore 0.2.2 re-checks every pass.
  - **Decals after a model swap:** the engine gives a part showing a mesh with painted labels a
    `<part>_MeshDecals_N` component (`StaticMeshDecalsComponent`) showing the mesh's `<mesh>_MD` overlay. Swapping the
    part's mesh updates it when the new mesh has an overlay (the Harkonnen terminal), but leaves the old one when it
    has none: the Small Storage Container's stripes floated around the Storage Sorter's BeneT container (at its 2x
    scale) and the Trash Bin's canister (2026-12-02). WiseCore 0.2.1 hides a decal component not showing the new
    model's `_MD`, one pass after the swap (time for the engine's update). **A decal component follows its part's
    visibility**: hiding the part and showing it again (a sorter going from a character to its container) brought the stripes back (live
    2026-12-25), so WiseCore 1.1.9 hides them in game (`SetHiddenInGame`), checked on every pass.
  - The base's other parts do draw on previews: the crate's animated lid (`SkeletalMeshComponent`) showed inside the
    ATM's terminal preview (the user, 2026-12-02). `SetVisibility(false)` on a preview part is undone by the game
    within 2 s; **`SetHiddenInGame(true, true)` stays** (WiseCore 0.1.3 hides a piece's `hide` parts that way on
    previews, and shows them again when the pool hands that preview to a game piece).
  - **A placed piece being moved is its own preview:** the game resets its parts too, so the lid hidden with `SetVisibility(false)` when
    it was placed showed on a moved console and call console (the user, 2026-12-13). A first fix gated on `m_bBeingMoved` did NOT
    help in game (that flag may not be set for the Move tool: unknown); WiseCore now sets `SetHiddenInGame(true)` on the `hide` parts of
    every placed piece when it dresses it and re-checks it on every pass (no signal needed), logging once if it ever finds one
    un-hidden. That works in game (the user, 2026-12-13).
  - Dead ends, for the record: the swap's timing, the class template (`BP_..._C:SM_Base_GEN_VARIABLE`), the row's
    `m_StaticMesh`, the parent or the mesh's own materials, an invalid placement, `SetForceDisableNanite`, PSO
    precaching (`r.PSOPrecache.*`, a hidden actor with the pair mesh + material), `SetForceMipLevelsToBeResident`.
- **Colour swatches turn our models magenta (live 2026-12-07, fixed in WiseCore 1.0.1):** `DunePlaceableBase`
  has `m_CurrentSwatchCustomization` (NameProperty @2168, `OnRep_CurrentSwatchCustomization`; "None", or a swatch
  name such as "Watershippers Global", set with the Customize tool and restored with the save; the user had swatched
  the six pieces below to try it, 2026-12-07).
  Applying one gives
  the part's slot 0 a `MaterialInstanceLayeredDynamic` whose parent is the **base's** material (the crate's
  `ML_Env_Prop_Neut_Crate_Spice_A_B` on a Trash Bin's canister or an Elevator Call Console, the purifier's
  `ML_Env_Prop_Choam_Blood_Purifier_Advanced` on a Blood Tank's barrels), which draws magenta on another mesh.
  The six old pieces with the swatch (4 tanks, 1 bin, 1 Call Console) were magenta; all 19 with "None" and every
  piece built since were right (the other slots keep the mesh's own material). Found by reading `comp:GetMaterial(i)`
  against `mesh:GetMaterial(i)` per slot. WiseCore puts the mesh's own material back on every slot of a swatched
  piece's model part, on every pass (a swatch can be applied at any time).
- `SpiceSilo_Placeable` (the base of most of our items) is the game's **Small Storage Container**.
- **A placeable row of our own on a game class works (WiseCore experiment 1, 2026-12-01):** a row added to
  `CDT_PlaceableData` (a copy of a game row under a new name) gets its own build-menu entry, builds, saves as
  `actors.class` = the game class + `building_type` = our row, and reloads as ours. **A placed piece whose row is
  missing loads as its class's own game piece**: the game logs "Loaded a placeable whose BuildingType has no
  Placeables DataTable row, recovered it from its class" and resets `m_BuildingType` (the title field keeps
  `##<our row>`). No crash, nothing lost.
- The exe in memory is relocated (Wine): base 0x6ffff05d0000 on 2026-12-01, not 0x140000000; find it from a vtable
  pointer by scanning back for `MZ`/`PE` (`NativeRead`).

### Building pieces by position (live 2026-12-02, for Elevator 0.12)

- **A building's origin is not always on its grid.** The game keeps a base as building actors anchored on 100 m
  squares of the map: on the user's base, origins at (125107.5, 49601.5), (135107.5, 49601.5), (125107.5, 59601.5)
  and (135107.5, 59601.5), several actors per square (up to 127 pieces each), yaws 170, -100, -10 or 80 (one grid
  turned by 90s). Every piece of the base is on one grid, but only the first square's anchors are on it: the others
  are off by a fraction of a tile (0.23 x 0.39 tiles at 135107.5). A second base (the user's, 2.6 km away) has its
  own totem and buildings. Take the grid from a piece: a line trace down to the floor tile
  (`KismetSystemLibrary:LineTraceSingle`; the hit's `Component:Get()` is the building's instanced component and
  `Item` the instance), whose pivot is a tile's middle (Elevator 0.12.1). A building's yaw is safe to use for angles
  (Placement Snap only uses that).
- **Not every piece's pivot is in a tile's middle.** Floors, foundations and stairs (one tile each way: the Atreides
  floor's mesh is 523 x 525 cm, `StaticMesh:GetBoundingBox()`) have theirs in the middle; walls, windows and railings
  on a tile's side; columns on a corner; but bigger pieces in their own middle: the Carthag floors
  (`SM_Env_Arch_Eco_Carthag_Floor_01`, several tiles across) on a tile corner, a 2-tile garage door frame on a corner.
  Tell pieces apart by their mesh's size before trusting where their pivot is (Elevator 0.13.1).
- A base is several `BP_DuneBuildingBase_C` actors (15 within 200 m of the user's 2x2 shaft), all on one grid. Their
  pieces are instances of `DuneInstancedBuildingComponent`s (`GetInstanceCount`, `GetInstanceTransform(i, t, true)`:
  world space). In grid units (512 cm from a building's origin, along its yaw) a piece stands in the middle of a tile
  (floors, foundations, stairs, ramps), on the middle of a tile's side (walls, windows, railings, half walls), or on a
  tile's corner (columns, and a 2-tile garage door frame's middle), to within 0.02 tile. Its Z is the floor it stands
  on (walls and columns at the floor's level, floors at their walk surface). So a shaft can be read without knowing
  piece types: floors cut above, sides and corners around. Elevator's `game.shaftPieces` reads them (about 19 ms for
  a car, once).

### Land claims (plots) (researched 2026-12-02 for `MorePlots`, live and in the exe)

Details and addresses: `MorePlots/research/exe.md`; live values: `tools/bridge.sh MorePlots/research/probe_limits.lua`.
- **A base's land** is a grid of plots ("segments", 53.8 m squares: twice the console row's `m_ClaimRadius`, 2690 cm)
  around the Sub-Fief Console (`DunePlaceableTotem`, `BP_Totem_C`). The console's own plot is (0, 0); each Staking
  Unit (`StakingUnit_Placeable`, class `StakingUnit`) claims one more next to the land after a timer.
  `totem.m_LandclaimSegmentsInfo.m_LandclaimSegmentsData` lists the plots (`m_GridLocation`, an IntPoint), the
  console's included (live: 6 on both of the user's bases, a 2x3 and a 3x2).
- **The limit** is `Default__BuildingSettings.m_MaxNumLandclaimSegments`: 6 from the game's config, 25 in its code.
  `m_MaxLandclaimSegmentsPerMap` overrides it per map (only `PolarCap_1` = 1; the vertical levels' map likewise has
  `PolarCap_1` = 3). The game reads the class default on every check, in `IsInMaxLandclaimSegmentsRangeAllowed`
  (allowed while plots < limit), called by `CanExtendLandclaim` both for the build preview (`StakingUnitCanBePlaced`)
  and when a claim completes. Nothing else reads it but an unused-looking reach estimate. **Writing the class default
  from Lua raises the limit at once** (an IntProperty: reads and writes Lua integers; checked live). MorePlots does it.
- **Per-map limits from Lua** (2026-12-06): `m_MaxLandclaimSegmentsPerMap` is a `TMap<EDuneMapId, int32>`; its key is a
  struct (`k:get().Name:ToString()` = `PolarCap_1`), not an FName. `map:ForEach(function(k, v) ... v:get() / v:set(n))`
  reads and writes the value in place (checked live: 1 -> 4 -> 4). **`map:Find(FName(..))` / `Contains` crash the game**
  (twice). MorePlots 1.1.1 sets the Polar Cap's this way.
- **The save**: one `landclaim_segments` row per claimed plot (`totem_id`, `grid_location_x/y`), inserted when a claim
  completes, never deleted on its own (only with the console, `ON DELETE CASCADE`). Loading selects them all with no
  limit, in claim order, then adds the console's plot. So a base keeps plots past the limit if the limit drops (mod
  removed): it only refuses new Staking Units. `totems` holds the grid's origin and yaw
  (`landclaim_original_global_location_*`, `_yaw_rotation`) and `landclaim_vertical_level`.
- **Bases (consoles) per player** (MorePlots 1.2.0, 2026-12-06): `DT_BuildableStructureComposedLimitsData` row `TotemsTotal`
  (`BuildableStructureCategoryComposedLimitsDataRow`): `m_LimitNumberOfBuildablesPerMap` (TMap<EDuneMapId, int32>:
  PolarCap_1 1, DeepDesert 3, HaggaBasin 3), `m_LimitNumberOfBuildablesPerServer` 3, two category types. Plus the
  `Totem` category row (one entry, 3; counts a player's consoles across all maps, so it must be the sum of the maps' limits) and `Totem_Small` (2) in DT_BuildableStructureCategoryData (their per-map maps are
  empty). The failure shows the log "Totem limit reached" (the permission check, `IsUnderBuildableStructureLimit`'s
  caller). From Lua: the map's value `set` through `ForEach`, and `row.m_LimitNumberOfBuildablesPerServer = n`, both
  written and read back through a fresh `FindRow` (then put back). Placing a console past the game's limit with the
  write: not yet seen.
- **Per-plot tables elsewhere**: claim time (single-player: `m_StakingUnitExtensionDefaultTimeInSingleplayer`, 60 s;
  else `m_StakingUnitExtensionDefaultTimes`, 60 to 30720 s, clamped to the last); taxes per plot (6 entries,
  `TaxationSettings.m_bTaxationEnabled` false in single-player).
- **Building limits per base** (MorePlots 0.2.0 grows them; addresses in `MorePlots/research/exe.md`):
  - `DT_BuildableStructureCategoryData` rows (BuildingPiece, Decoration, Storage, Production, Doors, Light,
    Projections, Fireplace, Totem, Totem_Small), `m_BuildableStructureLimitsOnServer` = { claims, max } for 1 to 6
    claims: building pieces 2500 + 500 a claim up to 5000, decoration 350 + 70, storage 75 + 15, production 40 + 8,
    doors 35 + 7, light 30 + 6, projections 10 + 2, fireplaces 5 flat, consoles one entry. The game picks the first
    entry with at least the base's claims, else the last.
  - **Claims = plots + vertical level** (`m_LandclaimData.m_Landclaims.Num()` + the FGL `FTotemComponent`'s
    `m_VerticalRangeLevel`, 0 to 5): a fully extended base (6 + 5 = 11) already sits past the table's end.
  - The game reads the rows through a cache of row pointers (held via `DataTablesSubsystem`), so a row edited in place
    counts at once. From Lua: `LoadAsset(table)` (~0 ms when loaded), `tbl:FindRow(name)`, then the array's `Empty()`
    and `arr[i] = { m_TargetNumberOfLandclaims = n, m_MaximumNumberOfBuildables = m }` (live 2026-12-02: the cache's
    rows read 64 entries after).
  - Then the world's `BuildingPieceLimitMultiplier` (`SOLO/ServerCustomSettings.ini`; the user's world: 3.0) times the
    entry, plus an attribute bonus. These limits apply in single-player, and on top of them the world-wide caps
    (`Building.GlobalBuildingPieceLimit` 32000, `Building.GlobalPlaceableLimit` 1000, all bases together, no
    multiplier: `Building.GlobalPlaceableLimit`'s help says "Singleplayer only ... on top of the per-base limits").
  - Nothing deletes pieces over a limit (only the check and the displays read the rows). The game's one deletion near
    land claims, "Deleting hard cap items above the limit", removes inventory items past a per-item hard cap, at world
    load and when a claim grows; it reads neither table.
- **Vertical levels** (MorePlots 0.3.0 adds them):
  - Each Vertical Staking Unit raises the console's level (FGL `FTotemComponent.m_VerticalRangeLevel`, saved as
    `totems.landclaim_vertical_level`); each level is a height range in the console row's list (`DT_DuneTotemData`
    `Totem_Placeable.m_VerticalRangeLevels`, 6 entries: level k = -2304 - 1536 k .. 2816 + 2048 k cm around the
    console, so level 5 reaches 130.56 m up and 99.84 m down).
  - **The cap is that list's length** (`CanExtendLandclaimVertically`: next level < levels), for the preview and the
    claim's completion; `m_MaxLandclaimVerticalLevelsPerMap` only caps listed maps (`PolarCap_1` = 3). The game finds
    the row through a cache of pointers to the table's own rows: appending ranges from Lua counts at once (nested
    struct assignment, checked byte by byte live).
  - The game reads a base's range as `levels[min(level, last)]`: past the list, a base counts as the top level.
  - Trap (2026-12-02): a DevBridge chunk that extended this row errored (a bad `string.unpack` format) before its
    restore step, leaving 11 levels in the live game for a minute; restored by hand (the save showed no change).
    In a probe that changes game data and undoes it, wrap everything between the change and the undo in `pcall`, so
    the undo always runs.
- The user's bases (2026-12-02): totem 875, 1625 building pieces and 215 placeables; totem 11518, 623 pieces.

### Vehicles: physics, sleep, moving them (live 2026-12-02, for Elevator 0.11)

Measured through DevBridge with the user's sandbike and buggy; the harness is `Elevator/research/vehicle_ride.lua`.

- **Classes:** `DuneVehicle < Pawn` (`DuneWheeledVehicle`, `DuneSandbikeVehicle`...). `FindAllOf('DuneVehicle')` finds
  every kind (sandbike, buggy, sandcrawler, treadwheel, ornithopters, the Carrier's Cargo Container). The root is a
  `Chassis` box (profile `VehicleTrigger`, query only), the body two `ImmediatePhysics*Collision` capsules. Nothing
  of it simulates in Chaos.
- **Physics:** Funcom's own, run by FGL processors (`AddOverlapsToImmediatePhysics`, `ImmediatePhysicsTick`,
  `FetchResultsFromImmediatePhysics`...). It uses immediate-mode Chaos at fixed 20 Hz steps
  (`dw.ImmediatePhysics.StepDeltaTime` 0.05) with gravity `dw.ImmediatePhysics.GlobalGravityZ` 1500 cm/s². The actor
  shows the sim's state, interpolated and smoothed. Nearby world geometry enters the sim as still ground, so a
  moving floor (an elevator car) is followed only through the suspension, with a lag. A floor dropping faster than
  1.5 g leaves the vehicle behind, to land hard: 38 cm behind on a 2.3 g drop of 1 m.
- **Sleep:** `m_bIsImmediatePhysicsAwake` (`GetPhysicsSleeping()`). A vehicle sleeps `Vehicle.ImmediatePhysicsEnterSleepDelay`
  (10 s) after it is still (`dw.ImmediatePhysics.SleepLinearVelocityThreshold` 10 cm/s), unless
  `m_KeepImmediatePhysicsAwake` holds a reason. The reasons are bit flags of `EVehicleKeepAwakeReason`: Driver 1,
  Harness 2, InAir 4, Blueprint 8, Passenger 16, InLDV 32, InQuicksand 64 (17 with the player driving).
  - `K2_SetKeepImmediatePhysicsAwake(b)` sets or clears Blueprint (8). `SetImmediatePhysicsAwake(true, from)` wakes
    it.
  - A sleeping vehicle does not move at all: it hangs once its floor goes. Vehicles load asleep. An unmanned awake
    one is put to sleep after `Vehicle.ForceSleepTimeInSeconds` (420).
  - The game log shows a change as `UpdateNetCullDistAndNetUpdateFreq(bIsAwake: ...)`, falling asleep about 5 s
    late (net settings switch after a delay): 15 s after the driver got out, where the flag went at 10.
- **Moving one:**
  - `K2_SetActorLocation` (even with teleport) moves only what you see: the sim smooths it back within about 0.5 s,
    awake or asleep (on waking).
  - It also works from far away: a tank 1.5 km from the player, at the edge of the map five minutes after a map trip, was still a live actor and was brought
    to him in one call (2026-12-24). It had ended on its nose there (pitch 67 degrees), so do not measure a vehicle's bounds where the game drops it.
  - **Its answer `true` does not mean "at the asked place".** Where something stands the engine pushes the actor out of it by itself, as far as it takes, and answers
    true: with player-built walls in a portal's exit a tank asked to z 7175 was put at 6340, under the floor at 6970, and fell from there (2026-12-24). Read the
    position back after the move (`Portals/Scripts/vehicle.lua` `V.teleport`).
  - `SetImmediatePhysicsEnable(false)` freezes the sim, which resumes from its old transform. `MulticastOnTeleported`
    does nothing seen.
  - **`K2_TeleportTo` moves the vehicle and its sim**, awake or asleep (asleep, it stays asleep). Every frame, it keeps
    a vehicle on a moving floor to 0.01 cm. It refuses a vehicle someone sits in, even by 1 mm: the seated character
    encroaches. With that character's `SetActorEnableCollision(false)` for the call, it works.
  - `AddImpulse(v, true, true)` changes the velocity by v × 0.05 (one step), and calls within a step add up. Feeding
    a driven vehicle a moving floor's speed this way still lagged up to 1.8 m (its suspension fights it).
- **Pentashields** (`PentashieldBase`: `BP_CHOAM_PentashieldSurfaceVertical_C`, `...Horizontal_C`, and the Prudence
  doors `BP_Atre_PrudenceDoor_S_C`; live 2026-12-03): the shield is `m_DoorCollisionBoxComponent`, a box with
  profile `PentashieldSurface`, object type WorldStatic, blocking Vehicle and Pawn; its frame meshes are
  `BuildingStructure`. Who may pass: `m_PlayersWithAccess`. The game lets those through by its own means; the engine's
  `TeleportTo` does not know them and refuses a move into the box (a test block: refused; on its
  `IgnoreActorWhenMoving(shield, true)` list: accepted exactly). A vehicle has no movement component, so `TeleportTo`
  tests its root and every colliding child (19 to 31 parts): put the shield on each one's list. Read a list back with
  `CopyArrayOfMoveIgnoreActors()` (reflected; `GetMoveIgnoreActors` is not). Elevator 0.13.2 does so for a ride.
  Live 2026-12-25: `m_PlayersWithAccess:GetArrayNum()` was 1 on 24 of the 28 shields loaded and 0 on 4: three that were
  switched off (no collision) and one with its collision on (why was not looked into). A trace with the `Pawn` profile hits the shield; put it in the trace's ActorsToIgnore to look through it
  (`ImprovedMovement/Scripts/world.lua`). The game does the same for its climbing (cvar `Movement.ClimbingQueryIgnorePentashields`).
- **Seats:** `GetSeatedCharacters()` (a Lua table). Getting out, the player is put where the game worked out the exit
  spot about 0.2 s before: on a floor rising at 650 cm/s, 111 to 117 cm under it. The log line is
  `LogDuneVehicleLocation: UDuneVehicleSeatComponent::Exit` (the vehicle's location). Getting in while the vehicle
  is teleported every frame did nothing (the user pressed E repeatedly), and worked once it stopped.
- **Terrain after a teleport:** round a place that was far away the terrain has no collision for several seconds (5 to 9 s at one base), and a vehicle or a
  character falls through it; placed building pieces are solid from the start. A line trace down finds nothing until then. Terrain can lie over
  terrain: a trace that hits `LandscapeStreamingProxy` or `Landscape` may have hit a layer 50 m further down, so look at the depth too. `Portals/Scripts/hold.lua`
  (2026-12-24) keeps what arrived in place until the ground is there.
- **Saving:** a driven vehicle is written every `Vehicle.VehicleSaveFrequencyWhenPossessed` (10 s), a parked one
  every `...WhenUnpossessed` (300 s), as a row of `actors` in the save (location, rotation).
- **Console variables:** `dw.ImmediatePhysics.*` (50, with help texts in the exe), `Vehicle.*`, `p.Vehicle.*`
  (Chaos Vehicles' own). Read them with `KismetSystemLibrary:GetConsoleVariableFloatValue(name)`.

### Vehicles: the limit per player (researched 2026-12-07 for `GameTweaks`, live and in the exe)

Details and addresses: `GameTweaks/research/vehicle_limit.md`; live values: `tools/bridge.sh GameTweaks/research/probe_vehicle_limit.lua`.
- **The limit is a console variable**, `Vehicle.MaxVehiclesPerPlayer` (starts at 10; help text: "Limits players to spawn
  or claim vehicles up to the number set in this variable. If 0: no limit."). At it the player gets "Vehicle limit
  reached 10/10": the FText `UI/VEHICLE_LIMIT_REACHED` with the named arguments `current` and `max`, and `max` is this
  variable.
- **The game reads it through the variable's object**, `GetInt()` (vtable +0x90) on `[0xc159940]`, on every check:
  the server's check (a count at the limit fails with result 0x12), its bool wrappers, the message, the count notice and a
  client list cut to it. The `int` the variable refers to has no reader, and nothing in the exe writes the variable, so a
  write through the console takes effect on the next check. Nothing deletes, recovers or moves a vehicle over the limit.
- **Its neighbours**: `Vehicle.MaxVehiclesWarning` (8) is where the count notice turns from info to warning (at the limit
  it is an error; the notice holds the count and the limit as bytes). `Vehicle.MaxVehicles` (-1) and
  `Vehicle.MaxActiveVehicles` (-1) are world-wide caps (none), `Vehicle.MaxVehiclesForSpawner` (400) is the game's own
  spawners'.
- **From Lua**: `ExecuteConsoleCommand(pc, 'Vehicle.MaxVehiclesPerPlayer 50', pc)`, read back with
  `GetConsoleVariableIntValue` (0 for a variable the game does not have). GameTweaks does it. The same call is
  proven in the shipping game for `dw.UseBuildingSystemActionMaxAllowedDistanceCheck` (DragBuild), and **for these two
  variables it was seen live 2026-12-07** (`vehicle limit set: 20 (warning at 18)` in `UE4SS.log`, reported after the
  read-back; `Vehicle.MaxVehiclesPerPlayer = "20"` in `DuneSandbox.log`), and **by the user 2026-12-09**: 14 vehicles owned, the game's own "14/20 vehicles" message.

### Schematics: where the game lets you learn them (researched 2026-12-07 for `GameTweaks` 0.2.0, in the exe only)

Details and addresses: `GameTweaks/research/schematic_location.md`; read-only live check: `GameTweaks/research/probe_schematic_rules.lua`.
- **The rule**: a schematic is refused (text key `UI/INVENTORY_CANT_CONSUME_SCHEMATIC_IN_LOCATION`) unless the player's
  `m_ShelterState` is `EShelterState::Watersealed` (Unsheltered 0, Sheltered 1, Enclosed 2, **Watersealed 3**; the
  character's property at offset 0x2d3b) and a location test passes, or one of a few other branches lets it through.
  The condition is a vtable function (0x405a310) that calls one decision (0x3943f50, three callers) and returns its
  opposite. Only schematics whose stat group (`TStatGroupData<FMultiSchematicStats>`) has a flag at +0xa0 are subject to
  it, and not those with +0xa1: read, with the variable's name, as **unique** schematics that are not auto-consumed.
  Not seen in game.
- **The game's own switch**: the console variable **`AllowConsumeUniqueSchematicsInInvalidLocation`** (no prefix; starts
  at 0; help text "Allow and prohibit consuming unique schematics in an invalid location."; flags 0). The decision's last
  branch returns its `GetBool()` (`IConsoleVariable` vtable +0x88; `GetInt` is +0x90), read through the variable's object
  on every check and by nothing else, so writing it with the console command lifts the rule for every caller at once.
- **The world's death rules** are properties of `UserServerCustomSettings` (read on `Default__UserServerCustomSettings`, as
  `BuildingCostMultiplier` is): `DropEquipmentOnDeath` ("Dropped on death", +0xa4) and `SandwormConsequences` ("Lost on
  sandworm death", +0xa8), both `EServerCustomEquipmentLossRule`: **All 0, Backpack 1, Default 2, None 3** (the menu's
  "Nothing" is None; Default is not None). The user's world file has both at None. `PlayerDeathLootRule` is another enum
  (`EWhoCanLootPlayerCorpse`).
- **From Lua**: `StaticFindObject('/Script/DuneSandbox.EServerCustomEquipmentLossRule'):GetNameByValue(n):ToString()` gives
  `EServerCustomEquipmentLossRule::None`; a value the list does not have comes back as a bare `None`, so match `::None`.
  GameTweaks 0.2.0 turns the variable on while both rules are None (by name) and puts the game's value back otherwise.
- **Finding a game switch like this**: `strings -a -n 5` the exe (ASCII and UTF-16) for the topic's words; a console
  variable shows as a name string next to its help text; `probe_strings.py` gives the initializer, whose `call [rax+0x38 or
  0x40]` registers the variable; the global it fills (`rip_refs`) has the readers.

### Stilltent: the water gather rate (researched 2026-12-12 for `GameTweaks` 0.4.0, live and in the exe)

- **The stat is two fields of the tent's row** in the composite table `/Game/Dune/Systems/Building/Data/CDT_PlaceableData`, rows
  `Stilltent_Placeable` and `Stilltent_Placeable_Unique_01` (the Double-sealed tent): `m_WaterGenerationAmountPerUpdate` (int, 1)
  and `m_WaterGenerationRateInSecs` (float, 5.0 and 3.75). The row also has `m_WaterCapacity` (200), `m_WaterStartingAmount` (0)
  and `m_WaterBaseEvaporationRate` (0.04). A unit is 0.005 of the bar. Find the table by listing `FindAllOf('DataTable')` and
  matching `GetFullName()` (a lookup by path that misses is slow); read a row with `tbl:FindRow('Name')` (a plain string) and
  set a field by plain assignment, `row.m_Field = value`, as WiseCore does for its pieces.
- **A tent has the row's numbers from the moment the game makes it**, when it is placed and when the world loads: the game copies them
  into the tent's ECS struct `/Script/DuneSandbox.WaterGeneratorComponent` (not a UObject: `m_LastWaterUpdateFarmUpTimeSecs`
  int64 at 0, the amount int at 8, the interval float at 12). A tent left standing keeps its old numbers while you play; going back to
  the main menu and loading the world again gives every tent the row's current numbers. That reload does not free the table.
- **The game updates water once a second**, so a row's interval is rounded up to whole seconds with 1 as the least: the Double-sealed
  tent's 3.75 s steps every 4 s, and rows set to 1.0 and 0.75 s both gave one step a second. The amount has no such limit (3 gave
  3 units a second), so GameTweaks multiplies the amount and leaves the interval alone: exactly N times on both tents.
- **Dead ends:** `DuneCheatManager:SetPlaceableWaterGenerationRate(float)` is not "the tent the player is in": it traces from the
  player's camera for 5000 units and sets the rate on the actor it hits (exe: thunk 0x3677000, implementation 0x364e070, the trace
  0x4cd6100; it logs `Water placeable: ... Prev water generation rate ... New water generation rate` in `LogCheatManager`), so a version
  that called it did nothing whenever the camera was not on a tent. The tables of water per storm level (`DT_DuneStilltentData`)
  change nothing about this rate. And `t[name]` on an actor returns userdata even for a property that does not exist, so reading a
  made-up property proves nothing: look at the data row and the ECS struct instead.

### Bodies: looting them and taking the corpse (researched 2026-12-24 for `GameTweaks` 0.4.1, live and in the exe)

Details, addresses and tests: `GameTweaks/research/autoloot.md`; code: `GameTweaks/Scripts/autoloot.lua`.

- **Who killed it:** `DamageableActorComponent:MulticastHandleDeath`, first parameter `m_Controller:Get()`: the player's controller on
  foot and from a vehicle's gun. A downed enemy fires it only when it dies.
- **The contents:** `character.m_PersonalLootContainerInventory:ServerSetCurrentLootComponent(body.m_PerPlayerLootComponent, {X=0,Y=0,Z=0})`
  first (nil closes it), then the take-all interaction. Take all alone moves nothing.
- **Any of the game's interactions can be built and completed from Lua**, at any distance: construct the class with the character as
  outer, set `m_Instigator` and `m_Target`, call `OnCompleteInteraction()`. The game's conditions are then not checked: check them. Never
  call `CanActivateInteraction` on it (a null pointer inside: the game would crash).
- **What does not fit:** picking up a body leaves its remaining loot in a `BP_LootContainer_C` on the ground, and a corpse without room
  goes into one at the player's feet ("Backpack full"). Nothing is lost.
- **A game question answered for one call:** `RegisterHook('/Script/...Interaction:CanActivateInteraction', function() end, function()
  return true end)`, the call, `UnregisterHook`. The value the post callback returns replaces the game's.

### Building many pieces from Lua (researched 2026-12-02 for `DragBuild`, live and in the exe)

Details and every experiment: `DragBuild/research/feasibility.md`.
- **A structure click sends one `BuildingSystemActionAddModule`** (not `SpawnBuildable`; `PlaceBuildable` is the
  automation action, compiled out: "DW_USE_AUTOMATION == false"). Fields: `m_Instigator` (controller),
  `m_GhostsHandler`, `m_BuildableBrush` (the player's live ones), `m_BuildableType.Name` (row), `m_bIsHologram`,
  `m_TargetBuilding`, `m_LocationZeroOrigin`, `m_RotationYaw`, `m_PieceSelectionOrigin` (2 next to a foundation).
  Built from Lua (`StaticConstructObject(cls, handler)`) and sent with `ServerPerformAction({ m_ActionMessage = act })`
  on the controller's `BuildingSystemActionHandler`, it builds at the action's location, charged like a click, during
  the call (`OnBuildingPieceAdded` fires). Set `m_bIsRequestWithCallback`: a refusal then arrives through
  `ClientListenActionResponse(payload, ResultEnum)` (`EBuildingSystemActionResult`: 100 Fail, 103 Overlaps, 104
  LandClaim, 116 MissingMaterials, 130 OverMaxAllowedDistance, ...); without it a refusal is silent.
- **More than 10 actions in a frame gets the player kicked** (`ValidateFloodControl`, "Server ordered player kick"):
  DragBuild sends 4 a frame.
- **Validation looks at the brush, execution at the cell:** the brush must be snapped (byte **+0x360**), with a valid
  ghost, and placeable where it stands; the claim and overlaps are checked at the action's cell. To build away from
  the player's aim, snap the brush with the ghosts handler's own `ShowPlacementGhosts`, `TraceClosestGhost` (radius
  100) and `SnapToGhost` onto a free cell touching a built piece, in the same frame as the sends.
- **The 20 m build range** is the console variable `dw.UseBuildingSystemActionMaxAllowedDistanceCheck` (1), read per
  action; the action's `m_bIgnoreMaxAllowedDistanceSquared` is never read. `ExecuteConsoleCommand` sets it in the
  shipping game; switch it off around your own sends only.
- **UE4SS 3.0.1 Lua can't call a UFunction with a non-const by-reference int that isn't the last parameter**
  (`SnapToGhost`'s `AttachIndex`): the out table stays on the Lua stack and the next parameter receives it ("Value must
  be UObject or nil"). Struct out parameters are fine. Workaround: a native call with a parameter block built from
  reflection (StorageSorter's bridge, `N.call`).
- **Recolouring a prop's material (live 2026-12-10, the Pentashield arena turned red on a viewer preview):** read the
  mesh's materials with `mesh.StaticMaterials[i].MaterialInterface`, then the material instance's tint parameters
  with `mi.VectorParameterValues[i]` (`.ParameterInfo.Name`, `.ParameterValue.R/G/B/A`), `ScalarParameterValues`,
  `TextureParameterValues` and the `Parent` chain (a `MaterialInstanceConstant` over a `Material`). Then, on the
  `StaticMeshComponent`: `local mid = comp:CreateDynamicMaterialInstance(0, comp:GetMaterial(0), FName('None'))`
  (slot index, the material to copy) and `mid:SetVectorParameterValue(FName('<parameter name>'), { r = 1.0, G = 0.03,
  B = 0.03, A = 1.0 })`; the instance is now the slot's material. Only that component changes (the shared asset keeps
  its colour); one instance per slot (the call takes the slot index; a mesh with several slots was not tried).
  **The colour table must use a lowercase `r` key and upper-case `G`, `B`, `A`:** `{ R = 1, G = .., B = .., A = .. }`
  leaves R at 0, the array form `{ 1, .., .., .. }` sets nothing (all 0), and all-lowercase sets only R (G, B, A stay 0); none
  of them raises an error. Read it back from `mid.VectorParameterValues[1].ParameterValue.R`;
  `mid:K2_GetVectorParameterValue(name).R` reads as nil even when it is set. The same quirk applies to every FLinearColor
  parameter (check it before trusting a colour: `G.canBuildColor` in DragBuild and the Elevator's ghost build `{ R = v.R, ... }`, so their
  green probably lost its R too; not checked).
  Names have spaces (`Shield Color`), so use the exact string. `SM_Heighliner_Pentashield_Arena_01` (one slot, 6237 x
  4643 x 30 cm, `/Game/DLC/B1C3/Environment/Architecture/Smug/Meshes/`) uses
  `/Game/Dune/Effects/Abilities/Pentashield/Materials/MI_VFX_Pentashield_SetDressing_01` (parent
  `M_VFX_Pentashield_SetDressing`): its only vector parameter is `Shield Color` (0.367, 0.393, 0.484, a grey-blue; the
  scalars include Color Power 3.9, Cross Width, Flow Speed, Noise Scale, Mask Power, plus the mask texture
  `T_VFX_ShieldFrame_Square_D`). Setting it to (1.0, 0.03, 0.03) made the whole shield, glow and swirl, glowing red
  (the user saw it in the viewer). To find which parameters other props have, run the same read on their material.
- **Spawned meshes in a translucent material draw magenta through Nanite:** set `bDisallowNanite` and
  `SetForceDisableNanite(true)` before `SetStaticMesh` (building meshes keep their non-Nanite geometry). The build
  preview look: a dynamic copy of `MI_Building_Materialization_Brush` with `ColorWithStability` and
  `ColorWithoutStability` = `BuildingSettings.m_CanBuildHologramBrushColors[1]`.
- **Flying:** `CharacterMovement.bCheatFlying = true` + `SetMovementMode(5)`; the game never takes it back.
  `TotemUtils:GetLocationLandclaimTotemImmediate(ctx, location)` is a 3D claim test (about -120 m to +222 m around a
  console with MorePlots' levels), `BaseManagementPermissionUtils:IsActorAllowedToAccessLandclaimImmediate(totem,
  pawn)` says whose it is.
- **Costs:** `CDT_BuildableGroupData[row group].m_BuildableTierData[row tier].m_PlacementCosts` × the world's
  `BuildingCostMultiplier` (`Saved/Config/Windows/ServerCustomSettings.ini`). The build menu's amounts arrive through
  `ClientUpdateAvailableBuildingResources` (base storage counts while the preview is inside the claim).

### Build from storage, and every base's storage (researched 2026-12-03 for StorageSorter 0.8, live and in the exe)

Probes: `StorageSorter/research/probe_network.lua` (read-only), `supply_tick_live.lua` (one tick of the mod's own `supply.tick`: dry unless `S.supplyLive` is set).
- **Every base is loaded, wherever the player is.** At the user's second base, 2.7 km from the first: both consoles
  (`DunePlaceableTotem`), and the far base's 53 storages and 292 stacks read through the FGL item accessor, none
  unreadable. So the sorter's moves (cheat move, split, join) can reach any base's storage from anywhere.
- **What the game builds from:** the pawn's `m_DuneBuildSystemComponent` (`BuildingPlayerCharacterComponent`) has
  `m_ConnectedTotem` (@712: the console whose land the preview is in; none outside a claim) and
  `m_AvailableResourcesHandler` (@584, `BuildingSystemAvailableResourcesHandler`): `m_SubscribedResourcesTotem` (@336),
  `m_SubscribedResourcesReferencePlaceable` (@344, the console too) and `m_SubscribedResourcesInventories` (@360, an
  array of `ItemInventory`): the backpack, `RadialMenuShortcutInventory` (hotbar), `EquipmentInventory`, the console's
  own `ContainerInventory`, and the base's chests: exactly what the build menu counts. Functions:
  `UpdateAvailableBuildingResources()`, `ServerSubscribeAvailableBuildingResources(ConnectedPlaceable, QueryType,
  ItemTemplateIdsToSubscribe, bNeedsCircuitUpdate)`, `ClientUpdateAvailableBuildingResources(..., AvailableResourcesType,
  AvailableResourcesAmount)` (the answer DragBuild hooks).
- Behind it is an **inventory circuit** system (exe strings: `FInventoryCircuitElementComponent` on placeable entities,
  `EHasRequiredMaterialsInInventoryType` None/BuildingAction/PlaceableAction/PlaceableAndCircuitOnlyAction/
  HardCapInventoriesAction, `PlaceableActionSetInventoryCircuit`, a fabricator's input and output circuit combo boxes,
  `AddNearbyPlaceableToInventoryCircuit`). Making the native check read other bases would mean patching FGL internals;
  StorageSorter instead brings the materials into the base being built (`Scripts/supply.lua`).
- **The selected piece:** `m_BrushHandler.m_BuildableBrush.m_BuildableType.Name` (`BuildableBrush` @856, so placeables'
  `PlaceableBrush` too) and `m_BrushHandler.m_BuildingMode` (0 structures, 1 placeables). No deployable flag on the
  brush or the row (`PlaceableDataRowBase` has none).
- **Costs:** row (`CDT_BuildingData` or `CDT_PlaceableData`) → `m_BuildableGroupType` + `m_BuildableTier` →
  `CDT_BuildableGroupData` `m_BuildableTierData[tier].m_PlacementCosts`, times the world's
  **`/Script/DuneSandbox.Default__UserServerCustomSettings.BuildingCostMultiplier`**. That class default holds the
  loaded world's settings (its `SOLO/ServerCustomSettings.ini`; the game rewrote both that file and
  `Config/Windows/ServerCustomSettings.ini` from it when the world loaded). The user's world is at **0.2** since
  2026-12-03 (it was 1.0 for DragBuild's research): the Spice-Powered Generator's 220 Cobalt Paste, 210 Spice Melange,
  150 Silicone, 80 Complex Machinery, 40 Advanced Machinery and 340 Plastanium showed as 44, 42, 30, 16, 8 and 68.
  Fractions (18 × 0.2) not yet seen: both mods round up.
- **The build HUD** is `W_BuildableSelectionMenu_C` (`BuildableSelectionMenuWidget`; the visible one is the HUD
  layer's): `m_OwnsRequiredMaterialsVBox` and `m_MissingRequiredMaterialsVBox` hold `W_BuildableRequiredMaterialEntry_C`s
  whose `m_MaterialName` / `m_MaterialCost` texts read "Silicone Block" / "30 (2)" (cost, then what is counted).
- **Volumes (settled 2026-12-03 evening):** placed chests have **no volume tracker** (`ItemInventory.m_VolumeTracker`
  null, so `game.freeVolume` is nil for them). The save keeps the nominal 750 (`inventories.max_item_volume`). The
  game's windows let a storage hold `m_MaxItemVolume` x the world's `InventoryVolumeMultiplier` (10): 2250 in a
  "750" chest, 5080-volume stacks in "4000" containers. **The cheat move checks `m_MaxItemVolume` alone**, so
  those stacks could not be put back from code (the Storage Terminal's first test kept 306 stacks). Raising the
  target's `m_MaxItemVolume` to nominal x multiplier for the one move, and restoring it right after, works (193
  stacks home, each in its own storage, all item totals checked against an autosave): `game.lua` `move` does it
  for placed storages (rows in `STORAGE_ROWS`; never the player's inventories), and `G.fits` counts the same room.
- **The save per stack:** one `items` row (`inventory_id`, `stack_size`, `position_index`, `template_id`). A whole
  stack moved changes its `inventory_id`; a split makes a new row. `tools/save_items.py <template>...` lists every stack
  of some items by base (on a copy of the save), to check a transfer was saved on both sides. The game writes the
  database every 20 s (`LogLowLevelPersistence: SaveDatabase - Database saved to disk`).
- **First live transfer (2026-12-03 13:47, `StorageSorter/research/supply_tick_live.lua`, one tick of 0.8.0's first
  build):** 42 Spice Melange, 28 Silicone Block and 8 Advanced Machinery brought 2.7 km for a Spice-Powered Generator;
  the build menu counted them at once, and the save had them on both sides 6 minutes later with every total unchanged
  (6224, 18003, 9903; each item id once). But two stacks' rests could not go back: their Medium Storage Containers
  were **over their volume** (18001 Silicone + 2713 Duraluminum = 4242 of 4000; a packed "Components") and took
  nothing back once a stack was out. The new base's empty "750" chests refused the 1797-volume rest too, and an
  over-full chest (1775 of 750) refused a 3-volume stack: **the cheat move holds storages to their nominal
  `m_MaxItemVolume`**, while the game's own windows allow that times the world's `InventoryVolumeMultiplier`
  (`UserServerCustomSettings`, 10 here: "750" chests held 2250). Corrected the same day; see "Volumes" below.
  The rests waited in the trading inventory until the user's 0.7.1 sorter sorted them (`G.leftovers`) into other
  containers of the old base, seconds later. 0.8.0 sends a rest home right after the split, with the real room (see
  "Volumes"), and if refused, into another storage of its base (`homes`).

### Crafting windows, and opening storage windows from code (live 2026-12-03, for StorageSorter 0.8)

- **A station's window** is `W_PlaceableWindowMenu_C` > `W_FabricatorMenu_C` (`ItemCraftingStationWidget`:
  `m_CraftingPanel`, `m_Placeable`, `m_PlaceableTabbedWindowWidget`) > `W_FabricatorPanel_C` (`CraftingPanel`):
  `m_CraftingComponent` (the station's `ItemCraftingActorComponent`, owner = the placeable, its totem = the base),
  `m_RequiredResourcesPanel` (`W_RequiredResourcesPanel_C`: `m_Title` "Healkit Mk6"; `m_Slots` 8
  `W_CraftingLinearSlot_C`, those in use with `m_FilledContainer` visible: `m_NameText` "Plant Fiber", `m_ValueText`
  "10 (0)" = need (counted); Water's "105 (99,054)" is the base's water), `m_RecipeSelector` (`m_RecipeTree`
  W_ItemCraftingRecipes_C), `m_RecipeGuiDataClientCache`
  (a map keyed by `EItemCraftingRecipeId`: the station's 43 recipes). Tabs: the station, Storage, General Settings.
- **The recipe chosen:** `CraftingPanel:OnRecipeSelected(CraftingRecipeIdAndQualityKey { RecipeId { Name }, QualityLevel })`
  fires on every choice (hookable; calling it from Lua selects a recipe for the wheel, not the list's highlight).
  Recorded: opening the window, changing tab **or category** selects `None` and then the first recipe in the same
  frame; a click sends just the recipe; clicking the recipe already selected sends nothing, and so does a greyed-out
  Craft or Craft Amount button. The title adds the count for recipes making several: "Melange Spiced Liquor [x5]".
  Rows of `/Game/Dune/Systems/Crafting/DT_ItemsCraftingRecipes`: `Recipe.Outcome` (map: item template ->), `Recipe.
  IngredientsPerQuality[grade].Ingredients` (template -> { Amount }); the window shows the amounts times the world's
  `UserServerCustomSettings.CraftingCost` (0.5 here: 20 -> 10, 5 -> 3), and water from the base's cisterns (every
  recipe of the Advanced Survival Fabricator needs some: 25 to 1200). The craft amount box opens only when one craft
  can be paid (the user).
- **The window's counts are a native map** (found by searching the memory reachable from the window for item names):
  `AvailableCraftingResourcesPlayerCacheSubsystem` (class size 352) **+128** holds a `TMap<EItemTemplateID, int32>`:
  a `TSet` of 20-byte elements (FName key 8, count 4, HashNextId 4, HashIndex 4); header: data, num, max (+0); allocation
  bits inline (+16..31: `TInlineAllocator<4>`), their heap pointer (+32), NumBits (+40), MaxBits (+44); FirstFreeIndex
  (+48), NumFreeIndices (+52); hash: inline bucket (+56, `TInlineAllocator<1>`), heap pointer (+64), HashSize (+72).
  The key hash is not FName's usual one (no common hash matched 31 samples). The server sends the whole map when a
  window opens and the client **replaces** its map with an exact-size copy (28 of 28, no slack: an ingredient the base
  has none of has no entry), then follows deltas: items the cheat move puts in a base's storage are added, items it takes
  out are not subtracted (a stack moved out and back counted twice), so the counts drift with code moves. The memo of
  the last request (`m_CraftingComponentInLastRequest` @216, `m_TotemFromLastRequest` @224) stops a reopened window
  from asking again; clearing it and switching the window's tab away and back makes it ask (and selects the category's
  first recipe, as the player's own switch does).
- **Writing the map works, and is safe:** written counts show at once after a redraw (`OnRecipeSelected(None)` then the
  recipe, in one frame: nothing flickers), and Craft Amount and Max enable from them. **The server still crafts from
  real items only:** with the window claiming 3 crafts and 1 real, Max [3] and Craft Amount 3 did nothing (no craft, no
  item lost, no message), the craft state stayed idle. New keys go in with the set relinked into ONE bucket (HashSize 1;
  a lookup walks all elements), which the game rehashes with its own hash on its next add (seen: 33 elements, 32
  buckets, our keys found). Writing a key over another item's element was a mistake: the window counts more than the
  shown recipe from this map (the crafted item's "Owned"), and a Healkit entry written over showed "Owned (-3)".
  Growing the elements uses the game's allocator: UE4SS exports `RC::Unreal::FMemory::Realloc(void*, size_t, uint32)`
  (forwarding to the GMalloc it finds at start-up), given to Lua as `NativeRealloc` by the StorageSorter bridge.
- **What the game counts** for a station: the base's storage and the backpack (34 Melange Spiced Liquor in the backpack
  counted), not the hotbar (130 Healkits there, no entry).
- **Orders:** Craft (`CraftingPanel:OnCraftButtonUsed`), Max (`OnCraftMaxButtonUsed`) and the craft amount box
  (`AmountSetterDialogContent:OnValueChanged(float)` while it is set, `MetaDialogWidget:HandleConfirmButtonClickedEvent`
  on confirm) all run before the game uses anything: a pre-hook that moves materials into the base makes the order
  succeed (3 Healkits crafted from materials 2.7 km away, live). No `ServerPerformAction` is sent for crafting: the order
  goes another way. A greyed-out button sends nothing. The user's character has a perk that sometimes crafts extra
  (3 ordered, 5 made once).
- **Keys bypass the window's button functions:** a Craft Amount opened with its key, set and confirmed by keys called
  none of `OnCraftAmountButtonUsed`, `AmountSetterDialogContent:ConfirmDialog`, `MetaDialogWidget:
  HandleConfirmButtonClickedEvent` / `OnConfirmCurrentButton` (only the slider's `OnValueChanged` and `DuneSliderWidget:
  SetValue`); mouse clicks do call them. So no reflected function precedes every order: StorageSorter lends ahead.
- **`CraftingPanel:UpdateRequiredResourcesSection(true)` re-reads the map** and redraws the ingredients, the three
  buttons and the "Insufficient resources" warning, with no selection change (a count set to 0 and back disabled and
  enabled Craft, Craft Amount and Max). A post-hook (UE4SS `RegisterHook(path, pre, post)`) on `OnRecipeSelected` sets
  the counts in the same frame the game draws a recipe. Clicking the recipe already selected sends no event; the
  window's title (its item) and the station's recipes (`m_RecipeGuiDataClientCache` keys) identify it anyway.
- The client map **does not react to cheat moves**: a lent stack moved out of the base and back left the count as it was
  (sampled for 3 s). The list's hover previews take an `ItemCraftingRecipeGuiData` (not filled from Lua yet).
- **A crash in Nanite streaming** (`FStreamingManager` `UpdateLRU`/`PrioritySort`, a background worker reading 0x8)
  ended a session at 20:56 with the game idle, a crafting window open and a development harness redrawing it (selection
  `None`, then the recipe) twice a second for six minutes. Not explained; the redraws are gone (the light redraw above).
- **The game's own updates land late and are applied on top:** after a cheat move into or out of a base, the client
  map changes 0.4 to 0.8 s later by the moved amount (a lent stack counted twice, one sent home shown as gone; the
  window's buttons and "Insufficient resources!" follow at once). Seen and undone in the frame it lands by comparing
  the map's bytes every frame (0.06 to 0.11 ms a frame); the counts are then computed again from the storages, since the
  change may be real (a craft). The recipe list judges every recipe from the same map (natively; `ItemCraftingRecipe
  GuiData` has no reflected fields), so StorageSorter writes all-bases counts for every ingredient of the station's
  recipes: switching recipes then changes nothing in the map, and the list stays still.
- **A cheat move merges with a stack of the same item in the target inventory, keeping the moved stack's id** (468
  lent Thermoelectric Coolers into a storage with the base's own 5: one stack of 473 under the lent id). Sending that
  stack home took the base's 5 along. Loans now go where the item isn't when possible, record the base's part of a merge,
  and send back only the rest (a split through the player's staging inventory, at most two a tick).
- **A unique schematic recipe can be blocked with every count sufficient** (Omni Focused Dew Scythe: warning on, Craft
  off; probably its charges, `CraftingPanel:OnAvailableChargesChanged`): StorageSorter reads the Craft button
  (`m_ItemCraftOneButton:GetIsEnabled()`) before lending.
- **Loans must be recorded on disk:** three restarts of a development harness each started a fresh loan list in memory
  and left their predecessors' lent stacks at the new base (all found and sent home). StorageSorter writes each loan to
  `craftloans.txt` before it moves (database id, origin storage, bases) and sends any left over home next session.
- **Ingredients are counted per base by the server's** `ListenAvailableResourcesAction` (one per open window; +288 a
  map of the same layout with the base's counts; `m_RelevantTotem` @376, `m_CraftingComponent` @392).
- **Any storage's window, from anywhere:** `DuneHUDBase:ShowUIWindow(41 = EWindowWidgets::LootContainer, data)` with
  `data = StaticConstructObject(CustomLootContainerWindowData, hud)`: `m_Inventory` (the storage's `ItemInventory`),
  `m_InventoryNameOverride` (FText), `m_LootableActor` (the storage), `m_TetherSource` (the pawn). Opened on a container
  115 m away and on one 2.7 km away (the other base), the user dragged stacks out and back: both worked and were
  saved (`StorageSorter/research/open_storage_window.lua`). A drag splits a stack: 6182 Spice Melange came back as
  5539 + 643. Not used in 0.8 (the Storage Terminal gathers into a real inventory instead), but it is the way to show
  any one storage.

### A search box in a storage window (live 2026-12-06, for StorageSorter 1.3)

The Storage Terminal's window (an ordinary storage window of a placeable) has no search box; the game's own one can be
made from Lua and put in it, and typed text read back. Scripts/searchbar.lua does it (tests/searchbar_test.lua); the
research scripts are in `StorageSorter/research/` (`lib_tree.lua` walks a widget tree, `inject_bar.lua` is the first
recipe, which put the box in the row above the list).

- **The window:** `W_PlaceableWindowMenu_C` (a `DuneTabbedWindowWidget`; tabs STORAGE, GENERAL SETTINGS; its
  `m_MenuWidgetSwitcher` held one child) > `W_PlaceableCircuitInventory_C` (`PlaceableInventoryWidget`; **`m_Placeable`
  is the actor**: the way to tell whose window it is; `m_ContainerView`, `m_InventoryView` = the list on the right and the
  backpack on the left, both `W_InventoryGridView_C`). The tab's right column: row `CircuitBoxright` (two hidden
  `W_ComboBoxString_C` and the placeable's icon), then the list. A tab opened for another placeable (a chest) is the same
  class: compare `m_Placeable` with the terminal.
- **The list's header:** `m_ContainerView.m_GridView` is a `W_InventoryGridViewWithHeader_C` (its own `m_GridViewSecondary`
  is the collapsed "LOADOUT" one; a Blueprint variable of the view, so `view.m_GridView` works from Lua). It is a grid
  panel "SecondaryContainer": row 0 `Header_Sizebox` (width override 580, no height override) holding `HeaderVBox`, row 1
  the items (`GridBackground`), row 2 the bottom scroll arrow; the header scrolls with the items (it is inside the scroll
  box). `HeaderVBox` and `Header_Sizebox` are properties of the widget. `HeaderVBox` has two children: `W_GridHeader_C` (the
  title row, "Storage Terminal 4,163", 40 px) and `W_ScrollArrow_C "W_ScrollArrow_Top"`, **hidden but still taking 32 px**.
  Adding the box with `HeaderVBox:AddChildToVerticalBox(bar)` and collapsing the arrow (`SetVisibility(1)`) puts it right
  under the title, 92 px of header instead of 72 (the user's pick: "under the Storage Terminal box, right before the
  items"; the first try, in `CircuitBoxright` above the list, was fine apart from its position).
- **The box:** `/Game/Dune/GUI/Widgets/Components/W_TextInputSearchBar.W_TextInputSearchBar_C` (`TextInputSearchBarWidget`:
  `SetInputFieldText(FText)`, `SetInputFieldHintText(FText)`, `GetInputFieldText()` -> FText, `CleanSearchTextInputField()`,
  `OnSearchTextInputChanged(FText)` (hookable), `GetTextInputFieldWidget()`; `m_TextInputField` = `W_TextInputField_C`, whose
  own `m_TextInputField` is the `EditableTextBox`). It shows a magnifier, the hint, an X that empties it and a little `[-]`
  to its left. **It is a Blueprint class that must be loaded:** UMG classes are `WidgetBlueprintGeneratedClass`;
  `StaticFindObject` on the path fails until something loads it (and again after a GC), `LoadAsset(<the path with its `_C`>)`
  returns the class. It is made with `StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary'):Create(pc, cls, pc)`
  (world context, class, owning player; `FindFirstOf('PlayerController')`). 475 x 40 px.
- **Typing:** a click puts the keyboard in the box (`EditableTextBox:HasKeyboardFocus()` true). Typed with the mouse over
  an item, keys are typed, not taken by the item (the user); F and E typed in it left the window open and took nothing
  ("fueleeeeeee" in the box). `SetKeyboardFocus()` on the inner `EditableTextBox` gives it the keyboard (read back true).
- **Reading it costs nothing:** `FindAllOf('W_PlaceableCircuitInventory_C')` 0.3 ms, a whole lookup (tab, header, box,
  text) 0.36 ms; the terminal does it every 100 ms tick, with nothing kept between ticks: the window is looked up each
  time, so the box of a closed window is never read, and one already in the header is found, not made twice.
- **A window's life** (log of a watcher in the game, 2026-12-06): `W_PlaceableWindowMenu_C` is one object that stays and
  only turns `IsVisible()` false and true; the storage tab is **made new at every opening** (`..._2147273188`, then
  `..._2147221775`, `..._2147218338`: the numbers count down, newer = smaller) and **is gone from `FindAllOf` the moment
  the window closes**: no lingering object to mistake for the open window (a widget detached by hand lingers about 80 s,
  below). A new tab has no box. So "the visible tab whose `m_Placeable` is the terminal" is always the open window's.
- **Works in game** (StorageSorter 1.3.0, the user's checks of 2026-12-06 all passed: typing filters, keys with an `e`
  typed on, the X, GENERAL SETTINGS and back, closing and reopening, closing during a search, Take All under a search).
  The log has no "no search box" and no "given back" line: the list changing under the box never took its keyboard
  (the code that gives it back stayed a safety net).
- **Lua cannot call** `GetWidgetFromName` / `FindWidget` (not reflected functions: "attempt to call a TrivialObject value").
  Walk `GetChildAt` through panels and `WidgetTree.RootWidget` through user widgets (`lib_tree.lua`), or read the Blueprint
  variables (`tab.m_ContainerView.m_GridView.HeaderVBox`). `GetCachedGeometry():GetLocalSize()` gave 0 x 0 for every widget
  (not usable); `GetDesiredSize()` works after the next layout pass (a moved widget reads 0 x 0 for a moment).
- **A widget taken out of its parent (`RemoveFromParent`) stays a valid object for about 80 s (until the next GC) but
  `IsVisible()` turns false** (seen on the first box after it was moved): `valid()` alone does not say a widget is
  still in a window.

### The vehicle service: repair, rockets, refuel (live 2026-12-08, for StorageSorter 1.5.0)

The Vehicle Service Crane (WiseCore row `WC_VehicleCrane`, a Spice Silo placeable) gates it; the service runs in the sorter's
rounds, for every vehicle parked in the crane's base (`vehicles.lua` says when one is due). Everything below was seen live.

- **The crane's look:** one model part (the MotorCrane base) from the piece table; the arm, claws and three props are added at
  run time (`AddComponentByClass` + `K2_AttachToComponent`, like the Elevator) and are not saved, so a scan adds them again.
  All six meshes carry their own collision: every part gets the model's collision profile and `SetCollisionEnabled(3)`. The
  game adds `_MD` companion components beside each part; they stay non-colliding. Emptying `m_InteractionsComponent.m_InteractionList`
  removes Use, Manage and Quick Deposit, but the game then also hides the piece's title: it needs one line, so the crane keeps one
  borrowed prompt line (EnterTurretSeatInteraction, no effect) whose text is its status.
- **Repair:** writing the module record's float raw does NOT persist across a relog. What does: while the player is on foot,
  `pc.Pawn = parkedVehicle`, `DuneCheatManager:SetVehicleModuleRelativeDurability(uid, rel)` (a cheat manager built once with
  `StaticConstructObject(cls, pc)`), `pc.Pawn = character` again, all in ONE Lua call (game thread: no tick between). The setter applies
  on the next tick; several modules in one swap work; a module at 0 also needs `vehicle:MulticastOnVehicleModuleRepaired(uid, rel)`.
  A Welding Wire is 25 raw points. The wires are deleted from the storage with the game's own `InventoryActionDeleteItem`
  (`m_Inventory`, `m_ItemIndex`, `m_Quantity`, `m_ItemAddReason` 15, `m_InventoryChecksum`, `m_ItemDatabaseId`) through
  `PlayerActionSystemHandler:ServerPerformAction` with the owner actor's `Role` byte (offset read by reflection) set to 1 around the call.
- **Ammunition:** a vehicle with a gun has a component `AmmoInventory_<n>` (class `VehicleModuleInventory`, `.m_Inventory`); one
  without has none. Stacks move with the ordinary move. Which gun it is (2026-12-23): the component's `m_VehicleModuleUniqueId` is the
  `UniqueID` of a record in `m_VehicleModules.m_Items`, and `vehicle:GetModuleIdFromModuleRowIndex(record.ModuleRowIdx).Name` is the
  part's row (`TankFire_6`, `BuggyLauncher_6`). What it fires is `StaticWeaponData.m_AmmoInventoryItem` of its frame row in
  `DT_WeaponsAndMods_Vehicle`: `RocketAmmo` for every launcher, `Napalm` for the tank's flamethrower, `HeavyAmmo` for its dart guns (a part's
  row does not name its frame row). An unmodded stack is 250 rockets, 1000 gel, 1000 heavy darts.
- **Refuel:** `DunePlayerController:ServerRefuelVehicle(vehicle)`, called with the player next to the vehicle (`withPlayerNear`; it
  works for a vehicle 393 m away), takes ONE Vehicle Fuel Cell per call (`FuelCanister` 200, `FuelCanister_Medium` 400,
  `FuelCanister_Large` 800), the one with the least fuel, ONLY from `BackpackInventory_Inner` (not the bank, not the trading
  inventory, not a sub-inventory), drains it at the vehicle's `m_RefuelRate` and deletes it when empty. It says
  `DunePlayerCharacter:ClientOnPartialVehicleRefuelFinished(NewRelativeFuel)` (< 1.0: call again) and `DuneVehicle:ClientSfxRefuel`; a full
  tank says nothing. A cell's amount: `FglGetFuelContainerComponent` (out wrapper: current at +48, capacity at +52). The vehicle's own fuel
  cannot be read from the actor, but while the player SITS in it the visible `PlayerStatusWidget.m_CachedCurrentFuelPercentage` is its
  fraction (bike and thopter alike; the HUD's absolute numbers are scaled by about 79). Engine start costs a hair of fuel.
  The player's own cells are therefore parked in a storage of the base (a player's `BackpackInventory_Inner.SubInventory_<n>` is not
  always there), the base's cells staged one at a time, and all put back with `InventoryMoveItem(id, inventoryEntity, slot)` (an exact
  slot; the entity id at the reflected `EntityId` offset, never a fixed one: a wrong one put a cell in the user's bank without a
  word). Item ids are handed out again at every load, so the journal (`fuelcells.txt`) holds template, amount and slot, and a
  recovery matches by template and the CLOSEST amount.
- **Pitfalls met:** a method call on a null object crashes UE4SS and `pcall` does not catch it (`pc.Character` is null while the player sits;
  check `IsValid()` first); a DevBridge call keeps no state (globals are gone in the next call), so a multi-tick test is one call with its
  own `LoopInGameThreadWithDelay` and a log file; the rounds must not sort what a session holds (the parked and queued cells).

### Quick Deposit: the game's own, and ours for the Terminal and Dump (live 2026-12-10, for StorageSorter 1.6.0)

- **Every storage has the F line.** The Small Storage Container, Storage Container and Medium Storage Container (and so the
  Storage Terminal and every other WiseCore piece built on the Small one) list `OpenPlaceableGUIMainInteraction` (E),
  `BP_StoragePlaceableQuickDepositInteraction_C` (`InteractHoldQuickDeposit`, a tap of F) and
  `OpenPlaceableGUISecondaryInteraction` (hold F). (The hidden build-menu copies of the classes, at the world origin, list
  Use and Manage only: that was once taken for the placed pieces.)
  The line shows on an empty chest too, so no `CanActivateInteraction` override is needed.
- **Seeing a tap:** a post-hook on `/Script/DuneSandbox.Interaction:OnCompleteInteraction` (the base function; it is called for
  the Blueprint subclass), `self:get():GetClass()` named `...StoragePlaceableQuickDeposit...`, `GetTargetActor()` the chest.
  The game's own deposit has run by then. `Scripts/prompt.lua installQuickDeposit`.
- **The game's deposit action** `PlaceableActionStorageQuickDeposit` has one field of its own, `m_Placeable` (+208), and
  PlayerAction's `m_Instigator` (+112); its class has no functions of its own. Built like `PlaceableActionRecycleItem`
  (`StaticConstructObject` on the `PlayerActionSystemHandler`, `m_Instigator` = the controller, `m_Placeable` = the chest, sent
  with `ServerPerformAction`) it worked: standing 3.3 m from an Ammunition Chest it moved the backpack's 6127 Heavy Darts and 3846
  Light Darts into the chest's stacks (merged, 11712 and 11071). Fired at the same chest from 22 m it moved nothing and the game
  logged nothing: it is **range-gated** like the Recycle action, so it cannot serve a network. The sorter's own moves (the cheat
  move, merges through the trading inventory) work at any distance, and are what Quick Deposit on the Terminal uses.
- **"No Matching Items" (researched live 2026-12-10, NOT shipped):** the red entry on the HUD's left (with the info ring's diamond)
  is a pooled `W_InfoRingErrorNotificationEntry_C` (`ErrorMessageNotificationEntryWidget`: `m_ErrorMessage` the text block,
  `m_Background`; two of them). It is raised by native code, not by a UFunction: hooks on `NotificationEntryWidget:OnNotificationDataSet`
  / `HUDNotificationEntryWidget:BP_UpdateView` never fired for it (only BP subclasses that override them, such as
  `W_ToastNotification_C`, are hooked that way). A 16 ms poll after a tap (`StorageSorter/research/record_notifications.lua`)
  showed its life: within 16 ms of `OnCompleteInteraction` the entry has its text (the text stays after use, so it proves nothing),
  47 ms later `GetVisibility()` goes Collapsed (1) -> HitTestInvisible (3), `RenderOpacity` 0 -> 1 over 1.0 s, `GetTimeLeft()` 3 s
  counting down, opacity 1 -> 0 over 0.5 s, Collapsed again. The message key `NoMatchingItems` is one of the interaction message keys
  with `InventoryFull`, `StorageFull`, `VehicleInventoryFull` and the toggles (`WalkModeToggleOn`...), from
  `EStorageQuickDepositResult::NoItemsToDeposit` of the deposit action's response (`PlaceableActionResponseStorageQuickDeposit`:
  `m_ResultType`, `m_TransferredItemIDs`, `m_TransferredItemAmounts`, `m_HardCapItemInfo`). "Walk Mode On/Off" is another notice of the
  same red list.
  - **The list:** `ErrorMessageNotificationListHUDWidget.m_NotificationList` is a `NotificationListView` (a `ListView`) of
    `ErrorMessageNotificationData` items (`GetNumItems`, `GetItemAt`, `RemoveItem`, all reflected); the pooled entries show them. An
    item leaves the list when its entry's fade-out is done, and the lines the HUD draws from the list to the player (a Y of lines and
    dots) stay while it holds one.
  - **Tried and dropped (the user asked for 1.6.0 back): hiding the notice on a Terminal or Dump tap.** (1) `SetVisibility(Collapsed)` on
    the entry that shows: the entry's life never ends, its item stays in the list for good (`GetNumItems()` 1 with both entries
    collapsed) and so do the lines; later notices could not show either. (2) `ListView:RemoveItem(item)` on the items that came after a
    snapshot taken in a pre-hook of the tap: cleaned the stuck items live (1 -> 0) but was never seen working on a fresh notice, and the
    user saw the message missing for normal chests too (not found why: the stuck item of (1) may still have been in the list).
  - Count ticks, not `os.clock()` seconds: `os.clock()` is process CPU time here (about 1.4x the game's own timers).
- **The player's inventories** (`FindAllOf('ItemInventory')` with the pawn's name in the path): `BackpackInventory` (60 slots, 3500
  volume, no sub-inventories), `RadialMenuShortcutInventory` (the hotbar, 8), `EquipmentInventory` (10),
  `EmoteRadialMenuShortcutInventory` (8), `PlayerBankInventory` (500, with two sub-inventories), `P2pTradingInventory` (10),
  `AbilityInventory`, and empty ones (Delivery, Inbox, Transactional...). The game's own Quick Deposit never takes the hotbar
  (the user). Probes: `StorageSorter/research/probe_quick_deposit.lua` (class fields, interaction lists, inventories),
  `probe_deposit_overlap.lua` (where the network holds what the player carries), `fire_quick_deposit.lua` (WRITES: fires the
  action at a chest, then reports what moved).

### Item favorites: tooltip, ids, the game's deposit, the Recycler list (live 2026-12-10, for StorageSorter 1.7.0)

- **Identity.** An item's **database id** (8 bytes in its static data at +112, `game.item(pawn, id).db`) is what lasts: 13 of 13 backpack
  items kept it across a game restart, while every entity id was handed out again. A stack that is split keeps its database id on the
  original part and the new part gets a new, higher one. Slots and entity ids must not be used as the key.
- **The tooltip** is one reused `W_InfoCard_C` (`InfoCardWidget`). Its footer, `m_FooterList` (a WrapBox), holds the action lines
  ("X Drop Item", "Split", ...), each a `W_InputActionView_C` (the card's `m_InputHintClass`), rebuilt by
  `InfoCardWidget:UpdateActionWidgets` (a post-hook sees the new footer). Which item the mouse is on:
  `InfoCardInputHandlerInventoryBase:OnHighlightedGameItemChanged(ItemEntityId)`, once per handler of the window, with 0 when the mouse
  leaves; the Recycler window raises none. A line made with `WidgetBlueprintLibrary:Create(pc, card.m_InputHintClass, pc)` and
  `footer:AddChildToWrapBox` is born collapsed (`SetVisibility(3)`). The key can be the game's picture
  (`/Game/Dune/GUI/Textures/Input/PCIcons/T_UI_InputPC<Key>_D`: letters, digits 0-8, Tab, Space, L_Ctrl, L_Alt, L_Shift, R_Shift, Enter,
  Escape, arrows; no F keys) in the switcher's index 1, or its name as text (`m_KeyName`, index 0). The game loads and frees these
  pictures as its menus come and go: a `Texture2D` found once is a dead object the next time the inventory opens (live 2026-12-11:
  the line had the picture right after the game loaded and only the key as text "[Y]" afterwards; the old code cached the object and
  its failure), so look it up (`StaticFindObject`, then `LoadAsset(full)` and again) at every line made. `LoadAsset` wants the FULL object
  name (`/Game/Dune/GUI/Textures/Input/PCIcons/T_UI_InputPCY_D.T_UI_InputPCY_D`): with the package path alone it returns and loads nothing
  (read live 2026-12-11), and the key pictures are NOT in memory while a storage, refinery or fabricator window is open, so the first fix
  (path only) still showed "[Y]" there. The game's own lines hold
  the key picture in `m_KeyIcon` (`Brush.ResourceObject`, vis 4) with `m_KeyIcon2` Collapsed; a line made by hand and given no picture
  keeps the class default `T_UI_InputXbox1A_D` in both, with `m_KeyIcon` Hidden. `research/watch_footer_keys.lua` logs the footer's
  lines. The game has its own favorite
  WEAPON ("Set Quick Swap", `ToggleFavoriteWeapon`), unrelated.
- **The game's own Quick Deposit** (F on a chest): the deposit happens about two ticks (16 ms each) AFTER `Interaction:OnCompleteInteraction`
  of `BP_StoragePlaceableQuickDepositInteraction_C` runs (the hook's before and after fire in the same tick), no
  `PlayerActionSystemHandler:ServerPerformAction` is seen, and only the BACKPACK changes (hotbar and equipment untouched).
  `research/watch_native_deposit.lua` records it without moving anything. It cannot be told to skip an item, so StorageSorter sets the
  favorites aside in the trading inventory in the interaction's pre-hook and returns them once the backpack has changed and stayed still.
- **The Recycler window** (`W_RecyclerMenu_C`): its `m_ItemList` (`W_RecyclerList_C` < `RepairStationListWidget`, with
  `m_InventoriesToConsider` = the backpack and the Recycler's container, `m_LastSelectedItemData`) holds a `W_ListView_C` (a `DuneListView`,
  which is not a UMG ListView) whose `m_ListView` (`DuneInternalListView`) is the real list. Its items are `RepairStationListEntryData`
  with a `GameItemStaticData` at +216 (the same database id and template as the backpack's item). `m_ListView:RemoveItem(data)` takes the
  entry off the screen. The window opens with the first entry selected, and the Recycle buttons act on the selection, which a removal
  does NOT change: `wrapper:SelectFirstEntry()` selects the first one left (both `m_LastSelectedItemData` and `BP_GetSelectedItem` follow);
  with none left `m_ListView:BP_ClearSelection()` and `list.m_LastSelectedItemData = nil` clear it. Closing and opening the window
  makes a new window object with every entry again and no hook fires for it (`DuneListViewItemWidget:BP_SetItemData` does not), so
  a 100 ms loop looks at every visible `W_RecyclerMenu_C` (`FindAllOf`, 0.33 ms; a closed one can linger valid but hidden).
  Probes: `research/classes_recycler_sell.lua`, `classes_recycler_native.lua`, `read_recycler_window.lua`, `read_recycler_entry_data.lua`,
  `read_recycler_db_ids.lua`, `recycler_remove_one.lua`, `recycler_selection.lua`.
- **The NPC vendor's window** (`W_VendingMachineWindow_C`, native `VendingMachineWindow`, seen at an NPC, Sell tab): `m_ShopListView` is a
  `DuneListView` of `W_ShopItemView_C` entries whose items are `ShopItemGuiData`, a class with NO reflected property or function. The
  window sells from three inventories (`m_InventoriesToFetchBuySellItems`: backpack, hotbar, equipment). At +144 of a `ShopItemGuiData` is a
  pointer to the item's `GameItemStaticData` (template FName +96, entity id +104, database id +112: `game.staticAt` reads it). What the
  Sell button acts on is the window's `m_CurrentSelectedItemData`; `RemoveItem` on `m_ShopListView.m_ListView` leaves it unchanged, and
  `m_ShopListView:SelectFirstEntry()` moves both it and the list's selection (an emptied list: `BP_ClearSelection` and
  `m_CurrentSelectedItemData = nil`). The Sell button (`m_BuySellButton`, a `W_StandardButton_C`) keeps the label and price of the item
  that was selected at open ("Sell (28,500)") even with the list empty, and `m_NoItemsToSell` (Hidden, vis 2) is not shown: the mod
  collapses the button (SetVisibility 1) and shows the text (4) while its own removals leave the list empty, and restores both when the
  list has items again. The Recycler has the same flaw: its preview panel (`m_RecyclerStation`, a `W_Recycler_C` < `RecyclerStationWidget` <
  `StationWidget` with `m_Title`, `m_EntryData`, the resources slots, fed by `StationWidget:OnSelectionChanged`) and its `m_RecycleButton` /
  `m_RecycleStackButton` keep showing the item selected at open when the list is left empty (screenshot 2026-12-10): hidden (2) the same
  way, the `m_OutputInventoryView` (`W_InventoryGridCraftCompletedView_C`, the BACKPACK side panel) is left alone. UE4SS visibility numbers: 0 Visible, 1 Collapsed, 2 Hidden, 3 HitTestInvisible, 4 SelfHitTestInvisible. DO NOT
  `ForEachProperty` on a UFunction (`StaticFindObject('/Script/...Class:Function')`): the bridge hung, then the game crashed (2026-12-10).
  Probes: `find_vendor_window.lua`, `read_vendor_window.lua`, `scan_shop_item_data.lua`,
  `scan_shop_item_entities.lua`, `scan_shop_item_pointers.lua`, `vendor_remove_one.lua`.
- **A probe crashed the game (2026-12-10 05:28 UTC):** `FindFirstOf('W_RecyclerMenu_C')` returned a stale object while the window was
  closed and `GetFullName()` was called without `IsValid()` first (`UObject::HasAnyInternalFlags` read 0x10). `valid(o)` before any
  method call, FindFirstOf results included; read the classes (not instances) of a window that is closed.
- **os.clock is CPU time here:** a debounce counted in it lasts seconds. `GameplayStatics:GetRealTimeSeconds(pc)` is wall time (frame
  resolution).

### A window of our own: the game's dialog with our content in it (live and in the exe 2026-12-25, for LandsraadHotline 1.1.0)

The code is `shared/window.lua` (WiseCore carries it since 1.1.9): a grid of icons, a list of wide buttons, or rows of text. All of them work
in game (the user, 2026-12-25).

- **Opening it:** `hud:ShowUIWindow(43, data)` with a `MetaDialogWidgetData` (made with `StaticConstructObject`) shows `W_MetaDialog_C`. Its
  `m_MetaDialogData` has the title (`m_TitlesArray[1]`), the line under it (`m_MessagesArray[1]`), the buttons (`m_ButtonEnableFlags`:
  confirm 1, extra 2, cancel 4) and the width (`m_Width` = 3 for `m_WidthOverride`). **An empty `m_MessagesArray` crashes the game**: the
  message line reads its first entry without a check. `m_Message` is not shown, so it can carry a text to know our own dialog by.
- **What goes in:** widgets made in the dialog's `WidgetTree`, added to `m_GenericContentScrollBox`. The dialog is up to 800 px high;
  `m_DialogueSizeBox:SetMaxDesiredHeight` changes that, and the game writes its own limit again at every opening.
- **There is ONE such window, and the game reuses it for its own questions.** What is put in stays in: take it out when the dialog closes,
  or it piles up and shows in the game's own dialogs.
- **An icon button** (`W_IconButton_C`) repaints its `m_Icon` from its own `m_IconBrush` when it goes on screen, so a picture set before
  that turns into a white square. Set it on `button.m_Icon` (`SetBrushFromTexture(texture, true)`) once the button is in the open window.
- **A wide text button** is `W_StandardButton_C` (`SetText(FText)`, 48 px high in a `SizeBox`), as the Mod Settings menu makes its own.
- **Pictures of building pieces:** the building tables name each piece's build-menu picture (`T_UI_IconPlac...`, 256 px or 128 px, in full
  colour: give the `Image` white, not the gold). `Elevator/Scripts/styles.lua` lists the 30 floors and rooftops.
- **Pictures of our own** (since WiseCore 1.1.9): PNG files read with `ImportFileAsTexture2D` while the window is open, 6 at a time, about
  every frame. 12 every 250 ms worked in game but took the Storage Sorter's 130 looks some three seconds, most of it waiting (the user,
  2026-12-25). The tile's brush keeps its texture alive.
- **A text's `WrapTextAt`** (px, a field of the text widget, no setter) breaks a long name into lines. Write it before the text is shown.
- **What a class really has:** `python3 tools/exe_class.py <name>...` lists the functions and fields declared beside each name in the exe.
- **Clicks:** a hook on `/Script/DuneSandbox.ButtonWidget:HandleClicked` gets every button of the game; know ours by their address.
- **Fonts:** `m_DialogTitle` is a `CommonTextBlock` and has a `Font`; `m_GenericContentMessageText` is a `CommonRichTextBlock` and has none.
  **A field that a class lacks reads as a stand-in, and writing that into a struct property crashes the game.**
- **The game's text gold** is `#c1995c`, linear 0.5333, 0.3185, 0.107 (`BP_TextStyle_BodyDefault`); highlighted text is `#ffda94`.

### Photographing a model of the game (live 2026-12-25, for the pictures of the looks; `tools/look_capture.lua`, `tools/look_pictures.py`)

- **A camera that sees one model only:** spawn a `SceneCapture2D`; on its `CaptureComponent2D` set `PrimitiveRenderMode` 2 (the list only),
  `bCaptureEveryFrame` and `bCaptureOnMovement` false, `TextureTarget`, `CaptureSource` and `FOVAngle`, then `ShowOnlyActorComponents(actor, false)` and
  `CaptureScene()`. `KismetRenderingLibrary:ExportRenderTarget(context, target, folder, name)` writes the file: an EXR for a 16-bit float target.
- **This game's numbers are not the engine's:** `ESceneCaptureSource` has one kind more (`SceneDepthAndVelocity` 5), so Normal is 7 and BaseColor 8;
  `CreateRenderTarget2D` takes two values more at its end (`CustomFormat` 0, `bForceLinearGamma`). Read an enum with `ForEachName` before using it.
- **BaseColor leaves skin white** (it is drawn by another path). `SceneColorSceneDepth` (3) has the real skin, hair and eyes when a lamp of ours lights
  them: a `PointLight` of 10000 candela at the camera, 6 m away, makes 67 of a white surface that faces it.
- **The depth is in the alpha** of source 3, in cm: the model is cut out with it. ffmpeg and ImageMagick cut that alpha down to 1, so
  `tools/look_pictures.py` reads the EXR itself.
- **Characters look along their mesh's +Y**, as the terminals do: turn them -90 degrees to look along +X. For one same pose: `PlayAnimation`, `SetPosition(0)`,
  `SetPlayRate(0)`, with `VisibilityBasedAnimTickOption` 0, since the player's own camera may not see them. Some 2.5 s let the textures come in sharp.
- **The first picture of a static model can be a rough one:** its fine geometry comes in only once a camera sees it (the container lacked the
  handle on its top). So one `CaptureScene()` goes first and is not kept, and the outline is taken from the last picture, the Normal one: where there
  is no surface it holds -0.577 in all three parts.

### Scaling models: even, per axis, and what cannot be done (live 2026-12-11, for ModelViewer and WiseCore pieces)

- **A spawned model** (a `StaticMeshActor` after `SetMobility(2)` and `SetStaticMesh`; the viewer's previews, the gate test's frame):
  `actor:SetActorScale3D({ X = sx, Y = sy, Z = sz })`. It scales around the actor's pivot, and each axis is the mesh's own (before the
  actor's yaw): for the door frame (145 x 1536 x 1403 cm, bounds X -72..72, Y -768..768, Z 0..1403) X is the thin side, Y the width and
  Z the height. Seen in game: Y x2 gave a frame twice as wide, its pillars twice as thick too. `component:K2_GetComponentScale()`
  reads the applied scale back (0.20 0.40 0.20 for Y x2 at 20%).
- **The size afterwards** is the mesh's box times the scale on each axis: `mesh:GetBoundingBox()` (Min/Max, cm, around the pivot) times
  the scale, which is what `ModelViewer/Scripts/catalog.lua` does (`fit` finds the one even scale, at most 1, that brings a model within
  the preview space, and `scaled` gives the bounds around the pivot to place it by). `Component.Bounds` reads as a `TrivialObject` and
  `Actor:GetActorBounds` fails ("expected 4 parameters, received 3"), so compute the box from the mesh and place by the pivot.
- **On a WiseCore piece** `model = { mesh = ..., part = 'SM_Base', location = {x,y,z}, rotation = {pitch,yaw,roll}, scale = {x,y,z} }`
  (`WiseCore/Scripts/pieces.lua`) is applied to the part's component by `comp:SetRelativeScale3D(...)`, relative to the base, together
  with its relative location and rotation (`looks.lua` `setModel`). In use: the Storage Sorter's loot container at 2 and the vehicle
  crane's MotorCrane base at 0.75, both even. To stand a scaled model on the pivot, lift it by `-bounds.min.z * scale` (the container's
  foot is at -0.3, so `location` z = 0.6 at scale 2). A non-uniform piece scale was not tried; the actor route above was.
- **A hitbox scales with the component** (`Mesh:SetRelativeScale3D` on the dummy's body, see the training dummy section).
- **Only a linear stretch is possible.** A scale stretches everything along the axis, so pillars cannot stay thin while a span grows. The
  mesh would have to be edited, and a cooked game mesh cannot be: its `bAllowCPUAccess` is false (no vertices kept on the CPU), copying
  it with `KismetProceduralMeshLibrary` is believed to crash on such meshes (not run, on purpose), the door frame has no collision to
  trace (`CollisionTraceFlag` 2, no simple elements), and a `SplineMeshComponent` bend only keeps the outer edge of a pillar unchanged.
  `ProceduralMeshComponent`, `KismetProceduralMeshLibrary` and `DynamicMeshComponent` exist in this build, but not `GeometryScripting`.
  UE4SS's `DumpStaticMeshes()` (a Lua global here) was not tried. The way round, which the user chose, is to build the shape from simple
  boxes with the model's own material (`MI_Env_Ecolab_Conan_Arch_Int_DoorFrame_MC_01_Deco` for the frame).
- **Not tried:** a negative scale (a mirror), and a non-uniform scale on a skeletal mesh.

### Walk-through gates: noticing the player pass a vertical area (live 2026-12-11)

The test, for arches built in a base: a door frame (`SM_Env_Ecolab_Conan_Arch_Int_DoorFrame_MainChamber_01_Deco`, 145 x 1536 x 1403 cm,
pivot at the bottom middle, its thin axis along the way it faces) stood at 30% size 10 m ahead of the player, and a watcher logged every
crossing of a 280 x 320 cm rectangle in its plane and showed a Communinet message for those inside it. The user walked through both ways,
round the pillars and up over the top, and it worked: each crossing came with the side, the height and the direction. The probe was one
`tools/bridge.sh` chunk that starts its own loop and logs to `DevBridge/bridge/gate_log.txt` (it stops when `gate_stop.txt` appears).

- **Poll the position and test the segment.** `LoopInGameThreadWithDelay(50, fn)`; keep the handle it returns (a number) and stop the
  loop with `CancelDelayedAction(handle)`: **`fn` returning true does NOT stop it here.** The first test's watcher kept running after it
  had "stopped", looked up its removed frame with `StaticFindObject` (a miss, 35-55 ms) every tick, and wrecked the user's fps until it
  was cancelled by handle (see "A lost handle" below). Each tick:
  `FindFirstOf('PlayerController')`, `IsValid()`, `pc:K2_GetPawn()`, `IsValid()`, `pawn:K2_GetActorLocation()`. While the player is mounted
  the pawn is the vehicle, so a vehicle crossing should be seen too (not tested). Never read `pc.Character` (null then).
- **The maths.** The gate is a floor point `base`, a horizontal unit vector `f` (the way it faces) and `r = (-f.y, f.x)`. With
  `d = (p - base) . f` for the previous and the current position, the plane was crossed when the two signs differ, and the sign of
  `d1 - d0` is the direction. The crossing point is `q = prev + (cur - prev) * d0 / (d0 - d1)`; it is inside the gate when
  `|(q - base) . r| <= halfWidth` and `0 <= q.z - base.z <= height`. Testing the segment instead of "is the player inside a box" means a
  fast mover cannot skip a thin gate between two ticks (a vehicle at 100 km/h covers 1.4 m in 50 ms).
- **Teleports:** a jump of 50 m or more between two ticks (fast travel, respawn) is skipped, and the previous position is dropped
  whenever the pawn is not valid.
- **Height:** the pawn's location is the capsule's middle, 90 cm over the floor when standing (107 on slightly higher ground), so a
  walker's "height" is about 90. A jump or a climb raises it (the log has 181 to 434 cm).
- **Edges bounce:** a player close to the plane crosses it back and forth (six crossings in three seconds in the log). A mod needs a
  cooldown, or must re-arm only after the player has moved some distance past the plane. Time it with
  `GameplayStatics:GetRealTimeSeconds(pc)`, not `os.clock` (CPU time here; see "Item favorites").
- **A lost handle (a bridge chunk that did not keep it):** `IsDelayedActionActive(h)`, `GetDelayedActionRate(h)` (the delay in ms) and
  `GetDelayedActionTimeRemaining(h)` are read-only and cheap: scanning every handle from 1 to the newest (a throwaway
  `LoopInGameThreadWithDelay(3600000, function() end)` gives the newest, 240415 after 55 minutes; the counter runs ~75 per second)
  took 41 ms and listed the 12 active actions. The mods' own loops have low numbers (3 to 51); the stuck one was the only high number
  with rate 50. Cancel it, then check its log stopped growing.
- **The action** was the Communinet message (see "Showing text on screen"), but any Lua can run there.
- **Nothing has to exist in the world:** the gate is only numbers, and the frame was just a marker. An engine trigger volume with
  overlap hooks was not tried, and the cost of the loop was not measured.
- **Shipping it safely (the rules for the mod that uses it):** one loop per mod, made once, its handle kept, cancelled on
  `RegisterLoadMapPreHook` and made again on the post hook, with a token so a second copy cannot run beside it. The tick holds
  numbers only: gates are plain tables (`base`, `f`, `halfWidth`, `height`), skipped cheaply when the player is far from them, with no
  `StaticFindObject`, no spawning and no file writes inside it. Gate positions come from a slow pass every few seconds, not from
  the tick. Each tick runs under `pcall`, and a counter switches the loop off after a few errors, logging each distinct error once.
  Every gate has a cooldown per direction. It only sees the local player (the position is the local controller's pawn), so its actions
  are local. Measure before shipping: the cost per tick (`tools/wps_probe.lua` or HitchMeter), a vehicle crossing, and a world change.

### Licenses: what we may touch

- **This repository (ours):** public at https://github.com/WiseDragoon/Dune-Mods since 2026-12-04, under MIT
  (`LICENSE`), except the third-party files listed in `NOTICE.md` (the NBS Settings client copies, quoted game
  material). Never commit another author's code or patches: `tools/patches/` (WPS, SpiceVendor) is git-ignored.
- **NBS:** no decompiling, patching or re-creating NBS code. NBS Minimap: no copying and no AI-assisted replication.
  Diagnose NBS only from the outside (logs, our own probes) and send reports to its author. Workarounds must change
  something else, as ConsoleHookDeferral changes UE4SS.
- **Mod Settings (NckDotCom):** public domain (Unlicense). Its author asks mods not to copy its API but to load it
  from its folder; `shared/mod_settings_link.lua` does that.
- **WPS:** "All rights reserved". The user allows **local** edits to WPS Lua. Fixes go to the WPS author as minimal,
  commented diffs. Keep originals as `*.orig`.
- **SpiceVendor (Joseph):** "All rights reserved", with no clause against edits. The user asked for local edits
  (2026-11-29; the fix that makes 0.6.31 run, 2026-12-04). Same rules as WPS: local only, never redistributed,
  originals kept as `*.orig`.
- **UE4SS:** MIT.

### WPS_Framework internals (useful for understanding or patching WPS mods)

- A mod calls `require('../../WPS_Framework/Scripts/api')`, then `F.new{id=..., version=...}`, and gets an `App`.
  - Services are added with `app.container_capacity(app, {multiplier=, scope='chests'|'cargo'})`,
    `app.backpack_capacity`, and so on.
  - Status is reported with `app:every{interval_ms=, callback=}` and `app:status(...)`.
- The services run in **WPS_Framework's own Lua state** through a broker (`broker.lua`, `client.lua`) and the native
  service runner, so their cost is logged under WPS_Framework, not under the mod that asked for them.
- **Job runner (`jobs.lua`):**
  - `App:job{name, log, run=function(task) ... end}` runs a coroutine. `task:engine(fn, ...)` yields a game-thread
    closure, and `task:checkpoint()` yields every 64 units or 1 ms.
  - The pump runs every 16 ms with a budget of 2 ms or 128 units. **A single engine closure can't be split**, so one
    slow engine call is one hitch.
  - Job metrics are only logged when `log ~= false`. The Containers job has `log=false`, so it never shows up in WPS's
    own logs.
- **Container capacity (`services/container.lua` + `container_source.lua`):**
  - Discovery: `NotifyOnNewObject('/Script/DuneSandbox.ItemInventory')`, plus one `FindAllOf('ItemInventory')` seed
    per world. Paths are stored as strings, up to 20000 per world.
  - Each pass, `Combined` calls `source:batch(64)` as an engine unit. Each path then goes through `Adapter:_step`,
    which calls `settled()`/`role_current()` and then `read()`, and every one of those starts with
    `StaticFindObject(path)`.
  - Non-container inventories are excluded after one read. The "Excluded: N" count in WPS_Inventory's status grows
    for the whole session.
  - Gotcha: `Adapter`'s `self.source` is a **per-request view** (the `view` table that `Combined` builds around line 216 of `container.lua`), not the real source. Only
    `read`, `write`, `role`, `stats` and `settled` are forwarded. Call new source methods from `Combined` or from
    inside the source itself.
- `WPS_Stacks` refreshes with `FindAllOf('ItemInventory')` (bounded to 2000), plus `WPSFWStackItem` and a JSON
  decode per item. That costs a steady 0.3–0.5 s per 10 s, spread out, with no spikes.

---

## 5. Case study: the WPS_Inventory stutter (solved 2026-11-25)

**Symptom:** chugs of 0.5–5 s every few minutes, getting worse over a session. They only happened with mods.

**Method:**
1. `HitchMeter` logs long frames.
2. `perf record -e cpu-clock -t <GameThread tid> -k CLOCK_REALTIME`, with PE modules mapped from
   `winedbg 'info share'`, showed UE4SS at 65–75% of the game thread during chugs, compared with 10–15% normally.
3. The timing probe (`tools/wps_probe.lua`) was loaded from WPS_Framework's `api.lua`. It timed every game-thread
   entry point, every job's resumes and engine closures (tagged with the calling line), and every `StaticFindObject`
   call, split into hit and miss by caller line.
4. All 10 chug times the user reported matched probe spikes.

**Root cause:** `StaticFindObject` **misses** at `container_source.lua` `read()`.
- They come from inventories that unloaded before WPS read them for the first time.
- Each miss cost 35–55 ms on the game thread, and the cost rose over the session. Up to 120 misses in 10 s gave a
  5.4 s freeze.
- Lookups of objects that still existed were nearly free.

**Fix:** a 73-line diff to `container_source.lua` only. It is at
`~/Downloads/Mods/Dune/WPS_Framework-container-lookup-fix.diff`, and the original is kept as
`container_source.lua.orig`.
- `enqueue` records each path's address.
- `refresh_live()`, called at the top of `batch()` at most twice a second, builds a set of the addresses that
  currently exist from `FindAllOf('ItemInventory')`.
- A path whose address is missing from a snapshot taken after its creation is excluded as `gone` without a lookup.
- `batch()` holds back paths that are newer than the snapshot.
- No object pointers are kept.

The user confirmed: chests and vehicles get their multiplier, and no chugs so far. **A WPS update overwrites this.**
Re-apply the diff if the author hasn't merged it.

**General lesson:** in UE4SS Lua, a failed object lookup by path is expensive. Check that an object exists with a
cheap class listing (`FindAllOf`) and compare addresses, or track objects from `NotifyOnNewObject`. Never call
`StaticFindObject` on a path that may be stale.

### Open lead: Mercuna nav-grid stutter (2026-11-26, not yet resolved)

- **What happened:** at the Kirab camp (Biome_Combat_Kirab, near the Ecology Lab, in a vehicle, fighting marauders),
  the game hitched for 200–1600 ms, 3–27 times a minute, from 06:36:56 to about 06:40 UTC.
- **What the game logged:** at the same time, `DuneSandbox.log` and `Saved/Logs/Mercuna.log` logged about 28,500
  copies of `LogMercuna: Error: Too many modifier volumes in a single ground nav grid generation box - ignoring this
  modifier volume`. All of them were for two boxes, "Box at: (-1344/-1280, -1472, -1024)". There were also
  "Failed to merge nav grids ... SB_MiniCamp" and "rcBuildContours: Multiple outlines" warnings.
- **Never seen before:** this error is absent from every earlier log.
- **Not the probed mods:** WPS-based mods (WPS_Framework, WPS_Inventory, SpiceVendor) took ≤ 37 ms per call in that
  window.
- **Suspects:** the camp itself (game-side), or something new since 2026-11-25: NoPlacementBlock (it was off that
  session), NBS_FlyMeToTheMoon, or SpiceVendor.
- **Planned test:** return to the camp, see whether the stutter and the error come back, then leave and see whether
  they stop. If they do, repeat with the new mods disabled.
- **Quick check:** `grep -c 'Too many modifier volumes' DuneSandbox.log`, and the per-minute counts against
  HitchMeter's summaries.

---

## 6. Debugging toolbox

| Tool | Use |
|---|---|
| `DevBridge/` (mod) + `tools/bridge.sh` | a Lua REPL into the running game: `tools/bridge.sh -e 'return FindFirstOf("PlayerController")'`. Has `props`/`funcs`/`comps` reflection helpers. Development only. **Never call `RestartMod` from it** (froze the game, see §4). **Never put a symbolic link anywhere in the launcher's mods folder**: the launcher refuses links inside the trees it manages (`SafePath.NoLinksBelow`, "Linked files and folders are not supported here"). On 2026-11-30 a symlinked `DevBridge/bridge` (to let a sandbox that may only write in the repo reach the bridge) stopped the game from launching until the user removed DevBridge; the folder was restored from `DevBridge.zip`, matching `State/packages/DevBridge.json`. A sandboxed agent needs write access to the installed `bridge` folder instead. Functions stored in `S` by a chunk keep that chunk's `print`: make them return text |
| `lua5.4` / `luac5.4` (installed 2026-11-26) | offline Lua tests and syntax checks, e.g. `lua5.4 Elevator/tests/main_test.lua` (a fake UE4SS and world) |
| `HitchMeter/` (mod) | logs frames ≥ 100 ms, plus a per-minute summary (avg fps, 99th percentile, worst frame, counts of frames ≥ 50 ms and ≥ 100 ms). `HitchMeter/correlate.py UE4SS.log` lists the log lines around each hitch |
| `tools/wps_probe.lua` | the timing probe (below) |
| `tools/fps_from_gamelog.py DuneSandbox.log` | fps timeline from the game log. Each line starts with `[time][frame%1000]`, so the frames between lines give the fps without any mod |
| `tools/exe_class.py` | the functions and fields a native class of the game has, from the exe's own tables, without the game running |
| `tools/window_test.lua` | offline test for `shared/window.lua` |
| `tools/container_source_test.lua` | offline test for the container fix: mocked UE4SS globals, run with the real WPS Lua |
| Offline Lua | `pip download lupa` (cp312 manylinux wheel), unzip, then `from lupa import lua54`. Real WPS files load fine with mocked UE4SS globals |
| winedbg backtrace of a frozen game | Run the Proton build's `files/bin/wine` with `WINEPREFIX=<pfx>` and the game's WINEFSYNC/WINEESYNC/WINENTSYNC values: `winedbg --command "info thread"` for the pids and thread names, then `winedbg --command $'info share\nbt all' <decimal winpid>`. **Only while `/tmp/.wine-1000/server-*/socket` exists**, so that no second wineserver starts |
| perf on the game thread | `perf record -e cpu-clock -t <tid> -k CLOCK_REALTIME`. Map addresses with the `info share` module list |
| Mapping exe offsets to functions | the `.pdata` table plus the strings each function references (no symbols ship) |
| `tools/look_pictures.py shoot\|finish\|sheet` | the pictures of the looks of the Storage Sorter and the ATM, photographed from the game's own models through DevBridge (`tools/look_capture.lua`) and finished outside the game: `<mod>/Icons/Looks/<model>.png`, 192 px. A new look needs its picture: the mods' tests fail without it |
| `tools/icons.py [name]` | draws our NBS items' build-menu icons (Storage Sorter, Trash Bin, Blood Tank, ATM) in the set's style: flat, thick dark outlines, three sand tones, 512 px, transparent; an item's thing plus a round badge saying what it does. Items name them with `icon_file = Icons/<name>.png` (keep the `icon` line: NBS falls back to it), on a line of its own |
| `tools/crashstack.py [DuneSandbox.log]` | names the UE4SS.dll frames of the last crash in the game log: finds where Wine loaded the DLL (the base at which return addresses follow calls), then the nearest export of each frame, demangled |

### The timing probe (`tools/wps_probe.lua`)

- **Install:** copy the file into a Lua mod's `Scripts/` folder (for WPS: `WPS_Framework/Scripts/zz_probe.lua`). Load
  it as early as possible: `ZZ_PROBE=dofile(DIR..'/zz_probe.lua')`.
- **For WPS:** also call `ZZ_PROBE.app(App)` before `return F` in `api.lua`.
- **What it wraps:** `ExecuteInGameThreadWithDelay`, `NotifyOnNewObject`, `FindAllOf`, `RegisterHook`,
  `StaticFindObject` (hit and miss by caller line), and every `WPSFW*` native. For WPS it also wraps `App:job`
  coroutines, engine closures, `App:defer`, `App:session` and `App:gate`.
- **Output:** every 10 s, `[WPSProbe <mod>] 10s: X ms total, Lua heap Y MB | top 12 keys`. Nested costs are prefixed
  `in:`. Only top-level time counts toward the total.
- **Current state:** it is installed in the user's WPS_Framework right now (`api.lua` changed, original kept as
  `api.lua.orig`). To remove it, restore `api.lua.orig` and delete `zz_probe.lua`. The user asked to keep it for now.

### Reading a report

- Write the user's chug times down in local time and add 3 h.
- Pull out the probe lines with a total above about 250 ms, plus HitchMeter lines whose worst frame is above 150 ms.
  Match them by time.
- A key with a high `max=` and a low `n=` is a single slow call, and that call is a hitch.

---

## 7. Our mods

| Mod | Status | What it shows |
|---|---|---|
| `ConsoleHookDeferral` | works | native-mod build pipeline on Linux; patching UE4SS exports in memory; the Proton console-hook crash |
| `SinglePlayerPause` | works (v1.4.x) | pausing without the FGL freeze; finding the Escape menu widget; key binds |
| `HitchMeter` | works | frame-time measurement from Lua |
| `Elevator` | 0.13.2 (packaged, offline-tested): vehicles pass the pentashields across a shaft. 0.13.1: the grid from tile-sized pieces only, a shaft closed on 3 sides, the console rule the way the console faces. 0.13.0: a car comes back where it last stopped after a reload (`parked.txt`). 0.12.1: the grid from the floor tile under a piece (a building's origin can be off it). 0.12.0: 3x3, 3x4, 3x5 and 5x9 cars, placed in the shaft the building shows (floors cut above, or walls, railings, pillars around at its level), else by the console. 0.11.0 works in game: vehicles ride the car, teleported with it every frame, and a player dropped under a rising car's floor by a vehicle exit is put back on it. 0.10.x: WiseCore pieces. 0.9.1 (packaged: its pieces in the build menu's Structural section, NBS `category = Foundations`); 0.9.0 (the build preview shows consoles where they will stand; installed); 0.6.1 works in game: 14 tile styles per car (hold E), arrival sound, NBS Settings, floor list in the title with keys 1-9 (hotbar muted meanwhile) | NBS items on a chest base + Lua: borrowed interactions with per-look texts, CanActivate override, spawned Movable meshes, grid snap, game sounds, a mod data file, the NBS Settings client, mocked UE4SS tests, the build preview steered onto the console's spot; vehicles moved with their physics (`TeleportTo`) |
| `ModelViewer` | 0.3.0, offline-tested (0.2.0 works in game): static and skeletal meshes, characters play a standing idle, saved characters feed the Storage Sorter's looks | asset registry listing; spawned preview actors; skeletal meshes and animations |
| `PlacementSnap` | 0.3.2, offline-tested (0.1.0 worked in game except for some same-item spots the game refused) | steering the game's build preview (rotation, offset, the game's Alt+wheel step) so the game builds and saves the snapped transform; aim and grid by line traces; the game's placement verdict from the indicator widget's events |
| `StorageSorter` | 0.8.0 (packaged, offline-tested, dry run in game 2026-12-03): building with every base's storage (the selected piece's missing materials brought from the player's other bases into the base being built; `Scripts/supply.lua`, `game.bring`). 0.5.3 (packaged): build-menu icons of its own for the sorter and the Trash Bin (`icon_file`, drawn by `tools/icons.py`). 0.4.2 runs in game (2026-11-29 afternoon: no refused moves since the restart): sorting by the user's name rules and the game's categories, stacks split to fill storages to the brim, refused moves remembered, a paged storage report (hold E, a Communinet message), looks, item ids forgotten at every world load. 0.5.0 runs in game: the Trash Bin recycled 11 stacks in 0.24 s (requests handled when sent, back to back); it could only be built with No Placement Block (box at the floor). 0.5.1 runs in game: box 10 cm up, the sorter's too, and the sorter in the Storage section. 0.5.2 (packaged): a collision box on every placed bin (the canister has none). 0.5.0 had: the Trash Bin (what it held when closed is recycled by a Recycler of the base, the player within 6 m of it, looked at every 100 ms, the next stack as soon as the last one is gone; its recycling was tested by hand), and the sorter's own hidden storage emptied like an output | a C++ helper giving Lua guarded memory access and engine calls; reading native item data; the game's server-side moves, splits and joins; merging through the player's own inventories (the access rule); the game's item categories; showing text on screen |
| `BloodTanks` | 0.2.6 (packaged): a build-menu icon of its own (`icon_file`, drawn by `tools/icons.py`). 0.2.5 works in game: the tank shows under Storage (its own build group, named in `[cost]`; 0.2.4 showed only under All); 0.2.3 (placement box 9 cm up; runs in game); 0.2.2 (0.2.0 works in game; 0.2.1 starts idle purifiers, ran in game with no errors, the user hasn't confirmed it yet; 0.2.2 starts over from the tanks at every world load): 100,000 ml tanks (an NBS copy of the Improved Blood Purifier with its own window), one pool per base, purifiers fed from it | an NBS item on a machine base with its own data row; setting a machine's state from Lua |
| `DamageNumbers` | 1.0.3 works in game (2026-12-23, the user: "working great"): one number per hit, drawn by the mod (about 40 frames a second where the game's way gave 3), and dummies that burn. 0.2.1 works in game (2026-11-30, the user: "working fine"): numbers as whole numbers (the text rewritten on the number's first tick). 0.2.0 works in game (2026-11-30, the user: "everything working!"): the Training Dummy, an NBS piece in the Special section, placed, moved and dismantled; hits show numbers; the armor setting applies live (offline tests: 19 + 26 + 48 checks). 0.1.0 works in game: numbers on at every map load, centered on 32:9, the size setting | the game's hidden floating damage numbers switched on with its own developer cheats; a HUD widget moved out of the 16:9 box; new widgets scaled through their class default; an NPC with no AI made damageable (hostile effect, team), unkillable (attributes) and frozen, inside an NBS piece |
| `ATM` | 0.3.3 packaged, offline-tested (32 + 91 checks): the terminal drawn on a view actor of its own (0.3.2's view on the piece got a plain, humming copy from the base's Sub-Fief Console; a view actor like 0.3.3's, spawned live, got none in 76 s). 0.3.2 runs in game (no small talk; the hum back, from that copy): no small talk (reply 8 left out of the welcome line's `Links` for an ATM's conversation and put back after; the list's Empty and refill checked live). 0.3.1 runs in game (2026-11-30, the user: "perfect"): the terminal's view attached to the piece explicitly (0.3.0 ran in game with the terminals invisible: the view was at the world's origin, see "Ambient sounds"; attaching it live put it on the ATM). 0.3.0 (checks among them: a humming terminal chosen, saved and loaded again never puts a humming model on a part the ambient rules look at, a check shown to catch even a moment of one): silent terminals (the item's part and build preview Harkonnen Terminal 2, the one terminal no ambient rule lists; the chosen terminal drawn by a `ControlPointMeshComponent`, which the rules ignore, tested silent live). 0.2.0 runs in game (2026-11-30: no voices, the title's model line; it hummed, and its hum outlived model changes and dismantling): the woman is Velma Udec (her mesh is filed as Landsraad Dyvetz), E borrows `PetAnimal` (0.1.0 borrowed `PlayShigawireReel`; the "console sound" the user meant was the ambient hum, not that), every model silent (the conversation asset's per-node `AudioEvent` / `Animation` soft pointers emptied for the conversation and put back after; the user: "the voice lines are gone"), the title names the model for 10 s after a change. 0.1.0 runs in game (2026-11-30, the user's feedback list: no complaint about the bank or the models' facing): a buildable ATM in the Storage section (20 Aluminum Ingots, 10 Iron Ingots); E opens the bankers' own conversation in place, F / hold E cycle nine models (seven terminals, Urbano Montag, Velma Udec) | the game's NPC conversations started from Lua with any asset and speaker; soft pointers made in pure Lua; an AI-less NPC copy as a stand-in; a game bug's stuck state found in unreflected bytes and repaired |
| `MorePlots` | 0.3.0 packaged, offline-tested (355 checks): vertical levels as a setting (5 to 20, 10 unless changed), the longer list checked live byte by byte. 0.2.0 works in game (2026-12-02: the user's second base went from 6 to 16 plots with the limit at 25): a base can claim more than 6 plots (a setting, 6 to 49, 12 unless changed; Staking Units still claim each one), and its building limits keep growing past 6 claims by the game's own steps, the world's multiplier on top (a setting, on) | a game rule raised by writing a class default from Lua; a data table's rows grown in place from Lua (the game caches row pointers); reading a feature end to end in the exe (checks, save, load, deletions) to prove removal safe |
| `GameTweaks` | 0.5.0 beta: autoloot enemies and corpses from the death event, `GameTweaks/research/autoloot.md`. 0.4.0 beta (Nexus 126): the Stilltent's water gather rate, a setting from 1 to 5 that multiplies `m_WaterGenerationAmountPerUpdate` in the tent's rows of `CDT_PlaceableData` (works in game 2026-12-12; the game updates water once a second, so the interval is no lever; the game's camera-aimed `SetPlaceableWaterGenerationRate` is a dead end). 0.3.0: dungeon unlocks by clear time, works in game (2026-12-09): a list entry written from Lua moves the dialog and the game's check, the run's time read through the date getters (the save's `duration_ms` to the ms), a clear at difficulty 13 in 5:05 unlocked up to 23, other dungeons untouched; `GameTweaks/research/dungeon_unlock.md`. 0.2.0, offline-tested (81 + 120 checks): the vehicle limit as a setting (10 to 50, 20 unless changed; works in game: 14 vehicles, "14/20 vehicles"), the count notice's warning kept 2 below it; learning schematics anywhere (the game's own console variable, on while the world's "Dropped on death" and "Lost on sandworm death" are both None; works in game, tested by the user 2026-12-09) | a game rule that is a console variable, raised from Lua by the console command and read back; reading a variable's readers in the exe (the code reads its object, not the int) to prove the write takes effect and removal is safe; reading the world's settings from the class default and naming an enum value through its list |
| `DragBuild` | 0.3.5 (packaged, offline-tested): affordability counts the world's building cost multiplier (0.3.4 used the table's cost: a fifth of the possible area at 0.2). 0.1.0 packaged and installed, works in game (2026-12-02, the user: "working!": 80 foundations on one release, while flying): one click, a 250 ms hold drags foundations, F7 flies inside claims (15 m/s, 30 with Shift). Its own build of StorageSorter's native bridge (`DragBuild/build.sh package`) | building through the game's own action from Lua; snapping the game's brush; the range console variable; previews without Nanite |
| `DevBridge` | development only | file-driven Lua REPL. Each chunk gets fresh globals: keep state in the table `S` |

Ideas and constraints for new mods:
- Keep the per-frame work tiny. Use `NotifyOnNewObject` to discover objects instead of polling with `FindAllOf`.
- Do anything heavy in chunks across frames (budget about 1–2 ms per frame).
- Test offline with lupa and mocked globals first, then in the game with HitchMeter running.

## Finding stutters (2026-12-02)

- The game logs `Failed to find console variable 'BattlEye.Enabled'` about once per frame (its own Blueprints;
  ~4,400 a minute), and every game-log line has a timestamp and the frame counter (mod 1000). So the game log alone
  gives every frame's duration for a whole session: `tools/frametimes.py` lists slow stretches, `--at HH:MM:SS`
  interleaves slow frames with both logs' events, `--sessions` compares the sessions the game keeps (UTC times).
  HitchMeter only timestamps frames of 100 ms and more; seconds at 15 fps (50 to 90 ms frames) show only this way.
- Measured: `FindAllOf` costs under 1 ms (below os.clock's 1 ms resolution) even for 3,037 StaticMeshActors; the
  mods' periodic scans are not a stutter source.
- The first stutter checked (05:57:36-05:58:01 UTC): building (build menu open and closed three times, a Large Water
  Cistern built), 45-90 ms frames over 25 s; no mod activity then; similar rates per menu use all evening.
- **Cause of the stutters (found 2026-12-02 14:50):** WPS Framework 1.7.7 (updated 2026-12-01) shipped without the
  container lookup fix the user had reported upstream (`tools/patches/WPS_Framework-container-lookup-fix.diff`). Its
  container service looks up inventories by path with `StaticFindObject`; a miss (an NPC or loot inventory that
  unloaded) costs **36 ms** (measured live: a hit takes under 1 ms), so a burst of unloads gave seconds of 50-70 ms
  frames (WPS_Inventory's "Excluded" count jumps by dozens then). The fix checks paths against one `FindAllOf
  ('ItemInventory')` address listing (refreshed at most twice a second) before any lookup by name. Re-applied
  2026-12-02 (original kept in `~/Downloads/Mods/Dune/wps-backups/`). After each WPS Framework update, check:
  `grep -c refresh_live "<launcher>/Mods/WPS_Framework/Scripts/services/container_source.lua"` (0: missing), and
  re-apply with `patch -p1 < tools/patches/WPS_Framework-container-lookup-fix.diff` inside the mod's folder. Its
  signed `WPS.cat` lists the original file's hash; the launcher hasn't objected to the patched file so far.
- WPS_Inventory (the launcher's capacity mod) treats every `BP_SpiceSiloContainer_C` as a chest to multiply (its
  table is by class, `row='SpiceSilo_Placeable'`); its native capacity bridge rejects 0 slots ("Invalid capacity or
  occupied-item bounds"), so it errors and retries on WiseCore pieces with no storage every few seconds.
