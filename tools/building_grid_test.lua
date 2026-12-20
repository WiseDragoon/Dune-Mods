-- Offline test of shared/building_grid.lua (WiseCore's Scripts/shared/building_grid.lua) against a fake UE4SS: one building of Choam
-- "Twitch reward" pieces, the numbers measured in the user's game (2026-12-17 / 2026-12-20): floors 518 x 519 cm (a tile), observer
-- foundations 541 x 737 cm (not a tile), all on one 512 cm grid turned 170 degrees. Aimed at a foundation, grid() used to answer with the
-- building's first tile wherever it was (4 to 18 m from the aim), and Portals built a pillar there.
-- Run from the repository root: lua5.4 tools/building_grid_test.lua
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end
local function near(a, b, tol) return math.abs(a - b) <= (tol or 0.1) end

-- ---- fake UE4SS ------------------------------------------------------------------------------------------------
local Obj = {}
Obj.__index = Obj
function Obj:IsValid() return true end
function Obj:GetAddress() return self.address end
local nextAddress = 0x1000
local function obj(t)
    nextAddress = nextAddress + 0x10
    t.address = nextAddress
    return setmetatable(t, Obj)
end

local FLOOR_MESH = obj({ box = { 518, 519, 85 } })       -- a tile
local FOUNDATION_MESH = obj({ box = { 541, 737, 395 } }) -- not a tile
function FOUNDATION_MESH:GetBoundingBox() return { Min = { X = -270.5, Y = -368.5, Z = 0 }, Max = { X = 270.5, Y = 368.5, Z = 395 } } end
function FLOOR_MESH:GetBoundingBox() return { Min = { X = -259, Y = -259.5, Z = 0 }, Max = { X = 259, Y = 259.5, Z = 85 } } end

local function quat(yawDeg) local h = math.rad(yawDeg) / 2 return { X = 0, Y = 0, Z = math.sin(h), W = math.cos(h) } end
-- an instanced component: its instances are { x, y, yawDegrees }
local function component(mesh, instances)
    local c = obj({ StaticMesh = mesh, instances = instances })
    function c:GetInstanceCount() return #self.instances end
    function c:GetInstanceTransform(i, t)
        local e = self.instances[i + 1]
        if not e then return false end
        t.Translation, t.Rotation = { X = e[1], Y = e[2], Z = 7273 }, quat(e[3])
        return true
    end
    return c
end
local function building(origin, yaw, comps)
    local b = obj({ comps = comps, origin = origin, yaw = yaw })
    function b:K2_GetComponentsByClass() local l = {} for _, c in ipairs(self.comps) do l[#l + 1] = { get = function() return c end } end return l end
    function b:K2_GetActorRotation() return { Yaw = self.yaw } end
    function b:K2_GetActorLocation() return { X = self.origin[1], Y = self.origin[2], Z = 0 } end
    function b:IsA() return true end
    return b
end

-- The user's building: floors at cells (0,0) (1,0) (0,1) (1,1) of a grid through 122312.9, 55617.8, foundations at cells -3..-1 by 0..2.
-- The first floor instance listed is cell (0, 2), the tile grid() used to return for every foundation.
local floors = component(FLOOR_MESH, { { 122490.7, 56626.2, -10 }, { 122312.9, 55617.8, -10 }, { 122817.1, 55528.9, -10 },
    { 122401.8, 56122.0, -10 }, { 122906.0, 56033.1, -10 } })
local foundations = component(FOUNDATION_MESH, { { 120978.0, 56892.9, 170 }, { 120889.1, 56388.7, 170 }, { 121482.3, 56804.0, 170 },
    { 121393.4, 56299.8, 170 }, { 120800.2, 55884.5, 170 }, { 121986.5, 56715.1, 170 }, { 121304.4, 55795.6, 170 },
    { 121897.6, 56210.9, 170 }, { 121808.7, 55706.7, 170 } })
local base = building({ 120000, 55000 }, 170, { foundations, floors }) -- the foundations' component comes first, as in the game

-- what a line trace straight down finds: `struck` = { comp, item }, or nothing
local struck
local kismet = obj({})
function kismet:LineTraceSingle(_, _, _, _, _, _, _, hit)
    if not struck then return false end
    hit.HitObjectHandle = { Actor = { Get = function() return struck.actor end } }
    hit.Component = { Get = function() return struck.comp end }
    hit.Item = struck.item
    return true
end
local ctx = obj({})
local buildingClass = obj({})
function StaticFindObject(path)
    if path == '/Script/Engine.Default__KismetSystemLibrary' then return kismet end
    if path == '/Script/DuneSandbox.BuildingBase' then return buildingClass end
    return {}
end
function FindAllOf() return { base } end
local grid = dofile('shared/building_grid.lua')

-- ---- the tests -------------------------------------------------------------------------------------------------
-- 1. aimed at a tile-sized floor: that tile, as before
struck = { actor = base, comp = floors, item = 2 }
local f, under = grid.grid({ x = 122800, y = 55500, z = 7275 }, ctx, {})
check(f and under and near(f.x, 122817.1) and near(f.y, 55528.9) and near(f.yaw, 170), 'a tile-sized floor: its own tile and the building\'s yaw')

-- 2. aimed at an observer foundation (not a tile): the cell under the aim, not the building's first tile
struck = { actor = base, comp = foundations, item = 3 }
f, under = grid.grid({ x = 121506.7, y = 56291.3, z = 7274.6 }, ctx, {}) -- the recorder's tick 246
check(f and under, 'a foundation: a frame, with a building under it')
check(near(f.x, 121393.4) and near(f.y, 56299.8), string.format('a foundation: the cell the aim is in (%.1f, %.1f)', f.x, f.y))
check(near(f.yaw, 170), 'a foundation: the building\'s yaw')

-- 3. the same for aims over the whole foundation: never the building's first tile (122490.7, 56626.2), always within half a cell
for _, a in ipairs({ { 121121.3, 56390.6 }, { 121700, 55800 }, { 121482, 56800 }, { 120800, 55880 }, { 121990, 56700 } }) do
    f = grid.grid({ x = a[1], y = a[2], z = 7274.6 }, ctx, {})
    local cells = (f.x - 122312.9) * math.cos(math.rad(170)) + (f.y - 55617.8) * math.sin(math.rad(170))
    check(math.sqrt((f.x - a[1]) ^ 2 + (f.y - a[2]) ^ 2) <= 512 * math.sqrt(2) / 2 + 0.5,
        string.format('aim %.0f %.0f: the cell is within half a diagonal of it (%.0f cm)', a[1], a[2], math.sqrt((f.x - a[1]) ^ 2 + (f.y - a[2]) ^ 2)))
    check(near(cells / 512, math.floor(cells / 512 + 0.5), 0.001), 'aim ' .. a[1] .. ': the cell is on the grid through the floors')
end

-- 4. a point already in the first tile's cell gets that tile back (the snap never moves a tile that is under the aim)
struck = { actor = base, comp = foundations, item = 3 }
f = grid.grid({ x = 122480, y = 56600, z = 7274.6 }, ctx, {})
check(near(f.x, 122490.7) and near(f.y, 56626.2), 'a point in the first tile\'s own cell: that tile')

-- 5. a building with no tile-sized piece at all: the grid through its origin, counted to the cell under the aim (it was the origin itself)
local lone = building({ 121000, 56000 }, 0, { component(FOUNDATION_MESH, { { 121000, 56000, 0 } }) })
struck = { actor = lone, comp = lone.comps[1], item = 0 }
function FindAllOf() return { lone } end
f = grid.grid({ x = 122600, y = 57100, z = 7274.6 }, ctx, {})
check(near(f.x, 121000 + 3 * 512) and near(f.y, 56000 + 2 * 512), string.format('no tile-sized piece: the cell under the aim on the origin\'s grid (%.1f, %.1f)', f.x, f.y))

print(string.format('building_grid_test: %d checks passed', passed))
