-- Walking, riding or flying through a portal gate: the crossing test and the arrival. No UE4SS calls (tests/gate_test.lua).
--
-- A gate is { x, y, z (the floor point in its middle), fx, fy (the horizontal unit vector it faces), half (half the width
-- of the opening, cm), height (cm), yaw (the degrees the facing vector points at) }; see frame.lua `gate`. Positions are
-- { x, y, z } of the thing that moves (a walking player's z is the middle of the capsule: about 90 cm over the floor).
-- The method is the one measured live on 2026-12-11 (MODDING-NOTES, "Walk-through gates"): the segment between two
-- polled positions is tested against the gate's plane, so a fast mover cannot skip a thin gate between two polls.
local G = {}

-- Which side of the gate's plane a point is on, in cm (positive: the way the gate faces).
function G.side(g, p)
    return (p.x - g.x) * g.fx + (p.y - g.y) * g.fy
end

-- Where the segment prev -> cur crosses the gate's plane, wherever on the plane, or nil: { dir = +1 (from behind to the front) or -1, x, y, z
-- (where it crossed), across (cm along the gate from its middle, positive along (-fy, fx)), up (cm over the floor) }. A segment that only touches
-- the plane (a side of 0) is not a crossing.
function G.plane(g, prev, cur)
    local d0, d1 = G.side(g, prev), G.side(g, cur)
    if (d0 > 0) == (d1 > 0) or d0 == 0 or d1 == 0 then return nil end
    local t = d0 / (d0 - d1)
    local x = prev.x + (cur.x - prev.x) * t
    local y = prev.y + (cur.y - prev.y) * t
    local z = prev.z + (cur.z - prev.z) * t
    local across = (x - g.x) * -g.fy + (y - g.y) * g.fx -- along the gate, positive along (-fy, fx)
    return { dir = d1 > d0 and 1 or -1, x = x, y = y, z = z, across = across, up = z - g.z }
end

-- The crossing of the segment prev -> cur through the gate's opening, or nil: G.plane's result when it is inside the opening. `slack` (cm, default 0)
-- lets the middle of a big vehicle be that far above or below the opening (its body reaches into it): `up` is then held to the opening's height,
-- and `rawUp` is where it really was.
function G.cross(g, prev, cur, slack)
    local c = G.plane(g, prev, cur)
    if not c then return nil end
    slack = slack or 0
    if math.abs(c.across) > g.half or c.up < -slack or c.up > g.height + slack then return nil end
    c.rawUp = c.up
    c.up = math.min(math.max(c.up, 0), g.height)
    return c
end

-- Where something that crossed gate `from` (a G.cross result) comes out of gate `to`: always on the FRONT side of `to`, the side its console
-- points to (the user, 2026-12-11), however it went in. It keeps its place in the opening (across, up) and stands `out` cm clear of the
-- plane (so the arrival is not a crossing back). `out` is the caller's, per traveller: half its length along the gate's normal plus a
-- margin (a Carrier Ornithopter's pivot 120 cm past the plane leaves most of its body in the frame, and TeleportTo refuses a move that
-- ends inside something). It comes out walking away from the portal: `turn` is the degrees to add to its facing, so that what went through
-- `from` the way the gate faces (dir 1) leaves along `to`'s front, and what went through the other way (dir -1) is turned round to leave
-- the same way. Returns { x, y, z, turn }.
function G.arrive(from, to, cross, out)
    local across = cross.across
    -- the opening of `to` can be narrower: keep the same share of the width
    if to.half < from.half then across = across * to.half / from.half end
    local lx, ly = -to.fy, to.fx -- along `to`, the same sense as `across`
    return {
        x = to.x + lx * across + to.fx * out,
        y = to.y + ly * across + to.fy * out,
        z = to.z + cross.up,
        turn = to.yaw - from.yaw + (cross.dir < 0 and 180 or 0),
    }
end

-- A mover that has just arrived may not cross again until it has been `clear` cm from the arrival gate's plane (and,
-- before that, `untilTime`). state = { id = <the arrival portal's id>, untilTime = <seconds> }: a plain table kept by the
-- caller. It is keyed by the portal's id, not the gate table, because frame.gate builds a new table on every scan.
function G.armed(state, id, g, p, now, clear)
    if state.id ~= id then return true end
    if now < (state.untilTime or 0) then return false end
    return math.abs(G.side(g, p)) >= clear
end

return G
