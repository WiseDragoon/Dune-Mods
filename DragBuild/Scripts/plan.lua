-- DragBuild: the pure part of a drag. No game objects, so tests/plan_test.lua runs it offline.
-- Points are { x, y, z } in cm. A grid is laid on the start piece: cell (i, j) is at start + i*si*u + j*sj*v, and (0, 0)
-- is the start. Horizontal grids (foundations, floors): u and v the piece's two horizontal axes (its yaw and yaw + 90),
-- si = sj = one tile. Vertical grids (walls, doors...): u along the wall (its yaw), v straight up, si its width in tiles,
-- sj its height; the pivots are bottom centres (measured, feasibility.md §15). Slope grids (P.slopeGrid): u across the
-- slope, v down it.
-- Triangle grids (P.triGrid): cell (i, j) is the i-th triangle along row j. The pieces of a square or wall grid all have
-- the start's turn; a triangle has its own (the hexagons, below), so a cell always comes with its yaw.
local P = {}

P.TILE = 512 -- cm: one building tile (DragBuild/research/feasibility.md, "Grid")
local TRI_ROW = P.TILE * math.sqrt(3) / 2 -- cm: how deep a row of triangles is (443.4)
local TRI_TIP = P.TILE / math.sqrt(3)     -- cm: a triangle's pivot (its middle) to each of its corners (295.6)

function P.grid(start, yaw)
    local r = math.rad(yaw)
    local g = { x = start.x, y = start.y, z = start.z, yaw = yaw,
        ax = math.cos(r), ay = math.sin(r), bx = -math.sin(r), by = math.cos(r) }
    g.u, g.v, g.si, g.sj = { x = g.ax, y = g.ay, z = 0 }, { x = g.bx, y = g.by, z = 0 }, P.TILE, P.TILE
    g.pieceYaw = yaw -- how its pieces are turned
    return g
end

-- A wall's grid: along the wall (its yaw) in steps of its width, up in steps of its height. (bx, by) is its normal.
function P.wallGrid(start, yaw, width, height)
    local g = P.grid(start, yaw)
    g.vertical, g.u, g.v, g.si, g.sj = true, { x = g.ax, y = g.ay, z = 0 }, { x = 0, y = 0, z = 1 }, width, height
    return g
end

-- The grid of stairs and ramps: sideways level, and along the slope, which falls toward the piece's +Y (yaw + 90) by one
-- piece's height (`rise`) per piece's depth: row 1 is the next one down, row -1 the next one up. Every one of the user's
-- built sets lies this way (feasibility.md §17).
function P.slopeGrid(start, yaw, width, depth, rise)
    local g = P.grid(start, yaw)
    g.slope, g.v, g.si, g.sj = true, { x = g.bx, y = g.by, z = -rise / depth }, width, depth
    g.over = rise / 2 -- the slope's surface over the pivot, which is in the piece's middle
    return g
end

-- A piece's steps from its model's bounds: its width in whole tiles (at least one), its height in 192 cm steps (at
-- least one; the pivot is at the bottom, so the top's height). Wall 528 x 385 -> 512 x 384; half wall -> 512 x 192;
-- wide door 1040 -> 1024 (live, 2026-12-02).
function P.steps(minX, maxX, maxZ)
    local width = math.max(1, math.floor((maxX - minX) / P.TILE + 0.5)) * P.TILE
    local height = math.max(1, math.floor(maxZ / 192 + 0.5)) * 192
    return width, height
end

-- ---- triangles ---------------------------------------------------------------------------------------------------
-- A triangle piece is equilateral, a tile a side, its pivot in its middle and its tip toward -Y (yaw - 90). The user's
-- pattern (87 pieces built by hand, read in game 2026-12-26: tests/fixtures/triangles.lua): six triangles make a hexagon,
-- every tip at its middle, and the hexagons lie side by side without a gap. The clicked piece's tip is the middle of the
-- first hexagon; from there every triangle's place and turn follow, to 0.01 cm on all 87.
-- A triangle lies in three lines of triangles, 60 degrees apart. `turn` (-1, 0, 1) picks the one that is row 0: the rows run
-- along yaw - 120 * turn, a triangle every half tile (every other one the other way round), a row every 443 cm.
-- height (optional): a vertical grid instead, row 0 repeated every `height` cm up (j is the storey).
function P.triGrid(start, yaw, turn, height)
    local g = P.grid(start, yaw - 120 * turn)
    g.tri, g.tip, g.si, g.sj = true, turn, P.TILE / 2, TRI_ROW -- tip: hexagon middles stand at i = tip, tip +- 3, ...
    if height then g.vertical, g.v, g.sj = true, { x = 0, y = 0, z = 1 }, height end
    return g
end

local function bestTurn(cost)
    local best
    for _, turn in ipairs({ 0, 1, -1 }) do
        if not best or cost(turn) < cost(best) - 1e-6 then best = turn end
    end
    return best
end
-- The turn whose rows run along or across a building turned to buildingYaw. One always does where triangles meet squares
-- (they stand 30 degrees apart): an area is as straight as the building, whichever way the clicked triangle points.
function P.triAlong(yaw, buildingYaw)
    return bestTurn(function(turn) return math.abs((yaw - 120 * turn - buildingYaw + 45) % 90 - 45) end)
end
-- The turn whose row lies most across a line of sight: the wall of stacked triangles that faces the player.
function P.triAcross(yaw, dir)
    return bestTurn(function(turn)
        local r = math.rad(yaw - 120 * turn)
        return math.abs(dir.x * math.cos(r) + dir.y * math.sin(r))
    end)
end

local function triCell(g, i, j)
    local row = g.vertical and 0 or j
    local flipped = (i + row) % 2 == 1 -- its middle is nearer the row's other side
    local across = row * TRI_ROW - (flipped and TRI_TIP / 2 or 0)
    -- Its corners stand at i - 1, i and i + 1; exactly one is a hexagon's middle, and there its tip points.
    local toTip = (g.tip - i + 1) % 3 - 1
    local yaw = g.yaw + (flipped and 180 - 120 * toTip or 120 * toTip)
    return { x = g.x + i * g.si * g.ax + across * g.bx, y = g.y + i * g.si * g.ay + across * g.by,
        z = g.z + (g.vertical and j * g.sj or 0), yaw = (yaw + 180) % 360 - 180 } -- as the game sends it: -10, not 350
end

local function triOf(g, p, aim)
    local dx, dy = p.x - g.x, p.y - g.y
    local along, depth = (dx * g.ax + dy * g.ay) / g.si, (dx * g.bx + dy * g.by + TRI_TIP) / TRI_ROW
    local row = g.vertical and 0 or math.floor(depth)
    -- The nearest triangle of the row with its tip at the row's start widens from nothing to a tile on each side; past its
    -- edge it is the flipped one beside it.
    local i = 2 * math.floor((along - row) / 2 + 0.5) + row
    if math.abs(along - i) > depth - row then i = along > i and i + 1 or i - 1 end
    if not g.vertical then return i, row end
    local storey = ((p.z or g.z) - g.z) / g.sj
    return i, math.floor(aim and storey or storey + 0.5)
end

-- A cell: its piece's pivot, on the start's level, and its piece's yaw.
function P.cellAt(g, i, j)
    if g.tri then return triCell(g, i, j) end
    return { x = g.x + i * g.si * g.u.x + j * g.sj * g.v.x, y = g.y + i * g.si * g.u.y + j * g.sj * g.v.y,
        z = g.z + i * g.si * g.u.z + j * g.sj * g.v.z, yaw = g.pieceYaw }
end

-- The cells sharing an edge with one, on its level (on a vertical grid: beside, above and under it). A triangle has two in
-- its row and one across its third edge.
function P.neighbours(g, i, j)
    if g.tri and not g.vertical then return { { i + 1, j }, { i - 1, j }, { i, (i + j) % 2 == 0 and j + 1 or j - 1 } } end
    return { { i + 1, j }, { i - 1, j }, { i, j + 1 }, { i, j - 1 } }
end

-- The points of a cell's piece that must be inside the claim: its middle and its corners (20 cm in). A floor piece is
-- checked 1 m above its pivot; a wall across its face, around its middle height; a stacked triangle at its foot and top.
function P.footprint(g, c)
    if g.tri then
        local points = {}
        for _, up in ipairs(g.vertical and { 20, g.sj - 20 } or { 100 }) do
            points[#points + 1] = { x = c.x, y = c.y, z = c.z + up }
            for k = 0, 2 do
                local r = math.rad(c.yaw - 90 + 120 * k)
                points[#points + 1] = { x = c.x + (TRI_TIP - 20) * math.cos(r), y = c.y + (TRI_TIP - 20) * math.sin(r), z = c.z + up }
            end
        end
        return points
    end
    local hu, hv, up = g.si / 2 - 20, g.sj / 2 - 20, g.vertical and g.sj / 2 or 100
    local points = {}
    for _, k in ipairs({ { 0, 0 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
        points[#points + 1] = { x = c.x + k[1] * hu * g.u.x + k[2] * hv * g.v.x, y = c.y + k[1] * hu * g.u.y + k[2] * hv * g.v.y,
            z = c.z + up + k[1] * hu * g.u.z + k[2] * hv * g.v.z }
    end
    return points
end

local function round(v) return math.floor(v + 0.5) end

-- The cell of a point: the nearest pivot (of triangles, the one it is in); or, with aim on a vertical grid, the piece the
-- point is in (a wall spans its pivot's height up to the next).
function P.cellOf(g, p, aim)
    if g.tri then return triOf(g, p, aim) end
    local dx, dy, dz = p.x - g.x, p.y - g.y, (p.z or g.z) - g.z
    if g.slope then dz = 0 end -- seen from above: a point's height doesn't move it along the slope
    local i = round((dx * g.u.x + dy * g.u.y + dz * g.u.z) / g.si)
    local j = (dx * g.v.x + dy * g.v.y + dz * g.v.z) / g.sj
    return i, (aim and g.vertical) and math.floor(j) or round(j)
end

-- Where a ray (from, unit direction) meets the horizontal plane at height z, at most maxCm away; nil if it doesn't.
function P.rayToPlane(from, dir, z, maxCm)
    if math.abs(dir.z) < 1e-4 then return nil end
    local t = (z - from.z) / dir.z
    if t <= 0 or t > maxCm then return nil end
    return { x = from.x + dir.x * t, y = from.y + dir.y * t, z = z }
end

-- Where a ray meets a vertical grid's plane (through the start, across the wall's normal), at most maxCm away.
function P.rayToWall(from, dir, g, maxCm)
    local d = dir.x * g.bx + dir.y * g.by
    if math.abs(d) < 1e-3 then return nil end -- looking along the wall
    local t = ((g.x - from.x) * g.bx + (g.y - from.y) * g.by) / d
    if t <= 0 or t > maxCm then return nil end
    return { x = from.x + dir.x * t, y = from.y + dir.y * t, z = from.z + dir.z * t }
end

-- Where a ray meets the surface of a slope grid, from above or below, at most maxCm away.
function P.rayToSlope(from, dir, g, maxCm)
    local above = from.z - g.z - g.over - ((from.x - g.x) * g.v.x + (from.y - g.y) * g.v.y) * g.v.z
    local closing = (dir.x * g.v.x + dir.y * g.v.y) * g.v.z - dir.z -- how fast the ray comes down to it
    if math.abs(closing) < 1e-3 then return nil end -- looking along the slope
    local t = above / closing
    if t <= 0 or t > maxCm then return nil end
    return { x = from.x + dir.x * t, y = from.y + dir.y * t, z = from.z + dir.z * t }
end

-- The point of the vertical line through the grid's start that a ray passes closest to (a pillar's axis, looked at
-- from any side), if that is in front of the ray and at most maxCm along it; nil looking straight up or down.
function P.rayToColumn(from, dir, g, maxCm)
    local flat = 1 - dir.z * dir.z -- |horizontal part of dir|^2 (dir is a unit vector)
    if flat < 1e-4 then return nil end
    local wx, wy = from.x - g.x, from.y - g.y
    local t = -(dir.x * wx + dir.y * wy) / flat -- along the ray, to its closest approach to the line
    if t <= 0 or t > maxCm then return nil end
    return { x = g.x, y = g.y, z = from.z + dir.z * t }
end

-- The rectangle from the start cell to (i, j), each side at most span cells (i and j are clamped, j also to
-- jMin..jMax when given), in build order: breadth first from the start over edge neighbours, so every cell touches
-- one built before it (stability, sockets). Returns the cells and the clamped corner. One column of triangles across the
-- rows only touches tip to tip, which holds nothing: it is two wide, unless it is just the start and the one on its edge.
function P.rect(g, i, j, span, jMin, jMax)
    local lim = span - 1
    i = math.max(-lim, math.min(lim, i))
    j = math.max(math.max(-lim, jMin or -lim), math.min(math.min(lim, jMax or lim), j))
    if g.tri and not g.vertical and i == 0 and j ~= 0 and j ~= 1 then i = 1 end
    local i0, i1, j0, j1 = math.min(0, i), math.max(0, i), math.min(0, j), math.max(0, j)
    local seen, order, head = { ['0,0'] = true }, { { i = 0, j = 0 } }, 1
    while head <= #order do
        local c = order[head]
        head = head + 1
        for _, n in ipairs(P.neighbours(g, c.i, c.j)) do
            local a, b = n[1], n[2]
            local key = a .. ',' .. b
            if a >= i0 and a <= i1 and b >= j0 and b <= j1 and not seen[key] then
                seen[key] = true
                order[#order + 1] = { i = a, j = b }
            end
        end
    end
    return order, i, j
end

-- What one piece costs in this world: the build table's amounts times the world's BuildingCostMultiplier, rounded up
-- (the user's world went to 0.2 on 2026-12-03: 18 Plastone -> 4; checked live against the build menu with 220 Cobalt
-- Paste -> 44). Float noise is not rounded up (220 x 0.2000000030 is 44). multiplier nil or bad: the table's.
-- Multiplier 0 is a real setting (the user's world, 2026-12-12: building is free): nothing is charged, an empty cost.
function P.cost(base, multiplier)
    local m = (type(multiplier) == 'number' and multiplier >= 0) and multiplier or 1
    local out = {}
    if m == 0 then return out end
    for item, n in pairs(base or {}) do
        if type(n) == 'number' and n > 0 then out[item] = math.max(1, math.ceil(n * m - 1e-4)) end
    end
    return out
end

-- How many pieces the amounts pay for: the smallest whole number over the cost's items. nil when an amount is
-- unknown (no limit is known then; the game still refuses what can't be paid).
function P.affordable(cost, available)
    local n
    for item, need in pairs(cost or {}) do
        if need > 0 then
            local have = available and available[item]
            if have == nil then return nil end
            local k = math.floor(have / need)
            if not n or k < n then n = k end
        end
    end
    return n
end

-- Splits cells into those to build and those skipped. test(cell) returns nil to build it, or the reason to skip it.
-- After `limit` cells to build (nil: no limit), the rest are skipped as 'resources'.
-- Returns the cells to build and { reason = count }.
function P.plan(cells, test, limit)
    local build, skipped = {}, {}
    for _, c in ipairs(cells) do
        local why = test(c)
        if not why and limit and #build >= limit then why = 'resources' end
        if why then skipped[why] = (skipped[why] or 0) + 1 else build[#build + 1] = c end
    end
    return build, skipped
end

-- A short English list of skip counts, in a fixed order: "3 already built, 2 outside your claim".
local WORDS = {
    { 'occupied', 'already built' }, { 'claim', 'outside your claim' }, { 'range', 'too far from you' },
    { 'resources', 'not enough materials' },
}
function P.describe(skipped)
    local parts = {}
    for _, w in ipairs(WORDS) do
        local n = skipped and skipped[w[1]]
        if n and n > 0 then parts[#parts + 1] = n .. ' ' .. w[2] end
    end
    return table.concat(parts, ', ')
end

return P
