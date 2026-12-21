-- Placement Snap geometry and steering. No UE4SS calls, so tests/snap_test.lua runs it with plain lua5.4.
--
-- Angles are the game's yaw in degrees. Points are { x, y, z } in cm, world axes. A placed item is
-- { x, y, z, yaw } (its actor's location and yaw).
local M = {}

-- a - b, wrapped to [-180, 180).
function M.diff(a, b) return (a - b + 180) % 360 - 180 end

-- The step of a building's grid nearest to yaw (45 degrees unless step says otherwise), so 0/90/180/270 line up with its
-- walls (the Elevator's floors.roundYaw). In [0, 360).
function M.roundYaw(yaw, gridYaw, step)
    step = step or 45
    return (gridYaw + math.floor((yaw - gridYaw) / step + 0.5) * step) % 360
end

-- The angle the player is turning the preview to, before snapping. The game changes its free rotation when the
-- player turns or uses Alt+wheel; this mod overwrites it with snapped angles. So every change the game made since
-- the mod's last write is added to the intent. rot = { intent, written }: written is nil while the mod is not
-- turning the preview, and the game's value is then the intent. Returns the intent.
function M.follow(rot, current)
    if rot.written == nil then
        rot.intent = current % 360
    else
        rot.intent = (rot.intent + M.diff(current, rot.written)) % 360
    end
    return rot.intent
end

-- Widths, along the item's own X and Y, of a box of half-size ex, ey turned by yaw degrees inside the item.
function M.boxWidths(ex, ey, yaw)
    local r = math.rad(yaw or 0)
    local c, s = math.abs(math.cos(r)), math.abs(math.sin(r))
    return { x = 2 * (ex * c + ey * s), y = 2 * (ex * s + ey * c) }
end

-- The box { x0, x1, y0, y1 } (cm, in an item's own axes, from its origin) of a box of half-size ex, ey centred at off and
-- turned by yaw degrees: the game's placement box.
function M.boxFrom(off, ex, ey, yaw)
    local w = M.boxWidths(ex, ey, yaw)
    return { x0 = off.x - w.x / 2, x1 = off.x + w.x / 2, y0 = off.y - w.y / 2, y1 = off.y + w.y / 2 }
end

-- The widths of such a box.
function M.widths(box) return { x = box.x1 - box.x0, y = box.y1 - box.y0 } end

-- Whether a box measured off an item's model can be its model: a centimetre to 20 m a side and, when the game's placement box is
-- known, of about its size (a quarter to four times its area). The orange direction arrow of a preview, the only mesh measured on
-- some of them, is 24 x 24 cm: it is not the model of a wind turbine.
M.MODEL_SHARE_MIN, M.MODEL_SHARE_MAX = 0.25, 4
function M.believable(model, placement)
    local w = M.widths(model)
    if w.x < 1 or w.y < 1 or w.x > 2000 or w.y > 2000 then return false end
    if placement then
        local p = M.widths(placement)
        if p.x * p.y > 0 then
            local share = w.x * w.y / (p.x * p.y)
            if share < M.MODEL_SHARE_MIN or share > M.MODEL_SHARE_MAX then return false end
        end
    end
    return true
end

-- The yaw (degrees) of a rotation quaternion { X, Y, Z, W }.
function M.quatYaw(q)
    return math.deg(math.atan(2 * (q.W * q.Z + q.X * q.Y), 1 - 2 * (q.Y * q.Y + q.Z * q.Z)))
end

-- Centre-to-centre distances for two items of one kind side by side at the same angle, along the item's X and Y:
-- the wider of the model and the game's placement box (either may be unknown: nil), plus GAP. The models then sit
-- flush and the game's own overlap check passes (its box never reaches the neighbour). Nil when both are unknown.
M.GAP = 0.5
function M.spacing(model, box)
    if not model and not box then return nil end
    local function wider(axis)
        return math.max(model and model[axis] or 0, box and box[axis] or 0) + M.GAP
    end
    return { x = wider('x'), y = wider('y') }
end

-- The four spots beside a placed item n: in front (side 1, +X), behind (2, -X) and to each side (3, +Y; 4, -Y), at the
-- item's angle and height. extra: cm added to the spacing on each side, in that order (nil: none). Each spot keeps
-- its item (of) and side, which name it while its distance changes.
local NO_EXTRA = { 0, 0, 0, 0 }
function M.spots(n, sp, extra)
    extra = extra or NO_EXTRA
    local r = math.rad(n.yaw)
    local c, s = math.cos(r), math.sin(r)
    local front, back, left, right = sp.x + extra[1], sp.x + extra[2], sp.y + extra[3], sp.y + extra[4]
    return {
        { x = n.x + c * front, y = n.y + s * front, z = n.z, yaw = n.yaw, of = n, side = 1 },
        { x = n.x - c * back, y = n.y - s * back, z = n.z, yaw = n.yaw, of = n, side = 2 },
        { x = n.x - s * left, y = n.y + c * left, z = n.z, yaw = n.yaw, of = n, side = 3 },
        { x = n.x + s * right, y = n.y - c * right, z = n.z, yaw = n.yaw, of = n, side = 4 },
    }
end

local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- The same spot: beside the same placed item, on the same side.
function M.sameSpot(a, b)
    return a ~= nil and b ~= nil and a.side == b.side and flat(a.of, b.of) < 1 and math.abs(a.of.z - b.of.z) < 1
end

-- REACH_Z: the aim may be this far above or below a placed item (the floor beside it).
-- STICKY: the spot snapped to last pass counts this much nearer, so the preview never flickers between two spots.
M.REACH_Z, M.STICKY = 250, 10

-- The spot to snap to, for the point the player aims at: of the free spots beside the placed items of the kind, the
-- one nearest to the aim, at most `reach` cm from it (the Snap distance setting). The distance is measured to the
-- spot at the item's plain spacing, so a spot being stepped out (extra) stays in reach. A spot is taken when a placed
-- item of the kind stands on it. current: the spot snapped to last pass, or nil. extra: as for spots. refused: spots
-- the game would not take here (skipped). Returns a spot or nil (place freely).
function M.choose(aim, items, sp, reach, current, extra, refused)
    local taken = math.min(sp.x, sp.y) / 2
    local best, bestD = nil, reach
    for _, n in ipairs(items) do
        if math.abs(aim.z - n.z) <= M.REACH_Z then
            local plain = M.spots(n, sp)
            for i, spot in ipairs(M.spots(n, sp, extra)) do
                local d = flat(plain[i], aim)
                if M.sameSpot(spot, current) then d = d - M.STICKY end
                if d < bestD then
                    local free = true
                    for _, m in ipairs(items) do
                        if flat(spot, m) < taken and math.abs(spot.z - m.z) < 100 then free = false break end
                    end
                    for _, r in ipairs(refused or {}) do
                        if M.sameSpot(spot, r) then free = false break end
                    end
                    if free then best, bestD = spot, d end
                end
            end
        end
    end
    return best
end

-- Finding the spacing the game accepts on one side of a kind of item. The game's placement check also looks at
-- collision shapes and corner probes that differ from item to item (a hidden box on chests, the animated model on
-- wind turbines, corner probes past the model on water cisterns), so the mod asks the game instead of guessing:
-- each time a snapped preview has settled, the game's verdict is judged here. side = { extra, confirmed, start }.
-- verdict: true (the game accepts the preview where it stands), false (it refuses), nil (unknown).
-- Returns 'wait', 'ok', 'step' (side.extra grew by STEP_OUT: try farther out) or 'skip' (this spot is not placeable;
-- side.extra is back to what it was before this spot).
-- A side the game has accepted once is never stepped again: a later refusal is about that spot (a wall, an edge),
-- not the spacing. CAP: how far a side may step out from the start, as a share of the spacing (at least 30 cm).
-- The caller only asks when nothing but items of the kind is in the way (main.lua checks that first).
M.STEP_OUT, M.CAP = 5, 0.25
function M.judge(side, verdict, spacing)
    if verdict == nil then return 'wait' end
    if verdict then
        side.confirmed, side.start = true, nil
        return 'ok'
    end
    if side.confirmed then return 'skip' end
    side.start = side.start or side.extra
    if side.extra + M.STEP_OUT - side.start > math.max(30, spacing * M.CAP) then
        side.extra, side.start = side.start, nil
        return 'skip'
    end
    side.extra = side.extra + M.STEP_OUT
    return 'step'
end

-- Stepping out stopped before the game answered (the player aimed elsewhere, switched item, held the free key, or the
-- game's rules changed): the side goes back to where it was before, so only a finished search is ever kept.
function M.abandon(side)
    if side.start then side.extra, side.start = side.start, nil end
end

-- The change to make to the game's position offset this pass, to bring the preview at p onto the spot. The game
-- glides the preview toward its spot plus the offset (44 % of the way per frame, measured), so the offset closes
-- only part of the remaining distance per pass: together they settle in a few tenths of a second without
-- overshooting far.
M.GAIN = 0.35
function M.steer(p, spot)
    return { x = (spot.x - p.x) * M.GAIN, y = (spot.y - p.y) * M.GAIN, z = (spot.z - p.z) * M.GAIN }
end

-- ---- snapping to the building grid, with no neighbour -----------------------------------------------------------------
-- A tile is { x, y, yaw }: its middle and its grid's angle. Its own frame has x along the yaw and y a quarter turn on from
-- it (the game's yaw turns x toward y: a character looking along x has y on their right). `size` is a tile's side (512 cm). A tile has nine points: the middle, the middle of
-- each side and each corner, named by (i, j) with i and j each -1, 0 or 1 along the tile's x and y; the same nine points
-- are on an item's bounding box. Aimed at a point, the item's own point (the same i, j) goes on it.

-- A world point in the tile's frame, and back.
function M.toTile(t, p)
    local r = math.rad(t.yaw)
    local c, s = math.cos(r), math.sin(r)
    local dx, dy = p.x - t.x, p.y - t.y
    return { x = dx * c + dy * s, y = -dx * s + dy * c }
end
function M.fromTile(t, q)
    local r = math.rad(t.yaw)
    local c, s = math.cos(r), math.sin(r)
    return { x = t.x + q.x * c - q.y * s, y = t.y + q.x * s + q.y * c }
end

-- ZONE_STICKY: the aim must go this far (cm) past the line between two points to change point, so a shaking hand on
-- that line never flickers.
M.ZONE_STICKY = 12
local function axisZone(t, prev, half)
    local s = M.ZONE_STICKY
    if prev == 1 and t > half - s then return 1 end
    if prev == -1 and t < -half + s then return -1 end
    if prev == 0 and math.abs(t) <= half + s then return 0 end
    if t > half then return 1 elseif t < -half then return -1 end
    return 0
end

-- The point of the tile the aim q (tile frame) is nearest to: i, j. Points are size / 2 apart, so the lines between
-- them are at size / 4 and the corners, sides and middle get a quarter, a half and a quarter of the tile. prev:
-- { i, j } of the last pass on this tile, or nil.
function M.zone(q, size, prev)
    local half = size / 4
    return axisZone(q.x, prev and prev.i, half), axisZone(q.y, prev and prev.j, half)
end

-- The box turned by rel degrees about the item's origin, as a box in the tile's frame, relative to that origin.
function M.turnBox(box, rel)
    local r = math.rad(rel)
    local c, s = math.cos(r), math.sin(r)
    local out = { x0 = math.huge, x1 = -math.huge, y0 = math.huge, y1 = -math.huge }
    for _, px in ipairs({ box.x0, box.x1 }) do
        for _, py in ipairs({ box.y0, box.y1 }) do
            local x, y = px * c - py * s, px * s + py * c
            out.x0, out.x1 = math.min(out.x0, x), math.max(out.x1, x)
            out.y0, out.y1 = math.min(out.y0, y), math.max(out.y1, y)
        end
    end
    return out
end

-- Where the item's origin goes (tile frame, from the tile's middle) to put its point (i, j) on the tile's. The box is the
-- item's, already turned to the tile's frame (turnBox). An item's middle is its box's middle, not its origin.
function M.anchor(box, i, j, size)
    local function pick(lo, hi, k) if k > 0 then return hi elseif k < 0 then return lo end return (lo + hi) / 2 end
    return { x = i * size / 2 - pick(box.x0, box.x1, i), y = j * size / 2 - pick(box.y0, box.y1, j) }
end

-- The item's origin in the world: its point (i, j) on the tile's, then moved by off (tile frame), for an item of box
-- (its own axes) at yaw.
function M.gridSpot(t, i, j, box, yaw, size, off)
    local a = M.anchor(M.turnBox(box, yaw - t.yaw), i, j, size)
    local p = M.fromTile(t, { x = a.x + (off and off.x or 0), y = a.y + (off and off.y or 0) })
    return { x = p.x, y = p.y, yaw = yaw }
end

-- Which tile axis is the character's top and bottom: the one the camera looks along (the other is left and right).
-- 'x' or 'y'; prev is kept while the camera is within about 5 degrees of the diagonal.
function M.forwardAxis(camYaw, gridYaw, prev)
    local r = math.rad(camYaw - gridYaw)
    local fx, fy = math.abs(math.cos(r)), math.abs(math.sin(r))
    if fx > fy + 0.1 then return 'x' elseif fy > fx + 0.1 then return 'y' end
    return prev or 'x'
end

-- What the player calls a point of the tile: "top" is the side furthest from the character (the way the camera looks, to the
-- nearest quarter turn of the grid), "bottom" the nearest, then "left" and "right" as the character sees them, and
-- "middle". "top right" is a corner, "top" a side.
function M.pointName(i, j, camYaw, gridYaw)
    local n = math.floor((camYaw - gridYaw) / 90 + 0.5) % 4
    local fx, fy = ({ 1, 0, -1, 0 })[n + 1], ({ 0, 1, 0, -1 })[n + 1]
    local depth, side = i * fx + j * fy, j * fx - i * fy
    local v = depth > 0 and 'top' or depth < 0 and 'bottom' or nil
    local h = side > 0 and 'right' or side < 0 and 'left' or nil
    if v and h then return v .. ' ' .. h end
    return v or h or 'middle'
end

-- Looking for the spot nearest to the tile's point (i, j) that nothing blocks, one STEP at a time. The caller asks `blocked`
-- of each offset (tile frame, from the flush spot) this proposes:
--   - From the flush spot, away from the aimed corner or side (a corner: diagonally, one step along both axes; a side: one
--     step straight in) until it is free, giving up CAP cm from the flush spot.
--   - A corner then comes back toward the side on `first` ('x' or 'y': the character's top or bottom) one step at a time
--     until the next step is blocked (that step is not kept), and then the same toward the other side.
-- Usage: local step = snap.search(i, j, first); local kind, v = step() ('ask', offset); then
-- kind, v = step(isBlocked) until kind is 'done': v is the offset, or false when nothing within CAP is free.
M.SEARCH_STEP, M.SEARCH_CAP = 5, 256
function M.search(i, j, first)
    local step, cap = M.SEARCH_STEP, M.SEARCH_CAP
    return coroutine.wrap(function()
        local function blocked(off) return coroutine.yield('ask', off) end
        local d = 0
        while blocked({ x = -i * d, y = -j * d }) do
            d = d + step
            if d > cap then return 'done', false end
        end
        local off = { x = -i * d, y = -j * d }
        if i ~= 0 and j ~= 0 then
            for _, axis in ipairs(first == 'y' and { 'y', 'x' } or { 'x', 'y' }) do
                local toward = axis == 'x' and i or j
                while off[axis] ~= 0 do
                    local try = { x = off.x, y = off.y }
                    try[axis] = try[axis] + toward * step
                    if blocked(try) then break end
                    off = try
                end
            end
        end
        return 'done', off
    end)
end

return M
