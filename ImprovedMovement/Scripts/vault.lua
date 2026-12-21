-- Decides when the running player should vault. No engine calls: the world is asked through two functions (world.lua in
-- the game, a list of boxes in the tests). All lengths are cm; heights are above the player's feet; `ahead` distances are
-- from the centre of the player's capsule, along the direction of travel.
--   world.front(low, high, reach) -> how far ahead the nearest thing in the height band low..high is (within reach), or nil
--   world.top(ahead, from, to)    -> the height of the first surface met going down from `from` to `to` there, or nil
--                                    (`from` itself when that point is already inside something)
local vault = {
    MIN_SPEED = 300,  -- running (the run is 485)
    MIN_HEIGHT = 46,  -- anything lower is a step the game walks up (MaxStepHeight 45)
    MAX_HEIGHT = 115, -- chest high; a jump rises 120
    MAX_DEPTH = 85,   -- "thin", along the direction of travel: a railing or a low wall (also run at on a slant), not a crate
    MAX_DROP = 150,   -- the floor behind may be this far below the feet
    ROOM = 250,       -- this high above the feet must be clear to pass over
    ROUND = 5,        -- the capsule's round bottom rides over the last cm of an edge
    LATENCY = 0.175,  -- seconds from pressing jump to leaving the ground (measured: 83 to 86 cm at a run)
}

-- The distance to the obstacle at which jump must be pressed: by the time the capsule reaches it, the feet are high
-- enough to go over. me = { speed, radius, jump (take-off speed), gravity (positive) }.
function vault.takeoff(height, me)
    local rise = math.max(height - vault.ROUND, 0)
    local square = me.jump * me.jump - 2 * me.gravity * rise
    if square < 0 then return nil end -- the jump does not get that high
    local t = (me.jump - math.sqrt(square)) / me.gravity
    return me.radius + me.speed * (t + vault.LATENCY)
end

local function highest(world, ahead)
    return world.top(ahead, vault.MAX_HEIGHT + 40, vault.MIN_HEIGHT)
end

-- Returns { distance, height, depth, floor } when jump should be pressed now, else nil and why not.
function vault.decide(world, me)
    if me.speed < vault.MIN_SPEED then return nil, 'not running' end
    local reach = vault.takeoff(vault.MAX_HEIGHT, me)
    if not reach then return nil, 'jump too weak' end
    local distance = world.front(vault.MIN_HEIGHT, vault.MAX_HEIGHT, reach)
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
    local takeoff = vault.takeoff(height, me)
    if not takeoff or distance > takeoff then return nil, 'not yet' end

    local depth
    for inside = 20, vault.MAX_DEPTH + 10, 10 do
        if not highest(world, near + inside) then depth = inside break end
    end
    if not depth then return nil, 'too deep' end
    if world.front(vault.MAX_HEIGHT + 5, vault.ROOM, near + depth + me.radius) then return nil, 'no room above' end

    local floor = world.top(near + depth + me.radius + 10, vault.MIN_HEIGHT, -vault.MAX_DROP)
    if not floor then return nil, 'long drop behind' end
    if floor >= vault.MIN_HEIGHT then return nil, 'blocked behind' end
    return { distance = distance, height = height, depth = depth, floor = floor }
end

return vault
