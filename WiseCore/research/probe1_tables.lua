-- WiseCore research step 1 (CORE-PLAN.md): are the game's CDT_* tables CompositeDataTables, and what are their
-- parent tables? Read-only. Run with tools/bridge.sh WiseCore/research/probe1_tables.lua (DevBridge).
local function cls(o) local c = valid(o) and o:GetClass() return valid(c) and c:GetFName():ToString() or '?' end

local comps = FindAllOf('CompositeDataTable') or {}
print('CompositeDataTable objects: ' .. #comps)
for _, t in ipairs(comps) do
    if valid(t) then
        local name = full(t)
        if name:find('CDT_Placeable', 1, true) or name:find('CDT_Build', 1, true) or name:find('Buildable', 1, true)
            or name:find('CDT_InputContexts', 1, true) then
            print('  ' .. name)
            local ok, parents = pcall(function() return t.ParentTables end)
            if ok and parents then
                local n = 0
                parents:ForEach(function(i, e)
                    n = n + 1
                    local p = e:get()
                    print(string.format('    parent %d: %s (%s)', i, valid(p) and full(p) or 'null', cls(p)))
                end)
                print('    parents: ' .. n)
            else
                print('    ParentTables unreadable: ' .. tostring(parents))
            end
        end
    end
end

-- the table the building subsystem uses for placeables
for _, s in ipairs(FindAllOf('BuildingSubsystem') or {}) do
    if valid(s) then
        local ok, t = pcall(function() return s.m_PlaceableDataTable end)
        print('BuildingSubsystem ' .. full(s) .. ' m_PlaceableDataTable = ' .. ((ok and valid(t)) and (full(t) .. ' [' .. cls(t) .. ']') or tostring(t)))
    end
end

-- the composite table class's own reflected members
print(props('/Script/Engine.CompositeDataTable'))
print(funcs('/Script/Engine.CompositeDataTable'))
print(funcs('/Script/Engine.DataTable'))
