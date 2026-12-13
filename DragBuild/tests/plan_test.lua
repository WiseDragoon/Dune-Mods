-- Offline test of Scripts/plan.lua (pure Lua). Run from the repository root: lua5.4 DragBuild/tests/plan_test.lua
-- Numbers from the game (2026-12-02, DragBuild/research/feasibility.md §9-§12): the user's new Atreides foundation at
-- (247782.37, -176056.73, 8611.80), yaw 170; the cells around it as the game placed and measured them.
local P = dofile('DragBuild/Scripts/plan.lua')
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end
local function near(a, b, tol) return math.abs(a - b) < (tol or 0.05) end
local function at(p, x, y) return near(p.x, x) and near(p.y, y) end

-- the grid, with the game's own numbers
local start = { x = 247782.37, y = -176056.73, z = 8611.80 }
local g = P.grid(start, 170)
check(at(P.cellAt(g, 0, 0), start.x, start.y) and P.cellAt(g, 0, 0).z == start.z, 'cell (0, 0) is the start piece')
check(at(P.cellAt(g, 1, 0), 247278.15, -175967.82), 'one tile along the yaw: the cell behind the first wall (+A)')
check(at(P.cellAt(g, -1, 0), 248286.59, -176145.64), 'one tile back: where experiment 4 built its foundation (-A)')
check(at(P.cellAt(g, 0, 1), 247693.46, -176560.95), 'one tile along yaw + 90: the placeholder of experiment 2 (+B)')
check(at(P.cellAt(g, 0, -1), 247871.28, -175552.51), 'one tile the other way: the older foundation (-B)')
for _, yaw in ipairs({ 0, 90, 170, -10, 33.3 }) do
    local gy = P.grid({ x = 100, y = -200, z = 0 }, yaw)
    local ok = true
    for i = -9, 9 do
        for j = -9, 9 do
            local a, b = P.cellOf(gy, P.cellAt(gy, i, j))
            if a ~= i or b ~= j then ok = false end
        end
    end
    check(ok, 'cellOf inverts cellAt at yaw ' .. yaw)
end
local c = P.cellAt(g, 2, -3)
local i, j = P.cellOf(g, { x = c.x + 200 * g.ax, y = c.y + 200 * g.ay, z = 0 })
check(i == 2 and j == -3, 'a point 200 cm off a centre is still that cell')
i = P.cellOf(g, { x = c.x + 300 * g.ax, y = c.y + 300 * g.ay, z = 0 })
check(i == 3, 'past half a tile it is the next cell')

-- the camera ray on the drag plane
local hit = P.rayToPlane({ x = 0, y = 0, z = 1000 }, { x = math.sqrt(0.5), y = 0, z = -math.sqrt(0.5) }, 0, 5000)
check(hit and near(hit.x, 1000) and near(hit.y, 0) and hit.z == 0, 'looking down at 45 degrees meets the plane 10 m ahead')
check(P.rayToPlane({ x = 0, y = 0, z = 1000 }, { x = 1, y = 0, z = 0 }, 0, 5000) == nil, 'a level ray never meets it')
check(P.rayToPlane({ x = 0, y = 0, z = 1000 }, { x = 0.6, y = 0, z = 0.8 }, 0, 5000) == nil, 'looking up never meets it')
check(P.rayToPlane({ x = 0, y = 0, z = 1000 }, { x = 0.995, y = 0, z = -0.0998 }, 0, 5000) == nil,
    'a plane further than the reach is not used')

-- the rectangle and its build order
local function adjacentToEarlier(cells)
    local seen = {}
    for n, cell in ipairs(cells) do
        if n > 1 then
            local ok = false
            for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
                if seen[(cell.i + d[1]) .. ',' .. (cell.j + d[2])] then ok = true end
            end
            if not ok then return false end
        end
        seen[cell.i .. ',' .. cell.j] = true
    end
    return true
end
local allOk = true
for a = -12, 12 do
    for b = -12, 12 do
        local cells, ci, cj = P.rect(a, b, 10)
        local unique, count = {}, 0
        for _, cell in ipairs(cells) do
            if not unique[cell.i .. ',' .. cell.j] then count = count + 1 end
            unique[cell.i .. ',' .. cell.j] = true
        end
        local want = (math.abs(ci) + 1) * (math.abs(cj) + 1)
        if not (cells[1].i == 0 and cells[1].j == 0 and count == #cells and #cells == want and adjacentToEarlier(cells)
            and math.abs(ci) <= 9 and math.abs(cj) <= 9) then
            allOk = false
        end
    end
end
check(allOk, 'every rectangle up to 13 x 13 asked: clamped to 10 x 10, starts at the start, no repeats, each cell next to an earlier one')
local cells, ci, cj = P.rect(12, -2, 10)
check(ci == 9 and cj == -2 and #cells == 30, 'a corner past the span is clamped to 9 tiles out')
cells = P.rect(0, 0, 10)
check(#cells == 1, 'release on the start cell: only the start')
cells = P.rect(3, 0, 10)
check(#cells == 4 and cells[2].i == 1 and cells[4].i == 3, 'a line is built from the start outward')

-- walls (the capture of 2026-12-02 23:21: walls at yaw 80, a wall on top, a half wall and a door along the same line)
local W1 = { x = 252829.26, y = -176971.80, z = 9558.91 }
local w, h = P.steps(-264, 264, 385)
check(w == 512 and h == 384, 'a wall (528 x 385) steps 512 along and 384 up')
w, h = P.steps(-264, 264, 193)
check(w == 512 and h == 192, 'a half wall steps 192 up')
w, h = P.steps(-520, 520, 385)
check(w == 1024 and h == 384, 'a wide door (1040) steps two tiles along')
w, h = P.steps(-270, 270, 386)
check(w == 512 and h == 384, 'a foundation (540 x 386) steps one tile and 384 up')
local wg = P.wallGrid(W1, 80, 512, 384)
local i2, j2 = P.cellOf(wg, { x = 252740.36, y = -177476.01, z = 9558.91 })
check(i2 == -1 and j2 == 0, 'the second wall is one step along')
local i3, j3 = P.cellOf(wg, { x = 252829.26, y = -176971.80, z = 9942.91 })
check(i3 == 0 and j3 == 1, 'the wall on top is one step up')
check(P.cellOf(wg, { x = 252562.55, y = -178484.47, z = 9558.91 }) == -3, 'the half wall is three steps along')
check(P.cellOf(wg, { x = 252384.72, y = -179492.91, z = 9558.91 }) == -5, 'the door is five steps along')
local c = P.cellAt(wg, -1, 1)
check(at(c, 252740.36, -177476.01) and near(c.z, 9942.91), 'cellAt walks along and up')
local _, ja = P.cellOf(wg, { x = W1.x, y = W1.y, z = W1.z + 500 }, true)
local _, jp = P.cellOf(wg, { x = W1.x, y = W1.y, z = W1.z + 500 })
check(ja == 1 and jp == 1, 'aiming 5 m up is in the second row')
_, ja = P.cellOf(wg, { x = W1.x, y = W1.y, z = W1.z + 300 }, true)
check(ja == 0, 'aiming 3 m up is still the first wall (the nearest pivot would say the second)')
-- the wall's plane: a camera 10 m in front of the wall, looking at a point 2 walls along and 1.5 walls up
local front = { x = W1.x + 1000 * wg.bx, y = W1.y + 1000 * wg.by, z = W1.z + 170 }
local target = { x = W1.x + 1024 * wg.ax, y = W1.y + 1024 * wg.ay, z = W1.z + 576 }
local d = { x = target.x - front.x, y = target.y - front.y, z = target.z - front.z }
local len = math.sqrt(d.x ^ 2 + d.y ^ 2 + d.z ^ 2)
local hitW = P.rayToWall(front, { x = d.x / len, y = d.y / len, z = d.z / len }, wg, 6000)
check(hitW and near(hitW.x, target.x) and near(hitW.y, target.y) and near(hitW.z, target.z), 'the aim meets the wall plane')
local wi, wj = P.cellOf(wg, hitW, true)
check(wi == 2 and wj == 1, 'that is cell (2, 1)')
check(P.rayToWall(front, { x = wg.ax, y = wg.ay, z = 0 }, wg, 6000) == nil, 'looking along the wall never meets it')
local cells2 = P.rect(2, -3, 10, 0)
check(#cells2 == 3, 'walls are not dragged below the start (j clamped to 0)')
cells2 = P.rect(3, 2, 10, 0, 0)
check(#cells2 == 4, 'a railing (j kept at 0) is a line')

-- pillars: the height on a pillar's vertical line the aim passes closest to (live: stacks 384 apart, 2026-12-03)
local cg = P.wallGrid({ x = 252368, y = -192705, z = 9960 }, 80, 124, 384)
for _, side in ipairs({ { 1, 0 }, { 0, 1 }, { -0.6, -0.8 } }) do
    local eye = { x = cg.x + 1200 * side[1], y = cg.y + 1200 * side[2], z = 9960 + 170 }
    local aim = { x = cg.x + 40, y = cg.y - 30, z = 9960 + 3 * 384 + 100 } -- a little beside the axis, the 4th storey
    local dv = { x = aim.x - eye.x, y = aim.y - eye.y, z = aim.z - eye.z }
    local l = math.sqrt(dv.x ^ 2 + dv.y ^ 2 + dv.z ^ 2)
    local hc = P.rayToColumn(eye, { x = dv.x / l, y = dv.y / l, z = dv.z / l }, cg, 6000)
    local ci, cj
    if hc then ci, cj = P.cellOf(cg, hc, true) end
    check(hc and near(hc.x, cg.x) and near(hc.y, cg.y) and ci == 0 and cj == 3,
        string.format('a pillar seen from (%g, %g): the 4th storey (j %s)', side[1], side[2], tostring(cj)))
end
check(P.rayToColumn({ x = cg.x + 500, y = cg.y, z = 9000 }, { x = 0, y = 0, z = 1 }, cg, 6000) == nil, 'looking straight up: no height')
check(P.rayToColumn({ x = cg.x + 500, y = cg.y, z = 9000 }, { x = 1, y = 0, z = 0 }, cg, 6000) == nil, 'looking away: no height')
local below = P.rayToColumn({ x = cg.x + 1000, y = cg.y, z = 9960 }, { x = -0.8, y = 0, z = -0.6 }, cg, 6000)
check(below and select(2, P.cellOf(cg, below, true)) == -2, 'looking down past its foot: below it (j -2)')

-- settings (mod.ini): parsed, checked and clamped; the shipped file says exactly the defaults
local Settings = dofile('DragBuild/Scripts/settings.lua')
local d0 = Settings.parse({})
for k, v in pairs(Settings.DEFAULTS) do check(d0[k] == v, 'no mod.ini: ' .. k .. ' is its default') end
local shipped = Settings.parse(Settings.read('DragBuild/mod.ini'))
for k, v in pairs(Settings.DEFAULTS) do check(shipped[k] == v, 'the shipped mod.ini: ' .. k .. ' = ' .. tostring(shipped[k])) end
do -- every setting's "; @default" is its value line
    local f = assert(io.open('DragBuild/mod.ini'))
    local pending, n = nil, 0
    for line in f:lines() do
        local d = line:match('^; @default (.+)$')
        if d then pending = d end
        local k, v = line:match('^(%w+)=(.*)$')
        if k then
            check(pending == v, k .. ': @default ' .. tostring(pending) .. ' matches its value ' .. v)
            pending, n = nil, n + 1
        end
    end
    f:close()
    check(n == 8, 'mod.ini has the 8 settings (' .. n .. ')')
end
local c = Settings.parse({ OneClick = 'off', Dragging = 'FALSE', DragHoldMs = '5', VerticalFoundations = 'no',
    FlyKey = ' F9 ', FastKey = 'None', FlySpeed = '999', FastFlySpeed = 'fast' })
check(c.oneClick == false and c.dragging == false and c.vertical == false, 'off, FALSE and no turn switches off')
check(c.holdMs == 100 and c.flySpeed == 60, 'numbers out of range are clamped (100 ms, 60 m/s)')
check(c.flyKey == 'F9' and c.fastKey == 'LeftShift' and c.fastSpeed == 30, 'a key is trimmed; None or nonsense is the default')
check(Settings.parse({ DragHoldMs = '333.6' }).holdMs == 334, 'a fraction rounds')
check(Settings.parse({ OneClick = 'maybe' }).oneClick == true, 'an unreadable switch keeps its default')
check(Settings.keyText('SpaceBar') == 'Space' and Settings.keyText('LeftControl') == 'Left Ctrl'
    and Settings.keyText('LeftShift') == 'Left Shift' and Settings.keyText('F7') == 'F7', 'keys read as players say them')

-- resources (the user's world: 18 Plastone per Atreides foundation, 25,621 in the base)
check(P.affordable({ Plastone = 18 }, { Plastone = 25621 }) == 1423, 'Plastone pays for 1423 foundations')
check(P.affordable({ Plastone = 18 }, { Plastone = 17 }) == 0, 'not even one')
check(P.affordable({ Plastone = 18, Stone = 4 }, { Plastone = 100, Stone = 9 }) == 2, 'the scarcest item decides')
check(P.affordable({ Plastone = 18 }, { Stone = 9 }) == nil, 'an unknown amount means no known limit')
check(P.affordable({ Plastone = 0 }, {}) == nil and P.affordable({}, {}) == nil, 'nothing to pay: no limit')
-- the world's cost multiplier (0.2 on the user's world since 2026-12-03; the game's float reads 0.20000000298023)
local fifth = 0.20000000298023
check(P.cost({ Plastone = 18 }, fifth).Plastone == 4, 'a fifth of 18 Plastone is charged as 4 (rounded up)')
check(P.cost({ CobaltBar = 220 }, fifth).CobaltBar == 44, 'float noise is not rounded up (220 x 0.2 = 44, the build menu\'s)')
check(P.cost({ Stone = 1 }, fifth).Stone == 1, 'never free')
check(P.cost({ Plastone = 18 }, nil).Plastone == 18 and P.cost({ Plastone = 18 }, -1).Plastone == 18,
    'no multiplier read (or a bad one): the table\'s cost')
check(next(P.cost({ Plastone = 18, Stone = 4 }, 0)) == nil, 'multiplier 0 (free building): nothing is charged')
check(P.affordable(P.cost({ Plastone = 18 }, 0), {}) == nil and P.affordable(P.cost({ Plastone = 18 }, 0), { Plastone = 0 }) == nil,
    'free building: no materials needed, so no limit even with none')
check(P.affordable(P.cost({ Plastone = 18 }, fifth), { Plastone = 400 }) == 100,
    '400 Plastone pays for 100 foundations at a fifth of the cost (not 22)')

-- planning
local build, skipped = P.plan(P.rect(3, 2, 10), function(cell)
    if cell.i == 0 and cell.j == 0 then return 'start' end
    if cell.i == 2 and cell.j == 1 then return 'occupied' end
    if cell.i == 3 then return 'claim' end
end, nil)
check(#build == 7 and skipped.start == 1 and skipped.occupied == 1 and skipped.claim == 3,
    'skip reasons are counted (4 x 3 cells: 12 - 1 start - 1 built - 3 outside = 7)')
build, skipped = P.plan(P.rect(3, 2, 10), function(cell) if cell.i == 0 and cell.j == 0 then return 'start' end end, 5)
check(#build == 5 and skipped.resources == 6, 'only what the materials pay for is kept, the nearest first')
check(build[1].i + build[1].j == 1, '... starting next to the start piece')
check(P.describe({ start = 1, occupied = 2, claim = 1, range = 0, resources = 3 }) ==
    '2 already built, 1 outside your claim, 3 not enough materials', 'the summary words')
check(P.describe({}) == '', 'nothing skipped: an empty summary')

print(passed .. ' checks passed')
