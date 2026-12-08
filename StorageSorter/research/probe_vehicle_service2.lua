-- Research probe (DevBridge, reads only), 2026-12-08: layouts of the vehicle's health and module structs, the FGL
-- accessors for fuel and module durability (parameters and wrapper sizes; nothing is called), and the vehicles loaded.
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
local SCRIPT = '/Script/DuneSandbox.'
local function fields(struct, indent)
    struct:ForEachProperty(function(p)
        local kind, st = N.kind(p)
        print(string.format('%s%-36s %-20s @%d%s', indent, p:GetFName():ToString(), kind, p:GetOffset_Internal(),
            st and (' <' .. st:GetFName():ToString() .. ' ' .. tostring(N.size(st, 'struct')) .. 'B>') or ''))
    end)
end
local vc = StaticFindObject(SCRIPT .. 'DuneVehicle')
for _, n in ipairs({ 'm_CachedVehicleHealthInfo', 'm_VehicleModules' }) do
    vc:ForEachProperty(function(p)
        if p:GetFName():ToString() == n then
            local kind, st = N.kind(p)
            print('== ' .. n .. ' ' .. kind .. ' ' .. (st and st:GetFName():ToString() or ''))
            if st then fields(st, '   ') end
        end
    end)
end
for _, n in ipairs({ 'GetVehicleModules', 'GetHealthStats', 'GetVehicleModuleInfo', 'GetVehicleModuleInfoByType', 'IsWrecked',
    'HasBrokenEngine', 'GetModuleIdFromModuleRowIndex', 'GetModuleRowIndexFromModuleId', 'GetCriticalStateHealthStats' }) do
    local f = StaticFindObject(SCRIPT .. 'DuneVehicle:' .. n)
    if f and f:IsValid() then
        print('== fn DuneVehicle:' .. n .. ' (params ' .. tostring(N.size(f, 'params')) .. 'B)')
        f:ForEachProperty(function(p)
            local kind, st = N.kind(p)
            print(string.format('   %-34s %-20s @%d%s', p:GetFName():ToString(), kind, p:GetOffset_Internal(),
                st and (' <' .. st:GetFName():ToString() .. '>') or ''))
        end)
    end
end
for _, lib in ipairs({ 'FuelContainerComponent', 'FuelContainerStats', 'VehicleModuleDurabilityComponent', 'VehicleModuleComponent',
    'VehicleLoadoutComponent', 'VehicleComponent' }) do
    local cls = StaticFindObject(SCRIPT .. lib .. '_BlueprintAcessLibrary')
    print('== library ' .. lib .. '_BlueprintAcessLibrary: ' .. ((cls and cls:IsValid()) and 'found' or 'NOT found'))
    if cls and cls:IsValid() then
        cls:ForEachFunction(function(f)
            print('   fn ' .. f:GetFName():ToString() .. ' params ' .. tostring(N.size(f, 'params')) .. 'B')
            f:ForEachProperty(function(p)
                local kind, st = N.kind(p)
                print(string.format('      %-30s %-20s @%d%s', p:GetFName():ToString(), kind, p:GetOffset_Internal(),
                    st and (' <' .. st:GetFName():ToString() .. ' ' .. tostring(N.size(st, 'struct')) .. 'B>') or ''))
            end)
        end)
    end
end
print('== vehicles loaded')
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if v:IsValid() then
        local l = v:K2_GetActorLocation()
        local seated = v:GetSeatedCharacters()
        print(string.format('   %-48s id %s  (%.0f, %.0f, %.0f)  seated %d  wrecked %s', v:GetClass():GetFName():ToString(),
            tostring(v.EntityId.m_Id), l.X, l.Y, l.Z, seated and #seated or -1, tostring(v:IsWrecked())))
    end
end
return 'done'
