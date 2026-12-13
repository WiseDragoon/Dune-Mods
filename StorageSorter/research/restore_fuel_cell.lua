-- Research (DevBridge), 2026-12-08, WRITES: puts every vehicle fuel cell found in the player's backpack or trading inventory
-- back into the chest with path part 79350 (the test chest), and prints where all of them are after.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
local ok, why = game.init(N)
if not ok then return 'init failed: ' .. tostring(why) end
local pc, pawn = game.player()
local ctx = game.context(pc, pawn)
if not ctx then return 'no context' end
local chest, bag
for _, inv in ipairs(FindAllOf('ItemInventory') or {}) do
    if inv:IsValid() then
        local p = inv:GetFullName()
        if p:find('79350', 1, true) and p:find('ContainerInventory_Inner', 1, true) then chest = inv end
        if p:find(pawn:GetFName():ToString(), 1, true) and p:sub(-#'BackpackInventory.BackpackInventory_Inner') == 'BackpackInventory.BackpackInventory_Inner' then bag = inv end
    end
end
if not (chest and bag) then return 'chest or backpack not found' end
local out = {}
for _, src in ipairs({ bag, ctx.staging }) do
    for _, it in ipairs(game.items(pawn, src) or {}) do
        if tostring(game.itemName(it.template)):find('Vehicle Fuel Cell', 1, true) then
            out[#out + 1] = string.format('cell %x -> chest: %s', it.id, tostring(game.move(ctx, it.id, chest)))
        end
    end
end
if #out == 0 then out[1] = 'no vehicle fuel cell in the backpack or trading inventory' end
return table.concat(out, '\n')
