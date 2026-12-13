-- Research (DevBridge), 2026-12-08, WRITES (deletes QTY of TEMPLATE from one base storage stack): the mod's own G.deleteItem (Scripts/game.lua), the
-- port of try_delete_item.lua. Header: local TEMPLATE, QTY = 'WeldingMaterial', 1
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
if not game.init(N) then return 'init failed' end
local pc, pawn = game.player()
local ctx = game.context(pc, pawn)
local totems, seen = {}, {}
for _, a in ipairs(FindAllOf('DunePlaceableBase') or {}) do
    local id = a:IsValid() and a.m_TotemOwnerEntityId.m_Id
    if id and id ~= 0 and not seen[id] then seen[id] = true totems[#totems + 1] = id end
end
local best
for _, totem in ipairs(totems) do
    for _, s in ipairs(game.storages(totem)) do
        if s.kind == 'storage' then
            for _, it in ipairs(game.items(pawn, s.inv) or {}) do
                if it.template == TEMPLATE and it.count > QTY and (not best or it.count < best.it.count) then best = { s = s, it = it } end
            end
        end
    end
end
if not best then return 'no ' .. TEMPLATE .. ' stack with more than ' .. QTY end
local before = best.it.count
local ok = game.deleteItem(ctx, pawn, best.s.inv, best.it, QTY)
local after
for _, it in ipairs(game.items(pawn, best.s.inv) or {}) do if it.id == best.it.id then after = it.count end end
return string.format('%s: deleteItem %s, %s %d -> %s', best.s.label or '?', tostring(ok), TEMPLATE, before, tostring(after))
