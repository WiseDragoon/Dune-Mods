-- Research probe (DevBridge, reads only): FuelPoweredPlaceable / DeathstillPlaceable Blueprint classes, each CDO's
-- m_SupportedFuelTypes, and the placeable rows whose name mentions generators, turbines, windtraps or deathstills.
local fp = StaticFindObject('/Script/DuneSandbox.FuelPoweredPlaceable')
local ds = StaticFindObject('/Script/DuneSandbox.DeathstillPlaceable')
for _, c in ipairs(FindObjects(0, 'BlueprintGeneratedClass', nil, 0, 0, true) or {}) do
    local okf, isF = pcall(function() return c:IsChildOf(fp) end)
    local okd, isD = pcall(function() return c:IsChildOf(ds) end)
    if (okf and isF) or (okd and isD) then
        local cdo = c:GetCDO()
        local types = {}
        pcall(function() cdo.m_SupportedFuelTypes:ForEach(function(_, v)
            local x = v:get()
            local s = tostring(x)
            pcall(function() s = x.Name:ToString() end)
            pcall(function() s = x:ToString() end)
            types[#types + 1] = s
        end) end)
        print(string.format('%-60s %s  fuel {%s}', c:GetFullName(), isD and 'DEATHSTILL' or 'fuel', table.concat(types, ', ')))
    end
end
for _, dt in ipairs(FindAllOf('DataTable') or {}) do
    local n = dt:GetFName():ToString()
    if n:find('PlaceableData') then
        print('table ' .. dt:GetFullName())
        pcall(function() dt:ForEachRow(function(row, r)
            local l = tostring(row):lower()
            if l:find('generator') or l:find('turbine') or l:find('windtrap') or l:find('deathstill') or l:find('dewcollect') then
                local nm = '' pcall(function() nm = r.m_Name:ToString() end)
                print('   row ' .. tostring(row) .. '  ' .. nm)
            end
        end) end)
    end
end
return 'ok'
