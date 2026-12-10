-- Research (DevBridge, valid-guarded; WRITES ONLY the open Recycler window's list view when REMOVE is set), 2026-12-10, for the item
-- "Favorite" feature: what the Recycle buttons would act on after a listed item is taken off the list. Reads the window's selected item
-- (m_LastSelectedItemData of the list widget, BP_GetSelectedItem of the real list); with REMOVE = a name, takes that entry off first.
-- The user must NOT press Recycle while this runs.   tools/bridge.sh StorageSorter/research/recycler_selection.lua
local REMOVE = 'Compact Compactor'
local function ok(o) if o == nil then return false end local s, v = pcall(function() return o:IsValid() end) return s and v == true end
local function nameOf(d) local n = '?' pcall(function() n = d.m_ItemStaticData.Name:ToString() end) return n end
local w
for _, c in ipairs(FindAllOf('W_RecyclerMenu_C') or {}) do if ok(c) and c:IsVisible() then w = c end end
if not w then return 'no visible W_RecyclerMenu_C' end
local list = w.m_ItemList
local wrapper = ok(list) and list.m_ItemList
local inner = ok(wrapper) and wrapper.m_ListView
if not ok(inner) then return 'no inner list' end
local function report(label)
    local last = list.m_LastSelectedItemData
    local sel = inner:BP_GetSelectedItem()
    print(label, 'items', inner:GetNumItems(), 'm_LastSelectedItemData', ok(last) and nameOf(last) or tostring(last),
        'BP_GetSelectedItem', ok(sel) and nameOf(sel) or tostring(sel))
end
report('now')
if REMOVE then
    for _, d0 in ipairs(inner:GetListItems()) do
        local s, d = pcall(function() return d0:get() end)
        if s and ok(d) and nameOf(d):find(REMOVE, 1, true) then inner:RemoveItem(d) print('removed', nameOf(d)) end
    end
    report('after removal')
end
