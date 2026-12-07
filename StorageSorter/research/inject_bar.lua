-- Research (DevBridge, WRITES to the live window), 2026-12-06: adds the game's own search box (W_TextInputSearchBar_C) to
-- the row above the container's grid of the OPEN storage window (W_PlaceableCircuitInventory_C > "CircuitBoxright").
-- Gone when the window closes. Keeps the box's path in S.barPath.
--   tools/bridge.sh StorageSorter/research/inject_bar.lua
local T = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/research/lib_tree.lua')(valid, fname, full)
local inv = FindFirstOf('W_PlaceableCircuitInventory_C')
if not valid(inv) then return 'no storage window open' end
local row = T.find(inv, 'CircuitBoxright')
if not valid(row) then return 'the row was not found' end
-- already added to this window?
for i = 0, row:GetChildrenCount() - 1 do
    local c = row:GetChildAt(i)
    if valid(c) and fname(c:GetClass()) == 'W_TextInputSearchBar_C' then return 'already there: ' .. full(c) end
end
local cls = LoadAsset('/Game/Dune/GUI/Widgets/Components/W_TextInputSearchBar.W_TextInputSearchBar_C')
local lib = StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary')
local pc = FindFirstOf('PlayerController')
if not (valid(cls) and valid(lib) and valid(pc)) then return 'missing class, library or controller' end
local bar = lib:Create(pc, cls, pc)
if not valid(bar) then return 'Create gave nothing' end
bar:SetInputFieldHintText(FText('Search items'))
bar:SetInputFieldText(FText(''))
local slot = row:AddChildToHorizontalBox(bar)
print('slot', valid(slot) and full(slot):sub(-60) or tostring(slot))
if valid(slot) then
    pcall(function() slot:SetSize({ Value = 1.0, SizeRule = 1 }) end)      -- fill what the icon leaves
    pcall(function() slot:SetHorizontalAlignment(0) end)                  -- fill
    pcall(function() slot:SetVerticalAlignment(2) end)                    -- centre
end
-- the two combo boxes are hidden but still take their room: collapse them
for i = 0, row:GetChildrenCount() - 1 do
    local c = row:GetChildAt(i)
    if valid(c) and fname(c:GetClass()) == 'W_ComboBoxString_C' then pcall(function() c:SetVisibility(1) end) end
end
S.barPath = full(bar):gsub('^%S+ ', '')
local ds
pcall(function() ds = bar:GetDesiredSize() end)
print('added; desired size', ds and string.format('%.0fx%.0f', ds.X, ds.Y) or '?')
print('row children now', row:GetChildrenCount())
return S.barPath
