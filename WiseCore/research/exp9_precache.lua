-- WiseCore experiment 9: does preparing the pair (mesh, build-preview material) make a prop mesh draw in a preview?
-- Hypothesis (2026-12-02, the user's idea): the engine prepares a component's GPU programs (PSOs) when it is
-- registered (r.PSOPrecaching 1, r.PSOPrecache.ProxyCreationWhenPSOReady 1: no drawing until they are ready). NBS's
-- item classes exist from startup with their part meshes; a mesh WiseCore swaps onto a preview later never had the
-- pair (mesh, M_Building_Materialization) prepared, so its component is never drawn.
-- Stages (S.stage), each run separately with tools/bridge.sh WiseCore/research/exp9_precache.lua:
--   A  spawn a hidden StaticMeshActor 50 m below the player, DEFERRED: mesh and preview material set before it
--      registers (registration is when the engine prepares), then finished. Kept in S.precacheActor (a path).
--   B  swap the current build preview's SM_Base to the mesh (preview must be out)
--   C  remove the hidden actor
-- RULE: valid(x) before ANY access to x (property or method). pcall does not catch a null access inside UE4SS.
local MESH = S.precacheMesh or
    '/Game/Dune/Environment/Props/Hark/Terminals/Meshes/SM_Env_Prop_Hark_Terminal_Comms02.SM_Env_Prop_Hark_Terminal_Comms02'
local MATERIAL = '/Game/Dune/Systems/Building/Materials/MI_Building_Materialization_Brush.MI_Building_Materialization_Brush'
local stage = S.stage or 'A'
local function step(text) log('[WC exp9 ' .. stage .. '] ' .. text) print(text) end

local function asset(path)
    local a = LoadAsset(path) -- LoadAsset returns two values: keep only the first
    if valid(a) then return a end
    return nil
end

local function previewBody()
    local pc = FindFirstOf('DunePlayerController')
    if not valid(pc) then return nil, 'no player controller' end
    local pawn = pc.Pawn
    if not valid(pawn) then return nil, 'no pawn' end
    local bs = pawn.m_DuneBuildSystemComponent
    if not valid(bs) then return nil, 'no build system' end
    local handler = bs.m_BrushHandler
    if not valid(handler) then return nil, 'no brush handler' end
    local brush = handler.m_BuildableBrush
    if not valid(brush) then return nil, 'no build preview out' end
    local h = brush.m_PlaceableBlueprint
    if not valid(h) then return nil, 'the brush has no preview actor' end
    for _, c in ipairs(h:K2_GetComponentsByClass(StaticFindObject('/Script/Engine.StaticMeshComponent')) or {}) do
        local comp = c:get()
        if valid(comp) and fname(comp) == 'SM_Base' then return comp, fname(h) end
    end
    return nil, 'no SM_Base on the preview'
end

if stage == 'A' then
    if S.precacheActor then step('already spawned: ' .. S.precacheActor) return end
    local mesh, mat = asset(MESH), asset(MATERIAL)
    if not (mesh and mat) then step('mesh or material not found') return end
    local pc = FindFirstOf('DunePlayerController')
    if not valid(pc) then step('no player controller') return end
    local pawn = pc.Pawn
    if not valid(pawn) then step('no pawn') return end
    local loc = pawn:K2_GetActorLocation()
    local xf = { Translation = { X = loc.X, Y = loc.Y, Z = loc.Z - 5000 }, Rotation = { X = 0, Y = 0, Z = 0, W = 1 },
        Scale3D = { X = 1, Y = 1, Z = 1 } }
    local gs = StaticFindObject('/Script/Engine.Default__GameplayStatics')
    local cls = StaticFindObject('/Script/Engine.StaticMeshActor')
    if not (valid(gs) and valid(cls)) then step('engine classes not found') return end
    step('deferred spawn')
    local a = gs:BeginDeferredActorSpawnFromClass(pc, cls, xf, 1, nil, 1)
    if not valid(a) then step('deferred spawn failed') return end
    S.precacheActor = a:GetFullName():match('^%S+ (.+)$')
    -- everything between the deferred spawn and FinishSpawningActor is under pcall: the actor is always finished
    local ok, err = pcall(function()
        local c = a.StaticMeshComponent
        if not valid(c) then step('the actor has no StaticMeshComponent (finishing it anyway)') return end
        c.Mobility = 2
        c.StaticMesh = mesh
        local slots = 0
        for i = 0, 15 do
            local okm, m = pcall(function() return mesh:GetMaterial(i) end)
            if okm and type(m) == 'userdata' and valid(m) then slots = i + 1 end
        end
        for i = 1, math.max(slots, 1) do c.OverrideMaterials[i] = mat end
        step('mesh and ' .. slots .. ' material slot(s) set before registration')
    end)
    if not ok then step('setting up failed (finishing anyway): ' .. tostring(err)) end
    gs:FinishSpawningActor(a, xf, 1)
    step('finished: ' .. S.precacheActor)
elseif stage == 'B' then
    local mesh = asset(MESH)
    local body, who = previewBody()
    if not (mesh and body) then step('cannot swap: ' .. tostring(who)) return end
    body:SetStaticMesh(mesh)
    step('preview ' .. who .. ' SM_Base now ' .. fname(mesh))
elseif stage == 'C' then
    local a = S.precacheActor and StaticFindObject(S.precacheActor)
    if valid(a) then a:K2_DestroyActor() step('hidden actor removed') else step('no hidden actor') end
    S.precacheActor = nil
end
