-- Research (DevBridge), 2026-12-08, WRITES (chest cells only; restore_all_player_cells.lua puts them back): does ServerRefuelVehicle
-- take cells from the backpack's SUB-inventory? Stages the chest's smallest cell into the sub-inventory and an 800 cell into the main
-- BACKPACK (the bank is never touched: the user's rule), then calls refuel (player next to the vehicle, on foot). The smallest eligible
-- cell is used first: if the small one is consumed, the sub-inventory counts.
-- Header: local CLASS = 'TransportOrnithopter'. The vehicle must need more than the three hold (lower it to ~20%).
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
if not game.init(N) then return 'init failed' end
local pc, pawn = game.player()
local ctx = game.context(pc, pawn)
if not ctx then return 'no context' end
local pname = pawn:GetFName():ToString()
local chest, bag, sub
for _, inv in ipairs(FindAllOf('ItemInventory') or {}) do
    if inv:IsValid() then
        local p = inv:GetFullName()
        if p:find('79350', 1, true) and p:find('ContainerInventory_Inner', 1, true) then chest = inv end
        if p:find(pname, 1, true) then
            if p:sub(-#'BackpackInventory.BackpackInventory_Inner') == 'BackpackInventory.BackpackInventory_Inner' then bag = inv end
            if p:find('BackpackInventory_Inner.SubInventory_', 1, true) then sub = inv end
        end
    end
end
if not (chest and bag and sub) then return 'missing: chest ' .. tostring(chest) .. ' bag ' .. tostring(bag) .. ' sub ' .. tostring(sub) end
local v
for _, o in ipairs(FindAllOf('DuneVehicle') or {}) do
    if o:IsValid() and o:GetClass():GetFName():ToString():find(CLASS, 1, true) then v = v or o end
end
if not v then return 'no vehicle of class ' .. CLASS end
local seated = v:GetSeatedCharacters()
if seated and #seated > 0 then return 'someone sits in it: not calling' end
local lib = StaticFindObject('/Script/DuneSandbox.Default__FuelContainerComponent_BlueprintAcessLibrary')
local fn = StaticFindObject('/Script/DuneSandbox.FuelContainerComponent_BlueprintAcessLibrary:FglGetFuelContainerComponent')
local params = N.params(fn)
local at = params.OutFuelContainerComponent.offset + 48
local function amount(id)
    local raw = N.call(lib, fn, { WorldContextObject = N.ptr(pawn), InEntityId = N.pack(id) })
    if raw and N.u8(raw, params.ReturnValue.offset) == 0 then return N.f32(raw, at) end
end
-- nothing of the player's may hold a cell already
for _, inv in ipairs({ bag, sub, ctx.staging }) do
    for _, it in ipairs(game.items(pawn, inv) or {}) do
        if tostring(game.itemName(it.template)):find('Vehicle Fuel Cell', 1, true) then return 'a player inventory already holds a fuel cell: not staging' end
    end
end
local cells = {}
for _, it in ipairs(game.items(pawn, chest) or {}) do
    if tostring(game.itemName(it.template)):find('Vehicle Fuel Cell', 1, true) then cells[#cells + 1] = { it = it, cur = amount(it.id) or 0 } end
end
table.sort(cells, function(a, b) return a.cur < b.cur end)
local small, big = cells[1], cells[#cells]
if not (small and big and big.cur > 700) then return 'not enough cells in the chest' end
local out = {}
local function put(label, c, inv)
    out[#out + 1] = string.format('%s: cell %x (%.3f) -> %s', label, c.it.id, c.cur, tostring(game.move(ctx, c.it.id, inv)))
end
put('SUB-INVENTORY (smallest cell)', small, sub)
put('BACKPACK (an 800 cell)', big, bag)
local done, res = game.withPlayerNear(ctx, v, function() pc:ServerRefuelVehicle(v) return 'called' end)
out[#out + 1] = string.format('%s refuel with the player near: %s %s, rate %s', v:GetClass():GetFName():ToString(), tostring(done), tostring(res), tostring(v.m_RefuelRate))
out[#out + 1] = string.format('ids: sub %x, backpack %x', small.it.id, big.it.id)
return table.concat(out, '\n')
