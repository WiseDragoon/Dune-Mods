-- WiseCore experiment 1 (DevBridge, WiseCore 0.0.1 installed): a placeable row of our own on a game class.
-- Clones the Small Storage Container's row (SpiceSilo_Placeable, class BP_SpiceSiloContainer_C) into CDT_PlaceableData
-- as WC_ATM with the engine's AddRow, renames it, and adds it to the basic container unlock set. Nothing else changes:
-- same class, same build group (so the same section and cost as the Small Storage Container).
-- What to look for afterwards: does "WC ATM (test)" show in the build menu, can it be placed, what does the save
-- write (actors.class, placeables.building_type), and does it come back after a reload.
-- Run again: it reports what is already there and adds nothing twice.
local PLACEABLES = '/Game/Dune/Systems/Building/Data/CDT_PlaceableData.CDT_PlaceableData'
local DONOR = '/Game/Dune/Systems/Building/Data/PlaceableData/DT_PlaceableData_Decoration.DT_PlaceableData_Decoration'
local SETS = '/Game/Dune/Systems/Building/Data/DT_BuildableUnlockableSetsData.DT_BuildableUnlockableSetsData'
local SOURCE, NAME, TITLE, SET = 'SpiceSilo_Placeable', 'WC_ATM', 'WC ATM (test)', 'BasicContainer_Patent'

assert(type(WC_Version) == 'function', 'WiseCore native core not loaded')
local cdt, donor = StaticFindObject(PLACEABLES), StaticFindObject(DONOR)
assert(valid(cdt) and valid(donor), 'tables not found')
print('core API ' .. WC_Version() .. '; rows before: ' .. tostring(WC_RowCount(cdt:GetAddress())))

local src = WC_FindRow(cdt:GetAddress(), FName(SOURCE):GetComparisonIndex(), 0)
print(string.format('source row %s at %s', SOURCE, src and string.format('%x', src) or 'NOT FOUND'))
local name = FName(NAME, EFindName.FNAME_Add)
local have = WC_FindRow(cdt:GetAddress(), name:GetComparisonIndex(), 0)
if have then
    print(NAME .. ' already there')
elseif src then
    local ok, why = WC_AddRow(cdt:GetAddress(), name:GetComparisonIndex(), 0, src, donor:GetAddress())
    print('WC_AddRow: ' .. tostring(ok) .. (why and (' (' .. why .. ')') or ''))
end
print('rows after: ' .. tostring(WC_RowCount(cdt:GetAddress())))

-- the copy, as the game reads it
local row = cdt:FindRow(NAME)
if row then
    local ksl = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
    pcall(function() row.m_DisplayName = FText(TITLE) end)
    print(string.format('%s: "%s", class %s, group %s, shown %s', NAME, row.m_DisplayName:ToString(),
        ksl:Conv_SoftClassReferenceToString(row.m_Placeable):ToString(), row.m_BuildableGroupType.Name:ToString(),
        tostring(row.m_bShowInList)))
    local orig = cdt:FindRow(SOURCE)
    print(string.format('source still: "%s", group %s', orig.m_DisplayName:ToString(), orig.m_BuildableGroupType.Name:ToString()))
end

-- unlocked with the basic container patent
local set = StaticFindObject(SETS):FindRow(SET).m_Buildables
local listed = false
set:ForEach(function(e) if e:get().Name:ToString() == NAME then listed = true end end)
if not listed then
    local ok, err = pcall(function() set:Add({ Name = FName(NAME) }) end)
    print('added to ' .. SET .. ': ' .. tostring(ok) .. (ok and '' or (' ' .. tostring(err))))
    set:ForEach(function(e) if e:get().Name:ToString() == NAME then listed = true end end)
end
print('listed in ' .. SET .. ': ' .. tostring(listed))
