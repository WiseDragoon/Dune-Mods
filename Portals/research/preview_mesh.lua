-- Portals research (DevBridge, READ ONLY): why is the pillar preview a flat blob until the player is on top of it? Dumps, for the build
-- preview (the brush and its placeable) and for one placed pillar, every primitive component: class, mesh, materials, LOD and draw-distance
-- settings, scale, bounds, and the distance from the camera. Needs a pillar preview out (the piece held). Run with:
--   tools/bridge.sh Portals/research/preview_mesh.lua
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function nm(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local function full(o) return valid(o) and try(function() return o:GetFullName() end) or '?' end
local function num(x) return tonumber(tostring(x)) or tostring(x) end
local function f1(x) local n = tonumber(tostring(x)) return n and string.format('%.1f', n) or tostring(x) end
local function vec(v) if not v then return '?' end return f1(try(function() return v.X end)) .. ' ' .. f1(try(function() return v.Y end)) .. ' ' .. f1(try(function() return v.Z end)) end

local pc = try(function() return FindFirstOf('DunePlayerController') end)
local pawn = valid(pc) and try(function() return pc.Pawn end)
local comp = valid(pawn) and try(function() return pawn.m_DuneBuildSystemComponent end)
local h = valid(comp) and try(function() return comp.m_BrushHandler end)
if not valid(h) then return 'no build handler (not in the world?)' end
local brush = try(function() return h.m_BuildableBrush end)
local cam = valid(pc) and try(function() return pc.PlayerCameraManager end)
local camLoc = valid(cam) and try(function() return cam:GetCameraLocation() end)
print('camera ' .. vec(camLoc))
if not valid(brush) then return 'no brush: hold the Portal Pillar piece first' end
local placeable = try(function() return brush.m_PlaceableBlueprint end)
print('brush ' .. full(brush) .. ' at ' .. vec(try(function() return brush:K2_GetActorLocation() end)))
print('placeable ' .. full(placeable) .. ' type ' .. tostring(try(function() return placeable.m_BuildingType.Name:ToString() end)))
local bl = try(function() return brush:K2_GetActorLocation() end)
if bl and camLoc then
    local dx, dy, dz = num(bl.X) - num(camLoc.X), num(bl.Y) - num(camLoc.Y), num(bl.Z) - num(camLoc.Z)
    if type(dx) ~= 'number' or type(dy) ~= 'number' or type(dz) ~= 'number' then dx, dy, dz = 0, 0, 0 end
    print(string.format('distance camera -> brush %.0f cm', math.sqrt(dx * dx + dy * dy + dz * dz)))
end

local PROPS = { 'ForcedLodModel', 'bOverrideMinLOD', 'MinLOD', 'bDisallowNanite', 'bForceDisableNanite', 'CachedMaxDrawDistance', 'LDMaxDrawDistance',
    'MinDrawDistance', 'bNeverDistanceCull', 'bAllowCullDistanceVolume', 'bRenderInMainPass', 'bRenderCustomDepth', 'CustomDepthStencilValue',
    'bCastDynamicShadow', 'bUseAsOccluder', 'bHiddenInGame', 'Mobility', 'bReceivesDecals', 'TranslucencySortPriority', 'bUseViewOwnerDepthPriorityGroup',
    'bOwnerNoSee', 'bOnlyOwnerSee', 'LODBias', 'bVisible', 'bAffectDynamicIndirectLighting', 'bAffectDistanceFieldLighting' }
local function dumpComp(i, c)
    if not valid(c) then return end
    local mesh = try(function() return c.StaticMesh end)
    print(string.format('  [%d] %s <%s> mesh=%s', i, nm(c), tostring(try(function() return c:GetClass():GetFName():ToString() end)), nm(mesh)))
    print('      visible=' .. tostring(try(function() return c:IsVisible() end)) .. ' collision=' .. tostring(try(function() return c:GetCollisionEnabled() end))
        .. ' scale=' .. vec(try(function() return c:K2_GetComponentScale() end)) .. ' at=' .. vec(try(function() return c:K2_GetComponentLocation() end))
        .. ' extent=' .. vec(try(function() return c.Bounds.BoxExtent end)) .. ' radius=' .. f1(try(function() return c.Bounds.SphereRadius end)))
    local line = {}
    for _, p in ipairs(PROPS) do
        local v = try(function() return c[p] end)
        if v ~= nil then line[#line + 1] = p .. '=' .. tostring(v) end
    end
    print('      ' .. table.concat(line, ' '))
    local nmat = try(function() return c:GetNumMaterials() end)
    for m = 0, (tonumber(nmat) or 0) - 1 do
        local mat = try(function() return c:GetMaterial(m) end)
        local base = valid(mat) and try(function() return mat:GetBaseMaterial() end)
        print(string.format('      material %d: %s  (base %s)  %s', m, nm(mat), nm(base), full(mat)))
    end
    if valid(mesh) then
        print('      mesh: ' .. full(mesh) .. '  numLODs=' .. tostring(try(function() return mesh:GetNumLODs() end))
            .. ' minLOD=' .. tostring(try(function() return mesh.MinLOD.Default end)) .. ' nanite=' .. tostring(try(function() return mesh.NaniteSettings.bEnabled end)))
    end
end
local function dumpActor(title, a)
    print('== ' .. title .. ': ' .. full(a))
    if not valid(a) then return end
    local list = try(function() return a:K2_GetComponentsByClass(StaticFindObject('/Script/Engine.PrimitiveComponent')) end)
    local n = 0
    if type(list) == 'table' then
        for i, c in ipairs(list) do n = i dumpComp(i, try(function() return c:get() end) or c) end
    elseif list ~= nil then
        list:ForEach(function(_, elem) n = n + 1 dumpComp(n, try(function() return elem:get() end)) end)
    end
    print('  ' .. n .. ' primitive components')
end

dumpActor('BRUSH', brush)
if valid(placeable) and placeable ~= brush then dumpActor('PLACEABLE', placeable) end

-- one placed pillar, for comparison
local cls = valid(placeable) and try(function() return placeable:GetClass():GetFName():ToString() end)
local placed
for _, a in ipairs(cls and FindAllOf(cls) or {}) do
    if valid(a) and a ~= placeable and nm(a):sub(1, 9) ~= 'Default__' and try(function() return a.m_BuildingType.Name:ToString() end) == 'WC_PortalPillar'
        and try(function() return a.m_bIsHologram end) ~= true and try(function() return a.bHidden end) ~= true then placed = a break end
end
if placed then dumpActor('PLACED PILLAR', placed) else print('no placed pillar found') end
return 'done'
