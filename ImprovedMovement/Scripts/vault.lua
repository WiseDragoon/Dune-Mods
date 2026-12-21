-- Decides when the running player should vault, and along which path. No engine calls: the world is asked through two
-- functions (world.lua in the game, a list of boxes in the tests). All lengths are cm; heights are above the player's
-- feet; `ahead` distances are from the centre of the player's capsule, along the direction of travel.
--   world.front(low, high, reach) -> how far ahead the nearest thing in the height band low..high is (within reach), or nil
--   world.top(ahead, from, to)    -> the height of the first surface met going down from `from` to `to` there, or nil
--                                    (`from` itself when that point is already inside something)
local vault = {
    MIN_SPEED = 300,  -- running (the run is 485, a sprint about 790)
    MIN_HEIGHT = 46,  -- anything lower is a step the game walks up (MaxStepHeight 45)
    MAX_HEIGHT = 130, -- chest high
    MAX_DEPTH = 85,   -- "thin", along the direction of travel: a railing or a low wall (also run at on a slant), not a crate
    MAX_DROP = 150,   -- the floor behind may be this far below the feet
    ROOM = 250,       -- this high above the feet must be clear to pass over
    LEAD = 0.08,      -- the vault starts this many seconds of running before the capsule would touch
    CLEAR = 5,        -- cm above the obstacle's top at the crest of the path
    MIN_TIME = 0.45,  -- seconds a vault takes: the run's pace, within these
    MAX_TIME = 0.6,
    ROUND = 2.2,      -- the shape of the path's arc: 2 is an ellipse, more hugs the obstacle closer
}

-- How far ahead of the capsule's centre an obstacle starts a vault. me = { speed, radius }.
function vault.reach(me) return me.radius + me.speed * vault.LEAD end

local function highest(world, ahead)
    return world.top(ahead, vault.MAX_HEIGHT + 40, vault.MIN_HEIGHT)
end

-- Returns { distance, height, depth, floor, middle, landing } when the vault should start now, else nil and why not.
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
    if world.front(vault.MAX_HEIGHT + 5, vault.ROOM, landing) then return nil, 'no room above' end

    local floor = world.top(landing, vault.MIN_HEIGHT, -vault.MAX_DROP)
    if not floor then return nil, 'long drop behind' end
    if floor >= vault.MIN_HEIGHT then return nil, 'blocked behind' end
    return { distance = distance, height = height, depth = depth, floor = floor, middle = near + depth / 2, landing = landing }
end

-- The path of one vault, from what decide() found.
function vault.plan(found, me)
    return {
        length = found.landing,
        duration = math.max(vault.MIN_TIME, math.min(vault.MAX_TIME, found.landing / me.speed)),
        crest = found.height + vault.CLEAR,
        peak = found.middle / found.landing, -- the part of the way at which the obstacle's middle is
        floor = found.floor,
    }
end

-- Where the capsule is `t` seconds into the vault: cm ahead of its start, cm above it. A short arc that stays close to
-- the obstacle: steep at both ends, round on top.
function vault.at(plan, t)
    local u = math.max(0, math.min(1, t / plan.duration))
    local rising = u <= plan.peak
    local from = rising and (plan.peak - u) / plan.peak or (u - plan.peak) / (1 - plan.peak)
    local arc = math.max(0, 1 - from ^ vault.ROUND) ^ (1 / vault.ROUND)
    local base = rising and 0 or plan.floor
    return u * plan.length, base + (plan.crest - base) * arc
end

return vault
