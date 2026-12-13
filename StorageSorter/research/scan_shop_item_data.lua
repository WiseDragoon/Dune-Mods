-- Research (DevBridge, READS ONLY: valid-guarded, memory read through the guarded native read), 2026-12-10, for the item "Favorite" feature:
-- ShopItemGuiData (a vendor window's list item) has no reflected properties. Scans each list item's memory for the database ids of
-- items the backpack snapshot knows, to find where the item's data lies.   tools/bridge.sh StorageSorter/research/scan_shop_item_data.lua
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/.claude/worktrees/exciting-leakey-5a18ed/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local function ok(o) if o == nil then return false end local s, v = pcall(function() return o:IsValid() end) return s and v == true end
local function hex(s) return (s:gsub('.', function(c) return string.format('%02x', c:byte()) end)) end
local KNOWN = { ['cd6a2c0100000000'] = 'StaticCompactor', ['c98c810000000000'] = 'Scanner', ['5e58e20200000000'] = 'B1C4_RepairTool',
    ['b26a2c0100000000'] = 'DewReaper', ['5bd3690100000000'] = 'RadiationSuit', ['54d3690100000000'] = 'Boots' }
local w
for _, x in ipairs(FindAllOf('W_VendingMachineWindow_C') or {}) do if ok(x) and x:IsVisible() then w = x end end
if not w then return 'no visible vendor window' end
local size = 0
local c = StaticFindObject('/Script/DuneSandbox.ShopItemGuiData')
for _, m in ipairs({ 'GetPropertiesSize', 'GetStructureSize' }) do
    local s, v = pcall(function() return c[m](c) end)
    if s and type(v) == 'number' then size = v print(m, v) break end
end
if size == 0 then size = 1024 print('size unknown, scanning 1024 bytes') end
for i, w0 in ipairs(w.m_ShopListView:GetListItems()) do
    local s, d = pcall(function() return w0:get() end)
    if s and ok(d) then
        local base = d:GetAddress()
        local raw = N.read(base, size)
        local found = {}
        if raw then
            for off = 0, #raw - 8, 8 do
                local key = hex(raw:sub(off + 1, off + 8))
                if KNOWN[key] then found[#found + 1] = string.format('%s@+%d', KNOWN[key], off) end
            end
        end
        print(i, string.format('0x%X', base), raw and 'read ' .. #raw or 'unreadable', table.concat(found, ' '))
    end
end
