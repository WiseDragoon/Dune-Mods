-- Offline test of SpiceVendor 0.6.32 with our name-case fix (2026-12-04): its catalog set-up (catalog_items, stock,
-- pricing, quality_items) against a mocked UE4SS and a DT_VendorTable shaped like the game's (build 27097626, read live):
--  * the template row NBS clones per NBS/item.ini, B1C4_PolarCap_Ice_Vendor, whose stillsuit schematics carry one
--    quality range, 5..5 (0.6.32's own fix; 0.6.31 cloned TradingPost_Vendor1, whose Literjon lost its range);
--  * an FName reads back with the casing of its first registration, and this game registers the Healkits as
--    healthpack_channeled* (the author's catalog says HealthPack_Channeled*): the bug the fix is for.
-- It also checks our local grade-5 choice: graded schematics (160 augment, 136 others) sold at grade 5, finished
-- augments at the author's grade, everything else with no grade. 'fix-only' expects the author's grades instead, for a
-- copy with only the fix applied (tools/patches/SpiceVendor-0.6.32-name-case-fix.diff).
-- The author's files (*.orig, kept next to the edited ones) run too: they must stop as they did in game, and pass in
-- the author's game (the Healkits registered with the catalog's casing).
-- Run: lua5.4 tools/spicevendor_catalog_test.lua [<SpiceVendor folder> [fix-only]]
local root = arg[1] or (os.getenv('HOME') .. '/Downloads/Mods/Dune/Dune Launcher/Mods/SpiceVendor')
local FIX_ONLY = arg[2] == 'fix-only'

local function readFile(path)
    local f = io.open(path, 'rb')
    if not f then return nil end
    local text = f:read('a')
    f:close()
    return text
end

-- ---- FNames: compared case-insensitively, shown with the casing they were first made with (a shipping build) ----
local names
local FNameMT = { __index = { ToString = function(self) return names[self.key] end } }
FNameMT.__eq = function(a, b) return a.key == b.key end
local function FName(text)
    local key = text:lower()
    names[key] = names[key] or text
    return setmetatable({ key = key }, FNameMT)
end

-- ---- TArray and TMap, as UE4SS 3.0.1's Lua API behaves for the calls the mod makes ----
local nextAddress = 0
local ArrayMT = { __len = function(a) return #a.items end, __index = {
    ForEach = function(a, fn) for i, x in ipairs(a.items) do fn(i, x) end end,
    GetArrayDataAddress = function(a) return a.address end } }
local function Array(items)
    nextAddress = nextAddress + 1
    return setmetatable({ items = items or {}, address = nextAddress }, ArrayMT)
end
local MapMT = { __index = {
    ForEach = function(m, fn) for i = 1, #m.keys do fn(m.keys[i], m.values[i]) end end,
    Empty = function(m) m.keys, m.values, m.slot = {}, {}, {} end,
    Add = function(m, key, value) -- copies key and value in; an existing key keeps its slot and gets the new value
        key = m.copyKey(key)
        local hash = m.hash(key)
        local i = m.slot[hash]
        if not i then i = #m.keys + 1; m.slot[hash] = i; m.keys[i] = key end
        m.values[i] = m.copyValue(value)
    end } }
local function Map(hash, copyKey, copyValue)
    return setmetatable({ keys = {}, values = {}, slot = {}, hash = hash, copyKey = copyKey, copyValue = copyValue }, MapMT)
end
local function QualityData(src)
    return { PercentToApplyOnBaseItemPrice = src.PercentToApplyOnBaseItemPrice or 0, StockAmount = src.StockAmount or 0,
        Currency = { Name = src.Currency and src.Currency.Name or FName('None') } }
end
local function QualityMap() return Map(function(q) return q end, function(q) return q end, QualityData) end
-- An item map's value (VendorIndividualItemData). Add copies a native value deeply, into new storage, and makes a Lua
-- table the struct's defaults (the mod only ever passes {}).
local function ItemValue(src)
    local v = { native = true, DataPerQualityLevel = QualityMap(), QualityLevelRange = Array() }
    if src.native then
        src.DataPerQualityLevel:ForEach(function(q, d) v.DataPerQualityLevel:Add(q, d) end)
        for _, r in ipairs(src.QualityLevelRange.items) do table.insert(v.QualityLevelRange.items, { Min = r.Min, Max = r.Max }) end
    else
        assert(next(src) == nil, 'test: the mod passes only {} or a native value')
    end
    return v
end
local function ItemMap() return Map(function(k) return k.Name.key end, function(k) return { Name = k.Name } end, ItemValue) end

-- ---- DT_VendorTable rows, read live (2026-12-04, build 27097626): { item, ranges, { quality, stock, price, currency } } ----
local SPICE_MERCHANT = { -- what NBS clones the 13 owned rows from
    { 'T4_Structure_SpiceBarrel_Schematic', {}, { { 0, 0, 300.0, 'Solaris' } } },
    { 'T4_Structure_Thumper1_Schematic', {}, { { 0, 0, 200.0, 'Solaris' } } },
    { 'T4_Gadget_SeismicProbe_Schematic', {}, { { 0, 0, 100.0, 'Solaris' } } },
    { 'ChoamCom1', {}, { { 0, 0, 200.0, 'Solaris' } } },
    { 'T5_Tool_HeavyStaticCompactor_Schematic', {}, { { 0, 0, 500.0, 'Solaris' } } } }
local TRADING_POST = { { 'Schematic_UniqueLiterjon', {}, { { 0, 1, 500.0, 'Solaris' } } } } -- 0.6.31's template source
for _, id in ipairs({ 'Ammo', 'healthpack_channeled', 'HeavyAmmo', 'FuelCanister', 'Oil', 'Powerpack', 'WeldingMaterial' }) do
    TRADING_POST[#TRADING_POST + 1] = { id, {}, { { 0, 0, 1.0, 'Solaris' } } }
end
local POLAR_CAP = {
    { 'SandcrawlerGenerator_PolarCap_6_Unique_Schematic', {}, { { 0, 1, 7500.0, 'Ice' } } },
    { 'ExplorationSuit_Choam_06_Unique_Boots_Schematic', { { 1, 1 }, { 5, 5 } }, { { 1, 1, 2900.0, 'Ice' }, { 5, 1, 17500.0, 'Ice' } } },
    { 'ExplorationSuit_Choam_06_Unique_Top_Schematic', { { 1, 1 }, { 5, 5 } }, { { 1, 1, 6700.0, 'Ice' }, { 5, 1, 41500.0, 'Ice' } } },
    { 'Stillsuit_Unique_ThermalSuit_06_Boots_Schematic', { { 5, 5 } }, { { 5, 1, 20200.0, 'Ice' } } },
    { 'Stillsuit_Unique_ThermalSuit_06_Gloves_Schematic', { { 5, 5 } }, { { 5, 1, 16400.0, 'Ice' } } },
    { 'Stillsuit_Unique_ThermalSuit_06_Mask_Schematic', { { 5, 5 } }, { { 5, 1, 24500.0, 'Ice' } } },
    { 'Stillsuit_Unique_ThermalSuit_06_Top_Schematic', { { 5, 5 } }, { { 5, 1, 48000.0, 'Ice' } } },
    { 'ChromiumMass', {}, { { 0, 200, 50.0, 'Ice' } } },
    { 'FastRefinery_Patent', {}, { { 0, 0, 35000.0, 'Ice' } } } }

local function items(fixture)
    local map = ItemMap()
    for _, e in ipairs(fixture) do
        local v = { native = true, DataPerQualityLevel = QualityMap(), QualityLevelRange = Array() }
        for _, r in ipairs(e[2]) do table.insert(v.QualityLevelRange.items, { Min = r[1], Max = r[2] }) end
        for _, d in ipairs(e[3]) do
            v.DataPerQualityLevel:Add(d[1], { StockAmount = d[2], PercentToApplyOnBaseItemPrice = d[3], Currency = { Name = FName(d[4]) } })
        end
        map:Add({ Name = FName(e[1]) }, v)
    end
    return map
end
-- A row as NBS leaves it: cloned, then the mod's [rows] values (own restock cycle, no tag offers, the resale rule).
local function vendorRow(fixture, canSell)
    local sell = canSell and { { PercentToApplyOnBaseItemPrice = 0.1, Currency = { Name = FName('Solaris') },
        ItemTags = { TagDictionary = Array({ { TagName = FName('Items') } }), QueryTokenStream = Array({ 0, 1, 1, 1, 0 }) } } } or {}
    return { m_bUseLandsraadCycle = false, m_CycleLengthSeconds = 7200, m_CycleStartReferenceSeconds = 1724666400,
        ItemTagsThatPlayerCanBuy = Array(), ItemTagsThatPlayerCanSell = Array(sell), SpecificItemsThatPlayerCanSell = ItemMap(),
        SpecificItemsThatPlayerCanBuy = items(fixture) }
end
-- What main.lua's ownedTable() hands ensure(): the owned rows and the template row, by name.
local function vendorTable(definitions, template)
    local rows = {}
    for _, spec in pairs(definitions) do rows[spec.row] = vendorRow(SPICE_MERCHANT, spec.canSell) end
    if template then rows.VendorBundle_QualityTemplate = vendorRow(template, false) end
    return { rows = rows, IsValid = function() return true end,
        ForEachRow = function(_, fn) for id, row in pairs(rows) do fn(id, row) end end }
end
local function entry(row, id) -- an item map's value by item id (FName rules)
    local i = row.SpecificItemsThatPlayerCanBuy.slot[id:lower()]
    return i and row.SpecificItemsThatPlayerCanBuy.values[i], i and row.SpecificItemsThatPlayerCanBuy.keys[i]
end

-- ---- the mod: its own modules, loaded fresh per run; the author's original where one is kept, if asked ----
local function loadMod(orig)
    local loaded = {}
    local env = setmetatable({ FName = FName }, { __index = _G })
    env.require = function(name)
        if loaded[name] == nil then
            local path = root .. '/Scripts/' .. name .. '.lua'
            local text = assert((orig and readFile(path .. '.orig')) or readFile(path), path)
            loaded[name] = assert(load(text, '@' .. name .. '.lua', 't', env))() or true
        end
        return loaded[name]
    end
    return env.require
end
-- The row NBS clones as the template, per NBS/item.ini (or the author's item.ini.orig).
local function templateSource(orig)
    local ini = assert((orig and readFile(root .. '/NBS/item.ini.orig')) or readFile(root .. '/NBS/item.ini'))
    return ini:match('\nVendorBundle_QualityTemplate@[^\n=]-=%s*([%w_]+)')
end
local GAME_CASING = { 'healthpack_channeled', 'healthpack_channeled_2', 'healthpack_channeled_3', 'healthpack_channeled_4' }
local AUTHOR_CASING = { 'HealthPack_Channeled', 'HealthPack_Channeled_2', 'HealthPack_Channeled_3', 'HealthPack_Channeled_4' }
local DEFAULT_PRICING = readFile(root .. '/pricing.ini')

-- What main.lua does with the catalogs: Pricing.new at load, then (each tick, in a world) world() and ensure().
local function run(opts)
    names = {}
    for _, id in ipairs(opts.casing or GAME_CASING) do FName(id) end -- registered before the mod runs, as in the game
    local require = loadMod(opts.orig)
    local Definitions = require('vendors')
    local Pricing = require('pricing')
    local priceState = Pricing.new(Definitions, Pricing.parse(opts.pricing or DEFAULT_PRICING), require('default_prices'))
    local Stock = require('stock')
    local catalog = require('catalog_items').new(Definitions, Stock)
    local dt = vendorTable(Definitions, opts.template)
    catalog:world('world 1')
    local ok, ready, initialized = pcall(catalog.ensure, catalog, dt)
    return { ok = ok, ready = ok and ready, initialized = ok and initialized or nil, error = not ok and tostring(ready) or '',
        dt = dt, Definitions = Definitions, Stock = Stock, priceState = priceState, catalog = catalog, require = require }
end

local failures, count = 0, 0
local function check(name, cond, detail)
    count = count + 1
    if not cond then failures = failures + 1; print('FAIL ' .. name .. (detail and (': ' .. tostring(detail)) or '')) end
end
local FIXTURES = { TradingPost_Vendor1 = TRADING_POST, B1C4_PolarCap_Ice_Vendor = POLAR_CAP }

-- 1. The author's files, as they ran in this game.
do
    check('orig template source', templateSource(true) == 'B1C4_PolarCap_Ice_Vendor', templateSource(true))
    local r = run({ orig = true, template = FIXTURES[templateSource(true)] }) -- 0.6.32 in this game
    check('orig stops on the Healkits', not r.ok and r.error:find('Unexpected owned catalog key during initialization', 1, true), r.error)
    r = run({ orig = true, template = FIXTURES[templateSource(true)], casing = AUTHOR_CASING }) -- the author's game
    check('orig passes in the author\'s game', r.ok and r.ready == true and r.initialized == 13, r.error)
end

-- 2. The edited files in this game, build 27097626: every catalog set up and read back.
local r = run({ template = FIXTURES[templateSource(false)] })
check('template source', templateSource(false) == 'B1C4_PolarCap_Ice_Vendor', templateSource(false))
check('initialized', r.ok and r.ready == true and r.initialized == 13, r.error)
if r.ok then
    local offers = 0
    for machine, spec in pairs(r.Definitions) do
        local ok, good, problem = pcall(r.Stock.check, r.dt, spec)
        check('stock check ' .. spec.row, ok and good == true, ok and problem or good)
        local n = 0
        r.dt.rows[spec.row].SpecificItemsThatPlayerCanBuy:ForEach(function() n = n + 1 end)
        check('offer count ' .. spec.row, n == spec.count, n)
        offers = offers + n
    end
    check('offers', offers == (FIX_ONLY and 1005 or 1026), offers) -- 1026: our 21 added schematics (three of them the Regis Tank's)
    local ok, ready, again = pcall(r.catalog.ensure, r.catalog, r.dt)
    check('second pass idle', ok and ready == true and again == 0, ok and again or ready)

    local consumables = r.dt.rows.ConsumablesVendor_Stock
    for _, id in ipairs(AUTHOR_CASING) do
        local value, key = entry(consumables, id)
        local data = value and value.DataPerQualityLevel.values[1]
        check('healkit ' .. id, value and key.Name:ToString() == id:lower() and #value.QualityLevelRange == 0
            and data and data.StockAmount == 10000 and data.PercentToApplyOnBaseItemPrice > 0)
    end

    -- Grades (local edit, the user's choice; not with 'fix-only'): every graded schematic is sold at grade 5, the
    -- finished augments at the author's grade (vendor_item_qualities.lua.orig), everything else with no grade. A graded
    -- offer has one range q..q and one quality q, in storage of its own.
    local edited = r.require('vendor_item_qualities')
    local author = assert(load(assert(readFile(root .. '/Scripts/vendor_item_qualities.lua.orig')
        or readFile(root .. '/Scripts/vendor_item_qualities.lua'))))()
    local function expected(id)
        if not FIX_ONLY and edited[id] and id:sub(-10) == '_Schematic' then return 5 end
        return author[id] or 0
    end
    local addresses = { [entry(r.dt.rows.VendorBundle_QualityTemplate, 'Stillsuit_Unique_ThermalSuit_06_Boots_Schematic').QualityLevelRange.address] = 'template' }
    local graded, byGrade = {}, {}
    for _, spec in pairs(r.Definitions) do
        r.dt.rows[spec.row].SpecificItemsThatPlayerCanBuy:ForEach(function(key, value)
            local id = key.Name:ToString()
            local q = expected(id)
            local range = value.QualityLevelRange.items
            local data = value.DataPerQualityLevel.keys
            if q == 0 then
                check('ungraded ' .. id, #range == 0 and #data == 1 and data[1] == 0)
            else
                check('graded ' .. id, #range == 1 and range[1].Min == q and range[1].Max == q and #data == 1 and data[1] == q)
                check('own range storage ' .. id, not addresses[value.QualityLevelRange.address])
                addresses[value.QualityLevelRange.address] = id
            end
            if #range > 0 then -- counted by the grade actually set up
                graded[spec.row] = (graded[spec.row] or 0) + 1
                local key = spec.row .. '@' .. range[1].Min
                byGrade[key] = (byGrade[key] or 0) + 1
            end
        end)
    end
    if FIX_ONLY then
        check('augment schematics at the author\'s grade', graded.AugmentSchematicVendor_Stock == 160
            and (byGrade['AugmentSchematicVendor_Stock@5'] or 0) == 8)
        check('plastanium schematics ungraded', graded.LootSchematicVendor_Stock == nil)
    else
        check('augment schematics at 5', byGrade['AugmentSchematicVendor_Stock@5'] == 160 and graded.AugmentSchematicVendor_Stock == 160)
        check('Schematic Vendor schematics at 5', byGrade['LootSchematicVendor_Stock@5'] == 136 and graded.LootSchematicVendor_Stock == 136)
    end
    check('finished augments at the author\'s grade', graded.Tier6AugmentVendor_Stock == 160 and (byGrade['Tier6AugmentVendor_Stock@5'] or 0) == 8)
    local q = r.require('quality_items').grade
    local five = FIX_ONLY and { 3, 0 } or { 5, 5 }
    check('grade examples', q('T6_Augment_Armor1_Schematic') == five[1] and q('T6_Augment_Armor1') == 3
        and q('UniqueSword_05_Schematic') == five[2] and q('ExplorationSuit_Choam_06_Unique_Boots_Schematic') == five[2]
        and q('HealthPack_Channeled') == 0 and q('UniqueSword_04_Schematic') == 0)
    if not FIX_ONLY then -- the schematics we added
        check('Coldstart Scout Generator Mk6 sold, ungraded', entry(r.dt.rows.LootSchematicVendor_Stock, 'OrnithopterLightGenerator_PolarCap_6_Unique_Schematic') ~= nil
            and q('OrnithopterLightGenerator_PolarCap_6_Unique_Schematic') == 0)
        check('Healkit not sold', entry(r.dt.rows.LootSchematicVendor_Stock, 'HealthPackSchematic') == nil)
    end
    local stillsuit = entry(r.dt.rows.VendorBundle_QualityTemplate, 'Stillsuit_Unique_ThermalSuit_06_Boots_Schematic')
    check('template untouched', #stillsuit.QualityLevelRange == 1 and stillsuit.QualityLevelRange.items[1].Min == 5
        and stillsuit.QualityLevelRange.items[1].Max == 5 and stillsuit.DataPerQualityLevel.keys[1] == 5
        and stillsuit.DataPerQualityLevel.values[1].PercentToApplyOnBaseItemPrice == 20200.0)

    -- Prices: every owned row read back by pricing (apply, then a full audit round).
    for _, spec in pairs(r.Definitions) do
        local okApply, applied, changed = pcall(r.priceState.apply, r.priceState, r.dt, spec.row)
        check('prices ' .. spec.row, okApply and applied == true and changed == 0, okApply and changed or applied)
    end
    local rounds = 0
    for _, spec in pairs(r.Definitions) do rounds = rounds + math.ceil(spec.count / 4) end
    local okAudit, issue = pcall(function()
        r.priceState:world('world 1')
        for _ = 1, rounds do local ready2, changed = r.priceState:audit(r.dt, 4); assert(ready2 and changed == 0) end
    end)
    check('price audit round', okAudit, issue)

    -- The tripwires stay: an offer the catalog doesn't have, or a wrong stock, still fails the read-back.
    local QualityItems = r.require('quality_items')
    entry(consumables, 'HealthPack_Channeled_2').DataPerQualityLevel.values[1].StockAmount = 9
    local okStock, msg = pcall(r.Stock.check, r.dt, r.Definitions.ConsumablesVendor_Machine)
    check('wrong stock refused', not okStock and tostring(msg):find('Stock readback mismatch: HealthPack_Channeled_2', 1, true), msg)
    local spice = r.dt.rows.SpiceVendor_Stock
    spice.SpecificItemsThatPlayerCanBuy:Add({ Name = FName('NotInTheCatalog') }, {})
    okStock, msg = pcall(r.Stock.check, r.dt, r.Definitions.SpiceVendor_Machine)
    check('unknown offer refused', not okStock and tostring(msg):find('NotInTheCatalog', 1, true), msg)
    check('id exact', QualityItems.id('HealthPack_Channeled', { HealthPack_Channeled = 1 }) == 'HealthPack_Channeled')
    check('id by case', QualityItems.id('healthpack_channeled_3', { HealthPack_Channeled_3 = 0 }) == 'HealthPack_Channeled_3')
    check('id unknown', QualityItems.id('healthpack_channeled_9', { HealthPack_Channeled_3 = 0 }) == 'healthpack_channeled_9')
end

-- 3. Prices that differ from the catalog's: NBS's re-import (the one-Solari baseline) is put back to the setting.
do
    local custom = DEFAULT_PRICING:gsub('(%[consumables%][^%[]-override%s*=%s*)false', '%1true'):gsub('(%[consumables%][^%[]-price%s*=%s*)1', '%15')
    local c = run({ template = POLAR_CAP, pricing = custom })
    check('custom prices initialized', c.ok and c.initialized == 13, c.error)
    if c.ok then
        local value = entry(c.dt.rows.ConsumablesVendor_Stock, 'HealthPack_Channeled')
        local data = value.DataPerQualityLevel.values[1]
        local desired = data.PercentToApplyOnBaseItemPrice
        data.PercentToApplyOnBaseItemPrice = desired / 5
        local okApply, applied, changed = pcall(c.priceState.apply, c.priceState, c.dt, 'ConsumablesVendor_Stock')
        check('custom price restored', okApply and applied and changed == 1 and math.abs(data.PercentToApplyOnBaseItemPrice - desired) < 1e-12,
            okApply and changed or applied)
    end
end

-- 4. The author's template rules (0.6.32), unchanged by the fix.
do
    local changed = {}
    for i, e in ipairs(POLAR_CAP) do changed[i] = e end
    changed[4] = { 'Stillsuit_Unique_ThermalSuit_06_Boots_Schematic', { { 1, 1 }, { 5, 5 } }, { { 1, 1, 1.0, 'Ice' }, { 5, 1, 1.0, 'Ice' } } }
    local stop = run({ template = changed }) -- the stillsuit's range changes in a game update: stop
    check('changed template stops', not stop.ok and stop.error:find('Owned native range template changed', 1, true), stop.error)
    local other = run({ template = TRADING_POST }) -- a template row without the stillsuit: wait
    check('template row without the stillsuit waits', other.ok and other.ready == false, other.error)
    local missing = run({}) -- NBS hasn't cloned the row (yet): wait, write nothing
    local untouched = missing.ok and missing.ready == false
    if untouched then
        local n = 0
        missing.dt.rows.SpiceVendor_Stock.SpecificItemsThatPlayerCanBuy:ForEach(function() n = n + 1 end)
        untouched = n == #SPICE_MERCHANT
    end
    check('no template row waits', untouched, missing.error)
end

print(string.format('%d checks, %d failed', count, failures))
os.exit(failures == 0 and 0 or 1)
