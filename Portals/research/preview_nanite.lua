-- Portals research (DevBridge, READ ONLY): is the pillar's column mesh a Nanite mesh, and what are its fallback / LOD settings? The
-- preview's mesh component has bDisallowNanite=true (the placed pillar's has false), so the preview is drawn from the mesh's fallback LODs.
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local mesh = StaticFindObject('/Game/DLC/B1C2/Environment/Ecolabs/Architecture/Interior/Column_Stone/Meshes/SM_Env_Ecolab_Conan_Arch_Int_Column_Stone_Medium_02.SM_Env_Ecolab_Conan_Arch_Int_Column_Stone_Medium_02')
if not valid(mesh) then return 'mesh not loaded' end
print('numLODs ' .. tostring(try(function() return mesh:GetNumLODs() end)))
local ns = try(function() return mesh.NaniteSettings end)
print('NaniteSettings: ' .. tostring(ns) .. ' valid=' .. tostring(valid(ns)))
for _, f in ipairs({ 'bEnabled', 'bPreserveArea', 'bExplicitTangents', 'PositionPrecision', 'NormalPrecision', 'TangentPrecision', 'TargetMinimumResidencyInKB',
    'KeepPercentTriangles', 'TrimRelativeError', 'FallbackPercentTriangles', 'FallbackRelativeError', 'DisplacementUVChannel' }) do
    local v = ns ~= nil and try(function() return ns[f] end)
    print('  ' .. f .. ' = ' .. tostring(v))
end
for _, f in ipairs({ 'LODGroup', 'bAutoComputeLODScreenSize', 'MinLOD', 'LODForCollision', 'StreamingDistanceMultiplier', 'bSupportRayTracing',
    'bGenerateMeshDistanceField', 'bHasNavigationData', 'NumStreamedMips', 'ElementToIgnoreForTexFactor' }) do
    local v = try(function() return mesh[f] end)
    print('  mesh.' .. f .. ' = ' .. tostring(v))
end
local mats = try(function() return mesh.StaticMaterials end)
print('StaticMaterials: ' .. tostring(mats and try(function() return mats:GetArrayNum() end)))
local b = try(function() return mesh:GetBounds() end)
print('bounds extent ' .. tostring(b and try(function() return b.BoxExtent.X end)) .. ' ' .. tostring(b and try(function() return b.BoxExtent.Y end)) .. ' ' .. tostring(b and try(function() return b.BoxExtent.Z end)))
for lod = 0, 4 do
    print(string.format('  LOD %d: sections %s', lod, tostring(try(function() return mesh:GetNumSections(lod) end))))
end
return 'done'
