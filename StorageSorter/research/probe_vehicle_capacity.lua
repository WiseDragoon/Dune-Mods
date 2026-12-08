-- Research probe (DevBridge, reads only), 2026-12-08: for each loaded vehicle of the given classes, every module's row in
-- CDT_BaseVehicleModules (ModuleRowIdx = 0-based ForEachRow position), its name and m_StaticData.m_FuelCapacity, and the sum.
local out = {}
local rows, byIdx = nil, {}
for _, dt in ipairs(FindAllOf('DataTable') or {}) do
    if dt:GetFName():ToString() == 'CDT_BaseVehicleModules' then
        local i = 0
        dt:ForEachRow(function(name, row) byIdx[i] = { name = tostring(name), cap = row.m_StaticData.m_FuelCapacity } i = i + 1 end)
    end
end
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    local cn = v:IsValid() and v:GetClass():GetFName():ToString() or ''
    if cn:find('Sandbike') or cn:find('TreadWheel') or cn:find('Buggy') then
        local sum, parts = 0, {}
        local items = v.m_VehicleModules.m_Items
        for i = 1, items:GetArrayNum() do
            local m = items[i]
            local r = byIdx[m.ModuleRowIdx]
            sum = sum + (r and r.cap or 0)
            parts[#parts + 1] = string.format('t%d %s=%g', m.ModuleType, r and r.name or '?', r and r.cap or -1)
        end
        out[#out + 1] = string.format('%s: sum %g | %s', cn, sum, table.concat(parts, ', '))
    end
end
return table.concat(out, '\n')
