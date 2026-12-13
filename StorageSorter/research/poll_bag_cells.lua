-- Research probe (DevBridge, reads only), 2026-12-08: one line with every vehicle fuel cell in the player's backpack
-- (id suffix:amount), or "none", for polling a refuel.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
if not game.init(N) then return 'init failed' end
local pc, pawn = game.player()
local lib = StaticFindObject('/Script/DuneSandbox.Default__FuelContainerComponent_BlueprintAcessLibrary')
local fn = StaticFindObject('/Script/DuneSandbox.FuelContainerComponent_BlueprintAcessLibrary:FglGetFuelContainerComponent')
local params = N.params(fn)
local at = params.OutFuelContainerComponent.offset + 48
local parts = {}
for _, inv in ipairs(FindAllOf('ItemInventory') or {}) do
    local n = inv:IsValid() and inv:GetFullName() or ''
    if n:find(pawn:GetFName():ToString(), 1, true) and n:find('BackpackInventory', 1, true) then
        for _, it in ipairs(game.items(pawn, inv) or {}) do
            if tostring(game.itemName(it.template)):find('Vehicle Fuel Cell', 1, true) then
                local raw = N.call(lib, fn, { WorldContextObject = N.ptr(pawn), InEntityId = N.pack(it.id) })
                local cur = raw and N.u8(raw, params.ReturnValue.offset) == 0 and N.f32(raw, at) or -1
                parts[#parts + 1] = string.format('%x:%.1f', it.id & 0xffff, cur)
            end
        end
    end
end
return #parts == 0 and 'none' or table.concat(parts, ' ')
