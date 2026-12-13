-- Research (DevBridge), 2026-12-08, WRITES: stages the chest's (path part 79350) vehicle fuel cells with the given current
-- amounts into the player's BACKPACK, in the order given, then sends ServerRefuelVehicle with the player next to the vehicle, all in
-- one chunk. Restoring is a separate step (restore_fuel_cell.lua) once the refuel has finished (it runs at the vehicle's m_RefuelRate).
-- Header: local CLASS, PICK = 'TransportOrnithopter', { 251.9, 596.1, 788.4 }   (each matched to within 0.5 of a cell's amount)
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
local ok, why = game.init(N)
if not ok then return 'init failed: ' .. tostring(why) end
local pc, pawn = game.player()
local ctx, cwhy = game.context(pc, pawn)
if not ctx then return 'no context: ' .. tostring(cwhy) end
local lib = StaticFindObject('/Script/DuneSandbox.Default__FuelContainerComponent_BlueprintAcessLibrary')
local fn = StaticFindObject('/Script/DuneSandbox.FuelContainerComponent_BlueprintAcessLibrary:FglGetFuelContainerComponent')
local params = N.params(fn)
local at = params.OutFuelContainerComponent.offset + 48
local function amount(id)
    local raw = N.call(lib, fn, { WorldContextObject = N.ptr(pawn), InEntityId = N.pack(id) })
    if raw and N.u8(raw, params.ReturnValue.offset) == 0 then return N.f32(raw, at), N.f32(raw, at + 4) end
end
local chest, bag
for _, inv in ipairs(FindAllOf('ItemInventory') or {}) do
    if inv:IsValid() then
        local p = inv:GetFullName()
        if p:find('79350', 1, true) and p:find('ContainerInventory_Inner', 1, true) then chest = inv end
        if p:find(pawn:GetFName():ToString(), 1, true) and p:sub(-#'BackpackInventory.BackpackInventory_Inner') == 'BackpackInventory.BackpackInventory_Inner' then bag = inv end
    end
end
if not (chest and bag) then return 'chest or backpack not found' end
local v
for _, o in ipairs(FindAllOf('DuneVehicle') or {}) do
    if o:IsValid() and o:GetClass():GetFName():ToString():find(CLASS, 1, true) then v = v or o end
end
if not v then return 'no vehicle of class ' .. CLASS end
local seated = v:GetSeatedCharacters()
if seated and #seated > 0 then return 'someone sits in it: not calling' end
for _, it in ipairs(game.items(pawn, bag) or {}) do
    if tostring(game.itemName(it.template)):find('Vehicle Fuel Cell', 1, true) then return 'the backpack already holds a fuel cell: not staging (it would be used)' end
end
local out, used = {}, {}
for _, want in ipairs(PICK) do
    local found
    for _, it in ipairs(game.items(pawn, chest) or {}) do
        if not used[it.id] and tostring(game.itemName(it.template)):find('Vehicle Fuel Cell', 1, true) then
            local cur = amount(it.id)
            if cur and math.abs(cur - want) < 0.5 then found = { it = it, cur = cur } break end
        end
    end
    if not found then out[#out + 1] = 'no cell near ' .. want
    else
        used[found.it.id] = true
        out[#out + 1] = string.format('staged %x (%.3f): %s', found.it.id, found.cur, tostring(game.move(ctx, found.it.id, bag)))
    end
end
local done, res = game.withPlayerNear(ctx, v, function() pc:ServerRefuelVehicle(v) return 'called' end)
out[#out + 1] = string.format('%s refuel with the player near: %s %s, refuel rate %s', v:GetClass():GetFName():ToString(), tostring(done), tostring(res), tostring(v.m_RefuelRate))
return table.concat(out, '\n')
