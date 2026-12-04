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

print(passed .. ' checks passed')
