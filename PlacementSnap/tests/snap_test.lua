-- Offline test of Scripts/snap.lua (pure Lua). Run from the repository root: lua5.4 PlacementSnap/tests/snap_test.lua
-- Numbers from the game (2026-11-28): the user's base grid is at yaw 170; the small storage container's model is
-- 155.4 x 155.16 cm and its placement box 150 x 150 cm; the preview glides 44 % of the way per frame.
local snap = dofile('PlacementSnap/Scripts/snap.lua')
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end
local function near(a, b, tol) return math.abs(a - b) < (tol or 0.01) end
local function angle(a, b) return math.abs(snap.diff(a, b)) < 0.01 end

-- angles
check(near(snap.diff(10, 350), 20) and near(snap.diff(350, 10), -20) and near(snap.diff(180, 0), -180), 'diff wraps')
check(angle(snap.roundYaw(33, 170), 35) and angle(snap.roundYaw(57, 170), 35) and angle(snap.roundYaw(58, 170), 80),
    'the nearest 45-degree step of the grid')
check(angle(snap.roundYaw(79.13, 170), 80) and angle(snap.roundYaw(20, 170), 35) and angle(snap.roundYaw(-145, 170), 215),
    'the game values seen in the base round as expected')
check(angle(snap.roundYaw(12.6, 170), 35) and angle(snap.roundYaw(12.4, 170), -10), 'the step changes half way (12.5)')

-- the player's own angle, followed through the mod's writes
local rot = { written = nil }
check(near(snap.follow(rot, 33), 33), 'nothing written yet: the game value is the intent')
rot.written = 35
check(near(snap.follow(rot, 80), 78), 'an Alt notch (+45 from the written 35) moves the intent by 45')
check(angle(snap.roundYaw(rot.intent, 170), 80), '... one step on')
rot.written = 80
check(near(snap.follow(rot, 50), 48) and angle(snap.roundYaw(rot.intent, 170), 35), 'turning 30 degrees left goes back one step')
rot.intent, rot.written = 355, 350
check(near(snap.follow(rot, 10), 15), 'the intent wraps past 360')

-- sizes
local w = snap.boxWidths(75, 75, 0)
check(near(w.x, 150) and near(w.y, 150), 'the chest placement box is 150 x 150')
w = snap.boxWidths(75, 40, 90)
check(near(w.x, 80) and near(w.y, 150), 'a box turned 90 degrees swaps its widths')
local s45 = math.sin(math.rad(45))
check(near(snap.quatYaw({ X = 0, Y = 0, Z = s45, W = s45 }), 90) and near(snap.quatYaw({ X = 0, Y = 0, Z = 0, W = 1 }), 0),
    'quaternion yaw')
local sp = snap.spacing({ x = 155.4, y = 155.16 }, { x = 150, y = 150 })
check(near(sp.x, 155.9) and near(sp.y, 155.66), 'chests: the model is wider than the box, so models sit flush')
local small = snap.spacing({ x = 120, y = 90 }, { x = 150, y = 150 })
check(near(small.x, 150.5) and near(small.y, 150.5), 'a model smaller than its box: spaced by the box, so the game accepts it')
check(snap.spacing(nil, { x = 150, y = 100 }).y == 100.5 and snap.spacing({ x = 80, y = 60 }, nil).x == 80.5
    and snap.spacing(nil, nil) == nil, 'either size may be unknown, not both')

-- spots beside an item
local spots = snap.spots({ x = 0, y = 0, z = 7, yaw = 90 }, { x = 100, y = 50 })
check(near(spots[1].x, 0) and near(spots[1].y, 100) and near(spots[2].y, -100) and near(spots[3].x, -50)
    and near(spots[4].x, 50) and spots[1].z == 7 and spots[3].yaw == 90, 'front, back and sides of an item turned 90 degrees')

-- choosing a spot
local A = { x = 0, y = 0, z = 0, yaw = 0 }
sp = { x = 155.9, y = 155.66 }
local R = 75 -- the default snap distance
local c = snap.choose({ x = 150, y = 10, z = 0 }, { A }, sp, R)
check(c and near(c.x, 155.9) and near(c.y, 0) and c.yaw == 0, 'aiming beside it picks that side')
c = snap.choose({ x = 0, y = 155.66 + 74, z = 0 }, { A }, sp, R)
check(c and near(c.y, 155.66), 'within the snap distance of a spot (74 of 75 cm): snapped')
check(snap.choose({ x = 0, y = 155.66 + 76, z = 0 }, { A }, sp, R) == nil, 'farther than the snap distance (76 cm): free')
check(snap.choose({ x = 0, y = 400, z = 0 }, { A }, sp, R) == nil, 'well beside the first one: free')
check(snap.choose({ x = 150, y = 10, z = 400 }, { A }, sp, R) == nil, 'aiming on another floor: free')
local B = { x = 155.9, y = 0, z = 0, yaw = 0 }
check(snap.choose({ x = 150, y = 10, z = 0 }, { A, B }, sp, R) == nil, 'a taken spot is not snapped to')
c = snap.choose({ x = 150, y = 100, z = 0 }, { A, B }, sp, R)
check(c and near(c.x, 155.9) and near(c.y, 155.66), '... the free spot beside B is')
local mid = { x = 155.9 / 2, y = 155.66 / 2 + 3, z = 0 } -- a little nearer to A's +Y spot than to its +X spot
c = snap.choose(mid, { A }, sp, 200)
check(c and near(c.x, 0) and near(c.y, 155.66), 'between two spots (with a long snap distance): the nearer')
c = snap.choose(mid, { A }, sp, 200, snap.spots(A, sp)[1])
check(c and near(c.x, 155.9) and near(c.y, 0), 'the current spot is kept until another is clearly nearer')
c = snap.choose({ x = 155.9 + 80, y = 0, z = 0 }, { A }, sp, R, snap.spots(A, sp)[1])
check(c and near(c.x, 155.9), 'the current spot holds 10 cm past the snap distance')

-- extra spacing per side, spots named by their item and side, refused spots
spots = snap.spots({ x = 0, y = 0, z = 0, yaw = 0 }, { x = 100, y = 50 }, { 10, 0, 5, 0 })
check(near(spots[1].x, 110) and near(spots[2].x, -100) and near(spots[3].y, 55) and near(spots[4].y, -50)
    and spots[3].side == 3 and spots[3].of.x == 0, 'extra spacing per side, and each spot knows its item and side')
check(snap.sameSpot(spots[1], snap.spots({ x = 0.5, y = 0, z = 0, yaw = 0 }, { x = 120, y = 50 })[1])
    and not snap.sameSpot(spots[1], spots[2]) and not snap.sameSpot(spots[1], nil), 'the same spot: same item, same side')
c = snap.choose({ x = 150, y = 10, z = 0 }, { A }, sp, R, nil, nil, { snap.spots(A, sp)[1] })
check(c == nil, 'a refused spot is skipped (the others are out of reach here)')
c = snap.choose({ x = 150, y = 10, z = 0 }, { A }, sp, R, nil, { 20, 0, 0, 0 }, nil)
check(c and near(c.x, 175.9) and c.side == 1, 'the chosen spot includes its side\'s extra')
c = snap.choose({ x = 155.9, y = 0, z = 0 }, { A }, sp, R, nil, { 90, 0, 0, 0 }, nil)
check(c and near(c.x, 245.9), 'a spot stepped out past the snap distance stays in reach: distance is to the plain spot')

-- finding the spacing the game accepts
local side = { extra = 0 }
check(snap.judge(side, nil, 200) == 'wait' and side.extra == 0, 'no verdict: wait')
check(snap.judge(side, false, 200) == 'step' and side.extra == 5, 'refused: one step out')
check(snap.judge(side, false, 200) == 'step' and side.extra == 10, '... and another')
check(snap.judge(side, true, 200) == 'ok' and side.confirmed and side.extra == 10, 'accepted: the side keeps its distance')
check(snap.judge(side, false, 200) == 'skip' and side.extra == 10, 'accepted once, refused elsewhere: that spot is skipped')
side = { extra = 0 }
local steps = 0
while snap.judge(side, false, 200) == 'step' do steps = steps + 1 end
check(steps == 10 and side.extra == 0 and side.start == nil, 'never accepted: up to a quarter of the spacing out, then back to 0')
side = { extra = 0 }
steps = 0
while snap.judge(side, false, 40) == 'step' do steps = steps + 1 end
check(steps == 6, 'small items may step at least 30 cm out')
side = { extra = 10, confirmed = true }
snap.abandon(side)
check(side.extra == 10, 'nothing being tried: abandon changes nothing')
side = { extra = 0 }
snap.judge(side, false, 200) snap.judge(side, false, 200)
snap.abandon(side)
check(side.extra == 0 and side.start == nil and not side.confirmed, 'stopped before the game answered: back to where it was')

-- steering against the game's glide: settles on the spot without a big overshoot, at any frame rate
for _, alpha in ipairs({ 0.25, 0.44, 0.6 }) do
    local T = { x = 0, y = 0, z = 0 }          -- the game's own spot (where the player aims)
    local S = { x = 100, y = 50, z = 0 }       -- the spot to snap to
    local O = { x = 0, y = 0, z = 0 }          -- the offset the mod writes
    local B = { x = 0, y = 0, z = 0 }          -- the preview
    local worst = 0
    for _ = 1, 60 do
        local d = snap.steer(B, S)
        O = { x = O.x + d.x, y = O.y + d.y, z = O.z + d.z }
        B = { x = B.x + alpha * (T.x + O.x - B.x), y = B.y + alpha * (T.y + O.y - B.y), z = B.z }
        worst = math.max(worst, B.x - S.x)
    end
    check(math.abs(B.x - S.x) < 0.05 and math.abs(B.y - S.y) < 0.05, 'settles on the spot (glide ' .. alpha .. ')')
    check(worst < 30, 'overshoots less than 30 cm of 100 (glide ' .. alpha .. ')')
end

-- ---- the building grid, with no neighbour ---------------------------------------------------------------------------
check(angle(snap.roundYaw(100, 170, 90), 80) and angle(snap.roundYaw(130, 170, 90), 170) and angle(snap.roundYaw(-30, 170, 90), -10),
    'the nearest 90-degree step of the grid')
check(angle(snap.roundYaw(33, 170, 45), 35) and angle(snap.roundYaw(33, 170), 35), 'the step is 45 degrees unless told')

-- the tile's frame: x along the grid's yaw, y a quarter turn left of it
local tile = { x = 1000, y = -300, yaw = 170 }
local q = snap.toTile(tile, { x = 1000 + 100 * math.cos(math.rad(170)), y = -300 + 100 * math.sin(math.rad(170)) })
check(near(q.x, 100) and near(q.y, 0), 'a point along the grid yaw is on the tile\'s x')
q = snap.toTile(tile, { x = 1000 - 40 * math.sin(math.rad(170)), y = -300 + 40 * math.cos(math.rad(170)) })
check(near(q.x, 0) and near(q.y, 40), 'a point a quarter turn left is on the tile\'s y')
local back = snap.fromTile(tile, { x = 123, y = -45 })
q = snap.toTile(tile, back)
check(near(q.x, 123) and near(q.y, -45), 'to the tile and back')

-- the nine points: a quarter of the tile for each corner, half for the sides, a quarter for the middle
local function z(x, y, prev) local i, j = snap.zone({ x = x, y = y }, 512, prev) return i .. ',' .. j end
check(z(0, 0) == '0,0' and z(100, -100) == '0,0' and z(127, 127) == '0,0', 'the middle: within 128 cm of it on both axes')
check(z(200, 0) == '1,0' and z(-200, 100) == '-1,0' and z(50, 250) == '0,1' and z(-120, -256) == '0,-1', 'the middles of the sides')
check(z(250, 250) == '1,1' and z(-250, 250) == '-1,1' and z(250, -250) == '1,-1' and z(-250, -250) == '-1,-1', 'the corners')
check(z(129, 129) == '1,1' and z(129, 127) == '1,0', 'the lines between points are at 128 cm')
-- a shaking aim on a line does not flicker: the point it was on is kept for 12 cm more
check(z(120, 0, { i = 1, j = 0 }) == '1,0' and z(100, 0, { i = 1, j = 0 }) == '0,0', 'leaving a point takes 12 cm past the line')
check(z(135, 0, { i = 0, j = 0 }) == '0,0' and z(141, 0, { i = 0, j = 0 }) == '1,0', 'entering one takes 12 cm past the line')
check(z(-200, 0, { i = 1, j = 0 }) == '-1,0', 'a jump across the tile is not held')

-- an item in all nine points, at every quarter turn, with its origin off its middle (the small chest's model: x -69..60,
-- y -128..2): its bounding box, found independently from its corners in the world, has its own point on the tile's
local size = 512
local chest = { x0 = -69.1, x1 = 60.2, y0 = -127.9, y1 = 1.6 }
local bigL = { x0 = -300, x1 = 900, y0 = -50, y1 = 450 } -- bigger than the tile (an L-shaped refinery's bounding box)
local function worldBox(spot, box)
    local r = math.rad(spot.yaw)
    local lo, hi = { x = math.huge, y = math.huge }, { x = -math.huge, y = -math.huge }
    for _, px in ipairs({ box.x0, box.x1 }) do
        for _, py in ipairs({ box.y0, box.y1 }) do
            local w = snap.toTile(tile, { x = spot.x + px * math.cos(r) - py * math.sin(r), y = spot.y + px * math.sin(r) + py * math.cos(r) })
            lo.x, lo.y, hi.x, hi.y = math.min(lo.x, w.x), math.min(lo.y, w.y), math.max(hi.x, w.x), math.max(hi.y, w.y)
        end
    end
    return lo, hi
end
for _, box in ipairs({ chest, bigL }) do
    for _, rel in ipairs({ 0, 90, 180, 270 }) do
        for i = -1, 1 do
            for j = -1, 1 do
                local yaw = (tile.yaw + rel) % 360
                local spot = snap.gridSpot(tile, i, j, box, yaw, size)
                local lo, hi = worldBox(spot, box)
                local function on(axis, k, a, b)
                    if k == 1 then return near(b, size / 2, 0.001) elseif k == -1 then return near(a, -size / 2, 0.001) end
                    return near((a + b) / 2, 0, 0.001)
                end
                check(on('x', i, lo.x, hi.x) and on('y', j, lo.y, hi.y) and angle(spot.yaw, yaw),
                    string.format('point %d,%d turned %d: the item\'s own point is on the tile\'s', i, j, rel))
            end
        end
    end
end
-- the middle of the item goes on the tile's middle at 45 degrees too (the middle of a rotated box is the box's middle)
for _, rel in ipairs({ 45, 135, 225, 315 }) do
    local spot = snap.gridSpot(tile, 0, 0, chest, (tile.yaw + rel) % 360, size)
    local r = math.rad(spot.yaw)
    local cx, cy = (chest.x0 + chest.x1) / 2, (chest.y0 + chest.y1) / 2
    local m = snap.toTile(tile, { x = spot.x + cx * math.cos(r) - cy * math.sin(r), y = spot.y + cx * math.sin(r) + cy * math.cos(r) })
    check(near(m.x, 0, 0.001) and near(m.y, 0, 0.001), 'the middle of the item on the middle of the tile at ' .. rel .. ' degrees')
end
-- a corner is the item's top and right sides on the tile's, and a smaller item is inside the tile, a bigger one past it
local spot = snap.gridSpot(tile, 1, 1, chest, tile.yaw, size)
local lo, hi = worldBox(spot, chest)
check(near(hi.x, 256, 0.001) and near(hi.y, 256, 0.001) and lo.x > -256 and lo.y > -256, 'a small item in the corner sits inside the tile')
spot = snap.gridSpot(tile, 1, 1, bigL, tile.yaw, size)
lo, hi = worldBox(spot, bigL)
check(near(hi.x, 256, 0.001) and lo.x < -256, 'a big item in the corner reaches past the tile on the far sides')
-- the offset is in the tile's frame
local a, b = snap.gridSpot(tile, 1, 1, chest, tile.yaw, size), snap.gridSpot(tile, 1, 1, chest, tile.yaw, size, { x = -20, y = -5 })
q = snap.toTile(tile, { x = b.x, y = b.y })
local q0 = snap.toTile(tile, { x = a.x, y = a.y })
check(near(q.x - q0.x, -20, 0.001) and near(q.y - q0.y, -5, 0.001), 'the search offset moves the item along the tile\'s axes')

-- the character's top and bottom: the tile axis the camera looks along
check(snap.forwardAxis(170, 170) == 'x' and snap.forwardAxis(260, 170) == 'y' and snap.forwardAxis(350, 170) == 'x' and snap.forwardAxis(80, 170) == 'y',
    'the camera looks along a tile axis')
check(snap.forwardAxis(215, 170, 'y') == 'y' and snap.forwardAxis(215, 170, 'x') == 'x', 'on the diagonal the last axis is kept')
check(snap.forwardAxis(222, 170, 'x') == 'y' and snap.forwardAxis(208, 170, 'y') == 'x', 'a few degrees past the diagonal changes it')

-- the names the player knows the points by
check(snap.pointName(1, 1, 170, 170) == 'top right' and snap.pointName(1, 0, 170, 170) == 'top' and snap.pointName(0, 1, 170, 170) == 'right',
    'looking along the tile\'s x: x is the top, y the right')
check(snap.pointName(-1, -1, 170, 170) == 'bottom left' and snap.pointName(0, -1, 170, 170) == 'left' and snap.pointName(0, 0, 170, 170) == 'middle',
    '... and the opposite points')
check(snap.pointName(1, 1, 260, 170) == 'top left' and snap.pointName(-1, 0, 260, 170) == 'right' and snap.pointName(0, 1, 260, 170) == 'top',
    'looking along y: y is the top, and x is on the left')
check(snap.pointName(1, 0, 350, 170) == 'bottom' and snap.pointName(1, 1, 350, 170) == 'bottom left', 'looking back along x: x is the bottom')

-- the search for a free spot: asked offsets, in order
local function run(i, j, first, isBlocked)
    local step, asked = snap.search(i, j, first), {}
    local kind, v = step()
    while kind == 'ask' do
        asked[#asked + 1] = string.format('%d,%d', v.x, v.y)
        kind, v = step(isBlocked(v))
    end
    return v, asked
end
local function same(off, x, y) return off and near(off.x, x) and near(off.y, y) end
local off, asked = run(1, 1, 'x', function() return false end)
check(same(off, 0, 0) and #asked == 1, 'a free spot: nothing moves')
-- a wall on the right side blocks until 15 cm in, one on the top until 10 cm in
off, asked = run(1, 1, 'x', function(o) return o.x > -15 or o.y > -10 end)
check(same(off, -15, -10), 'the corner steps in diagonally to 15 cm, then back up to the first free spot of each side')
check(table.concat(asked, ' ', 1, 5) == '0,0 -5,-5 -10,-10 -15,-15 -10,-15', 'it goes diagonally in 5 cm steps, then the first side step')
-- the first side comes back as far as it can, the other then finds what is left
local corner = function(o) return o.x > -20 and o.y > -20 end -- one obstacle in the corner itself
off = run(1, 1, 'y', corner)
check(same(off, -20, 0), 'top first (y): all the way back up, then right is blocked')
off = run(1, 1, 'x', corner)
check(same(off, 0, -20), 'right first (x): all the way back, then up is blocked')
off = run(-1, 1, 'y', function(o) return o.x < 20 and o.y > -20 end)
check(same(off, 0, -20) or same(off, 20, 0), 'the other corners are the same, mirrored')
off = run(-1, 1, 'y', function(o) return o.x < 20 and o.y > -20 end)
check(same(off, 20, 0), 'top-left, top first: back up to the edge, the left stays 20 cm in')
off = run(1, -1, 'x', function(o) return o.x > -20 and o.y < 20 end)
check(same(off, 0, 20), 'bottom-right, right first: back to the right edge, the bottom stays 20 cm in')
-- the step that is blocked is undone: the answer is never a blocked offset
local wall = function(o) return o.x > -17 end
off = run(1, 0, 'x', wall)
check(same(off, -20, 0), 'a side steps straight in and stops at the first free step (20 for a wall to 17)')
off = run(0, -1, 'x', function(o) return o.y < 12 end)
check(same(off, 0, 15), 'the bottom steps in along y')
off = run(0, 0, 'x', function() return false end)
check(same(off, 0, 0), 'the middle asks once')
-- nothing free within the cap: it gives up
off, asked = run(1, 1, 'x', function() return true end)
check(off == false and #asked == math.floor(256 / 5) + 1, 'blocked all the way: gives up after ' .. #asked .. ' offsets (256 cm)')
off = run(-1, 0, 'x', function() return true end)
check(off == false, 'a side gives up too')

-- a measured model that can be the item's model
local function rect(w, d, x, y) return { x0 = (x or 0) - w / 2, x1 = (x or 0) + w / 2, y0 = (y or 0) - d / 2, y1 = (y or 0) + d / 2 } end
local turbine = rect(180, 230)
check(snap.believable(rect(180, 230), turbine), 'a model of the placement box\'s size')
check(snap.believable(rect(304, 373), rect(296, 390)), 'a little bigger or smaller is fine (the Medium Storage Container)')
check(snap.believable(rect(963, 963), rect(760, 760)), 'a model bigger than its box (the Water Tower, 1.6 times the area)')
check(not snap.believable(rect(24, 24, 18, 118), turbine), 'the direction arrow alone, 24 x 24 cm, is not a wind turbine')
check(not snap.believable(rect(24, 24, 22, 185), rect(260, 300)), '... nor the spice refinery')
check(not snap.believable(rect(900, 900), turbine), 'a box many times the placement box is not believed')
check(snap.believable(rect(180, 230), nil), 'with no placement box known, a model of a sane size is believed')
check(not snap.believable(rect(0.5, 40), nil) and not snap.believable(rect(2500, 100), nil), '... and a sliver or 25 m is not')
check(snap.believable(rect(180, 115), turbine) and not snap.believable(rect(180, 55), turbine), 'a quarter of the area is the lowest believed')

print(passed .. ' checks passed')
