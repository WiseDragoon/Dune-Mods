# Drag Build: is it possible? (researched 2026-12-02, game build 26983797)

Status: **research only, nothing built.** `DragBuild` is a placeholder name. Evidence comes from read-only DevBridge
probes in the user's running world (no writes, no hooks left behind) and static analysis of
`DuneSandbox-Win64-Shipping.exe` (SHA-256 `d3433793a53359d0adb2f4402f1ae7f6633abe1253dfaef57516bac2e84c6d27`, the build MorePlots analysed) with
`WiseCore/research/re/relib.py`. Nothing in the world was changed by the research itself; in experiment 1 (§9) the
user built four pieces by hand while a read-only capture watched.

## The request

1. Build with one click instead of holding about a second. FastBuild already does this.
2. Windrose-style drag: mouse down marks the start, mouse up marks the end, and every cell between them is filled
   with the selected piece. Walls, doors and passages fill a vertical plane only. Foundations fill a horizontal or a
   vertical plane. Always a plane, never a volume.
3. While dragging, the player can walk on the previews, which makes roofs easy. A fly mode is the fallback.
4. Before an area build, check the resources and shrink the area to what they can pay for.

## Verdict

| Part | Verdict | Why |
|---|---|---|
| One click | **Yes, already proven** | FastBuild rewrites three `BuildingSettings` timers, and all three still exist with the same types in this build |
| Placing many pieces from Lua | **Yes, proven in game** (§10) | A Lua-built `BuildingSystemActionAddModule` (the game's own fields, another location) sent through `PlayerActionSystemHandler:ServerPerformAction` placed a placeholder foundation exactly on the requested cell, 7.24 m from the player's preview. The server judged the target cell itself: a cell outside the land claim was refused (`Fail_LandClaim`) |
| Resource checks and charging | **Yes, and the game enforces them** | The server runs the row's can-be-placed checks (materials included) and then `ConsumeBuildable`. The free "automation" placement is compiled out of the shipping game |
| Plane-only drag geometry | **Yes** | Build groups classify every piece (`Foundation`, `Floor`, `Wall`, `Door_Frame`, `Passageway`...). The grid comes from the snapped start piece |
| Area preview | **Yes** | The game draws its own ghosts and blueprint previews with instanced meshes. A mod can do the same with the piece's mesh and the brush material |
| Walking on previews | **Yes** | Elevator already carries the player on spawned meshes. Previews would block only the Pawn channel, so the game's aim and overlap traces don't see them |
| Fly mode | **Yes, tried in game** (§13) | `bCheatFlying` + `SetMovementMode(MOVE_Flying)` on the player's `DuneCharacterMovementComponent`: three flights, the game never took the mode back. To stop it being a cheat it will work only inside the player's own land claims, height included (§13) |

Placing a piece on a cell other than where the game's brush stands is now proven (§10), the server refuses an
occupied target cell (§11), and a solid piece placed this way is charged exactly like a click (§12). Still to see:
partial overlaps (a cell half covered by a wedge or a placeable).

## 1. One click (FastBuild 0.2.x, NckDotCom, Unlicense)

- How it works (`Scripts/instant.lua`, `placement_mode.lua`): on `Default__BuildingSettings` it sets
  `m_DefaultBuildAndFillTimeInSeconds` and every value of `m_BuildableBuildAndFillHoldTimes` to 1/1024 s. For
  hologram-capable brushes it also sets `m_BuildAndFillStartThresholdTimerInSeconds` to 0, so a click goes straight
  to build-and-fill. Instant-place pieces such as the sub-fief console keep the native threshold. It follows brush
  changes through the `W_CanBuildIndicator` Blueprint event, which needs UE4SS Blueprint hooks.
- Live values (vanilla): threshold **0.2 s**, default fill 0.5 s, hold categories {0: **0.875**, 1: 1.25, 2: 2.0,
  3: 2.0} s. All 790 `CDT_BuildingData` rows use category 0, so a structure takes 0.2 + 0.875 ≈ **1.1 s**, the
  "about a full second" the user feels.
- FastBuild's README targets build 25690505, but these fields still exist with the same types, so its approach still
  applies. It is public domain, so a drag mod may reuse its approach or code with credit, or require it.
- The game has its own lever too: `DuneCheatManager:SetBuildAndFillOverrideTimerInSeconds(float)`.
- FastBuild isn't currently installed in the launcher.

## 2. How the game places a piece

### 2.1 The transport (reflection + live)

- Builds are `PlayerAction` objects. The controller has a `PlayerActionSystemHandler` component named
  **`BuildingSystemActionHandler`**. Its `ServerPerformAction(PlayerActionSystemPayload)` takes a payload struct with
  a single field, **`m_ActionMessage`, a UObject pointer**. Single-player is an in-process listen server, so a
  Lua-built action object reaches the server code unchanged.
- This is the route StorageSorter uses for split, join and recycle (MODDING-NOTES, "Split, join and move actions"):
  `StaticConstructObject(cls, handler)`, then `act.m_Instigator = pc`, fill the fields, then
  `handler:ServerPerformAction({ m_ActionMessage = act })`.
- Flood control: `PlayerActionSystemSettings.m_MaxActionsPerFrame` = **10**. Extra actions are postponed
  (`m_FloodControlPostponedActions`), and `ServerSetIgnoreValidateFloodControl(bool)` exists.

### 2.2 The action classes (reflection)

| Class | Own fields (offset) |
|---|---|
| `BuildingSystemAction` (base) | `m_BuildableInfo` @0xd0 (`BuildableInfo`: `m_PositionHash`, `m_BuildableActor`, `m_BuildingComponent`, `m_BuildingComponentIndex`), `m_bIgnoreMaxAllowedDistanceSquared` @0xf0. `PlayerAction.m_Instigator` @0x70 |
| `BuildingSystemActionSpawnBuildable` | `m_GhostsHandler` @0xf8, `m_BuildableBrush` @0x100, `m_SpawnTransform` @0x110, `m_DeployableItemDatabaseId` @0x188, `m_ActorTransformZeroOrigin` @0x190, `m_BuildableType` @0x1f0, `m_bIsHologram` @0x1f8, `m_PieceSelectionOrigin` @0x1f9 (None, Contracted, Extended), `m_bUserHasConfirmedClaimDestruction` @0x1fa |
| `BuildingSystemActionPlaceBuildable` | `m_SpawnLocation`, `m_SpawnLocationZeroOrigin`, `m_SpawnRotator`, `m_SpawnScale`, `m_BuildableType`, `m_bIsHologram`, `m_NameActorTag`, `m_TargetBuilding` |
| `BuildingSystemActionFillHologram` | base fields only: the hologram is named by `m_BuildableInfo` |
| also | `...Remove`, `...Replace`, `...Repair`, `...AddModule`, `...Customize`, `...MovePickup`/`MovePlace`/`MoveCancel`, `...PickupPlaceable`, `...GetLastPlacedBy` |

### 2.3 What the server does with them (exe, build 26983797)

Every building action shares one vtable layout: slot 110 = Execute, 111 = the shared validator (0x327dd50),
112 = `ValidateAction_Internal`, 114 = `IsOverMaxAllowedDistance` (0x325ae30, inherited by all 13 subclasses).

- **PlaceBuildable is unusable:** its validator (0x328a2d0) refuses with "Not available in this build because
  DW_USE_AUTOMATION == false". It is Funcom's test-automation action (cvar `dw.PrintAutoStepPlaceBuildableString`),
  and its Execute → `TryPlaceBuildable` (0x327b200) never charges materials. So no free placement route exists.
- **SpawnBuildable is the player's own build:**
  - Validation (0x32903b0) needs a valid character instigator and a valid **`m_BuildableBrush`**. It runs the row's
    **`CanBePlacedFunctions`**; for structures that is `BuildingCanBePlaced` (0x32faac0), which checks the brush
    actor and calls `HasRequiredMaterialsInInventoryImmediate` along with access and overlap checks. One branch also
    needs the **`GhostsHandler`** to hold a valid potential ghost.
  - Execute (0x3267a70) reads only `m_ActorTransformZeroOrigin`, `m_BuildableType`, `m_bIsHologram`, `m_Instigator`
    and the deployable id. It calls `TrySpawnBuilding` (0x346d4d0) for structures and `TrySpawnPlaceable` (0x346e380)
    for placeables, then **`ConsumeBuildable`** (0x3442b80, "Consume buildable") unless the piece is a hologram.
  - Its slot 105 (0x3275b70) copies `m_SpawnTransform` into `m_ActorTransformZeroOrigin` using the brush: set both.
- **FillHologram fills a placed hologram:** validation (0x3285cb0) → `CanFillHologram` (0x3439990) →
  `CanPlaceBuildable` (0x343bb50) and `HasRequiredMaterialsInInventoryImmediate` (0x3457c70). Execute (0x3263180)
  → `ConsumeBuildable`.
- `ConsumeBuildable` has three callers: SpawnBuildable, FillHologram and AddModule. None is reachable from
  PlaceBuildable.
- **AddModule is what a structure click sends** (measured, §9). Validation (0x3283710) runs the row's
  CanBePlacedFunctions on the brush, then refuses with "is not IsSnappedToSocket or HasValidPotentialGhost" (the
  brush must be snapped to a socket, or the ghosts handler must hold a valid ghost), "Invalid BuildableBrush",
  "TargetBuilding is invalid" or "Casting TargetBuildable to ABuildingBase failed". Execute (0x3262c50) calls 0x346a370
  (the add on the authoritative server), then `ConsumeBuildable` unless the piece is a hologram.
- Distance: `m_BuildRange` = 2000 cm. The check is skipped by the action's `m_bIgnoreMaxAllowedDistanceSquared` or
  by cvar `dw.UseBuildingSystemActionMaxAllowedDistanceCheck` (live: 1).
- Refusals are `EBuildingSystemActionResult` values, among them `Fail_MissingMaterials`,
  `Fail_OverMaxAllowedDistance`, `Fail_Overlaps`, `Fail_OverlapPlayer`, `Fail_InsideCollision`, `Fail_Stability`,
  `Fail_IncorrectSocketType`, `Fail_NoSocketData`, `Fail_LandClaim`, `Fail_NoPermissions`, `Fail_CantBeHologram`,
  `Fail_NotConnectedToNonHologram`, `Fail_ReachedBuildableStructureLimitIn{Map,Server}` and
  `Fail_ReachedGlobalBuildingPieceLimit`. So a bad cell is refused, never half-built.

### 2.4 The open point: the brush

The validator judges **the brush actor** ("Trying to use a non ABuildingBrush Actor on a BuildingCanBePlaced
check") and the brush handler's snap state. Execute, by contrast, builds at the **action's location**
(`m_LocationZeroOrigin`, `m_RotationYaw` for AddModule). A drag mod therefore needs a brush that stands on each cell
while that cell's action is validated, or its own check per cell. Three options, cheapest first, to try in this
order:

1. **Move the player's brush for one call.** `brush:K2_SetActorLocationAndRotation(cell)`, then
   `ServerPerformAction`, which validates synchronously, then let the game put the brush back on its next tick. This
   works if the checks recompute from the brush's transform and don't reuse a verdict cached at tick.
2. **Step the brush across frames**, one or two frames per cell. Wait for the game's own verdict (the
   `W_CanBuildIndicator` events FastBuild and PlacementSnap already hook), then send the action the game itself would
   send. This is the slowest option and the closest to a real click: 40 cells take well under a second.
3. **A brush of our own per cell.** The server does this itself in `TryPlaceBuildable` (InstantiateBrush). It needs
   brush initialisation from Lua and is the most work.

Two variants to keep in mind:

- **Holograms first:** an AddModule with `m_bIsHologram` true places a free placeholder. A FillHologram per cell
  then pays for it, with the game's own `CanFillHologram` materials check. Cells left unpaid are removed with
  `BuildingSystemActionRemove`, or kept as placeholders if the user prefers. Drawback found in §9: a fill names its
  piece by `m_BuildableInfo`, whose `m_PositionHash` the game computes, so plain AddModule is the simpler route.
- **Faking ghosts:** the "valid potential ghost" branch may require cells to be next to existing pieces. Placing
  outward from the start piece keeps each cell next to one the game just built.

## 3. The drag itself

- **Input (measured, §9):** `PlayerController:IsInputKeyDown({ KeyName = FName('LeftMouseButton') })` polled once per
  frame follows the button in build mode (5 presses, 5 releases), about one frame behind the game's own input. Poll
  only while `m_BrushHandler.m_BuildableBrush` is out and `m_BuildingMode` is 0 (Structures).
- **With the native click:** vanilla builds the piece while the button is still held (0.82-0.85 s after the press)
  and **does not build again while held** (the wall was held 4.8 s: one piece). With FastBuild's timers, mouse down
  builds the start piece at once; mouse up then fills the other cells. A release on the same cell is a plain one-click
  build.
- **Start and end:** the start is the snapped brush transform at mouse down. The end is the camera ray intersected
  with the drag plane, not the brush, which snaps to ghosts and can't snap to previews. Rounding the end to the
  nearest cell is how Windrose behaves.
- **Grid:** the start piece's yaw is the building grid's yaw. Tiles are 512 cm (`m_BuildingCellSize` = 10000 is the
  100 m building-actor square, not a tile). Walls are 384 cm high and half walls 192. Wide passageways and doors span
  two tiles. Pivots: floors and foundations in the tile middle, walls on a tile side (MODDING-NOTES, "Building pieces
  by position"; Elevator's `game.shaftPieces` reads these grids). Measured in §9: a wall on a new foundation stood
  256.0 cm from its centre and 384 cm above its pivot. Foundation height for vertical stacking is still to measure
  (`StaticMesh:GetBoundingBox()`).
- **Which plane, by build group** (faction-independent; `m_bIsFoundation` marks 36 rows):

  | Groups | Planes |
  |---|---|
  | `Foundation` | horizontal, or vertical (one horizontal axis + height) |
  | `Floor`, `Rooftop` | horizontal |
  | `Wall`, `Wall_Half`, `Door_Frame*`, `Passageway*`, `Hatch_Frame`, windows | vertical, along the wall's line |
  | `Railing` | the line only |
  | wedges, rounded corners, ramps, stairs, angled roofs, `Pillar`, `Tower` | single piece (no drag) |

  For foundations, the plane is a UX rule still to decide: the dominant direction of the drag, or a modifier key.
- **Order:** from the start cell outward, row by row. Each cell then has a built neighbour for stability and
  sockets, and a shortage of resources cuts the far end of the area, never holes in it.
- **Pacing:** stay under 10 actions per frame. The game's own blueprint placement spawns up to 100 pieces per frame
  (`s_BuildingBlueprintMaxPiecesPerFrame`), so batches are normal for the engine.

## 4. Resources

- **Cost of one piece:** `CDT_BuildableGroupData[row.m_BuildableGroupType].m_BuildableTierData[row.m_BuildableTier]
  .m_PlacementCosts` (item → amount), times the world's `BuildingCostMultiplier`. Measured (§9): Atreides foundation
  18 Plastone and wall 12, exactly the table (`Foundation` and `Wall`, Tier2), because the user's world now has
  `BuildingCostMultiplier=1.000000` (`Saved/Config/Windows/ServerCustomSettings.ini`; the game's presets
  `DA_ServerSettingsPresets` hold 0.8, 1.0, 1.0 and 0.2). The 1/5 WiseCore saw on 2026-12-01 was an earlier setting.
- **What the player has:** `BuildingSystemAvailableResourcesHandler` (on the pawn) subscribes to the base's
  inventories (`m_SubscribedResourcesTotem`, `m_SubscribedResourcesInventories`; query type `BuildingAction`). The
  server answers with `ClientUpdateAvailableBuildingResources(placeable, type, itemIds[], amounts[])`, a client RPC
  that runs locally in single-player. Hooking it gives exactly the numbers the build menu shows. **Base storage
  counts** (§9): the answers name the base's Sub-Fief Console (`BP_Totem_C`) and gave 25,663 Plastone, which dropped by
  each charge.
- **Affordable cells:** N = min over cost items of ⌊available / cost⌋. The preview shows the first N cells in build
  order, and the rest red or not at all.
- **Safety net:** the server re-checks every piece (`Fail_MissingMaterials`) and charges it, so a wrong estimate can
  never make a free piece. The mod stops at the first refusal.

## 5. Previews, and walking on them

- **Drawing:** the game draws its placement ghosts with a `HierarchicalInstancedStaticMeshComponent`
  (`BuildingSystemGhostsHandler.m_GhostBuildingComponent`; live: 50 ghost positions). Building blueprints are
  previewed with `InstancedBlueprintBuildingBrushComponent`s, which are HISMs too. A mod can draw one HISM: the
  piece's mesh (`row.m_StaticMesh`, or the brush's own module mesh) with the brush material
  (the brush handler's loaded `m_BuildingBrushMaterial`; colours in `BuildingSettings.m_CanBuildBrushColors` / `m_CanNotBuildBrushColors`).
  Structure meshes are drawn by the game's own brush, so the Nanite-fallback problem WiseCore hit with prop meshes
  doesn't apply.
- **Walking on them:** a spawned mesh the player stands on is proven by Elevator's cars. Give the previews collision
  that **blocks only the Pawn channel (2)** and ignores everything else, in particular the building overlap channel
  **19** (`m_BuildingOverlapTraceChannel`), Visibility and Camera. The brush, the aim and the server's overlap checks
  then can't see them. Remove them as each real piece is submitted, so the player lands on the real piece.
- **Caveats:**
  - A cell whose volume contains the player can fail with `Fail_OverlapPlayer`. Retry it once the player moves, or
    skip it.
  - Cancelling a drag (right click, Escape) removes the previews, and a player standing on them falls. Windrose
    behaves the same.
  - Cells more than 20 m from the character fail with `Fail_OverMaxAllowedDistance` unless the mod sets
    `m_bIgnoreMaxAllowedDistanceSquared`. Whether to allow that is a design choice: honest (stay in range) or lenient.

## 6. Fly mode (fallback or extra)

- **Movement:** `DuneCharacterMovementComponent < ClimbingCharacterMovementComponent < CharacterMovementComponent`
  (live: walking, `bCheatFlying` false, `MaxFlySpeed` 600). Engine flight is `SetMovementMode(5 = MOVE_Flying)` plus
  `bCheatFlying = true`. The engine's `CheatManager:Fly()`, `Walk()` and `Ghost()` exist in this build. DamageNumbers
  already runs cheat functions on a `StaticConstructObject(cheatClass, pc)`.
- **Up and down:** the walk input is likely yaw-only, so climbing and descending need a key pair polled every frame
  (`pawn:AddMovementInput({0,0,±1}, 1)`).
- **Other options:** `DuneCheatManager:UseFlyingCamera(bool)` is a detached camera, not a flying pawn: the 20 m
  distance check still measures from the character. The installed NBS "Fly Me To The Moon" is an ornithopter taxi,
  not a fly mode.

## 7. Risks

- **The brush question (§2.4)** decides speed and complexity, not feasibility: option 2 mimics real clicks.
- **Client prediction:** `m_ClientPredictedBuildablesPlaced` / `m_CurrentClientPredictedBuildableBrush` may keep
  entries for pieces the mod placed. Watch for stale entries.
- **Other mods:** PlacementSnap and Elevator steer placeable previews only (`m_BuildingMode` 1). This mod is for
  Structures (0), so honour `PreviewSteeredBy` anyway.
- **Game updates:** the mod would use only reflected classes, fields and the RPC. The exe addresses above are for
  understanding, not for the mod.
- **Single-player only:** the payload carries a pointer, which only works in-process. That matches every mod here.

## 8. Experiments (2 onward place pieces, so ask the user first)

1. **Capture: done** (§9). A structure click sends `AddModule`, not `SpawnBuildable`.
2. **Replay one cell: done** (§10). Placed at the action's location; the land claim is judged at the target.
3. **Validation per cell: done** (§11) for a cell holding the same piece: refused (100 `Fail`). Still to see: one
   solid piece charged, and partial overlaps.
4. **Input: done** (§9) for vanilla timers. Still to see: holding with FastBuild's timers.
5. **Fly: done** (§13).
6. **Resources: done** (§9).

## 9. Experiment 1: what a hand build sends (2026-12-02 19:49-19:52, vanilla timers)

The user built an Atreides foundation (held), a wall on it (held 4 s past completion), a placeholder wall (tap) and
filled it (held), while `capture_build.lua` watched. Full events: `capture_2026-12-02_summary.txt`.

- **The action:** each piece was one `BuildingSystemActionAddModule` (`/Engine/Transient`), made on the game thread
  as the piece was built. A hook on `ServerPerformAction` would not have seen it (single-player calls the server code
  directly); `NotifyOnNewObject` plus a read on the next tick does. Fields:

  | Field | Foundation (held) | Wall (held) | Placeholder (tap) |
  |---|---|---|---|
  | `m_BuildableType` | `Atreides_Outpost_Foundation` | `Atreides_Outpost_Wall_01` | `Atreides_Outpost_Wall_01` |
  | `m_LocationZeroOrigin` | (247782.37, -176056.73, 8611.80) | (247530.26, -176012.28, 8995.80) | (247737.92, -176308.84, 8995.80) |
  | `m_RotationYaw` | 170 | 80 | -10 |
  | `m_bIsHologram` | false | false | **true** |
  | `m_PieceSelectionOrigin` | 2 (Extended: next to an existing foundation) | 1 (Contracted: on an edge) | 1 |
  | `m_TargetBuilding` | `BP_DuneBuildingBase_C_2147372809` (all three) | | |
  | `m_BuildableBrush` | the player's live brush (both walls name the same `BuildingBrush_2147294006`) | | |

  Also `m_GhostsHandler` = the player's, `m_Instigator` = the controller, `m_bIsRequestWithCallback` = true,
  `m_BuildableInfo` empty (index -1), `m_bIgnoreMaxAllowedDistanceSquared` false.
- **Where it lands:** `OnBuildingPieceAdded(component, index)` fires through Lua hooks. The instance's world
  transform equalled the action's location and yaw exactly. Pieces go into per-type instanced components of the
  target building; the placeholder went into a component of its own (`_68`) and moved into the walls' component when
  filled.
- **Timing:** held builds completed 0.82-0.85 s after the press, while still held; holding on did not build again.
  The tap placed the placeholder on release. Holding on the placeholder filled it after 0.86 s.
- **Costs, from the resource answers:** foundation 18 Plastone, wall 12, placeholder 0, fill 12: the table at
  multiplier 1.0, taken from base storage.
- **Not seen:** `ClientAfterServerExecuctionDebugResponse` (no answers for the UI's own actions), `SpawnBuildable`.
- **Noise:** the game makes a `FillHologram` action every frame while a brush is out (7761 in 3 minutes, about 70 a
  second): its per-frame check of the piece under the crosshair, with that piece's position hash. The capture now
  keeps one every 2 s.

## 10. Experiment 2: a Lua-built AddModule (2026-12-02 20:11-20:23)

`exp2_replay_addmodule.lua` sent ONE `BuildingSystemActionAddModule` per run: the game's own fields from §9
(`m_Instigator` = controller, `m_GhostsHandler` and `m_BuildableBrush` = the player's live ones, `m_BuildableType`
`Atreides_Outpost_Foundation`, `m_bIsHologram` true, `m_TargetBuilding`, `m_RotationYaw` 170, `m_PieceSelectionOrigin`
2), only `m_LocationZeroOrigin` changed to an empty cell next to the new foundation, the preview snapped elsewhere.
Built with `StaticConstructObject(cls, handler)`, struct fields written member by member (`act.m_BuildableType.Name =
FName(row)`, `act.m_LocationZeroOrigin.X = ...`), read back, then `handler:ServerPerformAction({ m_ActionMessage = act
})` on the controller's `BuildingSystemActionHandler`.

- **Runs 1-3: refused.** All three targeted the cell behind the first wall. Run 1 sent no answer (callback flag off);
  run 3, with `m_bIsRequestWithCallback` true, got `ClientListenActionResponse` result **104 `Fail_LandClaim`**. The
  game's own `TotemUtils:GetLocationLandclaimTotemImmediate(context, location)` (reflected, read-only) confirmed that
  cell lies outside the base's claim: the claim ends 376 cm from the new foundation's centre that way. The preview
  stood inside the claim, 10 m away, so **the land claim is judged at the action's target**.
- **Run 5: placed.** Target the cell behind the filled wall (fully inside the claim), preview 7.24 m away:
  `OnBuildingPieceAdded` fired during the call (`InstancedBuildingComponent_91` index 0, a new placeholder component)
  at exactly (247693.46, -176560.95, 8611.80), and the game showed the test's Communinet message
  (`.shots/dragbuild_exp2_placed.png`).
- **How the server takes an action** (exe): the `ServerPerformAction` thunk 0x33832d0 calls the handler's virtual
  `_Implementation` (vtable 0x9e3dac0 + 0x5d0 = 0x49ac660, found from the live object's vtable), which checks the
  payload is a `PlayerAction` and runs `PerformServerAction` 0x499f460:
  1. it overwrites `m_Instigator` with the handler's own controller and checks its authority ("Action instigator
     doesnt have authority");
  2. flood control `ValidateFloodControl` 0x49ba040, per bucket (`EPlayerActionFloodControlBucketType`: Common,
     Permission, Ping, Dialogue, PlayerInfoRequest, InventoryAction, ...): **too many actions in a frame gets the
     player kicked** ("Trying to run too many Player Actions in a frame", "Server ordered player kick"). Stay under
     `m_MaxActionsPerFrame` (10);
  3. slot 106 → slot 107 decides "ready": for AddModule, whether `m_BuildableType`'s assets are loaded (0x327a8e0;
     if not, the action waits as a listen action until they are);
  4. 0x497d980: `ValidateAction` (slot 111), and on success `Execute` (slot 110); on a result of 100 or more with
     `m_bIsRequestWithCallback` set, 0x49abc30 answers through `ClientListenActionResponse(payload, ResultEnum)`
     (called by name; the payload's message carries the action handle at +0x2c). Without the flag a refusal is
     silent. `ClientAfterServerExecuctionDebugResponse` is not used for these answers.
- **Result codes** (`EBuildingSystemActionResult`): 0 Empty, 1 Success, 2 Success_Update, 3
  Success_NeedsClaimConfirmation; 100 Fail, 101 Fail_Stability, 102 Fail_Stability_NoData, 103 Fail_Overlaps, 104
  Fail_LandClaim, 105 Fail_LoadingBuildingData, 106 Fail_InsideCollision, ..., 116 Fail_MissingMaterials, ..., 130
  Fail_OverMaxAllowedDistance, ..., 142 Fail_HashMatch, 143 Fail_NoValidPotentialGhosts, ..., 150
  Fail_AssetNotPreloaded, ..., 157 Fail_ReachedGlobalBuildingPieceLimit (the full list is in the script).
- **For the mod:** cells past the claim's edge are refused one by one, which clips a dragged area to the claim, and
  the refusal code says why. The preview can show such cells red beforehand with the same land-claim query.

## 11. Experiment 3: an occupied target cell (2026-12-02 20:33)

`exp3_occupied_cell.lua` (experiment 2's action, aimed at the cell of the solid foundation from experiment 1; preview
resting 5.12 m away). Run 1 (20:27) waited 5 minutes for the preview to move; run 2 was armed with `S.exp3NoMove`
(with the user's go-ahead) and fired at once.

- **Refused:** `ClientListenActionResponse` result **100 `Fail`** (the generic failure, not `Fail_Overlaps`), and the
  cell still held exactly one piece (`InstancedBuildingComponent_4` #1) half a second later. No duplicate.
- **For the mod:** a drag over cells that are already built is safe; the server drops those cells. The mod should
  still skip them itself (the instance scan of §10) so the preview and the resource count leave them out.

## 12. Experiment 4: a solid piece from Lua is charged (2026-12-02 20:38)

`exp4_paid_piece.lua`: one AddModule with `m_bIsHologram` false where the player's preview rested (after checking the
cell empty and its centre and corners inside the claim), the preview's own location and yaw (-10), target building =
the brush handler's `m_SnappedToBuildable`. Before sending it called the resources handler's
`UpdateAvailableBuildingResources()` and waited 0.5 s for a fresh count.

- **Built:** `OnBuildingPieceAdded` in `InstancedBuildingComponent_4` (the solid foundations) index 2, exactly at
  (248286.60, -176145.64, 8611.80), during the call.
- **Charged:** the base-wide count went Plastone **25,621 → 25,603**, during the same call: the table's 18.
- **The menu's count depends on the preview:** right after, the preview drifted outside the claim ("Move further inside
  land claim"), the build component's `m_ConnectedTotem` went to none, and the menu showed **798**, the backpack only.
  Inside the claim, base storage counts too. So the mod should read availability while the drag's cells are inside
  the claim, and expect backpack-only amounts outside it.

## 13. Experiment 5: flying (2026-12-02 20:41-20:46)

`exp5_fly.lua` (log: `exp5_fly_2026-12-02.log`): F7 toggles `bCheatFlying` + `SetMovementMode(5)` on
`pawn.CharacterMovement`; SpaceBar / LeftControl, polled with `IsInputKeyDown`, add `AddMovementInput((0,0,±1), 1)`;
`BrakingDecelerationFlying` 0 → 2048 while flying (put back after).

- **Works** (the user: "flying works fine, everything checks"): three flights over 4.5 minutes, **0 times** the game
  changed the mode back. Climb and sink at 4-6 m/s (`MaxFlySpeed` 600), horizontal up to about 9.6 m/s, stops dead
  when the keys are released (the braking). Highest point 20.9 m over the ground. Moving plays the walking animation
  ("doesn't need to be perfect").
- **Landing:** turning it off sets MOVE_Falling; the user switched off once about 15 m up and fell. The mod should
  bring the player down at fly speed until the ground is under the feet (a line trace) before switching off.
- **The user's rule: flying only inside claimed land**, so it can't be used to cheat. The game's own
  `TotemUtils:GetLocationLandclaimTotemImmediate(context, location)` is a **3D** test: at the base it answered the
  console from at least -120 m to **+222.5 m** around the console (the vertical levels MorePlots raised), and nothing
  above. `BaseManagementPermissionUtils:IsActorAllowedToAccessLandclaimImmediate(totem, pawn)` says whether the claim
  is the player's (true here). About 0.01 ms per call, so every frame is affordable. Plan: refuse to take off outside
  an allowed claim; while flying, hold the player inside (back to the last inside position, velocity zeroed) instead
  of dropping them at the edge; switch off if they end up outside anyway (the claim removed, a teleport).

## 14. The prototype in game (DragBuild 0.1.0, 2026-12-02 20:55-22:48)

Run live from the repository through DevBridge (`dofile` of `Scripts/main.lua`; reloaded only while the player is not
flying or dragging, `app.busy()`). **Result: a 63-foundation area (9 x 7) built on one release, while flying; Plastone
25,951 → 24,835 = 62 x 18** (the 63rd is the click's own piece). One click, the 250 ms hold and flying confirmed by
the user. What it took, in the order it was found:

- **The hold.** Without it, a quick click built small areas: the game's snapping moves the aim a cell during a click
  (the user). A drag now arms after 250 ms held; the nearby-piece scan (about 6 ms) waits for that.
- **Magenta previews = Nanite.** Our StaticMeshActors drew the foundation magenta whatever the material (the brush's,
  the ghost materials `MI_Building_Ghost_Inst` cyan / `MI_BuildingUpgrade_Ghost_Inst` green / `MI_Building_InvalidGhost_Inst`
  red): a translucent material can't go through Nanite (MODDING-NOTES "Build previews"). `c.bDisallowNanite = true` and
  `c:SetForceDisableNanite(true)` before `SetStaticMesh` fixed it at once: building meshes keep their non-Nanite
  geometry (the game's brush draws it). The colour: a dynamic copy of `MI_Building_Materialization_Brush` (the brush
  handler's `m_BuildingBrushMaterial`) with `ColorWithStability` and `ColorWithoutStability` both set to
  `BuildingSettings.m_CanBuildHologramBrushColors[1]` (0, 1, 0.45); copying the brush's live parameters gave green
  or magenta at random. `MI_Building_Materialization` is the placed placeholders' material.
- **The camera below the plane.** A foundation started in a hollow has its top above the camera: the aim never meets
  that plane. Fallback: the cell under the line of sight (Visibility; the previews ignore it).
- **The 20 m rule was mine, then the game's.** Leaving out cells over 20 m from the player made big areas shrink as
  the player moved (the user). Removed; then the server refused 3 of 4 cells with **130** although the actions had
  `m_bIgnoreMaxAllowedDistanceSquared` set: **no code reads that field**. The shared validator (slot 111, 0x327dd50)
  calls `IsOverMaxAllowedDistance` (slot 114: action target vs character, `m_BuildRange` × a factor) only while the
  console variable **`dw.UseBuildingSystemActionMaxAllowedDistanceCheck`** is 1 (global 0xbc72bd0, read per action).
  `ExecuteConsoleCommand(pc, '<cvar> 0', pc)` works in the shipping game (read back 0, then 1). DragBuild sets it to 0
  around its own sends only (`G.withoutRangeCheck`); the claim still bounds every cell.
- **The release needs the game's preview snapped.** AddModule's validator (0x3283710) requires the *brush* snapped
  (byte **+0x360**), the ghosts handler to hold a valid potential ghost with a `BuildingBase` target, and the row's
  CanBePlaced functions to pass *for the brush*; only Execute looks at the action's cell. Released over open sand, the
  brush isn't snapped, so the area waited for the player to aim at the building, and a click meanwhile built its own
  piece on a pending cell (the user).
  - **The fix: snap it ourselves**, as the game's per-frame routine does (BuildingSystemBrushHandler 0x3377fe0):
    `ghosts:ShowPlacementGhosts(brush, spot, traceStart, dir, true)`, `ghosts:TraceClosestGhost(brush, start, end,
    100, end, hitTable)` (radius 100 = the game's constant at 0x8ada474), `ghosts:SnapToGhost(brush, hit.Item,
    attachIndex, hit.Component:Get())`; SnapToGhost (0x3373610) moves the brush and sets +0x360 = 1 (0x33738ac). We
    trace straight down onto the cell (3 m above its top to 1 m below). Ghosts exist at the sockets of built pieces,
    however far the player is (136 m tested), and our preview on the cell doesn't hide them (tested).
  - **UE4SS 3.0.1 can't call SnapToGhost:** for a non-const by-reference int (`AttachIndex`) its Lua call needs a table,
    references it and `continue`s without popping it, so the next parameter (`Component`) gets the table: "Value must be
    UObject or nil" (LuaUObject.cpp, the out-parameter branch). Struct out parameters and trailing ones work. The call
    goes through StorageSorter's native bridge instead (`N.call`, a parameter block built from reflection), whose
    functions are registered only for StorageSorter and DevBridge (`AllowedMods`).
  - **Snap only next to built pieces.** The first version snapped onto the first cell of the build order, computed over
    the whole rectangle before cells were left out: that cell could touch nothing built, so "no ghost on that cell".
    Now each frame builds the frontier (cells touching a piece built before the frame, at most 4), snaps onto a
    frontier cell after the batch if there is one (else one of the batch, sent last), and reports cells that can't
    connect.
- **Lua trap:** `order[#order + 1] = table.remove(order, 1)` takes the index before the removal and leaves a hole
  (`ipairs` stops at it): one cell per frame silently never sent. Found by the offline test.

**Released as 0.1.0 (2026-12-02 23:12):** the native call goes through DragBuild's own build of StorageSorter's
bridge (`BRIDGE_ALLOWED_MODS` / `BRIDGE_MOD_NAME` are build settings of `StorageSorter/native/bridge.cpp`; StorageSorter's
defaults unchanged). Installed through the launcher: the C++ part registered for DragBuild only, the log said "native
bridge present", and an 80-foundation area was built on one release while flying. **Next (0.2):** dragging walls,
doors and passages (vertical planes) and foundations up a vertical plane.

## 15. Walls, doors, railings (DragBuild 0.2, 2026-12-02 23:21-23:34)

**Capture** (`capture_build.lua` with ghost and bounds dumps; the user built by hand, one click each): every piece is
one AddModule, at the cell's pivot, with the wall's yaw (80 here, the grid's 170 - 90).

| Piece (row) | Model bounds X / Z | Placement |
|---|---|---|
| Wall (`Atreides_Outpost_Wall_01`) | -264..264 / -10..385 | bottom centre on the foundation's edge, at its top; next wall **512** along the wall's own yaw; a wall on top **+384** |
| Half Wall | -264..264 / -10..193 | same line, 3 tiles along |
| Door (`Door_Frame`) | -264..264 / -29..385 | same line, 5 tiles along |
| Wide Door (`Door_Frame_Wide_02`, GarageDoorFrame) | **-520..520** / -32..385 | 7.5 tiles along: centred on the boundary of its two tiles |
| Foundation on a foundation | -270..270 / -2..386 | **+384**, same x, y |

Snap points (ghost instances of the brush's piece) are on every tile edge (yaw ±90 from the walls on the
perpendicular edges) and on top of walls in **192 cm** steps. Steps from the bounds: width rounded to whole tiles,
height rounded to 192 cm (`P.steps`).

**0.2's walls:** a wall-type piece drags on its own vertical plane (`P.wallGrid`: u along its yaw in steps of its width,
v up in steps of its height, pivots at the bottom), the aim met on that plane (`P.rayToWall`, the line of sight when
looking along the wall); never below the clicked piece; railings stay a line. Built bottom-up: a cell above the
first row waits for the one under it, the first row grows along from the start. Snapping traces down onto the
piece's top, as for foundations: the wall ghost's top face is hit. Occupancy and the claim check work on any grid
(3D distance to the cell's pivot; the claim at the face's corners).

**Tried live** (a DevBridge copy limited to walls and railings, `_G.DragBuildDevKinds`, beside the installed 0.1):
a Wall area **12 of 12**, a cosmetic wall variant (`MTX_Atre_BreakfastRoom_Wall_01`, 8 Stone) **9 of 9**, a row of
doors **3 of 3**, and a row of Window 4s started on the second row, on top of the doors, **5 of 5**. Screenshots:
`.shots/dragbuild_w_*.png`.

The user's two remarks (all four drags worked), both fixed in 0.2.0:
- **Window glass on every preview** after the windows: not a game bug. A pooled preview actor that switched models
  kept the engine's parts of the old model (the window's glass), as decals do after a swap (MODDING-NOTES "Decals
  after a model swap"). A preview whose model changes is now destroyed and spawned anew.
- **The game's own preview stayed visible** beside the area's: hidden (`SetActorHiddenInGame`) every frame of a drag,
  shown again on release, cancel and stop.

**Foundations on a vertical plane (the user's choice, as in Windrose):** while a foundation drag's line of sight meets
the foundations' level or the ground at or below it, the drag is horizontal; aimed at the air above it, it turns
vertical, on the plane through the clicked foundation along the grid axis most across the view (a `P.wallGrid` with
the foundation's 512 x 384 steps; pieces keep the foundation's yaw), built bottom-up (and top-down below the start).
Offline-tested; to try live in 0.2.0.

**Dragging down (0.2.1).** 0.2.0 never went down: a downward aim always crosses the level, so it stayed horizontal
(the user: "everything works great with the sole exception of dragging down foundations"). The rule now, for a piece
that stacks: the aim's point on the level (from above: where it crosses the level; from below: what it meets) counts
as ground if ground or a piece lies at most the piece's height + 2.5 m under it: then horizontal. The vertical plane
through the clicked piece (facing the player) wins when the aim meets it before anything solid **above the piece's
top (up) or below its bottom (down)**; within the piece's own row, ground decides (a foundation in a hollow, seen
from below its top, stays horizontal). From above over a drop, the aim not passing under the clicked piece keeps the
level reaching out over the drop (0.2.0's behaviour). Offline-tested from above and from below a raised foundation
over a 20 m drop.

**Pillars (0.3.0).** Every Atreides pillar piece is one storey: Center and Corner Column (one model, 124 x 122 x
384 cm), Pillar Bottom (574 wide, -65..385), Middle (242 wide, -2..386), Top (576 wide, -2..385). Stacks built by
hand stand at the same x, y, 384 cm apart (the user's base: several 8 high). A pillar drags on its own vertical line
(`P.rayToColumn`: the height the aim passes closest to, the same from any side; `i` fixed at 0), up or down, built
outward from the clicked one; its claim check uses its own width. Offline-tested (up 4, down 3).

**Rounded walls and angled roofs (0.3.1, 0.3.2).** Rounded walls (`Wall_Round_Corner`, `_Half`; X -264..289,
Y -264..288, Z 0..385 or 0..192) stack 384 (192) apart at the same x, y: dragged like pillars. Their arc is about
1.8 m from the pivot, so the straight-down snap trace misses it; `G.snapBrush` then takes the ghost standing at the
cell's pivot with the piece's yaw from the ghost component's instances. Angled roofs (`Roof_Half`; X -261..261,
Y -261..257, Z -64..208): the user's 91 stand 512 apart along their own yaw, level: the `line` drag (sideways only,
the user's wish).

**Walls down (0.3.3).** The user, starting a wall on a top corner: "I can not drag it down". The game placed a
wall right under another (13032 then 12648, same x, y). A wall clicked with nothing within 60 cm under its pivot (a
Visibility trace) drags down as well, built top-down (each under the one above: the frontier's `j < 0` rule); one
resting on something drags only up, so a low aim never plans walls inside the floor. **0.3.4:** 0.3.3 started that
trace 10 cm above the pivot, inside the clicked wall, and a trace starting inside a piece's collision hits it: every
wall counted as resting (the user: "still not working"). Now it starts 40 cm under the pivot (wall models reach 10 to
32 cm below it), and a wall standing on another wall drags down too (the face goes on below).

**No size cap** (the user: "the fief plots are our limit"; 0.1 stopped at 10 a side, "a limit of about 9 walls on a
straight line"): the claim and the materials bound an area. `SPAN` 60 (about 300 m) only guards against the absurd.
The cost is spread instead: at most 150 new cells checked against the claim per frame (cells not checked yet are
neither shown nor built, and the plan runs again next frame) and at most 40 new preview actors per frame. Offline: a
195-cell area fills in over a few frames and is built whole; a 16-wall line builds one wall a frame (each waits for
its neighbour).

## 16. Triangles (DragBuild 1.1.0, 2026-12-26)

The user built the pattern a drag must follow and asked for it to be read: 60 triangle foundations (36 Sardaukar ones in
4 rows of 9, and a hexagon each of four other sets) and 27 triangle floors and rooftops, all in one building at yaw 170.
Read with `K2_GetComponentsByClass` / `GetInstanceTransform`, saved as `tests/fixtures/triangles.lua`.

- **Piece:** equilateral, 512 cm a side, pivot in its middle, tip toward its own -Y (yaw - 90). Groups `Foundation_Wedge` and
  `Floor_Wedge`; a triangle rooftop's group is `Floor_Wedge` too.
- **Pattern:** six triangles round a point, every tip at that point (the Sardaukar set draws a star there); the hexagons
  tile the plane, so each triangle's turn follows from its place. Hexagon middles stand 887 cm apart (512 x sqrt 3).
- **In a row** (`P.triGrid`): a triangle every 256 cm, every other one flipped, rows 443 cm deep. Counting corners in half
  tiles along the row, the middles of the hexagons are the corners at every third count, the same count in every row.
  All 87 pieces fit to 0.01 cm and exactly in turn, whichever of them is taken as the start.
- **Which way the rows run:** a triangle lies in three lines 60 degrees apart. Triangles joined to squares stand at multiples
  of 30 degrees from the building, so one of the three always runs along or across it; the user's 36 do. `P.triAlong` picks it.
- **Edges:** a triangle has three neighbours, not four. One column across the rows only touches tip to tip, so an area is
  at least two wide there.
- **In game (1.1.0-RC1, 2026-12-26 07:08-07:10, the user):** six drags of foundations, floors and rooftops of three sets,
  **198 of 198** pieces, none refused: the game takes each turn whatever ghost its own preview stands on.

## 17. Stairs and ramps (DragBuild 1.1.0, 2026-12-26)

The user: "drag them sideways the same way we did before" with the angled roofs. Measured in a copy of the user's save
(`building_instances`: type, place, rotation; 9142 pieces), and the models' bounds in the game's files (retoc).

| Group | Built | Next one sideways | Up the slope | Model X / Y / Z |
|---|---|---|---|---|
| `Stairs` | 35 | 512 along its own yaw, level | 512 across, 384 | -257..257 / -256..258 / -38..384 |
| `Stairs_Half` | 9 | the same | - | -257..257 / -256..258 / -60..192 |
| `Ramp` | 22 | the same | 512 across, 384 | -256..256 / -256..256 / -89..383 |
| `Ramp_Half` | 128 | the same | 512 across, 192 | -256..256 / -256..256 / -110..194 |
| `Ramp_Wide` ("Wide Ramp", "Wide Stairs") | 0 | by the model: 512 | - | -256..256 / -768..770 / -145..463 |

RC2 had them as the `line` drag, sideways: **nine drags in game, 25 of 25 pieces** (2026-12-26 07:16-07:18). Then the user asked for
the other direction too, "it should follow the inclination, and the next one should be lower". Since RC3 they are their own kind,
`slope` (`P.slopeGrid`): the piece falls toward its own +Y (yaw + 90), so row 1 is one depth (512 cm; wide ones 1536) forward and one
height (384; half ones 192) down, row -1 as much back and up. Every set in the save that has two in a row lies so, and where
there are none the floors beside them agree (low end +Y, high end -Y); the Observer Stairs have neither, and the wide ones none
built. The game offers the lower spot from the piece above: in that same test the user clicked a Sardaukar ramp, half
ramp and half stairs by hand exactly there, under others just built (log). The aim is where the line of sight meets the slope's
surface (half the height over the pivot).
**In game (1.1.0-RC3, 2026-12-26 07:26, the user: "looking good"):** four drags of stairs, half stairs, ramps and half ramps, **50 of 50**
pieces, none refused. The log does not say which way a drag went, and the pieces were gone from the save afterwards.

**Stairs share their pivot with the floor they stand on** (14 of 35, 8 of 9 half ones): the
occupancy check would have left out every such cell, so for this drag pieces whose top is under 1 m (floors, rooftops) don't count.

## Files here

- `probe_building_api.lua`, `probe_settings_values.lua`, `probe_building_rows.lua`: the read-only DevBridge probes
  behind §1–§3 (`tools/bridge.sh DragBuild/research/<file>`).
- `capture_build.lua`: the read-only capture of experiment 1 (start, `S.dragcap.report()`, `S.dragcap.stop()`),
  and `capture_2026-12-02_summary.txt`, what it recorded.
- `exp2_replay_addmodule.lua`: experiment 2, one Lua-built AddModule (a free placeholder), armed until the player's
  preview rests elsewhere; logs the server's answer by name (§10).
- `exp3_occupied_cell.lua`, `exp4_paid_piece.lua`, `exp5_fly.lua` (+ `exp5_fly_2026-12-02.log`): experiments 3-5
  (§11-§13).
- `building_rows_26983797.txt`: all 790 `CDT_BuildingData` rows (flags, group, tier, hold type, mesh).
- `exe_*.py`: the static analysis (`exe_vt4.py` names the action vtables, `exe_cons.py` finds who calls
  ConsumeBuildable, `exe_fullfn.py <rva>:<label>` lists a function's calls and strings). Run them from
  `WiseCore/research/re`.
