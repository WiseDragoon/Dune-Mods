-- Research probe (DevBridge, reflection only), 2026-12-08: which class owns the vehicle fuel values (m_CachedCurrentFuel...).
local names = {}
for line in io.lines('Z:/tmp/claude-1000/s/241320453777/scratchpad/cls_names.txt') do names[#names + 1] = line end
local want = { m_CachedCurrentFuel = true, m_CachedMaxFuel = true, m_CachedCurrentFuelPercentage = true, m_CachedFuelUsage = true, OnFuelChanged = true, m_FuelAmount = true, m_TotalFuelAmount = true }
local hits = {}
for _, n in ipairs(names) do
    local c = StaticFindObject('/Script/DuneSandbox.' .. n)
    if c and c:IsValid() then
        c:ForEachProperty(function(p)
            local pn = p:GetFName():ToString()
            if want[pn] then hits[#hits + 1] = n .. '.' .. pn .. ' ' .. p:GetClass():GetFName():ToString() .. ' @' .. p:GetOffset_Internal() end
        end)
    end
end
print(#names .. ' classes tried; hits:\n' .. table.concat(hits, '\n'))
return 'done'
