-- Research (DevBridge), 2026-12-08, WRITES: puts back into the test chest (path part 79350) ONLY the vehicle fuel cells whose ids
-- are listed in the header (local IDS = { '4dc3411b0000275b', ... }, the ids the staging scripts printed), wherever they are in the
-- player's inventories (backpack, its sub-inventories, trading). The bank is NEVER touched (the user's rule), nor any other cell.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
if not game.init(N) then return 'init failed' end
local pc, pawn = game.player()
local ctx = game.context(pc, pawn)
local pname = pawn:GetFName():ToString()
local lib = StaticFindObject('/Script/DuneSandbox.Default__FuelContainerComponent_BlueprintAcessLibrary')
local fn = StaticFindObject('/Script/DuneSandbox.FuelContainerComponent_BlueprintAcessLibrary:FglGetFuelContainerComponent')
local params = N.params(fn)
local at = params.OutFuelContainerComponent.offset + 48
local chest
for _, inv in ipairs(FindAllOf('ItemInventory') or {}) do
    local p = inv:IsValid() and inv:GetFullName() or ''
    if p:find('79350', 1, true) and p:find('ContainerInventory_Inner', 1, true) then chest = inv end
end
if not chest then return 'chest not found' end
local out = {}
local WANT = {}
for _, id in ipairs(IDS or {}) do WANT[id] = true end
if next(WANT) == nil then return 'no ids given: nothing moved' end
for _, inv in ipairs(FindAllOf('ItemInventory') or {}) do
    local p = inv:IsValid() and inv:GetFullName() or ''
    if p:find(pname, 1, true) and not p:find('PlayerBank', 1, true) then
        for _, it in ipairs(game.items(pawn, inv) or {}) do
            if tostring(game.itemName(it.template)):find('Vehicle Fuel Cell', 1, true) and WANT[string.format('%x', it.id)] then
                local raw = N.call(lib, fn, { WorldContextObject = N.ptr(pawn), InEntityId = N.pack(it.id) })
                local cur = raw and N.f32(raw, at) or -1
                out[#out + 1] = string.format('cell %x (%.3f) from %s -> chest: %s', it.id, cur, (p:match('([%w_]+%.[%w_]+)$') or p):sub(-50), tostring(game.move(ctx, it.id, chest)))
            end
        end
    end
end
if #out == 0 then out[1] = 'none of the listed cells is in a player inventory (outside the bank)' end
return table.concat(out, '\n')
