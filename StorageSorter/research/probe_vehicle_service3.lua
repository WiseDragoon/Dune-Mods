-- Research probe (DevBridge, reads only), 2026-12-08: struct layouts for fuel and module durability, and each loaded
-- vehicle's health, refuel rate and module list as the game's own functions report them.
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
local SCRIPT = '/Script/DuneSandbox.'
local seen = {}
local function dumpStruct(st, indent, depth)
    st:ForEachProperty(function(p)
        local kind, sub = N.kind(p)
        local extra = ''
        if kind == 'ArrayProperty' then
            local ok, inner = pcall(function() return p:GetInner() end)
            if ok and inner then
                local ik, isub = N.kind(inner)
                extra = ' of ' .. ik .. (isub and (' <' .. isub:GetFName():ToString() .. '>') or '')
                if isub and depth < 3 and not seen[isub:GetFName():ToString()] then
                    seen[isub:GetFName():ToString()] = true
                    print(string.format('%s%-34s %-18s @%d%s', indent, p:GetFName():ToString(), kind, p:GetOffset_Internal(), extra))
                    dumpStruct(isub, indent .. '      ', depth + 1)
                    return
                end
            end
        end
        print(string.format('%s%-34s %-18s @%d%s', indent, p:GetFName():ToString(), kind, p:GetOffset_Internal(),
            sub and (' <' .. sub:GetFName():ToString() .. ' ' .. tostring(N.size(sub, 'struct')) .. 'B>') or extra))
        if sub and depth < 3 and not seen[sub:GetFName():ToString()] then
            seen[sub:GetFName():ToString()] = true
            dumpStruct(sub, indent .. '      ', depth + 1)
        end
    end)
end
for _, n in ipairs({ 'FuelContainerComponent_BlueprintWrapper', 'FuelContainerStats', 'VehicleModuleDurabilityComponent_BlueprintWrapper',
    'VehicleModuleInfo', 'VehicleModulesContainer', 'VehicleModuleComponent' }) do
    local st = StaticFindObject(SCRIPT .. n)
    print('== ' .. n .. ((st and st:IsValid()) and (' ' .. N.size(st, 'struct') .. 'B') or ' NOT FOUND'))
    if st and st:IsValid() then dumpStruct(st, '   ', 0) end
end
print('== per vehicle')
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if v:IsValid() then
        local h = v.m_CachedVehicleHealthInfo
        print(string.format('%s  refuelRate %s initialFuel %s', v:GetClass():GetFName():ToString(), tostring(v.m_RefuelRate), tostring(v.m_InitialFuel)))
        print(string.format('   cached health cur %.1f max %.1f norm %.3f totalMax %.1f critical %s wrecked %s', h.m_CurrentHealth, h.m_MaxHealth,
            h.m_NormalizedHealth, h.m_TotalMaxHealth, tostring(h.m_bInCriticalState), tostring(h.m_bInWreckedState)))
        local mods = v:GetVehicleModules()
        print('   GetVehicleModules -> ' .. tostring(mods) .. ' n=' .. tostring(mods and #mods))
    end
end
return 'done'
