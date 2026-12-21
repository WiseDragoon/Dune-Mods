-- Dropship: the numbers and the rules, no game calls (tested offline: tests/dropship_test.lua).
--
-- Two frames. The SHIP frame is the one the seven skeletal parts SK_SDS_* share (they all sit at one pivot, no offset, no turn):
-- its origin is at the landing gear's feet, its nose points +X (the engines, SK_SDS_Drive, are at -X), +Z up. The ROOT frame is the
-- base vehicle's root component `Chassis` (the Scout ornithopter's since 0.1.15, the Carrier's before): +X forward, the point the game's flight
-- simulation moves. The ship is laid into the root frame so the ship's middle is over the root and its feet stand on the floor when the
-- vehicle rests on its suspension.
local M = {}

-- Carriers whose persistence id (UID of their VehiclePersistenceComponent) is at least this become dropships; every older Carrier
-- stays what it is (the user's real one is 17290, the first test Carrier 21357; ids only go up).
M.FIRST_ID = 21357
-- The dressing route (the seven skeletal parts hung on every Carrier of id >= FIRST_ID, below) is OFF in this build: the parts are modules
-- now, items the player welds on with the torch (WiseCore/rows.lua, main.lua "the parts as modules"). Its code and tests stay for the
-- ship's speed, animations and landing gear, which move to the native ship.
M.DRESSING = false
-- The build of this prototype. The crash guard's trail.log carries it: a trail of another build is ignored (a new build is a new try).
-- 1: everything in BeginPlay, the game thread spun for minutes inside the ship step. 2: shapes in BeginPlay, looks 2 s later.
-- 3: the plate under the hull, solid copies for the player, the ship's animation controller, the seat in the cockpit.
M.BUILD = '29' -- 29: the Mesh catcher of 28 is gone again (a grown `Mesh` is found by the game's aim test in 2 of 141 aim points at x4 and in none at x10, KNOWLEDGE.md F3e): the ship is as in 27. 27: a line of the mod's own that strikes the game's `Mesh` or `Body` (no collider in front of them) is the Chassis or the Hull, not nothing. 26: the hidden copy of the kit Hull the mod makes for the player's collision is no Hull handle (only the Chassis was left out of the static handle search): the Hull's torch-off was never seen, its look stayed shown, the next `Body` stayed visible (the Scout's hull) and the Chassis was refused for a Hull that was gone; a torched-off part's copy stops colliding. 25: a lookup the game makes with one of the ship's own colliders (its trace struck it) is answered with that collider's part, so the Hull and the Chassis are aimed anywhere on the ship, not only at the small spots of the game's own `Body` and `Mesh`; the catcher is announced once; 24: the torch aims at the visible parts (the bone colliders block the torch's trace and decide which part the lookup gets; the Roof's handle is an invisible catcher box so the game's own test finds the ship); 23: the menu's reach is 35 m, not 70; 22: Refuel and Manage show from as far as Enter does (the ship's reach and the player's reach for the menu's lines are raised, the player's only near a dropship); 21: the hull stays open while the ship is on the ground (closing it pushed the landing gear through it) and no longer follows the player; the hidden wing previews stop blocking the player once the legs' colliders are made; the wide hulls of the drive are split in two halves, one per pod; 20: the player's collision is one collider per kit hull on the bone that carries it (they follow the animation), the menu's detection box beside the trigger shape; 19: the seat's exit ground check reaches the floor from the Mesh in the cockpit (the pilot could not get out); 18: the pilot in the cockpit (the Mesh's driver socket), the camera arm and the camera set where the game does not rewrite them, feet 5 cm higher, the colliders in the parked pose, the prompt at the ship's middle, the floor trace is WiseCore's; 17: feet on the floor by a trace, colliders follow the looks, the Scout's own small collisions off, the boxes of a dropship size, cruise 300, camera back; 16: the Hull is the game's own `Body` (a wing needs its sockets), with a hidden kit copy for its collision; 15: the Scout ornithopter is the base (the wing goes into any of the four slots, the pilot's seat and camera arm move to the cockpit, no seats and no crane to remove); 14: vulture mode off, no wing previews on a complete ship, the boost row (400 km/h); 13: the pilot's seat only, cruise 300 and boost 400, no ground blast dust, the crane refused; 12: the looks' animations (gears, drives, hull, exits) on the native route; the ship leaves assembly state when all seven parts are on. 11: the enter interactions of a dropship Carrier are allowed (the game says no while mandatory slots are empty). 10: 10: a look the game hid is shown again (the Body look came out hidden after a load); the chassis row experiment of 9 dropped (no result). 8: 8: the parts' components lowered to the ship's place (nativeShift). 7: every look at the finest detail level, the Chassis part gets a collision copy and the Carrier's chassis lets the player through. 6: 6: the Hull on the front-left slot (the wings hang on it), the chassis row names read right. 4: the parts as modules (WiseCore/rows.lua), the dressing route off. 5: all seven parts (the chassis from the module list), handles hidden with their children
-- the Scout ornithopter's blueprint (BP_LightOrnithopter_Choam_C); the Carrier and the Medium ornithopter share the base class and are left alone
M.CLASS_PREFIX = 'BP_LightOrnithopter'
-- the blueprint function every ornithopter runs when it starts (its class loads with the first one)
M.BEGIN_PLAY = '/Game/Dune/Systems/Vehicles/Blueprints/BaseClasses/BP_OrnithopterBase.BP_OrnithopterBase_C:ReceiveBeginPlay'
-- the C++ class all ornithopters share: always loaded, so a new object of it can be waited for (its blueprint class is loaded by then)
M.ORNITHOPTER = '/Script/DuneSandbox.DuneOrnithopter'

M.PARTS = { 'Body', 'Chassis', 'Cockpit', 'Drive', 'Hull', 'Locomotion', 'Roof' }
local MESH = '/Game/Dune/Vehicles/FlyingVehicles/DropShip/SardaukarFaction/Mesh/SK_SDS_'
function M.meshPath(part) return MESH .. part .. '.SK_SDS_' .. part end

-- The ship's animation controller (an animation blueprint class). Its six switches play the ship's own animations, several at once:
-- bExtendGears, bOpenDrives, bOpenHull, bOpenExit_L, bOpenExit_R, bIdle (all off = everything closed and retracted).
M.ANIM_CLASS = '/Game/Dune/Vehicles/FlyingVehicles/Dropship/SardaukarFaction/Mesh/AB_SDS_DropShip.AB_SDS_DropShip_C'

-- The solid copies the player collides with: the kit's static meshes, same shapes and same bounds as the skeletal parts, with the
-- convex hulls the skeletal parts lack in the game's own settings (a skeletal part with the Carrier's collision profile and its physics
-- asset did NOT block the player, measured 2026-12-15). Hidden; one per part (the static kit spells LocoMotion with a capital M).
local SOLID = '/Game/Dune/Environment/SetDressing_Vehicles/Meshes/Dropship/SardaukarFaction/Meshes/SM_Env_Prop_Veh_SDS_'
M.SOLIDS = { Body = 'Body_01', Chassis = 'Chassis_01', Cockpit = 'Cockpit_01', Drive = 'Drive_01', Hull = 'Hull_01', Locomotion = 'LocoMotion_01', Roof = 'Roof_01' }
function M.solidPath(part) return SOLID .. M.SOLIDS[part] .. '.SM_Env_Prop_Veh_SDS_' .. M.SOLIDS[part] end

-- The parts as modules. A module row with a static kit mesh (WiseCore/rows.lua) makes the game build a static component with that mesh,
-- named like the slot, with decal components `<slot>_MeshDecals_<n>`: the handle the torch aims at. (The Chassis and the Hull have no such row: their
-- handle is the game's own skeletal component, M.OWN.) The part a mesh name stands for:
local PART_OF = {}
for part, tail in pairs(M.SOLIDS) do PART_OF['SM_Env_Prop_Veh_SDS_' .. tail] = part end
function M.partOfStatic(meshName) return type(meshName) == 'string' and PART_OF[meshName] or nil end
-- The game also builds a hidden `<slot>_None_ShadowProxyMesh` that carries the module row's weapon-collision mesh, which rows.lua sets to the same
-- kit mesh: it is not the handle (the real component and its decals would stay visible on top of the look).
function M.isProxy(name) return type(name) == 'string' and name:sub(-16) == '_ShadowProxyMesh' end
-- Is `name` a decal component the game made for the handle called `handle`?
function M.isDecalOf(handle, name)
    return type(handle) == 'string' and type(name) == 'string' and name:sub(1, #handle + 12) == handle .. '_MeshDecals_'
end
-- What to do with a part's look (the skeletal part shown where the handle is): from whether the Carrier has a handle for it, whether its
-- look is made, and whether the look is shown. A look is never destroyed (destroying a live component crashed the game before).
function M.lookAction(handled, made, shown)
    if handled then
        if not made then return 'make' end
        if not shown then return 'show' end
    elseif made and shown then
        return 'hide'
    end
    return nil
end
-- The Chassis part has no module row of its own to edit: its item (WiseCore/rows.lua) deploys a new Scout, whose chassis module is the game's
-- tier-7 row. The Scout's own skeletal `Mesh` (its chassis, the component every other part hangs under) is that part's handle; the look takes
-- the same place as the others (the socket the game hangs every module on).
M.CHASSIS_ROW = 'OrnithopterLightChassis_7'
M.HULL_ROW = 'OrnithopterLightHullBack_7'
-- The parts whose handle is the game's own skeletal component, not a static kit mesh of ours: the part's module row (a vehicle has the part when its module
-- list holds the row) and the component: the Chassis is the Scout's own `Mesh` (a constant name), the Hull the skeletal component with the game's hull mesh,
-- whatever its name (a real Scout's is `Body_Custom_skeletal`; the name of one the game builds from the tier-7 row was not seen before 0.1.16's first test).
-- The Hull's is what the wings need: a wing picks its slot by the sockets WingFL, WingFR, WingBL and WingBR of the hull component, and the static kit hull
-- has none (the torch said "Could not determine ModuleID", 2026-12-16), so the Hull row has no kit mesh. Both are hidden, and a hidden copy of the kit part
-- carries the collision (main.lua).
M.OWN = { Chassis = { row = M.CHASSIS_ROW, comp = 'Mesh' }, Hull = { row = M.HULL_ROW, skeletal = 'SK_COL_Body' } }
M.OWN_PARTS = { 'Chassis', 'Hull' } -- (in this order)
-- The game's previews of the empty slots (`<slot>_Preview`) carry the slot's mesh too: they are no handle.
function M.isPreview(name) return type(name) == 'string' and name:sub(-8) == '_Preview' end
M.CHASSIS_TABLE = 'CDT_BaseVehicleModules' -- the table a vehicle's module list counts its rows in (ModuleRowIdx: the row's place in it, from 0)
M.MODULE_SOCKET = 'Body'
-- The game's question "may this be done now" for every interaction the player looks at (polled many times a second while a vehicle is in view). For the enter
-- interactions of a vehicle that lacks a mandatory module (the dropship has 7 of the Scout's 11 slots) the answer is no, which hides "Enter"
-- next to the menu; forcing it to yes lets the player in (tried live 2026-12-16 on the test Carrier).
M.CAN_ACTIVATE = '/Script/DuneSandbox.Interaction:CanActivateInteraction'
-- Does an interaction class let the player into the ship (the vehicle's own enter interaction and the pilot seat's)? The Scout has the pilot's seat only.
function M.isEnter(className)
    return className == 'EnterVehicleInteraction' or className == 'BP_EnterDriverSeatInteraction_C'
end
-- The ground blast: Niagara systems the Scout makes under its wings (NS_VFX_Veh_OrniLight_GroundBlast, two on a complete Scout, read in game 2026-12-16)
-- that throw dust around the ship while it flies low. Hidden on a dropship.
function M.isDust(assetName) return type(assetName) == 'string' and assetName:find('GroundBlast', 1, true) ~= nil end
-- The vulture mode (Left Shift): an input action of the pilot's mapping context. The game copies the contexts' mappings into the player's input
-- (DunePlayerInput.EnhancedActionMappings: action, key, ...) when a vehicle is entered; blanking the key of the copy (the name 'None') while a dropship
-- has its pilot switches the toggle off, and the game's own copy is rebuilt from the assets at the next entry (read and tried in game 2026-12-16:
-- Shift did nothing after it; both the keyboard and the gamepad entries).
M.VULTURE_ACTION = 'IA_VehicleFlyingToggleVulture'
M.NO_KEY = 'None'
M.PAWN_CHANNEL = 2 -- the collision channel of the player's character (ECC_Pawn); response 0 = ignore
-- Where the game hangs the modules: on the vehicle's Mesh socket `Body`, which stands at (100, 0, 300) in the Mesh's frame (read in game 2026-12-16: the
-- Mesh at world 5124 and the socket at 5424 on the ship the Scout chassis row builds; a loaded Scout's is 2.3 m up; the Carrier's 5 m), and the Mesh is put at
-- MESH_PLACE (below, the root frame: the Scout's own is (150, 0, -112), the Carrier's -152 up). A ship's parts hung there float up and forward, so the parts'
-- components are moved to the place the dressing route gave the ship (`offset`: its middle over the root, its floor at REST_Z under the root), plus
-- NATIVE_LIFT: the landing gear's feet stand that far under the part's pivot when the clock stops with the gears out (measured 2026-12-16: 71.6 to 72 cm,
-- all 20 tips). That is only where the looks start: the feet are put on the floor by a trace (main.lua, levelFeet), whatever these numbers say.
M.BODY_SOCKET = { X = 100, Y = 0, Z = 300 }
M.NATIVE_LIFT = 72
-- The shift (cm, in the socket's frame) from the game's module place to the ship's.
function M.nativeShift()
    local o, m, b = M.offset(), M.MESH_PLACE, M.BODY_SOCKET
    return { X = o.X - m.X - b.X, Y = o.Y - m.Y - b.Y, Z = o.Z - m.Z - b.Z + M.NATIVE_LIFT }
end
-- the Carrier's own collision profile for its visible parts
M.SOLID_PROFILE = 'VehicleMeshes'

-- Measured in game (2026-12-15): the parts' bounds. x -1996..4646 (Body to Roof), half width 1020 (Drive), feet z 2 (Locomotion),
-- belly z 73 (Hull), top z 1701 (Roof). The finished ship mesh is 6679 x 2041 x 1628 cm.
M.SHIP = { minX = -1996, maxX = 4646, halfY = 1020, feetZ = 2, topZ = 1701 }
-- A dropship on a flat floor rests with its root this high above it: 174.4 cm, a line trace straight down under the landed Scout-based ship (2026-12-16;
-- a complete Scout measured 103.1, the Carrier ship 178.1). The user's first Scout test found the ship 1.1 m too high with 108.5 here (the feet 154 cm
-- over the floor): the ship rests 71 cm higher than a Scout.
M.REST_Z = 174.4
-- the game's cap for a vehicle's bounds (dw.ImmediatePhysics.MaxVehicleBounds)
M.MAX_BOUNDS = 7000

-- The interaction area (the box the crosshair has to meet before the prompt and the radial menu come up) and the trigger shape of a vehicle are the
-- vehicle's own: a Scout's is 3.5 x 1.2 x 1.3 m around its root (half-sizes; its trigger 5 x 1.2 x 1.2 m), a Carrier's 8 x 6 x 2.8 m (its trigger 15 x 7.5 x 3 m), and a Carrier ship was usable from a
-- long way off while the Scout ship needed the player at the middle of its belly (the user's first Scout test, 2026-12-16). Both boxes take the ship's
-- size (the root frame: the ship's middle over the root, its floor REST_Z under it). `half` and `at` are cm.
M.INTERACT_BOXES = { 'VehicleInteractionComponentAutoBoxCollision', 'TriggerShape' }
-- The interaction component the prompt and the radial menu hang on (the game puts the prompt at it: the user's 0.1.17 test had it under the ship's belly, next to
-- the character, because the Scout's own is 3.2 m ahead of the root and 85 cm up, and the detection box is its child). It goes to the middle of the ship, the
-- box on it. The trigger shape is the root's child and takes the ship's middle itself.
M.INTERACT_POINT = 'VehicleInteractionComponent'
-- The detection box is the component's child and sits where the Scout's own does, relative to it: 3.2 m ahead and 85 cm up (that is where it stood in the 0.1.17 test,
-- which had no "only Enter" menu). With it at 0, as in the 0.1.18 test, it and the trigger shape were two boxes of the same size at the same place, and the menu
-- sometimes showed only Enter (Manage and Refuel come from the detection box; the trigger shape gives Enter).
M.INTERACT_BOX_AT = { X = 320, Y = 0, Z = 85 }
-- The game offers a vehicle's menu lines (Refuel, Manage) only while the player is within the SMALLER of two reaches of the vehicle's detection box: the interaction component's own
-- (`InteractableBaseComponent.m_MaxInteractionDistance`: a Scout's 300 cm, a Carrier's 500, a container's 1500) and the player's (`PlayerInteractionComponent.m_InteractionMaximumDistance`, 500).
-- Read in game 2026-12-17 with the player 19 m from the box: the lines stayed "no" with either reach raised alone and turned "yes" with both (7000 and 4000; 0.1.22 used 7000 for both and the user
-- found 70 m far too much). The floating prompt and Enter (the hook in main.lua answers yes to the enter lines whatever the distance) reach 25 m. So both reaches go to INTERACT_REACH, a little more than
-- that: the ship's for good, the player's only while a dropship is near (main.lua, playerReach), because it is the player's for every other piece too.
M.INTERACT_REACH = 3500 -- 0.1.23: half of 0.1.22's, at the user's word
M.PLAYER_REACH = 500 -- the game's own value of the player's, put back when no dropship is near
-- "A dropship is near": the player is within this many cm of its actor (the same reach).
M.INTERACT_NEAR = M.INTERACT_REACH
function M.nearShip(here, origin)
    local dx, dy, dz = here.X - origin.X, here.Y - origin.Y, here.Z - origin.Z
    return dx * dx + dy * dy + dz * dz <= M.INTERACT_NEAR * M.INTERACT_NEAR
end
function M.interactBox()
    local o = M.offset()
    local s = M.SHIP
    return {
        half = { X = (s.maxX - s.minX) / 2, Y = s.halfY, Z = (s.topZ - s.feetZ) / 2 },
        at = { X = o.X + (s.minX + s.maxX) / 2, Y = 0, Z = o.Z + (s.feetZ + s.topZ) / 2 },
    }
end

-- the ship's pivot in the root frame: the ship's middle over the root, its feet on the floor
function M.offset()
    return { X = -(M.SHIP.minX + M.SHIP.maxX) / 2, Y = 0, Z = -(M.REST_Z + M.SHIP.feetZ) }
end

function M.toRoot(p)
    local o = M.offset()
    return { X = p.X + o.X, Y = p.Y + o.Y, Z = p.Z + o.Z }
end

-- The collision the game's own simulation gets, in the root frame. The simulation holds the ship over the floor with the lowest point
-- of these shapes: a Carrier's own lowest shape is 90 cm under its root, and a ship whose box started 4 m up rested 5.8 m high
-- (measured 2026-12-15). So one thin PLATE, as wide and as long as the ship's hull, 20 cm thick, its bottom where the Carrier's own
-- bottom is: the ship rests at the normal height, and the plate is what the simulation hits in flight. Boxes are the one shape kind
-- proven to join the simulation. 120 cm narrower than the ship each side.
M.HULL_PLATE = { centreZ = 10, halfZ = 100 }
function M.shapes()
    local s = M.SHIP
    local mid = { X = (s.minX + s.maxX) / 2, Y = 0, Z = 0 }
    local at = M.toRoot(mid)
    at.Z = M.HULL_PLATE.centreZ
    return {
        { name = 'DropshipHull', loc = at, half = { X = (s.maxX - s.minX) / 2, Y = s.halfY - 120, Z = M.HULL_PLATE.halfZ } },
    }
end

-- The Carrier's own simulation shapes are switched off (their names): the ship's replace them.
M.OWN_SHAPES = { 'Chassis', 'ImmediatePhysicsLeftCollision', 'ImmediatePhysicsRightCollision', 'ImmediatePhysicsBodyCollision' }

-- The Carrier's own look hangs under `Mesh`; its scale goes this small, which hides it. The pilot (and the camera, and the lights) hang
-- on `Mesh`'s sockets: they all collapse onto its origin, so the origin goes into the cockpit (root frame) instead of staying below the belly.
M.HIDE_SCALE = 0.001
M.MESH_AT = { X = -225, Y = 0, Z = 505 }
-- The pilot's character hangs on the Scout Mesh's socket Attachment_Driver_01 (read in game 2026-12-16: 318.4 ahead, 0 aside, 172.8 up of the Mesh's origin), and
-- moving the pilot seat component does nothing for it. The Carrier ship had the pilot in the cockpit because its Mesh was shrunk to nothing (every socket on
-- the origin) and put at MESH_AT. The Scout's Mesh keeps its size (the modules hang on it), so the Mesh goes where its driver socket lands on MESH_AT. The
-- modules and the other things under the Mesh follow it, and nativeShift takes that out again for the parts.
M.DRIVER_SOCKET = { X = 318.4, Y = 0, Z = 172.8 }
M.MESH_PLACE = { X = M.MESH_AT.X - M.DRIVER_SOCKET.X, Y = M.MESH_AT.Y - M.DRIVER_SOCKET.Y, Z = M.MESH_AT.Z - M.DRIVER_SOCKET.Z }
-- The Scout's pilot seat is at its root (-27, 0, -3): inside the belly of a ship whose cockpit is high and forward. The seat goes to the place it has on the Carrier
-- ship (5.5 m ahead of the root, 1.5 m to the left and 2.8 m up, the root frame; the game's interaction with the seat may look at it, the pilot does not).
-- How far under each exit socket the game looks for ground when a landed pilot wants out (the seat's m_ExitLocationGroundCheckDepth, 500 cm in the game). The seat's two
-- exit sockets, ExitSeatSocket_01 and _02, hang on the Mesh, which stands in the cockpit now: read live (0.1.18 test) they were 442 and 797 cm over the ship's root, and
-- the floor is 174 cm under the root, 617 and 971 cm under the sockets, so the game's 500 found no ground and the landed pilot could not get out (the seat's
-- m_SeatExitStatus stayed 1, no exit socket chosen). 1500 reaches both with room for a slope; the user tried it in game (0.1.19 test): out of a landed ship, and out of
-- one in the air. Leaving a ship in the air is the game's own behaviour (the user's recording of a Scout at 507 m), not something this number allows.
M.EXIT_GROUND_DEPTH = 1500
M.SEAT_AT = { X = 547, Y = -147, Z = 283 }
-- The camera arm's pivot: 2.2 m ahead of the root and 4 m up (the root frame, the Carrier ship's place). The game puts the arm back at the vehicle's
-- m_InitialSpringarmLocation (a place in the Mesh's frame) each time the pilot gets in, so that property is what is written, with the arm itself.
M.ARM_AT = { X = 215, Y = 0, Z = 398 }
function M.armPlace()
    return { X = M.ARM_AT.X - M.MESH_PLACE.X, Y = M.ARM_AT.Y - M.MESH_PLACE.Y, Z = M.ARM_AT.Z - M.MESH_PLACE.Z }
end
-- The game gives a Scout's camera arm a length that fits a Scout (1250 cm read while flying the ship, 2026-12-16), and the ship is 66 m long: the camera sat
-- inside its hull (the user's first Scout test). The camera component itself goes this far back along the view axis (its place in the arm's end socket, which the
-- game leaves 0). The first try, 0.1.17, wrote the arm's socket offset every second and the game wrote it back: the camera went back and forth.
M.CAMERA_BACK = 3000

-- The speed. Measured 2026-12-16 with a speed log (tools of the session, scratchpad/lab): a Carrier flies 135 km/h times the FORWARD
-- modifier of its wing data asset (1.0 in the game), cut off at the vehicle's m_TerminalVelocitySpeed (250 in the game: a modifier of 2
-- flew 249.9, of 3 with the cap at 600 flew 404). Nothing else moved it: not the config's m_MaxSpeed (300 here), not the engine's row,
-- not the inertia, not the vulture speeds. The ship's own copy of the asset, assigned to its config, changed nothing either: the game
-- reads the shared asset, so its modifier is raised only while somebody flies a dropship (see main.lua, wing).
M.BASE_SPEED = 135 * 1.1    -- (the Scout's own extra factor: the cruise setting 300 flew 316 to 332 in the first Scout test, 2026-12-16, 332 / 300 = 1.1)
M.TOP_SPEED = 300           -- the dropship's top speed without boost, as the user asked (km/h as the game counts them, GetSpeedInKilometersPerHour)
M.FORWARD = M.TOP_SPEED / M.BASE_SPEED
M.WING_NORMAL = 1.1         -- the shared asset's modifier in the game (LocMod_LightOrnithopter_Forward_6: the Scout's, read 2026-12-16; the Carrier's was 1.0)
M.TERMINAL_SPEED = 400      -- the dropship's cap, which is the boosted speed the user asked for (the boost alone would take 300 to about 400 or more)

-- ---- the animations ---------------------------------------------------------------------------------------------------
-- The game's flight modes (the Carrier's animation blueprint has them as `FlightMode`): 1 Landed, 2 StandBy (on the ground, and low
-- over it), 3 DragonFly, 4 Vulture, 5 Malfunction, 6 Dive. Read from the Carrier's own animation instance, which the game keeps current.
M.LANDED, M.STANDBY = 1, 2
local FLYING = { [3] = true, [4] = true, [5] = true, [6] = true }
function M.flying(mode) return FLYING[mode] == true end

-- Boost (the Q key, a toggle) leaves no state that can be read: not in the ship's properties, not in its animation, not in its input.
-- It shows in the speed: a DragonFly Carrier tops out at 135 km/h, boosted it reaches 180 to 200 (measured 2026-12-15, 40 to 50 % over).
-- So the boost counts as on above the cruise speed times BOOST_ON, and off again below the cruise speed times BOOST_OFF.
M.BOOST_ON, M.BOOST_OFF = 1.25, 1.17
function M.boosting(was, mode, kmh, cruise)
    if mode ~= 3 or type(kmh) ~= 'number' then return false end
    local top = type(cruise) == 'number' and cruise > 0 and cruise or M.TOP_SPEED
    if was then return kmh >= top * M.BOOST_OFF end
    return kmh >= top * M.BOOST_ON
end

-- The user's plan (2026-12-15), as what each switch of the controller is:
--   landing: gears out, drives closed, both exits open        taking off: gears in, drives open, both exits closed
--   boost on: hull closed, drives closed                      boost off: hull open, drives open
-- The hull does not follow the player (user, 2026-12-17): the closing hull plates push the landing gear through them, so the hull is open whenever the
-- ship is not boosting, on the ground included, and nothing plays when the player gets in or out. (Boost happens in the air only, with the gears in.)
-- The idle switch stays off: the user has seen the idle animation (the ship bobs in the air) and has not asked for it yet.
function M.flags(mode, boost)
    local flying = M.flying(mode)
    local grounded = not flying
    return {
        bExtendGears = grounded,
        bOpenExit_L = grounded,
        bOpenExit_R = grounded,
        bOpenDrives = flying and not boost,
        bOpenHull = not boost,
        bIdle = false,
    }
end
function M.sameFlags(a, b)
    if a == nil or b == nil then return false end
    for k, v in pairs(a) do if b[k] ~= v then return false end end
    return true
end

-- The controller bobs the ship while its clock runs (idle hover, also under the other switches) and a change takes 3 s to play (the
-- gears 2.92 s). So the clock runs after every change just long enough to finish it, then stops: the ship stands still. The first
-- setting after the ship is built runs fast, so a ship does not open its exits and lower its gears in front of the player at load.
M.CLOCK = { play = 1, fast = 20, stopped = 0, seconds = 4, fastSeconds = 1 }

-- ---- the old copies in the parked pose --------------------------------------------------------------------------------
-- The static kit meshes (the handles the torch aims at, and the hidden copies of the Chassis and the Hull) are in the kit's pose: the ship OPEN (roof raised and
-- slid back, cockpit up, hull plates and drive pods wide). The looks stand in the parked pose (gears out, exits open, drives and hull closed). Since 0.1.20 the
-- player does not collide with these copies (the colliders on the bones, above, follow the looks): they are the torch's targets, and the player's collision of
-- a part whose bone colliders could not be made. One shift for a whole part is what a static mesh can have, so they stand roughly where the part's bones are:
-- measured 2026-12-16 on the parked ship, the 133 bones of the skeleton against the same bones in the bind pose (the open ship, which the five
-- BP_Cinematic_use_only__Dropship actors show), in the ship frame, mean by part (cm, x forward, z up): the roof bones dx -222 (-403 to -138), dz -389 (-415 to -334);
-- the cockpit shell (cockpit, both arms, the four wing bones) dz -152, dx -4 to -6; the hull plates dx -7, dz -22; the exits and hatches dz -14 (-28 to -4); the
-- legs dz -12 (-35 to +6); the drives dz +5; the body dz -7. All of them also sit 6 to 11 cm back on x and y. (The hull plates slide in by up to 3 m and the drive
-- pods by 4.6 m: no shift does that; the bone colliders do.)
M.PARKED = {
    Roof = { X = -222, Y = 0, Z = -389 },
    Cockpit = { X = -5, Y = 0, Z = -152 },
    Hull = { X = -7, Y = 0, Z = -22 },
    Chassis = { X = -8, Y = 0, Z = -14 },
    Locomotion = { X = -10, Y = 0, Z = -12 },
    Drive = { X = -6, Y = 0, Z = 5 },
    Body = { X = 0, Y = 0, Z = -7 },
}

-- ---- the landing gear on the floor ------------------------------------------------------------------------------------
-- The controller's idle sway tilts the whole skeleton a little, and the clock stops at a random point of it: measured 2026-12-15, the feet
-- stood on a plane tilted 1.4 degrees to the right and 0.4 nose-down, so the right and front feet sank ~20 cm into the floor and the left and
-- rear ones stood in the air (the 20 end bones of the feet, named ...Foot...02, lay on that plane to within 3 cm: a rigid tilt, not a leg
-- difference). Levelling: measure those bones in the ship's frame relative to the part pivot, fit a plane z = dz + b x + c y, turn the seven parts
-- the other way about their pivot (they all sit at one), then lift them until the plane is at TIP_Z over the pivot. (The plane's height over the pivot
-- in that same measurement was -0.3 cm with the parts at their normal place, and the feet were on the floor then.)
-- The soles are below the foot bones (the tips): the user's 0.1.17 test had the ship 5 cm too low with the bones on the floor. So the bones stand FEET_OVER cm over
-- the floor, by the trace and in the plane's own height alike (TIP_Z).
M.FEET_OVER = 5
M.TIP_Z = M.FEET_OVER
-- The floor trace's largest correction (cm): a bigger one means the trace met something else than the floor (a roof 3 m over the feet, a hole under them).
M.MAX_FLOOR_STEP = 400
function M.isFootTip(name)
    return type(name) == 'string' and name:find('Foot', 1, true) ~= nil and name:sub(-3) == '_02'
end

-- Offset d (world, cm) as seen from the ship: its forward, right and up parts. rot: the ship's rotator (degrees), the game's convention
-- (positive pitch lifts the nose, positive roll lowers the right side).
function M.toShip(rot, d)
    local y, p, r = math.rad(rot.Yaw or 0), math.rad(rot.Pitch or 0), math.rad(rot.Roll or 0)
    local cy, sy, cp, sp, cr, sr = math.cos(y), math.sin(y), math.cos(p), math.sin(p), math.cos(r), math.sin(r)
    local fwd = { cp * cy, cp * sy, sp }
    local rgt = { cy * sp * sr - sy * cr, sy * sp * sr + cy * cr, -cp * sr }
    local up = { -(cy * sp * cr + sy * sr), cy * sr - sy * sp * cr, cp * cr }
    return {
        x = d.X * fwd[1] + d.Y * fwd[2] + d.Z * fwd[3],
        y = d.X * rgt[1] + d.Y * rgt[2] + d.Z * rgt[3],
        z = d.X * up[1] + d.Y * up[2] + d.Z * up[3],
    }
end

-- Least-squares plane z = dz + b*x + c*y through points {x, y, z}; nil with fewer than 3 or when they lie on a line.
function M.plane(points)
    local n, sx, sy, sz, sxx, sxy, syy, sxz, syz = #points, 0, 0, 0, 0, 0, 0, 0, 0
    for _, q in ipairs(points) do
        sx, sy, sz = sx + q.x, sy + q.y, sz + q.z
        sxx, sxy, syy = sxx + q.x * q.x, sxy + q.x * q.y, syy + q.y * q.y
        sxz, syz = sxz + q.x * q.z, syz + q.y * q.z
    end
    local function det(a, b, c, d, e, f, g, h, i) return a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g) end
    local D = det(n, sx, sy, sx, sxx, sxy, sy, sxy, syy)
    if n < 3 or math.abs(D) < 1e-9 then return nil end
    return {
        dz = det(sz, sx, sy, sxz, sxx, sxy, syz, sxy, syy) / D,
        b = det(n, sz, sy, sx, sxz, sxy, sy, syz, syy) / D,
        c = det(n, sx, sz, sx, sxx, sxz, sy, sxy, syz) / D,
    }
end

-- The turn (degrees: pitch, roll) that takes a plane with slopes b (along the nose) and c (to the right) level: a pitch of P lifts a point
-- at x by P*x, a roll of R lowers one at y by R*y (small angles), so P = -b and R = c. sign -1 is the other convention, tried if this one does not work.
function M.levelTurn(plane, sign)
    sign = sign or 1
    return { pitch = sign * -math.deg(math.atan(plane.b)), roll = sign * math.deg(math.atan(plane.c)) }
end
-- How tilted a plane is (slopes added), to tell whether a turn helped.
function M.tilt(plane) return math.abs(plane.b) + math.abs(plane.c) end
M.LEVEL_OK = 0.002 -- below this (0.1 degrees each way, 4 cm over the ship's width) the ship counts as level

-- ---- the player's collision -------------------------------------------------------------------------------------------
-- The game will not let the pilot out of a seat while the solid copies are on (they surround the exit; measured 2026-12-15, the exit
-- worked the moment they went off): they are on while nobody drives, off while somebody does.
function M.solidsOn(pilotIn) return pilotIn ~= true end

-- ---- the player's collision on the bones -------------------------------------------------------------------------------
-- The skeletal parts have no collision of their own (their physics assets hold no bodies, read in game 2026-12-16), and the kit's static copies are the
-- OPEN ship's, which one shift per part cannot bring to the parked ship. What follows the animation is a collider attached to a BONE of the part's look: the
-- game moves it with the bone every frame, whatever the pose. So every convex hull of the kit mesh (159 of them, the only collision data there is) becomes
-- a ProceduralMeshComponent on the bone that carries it, its vertices written in that bone's own frame as the bone stands in the open pose (the pose the hulls
-- were made in): there they land where the kit has them, and wherever the bone goes they go (tried in game 2026-12-16 on the roof's hull: "spot on").
local HERE = debug.getinfo(1, 'S').source:sub(2):match('^(.*)/[^/]+$') or '.'
M.BONES = dofile(HERE .. '/bones.lua') -- bone = { x, y, z, qx, qy, qz, qw }, generated (tools/dropship_bones.lua)
M.BLOCK = 2 -- the collision response "block" (0 is ignore)
-- The channels the game's stand-ins (the parts' handles) block besides the player's: the visibility and camera traces, the physics body, and the game's own (read
-- in game 2026-12-17 on every handle). The bone colliders block the player's channel and these, so the ship is solid to the same traces it was, in the right
-- places; the stand-ins let all of them through once their part's colliders are all made (the torch's aim below is a visibility trace, 3).
M.TRACE_CHANNELS = { 3, 4, 5, 9, 10, 11, 12, 17, 18, 20, 25, 26 }
M.HULL_BUDGET = 10 -- colliders made per pass: a hundred convex meshes cooked at once would be a hitch at the load

-- The bones whose parts' hulls they may carry: a part's own bones (the Roof look's skeleton has all 133, but only these move that part's pieces).
local FAMILY = {
    Roof = function(n) return n:sub(1, 5) == 'Roof_' or n == 'Tip' end,
    Cockpit = function(n) return n:sub(1, 7) == 'Cockpit' or n == 'Camera' end,
    Hull = function(n) return n:sub(1, 6) == 'Hull_F' or n == 'Body' end,
    Drive = function(n) return n:sub(1, 5) == 'Drive' end,
    Chassis = function(n) return n:sub(1, 14) == 'Chassis_Hatch_' or n:sub(1, 6) == 'hatch_' or n:sub(1, 5) == 'Exit_' or n == 'Gears' end,
    Locomotion = function(n) return n:find('_Leg_', 1, true) ~= nil end,
    Body = function(n) return n == 'Body' end,
}
local BONE_NAMES = {}
for name in pairs(M.BONES) do BONE_NAMES[#BONE_NAMES + 1] = name end
table.sort(BONE_NAMES)

local MIDDLE = 20 -- cm: what is within this of the ship's centre line is on it
local function sideOfY(y) return y < -MIDDLE and 'L' or (y > MIDDLE and 'R' or 'C') end
local function sideOfBox(box)
    if box.maxY <= MIDDLE then return 'L' end
    if box.minY >= -MIDDLE then return 'R' end
    return 'C'
end
local function boxDistance(p, box)
    local dx = math.max(box.minX - p[1], 0, p[1] - box.maxX)
    local dy = math.max(box.minY - p[2], 0, p[2] - box.maxY)
    local dz = math.max(box.minZ - p[3], 0, p[3] - box.maxZ)
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end
local function centreDistance(p, box)
    local dx, dy, dz = (box.minX + box.maxX) / 2 - p[1], (box.minY + box.maxY) / 2 - p[2], (box.minZ + box.maxZ) / 2 - p[3]
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end
local TIE = 25 -- cm: bones this close to the nearest one (by the hull's box) are told apart by their distance to the hull's middle

-- The bone that carries a hull of `part`, from the hull's box (minX..maxZ, the open pose). The nearest bone of the part's own, on the hull's side of the ship
-- or on the centre line; a hull across the centre line is one piece of the kit, which the authors would have made as a mirrored pair had it been two, so it
-- goes to a bone on the centre line. Bones that are as near (TIE) are told apart by the hull's middle: the three hull plates share one x. Where the part has
-- no such bone the body's.
function M.hullBone(part, box)
    local belongs, side = FAMILY[part], sideOfBox(box)
    if not belongs then return 'Body' end
    local best, bestC
    local nearest = math.huge
    local found = {}
    for _, name in ipairs(BONE_NAMES) do
        local b = M.BONES[name]
        local s = sideOfY(b[2])
        if belongs(name) and (side == 'C' and s == 'C' or side ~= 'C' and (s == side or s == 'C')) then
            local d = boxDistance(b, box)
            found[#found + 1] = { name = name, d = d, c = centreDistance(b, box) }
            if d < nearest then nearest = d end
        end
    end
    for _, f in ipairs(found) do
        if f.d <= nearest + TIE and (best == nil or f.c < bestC) then best, bestC = f.name, f.c end
    end
    return best or 'Body'
end

-- A point of the open ship (the hulls' frame) in a bone's own frame: the bone's turn undone (its quaternion's conjugate) after its place is taken off.
function M.boneLocal(bone, p)
    local b = M.BONES[bone]
    local x, y, z, w = -b[4], -b[5], -b[6], b[7]
    local vx, vy, vz = p.X - b[1], p.Y - b[2], p.Z - b[3]
    local tx, ty, tz = 2 * (y * vz - z * vy), 2 * (z * vx - x * vz), 2 * (x * vy - y * vx)
    return { X = vx + w * tx + (y * tz - z * ty), Y = vy + w * ty + (z * tx - x * tz), Z = vz + w * tz + (x * ty - y * tx) }
end

-- A hull that spans the ship cannot follow bones that slide apart. The Drive's pods slide in about 470 cm each when the drives close (read in game 2026-12-17:
-- Drive_L_01 / Drive_R_01 from y -478 / 478 to about 20 / 50, their children with them), and the centre bone `Drives` stays: the kit's widest hull (2038 cm,
-- from pod to pod) on `Drives` stayed at its open width, a ledge about 300 cm past each closed pod, which is the user's "the collision of the drive is still the
-- open pose" (0.1.20 test). A hull of a part in SPLIT_WIDTH that is wider than its width is cut at the centre line and each half goes to a bone of its own side.
-- (The 1094 cm hull of the Drive's inner housing is narrower and stays whole: closed it lies inside the pods.)
M.SPLIT_WIDTH = { Drive = 1500 }

local function boxOf(verts)
    local b = { minX = math.huge, minY = math.huge, minZ = math.huge, maxX = -math.huge, maxY = -math.huge, maxZ = -math.huge }
    for _, p in ipairs(verts) do
        b.minX, b.maxX = math.min(b.minX, p.X), math.max(b.maxX, p.X)
        b.minY, b.maxY = math.min(b.minY, p.Y), math.max(b.maxY, p.Y)
        b.minZ, b.maxZ = math.min(b.minZ, p.Z), math.max(b.maxZ, p.Z)
    end
    return b
end

-- One half of a convex hull (its points) cut by the plane y = 0: the points on that side (side 1: y >= 0, side -1: y <= 0) and where every segment between a point
-- on it and a point on the other side crosses the plane. (Every such segment lies inside the hull, so the points are all in the half; the true edges' crossings
-- are among them, so none of the half is lost. Points inside the half are harmless: the collider is the convex hull of whatever points it is given.)
local function halfOf(verts, side)
    local inside, outside, out = {}, {}, {}
    for _, p in ipairs(verts) do
        if p.Y * side >= 0 then inside[#inside + 1] = p else outside[#outside + 1] = p end
    end
    for _, p in ipairs(inside) do out[#out + 1] = { X = p.X, Y = p.Y, Z = p.Z } end
    for _, a in ipairs(inside) do
        for _, b in ipairs(outside) do
            local t = a.Y / (a.Y - b.Y)
            out[#out + 1] = { X = a.X + (b.X - a.X) * t, Y = 0, Z = a.Z + (b.Z - a.Z) * t }
        end
    end
    return out
end

-- The pieces a hull is carried in: itself, or its two halves (left, right) when it has to be cut (see SPLIT_WIDTH).
function M.hullPieces(part, hull)
    local width = M.SPLIT_WIDTH[part]
    if not (width and hull.box.minY < -MIDDLE and hull.box.maxY > MIDDLE and hull.box.maxY - hull.box.minY > width) then return { hull } end
    local pieces = {}
    for _, side in ipairs({ -1, 1 }) do
        local verts = halfOf(hull.verts, side)
        if #verts >= 4 then pieces[#pieces + 1] = { verts = verts, box = boxOf(verts) } end
    end
    return pieces
end

-- The colliders of a part: one per bone that carries a hull, with those hulls' vertices in the bone's frame (list of { bone, shapes = { { {X,Y,Z}... } } },
-- by bone name). `hulls` is a list of { box = {minX..maxZ}, verts = { {X,Y,Z}... } } as the kit mesh holds them; a hull of fewer than 4 points has no volume.
function M.hullGroups(part, hulls)
    local byBone, order = {}, {}
    for _, whole in ipairs(hulls) do
        if #whole.verts >= 4 then
            for _, hull in ipairs(M.hullPieces(part, whole)) do
                local bone = M.hullBone(part, hull.box)
                local g = byBone[bone]
                if not g then
                    g = { bone = bone, shapes = {} }
                    byBone[bone] = g
                    order[#order + 1] = g
                end
                local local_ = {}
                for i, p in ipairs(hull.verts) do local_[i] = M.boneLocal(bone, p) end
                g.shapes[#g.shapes + 1] = local_
            end
        end
    end
    table.sort(order, function(a, b) return a.bone < b.bone end)
    return order
end

-- Does a part's collider stop the player? It does while the part is on the ship (its look shown) and nobody drives (as the solid copies, solidsOn).
function M.hullsOn(shown, pilotIn) return shown == true and M.solidsOn(pilotIn) end

-- ---- the torch's aim ---------------------------------------------------------------------------------------------------
-- The torch finds a part in two steps (read and tried in game 2026-12-17). The game tests the aim against the collision shapes of the parts' handles (whatever
-- channels they block) to see whether a ship is aimed at, and then asks the vehicle which module the handle it found belongs to (GetVehicleModuleFromComponent).
-- The handles are the kit's OPEN ship, standing where one shift per part puts them: the roof's is 60 to 340 cm off the closed roof's pieces and covers the
-- cockpit instead, so the torch aimed at the roof "hit and miss", at the cockpit's place when the roof was on, and at the open pose's empty places. So the mod
-- answers that question itself: the bone collider the player's own aim strikes (a line from the camera, on the visibility channel the colliders block) names the
-- part, and the lookup is given that part's handle. Where the aim strikes no collider the lookup is given a component that is no module, and the torch aims
-- at nothing. The game's test must still find some handle on the aim, or no lookup is made: the Roof's handle is made a catcher (below).
M.MODULE_LOOKUP = '/Script/DuneSandbox.DuneVehicle:GetVehicleModuleFromComponent'
M.AIM_REACH = 3000 -- cm along the camera's line

-- The end of the aim line: `reach` cm from the camera's place `from` along its turn `rot` (pitch and yaw in degrees, the engine's own).
function M.aimEnd(from, rot, reach)
    local p, y = math.rad(rot.Pitch), math.rad(rot.Yaw)
    return { X = from.X + math.cos(p) * math.cos(y) * reach, Y = from.Y + math.cos(p) * math.sin(y) * reach, Z = from.Z + math.sin(p) * reach }
end

-- What the lookup is given. `ready`: every part on the ship has all its colliders (a part that lost one keeps its old copy, which the aim line cannot tell from
-- the ship's), `handle`: the game gave one of the ship's handles or colliders (a collider is what the game's own trace struck, the handle what its geometry test
-- found; no other component asks as the torch does), `part`: the part whose collider the mod's line (for a handle) or the game's trace (for a collider)
-- struck, or nil, `others`: some other part than the Chassis is on the
-- ship. The Chassis is the base the others are welded on: the game lets it be torched off only when nothing else is on the ship (the user, on the vanilla Scout), so
-- while other parts are on, the Chassis is not offered. 'part' = give that part's handle, 'nothing' = give a component that is no module, nil = leave the game's choice.
function M.torchChoice(ready, handle, part, others)
    if not (ready and handle) then return nil end
    if part == 'Chassis' and others then part = nil end
    return part and 'part' or 'nothing'
end

-- The catcher: the game asks only when its test finds a handle on the aim, and the open-pose handles leave most of the closed ship out. So, on foot and once
-- the Roof's colliders are all made (the handle lets everything through by then), the Roof's handle is scaled up and moved until its shapes cover the whole ship
-- (CATCH: found by hand in game 2026-12-17, "a really good fit", the scaled hulls hold the colliders' bones). `at` is where its origin goes, from the ship's
-- place (the base the handles are counted from) plus the lift, the way the poses (PARKED) are. While somebody drives it is put back: its size is the ship's, but
-- the game caps a vehicle's bounds, and the boost's exhaust hangs under it. Its own part is still told by the colliders.
M.CATCH = { scale = { X = 3.2, Y = 3.2, Z = 5.0 }, at = { X = -3404.69, Y = -713.8, Z = -4842.0 } }
function M.catcherAt(base, lift) return { X = base.X + M.CATCH.at.X, Y = base.Y + M.CATCH.at.Y, Z = base.Z + M.CATCH.at.Z + lift } end
function M.isCatching(scale) return type(scale) == 'table' and type(scale.X) == 'number' and math.abs(scale.X - M.CATCH.scale.X) < 0.01 end

-- Where the player is put when the pilot's seat lets go of them. The game places the pilot at the seat's socket, which is the cockpit
-- inside the hull (the Carrier's own Mesh is moved there, see MESH_AT): with the solid copies on that is inside the ship. So the player
-- is put on the ground beside the hull, on the side they are nearer to, at the middle of the ship, EXIT_GAP past its widest point, and
-- EXIT_DROP over the floor the ship rests on (the character falls the rest). origin: the ship's world position, yawDeg its heading,
-- pawn: where the player is now. All in the game's units (cm, degrees).
M.EXIT_GAP = 300
M.EXIT_DROP = 115 -- over the floor, where the character is put: a little over its own height (the Carrier ship's was 160)
function M.exitSpot(origin, yawDeg, pawn)
    local yaw = math.rad(yawDeg or 0)
    local c, s = math.cos(yaw), math.sin(yaw)
    local lateral = -(pawn.X - origin.X) * s + (pawn.Y - origin.Y) * c -- + is the ship's right
    local fy = (lateral < 0 and -1 or 1) * (M.SHIP.halfY + M.EXIT_GAP)
    return { X = origin.X - fy * s, Y = origin.Y + fy * c, Z = origin.Z - M.REST_Z + M.EXIT_DROP }
end

-- Is this vehicle one to turn into a dropship? class: its blueprint class name, id: its persistence id (a number or nil)
function M.wanted(class, id)
    if type(class) ~= 'string' or class:sub(1, #M.CLASS_PREFIX) ~= M.CLASS_PREFIX then return false, 'not a Scout' end
    if type(id) ~= 'number' then return false, 'no persistence id' end
    if id < M.FIRST_ID then return false, 'older than ' .. M.FIRST_ID end
    return true
end

return M
