-- Portal geometry: from the placed pillars and arcs, which portal frames stand. No UE4SS calls, so tests/frame_test.lua
-- runs it anywhere (lua5.4).
--
-- A pillar is { x, y, z } (its foot, cm); an arc is { x, y, z, yaw } (its middle, yaw in degrees along its length).
-- A stack is pillars of one (x, y) standing one on the other, from the lowest. A frame is two stacks of the same
-- height, a whole number of tiles apart, with an arc over every tile of the gap, at the top of the stacks.
--
-- cfg: pillarHeight (one pillar piece, cm), tile (an arc's length and the step of the grid, cm), arcRise (how far an
-- arc's middle is over the top of the stacks, cm), tol (cm a piece may be off its spot), yawTol (degrees), maxSpan
-- (tiles), maxPillars (pieces per stack). All numbers: the mod measures them in game, they are not guessed here.
local M = {}

local function dist2(ax, ay, bx, by) local dx, dy = ax - bx, ay - by return dx * dx + dy * dy end

-- The angle between two directions, as a number of degrees from 0 to 90 (an arc has no front: 0 and 180 are the same).
local function lineGap(a, b)
    local d = (a - b) % 180
    return math.min(d, 180 - d)
end

-- Every stack: pillars within cfg.tol sideways of each other, resting one on the next (each foot cfg.pillarHeight above
-- the last, to within cfg.tol). A column of pillars with a gap in it gives one stack per unbroken run, so a portal on an
-- upper floor is found even when the floor above another portal's pillars is not a whole number of pillars up.
function M.stacks(pillars, cfg)
    local columns = {}
    for _, p in ipairs(pillars) do
        local home
        for _, c in ipairs(columns) do
            if dist2(c.x, c.y, p.x, p.y) <= cfg.tol * cfg.tol then home = c break end
        end
        if not home then
            home = { x = p.x, y = p.y, feet = {} }
            columns[#columns + 1] = home
        end
        home.feet[#home.feet + 1] = p.z
    end
    local stacks = {}
    for _, c in ipairs(columns) do
        table.sort(c.feet)
        local from = 1
        while from <= #c.feet do
            local n = 1
            while from + n <= #c.feet and n < cfg.maxPillars
                and math.abs(c.feet[from + n] - (c.feet[from] + n * cfg.pillarHeight)) <= cfg.tol do
                n = n + 1
            end
            stacks[#stacks + 1] = { x = c.x, y = c.y, z0 = c.feet[from], n = n, top = c.feet[from] + n * cfg.pillarHeight }
            from = from + n
        end
    end
    return stacks
end

-- Is there an arc at (x, y, z) along yaw?
local function arcAt(arcs, x, y, z, yaw, cfg)
    for _, a in ipairs(arcs) do
        if dist2(a.x, a.y, x, y) <= cfg.tol * cfg.tol and math.abs(a.z - z) <= cfg.tol
            and lineGap(a.yaw, yaw) <= cfg.yawTol then
            return true
        end
    end
    return false
end

-- Every frame: { x, y (the floor point in the middle of the gap), z (the floor), yaw (degrees, from stack a to stack b),
-- width (cm between the stacks' middles), tiles, height (cm, floor to the arcs' joint), n (pillars under the arcs),
-- a, b (the stacks) }. Two stacks of any height, a whole number of tiles apart, make a frame for every joint (1 to the
-- shorter stack's pillars) that has an arc over each tile of the gap: pillars above the arcs are allowed, but no stack may stand
-- in the gap (within a pillar's width of the line between the stacks, lower than the arcs). Pairs are tried once, lower frames first.
function M.find(pillars, arcs, cfg)
    local stacks = M.stacks(pillars, cfg)
    local frames = {}
    for i = 1, #stacks do
        for j = i + 1, #stacks do
            local a, b = stacks[i], stacks[j]
            if math.abs(a.z0 - b.z0) <= cfg.tol then
                local dx, dy = b.x - a.x, b.y - a.y
                local d = math.sqrt(dx * dx + dy * dy)
                local tiles = math.floor(d / cfg.tile + 0.5)
                if tiles >= 1 and tiles <= cfg.maxSpan and math.abs(d - tiles * cfg.tile) <= cfg.tol then
                    local yaw = math.deg(math.atan(dy, dx))
                    local ux, uy = dx / d, dy / d
                    for n = 1, math.min(a.n, b.n) do
                        local z = (a.z0 + b.z0) / 2 + n * cfg.pillarHeight + cfg.arcRise
                        local whole = true
                        -- a stack standing in the gap is in the way of the opening: three pillars in a row with an arc over each tile make
                        -- two portals of one tile, not one of two (the middle pillar is not part of an opening it stands in)
                        for _, c in ipairs(stacks) do
                            if c ~= a and c ~= b and c.z0 < a.z0 + n * cfg.pillarHeight and c.top > a.z0 then
                                local along = (c.x - a.x) * ux + (c.y - a.y) * uy
                                local across = (c.x - a.x) * -uy + (c.y - a.y) * ux
                                if along > cfg.tol and along < d - cfg.tol and math.abs(across) <= cfg.pillarWidth then whole = false break end
                            end
                        end
                        for k = 0, tiles - 1 do
                            local at = (k + 0.5) * cfg.tile
                            if not arcAt(arcs, a.x + ux * at, a.y + uy * at, z, yaw, cfg) then whole = false break end
                        end
                        if whole then
                            frames[#frames + 1] = {
                                x = (a.x + b.x) / 2, y = (a.y + b.y) / 2, z = a.z0, yaw = yaw,
                                width = d, tiles = tiles, height = n * cfg.pillarHeight, n = n, a = a, b = b,
                            }
                        end
                    end
                end
            end
        end
    end
    return frames
end

-- The frame nearest to the point p (sideways, from the frame's middle), at most maxDist away, or nil. Ties go to the
-- wider frame, then the earlier one.
function M.nearest(frames, p, maxDist)
    local best, bestD = nil, maxDist * maxDist
    for _, f in ipairs(frames) do
        local d = dist2(f.x, f.y, p.x, p.y)
        if d < bestD or (d == bestD and best and f.width > best.width) then best, bestD = f, d end
    end
    return best
end

-- The way a console points, as a horizontal unit vector (x, y): the build arrow, the piece's +Y, (-sin yaw, cos yaw) (the user, 2026-12-11:
-- "the direction the console is pointing at, based on the placement arrow, is the portal's front side"; the Model Viewer's README says the
-- same arrow points along the piece's right).
function M.facing(yaw)
    local r = math.rad(yaw)
    return -math.sin(r), math.cos(r)
end

-- The gate of a frame, for gate.lua: the floor point in the middle, the horizontal unit vector the opening faces (perpendicular to the line
-- from stack to stack: of its two directions the one `front` = { x, y } (where the console points) leans to; the line's own quarter turn
-- when the console points along the frame), half the width and the height of the opening you can walk through. cfg.pillarWidth and
-- cfg.arcThickness are what the pieces take from the gap (cm). The front is the side things arrive on (gate.lua arrive).
function M.gate(f, cfg, front)
    local r = math.rad(f.yaw)
    local fx, fy = -math.sin(r), math.cos(r) -- the line a -> b turned a quarter turn
    if front and fx * front.x + fy * front.y < 0 then fx, fy = -fx, -fy end
    return {
        x = f.x, y = f.y, z = f.z,
        fx = fx, fy = fy,
        half = (f.width - cfg.pillarWidth) / 2,
        height = f.height - cfg.arcThickness,
        yaw = math.deg(math.atan(fy, fx)),
        line = f.yaw, -- the direction from stack a to stack b (the opening's width runs along it)
    }
end

-- How far the point p is from the line between a frame's two stacks, sideways (cm): the console stands beside its portal, not in the
-- middle of it.
local function toSegment(f, p)
    local ax, ay, bx, by = f.a.x, f.a.y, f.b.x, f.b.y
    local dx, dy = bx - ax, by - ay
    local t = ((p.x - ax) * dx + (p.y - ay) * dy) / (dx * dx + dy * dy)
    t = math.max(0, math.min(1, t))
    return math.sqrt(dist2(ax + dx * t, ay + dy * t, p.x, p.y))
end

-- Which frame each console belongs to: a console is the one of the frame nearest to it (sideways, at most cfg.consoleReach from the line
-- between the stacks, and at most cfg.consoleDz cm above or below the frame's floor), and a frame has one console. The pairs nearest first;
-- a console or frame already taken is skipped, so a second console beside the same frame has no frame of its own. consoles: { { x, y, z }, ... }.
-- Returns { [index of the console] = frame }.
function M.assign(frames, consoles, cfg)
    local pairsList = {}
    for ci, c in ipairs(consoles) do
        for fi, f in ipairs(frames) do
            local d = toSegment(f, c)
            if d <= cfg.consoleReach and math.abs(c.z - f.z) <= cfg.consoleDz then
                pairsList[#pairsList + 1] = { ci = ci, fi = fi, d = d, width = f.width }
            end
        end
    end
    table.sort(pairsList, function(p, q)
        if p.d ~= q.d then return p.d < q.d end
        if p.width ~= q.width then return p.width > q.width end
        if p.ci ~= q.ci then return p.ci < q.ci end
        return p.fi < q.fi
    end)
    local owner, taken = {}, {}
    for _, e in ipairs(pairsList) do
        if not owner[e.ci] and not taken[e.fi] then
            owner[e.ci], taken[e.fi] = frames[e.fi], true
        end
    end
    return owner
end

return M
