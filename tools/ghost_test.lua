-- Offline test of shared/ghost.lua (WiseCore's Scripts/shared/ghost.lua: the Elevator's car ghost and the Storage Sorter's
-- crane ghost, meshes in the game's translucent build material, and the lookup of the player's build preview) against a fake
-- UE4SS: a world that spawns StaticMeshActors, a material library, the brush handler's material and BuildingSettings' colours.
-- Run from the repository root: lua5.4 tools/ghost_test.lua
local passed = 0
local noPart = false -- the game refuses the silent part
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
    function a:SetActorScale3D(v) self.size, self.scaleSets = v.X, (self.scaleSets or 0) + 1 end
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
local ghost = dofile('shared/ghost.lua').new(function(s) logs[#logs + 1] = s end)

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

-- size: a tile's scale (1 when left out) is set on its actor, only when it differs from what the actor has, and a pooled actor
-- reused for a tile of another size gets that size
ghost.hide()
local sized = { { mesh = '/Game/M/Square', x = 0, y = 0, z = 0, yaw = 0, scale = 0.75 }, { mesh = '/Game/M/Square', x = 5, y = 0, z = 0, yaw = 0 } }
ghost.show(pawn, handler, sized)
check(near(actors[5].size, 0.75) and (actors[6].size == nil or near(actors[6].size, 1)), 'a tile with a scale is drawn at it; one without is not scaled')
local sets1 = actors[5].scaleSets
ghost.show(pawn, handler, sized)
check(actors[5].scaleSets == sets1, 'the same size is not set again')
sized[1].scale = nil
sized[2].scale = 0.5
ghost.show(pawn, handler, sized)
check(near(actors[5].size, 1) and near(actors[6].size, 0.5), 'the actors of the same places taken by tiles of another size: back to 1, and to 0.5')

-- the player's build preview: the handler, and the placeable's brush, hologram and row
local lookups = dofile('shared/ghost.lua')
local PlaceableBrush = obj('/Script/DuneSandbox.PlaceableBrush')
local BuildingBrush = obj('/Game/OtherBrush')
function BuildingBrush:IsA() return false end
function PlaceableBrush:IsA() return false end
local hologram = obj('/Game/Hologram', { m_BuildingType = { Name = { ToString = function() return 'WC_VehicleCrane' end } } })
local brush = obj('/Game/Brush', { m_PlaceableBlueprint = hologram })
function brush:IsA(c) return c == PlaceableBrush end
local buildHandler = obj('/Game/BuildHandler', { m_BuildableBrush = brush })
local pc = obj('/Game/Controller', { Pawn = obj('/Game/Pawn2', { m_DuneBuildSystemComponent = { IsValid = function() return true end, m_BrushHandler = buildHandler } }) })
function FindFirstOf(c) if c == 'DunePlayerController' then return pc end end
check(lookups.handler() == buildHandler, 'the build handler is found through the player controller, its pawn and the build component')
local b, h, row = lookups.placeable(buildHandler)
check(b == brush and h == hologram and row == 'WC_VehicleCrane', 'a placeable preview: its brush, its hologram and its row')
buildHandler.m_BuildableBrush = BuildingBrush
check(lookups.placeable(buildHandler) == nil, 'a brush that is not a placeable brush: nothing')
buildHandler.m_BuildableBrush = nil
check(lookups.placeable(buildHandler) == nil, 'no brush: nothing')
buildHandler.m_BuildableBrush = brush
hologram.m_BuildingType = nil
local b2, h2, row2 = lookups.placeable(buildHandler)
check(b2 == brush and h2 == hologram and row2 == nil, 'a row that cannot be read: the brush and hologram, and no row')

-- the pieces the build tool is carrying (the Move tool): the brush's preview, its linked piece, the build character's "being moved"
local function count(set) local n = 0 for _ in pairs(set) do n = n + 1 end return n end
local placed = obj('/Game/PlacedPiece')
function placed:GetAddress() return 0x1111 end
function hologram:GetAddress() return 0x2222 end
local linkedPiece = obj('/Game/LinkedPiece')
function linkedPiece:GetAddress() return 0x3333 end
local beingMoved = obj('/Game/BeingMoved')
function beingMoved:GetAddress() return 0x4444 end
local carried = lookups.carried()
check(carried[0x2222] == true and count(carried) == 1, 'a new piece out: only its hologram is the build tool\'s (a set of addresses)')
brush.m_PlaceableBlueprint = placed -- moving: the piece itself is the preview
brush.m_LinkedPlaceable = linkedPiece
buildHandler.m_BuildingPlayerCharacterComponent = obj('/Game/CharComponent', { m_PlaceableBeingMoved = beingMoved })
carried = lookups.carried()
check(carried[0x1111] and carried[0x3333] and carried[0x4444] and count(carried) == 3,
    'a piece being moved: the brush\'s preview, the piece it is linked to and the one the build character moves')
buildHandler.m_BuildingPlayerCharacterComponent = nil
brush.m_LinkedPlaceable = nil
check(count(lookups.carried()) == 1, 'unreadable links are left out, not an error')
brush.m_PlaceableBlueprint = hologram
buildHandler.m_BuildableBrush = nil
check(count(lookups.carried()) == 0, 'no preview out: nothing carried')
buildHandler.m_BuildableBrush = brush

-- the game's placement verdict: the build indicator's ShowCanPlaceIndicator, hooked once its Blueprint is loaded (tried every 5 s)
local clock = 100
os.clock = function() return clock end
local hookCalls, shown = 0, nil
local INDICATOR_SHOW = '/Game/Dune/Systems/Building/Widgets/W_CanBuildIndicator.W_CanBuildIndicator_C:ShowCanPlaceIndicator'
local blueprintLoaded = false
function RegisterHook(path, fn)
    hookCalls = hookCalls + 1
    if path ~= INDICATOR_SHOW then error('a hook on ' .. path) end
    if not blueprintLoaded then error('the Blueprint is not loaded') end
    shown = fn
    return 1, 2
end
local function say(can) shown(nil, { get = function() return can end }) end
check(lookups.verdict() == nil and hookCalls == 1, 'no word yet, and the hook is tried (the Blueprint is not loaded: it fails)')
clock = clock + 2
check(lookups.verdict() == nil and hookCalls == 1, 'not tried again within 5 s')
clock = clock + 4
blueprintLoaded = true
check(lookups.verdict() == nil and hookCalls == 2 and shown, 'tried again after 5 s: hooked, still no word')
say(false)
check(lookups.verdict() == false, 'the game refuses the spot: false')
clock = clock + 0.2
check(lookups.verdict() == false, 'a word 0.2 s old is still fresh')
clock = clock + 0.1
check(lookups.verdict() == nil, 'a word older than 0.25 s is no word (no preview out any more)')
say(true)
check(lookups.verdict() == true and hookCalls == 2, 'the game accepts the spot: true; the hook is not set twice')

pc.Pawn = nil
check(lookups.handler() == nil, 'no pawn: no handler')
function FindFirstOf() return nil end
check(lookups.handler() == nil, 'no player: no handler')

-- a mesh that cannot be loaded: nothing stays shown

check(ghost.show(pawn, handler, { { mesh = '/Game/M/Missing', x = 0, y = 0, z = 0, yaw = 0 } }) == false
    and actors[5].StaticMeshComponent.visible == false and actors[6].StaticMeshComponent.visible == false, 'a mesh that does not load: false, and every ghost hidden')

-- a silent maker (the Landsraad Hotline's preview): the meshes on ControlPointMeshComponents hung on the actor's own part, which stays
-- empty, and a tile that leans
local silentClass = obj('/Script/Landscape.ControlPointMeshComponent')
local plainSpawn, first = world.SpawnActor, #actors + 1
function world:SpawnActor(cls, loc, rot)
    local a = plainSpawn(self, cls, loc, rot)
    function a:K2_SetActorLocationAndRotation(l, r) self.loc, self.yaw, self.roll = l, r.Yaw, r.Roll end
    function a:AddComponentByClass(c, manual)
        if noPart then return nil end
        assert(c == silentClass and manual == true)
        self.part = component()
        self.part.K2_AttachToComponent = function(o, parent) o.parent = parent end
        return self.part
    end
    function a:K2_DestroyActor() self.destroyed = true end
    return a
end
currentWorld = world
local quiet = dofile('shared/ghost.lua').new(function() end, { silent = true })
local leaning = { { mesh = '/Game/M/Square', x = 1, y = 2, z = 3, yaw = 40, roll = 30.8, scale = 0.5 }, { mesh = '/Game/M/Other', x = 4, y = 5, z = 6, yaw = 0 } }
check(quiet.show(pawn, handler, leaning) == true and #actors == first + 1, 'silent: two ghosts')
for i, t in ipairs(leaning) do
    local a = actors[first + i - 1]
    local own, part = a.StaticMeshComponent, a.part
    check(own.mesh == nil and own.collision == 0 and part.parent == own and part.mesh.path == t.mesh, 'silent ' .. i .. ': the mesh on the silent part, the own part empty')
    check(part.visible and part.collision == 0 and part.forceNoNanite == true and part.slots_set[0].base == material, 'silent ' .. i .. ': drawn like any ghost')
    check(a.roll == (t.roll or 0) and a.yaw == t.yaw and near(a.size or 1, t.scale or 1), 'silent ' .. i .. ': its lean, angle and size')
end
quiet.hide()
check(actors[first].part.visible == false and actors[first + 1].part.visible == false, 'silent: hidden')
noPart = true
check(dofile('shared/ghost.lua').new(function() end, { silent = true }).show(pawn, handler, leaning) == false and actors[#actors].destroyed, 'silent, and no such part: no ghost, nothing left behind')

print(passed .. ' checks passed')
