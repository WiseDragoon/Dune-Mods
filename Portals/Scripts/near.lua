-- Places near a portal where a traveller fits, when the spots right in front of it are taken: the same floor first (another room will do), then what lies higher or
-- lower, then the first surface under the open sky (a roof), at last uneven ground and rocks, each time outward from the front of the portal. The user, 2026-12-24: a
-- vehicle must never be left far from its player; a place that is hard to get to, even one where a wall has to go, is better than that; and it must be safe, never under
-- the ground.
--
-- The game is only looked at here (trace.lua), so the terrain has to be loaded (hold.lua). interworld.lua and teleport.lua try the places, and vehicle.lua's teleport
-- refuses one where the traveller does not fit.
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local trace = dofile(ROOT .. '/Scripts/trace.lua')

local M = {}
M.RING = 500      -- cm: the rings of places are this far apart...
M.RINGS = 12      -- ...and there are this many (60 m)
M.AROUND = 12     -- places on a ring
M.PER_STEP = 3    -- rings looked at in one step (some 300 looks down, and as many for the terrain over the places found)
M.DOWN = 1500     -- cm: ground further than this under the portal's floor does not count (terrain can lie far under terrain that is not loaded: hold.lua)
M.SKY = 15000     -- cm: the terrain is looked for this far over a place...
M.THROUGH = 8     -- ...through at most this many roofs, rocks and the like
M.CLEAR = 30      -- cm: the vehicle's underside comes this far over the highest point under it
M.MARGIN = 60     -- cm: kept free between the vehicle and the portal's plane, and between it and the player
M.EVEN = 250      -- cm: ground no more uneven than this under the vehicle is looked for first (a slope is fine, the edge of a roof is not: it would tip over)
-- how high over the portal's floor the look down starts, whether the ground must be even floor or terrain with nothing on it, and what the log calls the place
M.PASSES = {
    { over = 300, even = true, how = 'on the same floor' },
    { over = 1500, even = true, how = 'higher or lower' },
    { over = 10000, even = true, how = 'on top of what is there' },
    { over = 1500, how = 'on uneven ground' },
    { over = 10000, how = 'on uneven ground, on top of what is there' }, -- a rock
}

local function terrain(name) return name:find('Landscape', 1, true) ~= nil end -- LandscapeStreamingProxy

-- The nine spots under a body of half-size `radius` at x, y.
local function under(x, y, radius)
    local d = radius * 0.7
    local list = {}
    for i, o in ipairs({ { 0, 0 }, { radius, 0 }, { -radius, 0 }, { 0, radius }, { 0, -radius }, { d, d }, { d, -d }, { -d, d }, { -d, -d } }) do list[i] = { x = x + o[1], y = y + o[2] } end
    return list
end

-- The highest and the lowest ground at `spots`, seen from `top` down to `bottom`, and whether all of it is floor or terrain (not a chest, a vehicle, a rock); nil when
-- a spot has none.
local function ground(world, spots, top, bottom, ignore)
    local high, low
    local plain = true
    for _, s in ipairs(spots) do
        local hit = trace.line(world, { x = s.x, y = s.y, z = top }, { x = s.x, y = s.y, z = bottom }, ignore)
        local ok, z = pcall(function() return hit.ImpactPoint.Z end)
        if not hit or not ok or type(z) ~= 'number' then return nil end
        high, low = math.max(high or z, z), math.min(low or z, z)
        local name = trace.name(hit)
        plain = plain and (terrain(name) or name:find('DuneBuildingBase', 1, true) ~= nil)
    end
    return high, low, plain
end

-- Whether the terrain lies over a place at the height `z`: a floor that runs into a hillside is inside the hill there, and the look from just over the floor does not
-- see it. A roof or a rock over the place is looked through.
local function buried(world, spots, z, ignore)
    for _, s in ipairs(spots) do
        local skip = { table.unpack(ignore or {}) }
        for _ = 1, M.THROUGH do
            local hit = trace.line(world, { x = s.x, y = s.y, z = z + M.SKY }, { x = s.x, y = s.y, z = z + M.CLEAR }, skip)
            if not hit then break end
            if terrain(trace.name(hit)) then return true end
            local actor = trace.actor(hit)
            if not actor then break end
            skip[#skip + 1] = actor
        end
    end
    return false
end

-- The places of one step (1, 2, 3...), nearest first: a list of { x, y, z (the body's middle), floor (the ground under it), how }, or nil when every step has been.
--   world   any valid object of the world        g      the portal's gate (frame.lua)
--   size    { radius, half }: the body's horizontal half-size and half-height
--   avoid   { x, y, radius } to stay clear of (the player), or nil
--   ignore  actors the look down goes through
function M.places(world, g, size, avoid, step, ignore)
    local perPass = math.ceil(M.RINGS / M.PER_STEP)
    local pass = M.PASSES[(step - 1) // perPass + 1]
    if not pass then return nil end
    local list = {}
    local first = (step - 1) % perPass * M.PER_STEP
    local out = size.radius + M.MARGIN
    for ring = first == 0 and 0 or first + 1, math.min(first + M.PER_STEP, M.RINGS) do
        for i = 0, ring == 0 and 0 or M.AROUND - 1 do
            local a = 2 * math.pi * i / M.AROUND
            local forward, side = out + ring * M.RING * math.cos(a), ring * M.RING * math.sin(a) -- from the middle of the portal: along its front, and across it
            local x, y = g.x + g.fx * forward - g.fy * side, g.y + g.fy * forward + g.fx * side
            local inGate = math.abs(forward) < out and math.abs(side) < g.half + out
            local onHim = avoid and (x - avoid.x) ^ 2 + (y - avoid.y) ^ 2 < (out + avoid.radius) ^ 2
            if not inGate and not onHim then
                local spots = under(x, y, size.radius)
                local high, low, plain = ground(world, spots, g.z + pass.over, g.z - M.DOWN, ignore)
                if high and (not pass.even or (plain and high - low <= M.EVEN)) and not buried(world, spots, high, ignore) then
                    list[#list + 1] = { x = x, y = y, z = high + M.CLEAR + size.half, floor = high, how = pass.how }
                end
            end
        end
    end
    return list
end

return M
