-- Research probe (DevBridge, reads only): the base pieces whose row looks like a generator, wind turbine, windtrap or
-- deathstill, with their class and every inventory component (slots, volume, path).
--   tools/bridge.sh StorageSorter/research/probe_power.lua
local pc = FindFirstOf('DunePlayerController')
local p = pc.Pawn:K2_GetActorLocation()
local rows = {}
for _, a in ipairs(FindAllOf('DunePlaceableBase') or {}) do
    if a:IsValid() then
        local ok, row = pcall(function() return a.m_BuildingType.Name:ToString() end)
        local holo = false pcall(function() holo = a.m_bIsHologram end)
        local ent = 0 pcall(function() ent = a.EntityId.m_Id end)
        if ok and row and not holo and ent ~= 0 then
            local r = row:lower()
            if r:find('generator') or r:find('wind') or r:find('trap') or r:find('deathstill') or r:find('turbine')
                or r:find('dew') or r:find('still') or r:find('power') or r:find('fuel') then
                local l = a:K2_GetActorLocation()
                local d = math.sqrt((l.X - p.X) ^ 2 + (l.Y - p.Y) ^ 2) / 100
                rows[#rows + 1] = { row = row, d = d, a = a }
            end
        end
    end
end
table.sort(rows, function(x, y) return x.d < y.d end)
local seenRow = {}
for _, e in ipairs(rows) do
    local a = e.a
    print(string.format('%-45s %6.1f m  %s', e.row, e.d, a:GetClass():GetFName():ToString()))
    if not seenRow[e.row] then
        seenRow[e.row] = true
        -- every component that has an m_Inventory
        for _, n in ipairs({ 'm_ContainerInventoryComponent', 'm_OutcomeInventoryComponent', 'm_FuelInventoryComponent',
            'm_InputInventoryComponent', 'm_FilterInventoryComponent', 'm_InventoryComponent' }) do
            local ok, c = pcall(function() return a[n] end)
            if ok and c and c:IsValid() then
                local inv = c.m_Inventory
                if inv and inv:IsValid() then
                    print(string.format('    %-32s slots %s vol %s  %s', n, tostring(inv.m_InitialMaxItemCount),
                        tostring(inv.m_MaxItemVolume), inv:GetFullName()))
                else print('    ' .. n .. ' (no inventory)') end
            end
        end
    end
end
return #rows .. ' pieces'
