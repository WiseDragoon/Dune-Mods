-- Research probe (DevBridge, READS ONLY), 2026-12-08: why a vehicle is still waiting after "refuelled" (no "serviced"): per base the Welding Wire and
-- rockets in its storages, per vehicle in a base area its damaged parts and its rocket magazine.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
local vehicles = dofile(ROOT .. 'vehicles.lua')
local service = dofile(ROOT .. 'service.lua')
if not game.init(N) then return 'init failed' end
local pc, pawn = game.player()
if not (pc and pawn and game.onFoot(pc, pawn)) then return 'not on foot' end
local out, areas = {}, {}
for _, sorter in ipairs(game.sorters()) do
    if sorter.totem and not areas[sorter.totem] then
        areas[sorter.totem] = game.baseArea(sorter.totem)
        local wires, rockets = 0, 0
        for _, r in ipairs(game.storages(sorter.totem)) do
            if r.kind == 'storage' then
                for _, it in ipairs(game.items(pawn, r.inv) or {}) do
                    if it.template == 'WeldingMaterial' then wires = wires + it.count end
                    if it.template == 'RocketAmmo' then rockets = rockets + it.count end
                end
            end
        end
        out[#out + 1] = string.format('base %s: crane %s, %d Welding Wire, %d rockets in storages', tostring(sorter.totem), 'see below', wires, rockets)
    end
end
local cranes = {}
for _, c in ipairs(game.cranes()) do cranes[#cranes + 1] = tostring(c.totem) end
out[#out + 1] = 'cranes in bases: ' .. table.concat(cranes, ', ')
for _, v in ipairs(game.vehicles()) do
    local base
    for totem, boxes in pairs(areas) do if vehicles.inside(boxes, v.x, v.y, v.z) then base = totem break end end
    if base then
        local label = vehicles.label(v.class)
        local mods = game.vehicleModules(v.path)
        local dmg = 0
        local worst = 1
        for _, m in ipairs(mods or {}) do if m.rel < 0.995 then dmg = dmg + 1 end worst = math.min(worst, m.rel) end
        local ammo = game.vehicleAmmo(v.path, label)
        local have = '-'
        if ammo then
            have = 0
            for _, it in ipairs(game.items(pawn, ammo.inv) or {}) do if it.template == 'RocketAmmo' then have = have + it.count end end
        end
        out[#out + 1] = string.format('%s in base %s: %d parts below 99.5%% (worst %.3f, damaged by the service rule: %s), rocket magazine %s', label, tostring(base), dmg, worst,
            tostring(mods and service.damaged(mods) or 'unreadable'), tostring(have))
    end
end
return table.concat(out, '\n')
