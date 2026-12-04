-- Elevator geometry. No UE4SS calls, so tests/floors_test.lua can run it anywhere (lua5.4).
--
-- A stop is a placed console or platform: { x, y, z = world location (cm), yaw = degrees }. A column is every stop
-- within `radius` (sideways) of a point, grouped into floors: a stop less than `gap` above the lowest stop of a floor
-- belongs to that floor. Floors are listed bottom to top and numbered from 1.
local M = {}

local function side2(a, b)
    local dx, dy = a.x - b.x, a.y - b.y
    return dx * dx + dy * dy
end

-- (dx, dy) turned by -yaw degrees: from world axes into the axes of something turned by yaw.
local function unturn(dx, dy, yaw)
    local r = math.rad(yaw)
    local c, s = math.cos(r), math.sin(r)
    return dx * c + dy * s, -dx * s + dy * c
end

-- The stop nearest to point p, at most maxDist away (3D), or nil.
function M.nearest(stops, p, maxDist)
    local best, bestD = nil, maxDist * maxDist
    for _, s in ipairs(stops) do
        local dz = s.z - p.z
        local d = side2(s, p) + dz * dz
        if d <= bestD then best, bestD = s, d end
    end
    return best
end

-- The floors around center, bottom to top: { z = lowest stop's z, stops = {...} } each.
function M.column(stops, center, radius, gap)
    local near = {}
    for _, s in ipairs(stops) do
        if side2(s, center) <= radius * radius then near[#near + 1] = s end
    end
    table.sort(near, function(a, b) return a.z < b.z end)
    local list = {}
    for _, s in ipairs(near) do
        local f = list[#list]
        if f == nil or s.z - f.z >= gap then
            f = { z = s.z, stops = {} }
            list[#list + 1] = f
        end
        f.stops[#f.stops + 1] = s
    end
    return list
end

-- The floors of origin's column and the number of origin's floor. origin must be one of stops.
function M.floors(stops, origin, radius, gap)
    local list = M.column(stops, origin, radius, gap)
    for i, f in ipairs(list) do
        for _, s in ipairs(f.stops) do
            if s == origin then return list, i end
        end
    end
    return list, nil
end

-- The number of the floor whose z is closest to z, or nil when there are no floors.
function M.levelAt(list, z)
    local best, bestD = nil, math.huge
    for i, f in ipairs(list) do
        local d = math.abs(f.z - z)
        if d < bestD then best, bestD = i, d end
    end
    return best
end

-- Where to teleport from origin: the floor above (dir = 1) or below (dir = -1), and on it the stop closest sideways
-- to origin. Returns stop, its floor number, the floor count, origin's floor number. stop is nil at the top or bottom.
function M.target(stops, origin, dir, radius, gap)
    local list, at = M.floors(stops, origin, radius, gap)
    if at == nil then return nil, nil, #list, nil end
    local f = list[at + dir]
    if f == nil then return nil, nil, #list, at end
    local best, bestD = nil, math.huge
    for _, s in ipairs(f.stops) do
        local d = side2(s, origin)
        if d < bestD then best, bestD = s, d end
    end
    return best, at + dir, #list, at
end

-- The player's new location and yaw: the same place and facing relative to `to` as they had relative to `from`.
-- Stacked consoles facing the same way move the player straight up or down.
function M.relocate(p, yaw, from, to)
    local turn = (to.yaw or 0) - (from.yaw or 0)
    local r = math.rad(turn)
    local c, s = math.cos(r), math.sin(r)
    local ox, oy = p.x - from.x, p.y - from.y
    return { x = to.x + ox * c - oy * s, y = to.y + ox * s + oy * c, z = to.z + (p.z - from.z) }, yaw + turn, turn
end

-- The centre of the building-grid cell that contains p. Dune buildings place pieces on squares of `step` cm (512)
-- centred on multiples of step from the building actor's origin, along its axes (turned by yaw degrees).
function M.snap(p, origin, yaw, step)
    local lx, ly = unturn(p.x - origin.x, p.y - origin.y, yaw)
    local gx, gy = math.floor(lx / step + 0.5) * step, math.floor(ly / step + 0.5) * step
    local r = math.rad(yaw)
    local c, s = math.cos(r), math.sin(r)
    return { x = origin.x + gx * c - gy * s, y = origin.y + gx * s + gy * c }
end

-- Where a console goes in a grid cell: of the cell's 8 mounting spots (the middle of each edge, each corner), the one
-- nearest to p. Spots are set in from the edge so the console stays inside the cell: the CHOAM console is 53 x 90 cm
-- (mesh bounds), so its centre goes 42 cm in from an edge, or 61 cm in from both edges of a corner. center = the
-- cell's middle, gridYaw = the building's yaw, half = half a cell (256). Returns { x, y } and which spot it is: i, the
-- spot's direction from the middle in 45-degree steps from the grid's X (even: the middle of a side, odd: a corner).
-- EDGE_IN: an edge spot's distance in from its edge. CORNER_IN: a corner spot's distance in from both sides; the
-- Corner spot inset setting (main.lua) sets it. 110 clears corner columns up to 80 cm into the cell (most sets) at
-- any console angle; Observer columns reach 112 to 220 cm and need about 160.
M.EDGE_IN, M.CORNER_IN = 42, 110
function M.mount(p, center, gridYaw, half)
    local best, bestI, bestD = nil, nil, math.huge
    for i = 0, 7 do
        local d = (i % 2 == 0) and (half - M.EDGE_IN) or (half - M.CORNER_IN) * math.sqrt(2)
        local r = math.rad(gridYaw + i * 45)
        local x, y = center.x + d * math.cos(r), center.y + d * math.sin(r)
        local dd = (x - p.x) ^ 2 + (y - p.y) ^ 2
        if dd < bestD then best, bestI, bestD = { x = x, y = y }, i, dd end
    end
    return best, bestI
end

-- A yaw (degrees) turned to the nearest 45-degree step of a building's grid, so 0/90/180/270 line up with its walls.
function M.roundYaw(yaw, gridYaw)
    return (gridYaw + math.floor((yaw - gridYaw) / 45 + 0.5) * 45) % 360
end

-- Where a piece's console stands, for a piece at p (as placed, turned to yaw) on a building's grid frame
-- ({ x, y, yaw } of the building actor; step = the grid cell, half = half a cell): at the nearest of its cell's 8 spots,
-- for a call console and a platform alike (a car is then placed around the platform's console, M.fit and
-- M.consoleRule). The angle is yaw rounded to 45 degrees of the grid. Returns { x, y, yaw }. The scan places the
-- consoles of placed pieces with it, and the build preview shows them there before they are built (preview.lua).
function M.consoleSpot(p, yaw, frame, step, half)
    local spot = M.mount(p, M.snap(p, frame, frame.yaw, step), frame.yaw, half)
    return { x = spot.x, y = spot.y, yaw = M.roundYaw(yaw, frame.yaw) }
end

-- The next stop from height z, going up (dir = 1) or down (dir = -1): the index into heights (the car's height at
-- each floor, bottom to top) of the nearest one more than 1 cm past z, or nil. Works from any height, also from a floor
-- that is no longer a stop (its console was removed while the car stood there).
function M.step(heights, z, dir)
    if dir > 0 then
        for i = 1, #heights do if heights[i] > z + 1 then return i end end
    else
        for i = #heights, 1, -1 do if heights[i] < z - 1 then return i end end
    end
    return nil
end

-- ---- cars of any size --------------------------------------------------------------------------------------------
-- A car's place is a block of a x b grid cells, a along its building's X and b along its Y, from cell (i0, j0):
-- { i0, j0, a, b }. Cell (i, j) of a grid frame ({ x, y, yaw } of a building) is centred on the frame's origin plus
-- (i, j) cells along its axes. A car's size is w x l cells, w <= l (3x5: w = 3).

-- The grid cell (i, j) that p is in.
function M.cellOf(p, frame, step)
    local lx, ly = unturn(p.x - frame.x, p.y - frame.y, frame.yaw)
    return math.floor(lx / step + 0.5), math.floor(ly / step + 0.5)
end

-- The world point at grid coordinates (u, v), in cells (cell middles at whole numbers).
function M.gridPoint(u, v, frame, step)
    local r = math.rad(frame.yaw)
    local c, s = math.cos(r), math.sin(r)
    local gx, gy = u * step, v * step
    return { x = frame.x + gx * c - gy * s, y = frame.y + gx * s + gy * c }
end

-- A block's middle, and its cells' middles (its tiles; the first is cell (i0, j0)).
function M.blockMiddle(block, frame, step)
    return M.gridPoint(block.i0 + (block.a - 1) / 2, block.j0 + (block.b - 1) / 2, frame, step)
end
function M.tiles(block, frame, step)
    local list = {}
    for i = block.i0, block.i0 + block.a - 1 do
        for j = block.j0, block.j0 + block.b - 1 do list[#list + 1] = M.gridPoint(i, j, frame, step) end
    end
    return list
end

-- The 8 directions in 45-degree steps from a grid's X (M.mount's spots, M.facing). UE turns yaw clockwise seen from
-- above, so one step up is 45 degrees clockwise.
local DIRS = { [0] = { 1, 0 }, { 1, 1 }, { 0, 1 }, { -1, 1 }, { -1, 0 }, { -1, -1 }, { 0, -1 }, { 1, -1 } }

-- The way a console turned to yaw faces on a grid turned to gridYaw: a direction 0 to 7 (DIRS). Its panel is its
-- model's +Y side: the user's car consoles face their cars with it (2026-12-02).
function M.facing(yaw, gridYaw)
    return math.floor(((yaw - gridYaw + 90) % 360) / 45 + 0.5) % 8
end

-- Every place of a w x l car that includes cell (ci, cj): a long car both ways round.
function M.places(ci, cj, w, l)
    local list = {}
    for _, ab in ipairs(w == l and { { w, l } } or { { w, l }, { l, w } }) do
        local a, b = ab[1], ab[2]
        for i0 = ci - a + 1, ci do
            for j0 = cj - b + 1, cj do list[#list + 1] = { i0 = i0, j0 = j0, a = a, b = b } end
        end
    end
    return list
end

local function key(i, j) return i .. ',' .. j end

-- The shaft a car fits, among its places (M.places), from the building pieces around it (game.lua's shaftPieces), by
-- grid key: above['i,j'], a piece in the middle of cell (i, j) on the floors above the platform's (a floor, stairs);
-- at the platform's level, sides['xi,j'] on the side between cells (i, j) and (i+1, j) and sides['yi,j'] between
-- (i, j) and (i, j+1) (walls, railings, windows, doors), and points['i,j'] on the corner between (i, j) and
-- (i+1, j+1) (pillars).
-- - A place is out with a piece above one of its cells or one at its level inside it: the car would hit it.
-- - A side of a place is closed when at least half of it is (a floor above the cell beyond it, or a wall on it), or
--   when pillars stand at both its ends. A shaft is closed on at least 3 of its 4 sides: an opening cut in the floors
--   above, or a frame at its level (the 4th side may stay open to drive in). Only one wall or floor edge beside it is
--   not a shaft: on the user's rooftop (2026-12-02) a 3x3 car went beside the walls of a raised section, the opposite
--   of the way its console faced.
-- Of the shafts, the one with the most pieces around it, if it has more than any other. Nil when the building shows
-- none.
function M.fit(places, pieces)
    local above, sides, points = pieces.above or {}, pieces.sides or {}, pieces.points or {}
    local best, bestScore, tied = nil, -1, false
    for _, p in ipairs(places) do
        local i0, j0, i1, j1 = p.i0, p.j0, p.i0 + p.a - 1, p.j0 + p.b - 1
        local out = false
        for i = i0, i1 do
            for j = j0, j1 do
                if above[key(i, j)] or (i < i1 and sides['x' .. key(i, j)]) or (j < j1 and sides['y' .. key(i, j)])
                    or (i < i1 and j < j1 and points[key(i, j)]) then
                    out = true
                end
            end
        end
        if not out then
            local score, closedSides = 0, 0
            -- one side: its cells beyond (bi, bj), the wall key of each segment, and the pillar keys at its two ends
            local function side(n, beyond, wall, endA, endB)
                local shut = 0
                for k = 0, n - 1 do
                    local bi, bj = beyond(k)
                    if above[key(bi, bj)] or sides[wall(k)] then shut = shut + 1 end
                end
                local pillars = (points[endA] and 1 or 0) + (points[endB] and 1 or 0)
                score = score + shut + pillars
                if shut * 2 >= n or pillars == 2 then closedSides = closedSides + 1 end
            end
            local a, b = p.a, p.b
            side(b, function(k) return i0 - 1, j0 + k end, function(k) return 'x' .. key(i0 - 1, j0 + k) end,
                key(i0 - 1, j0 - 1), key(i0 - 1, j1))                                              -- the -X side
            side(b, function(k) return i1 + 1, j0 + k end, function(k) return 'x' .. key(i1, j0 + k) end,
                key(i1, j0 - 1), key(i1, j1))                                                      -- the +X side
            side(a, function(k) return i0 + k, j0 - 1 end, function(k) return 'y' .. key(i0 + k, j0 - 1) end,
                key(i0 - 1, j0 - 1), key(i1, j0 - 1))                                              -- the -Y side
            side(a, function(k) return i0 + k, j1 + 1 end, function(k) return 'y' .. key(i0 + k, j1) end,
                key(i0 - 1, j1), key(i1, j1))                                                      -- the +Y side
            for i = i0, i1 - 1 do score = score + (points[key(i, j0 - 1)] and 1 or 0) + (points[key(i, j1)] and 1 or 0) end
            for j = j0, j1 - 1 do score = score + (points[key(i0 - 1, j)] and 1 or 0) + (points[key(i1, j)] and 1 or 0) end
            if closedSides >= 3 then
                if score > bestScore then
                    best, bestScore, tied = p, score, false
                elseif score == bestScore then
                    tied = true
                end
            end
        end
    end
    if best and not tied then return best end
    return nil
end

-- The place of a w x l car when its building shows no shaft (the user's rules and drawing, 2026-12-02). The console
-- stays as built, and its cell (ci, cj) is one of the car's; the car spreads from that cell the way the console faces
-- (facing: M.facing):
-- - At a corner of its cell (spot 1, 3, 5 or 7: M.mount's index), its cell is a corner cell of the car. Facing
--   diagonally, the car spreads both ways it faces; facing straight, that way and, across, away from the console's
--   corner. A long car runs lengthwise the way the console faces; facing diagonally, the way 45 degrees to its right.
-- - At a side of its cell (0, 2, 4, 6), its cell is the middle cell of a short side of the car, which runs lengthwise
--   the way the console faces; facing diagonally, along the axis across the side it stands at. A side of even length
--   (a 2x2's) has no middle cell: the console's cell and the one on its right, looking the way the car runs.
-- The console may so stand inside the car, at the far side or corner of its cell facing in (the drawing's 3rd and 5th
-- squares): 0.12.0 spread the car away from the console's spot instead, the wrong way for those.
function M.consoleRule(ci, cj, w, l, spot, facing)
    local fx, fy = DIRS[facing][1], DIRS[facing][2]
    local sx, sy = DIRS[spot][1], DIRS[spot][2]
    if sx ~= 0 and sy ~= 0 then
        local ex, ey = fx ~= 0 and fx or -sx, fy ~= 0 and fy or -sy
        local f = facing % 2 == 1 and (facing + 1) % 8 or facing
        local a, b = w, l
        if DIRS[f][1] ~= 0 then a, b = l, w end
        return { i0 = ex > 0 and ci or ci - a + 1, j0 = ey > 0 and cj or cj - b + 1, a = a, b = b }
    end
    local dx, dy = fx, fy -- the way the car runs
    if dx ~= 0 and dy ~= 0 then
        if sx ~= 0 then dy = 0 else dx = 0 end
    end
    local rightX, rightY = -dy, dx -- right of that (+Y is right of +X)
    local function first(c, n, right) -- the first of n cells along a side with c in the middle
        if n % 2 == 1 then return c - (n - 1) // 2 end
        return right > 0 and c - (n // 2 - 1) or c - n // 2
    end
    if dx ~= 0 then return { i0 = dx > 0 and ci or ci - l + 1, j0 = first(cj, w, rightY), a = l, b = w } end
    return { i0 = first(ci, w, rightX), j0 = dy > 0 and cj or cj - l + 1, a = w, b = l }
end

-- How far p ({ x, y }) is beside a rectangle (0 inside): its middle `center`, turned by yaw degrees, half sizes hx
-- along its X and hy along its Y (a car: its riders, its shaft's call consoles).
function M.rectDistance(p, center, yaw, hx, hy)
    local lx, ly = unturn(p.x - center.x, p.y - center.y, yaw)
    local dx, dy = math.max(0, math.abs(lx) - hx), math.max(0, math.abs(ly) - hy)
    return math.sqrt(dx * dx + dy * dy)
end
function M.inRect(p, center, yaw, hx, hy) return M.rectDistance(p, center, yaw, hx, hy) == 0 end

-- 1st, 2nd, 3rd, 4th ... 11th, 12th, 13th ... 21st.
function M.ordinal(n)
    local tens = n % 100
    if tens >= 11 and tens <= 13 then return n .. 'th' end
    local last = n % 10
    return n .. ((last == 1 and 'st') or (last == 2 and 'nd') or (last == 3 and 'rd') or 'th')
end

-- The automatic name of floor i (counted from the bottom) of an elevator whose platform stands on floor `home`:
-- "Base", then "1st Floor", "2nd Floor"... above it and "Basement 1", "Basement 2"... below it. Without an elevator
-- (home = nil, teleporting consoles): "Floor i".
function M.floorName(i, home)
    if home == nil then return 'Floor ' .. i end
    if i == home then return 'Base' end
    if i > home then return M.ordinal(i - home) .. ' Floor' end
    return 'Basement ' .. (home - i)
end

-- Smooth start and stop: 0..1 -> 0..1.
function M.ease(t)
    if t <= 0 then return 0 end
    if t >= 1 then return 1 end
    return t * t * (3 - 2 * t)
end

return M
