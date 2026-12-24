-- Tests for Scripts/travel.lua (pure): lua5.4 Portals/tests/travel_test.lua
local here = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/[^/]+$') or '.'
local travel = dofile(here .. '/../Scripts/travel.lua')
local passed = 0
local function check(cond, what) if not cond then error('FAILED: ' .. what, 2) end passed = passed + 1 end
local function near(a, b, eps) return math.abs(a - b) <= (eps or 1e-6) end

-- two portals: A along +X facing +Y at the origin, B along +Y facing -X far away; both work
local function gate(x, y, fx, fy) return { x = x, y = y, z = 0, fx = fx, fy = fy, half = 195, height = 272, yaw = math.deg(math.atan(fy, fx)) } end
local A = { id = 'A', gate = gate(0, 0, 0, 1), colour = 'green', built = true, map = 'm', chosen = 'B' }
local B = { id = 'B', gate = gate(4000, 1000, -1, 0), colour = 'green', built = true, map = 'm', chosen = 'A' }
local portals = { A, B }
local state = {}

local t = travel.step(portals, { x = 0, y = -50, z = 90 }, { x = 0, y = 50, z = 90 }, state, 0)
check(t and t.from == A and t.to == B, 'walking through A from behind goes to B')
check(near(t.arrival.x, 4000 - travel.OUT) and near(t.arrival.y, 1000) and near(t.arrival.z, 90), 'it comes out on the front of B (-X), in the middle, at the same height')
check(near(t.arrival.turn, 90), 'turned by the difference of the fronts (A faces 90 degrees, B 180) so that it walks away from B')

local back = travel.step(portals, { x = 0, y = 50, z = 90 }, { x = 0, y = -50, z = 90 }, {}, 0)
check(back and near(back.arrival.x, 4000 - travel.OUT), 'walking through A from the front also comes out on B\'s front')
check(near(back.arrival.turn, 270), 'and is turned round to leave along the front (90 + 180)')

check(travel.step(portals, { x = 0, y = -50, z = 90 }, { x = 0, y = -10, z = 90 }, {}, 0) == nil, 'not reaching the plane: no trip')
check(travel.step(portals, { x = 900, y = -50, z = 90 }, { x = 900, y = 50, z = 90 }, {}, 0) == nil, 'beside the frame: no trip')
check(travel.step(portals, { x = 0, y = -5000, z = 90 }, { x = 0, y = 5000, z = 90 }, {}, 0) == nil, 'a jump of 100 m between two polls is a fast travel, not a walk')

A.colour = 'red'
check(travel.step(portals, { x = 0, y = -50, z = 90 }, { x = 0, y = 50, z = 90 }, {}, 0) == nil, 'a red shield takes nobody')
A.colour = 'off'
check(travel.step(portals, { x = 0, y = -50, z = 90 }, { x = 0, y = 50, z = 90 }, {}, 0) == nil, 'nor an off one')
A.colour = 'green'
A.chosen = nil
B.gate = nil
check(travel.step(portals, { x = 0, y = -50, z = 90 }, { x = 0, y = 50, z = 90 }, {}, 0) == nil, 'a destination with no gate (frame gone) takes nobody')
B.gate = gate(4000, 1000, -1, 0)
A.chosen = 'B'
B.built = false
check(travel.step(portals, { x = 0, y = -50, z = 90 }, { x = 0, y = 50, z = 90 }, {}, 0) == nil, 'the picked destination is shut: nobody is sent, and not to any other portal')
B.built = true

-- after arriving: the portal came out of is not crossed again until the traveller is clear of it and the delay is over
local st = {}
travel.arrived(st, t, 10)
check(st.id == 'B' and near(st.untilTime, 10 + travel.DELAY), 'the arrival is noted')
local at = t.arrival
local again = travel.step(portals, { x = at.x + 60, y = at.y, z = at.z }, { x = at.x - 60, y = at.y, z = at.z }, st, 10.1)
check(again == nil, 'stepping back into the portal it came out of at once: nothing')
check(travel.step(portals, { x = 4000 + 60, y = 1000, z = 90 }, { x = 4000 - 60, y = 1000, z = 90 }, st, 12) == nil, 'and not later while still close to its plane')
check(travel.step(portals, { x = 4000 - 300, y = 1000, z = 90 }, { x = 4000 + 60, y = 1000, z = 90 }, st, 12) ~= nil, 'once it has been clear of the plane and the delay is over, B works again')
check(travel.step(portals, { x = 0, y = -50, z = 90 }, { x = 0, y = 50, z = 90 }, st, 10.1) ~= nil, 'another portal is always armed')

-- ---- walking into a red shield ------------------------------------------------------------------------------------------------
local said = {}
A.colour = 'red'
local into = { x = 0, y = -50, z = 90 }
local out = { x = 0, y = 50, z = 90 }
check(travel.refused(portals, into, out, said, 100) == A, 'a step through a red shield is reported')
check(travel.refused(portals, out, into, said, 101) == nil, 'and not again at once (it says why every few seconds at most)')
check(travel.refused(portals, into, out, said, 100 + travel.SAY + 0.1) == A, 'but again after a while')
check(travel.refused(portals, { x = 0, y = -50, z = 90 }, { x = 0, y = -10, z = 90 }, {}, 0) == nil, 'not reaching the plane: nothing')
check(travel.refused(portals, { x = 900, y = -50, z = 90 }, { x = 900, y = 50, z = 90 }, {}, 0) == nil, 'beside the frame: nothing')
check(travel.refused(portals, { x = 0, y = -5000, z = 90 }, { x = 0, y = 5000, z = 90 }, {}, 0) == nil, 'a jump is not a walk')
A.colour = 'off'
check(travel.refused(portals, into, out, {}, 0) == nil, 'an off shield (hidden) says nothing')
A.colour = 'green'
check(travel.refused(portals, into, out, {}, 0) == nil, 'a green one is crossed, not refused')

-- ---- vehicles: how far out, the turn, the pivot ------------------------------------------------------------------------------
check(travel.out(nil) == travel.OUT and travel.out(20) == travel.OUT, 'a player, or something small, comes out T.OUT from the plane')
check(travel.out(150) == 150 + travel.MARGIN and travel.out(900) == 960, 'a vehicle comes out its half-size plus a margin from the plane when that is more')
local rx, ry = travel.rotate(100, 0, 90)
check(near(rx, 0, 1e-9) and near(ry, 100, 1e-9), 'a vector along +X turned 90 degrees points along +Y (Unreal\'s yaw)')
rx, ry = travel.rotate(100, 50, 180)
check(near(rx, -100, 1e-9) and near(ry, -50, 1e-9), 'a half turn flips it')
rx, ry = travel.rotate(30, -40, 450)
local qx, qy = travel.rotate(30, -40, 90)
check(near(rx, qx, 1e-9) and near(ry, qy, 1e-9), '450 degrees is 90')
local px, py, pz = travel.pivot({ x = 1000, y = 2000, z = 300, turn = 0 }, 20, 0, -50)
check(near(px, 1020) and near(py, 2000) and near(pz, 250), 'the pivot of a vehicle that is not turned sits at its offset from the middle')
px, py, pz = travel.pivot({ x = 1000, y = 2000, z = 300, turn = 180 }, 20, 0, -50)
check(near(px, 980, 1e-9) and near(py, 2000, 1e-9) and near(pz, 250), 'turned round, the offset along the vehicle turns with it and the height stays')
local big = travel.step(portals, { x = 0, y = -50, z = 90 }, { x = 0, y = 50, z = 90 }, {}, 0, travel.out(900))
check(big and near(big.arrival.x, 4000 - 960) and near(big.arrival.y, 1000), 'a big vehicle comes out further from B\'s plane, on the front')

-- ---- leeway and near misses ------------------------------------------------------------------------------------------------------
-- A's opening is 272 cm high and 390 wide (half 195)
local tall = travel.step(portals, { x = 0, y = -50, z = 350 }, { x = 0, y = 50, z = 350 }, {}, 0, nil, 100)
check(tall and tall.from == A and near(tall.arrival.z, 272), 'a vehicle whose middle is 78 cm above the opening is taken with 100 cm of leeway, and comes out at the top of the opening')
check(travel.step(portals, { x = 0, y = -50, z = 350 }, { x = 0, y = 50, z = 350 }, {}, 0) == nil, 'without leeway it is not')
local miss = {}
local m, plane = travel.missed(portals, { x = 0, y = -50, z = 600 }, { x = 0, y = 50, z = 600 }, miss, 0, 100)
check(m == A and near(plane.up, 600), 'a pass 328 cm above the opening (beyond the leeway) is a near miss, with where it was')
check(travel.missed(portals, { x = 0, y = -50, z = 600 }, { x = 0, y = 50, z = 600 }, miss, 1, 100) == nil, 'said once, then not again for a few seconds')
check(travel.missed(portals, { x = 0, y = -50, z = 600 }, { x = 0, y = 50, z = 600 }, miss, 10, 100) == A, 'and again later')
check(travel.missed(portals, { x = 0, y = -50, z = 350 }, { x = 0, y = 50, z = 350 }, {}, 0, 100) == nil, 'a pass that was taken (inside the leeway) is not a miss')
check(travel.missed(portals, { x = 0, y = -50, z = 90 }, { x = 0, y = 50, z = 90 }, {}, 0, 0) == nil, 'nor one through the opening')
check(travel.missed(portals, { x = 0, y = -50, z = 9000 }, { x = 0, y = 50, z = 9000 }, {}, 0, 0) == nil, 'nor one far above it (nothing to do with the portal)')
check(travel.missed(portals, { x = 900, y = -50, z = 90 }, { x = 900, y = 50, z = 90 }, {}, 0, 0) == A, 'a pass beside the frame is a near miss')

-- the spots of an arrival: where he crossed and further out, then the same in the middle of the opening
do
    local gate = { x = 1000, y = 2000, fx = 1, fy = 0 }
    local list = travel.spots({ x = 1130, y = 2250 }, gate) -- 130 cm out, 250 cm to the side
    check(#list == 8 and list[1].x == 1130 and list[1].y == 2250 and list[1].how == nil and list[4].x == 1330 and list[4].y == 2250, 'the exact spot, then further out')
    check(list[5].x == 1130 and list[5].y == 2000 and list[5].how == 'the middle of the opening' and list[8].x == 1330 and list[8].y == 2000, 'then the middle of the opening')
    gate.z = 500
    check(travel.spots({ x = 1130, y = 2250, z = 547 }, gate, 260)[5].z == 500 + 182 and travel.spots({ x = 1130, y = 2250, z = 700 }, gate, 260)[1].z == 700,
        'a vehicle that went in low comes out over the floor, any other at the height it went in')
    check(#travel.spots({ x = 1130, y = 2000 }, gate) == 4, 'who comes out in the middle has no other middle to try')
end

print(string.format('Portals travel tests: %d checks passed', passed))
return passed
