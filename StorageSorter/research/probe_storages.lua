-- Research probe, step 0 (DevBridge): the storage containers within 60 m of the player, nearest first, with their
-- class, row, custom name, inventory and inventory entity id. Reads only.
--   tools/bridge.sh StorageSorter/research/probe_storages.lua
-- Leaves S.storages = { { name, row, class, inv (path), dist } } for the next steps.
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
local pawn = FindFirstOf('DunePlayerController').Pawn
local p = pawn:K2_GetActorLocation()
local seen, list = {}, {}
for _, cls in ipairs({ 'BP_ItemContainerBase_C', 'BP_StorageContainer_C', 'BP_MediumStorageContainer_C', 'BP_SpiceSiloContainer_C' }) do
    for _, a in ipairs(FindAllOf(cls) or {}) do
        local at = a:GetAddress()
        if not seen[at] then
            seen[at] = true
            local holo = false
            pcall(function() holo = a.m_bIsHologram end)
            local l = a:K2_GetActorLocation()
            local d = math.sqrt((l.X - p.X) ^ 2 + (l.Y - p.Y) ^ 2 + (l.Z - p.Z) ^ 2) / 100
            if not holo and d < 60 then
                local e = { dist = d, row = '?', name = '?', class = a:GetClass():GetFName():ToString() }
                pcall(function() e.row = a.m_BuildingType.Name:ToString() end)
                pcall(function() e.name = a.m_PlaceableDisplayCustomName:ToString() end)
                local inv
                pcall(function() local c = a.m_ContainerInventoryComponent if valid(c) then inv = c.m_Inventory end end)
                if valid(inv) then
                    e.inv = inv:GetFullName():match('^%S+ (.+)$')
                    e.slots, e.volume = inv.m_InitialMaxItemCount, inv.m_MaxItemVolume
                    local id = N.available() and N.read(inv:GetAddress() + 56, 8)
                    e.id = id and N.hex(id) or 'unreadable'
                end
                list[#list + 1] = e
            end
        end
    end
end
table.sort(list, function(x, y) return x.dist < y.dist end)
S.storages = list
for i, e in ipairs(list) do
    print(string.format('%2d  %5.1f m  %-28s %-34s name %-26s slots %s vol %s  id %s', i, e.dist, e.class, e.row,
        '"' .. e.name .. '"', tostring(e.slots), tostring(e.volume), tostring(e.id)))
    print('      ' .. tostring(e.inv))
end
return #list .. ' storage(s) within 60 m'
