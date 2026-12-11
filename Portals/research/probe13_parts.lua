-- Portals research probe 13 (DevBridge, READS ONLY): the component variables of the candidate base classes (the parts a WiseCore
-- `model` can replace), with the mesh each shows on its default object when it has one.   tools/bridge.sh Portals/research/probe13_parts.lua
-- RULE: IsValid() before any method call.
local ROWS = { 'SpiceSilo_Placeable', 'Table', 'PlantPot_S_Placeable', 'Neut_FloorLamp_1_Player_Placeable', 'Neut_FloorLamp_2_Player_Placeable' }
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local dt = StaticFindObject('/Game/Dune/Systems/Building/Data/CDT_PlaceableData.CDT_PlaceableData')
local ksl = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
if not (valid(dt) and valid(ksl)) then return 'no table' end
for _, name in ipairs(ROWS) do
    local row = try(function() return dt:FindRow(name) end)
    local path = row and try(function() return ksl:Conv_SoftClassReferenceToString(row.m_Placeable):ToString() end)
    print('== ' .. name .. '  ' .. tostring(path))
    local cls = path and try(function() return StaticFindObject(path) end)
    if not valid(cls) then cls = path and try(function() return LoadAsset(path) end) end
    if valid(cls) then
        local depth = 0
        local c = cls
        while valid(c) and depth < 12 do
            local cname = fname(c)
            pcall(function()
                c:ForEachProperty(function(p)
                    local kind = try(function() return p:GetClass():GetFName():ToString() end) or '?'
                    if kind == 'ObjectProperty' then
                        local pc = try(function() return p:GetPropertyClass():GetFName():ToString() end) or '?'
                        if pc:find('Component', 1, true) then print(string.format('   %-12s %-40s %s', cname:sub(1, 12), fname(p), pc)) end
                    end
                end)
            end)
            c = try(function() return c:GetSuperStruct() end)
            depth = depth + 1
        end
    else
        print('   class not loaded')
    end
end
return 'done'
