-- Offline test of the Landsraad Hotline (Scripts/*.lua, WiseCore/pieces.lua) with the real shared files it uses, against a fake UE4SS and
-- a fake game: a placed station, its build preview, the prompt, a call from E to the hang-up, and what can go wrong with it.
-- Run from the repository root: lua5.4 LandsraadHotline/tests/main_test.lua
local passed = 0
local function check(cond, what) if not cond then error('FAILED: ' .. what, 2) end passed = passed + 1 end
local function near(a, b, eps) return math.abs(a - b) < (eps or 0.01) end

-- ---- objects: a method of a null or dead object crashes the game, so every such use fails the test ---------------------
local touches = {}
local function touched(what) touches[#touches + 1] = what .. debug.traceback('', 3) end
local NULL = setmetatable({}, { __index = function(_, k)
    if k == 'IsValid' then return function() return false end end
    touched('null.' .. tostring(k))
    return function() end
end })
local byPath, serial = {}, 0
local Base = {}
function Base.IsValid(o) return not o.gone end
function Base.GetAddress(o) return o.addr end
function Base.GetFullName(o) return 'Object ' .. o.path end
function Base.GetFName(o) return { ToString = function() return o.name end } end
function Base.GetClass(o) return o.class or NULL end
local function new(path, t)
    serial = serial + 1
    t = t or {}
    t.path = byPath[path] and (path .. '_' .. serial) or path
    t.addr, t.name = 0x100000 + serial * 16, t.name or t.path:match('[^./:]+$')
    byPath[t.path] = t
    return setmetatable(t, { __index = function(_, k)
        local v = Base[k]
        if v and rawget(t, 'gone') and k ~= 'IsValid' then touched('gone.' .. k .. ' ' .. t.path) end
        return v
    end })
end
local function text(s) return { ToString = function() return s end } end
FText, FName = text, text
function StaticFindObject(path) return byPath[path] or NULL end
local missing = {}
function LoadAsset(path) return not missing[path] and byPath[path] or NULL, true end
local function array(items) -- a UE4SS TArray: wrapped elements; reading past the end grows it in the game, here it fails
    return setmetatable({ items = items }, { __index = function(t, k)
        if k == 'GetArrayNum' then return function() return #t.items end end
        if k == 'Empty' then return function() t.items = {} end end
        if type(k) == 'number' then
            assert(k >= 1 and k <= #t.items, 'read past the end of a TArray')
            return { get = function() return t.items[k] end }
        end
    end, __newindex = function(t, k, v) t.items[k] = v end, __len = function(t) return #t.items end })
end
local function xyz(l) return { X = l.X, Y = l.Y, Z = l.Z } end

-- ---- the loops, hooks and clock ----------------------------------------------------------------------------------------
local clock, loops, hooks, mapHooks, logs = 100, {}, {}, {}, {}
os.clock = function() return clock end
print = function(s) logs[#logs + 1] = s end
local function logged(s, from) for i = from or 1, #logs do if logs[i]:find(s, 1, true) then return true end end return false end
function LoopInGameThreadWithDelay(ms, f) loops[#loops + 1] = { ms = ms, f = f, at = clock } return #loops end
function CancelDelayedAction(h) loops[h].off = true end
function ExecuteInGameThread(f) f() end
function RegisterHook(path, pre, post) hooks[path] = { pre = pre, post = post } return 1, 2 end
function RegisterLoadMapPreHook(f) mapHooks.pre = f end
function RegisterLoadMapPostHook(f) mapHooks.post = f end
function NativeSharedFolder() return 'shared' end
local function run(seconds) -- in steps of 50 ms
    for _ = 1, math.floor(seconds / 0.05 + 0.5) do
        clock = clock + 0.05
        for _, l in ipairs(loops) do
            if not l.off and clock - l.at >= l.ms / 1000 - 1e-6 then l.at = clock l.f() end
        end
    end
end

-- ---- the game's classes and libraries ------------------------------------------------------------------------------------
local function class(path) return new(path) end
local PIECE = class('/Game/Pieces/BP_SpiceSiloContainer.BP_SpiceSiloContainer_C')
local KEYS = {}
for key, path in pairs({ e = '/Script/DuneSandbox.PetAnimalInteraction', f = '/Script/DuneSandbox.StoragePlaceableQuickDepositInteraction',
    holdE = '/Script/DuneSandbox.EnterTurretSeatInteraction',
    manage = '/Game/Dune/Characters/Player/Interactions/Objects/BP_OpenPlaceableGUISecondaryInteraction.BP_OpenPlaceableGUISecondaryInteraction_C' }) do KEYS[key] = class(path) end
local BOX, ACTOR = class('/Script/Engine.BoxComponent'), class('/Script/Engine.StaticMeshActor')
local SILENT, SKELETAL = class('/Script/Landscape.ControlPointMeshComponent'), class('/Script/Engine.SkeletalMeshComponent')
local CIVILIAN = class('/Game/Dune/AI/Characters/Npc_Civilian/Characters/BP_Baked_IdleCivilian.BP_Baked_IdleCivilian_C')
class('/Script/DuneSandbox.DialoguePlayerComponent:StartDialogueFromData')
local BRUSH, CHEATS = class('/Script/DuneSandbox.PlaceableBrush'), class('/Script/DuneSandbox.DuneCheatManager')
local BUILT = class('/Game/Dune/AI/BP_IdleCivilian.BP_IdleCivilian_C')

local pieces = assert(loadfile('LandsraadHotline/WiseCore/pieces.lua', 't', {}))() -- no globals at all, as WiseCore reads it
local piece = pieces[1]
-- each model: a housing, and (but for the projector, one material with its lamps in it) a slot that glows
for _, path in ipairs(piece.previewMeshes) do
    local glow = path:find('HoloProjector') and 'ML_Env_Prop_Eco_Common_HoloProjector' or path:find('ConsolePuzzle') and 'MI_Env_Prop_ConsolePuzzle_Light'
        or 'MI_Env_Prop_Neut_Buttons_Emissive'
    local own = { new('/Game/Glow/' .. path:match('[^.]+$') .. '.' .. glow, { name = glow }) }
    if not path:find('HoloProjector') then table.insert(own, 1, new('/Game/Housing/' .. path:match('[^.]+$') .. '.ML_Housing', { name = 'ML_Housing' })) end
    new(path, { slots = #own, own = own, GetMaterial = function(_, i) return own[i + 1] or NULL end })
end
check(#pieces == 1 and piece.row == 'WC_LandsraadHotline' and io.open('LandsraadHotline/' .. piece.icon), 'one piece, its icon in the mod')
check(piece.values.m_PowerConsumption == 150 and piece.values.m_bCanConnectToPowerCircuit == true, '150 power')
check(piece.cost.T6RefinedResourceA == 115 and piece.cost.Silicone == 150 and piece.cost.T2MachineComponent == 80 and piece.cost.CobaltBar == 110, 'the cost')

local component -- any mesh component
component = function(cls, path)
    local c = new(path, { class = cls, visible = true, materials = {}, scalars = {}, rel = { X = 0, Y = 0, Z = 0 }, turn = { Yaw = 0, Roll = 0 }, size = 1 })
    function c.SetMobility(o, m) o.mobility = m end
    function c.SetCollisionProfileName(o, n) o.profile = n:ToString() end
    function c.SetCollisionEnabled(o, v) o.collision = v end
    function c.SetCastShadow(o, v) o.shadow = v end
    function c.SetForceDisableNanite(o, v) o.noNanite = v end
    function c.SetVisibility(o, v) o.visible = v end
    function c.IsVisible(o) return o.visible end
    function c.SetHiddenInGame() end
    function c.SetCustomPrimitiveDataFloat() end
    function c.K2_AttachToComponent(o, parent) o.parent = parent end
    function c.K2_SetRelativeLocationAndRotation(o, l, r) o.rel, o.turn = l, r end
    function c.SetRelativeScale3D(o, s) o.size = s.X end
    function c.SetStaticMesh(o, m) o.mesh, o.StaticMesh = m, m end
    function c.SetSkeletalMeshAsset(o, m) o.SkeletalMesh = m end
    function c.SetLeaderPoseComponent(o, m) o.leader = m end
    function c.SetTranslucentSortPriority(o, n) o.sort = n end
    function c.GetNumMaterials(o) return o.mesh and o.mesh.slots or o.SkeletalMesh and #o.SkeletalMesh.own or 0 end
    function c.GetMaterial(o, i) return o.materials[i] or o.SkeletalMesh and o.SkeletalMesh.own[i + 1] or NULL end
    function c.SetMaterial(o, i, m) o.materials[i] = m end
    function c.K2_DestroyComponent(o) o.gone = true end
    return c
end
local spawned = { views = {}, npcs = {} }
local function actor(cls, at, yaw)
    local a = new('/Game/Map.Map:PersistentLevel.' .. cls.name, { class = cls, loc = at, yaw = yaw, parts = {}, collides = true, bHidden = false })
    function a.K2_GetActorLocation(o) return xyz(o.loc) end
    function a.K2_GetActorRotation(o) return { Pitch = 0, Yaw = o.yaw, Roll = o.roll or 0 } end
    function a.K2_SetActorLocationAndRotation(o, l, r) o.loc, o.yaw, o.roll = xyz(l), r.Yaw, r.Roll end
    function a.SetActorEnableCollision(o, on) o.collides = on end
    function a.SetActorHiddenInGame(o, h) o.bHidden = h end
    function a.SetActorScale3D(o, s) o.size = s.X end
    function a.K2_GetComponentsByClass(o, c) local l = {} for _, p in ipairs(o.parts) do if p.class == c then l[#l + 1] = { get = function() return p end } end end return l end
    function a.K2_DestroyActor(o) o.destroyed = true end -- stays valid until a garbage collection, as in the game
    function a.AddComponentByClass(o, c, manual, _, deferred)
        assert(manual == true and deferred == false, 'attached by hand, finished at once')
        local p = component(c, o.path .. '.' .. c.name)
        o.parts[#o.parts + 1] = p
        return p
    end
    if cls == ACTOR then
        a.StaticMeshComponent = component(ACTOR, a.path .. '.StaticMeshComponent0')
        spawned.views[#spawned.views + 1] = a
    elseif cls == CIVILIAN or cls == BUILT then
        a.Mesh = component(SKELETAL, a.path .. '.Mesh')
        a.Mesh.bDisableMorphTarget = true -- as the game's class has it
        a.m_VendorIdOverride = { Name = text('None') }
        a.CharacterMovement = new(a.path .. '.Move', { DisableMovement = function(o) o.stopped = true end, SetComponentTickEnabled = function() end })
        spawned.npcs[#spawned.npcs + 1] = a
    end
    return a
end
new('/Script/Engine.Default__GameplayStatics', {
    BeginDeferredActorSpawnFromClass = function(_, context, cls, at)
        assert(context:IsValid())
        return actor(cls, xyz(at.Translation), math.deg(math.atan(at.Rotation.Z, at.Rotation.W)) * 2)
    end,
    FinishSpawningActor = function(_, a) a.ai, a.shopThen = a.AutoPossessAI, a.m_VendorIdOverride.Name:ToString() end,
})
new('/Script/Engine.Default__KismetSystemLibrary', { MakeSoftObjectPath = function(_, s) return s end, Conv_SoftObjPathToSoftObjRef = function(_, s) return { soft = s } end })
local relief = {} -- a material -> its own `Mesh Normal`
new('/Script/Engine.Default__KismetMaterialLibrary', { CreateDynamicMaterialInstance = function(_, _, base)
    return new('/Game/Mat.Copy', { base = base, scalars = {}, vectors = {}, textures = {},
        K2_GetTextureParameterValue = function(o) return relief[o.base] or NULL end,
        SetTextureParameterValue = function(o, n, v) o.textures[n:ToString()] = v end,
        SetScalarParameterValue = function(o, n, v) o.scalars[n:ToString()] = v end,
        SetScalarParameterValueByInfo = function(o, info, v)
            assert(info.Association == 0, 'a layer\'s value')
            o.scalars[info.Name:ToString() .. '#' .. info.Index] = v
        end,
        SetVectorParameterValue = function(o, n, v) o.vectors[type(n) == 'string' and n or n:ToString()] = v end })
end })

-- ---- the player, the conversations, the build tool -------------------------------------------------------------------------
local game = { ordered = {}, talking = false, window = nil, mode = 'ok', starts = {}, messages = {}, produced = 500, consumed = 200, on = true }
local world = new('/Game/World')
function world.SpawnActor(_, cls, l, r) return actor(cls, xyz(l), r.Yaw) end
local pawn = new('/Game/Pawn', { GetWorld = function() return world end })
local handler = new('/Game/Handler', { m_BuildableBrush = NULL, m_BuildingPlayerCharacterComponent = NULL, m_BuildingBrushMaterial = new('/Game/Mat.Brush'),
    GetOwner = function() return pawn end })
pawn.m_DuneBuildSystemComponent = new('/Game/BuildSystem', { m_BrushHandler = handler })
local START_FAILED = '/Script/DuneSandbox.DialoguePlayerComponent:ServerOnDialogueStartFailed'
local dialogue = new('/Game/Dialogue', { m_DialogueState = NULL })
function dialogue.StartDialogueFromData(_, npc, soft)
    check(npc.Mesh.bDisableMorphTarget == false, 'the mouth can move before the conversation starts')
    game.starts[#game.starts + 1] = { npc = npc, tree = soft.soft }
    if game.mode == 'ok' then game.talking = true elseif game.mode == 'refused' then hooks[START_FAILED].pre() end
end
local built = {} -- the characters the game put together, FindAllOf's list; the spawner's come when the test says so
function StaticConstructObject(cls, outer)
    assert(cls == CHEATS and outer:IsValid())
    return new('/Game/Cheats', { SpawnAi = function(_, row, n, brain, _, above)
        assert(n == 1 and brain == false and above > 1000)
        game.ordered[#game.ordered + 1] = row
    end })
end
function pawn.K2_GetActorLocation() return { X = 1200, Y = 2000, Z = 300 } end
local controller = new('/Game/Controller', { Pawn = pawn, m_DialoguePlayerComponent = dialogue, MyHUD = new('/Game/HUD', { GetActiveWindow = function() return game.window or NULL end }) })
new('/Script/DuneSandbox.Default__DuneDialogueUtilities', { IsPlayerInDialogue = function(_, p) return p == pawn and game.talking end })
local feed = new('/Game/Communinet', { ClientCommuninetMessage = function(_, _, _, _, _, _, args) game.messages[#game.messages + 1] = args[1] end })
function FindFirstOf(name) return ({ DunePlayerController = controller, CommuninetComponent = feed })[name] or NULL end
local totem = new('/Game/Totem', { EntityId = { m_Id = 77 } })
local placed = {}
function FindAllOf(name)
    if name == 'BP_SpiceSiloContainer_C' then return placed end
    if name == 'BP_IdleCivilian_C' then return built end
    if name == 'DunePlaceableTotem' then
        totem.m_PowerCircuits = { { m_TotalPowerProduction = game.produced, m_TotalPowerConsumption = game.consumed } }
        return { totem }
    end
end

-- ---- the representatives' bodies and conversations ---------------------------------------------------------------------------
local reps = dofile('LandsraadHotline/Scripts/representatives.lua')
local hologram = dofile('LandsraadHotline/Scripts/hologram.lua')
local BLUE, INVISIBLE = new(hologram.MATERIAL), new(hologram.INVISIBLE)
-- the slots of Graem Candis's body, as read in game: the slot's name, the material's, and whether the layer covers it
local SLOTS = { { 'Skin03_Mouthparts1', 'X_M_Char_TeethTongue' }, { 'Dyn_101', 'X_M_Char_Skin', true }, { 'Skin05_Eyelashes1', 'X_M_Char_Hair_Neut_Master' },
    { 'Char_EyeOcclusion1', 'MI_Eye_Occlusion' }, { 'Skin02_Eyes1', 'X_M_EyeRefractive', true }, { 'Dyn_104', 'X_M_Char_Skin_0', true },
    { 'Dyn_105', 'X_M_Char_Hair_Neut_Master_0', true }, { 'lambert1', 'M_SimProxy_Invisible' }, { 'Cape', 'ML_Cape', true } }
local seen = {}
check(#reps.LIST == 31, '25 representatives and six vendors')
for i, r in ipairs(reps.LIST) do
    check(not seen[r.id] and not seen[r.tree], r.id .. ' is there once')
    seen[r.id], seen[r.tree] = true, true
    local last = reps.LIST[i - 1]
    if i <= 25 then
        check(i == 1 or last.house < r.house, r.house .. ' in order')
    else
        check(not r.house and not r.row and r.shop and (i == 26 or last.name < r.name), r.name .. ' in order')
    end
    if r.body then
        local own, names = {}, {}
        for n, s in ipairs(SLOTS) do
            own[n] = new('/Game/Own/' .. r.id .. '.' .. s[2], { name = s[2] })
            if s[3] and s[2] ~= 'X_M_EyeRefractive' then relief[own[n]] = new('/Game/Relief/' .. r.id .. '.N' .. n) end
            names[n] = { MaterialSlotName = text(s[1]) }
        end
        new(r.body, { own = own, Materials = array(names) })
    end
    local reward = new('/Game/Event.' .. r.id, { class = byPath['/Script/D.OpenLandsraadRewardClaimGuiEvent'] or class('/Script/D.OpenLandsraadRewardClaimGuiEvent'), HouseName = text('None') })
    local other = new('/Game/Event.Other' .. r.id, { class = byPath['/Script/D.SomethingElse'] or class('/Script/D.SomethingElse'), HouseName = text('None') })
    new(r.tree, { reward = reward, other = other, Data = array({ { Events = array({}) }, { Events = array({ other, reward }) } }) })
end
check(reps.LIST[2].row == 'nv3pi' and reps.LIST[25].row == 'sj4h2' and not reps.LIST[2].body, 'Argosaz and Wydras are put together by the game')
for i, r in ipairs(reps.LIST) do check((r.body == nil) == (i == 2 or i == 25) and (r.row == nil) == (r.body ~= nil), r.id .. ' has a body or a row') end
check(reps.step(1, -1) == 31 and reps.step(31, 1) == 1 and reps.index('VendorTools') == 29 and reps.index('Sor') == 16 and reps.index('nobody') == 1, 'the list goes round')

-- ---- a station ----------------------------------------------------------------------------------------------------------
local function place(id, x, y, z, yaw)
    local a = actor(PIECE, { X = x, Y = y, Z = z }, yaw)
    a.m_BuildingType, a.EntityId, a.m_TotemOwnerEntityId, a.m_bIsHologram = { Name = text(piece.row) }, { m_Id = id }, { m_Id = 77 }, false
    a.m_PlaceableDisplayCustomName = text('##' .. piece.row)
    a.IsPlaceableOn = function() return game.on end
    a.m_InteractionsComponent = new(a.path .. '.Interactions', { m_InteractionList = array({ KEYS.manage }), m_MaxNumInteractionsWithoutWheel = 2,
        m_InteractableDisplayName = text('Small Storage Container'), RelativeLocation = { X = 0, Y = 0, Z = 98 } })
    a.box = component(BOX, a.path .. '.InteractionsComponentAutoBoxCollision')
    a.box.name, a.box.GetAttachParent = 'InteractionsComponentAutoBoxCollision', function() return a.m_InteractionsComponent end
    a.box.SetBoxExtent = function(b, e) b.extent = e end
    a.K2_GetComponentsByClass = function(_, c) return c == BOX and { { get = function() return a.box end } } or {} end
    placed[#placed + 1] = a
    return a
end
local desk = place(5, 1000, 2000, 300, 90)
place(0, 0, 0, 0, 0).m_TotemOwnerEntityId = { m_Id = 0 } -- the hidden copy the game makes at the origin

-- ---- the mod --------------------------------------------------------------------------------------------------------------
local CHOICE, realOpen, saved = 'LandsraadHotline/chosen.txt', io.open, nil
io.open = function(path, mode) -- the choice is kept in memory: the test writes nothing
    if path ~= CHOICE then return realOpen(path, mode) end
    if mode == 'w' then
        saved = ''
        return { write = function(_, ...) saved = saved .. table.concat({ ... }) end, close = function() end }
    end
    return saved and { read = function() return saved end, close = function() end } or nil
end
dofile('LandsraadHotline/Scripts/main.lua')
check(logged('ready (1.0.0)') and not logged('NOT WORKING'), 'it starts')
local layout = dofile('LandsraadHotline/Scripts/layout.lua')
run(1.1)

local function titleOf(a) return a.m_InteractionsComponent.m_InteractableDisplayName:ToString() end
local function press(key, a)
    local i = new('/Game/Interaction', { class = KEYS[key], GetTargetActor = function() return a end, m_DisplayName = text('Pet') })
    local wrap = { get = function() return i end }
    local shows = hooks['/Script/DuneSandbox.Interaction:CanActivateInteraction'].post(wrap)
    hooks['/Script/DuneSandbox.Interaction:OnCompleteInteraction'].post(wrap)
    return shows, i.m_DisplayName:ToString()
end
local function liveViews() local n, last = 0, nil for _, v in ipairs(spawned.views) do if not v.destroyed then n, last = n + 1, v end end return n, last end
local function liveNpcs() local n, last = 0, nil for _, v in ipairs(spawned.npcs) do if v.class == CIVILIAN and not v.destroyed then n, last = n + 1, v end end return n, last end

-- the projector and the buttons: one actor on the station's spot, silent parts only
local count, viewActor = liveViews()
check(count == 1 and #viewActor.parts == 17, 'one view: the projector, the panel and 15 buttons')
check(near(viewActor.loc.X, 1000) and near(viewActor.loc.Z, 300) and near(viewActor.yaw, 90), 'on the station\'s spot')
check(viewActor.StaticMeshComponent.mesh == nil and viewActor.StaticMeshComponent.profile == 'NoCollision', 'its own part is empty')
for i, p in ipairs(viewActor.parts) do
    check(p.class == SILENT and p.parent == viewActor.StaticMeshComponent and p.mesh.path == layout.parts[i].mesh, 'part ' .. i .. ' is silent and attached')
    check(p.profile == (i == 1 and 'BlockAllDynamic' or 'NoCollision'), 'only the projector is solid')
end
check(viewActor.parts[1].size == 0.75 and viewActor.parts[1].turn.Yaw == 30 and viewActor.parts[5].turn.Roll == 30.8, 'sizes and angles')
check(near(viewActor.parts[2].rel.Y, 178.0, 0.2) and near(viewActor.parts[2].rel.Z, 72.6, 0.1), 'the panel lies on the desk\'s slope')
-- the prompt
local comp = desk.m_InteractionsComponent
check(#comp.m_InteractionList == 4 and comp.m_InteractionList.items[1] == KEYS.e and comp.m_MaxNumInteractionsWithoutWheel == 4, 'four lines, no wheel')
check(titleOf(desk) == 'Landsraad Hotline\nHouse Alexin: Graem Candis (1/31)', 'the title says whom it calls')
check(desk.box.extent.X == 115 and near(desk.box.rel.Z, 55 - 98), 'the prompt box is around the desk')

-- choosing
local shows, line = press('e', desk)
check(shows == true and line == 'Next' and titleOf(desk):find('House Argosaz: Havadisa Argosaz (2/31)', 1, true) and saved == 'Argosaz\n', 'E: the next house, saved')
press('f', desk) press('f', desk)
check(titleOf(desk) == 'Landsraad Hotline\nLandsraad Weapons Vendor (31/31)' and saved == 'VendorWeapons\n', 'F: back, and round to the vendors')
press('e', desk)
desk.m_PlaceableDisplayCustomName = text('War room')
run(1.1)
check(titleOf(desk) == 'War room\nHouse Alexin: Graem Candis (1/31)', 'the name given in Manage')
local chest = actor(PIECE, { X = 0, Y = 0, Z = 0 }, 0)
chest.m_BuildingType = { Name = text('SpiceSilo_Placeable') }
check(press('holdE', chest) == nil and liveNpcs() == 0, 'a storage container is left alone')

-- the lights: out without power, and on again
local function worn(i) return viewActor.parts[i].materials end -- 1 the projector, 2 the panel, 3... the buttons
check(next(worn(1)) == nil and next(worn(2)) == nil and next(worn(3)) == nil, 'with power every model keeps its own materials')
game.on = false run(1.1)
check(worn(1)[0].scalars['Layer Emissive#2'] == 0 and worn(1)[0].scalars['Wear Emissive#2'] == 0, 'switched off: the projector\'s lamps go out')
for i = 2, 17 do
    check(worn(i)[0] == nil and worn(i)[1].scalars['Light Source - Emissive Power'] == 0 and worn(i)[1].base == viewActor.parts[i].mesh.own[2],
        'switched off: light ' .. i .. ' goes out, its housing stays')
end
local dark = worn(2)[1]
run(2)
check(worn(2)[1] == dark, 'nothing is made again while it stays off')
game.on = true run(1.1)
check(worn(1)[0] == viewActor.parts[1].mesh.own[1] and worn(2)[1] == viewActor.parts[2].mesh.own[2], 'switched on: the models\' own materials again')
game.produced = 100 run(1.1)
check(worn(2)[1].scalars['Light Source - Emissive Power'] == 0, 'a base short of power: out, too')
game.produced = 500 run(1.1)
check(worn(2)[1] == viewActor.parts[2].mesh.own[2] and logged('the lights go off') and not logged('could be changed'), 'and on again')

-- refusals
game.on = false press('holdE', desk)
check(liveNpcs() == 0 and game.messages[1]:find('switched off'), 'switched off: refused, and said')
game.on, game.produced = true, 100 press('holdE', desk)
check(liveNpcs() == 0 and game.messages[2]:find('no power'), 'no power: refused, and said')
game.produced, game.window = 500, new('/Game/Window') press('holdE', desk)
check(liveNpcs() == 0 and #game.messages == 2, 'a window open: nothing')
game.window = nil

-- a call
check(select(2, press('holdE', desk)) == 'Call', 'hold E: Call')
local n, npc = liveNpcs()
check(n == 1 and npc.ai == 0 and npc.collides == false and npc.CharacterMovement.stopped, 'the representative: no AI, no collision, not moving')
check(near(npc.loc.X, 1000) and near(npc.loc.Z, 300 + 110 + 88) and near(npc.yaw, 180), 'over the projector, facing the desk')
check(npc.Mesh.SkeletalMesh.path == reps.LIST[1].body and next(npc.Mesh.materials) == nil, 'the real body, its materials kept')
local layer = npc.parts[1]
check(#npc.parts == 1 and layer.class == SKELETAL and layer.leader == npc.Mesh and layer.parent == npc.Mesh and layer.visible and layer.sort == 10
    and layer.shadow == false and layer.profile == 'NoCollision', 'one layer over the body, following it')
for i, s in ipairs(SLOTS) do
    local m = layer.materials[i - 1]
    if s[3] then
        check(m.base == BLUE and m.scalars.ScanlineSpeed == 0 and m.scalars.EyeAdaptionFresBias == 0.1 and m.scalars.FalloffGradOffset == 0, s[2] .. ' wears the hologram')
        local from = s[2] == 'X_M_EyeRefractive' and 2 or i
        check(m.textures['Mesh Normal'] == relief[npc.Mesh.SkeletalMesh.own[from]] and m.textures['Mesh Normal'], s[2] .. ' has its relief')
        local values = 0 for _ in pairs(m.scalars) do values = values + 1 end
        check(values == 37 and m.vectors.Color.r == 0.05 and m.vectors.Color.B == 1, s[2] .. ': every value, and the colour')
    else
        check(m == INVISIBLE, s[2] .. ' is left out of the layer')
    end
end
check(#game.starts == 0, 'the hologram first')
press('e', desk) press('holdE', desk)
check(titleOf(desk):find('Graem', 1, true) and liveNpcs() == 1, 'nothing else is done during a call')
run(0.8)
check(#game.starts == 1 and game.starts[1].npc == npc and game.starts[1].tree == reps.LIST[1].tree, 'then the game\'s conversation, with them')
local tree = byPath[reps.LIST[1].tree]
check(tree.reward.HouseName:ToString() == 'DA_HouseAlexin' and tree.other.HouseName:ToString() == 'None', 'the house is written into its events only')
run(20)
check(liveNpcs() == 1, 'they stay while the conversation lasts')
game.talking, game.window = false, new('/Game/Reward')
run(5)
check(liveNpcs() == 1, 'and while the reward window is open')
game.window = nil
run(0.6)
check(liveNpcs() == 1, 'not gone at once')
run(1)
check(liveNpcs() == 0 and logged('the call to Graem Candis is over'), 'then they go')

-- a call the game refuses: no repair possible here (no native helper), so it is said and hung up
game.mode = 'refused' press('holdE', desk) run(1.5)
check(liveNpcs() == 0 and #game.starts == 2 and game.messages[3]:find('load your world again'), 'refused: said, hung up')
game.mode = 'silent' press('holdE', desk) run(2)
check(liveNpcs() == 1, 'no answer yet: waits')
run(3)
check(liveNpcs() == 0 and #game.messages == 4, 'no answer in 3 s: said, hung up')
-- stuck conversations, with the native helper: repaired, and the call goes through
local bytes, written = '\0\1\3\1', nil
NativeRead = function() return bytes end
NativeWrite = function(at, hex) written, game.mode = { at = at, hex = hex }, 'ok' return true end
dialogue.class = new('/Game/DialogueClass', { ForEachProperty = function(_, f) f({ GetFName = function() return text('m_PlayerCharacter') end, GetOffset_Internal = function() return 568 end }) end })
game.mode = 'refused' press('holdE', desk) run(1.6)
check(written and written.hex == '01' and written.at == dialogue.addr + 578 and game.talking and liveNpcs() == 1, 'stuck: repaired, started again')
game.talking = false run(2)
check(liveNpcs() == 0, 'and hung up after')
-- a body that does not load
missing[reps.LIST[1].body] = true
local keep = byPath[reps.LIST[1].body] byPath[reps.LIST[1].body] = nil
press('holdE', desk)
check(liveNpcs() == 0 and game.messages[5]:find('the body could not be loaded'), 'no body: said')
missing, byPath[reps.LIST[1].body] = {}, keep
-- without the hologram's material the call still works
missing[hologram.MATERIAL], byPath[hologram.MATERIAL] = true, nil
press('holdE', desk) run(1)
check(liveNpcs() == 1 and game.talking and logged('without the hologram'), 'no hologram: the call goes on, logged')
game.talking = false run(2)
missing, byPath[hologram.MATERIAL] = {}, BLUE

-- a vendor: the copy gets the shop before entering the world, and stays while the shop is open
for _ = 1, 4 do press('f', desk) end
check(titleOf(desk):find('Landsraad Crafting Vendor (28/31)', 1, true), 'the crafting vendor chosen')
press('holdE', desk) run(1)
local clerk = game.starts[#game.starts]
check(game.talking and clerk.tree == reps.LIST[28].tree and clerk.npc.Mesh.SkeletalMesh.path == reps.LIST[28].body, 'the vendor\'s own conversation and body')
check(clerk.npc.shopThen == 'Chapter3_HouseCreditsVendor' and not logged('has no shop'), 'with the vendor\'s shop')
check(byPath[clerk.tree].reward.HouseName:ToString() == 'None', 'no house written')
game.talking, game.window = false, new('/Game/Shop') run(5)
check(liveNpcs() == 1 and logged('the conversation is over, but a window is open'), 'the vendor stays while the shop is open')
game.window = nil run(2)
check(liveNpcs() == 0, 'and goes when it is closed')
for _ = 1, 4 do press('e', desk) end

-- one the game puts together itself: ordered, still and out of sight until the body is on, then over the projector as a hologram
local function make(row, x, z)
    local a = actor(BUILT, { X = x, Y = 2000, Z = z }, 0)
    a.m_CharacterTemplateName, a.bHidden, a.Mesh.SkeletalMesh = text(row), true, NULL
    function a.K2_TeleportTo(o, l, r) o.loc, o.yaw = xyz(l), r.Yaw return true end
    built[#built + 1] = a
    return a
end
local own, parents = {}, { 'MI_Head_TeethTongue', 'MI_Char_Head_CC', 'MI_Char_Hair_Neut_Eyelashes_01', 'MI_Eye_Occlusion', 'MI_Eye_CC', 'MI_Char_Body_CC' }
local DYNAMIC, faceRelief = class('/Script/Engine.MaterialInstanceDynamic'), new('/Game/Relief/Havadisa.Face')
for i, name in ipairs(parents) do
    own[i] = new('/Engine/Transient.MaterialInstanceDynamic_1', { class = DYNAMIC, Parent = new('/Game/M.' .. name),
        K2_GetTextureParameterValue = function() return i == 2 and faceRelief or NULL end })
end
local slotNames = {}
for i, s in ipairs({ 'Skin03_Mouthparts1', 'None', 'Skin05_Eyelashes1', 'Char_EyeOcclusion1', 'Skin02_Eyes1', 'None' }) do slotNames[i] = { MaterialSlotName = text(s) } end
local havadisas = new('/Engine/Transient.SkeletalMesh_1', { own = own, Materials = array(slotNames) })
local real = make('nv3pi', 900, 300) -- the real one, there before the call: never touched
real.Mesh.SkeletalMesh, real.bHidden = havadisas, false
press('e', desk) press('holdE', desk)
check(#game.ordered == 1 and game.ordered[1] == 'nv3pi' and #game.messages == 5, 'Havadisa: asked of the game\'s spawner')
run(1)
local far, she = make('nv3pi', 50000, 300), make('nv3pi', 1200, 3300)
run(0.5)
check(she.CharacterMovement.stopped and not she.collides and near(she.loc.Z, 3300), 'there without a body: kept still, not shown')
she.bHidden, she.Mesh.SkeletalMesh = false, new('/Game/Baked.Default')
run(0.5)
check(#she.parts == 0 and near(she.loc.Z, 3300), 'a body of the files is not her own yet')
she.Mesh.SkeletalMesh = havadisas
run(0.3)
check(near(she.loc.X, 1000) and near(she.loc.Z, 498) and near(she.yaw, 180) and #she.parts == 1, 'her own body: over the projector, as a hologram')
check(she.parts[1].materials[1].base == BLUE and she.parts[1].materials[4].textures['Mesh Normal'] == faceRelief, 'her face and eyes, though the materials are nameless copies')
for _, i in ipairs({ 0, 2, 3 }) do check(she.parts[1].materials[i] == INVISIBLE, 'slot ' .. i .. ' of hers is left out') end
check(real.collides and #real.parts == 0 and far.collides and not real.CharacterMovement.stopped, 'the real one, and one far away, are left alone')
run(0.8)
check(game.talking and game.starts[#game.starts].npc == she and game.starts[#game.starts].tree == reps.LIST[2].tree, 'the conversation starts with her')
game.talking = false run(2)
check(she.destroyed and not real.destroyed, 'and she goes after it')
she.gone, byPath[she.path] = true, nil
table.remove(built) table.remove(built)
-- nobody comes: said after 10 s; one who comes later is sent away
press('holdE', desk) run(10.5)
check(game.messages[6]:find('did not bring them'), 'nobody came: said')
local lateOne = make('nv3pi', 1200, 3300)
lateOne.bHidden, lateOne.Mesh.SkeletalMesh = false, havadisas
run(0.3)
check(lateOne.destroyed and #lateOne.parts == 0, 'one who comes after that is sent away')
press('f', desk)

-- the Move tool: the station's own projector goes at once, and is back on the new spot
local brush = new('/Game/Brush', { m_PlaceableBlueprint = NULL, m_LinkedPlaceable = desk })
brush.IsA = function(_, c) return c == BRUSH or c == '/Script/DuneSandbox.PlaceableBrush' end
brush.class = BRUSH
handler.m_BuildableBrush = brush
run(0.3)
check(viewActor.bHidden == true and viewActor.collides == false, 'picked up: hidden, in nobody\'s way')
desk.loc.X, desk.yaw, handler.m_BuildableBrush = 1500, 0, NULL
run(1.1)
check(viewActor.bHidden == false and viewActor.collides and near(viewActor.loc.X, 1500) and near(viewActor.yaw, 0) and liveViews() == 1, 'placed: the same view, on the new spot')

-- the build preview: the whole station, in the game's build material, silent, following the preview
local model = component(ACTOR, '/Game/Preview.SM_Base')
local at, size = { X = 5000, Y = 5168, Z = 200 }, 0.75
model.K2_GetComponentLocation = function() return at end
model.K2_GetComponentRotation = function() return { Yaw = 0 } end
model.K2_GetComponentScale = function() return { X = size, Y = size, Z = size } end
local preview = new('/Game/Preview', { m_BuildingType = { Name = text(piece.row) }, SM_Base = model, m_bIsHologram = true, bHidden = false })
brush.m_LinkedPlaceable, brush.m_PlaceableBlueprint, handler.m_BuildableBrush = NULL, preview, brush
local before = #spawned.views
run(1)
local ghosts = {}
for i = before + 1, #spawned.views do ghosts[#ghosts + 1] = spawned.views[i] end
check(#ghosts == 17 and logged('all 17 other parts are shown'), 'the preview shows the projector, the panel and every button')
for i, g in ipairs(ghosts) do
    local p, part = layout.parts[i], g.parts[1]
    check(g.StaticMeshComponent.mesh == nil and part.class == SILENT and part.mesh.path == p.mesh and part.visible and part.collision == 0, 'ghost ' .. i .. ' is silent and touches nothing')
    check(part.materials[0].base == handler.m_BuildingBrushMaterial and part.noNanite == true, 'ghost ' .. i .. ' wears the build material')
    check(near(g.loc.X, 5000 + p.x) and near(g.loc.Y, 5000 + p.y) and near(g.loc.Z, 200 + p.z) and near(g.yaw, p.yaw) and near(g.roll, p.roll)
        and near(g.size or 1, p.scale), 'ghost ' .. i .. ' stands where the placed one does')
end
handler.m_BuildableBrush = NULL
run(0.2)
for i, g in ipairs(ghosts) do check(g.parts[1].visible == false, 'preview put away: ghost ' .. i .. ' hidden') end

-- dismantled during a call
press('holdE', desk) run(1)
check(liveNpcs() == 1 and game.talking, 'a call')
table.remove(placed, 1)
run(1.3)
check(liveNpcs() == 0 and viewActor.destroyed, 'the station dismantled: the projector and the representative go')
game.talking = false
-- a new world: nothing of the old one is touched
place(9, 0, 0, 0, 0) run(1.1)
press('holdE', placed[#placed]) run(1)
mapHooks.pre()
for _, a in ipairs(spawned.views) do a.gone = true byPath[a.path] = nil end
for _, a in ipairs(spawned.npcs) do a.gone = true byPath[a.path] = nil end
placed, game.talking = {}, false
run(1) mapHooks.post() run(2)
check(not logged(' error: ') and not logged('error: '), 'no errors in the log')
check(#touches == 0, 'no method of a null or dead object: ' .. tostring(touches[1]))

-- an older WiseCore, without the shared files: it says so and does nothing
local loopsBefore = #loops
NativeSharedFolder = function() return 'no-such-folder' end
dofile('LandsraadHotline/Scripts/main.lua')
check(logged('NOT WORKING: this WiseCore has no station.lua, update WiseCore') and #loops == loopsBefore, 'an old WiseCore: said, stopped')

io.write(passed, ' checks passed\n')
