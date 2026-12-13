-- Research (DevBridge, WRITES): round trip on one Directional Wind Turbine: 1 lubricant split out of it into a storage
-- of its base that has room, then that stack merged back into the turbine (the refill's path: the turbine's stack
-- through the trading inventory and back). The turbine ends as it started.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
assert(game.init(N))
local pc, pawn = game.player()
local t
for _, a in ipairs(FindAllOf('FuelPoweredPlaceable') or {}) do
    local ent = 0 pcall(function() ent = a.EntityId.m_Id end)
    if ent ~= 0 and a.m_BuildingType.Name:ToString() == 'WindTurbineDirectional_Placeable' then t = a break end
end
local inv = t.m_ContainerInventoryComponent.m_Inventory
local stack = game.items(pawn, inv)[1]
local store
for _, s in ipairs(game.storages(t.m_TotemOwnerEntityId.m_Id)) do
    if s.kind == 'storage' and s.name == '' and game.freeSlots(s.inv) > 0 then store = s break end
end
local ctx = assert(game.context(pc, pawn))
local ok1, how1 = game.moveStack(ctx, stack.id, stack.template, 1, store.inv, inv)
local part
for _, it in ipairs(game.items(pawn, store.inv) or {}) do if it.template == stack.template and it.count == 1 then part = it end end
local mid = game.items(pawn, inv)[1]
local ok2, how2 = false, 'no part found'
if part then ok2, how2 = game.moveStack(ctx, part.id, part.template, 1, inv) end
local fin = game.items(pawn, inv)
return string.format('out: %s %s (turbine %d) | back: %s %s | turbine now %d in %d stack(s), still on %s', tostring(ok1), how1,
    mid and mid.count or -1, tostring(ok2), how2, fin[1] and fin[1].count or -1, #fin, tostring(t:IsPlaceableOn()))
