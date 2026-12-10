-- Research (DevBridge, WRITES ONLY the open Recycler window's list view; no item is touched), 2026-12-10, for the item "Favorite" feature:
-- does ListView:RemoveItem take an item out of the Recycler list (data and entry widget)? Removes the entry named NAME; closing and
-- reopening the window lists it again.   tools/bridge.sh StorageSorter/research/recycler_remove_one.lua
local NAME = 'The Last Joint'
local function ok(o) if o == nil then return false end local s, v = pcall(function() return o:IsValid() end) return s and v == true end
local w = FindFirstOf('W_RecyclerMenu_C')
if not (ok(w) and w:IsVisible()) then return 'no open W_RecyclerMenu_C' end
local list = w.m_ItemList
if not ok(list) then return 'no list' end
local lv = list.m_ItemList
if not ok(lv) then return 'no list view' end
print('before', lv:GetNumItems(), #(FindAllOf('W_RecyclerListEntry_C') or {}))
local target
for _, d0 in ipairs(lv:GetListItems()) do
    local s, d = pcall(function() return d0:get() end)
    if s and ok(d) then
        local name = ''
        pcall(function() name = d.m_ItemStaticData.Name:ToString() end)
        if name:find(NAME, 1, true) then target = d end
    end
end
if not target then return 'no entry named ' .. NAME end
local inner = lv.m_ListView
if not ok(inner) then return "no inner list view" end
inner:RemoveItem(target)
print("after", lv:GetNumItems(), inner:GetNumItems(), #(FindAllOf("W_RecyclerListEntry_C") or {}))
return 'removed ' .. NAME
