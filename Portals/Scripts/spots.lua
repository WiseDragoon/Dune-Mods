-- Where a pillar may stand: pure geometry, no UE4SS calls (tests/spots_test.lua runs it anywhere, lua5.4). The preview
-- (Scripts/preview.lua) asks it for the spot the crosshair means and steers the game's preview there; the placement gate
-- (WiseCore's placementGate) is open only on such a spot, so anywhere else the game's own check refuses the piece.
--
-- Spots, in order of preference:
--   stack   exactly one storey (cfg.pillarHeight) above the foot of a pillar that has none on top, when the crosshair's
--           line of sight passes within cfg.grab of that pillar's axis, at its height (the player aims AT the pillar);
--   floor   one of the 5 spots of the floor tile under the crosshair (its 4 corners and its middle), or the 4 of a triangle floor
--           (its 3 corners and its middle): the nearest free one.
-- A pillar is { x, y, z, yaw } (its foot, cm; yaw in degrees); a frame (the floor tile) is { x, y, yaw } (its middle), with
-- tri = { x, y, yaw } too when the floor under the crosshair is a triangle (then the spots are the triangle's: 3 corners and the middle).
-- The view is { ray = { x, y, z, dx, dy, dz } (the camera and its unit direction), reach = how far the line of sight
-- goes before it hits something (cm), aim = { x, y, z } (where it hits a floor, or nil), frame = the tile under aim (or nil) }.
local S = {}

S.DEFAULTS = {
    tile = 512,          -- a floor tile's side (cm)
    pillarHeight = 384,  -- one pillar piece, one storey (cm)
    grab = 90,           -- the line of sight passes this close to a pillar's axis (cm): the pillar is aimed at
    slack = 80,          -- ... at a height up to this far outside the pillar's (cm), and the line of sight may end this far (sideways) before its axis
    skin = 80,           -- a hit this close to a pillar's axis (sideways) is a hit on the pillar: its box reaches 50 cm from the axis on a face, 70 at a corner
    occupied = 30,       -- a spot is taken when a pillar's foot is this close to it (cm)
    arcSkin = 90,        -- a hit this close to an arc's axis (sideways) is a hit on the arc: its box is 120 cm square
    arcHeight = 120,     -- an arc is this tall over its resting plane (cm)
    arcSide = 30,        -- a hit on an arc this far from its axis (sideways) is on its side, not its top or end: the arc turns that way
    arcStick = 0.25,     -- an arc's side stays while the crosshair is within this (cosine) of the better side: about 15 degrees past the diagonal
    arcStickAlong = 60,  -- the end an arc goes on from stays while the crosshair is within this (cm) of the arc's middle on the other side
    arcStickLat = 15,    -- straight or turned stays while the crosshair is within this (cm) of the line that decides it
    maxPillars = 10,     -- pieces in one stack at most
    tolPos = 2.0,        -- the preview is on its spot within this (cm) ...
    tolYaw = 1.0,        -- ... and this (degrees) ...
    tolTilt = 1.0,       -- ... and tilted no more than this (degrees): the gate opens
    holdPos = 5.0,       -- once open, it stays open while the preview is within this (cm), 3 degrees round, 3 degrees tilted: the
    holdAngle = 3.0,     -- game's preview follows the crosshair, and a sway of the player's camera moves it a few cm (measured 2026-12-11)
    inset = 20,          -- a floor spot's floor is looked at this far from the spot, toward the tile's middle (cm): a corner is on the edge
    flat = 0.98,         -- the floor's normal points up at least this much
    recheck = 0.25,      -- what is on a spot is looked at again this often (s)
    grace = 0.3,         -- a spot is kept this long (s) when the crosshair slips off it: the preview does not jump away and back
    k = 0.70,            -- the game's preview closes this share of the gap to its target each frame (fitted on 33 frames, 2026-12-11)
    prior = 1000,        -- the game's own spot is within this of where the camera's line of sight hits (cm; it lags a sweep by a frame: 240 cm seen when the aim slid off a pillar); a worked-out one farther off is wrong (the runaway's first frames were 2200 off)
    jump = 60,           -- the camera's hit point moved more than this (cm) since the last frame: the aim is moving, G moves with it
    relock = 6,          -- after this many frames of worked-out spots that are not, the worked-out one is trusted again
    settle = 3,          -- the preview must stand on its spot this many frames in a row before the gate opens
}

local function dist2(ax, ay, bx, by) local dx, dy = ax - bx, ay - by return dx * dx + dy * dy end
local function with(cfg) -- a partial configuration (a test's) falls back on the defaults for the rest
    if not cfg then return S.DEFAULTS end
    if getmetatable(cfg) == nil then setmetatable(cfg, { __index = S.DEFAULTS }) end
    return cfg
end

-- The 5 spots of a floor tile: its middle and its 4 corners, turned with the tile.
function S.floorSpots(frame, cfg)
    cfg = with(cfg)
    local h, c, s = cfg.tile / 2, math.cos(math.rad(frame.yaw)), math.sin(math.rad(frame.yaw))
    local spots = {}
    for _, o in ipairs({ { 0, 0, 'center' }, { h, h, 'corner' }, { -h, h, 'corner' }, { h, -h, 'corner' }, { -h, -h, 'corner' } }) do
        spots[#spots + 1] = { x = frame.x + o[1] * c - o[2] * s, y = frame.y + o[1] * s + o[2] * c, yaw = frame.yaw, kind = o[3],
            fx = frame.x, fy = frame.y } -- fx, fy: the tile's middle
    end
    return spots
end

-- The 4 spots of a triangle floor (equilateral, cfg.tile a side; tri = { x, y, yaw }: its middle, the same as the middle of its
-- 3 corners, and the way it is turned): its middle and its 3 corners. As the game's triangle floors are (the Elevator measured 128
-- neighbours to 0.01 cm, 2026-12-09), its apex points to the model's -Y, so turned by yaw the corners are the apex and the two
-- ends of the base, circumradius tile / sqrt 3 from the middle.
function S.triSpots(tri, cfg)
    cfg = with(cfg)
    local R = cfg.tile / math.sqrt(3)
    local c, s = math.cos(math.rad(tri.yaw)), math.sin(math.rad(tri.yaw))
    local spots = { { x = tri.x, y = tri.y, yaw = tri.yaw, kind = 'center', fx = tri.x, fy = tri.y } }
    for _, o in ipairs({ { 0, -R }, { -cfg.tile / 2, R / 2 }, { cfg.tile / 2, R / 2 } }) do
        spots[#spots + 1] = { x = tri.x + o[1] * c - o[2] * s, y = tri.y + o[1] * s + o[2] * c, yaw = tri.yaw, kind = 'corner',
            fx = tri.x, fy = tri.y }
    end
    return spots
end

-- Is a pillar's foot at (x, y, z), within cfg.occupied each way?
function S.taken(pillars, x, y, z, cfg)
    cfg = with(cfg)
    for _, p in ipairs(pillars) do
        if dist2(p.x, p.y, x, y) <= cfg.occupied ^ 2 and math.abs(p.z - z) <= cfg.occupied then return true end
    end
    return false
end

-- How far the line of sight passes from the axis of a stack of `pieces` pillars (cm, sideways; pillar = its lowest piece), or
-- nil when it does not pass it. Two ways to be aimed at:
--   the line of sight ends ON the stack: view.hit is within cfg.skin of the axis, at the stack's height (cfg.slack more each way);
--   or it passes the axis in front of the camera, at the stack's height, and does not end more than cfg.slack (sideways) before it
--   (the aimed-at pillar's own box is in the way, and the ghost, which the line ignores, is not).
-- The sideways distance is what counts: along a line pitched up by 60 degrees the pillar's 50 cm skin is 100 cm of line (the
-- first version compared the line's length and refused every aim at the 3rd pillar and above, found 2026-12-11).
function S.pass(view, pillar, cfg, pieces)
    cfg = with(cfg)
    local top = pillar.z + (pieces or 1) * cfg.pillarHeight
    local h = view.hit
    if h and dist2(h.x, h.y, pillar.x, pillar.y) <= cfg.skin ^ 2 and h.z >= pillar.z - cfg.slack and h.z <= top + cfg.slack then
        return math.sqrt(dist2(h.x, h.y, pillar.x, pillar.y))
    end
    local r = view.ray
    local flat = r.dx * r.dx + r.dy * r.dy
    if flat < 1e-9 then return nil end -- straight up or down: it never passes a vertical axis sideways
    local t = ((pillar.x - r.x) * r.dx + (pillar.y - r.y) * r.dy) / flat
    if t < 0 or (t - (view.reach or math.huge)) * math.sqrt(flat) > cfg.slack then return nil end
    local z = r.z + t * r.dz
    if z < pillar.z - cfg.slack or z > top + cfg.slack then return nil end
    return math.sqrt(dist2(r.x + t * r.dx, r.y + t * r.dy, pillar.x, pillar.y))
end

-- The pillars with none on top of them.
local function tops(pillars, cfg)
    local list = {}
    for _, p in ipairs(pillars) do
        if not S.taken(pillars, p.x, p.y, p.z + cfg.pillarHeight, cfg) then list[#list + 1] = p end
    end
    return list
end

-- The stack p tops: how many pieces, from the bottom up to p, and the foot of the lowest (as it stands).
local function stackOf(pillars, p, cfg)
    local n, low = 1, p
    while n <= cfg.maxPillars do
        local under
        for _, q in ipairs(pillars) do
            if dist2(q.x, q.y, low.x, low.y) <= cfg.occupied ^ 2 and math.abs(q.z - (low.z - cfg.pillarHeight)) <= cfg.occupied then under = q break end
        end
        if not under then break end
        n, low = n + 1, under
    end
    return n, low.z
end

-- Why the line of sight means no stack, for the log: 'no stack aimed at' and the numbers (the stack it passes closest to, and what
-- S.pass looks at); nil when it passes none within 3 m.
function S.explain(view, pillars, cfg)
    cfg = with(cfg)
    local r = view.ray
    local flat = r and (r.dx * r.dx + r.dy * r.dy) or 0
    if flat < 1e-9 then return nil end
    local best, bestGap
    for _, p in ipairs(pillars) do
        if not S.taken(pillars, p.x, p.y, p.z + cfg.pillarHeight, cfg) then
            local n, foot = stackOf(pillars, p, cfg)
            local t = ((p.x - r.x) * r.dx + (p.y - r.y) * r.dy) / flat
            local gap = math.sqrt(dist2(r.x + t * r.dx, r.y + t * r.dy, p.x, p.y))
            if t > 0 and gap < 300 and (not bestGap or gap < bestGap) then
                best, bestGap = string.format('the stack at %.0f, %.0f (%d high): the line of sight passes %.0f cm from its axis, %.0f cm along the line '
                    .. '(it ends at %.0f; the hit is %s), %.0f cm up from its foot', p.x, p.y, n, gap, t, view.reach or -1,
                    view.hit and string.format('%.0f cm from the axis', math.sqrt(dist2(view.hit.x, view.hit.y, p.x, p.y))) or 'nowhere',
                    r.z + t * r.dz - foot), gap
            end
        end
    end
    if best then return 'no stack aimed at', best end
end

-- The spot the view means, or nil: { x, y, z, yaw, kind = 'stack' | 'center' | 'corner', below = the pillar under a stack spot }.
-- held: the stack spot the preview is on now (or nil). The preview stands on top of its stack, and a player aims at it as much as at
-- the pillars: its height counts as part of the stack, so aiming at the preview keeps the spot.
function S.choose(view, pillars, cfg, held, turns)
    cfg = with(cfg)
    local best, bestGap = nil, cfg.grab
    for _, p in ipairs(tops(pillars, cfg)) do
        local n, foot = stackOf(pillars, p, cfg) -- aiming anywhere along a stack means its top
        local pieces = n
        if held and held.below and dist2(held.below.x, held.below.y, p.x, p.y) <= cfg.occupied ^ 2
            and math.abs(held.below.z - p.z) <= cfg.occupied then pieces = n + 1 end
        local gap = n < cfg.maxPillars and S.pass(view, { x = p.x, y = p.y, z = foot }, cfg, pieces)
        if gap and gap <= bestGap then best, bestGap = p, gap end
    end
    if best then
        local n, foot = stackOf(pillars, best, cfg) -- from the lowest pillar's height, so a few cm off in one piece do not add up
        return { x = best.x, y = best.y, z = foot + n * cfg.pillarHeight, yaw = best.yaw, kind = 'stack', below = best }
    end
    if view.aim and view.frame then
        local pick, pickD = nil, math.huge
        for _, spot in ipairs(view.frame.tri and S.triSpots(view.frame.tri, cfg) or S.floorSpots(view.frame, cfg)) do
            local d = dist2(spot.x, spot.y, view.aim.x, view.aim.y)
            if d < pickD and not S.taken(pillars, spot.x, spot.y, view.aim.z, cfg) then pick, pickD = spot, d end
        end
        if pick then
            pick.z = view.aim.z
            -- a triangle floor has three directions a portal can run (its edges, 60 degrees apart): the player turns the pillar with alt + wheel, and
            -- `turns` counts the clicks. A square is the same turned a quarter, so its pillar keeps the tile's yaw.
            if view.frame.tri and turns then pick.yaw = S.turn(view.frame.tri.yaw + 60 * (turns % 3), 0) end
            return pick
        end
    end
    return nil
end

-- ---- arcs -------------------------------------------------------------------------------------------------------
-- An arc is { x, y, z, yaw }: the middle of its bottom face (it lies on a plane, z) and the way it lies. It is one tile long and rests
-- on the top of a stack of pillars, or goes on from the end of another arc (straight on, or turned a quarter either way). Its spots
-- are the arcs one tile long that start at an anchor (the middle of a stack's top, or an arc's end) and lie along the grid.
local function arcSpot(ax, ay, z, yaw, cfg)
    local r, h = math.rad(yaw), cfg.tile / 2
    return { x = ax + math.cos(r) * h, y = ay + math.sin(r) * h, z = z, yaw = S.turn(yaw, 0), kind = 'arc' }
end

-- The two ends of an arc: { x, y, out = the way a straight arc would go on }.
local function arcEnds(a, cfg)
    local r, h = math.rad(a.yaw), cfg.tile / 2
    return { { x = a.x + math.cos(r) * h, y = a.y + math.sin(r) * h, out = a.yaw }, { x = a.x - math.cos(r) * h, y = a.y - math.sin(r) * h, out = a.yaw + 180 } }
end

-- Is there an arc on this spot already? (the same middle, height and line; an arc has no front: 0 and 180 degrees are one line)
function S.arcTaken(arcs, spot, cfg)
    cfg = with(cfg)
    for _, a in ipairs(arcs or {}) do
        local d = (a.yaw - spot.yaw) % 180
        if dist2(a.x, a.y, spot.x, spot.y) <= cfg.occupied ^ 2 and math.abs(a.z - spot.z) <= cfg.occupied and math.min(d, 180 - d) <= 2 then return true end
    end
    return false
end

-- The first free spot from the anchor, trying the directions in order (yaws, best first); nil when all are taken.
local function firstFree(arcs, ax, ay, z, yaws, cfg)
    for _, yaw in ipairs(yaws) do
        local spot = arcSpot(ax, ay, z, yaw, cfg)
        if not S.arcTaken(arcs, spot, cfg) then
            spot.from = { x = ax, y = ay }
            return spot
        end
    end
end

-- The directions (yaws) listed so that `held` (the spot kept from the last frames, or nil) comes first when it is one of them, free, and
-- still within cfg.arcStick of the best one by `score`: the crosshair sliding over a pillar's edge or an arc's middle must not make the
-- preview jump to the other side and back.
local function holdFirst(yaws, held, near, score, cfg)
    if not (held and held.from and near(held.from)) then return yaws end
    for i, yaw in ipairs(yaws) do
        if math.abs(S.turn(yaw, held.yaw)) < 1 then
            if i > 1 and score(yaw) >= score(yaws[1]) - cfg.arcStick then
                local list = { yaw }
                for j, y in ipairs(yaws) do if j ~= i then list[#list + 1] = y end end
                return list
            end
            return yaws
        end
    end
    return yaws
end

-- The spot the view means for an ARC, or nil. The player aims at the pillar stack (or the arc) the new arc is to hang on:
--   a stack: the arc starts on its top, toward the face aimed at (the side of the pillar the crosshair is on, or, when the line only passes
--            the pillar, the side that faces the camera); a side already taken gives the next nearest;
--   an arc:  it goes on from the nearer end of the arc aimed at: turned toward the side hit when the crosshair is on the arc's side, else
--            straight on.
-- held: the spot of the last frames (state.last). It is kept while the aim stays within a margin of where the choice would change.
function S.chooseArc(view, pillars, arcs, cfg, held)
    cfg = with(cfg)
    if held and held.kind ~= 'arc' then held = nil end
    local best, bestGap = nil, math.huge
    for _, p in ipairs(tops(pillars, cfg)) do
        local n, foot = stackOf(pillars, p, cfg)
        local gap = S.pass(view, { x = p.x, y = p.y, z = foot }, cfg, n)
        if gap and gap <= cfg.grab and gap < bestGap then
            local ox, oy
            local h = view.hit
            if h and dist2(h.x, h.y, p.x, p.y) <= cfg.skin ^ 2 and dist2(h.x, h.y, p.x, p.y) > 1 then ox, oy = h.x - p.x, h.y - p.y
            else ox, oy = -view.ray.dx, -view.ray.dy end
            local len = math.sqrt(ox * ox + oy * oy)
            if len > 1e-6 then ox, oy = ox / len, oy / len end
            local function score(yaw) return ox * math.cos(math.rad(yaw)) + oy * math.sin(math.rad(yaw)) end
            local yaws = {}
            for k = 0, 3 do yaws[#yaws + 1] = p.yaw + k * 90 end
            table.sort(yaws, function(a, b) return score(a) > score(b) end)
            local top = foot + n * cfg.pillarHeight
            local free = {}
            for _, yaw in ipairs(yaws) do if not S.arcTaken(arcs, arcSpot(p.x, p.y, top, yaw, cfg), cfg) then free[#free + 1] = yaw end end
            free = holdFirst(free, held, function(f) return dist2(f.x, f.y, p.x, p.y) < 1 and math.abs((held.z or 0) - top) < 1 end, score, cfg)
            local spot = firstFree(arcs, p.x, p.y, top, free, cfg)
            if spot then best, bestGap = spot, gap end
        end
    end
    local h = view.hit
    if h then
        for _, a in ipairs(arcs or {}) do
            local r = math.rad(a.yaw)
            local dx, dy = h.x - a.x, h.y - a.y
            local along, lat = dx * math.cos(r) + dy * math.sin(r), -dx * math.sin(r) + dy * math.cos(r)
            if math.abs(along) <= cfg.tile / 2 + cfg.arcSkin and math.abs(lat) <= cfg.arcSkin and h.z >= a.z - cfg.slack and h.z <= a.z + cfg.arcHeight + cfg.slack
                and math.abs(lat) < bestGap then
                local ends = arcEnds(a, cfg)
                -- the end: the nearer one to the crosshair, but the one held stays while the crosshair is not clearly over the other half
                local which = along >= 0 and 1 or 2
                if held and held.from then
                    for i = 1, 2 do
                        if dist2(held.from.x, held.from.y, ends[i].x, ends[i].y) < 1 and math.abs(held.z - a.z) < 1 and math.abs(along) <= cfg.arcStickAlong then which = i end
                    end
                end
                local end_ = ends[which]
                local toward = a.yaw + (lat >= 0 and 90 or -90) -- the side of the arc the crosshair is on, in the world
                -- side or straight: decided by how far the crosshair is from the arc's axis, with a margin around the line
                local side = math.abs(lat) > cfg.arcSide
                if held and held.from and held.mode and dist2(held.from.x, held.from.y, end_.x, end_.y) < 1
                    and math.abs(math.abs(lat) - cfg.arcSide) <= cfg.arcStickLat then side = held.mode == 'side' end
                local yaws
                if side then yaws = { toward, end_.out, toward + 180 } else yaws = { end_.out, toward, toward + 180 } end
                local spot = firstFree(arcs, end_.x, end_.y, a.z, yaws, cfg)
                if spot then
                    spot.mode = side and 'side' or 'straight'
                    best, bestGap = spot, math.abs(lat)
                end
            end
        end
    end
    return best
end

-- The angle between two directions, -180 to 180.
function S.turn(a, b) return (a - b + 180) % 360 - 180 end

-- Is the preview (cur = { x, y, z, yaw, pitch, roll }) on the spot, upright? Only then may the gate be open: the game builds
-- a piece where its preview stands, tilt and all (a piece placed anywhere came out tilted, the user's screenshot, 2026-12-11).
-- hold: the gate is open already (a wider margin: holdPos, holdAngle).
function S.arrived(spot, cur, cfg, hold)
    cfg = with(cfg)
    local pos, yaw, tilt = cfg.tolPos, cfg.tolYaw, cfg.tolTilt
    if hold then pos, yaw, tilt = cfg.holdPos, cfg.holdAngle, cfg.holdAngle end
    return dist2(spot.x, spot.y, cur.x, cur.y) <= pos ^ 2 and math.abs(spot.z - cur.z) <= pos
        and math.abs(S.turn(spot.yaw, cur.yaw)) <= yaw
        and math.abs(S.turn(cur.pitch or 0, 0)) <= tilt and math.abs(S.turn(cur.roll or 0, 0)) <= tilt
end

-- A floor spot moved `inset` cm toward its tile's middle: where to look for the floor under it (a corner is on the tile's edge,
-- where the floor may end or the trace slips between two pieces).
function S.inset(spot, frame, cfg)
    cfg = with(cfg)
    local dx, dy = frame.x - spot.x, frame.y - spot.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 1e-6 or len <= cfg.inset then return { x = spot.x, y = spot.y, z = spot.z } end
    return { x = spot.x + dx / len * cfg.inset, y = spot.y + dy / len * cfg.inset, z = spot.z }
end

-- ---- steering ---------------------------------------------------------------------------------------------------
-- What the game's preview does, seen in the user's logs (2026-12-11). It has two ways to follow its target, the game's own spot G
-- (where the crosshair is) plus the handler's offset T, and the mod's offset reaches it differently in each:
--   glide  (usual, aim still: 33 frames fitted): p[i+1] = p[i] + 0.70 (G + T[i] - p[i]), T[i] being the offset the mod READ in
--          frame i: the offset written in frame i first counts for p[i+2].
--   snap   (after a big change of the spot, when the crosshair comes down on a floor from a pillar or the sky: ratio 1.00 on
--          dozens of frames): p[i+1] = G + T[i+1], the offset just written, at once.
-- A law that assumed the glide while the game snapped amplified its own error 2.1 times a frame: the offset ran away to 1e100 in
-- 40 frames and the preview flew about (the user: "the previews are not displayed where I am aiming", errors all over).
-- So G is worked out under both hypotheses, the one that explains the preview's last move is believed, and the camera's own hit
-- point (G is within about 15 cm of it when the aim is still) bounds the result. The offset that puts the game's target on the
-- spot is written: in a snap the preview is on the spot a frame later, in a glide it closes in at 70 % a frame.
local AXES = { 'x', 'y', 'z' }

-- A new model of the preview, kept by the caller for as long as the same preview is out.
function S.newModel() return {} end

local function far(a, b) local d = 0 for _, ax in ipairs(AXES) do d = d + (a[ax] - b[ax]) ^ 2 end return math.sqrt(d) end

local function finite(v) return v.x == v.x and v.y == v.y and v.z == v.z and math.abs(v.x) < 1e9 and math.abs(v.y) < 1e9 and math.abs(v.z) < 1e9 end

-- Records this frame (p: the preview's position, T: the offset as read, hit: where the camera's line of sight hits, or nil) and
-- returns G, the game's own spot (nil until there is one). In the first frame the preview is taken to be settled. A second pass in
-- the same game frame (the preview has not moved, the offset is not the one read before) is no new frame: G stays as it was. A
-- frame with a position or offset that is not a number is skipped.
function S.watch(m, p, T, hit, cfg)
    cfg = with(cfg)
    local k = cfg.k
    if not (finite(p) and finite(T)) then return m.G end
    if m.p and m.p.x == p.x and m.p.y == p.y and m.p.z == p.z and (m.T.x ~= T.x or m.T.y ~= T.y or m.T.z ~= T.z) then return m.G end
    local g, regime = {}, 'first'
    if not m.p then
        for _, a in ipairs(AXES) do g[a] = p[a] - T[a] end
        if hit and far(g, hit) > cfg.prior then g, regime = { x = hit.x, y = hit.y, z = hit.z }, 'first?' end -- not settled after all
    elseif hit and m.hit and m.G and far(hit, m.hit) > cfg.jump then
        -- the aim is moving: the game's spot moves with it, and what the preview did says where it WAS (a glide answers a frame late).
        -- G goes along with the hit point (it lags it by a frame at most, so the error is the change of the aim's speed, not its speed).
        for _, a in ipairs(AXES) do g[a] = m.G[a] + hit[a] - m.hit[a] end
        regime = 'moving'
        if far(g, hit) > cfg.prior then g = { x = hit.x, y = hit.y, z = hit.z } end
    else
        local e1, e2, g1, g2 = 0, 0, {}, {}
        for _, a in ipairs(AXES) do
            g1[a] = (p[a] - (1 - k) * m.p[a]) / k - m.T[a] -- if it glided
            g2[a] = p[a] - T[a]                            -- if it snapped
            e1 = e1 + (p[a] - ((1 - k) * m.p[a] + k * (m.G[a] + m.T[a]))) ^ 2
            e2 = e2 + (p[a] - (m.G[a] + T[a])) ^ 2
        end
        -- the camera's hit point is where the game's spot is, within a few cm still and within a few metres in a sweep: a worked-out
        -- spot far from it is not believed (the aim just jumped, or the wrong hypothesis is in front)
        local ok1, ok2 = not hit or far(g1, hit) <= cfg.prior, not hit or far(g2, hit) <= cfg.prior
        -- both fit: the one that explains the preview's move better, the dynamics being trusted less the more the aim moved this frame
        -- (G moved with it, and neither hypothesis knows by how much), and the one nearer the camera's hit point counting for the rest
        local snap
        if ok1 ~= ok2 then snap = ok2
        else
            local moved = (hit and m.hit) and far(hit, m.hit) or 0
            local var = 100 + moved * moved
            local c1 = e1 / var + (hit and (far(g1, hit) / 300) ^ 2 or 0)
            local c2 = e2 / var + (hit and (far(g2, hit) / 300) ^ 2 or 0)
            snap = c2 < c1
        end
        if snap then g, regime = g2, 'snap' else g, regime = g1, 'glide' end
        if not ok1 and not ok2 then -- neither: the hit point stands in for a few frames, then the better one is trusted
            m.bad = (m.bad or 0) + 1
            if m.bad <= cfg.relock then g, regime = { x = hit.x, y = hit.y, z = hit.z }, regime .. '?' end
        else
            m.bad = 0
        end
    end
    m.p, m.T, m.G, m.regime = { x = p.x, y = p.y, z = p.z }, { x = T.x, y = T.y, z = T.z }, g, regime
    m.hit = hit and { x = hit.x, y = hit.y, z = hit.z } or nil
    return g
end

-- The offset to write this frame: the one that puts the game's target (its own spot G plus the offset) on the spot. Returns it, G
-- and the regime the preview was found in ('glide', 'snap', 'first', or with a ? when the camera's hit point had to be used instead);
-- nil when this frame has nothing to go on.
function S.steer(m, p, T, spot, hit, cfg)
    local g = S.watch(m, p, T, hit, cfg)
    if not g then return nil end
    local to = {}
    for _, a in ipairs(AXES) do to[a] = spot[a] - g[a] end
    return to, g, m.regime
end

-- A new state for decide: what was found on each spot lately.
function S.newState() return { memo = {}, count = 0 } end

-- One frame of a pillar preview: where it should stand and whether the game may build it there (the placement gate).
-- state: S.newState(), kept by the caller. input:
--   view, pillars   as for choose
--   cur             the preview { x, y, z, yaw, pitch, roll }
--   now             seconds (any clock)
--   floor(p)        the floor at p's own (x, y): { z, nz }, or nil and the name of what is there (not a floor)
--   turns           how many clicks the player has turned the pillar (alt + wheel): picks one of a triangle floor's three directions
--   kind            'arc' for an arc preview (then arcs = the arcs placed), else a pillar's
--   blocked(spot)   the name of what is in the way of the piece at spot, or nil
-- Returns { open = true only on a spot the preview has stood on for cfg.settle frames in a row (a preview gliding in overshoots
-- its spot), upright, with a floor under it or a pillar below it and nothing in the way (the game's own checks are off while the gate is open); spot = where it should stand (or nil: the
-- game refuses); why = a word for the log; gap = { xy, z, yaw, pitch, roll } how far the preview is from it }.
function S.decide(state, input, cfg)
    cfg = with(cfg)
    local spot
    if input.kind == 'arc' then spot = S.chooseArc(input.view, input.pillars, input.arcs, cfg, state.last)
    else spot = S.choose(input.view, input.pillars, cfg, state.last and state.last.kind == 'stack' and state.last or nil, input.turns) end
    if spot then
        state.last, state.lastAt = spot, input.now
    elseif state.last and input.now - state.lastAt <= cfg.grace then
        spot = { x = state.last.x, y = state.last.y, z = state.last.z, yaw = state.last.yaw, kind = state.last.kind, below = state.last.below,
            fx = state.last.fx, fy = state.last.fy, from = state.last.from, mode = state.last.mode }
    else
        state.last = nil
        return { open = false, why = 'no spot' }
    end
    local key = (spot.kind == 'stack' and string.format('stack %.0f %.0f %.0f', spot.x, spot.y, spot.z))
        or (spot.kind == 'arc' and string.format('arc %.0f %.0f %.0f %.0f', spot.x, spot.y, spot.z, spot.yaw))
        or string.format('%s %.0f %.0f %.0f', spot.kind, spot.x, spot.y, spot.yaw)
    local m = state.memo[key]
    if not m or input.now - m.t > cfg.recheck then
        m = { t = input.now }
        if spot.kind ~= 'stack' and spot.kind ~= 'arc' then
            local f, what = input.floor(S.inset(spot, { x = spot.fx, y = spot.fy }, cfg))
            if not f then m.refuse = 'on ' .. tostring(what or 'no floor')
            elseif f.nz < cfg.flat then m.refuse = 'floor not flat'
            else m.z = f.z end
        end
        if not m.refuse then
            local at = { x = spot.x, y = spot.y, z = m.z or spot.z, yaw = spot.yaw }
            local b = input.blocked(at)
            if b then m.refuse = 'blocked by ' .. tostring(b) end
        end
        if state.count >= 40 then state.memo, state.count = {}, 0 end
        if not state.memo[key] then state.count = state.count + 1 end
        state.memo[key] = m
    end
    if m.refuse then return { open = false, why = m.refuse } end
    if m.z then spot.z = m.z end
    local cur = input.cur
    local wasOpen = state.open and state.spotKey == key
    local arrived = S.arrived(spot, cur, cfg, wasOpen)
    state.arrivedFor = (arrived and state.spotKey == key) and (state.arrivedFor or 0) + 1 or (arrived and 1 or 0)
    state.spotKey = key
    local open = arrived and (wasOpen or state.arrivedFor >= cfg.settle)
    state.open = open
    return { open = open, spot = spot, why = open and 'arrived' or (arrived and 'settling' or 'moving'),
        gap = { xy = math.sqrt(dist2(spot.x, spot.y, cur.x, cur.y)), z = spot.z - cur.z, yaw = S.turn(spot.yaw, cur.yaw),
            pitch = S.turn(cur.pitch or 0, 0), roll = S.turn(cur.roll or 0, 0) } }
end

return S
