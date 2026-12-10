-- Research (DevBridge, READS ONLY, every object is checked valid before any method call), 2026-12-10, for the item "Favorite" feature:
-- the open Recycler window: its list, the item data behind each entry, the inventories it considers.
--   tools/bridge.sh StorageSorter/research/read_recycler_window.lua      (with the Recycler window OPEN)
local function ok(o) if o == nil then return false end local s, v = pcall(function() return o:IsValid() end) return s and v == true end
local function cn(o) local s, v = pcall(function() return o:GetClass():GetFName():ToString() end) return s and v or '?' end
local function try(f) local s, v = pcall(f) if s then return v end return 'ERR ' .. tostring(v) end
local w = FindFirstOf('W_RecyclerMenu_C')
if not ok(w) then return 'no valid W_RecyclerMenu_C (is the window open?)' end
print('window', cn(w), try(function() return w:GetFullName() end))
print('visible', try(function() return w:IsVisible() end), 'vis', try(function() return w:GetVisibility() end))
local list = try(function() return w.m_ItemList end)
print('m_ItemList', ok(list) and (cn(list) .. ' ' .. try(function() return list:GetFullName() end)) or tostring(list))
if ok(list) then
    local lv = try(function() return list.m_ItemList end)
    print('list.m_ItemList (inner)', ok(lv) and (cn(lv) .. ' ' .. try(function() return lv:GetFullName() end)) or tostring(lv))
    print('m_ListContext', try(function() return list.m_ListContext end))
    local inv = try(function() return list.m_InventoriesToConsider end)
    print('m_InventoriesToConsider', type(inv), try(function() return #inv end))
    if type(inv) ~= 'string' then
        pcall(function() inv:ForEach(function(i, e) local v = e:get() print('  inv', i, ok(v) and v:GetFullName() or tostring(v)) end) end)
    end
    if ok(lv) then
        print('num items', try(function() return lv:GetNumItems() end))
        local items = try(function() return lv:GetListItems() end)
        print('GetListItems', type(items))
        if type(items) ~= 'string' then
            local n = 0
            pcall(function()
                items:ForEach(function(i, e)
                    n = n + 1
                    if n > 6 then return end
                    local v = e:get()
                    print('  item', i, ok(v) and (cn(v) .. ' ' .. v:GetFullName()) or tostring(v))
                end)
            end)
        end
    end
end
local entries = FindAllOf('W_RecyclerListEntry_C') or {}
print('entry widgets', #entries)
for i, e in ipairs(entries) do
    if i > 4 then break end
    if ok(e) then
        local d = try(function() return e.m_ItemData end)
        print('  entry', i, try(function() return e.m_NameText:GetText():ToString() end), 'data', ok(d) and (cn(d) .. ' ' .. try(function() return d:GetFullName() end)) or tostring(d))
        if ok(d) then
            local props = {}
            pcall(function() d:GetClass():ForEachProperty(function(p) props[#props + 1] = p:GetFName():ToString() .. ':' .. p:GetClass():GetFName():ToString() end) end)
            print('    data props', table.concat(props, ', '))
        end
    end
end
