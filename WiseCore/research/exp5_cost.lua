-- WiseCore experiment 5 (DevBridge, after experiment 2): a build group of our own with its own cost.
-- Clones the Small Storage Container's group (SpiceSilo) as WC_ATM_Group, puts WC_ATM in it, lists the group in the
-- Storage section, and sets Tier0's placement cost to 20 Aluminum Ingots + 10 Iron Ingots. Reports whether the cost
-- map edit reached the row (UE4SS may hand out copies for values nested in a map).
local GROUPS = '/Game/Dune/Systems/Building/Data/CDT_BuildableGroupData.CDT_BuildableGroupData'
local PLACEABLES = '/Game/Dune/Systems/Building/Data/CDT_PlaceableData.CDT_PlaceableData'
local SECTIONS = '/Game/Dune/Systems/Building/Data/DT_DuneBuildableUiSubcategory.DT_DuneBuildableUiSubcategory'
local DONOR = '/Game/Dune/Systems/Building/Data/PlaceableData/DT_PlaceableData_Decoration.DT_PlaceableData_Decoration'
local GROUP, SOURCE_GROUP = 'WC_ATM_Group', 'SpiceSilo'
local COST = { AluminiumBar = 20, IronBar = 10 }

local function costs(row)
    local out = {}
    row.m_BuildableTierData:ForEach(function(k, v)
        local tier = k:get().Name:ToString()
        local items = {}
        v:get().m_PlacementCosts:ForEach(function(ik, iv) items[#items + 1] = ik:get().Name:ToString() .. '=' .. tostring(iv:get()) end)
        out[#out + 1] = tier .. ': ' .. table.concat(items, ', ')
    end)
    return table.concat(out, ' | ')
end

local groups = StaticFindObject(GROUPS)
local key = FName(GROUP, EFindName.FNAME_Add):GetComparisonIndex()
if not WC_FindRow(groups:GetAddress(), key, 0) then
    local src = WC_FindRow(groups:GetAddress(), FName(SOURCE_GROUP):GetComparisonIndex(), 0)
    print('clone group: ', WC_AddRow(groups:GetAddress(), key, 0, src, StaticFindObject(DONOR):GetAddress()))
end
local g = groups:FindRow(GROUP)
print('before: ' .. costs(g))

-- way 1: through the value ForEach hands out
local done = false
g.m_BuildableTierData:ForEach(function(k, v)
    if k:get().Name:ToString() == 'Tier0' then
        local map = v:get().m_PlacementCosts
        map:Empty()
        for item, n in pairs(COST) do map:Add({ Name = FName(item) }, n) end
        done = true
    end
end)
print('edited through ForEach: ' .. tostring(done))
print('after (read again from the table): ' .. costs(groups:FindRow(GROUP)))
print('source group untouched: ' .. costs(groups:FindRow(SOURCE_GROUP)))

-- the piece in its own group, the group in the Storage section
local p = StaticFindObject(PLACEABLES):FindRow('WC_ATM')
p.m_BuildableGroupType.Name = FName(GROUP)
local storage = StaticFindObject(SECTIONS):FindRow('Storage').m_Buildables
local listed = false
storage:ForEach(function(i, e) if e:get().Name:ToString() == GROUP then listed = true end end)
if not listed then storage[#storage + 1] = { Name = FName(GROUP) } end
local n = 0
storage:ForEach(function(i, e) n = n + 1 if e:get().Name:ToString() == GROUP then listed = i end end)
print(string.format('WC_ATM group %s; Storage section lists it at %s of %d', p.m_BuildableGroupType.Name:ToString(), tostring(listed), n))
