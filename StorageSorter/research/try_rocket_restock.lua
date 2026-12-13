-- Research (DevBridge), 2026-12-08, WRITES: move COUNT rockets (RocketAmmo) from the base's ammunition container into a vehicle's own ammo
-- inventory (the ornithopters' AmmoInventory_*) with the sorter's own split-and-merge move (G.moveStack), then read both stacks back.
-- Header: local COUNT, BACK, VEHICLE = 10, false, 'Medium'  (BACK true moves COUNT back from the vehicle to the container instead; VEHICLE: part of the vehicle's name in the inventory's path)
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
if not game.init(N) then return 'init failed' end
local pc, pawn = game.player()
local ctx = game.context(pc, pawn)
if not ctx then return 'no context' end
local box, ammo
for _, inv in ipairs(FindAllOf('ItemInventory') or {}) do
    if inv:IsValid() then
        local p = inv:GetFullName()
        if p:find('BP_AmmoContainer_Placeable', 1, true) and p:find('ContainerInventory_Inner', 1, true) then box = box or inv end
        if p:find('AmmoInventory_', 1, true) and p:find(VEHICLE, 1, true) then ammo = ammo or inv end
    end
end
if not (box and ammo) then return 'missing: ammo container ' .. tostring(box) .. ', vehicle ammo ' .. tostring(ammo) end
local function stack(inv)
    for _, it in ipairs(game.items(pawn, inv) or {}) do if tostring(it.template) == 'RocketAmmo' then return it end end
end
local function show(tag)
    local a, b = stack(box), stack(ammo)
    return string.format('%s: container %s, vehicle %s', tag, a and a.count or 'none', b and b.count or 'none')
end
local out = { show('before') }
local from, to = box, ammo
if BACK then from, to = ammo, box end
local src = stack(from)
if not src then return table.concat(out, '\n') .. '\nno RocketAmmo stack to take from' end
local ok, how = game.moveStack(ctx, src.id, 'RocketAmmo', COUNT, to, from)
out[#out + 1] = 'moveStack: ' .. tostring(ok) .. ' (' .. tostring(how) .. ')'
out[#out + 1] = show('after')
return table.concat(out, '\n')
