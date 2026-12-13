# Portals: plan and findings (started 2026-12-11)

Status: **released as 1.0.0** (2026-12-12, Nexus mod 132). Everything below is the research and the history that led to it: the
probes, the dead ends and the decisions. The README is the description of the mod as shipped.

## What the user asked for (2026-12-11)

A buildable portal made of three kinds of pieces, a pentashield in the opening, and a console that picks the destination
and holds the fuel.

- **Pillar:** `SM_Env_Ecolab_Conan_Arch_Int_Column_Stone_Medium_02` (107 x 105 x 510 cm) scaled to a normal column's height
  (the Atreides Center Column), wrapped in `SM_DLC_B1C2_Env_Ecolab_Col_Sheathe_01` (366 x 366 x 1175 cm, a transparent hologram
  sheath; a uniform scale of about 0.33 gives 121 x 121 x 388 cm, the pillar's size). It snaps to a tile corner or a tile middle,
  like a column, or onto another pillar (stacking). (The user first had the two meshes the other way round and corrected it on
  2026-12-11.)
- **Arc:** the same two models lying down, one tile long. It snaps onto pillars, or onto another arc.
- **Console:** `SM_DLC_B1C2_Env_Prop_ForgotEco_HandscannerConsole` (185 x 106 x 185 cm, taken as it is or a little larger).
  Draws 500 power, is renamable (its default name is unique, its 3D coordinates), and has a storage that takes
  **only Spice Residue**. On placing it checks (like the Elevator's shaft scan) that a portal stands: aligned pillar stacks
  joined by enough arcs.
- **Shield:** `SM_ComBarrier` (766 x 40 x 516 cm) fills the opening. Off when the console is off or the base has too
  little power; red with no fuel, no destination or an unpowered destination; green when it works.
- **Network:** next / previous interactions pick the destination (as in the Storage Sorter and the ATM). Crossing on foot
  or in any vehicle moves you to the target portal. Fuel (Spice Residue) is pooled over every console of the network:
  player 10, Sandbike or Treadwheel 15, Buggy or Scout Ornithopter 20, Assault Ornithopter 30, Carrier Ornithopter 50,
  its Cargo or Water Container while carried 40.
- **To investigate:** teleporting a player in a vehicle, and between maps (Hagga Basin, Polar Cap, Deep Desert).
- The user says recolouring the shield, noticing a crossing and resizing models are already solved (see "Prior art").

## Prior art in this repository

The MODDING-NOTES sections named "Recolouring a prop's material", "Walk-through gates" and "Scaling models" were written in sibling branches and are not merged into this one yet.

| Need | Where |
|---|---|
| Recolour a prop's material (`Shield Color`; the colour table needs a lowercase `r`, upper-case `G`, `B`, `A`) | MODDING-NOTES "Recolouring a prop's material" (in the section "Building many pieces from Lua") |
| Notice a crossing (poll, segment test, cooldown, one loop cancelled by its handle) | MODDING-NOTES "Walk-through gates: noticing the player pass a vertical area"; our version of the maths is `Scripts/gate.lua` |
| Scale a model, even or per axis | WiseCore `model.scale`; `SetActorScale3D` on a spawned actor (MODDING-NOTES "Scaling models") |
| Teleport a player | `K2_TeleportTo` (Elevator 0.1) |
| Teleport a vehicle with its physics, seated players, and through pentashield boxes | `Elevator/Scripts/game.lua` `carryVehicle`, `vehicleIgnores`, `shieldsAcross`; MODDING-NOTES "Vehicles" |
| Extra meshes on a placed piece, re-added after a load | Elevator `addPart` |
| Steer the build preview onto a spot (snap) | `Elevator/Scripts/preview.lua`, with the `PreviewSteeredBy` handshake with Placement Snap |
| Next / previous / Manage prompts | `ATM/Scripts/prompt.lua` (borrowed interactions: PetAnimal E, QuickDeposit F, EnterTurretSeat hold E) |
| Find what stands near a point from the building pieces | MODDING-NOTES "Building pieces by position" (instanced building components, 512 cm grid) |

## What the code reading settled

1. **WiseCore pieces are placeables only, but the game's columns are building rows.** (Corrected 2026-12-11: an earlier
   version of this file said the game had no column to build on; probe 1 had only searched the *placeable* table.) The
   columns are rows of `CDT_BuildingData` in the build groups `Pillar` (center) and `Pillar_Corner`, with
   `m_bIsPillar = true`, a mesh (`m_StaticMesh`) and a tier; every set has them (Atreides, Harkonnen, Water Shipper,
   Smuggler, Sardaukar, CHOAM...). **What a piece snaps to is the group's, not the mesh's:** the group row names a socket
   setup (`m_SocketSetup.Name` = `Pillar`, `Pillar_Corner`, `Wall`, `Arch`...; the sockets themselves are in another table
   keyed by that name) and the groups to ignore (`m_IgnoreBuildableGroups`); the column meshes have no sockets. So **a copy
   of a column row with our mesh, in the same group, should snap exactly like the game's column**: to a tile corner or a
   tile middle, and one storey (384 cm) above another column. WiseCore does not add building rows yet: it needs rows in
   `CDT_BuildingData`, a display name and a menu entry, and a cost (a cost is per group and tier, a tier is a key of the
   group's `m_BuildableTierData` map: `Pillar` has Tier0 Stone 8, Tier1 Stone 10, Tier2 Plastone 12; WiseCore already writes
   costs through map edits for its placeables). **Unverified, and the risk to test first on a throw-away piece:** how the game
   loads a building instance whose row is missing (a placeable falls back to its class; a building piece may be dropped from
   the save). The arc is still open: see "Decisions" below.
2. **The storage filter exists in the game.** `DT_ItemTableContainerItems` has one row per placeable row with
   `AllowedItems` / `AllowedTags` / `bInvertListLogic`; the Sand Silo (`SandContainer_Placeable`) takes SpiceSand,
   SpiceResidue, FlourSand and MelangeSpice (MODDING-NOTES "Specialized storages"). A copy of that row under our row
   name, with the other three removed by Lua (the set has `Remove`), gives a game-side filter. WiseCore's `tables` only
   writes numbers and booleans, so the set edit is the mod's own Lua. **Unverified:** whether a manual deposit and a
   move honour it for a row of ours, and whether a Sand Silo base can draw power.
3. **The item id is `SpiceResidue`.**
4. **Piece sizes from the Model Viewer's `picked.txt`:** the four meshes listed above, `SM_ComBarrier` at
   `/Game/Dune/Effects/Abilities/Pentashield/SM_ComBarrier`.
5. **The pentashield's collision must be off** on our spawned shield (it is a visual here), or walking through it and
   `K2_TeleportTo` both fail; the game's own shields block Pawn and Vehicle (MODDING-NOTES "Vehicles").
6. **A portal 2 km away may not be loaded** (`FindAllOf` will not see its console, its power cannot be read). The mod
   keeps a registry file of portals (place, name, last known power), like the Elevator's `parked.txt`.
7. **Names:** the rename field accepts only letters, digits, `.`, `-`, `'` and spaces. The default title is shown from the
   place ("12 -34 5", metres) while no name is set, as the Elevator names floors, instead of writing a name.

8. **Fuel the game cannot reach is not fuel.** `network.lua` counts only consoles on the departure console's map that can
   be read now (`reachable`); a console 2 km away that is not loaded is out until the Storage Sorter's every-base storage
   technique (MODDING-NOTES "Build from storage, and every base's storage") is checked for emptying it.
9. **The arrival offset belongs to the traveller:** half its length along the gate's normal plus a margin (a Carrier's pivot
   120 cm past the plane leaves most of its body in the frame, and `TeleportTo` refuses a move that ends inside something).
10. **The id (the place in metres) changes when a console is moved.** Keep a chosen destination and the registry through
    a move the way the ATM's `models.follow` does (by the actor's identity, re-keyed when the place changes).
11. **A carried container is attached to its Carrier** (Elevator `G.vehicles` skips vehicles with an attach parent): it
    travels with the Carrier's teleport; probe 3 only confirms the class names.
12. **The rename rules** (letters, digits, up to 4 of `. - '` and space, at most 2 digits in a row, no leading or trailing
    space) mean a typed name can never hold a coordinate: the place stays the id and the default title, never a name.

## Probes to run (read-only, `tools/bridge.sh`, one at a time)

Rules: `IsValid()` before any method call, also on lookups; no `RestartMod`; no `pc.Character`; each probe is one chunk
that returns at once (no loop). The user is asked before the first one.

| Probe | Answers |
|---|---|
| `probe1_bases.lua` | which placeable rows draw power and have a storage (the console's base), which column / pillar / arch rows exist (the pillar and arc bases), how the game names power classes |
| `probe2_meshes.lua` | the four meshes' real boxes and materials (the shield's colour parameter), the building column meshes' heights (the scale of the pillar) |
| `probe3_vehicles.lua` | every vehicle class (the fuel table), and whether a carried container is attached to its Carrier |
| `probe4_travel_search.lua` | any function in the game that moves a player between maps (search only, nothing is called) |

## Build order (each step offline-tested, then tried in game)

1. Geometry: `frame.lua`, `gate.lua`, `network.lua` (**done**, `tests/frame_test.lua`, `tests/network_test.lua`).
2. Pieces in `WiseCore/pieces.lua` (bases from probe 1) and their models: pillar, arc, console.
3. Snap spots and the build preview (pillar, arc), with the scan that fixes a built piece.
4. The console: scan of frames around it, the shield spawned in the opening, off / red / green.
5. The on-foot teleport, one gate watcher (one loop, cancelled by its handle on a world change).
6. Next / previous, the title, rename, the registry file.
7. Fuel from the storages (Spice Residue only), pooled over the network.
8. Vehicles (and a carried container), then the cross-map investigation, which blocks nothing else.

## Decisions (the user, 2026-12-11)

1. **Pillars and arcs are our own placeables with our own snapping**, not building rows: our snap reaches all 5 spots of a tile
   (its 4 corners and its middle) with **one** pillar piece (a building row needs a Center and a Corner piece), and the arc
   snaps to pillars and to arcs, which no game wall or half wall does (the user tried: walls do not snap to columns).
   The user's warning: **do not base them on a chest**; a chest-based piece may break in mid-air, and stacked pillars stand in
   mid-air. The Elevator's pieces are chest-based (`SpiceSilo_Placeable`) but stand on floors.
   **Open: which placeable row is the base** (see "The base" below). The model is then complete and scaled
   (`m_StaticMeshScaleOverride` exists on placeable rows, WiseCore `model` too): the stone column scaled to 384 cm with the
   scanner ring.
2. **The console** is a placeable (Small Storage Container base: it needs the storage) whose power draw is the open test above.
3. **Harness and teleporting:** probe 6 with the container hanging (2026-12-11) settled it, see below.

### Probe 6, container hanging from the Carrier (2026-12-11, `probe6_carried.out`)
- The carried `BP_ContainerVehicle_C`: `IsBeingHarnessed()` true; `m_HarnessParent` = the Carrier; `GetAttachParentActor()` = the
  Carrier; its root component is attached to the Carrier's `Chassis` box; it hangs 200 cm under the Carrier.
- The Carrier itself: `IsBeingHarnessed()` false; `m_HarnessedVehicleId` = `UID=7777` while it holds a load (the load's
  `m_HarnessedVehicleId` and a free vehicle's are 0). Not needed: the load is found from the load.
- **So the harness is a real attachment:** moving the Carrier moves what it holds, and a portal need not move the load (the
  Elevator's `G.vehicles` rule of skipping a vehicle with an attach parent is right). A trip's load = the vehicles whose
  `m_HarnessParent` is the vehicle that crosses (use that, not the attach parent, which a vehicle could have for other reasons).
- Not yet tried: teleporting a Carrier that holds a load (does the harness survive `K2_TeleportTo`?). One live test later.

### The base (open)
Placeable rows have the fields `m_bMustBeAttachedToSocket`, `m_bIgnoreTerrainOverlap`, `m_bForceAutoAlign`, `m_PlaceableNormal`
(floor 0,0,1; ceiling lamps 0,0,-1; wall lamps and banners 1,0,0), `m_StaticMeshScaleOverride`, `m_bMustBeAttachedToSocket`
(probe 11, probe 12 lists all 1123 rows: 49 socket-only). Floor-standing, socket-free rows without inventory are tables, chairs,
plant pots and floor lamps (`Table`, `Chair_1_Placeable`, `PlantPot_S_Placeable`, `Neut_FloorLamp_1_Player_Placeable`...).
What the game says about a piece placed in mid-air or on top of another placeable is not known (Placement Snap's notes: the
crosshair on an existing item gave "Invalid surface orientation"). It cannot be read from data: it needs one live test, a throw-away
mod with the same scaled model on three bases (the chest as control, a table, a floor lamp) that the user tries to stack.

## Defaults in the code (the user can correct them)

- You come out on the far side of the target's opening, continuing the way you were going, turned by the difference
  between the two gates, standing at the same place across the opening and the same height over the floor (`gate.arrive`).
- Vehicles arrive the same way (turned by the same difference), clear of the plane by half their length.
- A portal whose frame is broken keeps its console; only the shield goes.
- Frames: two stacks of pillars an exact number of tiles apart with an arc over every tile, at any joint of the stacks
  (pillars above the arcs are allowed; a column on the floor below does not hide a portal above it).

## Probe results (2026-12-11, game build 27097626, world `/Game/Dune/Maps/Arrakis/SOC_1/Survival_1`)

Probes 1 to 4 as planned, plus `probe5_power.lua` (also read-only), asked by what probe 1 showed.

### Probe 1: the bases
- 44 placeable rows draw power (`m_PowerConsumption`): fabricators (10 to 150), refineries (15 to 1500; the Large Spice
  Refinery 500), Recycler 15, Repair Station 20, Deathstills (200 and 350), the Sub-Fief Consoles (10 to 15), Windtraps,
  the Industrial Cooling System 400, the doors (Prudence 5) and the pentashield surfaces (3). **None is a plain storage.**
- **No placeable row is a column, pillar, beam or arch** (the only name match is a debug gate), but that is the placeable
  table only: the columns are building rows, see "What the code reading settled" 1 and probe 7.
- Power in the game is a **circuit** kept by the base's Sub-Fief Console (`BP_Totem_C.m_PowerCircuits`, with water and
  inventory circuits beside it). Every placeable has the delegate `m_NotifyOnCircuitPowerUpdated` and power on / off
  audio events; pieces with a switch also have a `BP_PowerConsoleMeshComponent`. No boolean such as "is powered" is
  reflected (`IsPlaceableOn()` tells whether the piece is switched on).
- **Open (the next test):** whether `values = { m_PowerConsumption = 500 }` on a Small Storage Container based piece
  enrols it in the circuit (it has no power switch part). If not, the fallback base is the Recycler (15 power, 25 slots,
  a switch part), whose window is a Recycler's, so the storage would need our own window or the sorter's open-a-storage
  technique. Reading the circuit (produced, consumed, this piece's share) needs one more probe on `m_PowerCircuits`.

### Probe 2: the models (cm, around the pivot)
| Mesh | Box | Slots | Notes |
|---|---|---|---|
| `SM_Env_Ecolab_Conan_Arch_Int_Column_Stone_Medium_02` | x -54.8..52.3, y -51.6..53.1, z -0.5..509.4 | 1 | scale 0.753 for 384 cm (a floor's wall height; loaded Atreides Outpost column 123 x 123 x 384, Desert Mechanic column 386); the "Atreides Center Column" itself was not loaded in the world, the user can name which height to match |
| `SM_DLC_B1C2_Env_Prop_ForgotEco_HandscannerConsole` | x -92.4..92.4, y -58.4..47.6, z -0.1..184.5 | 3 (scanner, emissive, wall) | layered materials |
| `SM_DLC_B1C2_Env_Ecolab_Col_Sheathe_01` | x, y -182.8..182.8, z 0..1175 | 1 | transparent emissive hologram (`M_Ecolab_Transparent_Emissive`: `Emissive Intensity` 3, `Opacity Intensity` 0.12) |
| `SM_ComBarrier` | x -383..383, y -39.8..0.2, z -8..508 | 1 | `MI_VFX_Pentashield_Base`: vector **`Shield Color`** (0.356, 0.444, 0.521), `Glow Intensity` 4.99, `OpacityFinalMul` 0.126; thin along Y with the pivot on one face |

No mesh has sockets or simple collision (`CollisionTraceFlag` 2): every solid part needs a box added, as the Elevator does.

### Probe 3: vehicles (re-run 2026-12-11, after the user built a water container)
Classes: `BP_Sandbike_CHOAM_C` (under `BP_SandbikeBase_C`), `BP_TreadWheel_C`, `BP_Buggy_CHOAM_C` (under `BP_TankBase_C`),
`BP_LightOrnithopter_Choam_C` (Scout), `BP_MediumOrnithopter_CHOAM_C` (Assault), `BP_TransportOrnithopter_CHOAM_C` (Carrier),
`BP_ContainerVehicle_C` (Cargo Container), **`BP_WaterContainerVehicle_C`** (Water Container: a class of its own; the first
run was before it was built), `BP_SandCrawler_CHOAM_C`, plus drones and harvesters. `Scripts/network.lua` `kind` maps a
class name (or the names of its parents) to a price kind. The user's prices: Sandcrawler 35; a Carrier pays its own 50 plus
the price of **everything it carries**: a container 40, any other vehicle its own price (`network.lua` `trip`).
None of the ten vehicles in the world was carried: the Cargo and the Water Container stand set down in the base.

### Probe 6: how a Carrier holds a vehicle (reads; nothing was being carried)
The game calls it a **harness**: `DuneVehicle.m_HarnessParent` (a `DuneVehicle`: the carrier, valid only on a carried vehicle),
`DuneVehicle:IsBeingHarnessed()`, the carrier's `m_HarnessedVehicleId` (a `PersistenceActorId`), the events `OnBeginAttachHarness`
/ `OnEndAttachHarness`, `DuneOrnithopter:ServerHarnessRelease()` and `OnHarnessStateChanged(ChildVehicle)`, and a
`BP_HarnessCableComponent_C` on the Carrier (containers have a `Harness Cable` component). So a trip's load is every vehicle
whose `m_HarnessParent` is the carrier. Not yet seen on a vehicle that is really being carried: to confirm, the user holds a
container (or a bike) with the Carrier and probe 6 is run again (it only reads).

### Probe 4: travel (names only, nothing called)
- **The game's own checked teleport:** `DuneBlueprintFunctionLibrary:TeleportTo(Actor, DestLocation, DestRotation, bIsATest,
  bNoCheck, OutErrorMsg)` (a test flag and an error message), `TeleportPlayerCharacter(PlayerCharacter, DestLocation, DestRotation)`,
  `PlayerController:ServerTeleportTo(Actor, AbsDestLocation, DestRotation, bIsATest, bNoCheck)`, and a fade with a loading
  screen: `JourneyUtils:TeleportToWithFadeAndLoadingScreen(PlayerController, Location, Yaw, bUseZAxis, Reason, FadeOutDuration)`.
  `DuneVehicle:MulticastOnTeleported`. To try for vehicles, instead of `K2_TeleportTo` plus ignore lists.
- **Between maps:** `DuneTravelApi:CanTravelToDestination(PlayerActor, TravelDestinationName, OutDuneMapId)` (a check first),
  `RequestTravelByDestination(PlayerController, TravelDestinationName, callbacks, Reason, TravelDialogType, TargetDimension...)`,
  `RequestTravelToHomeDimension`, and the cheat manager's `TravelTo(MapName, X, Y, Z, Yaw)`, `TeleportToMap(MapName, ...)`,
  `TravelToByDestination(TravelDestinationName)`, `PrintAllThisServerTravelDestinations()` (lists the destination names).
  `TravelDestinationComponent` marks the places in the world. `VehicleTravelComponent` (invite passengers, prepare travel)
  and the dialog flag `bLeavingVehiclesBehind` show the game's own map travel does not carry every vehicle.
- A map change reloads the world: the mod's Lua stays, its world objects do not (every cached actor must be dropped on the
  map-change hooks). Whether a single-player world can reach the Deep Desert or the Polar Cap this way is unknown.

### Probes 7 to 9: the columns and the arch
- **Probe 7:** the building row's own fields: `m_StaticMesh`, `m_StaticMeshReduced`, `m_bIsFoundation`, `m_bIsPillar`,
  `m_OverrideCollisionDetectionPercentage`, `m_CollisionDetectionOffset`, `m_bUseStaticMeshForCollisionCheck`,
  `m_bUseOverrideCollisionPercentage` (true for the columns), `m_AttachedPlaceables`; and the shared base row:
  `m_BuildableGroupType`, `m_BuildableTier`, `m_BuildableFaction`, `m_DisplayName`, `m_BuildableIcon`, `m_bRequiresTotem`,
  `m_CanBePlacedFunctions` (one entry), `m_BuildingMenuOrderWeight`. The Atreides column mesh is 123 x 123 x 384 cm with no
  sockets and no simple collision (the game collides it by the row's override percentage).
- **The groups** `Pillar` and `Pillar_Corner` differ in `m_IgnoreBuildableGroups` (3 and 47 groups) and in their socket
  setup name; both have three tiers (Tier0 Stone 8, Tier1 Stone 10, Tier2 Plastone 12).
- **Probe 8, the game's own Arch:** `Watershippers_Arch_01` (group `Arch`, Tier1, Stone 15) is a free-standing gate arch of
  573 x 1651 x 1188 cm: not our arc (and none is built in the world).
- **Probe 9:** reading a group's `m_SocketSetup` as a struct gave nothing (the field is a row-name handle), but reading its
  `.Name` gave, per group: Pillar -> `Pillar`, Pillar_Corner -> `Pillar_Corner`, Wall -> `Wall`, Wall_Half -> `Wall_Half`,
  Railing -> `Railing`, Floor -> `Floor`, Foundation -> `Foundation`, Arch -> `Arch`, Door_Frame -> `Door_Frame`,
  Passageway -> `Wall`. So the setup is a name looked up in a table not read yet.
- **Probe 10:** `m_AttachedPlaceables` is non-empty on 46 building rows (door frames, hatches, prudence doors); an entry is
  `AttachedPlaceableData { m_PlaceableType (EBuildableType: a placeable row), m_RelativeTransform (a Transform) }`.

### Probe 5: power (see Probe 1)
`probe5_power.lua` printed the power-named properties of the placeable classes and of a placed Sub-Fief Console, Recycler,
pentashield and Small Storage Container; the Small Storage Container has the power delegate and audio events but no power part.

### The base test (built 2026-12-11, `Portals/basetest/`, package `~/Downloads/Mods/Dune/PortalsBaseTest-0.0.2.zip`)
A throw-away WiseCore mod with three pieces (build menu, WiseCore tab, Foundations; 1 Stone each), all showing the pillar model
(Column_Stone_Medium_02 at scale 1.1 x 1.1 x 0.753 = 123 x 115 x 384 cm) on a different base: **A** the Small Storage Container
(`SpiceSilo_Placeable`, storage zeroed, the control), **B** the basic table (`Table`, part `SM_Prop_Basic_Table_01`), **C** the small
plant pot (`PlantPot_S_Placeable`, part `SM_Env_Prop_Choam_PlantPot_Small`). The floor lamp was left out: its lights are separate
parts (probe 13 lists the parts). The user tries each: on the ground, on a roof or upper floor, on top of the same piece, and
whether it survives leaving the area and a reload. Result goes here; delete the mod and its pieces afterwards (the rows are in saves).

**Result of the base test (the user, 2026-12-11):** A, B and C behave the same: fine on the ground; they can not be placed on top of
each other and do not attach to ceilings. The game's reason: **"not enough support"**. So the base does not matter; the game's own
placement check refuses a piece that stands on another placeable. Probe 14: every one of our rows (and the game's table, pot, lamp and
chest rows) has exactly one check, `PlaceableCanBePlaced` (the check No Placement Block removes, replacing it with
`InsideLandclaimCanBePlaced`), while the game's columns use `BuildingCanBePlaced` (784 rows). Not yet known: whether "not enough
support" comes from `PlaceableCanBePlaced`. Next test: the user switches No Placement Block on (live, no restart) and tries to stack A/B/C
again. If that lifts it, our mod does the same on its own rows only (a runtime edit of `m_CanBePlacedFunctions`, as that mod does).
If not, the refusal is elsewhere (the server's stability check) and needs its own probe while the preview is aimed at a piece's top.

**Retest with No Placement Block on (the user, 2026-12-11): all three bases stack.** B had said "Invalid position" with it off. So the
refusal is `PlaceableCanBePlaced` (support / corner probes / overlap), and the base does not matter. The user: copy the technique, no
third-party dependency. First built as a permanent swap (a WiseCore field `placeAnywhere`, used by `PortalsBaseTest` 0.0.3): with it,
all tests passed with No Placement Block off, but see below: it was replaced by the gate. The 0.0.3 zip still has that field; its pieces
simply stay strict now. Still not known: whether stacked pieces survive a reload, and where the preview stands when the crosshair is on a
pillar's top (the game stands a piece on any surface it aims at).

**Result of the `placeAnywhere` test (the user, 2026-12-11, No Placement Block off):** all tests pass: A, B and C stack. The user's
screenshot shows the side effect: with the game's check gone the pieces go **anywhere**: hanging from the ceiling, floating, and tilted
(the game aligns a placeable to the surface it aims at). This is what our own snapping must own, since the game no longer says no:
- **Upright always:** yaw snapped to the building grid, no tilt (pitch and roll forced to 0 by the preview steering, as the Elevator does
  for its consoles).
- **Spots:** the preview follows the crosshair onto the nearest of the 5 spots of the floor tile under it (4 corners, middle), or exactly 384
  cm above a pillar (one storey), or an arc's end on a pillar top; arcs snap to pillar tops and to arcs.
- **No valid spot near the aim:** the preview stays on the last valid spot, never in mid-air by itself. (Open: what to do when the crosshair is
  on no floor at all; the Elevator lets the game's preview stand there and snaps once built.)
- **Base:** table (`Table`), the user's no-chest rule; the plant pot works too but could have planting attached. Not vetoed yet.
- The test pieces are in the user's save: dismantle them before removing PortalsBaseTest (without it each loads as its base piece).

**Second finding (the user, 2026-12-11, screenshot): with the gate open, a piece goes in mid-air whenever the crosshair is not on the
floor.** So the open question above is answered: **no valid spot = refused**, never free. Design: the gate is **not permanent**. The row keeps
the game's strict check (`PlaceableCanBePlaced`); the Portals steering loop swaps that entry to `InsideLandclaimCanBePlaced` only while the
preview stands on a valid spot (a floor tile's 5 spots, one storey above a pillar, an arc end on a pillar top) and swaps it back otherwise,
so off a valid spot the game itself says "not enough support" and refuses, red preview, nothing built. The swap lives in **WiseCore** (the user, 2026-12-11: Portals needs WiseCore anyway and another mod may want the same):
a piece field `placementGate = true`; the mod opens and closes the gate with the shared variable
`WiseCore.PlacementGate.<row>` (1 open, 0 or nothing closed) and WiseCore applies it within a frame (`T.setGate`, the loop in
`Scripts/main.lua`, offline-tested in `tests/tables_test.lua` and `tests/main_test.lua`). **Proved live with the user (04:16, held preview
aimed at mid-air, nothing moved): strict showed "not enough support", open showed green, strict red again, open green again, so the game
re-reads the list every frame.** Not yet seen: the build click itself, with the gate open (it will be in the first real piece). 


## State, 2026-12-11 (pillar built, not yet tried in game)
Built: `Scripts/spots.lua` (spots, floor and blocker checks, gate decision; `tests/spots_test.lua`), `Scripts/main.lua` (preview steering,
pillar list, gate driver, build log; `tests/main_test.lua` runs it against a fake world), `shared/building_grid.lua` (the Elevator's grid
finder plus `floorAt`; `tools/package.sh` now checks every shared file a mod ships), `WiseCore/pieces.lua` (Portal Pillar, table base,
`placementGate`). Dev packages (no version bumps) in `~/Downloads/Mods/Dune/dev/`: `Portals-0.0.1.zip`, `WiseCore-1.0.2.zip` (with the gate).
Decisions to confirm with the user: building pieces (walls, floors) do not block a pillar; triangle floors have no spots yet; no Col_Sheathe_01
sheath around the column yet (a WiseCore piece has one model). To read in the log after the test: spot lines, "frame N" lines (pitch, roll,
gap: are 1 cm / 1 degree the right tolerances?), "built a pillar ... the gate was open" (click-time check), and whether a stack spot's
preview stays upright.
Done 2026-12-12 (offline; not tried in game): Storage Sorter's "Refill generators" also fills the Portal Console with Spice Residue (`WC_PortalConsole` in `StorageSorter/Scripts/feed.lua`'s machine list; no new setting).

Decision (the user, 2026-12-11): a pillar or arc is refused when anything is in the way (no spot = refused, not the game's free placement), and the console's check of a valid structure fails while ANYTHING stands in the portal's opening, so adding a chest afterwards shuts the portal down. To build after the first live test of the pillar.

Triangle floors (the user, 2026-12-11: a triangle's side is as long as a square tile's): pillar spots there are the 3 corners and the middle (`spots.triSpots`, geometry from the Elevator's floors.lua). Coded and tested offline, NOT in the dev zip yet (the user was testing the previous zip), not tried in game.

## Pillar steering and aiming: what the logs and probes showed (2026-12-11, third test)

- **The preview's glide** (33 frames of the user's log, aim still): each game frame the preview moves 0.70 of the way to its target,
  G (the game's own spot, where the crosshair is) plus the handler's offset T, and the offset takes effect one frame late:
  `p[i+1] = p[i] + 0.70 (G + T[i] - p[i])`, T[i] being the offset the mod read in frame i. The 44 % in MODDING-NOTES is wrong for
  this build (or measured per half frame). A controller that assumed 0.43 swung the offset 100 cm every few frames: the shaking.
  `spots.watch` works out G from the last two frames, `spots.steer` writes T = spot - G.
- **A placed pillar has a full-height collision box** (probe `research/pillar_collision.lua`, `research/pillar_trace.lua`): the
  column mesh's own box, 90 x 88 x 510 cm, SimpleAsComplex, blocks Visibility and Pawn; a level trace hits all four pieces of a stack
  48.7 cm from the axis. No collision fix is needed.
- **Aims at the 3rd pillar and above failed** because `spots.pass` compared the line of sight's length to the hit with a slack of 60,
  and on a line pitched 60 degrees up the 50 cm skin is 100 cm of line. Now the sideways distance counts, and the hit point itself.
- **The exact corner of four floor tiles is a gap** (probe `research/seam_trace.lua`): a line straight down hits nothing there (or 3 cm
  toward one neighbour; a floor 8 cm off), a camera ray hits the side of a tile (normal z 0) up to 7 cm under its top. The floor and the
  tile are looked for at 5 offsets (0 and 6 cm round the hit), and any of the four tiles will do, they all have the corner.

## The runaway offset: the game sometimes snaps the preview (2026-12-11, fourth test)

The user's log (19:11, 19:12, 19:14) showed the handler's offset running away (T up to 1e100, then NaN) after a big jump of the aim (sky to
ground, or off a pillar onto the floor): the in-game "errors" were the game's own build refusals flashing, not Lua errors (UE4SS.log had none).

- The preview has two ways to follow its target, the game's own spot G plus the offset T. **Glide** (usual, aim still): `p[i+1] = p[i] +
  0.70 (G + T_read[i] - p[i])`, the offset written in a frame takes effect a frame late. **Snap** (after a big change of the spot, on
  dozens of logged frames, ratio 1.00): `p[i+1] = G + T_read[i+1]`, the offset just written takes effect at once.
- The old estimator assumed the glide. In a snap its error grew 2.1 times a frame (the sign flipping), so T ran away within 40 frames.
- Now `S.watch` works G out under both hypotheses and takes the one that explains the preview's last move (and sits within 1000 cm of
  where the camera's line hits); while the aim moves (the hit point jumps more than 60 cm in a frame) G goes along with the hit point; a
  frame with no usable number is skipped. `put` never writes a NaN or an offset past 6000 cm: it holds the preview over the game's own
  spot (gate shut) instead.
- The log now says `regime A -> B` when the preview's behaviour changes (once a second at most), and the trace lines carry the regime.
- `tests/replay_rows.lua` holds real frames of the logs (open loop): a still aim comes out as glides within 20 cm of the hit point, the
  frames after the jump as snaps.
- Unknown: what triggers a snap (distance? target change?). The next log's `regime` lines will tell; k also looked like 0.74-0.83 when
  the preview was far from its target (stack approach), 0.70-0.74 near it.

## The preview blob (2026-12-11): the preview is drawn without Nanite, from the mesh's LOD steps

Probed live (read only, `research/preview_mesh.lua`, `preview_material.lua`): the preview's mesh component has `bDisallowNanite = true`
(the placed pillar's has false) and a dynamic instance of the game's ghost material `MI_Building_Materialization_Brush` (the game sets only
the two colours; the material is a dithered translucent "materialization" shader). `ForcedLodModel` was 0 (automatic) and the column mesh has
5 LOD steps. Forcing the preview's mesh to LOD 0 (`SetForcedLodModel(1)`, `research/preview_lod.lua`) turned the blob into the column
(the user confirmed, 2026-12-11), so the coarse steps were the cause. `Scripts/main.lua` now does that once for each pillar preview
(`fullDetail`). Forcing Nanite on (`bDisallowNanite = false`) was also tried (`preview_experiment.lua`) but the user did not see that stage.

## The sheath (2026-12-11): a second mesh on each pillar, added by the mod

The user pointed out that the Elevator and the crane already combine meshes: a WiseCore piece shows one mesh and the mod adds the others as
components of the placed actor (`AddComponentByClass`, attached to the model; they are not saved, so a scan adds them again after a load).
`Scripts/main.lua` does that for the pillar: `sheathe(actor)` adds `SM_DLC_B1C2_Env_Ecolab_Col_Sheathe_01` (no collision, no shadow) to the
preview once and to every placed pillar without one (`scanSheaths`, every 3 s). Numbers found by eye and **confirmed by the user ("chef's
kiss", stacked pillars show one continuous pattern)**: world scale 0.34 x 0.34 x 0.437 (the hologram's circuit lines run from 177 to 1069 of
its 1175 cm, so this puts them on the pillar's 0..384 cm), its foot 80 cm under the pillar's foot (relative z = -80 / the column's z scale).
Live try-out: `research/sheath_try.lua` (MODE add / remove, every placed pillar). The arcs will use the same sheath, turned.

## Arcs (2026-12-11): first build

- **Piece** `WC_PortalArc` (`WiseCore/pieces.lua`): the same column lying along the piece's X (model rotation pitch -90, scale 1.1 x 1.1 x 1.0041 so it
  is 512 cm long, one tile), the piece's origin the middle of its bottom face, so the spot's z is the plane it rests on. Same base (Table), same
  gate technique, cost Stone 1 (the user has not priced it), same sheath as the pillar (scale 0.34 x 0.34 x 0.581, foot -105.8 cm along its length).
  The model's numbers come from the mesh's bounds, not from a sight of it: the user's first look decides.
- **Spots** (`spots.lua`, `S.chooseArc`, `S.arcTaken`; tests in `spots_test.lua`): aiming at a stack of pillars puts an arc on its top (z = the
  top of the stack), along the tile's grid (the pillar's yaw + k x 90), toward the face the crosshair is on (or, if the line of sight only passes
  the pillar, the face toward the camera); a taken side gives the next nearest. Aiming at an arc puts the next arc on from its nearer end:
  turned toward the side hit when the crosshair is on the arc's side (more than 30 cm from its axis), else straight on. An arc has no front
  (0 and 180 degrees are one spot). Nothing else is a spot: an arc needs something to hang on (the gate shuts, the game refuses).
- **Blocker box** for an arc (`main.lua`): 512 x 120 x 120 over the plane. Like the pillar's, it ignores every building piece (walls, foundations, this mod's own
  pieces: `IsA(BuildingBase)`), so an arc can pass through a wall or a taller stack; only players, vehicles, props and the like refuse it. The user's
  "anything in the opening" rule belongs to the console's structure check (later), not to placing pieces: tell the user, they may want it stricter.
- **Held choice**: the spot is kept while the crosshair wobbles near where the choice would change (`arcStick` 0.25 cosine on a pillar's diagonal,
  `arcStickAlong` 60 cm round an arc's middle, `arcStickLat` 15 cm round the straight/turned line); tests have controls proving the path flips without it.
- **Live check of the model numbers (bridge mock on a placed pillar, `research/arc_try.lua`)**: pitch -90 makes the mesh's length run along the piece's +X and
  its thickness along -Z (as computed); the arc's length is -0.5..511.4 cm from its origin, so the origin shift -255.5 puts it at -256..256 of its middle.
  Sheath at foot -105.8 covers the circuit lines from about -2.5 to 516 cm. A reused preview actor gets its sheath re-set for its kind.
- `main.lua` is now kind-driven (`PIECES`): the preview's row says pillar or arc; each has its own gate variable, box and sheath numbers.
- Not done: the frame check still wants arcs from the log of placed pieces (`S.arcs` lists them), the console, the shield.

- **Arc height, corrected by the user (2026-12-11, screenshot of the mock): "the top part of the arc should match the top edge of the pillar".** The first
  build rested the arc ON the pillar (its bottom at the stack's top). Now the arc's TOP face is level with the pillars' top (1.1 cm over the spot's
  height = 0.5 cm over the pillar's top, so the faces do not fight) and the arc sits in the top 119 cm of the pillars, axis to axis: the piece's
  origin is the middle of the arc's TOP face at the stack's top (`model.location` z -59.1, box offset z -58), so `frame.lua`'s `arcRise` stays 0 and the
  spots did not change. Mock on the live game: `research/arc_try.lua` (add puts it on the highest pillar, remove takes every mock away).

## Console piece (2026-12-11, built offline while the user tests the arcs; NOT in the dev zip yet, not tried in game)

- `WC_PortalConsole` in `WiseCore/pieces.lua`: Small Storage Container base (window, Manage, Rename), the Model Viewer's hand-scanner model and box, cost Stone 10
  (placeholder), section Foundations like the other Portals pieces. `values = { m_bCanConnectToPowerCircuit = true, m_PowerConsumption = 500 }`: probe 11 showed
  the Small Storage Container's row has `m_bCanConnectToPowerCircuit = false` and the rows that draw power have it true, so both are set. UNVERIFIED: whether the
  base's circuit then lists the piece and its 500 (the first thing to look at in game: the base's power screen, and whether the piece "works" without power).
- Storage: `tables` copies the Sand Silo's row in `DT_ItemTableContainerItems` (SpiceSand, SpiceResidue, FlourSand, MelangeSpice). `main.lua` `trimFilter` cuts the
  set down to SpiceResidue (Remove each other item, Add if missing) and checks it, looking again once a minute (WiseCore puts the row back if the game reloads
  the table). UNVERIFIED: `TSet:Remove`/`Add` on this struct set (WiseCore uses `TSet:Add({ Name = FName(...) })` elsewhere; the strings Remove/Contains/Empty exist
  in UE4SS.dll); the log line `the console storage filter: ... -> ...` says what happened. UNVERIFIED too: that a deposit or a move honours the row for our piece.
- Not yet: reading the circuit (is the console powered?), the frame check around a console, the shield, the teleport, the network and fuel.

## Arc test 1 (2026-12-11 20:3x UTC): "no snapping, not enough support" - my bug
- Log: `an arc preview is out`, then `no spot: no pillar stack or arc under the aim...` alternating with `no spot: blocked by BP_BasicTable_Placeable_C`. The arc's box now
  covers the top 117 cm of the pillar it hangs on, and the pillar is one of OUR placeables (a table, NOT a `BuildingBase`), so `blockerAt` counted it as in the way.
  The exemption I had taken out on the advisor's advice ("our pieces are buildings") was wrong: they are placeables. The offline fake hid it because its box trace
  ignored the box's yaw. Fixed: an arc ignores this mod's own pieces ONLY at its two ends (a pillar standing within 70 cm of an end point, an arc with an end there);
  a pillar in the middle of the span or a crossing arc still blocks (`joinsEnd` in main.lua, tests in scenario 8; the fake box trace now turns the box).
- Lesson: when the geometry of a piece changes, re-run the blocker check with the real overlap, not only the spots.

## Alt + wheel on pillars (the user, 2026-12-11): a triangle floor has three directions
- The mod wrote the spot's yaw over the handler's free rotation every frame, so alt + wheel did nothing. Now a change of `m_FreeRotation.Yaw` from what the mod last wrote is
  one click (`S.turns` +1 / -1, any size of click; log `turned by the player: ...`), and on a TRIANGLE floor the pillar's yaw is the triangle's + 60 x (turns mod 3), the three
  directions of its edges (a square pillar turned 180 looks the same, so three cover them). A square tile keeps its yaw (turned a quarter it is the same). Stacks keep the yaw of
  the pillar below. The count persists between previews (a portal's pillars go the same way). Arcs follow the pillar's yaw (`p.yaw + k x 90`), so the turn picks the direction a
  frame can run on a triangle floor. Offline-tested (spots 151, main 65); not tried in game.

## Arc test 2 (the user, 2026-12-11): arc snapping works; two details
- Log: pillars at z 5162.8, arcs at 5546.8 (= foot + 384), every build with the gate open and 0.0 cm off its spot.
- A pillar could not be placed under an arc that was built first (the pillar's box overlaps the arc's end). `joinsEnd` now also lets a PILLAR ignore an arc with an end at its
  axis (within 70 cm); an arc whose ends are elsewhere (crossing the spot) still blocks. Tests: scenario 8c.
- "Rise the arc a tiny bit so that these bumps don't show": the pillars' top blocks showed above the arc's top edge at 0.5 cm over the pillar top. Now the arc's top face is 6.1 cm
  over the spot's height (5.5 cm over the pillar's top): `model.location` z -54.1, box offset z -53. The piece's origin (and so frame.lua's arcRise 0) did not move.

## The preview blob came back on the first arc preview (the user, 2026-12-11)
- Screenshot: the arc preview was a flat green blob; "it is ok now, but wasn't until I changed piece". The forced most-detailed step (`SetForcedLodModel(1)`) was set once per preview,
  14 ms after it appeared, and WiseCore puts the piece's model on the preview a little later (every 250 ms): a mesh swap can drop the forced step, so it depends on the order. The pillar
  preview was lucky; a later preview (after changing piece) got the order right. Now `fullDetail` looks at every static mesh part of the preview four times a second, reads
  `ForcedLodModel` and forces it again where it is not 1 (log: `the preview is drawn at full detail (N of M parts set)`; repeated lines would show the step being dropped over and over).
  Offline test 8d. UNVERIFIED in game; to check in the log after the next test: how many `full detail` lines per preview.

## Console prompts and destinations (2026-12-11, after the console test)

The user's console test: power (+500), Spice Residue only, name in Manage, rename, off/on all work. Two changes asked:
- **Model turned 180**: the hand print faces the build arrow (the piece's +Y); the Model Viewer's turn (rotation yaw 180) is dropped,
  and the placement box and corners move with it (mesh Y -58.4..47.6, front +Y).
- **Prompts** (the user's keys): E tap = next portal, F tap = previous portal, hold E = Open (the console's storage), hold F = Manage.
  No Quick Deposit line: `Scripts/prompt.lua` lists our own four interaction classes on the piece (PetAnimal for E, the native
  StoragePlaceableQuickDeposit for F, EnterTurretSeat for hold E, the game's Manage), as the ATM and the Storage Sorter do.
  `Scripts/consoles.lua` finds the consoles (FindAllOf BP_SpiceSiloContainer_C, row WC_PortalConsole) once a second, sets the lines and the
  title ("name or place" + "To: destination"), and handles the keys. The destination is picked among the other consoles
  (`network.lua` pick/destination: sorted by title; with nothing picked the first is the one shown, so the first E goes to the second).
  Picks are saved in `Portals/destinations.txt` ("console place | destination place", places in metres) and follow a moved console
  (`N.follow`). Hold E opens the game's loot-container window on the console's own inventory
  (`DuneHUDBase:ShowUIWindow(41, CustomLootContainerWindowData)`, MODDING-NOTES "Any storage's window, from anywhere": proven for
  another storage; for a piece of ours with a restricted filter **unverified**).
- Not built yet: the frame check around a console, the shield, power read, the teleport, fuel charge. Every console counts as built and
  powered for the destination list for now.

## Title does not redraw while looked at (user, 2026-12-11, after "everything working")

Setting `m_InteractableDisplayName` on the console's InteractionsComponent changes the property at once, but the prompt on screen keeps the
old text until the player looks away and back (it shows for the Model Viewer and the Storage Sorter too; never a problem before, now it is:
choosing a destination). Two ways, the user wants either or both:
- **Say it as a message too** (done, `consoles.lua C.say`, the Communinet WeatherChannel feed Storage Sorter's `G.showMessage` uses):
  every E / F pick says "<console> goes to <destination>" (and "no other portal to go to").
- **Make the title redraw while looked at** (open, needs a live look): find the widget that draws the prompt and what makes it re-read the
  title (a function on the InteractableBaseComponent or on the widget; a delegate the property write does not fire).

### Title redraw: found (2026-12-11, live)
The prompt on screen is `W_InteractionFeedbackView_C` (native `FeedbackListView`, `m_TargetName` a `CommonTextBlock`). `SetText` on it redraws
the title at once and the game does not overwrite it while the look lasts. `consoles.lua` `setHeader` does it whenever a console's title
changes and a visible view still shows the old title. The Communinet message stays as well (say if it should go).

## Frame, front and shield (2026-12-11, built offline, NOT tried in game)

The user: "the console decides what side of the portal is the front: the direction the console is pointing at (based on the placement arrow); when
something is teleported it shows up on that side." Built:
- **Front** = the console's build arrow = the piece's local +Y, `(-sin yaw, cos yaw)` (`frame.facing`; the Model Viewer's README and code say the arrow
  points along the piece's right = +Y; UNVERIFIED on a placed console: the log line per console gives its yaw and the front's angle to compare with
  what the user sees). `frame.gate(f, cfg, front)` takes the normal of the frame that leans to the front; `gate.arrive` now always puts the traveller
  on the FRONT side of the destination, walking away from it (`turn` gets +180 when it went in against the front).
- **Frame to console** (`frame.assign`): each console gets the frame nearest to it (to the line between the stacks, at most 800 cm sideways and 250 cm
  up or down), one console per frame. `world.lua` holds the numbers (`W.CFG`: pillar 384, tile 512, tolerance 15, max span 16 tiles (was 4: the user's 6-tile frame for the Carrier was not recognized, 2026-12-11), pillar width 121,
  arc thickness 112) and fills in `built`, `why`, `powered`, `colour` per console every second.
- **Opening clear** (`opening.lua`): a box sweep in the opening (the frame's inside, inset 10 cm from the pillars, arc and floor, 45 cm either side of the
  plane); anything that blocks the pawn channel and is not a pawn, one of our pillars/arcs, the console or the shield fails it, walls and other building pieces
  included. Asked every second, so a thing put there later shuts the portal.
- **Power**: `IsPlaceableOn()` (the switch) and the base's circuits (`DunePlaceableTotem.m_PowerCircuits[i]`: `TotemCircuitPower { m_TotalPowerProduction,
  m_TotalPowerConsumption }`; the user's base read 11900 / 8101 on 2026-12-11): powered when production >= consumption (all circuits summed; which circuit the
  console is on is unknown).
- **Shield** (`shield.lua`): one `StaticMeshActor` of `SM_ComBarrier` per console, scaled per axis to the opening, on the plane, collision off, painted through a
  dynamic material copy (`Shield Color`, red `{r=1, G=0.03, B=0.03}`, green `{r=0.1, G=1, B=0.3}`), hidden when off, destroyed when the console is gone, forgotten on
  a map change. Fuel is not read yet: every console counts as full, so the colour is green whenever a destination with power exists.
- Console list: consoles without a standing frame are not listed as destinations (`built`), so E/F cycle only over working portals; the title shows
  "No portal frame" or "Something stands in the portal" for a console that is not one.
- Unknowns to check in game: the shield's orientation and size in the opening, its colours, whether the arrow is +Y, the frame detection of real pieces
  (the tolerance), the box sweep seeing the real floor/walls, the power numbers for a base with several circuits.
- **Dry run on the live world** (`research/dryrun_frames.lua`, read-only, 2026-12-11): 10 pillars and 5 arcs found, 3 frames (1 tile 768 high, 3 tiles 768 high, 1 tile 384 high),
  each of the user's 3 consoles got the frame beside it, the opening of each was clear, the console's base id equals a totem's `EntityId` (circuit 11900 / 8101), and the fronts
  came out as the console's arrow (yaw 125 -> -100 degrees etc.). The box sweep was checked to see a real object (the console, when the world object is not the console itself:
  the trace ignores its own context object) and to ignore it when listed. A pillar between two stacks now breaks the wide frame (advisor: three pillars in a row = two portals).

## Costs (the user, 2026-12-11)
Each pillar and each arc: Plastone 50, Irradiated Core 2, Silicon Block 10, Spice Melange 4, Thermoelectric Cooler 5, Thermo-Responsive Ray Amplifier 4.
Console: Plastanium Ingot 75, Silicon Block 100, Complex Machinery 25, Cobalt Paste 50, Advanced Machinery 20, Advanced Servoks 100, EMF Generator 50,
Fluted Heavy Caliber Compressor 20, Improved Holtzman Actuator 20, Spice Melange 20. Item ids (read from the game's item tables, 2026-12-11; the sorter's
`research/specialized_items.txt` and a live lookup for the two it lacks): Plastone `Plastone`, Irradiated Core `T6IrradiatedCore`, Silicon Block `Silicone`,
Spice Melange `MelangeSpice`, Thermoelectric Cooler `T5DeepDesertShieldWallComponent`, Thermo-Responsive Ray Amplifier `T6RayAmplifier`, Plastanium Ingot
`T6RefinedResourceA`, Complex Machinery `T2MachineComponent`, Cobalt Paste `CobaltBar`, Advanced Machinery `T6Machinery`, Advanced Servoks `OldImperialComponent1`,
EMF Generator `FremenComponent1`, Fluted Heavy Caliber Compressor `T6HeavyCalliberCompressor`, Improved Holtzman Actuator `T6HoltzmanActuator`.
Written in `WiseCore/pieces.lua` (they replace the Stone placeholders above). WiseCore reads the costs at game start: a restart is needed to see them.

## On-foot teleport (2026-12-11, after "looking good, breaking the arc or building something in the way properly turn it off")
The user saw the shields (red and green) and that breaking an arc or building in the opening shuts them. Built: `travel.lua` (pure: one poll's step -> the trip, the
re-arming rule: the portal a traveller came out of takes it again after the traveller was clear of its plane at the last poll and 1.5 s have passed) and `teleport.lua`
(one loop, 50 ms, player on foot only: the pawn must be a `Character`; `K2_TeleportTo` with the spots 0, 60, 120, 200 cm further out along the front tried when one is
refused, `SetControlRotation` turned like the pawn). Arrival: always the destination's FRONT, 130 cm from its plane, walking away; the turn is `to.yaw - from.yaw` (+180 when
it went in from the front). Nothing is charged: fuel is the next step. UNVERIFIED in game: the arrival height, whether the game moves the player a little, the view turn.

## A shut destination turns the portal red (2026-12-11, the user's test of the teleport)
Found by the user: with teleport 1 going to teleport 2, building something in 2's opening made 1 switch to 3 (switching off 2's console did not). Cause: `N.destination`
fell back to the first portal that stands when the picked one (or, with nothing picked, the first by name) did not. Now `N.destination(portals, from)` returns `to, state` and never
moves on: picked = that portal whatever its state; nothing picked = the first other portal on the map by name whatever its state; state 'ok' (frame stands) / 'down' / 'gone'
(picked portal not found) / 'none'. `N.shield` is red unless 'ok' and the destination has power; `travel.step` sends nobody unless 'ok'; the title reads "To: X (not working)" or
"To: <place> (not found)". E and F still step only through the portals that stand, starting from the end they move toward when the current one is shut or gone.
Side effect: a console placed but not framed yet is the first by name for the unpicked consoles that sort after it: they are red until its frame stands (or until a pick).

## Fuel (2026-12-11, after "working, move onto the fuel")
Built: `Scripts/stock.lua` reads the Spice Residue in a console's storage and takes it out, with the Storage Sorter's proven technique (slot list at
`m_VolumeTracker - 144`, checksum +0x32c, the static-data accessor with its self pointer at +504, the game's `InventoryActionDeleteItem` through
`PlayerActionSystemHandler:ServerPerformAction` with the owner's Role byte at 1 around the call, reason 15). It needs a native helper
(`NativeRead` / `NativeWrite` / `NativeCall` globals) and a copy of `shared/native.lua` as `Scripts/native.lua`. **The Storage Sorter's own bridge serves only the Storage Sorter and
DevBridge (`BRIDGE_ALLOWED_MODS` in `StorageSorter/native/bridge.cpp`), so Portals cannot use it. The user's decision ("both mods depend on wisecore, so put the helper in
wisecore"): the helper now lives in WiseCore (`WiseCore/native/bridge.hpp`, the same code, included by `core.cpp`, allowlist `{ L"Portals" }`); Portals stays a plain Lua mod
that needs a WiseCore that has it.** Build WiseCore with `XWIN=<main checkout>/.xwin PACKAGE_DIR=<dir> WiseCore/build.sh package` (XWIN is found in the main checkout from a worktree
without it) and Portals with `tools/package.sh Portals`. The Storage Sorter keeps its own bridge for now. Without the DLL `stock.count` answers nil and a sentence, the console's fuel is 0, the shield is red and the title says why.
- `world.lua`: every pass reads each console's fuel (`W.fuelOf`, cached by the inventory's checksum so a pass costs no calls when nothing changed), logs `<console>: N Spice
  Residue in its storage` when it changes, and `N.status` gives the shield's colour AND its reason (`none`, `gone`, `down`, `nopower`, `fuel`) for the title.
- `teleport.lua`: at a crossing the fuel is counted afresh (the colour is up to a second old), `N.charge` plans the take (the departure console first, then the others
  by name, then id, as E and F order portals), the trip is refused when the network holds less than `N.trip('player')` = 10 (a line on screen and in the log, said once), the player is moved, and only then is
  the fuel taken (so a blocked arrival costs nothing; a delete that fails after the move is logged and the trip is free).
- Tests: `stock_test.lua` (fake bridge, 16), `world_test.lua` (51: fuel colours, titles, pooled take, fresh count, blocked arrival), `network_test.lua` (57).
- UNVERIFIED in game: the read and the delete on a Portal Console (a Small Storage Container class like the Sorter's own, so expected to work), that a console far away is not
  counted, the title text.

## A red shield says why (2026-12-11, the user's fuel test: "there is no on-screen line")
Found from the log: the fuel works (a trip took 4 from test1 and 6 from test2), but nobody ever walked through a red shield: a red shield is not crossed at all (travel.step needs green), so the
"not enough Spice Residue" line I had written only fired in the one-second window between the fuel running out and the shield turning red. Now `travel.refused` reports a step through a red shield
(at most every `T.SAY` = 3 s per portal), `N.refusal` gives the sentence (fuel, fuel unreadable, destination shut, destination without power, destination not found, no other portal), and
`teleport.lua` logs `walked into a red shield: ...` and says it with `C.say` (the Communinet weather-channel message that names a picked destination). An off shield (hidden) says nothing.
Also: the view turn is applied and logged as at most half a round (450 degrees is 90).

Status 2026-12-11 evening: the user tested the dev zips (WiseCore with the helper, Portals with fuel and the red-shield message): all working. Vehicles come next.

### Vehicles (built 2026-12-11, offline only; not yet tried in game)
- **Who travels:** the pawn the player controls. A character on foot as before; a `DuneVehicle` the player drives (Elevator's finding: the controller's pawn is
  the vehicle). `Scripts/vehicle.lua` has the game calls (class chain, body, harness loads, seated move, velocity push); `teleport.lua` is the loop.
- **Position:** the middle of the colliding parts (`GetActorBounds(true, ...)`; falls back to the pivot and 300 cm, logged), not the pivot, because a pivot at
  ground level can be under the gate's floor point and fail `up >= 0`. The pivot's offset from that middle is kept and turned with the vehicle on arrival.
- **Exit distance:** `max(130, largest horizontal half-extent + 60)`, at the same share across the opening and the same height + 15 cm (suspension settles).
- **A new pawn starts a new track** (mounting, dismounting, respawn): the step from a character to a vehicle's middle is never a crossing.
- **Price:** `N.trip(kind, loadKinds)`: found at the crossing only (a Carrier's loads are the vehicles whose `m_HarnessParent` is it); a load with no price (a drone)
  refuses the trip; the red shield's message uses the traveller's own price.
- **Speed:** unknown whether `K2_TeleportTo` keeps the sim's velocity. After the move the loop waits 0.1 s, reads `GetVelocity()` and, when it differs from the
  turned old speed by more than 50 cm/s, pushes the difference with `AddImpulse(dv * 20, true, true)` (Elevator research: a step is 0.05 s). The log line says
  before / after / wanted / pushed: the first rides show whether the game kept the speed and whether the push was right.
- **What to watch in the first ride (a Sandbike through two frames that face different ways):** the bike sliding sideways or rolling back after the turn
  (the log shows the speed), the arrival spot (log `came out`), the driver still in the seat, the camera turning with the vehicle.
- **Carrier:** the load hangs by a real attachment, so moving the Carrier should move it; the log prints the load's place right after the move. Whether the
  harness survives is still the open question: first test a Sandbike only, then a Carrier with a container.
- **Not handled:** a passenger who is not the driver (the pawn is a character attached to someone else's vehicle), drones and harvesters (no kind, logged once).

- **Frame limits (2026-12-11, first vehicle test):** the user built a frame 6 tiles wide (3072 cm between the stacks) for the Carrier and the console said "no portal frame within reach"
  because `W.CFG.maxSpan` was 4. Raised to 16 tiles; `maxPillars` (also the point where a column is cut into stacks) from 4 to 10, what the placement allows.
- **Bike test, same day:** the speed is NOT kept by `K2_TeleportTo` (0.1 s after the move the bike read -1, 0, -82 cm/s from 281, -581) and the push restored it (the user: "speed is kept and the vector is changed without any problem").
  The body read as half-size 330 cm for a bike (bounds): larger than the bike, so the exit distance is 390 cm: fine but the bounds may include a big volume.

- **Thopter camera (probe 15, 2026-12-11, read-only, user seated in the Scout):** `DuneFlyingVehicle` keeps its own control rotator (`GetControlRotator` / `SetControlRotator(NewControlRotator)`,
  `m_InputControlRotatorMaxDeltaYaw` 170, `m_InputRotation`); at rest it equals the controller's control rotation, but turning only the controller left the thopter swinging back to the old
  view. `vehicle.view` / `vehicle.setView` read it before the move and set it to the same turn after; 0.1 s later the log prints the controller's rotation, the vehicle's rotator and its yaw
  (`view 0.1 s after the move`), so a failure is readable. Output: `research/probe15_thopter_camera.out`, `probe15_thopter_camera_b.out`.
- **Carrier misses:** a crossing needs the bounds' middle inside the opening; the Carrier flew through at 906 to 944 cm up in a 1040 cm opening, so a pass near the arc put the middle above it. Now a vehicle may be
  as far above or below the opening as its body is high (`body.ez`, the bounds' half-height, `G.cross` slack: the height is held to the opening for the arrival), and a pass outside that but within 25 m
  of the opening is logged: `the middle of the vehicle passed the plane N cm from the middle of the opening ... and N cm up (it is N high, and N cm of leeway ...): not taken`.
  `its body:` now prints half-height and the pivot's offset too. Not verified in game: whether the Carrier's bounds middle is where its body really is (the bounds include a query-only Chassis box).

- **A Carrier's load (2026-12-11, user test):** the carried Assault Ornithopter was priced right (50 + 30) but "yeeted": right after the Carrier's `K2_TeleportTo` its position was still the departure place (the
  user: both portals were about 160 m apart, I misread 16344 cm as km), so the game's cable pulled it across. Now each load is teleported too (`bringLoads` in teleport.lua): the Carrier's new pivot plus the load's
  offset from it before the move, turned with the Carrier, the load turned the same, the pitch and roll kept. The log says `carrying X: teleported with it, to ...` (or `could not be teleported (refused)`: left to
  the cable), and 0.1 s later `carrying X 0.1 s after: N cm from the Carrier (M cm before the move)`, which shows whether it hangs as before. Open: whether K2_TeleportTo on a harnessed vehicle keeps the harness.

## Map to map (built 2026-12-12 offline; NOT tried in game)
What the probes showed (24, 27-34, details in the memory file and the `.out` files): one call of `DuneTravelApi:RequestTravelByDestination` (through WiseCore's NativeCall, exact 73-byte block, never a Lua call: that crashed the
game) makes the game show its own confirm dialog, and on Confirm the world swaps in the same process (Lua state and hooks stay) and the player stands at the named arrival point of the other map (on foot proven Polar Cap to Hagga;
seated in a parked Scout proven Hagga to Polar Cap: the game carried the Scout and it stood beside the player). The name is the ARRIVAL POINT in the target world (`Overland_to_PolarCap_N1`...), not a volume of the world you leave.
- **Files:** `Scripts/maps.lua` (pure): `maps.txt` has a section per map (`[Survival_1]`, `[PolarCap_1]`) with `portal | place | name | x | y | z | gate x | y | z | front x | y | half | height | yaw | built | powered` and
  `arrival | name | x | y | z` lines. A map publishes only its own section, only after five unchanged passes and not for ten seconds after a map change, and not when it has no arrival points (the Overland). A console of the last list that is not seen now stays in it unless the player is within 150 m of its place (it would be loaded then, so it was demolished): whether far consoles are loaded map-wide is not known, the log of the Hagga arrival (consoles at 1.3 km and 2.3 km from the origin were found in the first scan, player at the E1 edge) suggests they are.
- **Console:** `C.pass` returns the local list and `all` (local + the other maps' records, `remote = true`, id `Map:place`); E/F, the title and `C.last` use `all`; `N.fuel`/`N.charge` still count only the departure map.
- **Trip:** `teleport.lua` sees `trip.to.remote` after the fuel check and calls `o.depart` (`interworld.lua`): no refusals (the user, 2026-12-12: ground vehicles and a Carrier's load are tried, the game decides and the log says what came), the arrival point of the destination map nearest to the portal
  (`Overland_to_...` only), the request. Fuel is taken when the dialog's `ServerOnRequestTravelDialogClosed(true)` hook fires (the departure consoles are gone after the swap); `false` forgets the trip. An answer counts only after `ClientRequestTravelDialog` fired for the request (hooked too); no dialog in 10 s forgets the request with a sentence; an unanswered request is asked again by a crossing 8 s later. With nothing picked a console goes to a portal of its own map first (network.lua `others`), so a remote portal never becomes the default while a local one exists.
- **Arrival:** `interworld.lua` loop every 500 ms: new map key == `toMap`, 3 s to settle, the pawn is the character, the destination console is loaded (else after 60 s: a sentence and the distance from the published
  place), 2 s more for the floor, then the player (or the vehicle of the same class nearest to him, within 120 m, then the player beyond its nose) is placed at `G.arrive` of the old gate and crossing.
- **Loads:** the loads' places are recorded in the Carrier's frame at the crossing; on arrival the mod waits up to 25 s for loads of the same classes near the Carrier, puts them back at the recorded offset after the
  Carrier's move (as `bringLoads` does inside a map) and logs the harness state before and 2 s after. Re-harnessing (`VehicleAbilitiesUtil:SetWantsHarnessing`) is not tried.
- **Seat (SOLVED live 2026-12-12, probes 35-42):** getting into a vehicle is `OnStartInteraction()` then `OnCompleteInteraction()` on a fresh `EnterVehicleInteraction` (outer = the character, `m_Instigator` 0x120 = the character, `m_Target` 0x128 = 16 bytes {the vehicle's `InteractableVehicleComponent`, that address + 880}); built by `Scripts/seat.lua` (the target is an interface, so its 16 bytes are written natively after layout checks). It seated the character in a parked Scout (3.7 m, a leftover interaction), an Assault (8 m, fresh) and a Carrier (100 m, fresh, far outside any prompt's range): no crash. `interworld.lua` asks for it 1 s after the vehicle is put in front of the portal (asked until the game says yes, then waited for; after 3 s without a seat, a sentence). Tried after real map trips: a Scout (both ways) and a Sandbike, a Buggy and the on-foot trip all worked (04:35-05:00 UTC). Leaving a seat is `DunePlayerController:ServerExitVehicleSeat()`.
- **Grab again (built 2026-12-12, probes 44-52):** the game lets go of a Carrier's load on a map change. The game's own grab is `VehicleAbilitiesUtil:SetWantsHarnessing(carrier, true)` (key down) then `(carrier, false)` (key up): the game grabs at the release (`UpdateHarness` -> `BP_HarnessCableComponent_C:TryAttachHarnessCables` -> `OnBeginAttachHarness`); a press alone does nothing. Done by hand on a parked Carrier with a Scout teleported 3 m under it: held 0.7 s after the release, 0 cm apart. `interworld.lua` (`grabStep`) does it once the pilot sits in the Carrier again: key down, 1 s, key up, look 2 s later, up to 3 tries, then a sentence. A load is put at least 300 cm under the Carrier (`I.LOAD_DROP`; a snug load's pivot is 0 cm from the Carrier's, and free bodies cannot share a place) and the Carrier comes out higher (`loadLift`) so that load is above the floor; a refused spot means no key press and a sentence. A retry is gated on the cable: if it names the load the game took the key and is reeling (waited for up to 8 s), a second press would let it go. TRIED after a real trip (2026-12-12 05:30 UTC, Carrier + Cargo Container, 90 Spice Residue): the container was put back 1055 cm under the Carrier and 81 cm to the side, the pilot was seated on try 1, key down, 1 s, key up, and 2 s later `it hangs from the Carrier again` (harness parent = the Carrier, attached). The cable reached 10.5 m. Also worked live: the return trip with the container (put back 294 cm under, held 3 s after the key went up) and a Scout under the Carrier (05:34 UTC, 70 Spice Residue: put back 421 cm under and 18 cm to the side, seated try 1, held 2.6 s after the key went up). Not tried live after a trip: an Assault under the Carrier and a ground vehicle on a Carrier.
- **Deep Desert (WORKS live 2026-12-12, the user's word + log):** map key `DeepDesert_1`, arrival names `Overland_to_DeepDesert1_S1/S2/S3` (two actors each, S1 about x -730000, S2 about x 62000-95000, S3 about x 653000-683000, y about 1.05-1.08 million cm). A Hagga Basin portal ("Garage") to a Deep Desert portal ("Base"): asked at arrival point S2, 782 m from the portal, 10 Spice Residue, one confirm, "you came out of Deep Desert: Base" 25 s later (06:13:15 -> 06:13:40 UTC); back to Hagga Basin ("Garage"): arrival point Overland_to_Survival1_E2, same flow, 06:14:03 -> 06:14:25; earlier a Scout from the DD portal to Hagga Basin "Landing Pads": seated try 1, 06:11:54 -> 06:12:24. The game's own flow goes Hagga -> Overmap -> Deep Desert (two dialogs), the mod's request names the DD arrival point directly and needed one confirm. First visit bug (fixed): the arrival points read 0, 0, 0 until the game placed them and were cached (`maps.placed`). `maps.txt` also gets an `[Overmap]` section (0 portals), harmless.
- **Arrival points unload; the shipped list (1.0.2, WORKS live 2026-12-13):** a reporter who came into the Deep Desert by a taxi (a travel to a chosen spot, 13 km from every arrival point) could go to Hagga Basin and the Polar Sink but not to the Deep Desert: Hagga Basin never listed their Deep Desert portals, because the mod published a map only when it could read that map's arrival points (`TravelDestinationComponent`), and they are loaded only for the first seconds after the world loads when the player is far from them (probe 54 at the reporter's place: 6 right after a fresh start of the game, 0 a minute later, 0 after a taxi landing; a normal landing is AT an arrival point, so they are there). Now `Scripts/arrival_points.lua` ships the `Overland_to_*` points of Survival_1, PolarCap_1 and DeepDesert_1 (50, read from the user's maps.txt); every visit to a map looks for them for 60 s and keeps the fullest read (`arrivalsHere`); any point found replaces the map's whole list in maps.txt, none found leaves it; portals use maps.txt's list first and the shipped one when the section has none (`maps.arrivalsOf`); a map's portals are published with or without arrival points. Tests: `maps_test` (shipped list, fallback, whole-list replacement), `world_test` section 11. Live (the user, taxi to the reporter's place): published with no arrival point, the log said none was loaded after a minute, Garage -> Deep Desert: Core asked for S2 and came out at Core. The reporter's coordinates (their log, place in metres): Desert Core -55 -2346 201 (1 tile, console yaw 0), Desert Large -36 -2271 213 (7 tiles, console yaw 180); their terrain there was about 200 m high, the user's is about 38 m (only x and y carry over).
- **Far consoles ARE loaded (2026-12-13):** `FindAllOf` found a placed console 12 km from the player, and a Garage -> Deep Desert: Core trip, with the arrival point 13 km from the portal, came out at Core four times out of four, so a destination far from its arrival point is not a problem.
- **Open:** ground vehicles (Sandbike and Buggy worked); declining the dialog; a Carrier with a load into the Deep Desert.
