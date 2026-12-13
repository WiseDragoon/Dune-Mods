-- Research probe (DevBridge, reads only named properties), 2026-12-08: every inventory that belongs to the player's character:
-- short name, slot count, volume limit, stacks, used volume (sum of ItemSize * count), free slots; plus the size of one
-- Vehicle Fuel Cell of each kind found in the chest.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
if not game.init(N) then return 'init failed' end
local pc, pawn = game.player()
local pname = pawn:GetFName():ToString()
local out = {}
local sizes = {}
for _, inv in ipairs(FindAllOf('ItemInventory') or {}) do
    if inv:IsValid() then
        local full = inv:GetFullName()
        local own = full:find(pname, 1, true)
        local chest = full:find('79350', 1, true) and full:find('ContainerInventory_Inner', 1, true)
        if own or chest then
            local items = game.items(pawn, inv) or {}
            local used, stacks = 0, 0
            for _, it in ipairs(items) do
                local d = game.item(pawn, it.id)
                used = used + (d and d.size or 0) * it.count
                stacks = stacks + 1
                local nm = tostring(game.itemName(it.template))
                if nm:find('Vehicle Fuel Cell', 1, true) and d then sizes[nm] = d.size end
            end
            if own then
                local ok1, maxv = pcall(function() return inv.m_MaxItemVolume end)
                local ok2, slots = pcall(function() return inv.m_InitialMaxItemCount end)
                out[#out + 1] = string.format('%-58s slots %-4s volume limit %-8s stacks %-3d used volume %.2f', (full:match('([%w_]+%.[%w_]+)$') or full):sub(-58), tostring(ok2 and slots), tostring(ok1 and maxv), stacks, used)
            end
        end
    end
end
for nm, s in pairs(sizes) do out[#out + 1] = string.format('item size of %s = %s', nm, tostring(s)) end
return table.concat(out, '\n')
