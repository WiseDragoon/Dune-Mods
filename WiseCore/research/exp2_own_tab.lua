-- WiseCore experiment 2 (DevBridge, WiseCore 0.0.1): a build-menu tab of our own.
-- Adds a tab row "WiseCore" to DT_BuildableUiCategory (a copy of the Placeables tab, renamed, sections cut down to
-- Storage), then WC_ATM (experiment 1's clone of the Small Storage Container) with m_BuildableFaction = WiseCore, so
-- it shows in our tab instead of Placeables. Tabs live only in memory: nothing about them is saved.
local CATS = '/Game/Dune/Systems/Building/Data/DT_BuildableUiCategory.DT_BuildableUiCategory'
local PLACEABLES = '/Game/Dune/Systems/Building/Data/CDT_PlaceableData.CDT_PlaceableData'
local DONOR = '/Game/Dune/Systems/Building/Data/PlaceableData/DT_PlaceableData_Decoration.DT_PlaceableData_Decoration'
local SETS = '/Game/Dune/Systems/Building/Data/DT_BuildableUnlockableSetsData.DT_BuildableUnlockableSetsData'
local TAB, TAB_TITLE, TAB_SOURCE = 'WiseCore', 'WiseCore', 'Placeables'

local function addRow(table, source, name)
    local key = FName(name, EFindName.FNAME_Add):GetComparisonIndex()
    if WC_FindRow(table:GetAddress(), key, 0) then return 'already there' end
    local src = WC_FindRow(table:GetAddress(), FName(source):GetComparisonIndex(), 0)
    if not src then return 'source ' .. source .. ' not found' end
    local ok, why = WC_AddRow(table:GetAddress(), key, 0, src, StaticFindObject(DONOR):GetAddress())
    return ok and 'added' or ('refused: ' .. tostring(why))
end

-- the tab
local cats = StaticFindObject(CATS)
print('tab ' .. TAB .. ': ' .. addRow(cats, TAB_SOURCE, TAB))
local tab = cats:FindRow(TAB)
pcall(function() tab.m_DisplayName = FText(TAB_TITLE) end)
local emptied = pcall(function() tab.m_Subcategories:Empty() end)
if emptied then tab.m_Subcategories[1] = { Name = FName('Storage') } end
local subs = {}
tab.m_Subcategories:ForEach(function(i, e) subs[#subs + 1] = e:get().Name:ToString() end)
print(string.format('tab row: "%s", sections %s (emptied first: %s)', tab.m_DisplayName:ToString(), table.concat(subs, ','), tostring(emptied)))

-- the piece, in our tab
local placeables = StaticFindObject(PLACEABLES)
print('WC_ATM: ' .. addRow(placeables, 'SpiceSilo_Placeable', 'WC_ATM'))
local row = placeables:FindRow('WC_ATM')
pcall(function() row.m_DisplayName = FText('WC ATM (test)') end)
row.m_BuildableFaction.Name = FName(TAB)
print(string.format('WC_ATM: "%s", tab %s, group %s', row.m_DisplayName:ToString(), row.m_BuildableFaction.Name:ToString(),
    row.m_BuildableGroupType.Name:ToString()))

-- unlocked with the basic container patent (as in experiment 1)
local set = StaticFindObject(SETS):FindRow('BasicContainer_Patent').m_Buildables
local listed = false
set:ForEach(function(e) if e:get().Name:ToString() == 'WC_ATM' then listed = true end end)
if not listed then set:Add({ Name = FName('WC_ATM') }) end
print('unlocked: ' .. tostring(listed or 'added now'))
