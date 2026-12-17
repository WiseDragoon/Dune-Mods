# Dropship: everything that is known (hand-over file)

Written 2026-12-16 (night) at the user's request: the work continues one task per session, each session starting from this file.

**What is in here and what is not.** Sections 4 to 9 hold what was measured, read in the running game, or proven by a test of the mod (the user's verdict counts as a proof of what they saw); the few design choices that are still unproven are labelled "unverified" where they stand (5.6 has none left). Guesses and
hypotheses were left out. Where something is not known, the to-do and to-fix lists say "not known" and name the test that would settle it; an idea for a fix is marked "untried".
Times are UTC unless noted (the user is UTC-3). The game build is Steam 27415414 (the game updated to it on 2026-12-16).

## 0. How to use this file

0. **Where everything is.** In the main checkout `/home/wisedragoon/Git/dune-mods` on master, committed 2026-12-16 (not pushed): the mod `Dropship/` (with this file), `shared/floor.lua`, the WiseCore row-file changes and the tools.
   Work and commit there, not in a worktree.

1. Read section 1 (the user's rules and the crash list) before touching the game. Those rules were paid for with crashes and rebukes.
2. Pick ONE item from section 2 (to do) or section 3 (to fix). Each says what is known and what to read.
3. The mod's own [README.md](README.md) is the build diary. It still has "not known yet" lines that later tests answered, and tables written for the Carrier route (the sections "Parts as modules",
   "Getting in", "The first prototype"). This file is the current state; where the two differ, this file wins.
4. The long memory file `~/.claude/projects/-home-wisedragoon-Git-dune-mods/memory/sardaukar-dropship-kit.md` holds the full day-by-day log this file was written from.
5. Probe scripts of earlier sessions lived in a session scratchpad and are gone. What matters from them is written down here (API facts in section 6.10, recipes in section 9).

## 1. Rules of the work

### 1.1 The user's rules (all still apply)
- **Mods are single-player.** Never mention multiplayer, clients or replication as a risk, an open item or a test.
- **The user decides what is worth doing.** Never call a route "not worth it". A route is possible, impossible, or unproven (say which test settles it). Never refuse an untried case: try it and log the outcome.
- **One thing at a time** (new, 2026-12-16: "your performance has been abysmal and it is partly my fault for asking too many things at the same time"). Do the one item of the session; do not start others.
- **Build nothing beyond what is asked.** No extra tests, no extra features. "Take me to X" means only that.
- **Colliders must follow the animated visual mesh.** Never hand-fit or shift a collider to match ("make the colliders follow the visual mesh, don't try to hand fix it").
- **Never re-ask what an earlier version already solved** (the pilot's seat in the cockpit was solved on the Carrier route; the user rebuked the re-ask). Check this file, the memory and the code first.
- Dev versions below 1.0 (Dropship 0.1.x): **bump the patch on every dev build**, and keep the older dev zips. Test builds go to `PACKAGE_DIR=$HOME/Downloads/Mods/Dune/dev` (never the release folder; do not ask).
- **No new branches. Commit and push only when asked**, from the main checkout `/home/wisedragoon/Git/dune-mods` (look at its `git status` first: the user's own files land there). This session's work is in the
  worktree `/home/wisedragoon/Git/dune-mods/.claude/worktrees/epic-meninsky-9eb2e1` (branch `claude/epic-meninsky-9eb2e1`); use worktree-relative paths; never edit the main checkout.
- **No duplicated code** (strict): a helper several mods need lives in WiseCore (`shared/*.lua`); say so when a copy is unavoidable.
- User-facing text (README, mod text) is full plain sentences, proofread. Reporter instructions are a short paste-ready message.
- Never tell the user to save. Do not lecture about versions: state a dependency once.
- **After a game crash or restart: no bridge calls until the user says the game is back** (and tell them explicitly when they can reopen it). **During a live user test: only watch logs**; announce every read or
  write before making it; no setting changes.
- Never take screenshots myself (a screenshot caught the user's other windows). NBS mods' files are off limits (never unzip or read them).
- Never test on the user's real Carrier 17290 or real Scout 7685, except read-only reads.
- The shell tool is `Bash` (capital B).
- Files named in chat are clickable markdown links with paths that resolve from the worktree.
- End a reply with ONE decision question only when the next move is the user's.

### 1.2 Crash list (each one killed the game; `pcall` does not help against any of them)
1. **Method call on a null object returned by a call.** `valid(o)` BEFORE any method on an object a call returned (a trace's hit actor, `GetAttachParent()` of a root component, `GetOwner()`, `GetAnimInstance()` of a mesh
   with no controller, `FindFirstOf` of a closed window). Never chain calls inside one `try()`. Happened 5 times (2026-12-06, 12-08, 12-10, 12-15 twice, 12-16).
2. **A property that does not exist reads as a `TrivialObject`, not nil.** Calling a method on it errors. Test with `type()` / `tostring()`.
3. **FName properties and parameters take an FName object, never a Lua string** (`FName('x')`, `NAME_None`); a string passes a null pointer (crash 2026-12-08, two times). Reading an FName is fine.
4. **Never index a TArray of UObject pointers and call methods on the elements** (crash 2026-12-13). Arrays of structs (for example `ConvexElems`, `EnhancedActionMappings`) read fine.
5. **Never walk or read every property of a class, CDO or settings object** (hang, then crash, 2026-12-08), and never `GetSuperStruct()` on a `RowStruct`.
6. **After `LoadAsset` of a class, never read its CDO in the same chunk** (crash 2026-12-16). Load in one chunk, wait several seconds, check `RF_NeedLoad`/`RF_NeedPostLoad` flags, then read named properties in a later chunk.
   A loaded class is also garbage collected between chunks unless rooted (`WC_Root`).
7. **Never destroy, re-parent or re-flag a component the flight simulation took as a shape on a live vehicle** (crash 2026-12-15, worker thread). Change shapes by rebuilding the vehicle.
8. **Do not call `SetPhysicsAsset(..., true)` or other body-rebuilding calls repeatedly on a live vehicle; never write shared asset properties** (for example a mesh's `PhysicsAsset`).
9. A component added to a vehicle with an attach parent that is nil (`v.Chassis` is not valid; the root is `v.RootComponent`) crashed on 2026-12-15. `DestroyComponent` is not a method: use `K2_DestroyComponent(c)`.
10. `DuneTravelApi:CanTravelToDestination` (out-struct calls) crashed the game. Say so before any call that has out-structs or delegates.
11. Never call `RestartMod` through the bridge (froze the game).
12. Copying an already-edited data-table row crashed UE4SS at the main menu twice (from the tank mod's author): copy rows while still as cooked, and look the source up again after `RemoveRow`.
13. `ForEachRow` hands the callback the row name as a plain Lua string, not an FName.
14. A bridge chunk keeps no state between calls. A chunk that starts a `LoopInGameThreadWithDelay` must cancel it itself (`CancelDelayedAction(handle)`; `return true` does not stop it), never do a lookup that can fail each tick, and be checked afterwards.
15. Heavy asset or component work inside a vehicle's `BeginPlay` while the world loads hangs the game thread (build 1, 2026-12-15). The hook's only job is the physics shapes; everything else is done from the once-a-second sweep.
16. Say before a call that could crash the game.

## 2. To do (not started or partly done), with what is known

Order is not priority. Items T1 and T2 are the user's newest (2026-12-16).

### T1. Tweak the pieces' stats: armor, fuel capacity, fuel consumption, and so on (NEW)
**Known**
- A part's stats live in its **module row** (`m_StaticData` etc.) in `DT_LightOrnithopter_Modules` and in the composite `CDT_BaseVehicleModules`. They are separate rows; both must be edited (the mod already does so for the meshes).
- The mod already edits tier-7 module rows at game start through `Dropship/WiseCore/rows.lua`. The row file supports `values` (numbers), `text` (FText) and `soft` (soft object paths). Proven: soft meshes on the module rows, and
  `m_DragonflyModeBoostSpeed` in the boost table row `OrnithopterLightBoost_7` (`DT_VehicleBoostModules`).
- Proven on a live weld (Carrier test, 2026-12-16): `m_DurabilityStats.MaxDurability` edited in the module row (marker 2777) was read back from the welded module's entry. So the game uses the edited row, and the value is copied
  into the vehicle's module entry when the part is welded (a part already welded keeps its old number until it is welded again).
- Fields seen in a Carrier **Engine** module row: `m_StaticData.m_OrnithoperEngineConfig.m_MaxSpeed` (110 tier 0, 120 tier 6, 130 tier 7), `ArmorValue` (1500 tier 6, 1750 tier 7), `PowerConsumption` (104.13 tier 6,
  84.3 tier 7), `m_DurabilityStats.MaxDurability` (3000), `m_MeshComponentName`, `m_StaticMesh`, `m_StaticWeaponCollisionOverride`, `m_SkeletalMesh`, `m_AnimClass`, `m_Materials`, `m_ExtensionMeshes`, `TemplateId`.
  The engine row's `m_MaxSpeed` has **no effect** on flight speed (tested).
- Tier-7 module rows exist for every Scout slot. Their stat values were **not** compared with tier 6 on the Scout, and the Scout rows were never dumped in full. Which row holds fuel capacity and fuel consumption: **not known**.
- Fuel (read live 2026-12-08, Storage Sorter research): **the vehicle's own fuel is NOT readable from Lua**: no reflected field on the vehicle, and the `FglGet/Has FuelContainerStats/Component` functions find nothing on a vehicle entity (they
  read the fuel-cell *items*: `StorageSorter/Scripts/game.lua` `cellRead` returns an item's amount and capacity as floats). What is known: the game refuels through `DunePlayerController:ServerRefuelVehicle(Vehicle)` (spends a fuel-cell item);
  a debug cheat `SetVehicleFuelPercentage` acts only on the vehicle the player sits in; while the player sits in a vehicle the fuel fraction (0 to 1) can be read from the status widget (`PlayerStatusWidget.m_CachedCurrentFuelPercentage`,
  `StorageSorter/Scripts/game.lua` `G.seatedFuel`, the same number for a bike and a thopter). Where the game stores the tank size and the burn rate: **not established** (that is the T1 job). A vehicle's `VehicleHeatInfo` (temperature) also exists on the instance.
- The vehicle `m_OrnithopterConfig` also has `m_StandByEnginePowerConsumption` 0.3 (Carrier read).
**To do first:** dump the Scout's tier-7 module rows (Chassis, Generator, Engine, HullFront, HullBack, Boost, Locomotion x4) and the boost row, compare them with tier 6, and find the fields behind armor, fuel capacity and fuel consumption.
**Fix idea (untried for these fields, proven mechanism):** `values` edits in `Dropship/WiseCore/rows.lua` on both module tables. Read: 5.2, 6.1, 6.2, 9.4.

### T2. Tweak the ship's mass: turning and acceleration are those of a small thopter (NEW)
**Known** (read live on the Carrier ship's `m_OrnithopterConfig`, 2026-12-15/16; the full list is in 6.4)
- Turning data in the vehicle's config: `m_DragonFlyConfig`, `m_StandByConfig`, `m_VultureConfig` (each Pitch, Yaw, Roll with `Damping`, `TurnRate`, `MaxAngle`, `TurnRateMultiplier`), `m_YawTurnRateCurve` (a curve asset,
  `C_LightOrnithopter_YawDeltaToTurnRate`), `m_DragonFlyLinearInertia` 0.97, `m_RelativeInputAxisScale` 60, and the boost modifier struct with `PitchRateFactor`, `YawRateFactor`, `RollRateFactor`.
- The wing data asset (shared by every vehicle that uses it) has a forward modifier and an inertia (the Carrier's asset: modifier 1.0, inertia 0.9925; the Scout's asset `LocMod_LightOrnithopter_Forward_6`: forward modifier 1.1).
- Flight top speed is **not** set by the config's `m_MaxSpeed`; it comes from the shared wing asset's forward modifier and the vehicle's `m_TerminalVelocitySpeed` (6.3). Two proven cases where a config field written on the live vehicle did nothing:
  `m_MaxSpeed` (written 300: flight stayed at 134 km/h, the same as at 120) and `m_DragonFlyBoostModifier.MaxSpeedFactor` (written 3.0 live: no effect on the boost speed; the boost speed came from the boost table row, see F4). So a
  write to the vehicle's `m_OrnithopterConfig` is **not** a known working lever for anything. **Not known** which values (config, the wing data asset, or others) govern turning and acceleration.
- The flight simulation is the game's immediate-physics body built at the vehicle's first wake from the flagged shapes (6.5). No mass field of that body was found or read.
- The Scout's config values read (test Scout 21421): `m_MaxSpeed` 115, `m_TerminalVelocitySpeed` 250, boost `MaxSpeedFactor` 1.5, dash multiplier 3.0. Its turn values were not read.
**To do first:** read the Scout's `m_OrnithopterConfig` turn blocks and curve, then change one value at a time on a dropship in flight (the user flies and reports; a speed log is the method that worked for speed).
**Care:** the wing asset is shared with every real Scout and Carrier. The mod's method for speed is to raise the shared asset's modifier only while a dropship has a pilot and put it back after (`wingFor` in `main.lua`); a turn change through a shared
asset needs the same. Read: 5.9, 6.3, 6.4, 6.5.

### T3. Remove the wing-flap sound
**Known**
- The vehicle has no audio components (0 AkComponents in the world). Sounds are posted by the game's C++/ECS. Logging hooks on the Ak functions, on `ServerStartHovering`, on the harness and on the ability functions recorded **0 calls** during
  a real flight (2026-12-16).
- Wwise event names found: `AK_VEH_Ornithopter_Transport_CHO_{Engine_Start,Engine_Stop,Take_Off,Land,Landing_Gear_In/Out,Wings_In/Out,Vulture_Start/Stop,Harness_Attach/Release,Critical_*,Impact,Dash_Start}`. The audio structs are
  `m_OrnithopterAudioEvents` (`m_DragonflyModeStart/End`, `m_VultureModeStart/End`, `m_TakeOff`, `m_TouchDown`, `m_LandingGearOut/In`, `m_WingsOut/In`, `m_Dash`) and `m_AudioEvents` (engine, boost), soft pointers with `...Cached`
  copies; the wing RTPC name is `ThopterProtoWingFreq` (`m_OrnithopterWingOscillationRtpcName`). Which event is the wing-flap loop is **not established**.
- The ECS struct `OrnithopterEffectsDriverComponent` (read through `OrnithopterEffectsDriverComponent_BlueprintAcessLibrary:FglGetOrnithopterEffectsDriverComponent(world, EntityId, out)`; also Set/Has/Assign) has the fields
  `m_FlightMode`, `m_bBoosting`, `m_bDashing`, `m_SpeedRatio`, `m_DistanceToGround`, `m_WingOscillationAmount`, `m_BoostAmount`, `m_bOutOfPower`, `m_bExtendGears`, `m_bSettleGears`. What it drives is not proven.
- The Scout's wing asset (`LocMod_LightOrnithopter_*`) holds locomotion modifiers only, no sound.
**Not tried:** clearing the audio-event soft pointers on the vehicle; setting `m_WingOscillationAmount` through the effects driver; `AkGameplayStatics:StopActor`. Read: 6.6.

### T4. Maximum altitude 750 m without the fuel and heat penalty (user: every vehicle can go to 900 m, above 750 m it burns extra fuel and overheats; the dropship must reach the top height without that)
**Known** (Carrier ship config, read live 2026-12-15/16)
- `m_OrnithopterConfig.m_MaxAltitudeRange`: LowerBound `Type=1 Value=75000`, UpperBound `Type=0 Value=90000`. `m_BrokenEngineMaxAltitudeRange`: lower `Type=1 Value=0`, upper `Type=0 Value=90000`. `m_MinHeightWithAttachment`: 2000 to 4000.
  75000 and 90000 are the user's 750 m and 900 m in centimetres. What the `Type` values (0 and 1) mean is **not known**.
- `m_StandByModeHeightThreshold` is 750, but that is 7.5 m (the landing mode), not the altitude limit.
- A vehicle's `VehicleHeatInfo` (temperature) is on the instance (40.4 read on the Carrier, parked).
- No altitude test was ever done; the Scout's own values were not read.
**To do first:** read the Scout's altitude range and heat info, then find what changes the penalty (write the range on a dropship, fly high, read fuel and temperature). Read: 6.4.

### T5. New ships are named "Dropship" instead of the default
**Known**
- A vehicle's display name is `DuneVehicle.m_VehicleDisplayCustomName`: the user's custom name shows there (read `One-Winged-Angel` on their test Scout); a vehicle that was never renamed holds a localisation token
  (`##LightOrnithopterChoam` on a Scout, `##TranspOrnithopter` on a Carrier). The schematic row `LightOrnithopter` is titled "Scout Ornithopter".
- **Not known:** whether writing that property sticks (is saved and shown), and when the right moment is (the Chassis item deploys a new Scout whose module list holds `OrnithopterLightChassis_7`).
**Read:** 5.3 (how a dropship Scout is recognised).

### T6. Storage option (analysis first: the user wants a study of adding the storage feature to a part other than the boost slot)
**Known**
- The Scout's Inventory module shares the slot with Boost/Rocket (`DT_LightOrnithopter_Modules` has an `Inventory` row, mesh component `InventoryModule`; template `T4_Inventory` of `OrnithopterLight`). The Roof of the dropship is in the
  boost slot, so the Inventory module and the Roof cannot both be fitted.
- The test Scout read (21421, no Inventory module): inventory components `Abilities`, `Inventory`, `PilotSeatAbilityShortcuts` exist. The Carrier has 8 `ActorInventoryReplicateToAll` components.
  What a real Inventory module adds is **not read**.
- The user's request was analysis of putting storage on the Cockpit or the Hull/Body part. Nothing was started. Read: 6.1.

### T7. Thruster visual effect on the ship's rear thrusters
**Known:** a complete Scout (7685) has 6 Niagara systems: `NS_VFX_Veh_OrniLight_GroundBlast` x2 and `..._SpeedTrails` x4; the one-wing test Scout (21421) has 12. The Boost part has an `ExhaustFlames` extension static mesh (the mod hides
the boost slot's extension meshes with the handle). The Drive part's bones are in `Dropship/Scripts/bones.lua` (for example `Drive_R_01`, `Drive_L_01`, `Drives`). No effect asset for a thruster was chosen or tested.

### T8. Recipes and unlocks (today the items are given by the cheat manager)
**Known**
- User decision (2026-12-16): the parts are unlocked and crafted at the **Advanced Vehicle Fabricator**, like any tier-6 vehicle part.
- Recipes live in `Systems/Crafting/DT_ItemsCraftingRecipes` (`row.Recipe.Outcome` map, ingredients; for example `TransportOrniEngine_Recipe` has an Outcome map, ingredients and 830 water). The dropship items are copies of the
  tier-6 Scout item rows; whether any recipe row has a tier-7 Scout item as its Outcome was **not checked**.
- Unlocks are **data assets**, not rows: `DA_TechTreeUpgrades`, nodes `TechTreeNodes/Vehicles/T6/DA_REQ_T6*` (with `m_RecipeID`), group assets, layout `SDT_TechTreeCategories`. Learned through
  `TechKnowledgePlayerComponent:ServerBuyKnowledge(FName)` (names `RCP_<recipe>` and node asset names). New nodes would be new assets: the hard unknown.
- Proven in a shipped mod (the CHOAM Tank by Zer0Dark, Nexus 130; learn the techniques, do not copy the code): a vehicle part is an item row in `CDT_BaseItems` carrying the welder tag `Items.Holsters.Deployables.VehicleBase.<Vehicle>`;
  the welder accepts an item only if it is in the vehicle's schematic row (`DT_VehicleSchematics`) and in its module table; `DataTable:FindRow/AddRow/RemoveRow` from plain Lua works on item and module tables; the game deletes
  deprecated items at load from `DA_ItemsAndRecipesToRemove.m_ItemsToRemove` (1941 names; irrelevant for rows added later).
- The cheat manager can be made (`StaticConstructObject(/Script/DuneSandbox.DuneCheatManager, pc)`, then `pc.CheatManager = it`) and `AddItemToInventory(FName, n, 1.0, 0)` gives an item: that is how test items are given.
**Not known:** how to add a recipe row and a tech node for the seven items. Read: 6.2.

### T9. Lights (only when the user asks)
**Known:** `SK_SDS_Hull` material slot 2 `ML_STS_Lights_01` has no reachable brightness or emissive parameter (only `RefractionDepthBias`). The Carrier's and Scout's own lights are `BP_VehicleLightComponent_C` spotlights and
flares (key H). The patrol ship has separate light assets in `/Game/Dune/Vehicles/FlyingVehicles/Dropship/SardaukarFaction/Searchlight/` (`MI_SearchLight`, `M_SardaukerSearchLightCone`, `MI_SpotLightGlow`, `M_BlinkingLight`,
`SM_Veh_Flying_Sard_SearchlightCone`, `LensFlare/*`). The user decided: build first, lights later on request.

### T10. Release path (committed locally, not pushed, not released)
**Known**
- Committed on master 2026-12-16, not pushed: `55e70fe` (WiseCore row-file support: `README.md`, `Scripts/main.lua`, `pieces.lua`, `tables.lua`, `build.sh`, tests; `shared/floor.lua`; `tools/floor_test.lua`; `tools/package.sh`) and the commit "Dropship 0.1.20: the Sardaukar dropship ..." (`Dropship/`,
  `tools/dropship_bones*.lua`).
- WiseCore's dev builds carry the row file and the floor trace (`WiseCore-1.1.4-rows.zip`, `WiseCore-1.1.4-floor.zip`); the WiseCore **version is still 1.1.4**, so `minVersion` cannot tell the dev builds from the release
  (bumping is the user's decision). Dropship needs the `-floor` build.
- `Dropship/mod.json` lists `supportedBuilds ["26592269"]`; the game is on 27415414 (the dev builds ran anyway).
- Other mods that carry their own floor-trace copy (to move to `shared/floor.lua` at their next change): DragBuild (`game.lua` x2), Elevator (`preview.lua`, `game.lua`), PlacementSnap (`main.lua`), Portals (`main.lua`), WiseCore (`debug.lua`).
- Welded Dropship modules are saved by NAME in the game's database: the rows must exist before the world loads on every launch, and a save loaded without the mod drops those parts (tell the user once).

## 3. To fix (known defects), current state, known possible fixes

### F3. The torch aims at hidden stand-ins, not at the visible parts
**State.**
- The torch aims at the **static kit copy** (hidden) of each part. Proven on the Carrier route: Drive, Hull, Body, Cockpit, Roof aim, show "Assemble/Repair/Customize/Detach", and detach (the user could target and remove them).
  On the Scout the user welded six parts and entered the ship (0.1.15); aiming and detaching on the Scout were not specifically reported.
- The stand-ins sit at the kit's (open) pose with one approximate shift per part (`rules.PARKED`); the visible looks are the parked pose, so the aim point is only near the visible part.
- **Chassis:** no handle of its own. The torch aims at the game's own hidden `Mesh` (the vanilla chassis), which stands inside the hull after the ship is lowered. A static kit mesh on the Chassis row was tried (0.1.9): the game
  built no component from it (negative). The user's note: aiming the visible Chassis does not work yet.
- **Hull:** the game's own hidden skeletal `Body` stays (the wings' sockets are on it); the torch through the hidden kit copy was never tried; whether the shadow-proxy children of the hidden `Body` let the player's channel through is
  not read.
- While the torch aims, the aimed part's mesh vanishes (user, with a screenshot). Logged: aiming sets the component's `OverlayMaterial` to `MI_HighlightFillVehicle` and `CustomDepthStencilValue` 20. Setting those by hand did not make
  it vanish. Cause unknown; cosmetic.
**Possible fixes (untried):** none for the Chassis other than a second way to make a component the game maps to a module (`GetVehicleModuleFromComponent` maps by component; `DuneVehicle` has `m_VehicleModulePreviewMeshes`).

### F4. Boost speed on the Scout is not measured
**State.** `rows.lua` sets `OrnithopterLightBoost_7.m_DragonflyModeBoostSpeed = 450`, the Carrier ship's number (the Scout's own tier-7 value is 100). The game reads that number once, when the boost part (the Roof) is built. The Carrier
measurement: row 105 gave 210 km/h at cruise 300, row 400 gave 379 km/h. The cap is 400 (`rules.TERMINAL_SPEED`). The user wants cruise 300 (it worked, "speed perfect", in 0.1.17; it broke later, see F9) and boost to 400 km/h.
**Next:** fly a dropship Scout with the Roof welded and read `peak=` in `events.log` with the boost on; adjust the row number (the Roof must be welded again after each change).

### F5. Things carried over from the Carrier ship and not re-tested on the Scout
Vulture off (key blanking), dust off (`isDust` matches `GroundBlast` names), animation switches and clock (gear, drives, hull, exits), the boost reading by speed (thresholds 1.25 and 1.17 times 300), the extra-seat removal (a Scout has only the pilot seat).
All were proven on the Carrier ship (6.8); the Scout runs the same code, but none of them was checked one by one on the Scout.

### F6. A look can come out hidden after a world load
**State.** Seen once (Carrier route, 2026-12-16): the Body look was `visible false` although the mod had logged "shown". Since 0.1.10 a look that should be shown and is not is shown again at every pass, and the event log says
`was hidden by something else` (first 3 per look). Cause unknown.

### F7. The wing aim point
The wing is welded by the sockets `WingFL/FR/BL/BR` of the game's own (hidden) hull `Body`; the ghost the player aims with is therefore at those sockets, whose world positions were not measured. Never
measured. The wing welds (0.1.16, user). **To do:** read the four sockets' world positions and tell the user where to aim.

### F8. The README is out of date
Its "Parts as modules" table and the "Getting in" and "first prototype" sections describe the Carrier route; several "not known" lines were answered later. Rewrite for the Scout design when the mod is released.

### F9. Cruise speed is the normal wings' speed again, no longer 300 (it worked in 0.1.17, broke later; user, 2026-12-17)
**State.** 0.1.17 flew at the 300 km/h the user asked for ("speed perfect"). The user now reports that the ship flies at the normal wings' speed instead. When it broke is not known: no test report between 0.1.18 and 0.1.21 mentions speed (the game updated to build 27415414 on 2026-12-16, the same day as 0.1.17 to 0.1.20).
**What the code does (unchanged since 0.1.17, so the write is not taking effect or something else changed):** `wingFor` sets the shared wing asset's `m_ForwardSpeedModifier` to `rules.FORWARD` (`TOP_SPEED / BASE_SPEED` = 300 / 148.5) only while a dropship has a pilot and puts the remembered original back otherwise; the vehicle's `m_TerminalVelocitySpeed` is set to 400
(`TERMINAL_SPEED`). Facts in 5.9.
**Next:** fly a dropship and read `kmh=`, `peak=` and `cruise=` in `events.log` (the animate line); read the wing asset's `m_ForwardSpeedModifier` on the ship while a pilot is in (the Scout's own is 1.1) against `rules.FORWARD`; check that `wingFor` finds the asset and that the write sticks (other code may write it back, and the shared asset can be swapped when the ship is rebuilt).

## 4. State of the work (snapshot)

- **Dropship 0.1.23** (2026-12-17): packaged `~/Downloads/Mods/Dune/dev/Dropship-0.1.23.zip`, **tried by the user: "great"**: the menu's reach (the old F2) is 35 m; Refuel and Manage show wherever Enter does.
  Dropship 0.1.22 (`Dropship-0.1.22.zip`): the menu's reach of 70 m: worked, too far. Built on top of the 0.1.21 commits of the branch `claude/reverent-borg-73ddec` (not on master).
  Dropship 0.1.21 (2026-12-17): packaged `~/Downloads/Mods/Dune/dev/Dropship-0.1.21.zip`, **tried by the user: "colliders are perfect now"**: the hull stays open, the hidden wing previews stop blocking, the Drive's widest hull is split (5.6). Committed on the worktree branch `claude/reverent-borg-73ddec` (not merged to master, not pushed).
  Dropship 0.1.20 (`Dropship-0.1.20.zip`): tried by the user, only the roof collider was right. Older dev zips are kept: 0.1.14 to 0.1.19. Needs `WiseCore-1.1.4-floor.zip` in the same folder (installed first).
- **Last tested build: 0.1.19** (user): pilot position and camera work; the pilot can exit; the floating options near the ship are in a good place; the menu shows Enter, Refuel and Manage most of the time; the collision of the parked
  roof, lower hull and drive pods was wrong (0.1.20 was the answer, 0.1.21 corrects it). Cruise 300 km/h was "perfect" (0.1.17) and is broken again (F9).
- Offline tests: `lua5.4 Dropship/tests/dropship_test.lua` = **1229 checks pass** (mutation-checked). Packaging runs all tests.
- Test ship in the live game (if still running): Scout persistence id **21465**, `BP_LightOrnithopter_Choam_C_2147478353`, carries one extra `ProceduralMeshComponent` (roof hull on `Roof_01`) and a physics-asset override on the roof look
  from live experiments (not saved; a restart undoes them). The user's test Scout "One-Winged-Angel" is uid 21421; their complete Scout is 7685 (read-only).

## 5. How the mod works (design as it stands, 0.1.21)

### 5.1 The idea
The Sardaukar dropship is built **natively**: seven parts the player gets as items and welds onto a **Scout ornithopter** (`BP_LightOrnithopter_Choam_C`) with the torch, like any vehicle part. The user chose the Scout as the base on
2026-12-16 (no crane, one seat, four wing slots that take any wing). The look is the game's own skeletal ship parts `SK_SDS_{Body,Chassis,Cockpit,Drive,Hull,Locomotion,Roof}` (`/Game/Dune/Vehicles/FlyingVehicles/DropShip/SardaukarFaction/Mesh/`),
all at **one pivot with no offset and no turn** (measured: their bounds and the static kit's share one frame). The flight, the seat, the speed, the interaction come from the Scout.

### 5.2 The seven parts (the slots of the Scout; rows in `Dropship/WiseCore/rows.lua`)
| Item (given by the cheat manager) | Slot | What the game builds | Look |
|---|---|---|---|
| Dropship Drive | engine | static component `Engine` with the kit mesh `SM_Env_Prop_Veh_SDS_Drive_01` | `SK_SDS_Drive` |
| Dropship Body | generator (`PSU`) | static `PSU`, kit `Body_01` | `SK_SDS_Body` |
| Dropship Cockpit | front hull (`Cockpit`) | static, kit `Cockpit_01` | `SK_SDS_Cockpit` |
| Dropship Hull | rear hull (`Body`) | **the game's own skeletal hull `SK_COL_Body` (no mesh edit)**, hidden; a hidden kit copy `Hull_01` carries the collision | `SK_SDS_Hull` |
| Dropship Roof | boost (optional slot, `BoostModule`) | static, kit `Roof_01` | `SK_SDS_Roof` |
| Dropship Locomotion | any of the four wing slots (a module row on each: FrontLeft, FrontRight, BackLeft, BackRight) | static, kit `LocoMotion_01` | `SK_SDS_Locomotion` |
| Dropship Chassis | none: the item **deploys a new Scout with the game's tier-7 chassis row** `OrnithopterLightChassis_7` (not edited) | the Scout's own `Mesh` (hidden alone) | `SK_SDS_Chassis` |

- Item rows: `OrnithopterLight<Type>_7` in `CDT_BaseItems` (composite table only; adding to the plain parent rebuilds the composite), cloned from the tier-6 item with the dropship name. The old Carrier ship's items stay as known items,
  renamed "Carrier Dropship ... (old)", with no module row.
- Module rows: the tier-7 rows of the slots (`OrnithopterLight<Slot>_7`) in **both** `DT_LightOrnithopter_Modules` and `CDT_BaseVehicleModules` get `m_StaticMesh` and `m_StaticWeaponCollisionOverride` = the kit mesh (soft object
  paths set with `WC_SetSoftObject`, never by Lua assignment). The game's own tier-7 rows exist for every slot; the tier-7 items are deprecated (`D_..._7`), so the tier-7 classes are spare.
- The Roof's boost row `OrnithopterLightBoost_7.m_DragonflyModeBoostSpeed = 450` is also set there.
- WiseCore applies `rows.lua` at game start (log: `N of N row edit(s) done`, the two numbers must be equal; a failed edit is retried; `rows.lua` holds 24 edit entries in 0.1.20).

### 5.3 How a part becomes visible and aimable (the hybrid: static handle + skeletal look)
- **Row rule (proven, 2026-12-16):** a module row with `m_StaticMesh` set makes the game build a STATIC component named like the slot (profile `VehicleMeshes`, collision 3), an automatic `<slot>_MeshDecals_<n>` child and a hidden
  `<slot>_None_ShadowProxyMesh` (the weapon-collision override mesh, collision 0). `m_SkeletalMesh` is ignored when a static mesh is set. A skeletal part alone cannot be aimed at by the torch: all seven `PHYS_SK_SDS_*_PhysicsAsset`
  have **zero bodies**. A static part can be aimed at and torched, and **hiding the static component keeps the aiming**: the invisible static piece is the **handle**.
- Once a second, for every Scout, `nativeParts(v)` in `main.lua` finds the static components whose mesh is `SM_Env_Prop_Veh_SDS_*_01` (`rules.partOfStatic`; the shadow proxy `rules.isProxy` and the game's `*_Preview` holograms are not handles),
  hides each one and its decals (`SetVisibility(false, true)` so the extension children go too), and shows the skeletal part (the **look**) where the handle stands.
- **The look hangs under the handle's PARENT, not under the handle**: the game destroys the handle when the part is torched off and hands its children to its parent, which left the look standing on the vehicle. The look takes the handle's
  socket, relative place, turn and scale. When the handle is gone the look is hidden; it is never destroyed (destroying live components crashed the game). A weld again shows the same look. For up to one second after a weld the static copy
  flashes.
- A look made in code is drawn at the coarsest level of detail (LOD 4: flat panels) unless forced: every look gets `SetForcedLOD(1)` (measured and proven on the Chassis: same bones, same pose, only the LOD differed).
- A look is made with its collision off BEFORE its mesh is set; a look that is shown but not visible is shown again each pass.
- Looks get the ship's animation controller (5.8). Looks made in code appeared invisible until `SetVisibility(true,false)` and `SetHiddenInGame(false,false)`.
- **Chassis:** the Scout's chassis module is found in the vehicle's module list (`v.m_VehicleModules.m_Items[k].ModuleRowIdx`, the row's place in `CDT_BaseVehicleModules` counted from 0, in `ForEachRow` order, names are plain strings)
  as `OrnithopterLightChassis_7`. The Scout's own skeletal `Mesh` (the chassis; every module hangs under it on its `Body` socket) is hidden **alone** (no propagation), and the look takes its place. `rules.OWN`.
- **Hull:** found the same way by its row; the component is the skeletal component whose mesh is `SK_COL_Body` (a real Scout's is named `Body_Custom_skeletal`; skip `*_Preview`). Not moved (its sockets are where the wing aims).
- **How a Scout with the dropship parts is recognised:** it holds a static handle with a kit mesh, or a module row `OrnithopterLightChassis_7` / `OrnithopterLightHullBack_7` in its module list (`rules.wanted`, `hasModule`).

### 5.4 Place: frames and numbers (all in `rules.lua`)
- **Ship frame:** origin at the landing gear's feet, nose +X (the engines `Drive` at -X), +Z up. **Root frame:** the vehicle's root `Chassis` BoxComponent, +X forward. Ship bounds (measured): x -1996..4646, half width 1020, feet z 2, belly
  z 73, top z 1701; the finished ship mesh is 6679 x 2041 x 1628 cm. The ship is 13 x 4 floor tiles (512 cm) and 16 m high.
- The game hangs every module on the vehicle `Mesh` socket `Body`, which stands at (100, 0, 300) in the Mesh's frame on a ship built from the Chassis item (230 up on a loaded real Scout; 500 up on the Carrier). So each handle (and
  the Chassis look, its collision copy and the empty slots' previews) is moved once by `rules.nativeShift()` (-1475, 0, -508.1 on the Carrier route; computed for the Scout from `offset()`, `MESH_PLACE`, `BODY_SOCKET` and `NATIVE_LIFT` 72).
  The looks follow the handles. A component anywhere else is left alone, so nothing is moved twice.
- **Rest height:** a landed dropship Scout's root is **174.4 cm** over the floor (line trace straight down, 2026-12-16): `rules.REST_Z`. (A complete Scout is 103.1; the Carrier 172 to 176.) The gear tips stand 72 cm under the part pivot at the
  gears-out stop (`NATIVE_LIFT`, all 20 tips).
- **Feet on the floor:** each landing, with the gears out and the clock stopped, the mod traces the floor under each of the 20 foot-tip bones (`...Foot...02`), puts the lowest on the floor + `FEET_OVER` 5 cm (the soles are under the bones; the user
  found the ship 5 cm too low with the bones on the floor) and levels the looks (`levelFeet`, `floorLift`). Step limit 400 cm; the old plane-height rule is the fallback. The trace is WiseCore's `shared/floor.lua` (`floor.under`).
- **Pilot:** the pilot's character hangs on the `Mesh` socket `Attachment_Driver_01` ((318.4, 0, 172.8) in the Mesh frame), and moving the PilotSeat component does nothing for it. So `cockpit(mine)` moves the **Mesh once** to
  `rules.MESH_PLACE` so that the socket lands on `MESH_AT` (the cockpit, root frame (-225, 0, 505)). This is the only step that gates placing the parts. Then, in a second step with 3 tries, the PilotSeat component is moved to `SEAT_AT`, and the
  camera: **the camera component** goes `CAMERA_BACK` 3000 cm back along the view axis and the arm's pivot goes to `ARM_AT` (written to both the arm and the vehicle's `m_InitialSpringarmLocation`; the game puts the arm back at that on every pilot-in).
  `camera()` checks both each pass and logs `camera of ... moved by the game`. The earlier try of writing the arm's `SocketOffset` every second was written back by the game (camera went back and forth). User: pilot position and camera **work** (0.1.18).
- **Lesson:** moving a component the game hangs things on (the Mesh) moves what hangs on it: the exit sockets, the ground checks, the Niagara effects, the lights. List what is on it before moving it.

### 5.5 Flight collision (the game's physics shapes) and rest height
- The game's flight simulation (immediate physics) takes **flagged shapes** (`bUseInImmediatePhysics`, profile `VehicleImmediatePhysicsCollision`) that exist when the vehicle's physics body is built at its first wake. A shape added in the blueprint's
  `ReceiveBeginPlay` joins; a shape added later is ignored (6.5). The mod hooks `BP_OrnithopterBase_C:ReceiveBeginPlay` (registered when the first ornithopter object appears; with a once-a-second sweep as a fallback), switches the vehicle's own
  shapes off (`rules.OWN_SHAPES`) and adds ONE thin plate (`rules.shapes()`: as wide and long as the hull, 20 cm thick, bottom 90 cm under the root). The plate sets the rest height; a tall hull box rested the Carrier ship 5.8 m up.
  User: flying collisions "spot on", rest height "spot on" (Carrier route, 2026-12-15).
- The interaction detection box and the trigger shape are enlarged to the ship (`rules.interactBox`) and checked every pass; the interaction component stands at the ship's middle (5.10).

### 5.6 The player's collision: colliders on the bones (0.1.20)
- Why: the seven skeletal parts have no collision; the only collision data is the **159 convex hulls of the kit's static meshes** (Body 38, Chassis 15, Cockpit 12, Drive 12, Hull 10, LocoMotion 60, Roof 12) in the OPEN (bind) pose, the same frame as the skeletal parts.
  The parked pose differs from the open pose by up to 540 cm (roof 377 to 540, cockpit about 150, hull plates 164 to 323 inward, drive pods about 455 inward, legs and hatches 10 to 40).
- **Proven live (user: "spot on"):** a `ProceduralMeshComponent` (`/Script/ProceduralMeshComponent.ProceduralMeshComponent`) added with `AddComponentByClass`, attached with `K2_AttachToComponent(look, FName(bone), 0,0,0,false)` at relative zero,
  `bUseComplexAsSimpleCollision = false` **before** adding hulls (default true gives no collision), `ClearCollisionConvexMeshes()`, `AddCollisionConvexMesh(verts)` (a Lua table of `{X,Y,Z}`), profile `VehicleMeshes`.
  The hull's vertices are written in the bone's bind-local frame (`v_local = q^-1 (v - t)`), so the component follows the bone's animation.
- **In the mod:** `Dropship/Scripts/bones.lua` (generated; 130 bones' place and turn in the open pose, read from the game's own cinematic dropship `BP_Cinematic_use_only__Dropship_N`: identical in two reads 6 s apart; generator
  `tools/dropship_bones.lua`, probe `tools/dropship_bones_probe.lua`). `rules.hullBone(part, box)` picks the bone, `rules.hullGroups` groups hulls per bone, `readHulls(part)` reads `mesh.BodySetup.AggGeom.ConvexElems[i].VertexData[j]` (`.X .Y .Z`) and
  `.ElemBox` from the kit mesh at run time, `makeCollider` / `hullColliders` in `main.lua` make one collider per (part, bone), `rules.HULL_BUDGET` 10 per pass.
- **Bone rule (my design; the user's verdict on 0.1.21, 2026-12-17: "colliders are perfect now"):** per part a bone family (Roof: `Roof_*` and `Tip`; Cockpit: `Cockpit*`/`Camera*`; Hull: `Hull_F*`/`Body*`; Drive: `Drive*`; Chassis: `Chassis_Hatch_*`, `hatch_*`, `Exit_*`, `Gears*`;
  Locomotion: bones containing `_Leg_`; Body: `Body`). A bone's side comes from its bind y (< -20 left, > 20 right, else centre); a hull's from its box. A hull across the centre line goes to a centre bone only; a sided hull to a same-side or centre bone.
  Nearest bone by distance from its bind point to the hull's box; bones within 25 cm are told apart by distance to the hull's centre; fallback `Body`. Result for all 159 is pinned by tests (examples: Roof hull 7 to `Roof_01`, hull 9 to `Tip`; Hull 1/6/7/8 to `Body`).
- **Responses:** a collider ignores every channel except the player's pawn channel (`rules.PAWN_CHANNEL = 2`, response block `rules.BLOCK = 2`), so the torch's and the camera's traces pass. It is on while its part is on the ship (look shown) and nobody drives
  (`rules.hullsOn`): the game refuses to let the pilot out of the seat while solid parts are around it (measured 2026-12-15).
- **The old static copies stay as the torch's targets** (handles, hidden Chassis and Hull copies) and keep the `rules.PARKED` shift; once ALL of a part's colliders are made, the old copy's pawn response is set to ignore (re-asserted each pass). If a collider could not be made,
  the old copy stays as it was and the events say `N not made`. A look that is lost or made again drops its old colliders (collision off) and gets new ones.
- **0.1.21 (user, 2026-12-17: "colliders are perfect now"; this closed the old to-fix item F1).** What the live probe of 0.1.20 on 2026-12-17 found and what 0.1.21 changed:
  1. **The hull stays open** (user: the closing hull pushed the landing gear through it, so it does not close when the player leaves and does not open when the player gets in): `rules.flags(mode, boost)`, `bOpenHull = not boost`. Measured live with a memory-only write on the Hull look
     (`bOpenHull` true, clock on 5 s, then back): **the open-hull pose IS the bind pose** (plate spacing Hull_FL_01 to Hull_FR_01 579.3 cm, bind 579.5; the bones differ only by a common sway shift, y +25, z -84). Closed, the `Hull_F*` plates slid in by 130 to 350 cm (spacing 239.5).
     So with the hull open its colliders stand exactly where the kit authored them.
  2. **The hidden wing previews were solid.** The three `Locomotion_Preview`, `Locomotion2_Preview`, `Locomotion4_Preview` StaticMeshComponents (the game's holographic wing previews, hidden) use the whole kit mesh `SM_Env_Prop_Veh_SDS_LocoMotion_01` (60 open-pose hulls each) with collision 3 and pawn response 2.
     `handlesOf` counts them as `extras` of the Locomotion part, but the pawn-ignore that follows "all of a part's colliders are made" covered only the handle copy. Now `hullColliders` sets pawn response 0 on every extra of the part too (test with a mutation check). All other old copies were already ignoring the pawn.
  3. **The Drive's widest hull is cut in two.** The kit's widest hull (2038 cm, pod to pod) was on `Drives`, a centre bone that barely moves, while the pods `Drive_L_01` / `Drive_R_01` slide in about 430 to 497 cm when the drives close (their `_02` children with them); parked, it stood as a ledge about
     300 cm past each pod. `rules.SPLIT_WIDTH = { Drive = 1500 }`; `rules.hullPieces` cuts a hull wider than that which crosses the centre line at y = 0 (`halfOf`: the points of one side plus where every inside/outside pair crosses the plane); `hullGroups` puts the left half on `Drive_L_01` and the right half on
     `Drive_R_01`. The 1094 cm hull of the inner housing stays whole on `Drives` (closed it lies inside the pods). Drive groups: `Drives` 1 shape, `Drive_L_01` 2, `Drive_R_01` 2, `Drive_L_02` 4, `Drive_R_02` 4; 160 shapes in all instead of 159. Checked offline on the parked bone poses of the Drive look: the old whole hull stood at y -989..1063,
     the two halves end at -530..603 together with their pods' own hulls (the housing hull is -522..588), heights the same (z 162..581 against 184..579).
  - Also read in the probe: the colliders follow their bones (Hull_FL_02/FR_02 centres 415 cm apart, Drive_R_02/L_02 996 cm apart parked); different looks of the same ship show the same bone with a sway offset up to 55 to 65 cm in z (the clocks stop at slightly different moments); the old copies were not the blockers.
  - The bone for a hull is still a rule, not the game's skin weights, which Lua cannot read. (Extracting them offline from the IoStore pak with CUE4Parse was considered and never started: not needed.)
- Measured bone motion (parked vs open pose), ship frame, cm: roof bones dx -222 (-403 to -138), dz -389 (-415 to -334); cockpit shell dz -152; hull plates dx -7, dz -22 (but sliding in y); exits and hatches dz -14; legs dz -12; drives dz +5 (pods slide
  in y); body dz -7.

### 5.7 Getting in, out, and the seat
- The Scout has only the pilot seat (`DriverSeatComponent` `PilotSeat`), no co-pilot or passenger seat, no crane (`BP_HarnessCableComponent` is in the Transport blueprint only).
- A dropship has 7 of the Scout's mandatory slots filled (the Scout has Chassis, Generator, Engine, front hull, rear hull, four wings; Boost and Utility are optional). While slots are empty the game's polls `Interaction:CanActivateInteraction` answer "no" for the
  enter interactions (`EnterVehicleInteraction`, `BP_EnterDriverSeatInteraction_C`) and only the menu shows. The mod hooks that function (post-hook) and answers yes for the enter interactions of a dropship Scout while `HasAllMandatoryModules` is false
  (proven live on the Carrier route and in the Scout tests: the player got in). Hooking `HasAllMandatoryModules` itself does nothing.
- **Assembly state:** a vehicle with empty mandatory slots stays in assembly state (physics off, Space does nothing). The mod clears `m_bIsInAssemblyState` and calls `OnRep_IsInAssemblyState()` (the game then switches the physics on) once all seven parts have a handle, and
  puts it back when a part is torched off (`assembly()`). Proven live (user: "full movement"). The game's holographic wing previews of empty slots (`Locomotion*_Preview`) are hidden on a complete ship.
- **Seat rules (`seatRules`):** the static handles' collision is off while somebody drives and on otherwise. When the pilot just left (`v.m_bIsPossessed` true to false), the character is put on the ground beside the hull (`rules.exitSpot`: the nearer side, ship's middle,
  halfY + 300 cm out, 115 cm over the floor): the game puts the leaving pilot at the seat socket, which is inside the cockpit.
- **Exit works (0.1.19, user):** the exit sockets `ExitSeatSocket_01/_02` hang on the `Mesh`, which stands in the cockpit; after the Mesh move the game's ground check (200 over, 500 under each socket) found no ground and Exit did nothing. The mod writes
  `m_ExitLocationGroundCheckDepth = 1500` (`rules.EXIT_GROUND_DEPTH`) to the seat. **Leaving a flying vehicle is allowed by the game itself** (the user's recording of a vanilla Scout at 507 m): never try to block or limit exits in the air.
- **The menu's reach (the old to-fix item F2; fixed in 0.1.23, the user: "great"):** the menu showed Enter, Refuel and Manage within about 10 m of the ship and only Enter farther away (the floating prompt reaches 25 to 30 m). The game offers a vehicle's lines only within a reach of its detection box, and two reaches count, the smaller wins:
  the vehicle's own `InteractableVehicleComponent.m_MaxInteractionDistance` (Scout 300 cm, Carrier 500, container 1500, sandbike 200) and the player's `PlayerInteractionComponent.m_InteractionMaximumDistance` on the character (`pawn.m_PlayerInteractionComponent`, 500 cm; its other numbers: `m_SweepInteractionDistance` 1000, `m_DiegeticMaximumDistance` 2500 = the floating prompt's reach).
  Found live (memory-only writes, the user 19 m from the box, a passive logger on a post-hook of `Interaction:CanActivateInteraction`): every line is polled about 10 times a second at every distance; Enter's two lines answer "yes" everywhere (the mod forces that, enterAllowed); `ShowVehicleManagementConsoleInteraction` and `StartRefuelVehicleInteraction` answer "yes" up to about 60 cm outside the hull box,
  flip between 2 and 3 m outside it and "no" beyond 4 m, and the player's wheel list shrinks from 3 entries to 1 at the same moment. Raising only the ship's reach (7000) or only the player's left the lines "no"; raising both (7000 and 4000) turned them "yes" at 19 m.
  **The fix:** `rules.INTERACT_REACH` = 3500 cm (35 m: the prompt's 25 m and a margin; 0.1.22 had 7000 and the user found 70 m far too much) is written to the ship's interaction component every second (interactionBoxes), and to the player's `m_InteractionMaximumDistance` only while the player is within `rules.INTERACT_NEAR` (the same 3500 cm) of a dropship's actor, put back to its own value (500, or the value found) when they leave (`playerReach`), because that value is the player's for every other piece too.
  If Refuel and Manage vanish near the far edge of the prompt (the game may measure from the component's middle, not from the box), raise it a little. Not known: whether the actions themselves are accepted from 20 m and more (the user's test showed the menu working; Refuel and Manage used from afar were not reported).

### 5.8 Animations
- The ship's own animation blueprint `AB_SDS_DropShip_C` (`.../Mesh/AB_SDS_DropShip.AB_SDS_DropShip_C`) has six bool switches `bExtendGears bOpenDrives bOpenHull bOpenExit_L bOpenExit_R bIdle` (all off = everything closed and retracted); several animations play at once and
  blend. On each of the seven components: `SetAnimClass(cls)`, `SetAnimationMode(0)`, then write the bools on `comp:GetAnimInstance()` (check `valid()` first). Animations in `.../SardaukarFaction/Animation/`: `A_SDS_DropShip_{Gears,Drive,Hull,Exit_L,Exit_R}_{Open,Close}`
  (+ `_OpenState`/`_CloseState`); durations Gears 2.92 s, others 2.50 s.
- The user's plan: landing = gears out, drives closed, both exits open; taking off = gears in, drives open, exits closed; boost on = hull and drives closed; boost off = hull and drives open. **The hull does not follow the player** (user, 2026-12-17: closing it pushed the landing gear through it): it is open whenever the ship is not boosting, on the ground too, and nothing plays when the player gets in or out. `rules.flags(mode, boost)`.
  Verified live by the user on the Carrier ship: the landing and take-off sets "look right"; later "seem to be playing right" (0.1.12).
- **The idle animation** makes the whole ship bob and does not stop with `bIdle = false`. The user has seen it and **closed it: not used**. So the clock runs for 4 s after each switch change (the first setting after build at rate 20 for 1 s) and is then stopped
  (`comp.GlobalAnimRateScale = 0`), and the pose stays. The parts must run on one clock: when a look appears, every look's controller is made again (`restartController`: `SetAnimationMode(1)` then `SetAnimClass`) and all switches are set again.
- **Flight mode** is read from the Scout's own animation instance (`AB_AOL_Chassis_C`, property `FlightMode`; enum 1 Landed, 2 StandBy, 3 DragonFly, 4 Vulture, 5 Malfunction, 6 Dive), which the game keeps current even with the Mesh hidden. Parked and low over the ground = 2, Landed 1 a
  couple of seconds after touchdown, take-off 2 to 3, landing 3 to 2 below about 7.5 m (`m_StandByModeHeightThreshold` 750 cm).
- **Boost** has no state the mod reads: not in about 200 scalar properties of the ship and its animation instance, not in `bDashing`, `m_bIsBoostPressed`, the Niagara, or the input RPC. The mod infers it from the speed in DragonFly mode: on above 1.25 times
  `TOP_SPEED` (300), off below 1.17 times (`rules.boosting`). It follows the real boost by a second or two. `v.m_bIsPossessed` is the readable pilot-in flag. (An ECS struct `OrnithopterEffectsDriverComponent` with a field `m_bBoosting` exists, T3; the mod does not use it.)
- The Scout's AnimBP has `FlightMode`; its Niagara effects live under the `Mesh`.

### 5.9 Speed
- Measured (speed lab, 2026-12-16, Carrier): flight speed = **135 km/h x `m_ForwardSpeedModifier` of the wing data asset**, cut at the vehicle's `m_TerminalVelocitySpeed`. Modifier 2 gave 249.9 flat; modifier 3 with the cap at 600 gave 404; 1.4 with cap 600 gave 189.
  **No effect:** the config's `m_MaxSpeed`, the engine row's max speed, wing and config inertia, wing and config vulture speeds. A private copy of the asset assigned to the ship changed nothing: the game reads the shared asset.
- So the mod raises the **shared** wing asset's modifier only while a dropship has a pilot, and restores the remembered original (Scout asset `LocMod_LightOrnithopter_Forward_6` = 1.1) otherwise (`wingFor`); it sets the vehicle's `m_TerminalVelocitySpeed` to 400
  (`TERMINAL_SPEED`). The Scout has an extra factor of 1.1: `BASE_SPEED` 148.5 (the cruise setting 300 flew 316 to 332 before the factor was counted). Top speed 300 without boost (`TOP_SPEED`): the user: "speed perfect" (0.1.17); it broke later: on 2026-12-17 the user reported the cruise is the normal wings' speed again (F9).
- Boost: the speed number is read once, when the boost part is built, from `DT_VehicleBoostModules` row `OrnithopterLightBoost_7` (F4).

### 5.10 The ship's own rules (carried from the Carrier route)
- **Vulture mode off:** Left Shift is the input action `IA_VehicleFlyingToggleVulture`, not a vehicle function. While a dropship has its pilot the mod writes `KeyName = FName('None')` on both entries (keyboard and gamepad) in `DunePlayerInput.EnhancedActionMappings`
  (the player's applied mappings; the game rebuilds them from the context assets when a context is added) and restores them when no dropship has a pilot. Proven by the user on the Carrier ship.
- **No dust:** Niagara systems named `GroundBlast` under the Mesh are hidden and deactivated at every pass (`dust()`): proven on the Carrier ship ("dust gone"). The Scout's are `NS_VFX_Veh_OrniLight_GroundBlast`.
- **Interaction boxes:** a Scout's detection box is half 350 x 120 x 130 and its trigger shape 500 x 120 x 120 (the Carrier's 800 x 600 x 280 and 1500 x 750 x 300). Both take the ship's size; the interaction component, whose place the prompt follows, is moved to the middle of the ship
  (0.1.18; the user: "the floating options when you are close now are in a good position"). The detection box is offset again to `INTERACT_BOX_AT` (and the menu's reach is raised, see the menu's reach above).
- **The Scout's own small collisions** (the cockpit's `Glass` and `CockpitInterior`, the boost's `ExhaustFlames`, the hull's `BodyInterior`) were invisible blocks near the gear: their collision is off (`quietChildren`).

### 5.11 Crash guard and logs
- Every call into the game goes through `step(label, f)`, which writes `ABOUT <label>` to `trail.log` before and `OK <label>` after. If the last line of the previous run's trail is an `ABOUT`, the game died or hung there and the mod does nothing and says so in `UE4SS.log`.
  The trail begins with `BUILD <n>` (`rules.BUILD`, now '20'); a trail of another build is ignored, so a new build is a new try. Delete `trail.log` to retry the same build.
- `events.log` holds the facts of the run: hook and conversion lines, `shown X`, `hidden`, `camera of ... moved by the game`, the pilot and mode lines with `kmh`, `top`, `peak=`, `feet of ...` (the tilt found and what was done), `N colliders on its bones (M hulls)`, `assembly state left/entered`, the exit line.
- Paths: mod logs `/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/Dropship/{events.log,trail.log}`; UE4SS log `/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/UE4SS.log`; the game log
  `/home/wisedragoon/Games/Steam/steamapps/compatdata/1172710/pfx/drive_c/users/steamuser/AppData/Local/DuneSandbox/Saved/Logs/DuneSandbox.log`. Timestamps are UTC (the user is UTC-3). Crash stacks: `python3 -I tools/crashstack.py`.

## 6. Game facts (reference; all read or proven)

### 6.1 Vehicle data model
- **Classes:** `DuneVehicle` > `DuneFlyingVehicle` > `DuneOrnithopter` > `BP_OrnithopterBase_C` > `BP_LightOrnithopter_Choam_C` (Scout), `BP_TransportOrnithopter_CHOAM_C` (Carrier), `BP_MediumOrnithopter_CHOAM_C`. Others in the world: container, water container, sandcrawler, sandbike,
  buggy (`BP_TankBase_C`), treadwheel. The game's own dropship is **not a vehicle**: `PatrolShip < Actor` (spline movement, searchlight), `BP_Cinematic_use_only__Dropship_C < Actor`, `BP_dropship_C < Actor`; no pawn, no seat, no input, no physics.
  There is no dropship row in any data table (52,747 rows read).
- **Tables:** `DT_VehicleTemplates` (a row per vehicle: actor class + `m_Templates` map of module sets; `OrnithopterLight` has T0, T4_Inventory, T5_Boost, T6_Combat, T6_Polar), `CDT_BaseVehicleModules` (composite, 688 rows),
  per-vehicle module tables (`Modules/DT_LightOrnithopter_Modules` has tiers 0, 4, 5, 6, 7 for Chassis `Chassis`, Generator `PSU`, Engine, HullFront `Cockpit`, HullBack `Body`, Locomotion FrontLeft/FrontRight/BackLeft/BackRight `LightOrnithopterChoamWingsFL/FR/BL/BR`,
  Inventory `InventoryModule`, Boost `BoostModule`), `DT_VehicleBoostModules` (rows `OrnithopterLightBoost_0/4/5/6/7`, dragonfly speed 40/55/70/85/100), `DT_VehicleSchematics` (row `LightOrnithopter`, title "Scout Ornithopter"; also `LightOrnithopterChoam`),
  `DT_VehicleModuleSubTypes`, `DT_Vehicle{Power,Shield,Weapon,Harness}Modules`, `DT_PlaceableData_Vehicle` / `CDT_PlaceableData`, item tables `DT_BaseItems_Vehicles`, `DT_ItemTableBuildables`, `DT_ItemTableWeapons`, composite `CDT_BaseItems`.
- **A part's chain:** item row (three type tables + the composite: base item, buildable item with `BuildableStats.BuildableType` = placeable row name, weapon item with `HandheldRef` = `BP_Deployable_Tool_1_C`, the deployer) -> placeable row (`m_Placeable` soft class) -> that class' CDO property
  `VehiclePlaceableModule.m_VehicleModule`, an **FName = the module row key** (read with NativeRead) -> module row (`m_ItemTemplate`) -> mesh fields. Scout item rows: tier 6 = `OrnithopterLight{Chassis,Engine,Generator,HullBack,HullFront,Boost,Locomotion,Launcher}_6`; the game's own tier 7
  items are `D_OrnithopterLight*_7` ("Mk7", deprecated).
- **Module row fields:** `m_MeshComponentName`, `m_StaticMesh`, `m_StaticWeaponCollisionOverride` (the torch's collision, separate from the visible mesh), `m_SkeletalMesh`, `m_AnimClass`, `m_Materials`, `m_ExtensionMeshes` (a TArray that cannot be grown from Lua), `m_StaticData` (stats), `m_DurabilityStats`.
- **Slot enum** (exe order, read on the Carrier): 1 Chassis, 2 BodyHull, 3 CockpitHull, 4 Locomotion, 5 Generator, 6 Perk, 7-8 Utility1-2, 9 Engine, 10-14 Locomotion2-6, 15-16 Locomotion7-8, 19 BodyHull2, 20 BodyHull3, 21 BodyHull4 (17 and 18 not established). Scout wing slots `Locomotion..Locomotion4` have `m_ParentSlot` BodyHull and group tag `wings`.
- **The wing:** the wing placeable class (`BP_OrnithopterLightLocomotionPlaceable_7_C`: `m_bSelectModuleBySocket` true, `m_ParentModuleType` 2 BodyHull, `m_VehicleModule` group `LightOrnithopterChoamWings`, `m_SocketModuleAssignments` WingFL/FR/BL/BR to the four rows) picks the slot
  by the **sockets `WingFL/FR/BL/BR` of the hull component**. The game's skeletal hull `SK_COL_Body` has them (tier 6 and 7 use the same mesh and `AB_COL_Body`); a static kit hull has none and a static mesh cannot get sockets. With the static hull the torch said "Could not determine ModuleID!
  Check module hierarchy and sockets." (0.1.15). Hence the Hull part keeps the game's own hull (0.1.16).
- **The weld refuses** while a module of the same group with a different tier remains. A weld uses the row of the slot aimed at.
- **A live vehicle's module list:** `v.m_VehicleModules.m_Items` entries {UniqueId, ModuleRowIdx, ModuleType, MaxDurability, ...}; torch-removed modules vanish from it. **Removing a module from Lua does nothing** (`ServerRemoveVehicleModule`, `ClientRemoveVehicleModule` tested); the torch's own detach fires only
  the `ClientRemoveVehicleModule` hook.
- **Vehicle components:** root `Chassis` (BoxComponent, not valid as `v.Chassis`: use `v.RootComponent`), `Mesh` (skeletal, the chassis; everything else hangs under it, every module component at relative 0 on socket `Body`), `SpringArm` and the camera (children of `Mesh`),
  `TriggerShape` (root child), `VehicleInteractionComponent` (root child, class `InteractableVehicleComponent`, `VehicleInteractionComponentAutoBoxCollision` its child), seats on the root, `Body` (hull), `Cockpit` (static `CTO_Cockpit_Glass`, `CTO_Interior` extension children on the Carrier).
  Scout read: `Mesh` at (150, 0, -112) in the root, `PilotSeat` (-27, 0, -3), `SpringArm` root-relative (270, 0, 138), interaction component (320, 0, 85); only `PilotSeat`; no harness; 12 Niagara on the test Scout.
- `v.m_bIsPossessed` is true while a player drives. `v.m_bIsInAssemblyState`, `HasAllMandatoryModules()`, `IsInAssemblyState` are readable. The persistence id is `v.m_VehiclePersistenceComponent.UID.UID`.

### 6.2 Row editing (WiseCore)
- `WC_*` natives (`WC_FindRow`, `WC_AddRow`, `WC_SetSoftObject`, `WC_Root`) are registered only for mods in `core.cpp` `AllowedMods` (WiseCore, DevBridge). Dropship edits rows through WiseCore's row file, applied at game start by `applyEdits` (retries failed edits). Row file format
  (`Dropship/WiseCore/rows.lua`): list of edits `{ tables, row, from, values, text, soft }`; helpers `item()`, `slot()`. Offsets seen: module row soft mesh fields at +72 and +168; `m_StaticMesh` cleared by zeroing the soft path bytes +16..+31.
- Row names with a numeric suffix are split into base text + number: `_7` is (comparison index of the base text, 8) (`T.rowKey`); `FName(text, FNAME_Add)`; `FName(i):ToString()` prints a `_0` suffix for number 0 in this build.
- Raw-memory facts (build 27415414): `VehiclePlaceableModule` offsets: `m_bSelectModuleBySocket` 2448, `m_ParentModuleType` 2449, `m_SocketModuleAssignments` 2456 (TMap, 80 bytes, stride 24), `m_VehicleModule` 2536 (the old 2528 is stale), `m_AttachToVehicle` 2544. A PlaceableData row's soft class path is an FName at row+704+16.
- Adding a row to the **plain** parent table rebuilds the composite (works, game stayed alive); WiseCore avoids it by adding to the composite only.
- Reading a data table: plain row reads are safe; text columns via `DataTableFunctionLibrary.GetDataTableColumnAsString(tbl, FName(col))` (returns a RemoteUnrealParam; `:get()` reads the TArray of strings).

### 6.3 Flight speed (see 5.9). Other values
Carrier config read: `m_VultureModeMaxSpeed` 200, `m_VultureModeMaxSpeedFactor` 1.5, `m_TerminalVelocitySpeed` 250, `m_OdometerSpeedLimit` 175, `m_CachedBoostConfig` on the vehicle (`VehicleBoostModuleTableRow`; read 2026-12-15 on a Carrier ship: `m_DragonflyModeBoostSpeed` 85, `m_VultureModeBoostSpeed` 270, `m_BoostData.m_MaxTime` 60; read 2026-12-16 on test ship 21400 after the mod's row edits:
105 and 275 with `m_GroundVehicleBoostForce` 0; the Scout's tier-6 boost row is 85).
Unboosted Carrier about 130 to 135 km/h, boosted 170 to 190 (DragonFly), vulture caps at 198.

### 6.4 The ornithopter config (`v.m_OrnithopterConfig`, read live on the Carrier ship with `m_MaxSpeed` written to 300 by the mod; writing `m_MaxSpeed` and `m_DragonFlyBoostModifier.MaxSpeedFactor` live had no effect, see T2; the effect of writing any other field was never tested)
```
m_MaxSpeed=300 (game 120)               m_StandByManeuverSpeed=16        m_StandByVerticalSpeed=10      m_StandBySpeedFactor=0.1
m_StandByLandedDistance=200             m_StandByManeuverDistance=5      m_StandByModeHeightThreshold=750   m_StandByEnginePowerConsumption=0.3
m_DragonFlyGroundAlignedVelocityHeightThreshold=1000    m_DragonFlySpeedScalingHeightThreshold=1400
m_MaxAltitudeRange   Lower {Type 1, Value 75000}  Upper {Type 0, Value 90000}
m_BrokenEngineMaxAltitudeRange  Lower {Type 1, Value 0}  Upper {Type 0, Value 90000}
m_MinHeightWithAttachment  Lower {Type 1, Value 2000}  Upper {Type 0, Value 4000}
m_LocomotionModifierDataAsset -> /Game/Dune/Systems/Vehicles/Ornithopter_Locomotion_Modifier/WingConfig_TransportOrnithopter_Default_6 (shared)
m_YawTurnRateCurve -> /Game/Dune/Systems/Vehicles/Blueprints/Curves/Steering/C_LightOrnithopter_YawDeltaToTurnRate
m_DragonFlyBoostModifier  MaxSpeedFactor 1.3  MaxPitchFactor 1  MaxRollFactor 0.5  PitchRateFactor 1  YawRateFactor 0.1  RollRateFactor 0.5
m_DragonFlyFiringModifier MaxSpeedFactor 0.2  MaxPitch 0.2  MaxRoll 0.2  PitchRate 0.1  YawRate 1  RollRate 0.1
m_DragonFlyHarnessModifier MaxSpeedFactor 0.2 MaxPitch 0.1 MaxRoll 0.1  PitchRate 0.1  YawRate 0.8  RollRate 0.1
m_DragonFlyDashMaxSpeedMultiplier=3     m_VultureModeMaxSpeedFactor=1.5  m_VultureModeMaxSpeed=200  m_VultureModeDiveSpeedMultiplier=1  m_VultureModeAirResistance=0.02
m_VultureMode{PitchToSpeedGain,SpeedToGravity,SpeedToPitchDown,RollToYawMultiplier,PitchToYawMultiplier,CameraDeltaYawToRoll} -> CurveFloat assets (C_PitchToSpeedGain_Default, C_SpeedToGravity_Default, ...)
m_DragonFlyModeBoostLateralReductionFactor=0.5   m_DragonFlyLinearInertia=0.97   m_BrokenEngineMaxSpeedMultiplier=0.5   m_SandwormEngineThreatPerSecond=1
m_ForceVultureOnBrokenEngine=true       m_CriticalStateMaxSpeedMultiplier=0.75
m_StandByConfig / m_DragonFlyConfig: Pitch {Damping 0.85, TurnRate 50, MaxAngle 10, TurnRateMultiplier 2}  Yaw {Damping 0.85, TurnRate 50, MaxAngle 0, TurnRateMultiplier 1}  Roll {Damping 0.9, TurnRate 45, MaxAngle 10, TurnRateMultiplier 4}
m_VultureConfig: Pitch {0.95, 75, 75, 0.03}  Yaw {0.95, 50, 50, 0.02}  Roll {0.95, 100, 65, 0.03}     m_VultureModeSpeedToRollFactorRange X 1.3 Y 0.7     m_RelativeInputAxisScale=60
```
Wing asset of the Carrier: `m_ForwardSpeedModifier` 1, inertia 0.9925, `VultureModeMaxSpeed` 140. Scout read (test Scout 21421): `m_MaxSpeed` 115, `m_TerminalVelocitySpeed` 250, boost `MaxSpeedFactor` 1.5, dash 3.0, wing asset `LocMod_LightOrnithopter_Forward_6` forward modifier 1.1.
`m_VehicleInputData` (axes, `m_bIsBoostPressed`, `m_bIsBrakePressed`) exists; `m_bIsBoostPressed` and `bDashing` never turned on although the boost works.

### 6.5 The flight simulation (Funcom immediate physics; Carrier tests, 2026-12-15)
- The sim body is created at the vehicle's **first wake** (game log `SetImmediatePhysicsAwake: Waking up the vehicle for the first time` then `CreateAndSetupImmediatePhysics: PersistenceId = N` a few ms later), not at spawn. On a loaded world that is when the player first enters or a probe wakes it.
- It takes the vehicle's components flagged `bUseInImmediatePhysics` (a BoolProperty on every PrimitiveComponent; on the Carrier exactly 4 of 133: root `Chassis`, `ImmediatePhysicsLeft/Right/BodyCollision`). **A flagged component added at run time after the vehicle exists, or while it exists
  but before the body is built from a probe, does NOT join; one added in the blueprint's `ReceiveBeginPlay` DOES.** Own shapes can be moved, switched off (`bUseInImmediatePhysics=false`), and the root box can be switched off; boxes are the one shape kind proven to join. The sim does not follow live
  size or transform changes of shapes, and `SetImmediatePhysicsEnable(false/true)` does not rebuild the body.
- **The rest height of a parked vehicle is set by its suspension and the lowest of its shapes' bottoms**, not by the visible mesh. On a dead-flat floor piece a Carrier with its four own shapes off (and a box 9 m above the hull) rested at root = floor + 142.7 cm; a normal parked Carrier with its own shapes rests at 172 to 176; a tall box made it rest 5.8 m up; a thin plate with its bottom at root -90 gives 176 to 178 (Carrier). The contact is soft (a capsule sank 314 cm).
  One shape on one side gives a shaking, unstable rest: use a symmetric set.
- Global caps: `dw.ImmediatePhysics.MaxVehicleBounds` 7000 cm (the ship's 6679 fits), `AntiClipping.VehicleExtentsScale` 0.8, `NudgeVehiclesToSurface` on.
- Destroying a shape on a live vehicle crashed the game (1.2 #7).
- The hook `BP_OrnithopterBase_C:ReceiveBeginPlay` fires through ProcessEvent; `DuneVehicle:OnAssemblyStateChanged` never fired when hooked. Hooks registered on `HasAllMandatoryModules` and `OnAssemblyStateChanged` never fired (6.1, 5.7).

### 6.6 Input, audio, ECS, abilities
- Enhanced Input actions: `IA_VehicleFlyingToggleVulture`, `IA_VehicleFlyingHarnessRelease`, `IA_VehicleSeatChange`, `IA_VehicleExitVehicle`, `IA_VehicleAbility{Primary,Secondary,Tertiary,UseCurrent,Next,Previous,ToggleAbilitiesWindow}`; contexts `IMC_FlyingVehiclePilot(_2)`,
  `IMC_FlyingVehiclePilotVultureMode`, `IMC_FlyingVehiclePilotHarnessRelease`. Keys while seated: Q = `IA_VehicleAbilityPrimary` (boost, a toggle), C = Secondary, X = Tertiary, H headlights, E exit, F interaction wheel, F1-F8 seat change, RightShift `IA_AutoFly`, LeftShift vulture.
  The player's applied copy: `FindFirstOf('DunePlayerInput').EnhancedActionMappings` (90 entries, struct array: `m.Action`, `m.Key.KeyName`). Vehicle contexts are inactive on foot (`QueryKeysMappedToAction` gives 0).
- The vehicle has a GAS `DuneAbilitySystemComponent` ("AbilityComponent": `SetUserAbilityActivationInhibited`, `TryActivateAbility`, `ServerTryActivateAbility`) and 5 `DuneVehicleSeatComponent` + `DriverSeatComponent` on a Carrier. `DuneOrnithopter` has only three UFunctions (`ServerStartHovering`, `ServerHarnessRelease`, `OnHarnessStateChanged`);
  the vulture toggle has none. The input RPC `DuneVehicle:ServerReplicateInputToServer` is called about 880 times in a flight (hookable; reading its element array is the risky array access).
- Audio events are Wwise events in the audio structs (T3); no Ak components exist in the world.

### 6.7 Assets and kit facts
- Skeletal parts: `/Game/Dune/Vehicles/FlyingVehicles/DropShip/SardaukarFaction/Mesh/SK_SDS_{Body,Chassis,Cockpit,Drive,Hull,Locomotion,Roof}` (one shared skeleton `SKEL_SK_SDS_DropShip_Skeleton`, 133 bones incl. `SK_SDS_DropShip` root and two `_Target` bones, all scale 1;
  `SK_SDS_Chassis_CtrlRig`), physics assets `PHYS_SK_SDS_<Part>_PhysicsAsset` (**zero bodies**), anim blueprint `AB_SDS_DropShip`. Note the folder is `DropShip` in some index paths and `Dropship` in others.
- Static kit (the torch handle and the collision data): `/Game/Dune/Environment/SetDressing_Vehicles/Meshes/Dropship/SardaukarFaction/Meshes/SM_Env_Prop_Veh_SDS_{Body,Chassis,Cockpit,Drive,Hull,LocoMotion,Roof}_01` (note `LocoMotion`) and `_MD` versions. The `_MD` meshes are the **decal layers** (`ML_Env_Prop_Veh_SDS_<Part>_DM`); the static
  kit with the decals looked bad to the user (decision: skeletal parts only). Static kit bounds: Body x -1996..3563, Roof x -1349..4646 z 858..1701, Drive y +-1020, Cockpit x 161..2016 z 509..1149, LocoMotion z 1.8..552, Hull z 73..741; all share one frame with the skeletal parts.
- Skeletal material slots: Cockpit = Cockpit, `ML_SK_SDS_Cockpit_DecalMaterial`, `ML_STS_Glass_01` (the glass); Hull = Hull, DecalMaterial, Lights, Glass; Body = Body, DecalMaterial, Lights; the others = part + DecalMaterial. The finished mesh `SM_Sardaukar_DropShip`
  (`/Game/Dune/Systems/BigShip/DropShip/Mesh/`) paints all 10 slots with one material and has no collision and no sockets; it is not used.
- The ship's reference animation set also exists for the water-shippers dropship (`/Game/DLC/B1C4/Environment/Ships/WaterS/`) and `/Game/Dune/Systems/PatrolShip/A_SDS_DropShip_Idle`.
- Bind (open) pose: the five `BP_Cinematic_use_only__Dropship` actors show it; `GetSocketTransform(FName(bone), 2)` is component space.
- A skeletal look made at runtime: `K2_LineTraceComponent` always misses it (use non-skeletal components for traces); `GetClosestPointOnCollision` returns -1 for no body.

### 6.8 What was proven on the Carrier ship (the first route, now off)
The dressing route (every Carrier of id >= 21357 became the ship; `rules.DRESSING = false`) proved: the 7 skeletal parts at one pivot look right and complete; the plate fixes rest height; hidden static kit copies give the player collision (legs, belly, body "now perfect"); the Mesh origin in the cockpit puts the pilot
there; the animation controller driven by flight mode, pilot and boost looks right; cruise 300; boost via the row; vulture off; dust off; assembly-state flip gives flight; the enter hook; exit teleport. Its code and tests stay for the speed, animations and landing gear. The Carrier route was
dropped for the Scout because of the crane, the extra seats, and the hull slot and wing order the Carrier forced.

### 6.9 The tank mod (reference for techniques, not to copy)
`~/Downloads/Mods/Dune/ChoamTank 1.1.0 (WPS) 130 ... .zip` ("CHOAM Tank (Solo)" by Zer0Dark, Nexus 130, WPS launcher). It proves in a shipped game: item rows with the welder tag, schematic slot lists (`m_CraftingSchematic.m_VehicleSlots`: slot type to {`m_SlotName`, `m_ModuleList` of
`FEVehicleModuleTemplateID`, an opaque wrapper: copy the id from the module row's `m_StaticData.TemplateId`}), module tables, cheat-manager item giving, tech-tree unlocks by data assets and `ServerBuyKnowledge`. Its author calls a vehicle spawned by the cheat manager a dead end (module-less, the save drops it).
Spawning a vehicle from a placed piece is not a viable build route.

### 6.10 UE4SS / Lua API facts used
`LoadAsset`, `StaticFindObject`, `FindAllOf`, `FindFirstOf`, `FName(...)`, `NAME_None`, `NotifyOnNewObject`, `RegisterHook` (post-hooks can change a return value), `LoopInGameThreadWithDelay` + `CancelDelayedAction`, `AddComponentByClass`, `K2_AttachToComponent(parent, FName(socket), 0,0,0, false)`,
`K2_SetRelativeLocationAndRotation`, `SetStaticMesh`, `SetSkeletalMeshAsset`, `SetVisibility(bVis, bPropagate)`, `SetHiddenInGame`, `SetCollisionEnabled`, `SetCollisionProfileName(FName, true)`, `SetCollisionResponseToChannel(2, 0)`, `SetForcedLOD(1)`, `GetBoundingBox`/`Bounds`, `GetSocketTransform`,
`GetAllSocketNames()` (plain Lua table of FNames). `KismetSystemLibrary:LineTraceSingle(pawn, from, to, 0, false, {}, 0, hit, true, ...)`; read hit heights as `from.Z - hit.Distance`. `K2_LineTraceComponent(start, end, complex, false, false, {}, {}, {}, {}, ...)` takes tables for all four out parameters.
`FindAllOf('ProceduralMeshComponent')` works. `KismetMathLibrary:UtcNow()` returns empty tables. `FName:GetNumber` does not exist. The DevBridge probes the running game: `tools/bridge.sh <file.lua>` or `-e '...'`.

## 7. Test history by version (what the user saw)

- **0.1.0 to 0.1.14 (Carrier route and parts as modules):** see 6.8. The parts-as-modules route was proven part by part on a Carrier: a part item welded with the torch, aimed, detached, reloaded after save (the first two on 2026-12-16 04:12-04:31 UTC; Body, Cockpit, Roof checked 0.1.5; fresh weld survives save and reload).
  The weld test used an item `OrnithopterTransportEngine_7` with an edited `MaxDurability` marker, which the welded module entry showed.
- **0.1.15 (first Scout build):** six parts welded and shown, the enter prompt worked, the user got in and out. **The wing failed** ("Could not determine ModuleID!").
- **0.1.16:** the Hull is the game's own `Body`; the wing welds; the ship enters, flies and lands. The user's findings: rests about 1.1 m too high, no Manage/Refuel in the outside menu, collision offset to one side, character sits too low, cruise 316 to 332 (wanted 300), camera too close and clipping, interaction only from a small spot.
- **0.1.17:** floor trace for the feet, colliders follow the looks, the Scout's small collisions off, boxes the ship's size, cruise 300, camera back. The user: boxes good (wants the menu at the ship's centre), speed perfect, sideways collision ok; pilot too low (known), camera moving back and forth every second, about 5 cm too low,
  the character stood in the air on top of the closed ship (the colliders were the open pose).
- **0.1.18:** pilot through the Mesh move, camera component, interaction component at the ship's centre, floor trace in WiseCore. The user: pilot position and camera work; stuck inside the ship (Exit did nothing).
- **0.1.19:** exit ground check depth 1500. The user: it let me out; the parked collision mesh is lower than the visual one (screenshot with the character clipping); menu mostly shows all three options, sometimes only Enter; floating options near the ship are in a good place.
- **0.1.20:** colliders on the bones (5.6); detection box offset (the menu's reach, 5.7). Tried: only the roof collider is right, the lower hull and the drive are as before, some Hull-item collisions are missing; the menu result is not reported.
- **0.1.21 (2026-12-17):** hull open on the ground and no hull animation on getting in or out (user's finding: the closing hull clips the landing gear); hidden wing previews stop blocking; the Drive's widest hull split in two halves (5.6). The user: colliders are perfect now.
- **0.1.22 (2026-12-17):** the menu's reach: the ship's and the player's interaction reaches raised to 70 m (above). The user: it works, 70 m is far too much.
- **0.1.23 (2026-12-17):** the menu's reach halved to 35 m. The user: great. This closed the old to-fix item F2.

## 8. Dead ends (do not retry)

- **Physics-asset route:** the seven `PHYS_SK_SDS_*` assets have 0 bodies; `SetPhysicsAsset`/override on a look does not give collision. `GetPhysicsAsset()` is not callable from Lua (a "NONE" reading was a failed call).
- **One shift per part for the player's collision** (`rules.PARKED` used as collision): cannot follow telescoping parts (roof 3.9 m, hull plates 3 m, drive pods 4.6 m). Replaced by bone colliders; `PARKED` stays only for the torch stand-ins.
- **`m_MaxSpeed` of the config or the engine row, inertia values, private wing-asset copies** as the speed lever: no effect (5.9).
- **Static mesh on the Chassis row:** the game builds no component from it (0.1.9).
- **A static kit hull on the Hull slot:** the wing cannot find its slot (no sockets).
- **Removing a module from Lua** (`ServerRemoveVehicleModule`, `ClientRemoveVehicleModule`): no effect.
- **Resizing or moving a live vehicle's shapes after the sim body exists, or adding flagged components later:** ignored.
- **A placed piece that spawns a vehicle** (cheat-manager spawn): module-less, the save drops it.
- **One "Sardaukar drive" module on a stock vehicle** (the first idea): rejected by the user (a converted Carrier cannot be taken apart, one module cannot set armor, fuel and boost).
- **The idle animation** (bobbing): closed by the user, not used. Freezing the clock mid-sway leaves parts misaligned by up to about 1 m: hence the controller returns only with the flight animations and a common clock.
- **Writing the camera arm's `SocketOffset` every second:** the game writes it back.
- **Hooks that never fired:** Ak functions, `ServerStartHovering`, harness and ability functions in flight; hooking `HasAllMandatoryModules` and `OnAssemblyStateChanged`.
- **The crane `CanAttach` hook** (Carrier): unproven; gone with the Scout (no crane exists there).
- **Preview and reference actors** spawned by earlier probes were cleared (they do not survive a restart).

## 9. Practicalities

### 9.1 The mod's files
- [Dropship/mod.json](mod.json): version 0.1.23, `loadAfter` WiseCore, requires WiseCore >= 1.1.4, UE4SS 3.0.1-1140-gf58e8f84.
- [Dropship/Scripts/rules.lua](Scripts/rules.lua): the numbers and rules, no game calls (tested offline). [Dropship/Scripts/main.lua](Scripts/main.lua): the game calls (about 1300 lines; functions listed in section 5).
  [Dropship/Scripts/bones.lua](Scripts/bones.lua): generated, never edit by hand. [Dropship/WiseCore/rows.lua](WiseCore/rows.lua): the rows WiseCore applies.
- [Dropship/tests/dropship_test.lua](tests/dropship_test.lua) (a fake game; every method call on a null object fails the test, as it would crash the game) and `tests/hulls.csv` (the 159 hull boxes). Mutation checks were run by sed-breaking one line and confirming a failure.
- Outside the folder: `shared/floor.lua` (floor trace, loaded through `NativeSharedFolder`; loading stops with a message if missing), `tools/floor_test.lua`, `tools/dropship_bones_probe.lua`, `tools/dropship_bones.lua`, `tools/trail.lua` (the crash-guard trail helper).

### 9.2 Build, test, package
```bash
lua5.4 Dropship/tests/dropship_test.lua            # offline tests (1229 checks)
luac5.4 -p Dropship/Scripts/main.lua               # syntax check
PACKAGE_DIR=$HOME/Downloads/Mods/Dune/dev tools/package.sh Dropship   # runs all tests, writes Dropship-<version>.zip
```
Never run `tools/package.sh` without `PACKAGE_DIR` (it writes to the release folder). WiseCore's dev zip: `cd WiseCore && XWIN=/home/wisedragoon/Git/dune-mods/.xwin PACKAGE_DIR=$HOME/Downloads/Mods/Dune/dev ZIP_SUFFIX=-floor ./build.sh package` (the `.xwin` toolchain folder lives in the main checkout; `ZIP_SUFFIX` and `PACKAGE_DIR` are read by `tools/zip_mod.sh`). The user installs the zips themselves and restarts the game; they say "ready" or "back".

### 9.3 A live-test session
Ask the user to install `WiseCore-1.1.4-floor.zip` then the Dropship zip, restart, and say "back". Read the logs (5.11). While the user is testing, make no bridge calls and change nothing. A world load logs `N of N row edit(s) done` (WiseCore), the hook registration (it takes about 18 tries, around 18 s), `convert ... via BeginPlay asleep=true`
for a Scout holding a part, and `shown <part>` lines. The success check for the flight collision: the `convert` line comes BEFORE the game log's `CreateAndSetupImmediatePhysics` for that vehicle.

### 9.4 Probing the game (DevBridge)
`tools/bridge.sh <abs path to a chunk>`; a chunk is one Lua file run in the game; it keeps no state; write a log file for anything that needs game time. Read-only reads are allowed when the game is up and the user is not mid-test; **writes are announced first** and are memory only (a restart undoes them).
To dump a data-table row, read it through `WC_FindRow(tbl:GetAddress(), nameIndex, number+1)` and `NativeRead` (the address `FindRow` returns is not the row), or read text columns with `GetDataTableColumnAsString`. The cheat manager gives items (6.2, T8). A multi-tick test is ONE chunk that starts its own loop and cancels it.
Never run a probe on the user's real vehicles (Carrier 17290, Scout 7685) except to read.

### 9.5 Test vehicles
Scout 21465 (the test ship, `..._2147478353`), Scout 21421 ("One-Winged-Angel", the user's test Scout, one wing), Scout 7685 (the user's complete Scout, read-only), Carrier 17290 (the user's real Carrier, read-only), Carriers 21357, 21392, 21400, 21464 etc. (old test ships). Ids only go up; instance names change at a world load, so find a vehicle by id or by position.
A fresh ship for a test: craft or be given the Chassis item and deploy it (a new Scout with the tier-7 chassis), then weld the other six items (the user welds; items are given by the cheat manager).
