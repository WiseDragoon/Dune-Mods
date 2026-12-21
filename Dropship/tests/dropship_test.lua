-- Offline test of Dropship/Scripts (rules.lua and main.lua) against a fake UE4SS and a fake game. Run from the repository root:
--   lua5.4 Dropship/tests/dropship_test.lua
-- The fake game follows what was measured on 2026-12-15: a Carrier's root is the `Chassis` box; its four simulation shapes are flagged
-- bUseInImmediatePhysics; all its looks hang under `Mesh`; its persistence id is pc.UID.UID; a blueprint hook can only be registered once
-- the class is loaded. A method call on a null object CRASHES the game (pcall cannot catch it): every such use fails this test.
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end
local function near(a, b, eps) return math.abs(a - b) < (eps or 1e-6) end

local rules = dofile('Dropship/Scripts/rules.lua')
NativeSharedFolder = function() return 'shared' end -- WiseCore's shared Lua files are the repository's shared/ folder here

-- The kit meshes' convex hulls as the game has them (Dropship/tests/hulls.csv, read from the game): the boxes are the real ones, each hull is the box's
-- eight corners. kit mesh name -> { { VertexData = { {X,Y,Z}... }, ElemBox = { Min, Max } }... }
local kitHulls = {}
for line in io.lines('Dropship/tests/hulls.csv') do
    local kit, a, b, c, d, e, f = line:match('^H,([^,]+),%d+,%d+,(-?%d+),(-?%d+),(-?%d+),(-?%d+),(-?%d+),(-?%d+)$')
    local lo, hi = { X = a + 0, Y = b + 0, Z = c + 0 }, { X = d + 0, Y = e + 0, Z = f + 0 }
    local verts = {}
    for _, x in ipairs({ lo.X, hi.X }) do for _, y in ipairs({ lo.Y, hi.Y }) do for _, z in ipairs({ lo.Z, hi.Z }) do verts[#verts + 1] = { X = x, Y = y, Z = z } end end end
    kitHulls[kit] = kitHulls[kit] or {}
    table.insert(kitHulls[kit], { VertexData = verts, ElemBox = { Min = lo, Max = hi } })
end

-- the same hulls as the rules take them: { box = { minX..maxZ }, verts = { {X,Y,Z}... } }
local function hullsOfKit(kit)
    local out = {}
    for _, e in ipairs(kitHulls[kit] or {}) do
        out[#out + 1] = { verts = e.VertexData, box = { minX = e.ElemBox.Min.X, minY = e.ElemBox.Min.Y, minZ = e.ElemBox.Min.Z, maxX = e.ElemBox.Max.X, maxY = e.ElemBox.Max.Y, maxZ = e.ElemBox.Max.Z } }
    end
    return out
end


-- ---- rules ------------------------------------------------------------------------------------------------------
do
    local o = rules.offset()
    check(near(rules.toRoot({ X = (rules.SHIP.minX + rules.SHIP.maxX) / 2, Y = 0, Z = 0 }).X, 0), "the ship's middle is over the root")
    check(near(rules.toRoot({ X = 0, Y = 0, Z = rules.SHIP.feetZ }).Z, -rules.REST_Z), 'the ship\'s feet stand on the floor the plate holds the root over')
    check(near(o.Y, 0), 'no sideways offset')
    local shapes = rules.shapes()
    check(#shapes == 1, 'one shape: the plate')
    for _, s in ipairs(shapes) do
        check(s.half.X * 2 <= rules.MAX_BOUNDS and s.half.Y * 2 <= rules.MAX_BOUNDS, s.name .. ' fits the game\'s vehicle bounds cap')
        check(near(s.loc.Y, 0) and near(s.loc.X, 0), s.name .. ' is centred on the root')
        check(near(s.loc.Z - s.half.Z, -90), s.name .. '\'s bottom is where a Carrier\'s own lowest shape is (90 cm under the root): that is what sets the rest height')
        check(s.loc.Z - s.half.Z > -rules.REST_Z, s.name .. ' clears the floor')
        check(s.half.Z * 2 <= 200, s.name .. ' is a thin plate, not a box')
        check(s.half.X * 2 <= rules.SHIP.maxX - rules.SHIP.minX + 1e-6, s.name .. ' is no longer than the ship')
    end
    check(#rules.PARTS == 7, 'seven parts')
    check(rules.meshPath('Hull') == '/Game/Dune/Vehicles/FlyingVehicles/DropShip/SardaukarFaction/Mesh/SK_SDS_Hull.SK_SDS_Hull', 'a mesh path')
    check(rules.solidPath('Locomotion'):find('SM_Env_Prop_Veh_SDS_LocoMotion_01.SM_Env_Prop_Veh_SDS_LocoMotion_01', 1, true) ~= nil, 'the static kit spells LocoMotion with a capital M')
    for _, part in ipairs(rules.PARTS) do check(rules.SOLIDS[part] ~= nil, 'a solid copy for ' .. part) end
    check(rules.wanted('BP_LightOrnithopter_Choam_C', 21357) == true, 'the test Scout is wanted')
    check(rules.wanted('BP_LightOrnithopter_Choam_C', 30000) == true, 'a newer Scout is wanted')
    check(rules.wanted('BP_LightOrnithopter_Choam_C', 7685) == false, 'the real Scout is not')
    check(rules.wanted('BP_TransportOrnithopter_CHOAM_C', 30000) == false, 'a Carrier is not')
    check(rules.wanted('BP_LightOrnithopter_Choam_C', nil) == false, 'no id, not wanted')
    check(rules.DRESSING == false, 'the shipped build has the dressing route off')
    -- the parts as modules: the static kit mesh a handle carries stands for its part
    for _, part in ipairs(rules.PARTS) do
        check(rules.partOfStatic('SM_Env_Prop_Veh_SDS_' .. rules.SOLIDS[part]) == part, 'the kit mesh of ' .. part .. ' is that part')
    end
    check(rules.partOfStatic('SM_Env_Prop_Veh_SDS_LocoMotion_01') == 'Locomotion', 'LocoMotion (the kit\'s spelling) is the Locomotion part')
    check(rules.partOfStatic('SM_Env_Prop_Veh_SDS_Drive_01_MD') == nil and rules.partOfStatic('SM_Tail') == nil and rules.partOfStatic(nil) == nil, 'a decal mesh, a Carrier mesh, nothing: no part')
    check(rules.isProxy('Engine_None_ShadowProxyMesh') and not rules.isProxy('Engine') and not rules.isProxy('Engine_MeshDecals_7') and not rules.isProxy(nil),
        'the hidden shadow proxy the game builds with a handle is told apart from it')
    check(rules.isDecalOf('TailL', 'TailL_MeshDecals_12') and not rules.isDecalOf('TailL', 'TailR_MeshDecals_12') and not rules.isDecalOf('TailL', 'TailL')
        and not rules.isDecalOf('Tail', 'TailL_MeshDecals_12'), 'a decal component is the handle\'s name + _MeshDecals_')
    check(rules.lookAction(true, false, false) == 'make' and rules.lookAction(true, true, false) == 'show' and rules.lookAction(true, true, true) == nil
        and rules.lookAction(false, true, true) == 'hide' and rules.lookAction(false, true, false) == nil and rules.lookAction(false, false, false) == nil,
        'a look is made when its handle appears, shown again when it returns, hidden when the handle is gone, and otherwise left alone')

    -- the user's animation plan, switch by switch
    local landed = rules.flags(1, false)
    check(landed.bExtendGears and landed.bOpenExit_L and landed.bOpenExit_R and not landed.bOpenDrives and landed.bOpenHull, 'landed: gears out, exits open, drives closed, hull open (closing it pushes the gear through)')
    local standby = rules.flags(2, false)
    check(rules.sameFlags(standby, landed), 'on the ground in standby is the same as landed')
    local takeoff = rules.flags(3, false)
    check(not takeoff.bExtendGears and not takeoff.bOpenExit_L and not takeoff.bOpenExit_R and takeoff.bOpenDrives and takeoff.bOpenHull, 'flying: gears in, exits closed, drives open, hull open')
    local boost = rules.flags(3, true)
    check(not boost.bOpenHull and not boost.bOpenDrives and not boost.bExtendGears, 'boost on: hull closed, drives closed')
    check(rules.sameFlags(rules.flags(3, false), takeoff), 'boost off: hull open, drives open again')
    check(rules.flags(1, false).bOpenHull and rules.flags(2, false).bOpenHull and rules.flags(3, false).bOpenHull, 'the hull is open on the ground and in the air; the player does not move it')
    check(rules.flags(4, false).bOpenDrives and not rules.flags(4, false).bExtendGears, 'vulture counts as flying')
    check(not rules.flags(nil, false).bOpenDrives and rules.flags(nil, false).bExtendGears, 'no flight mode read: treated as on the ground')
    check(rules.flags(2, false).bIdle == false, 'the idle switch stays off')
    check(not rules.sameFlags(nil, landed) and not rules.sameFlags(landed, nil) and rules.sameFlags(landed, rules.flags(1, false)), 'sameFlags')
    -- boost shows in the speed, with a margin so it does not flicker
    check(rules.boosting(false, 3, 130, 120) == false, 'the unboosted top speed is not boost')
    check(rules.boosting(false, 3, 175, 120) == true, 'a boosted speed is')
    check(rules.boosting(true, 3, 145, 120) == true, 'once on it stays on above the lower limit')
    check(rules.boosting(true, 3, 130, 120) == false, 'and goes off below it')
    check(rules.boosting(true, 2, 175, 120) == false and rules.boosting(false, 1, 0, 120) == false, 'no boost on the ground')
    check(rules.boosting(false, 3, 400, nil) == true and rules.boosting(false, 3, 340, nil) == false and rules.boosting(false, 3, 175, nil) == false and rules.boosting(false, 3, nil, 120) == false, 'no cruise given uses the dropship\'s; a missing speed is no boost')
    check(rules.solidsOn(false) == true and rules.solidsOn(true) == false and rules.solidsOn(nil) == true, 'the solid copies are off only while somebody drives')

    -- where the player is put when the pilot's seat lets go: beside the hull, on the nearer side, on the ground
    local origin = { X = 1000, Y = 2000, Z = 5000 }
    local right = rules.exitSpot(origin, 0, { X = 1000, Y = 2010, Z = 5300 })
    check(near(right.X, 1000) and near(right.Y, 2000 + rules.SHIP.halfY + rules.EXIT_GAP) and near(right.Z, 5000 - rules.REST_Z + rules.EXIT_DROP), 'heading 0, player on the right: the spot is outside the hull on the right, over the floor')
    local left = rules.exitSpot(origin, 0, { X = 1000, Y = 1990, Z = 5300 })
    check(near(left.Y, 2000 - rules.SHIP.halfY - rules.EXIT_GAP), 'player on the left: the left side')
    local turned = rules.exitSpot(origin, 90, { X = 1000, Y = 2000, Z = 5300 }) -- heading +Y: the ship's right is -X in the world
    check(near(turned.X, 1000 - rules.SHIP.halfY - rules.EXIT_GAP) and near(turned.Y, 2000), 'a turned ship: the same side, rotated with it')
    -- the plane through the foot tips, and the turn that takes it level
    local pts = {}
    for _, q in ipairs({ { 0, 0 }, { 1000, 0 }, { 0, 500 }, { -800, -300 }, { 300, 700 }, { -200, 900 } }) do pts[#pts + 1] = { x = q[1], y = q[2], z = -4 + 0.01 * q[1] - 0.02 * q[2] } end
    local pl = rules.plane(pts)
    check(near(pl.dz, -4, 1e-6) and near(pl.b, 0.01, 1e-9) and near(pl.c, -0.02, 1e-9), 'the plane through points on a plane is that plane')
    check(rules.plane({ { x = 0, y = 0, z = 1 }, { x = 1, y = 1, z = 2 } }) == nil, 'two points are no plane')
    check(rules.plane({ { x = 0, y = 0, z = 1 }, { x = 1, y = 1, z = 2 }, { x = 2, y = 2, z = 3 } }) == nil, 'points on a line are no plane')
    local turn = rules.levelTurn({ b = -0.0065, c = -0.0235 })
    check(near(turn.pitch, math.deg(0.0065), 1e-3) and near(turn.roll, -math.deg(0.0235), 1e-2), 'nose low and right low: nose up, right side up (the measured tilt)')
    local back = rules.levelTurn({ b = -0.0065, c = -0.0235 }, -1)
    check(near(back.pitch, -turn.pitch) and near(back.roll, -turn.roll), 'the other convention is the opposite turn')
    check(rules.tilt({ b = -0.0065, c = -0.0235 }) > rules.LEVEL_OK and rules.tilt({ b = 0.0004, c = -0.0003 }) < rules.LEVEL_OK, 'a tilt of a degree counts, a tenth does not')
    check(rules.isFootTip('Front_Leg_Foot_L_F_02') and rules.isFootTip('Rear_Leg_R_Foot_R_A_02') and not rules.isFootTip('Front_Leg_Foot') and not rules.isFootTip('Front_Leg_Foot_L_F_01') and not rules.isFootTip('Gears_02'), 'the foot tips are the Foot...02 bones')
    local sh = rules.toShip({ Yaw = 90, Pitch = 0, Roll = 0 }, { X = 0, Y = 100, Z = 5 })
    check(near(sh.x, 100) and near(sh.y, 0) and near(sh.z, 5), 'a ship heading +Y sees +Y as forward')
    local lean = rules.toShip({ Yaw = 0, Pitch = 0, Roll = 10 }, { X = 0, Y = 0, Z = 100 })
    check(near(lean.y, 100 * math.sin(math.rad(10)), 1e-6) == false and near(lean.z, 100 * math.cos(math.rad(10)), 1e-6), 'a rolled ship sees straight up as tilted')
    check(rules.SHIP.halfY + rules.EXIT_GAP > rules.SHIP.halfY and rules.EXIT_DROP > 100 and rules.EXIT_DROP < 200, 'the spot is past the hull\'s widest point and a little over the character\'s height above the floor')
end

do
    local s = rules.nativeShift()
    local o = rules.offset()
    local m, b = rules.MESH_PLACE, rules.BODY_SOCKET
    -- the Body socket stands at (100, 0, 300) in the Mesh's frame (read in game 2026-12-16), the Mesh at MESH_PLACE: the socket's origin plus the shift lands on the ship's pivot, lifted
    check(near(s.X + m.X + b.X, o.X) and near(s.Y + m.Y + b.Y, o.Y) and near(s.Z + m.Z + b.Z, o.Z + rules.NATIVE_LIFT), 'the shift takes the socket\'s origin to the ship\'s pivot, plus the lift')
    check(near(m.X + rules.DRIVER_SOCKET.X, rules.MESH_AT.X) and near(m.Y + rules.DRIVER_SOCKET.Y, rules.MESH_AT.Y) and near(m.Z + rules.DRIVER_SOCKET.Z, rules.MESH_AT.Z),
        'the Mesh stands where its driver socket (the pilot\'s place) lands on the cockpit place the Carrier ship had')
    check(near(m.X, -543.4) and near(m.Z, 332.2) and near(s.X, -881.6) and near(s.Z, -736.6), 'the Scout\'s numbers: the Mesh 5.4 m behind the root and 3.3 m up, the pivot 72 cm over the floor (the feet hang that far under it), the floor 174.4 under the root, the socket 3 m over the Mesh')
    local arm = rules.armPlace()
    check(near(arm.X + m.X, rules.ARM_AT.X) and near(arm.Y + m.Y, rules.ARM_AT.Y) and near(arm.Z + m.Z, rules.ARM_AT.Z) and near(rules.ARM_AT.X, 215) and near(rules.ARM_AT.Z, 398),
        'the camera arm\'s place in the Mesh is the Carrier ship\'s place in the root: 2.2 m ahead, 4 m up')
    check(rules.FEET_OVER == 5 and rules.TIP_Z == rules.FEET_OVER, 'the feet bones stand 5 cm over the floor (the soles are under them)')
    for _, part in ipairs(rules.PARTS) do
        local pose = rules.PARKED[part]
        check(pose ~= nil and math.abs(pose.X) < 300 and pose.Y == 0 and math.abs(pose.Z) < 400, part .. ' has a parked-pose shift')
    end
    check(rules.PARKED.Roof.Z < -350 and rules.PARKED.Roof.Z > -420 and rules.PARKED.Roof.X < -150, 'the roof is the one that moves most: 3.9 m down, 2.2 m back (measured on the parked ship, 2026-12-16)')
end

-- ---- the torch's aim -----------------------------------------------------------------------------------------------------
do
    local from = { X = 100, Y = -50, Z = 20 }
    local ahead = rules.aimEnd(from, { Pitch = 0, Yaw = 0, Roll = 0 }, 3000)
    check(near(ahead.X, 3100) and near(ahead.Y, -50) and near(ahead.Z, 20), 'yaw 0, pitch 0: straight along x')
    local left = rules.aimEnd(from, { Pitch = 0, Yaw = 90, Roll = 5 }, 1000)
    check(near(left.X, 100) and near(left.Y, 950) and near(left.Z, 20), 'yaw 90 turns toward +y (the roll does not matter)')
    local up = rules.aimEnd(from, { Pitch = 30, Yaw = 0, Roll = 0 }, 1000)
    check(near(up.X, 100 + 1000 * math.cos(math.rad(30))) and near(up.Y, -50) and near(up.Z, 520), 'pitch 30 looks up: half the reach in z')
    local down = rules.aimEnd(from, { Pitch = -90, Yaw = 40, Roll = 0 }, 200)
    check(near(down.X, 100) and near(down.Y, -50) and near(down.Z, -180), 'straight down')
    check(rules.AIM_REACH >= 2000 and rules.AIM_REACH <= 6000, 'the aim reaches farther than the torch does and not past the ship\'s surroundings')

    check(rules.torchChoice(true, true, 'Roof') == 'part', 'ready, a handle, a part struck: that part\'s handle')
    check(rules.torchChoice(true, true, nil) == 'nothing', 'ready, a handle, nothing struck: a component that is no module')
    check(rules.torchChoice(false, true, 'Roof') == nil and rules.torchChoice(false, true, nil) == nil, 'not ready: the game\'s choice')
    check(rules.torchChoice(true, false, 'Roof') == nil and rules.torchChoice(true, false, nil) == nil, 'no handle (some other query): the game\'s choice')
    check(rules.torchChoice(nil, nil, 'Roof') == nil, 'nothing known: the game\'s choice')
    check(rules.torchChoice(true, true, 'Chassis', true) == 'nothing' and rules.torchChoice(true, true, 'Chassis', false) == 'part' and rules.torchChoice(true, true, 'Chassis') == 'part',
        'the Chassis is offered only when no other part is on the ship')
    check(rules.torchChoice(true, true, 'Roof', true) == 'part' and rules.torchChoice(true, true, 'Hull', true) == 'part', 'the other parts are offered whatever else is on')

    local seen = {}
    for _, ch in ipairs(rules.TRACE_CHANNELS) do check(not seen[ch] and ch ~= rules.PAWN_CHANNEL and ch >= 0 and ch <= 31, 'trace channel ' .. ch .. ' is once in the list, not the player\'s, a real channel') seen[ch] = true end
    check(seen[3] == true and #rules.TRACE_CHANNELS == 12, 'the visibility channel (the aim line\'s) is in it; twelve channels')

    local at = rules.catcherAt({ X = 10, Y = 20, Z = 30 }, 7)
    check(near(at.X, 10 - 3404.69) and near(at.Y, 20 - 713.8) and near(at.Z, 30 - 4842 + 7), 'the catcher stands at its place from the ship\'s, plus the level\'s lift')
    check(rules.isCatching({ X = 3.2, Y = 3.2, Z = 5 }) and rules.isCatching({ X = 3.205, Y = 1, Z = 1 }), 'a scale of 3.2 is the catcher\'s')
    check(not rules.isCatching({ X = 1, Y = 1, Z = 1 }) and not rules.isCatching({ X = 3.3, Y = 3.2, Z = 5 }) and not rules.isCatching(nil) and not rules.isCatching({}), 'the Roof\'s own scale (1), another one, none, an unreadable one are not')
    check(rules.CATCH.scale.X * 1 <= 10 and rules.CATCH.scale.Z <= 10, 'the catcher is a few times the Roof\'s size, not an unbounded one')
end

-- ---- the player's collision on the bones ----------------------------------------------------------------------------
do
    check(rules.hullsOn(true, false) == true and rules.hullsOn(true, true) == false and rules.hullsOn(false, false) == false and rules.hullsOn(nil, nil) == false,
        'a collider is on while its part is on the ship and nobody drives')
    -- the bones: unit quaternions, and boneLocal undoes "turn by the bone's quaternion, add its place"
    local function forward(bone, p)
        local b = rules.BONES[bone]
        local x, y, z, w = b[4], b[5], b[6], b[7]
        local tx, ty, tz = 2 * (y * p.Z - z * p.Y), 2 * (z * p.X - x * p.Z), 2 * (x * p.Y - y * p.X)
        return { X = p.X + w * tx + (y * tz - z * ty) + b[1], Y = p.Y + w * ty + (z * tx - x * tz) + b[2], Z = p.Z + w * tz + (x * ty - y * tx) + b[3] }
    end
    local count = 0
    for name, b in pairs(rules.BONES) do
        count = count + 1
        check(math.abs(b[4] ^ 2 + b[5] ^ 2 + b[6] ^ 2 + b[7] ^ 2 - 1) < 1e-4, name .. '\'s turn is a unit quaternion')
        local p = { X = 1234, Y = -567, Z = 890 }
        local back = forward(name, rules.boneLocal(name, p))
        check(near(back.X, p.X, 0.05) and near(back.Y, p.Y, 0.05) and near(back.Z, p.Z, 0.05), name .. ': a point goes into the bone\'s frame and comes back')
    end
    check(count == 130 and rules.BONES.Roof_01 and rules.BONES.Body and rules.BONES.Tip and rules.BONES.Drive_L_02 and rules.BONES.Hull_FR_03 and not rules.BONES.SK_SDS_DropShip,
        'the skeleton\'s 130 bones, not the root and not the aim targets')
    -- the bone's own point is the frame's origin (the roof's bone: the place in the open pose)
    local o = rules.boneLocal('Roof_01', { X = rules.BONES.Roof_01[1], Y = rules.BONES.Roof_01[2], Z = rules.BONES.Roof_01[3] })
    check(near(o.X, 0, 1e-6) and near(o.Y, 0, 1e-6) and near(o.Z, 0, 1e-6), 'a bone\'s own place is its frame\'s origin')
    -- the 159 hulls of the kit: every one lands on a bone of its own side of the ship (or the centre line), a hull across the centre line on the centre line
    local total = 0
    for part, tail in pairs(rules.SOLIDS) do
        local hulls = hullsOfKit(tail)
        check(#hulls > 0, part .. ' has hulls in the data')
        for i, hull in ipairs(hulls) do
            total = total + 1
            local bone = rules.hullBone(part, hull.box)
            local b = rules.BONES[bone]
            check(b ~= nil, part .. ' hull ' .. i .. ' goes to a bone that exists (' .. tostring(bone) .. ')')
            if hull.box.minY < -20 and hull.box.maxY > 20 then
                check(math.abs(b[2]) <= 20, part .. ' hull ' .. i .. ' spans the centre line: ' .. bone .. ' is on it')
            elseif hull.box.maxY <= 20 then
                check(b[2] <= 20, part .. ' hull ' .. i .. ' is on the left: ' .. bone .. ' is not on the right')
            else
                check(b[2] >= -20, part .. ' hull ' .. i .. ' is on the right: ' .. bone .. ' is not on the left')
            end
        end
    end
    check(total == 159, 'the data holds the kit\'s 159 hulls')
    -- what the rule decides where it matters (the open-pose boxes; the roof's centre piece is the one the user stood on: "spot on")
    local function boneOf(part, kit, i) return rules.hullBone(part, hullsOfKit(kit)[i].box) end
    check(boneOf('Roof', 'Roof_01', 7) == 'Roof_01' and boneOf('Roof', 'Roof_01', 9) == 'Tip' and boneOf('Roof', 'Roof_01', 1) == 'Tip' and boneOf('Roof', 'Roof_01', 3) == 'Roof_R_01'
        and boneOf('Roof', 'Roof_01', 4) == 'Roof_L_01', 'the roof: the centre piece on Roof_01, the nose on Tip, the sides on their own side\'s bones')
    check(boneOf('Hull', 'Hull_01', 1) == 'Body' and boneOf('Hull', 'Hull_01', 7) == 'Body' and boneOf('Hull', 'Hull_01', 8) == 'Body' and boneOf('Hull', 'Hull_01', 6) == 'Body',
        'the hull\'s pieces across the centre line stay with the body')
    check(boneOf('Hull', 'Hull_01', 3) == 'Hull_FL_02' and boneOf('Hull', 'Hull_01', 2) == 'Hull_FR_02' and boneOf('Hull', 'Hull_01', 5) == 'Hull_FL_01', 'the hull plates: a side\'s on its own side\'s bones')
    check(boneOf('Drive', 'Drive_01', 3) == 'Drives' and boneOf('Drive', 'Drive_01', 6) == 'Drives' and boneOf('Drive', 'Drive_01', 5) == 'Drive_L_01' and boneOf('Drive', 'Drive_01', 1) == 'Drive_R_02',
        'the drives: the middle on Drives, the pods on their own side\'s pod bones')
    check(boneOf('Cockpit', 'Cockpit_01', 9) == 'Cockpit_Wing_L_01' and boneOf('Cockpit', 'Cockpit_01', 1) == 'Cockpit', 'the cockpit: the shell on Cockpit, a wing on its wing bone')
    check(boneOf('Locomotion', 'LocoMotion_01', 52) == 'Front_Leg_Foot' and boneOf('Locomotion', 'LocoMotion_01', 14) == 'Rear_Leg_R_04', 'the legs: each piece on its leg\'s bone')
    check(boneOf('Body', 'Body_01', 1) == 'Body' and rules.hullBone('Nothing', { minX = 0, minY = 0, minZ = 0, maxX = 1, maxY = 1, maxZ = 1 }) == 'Body', 'the Body is one bone, and a part the rules do not know is the body\'s too')
    -- the groups: one collider per bone, in bone order, the vertices in the bone's frame; a hull with fewer than four points has no volume
    local box = function(x0, x1) return { minX = x0, maxX = x1, minY = -5, maxY = 5, minZ = 1000, maxZ = 1200 } end
    local function corners(b) local v = {} for _, x in ipairs({ b.minX, b.maxX }) do for _, y in ipairs({ b.minY, b.maxY }) do for _, z in ipairs({ b.minZ, b.maxZ }) do v[#v + 1] = { X = x, Y = y, Z = z } end end end return v end
    local hullA, hullB = { box = box(1300, 1400) }, { box = box(4100, 4200) }
    hullA.verts, hullB.verts = corners(hullA.box), corners(hullB.box)
    local groups = rules.hullGroups('Roof', { hullA, hullB, { box = box(0, 1), verts = { { X = 0, Y = 0, Z = 0 }, { X = 1, Y = 0, Z = 0 } } }, { box = box(1310, 1390), verts = corners(box(1310, 1390)) } })
    check(#groups == 2 and groups[1].bone == 'Roof_01' and groups[2].bone == 'Tip' and #groups[1].shapes == 2 and #groups[2].shapes == 1, 'the roof pieces go to Roof_01 (two) and Tip (one); the two-point hull is dropped')
    local back = forward('Roof_01', groups[1].shapes[1][1])
    check(near(back.X, hullA.verts[1].X, 0.05) and near(back.Y, hullA.verts[1].Y, 0.05) and near(back.Z, hullA.verts[1].Z, 0.05), 'the vertices written in the bone\'s frame are the hull\'s corners again once the bone is at its open pose')
    local sum = 0
    for part, tail in pairs(rules.SOLIDS) do
        for _, g in ipairs(rules.hullGroups(part, hullsOfKit(tail))) do sum = sum + #g.shapes end
    end
    check(sum == 160, 'every one of the 159 hulls is in a group (the Drive\'s widest, cut in two, makes 160 shapes)')
    -- the Drive's widest hull (pod to pod, 2038 cm): cut at the centre line, one half on each pod's bone; the 1094 cm one stays whole on the centre bone
    local driveHulls = hullsOfKit('Drive_01')
    local wide, whole = driveHulls[6], driveHulls[3]
    local pieces = rules.hullPieces('Drive', wide)
    check(#pieces == 2 and pieces[1].box.maxY <= 1e-6 and pieces[2].box.minY >= -1e-6, 'the wide hull comes as two halves, the left one first (y <= 0, y >= 0)')
    check(near(pieces[1].box.minY, wide.box.minY, 1e-6) and near(pieces[2].box.maxY, wide.box.maxY, 1e-6) and near(pieces[1].box.minX, wide.box.minX, 1e-3) and near(pieces[2].box.maxX, wide.box.maxX, 1e-3)
        and near(pieces[1].box.minZ, wide.box.minZ, 1e-3) and near(pieces[2].box.maxZ, wide.box.maxZ, 1e-3), 'the halves keep the hull\'s outer extent: none of it is lost')
    check(rules.hullBone('Drive', pieces[1].box) == 'Drive_L_01' and rules.hullBone('Drive', pieces[2].box) == 'Drive_R_01', 'each half goes to its own side\'s pod bone')
    local pw, pn = rules.hullPieces('Drive', whole), rules.hullPieces('Roof', wide)
    check(#pw == 1 and pw[1] == whole, 'the narrower hull of the inner housing stays whole')
    check(#pn == 1 and pn[1] == wide, 'a part that is not in the split list is never cut')
    local dg = {}
    for _, g in ipairs(rules.hullGroups('Drive', driveHulls)) do dg[g.bone] = #g.shapes end
    check(dg.Drives == 1 and dg.Drive_L_01 == 2 and dg.Drive_R_01 == 2 and dg.Drive_L_02 == 4 and dg.Drive_R_02 == 4, 'the Drive\'s colliders: the centre bone keeps one hull, each pod has its own')
    -- cut a box 100 wide (y -50..50): the two halves are 50 wide, meeting at the centre line
    local slab = { box = { minX = 0, maxX = 10, minY = -2000, maxY = 2000, minZ = 0, maxZ = 10 }, verts = {} }
    for _, x in ipairs({ 0, 10 }) do for _, y in ipairs({ -2000, 2000 }) do for _, z in ipairs({ 0, 10 }) do slab.verts[#slab.verts + 1] = { X = x, Y = y, Z = z } end end end
    local cut = rules.hullPieces('Drive', slab)
    check(#cut == 2 and near(cut[1].box.minY, -2000, 1e-6) and near(cut[1].box.maxY, 0, 1e-6) and near(cut[2].box.minY, 0, 1e-6) and near(cut[2].box.maxY, 2000, 1e-6), 'a slab across the ship is cut exactly at the centre line')
    local oneSide = { box = { minX = 0, maxX = 10, minY = 100, maxY = 2000, minZ = 0, maxZ = 10 }, verts = slab.verts }
    check(#rules.hullPieces('Drive', oneSide) == 1, 'a wide hull that does not cross the centre line is not cut')
end

-- ---- a fake game -------------------------------------------------------------------------------------------------
local touches = {}
local NULL = setmetatable({}, { __index = function(_, k)
    if k == 'IsValid' then return function() return false end end
    touches[#touches + 1] = tostring(k) .. debug.traceback('', 2)
    return function() return NULL end
end })

local function name(n) return { ToString = function() return n end } end

local function component(class, n)
    local c = { class = class, n = n, bUseInImmediatePhysics = false }
    c.IsValid = function() return true end
    c.GetAddress = function(self) return tonumber(tostring(self):match('0x(%x+)'), 16) end -- (a number of its own, as the engine's)
    c.GetFName = function() return name(n) end
    c.K2_AttachToComponent = function(self, parent, socket) self.parent = parent self.socket = socket end
    c.K2_SetRelativeLocationAndRotation = function(self, loc, rot) self.loc = loc self.rot = rot self.RelativeLocation = loc self.RelativeRotation = rot end
    c.K2_SetRelativeLocation = function(self, loc) self.loc = loc self.RelativeLocation = loc end
    c.SetBoxExtent = function(self, e) self.extent = e self.BoxExtent = e self.extentCalls = (self.extentCalls or 0) + 1 end
    c.GetCollisionEnabled = function(self) return self.collision or 3 end
    c.SetCollisionProfileName = function(self, p) self.profile = p end
    c.SetCollisionEnabled = function(self, v) self.collision = v end
    c.SetCollisionResponseToAllChannels = function(self, r) self.allResponse = r self.responses = {} for ch = 0, 31 do self.responses[ch] = r end end
    c.ClearCollisionConvexMeshes = function(self) self.hullsAdded = {} end
    c.AddCollisionConvexMesh = function(self, verts) -- (the flag for complex collision must be off before any hull goes in, or the component has no body)
        if self.flagOffAtHull == nil then self.flagOffAtHull = true end
        if self.bUseComplexAsSimpleCollision ~= false then self.flagOffAtHull = false end
        self.hullsAdded = self.hullsAdded or {}
        self.hullsAdded[#self.hullsAdded + 1] = verts
    end
    c.SetCollisionResponseToChannel = function(self, ch, r) self.responses = self.responses or {} self.responses[ch] = r end
    c.SetSkeletalMeshAsset = function(self, m) self.collisionBeforeMesh = self.collision == 0 self.mesh = m end
    c.SetRelativeScale3D = function(self, s) self.scale = s self.RelativeScale3D = s end
    c.SetStaticMesh = function(self, m) self.staticMesh = m self.StaticMesh = m end -- (the property the game reads back)
    c.SetForcedLOD = function(self, l) self.forcedLod = l end
    c.SetVisibility = function(self, v, propagate)
        self.visible, self.propagated = v, propagate
        if propagate then for _, k in ipairs(self.children or {}) do k:SetVisibility(v, true) end end
    end
    c.IsVisible = function(self) return self.visible ~= false end
    c.GetAttachParent = function(self) return self.parent or NULL end
    c.SetHiddenInGame = function(self, h) self.hidden = h end
    -- as the engine does it: another mode drops the instance, and a class set while not in blueprint mode (or another class) makes a fresh one
    c.SetAnimClass = function(self, k)
        if k ~= self.animClass or self.animMode ~= 0 then self.instance = nil end
        self.animClass, self.animMode = k, 0
    end
    c.SetAnimationMode = function(self, m)
        if m ~= self.animMode then self.instance = nil end
        self.animMode = m
    end
    c.GetAnimInstance = function(self)
        if self.animClass == nil or self.animMode ~= 0 then return NULL end
        if self.instance == nil then
            self.instances = (self.instances or 0) + 1
            self.instance = { IsValid = function() return true end, n = self.instances }
        end
        return self.instance
    end
    return c
end

-- A Scout as the game builds it: the root box, three more flagged shapes, the Mesh everything hangs under, the pilot's seat, a spring arm with the camera on it.
-- the game's wing data asset: one object, shared by every Scout
local wingAsset = { IsValid = function() return true end, m_ForwardSpeedModifier = rules.WING_NORMAL }

local function carrier(instance, class, id, opts)
    opts = opts or {}
    local v = { class = class, list = {}, added = {}, opts = opts } -- (the switches stay readable: a test can set one later)
    local function add(cls, n, flagged)
        local c = component(cls, n)
        c.bUseInImmediatePhysics = flagged or false
        v.list[#v.list + 1] = c
        return c
    end
    v.root = add('BoxComponent', 'Chassis', true)
    v.shapes = { v.root, add('CapsuleComponent', 'ImmediatePhysicsLeftCollision', true), add('CapsuleComponent', 'ImmediatePhysicsRightCollision', true),
        add('BoxComponent', 'ImmediatePhysicsBodyCollision', true) }
    v.mesh = add('SkeletalMeshComponent', 'Mesh')
    v.pilot = add('DriverSeatComponent', 'PilotSeat')
    v.pilot.m_ExitLocationGroundCheckDepth = 500.0 -- the game's own value
    v.arm = add('DuneSpringArmComponent', 'SpringArm')
    v.cam = add('CameraComponent', 'Camera')
    v.arm.parent, v.cam.parent = v.mesh, v.arm
    -- what the game keeps current: the Carrier's own animation instance (FlightMode), the possession flag, the speed, the config
    v.carrierAnim = { IsValid = function() return true end, FlightMode = 2 }
    v.mesh.GetAnimInstance = function() return v.carrierAnim end
    v.m_bIsPossessed = false
    -- the game keeps a Carrier with empty mandatory slots in assembly state; its flag's change notification is what switches the physics
    v.inAssembly, v.m_bIsInAssemblyState = true, true
    v.IsInAssemblyState = function() return v.inAssembly end
    v.OnRep_IsInAssemblyState = function(self) self.onRepCalls = (self.onRepCalls or 0) + 1 self.inAssembly = self.m_bIsInAssemblyState end
    v.speed = 0
    v.GetSpeedInKilometersPerHour = function() return v.speed end
    v.m_OrnithopterConfig = { m_MaxSpeed = 120, m_LocomotionModifierDataAsset = wingAsset } -- (every Carrier shares the one wing asset)
    v.m_TerminalVelocitySpeed = 250
    v.K2_GetActorLocation = function() return { X = 1000, Y = 2000, Z = 5000 } end
    v.K2_GetActorRotation = function() return { Pitch = 0, Yaw = 0, Roll = 0 } end
    v.IsValid = function() return true end
    v.RootComponent = v.root
    v.GetFullName = function() return class .. ' /Game/Maps/Survival_1.Survival_1:PersistentLevel.' .. instance end
    v.GetClass = function() return { IsValid = function() return true end, GetFName = function() return name(class) end } end
    v.GetPhysicsSleeping = function() return opts.awake ~= true end
    if id ~= false then
        v.m_VehiclePersistenceComponent = { IsValid = function() return true end, UID = { UID = id } }
    else
        v.m_VehiclePersistenceComponent = NULL
    end
    -- (the real game lists every component the vehicle has, the ones the mod adds included: the Hull's hidden copy was taken for its handle, 2026-12-17)
    v.K2_GetComponentsByClass = function()
        local all = {}
        for _, c in ipairs(v.list) do all[#all + 1] = c end
        if FAKE_LISTS_ADDED then for _, c in ipairs(v.added) do all[#all + 1] = c end end -- (set by run(): the parts-as-modules route, which ships; the dressing route is off)
        return all
    end
    v.AddComponentByClass = function(_, cls)
        if opts.noSkeletal and cls.path:find('SkeletalMeshComponent') then return NULL end
        if opts.noProcedural and cls.path:find('ProceduralMeshComponent') then return NULL end
        local c = component(cls.path:match('%.([^.]+)$'), cls.path:match('%.([^.]+)$') .. '_new' .. (#v.added + 1))
        v.added[#v.added + 1] = c
        return c
    end
    return v
end

local now = 1000
local realTime = os.time
os.time = function() return now end
local home = os.tmpname()
os.remove(home)

-- Loads a fresh copy of the mod into a temporary folder against a fresh fake game; returns what the fake game saw.
local function run(vehicles, opts)
    opts = opts or {}
    FAKE_LISTS_ADDED = opts.dressing == false
    local dir = home .. '_' .. tostring(math.random(1e9))
    os.execute('mkdir -p ' .. dir .. '/Dropship && cp -r Dropship/Scripts ' .. dir .. '/Dropship/')
    -- The shipped build has the dressing route OFF (rules.DRESSING); its tests run with the switch on in this copy, the parts-as-modules
    -- tests (opts.dressing == false) with the shipped rules as they are.
    if opts.dressing ~= false then
        assert(os.execute("sed -i 's/^M.DRESSING = false/M.DRESSING = true/' " .. dir .. '/Dropship/Scripts/rules.lua'))
    end
    if opts.trail then
        local f = io.open(dir .. '/Dropship/trail.log', 'w')
        f:write(opts.trail) f:close()
    end
    local game = { logs = {}, hooks = {}, notify = {}, loops = {}, classLoaded = false, vehicles = vehicles, hookCalls = 0, aimCalls = 0 }
    function print(s) game.logs[#game.logs + 1] = s end
    function StaticFindObject(path)
        if path:find('Default__KismetSystemLibrary', 1, true) then
            -- a line trace straight down: the floor is what game.floorAt(x, y) says; nil: nothing is hit
            return { IsValid = function() return true end, path = path, LineTraceSingle = function(_, ctx, from, to, _, _, ignore, _, hit)
                if game.aimHit and not (from.X == to.X and from.Y == to.Y) then -- (a trace along the player's aim: what game.aimHit says it strikes)
                    game.aimCalls = game.aimCalls + 1
                    game.lastAim = { ctx = ctx, from = from, to = to, ignore = ignore }
                    local struck = game.aimHit(from, to)
                    if struck == nil then return false end
                    hit.Component = { Get = function() return struck end }
                    return true
                end
                local z = game.floorAt and game.floorAt(from.X, from.Y)
                if z == nil then return false end
                hit.ImpactPoint = { X = from.X, Y = from.Y, Z = z }
                return true
            end }
        end
        -- a kit static mesh: its body setup holds the convex hulls (none, unless the test asks for the real boxes: opts.hulls)
        local kit = path:match('SM_Env_Prop_Veh_SDS_(%w+_01)%.')
        if kit then
            return { IsValid = function() return true end, path = path, BodySetup = { IsValid = function() return true end, AggGeom = { ConvexElems = opts.hulls and kitHulls[kit] or {} } } }
        end
        return { IsValid = function() return true end, path = path }
    end
    function LoadAsset(path) return { IsValid = function() return true end, path = path, GetFName = function() return name(path:match('([^./]+)$')) end } end
    function FName(s) return s end
    NAME_None = 'None'
    function FindAllOf(class)
        if class == 'DuneVehicle' then return game.vehicles end
        if class == 'PlayerController' then return game.controllers or {} end
        if class == 'DataTable' then return game.tables or {} end
        return {}
    end
    function RegisterHook(path, pre, post)
        if path == rules.CAN_ACTIVATE then game.canActivate = post return 1, 2 end -- (a native class, always loaded: the interaction poll)
        if path == rules.MODULE_LOOKUP then game.moduleLookup = pre return 1, 2 end -- (so is the vehicle's: which module a component is)
        local fn = pre
        game.hookCalls = game.hookCalls + 1
        if not game.classLoaded then error('class not loaded') end
        game.hooks[path] = fn
        return 1, 2
    end
    function FindFirstOf(class) if class == 'DunePlayerInput' then return game.playerInput or NULL end return NULL end
    function NotifyOnNewObject(class, fn) game.notify[class] = fn end
    function LoopInGameThreadWithDelay(ms, fn) game.loops[#game.loops + 1] = fn end
    game.dir = dir
    local function read(name)
        local f = io.open(dir .. '/Dropship/' .. name, 'r')
        if not f then return '' end
        local t = f:read('a') f:close()
        return t
    end
    game.trail = function() return read('trail.log') end
    game.events = function() return read('events.log') end
    -- the rules table the mod loaded (its own copy, not this file's): found through the upvalues of a function of the mod
    local function find(fn, seen)
        if seen[fn] then return nil end
        seen[fn] = true
        for i = 1, 255 do
            local n, v = debug.getupvalue(fn, i)
            if not n then break end
            if n == 'rules' and type(v) == 'table' then return v end
            if type(v) == 'function' then local r = find(v, seen) if r then return r end end
        end
    end
    game.modRules = function() return find(game.loops[1], {}) end
    dofile(dir .. '/Dropship/Scripts/main.lua')
    return game
end
local function logged(game, text) for _, l in ipairs(game.logs) do if l:find(text, 1, true) then return true end end return false end

-- a player controller and the pawn it holds (the character, or the vehicle while somebody drives)
local function controllerOf(pawn) return { IsValid = function() return true end, K2_GetPawn = function() return pawn end } end
local function character(x, y, z)
    local p = { teleports = {} }
    p.IsValid = function() return true end
    p.GetFullName = function() return 'BP_DunePlayerCharacter_C /Game/Maps/Survival_1.Survival_1:PersistentLevel.BP_DunePlayerCharacter_C_1' end
    p.K2_GetActorLocation = function() return { X = x, Y = y, Z = z } end
    p.K2_GetActorRotation = function() return { Pitch = 0, Yaw = 30, Roll = 0 } end
    p.K2_TeleportTo = function(self, loc, rot) self.teleports[#self.teleports + 1] = { loc = loc, rot = rot } end
    return p
end

-- The Locomotion part's skeleton, as far as the feet go: 20 foot tips (4 on each of 5 legs) and a few bones that are not tips. The pose is the
-- sway the clock stopped in: a plane dz + b x + c y over the pivot (ship frame, cm), plus the turn and the lift the mod gave the part (the
-- game's relative rotation: `conv` is how a part's pitch and roll move a point, +1 as the rules assume, -1 the other way, 0 not at all).
local function feet(c, sway, conv, base)
    local origin = base or rules.offset()
    local legs = { { 2900, 0 }, { 885, -450 }, { 885, 450 }, { -895, -450 }, { -895, 450 } } -- x, y over the pivot
    local tips = {}
    for _, l in ipairs(legs) do
        for _, d in ipairs({ { 60, 60 }, { 60, -60 }, { -60, 60 }, { -60, -60 } }) do tips[#tips + 1] = { x = l[1] + d[1], y = l[2] + d[2] } end
    end
    local bones = {}
    for i, t in ipairs(tips) do bones[i] = { name = 'Leg_' .. i .. '_Foot_L_A_02', x = t.x, y = t.y, tip = true } end
    bones[#bones + 1] = { name = 'Gears', x = 0, y = 0, z = 1175 }
    bones[#bones + 1] = { name = 'Front_Leg_Foot', x = 2900, y = 0, z = 25 }
    bones[#bones + 1] = { name = 'Center_Leg_L_Foot_L_A_01', x = 885, y = -450, z = 33 }
    c.sway = sway
    c.GetNumBones = function() return #bones end
    c.GetBoneName = function(_, i) return name(bones[i + 1].name) end
    c.K2_GetComponentLocation = function(self) return { X = 5000, Y = 7000, Z = 200 + ((self.loc or origin).Z - origin.Z) } end -- (the pivot rides with the lift)
    c.GetSocketLocation = function(self, nm)
        local b
        for _, x in ipairs(bones) do if x.name == nm.ToString() then b = x end end
        local rot, loc = self.rot or { Pitch = 0, Roll = 0 }, self.loc or origin
        local z = b.z or (self.sway.dz + self.sway.b * b.x + self.sway.c * b.y
            + conv * (math.rad(rot.Pitch) * b.x - math.rad(rot.Roll) * b.y) + (loc.Z - origin.Z))
        return { X = 5000 + b.x, Y = 7000 + b.y, Z = 200 + z }
    end
    return c
end
-- the plane the tips are on now, from the fake (what the mod should drive to level)
local function tipsPlane(c, floor)
    -- floor: over the fixed reference the lift is measured from (the floor); else over the part's own pivot, which moves with the lift
    local pz = floor and 200 or c:K2_GetComponentLocation().Z
    local pts = {}
    for i = 0, c.GetNumBones() - 1 do
        local nm = c.GetBoneName(c, i)
        if rules.isFootTip(nm.ToString()) then
            local at = c:GetSocketLocation(nm)
            pts[#pts + 1] = { x = at.X - 5000, y = at.Y - 7000, z = at.Z - pz }
        end
    end
    return rules.plane(pts)
end
-- a Carrier turned into a dropship, its clock stopped with the gears out; returns what the levelling tests need
local fresh = 0
local function stopped(sway, conv)
    fresh = fresh + 1
    local v = carrier('BP_LightOrnithopter_Choam_C_L' .. fresh, 'BP_LightOrnithopter_Choam_C', 50000 + fresh)
    local g = run({ v })
    g.classLoaded = true
    g.loops[1]()            -- the hook goes in, the shapes
    now = now + 3
    g.loops[1]()            -- the looks, the first switches, the fast clock
    local parts, loco = {}, nil
    for _, c in ipairs(v.added) do
        if c.class == 'SkeletalMeshComponent' then
            parts[#parts + 1] = c
            if c.mesh.path:find('SK_SDS_Locomotion', 1, true) then loco = c end
        end
    end
    feet(loco, sway, conv)
    now = now + 2
    g.loops[1]()            -- the clock stops
    return g, v, parts, loco
end

-- ---- the first game: a world with every kind of vehicle ------------------------------------------------------------
local A = carrier('BP_LightOrnithopter_Choam_C_1', 'BP_LightOrnithopter_Choam_C', 21357)
local B = carrier('BP_LightOrnithopter_Choam_C_2', 'BP_LightOrnithopter_Choam_C', 17290)
local L = carrier('BP_TransportOrnithopter_CHOAM_C_3', 'BP_TransportOrnithopter_CHOAM_C', 40000) -- (a Carrier: not the base class)
local C = carrier('BP_LightOrnithopter_Choam_C_4', 'BP_LightOrnithopter_Choam_C', false)
local game = run({ A, B, L, C })

check(game.notify[rules.ORNITHOPTER] ~= nil, 'waits for the first ornithopter object')
check(#game.loops == 1, 'one sweep loop')
check(next(game.hooks) == nil, 'the BeginPlay hook is not there before its class is loaded')
game.notify[rules.ORNITHOPTER]() -- an ornithopter is constructed: the class is not loaded yet in this fake
check(game.hookCalls == 1 and next(game.hooks) == nil, 'a hook that fails is retried')
game.classLoaded = true
game.loops[1]() -- one second later: the class is loaded, the hook goes in, the sweep runs
check(game.hooks[rules.BEGIN_PLAY] ~= nil, 'the BeginPlay hook is registered once the class is loaded')
check(#game.trail() > 0 and #game.events() > 0, 'the trail and the events have lines')
check(game.trail():find('ABOUT RegisterHook', 1, true) ~= nil and game.trail():find('FAILED RegisterHook', 1, true) ~= nil and game.trail():find('OK RegisterHook', 1, true) ~= nil, 'the hook registration is guarded: a failed try and the good one')

-- the wanted Carrier: first the shapes only, nothing is loaded or attached in the same second
for _, s in ipairs(A.shapes) do check(s.bUseInImmediatePhysics == false, 'its own shape ' .. s.n .. ' is switched off at once') end
check(#A.added == 1 and A.added[1].class == 'BoxComponent' and A.added[1].bUseInImmediatePhysics == true, 'only the ship plate is added at once')
check(A.mesh.scale == nil and A.mesh.loc == nil, 'and nothing else is touched yet')
check(A.m_TerminalVelocitySpeed == rules.TERMINAL_SPEED, 'except the speed cap, which is set with the shapes, before the game builds the physics')
check(game.events():find('shaped BP_LightOrnithopter_Choam_C_1', 1, true) ~= nil and game.events():find('dress ', 1, true) == nil, 'the events say shaped, not dressed')
game.loops[1]()
check(#A.added == 1, 'a sweep one second later still adds nothing')
now = now + 3
game.loops[1]() -- the looks
check(game.events():find('dressed BP_LightOrnithopter_Choam_C_1', 1, true) ~= nil, 'the events say dressed')
for _, s in ipairs(A.shapes) do check(s.bUseInImmediatePhysics == false, 'its own shape ' .. s.n .. ' is switched off') end
local boxes, skeletal, statics = {}, {}, {}
for _, c in ipairs(A.added) do
    if c.class == 'BoxComponent' then boxes[#boxes + 1] = c elseif c.class == 'SkeletalMeshComponent' then skeletal[#skeletal + 1] = c
    elseif c.class == 'StaticMeshComponent' then statics[#statics + 1] = c end
end
check(#A.added == 15 and #boxes == 1 and #skeletal == 7 and #statics == 7, 'one plate, seven parts and seven solid copies were added')
local hull = rules.shapes()[1]
check(boxes[1].bUseInImmediatePhysics == true, 'the plate is flagged for the simulation')
check(boxes[1].parent == A.root and near(boxes[1].loc.X, hull.loc.X) and near(boxes[1].loc.Z, hull.loc.Z), 'the plate is on the root, where the rules say')
check(near(boxes[1].extent.X, hull.half.X) and near(boxes[1].extent.Y, hull.half.Y) and near(boxes[1].extent.Z, hull.half.Z), 'the plate has the hull\'s size')
check(boxes[1].profile == 'VehicleImmediatePhysicsCollision', 'the plate has the vehicle shapes\' profile')
local seen = {}
for _, c in ipairs(skeletal) do
    check(c.parent == A.root, 'a part hangs on the root, not on the Mesh that is hidden')
    check(near(c.loc.X, rules.offset().X) and near(c.loc.Z, rules.offset().Z), 'a part sits at the ship pivot')
    check(c.collision == 0, 'a part has no collision')
    check(c.collisionBeforeMesh == true, 'and its collision went off BEFORE its mesh was set')
    check(c.bUseInImmediatePhysics == false, 'a part is not a simulation shape')
    check(c.animClass ~= nil and c.animClass.path == rules.ANIM_CLASS and c.animMode == 0, 'a part has the ship\'s animation controller')
    seen[c.mesh.path] = true
end
for _, p in ipairs(rules.PARTS) do check(seen[rules.meshPath(p)], 'the part ' .. p .. ' is there') end
local solidSeen = {}
for _, c in ipairs(statics) do
    check(c.parent == A.root and near(c.loc.X, rules.offset().X) and near(c.loc.Z, rules.offset().Z), 'a solid copy sits where the parts sit')
    check(c.visible == false and c.hidden == true, 'a solid copy is hidden')
    check(c.profile == rules.SOLID_PROFILE, 'a solid copy has the Carrier\'s own collision profile')
    check(c.bUseInImmediatePhysics == false, 'a solid copy is not a simulation shape')
    solidSeen[c.staticMesh.path] = true
end
for _, p in ipairs(rules.PARTS) do check(solidSeen[rules.solidPath(p)], 'the solid copy of ' .. p .. ' is there') end
check(A.mesh.scale and near(A.mesh.scale.X, rules.HIDE_SCALE), 'the Carrier\'s own look is shrunk')
check(near(A.mesh.loc.X, rules.MESH_AT.X) and near(A.mesh.loc.Z, rules.MESH_AT.Z), 'and its origin, where the pilot sits, is in the cockpit')
check(near(rules.BASE_SPEED, 148.5) and near(rules.FORWARD, 300 / 148.5), 'the base speed is the Scout\'s: 135 km/h times its own 1.1 (the cruise setting 300 flew 332 with 135)')
check(near(A.m_TerminalVelocitySpeed, rules.TERMINAL_SPEED) and rules.TERMINAL_SPEED >= rules.TOP_SPEED * 1.3 and near(rules.FORWARD * rules.BASE_SPEED, rules.TOP_SPEED), 'the speed cap is the boosted speed, above the cruise, and the modifier gives the cruise')
check(A.m_OrnithopterConfig.m_MaxSpeed == 120 and wingAsset.m_ForwardSpeedModifier == rules.WING_NORMAL, 'nothing else about the speed is touched while nobody flies')
check(A.pilot.loc == nil and A.arm.loc == nil, 'the seat and the camera are not touched')
check(A.root.extent == nil, 'the interaction box is not touched')
check(game.events():find('asleep=true', 1, true) ~= nil, 'the events say it was asleep')
check(game.trail():match('OK sweep\n$') ~= nil, 'no step is left open in the trail')
check(game.trail():find('ABOUT load Body', 1, true) ~= nil and game.trail():find('ABOUT mesh Roof', 1, true) ~= nil and game.trail():find('ABOUT collision Hull', 1, true) ~= nil, 'every load, add, collision and mesh call of the looks has its own trail line')
check(game.trail():find('ABOUT load solid Roof', 1, true) ~= nil and game.trail():find('ABOUT solid collision Hull', 1, true) ~= nil and game.trail():find('ABOUT animation Drive', 1, true) ~= nil, 'and so does every solid copy and every controller')

check(B.m_TerminalVelocitySpeed == 250 and B.m_OrnithopterConfig.m_MaxSpeed == 120, 'the real Carrier keeps its speed cap')
-- the every-second pass: the dressed ship is on the ground, nobody in it
local function switches(c) return c.instance end
for _, c in ipairs(skeletal) do
    local i = switches(c)
    check(i ~= nil and i.bExtendGears == true and i.bOpenExit_L == true and i.bOpenExit_R == true and i.bOpenDrives == false and i.bOpenHull == true and i.bIdle == false,
        'on the ground a part\'s switches say gears out, exits open, drives closed, hull open')
    check(c.GlobalAnimRateScale == rules.CLOCK.fast, 'the first setting runs fast, so the ship does not unfold in front of the player')
end
for _, c in ipairs(statics) do check(c.collision == 3, 'nobody drives: the solid copies are on') end
now = now + 2
game.loops[1]()
for _, c in ipairs(skeletal) do check(c.GlobalAnimRateScale == rules.CLOCK.stopped, 'a second later the clock stops: no bobbing') end

-- the pilot gets in, the ship takes off and boosts, then lands and the pilot gets out
local function sweep(seconds) now = now + seconds game.loops[1]() end
A.m_bIsPossessed = true
sweep(1)
check(wingAsset.m_ForwardSpeedModifier == rules.FORWARD, 'a pilot in a dropship: the shared wing asset flies the cruise speed')
for _, c in ipairs(statics) do check(c.collision == 0, 'a pilot is in: the solid copies are off, so the game lets the pilot out') end
for _, c in ipairs(skeletal) do
    check(c.instance.bOpenHull == true and c.instance.bExtendGears == true, 'player in: the hull is open already and stays so')
    check(c.GlobalAnimRateScale == rules.CLOCK.stopped, 'nothing plays when the player gets in: the clock stays stopped')
end
sweep(rules.CLOCK.seconds)
A.carrierAnim.FlightMode = 3
A.speed = 60
sweep(1)
for _, c in ipairs(skeletal) do
    check(c.GlobalAnimRateScale == rules.CLOCK.play, 'a change (the take-off) runs the clock')
    check(c.instance.bExtendGears == false and c.instance.bOpenExit_L == false and c.instance.bOpenExit_R == false and c.instance.bOpenDrives == true and c.instance.bOpenHull == true, 'taking off: gears in, exits closed, drives open')
end
sweep(rules.CLOCK.seconds)
A.speed = rules.TOP_SPEED * 1.4 -- boosted: 40 % over the cruise
sweep(1)
for _, c in ipairs(skeletal) do check(c.instance.bOpenHull == false and c.instance.bOpenDrives == false, 'boost on: hull and drives close') end
sweep(rules.CLOCK.seconds)
A.speed = rules.TOP_SPEED * 1.02 -- the unboosted cruise
sweep(1)
for _, c in ipairs(skeletal) do check(c.instance.bOpenHull == true and c.instance.bOpenDrives == true, 'boost off: hull and drives open') end
sweep(rules.CLOCK.seconds)
A.carrierAnim.FlightMode = 2
A.speed = 5
sweep(1)
for _, c in ipairs(skeletal) do check(c.instance.bExtendGears == true and c.instance.bOpenExit_L == true and c.instance.bOpenDrives == false, 'landing: gears out, exits open, drives close') end
sweep(rules.CLOCK.seconds)
local hero = character(1000, 2010, 5300) -- inside the cockpit, a little to the ship's right
game.controllers = { controllerOf(A) }
sweep(1) -- still holding the vehicle: not out yet
check(#hero.teleports == 0, 'nobody is moved while the controller holds the ship')
A.m_bIsPossessed = false
sweep(1) -- the seat let go, but the controller still points at the ship
check(wingAsset.m_ForwardSpeedModifier == rules.WING_NORMAL, 'the pilot is out: the shared wing asset is put back, the real Scouts fly as always')
check(#hero.teleports == 0 and A.m_bIsPossessed == false, 'the controller has not moved to the character yet: nobody is moved')
for _, c in ipairs(statics) do check(c.collision == 0 or c.collision == 3, 'collision stays a game value') end
game.controllers = { controllerOf(hero) }
sweep(1)
check(#hero.teleports == 1, 'the player is put on the ground once the controller holds the character')
local spot = rules.exitSpot({ X = 1000, Y = 2000, Z = 5000 }, 0, { X = 1000, Y = 2010, Z = 5300 })
check(near(hero.teleports[1].loc.X, spot.X) and near(hero.teleports[1].loc.Y, spot.Y) and near(hero.teleports[1].loc.Z, spot.Z), 'beside the hull, where the rules say')
check(hero.teleports[1].rot.Yaw == 30, 'and keeps the way they were facing')
check(game.events():find('put on the ground', 1, true) ~= nil, 'the events say so')
sweep(1) sweep(1)
check(#hero.teleports == 1, 'and only once')
for _, c in ipairs(skeletal) do check(c.instance.bOpenHull == true, 'player out: the hull stays open') end
for _, c in ipairs(statics) do check(c.collision == 3, 'and the solid copies are on again') end
local changes = 0
for _ in game.events():gmatch('mode=') do changes = changes + 1 end
sweep(1) sweep(1)
local after = 0
for _ in game.events():gmatch('mode=') do after = after + 1 end
check(after == changes, 'a sweep with no change sets nothing and logs nothing')

-- the ones that stay
check(#B.added == 0 and B.shapes[2].bUseInImmediatePhysics == true and B.mesh.scale == nil, 'the older Carrier is untouched')
check(#L.added == 0 and L.mesh.scale == nil, 'the Carrier is untouched')
check(#C.added == 0 and C.mesh.scale == nil, 'a Carrier without an id yet is left for the next pass')
check(game.events():find('no persistence id yet', 1, true) ~= nil, 'and the events say so')
check(logged(game, 'kept BP_LightOrnithopter_Choam_C_2 as it was'), 'the log says the real Carrier was kept')

-- passes again: nothing doubles; the Carrier that got its id is converted by the sweep
game.loops[1]()
game.loops[1]()
check(#A.added == 15, 'a later sweep adds nothing')
C.m_VehiclePersistenceComponent.UID = nil
C.m_VehiclePersistenceComponent = { IsValid = function() return true end, UID = { UID = 25000 } }
game.loops[1]()
check(#C.added == 1, 'a Carrier that gets its id later is converted by the sweep (shapes first)')

-- ---- the BeginPlay path --------------------------------------------------------------------------------------------
local D = carrier('BP_LightOrnithopter_Choam_C_5', 'BP_LightOrnithopter_Choam_C', 30001)
table.insert(game.vehicles, D)
game.hooks[rules.BEGIN_PLAY]({ get = function() return D end })
check(#D.added == 1 and D.mesh.scale == nil and game.events():find('via BeginPlay', 1, true) ~= nil, 'a Carrier starting gets its shapes from its BeginPlay, and nothing else')
game.loops[1]()
check(#D.added == 1, 'its looks wait for the clock')
now = now + 3
game.loops[1]()
check(#D.added == 15 and D.mesh.scale ~= nil, 'and come with the next sweep')
check(not logged(game, 'already awake'), 'a sleeping Carrier gets no warning')
local E = carrier('BP_LightOrnithopter_Choam_C_6', 'BP_LightOrnithopter_Choam_C', 30002, { awake = true })
table.insert(game.vehicles, E)
game.hooks[rules.BEGIN_PLAY]({ get = function() return E end })
check(logged(game, 'already awake'), 'a Carrier that is awake is converted with a warning')
game.hooks[rules.BEGIN_PLAY]({ get = function() return NULL end }) -- a null self does nothing and touches nothing

-- ---- a failing step does not stop the others ------------------------------------------------------------------------
local F = carrier('BP_LightOrnithopter_Choam_C_7', 'BP_LightOrnithopter_Choam_C', 30003, { noSkeletal = true })
table.insert(game.vehicles, F)
game.hooks[rules.BEGIN_PLAY]({ get = function() return F end })
now = now + 3
game.loops[1]()
check(game.trail():find('FAILED add Body', 1, true) ~= nil and game.events():find('FAILED add Body', 1, true) ~= nil, 'a part that cannot be added is a FAILED line')
check(F.mesh.scale ~= nil and near(F.mesh.loc.Z, rules.MESH_AT.Z), 'the steps after it still ran')

-- ---- the crash guard -------------------------------------------------------------------------------------------------
local G = carrier('BP_LightOrnithopter_Choam_C_8', 'BP_LightOrnithopter_Choam_C', 30004)
local off = run({ G }, { trail = 'BUILD ' .. rules.BUILD .. '\n12:00:00 ABOUT mesh Hull\n' })
check(next(off.notify) == nil and #off.loops == 0, 'after a crash inside a step the mod registers nothing')
check(logged(off, 'OFF') and logged(off, 'mesh Hull'), 'and says where it stopped')
check(#G.added == 0, 'and touches no vehicle')
for _, last in ipairs({ 'RegisterHook', 'sweep', 'BeginPlay hook' }) do
    local g = run({ G }, { trail = 'BUILD ' .. rules.BUILD .. '\n12:00:00 OK sweep\n12:00:01 ABOUT ' .. last .. '\n' })
    check(next(g.notify) == nil and #g.loops == 0 and logged(g, 'OFF') and logged(g, last), 'a crash inside "' .. last .. '" turns the mod off')
    check(g.trail():find('ABOUT ' .. last, 1, true) ~= nil, 'and leaves the trail for the user to read')
end
-- a trail of another build (or an old one without the build line) does not count
for _, old in ipairs({ '12:00:00 ABOUT ship X\n', 'BUILD 0\n12:00:00 ABOUT ship X\n' }) do
    local g = run({ G }, { trail = old })
    check(#g.loops == 1 and not logged(g, 'OFF'), 'the stuck trail of an older build is ignored')
    check(g.trail():sub(1, #('BUILD ' .. rules.BUILD .. '\n')) == 'BUILD ' .. rules.BUILD .. '\n', 'and the trail starts again with this build\'s line')
end
local ok = run({}, { trail = 'BUILD ' .. rules.BUILD .. '\n12:00:00 ABOUT mesh X\n12:00:01 OK mesh X\n' })
check(#ok.loops == 1, 'a trail that ends with OK does not stop the mod')
check(ok.trail():match('^BUILD ' .. rules.BUILD .. '\n') ~= nil and not ok.trail():find('FAILED', 1, true), 'and a clean start has the build line and no failure')
check(ok.events() == '', 'and no events')

-- the trail does not grow for ever: the sweep writes to it twice a second
local big = run({}, {})
for _ = 1, 1000 do big.loops[1]() end
local lines = 0
for _ in big.trail():gmatch('\n') do lines = lines + 1 end
check(lines < 500 and big.trail():match('OK sweep\n$') ~= nil and big.trail():match('^BUILD ' .. rules.BUILD .. '\n') ~= nil, 'the trail is cut back, keeps its build line and ends well')

-- the landing gear on the floor: the clock stopped mid-sway, the feet stand on a tilted plane; the next pass turns the parts level and lifts them
do
    local TILT = { dz = -4, b = -0.0065, c = -0.0235 }
    local function level(c) local p = tipsPlane(c, true) return math.abs(p.b) < 3e-4 and math.abs(p.c) < 3e-4 and math.abs(p.dz - rules.TIP_Z) < 1 end
    local g, v, parts, loco = stopped(TILT, 1)
    check(not level(loco), 'before: the feet stand on a tilted plane, under the floor')
    local before = g.events():find('feet of', 1, true)
    check(before == nil, 'the feet are not measured in the same pass that stops the clock')
    now = now + 1
    g.loops[1]()
    check(level(loco), 'the next pass turned the parts level and lifted the feet onto the floor')
    check(g.events():find('turned', 1, true) ~= nil and g.events():find('feet of BP_LightOrnithopter_Choam_C_L', 1, true) ~= nil, 'and the events say so, with the measured tilt')
    for _, c in ipairs(parts) do
        check(near(c.rot.Pitch, loco.rot.Pitch) and near(c.rot.Roll, loco.rot.Roll) and near(c.loc.Z, loco.loc.Z) and near(c.loc.X, rules.offset().X) and near(c.loc.Y, rules.offset().Y),
            'every part got the same turn and lift, and stayed at the pivot in X and Y')
    end
    check(near(loco.rot.Pitch, math.deg(0.0065), 5e-2) and near(loco.rot.Roll, -math.deg(0.0235), 5e-2) and near(loco.rot.Yaw, 0), 'the turn undoes the measured tilt and does not yaw')
    local rolls = loco.rot.Roll
    now = now + 5
    g.loops[1]() g.loops[1]()
    check(near(loco.rot.Roll, rolls), 'passes with the clock stopped do not touch the parts again')

    -- the game's rotation convention the other way round: the first try makes it worse, the second works
    local g2, _, parts2, loco2 = stopped(TILT, -1)
    now = now + 1
    g2.loops[1]()
    check(level(loco2), 'with the opposite turning convention the second try levels the feet')
    -- a rotation that changes nothing: the parts are left unturned, only lifted
    local g3, _, parts3, loco3 = stopped(TILT, 0)
    now = now + 1
    g3.loops[1]()
    check(near(loco3.rot.Pitch, 0) and near(loco3.rot.Roll, 0), 'a turn that changes nothing is taken back')
    check(g3.events():find('did not help', 1, true) ~= nil, 'and the events say so')
    check(math.abs(tipsPlane(loco3, true).dz - rules.TIP_Z) < 1, 'the lift is still done')
    -- a ship already level: nothing is turned
    local g4, _, _, loco4 = stopped({ dz = 0.2, b = 0.0001, c = -0.0001 }, 1)
    now = now + 1
    g4.loops[1]()
    check(g4.events():find('level already', 1, true) ~= nil and near(loco4.rot.Pitch, 0) and near(loco4.rot.Roll, 0), 'a ship that is level is not turned')
    -- in the air the gears are in: the feet are not levelled (and a change while the pass is pending does not level a moving pose)
    local g6, v6 = stopped(TILT, 1)
    v6.carrierAnim.FlightMode = 3
    now = now + 1 g6.loops[1]() -- takes off: the clock runs again before the pending pass
    now = now + 5 g6.loops[1]() -- and stops: pending again
    now = now + 1 g6.loops[1]()
    check(g6.events():find('feet of', 1, true) == nil, 'a ship in the air with its gears in is not levelled')
    -- the pilot gets in while the pass is pending: nothing plays any more (the hull is open already), so the feet are measured as always
    local g7, v7, _, loco7 = stopped(TILT, 1)
    v7.m_bIsPossessed = true
    now = now + 1 g7.loops[1]()
    now = now + 1 g7.loops[1]()
    check(g7.events():find('feet of', 1, true) ~= nil and level(loco7), 'a pilot getting in does not hold the levelling back: the clock did not run')
    -- landing again and again, each time in another sway: the lift is each measurement's own, not the sum of them (2026-12-16 the ship
    -- climbed about 30 cm a landing: 2 m above the player's collision after nine)
    local g8, v8, _, loco8 = stopped(TILT, 1)
    now = now + 1 g8.loops[1]()
    local swayed = { { dz = -60, b = 0.01, c = 0.02 }, { dz = 35, b = -0.005, c = 0.01 }, { dz = -25, b = 0.002, c = -0.02 }, { dz = -4, b = -0.0065, c = -0.0235 } }
    for i, sway in ipairs(swayed) do
        v8.carrierAnim.FlightMode = 3
        now = now + 1 g8.loops[1]()  -- takes off
        now = now + 5 g8.loops[1]()  -- the clock stops, the gears in
        loco8.sway = sway
        v8.carrierAnim.FlightMode = 2
        now = now + 1 g8.loops[1]()  -- lands: the gears out, the clock runs
        now = now + 5 g8.loops[1]()  -- and stops
        now = now + 1 g8.loops[1]()  -- the feet are measured
        check(level(loco8), 'landing ' .. i .. ' in another sway: the feet are level and on the floor again, the lifts do not add up')
    end
    -- the floor itself: a trace straight down under each foot decides the lift, not the plane's own height (the first Scout test had the feet 154 cm in the air)
    local TRACE = { dz = -72, b = 0, c = 0 }
    local function tipZ(c, front)
        local out = {}
        for i = 0, c.GetNumBones() - 1 do
            local nm = c.GetBoneName(c, i)
            if rules.isFootTip(nm.ToString()) then
                local at = c:GetSocketLocation(nm)
                if front == nil or (at.X > 7000) == front then out[#out + 1] = at.Z end
            end
        end
        return out
    end
    local g9, _, _, loco9 = stopped(TRACE, 1)
    g9.floorAt = function() return 215 end
    now = now + 1 g9.loops[1]()
    check(math.abs(tipsPlane(loco9, true).dz - (rules.TIP_Z + 15)) < 1, 'a floor 15 cm over the old reference: the feet go to it, not to the plane\'s own height')
    check(g9.events():find('92.0 cm to the floor', 1, true) ~= nil, 'and the events say how far the floor was (the feet bones stand FEET_OVER over it)')
    -- the foot that reaches deepest decides: a floor 30 cm higher under the front legs puts those feet on it and the others 30 cm over theirs
    local g10, _, _, loco10 = stopped(TRACE, 1)
    g10.floorAt = function(x) return x > 7000 and 230 or 200 end
    now = now + 1 g10.loops[1]()
    local lowest = math.huge
    for _, z in ipairs(tipZ(loco10, true)) do lowest = math.min(lowest, z) end
    local rear = math.huge
    for _, z in ipairs(tipZ(loco10, false)) do rear = math.min(rear, z) end
    check(math.abs(lowest - (230 + rules.FEET_OVER)) < 1.5 and math.abs(rear - (230 + rules.FEET_OVER)) < 1.5, 'the feet stand level 5 cm over the floor under the deepest foot (a rigid ship does not tilt to the slope)')
    check(rear - 200 > 28, 'the rear feet are over their own, lower floor')
    -- a hit 6 m over the feet is not a floor: the plane's own height, and the events say so
    local g11, _, _, loco11 = stopped(TRACE, 1)
    g11.floorAt = function() return 800 end
    now = now + 1 g11.loops[1]()
    check(math.abs(tipsPlane(loco11, true).dz - rules.TIP_Z) < 1 and g11.events():find('no floor found', 1, true) ~= nil, 'a "floor" far over the feet is not taken for one')
    -- the feet cannot be read (no skeleton): the events say so and the ship is untouched
    local v5 = carrier('BP_LightOrnithopter_Choam_C_L99', 'BP_LightOrnithopter_Choam_C', 59999)
    local g5 = run({ v5 })
    g5.classLoaded = true
    g5.loops[1]() now = now + 3 g5.loops[1]() now = now + 2 g5.loops[1]() now = now + 1 g5.loops[1]()
    check(g5.events():find('cannot be read', 1, true) ~= nil, 'a skeleton that cannot be read is an event, not an error')
end

-- ---- the parts as modules (the shipped build: the dressing route is off) -----------------------------------------------------------
do
    -- a static handle the game builds for a welded part: named like the slot, with the part's kit mesh, and its decal component
    local function handle(v, slot, meshName, extensions)
        local c = component('StaticMeshComponent', slot)
        c.children = {}
        c.StaticMesh = { IsValid = function() return true end, GetFName = function() return name(meshName) end }
        c.parent = v.mesh
        -- the place the game gave it: a socket, a place off the origin, a turn and a scale (the look must take all of them)
        c.AttachSocketName, c.RelativeLocation = 'Slot_' .. slot, { X = 10, Y = 20, Z = 30 }
        c.RelativeRotation, c.RelativeScale3D = { Pitch = 1, Yaw = 2, Roll = 3 }, { X = 1, Y = 1, Z = 0.75 }
        v.list[#v.list + 1] = c
        local d = component('StaticMeshComponent', slot .. '_MeshDecals_7')
        d.StaticMesh = { IsValid = function() return true end, GetFName = function() return name(meshName .. '_MD') end }
        d.parent = c
        v.list[#v.list + 1] = d
        c.children[#c.children + 1] = d
        -- the module's extension meshes (the cockpit's glass, the boost's flames): children of the handle with names of their own
        local kids = {}
        for _, n in ipairs(extensions or {}) do
            local e = component('StaticMeshComponent', n)
            e.StaticMesh = { IsValid = function() return true end, GetFName = function() return name('SM_' .. n) end }
            e.parent = c
            v.list[#v.list + 1] = e
            c.children[#c.children + 1] = e
            kids[#kids + 1] = e
        end
        -- the hidden shadow proxy: the same kit mesh (the row's weapon-collision mesh), listed after the handle, hanging under it
        local proxy = component('StaticMeshComponent', slot .. '_None_ShadowProxyMesh')
        proxy.StaticMesh = c.StaticMesh
        proxy.parent = c
        v.list[#v.list + 1] = proxy
        return c, d, proxy, kids
    end
    local function remove(v, c) for i, x in ipairs(v.list) do if x == c then table.remove(v.list, i) break end end end
    local function looksOf(v) local out = {} for _, c in ipairs(v.added) do if c.class == 'SkeletalMeshComponent' then out[#out + 1] = c end end return out end
    local function at3(c, p) return c.loc ~= nil and near(c.loc.X, p.X) and near(c.loc.Y, p.Y) and near(c.loc.Z, p.Z) end
    local DRIVE, SECOND = 'SM_Env_Prop_Veh_SDS_Drive_01', 'SM_Env_Prop_Veh_SDS_Cockpit_01' -- (the Hull has no static handle: its row has no kit mesh)

    local plain = carrier('BP_LightOrnithopter_Choam_C_N1', 'BP_LightOrnithopter_Choam_C', 59999)
    local ship = carrier('BP_LightOrnithopter_Choam_C_N2', 'BP_LightOrnithopter_Choam_C', 59998)
    local buggy = carrier('BP_Buggy_C_N3', 'BP_Buggy_C', 59997)
    local engine, engineDecal = handle(ship, 'Engine', DRIVE)
    handle(buggy, 'Engine', DRIVE)
    local g = run({ plain, ship, buggy }, { dressing = false })
    check(g.hookCalls == 0 and next(g.notify) == nil, 'nothing is hooked: the dressing route does not run')
    g.loops[1]()
    check(#plain.added == 0 and plain.shapes[2].bUseInImmediatePhysics == true and plain.mesh.scale == nil, 'a Carrier of a high id is not dressed: nothing added, its shapes and look untouched')
    check(#looksOf(buggy) == 0, 'a vehicle that is not a Carrier is left alone')
    local look = looksOf(ship)[1]
    check(#looksOf(ship) == 1 and look and look.mesh and look.mesh.path:find('SK_SDS_Drive', 1, true), 'the Drive handle on a Carrier gets the Drive\'s skeletal look')
    check(look.parent == ship.mesh, 'the look hangs under the handle\'s parent (not under the handle, and not under the shadow proxy that carries the same mesh)')
    check(look.socket == 'Slot_Engine' and look.loc.X == 10 and look.loc.Y == 20 and look.loc.Z == 30 and look.rot.Pitch == 1 and look.rot.Yaw == 2 and look.rot.Roll == 3
        and look.scale.Z == 0.75, 'it takes the handle\'s own socket, place, turn and scale')
    check(look.collisionBeforeMesh == true and look.collision == 0, 'its collision was off before its mesh was set')
    check(look.forcedLod == 1, 'its detail level is forced to the finest (made in code it was drawn in the coarsest)')
    check(look.animClass ~= nil and look.animMode == 0 and look.instance ~= nil, 'the ship\'s animation controller is on it')
    check(look.visible == true and look.hidden == false, 'the look is shown, explicitly (a look made under a hidden handle came out invisible)')
    check(engine.visible == false and engineDecal.visible == false, 'the handle and its decal component are hidden (the handle is still there for the torch to aim at)')
    check(g.events():find('shown Drive on BP_LightOrnithopter_Choam_C_N2', 1, true) ~= nil, 'the event log says so')
    g.loops[1]() g.loops[1]()
    check(#looksOf(ship) == 1 and #ship.added == 1, 'the next passes make nothing more')

    -- the part is torched off: its handle is destroyed (the look stays, hidden); welded again: a new handle, the look shown again
    remove(ship, engine) remove(ship, engineDecal)
    g.loops[1]()
    check(look.visible == false and #looksOf(ship) == 1, 'the handle is gone: the look is hidden, not destroyed or made again')
    check(g.events():find('hidden Drive on BP_LightOrnithopter_Choam_C_N2', 1, true) ~= nil, 'and the log says so')
    local again, againDecal = handle(ship, 'Engine', DRIVE)
    again.visible, againDecal.visible = true, true
    g.loops[1]()
    check(look.visible == true and again.visible == false and againDecal.visible == false and #looksOf(ship) == 1,
        'welded again: the new handle is hidden, the same look is shown, none made')

    -- the game hides a look that is shown: it is shown again (and the log says so, the first times)
    look.visible = false
    g.loops[1]()
    check(look.visible == true and g.events():find('the Drive look on BP_LightOrnithopter_Choam_C_N2 was hidden by something else: shown again', 1, true) ~= nil,
        'a look the game hid is shown again, and the log says so')
    g.loops[1]()
    check(look.visible == true, 'and it stays shown')

    -- two parts, each its own look; a part whose look component was lost is made again
    local tail = handle(ship, 'Cockpit', SECOND)
    g.loops[1]()
    check(#looksOf(ship) == 2 and looksOf(ship)[2].mesh.path:find('SK_SDS_Cockpit', 1, true) and tail.visible == false, 'a second part (the Cockpit) gets its own look')
    local lostLook = looksOf(ship)[2]
    lostLook.IsValid = function() return false end
    g.loops[1]()
    check(#looksOf(ship) == 3 and looksOf(ship)[3].visible == true, 'a look that is no longer valid is made again')
    -- the Carrier is gone: the pass forgets it without a call on it
    ship.IsValid = function() return false end
    g.loops[1]()
    check(true, 'a destroyed Carrier is dropped from the list')
    check(g.events():find('FAILED', 1, true) == nil and g.trail():match('OK [^\n]*\n$') ~= nil, 'no step failed, and the trail ends on an OK')

    -- the other five parts: each static kit handle gets its own look; what the game hangs under a handle is hidden with it; the Chassis is the
    -- Carrier's own mesh on a Carrier whose chassis module is the tier-7 row
    local function lookWith(v, part)
        for _, c in ipairs(looksOf(v)) do if c.mesh and c.mesh.path:find('SK_SDS_' .. part, 1, true) then return c end end
    end
    local KIT = 'SM_Env_Prop_Veh_SDS_'
    local v = carrier('BP_LightOrnithopter_Choam_C_N5', 'BP_LightOrnithopter_Choam_C', 59990)
    local psu = handle(v, 'PSU', KIT .. 'Body_01')
    local cockpit, _, _, glass = handle(v, 'Cockpit', KIT .. 'Cockpit_01', { 'CTO_Cockpit_Glass', 'CTO_Interior' })
    local boost, _, _, flames = handle(v, 'BoostModule', KIT .. 'Roof_01', { 'ExhaustFlames' })
    local wing = handle(v, 'WingsFL', KIT .. 'LocoMotion_01')
    local g = run({ v }, { dressing = false })
    g.loops[1]()
    check(#looksOf(v) == 4 and lookWith(v, 'Body') and lookWith(v, 'Cockpit') and lookWith(v, 'Roof') and lookWith(v, 'Locomotion'),
        'the Body (generator slot), the Cockpit, the Roof (boost slot) and the Locomotion (a wing slot) each get their skeletal look')
    check(psu.visible == false and cockpit.visible == false and boost.visible == false and wing.visible == false, 'and their handles are hidden')
    check(cockpit.propagated == true and glass[1].visible == false and glass[2].visible == false and flames[1].visible == false,
        'what the game hangs under a handle (the cockpit\'s glass and interior, the boost\'s flames) is hidden with it')
    check(lookWith(v, 'Cockpit').visible == true and lookWith(v, 'Roof').visible == true, 'while the looks are shown')
    -- an extension mesh made after the handle was hidden is hidden at the next pass
    local late = component('StaticMeshComponent', 'CTO_UT_Module_01')
    late.parent = cockpit
    cockpit.children[#cockpit.children + 1] = late
    v.list[#v.list + 1] = late
    g.loops[1]()
    check(late.visible == false, 'a mesh made under the handle later is hidden at the next pass')

    -- a part welded into two slots (the Locomotion goes into any of the four wing slots): one look, at the first handle by name; the other handle is hidden
    local wing2, wing2Decal = handle(v, 'WingsBR', KIT .. 'LocoMotion_01')
    g.loops[1]()
    check(#looksOf(v) == 4 and wing.visible == false and wing2.visible == false and wing2Decal.visible == false, 'two wings: still one Locomotion look, both handles and the decal hidden')
    local wingLook = lookWith(v, 'Locomotion')
    check(wingLook.socket == 'Slot_WingsFL', 'the look made before stays where it is')

    -- the seat: the handles are solid (the game refuses to let the pilot out while they are on), so their collision is off while somebody drives and
    -- the player is put on the ground beside the hull when they leave the seat (the dressing route's rules, shared)
    check(psu.collision == 3 and cockpit.collision == 3 and wing.collision == 3, 'nobody drives: the handles\' collision is on')
    v.m_bIsPossessed = true
    g.loops[1]()
    check(psu.collision == 0 and cockpit.collision == 0 and boost.collision == 0 and wing.collision == 0 and wing2.collision == 0, 'a pilot is in: the handles\' collision is off, both wings\' too')
    v.m_bIsPossessed = false
    local hero = character(1000, 2010, 5300)
    g.controllers = { controllerOf(v) }
    g.loops[1]()
    check(#hero.teleports == 0 and psu.collision == 3, 'the seat let go but the controller still holds the Carrier: nobody is moved, the collision is on again')
    g.controllers = { controllerOf(hero) }
    g.loops[1]()
    local spot = rules.exitSpot({ X = 1000, Y = 2000, Z = 5000 }, 0, { X = 1000, Y = 2010, Z = 5300 })
    check(#hero.teleports == 1 and near(hero.teleports[1].loc.X, spot.X) and near(hero.teleports[1].loc.Y, spot.Y) and near(hero.teleports[1].loc.Z, spot.Z),
        'the player is put on the ground beside the hull, once')
    g.loops[1]()
    check(#hero.teleports == 1, 'and only once')

    -- the ship's wing data is another asset than the usual one: its own value comes back when the pilot leaves, not a fixed one
    local other = { IsValid = function() return true end, m_ForwardSpeedModifier = 1.37 }
    local ws = carrier('BP_LightOrnithopter_Choam_C_N12', 'BP_LightOrnithopter_Choam_C', 59983)
    ws.m_OrnithopterConfig.m_LocomotionModifierDataAsset = other
    handle(ws, 'Engine', DRIVE)
    local gw = run({ ws }, { dressing = false })
    gw.loops[1]()
    check(other.m_ForwardSpeedModifier == 1.37, 'nobody flies: the wing data is untouched')
    ws.m_bIsPossessed = true
    gw.loops[1]()
    check(near(other.m_ForwardSpeedModifier, rules.FORWARD), 'a pilot is in: the ship\'s wing data is raised to the cruise')
    ws.m_bIsPossessed = false
    gw.loops[1]()
    check(other.m_ForwardSpeedModifier == 1.37, 'the pilot is out: the wing data has its own value again')
    other.m_ForwardSpeedModifier = rules.FORWARD -- (left raised by an earlier run of the mod)
    ws.m_bIsPossessed = true
    gw.loops[1]() ws.m_bIsPossessed = false gw.loops[1]()
    check(other.m_ForwardSpeedModifier == rules.WING_NORMAL, 'a value left raised is not taken for the game\'s own: the constant is put back')

    -- a part welded into three slots from the start: one look, at the first handle by name
    local two = carrier('BP_LightOrnithopter_Choam_C_N11', 'BP_LightOrnithopter_Choam_C', 59984)
    local w1, w1d = handle(two, 'WingsFL', KIT .. 'LocoMotion_01')
    local w2, w2d = handle(two, 'WingsBL', KIT .. 'LocoMotion_01')
    local w3, w3d = handle(two, 'WingsFR', KIT .. 'LocoMotion_01')
    for _, w in ipairs({ w1, w2, w3 }) do w.RelativeLocation, w.RelativeRotation = { X = 0, Y = 0, Z = 0 }, { Pitch = 0, Yaw = 0, Roll = 0 } end -- (as the game hangs them)
    run({ two }, { dressing = false }).loops[1]()
    check(#looksOf(two) == 1 and lookWith(two, 'Locomotion').socket == 'Slot_WingsBL', 'three wings from the start: one look, at the first handle by name')
    local to = rules.nativeShift()
    check(near(w1.RelativeLocation.X, to.X) and near(w1.RelativeLocation.Z, to.Z) and near(w3.RelativeLocation.X, to.X) and near(w3.RelativeLocation.Z, to.Z) and near(w2.RelativeLocation.Z, to.Z),
        'the extra handles are lowered to the ship\'s place like the first: none stands 2 m up and 15 m ahead as a solid ghost')
    check(w1.visible == false and w2.visible == false and w3.visible == false and w1d.visible == false and w2d.visible == false and w3d.visible == false,
        'and all three handles and their decals are hidden')

    -- the Chassis: the game's table of module rows (a module list holds a row's place in it), a Carrier deployed with the tier-7 chassis row
    local ROWS = { 'OrnithopterLightBoost_6', 'OrnithopterLightChassis_6', 'OrnithopterLightChassis_7', 'OrnithopterLightEngine_6' }
    local moduleTable = { IsValid = function() return true end, GetFName = function() return name('CDT_BaseVehicleModules') end,
        ForEachRow = function(_, fn) for _, n in ipairs(ROWS) do fn(n) end end } -- (the game hands the callback the row name as a plain string)
    local otherTable = { IsValid = function() return true end, GetFName = function() return name('DT_Something') end, ForEachRow = function() error('not this one') end }
    local function modules(v2, ...)
        local list = {}
        for _, idx in ipairs({ ... }) do list[#list + 1] = { ModuleRowIdx = idx } end
        v2.m_VehicleModules = { m_Items = setmetatable({ GetArrayNum = function() return #list end }, { __index = function(_, k) return list[k] end }) }
    end
    local dropship = carrier('BP_LightOrnithopter_Choam_C_N6', 'BP_LightOrnithopter_Choam_C', 59989)
    local normal = carrier('BP_LightOrnithopter_Choam_C_N7', 'BP_LightOrnithopter_Choam_C', 59988)
    local cut = carrier('BP_LightOrnithopter_Choam_C_N8', 'BP_LightOrnithopter_Choam_C', 59987)
    modules(dropship, 3, 2) -- Engine_6 and Chassis_7 (row 2, counting from 0)
    modules(normal, 1, 3)
    modules(cut, 99)
    local g2 = run({ dropship, normal, cut }, { dressing = false })
    g2.tables = { otherTable, moduleTable }
    g2.loops[1]()
    local chassis = lookWith(dropship, 'Chassis')
    check(#looksOf(dropship) == 1 and chassis, 'a Carrier whose module list holds the tier-7 chassis row gets the Chassis look')
    local SHIFT = rules.nativeShift()
    check(chassis.parent == dropship.mesh and chassis.socket == 'Body' and chassis.loc.X == SHIFT.X and chassis.loc.Y == SHIFT.Y and chassis.loc.Z == SHIFT.Z,
        'it hangs under the Carrier\'s own mesh, on the socket every module uses, at the ship\'s place')
    check(dropship.mesh.visible == false and dropship.mesh.propagated == false, 'the Carrier\'s own chassis mesh is hidden alone (the parts under it stay)')
    check(chassis.visible == true and g2.events():find('shown Chassis on BP_LightOrnithopter_Choam_C_N6', 1, true) ~= nil, 'the look is shown and the log says so')
    check(chassis.forcedLod == 1, 'the Chassis look has the finest detail too')
    local function solidsOf(v2) local out = {} for _, c in ipairs(v2.added) do if c.class == 'StaticMeshComponent' then out[#out + 1] = c end end return out end
    local solid = solidsOf(dropship)[1]
    check(#solidsOf(dropship) == 1 and solid.staticMesh and solid.staticMesh.path:find('SM_Env_Prop_Veh_SDS_Chassis_01', 1, true), 'the Chassis part gets one hidden copy of the kit\'s Chassis, for its collision')
    check(solid.parent == dropship.mesh and solid.socket == 'Body' and solid.loc.X == SHIFT.X and solid.loc.Z == SHIFT.Z and solid.visible == false and solid.profile == rules.SOLID_PROFILE, 'under the Carrier\'s mesh at the look\'s place, hidden, with the Carrier\'s collision profile')
    check(dropship.mesh.responses and dropship.mesh.responses[2] == 0 and dropship.mesh.collision == nil, 'and the Carrier\'s own chassis lets the player\'s channel through, nothing else (its collision stays on for the torch)')
    g2.loops[1]()
    check(#solidsOf(dropship) == 1 and #dropship.added == 2, 'the next pass makes neither again')
    check(solid.collision == 3 or solid.collision == nil, 'nobody drives: the copy collides')
    dropship.m_bIsPossessed = true
    g2.loops[1]()
    check(solid.collision == 0 and dropship.mesh.responses[2] == 0, 'a pilot is in: the copy\'s collision is off (the game would not let the pilot out); the Carrier\'s own chassis still lets the player through')
    dropship.m_bIsPossessed = false
    g2.loops[1]()
    check(solid.collision == 3 and dropship.mesh.responses[2] == 0, 'the pilot is out: the copy collides again, the Carrier\'s own chassis still lets the player through')
    check(#looksOf(normal) == 0 and normal.mesh.visible == nil and #looksOf(cut) == 0, 'a Carrier with the tier-6 chassis, or a row the table does not know, is left alone')
    g2.loops[1]()
    check(#looksOf(dropship) == 1, 'the next pass makes nothing more')

    -- the Hull: the game's own `Body` (skeletal; the wings pick their slot by its sockets, so the Hull row has no kit mesh) is its handle, found by the module row
    ROWS[#ROWS + 1] = 'OrnithopterLightHullBack_7' -- (row 4: after the others, so their places stay)
    local function gameBody(v2, cname, meshName) -- (the game's hull component: found by its mesh, whatever its name)
        local b = component('SkeletalMeshComponent', cname or 'Body_Custom_skeletal')
        b.parent, b.socket, b.RelativeLocation, b.RelativeRotation = v2.mesh, 'Body', { X = 0, Y = 0, Z = 0 }, { Pitch = 0, Yaw = 0, Roll = 0 }
        b.SkeletalMeshAsset = { IsValid = function() return true end, GetFName = function() return name(meshName or 'SK_COL_Body') end }
        local kid = component('StaticMeshComponent', (cname or 'Body_Custom_skeletal') .. '_AOL_Body_ShadowProxyMesh')
        kid.parent, b.children = b, { kid }
        v2.list[#v2.list + 1] = b
        v2.list[#v2.list + 1] = kid
        return b, kid
    end
    local hulled = carrier('BP_LightOrnithopter_Choam_C_N13', 'BP_LightOrnithopter_Choam_C', 59982)
    local idle = carrier('BP_LightOrnithopter_Choam_C_N14', 'BP_LightOrnithopter_Choam_C', 59981)
    local hullBody, hullKid = gameBody(hulled)
    local idleBody = gameBody(idle) -- (a `Body` the game made without the Hull part in the module list)
    modules(hulled, 4) -- HullBack_7
    modules(idle, 3) -- Engine_6
    local g6 = run({ hulled, idle }, { dressing = false })
    g6.tables = { otherTable, moduleTable }
    g6.loops[1]()
    local hullLook = lookWith(hulled, 'Hull')
    check(hullLook and hullLook.mesh.path:find('SK_SDS_Hull', 1, true), 'a ship whose module list holds the Hull row gets the Hull look')
    check(hullLook.parent == hulled.mesh and hullLook.socket == 'Body' and hullLook.loc.X == SHIFT.X and hullLook.loc.Y == SHIFT.Y and hullLook.loc.Z == SHIFT.Z,
        'it hangs under the Scout\'s own mesh on the socket every module uses, at the ship\'s place')
    check(hullBody.visible == false and hullBody.propagated == true and hullKid.visible == false, 'the game\'s `Body` is hidden with what is under it')
    check(hullBody.loc == nil and hullBody.RelativeLocation.X == 0 and hullBody.RelativeLocation.Z == 0, 'and it is not moved: its sockets are what a wing aims by')
    check(g6.events():find('shown Hull on BP_LightOrnithopter_Choam_C_N13 (handle Body_Custom_skeletal)', 1, true) ~= nil, 'the log says so, with the component\'s own name')
    local hullSolid = solidsOf(hulled)[1]
    check(#solidsOf(hulled) == 1 and hullSolid.staticMesh.path:find('SM_Env_Prop_Veh_SDS_Hull_01', 1, true), 'the Hull gets one hidden copy of the kit\'s Hull, for its collision')
    check(hullSolid.parent == hulled.mesh and hullSolid.socket == 'Body' and hullSolid.loc.X == SHIFT.X and hullSolid.loc.Z == SHIFT.Z and hullSolid.visible == false and hullSolid.profile == rules.SOLID_PROFILE,
        'under the Scout\'s mesh at the look\'s place, with the collision profile the torch meets')
    check(hullBody.responses and hullBody.responses[2] == 0 and hullBody.collision == nil, 'the game\'s `Body` lets the player\'s channel through, nothing else')
    g6.loops[1]()
    check(#solidsOf(hulled) == 1 and #hulled.added == 2, 'the next pass makes neither a second copy nor a second look')
    hulled.m_bIsPossessed = true
    g6.loops[1]()
    check(hullSolid.collision == 0 and hullBody.responses[2] == 0, 'a pilot is in: the copy\'s collision is off, the game\'s `Body` still lets the player through')
    hulled.m_bIsPossessed = false
    g6.loops[1]()
    check(hullSolid.collision == 3 and hullBody.responses[2] == 0, 'the pilot is out: the copy collides again')
    check(#looksOf(idle) == 0 and #idle.added == 0 and idleBody.visible == nil and idleBody.responses == nil, 'a hull component without the Hull row in the module list is left alone')
    -- the same ship with the component under another name, with the preview of an empty slot (same mesh) and one of our own looks (another mesh) beside it
    local plainName = carrier('BP_LightOrnithopter_Choam_C_N16', 'BP_LightOrnithopter_Choam_C', 59979)
    local preview = gameBody(plainName, 'Body_Preview')
    local ourLook = gameBody(plainName, 'SkeletalMeshComponent_77', 'SK_SDS_Hull')
    local plainBody = gameBody(plainName, 'Body')
    modules(plainName, 4)
    local g8 = run({ plainName }, { dressing = false })
    g8.tables = { otherTable, moduleTable }
    g8.loops[1]()
    check(plainBody.visible == false and plainBody.responses and plainBody.responses[2] == 0 and g8.events():find('(handle Body)', 1, true) ~= nil, 'the hull component under the name `Body` is found the same way')
    check(preview.responses == nil and ourLook.responses == nil and ourLook.visible == nil, 'and neither the preview of an empty slot nor a component with another mesh is taken for it')
    -- a kit mesh that does not load: the copy is tried three times, not every pass, and the game's `Body` keeps its collision (nothing stands in for it)
    local stuck = carrier('BP_LightOrnithopter_Choam_C_N15', 'BP_LightOrnithopter_Choam_C', 59980)
    local stuckBody = gameBody(stuck)
    modules(stuck, 4)
    local g7 = run({ stuck }, { dressing = false })
    g7.tables = { otherTable, moduleTable }
    local realLoad, asked = LoadAsset, 0
    LoadAsset = function(path) if path:find('SM_Env_Prop_Veh_SDS_Hull_01', 1, true) then asked = asked + 1 return NULL end return realLoad(path) end
    for _ = 1, 6 do g7.loops[1]() end
    LoadAsset = realLoad
    check(asked == 3 and #solidsOf(stuck) == 0 and stuckBody.responses == nil, 'the kit Hull does not load: asked three times, no copy, and the game\'s `Body` keeps its collision')

    -- the Scout's own small meshes under a part (the glass, the interior, the exhaust flames) lose their collision, once each: they were invisible walls
    -- in the middle of the ship's landing gear; the handles themselves, the copies and a mesh under no part keep theirs
    local quiet = carrier('BP_LightOrnithopter_Choam_C_N21', 'BP_LightOrnithopter_Choam_C', 59969)
    local qCockpit, _, _, qGlass = handle(quiet, 'Cockpit', 'SM_Env_Prop_Veh_SDS_Cockpit_01', { 'Glass', 'CockpitInterior' })
    local qBoost, _, _, qFlames = handle(quiet, 'BoostModule', 'SM_Env_Prop_Veh_SDS_Roof_01', { 'ExhaustFlames' })
    local stray = component('StaticMeshComponent', 'Stray')
    stray.parent, stray.StaticMesh = quiet.mesh, { IsValid = function() return true end, GetFName = function() return name('SM_Something') end }
    quiet.list[#quiet.list + 1] = stray
    modules(quiet, 2) -- Chassis_7
    local gq = run({ quiet }, { dressing = false })
    gq.tables = { otherTable, moduleTable }
    gq.loops[1]()
    check(qGlass[1].collision == 0 and qGlass[2].collision == 0 and qFlames[1].collision == 0, 'the glass, the interior and the exhaust flames lose their collision')
    check(qCockpit.collision ~= 0 and qBoost.collision ~= 0 and stray.collision == nil, 'the handles keep theirs, and so does a mesh under no part')
    local quieted = 0
    for _, k in ipairs({ qGlass[1], qGlass[2], qFlames[1] }) do
        local set = k.SetCollisionEnabled
        k.SetCollisionEnabled = function(...) quieted = quieted + 1 return set(...) end
    end
    gq.loops[1]() gq.loops[1]()
    check(quieted == 0, 'and the next passes do not do it again')

    -- the interaction area and the trigger shape take the ship's size (a Scout's own are 3.5 m long; a Carrier's are 8 m and 15 m); a Scout with the tier-6 chassis keeps its own
    local function boxesOf(v2)
        local area, trigger = component('BoxComponent', 'VehicleInteractionComponentAutoBoxCollision'), component('BoxComponent', 'TriggerShape')
        area.BoxExtent, trigger.BoxExtent = { X = 350, Y = 120, Z = 130 }, { X = 500, Y = 120, Z = 120 }
        -- the interaction component the prompt hangs on (the Scout's: 3.2 m ahead of the root, 85 cm up), the detection box its child, the trigger shape the root's
        local point = component('InteractableVehicleComponent', 'VehicleInteractionComponent')
        point.RelativeLocation = { X = 320, Y = 0, Z = 85 }
        point.m_MaxInteractionDistance = 300 -- (a Scout's own reach for its menu lines, cm)
        area.parent, area.RelativeLocation = point, { X = 0, Y = 0, Z = 675 }
        v2.list[#v2.list + 1] = point
        v2.list[#v2.list + 1] = area
        v2.list[#v2.list + 1] = trigger
        return area, trigger, point
    end
    local boxed = carrier('BP_LightOrnithopter_Choam_C_N22', 'BP_LightOrnithopter_Choam_C', 59968)
    local area, trigger, point = boxesOf(boxed)
    modules(boxed, 2)
    local ownScout = carrier('BP_LightOrnithopter_Choam_C_N23', 'BP_LightOrnithopter_Choam_C', 59967)
    local ownArea, ownTrigger, ownPoint = boxesOf(ownScout)
    modules(ownScout, 1, 3)
    local gb = run({ boxed, ownScout }, { dressing = false })
    gb.tables = { otherTable, moduleTable }
    gb.loops[1]()
    local want = rules.interactBox()
    check(near(want.half.X, 3321) and near(want.half.Y, 1020) and near(want.half.Z, 849.5) and near(want.at.X, 0) and near(want.at.Z, 675.1, 0.2), 'the ship\'s box: its size, its middle over the root')
    for _, c in ipairs({ area, trigger }) do
        check(near(c.extent.X, want.half.X) and near(c.extent.Y, want.half.Y) and near(c.extent.Z, want.half.Z), c.n .. ' takes the ship\'s size')
    end
    check(near(point.loc.X, want.at.X) and near(point.loc.Y, want.at.Y) and near(point.loc.Z, want.at.Z), 'the interaction component (the prompt and the menu hang on it) goes to the ship\'s middle')
    check(near(area.loc.X, rules.INTERACT_BOX_AT.X) and near(area.loc.Y, 0) and near(area.loc.Z, rules.INTERACT_BOX_AT.Z), 'its detection box is its child: it sits 3.2 m ahead and 85 cm up of it, not on the trigger shape')
    check(not (near(area.loc.X, 0) and near(area.loc.Z, 0)), 'the detection box and the trigger shape are not at the same place')
    check(near(trigger.loc.X, want.at.X) and near(trigger.loc.Z, want.at.Z), 'the trigger shape is the root\'s child: it takes the ship\'s middle itself')
    check(ownArea.extent == nil and ownTrigger.extent == nil and ownArea.loc == nil and ownPoint.loc == nil and ownPoint.RelativeLocation.X == 320, 'a Scout that is not a dropship keeps its own boxes and its own interaction point')
    check(point.m_MaxInteractionDistance == rules.INTERACT_REACH and rules.INTERACT_REACH >= 2500 and rules.INTERACT_REACH <= 3500, 'the menu\'s lines reach as far as the floating prompt (25 m) and no farther than 35 m (the game\'s own distance test, 3 m on a Scout)')
    check(ownPoint.m_MaxInteractionDistance == 300, 'a Scout that is not a dropship keeps its own reach')
    gb.loops[1]() gb.loops[1]()
    check(area.extentCalls == 1 and trigger.extentCalls == 1, 'the next passes leave them alone')
    area.BoxExtent = { X = 350, Y = 120, Z = 130 } -- (the game made it again)
    gb.loops[1]()
    check(area.extentCalls == 2 and near(area.extent.X, want.half.X), 'a box the game made again is set again')
    point.RelativeLocation = { X = 320, Y = 0, Z = 85 } -- (the game put the component back)
    gb.loops[1]()
    check(near(point.loc.X, want.at.X) and near(point.RelativeLocation.Z, want.at.Z) and area.extentCalls == 2, 'an interaction component the game moved is put back, and the box on it is left alone')
    point.m_MaxInteractionDistance = 300 -- (the game wrote its own reach again)
    gb.loops[1]()
    check(point.m_MaxInteractionDistance == rules.INTERACT_REACH, 'a reach the game wrote again is set again')

    -- the player's side of the same test: raised only while the player is near a dropship, put back when they leave
    do
        local writes, stored = 0, 500 -- (the player's own reach, 500 cm; every write to it counted)
        local reachOf = setmetatable({ IsValid = function() return true end }, {
            __index = function(_, k) if k == 'm_InteractionMaximumDistance' then return stored end end,
            __newindex = function(_, k, v2) if k == 'm_InteractionMaximumDistance' then writes = writes + 1 stored = v2 end end,
        })
        local walker = character(1000, 2000, 5000)
        walker.m_PlayerInteractionComponent = reachOf
        gb.controllers = { controllerOf(walker) }
        gb.loops[1]()
        check(reachOf.m_InteractionMaximumDistance == rules.INTERACT_REACH, 'the player is at the dropship: their reach is raised, so Refuel and Manage show from afar')
        check(writes == 1, 'written once')
        gb.loops[1]() gb.loops[1]()
        check(writes == 1, 'and the next passes write nothing')
        walker.K2_GetActorLocation = function() return { X = 1000 + rules.INTERACT_NEAR + 100, Y = 2000, Z = 5000 } end
        gb.loops[1]()
        check(reachOf.m_InteractionMaximumDistance == 500, 'far from every dropship: their own reach is back')
        gb.loops[1]() gb.loops[1]()
        check(writes == 2, 'and only once')
        local pilot = { IsValid = function() return true end, K2_GetActorLocation = function() return { X = 1000, Y = 2000, Z = 5000 } end } -- (the vehicle is the pawn: no interaction component)
        gb.controllers = { controllerOf(pilot) }
        gb.loops[1]()
        check(writes == 2, 'while the ship is the pawn nothing is touched')
        gb.controllers = nil
    end

    do
    -- the Mesh comes first: a Scout whose Mesh is not there gets nothing placed (the parts' places are counted from the Mesh's), and the events say so, once
    local noMesh = carrier('BP_LightOrnithopter_Choam_C_N25', 'BP_LightOrnithopter_Choam_C', 59965)
    local meshPart = noMesh.mesh
    for i, c in ipairs(noMesh.list) do if c == meshPart then table.remove(noMesh.list, i) break end end
    local noMeshHandle = handle(noMesh, 'Cockpit', 'SM_Env_Prop_Veh_SDS_Cockpit_01')
    noMeshHandle.RelativeLocation = { X = 0, Y = 0, Z = 0 }
    local gm = run({ noMesh }, { dressing = false })
    gm.loops[1]() gm.loops[1]()
    check(noMeshHandle.loc == nil and #looksOf(noMesh) == 0 and noMesh.arm.loc == nil, 'no Mesh: the handle is not lowered, no look made, nothing else moved')
    local _, toldMesh = gm.events():gsub('the Mesh of BP_LightOrnithopter_Choam_C_N25 is not there yet', '')
    check(toldMesh == 1, 'and the events say so, once')
    noMesh.list[#noMesh.list + 1] = meshPart
    gm.loops[1]()
    check(at3(noMesh.mesh, rules.MESH_PLACE) and noMeshHandle.loc ~= nil and #looksOf(noMesh) == 1, 'the Mesh is there: it is moved, and the part is placed in the same pass')

    -- no camera yet: the Mesh is moved and the part placed all the same; the seat, arm and camera wait, and the events say what is missing, once
    local noCam = carrier('BP_LightOrnithopter_Choam_C_N24', 'BP_LightOrnithopter_Choam_C', 59966)
    local camPart = noCam.cam
    for i, c in ipairs(noCam.list) do if c == camPart then table.remove(noCam.list, i) break end end
    local noCamHandle = handle(noCam, 'Cockpit', 'SM_Env_Prop_Veh_SDS_Cockpit_01')
    noCamHandle.RelativeLocation = { X = 0, Y = 0, Z = 0 }
    local gn = run({ noCam }, { dressing = false })
    gn.loops[1]() gn.loops[1]()
    check(at3(noCam.mesh, rules.MESH_PLACE) and noCamHandle.loc ~= nil and #looksOf(noCam) == 1 and noCam.pilot.loc == nil and noCam.arm.loc == nil, 'no camera: the Mesh is moved and the part placed, the seat and the arm wait')
    local _, told = gn.events():gsub('the seat, arm and camera of BP_LightOrnithopter_Choam_C_N24 cannot be set yet: PilotSeat true, SpringArm true, Camera false', '')
    check(told == 1, 'and the events say what is missing, once')
    noCam.list[#noCam.list + 1] = camPart
    gn.loops[1]()
    check(at3(noCam.pilot, rules.SEAT_AT) and at3(noCam.arm, rules.armPlace()) and at3(noCam.cam, { X = -rules.CAMERA_BACK, Y = 0, Z = 0 }), 'the camera is there: the seat, the arm and the camera are set')

    -- the pilot's way out: the seat's exit sockets hang on the Mesh, which stands in the cockpit now, so the game's ground check (500 cm) must reach the floor from there
    do
        local ex = carrier('BP_LightOrnithopter_Choam_C_N27', 'BP_LightOrnithopter_Choam_C', 59963)
        local exHandle = handle(ex, 'Cockpit', 'SM_Env_Prop_Veh_SDS_Cockpit_01')
        exHandle.RelativeLocation = { X = 0, Y = 0, Z = 0 }
        local ge = run({ ex }, { dressing = false })
        ge.loops[1]() ge.loops[1]()
        check(ex.pilot.m_ExitLocationGroundCheckDepth == rules.EXIT_GROUND_DEPTH and rules.EXIT_GROUND_DEPTH >= 1000, 'the seat\'s exit ground check reaches the floor from both exit sockets of the Mesh in the cockpit: ' .. tostring(ex.pilot.m_ExitLocationGroundCheckDepth))
        local _, wrote = ge.events():gsub('the exit ground check of BP_LightOrnithopter_Choam_C_N27 now reaches 1500 cm %(it was 500%.0%)', '')
        check(wrote == 1, 'and the events say so, once')
        ex.pilot.m_ExitLocationGroundCheckDepth = 500.0
        ge.loops[1]()
        check(ex.pilot.m_ExitLocationGroundCheckDepth == 500.0, 'written once: a value the game resets later is not fought over')

        -- no Mesh yet: nothing is written (the sockets are not moved yet)
        local early = carrier('BP_LightOrnithopter_Choam_C_N28', 'BP_LightOrnithopter_Choam_C', 59962)
        local earlyMesh = early.mesh
        for i, c in ipairs(early.list) do if c == earlyMesh then table.remove(early.list, i) break end end
        local earlyHandle = handle(early, 'Cockpit', 'SM_Env_Prop_Veh_SDS_Cockpit_01')
        earlyHandle.RelativeLocation = { X = 0, Y = 0, Z = 0 }
        local gy = run({ early }, { dressing = false })
        gy.loops[1]() gy.loops[1]()
        check(early.pilot.m_ExitLocationGroundCheckDepth == 500.0, 'no Mesh yet: the exit ground check is left alone')

        -- a write that fails: three tries, then no more, and the ship is placed and shown all the same
        local stuck = carrier('BP_LightOrnithopter_Choam_C_N29', 'BP_LightOrnithopter_Choam_C', 59961)
        stuck.pilot.m_ExitLocationGroundCheckDepth = nil -- (an existing key would not reach __newindex)
        setmetatable(stuck.pilot, { __newindex = function(t, k, val) if k == 'm_ExitLocationGroundCheckDepth' then error('cannot write it') end rawset(t, k, val) end })
        local stuckHandle = handle(stuck, 'Cockpit', 'SM_Env_Prop_Veh_SDS_Cockpit_01')
        stuckHandle.RelativeLocation = { X = 0, Y = 0, Z = 0 }
        local gs = run({ stuck }, { dressing = false })
        for _ = 1, 6 do gs.loops[1]() end
        local _, failedExit = gs.events():gsub('FAILED exit ground check', '')
        check(failedExit == 3 and #looksOf(stuck) == 1, 'a failing write: three tries, then no more, the ship is shown: ' .. failedExit)
    end

    -- the vehicle's initial arm place cannot be written: the ship is placed and shown, the arm and the camera are set, three tries and no more
    local noInit = carrier('BP_LightOrnithopter_Choam_C_N26', 'BP_LightOrnithopter_Choam_C', 59964)
    setmetatable(noInit, { __newindex = function(t, k, val) if k == 'm_InitialSpringarmLocation' then error('cannot write it') end rawset(t, k, val) end })
    local noInitHandle = handle(noInit, 'Cockpit', 'SM_Env_Prop_Veh_SDS_Cockpit_01')
    noInitHandle.RelativeLocation = { X = 0, Y = 0, Z = 0 }
    local gi = run({ noInit }, { dressing = false })
    for _ = 1, 6 do gi.loops[1]() end
    check(at3(noInit.mesh, rules.MESH_PLACE) and noInitHandle.loc ~= nil and #looksOf(noInit) == 1 and at3(noInit.arm, rules.armPlace()) and at3(noInit.cam, { X = -rules.CAMERA_BACK, Y = 0, Z = 0 }),
        'the initial arm place fails: the ship is placed and shown, the arm and the camera are set')
    local _, failed = gi.events():gsub('FAILED initial arm place', '')
    check(failed == 3, 'three tries, then no more: ' .. failed)
    end

    -- the parts' places: a handle the game just hung (at its socket's origin) goes to the ship's place once; the look is made there; previews go too
    local low = carrier('BP_LightOrnithopter_Choam_C_N9', 'BP_LightOrnithopter_Choam_C', 59986)
    local sockets = handle(low, 'Cockpit', 'SM_Env_Prop_Veh_SDS_Cockpit_01')
    sockets.RelativeLocation = { X = 0, Y = 0, Z = 0 }
    local placed = handle(low, 'Engine', DRIVE) -- (the game put this one off the origin: left alone)
    local preview = component('SkeletalMeshComponent', 'Locomotion2_Preview')
    preview.parent, preview.RelativeLocation, preview.RelativeRotation = low.mesh, { X = 0, Y = 0, Z = 0 }, { Pitch = 0, Yaw = 90, Roll = 0 }
    low.list[#low.list + 1] = preview
    local other = component('SkeletalMeshComponent', 'Wings_Other')
    other.parent, other.RelativeLocation, other.RelativeRotation = low.mesh, { X = 0, Y = 0, Z = 0 }, { Pitch = 0, Yaw = 0, Roll = 0 }
    low.list[#low.list + 1] = other
    local g3 = run({ low }, { dressing = false })
    g3.loops[1]()
    check(near(sockets.loc.X, SHIFT.X) and near(sockets.loc.Y, SHIFT.Y) and near(sockets.loc.Z, SHIFT.Z) and sockets.rot.Yaw == 2, 'a handle at its socket\'s origin is moved to the ship\'s place, its turn kept')
    local cockpitLook = lookWith(low, 'Cockpit')
    check(cockpitLook and near(cockpitLook.loc.X, SHIFT.X) and near(cockpitLook.loc.Z, SHIFT.Z), 'and its look is made there')
    check(placed.loc == nil and lookWith(low, 'Drive').loc.X == 10, 'a handle the game put elsewhere is left where it is, and so is its look')
    check(near(preview.loc.Z, SHIFT.Z) and preview.rot.Yaw == 90, 'the preview of an empty slot goes to the ship\'s place too, its turn kept')
    check(other.loc == nil, 'a skeletal component that is not a preview is not touched')
    local moves = 0
    for _, c in ipairs({ sockets, preview }) do
        local move = c.K2_SetRelativeLocationAndRotation
        c.K2_SetRelativeLocationAndRotation = function(...) moves = moves + 1 return move(...) end
    end
    g3.loops[1]() g3.loops[1]()
    check(moves == 0, 'once moved, nothing is moved again')

    -- ---- a complete ship: the animations of the looks, and the assembly state ------------------------------------------------------------
    local full = carrier('BP_LightOrnithopter_Choam_C_N10', 'BP_LightOrnithopter_Choam_C', 59985)
    modules(full, 3, 2, 4) -- Engine_6, Chassis_7 and HullBack_7
    gameBody(full) -- (the Hull is the game's own `Body`: its row has no kit mesh, so no static handle)
    local function weld(slot, mesh) -- (as the game hangs a module: at its socket's origin, no turn; the mod lowers it to the ship's place)
        local c, d, p, kids = handle(full, slot, KIT .. mesh)
        c.RelativeLocation, c.RelativeRotation, c.RelativeScale3D = { X = 0, Y = 0, Z = 0 }, { Pitch = 0, Yaw = 0, Roll = 0 }, { X = 1, Y = 1, Z = 1 }
        return c, d, p, kids
    end
    local hBoost = weld('BoostModule', 'Roof_01')
    weld('PSU', 'Body_01') weld('Cockpit', 'Cockpit_01') weld('Engine', 'Drive_01')
    -- the ground blast of the wings (Niagara), and one effect that is not that
    local function effect(n, asset)
        local c = component('NiagaraComponent', n)
        c.active, c.parent = true, full.mesh
        c.GetAsset = function() return { IsValid = function() return true end, GetFName = function() return name(asset) end } end
        c.IsActive = function(self) return self.active end
        c.Deactivate = function(self) self.active = false end
        full.list[#full.list + 1] = c
        return c
    end
    local blast, blastConcrete, thruster = effect('NiagaraComponent_1', 'NS_VFX_Veh_OrniLight_GroundBlast'), effect('NiagaraComponent_2', 'NS_VFX_Veh_OrniLight_GroundBlast_Concrete'), effect('NiagaraComponent_3', 'NS_Thruster')
    local previewL = component('SkeletalMeshComponent', 'Locomotion3_Preview')
    previewL.parent, previewL.RelativeLocation, previewL.RelativeRotation = full.mesh, SHIFT, { Pitch = 0, Yaw = 0, Roll = 0 }
    full.list[#full.list + 1] = previewL
    local g4 = run({ full }, { dressing = false, hulls = true })
    g4.classLoaded = true
    g4.tables = { moduleTable }
    local function on(c, k) return c.instance ~= nil and c.instance[k] == true end
    local function allOn(k) for _, c in ipairs(looksOf(full)) do if not on(c, k) then return false end end return #looksOf(full) > 0 end
    local function noneOn(k) for _, c in ipairs(looksOf(full)) do if on(c, k) then return false end end return #looksOf(full) > 0 end
    local function allRates(r) for _, c in ipairs(looksOf(full)) do if c.GlobalAnimRateScale ~= r then return false end end return #looksOf(full) > 0 end
    local seatMoves = 0
    local moveSeat = full.pilot.K2_SetRelativeLocation
    full.pilot.K2_SetRelativeLocation = function(...) seatMoves = seatMoves + 1 return moveSeat(...) end
    g4.loops[1]()
    check(not rules.isCatching(hBoost.RelativeScale3D) and hBoost.RelativeScale3D.X == 1,
        'the first pass: no level is known yet, the Roof\'s handle is not the catcher')
    check(#looksOf(full) == 6, 'six of the seven parts are welded: six looks')
    check(allOn('bExtendGears') and allOn('bOpenExit_L') and allOn('bOpenExit_R') and noneOn('bOpenDrives') and allOn('bOpenHull'), 'on the ground, nobody in: every look has its gears out, its exits open, its drives closed and its hull open')
    check(allRates(rules.CLOCK.fast), 'the first setting runs fast, so the ship does not open and lower its gear in front of the player')
    check(g4.events():find('parts of BP_LightOrnithopter_Choam_C_N10 start their animations together', 1, true) ~= nil and g4.events():find('mode=2 pilot=false', 1, true) ~= nil, 'the events say so, with the mode')
    check(full.onRepCalls == nil and full.inAssembly == true, 'six parts are not a complete ship: it stays in assembly state')
    check(previewL.visible == nil, 'the preview of an empty slot is left alone while the ship is not complete')
    check(at3(full.mesh, rules.MESH_PLACE) and at3(full.pilot, rules.SEAT_AT) and at3(full.arm, rules.armPlace()) and at3(full.cam, { X = -rules.CAMERA_BACK, Y = 0, Z = 0 })
        and g4.events():find('are moved to the cockpit place', 1, true) ~= nil,
        'the Mesh (where the pilot sits), the pilot seat, the camera arm and the camera are moved to the cockpit place, and the events say so')
    check(full.m_InitialSpringarmLocation and near(full.m_InitialSpringarmLocation.X, rules.armPlace().X) and near(full.m_InitialSpringarmLocation.Z, rules.armPlace().Z),
        'the vehicle\'s own initial arm place is the cockpit place too: the game puts the arm back there when the pilot gets in')
    check(full.arm.SocketOffset == nil, 'the arm\'s socket offset is not touched: the game rewrites it')
    -- the game puts the arm back where it keeps it (the Scout's own place) and the camera on the arm's end: both are put back, and the events say what was found
    full.arm.RelativeLocation, full.cam.RelativeLocation = { X = 120, Y = 0, Z = 250 }, { X = 0, Y = 0, Z = 0 }
    full.arm.TargetArmLength, full.arm.TargetOffset = 1271.9, { X = 110, Y = -428, Z = 400 }
    g4.loops[1]()
    check(at3(full.arm, rules.armPlace()) and at3(full.cam, { X = -rules.CAMERA_BACK, Y = 0, Z = 0 }), 'and again when the game puts them back')
    check(g4.events():find('camera of BP_LightOrnithopter_Choam_C_N10 moved by the game (pilot false): arm at 120 0 250, camera at 0 0 0; put back (1)', 1, true) ~= nil, 'the events say where they were found')
    full.cam.RelativeLocation = { X = 0, Y = 0, Z = 0 }
    g4.loops[1]()
    check(at3(full.arm, rules.armPlace()) and g4.events():find('camera at 0 0 0; put back (2)', 1, true) ~= nil, 'the camera alone moved: put back, written as the second time')
    for _ = 1, 8 do
        full.cam.RelativeLocation = { X = 0, Y = 0, Z = 0 }
        g4.loops[1]()
    end
    check(g4.events():find('put back (5)', 1, true) ~= nil and g4.events():find('put back (6)', 1, true) == nil, 'only the first five are written to the events')
    check(g4.events():find('camera arm of BP_LightOrnithopter_Choam_C_N10: length', 1, true) == nil, 'nothing is written about the camera arm while nobody flies')
    check(blast.visible == false and blast.active == false and blastConcrete.visible == false and thruster.visible == nil and thruster.active == true,
        'the ground blast (the dust under the wings) is hidden and stopped; another effect is left alone')
    blast.visible, blast.active = true, true
    g4.loops[1]()
    check(blast.visible == false and blast.active == false, 'and again when the game starts it again')
    check(full.m_TerminalVelocitySpeed == rules.TERMINAL_SPEED and wingAsset.m_ForwardSpeedModifier == rules.WING_NORMAL, 'the ship\'s speed cap is set; nobody flies, so the shared wing data is as the game has it')
    now = now + 2
    g4.loops[1]()
    check(allRates(rules.CLOCK.stopped), 'the clock stops once the first setting is played: the ship stands still')

    -- the seventh part: every controller is made again (a part made now starts at 0, the others are further on), the switches set on all of them
    local before = {}
    for i, c in ipairs(looksOf(full)) do before[i] = c.instance end
    local hWing = weld('WingsFL', 'LocoMotion_01')
    g4.loops[1]()
    check(#looksOf(full) == 7, 'the seventh part: seven looks')
    local fresh = true
    for i, c in ipairs(looksOf(full)) do if c.instance == nil or (before[i] and c.instance == before[i]) then fresh = false end end
    check(fresh, 'every look has a new controller instance (all at the start of their clocks together)')
    check(allOn('bExtendGears') and noneOn('bOpenDrives') and allRates(rules.CLOCK.fast), 'with the switches set again on all of them, and the fast clock')
    check(full.inAssembly == false and full.m_bIsInAssemblyState == false and full.onRepCalls == 1, 'all seven parts: the ship leaves assembly state (the flag, then its change notification), once')
    check(g4.events():find('assembly state left', 1, true) ~= nil, 'and the events say so')
    g4.loops[1]() g4.loops[1]()
    check(full.onRepCalls == 1, 'the next passes leave it alone')
    check(seatMoves == 1, 'the seat was moved once, not at every pass')
    check(g4.events():find('FAILED', 1, true) == nil, 'no step failed')

    -- the feet: the clock stopped mid-sway, the Locomotion look's feet stand on a tilted plane, and the next pass turns every look level about the SHIP's place
    local loco = lookWith(full, 'Locomotion')
    local TILT2 = { dz = -4, b = -0.0065, c = -0.0235 }
    feet(loco, TILT2, 1, SHIFT)
    now = now + 2 g4.loops[1]()
    check(allRates(rules.CLOCK.stopped), 'the clock stopped again')
    local plane0 = tipsPlane(loco, true)
    check(math.abs(plane0.b) > 3e-3, 'before: the feet are on a tilted plane')
    now = now + 1 g4.loops[1]()
    local plane1 = tipsPlane(loco, true)
    check(math.abs(plane1.b) < 3e-4 and math.abs(plane1.c) < 3e-4 and math.abs(plane1.dz - rules.TIP_Z) < 1, 'the next pass turned the looks level and put the feet on the floor')
    for _, c in ipairs(looksOf(full)) do
        check(near(c.loc.X, SHIFT.X) and near(c.loc.Y, SHIFT.Y) and near(c.rot.Pitch, loco.rot.Pitch) and near(c.rot.Roll, loco.rot.Roll) and near(c.loc.Z, loco.loc.Z) and c.loc.Z > SHIFT.Z - 10 and c.loc.Z < SHIFT.Z + 10,
            'every look is turned the same and stays at the ship\'s place (not the dressing route\'s)')
    end

    -- the colliders stand where the looks stand: the static handles take the lift and the turn of the levelling, and stay at the ship's place in x and y, in the
    -- pose the looks are in (the kit's meshes are the open ship's: rules.PARKED)
    local function named(v2, n) for _, c in ipairs(v2.list) do if c.n == n then return c end end end
    for n, part in pairs({ Engine = 'Drive', Cockpit = 'Cockpit', PSU = 'Body', WingsFL = 'Locomotion' }) do -- (the Hull's handle is the game's own `Body`: not moved)
        local c, pose = named(full, n), rules.PARKED[part]
        check(near(c.loc.X, SHIFT.X + pose.X) and near(c.loc.Y, SHIFT.Y) and near(c.loc.Z, loco.loc.Z + pose.Z) and near(c.rot.Pitch, loco.rot.Pitch) and near(c.rot.Roll, loco.rot.Roll) and c.rot.Yaw == 0,
            'the ' .. n .. ' handle (the ' .. part .. ') has the looks\' lift and turn, in the parked pose')
    end
    -- the Roof's handle is the torch's catcher while nobody drives and the Roof's colliders are all made: the size and place of rules.CATCH, with the level's lift
    local roof = named(full, 'BoostModule')
    local catcherAt = rules.catcherAt(SHIFT, loco.loc.Z - SHIFT.Z)
    check(rules.isCatching(roof.RelativeScale3D) and near(roof.loc.X, catcherAt.X) and near(roof.loc.Y, catcherAt.Y) and near(roof.loc.Z, catcherAt.Z) and near(roof.rot.Pitch, loco.rot.Pitch),
        'the Roof\'s handle is the torch\'s catcher: scaled up and moved to cover the ship, with the level\'s lift and turn')
    check(roof.responses and roof.responses[rules.PAWN_CHANNEL] == 0 and roof.responses[3] == 0 and roof.allResponse == 0, 'and it blocks nothing (the Roof\'s colliders took over before it grew)')
    check(g4.events():find('the Roof of BP_LightOrnithopter_Choam_C_N10 is the torch\'s catcher now', 1, true) ~= nil, 'the events say it became the catcher')
    local calls = 0
    local boost = named(full, 'BoostModule')
    local move = boost.K2_SetRelativeLocationAndRotation
    boost.K2_SetRelativeLocationAndRotation = function(...) calls = calls + 1 return move(...) end
    g4.loops[1]() g4.loops[1]()
    check(calls == 0, 'and they are not moved again while the level stays')
    do
        local _, became = g4.events():gsub('the Roof of BP_LightOrnithopter_Choam_C_N10 is the torch\'s catcher now', '')
        check(became == 1, 'the catcher is announced once, not at every pass (the live log had 114 in two minutes)')
    end
    boost.K2_SetRelativeLocationAndRotation = move
    local elsewhere = named(full, 'PSU')
    elsewhere.RelativeLocation = { X = 10, Y = 20, Z = 30 } -- (the game moved it somewhere else)
    g4.loops[1]()
    check(elsewhere.RelativeLocation.X == 10 and elsewhere.RelativeLocation.Z == 30, 'a component that is not at the ship\'s place is left alone')
    elsewhere.RelativeLocation = { X = SHIFT.X, Y = SHIFT.Y, Z = loco.loc.Z + rules.PARKED.Body.Z }

    -- taking off with the pilot in: gears in, exits closed, drives open, hull open; the boost closes the hull and the drives; each plays and stops
    full.carrierAnim.FlightMode = 3
    full.m_bIsPossessed = true
    now = now + 1 g4.loops[1]()
    check(noneOn('bExtendGears') and noneOn('bOpenExit_L') and noneOn('bOpenExit_R') and allOn('bOpenDrives') and allOn('bOpenHull'), 'flying with the pilot in: gears in, exits closed, drives open, hull open')
    check(g4.events():find('the Roof of BP_LightOrnithopter_Choam_C_N10 is back to its own size', 1, true) ~= nil, 'the events say the catcher was put back when the pilot got in')
    check(not rules.isCatching(roof.RelativeScale3D) and roof.RelativeScale3D.X == 1 and near(roof.loc.Z, loco.loc.Z - 389) and near(roof.loc.X, SHIFT.X - 222),
        'a pilot is in: the catcher is put back to the Roof\'s own size and pose (3.9 m under and 2.2 m behind where the kit has it: where the closed roof is)')
    check(allRates(rules.CLOCK.play), 'the clock plays')
    check(near(wingAsset.m_ForwardSpeedModifier, rules.FORWARD), 'with a pilot in, the shared wing data gives the dropship\'s cruise')
    check(g4.events():find('camera arm of BP_LightOrnithopter_Choam_C_N10: length 1271.9, target offset 110, -428, 400', 1, true) ~= nil, 'the pilot-in writes the game\'s arm length and target offset to the events')
    g4.loops[1]() g4.loops[1]()
    local _, cameraLines = g4.events():gsub('camera arm of BP_LightOrnithopter_Choam_C_N10: length', '')
    check(cameraLines == 1, 'once per pilot-in')
    now = now + 5 g4.loops[1]()
    check(allRates(rules.CLOCK.stopped), 'and stops')
    full.speed = rules.TOP_SPEED * 1.3
    now = now + 1 g4.loops[1]()
    check(noneOn('bOpenHull') and noneOn('bOpenDrives'), 'boost (read against the dropship\'s own cruise of 300): hull closed, drives closed')
    full.speed = rules.TOP_SPEED
    now = now + 1 g4.loops[1]()
    check(allOn('bOpenHull') and allOn('bOpenDrives'), 'boost off: hull open, drives open')
    -- landing again
    full.carrierAnim.FlightMode, full.m_bIsPossessed, full.speed = 2, false, 0
    now = now + 1 g4.loops[1]()
    check(allOn('bExtendGears') and allOn('bOpenExit_L') and allOn('bOpenExit_R') and noneOn('bOpenDrives') and allOn('bOpenHull'), 'landed: gears out, drives closed, exits open, hull open')
    check(wingAsset.m_ForwardSpeedModifier == rules.WING_NORMAL, 'the pilot is out: the shared wing data is the game\'s again')
    check(rules.isCatching(roof.RelativeScale3D) and near(roof.loc.Z, catcherAt.Z), 'the pilot is out: the Roof\'s handle is the catcher again')

    -- a part is torched off: its look is hidden and the ship is back in assembly state
    remove(full, hBoost)
    for _, d in ipairs(hBoost.children) do remove(full, d) end
    g4.loops[1]()
    check(full.inAssembly == true and full.m_bIsInAssemblyState == true and full.onRepCalls == 2, 'a part torched off puts the ship back in assembly state')
    check(g4.events():find('assembly state entered', 1, true) ~= nil, 'and the events say so')
    g4.loops[1]()
    check(full.onRepCalls == 2, 'once')
    -- a Carrier that cannot say whether it is in assembly state is not touched
    full.IsInAssemblyState = function() return nil end
    hBoost.again = weld('BoostModule', 'Roof_01') -- (a field, not a local: the main chunk has no more room)
    g4.loops[1]()
    check(full.onRepCalls == 2, 'a state that cannot be read is left alone')
    check(rules.isCatching(hBoost.again.RelativeScale3D) and near(hBoost.again.loc.Z, catcherAt.Z), 'a Roof welded again: its new handle is the catcher too (the look and the colliders were kept)')
    do
        local function lastLook(part) local out for _, c in ipairs(looksOf(full)) do if c.mesh and c.mesh.path:find('SK_SDS_' .. part, 1, true) then out = c end end return out end
        -- the Roof is torched off and welded again with its look lost: the look and its colliders are made again, two a pass, and until all are made the new handle
        -- is the game's own (it still blocks the player: a giant box that blocks would trap them), then the catcher
        local modRules = g4.modRules()
        remove(full, hBoost.again)
        for _, d in ipairs(hBoost.again.children) do remove(full, d) end
        local hBoost3 = weld('BoostModule', 'Roof_01')
        lastLook('Roof').IsValid = function() return false end
        local keep = modRules.HULL_BUDGET
        modRules.HULL_BUDGET = 2
        g4.loops[1]()
        check(not rules.isCatching(hBoost3.RelativeScale3D) and hBoost3.RelativeScale3D.X == 1 and hBoost3.allResponse == nil,
            'the Roof\'s look is made again with two colliders: the new handle is not the catcher yet, and blocks as the game has it')
        modRules.HULL_BUDGET = keep
        for _ = 1, 8 do g4.loops[1]() end
        check(rules.isCatching(hBoost3.RelativeScale3D) and near(hBoost3.loc.Z, catcherAt.Z) and hBoost3.allResponse == 0,
            'all its colliders are made: the handle lets everything through, and is the catcher')
        -- the look is lost while the handle is the catcher: the new look is made at the Roof's size, not the catcher's (the handle's place is read each pass)
        lastLook('Roof').IsValid = function() return false end
        g4.loops[1]()
        local roofLook = lastLook('Roof')
        check(roofLook ~= nil and roofLook.IsValid() and not (roofLook.scale and rules.isCatching(roofLook.scale)) and rules.isCatching(hBoost3.RelativeScale3D),
            'a look made while the handle is the catcher is not made at the catcher\'s size, and the handle stays the catcher')
        for _ = 1, 8 do g4.loops[1]() end
        -- a collider that cannot be made (the engine gave none): the Roof keeps its old copy as it is, and no catcher is made of it
        remove(full, hBoost3)
        for _, d in ipairs(hBoost3.children) do remove(full, d) end
        local hBoost4 = weld('BoostModule', 'Roof_01')
        lastLook('Roof').IsValid = function() return false end
        full.opts.noProcedural = true
        g4.loops[1]() g4.loops[1]()
        full.opts.noProcedural = nil
        check(not rules.isCatching(hBoost4.RelativeScale3D) and hBoost4.RelativeScale3D.X == 1, 'a Roof collider that could not be made: the handle is not made the catcher (it still blocks the player)')
    end
    check(previewL.visible == false, 'on a complete ship the previews of the empty slots are hidden')
    previewL.visible = true
    g4.loops[1]()
    check(previewL.visible == false, 'and again when the game shows them')
    -- a look made later (its component was lost) takes the level the others were given, not the ship's place alone
    local lost = lookWith(full, 'Cockpit')
    lost.IsValid = function() return false end
    g4.loops[1]()
    local remade = looksOf(full)[#looksOf(full)]
    check(remade ~= lost and remade.mesh.path:find('SK_SDS_Cockpit', 1, true) and near(remade.rot.Pitch, loco.rot.Pitch) and near(remade.rot.Roll, loco.rot.Roll) and near(remade.loc.Z, loco.loc.Z),
        'a look made after the feet were levelled gets the same level as the others')

    -- (in a function of its own: the block above holds nearly the 200 locals Lua allows)
    ;(function()
    -- ---- the player's collision on the bones: one collider per bone that carries kit hulls (rules.hullGroups), made in passes ------------------------------
    local function procsOf(v) local out = {} for _, c in ipairs(v.added) do if c.class == 'ProceduralMeshComponent' then out[#out + 1] = c end end return out end
    local function same(a, b) return near(a.X, b.X, 1e-3) and near(a.Y, b.Y, 1e-3) and near(a.Z, b.Z, 1e-3) end
    do
        local rv = carrier('BP_LightOrnithopter_Choam_C_H1', 'BP_LightOrnithopter_Choam_C', 59940)
        local roofHandle = handle(rv, 'BoostModule', 'SM_Env_Prop_Veh_SDS_Roof_01')
        local gh = run({ rv }, { dressing = false, hulls = true })
        gh.loops[1]()
        local roofLook = looksOf(rv)[1]
        local groups = rules.hullGroups('Roof', hullsOfKit('Roof_01'))
        local procs = procsOf(rv)
        check(#groups == 6 and #procs == 6, 'the Roof\'s 12 kit hulls go to six bones (Tip, Roof_01, both sides\' two): six colliders in one pass')
        local byBone = {}
        for _, g2 in ipairs(groups) do byBone[g2.bone] = g2 end
        for _, c in ipairs(procs) do
            local g2 = byBone[c.socket]
            check(g2 ~= nil and c.parent == roofLook, 'a collider hangs on the Roof look at a bone socket (' .. tostring(c.socket) .. ')')
            check(#c.hullsAdded == #g2.shapes and same(c.hullsAdded[1][1], g2.shapes[1][1]), c.socket .. ' carries its hulls, the vertices in the bone\'s frame')
            check(c.loc and c.loc.X == 0 and c.loc.Y == 0 and c.loc.Z == 0, c.socket .. '\'s collider sits on the bone, no offset')
            check(c.flagOffAtHull == true and c.bUseComplexAsSimpleCollision == false, c.socket .. ': the flag for complex collision was off before the first hull')
            local blocks, right = { [rules.PAWN_CHANNEL] = true }, c.profile == rules.SOLID_PROFILE
            for _, ch in ipairs(rules.TRACE_CHANNELS) do blocks[ch] = true end
            for ch = 0, 31 do if c.responses[ch] ~= (blocks[ch] and rules.BLOCK or 0) then right = false end end
            check(right, c.socket .. ' blocks the player\'s channel and the traces the stand-ins blocked (the visibility one, the camera\'s...), and nothing else')
            check(c.collision == 3, c.socket .. ' collides while nobody drives and the part is on the ship')
        end
        local function lets(c, all)
            if not c.responses then return false end
            for ch = 0, 31 do if c.responses[ch] ~= (all and 0 or nil) and ch ~= rules.PAWN_CHANNEL then return false end end
            return c.responses[rules.PAWN_CHANNEL] == 0
        end
        check(roofHandle.responses and roofHandle.responses[rules.PAWN_CHANNEL] == 0, 'all the Roof\'s colliders are made: its old copy (the handle) lets the player through')
        check(lets(roofHandle, true) and roofHandle.allResponse == 0, 'and every other trace: the colliders have the handle\'s place now (the aim line must strike them, not the open ship\'s stand-in)')
        check(gh.events():find('colliders on its bones (12 hulls)', 1, true) ~= nil and gh.events():find('FAILED', 1, true) == nil, 'the events say how many, and no step failed')
        gh.loops[1]()
        check(#procsOf(rv) == 6, 'the next pass makes no more')
        -- a pilot is in: the game would not let the pilot out of the seat with solid parts around the exit
        rv.m_bIsPossessed = true
        gh.loops[1]()
        local allOff = true
        for _, c in ipairs(procs) do if c.collision ~= 0 then allOff = false end end
        check(allOff, 'a pilot is in: every collider is off')
        rv.m_bIsPossessed = false
        gh.loops[1]()
        local allOn = true
        for _, c in ipairs(procs) do if c.collision ~= 3 then allOn = false end end
        check(allOn, 'the pilot is out: every collider is on again')
        -- the part is torched off: invisible walls must not stay
        remove(rv, roofHandle)
        gh.loops[1]()
        allOff = true
        for _, c in ipairs(procs) do if c.collision ~= 0 then allOff = false end end
        check(roofLook.visible == false and allOff, 'the part is unwelded: its look is hidden and its colliders are off')
        local roofAgain = handle(rv, 'BoostModule', 'SM_Env_Prop_Veh_SDS_Roof_01')
        gh.loops[1]()
        allOn = true
        for _, c in ipairs(procs) do if c.collision ~= 3 then allOn = false end end
        check(roofLook.visible == true and allOn and #procsOf(rv) == 6, 'welded again: the same colliders are on again (none made twice)')
        -- the look is lost and made again: the colliders on the dead look go off for good and the new look gets its own
        roofLook.IsValid = function() return false end
        gh.loops[1]()
        local newLook = looksOf(rv)[2]
        local now2 = procsOf(rv)
        allOff = true
        for i = 1, 6 do if procs[i].collision ~= 0 then allOff = false end end
        check(newLook ~= nil and #now2 == 12 and allOff and now2[7].parent == newLook, 'a look made again: the old colliders are off, six new ones hang on the new look')
        check(gh.events():find('FAILED', 1, true) == nil, 'no step failed')
    end

    -- the Locomotion has the most hulls (60, on about fifty bones): they are made HULL_BUDGET at a time, and the old copy lets the player through only when all are made
    do
        local lv = carrier('BP_LightOrnithopter_Choam_C_H2', 'BP_LightOrnithopter_Choam_C', 59941)
        local legs = handle(lv, 'WingsFL', 'SM_Env_Prop_Veh_SDS_LocoMotion_01')
        local preview = handle(lv, 'WingsFR', 'SM_Env_Prop_Veh_SDS_LocoMotion_01') -- (the game's hidden preview of an empty wing slot: the whole kit again, an extra of the part)
        local gl = run({ lv }, { dressing = false, hulls = true })
        local total = #rules.hullGroups('Locomotion', hullsOfKit('LocoMotion_01'))
        check(total > rules.HULL_BUDGET * 2, 'the Locomotion needs more than two passes of colliders')
        gl.loops[1]()
        check(#procsOf(lv) == rules.HULL_BUDGET and legs.responses == nil and preview.responses == nil, 'the first pass makes HULL_BUDGET colliders, and the old copies still collide')
        gl.loops[1]()
        check(#procsOf(lv) == rules.HULL_BUDGET * 2 and legs.responses == nil, 'the second makes as many more')
        for _ = 1, math.ceil(total / rules.HULL_BUDGET) do gl.loops[1]() end
        check(#procsOf(lv) == total and legs.responses and legs.responses[rules.PAWN_CHANNEL] == 0, 'the last pass makes the rest, and then the old copy lets the player through')
        check(preview.responses and preview.responses[rules.PAWN_CHANNEL] == 0, 'and so does the preview of an empty wing slot (it was a second, invisible set of open-pose legs)')
        check(legs.allResponse == 0 and preview.allResponse == 0 and legs.responses[3] == 0 and preview.responses[3] == 0, 'both let every trace through, not only the player')
    end

    -- a collider that cannot be made: the part keeps its old copy as it was
    do
        local bv = carrier('BP_LightOrnithopter_Choam_C_H3', 'BP_LightOrnithopter_Choam_C', 59942, { noProcedural = true })
        local oldCopy = handle(bv, 'BoostModule', 'SM_Env_Prop_Veh_SDS_Roof_01')
        local gb2 = run({ bv }, { dressing = false, hulls = true })
        gb2.loops[1]() gb2.loops[1]()
        check(#procsOf(bv) == 0 and oldCopy.responses == nil, 'no collider could be made: the old copy still stops the player')
        check(gb2.events():find('6 not made', 1, true) ~= nil, 'and the events say how many were not made')
    end

    -- the Hull is the game's own `Body`: its old copy is the hidden kit copy the mod made, which lets the player through once the colliders are made
    do
        local hv = carrier('BP_LightOrnithopter_Choam_C_H4', 'BP_LightOrnithopter_Choam_C', 59943)
        local hullBody2 = gameBody(hv)
        modules(hv, 4)
        local gh2 = run({ hv }, { dressing = false, hulls = true })
        gh2.tables = { otherTable, moduleTable }
        gh2.loops[1]()
        local copy = nil
        for _, c in ipairs(hv.added) do if c.class == 'StaticMeshComponent' then copy = c end end
        local nHull = #rules.hullGroups('Hull', hullsOfKit('Hull_01'))
        check(copy ~= nil and #procsOf(hv) == nHull and nHull <= rules.HULL_BUDGET, 'the Hull gets its colliders')
        check(copy.responses and copy.responses[rules.PAWN_CHANNEL] == 0 and hullBody2.responses[rules.PAWN_CHANNEL] == 0, 'its hidden copy and the game\'s `Body` both let the player through')
        check(copy.allResponse == 0 and copy.responses[3] == 0 and hullBody2.allResponse == nil and hullBody2.responses[3] == nil,
            'the hidden copy lets every trace through; the game\'s `Body` (the vehicle\'s own physics) keeps all its other responses')
        check(procsOf(hv)[1].parent == looksOf(hv)[1], 'the colliders hang on the Hull look')
    end

    -- ---- the torch's lookup: which module the game's handle is. The part the player's own aim strikes decides (rules.torchChoice) -----------------------------
    do
        local tv = carrier('BP_LightOrnithopter_Choam_C_T1', 'BP_LightOrnithopter_Choam_C', 59950)
        local roofH = handle(tv, 'BoostModule', 'SM_Env_Prop_Veh_SDS_Roof_01')
        local cockH = handle(tv, 'Cockpit', 'SM_Env_Prop_Veh_SDS_Cockpit_01')
        local gt = run({ tv }, { dressing = false, hulls = true })
        local pawn = character(0, 0, 0)
        local camera = { IsValid = function() return true end, GetCameraLocation = function() return { X = 100, Y = 200, Z = 300 } end,
            GetCameraRotation = function() return { Pitch = 10, Yaw = 90, Roll = 0 } end }
        local pc = controllerOf(pawn)
        pc.PlayerCameraManager = camera
        gt.controllers = { pc }
        local struck -- what the player's aim strikes: set by each case
        gt.aimHit = function() return struck end
        -- the game's lookup: `given` is the component it asks about; the answer is what it holds after the hook
        local function lookup(given, vehicle)
            local held = given
            local component = { get = function() return held end, set = function(_, c) held = c end }
            gt.moduleLookup({ get = function() return vehicle or tv end }, component)
            return held
        end
        local function partOfCollider(c) return c.parent and c.parent.mesh and c.parent.mesh.path:match('SK_SDS_(%w+)') end
        local function colliderOf(part) for _, c in ipairs(procsOf(tv)) do if partOfCollider(c) == part then return c end end end
        local stranger = component('StaticMeshComponent', 'SomeoneElse')

        gt.loops[1]()
        check(#procsOf(tv) == rules.HULL_BUDGET, 'the first pass makes HULL_BUDGET colliders: the ship is not ready for the torch')
        struck = colliderOf('Cockpit')
        check(lookup(roofH) == roofH and gt.aimCalls == 0, 'not every part has all its colliders: the game\'s choice stands, and no line is traced')
        local early = procsOf(tv)[1]
        check(lookup(early) == early and gt.aimCalls == 0, 'and so it does for a collider the game\'s trace struck')
        gt.loops[1]()
        check(#procsOf(tv) == 13, 'the second pass makes the rest')

        struck = colliderOf('Cockpit')
        check(lookup(roofH) == cockH, 'the aim strikes a Cockpit collider while the game found the Roof\'s handle: the lookup is about the Cockpit\'s handle')
        local aim = gt.lastAim
        local from = camera.GetCameraLocation()
        local to = rules.aimEnd(from, camera.GetCameraRotation(), rules.AIM_REACH)
        check(aim.ctx == pawn and aim.ignore[1] == pawn and #aim.ignore == 1 and near(aim.from.X, from.X) and near(aim.to.X, to.X) and near(aim.to.Y, to.Y) and near(aim.to.Z, to.Z),
            'the line goes from the camera along its turn, the player\'s character ignored')
        struck = colliderOf('Roof')
        check(lookup(cockH) == roofH, 'the aim strikes a Roof collider while the game found the Cockpit\'s: the Roof\'s handle')
        struck = nil
        local nothing = lookup(roofH)
        check(nothing ~= roofH and nothing ~= cockH and nothing.class == 'ProceduralMeshComponent' and nothing.parent ~= nil, 'the aim strikes nothing: the lookup is about a collider of the ship, which is no module')
        struck = stranger
        check(lookup(cockH) == nothing, 'the aim strikes something that is no part of the ship (a wall): nothing')

        local calls = gt.aimCalls
        -- the game's own trace struck a collider of the ship (they block its torch channel): that collider's part, whatever the mod's own line would find
        struck = colliderOf('Cockpit')
        check(lookup(colliderOf('Roof')) == roofH and gt.aimCalls == calls, 'the game\'s trace struck a Roof collider: the lookup is about the Roof\'s handle, and no line of ours is traced')
        struck = nil
        check(lookup(colliderOf('Cockpit')) == cockH and gt.aimCalls == calls, 'a Cockpit collider: the Cockpit\'s handle, whatever our own line would strike')
        check(lookup(stranger) == stranger and gt.aimCalls == calls, 'a component that is no handle and no collider of the ship is some other query: left as it is, no line traced')
        struck = colliderOf('Cockpit')
        local other = carrier('BP_LightOrnithopter_Choam_C_T2', 'BP_LightOrnithopter_Choam_C', 59951)
        check(lookup(roofH, other) == roofH and gt.aimCalls == calls, 'and one for a vehicle that is not a dropship')
        tv.m_bIsPossessed = true
        check(lookup(roofH) == roofH and gt.aimCalls == calls, 'a pilot is in: the game\'s choice')
        check(lookup(colliderOf('Roof')) == colliderOf('Roof'), 'and for a collider too')
        tv.m_bIsPossessed = false
        local alive = pc.IsValid
        pc.IsValid = function() return false end
        gt.controllers = {}
        check(lookup(roofH) == roofH, 'no player controller to read the aim from: the game\'s choice')
        pc.IsValid, gt.controllers = alive, { pc }
        pc.PlayerCameraManager = NULL
        check(lookup(roofH) == roofH, 'no camera: the game\'s choice')
        pc.PlayerCameraManager = camera
        check(lookup(roofH) == cockH, 'and the aim is read again when they are back')

        -- the Roof is torched off: its handle is gone, so a lookup about it cannot be given
        remove(tv, roofH)
        gt.loops[1]()
        struck = colliderOf('Roof')
        check(lookup(cockH) == cockH, 'the aim strikes a Roof collider but the Roof\'s handle is gone: the game\'s choice')
        check(lookup(colliderOf('Roof')) == colliderOf('Roof'), 'a Roof collider asked about by the game, the handle gone: left as it is')
        struck = colliderOf('Cockpit')
        check(lookup(cockH) == cockH, 'and the Cockpit\'s own stays')
        check(gt.events():find('FAILED', 1, true) == nil, 'no step failed')
    end

    -- the Chassis is the base of the others: its collider is not offered while another part is on, as the game does not let it be torched off then
    do
        local cv = carrier('BP_LightOrnithopter_Choam_C_T4', 'BP_LightOrnithopter_Choam_C', 59953)
        local croof = handle(cv, 'BoostModule', 'SM_Env_Prop_Veh_SDS_Roof_01')
        modules(cv, 2) -- the tier-7 chassis row: the Chassis is the game's own `Mesh`
        local gc = run({ cv }, { dressing = false, hulls = true })
        gc.tables = { otherTable, moduleTable }
        local pawn3 = character(0, 0, 0)
        local pc3 = controllerOf(pawn3)
        pc3.PlayerCameraManager = { IsValid = function() return true end, GetCameraLocation = function() return { X = 0, Y = 0, Z = 0 } end, GetCameraRotation = function() return { Pitch = 0, Yaw = 0, Roll = 0 } end }
        gc.controllers = { pc3 }
        local struck3
        gc.aimHit = function() return struck3 end
        for _ = 1, 6 do gc.loops[1]() end
        local function colliderFor(part)
            for _, c in ipairs(cv.added) do
                if c.class == 'ProceduralMeshComponent' and c.parent and c.parent.mesh and c.parent.mesh.path:find('SK_SDS_' .. part, 1, true) then return c end
            end
        end
        local function ask(given)
            local held = given
            gc.moduleLookup({ get = function() return cv end }, { get = function() return held end, set = function(_, c) held = c end })
            return held
        end
        check(colliderFor('Chassis') ~= nil and colliderFor('Roof') ~= nil, 'the Chassis and the Roof have colliders')
        struck3 = cv.mesh
        local onMesh = ask(croof)
        check(onMesh ~= cv.mesh and onMesh ~= croof and onMesh.class == 'ProceduralMeshComponent', 'the aim strikes the Chassis\' own `Mesh` while the Roof is on: no module either')
        struck3 = colliderFor('Chassis')
        local answer = ask(croof)
        check(answer ~= cv.mesh and answer ~= croof and answer.class == 'ProceduralMeshComponent', 'the aim strikes the Chassis while the Roof is on: no module (the Chassis is not offered)')
        struck3 = colliderFor('Roof')
        check(ask(cv.mesh) == croof, 'the aim strikes the Roof: the Roof\'s handle')
        local viaTrace = ask(colliderFor('Chassis'))
        check(viaTrace ~= cv.mesh and viaTrace ~= croof and viaTrace.class == 'ProceduralMeshComponent', 'the game\'s trace struck a Chassis collider while the Roof is on: the Chassis is not offered')
        check(ask(colliderFor('Roof')) == croof, 'the game\'s trace struck a Roof collider: the Roof\'s handle')
        remove(cv, croof)
        for _, d in ipairs(croof.children) do remove(cv, d) end
        gc.loops[1]()
        struck3 = colliderFor('Chassis')
        check(ask(cv.mesh) == cv.mesh, 'the Roof is off, the aim strikes the Chassis: the Chassis\' own mesh is offered')
        -- the line strikes the game's own `Mesh` (where no collider stands in front of it): that is the Chassis too (live, 2026-12-17: it was answered "nothing")
        struck3 = cv.mesh
        check(ask(cv.mesh) == cv.mesh, 'the Roof is off, the aim strikes the Chassis\' own `Mesh`: the Chassis is offered')
        struck3 = nil
        check(ask(colliderFor('Chassis')) == cv.mesh, 'the Roof is off, the game\'s trace struck a Chassis collider (anywhere on the ship): the Chassis\' own mesh is offered')
    end

    -- the Hull and the Chassis are what is left (every other part torched off): the game's own test finds only the small spots of `Body` and `Mesh`
    -- (user, 2026-12-17: "really small in the center of the ship"), but its trace strikes the colliders all over the ship
    do
        local sv = carrier('BP_LightOrnithopter_Choam_C_H5', 'BP_LightOrnithopter_Choam_C', 59944)
        local sBody = gameBody(sv)
        modules(sv, 4, 2)
        local gs = run({ sv }, { dressing = false, hulls = true })
        gs.tables = { otherTable, moduleTable }
        for _ = 1, 8 do gs.loops[1]() end
        local function colliderFor(part)
            for _, c in ipairs(sv.added) do
                if c.class == 'ProceduralMeshComponent' and c.parent and c.parent.mesh and c.parent.mesh.path:find('SK_SDS_' .. part, 1, true) then return c end
            end
        end
        local function ask(given)
            local held = given
            gs.moduleLookup({ get = function() return sv end }, { get = function() return held end, set = function(_, c) held = c end })
            return held
        end
        check(colliderFor('Hull') ~= nil and colliderFor('Chassis') ~= nil, 'the Hull and the Chassis have colliders')
        check(ask(colliderFor('Hull')) == sBody, 'the game\'s trace struck a Hull collider: the Hull\'s own `Body` is offered')
        local answer = ask(colliderFor('Chassis'))
        check(answer ~= sv.mesh and answer ~= sBody and answer.class == 'ProceduralMeshComponent', 'a Chassis collider while the Hull is on: the Chassis is not offered')
        modules(sv, 2) -- the Hull is torched off
        remove(sv, sBody)
        for _ = 1, 3 do gs.loops[1]() end
        check(ask(colliderFor('Chassis')) == sv.mesh, 'the Hull is off: a Chassis collider the game\'s trace struck gives the Chassis\' own mesh')
        -- the Hull torched off: the game lists the mod's hidden copy of the kit Hull among the static meshes, and that copy is no handle (live, 2026-12-17: it kept the
        -- Hull's look shown after the torch, left the Hull colliders' guard on the Chassis, and the next `Body` was never hidden: the Scout's hull showed)
        local function hullCopy() for _, c in ipairs(sv.added) do if c.class == 'StaticMeshComponent' and c.staticMesh and c.staticMesh.path:find('SDS_Hull_01', 1, true) then return c end end end
        local lookOfHull = colliderFor('Hull').parent
        check(gs.events():find('hidden Hull on BP_LightOrnithopter_Choam_C_H5', 1, true) ~= nil and lookOfHull.visible == false, 'the Hull is torched off: its look is hidden and the log says so')
        check(hullCopy() ~= nil and hullCopy().collision == 0, 'and its hidden copy no longer collides (no invisible wall where the Hull was)')
        local sBody2 = gameBody(sv) -- the Hull welded again: the game makes a new `Body`
        modules(sv, 4, 2)
        for _ = 1, 3 do gs.loops[1]() end
        check(sBody2.visible == false and sBody2.propagated == true and lookOfHull.visible == true, 'the Hull is welded again: the new `Body` is hidden, the look is shown again')
        check(sBody2.responses and sBody2.responses[2] == 0 and hullCopy().collision == 3, 'the new `Body` lets the player through, and the copy collides again')
        check(ask(colliderFor('Hull')) == sBody2, 'a Hull collider the game\'s trace struck gives the new `Body`')
        -- the mod's own line strikes the game's `Body` or `Mesh` itself (no collider in front of it): that is the Hull, and the Chassis is not offered while the Hull is on
        local pawnH = character(0, 0, 0)
        local pcH = controllerOf(pawnH)
        pcH.PlayerCameraManager = { IsValid = function() return true end, GetCameraLocation = function() return { X = 0, Y = 0, Z = 0 } end, GetCameraRotation = function() return { Pitch = 0, Yaw = 0, Roll = 0 } end }
        gs.controllers = { pcH }
        local onShape
        gs.aimHit = function() return onShape end
        onShape = sBody2
        check(ask(sBody2) == sBody2, 'the line strikes the Hull\'s own `Body`: the Hull is offered')
        onShape = sv.mesh
        local onMeshHull = ask(sBody2)
        check(onMeshHull ~= sv.mesh and onMeshHull ~= sBody2 and onMeshHull.class == 'ProceduralMeshComponent', 'the line strikes the Chassis\' own `Mesh` while the Hull is on: the Chassis is not offered')
        check(gs.events():find('FAILED', 1, true) == nil, 'no step failed')
    end

    -- a part whose colliders could not all be made keeps its old copy: the aim line cannot tell it, so the game decides
    do
        local lv2 = carrier('BP_LightOrnithopter_Choam_C_T3', 'BP_LightOrnithopter_Choam_C', 59952, { noProcedural = true })
        local lroof = handle(lv2, 'BoostModule', 'SM_Env_Prop_Veh_SDS_Roof_01')
        local gl2 = run({ lv2 }, { dressing = false, hulls = true })
        local pawn2 = character(0, 0, 0)
        local pc2 = controllerOf(pawn2)
        pc2.PlayerCameraManager = { IsValid = function() return true end, GetCameraLocation = function() return { X = 0, Y = 0, Z = 0 } end, GetCameraRotation = function() return { Pitch = 0, Yaw = 0, Roll = 0 } end }
        gl2.controllers = { pc2 }
        gl2.aimHit = function() return nil end
        gl2.loops[1]() gl2.loops[1]()
        local held = lroof
        gl2.moduleLookup({ get = function() return lv2 end }, { get = function() return held end, set = function(_, c) held = c end })
        check(held == lroof and gl2.aimCalls == 0, 'no collider could be made: the game\'s choice stands')
    end

    end)()
end

-- ---- getting in: the enter interactions of a dropship are allowed ---------------------------------------------------------------
do
    local DRIVE = 'SM_Env_Prop_Veh_SDS_Drive_01'
    local function interaction(className, address, target)
        local cls = { IsValid = function() return true end, GetAddress = function() return address end, GetFName = function() return name(className) end }
        local i = { IsValid = function() return true end, GetClass = function() return cls end, GetTargetActor = function() return target or NULL end }
        return { get = function() return i end }
    end
    local ship = carrier('BP_LightOrnithopter_Choam_C_E1', 'BP_LightOrnithopter_Choam_C', 59960)
    local whole = carrier('BP_LightOrnithopter_Choam_C_E2', 'BP_LightOrnithopter_Choam_C', 59961)
    local plain = carrier('BP_LightOrnithopter_Choam_C_E3', 'BP_LightOrnithopter_Choam_C', 59962)
    ship.HasAllMandatoryModules = function() return false end
    whole.HasAllMandatoryModules = function() return true end
    plain.HasAllMandatoryModules = function() return false end
    local function handleOn(v)
        local c = component('StaticMeshComponent', 'Engine')
        c.children = {}
        c.StaticMesh = { IsValid = function() return true end, GetFName = function() return name(DRIVE) end }
        c.parent, c.AttachSocketName = v.mesh, 'Body'
        v.list[#v.list + 1] = c
    end
    handleOn(ship) handleOn(whole) -- (the plain Carrier has no part: it is not a dropship)
    local g = run({ ship, whole, plain }, { dressing = false })
    check(g.canActivate ~= nil and g.trail():find('OK enter hook', 1, true) ~= nil, 'the interaction hook is registered at start, guarded by a step')
    g.loops[1]()
    check(g.canActivate(interaction('EnterVehicleInteraction', 1, ship)) == true, 'the vehicle\'s enter interaction on a dropship with empty slots is allowed')
    check(g.canActivate(interaction('BP_EnterDriverSeatInteraction_C', 2, ship)) == true, 'and so is the pilot seat\'s')
    check(g.canActivate(interaction('BP_EnterCoPilotSeatInteraction_C', 6, ship)) == nil and g.canActivate(interaction('BP_EnterPassengerSeat3Interaction_C', 3, ship)) == nil,
        'another seat\'s keeps the game\'s answer (the Scout has the pilot seat only)')
    check(g.canActivate(interaction('ShowVehicleManagementConsoleInteraction', 4, ship)) == nil and g.canActivate(interaction('StartRefuelVehicleInteraction', 5, ship)) == nil, 'the other interactions keep the game\'s answer')
    check(g.canActivate(interaction('EnterVehicleInteraction', 1, whole)) == nil, 'a dropship with all its mandatory modules keeps the game\'s answer')
    check(g.canActivate(interaction('EnterVehicleInteraction', 1, plain)) == nil, 'a Carrier with no dropship part keeps it too')
    check(g.canActivate(interaction('EnterVehicleInteraction', 1, nil)) == nil, 'an interaction with no target does nothing')
    check(g.canActivate({ get = function() return NULL end }) == nil, 'a null interaction does nothing')
end

-- ---- vulture mode: the key of the toggle is blanked in the player's applied mappings while a dropship has its pilot ---------------------------------
do
    local ship = carrier('BP_LightOrnithopter_Choam_C_V1', 'BP_LightOrnithopter_Choam_C', 59990)
    local plain = carrier('BP_LightOrnithopter_Choam_C_V2', 'BP_LightOrnithopter_Choam_C', 59991)
    local function handleOn(v)
        local c = component('StaticMeshComponent', 'Engine')
        c.children = {}
        c.StaticMesh = { IsValid = function() return true end, GetFName = function() return name('SM_Env_Prop_Veh_SDS_Drive_01') end }
        c.parent, c.AttachSocketName = v.mesh, 'Body'
        v.list[#v.list + 1] = c
    end
    handleOn(ship)
    local writes = 0
    local function entry(action, key)
        local e = { Action = { IsValid = function() return true end, GetFName = function() return name(action) end } }
        e.Key = setmetatable({ n = key }, {
            __index = function(k, f) if f == 'KeyName' then return { ToString = function() return k.n end } end end,
            __newindex = function(k, f, v) if f == 'KeyName' then k.n = v writes = writes + 1 end end })
        return e
    end
    local list = { entry('IA_VehicleExitVehicle', 'E'), entry('IA_VehicleFlyingToggleVulture', 'LeftShift'), entry('IA_FlyingVehicleMovementDirectional', 'W'),
        entry('IA_VehicleFlyingToggleVulture', 'Gamepad_FaceButton_Bottom') }
    list.GetArrayNum = function() return 4 end
    local function keys() return list[1].Key.n .. ',' .. list[2].Key.n .. ',' .. list[3].Key.n .. ',' .. list[4].Key.n end
    local g = run({ ship, plain }, { dressing = false })
    g.classLoaded = true
    g.playerInput = { IsValid = function() return true end, EnhancedActionMappings = list }
    g.loops[1]()
    check(keys() == 'E,LeftShift,W,Gamepad_FaceButton_Bottom' and writes == 0, 'nobody is in a dropship: the keys are as the game has them')
    plain.m_bIsPossessed = true
    g.loops[1]()
    check(writes == 0, 'a pilot in another Carrier changes nothing')
    ship.m_bIsPossessed = true
    g.loops[1]()
    check(keys() == 'E,None,W,None', 'a pilot in a dropship: both keys of the vulture toggle are blank, the others are not touched')
    local before = writes
    g.loops[1]()
    check(writes == before, 'and nothing more is written while they stay blank')
    list[2].Key.n = 'LeftShift' -- (the game rebuilt its copy)
    g.loops[1]()
    check(keys() == 'E,None,W,None', 'when the game rebuilds the list, the key is blanked again')
    ship.m_bIsPossessed = false
    g.loops[1]()
    check(keys() == 'E,LeftShift,W,Gamepad_FaceButton_Bottom', 'the pilot is out: the keys are put back')
    before = writes
    g.loops[1]()
    check(writes == before, 'and that is done once')
    list[2].Key.n = 'None' -- (blank by the game's own doing: the record of what this mod blanked is gone, so this is left alone)
    g.loops[1]()
    check(list[2].Key.n == 'None', 'a record is forgotten once its key is put back')
    list[2].Key.n = 'LeftShift'
    ship.m_bIsPossessed = true
    g.loops[1]()
    ship.m_bIsPossessed = false
    list[2].Key.n = 'LeftShift' list[4].Key.n = 'LeftShift' -- (rebuilt while piloted: already as the game has it)
    before = writes
    g.loops[1]()
    check(writes == before and keys() == 'E,LeftShift,W,LeftShift', 'a key the game already put back is not written again')
    ship.m_bIsPossessed = true
    g.loops[1]()
    local moved = { list[2], list[1], list[3], list[4] } -- (the list changed order while piloted: index 2 is no longer the vulture action)
    for i = 1, 4 do list[i] = moved[i] end
    ship.m_bIsPossessed = false
    list[2].Key.n = 'None' -- (an unrelated action that has no key, as the game has some)
    g.loops[1]()
    check(list[2].Key.n == 'None' and list[4].Key.n == 'LeftShift', 'the key goes back only where the entry is still the vulture action (index 2 is now another action with no key: not written; index 4 is restored)')
end

-- without WiseCore's shared floor.lua (an older WiseCore, or none) loading stops and says why
do
    local was = NativeSharedFolder
    NativeSharedFolder = function() return 'no/such/folder' end
    local ok, err = pcall(run, {}, { dressing = false })
    check(not ok and tostring(err):find('shared floor.lua is not available', 1, true) ~= nil and tostring(err):find('is WiseCore installed and up to date', 1, true) ~= nil, 'no floor.lua: loading stops, saying why')
    NativeSharedFolder = nil
    ok, err = pcall(run, {}, { dressing = false })
    check(not ok and tostring(err):find('shared floor.lua is not available', 1, true) ~= nil, 'no WiseCore at all: the same')
    NativeSharedFolder = was
end

check(#touches == 0, 'no method was called on a null object: ' .. (touches[1] or ''))
os.execute('rm -rf ' .. home .. '_*')
io.stdout:write(string.format('Dropship: %d checks passed\n', passed))
