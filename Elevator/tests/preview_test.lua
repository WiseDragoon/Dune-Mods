-- Offline test of Scripts/preview.lua (the build preview of Elevator pieces, shown where the console will stand),
-- against a fake UE4SS and a fake build handler that behaves as measured in game (2026-11-28): the preview glides 44 %
-- of the way to its spot per frame and shows the free rotation rounded to 5 degrees; Alt+wheel turns by
-- BuildingSettings' m_FreeRotateSpeed; a new item gets a new brush with the offset at 0. The building's grid is at
-- yaw 170. Run from the repository root: lua5.4 Elevator/tests/preview_test.lua
local floors = dofile('Elevator/Scripts/floors.lua')
local game = dofile('Elevator/Scripts/game.lua')
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end
local function near(a, b, tol) return math.abs(a - b) < (tol or 0.01) end
local function angle(a, b) return math.abs((a - b + 180) % 360 - 180) < 0.01 end

-- ---- fake UE4SS ------------------------------------------------------------------------------------------------
local logs = {}
local function log(s) logs[#logs + 1] = s end
local function logged(pattern) for _, l in ipairs(logs) do if l:find(pattern) then return true end end return false end
local now, frame = 0, 0
os.clock = function() return now end
local loops, nextHandle = {}, 1
function LoopInGameThreadWithDelay(ms, fn) local h = nextHandle nextHandle = h + 1 loops[h] = { ms = ms, fn = fn } return h end
function CancelDelayedAction(h) loops[h] = nil return true end
local shared = {}
ModRef = { SetSharedVariable = function(_, k, v) shared[k] = v end, GetSharedVariable = function(_, k) return shared[k] end }

local nullTouches = {}
local NULL = setmetatable({}, { __index = function(_, k)
    if k == 'IsValid' then return function() return false end end
    nullTouches[#nullTouches + 1] = k .. '\n' .. debug.traceback('', 2)
    return function() return nil end
end })
local nextAddr = 0x1000
local Obj = {}
Obj.__index = Obj
function Obj:IsValid() return true end
function Obj:GetAddress() return self.addr end
function Obj:GetFName() local n = self.name return { ToString = function() return n end } end
function Obj:GetFullName() return 'Class ' .. self.path end
function Obj:GetClass() return self.cls end
function Obj:IsA(c) local k = self.cls while k do if k == c then return true end k = k.parent end return false end
function Obj:K2_GetActorLocation() return { X = self.loc.x, Y = self.loc.y, Z = self.loc.z } end
function Obj:K2_GetActorRotation() return { Pitch = 0, Yaw = self.yaw or 0, Roll = 0 } end
function Obj:K2_GetComponentsByClass(cls)
    local list = {}
    for _, c in ipairs(self.components or {}) do
        if c.classPath == cls.path then list[#list + 1] = { get = function() return c end } end
    end
    return list
end
local byPath = {}
local function obj(t)
    nextAddr = nextAddr + 0x10
    t.addr = nextAddr
    t.path = t.path or ('/Game/Test.World:PersistentLevel.' .. (t.name or 'Obj'))
    return setmetatable(t, Obj)
end
local function class(n, path, parent, row) local c = obj({ name = n, path = path, parent = parent, row = row }) byPath[path] = c return c end
local PlaceableBrush = class('PlaceableBrush', '/Script/DuneSandbox.PlaceableBrush')
local BuildingBase = class('BuildingBase', '/Script/DuneSandbox.BuildingBase')
local BuildingBP = class('BP_DuneBuildingBase_C', '/Game/BP_DuneBuildingBase.BP_DuneBuildingBase_C', BuildingBase)
local INSTANCED = '/Script/DuneSandbox.DuneInstancedBuildingComponent'
class('DuneInstancedBuildingComponent', INSTANCED)
-- building pieces' meshes, sized like the game's: a floor tile (523 x 525 cm), a floor of 5 x 5 tiles (its pivot in its
-- middle: on a tile corner, like the Carthag floors)
local function boxMesh(name, sx, sy)
    return obj({ name = name, GetBoundingBox = function()
        return { Min = { X = -sx / 2, Y = -sy / 2, Z = 0 }, Max = { X = sx / 2, Y = sy / 2, Z = 20 } } end })
end
local FLOOR, BIG_FLOOR = boxMesh('SM_Env_PB_Atre_Outpost_Floor', 523, 525), boxMesh('SM_Env_Arch_Eco_Carthag_Floor_01', 2560, 2560)
-- WiseCore pieces: the Small Storage Container's class, told apart by their row (a game container has its own row)
local SILO = '/Game/Dune/Environment/Props/Interactables/BP_SpiceSiloContainer.BP_SpiceSiloContainer_C'
local CallConsole = class('BP_SpiceSiloContainer_C', SILO, nil, 'WC_Elevator_CallConsole')
local Lift2x2 = class('BP_SpiceSiloContainer_C', SILO .. '#2x2', nil, 'WC_Elevator_Lift2x2')
local SmallChest = class('BP_SpiceSiloContainer_C', SILO .. '#chest', nil, 'SpiceSilo_Placeable')
local Chest = class('BP_StorageContainer_C', '/Game/BP_StorageContainer.BP_StorageContainer_C', nil, 'StorageContainer_Placeable')
local Rug = class('BP_Rug_C', '/Game/BP_Rug.BP_Rug_C')
local settings = obj({ name = 'Default__BuildingSettings', path = '/Script/DuneSandbox.Default__BuildingSettings', m_FreeRotateSpeed = 5 })
byPath[settings.path] = settings
local kismet = obj({ name = 'Default__KismetSystemLibrary', path = '/Script/Engine.Default__KismetSystemLibrary' })
byPath[kismet.path] = kismet

-- the world: a building (grid at yaw 170) whose floor (z = 0) covers |x|, |y| < 3000, a rug on it at (900, 900)
local building = obj({ name = 'BP_DuneBuildingBase_C_1', cls = BuildingBP, loc = { x = 37, y = -12, z = 0 }, yaw = 170 })
building.components = { obj({ name = 'InstancedBuildingComponent_0', classPath = INSTANCED, StaticMesh = FLOOR,
    GetInstanceCount = function() return 1 end,
    GetInstanceTransform = function(_, i, t) t.Translation = { X = 37, Y = -12, Z = 0 } return i == 0 end }) }
local GRID = { x = 37, y = -12, yaw = 170 }
local rug = obj({ name = 'BP_Rug_C_1', cls = Rug, loc = { x = 900, y = 900, z = 0 } })
-- a second building like those of the user's base's second 100 m square (2026-12-02): its floor (6000 < x < 9000) is
-- on the grid ROOF, but its own origin stands 0.235 x 0.392 tiles off it; a trace on it reports the floor tile hit
local ROOF = { x = 7000, y = 0, yaw = 170 }
local roof = obj({ name = 'BP_DuneBuildingBase_C_2', cls = BuildingBP, yaw = 170,
    loc = { x = ROOF.x + 0.235 * 512 * math.cos(math.rad(170)) - 0.392 * 512 * math.sin(math.rad(170)),
            y = ROOF.y + 0.235 * 512 * math.sin(math.rad(170)) + 0.392 * 512 * math.cos(math.rad(170)), z = 0 } })
local roofTiles = obj({ name = 'InstancedBuildingComponent_0', classPath = INSTANCED, StaticMesh = FLOOR })
function roofTiles:GetInstanceCount() return 15 end
function roofTiles:GetInstanceTransform(i, t) -- item 14: the tile hit last; item 0: the tile at ROOF
    local m = i == 14 and floors.snap(roofTiles.at, ROOF, ROOF.yaw, 512) or ROOF
    t.Translation = { X = m.x, Y = m.y, Z = 0 }
    return i == 14 or i == 0
end
-- the roof's x > 8000 part is a big floor: its pivot on a tile corner of ROOF's grid
local CARTHAG = floors.gridPoint(2.5, 0.5, ROOF, 512)
local carthag = obj({ name = 'InstancedBuildingComponent_1', classPath = INSTANCED, StaticMesh = BIG_FLOOR })
function carthag:GetInstanceCount() return 1 end
function carthag:GetInstanceTransform(i, t) t.Translation = { X = CARTHAG.x, Y = CARTHAG.y, Z = 0 } return i == 0 end
roof.components = { roofTiles, carthag }
-- a third building: one triangle floor (a foundation wedge, 509 x 442 cm, its pivot at its middle, its point toward -Y)
-- at (12000, 0), turned half a turn by its own rotation
local WEDGE_AT = { x = 12000, y = 0, yaw = 180 }
local wedgeH = 509 * math.sqrt(3) / 2
local WEDGE = obj({ name = 'SM_Env_PB_Choam_Level2_FoundationWedge', GetBoundingBox = function()
    return { Min = { X = -254.5, Y = -2 * wedgeH / 3, Z = 0 }, Max = { X = 254.5, Y = wedgeH / 3, Z = 20 } } end })
local triBuilding = obj({ name = 'BP_DuneBuildingBase_C_3', cls = BuildingBP, yaw = 0, loc = { x = WEDGE_AT.x, y = WEDGE_AT.y, z = 0 } })
local wedgeFloor = obj({ name = 'InstancedBuildingComponent_0', classPath = INSTANCED, StaticMesh = WEDGE })
function wedgeFloor:GetInstanceCount() return 1 end
function wedgeFloor:GetInstanceTransform(i, t)
    t.Translation = { X = WEDGE_AT.x, Y = WEDGE_AT.y, Z = 0 }
    t.Rotation = { X = 0, Y = 0, Z = math.sin(math.rad(WEDGE_AT.yaw) / 2), W = math.cos(math.rad(WEDGE_AT.yaw) / 2) }
    return i == 0
end
triBuilding.components = { wedgeFloor }
local seenTri
local CAMERA = { X = 0, Y = -2000, Z = 600 }
local held = {}
local cam = obj({ name = 'Camera', GetCameraLocation = function() return { X = CAMERA.X, Y = CAMERA.Y, Z = CAMERA.Z } end,
    GetCameraRotation = function() return { Pitch = -15, Yaw = 90, Roll = 0 } end })
local pc = obj({ name = 'PC', PlayerCameraManager = cam })
local pawn = obj({ name = 'Pawn', Controller = pc })
pc.Pawn = pawn
local comp = obj({ name = 'DuneBuildSystem' })
pawn.m_DuneBuildSystemComponent = comp
local h = obj({ name = 'Handler', path = '/Game/Test.World:PersistentLevel.Pawn.BuildingSystemBrushHandler',
    m_BuildableBrush = NULL, m_FreeRotation = { Pitch = 0, Yaw = 33, Roll = 0 }, m_FreeTranslate = { X = 0, Y = 0, Z = 0 },
    GetOwner = function() return pawn end })
comp.m_BrushHandler = h
byPath[h.path] = h
local misses = 0
function StaticFindObject(path) if byPath[path] then return byPath[path] end misses = misses + 1 return NULL end
function FindFirstOf(n) if n == 'DunePlayerController' then return pc end return NULL end
function FindAllOf(n) if n == 'BP_DuneBuildingBase_C' then return { building, roof, triBuilding } end return nil end

-- the game's side: its own spot is the aim (on the floor), plus the offset; the preview glides there 44 % a frame and
-- shows the free rotation rounded to 5 degrees
local world = { aim = { x = 400, y = 300, z = 0 }, nz = 1 }
local brush, preview
local function takeOut(cls)
    preview = obj({ name = cls.name .. '_preview', cls = cls, loc = { x = world.aim.x, y = world.aim.y, z = 0 }, yaw = 0,
        m_BuildingType = { Name = { ToString = function() return cls.row end } } })
    brush = obj({ name = 'Brush', cls = PlaceableBrush, loc = { x = world.aim.x, y = world.aim.y, z = 0 }, yaw = 0,
        m_PlaceableBlueprint = preview })
    h.m_BuildableBrush = brush
    h.m_FreeTranslate = { X = 0, Y = 0, Z = 0 }
end
local function putAway() h.m_BuildableBrush = NULL brush, preview = nil, nil end
local function round5(y) return math.floor(y / 5 + 0.5) * 5 end
function kismet:LineTraceSingle(ctx, from, to, channel, complex, ignore, draw, hit)
    assert(ctx == pawn and type(ignore) == 'table' and type(hit) == 'table', 'trace arguments')
    local function ignored(a) for _, x in ipairs(ignore) do if x == a then return true end end return false end
    local function struck(point, actor, nz)
        hit.ImpactPoint = { X = point.x, Y = point.y, Z = point.z }
        hit.ImpactNormal = { X = 0, Y = 0, Z = nz }
        hit.HitObjectHandle = { Actor = { Get = function() return actor end } }
        return true
    end
    if from.X == CAMERA.X and from.Y == CAMERA.Y and from.Z == CAMERA.Z then
        return struck(world.aim, world.aim.x > 11000 and triBuilding or (world.aim.x > 6000 and roof or building), world.nz)
    end
    assert(from.X == to.X and from.Y == to.Y and from.Z > to.Z, 'the other trace goes straight down')
    if not ignored(rug) and math.abs(from.X - rug.loc.x) < 150 and math.abs(from.Y - rug.loc.y) < 150 then
        return struck({ x = from.X, y = from.Y, z = 2 }, rug, 1)
    end
    if math.abs(from.X) < 3000 and math.abs(from.Y) < 3000 then return struck({ x = from.X, y = from.Y, z = 0 }, building, 1) end
    if from.X > 11000 and from.X < 13000 and math.abs(from.Y) < 1000 then -- the triangle floor
        hit.Component = { Get = function() return wedgeFloor end }
        hit.Item = 0
        return struck({ x = from.X, y = from.Y, z = 0 }, triBuilding, 1)
    end
    if from.X > 8000 and from.X < 9000 and math.abs(from.Y) < 1000 then
        hit.Component = { Get = function() return carthag end }
        hit.Item = 0
        return struck({ x = from.X, y = from.Y, z = 0 }, roof, 1)
    end
    if from.X > 6000 and from.X < 9000 and math.abs(from.Y) < 3000 then
        roofTiles.at = { x = from.X, y = from.Y }
        hit.Component = { Get = function() return roofTiles end }
        hit.Item = 14
        return struck({ x = from.X, y = from.Y, z = 0 }, roof, 1)
    end
    return false
end
local function tick(n)
    for _ = 1, n or 1 do
        now, frame = now + 1 / 60, frame + 1
        if brush then
            local t = h.m_FreeTranslate
            local target = { x = world.aim.x + t.X, y = world.aim.y + t.Y }
            brush.loc.x = brush.loc.x + 0.44 * (target.x - brush.loc.x)
            brush.loc.y = brush.loc.y + 0.44 * (target.y - brush.loc.y)
            brush.yaw = round5(h.m_FreeRotation.Yaw)
        end
        local snapshot = {}
        for k, l in pairs(loops) do snapshot[k] = l end
        for _, l in pairs(snapshot) do
            if l.ms == 1 or (l.ms == 250 and frame % 15 == 0) then l.fn() end
        end
    end
end
local function notch(n) h.m_FreeRotation.Yaw = h.m_FreeRotation.Yaw + n * settings.m_FreeRotateSpeed end
local function frames() local n = 0 for _, l in pairs(loops) do if l.ms == 1 then n = n + 1 end end return n end

-- ---- the module, with the Elevator's rules (main.lua) ------------------------------------------------------------
local preview_ = dofile('Elevator/Scripts/preview.lua')
preview_.install({
    kinds = { WC_Elevator_CallConsole = 'call', WC_Elevator_Lift1x1 = 'platform', WC_Elevator_Lift2x2 = 'platform' },
    target = function(kind, aim, f, yaw)
        if f.tri then -- a triangle floor under the crosshair, as main.lua's target does
            seenTri = f.tri
            local m = floors.triConsoleSpot(aim, yaw, f.tri, 512)
            m.step = 30
            return m
        end
        local m = floors.consoleSpot(aim, yaw, f, 512, 256)
        if world.step then -- a triangle floor: the target turns to its own step and says it
            m.step, m.yaw = world.step, floors.roundYawTo(yaw, f.yaw, world.step)
        end
        return m
    end,
    grid = function(p, pawn, ignore) return game.grid(p, pawn, ignore) end,
    log = log,
})
local function expected(aim, yaw) return floors.consoleSpot(aim, yaw, GRID, 512, 256) end

tick(60)
check(frames() == 0 and settings.m_FreeRotateSpeed == 5 and (shared.PreviewSteeredBy or 0) == 0, 'no preview: nothing runs per frame')

-- a call console: shown at its cell's nearest spot, turned to the grid's nearest 45 degrees
takeOut(CallConsole)
tick(60)
local want = expected(world.aim, 33)
check(frames() == 1, 'a per-frame pass while an Elevator preview is out')
check(near(brush.loc.x, want.x, 0.2) and near(brush.loc.y, want.y, 0.2), 'the preview stands on the console\'s spot')
check(angle(h.m_FreeRotation.Yaw, want.yaw) and angle(brush.yaw, want.yaw), 'turned as the console will be (' .. want.yaw .. ')')
check(settings.m_FreeRotateSpeed == 45 and shared.PreviewSteeredBy == brush.addr, 'Alt+wheel steps 45 degrees; Placement Snap is told')
check(logged('preview: shown where the console will stand'), 'logged once')
notch(1) tick(20)
check(angle(h.m_FreeRotation.Yaw, want.yaw + 45), 'one Alt+wheel notch: the next direction')
notch(-1) tick(20)

-- another place in the cell: another spot
world.aim = { x = 120, y = 90, z = 0 } tick(60)
want = expected(world.aim, h.m_FreeRotation.Yaw)
check(near(brush.loc.x, want.x, 0.2) and near(brush.loc.y, want.y, 0.2), 'aimed elsewhere in the cell: that spot')
local built = { x = brush.loc.x, y = brush.loc.y }
local again = floors.consoleSpot(built, brush.yaw, GRID, 512, 256)
check(near(again.x, built.x, 0.2) and near(again.y, built.y, 0.2), 'built there, the scan has nothing to move')

-- a spot that asks for another Alt+wheel step (a triangle floor: 30 degrees): the game's step follows it, and goes back
world.step = 30 tick(60)
check(settings.m_FreeRotateSpeed == 30, 'a target with its own step: one Alt+wheel notch is 30 degrees there')
local yaw0 = h.m_FreeRotation.Yaw
notch(1) tick(20)
check(angle(h.m_FreeRotation.Yaw, yaw0 + 30), 'one notch: 30 degrees on to the next direction')
notch(-1) tick(20)
world.step = nil tick(60)
check(settings.m_FreeRotateSpeed == 45, 'back on a square grid: 45 degrees again')

-- a triangle floor under the crosshair: the triangle comes through the scan's own grid lookup and the preview to the
-- target (its middle, its own angle), the console stands at that triangle's spot, and one notch is 30 degrees
world.aim = { x = WEDGE_AT.x + 20, y = 90, z = 0 } tick(60)
local tspot = floors.triConsoleSpot(world.aim, h.m_FreeRotation.Yaw, { x = WEDGE_AT.x, y = WEDGE_AT.y, yaw = WEDGE_AT.yaw }, 512)
check(seenTri and near(seenTri.x, WEDGE_AT.x) and near(seenTri.y, WEDGE_AT.y) and near(seenTri.yaw, WEDGE_AT.yaw),
    'a triangle floor under the crosshair reaches the target as frame.tri (its middle and its own angle)')
check(near(brush.loc.x, tspot.x, 0.2) and near(brush.loc.y, tspot.y, 0.2) and settings.m_FreeRotateSpeed == 30,
    "the preview stands on the triangle's spot, and one Alt+wheel notch is 30 degrees")
world.aim = { x = 120, y = 90, z = 0 } tick(60)
check(settings.m_FreeRotateSpeed == 45, 'back on the square floor: 45 degrees again')

-- on a rug: looked through to the building's tile
world.aim = { x = 920, y = 880, z = 2 } tick(60)
want = expected(world.aim, h.m_FreeRotation.Yaw)
check(near(brush.loc.x, want.x, 0.2) and near(brush.loc.y, want.y, 0.2), 'on a rug: still on the building\'s grid')

-- the crosshair off a floor (on a wall): the game's preview, and the offset is the game's again; still claimed, so
-- Placement Snap keeps off it (0.10.0 let go here: Placement Snap snapped the console at a neighbour's height, and
-- that height stayed once the preview was steered again: it sank)
world.nz = 0 tick(30)
check(near(h.m_FreeTranslate.X, 0) and near(h.m_FreeTranslate.Y, 0) and settings.m_FreeRotateSpeed == 5,
    'crosshair on a wall: the game\'s preview again')
check(shared.PreviewSteeredBy == brush.addr, '... still claimed (Placement Snap keeps off it)')
world.nz = 1 tick(30)
check(shared.PreviewSteeredBy == brush.addr, 'back on a floor: steered again')

-- off the building
world.aim = { x = 5000, y = 0, z = 0 } tick(30)
check(near(h.m_FreeTranslate.X, 0) and near(h.m_FreeTranslate.Y, 0) and shared.PreviewSteeredBy == brush.addr,
    'off the grid: the game\'s preview, still claimed')

-- something else sets the Alt step back: it is set again while steering, and the game's own (5) is restored after
world.aim = { x = 400, y = 300, z = 0 } tick(30)
settings.m_FreeRotateSpeed = 5 tick(2)
check(settings.m_FreeRotateSpeed == 45, 'the Alt step is set again')

-- a 2x2 platform: its console at its cell's nearest spot too (its car is placed around it once built)
takeOut(Lift2x2)
world.aim = { x = 200, y = -150, z = 0 } tick(60)
want = expected(world.aim, h.m_FreeRotation.Yaw)
check(near(brush.loc.x, want.x, 0.2) and near(brush.loc.y, want.y, 0.2), 'a 2x2 platform: on its cell\'s console spot')
check(near(h.m_FreeTranslate.X, want.x - world.aim.x, 0.3), 'the new preview started from the game\'s own offset')
world.aim = { x = 5000, y = 0, z = 0 } tick(10)
check(near(h.m_FreeTranslate.X, 0) and near(h.m_FreeTranslate.Y, 0), 'released: exactly the game\'s 0 (nothing of the old preview taken out)')
world.aim = { x = 200, y = -150, z = 0 } tick(40)

-- on the rooftop building: the console's spot on the grid of the tile under the crosshair, not of the building's origin
takeOut(CallConsole)
world.aim = { x = 7400, y = 300, z = 0 } tick(60)
local onTiles = floors.consoleSpot(world.aim, h.m_FreeRotation.Yaw, { x = floors.snap(world.aim, ROOF, 170, 512).x,
    y = floors.snap(world.aim, ROOF, 170, 512).y, yaw = 170 }, 512, 256)
local onOrigin = floors.consoleSpot(world.aim, h.m_FreeRotation.Yaw, { x = roof.loc.x, y = roof.loc.y, yaw = 170 }, 512, 256)
check(near(brush.loc.x, onTiles.x, 0.2) and near(brush.loc.y, onTiles.y, 0.2)
    and math.abs(onTiles.x - onOrigin.x) + math.abs(onTiles.y - onOrigin.y) > 50,
    "a building whose origin is off its grid: the spot is on the tiles' grid (the tile under the crosshair)")
-- on its big floor (5 x 5 tiles, its pivot on a tile corner): still on the tiles' grid, not half a tile off
world.aim = { x = 8400, y = 200, z = 0 } tick(60)
local onRoof = floors.consoleSpot(world.aim, h.m_FreeRotation.Yaw, ROOF, 512, 256)
local onBig = floors.consoleSpot(world.aim, h.m_FreeRotation.Yaw, { x = CARTHAG.x, y = CARTHAG.y, yaw = 170 }, 512, 256)
check(near(brush.loc.x, onRoof.x, 0.2) and near(brush.loc.y, onRoof.y, 0.2)
    and math.abs(onRoof.x - onBig.x) + math.abs(onRoof.y - onBig.y) > 50,
    "on a big floor (its pivot on a tile corner): the spot on the tiles' grid, not half a tile off (the user's Carthag floor)")
world.aim = { x = 400, y = 300, z = 0 } tick(30)

-- a game Small Storage Container (the pieces' class, its own row) is not this mod's either
takeOut(SmallChest) tick(30)
check(frames() == 0 and shared.PreviewSteeredBy == 0, "a game Small Storage Container: left to the game")
-- a chest is not this mod's: let go, nothing per frame
takeOut(Chest) tick(30)
check(frames() == 0 and shared.PreviewSteeredBy == 0 and settings.m_FreeRotateSpeed == 5, 'a chest: left to the game (and Placement Snap)')
local before = h.m_FreeRotation.Yaw
tick(30)
check(h.m_FreeRotation.Yaw == before and near(h.m_FreeTranslate.X, 0), '... untouched')

-- a call console again, then put away
takeOut(CallConsole) tick(40)
check(frames() == 1 and shared.PreviewSteeredBy == brush.addr, 'steered again')
putAway() tick(5)
check(frames() == 0 and settings.m_FreeRotateSpeed == 5 and shared.PreviewSteeredBy == 0, 'put away: everything back')

check(#nullTouches == 0, 'no null object used' .. (nullTouches[1] and (':\n' .. nullTouches[1]) or ''))
check(misses == 0, 'no object lookup by path missed')
check(not logged('error'), 'no errors')
io.stdout:write(passed .. ' checks passed\n')
