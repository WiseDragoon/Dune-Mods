-- Research probe (DevBridge, READS ONLY), 2026-12-08: every ItemInventory whose path belongs to a vehicle of CLASS (e.g. 'Sandbike'), with its
-- items (slot, template, name, item id). Modules may be items there: their ids would be the entity ids of the durability accessor.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
local ok, why = game.init(N)
if not ok then return 'init failed: ' .. tostring(why) end
local pc, pawn = game.player()
local out = {}
for _, inv in ipairs(FindAllOf('ItemInventory') or {}) do
    if inv:IsValid() then
        local path = inv:GetFullName()
        if path:find(CLASS or 'Sandbike', 1, true) then
            local items = game.items(pawn, inv) or {}
            out[#out + 1] = string.format('%s  (%d items)', path:gsub('^%S+ ', ''):match('([%w_%.]+)$') or path, #items)
            for _, it in ipairs(items) do
                out[#out + 1] = string.format('   slot %-3s %-34s %-30s id %x', tostring(it.slot), tostring(it.template), tostring(game.itemName(it.template)), it.id)
            end
        end
    end
end
if #out == 0 then return 'no inventories with ' .. tostring(CLASS) .. ' in their path' end
return table.concat(out, '\n')
