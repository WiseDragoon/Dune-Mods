-- Research probe (DevBridge, reads only), 2026-12-08: the fuel capacity of vehicle module rows. Finds the fuel fields of
-- BaseVehicleModuleTableRow and its component structs, then prints the sandbike's module rows that have one.
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
local out = {}
local row = StaticFindObject('/Script/DuneSandbox.BaseVehicleModuleTableRow')
out[#out + 1] = '== BaseVehicleModuleTableRow ' .. N.size(row, 'struct') .. 'B super ' .. (row:GetSuperStruct() and row:GetSuperStruct():GetFName():ToString() or '-')
local function walk(st, prefix, depth)
    st:ForEachProperty(function(p)
        local kind, sub = N.kind(p)
        local n = p:GetFName():ToString()
        if depth == 0 or n:find('Fuel') then out[#out + 1] = string.format('%s%-34s %-16s @%d%s', prefix, n, kind, p:GetOffset_Internal(), sub and (' <' .. sub:GetFName():ToString() .. '>') or '') end
        if sub and depth < 2 and kind == 'StructProperty' then walk(sub, prefix .. '   ', depth + 1) end
    end)
end
walk(row, '   ', 0)
return table.concat(out, '\n')
