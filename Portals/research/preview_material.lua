-- Portals research (DevBridge, READ ONLY): the parameters the game sets on the pillar preview's ghost material (a dynamic instance of
-- M_Building_Materialization). Needs a pillar preview out. Run with: tools/bridge.sh Portals/research/preview_material.lua
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function nm(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local pc = try(function() return FindFirstOf('DunePlayerController') end)
local pawn = valid(pc) and try(function() return pc.Pawn end)
local comp = valid(pawn) and try(function() return pawn.m_DuneBuildSystemComponent end)
local h = valid(comp) and try(function() return comp.m_BrushHandler end)
local brush = valid(h) and try(function() return h.m_BuildableBrush end)
local placeable = valid(brush) and try(function() return brush.m_PlaceableBlueprint end)
if not valid(placeable) then return 'no preview out: hold the Portal Pillar piece' end
print('placeable ' .. nm(placeable) .. ' type ' .. tostring(try(function() return placeable.m_BuildingType.Name:ToString() end)))
local mc
local list = try(function() return placeable:K2_GetComponentsByClass(StaticFindObject('/Script/Engine.StaticMeshComponent')) end)
if type(list) == 'table' then mc = try(function() return list[1]:get() end) or list[1]
elseif list ~= nil then list:ForEach(function(_, e) if not mc then mc = try(function() return e:get() end) end end) end
if not valid(mc) then return 'no mesh component' end
local mat = try(function() return mc:GetMaterial(0) end)
print('material ' .. nm(mat) .. ' parent ' .. nm(try(function() return mat.Parent end)))
local function dump(label, arr, valueOf)
    if arr == nil then print(label .. ': ?') return end
    local n = try(function() return arr:GetArrayNum() end) or 0
    print(label .. ': ' .. n)
    arr:ForEach(function(_, e)
        local el = try(function() return e:get() end) or e
        local name = try(function() return el.ParameterInfo.Name:ToString() end)
        print('   ' .. tostring(name) .. ' = ' .. tostring(valueOf(el)))
    end)
end
local chain = mat
for depth = 1, 4 do
    if not valid(chain) then break end
    print('-- ' .. nm(chain) .. ' [' .. tostring(try(function() return chain:GetClass():GetFName():ToString() end)) .. ']')
    dump('scalar parameters', try(function() return chain.ScalarParameterValues end), function(el) return try(function() return el.ParameterValue end) end)
    dump('texture parameters', try(function() return chain.TextureParameterValues end), function(el) return nm(try(function() return el.ParameterValue end)) end)
    chain = try(function() return chain.Parent end)
end
dump('scalar parameters', try(function() return mat.ScalarParameterValues end), function(el) return try(function() return el.ParameterValue end) end)
dump('vector parameters', try(function() return mat.VectorParameterValues end), function(el)
    local v = try(function() return el.ParameterValue end)
    return v and string.format('%s %s %s %s', tostring(try(function() return v.R end)), tostring(try(function() return v.G end)), tostring(try(function() return v.B end)), tostring(try(function() return v.A end))) end)
dump('texture parameters', try(function() return mat.TextureParameterValues end), function(el) return nm(try(function() return el.ParameterValue end)) end)
return 'done'
