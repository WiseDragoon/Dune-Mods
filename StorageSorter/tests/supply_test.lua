-- Offline checks for Scripts/supply.lua (building with every base's storage: what to bring, from where, to where).
--   lua5.4 StorageSorter/tests/supply_test.lua      (from the repo root)
local here = arg[0]:match('^(.*)/tests/') or 'StorageSorter'
local M = dofile(here .. '/Scripts/supply.lua')
local passed, failed = 0, 0
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name) end
end
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

-- ---- the cost: the table's amount times the world's multiplier, rounded up --------------------------------------
-- The Spice-Powered Generator (Tier1 of Generator) under the user's 0.2 (live 2026-12-03, the build menu's own numbers).
local MULT = 0.20000000298023 -- as the game's float reads in Lua
local gen = M.cost({ CobaltBar = 220, MelangeSpice = 210, Silicone = 150, T2MachineComponent = 80, T6Machinery = 40,
    T6RefinedResourceA = 340 }, MULT)
check('cost: the build menu\'s numbers (44, 42, 30, 16, 8, 68), float noise not rounded up', gen.CobaltBar == 44
    and gen.MelangeSpice == 42 and gen.Silicone == 30 and gen.T2MachineComponent == 16 and gen.T6Machinery == 8
    and gen.T6RefinedResourceA == 68)
check('cost: a fraction is rounded up (18 Plastone x 0.2 = 3.6 -> 4)', M.cost({ Plastone = 18 }, MULT).Plastone == 4)
check('cost: never free (1 x 0.2 -> 1)', M.cost({ Stone = 1 }, MULT).Stone == 1)
check('cost: no multiplier read: the table\'s', M.cost({ Plastone = 18 }, nil).Plastone == 18)
check('cost: a bad multiplier counts as 1', M.cost({ Plastone = 18 }, -1).Plastone == 18)
check('cost: multiplier 0 (free building): nothing is charged', count(M.cost({ Plastone = 18, Stone = 4 }, 0)) == 0)
check('cost: items of zero cost left out', count(M.cost({ Plastone = 0, Stone = 5 }, 1)) == 1)

-- ---- how many pieces' worth -------------------------------------------------------------------------------------
check('pieces: structures get the stock', M.pieces(M.STRUCTURES, 100) == 100)
check('pieces: placeables one at a time', M.pieces(M.PLACEABLES, 100) == 1)
check('pieces: unknown mode counts as structures', M.pieces(nil, 50) == 50)
check('pieces: at least one', M.pieces(M.STRUCTURES, 0) == 1)

-- ---- what to bring ------------------------------------------------------------------------------------------------
-- The generator at the user's new base: 199 Plastanium, 1081 Complex Machinery, 1201 Cobalt Paste, 2 Silicone, no
-- Spice Melange, no Advanced Machinery (the build menu, live 2026-12-03). One piece's worth (a placeable).
local have = { T6RefinedResourceA = 199, T2MachineComponent = 1081, CobaltBar = 1201, Silicone = 2 }
local w = M.wants(gen, have, 1)
check('wants: what the base lacks for one generator', w.Silicone == 28 and w.MelangeSpice == 42 and w.T6Machinery == 8)
check('wants: what it has is left alone', w.T6RefinedResourceA == nil and w.T2MachineComponent == nil and w.CobaltBar == nil
    and count(w) == 3)
-- walls (4 Plastone each at 0.2), a stock of 100: refilled below 50 pieces' worth, up to 100
check('wants: below half the stock: up to the stock', M.wants({ Plastone = 4 }, { Plastone = 199 }, 100).Plastone == 201)
check('wants: at half the stock: nothing yet', M.wants({ Plastone = 4 }, { Plastone = 200 }, 100).Plastone == nil)
check('wants: none at all: the whole stock', M.wants({ Plastone = 4 }, {}, 100).Plastone == 400)
check('wants: one piece (placeables): only when it can\'t be built', M.wants({ Stone = 10 }, { Stone = 10 }, 1).Stone == nil
    and M.wants({ Stone = 10 }, { Stone = 9 }, 1).Stone == 1)

-- ---- from where ---------------------------------------------------------------------------------------------------
local function st(id, items) return { id = id, items = items } end
local function it(id, template, n) return { id = id, template = template, count = n } end
local old = { label = 'your base 2.7 km away', storages = {
    st('Refined', { it(1, 'Silicone', 18001), it(2, 'Plastone', 16296) }),
    st('Chest', { it(3, 'Silicone', 40), it(4, 'Stone', 9) }),
} }
local small = { label = 'Outpost', storages = { st('Box', { it(5, 'Silicone', 500) }) } }
local picks, found = M.pick({ small, old }, 'Silicone', 28)
check('pick: the base holding the most first, its biggest stack, in part', #picks == 1 and found == 28
    and picks[1].id == 1 and picks[1].count == 28 and picks[1].stack == 18001 and picks[1].base == old
    and picks[1].storage.id == 'Refined')
picks, found = M.pick({ st and { label = 'A', storages = { st('x', { it(7, 'Oil', 30), it(8, 'Oil', 50) }) } } }, 'Oil', 70)
check('pick: biggest stacks first, the last one in part', #picks == 2 and picks[1].id == 8 and picks[1].count == 50
    and picks[2].id == 7 and picks[2].count == 20 and found == 70)
picks, found = M.pick({ small, old }, 'Silicone', 20000)
check('pick: across bases when one is not enough, and the shortfall told', found == 18541 and #picks == 3
    and picks[3].base == small and picks[3].count == 500)
picks, found = M.pick({ old }, 'MelangeSpice', 42)
check('pick: nobody has it', #picks == 0 and found == 0)
picks = M.pick({ { label = 'A', storages = { st('x', { it(9, 'Oil', 0) }) } } }, 'Oil', 5)
check('pick: empty stacks are not taken', #picks == 0)

-- ---- to where -----------------------------------------------------------------------------------------------------
local stores = {
    { id = 'c1', slots = 20, items = { it(11, 'Plastone', 10849) } },
    { id = 'c2', slots = 20, items = {} },
    { id = 'c3', slots = 2, items = { it(12, 'Stone', 1), it(13, 'Iron', 1) } }, -- full: no slot, not holding it
    { id = 'c4', slots = 20, items = { it(14, 'Stone', 3414) } },
    { id = 'c5', slots = 20, items = { it(15, 'Plastone', 11250) } },
}
local d = M.destinations(stores, 'Plastone')
check('destinations: those holding it first (the most first), then by free slots; full ones left out',
    #d == 4 and d[1].id == 'c5' and d[2].id == 'c1' and d[3].id == 'c2' and d[4].id == 'c4')
d = M.destinations(stores, 'Silicone')
check('destinations: none holds it: the most free slots first (ties by id)', #d == 4 and d[1].id == 'c2'
    and d[2].id == 'c1' and d[3].id == 'c4' and d[4].id == 'c5')
d = M.destinations({ { id = 'full', slots = 1, items = { it(16, 'Silicone', 2) } } }, 'Silicone')
check('destinations: a full storage holding the item still takes it onto its stack', #d == 1)

-- a specialized storage (Ice and Blood) takes only some items: a destination only for what it holds already
local dstores = {
    { id = 'ammo', slots = 150, specialized = {}, items = { it(21, 'Darts', 40) } },
    { id = 'bin', slots = 150, specialized = {}, items = {} },
    { id = 'chest', slots = 20, items = {} },
}
d = M.destinations(dstores, 'Darts')
check('destinations: a specialized storage holding the item takes it first, an empty one never',
    #d == 2 and d[1].id == 'ammo' and d[2].id == 'chest')
d = M.destinations(dstores, 'Silicone')
check('destinations: a specialized storage not holding the item is left out', #d == 1 and d[1].id == 'chest')
d = M.loanDestinations(dstores, 'Silicone')
check('loan destinations: a specialized storage not holding the item is left out', #d == 1 and d[1].id == 'chest')
d = M.loanDestinations(dstores, 'Darts')
check('loan destinations: one holding the item comes after the storages without it', #d == 2 and d[1].id == 'chest' and d[2].id == 'ammo')

-- ---- telling the player -------------------------------------------------------------------------------------------
check('amounts written as the game does', M.amount(28) == '28' and M.amount(1800) == '1,800' and M.amount(1234567) == '1,234,567')
local text = M.message('Spice-Powered Generator', {
    { from = 'your base 2.7 km away', name = 'Silicone Block', count = 28 },
    { from = 'your base 2.7 km away', name = 'Spice Melange', count = 42 },
    { from = 'Outpost', name = 'Advanced Machinery', count = 1800 },
}, { 'Plastanium Ingot' })
check('message: one line per base, then what is lacking', text == 'Brought from your base 2.7 km away, for the '
    .. 'Spice-Powered Generator: 28 Silicone Block, 42 Spice Melange\nBrought from Outpost, for the Spice-Powered '
    .. 'Generator: 1,800 Advanced Machinery\nNot enough Plastanium Ingot in your other bases')
check('message: only a shortage', M.message('Wall', {}, { 'Plastone' }) == 'Not enough Plastone in your other bases')
check('base label: the console\'s name when given', M.baseLabel('Hagga Hold', 2734) == 'Hagga Hold')
check('base label: never renamed ("##Totem_Placeable"): how far', M.baseLabel('##Totem_Placeable', 2734)
    == 'your base 2.7 km away' and M.baseLabel('', 640.4) == 'your base 640 m away')

-- ---- one tick (M.tick) against a fake game side ---------------------------------------------------------------------
local nextAddr = 0
local function inv(label, items, slots)
    nextAddr = nextAddr + 1
    local a = nextAddr
    return { label = label, items = items or {}, slots = slots or 20, GetAddress = function() return a end }
end
-- The user's situation (live 2026-12-03): building the Spice-Powered Generator at the new base, the old base 2.7 km
-- away holding what is missing.
local function scene(o)
    o = o or {}
    local refined = inv('"Refined Resources"', { it(101, 'Silicone', 18001), it(102, 'Plastone', 16296) })
    local spice = inv('"Spice Melange"', { it(103, 'MelangeSpice', 6224) })
    local comps = inv('"Components"', { it(104, 'T6Machinery', 9903) })
    local chest = inv('Chest', { it(201, 'Silicone', 2), it(202, 'Plastone', 10849) })
    local function storage(i) return { id = i.label, inv = i, label = i.label, slots = i.slots, items = i.items } end
    local g = { brings = {}, shown = {}, refreshed = 0, basesRead = 0, warned = {}, logged = {} }
    g.target = o.target == nil and { pc = {}, pawn = {}, row = 'SpiceGenerator_Placeable', mode = M.PLACEABLES,
        totem = -7172321575859589813, inventories = {} } or o.target
    g.have = o.have or { T6RefinedResourceA = 199, T2MachineComponent = 1081, CobaltBar = 1201, Silicone = 2 }
    g.buildTarget = function() return g.target or nil end
    g.piece = function(row)
        if row == 'SpiceGenerator_Placeable' then
            return { name = 'Spice-Powered Generator', base = { CobaltBar = 220, MelangeSpice = 210, Silicone = 150,
                T2MachineComponent = 80, T6Machinery = 40, T6RefinedResourceA = 340 } }
        end
        if row == 'Wall' then return { name = 'Atreides Wall', base = { Plastone = 12 } } end
    end
    g.costMultiplier = function() return MULT end
    g.counts = function() return g.have end
    g.otherBases = function()
        g.basesRead = g.basesRead + 1
        if o.noBases then return {} end
        return { { totem = 7554225059888689570, name = '', distance = 2734,
            storages = { storage(refined), storage(spice), storage(comps) } } }
    end
    g.context = function() return o.ctx == nil and { stagingEntry = { dedicated = true } } or o.ctx or nil end
    g.opsFor = function() return {} end
    g.buildStorages = function() return { storage(chest) } end
    g.backpack = function() return inv('backpack') end
    g.itemName = function(t)
        return ({ Silicone = 'Silicone Block', MelangeSpice = 'Spice Melange', T6Machinery = 'Advanced Machinery',
            Plastone = 'Plastone' })[t] or t
    end
    g.catalogEntry = function() end
    g.items = function(_, i) return i.items end
    g.bring = function(_, src, n, from, dests, fallback, homes)
        g.brings[#g.brings + 1] = { id = src.id, n = n, stack = src.count, from = from, to = dests[1], homes = homes }
        if o.bring then return o.bring(src, n, from, dests, fallback) end
        return { got = n, to = dests[1], stuck = 0 }
    end
    g.refreshBuildCounts = function() g.refreshed = g.refreshed + 1 end
    g.showMessage = function(text) g.shown[#g.shown + 1] = text return true end
    g.log = function(text) g.logged[#g.logged + 1] = text end
    g.warn = function(text) g.warned[#g.warned + 1] = text end
    g.chest = chest
    return g
end
local CFG = { stock = 100, logMoves = true }
local T0 = 1764770000
local function tick(g, st, now) return M.tick(g, CFG, st, g.log, g.warn, now or T0) end

local g = scene({ target = false })
local st = M.newState()
check('tick: not building: nothing read or said', tick(g, st) == nil and g.basesRead == 0 and #g.brings == 0 and #g.shown == 0)

g, st = scene(), M.newState()
local said = tick(g, st)
check('tick: the generator\'s three missing items brought (by template), each split off the old base\'s stack',
    #g.brings == 3 and g.brings[1].id == 103 and g.brings[1].n == 42 and g.brings[2].id == 101 and g.brings[2].n == 28
    and g.brings[2].stack == 18001 and g.brings[3].id == 104 and g.brings[3].n == 8 and g.brings[2].to == g.chest)
check('tick: told what came from where, in one message', said == 'Brought from your base 2.7 km away, for the '
    .. 'Spice-Powered Generator: 42 Spice Melange, 28 Silicone Block, 8 Advanced Machinery' and #g.shown == 1)
check('tick: the build menu asked for fresh counts', g.refreshed == 1)
check('tick: the rest of a stack may go to the source base\'s other storages (homes), not its own again',
    #g.brings[2].homes == 2 and g.brings[2].homes[1] ~= g.brings[2].from and g.brings[2].homes[2] ~= g.brings[2].from)
check('tick: each stack logged with its source storage and where it went', #g.logged == 3
    and g.logged[2] == 'brought: 28 Silicone Block from your base 2.7 km away ("Refined Resources") to Chest, for the '
    .. 'Spice-Powered Generator')

-- free building (the world's multiplier is 0): the piece costs nothing, so nothing is brought and the bases aren't read
local free = scene()
free.costMultiplier = function() return 0 end
free.have = {}
free.basesRead = 0
check('tick: free building: nothing brought, said or read', tick(free, M.newState()) == nil and free.basesRead == 0
    and #free.brings == 0 and #free.shown == 0)

-- the game now counts enough: nothing more (the other bases aren't even read)
g.have = { T6RefinedResourceA = 199, T2MachineComponent = 1081, CobaltBar = 1201, Silicone = 30, MelangeSpice = 42,
    T6Machinery = 8 }
g.basesRead = 0
check('tick: enough now: nothing read or brought', tick(g, st, T0 + 1) == nil and g.basesRead == 0 and #g.brings == 3)

-- walls: 100 pieces' worth at 3 Plastone (12 x 0.2 = 2.4, rounded up); the other bases lack it: told once, then waits
g, st = scene({ target = { pc = {}, pawn = {}, row = 'Wall', mode = M.STRUCTURES, totem = 1, inventories = {} },
    have = { Plastone = 0 } }), M.newState()
local base = g.otherBases
g.otherBases = function() local b = base() b[1].storages = { b[1].storages[2] } return b end -- no Plastone there
said = tick(g, st)
check('tick: nothing to bring from: said once', said == 'Not enough Plastone in your other bases' and #g.brings == 0)
g.basesRead = 0
check('tick: then waits (no reading every 250 ms)', tick(g, st, T0 + 10) == nil and g.basesRead == 0)
check('tick: looked for again after 30 s, but not said again for 5 minutes', tick(g, st, T0 + 31) == nil
    and g.basesRead == 1 and #g.shown == 1)
check('tick: said again after 5 minutes', tick(g, st, T0 + 301) == 'Not enough Plastone in your other bases')

-- walls again, Plastone in the old base: brought up to 100 walls' worth (300), one split
g, st = scene({ target = { pc = {}, pawn = {}, row = 'Wall', mode = M.STRUCTURES, totem = 1, inventories = {} },
    have = { Plastone = 12 } }), M.newState()
tick(g, st)
check('tick: structures get the stock: 100 walls at 3 = 300, less the 12 there', #g.brings == 1 and g.brings[1].n == 288
    and g.brings[1].id == 102)

-- at most 3 stacks a tick; the rest next tick
g, st = scene({ target = { pc = {}, pawn = {}, row = 'Wall', mode = M.STRUCTURES, totem = 1, inventories = {} },
    have = { Plastone = 0 } }), M.newState()
local base2 = g.otherBases
g.otherBases = function()
    local b = base2()
    local small = {}
    for k = 1, 6 do small[k] = it(300 + k, 'Plastone', 50) end -- six stacks of 50 for the 300 wanted
    b[1].storages = { { id = 'x', inv = inv('x'), label = 'x', slots = 20, items = small } }
    return b
end
tick(g, st)
check('tick: at most 3 stacks a tick', #g.brings == 3)
tick(g, st, T0 + 1)
check('tick: the rest on the next tick', #g.brings == 6) -- the fake counts nothing new: wants the same again

-- a refused bring: logged, told once, waits 30 s
g, st = scene({ bring = function() return { got = 0, stuck = 0, why = 'no room in this base or your backpack' } end }), M.newState()
said = tick(g, st)
check('tick: refused: told why, one line for one reason', said == 'Could not bring Spice Melange, Silicone Block, '
    .. 'Advanced Machinery: no room in this base or your backpack' and #g.brings == 3
    and g.logged[1]:find('^FAILED to bring 42 Spice Melange'))
local n = #g.brings
tick(g, st, T0 + 5)
check('tick: a refused item waits 30 s', #g.brings - n <= 2) -- the other two may still go; not the refused one again
-- something stuck in the trading inventory counts as a failure, said so
g, st = scene({ bring = function() return { got = 0, stuck = 1, why = 'no room in this base or your backpack' } end }),
    M.newState()
said = tick(g, st)
check('tick: stuck in the trading inventory: a failure, said so', said:find('wait in your trading inventory', 1, true)
    and g.refreshed == 0)
-- some arrived but a stack is stuck: what arrived counts, the stuck one is said
g, st = scene({ bring = function(_, nn) return { got = nn, stuck = 1 } end }), M.newState()
said = tick(g, st)
check('tick: arrived and stuck: both said', said:find('^Brought from your base 2.7 km away') and
    said:find('wait in your trading inventory', 1, true) and g.refreshed == 1)

-- one base only: nothing said, waits
g, st = scene({ noBases = true }), M.newState()
check('tick: a single base: nothing said or brought', tick(g, st) == nil and #g.shown == 0 and #g.brings == 0)
g.basesRead = 0
tick(g, st, T0 + 5)
check('tick: ... and not looked for again at once', g.basesRead == 0)

-- no trading inventory: never through the backpack; warned
g, st = scene({ ctx = false }), M.newState()
check('tick: no trading inventory: nothing moved, a warning', tick(g, st) == nil and #g.brings == 0
    and g.warned[1]:find('trading inventory', 1, true))

-- ---- crafting: counted in the window, brought on order (the user's Healkit Mk6, live 2026-12-03) ---------------------
local HEAL = { recipe = 'T6_HealthPack_Channeled_4_Recipe', quality = 0 }
local HPER = { PlantFiber = 10, FremenComponent2 = 3, T3VendorComponent1 = 1 } -- one craft at the world's 0.5

-- which recipe the window shows
do
    local s0 = M.newState()
    M.recipeSelected(s0, HEAL)
    check('choice: any selection is the shown recipe', s0.recipe == HEAL)
    M.recipeSelected(s0, { recipe = 'None', quality = 0 })
    check('choice: none selected: no recipe', s0.recipe == nil)
end

-- the rules
local shown = M.shownCounts(HPER, { PlantFiber = 10, FremenComponent2 = 3 }, { PlantFiber = 10203, T3VendorComponent1 = 9772 })
check('shown counts: this base and the backpack plus the other bases', shown.PlantFiber == 10213 and shown.FremenComponent2 == 3
    and shown.T3VendorComponent1 == 9772)
check('max: the scarcest ingredient', M.maxCrafts(HPER, { PlantFiber = 100, FremenComponent2 = 9, T3VendorComponent1 = 50 }) == 3)
check('max: water too when the recipe needs some', M.maxCrafts(HPER, { PlantFiber = 100, FremenComponent2 = 30, T3VendorComponent1 = 50 },
    { need = 105, have = 400 }) == 3 and M.maxCrafts(HPER, { PlantFiber = 100, FremenComponent2 = 30, T3VendorComponent1 = 50 },
    { need = 105, have = 0 }) == 0)
local needs = M.orderNeeds(HPER, 3, { PlantFiber = 10, FremenComponent2 = 9 })
check('needs: three crafts beyond this base\'s storages', needs.PlantFiber == 20 and needs.FremenComponent2 == nil
    and needs.T3VendorComponent1 == 3)
local srcs = { { label = 'your base 2.7 km away', storages = {
    { id = 'raw', items = { it(1, 'PlantFiber', 10203), it(2, 'PlantFiber', 25) } },
    { id = 'comp', items = { it(3, 'T3VendorComponent1', 9772) } } } } }
local picks, total = M.lend(srcs, 'PlantFiber', 20)
check('lend: the smallest single stack that covers it', #picks == 1 and picks[1].id == 2 and total == 25)
picks, total = M.lend(srcs, 'PlantFiber', 9000)
check('lend: the big one when only it covers', #picks == 1 and picks[1].id == 1)
picks, total = M.lend(srcs, 'PlantFiber', 10220)
check('lend: biggest first until covered when none covers alone', #picks == 2 and picks[1].id == 1 and picks[2].id == 2 and total == 10228)
picks, total = M.lend(srcs, 'MelangeSpice', 5)
check('lend: nobody has it', #picks == 0 and total == 0)

-- a fake game: the new base (one Medium Storage Container), the old base (two storages), the window on Healkit Mk6
local function craftWorld(o)
    o = o or {}
    local g = { moves = {}, written = {}, redraws = 0, shownMsg = {}, logged = {}, warned = {} }
    local function inv(label, items, slots)
        return { label = label, slots = slots or 100, items = items or {}, GetAddress = function() return label end }
    end
    g.medium = inv('Medium', { it(10, 'PlantFiber', 10), it(11, 'FremenComponent2', 3) }, o.mediumSlots)
    g.raw = inv('"Raw Resources"', { it(1, 'PlantFiber', 10203) })
    g.comp = inv('"Components"', { it(3, 'T3VendorComponent1', 9772), it(4, 'FremenComponent2', 13405) })
    g.bp = inv('backpack', {})
    local function storage(i, base) return { id = i.label, inv = i, label = i.label, slots = i.slots, items = i.items, base = base } end
    g.cache = o.cache or { PlantFiber = 10, FremenComponent2 = 3, T3VendorComponent1 = 1 }
    g.idle = true
    g.window = (not o.noWindow) and { pc = {}, pawn = {}, totem = 'NEW', title = o.title or 'Healkit Mk6', shown = {},
        water = o.water or { need = 105, have = 315 }, comp = 'station' } or nil
    g.player = function() return {}, {} end
    g.craftWindow = function() return g.window end
    g.recipe = function(id, q)
        if id == HEAL.recipe and q == 0 then
            return { outcome = 'healthpack_channeled_4', base = { PlantFiber = 20, FremenComponent2 = 5, T3VendorComponent1 = 2 } }
        end
        if id == 'Other' then return { outcome = 'other', base = { Stone = 10 } } end
        if id == 'Fabric' then return { outcome = 'fabricthing', base = { FremenComponent2 = 10 } } end -- shares with Healkit
        if id == 'Fiber' then return { outcome = 'fiberthing', base = { PlantFiber = 60 } } end
        if id == 'Med' then return { outcome = 'medthing', base = { T3VendorComponent1 = 2 } } end
    end
    g.itemName = function(t)
        return ({ PlantFiber = 'Plant Fiber', FremenComponent2 = 'Micro-sandwich Fabric', T3VendorComponent1 = 'Off-world Medical Supplies',
            healthpack_channeled_4 = 'Healkit Mk6', other = 'Other Thing', fabricthing = 'Fabric Thing', fiberthing = 'Fiber Thing',
            medthing = 'Med Thing' })[t] or t
    end
    local TITLES = { ['Healkit Mk6'] = HEAL, ['Other Thing'] = { recipe = 'Other', quality = 0 },
        ['Fabric Thing'] = { recipe = 'Fabric', quality = 0 }, ['Fiber Thing'] = { recipe = 'Fiber', quality = 0 },
        ['Med Thing'] = { recipe = 'Med', quality = 0 } }
    g.recipeByTitle = function(title) return TITLES[title] end
    -- the station's recipes' ingredients (Copper Ingot: a recipe no base has anything for)
    g.stationIngredients = function()
        return { PlantFiber = true, FremenComponent2 = true, T3VendorComponent1 = true, Stone = true, CopperBar = true }
    end
    g.craftCountsMatch = function(counts)
        if o.cacheBroken then return nil end
        g.checks = (g.checks or 0) + 1
        for t, c in pairs(counts) do if (g.cache[t] or 0) ~= c then return false end end
        return true
    end
    g.craftingMultiplier = function() return o.craftMult or 0.5 end
    g.baseStorages = function(_, base)
        if base == 'NEW' then return { storage(g.medium, 'NEW') } end
        return {}
    end
    g.totalsOf = function(list)
        local t = {}
        for _, x in ipairs(list) do for _, y in ipairs(x.items) do t[y.template] = (t[y.template] or 0) + y.count end end
        return t
    end
    g.craftCounts = function() return g.totalsOf({ storage(g.medium), storage(g.bp) }) end
    g.otherBases = function()
        g.basesRead = (g.basesRead or 0) + 1
        return { { totem = 'OLD', name = '', distance = 2734, storages = { storage(g.raw, 'OLD'), storage(g.comp, 'OLD') } } }
    end
    g.otherTotals = function(pawn, here)
        local b = g.otherBases(pawn, here)
        local all = {}
        for _, x in ipairs(b) do for _, y in ipairs(x.storages) do all[#all + 1] = y end end
        return g.totalsOf(all), b
    end
    g.craftCacheCounts = function() if o.cacheBroken then return nil, 'not as known' end return g.cache end
    g.craftCacheDescribe = function() return 'THE TABLE' end
    g.setCraftCounts = function(c)
        g.written[#g.written + 1] = c
        if o.refuseWrite then return nil, 'bad free list' end -- the table refused (craftcache.lua's layout checks)
        local missing, n = {}, 0
        for t, v in pairs(c) do
            if o.noRoomFor == t then missing[#missing + 1] = t
            elseif g.cache[t] == nil and v == 0 then -- as the real one: no entry added for a zero
            elseif g.cache[t] ~= v then g.cache[t] = v n = n + 1 end
        end
        return n, missing
    end
    g.craftAmountDialogOpen = function() return g.dialog == true end
    g.craftAllowed = function() return g.allowed ~= false end
    g.dialog = o.dialog
    g.redrawCrafting = function() g.redraws = g.redraws + 1 return true end
    g.stationIdle = function(comp) g.idleAsked = comp return g.idle end
    g.context = function() return {} end
    g.items = function(_, i) return i.items end
    local function where(id)
        for _, i in ipairs({ g.medium, g.raw, g.comp, g.bp }) do
            for k, x in ipairs(i.items) do if x.id == id then return i, k end end
        end
    end
    -- as the game: a stack moved where its item is merges with it (the moved one's id kept, live 2026-12-03;
    -- o.mergeKeepsOld: the other way round)
    g.move = function(_, id, to)
        g.moves[#g.moves + 1] = id .. '>' .. to.label
        if o.refuse and o.refuse[to.label] then return false end
        local from, k = where(id)
        if not from then return false end
        local moving = from.items[k]
        for j, x in ipairs(to.items) do
            if x.template == moving.template and x ~= moving then
                table.remove(from.items, k)
                if o.mergeKeepsOld then
                    x.count = x.count + moving.count
                else
                    moving.count = moving.count + x.count
                    to.items[j] = moving
                end
                return true
            end
        end
        if #to.items >= to.slots then return false end
        table.insert(to.items, table.remove(from.items, k))
        return true
    end
    -- a split home through staging (G.bring): n of the stack go to the first of dests (merged there), the rest stays
    g.opsFor = function() return { staging = true } end
    g.splits = 0
    g.bring = function(_, src, n, fromInv, dests)
        g.splits = g.splits + 1
        local _, k = where(src.id)
        local x = fromInv.items[k]
        if not x or x.id ~= src.id or x.count < n then return { got = 0, stuck = 0 } end
        local to = dests[1]
        x.count = x.count - n
        for _, y in ipairs(to.items) do
            if y.template == x.template then
                y.count = y.count + n
                return { got = n, stuck = 0 }
            end
        end
        to.items[#to.items + 1] = it(900 + g.splits, x.template, n)
        return { got = n, stuck = 0 }
    end
    g.showMessage = function(text) g.shownMsg[#g.shownMsg + 1] = text return true end
    g.log = function(t) g.logged[#g.logged + 1] = t end
    g.warn = function(t) g.warned[#g.warned + 1] = t end
    g.itemDb = function(_, id) return string.format('d%d', id) end
    local KEYS = { Medium = 'a1', ['"Raw Resources"'] = 'a2', ['"Components"'] = 'a3', backpack = 'a4' }
    g.inventoryKey = function(i) return KEYS[i.label] or 'ff' end
    g.saved = {}
    g.io = { save = function(text) g.saved[#g.saved + 1] = text g.file = text return true end }
    return g
end
local CCFG = { build = true, craft = true, stock = 100, logMoves = true }
local function craftState(g0) local s0 = M.newState() s0.recipe = HEAL s0.tickNo = 1 s0.io = g0 and g0.io return s0 end
local function ctick(g0, st0, n0)
    for _ = 1, n0 or 1 do st0.tickNo = st0.tickNo + 1 M.craftTick(g0, CCFG, st0, g0.log, g0.warn, T0) end
end
local function count(i, t) local n = 0 for _, x in ipairs(i.items) do if x.template == t then n = n + x.count end end return n end

-- the window counts every base
g, st = craftWorld(), craftState()
ctick(g, st)
check('window: counts this base and the others together', g.cache.PlantFiber == 10213 and g.cache.FremenComponent2 == 13408
    and g.cache.T3VendorComponent1 == 9772)
check('window: re-read once written, nothing moved yet', g.redraws == 1 and #g.moves == 0)
ctick(g, st)
check('window: nothing written or re-read while right', #g.written == 1 and g.redraws == 1)
g.cache.PlantFiber = 10203 -- the game's own update: put right on the next count tick
ctick(g, st, 2)
check('window: put right after the game changes it', g.cache.PlantFiber == 10213 and g.redraws == 2)

-- lending ahead: after a second on the recipe, what this base lacks for the most the window allows
g, st = craftWorld(), craftState()
ctick(g, st, 2)
check('lend ahead: nothing while the recipe was just shown (browsing)', #g.moves == 0)
ctick(g, st, 3)
-- water 315 / 105 = 3 crafts: 30 Plant Fiber (10 here), 9 Fabric (3 here), 3 Medical (none here)
check('lend ahead: after a second, the stacks for the most the window allows (3, by water)', #st.loans == 3
    and count(g.medium, 'PlantFiber') == 10213 and count(g.medium, 'T3VendorComponent1') == 9772 and count(g.medium, 'FremenComponent2') == 13408)
check('lend ahead: the counts stay right (the total didn\'t change)', g.cache.PlantFiber == 10213)
local moves = #g.moves
ctick(g, st, 4)
check('lend ahead: once per recipe', #g.moves == moves)
-- the counts never show a lent stack twice (here, and in a stale reading of the other bases: the "jumping" on recipes
-- this base can't pay for, live 2026-12-03)
do
    local g1, s1 = craftWorld(), craftState()
    local worst = 0
    for _ = 1, 12 do
        ctick(g1, s1)
        worst = math.max(worst, g1.cache.PlantFiber or 0)
    end
    check('lend ahead: no lent stack counted twice at any tick', #s1.loans == 3 and worst == 10213)
    M.recipeSelected(s1, { recipe = 'Other', quality = 0 })
    g1.window.title = 'Other Thing'
    local low = math.huge
    M.recipeSelected(s1, HEAL)
    g1.window.title = 'Healkit Mk6'
    for _ = 1, 12 do
        ctick(g1, s1)
        low = math.min(low, g1.cache.PlantFiber or 0)
    end
    check('returns and lends again: never counted short either', low == 10213)
end
-- the player crafts 3 (by keys: nothing tells the mod), the station works, then the player picks another recipe
for _, x in ipairs(g.medium.items) do -- (the lent stacks merged with the base's own: used from them)
    if x.id == 1 then x.count = x.count - 20 elseif x.id == 3 then x.count = x.count - 3 elseif x.id == 4 then x.count = x.count - 6 end
end
M.recipeSelected(st, { recipe = 'Other', quality = 0 })
g.window.title = 'Other Thing'
local movesBefore = #g.moves
ctick(g, st, 6)
check('loans: kept while the window stays open, another recipe shown (nothing moved)', #st.loans == 3 and #g.moves == movesBefore)
g.window, g.idle = nil, false
ctick(g, st)
check('loans: kept while the station is busy, after the window closed', #st.loans == 3 and g.idleAsked == 'station')
g.idle = true
ctick(g, st)
check('loans: home once the window closed and the station is idle', #st.loans == 0 and count(g.raw, 'PlantFiber') == 10183
    and count(g.comp, 'T3VendorComponent1') == 9769 and count(g.comp, 'FremenComponent2') == 13399 and count(g.medium, 'PlantFiber') == 10)

-- switching to a recipe that uses what is lent moves nothing; one that needs something new lends only that
g, st = craftWorld(), craftState()
ctick(g, st, 5)
local m0 = #g.moves
M.recipeSelected(st, { recipe = 'Fabric', quality = 0 })
g.window.title = 'Fabric Thing'
ctick(g, st, 6)
check('sharing: a recipe using the lent Fabric moves nothing', #g.moves == m0 and #st.loans == 3)
M.recipeSelected(st, HEAL)
g.window.title = 'Healkit Mk6'
ctick(g, st, 6)
check('sharing: back to the first recipe: nothing moved either', #g.moves == m0)

-- no room in this base: the lent stacks the shown recipe doesn't use go home first
g, st = craftWorld({ mediumSlots = 3 }), craftState()
g.raw.items[#g.raw.items + 1] = it(5, 'Stone', 500)
st.recipe = { recipe = 'Med', quality = 0 }
g.window.title = 'Med Thing'
ctick(g, st, 5)
check('room: the Medical lent (the base now full)', #st.loans == 1 and #g.medium.items == 3)
M.recipeSelected(st, { recipe = 'Other', quality = 0 })
g.window.title = 'Other Thing'
ctick(g, st, 5)
check('room: the Medical went home to make room for the Stone', #st.loans == 1 and count(g.comp, 'T3VendorComponent1') == 9772
    and count(g.medium, 'Stone') == 500 and st.loans[1].template == 'Stone')

-- another base's window: the loans of the first base go home
g, st = craftWorld(), craftState()
ctick(g, st, 5)
g.window.totem = 'THIRD'
ctick(g, st)
check('another base\'s window: the loans go home', #st.loans == 0 and count(g.comp, 'T3VendorComponent1') == 9772)

-- just before the game draws a newly selected recipe: its counts written, no redraw (the game draws next)
g, st = craftWorld(), craftState()
g.cache = { PlantFiber = 10, FremenComponent2 = 3 } -- no entry yet for the Medical (this base has none)
M.craftBefore(g, CCFG, st, HEAL)
check('craftBefore: the new recipe\'s counts written before the draw, without a redraw', g.cache.T3VendorComponent1 == 9772
    and g.cache.PlantFiber == 10213 and g.redraws == 0)
M.craftBefore(g, CCFG, st, { recipe = 'None', quality = 0 })
check('craftBefore: none selected: nothing', g.redraws == 0)

-- right after the game draws a new recipe: the counts in the same frame (no tick needed)
g, st = craftWorld(), craftState()
M.craftNow(g, CCFG, st, g.log, g.warn)
check('craftNow: the counts set at once, the window re-read', g.cache.PlantFiber == 10213 and g.redraws == 1 and #g.moves == 0)
M.craftNow(g, { craft = false }, st, g.log, g.warn)
check('craftNow: switched off: nothing', g.redraws == 1)

-- no selection seen (the window already on the recipe when the mod looked; clicking it again sends nothing): found
-- by the window's title, counted and lent as usual
g, st = craftWorld(), craftState()
st.recipe = nil
ctick(g, st, 5)
check('no selection seen: the recipe found by the title, counted and lent', g.cache.PlantFiber == 10213 and #st.loans == 3)

-- the game's own updates land a moment after the items change (the mod's moves, a craft), as changes on top of the
-- counts set (a lent stack counted twice, live 2026-12-03): seen every frame and the counts set again from the bases
g, st = craftWorld(), craftState()
ctick(g, st, 5)
check('watch: on while the window is shown', st.view ~= nil and #st.loans == 3)
g.cache.PlantFiber = g.cache.PlantFiber + 10203 -- the game's update for the lent Plant Fiber, on top
local r0 = g.redraws
M.watchTick(g, st)
check('watch: the doubled count put back in the frame it landed', g.cache.PlantFiber == 10213 and g.redraws == r0 + 1)
local w0 = #g.written
M.watchTick(g, st)
check('watch: nothing written or redrawn when right', g.redraws == r0 + 1 and #g.written == w0)
-- a craft: 20 Plant Fiber used here, and the game's update lands: the counts follow the real change
for _, x in ipairs(g.medium.items) do if x.id == 1 then x.count = x.count - 20 end end
g.cache.PlantFiber = g.cache.PlantFiber - 20
M.watchTick(g, st)
check('watch: a real change (a craft) followed, not undone', g.cache.PlantFiber == 10193 and g.redraws == r0 + 1)
check('window: the station\'s other ingredients counted too (the list judges every recipe)', g.cache.CopperBar == nil
    and (g.cache.Stone or 0) == 0 and g.written[1].Stone == 0 and g.written[1].CopperBar == 0)
g.window = nil
ctick(g, st)
check('watch: off once the window is gone', st.view == nil)

-- merging: the base's own stack of a lent item stays in the base (468 lent Coolers took the base's own 5 home, live)
g = craftWorld()
st = craftState(g)
ctick(g, st, 5) -- the Medium holds the base's own 10 Plant Fiber and 3 Fabric: the lent stacks merge with them
check('merge: the lent stacks merged with the base\'s own, and their part recorded', #st.loans == 3 and (function()
    for _, l in ipairs(st.loans) do
        if l.template == 'PlantFiber' and l.keep ~= 10 then return false end
        if l.template == 'FremenComponent2' and l.keep ~= 3 then return false end
        if l.template == 'T3VendorComponent1' and (l.keep or 0) ~= 0 then return false end
    end
    return true
end)() and (function()
    local own = 0
    for _, r in ipairs(M.parseLoans(g.file)) do own = own + r.keep end
    return own == 13 -- the records carry it (a crash then keeps the base's own too)
end)())
for _, x in ipairs(g.medium.items) do if x.template == 'PlantFiber' then x.count = x.count - 20 end end -- a craft used 20
g.window = nil
ctick(g, st)
check('merge: home goes only what was lent less what was used; the base keeps its own', #st.loans == 0
    and count(g.medium, 'PlantFiber') == 10 and count(g.raw, 'PlantFiber') == 10183
    and count(g.medium, 'FremenComponent2') == 3 and count(g.comp, 'FremenComponent2') == 13405
    and count(g.medium, 'T3VendorComponent1') == 0 and count(g.comp, 'T3VendorComponent1') == 9772)
check('merge: the merged ones split home (two), the other moved whole', g.splits == 2)

-- the other way round (the base's stack keeps its id): found by its growth, the loan follows it
g, st = craftWorld({ mergeKeepsOld = true }), craftState()
ctick(g, st, 5)
g.window = nil
ctick(g, st)
check('merge into the base\'s stack: still only the lent part goes home', #st.loans == 0 and count(g.medium, 'PlantFiber') == 10
    and count(g.raw, 'PlantFiber') == 10203 and count(g.medium, 'FremenComponent2') == 3)

-- crafts used more than was lent: nothing to send home, the base's own rest stays
g, st = craftWorld(), craftState()
ctick(g, st, 5)
for _, x in ipairs(g.medium.items) do if x.template == 'PlantFiber' then x.count = 6 end end
g.window = nil
ctick(g, st)
check('used up: nothing goes home, the loan dropped', #st.loans == 0 and count(g.medium, 'PlantFiber') == 6
    and count(g.raw, 'PlantFiber') == 0)

-- a storage without the item is preferred: no merge
g, st = craftWorld(), craftState()
g.spare = { label = 'Spare', slots = 100, items = {}, GetAddress = function() return 'Spare' end }
local baseStorages0 = g.baseStorages
g.baseStorages = function(pawn, base)
    local list = baseStorages0(pawn, base)
    if base == 'NEW' then list[#list + 1] = { id = 'Spare', inv = g.spare, label = 'Spare', slots = 100, items = g.spare.items } end
    return list
end
ctick(g, st, 5)
check('no merge: the lent stacks went where the item wasn\'t', count(g.spare, 'PlantFiber') == 10203 and count(g.medium, 'PlantFiber') == 10
    and (function() for _, l in ipairs(st.loans) do if (l.keep or 0) ~= 0 then return false end end return true end)())

-- at most two splits a tick (each is player actions; more than 10 in a frame gets the player kicked)
g, st = craftWorld(), craftState()
g.medium.items[#g.medium.items + 1] = it(12, 'T3VendorComponent1', 1)
ctick(g, st, 5)
g.window = nil
ctick(g, st)
check('splits: two in the first tick, the third in the next', g.splits == 2 and #st.loans == 1)
ctick(g, st)
check('splits: all home after', g.splits == 3 and #st.loans == 0 and count(g.medium, 'T3VendorComponent1') == 1)

-- loans are recorded before they move, and the record cleared once they are home
g = craftWorld()
st = craftState(g)
ctick(g, st, 5)
local recorded = M.parseLoans(g.file)
check('records: each lent stack recorded with its storage and base', #recorded == 3 and recorded[1].originBase == 'OLD'
    and recorded[1].base == 'NEW' and recorded[1].origin ~= nil)
check('records: written before the move (a record exists at the first move)', (function()
    local firstWithLoan
    for _, t in ipairs(g.saved) do if t ~= '' then firstWithLoan = t break end end
    return firstWithLoan and #M.parseLoans(firstWithLoan) == 1
end)())
g.window = nil
ctick(g, st)
check('records: cleared once home', g.file == '' and #st.loans == 0)

-- a crash with loans out: the next session sends them home (found by database id), its own storage first
g = craftWorld()
g.raw.items, g.comp.items = {}, {}
g.medium.items[#g.medium.items + 1] = it(1, 'PlantFiber', 10203) -- lent before the crash, still here
g.medium.items[#g.medium.items + 1] = it(3, 'T3VendorComponent1', 9772)
g.window = nil
st = craftState(g)
st.pending = M.parseLoans('d1 a2 OLD NEW\nd3 a3 OLD NEW\nd99 ee OLD NEW\n')
g.baseStorages = function(_, base)
    if base == 'NEW' then return { { id = 'Medium', inv = g.medium, label = 'Medium', slots = 100, items = g.medium.items } } end
    if base == 'OLD' then return { { id = 'comp', inv = g.comp, label = 'comp', slots = 100, items = g.comp.items },
        { id = 'raw', inv = g.raw, label = 'raw', slots = 100, items = g.raw.items } } end
    return {}
end
ctick(g, st)
check('recovery: stacks lent before a crash went home, each to its own storage', count(g.raw, 'PlantFiber') == 10203
    and count(g.comp, 'T3VendorComponent1') == 9772 and count(g.medium, 'PlantFiber') == 10)
check('recovery: a record whose stack is gone is dropped; the file emptied', #st.pending == 0 and g.file == '')
-- not while a crafting window is open (its own loans may be among them)
g = craftWorld()
g.medium.items[#g.medium.items + 1] = it(1, 'PlantFiber', 10203)
g.raw.items = {}
st = craftState(g)
st.pending = M.parseLoans('d1 a2 OLD NEW\n')
ctick(g, st)
check('recovery: waits while a crafting window is open', #st.pending == 1)
check('records format round trip', (function()
    local t = M.serializeLoans({ { db = 'ab12', origin = 'ff00', originBase = 7554225059888689570, base = -7172321575859589813, keep = 5 } })
    local r = M.parseLoans(t)[1]
    return r.db == 'ab12' and r.origin == 'ff00' and r.originBase == 7554225059888689570 and r.base == -7172321575859589813
        and r.keep == 5 and M.parseLoans('ab12 ff00 1 2\n')[1].keep == 0
end)())
-- an earlier session's loan merged with the base's own: only the lent part goes home
g = craftWorld()
g.raw.items = {}
g.medium.items = { it(1, 'PlantFiber', 10213), it(11, 'FremenComponent2', 3) }
g.window = nil
st = craftState(g)
st.pending = M.parseLoans('d1 a2 OLD NEW 10\n')
g.baseStorages = function(_, base)
    if base == 'NEW' then return { { id = 'Medium', inv = g.medium, label = 'Medium', slots = 100, items = g.medium.items } } end
    if base == 'OLD' then return { { id = 'raw', inv = g.raw, label = 'raw', slots = 100, items = g.raw.items } } end
    return {}
end
ctick(g, st)
check('recovery: a merged loan sends home only its lent part', #st.pending == 0 and count(g.raw, 'PlantFiber') == 10203
    and count(g.medium, 'PlantFiber') == 10)

-- the window closed: loans home
g, st = craftWorld(), craftState()
ctick(g, st, 5)
check('closed: lent first', #st.loans == 3)
g.window = nil
ctick(g, st)
check('closed: all home', #st.loans == 0 and count(g.medium, 'T3VendorComponent1') == 0 and count(g.comp, 'T3VendorComponent1') == 9772)

-- the craft amount box opened at once: lent without waiting
g, st = craftWorld(), craftState()
ctick(g, st)
g.dialog = true
ctick(g, st)
check('amount box: lent at once when it opens', #st.loans == 3)
check('amount box: the window not re-read while it is open', (function() local r0 = g.redraws g.cache.PlantFiber = 5 ctick(g, st, 2) return g.redraws == r0 end)())

-- a click lends at once
g, st = craftWorld(), craftState()
ctick(g, st)
M.order(g, CCFG, st, g.log, g.warn, T0)
check('click: lent at once', #st.loans == 3 and st.lentFor == HEAL.recipe .. '#0')
M.order(g, CCFG, st, g.log, g.warn, T0)
check('click: not twice', #st.loans == 3)

-- the game blocks the recipe for another reason (a unique schematic's charges): nothing lent
g, st = craftWorld(), craftState()
g.allowed = false
ctick(g, st, 6)
check('blocked by the game: nothing lent, the counts still shown', #st.loans == 0 and #g.moves == 0 and g.cache.PlantFiber == 10213)

-- nothing to craft: nothing lent
g, st = craftWorld({ water = { need = 105, have = 50 } }), craftState()
ctick(g, st, 6)
check('no water for even one: nothing lent', #st.loans == 0 and #g.moves == 0)

-- free crafting (the world's CraftingCost is 0): a craft costs nothing, so nothing is lent
g, st = craftWorld({ craftMult = 0 }), craftState()
ctick(g, st, 6)
check('free crafting: nothing lent', #st.loans == 0 and #g.moves == 0)

-- no room in this base: said, nothing broken
g, st = craftWorld({ mediumSlots = 2 }), craftState()
ctick(g, st, 6)
check('no room here: what merges with the base\'s own is lent, the rest said once', #st.loans == 2 and g.warned[1]
    and g.warned[1]:find('no room in this base to bring Off%-world Medical Supplies'))

-- other windows and switches
g, st = craftWorld({ title = 'Healkit Mk5' }), craftState()
ctick(g, st, 6)
check('a title matching no recipe of the station: nothing written or lent', #g.written == 0 and #g.moves == 0)
g, st = craftWorld({ cacheBroken = true }), craftState()
ctick(g, st, 2)
check('counts not readable (a game update): nothing written, said', #g.written == 0 and #g.warned >= 1)
g, st = craftWorld(), craftState()
for _ = 1, 6 do st.tickNo = st.tickNo + 1 M.craftTick(g, { craft = false }, st, g.log, g.warn, T0) end
check('switched off: nothing written or lent', #g.written == 0 and #g.moves == 0)
g, st = craftWorld({ noRoomFor = 'T3VendorComponent1' }), craftState()
ctick(g, st, 3)
check('an item with no room in the counts re-reads nothing more (no flicker)', g.redraws == 1
    and g.warned[1] == 'the crafting window has no room to count T3VendorComponent1')

-- a refused table is said each time the window opens, with the table as it is, not only the first time
g, st = craftWorld({ refuseWrite = true }), craftState()
M.craftBefore(g, CCFG, st, HEAL) -- the pre-hook's own write says nothing (its warn is the silent one)
check('refused write: the pre-hook says nothing', #g.warned == 0)
ctick(g, st, 3)
check('refused write: said once with the reason, its number and the table', #g.warned == 1
    and g.warned[1]:find('could not be written (bad free list), refusal 1 this session: THE TABLE', 1, true))
check('refused write: nothing lent while it is refused', #g.moves == 0)
local openWindow = g.window
g.window = nil
ctick(g, st)
g.window = openWindow
ctick(g, st, 2)
check('refused write: said again when the window opens again', #g.warned == 2
    and g.warned[2]:find('refusal 2 this session: THE TABLE', 1, true))

-- the player's own chests (`own`: named for nothing in the game) are no place to put a brought or a lent stack, even one holding it
local mine = {
    { id = 'mine', slots = 50, own = true, items = { it(31, 'Plastone', 9000) } },
    { id = 'plain', slots = 20, items = {} },
}
d = M.destinations(mine, 'Plastone')
check('destinations: a chest of the player\'s own is left out, holding the item or not', #d == 1 and d[1].id == 'plain')
d = M.loanDestinations(mine, 'Plastone')
check('loan destinations: ... and so is it for a lent stack', #d == 1 and d[1].id == 'plain')
d = M.loanDestinations({ { id = 'mine', slots = 50, own = true, items = {} }, { id = 'plain', slots = 20, items = {} } }, 'Silicone')
check('loan destinations: an empty chest of the player\'s own too', #d == 1 and d[1].id == 'plain')

print(string.format('supply_test: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
