-- Research probe (DevBridge, READS ONLY), 2026-12-10: for every stack in the player's backpack, hotbar-like and equipment
-- inventories, where the base storages (every base the player may use) hold the same item and how far each is. To pick a
-- chest to test the game's Quick Deposit with.
--   tools/bridge.sh StorageSorter/research/probe_deposit_overlap.lua
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
if not game.init(N) then return 'init failed' end
local pc, pawn = game.player()
if not (pc and pawn) then return 'no player' end
local mine = pawn:GetFName():ToString()
local here = pawn:K2_GetActorLocation()
local function dist(actor)
    local l = actor:K2_GetActorLocation()
    return math.sqrt((l.X - here.X) ^ 2 + (l.Y - here.Y) ^ 2 + (l.Z - here.Z) ^ 2) / 100
end

-- the network: template -> { { label, dist, count, key } }
local held = {}
local stores = game.everyStorage(pawn)
for _, s in ipairs(stores) do
    local comp = s.inv:GetOuter()
    local actor = valid(comp) and comp:GetOwner()
    local d = valid(actor) and dist(actor) or -1
    for _, it in ipairs(s.items or {}) do
        local list = held[it.template] or {}
        held[it.template] = list
        list[#list + 1] = { label = s.label or '?', dist = d, count = it.count, key = s.key }
    end
end

local out = { #stores .. ' storages in the network' }
for _, name in ipairs({ 'BackpackInventory', 'RadialMenuShortcutInventory', 'EquipmentInventory', 'EmoteRadialMenuShortcutInventory' }) do
    local inv
    for _, i in ipairs(FindAllOf('ItemInventory') or {}) do
        if valid(i) then
            local full = i:GetFullName()
            if full:find(mine, 1, true) and full:sub(-#name * 2 - 8) == '.' .. name .. '.' .. name .. '_Inner' then inv = i break end
        end
    end
    out[#out + 1] = '== ' .. name
    local items = inv and game.items(pawn, inv) or {}
    for _, it in ipairs(items) do
        local where = {}
        for _, h in ipairs(held[it.template] or {}) do
            where[#where + 1] = string.format('%s %.0f m x%d', h.label, h.dist, h.count)
        end
        local nm = pcall(function() return game.itemName(it.template) end) and game.itemName(it.template) or it.template
        out[#out + 1] = string.format('  slot %-3d %-34s x%-6d %s', it.slot, tostring(nm), it.count,
            #where > 0 and ('HELD IN: ' .. table.concat(where, '; ')) or '(not in any storage)')
    end
end
return table.concat(out, '\n')
