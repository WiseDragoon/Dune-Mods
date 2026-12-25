-- Offline test of Scripts/vault.lua. Run from the repository root: lua5.4 ImprovedMovement/tests/vault_test.lua
local vault = dofile('ImprovedMovement/Scripts/vault.lua')
local world = dofile('ImprovedMovement/tests/fake_world.lua')
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end

local function runner(speed) return { speed = speed or 485, radius = 36, halfHeight = 92 } end
local function rail(at, height, depth) return { at, at + (depth or 55), 0, height or 108 } end
local function why(boxes, speed, noFloorFrom)
    local found, reason = vault.decide(world(boxes, noFloorFrom), runner(speed))
    return reason, found
end

local _, found = why({ rail(70) })
check(found and found.height == 108 and found.distance == 70 and found.floor == 0, 'the atreides railing is vaulted')
check(found.depth <= vault.MAX_DEPTH, 'and measured thin')
check(why({ rail(100) }) == 'nothing ahead', 'not before the capsule is nearly at it')
check(select(2, why({ rail(95) }, 790)), 'a sprint starts it a little earlier')
check(why({ rail(70) }, 200) == 'not running', 'walking does not vault')
check(why({ rail(70, 384) }) == 'too tall', 'a whole wall (384) is not climbed')
check(why({ rail(70, 40) }) == 'nothing ahead', 'a step is left to the game')
local crate = rail(70, 108, 140)
for _, speed in ipairs({ 485, 790 }) do
    local reason, up = why({ crate }, speed)
    check(reason == nil and up.onto and up.height == 108, 'a crate is vaulted up onto, at ' .. speed)
    local plan = vault.plan(up, runner(speed))
    local x, z = vault.at(plan, plan.letGo)
    check(not plan.falls and math.abs(z - (108 + vault.CLEAR)) < 0.01 and math.abs(x - up.middle) < 1,
        'and let go just over its top, not falling')
end
local _, up = why({ crate })
local over, onTop = vault.plan(select(2, why({ rail(70) })), runner()), vault.plan(up, runner())
for i = 1, vault.STEPS + 1 do
    local a, b = onTop.points[i], over.points[i]
    check(a.x == b.x and a.z == b.z, 'the way up is that over the railing')
end
-- at the clip's pace: slower than the run over the railing, which keeps its own
local rate = vault.ONTO_RATE
check(math.abs(onTop.duration - 1.2) < 0.001 and math.abs(onTop.letGo - 0.4) < 0.001 and over.duration < 0.61,
    'the way up onto it has its own time, between the old 0.6 s and the clip at its own speed')
local function speedAt(plan, t)
    local x0, z0 = vault.at(plan, t - 0.01)
    local x1, z1 = vault.at(plan, t)
    return math.sqrt((x1 - x0) ^ 2 + (z1 - z0) ^ 2) / 0.01
end
check(math.abs(speedAt(onTop, 0.01) - runner().speed) < 50, 'it starts at about the speed of the run')
check(math.abs(speedAt(onTop, onTop.letGo) - vault.pace(0)) < 20, 'and arrives on top at the speed it goes on with')
for _, speed in ipairs({ 300, 485, 790 }) do
    local p = vault.plan(select(2, why({ rail(speed > 485 and 125 or 58, 108, 140) }, speed)), runner(speed))
    local px, pz = 0, 0
    for frame = 1, math.ceil(p.letGo * 60) do
        local x, z = vault.at(p, frame / 60)
        check(x >= px and math.sqrt((x - px) ^ 2 + (z - pz) ^ 2) <= 15, 'up onto it: forward, no jump, at ' .. speed)
        px, pz = x, z
    end
end
check(vault.pace(0) == 290 * rate and vault.pace(0.3 / rate) == 300 * rate and vault.pace(5) == 245 * rate,
    'through the air, the landing, then one step into the run')
for i = 0, 60 do check(vault.pace(i / 40) >= 195 * rate, 'it never slows to a crouch on top') end
vault.ONTO_RATE = 2
check(vault.pace(0.25) == 440 and vault.plan(up, runner()).duration == 0.75, 'one rate scales it all')
vault.ONTO_RATE = rate
check(select(2, why({ rail(70, 60, 300) })).onto, 'a low box is got onto too')
check(select(2, why({ crate, { 90, 100, 108, 118 } })).height == 118, 'what lies on it is cleared')
check(why({ crate, { 144, 150, 108, 400 } }) == 'no room above', 'a post on top of it is in the way')
check(why({ crate, { 70, 210, 250, 400 } }) == 'no room above', 'so is a low ceiling over it')
check(why({ rail(70, 260, 140) }) == 'too tall', 'a tall block is not got onto')
-- a rail on a ledge run at on a slant: as deep as a crate along the way, with nothing behind it
for _, depth in ipairs({ 100, 135 }) do
    check(why({ rail(70, 108, depth) }, 485, 70 + depth) == 'long drop behind', 'no way up onto it at a run, ' .. depth)
    check(select(2, why({ rail(70, 108, depth) }, 790, 70 + depth)).onto, 'but at a sprint, ' .. depth)
end
local stairs, steep, ramp = {}, {}, {}
for i = 0, 11 do stairs[#stairs + 1] = { 5 + i * 30, 1000, i * 20, (i + 1) * 20 } end
for i = 0, 7 do steep[#steep + 1] = { 15 + i * 25, 1000, i * 25, (i + 1) * 25 } end
for i = 0, 40 do ramp[#ramp + 1] = { 5 + i * 5, 1000, 0, (i + 1) * 4 } end -- 39 degrees
for _, speed in ipairs({ 485, 790 }) do
    for name, boxes in pairs({ stairs = stairs, ['steep stairs'] = steep, ['a ramp'] = ramp }) do
        check(why(boxes, speed) == 'no step up', name .. ': run up, not vaulted, at ' .. speed)
    end
end
-- a slope that ends at a foundation: its crest is a little higher than the foundation, so it measures as a thin rail. The
-- heights are those of the user's log ("49 cm high, under 20 cm deep, floor behind at 44 cm", 128 cm ahead at 786 cm/s)
local function foundation(from, crest, floor)
    local boxes = {}
    for x = 5, from + 8, 1 do boxes[#boxes + 1] = { x, x + 1, 0, math.min(crest, (x + 1) * (crest - 2) / from) } end
    boxes[#boxes + 1] = { from + 9, 1000, 0, floor }
    return boxes
end
for _, case in ipairs({ { 128, 49, 44, 786 }, { 125, 47, 42, 786 }, { 103, 51, 42, 737 }, { 62, 47, 36, 441 } }) do
    check(why(foundation(case[1], case[2], case[3]), case[4]) == 'no step up',
        'up a slope onto a foundation: run up, not vaulted, at ' .. case[4])
end
local uphill = {}
for x = 5, 1000, 5 do uphill[#uphill + 1] = { x, x + 5, 0, x * 0.36 } end -- 20 degrees
uphill[#uphill + 1] = { 70, 125, 0, 25 + 108 - 10 }
check(select(2, why(uphill)), 'a railing on a slope is still vaulted')
check(why({ rail(70) }, 485, 125) == 'long drop behind', 'no vault off a ledge at a run')
for _, speed in ipairs({ 628, 790 }) do
    local reason, off = why({ rail(100) }, speed, 170)
    check(reason == nil and off.drop, 'a sprint vaults off one, at ' .. speed)
    local plan = vault.plan(off, runner(speed))
    local x, z = vault.at(plan, plan.letGo)
    check(math.abs(z - plan.crest) < 0.01 and math.abs(x - off.middle) < 1, 'and lets go at the top, over the obstacle')
    check(plan.letGo > plan.duration * vault.RUN_IN_BY and plan.letGo < plan.duration, 'part way through the vault')
end
local _, deep = why({ rail(100), { 165, 1000, -120, -100 } }, 790, 170)
check(deep and deep.floor == -100 and not deep.drop and not vault.plan(deep, runner(790)).letGo,
    'a sprint with a floor behind still lands on it')
local _, lower = why({ rail(70), { 125, 1000, -120, -100 } }, 485, 125)
check(lower and lower.floor == -100, 'a floor a metre lower behind is fine')
check(why({ rail(70), { 70, 125, 170, 400 } }) == 'no room above', 'a window is not an opening to go through')
check(why({ rail(70), { 70, 125, 290, 400 } }) == 'no room above', 'nor one too low for the whole body over the railing')
check(why({ rail(70), { 70, 125, 320, 400 } }) == nil, 'a ceiling above the head is fine')
check(why({ rail(70), { 195, 210, 0, 400 } }) == 'no room above', 'a wall 70 cm behind: the capsule would end up inside it')
check(why({ rail(70), { 195, 210, 0, 108 } }) == 'blocked behind', 'so would a second railing there')
check(why({ rail(70), { 260, 280, 0, 400 } }) == nil, 'a wall beyond the landing is fine')
check(why({ rail(70), { 170, 260, 0, 100 } }) == 'blocked behind', 'no vault into a second obstacle')
local slanted = world({ rail(88, 108, 60) })
local ahead = slanted.front
function slanted.front(low, high, reach) local d = ahead(low, high, reach + 18) if d then return d - 18 end end
check(vault.decide(slanted, runner()), 'on a slant the sweep touches before the line of travel does')

-- the path: tight around the obstacle
local me = runner()
local plan = vault.plan(found, me)
local x0, z0 = vault.at(plan, 0)
local x1, z1 = vault.at(plan, plan.duration)
check(x0 == 0 and math.abs(z0) < 0.01, 'it starts where the character is, on the floor')
check(math.abs(x1 - found.landing) < 0.01 and math.abs(z1 - found.floor) < 0.01, 'and ends on the floor behind')
check(found.landing < 220, 'the whole vault is short: about 2 m from start to landing')
local top, last = 0, 0
for i = 0, 100 do
    local x, z = vault.at(plan, plan.duration * i / 100)
    check(x >= last, 'always forward')
    last, top = x, math.max(top, z)
    if x >= found.distance and x <= found.distance + 55 then check(z > 100, 'it stays above the obstacle while over it') end
end
check(math.abs(top - plan.crest) < 1 and plan.crest == 113, 'the crest is just over the obstacle')
check(select(2, vault.at(plan, plan.duration * 0.25)) > plan.crest / 2, 'it rises early and steeply, close to the obstacle')
check(plan.duration >= vault.MIN_TIME and plan.duration <= vault.MAX_TIME, 'a vault takes about half a second')
-- no snap: at 60 frames a second the capsule moves a little each frame, from the first to the last
for _, speed in ipairs({ 300, 485, 790 }) do
    local p = vault.plan(found, runner(speed))
    local px, pz = 0, 0
    for frame = 1, math.ceil(p.duration * 60) do
        local x, z = vault.at(p, frame / 60)
        check(math.sqrt((x - px) ^ 2 + (z - pz) ^ 2) <= 15, 'no jump of more than 15 cm in a frame at ' .. speed)
        if frame == 1 then check(x > 1, 'it moves forward from the first frame') end
        px, pz = x, z
    end
end
-- a sprint: the same arc and time as the run's, joined from further back
local fast = runner(790)
check(vault.reach(fast) > 125 and vault.reach(fast) < 135, 'a sprint starts about half a metre earlier')
check(why({ rail(125) }) == 'nothing ahead', 'where a run does not yet')
local _, early = why({ rail(125) }, 790)
local _, near = why({ rail(vault.reach(me)) })
local quick, plain = vault.plan(early, fast), vault.plan(near, me)
check(quick.runIn > 45 and plain.runIn == 0, 'only the sprint has a run-in')
check(math.abs(quick.duration - plain.duration) < 0.001, 'a sprint takes as long over it as a run')
for i = 0, 20 do
    local t = plain.duration * (vault.RUN_IN_BY + (1 - vault.RUN_IN_BY) * i / 20)
    local x, z = vault.at(quick, t)
    local px, pz = vault.at(plain, t)
    check(math.abs((x - early.distance) - (px - near.distance)) < 1 and math.abs(z - pz) < 1,
        'from the hand on the rail on, it is where a run is')
end
local function pace(plan, from, to)
    local x0, z0 = vault.at(plan, plan.duration * from)
    local x1, z1 = vault.at(plan, plan.duration * to)
    return math.sqrt((x1 - x0) ^ 2 + (z1 - z0) ^ 2) / (plan.duration * (to - from))
end
check(pace(quick, 0, 0.1) > 700 and pace(quick, 0.5, 0.6) < 600, 'it comes in fast and is slower over the top')
local px, pz = 0, 0
for frame = 1, math.ceil(quick.duration * 60) do
    local x, z = vault.at(quick, frame / 60)
    check(math.sqrt((x - px) ^ 2 + (z - pz) ^ 2) <= 15, 'no jump of more than 15 cm in a frame on a sprint')
    px, pz = x, z
end
local far = vault.plan(lower, me)
check(math.abs(select(2, vault.at(far, far.duration)) + 100) < 0.01, 'down to a lower floor')

-- half a wall: climbed, to stand on top
local function wall(at, height, depth) return { at, at + (depth or 25), 0, height or 189 } end
for _, speed in ipairs({ 485, 790 }) do
    local name = speed > vault.SPRINT and 'sprint' or 'run'
    local reason, c = why({ wall(70) }, speed)
    check(reason == nil and c.climb == name and c.height == 189 and c.face == 72, 'a half wall is climbed, at ' .. speed)
    check(c.stand > 75 and c.stand < 95, 'to stand on it, thin as it is')
    local plan = vault.plan(c, runner(speed))
    local x, z = vault.at(plan, 0)
    check(x == 0 and z == 0, 'from where the run is')
    x, z = vault.at(plan, vault.CLIMBS[name].grab / vault.CLIMB_RATE)
    check(math.abs(x - (c.face - vault.CLIMBS[name].out)) < 0.01 and math.abs(z - (189 - vault.CLIMBS[name].hang)) < 0.01,
        'it leaps to hang from the top')
    x, z = vault.at(plan, plan.duration)
    check(math.abs(x - c.stand) < 0.01 and math.abs(z - 189) < 0.01 and not plan.falls and not plan.letGo,
        'and ends standing on it')
    local px, pz = 0, 0
    for frame = 1, math.ceil(plan.duration * 60) do
        x, z = vault.at(plan, frame / 60)
        check(z >= pz and math.sqrt((x - px) ^ 2 + (z - pz) ^ 2) <= 15, 'up: never down, no jump, at ' .. speed)
        px, pz = x, z
    end
end
check(select(2, why({ wall(70, 140) })).climb and select(2, why({ wall(70, 250) })).climb, 'from 140 to 250')
check(why({ wall(70, 251) }) == 'too tall', 'no higher')
check(select(2, why({ wall(70, 189, 200) })).stand == 72 + 30, 'on something deep it stands a little way in')
check(select(2, why({ wall(70, 189, 8) })).stand == 72 + 5, 'a very thin wall is climbed too')
check(why({ { 70, 76, 0, 160 }, { 76, 82, 0, 175 }, { 82, 130, 0, 184 } }) == 'top not flat', 'nothing round: a character')
check(why({ wall(70), { 0, 400, 360, 400 } }) == 'no room above', 'not under a low ceiling')
check(why({ wall(70), { 0, 400, 384, 400 } }) == nil, 'a room as high as a wall is enough')

-- a half wall with a roof laid on it, as measured in game: an edge 174 high and 32 deep, then the roof's surface at 190
for _, speed in ipairs({ 485, 790 }) do
    local roof = { { 70, 102, 0, 174 }, { 102, 500, 174, 190 } }
    local reason, c = why(roof, speed)
    check(reason == nil and c.climb and c.height == 190 and c.lip == 174, 'a half wall with a roof on it is climbed, at ' .. speed)
    local plan = vault.plan(c, runner(speed))
    local _, z = vault.at(plan, vault.CLIMBS[c.climb].grab / vault.CLIMB_RATE)
    check(math.abs(z - (174 - vault.CLIMBS[c.climb].hang)) < 0.01, 'the hands take the edge')
    local flat = vault.plan(select(2, why({ wall(70, 174, 200) }, speed)), runner(speed))
    local times = vault.CLIMBS[c.climb]
    for frame = math.ceil(times.grab / vault.CLIMB_RATE * 60), math.floor(times.over / vault.CLIMB_RATE * 60) do
        check(select(2, vault.at(plan, frame / 60)) == select(2, vault.at(flat, frame / 60)), 'the hands stay on the edge')
    end
    _, z = vault.at(plan, plan.duration)
    check(math.abs(z - 190) < 0.01, 'and it stands on the roof')
    local px, pz = 0, 0
    for frame = 1, math.ceil(plan.duration * 60) do
        local x
        x, z = vault.at(plan, frame / 60)
        check(z >= pz and math.sqrt((x - px) ^ 2 + (z - pz) ^ 2) <= 15, 'up the roof: never down, no jump, at ' .. speed)
        px, pz = x, z
    end
end
-- a thick roof on a half wall, as measured in game: an edge 188 high and 46 deep, then the roof's surface at 241
for _, speed in ipairs({ 485, 790 }) do
    local reason, c = why({ { 70, 118, 0, 188 }, { 118, 500, 188, 241 } }, speed)
    check(reason == nil and c.climb and c.height == 241 and c.lip == 188, 'a half wall with a thick roof is climbed, at ' .. speed)
    check(c.stand >= 118 + runner().radius / 2, 'to stand on the roof, not on the ledge short of it')
    local plan = vault.plan(c, runner(speed))
    local _, z = vault.at(plan, vault.CLIMBS[c.climb].grab / vault.CLIMB_RATE)
    check(math.abs(z - (188 - vault.CLIMBS[c.climb].hang)) < 0.01, 'the hands take the ledge')
    local px, pz = 0, 0
    for frame = 1, math.ceil(plan.duration * 60) do
        local x
        x, z = vault.at(plan, frame / 60)
        check(z >= pz and math.sqrt((x - px) ^ 2 + (z - pz) ^ 2) <= 15, 'up the thick roof: never down, no jump, at ' .. speed)
        px, pz = x, z
    end
    check(math.abs(pz - 241) < 0.01 and math.abs(px - c.stand) < 0.01, 'and it ends on it')
end
check(select(2, why({ wall(70, 241, 200) })).height == 241, 'the same height without a ledge is climbed too')
check(why({ wall(70), { 107, 500, 189, 260 } }) == 'no room above', 'something higher than a roof behind the edge is in the way')
check(why({ { 70, 118, 0, 188 }, { 118, 122, 188, 241 } }) == 'top not flat', 'a thin thing on the ledge is no roof')

print('vault_test: ' .. passed .. ' checks passed')
