-- Offline test of ATM/Scripts (main.lua, game.lua, prompt.lua, models.lua) against a fake UE4SS and a fake game, built
-- from what was measured on 2026-11-30 (MODDING-NOTES "The bank"): placed ATMs among a build preview and a hidden copy;
-- the borrowed prompt classes; the bankers' conversation started with DialoguePlayerComponent:StartDialogueFromData on
-- a speaker (a copy of the bankers' NPC class, deferred-spawned with no AI); a start that fails at once
-- (ServerOnDialogueStartFailed) when the game's conversation state is stuck (server byte 3 after m_PlayerCharacter);
-- the prompt box as a child of the interactions component at 98 cm.
-- Run from the repository root: lua5.4 ATM/tests/main_test.lua
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end
local function near(a, b, eps) return math.abs(a - b) < (eps or 1e-6) end

local logs = {}
local function logged(text) for _, l in ipairs(logs) do if l:find(text, 1, true) then return true end end return false end

-- ---- objects: UE4SS's methods on null or dead objects crash the game; every such use fails the test ---------------
local touches = {}
local function touched(what) touches[#touches + 1] = what .. debug.traceback('', 3) end
local NULL = setmetatable({}, { __index = function(_, k)
    if k == 'IsValid' then return function() return false end end
    touched('null.' .. tostring(k))
    return function() return NULL end
end })
local byPath, nextAddr = {}, 0x10000
local Base = {}
function Base.IsValid(o) return not o.gone end
function Base.GetAddress(o) if o.gone then touched('gone.GetAddress') end return o.addr end
function Base.GetFullName(o) if o.gone then touched('gone.GetFullName') end return o.cls .. ' ' .. o.path end
function Base.GetFName(o) if o.gone then touched('gone.GetFName') end return { ToString = function() return o.name end } end
function Base.GetClass(o) if o.gone then touched('gone.GetClass') end return o.class or NULL end
local function new(kind, t)
    nextAddr = nextAddr + 0x100
    t.addr = nextAddr
    t.cls = t.cls or 'Object'
    t.name = t.name or ('obj_' .. nextAddr)
    t.path = t.path or ('/Game/Test.Test:PersistentLevel.' .. t.name)
    byPath[t.path] = t
    return setmetatable(t, { __index = function(_, k)
        local v = kind[k] or Base[k]
        if v ~= nil and type(v) == 'function' and t.gone and k ~= 'IsValid' then touched('gone.' .. k) end
        return v
    end })
end
local function text(s) return { ToString = function() return s end } end
FText, FName = text, text
NAME_None = text('None')

-- a UE4SS TArray of objects: elements come as wrappers with get()
local function tarray(items)
    local a = { items = items or {} }
    return setmetatable(a, { __index = function(t, k)
        if k == 'GetArrayNum' then return function() return #t.items end end
        if k == 'Empty' then return function() t.items = {} end end
        if type(k) == 'number' then
            local v = t.items[k]
            return v and { get = function() return v end } or nil
        end
    end, __newindex = function(t, k, v) t.items[k] = v end })
end

-- ---- classes and assets -------------------------------------------------------------------------------------------
local function class(name, path) return new({}, { name = name, cls = 'Class', path = path or ('/Script/DuneSandbox.' .. name) }) end
-- An ATM is a WiseCore piece: the Small Storage Container's game class, with building type (row) WC_ATM
local ATM_CLASS = new({}, { name = 'BP_SpiceSiloContainer_C', cls = 'BlueprintGeneratedClass',
    path = '/Game/Dune/Environment/Props/Interactables/BP_SpiceSiloContainer.BP_SpiceSiloContainer_C' })
local USE_CLASS = class('PetAnimalInteraction')
local MODEL_CLASS = class('StoragePlaceableQuickDepositInteraction')
local MANAGE_CLASS = new({}, { name = 'BP_OpenPlaceableGUISecondaryInteraction_C', cls = 'BlueprintGeneratedClass',
    path = '/Game/Dune/Characters/Player/Interactions/Objects/BP_OpenPlaceableGUISecondaryInteraction.BP_OpenPlaceableGUISecondaryInteraction_C' })
local BOX_CLASS = class('BoxComponent', '/Script/Engine.BoxComponent')
local VIEW_CLASS = class('ControlPointMeshComponent', '/Script/Landscape.ControlPointMeshComponent')
local VIEW_ACTOR_CLASS = class('StaticMeshActor', '/Script/Engine.StaticMeshActor')
local SPEAKER_CLASS = new({}, { name = 'BP_Baked_IdleCivilian_C', cls = 'BlueprintGeneratedClass',
    path = '/Game/Dune/AI/Characters/Npc_Civilian/Characters/BP_Baked_IdleCivilian.BP_Baked_IdleCivilian_C' })
class('DialoguePlayerComponent:StartDialogueFromData', '/Script/DuneSandbox.DialoguePlayerComponent:StartDialogueFromData')

local M = dofile('ATM/Scripts/models.lua')
for _, m in ipairs(M.LIST) do new({}, { name = m.path:match('%.([^.]+)$'), cls = m.kind == 'static' and 'StaticMesh' or 'SkeletalMesh', path = m.path }) end
local CUBE = new({}, { name = 'Cube', cls = 'StaticMesh', path = '/Engine/BasicShapes/Cube.Cube' })
-- the conversation asset: its nodes' voices and face animations (soft pointers), as read on 2026-11-30 (player nodes
-- have none)
-- a TArray of int32, as UE4SS gives it: plain numbers, Empty, assignment (growing at the end)
local function numarray(list)
    local a = { items = list }
    return setmetatable(a, { __index = function(t, k)
        if k == 'GetArrayNum' then return function() return #t.items end end
        if k == 'Empty' then return function() t.items = {} end end
        if type(k) == 'number' then return t.items[k] end
    end, __newindex = function(t, k, v)
        assert(type(k) == 'number' and k >= 1 and k <= #t.items + 1, 'TArray assignment past the end')
        t.items[k] = v
    end })
end
local function linksOf(node) return table.concat(node.Links.items, ' ') end
local VOICED = {}
local nodesList = {}
for i = 1, 6 do
    local audio = i % 2 == 0 and ('/Game/Dune/Audio/DuneEvents/VODialogue/vod_urbano_montag_nf7w0_dia_0' .. i) or ''
    local anim = i % 2 == 0 and ('/Game/Dune/Animations/Humans/Common/NPC/Dialog/Face/Arrakeen/UrbanoMontag/A_vod_dia_0' .. i) or ''
    nodesList[i] = { ID = i, NodeId = 1000 + i, Links = numarray({}), AudioEvent = { soft = audio }, Animation = { soft = anim } }
    if audio ~= '' then VOICED[#VOICED + 1] = { i = i, audio = audio, anim = anim } end
end
-- the welcome line and the small talk reply, as read live (2026-11-30)
local WELCOME, SMALL_TALK = nodesList[5], { ID = 8, NodeId = 42576481, Links = numarray({ 14 }),
    AudioEvent = { soft = '' }, Animation = { soft = '' } }
WELCOME.NodeId, WELCOME.Links = 28349374, numarray({ 1, 2, 62, 8, 63 })
nodesList[7] = SMALL_TALK
local TREE = new({}, { name = 'DA_Dialogue_nf7w0', cls = 'Dialogue', path = '/Game/Dune/NPCs/Dialogue/Generated/DA_Dialogue_nf7w0.DA_Dialogue_nf7w0',
    Name = text('Urbano Montag'), Data = tarray(nodesList) })
-- Velma Udec's own conversation, as read from the game's files (2026-12-24): her welcome line, her small talk reply, a voiced line
local HER_WELCOME = { ID = 29, NodeId = 58356671, Links = numarray({ 1, 2, 28, 5, 63 }),
    AudioEvent = { soft = '/Game/Dune/Audio/DuneEvents/VODialogue/vod_velma_udec_smwql_greet_03' },
    Animation = { soft = '/Game/Dune/Animations/Humans/Common/NPC/Dialog/Face/Locations/HarkoVillage/VelmaUdec/A_vod_velma_udec_smwql_greet_03' } }
local HER_NODES = { { ID = 5, NodeId = 20081361, Links = numarray({ 32 }), AudioEvent = { soft = '' }, Animation = { soft = '' } }, HER_WELCOME }
local HER_TREE = new({}, { name = 'DA_Dialogue_smwql', cls = 'Dialogue', path = '/Game/Dune/NPCs/Dialogue/Generated/DA_Dialogue_smwql.DA_Dialogue_smwql',
    Name = text('Velma Udec'), Data = tarray(HER_NODES) })
local function herVoice() return HER_WELCOME.AudioEvent.soft ~= '' and HER_WELCOME.Animation.soft ~= '' end
local function voices() -- the voiced nodes that still have their voice and face animation
    local n = 0
    for _, v in ipairs(VOICED) do
        local node = nodesList[v.i]
        if node.AudioEvent.soft == v.audio and node.Animation.soft == v.anim then n = n + 1 end
    end
    return n
end
local function silent() -- every node without voice or face animation
    for _, node in ipairs(nodesList) do if node.AudioEvent.soft ~= '' or node.Animation.soft ~= '' then return false end end
    return true
end

-- ---- the player, the conversation system --------------------------------------------------------------------------
local game = { inDialogue = false, startMode = 'ok', starts = {}, window = nil, messages = {}, stuck = false }
local pawn = new({}, { name = 'BP_DunePlayerCharacter_C_1', cls = 'BP_DunePlayerCharacter_C' })
local hud = new({ GetActiveWindow = function() return game.window or NULL end }, { name = 'BP_DuneHUD_C_1' })
local hooks = {}
local function fire(path, self, ...)
    for _, h in ipairs(hooks[path] or {}) do
        if h.pre then h.pre(self, ...) end
        if h.post then local r = h.post(self, ...) if r ~= nil then return r end end
    end
end
-- the component's bytes right after m_PlayerCharacter (@568): +8 unknown, +9 client state, +10 server state
local DPC_STATE = { 0, 1, 1, 1 }
local dpcClass = class('DialoguePlayerComponentClass', '/Script/DuneSandbox.DialoguePlayerComponent')
dpcClass.ForEachProperty = function(_, fn)
    for _, p in ipairs({ { 'm_DialogueState', 560 }, { 'm_PlayerCharacter', 568 } }) do
        fn({ GetFName = function() return text(p[1]) end, GetOffset_Internal = function() return p[2] end })
    end
end
local dpc = new({
    StartDialogueFromData = function(self, npc, soft)
        local hers = soft.soft == HER_TREE.path
        game.starts[#game.starts + 1] = { npc = npc, soft = soft, name = (hers and HER_TREE or TREE).Name:ToString(),
            voiced = hers and herVoice() or not hers and voices() == #VOICED, silent = not hers and silent(),
            replies = linksOf(hers and HER_WELCOME or WELCOME), mouth = npc.Mesh.bDisableMorphTarget == false }
        if game.stuck then
            fire('/Script/DuneSandbox.DialoguePlayerComponent:ServerOnDialogueStartFailed', { get = function() return self end })
            return
        end
        if game.startMode == 'ok' then
            game.inDialogue = true
            DPC_STATE[2], DPC_STATE[3] = 3, 3
        end
    end,
}, { name = 'DialoguePlayerComponent', cls = 'DialoguePlayerComponent', class = dpcClass, m_DialogueState = NULL })
local pc = new({}, { name = 'BP_DunePlayerController_C_1', cls = 'BP_DunePlayerController_C', Pawn = pawn, MyHUD = hud,
    m_DialoguePlayerComponent = dpc })
local function endConversation()
    game.inDialogue = false
    DPC_STATE[2], DPC_STATE[3] = 1, 1
end

new({ IsPlayerInDialogue = function(_, p) return p == pawn and game.inDialogue end },
    { name = 'Default__DuneDialogueUtilities', path = '/Script/DuneSandbox.Default__DuneDialogueUtilities' })
local coins, credit = 144, 25233961
new({ GetCurrencyInInventory = function() return coins end, GetCurrencyInVirtualWallet = function() return credit end },
    { name = 'Default__CurrencyUtilities', path = '/Script/DuneSandbox.Default__CurrencyUtilities' })
new({
    MakeSoftObjectPath = function(_, s) return { path = s } end,
    Conv_SoftObjPathToSoftObjRef = function(_, p) return { soft = p.path } end,
    Conv_SoftObjectReferenceToString = function(_, r) return text(r.soft) end, -- an FString wrapper (or a Lua string)
}, { name = 'Default__KismetSystemLibrary', path = '/Script/Engine.Default__KismetSystemLibrary' })
new({ ClientCommuninetMessage = function(_, _, _, _, _, _, args) game.messages[#game.messages + 1] = args[1] end },
    { name = 'CommuninetComponent_1', cls = 'CommuninetComponent' })

-- ---- speakers -----------------------------------------------------------------------------------------------------
local speakers = {}
local Npc = {}
function Npc.K2_GetActorLocation(n) return { X = n.loc.X, Y = n.loc.Y, Z = n.loc.Z } end
function Npc.K2_GetActorRotation(n) return { Pitch = 0, Yaw = n.yaw, Roll = 0 } end
function Npc.K2_SetActorLocationAndRotation(n, l, r) n.loc = { X = l.X, Y = l.Y, Z = l.Z } n.yaw = r.Yaw n.moves = n.moves + 1 end
function Npc.SetActorEnableCollision(n, on) n.collision = on end
function Npc.K2_DestroyActor(n) n.destroyed = true end -- stays valid until a garbage collection, as in the game
local SkMesh = {}
function SkMesh.SetSkeletalMeshAsset(m, sk) m.SkeletalMesh = sk m.sets = m.sets + 1 end
function SkMesh.SetVisibility(m, v) m.visible = v end
function SkMesh.SetHiddenInGame(m, h) m.hidden = h end
local Move = {}
function Move.DisableMovement(c) c.disabled = true end
function Move.SetComponentTickEnabled(c, on) c.ticking = on end
local makeViewActor -- below, after the mesh fakes
new({
    BeginDeferredActorSpawnFromClass = function(_, ctx, cls, xf)
        if cls == VIEW_ACTOR_CLASS then return makeViewActor(xf) end
        if cls ~= SPEAKER_CLASS then return NULL end
        local npc = new(Npc, { name = 'BP_Baked_IdleCivilian_C_' .. (#speakers + 1), cls = 'BP_Baked_IdleCivilian_C', AutoPossessAI = 3,
            loc = { X = xf.Translation.X, Y = xf.Translation.Y, Z = xf.Translation.Z },
            yaw = math.deg(math.atan(xf.Rotation.Z, xf.Rotation.W)) * 2, moves = 0, collision = true, m_Name = text('None'),
            Mesh = new(SkMesh, { SkeletalMesh = NULL, sets = 0, bDisableMorphTarget = true, visible = true, hidden = false }),
            CharacterMovement = new(Move, { disabled = false, ticking = true }) })
        npc.spawnedBy = ctx
        speakers[#speakers + 1] = npc
        return npc
    end,
    FinishSpawningActor = function(_, npc) npc.finishedWithAI = npc.AutoPossessAI end,
}, { name = 'Default__GameplayStatics', path = '/Script/Engine.Default__GameplayStatics' })

-- ---- ATMs ---------------------------------------------------------------------------------------------------------
local StaticMesh = {}
local everSet = {} -- { component, mesh }: every mesh any component was given, the whole run
function StaticMesh.SetStaticMesh(c, m) c.StaticMesh = m everSet[#everSet + 1] = { c = c, m = m } end
function StaticMesh.SetRelativeScale3D(c, s) c.scale = { X = s.X, Y = s.Y, Z = s.Z } c.RelativeScale3D = c.scale end
function StaticMesh.K2_SetRelativeLocationAndRotation(c, l) c.rel = { X = l.X, Y = l.Y, Z = l.Z } end
function StaticMesh.SetVisibility(c, v) c.visible = v end
function StaticMesh.IsVisible(c) return c.visible end
function StaticMesh.SetMobility(c, m) c.mobility = m end
function StaticMesh.SetCollisionProfileName(c, n) c.profile = n:ToString() end
function StaticMesh.K2_AttachToComponent(c, parent, socket, l, r, sc, weld) c.parent = parent c.attachRules = { l, r, sc } end
function StaticMesh.GetAttachParent(c) return c.parent or NULL end
local Box = {}
function Box.SetBoxExtent(b, e) b.extent = { X = e.X, Y = e.Y, Z = e.Z } end
function Box.K2_SetRelativeLocationAndRotation(b, l) b.rel = { X = l.X, Y = l.Y, Z = l.Z } end
function Box.GetAttachParent(b) return b.parent end
local Atm = {}
function Atm.K2_GetActorLocation(a) return { X = a.loc.X, Y = a.loc.Y, Z = a.loc.Z } end
function Atm.K2_GetActorRotation(a) return { Pitch = 0, Yaw = a.yaw, Roll = 0 } end
function Atm.K2_GetComponentsByClass(a, c)
    if c == BOX_CLASS then return { { get = function() return a.box end } } end
    return {}
end
function Atm.K2_GetRootComponent(a) return a.root end
-- Nothing may be added to a piece: the base's Sub-Fief Console hangs a plain copy of every static mesh component of
-- its pieces on it (live 2026-11-30: a plain, humming copy of ATM 0.3.2's terminal). Counted, never made.
function Atm.AddComponentByClass(a) a.added = (a.added or 0) + 1 return NULL end

-- ---- views: StaticMeshActors of the mod's ----------------------------------------------------------------------------
local viewActors = {}
local ViewActor = {}
function ViewActor.K2_GetActorLocation(v) return { X = v.loc.X, Y = v.loc.Y, Z = v.loc.Z } end
function ViewActor.K2_GetActorRotation(v) return { Pitch = 0, Yaw = v.yaw, Roll = 0 } end
function ViewActor.K2_SetActorLocationAndRotation(v, l, r) v.loc = { X = l.X, Y = l.Y, Z = l.Z } v.yaw = r.Yaw v.moves = v.moves + 1 end
function ViewActor.SetActorEnableCollision(v, on) v.collision = on end
function ViewActor.K2_DestroyActor(v) v.destroyed = true end
function ViewActor.K2_GetRootComponent(v) return v.StaticMeshComponent end
function ViewActor.K2_GetComponentsByClass(v, c)
    local list = {}
    if c == VIEW_CLASS then for _, m in ipairs(v.meshes) do list[#list + 1] = { get = function() return m end } end end
    return list
end
-- AddComponentByClass(class, bManualAttachment, relative transform, bDeferredFinish). Live (2026-11-30) a component it
-- made with bManualAttachment false was attached to nothing, at the world's origin: here it never attaches.
function ViewActor.AddComponentByClass(v, c, manual, xf, deferred)
    if c ~= VIEW_CLASS or deferred ~= false then return NULL end
    local m = new(StaticMesh, { name = 'ControlPointMeshComponent_' .. (#v.meshes + 1), class = VIEW_CLASS, visible = true,
        StaticMesh = NULL, profile = 'BlockAll', mobility = 0 })
    v.meshes[#v.meshes + 1] = m
    return m
end
makeViewActor = function(xf)
    local v = new(ViewActor, { name = 'StaticMeshActor_' .. (#viewActors + 1), cls = 'StaticMeshActor',
        loc = { X = xf.Translation.X, Y = xf.Translation.Y, Z = xf.Translation.Z },
        yaw = math.deg(math.atan(xf.Rotation.Z, xf.Rotation.W)) * 2, moves = 0, collision = true, meshes = {},
        StaticMeshComponent = new(StaticMesh, { name = 'StaticMeshComponent0', StaticMesh = NULL, visible = true, mobility = 0 }) })
    viewActors[#viewActors + 1] = v
    return v
end
-- The live view on an ATM's spot, or nil.
local function viewOf(a)
    local found
    for _, v in ipairs(viewActors) do
        if not (v.gone or v.destroyed) and math.abs(v.loc.X - a.loc.X) < 1 and math.abs(v.loc.Y - a.loc.Y) < 1
            and math.abs(v.loc.Z - a.loc.Z) < 1 then
            assert(not found, 'two views on one ATM')
            found = v
        end
    end
    return found
end

local placed = {}
local function makeAtm(o)
    local inter = new({}, { name = 'InteractionsComponent', RelativeLocation = { X = 0, Y = 0, Z = 98 },
        m_InteractionList = tarray({ class('OpenMain') }), m_MaxNumInteractionsWithoutWheel = 2,
        m_InteractableDisplayName = text('Small Storage Container') })
    local a = new(Atm, { name = 'BP_SpiceSiloContainer_C_' .. (#placed + 1), cls = 'BP_SpiceSiloContainer_C', class = ATM_CLASS,
        m_BuildingType = { Name = text(o.row or 'WC_ATM') },
        loc = o.loc or { X = 1000, Y = 2000, Z = 300 }, yaw = o.yaw or 30,
        m_bIsHologram = o.hologram or false, bHidden = o.hidden or false,
        EntityId = { m_Id = o.entity or 0 }, m_TotemOwnerEntityId = { m_Id = o.totem or 0 },
        m_PlaceableDisplayCustomName = text(o.custom or ('##' .. (o.row or 'WC_ATM'))),
        m_InteractionsComponent = inter,
        SM_Base = new(StaticMesh, { name = 'SM_Base', StaticMesh = byPath[M.LIST[4].path], visible = true }),
        root = new({}, { name = 'Root', cls = 'SceneComponent' }),
        box = new(Box, { name = 'InteractionsComponentAutoBoxCollision', parent = inter }) })
    placed[#placed + 1] = a
    return a
end

-- ---- UE4SS globals ------------------------------------------------------------------------------------------------
function StaticFindObject(path)
    local o = byPath[path]
    if o and not o.gone then return o end
    game.misses = (game.misses or 0) + 1
    return NULL
end
function LoadAsset(path)
    local o = byPath[path] or byPath[path .. '.' .. (path:match('/([^/]+)$') or '')]
    if o then return o, true end
    return NULL, false
end
function FindAllOf(name)
    local list = {}
    if name == 'BP_SpiceSiloContainer_C' then for _, a in ipairs(placed) do if not a.gone then list[#list + 1] = a end end end
    if name == 'DunePlayerController' then list = { pc } end
    if name == 'CommuninetComponent' then list = { byPath['/Game/Test.Test:PersistentLevel.CommuninetComponent_1'] } end
    if #list == 0 then return nil end
    return list
end
function FindFirstOf(name) local l = FindAllOf(name) return l and l[1] or NULL end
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
function RegisterHook(path, pre, post)
    hooks[path] = hooks[path] or {}
    hooks[path][#hooks[path] + 1] = { pre = pre, post = post }
    return 1, 2
end
local loadPre, loadPost
function RegisterLoadMapPreHook(fn) loadPre = fn end
function RegisterLoadMapPostHook(fn) loadPost = fn end
local loops = {}
function LoopInGameThreadWithDelay(ms, fn) loops[ms] = fn end
local queued = {}
function ExecuteInGameThread(fn) queued[#queued + 1] = fn end
local function tick() local q = queued queued = {} for _, fn in ipairs(q) do fn() end end
local realPrint = print
local now = 1000
local realClock = os.clock
os.clock = function() return now end
print = function(s) logs[#logs + 1] = s end

-- the mod writes models.txt in its folder: a scratch copy of the mod
local dir = os.tmpname()
os.remove(dir)
os.execute('mkdir -p "' .. dir .. '/ATM/Scripts" && cp ATM/Scripts/*.lua ATM/mod.json "' .. dir .. '/ATM/"' .. ' && mv "' .. dir .. '/ATM/"*.lua "' .. dir .. '/ATM/Scripts/"')
local function modelsFile()
    local f = io.open(dir .. '/ATM/models.txt', 'r')
    if not f then return '' end
    local s = f:read('a') f:close() return s
end

-- ---- the world: one placed ATM, a build preview, a hidden copy at the origin -----------------------------------------
local atm = makeAtm({ entity = 7, totem = 99 })
makeAtm({ hologram = true, entity = 0 })
makeAtm({ hidden = true, loc = { X = 0, Y = 0, Z = -5000 } })
-- one of the game's own Small Storage Containers: the ATM's class, another row. The ATM must leave it alone.
local chest = makeAtm({ row = 'SpiceSilo_Placeable', entity = 11, totem = 99, loc = { X = 3000, Y = 2000, Z = 300 } })

-- the window itself is tested by tools/window_test.lua: here, what the ATM asks of it
local asked, refused
local realDofile = dofile
function dofile(path)
    if path ~= 'shared/window.lua' then return realDofile(path) end
    return { start = function() return true end, open = function(o) if refused then return nil, refused end asked = o return true end }
end
dofile(dir .. '/ATM/Scripts/main.lua')
local manifest = assert(io.open('ATM/mod.json'))
check(logged('[ATM] ready (' .. manifest:read('a'):match('"version"%s*:%s*"([^"]*)"') .. ')'), 'starts ready')
manifest:close()
check(loops[1000] and loops[250], 'two loops: the ATMs every second, the conversation every 250 ms')
check(hooks['/Script/DuneSandbox.Interaction:CanActivateInteraction'] and hooks['/Script/DuneSandbox.Interaction:OnCompleteInteraction'],
    'the prompt hooks')
check(hooks['/Script/DuneSandbox.DialoguePlayerComponent:ServerOnDialogueStartFailed'], 'a failed start is noticed')

-- ---- a map without a base: no ATM, so the prompt classes are not looked up (they miss there, 28 ms twice every second) --
do
    local hidden = {}
    for _, a in ipairs(placed) do if not a.gone then a.gone = true hidden[#hidden + 1] = a end end
    local lookups, find = 0, StaticFindObject
    StaticFindObject = function(path) lookups = lookups + 1 return find(path) end
    loops[1000]()
    StaticFindObject = find
    check(lookups == 0, 'no ATM in the map: no lookups of the prompt classes (' .. lookups .. ' made)')
    for _, a in ipairs(hidden) do a.gone = nil end
end

-- ---- the first pass -----------------------------------------------------------------------------------------------
loops[1000]()
local list = atm.m_InteractionsComponent.m_InteractionList
check(list:GetArrayNum() == 3 and list.items[1] == USE_CLASS and list.items[2] == MODEL_CLASS
    and list.items[3] == MANAGE_CLASS, 'the prompt: Use, Choose model, Manage')
check(atm.m_InteractionsComponent.m_MaxNumInteractionsWithoutWheel == 3, 'room for the three lines before the wheel')
check(atm.m_InteractionsComponent.m_InteractableDisplayName:ToString() == 'ATM', 'the title: its name only, until its model changes')
local v1 = viewOf(atm)
check(v1 and #v1.meshes == 1 and v1.meshes[1].StaticMesh.path == M.LIST[1].path and v1.meshes[1].visible,
    'the Faction Console shows, on a ControlPointMeshComponent (which the ambient sound rules ignore) of a view actor')
local chestList = chest.m_InteractionsComponent.m_InteractionList
check(chestList:GetArrayNum() == 1 and chestList.items[1] ~= USE_CLASS and viewOf(chest) == nil
    and chest.m_InteractionsComponent.m_InteractableDisplayName:ToString() == 'Small Storage Container',
    'a game Small Storage Container (same class, another row) keeps its prompt, title and model: no view')
check(v1.meshes[1].profile == 'NoCollision' and v1.meshes[1].mobility == 2 and v1.collision == false
    and v1.StaticMeshComponent.StaticMesh == NULL and v1.StaticMeshComponent.mobility == 2,
    'visual only, Movable, the view\'s own part empty (nothing there for the ambient sound to match)')
check(v1.meshes[1].parent == v1.StaticMeshComponent and v1.meshes[1].attachRules[1] == 0 and near(v1.meshes[1].rel.X, 0)
    and near(v1.meshes[1].rel.Z, 0), 'hung on the view\'s own part (not left at the world\'s origin)')
check(near(v1.yaw, atm.yaw, 1e-3), 'the view stands on the ATM, turned as the ATM is')
check((atm.added or 0) == 0, 'nothing added to the piece (the base\'s console copies its pieces\' mesh components)')
v1.meshes[1].parent = nil -- the mesh came off (as AddComponentByClass left one live)
loops[1000]()
check(viewOf(atm) == v1 and v1.meshes[1].parent == v1.StaticMeshComponent and #v1.meshes == 1, 'a mesh that came off is hung back on')
local fcBox = M.box(M.LIST[1])
check(atm.SM_Base.StaticMesh == CUBE and atm.SM_Base.visible == false and near(atm.SM_Base.scale.X, fcBox.half.x / 50)
    and near(atm.SM_Base.rel.Y, fcBox.center.y), 'the piece\'s own part: an invisible box the size of the console')
local humming = 0
for _, a in ipairs(placed) do
    local m = a.SM_Base.StaticMesh
    if a.SM_Base.visible and m ~= NULL and m.path then for _, x in ipairs(M.LIST) do if x.hums and x.path == m.path then humming = humming + 1 end end end
end
check(humming == 0, 'no ATM (placed, preview, hidden copy) shows a humming model on its own part')
local b1 = M.box(M.LIST[1], 5)
check(near(atm.box.extent.X, b1.half.x) and near(atm.box.extent.Z, b1.half.z) and near(atm.box.rel.Z, b1.center.z - 98)
    and near(atm.box.rel.Y, b1.center.y), 'the prompt box around the model, placed under the interactions component')
check(#speakers == 1, 'one speaker for the placed ATM; none for the preview or the hidden copy')
local sp = speakers[1]
check(sp.finishedWithAI == 0, 'the speaker has no AI: AutoPossessAI 0 before it finished spawning')
check(sp.CharacterMovement.disabled and sp.CharacterMovement.ticking == false and sp.collision == false,
    'the speaker never moves and has no collision')
check(near(sp.loc.X, 1000) and near(sp.loc.Y, 2000) and near(sp.loc.Z, 300 + 88) and near(sp.yaw, 30 + 90, 1e-3),
    'the speaker stands on the ATM, facing its front (+Y)')
check(sp.Mesh.visible == false and sp.Mesh.hidden == true, 'hidden inside a terminal')
check(sp.m_Name:ToString() == 'ATM', 'the speaker is called ATM')
local spawnedBefore = #speakers
loops[1000]()
check(#speakers == spawnedBefore and sp.moves == 0, 'a second pass keeps the speaker where it is')

-- ---- models: F opens the window of their pictures -----------------------------------------------------------------
local function use(line, target)
    local cls = line == 'use' and USE_CLASS or MODEL_CLASS
    local i = new({ GetTargetActor = function() return target end }, { class = cls, m_DisplayName = text('') })
    local shown = fire('/Script/DuneSandbox.Interaction:CanActivateInteraction', { get = function() return i end })
    fire('/Script/DuneSandbox.Interaction:OnCompleteInteraction', { get = function() return i end })
    tick()
    return shown, i
end
onScreen = atm.m_InteractionsComponent.m_InteractableDisplayName:ToString() -- the player looks at the ATM
-- F on an ATM and a click on model n
local function choose(n, target)
    asked = nil
    local shown, line = use('model', target)
    asked.onPick(M.LIST[n].path)
    return shown, line
end
local shown, line = choose(2, atm)
check(shown == true and line.m_DisplayName:ToString() == 'Choose model', 'F shows "Choose model"')
check(asked.title == 'ATM' and asked.hint == 'It shows Faction Console. Choose another model.' and #asked.groups[1].items == 9
    and asked.groups[1].items[2].name == 'CHOAM Terminal' and asked.groups[1].items[2].file == dir .. '/ATM/Icons/Looks/SM_Env_Prop_Choam_Terminal_Comms01.png',
    'the window has the nine models, each with its picture, and says which it shows')
check(viewOf(atm) == v1 and v1.meshes[1].StaticMesh.path == M.LIST[2].path and atm.SM_Base.StaticMesh == CUBE
    and near(atm.SM_Base.scale.X, M.box(M.LIST[2]).half.x / 50), 'F: the CHOAM Terminal, on the same view; the part stays the box, its size')
check(atm.m_InteractionsComponent.m_InteractableDisplayName:ToString() == 'ATM\nModel 2/9: CHOAM Terminal', 'the title names the new model')
check(onScreen == 'ATM\nModel 2/9: CHOAM Terminal', 'the title on screen changes at once, without looking away')
now = now + 9
loops[1000]()
check(atm.m_InteractionsComponent.m_InteractableDisplayName:ToString() == 'ATM\nModel 2/9: CHOAM Terminal', 'still after 9 s')
now = now + 2
loops[1000]()
check(atm.m_InteractionsComponent.m_InteractableDisplayName:ToString() == 'ATM', 'gone after 10 s')
check(modelsFile():find('= ' .. M.LIST[2].path, 1, true), 'the choice is saved')
choose(9, atm)
check(atm.SM_Base.StaticMesh == CUBE and atm.SM_Base.visible == false and viewOf(atm) == nil and v1.destroyed,
    'Velma Udec: the part is an invisible cube, no view')
local person = M.box(M.LIST[9])
check(near(atm.SM_Base.scale.X, person.half.x / 50) and near(atm.SM_Base.rel.Z, person.center.z), 'a person-sized cube')
check(sp.Mesh.SkeletalMesh.path == M.LIST[9].path and sp.Mesh.visible and sp.Mesh.hidden == false, 'the speaker is Velma, visible')
check(sp.m_Name:ToString() == 'Velma Udec', 'and called by her name')
check(atm.m_InteractionsComponent.m_InteractableDisplayName:ToString() == 'Velma Udec\nModel 9/9: Velma Udec', 'the title')
now = now + 11
asked = nil
local _, useLine = use('model', placed[2]) -- the build preview is no ATM yet
check(#game.starts == 0 and not asked, 'nothing happens on the build preview')
refused = 'another window is open'
use('model', atm)
check(logged('The models could not be shown: another window is open'), 'a window that does not open is said')
refused = nil
table.remove(game.messages)
shown, useLine = use('use', nil)
check(shown == nil, 'no prompt text on nothing')

-- ---- E: the bankers' conversation ---------------------------------------------------------------------------------
shown, useLine = use('use', atm)
check(useLine.m_DisplayName:ToString() == 'Use ATM', 'E shows "Use ATM"')
check(#game.starts == 1 and game.starts[1].npc == sp and game.starts[1].soft.soft == HER_TREE.path, 'E starts Velma\'s own conversation with the speaker')
check(game.starts[1].name == 'Velma Udec', 'the conversation shows the speaker\'s name')
check(game.starts[1].voiced and game.starts[1].mouth, 'she speaks with her own voice, and her mouth can move')
check(game.starts[1].replies == '1 2 28 63', 'no small talk: the welcome line offers deposit, withdraw, storage, goodbye')
check(TREE.Name:ToString() == 'Urbano Montag' and voices() == #VOICED and linksOf(WELCOME) == '1 2 62 8 63', 'Urbano\'s conversation is not touched')
loops[250]()
endConversation()
loops[250]()
check(linksOf(HER_WELCOME) == '1 2 28 5 63' and herVoice(), 'the real Velma has her small talk back')
check(logged('closed (carried 144, banked 25233961)'), 'the balances are logged')

-- a renamed ATM: its name everywhere
atm.m_PlaceableDisplayCustomName = text('Guild Bank')
loops[1000]()
check(atm.m_InteractionsComponent.m_InteractableDisplayName:ToString() == 'Guild Bank', 'the name given in Manage')
use('use', atm)
check(#game.starts == 2 and game.starts[2].name == 'Guild Bank', 'and in its conversation')
loops[250]() -- seen open (a conversation stays open for seconds; the watch looks every 250 ms)
check(HER_TREE.Name:ToString() == 'Guild Bank', 'the name stays while the conversation is open')
endConversation()
loops[250]()
check(HER_TREE.Name:ToString() == 'Velma Udec', 'the banker\'s own name is back when it ends')
choose(8, atm) -- Urbano Montag
atm.m_PlaceableDisplayCustomName = text('##ATM')
use('use', atm)
check(game.starts[#game.starts].name == 'Urbano Montag' and game.starts[#game.starts].soft.soft == TREE.path and game.starts[#game.starts].voiced
    and game.starts[#game.starts].mouth, 'Urbano speaks with his own voice, too')
loops[250]()
endConversation()
loops[250]()
check(game.starts[#game.starts].replies == '1 2 62 63' and linksOf(WELCOME) == '1 2 62 8 63',
    'Urbano\'s ATM has no small talk either; the real banker keeps his')
SMALL_TALK.NodeId = 77 -- a game update renumbered the conversation
use('use', atm)
check(game.starts[#game.starts].replies == '1 2 62 8 63', 'a conversation the mod does not know is left as it is')
loops[250]()
endConversation()
loops[250]()
check(linksOf(WELCOME) == '1 2 62 8 63', 'and stays so')
SMALL_TALK.NodeId = 42576481
choose(9, atm) -- Velma again

-- a window open: no start
game.window = new({}, { name = 'W_InventoryWindow_C_1' })
local startsBefore = #game.starts
use('use', atm)
check(#game.starts == startsBefore and logged('not opened: a window is open'), 'never with a window open')
game.window = nil

-- ---- a stuck conversation state -----------------------------------------------------------------------------------
game.stuck = true
DPC_STATE[2], DPC_STATE[3] = 1, 3
use('use', atm)
check(#game.starts == startsBefore + 1, 'tried')
loops[250]()
check(#game.messages == 1 and game.messages[1]:find('could not open the bank', 1, true), 'without the native bridge: the player is told')
check(TREE.Name:ToString() == 'Urbano Montag', 'the name went back after the failure')
check(game.starts[#game.starts].replies == '1 2 28 63' and linksOf(HER_WELCOME) == '1 2 28 5 63', 'and the small talk, left out for the try')
-- with the Storage Sorter's bridge: the stuck byte is set back and the conversation opens
local writes = {}
function NativeRead(address, n) return string.char(table.unpack(DPC_STATE)):sub(address - (dpc.addr + 576) + 1, address - (dpc.addr + 576) + n) end
function NativeWrite(address, hex)
    writes[#writes + 1] = { address = address, hex = hex }
    DPC_STATE[address - (dpc.addr + 576) + 1] = tonumber(hex, 16)
    game.stuck = false
    return true
end
use('use', atm)
loops[250]()
check(#writes == 1 and writes[1].address == dpc.addr + 568 + 10 and writes[1].hex == '01', 'the server state byte set back to idle')
check(logged('repaired, opening again') and #game.starts == startsBefore + 3 and game.inDialogue, 'and the conversation opens')
loops[250]()
endConversation()
loops[250]()
-- a healthy state is never written
game.stuck = true
use('use', atm)
DPC_STATE[2], DPC_STATE[3] = 3, 3 -- not the stuck pattern
loops[250]()
check(#writes == 1 and logged('is not the stuck one'), 'anything but the stuck state is left alone')
game.stuck = false
DPC_STATE[2], DPC_STATE[3] = 1, 1
NativeRead, NativeWrite = nil, nil

-- a model that cannot be shown: applied again every pass, reported once after three, with what is wrong
local cubePath = CUBE.path
byPath[cubePath] = nil
choose(8, atm) -- Velma -> Urbano (the same person-sized box: nothing to apply)
check(sp.Mesh.SkeletalMesh.path == M.LIST[8].path, 'Urbano')
atm.SM_Base.StaticMesh = NULL -- as if the game rebuilt the part, and the box cannot be loaded
loops[1000]()
loops[1000]()
check(not logged('could not show the model'), 'one or two failed passes are not reported')
loops[1000]()
check(logged('could not show the model Urbano Montag: the box could not be loaded'), 'three are, with what is wrong')
byPath[cubePath] = CUBE
loops[1000]()
check(atm.SM_Base.StaticMesh == CUBE, 'and it shows once it can')
choose(9, atm) -- back to Velma
-- ---- moving and dismantling ---------------------------------------------------------------------------------------
atm.loc = { X = 1500, Y = 2000, Z = 300 }
loops[1000]()
check(sp.destroyed and #speakers == 2, 'moved: a new speaker stands at the new place')
check(near(speakers[2].loc.X, 1500) and speakers[2].Mesh.SkeletalMesh.path == M.LIST[9].path, 'with the ATM\'s model, which went along')
check(modelsFile():find('1500,2000,300 = ' .. M.LIST[9].path, 1, true) and not modelsFile():find('1000,2000,300', 1, true),
    'models.txt follows the move')
atm.gone = true
loops[1000]()
check(speakers[2].destroyed, 'dismantled: its speaker goes')
atm.gone = false

-- ---- spawns are spread over passes; world loads ------------------------------------------------------------------
local more = { makeAtm({ entity = 8, loc = { X = 0, Y = 0, Z = 300 } }), makeAtm({ entity = 9, loc = { X = 500, Y = 0, Z = 300 } }) }
-- needed: the first ATM's speaker (Velma: no view), and a view and a speaker for each new terminal ATM: 5 actors
local function made() return #speakers + #viewActors end
local before = made()
loops[1000]()
check(made() == before + 2, 'at most two actors (speakers and views) made per pass')
loops[1000]()
check(made() == before + 4, 'two more in the next')
loops[1000]()
check(made() == before + 5 and viewOf(more[1]) and viewOf(more[2]), 'and the last: every terminal ATM has its view')
use('use', more[1])
check(TREE.Name:ToString() == 'ATM', 'a terminal speaks as ATM')
check(game.starts[#game.starts].silent and game.starts[#game.starts].soft.soft == TREE.path, 'in Urbano\'s conversation, without his voice')
loops[250]()
local missesBefore = game.misses or 0
loadPre()
check(TREE.Name:ToString() == 'Urbano Montag', 'a world load puts the banker\'s name back')
check(voices() == #VOICED, 'and his voice')
check(linksOf(WELCOME) == '1 2 62 8 63', 'and his small talk')
for _, s in ipairs(speakers) do s.gone = true end -- they went with the world
for _, v in ipairs(viewActors) do v.gone = true end
game.inDialogue = false
loadPost()
loops[1000]()
loops[1000]()
loops[1000]()
check((game.misses or 0) == missesBefore, 'the old world\'s speakers and views are not looked up again (each miss costs 35 ms)')
check(made() == before + 10 and viewOf(more[1]) and viewOf(more[2]), 'new speakers and views for the new world')

-- the user's scenario (2026-11-30): a humming terminal chosen, the world saved and loaded again. The game saves no
-- model: the ATM appears as the item builds it (Harkonnen Terminal 2) and the mod applies models.txt's choice.
choose(2, more[2]) -- the CHOAM Terminal (hums)
check(viewOf(more[2]).meshes[1].StaticMesh.path == M.LIST[2].path and M.LIST[2].hums, 'a humming terminal chosen')
loadPre()
for _, s in ipairs(speakers) do s.gone = true end
for _, a in ipairs({ more[1], more[2] }) do a.gone = true end -- the old world's actors
for _, v in ipairs(viewActors) do v.gone = true end
local reloaded = {
    makeAtm({ entity = 8, loc = { X = 0, Y = 0, Z = 300 } }),   -- Faction Console (the default: hums)
    makeAtm({ entity = 9, loc = { X = 500, Y = 0, Z = 300 } }), -- CHOAM Terminal (models.txt)
}
for _, a in ipairs(reloaded) do
    check(a.SM_Base.StaticMesh.path == M.LIST[4].path and not M.LIST[4].hums and viewOf(a) == nil,
        'reloaded: the ATM appears as the silent terminal, as the item builds it')
end
loadPost()
for _ = 1, 3 do loops[1000]() end
check(viewOf(reloaded[1]).meshes[1].StaticMesh.path == M.LIST[1].path and viewOf(reloaded[2]).meshes[1].StaticMesh.path == M.LIST[2].path,
    'and shows its chosen terminal again, drawn by the view')
local oldView = viewOf(reloaded[1])
reloaded[1].loc = { X = 0, Y = 900, Z = 300 } -- moved
loops[1000]()
loops[1000]()
check(oldView.destroyed and viewOf(reloaded[1]) and viewOf(reloaded[1]).meshes[1].StaticMesh.path == M.LIST[1].path,
    'a moved terminal ATM: its view stands at the new place, the old one is gone')
local movedView = viewOf(reloaded[1])
reloaded[1].gone = true -- dismantled
loops[1000]()
check(movedView.destroyed, 'a dismantled ATM\'s view goes with it')
reloaded[1].gone = false
loops[1000]()
loops[1000]()
for _ = 1, 5 do loops[1000]() end
check((function()
    local live = 0
    for _, v in ipairs(viewActors) do if not (v.gone or v.destroyed) then live = live + 1 end end
    local want = 0
    for _, a in ipairs(placed) do
        if not (a.gone or a.m_bIsHologram or a.bHidden) and viewOf(a) then want = want + 1 end
        if (a.added or 0) > 0 then return false end
    end
    return live == want and want >= 2
end)(), 'pass after pass: one view per ATM showing a terminal, none astray, nothing ever added to a piece')
check(placed[2].SM_Base.StaticMesh.path == M.LIST[4].path and viewOf(placed[2]) == nil,
    'the build preview is left as the item builds it: the silent terminal, no view')
check((function()
    local views = 0
    for _, e in ipairs(everSet) do
        if e.c.class == VIEW_CLASS then views = views + 1
        else for _, x in ipairs(M.LIST) do if x.hums and e.m == byPath[x.path] then return false end end end
    end
    return views > 0
end)(), 'in the whole run, a humming model went only on views (the class the ambient rules ignore), never on a part they look at')
check(#touches == 0, 'no null or dead object used:\n' .. table.concat(touches, '\n'))
os.execute('rm -rf "' .. dir .. '"')
print, os.clock = realPrint, realClock
print(string.format('main_test: %d passed, 0 failed', passed))
