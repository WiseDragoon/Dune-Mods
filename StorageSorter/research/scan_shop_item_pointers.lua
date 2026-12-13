-- Research (DevBridge, READS ONLY, guarded memory reads), 2026-12-10, for the item "Favorite" feature: follows the pointers inside a vendor
-- window list item (ShopItemGuiData) one level and looks for the player's entity ids and database ids in what they point at.
--   tools/bridge.sh StorageSorter/research/scan_shop_item_pointers.lua
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/.claude/worktrees/exciting-leakey-5a18ed/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
if not game.init(N) then return 'init failed' end
local pc, pawn = game.player()
if not pawn then return 'no player' end
local function ok(o) if o == nil then return false end local s, v = pcall(function() return o:IsValid() end) return s and v == true end
local function hex(s) return (s:gsub('.', function(c) return string.format('%02x', c:byte()) end)) end
local mine = pawn:GetFName():ToString()
local byId, byDb = {}, {}
for _, name in ipairs({ 'BackpackInventory', 'RadialMenuShortcutInventory', 'EquipmentInventory' }) do
    for _, i in ipairs(FindAllOf('ItemInventory') or {}) do
        if ok(i) then
            local full = i:GetFullName()
            if full:find(mine, 1, true) and full:sub(-#name * 2 - 8) == '.' .. name .. '.' .. name .. '_Inner' then
                for _, it in ipairs(game.items(pawn, i) or {}) do
                    local d = game.item(pawn, it.id)
                    byId[string.pack('<i8', it.id)] = name:sub(1, 4) .. ':' .. it.template
                    if d then byDb[d.db] = name:sub(1, 4) .. ':' .. it.template end
                end
            end
        end
    end
end
local w
for _, x in ipairs(FindAllOf('W_VendingMachineWindow_C') or {}) do if ok(x) and x:IsVisible() then w = x end end
if not w then return 'no visible vendor window' end
local items = w.m_ShopListView:GetListItems()
for k = 1, math.min(3, #items) do
    local d = items[k]:get()
    local raw = N.read(d:GetAddress(), 320)
    local out = {}
    for off = 0, 312, 8 do
        local v = string.unpack('<I8', raw, off + 1)
        if v > 0x100000 and v < 0x7FFFFFFFFFFF then
            local target = N.read(v, 512)
            if target then
                local hits = {}
                for o2 = 0, #target - 8, 4 do
                    local chunk = target:sub(o2 + 1, o2 + 8)
                    if byId[chunk] then hits[#hits + 1] = string.format('ENTITY %s@+%d', byId[chunk], o2) end
                    if byDb[chunk] then hits[#hits + 1] = string.format('DB %s@+%d', byDb[chunk], o2) end
                end
                if #hits > 0 then out[#out + 1] = string.format('[+%d -> 0x%X] %s', off, v, table.concat(hits, ' ')) end
            end
        end
    end
    print('item', k, #out == 0 and '(no hits)' or table.concat(out, '\n        '))
end
