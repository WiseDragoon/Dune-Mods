-- Offline test of DragBuild's game side against a small fake game, built from what was measured in game
-- (DragBuild/research/feasibility.md §9-§13). Run from the repository root: lua5.4 DragBuild/tests/main_test.lua
-- The fake server places a piece on an empty cell inside the claim and refuses others with the game's codes; it adds
-- pieces during ServerPerformAction, calls the hooks the way the game does, and charges 18 Plastone per foundation
-- (costEach: a fifth of that in the cost multiplier scenario).
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end

-- ---- a fake UE4SS -----------------------------------------------------------------------------------------------
local function obj(t) if t.IsValid == nil then t.IsValid = function() return true end end return t end
local function name(s) return { ToString = function() return s end, s = s } end
local function param(v) return { get = function() return v end } end
local function array(list)
    return { ForEach = function(_, fn) for n, v in ipairs(list) do fn(n, param(v)) end end, list = list }
end
local function map(t) -- a TMap: ForEach(k, v) with :get(), Find(k) with :get()/:set()
    return {
        ForEach = function(_, fn) for k, v in pairs(t) do fn(param(k), param(v)) end end,
        Find = function(_, k) return { get = function() return t[k] end, set = function(_, v) t[k] = v end } end,
        t = t,
    }
end

local hooks, loops, messages, nextAddr = {}, {}, {}, 1000
local cvars = { ['dw.UseBuildingSystemActionMaxAllowedDistanceCheck'] = 1 }
local function addr() nextAddr = nextAddr + 8 return nextAddr end
function FName(s) return name(s) end
NAME_None = name('None')
function RegisterHook(path, pre) hooks[path] = pre return 1, 2 end
function UnregisterHook(path) hooks[path] = nil end
function LoopInGameThreadWithDelay(ms, fn) loops[#loops + 1] = fn return #loops end
function CancelDelayedAction(h) loops[h] = function() end end
local printed, realPrint = {}, print
_G.print = function(s) printed[#printed + 1] = s end -- the mod's log lines, kept for checks

-- the world: a claim box, existing pieces, the player
local CLAIM = { x0 = 240000, x1 = 255000, y0 = -185000, y1 = -170000, z0 = 0, z1 = 30000 }
-- What the fake traces meet (terrain.floors; `world` is the fake UWorld): horizontal floors, each everywhere or where inside(x, y) says. The defaults are the
-- foundations' top and a hollow's ground; the claim's south-east corner is a drop (see the drag-down test).
local function inDrop(x, y) return x > 252800 and y < -183600 end
local terrain = { floors = { { z = 8995.8, inside = function(x, y) return not inDrop(x, y) end },
    { z = 8228, inside = function(x, y) return not inDrop(x, y) end } },
    boxes = {} } -- pieces' collision: { x0, x1, y0, y1, z0, z1 }; a trace starting inside one hits it at once, as in UE
local function inClaim(p) return p.X >= CLAIM.x0 and p.X <= CLAIM.x1 and p.Y >= CLAIM.y0 and p.Y <= CLAIM.y1 and p.Z >= CLAIM.z0 and p.Z <= CLAIM.z1 end
local START = { x = 247782.37, y = -176056.73, z = 8611.80 }
local pieces = {} -- { x, y, z, yaw }
local plastone = 25621
local costEach = 18 -- what the fake server charges a foundation: the table's 18 (a fifth of it in a 0.2 world)
local totem = obj({ GetAddress = function() return 77 end })

local function transformOf(p)
    local h = math.rad(p.yaw) / 2
    return { Translation = { X = p.x, Y = p.y, Z = p.z }, Rotation = { X = 0, Y = 0, Z = math.sin(h), W = math.cos(h) } }
end
local building
local comp = obj({
    GetInstanceCount = function() return #pieces end,
    GetInstanceTransform = function(_, i, t)
        local p = pieces[i + 1]
        if not p then return false end
        local tr = transformOf(p)
        t.Translation, t.Rotation = tr.Translation, tr.Rotation
        return true
    end,
    GetOwner = function() return building end,
})
-- floors built before the scenarios, in a component of their own as in the game ({ x, y, z, yaw }; flat: 2 cm over the pivot)
local floors = {}
local floorComp = obj({
    StaticMesh = obj({ GetBoundingBox = function() return { Min = { X = -262, Y = -262, Z = -30 }, Max = { X = 262, Y = 262, Z = 2 } } end }),
    GetInstanceCount = function() return #floors end,
    GetInstanceTransform = function(_, i, t)
        local tr = transformOf(floors[i + 1])
        t.Translation, t.Rotation = tr.Translation, tr.Rotation
        return true
    end,
})
building = obj({
    GetFullName = function() return 'BP_DuneBuildingBase_C /Game/Map.Map:PersistentLevel.BP_DuneBuildingBase_C_1' end,
    K2_GetActorLocation = function() return { X = 250000, Y = -180000, Z = 8000 } end,
    K2_GetActorRotation = function() return { Pitch = 0, Yaw = 170, Roll = 0 } end,
    K2_GetComponentsByClass = function() return { comp, floorComp } end,
})

local keys = {}
local camera = { at = { X = 247900, Y = -176300, Z = 9150 }, rot = { Pitch = -30, Yaw = 0, Roll = 0 } }
local cm = obj({ MovementMode = 1, bCheatFlying = false, BrakingDecelerationFlying = 0, MaxFlySpeed = 600, MaxAcceleration = 2048,
    SetMovementMode = function(self, m) self.MovementMode = m end, StopMovementImmediately = function() end })
local pawnAt = { X = 248000, Y = -176400, Z = 9000 }
local moved = { up = 0, down = 0 }
local spawned = {}
local world = obj({
    SpawnActor = function(_, cls, at, rot)
        local c = obj({ SetMobility = function() end, SetStaticMesh = function(self, m) self.mesh = m end,
            SetCastShadow = function() end, SetCollisionEnabled = function(self, v) self.coll = v end,
            SetCollisionObjectType = function() end, SetCollisionResponseToAllChannels = function(self, v) self.all = v end,
            SetCollisionResponseToChannel = function(self, ch, r) self.pawnBlock = (ch == 2 and r == 2) end,
            GetNumMaterials = function() return 2 end, SetMaterial = function(self, i, m) self.mat = m end,
            SetCustomPrimitiveDataFloat = function(self, i, v) self.cpd = v end,
            SetForceDisableNanite = function(self, v) self.noNanite = v end })
        local a = obj({ StaticMeshComponent = c, hidden = false, at = at, yaw = rot.Yaw })
        a.GetFullName = function() return 'StaticMeshActor /Game/Map.Map:PersistentLevel.StaticMeshActor_' .. a.id end
        a.K2_SetActorLocationAndRotation = function(self, p, r) self.at, self.yaw = p, r.Yaw end
        a.SetActorHiddenInGame = function(self, h) self.hidden = h end
        a.SetActorEnableCollision = function() end
        a.K2_DestroyActor = function(self) self.destroyed = true end
        a.id = #spawned + 1
        spawned[#spawned + 1] = a
        return a
    end,
})
local brush
local mesh = obj({ GetBoundingBox = function()
    local row = brush and brush.m_BuildableType.Name.s or ''
    if row:find('Wall') then return { Min = { X = -264, Y = -49, Z = -10 }, Max = { X = 264, Y = 32, Z = 385 } } end
    if row:find('Column') then return { Min = { X = -62, Y = -61, Z = 0 }, Max = { X = 62, Y = 61, Z = 384 } } end
    if row:find('Round') then return { Min = { X = -264, Y = -264, Z = 0 }, Max = { X = 289, Y = 288, Z = 385 } } end
    if row:find('Floor_Wedge') then return { Min = { X = -256, Y = -296, Z = -20 }, Max = { X = 256, Y = 148, Z = 4 } } end
    if row:find('Wedge') then return { Min = { X = -254, Y = -295, Z = -2 }, Max = { X = 255, Y = 147, Z = 386 } } end
    if row:find('Ramp') or row:find('Stair') then
        local deep = row:find('Wide') and 768 or 256
        return { Min = { X = -256, Y = -deep, Z = -65 }, Max = { X = 256, Y = deep, Z = row:find('Half') and 192 or 384 } }
    end
    if row:find('Roof_Half') then return { Min = { X = -261, Y = -261, Z = -64 }, Max = { X = 261, Y = 257, Z = 208 } } end
    return { Min = { X = -270, Y = -270, Z = -2 }, Max = { X = 270, Y = 270, Z = 386 } }
end })
local mid = obj({ Parent = obj({}) })
local brushMeshComp = obj({ StaticMesh = mesh, GetMaterial = function() return mid end })
brush = obj({ m_BuildableType = { Name = name('Atreides_Outpost_Foundation') }, m_ModuleMeshComponent = brushMeshComp,
    IsHologram = function() return true end, GetAddress = function() return 555 end,
    GetFullName = function() return 'BuildingBrush /Game/Map.Map:PersistentLevel.BuildingBrush_1' end,
    SetActorHiddenInGame = function(self, h) self.hidden = h end })
local brushMIC = obj({ name = 'MI_Building_Materialization_Brush' })
local bh = obj({ m_BuildingMode = 0, m_BuildableBrush = brush, m_SnappedToBuildable = building, m_BuildingBrushMaterial = brushMIC })
local refreshed = 0
local ghost = { works = true, frame = 0, snaps = {}, instances = {}, traceMiss = false }
local ghostComp = obj({
    GetInstanceCount = function() return #ghost.instances end,
    GetInstanceTransform = function(_, i, t)
        local g0 = ghost.instances[i + 1]
        if not g0 then return false end
        local r = math.rad(g0.yaw) / 2
        t.Translation = { X = g0.x, Y = g0.y, Z = g0.z }
        t.Rotation = { X = 0, Y = 0, Z = math.sin(r), W = math.cos(r) }
        return true
    end,
})
local gh = obj({
    ShowPlacementGhosts = function() return true end,
    TraceClosestGhost = function(_, _, from, to, radius, vis, hit)
        if not ghost.works or ghost.traceMiss then return false end
        hit.Item, hit.Component = 0, { Get = function() return ghostComp end }
        ghost.at = { x = from.X, y = from.Y }
        return true
    end,
    SnapToGhost = function(_, _, item, index, comp)
        index.AttachIndex = 3
        local at = ghost.at
        if ghost.traceMiss then -- found in the list: the instance's own pivot and yaw
            local g0 = ghost.instances[item + 1]
            at = { x = g0.x, y = g0.y, z = g0.z, yaw = g0.yaw }
        end
        ghost.snaps[#ghost.snaps + 1] = { frame = ghost.frame, x = at.x, y = at.y, z = at.z, yaw = at.yaw }
        return building
    end,
    m_GhostBuildingComponent = ghostComp,
})
local bc = obj({ m_BrushHandler = bh, m_GhostsHandler = gh,
    m_AvailableResourcesHandler = obj({ UpdateAvailableBuildingResources = function() refreshed = refreshed + 1 end }) })
local pawn = obj({ m_DuneBuildSystemComponent = bc, CharacterMovement = cm,
    CapsuleComponent = obj({ GetScaledCapsuleHalfHeight = function() return 90 end }),
    K2_GetActorLocation = function() return { X = pawnAt.X, Y = pawnAt.Y, Z = pawnAt.Z } end,
    K2_SetActorLocation = function(_, p) pawnAt.X, pawnAt.Y, pawnAt.Z = p.X, p.Y, p.Z return true end,
    AddMovementInput = function(_, d) if d.Z > 0 then moved.up = moved.up + 1 else moved.down = moved.down + 1 end end,
    GetAddress = function() return 4242 end, GetWorld = function() return world end })
local PC_PATH = '/Game/Map.Map:PersistentLevel.BP_DunePlayerController_C_1'
local sent = {}
local function answer(code)
    for _, fn in ipairs({ 'ClientListenActionResponse', 'ClientListenActionResponseUnreliable' }) do
        local h = hooks['/Script/DuneSandbox.PlayerActionSystemHandler:' .. fn]
        if h then h(param(nil), param({}), param(code)) return end
    end
end
local function addPiece(p, yaw)
    pieces[#pieces + 1] = { x = p.x, y = p.y, z = p.z, yaw = yaw }
    local h = hooks['/Script/DuneSandbox.BuildingPlayerCharacterComponent:OnBuildingPieceAdded']
    if h then h(param(bc), param(comp), param(#pieces - 1)) end
end
local function resourcesUpdate()
    local h = hooks['/Script/DuneSandbox.BuildingSystemAvailableResourcesHandler:ClientUpdateAvailableBuildingResources']
    if h then h(param(bc), param(nil), param(1), param(array({ { Name = name('Plastone') } })), param(array({ plastone }))) end
end
local handler = obj({
    ServerPerformAction = function(_, payload)
        local a = payload.m_ActionMessage
        local p = { x = a.m_LocationZeroOrigin.X, y = a.m_LocationZeroOrigin.Y, z = a.m_LocationZeroOrigin.Z }
        sent[#sent + 1] = { p = p, holo = a.m_bIsHologram, row = a.m_BuildableType.Name.s, callback = a.m_bIsRequestWithCallback,
            origin = a.m_PieceSelectionOrigin, yaw = a.m_RotationYaw, brush = a.m_BuildableBrush, target = a.m_TargetBuilding,
            ignoreRange = a.m_bIgnoreMaxAllowedDistanceSquared, frame = ghost.frame,
            rangeCheck = cvars['dw.UseBuildingSystemActionMaxAllowedDistanceCheck'] }
        if not inClaim({ X = p.x, Y = p.y, Z = p.z }) then return answer(104) end
        for _, q in ipairs(pieces) do
            if math.abs(q.x - p.x) < 50 and math.abs(q.y - p.y) < 50 and math.abs(q.z - p.z) < 50 then return answer(100) end
        end
        if plastone < costEach then return answer(116) end
        plastone = plastone - costEach
        addPiece(p, a.m_RotationYaw)
        resourcesUpdate()
    end,
})
local pc = obj({ Pawn = pawn, IsLocalController = function() return true end,
    GetFullName = function() return 'BP_DunePlayerController_C ' .. PC_PATH end,
    IsInputKeyDown = function(_, k) return keys[k.KeyName.s] == true end,
    PlayerCameraManager = obj({ GetCameraLocation = function() return camera.at end, GetCameraRotation = function() return camera.rot end }) })

local settings = obj({ m_BuildAndFillStartThresholdTimerInSeconds = 0.2, m_DefaultBuildAndFillTimeInSeconds = 0.5,
    m_BuildableBuildAndFillHoldTimes = map({ [0] = 0.875, [1] = 1.25, [2] = 2.0, [3] = 2.0 }),
    m_CanBuildHologramBrushColors = array({ { R = 0, G = 1, B = 0.45, A = 1 } }) })
local keybinds = { -- Default__KeybindSettings.Keybinds: { Name, PrimaryKey, SecondaryKey } (live 2026-12-03)
    { Name = name('KB_MKB_Ability2'), PrimaryKey = { KeyName = name('C') }, SecondaryKey = { KeyName = name('None') } },
    { Name = name('KB_MKB_AirVehicle_Ascend'), PrimaryKey = { KeyName = name('SpaceBar') }, SecondaryKey = { KeyName = name('None') } },
    { Name = name('KB_MKB_AirVehicle_Descend'), PrimaryKey = { KeyName = name('LeftControl') }, SecondaryKey = { KeyName = name('None') } },
}
local tierCosts = map({}) -- filled below: Tier2 -> { m_PlacementCosts = map{ Plastone = 18 } }
-- UE4SS hands map entries out as values with :get() (the key's struct, the value's struct).
local function costMap(t)
    return { ForEach = function(_, fn) for item, n in pairs(t) do fn(param({ Name = name(item) }), param(n)) end end }
end
tierCosts.ForEach = function(_, fn)
    fn(param({ Name = name('Tier0') }), param({ m_PlacementCosts = costMap({ Stone = 12 }) }))
    fn(param({ Name = name('Tier2') }), param({ m_PlacementCosts = costMap({ Plastone = 18 }) }))
end
local objects
local mids = {}
objects = {
    [PC_PATH] = pc,
    ['/Script/DuneSandbox.Default__KeybindSettings'] = obj({ Keybinds = array(keybinds) }),
    ['/Game/Map.Map:PersistentLevel.BuildingBrush_1'] = brush,
    [PC_PATH .. '.BuildingSystemActionHandler'] = handler,
    ['/Game/Map.Map:PersistentLevel.BP_DuneBuildingBase_C_1'] = building,
    ['/Script/DuneSandbox.BuildingSystemActionAddModule'] = obj({}),
    ['/Script/DuneSandbox.DuneInstancedBuildingComponent'] = obj({}),
    ['/Script/DuneSandbox.Default__BuildingSettings'] = settings,
    ['/Script/Engine.StaticMeshActor'] = obj({}),
    ['/Script/DuneSandbox.Default__TotemUtils'] = obj({ GetLocationLandclaimTotemImmediate = function(_, _, p)
        if inClaim(p) then return totem end return obj({ IsValid = function() return false end }) end }),
    ['/Script/DuneSandbox.Default__BaseManagementPermissionUtils'] = obj({ IsActorAllowedToAccessLandclaimImmediate = function() return true end }),
    ['/Script/Engine.Default__KismetMaterialLibrary'] = obj({ CreateDynamicMaterialInstance = function(_, _, parent)
        local m = obj({ parent = parent, colors = {} })
        m.SetVectorParameterValue = function(self, n, c) self.colors[n.s] = c end
        local path = '/Game/Map.Map:PersistentLevel.Pawn.MaterialInstanceDynamic_' .. (#mids + 1)
        m.GetFullName = function() return 'MaterialInstanceDynamic ' .. path end
        mids[#mids + 1] = m
        objects[path] = m
        return m
    end }),
    ['/Script/Engine.Default__KismetSystemLibrary'] = obj({
    GetConsoleVariableIntValue = function(_, name) return cvars[name] end,
    ExecuteConsoleCommand = function(_, _, cmd) local n, v = cmd:match('^(%S+) (%d+)$') cvars[n] = tonumber(v) end,
    LineTraceSingle = function(_, _, from, to, _, _, _, _, hit)
        for _, b in ipairs(terrain.boxes) do
            if from.X >= b[1] and from.X <= b[2] and from.Y >= b[3] and from.Y <= b[4] and from.Z >= b[5] and from.Z <= b[6] then
                hit.ImpactPoint = { X = from.X, Y = from.Y, Z = from.Z }
                return true
            end
        end
        local best -- the first floor the segment crosses (terrain.floors)
        for _, f in ipairs(terrain.floors) do
            local z = f.z
            if from.Z ~= to.Z and (from.Z - z) * (to.Z - z) <= 0 then
                local t = (from.Z - z) / (from.Z - to.Z)
                local x, y = from.X + (to.X - from.X) * t, from.Y + (to.Y - from.Y) * t
                if (not f.inside or f.inside(x, y)) and (not best or t < best.t) then best = { t = t, z = z } end
            end
        end
        if not best then return false end
        hit.ImpactPoint = { X = from.X + (to.X - from.X) * best.t, Y = from.Y + (to.Y - from.Y) * best.t, Z = best.z }
        return true
    end }),
    ['/Game/Dune/Systems/Building/Data/CDT_BuildingData.CDT_BuildingData'] = obj({ FindRow = function(_, n)
        if n == 'Atreides_Outpost_Foundation' then
            return { m_BuildableGroupType = { Name = name('Foundation') }, m_BuildableTier = { Name = name('Tier2') } }
        end
        local groups = { Atreides_Outpost_Wall_01 = 'Wall', Atreides_Outpost_Wall_Round_Corner_01 = 'Wall_Round_Corner',
            Atreides_Outpost_Wall_Round_Corner_02 = 'Wall_Round_Corner', Atreides_Outpost_Ramp = 'Ramp',
            Atreides_Outpost_Ramp_Half = 'Ramp_Half', Atreides_Outpost_Ramp_Wide = 'Ramp_Wide',
            Atreides_Outpost_Stairs = 'Stairs', Atreides_Outpost_Stairs_Half = 'Stairs_Half',
            Atreides_Outpost_Ramp_Corner = 'Ramp_Corner',
            Atreides_Outpost_Roof_Half = 'Roof_Half',
            Atreides_Outpost_Foundation_Wedge = 'Foundation_Wedge', Atreides_Outpost_Floor_Wedge = 'Floor_Wedge',
            Atreides_Outpost_Railing = 'Railing', Atreides_Outpost_Column = 'Pillar' }
        if groups[n] then
            return { m_BuildableGroupType = { Name = name(groups[n]) }, m_BuildableTier = { Name = name('Tier2') } }
        end
    end }),
    ['/Game/Dune/Systems/Building/Data/CDT_BuildableGroupData.CDT_BuildableGroupData'] = obj({ FindRow = function(_, n)
        if n == 'Foundation' or n == 'Wall' or n == 'Railing' or n == 'Pillar' or n == 'Wall_Round_Corner' or n == 'Ramp'
            or n:find('^Ramp_') or n:find('^Stairs') or n == 'Roof_Half' or n == 'Foundation_Wedge' or n == 'Floor_Wedge' then
            return { m_BuildableTierData = tierCosts }
        end
    end }),
}
for _, a in pairs({}) do end
function StaticFindObject(path)
    local o = objects[path]
    if o then return o end
    for _, a in ipairs(spawned) do if a:GetFullName():match('^%S+ (.+)$') == path and not a.destroyed then return a end end
    return obj({ IsValid = function() return false end })
end
function FindFirstOf(cls)
    if cls == 'DunePlayerController' then return pc end
    if cls == 'CommuninetComponent' then
        return obj({ ClientCommuninetMessage = function(_, _, _, _, _, _, args) messages[#messages + 1] = args[1] end })
    end
end
function FindAllOf(cls) if cls == 'BuildingBase' then return { building } end end
function StaticConstructObject()
    return obj({ m_BuildableType = { Name = name('') }, m_LocationZeroOrigin = { X = 0, Y = 0, Z = 0 } })
end

-- The game's clock, 60 frames a second: os.clock moves only between frames, as it effectively does in game.
local now = 0
os.clock = function() return now end
local function frames(n)
    for _ = 1, n or 1 do
        now, ghost.frame = now + 1 / 60, ghost.frame + 1
        for _, fn in ipairs(loops) do fn() end
    end
end
local function hold() frames(16) end
local function last(list) return list[#list] or '' end

-- ---- start ------------------------------------------------------------------------------------------------------
dofile('DragBuild/Scripts/main.lua')
check(_G.DragBuildApp and _G.DragBuildApp.on, 'started')
check(hooks['/Script/DuneSandbox.BuildingPlayerCharacterComponent:OnBuildingPieceAdded'] and
    hooks['/Script/DuneSandbox.PlayerActionSystemHandler:ClientListenActionResponse'], 'hooks registered')
frames(2)
check(settings.m_BuildAndFillStartThresholdTimerInSeconds == 0 and settings.m_DefaultBuildAndFillTimeInSeconds == 1 / 1024
    and settings.m_BuildableBuildAndFillHoldTimes.t[0] == 1 / 1024, 'one click: the timers are near zero for a hologram brush')

-- ---- a drag: press, the click builds its piece, aim 3 x 2 tiles away, release ---------------------------------
-- an older foundation inside the area: cell (1, 1), one tile along the yaw and one along yaw + 90
local gx, gy = math.cos(math.rad(170)), math.sin(math.rad(170))
pieces[1] = { x = START.x + 512 * (gx - gy), y = START.y + 512 * (gy + gx), z = START.z, yaw = 170 }
keys.LeftMouseButton = true
frames(1)
addPiece(START, 170) -- the game builds the click's piece
frames(1)
hold() -- past the 250 ms that make a press a drag
-- aim at cell (3, 2): the ray from the camera to that cell's top
local g = { ax = math.cos(math.rad(170)), ay = math.sin(math.rad(170)), bx = -math.sin(math.rad(170)), by = math.cos(math.rad(170)) }
local function aimAt(i, j)
    local target = { x = START.x + 512 * (i * g.ax + j * g.bx), y = START.y + 512 * (i * g.ay + j * g.by), z = START.z + 384 }
    local d = { x = target.x - camera.at.X, y = target.y - camera.at.Y, z = target.z - camera.at.Z }
    local len = math.sqrt(d.x ^ 2 + d.y ^ 2 + d.z ^ 2)
    camera.rot = { Pitch = math.deg(math.asin(d.z / len)), Yaw = math.deg(math.atan(d.y, d.x)), Roll = 0 }
end
local function aimFrom(st, i, j)
    local target = { x = st.x + 512 * (i * g.ax + j * g.bx), y = st.y + 512 * (i * g.ay + j * g.by), z = st.z + 384 }
    local d = { x = target.x - camera.at.X, y = target.y - camera.at.Y, z = target.z - camera.at.Z }
    local len = math.sqrt(d.x ^ 2 + d.y ^ 2 + d.z ^ 2)
    camera.rot = { Pitch = math.deg(math.asin(d.z / len)), Yaw = math.deg(math.atan(d.y, d.x)), Roll = 0 }
end
aimAt(3, 2)
frames(1)
check(brush.hidden == true, 'the game\'s own preview is hidden during the drag')
local shown = 0
for _, a in ipairs(spawned) do if not a.hidden then shown = shown + 1 end end
check(shown == 10, 'the preview shows the 4 x 3 area less the click\'s piece and the built one, the far cell (19.9 m) too: 10 (got ' .. shown .. ')')
check(spawned[1].StaticMeshComponent.noNanite == true and spawned[1].StaticMeshComponent.bDisallowNanite == true,
    'previews draw without Nanite (else translucent materials come out magenta)')
check(spawned[1].StaticMeshComponent.pawnBlock and spawned[1].StaticMeshComponent.all == 0 and spawned[1].StaticMeshComponent.coll == 3,
    'previews block the Pawn channel only (walkable)')
local mat = spawned[1].StaticMeshComponent.mat
check(mat and mat.parent == brushMIC and mat.colors.ColorWithStability.G == 1 and mat.colors.ColorWithoutStability.G == 1
    and mat.colors.ColorWithoutStability.R == 0 and spawned[1].StaticMeshComponent.cpd == 1,
    'previews wear the build material in the game\'s can-build green, both colours')
check(refreshed == 1, 'the resource amounts were asked for once at the start of the drag')
aimAt(-1, 0)
frames(1)
shown = 0
for _, a in ipairs(spawned) do if not a.hidden then shown = shown + 1 end end
check(shown == 1, 'aiming back one tile: one cell; the rest of the pool is hidden')
aimAt(3, 2)
frames(1)
-- release: the area is built over a few frames, 4 pieces a frame
keys.LeftMouseButton = false
local before = #sent
frames(1)
check(brush.hidden == false, '... and shown again on release')
check(#sent - before == 4, 'at most 4 pieces sent in a frame (sent ' .. (#sent - before) .. ')')
frames(5)
check(#sent - before == 10, 'every cell the preview showed was sent once (' .. (#sent - before) .. ')')
check(#pieces == 12, 'the fake server placed 10 more pieces (12 in all with the older one and the click\'s)')
local s = sent[#sent]
check(s.holo == false and s.row == 'Atreides_Outpost_Foundation' and s.callback == true and s.origin == 2
    and math.abs(s.yaw - 170) < 0.01 and s.brush == brush and s.target == building, 'each action carries the game\'s own fields')
check(plastone == 25621 - 10 * 18, 'charged 18 Plastone per piece the mod sent (the test adds the click\'s piece for free)')
check(last(messages):find('built 11 of 11', 1, true) and last(messages):find('1 already built', 1, true)
    and not last(messages):find('too far', 1, true),
    'the summary counts the click\'s piece and the cells left out: ' .. last(messages))
shown = 0
for _, a in ipairs(spawned) do if not a.hidden then shown = shown + 1 end end
check(shown == 0, 'no preview left once built')
local allOff = true
for _, x in ipairs(sent) do if x.rangeCheck ~= 0 then allOff = false end end
check(allOff and cvars['dw.UseBuildingSystemActionMaxAllowedDistanceCheck'] == 1,
    'the 20 m check (a console variable) is off only while the mod sends, and back on after')
local orderOk, batches = true, 0
for _, snap in ipairs(ghost.snaps) do
    local lastSent
    for _, x in ipairs(sent) do if x.frame == snap.frame then lastSent = x end end
    if lastSent then
        batches = batches + 1
        if math.abs(lastSent.p.x - snap.x) > 1 or math.abs(lastSent.p.y - snap.y) > 1 then orderOk = false end
    end
end
check(batches == 3 and orderOk, 'each frame snaps the game\'s preview onto its batch\'s first cell and sends that cell last ('
    .. batches .. ' batches)')

-- ---- released where the preview can't be snapped: wait, skip what the player builds meanwhile, then finish ---------
local OPEN = { x = START.x + 512 * 4 * g.bx, y = START.y + 512 * 4 * g.by, z = START.z }
keys.LeftMouseButton = true
frames(1)
addPiece(OPEN, 170)
frames(1)
hold()
aimFrom(OPEN, 2, 0)
frames(1)
ghost.works = false
bh.m_SnappedToBuildable = obj({ IsValid = function() return false end })
keys.LeftMouseButton = false
before = #sent
frames(3)
check(#sent == before and last(messages):find('aim at your building', 1, true), 'nothing can be snapped: the area waits')
addPiece({ x = OPEN.x + 512 * g.ax, y = OPEN.y + 512 * g.ay, z = OPEN.z }, 170) -- the player clicks the first cell
ghost.works = true
frames(2)
check(#sent - before == 1, 'once snapping works the rest is built, without the cell the player built meanwhile ('
    .. (#sent - before) .. ')')
check(last(messages):find('built 2 of 3', 1, true) and last(messages):find('1 already built', 1, true), last(messages))
bh.m_SnappedToBuildable = building

-- ---- a quick click while the snapping slides the aim a cell: the click's piece only ---------------------------
keys.LeftMouseButton = true
frames(1)
local QUICK = { x = START.x - 512 * 3 * g.bx, y = START.y - 512 * 3 * g.by, z = START.z }
addPiece(QUICK, 170)
frames(1)
do
    local target = { x = QUICK.x + 512 * g.ax, y = QUICK.y + 512 * g.ay, z = QUICK.z + 384 }
    local dq = { x = target.x - camera.at.X, y = target.y - camera.at.Y, z = target.z - camera.at.Z }
    local lq = math.sqrt(dq.x ^ 2 + dq.y ^ 2 + dq.z ^ 2)
    camera.rot = { Pitch = math.deg(math.asin(dq.z / lq)), Yaw = math.deg(math.atan(dq.y, dq.x)), Roll = 0 }
end
frames(5) -- released 7 frames (0.12 s) after the press
keys.LeftMouseButton = false
before = #sent
frames(3)
check(#sent == before, 'a click released before 250 ms builds no area, even with the aim on the next cell')
shown = 0
for _, a in ipairs(spawned) do if not a.hidden then shown = shown + 1 end end
check(shown == 0, '... and shows no preview')
pieces[#pieces] = nil -- (that click's piece is not part of the next scenarios)

-- ---- the same area again: everything is built, nothing to send -------------------------------------------------
keys.LeftMouseButton = true
frames(1)
addPiece({ x = START.x - 512 * 2 * g.bx, y = START.y - 512 * 2 * g.by, z = START.z }, 170) -- a click two tiles back
local START2 = pieces[#pieces]
frames(1)
hold() -- past the 250 ms that make a press a drag
before = #sent
aimFrom(START2, 0, 2) -- back over the start: the two cells between are (0,1) empty and (0,2) the first start
frames(1)
keys.LeftMouseButton = false
frames(3)
check(#sent - before == 1, 'cells already built are left out of the area (sent ' .. (#sent - before) .. ')')

-- ---- out of materials: the rest of the area is not paid for --------------------------------------------------------
plastone = 40 -- two foundations
resourcesUpdate() -- the menu learns the new amount, as the game's own answers do after every change
keys.LeftMouseButton = true
frames(1)
local START3 = { x = START.x - 512 * 5 * g.ax, y = START.y - 512 * 5 * g.ay, z = START.z }
-- the player stands beside this area (the build reach is 20 m)
pawnAt.X, pawnAt.Y = START3.x - 512 * 2 * g.ax + 300, START3.y - 512 * 2 * g.ay
camera.at = { X = pawnAt.X, Y = pawnAt.Y, Z = 9150 }
addPiece(START3, 170)
frames(1)
hold() -- past the 250 ms that make a press a drag
resourcesUpdate() -- the menu's answer to the drag's refresh
aimFrom(START3, -4, 0)
frames(1)
shown = 0
for _, a in ipairs(spawned) do if not a.hidden then shown = shown + 1 end end
check(shown == 2, 'the preview stops where the materials run out: 2 of 4 (got ' .. shown .. ')')
keys.LeftMouseButton = false
before = #sent
frames(3)
check(#sent - before == 2 and last(messages):find('2 not enough materials', 1, true), 'only what can be paid is built: ' .. last(messages))

-- ---- the world's cost multiplier (0.2 on the user's world since 2026-12-03): the same Plastone pays for 5 times as many
do
    objects['/Script/DuneSandbox.Default__UserServerCustomSettings'] = obj({ BuildingCostMultiplier = 0.20000000298023 })
    costEach, plastone = 4, 16 -- four foundations at a fifth of 18 (at the table's 18: none)
    resourcesUpdate()
    keys.LeftMouseButton = true
    frames(1)
    local START6 = { x = START3.x - 512 * 2 * g.bx, y = START3.y - 512 * 2 * g.by, z = START.z } -- a free row
    pawnAt.X, pawnAt.Y = START6.x - 512 * 2 * g.ax + 300, START6.y - 512 * 2 * g.ay
    camera.at = { X = pawnAt.X, Y = pawnAt.Y, Z = 9150 }
    addPiece(START6, 170)
    frames(1)
    hold()
    resourcesUpdate()
    aimFrom(START6, -4, 0)
    frames(1)
    local n = 0
    for _, a in ipairs(spawned) do if not a.hidden then n = n + 1 end end
    check(n == 4, 'at a fifth of the cost 16 Plastone pays for all 4 cells (at the table\'s cost: none) (got ' .. n .. ')')
    keys.LeftMouseButton = false
    before = #sent
    frames(8) -- a row is built a cell a frame (each waits for its neighbour)
    check(#sent - before == 4 and plastone == 0 and last(messages):find('built 5 of 5', 1, true),
        'all 4 built, 4 Plastone each: ' .. last(messages))
    -- back to the table's cost for what follows (DragBuild keeps the class default it found: change it, as a world would)
    objects['/Script/DuneSandbox.Default__UserServerCustomSettings'].BuildingCostMultiplier = 1
    costEach = 18
end

-- ---- free building (BuildingCostMultiplier 0, the user's world on 2026-12-12): no materials at all, the whole area is built
do
    objects['/Script/DuneSandbox.Default__UserServerCustomSettings'].BuildingCostMultiplier = 0
    costEach, plastone = 0, 0 -- the game charges nothing; there is no Plastone in the storage
    resourcesUpdate()
    keys.LeftMouseButton = true
    frames(1)
    local START7 = { x = START3.x - 512 * 4 * g.bx, y = START3.y - 512 * 4 * g.by, z = START.z } -- a free row
    pawnAt.X, pawnAt.Y = START7.x - 512 * 2 * g.ax + 300, START7.y - 512 * 2 * g.ay
    camera.at = { X = pawnAt.X, Y = pawnAt.Y, Z = 9150 }
    addPiece(START7, 170)
    frames(1)
    hold()
    resourcesUpdate()
    aimFrom(START7, -4, 0)
    frames(1)
    local n = 0
    for _, a in ipairs(spawned) do if not a.hidden then n = n + 1 end end
    check(n == 4, 'free building: all 4 cells are previewed with no materials (got ' .. n .. ')')
    keys.LeftMouseButton = false
    before = #sent
    frames(8)
    check(#sent - before == 4 and plastone == 0 and last(messages):find('built 5 of 5', 1, true),
        'all 4 built for nothing: ' .. last(messages))
    objects['/Script/DuneSandbox.Default__UserServerCustomSettings'].BuildingCostMultiplier = 1
    costEach = 18
end

-- ---- outside the claim -------------------------------------------------------------------------------------------
plastone = 25621
resourcesUpdate()
keys.LeftMouseButton = true
frames(1)
local START4 = { x = CLAIM.x0 + 900, y = START.y, z = START.z } -- near the claim's west edge (yaw 170 points west)
pawnAt.X, pawnAt.Y = START4.x + 600, START4.y
camera.at = { X = pawnAt.X, Y = pawnAt.Y, Z = 9150 }
addPiece(START4, 170)
frames(1)
hold() -- past the 250 ms that make a press a drag
aimFrom(START4, 4, 0)
frames(1)
keys.LeftMouseButton = false
before = #sent
frames(3)
check(#sent - before == 1 and last(messages):find('outside your claim', 1, true), 'cells outside the claim are left out: ' .. last(messages))

-- ---- a wall is not dragged (0.1) ------------------------------------------------------------------------------------
brush.m_BuildableType = { Name = name('Atreides_Outpost_Ramp_Corner') }
keys.LeftMouseButton = true
frames(1)
addPiece({ x = START.x, y = START.y, z = START.z + 384 }, 80)
frames(2)
keys.LeftMouseButton = false
before = #sent
frames(3)
check(#sent == before, 'pieces without a drag (a ramp corner) are single clicks')
brush.m_BuildableType = { Name = name('Atreides_Outpost_Foundation') }

-- ---- a click that builds nothing (red preview): no drag ----------------------------------------------------------
keys.LeftMouseButton = true
frames(1)
for _ = 1, 3 do frames(1) end
keys.LeftMouseButton = false
before = #sent
frames(2)
check(#sent == before, 'no piece from the click: no drag')

-- ---- a foundation in a hollow: the camera is below the pieces' top, so the line of sight decides -----------------
local START5 = { x = 252000, y = -182000, z = 8228 }
pawnAt.X, pawnAt.Y, pawnAt.Z = START5.x + 300, START5.y + 300, 8228 + 90
camera.at = { X = pawnAt.X, Y = pawnAt.Y, Z = 8228 + 170 } -- below the top (8228 + 384)
keys.LeftMouseButton = true
frames(1)
addPiece(START5, 170)
frames(1)
hold() -- past the 250 ms that make a press a drag
local target = { x = START5.x + 512 * 2 * g.ax, y = START5.y + 512 * 2 * g.ay, z = 8228 } -- the ground at cell (2, 0)
local dv = { x = target.x - camera.at.X, y = target.y - camera.at.Y, z = target.z - camera.at.Z }
local len = math.sqrt(dv.x ^ 2 + dv.y ^ 2 + dv.z ^ 2)
camera.rot = { Pitch = math.deg(math.asin(dv.z / len)), Yaw = math.deg(math.atan(dv.y, dv.x)), Roll = 0 }
frames(1)
shown = 0
for _, a in ipairs(spawned) do if not a.hidden then shown = shown + 1 end end
check(shown == 2, 'from below the top, the cell looked at on the ground is used: 2 previews (got ' .. shown .. ')')
keys.LeftMouseButton = false
before = #sent
frames(3)
check(#sent - before == 2, 'and both are built (' .. (#sent - before) .. ')')
camera.at = { X = 247900, Y = -176300, Z = 9150 }

-- ---- a wall drag: along the wall and up, on its own plane, built bottom-up --------------------------------------
local P2 = dofile('DragBuild/Scripts/plan.lua')
local WALL = { x = START.x + 256 * g.ax, y = START.y + 256 * g.ay, z = START.z + 384 } -- on the start foundation's edge
local wgrid = P2.wallGrid(WALL, 80, 512, 384)
pawnAt.X, pawnAt.Y, pawnAt.Z = WALL.x + 600 * wgrid.bx, WALL.y + 600 * wgrid.by, WALL.z + 90
camera.at = { X = WALL.x + 1000 * wgrid.bx, Y = WALL.y + 1000 * wgrid.by, Z = WALL.z + 170 }
brush.m_BuildableType = { Name = name('Atreides_Outpost_Wall_01') }
keys.LeftMouseButton = true
frames(1)
addPiece(WALL, 80)
frames(1)
hold()
do -- aim at cell (2, 2): two walls along, the third row up
    local target = P2.cellAt(wgrid, 2, 2)
    target.z = target.z + 192
    local dw = { x = target.x - camera.at.X, y = target.y - camera.at.Y, z = target.z - camera.at.Z }
    local lw = math.sqrt(dw.x ^ 2 + dw.y ^ 2 + dw.z ^ 2)
    camera.rot = { Pitch = math.deg(math.asin(dw.z / lw)), Yaw = math.deg(math.atan(dw.y, dw.x)), Roll = 0 }
end
frames(1)
shown = 0
for _, a in ipairs(spawned) do if not a.hidden then shown = shown + 1 end end
check(shown == 8, 'a 3 x 3 wall less the clicked one: 8 previews (got ' .. shown .. ')')
keys.LeftMouseButton = false
before = #sent
frames(6)
check(#sent - before == 8, 'all 8 walls sent (' .. (#sent - before) .. ')')
local orderOk, built = true, { ['0,0'] = true }
for k = before + 1, #sent do
    local x = sent[k]
    local wi, wj = P2.cellOf(wgrid, x.p)
    if wj > 0 and not built[wi .. ',' .. (wj - 1)] then orderOk = false end
    if x.row ~= 'Atreides_Outpost_Wall_01' or math.abs(x.yaw - 80) > 0.01 then orderOk = false end
    built[wi .. ',' .. wj] = true
end
check(orderOk, 'every wall above the first row was sent after the one under it, at the clicked wall\'s yaw')
check(last(messages):find('built 9 of 9', 1, true), last(messages))

-- ---- a railing drag: a line, whatever the height aimed at -----------------------------------------------------
brush.m_BuildableType = { Name = name('Atreides_Outpost_Railing') }
local railMesh = obj({ GetBoundingBox = function() return { Min = { X = -264, Y = -10, Z = 0 }, Max = { X = 264, Y = 10, Z = 120 } } end })
brushMeshComp.StaticMesh = railMesh
local destroyedBefore = 0
for _, a in ipairs(spawned) do if a.destroyed then destroyedBefore = destroyedBefore + 1 end end
local RAIL = { x = WALL.x - 512 * 4 * wgrid.bx, y = WALL.y - 512 * 4 * wgrid.by, z = WALL.z } -- 4 tiles behind the wall
keys.LeftMouseButton = true
frames(1)
addPiece(RAIL, 80)
frames(1)
hold()
do
    local rg = P2.wallGrid(RAIL, 80, 512, 384)
    camera.at = { X = RAIL.x + 1000 * rg.bx, Y = RAIL.y + 1000 * rg.by, Z = RAIL.z + 170 }
    local target = P2.cellAt(rg, 2, 2)
    target.z = target.z + 192
    local dr = { x = target.x - camera.at.X, y = target.y - camera.at.Y, z = target.z - camera.at.Z }
    local lr = math.sqrt(dr.x ^ 2 + dr.y ^ 2 + dr.z ^ 2)
    camera.rot = { Pitch = math.deg(math.asin(dr.z / lr)), Yaw = math.deg(math.atan(dr.y, dr.x)), Roll = 0 }
end
frames(1)
keys.LeftMouseButton = false
before = #sent
frames(4)
check(#sent - before == 2, 'a railing aimed 2 along and 2 up builds the 2 along only (' .. (#sent - before) .. ')')
local destroyedAfter, wrongMesh = 0, 0
for _, a in ipairs(spawned) do
    if a.destroyed then destroyedAfter = destroyedAfter + 1 end
    if not a.destroyed and not a.hidden and a.StaticMeshComponent.mesh ~= railMesh then wrongMesh = wrongMesh + 1 end
end
check(destroyedAfter - destroyedBefore >= 2, 'previews that showed walls were replaced for the railing (a model\'s glass would stay)')
brushMeshComp.StaticMesh = mesh
brush.m_BuildableType = { Name = name('Atreides_Outpost_Foundation') }
camera.at = { X = 247900, Y = -176300, Z = 9150 }

-- ---- dragging down: raised foundations over a 20 m drop, the aim at the air under them ----------------------------
-- 0.2.0 stayed horizontal here (the user, 2026-12-03: "everything works great with the sole exception of dragging down
-- foundations"). From above the level and from below it, the aim passing under the clicked one's row goes down.
do
    brush.m_BuildableType = { Name = name('Atreides_Outpost_Foundation') }
    terrain.floors[#terrain.floors + 1] = { z = 6000, inside = inDrop } -- the ground, 20 m below the raised ones
    local function raised(at)
        local gr = P2.grid(at, 170)
        terrain.floors[#terrain.floors + 1] = { z = at.z + 386, inside = function(x, y) -- its top, over its footprint only
            local dx, dy = x - at.x, y - at.y
            return math.abs(dx * gr.ax + dy * gr.ay) <= 270 and math.abs(dx * gr.bx + dy * gr.by) <= 270
        end }
        return gr
    end
    local function dragDown(at, cameraZ, label)
        local gr = raised(at)
        camera.at = { X = at.x + 1500 * gr.bx, Y = at.y + 1500 * gr.by, Z = cameraZ } -- 15 m in front of it
        keys.LeftMouseButton = true
        frames(1)
        addPiece(at, 170)
        frames(1)
        hold()
        local target = { x = at.x, y = at.y, z = at.z - 768 + 192 } -- the air under it, the second one down
        local dd = { x = target.x - camera.at.X, y = target.y - camera.at.Y, z = target.z - camera.at.Z }
        local ld = math.sqrt(dd.x ^ 2 + dd.y ^ 2 + dd.z ^ 2)
        camera.rot = { Pitch = math.deg(math.asin(dd.z / ld)), Yaw = math.deg(math.atan(dd.y, dd.x)), Roll = 0 }
        frames(1)
        local n = 0
        for _, a in ipairs(spawned) do if not a.hidden and not a.destroyed then n = n + 1 end end
        check(n == 2, label .. ': the 2 under it are previewed (got ' .. n .. ')')
        keys.LeftMouseButton = false
        local b0 = #sent
        frames(4)
        local ok = #sent - b0 == 2
        for k = b0 + 1, #sent do
            local x = sent[k]
            local depth = math.floor((at.z - x.p.z) / 384 + 0.5)
            if math.abs(x.p.x - at.x) > 1 or math.abs(x.p.y - at.y) > 1 or depth ~= k - b0 or math.abs(x.yaw - 170) > 0.01 then
                ok = false
            end
        end
        check(ok, label .. ': built straight down, the upper one first (' .. (#sent - b0) .. ' sent)')
    end
    dragDown({ x = 253900, y = -184300, z = 8000 }, 8000 + 386 + 300, 'from above its level')
    dragDown({ x = 254400, y = -184100, z = 8000 }, 7000, 'from below its level')
    camera.at = { X = 247900, Y = -176300, Z = 9150 }
end

-- ---- pillars: straight up, or down from a raised one, one storey (384 cm) a piece ----------------------------------
do
    brush.m_BuildableType = { Name = name('Atreides_Outpost_Column') }
    local function pillarDrag(at, storeys, label)
        camera.at = { X = at.x + 900, Y = at.y + 500, Z = at.z + 170 } -- off to one side, not along any axis
        local aim = { x = at.x + 30, y = at.y, z = at.z + storeys * 384 + 150 } -- in the last storey, beside the axis
        local dv = { x = aim.x - camera.at.X, y = aim.y - camera.at.Y, z = aim.z - camera.at.Z }
        local l = math.sqrt(dv.x ^ 2 + dv.y ^ 2 + dv.z ^ 2)
        camera.rot = { Pitch = math.deg(math.asin(dv.z / l)), Yaw = math.deg(math.atan(dv.y, dv.x)), Roll = 0 }
        keys.LeftMouseButton = true
        frames(1)
        addPiece(at, 80)
        frames(1)
        hold()
        frames(1)
        local n = 0
        for _, a in ipairs(spawned) do if not a.hidden and not a.destroyed then n = n + 1 end end
        keys.LeftMouseButton = false
        local b0 = #sent
        frames(3 + math.abs(storeys))
        local ok, k = #sent - b0 == math.abs(storeys), 0
        for m = b0 + 1, #sent do
            k = k + 1
            local x = sent[m]
            local step = storeys > 0 and k or -k
            if math.abs(x.p.x - at.x) > 1 or math.abs(x.p.y - at.y) > 1 or math.abs(x.p.z - (at.z + step * 384)) > 1
                or math.abs(x.yaw - 80) > 0.01 or x.row ~= 'Atreides_Outpost_Column' then ok = false end
        end
        check(n == math.abs(storeys) and ok, string.format('%s: %d previewed, %d built in order, straight %s', label, n,
            #sent - b0, storeys > 0 and 'up' or 'down'))
    end
    pillarDrag({ x = 250000, y = -181000, z = START.z + 386 }, 4, 'a column dragged up 4 storeys')
    pillarDrag({ x = 249000, y = -181500, z = START.z + 386 + 3 * 384 }, -3, 'a raised column dragged down 3')
    brush.m_BuildableType = { Name = name('Atreides_Outpost_Foundation') }
    camera.at = { X = 247900, Y = -176300, Z = 9150 }
end

-- ---- rounded walls stack like pillars; the trace misses their arc, so the ghost is taken from the list ----------------
do
    brush.m_BuildableType = { Name = name('Atreides_Outpost_Wall_Round_Corner_02') }
    local RW = { x = 250500, y = -182000, z = START.z + 386 }
    ghost.instances = {}
    for k = 1, 3 do -- the game's ghosts at each storey: one turned another way first (a decoy), then the right one
        ghost.instances[#ghost.instances + 1] = { x = RW.x, y = RW.y, z = RW.z + k * 384, yaw = -100 }
        ghost.instances[#ghost.instances + 1] = { x = RW.x, y = RW.y, z = RW.z + k * 384, yaw = 170 }
    end
    ghost.traceMiss = true
    local snapsBefore = #ghost.snaps
    camera.at = { X = RW.x + 900, Y = RW.y + 500, Z = RW.z + 170 }
    local aim = { x = RW.x, y = RW.y, z = RW.z + 3 * 384 + 150 }
    local dv = { x = aim.x - camera.at.X, y = aim.y - camera.at.Y, z = aim.z - camera.at.Z }
    local l = math.sqrt(dv.x ^ 2 + dv.y ^ 2 + dv.z ^ 2)
    camera.rot = { Pitch = math.deg(math.asin(dv.z / l)), Yaw = math.deg(math.atan(dv.y, dv.x)), Roll = 0 }
    keys.LeftMouseButton = true
    frames(1)
    addPiece(RW, 170)
    frames(1)
    hold()
    frames(1)
    keys.LeftMouseButton = false
    local b0 = #sent
    frames(6)
    local ok = #sent - b0 == 3
    for m = b0 + 1, #sent do
        local x = sent[m]
        if math.abs(x.p.z - (RW.z + (m - b0) * 384)) > 1 or math.abs(x.p.x - RW.x) > 1 or x.row ~= 'Atreides_Outpost_Wall_Round_Corner_02' then ok = false end
    end
    check(ok, 'a rounded wall stacks 3 storeys up (' .. (#sent - b0) .. ' sent)')
    local rightYaw = #ghost.snaps > snapsBefore
    for m = snapsBefore + 1, #ghost.snaps do if ghost.snaps[m].yaw ~= 170 then rightYaw = false end end
    check(rightYaw, 'with the trace missing its arc, each snap took the ghost at the cell turned like the clicked wall')
    ghost.traceMiss, ghost.instances = false, {}
    brush.m_BuildableType = { Name = name('Atreides_Outpost_Foundation') }
    camera.at = { X = 247900, Y = -176300, Z = 9150 }
end

-- ---- angled roofs: only sideways, along their own yaw, 512 cm a piece (live: 91 built, neighbours 512 apart) -------
do
    brush.m_BuildableType = { Name = name('Atreides_Outpost_Roof_Half') }
    local R0 = { x = 249500, y = -180500, z = START.z + 386 + 384 }
    local yaw = 260
    local ra, rb = math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
    camera.at = { X = R0.x - 700 * rb, Y = R0.y + 700 * ra, Z = R0.z + 400 } -- beside the row, above it
    local aim = { x = R0.x + 3 * 512 * ra, y = R0.y + 3 * 512 * rb, z = R0.z + 2 * 192 + 50 } -- 3 along and up a bit
    local dv = { x = aim.x - camera.at.X, y = aim.y - camera.at.Y, z = aim.z - camera.at.Z }
    local l = math.sqrt(dv.x ^ 2 + dv.y ^ 2 + dv.z ^ 2)
    camera.rot = { Pitch = math.deg(math.asin(dv.z / l)), Yaw = math.deg(math.atan(dv.y, dv.x)), Roll = 0 }
    keys.LeftMouseButton = true
    frames(1)
    addPiece(R0, yaw)
    frames(1)
    hold()
    frames(1)
    keys.LeftMouseButton = false
    local b0 = #sent
    frames(6)
    local ok = #sent - b0 == 3
    for m = b0 + 1, #sent do
        local x = sent[m]
        local k = m - b0
        if math.abs(x.p.x - (R0.x + k * 512 * ra)) > 1 or math.abs(x.p.y - (R0.y + k * 512 * rb)) > 1
            or math.abs(x.p.z - R0.z) > 1 or math.abs(((x.yaw - yaw + 180) % 360) - 180) > 0.01 then ok = false end
    end
    check(ok, 'an angled roof drags only sideways: 3 along its yaw, level, built in order (' .. (#sent - b0) .. ' sent)')
    brush.m_BuildableType = { Name = name('Atreides_Outpost_Foundation') }
    camera.at = { X = 247900, Y = -176300, Z = 9150 }
end

-- ---- walls down: a wall hanging in the air (a top corner) drags down too, top-down; one on a floor only up -------
do
    brush.m_BuildableType = { Name = name('Atreides_Outpost_Wall_01') }
    local function wallDrag(at, i, j)
        local wg2 = P2.wallGrid(at, 80, 512, 384)
        camera.at = { X = at.x + 1200 * wg2.bx, Y = at.y + 1200 * wg2.by, Z = at.z + 170 } -- in front of the wall
        local target = P2.cellAt(wg2, i, j)
        target.z = target.z + 192
        local dv = { x = target.x - camera.at.X, y = target.y - camera.at.Y, z = target.z - camera.at.Z }
        local l = math.sqrt(dv.x ^ 2 + dv.y ^ 2 + dv.z ^ 2)
        camera.rot = { Pitch = math.deg(math.asin(dv.z / l)), Yaw = math.deg(math.atan(dv.y, dv.x)), Roll = 0 }
        keys.LeftMouseButton = true
        frames(1)
        addPiece(at, 80)
        frames(1)
        hold()
        frames(1)
        local n = 0
        for _, a in ipairs(spawned) do if not a.hidden and not a.destroyed then n = n + 1 end end
        keys.LeftMouseButton = false
        local b0 = #sent
        frames(8)
        local order, built = true, { ['0,0'] = true }
        for m = b0 + 1, #sent do
            local ci, cj = P2.cellOf(wg2, sent[m].p)
            if cj < 0 and not built[ci .. ',' .. (cj + 1)] then order = false end
            built[ci .. ',' .. cj] = true
        end
        return n, #sent - b0, order
    end
    local function box(at, x, y, z0, z1) terrain.boxes[#terrain.boxes + 1] = { at.x - x, at.x + x, at.y - y, at.y + y, at.z + z0, at.z + z1 } end
    -- hanging: nothing under it (the fake's floors are far below 11000); its own collision box doesn't count (0.3.3
    -- traced from inside it and called every wall resting)
    local H = { x = 250000, y = -183500, z = 11000 }
    box(H, 60, 60, -10, 385)
    local n, sentN, order = wallDrag(H, 1, -2)
    check(n == 5 and sentN == 5 and order, string.format('a hanging wall drags down and along: %d previewed, %d built, '
        .. 'each under the one above (%s)', n, sentN, tostring(order)))
    local hanging = false
    for _, l2 in ipairs(printed) do if tostring(l2):find('up or down: hanging', 1, true) then hanging = true end end
    check(hanging, 'the log says the wall hangs')
    -- resting on a foundation (its body under the wall): a low aim stays on its row
    local F = { x = 249000, y = -183500, z = 8995.8 }
    box(F, 60, 60, -10, 385) -- the wall's own
    box(F, 256, 256, -386, 0) -- the foundation under it
    n, sentN = wallDrag(F, 1, -2)
    check(n == 1 and sentN == 1, string.format('a wall on a floor aimed below: only its row (%d previewed, %d built)', n, sentN))
    -- a wall with a wall under it: the face goes on below, so down is allowed (the empty cells beside the lower one)
    local U = { x = 249000, y = -182500, z = 11000 }
    local below = { x = U.x, y = U.y, z = U.z - 384 }
    addPiece(below, 80)
    box(below, 60, 60, -10, 385)
    box(U, 60, 60, -10, 385)
    frames(2)
    n, sentN, order = wallDrag(U, 1, -1)
    check(n == 2 and sentN == 2 and order, string.format('a wall standing on a wall drags down beside it: %d previewed, %d built', n, sentN))
    terrain.boxes = {}
    brush.m_BuildableType = { Name = name('Atreides_Outpost_Foundation') }
    camera.at = { X = 247900, Y = -176300, Z = 9150 }
end

-- ---- settings from mod.ini on disk: a changed file applies within 2 s (any menu writes it) ------------------------
do
    local f = assert(io.open('DragBuild/mod.ini'))
    local original = f:read('a')
    f:close()
    local changed = original:gsub('\nFlySpeed=15\n', '\nFlySpeed=42\n')
    assert(changed ~= original, 'test setup: FlySpeed=15 in mod.ini')
    local w = assert(io.open('DragBuild/mod.ini', 'w'))
    w:write(changed)
    w:close()
    local ok, err = pcall(function()
        frames(130)
        local seen = false
        for _, l2 in ipairs(printed) do if tostring(l2):find('42 m/s', 1, true) then seen = true end end
        check(seen, 'mod.ini changed on disk (FlySpeed 42): applied within 2 s')
    end)
    local w2 = assert(io.open('DragBuild/mod.ini', 'w'))
    w2:write(original)
    w2:close()
    if not ok then error(err, 0) end
    frames(130)
end

-- ---- a long wall: 15 along (0.1 stopped at 10) ----------------------------------------------------------------
do
    brush.m_BuildableType = { Name = name('Atreides_Outpost_Wall_01') }
    local LONG = { x = WALL.x - 512 * 8 * wgrid.bx, y = WALL.y - 512 * 8 * wgrid.by, z = WALL.z }
    local lg = P2.wallGrid(LONG, 80, 512, 384)
    local mid = P2.cellAt(lg, -7, 0)
    camera.at = { X = mid.x + 1000 * lg.bx, Y = mid.y + 1000 * lg.by, Z = mid.z + 170 }
    keys.LeftMouseButton = true
    frames(1)
    addPiece(LONG, 80)
    frames(1)
    hold()
    local target = P2.cellAt(lg, -15, 0)
    target.z = target.z + 192
    local dl = { x = target.x - camera.at.X, y = target.y - camera.at.Y, z = target.z - camera.at.Z }
    local ll = math.sqrt(dl.x ^ 2 + dl.y ^ 2 + dl.z ^ 2)
    camera.rot = { Pitch = math.deg(math.asin(dl.z / ll)), Yaw = math.deg(math.atan(dl.y, dl.x)), Roll = 0 }
    frames(1)
    keys.LeftMouseButton = false
    before = #sent
    frames(20) -- a line grows one wall a frame (each waits for its neighbour)
    check(#sent - before == 15, 'a 16-wall line: the 15 after the clicked one (' .. (#sent - before) .. ')')
end

-- ---- a 14 x 14 area: no size cap; claim checks (150 a frame) and new previews (40 a frame) spread over frames ----
do
    brush.m_BuildableType = { Name = name('Atreides_Outpost_Foundation') }
    plastone = 25621
    resourcesUpdate()
    local BIG = { x = 241500, y = -183500, z = START.z }
    local bg = P2.grid(BIG, 170)
    local middle = P2.cellAt(bg, -6.5, -6.5)
    camera.at = { X = middle.x, Y = middle.y, Z = BIG.z + 386 + 3000 }
    keys.LeftMouseButton = true
    frames(1)
    addPiece(BIG, 170)
    frames(1)
    hold()
    local corner = P2.cellAt(bg, -13, -13)
    corner.z = corner.z + 386
    local db = { x = corner.x - camera.at.X, y = corner.y - camera.at.Y, z = corner.z - camera.at.Z }
    local lb = math.sqrt(db.x ^ 2 + db.y ^ 2 + db.z ^ 2)
    camera.rot = { Pitch = math.deg(math.asin(db.z / lb)), Yaw = math.deg(math.atan(db.y, db.x)), Roll = 0 }
    local function showing()
        local n = 0
        for _, a in ipairs(spawned) do if not a.hidden and not a.destroyed then n = n + 1 end end
        return n
    end
    local n0 = #spawned
    frames(1)
    local made, first = #spawned - n0, showing()
    frames(8)
    local later = showing()
    check(made <= 40 and first < 195 and later == 195,
        string.format('a 195-piece preview fills in over frames (%d made, %d shown in the first, then %d)', made, first, later))
    keys.LeftMouseButton = false
    before = #sent
    frames(120)
    check(#sent - before == 195 and last(messages):find('built 196 of 196', 1, true), 'all of it is built: ' .. last(messages))
    camera.at = { X = 247900, Y = -176300, Z = 9150 }
end

-- ---- a foundation stack: aiming at the air above the level drags on the vertical plane facing the player ----------
do
    brush.m_BuildableType = { Name = name('Atreides_Outpost_Foundation') }
    local S6 = { x = 250500, y = -183000, z = START.z }
    pawnAt.X, pawnAt.Y, pawnAt.Z = S6.x + 900 * g.ax, S6.y + 900 * g.ay, S6.z + 386 + 90
    camera.at = { X = S6.x + 1000 * g.ax, Y = S6.y + 1000 * g.ay, Z = S6.z + 386 + 170 }
    keys.LeftMouseButton = true
    frames(1)
    addPiece(S6, 170)
    frames(1)
    hold()
    local target = { x = S6.x + 512 * g.bx, y = S6.y + 512 * g.by, z = S6.z + 2 * 384 + 192 } -- one along, the third row
    local ds = { x = target.x - camera.at.X, y = target.y - camera.at.Y, z = target.z - camera.at.Z }
    local ls = math.sqrt(ds.x ^ 2 + ds.y ^ 2 + ds.z ^ 2)
    camera.rot = { Pitch = math.deg(math.asin(ds.z / ls)), Yaw = math.deg(math.atan(ds.y, ds.x)), Roll = 0 }
    frames(1)
    shown = 0
    for _, a in ipairs(spawned) do if not a.hidden and not a.destroyed then shown = shown + 1 end end
    check(shown == 5, 'aiming at the air: a 2 x 3 stack of foundations less the clicked one, 5 previews (got ' .. shown .. ')')
    keys.LeftMouseButton = false
    before = #sent
    frames(5)
    check(#sent - before == 5, 'the stack is built (' .. (#sent - before) .. ')')
    local sg = P2.wallGrid(S6, 170 + 90, 512, 384)
    local ok, done = true, { ['0,0'] = true }
    for k = before + 1, #sent do
        local si, sj = P2.cellOf(sg, sent[k].p)
        if sj > 0 and not done[si .. ',' .. (sj - 1)] then ok = false end
        if math.abs(sent[k].yaw - 170) > 0.01 then ok = false end
        done[si .. ',' .. sj] = true
    end
    check(ok, 'bottom-up, each at the foundation\'s own yaw (170), on the plane along its other axis')
    camera.at = { X = 247900, Y = -176300, Z = 9150 }
end

-- ---- flying ------------------------------------------------------------------------------------------------------
pawnAt.X, pawnAt.Y, pawnAt.Z = 248000, -176400, 9000
keys.F7 = true
frames(1)
keys.F7 = false
frames(1)
check(cm.MovementMode == 5 and cm.bCheatFlying == true, 'F7 inside the claim: flying')
check(cm.MaxFlySpeed == 1500 and cm.MaxAcceleration == 6000 and cm.BrakingDecelerationFlying == 6000,
    'flying is faster than the game\'s 6 m/s, with quick starts and stops')
keys.LeftShift = true
frames(1)
check(cm.MaxFlySpeed == 3000, 'Left Shift: faster still')
keys.LeftShift = false
frames(1)
check(cm.MaxFlySpeed == 1500, 'Shift released: back to the flying speed')
keys.SpaceBar = true
frames(3)
keys.SpaceBar = false
check(moved.up == 3, 'Space rises while held')
check(last(messages):find('Hold Space to rise, Left Ctrl to sink, Left Shift for speed; F7 to land', 1, true), last(messages))
-- the game's Controls: Ascend moved to E (and a second key, Q); read again within a second while flying
keybinds[2].PrimaryKey = { KeyName = name('E') }
keybinds[2].SecondaryKey = { KeyName = name('Q') }
frames(70)
moved.up = 0
keys.SpaceBar = true
frames(2)
keys.SpaceBar = false
keys.E = true
frames(2)
keys.E = false
keys.Q = true
frames(1)
keys.Q = false
check(moved.up == 3, 'rising follows the game\'s Ascend binding: E and Q rise, Space no longer (' .. moved.up .. ')')
keybinds[2].PrimaryKey = { KeyName = name('SpaceBar') }
keybinds[2].SecondaryKey = { KeyName = name('None') }
frames(70)
-- settings: the speeds apply at once, and the fast key is the one set
_G.DragBuildApp.applySettings({ FlySpeed = '20', FastFlySpeed = '50', FastKey = 'LeftAlt' })
frames(1)
check(cm.MaxFlySpeed == 2000 and cm.MaxAcceleration == 8000, 'the flying speed setting applies at once (20 m/s)')
keys.LeftShift = true
frames(1)
check(cm.MaxFlySpeed == 2000, 'Left Shift is no longer the fast key')
keys.LeftShift = false
keys.LeftAlt = true
frames(1)
check(cm.MaxFlySpeed == 5000, 'the fast key set (Left Alt): 50 m/s')
keys.LeftAlt = false
_G.DragBuildApp.applySettings({})
frames(1)
pawnAt.Z = 9500
frames(1)
pawnAt.X = CLAIM.x1 + 500 -- flew out over the edge
frames(1)
check(pawnAt.X == 248000 and pawnAt.Z == 9500, 'out of the claim: put back where it was last inside')
keys.F7 = true
frames(1)
keys.F7 = false
frames(1)
check(cm.MovementMode == 5 and moved.down > 0, 'F7 again: brought down first (the ground is far below)')
pawnAt.Z = 8995.8 + 90 + 30 -- feet 30 cm over the ground
frames(1)
check(cm.MovementMode == 3 and cm.bCheatFlying == false and cm.BrakingDecelerationFlying == 0 and cm.MaxFlySpeed == 600
    and cm.MaxAcceleration == 2048, 'landed: falling, the game\'s speed, acceleration and braking back')
pawnAt.X = CLAIM.x1 + 2000
keys.F7 = true
frames(1)
keys.F7 = false
frames(1)
check(cm.MovementMode == 3 and last(messages):find('only fly inside', 1, true), 'no flying outside a claim')
pawnAt.X = 248000
_G.DragBuildApp.applySettings({ FlyKey = 'F9' })
keys.F7 = true
frames(1)
keys.F7 = false
frames(1)
check(cm.MovementMode == 3, 'F7 does nothing once the fly key is F9')
keys.F9 = true
frames(1)
keys.F9 = false
frames(1)
check(cm.MovementMode == 5 and last(messages):find('F9 to land', 1, true), 'F9 flies: ' .. last(messages))
keys.F9 = true
frames(1)
keys.F9 = false
pawnAt.Z = 8995.8 + 90 + 30
frames(2)
check(cm.MovementMode == 3, 'and F9 lands')
_G.DragBuildApp.applySettings({})

-- ---- settings for building -------------------------------------------------------------------------------------
_G.DragBuildApp.applySettings({ OneClick = 'false' })
frames(1)
check(settings.m_BuildAndFillStartThresholdTimerInSeconds == 0.2 and settings.m_DefaultBuildAndFillTimeInSeconds == 0.5
    and settings.m_BuildableBuildAndFillHoldTimes.t[0] == 0.875, 'one click off: the game\'s hold to build is back at once')
_G.DragBuildApp.applySettings({ OneClick = 'true' })
frames(1)
check(settings.m_DefaultBuildAndFillTimeInSeconds < 0.01 and settings.m_BuildableBuildAndFillHoldTimes.t[0] < 0.01,
    'one click on again: the next frame')
do
    local function tryDrag(at, holdFrames)
        keys.LeftMouseButton = true
        frames(1)
        addPiece(at, 170)
        frames(holdFrames)
        local n = 0
        for _, a in ipairs(spawned) do if not a.hidden and not a.destroyed then n = n + 1 end end
        keys.LeftMouseButton = false
        local b0 = #sent
        frames(6)
        return n, #sent - b0
    end
    camera.at = { X = 247900, Y = -176300, Z = 9150 }
    local AT = { x = START.x + 512 * 8 * g.bx, y = START.y + 512 * 8 * g.by, z = START.z }
    local function aimTwoAlong()
        camera.at = { X = AT.x - 600 * g.ax, Y = AT.y - 600 * g.ay, Z = AT.z + 386 + 400 } -- just behind the start
        local target = { x = AT.x + 1024 * g.ax, y = AT.y + 1024 * g.ay, z = AT.z + 384 }
        local dv = { x = target.x - camera.at.X, y = target.y - camera.at.Y, z = target.z - camera.at.Z }
        local l = math.sqrt(dv.x ^ 2 + dv.y ^ 2 + dv.z ^ 2)
        camera.rot = { Pitch = math.deg(math.asin(dv.z / l)), Yaw = math.deg(math.atan(dv.y, dv.x)), Roll = 0 }
    end
    aimTwoAlong()
    _G.DragBuildApp.applySettings({ Dragging = 'false' })
    local shownN, sentN = tryDrag(AT, 30)
    check(shownN == 0 and sentN == 0, 'dragging off: a held click builds just its piece')
    _G.DragBuildApp.applySettings({})
    AT = { x = AT.x + 512 * 3 * g.bx, y = AT.y + 512 * 3 * g.by, z = AT.z }
    aimTwoAlong()
    shownN, sentN = tryDrag(AT, 30)
    check(shownN == 2 and sentN == 2, 'the same with dragging on: 2 more (' .. shownN .. ' shown, ' .. sentN .. ' sent)')
    _G.DragBuildApp.applySettings({ DragHoldMs = '600' })
    AT = { x = AT.x + 512 * 3 * g.bx, y = AT.y + 512 * 3 * g.by, z = AT.z }
    aimTwoAlong()
    shownN, sentN = tryDrag(AT, 30) -- half a second: not long enough
    check(shownN == 0 and sentN == 0, 'a 600 ms hold time: half a second is still a click')
    AT = { x = AT.x + 512 * 3 * g.bx, y = AT.y + 512 * 3 * g.by, z = AT.z }
    aimTwoAlong()
    shownN, sentN = tryDrag(AT, 40) -- two thirds of a second
    check(shownN == 2 and sentN == 2, 'and 0.67 s is a drag (' .. shownN .. ' shown, ' .. sentN .. ' sent)')
    _G.DragBuildApp.applySettings({})
end
-- vertical foundation drags off: aiming at the air keeps a foundation drag on its level
do
    _G.DragBuildApp.applySettings({ VerticalFoundations = 'false' })
    local S9 = { x = 249500, y = -183000, z = START.z }
    camera.at = { X = S9.x + 1000 * g.ax, Y = S9.y + 1000 * g.ay, Z = S9.z + 386 + 170 }
    local target = { x = S9.x + 512 * g.bx, y = S9.y + 512 * g.by, z = S9.z + 2 * 384 + 192 } -- the air above it
    local dv = { x = target.x - camera.at.X, y = target.y - camera.at.Y, z = target.z - camera.at.Z }
    local l = math.sqrt(dv.x ^ 2 + dv.y ^ 2 + dv.z ^ 2)
    camera.rot = { Pitch = math.deg(math.asin(dv.z / l)), Yaw = math.deg(math.atan(dv.y, dv.x)), Roll = 0 }
    keys.LeftMouseButton = true
    frames(1)
    addPiece(S9, 170)
    frames(1)
    hold()
    frames(2)
    local n = 0
    for _, a in ipairs(spawned) do if not a.hidden and not a.destroyed then n = n + 1 end end
    check(n == 0, 'vertical foundation drags off: aiming at the air builds no stack (' .. n .. ' previews)')
    keys.LeftMouseButton = false
    frames(3)
    _G.DragBuildApp.applySettings({})
    camera.at = { X = 247900, Y = -176300, Z = 9150 }
end

-- ---- stairs and ramps: sideways, and along their slope a step lower or higher, on floors that share their pivot ------------
do
    local yaw = 80
    local ra, rb = math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
    local row0 = { x = 247000, y = -181000, z = START.z + 386 }
    for k = -4, 4 do floors[#floors + 1] = { x = row0.x + k * 512 * ra, y = row0.y + k * 512 * rb, z = row0.z, yaw = yaw } end
    for _, row in ipairs({ 'Stairs', 'Stairs_Half', 'Ramp', 'Ramp_Half', 'Ramp_Wide' }) do
        local depth, rise = row:find('Wide') and 1536 or 512, row:find('Half') and 192 or 384
        local function spot(i, j) -- i to the side, j forward: down
            return { x = row0.x + i * 512 * ra - j * depth * rb, y = row0.y + i * 512 * rb + j * depth * ra, z = row0.z - j * rise, yaw = yaw }
        end
        for _, c in ipairs({ { 4, 0, 'one side' }, { -4, 0, 'the other side' }, { 0, 3, 'forward' }, { 0, -3, 'back' },
            { 2, 2, 'forward and aside' }, { -1, -2, 'back and aside' } }) do
            for k = #pieces, 1, -1 do pieces[k] = nil end
            plastone = 25621
            resourcesUpdate()
            brush.m_BuildableType = { Name = name('Atreides_Outpost_' .. row) }
            local iBuilt = c[2] == 0 and (c[1] > 0 and 3 or -3) or nil
            if iBuilt then pieces[1] = spot(iBuilt, 0) end -- one stands there already: that one is left out
            camera.at = { X = row0.x - 700 * rb, Y = row0.y + 700 * ra, Z = row0.z + 2000 } -- in front of the row, above it
            local aim = spot(c[1], c[2])
            local dv = { x = aim.x - camera.at.X, y = aim.y - camera.at.Y, z = aim.z + rise / 2 - camera.at.Z } -- on its steps
            local l = math.sqrt(dv.x ^ 2 + dv.y ^ 2 + dv.z ^ 2)
            camera.rot = { Pitch = math.deg(math.asin(dv.z / l)), Yaw = math.deg(math.atan(dv.y, dv.x)), Roll = 0 }
            keys.LeftMouseButton = true
            frames(1)
            addPiece(row0, yaw)
            frames(1)
            hold()
            frames(1)
            keys.LeftMouseButton = false
            local b0 = #sent
            frames(8)
            local got, want, joined, stands = {}, {}, true, { ['0,0'] = true }
            for i = math.min(0, c[1]), math.max(0, c[1]) do
                for j = math.min(0, c[2]), math.max(0, c[2]) do
                    if (i ~= 0 or j ~= 0) and not (iBuilt == i and j == 0) then want[#want + 1] = i .. ',' .. j end
                end
            end
            if iBuilt then stands[iBuilt .. ',0'] = true end
            for m = b0 + 1, #sent do
                local x = sent[m]
                for i = -5, 5 do
                    for j = -5, 5 do
                        local at = spot(i, j)
                        if math.abs(x.p.x - at.x) < 1 and math.abs(x.p.y - at.y) < 1 and math.abs(x.p.z - at.z) < 1
                            and math.abs(x.yaw - yaw) < 0.01 and x.row == 'Atreides_Outpost_' .. row then
                            got[#got + 1] = i .. ',' .. j
                            joined = joined and (stands[(i + 1) .. ',' .. j] or stands[(i - 1) .. ',' .. j]
                                or stands[i .. ',' .. (j + 1)] or stands[i .. ',' .. (j - 1)])
                            stands[i .. ',' .. j] = true
                        end
                    end
                end
            end
            table.sort(got)
            table.sort(want)
            check(#sent - b0 == #want and table.concat(got, ' ') == table.concat(want, ' ') and joined
                and (last(messages):find('1 already built', 1, true) ~= nil) == (iBuilt ~= nil),
                row .. ' dragged ' .. c[3] .. ': the pieces on its slope, each beside one that stands (' .. table.concat(got, ' ') .. ' of '
                .. (#sent - b0) .. ' sent, want ' .. table.concat(want, ' ') .. '; ' .. last(messages) .. ')')
        end
    end
    -- floors still count for a floor drag: none is laid twice
    for k = #pieces, 1, -1 do pieces[k] = nil end
    local G2 = dofile('DragBuild/Scripts/game.lua')
    local taken = G2.occupied(P2.grid(row0, yaw), 10, P2)
    check(taken['0,0'] and taken['4,0'] and taken['-4,0'] and not taken['5,0'], 'for floors and foundations the built floors do count')
    check(next(G2.occupied(P2.slopeGrid(row0, yaw, 512, 512, 384), 10, P2, true)) == nil, 'and for stairs and ramps they don\'t')
    for k = #floors, 1, -1 do floors[k] = nil end
    brush.m_BuildableType = { Name = name('Atreides_Outpost_Foundation') }
    camera.at = { X = 247900, Y = -176300, Z = 9150 }
end

-- ---- triangles: dragging from one corner of the user's own area to the other builds it, piece for piece ---------------
do
    local field = dofile('DragBuild/tests/fixtures/triangles.lua').field
    local function turnOff(a, b) return math.abs((a - b + 180) % 360 - 180) end
    local function lookAt(from, target)
        camera.at = { X = from.x, Y = from.y, Z = from.z }
        local dv = { x = target.x - from.x, y = target.y - from.y, z = target.z - from.z }
        local l = math.sqrt(dv.x ^ 2 + dv.y ^ 2 + dv.z ^ 2)
        camera.rot = { Pitch = math.deg(math.asin(dv.z / l)), Yaw = math.deg(math.atan(dv.y, dv.x)), Roll = 0 }
    end
    local function press(at)
        keys.LeftMouseButton = true
        frames(1)
        addPiece(at, at.yaw)
        frames(1)
        hold()
        frames(4)
    end
    local function release(n)
        keys.LeftMouseButton = false
        local b0 = #sent
        frames(n)
        return b0
    end
    local function previews()
        local list = {}
        for _, a in ipairs(spawned) do if not a.hidden and not a.destroyed then list[#list + 1] = a end end
        return list
    end
    local function sameAs(list, wanted, at) -- each of list is one of wanted, by place and turn, and none is missing
        local n = 0
        for _, a in ipairs(list) do
            local x, y, yaw = at(a)
            for _, q in ipairs(wanted) do
                if math.abs(q.x - x) < 0.1 and math.abs(q.y - y) < 0.1 and turnOff(q.yaw, yaw) < 0.1 then n = n + 1 end
            end
        end
        return #list == #wanted and n == #wanted
    end
    -- the field, moved into the fake claim, with nothing else built
    local DX, DY = 247000 - 129000, -178000 - 60500
    local function moved(z)
        local list = {}
        for _, q in ipairs(field) do list[#list + 1] = { x = q[1] + DX, y = q[2] + DY, z = z, yaw = q[4] } end
        return list
    end
    local function corners(list) -- a corner of the 4 rows of 9 (all the others to one side of it, both ways) and the one opposite
        for _, s in ipairs(list) do
            local tg = P2.triGrid(s, s.yaw, P2.triAlong(s.yaw, 170))
            local i0, i1, j0, j1 = 0, 0, 0, 0
            for _, q in ipairs(list) do
                local i, j = P2.cellOf(tg, q)
                i0, i1, j0, j1 = math.min(i0, i), math.max(i1, i), math.min(j0, j), math.max(j1, j)
            end
            if (i0 == 0 or i1 == 0) and (j0 == 0 or j1 == 0) then return s, P2.cellAt(tg, i0 + i1, j0 + j1), tg end
        end
    end
    plastone = 25621
    resourcesUpdate()
    for _, case in ipairs({ { row = 'Atreides_Outpost_Foundation_Wedge', top = 386 }, { row = 'Atreides_Outpost_Floor_Wedge', top = 4 } }) do
        for k = #pieces, 1, -1 do pieces[k] = nil end
        brush.m_BuildableType = { Name = name(case.row) }
        local list = moved(START.z)
        local from, to, tg = corners(list)
        local rest = {}
        for _, q in ipairs(list) do if q ~= from then rest[#rest + 1] = q end end
        lookAt({ x = from.x, y = from.y, z = START.z + case.top + 900 }, { x = to.x, y = to.y, z = START.z + case.top })
        press(from)
        check(sameAs(previews(), rest, function(a) return a.at.X, a.at.Y, a.yaw end),
            case.row .. ': the preview is the user\'s area, each triangle turned as the user turned it (' .. #previews() .. ' of 35)')
        local b0 = release(30)
        local new = {}
        for k = b0 + 1, #sent do new[#new + 1] = sent[k] end
        check(sameAs(new, rest, function(x) return x.p.x, x.p.y, x.yaw end) and new[1].row == case.row,
            case.row .. ': and exactly that is built (' .. #new .. ' of 35)')
        local joined, have = true, { ['0,0'] = true }
        for _, x in ipairs(new) do
            local i, j = P2.cellOf(tg, x.p)
            local ok = false
            for _, n in ipairs(P2.neighbours(tg, i, j)) do ok = ok or have[n[1] .. ',' .. n[2]] end
            joined, have[i .. ',' .. j] = joined and ok, true
        end
        check(joined, case.row .. ': each shares an edge with one built before it')
        check(last(messages):find('built 36 of 36', 1, true), last(messages))
    end
    -- the same drag beside what stands there: the built ones are left out
    for k = #pieces, 1, -1 do pieces[k] = nil end
    brush.m_BuildableType = { Name = name('Atreides_Outpost_Foundation_Wedge') }
    local list = moved(START.z)
    local from, to = corners(list)
    for k, q in ipairs(list) do if q ~= from and k % 5 == 0 then pieces[#pieces + 1] = { x = q.x, y = q.y, z = q.z, yaw = q.yaw + 120 } end end
    local standing = #pieces
    lookAt({ x = from.x, y = from.y, z = START.z + 1286 }, { x = to.x, y = to.y, z = START.z + 386 })
    press(from)
    check(#previews() == 35 - standing, 'triangles already built are left out, however they are turned (' .. #previews() .. ' previews, '
        .. standing .. ' built)')
    release(30)
    -- up: aimed at the air above, a wall of triangles facing the player, each turned as the one under it
    for k = #pieces, 1, -1 do pieces[k] = nil end
    local S = { x = 247000, y = -178000, z = START.z, yaw = 20 }
    local eye = { x = S.x + 1500 * math.cos(math.rad(-70)), y = S.y + 1500 * math.sin(math.rad(-70)), z = S.z + 386 + 170 } -- over the fake world's floor
    local look = { x = S.x - eye.x, y = S.y - eye.y }
    local wall = P2.triGrid(S, S.yaw, P2.triAcross(S.yaw, { x = look.x / 1500, y = look.y / 1500 }), 384)
    local top = P2.cellAt(wall, 2, 2)
    lookAt(eye, { x = S.x + 512 * wall.ax, y = S.y + 512 * wall.ay, z = top.z + 192 })
    press(S)
    check(#previews() == 8, 'aimed two triangles along and two storeys up: 3 x 3 less the clicked one (' .. #previews() .. ')')
    local b0 = release(12)
    local ok, have = #sent - b0 == 8, { ['0,0'] = true }
    for k = b0 + 1, #sent do
        local x = sent[k]
        local i, j = P2.cellOf(wall, x.p)
        local c = P2.cellAt(wall, i, j)
        if math.abs(c.x - x.p.x) > 0.1 or math.abs(c.y - x.p.y) > 0.1 or math.abs(c.z - x.p.z) > 0.1 or turnOff(c.yaw, x.yaw) > 0.1
            or (j > 0 and not have[i .. ',' .. (j - 1)]) then ok = false end
        have[i .. ',' .. j] = true
    end
    check(ok, 'and built bottom-up, each triangle straight over the one under it (' .. (#sent - b0) .. ' sent)')
    brush.m_BuildableType = { Name = name('Atreides_Outpost_Foundation') }
    camera.at = { X = 247900, Y = -176300, Z = 9150 }
end

check(_G.DragBuildApp.busy() == false, 'nothing going on: a reload may stop it')

-- ---- stopping --------------------------------------------------------------------------------------------------------
_G.DragBuildApp.stop()
check(settings.m_BuildAndFillStartThresholdTimerInSeconds == 0.2 and settings.m_DefaultBuildAndFillTimeInSeconds == 0.5
    and settings.m_BuildableBuildAndFillHoldTimes.t[0] == 0.875, 'stopping puts the game\'s timers back')
check(next(hooks) == nil, 'stopping removes every hook')
local alive = 0
for _, a in ipairs(spawned) do if not a.destroyed then alive = alive + 1 end end
check(alive == 0, 'stopping removes the previews')

for _, l in ipairs(printed) do if tostring(l):find('error') then error('the mod logged an error: ' .. l) end end
realPrint(passed .. ' checks passed')
