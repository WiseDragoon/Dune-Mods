-- Offline checks for Scripts/feed.lua: how much of what goes into each generator (to the brim, as the game counts
-- room), from which stacks, best quality first or not; which bin gets the scrap and how much; which deathstills get a
-- corpse.
--   lua5.4 StorageSorter/tests/feed_test.lua      (from the repo root)
local here = arg[0]:match('^(.*)/tests/') or 'StorageSorter'
local F = dofile(here .. '/Scripts/feed.lua')
local passed, failed = 0, 0
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name) end
end

-- Sizes as the game's floats read into doubles (live 2026-12-06).
local F02 = string.unpack('<f', string.pack('<f', 0.2))   -- 0.20000000298023224: lubricant, fuel cells
local F01 = string.unpack('<f', string.pack('<f', 0.1))   -- scrap metal
local catalog = {
    WindTurbineLubricant1 = { size = F02, stack = 2147483647 }, WindTurbineLubricant2 = { size = F02, stack = 2147483647 },
    WindTrapFilter1 = { size = 5, stack = 2147483647 }, WindTrapFilter2 = { size = 5, stack = 2147483647 },
    WindTrapFilter3 = { size = 5, stack = 2147483647 }, WindTrapFilter4 = { size = 5, stack = 2147483647 },
    Oil = { size = F02, stack = 2147483647 }, SpicedFuelCell = { size = F02, stack = 2147483647 },
    ScrapIron = { size = F01, stack = 2147483647 }, ScrapSteel = { size = F01, stack = 2147483647 },
    IronIngot = { size = 0.5, stack = 2147483647 }, Corpse = { size = 75, stack = 1 },
}
local nextId = 0
local function items(list)
    local out = {}
    for _, x in ipairs(list) do
        nextId = nextId + 1
        out[#out + 1] = { id = x[3] or nextId, template = x[1], count = x[2] }
    end
    return out
end
local function machine(id, row, list, o)
    o = o or {}
    return { id = id, row = row, slots = o.slots or 5, volume = o.volume or (row:find('Windtrap') and 25 or 100),
        items = items(list) }
end
local function storage(id, list, kind) return { id = id, kind = kind or 'storage', items = items(list) } end
local function total(moves, template, to)
    local n = 0
    for _, m in ipairs(moves) do if m.template == template and (not to or m.to == to) then n = n + m.count end end
    return n
end

-- ---- what each machine burns ----------------------------------------------------------------------------------------
check('omni turbine: low-grade lubricant', F.fuels('WindTurbineOmnidirectional_Placeable', true)[1] == 'WindTurbineLubricant1')
check('directional turbine: industrial-grade lubricant', F.fuels('WindTurbineDirectional_Placeable', true)[1] == 'WindTurbineLubricant2')
check('fuel generator: fuel cells', F.fuels('Generator_Placeable', true)[1] == 'Oil')
check('spice generator: spice-infused fuel cells', F.fuels('SpiceGenerator_Placeable', true)[1] == 'SpicedFuelCell')
do
    local best, low = F.fuels('LargeWindtrap_Placeable', true), F.fuels('LargeWindtrap_Placeable', false)
    check('large windtrap, best first: advanced particulate, then particulate', best[1] == 'WindTrapFilter4' and best[2] == 'WindTrapFilter3')
    check('large windtrap, lowest first: particulate, then advanced', low[1] == 'WindTrapFilter3' and low[2] == 'WindTrapFilter4')
    local small = F.fuels('Windtrap_Placeable', true)
    check('windtrap, best first: standard, then makeshift', small[1] == 'WindTrapFilter2' and small[2] == 'WindTrapFilter1')
    check('the order table is not changed by asking for lowest first', F.fuels('LargeWindtrap_Placeable', true)[1] == 'WindTrapFilter4')
end
check('anything else: nothing', F.fuels('MediumStorageContainer_Placeable', true) == nil)
check('isotope generator: isotope fuel', F.fuels('IsotopeGenerator_Placeable', true)[1] == 'IsotopeFuel')
check('industrial cooling system: processed ice', F.fuels('SuperCooler_Placeable', true)[1] == 'ProcessedIce')
check('portal console: spice residue', F.fuels('WC_PortalConsole', true)[1] == 'SpiceResidue' and #F.fuels('WC_PortalConsole', false) == 1)
do -- two settings: generators (turbines, windtraps, generators) and cooling systems
    local g, c, both = F.rows(true, false), F.rows(false, true), F.rows(true, true)
    check('generators: the isotope generator, no cooler', g.IsotopeGenerator_Placeable and g.WindTurbineDirectional_Placeable and not g.SuperCooler_Placeable)
    check('generators: the portal console too; the cooling setting does not feed it', g.WC_PortalConsole and not c.WC_PortalConsole)
    check('coolers: only the cooling system', c.SuperCooler_Placeable and not c.IsotopeGenerator_Placeable and not c.Generator_Placeable)
    check('both: all nine', (function() local n = 0 for _ in pairs(both) do n = n + 1 end return n end)() == 9)
    check('neither: none', next(F.rows(false, false)) == nil)
end
do -- an empty cooling system (25 volume) takes 24999 Processed Ice (0.0010000000475 each: 25000 is over)
    local F001 = string.unpack('<f', string.pack('<f', 0.001))
    local cat = { ProcessedIce = { size = F001, stack = 2147483647 } }
    local m = { id = 'c', row = 'SuperCooler_Placeable', slots = 5, volume = 25, items = {} }
    local moves = F.feedMoves({ m }, { { id = 's', kind = 'storage', items = { { id = 1, template = 'ProcessedIce', count = 30000 } } } }, cat, true)
    check('cooler: 24999 processed ice', #moves == 1 and moves[1].count == 24999 and moves[1].partial)
end

do -- a Portal Console (Small Storage Container, 10 slots, its Spice Residue only): filled from the base, whole stacks first
    local cat = { SpiceResidue = { size = 0.5, stack = 2147483647 } }
    local m = { id = 'pc', row = 'WC_PortalConsole', slots = 10, volume = 100, items = {} }
    local moves = F.feedMoves({ m }, { { id = 's', kind = 'storage', items = { { id = 1, template = 'SpiceResidue', count = 150 } } } }, cat, true)
    check('portal console: 150 spice residue go in whole (200 fit)', #moves == 1 and moves[1].count == 150 and moves[1].to == 'pc' and not moves[1].partial)
    moves = F.feedMoves({ m }, { { id = 's', kind = 'storage', items = { { id = 1, template = 'SpiceResidue', count = 500 } } } }, cat, true)
    check('portal console: to the brim, a part of the stack split off', #moves == 1 and moves[1].count == 200 and moves[1].partial)
    local full = { id = 'pc', row = 'WC_PortalConsole', slots = 10, volume = 100, items = { { template = 'SpiceResidue', count = 200 } } }
    check('a full portal console gets nothing', #F.feedMoves({ full }, { { id = 's', kind = 'storage', items = { { id = 1, template = 'SpiceResidue', count = 50 } } } }, cat, true) == 0)
    check('a console is not fed other things', #F.feedMoves({ m }, { { id = 's', kind = 'storage', items = { { id = 1, template = 'IronIngot', count = 50 } } } }, catalog, true) == 0)
end

-- ---- filling to the brim, as the game counts room -------------------------------------------------------------------
do -- an empty Directional Wind Turbine (100 volume) takes 499 lubricant: 500 x 0.2000000030 is just over 100
    local m = machine('t', 'WindTurbineDirectional_Placeable', {})
    local moves = F.feedMoves({ m }, { storage('s', { { 'WindTurbineLubricant2', 2000 } }) }, catalog, true)
    check('empty turbine: one move of 499', #moves == 1 and moves[1].count == 499 and moves[1].to == 't')
    check('a part of the stack: split', moves[1].partial == true and moves[1].from == 's')
end
do -- 498 in it: one more fits, not two
    local moves = F.feedMoves({ machine('t', 'WindTurbineDirectional_Placeable', { { 'WindTurbineLubricant2', 498 } }) },
        { storage('s', { { 'WindTurbineLubricant2', 50 } }) }, catalog, true)
    check('498 in the turbine: 1 more', #moves == 1 and moves[1].count == 1)
end
do -- full: nothing
    local moves = F.feedMoves({ machine('t', 'WindTurbineDirectional_Placeable', { { 'WindTurbineLubricant2', 499 } }) },
        { storage('s', { { 'WindTurbineLubricant2', 50 } }) }, catalog, true)
    check('a full turbine gets nothing', #moves == 0)
end
do -- the wrong lubricant is never used
    local moves = F.feedMoves({ machine('t', 'WindTurbineDirectional_Placeable', {}) },
        { storage('s', { { 'WindTurbineLubricant1', 500 }, { 'IronIngot', 10 } }) }, catalog, true)
    check('directional turbine: low-grade lubricant is not its fuel', #moves == 0)
end
do -- a stack smaller than the room goes whole
    local moves = F.feedMoves({ machine('g', 'Generator_Placeable', {}) }, { storage('s', { { 'Oil', 40 } }) }, catalog, true)
    check('40 fuel cells: the whole stack, not split', #moves == 1 and moves[1].count == 40 and moves[1].partial == false)
end
do -- one stack shared by two turbines: the first takes a part (split), the second what is left (whole)
    local moves = F.feedMoves({ machine('t1', 'WindTurbineDirectional_Placeable', {}),
        machine('t2', 'WindTurbineDirectional_Placeable', {}) }, { storage('s', { { 'WindTurbineLubricant2', 600, 77 } }) },
        catalog, true)
    check('two turbines from one stack: two moves', #moves == 2)
    check('the first: 499, split', moves[1].to == 't1' and moves[1].count == 499 and moves[1].partial and moves[1].id == 77)
    check('the second: the 101 left, whole', moves[2].to == 't2' and moves[2].count == 101 and not moves[2].partial and moves[2].id == 77)
end
do -- several stacks: outputs first, then the smallest
    local moves = F.feedMoves({ machine('g', 'SpiceGenerator_Placeable', {}) }, {
        storage('big', { { 'SpicedFuelCell', 300, 1 } }), storage('small', { { 'SpicedFuelCell', 20, 2 } }),
        storage('out', { { 'SpicedFuelCell', 250, 3 } }, 'output') }, catalog, true)
    check('outputs first', moves[1].from == 'out' and moves[1].count == 250 and not moves[1].partial)
    check('then the smallest stack', moves[2].from == 'small' and moves[2].count == 20)
    check('then a part of the biggest, to the brim', moves[3].from == 'big' and moves[3].count == 229 and moves[3].partial)
    check('499 in all', total(moves, 'SpicedFuelCell') == 499)
end

-- ---- windtraps: best quality first, or not --------------------------------------------------------------------------
local filters = function() return { storage('f', { { 'WindTrapFilter4', 3 }, { 'WindTrapFilter3', 10 } }) } end
do
    local moves = F.feedMoves({ machine('w', 'LargeWindtrap_Placeable', {}) }, filters(), catalog, true)
    check('best first: the 3 advanced particulate filters', total(moves, 'WindTrapFilter4') == 3)
    check('best first: then 2 particulate filters to the brim (25 volume)', total(moves, 'WindTrapFilter3') == 2)
    check('best first: the advanced ones go in first', moves[1].template == 'WindTrapFilter4')
end
do
    local moves = F.feedMoves({ machine('w', 'LargeWindtrap_Placeable', {}) }, filters(), catalog, false)
    check('lowest first: 5 particulate filters, no advanced ones', total(moves, 'WindTrapFilter3') == 5 and total(moves, 'WindTrapFilter4') == 0)
end
do -- a windtrap with 2 particulate filters: 3 advanced ones fill it
    local moves = F.feedMoves({ machine('w', 'LargeWindtrap_Placeable', { { 'WindTrapFilter3', 2 } }) }, filters(), catalog, true)
    check('topped up with the best', total(moves, 'WindTrapFilter4') == 3 and total(moves, 'WindTrapFilter3') == 0)
end
do -- every slot taken by other items: a new kind needs a slot, even with volume left
    local m = machine('w', 'Windtrap_Placeable', { { 'WindTrapFilter1', 1 }, { 'IronIngot', 1 } }, { slots = 2 })
    local moves = F.feedMoves({ m }, { storage('f', { { 'WindTrapFilter2', 5 }, { 'WindTrapFilter1', 5 } }) }, catalog, true)
    check('no free slot: no standard filter', total(moves, 'WindTrapFilter2') == 0)
    check('onto its own makeshift stack: what the volume allows (19.5 left: 3)', total(moves, 'WindTrapFilter1') == 3)
end
do -- a stack limit: onto the machine's stack only up to it
    local small = { WindTrapFilter4 = { size = 5, stack = 3 } }
    local m = machine('w', 'LargeWindtrap_Placeable', { { 'WindTrapFilter4', 2 } }, { slots = 1 })
    local moves = F.feedMoves({ m }, { storage('f', { { 'WindTrapFilter4', 9 } }) }, small, true)
    check('stack limit 3, 2 in it, one slot: 1 more', total(moves, 'WindTrapFilter4') == 1)
end
do -- the volume in use counts every item, also ones the storages don't hold
    local m = machine('t', 'WindTurbineDirectional_Placeable', { { 'IronIngot', 100 } }) -- 50 volume taken
    local moves = F.feedMoves({ m }, { storage('s', { { 'WindTurbineLubricant2', 1000 } }) }, catalog, true)
    check('half full of something else: 249 lubricant', total(moves, 'WindTurbineLubricant2') == 249)
end
do -- a move the game refused is not planned again (main.lua's refusals)
    local moves = F.feedMoves({ machine('t', 'WindTurbineDirectional_Placeable', {}) },
        { storage('s', { { 'WindTurbineLubricant2', 100 } }) }, catalog, true, { WindTurbineLubricant2 = { t = true } })
    check('refused: not planned', #moves == 0)
end
do -- what the base doesn't hold (no catalog entry): nothing
    local moves = F.feedMoves({ machine('t', 'WindTurbineOmnidirectional_Placeable', {}) }, { storage('s', {}) }, {}, true)
    check('nothing to feed with: no moves', #moves == 0)
end

-- ---- scrap ---------------------------------------------------------------------------------------------------------
check('the user\'s 12 scraps', (function() local n = 0 for _ in pairs(F.SCRAP) do n = n + 1 end return n end)() == 12)
check('scrap: Scrap Machinery is RecyclableComponents2', F.SCRAP.RecyclableComponents2 and F.SCRAP.SalvagedPlastic and F.SCRAP.ChromiumScraps)
check('no scrap: an ingot', not F.SCRAP.IronIngot)
do
    local bins = { { id = 'far', open = false, nearest = 2000 }, { id = 'near', open = false, nearest = 300 },
        { id = 'open', open = true, nearest = 100 }, { id = 'none', open = false } }
    check('the closed bin nearest a Recycler', F.scrapBin(bins).id == 'near')
    check('a bin without a Recycler, when it is the only one', F.scrapBin({ { id = 'none', open = false } }).id == 'none')
    check('an open bin is never used', F.scrapBin({ { id = 'open', open = true, nearest = 1 } }) == nil)
    check('no bins: none', F.scrapBin({}) == nil)
end
do
    local bin = { id = 'bin', slots = 100, volume = 4000, items = items({ { 'ScrapIron', 5 } }) }
    local moves = F.scrapMoves(bin, { storage('a', { { 'ScrapIron', 100 }, { 'IronIngot', 50 } }),
        storage('dump', { { 'ScrapSteel', 30 } }, 'output') }, catalog)
    check('scrap: two whole stacks', #moves == 2 and not moves[1].partial and not moves[2].partial)
    check('scrap: both into the bin', moves[1].to == 'bin' and moves[2].to == 'bin')
    check('scrap: no ingots', total(moves, 'IronIngot') == 0 and total(moves, 'ScrapIron') == 100 and total(moves, 'ScrapSteel') == 30)
end
do -- a nearly full bin: what fits, split
    local bin = { id = 'bin', slots = 100, volume = 4000, items = items({ { 'IronIngot', 7990 } }) } -- 3995 volume
    local moves = F.scrapMoves(bin, { storage('a', { { 'ScrapIron', 100 } }) }, catalog)
    check('5 volume left: 49 scrap iron (50 x 0.1000000015 is over)', #moves == 1 and moves[1].count == 49 and moves[1].partial)
end
check('no bin: no scrap moves', #F.scrapMoves(nil, { storage('a', { { 'ScrapIron', 1 } }) }, catalog) == 0)
do -- a wanted set instead of the scrap: the Trash chests' items (and the scrap with them, when the caller joins them)
    local bin = { id = 'bin', slots = 100, volume = 4000, items = items({}) }
    catalog.Healkit = { size = 0.5, stack = 10 }
    local from = { storage('a', { { 'Healkit', 7 }, { 'ScrapIron', 100 }, { 'IronIngot', 50 } }),
        storage('dump', { { 'Healkit', 3 } }, 'output'), storage('bin', { { 'Healkit', 9 } }) }
    local moves = F.scrapMoves(bin, from, catalog, nil, { Healkit = true })
    check('wanted: only the items of the set', #moves == 2 and total(moves, 'Healkit') == 10 and total(moves, 'ScrapIron') == 0)
    moves = F.scrapMoves(bin, from, catalog, nil, { Healkit = true, ScrapIron = true })
    check('wanted: the set joined with scrap', total(moves, 'Healkit') == 10 and total(moves, 'ScrapIron') == 100)
    local full = { id = 'bin', slots = 100, volume = 4000, items = items({ { 'Healkit', 9 } }) }
    moves = F.scrapMoves(full, { from[1], from[2], full }, catalog, nil, { Healkit = true })
    local fromBin = false
    for _, mv in ipairs(moves) do if mv.from == 'bin' then fromBin = true end end
    check('wanted: nothing taken from the bin itself', #moves > 0 and not fromBin)
    moves = F.scrapMoves(bin, from, catalog, { Healkit = { bin = true } }, { Healkit = true })
    check('wanted: a bin that refused the item gets none of it', #moves == 0)
end

do -- a fuel on a Trash chest is not fed to the machines in the round that sends it to the bin
    local gen = machine('gen', 'Generator_Placeable', {})
    local from = { storage('a', { { 'Oil', 100 } }) }
    check('fuel: fed as usual', total(F.feedMoves({ gen }, from, catalog, true, {}), 'Oil') > 0)
    check('fuel: not fed when it is to be trashed', #F.feedMoves({ gen }, from, catalog, true, {}, { Oil = true }) == 0)
end

-- ---- deathstills ---------------------------------------------------------------------------------------------------
do
    local list = { { key = 'a', deposited = true }, { key = 'b', deposited = false }, { key = 'c', deposited = false } }
    local idle = F.idleDeathstills(list, { c = 200 }, 100)
    check('idle and not waited for: b only', #idle == 1 and idle[1].key == 'b')
    check('after the wait: c too', #F.idleDeathstills(list, { c = 200 }, 200) == 2)
    -- water storage full: paused, refuses a corpse, though empty; idle again once the state changes
    list[2].waterFull = true
    local paused = F.idleDeathstills(list, {}, 100)
    check('water storage full: not idle', #paused == 1 and paused[1].key == 'c')
    list[2].waterFull = false
    check('water used: idle again', #F.idleDeathstills(list, {}, 100) == 2)
    local corpses = F.corpses({ storage('s', { { 'Corpse', 1, 10 }, { 'IronIngot', 1 } }),
        storage('out', { { 'Corpse', 1, 11 } }, 'output') })
    check('corpses: two, the output\'s first', #corpses == 2 and corpses[1].it.id == 11 and corpses[2].it.id == 10)
end

print(string.format('feed: %d passed, %d failed', passed, failed))
if failed > 0 then os.exit(1) end
