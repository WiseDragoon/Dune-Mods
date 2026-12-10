-- Research (DevBridge, READS ONLY, valid-guarded), 2026-12-10, for the item "Favorite" feature: the open vending machine (NPC vendor)
-- window: its tabs, its list, the item data behind each entry.   tools/bridge.sh StorageSorter/research/read_vendor_window.lua
local function ok(o) if o == nil then return false end local s, v = pcall(function() return o:IsValid() end) return s and v == true end
local function cn(o) local s, v = pcall(function() return o:GetClass():GetFName():ToString() end) return s and v or '?' end
local function try(f) local s, v = pcall(f) if s then return v end return 'ERR ' .. tostring(v) end
local w
for _, c in ipairs(FindAllOf('W_VendingMachineWindow_C') or {}) do if ok(c) and c:IsVisible() then w = c end end
if not w then return 'no visible W_VendingMachineWindow_C' end
local lv = try(function() return w.m_ShopListView end)
print('m_ShopListView', ok(lv) and cn(lv) or tostring(lv))
local tabs = try(function() return w.m_VendorTabs end)
print('m_VendorTabs', ok(tabs) and cn(tabs) or tostring(tabs))
print('m_NoItemsToSell vis', try(function() return w.m_NoItemsToSell:GetVisibility() end))
print('m_CurrentSelectedItemData', try(function() local d = w.m_CurrentSelectedItemData return ok(d) and (cn(d) .. ' ' .. d:GetFullName()) or tostring(d) end))
local inv = try(function() return w.m_InventoriesToFetchBuySellItems end)
print('m_InventoriesToFetchBuySellItems', type(inv), try(function() return #inv end))
pcall(function() inv:ForEach(function(i, e) local v = e:get() print('  inv', i, ok(v) and v:GetFullName() or tostring(v)) end) end)
if ok(lv) then
    local inner = try(function() return lv.m_ListView end)
    print('inner', ok(inner) and cn(inner) or tostring(inner), 'num', try(function() return lv:GetNumItems() end),
        'unfiltered', try(function() return #lv.m_UnfilteredItems end))
    local items = try(function() return lv:GetListItems() end)
    for i, w0 in ipairs(type(items) == 'table' and items or {}) do
        if i > 8 then break end
        local s, d = pcall(function() return w0:get() end)
        if s and ok(d) then
            print(i, cn(d), d:GetFullName())
            if i == 1 then
                local props = {}
                pcall(function() d:GetClass():ForEachProperty(function(p) props[#props + 1] = p:GetFName():ToString() .. ':' .. p:GetClass():GetFName():ToString() end) end)
                print('   props', table.concat(props, ', '))
            end
        end
    end
end
