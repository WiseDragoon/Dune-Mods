-- Research probe (DevBridge, reads only), 2026-12-08: the vehicle's stat replicator and interaction component.
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
local SCRIPT = '/Script/DuneSandbox.'
local seen = {}
local function dump(st, indent, depth)
    st:ForEachProperty(function(p)
        local kind, sub = N.kind(p)
        local extra = ''
        if kind == 'ArrayProperty' or kind == 'MapProperty' then
            local ok, inner = pcall(function() return p:GetInner() end)
            if ok and inner then local ik, isub = N.kind(inner) extra = ' of ' .. ik .. (isub and (' <' .. isub:GetFName():ToString() .. '>') or '') end
        end
        print(string.format('%s%-36s %-16s @%d%s', indent, p:GetFName():ToString(), kind, p:GetOffset_Internal(),
            sub and (' <' .. sub:GetFName():ToString() .. ' ' .. tostring(N.size(sub, 'struct')) .. 'B>') or extra))
        if sub and depth < 2 and not seen[sub:GetFName():ToString()] then seen[sub:GetFName():ToString()] = true dump(sub, indent .. '      ', depth + 1) end
    end)
end
local vc = StaticFindObject(SCRIPT .. 'DuneVehicle')
vc:ForEachProperty(function(p)
    if p:GetFName():ToString() == 'm_StatReplicator' then
        local _, st = N.kind(p)
        print('== m_StatReplicator <' .. st:GetFName():ToString() .. ' ' .. N.size(st, 'struct') .. 'B>')
        dump(st, '   ', 0)
    end
end)
for _, cn in ipairs({ 'InteractableVehicleComponent', 'VehiclePersistenceComponent' }) do
    local c = StaticFindObject(SCRIPT .. cn)
    print('== ' .. cn .. ' super ' .. c:GetSuperStruct():GetFName():ToString())
    c:ForEachProperty(function(p) print(string.format('   %-40s %-18s @%d', p:GetFName():ToString(), p:GetClass():GetFName():ToString(), p:GetOffset_Internal())) end)
    c:ForEachFunction(function(f) print('   fn ' .. f:GetFName():ToString()) end)
end
return 'done'
