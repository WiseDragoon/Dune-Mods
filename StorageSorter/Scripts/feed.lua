-- Storage Sorter: feeding the base's machines and sending its scrap to a Trash Bin (pure Lua; tests/feed_test.lua).
-- The user, 2026-12-06: each kind of generator gets what it burns from the base's storage whenever its own storage
-- isn't full; deathstills get corpses; scrap goes into a Trash Bin, which recycles it when the player is close.
-- The user, 2026-12-11: "refill generators" also fills the Portals mod's Portal Console with Spice Residue, its fuel.
--
-- A generator's storage is a plain 5-slot inventory (m_ContainerInventoryComponent: the Directional Wind Turbine's holds
-- 100 volume, the Large Windtrap's 25, live 2026-12-06), so it is filled with the sorter's own moves: what fits, split
-- off a storage's stack and merged onto the machine's. The game checks room in double precision on the float sizes
-- (MODDING-NOTES, "The volume check"): 499 Industrial-grade Lubricant (0.2000000030 each) fill a turbine's 100, 500
-- don't. A deathstill has no storage: it takes one corpse at a time from the player's inventory (main.lua).
local F = {}

-- Each machine (its row) and what it burns, best first ("Best quality first"; off: the other way round). cooler: under
-- its own setting ("Refill cooling systems"), not "Refill generators".
F.MACHINES = {
    WindTurbineOmnidirectional_Placeable = { label = 'Wind Turbine Omnidirectional', fuels = { 'WindTurbineLubricant1' } },
    WindTurbineDirectional_Placeable = { label = 'Wind Turbine Directional', fuels = { 'WindTurbineLubricant2' } },
    Windtrap_Placeable = { label = 'Windtrap', fuels = { 'WindTrapFilter2', 'WindTrapFilter1' } },           -- Standard, Makeshift
    LargeWindtrap_Placeable = { label = 'Large Windtrap', fuels = { 'WindTrapFilter4', 'WindTrapFilter3' } }, -- Advanced Particulate, Particulate
    Generator_Placeable = { label = 'Fuel-Powered Generator', fuels = { 'Oil' } },                         -- Fuel Cell
    SpiceGenerator_Placeable = { label = 'Spice-Powered Generator', fuels = { 'SpicedFuelCell' } },        -- Spice-infused Fuel Cell
    IsotopeGenerator_Placeable = { label = 'Isotope Generator', fuels = { 'IsotopeFuel' } },               -- 5 slots, 100 volume
    SuperCooler_Placeable = { label = 'Industrial Cooling System', fuels = { 'ProcessedIce' }, cooler = true }, -- 5 slots, 25
    -- the Portals mod's console (a WiseCore piece on a Small Storage Container: its building type is its own row); its
    -- storage takes only Spice Residue, the portals' fuel. A base without the mod has none, so nothing is fed.
    WC_PortalConsole = { label = 'Portal Console', fuels = { 'SpiceResidue' } },
}

-- The rows to feed: the generators' (wind turbines, windtraps, generators, Portal Consoles) and/or the cooling systems'.
function F.rows(generators, coolers)
    local rows = {}
    for row, m in pairs(F.MACHINES) do
        if (m.cooler and coolers) or (not m.cooler and generators) then rows[row] = m end
    end
    return rows
end

F.CORPSE = 'Corpse'

-- The user's scrap list (the game tags exactly these Items.Recyclables.1-12).
F.SCRAP = {
    ScrapAluminum = true, ScrapDuraluminum = true, ScrapIron = true, ScrapSteel = true, ChromiumScraps = true,
    RecyclableComponents4 = true, -- Scrap Textile Shipment
    RecyclableComponents3 = true, -- Scrap Military Cache
    SalvagedPlastic = true,
    RecyclableComponents1 = true, -- Scrap Specialty Kit
    RecyclableComponents5 = true, -- Scrap Service Parts
    RecyclableComponents2 = true, -- Scrap Machinery
    ScrapPlastanium = true,
}

-- What a machine of `row` burns, in the order to feed it (nil: not a machine we feed).
function F.fuels(row, bestFirst)
    local m = F.MACHINES[row]
    if not m then return nil end
    if bestFirst then return m.fuels end
    local list = {}
    for i = #m.fuels, 1, -1 do list[#list + 1] = m.fuels[i] end
    return list
end

local function used(s, catalog)
    local v = 0
    for _, it in ipairs(s.items) do
        local c = catalog[it.template]
        v = v + it.count * (c and c.size or 0)
    end
    return v
end

-- How many of `template` fit in s: its volume as the game checks it (doubles), onto its stack of the item while that has
-- room (catalog's `stack`: most per slot), else into a free slot. `usedVolume`: s's volume in use. 0 if none.
local function room(s, template, catalog, usedVolume)
    local c = catalog[template]
    local size, limit = c and c.size, c and c.stack or math.huge
    local cap = s.volume or 0
    if cap <= 0 or not size or size <= 0 then return 0 end
    local n = math.floor((cap - usedVolume) / size)
    while n > 0 and usedVolume + n * size > cap do n = n - 1 end
    if n <= 0 then return 0 end
    local onto = 0
    for _, it in ipairs(s.items) do
        if it.template == template then onto = math.max(onto, limit - it.count) end
    end
    if onto > 0 then return math.min(n, onto) end
    if #s.items >= (s.slots or 0) then return 0 end
    return math.min(n, limit)
end

-- The stacks of `template` the storages hold, to take from: outputs first (they are emptied anyway), then the smallest
-- stacks (a storage's last few go first). Each { s, it, left }.
local function sources(storages, template)
    local list = {}
    for _, s in ipairs(storages) do
        for _, it in ipairs(s.items) do
            if it.template == template and it.count > 0 then list[#list + 1] = { s = s, it = it, left = it.count } end
        end
    end
    table.sort(list, function(a, b)
        local ao, bo = a.s.kind == 'output', b.s.kind == 'output'
        if ao ~= bo then return ao end
        if a.left ~= b.left then return a.left < b.left end
        return a.it.id < b.it.id
    end)
    return list
end

-- Moves `want` of what pool's stacks hold into target, as moves; takes them from the pool. Returns the moves.
local function take(pool, template, want, target, moves)
    for _, src in ipairs(pool) do
        if want <= 0 then break end
        if src.left > 0 then
            local n = math.min(src.left, want)
            -- all that is left of the stack by then (moves run in order) goes whole: the game splits off only a part
            moves[#moves + 1] = { id = src.it.id, template = template, count = n, from = src.s.id, to = target.id,
                partial = n < src.left }
            src.left, want = src.left - n, want - n
        end
    end
end

-- The moves that fill the machines from the storages. machines = { { id, row, slots, volume, items } }; storages =
-- the base's storages as plan.lua takes them ({ id, kind, items = { { id, template, count } } }); catalog[template] =
-- { size, stack }; avoid[template][machine id] = true for a refused move (main.lua). Every machine is filled with its
-- best fuel the storages hold (bestFirst), then the next, to the brim. `except` ({ [template] = true }): items not taken from the
-- storages, because they are sent to a Trash Bin in the same round (a fuel on a Trash chest: the trash wins).
function F.feedMoves(machines, storages, catalog, bestFirst, avoid, except)
    local moves, pools = {}, {}
    avoid = avoid or {}
    except = except or {}
    for _, m in ipairs(machines) do
        local items = {}
        for i, it in ipairs(m.items) do items[i] = { template = it.template, count = it.count } end
        local state = { id = m.id, slots = m.slots, volume = m.volume, items = items }
        for _, template in ipairs(F.fuels(m.row, bestFirst) or {}) do
            if catalog[template] and not except[template] and not (avoid[template] and avoid[template][m.id]) then
                pools[template] = pools[template] or sources(storages, template)
                local n = room(state, template, catalog, used(state, catalog))
                local before = #moves
                take(pools[template], template, n, m, moves)
                local got = 0
                for i = before + 1, #moves do got = got + moves[i].count end
                if got > 0 then
                    local onto
                    for _, it in ipairs(items) do if it.template == template then onto = it break end end
                    if onto then onto.count = onto.count + got else items[#items + 1] = { template = template, count = got } end
                end
            end
        end
    end
    return moves
end

-- The bin to send scrap to: of the base's closed bins, the one with a Recycler nearest it (bins = { { id, open,
-- nearest = dist in cm to its base's nearest Recycler, or nil } }), else any closed one. nil if none.
function F.scrapBin(bins)
    local best
    for _, b in ipairs(bins) do
        if not b.open then
            local d = b.nearest or math.huge
            if not best or d < (best.nearest or math.huge) then best = b end
        end
    end
    return best
end

-- The moves that send what the storages hold of the `wanted` items ({ [template] = true }: the scrap by default, or the
-- scrap and the Trash chests' items: lists.trashSet) into bin ({ id, slots, volume, items }), as much as fits, whole stacks
-- where they fit, else what fits of them.
function F.scrapMoves(bin, storages, catalog, avoid, wanted)
    local moves = {}
    if not bin then return moves end
    avoid = avoid or {}
    wanted = wanted or F.SCRAP
    local state = { id = bin.id, slots = bin.slots, volume = bin.volume, items = {} }
    for i, it in ipairs(bin.items) do state.items[i] = { template = it.template, count = it.count } end
    for _, s in ipairs(storages) do
        if s.id ~= bin.id then
            for _, it in ipairs(s.items) do
                if wanted[it.template] and catalog[it.template] and not (avoid[it.template] and avoid[it.template][bin.id]) then
                    local n = math.min(it.count, room(state, it.template, catalog, used(state, catalog)))
                    if n > 0 then
                        moves[#moves + 1] = { id = it.id, template = it.template, count = n, from = s.id, to = bin.id,
                            partial = n < it.count }
                        local onto
                        for _, x in ipairs(state.items) do if x.template == it.template then onto = x break end end
                        if onto then onto.count = onto.count + n
                        else state.items[#state.items + 1] = { template = it.template, count = n } end
                    end
                end
            end
        end
    end
    return moves
end

-- A deathstill to give a corpse now: idle (no corpse in it, and not paused because the base's water storage is full:
-- the game refuses a corpse then), not waited for. deathstills = { { key, deposited, waterFull } }; waitUntil[key] =
-- when a refused deposit may be tried again.
function F.idleDeathstills(deathstills, waitUntil, now)
    local list = {}
    for _, d in ipairs(deathstills) do
        if not d.deposited and not d.waterFull and (waitUntil[d.key] or 0) <= now then list[#list + 1] = d end
    end
    return list
end

-- The corpses the storages hold, to deposit: { { s, it } }, outputs first.
function F.corpses(storages)
    local list = {}
    for _, src in ipairs(sources(storages, F.CORPSE)) do list[#list + 1] = { s = src.s, it = src.it } end
    return list
end

return F
