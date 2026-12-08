-- Research probe (DevBridge, reads only), 2026-12-08: every vehicle module row whose static data has a fuel capacity, per
-- table, with the module type, to see which module carries a vehicle's fuel capacity. Also the sandbike's modules' ModuleRowIdx.
local out = {}
for _, dt in ipairs(FindAllOf('DataTable') or {}) do
    local ok, tn = pcall(function() return dt:GetFName():ToString() end)
    local rs = ok and pcall(function() return dt.RowStruct:GetFName():ToString() end) and dt.RowStruct:GetFName():ToString()
    if rs == 'BaseVehicleModuleTableRow' then
        local n, withFuel = 0, {}
        pcall(function()
            dt:ForEachRow(function(name, row)
                n = n + 1
                local cap = row.m_StaticData.m_FuelCapacity
                if cap and cap > 0 then
                    local ty = pcall(function() return row.m_StaticData.VehicleModuleType end) and row.m_StaticData.VehicleModuleType
                    withFuel[#withFuel + 1] = string.format('      %-48s type %-3s fuel %.1f', tostring(name), tostring(ty), cap)
                end
            end)
        end)
        out[#out + 1] = string.format('%s: %d rows, %d with fuel', tn, n, #withFuel)
        table.sort(withFuel)
        for _, l in ipairs(withFuel) do out[#out + 1] = l end
    end
end
return table.concat(out, '\n')
