-- Research probe (DevBridge, reads only), 2026-12-08: every loaded vehicle's modules as the vehicle lists them
-- (UniqueID, ModuleType, MaxDurability, RelativeDurability, RelativeDecayedMaxDurability, welder), one line per vehicle.
-- S.only: a substring of the class name to restrict to.
local out = {}
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if v:IsValid() then
        local cn = v:GetClass():GetFName():ToString()
        if not (S and S.only) or cn:find(S.only) then
            local h = v.m_CachedVehicleHealthInfo
            local parts = {}
            local items = v.m_VehicleModules.m_Items -- the container's items read as plain structs (GetVehicleModules() gives params: needs :get())
            for i = 1, items:GetArrayNum() do
                local m = items[i]
                local ok, s = pcall(function()
                    return string.format('%s:t%s %.0f/%.3f/%.3f', tostring(m.UniqueID), tostring(m.ModuleType), m.MaxDurability, m.RelativeDurability, m.RelativeDecayedMaxDurability)
                end)
                parts[#parts + 1] = ok and s or ('?' .. tostring(s))
            end
            out[#out + 1] = string.format('%s hp %.2f/%.2f  %s', cn, h.m_CurrentHealth, h.m_MaxHealth, table.concat(parts, '  '))
        end
    end
end
return table.concat(out, '\n')
