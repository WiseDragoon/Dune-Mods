-- Offline test for Portals/Scripts/near.lua against a fake world: lua5.4 Portals/tests/near_test.lua (from the repository root).
local passed, failed = 0, 0
local function check(cond, what) if cond then passed = passed + 1 else failed = failed + 1 print('FAIL: ' .. what) end end

local function object(t) t.IsValid = function() return true end return t end
local surfaces, looks = nil, 0
-- what lies at a place: heights of a placed floor, or { height, actor }
local function actor(class) return object({ GetClass = function() return object({ GetFName = function() return { ToString = function() return class end } end }) end }) end
local FLOOR, HILL, CHEST, ROCK, ROOF = actor('BP_DuneBuildingBase_C'), actor('LandscapeStreamingProxy'), actor('BP_SpiceSiloContainer_C'), actor('StaticMeshActor'), actor('BP_DuneBuildingBase_C')
local kismet = object({ LineTraceSingle = function(_, _, from, to, _, _, ignore, _, hit)
    looks = looks + 1
    local best, what
    for _, s in ipairs(surfaces(from.X, from.Y)) do
        local z, a = s, FLOOR
        if type(s) == 'table' then z, a = s[1], s[2] end
        local skipped = false
        for _, i in ipairs(ignore) do skipped = skipped or i == a end
        if not skipped and z <= from.Z and z >= to.Z and (not best or z > best) then best, what = z, a end
    end
    if best then hit.ImpactPoint, hit.HitObjectHandle = { Z = best }, { Actor = { Get = function() return what end } } end
    return best ~= nil
end })
function StaticFindObject() return kismet end

local M = dofile('Portals/Scripts/near.lua')
local world = object({})
local gate = { x = 0, y = 0, z = 0, fx = 1, fy = 0, half = 512, height = 768, yaw = 0 } -- facing +X
local tank = { radius = 700, half = 250 }
local steps = math.ceil(M.RINGS / M.PER_STEP) * #M.PASSES

surfaces = function() return { 0 } end
local all, count, most = {}, 0, 0
for step = 1, steps do
    looks = 0
    local list = M.places(world, gate, tank, nil, step, {})
    most = math.max(most, looks)
    for _, p in ipairs(list) do all[#all + 1] = p end
    if step == 1 then count = #list end
end
check(M.places(world, gate, tank, nil, steps + 1, {}) == nil, 'after the last step there is nothing more')
check(all[1].x == 760 and all[1].y == 0 and all[1].z == 280 and all[1].floor == 0, 'the first place is right in front, its underside 30 cm over the floor')
check(count > 20 and most < 700, 'some 650 looks at most in one step')
local inGate, far = 0, 0
for _, p in ipairs(all) do
    if math.abs(p.x) < 759 and math.abs(p.y) < 512 + 759 then inGate = inGate + 1 end
    far = math.max(far, math.sqrt((p.x - 760) ^ 2 + p.y ^ 2))
end
check(inGate == 0, 'no place is in the opening')
check(math.abs(far - 6000) < 1, 'the last ring is 60 m out')

local list = M.places(world, gate, tank, { x = 760, y = 0, radius = 50 }, 1, {})
local close = 0
for _, p in ipairs(list) do if math.sqrt((p.x - 760) ^ 2 + p.y ^ 2) < 810 then close = close + 1 end end
check(#list > 0 and close == 0, 'none is on the player')

surfaces = function(x) return x < 3000 and { 0 } or {} end
local over = 0
for step = 1, steps do for _, p in ipairs(M.places(world, gate, tank, nil, step, {})) do if p.x + tank.radius >= 3000 then over = over + 1 end end end
check(over == 0, 'none hangs over ground that is not there')

surfaces = function(x) return { x % 1400 < 700 and 0 or 260 } end
local perPass, even = steps // #M.PASSES, 0
for step = 1, 3 * perPass do even = even + #M.places(world, gate, tank, nil, step, {}) end
check(even == 0, 'even ground is wanted first')
local rough = M.places(world, gate, tank, nil, 3 * perPass + 1, {})
check(#rough > 0 and rough[1].floor == 260 and rough[1].z == 540, 'the last looks take any, over its highest point')

surfaces = function() return { -5000 } end
check(#M.places(world, gate, tank, nil, 1, {}) == 0, 'terrain 50 m under the portal is not its ground')

-- never under the ground: the floor runs into a hill from x = 2000 on, whose surface is 6 m over it (the look from 3 m over the floor does not see it)
surfaces = function(x) return x > 2000 and { 0, { 600, HILL } } or { 0 } end
local inside, open, onHill = 0, 0, 0
for step = 1, steps do
    for _, p in ipairs(M.places(world, gate, tank, nil, step, {})) do
        if p.x + tank.radius > 2000 and p.floor == 0 then inside = inside + 1 elseif p.floor == 600 then onHill = onHill + 1 else open = open + 1 end
    end
end
check(inside == 0 and open > 0 and onHill > 0, 'no place on the part of a floor that is inside a hill; those beside it and on top of the hill count')
surfaces = function() return { 0, { 900, ROOF }, { 5000, ROCK } } end
check(#M.places(world, gate, tank, nil, 1, {}) == count, 'a roof or a rock over a place is not the ground: it counts')
surfaces = function() return { 0, { 900, ROOF }, { 5000, HILL } } end
check(#M.places(world, gate, tank, nil, 1, {}) == 0, 'terrain over the roof: the whole room is under the ground')

-- not on top of a chest, unless nothing else is left
surfaces = function(x, y) return y > 0 and { 0, { 179, CHEST } } or { 0 } end
local onChest = 0
for step = 1, 3 * perPass do for _, p in ipairs(M.places(world, gate, tank, nil, step, {})) do if p.floor == 179 then onChest = onChest + 1 end end end
check(onChest == 0, 'not on top of chests while there is free floor')

print(string.format('Portals near tests: %d checks passed%s', passed, failed > 0 and (', ' .. failed .. ' FAILED') or ''))
if failed > 0 then os.exit(1) end
return passed
