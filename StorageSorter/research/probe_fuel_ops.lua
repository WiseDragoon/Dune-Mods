-- Research probe (DevBridge, READS ONLY), 2026-12-08: the refuel's hands as the mod will use them, nothing moved or called:
-- the player's own fuel cells in the backpack (slot, template, amount), the base's cells by storage, the parking room, the
-- seated-fuel reader (nil on foot), the hook (not registered here). Header: nothing.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
local refuel = dofile(ROOT .. 'refuel.lua')
if not game.init(N) then return 'init failed' end
local pc, pawn = game.player()
if not (pc and pawn) then return 'no player' end
if not game.onFoot(pc, pawn) then return 'not on foot: not reading' end
local out = {}
local ops, why = game.fuelOps({ pc = pc, pawn = pawn, ctx = {}, templates = refuel.CELLS, journal = function() return true end, base = {}, cells = {} })
if not ops then return 'no ops: ' .. tostring(why) end
local own = ops.own()
if not own then return 'own cells unreadable' end
out[#out + 1] = 'own cells in the backpack: ' .. #own
for _, c in ipairs(own) do out[#out + 1] = string.format('   slot %d %s %.3f (id ...%x)', c.slot, c.template, c.amount, c.id & 0xffff) end
local seen = {}
for _, sorter in ipairs(game.sorters()) do
    if sorter.totem and not seen[sorter.totem] then
        seen[sorter.totem] = true
        local records = game.storages(sorter.totem)
        local cells = game.baseFuelCells(pawn, records, refuel.CELLS)
        local byStore = {}
        for _, c in ipairs(cells) do byStore[c.store] = (byStore[c.store] or 0) + 1 end
        local used = 0
        for _ in pairs(byStore) do used = used + 1 end
        out[#out + 1] = string.format('base %s: %d storages, %d fuel cells in %d of them', tostring(sorter.totem), #records, #cells, used)
        table.sort(cells, function(a, b) return a.amount < b.amount end)
        local line = {}
        for i, c in ipairs(cells) do if i <= 12 then line[#line + 1] = string.format('%s %.1f', c.template:gsub('FuelCanister', 'FC'), c.amount) end end
        out[#out + 1] = '   smallest: ' .. table.concat(line, ', ')
        local pops = game.fuelOps({ pc = pc, pawn = pawn, ctx = {}, templates = refuel.CELLS, journal = function() return true end, base = records, cells = cells })
        out[#out + 1] = '   parking room (free slots in the best storage): ' .. tostring(pops.parkRoom())
    end
end
out[#out + 1] = 'seated fuel (nil on foot): ' .. tostring(game.seatedFuel())
return table.concat(out, '\n')
