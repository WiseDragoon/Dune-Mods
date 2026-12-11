-- Portals research (DevBridge): a timed, reversible, VISUAL-ONLY experiment on the pillar preview's mesh component (nothing placed is touched):
--   5 s lead-in, then 30 s with the mesh forced to LOD 0, then back to automatic (the LOD half of preview_experiment.lua, longer).
-- Does the blob turn into the real column in either stage? Needs a pillar preview out. Writes its steps to the scratchpad log below.
local LOG = 'Z:/tmp/claude-1000/s/909253606264/scratchpad/preview_exp.log'
local function log(s) local f = io.open(LOG, 'a') if f then f:write(os.date('%H:%M:%S ') .. s .. '\n') f:close() end end
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function meshComp()
    local pc = try(function() return FindFirstOf('DunePlayerController') end)
    local pawn = valid(pc) and try(function() return pc.Pawn end)
    local comp = valid(pawn) and try(function() return pawn.m_DuneBuildSystemComponent end)
    local h = valid(comp) and try(function() return comp.m_BrushHandler end)
    local brush = valid(h) and try(function() return h.m_BuildableBrush end)
    local placeable = valid(brush) and try(function() return brush.m_PlaceableBlueprint end)
    if not valid(placeable) or try(function() return placeable.m_BuildingType.Name:ToString() end) ~= 'WC_PortalPillar' then return nil end
    local list = try(function() return placeable:K2_GetComponentsByClass(StaticFindObject('/Script/Engine.StaticMeshComponent')) end)
    local mc
    if type(list) == 'table' then mc = try(function() return list[1]:get() end) or list[1]
    elseif list ~= nil then list:ForEach(function(_, e) if not mc then mc = try(function() return e:get() end) end end) end
    if valid(mc) then return mc end
end
local function refresh(mc) -- the render state is rebuilt when visibility changes: off and on in one frame
    try(function() mc:SetVisibility(false, false) end)
    try(function() mc:SetVisibility(true, false) end)
end
local t0, stage = os.clock(), 0
log('lod experiment started')
local handle
handle = LoopInGameThreadWithDelay(500, function()
    local t = os.clock() - t0
    local mc = meshComp()
    local function step(n, name, f)
        if stage >= n then return end
        stage = n
        if not mc then log(name .. ': no preview out, skipped') return end
        f(mc)
        log(name .. ': done; forcedLod=' .. tostring(try(function() return mc.ForcedLodModel end)))
    end
    if t >= 5 then step(1, 'forced LOD 0 on', function(c) try(function() c:SetForcedLodModel(1) end) end) end
    if t >= 35 then
        step(2, 'back to automatic', function(c) try(function() c:SetForcedLodModel(0) end) end)
        log('lod experiment finished')
        CancelDelayedAction(handle)
    end
end)
return 'lod experiment running (about 40 s)'
