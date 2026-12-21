-- Offline test of Scripts/vault.lua. Run from the repository root: lua5.4 ImprovedMovement/tests/vault_test.lua
local vault = dofile('ImprovedMovement/Scripts/vault.lua')
local world = dofile('ImprovedMovement/tests/fake_world.lua')
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end

local function runner(speed) return { speed = speed or 485, radius = 36 } end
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
check(why({ rail(70, 189) }) == 'too tall', 'the half wall (189) is not vaulted')
check(why({ rail(70, 40) }) == 'nothing ahead', 'a step is left to the game')
check(why({ rail(70, 108, 140) }) == 'too deep', 'a crate is not a railing')
local stairs = { { 60, 400, 0, 60 }, { 90, 400, 60, 80 }, { 120, 400, 80, 100 }, { 150, 400, 100, 120 } }
check(why(stairs) == 'too deep', 'stairs are not vaulted')
check(why({ rail(70) }, 485, 125) == 'long drop behind', 'no vault off a ledge')
local _, lower = why({ rail(70), { 125, 1000, -120, -100 } }, 485, 125)
check(lower and lower.floor == -100, 'a floor a metre lower behind is fine')
check(why({ rail(70), { 70, 125, 170, 400 } }) == 'no room above', 'a window is not an opening to go through')
check(why({ rail(70), { 170, 260, 0, 100 } }) == 'blocked behind', 'no vault into a second obstacle')
local slanted = world({ rail(88, 108, 60) })
local ahead = slanted.front
function slanted.front(low, high, reach) local d = ahead(low, high, reach + 18) if d then return d - 18 end end
check(vault.decide(slanted, runner()), 'on a slant the sweep touches before the line of travel does')

-- the path: tight around the obstacle
local me = runner()
local plan = vault.plan(found, me)
local function at(u) return vault.at(plan, u * plan.duration) end
local x0, z0 = at(0)
local x1, z1 = at(1)
check(x0 == 0 and math.abs(z0) < 0.01, 'it starts where the character is, on the floor')
check(math.abs(x1 - found.landing) < 0.01 and math.abs(z1 - found.floor) < 0.01, 'and ends on the floor behind')
check(found.landing < 220, 'the whole vault is short: about 2 m from start to landing')
local top, last = 0, 0
for i = 0, 100 do
    local x, z = at(i / 100)
    check(x >= last, 'always forward')
    last, top = x, math.max(top, z)
end
check(math.abs(top - plan.crest) < 0.5 and plan.crest == 113, 'the crest is just over the obstacle')
for i = 0, 100 do
    local x, z = at(i / 100)
    if x >= found.distance and x <= found.distance + 55 then check(z > 100, 'it stays above the obstacle while over it') end
end
check(select(2, at(0.1)) > plan.crest / 2, 'it rises steeply, close to the obstacle')
check(plan.duration >= vault.MIN_TIME and plan.duration <= vault.MAX_TIME, 'a vault takes about half a second')
local far = vault.plan(lower, me)
check(math.abs(select(2, vault.at(far, far.duration)) + 100) < 0.01, 'down to a lower floor')

print('vault_test: ' .. passed .. ' checks passed')
