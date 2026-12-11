-- Offline test for Portals/Scripts/spots.lua: lua5.4 Portals/tests/spots_test.lua (from the repository root)
local S = dofile('Portals/Scripts/spots.lua')
local passed, failed = 0, 0
local function check(cond, what) if cond then passed = passed + 1 else failed = failed + 1 print('FAIL: ' .. what) end end
local function near(a, b) return math.abs(a - b) < 1e-6 end

-- the 5 spots of a tile
local spots = S.floorSpots({ x = 1000, y = 2000, yaw = 0 })
check(#spots == 5 and spots[1].kind == 'center' and near(spots[1].x, 1000) and near(spots[1].y, 2000), 'the middle first')
local corners = 0
for i = 2, 5 do
    local s = spots[i]
    if s.kind == 'corner' and near(math.abs(s.x - 1000), 256) and near(math.abs(s.y - 2000), 256) then corners = corners + 1 end
end
check(corners == 4, 'four corners, 256 cm from the middle each way')
local turned = S.floorSpots({ x = 0, y = 0, yaw = 90 })
local ok = true
for i = 2, 5 do ok = ok and near(math.abs(turned[i].x), 256) and near(math.abs(turned[i].y), 256) end
check(ok and near(turned[1].yaw, 90), 'a tile turned 90 degrees has the same corners and its own yaw')
local diag = S.floorSpots({ x = 0, y = 0, yaw = 45 })
local onAxis = false
for i = 2, 5 do if near(diag[i].y, 0) and near(math.abs(diag[i].x), 256 * math.sqrt(2)) then onAxis = true end end
check(onAxis, 'a tile turned 45 degrees has its corners on the axes')

-- a camera looking down at a point: ray from (x, y, z) to the point
local function view(from, to, extra)
    local dx, dy, dz = to.x - from.x, to.y - from.y, to.z - from.z
    local len = math.sqrt(dx * dx + dy * dy + dz * dz)
    local v = { ray = { x = from.x, y = from.y, z = from.z, dx = dx / len, dy = dy / len, dz = dz / len }, reach = len,
        aim = { x = to.x, y = to.y, z = to.z }, frame = { x = 0, y = 0, yaw = 0 } }
    for k, x in pairs(extra or {}) do v[k] = x end
    return v
end
local cam = { x = -600, y = -100, z = 170 }

-- floor: the nearest of the 5 spots to where the crosshair is on the floor
local s = S.choose(view(cam, { x = 200, y = 220, z = 0 }), {})
check(s and s.kind == 'corner' and near(s.x, 256) and near(s.y, 256) and near(s.z, 0), 'aimed near a corner: that corner, at the floor height')
s = S.choose(view(cam, { x = 20, y = -30, z = 0 }), {})
check(s and s.kind == 'center' and near(s.x, 0) and near(s.y, 0), 'aimed near the middle: the middle')
s = S.choose(view(cam, { x = 20, y = -30, z = 12.5 }), {})
check(s and near(s.z, 12.5), 'a floor at another height: the spot is at that height')

-- a taken spot is skipped: the next nearest free one
local base = { x = 0, y = 0, z = 0, yaw = 0 }
-- (a camera on the other side, the line of sight ending well off the pillar: aimed at its foot it would hit its body)
s = S.choose(view({ x = 600, y = 300, z = 170 }, { x = 120, y = -100, z = 0 }), { base })
check(s and s.kind == 'corner' and near(s.x, 256) and near(s.y, -256), 'the middle is taken: the nearest free spot is a corner')
check(S.taken({ base }, 10, 10, 0) and not S.taken({ base }, 100, 0, 0) and not S.taken({ base }, 0, 0, 384), 'taken: near the foot only')

-- stacking: aiming at a pillar puts the spot one storey above it
s = S.choose(view(cam, { x = 0, y = 0, z = 200 }, { aim = false }), { base })
check(s and s.kind == 'stack' and near(s.x, 0) and near(s.y, 0) and near(s.z, 384) and s.below == base, 'aimed at a pillar: one storey above its foot')
s = S.choose(view(cam, { x = 20, y = 0, z = 380 }, { aim = false }), { base })
check(s and s.kind == 'stack', 'aimed at its top, a little off: still the pillar')
s = S.choose(view(cam, { x = 0, y = 400, z = 0 }), { base })
check(s and s.kind ~= 'stack', 'aimed at the floor away from the pillar: a floor spot, not a stack')
local second = { x = 0, y = 0, z = 384, yaw = 0 }
s = S.choose(view(cam, { x = 0, y = 0, z = 300 }, { aim = false }), { base, second })
check(s and s.kind == 'stack' and near(s.z, 768) and s.below == second, 'a pillar already on top: the spot is above the top one')
check(not S.taken({ base, second }, 0, 0, 384 * 2) and S.taken({ base, second }, 0, 0, 384), 'the stack knows which heights are taken')

-- too high a stack
local tall = {}
for i = 0, 9 do tall[#tall + 1] = { x = 0, y = 0, z = 384 * i, yaw = 0 } end
s = S.choose(view(cam, { x = 0, y = 0, z = 1900 }, { aim = false }), tall)
check(s == nil, 'ten pieces are the most in one stack: no spot above')

-- the line of sight must reach the pillar: a wall in front of it blocks the stack
local v = view(cam, { x = -300, y = 0, z = 100 }, { aim = false })
check(S.pass(v, base) == nil, 'a line of sight that ends before the pillar passes nothing')
v = view(cam, { x = 0, y = 0, z = 2000 }, { aim = false })
check(S.pass(v, base) == nil, 'a line of sight passing far above the pillar passes nothing')
check(S.pass(view(cam, { x = 0, y = 0, z = 200 }), base) < 1e-6, 'a line of sight at the axis: gap 0')
check(S.pass(view(cam, { x = 0, y = 0, z = 600 }), base, nil, 2) < 1e-6 and S.pass(view(cam, { x = 0, y = 0, z = 600 }), base) == nil,
    'a stack of two pieces is as tall as two')
check(S.pass({ ray = { x = 0, y = 0, z = 500, dx = 0, dy = 0, dz = -1 }, reach = 500 }, base) == nil, 'straight down: no sideways pass')

-- nothing to aim at
check(S.choose({ ray = view(cam, { x = 0, y = 400, z = 0 }).ray, reach = 3000 }, {}) == nil, 'no floor and no pillar: no spot (the game refuses)')
check(S.choose(view(cam, { x = 0, y = 0, z = 0 }, { frame = false }), {}) == nil, 'a floor with no tile found: no spot')

-- arrived (the gate may open): on the spot and upright
local spot = { x = 100, y = 200, z = 0, yaw = 90 }
check(S.arrived(spot, { x = 100.4, y = 200.2, z = 0.3, yaw = 90.5, pitch = 0.2, roll = -0.3 }), 'on the spot, upright: arrived')
check(not S.arrived(spot, { x = 103, y = 200, z = 0, yaw = 90 }), 'a little off the spot: not yet')
check(not S.arrived(spot, { x = 100, y = 200, z = 5, yaw = 90 }), 'too high: not yet')
check(not S.arrived(spot, { x = 100, y = 200, z = 0, yaw = 95 }), 'turned: not yet')
check(not S.arrived(spot, { x = 100, y = 200, z = 0, yaw = 90, pitch = 12 }), 'tilted: never (a tilted piece would be built tilted)')
check(S.arrived({ x = 0, y = 0, z = 0, yaw = 179.8 }, { x = 0, y = 0, z = 0, yaw = -179.8 }), 'yaw compares around the circle')

-- decide: the gate opens only on a real spot
local function input(over)
    local i = { view = view(cam, { x = 200, y = 220, z = 0 }), pillars = {}, now = 0,
        cur = { x = 256, y = 256, z = 0, yaw = 0, pitch = 0, roll = 0 },
        floor = function() return { z = 0, nz = 1 } end, blocked = function() return nil end }
    for k, v in pairs(over or {}) do i[k] = v end
    return i
end
local st = S.newState()
local out = S.decide(st, input())
check(not out.open and out.why == 'settling' and near(out.spot.x, 256), 'on its spot for one frame: not yet')
S.decide(st, input())
out = S.decide(st, input())
check(out.open and out.why == 'arrived' and near(out.spot.x, 256) and near(out.spot.z, 0), 'on its spot, upright, a floor under it, three frames: the gate opens')
out = S.decide(st, input({ cur = { x = 256, y = 256, z = 9, yaw = 0 } }))
check(not out.open and out.why == 'moving', 'it leaves the spot: shut at once')
out = S.decide(st, input())
check(not out.open and out.why == 'settling', 'back on it: it has to settle again')
out = S.decide(S.newState(), input({ cur = { x = 150, y = 256, z = 0, yaw = 0 } }))
check(not out.open and out.why == 'moving' and near(out.gap.xy, 106), 'still gliding to the spot: closed, and the gap is told')
out = S.decide(S.newState(), input({ cur = { x = 256, y = 256, z = 0, yaw = 0, pitch = 9 } }))
check(not out.open and near(out.gap.pitch, 9), 'tilted: closed')
-- the crosshair on a chest lid (95 cm up): the spot is still at the floor, not in mid-air
local seen
local function settled(over) local s = S.newState() local o for _ = 1, 3 do o = S.decide(s, input(over)) end return o end
out = settled({ view = view(cam, { x = 200, y = 220, z = 95 }),
    floor = function(p) seen = p return { z = 0, nz = 1 } end, cur = { x = 256, y = 256, z = 0, yaw = 0 } })
check(out.open and near(out.spot.z, 0), 'aimed at something raised: the spot is at the floor')
check(seen and near(math.sqrt((seen.x - 256) ^ 2 + (seen.y - 256) ^ 2), 20), 'the floor is looked at 20 cm in from a corner')
out = S.decide(S.newState(), input({ view = view(cam, { x = 200, y = 220, z = 95 }), floor = function() return nil, 'BP_SpiceSiloContainer_C' end }))
check(not out.open and out.spot == nil and out.why == 'on BP_SpiceSiloContainer_C', 'a chest where the floor should be: no spot, the gate stays closed')
out = S.decide(S.newState(), input({ floor = function() return { z = 0, nz = 0.6 } end }))
check(not out.open and out.why == 'floor not flat', 'a slope: no spot')
out = S.decide(S.newState(), input({ blocked = function() return 'BP_Table_C' end }))
check(not out.open and out.spot == nil and out.why == 'blocked by BP_Table_C', 'something in the way: closed')
out = S.decide(S.newState(), input({ view = view(cam, { x = 200, y = 220, z = 0 }, { aim = false }) }))
check(not out.open and out.why == 'no spot', 'no floor under the crosshair: no spot')
-- a stack spot asks for no floor
local asked = false
out = settled({ view = view(cam, { x = 0, y = 0, z = 200 }, { aim = false }), pillars = { base },
    floor = function() asked = true return nil end, cur = { x = 0, y = 0, z = 384, yaw = 0 } })
check(out.open and near(out.spot.z, 384) and not asked, 'on top of a pillar: no floor is looked for, the gate opens when the preview is there')
-- memo: what is on a spot is looked at once per 0.25 s
local calls = 0
local counting = { floor = function() calls = calls + 1 return { z = 0, nz = 1 } end }
st = S.newState()
S.decide(st, input({ now = 0, floor = counting.floor }))
S.decide(st, input({ now = 0.1, floor = counting.floor }))
check(calls == 1, 'the same spot a moment later: not looked at again')
S.decide(st, input({ now = 0.5, floor = counting.floor }))
check(calls == 2, 'half a second later: looked at again')

-- aiming at the preview itself (it stands on top of the stack): the spot is kept
local ghostTop = { x = 0, y = 0, z = 700 } -- a camera line to a point at the ghost's height, above the pillar's top
local aimGhost = view(cam, { x = 0, y = 0, z = 384 + 250 }, { aim = false })
check(S.choose(aimGhost, { base }) == nil, 'aimed above the pillar: no spot when nothing is held')
local held = S.choose(view(cam, { x = 0, y = 0, z = 200 }, { aim = false }), { base })
local kept = S.choose(aimGhost, { base }, nil, held)
check(kept and kept.kind == 'stack' and near(kept.z, 384), 'aimed at the preview standing on it: the stack spot is held')
check(S.choose(view(cam, { x = 0, y = 0, z = 384 + 900 }, { aim = false }), { base }, nil, held) == nil, 'aimed far above the preview: let go')
-- a slip of the crosshair: the spot is kept for a moment, then let go
local gs = S.newState()
local stackInput = input({ view = view(cam, { x = 0, y = 0, z = 200 }, { aim = false }), pillars = { base }, now = 0,
    cur = { x = 0, y = 0, z = 384, yaw = 0 } })
local o1 = S.decide(gs, stackInput)
local sky = input({ view = view(cam, { x = 0, y = 0, z = 3000 }, { aim = false }), pillars = { base }, now = 0.1, cur = { x = 0, y = 0, z = 384, yaw = 0 } })
local o2 = S.decide(gs, sky)
check(o1.spot and o2.spot and near(o2.spot.z, 384) and o2.spot.kind == 'stack', 'the crosshair slips off for 0.1 s: the spot is kept')
sky.now = 0.6
local o3 = S.decide(gs, sky)
check(o3.spot == nil and not o3.open and o3.why == 'no spot', 'after 0.5 s it is let go')

-- triangle floors: 3 corners and the middle, 512 cm a side
local function d(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
for _, yaw in ipairs({ 0, 30, 170 }) do
    local tr = S.triSpots({ x = 1000, y = -500, yaw = yaw })
    check(#tr == 4 and tr[1].kind == 'center' and near(tr[1].x, 1000) and near(tr[1].y, -500), 'a triangle has its middle first (yaw ' .. yaw .. ')')
    check(near(d(tr[2], tr[3]), 512) and near(d(tr[3], tr[4]), 512) and near(d(tr[2], tr[4]), 512), 'its 3 corners are 512 cm apart (yaw ' .. yaw .. ')')
    check(near(d(tr[1], tr[2]), 512 / math.sqrt(3)) and near(d(tr[1], tr[3]), 512 / math.sqrt(3)), 'and each is a circumradius from the middle')
end
local apex = S.triSpots({ x = 0, y = 0, yaw = 0 })[2]
check(near(apex.x, 0) and near(apex.y, -512 / math.sqrt(3)), 'the apex points to the model\'s -Y')
local apex90 = S.triSpots({ x = 0, y = 0, yaw = 90 })[2]
check(near(apex90.x, 512 / math.sqrt(3)) and near(apex90.y, 0), 'turned 90 degrees it points to the world +X (yaw - 90 degrees)')
local triView = view(cam, { x = 200, y = 150, z = 0 }, { frame = { x = 0, y = 0, yaw = 0, tri = { x = 0, y = 0, yaw = 0 } } })
local ts = S.choose(triView, {})
check(ts and ts.kind == 'corner' and near(d(ts, { x = 0, y = 0 }), 512 / math.sqrt(3)), 'aimed on a triangle floor: the spot is one of its corners, not a square tile\'s')
check(near(ts.fx, 0) and near(ts.fy, 0), 'and the floor is looked for toward the triangle\'s middle')
-- alt + wheel turns the pillar through a triangle floor's three directions (60 degrees apart); a square keeps its tile's yaw
local function yawOf(v, turns) local r = S.choose(v, {}, nil, nil, turns) return r and r.yaw end
check(near(yawOf(triView, 0), 0) and near(yawOf(triView, nil), 0), 'a triangle floor, no turn: the tile\'s yaw')
check(near(yawOf(triView, 1), 60) and near(yawOf(triView, 2), 120) and near(yawOf(triView, 3), 0), 'each step turns the pillar 60 degrees round the three directions')
check(near(yawOf(triView, -1), 120) and near(yawOf(triView, -2), 60), 'turning back goes the other way round')
local triTurned = view(cam, { x = 200, y = 150, z = 0 }, { frame = { x = 0, y = 0, yaw = 150, tri = { x = 0, y = 0, yaw = 150 } } })
check(near(yawOf(triTurned, 1), -150) and near(yawOf(triTurned, 2), -90), 'a turned triangle floor: the steps count from its yaw, wrapped to -180..180')
local sqView = view(cam, { x = 200, y = 150, z = 0 }, { frame = { x = 0, y = 0, yaw = 30 } })
check(near(yawOf(sqView, 1), 30) and near(yawOf(sqView, 2), 30), 'a square tile is the same turned a quarter: its pillar keeps the tile\'s yaw')

-- hysteresis: open within 2 cm, held to 5 cm, shut beyond; and a stack's height does not add up errors
local hs = S.newState()
local function at(dz) return input({ cur = { x = 256, y = 256, z = dz, yaw = 0, pitch = 0, roll = 0 } }) end
S.decide(hs, at(1.5)) S.decide(hs, at(1.5))
check(S.decide(hs, at(1.5)).open, 'within 2 cm for 3 frames: open')
check(S.decide(hs, at(4.5)).open, 'then 4.5 cm off (a sway of the camera): still open')
check(not S.decide(hs, at(6)).open, 'but 6 cm off: shut')
local cs = S.newState()
S.decide(cs, at(3)) S.decide(cs, at(3))
check(not S.decide(cs, at(3)).open, 'a closed gate does not open 3 cm off')
local drift = { { x = 0, y = 0, z = 0, yaw = 0 }, { x = 0, y = 0, z = 386, yaw = 0 }, { x = 0, y = 0, z = 771, yaw = 0 } }
s = S.choose(view(cam, { x = 0, y = 0, z = 500 }, { aim = false }), drift)
check(s and s.kind == 'stack' and near(s.z, 1152), 'the stack\'s next spot is from the lowest foot: 3 x 384, not the top one\'s own error')

-- explain: why a stack is not aimed at
do
    local pillars = { { x = 0, y = 0, z = 0, yaw = 0 }, { x = 0, y = 0, z = 384, yaw = 0 } }
    local view = { ray = { x = -600, y = 130, z = 100, dx = 1, dy = 0, dz = 0.2 }, reach = 500 }
    local cat, detail = S.explain(view, pillars)
    check(cat == 'no stack aimed at' and detail:find('2 high', 1, true) and detail:find('130 cm from its axis', 1, true), 'explain names the stack and how far the line of sight passes it')
    check(S.explain({ ray = { x = -600, y = 5000, z = 100, dx = 1, dy = 0, dz = 0 }, reach = 500 }, pillars) == nil, 'explain: a line of sight far from every stack says nothing')
end

-- aiming at a tall stack from close by: the line of sight is pitched steeply up, and the pillar's 50 cm skin is 100 cm of line
-- (found 2026-12-11: aims at the 3rd pillar and above were refused)
do
    local pillars = {}
    for i = 0, 3 do pillars[#pillars + 1] = { x = 0, y = 0, z = i * 384, yaw = 0 } end
    local cam = { x = -400, y = 0, z = 170 }
    for piece = 1, 4 do
        local aim = { x = 0, y = 0, z = (piece - 1) * 384 + 192 } -- the middle of this piece, on its axis
        local len = math.sqrt((aim.x - cam.x) ^ 2 + (aim.z - cam.z) ^ 2)
        local d = { x = (aim.x - cam.x) / len, y = 0, z = (aim.z - cam.z) / len }
        local reach = len - 50 / math.sqrt(d.x * d.x + d.y * d.y) -- the line ends at the skin, 50 cm sideways before the axis
        local skin = { x = cam.x + d.x * reach, y = 0, z = cam.z + d.z * reach }
        local ray = { x = cam.x, y = cam.y, z = cam.z, dx = d.x, dy = d.y, dz = d.z }
        local gap = S.pass({ ray = ray, reach = reach }, pillars[1], nil, 4)
        check(gap and gap <= 90, 'aimed at piece ' .. piece .. ' of 4 from 4 m (pitch ' .. string.format('%.0f', math.deg(math.asin(d.z))) .. '): the line passes the stack')
        local gapHit = S.pass({ ray = ray, reach = reach, hit = skin }, pillars[1], nil, 4)
        check(gapHit and gapHit <= 90, '... and so does its hit point on the skin')
        local spot = S.choose({ ray = ray, reach = reach, hit = skin }, pillars, nil, nil)
        check(spot and spot.kind == 'stack' and near(spot.z, 4 * 384), '... and the spot is one storey over the top')
    end
    -- a pillar corner (70 cm from the axis) at a level line
    local cornerRay = { x = -400, y = 0, z = 100, dx = 1, dy = 0, dz = 0 }
    check(S.pass({ ray = cornerRay, reach = 330 }, pillars[1], nil, 4) ~= nil, 'a level line ending 70 cm before the axis (a corner) is still the pillar')
    check(S.pass({ ray = cornerRay, reach = 200 }, pillars[1], nil, 4) == nil, 'a level line ending 200 cm before the axis is not (something else is in front)')
    check((S.pass({ ray = { x = -400, y = 200, z = 100, dx = 1, dy = 0, dz = 0 }, reach = 330, hit = { x = -70, y = 200, z = 100 } }, pillars[1], nil, 4) or 999) > 90,
        'a hit 200 cm to the side of the axis is not the pillar')
end

-- arcs: one tile long, on a stack's top or on from an arc's end, along the grid
do
    local stack = { { x = 0, y = 0, z = 0, yaw = 0 } }
    local function view(hit, from) -- a line of sight from `from` to `hit`
        local dx, dy, dz = hit.x - from.x, hit.y - from.y, hit.z - from.z
        local len = math.sqrt(dx * dx + dy * dy + dz * dz)
        return { ray = { x = from.x, y = from.y, z = from.z, dx = dx / len, dy = dy / len, dz = dz / len }, reach = len, hit = hit }
    end
    local east = view({ x = 50, y = 0, z = 200 }, { x = 400, y = 0, z = 170 })
    local a = S.chooseArc(east, stack, {})
    check(a and a.kind == 'arc' and near(a.x, 256) and near(a.y, 0) and near(a.z, 384) and near(a.yaw, 0), 'aiming at the east face of a pillar: an arc on its top, going east')
    local west = view({ x = -50, y = 0, z = 200 }, { x = -400, y = 0, z = 170 })
    a = S.chooseArc(west, stack, {})
    check(a and near(a.x, -256) and near(a.y, 0) and near(a.z, 384) and math.abs(math.abs(a.yaw) - 180) < 0.01, 'the west face: the arc goes west')
    local north = view({ x = 0, y = 50, z = 200 }, { x = 0, y = 400, z = 170 })
    a = S.chooseArc(north, stack, {})
    check(a and near(a.x, 0) and near(a.y, 256) and near(a.yaw, 90), 'the north face: north')
    -- the line only passes the pillar (no hit on it): the side facing the camera
    local passing = { ray = { x = 400, y = 0, z = 200, dx = -1, dy = 0, dz = 0 }, reach = 345 }
    a = S.chooseArc(passing, stack, {})
    check(a and near(a.x, 256) and near(a.y, 0), 'a line of sight that passes the pillar: the arc goes toward the camera')
    -- turned grid: the directions follow the pillar's yaw
    local turned = { { x = 0, y = 0, z = 0, yaw = 45 } }
    a = S.chooseArc(view({ x = 35, y = 35, z = 200 }, { x = 300, y = 300, z = 170 }), turned, {})
    check(a and near(a.x, 256 * math.cos(math.rad(45)), 0.5) and near(a.yaw, 45), 'a pillar on a turned tile: arcs along the tile')
    -- taken: the next nearest side
    local arcs = { { x = 256, y = 0, z = 384, yaw = 0 } }
    a = S.chooseArc(east, stack, arcs)
    check(a and not (near(a.x, 256) and near(a.y, 0)) and a.kind == 'arc', 'the side aimed at is taken: another side is offered')
    check(S.arcTaken(arcs, { x = 256, y = 0, z = 384, yaw = 180 }) and not S.arcTaken(arcs, { x = 256, y = 0, z = 384, yaw = 90 }), 'an arc has no front: 0 and 180 degrees are one spot')
    -- all four taken: nothing
    local full = { { x = 256, y = 0, z = 384, yaw = 0 }, { x = -256, y = 0, z = 384, yaw = 0 }, { x = 0, y = 256, z = 384, yaw = 90 }, { x = 0, y = -256, z = 384, yaw = 90 } }
    check(S.chooseArc(east, stack, full) == nil, 'a pillar with an arc on each side: no spot')
    -- from an arc: straight on from the nearer end, or turned toward the side hit
    local one = { { x = 256, y = 0, z = 384, yaw = 0 } }
    a = S.chooseArc(view({ x = 456, y = 0, z = 440 }, { x = 456, y = 400, z = 500 }), {}, one)
    check(a and near(a.x, 768) and near(a.y, 0) and near(a.z, 384) and near(a.yaw, 0), 'aiming at the far end of an arc: it goes on straight')
    a = S.chooseArc(view({ x = 356, y = 55, z = 440 }, { x = 356, y = 400, z = 500 }), {}, one)
    check(a and near(a.x, 512) and near(a.y, 256) and near(a.yaw, 90), 'aiming at its north side: the next arc turns north at the nearer end')
    a = S.chooseArc(view({ x = 100, y = -55, z = 440 }, { x = 100, y = -400, z = 500 }), {}, one)
    check(a and near(a.x, 0) and near(a.y, -256) and near(a.yaw, -90), 'aiming at its south side near the other end: it turns south there')
    check(S.chooseArc(view({ x = 1500, y = 0, z = 440 }, { x = 1500, y = 400, z = 500 }), {}, one) == nil, 'aiming far from any pillar or arc: no spot')
    -- stickiness: a crosshair sliding around a pillar's edge or an arc's middle does not make the spot flip back and forth
    local function flips(path, pillars_, arcs_)
        local held, n, last = nil, 0, nil
        for _, v in ipairs(path) do
            local a = S.chooseArc(v, pillars_, arcs_, nil, held)
            if a then
                local key = string.format('%.0f %.0f', a.x, a.y)
                if last and key ~= last then n = n + 1 end
                last, held = key, a
            end
        end
        return n, last
    end
    local edge = {} -- the crosshair on the pillar near the diagonal between its east and north faces, 30 to 52 degrees
    for _, deg in ipairs({ 30, 38, 48, 40, 50, 36, 52, 44 }) do
        local r = math.rad(deg)
        edge[#edge + 1] = view({ x = 50 * math.cos(r), y = 50 * math.sin(r), z = 200 }, { x = 400, y = 400, z = 170 })
    end
    local n, at = flips(edge, stack, {})
    check(n == 0 and at == '256 0', 'a crosshair wobbling round a pillar\'s diagonal: the arc stays on the east side (no flips)')
    local control, last = 0, nil -- without the memory the same path flips
    for _, v in ipairs(edge) do
        local a = S.chooseArc(v, stack, {})
        local key = string.format('%.0f %.0f', a.x, a.y)
        if last and key ~= last then control = control + 1 end
        last = key
    end
    check(control >= 2, 'the same path without the memory does flip (the test means something)')
    local sweep = {} -- a real move round the pillar: east to north
    for _, deg in ipairs({ 10, 30, 50, 70, 80 }) do local r = math.rad(deg) sweep[#sweep + 1] = view({ x = 50 * math.cos(r), y = 50 * math.sin(r), z = 200 }, { x = 400, y = 400, z = 170 }) end
    n, at = flips(sweep, stack, {})
    check(n == 1 and at == '0 256', 'a real move round the corner: it goes over to the north side, once')
    local mid = {} -- the crosshair over the middle of an arc, moving a little either way of its middle
    for _, x in ipairs({ 300, 280, 250, 230, 260, 240, 270, 250 }) do mid[#mid + 1] = view({ x = x, y = 5, z = 440 }, { x = x, y = 400, z = 500 }) end
    n, at = flips(mid, {}, one)
    check(n == 0, 'a crosshair wobbling over the middle of an arc: the end it goes on from stays (no flips)')
    local control2, last2 = 0, nil
    for _, v in ipairs(mid) do
        local a = S.chooseArc(v, {}, one)
        local key = a and string.format('%.0f %.0f', a.x, a.y)
        if last2 and key ~= last2 then control2 = control2 + 1 end
        last2 = key
    end
    check(control2 >= 2, 'the same path without the memory does flip at the arc\'s middle')
    local line = {} -- the crosshair wobbling on the line between straight on and turned
    for _, y in ipairs({ 20, 35, 25, 40, 20, 38, 22 }) do line[#line + 1] = view({ x = 400, y = y, z = 440 }, { x = 400, y = 400, z = 500 }) end
    local held, changes, lastKey = nil, 0, nil
    for _, v in ipairs(line) do
        local a = S.chooseArc(v, {}, one, nil, held)
        local key = a and string.format('%.0f %.0f %.0f', a.x, a.y, a.yaw)
        if lastKey and key ~= lastKey then changes = changes + 1 end
        lastKey, held = key, a or held
    end
    check(changes <= 1, 'a crosshair wobbling on the line between straight on and turned: at most one change')
    -- decide, for an arc: no floor needed, the box must be clear, the gate opens after the settle frames
    local state = S.newState()
    local blockedBy, floorCalled = nil, false
    local function frame(now, cur)
        return S.decide(state, { kind = 'arc', view = east, pillars = stack, arcs = {}, cur = cur, now = now,
            floor = function() floorCalled = true return { z = 0, nz = 1 } end, blocked = function() return blockedBy end })
    end
    local on = { x = 256, y = 0, z = 384, yaw = 0, pitch = 0, roll = 0 }
    local out
    for i = 1, 4 do out = frame(i * 0.016, on) end
    check(out.open and out.spot.kind == 'arc' and not floorCalled, 'an arc preview on its spot: the gate opens, no floor asked')
    blockedBy = 'BP_Chair_C'
    state = S.newState()
    out = frame(1, on)
    check(not out.open and out.why == 'blocked by BP_Chair_C', 'something in the arc\'s way: refused')
end

-- steering: the game's preview follows (its own spot G + the offset T) in one of two ways, both seen in the user's logs (2026-12-11):
--   glide: it moves k (0.70) of the way each frame, and the offset it uses is the one READ in the frame (so the offset written in a
--          frame takes effect a frame later);
--   snap:  it is on G + the offset just written, at once (after a big change of the spot: dozens of frames, ratio 1.00).
-- The controller reads only the preview's position and the offset (and where the camera's line of sight hits) and writes the offset
-- that puts the game's target on the spot. A law that assumed the glide while the game snapped ran away to 1e100 in 40 frames.
local AX = { 'x', 'y', 'z' }
local HITSHIFT = { x = 9.5, y = 10.8, z = 0 }
-- regimeOf(i) -> 'glide' | 'snap'; gOf(i) -> the game's spot; withHit: the camera's hit point is passed (the game's spot + 9.5, 10.8)
local function simulate(kTrue, kModel, gOf, frames, spot, noise, regimeOf, withHit, p0)
    local p, R, m = p0 or { x = 0, y = 0, z = 0 }, { x = 0, y = 0, z = 0 }, S.newModel()
    local trail, worstT = {}, 0
    local seed = 12345
    local function rnd() seed = (seed * 1103515245 + 12345) % 2147483648 return seed / 2147483648 * 2 - 1 end
    for i = 1, frames do
        local G = gOf(i)
        local hit = withHit and { x = G.x + HITSHIFT.x, y = G.y + HITSHIFT.y, z = G.z + HITSHIFT.z } or nil
        local W = S.steer(m, p, R, spot, hit, { k = kModel })
        local next = {}
        local snap = regimeOf and regimeOf(i) == 'snap'
        for _, a in ipairs(AX) do
            worstT = math.max(worstT, math.abs(W[a]))
            if snap then next[a] = G[a] + W[a] + (noise and noise * rnd() or 0)
            else next[a] = p[a] + kTrue * (G[a] + R[a] - p[a]) + (noise and noise * rnd() or 0) end
        end
        R, p = W, next
        trail[i] = { x = p.x, y = p.y, z = p.z }
    end
    trail.worstT = worstT
    return trail
end
local function errAt(trail, i, spot)
    local e = 0
    for _, a in ipairs(AX) do e = math.max(e, math.abs(trail[i][a] - spot[a])) end
    return e
end
local function worstFrom(trail, from, spot)
    local w = 0
    for i = from, #trail do w = math.max(w, errAt(trail, i, spot)) end
    return w
end
local function firstWithin(trail, cm, spot)
    for i = 1, #trail do if errAt(trail, i, spot) <= cm then return i end end
end
local function overshoot(trail, spot) -- how far past the spot, on any axis, going the way it came from (the preview starts at 0)
    local o = 0
    for i = 1, #trail do for _, a in ipairs(AX) do
        local past = (trail[i][a] - spot[a]) * (spot[a] > 0 and 1 or -1)
        if past > o then o = past end
    end end
    return o
end
local goal = { x = 500, y = -300, z = 700 }
local still = function() return { x = 40, y = -20, z = 10 } end
local trail = simulate(0.70, 0.70, still, 60, goal)
check((firstWithin(trail, 2, goal) or 999) <= 8, 'a still crosshair, the glide as measured (0.70): on the spot within 2 cm in 8 frames (' .. firstWithin(trail, 2, goal) .. ')')
check(worstFrom(trail, 8, goal) < 2 and overshoot(trail, goal) < 3, '... staying there, never past it by more than 3 cm')
trail = simulate(0.70, 0.70, still, 60, goal, nil, nil, true)
check((firstWithin(trail, 2, goal) or 999) <= 8 and worstFrom(trail, 8, goal) < 2, 'the same with the camera hit point given: no worse (' .. firstWithin(trail, 2, goal) .. ' frames)')
for _, kTrue in ipairs({ 0.55, 0.8 }) do
    trail = simulate(kTrue, 0.70, still, 60, goal)
    check((firstWithin(trail, 2, goal) or 999) <= 14 and worstFrom(trail, 14, goal) < 5 and overshoot(trail, goal) < 60,
        'glide ' .. kTrue .. ' (the model 0.70): on the spot within 14 frames, and past it by less than 60 cm (' .. string.format('%.0f', overshoot(trail, goal)) .. ')')
end
for _, kTrue in ipairs({ 0.35, 0.44, 0.9 }) do
    trail = simulate(kTrue, 0.70, still, 80, goal)
    check((firstWithin(trail, 2, goal) or 999) <= 30 and worstFrom(trail, 30, goal) < 8 and overshoot(trail, goal) < 175 and trail.worstT < 3000,
        'glide ' .. kTrue .. ' (the model 0.70, a wide miss): settled within 30 frames, past the 7 m move by less than 175 cm (' .. string.format('%.0f', overshoot(trail, goal)) .. ')')
end
-- the snap: the preview is on G + the offset just written
local snap = function() return 'snap' end
trail = simulate(0.70, 0.70, still, 40, goal, nil, snap)
check((firstWithin(trail, 2, goal) or 999) <= 3 and worstFrom(trail, 3, goal) < 1 and trail.worstT < 3000,
    'a snapping game: on the spot within 3 frames, and no runaway (T at most ' .. string.format('%.0f', trail.worstT) .. ')')
trail = simulate(0.70, 0.70, still, 40, goal, nil, snap, true)
check((firstWithin(trail, 2, goal) or 999) <= 3 and worstFrom(trail, 3, goal) < 1, '... also with the camera hit point given')
-- the game changes from one to the other, as the user's log shows (the glide at a still aim, the snap after a big jump)
for _, every in ipairs({ 3, 5, 7, 11 }) do
    local mixed = function(i) return (math.floor(i / every) % 2 == 0) and 'glide' or 'snap' end
    for _, withHit in ipairs({ false, true }) do
        trail = simulate(0.70, 0.70, still, 120, goal, nil, mixed, withHit)
        check(trail.worstT < 3000 and worstFrom(trail, 40, goal) < 10,
            'regime changing every ' .. every .. ' frames' .. (withHit and ' (hit given)' or '') .. ': no runaway (T at most ' .. string.format('%.0f', trail.worstT) .. '), within 10 cm after 40 frames (' .. string.format('%.1f', worstFrom(trail, 40, goal)) .. ')')
    end
end
-- the crosshair slides 15 cm a frame for 20 frames (a 3 m sweep), then stops
local slide = function(i) local d = math.min(20, math.max(0, i - 10)) * 15 return { x = 40 + d, y = -20 + d / 2, z = 10 } end
trail = simulate(0.70, 0.70, slide, 80, goal)
check(worstFrom(trail, 12, goal) < 40, 'a crosshair sliding 15 cm a frame: never more than 40 cm off (' .. string.format('%.1f', worstFrom(trail, 12, goal)) .. ')')
check(worstFrom(trail, 40, goal) < 2, '... and on the spot again 10 frames after it stops')
-- the game's own spot jumps 3 m (the crosshair crosses from a wall to the floor behind)
local jump = function(i) return i < 20 and { x = 40, y = -20, z = 10 } or { x = 340, y = -20, z = 10 } end
for _, withHit in ipairs({ false, true }) do
    trail = simulate(0.70, 0.70, jump, 60, goal, nil, nil, withHit)
    check(worstFrom(trail, 30, goal) < 2, 'the game\'s spot jumps 3 m' .. (withHit and ' (hit given)' or '') .. ': back on the spot 10 frames later')
    trail = simulate(0.70, 0.70, jump, 60, goal, nil, function(i) return i >= 20 and i < 30 and 'snap' or 'glide' end, withHit)
    check(trail.worstT < 3000 and worstFrom(trail, 34, goal) < 2, '... the game snapping to the new spot: no runaway, on the spot again' .. (withHit and ' (hit given)' or ''))
end
-- the sky and then the ground: the game's spot goes 60 m away and comes back, the preview snapping onto it (the user's log, 19:12)
local sky = function(i) if i < 15 then return { x = 40, y = -20, z = 10 } elseif i < 25 then return { x = 6000, y = 3000, z = -9000 } else return { x = 90, y = 30, z = 10 } end end
for _, withHit in ipairs({ false, true }) do
    trail = simulate(0.70, 0.70, sky, 80, goal, nil, function(i) return i >= 24 and i < 40 and 'snap' or 'glide' end, withHit)
    check(trail.worstT < 20000 and worstFrom(trail, 36, goal) < 2, 'the game\'s spot far away and back, the preview snapping' .. (withHit and ' (hit given)' or '') ..
        ': no runaway (T at most ' .. string.format('%.0f', trail.worstT) .. '), on the spot again (' .. string.format('%.1f', worstFrom(trail, 36, goal)) .. ')')
end
-- the exact log of the failure: the preview 15 m above and snapping (T read 1425 up), a new spot 15 m below at once
trail = simulate(0.70, 0.70, still, 40, { x = 40, y = -20, z = -1500 }, nil, snap, true, { x = 40, y = -20, z = 1425 })
check(trail.worstT < 3000 and worstFrom(trail, 4, { x = 40, y = -20, z = -1500 }) < 1, 'a spot 15 m away from the preview at once: no runaway, on it in 4 frames')
-- noise of 1 cm a frame in the game's own spot and the glide
trail = simulate(0.70, 0.70, still, 120, goal, 1.0)
check(worstFrom(trail, 12, goal) < 6, 'noise of 1 cm a frame: within 6 cm (' .. string.format('%.1f', worstFrom(trail, 12, goal)) .. ')')
trail = simulate(0.70, 0.70, still, 120, goal, 1.0, nil, true)
check(worstFrom(trail, 12, goal) < 6, 'noise of 1 cm a frame, hit given: within 6 cm (' .. string.format('%.1f', worstFrom(trail, 12, goal)) .. ')')
-- the first frame: the preview is taken to be settled, so G is p - T
local m0 = S.newModel()
local g0 = S.watch(m0, { x = 100, y = 0, z = 0 }, { x = 30, y = 0, z = 0 })
check(near(g0.x, 70), 'first frame: the game\'s spot is the preview less the offset')
local gh = S.watch(S.newModel(), { x = 5000, y = 0, z = 0 }, { x = 30, y = 0, z = 0 }, { x = 100, y = 0, z = 0 })
check(near(gh.x, 100), 'first frame, the preview far from the camera\'s hit point (not settled): the hit point is the game\'s spot')
-- the real frames of the user's logs, fed as they were (open loop): at a still aim the game's spot comes out within a few cm of the
-- camera's hit point less its usual 14 cm, and the frames after the sky-to-ground jump (the log that ran away) are found to be snaps
do
    local rows = dofile('Portals/tests/replay_rows.lua')
    local m, worst, glides, n = S.newModel(), 0, 0, 0
    for i, r in ipairs(rows.still) do
        local g = S.watch(m, r.p, r.T, r.hit)
        if i > 4 then
            n = n + 1
            worst = math.max(worst, math.sqrt((g.x - r.hit.x + 9.5) ^ 2 + (g.y - r.hit.y + 10.8) ^ 2 + (g.z - r.hit.z) ^ 2))
            if m.regime == 'glide' then glides = glides + 1 end
        end
    end
    check(worst < 20, 'the logged still aim (28 frames, wild offsets): the game\'s spot within 20 cm of the hit point less its usual shift (' .. string.format('%.1f', worst) .. ')')
    check(glides >= n - 2, 'the logged still aim: found a glide in all but two frames (' .. glides .. ' of ' .. n .. ')')
    m = S.newModel()
    local snaps = 0
    for _, r in ipairs(rows.onset) do
        local g = S.watch(m, r.p, r.T, r.hit)
        if r.line >= 2652 and m.regime == 'snap' then snaps = snaps + 1 end
        check(math.abs(g.x) < 1e6 and math.abs(g.z) < 1e5, 'logged frame ' .. r.line .. ': the game\'s spot is a place, not a runaway')
    end
    check(snaps >= 3, 'the logged frames after the jump (they ran away before): found to be snaps (' .. snaps .. ' of 4)')
end
-- a second pass in the same game frame (the preview has not moved, the offset is another) changes nothing
local g1 = S.watch(m0, { x = 100, y = 0, z = 0 }, { x = 80, y = 0, z = 0 })
check(near(g1.x, 70) and near(m0.T.x, 30), 'a second pass in the same frame: the game\'s spot stays, nothing is recorded')
-- a position that is not a number is skipped, and nothing is steered from nothing
local nan = 0 / 0
local g2 = S.watch(m0, { x = nan, y = 0, z = 0 }, { x = 30, y = 0, z = 0 })
check(g2 and near(g2.x, 70) and near(m0.p.x, 100), 'a NaN preview position: skipped, the game\'s spot stays')
check(S.steer(S.newModel(), { x = nan, y = 0, z = 0 }, { x = 0, y = 0, z = 0 }, { x = 0, y = 0, z = 0 }) == nil, 'a NaN on the first frame: no offset')
-- the gate also wants the preview itself on the spot
local sp = { x = 0, y = 0, z = 0, yaw = 0 }
check(S.arrived(sp, { x = 0, y = 0, z = 0, yaw = 0 }) and not S.arrived(sp, { x = 0, y = 0, z = 9, yaw = 0 }), 'arrived: the preview on the spot')

print(string.format('Portals spots tests: %d checks passed%s', passed, failed > 0 and (', ' .. failed .. ' FAILED') or ''))
os.exit(failed == 0 and 0 or 1)
