-- Research probe (DevBridge, reflection only), 2026-12-08: the live module entry struct (to find a per-module entity id for the
-- augmented capacity), AugmentedItemStats, the VehicleModuleComponent accessor, and the fuel cheat's parameters.
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
local out = {}
local function dumpStruct(st, prefix, depth)
    st:ForEachProperty(function(q)
        local k, s2 = N.kind(q)
        out[#out + 1] = string.format('%s%-32s %-16s @%d%s', prefix, q:GetFName():ToString(), k, q:GetOffset_Internal(), s2 and (' <' .. s2:GetFName():ToString() .. '>') or '')
        if s2 and depth < 1 and k == 'StructProperty' then dumpStruct(s2, prefix .. '    ', depth + 1) end
    end)
end
ForEachUObject(function(o)
    local ok, isS = pcall(function() return o:IsA('/Script/CoreUObject.ScriptStruct') end)
    if ok and isS then
        local has = false
        pcall(function() o:ForEachProperty(function(q) if q:GetFName():ToString() == 'ModuleRowIdx' then has = true end end) end)
        if has then
            out[#out + 1] = '== struct with ModuleRowIdx: ' .. o:GetFName():ToString() .. ' ' .. N.size(o, 'struct') .. 'B'
            dumpStruct(o, '   ', 0)
        end
    end
end)
out[#out + 1] = '== AugmentedItemStats'
dumpStruct(StaticFindObject('/Script/DuneSandbox.AugmentedItemStats'), '   ', 0)
local f = StaticFindObject('/Script/DuneSandbox.DuneCheatManager:SetVehicleFuelPercentage')
local ps = {}
f:ForEachProperty(function(p) local k = N.kind(p) ps[#ps + 1] = p:GetFName():ToString() .. ':' .. k end)
out[#out + 1] = 'SetVehicleFuelPercentage(' .. table.concat(ps, ', ') .. ')'
for _, fnn in ipairs({ 'FglGetVehicleModuleComponent', 'FglHasVehicleModuleComponent' }) do
    local g = StaticFindObject('/Script/DuneSandbox.VehicleModuleComponent_BlueprintAcessLibrary:' .. fnn)
    out[#out + 1] = fnn .. ': ' .. tostring(g and g:IsValid())
end
return table.concat(out, '\n')
