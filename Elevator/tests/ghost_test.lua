-- Offline test of Scripts/ghost.lua (the car's ghost: its tiles in the game's translucent build material) against a fake
-- UE4SS: a world that spawns StaticMeshActors, a material library, the brush handler's material and BuildingSettings' colours.
-- Run from the repository root: lua5.4 Elevator/tests/ghost_test.lua
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end
local function near(a, b) return math.abs(a - b) < 0.001 end

-- ---- fake UE4SS ------------------------------------------------------------------------------------------------
local byPath, serial = {}, 0
local Obj = {}
Obj.__index = Obj
function Obj:IsValid() return not self.gone end
function Obj:GetFullName() return 'Class ' .. self.path end
local function obj(path, t)
    serial = serial + 1
    t = t or {}
    t.path = path .. (t.unique and ('_' .. serial) or '')
    t.calls = {}
    byPath[t.path] = t
    return setmetatable(t, Obj)
end
function StaticFindObject(path) return byPath[path] end
function FName(s) return s end
local meshSlots = { ['/Game/M/Square'] = 3, ['/Game/M/Triangle'] = 1, ['/Game/M/Other'] = 2 }
function LoadAsset(path)
    if not meshSlots[path] then return nil end
    return byPath[path] or obj(path, { slots = meshSlots[path] })
end

local mids, actors = {}, {}
local material = obj('/Game/Mat/MI_Brush')
local kml = obj('/Script/Engine.Default__KismetMaterialLibrary')
function kml:CreateDynamicMaterialInstance(_, base, name)
    local m = obj('/Game/Mat/MID', { unique = true, base = base, vectors = {} })
    function m:SetVectorParameterValue(n, c) self.vectors[n] = c end
    mids[#mids + 1] = m
    return m
end
local settings = obj('/Script/DuneSandbox.Default__BuildingSettings')
settings.m_CanBuildHologramBrushColors = { ForEach = function(_, f) f(1, { get = function() return { R = 0, G = 1, B = 0.455, A = 1 } end }) end }
local meshActor = obj('/Script/Engine.StaticMeshActor')

local function component()
    local c = obj('/Game/Comp', { unique = true, visible = true, slots_set = {}, count = 0 })
    function c:SetMobility(m) self.mobility = m end
    function c:SetForceDisableNanite(v) self.forceNoNanite = v end
    function c:SetCastShadow(v) self.shadow = v end
    function c:SetCollisionEnabled(v) self.collision = v end
    function c:SetStaticMesh(m) self.mesh = m self.meshSets = (self.meshSets or 0) + 1 self.slots_set = {} end
    function c:GetNumMaterials() return self.mesh and self.mesh.slots or 0 end
    function c:SetMaterial(i, m) self.slots_set[i] = m end
    function c:SetVisibility(v) self.visible = v end
    function c:SetCustomPrimitiveDataFloat(i, v) self.primitive = v end
    return c
end
local world = {}
function world:SpawnActor(cls, loc, rot)
    assert(cls == meshActor, 'spawns StaticMeshActors')
    local a = obj('/Game/Maps/World.World:PersistentLevel.StaticMeshActor', { unique = true, loc = loc, yaw = rot.Yaw })
    a.StaticMeshComponent = component()
    function a:K2_SetActorLocationAndRotation(l, r) self.loc, self.yaw, self.moves = l, r.Yaw, (self.moves or 0) + 1 end
    actors[#actors + 1] = a
    return a
end
local pawn = obj('/Game/Pawn')
local currentWorld = world
function pawn:GetWorld() return currentWorld end
setmetatable(world, { __index = Obj })
world.IsValid = function() return true end
world.GetAddress = function() return 1 end
local world2 = setmetatable({ SpawnActor = world.SpawnActor, IsValid = world.IsValid, GetAddress = function() return 2 end }, getmetatable(world))
local handler = obj('/Game/Handler', { m_BuildingBrushMaterial = material })
local noHandler = obj('/Game/Handler2')

-- ---- the module -------------------------------------------------------------------------------------------------
local logs = {}
local ghost = dofile('Elevator/Scripts/ghost.lua').new(function(s) logs[#logs + 1] = s end)

-- no build material to copy (the brush handler has none): nothing is shown, and it says so once
check(ghost.show(pawn, noHandler, { { mesh = '/Game/M/Square', x = 0, y = 0, z = 0, yaw = 0 } }) == false and #actors == 0, 'no build material: nothing spawned')
ghost.show(pawn, noHandler, { { mesh = '/Game/M/Square', x = 0, y = 0, z = 0, yaw = 0 } })
check(#logs == 1 and logs[1]:find('no build material'), 'it says so once')

-- two tiles: one actor each, in the build material, as measured in game
local two = { { mesh = '/Game/M/Square', x = 10, y = 20, z = 30, yaw = 90 }, { mesh = '/Game/M/Triangle', x = 40, y = 50, z = 30, yaw = 180 } }
check(ghost.show(pawn, handler, two) == true and #actors == 2, 'two tiles: two actors')
check(#mids == 1 and mids[1].base == material and near(mids[1].vectors.ColorWithStability.G, 1) and near(mids[1].vectors.ColorWithoutStability.B, 0.455),
    "one copy of the brush's material, both colours the game's can-build green")
for i, a in ipairs(actors) do
    local c = a.StaticMeshComponent
    check(c.mobility == 2 and a.StaticMeshComponent.bDisallowNanite == true and c.forceNoNanite == true and c.collision == 0 and c.shadow == false,
        'ghost ' .. i .. ': movable, no Nanite, no collision, no shadow')
    check(c.visible and c.primitive == 1.0, 'ghost ' .. i .. ': shown, the brush\'s primitive data')
    for k = 0, c.mesh.slots - 1 do check(c.slots_set[k] == mids[1], 'ghost ' .. i .. ': slot ' .. k .. ' in the build material') end
end
check(actors[1].StaticMeshComponent.mesh.path == '/Game/M/Square' and actors[2].StaticMeshComponent.mesh.path == '/Game/M/Triangle', 'each tile its mesh')
check(near(actors[1].loc.X, 10) and near(actors[1].loc.Y, 20) and near(actors[1].loc.Z, 30) and near(actors[1].yaw, 90), 'the first at its place and angle')

-- the same tiles elsewhere: moved, not spawned again, not painted again
local meshSets = actors[1].StaticMeshComponent.meshSets
two[1].x, two[1].yaw = 11, 120
ghost.show(pawn, handler, two)
check(#actors == 2 and #mids == 1 and near(actors[1].loc.X, 11) and near(actors[1].yaw, 120), 'moved, not spawned again')
check(actors[1].StaticMeshComponent.meshSets == meshSets, 'the same mesh is not set again')

-- another mesh: set and every slot painted again (a mesh brings its own materials)
two[1].mesh = '/Game/M/Other'
ghost.show(pawn, handler, two)
local c1 = actors[1].StaticMeshComponent
check(c1.mesh.path == '/Game/M/Other' and c1.slots_set[0] == mids[1] and c1.slots_set[1] == mids[1], 'another mesh: its slots are in the build material')

-- fewer tiles: the others are hidden (visibility only: the mesh stays, setting one again is dear)
ghost.show(pawn, handler, { two[1] })
local c2 = actors[2].StaticMeshComponent
local sets2 = c2.meshSets
check(c2.visible == false and c2.mesh ~= nil and c1.visible and c1.mesh ~= nil, 'a tile less: its ghost is hidden, with its mesh')

-- hide: all of them, the same way; hiding again does nothing
ghost.hide()
check(c1.visible == false and c2.visible == false and c1.mesh ~= nil and c2.mesh ~= nil, 'hidden: visibility only, the meshes stay')
local sets = c1.meshSets
ghost.hide() ghost.hide()
check(c1.meshSets == sets, 'hiding again does nothing')

-- shown again after a hide: no mesh set again, no new material, visible
ghost.show(pawn, handler, two)
check(#actors == 2 and #mids == 1 and c1.visible and c2.visible and c1.meshSets == sets and c2.meshSets == sets2 and c1.slots_set[0] == mids[1],
    'shown again: visible, and no mesh set again')

-- release (the preview is gone): no mesh left (Elevator's start-up pass would take back a Movable StaticMeshActor showing a car tile mesh)
ghost.release()
check(c1.visible == false and c2.visible == false and c1.mesh == nil and c2.mesh == nil, 'released: hidden, no mesh left')
ghost.show(pawn, handler, two)
check(c1.mesh and c1.visible and c1.slots_set[0] == mids[1] and c2.mesh and c2.visible and #actors == 2, 'shown after a release: mesh and material again')

-- a new world: the old actors went with it, and the pool does not look for them (a lookup of a gone object costs ~34 ms in game,
-- and a 5x9 car leaves 45): it forgets them on being handed another world, and makes new ones and a new material copy
for _, a in ipairs(actors) do a.gone = true byPath[a.path] = nil end
mids[1].gone = true byPath[mids[1].path] = nil
currentWorld = world2
local misses, realFind = 0, StaticFindObject
function StaticFindObject(path) local o = realFind(path) if o == nil then misses = misses + 1 end return o end
check(ghost.show(pawn, handler, two) == true and #actors == 4 and #mids == 2, 'after the world changed: new actors and a new material copy')
check(misses == 0, 'and not one lookup of an object that is gone')
check(actors[3].StaticMeshComponent.slots_set[0] == mids[2], 'in the new copy')
StaticFindObject = realFind
-- forget() does the same when main.lua sees the other world first
ghost.forget()
check(ghost.show(pawn, handler, { two[1] }) == true and #actors == 5 and #mids == 3, 'forgotten: new actors and a new material copy, whatever came before')
ghost.show(pawn, handler, two)

-- a big car: the new actors come in a dozen at a time, and show says there is more until all are there
local big = {}
for i = 1, 30 do big[i] = { mesh = '/Game/M/Triangle', x = i, y = 0, z = 0, yaw = 0 } end
local before = #actors
local ok1, more1 = ghost.show(pawn, handler, big)
check(ok1 == true and more1 == true and #actors - before == 12, 'a 30-tile car: 12 new actors, and it says there is more')
local ok2, more2 = ghost.show(pawn, handler, big)
check(ok2 == true and more2 == true and #actors - before == 24, 'the next call: 12 more')
local ok3, more3 = ghost.show(pawn, handler, big)
check(ok3 == true and not more3 and #actors - before == 28, 'the last call: the rest, and nothing more to come')
check(actors[#actors].StaticMeshComponent.visible and near(actors[#actors].loc.X, 30), 'every tile is shown, the last at its place')

-- a mesh that cannot be loaded: nothing stays shown

check(ghost.show(pawn, handler, { { mesh = '/Game/M/Missing', x = 0, y = 0, z = 0, yaw = 0 } }) == false
    and actors[5].StaticMeshComponent.visible == false and actors[6].StaticMeshComponent.visible == false, 'a mesh that does not load: false, and every ghost hidden')

print(passed .. ' checks passed')
