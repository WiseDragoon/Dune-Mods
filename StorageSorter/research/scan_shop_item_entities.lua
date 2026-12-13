-- Research (DevBridge, READS ONLY, valid-guarded), 2026-12-10, for the item "Favorite" feature: do the vendor window's list items
-- (ShopItemGuiData) hold the item's ENTITY id? Scans each one's first 1024 bytes for the entity ids of every item the player has in
-- the three inventories the window sells from, and for the static-data database ids.   tools/bridge.sh StorageSorter/research/scan_shop_item_entities.lua
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/.claude/worktrees/exciting-leakey-5a18ed/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
if not game.init(N) then return 'init failed' end
local pc, pawn = game.player()
if not pawn then return 'no player' end
local function ok(o) if o == nil then return false end local s, v = pcall(function() return o:IsValid() end) return s and v == true end
local mine = pawn:GetFName():ToString()
local byId, byDb = {}, {}
for _, name in ipairs({ 'BackpackInventory', 'RadialMenuShortcutInventory', 'EquipmentInventory' }) do
    for _, i in ipairs(FindAllOf('ItemInventory') or {}) do
        if ok(i) then
            local full = i:GetFullName()
            if full:find(mine, 1, true) and full:sub(-#name * 2 - 8) == '.' .. name .. '.' .. name .. '_Inner' then
                for _, it in ipairs(game.items(pawn, i) or {}) do
                    local d = game.item(pawn, it.id)
                    byId[string.pack('<i8', it.id)] = name .. ':' .. it.template
                    if d then byDb[d.db] = name .. ':' .. it.template end
                end
            end
        end
    end
end
local w
for _, x in ipairs(FindAllOf('W_VendingMachineWindow_C') or {}) do if ok(x) and x:IsVisible() then w = x end end
if not w then return 'no visible vendor window' end
for i, w0 in ipairs(w.m_ShopListView:GetListItems()) do
    local s, d = pcall(function() return w0:get() end)
    if s and ok(d) then
        local raw = N.read(d:GetAddress(), 1024)
        local found = {}
        for off = 0, #(raw or '') - 8, 8 do
            local chunk = raw:sub(off + 1, off + 8)
            if byId[chunk] then found[#found + 1] = string.format('ENTITY %s@+%d', byId[chunk], off) end
            if byDb[chunk] then found[#found + 1] = string.format('DB %s@+%d', byDb[chunk], off) end
        end
        print(i, table.concat(found, '  '))
    end
end
