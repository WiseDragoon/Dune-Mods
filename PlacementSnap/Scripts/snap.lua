-- Placement Snap geometry and steering. No UE4SS calls, so tests/snap_test.lua runs it with plain lua5.4.
--
-- Angles are the game's yaw in degrees. Points are { x, y, z } in cm, world axes. A placed item is
-- { x, y, z, yaw } (its actor's location and yaw).
local M = {}

-- a - b, wrapped to [-180, 180).
function M.diff(a, b) return (a - b + 180) % 360 - 180 end

-- The 45-degree step of a building's grid nearest to yaw, so 0/90/180/270 line up with its walls (the Elevator's
-- floors.roundYaw). In [0, 360).
function M.roundYaw(yaw, gridYaw)
    return (gridYaw + math.floor((yaw - gridYaw) / 45 + 0.5) * 45) % 360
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

return M
