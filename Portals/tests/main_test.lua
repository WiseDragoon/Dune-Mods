-- Offline test for Portals/Scripts/main.lua against a fake game: lua5.4 Portals/tests/main_test.lua (from the repository root).
-- The fake world: a floor of 512 cm tiles at z = 0 (a building piece), a chest (not a building) and a placed pillar that can be
-- put in it, a camera, the player's build handler with a preview that glides 70 % of the way to its target each frame (the game's
-- own spot is where the crosshair is, plus the handler's offset, m_FreeTranslate, as the mod left it one frame earlier: measured in
-- the user's log, 2026-12-11), and WiseCore's shared variable.
NativeSharedFolder = function() return 'shared' end -- WiseCore's shared Lua files are the repository's shared/ folder here
local passed, failed = 0, 0
local function check(cond, what) if cond then passed = passed + 1 else failed = failed + 1 print('FAIL: ' .. what) end end
local function near(a, b, d) return math.abs(a - b) <= (d or 0.5) end

-- ---- the fake engine -----------------------------------------------------------------------------------------------
local logs = {}
local realPrint = print
function print(s) logs[#logs + 1] = tostring(s):gsub('\n$', '') end
local function logged(pattern) for _, l in ipairs(logs) do if l:find(pattern, 1, true) then return l end end return nil end

local clock = 0
os.clock = function() return clock end

local shared = {}
ModRef = { SetSharedVariable = function(_, k, v) shared[k] = v end, GetSharedVariable = function(_, k) return shared[k] end }

local function object(t)
    t.IsValid = t.IsValid or function(self) return not self.gone end
    t.GetAddress = t.GetAddress or function(self) return self.address end
    return t
end
local nextAddress = 0x1000
local function addr() nextAddress = nextAddress + 0x100 return nextAddress end
local function nameOf(text) return { ToString = function() return text end } end
local function classObject(name) return object({ address = addr(), GetFName = function() return nameOf(name) end }) end

local BUILDING = classObject('BuildingBase')
local PLACEABLE = classObject('PlaceableBrush')
local KISMET_PATH = '/Script/Engine.Default__KismetSystemLibrary'

-- world actors: boxes the traces can hit. building = a building piece.
local world = {}
local function boxActor(className, building, lo, hi, row)
    local a = object({ address = addr(), box = { lo = lo, hi = hi }, building = building, className = className })
    a.GetClass = function() return classObject(className) end
    a.GetFName = function() return nameOf(className .. '_1') end
    a.IsA = function(_, cls) return cls == BUILDING and building end
    a.K2_GetActorRotation = function() return { Yaw = 0, Pitch = 0, Roll = 0 } end
    a.K2_GetActorLocation = function() return { X = (lo.x + hi.x) / 2, Y = (lo.y + hi.y) / 2, Z = lo.z } end
    a.bActorIsBeingDestroyed = false
    a.m_BuildingType = { Name = nameOf(row or '') }
    a.comp = object({ address = addr(), GetCollisionResponseToChannel = function() return 2 end })
    world[#world + 1] = a
    return a
end
local mesh = object({ address = addr(), GetBoundingBox = function() return { Min = { X = -256, Y = -256, Z = -10 }, Max = { X = 256, Y = 256, Z = 0 } } end })
local floor = boxActor('BP_DuneBuildingBase_C', true, { x = -3000, y = -3000, z = -10 }, { x = 3000, y = 3000, z = 0 })
floor.comp.StaticMesh = mesh
floor.comp.GetInstanceTransform = function(_, _, t)
    t.Translation, t.Rotation = { X = floor.tile.x, Y = floor.tile.y, Z = 0 }, { X = 0, Y = 0, Z = 0, W = 1 }
    return true
end
floor.tile = { x = 0, y = 0 }

-- a ray against an axis-aligned box: the distance and the face normal, or nil
local function rayBox(from, to, box)
    local dx, dy, dz = to.X - from.X, to.Y - from.Y, to.Z - from.Z
    local t0, t1, nrm = 0, 1, nil
    for _, ax in ipairs({ { 'X', 'x', dx, { 1, 0, 0 } }, { 'Y', 'y', dy, { 0, 1, 0 } }, { 'Z', 'z', dz, { 0, 0, 1 } } }) do
        local o, d, lo, hi = from[ax[1]], ax[3], box.lo[ax[2]], box.hi[ax[2]]
        if math.abs(d) < 1e-9 then
            if o < lo or o > hi then return nil end
        else
            local ta, tb = (lo - o) / d, (hi - o) / d
            local enter = math.min(ta, tb)
            if enter > t0 then t0 = enter nrm = { ax[4][1] * (d > 0 and -1 or 1), ax[4][2] * (d > 0 and -1 or 1), ax[4][3] * (d > 0 and -1 or 1) } end
            t1 = math.min(t1, math.max(ta, tb))
            if t0 > t1 then return nil end
        end
    end
    if not nrm then return nil end -- starts inside
    return t0, nrm
end

local seam = nil -- { x, y }: a spot on the floor where a sideways ray reads a vertical normal (the join of two tiles, the user's junction)
local kismet = object({ address = addr() })
function kismet:LineTraceSingle(_, from, to, _, _, ignore, _, hit)
    -- the gap at the corner of four tiles: a line straight down there falls through (measured in the game, 2026-12-11)
    if seam and seam.gap and math.abs(to.X - from.X) < 1e-6 and math.abs(from.X - seam.x) < 4 and math.abs(from.Y - seam.y) < 40 then return false end
    local best, bestT, bestN
    for _, a in ipairs(world) do
        local skip = false
        for _, i in ipairs(ignore or {}) do if i == a then skip = true end end
        local t, n
        if not skip then t, n = rayBox(from, to, a.box) end
        if t and (not bestT or t < bestT) then best, bestT, bestN = a, t, n end
    end
    if not best then return false end
    hit.ImpactPoint = { X = from.X + (to.X - from.X) * bestT, Y = from.Y + (to.Y - from.Y) * bestT, Z = from.Z + (to.Z - from.Z) * bestT }
    hit.ImpactNormal = { X = bestN[1], Y = bestN[2], Z = bestN[3] }
    hit.HitObjectHandle = { Actor = { Get = function() return best end } }
    hit.Component = { Get = function() return best.comp end }
    hit.Item = best == floor and 0 or -1
    local len = math.sqrt((to.X - from.X) ^ 2 + (to.Y - from.Y) ^ 2 + (to.Z - from.Z) ^ 2)
    if seam and best == floor and math.abs(to.Z - from.Z) < 0.9 * len and math.abs(hit.ImpactPoint.X - seam.x) < 8
        and math.abs(hit.ImpactPoint.Y - seam.y) < 40 then hit.ImpactNormal = { X = -1, Y = 0, Z = 0 } end
    if best == floor then -- the tile under the point
        floor.tile = { x = math.floor(hit.ImpactPoint.X / 512 + 0.5) * 512, y = math.floor(hit.ImpactPoint.Y / 512 + 0.5) * 512 }
    end
    return true
end
function kismet:BoxTraceMultiForObjects(_, from, _, half, rot, _, _, ignore, _, hits)
    -- the box's yaw: a quarter turn swaps its sides (the fake world's boxes are axis-aligned)
    if rot and math.abs(math.sin(math.rad(rot.Yaw or 0))) > 0.9 then half = { X = half.Y, Y = half.X, Z = half.Z } end
    for _, a in ipairs(world) do
        local skip = false
        for _, i in ipairs(ignore or {}) do if i == a then skip = true end end
        if not skip and a.box.lo.x < from.X + half.X and a.box.hi.x > from.X - half.X and a.box.lo.y < from.Y + half.Y
            and a.box.hi.y > from.Y - half.Y and a.box.lo.z < from.Z + half.Z and a.box.hi.z > from.Z - half.Z then
            hits[#hits + 1] = { Component = { Get = function() return a.comp end }, HitObjectHandle = { Actor = { Get = function() return a end } } }
        end
    end
    return #hits > 0
end

-- the player: a camera, a build handler, a pillar preview
local camera = { x = -700, y = -300, z = 170, pitch = 0, yaw = 0 }
local pawn = object({ address = addr() })
local cam = object({ address = addr() })
function cam:GetCameraLocation() return { X = camera.x, Y = camera.y, Z = camera.z } end
function cam:GetCameraRotation() return { Pitch = camera.pitch, Yaw = camera.yaw, Roll = 0 } end
local pc = object({ address = addr(), Pawn = pawn, PlayerCameraManager = cam })
pawn.Controller = pc
local preview = object({ address = addr(), m_BuildingType = { Name = nameOf('WC_PortalPillar') } })
preview.GetClass = function() return classObject('BP_Table_C') end
-- a pillar's components: the column mesh (scaled 1.1, 1.1, 0.753) and whatever the mod adds (the sheath)
local function pillarComponents(actor)
    actor.added = {}
    local column = object({ address = addr(), forced = 0, StaticMesh = object({ GetFName = function() return nameOf('SM_Env_Ecolab_Conan_Arch_Int_Column_Stone_Medium_02') end }) })
    column.SetForcedLodModel = function(self, n) self.forced = n self.ForcedLodModel = n self.forceCalls = (self.forceCalls or 0) + 1 end
    column.K2_GetComponentScale = function() return { X = 1.1, Y = 1.1, Z = 0.753 } end
    actor.column = column
    actor.K2_GetComponentsByClass = function(self)
        local list = { column }
        for _, c in ipairs(self.added) do list[#list + 1] = c end
        return list
    end
    actor.AddComponentByClass = function(self)
        local c = object({ address = addr(), collision = nil, shadow = nil })
        c.K2_AttachToComponent = function(me, parent) me.parent = parent end
        c.SetStaticMesh = function(me, mesh) me.StaticMesh = mesh end
        c.K2_SetRelativeLocationAndRotation = function(me, loc) me.loc = loc end
        c.SetRelativeScale3D = function(me, sc) me.scale = sc end
        c.SetCollisionEnabled = function(me, n) me.collision = n end
        c.SetCastShadow = function(me, b) me.shadow = b end
        self.added[#self.added + 1] = c
        return c
    end
end
pillarComponents(preview)
local previewMesh = preview.column
NAME_None = 'None'
local sheathMesh = object({ address = addr(), GetFName = function() return nameOf('SM_DLC_B1C2_Env_Ecolab_Col_Sheathe_01') end })
function LoadAsset(path) if path:find('Col_Sheathe_01', 1, true) then return sheathMesh end return object({ gone = true }) end
-- a placed pillar, as the scan finds it
local standing = object({ address = addr(), bActorIsBeingDestroyed = false, m_BuildingType = { Name = nameOf('WC_PortalPillar') } })
standing.GetFName = function() return nameOf('BP_BasicTable_Placeable_C_77') end
pillarComponents(standing)
local brush = object({ address = addr(), m_PlaceableBlueprint = preview, pos = { x = 0, y = 0, z = 0 }, rot = { Pitch = 0, Yaw = 0, Roll = 0 } })
brush.IsA = function(_, cls) return cls == PLACEABLE end
brush.K2_GetActorLocation = function(self) return { X = self.pos.x, Y = self.pos.y, Z = self.pos.z } end
brush.K2_GetActorRotation = function(self) return self.rot end
local handler = object({ address = addr(), m_BuildableBrush = brush, m_FreeRotation = { Pitch = 0, Yaw = 0, Roll = 0 },
    m_FreeTranslate = { X = 0, Y = 0, Z = 0 } })
handler.GetOwner = function() return pawn end
handler.GetFullName = function() return 'BuildingSystemBrushHandler /Game/Maps/Test.Test:Handler' end

local objects = { [KISMET_PATH] = kismet, ['/Script/DuneSandbox.BuildingBase'] = BUILDING, ['/Script/DuneSandbox.PlaceableBrush'] = PLACEABLE,
    ['/Game/Maps/Test.Test:Handler'] = handler, ['/Script/Engine.StaticMeshComponent'] = object({ address = addr() }) }
function StaticFindObject(path) return objects[path] or object({ gone = true }) end
local pc2 = pc
pawn.m_DuneBuildSystemComponent = { m_BrushHandler = handler, IsValid = function() return true end }
function FindFirstOf(name) if name == 'DunePlayerController' then return pc2 end return object({ gone = true }) end
local placed = {}
function FindAllOf(cls) if cls == 'BP_Table_C' then return placed end if cls == 'BP_BasicTable_Placeable_C' then return { standing } end end

-- timers: a loop runs when due; one tick is a frame (16 ms)
local loops, hooks = {}, {}
function LoopInGameThreadWithDelay(ms, fn) local l = { ms = ms, fn = fn, next = clock } loops[#loops + 1] = l return l end
function CancelDelayedAction(l) l.cancelled = true end
function RegisterHook(path, fn) hooks[path] = fn return 1, 2 end
local gateTrail = {}
local game = { worstOffset = 0 }
local frameNo = 0
local function frame()
    clock = clock + 0.016
    frameNo = frameNo + 1
    local read = { x = handler.m_FreeTranslate.X, y = handler.m_FreeTranslate.Y, z = handler.m_FreeTranslate.Z } -- what the mod reads this frame
    for _, l in ipairs(loops) do
        if not l.cancelled and clock >= l.next then
            l.next = clock + l.ms / 1000
            l.fn()
        end
    end
    -- the game: the preview glides to the aimed spot plus the handler's offset (the one read at the start of the frame), or, when
    -- game.snap says so (the user's logs show both), is on the aimed spot plus the offset as the mod left it; its yaw is the handler's.
    local from = { X = camera.x, Y = camera.y, Z = camera.z }
    local p, y = math.rad(camera.pitch), math.rad(camera.yaw)
    local to = { X = from.X + math.cos(p) * math.cos(y) * 3000, Y = from.Y + math.cos(p) * math.sin(y) * 3000, Z = from.Z + math.sin(p) * 3000 }
    local hit = {}
    local aim = game.sky == 'far' and to or nil -- (game.sky 'far': the game aims at the far end of a line that hits nothing; else the preview stays)
    if kismet:LineTraceSingle(nil, from, to, 0, false, { brush, preview }, 0, hit) then aim = hit.ImpactPoint end
    if not aim then
        -- nothing to follow
    elseif (game.snap and game.snap(frameNo)) or (game.snapOver and math.sqrt((aim.X + handler.m_FreeTranslate.X - brush.pos.x) ^ 2
            + (aim.Y + handler.m_FreeTranslate.Y - brush.pos.y) ^ 2 + (aim.Z + handler.m_FreeTranslate.Z - brush.pos.z) ^ 2) > game.snapOver) then
        brush.pos = { x = aim.X + handler.m_FreeTranslate.X, y = aim.Y + handler.m_FreeTranslate.Y, z = aim.Z + handler.m_FreeTranslate.Z }
    else
        local goal = { x = aim.X + read.x, y = aim.Y + read.y, z = aim.Z + read.z }
        brush.pos = { x = brush.pos.x + (goal.x - brush.pos.x) * 0.70, y = brush.pos.y + (goal.y - brush.pos.y) * 0.70,
            z = brush.pos.z + (goal.z - brush.pos.z) * 0.70 }
    end
    game.worstOffset = math.max(game.worstOffset, math.abs(handler.m_FreeTranslate.X), math.abs(handler.m_FreeTranslate.Y), math.abs(handler.m_FreeTranslate.Z))
    brush.rot = { Pitch = 0, Yaw = handler.m_FreeRotation.Yaw, Roll = 0 }
    gateTrail[#gateTrail + 1] = { gate = shared['WiseCore.PlacementGate.WC_PortalPillar'], pos = { x = brush.pos.x, y = brush.pos.y, z = brush.pos.z } }
end
local function frames(n) for _ = 1, n do frame() end end
-- the camera looks from where it stands at a point
local function lookAt(x, y, z)
    local dx, dy, dz = x - camera.x, y - camera.y, z - camera.z
    camera.yaw = math.deg(math.atan(dy, dx))
    camera.pitch = math.deg(math.atan(dz, math.sqrt(dx * dx + dy * dy)))
end

-- ---- start ------------------------------------------------------------------------------------------------------
dofile('Portals/Scripts/main.lua')
check(logged('[Portals] ready (') and logged('placement hook on'), 'it starts and hooks the placement event')
check(shared['WiseCore.PlacementGate.WC_PortalPillar'] == 0, 'the gate starts shut')
check(hooks['/Script/DuneSandbox.BuildingPlayerCharacterComponent:OnPlaceableSpawned'] ~= nil, 'the hook is on the game\'s placement event')

-- 1. the crosshair near a tile corner: the preview glides onto it, and only then does the gate open
lookAt(200, 220, 0)
frames(200)
check(logged('a pillar preview is out'), 'a pillar preview is found')
check(#preview.added == 1 and preview.added[1].StaticMesh == sheathMesh and preview.added[1].collision == 0 and preview.added[1].shadow == false
    and near(preview.added[1].scale.X, 0.34 / 1.1, 0.001) and near(preview.added[1].scale.Z, 0.437 / 0.753, 0.001) and near(preview.added[1].loc.Z, -80 / 0.753, 0.01) and preview.added[1].parent == previewMesh,
    'the preview gets the sheath once: attached to the column, stretched so its pattern covers a storey, no collision, no shadow')
check(#standing.added == 1 and standing.added[1].StaticMesh == sheathMesh and logged('a pillar has its sheath'), 'a placed pillar without one is given the sheath by the scan, once')
check(previewMesh.forced == 1 and logged('the preview is drawn at full detail'), 'the preview\'s mesh is forced to its most detailed step (otherwise it is a blob from a tile away)')
check(logged('spot: corner at 256.0, 256.0, 0.0'), 'the spot is the tile corner nearest the crosshair')
check(near(brush.pos.x, 256) and near(brush.pos.y, 256) and near(brush.pos.z, 0), 'the preview stands on the corner')
check(shared['WiseCore.PlacementGate.WC_PortalPillar'] == 1, 'and the gate is open')
check(shared['PreviewSteeredBy'] == brush.address, 'Placement Snap is told to leave the preview alone')
local openFar = false
for _, g in ipairs(gateTrail) do
    if g.gate == 1 and (math.abs(g.pos.x - 256) > 3 or math.abs(g.pos.y - 256) > 3 or math.abs(g.pos.z) > 3) then openFar = true end
end
check(not openFar, 'the gate was never open while the preview was away from the spot')
check(logged('gate open (arrived)'), 'the log says when the gate opened')

-- 2. the crosshair at the sky: no spot, the gate shuts and the preview is the game's again
lookAt(1000, 0, 2500)
frames(5)
check(shared['WiseCore.PlacementGate.WC_PortalPillar'] == 1, 'the crosshair slipping off for a moment: the spot is kept (the preview does not jump)')
frames(40)
check(shared['WiseCore.PlacementGate.WC_PortalPillar'] == 0, 'no floor under the crosshair: the gate is shut')
check(near(handler.m_FreeTranslate.Z, 150, 2), 'and the preview is held 1.5 m over the game\'s own spot, so the game refuses it for lack of support')
check(logged('no spot: nothing within reach'), 'the log says there is no spot, and why')

-- 3. the crosshair on the lid of a chest beside the corner: the spot is on the floor, not in mid-air
local chest = boxActor('BP_SpiceSiloContainer_C', false, { x = 100, y = 100, z = 0 }, { x = 160, y = 160, z = 95 })
lookAt(130, 130, 95)
frames(200)
check(near(brush.pos.z, 0, 1) and shared['WiseCore.PlacementGate.WC_PortalPillar'] == 1 and near(brush.pos.x, 256) and near(brush.pos.y, 256),
    'aimed at a chest lid: the preview comes down to the floor corner, the gate opens there')

-- 4. the chest stands in the corner: nothing to build, gate shut
chest.box = { lo = { x = 240, y = 240, z = 0 }, hi = { x = 300, y = 300, z = 95 } }
lookAt(270, 270, 95)
frames(40)
check(shared['WiseCore.PlacementGate.WC_PortalPillar'] == 0, 'a chest at the spot: the gate is shut')
check(logged('on BP_SpiceSiloContainer_C') or logged('blocked by BP_SpiceSiloContainer_C'), 'the log says what is in the way')
check(handler.m_FreeTranslate.Z > 100, 'a refused spot on the floor lifts the preview too')
chest.box = { lo = { x = 100, y = 100, z = 0 }, hi = { x = 160, y = 160, z = 95 } }

-- 5. a pillar stands on the corner: aiming at it puts the spot one storey above its foot
local pillar = boxActor('BP_Table_C', false, { x = 200, y = 200, z = 0 }, { x = 312, y = 312, z = 384 }, 'WC_PortalPillar')
pillar.m_bIsHologram, pillar.bHidden = false, false
pillar.GetFName = function() return nameOf('BP_Table_C_5') end
pillar.K2_GetActorLocation = function() return { X = 256, Y = 256, Z = 0 } end
placed[1] = pillar
clock = clock + 2 -- the placed pillars are listed again
lookAt(256, 200, 200) -- the side of the pillar
frames(300)
check(logged('spot: stack at 256.0, 256.0, 384.0'), 'aimed at a pillar: the spot is one storey above its foot')
check(near(brush.pos.z, 384, 1) and shared['WiseCore.PlacementGate.WC_PortalPillar'] == 1, 'the preview rises onto it and the gate opens')

-- 5b. a pillar stack of 3 aimed at the top piece from close by (a steep line of sight): the spot is over the top
local stack = {}
for i = 0, 2 do
    local q = boxActor('BP_Table_C', false, { x = 200, y = 200, z = i * 384 }, { x = 312, y = 312, z = (i + 1) * 384 }, 'WC_PortalPillar')
    q.m_bIsHologram, q.bHidden = false, false
    q.GetFName = function() return nameOf('BP_Table_C_s' .. i) end
    q.K2_GetActorLocation = function() return { X = 256, Y = 256, Z = i * 384 } end
    stack[#stack + 1] = q
end
while #placed > 0 do table.remove(placed) end
for i, a in ipairs(world) do if a == pillar then table.remove(world, i) break end end
for _, q in ipairs(stack) do placed[#placed + 1] = q end
clock = clock + 2
local oldCam = { x = camera.x, y = camera.y, z = camera.z }
camera.x, camera.y, camera.z = 256 - 260, 256, 170
lookAt(256 - 56, 256, 960) -- the side of the 3rd piece, 60 degrees up
frames(120)
check(logged('spot: stack at 256.0, 256.0, 1152.0'), 'aimed at the 3rd of 3 pillars from 2.6 m away, steeply up: the spot is one storey over the top')
camera.x, camera.y, camera.z = oldCam.x, oldCam.y, oldCam.z
for _, q in ipairs(stack) do for i, a in ipairs(world) do if a == q then table.remove(world, i) break end end end
while #placed > 0 do table.remove(placed) end
clock = clock + 2
pillar = boxActor('BP_Table_C', false, { x = 200, y = 200, z = 0 }, { x = 312, y = 312, z = 384 }, 'WC_PortalPillar')
pillar.m_bIsHologram, pillar.bHidden = false, false
pillar.GetFName = function() return nameOf('BP_Table_C_5') end
pillar.K2_GetActorLocation = function() return { X = 256, Y = 256, Z = 0 } end
placed[1] = pillar
clock = clock + 2
lookAt(256, 200, 200)
frames(120)

-- 6. a placement is logged with the gate state, and the gate shuts at once (an open gate has no overlap check)
check(shared['WiseCore.PlacementGate.WC_PortalPillar'] == 1, 'the gate is open before the click')
hooks['/Script/DuneSandbox.BuildingPlayerCharacterComponent:OnPlaceableSpawned'](nil, { get = function() return pillar end })
check(logged('built a pillar at 256.0, 256.0, 0.0') and logged('the gate was open') and logged('from its spot'), 'a built pillar is logged, with the gate open and its distance from the spot')
check(shared['WiseCore.PlacementGate.WC_PortalPillar'] == 0, 'and the gate is shut right after the build')
frames(10)
check(shared['WiseCore.PlacementGate.WC_PortalPillar'] == 1, 'it opens again once the preview has settled on the spot')

-- 6b. the crosshair on the join of two tiles, which reads as a side: the floor under it is the aim, and the spot is found
placed[1] = nil -- demolished
for i, a in ipairs(world) do if a == pillar then table.remove(world, i) break end end
chest.box = { lo = { x = 2000, y = 2000, z = 0 }, hi = { x = 2060, y = 2060, z = 95 } } -- out of the line of sight
clock = clock + 2
seam = { x = 256, y = 230, gap = true }
lookAt(256, 230, 0)
frames(60)
check(logged('(aimed at a seam)') and near(brush.pos.x, 256) and near(brush.pos.y, 256) and near(brush.pos.z, 0, 1)
    and shared['WiseCore.PlacementGate.WC_PortalPillar'] == 1, 'aimed at the gap between tiles, where the line reads as a side and straight down falls through: the corner is the spot, the preview goes there and the gate opens')
seam = nil

-- 6c. the crosshair moves to another corner and stays: the preview is on it within a few frames, without swinging past it
lookAt(-200, -220, 0)
local arrivedAt, farthest = nil, 0
for i = 1, 30 do
    frame()
    local gap = math.sqrt((brush.pos.x + 256) ^ 2 + (brush.pos.y + 256) ^ 2 + brush.pos.z ^ 2)
    if gap <= 2 and not arrivedAt then arrivedAt = i end
    if arrivedAt and gap > farthest then farthest = gap end
end
check(arrivedAt and arrivedAt <= 8, 'the preview is on the new corner within 8 frames (' .. tostring(arrivedAt) .. ')')
check(farthest <= 2, 'and stays on it (never ' .. string.format('%.1f', farthest) .. ' cm off afterwards)')
check(shared['WiseCore.PlacementGate.WC_PortalPillar'] == 1, 'the gate is open there')

-- 6d. the sky and then the ground, quickly, again and again, with a game that glides some frames and snaps others (the user's logs,
-- 2026-12-11: the offset ran away to 1e100 and the previews flew about): the offset stays small, nothing is refused, and the preview
-- ends on the spot
game.sky = 'far'
for _, mode in ipairs({ 'snap', 'mixed', 'glide', 'far-snap', 'near-snap' }) do
    game.snap = mode == 'snap' and function() return true end
        or mode == 'mixed' and function(i) return (i * 7919) % 5 < 2 end or nil
    game.snapOver = mode == 'far-snap' and 300 or mode == 'near-snap' and 40 or nil -- (snapping when the target is farther than this from the preview)
    game.worstOffset = 0
    local refusedBefore = 0
    for _, l in ipairs(logs) do if l:find('refused an offset', 1, true) then refusedBefore = refusedBefore + 1 end end
    for round = 1, 24 do
        lookAt(1000, 0, 2500)
        frames(1 + round % 4)
        lookAt(-200, -220, 0)
        frames(1 + (round * 3) % 5)
    end
    frames(40)
    local refusedNow = 0
    for _, l in ipairs(logs) do if l:find('refused an offset', 1, true) then refusedNow = refusedNow + 1 end end
    check(game.worstOffset < 5000, mode .. ' game, sky and ground in quick turns: the offset never runs away (at most ' .. string.format('%.0f', game.worstOffset) .. ' cm)')
    check(refusedNow == refusedBefore, mode .. ' game: no offset was refused')
    check(near(brush.pos.x, -256, 2) and near(brush.pos.y, -256, 2) and near(brush.pos.z, 0, 2) and shared['WiseCore.PlacementGate.WC_PortalPillar'] == 1,
        mode .. ' game: in the end the preview is on the corner and the gate is open')
end
game.snap, game.snapOver, game.sky = nil, nil, nil

-- 7. the preview goes away: the gate shuts at once and Placement Snap is let go
handler.m_BuildableBrush = nil
frames(3)
check(shared['WiseCore.PlacementGate.WC_PortalPillar'] == 0, 'no preview: the gate is shut')
check(shared['PreviewSteeredBy'] == 0, 'the claim is let go')
check(logged('the pillar preview is gone'), 'the log says so')

-- 8. an ARC preview: aiming at a pillar's side puts the arc on its top, along the grid, toward the face aimed at; its own gate opens
local pillarB = boxActor('BP_Table_C', false, { x = 1224, y = 1224, z = 0 }, { x = 1336, y = 1336, z = 384 }, 'WC_PortalPillar')
pillarB.m_bIsHologram, pillarB.bHidden = false, false
pillarB.GetFName = function() return nameOf('BP_Table_C_8') end
pillarB.K2_GetActorLocation = function() return { X = 1280, Y = 1280, Z = 0 } end
placed[#placed + 1] = pillarB
preview.m_BuildingType = { Name = nameOf('WC_PortalArc') }
preview.column.K2_GetComponentScale = function() return { X = 1.1, Y = 1.1, Z = 1.0041 } end -- WiseCore's model for the arc, on the same (reused) preview actor
handler.m_BuildableBrush = brush
clock = clock + 2
lookAt(1280, 1224, 200) -- the pillar's south face
frames(300)
check(logged('an arc preview is out'), 'an arc preview is found, and told from a pillar\'s')
check(logged('spot: arc at 1280.0, 1024.0, 384.0, yaw -90.0'), 'aimed at the pillar\'s south face: the arc lies on its top toward the south, along the tile')
check(near(brush.pos.x, 1280, 1) and near(brush.pos.y, 1024, 1) and near(brush.pos.z, 384, 1) and near(brush.rot.Yaw, -90, 0.5), 'the preview stands on the arc spot, turned along it')
check(#preview.added == 1 and near(preview.added[1].scale.Z, 0.581 / 1.0041, 0.001) and near(preview.added[1].loc.Z, -105.8 / 1.0041, 0.01),
    'the same preview actor turned arc: its sheath is set up again with the arc\'s numbers, not added twice')
check(shared['WiseCore.PlacementGate.WC_PortalArc'] == 1 and shared['WiseCore.PlacementGate.WC_PortalPillar'] == 0, 'the arc\'s gate is open and the pillar\'s is shut')
-- the pillar at the far end of the span (axis to axis) and the one it hangs on do not block it; a pillar standing in the middle of the span does
local far = boxActor('BP_Table_C', false, { x = 1224, y = 712, z = 0 }, { x = 1336, y = 824, z = 384 }, 'WC_PortalPillar')
far.m_bIsHologram, far.bHidden = false, false
far.GetFName = function() return nameOf('BP_Table_C_9') end
far.K2_GetActorLocation = function() return { X = 1280, Y = 768, Z = 0 } end
placed[#placed + 1] = far
clock = clock + 2
frames(300)
check(logged('spot: arc at 1280.0, 1024.0, 384.0') and shared['WiseCore.PlacementGate.WC_PortalArc'] == 1, 'pillars at both ends of the arc (it sits in their tops, axis to axis) do not block it')
local middle = boxActor('BP_Table_C', false, { x = 1224, y = 968, z = 0 }, { x = 1336, y = 1080, z = 384 }, 'WC_PortalPillar')
middle.m_bIsHologram, middle.bHidden = false, false
middle.GetFName = function() return nameOf('BP_Table_C_10') end
middle.K2_GetActorLocation = function() return { X = 1280, Y = 1024, Z = 0 } end
placed[#placed + 1] = middle
clock = clock + 2
frames(300)
check(shared['WiseCore.PlacementGate.WC_PortalArc'] == 0 and logged('blocked by BP_Table_C'), 'a pillar standing in the middle of the span blocks the arc')
for i = #world, 1, -1 do if world[i] == middle then table.remove(world, i) end end
for i = #placed, 1, -1 do if placed[i] == middle then table.remove(placed, i) end end
clock = clock + 2
frames(300)
lookAt(1500, 0, 2500) -- the sky
frames(60)
check(shared['WiseCore.PlacementGate.WC_PortalArc'] == 0, 'the crosshair off any pillar or arc: the arc\'s gate shuts (an arc needs something to hang on)')
handler.m_BuildableBrush = nil
frames(3)

-- 8b. alt + wheel on a pillar preview: the player's turn is counted as one step and the mod's angle is written back over it (square tile: the same yaw)
preview.m_BuildingType = { Name = nameOf('WC_PortalPillar') }
handler.m_BuildableBrush = brush
clock = clock + 2
lookAt(300, 300, 0)
frames(300)
local yawBefore = handler.m_FreeRotation.Yaw
handler.m_FreeRotation.Yaw = yawBefore + 15 -- the game's own alt + wheel click
frames(3)
check(logged('turned by the player: one step on') and logged('direction 1 of 3'), 'a turn of the free rotation (alt + wheel) is seen and counted as one step')
check(near(handler.m_FreeRotation.Yaw, yawBefore, 0.01), 'on a square tile the mod writes the tile\'s angle back: the pillar stays on the grid')
handler.m_FreeRotation.Yaw = handler.m_FreeRotation.Yaw - 15
frames(3)
check(logged('direction 0 of 3'), 'a turn the other way is one step back')
handler.m_BuildableBrush = nil
frames(3)

-- 8c. a pillar goes under the end of an arc that was built first; an arc crossing the spot (ends elsewhere) still blocks it
local function arcActor(cx, cy, yaw, name)
    local r = math.rad(yaw)
    local hx, hy = math.abs(math.cos(r)) * 256 + math.abs(math.sin(r)) * 60, math.abs(math.sin(r)) * 256 + math.abs(math.cos(r)) * 60
    local a = boxActor('BP_Table_C', false, { x = cx - hx, y = cy - hy, z = 267 }, { x = cx + hx, y = cy + hy, z = 385 }, 'WC_PortalArc')
    a.m_bIsHologram, a.bHidden = false, false
    a.GetFName = function() return nameOf(name) end
    a.K2_GetActorLocation = function() return { X = cx, Y = cy, Z = 384 } end
    a.K2_GetActorRotation = function() return { Yaw = yaw, Pitch = 0, Roll = 0 } end
    return a
end
local function dropActor(a)
    for i = #world, 1, -1 do if world[i] == a then table.remove(world, i) end end
    for i = #placed, 1, -1 do if placed[i] == a then table.remove(placed, i) end end
end
preview.m_BuildingType = { Name = nameOf('WC_PortalPillar') }
handler.m_BuildableBrush = brush
local crossing = arcActor(-256, -256, 90, 'BP_Table_C_20') -- runs north-south through the corner (-256, -256): its ends are 256 cm away
placed[#placed + 1] = crossing
clock = clock + 2
lookAt(-250, -250, 0)
frames(300)
check(shared['WiseCore.PlacementGate.WC_PortalPillar'] == 0 and logged('blocked by BP_Table_C'), 'a pillar where an arc crosses its spot is refused')
dropActor(crossing)
local hanging = arcActor(0, -256, 0, 'BP_Table_C_21') -- runs east-west with its end at the corner (-256, -256)
placed[#placed + 1] = hanging
clock = clock + 2
frames(300)
check(logged('spot: corner at -256.0, -256.0, 0.0') and shared['WiseCore.PlacementGate.WC_PortalPillar'] == 1, 'a pillar under the end of an arc built first is allowed')
dropActor(hanging)
handler.m_BuildableBrush = nil
frames(3)

-- 8d. the full-detail step is forced again when the game or WiseCore drops it (the first arc preview stayed a blob until the player changed piece)
preview.m_BuildingType = { Name = nameOf('WC_PortalPillar') }
handler.m_BuildableBrush = brush
clock = clock + 2
lookAt(300, 300, 0)
frames(60)
local before = preview.column.forceCalls
frames(100)
check(preview.column.forceCalls == before, 'a part that is at the most detailed step is not written to again')
preview.column.ForcedLodModel, preview.column.forced = 0, 0 -- the model swap dropped it
frames(30)
check(preview.column.forced == 1 and preview.column.forceCalls == before + 1, 'a part that lost the most detailed step gets it back within a quarter of a second')
handler.m_BuildableBrush = nil
frames(3)

-- 9. the console's storage: its row in the container-item table is cut down to Spice Residue, once, and left alone after
function FName(text) return { text = text } end
local allowed = { 'SpiceSand', 'SpiceResidue', 'FlourSand', 'MelangeSpice' }
local fakeSet = {}
function fakeSet:ForEach(fn) for _, n in ipairs(allowed) do fn({ get = function() return { Name = nameOf(n) } end }) end end -- a set: the element first
function fakeSet:Remove(e) for i, n in ipairs(allowed) do if n == e.Name.text then table.remove(allowed, i) return end end end
function fakeSet:Add(e) allowed[#allowed + 1] = e.Name.text end
local rows = { WC_PortalConsole = { ContainerItemStats = { AllowedItems = fakeSet } } }
local tableObject = object({ address = addr() })
function tableObject:FindRow(name) return rows[name] end
objects['/Game/Dune/Systems/Items/DT_ItemTableContainerItems.DT_ItemTableContainerItems'] = tableObject
frames(4000) -- the table appears late: the filter is looked at once a minute by then
check(#allowed == 1 and allowed[1] == 'SpiceResidue' and logged('the console storage filter: SpiceSand, SpiceResidue, FlourSand, MelangeSpice -> SpiceResidue (cut down'),
    'the console\'s filter row is cut down to Spice Residue, and the log says what was there')
local removes = 0
function fakeSet:Remove(e) removes = removes + 1 end
frames(4000)
check(removes == 0, 'a row that holds only Spice Residue is left alone')
allowed[#allowed + 1] = 'FlourSand' -- WiseCore put the copy back after the game reloaded the table
fakeSet.Remove = function(_, e) for i, n in ipairs(allowed) do if n == e.Name.text then table.remove(allowed, i) return end end end
frames(4000)
check(#allowed == 1 and allowed[1] == 'SpiceResidue', 'a row that grew back is cut down again within a minute')
allowed = { 'SpiceSand', 'FlourSand' } -- no Spice Residue at all: it is added
objects['/Game/Dune/Systems/Items/DT_ItemTableContainerItems.DT_ItemTableContainerItems'] = tableObject
frames(4000)
check(#allowed == 1 and allowed[1] == 'SpiceResidue', 'a row without Spice Residue gets it added')

print = realPrint
print(string.format('Portals main tests: %d checks passed%s', passed, failed > 0 and (', ' .. failed .. ' FAILED') or ''))
if failed > 0 then for _, l in ipairs(logs) do print('  log: ' .. l) end end
os.exit(failed == 0 and 0 or 1)
