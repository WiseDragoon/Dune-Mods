-- Offline test of Scripts/vault.lua. Run from the repository root: lua5.4 ImprovedMovement/tests/vault_test.lua
local vault = dofile('ImprovedMovement/Scripts/vault.lua')
local world = dofile('ImprovedMovement/tests/fake_world.lua')
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end

local function runner(speed) return { speed = speed or 485, radius = 36, jump = 642, gravity = 980 * 1.75 } end
local function rail(at, height, depth) return { at, at + (depth or 15), 0, height or 108 } end
local function why(boxes, speed, noFloorFrom)
    local found, reason = vault.decide(world(boxes, noFloorFrom), runner(speed))
    return reason, found
end

local _, found = why({ rail(130) })
check(found and found.height == 108 and found.distance == 130 and found.floor == 0, 'the atreides railing is vaulted')
check(found.depth <= vault.MAX_DEPTH, 'and measured thin')
check(why({ rail(245) }) == 'not yet', 'not before the take-off point')
check(why({ rail(300) }) == 'nothing ahead', 'nothing is looked for further than a jump reaches')
check(why({ rail(130) }, 200) == 'not running', 'walking does not vault')
check(why({ rail(130, 189) }) == 'too tall', 'the half wall (189) is not vaulted')
check(why({ rail(100, 40) }) == 'nothing ahead', 'a step is left to the game')
check(why({ rail(130, 108, 140) }) == 'too deep', 'a crate is not a railing')
local stairs = { { 70, 400, 0, 60 }, { 100, 400, 60, 80 }, { 130, 400, 80, 100 }, { 160, 400, 100, 120 } }
check(why(stairs) == 'too deep', 'stairs are not vaulted')
check(why({ rail(130) }, 485, 145) == 'long drop behind', 'no vault off a ledge')
local _, lower = why({ rail(130), { 145, 1000, -120, -100 } }, 485, 145)
check(lower and lower.floor == -100, 'a floor a metre lower behind is fine')
check(why({ rail(130), { 130, 145, 170, 400 } }) == 'no room above', 'a window is not an opening to jump through')
check(why({ rail(130), rail(190, 80, 100) }) == 'blocked behind', 'no vault into a second obstacle')

local slanted = world({ rail(148, 108, 60) })
local ahead = slanted.front
function slanted.front(low, high, reach) local d = ahead(low, high, reach) if d then return d - 18 end end
check(vault.decide(slanted, runner()), 'on a slant the sweep touches before the line of travel does')

local me = runner()
check(vault.takeoff(108, me) > vault.takeoff(60, me), 'a taller obstacle needs an earlier jump')
check(vault.takeoff(108, runner(600)) > vault.takeoff(108, me), 'so does a faster run')
check(vault.takeoff(108, me) > 215 and vault.takeoff(108, me) < 255, 'about 2.35 m before the railing at a run')
check(vault.takeoff(200, me) == nil, 'no take-off point for what a jump cannot reach')

print('vault_test: ' .. passed .. ' checks passed')
