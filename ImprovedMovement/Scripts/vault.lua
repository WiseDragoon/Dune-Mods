-- Decides when the running player should vault, and along which path. No engine calls: the world is asked through two
-- functions (world.lua in the game, a list of boxes in the tests). All lengths are cm; heights are above the player's
-- feet; `ahead` distances are from the centre of the player's capsule, along the direction of travel.
--   world.front(low, high, reach, half) -> how far ahead the nearest thing in the height band low..high is (within
--                                    reach), or nil; `half` is half the width of what is swept, when not the default
--   world.top(ahead, from, to)    -> the height of the first surface met going down from `from` to `to` there, or nil
--                                    (`from` itself when that point is already inside something)
local vault = {
    MIN_SPEED = 300,  -- running (the run is 485, a sprint about 790)
    MIN_HEIGHT = 46,  -- anything lower is a step the game walks up (MaxStepHeight 45)
    MAX_HEIGHT = 130, -- chest high
    MAX_DEPTH = 85,   -- "thin", along the direction of travel: a railing or a low wall (also run at on a slant), not a crate
    MAX_DROP = 150,   -- the floor behind may be this far below the feet
    LEAD = 0.08,      -- the vault starts this many seconds of running before the capsule would touch
    CLEAR = 5,        -- cm above the obstacle's top at the crest of the path
    MIN_TIME = 0.45,  -- seconds a vault takes: the run's pace along the path, within these
    MAX_TIME = 0.6,
    ROUND = 2.6,      -- the shape of the path's arc: 2 is a parabola, more is flatter on top with steeper sides
    STEPS = 24,       -- points of the path on each side of its crest
}

-- How far ahead of the capsule's centre an obstacle starts a vault.
function vault.reach(me) return me.radius + me.speed * vault.LEAD end

local function highest(world, ahead)
    return world.top(ahead, vault.MAX_HEIGHT + 40, vault.MIN_HEIGHT)
end

-- me = { speed, radius, halfHeight }. Returns { distance, height, depth, floor, middle, landing } when the vault should
-- start now, else nil and why not.
function vault.decide(world, me)
    if me.speed < vault.MIN_SPEED then return nil, 'not running' end
    local distance = world.front(vault.MIN_HEIGHT, vault.MAX_HEIGHT, vault.reach(me))
    if not distance then return nil, 'nothing ahead' end

    -- where the top begins on the line of travel: on a slant the sweep touches with a corner first
    local near, height
    for inside = 2, 42, 4 do
        local h = highest(world, distance + inside)
        if h then
            near = near or distance + inside
            if not height or h > height then height = h end
            if distance + inside >= near + 12 then break end
        end
    end
    if not height then return nil, 'no top found' end
    if height > vault.MAX_HEIGHT then return nil, 'too tall' end

    local depth
    for inside = 20, vault.MAX_DEPTH + 10, 10 do
        if not highest(world, near + inside) then depth = inside break end
    end
    if not depth then return nil, 'too deep' end
    local landing = near + depth + me.radius + 10
    local edge = landing + me.radius -- the far side of the capsule when it has landed
    -- the path is followed without collision, so what the capsule would pass through has to be refused here
    local head = height + vault.CLEAR + 2 * me.halfHeight -- the top of the capsule at the crest
    if world.front(vault.MAX_HEIGHT + 5, head, edge, me.radius - 2) then return nil, 'no room above' end
    for ahead = near + depth, edge + 11, 12 do
        local h = world.top(math.min(ahead, edge), vault.MAX_HEIGHT + 5, -vault.MAX_DROP)
        if h and h >= vault.MIN_HEIGHT then return nil, 'blocked behind' end
    end

    local floor = world.top(landing, vault.MIN_HEIGHT, -vault.MAX_DROP)
    if not floor then return nil, 'long drop behind' end
    return { distance = distance, height = height, depth = depth, floor = floor, middle = near + depth / 2, landing = landing }
end

-- The path of one vault, from what decide() found: a short arc close to the obstacle, up to its crest over the
-- obstacle's middle and down to the floor behind, as points with their distance along it.
function vault.plan(found, me)
    local crest, peak, length = found.height + vault.CLEAR, found.middle, found.landing
    local points, along = { { x = 0, z = 0, s = 0 } }, 0
    -- `from` is 0 under the crest and 1 at the path's end on that side, which is `base` high
    local function add(x, from, base)
        local z, last = base + (crest - base) * (1 - from ^ vault.ROUND), points[#points]
        along = along + math.sqrt((x - last.x) ^ 2 + (z - last.z) ^ 2)
        points[#points + 1] = { x = x, z = z, s = along }
    end
    for i = 1, vault.STEPS do add(peak * i / vault.STEPS, 1 - i / vault.STEPS, 0) end
    for i = 1, vault.STEPS do add(peak + (length - peak) * i / vault.STEPS, i / vault.STEPS, found.floor) end
    return {
        points = points, along = along, crest = crest,
        duration = math.max(vault.MIN_TIME, math.min(vault.MAX_TIME, along / me.speed)),
    }
end

-- Where the capsule is `t` seconds into the vault: cm ahead of its start, cm above it. The path is followed at an even
-- pace along its length, so the steep ends do not snap the character up or down.
function vault.at(plan, t)
    local s = math.max(0, math.min(1, t / plan.duration)) * plan.along
    local points, i = plan.points, 2
    while points[i + 1] and points[i].s < s do i = i + 1 end
    local a, b = points[i - 1], points[i]
    local f = (s - a.s) / (b.s - a.s)
    return a.x + (b.x - a.x) * f, a.z + (b.z - a.z) * f
end

return vault
