-- Research (DevBridge), 2026-12-08, WRITES (chest cells only, all put back): (1) the cell sizes and the backpack's volume;
-- (2) can a cell be put back into its EXACT slot: move chest cell -> backpack slot K (TargetIndex), -> bank, -> backpack slot K again;
-- (3) can a cell be moved into a backpack that is "full by volume" (the move's limit); prints what each step did.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
if not game.init(N) then return 'init failed' end
local pc, pawn = game.player()
local ctx = game.context(pc, pawn)
local pname = pawn:GetFName():ToString()
local chest, bag, bank
for _, inv in ipairs(FindAllOf('ItemInventory') or {}) do
    if inv:IsValid() then
        local p = inv:GetFullName()
        if p:find('79350', 1, true) and p:find('ContainerInventory_Inner', 1, true) then chest = inv end
        if p:find(pname, 1, true) and p:sub(-#'BackpackInventory.BackpackInventory_Inner') == 'BackpackInventory.BackpackInventory_Inner' then bag = inv end
        if p:find(pname, 1, true) and p:sub(-#'PlayerBankInventory.PlayerBankInventory_Inner') == 'PlayerBankInventory.PlayerBankInventory_Inner' then bank = inv end
    end
end
if not (chest and bag and bank) then return 'chest/backpack/bank not found: ' .. tostring(chest) .. tostring(bag) .. tostring(bank) end
local out = {}
local cell
for _, it in ipairs(game.items(pawn, chest) or {}) do
    if tostring(game.itemName(it.template)):find('Vehicle Fuel Cell', 1, true) then
        local d = game.item(pawn, it.id)
        out[#out + 1] = string.format('cell size %s (ItemSize), count %d', tostring(d and d.size), it.count)
        cell = cell or it
        break
    end
end
if not cell then return 'no cell in the chest' end
local function slotIn(inv, id) for _, it in ipairs(game.items(pawn, inv) or {}) do if it.id == id then return it.slot end end return 'none' end
-- the backpack's free slots: pick K = a free slot in the middle
local used = {}
for _, it in ipairs(game.items(pawn, bag) or {}) do used[it.slot] = true end
local K
for s = 40, 0, -1 do if not used[s] then K = s break end end
out[#out + 1] = 'chosen backpack slot K = ' .. tostring(K)
local entityAt
StaticFindObject('/Script/DuneSandbox.ItemInventory'):ForEachProperty(function(p) if p:GetFName():ToString() == 'EntityId' then entityAt = p:GetOffset_Internal() end end)
local function mv(id, inv, index)
    local ok = pcall(function() ctx.mover:InventoryMoveItem(id, N.u64(N.read(inv:GetAddress() + entityAt, 8), 0), index) end)
    return ok
end
mv(cell.id, bag, K)
out[#out + 1] = 'into backpack at K: slot now ' .. tostring(slotIn(bag, cell.id))
mv(cell.id, bank, -1)
out[#out + 1] = 'into the bank: slot there ' .. tostring(slotIn(bank, cell.id)) .. ', in backpack ' .. tostring(slotIn(bag, cell.id))
mv(cell.id, bag, K)
out[#out + 1] = 'back into backpack at K: slot now ' .. tostring(slotIn(bag, cell.id)) .. ' (wanted ' .. tostring(K) .. ')'
mv(cell.id, chest, -1)
out[#out + 1] = 'back to the chest: slot there ' .. tostring(slotIn(chest, cell.id)) .. ', in backpack ' .. tostring(slotIn(bag, cell.id))
return table.concat(out, '\n')
