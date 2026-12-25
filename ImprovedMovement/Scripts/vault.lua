-- Decides when the running player should vault or climb, and along which path. No engine calls: the world is asked through two
-- functions (world.lua in the game, a list of boxes in the tests). All lengths are cm; heights are above the player's
-- feet; `ahead` distances are from the centre of the player's capsule, along the direction of travel.
--   world.front(low, high, reach, half) -> how far ahead the nearest thing in the height band low..high is (within
--                                    reach), or nil; `half` is half the width of what is swept, when not the default
--   world.top(ahead, from, to)    -> the height of the first surface met going down from `from` to `to` there, or nil
--                                    (`from` itself when that point is already inside something)
local vault = {
    MIN_SPEED = 300,  -- running (the run is 485, a sprint about 790)
    RUN = 485,        -- the run's speed: the clip is made for its path, so nothing faster hurries the vault itself
    MIN_HEIGHT = 46,  -- anything lower is a step the game walks up (MaxStepHeight 45)
    MAX_HEIGHT = 130, -- chest high
    MAX_DEPTH = 85,   -- "thin", along the direction of travel: a railing or a low wall (also run at on a slant). Deeper,
                      -- it is vaulted up onto instead
    AS_DEEP = 60,     -- the way up onto something is that over a rail this deep (what the clip is made for)
    LOOK_PAST = 200,  -- below a sprint, getting up onto something needs ground this far past its face: a rail run at
                      -- on a slant measures deep too, and there may be a ledge behind it
    MAX_DROP = 150,   -- the floor behind may be this far below the feet
    SPRINT = 550,     -- at this speed or more it vaults with a longer drop behind too, or with none at all
    LEAD = 0.08,      -- the vault starts this many seconds of running before the capsule would touch
    SPRINT_LEAD = 0.18, -- and this much earlier per cm/s above the run's speed: a flat run-in before the same arc
    RUN_IN_BY = 0.34, -- the part of the vault by which the run-in is made up (the clip's hand is down by then)
    CLEAR = 5,        -- cm above the obstacle's top at the crest of the path
    MIN_TIME = 0.45,  -- seconds a vault takes: the arc at the run's pace or slower, within these
    MAX_TIME = 0.6,
    ROUND = 2.6,      -- the shape of the path's arc: 2 is a parabola, more is flatter on top with steeper sides
    STEPS = 24,       -- points of the path on each side of its crest
    -- Up onto something the clip and the character keep one pace: seconds and cm/s of the source motion, from its
    -- take-off (anim/vault_clip.py cuts the clip to match), played at ONTO_RATE.
    ONTO_RATE = 1.25, -- all of them scale with this: above 1 is faster. The whole clip then takes 1.2 s, which the game
                      -- showed to be about right: 0.6 s was too quick and 1.8 s too slow
    ONTO_TIME = 1.5,  -- the whole clip
    ONTO_RISE = 0.5,  -- up to the crest, where the character is let go onto the top
    ONTO_EASE = 0.15, -- the way up starts 1.15 times its average speed and arrives at 0.85 times it
    -- speed on top, from the crest: through the air, landing on one foot, one step into the run
    ONTO_PACE = { { 0, 290 }, { 0.3, 300 }, { 0.5, 220 }, { 0.7, 195 }, { 0.9, 245 } },
    -- Higher than that and up to half a wall with a roof on it it climbs, to stand on top. In clip seconds (anim/vault_clip.py makes
    -- the clips to these), played at CLIMB_RATE: at `grab` the hands take the top, the capsule `hang` cm under it and
    -- `out` cm short of the face; at `over` the hips are above it; at `down` the feet are on it; then it stands up.
    CLIMB_HEIGHT = 250, -- the highest it stands on: half a wall (189) with a thick roof laid on it (241)
    CLIMB_PROBE = 290,  -- tops are looked for from here
    ROOF = 65,          -- the most a roof may rise behind the edge the hands take (measured: 16 and 53)
    CLIMB_RATE = 1.25,
    CLIMBS = {
        run = { length = 1.55, grab = 0.3, over = 0.7, down = 1.0, hang = 100, out = 30 },
        sprint = { length = 1.75, grab = 0.35, over = 0.85, down = 1.2, hang = 140, out = 30 },
    },
}

-- The speed on top, cm/s, `t` seconds after the character is let go there.
function vault.pace(t)
    local marks, rate = vault.ONTO_PACE, vault.ONTO_RATE
    local at, i = t * rate, 2
    while marks[i + 1] and marks[i][1] < at do i = i + 1 end
    local a, b = marks[i - 1], marks[i]
    local f = math.max(0, math.min(1, (at - a[1]) / (b[1] - a[1])))
    return (a[2] + (b[2] - a[2]) * f) * rate
end

local function smooth(x)
    x = math.max(0, math.min(1, x))
    return x * x * (3 - 2 * x)
end

-- How far ahead of the capsule's centre an obstacle starts a vault.
function vault.reach(me)
    return me.radius + math.min(me.speed, vault.RUN) * vault.LEAD + math.max(0, me.speed - vault.RUN) * vault.SPRINT_LEAD
end

local function highest(world, ahead, from)
    return world.top(ahead, from or vault.MAX_HEIGHT + 40, vault.MIN_HEIGHT)
end

-- Where the top begins on the line of travel, and its height there: on a slant the sweep touches with a corner first.
local function edge(world, distance, from)
    local near, height
    for inside = 2, 42, 4 do
        local h = highest(world, distance + inside, from)
        if h then
            near = near or distance + inside
            if not height or h > height then height = h end
            if distance + inside >= near + 12 then break end
        end
    end
    return near, height
end

-- Higher than the chest: climbed, up to CLIMB_HEIGHT. The top must be flat: another character or a barrel in the
-- way is round.
local function climb(world, me, distance)
    local near, height = edge(world, distance, vault.CLIMB_PROBE)
    if height > vault.CLIMB_HEIGHT then return nil, 'too tall', height end
    local a, b = highest(world, near + 2, vault.CLIMB_PROBE), highest(world, near + 10, vault.CLIMB_PROBE)
    if a and b and math.abs(a - b) > 4 then return nil, 'top not flat' end -- (a very thin wall has no top at both)
    local depth = 10
    while depth < 60 and world.top(near + depth + 4, vault.CLIMB_PROBE, height - 10) do depth = depth + 4 end
    local stand = near + math.min(depth / 2, 30)
    -- A roof laid on a wall rises behind its edge (174 cm, then 190; a thick one 188, then 241). The hands take the
    -- edge; it stands on the highest surface under it that is within ROOF of that.
    local top, raised = height, nil
    for ahead = near, stand + me.radius, 8 do
        local h = highest(world, ahead, vault.CLIMB_PROBE)
        if h and h > top and h - height <= vault.ROOF and h <= vault.CLIMB_HEIGHT then top, raised = h, ahead end
    end
    -- more than the game walks up: it has to end up on the raised part itself, not short of it
    if top - height >= vault.MIN_HEIGHT then
        stand = math.max(stand, raised + me.radius / 2)
        local h = highest(world, stand, vault.CLIMB_PROBE)
        if not h or math.abs(h - top) > 4 then return nil, 'top not flat' end
    end
    if world.front(top + 2, top + 2 + 2 * me.halfHeight, stand + me.radius + 2, me.radius - 2) then
        return nil, 'no room above'
    end
    return { distance = distance, face = near, height = top, lip = height, depth = depth, stand = stand,
        climb = me.speed < vault.SPRINT and 'run' or 'sprint' }
end

-- Too deep to go over: up onto it, to run on. The path is that over a rail AS_DEEP, as far as its crest.
local function onto(world, me, distance, near, height)
    local middle = near + vault.AS_DEEP / 2
    for ahead = near, middle + me.radius, 8 do height = math.max(height, highest(world, ahead) or height) end
    if height > vault.MAX_HEIGHT then return nil, 'too tall', height end
    local head = height + vault.CLEAR + 2 * me.halfHeight
    if world.front(height + vault.CLEAR, head, middle + me.radius + 10, me.radius - 2) then return nil, 'no room above' end
    if me.speed < vault.SPRINT then
        for ahead = near + vault.MAX_DEPTH + 10, near + vault.LOOK_PAST, 10 do
            if not world.top(ahead, vault.MAX_HEIGHT + 40, -vault.MAX_DROP) then return nil, 'long drop behind' end
        end
    end
    return { distance = distance, height = height, floor = 0, onto = true, middle = middle,
        landing = near + vault.AS_DEEP + me.radius + 10 }
end

-- me = { speed, radius, halfHeight }. Returns { distance, height, depth, floor, drop, middle, landing } when the vault
-- should start now, else nil, why not and, when it is too tall, its height. `drop` = a sprint with no floor close
-- enough below behind: the path is then the level one, and the fall takes over at its crest. `onto` (instead of depth
-- and drop) = it is too deep to go over: the vault ends on top of it. `climb` (the CLIMBS to use; with face, stand) = it
-- is higher than the chest: climbed, to stand on top.
function vault.decide(world, me)
    if me.speed < vault.MIN_SPEED then return nil, 'not running' end
    local distance = world.front(vault.MIN_HEIGHT, vault.MAX_HEIGHT, vault.reach(me))
    if not distance then return nil, 'nothing ahead' end

    local near, height = edge(world, distance)
    if not height then return nil, 'no top found' end
    if height > vault.MAX_HEIGHT then return climb(world, me, distance) end
    -- It has to be a step the game cannot walk up, right at the face: stairs and slopes reach MIN_HEIGHT as well, and the
    -- crest of a slope, where it ends at a foundation, is as thin as a rail
    local ground = world.top(near - 5, vault.MIN_HEIGHT, -vault.MAX_DROP)
    if ground and height - ground < vault.MIN_HEIGHT then return nil, 'no step up' end

    local depth
    for inside = 20, vault.MAX_DEPTH + 10, 10 do
        if not highest(world, near + inside) then depth = inside break end
    end
    if not depth then return onto(world, me, distance, near, height) end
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
    local drop = not floor
    if drop and me.speed < vault.SPRINT then return nil, 'long drop behind' end
    return { distance = distance, height = height, depth = depth, floor = floor or 0, drop = drop,
        middle = near + depth / 2, landing = landing }
end

-- The path of one vault, from what decide() found: a short arc close to the obstacle, up to its crest over the
-- obstacle's middle and down to the floor behind, as points with their distance along it. A sprint finds the obstacle
-- further off: the arc is then the run's own, joined by a flat run-in. Over a drop and up onto something, `letGo` is
-- when the crest is reached: the path is level there and the capsule has not started down. Up onto something the way
-- there takes the clip's time, and `duration` is the whole clip, most of it spent on top.
function vault.plan(found, me)
    if found.climb then
        local c = vault.CLIMBS[found.climb]
        return { climb = found.climb, duration = c.length / vault.CLIMB_RATE, height = found.height, lip = found.lip,
            stand = found.stand,
            hang = math.max(0, found.lip - c.hang), hangAt = found.face - c.out }
    end
    local crest, peak, length = found.height + vault.CLEAR, found.middle, found.landing
    local runIn = math.max(0, found.distance - (me.radius + vault.RUN * vault.LEAD))
    local points, along = { { x = 0, z = 0, s = 0 } }, 0
    if runIn > 0 then
        along = runIn
        points[2] = { x = runIn, z = 0, s = runIn }
    end
    -- `from` is 0 under the crest and 1 at the path's end on that side, which is `base` high
    local function add(x, from, base)
        local z, last = base + (crest - base) * (1 - from ^ vault.ROUND), points[#points]
        along = along + math.sqrt((x - last.x) ^ 2 + (z - last.z) ^ 2)
        points[#points + 1] = { x = x, z = z, s = along }
    end
    for i = 1, vault.STEPS do add(runIn + (peak - runIn) * i / vault.STEPS, 1 - i / vault.STEPS, 0) end
    local toCrest = along
    for i = 1, vault.STEPS do add(peak + (length - peak) * i / vault.STEPS, i / vault.STEPS, found.floor) end
    local plan = { points = points, along = along, runIn = runIn, crest = crest, falls = found.drop }
    if found.onto then
        plan.onto, plan.toCrest = true, toCrest
        plan.duration, plan.letGo = vault.ONTO_TIME / vault.ONTO_RATE, vault.ONTO_RISE / vault.ONTO_RATE
    else
        plan.duration = math.max(vault.MIN_TIME, math.min(vault.MAX_TIME, (along - runIn) / math.min(me.speed, vault.RUN)))
        -- the crest is after the run-in, so this is at()'s inverse there
        plan.letGo = found.drop and plan.duration * (toCrest - runIn) / (along - runIn) or nil
    end
    return plan
end

-- Where the capsule is `t` seconds into the vault: cm ahead of its start, cm above it. The arc is followed at an even
-- pace along its length, so the steep ends do not snap the character up or down; a sprint's run-in is made up early on
-- top of it, so it comes in fast, is slower over the top and gets its speed back when the vault ends. Up onto something
-- the path ends at its crest (the game's own movement goes on from there), and slows down towards it. A climb has a
-- path of its own, by its clip's times.
function vault.at(plan, t)
    if plan.climb then -- a leap to hang from the top, then up over its edge to the standing spot
        local c, s = vault.CLIMBS[plan.climb], math.max(0, t) * vault.CLIMB_RATE
        local leap = math.min(1, s / c.grab)
        return plan.hangAt * leap + (plan.stand - plan.hangAt) * smooth((s - c.over) / (c.down - c.over)),
            plan.hang * (1 - (1 - leap) ^ 2) + (plan.lip - plan.hang) * smooth((s - c.grab) / (c.down - c.grab))
            -- what rises behind the edge is taken once over it, so the hands stay on the edge
            + (plan.height - plan.lip) * smooth((s - c.over) / (c.down - c.over))
    end
    local u = math.max(0, math.min(1, t / (plan.onto and plan.letGo or plan.duration)))
    local arc = plan.onto and (u + vault.ONTO_EASE * u * (1 - u)) * (plan.toCrest - plan.runIn)
        or u * (plan.along - plan.runIn)
    local s = arc + plan.runIn * math.min(1, u / vault.RUN_IN_BY)
    local points, i = plan.points, 2
    while points[i + 1] and points[i].s < s do i = i + 1 end
    local a, b = points[i - 1], points[i]
    local f = (s - a.s) / (b.s - a.s)
    return a.x + (b.x - a.x) * f, a.z + (b.z - a.z) * f
end

return vault
