-- Research probe (DevBridge, reads only), 2026-12-08: the sandbike's modules at full precision, to a file named by S.file
-- (uid, type, max, relative, decayed max relative, current durability points, welder valid).
local out = {}
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if v:IsValid() and v:GetClass():GetFName():ToString():find('Sandbike') then
        local h = v.m_CachedVehicleHealthInfo
        out[#out + 1] = string.format('health cur %.4f max %.4f norm %.5f totalMax %.4f critical %s wrecked %s', h.m_CurrentHealth, h.m_MaxHealth, h.m_NormalizedHealth, h.m_TotalMaxHealth, tostring(h.m_bInCriticalState), tostring(h.m_bInWreckedState))
        local items = v.m_VehicleModules.m_Items
        for i = 1, items:GetArrayNum() do
            local m = items[i]
            out[#out + 1] = string.format('uid %-3s type %-3s row %-3s max %8.2f rel %.6f decayedMaxRel %.6f  current %8.3f  welder %s', tostring(m.UniqueID), tostring(m.ModuleType), tostring(m.ModuleRowIdx),
                m.MaxDurability, m.RelativeDurability, m.RelativeDecayedMaxDurability, m.RelativeDurability * m.MaxDurability, tostring(m.m_CurrentWeldingPlayer:IsValid()))
        end
    end
end
local f = io.open('Z:/tmp/claude-1000/s/241320453777/scratchpad/' .. (S and S.file or 'sandbike.txt'), 'w')
f:write(table.concat(out, '\n'), '\n') f:close()
return table.concat(out, '\n')
