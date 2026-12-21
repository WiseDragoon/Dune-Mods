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

-- How far beside a car's edge, or from a console's spot in its column, a call console, door or hatch may stand and still belong to
-- the shaft: `tiles` building cells and a little slack. (The old Shaft radius setting, 800 cm from a 1x1 car's middle, was one cell
-- and this slack beside its edge.)
M.SHAFT_SLACK = 32
function M.shaftReach(tiles, step) return tiles * step + M.SHAFT_SLACK end

-- The ShaftTiles an old Shaft radius setting (cm from a 1x1 car's middle) comes to: the whole cells its reach beside the car's edge
-- holds, at least 1 (800 -> 1, 1500 -> 2, 3000 -> 5).
function M.shaftTiles(radiusCm, step) return math.max(1, math.floor((radiusCm - step / 2) / step + 0.5)) end

-- The floors around center, bottom to top: { z = lowest stop's z, stops = {...} } each. A stop is around center when it is within
-- `radius` sideways, measured as a square along center's building grid (center.grid, its yaw; the world has no circles): both
-- its distances along the grid's two axes are within radius. math.huge: every stop.
function M.column(stops, center, radius, gap)
    local near = {}
    for _, s in ipairs(stops) do
        local u, v = unturn(s.x - center.x, s.y - center.y, center.grid or 0)
        if math.max(math.abs(u), math.abs(v)) <= radius then near[#near + 1] = s end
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

-- ---- triangle cars ------------------------------------------------------------------------------------------------
-- The game's triangle floors are equilateral, `side` cm a side (512, the building grid's cell). A triangle is { x, y,
-- yaw }: its centre (the middle of the three corners; every game triangle floor has its pivot there, measured on 16
-- meshes) and the way it is turned. Its apex points to the model's -Y, so turned by yaw it points at the world
-- direction yaw - 90 degrees. Its edges are numbered 0 (the base, opposite the apex, outward normal +Y) and 1, 2, each
-- 120 degrees further round. Checked on the user's base (2026-12-09): the triangle across an edge has its centre one
-- 2 x inradius (295.6 cm) away along the edge's normal, turned 180 degrees, and 128 of 128 neighbours matched to 0.01 cm.
local SQ3 = math.sqrt(3)
local EDGE_N = { { 0, 1 }, { -SQ3 / 2, -0.5 }, { SQ3 / 2, -0.5 } } -- outward normals, in the triangle's own axes

local function inradius(side) return side / (2 * SQ3) end

-- (x, y) in a triangle's own axes -> the world offset.
local function turn(x, y, yaw)
    local r = math.rad(yaw)
    local c, s = math.cos(r), math.sin(r)
    return x * c - y * s, x * s + y * c
end

local function edgeNormal(t, k)
    local nx, ny = turn(EDGE_N[k + 1][1], EDGE_N[k + 1][2], t.yaw)
    return nx, ny
end

-- The corners, apex first.
function M.triVertices(t, side)
    local R = 2 * inradius(side)
    local list = {}
    for k = 0, 2 do
        local nx, ny = edgeNormal(t, k)
        list[#list + 1] = { x = t.x - R * nx, y = t.y - R * ny } -- the corner opposite edge k
    end
    return list
end

-- The triangle across edge k: the game puts the next floor there, turned half a turn.
function M.triNeighbour(t, k, side)
    local nx, ny = edgeNormal(t, k)
    local d = 2 * inradius(side)
    return { x = t.x + d * nx, y = t.y + d * ny, yaw = (t.yaw + 180) % 360 }
end

function M.triContains(t, p, side)
    local r = inradius(side)
    for k = 0, 2 do
        local nx, ny = edgeNormal(t, k)
        if (p.x - t.x) * nx + (p.y - t.y) * ny > r then return false end
    end
    return true
end

-- How far p is from a triangle: 0 inside it.
function M.triDistance(t, p, side)
    if M.triContains(t, p, side) then return 0 end
    local v, best = M.triVertices(t, side), math.huge
    for i = 1, 3 do
        local a, b = v[i], v[i % 3 + 1]
        local abx, aby = b.x - a.x, b.y - a.y
        local u = math.max(0, math.min(1, ((p.x - a.x) * abx + (p.y - a.y) * aby) / (abx * abx + aby * aby)))
        best = math.min(best, math.sqrt((p.x - a.x - u * abx) ^ 2 + (p.y - a.y - u * aby) ^ 2))
    end
    return best
end

-- A console's 3 mounting spots in a triangle, its corners (the middles of its edges are not spots: the user, 2026-12-09,
-- "it is not intuitive"): i = 0, 2 and 4 at 30 + 60 i degrees from the triangle's X axis (the corner on the right of the
-- base, the one on its left, the apex). A spot is as far from its corner as in a square cell (CORNER_IN x sqrt 2: what
-- clears a column standing there), on the way to the middle, but never nearer to the middle than half the inradius: the
-- three stay apart at any setting.
function M.triSpot(t, i, side)
    local r = inradius(side)
    local d = math.max(r / 2, 2 * r - math.sqrt(2) * M.CORNER_IN)
    local ox, oy = turn(d * math.cos(math.rad(30 + 60 * i)), d * math.sin(math.rad(30 + 60 * i)), t.yaw)
    return { x = t.x + ox, y = t.y + oy }
end

-- The spot of triangle t nearest to p, and its index i (0, 2 or 4).
function M.triMount(p, t, side)
    local best, bestI, bestD = nil, nil, math.huge
    for i = 0, 4, 2 do
        local s = M.triSpot(t, i, side)
        local d = (s.x - p.x) ^ 2 + (s.y - p.y) ^ 2
        if d < bestD then best, bestI, bestD = s, i, d end
    end
    return best, bestI
end

-- A yaw turned to the nearest `step` degrees of a frame's yaw (45 on a square grid, 30 on a triangle).
function M.roundYawTo(yaw, frameYaw, step)
    return (frameYaw + math.floor((yaw - frameYaw) / step + 0.5) * step) % 360
end

-- Where a console goes for a piece at p (as placed, turned to yaw) on triangle t: its nearest spot, turned to the
-- nearest 30 degrees of the triangle. Returns { x, y, yaw } and the spot's index.
function M.triConsoleSpot(p, yaw, t, side)
    local spot, i = M.triMount(p, t, side)
    return { x = spot.x, y = spot.y, yaw = M.roundYawTo(yaw, t.yaw, 30) }, i
end

-- Every car of n triangles (1, 2 or 4: a triangle, two making a rhombus, four making a triangle twice as big) that
-- includes triangle t. Each place: { tris = { t first, then the others }, x, y = its middle, edge = the edge of t
-- (0 to 2) it shares with the car's next triangle: the one across it (2) or the middle triangle (4), nil when t is
-- itself the middle triangle }.
-- 2: t and the triangle across one of its 3 edges. 4: t as the middle of the big triangle (the three across its edges),
-- or as one of its 3 corners (the middle triangle across one edge, and the two across that one's other edges).
function M.triPlaces(t, n, side)
    local function place(tris, edge)
        local x, y = 0, 0
        for _, q in ipairs(tris) do x, y = x + q.x, y + q.y end
        return { tris = tris, x = x / #tris, y = y / #tris, edge = edge }
    end
    if n == 1 then return { place({ t }) } end
    local list = {}
    if n == 2 then
        for k = 0, 2 do list[#list + 1] = place({ t, M.triNeighbour(t, k, side) }, k) end
    elseif n == 4 then
        list[1] = place({ t, M.triNeighbour(t, 0, side), M.triNeighbour(t, 1, side), M.triNeighbour(t, 2, side) })
        for k = 0, 2 do
            local mid = M.triNeighbour(t, k, side)
            local tris = { t, mid }
            for j = 0, 2 do
                local q = M.triNeighbour(mid, j, side)
                if (q.x - t.x) ^ 2 + (q.y - t.y) ^ 2 > 1 then tris[#tris + 1] = q end
            end
            list[#list + 1] = place(tris, k)
        end
    end
    return list
end

-- Whether p is under the piece a ({ x, y, yaw, tri = true for a triangle, else a tile }), a footprint of `side` cm.
local function under(a, p, side)
    if a.tri then return M.triContains(a, p, side) end
    local lx, ly = unturn(p.x - a.x, p.y - a.y, a.yaw)
    return math.abs(lx) <= side / 2 and math.abs(ly) <= side / 2
end

-- Whether p is under a piece of `above`: a list of { x, y, yaw, tri = true for a triangle, else a tile }, each a
-- footprint of `side` cm.
function M.covered(p, above, side)
    for _, a in ipairs(above) do
        if under(a, p, side) then return true end
    end
    return false
end

-- The places with nothing above any of their triangles (a floor cut open for the car), when that sets some of the
-- places apart from the others; else nil (no floors above, or one over every place: nothing is known).
function M.triOpen(places, above, side)
    local open = {}
    for _, pl in ipairs(places) do
        local clear = true
        for _, q in ipairs(pl.tris) do
            if M.covered(q, above, side) then clear = false break end
        end
        if clear then open[#open + 1] = pl end
    end
    if #open == 0 or #open == #places then return nil end
    return open
end

-- The place of a car that grows away from the corner of spot i (0, 2 or 4) of triangle t, whichever way the console faces:
-- the triangle across the edge opposite that corner (2 triangles), and the middle triangle across it (4: the corner
-- is the big triangle's). The corner at spot i is opposite edge (i / 2 + 1) % 3. A car of 1 triangle has one place. With
-- `places` cut down to some (the opening in the floors above), that one if it is among them, else the first.
function M.triAway(places, i)
    local edge = (i // 2 + 1) % 3
    for _, pl in ipairs(places) do
        if pl.edge == edge then return pl end
    end
    return places[1]
end

-- The farthest any corner of the triangles is from (x, y).
function M.triRadius(tris, x, y, side)
    local far = 0
    for _, t in ipairs(tris) do
        for _, v in ipairs(M.triVertices(t, side)) do far = math.max(far, math.sqrt((v.x - x) ^ 2 + (v.y - y) ^ 2)) end
    end
    return far
end

-- How far p is beside a car of triangles (0 on it).
function M.trisDistance(tris, p, side)
    local best = math.huge
    for _, t in ipairs(tris) do best = math.min(best, M.triDistance(t, p, side)) end
    return best
end

-- How far p ({ x, y }) is beside a rectangle (0 inside): its middle `center`, turned by yaw degrees, half sizes hx
-- along its X and hy along its Y (a car: its riders, its shaft's call consoles).
function M.rectDistance(p, center, yaw, hx, hy)
    local lx, ly = unturn(p.x - center.x, p.y - center.y, yaw)
    local dx, dy = math.max(0, math.abs(lx) - hx), math.max(0, math.abs(ly) - hy)
    return math.sqrt(dx * dx + dy * dy)
end
function M.inRect(p, center, yaw, hx, hy) return M.rectDistance(p, center, yaw, hx, hy) == 0 end

-- How far p is beside a car of square cells ({ x, y } middles, a cell `half` cm each way from it, turned by yaw): 0 on it.
function M.cellsDistance(cells, p, yaw, half)
    local best = math.huge
    for _, c in ipairs(cells) do best = math.min(best, M.rectDistance(p, c, yaw, half, half)) end
    return best
end

-- ---- variable cars -------------------------------------------------------------------------------------------------
-- A variable platform's car takes the shape of the shaft around it: as many tiles as the shaft holds, up to VARIABLE_MAX,
-- one tile where the building shows none. Squares and triangles are two lattices; a car is all of one.
M.VARIABLE_MAX = 60

-- The shaft of squares around cell (ci, cj), from the building pieces around it (game.lua's shaftPieces, by grid key:
-- the same as M.fit's `pieces`): its cells { i, j }, the platform's cell first, or nil and the reason in words (the
-- scan logs it) when there is none.
-- - A cell is in a shaft when nothing is above it (no floor, no stairs) and it is closed on at least 3 of its 4 sides, as
--   M.fit's rule for a block: walking from the cell straight out a side meets, within `max` cells, a wall or railing on
--   a cell's side, or pillars at both ends of one, or a floor above the next cell. So an opening cut in the floors
--   above is a shaft, and so is a frame at the platform's level whose 4th side stays open to drive in.
-- - The shaft is the cells in a shaft that join the platform's through a side that no wall closes, whatever its shape (a
--   C, a ring, an L). It is nil past `max` cells (an open yard), and when a wall or pillar stands inside it, where the car
--   would hit it.
function M.shaftCells(ci, cj, pieces, max)
    local above, sides, points = pieces.above or {}, pieces.sides or {}, pieces.points or {}
    max = max or M.VARIABLE_MAX
    local DELTA = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } -- +X, -X, +Y, -Y
    -- the side of cell (i, j) toward d: a wall on it, or pillars at both its ends
    local function shut(i, j, d)
        if d == 1 then return sides['x' .. key(i, j)] or (points[key(i, j - 1)] and points[key(i, j)]) end
        if d == 2 then return sides['x' .. key(i - 1, j)] or (points[key(i - 1, j - 1)] and points[key(i - 1, j)]) end
        if d == 3 then return sides['y' .. key(i, j)] or (points[key(i - 1, j)] and points[key(i, j)]) end
        return sides['y' .. key(i, j - 1)] or (points[key(i - 1, j - 1)] and points[key(i, j - 1)])
    end
    local function closed(i, j, d) -- the way out of (i, j) toward d meets something within max cells
        for _ = 1, max do
            if shut(i, j, d) then return true end
            i, j = i + DELTA[d][1], j + DELTA[d][2]
            if above[key(i, j)] then return true end
        end
        return false
    end
    local memo = {}
    local function inShaft(i, j)
        local k = key(i, j)
        if memo[k] == nil then
            local n = 0
            if not above[k] then
                for d = 1, 4 do if closed(i, j, d) then n = n + 1 end end
            end
            memo[k] = n >= 3
        end
        return memo[k]
    end
    if above[key(ci, cj)] then return nil, 'a floor is above the platform' end
    if not inShaft(ci, cj) then return nil, 'the platform is not enclosed on 3 sides' end
    local cells, seen = { { i = ci, j = cj } }, { [key(ci, cj)] = true }
    local at = 1
    while at <= #cells do
        local c = cells[at]
        at = at + 1
        for d = 1, 4 do
            local ni, nj = c.i + DELTA[d][1], c.j + DELTA[d][2]
            if not seen[key(ni, nj)] and not shut(c.i, c.j, d) and inShaft(ni, nj) then
                if #cells >= max then return nil, 'more than ' .. max .. ' tiles' end
                seen[key(ni, nj)] = true
                cells[#cells + 1] = { i = ni, j = nj }
            end
        end
    end
    for _, c in ipairs(cells) do
        local i, j = c.i, c.j
        if (seen[key(i + 1, j)] and shut(i, j, 1)) or (seen[key(i, j + 1)] and shut(i, j, 3))
            or (points[key(i, j)] and seen[key(i + 1, j)] and seen[key(i, j + 1)] and seen[key(i + 1, j + 1)]) then
            return nil, 'a wall or pillar stands inside it'
        end
    end
    return cells
end

-- A way to ask whether p is under any piece of `above` (as M.covered) that does not read them all: the pieces are kept
-- by the side-long square their middle is in, and p looks at its square and the 8 around (a footprint reaches
-- 0.71 side from its middle). Many asks over a base's floors need it.
function M.coverIndex(above, side)
    local at = {}
    local function cell(v) return math.floor(v / side) end
    for _, a in ipairs(above) do
        local k = cell(a.x) .. ',' .. cell(a.y)
        at[k] = at[k] or {}
        at[k][#at[k] + 1] = a
    end
    return function(p)
        local cx, cy = cell(p.x), cell(p.y)
        for x = cx - 1, cx + 1 do
            for y = cy - 1, cy + 1 do
                for _, a in ipairs(at[x .. ',' .. y] or {}) do
                    if under(a, p, side) then return true end
                end
            end
        end
        return false
    end
end

-- The shaft of triangles around triangle `base`, from the floors above the platform (game.floorsAbove: { x, y, yaw, tri }):
-- the triangles with nothing above their middle that join base's across their edges, base first; nil and the reason when
-- the opening in the floors above does not close within `max` triangles (floors, not walls, close a triangle shaft).
function M.triShaft(base, above, side, max)
    max = max or M.VARIABLE_MAX
    local covered = M.coverIndex(above, side)
    if covered(base) then return nil, 'a floor is above the platform' end
    local tris = { base }
    local function known(t)
        for _, q in ipairs(tris) do
            if (q.x - t.x) ^ 2 + (q.y - t.y) ^ 2 < 400 then return true end
        end
        return false
    end
    local at = 1
    while at <= #tris do
        local t = tris[at]
        at = at + 1
        for k = 0, 2 do
            local n = M.triNeighbour(t, k, side)
            if not known(n) and not covered(n) then
                if #tris >= max then return nil, 'more than ' .. max .. ' tiles' end
                tris[#tris + 1] = n
            end
        end
    end
    return tris
end

-- ---- squares and triangles together -------------------------------------------------------------------------------
-- A base may hold both, and then no lattice holds them: the squares stand turned to the angle of the triangles round them (on
-- the user's Sardaukar base, 2026-12-21, 30 degrees from one another). So the pieces are joined side to side instead: a side's
-- middle is half a tile from a square's middle and an inradius from a triangle's, and two pieces that touch share it, the
-- normals opposite (58 joins measured on that shaft, every one to 0.02 cm). A piece here is { x, y, yaw, tri }: tri for a
-- triangle, else a square.
local TOUCH = 3    -- cm: how far apart the middles of two touching sides may be (measured 0.02)
local WALL_AT = 20 -- cm: how far a wall's pivot may be from the middle of the side it stands on (measured 0.02)
local POST_AT = 10 -- cm: how far a pillar's pivot may be from the corner it stands on

-- The sides of a piece: { x, y, nx, ny } each, the middle of the side and its outward normal.
local function sidesOf(t, side)
    local list = {}
    if t.tri then
        for k = 0, 2 do
            local nx, ny = edgeNormal(t, k)
            list[#list + 1] = { x = t.x + inradius(side) * nx, y = t.y + inradius(side) * ny, nx = nx, ny = ny }
        end
    else
        for k = 0, 3 do
            local a = math.rad(t.yaw + 90 * k)
            local nx, ny = math.cos(a), math.sin(a)
            list[#list + 1] = { x = t.x + side / 2 * nx, y = t.y + side / 2 * ny, nx = nx, ny = ny }
        end
    end
    return list
end

-- The corners of a piece, and the angle it makes at each (a triangle's 60 degrees, a square's 90).
local function cornersOf(t, side)
    if t.tri then return M.triVertices(t, side), 60 end
    local list, r = {}, side / math.sqrt(2)
    for k = 0, 3 do
        local a = math.rad(t.yaw + 45 + 90 * k)
        list[#list + 1] = { x = t.x + r * math.cos(a), y = t.y + r * math.sin(a) }
    end
    return list, 90
end

-- Where railings go round a car of squares and triangles ({ x, y, yaw, tri } each): on every side that no other piece of the car
-- touches (a ring's hole and a C's gap get theirs too). A railing's pivot is the middle of its side and its +Y face is the outside,
-- turned the way the side faces (measured on the game's own railings, 2026-12-21: all of them stand with +Y away from their floor).
-- Returns { x, y (the side's middle), nx, ny (its outward unit normal), yaw, piece (the index of the piece the side belongs to) }
-- per side, in the pieces' order.
function M.railSpots(pieces, side)
    local sides = {}
    for i, t in ipairs(pieces) do sides[i] = sidesOf(t, side) end
    local list = {}
    for i, mine in ipairs(sides) do
        for _, s in ipairs(mine) do
            local shared = false
            for j, theirs in ipairs(sides) do
                if j ~= i and math.abs(pieces[j].x - s.x) < side and math.abs(pieces[j].y - s.y) < side then
                    for _, o in ipairs(theirs) do
                        if math.abs(o.x - s.x) <= TOUCH and math.abs(o.y - s.y) <= TOUCH and o.nx * s.nx + o.ny * s.ny < -0.98 then
                            shared = true
                            break
                        end
                    end
                    if shared then break end
                end
            end
            if not shared then
                list[#list + 1] = { x = s.x, y = s.y, nx = s.nx, ny = s.ny, yaw = (math.deg(math.atan(s.ny, s.nx)) - 90) % 360, piece = i }
            end
        end
    end
    return list
end

-- The farthest any corner of the pieces ({ x, y, yaw, tri }: squares and triangles) is from (x, y).
function M.radius(pieces, x, y, side)
    local far = 0
    for _, t in ipairs(pieces) do
        for _, v in ipairs((cornersOf(t, side))) do far = math.max(far, math.sqrt((v.x - x) ^ 2 + (v.y - y) ^ 2)) end
    end
    return far
end

-- How far p is beside a car of squares and triangles ({ x, y, yaw, tri } each): 0 on it.
function M.piecesDistance(pieces, p, side)
    local best = math.huge
    for _, t in ipairs(pieces) do
        best = math.min(best, t.tri and M.triDistance(t, p, side) or M.rectDistance(p, t, t.yaw, side / 2, side / 2))
    end
    return best
end

-- Items ({ x, y, ... } each) kept by place: find(x, y, r, ok) is the first within r (at most `cell`) of the point that ok accepts.
local function spread(items, cell)
    local at = {}
    for _, it in ipairs(items) do
        local k = math.floor(it.x / cell) .. ',' .. math.floor(it.y / cell)
        at[k] = at[k] or {}
        at[k][#at[k] + 1] = it
    end
    return function(x, y, r, ok)
        local cx, cy = math.floor(x / cell), math.floor(y / cell)
        for gx = cx - 1, cx + 1 do
            for gy = cy - 1, cy + 1 do
                for _, it in ipairs(at[gx .. ',' .. gy] or {}) do
                    if (it.x - x) ^ 2 + (it.y - y) ^ 2 <= r * r and (not ok or ok(it)) then return it end
                end
            end
        end
        return nil
    end
end

-- The shaft of squares and triangles around the piece `start` (the one the platform stands on, one of `level`): the pieces
-- joined to it side to side that have no floor above their middle, with no wall on the side between, start first; or nil and
-- the reason in words.
-- - level: every piece at the platform's own height, { x, y, yaw, tri }; above: the floors over it (game.floorsAbove's format);
--   walls and posts: the pivots { x, y } of the walls and pillars standing on that level.
-- - A side is shut by a wall, or by a covered piece across it (the floor above it closes the shaft, as for triangles). A side
--   with neither, nothing across it, is open: the shaft leaks out of the base, so there is none.
-- - Nil too past `max` pieces (an open yard), and when a wall stands on a side between two of its pieces or a pillar on a
--   corner that is inside it (the pieces round it fill the whole turn), where the car would hit them.
function M.mixedShaft(start, level, above, walls, posts, side, max)
    max = max or M.VARIABLE_MAX
    local covered = M.coverIndex(above, side)
    if covered(start) then return nil, 'a floor is above the platform' end
    local near2, mine = ((max + 1) * side) ^ 2, {}
    local sides = {}
    for _, t in ipairs(level) do
        if (t.x - start.x) ^ 2 + (t.y - start.y) ^ 2 <= near2 then
            mine[t] = sidesOf(t, side)
            for _, s in ipairs(mine[t]) do s.piece = t sides[#sides + 1] = s end
        end
    end
    local touching, wallAt, postAt = spread(sides, 16), spread(walls, 40), spread(posts, 40)
    local function across(t, s) -- the piece across side s of t
        local o = touching(s.x, s.y, TOUCH, function(o) return o.piece ~= t and o.nx * s.nx + o.ny * s.ny < -0.98 end)
        return o and o.piece
    end
    local region, seen, at, shut = { start }, { [start] = true }, 1, {}
    while at <= #region do
        local t = region[at]
        at = at + 1
        for _, s in ipairs(mine[t]) do
            local n = across(t, s)
            if wallAt(s.x, s.y, WALL_AT) then
                if n then shut[#shut + 1] = n end
            elseif not n then
                return nil, 'a side of the shaft is open'
            elseif not covered(n) and not seen[n] then
                if #region >= max then return nil, 'more than ' .. max .. ' tiles' end
                seen[n] = true
                region[#region + 1] = n
            end
        end
    end
    for _, n in ipairs(shut) do
        if seen[n] then return nil, 'a wall stands inside it' end
    end
    local turn = {}
    for _, t in ipairs(region) do
        local corners, angle = cornersOf(t, side)
        for _, c in ipairs(corners) do
            local post = postAt(c.x, c.y, POST_AT)
            if post then
                turn[post] = (turn[post] or 0) + angle
                if turn[post] > 359 then return nil, 'a pillar stands inside it' end
            end
        end
    end
    local list = {}
    for i, t in ipairs(region) do list[i] = { x = t.x, y = t.y, yaw = t.yaw, tri = t.tri } end
    return list
end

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

-- How far up a car's railings are, 0 (level with the floor, out of sight under it) to 1 (standing), `elapsed` s into a ride of
-- `duration` s: they rise over the first `span` s and sink over the last `span` s, so they are down before the car stops.
function M.railRise(elapsed, duration, span)
    local up = math.min(1, elapsed / span)
    local down = math.min(1, math.max(0, (duration - elapsed) / span))
    return M.ease(math.min(up, down))
end

return M
