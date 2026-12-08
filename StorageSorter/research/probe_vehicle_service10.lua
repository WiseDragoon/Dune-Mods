-- Research probe (DevBridge, reflection only), 2026-12-08: where a vehicle's fuel capacity is stored. The fields of
-- VehicleModuleComponent, the data tables whose row struct is about vehicle modules, and the sandbike's modules' row indexes.
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
local out = {}
local st = StaticFindObject('/Script/DuneSandbox.VehicleModuleComponent')
out[#out + 1] = '== VehicleModuleComponent ' .. N.size(st, 'struct') .. 'B'
st:ForEachProperty(function(p)
    local kind, sub = N.kind(p)
    out[#out + 1] = string.format('   %-34s %-16s @%d%s', p:GetFName():ToString(), kind, p:GetOffset_Internal(), sub and (' <' .. sub:GetFName():ToString() .. '>') or '')
end)
out[#out + 1] = '== data tables about vehicle modules'
for _, dt in ipairs(FindAllOf('DataTable') or {}) do
    local ok, name = pcall(function() return dt:GetFName():ToString() .. ' row struct ' .. dt.RowStruct:GetFName():ToString() end)
    if ok and (name:find('Vehicle') or name:find('Module')) then out[#out + 1] = '   ' .. name end
end
local bike
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do if v:IsValid() and v:GetClass():GetFName():ToString():find('Sandbike') then bike = v end end
if bike then
    out[#out + 1] = '== sandbike modules'
    local items = bike.m_VehicleModules.m_Items
    for i = 1, items:GetArrayNum() do
        local m = items[i]
        out[#out + 1] = string.format('   uid %s type %s rowIdx %s max %.0f', tostring(m.UniqueID), tostring(m.ModuleType), tostring(m.ModuleRowIdx), m.MaxDurability)
    end
end
return table.concat(out, '\n')
