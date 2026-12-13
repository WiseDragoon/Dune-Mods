-- DragBuild: the pure part of a drag. No game objects, so tests/plan_test.lua runs it offline.
-- Points are { x, y, z } in cm. A grid is laid on the start piece: cell (i, j) is at start + i*si*u + j*sj*v, and (0, 0)
-- is the start. Horizontal grids (foundations, floors): u and v the piece's two horizontal axes (its yaw and yaw + 90),
-- si = sj = one tile. Vertical grids (walls, doors...): u along the wall (its yaw), v straight up, si its width in tiles,
-- sj its height; the pivots are bottom centres (measured, feasibility.md §15).
local P = {}

P.TILE = 512 -- cm: one building tile (DragBuild/research/feasibility.md, "Grid")

function P.grid(start, yaw)
    local r = math.rad(yaw)
    local g = { x = start.x, y = start.y, z = start.z, yaw = yaw,
        ax = math.cos(r), ay = math.sin(r), bx = -math.sin(r), by = math.cos(r) }
    g.u, g.v, g.si, g.sj = { x = g.ax, y = g.ay, z = 0 }, { x = g.bx, y = g.by, z = 0 }, P.TILE, P.TILE
    return g
end

-- A wall's grid: along the wall (its yaw) in steps of its width, up in steps of its height. (bx, by) is its normal.
function P.wallGrid(start, yaw, width, height)
    local g = P.grid(start, yaw)
    g.vertical, g.u, g.v, g.si, g.sj = true, { x = g.ax, y = g.ay, z = 0 }, { x = 0, y = 0, z = 1 }, width, height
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

-- A cell's centre, on the start's level.
function P.cellAt(g, i, j)
    return { x = g.x + i * g.si * g.u.x + j * g.sj * g.v.x, y = g.y + i * g.si * g.u.y + j * g.sj * g.v.y,
        z = g.z + i * g.si * g.u.z + j * g.sj * g.v.z }
end

local function round(v) return math.floor(v + 0.5) end

-- The cell of a point: the nearest pivot; or, with aim on a vertical grid, the piece the point is in (a wall spans
-- its pivot's height up to the next).
function P.cellOf(g, p, aim)
    local dx, dy, dz = p.x - g.x, p.y - g.y, (p.z or g.z) - g.z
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
-- one built before it (stability, sockets). Returns the cells and the clamped corner.
function P.rect(i, j, span, jMin, jMax)
    local lim = span - 1
    i = math.max(-lim, math.min(lim, i))
    j = math.max(math.max(-lim, jMin or -lim), math.min(math.min(lim, jMax or lim), j))
    local i0, i1, j0, j1 = math.min(0, i), math.max(0, i), math.min(0, j), math.max(0, j)
    local seen, order, head = { ['0,0'] = true }, { { i = 0, j = 0 } }, 1
    while head <= #order do
        local c = order[head]
        head = head + 1
        for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
            local a, b = c.i + d[1], c.j + d[2]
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
