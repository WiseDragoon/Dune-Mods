-- Research (DevBridge, reads only), 2026-12-06: the game's state and where the search-field widgets live.
--   tools/bridge.sh StorageSorter/research/search_state.lua
local pc = FindFirstOf('PlayerController')
print('controller', valid(pc) and fname(pc:GetClass()) or 'none')
-- instances of the native search/text widgets (a Blueprint subclass shows by its class name)
for _, cn in ipairs({ 'TextInputSearchBarWidget', 'SearchWidget', 'TextInputFieldWidget', 'SearchableComboBoxString' }) do
    local list = FindAllOf(cn) or {}
    local seen = {}
    for _, w in ipairs(list) do
        if valid(w) then
            local k = fname(w:GetClass())
            seen[k] = (seen[k] or 0) + 1
        end
    end
    local parts = {}
    for k, n in pairs(seen) do parts[#parts + 1] = k .. ' x' .. n end
    table.sort(parts)
    print(string.format('%-26s instances: %d  %s', cn, #list, table.concat(parts, ', ')))
end
-- loaded W_ widget classes of interest, with their asset paths
local want = { 'W_PlaceableWindowMenu_C', 'W_LootContainerWindow_C', 'W_PlaceableGeneralSettings_C', 'W_FabricatorPanel_C',
    'W_FabricatorMenu_C', 'W_TextInputField_C', 'W_TextBox_C', 'W_ItemCraftingRecipes_C', 'W_PlaceableTabView_C' }
local isWant = {}
for _, n in ipairs(want) do isWant[n] = true end
local wcount = 0
for _, c in ipairs(FindObjects(0, 'WidgetBlueprintGeneratedClass', nil, 0, 0, true) or {}) do
    if valid(c) then
        local n = fname(c)
        if n:sub(1, 2) == 'W_' then wcount = wcount + 1 end
        if isWant[n] then print('loaded', full(c)) isWant[n] = nil end
    end
end
for n in pairs(isWant) do print('NOT loaded', n) end
print('loaded W_ classes', wcount)
