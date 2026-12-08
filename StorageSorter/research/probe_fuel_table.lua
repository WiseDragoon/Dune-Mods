-- Research probe (DevBridge, reads only), 2026-12-08: the game's fuel container item table (what each fuel cell holds).
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
local out = {}
local rs = StaticFindObject('/Script/DuneSandbox.FuelContainerItemTableRow')
out[#out + 1] = '== FuelContainerItemTableRow ' .. N.size(rs, 'struct') .. 'B'
local function walk(st, prefix, depth)
    st:ForEachProperty(function(p)
        local kind, sub = N.kind(p)
        out[#out + 1] = string.format('%s%-30s %-16s @%d%s', prefix, p:GetFName():ToString(), kind, p:GetOffset_Internal(), sub and (' <' .. sub:GetFName():ToString() .. '>') or '')
        if sub and kind == 'StructProperty' and depth < 1 then walk(sub, prefix .. '   ', depth + 1) end
    end)
end
walk(rs, '   ', 0)
for _, dt in ipairs(FindAllOf('DataTable') or {}) do
    local ok, name = pcall(function() return dt.RowStruct:GetFName():ToString() end)
    if ok and name == 'FuelContainerItemTableRow' then
        out[#out + 1] = '== ' .. dt:GetFName():ToString()
        pcall(function()
            dt:ForEachRow(function(rowName, row)
                local fs
                pcall(function() fs = row.FuelContainerStats end)
                local s = tostring(rowName)
                if fs then s = s .. string.format(' current %s capacity %s', tostring(fs.CurrentFuelAmount), tostring(fs.FuelCapacity)) end
                out[#out + 1] = '   ' .. s
            end)
        end)
    end
end
return table.concat(out, '\n')
