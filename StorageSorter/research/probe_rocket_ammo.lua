-- Research probe (DevBridge, READS ONLY), 2026-12-08: the vehicles' AmmoInventory_* inventories (the ornithopters' rockets) with item counts and
-- limits, and every stack of RocketAmmo anywhere else (chests etc.). Nothing is written.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
local ok, why = game.init(N)
if not ok then return 'init failed: ' .. tostring(why) end
local pc, pawn = game.player()
local out, rockets = {}, {}
local function short(inv) return (inv:GetFullName():gsub('^%S+ ', ''):match('([%w_%.]+)$') or '?') end
for _, inv in ipairs(FindAllOf('ItemInventory') or {}) do
    if inv:IsValid() then
        local items = game.items(pawn, inv) or {}
        local path = inv:GetFullName()
        local isAmmo = path:find('AmmoInventory', 1, true) ~= nil
        if isAmmo then
            local maxCount, maxVol, filter
            pcall(function() maxCount = inv.m_MaxItemCount end)
            pcall(function() maxVol = inv.m_MaxItemVolume end)
            out[#out + 1] = string.format('%s  slots max %s, volume max %s, %d item(s)', short(inv), tostring(maxCount), tostring(maxVol), #items)
            for _, it in ipairs(items) do
                local c = game.catalogEntry and game.catalogEntry(pawn, it.template, it.id)
                out[#out + 1] = string.format('    slot %-2s %-12s x%-5d size %s  id %x', tostring(it.slot), tostring(it.template), it.count, c and tostring(c.size) or '?', it.id)
            end
        end
        for _, it in ipairs(items) do
            if tostring(it.template) == 'RocketAmmo' and not isAmmo then rockets[#rockets + 1] = string.format('    %-60s x%d  id %x', short(inv), it.count, it.id) end
        end
    end
end
out[#out + 1] = 'RocketAmmo stacks outside the vehicles\' ammo inventories (' .. #rockets .. '):'
for _, r in ipairs(rockets) do out[#out + 1] = r end
return table.concat(out, '\n')
