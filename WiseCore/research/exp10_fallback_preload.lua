-- WiseCore experiment 10: a prop model drawn in build previews by loading it the way the game loads placeable models.
-- Finding (probe9): the game's placeable row models are loaded with Funcom's StaticMesh flag
-- bLoadNaniteFallbackMeshGeometry = true (43 of 43 game rows): their non-Nanite ("fallback") geometry is kept in
-- memory, and build previews draw without Nanite (their SM_Base has bDisallowNanite). A prop loaded normally has the
-- flag false: no fallback geometry, and a preview shows only its decals and lights. Setting the flag on an already
-- loaded mesh does nothing (the geometry was never read). So: set the flag on the StaticMesh class default object,
-- load the mesh (it is created with the flag and loads its fallback), restore the default.
-- Stages (S.stage):
--   A  at the main menu or in a world, BEFORE the mesh is loaded by anything: load MESH with the flag
--   B  build preview out: show MESH on the preview (Nanite disallowed, as the game does)
-- RULE: valid(x) before ANY access to x.
local MESH = S.fallbackMesh or
    '/Game/Dune/Environment/Props/Hark/Terminals/Meshes/SM_Env_Prop_Hark_Terminal_Comms01.SM_Env_Prop_Hark_Terminal_Comms01'
local stage = S.stage or 'A'
local function step(text) log('[WC exp10 ' .. stage .. '] ' .. text) print(text) end

if stage == 'A' then
    local existing = StaticFindObject(MESH)
    if valid(existing) then
        step('already loaded (flag ' .. tostring(existing.bLoadNaniteFallbackMeshGeometry) .. '): pick a mesh nothing loaded yet')
        return
    end
    local cdo = StaticFindObject('/Script/Engine.Default__StaticMesh')
    if not valid(cdo) then step('no StaticMesh default object') return end
    local before = cdo.bLoadNaniteFallbackMeshGeometry
    cdo.bLoadNaniteFallbackMeshGeometry = true
    local ok, m = pcall(function() return LoadAsset(MESH) end)
    cdo.bLoadNaniteFallbackMeshGeometry = before
    step('default restored to ' .. tostring(cdo.bLoadNaniteFallbackMeshGeometry))
    if not ok or not valid(m) then step('load failed: ' .. tostring(m)) return end
    WC_Root(m:GetAddress())
    step(string.format('%s loaded: bLoadNaniteFallbackMeshGeometry = %s', fname(m), tostring(m.bLoadNaniteFallbackMeshGeometry)))
elseif stage == 'B' then
    local m = StaticFindObject(MESH)
    if not valid(m) then step('mesh not loaded (run A)') return end
    local pc = FindFirstOf('DunePlayerController')
    local pawn = valid(pc) and pc.Pawn
    local bs = valid(pawn) and pawn.m_DuneBuildSystemComponent
    local handler = valid(bs) and bs.m_BrushHandler
    local brush = valid(handler) and handler.m_BuildableBrush
    local h = valid(brush) and brush.m_PlaceableBlueprint
    if not valid(h) then step('no build preview out') return end
    for _, c in ipairs(h:K2_GetComponentsByClass(StaticFindObject('/Script/Engine.StaticMeshComponent')) or {}) do
        local comp = c:get()
        if valid(comp) and fname(comp) == 'SM_Base' then
            comp.bDisallowNanite = true
            comp:SetStaticMesh(m)
            step('preview SM_Base now ' .. fname(m) .. ' (flag ' .. tostring(m.bLoadNaniteFallbackMeshGeometry) .. ')')
        end
    end
end
