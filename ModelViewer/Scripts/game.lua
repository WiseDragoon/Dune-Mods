-- Game access for the model viewer (UE4SS, game thread only), after the Elevator mod's game.lua and its rules:
-- check valid(o) before using any object from a property or a lookup (UE4SS's own methods, GetFName and the like, on
-- a null object crash the game, and pcall cannot catch that), and keep no UObject between frames (keep paths).
local G = {}

local function call(f)
    local ok, v = pcall(f)
    if ok then return v end
    return nil
end
G.call = call

local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
G.valid = valid

-- "Class /Path.To:Obj" -> "/Path.To:Obj", for StaticFindObject.
function G.pathOf(o) return o:GetFullName():match('^%S+ (.+)$') end

-- The object at path, or nil. Only for objects that should exist: a miss costs ~34 ms.
function G.find(path)
    if path == nil then return nil end
    local o = StaticFindObject(path)
    if valid(o) then return o end
    return nil
end

-- A game asset, loaded if needed, or nil: ~0 ms when loaded, a few ms (a big mesh: more) when not, no delay for a
-- wrong path.
local function asset(path)
    local a = call(function() return LoadAsset(path) end)
    if valid(a) then return a end
    return nil
end

function G.player()
    local pc = FindFirstOf('PlayerController')
    if not valid(pc) then return nil end
    local pawn = call(function() return pc:K2_GetPawn() end)
    if not valid(pawn) then return nil end
    return pc, pawn
end

-- The world the pawn is in, as an address (compare only).
function G.worldKey(pawn)
    local w = call(function() return pawn:GetWorld() end)
    if valid(w) then return w:GetAddress() end
    return nil
end

local function components(actor, classPath)
    local list = {}
    local cls = StaticFindObject(classPath)
    for _, e in ipairs(call(function() return actor:K2_GetComponentsByClass(cls) end) or {}) do
        local c = call(function() return e:get() end)
        if valid(c) then list[#list + 1] = c end
    end
    return list
end

local function destroyed(a) return call(function() return a.bActorIsBeingDestroyed end) == true end

-- Placed pieces of a class (and, given `row`, of that building type only: WiseCore pieces share their base's game
-- class with the game's own pieces), skipping the build-mode hologram, the build brush's hidden preview, dismantled
-- pieces awaiting garbage collection and the class default. Each: { key = address, x, y, z, yaw, actor } (`actor`
-- only for this frame).
function G.rowOf(a) return call(function() return a.m_BuildingType.Name:ToString() end) end

function G.pieces(className, row)
    local list = {}
    for _, a in ipairs(FindAllOf(className) or {}) do
        if valid(a) and a:GetFName():ToString():sub(1, 9) ~= 'Default__' and not destroyed(a)
            and (row == nil or G.rowOf(a) == row)
            and call(function() return a.m_bIsHologram end) ~= true
            and call(function() return a.bHidden end) ~= true then
            local l = call(function() return a:K2_GetActorLocation() end)
            local r = call(function() return a:K2_GetActorRotation() end)
            if l and r then
                list[#list + 1] = { key = a:GetAddress(), x = l.X, y = l.Y, z = l.Z, yaw = r.Yaw, actor = a }
            end
        end
    end
    return list
end

-- The crate's painted labels (decal components of the chest base, showing the crate's "_MD" overlay) would float around
-- the console: hidden. The console model's own labels (its overlay, if it has one) are left alone. WiseCore 0.2.1 does
-- the same; this stays for a WiseCore that doesn't.
local CRATE_DECALS = 'SM_Env_Prop_Neut_Crate_Spice_01_A_MD'
function G.hideDecals(actor)
    for _, c in ipairs(components(actor, '/Script/Engine.StaticMeshComponent')) do
        if call(function() return c:GetClass():GetFName():ToString() end) == 'StaticMeshDecalsComponent'
            and call(function() return c:IsVisible() end) then
            local m = call(function() return c.StaticMesh end)
            local shown = valid(m) and call(function() return m:GetFName():ToString() end)
            if shown == CRATE_DECALS then
                c:SetVisibility(false, true)
            end
        end
    end
end

-- ---- the prompt: the piece's InteractableBaseComponent ---------------------------------------------------------
function G.prompt(actor)
    local c = call(function() return actor.m_InteractionsComponent end)
    if valid(c) then return c end
    return nil
end

-- The name set in Manage > General Settings, or '' when never renamed (the game keeps "##<row>" until then).
function G.customName(actor)
    local s = call(function() return actor.m_PlaceableDisplayCustomName:ToString() end) or ''
    if s:sub(1, 2) == '##' then return '' end
    return s
end

-- Sets the prompt lines (interaction classes, in order) unless they are already those, with room for all of them
-- before the game folds them into its wheel.
function G.setPrompts(comp, classes)
    local list = call(function() return comp.m_InteractionList end)
    if list == nil then return end
    local same = call(function() return list:GetArrayNum() end) == #classes
    if same then
        for i, k in ipairs(classes) do
            local cur = call(function() return list[i]:get() end) or call(function() return list[i] end)
            if not (valid(cur) and cur:GetAddress() == k:GetAddress()) then same = false break end
        end
    end
    if not same then
        list:Empty()
        for i, k in ipairs(classes) do list[i] = k end
    end
    if (call(function() return comp.m_MaxNumInteractionsWithoutWheel end) or 0) < #classes then
        comp.m_MaxNumInteractionsWithoutWheel = #classes
    end
end

-- The title is set by WiseCore's shared prompt_title.lua (Scripts/shared, found by NativeSharedFolder): it also redraws the prompt at
-- once when the title is on screen. With an older WiseCore the title is written as before and shows after a look away and back.
local titleLoaded, promptTitle = pcall(function() return dofile(NativeSharedFolder() .. '/prompt_title.lua') end)
if not titleLoaded then
    print('[ModelViewer] a new title shows only after a look away and back: WiseCore\'s prompt_title.lua is not available (' .. tostring(promptTitle) .. '), update WiseCore\n')
end

-- The prompt's title box (it takes several lines).
function G.setHeader(comp, text)
    if titleLoaded then return promptTitle.set(comp, text) end
    if call(function() return comp.m_InteractableDisplayName:ToString() end) ~= text then
        comp.m_InteractableDisplayName = FText(text)
    end
end

-- ---- the models --------------------------------------------------------------------------------------------------
-- Every static and skeletal mesh the game has, from its asset registry: a list of { package, asset, kind = 'static' |
-- 'skeletal' } (about 24,000 + 2,400; ~0.1 s), or nil when the registry cannot be asked for static meshes.
function G.meshes()
    local helpers = G.find('/Script/AssetRegistry.Default__AssetRegistryHelpers')
    local registry = helpers and call(function() return helpers:GetAssetRegistry() end)
    if not valid(registry) then return nil end
    local list = {}
    for _, class in ipairs({ { 'StaticMesh', 'static' }, { 'SkeletalMesh', 'skeletal' } }) do
        local found = {}
        local asked = call(function()
            registry:GetAssetsByClass({ PackageName = FName('/Script/Engine'), AssetName = FName(class[1]) }, found, false)
            return true
        end)
        if not asked and class[2] == 'static' then return nil end
        for _, e in ipairs(found) do
            local a = call(function() return e:get() end)
            local package = a and call(function() return a.PackageName:ToString() end)
            local name = a and call(function() return a.AssetName:ToString() end)
            if package and name then list[#list + 1] = { package = package, asset = name, kind = class[2] } end
        end
    end
    return list
end

-- ---- the previews: a StaticMeshActor for static meshes and a SkeletalMeshActor for skeletal ones, spawned by us
-- (Movable, no collision, so a big model cannot trap the player). Not saved: they vanish with the world.
local ACTORS = { static = '/Script/Engine.StaticMeshActor', skeletal = '/Script/Engine.SkeletalMeshActor' }
local COMPONENTS = { static = 'StaticMeshComponent', skeletal = 'SkeletalMeshComponent' }
-- A standing idle on the game's human skeleton (the baked NPCs and the player's body use it), played on every
-- skeletal model of that skeleton so a character does not stand in its bind pose.
G.IDLE = '/Game/Dune/Animations/Humans/Common/NPC/Dialog/Body/A_Human_NpcDialogue_Confident_Idle.A_Human_NpcDialogue_Confident_Idle'

local function component(a, kind)
    local c = a and call(function() return a[COMPONENTS[kind]] end)
    if valid(c) then return c end
    return nil
end

-- A new preview of `kind` ('static' or 'skeletal'). Returns its path, or nil.
function G.spawnPreview(pawn, p, kind)
    kind = kind or 'static'
    local world = call(function() return pawn:GetWorld() end)
    if not valid(world) then return nil end
    local a = call(function()
        return world:SpawnActor(StaticFindObject(ACTORS[kind]), { X = p.x, Y = p.y, Z = p.z }, { Pitch = 0, Yaw = 0, Roll = 0 })
    end)
    local c = component(a, kind)
    if not c then return nil end
    c:SetMobility(2) -- Movable
    a:SetActorEnableCollision(false)
    return G.pathOf(a)
end

-- Plays the standing idle on a skeletal component when its mesh has the idle's skeleton. True if it plays.
function G.animate(c, mesh)
    local idle = asset(G.IDLE)
    local skeleton = call(function() return mesh.Skeleton end)
    local wanted = idle and call(function() return idle.Skeleton end)
    if not (valid(skeleton) and valid(wanted) and skeleton:GetAddress() == wanted:GetAddress()) then return false end
    return call(function() c:PlayAnimation(idle, true) return true end) == true
end

-- Shows the model at meshPath on the preview (of the model's kind). Returns its bounds ({ min = { x, y, z }, max =
-- ... }, cm, around its pivot) and, for a skeletal mesh, whether it plays the idle; nil when it does not load (the
-- preview keeps what it showed).
function G.showModel(path, meshPath, kind)
    kind = kind or 'static'
    local c = component(G.find(path), kind)
    local mesh = c and asset(meshPath) or nil
    if not mesh then return nil end
    if kind == 'static' then
        local b = call(function() return mesh:GetBoundingBox() end)
        if not (b and b.Min and b.Max) then return nil end
        c:SetStaticMesh(mesh)
        return { min = { x = b.Min.X, y = b.Min.Y, z = b.Min.Z }, max = { x = b.Max.X, y = b.Max.Y, z = b.Max.Z } }
    end
    local b = call(function() return mesh:GetBounds() end) or call(function() return mesh:GetImportedBounds() end)
    if not (b and b.Origin and b.BoxExtent) then return nil end
    local set = call(function() c:SetSkeletalMeshAsset(mesh) return true end) or call(function() c:SetSkeletalMesh(mesh, true) return true end)
    if not set then return nil end
    local o, x = b.Origin, b.BoxExtent
    return { min = { x = o.X - x.X, y = o.Y - x.Y, z = o.Z - x.Z }, max = { x = o.X + x.X, y = o.Y + x.Y, z = o.Z + x.Z } },
        G.animate(c, mesh)
end

function G.placePreview(path, p, yaw, scale)
    local a = G.find(path)
    if a == nil then return end
    call(function() a:SetActorScale3D({ X = scale, Y = scale, Z = scale }) end) -- not yet seen in game: never in the way
    a:K2_SetActorLocationAndRotation({ X = p.x, Y = p.y, Z = p.z }, { Pitch = 0, Yaw = yaw, Roll = 0 }, false, {}, true)
end

function G.showPreview(path, on)
    local a = G.find(path)
    local c = component(a, 'static') or component(a, 'skeletal')
    if c then c:SetVisibility(on, true) end
end

-- ---- the hotbar's number keys ------------------------------------------------------------------------------------
-- Keys 1-8 are the game's RadialShortcuts input context; the game's own RadialShortcutsBlacklist context switches them
-- off (from the next frame) until it is removed. Returns true when this call switched them off (false when the game
-- had already done so, which is then left to the game, or when it failed).
local MUTE = 'RadialShortcutsBlacklist'
function G.muteShortcuts(on)
    local utils = G.find('/Script/DuneSandbox.Default__InputSystemUtils')
    local pc = utils and FindFirstOf('PlayerController')
    if not valid(pc) then return false end
    local context = { Name = FName(MUTE) }
    if not on then
        call(function() utils:RemoveInputContext(pc, context, {}) end)
        return false
    end
    if call(function() return utils:HasInputContext(pc, context) end) ~= false then return false end
    return call(function() utils:AddInputContext(pc, context, {}) return true end) == true
end

return G
