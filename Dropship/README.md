# Dropship (prototype, UE4SS Lua mod)

Single-player test build, not for release. Needs WiseCore (it writes the part rows at game start, see `WiseCore/rows.lua`, and it reads WiseCore's shared `floor.lua`: the WiseCore dev build `-floor` or later).

## The collision on the ground (0.1.21)
The 0.1.20 test: only the roof's collision was right. What the probe of the running ship showed and what 0.1.21 does:
- The hull stays open on the ground, and nothing plays when the player gets in or out (the closing hull pushed the landing gear through it). With the hull open its bones stand at the kit's own pose, so its colliders stand where the kit made them.
- The game's three hidden wing previews (`Locomotion*_Preview`) carried the whole open-pose leg mesh as solid collision. They stop blocking the player once the legs' colliders exist.
- The drive's widest hull (pod to pod) was on a centre bone that does not move, while the pods slide in about 4.5 m when the drives close. It is cut at the centre line, one half on each pod's bone (`rules.SPLIT_WIDTH`, `rules.hullPieces`).
The user's verdict on the 0.1.21 test (2026-12-17): the colliders are perfect now.

## The collision follows the animation (0.1.20)
The 0.1.19 test showed that the player's collision was still the OPEN ship's: the character sank into the roof, stood on invisible hull humps beside the real hull, and stood on the drive pods'
old width. The reason is that the seven skeletal parts have no collision of their own: all seven physics assets (`PHYS_SK_SDS_*`) exist but hold no bodies (read in game 2026-12-16). The only collision data
the game has for the ship is the 159 convex hulls of the kit's static meshes, which are the open ship's, and one shift per part (`rules.PARKED`) cannot bring a roof that slides 3.9 m, hull plates that slide in by
3 m or drive pods that slide in by 4.6 m to the parked pose. So the collision is no longer a shifted copy; it is attached to the animated bones:
- Every kit hull becomes a collider (`ProceduralMeshComponent`) on a bone of the part's look. Its vertices are written in that bone's own frame as the bone stands in the open pose (the pose the hulls were
  made in), so at rest they land exactly where the kit has them, and wherever the animation moves the bone, the collider goes with it. Tried on the roof's centre hull on 2026-12-16 ("spot on").
- Which bone carries a hull is `rules.hullBone`: the nearest bone of the part's own skeleton, on the hull's side of the ship or on the centre line, measured from the hull's box. A hull across the centre line is one
  piece of the kit (the kit makes mirrored pairs for pieces that move apart), so it goes to a bone on the centre line: the hull's keel and nose to `Body`, the drives' middle to `Drives`. Bones about as near are
  told apart by the hull's middle (the three hull plates on a side all hinge at the same x). It is a guess where the skin weights would say, and the places it matters are the hull plates (`Hull_FL/FR_01..03`
  slide in by 164 to 323 cm) and the drive pods (`Drive_L/R_01..02`, 454 to 466 cm). The test prints nothing but pins the cases above; a wrong bone for a plate is one line in `rules.lua` to look at.
- `Scripts/bones.lua` holds the 130 bones' place and turn in the open pose (generated: `tools/dropship_bones_probe.lua` reads them from the game's own cinematic dropship, `tools/dropship_bones.lua`
  writes the file). The hulls themselves are read from the kit meshes at run time (`readHulls`) and grouped by bone: one collider per bone that carries a hull (`rules.hullGroups`), made `rules.HULL_BUDGET`
  (10) at a time so a hundred convex meshes are not cooked in one frame. The Locomotion needs the most (about fifty bones).
- A collider blocks the player's channel and nothing else, so the torch's and the camera's traces pass through it. It is on while its part is on the ship and nobody drives (the game will not let the
  pilot out of the seat with solid parts around the exit), and off for a torched-off part (no invisible walls).
- The old copies (the handles the torch aims at, the hidden Chassis and Hull copies) stay for the torch. Once all of a part's colliders are made, its old copy lets the player's channel through; if any
  collider could not be made, the old copy stays as it was and the events say `N not made`. Because they are only the torch's targets now, they keep the `PARKED` shift of the 0.1.18 notes.
- The menu: the detection box that offers Manage and Refuel stood at the same place and size as the trigger shape that offers Enter (0.1.18 put both at zero); the test saw all three options "most of the time"
  and only Enter sometimes. It is now beside the trigger shape again (`rules.INTERACT_BOX_AT`, as in 0.1.17). Not confirmed.
- The exit: leaving a flying vehicle is allowed by the game (the user's recording of a Scout at 500 m), so nothing limits it; 1500 stays only so that a pilot of a LANDED ship finds ground below the exit sockets.

## The pilot could not get out (0.1.19)
The 0.1.18 test: pilot and camera right, but **Exit did nothing**. The game log had `UDuneVehicleSeatComponent::Exit ... ExitSeatRpc` at every press and no `SetCurrentSeat` after it
(in every earlier run it follows within 3 ms). Read live on the stuck ship: the seat's `m_SeatExitStatus` 1, no exit socket chosen (`m_SeatExitSocketIndex` -1), `m_SeatExitLocation` 0. The seat
looks for ground under its two exit sockets, `ExitSeatSocket_01` and `_02`, **which hang on the Mesh**, no further than `m_ExitLocationGroundCheckDepth` (500 cm). With the Mesh in the cockpit
the sockets stood 442 and 797 cm over the ship's root and the floor is 174 cm under the root, so there was no ground in reach. `rules.EXIT_GROUND_DEPTH` (1500) is written to the seat once the Mesh is
moved (`exitCheck`, read back, three tries, an event line `the exit ground check of ... now reaches 1500 cm`). Raising it by hand on the stuck ship did not change the status by itself (the
game seems to check only when Exit is pressed). Tested in 0.1.19: it works.

## What the 0.1.17 test found (0.1.18)
Measured in game 2026-12-16 (the parked ship's bones against the same bones in the bind pose, the driver socket, the camera components) and fixed here:
- **Pilot.** The pilot's character hangs on the Scout `Mesh`'s socket `Attachment_Driver_01` (318.4 ahead, 0 aside, 172.8 up of the Mesh's origin); the pilot seat component does nothing for it.
  The Carrier ship had the pilot in the cockpit because its Mesh was shrunk to nothing and put at `rules.MESH_AT`. The Scout's Mesh keeps its size (the modules hang on it), so `cockpit()`
  moves the Mesh once to `rules.MESH_PLACE` (where the driver socket lands on `MESH_AT`), before anything else is placed (the only step that holds the ship back; the seat, the camera arm and the camera are a second step, tried three times, and the ship is placed and shown whatever happens to it). Everything under the Mesh moves with it, so `rules.nativeShift`
  takes that out of the parts' places. The socket `Body` also stands 100 cm ahead of the Mesh's origin (read, it was assumed 0): the ship now stands exactly where `rules.offset` puts it, 1 m
  further back than in 0.1.17. The Scout's own lights and thruster effects under the Mesh moved with it (they are not shown; not looked at).
- **Camera.** 0.1.17 wrote the arm's socket offset every pass and the game wrote it back (the camera went back and forth every second). Now the camera component itself goes 3000 cm back along the
  view axis (its place in the arm's end socket, which the game leaves 0), and the arm's pivot goes to the cockpit (`rules.ARM_AT`) in the vehicle's own `m_InitialSpringarmLocation` (what the
  game puts the arm back at when the pilot gets in) and in the arm. Each pass checks both; if the game moved either, it is put back and the events say where it was found (`camera of ... moved by the game`,
  the first five times). Not known: whether the game leaves the camera component alone while flying; that line says.
- **Height.** The feet bones stand 5 cm over the floor (`rules.FEET_OVER`): the soles are under the bones.
- **Collision.** The kit's static meshes the player collides with are the OPEN ship (bind pose: roof raised and slid back, cockpit up, hull plates and drive pods wide) and the looks are the parked ship, so on the
  closed roof the character stood 3.9 m in the air. `rules.PARKED` shifts each part's colliders to the parked pose (roof 389 cm down and 222 back, cockpit 152 down, hull 22 down, chassis 14, legs 12, drives 5 up, body 7 down), as
  measured on the bones; `followLevel` applies it. One shift per part is approximate (the roof's panels differ by 20 to 80 cm). Not done: the hull plates slide in by up to 3 m and the drive pods by 4.6 m when the ship
  closes, which a shift cannot do: those two colliders stay as wide as the open ship.
- **Prompt.** The prompt and radial menu hang on the vehicle's `VehicleInteractionComponent`, which is the Scout's own place (3.2 m ahead of the root, 85 cm up), under the belly. It goes to the ship's middle (`rules.interactBox().at`)
  with its detection box on it (it is its child), checked every pass.
- **Floor trace.** The trace under the feet is WiseCore's now (`shared/floor.lua`, `floor.under`), not a sixth local copy. The other mods that carry their own copy are listed in that file's header and in WiseCore's README, to be changed at their next change.
- Speed (cruise 300) and the sideways collision were fine in the 0.1.17 test.

## What the first Scout flight found (0.1.17)
The user's test of 0.1.16 (the wing welds in any slot, the ship enters, flies and lands) found six things, measured in game 2026-12-16 and fixed here:
- **Height.** The landed ship's root is **174.4 cm** over the floor (a line trace down), not the 108.5 taken from a complete Scout, and the gear's feet hang 72 cm under the part's
  pivot when the clock stops, so the looks stood 154 cm over the floor. `rules.REST_Z` is 174.4 and the `Body` socket 300 cm over the `Mesh` (it was 230), but those numbers only say
  where the looks start: at each landing the mod now traces the floor under every foot tip and puts the foot that reaches deepest on it (`floorLift` in `main.lua`; the old
  plane-height rule stays as the fallback when no floor is found or the step is over 4 m).
- **Collision.** The looks were lifted by the levelling and their collision was not, so they stood up to 72 cm apart. The static handles, the previews of the empty slots and the hidden
  kit copies now take the same lift and turn as the looks (`followLevel`). The Scout's own small meshes under the parts (the cockpit's `Glass` and `CockpitInterior`, the boost's
  `ExhaustFlames`, the hull's `BodyInterior`) were invisible walls near the landing gear, a metre off the floor: their collision is off (`quietChildren`).
- **Speed.** The cruise setting 300 flew 316 to 332 km/h: the Scout has its own factor of 1.1 on top of the wing asset's 135 km/h, so `rules.BASE_SPEED` is 135 x 1.1 and the cruise is 300.
  The cap stays 400.
- **Getting close to it.** A Carrier's interaction area is 8 x 6 x 2.8 m and its trigger shape 15 x 7.5 x 3 m; a Scout's are 3.5 x 1.2 x 1.3 m and 5 x 1.2 x 1.2 m (all half-sizes, around the root). The
  user had to stand at one spot to get the prompt and the radial menu (which also lacked Manage and Refuel outside, with the mod's boxes the size of a Scout). Both boxes now take the
  ship's size (`rules.interactBox`, set by `interactionBoxes`, checked every pass). Whether Manage and Refuel come back with it is for the next test.
- **Camera.** The game's arm for the Scout is 1272 cm long (read after the flight; the Carrier's is longer), which puts the camera inside a 66 m hull. The arm's socket offset takes it
  `rules.CAMERA_BACK` (3000 cm, a first guess) further back; the events write the game's arm length and target offset at every pilot-in.
- **Pilot too low:** not touched in this build (0.1.18 does it, above).

## The Hull is the game's own hull (0.1.16)

The first Scout build (0.1.15) welded all parts but the wing: the torch said "Could not determine ModuleID! Check module hierarchy and sockets." A wing picks its slot by
the four sockets `WingFL`, `WingFR`, `WingBL` and `WingBR` of the hull component, and the static kit hull the Hull row gave the ship has no sockets. Only the game's own
skeletal hull (`SK_COL_Body`, the same mesh at tier 6 and tier 7) has them, so the Hull row no longer carries a kit mesh. The game builds its own hull component; the mod
finds it by that mesh (a real Scout's is called `Body_Custom_skeletal`; the name of this one was not seen yet), hides it with everything under it and shows the dropship
hull in its place, as it does for the Chassis, and a hidden copy of the kit's Hull carries the collision (the game's hull component lets the player's channel through).
The hull component is not moved: its sockets are where the wing aims, which is where the Scout's own hull is (probably inside the ship's middle, not on the visible
hull: not measured yet). Not tried yet: taking the Hull off with the torch (it works through the collision copy for the Chassis), and whether the shadow proxies under
the game's hull let the player through.

## The Scout ornithopter is the base (0.1.15)

The ship is built on the **Scout ornithopter** (`BP_LightOrnithopter_Choam_C`) now, not on the Carrier. The Scout has no crane and only the pilot's seat, and its slots do not depend on one another.
The seven items (Drive, Body, Cockpit, Hull, Roof, Locomotion, Chassis) are copies of the Scout's own tier-6 items; where each goes:

| Item | Slot of the Scout |
| --- | --- |
| Chassis | none: the item deploys a new Scout with the tier-7 chassis |
| Drive | engine |
| Body | generator (`PSU`) |
| Cockpit | front hull (`Cockpit`) |
| Hull | rear hull (`Body`): the game's own skeletal hull stays (see below) |
| Roof | boost (optional) |
| Locomotion | any of the four wing slots |

The Locomotion item has a row on each of the four wing slots (`WiseCore/rows.lua`), so it goes into whichever slot is aimed at. A Locomotion welded into more than one slot gets one look; the
other handles are hidden. The game wants all four wings: the mod takes the ship out of assembly state once all seven parts are on, as before.

The Scout keeps its pilot seat (at its root, in the belly of a ship whose cockpit is high and forward) and its camera arm 1.4 m above it, so the mod moves both once to the places the Carrier ship had
them (`rules.SEAT_AT`, `rules.ARM_AT`; the event line says "moved to the cockpit place"). The Scout's numbers read in game 2026-12-16: the `Mesh` is at (150, 0, -112) in the root, the `Body` socket 230 cm above it,
the wing data asset `LocMod_LightOrnithopter_Forward_6` has a forward modifier of 1.1 (put back to that when the pilot leaves), the ground blast is `NS_VFX_Veh_OrniLight_GroundBlast`.

Gone because the Scout has nothing to remove: switching off the extra seats and the crane hook. The Carrier ship's items stay as known items, renamed "Carrier Dropship ... (old)", and have no module row
any more.

**Measured in game 2026-12-16 (read only):** a Scout standing on its own physics has its root 103.1 cm over the floor (a line trace straight down; the Carrier's was 172.7, and the Carrier ship's
rest height 178.1 is 5.4 over that), so `rules.REST_Z` is 108.5. The Scout's tier-7 rows for the cockpit, hull, boost and wing slots hold a skeletal mesh and no static one (the engine and generator rows are the other
way round), the same as the Carrier's rows were before this mod set a static mesh on them, and on the Carrier that gave the static handles.

**Not known until the first flight:** whether the pilot sits in the cockpit (the mod moves the seat component and the camera arm, but on the Carrier route the pilot hung on the Mesh's sockets, so the character may
not follow the seat), the cruise speed (the base of 135 km/h is the Carrier's; the events say `peak=`), the boosted speed (the boost row is the Carrier ship's 450), and whether the Scout's enter interactions are the
same two classes (`EnterVehicleInteraction`, `BP_EnterDriverSeatInteraction_C`). The Scout's flight shapes are a few small capsules (the Carrier's are bigger), so the hull may clip more in flight.
The first thing to check after welding the Cockpit: that a static component named `Cockpit` with the kit mesh exists (the handle the look hangs on).

---

## Vulture off, no wing previews, boost row (0.1.14)

**Vulture mode.** Left Shift is an input action (`IA_VehicleFlyingToggleVulture`), not a function of the vehicle. While a dropship has its pilot, the mod blanks the key of that
action (the keyboard's and the gamepad's entries) in the player's applied mappings (`DunePlayerInput.EnhancedActionMappings`), and puts the keys back when no dropship has a pilot
(the game also rebuilds that list from its assets whenever a vehicle context is added). Tried in game 2026-12-16 by writing it live: Shift did nothing.

**Wing previews.** The game shows holographic wings (`Locomotion2_Preview` ... `Locomotion8_Preview`, the empty wing slots) while a Carrier is in assembly state, and they stayed when the
Roof was welded back (the mod leaves assembly state itself). On a complete ship the mod hides them at every pass.

**Boost.** The boost speed is read once, when the boost part is built, from the boost table row with the module's name (`DT_VehicleBoostModules`, row
`OrnithopterTransportBoost_7`, `m_DragonflyModeBoostSpeed`; the game's value is 105, and the tier-7 row is the dropship's alone). Live edits of the number (on the ship, in the table, doubled
speed settings) did nothing until the Roof was welded again; then 400 gave 379 km/h (at a cruise of 300; 105 gave 210). `WiseCore/rows.lua` sets it to 450, and the ship's
cap of 400 cuts the rest. Check the boosted top speed in game.

## The ship's own rules (0.1.13)

**One seat.** The co-pilot's and the four passenger seats are switched off (`m_bSeatEnabled` false) and their enter interactions answer no; the vehicle's and the pilot seat's
still answer yes (see "Getting in").

**Speed.** The cap is 400 km/h (`m_TerminalVelocitySpeed`, set on the Carrier). While somebody flies the ship, the shared wing data's forward modifier is raised to 300/135 (the
game's cruise is 135 km/h), and put back when the pilot leaves (the dressing route's `wingFor`). The boost is the game's own (x1.3 of the cruise, about 390), cut at the cap; the
animation boost switch now reads against 300. The event lines say `peak=`: check what the boost really reaches.

**No dust.** The Carrier has 14 Niagara systems under its Mesh, seven pairs of `NS_VFX_Veh_Choam_OrniTransport_GroundBlast` (sand and concrete): the dust the wings throw up. They are
hidden and stopped on a dropship at every pass.

**No crane.** The transport Carrier's Blueprint has `CanAttach` (and the harness cables `TryAttachHarnessCables`); the mod hooks `CanAttach` and answers no on a dropship, and writes
"the crane was asked to take a load: refused" to `events.log` (at most every 10 s). Untried: nobody has grabbed anything yet. This refuses the grab; the ability itself is still shown.

**Not done yet:** the wing sound (no Wwise component exists in the world, the engine posts the sounds itself; logging hooks on the Ak functions and on `ServerStartHovering` saw nothing
in a flight) and vulture mode (Left Shift, an input action `IA_VehicleFlyingToggleVulture` of the mapping context `IMC_FlyingVehiclePilot`).

## Flying and animations (0.1.12)

**Assembly state.** The game keeps a Carrier with empty mandatory slots in assembly state: its physics are off, so it cannot fly (read in game 2026-12-16: `IsInAssemblyState` true,
`m_bIsImmediatePhysicsEnable` false, and Space did nothing; the takeoff function was never called). Clearing `m_bIsInAssemblyState` and running its change notification
(`OnRep_IsInAssemblyState`) made the game switch the physics on by itself, and the ship flew. The mod does this once all seven Dropship parts have a handle on the Carrier, and puts the
Carrier back into assembly state when a part is torched off. Each change is a line in `events.log` ("assembly state left" or "entered").

**Animations.** Each look has the ship's animation controller again, and the same switches as the dressing route follow the Carrier's own flight mode (the animation instance of its hidden
`Mesh`): landed or standing by, gears out, drives closed, exits open; flying, gears in, drives open, exits closed; with the pilot in, the hull open; boost on (read from the speed, above 1.25
times the game's 135 km/h), hull and drives closed. After each change the clock runs just long enough to play it and then stops, so the ship stands still (with the clock running it bobs).
The parts have to run on one clock: when a look appears, every look gets its controller made again and the switches are set on all of them (with the fast first clock). With the gears out and
the clock stopped, the feet are measured and the looks turned level and lifted, about the ship's place (the same rule as the dressing route's). Untested in game: whether the Carrier's
own flight mode is still updated while its mesh is hidden (the `mode=` in the events says), the feet's height with the gears out, the idle animation (not used).

## Getting in (0.1.11)

A dropship has 7 of the Carrier schematic's 16 mandatory slots (chassis, generator, engine, cockpit hull, four hulls, eight wings: the optional boost slot is the Roof). With
slots empty the game shows only the menu next to a Carrier: its enter interactions (`EnterVehicleInteraction` and one per seat, `BP_Enter...SeatInteraction_C`) all answer
"no" to the game's poll `Interaction:CanActivateInteraction`, which it repeats many times a second for what the player looks at (read in game 2026-12-16 with a logging hook;
`HasAllMandatoryModules` is false on the test Carrier and true on a complete one; the seats themselves are enabled on both). Hooking `HasAllMandatoryModules` did nothing: the
game does not ask it through the engine's function call. Forcing the enter interactions' answer to yes worked: the player got in (the prompt showed afterwards), and the
mod's seat rules put the character on the ground when it left. So the mod hooks `CanActivateInteraction` and answers yes to the enter interactions of a Carrier it has
dressed (one with a part's handle) while that Carrier's `HasAllMandatoryModules` is false; with all modules the game's own answer stands. Untested: flying with empty wing
slots, the other seats.

## Tried in 0.1.9: a static mesh on the Chassis row (no result)

`OrnithopterTransportChassis_7` got the kit's static Chassis as `m_StaticMesh` and weapon-collision mesh, like the slots' rows, to see whether the game would build a
component for the chassis that the torch can aim at. It did not: the world loaded, the row was edited in both tables, and the game built no static component, no shadow proxy and
no decals for it (only this mod's own collision copy carries that mesh). So the Chassis can still only be aimed at through the Carrier's own hidden chassis mesh. The edit is
dropped in 0.1.10.

## Parts as modules (build 12, 0.1.12): the way the ship is going to be built

The dropship's seven parts become parts the player gets as items, like any vehicle part (not craftable yet: no recipes; the test gives them with the cheat manager):

| Item | Slot | Look | Tested in game |
|---|---|---|---|
| Dropship Drive | engine slot | `SK_SDS_Drive` | yes (0.1.4) |
| Dropship Hull | front-left hull slot (the front-right hull slot has to be empty or hold a tier-7 hull) | `SK_SDS_Hull` | yes on the rear-left slot (0.1.4; moved to the front-left slot in 0.1.6) |
| Dropship Body | generator slot | `SK_SDS_Body` | yes (0.1.5: look, torch aim and removal) |
| Dropship Cockpit | cockpit slot | `SK_SDS_Cockpit` | yes (0.1.5: look, torch aim and removal) |
| Dropship Roof | boost slot (an optional slot, hung on the cockpit slot) |  `SK_SDS_Roof` | yes (0.1.5: look, torch aim and removal) |
| Dropship Locomotion | front-left wing slot, after the Hull (the schematic hangs the four left wing slots on the front-left hull slot and the four right ones on the front-right hull slot; the item is a group: the slot picks the row; the eight wing slots share one tier) | `SK_SDS_Locomotion` | no |
| Dropship Chassis | none: the item deploys a new Carrier | `SK_SDS_Chassis` | the look appears (0.1.6); its detail level and collision are new in 0.1.7, untried |

The Chassis part has no handle of its own: a vehicle's chassis is not torched off. Its item is a copy of the tier-6 chassis item; the Carrier it deploys has the
game's tier-7 chassis module (`OrnithopterTransportChassis_7`, not edited), found in the vehicle's module list by the row's place in the module table (`ModuleRowIdx`
counts the rows of `CDT_BaseVehicleModules` from 0). The Carrier's own skeletal `Mesh` (its chassis, the component every other part hangs under, with every
module on its `Body` socket) is hidden alone, and the look takes its place on that same socket. Nothing proves yet that the deployed Carrier works with the tier-7 chassis.

**The parts' place (0.1.8):** the game hangs every module on the Carrier's Mesh socket `Body`, 5 m above the Mesh's origin (the Mesh stands at 150, 0, -152 in the
root frame), so the ship's parts floated 5 m up and 15 m forward. Each pass, a handle the game has just hung (at the socket's origin), the Chassis look and its
collision copy, and the previews of the empty slots (`*_Preview`, they show where a part would go) are moved once to the place the dressing route gave the ship: its feet
on the floor, its middle over the root (`rules.nativeShift`: -1475, 0, -508.1 in the socket's frame). The last 20 cm is the user's: with the dressing route's own
height the feet were 20 cm into the floor, because the Carrier's own physics rests lower than that route's hull plate (found and tried live on 2026-12-16: 17.5 cm
was not enough, 20 was right). A component anywhere else is left alone, so nothing is moved twice. The looks take the handle's place, so they follow.
**Known:** the Chassis is aimed at through the Carrier's own hidden chassis mesh (the game maps what the torch hits to the module by the component, and the Chassis
copy is not one): with the ship lowered that mesh stands in the middle of the hull, so aiming at the visible chassis does not work yet.
**A look the game hid (0.1.10):** after a world load the Body look came out hidden although the mod had shown it (its show event was logged; the cause is not known). Each pass a look that
should be shown and is not gets shown again, and the first three times per look the event log says `was hidden by something else`.
**Seen once:** after the Locomotion was welded, the seven wing previews stayed shown with the torch away; hiding them once by hand cleared it and they did not
come back. Not reproduced.

**The detail level (0.1.7):** a skeletal part made in code is drawn at the coarsest level of detail (LOD 4: flat panels and big triangles) however near the player
is, while the same mesh placed by the game is drawn at the finest. Measured on the Chassis in game 2026-12-16 (same bones, same pose, only the level differed;
forcing the level with `SetForcedLOD(1)` made it match). Every look is made with that level forced.

**The Chassis' collision (0.1.7):** the look has none, and the Carrier's own hidden chassis mesh sat 5 m below it blocking the player. So the Chassis part gets one
hidden static copy of the kit's Chassis (`SM_Env_Prop_Veh_SDS_Chassis_01`, the kit's own convex hulls, the Carrier's collision profile) under the Carrier's mesh at the
look's place, and the Carrier's own chassis mesh lets the player's channel (Pawn, 2) through, **nothing else**: its other responses stay, which is what the torch's
trace hits (measured and tried in game 2026-12-16: the player walks through the hidden chassis and the torch still aims at it). The copy follows the seat rules
below (its collision off while somebody drives). Whether the torch can also aim at the copy is untested.

**The seat:** the static handles carry the kit's own convex hulls (collision on, the Carrier's `VehicleMeshes` profile, not flagged for the flight simulation), which
around the seat make the game refuse to let the pilot out (measured on the first prototype, 2026-12-15). So the native handles follow the same rules as that
prototype's solid copies (shared code, `seatRules` in `main.lua`): their collision is off while somebody drives and on otherwise, and when the pilot has just left
the seat the character is put on the ground beside the hull (the seat is inside it). It applies to a Carrier with at least one static handle, a Drive alone included;
untested with the native handles.

The static handles are hidden together with everything the game hangs under them (the cockpit's glass and interior, the boost's flames: its extension meshes), each
pass. The slots of the cockpit, the boost and the wings are skeletal in the game, a static mesh on them is untested.

How it works (the first two parts measured in game on 2026-12-16):
- The game builds a welded part from its **module row**. This mod edits the tier-7 rows of the slots (`WiseCore/rows.lua`, applied by WiseCore at game
  start) so that their static mesh is the kit's static copy of the part (`SM_Env_Prop_Veh_SDS_Drive_01`, `..._Hull_01`). The game then builds a static
  component named like the slot, with the kit's own convex hulls: that is what the **torch can aim at**. (The skeletal parts cannot be aimed at: their physics
  assets have no collision bodies at all; a part the torch cannot aim at cannot be torched off.)
- **The look:** once a second, for every Carrier, `main.lua` finds those static components (by their kit mesh), hides each one and its decal components, and
  shows the part's skeletal mesh (`SK_SDS_Drive`, `SK_SDS_Hull`) where it stands, in the mesh's own pose and with no animation controller (with the controller the part bobs while its clock runs, and switching its idle switch off did not stop that: measured in game 2026-12-16; the controller comes back with the ship's flight animations). The static and the skeletal
  parts share one frame, so the look takes the handle's own socket, place, turn and scale (the game also builds a hidden `<slot>_None_ShadowProxyMesh` with the same mesh: it is not taken for the handle). The look hangs under the handle's **parent**, not the handle: the game destroys the handle when the part
  is torched off, and a destroyed component hands its children to its parent, which left the look standing on the Carrier. When the handle is gone the look is
  hidden (never destroyed); when a part is welded again the same look is shown again.
- **A flash:** for up to a second after a weld the static copy shows, before the pass hides it.
- **Tiers:** the weld refuses while a part of the same group with another tier is on (the two front hull slots, the two rear hull slots, the eight wing slots). Getting the
  items: not craftable yet (no recipe); the test gives them with the cheat manager. The item the first builds called "Dropship Hull" (the rear-left slot's) is kept in
  the item table as "Dropship Hull (old, rear)" so a saved copy stays a known item; its slot is the game's plain tier-7 tail again.
- **Dressing off:** the first prototype (every Carrier of id 21357 or higher is turned into the ship at once) is switched off (`rules.DRESSING = false`); its code
  and tests stay for the ship's speed, animations and landing gear, which move to the native ship.

Not done yet: the fillers the unused slots need (a hull slot or a wing slot a Carrier has more than the ship's parts; each would need a hidden handle too, or it could
not be torched off), recipes, unlocks, the schematic.

## The first prototype (dressing; OFF since 0.1.2)

A Carrier whose persistence id is **21357 or higher** (the first test Carrier and every Carrier built after it) became the Sardaukar dropship; older Carriers, the
Light and Medium ornithopters and every other vehicle were left alone.

What the ship is made of:
- **Looks:** the seven skeletal parts `SK_SDS_{Body,Chassis,Cockpit,Drive,Hull,Locomotion,Roof}` at one pivot. The Carrier's own look is shrunk to
  nothing (everything hangs under its `Mesh`). The feet stand on the floor where the Carrier rests (178 cm under its root).
- **Animations:** the ship's own animation controller (`AB_SDS_DropShip`) is on every part. Its switches follow the game's flight mode, the
  pilot and the boost, as the user planned them:
  landing = gears out, exits open, drives closed; taking off = gears in, exits closed, drives open; boost on = hull and drives closed;
  boost off = hull and drives open. The hull does not follow the player (0.1.21): closing it pushed the landing gear through it, so it stays open on the ground. The idle switch stays off.
  The controller bobs the ship while its clock runs, so the clock runs for 4 s after each change (the gears take 2.92 s) and then stops; the
  first setting after the ship is built runs 20 times faster, so it does not unfold in front of the player.
- **Landing gear on the floor:** the controller's sway tilts the whole skeleton a little and the clock stops at a random point of it. Measured
  (build 3, 2026-12-15): the feet's end bones lay on a plane tilted 1.4 degrees to the right and 0.4 nose-down, so the right and front feet sank
  about 20 cm into the floor and the left and rear ones stood in the air. One pass after the clock stops with the gears out, the mod reads the 20
  foot-tip bones (`...Foot...02`), fits a plane through them in the ship's frame, turns the seven parts the other way about their shared pivot and
  lifts them until the plane is level with the pivot (the place the feet were on the floor, before the controller). The turn's direction is checked
  by measuring again, the other direction is tried if it made no difference, and a turn that helps in neither is taken back. `events.log` has a
  "feet of ..." line with the tilt found, what was done and what is left.
- **Boost** (the Q key, a toggle) leaves no state the mod can read, so it is taken from the speed: above 1.25 times the config's top speed it
  counts as on, below 1.17 times as off (measured at the Carrier's 120: unboosted about 130, boosted 170 to 190; not yet measured at 300). It follows the real boost by a second or two.
- **Player collision:** seven hidden static copies of the parts (`SM_Env_Prop_Veh_SDS_*_01`, the kit's own convex hulls, the Carrier's own
  collision profile `VehicleMeshes`) are on the ship. They are switched off while somebody drives (the game refuses to let the pilot out of the
  seat while they are on) and on again when nobody does, within a second.
- **Getting out:** the game puts the pilot at the seat socket, which is the cockpit inside the hull (and the solid copies come on right after). So
  the moment the seat lets go of the player (seen within a second), the mod puts them on the ground beside the hull: on the side they are
  nearer to, at the middle of the ship, 3 m past its widest point, 1.6 m over the floor (they drop the rest). `events.log` has a line for it.
- **Flight collision:** the Carrier's four simulation shapes are switched off and one thin plate (as wide and long as the hull, 20 cm thick, bottom
  90 cm under the root like a Carrier's own lowest shape) takes their place. The plate is what sets the rest height: a tall hull box made the ship
  rest 5.8 m up. The game builds a vehicle's physics body at its first wake and takes only the shapes that exist then, so this runs from the
  Carrier's `BeginPlay` (`BP_OrnithopterBase_C:ReceiveBeginPlay`, hooked when the first ornithopter object appears), with a once-a-second sweep as a fallback.
- **Pilot:** the Carrier's `Mesh` carries the pilot's seat sockets, the camera and the headlights. Shrinking it collapses them onto its origin,
  so that origin is moved into the cockpit (root frame -225, 0, 505). The pilot sits somewhere inside the cockpit mesh (not seen from outside).
- **Speed:** measured 2026-12-16 with a speed log. A Carrier flies 135 km/h times the `m_ForwardSpeedModifier` of its wing data asset (1.0 in the game),
  cut off at the vehicle's `m_TerminalVelocitySpeed` (250 in the game): a modifier of 2 flew 249.9, a modifier of 3 with the cap at 600 flew 404.
  Nothing else moved it (not the config's `m_MaxSpeed`, not the engine row, not the inertia, not the vulture speeds), and a private copy of the asset
  assigned to the ship changed nothing: the game reads the shared asset. So the dropship's cap is raised to 500 on the ship itself, and the shared
  asset's modifier is set to 300 / 135 (top speed 300 km/h without boost, as the user asked) only while a dropship has a pilot and put back to 1.0 when it has none (or is gone). The boost counts as on
  above 1.25 times the 300 km/h top speed. NOT YET TESTED in the mod itself.
- Vulture mode, the wing sound, the thruster effect and the crane are not touched yet.

## Build history

- **Build 1:** everything ran inside the Carrier's `BeginPlay` while the world loaded. The game thread then spun at 100 % for minutes inside the
  step that loads and attaches the ship's meshes (found 2026-12-15 from `trail.log`, whose last line was `ABOUT ship ...`).
- **Build 2:** only the shapes are made in `BeginPlay` (the one thing that must happen before the vehicle's first wake). The looks follow from the
  once-a-second sweep at least 2 s later, one trail line per call, each part's collision switched off BEFORE its mesh is set. Tested by the user:
  looks good, flying collision good; no player collision, feet 30 cm up, pilot below the belly, rest height 5.8 m after a flight.
- **Build 3:** the plate under the hull (rest height 178 cm, feet on the ground, confirmed live), the hidden solid copies for the player, the
  pilot's socket origin in the cockpit, the animation controller driven by flight mode, pilot and boost.

## Crash guard and the log

Every call into the game goes through a step that writes `ABOUT <step>` to `trail.log` (in the mod's folder) before it and `OK <step>` after.
If the last line of the previous run's trail is an `ABOUT`, the game died (or hung) inside that step, and this run does nothing and says so in
`UE4SS.log`. The trail starts with a `BUILD <n>` line: a trail of another build is ignored, so a new build is a new try. Delete `trail.log` to try
again with the same build. `events.log` (this run only) holds the facts: which Carriers were converted or kept, by which path
(`BeginPlay` or `sweep`), whether the Carrier was still asleep (`asleep=true`: its physics body not built yet), what failed, and one line for
every change of the animation switches (flight mode, pilot, boost).

Each `events.log` line for a change of the switches also has the speed (`kmh`) and the config's top speed (`top`): they show whether the boost guess fits at 300 (the boost thresholds are 1.25 and 1.17 times the top speed, which holds if boost multiplies the speed; it does not if boost adds a fixed amount).

The success check for the collision: the `convert` line of `events.log` (UTC) must come BEFORE the game's `CreateAndSetupImmediatePhysics` line for
that Carrier in the game's own log. If it comes after, the ship's shapes are ignored and the Carrier flies on its old ones.

## Not done (on purpose)

The idle animation (the user has seen it: the ship bobs; he has not said when to use it), vulture mode off, the base speed, the wing sound, the
rear thruster effect, the crane button, a build-menu piece, settings, the gun and shield, the passenger seats, the ship's interior.

## Things to watch in the test

- The `peak=` in `events.log` is the highest speed since the previous line: it shows what the ship really reached against `top=`.
- After each landing the `feet of ...` line says what the levelling found: the tilt before, what was done, the tilt after. The feet should stand on
  the floor, the left and right and the front and rear at the same height.
- The boost follows the speed, so the hull and drives close a second or two after Q is pressed and open a second or two after it is released.
- The pilot's place (the cockpit), the camera (steady, behind the tail) and the prompt (at the ship's middle): confirm by eye. `events.log` writes `camera of ... moved by the game` if the game moves the camera or arm.
- The solid copies come on within a second after the pilot leaves the seat, after the mod has put the player beside the hull.

## Test

`lua5.4 Dropship/tests/dropship_test.lua` from the repository root (a fake game; every method call on a null object fails the test, as it would crash the game).
