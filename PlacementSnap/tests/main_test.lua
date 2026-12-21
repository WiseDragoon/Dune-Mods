-- Offline test of Scripts/main.lua against a fake UE4SS and a fake game, built from what was measured in the game on
-- 2026-11-28: the build handler's free rotation (shown rounded to 5 degrees) and position offset, the preview gliding
-- 44 % of the way per frame, Alt+wheel turning by BuildingSettings' m_FreeRotateSpeed, a new preview per item with
-- the offset reset to 0, the base grid at yaw 170, and the small storage container's model (a mesh turned 90 degrees
-- inside the actor, scale 1.2) and placement box. Run from the repository root: lua5.4 PlacementSnap/tests/main_test.lua
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end
local function near(a, b, tol) return math.abs(a - b) < (tol or 0.01) end
local function angle(a, b) return math.abs((a - b + 180) % 360 - 180) < 0.01 end

-- ---- files: the mod's mod.ini goes to a temporary copy ------------------------------------------------------------
local realOpen, redirect = io.open, {}
io.open = function(path, mode) return realOpen(redirect[path] or path, mode) end
local function readFile(path) local f = realOpen(path, 'r') local s = f:read('a') f:close() return s end
local function writeFile(path, s) local f = realOpen(path, 'w') f:write(s) f:close() end
local iniFile = os.tmpname()
writeFile(iniFile, readFile('PlacementSnap/mod.ini'))
redirect['PlacementSnap/mod.ini'] = iniFile

-- ---- the NBS Settings menu's side: UE4SS shared variables --------------------------------------------------------
local shared = {}
ModRef = {
    GetSharedVariable = function(_, k) return shared[k] end,
    SetSharedVariable = function(_, k, v) shared[k] = v end,
}

-- ---- fake clock, logs, loops, hooks ------------------------------------------------------------------------------
local now = 0
os.clock = function() return now end
local logs = {}
print = function(s) logs[#logs + 1] = s end
local function logged(pattern)
    for _, l in ipairs(logs) do if l:find(pattern) then return true end end
    return false
end
local loops, hooks = {}, {}
function LoopInGameThreadWithDelay(ms, fn) loops[#loops + 1] = { ms = ms, fn = fn } return #loops end
function ExecuteInGameThreadWithDelay() error('not used') end
local widgetLoaded = false -- the build indicator's Blueprint class, loaded later in the test
function RegisterHook(path, fn)
    if path:find('/Game/Dune/Systems/Building/Widgets/', 1, true) and not widgetLoaded then
        error('no UFunction with the specified name was found')
    end
    hooks[path] = fn
    return 1, 2
end
function FName(s) return s end

-- ---- fake objects ------------------------------------------------------------------------------------------------
-- A null object property in UE4SS is a userdata wrapping nullptr: IsValid() is false, and UE4SS's own methods on it
-- crash the game. Here any use other than IsValid is counted, and the count must stay 0.
local nullTouches = {}
local NULL = setmetatable({}, { __index = function(_, k)
    if k == 'IsValid' then return function() return false end end
    nullTouches[#nullTouches + 1] = k .. '\n' .. debug.traceback('', 2)
    return function() return nil end
end })

local nextAddr = 0x1000
local function addr() nextAddr = nextAddr + 0x10 return nextAddr end
local function name(s) return { ToString = function() return s end } end
local Obj = {}
Obj.__index = Obj
function Obj:IsValid() return not self.gone end
function Obj:GetAddress() return self.addr end
function Obj:GetFName() return name(self.name) end
function Obj:GetFullName() return (self.cls and self.cls.name or 'Class') .. ' ' .. self.path end
function Obj:GetClass() return self.cls end
function Obj:IsA(cls)
    local c = self.cls
    while c do
        if c == cls then return true end
        c = c.parent
    end
    return false
end
function Obj:K2_GetActorLocation() return { X = self.loc.x, Y = self.loc.y, Z = self.loc.z } end
function Obj:K2_GetActorRotation() return { Pitch = 0, Yaw = self.yaw or 0, Roll = 0 } end
local function obj(fields)
    local o = setmetatable(fields, Obj)
    o.addr = addr()
    o.path = o.path or ('/Game/Test/World.World:PersistentLevel.' .. (o.name or 'Obj'))
    return o
end

local byPath = {}
local function class(n, path, parent)
    local c = obj({ name = n, path = path, parent = parent })
    byPath[path] = c
    return c
end
local PlaceableBrush = class('PlaceableBrush', '/Script/DuneSandbox.PlaceableBrush')
local VehicleBrush = class('VehiclePlaceableBrush', '/Script/DuneSandbox.VehiclePlaceableBrush', PlaceableBrush)
local BuildingBase = class('BuildingBase', '/Script/DuneSandbox.BuildingBase')
local BuildingBP = class('BP_DuneBuildingBase_C', '/Game/BP_DuneBuildingBase.BP_DuneBuildingBase_C', BuildingBase)
local MeshClass = class('StaticMeshComponent', '/Script/Engine.StaticMeshComponent')
local SkeletalClass = class('SkeletalMeshComponent', '/Script/Engine.SkeletalMeshComponent')
local Turbine = class('BP_WindTurbine_Directional_Placeable_C', '/Game/BP_WindTurbine_Directional_Placeable.BP_WindTurbine_Directional_Placeable_C')
local Refinery = class('BP_SpiceRefinery_C', '/Game/BP_SpiceRefinery.BP_SpiceRefinery_C')
local Odd = class('BP_Odd_C', '/Game/BP_Odd.BP_Odd_C')
local Chest = class('BP_StorageContainer_C', '/Game/BP_StorageContainer.BP_StorageContainer_C')
local Console = class('BP_Elevator_CallConsole_C', '/Game/BP_Elevator_CallConsole.BP_Elevator_CallConsole_C', Chest)
local Banner = class('BP_Banner_C', '/Game/BP_Banner.BP_Banner_C')
local Rug = class('BP_Rug_C', '/Game/BP_Rug.BP_Rug_C')
local Cistern = class('BP_MediumWaterCistern_C', '/Game/BP_MediumWaterCistern.BP_MediumWaterCistern_C')
local InstancedBuilding = class('DuneInstancedBuildingComponent', '/Script/DuneSandbox.DuneInstancedBuildingComponent')
local OverlapCheck = class('PlaceableCanBePlaced', '/Script/DuneSandbox.PlaceableCanBePlaced')
local LandclaimCheck = class('InsideLandclaimCanBePlaced', '/Script/DuneSandbox.InsideLandclaimCanBePlaced')
local function rules(...) return setmetatable({ ... }, { __index = { GetArrayNum = function(self) return #self end } }) end
local buildingSettings = obj({ name = 'Default__BuildingSettings', path = '/Script/DuneSandbox.Default__BuildingSettings',
    m_FreeRotateSpeed = 5 })
byPath[buildingSettings.path] = buildingSettings

-- the world: one building (grid yaw 170) whose floor (z = 0) covers |x|, |y| < 3000; a rug on it
local building = obj({ name = 'BP_DuneBuildingBase_C_1', cls = BuildingBP, loc = { x = 0, y = 0, z = 0 }, yaw = 170 })
local rug = obj({ name = 'BP_Rug_C_1', cls = Rug, loc = { x = 500, y = 500, z = 0 }, yaw = 0 })
local RUG_HALF, RUG_TOP = 150, 2
local actors = {}
local function spawn(o) actors[#actors + 1] = o return o end

-- a placed storage container, with the model measured in game: mesh bounds X -69.1..60.2, Y -127.9..1.6, turned 90
-- degrees inside the actor, 64 cm behind its pivot, scale 1.2 (so 155.4 x 155.16 cm in the actor's axes); also a
-- decal mesh inside it and a hidden mesh that must not count
local function meshComponent(owner, mn, mx, offset, turn, scale, visible)
    local mesh = obj({ name = 'SM', GetBoundingBox = function() return { Min = mn, Max = mx } end })
    return obj({
        name = 'SM_Base', StaticMesh = mesh,
        IsVisible = function() return visible end,
        K2_GetComponentLocation = function()
            local r = math.rad(owner.yaw)
            return { X = owner.loc.x + offset * math.cos(r), Y = owner.loc.y + offset * math.sin(r), Z = owner.loc.z }
        end,
        K2_GetComponentRotation = function() return { Pitch = 0, Yaw = owner.yaw + turn, Roll = 0 } end,
        K2_GetComponentScale = function() return { X = scale, Y = scale, Z = scale } end,
    })
end
-- an animated model: a skeletal mesh whose bounds (in its own axes) are the origin and half extent given
-- (the mesh's imported bounds are exact, its other bounds carry 20 cm of padding a side, as the game's can)
local function skeletalComponent(owner, origin, extent)
    local function bounds(pad)
        return { Origin = { X = origin.x, Y = origin.y, Z = origin.z }, BoxExtent = { X = extent.x + pad, Y = extent.y + pad, Z = extent.z + pad } }
    end
    local mesh = obj({ name = 'SK', GetImportedBounds = function() return bounds(0) end, GetBounds = function() return bounds(20) end })
    return obj({ name = 'SK_Body', SkeletalMesh = mesh, IsVisible = function() return true end,
        K2_GetComponentLocation = function() return { X = owner.loc.x, Y = owner.loc.y, Z = owner.loc.z } end,
        K2_GetComponentRotation = function() return { Pitch = 0, Yaw = owner.yaw, Roll = 0 } end,
        K2_GetComponentScale = function() return { X = 1, Y = 1, Z = 1 } end })
end
-- placed items carry their building type (placeable row), as in the game: WiseCore pieces share a game class with
-- their base and differ only by it
local ROW_OF = { BP_StorageContainer_C = 'StorageContainer_Placeable', BP_Elevator_CallConsole_C = 'Elevator_CallConsole',
    BP_MediumWaterCistern_C = 'MediumWaterCistern_Placeable', BP_Banner_C = 'Banner_Atreides_Placeable' }
local function giveModel(c, cls)
    c.skeletals = {}
    -- the direction arrow: 24 x 24 cm, a static mesh of its own, at the front edge of the model
    local arrow = function() return meshComponent(c, { X = -12, Y = -12, Z = 0 }, { X = 12, Y = 12, Z = 10 }, 100, 0, 1, true) end
    if cls == Cistern then
        c.meshes = { meshComponent(c, { X = -100, Y = -100, Z = 0 }, { X = 100, Y = 100, Z = 250 }, 0, 0, 1, true) }
    elseif cls == Turbine then -- the model is skeletal; the only static mesh is the direction arrow beside it
        c.meshes = { arrow() }
        c.skeletals = { skeletalComponent(c, { x = 0, y = 0, z = 150 }, { x = 90, y = 115, z = 150 }) }
    elseif cls == Refinery then -- nothing but the arrow can be measured
        c.meshes = { arrow() }
    elseif cls == Odd then -- a model that is far smaller than the placement box says
        c.meshes = { arrow() }
        c.skeletals = { skeletalComponent(c, { x = 0, y = 0, z = 50 }, { x = 40, y = 50, z = 50 }) }
    else
        c.meshes = {
            meshComponent(c, { X = -69.1, Y = -127.9, Z = -0.9 }, { X = 60.2, Y = 1.6, Z = 128.9 }, -64, 90, 1.2, true),
            meshComponent(c, { X = -10, Y = -10, Z = 0 }, { X = 10, Y = 10, Z = 10 }, 0, 0, 1, true),
            meshComponent(c, { X = -900, Y = -900, Z = 0 }, { X = 900, Y = 900, Z = 10 }, 0, 0, 1, false),
        }
    end
    c.K2_GetComponentsByClass = function(self, cls2)
        assert(cls2 == MeshClass or cls2 == SkeletalClass, 'components are listed by the static or skeletal mesh class')
        local list = {}
        for _, m in ipairs(cls2 == MeshClass and self.meshes or self.skeletals) do list[#list + 1] = { get = function() return m end } end
        return list
    end
end
local function placeItem(cls, x, y, z, yaw, row)
    local c = obj({ name = cls.name .. '_' .. addr(), cls = cls, loc = { x = x, y = y, z = z }, yaw = yaw,
        m_BuildingType = { Name = name(row or ROW_OF[cls.name] or 'NoRow') } })
    giveModel(c, cls)
    return spawn(c)
end
local function placeChest(x, y, z, yaw, cls, row) return placeItem(cls or Chest, x, y, z, yaw, row) end
local MODEL_X, MODEL_Y = 155.4, 155.16   -- what the meshes above measure in the actor's axes
local SPACE_X, SPACE_Y = MODEL_X + 0.5, MODEL_Y + 0.5

-- the placeable table
local rows = {
    StorageContainer_Placeable = { m_CanBePlacedFunctions = rules(OverlapCheck),
        m_AllowRotationByPlayer = true, m_bForceAutoAlign = false, m_bMustBeAttachedToSocket = false,
        m_PlaceableBoxesData = { m_PlacementCheckBox = { m_Extent = { X = 75, Y = 75, Z = 75 },
            m_LocalRotation = { X = 0, Y = 0, Z = 0, W = 1 }, m_LocalOffset = { X = 12, Y = 0, Z = 80 } },
            m_Corners = rules({ m_LocalOffset = { X = 62, Y = -60, Z = 0 }, m_Extent = { X = 5, Y = 5, Z = 15 } },
                { m_LocalOffset = { X = 62, Y = 60, Z = 0 }, m_Extent = { X = 5, Y = 5, Z = 15 } },
                { m_LocalOffset = { X = -62, Y = 60, Z = 0 }, m_Extent = { X = 5, Y = 5, Z = 15 } },
                { m_LocalOffset = { X = -62, Y = -60, Z = 0 }, m_Extent = { X = 5, Y = 5, Z = 15 } }) } },
    WindTurbineDirectional_Placeable = { m_CanBePlacedFunctions = rules(OverlapCheck),
        m_AllowRotationByPlayer = true, m_bForceAutoAlign = false, m_bMustBeAttachedToSocket = false,
        m_PlaceableBoxesData = { m_PlacementCheckBox = { m_Extent = { X = 90, Y = 115, Z = 100 },
            m_LocalRotation = { X = 0, Y = 0, Z = 0, W = 1 }, m_LocalOffset = { X = 0, Y = 0, Z = 110 } } } },
    SpiceRefinery_Placeable = { m_CanBePlacedFunctions = rules(OverlapCheck),
        m_AllowRotationByPlayer = true, m_bForceAutoAlign = false, m_bMustBeAttachedToSocket = false,
        m_PlaceableBoxesData = { m_PlacementCheckBox = { m_Extent = { X = 130, Y = 150, Z = 100 },
            m_LocalRotation = { X = 0, Y = 0, Z = 0, W = 1 }, m_LocalOffset = { X = 0, Y = 0, Z = 110 } } } },
    MediumWaterCistern_Placeable = { m_CanBePlacedFunctions = rules(OverlapCheck),
        m_AllowRotationByPlayer = true, m_bForceAutoAlign = false, m_bMustBeAttachedToSocket = false,
        m_PlaceableBoxesData = { m_PlacementCheckBox = { m_Extent = { X = 100, Y = 100, Z = 125 },
            m_LocalRotation = { X = 0, Y = 0, Z = 0, W = 1 }, m_LocalOffset = { X = 0, Y = 0, Z = 135 } } } },
    Banner_Atreides_Placeable = { m_AllowRotationByPlayer = false, m_bForceAutoAlign = false, m_bMustBeAttachedToSocket = false,
        m_PlaceableBoxesData = { m_PlacementCheckBox = { m_Extent = { X = 20, Y = 60, Z = 150 },
            m_LocalRotation = { X = 0, Y = 0, Z = 0, W = 1 } } } },
}
local dataTable = obj({ name = 'CDT_PlaceableData', FindRow = function(_, n) return rows[n] end })
local subsystem = obj({ name = 'BuildingSubsystem_1', m_PlaceableDataTable = dataTable })

-- the player
local held = {}
local CAMERA = { X = 0, Y = -2000, Z = 600 }
local camera = { yaw = 90 } -- where the player looks (degrees)
local cam = obj({ name = 'Camera',
    GetCameraLocation = function() return { X = CAMERA.X, Y = CAMERA.Y, Z = CAMERA.Z } end,
    GetCameraRotation = function() return { Pitch = -15, Yaw = camera.yaw, Roll = 0 } end })
local pc = obj({ name = 'BP_DunePlayerController_C_1', PlayerCameraManager = cam,
    IsInputKeyDown = function(_, key) return held[key.KeyName] == true end })
local pawn = obj({ name = 'BP_DunePlayerCharacter_C_1', Controller = pc })
pc.Pawn = pawn
pawn.loc, pawn.yaw = { x = 0, y = -1500, z = 0 }, 90 -- the player stands south of the tiles, looking north
byPath[pc.path] = pc -- the grid key is read every frame, so the controller is found by its path
local comp = obj({ name = 'DuneBuildSystem', m_PlaceableBeingMoved = NULL })
pawn.m_DuneBuildSystemComponent = comp
local h = obj({ name = 'BuildingSystemBrushHandler', cls = { name = 'BuildingSystemBrushHandler' },
    path = '/Game/Test/World.World:PersistentLevel.BP_DunePlayerCharacter_C_1.BuildingSystemBrushHandler',
    m_BuildableBrush = NULL, m_BuildingPlayerCharacterComponent = comp,
    m_FreeRotation = { Pitch = 0, Yaw = 33, Roll = 0 }, m_FreeTranslate = { X = 0, Y = 0, Z = 0 },
    GetOwner = function() return pawn end })
comp.m_BrushHandler = h
byPath[h.path] = h

-- the game's side of the preview: its own spot is where the player aims (on the floor), plus the offset; the
-- preview glides 44 % of the way there per frame and shows the free rotation rounded to 5 degrees
local world = { aim = { x = 400, y = 900, z = 0 } }
local brush, preview
local function round5(y) return math.floor(y / 5 + 0.5) * 5 end
-- moving: the item being moved, linked from the brush; itself: that item is its own preview (not a hologram)
local function takeOut(cls, row, brushClass, moving, itself)
    local at = { x = world.aim.x, y = world.aim.y, z = 0 }
    preview = itself or obj({ name = cls.name .. '_preview', cls = cls, loc = at, yaw = 0, m_bIsHologram = true,
        m_BuildingType = { Name = name(row) } })
    if not itself then giveModel(preview, cls) end -- the hologram shows the model, as in the game
    if itself then itself.m_BuildingType = { Name = name(row) } end
    brush = obj({ name = 'Brush', cls = brushClass or PlaceableBrush, loc = { x = preview.loc.x, y = preview.loc.y, z = 0 },
        yaw = 0, m_PlaceableBlueprint = preview, m_LinkedPlaceable = moving or NULL })
    h.m_BuildableBrush = brush
    h.m_FreeTranslate = { X = 0, Y = 0, Z = 0 } -- a new preview: offset back at 0
end
local function putAway() h.m_BuildableBrush = NULL brush, preview = nil, nil end
local function gameFrame()
    if not brush then return end
    local t = h.m_FreeTranslate
    local target = { x = world.aim.x + t.X, y = world.aim.y + t.Y, z = 0 + t.Z }
    for _, k in ipairs({ 'x', 'y', 'z' }) do brush.loc[k] = brush.loc[k] + 0.44 * (target[k] - brush.loc[k]) end
    brush.yaw = round5(h.m_FreeRotation.Yaw)
    preview.loc, preview.yaw = brush.loc, brush.yaw
    local refusal = world.refuse and world.refuse(brush.loc) or nil
    local show = hooks['/Game/Dune/Systems/Building/Widgets/W_CanBuildIndicator.W_CanBuildIndicator_C:ShowCanPlaceIndicator']
    local why = hooks['/Game/Dune/Systems/Building/Widgets/W_CanBuildIndicator.W_CanBuildIndicator_C:SetBlockedReason']
    if why then why(nil, { get = function() return name(refusal or '') end }) end
    if show then show(nil, { get = function() return refusal == nil end }) end
end
local function notch(n) h.m_FreeRotation.Yaw = h.m_FreeRotation.Yaw + n * buildingSettings.m_FreeRotateSpeed end
local function turn(d) h.m_FreeRotation.Yaw = h.m_FreeRotation.Yaw + d end

-- UE4SS globals over the fake world
local misses = 0
function StaticFindObject(path)
    if byPath[path] then return byPath[path] end
    misses = misses + 1
    return NULL
end
local kismet = obj({ name = 'Default__KismetSystemLibrary' })
byPath['/Script/Engine.Default__KismetSystemLibrary'] = kismet
function FindFirstOf(n)
    if n == 'DunePlayerController' then return pc end
    if n == 'CommuninetComponent' then return world.comm or NULL end
    return NULL
end
function FindAllOf(n)
    if n == 'BuildingSubsystem' then return { subsystem } end
    local list = {}
    for _, a in ipairs(actors) do if a:IsA(byPath['/Game/' .. n:gsub('_C$', '') .. '.' .. n]) then list[#list + 1] = a end end
    if preview and preview:IsA(byPath['/Game/' .. n:gsub('_C$', '') .. '.' .. n]) then list[#list + 1] = preview end
    return #list > 0 and list or nil
end
-- line traces: from the camera, the aim point; straight down, the rug (unless ignored) or the building's floor
local traces = 0
function kismet:LineTraceSingle(ctx, from, to, channel, complex, ignore, draw, hit)
    assert(ctx == pawn and channel == 0 and type(ignore) == 'table' and type(hit) == 'table', 'trace arguments')
    traces = traces + 1
    local function ignored(a) for _, x in ipairs(ignore) do if x == a then return true end end return false end
    local function struck(point, actor)
        hit.ImpactPoint = { X = point.x, Y = point.y, Z = point.z }
        hit.HitObjectHandle = { Actor = { Get = function() return actor end } }
        hit.ImpactNormal = { X = 0, Y = 0, Z = 1 }
        return true
    end
    if from.X == CAMERA.X and from.Y == CAMERA.Y and from.Z == CAMERA.Z then
        if not world.aim then return false end
        struck(world.aim, world.aimAt or building)
        hit.ImpactNormal.Z = world.aimAt and world.aimNz or 1
        return true
    end
    assert(from.X == to.X and from.Y == to.Y and from.Z > to.Z, 'the other trace goes straight down')
    if not ignored(rug) and math.abs(from.X - rug.loc.x) < RUG_HALF and math.abs(from.Y - rug.loc.y) < RUG_HALF
        and from.Z >= RUG_TOP and to.Z <= RUG_TOP then
        return struck({ x = from.X, y = from.Y, z = RUG_TOP }, rug)
    end
    if math.abs(from.X) < 3000 and math.abs(from.Y) < 3000 and from.Z >= 0 and to.Z <= 0 then
        return struck({ x = from.X, y = from.Y, z = 0 }, building)
    end
    return false
end

local volume = obj({ name = 'BiomeVolume_1', cls = class('BiomeVolume', '/Script/Engine.BiomeVolume'), loc = { x = 0, y = 0, z = 0 } })
local function part(actor, blocks)
    return obj({ name = 'Part', GetCollisionResponseToChannel = function(_, ch) return ch == 2 and (blocks and 2 or 1) or 0 end })
end
local boxQueries = 0
function kismet:BoxTraceMultiForObjects(ctx, from, to, half, orient, types, complex, ignore, draw, hits)
    assert(ctx == pawn and type(types) == 'table' and #types == 32 and type(hits) == 'table', 'box query arguments')
    assert(math.abs(to.Z - from.Z) < 1 and half.X > 0 and half.Y > 0 and half.Z > 0, 'a box sweep of no length')
    boxQueries = boxQueries + 1
    local function add(actor, blocks)
        local p = part(actor, blocks)
        hits[#hits + 1] = { get = function()
            return { Component = { Get = function() return p end }, HitObjectHandle = { Actor = { Get = function() return actor end } } }
        end }
    end
    add(volume, false)
    local reach = math.max(half.X, half.Y) + 60
    for _, a in ipairs(actors) do
        local skip = false
        for _, x in ipairs(ignore) do if x == a then skip = true end end
        if not skip and math.sqrt((a.loc.x - from.X) ^ 2 + (a.loc.y - from.Y) ^ 2) < reach then add(a, true) end
    end
    if world.wall and math.sqrt((world.wall.x - from.X) ^ 2 + (world.wall.y - from.Y) ^ 2) < world.wall.r then add(building, true) end
    if world.blocked and world.blocked(from, half, orient) then add(building, true) end -- a fixed obstacle (the test's own shape)
    if world.pawnIn and world.pawnIn(from) then add(pawn, true) end                  -- the player stands in the box
    return #hits > 0
end

local function tick(frames)
    for _ = 1, frames or 1 do
        now = now + 1 / 60
        gameFrame()
        for _, l in ipairs(loops) do if l.ms == 1 then l.fn() end end
    end
end
local function place()
    local c = placeItem(preview.cls, brush.loc.x, brush.loc.y, brush.loc.z, brush.yaw, preview.m_BuildingType.Name:ToString())
    hooks['/Script/DuneSandbox.BuildingPlayerCharacterComponent:OnPlaceableSpawned'](comp, { get = function() return c end })
    return c
end
local function offset() return { x = h.m_FreeTranslate.X, y = h.m_FreeTranslate.Y, z = h.m_FreeTranslate.Z } end
local function zeroOffset(z) local t = h.m_FreeTranslate return near(t.X, 0) and near(t.Y, 0) and near(t.Z, z or 0) end

-- ---- start -------------------------------------------------------------------------------------------------------
dofile('PlacementSnap/Scripts/main.lua')
local VERSION = readFile('PlacementSnap/mod.json'):match('"version"%s*:%s*"([^"]*)"')
check(logged('ready %(' .. VERSION:gsub('%.', '%%.') .. '%): 45%-degree rotation on, same%-item snap on within 75 cm, free key LeftShift, grid snap off %(key F6%); placement hook on'),
    'starts with the settings from mod.ini and the placement hook')
check(#loops == 1 and loops[1].ms == 1, 'one loop, every frame')

-- no preview: nothing is touched
tick(30)
check(buildingSettings.m_FreeRotateSpeed == 5 and h.m_FreeRotation.Yaw == 33 and zeroOffset(), 'no preview: nothing changes')
check(shared['NBS/Settings/v1/mods'] == 'PlacementSnap;' and shared['NBS/Settings/v1/PlacementSnap/info']:find('"version":"' .. VERSION .. '"', 1, true),
    'listed in the NBS Settings menu with its version')

-- ---- 1. the angle: 45-degree steps of the grid under the preview -------------------------------------------------
takeOut(Chest, 'StorageContainer_Placeable')
tick(30)
check(logged('BP_StorageContainer_C %(StorageContainer_Placeable%): snaps, placement box 150 x 150 cm'), 'the item\'s data is read once')
check(angle(h.m_FreeRotation.Yaw, 35) and angle(brush.yaw, 35), 'the preview turns from 33 to the nearest step of the 170 grid: 35')
check(buildingSettings.m_FreeRotateSpeed == 45, 'Alt+wheel turns 45 degrees a notch meanwhile')
notch(1) tick(5)
check(angle(h.m_FreeRotation.Yaw, 80) and angle(brush.yaw, 80), 'one notch: one step (80)')
notch(-1) notch(-1) tick(5)
check(angle(h.m_FreeRotation.Yaw, -10), 'two notches back: -10')
turn(20) tick(2)
check(angle(h.m_FreeRotation.Yaw, -10), 'turning 20 degrees keeps the step (the intent is not half way yet)')
turn(5) tick(2)
check(angle(h.m_FreeRotation.Yaw, 35), 'turning on past half way (22.5) shows the next step')

-- the rug under the preview is looked through to the building's tile
world.aim = { x = 520, y = 480, z = 2 } tick(40)
check(angle(h.m_FreeRotation.Yaw, 35) and buildingSettings.m_FreeRotateSpeed == 45, 'standing on a rug: still on the grid')

-- off the tiles: the game's own rotation
world.aim = { x = 5000, y = 0, z = 0 } tick(40)
turn(-2) tick(3)
check(angle(h.m_FreeRotation.Yaw, 33) and angle(brush.yaw, 35) and buildingSettings.m_FreeRotateSpeed == 5,
    'off the tiles: the game turns the preview itself, 5 degrees a notch')
notch(1) tick(3)
check(angle(h.m_FreeRotation.Yaw, 38), '... and Alt+wheel is the game\'s again')
world.aim = { x = 400, y = 900, z = 0 } tick(40)
check(angle(h.m_FreeRotation.Yaw, 35) and buildingSettings.m_FreeRotateSpeed == 45, 'back on the tiles: snapped again')

-- the free key
held.LeftShift = true tick(3)
check(buildingSettings.m_FreeRotateSpeed == 5, 'free key held: the game\'s Alt+wheel step is back')
notch(1) tick(3)
check(angle(h.m_FreeRotation.Yaw, 40) and angle(brush.yaw, 40), '... and the angle is free (40)')
held.LeftShift = nil tick(3)
check(angle(h.m_FreeRotation.Yaw, 35) and buildingSettings.m_FreeRotateSpeed == 45, 'let go: snapped from the angle it had')

-- another mod steers this preview itself (the Elevator, for its consoles): this mod stands down until it lets go
shared.PreviewSteeredBy = brush.addr tick(3)
check(buildingSettings.m_FreeRotateSpeed == 5, 'a preview another mod claims: the game\'s Alt step is back')
turn(-2) tick(3)
check(angle(h.m_FreeRotation.Yaw, 33), '... and its angle is left alone')
shared.PreviewSteeredBy = 0 tick(3)
check(angle(h.m_FreeRotation.Yaw, 35) and buildingSettings.m_FreeRotateSpeed == 45, 'released by the other mod: snapped again')
buildingSettings.m_FreeRotateSpeed = 5 tick(2)
check(buildingSettings.m_FreeRotateSpeed == 45, 'the Alt step is set again when something else changed it')

-- ---- 2. beside an item of the same kind --------------------------------------------------------------------------
local A = placeChest(1000, 0, 0, 35)
local r35 = math.rad(35)
local ux, uy = { x = math.cos(r35), y = math.sin(r35) }, { x = -math.sin(r35), y = math.cos(r35) }
local function beside(n, axis, dist) return { x = n.loc.x + axis.x * dist, y = n.loc.y + axis.y * dist, z = n.loc.z } end
-- distractions near A that must not count: its subclass (an Elevator console), a dismantled chest awaiting garbage
-- collection, the brush's hidden copy
local console = placeChest(beside(A, uy, -300).x, beside(A, uy, -300).y, 0, 35, Console)
-- and a WiseCore piece built on the chest's class (its own row: a Blood Tank is an Improved Blood Purifier with
-- another row): the same class, another kind
local tank = placeChest(beside(A, ux, -400).x, beside(A, ux, -400).y, 0, 35, Chest, 'WC_Tank')
spawn(obj({ name = 'BP_StorageContainer_C_gone', cls = Chest, loc = { x = 1300, y = 300, z = 0 }, yaw = 0, bActorIsBeingDestroyed = true }))
spawn(obj({ name = 'BP_StorageContainer_C_hidden', cls = Chest, loc = { x = 1000, y = -200, z = 0 }, yaw = 0, bHidden = true }))
local spotY = beside(A, uy, SPACE_Y)
world.aim = { x = beside(A, uy, 150).x + 3, y = beside(A, uy, 150).y - 4, z = 0 }
tick(60)
check(logged('BP_StorageContainer_C: snapped beside one of its kind %(155%.9 x 155%.7 cm apart%)'),
    'spaced by the model (wider than the placement box)')
check(near(brush.loc.x, spotY.x, 0.2) and near(brush.loc.y, spotY.y, 0.2) and angle(h.m_FreeRotation.Yaw, 35),
    'the preview settles flush beside A, at A\'s angle')
local B = place()
check(near(B.loc.x, spotY.x, 0.2) and near(B.loc.y, spotY.y, 0.2) and angle(B.yaw, 35), 'built where the preview was')
check(logged('built BP_StorageContainer_C at .*yaw 35%.0 %(beside one of its kind%)'), 'the build is logged')
-- the next one: aiming past B, it goes beside B (A's spot there is B's now)
local spotB = beside(B, uy, SPACE_Y)
world.aim = { x = beside(B, uy, 120).x, y = beside(B, uy, 120).y, z = 0 }
tick(60)
check(near(brush.loc.x, spotB.x, 0.2) and near(brush.loc.y, spotB.y, 0.2), 'and so on: the third goes beside the second')
-- in front of A
local spotX = beside(A, ux, SPACE_X)
world.aim = { x = beside(A, ux, 170).x, y = beside(A, ux, 170).y, z = 0 }
tick(60)
check(near(brush.loc.x, spotX.x, 0.2) and near(brush.loc.y, spotX.y, 0.2), 'in front works the same, at the model depth')
-- the subclass next to A was not a neighbour: aiming beside it (and far from A's spots) leaves the preview free
local nearConsole = beside(console, uy, -160)
world.aim = { x = nearConsole.x, y = nearConsole.y, z = 0 } tick(60)
check(near(brush.loc.x, nearConsole.x, 0.5) and near(brush.loc.y, nearConsole.y, 0.5), 'another class (even a subclass) is not snapped to')
local nearTank = beside(tank, ux, -170)
world.aim = { x = nearTank.x, y = nearTank.y, z = 0 } tick(60)
check(near(brush.loc.x, nearTank.x, 0.5) and near(brush.loc.y, nearTank.y, 0.5),
    'the same class with another building type (a WiseCore piece) is not snapped to')
check(zeroOffset(), 'free again: the offset is all the game\'s (0)')

-- the player's own height offset (Ctrl+wheel) survives a snap
world.aim = { x = beside(A, uy, -150).x, y = beside(A, uy, -150).y, z = 0 } tick(10)
h.m_FreeTranslate.Z = h.m_FreeTranslate.Z + 10 -- the game adds 10 cm mid-snap
tick(50)
world.aim = { x = 3000, y = 2500, z = 0 } tick(5)
check(zeroOffset(10), 'released: the game\'s own 10 cm is kept, this mod\'s share is gone')
h.m_FreeTranslate.Z = 0

-- another mod takes the preview over mid-snap and steers X and Y itself (the Elevator, the frame after a placement):
-- this mod's height share must go (0.3.3 compared the whole offset, left its height in, and the console sank)
local low = placeChest(beside(A, uy, -700).x, beside(A, uy, -700).y, -12.7, 35) -- a neighbour 12.7 cm lower
world.aim = { x = beside(low, uy, -150).x, y = beside(low, uy, -150).y, z = 0 } tick(60)
check(near(h.m_FreeTranslate.Z, -12.7, 0.5), 'snapped beside the lower neighbour: at its height')
shared.PreviewSteeredBy = brush.addr
h.m_FreeTranslate.X, h.m_FreeTranslate.Y = h.m_FreeTranslate.X + 30, h.m_FreeTranslate.Y - 20 -- its own X and Y
local x0, y0 = h.m_FreeTranslate.X, h.m_FreeTranslate.Y
tick(3)
check(near(h.m_FreeTranslate.Z, 0, 0.01), 'claimed by another mod: this mod\'s height is taken out')
check(near(h.m_FreeTranslate.X, x0, 0.01) and near(h.m_FreeTranslate.Y, y0, 0.01), '... and X and Y are left to that mod')
shared.PreviewSteeredBy = 0
world.aim = { x = 3000, y = 2500, z = 0 } tick(5)
low.gone = true
h.m_FreeTranslate.X, h.m_FreeTranslate.Y, h.m_FreeTranslate.Z = 0, 0, 0

-- a new item while snapped: the game resets the offset, and the mod must not take its old share out of it
world.aim = { x = beside(A, uy, -150).x, y = beside(A, uy, -150).y, z = 0 } tick(60)
check(not zeroOffset(), 'snapped beside A again')
takeOut(Chest, 'StorageContainer_Placeable') tick(60)
local spotMinus = beside(A, uy, -SPACE_Y)
check(near(brush.loc.x, spotMinus.x, 0.2) and near(brush.loc.y, spotMinus.y, 0.2), 'the new preview snaps too')
world.aim = { x = 3000, y = 2500, z = 0 } tick(5)
check(zeroOffset(), 'released after the switch: exactly the game\'s 0, nothing stale taken out')

-- the snap distance (75 cm): within it the preview snaps, farther out it is placed freely
local spotNext = beside(B, uy, SPACE_Y)
world.aim = { x = beside(B, uy, SPACE_Y + 70).x, y = beside(B, uy, SPACE_Y + 70).y, z = 0 } tick(60)
check(near(brush.loc.x, spotNext.x, 0.2) and near(brush.loc.y, spotNext.y, 0.2), '70 cm from the spot: snapped')
world.aim = { x = beside(B, uy, SPACE_Y + 100).x, y = beside(B, uy, SPACE_Y + 100).y, z = 0 } tick(60)
check(zeroOffset() and near(brush.loc.x, world.aim.x, 0.5), '100 cm from the spot: placed freely')

-- moving B (the build tool's Move) is never snapped to B itself; near its old place it snaps back into its slot
-- (beside A). The game marks the moved item three ways; each alone is enough.
local builtB = { loc = { x = B.loc.x, y = B.loc.y, z = B.loc.z } } -- where B was built (B itself may move now)
local function movedBack(what)
    world.aim = { x = 3000, y = 2500, z = 0 } tick(10)
    world.aim = { x = beside(builtB, uy, 50).x, y = beside(builtB, uy, 50).y, z = 0 } tick(150) -- past a 2 s relisting
    check(near(brush.loc.x, spotY.x, 0.2) and near(brush.loc.y, spotY.y, 0.2), 'a moved item snaps back into its slot, ' .. what)
end
takeOut(Chest, 'StorageContainer_Placeable', nil, B)
movedBack('linked from the brush')
B.m_bBeingMoved = true
takeOut(Chest, 'StorageContainer_Placeable')
movedBack('flagged m_bBeingMoved')
B.m_bBeingMoved = nil
takeOut(Chest, 'StorageContainer_Placeable', nil, nil, B)
movedBack('the item being its own preview')
takeOut(Chest, 'StorageContainer_Placeable')
B.loc = { x = builtB.loc.x, y = builtB.loc.y, z = builtB.loc.z } -- B back where it was built

-- ---- 3. the game's verdict --------------------------------------------------------------------------------------
-- the crosshair on an item of the kind (its side, its top): the game judges the surface there, so no snap
world.aimAt, world.aimNz = A, 0
world.aim = { x = beside(A, uy, 70).x, y = beside(A, uy, 70).y, z = 60 } tick(40)
check(zeroOffset(), 'crosshair on the side of a chest: no snap')
world.aimNz = 1
world.aim = { x = A.loc.x, y = A.loc.y, z = 130 } tick(40)
check(zeroOffset(), 'crosshair on the top of a chest: no snap')
world.aimAt = nil

-- the build indicator's Blueprint loads late: the verdict is read once it is there (retried every 5 s)
check(not logged('reading the game\'s placement verdict'), 'no verdict while the indicator is not loaded')
widgetLoaded = true tick(330)
check(logged('reading the game\'s placement verdict'), 'the verdict is read once the indicator is loaded')

-- a cistern-like item whose corner probes reach 6 cm past its model: the game refuses another one closer than 206 cm
-- (in the game: "Invalid position"). The mod finds the first distance the game accepts, one 5 cm step at a time.
local C1 = placeItem(Cistern, 2000, -1500, 0, -10)
world.refuse = function(loc)
    if not (preview and preview.cls == Cistern) then return nil end
    for _, a in ipairs(actors) do
        if a.cls == Cistern and math.sqrt((a.loc.x - loc.x) ^ 2 + (a.loc.y - loc.y) ^ 2) < 206 then return 'Invalid position' end
    end
end
takeOut(Cistern, 'MediumWaterCistern_Placeable')
local r10 = math.rad(-10)
local cx, cy = { x = math.cos(r10), y = math.sin(r10) }, { x = -math.sin(r10), y = math.cos(r10) }
local function at(n, axis, d) return { x = n.loc.x + axis.x * d, y = n.loc.y + axis.y * d, z = 0 } end
world.aim = at(C1, cy, 190) tick(200)
check(logged('BP_MediumWaterCistern_C: the game refuses it 200 cm beside %(Invalid position%): trying 5 cm out on its left'),
    'refused flush: one step out')
local spot = at(C1, cy, 210.5)
check(near(brush.loc.x, spot.x, 0.2) and near(brush.loc.y, spot.y, 0.2) and angle(h.m_FreeRotation.Yaw, -10),
    'settles at the first distance the game accepts (200.5 + 2 steps)')
check(logged('BP_MediumWaterCistern_C: the game accepts it 10 cm out on its left'), '... and says so')
local C2 = place()
-- beside the second one, on the same side: the distance is known now, no stepping
local steps = 0
for _, l in ipairs(logs) do if l:find('trying 5 cm out on its left', 1, true) then steps = steps + 1 end end
world.aim = at(C2, cy, 190) tick(60)
local again = 0
for _, l in ipairs(logs) do if l:find('trying 5 cm out on its left', 1, true) then again = again + 1 end end
spot = at(C2, cy, 210.5)
check(again == steps and near(brush.loc.x, spot.x, 0.2) and near(brush.loc.y, spot.y, 0.2), 'the next one goes straight to 210.5')

-- a side the game has accepted, refused somewhere (a wall there): that spot is skipped, the distance stays
world.refuse = function() return 'Placement blocked by another object' end
tick(20)
check(logged('BP_MediumWaterCistern_C: the game refuses that spot %(Placement blocked by another object%): placing freely there')
    and zeroOffset(), 'a refused spot on a known side: placing freely there')
world.refuse = nil
world.aim = { x = 0, y = 2500, z = 0 } tick(20)
world.aim = at(C2, cy, 190) tick(60)
check(near(brush.loc.x, spot.x, 0.2) and near(brush.loc.y, spot.y, 0.2), 'back later: snapped at the known distance again')

-- a side never accepted, refused everywhere: steps out up to half its spacing, then gives up and forgets the steps
world.refuse = function() return 'Placement blocked by another object' end
world.aim = at(C1, cx, 190) tick(700)
check(logged('trying 5 cm out on its front') and zeroOffset(), 'never accepted: placing freely there')
world.refuse = nil
world.aim = { x = 0, y = 2500, z = 0 } tick(20)
world.aim = at(C1, cx, 190) tick(60)
spot = at(C1, cx, 200.5)
check(near(brush.loc.x, spot.x, 0.2) and near(brush.loc.y, spot.y, 0.2), 'the front starts from its spacing again')

-- a wall in the spot (not the neighbour): the game refuses it, and the mod does not step out
local function count(text) local n = 0 for _, l in ipairs(logs) do if l:find(text, 1, true) then n = n + 1 end end return n end
world.aim = { x = 0, y = 2500, z = 0 } tick(20)
local wallSpot = at(C1, cy, -200.5)            -- C1's right side
world.wall = { x = wallSpot.x, y = wallSpot.y, r = 120 }
world.refuse = function(loc)
    if math.sqrt((loc.x - wallSpot.x) ^ 2 + (loc.y - wallSpot.y) ^ 2) < 120 then return 'Placement blocked by another object' end
end
local before = count('trying 5 cm out')
world.aim = at(C1, cy, -190) tick(120)
check(count('trying 5 cm out') == before and zeroOffset(), 'a wall in the spot: no stepping out, placing freely there')
check(logged('BP_MediumWaterCistern_C: the game refuses that spot %(Placement blocked by another object%) and a BP_DuneBuildingBase_C is in it'),
    '... and the log says what is in the way')
world.wall, world.refuse = nil, nil

-- No Placement Block switched on: the overlap check leaves the row. Learned distances are not used (flush), and
-- nothing is stepped or learned; switched off, the learned distance is back.
local learned = at(C2, cy, 210.5) -- C2's left side, with the 10 cm learned before
rows.MediumWaterCistern_Placeable.m_CanBePlacedFunctions[1] = LandclaimCheck
world.aim = { x = 0, y = 2500, z = 0 } tick(80)
world.aim = at(C2, cy, 190) tick(80)
check(logged('BP_MediumWaterCistern_C: the game no longer checks overlaps'), 'No Placement Block is noticed')
local flush = at(C2, cy, 200.5)
check(near(brush.loc.x, flush.x, 0.2) and near(brush.loc.y, flush.y, 0.2), 'overlaps not checked: flush, at the plain spacing')
rows.MediumWaterCistern_Placeable.m_CanBePlacedFunctions[1] = OverlapCheck
tick(80)
check(logged('the game checks overlaps again') and near(brush.loc.x, learned.x, 0.2) and near(brush.loc.y, learned.y, 0.2),
    'checked again: the learned 10 cm are back')

-- stepping interrupted by aiming elsewhere: the side forgets the unfinished steps
world.refuse = function(loc)
    for _, a in ipairs(actors) do
        if a.cls == Cistern and math.sqrt((a.loc.x - loc.x) ^ 2 + (a.loc.y - loc.y) ^ 2) < 230 then return 'Invalid position' end
    end
end
before = count('trying 5 cm out on its back')
world.aim = at(C2, cx, -190) tick(25)
check(count('trying 5 cm out on its back') > before, 'the back steps out')
world.aim = { x = 0, y = 2500, z = 0 } tick(10)
world.refuse = nil
world.aim = at(C2, cx, -190) tick(80)
local back = at(C2, cx, -200.5)
check(near(brush.loc.x, back.x, 0.2) and near(brush.loc.y, back.y, 0.2), 'aimed away mid-way: the back starts from its spacing again')

-- changing a setting in the menu forgets what was learned: the left side steps out again
local ini0 = readFile('PlacementSnap/mod.ini')
writeFile(iniFile, ini0)
shared['NBS/Settings/v1/PlacementSnap/request'] = (shared['NBS/Settings/v1/PlacementSnap/request'] or 0) + 1
tick(30)
world.refuse = function(loc)
    for _, a in ipairs(actors) do
        if a.cls == Cistern and math.sqrt((a.loc.x - loc.x) ^ 2 + (a.loc.y - loc.y) ^ 2) < 206 then return 'Invalid position' end
    end
end
before = count('trying 5 cm out on its left')
world.aim = { x = 0, y = 2500, z = 0 } tick(10)
world.aim = at(C2, cy, 190) tick(200)
check(count('trying 5 cm out on its left') == before + 2 and near(brush.loc.x, learned.x, 0.2) and near(brush.loc.y, learned.y, 0.2),
    'after a settings change the left side is found again (2 steps)')
world.refuse = nil

-- ---- what the game positions itself, vehicles, no preview --------------------------------------------------------
takeOut(Banner, 'Banner_Atreides_Placeable')
h.m_FreeRotation.Yaw = 33
world.aim = { x = 400, y = 900, z = 0 } tick(30)
check(h.m_FreeRotation.Yaw == 33 and buildingSettings.m_FreeRotateSpeed == 5 and zeroOffset(),
    'a banner (no player rotation) is left alone')
check(logged('BP_Banner_C %(Banner_Atreides_Placeable%): the game positions it itself, left alone'), '... and that is logged')
takeOut(Chest, 'StorageContainer_Placeable', VehicleBrush) tick(30)
check(h.m_FreeRotation.Yaw == 33 and buildingSettings.m_FreeRotateSpeed == 5, 'a vehicle brush is left alone')
takeOut(Chest, 'StorageContainer_Placeable') tick(30)
check(angle(h.m_FreeRotation.Yaw, 35) and buildingSettings.m_FreeRotateSpeed == 45, 'a chest snaps again')
putAway() tick(30)
check(buildingSettings.m_FreeRotateSpeed == 5 and zeroOffset(), 'preview put away: the game\'s step is back')

-- ---- settings from the NBS Settings menu, applied at once --------------------------------------------------------
local function apply(text)
    writeFile(iniFile, text)
    shared['NBS/Settings/v1/PlacementSnap/request'] = (shared['NBS/Settings/v1/PlacementSnap/request'] or 0) + 1
    tick(30)
end
local ini = readFile('PlacementSnap/mod.ini')
takeOut(Chest, 'StorageContainer_Placeable')
apply((ini:gsub('SnapRotation=true', 'SnapRotation=false'):gsub('SnapToSame=true', 'SnapToSame=false')))
check(logged('settings applied: 45%-degree rotation off, same%-item snap off within 75 cm, free key LeftShift, grid snap off'), 'both off from the menu')
h.m_FreeRotation.Yaw = 33 tick(10)
world.aim = { x = beside(A, uy, -150).x, y = beside(A, uy, -150).y, z = 0 } tick(60)
check(h.m_FreeRotation.Yaw == 33 and buildingSettings.m_FreeRotateSpeed == 5 and zeroOffset(), 'both off: the game places freely')
apply((ini:gsub('SnapToSame=true', 'SnapToSame=false')))
check(angle(h.m_FreeRotation.Yaw, 35) and zeroOffset(), 'rotation alone: the angle snaps, the position does not')
apply((ini:gsub('SnapRotation=true', 'SnapRotation=false'):gsub('FreeKey=LeftShift', 'FreeKey=LeftAlt')))
check(logged('free key LeftAlt'), 'the free key is a setting')
tick(60)
check(not zeroOffset() and angle(h.m_FreeRotation.Yaw, 35), 'same-item snap alone: beside A, at A\'s angle')
held.LeftAlt = true tick(5)
check(zeroOffset(), 'the new free key lets go')
held.LeftAlt = nil
apply((ini:gsub('SnapDistance=75', 'SnapDistance=30')))
check(logged('same%-item snap on within 30 cm'), 'the snap distance is a setting')
world.aim = { x = beside(A, uy, -SPACE_Y - 50).x, y = beside(A, uy, -SPACE_Y - 50).y, z = 0 } tick(60)
check(zeroOffset(), '50 cm from the spot is out of a 30 cm snap distance')
world.aim = { x = beside(A, uy, -SPACE_Y - 20).x, y = beside(A, uy, -SPACE_Y - 20).y, z = 0 } tick(60)
check(not zeroOffset(), '20 cm is in')
apply(ini)

-- ---- 3. the grid snap: a point of the tile under the aim, with no neighbour ------------------------------------------
-- A clean floor: nothing placed and the game's own refusals off. The tiles are the building's: cells of 512 cm from its
-- middle, turned by its yaw (170). A point in a tile's own frame has x along the grid's x and y along its y. The camera looks
-- along the world's +y, which is the grid's -y: "top" is -y, "bottom" +y, "right" is +x, "left" -x.
for i = #actors, 1, -1 do actors[i] = nil end
world.refuse, world.wall, world.aimAt, world.aimNz, world.blocked, world.pawnIn = nil, nil, nil, nil, nil, nil
local GC, GS = math.cos(math.rad(170)), math.sin(math.rad(170))
local function tileMiddle(i, j) return { x = (i * GC - j * GS) * 512, y = (i * GS + j * GC) * 512 } end
local function inTile(t, p) local dx, dy = p.x - t.x, p.y - t.y return { x = dx * GC + dy * GS, y = -dx * GS + dy * GC } end
local function fromTile(t, x, y) return { x = t.x + x * GC - y * GS, y = t.y + x * GS + y * GC, z = 0 } end
local t0 = tileMiddle(3, 1)
local function aimAt(qx, qy, frames) world.aim = fromTile(t0, qx, qy) tick(frames or 90) end

-- an item's model in the tile frame ({ x0, x1, y0, y1 }): the corners of its first (visible) mesh, worked out here on their own
local function modelIn(t, actor)
    local m = actor.meshes[1]
    local b, loc, rot, sc = m.StaticMesh.GetBoundingBox(), m.K2_GetComponentLocation(), m.K2_GetComponentRotation(), m.K2_GetComponentScale()
    local r = math.rad(rot.Yaw)
    local lo, hi = { x = math.huge, y = math.huge }, { x = -math.huge, y = -math.huge }
    for _, px in ipairs({ b.Min.X, b.Max.X }) do
        for _, py in ipairs({ b.Min.Y, b.Max.Y }) do
            local sx, sy = px * sc.X, py * sc.Y
            local q = inTile(t, { x = loc.X + sx * math.cos(r) - sy * math.sin(r), y = loc.Y + sx * math.sin(r) + sy * math.cos(r) })
            lo.x, lo.y, hi.x, hi.y = math.min(lo.x, q.x), math.min(lo.y, q.y), math.max(hi.x, q.x), math.max(hi.y, q.y)
        end
    end
    return { x0 = lo.x, x1 = hi.x, y0 = lo.y, y1 = hi.y }
end
-- the chest's placement box (centre 12 cm in front of its pivot) in the tile frame, `half` a side half-length
local function boxRect(t, cx, cy, yaw, half)
    local r = math.rad(yaw)
    local lo, hi = { x = math.huge, y = math.huge }, { x = -math.huge, y = -math.huge }
    for _, sx in ipairs({ -half, half }) do
        for _, sy in ipairs({ -half, half }) do
            local q = inTile(t, { x = cx + sx * math.cos(r) - sy * math.sin(r), y = cy + sx * math.sin(r) + sy * math.cos(r) })
            lo.x, lo.y, hi.x, hi.y = math.min(lo.x, q.x), math.min(lo.y, q.y), math.max(hi.x, q.x), math.max(hi.y, q.y)
        end
    end
    return { x0 = lo.x, x1 = hi.x, y0 = lo.y, y1 = hi.y }
end
local function chestBox(loc, yaw, half) -- loc: the chest's pivot
    local r = math.rad(yaw)
    return boxRect(t0, loc.x + 12 * math.cos(r), loc.y + 12 * math.sin(r), yaw, half)
end
local function meets(a, b) return a.x0 < b.x1 and a.x1 > b.x0 and a.y0 < b.y1 and a.y1 > b.y0 end
local function onStep(yaw, step) local r = (yaw - 170) % step return r < 0.01 or step - r < 0.01 end
local function sitsAt(actor, i, j, what) -- the model's point (i, j) is on the tile's point (i, j)
    local m = modelIn(t0, actor)
    local okx = (i == 1 and near(m.x1, 256, 0.5)) or (i == -1 and near(m.x0, -256, 0.5)) or (i == 0 and near((m.x0 + m.x1) / 2, 0, 0.5))
    local oky = (j == 1 and near(m.y1, 256, 0.5)) or (j == -1 and near(m.y0, -256, 0.5)) or (j == 0 and near((m.y0 + m.y1) / 2, 0, 0.5))
    check(okx and oky, string.format('%s (model x %.1f to %.1f, y %.1f to %.1f)', what, m.x0, m.x1, m.y0, m.y1))
end
local function pointOf(i, j) -- what the player calls it, looking along the world's +y
    local v, h = j < 0 and 'top' or j > 0 and 'bottom' or nil, i > 0 and 'right' or i < 0 and 'left' or nil
    return (v and h) and (v .. ' ' .. h) or v or h or 'middle'
end

-- the key: off by default, one tap flips it, in mod.ini and with a message, with no preview out
local said = {}
world.comm = obj({ name = 'Communinet', ClientCommuninetMessage = function(_, _, _, _, _, _, texts) said[#said + 1] = texts[1] end })
check(readFile(iniFile):find('\nSnapToGrid=false', 1, true) and readFile(iniFile):find('\nGridKey=F6', 1, true),
    'the grid snap is off by default, on key F6')
held.F6 = true tick(30) held.F6 = nil tick(3)
check(#said == 1 and said[1]:find('snapping to the grid is on', 1, true), 'F6 turns it on, once, with a message')
check(readFile(iniFile):find('\nSnapToGrid=true', 1, true), '... and keeps it in mod.ini')
held.F6 = true tick(3) held.F6 = nil tick(3)
check(#said == 2 and said[2]:find('snapping to the grid is off', 1, true) and readFile(iniFile):find('\nSnapToGrid=false', 1, true),
    'a second tap turns it off')
held.F6 = true tick(3) held.F6 = nil tick(3)
check(#said == 3, 'and on again')

-- on a corner of the tile the item turns by quarter turns, the point of the item is on that point of the tile
h.m_FreeRotation.Yaw = 33
takeOut(Chest, 'StorageContainer_Placeable')
aimAt(200, -200)
check(logged('BP_StorageContainer_C: 155 x 155 cm for the grid %(its model'), 'the grid takes the box of the model the preview shows')
sitsAt(preview, 1, -1, 'top right corner: the item\'s top right corner is on the tile\'s')
check(logged('grid snap, top right of the tile: flush'), '... and it is logged')
check(onStep(brush.yaw, 90) and onStep(h.m_FreeRotation.Yaw, 90) and buildingSettings.m_FreeRotateSpeed == 90,
    'a corner: quarter turns of the tile, Alt+wheel turns 90 degrees a notch')
check(zeroOffset(0) == false, 'the preview is moved off the game\'s own spot')
check(angle(brush.yaw, 350), 'from 33 degrees the nearest quarter turn of the grid (170) is 350')
putAway() tick(5)
h.m_FreeRotation.Yaw = 350 -- a preview whose angle is on a step: turning it counts from there
takeOut(Chest, 'StorageContainer_Placeable')
aimAt(200, -200)
local r0 = h.m_FreeRotation.Yaw
notch(1) tick(60)
check(angle(h.m_FreeRotation.Yaw, r0 + 90), 'one notch: a quarter turn')
sitsAt(preview, 1, -1, '... on the same corner')
turn(20) tick(3)
check(angle(h.m_FreeRotation.Yaw, r0 + 90), 'turning 20 degrees stays on the step')
turn(30) tick(3)
check(angle(h.m_FreeRotation.Yaw, r0 + 180), 'half a quarter turn on: the next step')

-- all nine points, each with the item's own point on the tile's
for _, i in ipairs({ 1, 0, -1 }) do
    for _, j in ipairs({ -1, 0, 1 }) do
        aimAt(i * 200, j * 200)
        local label = pointOf(i, j)
        sitsAt(preview, i, j, 'aim at the ' .. label .. ': the item\'s ' .. label .. ' on the tile\'s')
        local step = (i == 0 and j == 0) and 45 or 90
        check(onStep(brush.yaw, step) and buildingSettings.m_FreeRotateSpeed == step,
            label .. ': turns by ' .. step .. ' degrees')
        if i ~= 0 or j ~= 0 then check(logged('grid snap, ' .. label .. ' of the tile: flush'), label .. ' is logged') end
    end
end
-- the middle: 45 degree steps
aimAt(0, 0)
r0 = h.m_FreeRotation.Yaw
notch(1) tick(60)
check(angle(h.m_FreeRotation.Yaw, r0 + 45) and buildingSettings.m_FreeRotateSpeed == 45, 'the middle: a notch is 45 degrees')
sitsAt(preview, 0, 0, '... and the item\'s middle stays on the tile\'s middle')
-- the middle's 45 degree step has no nearest quarter turn: going on to a corner takes one, and the turning counts from it
putAway() tick(5)
h.m_FreeRotation.Yaw = 215 -- exactly between two quarter turns of the 170 grid
takeOut(Chest, 'StorageContainer_Placeable')
aimAt(0, 0)
check(angle(h.m_FreeRotation.Yaw, 215), 'on the middle a 45 degree step stays')
aimAt(200, -200)
local yc = h.m_FreeRotation.Yaw
check(onStep(yc, 90), 'from a 45 degree step on to a corner: a quarter turn')
turn(-3) tick(3)
check(angle(h.m_FreeRotation.Yaw, yc), 'a small turn either way does not flip it by a quarter turn')
turn(6) tick(3)
check(angle(h.m_FreeRotation.Yaw, yc), '... the other way neither')

-- the point name follows where the player looks
camera.yaw = 350 aimAt(200, -200)
check(logged('grid snap, bottom right of the tile: flush'), 'looking the other way the same corner is the bottom right')
camera.yaw = 90

-- built where the preview was, and logged
aimAt(200, -200)
local G1 = place()
check(near(inTile(t0, G1.loc).x, inTile(t0, brush.loc).x, 0.01) and logged('built BP_StorageContainer_C at .*%(on the grid, top right of the tile %(done%)%)'),
    'built on the grid, logged by its point')
check(count('something blocks it') == 0, 'nothing was in the way so far')
for i = #actors, 1, -1 do actors[i] = nil end -- that chest would block this corner from here on

-- another size: a cistern (200 x 200 cm) has its corner, side and middle on the same tile points
takeOut(Cistern, 'MediumWaterCistern_Placeable')
aimAt(-200, 200) sitsAt(preview, -1, 1, 'a cistern: bottom left corner')
aimAt(0, -200) sitsAt(preview, 0, -1, 'a cistern: top side')
aimAt(0, 0) sitsAt(preview, 0, 0, 'a cistern: middle')
takeOut(Chest, 'StorageContainer_Placeable')

-- not on a floor tile: the game's own position
world.aimAt, world.aimNz = rug, 1 aimAt(200, -200)
check(zeroOffset(), 'the crosshair on a rug: no grid snap')
world.aimAt, world.aimNz = building, 0.2 aimAt(200, -200)
check(zeroOffset(), 'on a steep surface: no grid snap')
world.aimAt, world.aimNz = nil, nil aimAt(200, -200)
sitsAt(preview, 1, -1, 'back on the floor: snapped again')

-- the same-item snap waits while the grid snap is on, and is back when it is off. A chest in the middle of the tile, and the aim
-- on the spot beside it (its model is 155.4 cm wide, so the spot is 155.9 cm from the middle).
local P = placeChest(t0.x, t0.y, 0, 170)
local mP = modelIn(t0, P)
held.F6 = true tick(3) held.F6 = nil tick(3)
local before = count('snapped beside one of its kind')
aimAt(156, 0)
check(count('snapped beside one of its kind') == before + 1 and near(modelIn(t0, preview).x0, mP.x1 + 0.5, 1),
    'grid snap off: the chest snaps beside the other one')
held.F6 = true tick(3) held.F6 = nil tick(3)
before = count('snapped beside one of its kind')
aimAt(156, 0)
sitsAt(preview, 1, 0, 'grid snap on: the side of the tile instead, not beside the other chest')
check(count('snapped beside one of its kind') == before, '... and it did not snap beside it')
for i = #actors, 1, -1 do actors[i] = nil end

-- something blocks the corner: the item moves diagonally toward the opposite corner until it is free, then comes back
-- toward the sides. The wall is a rectangle of the tile frame: the game's check (75 cm) and the sweep (73 cm) both see it.
aimAt(200, -200)
local flushLoc = { x = brush.loc.x, y = brush.loc.y }
local F = modelIn(t0, preview)
local wall = { x0 = F.x0 + 50, x1 = 800, y0 = -800, y1 = F.y1 - 60 }
local function refusal(loc) if meets(chestBox(loc, brush.yaw, 75), wall) then return 'Invalid position' end end
world.refuse = function(loc) return refusal(loc) end
world.blocked = function(from, half, orient)
    return meets(boxRect(t0, from.X, from.Y, orient.Yaw, half.X), wall)
end
aimAt(-200, -200, 5) aimAt(200, -200)
local M = modelIn(t0, preview)
check(logged('grid snap, top right of the tile: something blocks it, moved'), 'blocked: it is found a spot')
check(near(M.x1, 256, 0.5), 'the search came back to the right side (x ' .. M.x1 .. ')')
check(M.y0 > -256 + 60 and M.y0 < -256 + 120, 'it moved toward the bottom (y ' .. M.y0 .. ')')
-- the rule as the player gave it, written out: away diagonally until free, then back toward the top, then toward the right
local function expected(free) -- the camera looks along the grid's -y: the top is -y, so y comes first
    local d = 0
    while not free(-d, d) do d = d + 5 if d > 256 then return nil end end
    local ox, oy = -d, d
    while oy ~= 0 and free(ox, oy - 5) do oy = oy - 5 end
    while ox ~= 0 and free(ox + 5, oy) do ox = ox + 5 end
    return ox, oy
end
local ex, ey = expected(function(ox, oy)
    local loc = { x = flushLoc.x + ox * GC - oy * GS, y = flushLoc.y + ox * GS + oy * GC }
    return not meets(chestBox(loc, brush.yaw, 73), wall)
end)
check(ex ~= nil and near(brush.loc.x, flushLoc.x + ex * GC - ey * GS, 0.3) and near(brush.loc.y, flushLoc.y + ex * GS + ey * GC, 0.3),
    string.format('the spot is the one the rule finds: %d along x, %d along y', ex or 0, ey or 0))
check(refusal(brush.loc) == nil, 'the game takes the spot')
local up = { x = brush.loc.x + 5 * GS, y = brush.loc.y - 5 * GC }
check(meets(chestBox(up, brush.yaw, 73), wall), '5 cm more toward the top would be blocked: the last step was undone')
check(count('further in') == 0, 'the sweep and the game agreed')
world.refuse, world.blocked = nil, nil

-- what the sweep does not see: a wall 1 cm inside the game's box and 1 cm outside the sweep's. The game's verdict moves it
-- further in, 5 cm at a time.
aimAt(-200, 200, 5) aimAt(200, -200)
local flush = chestBox(brush.loc, brush.yaw, 75)
local thin = { x0 = flush.x1 - 1, x1 = flush.x1 + 400, y0 = -800, y1 = 800 }
world.refuse = function(loc) if meets(chestBox(loc, brush.yaw, 75), thin) then return 'Invalid position' end end
world.blocked = function(from, half, orient) return meets(boxRect(t0, from.X, from.Y, orient.Yaw, half.X), thin) end
aimAt(-200, 200, 5) aimAt(200, -200)
check(logged('grid snap: the game refuses it %(Invalid position%) and nothing is in the way: trying 5 cm further in'), 'the verdict asks for 5 cm more')
M = modelIn(t0, preview)
check(near(M.x1, 251, 0.5) and near(M.y0, -251, 0.5), 'the corner moved 5 cm in along both axes')
check(world.refuse(brush.loc) == nil, 'and the game takes it there')
check(logged('the game refuses it %(Invalid position%) and the sweep sees nothing in it: the spot is at %-?%d+, %-?%d+, %-?%d+ facing %-?%d+%.%d '
    .. '%(the tile at %-?%d+, %-?%d+ facing %-?%d+%.%d, zone %-?%d, %-?%d%); the brush stands %d+ cm from it and faces %-?%d+%.%d '
    .. '%(the preview %-?%d+%.%d, the free rotation %d+%.%d%); the verdict is %d+ ms old; its pivot is %d+ cm from where the crosshair points, '
    .. 'and %+0 cm higher than that floor, the player is %d+ cm from it; its box touches BiomeVolume_1, corner probes '
    .. '%(1 at 62, %-60: floor %+0 cm %(BP_DuneBuildingBase_C_1%), touches BiomeVolume_1'), 'the first refusal says where the spot is, how the brush stands and what stands at each corner probe, and the floor under it, each object by its own name')
check(logged('without this mod\'s offset of 28 cm, its box touches BiomeVolume_1, BP_DuneBuildingBase_C_1%*, corner probes %(1 at 62, %-60: floor %+0 cm'),
    'and the same at the spot the game would have chosen without the mod\'s offset (an object that blocks the player is starred)')
check(logged('BP_StorageContainer_C: grid snap, .- of the tile: the game accepts it: the spot is at .-; the verdict is %d+ ms old; its pivot is %d+ cm from where the crosshair points, '
    .. 'and %+0 cm higher than that floor, the player is %d+ cm from it; its box touches'),
    'a spot the game accepts is written down in full too, to set against the refused ones')
local accepted = 0
for _, l in ipairs(logs) do if l:find('BP_StorageContainer_C: grid snap, .- of the tile: the game accepts it:') then accepted = accepted + 1 end end
check(accepted >= 1 and accepted <= 10, 'at most ten such lines per kind (' .. accepted .. ')')
world.refuse, world.blocked = nil, nil

-- nothing free within half a tile: the game's own position
local everything = { x0 = -1000, x1 = 1000, y0 = -1000, y1 = 1000 }
world.refuse = function() return 'Invalid position' end
world.blocked = function(from, half, orient) return true end
aimAt(-200, 200, 5) aimAt(200, -200)
check(logged('grid snap, top right of the tile: nothing free within 256 cm, placing freely there'), 'no room: it says so')
check(zeroOffset(), '... and the preview is the game\'s own again')
check(onStep(brush.yaw, 90), '... but still turned to the tile\'s quarter turns')
world.refuse, world.blocked = nil, nil
aimAt(-200, 200, 5) aimAt(200, -200)
sitsAt(preview, 1, -1, 'the way cleared: a new aim finds the corner again')

-- the character in the spot is no obstacle to search for: the preview waits where it is
world.pawnIn = function() return true end
world.refuse = function() return 'Invalid position' end
aimAt(-200, 200, 5)
before = count('placing freely') + count('further in') + count('something blocks it')
aimAt(200, -200, 200)
sitsAt(preview, 1, -1, 'the character stands in the spot: the preview stays on the corner')
check(count('placing freely') + count('further in') + count('something blocks it') == before, '... with no search and no giving up')
world.pawnIn, world.refuse = nil, nil
tick(10)
sitsAt(preview, 1, -1, 'the character steps away: still there')

-- the middle, blocked: nothing moves, nothing is searched
world.refuse = function() return 'Invalid position' end
world.blocked = function() return true end
before = count('something blocks it') + count('placing freely') + count('further in')
aimAt(0, 0, 5) aimAt(0, 0, 150)
sitsAt(preview, 0, 0, 'the middle, blocked: the item stays on the middle')
check(count('something blocks it') + count('placing freely') + count('further in') == before, '... and nothing is searched')
world.refuse, world.blocked = nil, nil

-- an animated model (a wind turbine): its static mesh is the direction arrow beside it, the model is skeletal; the box of the
-- model is the skeleton's, not the arrow's 24 x 24 cm
local function skeletalIn(t, actor) -- the skeletal bounds (their middle on the actor, a box in its own axes) in the tile frame
    local sk, r = actor.skeletals[1], math.rad(actor.yaw)
    local b = sk.SkeletalMesh.GetImportedBounds() -- the exact ones
    local lo, hi = { x = math.huge, y = math.huge }, { x = -math.huge, y = -math.huge }
    for _, px in ipairs({ b.Origin.X - b.BoxExtent.X, b.Origin.X + b.BoxExtent.X }) do
        for _, py in ipairs({ b.Origin.Y - b.BoxExtent.Y, b.Origin.Y + b.BoxExtent.Y }) do
            local q = inTile(t, { x = actor.loc.x + px * math.cos(r) - py * math.sin(r), y = actor.loc.y + px * math.sin(r) + py * math.cos(r) })
            lo.x, lo.y, hi.x, hi.y = math.min(lo.x, q.x), math.min(lo.y, q.y), math.max(hi.x, q.x), math.max(hi.y, q.y)
        end
    end
    return { x0 = lo.x, x1 = hi.x, y0 = lo.y, y1 = hi.y }
end
takeOut(Turbine, 'WindTurbineDirectional_Placeable')
aimAt(200, -200)
check(logged('BP_WindTurbine_Directional_Placeable_C: 180 x 230 cm for the grid %(its model'),
    'a skeletal model is measured (its imported bounds), the arrow 22 cm past its front left out')
check(logged('on the preview: SM_Base %(SM, static, 24 x 24 cm, too small to be the model, left out%); SK_Body %(SK, skeletal, imported bounds, 180 x 230 cm%)'),
    'every mesh seen on the preview is in the log, the arrow as left out')
local SK = skeletalIn(t0, preview)
check(near(SK.x1, 256, 0.5) and near(SK.y0, -256, 0.5), 'the turbine\'s own top right corner is on the tile\'s, not the arrow\'s')
putAway() tick(5)

-- nothing but the arrow to measure (the refinery): no model, so the placement box stands in, and is kept after five tries
takeOut(Refinery, 'SpiceRefinery_Placeable')
aimAt(200, -200, 400)
check(logged('BP_SpiceRefinery_C: no model to measure on the preview yet, the placement box stands in for it; on the preview: SM_Base %(SM, static, 24 x 24 cm, too small'),
    'only the arrow: it is left out, and there is no model to measure')
check(logged('BP_SpiceRefinery_C: no model that fits measured on the preview, the placement box is kept for the grid'), '... and the placement box is kept')
local c = inTile(t0, brush.loc)
local hx, hy = 130, 150
if not onStep(brush.yaw - 170, 180) then hx, hy = 150, 130 end
check(near(c.x + hx, 256, 0.5) and near(c.y - hy, -256, 0.5), 'its placement box\'s top right corner is on the tile\'s corner')
putAway() tick(5)

-- a model that measures far smaller than the game's placement box (80 x 100 cm of a 180 x 230 box): not believed, measured again,
-- then the placement box stands for it
takeOut(Odd, 'WindTurbineDirectional_Placeable')
aimAt(200, -200, 400)
check(logged('BP_Odd_C: its model measures 80 x 100 cm on the preview, which is not its size %(the placement box is 180 x 230 cm%)'),
    'a model of 19 percent of the box is said not to be its size')
check(logged('BP_Odd_C: no model that fits measured on the preview, the placement box is kept for the grid'), '... and the placement box is kept')
takeOut(Chest, 'StorageContainer_Placeable') -- the chest again, on the middle, for what follows
aimAt(0, 0, 150)

-- turned off by the key: the game's own again, the same-item snap back
local Q = placeChest(t0.x + 700, t0.y, 0, 170)
held.F6 = true tick(3) held.F6 = nil tick(3)
check(said[#said]:find('is off', 1, true), 'the key turns the grid snap off with the preview out')
world.aim = { x = 3500, y = 3500, z = 0 } tick(60)
check(zeroOffset() and buildingSettings.m_FreeRotateSpeed == 5, 'and the preview is the game\'s own again')
for i = #actors, 1, -1 do actors[i] = nil end

-- the menu: the setting and the key are read from mod.ini
apply((ini:gsub('SnapToGrid=false', 'SnapToGrid=true'):gsub('GridKey=F6', 'GridKey=F7')))
check(logged('grid snap on %(key F7%)'), 'the menu turns it on and changes the key')
aimAt(200, -200)
sitsAt(preview, 1, -1, 'on from the menu: the corner')
held.F6 = true tick(3) held.F6 = nil tick(3)
sitsAt(preview, 1, -1, 'the old key does nothing')
held.F7 = true tick(3) held.F7 = nil tick(3)
check(near(brush.loc.x, world.aim.x, 0.5) or zeroOffset(), 'the new key turns it off')
apply(ini)
putAway() tick(10)

-- ---- the rules that keep the game safe ---------------------------------------------------------------------------
check(#nullTouches == 0, 'no null object used (UE4SS would crash on it)' .. (nullTouches[1] and (':\n' .. nullTouches[1]) or ''))
check(misses == 0, 'no object lookup by path ever missed (each miss costs tens of ms in the game)')
check(not logged('error'), 'no errors logged')

check(boxQueries > 0, 'the box query was used')
io.stdout:write(passed .. ' checks passed, ' .. traces .. ' traces, ' .. boxQueries .. ' box queries\n')
