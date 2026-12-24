-- Who goes through which portal: the decision of one poll, with no UE4SS calls (tests/travel_test.lua). teleport.lua polls the player's
-- position and asks this whether the step from the last position to this one went through a working portal, and where it comes out.
-- A portal here is a record of consoles.lua / world.lua: { id, gate (frame.lua gate: the way it faces is its FRONT), colour ('green'
-- when it works), built, chosen, map... } (network.lua).
local here = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/[^/]+$') or '.'
local G = dofile(here .. '/gate.lua')
local N = dofile(here .. '/network.lua')
local T = {}

T.OUT = 130        -- cm: the traveller comes out this far from the destination's plane, on its front (the frame's face is 59 cm from the plane)
T.CLEAR = 170      -- cm: a traveller that has just arrived crosses again only after being this far from the plane it came out of...
T.DELAY = 1.5      -- ...and after this many seconds
T.SAY = 3         -- seconds: a red shield says why it does not work at most this often
T.JUMP = 5000      -- cm: a step longer than this is a fast travel or a respawn, not a walk through a gate
T.MARGIN = 60      -- cm: a vehicle comes out this much further than its own size (its largest half-extent), so it stands clear of the plane
T.EXTRA = { 0, 60, 120, 200 } -- cm further out along the front when the exact spot is refused (something stands there)
T.LOW = 0.7        -- the middle of a vehicle comes out at least this much of its half-height over the floor (standing, a Regis Tank's middle is at 0.74, a bike's at 1)
T.LOAD_DROP = 300 -- cm: a load the game let go of is put at least this far under its Carrier (a free Scout 300 cm under a hovering Carrier was grabbed, probe 49; a load
                  -- that hung snug has its pivot 0 cm from the Carrier's, and two free bodies cannot share a place)
T.LOAD_CLEAR = 100 -- cm: a Carrier comes out high enough that its deepest load is this far above the floor
T.NEAR = 2500      -- cm: a pass this far outside an opening is logged as a near miss
T.SPEED = 100      -- cm/s: a vehicle slower than this keeps no speed to turn

-- How far from the destination's plane a traveller of this size comes out: a player on foot `T.OUT`, a vehicle its largest half-extent plus a margin
-- (when that is more), so its body does not stand in the frame.
function T.out(radius)
    return math.max(T.OUT, (radius or 0) + T.MARGIN)
end

-- How much higher than `z` a Carrier with loads ({ dz }: a load's pivot over the Carrier's, cm) comes out over the ground `floor`: its loads hang LOAD_DROP or more
-- under it and must not be in the ground.
function T.loadLift(loads, z, floor)
    local drop = 0
    for _, l in ipairs(loads or {}) do drop = math.max(drop, -math.min(l.dz or 0, -T.LOAD_DROP)) end
    if drop == 0 then return 0 end
    return math.max(0, drop + T.LOAD_CLEAR - (z - floor))
end

-- The spots to try, in this order, for a traveller that comes out of gate `g` at `at` ({ x, y, z }): that spot, then further out along the front, then the same
-- in the middle of the opening (who crossed at one side comes out at that side, where something can stand beside the portal). A list of { x, y, z, how }; `how` says
-- for the log which spot it is, nil for the exact one. `half` is a vehicle's half-height: one that went in low, on a slope, does not come out inside the floor.
function T.spots(at, g, half)
    local z = half and math.max(at.z, g.z + T.LOW * half) or at.z
    local lx, ly = -g.fy, g.fx -- along the gate, as gate.lua G.arrive
    local across = (at.x - g.x) * lx + (at.y - g.y) * ly
    local list = {}
    for _, extra in ipairs(T.EXTRA) do list[#list + 1] = { x = at.x + g.fx * extra, y = at.y + g.fy * extra, z = z, how = extra > 0 and 'a spot further out' or nil } end
    if math.abs(across) > 1 then
        for _, extra in ipairs(T.EXTRA) do
            list[#list + 1] = { x = at.x - lx * across + g.fx * extra, y = at.y - ly * across + g.fy * extra, z = z, how = 'the middle of the opening' .. (extra > 0 and ', further out' or '') }
        end
    end
    return list
end

-- A horizontal vector (x, y) turned by `turn` degrees the way a facing turns (Unreal's yaw: from +X toward +Y): returns x, y.
function T.rotate(x, y, turn)
    local a = math.rad(turn)
    local c, s = math.cos(a), math.sin(a)
    return x * c - y * s, x * s + y * c
end

-- Where a vehicle's pivot goes so that its body's middle comes out at `arrival` (a G.arrive result): the pivot's offset from the middle
-- (ox, oy, oz) is turned with the vehicle. Returns x, y, z.
function T.pivot(arrival, ox, oy, oz)
    local rx, ry = T.rotate(ox, oy, arrival.turn)
    return arrival.x + rx, arrival.y + ry, arrival.z + oz
end

-- The trip made by the step `prev` -> `cur` (positions { x, y, z } of the middle of the traveller), or nil.
--   portals   every portal (see above); only those whose shield is green take anyone
--   state     { id, untilTime }: the portal the traveller last came out of (a plain table the caller keeps; it is set by T.arrived)
--   now       seconds (real time)
--   out       how far from the destination's plane it comes out (T.out; default T.OUT)
--   slack     cm of leeway above and below the opening for the middle of a big vehicle (gate.lua G.cross; default 0)
-- Returns { from, to, cross, arrival = { x, y, z, turn } }; `turn` is what to add to the traveller's facing.
function T.step(portals, prev, cur, state, now, out, slack)
    if (cur.x - prev.x) ^ 2 + (cur.y - prev.y) ^ 2 + (cur.z - prev.z) ^ 2 > T.JUMP ^ 2 then return nil end
    -- the portal it came out of takes it again once it has been clear of its plane (seen at the last poll, before this step: a step
    -- that crosses the plane ends beside it) and the delay is over
    if state.id and now >= (state.untilTime or 0) then
        for _, p in ipairs(portals) do
            if p.id == state.id and p.gate and math.abs(G.side(p.gate, prev)) >= T.CLEAR then state.id = nil end
        end
    end
    for _, p in ipairs(portals) do
        if p.gate and p.colour == 'green' and G.armed(state, p.id, p.gate, cur, now, T.CLEAR) then
            local cross = G.cross(p.gate, prev, cur, slack)
            if cross then
                local to, state = N.destination(portals, p)
                if to and state == 'ok' and to.gate then
                    return { from = p, to = to, cross = cross, arrival = G.arrive(p.gate, to.gate, cross, out or T.OUT) }
                end
            end
        end
    end
end

-- A red shield the step `prev` -> `cur` went into (a portal that does not work, but whose shield is there to be walked into), or nil. `said` is a
-- table the caller keeps (portal id -> the time it may say why again).
function T.refused(portals, prev, cur, said, now, slack)
    if (cur.x - prev.x) ^ 2 + (cur.y - prev.y) ^ 2 + (cur.z - prev.z) ^ 2 > T.JUMP ^ 2 then return nil end
    for _, p in ipairs(portals) do
        if p.gate and p.colour == 'red' and (said[p.id] or 0) <= now and G.cross(p.gate, prev, cur, slack) then
            said[p.id] = now + T.SAY
            return p
        end
    end
end

-- A pass through the plane of a working portal (a green or red shield) that was outside its opening, but not far outside (T.NEAR cm), or nil: returns
-- the portal and G.plane's result. For the log: it shows where a vehicle that was not taken went through. `said` is the caller's table (portal id
-- -> the time it may say again).
function T.missed(portals, prev, cur, said, now, slack)
    if (cur.x - prev.x) ^ 2 + (cur.y - prev.y) ^ 2 + (cur.z - prev.z) ^ 2 > T.JUMP ^ 2 then return nil end
    for _, p in ipairs(portals) do
        local key = p.id .. '#miss'
        if p.gate and (p.colour == 'green' or p.colour == 'red') and (said[key] or 0) <= now then
            local c = G.plane(p.gate, prev, cur)
            if c and not G.cross(p.gate, prev, cur, slack) and math.abs(c.across) <= p.gate.half + T.NEAR
                and c.up >= -T.NEAR and c.up <= p.gate.height + T.NEAR then
                said[key] = now + T.SAY
                return p, c
            end
        end
    end
end

-- The traveller came out of trip.to: it may not go through that portal again until it is clear of it.
function T.arrived(state, trip, now)
    state.id, state.untilTime = trip.to.id, now + T.DELAY
end

return T
