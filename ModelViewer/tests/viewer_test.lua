-- Offline test of the Model Viewer (Scripts/*.lua) against a fake UE4SS: a few models in a fake asset registry, one
-- console, the interaction hooks, number keys and the hotbar switch. Run from the repository root:
--   lua5.4 ModelViewer/tests/viewer_test.lua
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end
local function near(a, b, tol) return math.abs(a - b) < (tol or 0.01) end

-- ---- files: picked.txt goes to a temporary file -------------------------------------------------------------------
local realOpen, redirect = io.open, {}
io.open = function(path, mode) return realOpen(redirect[path] or path, mode) end
local pickedFile = os.tmpname()
os.remove(pickedFile)
redirect['ModelViewer/picked.txt'] = pickedFile
local function readFile(path) local f = realOpen(path, 'r') if not f then return nil end local s = f:read('a') f:close() return s end
local function writeFile(path, text) local f = realOpen(path, 'w') f:write(text) f:close() end

-- ---- the NBS Settings menu's side: UE4SS shared variables --------------------------------------------------------
local shared = {}
ModRef = {
    GetSharedVariable = function(_, k) return shared[k] end,
    SetSharedVariable = function(_, k, v) shared[k] = v end,
}

-- ---- fake clock, logs, timers, hooks, keys -------------------------------------------------------------------------
local now = 0
os.clock = function() return now end
local logs = {}
print = function(s) logs[#logs + 1] = s end
local function logged(pattern)
    for _, l in ipairs(logs) do if l:find(pattern) then return true end end
    return false
end
local loops, hooks, binds, nextHandle = {}, {}, {}, 1
function ExecuteInGameThread(fn) fn() end
function LoopInGameThreadWithDelay(ms, fn) local h = nextHandle; nextHandle = h + 1; loops[h] = { ms = ms, fn = fn } return h end
function CancelDelayedAction(h) loops[h] = nil return true end
function RegisterHook(path, pre, post) hooks[path] = post return 1, 2 end
Key = { ONE = 49, TWO = 50, THREE = 51, FOUR = 52 }
function RegisterKeyBind(key, fn) binds[key] = fn end
function FName(s) return s end
function FText(s) return { ToString = function() return s end } end
local function FStr(s) return { ToString = function() return s end } end
local function run(ms) for _, l in pairs(loops) do if l.ms == ms then l.fn() end end end
local function scan() run(1000) end

-- ---- fake objects (a null object counts any use but IsValid: UE4SS's own methods on one crash the game) -----------
local nullTouches = {}
local NULL = setmetatable({}, { __index = function(_, k)
    if k == 'IsValid' then return function() return false end end
    nullTouches[#nullTouches + 1] = k .. '\n' .. debug.traceback('', 2)
    return function() return nil end
end })
local nextAddr = 0x1000
local function addr() nextAddr = nextAddr + 0x10 return nextAddr end
local Obj = {}
Obj.__index = Obj
local byPath, byClass, classes = {}, {}, {}
local function classObj(name)
    classes[name] = classes[name] or setmetatable({ name = name, addr = addr() }, Obj)
    return classes[name]
end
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
function Obj:GetFullName() return (self.class or 'Class') .. ' ' .. (self.path or ('/Script/X.' .. self.name)) end
function Obj:GetAddress() return self.addr end
function Obj:GetClass() return self.cls or classObj(self.class) end
function Obj:GetWorld() return self.world end
function Obj:K2_GetActorLocation() return { X = self.loc.x, Y = self.loc.y, Z = self.loc.z } end
function Obj:K2_GetActorRotation() return { Pitch = 0, Yaw = self.yaw or 0, Roll = 0 } end
function Obj:K2_SetActorLocationAndRotation(l, r) self.loc = { x = l.X, y = l.Y, z = l.Z }; self.yaw = r.Yaw return true end
function Obj:SetActorEnableCollision(on) self.collision = on end
function Obj:SetActorScale3D(v) self.scale = v.X end
function Obj:K2_GetComponentsByClass() local list = {} for _, c in ipairs(self.components or {}) do list[#list + 1] = { get = function() return c end } end return list end
function Obj:SetMobility(m) self.Mobility = m end
function Obj:SetStaticMesh(m) self.StaticMesh = m return true end
function Obj:SetSkeletalMeshAsset(m) self.SkeletalMesh = m; self.playing = nil return true end
function Obj:PlayAnimation(anim, loop) self.playing = anim; self.looping = loop end
function Obj:SetVisibility(v) self.visible = v end
function Obj:IsVisible() return self.visible ~= false end
function Obj:K2_GetPawn() return self.pawn end

local function tarray(items)
    local data = items or {}
    return setmetatable({}, {
        __index = function(_, k)
            if type(k) == 'number' then return data[k] end
            if k == 'GetArrayNum' then return function() return #data end end
            if k == 'Empty' then return function() for i = #data, 1, -1 do data[i] = nil end end end
            if k == 'items' then return data end
        end,
        __newindex = function(_, k, v) data[k] = v end,
    })
end

-- interaction classes, the game's Manage (a Blueprint, loaded on demand)
local NEXT = classObj('PlayShigawireReelInteraction')
local PREVIOUS = classObj('StoragePlaceableQuickDepositInteraction')
local SAVE = classObj('EnterTurretSeatInteraction')
local MANAGE_PATH = '/Game/Dune/Characters/Player/Interactions/Objects/BP_OpenPlaceableGUISecondaryInteraction.BP_OpenPlaceableGUISecondaryInteraction_C'
local MANAGE = classObj('BP_OpenPlaceableGUISecondaryInteraction_C')
local USE = classObj('BP_OpenPlaceableGUIMainInteraction_C')

-- models: path -> bounds (cm around the pivot); the asset registry lists them by package and name
local MODELS = {
    { '/Engine/EngineMeshes/Sphere', 'Sphere', { -50, -50, -50, 50, 50, 50 } },
    { '/Game/Dune/Environment/Props/Choam/Exchange_Console/Meshes/SM_Env_Prop_Choam_Exchange_Console', 'SM_Env_Prop_Choam_Exchange_Console', { -26.55, -44.9, 0, 26.55, 44.9, 132.5 } },
    { '/Game/Dune/Environment/Props/Choam/Table/Meshes/SM_Env_Prop_Choam_SideTable_02', 'SM_Env_Prop_Choam_SideTable_02', { -40, -40, 0, 40, 40, 70 } },
    { '/Game/Dune/Environment/Props/Choam/Table/Meshes/SM_Env_Prop_Choam_SideTable', 'SM_Env_Prop_Choam_SideTable', { -40, -40, 0, 40, 40, 60 } },
    { '/Game/Dune/Environment/Props/Choam/Table/Meshes/Extra/SM_Env_Prop_Choam_SideTable_Leg', 'SM_Env_Prop_Choam_SideTable_Leg', { -5, -5, 0, 5, 5, 60 } },
    { '/Game/Dune/Environment/Props/Hark/Meshes/SM_Env_Prop_Hark_Crate', 'SM_Env_Prop_Hark_Crate', { 0, -50, 0, 100, 50, 80 } },
    { '/Game/Dune/Environment/Rocks/Meshes/SM_Env_Rock_Cliff_Huge', 'SM_Env_Rock_Cliff_Huge', { -2500, -1500, -200, 2500, 1500, 1800 } },
    { '/Game/Dune/Maps/Some/SM_Broken', 'SM_Broken', nil }, -- does not load
}
-- skeletal meshes: a character on the game's human skeleton (plays the idle) and a vehicle on its own skeleton
local HUMAN = setmetatable({ name = 'SKEL_SK_Mannequin_Skeleton_Update', addr = addr() }, Obj)
local BUGGY = setmetatable({ name = 'SKEL_Buggy', addr = addr() }, Obj)
local SKELETAL = {
    { '/Game/Dune/NPCs/BakedCOIs/SK_Civilian_01', 'SK_Civilian_01', { 0, 0, 90, 40, 30, 90 }, HUMAN },
    { '/Game/Dune/Vehicles/Buggy/SK_Buggy', 'SK_Buggy', { 0, 0, 100, 300, 150, 100 }, BUGGY },
}
local IDLE_PATH = '/Game/Dune/Animations/Humans/Common/NPC/Dialog/Body/A_Human_NpcDialogue_Confident_Idle.A_Human_NpcDialogue_Confident_Idle'
local IDLE = setmetatable({ name = 'A_Human_NpcDialogue_Confident_Idle', addr = addr(), Skeleton = HUMAN }, Obj)
local meshes = { [IDLE_PATH] = IDLE }
for _, m in ipairs(SKELETAL) do
    local path, b = m[1] .. '.' .. m[2], m[3]
    meshes[path] = setmetatable({ name = m[2], addr = addr(), class = 'SkeletalMesh', path = path, Skeleton = m[4],
        GetBounds = function() return { Origin = { X = b[1], Y = b[2], Z = b[3] }, BoxExtent = { X = b[4], Y = b[5], Z = b[6] } } end }, Obj)
end
for _, m in ipairs(MODELS) do
    local path = m[1] .. '.' .. m[2]
    if m[3] then
        local b = m[3]
        meshes[path] = setmetatable({ name = m[2], addr = addr(), class = 'StaticMesh', path = path,
            GetBoundingBox = function() return { Min = { X = b[1], Y = b[2], Z = b[3] }, Max = { X = b[4], Y = b[5], Z = b[6] } } end }, Obj)
    end
end
local registry = setmetatable({ addr = addr(), name = 'AssetRegistryImpl' }, Obj)
function registry:GetAssetsByClass(classPath, out, sub)
    if classPath.PackageName ~= '/Script/Engine' then return end
    local list = classPath.AssetName == 'StaticMesh' and MODELS or classPath.AssetName == 'SkeletalMesh' and SKELETAL or {}
    for _, m in ipairs(list) do
        local data = { PackageName = FStr(m[1]), AssetName = FStr(m[2]) }
        out[#out + 1] = { get = function() return data end }
    end
end
local helpers = setmetatable({ addr = addr(), name = 'Default__AssetRegistryHelpers' }, Obj)
function helpers:GetAssetRegistry() return registry end

-- the input system: the hotbar's keys are off while the blacklist context is on
local contexts = {}
local inputs = setmetatable({ addr = addr(), name = 'Default__InputSystemUtils' }, Obj)
function inputs:HasInputContext(pc, c) return contexts[c.Name] == true end
function inputs:AddInputContext(pc, c) contexts[c.Name] = true end
function inputs:RemoveInputContext(pc, c) contexts[c.Name] = nil end

local manageLoaded = false
function StaticFindObject(path)
    if path == MANAGE_PATH then return manageLoaded and MANAGE or NULL end
    if path == '/Script/AssetRegistry.Default__AssetRegistryHelpers' then return helpers end
    if path == '/Script/DuneSandbox.Default__InputSystemUtils' then return inputs end
    local short = path:match('^/Script/[%w]+%.(%w+)$')
    if short and classes[short] then return classes[short] end
    if short then return classObj(short) end
    return byPath[path] or NULL
end
function LoadAsset(path)
    if path == MANAGE_PATH then manageLoaded = true return MANAGE end
    return meshes[path] or NULL
end
function FindAllOf(class)
    local list = {}
    for _, o in ipairs(byClass[class] or {}) do if not o.gone then list[#list + 1] = o end end
    return #list > 0 and list or nil
end
function FindFirstOf(class) return (FindAllOf(class) or {})[1] end
NativeSharedFolder = function() return 'shared' end -- WiseCore's shared Lua files are the repository's shared/ folder here
-- the prompt on screen (the game's W_InteractionFeedbackView_C): a live view whose text block shows `onScreen`
local onScreen = ''
local promptView = { IsValid = function() return true end, IsVisible = function() return true end,
    m_TargetName = { IsValid = function() return true end, GetText = function() return { ToString = function() return onScreen end } end,
        SetText = function(_, t) onScreen = t:ToString() end } }
local findAllWithoutPrompt = FindAllOf
function FindAllOf(class)
    if class == 'W_InteractionFeedbackView_C' then return { promptView } end
    return findAllWithoutPrompt(class)
end

local spawned = 0
local world = { addr = 0xBEEF }
function world:IsValid() return true end
function world:GetAddress() return self.addr end
local spawnedSkeletal = 0
function world:SpawnActor(cls, l, r)
    if cls and cls.name == 'SkeletalMeshActor' then
        spawnedSkeletal = spawnedSkeletal + 1
        local a = register({ loc = { x = l.X, y = l.Y, z = l.Z }, yaw = r.Yaw, world = world, collision = true },
            'SkeletalMeshActor', 'SkeletalMeshActor_' .. spawnedSkeletal)
        a.SkeletalMeshComponent = setmetatable({ addr = addr(), name = 'SkeletalMeshComponent0', visible = true, SkeletalMesh = NULL }, Obj)
        return a
    end
    spawned = spawned + 1
    local a = register({ loc = { x = l.X, y = l.Y, z = l.Z }, yaw = r.Yaw, world = world, collision = true },
        'StaticMeshActor', 'StaticMeshActor_' .. spawned)
    a.StaticMeshComponent = setmetatable({ addr = addr(), name = 'StaticMeshComponent0', visible = true, StaticMesh = NULL }, Obj)
    return a
end

local pawn = register({ loc = { x = 0, y = 0, z = 0 }, world = world }, 'BP_DunePlayerCharacter_C', 'Pawn_1')
register({ pawn = pawn, world = world }, 'PlayerController', 'PC_1')

-- the console: as placed, with the crate's decals and its prompt component
-- (a WiseCore piece: the Small Storage Container's class, building type WC_ModelViewer; `row` for a game container)
local function console(name, x, y, z, yaw, row)
    local a = register({ loc = { x = x, y = y, z = z }, yaw = yaw, world = world }, 'BP_SpiceSiloContainer_C', name)
    a.m_BuildingType = { Name = { ToString = function() return row or 'WC_ModelViewer' end } }
    a.decals = setmetatable({ addr = addr(), name = 'Decals', visible = true, cls = classObj('StaticMeshDecalsComponent'),
        StaticMesh = setmetatable({ addr = addr(), name = 'SM_Env_Prop_Neut_Crate_Spice_01_A_MD' }, Obj) }, Obj)
    -- the console model's own labels (the hand scanner's overlay): left alone
    a.ownDecals = setmetatable({ addr = addr(), name = 'OwnDecals', visible = true, cls = classObj('StaticMeshDecalsComponent'),
        StaticMesh = setmetatable({ addr = addr(), name = 'SM_DLC_B1C2_Env_Prop_ForgotEco_HandscannerConsole_MD' }, Obj) }, Obj)
    a.components = { a.decals, a.ownDecals }
    a.m_InteractionsComponent = register({ m_InteractionList = tarray({ USE, PREVIOUS, MANAGE }),
        m_InteractableDisplayName = FText(''), m_MaxNumInteractionsWithoutWheel = 2 }, 'InteractableBaseComponent', name .. '.InteractionsComponent')
    a.m_PlaceableDisplayCustomName = FStr('##SpiceSilo_Placeable')
    return a
end
local function header(a) return a.m_InteractionsComponent.m_InteractableDisplayName:ToString() end
local function listOf(a) return a.m_InteractionsComponent.m_InteractionList.items end

-- the game's side of a prompt line: a per-look interaction object of class cls looking at target
local function look(cls, target)
    local i = setmetatable({ cls = cls, m_DisplayName = FText('Reel'), addr = addr(), name = 'look', class = 'Interaction' }, Obj)
    i.GetTargetActor = function() return target end
    return { get = function() return i end }, i
end
local CAN = '/Script/DuneSandbox.Interaction:CanActivateInteraction'
local DONE = '/Script/DuneSandbox.Interaction:OnCompleteInteraction'
local function use(cls, target) hooks[DONE]((look(cls, target))) end

-- ---- load ---------------------------------------------------------------------------------------------------------
dofile('ModelViewer/Scripts/main.lua')
local VERSION = readFile('ModelViewer/mod.json'):match('"version"%s*:%s*"([^"]*)"')
check(logged('ready %(' .. VERSION:gsub('%.', '%%.') .. '%): prompts on; preview 3 x 3 tiles, 2 walls high; 120 cm from the console')
    and hooks[CAN] and hooks[DONE], 'loads with its version and the default settings, prompts on')
check(binds[Key.ONE] and binds[Key.FOUR] and binds[53] == nil, 'number keys 1-4 are bound, and only those')
manageLoaded = false
scan()
check(not logged('models listed'), 'with no console, the models are not listed')
check(not manageLoaded, 'with no console, the Manage class is not looked up (it misses in a map without a base, 28 ms every second)')

local chest = console('Chest_1', 3000, 3000, 500, 0, 'SpiceSilo_Placeable') -- one of the game's own Small Storage Containers
local box = console('Viewer_1', 1000, 2000, 500, 90)
scan()
check(header(chest) == '' and #listOf(chest) == 3 and chest.decals.visible == true,
    'a game Small Storage Container (same class, another row) is left alone: its prompt, title and decals')
check(logged('10 models listed'), 'the first console lists every model in the asset registry (static and skeletal)')
check(header(box) == 'Model Viewer (1 / 10): all models\nSphere\n/Engine/EngineMeshes\n100 x 100 x 100 cm\n'
    .. '1 2  folder back / on     3 4  ten back / on\nRename this console in Manage to search',
    'title: position, search, name, folder, size, the number keys, and how to search')
local lines = listOf(box)
check(#lines == 4 and lines[1] == NEXT and lines[2] == PREVIOUS and lines[3] == SAVE and lines[4] == MANAGE,
    'lines: E Next model, F Previous model, hold E Save the path, hold F Manage')
check(box.decals.visible == false, "the crate's decals are hidden")
check(box.ownDecals.visible == true, "the console model's own decals are left alone")
local preview = byPath['/Game/Test/World.World:PersistentLevel.StaticMeshActor_1']
check(spawned == 1 and preview.StaticMeshComponent.StaticMesh.name == 'Sphere' and preview.collision == false
    and preview.StaticMeshComponent.Mobility == 2 and preview.scale == 1, 'one preview, showing the model at full size, movable, without collision')
-- yaw 90: the build arrow (the piece's +Y) points to world -X: the model stands that way, facing the piece's +X (yaw 90)
check(near(preview.loc.x, 1000 - (120 + math.sqrt(2) * 50)) and near(preview.loc.y, 2000) and near(preview.loc.z, 550)
    and preview.yaw == 90, "the model stands where the build arrow points, 120 cm clear of the console's middle, its bottom on the floor")

-- search: rename the console
box.m_PlaceableDisplayCustomName = FStr('Choam TABLE')
scan()
check(header(box):match('^[^\n]*') == 'Model Viewer (1 / 3): Choam TABLE' and header(box):find('\nSM_Env_Prop_Choam_SideTable\n', 1, true),
    'the console name is the search: words in any case and order, folder by folder, names in order')
check(preview.StaticMeshComponent.StaticMesh.name == 'SM_Env_Prop_Choam_SideTable' and near(preview.loc.z, 500)
    and near(preview.loc.x, 1000 - (120 + math.sqrt(2) * 40)), 'the preview follows')
onScreen = header(box) -- the player looks at the console
use(NEXT, box)
check(onScreen == header(box), 'the title on screen changes at once, without looking away')
check(header(box):find('\nSM_Env_Prop_Choam_SideTable_02\n', 1, true) and header(box):match('^[^\n]*'):find('(2 / 3)', 1, true)
    and preview.StaticMeshComponent.StaticMesh.name == 'SM_Env_Prop_Choam_SideTable_02', 'E: the next model, at once')
use(PREVIOUS, box); use(PREVIOUS, box)
check(header(box):find('\nSM_Env_Prop_Choam_SideTable_Leg\n', 1, true) and header(box):find('Table/Meshes/Extra', 1, true),
    'F: the previous model, wrapping round; a subfolder comes after its folder')
local self, i = look(NEXT, box)
check(hooks[CAN](self) == true and i.m_DisplayName:ToString() == 'Next model', 'our lines show on our console, titled')
local chest = register({ loc = { x = 0, y = 0, z = 0 }, world = world }, 'BP_StorageContainer_C', 'Chest_1')
self, i = look(NEXT, chest)
check(hooks[CAN](self) == nil and i.m_DisplayName:ToString() == 'Reel', 'the same class elsewhere: untouched')

-- hold E: save
use(SAVE, box)
local saved = readFile(pickedFile)
check(saved and saved:find('/Game/Dune/Environment/Props/Choam/Table/Meshes/Extra/SM_Env_Prop_Choam_SideTable_Leg.SM_Env_Prop_Choam_SideTable_Leg    ; 10 x 10 x 60 cm', 1, true)
    and header(box):find('SM_Env_Prop_Choam_SideTable_Leg   (saved)', 1, true), 'hold E saves the path and size to picked.txt; the title says so')
use(SAVE, box)
local _, count = readFile(pickedFile):gsub('\n', '')
check(count == 4, 'a second save adds a line (two header lines)')

-- number keys while looking at the console; the hotbar is off meanwhile
now = now + 1 -- the last look at the console (above) is long gone
binds[Key.ONE]()
check(header(box):find('SM_Env_Prop_Choam_SideTable_Leg', 1, true), 'a number key does nothing unless the player looks at the console')
hooks[CAN]((look(NEXT, box)))
run(100)
check(contexts.RadialShortcutsBlacklist == true, "looking at the console switches the hotbar's 1-8 off")
binds[Key.ONE]()
check(header(box):find('\nSM_Env_Prop_Choam_SideTable\n', 1, true), '1: the previous folder (its first model)')
binds[Key.TWO]()
check(header(box):find('\nSM_Env_Prop_Choam_SideTable_Leg   (saved)\n', 1, true), '2: the next folder (the model saved last says so)')
binds[Key.TWO]()
check(header(box):find('\nSM_Env_Prop_Choam_SideTable\n', 1, true), '2 from the last folder wraps to the first')
binds[Key.FOUR]()
check(header(box):match('^[^\n]*'):find('(2 / 3)', 1, true), '4: ten on, wrapping round (11 of 3 is 2)')
binds[Key.THREE]()
check(header(box):match('^[^\n]*'):find('(1 / 3)', 1, true), '3: ten back')
now = now + 1
run(100)
check(contexts.RadialShortcutsBlacklist == nil, 'looking away switches the hotbar back on')

-- a model that does not load, and a search with no match
box.m_PlaceableDisplayCustomName = FStr('broken')
scan()
check(header(box):find('does not load', 1, true) and preview.StaticMeshComponent.visible == false, 'a model that does not load: said so, preview hidden')
box.m_PlaceableDisplayCustomName = FStr('nothing like this')
scan()
check(header(box) == 'Model Viewer: no model matches "nothing like this"\nRename this console in Manage to search', 'no match: said so')
box.m_PlaceableDisplayCustomName = FStr('hark crate')
scan()
-- the crate's pivot is at its side (bounds x 0..100): its middle still stands where a centred model's would
check(preview.StaticMeshComponent.visible == true and near(preview.loc.x, 1000 - (120 + math.sqrt(2) * 50))
    and near(preview.loc.y, 2000 - 50), 'a model with its pivot off-centre is placed by its middle')
box.m_PlaceableDisplayCustomName = FStr('cliff huge')
scan()
local s = 1536 / 5000 -- 50 x 30 x 20 m: the width is what limits it (3 tiles)
check(near(preview.scale, s) and header(box):find('\n5000 x 3000 x 2000 cm   (shown at 31%)\n', 1, true)
    and near(preview.loc.z, 500 + 200 * s) and near(preview.loc.y, 2000)
    and near(preview.loc.x, 1000 - (120 + math.sqrt((5000 * s) ^ 2 + (3000 * s) ^ 2) / 2)),
    'a model bigger than 3 x 3 tiles or 2 walls high is shown smaller (31%), on the floor; the title keeps its real size')
box.m_PlaceableDisplayCustomName = FStr('hark crate')
scan()
check(preview.scale == 1, 'the next small model is full size again')

-- the console is dismantled: its preview hides; a new console reuses it
box.gone = true
scan()
check(preview.StaticMeshComponent.visible == false, "a removed console's preview is hidden")
local box2 = console('Viewer_2', -500, 0, 100, 0)
scan()
-- yaw 0: the build arrow points to world +Y
check(spawned == 1 and preview.StaticMeshComponent.visible == true and near(preview.loc.y, 0 + 120 + math.sqrt(2) * 50)
    and header(box2):match('^[^\n]*') == 'Model Viewer (1 / 10): all models', 'a new console reuses the hidden preview')

-- settings: listed in the NBS Settings menu, and a change there applies at once to the model shown
check(shared['NBS/Settings/v1/mods'] == 'ModelViewer;' and shared['NBS/Settings/v1/ModelViewer/info']:find('"version":"' .. VERSION .. '"', 1, true)
    and shared['NBS/Settings/v1/ModelViewer/status']:find('"state":"on"', 1, true), 'listed in the NBS Settings menu, version and status')
box2.m_PlaceableDisplayCustomName = FStr('cliff huge')
scan()
local iniFile = os.tmpname()
writeFile(iniFile, (readFile('ModelViewer/mod.ini'):gsub('Width=3', 'Width=1'):gsub('Depth=3', 'Depth=1'):gsub('Height=2', 'Height=1')
    :gsub('Distance=120', 'Distance=300')))
redirect['ModelViewer/mod.ini'] = iniFile
shared['NBS/Settings/v1/ModelViewer/request'] = 1
scan()
local s1 = 512 / 5000 -- one tile deep now limits the 50 m cliff
check(logged('settings applied: preview 1 x 1 tiles, 1 walls high; 300 cm from the console')
    and shared['NBS/Settings/v1/ModelViewer/ack'] == 1 and shared['NBS/Settings/v1/ModelViewer/reply']:find('complete', 1, true),
    'a change in the NBS Settings menu applies at once')
check(near(preview.scale, s1) and header(box2):find('(shown at 10%)', 1, true)
    and near(preview.loc.y, 300 + math.sqrt((5000 * s1) ^ 2 + (3000 * s1) ^ 2) / 2),
    'the model shown follows at once: 1 x 1 tiles, 1 wall high, 300 cm from the console')
os.remove(iniFile)

-- skeletal meshes: searching "skeletal" lists them; a character on the human skeleton plays the standing idle on its
-- own preview (the static preview hidden), anything else stands still; a saved character is tagged for the sorter
box2.m_PlaceableDisplayCustomName = FStr('skeletal')
scan()
local skel = byClass['SkeletalMeshActor'] and byClass['SkeletalMeshActor'][1]
check(skel and spawnedSkeletal == 1 and skel.SkeletalMeshComponent.SkeletalMesh.name == 'SK_Civilian_01'
    and skel.SkeletalMeshComponent.playing == IDLE and skel.SkeletalMeshComponent.looping == true and skel.collision == false
    and skel.SkeletalMeshComponent.Mobility == 2, 'a character: its own preview, the idle looping, movable, no collision')
check(header(box2):match('^[^\n]*') == 'Model Viewer (1 / 2): skeletal' and header(box2):find('SK_Civilian_01   (character)', 1, true)
    and preview.StaticMeshComponent.visible == false and skel.SkeletalMeshComponent.visible == true,
    '"skeletal" finds both; titled a character; the static preview is hidden')
check(near(skel.loc.z, 100), 'standing on the floor (its bounds start at its feet)')
local self2 = look(NEXT, box2)
hooks[CAN](self2)
use(NEXT, box2)
check(skel.SkeletalMeshComponent.SkeletalMesh.name == 'SK_Buggy' and skel.SkeletalMeshComponent.playing == nil
    and header(box2):find('SK_Buggy   (skeletal)', 1, true), 'another skeleton (a vehicle): shown, no idle, titled skeletal')
use(PREVIOUS, box2)
use(SAVE, box2)
check(readFile(pickedFile):find('SK_Civilian_01.SK_Civilian_01    ; 80 x 60 x 180 cm, character', 1, true),
    'a saved character is tagged "character" in picked.txt (the sorter\'s looks)')
box2.m_PlaceableDisplayCustomName = FStr('cliff huge')
scan()
check(skel.SkeletalMeshComponent.visible == false and preview.StaticMeshComponent.visible == true, 'back to a static model: the skeletal preview hides')

check(#nullTouches == 0, 'no UE4SS method is ever used on a null object (would crash the game)\n' .. (nullTouches[1] or ''))

os.remove(pickedFile)
print = io.write
io.write(passed .. ' checks passed\n')
