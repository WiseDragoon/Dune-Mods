-- Research probe (DevBridge, reads only), 2026-12-08: where a vehicle keeps its fuel: the sandbike's class chain and its
-- components, members named like fuel / cached / state.
local v
for _, x in ipairs(FindAllOf('DuneVehicle') or {}) do
    if x:IsValid() and x:GetClass():GetFName():ToString():find('Sandbike') then v = x break end
end
local c = v:GetClass()
local chain = {}
while c and c:IsValid() do
    local n = c:GetFName():ToString()
    chain[#chain + 1] = n
    c:ForEachProperty(function(p)
        local pn = p:GetFName():ToString():lower()
        if pn:find('fuel') or pn:find('cached') or pn:find('stat') then
            print(string.format('   %s.%s %s @%d', n, p:GetFName():ToString(), p:GetClass():GetFName():ToString(), p:GetOffset_Internal()))
        end
    end)
    c:ForEachFunction(function(f)
        local fn = f:GetFName():ToString():lower()
        if fn:find('fuel') then print('   fn ' .. n .. ':' .. f:GetFName():ToString()) end
    end)
    if n == 'Actor' then break end
    c = c:GetSuperStruct()
end
print('chain: ' .. table.concat(chain, ' < '))
local comps = v:K2_GetComponentsByClass(StaticFindObject('/Script/Engine.ActorComponent'))
local seen = {}
for i = 1, #comps do
    local ok, name = pcall(function() local o = comps[i]:get() return o:GetClass():GetFName():ToString() .. ' ' .. o:GetFName():ToString() end)
    if ok then seen[#seen + 1] = name end
end
print(#seen .. ' components: ' .. table.concat(seen, ' | '))
return 'done'
