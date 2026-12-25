-- Offline test of Scripts/main.lua + game.lua + prompts.lua + styles.lua against a fake UE4SS and a fake world, built
-- from numbers measured in the game (2026-11-26/27): the Observer tower (building at 121929.76, 55044.95, yaw 180,
-- floors every 768 cm), the tiles' walk surfaces, and the interaction system (per-look objects polled by
-- CanActivateInteraction, OnCompleteInteraction on use). Run from the repository root: lua5.4 Elevator/tests/main_test.lua
-- (the window that asks for the tiles is tested by tools/window_test.lua: here DF.window, below, keeps what it was asked to show)
NativeSharedFolder = function() return 'shared' end -- WiseCore's shared Lua files (native.lua, settings_upgrade.lua, mod_settings_link.lua) are the repository's shared/ folder here
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end
local function near(a, b, tol) return math.abs(a - b) < (tol or 0.01) end

-- ---- files: the mod's tiles.txt (and, later, its mod.ini) go to temporary files ----------------------------------
local realOpen, redirect = io.open, {}
io.open = function(path, mode) return realOpen(redirect[path] or path, mode) end
local function readFile(path) local f = realOpen(path, 'r') local s = f:read('a') f:close() return s end
local function writeFile(path, s) local f = realOpen(path, 'w') f:write(s) f:close() end
local tilesFile = os.tmpname()
redirect['Elevator/tiles.txt'] = tilesFile
local parkedFile = os.tmpname() -- where each car last stopped: empty at first
redirect['Elevator/parked.txt'] = parkedFile
redirect['Elevator/shapes.txt'] = os.tmpname() -- the variable cars' kept shapes: empty at first (a field, not a local: the chunk is at Lua's limit of 200 locals)
local DF = { file = os.tmpname(), doors = {}, events = {}, hops = {}, noHelper = false, WIDE = 'BP_Atreides_DoorWide_C' } -- the fake doors (below); file: doors.txt
redirect['Elevator/doors.txt'] = DF.file
DF.window = { start = function() return true end, open = function(o) if DF.refused then return nil, DF.refused end DF.asked = o return true end }
DF.dofile = dofile
dofile = function(path) if path == 'shared/window.lua' then return DF.window end return DF.dofile(path) end
-- the run's mod.ini: the real one with the railings off (they spawn actors of their own; the tests of the cars' tiles count spawned ones),
-- turned on for their own section (DF.rails)
DF.iniOff = os.tmpname()
DF.realIni = readFile('Elevator/mod.ini')
assert(DF.realIni:find('Rails=true', 1, true), 'mod.ini: the railings are on by default')
writeFile(DF.iniOff, (DF.realIni:gsub('Rails=true', 'Rails=false')))
redirect['Elevator/mod.ini'] = DF.iniOff
writeFile(tilesFile, '# saved before\nharkonnen-floor 300000.00 0.00 1000.00\nno-such-style 1 2 3\n')

-- ---- the NBS Settings menu's side: UE4SS shared variables --------------------------------------------------------
local shared = {}
ModRef = {
    GetSharedVariable = function(_, k) return shared[k] end,
    SetSharedVariable = function(_, k, v) shared[k] = v end,
}

-- ---- fake clock, logs, timers, hooks -----------------------------------------------------------------------------
local now = 0
os.clock = function() return now end
local logs = {}
print = function(s) logs[#logs + 1] = s end
local function logged(pattern)
    for _, l in ipairs(logs) do if l:find(pattern) then return true end end
    return false
end

local loops, delays, hooks, nextHandle = {}, {}, {}, 1
NAME_None = 'None'
function ExecuteInGameThread(fn) fn() end
function LoopInGameThreadWithDelay(ms, fn)
    local h = nextHandle; nextHandle = h + 1
    loops[h] = { ms = ms, fn = fn }
    return h
end
function CancelDelayedAction(h) loops[h] = nil return true end
function ExecuteInGameThreadWithDelay(ms, fn) delays[#delays + 1] = { at = now + ms / 1000, fn = fn } end
function RegisterHook(path, pre, post) hooks[path] = post return 1, 2 end
local binds = {}
Key = { ONE = 49, TWO = 50, THREE = 51, FOUR = 52, FIVE = 53, SIX = 54, SEVEN = 55, EIGHT = 56, NINE = 57 }
function RegisterKeyBind(key, fn)
    if type(key) ~= 'number' or type(fn) ~= 'function' then error('RegisterKeyBind(Key, fn) only') end
    binds[key] = fn
end
function FName(s) return s end
local function tick(dt) -- one engine frame: per-frame loops and due delays
    now = now + dt
    for _, l in pairs(loops) do if l.ms == 1 then l.fn() end end
    local due = delays
    delays = {}
    for _, d in ipairs(due) do if d.at <= now then d.fn() else delays[#delays + 1] = d end end
end
local function scan() for _, l in pairs(loops) do if l.ms == 1000 then l.fn() end end end
local function every100ms() for _, l in pairs(loops) do if l.ms == 100 then l.fn() end end end
local function ride(seconds) for _ = 1, math.floor(seconds * 60) do tick(1 / 60) end end

-- ---- fake objects ------------------------------------------------------------------------------------------------
-- A null object property in UE4SS is a userdata wrapping nullptr: IsValid() is false, and UE4SS's own methods on it
-- crash the game (pcall cannot catch it). Here any use other than IsValid is counted, and the count must stay 0.
local nullTouches = {}
local NULL = setmetatable({}, { __index = function(_, k)
    if k == 'IsValid' then return function() return false end end
    nullTouches[#nullTouches + 1] = k .. '\n' .. debug.traceback('', 2)
    return function() return nil end
end })

function FText(s) return { ToString = function() return s end, text = s } end
local function FStr(s) return { ToString = function() return s end } end

local byPath, byClass, nextAddr = {}, {}, 0x1000
local function addr() nextAddr = nextAddr + 0x10 return nextAddr end
local classObjs = {}
local function classObj(name, path)
    if not classObjs[name] then
        classObjs[name] = { name = name, path = path, addr = addr(), IsValid = function() return true end,
            GetAddress = function(self) return self.addr end,
            GetFName = function(self) local n = self.name return { ToString = function() return n end } end,
            isCharacter = name:find('Character') ~= nil }
    end
    return classObjs[name]
end
local Obj = {}
Obj.__index = Obj
local function register(o, class, name)
    o.class, o.name, o.addr = class, name, addr()
    o.path = '/Game/Test/World.World:PersistentLevel.' .. name
    byPath[o.path] = o
    byClass[class] = byClass[class] or {}
    table.insert(byClass[class], o)
    return setmetatable(o, Obj)
end
function Obj:IsValid() return not self.gone end
function Obj:GetFName() local n = self.name return { ToString = function() return n end } end
function Obj:GetFullName() return self.class .. ' ' .. self.path end
function Obj:GetAddress() return self.addr end
function Obj:GetClass() return self.cls or classObj(self.class) end
function Obj:IsA(cls)
    if cls.name == 'BuildingBase' then return self.class == 'BP_DuneBuildingBase_C' end
    return cls.isCharacter and self.character == true
end
function Obj:GetWorld() return self.world end
-- actors (an attached actor follows its parent)
local function moveTo(a, x, y, z)
    local dx, dy, dz = x - a.loc.x, y - a.loc.y, z - a.loc.z
    a.loc = { x = x, y = y, z = z }
    for child in pairs(a.children or {}) do moveTo(child, child.loc.x + dx, child.loc.y + dy, child.loc.z + dz) end
end
function Obj:K2_GetActorLocation() return { X = self.loc.x, Y = self.loc.y, Z = self.loc.z } end
function Obj:K2_GetActorRotation() return { Pitch = 0, Yaw = self.yaw or 0, Roll = 0 } end
function Obj:K2_SetActorLocation(l) moveTo(self, l.X, l.Y, l.Z) return true end
function Obj:K2_SetActorLocationAndRotation(l, r) moveTo(self, l.X, l.Y, l.Z); self.yaw = r.Yaw return true end
function Obj:SetActorEnableCollision(on) self.collision = on end
function Obj:GetActorEnableCollision() return self.collision ~= false end
function Obj:K2_AttachToActor(p) self.parentActor = p; p.children = p.children or {}; p.children[self] = true; return true end
function Obj:K2_DetachFromActor() if self.parentActor then self.parentActor.children[self] = nil; self.parentActor = nil end end
function Obj:K2_GetComponentsByClass(cls)
    local list = {}
    for _, c in ipairs(self.components or {}) do
        if cls.path == '/Script/Engine.ActorComponent' or c.classPath == cls.path then list[#list + 1] = { get = function() return c end } end
    end
    return list
end
-- components: placed relative to their owner, or (attached) to another component, following that one's owner
local root = setmetatable({ name = 'Root', addr = addr() }, Obj)
local function component(owner, fields)
    local c = setmetatable(fields or {}, Obj)
    c.owner, c.addr = owner, addr()
    c.rel = c.rel or { x = 0, y = 0, z = 0 }
    return c
end
local function base(c) return c.parent and c.parent.owner.loc or c.owner.loc end
-- AActor::AddComponentByClass: a new component of that class on the actor
function Obj:AddComponentByClass(cls)
    local c = component(self, { classPath = cls.path, cls = cls, visible = true })
    c.class, c.name = cls.name, cls.name .. '_added'
    self.components = self.components or {}
    table.insert(self.components, c)
    return c
end
function Obj:K2_GetComponentLocation()
    local b = base(self)
    return { X = b.x + self.rel.x, Y = b.y + self.rel.y, Z = b.z + self.rel.z }
end
function Obj:K2_GetComponentRotation() return { Pitch = 0, Yaw = self.cyaw or self.owner.yaw, Roll = 0 } end
function Obj:K2_SetWorldLocationAndRotation(l, r)
    local b = base(self)
    self.rel = { x = l.X - b.x, y = l.Y - b.y, z = l.Z - b.z }
    self.cyaw = r.Yaw
    self.moves = (self.moves or 0) + 1
    return true
end
function Obj:K2_AttachToComponent(parent, _, rule) -- 1 = keep world; 0 = keep relative (the prompt box)
    if rule == 1 then
        local w = self:K2_GetComponentLocation()
        self.parent = parent
        local b = base(self)
        self.rel = { x = w.X - b.x, y = w.Y - b.y, z = w.Z - b.z }
    else
        self.parent = parent
    end
    return true
end
function Obj:GetAttachParent() return self.parent or root end
function Obj:SetMobility(m) self.Mobility = m end
function Obj:K2_SetRelativeLocationAndRotation(l) self.rel = { x = l.X, y = l.Y, z = l.Z } return true end
function Obj:SetBoxExtent(e) self.extent = { x = e.X, y = e.Y, z = e.Z } end
function Obj:SetCollisionProfileName(n) self.profile = n end
function Obj:SetCollisionResponseToAllChannels(r) self.response = { all = r } end
function Obj:SetCollisionResponseToChannel(channel, r) self.response = self.response or {}; self.response[channel] = r end
function Obj:GetCollisionProfileName() return self.profile end
function Obj:SetStaticMesh(m) self.StaticMesh = m return true end
function Obj:SetVisibility(v) self.visible = v end
function Obj:IsVisible() return self.visible ~= false end
function Obj:GetInstanceCount() return #self.instances end
function Obj:GetInstanceTransform(i, t)
    local w = self.instances[i + 1]
    t.Translation = w
    if w.yaw then -- a piece turned by itself, off its building's yaw: its rotation quaternion (about Z)
        local r = math.rad(w.yaw) / 2
        t.Rotation = { X = 0, Y = 0, Z = math.sin(r), W = math.cos(r) }
    end
    return true
end
-- player
function Obj:K2_GetPawn() return self.pawn end
function Obj:HasAuthority() return true end
function Obj:GetControlRotation() return { Pitch = 0, Yaw = 0, Roll = 0 } end
function Obj:SetControlRotation() end
function Obj:K2_TeleportTo(l) moveTo(self, l.X, l.Y, l.Z) return true end
function Obj:StartCameraFade() end

-- A TArray as UE4SS shows it: index reads/writes (writing past the end grows it), GetArrayNum, Empty.
local function tarray(items)
    local data = items or {}
    return setmetatable({}, {
        __index = function(_, k)
            if type(k) == 'number' then return data[k] end
            if k == 'GetArrayNum' then return function() return #data end end
            if k == 'Empty' then return function() for i = #data, 1, -1 do data[i] = nil end end end
            if k == 'ForEach' then return function(_, fn) for i, v in ipairs(data) do fn(i, { get = function() return v end }) end end end
            if k == 'items' then return data end
        end,
        __newindex = function(_, k, v) data[k] = v end,
    })
end

local paths = {
    '/Script/Engine.Character', '/Script/Engine.StaticMeshComponent', '/Script/Engine.ActorComponent', '/Script/Engine.BoxComponent',
    '/Script/Engine.PrimitiveComponent',
    '/Script/DuneSandbox.BuildingBase',
    '/Script/DuneSandbox.DuneInstancedBuildingComponent', '/Script/Engine.StaticMeshActor',
    '/Script/DuneSandbox.PetAnimalInteraction', '/Script/DuneSandbox.PlayShigawireReelInteraction',
    '/Script/DuneSandbox.StoragePlaceableQuickDepositInteraction', '/Script/DuneSandbox.EnterTurretSeatInteraction',
}
local classes = {}
for _, p in ipairs(paths) do classes[p] = classObj(p:match('%.([^.]+)$'), p) end
local MANAGE_PATH = '/Game/Dune/Characters/Player/Interactions/Objects/BP_OpenPlaceableGUISecondaryInteraction.BP_OpenPlaceableGUISecondaryInteraction_C'
local MANAGE = classObj('BP_OpenPlaceableGUISecondaryInteraction_C', MANAGE_PATH)
local CALL = classes['/Script/DuneSandbox.PetAnimalInteraction']
local UP = classes['/Script/DuneSandbox.PlayShigawireReelInteraction']
local DOWN = classes['/Script/DuneSandbox.StoragePlaceableQuickDepositInteraction']
local TILES = classes['/Script/DuneSandbox.EnterTurretSeatInteraction']
local SIT = classObj('BP_SeatChairInteraction_C')
local USE = classObj('BP_OpenPlaceableGUIMainInteraction_C')
local manageLoaded = false

local meshes = {}
local function mesh(path)
    if not meshes[path] then
        local n = path:match('%.([^.]+)$')
        meshes[path] = { name = n, IsValid = function() return true end,
            GetFName = function() return { ToString = function() return n end } end }
    end
    return meshes[path]
end
local CONSOLE = mesh('/Game/Dune/Environment/Structures/RecruitmentCinematic_Room/Meshes/SM_Arch_BeneT_RecruitmentCinematic_Console_01.SM_Arch_BeneT_RecruitmentCinematic_Console_01')
-- building pieces' meshes, sized like the game's (StaticMesh:GetBoundingBox): a floor tile (the Atreides one is 523 x
-- 525 cm, measured), and a floor of 5 x 5 tiles whose pivot is in its middle, on a tile corner (like the Carthag floors)
local function boxMesh(name, sx, sy)
    local m = mesh('/Game/Test/' .. name .. '.' .. name)
    m.addr = m.addr or addr()
    m.GetAddress = function() return m.addr end
    m.GetBoundingBox = function() return { Min = { X = -sx / 2, Y = -sy / 2, Z = 0 }, Max = { X = sx / 2, Y = sy / 2, Z = 20 } } end
    m.half = { x = sx / 2, y = sy / 2 }
    return m
end
local FLOOR = boxMesh('SM_Env_PB_Atre_Outpost_Floor', 523, 525)
local BIG_FLOOR = boxMesh('SM_Env_Arch_Eco_Carthag_Floor_01', 2560, 2560)
local SMUG_FOUNDATION = boxMesh('SM_Player_PB_Smug_Foundation', 659, 658) -- a 512 cm cell, its sides flared (measured)
-- a triangle floor, sized like the game's (the Choam Level 2 foundation wedge: 509 x 442): equilateral, its pivot in its
-- middle, its apex toward -Y, so its bounds' middle is a sixth of its height off the pivot (measured on 16 meshes)
local function wedgeMesh(name, side)
    local m = boxMesh(name, side, side * math.sqrt(3) / 2)
    local h = side * math.sqrt(3) / 2
    m.GetBoundingBox = function() return { Min = { X = -side / 2, Y = -2 * h / 3, Z = 0 }, Max = { X = side / 2, Y = h / 3, Z = 20 } } end
    m.tri = { r = h / 3 } -- its inradius: the footprint the fake trace uses
    return m
end
-- the game's input contexts on the player (InputSystemUtils): the hotbar's keys are off while the blacklist is on
local contexts = {}
local inputs = setmetatable({ addr = addr(), name = 'Default__InputSystemUtils' }, Obj)
function inputs:HasInputContext(pc, c) return pc.class == 'PlayerController' and contexts[c.Name] == true end
function inputs:AddInputContext(pc, c) contexts[c.Name] = true end
function inputs:RemoveInputContext(pc, c) contexts[c.Name] = nil end
-- the game's sound player: records what it is asked to play
local sounds = {}
local audio = setmetatable({ addr = addr(), name = 'Default__DuneAudioStatics' }, Obj)
function audio:PlayAudioEvent(context, event, follow) sounds[#sounds + 1] = { context = context, event = event, follow = follow, at = now } end
function audio:GetEventDuration(event) return event.name == 'AD_BAC_Choam_Door_Tier2_Open' and 2.0 or 0 end -- as the game answers
-- The game's line trace (KismetSystemLibrary), as Elevator uses it: straight down, it hits the highest building piece
-- whose footprint (its mesh's size, a tile without one) holds the point, and reports the building, the piece's
-- component and its instance index.
local kismet = setmetatable({ addr = addr(), name = 'Default__KismetSystemLibrary' }, Obj)
function kismet:LineTraceSingle(ctx, from, to, channel, complex, ignore, draw, hit)
    assert(from.X == to.X and from.Y == to.Y and from.Z > to.Z and type(ignore) == 'table', 'a trace straight down')
    local best
    for _, b in ipairs(byClass['BP_DuneBuildingBase_C'] or {}) do
        for _, comp in ipairs(b.components or {}) do
            local half = comp.StaticMesh and comp.StaticMesh.half or { x = 256, y = 256 }
            for i, w in ipairs(comp.instances or {}) do
                local r = math.rad(w.yaw or b.yaw) -- a piece's own yaw, else its building's
                local c, sn = math.cos(r), math.sin(r)
                local dx, dy = from.X - w.X, from.Y - w.Y
                local lx, ly = dx * c + dy * sn, -dx * sn + dy * c
                local tri = comp.StaticMesh and comp.StaticMesh.tri
                local inside
                if tri then -- a triangle: apex toward -Y, the three edges at inradius r from its middle
                    inside = ly <= tri.r and (-math.sqrt(3) / 2 * lx - 0.5 * ly) <= tri.r and (math.sqrt(3) / 2 * lx - 0.5 * ly) <= tri.r
                else
                    inside = math.abs(lx) <= half.x and math.abs(ly) <= half.y
                end
                if inside and w.Z <= from.Z and w.Z >= to.Z and (best == nil or w.Z > best.z) then
                    best = { z = w.Z, building = b, comp = comp, item = i - 1 }
                end
            end
        end
    end
    -- the mod's car tiles block it too (BlockAll), unless ignored or hidden (collision off): new ones are spawned stacked
    -- on their platform
    local ignoredSet = {}
    for _, a in ipairs(ignore) do ignoredSet[a] = true end
    for _, t in ipairs(byClass['StaticMeshActor'] or {}) do
        if t.spawnedByMod and t.collision ~= false and not ignoredSet[t] and not t.gone
            and math.abs(from.X - t.loc.x) <= 256 and math.abs(from.Y - t.loc.y) <= 256
            and t.loc.z + 20 <= from.Z and t.loc.z + 20 >= to.Z and (best == nil or t.loc.z + 20 > best.z) then
            best = { z = t.loc.z + 20, tile = t } -- its top: a floor tile is about 20 cm thick over its pivot
        end
    end
    if not best then return false end
    if best.tile then
        hit.HitObjectHandle = { Actor = { Get = function() return best.tile end } }
        hit.Component = { Get = function() return best.tile.StaticMeshComponent end }
        hit.Item = -1
        return true
    end
    hit.HitObjectHandle = { Actor = { Get = function() return best.building end } }
    hit.Component = { Get = function() return best.comp end }
    hit.Item = best.item
    return true
end

function StaticFindObject(path)
    if path == MANAGE_PATH then return manageLoaded and MANAGE or NULL end
    if path == '/Script/Engine.Default__KismetSystemLibrary' then return kismet end
    if path == '/Script/DuneSandbox.Default__DuneAudioStatics' then return audio end
    if path == '/Script/DuneSandbox.Default__InputSystemUtils' then return inputs end
    return classes[path] or byPath[path] or (path:find('/Meshes/') and meshes[path]) or NULL
end
function LoadAsset(path)
    if path == MANAGE_PATH then manageLoaded = true return MANAGE end
    return mesh(path)
end
function FindAllOf(class)
    local list = {}
    for _, o in ipairs(byClass[class] or {}) do if not o.gone then list[#list + 1] = o end end
    return #list > 0 and list or nil
end
function FindFirstOf(class) return (FindAllOf(class) or {})[1] end
-- the prompt on screen (the game's W_InteractionFeedbackView_C): a live view whose text block shows screen.text
local screen = { text = '' }
do
    local view = { IsValid = function() return true end, IsVisible = function() return true end,
        m_TargetName = { IsValid = function() return true end, GetText = function() return { ToString = function() return screen.text end } end,
            SetText = function(_, t) screen.text = t:ToString() end } }
    local findAllWithoutPrompt = FindAllOf
    function FindAllOf(class)
        if class == 'W_InteractionFeedbackView_C' then return { view } end
        return findAllWithoutPrompt(class)
    end
end

local spawned = 0
local world = { addr = 0xBEEF }
function world:IsValid() return true end
function world:GetAddress() return self.addr end
function world:SpawnActor(_, l, r)
    spawned = spawned + 1
    local a = register({ loc = { x = l.X, y = l.Y, z = l.Z }, yaw = r.Yaw, world = world, spawnedByMod = true },
        'StaticMeshActor', 'StaticMeshActor_' .. spawned)
    a.StaticMeshComponent = component(a, { Mobility = 0, visible = true })
    a.RootComponent = a.StaticMeshComponent
    a.components = { a.StaticMeshComponent }
    return a
end
local function meshOf(a) return a.StaticMeshComponent.StaticMesh.name end

-- ---- the world --------------------------------------------------------------------------------------------------
-- The Observer tower: tile pivots 6974.94 / 7742.94 / 8510.94; the shaft cell at building-local (-512, 512).
local B = { x = 121929.76, y = 55044.95, z = 6590.94 }
local cellX, cellY = 122441.76, 54532.95
local building = register({ loc = B, yaw = 180, world = world }, 'BP_DuneBuildingBase_C', 'BP_DuneBuildingBase_C_1')
building.components = { component(building, { classPath = '/Script/DuneSandbox.DuneInstancedBuildingComponent',
    instances = { { X = cellX, Y = cellY, Z = 6974.94 }, { X = cellX - 512, Y = cellY, Z = 6974.94 },
        { X = cellX - 512, Y = cellY, Z = 7742.94 }, { X = cellX - 512, Y = cellY, Z = 8510.94 } }, StaticMesh = FLOOR }) }

-- a piece: the console model (with a decal component, as the chest base has) and its prompt component
-- (a WiseCore piece: the Small Storage Container's class; its row tells which Elevator piece it is)
local function piece(row, name, x, y, z, yaw, list, custom)
    local a = register({ loc = { x = x, y = y, z = z }, yaw = yaw, world = world }, 'BP_SpiceSiloContainer_C', name)
    a.m_BuildingType = { Name = { ToString = function() return row end } }
    a.model = component(a, { classPath = '/Script/Engine.StaticMeshComponent', rel = { x = 0, y = 0, z = 1.4 }, Mobility = 2, StaticMesh = CONSOLE,
        profile = 'PlaceableStructure' })
    a.model.class, a.model.name, a.model.path = 'StaticMeshComponent', 'SM_Base', a.path .. '.SM_Base'
    byPath[a.model.path] = a.model
    a.decals = component(a, { classPath = '/Script/Engine.StaticMeshComponent', StaticMesh = NULL, visible = true,
        cls = classObj('StaticMeshDecalsComponent') })
    a.components = { a.decals, a.model }
    a.m_InteractionsComponent = component(a, { m_InteractionList = tarray(list), m_InteractableDisplayName = FText(''),
        m_MaxNumInteractionsWithoutWheel = 2 })
    a.m_PlaceableDisplayCustomName = FStr(custom or ('##' .. row))
    return a
end
local function listOf(a) return a.m_InteractionsComponent.m_InteractionList.items end
local function header(a) return a.m_InteractionsComponent.m_InteractableDisplayName:ToString() end
local function at(c) return c:K2_GetComponentLocation() end

-- 1x1 platform in the shaft cell; call consoles beside the shaft (the next cell over) on floors 1, 2, 3
local platform = piece('WC_Elevator_Lift1x1', 'Lift1x1_1', 122552.5, 54651.1, 6976.75, 130, { USE, DOWN, MANAGE })
local c1 = piece('WC_Elevator_CallConsole', 'Call_1', cellX - 512 + 100, cellY + 20, 6976.75, 0, { USE, DOWN, MANAGE })
local c2 = piece('WC_Elevator_CallConsole', 'Call_2', cellX - 512 + 100, cellY + 20, 7744.75, 0, { USE, DOWN, MANAGE })
local c3 = piece('WC_Elevator_CallConsole', 'Call_3', cellX - 512 + 100, cellY + 20, 8512.75, 0, { USE, DOWN, MANAGE }, 'Lab')
-- a 2x2 platform far away (no building there: placed as is)
local big = piece('WC_Elevator_Lift2x2', 'Lift2x2_1', 300000, 0, 1000, 0, { USE, DOWN, MANAGE })
-- a teleporter pair with no car, no building
local t1 = piece('WC_Elevator_CallConsole', 'Tele_1', 200000, 0, 1000, 0, { USE, DOWN, MANAGE })
local t2 = piece('WC_Elevator_CallConsole', 'Tele_2', 200000, 0, 1600, 0, { USE, DOWN, MANAGE })
-- the build brush's hidden preview and a hologram: ignored
piece('WC_Elevator_CallConsole', 'Call_brush', 0, 0, -5000, 0, {}).bHidden = true
piece('WC_Elevator_Lift1x1', 'Car_holo', 0, 0, 0, 0, {}).m_bIsHologram = true
-- one of the game's own Small Storage Containers: the same class, another row (left alone: no car, no snap, no prompt)
local gameChest = piece('SpiceSilo_Placeable', 'SmallChest_1', 400000, 0, 1000, 0, { USE, DOWN, MANAGE })
-- Movable StaticMeshActors that are not ours, half set up as while a world loads (0.2.0 crashed on the first)
local half = register({ loc = { x = 0, y = 0, z = 0 }, yaw = 0, world = world }, 'StaticMeshActor', 'StaticMeshActor_half')
half.StaticMeshComponent = component(half, { Mobility = 2, StaticMesh = NULL })
local bare = register({ loc = { x = 0, y = 0, z = 0 }, yaw = 0, world = world }, 'StaticMeshActor', 'StaticMeshActor_bare')
bare.StaticMeshComponent = NULL

local pawn = register({ loc = { x = 0, y = 0, z = 0 }, yaw = 0, world = world, character = true }, 'BP_DunePlayerCharacter_C', 'Pawn_1')
pawn.CapsuleComponent = component(pawn)
function pawn.CapsuleComponent:GetScaledCapsuleHalfHeight() return 92 end
local controller = register({ pawn = pawn, PlayerCameraManager = setmetatable({ addr = addr() }, Obj), world = world }, 'PlayerController', 'PC_1')

-- The game's side of a prompt line: a per-look interaction object of class cls looking at target.
local function look(cls, target)
    local i = setmetatable({ cls = cls, target = target, m_DisplayName = FText('Pet'), addr = addr(), name = 'look', class = 'Interaction', path = '' }, Obj)
    i.GetTargetActor = function() return target end
    return { get = function() return i end }, i
end
local CAN = '/Script/DuneSandbox.Interaction:CanActivateInteraction'
local DONE = '/Script/DuneSandbox.Interaction:OnCompleteInteraction'
local function use(cls, target) local self = look(cls, target); hooks[DONE](self) end
function DF.pick(target, id) DF.asked = nil use(TILES, target) DF.asked.onPick(id) end -- hold E, and a click on that tile

-- ---- fake doors ----------------------------------------------------------------------------------------------------------------
-- game.lua's door functions are replaced when it loads (the real ones need the game's interaction objects and the native helper): doors that
-- animate for 3 s, can refuse a press, and show their bones as the measured wide door does.
function DF.new(path, class, x, y, z, open)
    local d = { path = path, class = class, x = x, y = y, z = z, open = open or false, auto = true }
    DF.doors[path] = d
    return d
end
function DF.count(pattern) local n = 0 for _, e in ipairs(DF.events) do if e:find(pattern) then n = n + 1 end end return n end
function DF.patch(g)
    DF.game = g
    g.doors = function(z, tol)
        local list = {}
        for _, d in pairs(DF.doors) do
            if math.abs(d.z - z) <= tol then list[#list + 1] = { path = d.path, x = d.x, y = d.y, z = d.z, class = d.class, hatch = d.class:find('Hatch') ~= nil } end
        end
        return list
    end
    g.doorAt = function(x, y, z) for _, d in pairs(DF.doors) do if math.abs(d.x - x) < 1 and math.abs(d.y - y) < 1 then return d.path end end end
    g.doorCheck = function(path)
        if not DF.doors[path] then return nil end
        if DF.noHelper then return false, 'the native helper of WiseCore is missing', true end
        return true
    end
    g.doorState = function(path)
        local d = DF.doors[path]
        if not d then return nil end
        return { open = d.open, auto = d.auto }
    end
    g.doorPress = function(path, kind)
        local d = DF.doors[path]
        if not d then return nil end
        DF.events[#DF.events + 1] = kind .. ' ' .. path
        if d.refuses and kind == 'Close' then return false, 'something in the doorway' end
        d.open = kind == 'Open'
        return true
    end
    g.aimedAt = function() return DF.aim end -- the address of the actor the crosshair is on (a test sets DF.aim)
    g.doorAutoClose = function(path, value, hop)
        local d = DF.doors[path]
        if not d then return nil end
        DF.events[#DF.events + 1] = 'auto ' .. tostring(value) .. ' ' .. path
        DF.hops[#DF.hops + 1] = { path = path, value = value, hop = hop, at = #DF.events }
        d.auto = value
        return true, hop == true, nil
    end
    return g
end

-- ---- load the mod ------------------------------------------------------------------------------------------------
-- (the build preview's module is replaced by one that keeps what main.lua hands it: Elevator/tests/preview_test.lua runs the real one)
-- (a global, previewOpts: the main chunk is at Lua's limit of 200 locals)
do
    local realDofile = dofile
    dofile = function(path, ...)
        if tostring(path):find('Scripts/preview.lua$') then return { install = function(o) previewOpts = o end } end
        if tostring(path):find('Scripts/game.lua$') then return DF.patch(realDofile(path, ...)) end
        if tostring(path):find('Scripts/doors.lua$') then DF.mod = realDofile(path, ...) return DF.mod end
        return realDofile(path, ...)
    end
    dofile('Elevator/Scripts/main.lua')
    dofile = realDofile
end
local VERSION = readFile('Elevator/mod.json'):match('"version"%s*:%s*"([^"]*)"')
check(logged('ready %(' .. VERSION:gsub('%.', '%%.') .. '%): prompts on'), 'loads with its version (from mod.json), prompts on, binds no keys')
check(hooks[CAN] and hooks[DONE], 'hooks CanActivateInteraction and OnCompleteInteraction')

do -- a map without a base: no platform and no console, so the Manage class is not looked up (it misses there, 28 ms every second)
    local hidden = {}
    for _, o in ipairs(byClass['BP_SpiceSiloContainer_C'] or {}) do if not o.gone then o.gone = true hidden[#hidden + 1] = o end end
    manageLoaded = false
    scan()
    check(not manageLoaded, 'no platform or console in the map: the Manage class is not looked up')
    for _, o in ipairs(hidden) do o.gone = nil end
end

scan()
check(spawned == 5, 'tiles: 1 for the 1x1 car, 4 for the 2x2 car (hologram ignored)')
local tile = byPath['/Game/Test/World.World:PersistentLevel.StaticMeshActor_1']
check(meshOf(tile) == 'SM_MTX_Env_PB_Choam_TwitchReward_Floor', 'a car with no saved choice has Observer Floor tiles')
check(near(tile.loc.x, cellX) and near(tile.loc.y, cellY) and near(tile.loc.z, 6976.75 + 2.0 - 1.81) and tile.yaw == 180,
    '1x1 car in the shaft cell, its walk surface (1.81 over the pivot) 2 cm above the bottom floor, turned like the building')
local pm = platform.model
check(pm.parent == nil and near(at(pm).X, cellX + 146, 0.05) and near(at(pm).Z, 6976.75 + 2.0 + 1.4) and near(pm.cyaw, 135),
    "the platform's console stands on the car at its corner, on the surface, turned as built (130) to 135, still in its own actor")
check(platform.m_InteractionsComponent.parent == pm, "the platform's prompt box follows its console")
check(near(platform.loc.x, 122552.5) and near(platform.loc.z, 6976.75), 'the placed piece itself never moves')

-- 2x2: four tiles around the block middle; three ride on the first
local bigTiles = {}
for i = 2, 5 do bigTiles[#bigTiles + 1] = byPath['/Game/Test/World.World:PersistentLevel.StaticMeshActor_' .. i] end
local riding = 0
for _, t in ipairs(bigTiles) do if t.parentActor == bigTiles[1] then riding = riding + 1 end end
check(riding == 3, 'a 2x2 car: three tiles ride on the first')
check(meshOf(bigTiles[1]) == 'SM_Env_PB_Hark_Level3_Floor' and meshOf(bigTiles[4]) == 'SM_Env_PB_Hark_Level3_Floor'
    and near(bigTiles[1].loc.z, 1000 + 2.0 - 1.92), "the 2x2 car has the tiles saved for its platform (Harkonnen Floor, walk surface 1.92)")

-- the Move tool carries a platform: the platform is its own preview (not a hologram), put where the player aims. Its car must not follow
-- (the game's placement check met the tiles, raised the platform, and the car followed it, every scan: reported 2026-12-13): the tiles are
-- hidden, without collision, until the platform is put down, and then they are laid at the new spot again
do
    local brush = register({}, 'PlaceableBrush', 'Brush_move')
    brush.m_PlaceableBlueprint = big
    brush.m_LinkedPlaceable = NULL
    local handler = register({ m_BuildableBrush = NULL, m_BuildingPlayerCharacterComponent = NULL }, 'BuildingBrushHandler', 'Handler_move')
    local buildComponent = register({ m_BrushHandler = handler }, 'DuneBuildSystemComponent', 'BuildComponent_move')
    local carrier = register({ m_DuneBuildSystemComponent = buildComponent }, 'BP_DunePlayerCharacter_C', 'Pawn_move')
    register({ Pawn = carrier }, 'DunePlayerController', 'PC_move')
    local first = bigTiles[1]
    local home = { x = first.loc.x, y = first.loc.y, z = first.loc.z }
    local function standing(t) return t.StaticMeshComponent.visible == true and t.collision ~= false end
    check(standing(first) and standing(bigTiles[4]), 'before the move the 2x2 car stands (shown, solid)')

    handler.m_BuildableBrush = brush -- picked up: the platform's own actor is the preview
    big.loc = { x = 300000 + 800, y = 0, z = 1000 }
    scan()
    check(not standing(first) and not standing(bigTiles[4]) and first.collision == false and bigTiles[4].collision == false,
        'a platform in the build tool\'s hands: its car is hidden and has no collision')
    check(near(first.loc.x, 300000, 600) and logged('being moved with the build tool'), 'its car did not follow it, and said so')
    local before = spawned
    big.loc = { x = 300000 + 1600, y = 0, z = 1000 + 60 }
    scan()
    scan()
    check(not standing(first) and spawned == before and near(first.loc.z, 1000 + 2.0 - 1.92),
        'it stays hidden and where it was while the platform is carried (no new tiles, no rising)')

    handler.m_BuildableBrush = NULL -- put down
    scan()
    check(standing(first) and standing(bigTiles[4]) and near(first.loc.x, 300000 + 1600, 600) and near(first.loc.z, 1060 + 2.0 - 1.92, 1),
        'put down: the car is shown again at the platform, where it was put')

    -- the same platform carried by the other two routes the game uses: the brush's link, and the build character's "being moved"
    brush.m_PlaceableBlueprint, brush.m_LinkedPlaceable = register({}, 'StaticMeshActor', 'Other'), big
    handler.m_BuildableBrush = brush
    scan()
    check(not standing(first), 'linked from the brush: carried too')
    handler.m_BuildableBrush = NULL
    scan()
    check(standing(first), 'and shown again when put down')
    handler.m_BuildingPlayerCharacterComponent = { IsValid = function() return true end, m_PlaceableBeingMoved = big }
    scan()
    check(not standing(first), 'the build character component says it is being moved: carried too')
    handler.m_BuildingPlayerCharacterComponent = NULL
    -- the game's own flag on the piece (MODDING-NOTES: m_bBeingMoved), with the build tool's links unread: carried too
    handler.m_BuildableBrush = NULL
    scan()
    check(standing(first), 'the links gone: shown again')
    big.m_bBeingMoved = true
    scan()
    check(not standing(first), 'the game flags the piece as being moved (nothing else says so): its car is hidden')
    big.m_bBeingMoved = nil
    big.loc = { x = 300000, y = 0, z = 1000 } -- put back (cancelled): the same spot as before
    scan()
    check(standing(first) and near(first.loc.x, home.x, 0.01) and near(first.loc.y, home.y, 0.01) and near(first.loc.z, home.z, 0.01),
        'a move cancelled (put back where it was): the car is shown again, nothing moved')
    check(select(2, previewOpts.car('WC_Elevator_Lift2x2', { x = 300000 + 5000, y = 0, z = 1000, yaw = 0 }, pawn, {})) ~= nil,
        'the preview still gets a plan for a platform')
end

-- call consoles: snapped, lines, titles
local l1 = at(c1.model)
check(near(l1.X, cellX - 512 + 214, 0.05) and near(l1.Y, cellY, 0.05) and c1.m_InteractionsComponent.parent == c1.model,
    'a call console snaps to the edge of its own cell, and its prompt box follows the model')
check(#listOf(c1) == 2 and listOf(c1)[1] == CALL and listOf(c1)[2] == MANAGE, 'a console by a car: E Call the elevator, hold F Manage')
check(header(c1) == 'Base' and header(c2) == '1st Floor' and header(c3) == 'Lab', "titles: Base, 1st Floor, and floor 3's own name (Lab)")
check(#listOf(t1) == 3 and listOf(t1)[1] == UP and listOf(t1)[2] == DOWN and listOf(t1)[3] == MANAGE,
    'a console with no car: E Up, F Down (teleport), hold F Manage')
check(header(t1) == 'Floor 1' and header(t2) == 'Floor 2', 'teleporting consoles: Floor 1, Floor 2')
check(#listOf(platform) == 3 and listOf(platform)[1] == UP and listOf(platform)[2] == DOWN and listOf(platform)[3] == TILES,
    "the car's console: E Up, F Down, hold E Change tiles")
check(header(platform) == 'Elevator (Base)\n3   Lab\n2   1st Floor\n1   Base',
    "the car's title says where it is, then lists its floors, the top one first, numbered from 1 for the lowest")
check(c1.m_InteractionsComponent.m_MaxNumInteractionsWithoutWheel >= 2 and t1.m_InteractionsComponent.m_MaxNumInteractionsWithoutWheel >= 3,
    'room for every line before the wheel')
check(c1.decals.visible == false, "the base piece's decals are hidden")
do -- a decal that will not hide (the scan once died in this loop in game, 2026-12-13): no scan error, and the next scan hides it
    local d = c1.decals
    d.visible = true
    d.SetVisibility = function() error('the game refused') end
    scan()
    check(not logged('scan error'), 'a decal that will not hide does not break the scan')
    check(d.visible == true, 'it stays visible, as the game left it')
    d.SetVisibility = nil -- the double's own again
    scan()
    check(d.visible == false, 'the next scan hides it')
end

-- the BeneT console's button and collision: added to the piece, hanging off its model, once
local function added(a)
    local buttons, boxes = {}, {}
    for _, c in ipairs(a.components) do
        if c.name and c.name:find('_added$') then
            if c.classPath == '/Script/Engine.BoxComponent' then boxes[#boxes + 1] = c
            elseif c.StaticMesh and c.StaticMesh.name == 'SM_Env_Prop_Neut_Button_03' then buttons[#buttons + 1] = c end
        end
    end
    return buttons, boxes
end
for _, case in ipairs({ { c1, { 0 } }, { platform, { -9, 9 } } }) do
    local a, xs = case[1], case[2]
    local buttons, boxes = added(a)
    local x = boxes[1]
    local placed = #buttons == #xs
    for k, b in ipairs(buttons) do
        placed = placed and b.parent == a.model and near(b.rel.x, xs[k]) and near(b.rel.y, -2.1) and near(b.rel.z, 113.9)
    end
    check(placed and #boxes == 1 and x.parent == a.model and near(x.extent.x, 25) and near(x.extent.y, 42.2) and near(x.extent.z, 55.5)
        and near(x.rel.z, 55.4) and x.profile == 'PlaceableStructure',
        a.name .. ': ' .. #xs .. ' button(s) on the console\'s top (a call console 1, a car\'s 2 side by side) and a solid box its size, on the model')
end
scan()
local buttons, boxes = added(c1)
check(#buttons == 1 and #boxes == 1, 'the next scans add nothing more')

-- prompts: our lines on our pieces show (texts set), anything else is left alone
local self, i = look(CALL, c2)
check(hooks[CAN](self) == true and i.m_DisplayName:ToString() == 'Call the elevator', 'our Call line shows, titled')
self, i = look(UP, platform)
check(hooks[CAN](self) == true and i.m_DisplayName:ToString() == 'Up', 'our Up line shows, titled')
self, i = look(DOWN, platform)
check(hooks[CAN](self) == true and i.m_DisplayName:ToString() == 'Down', 'our Down line shows, titled')
self, i = look(TILES, platform)
check(hooks[CAN](self) == true and i.m_DisplayName:ToString() == 'Change tiles (Observer Floor)', 'our tile line shows the tiles')
local chest = register({ loc = { x = 0, y = 0, z = 0 }, yaw = 0, world = world }, 'BP_StorageContainer_C', 'Chest_1')
self, i = look(DOWN, chest)
check(hooks[CAN](self) == nil and i.m_DisplayName:ToString() == 'Pet', 'the same class on a real chest: untouched')
self, i = look(DOWN, gameChest)
check(hooks[CAN](self) == nil and i.m_DisplayName:ToString() == 'Pet', "a game Small Storage Container (the pieces' class): untouched")
check(gameChest.loc.x == 400000 and gameChest.loc.y == 0 and #listOf(gameChest) == 3 and header(gameChest) == '',
    "and not snapped, retitled or given lines by the scans")
self, i = look(MANAGE, c2)
check(hooks[CAN](self) == nil, "the game's own Manage line on our console: untouched")

-- ride: E Up on the car's console (766 cm at 250 cm/s: 3.064 s)
local rideStart = now
use(UP, platform)
ride(0.5)
use(TILES, platform)
check(DF.asked == nil, 'hold E does nothing while the car moves')
check(meshOf(tile) == 'SM_MTX_Env_PB_Choam_TwitchReward_Floor' and #sounds == 0, 'no tile change while the car moves, and no sound yet')
ride(1.5)
check(#sounds == 0, 'no sound yet 2 s into a 3.06 s ride')
ride(0.1)
check(#sounds == 1 and sounds[1].event.name == 'AD_BAC_Choam_Door_Tier2_Open' and sounds[1].follow == tile.RootComponent
    and near(sounds[1].at + 1.0 - rideStart, 766 / 250, 1 / 60) and tile.loc.z < 7744.75 - 1.81 - 100,
    'the CHOAM Facility door sound (2 s) starts 1 s before the car stops, so it is centred on the stop, and follows the car')
ride(3.9)
check(near(tile.loc.z, 7744.75 - 1.81) and logged('car: up to 1st Floor %(floor 2 of 3%)'), 'E Up rides to the 1st Floor, flush')
check(near(at(pm).Z, 7744.75 + 1.4) and pm.parent == nil, "the platform's console rode along (moved with the car, not attached to it)")
check(#sounds == 1, 'one sound per ride')
screen.text = header(platform) -- the player looks at the car's console
scan()
check(header(platform):match('^[^\n]*') == 'Elevator (1st Floor)', "the car's title follows it")
check(screen.text == header(platform), 'the title on screen follows at once, without looking away')
use(UP, platform); ride(6)
check(near(tile.loc.z, 8512.75 - 1.81) and logged('car: up to Lab'), 'E Up again: the floor named Lab')
use(UP, platform); ride(1)
check(logged('no floor above the car %(3 floors%)'), 'nothing above the top')
-- call: E on the Base console brings it home
use(CALL, c1); ride(10)
check(near(tile.loc.z, 6976.75 + 2.0 - 1.81) and logged('car called to Base'), 'E Call at the Base console brings the car home')
local played = #sounds
use(CALL, c1)
check(logged('car is already at Base') and #sounds == played, 'calling a car that is there says so (and plays nothing)')
-- the user's case: at the top, the top console removed, F Down goes to the floor below (not the bottom)
use(UP, platform); ride(6); use(UP, platform); ride(6)
c3.gone = true; scan()
use(DOWN, platform); ride(6)
check(near(tile.loc.z, 7744.75 - 1.81) and logged('car: down to 1st Floor %(floor 2 of 2%)'), 'top console removed: F Down goes one floor down')
c3.gone = false; scan()

-- teleport: E Up on a console with no car
pawn.loc = { x = 200000 + 60, y = 0, z = 1000 + 92 }
use(UP, t1); ride(1)
check(near(pawn.loc.z, 1600 + 92) and logged('teleport: floor 1 %-> 2 of 2'), 'E Up on a console with no car teleports')
-- a use of one of our classes on something else does nothing
use(UP, chest)
use(TILES, chest)
check(not logged('prompt error'), 'nothing breaks on foreign targets')

-- hold E on the car's console: the next tiles, with the walk surface (and so the player and the console) where it was
local surfaceZ, consoleZ = tile.loc.z + 1.81, at(pm).Z
use(TILES, platform)
do
    local group = DF.asked.groups[1]
    local first, last = group.items[1], group.items[17]
    check(#DF.asked.groups == 1 and #group.items == 17 and group.fullColor and DF.asked.hint == 'The car has Observer Floor tiles. Choose others.', 'hold E: the 17 square tiles, and which ones the car has')
    check(first.id == 'choam-rooftop' and first.name == 'CHOAM Facility\nRooftop' and first.icon:find('T_UI_IconPlacChoamLevel2Rooftop02_D$') and last.name == 'Sardaukar\nFloor 2', 'each with its picture and its name on two lines')
    check(meshOf(tile) == 'SM_MTX_Env_PB_Choam_TwitchReward_Floor', 'nothing changes until one is picked')
end
DF.pick(platform, 'shelter-rooftop')
check(meshOf(tile) == 'SM_Env_PB_Choam_Shelter_RoofTop_02' and near(tile.loc.z, surfaceZ - 2.78) and near(at(pm).Z, consoleZ)
    and logged('tiles: CHOAM Shelter Rooftop'), 'picked: CHOAM Shelter Rooftop tiles, the walk surface unchanged')
self, i = look(TILES, platform)
check(hooks[CAN](self) == true and i.m_DisplayName:ToString() == 'Change tiles (CHOAM Shelter Rooftop)', 'the tile line follows')
local saved = readFile(tilesFile)
check(saved:find('shelter-rooftop 122552.50 54651.10 6976.75', 1, true) and saved:find('harkonnen-floor 300000.00 0.00 1000.00', 1, true)
    and not saved:find('no-such-style', 1, true), "the choice is saved by where its platform stands, beside the 2x2 car's")
use(DOWN, platform); ride(6)
check(near(tile.loc.z, 6976.75 + 2.0 - 2.78), 'the car rides with its new tiles flush (walk surface 2.78 over the pivot)')

-- the shaft's doors and hatches (1.3): the car at Base, doors around its shaft on Base and on the 1st Floor. One of the 1st Floor's is
-- a hatch inside the car's outline; one stands 1500 cm away (another shaft's, never touched); a wide door on the Lab floor too.
-- Doors are worked ONLY while a car moves: a parked car (and a player anywhere) touches none.
do
    local cx, cy = cellX, cellY -- the 1x1 car's cell: its outline reaches 256 cm each way
    local baseDoor = DF.new('BaseDoor', DF.WIDE, cx + 256 + 300, cy, 6975, true)
    local d1 = DF.new('Door1', DF.WIDE, cx + 256 + 300, cy, 7742)
    local hatch = DF.new('Hatch1', 'BP_Atreides_HatchDoor_C', cx + 50, cy + 50, 7742)
    local faraway = DF.new('Faraway', DF.WIDE, cx + 256 + 1500, cy, 7742)
    local labDoor = DF.new('LabDoor', DF.WIDE, cx + 256 + 300, cy, 8510)
    local savedLoc = pawn.loc
    pawn.loc = { x = 0, y = 0, z = 0 } -- the player is far away: distance never keeps a door from being worked
    for _ = 1, 5 do scan(); ride(2) end
    check(#DF.events == 0, 'the car parked at Base: no door is touched, however long it stands there')
    use(UP, platform)
    ride(0.3); scan()
    check(DF.count('^Close BaseDoor') == 1 and baseDoor.open == false, 'the car leaves Base: its door is shut at once')
    check(DF.count('^auto') == 0, 'no setting is sent at the start of a ride: the floor key is still down and the car is about to move')
    ride(1.5)
    check(DF.count('^auto') == 0, 'nor while the car moves (the ride lasts 3 s at this speed)')
    ride(1.5)
    check(DF.count('^auto') == 0 and DF.count('^Open Door1') == 1 and DF.count('^Open Hatch1') == 1, 'the 1st Floor doors were pressed open on the way; the car has stopped and no setting is sent yet')
    ride(0.7); scan()
    check(DF.count('^auto false Door1') == 1 and DF.count('^auto false Hatch1') == 1, 'in the tail, 0.6 s after the stop, their settings are switched off')
    check(#DF.hops == 2 and DF.hops[1].hop == true and DF.hops[2].hop == true, 'the first pass of the tail may move the character next to a far door')
    ride(4); scan()
    check(#DF.hops == 2, 'seen off: nothing is sent again')
    check(not logged('doors error'), 'no error from the doors')
    check(logged('doors: closing 1 at height 6979 %(Atreides_DoorWide 300 cm from the car%)'), 'the departure from Base found its door, 300 cm from the car\'s edge, and says so')
    check(logged('doors: opening 2 at height 7745'), 'the 1st Floor stop found its 2 doors (the door and the hatch; not the far one, not the Lab floor\'s) and says so')
    check(d1.auto == false and d1.open, 'the door is open with its setting off')
    check(DF.count('^Open Hatch1') == 1 and hatch.open and hatch.auto == false, 'the hatch too')
    check(DF.count('Faraway') == 0 and DF.count('LabDoor') == 0, 'the other shaft\'s door and the Lab floor\'s are not touched')
    check(readFile(DF.file):find(string.format('%.0f %.0f 7742', cx + 256 + 300, cy), 1, true) ~= nil, 'doors.txt lists the door whose setting is off')
    local sent = #DF.events
    d1.open = false -- the player shuts a door by hand while the car is parked: it stays shut
    for _ = 1, 6 do ride(4); scan() end
    check(#DF.events == sent, 'the car is parked on the 1st Floor: no press, no setting, whatever the doors do')
    check(logged('Atreides_DoorWide at %d+ %d+ 7742: is shut again after the car stopped'), 'twelve seconds after the stop a read-only look says the door is shut although its setting is off')
    for _ = 1, 3 do ride(4); scan() end
    check(DF.count('^Open Door1') == 1 and d1.open == false, 'a door the player shut is left shut while the car is parked')
    -- the car leaves: the presses in the ride, the settings in the tail
    use(DOWN, platform)
    ride(1.2)
    check(DF.count('^Close Door1') == 0 and hatch.open == false, 'on departure the open hatch is shut, the door the player shut is not pressed')
    check(DF.count('^auto true Door1') == 1 and DF.count('^auto true Hatch1') == 1 and d1.auto and hatch.auto, 'and their settings go back at the start of the ride')
    check(DF.hops[#DF.hops].hop == false and DF.hops[#DF.hops - 1].hop == false, 'from where the character stands: nobody is moved')
    ride(3.4)
    check(DF.count('^auto true Door1') == 1 and d1.auto == true and hatch.auto == true and not readFile(DF.file):find('7742'), 'in the tail nothing more is sent and doors.txt is empty')
    ride(6); scan()
    check(baseDoor.open and baseDoor.auto == false and DF.count('^Open BaseDoor') == 1, 'the car arrives back at Base: its door opens, and its setting goes off')
    -- a door that refuses to shut (a player in the doorway) does not hold the car, and is not pressed once the ride is over
    use(UP, platform); ride(6); scan()
    d1.refuses = true
    d1.open = true
    use(DOWN, platform); ride(0.9)
    check(DF.count('^Close Door1') >= 1 and d1.open, 'a door that refuses to shut is pressed during the ride')
    ride(6); scan()
    local after = #DF.events
    for _ = 1, 4 do ride(4); scan() end
    check(#DF.events == after, 'what the doors do when nobody rides: nothing sent')
    d1.refuses = false
    d1.open = false
    DF.hops = {}
    use(UP, platform); ride(6)
    use(DOWN, platform); ride(6)
    -- a ride that starts before the tail of the last one: the tail does not run while the car moves; the next stop does what is left
    d1.open, d1.auto, hatch.open, hatch.auto = false, true, false, true
    use(UP, platform); ride(3.3)
    local before = DF.count('^auto .* Door1') + DF.count('^auto .* Hatch1')
    use(DOWN, platform)
    ride(1.5)
    check(DF.count('^auto .* Door1') + DF.count('^auto .* Hatch1') == before, 'a car that moves again before the tail: nothing is sent for the doors it opened')
    ride(8)
    check(DF.count('^auto .* Door1') + DF.count('^auto .* Hatch1') == before and d1.auto and hatch.auto and not d1.open and not hatch.open and not readFile(DF.file):find('7742'),
        'the doors the tail never reached were shut again by the car, their settings untouched, and nothing is listed')
    check(not logged('doors error'), 'and the next stop goes on without an error')
    -- two cars: the tail of a car that stops while ANOTHER car still moves sends nothing (the rider of that car would be moved); the stop
    -- of the other car does what is left. The second car stands far away, with its own consoles on the same two floors.
    local X2 = 900000
    local carB = piece('WC_Elevator_Lift1x1', 'Lift1x1_dc', X2, 0, 6976.75, 0, { USE, DOWN, MANAGE })
    piece('WC_Elevator_CallConsole', 'Call_dc1', X2 - 512 + 100, 20, 6976.75, 0, { USE, DOWN, MANAGE })
    piece('WC_Elevator_CallConsole', 'Call_dc2', X2 - 512 + 100, 20, 7744.75, 0, { USE, DOWN, MANAGE })
    scan()
    local dd, hh = d1, hatch
    dd.open, dd.auto, hh.open, hh.auto = false, true, false, true
    use(UP, platform); ride(1.0)
    local before, offBefore = DF.count('^auto'), DF.count('^auto false Door1') + DF.count('^auto false Hatch1')      -- the platform stops after 3.07 s; its tail is due 0.6 s after
    use(UP, carB)                     -- the other car starts a second after and moves until about 4.07 s
    ride(2.9)                         -- 3.9 s: the platform stopped at 3.07, its tail was due at 3.67
    check(dd.open and hh.open and DF.count('^auto') == before, 'the platform stopped and opened its doors, but its tail sends nothing while the other car moves')
    ride(0.4)                         -- 4.3 s: the other car stopped at 4.07, its tail is due at 4.67
    check(DF.count('^auto') == before, 'and nothing yet when the other car has just stopped')
    ride(1.2)
    check(DF.count('^auto false Door1') + DF.count('^auto false Hatch1') == offBefore + 2 and dd.auto == false and hh.auto == false and DF.hops[#DF.hops].hop == true,
        'the stop of the other car sends what was left, with the hop allowed (nothing moves then)')
    use(DOWN, platform); ride(4)
    use(DOWN, carB); ride(4)
    -- the game stops polling the console (so the game no longer reports the look) after the character was moved for a door setting: the
    -- crosshair is checked, and while it stays on the console the lock stays and the floor key works. (Inside the doors section: the later
    -- 'no native helper' scenario switches the doors off for the rest of the run.)
    do
        local key = platform:GetAddress()
        -- the assist only begins after a hop: a ride whose tail sends a door setting with the character allowed to be moved
        DF.doors.Door1.open, DF.doors.Door1.auto, DF.doors.Hatch1.open, DF.doors.Hatch1.auto = false, true, false, true
        hooks[CAN](look(UP, platform)); every100ms()
        local hopsBefore = #DF.hops
        binds[Key.TWO]()
        for _ = 1, 200 do
            ride(0.1)
            if #DF.hops > hopsBefore and DF.hops[#DF.hops].hop == true then break end
        end
        check(#DF.hops > hopsBefore and DF.hops[#DF.hops].hop == true, 'the ride ended with a setting sent with the hop allowed')
        hooks[CAN](look(UP, platform))
        every100ms()
        DF.aim = key
        ride(0.5); every100ms()
        check(contexts.RadialShortcutsBlacklist == true, 'the polls stopped, the crosshair is still on the console: the lock stays')
        ride(8); every100ms()
        check(contexts.RadialShortcutsBlacklist == true, 'for as long as it stays there')
        local keyed = 0
        for _, l in ipairs(logs) do if l:find('number key', 1, true) then keyed = keyed + 1 end end
        binds[Key.THREE](); ride(8)
        local keyed2 = 0
        for _, l in ipairs(logs) do if l:find('number key', 1, true) then keyed2 = keyed2 + 1 end end
        check(keyed2 == keyed + 1, 'and the floor key works')
        every100ms(); binds[Key.ONE](); ride(10)
        DF.aim = nil
        ride(0.4); every100ms()
        check(contexts.RadialShortcutsBlacklist == nil, 'the crosshair leaves the console: the lock goes')
        DF.aim = key
        ride(0.5); every100ms()
        check(contexts.RadialShortcutsBlacklist == nil, 'the crosshair on the console long after the last poll of the game does not start a look')
        ride(6)
        hooks[CAN](look(UP, platform)); every100ms()
        check(contexts.RadialShortcutsBlacklist == true, 'the game polls the console: the lock is on')
        ride(0.5); every100ms()
        check(contexts.RadialShortcutsBlacklist == nil, 'the polls stop without a hop (the inventory opened): the crosshair is not asked, the lock goes as before')
        DF.aim = nil
    end
    pawn.loc = savedLoc
end

-- the door setting's reach: the game takes it only from within about 10 m, so a far door gets it with the character moved next to the door
-- for the one call and put straight back (G.hop)
do
    local g = DF.game
    local function at(x) return register({ loc = { x = x, y = 0, z = 100 }, yaw = 0, world = world }, 'BP_Atreides_DoorWide_C', 'HopDoor' .. x) end
    local saved, savedYaw = pawn.loc, pawn.yaw
    local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) end
    local function start() pawn.loc = { x = 0, y = 0, z = 92 } pawn.yaw = 33 end
    local seen
    local function send() seen = { x = pawn.loc.x, y = pawn.loc.y, z = pawn.loc.z } return 'sent' end

    start()
    local far = at(8000)
    check(g.hop(controller, far, send) == 'sent', 'a far door: the call is made and its answer comes back')
    check(dist(seen, far.loc) <= 600 + 100, 'the character stood next to the door while it was made (' .. string.format('%.0f', dist(seen, far.loc)) .. ' cm)')
    check(near(pawn.loc.x, 0) and near(pawn.loc.y, 0) and near(pawn.loc.z, 92) and pawn.yaw == 33, 'and is back at the same spot, facing the same way')

    start(); seen = nil
    local sent, hopped = g.hop(controller, far, send, false)
    check(sent == 'sent' and hopped == nil and seen and near(seen.x, 0) and near(pawn.loc.x, 0), 'the caller can forbid the hop (the car is moving): the call is made from where the character is')
    start()
    local r, moved = g.hop(controller, far, send)
    check(r == 'sent' and moved == true, 'a hop says it moved the character')
    ride(0.5)
    check(not logged('hop check:'), 'the character stayed where it was put: nothing to report')
    start()
    g.hop(controller, far, send)
    pawn.loc.z = pawn.loc.z + 6 -- the game moved the character after the put-back (a floor found again)
    ride(0.2)
    check(logged('hop check: 120 ms after the put%-back the character is 6.0 cm higher'), 'a character that is off a moment after the put-back is reported')
    pawn.loc = { x = 0, y = 0, z = 92 }
    ride(0.5)

    start(); seen = nil
    local close = at(500)
    g.hop(controller, close, send)
    check(seen and near(seen.x, 0) and near(pawn.loc.x, 0), 'a door within 9 m: the character is not moved at all')

    start()
    local ok, err = pcall(g.hop, controller, far, function() error('the game said no') end)
    check(not ok and tostring(err):find('the game said no', 1, true) and near(pawn.loc.x, 0) and near(pawn.loc.z, 92), 'an error in the call raises it, after the character is back')

    start(); seen = nil
    local vehicle = register({ loc = { x = 0, y = 0, z = 92 }, yaw = 0, world = world }, 'BP_Sandbike_C', 'HopVehicle')
    local driver = register({ pawn = vehicle, world = world }, 'PlayerController', 'PC_hop')
    g.hop(driver, far, send)
    check(seen and near(seen.x, 0) and near(vehicle.loc.x, 0), 'a driver (the pawn is the vehicle): not moved, the call is made from where it is')

    start(); seen = nil
    pawn.K2_TeleportTo = function() return false end -- the spots next to the door are all taken
    g.hop(controller, far, send)
    pawn.K2_TeleportTo = nil
    check(seen and near(seen.x, 0) and near(pawn.loc.x, 0), 'no free spot next to the door: the call is made from where the character is')

    start()
    local sets = 0
    pawn.K2_SetActorLocation = function() sets = sets + 1 return false end -- the exact put-back does nothing: the teleport is the fallback
    g.hop(controller, far, send)
    pawn.K2_SetActorLocation = nil
    check(sets == 1 and near(pawn.loc.x, 0) and near(pawn.loc.z, 92), 'an exact put-back that does not take is made good by teleporting')

    start()
    local trips = 0
    pawn.K2_SetActorLocation = function() return false end
    pawn.K2_TeleportTo = function(self, l) trips = trips + 1 if trips == 1 then moveTo(self, l.X, l.Y, l.Z) return true end return false end
    local okAll, errAll = pcall(g.hop, controller, far, send)
    pawn.K2_SetActorLocation, pawn.K2_TeleportTo = nil, nil
    check(not okAll and tostring(errAll):find('could not be put back', 1, true) and trips == 6, 'a character that cannot be put back raises an error (after 5 tries), never silently')
    pawn.loc = { x = 0, y = 0, z = 92 }

    start()
    local hadMovement = pawn.CharacterMovement
    pawn.CharacterMovement = { MovementMode = 1 }
    local trips2 = 0
    pawn.K2_SetActorLocation = function(self, l) trips2 = trips2 + 1 moveTo(self, l.X, l.Y, l.Z) self.CharacterMovement.MovementMode = 3 return true end
    local _, _, note = g.hop(controller, far, send)
    pawn.K2_SetActorLocation = nil
    pawn.CharacterMovement = hadMovement
    check(note and note:find('from 1 to 3', 1, true), 'a movement mode that changed across the hop is reported')

    pawn.loc, pawn.yaw = saved, savedYaw
end

-- number keys: while the player looks at the car's console, 1-9 pick a floor (1 the lowest), and the hotbar is off
check(binds[Key.ONE] and binds[Key.NINE] and binds[48] == nil, 'keys 1-9 are bound, and only those')
ride(1)
local function keyedLogs() local n = 0 for _, l in ipairs(logs) do if l:find('number key', 1, true) then n = n + 1 end end return n end
local keyedAtStart = keyedLogs()
hooks[CAN](look(CALL, c1))
binds[Key.ONE]()
every100ms()
check(keyedLogs() == keyedAtStart and contexts.RadialShortcutsBlacklist == nil,
    'looking at a call console: a number key does nothing, and the hotbar stays on')
hooks[CAN](look(UP, platform))
every100ms()
check(contexts.RadialShortcutsBlacklist == true, "looking at the car's console switches the hotbar's 1-8 off")
binds[Key.THREE](); ride(8)
check(near(tile.loc.z, 8512.75 - 2.78) and logged('car: to Lab %(floor 3 of 3, number key%)'), 'key 3: the top floor (Lab)')
every100ms()
check(contexts.RadialShortcutsBlacklist == nil, 'looking away switches the hotbar back on')
hooks[CAN](look(UP, platform))
binds[Key.ONE](); ride(10)
check(near(tile.loc.z, 6976.75 + 2.0 - 2.78) and logged('car: to Base %(floor 1 of 3, number key%)'), 'key 1: the lowest floor (Base)')
hooks[CAN](look(UP, platform))
binds[Key.ONE]()
local before = #logs
binds[Key.FOUR]()
check(logged('car is already at Base') and #logs == before, 'the floor the car is at says so; a key past the top floor does nothing')
ride(1)
contexts.RadialShortcutsBlacklist = true -- the game switched the hotbar off itself
hooks[CAN](look(UP, platform))
every100ms()
ride(1)
every100ms()
check(contexts.RadialShortcutsBlacklist == true, "the game's own hotbar switch is left as the game set it")
contexts.RadialShortcutsBlacklist = nil

-- the game drops our input context (the report: after the character was moved the floor key used the hotbar): set again within a tenth of a second
hooks[CAN](look(UP, platform))
every100ms()
check(contexts.RadialShortcutsBlacklist == true, 'looking at the console: the lock is on')
contexts.RadialShortcutsBlacklist = nil
hooks[CAN](look(UP, platform))
every100ms()
check(contexts.RadialShortcutsBlacklist == true and logged('the game had dropped the lock on the floor keys'), 'a lock the game dropped while the player still looks at the console is set again')
ride(1); every100ms()
check(contexts.RadialShortcutsBlacklist == nil, 'and goes when they look away')

-- vehicles on the car ride with it. The game's vehicles (DuneVehicle actors), as measured: TeleportTo moves one (and
-- its physics), but refuses while a seated character's collision is on, or while something wedges it.
-- Pentashields (and Prudence doors): a collision box that blocks vehicles; the game lets those with access through by its
-- own means, so TeleportTo refuses a vehicle into one unless every colliding part of the vehicle ignores it when moving.
local function pentashield(name, x, y, z, yaw, ex, ey, ez)
    local s = register({ loc = { x = x, y = y, z = z }, yaw = yaw, world = world }, 'PentashieldBase', name)
    s.m_DoorCollisionBoxComponent = component(s, { classPath = '/Script/Engine.BoxComponent', BoxExtent = { X = ex, Y = ey, Z = ez } })
    function s.m_DoorCollisionBoxComponent:K2_GetComponentLocation() return { X = x, Y = y, Z = z } end
    function s.m_DoorCollisionBoxComponent:K2_GetComponentRotation() return { Pitch = 0, Yaw = yaw, Roll = 0 } end
    function s.m_DoorCollisionBoxComponent:K2_GetComponentScale() return { X = 1, Y = 1, Z = 1 } end
    return s
end
local function inShield(sh, p, height)
    local box = sh.m_DoorCollisionBoxComponent
    local r = math.rad(sh.yaw)
    local dx, dy = p.X - sh.loc.x, p.Y - sh.loc.y
    local lx, ly = dx * math.cos(r) + dy * math.sin(r), -dx * math.sin(r) + dy * math.cos(r)
    return math.abs(lx) <= box.BoxExtent.X and math.abs(ly) <= box.BoxExtent.Y
        and p.Z - height <= sh.loc.z + box.BoxExtent.Z and p.Z + height >= sh.loc.z - box.BoxExtent.Z
end
local function vehicle(name, x, y, z, fields)
    local v = register({ loc = { x = x, y = y, z = z }, yaw = 30, world = world, teleports = 0 }, 'DuneVehicle', name)
    for k, val in pairs(fields or {}) do v[k] = val end
    -- its colliding parts (TeleportTo tests each), and one that does not collide
    v.components = {}
    for i = 1, 3 do
        local c = component(v, { classPath = '/Script/Engine.PrimitiveComponent', ignores = {}, colliding = i < 3 })
        function c:GetCollisionEnabled() return self.colliding and 3 or 0 end
        function c:IgnoreActorWhenMoving(a, on) self.ignores[a] = on or nil; self.ever = self.ever or {}; self.ever[a] = true end
        v.components[i] = c
    end
    v.K2_TeleportTo = function(self, l)
        for _, c in ipairs(self.seated or {}) do if c.collision ~= false then return false end end
        if self.wedged then return false end
        for _, sh in ipairs(byClass['PentashieldBase'] or {}) do
            if inShield(sh, l, 150) then
                for _, c in ipairs(self.components) do
                    if c.colliding and not c.ignores[sh] then return false end
                end
            end
        end
        self.teleports = self.teleports + 1
        moveTo(self, l.X, l.Y, l.Z)
        return true
    end
    v.GetSeatedCharacters = function(self) return self.seated or {} end
    v.GetAttachParentActor = function(self) return self.parentActor or NULL end
    return v
end
local base = 6976.75 + 2.0 -- the car at Base: its walk surface
local bike = vehicle('BP_Sandbike_C_1', cellX + 60, cellY - 40, base + 98)                -- on the car
local beside = vehicle('BP_Buggy_C_1', cellX - 512, cellY, base + 250)                      -- parked beside the shaft
local above = vehicle('BP_Sandbike_C_2', cellX, cellY, 8512.75 + 98)                       -- two floors up, over the shaft
local carrier = vehicle('BP_TransportOrnithopter_C_1', cellX + 2000, cellY, base + 3000)
local hanging = vehicle('BP_ContainerVehicle_C_1', cellX - 30, cellY + 30, base + 150)     -- hanging from a carrier
hanging:K2_AttachToActor(carrier)
vehicle('Default__BP_Sandbike_C', cellX, cellY, base + 98)                                -- a class default
local function untouched() return beside.teleports + above.teleports + hanging.teleports + carrier.teleports == 0 end
use(UP, platform); ride(3.2)
check(near(bike.loc.z, 7744.75 + 98, 0.01) and near(bike.loc.x, cellX + 60) and near(bike.loc.y, cellY - 40)
    and bike.teleports > 150 and logged('car: up to 1st Floor %(floor 2 of 3%), carrying 1 vehicle'),
    'a vehicle on the car rides up with it, moved every frame, at the same place on it')
check(untouched(), 'vehicles beside the shaft, a floor up, or hanging from a carrier are left alone')
local rider = register({ loc = { x = bike.loc.x, y = bike.loc.y, z = bike.loc.z + 40 }, yaw = 0, world = world, character = true },
    'BP_DunePlayerCharacter_C', 'Rider_1')
rider:K2_AttachToActor(bike)
bike.seated = { rider }
use(DOWN, platform); ride(3.2)
check(near(bike.loc.z, base + 98, 0.01) and near(rider.loc.z, base + 138, 0.01) and rider.collision == true,
    "with the player in it too (their collision off only while it is moved, then back on), and the player with it")
bike.seated = nil
bike.wedged = true
local wedgedLogs = #logs
use(UP, platform); ride(3.2)
redirect.nonDoorLogs = 0 -- (the doors of the 1st Floor are worked on the way: their lines do not count)
for k = wedgedLogs + 1, #logs do if not logs[k]:find('] doors:', 1, true) then redirect.nonDoorLogs = redirect.nonDoorLogs + 1 end end
check(near(bike.loc.z, base + 98) and near(tile.loc.z, 7744.75 - 2.78) and logged('a vehicle on the car is stuck: it stays where it is')
    and redirect.nonDoorLogs == 2 and logs[#logs]:find('(floor 2 of 3)\n', 1, true),
    "a vehicle wedged against something is let go once (logged), and the car rides on")
bike.wedged = false
use(DOWN, platform); ride(3.2)
check(near(bike.loc.z, base + 98) and logs[#logs]:find('car: down to Base (floor 1 of 3)\n', 1, true),
    'a vehicle below the car is not on it (and a ride with none says nothing of vehicles)')
local lost = vehicle('BP_Buggy_C_2', cellX - 60, cellY + 40, base + 250)
use(UP, platform); ride(0.5)
lost.gone = true
ride(2.7)
check(logged('a vehicle on the car is gone') and near(tile.loc.z, 7744.75 - 2.78) and near(bike.loc.z, 7744.75 + 98, 0.01)
    and logs[#logs]:find('carrying 1 vehicle\n', 1, true), 'a vehicle gone mid-ride is let go; the one that arrived is counted')
use(DOWN, platform); ride(3.2)
check(untouched() and near(bike.loc.z, base + 98), 'and the others stay untouched')

-- a pentashield across the shaft between Base and 1st Floor (the user's ornithopter shafts have one as a hatch): the
-- game lets the player's vehicles through, TeleportTo does not. For the ride, the bike's moves ignore it.
local shield = pentashield('BP_CHOAM_PentashieldSurfaceHorizontal_C_1', cellX, cellY, 7360, 0, 400, 400, 32)
local farShield = pentashield('BP_CHOAM_PentashieldSurfaceHorizontal_C_2', cellX + 5000, cellY, 7360, 0, 400, 400, 32)
local before = #logs
use(UP, platform); ride(3.2)
local stuck = false
for k = before + 1, #logs do stuck = stuck or logs[k]:find('stuck', 1, true) ~= nil end
check(near(bike.loc.z, 7744.75 + 98, 0.01) and not stuck, 'a vehicle rides up through a pentashield across the shaft')
local cleared, onlyIt = true, true
for _, c in ipairs(bike.components) do
    cleared = cleared and next(c.ignores) == nil
    onlyIt = onlyIt and not (c.ever or {})[farShield] and (c.colliding or c.ever == nil)
end
check(cleared and onlyIt and bike.components[1].ever[shield],
    'after the ride its parts ignore nothing any more; only its colliding parts ignored, and only the shield across the shaft')
use(DOWN, platform); ride(3.2)
check(near(bike.loc.z, base + 98, 0.01), 'and back down through it')
shield.gone, farShield.gone = true, true

-- out of a vehicle on the way up, the game puts the player where the car was 0.2 s before: under its floor (117 cm at
-- 650 cm/s, measured). Put back on the car; a player riding (a frame behind the floor), off the car or in a vehicle
-- is left alone. (Here the player does not ride along by itself: it is put where each case needs it.)
local function surface() return tile.loc.z + 2.78 end -- the car's walk surface (Shelter Rooftop tiles)
local away = { x = 200000 + 60, y = 0, z = 1692 }
use(UP, platform); ride(1.0)
pawn.loc = { x = cellX + 100, y = cellY - 100, z = surface() - 117 + 92 }
tick(1 / 60)
check(near(pawn.loc.z, surface() + 1 + 92, 0.01) and near(pawn.loc.x, cellX + 100) and logged("the player was 1%d%d cm under the car's floor"),
    'a player put under a rising car\'s floor is put back on it, where they stood')
pawn.loc = { x = cellX + 100, y = cellY - 100, z = surface() - 5 + 92 }
local riding = pawn.loc.z
tick(1 / 60)
check(near(pawn.loc.z, riding), 'a player riding the car, a frame behind it, is left alone')
pawn.loc = { x = cellX + 400, y = cellY - 100, z = surface() - 117 + 92 }
local beside = pawn.loc.z
tick(1 / 60)
check(near(pawn.loc.z, beside), 'a player under the floor beside the car (off its square) is left alone')
controller.pawn = bike -- in a vehicle, the controller's pawn is the vehicle (no capsule)
pawn.loc = { x = cellX + 100, y = cellY - 100, z = surface() - 117 + 92 }
local seatedZ = pawn.loc.z
tick(1 / 60)
check(near(pawn.loc.z, seatedZ), 'and so is one in a vehicle')
controller.pawn = pawn
pawn.loc = away
ride(2.5)
use(DOWN, platform); ride(1.0)
pawn.loc = { x = cellX + 100, y = cellY - 100, z = surface() - 117 + 92 }
local goingDown = pawn.loc.z
tick(1 / 60)
check(near(pawn.loc.z, goingDown), 'going down, nobody is caught (a stale exit spot is above the floor then)')
pawn.loc = away
ride(2.2)

-- renaming in Manage: the title follows
c2.m_PlaceableDisplayCustomName = FStr('Office')
scan()
check(header(c2) == 'Office', 'a console renamed in Manage shows its name')

-- the 2x2 car rides as one: its first tile moves, the others follow
local big1 = bigTiles[1]
local startZ = big1.loc.z
piece('WC_Elevator_CallConsole', 'Big_Call_2', 300000 + 700, 0, 1768, 0, { USE, DOWN, MANAGE })
scan()
use(UP, big); ride(6)
check(near(big1.loc.z - startZ, 768 - 2.0) and near(bigTiles[2].loc.z, big1.loc.z), 'the 2x2 car rides up as one')
DF.pick(big, 'atreides-rooftop')
check(meshOf(big1) == 'SM_Env_PB_Atre_Outpost_Rooftop_02' and meshOf(bigTiles[4]) == 'SM_Env_PB_Atre_Outpost_Rooftop_02'
    and near(big1.loc.z, 1768 - 16.55) and near(bigTiles[3].loc.z, big1.loc.z), 'a 2x2 car changes all four tiles, flush (Atreides Rooftop: 16.55)')

-- the platform is dismantled: tiles hide; a new platform reuses them
platform.gone = true
scan()
check(tile.StaticMeshComponent.visible == false and logged('a platform is gone'), "a gone platform's car is hidden")
local count = spawned
piece('WC_Elevator_Lift1x1', 'Lift1x1_2', cellX - 150, cellY, 6976.75, 0, { USE, DOWN, MANAGE })
scan()
check(spawned == count and tile.StaticMeshComponent.visible == true, 'a new platform reuses the hidden tile')

-- NBS Settings: listed with its version and status, and a change made in the menu applies at once
check(shared['NBS/Settings/v1/mods'] == 'Elevator;' and shared['NBS/Settings/v1/Elevator/info']:find('"version":"' .. VERSION .. '"', 1, true)
    and shared['NBS/Settings/v1/Elevator/status']:find('"state":"on"', 1, true), 'listed in the NBS Settings menu, version and status')
local iniFile = os.tmpname()
writeFile(iniFile, (readFile('Elevator/mod.ini'):gsub('Speed=250', 'Speed=500'):gsub('CornerInset=110', 'CornerInset=150'):gsub('Rails=true', 'Rails=false')))
local bigBefore = at(big.model)
redirect['Elevator/mod.ini'] = iniFile
shared['NBS/Settings/v1/Elevator/request'] = 1
scan()
scan()
local bigAfter = at(big.model)
check(near(bigBefore.X, 300000 + 146, 0.05) and near(bigAfter.X, 300000 + 106, 0.05) and near(bigAfter.Y, 106, 0.05),
    "a new corner inset moves a car's console to its new corner spot at once (146 -> 106 cm from the cell's middle)")
check(logged('settings applied: .*car speed 500 cm/s, corner inset 150 cm') and shared['NBS/Settings/v1/Elevator/ack'] == 1
    and shared['NBS/Settings/v1/Elevator/reply']:find('complete', 1, true), 'a change in the NBS Settings menu applies at once')
local bigZ, heard, start = big1.loc.z, #sounds, now
use(DOWN, big); ride(768 / 500 + 0.05)
check(#sounds == heard + 1 and near(sounds[#sounds].at + 1.0 - start, 766 / 500, 1 / 60),
    'at 500 cm/s too, the sound starts 1 s before the stop (the timing follows the speed)')
check(near(big1.loc.z, bigZ - 768 + 2.0) and #sounds == heard + 1, 'the new speed is used at once (768 cm in about 1.5 s)')

-- bigger cars (0.12): a 3x5 platform in a building with a 3x5 shaft cut in the floor above. Its console stands at
-- the +X side of the shaft's middle cell facing +X (out of the car), so the console rule would put the car elsewhere:
-- the shaft wins, and the console stays as built, inside the car. The building's own origin is off the grid its tiles
-- are on, like the building objects in the user's base's second 100 m square (0.23 x 0.39 tiles off, 2026-12-02): the
-- grid comes from the tile under the platform.
local B2 = { x = 500000, y = 0, z = 1000 } -- a tile's middle
local inShaft = {}
for i = -3, 5 do
    for j = -3, 7 do
        local cut = i >= 0 and i <= 2 and j >= 0 and j <= 4
        if cut then inShaft[#inShaft + 1] = { X = B2.x + 512 * i, Y = 512 * j, Z = 1000 } -- its bottom floor
        else inShaft[#inShaft + 1] = { X = B2.x + 512 * i, Y = 512 * j, Z = 1384 } end   -- the floor above, cut
    end
end
local tower = register({ loc = { x = B2.x - 0.235 * 512, y = B2.y - 0.392 * 512, z = B2.z }, yaw = 0, world = world },
    'BP_DuneBuildingBase_C', 'BP_DuneBuildingBase_C_2')
-- the shaft's bottom floor under the platform is a big floor (5 x 5 tiles, its pivot on a tile corner), 1 cm over the
-- tiles: the grid comes from the tower's floor tiles, not from the big floor's pivot
tower.components = { component(tower, { classPath = '/Script/DuneSandbox.DuneInstancedBuildingComponent', instances = inShaft,
    StaticMesh = FLOOR }),
    component(tower, { classPath = '/Script/DuneSandbox.DuneInstancedBuildingComponent', StaticMesh = BIG_FLOOR,
        instances = { { X = B2.x + 512 + 256, Y = 1024 + 256, Z = 1001 } } }) }
local lift3x5 = piece('WC_Elevator_Lift3x5', 'Lift3x5_1', B2.x + 512 + 214, 1024, 1000, -90, { USE, DOWN, MANAGE })
local beforeBig = spawned
scan()
local shaftTiles = {}
for k = beforeBig + 1, spawned do shaftTiles[#shaftTiles + 1] = byPath['/Game/Test/World.World:PersistentLevel.StaticMeshActor_' .. k] end
local inside = true
for _, t in ipairs(shaftTiles) do
    inside = inside and t.loc.x > B2.x - 256 and t.loc.x < B2.x + 3 * 512 - 256 and t.loc.y > -256 and t.loc.y < 5 * 512 - 256
end
check(spawned - beforeBig == 15 and inside and logged('3x5 car at 500512 1024 1002, Observer Floor tiles, on the building grid, fits its shaft'),
    'a 3x5 car: 15 tiles filling the 3x5 shaft cut above it, its middle the shaft\'s')
check(near(at(lift3x5.model).X, B2.x + 512 + 214) and near(at(lift3x5.model).Y, 1024) and near(lift3x5.model.cyaw, 270),
    'its console as built: the +X side of its cell, facing +X (inside the car: the shaft decided)')
-- the same platform with no building around: the console rule. Its console is at the +X+Y corner of its cell, facing
-- +Y: a 3x4 runs 4 along +Y (the way it faces) and goes -X across (away from the console's corner)
local lift3x4 = piece('WC_Elevator_Lift3x4', 'Lift3x4_1', 700000, 0, 1000, 0, { USE, DOWN, MANAGE })
beforeBig = spawned
scan()
check(spawned - beforeBig == 12 and logged('3x4 car at 699488 768 1002, Observer Floor tiles, not on a grid %(no building nearby%), placed by its console'),
    "a 3x4 car with no building: 12 tiles, placed by its console (its cell a corner of the car, 4 long the way it faces)")
-- a call console beside the 3x5 car's long side, a floor up: in its shaft; a vehicle at its far end rides along
local call3x5 = piece('WC_Elevator_CallConsole', 'Call3x5_2', B2.x + 3 * 512 - 100, 2048, 1384, 0, { USE, DOWN, MANAGE })
local crawler = vehicle('BP_SandCrawler_C_1', B2.x + 512, 2048 + 200, 1002 + 256)
scan()
use(UP, lift3x5); ride(1.6)
check(near(crawler.loc.z, 1384 + 256, 0.01) and near(crawler.loc.y, 2048 + 200) and logged('car: up to 1st Floor %(floor 2 of 2%), carrying 1 vehicle'),
    'a console beside its long side is a floor of its shaft, and a vehicle at its far end rides up with it')

check(readFile(parkedFile):find('\n1384.00 500726.00 1024.00 1000.00\n', 1, true),
    'where a car stops is written down at once (parked.txt: its height, where its platform stands)')

-- a new world: cars are forgotten without touching them, leftover tiles (any style) taken back. Each car comes back
-- where it last stopped, once that floor is found: here the 3x5's 1st Floor console streams in a scan late.
call3x5.bHidden = true
world.addr = 0xCAFE
scan()
check(logged('took back ' .. spawned .. ' hidden car tile'), 'a world change takes back every car tile, whatever its style')
check(near(at(lift3x5.model).Z, 1002 + 1.4) and not logged('car back at'), 'until its floor is found, the car waits at its platform')
call3x5.bHidden = nil
scan()
local function tilesOfShaft()
    local list = {}
    for k = 1, spawned do
        local t = byPath['/Game/Test/World.World:PersistentLevel.StaticMeshActor_' .. k]
        if t and t.visible ~= false and t.loc.x > B2.x - 256 and t.loc.x < B2.x + 1280 and t.loc.y > -256 and t.loc.y < 2304 then
            list[#list + 1] = t
        end
    end
    return list
end
local up = true
for _, t in ipairs(tilesOfShaft()) do up = up and t.loc.z > 1300 end
check(near(at(lift3x5.model).Z, 1384 + 1.4) and #tilesOfShaft() == 15 and up
    and logged('car back at 1st Floor, where it last stopped'),
    'a reloaded world: the car comes back where it last stopped (its 15 tiles and its console), once its floor is found')
-- the floor it stopped at is gone (its console dismantled): looked for 10 scans, then the car stays at its platform
call3x5.bHidden = true
world.addr = 0xBEEF
for _ = 1, 9 do scan() end
check(not logged('not in its shaft any more'), 'its floor is looked for during 10 scans')
scan()
check(near(at(lift3x5.model).Z, 1002 + 1.4) and logged('the floor the car last stopped at is not in its shaft any more: it stays at its platform'),
    'a floor that is gone: the car stays at its platform')
call3x5.bHidden = nil

-- a base of squares and triangles (2026-12-09): one building whose squares stand at their own angles, 30 degrees apart
-- (each its own grid), and whose first tile-sized piece is far away and off every square's grid. The platform's car
-- is the square under it, turned as that square is: the grid is the piece under the platform, not the building's.
local MIX = { x = 800000, y = 0, z = 1000 }
local mix = register({ loc = { x = MIX.x, y = MIX.y, z = MIX.z }, yaw = 0, world = world }, 'BP_DuneBuildingBase_C', 'BP_DuneBuildingBase_C_3')
local C2 = { x = MIX.x + 600, y = 400 } -- a square turned 30 degrees, 7 m from the first
mix.components = {
    component(mix, { classPath = '/Script/DuneSandbox.DuneInstancedBuildingComponent', StaticMesh = FLOOR,
        instances = { { X = MIX.x - 6000 + 137, Y = 4000 + 211, Z = 1000 } } }),
    component(mix, { classPath = '/Script/DuneSandbox.DuneInstancedBuildingComponent', StaticMesh = SMUG_FOUNDATION,
        instances = { { X = MIX.x, Y = MIX.y, Z = 1000 }, { X = C2.x, Y = C2.y, Z = 1000, yaw = 30 } } }),
}
local function turned(dx, dy, yaw) -- (dx, dy) turned by yaw degrees
    local r = math.rad(yaw)
    return dx * math.cos(r) - dy * math.sin(r), dx * math.sin(r) + dy * math.cos(r)
end
local ox, oy = turned(-143, -143, 30)
local onFirst = piece('WC_Elevator_Lift1x1', 'Lift1x1_mix1', MIX.x - 143, MIX.y - 143, 1000, 0, { USE, DOWN, MANAGE })
local onTurned = piece('WC_Elevator_Lift1x1', 'Lift1x1_mix2', C2.x + ox, C2.y + oy, 1000, 30, { USE, DOWN, MANAGE })
local beforeMix = spawned
scan()
local mixTiles = {}
for k = beforeMix + 1, spawned do mixTiles[#mixTiles + 1] = byPath['/Game/Test/World.World:PersistentLevel.StaticMeshActor_' .. k] end
check(#mixTiles == 2 and near(mixTiles[1].loc.x, MIX.x, 0.5) and near(mixTiles[1].loc.y, MIX.y, 0.5)
    and near(mixTiles[1].yaw % 360, 0, 0.01), 'a 1x1 car goes on the square under its platform, though the building\'s first tile is far off')
check(near(mixTiles[2].loc.x, C2.x, 0.5) and near(mixTiles[2].loc.y, C2.y, 0.5) and near(mixTiles[2].yaw % 360, 30, 0.01),
    'on a square turned 30 degrees from its building, the car is turned with the square')

do -- its own scope: the main chunk is at Lua's limit of 200 locals
-- ---- cars of triangles (1.1) ---------------------------------------------------------------------------------------
-- Hand-checkable triangle floors: a wedge at yaw 0 has its apex toward -Y, its base 147.8 cm from its middle toward +Y;
-- the three triangles across its edges are 295.6 cm away (across the base: straight +Y; across the other two: 256 cm
-- along X and 147.8 toward -Y), each turned half a turn.
local WEDGE = wedgeMesh('SM_Env_PB_Choam_Level2_FoundationWedge', 509)
local R2 = 295.6
local function triangleBuilding(name, x, y, z, extra)
    local b = register({ loc = { x = x, y = y, z = z }, yaw = 0, world = world }, 'BP_DuneBuildingBase_C', name)
    local list = { { X = x, Y = y, Z = z, yaw = 0 }, { X = x, Y = y + R2, Z = z, yaw = 180 },
        { X = x - 256, Y = y - 147.8, Z = z, yaw = 180 }, { X = x + 256, Y = y - 147.8, Z = z, yaw = 180 } }
    b.components = { component(b, { classPath = '/Script/DuneSandbox.DuneInstancedBuildingComponent', StaticMesh = WEDGE, instances = list }) }
    for _, c in ipairs(extra or {}) do b.components[#b.components + 1] = c end
    return b
end
local function newTilesSince(before)
    local list = {}
    for k = before + 1, spawned do list[#list + 1] = byPath['/Game/Test/World.World:PersistentLevel.StaticMeshActor_' .. k] end
    return list
end
local function hasTileAt(tiles, x, y, yaw)
    for _, t in ipairs(tiles) do
        if near(t.loc.x, x, 0.1) and near(t.loc.y, y, 0.1) and near((t.yaw - yaw + 180) % 360 - 180, 0, 0.01) then return true end
    end
    return false
end
local TX = 900000

-- A console on a triangle floor snaps to one of the triangle's 3 corners (no edge middles): D from its middle toward the
-- corner, D = 2 x inradius - inset x sqrt 2 (the settings test above set the corner inset to 150)
local D = 512 / math.sqrt(3) - 150 * math.sqrt(2)
local COS30, SIN30 = math.cos(math.rad(30)), math.sin(math.rad(30))
-- 1 triangle: the car is the triangle under the platform; its console stands at the corner nearest the platform (the
-- one on the right of the base, here), turned to the nearest 30 degrees of the triangle
triangleBuilding('Tri_1', TX, 0, 1000)
local lift1T = piece('WC_Elevator_Lift1T', 'Lift1T_1', TX + 4, 100, 1000, 20, { USE, DOWN, MANAGE })
local before = spawned
scan()
local t1tiles = newTilesSince(before)
check(#t1tiles == 1 and meshOf(t1tiles[1]) == 'SM_MTX_Env_PB_Neut_DesertMechanic_FloorWedge' and hasTileAt(t1tiles, TX, 0, 0)
    and near(t1tiles[1].loc.z, 1000 + 2.0 - 1.85), 'a 1-triangle car: one Duneman Triangle Floor tile (the default), on the triangle under the platform, turned like it')
check(logged('1%-triangle car at 900000 0 1002, Duneman Triangle Floor tiles, on its triangle floor'), 'it says so in the log')
check(near(at(lift1T.model).X, TX + D * COS30, 0.1) and near(at(lift1T.model).Y, D * SIN30, 0.1) and near(lift1T.model.cyaw, 30),
    "its console: the corner of the triangle on the right of its base (not the middle of the base), turned to 30 degrees")

-- A 2 or 4 triangles car grows away from the corner its console stands at, whichever way the console faces (floors.triAway:
-- the corner is the car's corner). Each case: a triangle building at x, a platform at (x + dx, dy) turned to yaw, the tiles
-- it gets (the first is the platform's)
local function carAt(tag, x, row, dx, dy, yaw)
    triangleBuilding('Tri_' .. tag, x, 0, 1000)
    piece(row, 'Lift_' .. tag, x + dx, dy, 1000, yaw, { USE, DOWN, MANAGE })
    local before = spawned
    scan()
    return newTilesSince(before)
end
local TX2 = TX + 10000
do -- 2 triangles, the console at the apex corner (90 cm toward -Y): the car is the triangle and the one across the base
    local tiles = carAt('2a', TX2, 'WC_Elevator_Lift2T', 3, -90, 0)
    check(#tiles == 2 and hasTileAt(tiles, TX2, 0, 0) and hasTileAt(tiles, TX2, R2, 180) and tiles[2].parentActor == tiles[1],
        "a 2-triangle car, its console at the apex corner: the platform's triangle and the one across the base, away from the corner; the second rides on the first")
    check(logged(('2%%-triangle car at %d 148 1002, Duneman Triangle Floor tiles, on its triangle floor, grows away from its console\'s corner %%(no shaft found%%)'):format(TX2)),
        'the log says it grows away from the console\'s corner')
end
do -- the same corner, the console facing the other way (yaw 180): the same car
    local tiles = carAt('2o', TX2 + 1500, 'WC_Elevator_Lift2T', 3, -90, 180)
    check(#tiles == 2 and hasTileAt(tiles, TX2 + 1500, 0, 0) and hasTileAt(tiles, TX2 + 1500, R2, 180),
        'the same corner, the console facing the other way: the same car')
end
do -- the corner on the right of the base (30 degrees): away from it is across edge 1 (toward -X, -Y)
    local x = TX2 + 3000
    local tiles = carAt('2b', x, 'WC_Elevator_Lift2T', D * COS30 + 4, D * SIN30 - 3, 90)
    check(#tiles == 2 and hasTileAt(tiles, x, 0, 0) and hasTileAt(tiles, x - 256, -147.8, 180),
        'a console at the corner on the right of the base: the car grows away from it, across the opposite edge')
end
do -- the middle of an edge is not a spot: a console placed at the middle of the base snaps to the corner on its right
    local x = TX2 + 4500
    local tiles = carAt('2c', x, 'WC_Elevator_Lift2T', 3, 100, 0)
    check(#tiles == 2 and hasTileAt(tiles, x, 0, 0) and hasTileAt(tiles, x - 256, -147.8, 180),
        'a console placed at the middle of an edge snaps to a corner (the nearest, on its right of the base), and the car grows away from it')
end
-- 4 triangles, the console at the apex corner: the big triangle has its corner there, whichever way the console faces: the
-- platform's triangle is the corner triangle, the middle one the triangle across the base
local TX3 = TX2 + 6000
do
    local tiles = carAt('4a', TX3, 'WC_Elevator_Lift4T', 3, -90, 0)
    check(#tiles == 4 and hasTileAt(tiles, TX3, 0, 0) and hasTileAt(tiles, TX3, R2, 180) and hasTileAt(tiles, TX3 - 256, 443.4, 0)
        and hasTileAt(tiles, TX3 + 256, 443.4, 0), 'a 4-triangle car, its console at a corner of its triangle: the corner of the car, a triangle twice as big')
    check(logged(('4%%-triangle car at %d 296 1002'):format(TX3)), "its middle is the big triangle's")
end
do -- the same corner facing the other way (yaw 180): the same car
    local x = TX3 + 1500
    local tiles = carAt('4b', x, 'WC_Elevator_Lift4T', 3, -90, 180)
    check(#tiles == 4 and hasTileAt(tiles, x, 0, 0) and hasTileAt(tiles, x, R2, 180) and hasTileAt(tiles, x - 256, 443.4, 0)
        and hasTileAt(tiles, x + 256, 443.4, 0), "a corner console facing the other way: the same car, still at the car's corner")
end
do -- the corner on the right of the base: the middle triangle is the one across edge 1, the car runs toward -X
    local x = TX3 + 3000
    local tiles = carAt('4c', x, 'WC_Elevator_Lift4T', D * COS30 + 4, D * SIN30 - 3, 270)
    check(#tiles == 4 and hasTileAt(tiles, x, 0, 0) and hasTileAt(tiles, x - 256, -147.8, 180) and hasTileAt(tiles, x - 256, -443.4, 0)
        and hasTileAt(tiles, x - 512, 0, 0), 'a 4-triangle car, its console at the corner on the right of the base: the car grows away from it')
end
do -- the corner on the left of the base: across edge 2, the car runs toward +X
    local x = TX3 + 4500
    local tiles = carAt('4d', x, 'WC_Elevator_Lift4T', -D * COS30 - 4, D * SIN30 - 3, 30)
    check(#tiles == 4 and hasTileAt(tiles, x, 0, 0) and hasTileAt(tiles, x + 256, -147.8, 180) and hasTileAt(tiles, x + 256, -443.4, 0)
        and hasTileAt(tiles, x + 512, 0, 0), 'the corner on the left of the base: the car grows away from it, the other way')
end

-- the floors above decide when they are cut open: floors over two of the three neighbours leave the one across the
-- base, whichever way the console faces (spot 3, yaw 120, faces edge 1)
local TX4 = TX3 + 6000
local above = component(nil, { classPath = '/Script/DuneSandbox.DuneInstancedBuildingComponent', StaticMesh = WEDGE,
    instances = { { X = TX4 - 256, Y = -147.8, Z = 1768, yaw = 180 }, { X = TX4 + 256, Y = -147.8, Z = 1768, yaw = 180 } } })
local shaftBuilding = triangleBuilding('Tri_4', TX4, 0, 1000)
above.owner = shaftBuilding
shaftBuilding.components[#shaftBuilding.components + 1] = above
local lift2Ts = piece('WC_Elevator_Lift2T', 'Lift2T_3', TX4 - 90, -50, 1000, 120, { USE, DOWN, MANAGE })
before = spawned
scan()
local tsTiles = newTilesSince(before)
check(#tsTiles == 2 and hasTileAt(tsTiles, TX4, 0, 0) and hasTileAt(tsTiles, TX4, R2, 180)
    and logged(('2%%-triangle car at %d 148 1002, Duneman Triangle Floor tiles, on its triangle floor, fits its shaft'):format(TX4)),
    'floors above two neighbours: the car goes under the opening, though its console faces another edge')

-- The build preview shows the car (a ghost) before the platform is built. It asks main.lua's `car` for the tiles the car
-- would have with the console at the spot `target` gives, and the scan then builds that very car when the piece is built
-- there: one planner, the grid found from the spot the same way. Each case: the building, the aim and yaw the player gives,
-- the piece built at the steered spot, and the tiles the scan puts under it (mesh, place, height), which must be the ones shown.
do
    check(previewOpts and previewOpts.grid and previewOpts.target and previewOpts.car and previewOpts.ghost and previewOpts.epoch,
        'main.lua hands the build preview its grid, target, car, ghost and epoch')
    local function previewed(tag, kind, row, aimX, aimY, yaw, how, offX, offY)
        local aim = { x = aimX, y = aimY, z = 1000 }
        local frame = previewOpts.grid(aim, pawn, {})
        local spot = previewOpts.target(kind, aim, frame, yaw)
        local shown, plan = previewOpts.car(row, { x = spot.x, y = spot.y, z = 1000, yaw = spot.yaw }, pawn, {})
        local epoch = previewOpts.epoch()
        -- built where the game puts it: the spot, or (offX, offY) off it when the player clicks while the preview still glides
        piece(row, 'Preview_' .. tag, spot.x + (offX or 0), spot.y + (offY or 0), 1000, spot.yaw, { USE, DOWN, MANAGE })
        local before = spawned
        scan()
        local tiles = newTilesSince(before)
        local same = shown ~= nil and #tiles == #shown and plan.how == how
        for _, t in ipairs(shown or {}) do
            same = same and hasTileAt(tiles, t.x, t.y, t.yaw)
            for _, built in ipairs(tiles) do
                if near(built.loc.x, t.x, 0.1) and near(built.loc.y, t.y, 0.1) then
                    same = same and near(built.loc.z, t.z, 0.01) and meshOf(built) == t.mesh:match('%.([^.]+)$')
                end
            end
        end
        check(same, tag .. ': the ghost is the car the scan builds (' .. #(shown or {}) .. ' tiles, ' .. tostring(plan and plan.how) .. ')')
        check(previewOpts.epoch() ~= epoch, tag .. ': building the platform changes the preview\'s epoch')
        check(previewOpts.car(row, { x = spot.x, y = spot.y, z = 1000, yaw = spot.yaw }, pawn, {}) == nil,
            tag .. ': no ghost where the car stands already')
        check(previewOpts.car(row, { x = spot.x, y = spot.y, z = 1400, yaw = spot.yaw }, pawn, {}) ~= nil,
            tag .. ': a platform on another level, over the same place, is not that car')
        return plan, tiles
    end
    local TXP = TX4 + 100000 -- clear of the buildings the tests below use
    triangleBuilding('Tri_P1', TXP, 0, 1000)
    previewed('1 triangle', 'triangle', 'WC_Elevator_Lift1T', TXP + 4, 100, 20, nil)
    triangleBuilding('Tri_P2', TXP + 1500, 0, 1000)
    previewed('2 triangles, away from the corner', 'triangle', 'WC_Elevator_Lift2T', TXP + 1500 + 3, -90, 0, "grows away from its console's corner (no shaft found)")
    triangleBuilding('Tri_P4', TXP + 3000, 0, 1000)
    do
        local plan4 = previewed('4 triangles, away from the corner', 'triangle', 'WC_Elevator_Lift4T', TXP + 3000 + D * COS30 + 4, D * SIN30 - 3, 270,
            "grows away from its console's corner (no shaft found)")
        check(#plan4.tris == 4 and plan4.hx > 0 and plan4.mount and plan4.where == 'on its triangle floor', 'a plan carries the car\'s triangles, size, console mount and where')
        local openAbove = component(nil, { classPath = '/Script/DuneSandbox.DuneInstancedBuildingComponent', StaticMesh = WEDGE,
            instances = { { X = TXP + 4500 - 256, Y = -147.8, Z = 1768, yaw = 180 }, { X = TXP + 4500 + 256, Y = -147.8, Z = 1768, yaw = 180 } } })
        local withOpening = triangleBuilding('Tri_P3', TXP + 4500, 0, 1000)
        openAbove.owner = withOpening
        withOpening.components[#withOpening.components + 1] = openAbove
        previewed('2 triangles, under the opening', 'triangle', 'WC_Elevator_Lift2T', TXP + 4500 - 90, -50, 120, 'fits its shaft')
    end
    triangleBuilding('Tri_P5', TXP + 6000, 0, 1000)
    previewed('2 triangles, built 35 cm off the spot (a click while the preview glides)', 'triangle', 'WC_Elevator_Lift2T', TXP + 6000 + 3, -90, 0,
        "grows away from its console's corner (no shaft found)", 35, 0)
    do -- the floors above are read once for an area, not at every spot (a read costs ~13 ms in game), and again after 4 seconds
        local reads, real = 0, FindAllOf
        FindAllOf = function(class, ...) -- (only the reads game.floorsAbove makes: game.grid reads the buildings too when its look down misses)
            if class == 'BP_DuneBuildingBase_C' and debug.getinfo(2, 'n').name == 'floorsAbove' then reads = reads + 1 end
            return real(class, ...)
        end
        local XC = TXP + 20000
        triangleBuilding('Tri_C1', XC, 0, 1000)
        triangleBuilding('Tri_C2', XC + 4000, 0, 1000)
        local function ask(x, y) return previewOpts.car('WC_Elevator_Lift2T', { x = x, y = y, z = 1000, yaw = 0 }, pawn, {}) end
        check(ask(XC + 3, -90) ~= nil, 'a ghost for a 2-triangle car on a triangle floor')
        local first = reads
        check(first >= 1, 'it read the buildings')
        ask(XC + 3, -80) ask(XC + 40, -90) ask(XC + 3, -90)
        check(reads == first, 'more spots in the same area: no new read of the floors above')
        ask(XC + 4003, -90)
        check(reads > first, 'a spot beyond the area read: a new read')
        local second = reads
        ask(XC + 4003, -80)
        check(reads == second, 'and that is kept in turn')
        now = now + 5
        ask(XC + 4003, -70)
        check(reads > second, 'after 4 seconds the floors are read again (a floor may have been built above)')
        -- the crosshair moves over a console's top and sides: the spot's height changes from frame to frame, and the list read
        -- once answers for each height as a fresh read there would (floors 100 to 1600 cm above; here they stand 120 above)
        local XZ = TXP + 50000
        local zBuilding = triangleBuilding('Tri_Z', XZ, 0, 1000)
        local zAbove = component(nil, { classPath = '/Script/DuneSandbox.DuneInstancedBuildingComponent', StaticMesh = WEDGE,
            instances = { { X = XZ - 256, Y = -147.8, Z = 1120, yaw = 180 }, { X = XZ + 256, Y = -147.8, Z = 1120, yaw = 180 } } })
        zAbove.owner = zBuilding
        zBuilding.components[#zBuilding.components + 1] = zAbove
        local function howAt(z)
            local _, plan = previewOpts.car('WC_Elevator_Lift2T', { x = XZ - 90, y = -50, z = z, yaw = 120 }, pawn, {})
            return plan.how
        end
        now = now + 5 -- (the cache of the cases above has expired)
        check(howAt(1000) == 'fits its shaft', 'floors 120 cm above the spot: the opening is found')
        local readAt = reads
        check(howAt(1050) ~= 'fits its shaft', 'the spot 50 cm higher: the floors are 70 cm above it, out of the band, as a fresh read would say')
        check(howAt(1010) == 'fits its shaft' and howAt(1019) == 'fits its shaft' and howAt(1021) ~= 'fits its shaft'
            and howAt(1250) ~= 'fits its shaft' and howAt(1000) == 'fits its shaft',
            'heights within 3 m, down to the band\'s edge (101 cm above: in, 99 cm: out): each answered by its own height')
        check(reads == readAt, 'and none of them read the floors again')
        howAt(1400)
        check(reads > readAt, 'a height more than 3 m from the read: a new read')
        FindAllOf = real
    end
    check(previewOpts.car('WC_Elevator_CallConsole', { x = TXP, y = 0, z = 1000, yaw = 0 }, pawn, {}) == nil, 'a call console has no car ghost')
    -- squares: the ghost is the car the scan builds, in a 2x2 shaft cut in the floor above, with no shaft to go by (a lone floor
    -- tile), a 1x1, and in a 3x3 shaft with walls and pillars around it (the pieces the shaft is told from)
    local function floorsAt(name, x0, list, extra)
        local b = register({ loc = { x = x0, y = 0, z = 1000 }, yaw = 0, world = world }, 'BP_DuneBuildingBase_C', name)
        b.components = { component(b, { classPath = '/Script/DuneSandbox.DuneInstancedBuildingComponent', StaticMesh = FLOOR, instances = list }) }
        for _, c in ipairs(extra or {}) do b.components[#b.components + 1] = c end
    end
    local function shaftOf(x0, w, l)
        local list = {}
        for i = -2, w + 1 do
            for j = -2, l + 1 do
                local cut = i >= 0 and i < w and j >= 0 and j < l
                list[#list + 1] = { X = x0 + 512 * i, Y = 512 * j, Z = cut and 1000 or 1384 }
            end
        end
        return list
    end
    local XS = TXP + 8000
    floorsAt('Floors_P1', XS, shaftOf(XS, 2, 2))
    previewed('2x2, in its shaft', 'platform', 'WC_Elevator_Lift2x2', XS + 512 + 214, 0, -90, 'fits its shaft')
    floorsAt('Floors_P1b', XS + 3000, shaftOf(XS + 3000, 2, 2))
    previewed('2x2, built 35 cm off the spot', 'platform', 'WC_Elevator_Lift2x2', XS + 3000 + 512 + 214, 0, -90, 'fits its shaft', 35, 0)
    floorsAt('Floors_P2', XS + 6000, { { X = XS + 6000, Y = 0, Z = 1000 } })
    previewed('3x4, no shaft', 'platform', 'WC_Elevator_Lift3x4', XS + 6000 + 214, 0, -90, 'placed by its console (no shaft found)')
    floorsAt('Floors_P3', XS + 9000, { { X = XS + 9000, Y = 0, Z = 1000 } })
    previewed('1x1', 'platform', 'WC_Elevator_Lift1x1', XS + 9000 + 100, 50, 30, nil)
    -- a square turned 30 degrees off its building's grid, as in a base of squares and triangles (the user's base): its own angle
    floorsAt('Floors_P3b', XS + 10500, { { X = XS + 10500, Y = 0, Z = 1000, yaw = 30 } })
    local _, turned = previewed('3x4, on a square turned 30 degrees off its building', 'platform', 'WC_Elevator_Lift3x4', XS + 10500 + 100, 50, 60, 'placed by its console (no shaft found)')
    check(#turned == 12 and near((turned[1].yaw - 30 + 180) % 360 - 180, 0, 0.01), 'its tiles stand at the square\'s own angle, 30 degrees')
    do
        local XW = XS + 12000
        -- the shaft's outline at the platform's level: a wall on every edge, a pillar on every corner (their own functions: the
        -- main chunk is at Lua's limit of 200 locals)
        local function outline(mesh, spots, x0)
            local list = {}
            for _, e in ipairs(spots) do list[#list + 1] = { X = x0 + 512 * e[1], Y = 512 * e[2], Z = 1000 } end
            return component(nil, { classPath = '/Script/DuneSandbox.DuneInstancedBuildingComponent', StaticMesh = mesh, instances = list })
        end
        floorsAt('Floors_P4', XW, shaftOf(XW, 3, 3), {
            outline(boxMesh('SM_Test_Wall', 512, 30), { { -0.5, 0 }, { -0.5, 1 }, { -0.5, 2 }, { 2.5, 0 }, { 2.5, 1 }, { 2.5, 2 },
                { 0, -0.5 }, { 1, -0.5 }, { 2, -0.5 }, { 0, 2.5 }, { 1, 2.5 }, { 2, 2.5 } }, XW),
            outline(boxMesh('SM_Test_Pillar', 40, 40), { { -0.5, -0.5 }, { -0.5, 2.5 }, { 2.5, -0.5 }, { 2.5, 2.5 } }, XW) })
        previewed('3x3, in a shaft with walls and pillars', 'platform', 'WC_Elevator_Lift3x3', XW + 512 + 214, 512, -90, 'fits its shaft')
    end
    do -- the squares' shaft pieces are read once for an area too (~19 ms in game), and answered for each height as a fresh read would
        local reads, real = 0, FindAllOf
        FindAllOf = function(class, ...) -- (only the reads game.shaftInstances makes)
            if class == 'BP_DuneBuildingBase_C' and debug.getinfo(2, 'n').name == 'shaftInstances' then reads = reads + 1 end
            return real(class, ...)
        end
        local XQ = XS + 20000
        floorsAt('Floors_Q1', XQ, shaftOf(XQ, 2, 2))
        floorsAt('Floors_Q2', XQ + 8000, shaftOf(XQ + 8000, 2, 2))
        local function ask(x, y, z)
            local tiles, plan = previewOpts.car('WC_Elevator_Lift2x2', { x = x, y = y, z = z or 1000, yaw = -90 }, pawn, {})
            return tiles, plan and plan.how
        end
        now = now + 5 -- (the caches of the cases above have expired)
        check(select(2, ask(XQ + 512 + 214, 0)) == 'fits its shaft', 'a 2x2 ghost in its shaft')
        local first = reads
        ask(XQ + 512 + 214, 10) ask(XQ + 512 + 200, 0) ask(XQ + 512 + 214, 0, 1010)
        check(first >= 1 and reads == first, 'more spots and heights in the area: the shaft pieces are not read again')
        -- the floors above the shaft stand 384 cm over the bottom ones: they count from 100 cm above the spot, so a spot at 1283
        -- (101 below them) sees a shaft and one at 1285 (99) does not, from the same list
        check(select(2, ask(XQ + 512 + 214, 0, 1283)) == 'fits its shaft' and select(2, ask(XQ + 512 + 214, 0, 1285)) ~= 'fits its shaft',
            'heights up to the band edge: each answered by its own height')
        check(reads == first, 'and from the same read')
        ask(XQ + 8000 + 512 + 214, 0)
        check(reads > first, 'a spot beyond the area read: a new read')
        local second = reads
        now = now + 5
        ask(XQ + 8000 + 512 + 214, 10)
        check(reads > second, 'after 4 seconds the pieces are read again')
        FindAllOf = real
    end
end

-- a call console on the floor above, on a triangle floor: it snaps to the triangle's own corners, and calls the car. That
-- triangle (yaw 180) has its base toward -Y: its corner nearest this console is the one at 330 degrees of the plan
local callT = piece('WC_Elevator_CallConsole', 'CallT_1', TX4 - 256 + 15, -147.8 - 95, 1768, 15, { USE, DOWN, MANAGE })
scan()
check(near(at(callT.model).X, TX4 - 256 + D * math.cos(math.rad(330)), 0.1) and near(at(callT.model).Y, -147.8 + D * math.sin(math.rad(330)), 0.1)
    and near(callT.model.cyaw, 30),
    "a call console on a triangle floor goes to the nearest of that triangle's 3 corners, turned to 30 degrees of it")
check(header(callT) == '1st Floor' and header(lift2Ts):find('^Elevator %(Base%)\n2   1st Floor\n1   Base'),
    'it belongs to the triangle car\'s shaft (distance beside the car, not its middle), and the car lists both floors')
-- a vehicle on the car's second triangle rides; one beside the car, within a circle around it but off its triangles, does not
local onSecond = vehicle('Trike_on', TX4, R2, 1002 + 150)
local offCar = vehicle('Trike_off', TX4 + 230, 500, 1002 + 150)
scan()
use(CALL, callT); ride(6)
check(near(tsTiles[1].loc.z, 1768 - 1.85, 0.01) and logged('car called to 1st Floor'), 'the car rides up to the floor of the call console on a triangle floor')
check(near(onSecond.loc.z, 1002 + 150 + 766, 0.1) and near(offCar.loc.z, 1002 + 150, 0.01),
    'a vehicle on one of its triangles rides along; one off them, inside the car\'s bounding circle, stays')

-- hold E: the styles of its own shape, the one picked kept in tiles.txt
use(TILES, lift1T)
check(#DF.asked.groups[1].items == 13 and DF.asked.groups[1].items[2].name == 'Atreides\nTriangle Rooftop', 'hold E on a triangle car: the 13 triangle tiles')
DF.pick(lift1T, 'atreides-triangle-rooftop')
check(meshOf(t1tiles[1]) == 'SM_Env_PB_Atre_Outpost_RoofTopWedge' and logged('tiles: Atreides Triangle Rooftop')
    and readFile(tilesFile):find('atreides%-triangle%-rooftop 900004%.00 100%.00 1000%.00'),
    'the triangle tiles picked, saved by where its platform stands')
check(near(t1tiles[1].loc.z, 1002 - 15.11, 0.01), "the new tiles' walk surface (15.11 over the pivot) stays level with the floor")
do -- the console's tile line names the triangle tiles (it said Observer Floor, the square default, for every triangle car)
    local self, line = look(TILES, lift1T)
    check(hooks[CAN](self) == true and line.m_DisplayName:ToString() == 'Change tiles (Atreides Triangle Rooftop)', 'the tile line of a triangle car names its triangle tiles')
end

-- no triangle floor under a triangle platform: a triangle on its cell, its apex the way the console faces
local TX5 = TX4 + 3000
local sq = register({ loc = { x = TX5, y = 0, z = 1000 }, yaw = 0, world = world }, 'BP_DuneBuildingBase_C', 'Tri_5')
sq.components = { component(sq, { classPath = '/Script/DuneSandbox.DuneInstancedBuildingComponent', StaticMesh = FLOOR,
    instances = { { X = TX5, Y = 0, Z = 1000 } } }) }
piece('WC_Elevator_Lift1T', 'Lift1T_2', TX5 + 100, 50, 1000, 40, { USE, DOWN, MANAGE })
before = spawned
scan()
local sqTiles = newTilesSince(before)
check(#sqTiles == 1 and hasTileAt(sqTiles, TX5, 0, 210) and logged(('1%%-triangle car at %d 0 1002, Duneman Triangle Floor tiles, not on a triangle floor'):format(TX5)),
    'a triangle platform on a square floor: a triangle on that cell, its apex the way the console faces (30 + 180)')

-- a call console on a triangle floor beside a SQUARE car keeps going by that car's grid, as before 1.1 (the car's cell
-- spots; the corner inset is the 150 the settings test above set)
local TX6 = TX5 + 3000
local sq6 = register({ loc = { x = TX6, y = 0, z = 1000 }, yaw = 0, world = world }, 'BP_DuneBuildingBase_C', 'Sq_6')
sq6.components = { component(sq6, { classPath = '/Script/DuneSandbox.DuneInstancedBuildingComponent', StaticMesh = FLOOR,
    instances = { { X = TX6, Y = 0, Z = 1000 } } }) }
triangleBuilding('Tri_6', TX6 + 700, 0, 1000)
piece('WC_Elevator_Lift1x1', 'Lift1x1_6', TX6 + 100, 50, 1000, 0, { USE, DOWN, MANAGE })
local besideSq = piece('WC_Elevator_CallConsole', 'CallT_6', TX6 + 700 + 10, 20, 1000, 15, { USE, DOWN, MANAGE })
scan()
local floorsMod = dofile('Elevator/Scripts/floors.lua')
floorsMod.CORNER_IN = 150
local sqSpot = floorsMod.consoleSpot({ x = TX6 + 710, y = 20 }, 15, { x = TX6, y = 0, yaw = 0 }, 512, 256)
check(near(at(besideSq.model).X, sqSpot.x, 0.05) and near(at(besideSq.model).Y, sqSpot.y, 0.05) and near(besideSq.model.cyaw, sqSpot.yaw),
    "a call console on a triangle floor beside a square car: its cell's spot on the car's grid, as before")

-- styles: squares and triangles each in their own list
local styles_ = dofile('Elevator/Scripts/styles.lua')
check(styles_.get('observer-floor', 'triangle').id == 'duneman-triangle-floor' and styles_.get('smuggler-triangle-floor').id == 'observer-floor',
    'a style of the other shape gives the default of the shape')
check(#styles_.list('square') == 17 and #styles_.list('triangle') == 13, '17 square and 13 triangle styles')

-- ---- the variable platform (Elevator Platform (variable)) ------------------------------------------------------------
-- Its car takes the shape of the shaft around it (one tile when there is none) and keeps that shape until the platform is
-- demolished or moved: a shaft taken apart or changed after the car was built, a reloaded world, a Move cancelled change
-- nothing; a platform put down elsewhere reads the shaft there. (A function of its own: the chunk has no locals to spare.)
;(function()
    local ROW = 'WC_Elevator_LiftVariable'
    local SHAPES = redirect['Elevator/shapes.txt']
    local VX = 5000000 -- clear of every building above; each case has its own, 60000 cm from the next (buildings are read within 20000)
    local function count(pattern)
        local n = 0
        for _, l in ipairs(logs) do if l:find(pattern) then n = n + 1 end end
        return n
    end
    local function floorAt(list, x0, i, j, z) list[#list + 1] = { X = x0 + 512 * i, Y = 512 * j, Z = z } end
    -- a building of floor tiles on the lattice (x0 + 512 i, 512 j): the cells of `open` ({ i, j } each) are the shaft (a floor on
    -- the platform's level, none above), every other cell of the area around has a floor 384 cm above that level. Returns the
    -- instance list, so a case can change the shaft later.
    local function shaftBuilding(name, x0, open)
        local isOpen, mi, mj = {}, 0, 0
        for _, c in ipairs(open) do
            isOpen[c[1] .. ',' .. c[2]] = true
            mi, mj = math.max(mi, c[1]), math.max(mj, c[2])
        end
        local list = {}
        for i = -2, mi + 2 do
            for j = -2, mj + 2 do floorAt(list, x0, i, j, isOpen[i .. ',' .. j] and 1000 or 1384) end
        end
        local b = register({ loc = { x = x0, y = 0, z = 1000 }, yaw = 0, world = world }, 'BP_DuneBuildingBase_C', name)
        b.components = { component(b, { classPath = '/Script/DuneSandbox.DuneInstancedBuildingComponent', StaticMesh = FLOOR, instances = list }) }
        return list
    end
    local function rect(w, l)
        local cells = {}
        for i = 0, w - 1 do for j = 0, l - 1 do cells[#cells + 1] = { i, j } end end
        return cells
    end
    local function lift(name, x0, i, j, yaw) -- a variable platform in cell (i, j), a little off its middle
        return piece(ROW, name, x0 + 512 * i + 60, 512 * j + 40, 1000, yaw or 0, { USE, DOWN, MANAGE })
    end
    local function carTiles(x0) -- the car tiles shown over the building at x0
        local list = {}
        for _, t in ipairs(byClass['StaticMeshActor'] or {}) do
            if t.spawnedByMod and t.StaticMeshComponent.visible ~= false and t.loc.x > x0 - 1500 and t.loc.x < x0 + 12000
                and t.loc.y > -1500 and t.loc.y < 8000 then list[#list + 1] = t end
        end
        return list
    end
    local function hasCells(tiles, x0, cells) -- exactly one tile on each cell of the lattice, no other
        if #tiles ~= #cells then return false end
        for _, c in ipairs(cells) do
            if not hasTileAt(tiles, x0 + 512 * c[1], 512 * c[2], 0) then return false end
        end
        return true
    end
    local function firstOf(tiles) -- the tile that moves (the others ride on it)
        for _, t in ipairs(tiles) do if next(t.children or {}) then return t end end
        return tiles[1]
    end
    local function kept(x, y) -- the line of shapes.txt for the platform at (x, y), or nil
        return readFile(SHAPES):match('\n(%a+ ' .. string.format('%.2f %.2f', x, y):gsub('%.', '%%.') .. ' [^\n]*)')
    end

    -- a C of 7 squares, the platform in the middle of its back: one tile on each, the platform's the first one
    local X1 = VX
    local C = { { 0, 0 }, { 1, 0 }, { 2, 0 }, { 0, 1 }, { 0, 2 }, { 1, 2 }, { 2, 2 } }
    local floorsC = shaftBuilding('Var_C', X1, C)
    local liftC = lift('Var_C_lift', X1, 0, 1)
    scan()
    local tiles = carTiles(X1)
    check(hasCells(tiles, X1, C) and near(firstOf(tiles).loc.x, X1, 0.1) and near(firstOf(tiles).loc.y, 512, 0.1),
        'a variable platform in a C-shaped shaft: a tile on each of its 7 squares, the platform\'s the first')
    check(logged('7%-tile variable car at .-on the building grid, fits its shaft'), 'it says so in the log')
    check(kept(X1 + 60, 552) and kept(X1 + 60, 552):find('^square [%d.]+ [%d.]+ 1000.00 7 '), 'its shape is kept (shapes.txt): square, 7 tiles')
    check(near(at(liftC.model).Z, 1002 + 1.4, 0.5), 'its console stands on the car')

    -- it rides like a fixed car: a call console on the floor above the notch of the C belongs to its shaft, a vehicle on any of
    -- its squares goes up with it, one in the notch (inside the bounding box of the C, on none of its squares) stays
    local callC = piece('WC_Elevator_CallConsole', 'Var_C_call', X1 + 512 + 100, 512 + 20, 1768, 0, { USE, DOWN, MANAGE })
    local onArm = vehicle('BP_Sandbike_C_Var1', X1 + 1024 + 30, -20, 1100)
    local onBack = vehicle('BP_Sandbike_C_Var2', X1 - 30, 1024 + 20, 1100)
    local inNotch = vehicle('BP_Sandbike_C_Var3', X1 + 512, 512, 1100)
    scan()
    check(header(liftC):find('^Elevator %(Base%)\n2   1st Floor\n1   Base') and header(callC) == '1st Floor', 'the platform lists its floors, the console is named for its floor')
    local z0 = firstOf(carTiles(X1)).loc.z
    use(UP, liftC); ride(6)
    check(near(firstOf(carTiles(X1)).loc.z - z0, 766, 0.5) and logged('car: up to 1st Floor'), 'its shaft has the call console beside it: the car rides up to its floor')
    check(near(onArm.loc.z, 1100 + 766, 0.5) and near(onBack.loc.z, 1100 + 766, 0.5), 'vehicles on two of its squares ride up with it')
    check(near(inNotch.loc.z, 1100, 0.01), 'a vehicle in the notch of the C, inside its bounding box and off its squares, stays')
    use(DOWN, liftC); ride(6)
    check(near(firstOf(carTiles(X1)).loc.z, z0, 0.5), 'and it rides down again')

    -- the shaft is taken apart (every floor above gone): the car keeps its shape
    for k = #floorsC, 1, -1 do if floorsC[k].Z == 1384 then table.remove(floorsC, k) end end
    local built = count('variable car at')
    scan()
    check(hasCells(carTiles(X1), X1, C) and count('variable car at') == built, 'the shaft taken apart: the car stays as it was')

    -- a reloaded world: the car comes back as its shape says, though there is no shaft to read any more
    local file1 = readFile(SHAPES)
    world.addr = 0xA001
    scan()
    check(hasCells(carTiles(X1), X1, C) and logged('7%-tile variable car at .-from its saved shape, keeps the shape it was built with'),
        'a reloaded world, the shaft gone: the car comes back in its saved shape')
    check(readFile(SHAPES) == file1, 'and the file is as it was')

    -- picked up with the Move tool and put back (cancelled): the same car, still in its shape; the ghost shows it while carried
    local hid = count('being moved with the build tool')
    liftC.m_bBeingMoved = true
    scan()
    check(count('being moved with the build tool') == hid + 1 and #carTiles(X1) == 0, 'carried with the Move tool: its car is hidden')
    now = now + 5
    local shown, plan = previewOpts.car(ROW, { x = liftC.loc.x, y = liftC.loc.y, z = 1000, yaw = 0 }, pawn, {})
    check(shown and #shown == 7 and plan.how == 'keeps the shape it was built with', 'the ghost at the platform\'s own place shows the shape it keeps')
    local placed = count('variable car at')
    liftC.m_bBeingMoved = nil
    scan()
    check(hasCells(carTiles(X1), X1, C) and count('variable car at') == placed + 1 and readFile(SHAPES) == file1,
        'put back where it was: the same 7 tiles, the same shape kept')

    -- put down in another shaft (2 x 3): the car takes the shape of that one, and the old shape is forgotten
    local X2 = VX + 60000
    shaftBuilding('Var_R', X2, rect(2, 3))
    liftC.m_bBeingMoved = true
    scan()
    liftC:K2_SetActorLocation({ X = X2 + 60, Y = 40, Z = 1000 })
    liftC.m_bBeingMoved = nil
    scan()
    check(#carTiles(X1) == 0 and hasCells(carTiles(X2), X2, rect(2, 3)) and near(firstOf(carTiles(X2)).loc.x, X2, 0.1),
        'moved to a 2 x 3 shaft: the car fits it (7 tiles become 6, the platform\'s the first)')
    check(kept(X1 + 60, 552) == nil and kept(X2 + 60, 40) and kept(X2 + 60, 40):find(' 6 ', 1, true), 'the shape of the old place is forgotten, the new one kept')

    -- demolished: the shape goes only when the player is there (a platform gone from far away is out of the world's streaming)
    local X3 = VX + 120000
    local floors3 = shaftBuilding('Var_D', X3, rect(2, 2))
    local lift3 = lift('Var_D_lift', X3, 0, 0)
    scan()
    check(#carTiles(X3) == 4 and kept(X3 + 60, 40), 'a 2 x 2 shaft: 4 tiles, shape kept')
    local forgotten = count('shape forgotten')
    lift3.gone = true
    scan()
    check(#carTiles(X3) == 0 and count('shape forgotten') == forgotten and kept(X3 + 60, 40),
        'the platform gone with the player far away: the car is hidden, the shape stays')
    lift3.gone = nil
    scan()
    check(hasCells(carTiles(X3), X3, rect(2, 2)) and logged('4%-tile variable car at .-from its saved shape'), 'it comes back in that shape')
    pawn.loc = { x = X3 + 300, y = 100, z = 1000 }
    lift3.gone = true
    scan()
    check(#carTiles(X3) == 0 and count('shape forgotten %(demolished%)') == forgotten + 1 and kept(X3 + 60, 40) == nil,
        'demolished with the player beside it: the shape is forgotten too')
    pawn.loc = { x = 0, y = 0, z = 0 }
    for _, f in ipairs(floors3) do -- the shaft is made a row longer, and a new platform built where the old one stood: a new car
        if f.Y == 1024 and f.X >= X3 and f.X <= X3 + 512 then f.Z = 1000 end
    end
    lift('Var_D_lift2', X3, 0, 0)
    scan()
    check(hasCells(carTiles(X3), X3, rect(2, 3)) and logged('6%-tile variable car at .-fits its shaft'), 'a platform built there again reads the shaft as it is now: 6 tiles')

    -- no shaft: one tile; a shaft built later changes nothing; moved into it, the car takes its shape (one tile become four)
    local X4 = VX + 180000
    local b4 = register({ loc = { x = X4, y = 0, z = 1000 }, yaw = 0, world = world }, 'BP_DuneBuildingBase_C', 'Var_O')
    local list4 = { { X = X4, Y = 0, Z = 1000 } }
    b4.components = { component(b4, { classPath = '/Script/DuneSandbox.DuneInstancedBuildingComponent', StaticMesh = FLOOR, instances = list4 }) }
    local lift4 = lift('Var_O_lift', X4, 0, 0)
    scan()
    check(hasCells(carTiles(X4), X4, { { 0, 0 } }) and logged('1%-tile variable car at .-no shaft found') and kept(X4 + 60, 40):find(' 1 ', 1, true),
        'a platform with no shaft around it: one tile on its square, kept')
    for i = -1, 2 do
        for j = -1, 2 do
            if not (i == 0 and j == 0) then floorAt(list4, X4, i, j, (i >= 0 and i <= 1 and j >= 0 and j <= 1) and 1000 or 1384) end
        end
    end
    built = count('variable car at')
    scan()
    check(hasCells(carTiles(X4), X4, { { 0, 0 } }) and count('variable car at') == built, 'a shaft built round it afterwards: the car stays one tile')
    lift4.m_bBeingMoved = true
    scan()
    lift4:K2_SetActorLocation({ X = X4 + 512 + 60, Y = 512 + 40, Z = 1000 })
    lift4.m_bBeingMoved = nil
    scan()
    check(hasCells(carTiles(X4), X4, rect(2, 2)) and near(firstOf(carTiles(X4)).loc.x, X4 + 512, 0.1) and near(firstOf(carTiles(X4)).loc.y, 512, 0.1),
        'moved into the shaft: the car takes its shape, 4 tiles, the platform\'s square the first')
    check(kept(X4 + 60, 40) == nil and kept(X4 + 512 + 60, 552):find(' 4 ', 1, true), 'one shape kept, the new place\'s')

    -- off every building: one tile at the platform's own place
    local X8 = VX + 900000
    piece(ROW, 'Var_N_lift', X8, 0, 1000, 0, { USE, DOWN, MANAGE })
    scan()
    check(hasCells(carTiles(X8), X8, { { 0, 0 } }) and logged('1%-tile variable car at .-not on a grid'), 'no building near: one tile, where the platform stands')

    -- a shaft of 61 or more tiles is too big for a car: one tile, and the log says why
    local XB = VX + 240000
    shaftBuilding('Var_B', XB, rect(7, 9))
    lift('Var_B_lift', XB, 0, 0)
    scan()
    check(hasCells(carTiles(XB), XB, { { 0, 0 } }) and logged('1%-tile variable car at .-more than 60 tiles'), 'a shaft of 63 tiles: only a tile, and why')

    -- a triangle floor: the car fills the opening cut in the floors above (here the platform's triangle and the one across its base)
    local XT = VX + 300000
    local T0 = { x = XT, y = 0, yaw = 0 }
    local T1 = { x = XT, y = R2, yaw = 180 }
    local fenced = {}
    local function fence(t, other) -- the neighbours of t but `other`: a floor above each
        for k = 0, 2 do
            local n = floorsMod.triNeighbour(t, k, 512)
            if math.abs(n.x - other.x) + math.abs(n.y - other.y) > 1 then fenced[#fenced + 1] = { X = n.x, Y = n.y, Z = 1768, yaw = n.yaw } end
        end
    end
    fence(T0, T1)
    fence(T1, T0)
    local bT = triangleBuilding('Var_T', XT, 0, 1000)
    bT.components[#bT.components + 1] = component(bT, { classPath = '/Script/DuneSandbox.DuneInstancedBuildingComponent', StaticMesh = WEDGE, instances = fenced })
    piece(ROW, 'Var_T_lift', XT + 4, 20, 1000, 20, { USE, DOWN, MANAGE })
    scan()
    tiles = carTiles(XT)
    check(#tiles == 2 and hasTileAt(tiles, XT, 0, 0) and hasTileAt(tiles, XT, R2, 180) and meshOf(tiles[1]) == 'SM_MTX_Env_PB_Neut_DesertMechanic_FloorWedge'
        and logged('2%-tile variable car at .-on its triangle floor, fits its shaft') and kept(XT + 4, 20):find('^triangle '),
        'on a triangle floor: the opening cut in the floors above, 2 triangles, kept as a triangle shape')

    -- the preview's ghost is the car the scan builds, and keeps nothing: a square shaft and a triangle one
    local function ghostThenBuild(tag, kind, x0, aimX, aimY, yaw, name)
        local before = readFile(SHAPES)
        now = now + 5 -- (the preview keeps its reads of the buildings 4 seconds)
        local aim = { x = aimX, y = aimY, z = 1000 }
        local spot = previewOpts.target(kind, aim, previewOpts.grid(aim, pawn, {}), yaw)
        local ghost, shape = previewOpts.car(ROW, { x = spot.x, y = spot.y, z = 1000, yaw = spot.yaw }, pawn, {})
        check(ghost ~= nil and shape.how == 'fits its shaft' and readFile(SHAPES) == before, tag .. ': a ghost in the shaft\'s shape, and nothing kept')
        piece(ROW, name, spot.x, spot.y, 1000, spot.yaw, { USE, DOWN, MANAGE })
        scan()
        local built = carTiles(x0)
        local same = #built == #ghost
        for _, t in ipairs(ghost) do same = same and hasTileAt(built, t.x, t.y, t.yaw) and meshOf(built[1]) == t.mesh:match('%.([^.]+)$') end
        check(same and #ghost > 1, tag .. ': the ghost is the car the scan builds (' .. #ghost .. ' tiles)')
        check(readFile(SHAPES) ~= before, tag .. ': building it keeps the shape')
    end
    local XG = VX + 360000
    shaftBuilding('Var_G', XG, C)
    ghostThenBuild('C-shaped shaft', 'variable', XG, XG + 60, 512 + 40, 0, 'Var_G_lift')
    local XH = VX + 420000
    local fencedH = {}
    for _, t in ipairs(fenced) do fencedH[#fencedH + 1] = { X = t.X - XT + XH, Y = t.Y, Z = t.Z, yaw = t.yaw } end
    local bH = triangleBuilding('Var_H', XH, 0, 1000)
    bH.components[#bH.components + 1] = component(bH, { classPath = '/Script/DuneSandbox.DuneInstancedBuildingComponent', StaticMesh = WEDGE, instances = fencedH })
    ghostThenBuild('triangle opening', 'variable', XH, XH + 4, 20, 20, 'Var_H_lift')

    -- a U of 17 squares (7 wide, 5 tall, open toward +X): doors and hatches belong to the car by its real outline, not by the box
    -- around it. The ones beside the car or over one of its squares work with it, the ones in the middle of the U (inside the box,
    -- more than the Shaft reach from every square) are left alone.
    local XU = VX + 540000
    local U = {}
    for i = 0, 6 do U[#U + 1] = { i, 0 } U[#U + 1] = { i, 4 } end
    for j = 1, 3 do U[#U + 1] = { 0, j } end
    shaftBuilding('Var_U', XU, U)
    local liftU = lift('Var_U_lift', XU, 0, 2)
    piece('WC_Elevator_CallConsole', 'Var_U_call', XU + 512 + 100, 1024 + 20, 1768, 0, { USE, DOWN, MANAGE })
    DF.new('U_beside', DF.WIDE, XU - 256 - 200, 1024, 1766)
    DF.new('U_notch', DF.WIDE, XU + 3 * 512, 1024, 1766)
    DF.new('U_hatch_on', 'BP_Atreides_HatchDoor_C', XU + 10, 1024 + 10, 1766)
    DF.new('U_hatch_notch', 'BP_Atreides_HatchDoor_C', XU + 3 * 512, 1024 + 40, 1766)
    scan()
    check(hasCells(carTiles(XU), XU, U), 'a U-shaped shaft: 17 tiles')
    use(UP, liftU); ride(6)
    check(DF.count('^Open U_beside') == 1 and DF.count('^Open U_hatch_on') == 1,
        'the door beside the U and the hatch over one of its squares open as the car arrives')
    check(DF.count('U_notch') == 0 and DF.count('U_hatch_notch') == 0,
        'the door and the hatch in the middle of the U, inside its bounding box but off its squares, are left alone')

    -- no native helper (an old WiseCore, or no restart yet): one line, the car rides on as before (the doors stay off from then on)
    DF.noHelper = true
    use(DOWN, liftU); ride(6); scan(); scan()
    check(logged('doors: the native helper of WiseCore is missing %(the shaft doors stay as the game has them%)'), 'without the helper: one line says so')
    check(count('the native helper of WiseCore is missing') == 1 and near(firstOf(carTiles(XU)).loc.z, 1000 + 2.0 - 1.81, 3), 'said once, and the car still rode')

    -- a quit or a trip takes every piece in one scan, with the player still standing beside the platform: that is no demolish
    local forgot = count('shape forgotten')
    pawn.loc = { x = XU, y = 1024, z = 1000 }
    local all = {}
    for _, o in ipairs(byClass['BP_SpiceSiloContainer_C']) do if not o.gone then o.gone = true all[#all + 1] = o end end
    scan()
    check(count('shape forgotten') == forgot and kept(XU + 60, 1064), 'every piece gone at once, the player beside the platform: the shape is kept')
    for _, o in ipairs(all) do o.gone = nil end
    pawn.loc = { x = 0, y = 0, z = 0 }
    scan()
    check(hasCells(carTiles(XU), XU, U) and logged('17%-tile variable car at .-from its saved shape'), 'the pieces are back: the same car, in its saved shape')

    -- the preview and the scan cannot make a car bigger than the 60 tiles (6 x 10), and a tile the game will not make yet means no
    -- car at all that scan (nothing kept), the whole car at the next. First the world is emptied: no platform, no tile left.
    for _, o in ipairs(byClass['BP_SpiceSiloContainer_C']) do o.gone = true end
    for _, o in ipairs(byClass['StaticMeshActor']) do if o.spawnedByMod then o.gone = true end end
    world.addr = 0xA002
    scan()
    local XM = VX + 480000
    shaftBuilding('Var_M', XM, rect(6, 10))
    lift('Var_M_lift', XM, 0, 0)
    local allowed, spawn = 0, world.SpawnActor
    function world:SpawnActor(...)
        if allowed <= 0 then return nil end
        allowed = allowed - 1
        return spawn(self, ...)
    end
    scan()
    check(#carTiles(XM) == 0 and kept(XM + 60, 40) == nil, 'no tile can be made: no car, nothing kept')
    allowed = 5
    scan()
    check(#carTiles(XM) == 0 and kept(XM + 60, 40) == nil, 'only 5 tiles of 60 can be made: none shown, nothing kept')
    allowed = math.huge
    scan()
    check(hasCells(carTiles(XM), XM, rect(6, 10)) and logged('60%-tile variable car at .-fits its shaft') and kept(XM + 60, 40):find(' 60 ', 1, true),
        'tiles can be made again: the whole car of 60 tiles, kept')
    world.SpawnActor = spawn
end)()

-- A variable platform in a base of squares and triangles: the user's real Sardaukar shaft (2026-12-21), a ring of 5 squares and 8
-- triangles, the squares turned 30 degrees from the triangles, no lattice holds them. Every floor, wall and pillar round it as the
-- game gave them (fixtures/sardaukar_shaft.lua); the platform's floor is a foundation 386 cm under it, the floors above it 766 up.
;(function()
    local ROW = 'WC_Elevator_LiftVariable'
    local SHAPES = redirect['Elevator/shapes.txt']
    local data = dofile('Elevator/tests/fixtures/sardaukar_shaft.lua')
    local MESHES = { tile = FLOOR, wedge = WEDGE, wall = boxMesh('SM_Test_Wall', 512, 30), pillar = boxMesh('SM_Test_Pillar', 40, 40) }
    local PZ = 5546 -- the platform's height
    local function count(pattern)
        local n = 0
        for _, l in ipairs(logs) do if l:find(pattern) then n = n + 1 end end
        return n
    end
    -- the base, moved dx sideways (each case has its own: buildings are read within 20000)
    local function sardaukar(name, dx)
        local groups, order = {}, {}
        for _, e in ipairs(data) do
            if not groups[e[1]] then groups[e[1]] = {} order[#order + 1] = e[1] end
            table.insert(groups[e[1]], { X = e[2] + dx, Y = e[3], Z = e[4], yaw = e[5] })
        end
        local b = register({ loc = { x = 134462 + dx, y = 54340, z = 5160 }, yaw = 0, world = world }, 'BP_DuneBuildingBase_C', name)
        b.components = {}
        for _, k in ipairs(order) do
            b.components[#b.components + 1] = component(b, { classPath = '/Script/DuneSandbox.DuneInstancedBuildingComponent', StaticMesh = MESHES[k], instances = groups[k] })
        end
    end
    -- the shaft's 13 pieces: x, y, yaw, and whether it is a triangle
    local RING = {
        { 133774.17, 54147.11, -160 }, { 134153.62, 54285.22, -130, true }, { 133636.08, 54526.57, -160, true }, { 134462.95, 54025.66, -130 },
        { 134223.75, 54682.89, 170 }, { 133826.08, 54753.01, 140, true }, { 134722.52, 54335.00, 140, true }, { 134621.42, 54612.77, -160, true },
        { 134293.88, 55080.55, 170, true }, { 133724.98, 55030.79, -160, true }, { 134811.42, 54839.21, 140, true }, { 134673.31, 55218.66, -160 },
        { 133984.53, 55340.11, -130 },
    }
    local function carTiles(dx) -- the car tiles shown over the base moved dx
        local list = {}
        for _, t in ipairs(byClass['StaticMeshActor'] or {}) do
            if t.spawnedByMod and t.StaticMeshComponent.visible ~= false and t.loc.x > 133000 + dx and t.loc.x < 135500 + dx
                and t.loc.y > 53500 and t.loc.y < 55800 then list[#list + 1] = t end
        end
        return list
    end
    local function ringAt(tiles, dx, squareMesh, triangleMesh, surfaceSquare, surfaceTriangle, z) -- one tile on each piece, of its own kind, at its own height
        if #tiles ~= #RING then return false end
        for _, r in ipairs(RING) do
            local found
            for _, t in ipairs(tiles) do
                if near(t.loc.x, r[1] + dx, 0.1) and near(t.loc.y, r[2], 0.1) and near((t.yaw - r[3] + 180) % 360 - 180, 0, 0.01) then found = t end
            end
            if not (found and meshOf(found) == (r[4] and triangleMesh or squareMesh) and near(found.loc.z, z - (r[4] and surfaceTriangle or surfaceSquare), 0.01)) then return false end
        end
        return true
    end
    local function firstOf(tiles)
        for _, t in ipairs(tiles) do if next(t.children or {}) then return t end end
        return tiles[1]
    end
    local function kept(x, y)
        return readFile(SHAPES):match('\n(%a+ ' .. string.format('%.2f %.2f', x, y):gsub('%.', '%%.') .. ' [^\n]*)')
    end
    local function standsOnCar(a, dx) -- the console's model is over one of the 13 pieces
        local pieces = {}
        for i, r in ipairs(RING) do pieces[i] = { x = r[1] + dx, y = r[2], yaw = r[3], tri = r[4] } end
        local m = at(a.model)
        return floorsMod.piecesDistance(pieces, { x = m.X, y = m.Y }, 512) == 0 and near(m.Z, PZ + 2 + 1.4, 0.5)
    end
    local DUNE_SQ, DUNE_TRI = 'SM_MTX_Env_PB_Neut_DesertMechanic_Floor', 'SM_MTX_Env_PB_Neut_DesertMechanic_FloorWedge'
    local SMUG_SQ, SMUG_TRI = 'SM_Player_PB_Smug_Floor', 'SM_Player_PB_Smug_FloorWedge'

    -- a platform on one of the squares: the car is the whole ring, a tile of its own kind on each piece, the platform's square first
    sardaukar('Mix_A', 0)
    local lift = piece(ROW, 'Mix_A_lift', 134462.95 + 30, 54025.66 + 20, PZ, 0, { USE, DOWN, MANAGE })
    scan()
    local tiles = carTiles(0)
    check(ringAt(tiles, 0, DUNE_SQ, DUNE_TRI, 1.86, 1.85, PZ + 2), 'a platform on a square of a base of squares and triangles: the car is the 13 pieces of the shaft, squares and triangles, each of its own kind')
    check(near(firstOf(tiles).loc.x, 134462.95, 0.1) and near(firstOf(tiles).loc.y, 54025.66, 0.1), 'the platform\'s own square is the car\'s first tile')
    check(logged('13%-tile variable car at .-Duneman Floor %+ Duneman Triangle Floor tiles, on its squares and triangles, fits its shaft'), 'it says so in the log')
    check(standsOnCar(lift, 0), 'its console stands on the car, on the square')
    check(near((lift.model.cyaw - floorsMod.roundYaw(0, -130) + 180) % 360 - 180, 0, 0.01) and floorsMod.roundYaw(0, -130) ~= 0,
        'turned to the nearest 45 degrees of the platform\'s square (the platform was placed at 0, the square stands at -130)')
    check(kept(134462.95 + 30, 54025.66 + 20) and kept(134462.95 + 30, 54025.66 + 20):find('^mixed [%d.]+ [%d.]+ 5546.00 13 '), 'its shape is kept: mixed, 13 tiles')
    do
        local self, line = look(TILES, lift)
        check(hooks[CAN](self) == true and line.m_DisplayName:ToString() == 'Change tiles (Duneman Floor + Duneman Triangle Floor)', 'the console\'s tile line names the pair')
    end

    -- it rides: a vehicle on a triangle of the car and one on a square go up, one far from every piece stays
    local call = piece('WC_Elevator_CallConsole', 'Mix_A_call', 134722.52 + 450, 54335, PZ + 766, 0, { USE, DOWN, MANAGE })
    local onTri = vehicle('Bike_Mix_T', 134722.52, 54335, PZ + 100)
    local onSq = vehicle('Bike_Mix_S', 134462.95, 54025.66, PZ + 100)
    local away = vehicle('Bike_Mix_F', 134462.95 + 2500, 54340, PZ + 100)
    local hole = vehicle('Bike_Mix_H', 133323.75, 54762.89, PZ + 100) -- inside the car's bounding box, 200 cm from every piece
    -- a call console on the floor above, on a triangle floor beside the car: it snaps to that triangle's own corner (as by a car of triangles)
    local callW = piece('WC_Elevator_CallConsole', 'Mix_A_callW', 134772.28 + 10, 53766.11 + 10, PZ + 766, 0, { USE, DOWN, MANAGE })
    -- and one on a square floor beside it: by that square's own grid (the squares of this base are turned to 20, 50 and -130 degrees), not the car's
    local callS = piece('WC_Elevator_CallConsole', 'Mix_A_callS', 133085.41 + 40, 54268.56 + 30, PZ + 766, 0, { USE, DOWN, MANAGE })
    scan()
    local m = at(callW.model)
    check(near(math.sqrt((m.X - 134772.28) ^ 2 + (m.Y - 53766.11) ^ 2), D, 0.1), 'a call console on a triangle floor beside the car: at one of the triangle\'s corners, 83 cm from its middle')
    local own = floorsMod.consoleSpot({ x = 133085.41 + 40, y = 54268.56 + 30 }, 0, { x = 133085.41, y = 54268.56, yaw = 50 }, 512, 256)
    local car = floorsMod.consoleSpot({ x = 133085.41 + 40, y = 54268.56 + 30 }, 0, { x = 134462.95, y = 54025.66, yaw = -130 }, 512, 256)
    m = at(callS.model)
    check(math.abs(own.x - car.x) + math.abs(own.y - car.y) > 5, 'the square\'s grid and the car\'s would put the console on different spots')
    check(near(m.X, own.x, 0.1) and near(m.Y, own.y, 0.1), 'a call console on a square floor beside the car: on that square\'s own grid')
    -- the build preview of a call console beside the car gives the spot the scan then puts it on
    now = now + 5
    local function aimAt(x, y) return previewOpts.target('call', { x = x, y = y, z = PZ + 766 }, previewOpts.grid({ x = x, y = y, z = PZ + 766 }, pawn, {}), 0) end
    local previewW, previewS = aimAt(134772.28 + 10, 53766.11 + 10), aimAt(133085.41 + 40, 54268.56 + 30)
    local modelW, modelS = at(callW.model), at(callS.model)
    check(near(previewW.x, modelW.X, 0.1) and near(previewW.y, modelW.Y, 0.1), 'the preview of a call console on a triangle floor beside the car shows the triangle\'s corner it will stand on')
    check(near(previewS.x, modelS.X, 0.1) and near(previewS.y, modelS.Y, 0.1), 'and one on a square floor, that square\'s own grid')
    local z0 = firstOf(carTiles(0)).loc.z
    use(UP, lift); ride(6)
    check(near(firstOf(carTiles(0)).loc.z - z0, 764, 0.5), 'the car of squares and triangles rides up to the floor above (6312, the console\'s height)')
    check(near(onTri.loc.z, PZ + 100 + 764, 0.5) and near(onSq.loc.z, PZ + 100 + 764, 0.5), 'a vehicle on one of its triangles rides with it, and one on a square')
    check(near(away.loc.z, PZ + 100, 0.01) and near(hole.loc.z, PZ + 100, 0.01), 'one far from every piece stays, and so does one inside the car\'s bounding box, off all its pieces')
    use(DOWN, lift); ride(6)

    -- railings (1.4.0): on every side of the car that no other tile touches, their outside face out, shown only while the car rides
    local pieces13, railCount = {}, 0
    for i, r in ipairs(RING) do pieces13[i] = { x = r[1], y = r[2], yaw = r[3], tri = r[4] } railCount = railCount + (r[4] and 3 or 4) end
    for i = 1, #pieces13 do -- the sides two pieces share (found by their middles' distance: 512 two squares, 295.6 two triangles, 403.8 a square and a triangle)
        for j = i + 1, #pieces13 do
            local a, b = pieces13[i], pieces13[j]
            local want = (a.tri and b.tri) and 295.6 or (not a.tri and not b.tri) and 512 or 403.8
            if math.abs(math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) - want) < 1.5 then railCount = railCount - 2 end
        end
    end
    local function railActors()
        local list = {}
        for _, a in ipairs(byClass['StaticMeshActor'] or {}) do
            if a.spawnedByMod and not a.gone and meshOf(a):find('Railing') then list[#list + 1] = a end
        end
        return list
    end
    local function allRails(f)
        local list = railActors()
        for _, a in ipairs(list) do if not f(a) then return false end end
        return #list > 0
    end
    local function setRails(on)
        writeFile(iniFile, (DF.realIni:gsub('Speed=250', 'Speed=500'):gsub('CornerInset=110', 'CornerInset=150'):gsub('Rails=true', 'Rails=' .. tostring(on))))
        shared['NBS/Settings/v1/Elevator/request'] = (shared['NBS/Settings/v1/Elevator/request'] or 0) + 1
        scan()
        scan()
    end
    local function shown(a) return a.StaticMeshComponent.visible == true and a.collision ~= false end
    check(#railActors() == 0, 'the setting was off: no railing was made')
    setRails(true)
    check(#railActors() == 0 and logged('settings applied: .-rails on'), 'the setting on: nothing is made until a ride (the cars were laid with it off)')
    local firstTile = firstOf(carTiles(0))
    use(UP, lift)
    tick(1 / 60)
    do -- a railing just made starts out of sight: its top level with the car's floor, 123.2 cm (Duneman) up from its pivot, which is 2.3 cm under the surface
        local sunk = true
        for _, a in ipairs(railActors()) do
            local drop = firstOf(carTiles(0)).loc.z - a.loc.z
            sunk = sunk and shown(a) and drop > 120 and drop < 123.2
        end
        check(#railActors() == railCount and sunk, 'a ride starts: the railings just made are shown, and sunk with their top level with the floor')
    end
    ride(0.5)
    check(railCount == 12 and #railActors() == railCount and logged('railings: ' .. railCount .. ' of ' .. railCount .. ' laid, ' .. railCount .. ' of them new'),
        'the first ride makes a railing for each of the ' .. railCount .. ' sides of the 13 pieces that no other piece touches')
    check(allRails(shown), 'while the car moves every railing is shown, and solid')
    -- a railing stands on its tile with its outer face on the edge: the mesh reaches `reach` cm toward its +Y face from the pivot
    -- (the Duneman one 83.9, read in game), so the pivot is that far in from the edge and the point `reach` out is on the edge
    local function standsOnEdge(a, reach)
        local r = math.rad(a.yaw + 90) -- the railing's +Y face, its outside
        local function at(d) return floorsMod.piecesDistance(pieces13, { x = a.loc.x + d * math.cos(r), y = a.loc.y + d * math.sin(r) }, 512) end
        return at(0) == 0 and at(reach - 1) == 0 and at(reach + 1) > 0.5 and at(reach + 1) < 1.5 and at(reach + 40) > 30
    end
    local DUNEMAN_REACH = 83.9
    check(allRails(function(a) return standsOnEdge(a, DUNEMAN_REACH) end),
        "every railing stands on the car: its outer face (+Y, 83.9 cm from the pivot) on the edge, away from the car (ring, hole and triangles)")
    check(allRails(function(a) return meshOf(a) == 'SM_MTX_Env_PB_Neut_DesertMechanic_Railing' and a.parentActor == firstTile end),
        'Duneman tiles get Duneman railings, riding on the first tile')
    check(allRails(function(a) local c = a.StaticMeshComponent.response return c and c.all == 0 and c[2] == 2 end),
        'a railing blocks the player only: every channel ignores it but Pawn')
    ride(6)
    check(allRails(function(a) return not shown(a) and near(a.loc.z - firstTile.loc.z, 0, 0.05) end),
        'when the car stops the railings are hidden and without collision, level with the tiles')
    local made, layings = spawned, count('railings:')
    local rest, t0, rides = {}, now, count('car: down')
    for _, a in ipairs(railActors()) do rest[a] = a.loc.z - firstTile.loc.z end
    use(DOWN, lift)
    do -- before the first frame: shown, and already sunk (not popping up at their resting height first)
        local sunk = allRails(shown)
        for _, a in ipairs(railActors()) do sunk = sunk and rest[a] - (a.loc.z - firstTile.loc.z) > 120 end
        check(sunk, 'the ride starts: the railings are put out of sight under the floor before they are shown')
    end
    local line = {} -- every frame of the ride: when, how far under its resting height the lowest and the highest railing are, shown
    for _ = 1, 600 do
        tick(1 / 60)
        local lo, hi = math.huge, -math.huge
        for _, a in ipairs(railActors()) do
            local d = rest[a] - (a.loc.z - firstTile.loc.z)
            lo, hi = math.min(lo, d), math.max(hi, d)
        end
        line[#line + 1] = { at = now - t0, lo = lo, hi = hi, shown = allRails(shown), none = allRails(function(a) return not shown(a) end) }
        if count('car: down') > rides then break end
    end
    local stopAt = line[#line].at
    check(spawned == made and #railActors() == railCount and count('railings:') == layings, 'the next ride uses the same railings: none new, and none laid again')
    check(stopAt > 1.2 and line[1].shown and line[1].lo > 120 and line[1].hi < 123.2, 'the next ride starts with them sunk, top level with the floor')
    local mid = line[15] -- 15 frames in (0.25 s): the rise is eased, a little over half
    local full = line[1].hi / (1 - floorsMod.railRise(line[1].at, 100, 0.5)) -- the whole way down: the mesh's 123.2 cm less the surface above the pivot
    local want = full * (1 - floorsMod.railRise(mid.at, 100, 0.5))
    check(near(full, 120.9, 0.5) and near(mid.lo, want, 1.5) and near(mid.hi, want, 1.5),
        'a quarter second in they are as far up as the eased rise says (' .. string.format('%.1f of %.1f cm down', mid.hi, full) .. ')')
    local standing, sinkFrom = false, nil
    for _, f in ipairs(line) do
        if f.at > 0.55 and f.hi < 0.05 then standing = true end
        if standing and not sinkFrom and f.hi > 0.05 then sinkFrom = f.at end
    end
    check(standing, 'then they stand, back at their resting height')
    check(sinkFrom and sinkFrom >= stopAt - 0.55 and sinkFrom <= stopAt - 0.4, 'they start to sink half a second before the stop (the car stops at ' .. string.format('%.2f', stopAt) .. ', they sink from ' .. tostring(sinkFrom) .. ')')
    check(line[#line - 1].lo > 115, 'a frame before the stop they are almost all the way down')
    check(line[#line].none and near(line[#line].hi, 0, 0.05) and near(line[#line].lo, 0, 0.05), 'at the stop they are hidden, at their resting height again')
    do -- a ride so short that the rise and the sink meet: the rise never reaches the top and never goes below the floor
        check(floorsMod.railRise(0.5, 1, 0.5) == 1 and floorsMod.railRise(0.25, 1, 0.5) == floorsMod.railRise(0.75, 1, 0.5), 'a ride of one second: up at its middle, the same rise either side')
    end
    ride(6)
    check(allRails(function(a) return not shown(a) end), 'and they stay hidden')
    do -- a demolished platform gives its railings back, and the next car uses them
        local lone = piece('WC_Elevator_Lift1x1', 'Rail_lone', 880000, 0, 1000, 0, { USE, DOWN, MANAGE })
        scan()
        check(logged('railings: 4 of 4 laid, %d of them new'), 'a 1x1 car laid with the setting on gets its 4 railings at once')
        lone.gone = true
        scan()
        piece('WC_Elevator_Lift1x1', 'Rail_next', 882000, 0, 1000, 0, { USE, DOWN, MANAGE })
        local before = spawned
        scan()
        check(spawned == before, 'the platform demolished: its tile and its 4 railings wait hidden, and the next car (another place) uses them, none new')
    end

    -- hold E: a pair (Smuggler Floor and Smuggler Triangle Floor), each tile its own mesh and its own surface (0.69 and 1.48 over its pivot)
    DF.pick(lift, 'smuggler-floor')
    tiles = carTiles(0)
    check(ringAt(tiles, 0, SMUG_SQ, SMUG_TRI, 0.69, 1.48, PZ + 2) and logged('tiles: Smuggler Floor %+ Smuggler Triangle Floor'), 'hold E: a pair, a square style for the squares and its triangle one for the triangles, the walk surface level')
    local own = {}
    for _, a in ipairs(railActors()) do if a.parentActor == firstOf(carTiles(0)) then own[#own + 1] = a end end
    local smuggler = true
    for _, a in ipairs(own) do smuggler = smuggler and meshOf(a) == 'SM_Player_PB_Smug_Railing' and not shown(a) end
    check(#own == railCount and smuggler, 'hold E: the car\'s railings take the new pair\'s set (Smuggler), the same ones, still hidden')
    local fits = true
    for _, a in ipairs(own) do fits = fits and standsOnEdge(a, 60.9) end
    check(fits, 'and each stands in by its own railing\'s depth (Smuggler: 60.9 cm), not the Duneman one\'s')
    check(readFile(tilesFile):find('smuggler%-floor 134492%.95 54045%.66 5546%.00'), 'the square style is what tiles.txt keeps')
    do
        local self, line = look(TILES, lift)
        check(hooks[CAN](self) == true and line.m_DisplayName:ToString() == 'Change tiles (Smuggler Floor + Smuggler Triangle Floor)', 'and the tile line names it')
    end
    -- the styles that have no partner are not offered: the window shows the 14 pairs, never Observer Floor
    use(TILES, lift)
    local from, labels, distinct = #logs, {}, {}
    check(#DF.asked.groups[1].items == 14 and DF.asked.hint == 'The car has Smuggler Floor + Smuggler Triangle Floor tiles. Choose others.', '14 to choose from')
    for _, item in ipairs(DF.asked.groups[1].items) do DF.pick(lift, item.id) end
    for i = from + 1, #logs do
        local label = logs[i]:match('tiles: (.-)%s*$')
        if label then labels[#labels + 1] = label distinct[label] = true end
    end
    local pairsOnly = #labels == 14
    for _, l in ipairs(labels) do pairsOnly = pairsOnly and l:find(' + ', 1, true) ~= nil and not l:find('Observer') and not l:find('Water Shipper') end
    local different = 0
    for _ in pairs(distinct) do different = different + 1 end
    check(pairsOnly and different == 14,
        'each picked: 14 different pairs, all of a square style and a triangle one, never Observer Floor or the Water Shipper floors')
    DF.pick(lift, 'smuggler-floor')
    check(ringAt(carTiles(0), 0, SMUG_SQ, SMUG_TRI, 0.69, 1.48, PZ + 2), 'and back to the first one picked')

    -- a reloaded world: the car comes back in its saved shape, each tile its kind and the style kept
    world.addr = 0xA101
    local reloadFrom = #logs + 1
    scan()
    check(ringAt(carTiles(0), 0, SMUG_SQ, SMUG_TRI, 0.69, 1.48, PZ + 2)
        and logged('13%-tile variable car at 1342%d%d 546%d%d 5548, Smuggler Floor %+ Smuggler Triangle Floor tiles, from its saved shape, keeps the shape it was built with'),
        'a reloaded world: the 13 tiles come back, squares and triangles, in the style kept')

    local carRails = 0
    for _, a in ipairs(railActors()) do if a.parentActor == firstOf(carTiles(0)) then carRails = carRails + 1 end end
    check(logged('took back %d+ hidden railing') and carRails == railCount and allRails(function(a) return not shown(a) end),
        'a reloaded world: the railings left in it are taken back, this car has its ' .. railCount .. ', all hidden')
    local laid, fresh, pool = 0, 0, 0
    for i = reloadFrom, #logs do
        local n, new = logs[i]:match('railings: %d+ of (%d+) laid, (%d+) of them new')
        n = n or logs[i]:match('railings: %d+ of (%d+) laid%s*$')
        laid, fresh = laid + (tonumber(n) or 0), fresh + (tonumber(new) or 0)
        pool = pool + (tonumber(logs[i]:match('took back (%d+) hidden railing')) or 0)
    end
    check(pool > 0 and laid - fresh == pool, 'every railing taken back is used again before a new one is made (' .. pool .. ' reused, ' .. fresh .. ' new)')
    setRails(false)
    use(UP, lift); ride(0.5)
    check(allRails(function(a) return not shown(a) end), 'the setting off: a ride shows no railing')
    ride(6)
    use(DOWN, lift); ride(6)

    -- the same shaft with the platform on a triangle: the same car, the triangle's piece first; the ghost shows what the scan builds
    local DX = 60000
    sardaukar('Mix_B', DX)
    now = now + 5
    local spotB = { x = 134722.52 + DX + 12, y = 54335 - 9, z = PZ, yaw = 0 }
    local ghost, plan = previewOpts.car(ROW, spotB, pawn, {})
    check(ghost ~= nil and #ghost == 13 and plan.kind == 'mixed' and plan.how == 'fits its shaft', 'the build preview on a triangle: a ghost of the 13 pieces')
    local meshes = {}
    for _, g in ipairs(ghost or {}) do meshes[g.mesh] = (meshes[g.mesh] or 0) + 1 end
    check(meshes['/Game/DLC/MTX/Environment/PlayerBuilt/Neut/DesertMechanicSet/Meshes/' .. DUNE_SQ .. '.' .. DUNE_SQ] == 5
        and meshes['/Game/DLC/MTX/Environment/PlayerBuilt/Neut/DesertMechanicSet/Meshes/' .. DUNE_TRI .. '.' .. DUNE_TRI] == 8, 'the ghost has 5 squares and 8 triangles, each its own mesh')
    local liftB = piece(ROW, 'Mix_B_lift', spotB.x, spotB.y, PZ, 0, { USE, DOWN, MANAGE })
    scan()
    local builtB = carTiles(DX)
    check(ringAt(builtB, DX, DUNE_SQ, DUNE_TRI, 1.86, 1.85, PZ + 2), 'a platform on a triangle: the same 13 pieces')
    check(near(firstOf(builtB).loc.x, 134722.52 + DX, 0.1) and near(firstOf(builtB).loc.y, 54335, 0.1), 'the platform\'s triangle is the first tile')
    check(standsOnCar(liftB, DX), 'its console stands on the car, on the triangle')
    local applied = count('settings applied')
    shared['NBS/Settings/v1/Elevator/request'] = (shared['NBS/Settings/v1/Elevator/request'] or 0) + 1 -- a setting applied: every car's console is mounted again
    scan()
    scan()
    check(count('settings applied') == applied + 1 and standsOnCar(liftB, DX) and standsOnCar(lift, 0),
        'settings applied: both consoles are on their cars again, the triangle\'s and the square\'s')
    local same = #ghost == #builtB
    for _, g in ipairs(ghost or {}) do
        same = same and hasTileAt(builtB, g.x, g.y, g.yaw)
        for _, t in ipairs(builtB) do
            if near(t.loc.x, g.x, 0.1) and near(t.loc.y, g.y, 0.1) then same = same and near(t.loc.z, g.z, 0.01) and meshOf(t) == g.mesh:match('%.([^.]+)$') end
        end
    end
    check(same, 'the ghost is the car the scan builds: the same tiles, kinds and heights')
    check(logged('13%-tile variable car at .-Duneman Floor %+ Duneman Triangle Floor tiles, on its squares and triangles, fits its shaft'), 'logged as before')

    -- built through the preview, as in game: aim at a square of the ring (turned 170 degrees) and at a triangle of it. The preview's spot
    -- is where the piece is built; the ghost is the car the scan then builds, and the console stays on the spot (nothing jumps after the click)
    local function throughPreview(tag, dx, aimX, aimY, yaw, name)
        now = now + 5 -- (the preview keeps its reads 4 seconds)
        sardaukar(name, dx)
        local aim = { x = aimX + dx, y = aimY, z = PZ }
        local spot = previewOpts.target('variable', aim, previewOpts.grid(aim, pawn, {}), yaw)
        local ghost, shape = previewOpts.car(ROW, { x = spot.x, y = spot.y, z = PZ, yaw = spot.yaw }, pawn, {})
        check(ghost ~= nil and #ghost == 13 and shape.kind == 'mixed', tag .. ': the ghost is a car of the 13 pieces')
        local built = piece(ROW, name .. '_lift', spot.x, spot.y, PZ, spot.yaw, { USE, DOWN, MANAGE })
        scan()
        local tiles = carTiles(dx)
        local same = #tiles == #ghost
        for _, g in ipairs(ghost) do
            same = same and hasTileAt(tiles, g.x, g.y, g.yaw)
            for _, t in ipairs(tiles) do
                if near(t.loc.x, g.x, 0.1) and near(t.loc.y, g.y, 0.1) then same = same and near(t.loc.z, g.z, 0.01) and meshOf(t) == g.mesh:match('%.([^.]+)$') end
            end
        end
        check(same, tag .. ': the ghost is the car the scan builds (tiles, meshes, heights)')
        local m = at(built.model)
        check(near(m.X, spot.x, 0.1) and near(m.Y, spot.y, 0.1) and near((built.model.cyaw - spot.yaw + 180) % 360 - 180, 0, 0.01), tag .. ': the console stays on the spot the preview showed')
        check(standsOnCar(built, dx), tag .. ': and it stands on the car')
    end
    throughPreview('built through the preview on a turned square', 120000, 134223.75 + 40, 54682.89 + 25, 0, 'Mix_P1')
    throughPreview('on a triangle', 180000, 134621.42 + 20, 54612.77 - 15, 20, 'Mix_P2')

    -- a shaft of one kind whose neighbours are floors at its level too (a 2 x 2 of squares): found, it is squares only, so its lattice reads it as before
    local XD = 7060000
    local lattice = {}
    for i = -2, 3 do
        for j = -2, 3 do
            lattice[#lattice + 1] = { X = XD + 512 * i, Y = 512 * j, Z = 1000 }
            if not (i >= 0 and i <= 1 and j >= 0 and j <= 1) then lattice[#lattice + 1] = { X = XD + 512 * i, Y = 512 * j, Z = 1384 } end
        end
    end
    local bD = register({ loc = { x = XD, y = 0, z = 1000 }, yaw = 0, world = world }, 'BP_DuneBuildingBase_C', 'Mix_D')
    bD.components = { component(bD, { classPath = '/Script/DuneSandbox.DuneInstancedBuildingComponent', StaticMesh = FLOOR, instances = lattice }) }
    local lots = count('on its squares and triangles')
    piece(ROW, 'Mix_D_lift', XD + 60, 40, 1000, 0, { USE, DOWN, MANAGE })
    scan()
    check(logged('4%-tile variable car at .-on the building grid, fits its shaft') and count('on its squares and triangles') == lots,
        'a shaft of squares only, even with floors at its level all round: its lattice reads it (on the building grid), it is no car of squares and triangles')

    -- moved to a base with a shaft of squares only (a C): the car takes that shape, a square one, and the tile style is a square's again
    local XC = 7000000
    local C = { { 0, 0 }, { 1, 0 }, { 2, 0 }, { 0, 1 }, { 0, 2 }, { 1, 2 }, { 2, 2 } }
    local isOpen = {}
    for _, c in ipairs(C) do isOpen[c[1] .. ',' .. c[2]] = true end
    local floorList = {}
    for i = -2, 4 do for j = -2, 4 do floorList[#floorList + 1] = { X = XC + 512 * i, Y = 512 * j, Z = isOpen[i .. ',' .. j] and 1000 or 1384 } end end
    local bC = register({ loc = { x = XC, y = 0, z = 1000 }, yaw = 0, world = world }, 'BP_DuneBuildingBase_C', 'Mix_C')
    bC.components = { component(bC, { classPath = '/Script/DuneSandbox.DuneInstancedBuildingComponent', StaticMesh = FLOOR, instances = floorList }) }
    liftB.m_bBeingMoved = true
    scan()
    liftB:K2_SetActorLocation({ X = XC + 60, Y = 512 + 40, Z = 1000 })
    liftB.m_bBeingMoved = nil
    scan()
    local nC = 0
    for _, t in ipairs(byClass['StaticMeshActor'] or {}) do
        if t.spawnedByMod and t.StaticMeshComponent.visible ~= false and t.loc.x > XC - 1500 and t.loc.x < XC + 4000 and t.loc.y > -1500 and t.loc.y < 4000 then nC = nC + 1 end
    end
    check(nC == 7 and #carTiles(DX) == 0 and logged('7%-tile variable car at .-on the building grid, fits its shaft'), 'moved into a shaft of squares only: 7 tiles of the square lattice, nothing left of the old car')
    check(kept(XC + 60, 552) and kept(XC + 60, 552):find('^square ') and kept(134722.52 + DX + 12, 54335 - 9) == nil, 'its shape is a square one, and the old mixed one is forgotten')
end)()

end

check(#nullTouches == 0, 'no UE4SS method is ever used on a null object (would crash the game)\n' .. (nullTouches[1] or ''))
local scanErrors = {}
for _, l in ipairs(logs) do if l:find('scan error') then scanErrors[#scanErrors + 1] = l end end
check(#scanErrors == 0, 'no scan error in the whole run\n' .. table.concat(scanErrors))

os.remove(tilesFile)
os.remove(parkedFile)
os.remove(redirect['Elevator/shapes.txt'])
os.remove(DF.file)
os.remove(iniFile)
os.remove(DF.iniOff)
print = io.write
io.write(passed .. ' checks passed\n')
