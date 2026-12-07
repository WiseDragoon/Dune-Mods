-- Research probe (DevBridge, reads only): classes about corpses/deathstills/fuel; placeable rows for generators,
-- turbines, windtraps, deathstills; item templates for the fuels and filters.
local out = {}
for _, c in ipairs(FindObjects(0, 'Class', nil, 0, 0, true) or {}) do
    local n = c:GetFName():ToString()
    local l = n:lower()
    if (l:find('corpse') or l:find('deathstill') or l:find('fuelpowered') or l:find('refuel') or l:find('addfuel') or l:find('fuel'))
        and not l:find('^default__') then out[#out + 1] = c:GetFullName() end
end
table.sort(out)
for _, s in ipairs(out) do print(s) end
return #out
