-- Offline test of Scripts/plan.lua (where items go). Run from the repository root: lua5.4 StorageSorter/tests/plan_test.lua
-- Item names and tags are the game's (read live on 2026-11-28); the rules are the user's (see plan.lua's header).
local plan = dofile('StorageSorter/Scripts/plan.lua')
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end

check(table.concat(plan.words('Iron.Ingots'), '|') == 'iron|ingots', 'a dot splits words like a space')
check(table.concat(plan.words("Spice-infused Hunter's"), '|') == "spice-infused|hunter's", 'dash and apostrophe keep a word whole')

local function item(name, tags, stack, size) return { name = name, tags = tags, stack = stack or 1000, size = size or 1 } end
local VB, VE = 'Items.Holsters.Deployables.VehicleBase.', 'Items.Holsters.Deployables.VehicleExtra.'
local catalog = {
    IronOre = item('Iron Ore', { 'Items.RawResources.Metal', 'LootTier.2' }, 500, 0.5),
    IronIngot = item('Iron Ingot', { 'Items.RefinedResources.Metal' }, 500, 1),
    CopperIngot = item('Copper Ingot', { 'Items.RefinedResources.Metal' }, 500, 1),
    GraniteStone = item('Granite Stone', { 'Items.RawResources', 'LootTier.0' }, 500, 0.5),
    BasaltStone = item('Basalt Stone', { 'Items.RawResources' }, 500, 0.5),
    SalvagedMetal = item('Salvaged Metal', { 'Items.RawResources.Metal' }, 500, 0.15),
    FuelCell = item('Fuel Cell', { 'LootTier.1', 'Items.RawResources.Fuel' }, 100, 0.2),
    LargeFuelCell = item('Large Vehicle Fuel Cell', { 'Items.RefinedResources.Fuel' }, 100, 1),
    SmallFuelCell = item('Small Vehicle Fuel Cell', { 'Items.RefinedResources.Fuel' }, 100, 0.5),
    Lubricant = item('Low-grade Lubricant', { 'Items.RefinedResources.Fuel' }, 1000, 0.1),
    Servok = item('Calibrated Servok', { 'Items.CraftedResources', 'Loot.Component' }, 1000, 0.5),
    SpiceIronDust = item('Spice-infused Iron Dust', { 'Items.CraftedResources', 'Rarity.Rare' }, 20000, 0.1),
    Melange = item('Spice Melange', { 'Items.RefinedResources.Spice' }, 20000, 0.2),
    SpicedBeer = item('Melange Spiced Beer', { 'Items.Consumables.Spice' }, 10, 0.5),
    Iodine = item('Iodine Pill', { 'Items.Consumables' }, 10, 0.1),
    Healkit = item('Healkit', { 'Items.Consumables.Health' }, 10, 0.5),
    Healkit2 = item('Healkit Mk2', { 'Items.Consumables.Health' }, 10, 0.5),
    Healkit4 = item('Healkit Mk4', { 'Items.Consumables.Health' }, 10, 0.5),
    Darts = item('Light Darts', { 'Items.Ammo.Light' }, 1000, 0.01),
    WeldingWire = item('Welding Wire', { 'Items.Ammo.Repair' }, 1000, 0.01),
    Boots = item('Tarl Softstep Boots', { 'Items.Clothes.ScoutArmor.Feet' }),
    Stillsuit = item('Kirab Stillsuit Body', { 'Items.Clothes.Stillsuit.Torso' }),
    Casual = item('Caladan Casual Tunic', { 'Items.Clothes.Social.Torso' }),
    RadSuit5 = item('Radiation Suit Mk5', { 'Items.Clothes.Utility' }, 1, 6),
    TacticalRadSuit = item('Tactical Radiation Suit', { 'Items.Clothes.Utility' }, 1, 6),
    RadSuitSchematic = item('Radiation Suit', { 'Items.Schematics.Clothes.Utility' }, 1, 0.1),
    Disruptor = item('Regis Disruptor Pistol', { 'Items.Holsters.RangedWeapons.Heavy.Pistol' }),
    Piters = item("Piter's Disruptor", { 'Items.Holsters.RangedWeapons.Light.SMG' }),
    Drillshot = item('Regis Drillshot FK7', { 'Items.Holsters.RangedWeapons.Heavy.Shotgun' }),
    Lasgun = item('Arhun K-28 Lasgun', { 'Items.Holsters.RangedWeapons.Heavy.Lasgun' }),
    JoltKnife = item('Jolt-knife', { 'Items.Holsters.MeleeWeapons.Knife.Kindjal' }),
    Cutteray = item('Cutteray', { 'Items.Holsters.GatheringTools.Cutteray' }),
    Cutteray3 = item('Cutteray Mk3', { 'Items.Holsters.GatheringTools.Cutteray' }),
    KynesCutteray = item("Kynes's Cutteray", { 'Items.Holsters.GatheringTools.Cutteray' }),
    BuggyCutteray = item('Buggy Cutteray Mk3', { VE .. 'BuggyChoam.Cutteray' }),
    SandbikeEngine3 = item('Sandbike Engine Mk3', { VB .. 'Sandbike.Engine' }),
    ScrapSandbikeEngine = item('Scrap Sandbike Engine', { VB .. 'Sandbike.Engine' }),
    SandbikeSchematic = item('Sandbike', { 'Items.Schematics.VehicleSets' }, 1, 0.1),
    TreadwheelHull = item('Treadwheel Hull Mk4', { VB .. 'Treadwheel.Hull' }),
    CarrierWing = item('Carrier Ornithopter Wing Mk6', { VB .. 'TransportOrniCHOAM.Wing' }),
    PowerPack2 = item('Power Pack Mk2', { 'Items.Holsters.UtilityTools.Power' }),
    ImprovisedPowerPack = item('Improvised Power Pack', { 'Items.Holsters.UtilityTools.Power' }),
    SandbikePSU = item('Scrap Sandbike Power Supply Unit', { VB .. 'Sandbike.PSU' }),
    Decaliterjon = item('Decaliterjon', { 'Items.Holsters.HydrationTools.Water' }, 1, 2),
    Scanner = item('Handheld Resource Scanner', { 'Items.Holsters.CartographyTools' }),
    Pressurizer = item('Karpov 38 Pressurizer', { 'Items.Augment.Ranged' }, 1, 0.5),
    BuildingSet = item('Harkonnen Building Set', { 'Items.Consumables.BuildableSets' }, 1, 0.1),
    Battery = item('Battery', {}, 10, 1),
    Plastone = item('Plastone', { 'Items.RefinedResources.Support' }, 100000, 0.20000000298023224),
}
-- the game's whole list adds names nobody holds; a few of them are schematics named like the item (read live)
local NAMES = { 'Wine Bottle', 'Suspensor Belt', 'Sandbike', 'Radiation Suit', 'Water', 'Cup of Water', 'Power Pack Mk4' }
NAMES.schematic = { ['Suspensor Belt'] = true, ['Sandbike'] = true, ['Radiation Suit'] = true }
local ctx = plan.context(catalog, NAMES)
local function rank(name, template, held) return plan.rank({ name = name }, catalog[template], held or 0, ctx) end
local function level(name, template) return rank(name, template)[1] end
local function beats(a, b, template) return plan.better(rank(a, template), rank(b, template)) end

-- ---- words and names -----------------------------------------------------------------------------------------------
local languages = dofile('StorageSorter/Scripts/languages.lua')
local function trim(name)
    local w = plan.words(name)
    return table.concat(w, ' ', languages.trim(languages.english, w, w))
end
check(trim('Medium Sized Vehicle Fuel Cell') == 'vehicle fuel cell' and trim('Large Vehicle Fuel Cell') == 'vehicle fuel cell',
    'sizes are trimmed')
check(trim('Regis Drillshot FK7') == 'drillshot fk7' and trim('Scrap Sandbike Engine') == 'sandbike engine', 'grades are trimmed')
check(trim('Healkit Mk2') == 'healkit' and trim('Healkit') == 'healkit', 'tiers are trimmed')
check(trim('Large') == 'large' and trim('Mk2') == 'mk2', 'never to nothing')
check(plan.words('Spice-infused Iron Dust')[1] == 'spice-infused' and #plan.words('Ammo - Light') == 2, 'hyphens inside words only')
local function kws(name)
    local parts = {}
    for _, k in ipairs(plan.keywords(name, ctx)) do parts[#parts + 1] = table.concat(k.words, ' ') end
    return table.concat(parts, '|')
end
check(kws('Iron Ingots') == 'iron ingots', 'an item name is one keyword')
check(kws('Granite Basalt') == 'granite|basalt', 'words never found together count one by one')
check(kws('Power Packs') == 'power packs' and kws('Vehicle Fuel') == 'vehicle fuel', 'words found together in item names are one')
check(kws('Light Armor') == 'light armor' and kws('Raw Resources') == 'raw resources', 'a category name is one keyword')
check(kws('Iron, Copper / Basalt') == 'iron|copper|basalt', 'separators')
check(plan.isLabel('Misc', ctx) and plan.isLabel('Alfred', ctx), 'a name that takes nothing is the player\'s own')
check(not plan.isLabel('Bottles', ctx) and not plan.isLabel('Iron Stuff', ctx) and not plan.isLabel('', ctx),
    '"Bottles" takes the Wine Bottle; one word that takes something is enough; unnamed is no label')

-- ---- 1. named after the item ---------------------------------------------------------------------------------------
check(level('Fuel Cells', 'FuelCell') == 6 and level('Fuel Cells', 'LargeFuelCell') == 0,
    '"Fuel Cells" takes Fuel Cells, not Large Vehicle Fuel Cells (the user)')
check(level('Vehicle Fuel Cells', 'LargeFuelCell') == 5 and level('Vehicle Fuel Cells', 'SmallFuelCell') == 5
    and level('Vehicle Fuel Cells', 'FuelCell') == 0, '"Vehicle Fuel Cells" takes every size')
check(level('Healkit', 'Healkit') == 6 and level('Healkit', 'Healkit2') == 5, '"Healkit" takes the tiers too')
check(beats('Healkit Mk2', 'Healkit', 'Healkit2') and level('Healkit Mk2', 'Healkit4') == 0, 'a storage named with the tier wins it, only it')
check(level('Drillshot FK7', 'Drillshot') == 5 and level('Sandbike Engine', 'ScrapSandbikeEngine') == 5
    and level('Sandbike Engines', 'SandbikeEngine3') == 5, 'grades and tiers')
check(level('Iron Ingot', 'IronIngot') == 6 and level('Iron Ingot', 'IronOre') == 0 and level('Iron Ingots', 'CopperIngot') == 0,
    'an item name is that item only, not its words')
check(level('Salvaged Metal', 'CopperIngot') == 0, '"Salvaged Metal" never takes copper')
check(level('Sandbike', 'SandbikeEngine3') == 4 and level('Sandbike', 'SandbikeSchematic') == 4,
    'a schematic\'s name is no item name: "Sandbike" takes the sandbike parts (and the schematic, by name)')
check(level('Radiation Suits', 'RadSuit5') == 5 and level('Radiation Suits', 'RadSuitSchematic') == 0,
    'the schematic named "Radiation Suit" is not taken by the item name')
check(level('Radiation Suits', 'TacticalRadSuit') == 3, '... while the category takes the Tactical Radiation Suit')

-- ---- 2. part of the item's name ------------------------------------------------------------------------------------
check(level('Iron', 'IronOre') == 4 and level('Iron', 'IronIngot') == 4 and level('Iron', 'SpiceIronDust') == 4, '"Iron"')
check(beats('Iron', 'Ingots', 'IronIngot') and beats('Iron', 'Ores', 'IronOre'), 'the word found first in the name wins (material)')
check(beats('Iron', 'Granite Basalt Iron', 'IronOre'), 'then a storage with that one keyword')
check(level('Granite Basalt', 'GraniteStone') == 4 and level('Granite Basalt', 'BasaltStone') == 4, 'a list of words')
check(level('Vehicle Fuel', 'LargeFuelCell') == 4 and level('Vehicle Fuel', 'FuelCell') == 0, 'words found together count together')
check(beats('Spice-infused', 'Iron', 'SpiceIronDust') and level('Spice', 'SpiceIronDust') == 0,
    '"Spice-infused" is one word: "Spice" doesn\'t take it')
check(level('Spice', 'Melange') == 4 and level('Spice', 'SpicedBeer') == 0, '"Spice" is no category: Spice Melange by name only')
check(level('Knives', 'JoltKnife') == 4, 'a hyphenated word counts as its last part too')
check(beats('Iron', 'Raw Resources', 'IronOre') and beats('Copper', 'Refined Resources', 'CopperIngot'), 'a name beats a category')

-- ---- 3. and 4. categories ------------------------------------------------------------------------------------------
check(level('Light Armor', 'Boots') == 3 and level('Garments', 'Boots') == 3 and beats('Light Armor', 'Garments', 'Boots'),
    'the most specific category wins')
check(level('Armor', 'Boots') == 3 and level('Armour', 'Stillsuit') == 3 and level('Clothing', 'RadSuit5') == 3
    and level('Clothes', 'Casual') == 3, 'Armor, Armour, Clothing and Clothes are Garments, casual clothes too')
check(level('Sidearms', 'Disruptor') == 3 and level('Sidearms', 'Piters') == 3 and level('Scatterguns', 'Drillshot') == 3
    and level('Heavy Weapons', 'Lasgun') == 3, 'the game\'s weapon classes (disruptors and SMGs are sidearms)')
check(beats('Sidearms', 'Weapons', 'Disruptor') and beats('Ranged Weapons', 'Weapons', 'Disruptor'), 'specific beats broad')
check(level('Weapons', 'Darts') == 0 and level('Ammunition', 'WeldingWire') == 3 and level('Ammo', 'Darts') == 3,
    'ammunition is no weapon')
check(level('One Man Groundcar', 'TreadwheelHull') == 3 and level('Vehicles', 'BuggyCutteray') == 3, 'vehicles')
check(level('Ornithopter', 'CarrierWing') == 4, '"Ornithopter" takes the carrier\'s parts by name')
check(level('Consumables', 'Iodine') == 3 and level('Consumables', 'SpicedBeer') == 3 and level('Consumables', 'Healkit2') == 3,
    'consumables: pills, food and drink, healkits')
check(level('Consumables', 'LargeFuelCell') == 0 and level('Consumables', 'BuildingSet') == 0, '... not vehicle fuel, not sets')
check(level('Fuel', 'FuelCell') == 3 and level('Fuel', 'LargeFuelCell') == 3 and level('Fuel', 'Lubricant') == 3
    and beats('Fuel', 'Raw Resources', 'FuelCell'), 'Fuel, more specific than Raw Resources')
check(level('Raw Resources', 'IronOre') == 3 and level('Refined Resources', 'IronOre') == 0
    and level('Refined Resources', 'FuelCell') == 0, '"Refined Resources" never takes raw ones (Fuel Cells are raw)')
check(level('Resources', 'IronOre') == 2 and level('Resources', 'IronIngot') == 2 and level('Resources', 'Servok') == 0,
    '"Resources": raw and refined, not components')
check(beats('Raw Resources', 'Resources', 'IronOre'), 'a category beats part of one')
check(level('Components', 'SpiceIronDust') == 3 and level('Components', 'Servok') == 3, 'components')
check(level('Tools', 'Decaliterjon') == 2 and level('Tools', 'Cutteray') == 2 and level('Tools', 'WeldingWire') == 2
    and level('Tools', 'Scanner') == 2, '"Tools" takes every kind of tool')
check(level('Augments', 'Pressurizer') == 3 and level('Augmentations', 'Pressurizer') == 3, 'augmentations')
check(level('Schematics', 'SandbikeSchematic') == 3 and level('Schematics', 'RadSuitSchematic') == 3
    and level('Schematics', 'SandbikeEngine3') == 0, 'schematics only under Schematics')
check(level('Garments', 'RadSuitSchematic') == 0, '... not under the category of what they make')
check(level('Cutteray', 'Cutteray') == 6 and level('Cutteray', 'Cutteray3') == 5 and level('Cutteray', 'KynesCutteray') == 3
    and level('Cutteray', 'BuggyCutteray') == 0, 'an item\'s and a category\'s name takes both, and nothing else')
check(level('Power Packs', 'PowerPack2') == 5 and level('Power Packs', 'ImprovisedPowerPack') == 3
    and level('Power Packs', 'SandbikePSU') == 0, '"Power Packs": the tiers by name, the others by category')
check(plan.inCategory('Short Blades', catalog.JoltKnife) and not plan.inCategory('Long Blades', catalog.JoltKnife),
    'inCategory')

-- ---- plans -------------------------------------------------------------------------------------------------------
local function storage(id, kind, name, items, slots, volume)
    local list = {}
    for i, it in ipairs(items or {}) do list[i] = { slot = i - 1, template = it[1], count = it[2], id = it[3] } end
    return { id = id, kind = kind, name = name, items = list, slots = slots or 45, volume = volume or 100000 }
end
local function st(id, name, items, slots, volume) return storage(id, 'storage', name, items, slots, volume) end
local function out(id, items) return storage(id, 'output', '', items) end
local function find(moves, from, template, nth)
    local n = 0
    for _, mv in ipairs(moves) do
        if mv.from == from and mv.template == template then
            n = n + 1
            if n == (nth or 1) then return mv end
        end
    end
end
local function run(list, limit) return plan.plan(list, catalog, limit or 20, NAMES) end

-- an ore refinery's output: each item to its best storage, what matches nothing to a default one
local moves = run({ out('a-out', { { 'IronIngot', 40 }, { 'CopperIngot', 30 }, { 'Battery', 2 } }), st('b-ingot', 'Iron Ingot'),
    st('c-plain', ''), st('d-copper', 'Copper') })
check(find(moves, 'a-out', 'IronIngot').to == 'b-ingot' and find(moves, 'a-out', 'CopperIngot').to == 'd-copper'
    and find(moves, 'a-out', 'Battery').to == 'c-plain', 'an output emptied into the best storages')
check(#moves == 3 and not moves[1].partial, 'whole stacks where they fit')
moves = run({ out('a-out', { { 'Battery', 2 } }), st('b-iron', 'Iron') })
check(#moves == 0, 'no default storage: what matches nothing stays in the output')
moves = run({ out('a-out', { { 'LargeFuelCell', 10 } }), st('b-cells', 'Fuel Cells'), st('c-fuel', 'Fuel') })
check(#moves == 1 and moves[1].to == 'c-fuel', 'vehicle fuel cells pass "Fuel Cells" for "Fuel"')

-- storages fill to the brim; the rest goes to the next rule, down to the default storages (the user's choice "a")
local spice = st('b-spice', 'Spice-infused', {}, 45, 97.15) -- room for 971 of the dust
moves = run({ out('a-out', { { 'SpiceIronDust', 10000, 'dust' } }), spice, st('c-comp', 'Components'), st('d-plain', '') })
check(#moves == 2 and moves[1].to == 'b-spice' and moves[1].count == 971 and moves[1].partial and moves[1].id == 'dust',
    'the best storage filled to the brim (part of the stack)')
check(moves[2].to == 'c-comp' and moves[2].count == 9029 and not moves[2].partial, 'the rest to the next rule: the category')
moves = run({ out('a-out', { { 'SpiceIronDust', 10000 } }), st('b-spice', 'Spice-infused', {}, 45, 97.15),
    st('c-iron', 'Iron', {}, 45, 500), st('d-comp', 'Components', {}, 45, 100), st('e-plain', '') })
check(#moves == 4 and moves[2].to == 'c-iron' and moves[2].count == 5000 and moves[3].to == 'd-comp' and moves[3].count == 1000
    and moves[4].to == 'e-plain' and moves[4].count == 3029, 'name, then part of a name, then category, then the default')
moves = run({ out('a-out', { { 'SpiceIronDust', 1000 } }), st('b-spice', 'Spice-infused', {}, 45, 50) })
check(#moves == 1 and moves[1].count == 500 and moves[1].partial, 'nowhere for the rest: it stays in the output')
moves = run({ out('a-out', { { 'SpiceIronDust', 1000 } }), st('b-chest', '', {}, 20, 10), st('c-big', '', {}, 100, 4000) })
check(#moves == 1 and moves[1].to == 'c-big' and not moves[1].partial, 'between equals, the one taking all of it (no spreading)')

-- a named storage keeps only what its name takes
moves = run({ st('a-iron', 'Iron', { { 'IronOre', 10 }, { 'Battery', 1 } }), st('b-plain', '') })
check(#moves == 1 and moves[1].template == 'Battery' and moves[1].to == 'b-plain', 'a stray item leaves "Iron"')
moves = run({ st('a-comp', 'Components', { { 'IronOre', 4444 } }), st('b-raw', 'Raw Resources'), st('c-plain', '') })
check(#moves == 1 and moves[1].to == 'b-raw', 'ore leaves "Components" for its category')
moves = run({ st('a-comp', 'Components', { { 'IronOre', 4444 } }), st('b-iron', 'Iron', {}, 45, 1000), st('c-plain', '') })
check(#moves == 2 and moves[1].to == 'b-iron' and moves[1].count == 2000 and moves[2].to == 'c-plain' and moves[2].count == 2444,
    '... for its name first (filled to the brim), the rest to a default storage')
moves = run({ st('a-bottles', 'Bottles', { { 'Decaliterjon', 1 } }), st('b-tools', 'Tools') })
check(#moves == 1 and moves[1].to == 'b-tools', 'literjons leave "Bottles" for "Tools" (the user)')
moves = run({ st('a-heal', 'Healkit', { { 'Healkit4', 3 }, { 'Iodine', 2 } }), st('b-plain', '') })
check(#moves == 1 and moves[1].template == 'Iodine', 'a name both an item\'s and a category\'s keeps both (Healkit Mk4 stays)')
moves = run({ st('a-cut', 'Cutteray', { { 'KynesCutteray', 1 }, { 'BuggyCutteray', 1 } }), st('b-plain', '') })
check(#moves == 1 and moves[1].template == 'BuggyCutteray', 'the Buggy Cutteray leaves "Cutteray", Kynes\'s stays')
moves = run({ st('a-misc', 'Misc', { { 'Battery', 1 }, { 'IronOre', 5 } }), st('b-iron', 'Iron'), st('c-plain', '') })
check(#moves == 0, 'the player\'s own storage ("Misc") is never emptied')
moves = run({ out('a-out', { { 'Battery', 1 } }), st('b-misc', 'Misc'), st('c-plain', '') })
check(#moves == 1 and moves[1].to == 'c-plain', '... nor filled')

-- between storages: only to a better one; default storages gather; nothing goes back
moves = run({ st('a-comp', 'Components', { { 'SpiceIronDust', 9029 } }), st('b-spice', 'Spice-infused', {}, 45, 100) })
check(#moves == 1 and moves[1].to == 'b-spice' and moves[1].count == 1000 and moves[1].partial,
    'part of a stack moves up to a better storage with some room')
moves = run({ st('a-comp', 'Components', { { 'SpiceIronDust', 100 } }), st('b-plain', '') })
check(#moves == 0, 'an item where its category is stays rather than go to a default storage')
local big, small = st('a-big', '', { { 'IronOre', 300 } }), st('b-small', '', { { 'IronOre', 40 } })
moves = run({ big, small })
check(#moves == 1 and moves[1].from == 'b-small' and moves[1].to == 'a-big', 'the smaller pile joins the bigger')
check(#run({ big, small }) == 0, 'and then nothing moves')
moves = run({ st('a-home', 'Iron', { { 'IronOre', 10 } }), st('b-pile', '', { { 'IronOre', 300 } }) })
check(#moves == 1 and moves[1].to == 'a-home', 'a named storage gets the item even from a bigger pile')
check(#run({ st('a-loose', '', { { 'Battery', 1 } }), st('b-other', '') }) == 0, 'an item alone in a default storage stays')

-- Dump, room, limits
moves = run({ st('a-dump', 'Dump', { { 'Darts', 300 }, { 'Healkit', 3 } }), st('b-ammo', 'Ammo'), st('c-plain', '') })
check(find(moves, 'a-dump', 'Darts').to == 'b-ammo' and find(moves, 'a-dump', 'Healkit').to == 'c-plain', 'Dump is sorted out')
check(#run({ out('a-out', { { 'Battery', 1 } }), st('b-dump', 'dump') }) == 0, 'Dump never receives, whatever its case')
-- room as the game checks it: in double precision on the float sizes, so an exact fit by the float size is refused
-- (live 2026-11-29: 3042 Fuel Cells into 608.4 free were refused; 3041 fit)
check(plan.room({ items = {}, slots = 100, volume = 4000 }, 'Plastone', catalog.Plastone) == 19999, '19999 Plastone at 0.2000000030 fit 4000')
local liveFuel = { FuelCell = { name = 'Fuel Cell', tags = {}, stack = 2147483647, size = 0.20000000298023224 },
    Lub = { name = 'Industrial-grade Lubricant', tags = {}, stack = 2147483647, size = 0.20000000298023224 },
    Filter = { name = 'Advanced Particulate Filter', tags = {}, stack = 2147483647, size = 5 } }
check(plan.room({ items = { { template = 'Lub', count = 2958 }, { template = 'Filter', count = 560 } }, slots = 100, volume = 4000,
    catalogOf = function(t) return liveFuel[t] end }, 'FuelCell', liveFuel.FuelCell) == 3041, 'the live case: 3041 Fuel Cells, not 3042')
check(plan.room({ items = {}, slots = 45, volume = 1000 }, 'IronOre', catalog.IronOre) == 2000, 'whole numbers fit exactly')
moves = run({ st('a-dump', 'Dump', { { 'Plastone', 20000 } }, 100, 4000), st('b-plain', '', {}, 100, 4000), st('c-plain', '', {}, 100, 4000) })
check(#moves == 2 and moves[1].count == 19999 and moves[1].partial and moves[2].count == 1, 'the Dump\'s 20000 Plastone: 19999 and 1')

-- a storage the game refused the item into is passed over (main.lua keeps them until the storage's content changes)
moves = plan.plan({ out('a-out', { { 'FuelCell', 3042 } }), st('b-fuel', 'Fuel'), st('c-plain', '') }, catalog, 20, NAMES,
    { FuelCell = { ['b-fuel'] = true } })
check(#moves == 1 and moves[1].to == 'c-plain', 'refused by "Fuel": the next destination')

-- stacks of one item in one storage are merged, the smallest onto the biggest (the user: granite beside granite)
moves = run({ st('a-granite', 'Granite Basalt', { { 'GraniteStone', 489, 'big' }, { 'BasaltStone', 30 }, { 'GraniteStone', 6, 'six' } }) })
check(#moves == 1 and moves[1].from == 'a-granite' and moves[1].to == 'a-granite' and moves[1].id == 'six' and moves[1].count == 6,
    'the 6 Granite Stone merged onto the bigger stack')
check(#run({ st('a-granite', 'Granite Basalt', { { 'GraniteStone', 400 }, { 'GraniteStone', 200 } }) }) == 0,
    'not when they would go over the most per stack (500 here)')
check(#run({ st('a-misc', 'Misc', { { 'GraniteStone', 4 }, { 'GraniteStone', 6 } }) }) == 0, 'never in the player\'s own storage')
check(#run({ out('a-out', { { 'Battery', 1 } }), st('b-plain', '', {}, 0, 0) }) == 0, 'a storage with no room at all receives nothing')
local many = {}
for i = 1, 30 do many[i] = { 'IronIngot', 1 } end
check(#run({ out('a-out', many), st('b-iron', 'Iron Ingot', {}, 100) }, 12) == 12, 'at most the limit per pass')
local placed = st('a-loose', '', { { 'IronOre', 5 } })
placed.items[1].slot = -1 -- placed by this plan, not in the game yet
check(#run({ placed, st('b-iron', 'Iron') }) == 0, 'a stack placed by the plan is not moved on in the same pass')

-- ---- specialized storages (Ice and Blood): the game's rule decides what they take, and they come first --------------
-- The rules are the game's (DT_ItemTableContainerItems, read live 2026-12-07), shortened: a listed template, or a tag.
local AMMO = { label = 'Ammunition Chest', items = { WeldingMaterial = true }, tags = { 'Items.Ammo' } }
local MEDICAL = { label = 'Medical Storage Bin', items = { Iodine = true }, tags = { 'Items.Consumables.Health' } }
local SALVAGE = { label = 'Salvage Locker', items = {}, tags = { 'Loot.Component', 'Items.CraftedResources' } }
local SAND = { label = 'Sand Silo', items = { Melange = true }, tags = {} }
local ARCHIVE = { label = 'Schematic Archive', items = {}, tags = { 'Items.Schematics' } }
local function ded(id, rule, items, slots, volume, name)
    local s = st(id, name or '', items, slots, volume)
    s.specialized = rule
    return s
end
local function takes(rule, template, info) return plan.accepts(rule, template, info or catalog[template]) end

check(takes(AMMO, 'Darts') and takes(AMMO, 'WeldingWire') and not takes(AMMO, 'Healkit'),
    'a listed tag takes everything inside it: Items.Ammo the darts and the welding wire, not healkits')
check(takes(AMMO, 'WeldingMaterial', { tags = {} }) and not takes(AMMO, 'Battery'), 'a listed template is taken whatever its tags')
check(takes(MEDICAL, 'Iodine') and takes(MEDICAL, 'Healkit4') and not takes({ items = {}, tags = { 'Items.Consumables.Health' } }, 'Iodine'),
    'the item\'s tag must be the listed one or inside it: Items.Consumables is above Items.Consumables.Health')
check(takes(SALVAGE, 'Servok') and takes(SALVAGE, 'SpiceIronDust') and not takes(SALVAGE, 'IronOre'), 'any of several tags')
check(takes(SAND, 'Melange') and not takes(SAND, 'Plastone'), 'a rule of templates only')
check(takes(ARCHIVE, 'SandbikeSchematic') and takes(ARCHIVE, 'RadSuitSchematic') and not takes(ARCHIVE, 'SandbikeEngine3'),
    'the Schematic Archive takes what has a schematic tag')
check(plan.inCategory('Schematics', { name = 'Sandbike', tags = {} }, NAMES.schematic)
    and not takes(ARCHIVE, 'Sandbike', { name = 'Sandbike', tags = {} }),
    'a schematic only the description gives away is the category "Schematics"\', not the Archive\'s: the game goes by tags')
check(takes({ items = { Darts = true }, tags = { 'Items.Ammo' }, invert = true }, 'Plastone')
    and not takes({ items = { Darts = true }, tags = {}, invert = true }, 'Darts')
    and not takes({ items = {}, tags = { 'Items.Ammo' }, invert = true }, 'Darts'), 'inverted')
check(plan.accepts(AMMO, nil, catalog.Darts) and not plan.accepts(SAND, nil, catalog.Melange), 'without a template, tags only')

local function drank(rule, template, held, name)
    return plan.rank({ name = name or '', specialized = rule }, catalog[template], held or 0, ctx, template)
end
check(drank(AMMO, 'Darts')[1] == 7 and drank(AMMO, 'Healkit')[1] == 0, 'a specialized storage ranks 7 for what it takes')
check(plan.better(drank(AMMO, 'Darts'), rank('Light Darts', 'Darts')) and plan.better(drank(MEDICAL, 'Healkit'), rank('Healkit', 'Healkit')),
    '... above a storage named after the item')
check(drank(AMMO, 'Healkit', 5)[1] == 7, 'what it holds counts as what it takes: the game let it in')

-- an output's items: each to the specialized storage that takes it, over the storage named after it
moves = run({ out('a-out', { { 'Darts', 500 }, { 'Healkit', 3 }, { 'IronOre', 40 } }), ded('b-ammo', AMMO), st('c-darts', 'Light Darts'),
    st('d-heal', 'Healkit'), ded('e-med', MEDICAL) })
check(#moves == 2 and find(moves, 'a-out', 'Darts').to == 'b-ammo' and find(moves, 'a-out', 'Healkit').to == 'e-med',
    'a specialized storage beats the storage named after the item; what no storage takes stays')
-- nothing it doesn't take goes in, not even as the last resort
moves = run({ out('a-out', { { 'Battery', 2 }, { 'IronOre', 5 } }), ded('b-ammo', AMMO), ded('c-med', MEDICAL) })
check(#moves == 0, 'a specialized storage is no default storage')
moves = run({ out('a-out', { { 'Battery', 2 } }), ded('b-ammo', AMMO), st('c-plain', '') })
check(#moves == 1 and moves[1].to == 'c-plain', '... the default one takes it')
moves = run({ out('a-out', { { 'IronOre', 5 }, { 'Darts', 5 } }), ded('b-ammo', AMMO, {}, nil, nil, 'Iron') })
check(#moves == 1 and moves[1].template == 'Darts', 'its name doesn\'t make it take more: "Iron" takes no ore into the Ammunition Chest')
-- what a named storage holds moves to a specialized one
moves = run({ st('a-heal', 'Healkit', { { 'Healkit', 3 }, { 'Healkit2', 2 } }), ded('b-med', MEDICAL) })
check(#moves == 2 and moves[1].to == 'b-med' and moves[2].to == 'b-med', 'a named storage\'s items go to the specialized one')
moves = run({ st('a-misc', 'Misc', { { 'Healkit', 3 } }), ded('b-med', MEDICAL) })
check(#moves == 0, '... but never out of the player\'s own storage')
moves = run({ out('a-out', { { 'Healkit', 3 } }), ded('b-med', MEDICAL, {}, nil, nil, 'Misc') })
check(#moves == 0, 'a specialized storage the player gave their own name is left alone too')
moves = run({ st('a-dump', 'Dump', { { 'Darts', 20 } }), ded('b-ammo', AMMO) })
check(#moves == 1 and moves[1].to == 'b-ammo', 'a Dump is emptied into it')
-- what it holds stays, whatever the rest of the base says
moves = run({ ded('a-med', MEDICAL, { { 'Healkit', 3 } }), st('b-heal', 'Healkit') })
check(#moves == 0, 'what a specialized storage holds stays: no storage named after it beats it')
moves = run({ ded('a-med', MEDICAL, { { 'Battery', 3 } }), st('b-bat', 'Battery') })
check(#moves == 0, '... even what its rule doesn\'t list, so a rule read wrongly empties nothing')
-- full: the rest follows the usual rules
moves = run({ out('a-out', { { 'Healkit', 10 } }), ded('b-med', MEDICAL, {}, 45, 2), st('c-plain', '') })
check(#moves == 2 and moves[1].to == 'b-med' and moves[1].count == 4 and moves[1].partial
    and moves[2].to == 'c-plain' and moves[2].count == 6, 'filled to the brim, the rest to the next best')
-- two of a kind: piles gather; stacks merge
moves = run({ ded('a-med', MEDICAL, { { 'Healkit', 2 } }), ded('b-med', MEDICAL, { { 'Healkit', 7 } }) })
check(#moves == 1 and moves[1].from == 'a-med' and moves[1].to == 'b-med', 'two storages of one kind: the pile gathers where more is')
moves = run({ ded('a-med', MEDICAL, { { 'Healkit', 3 }, { 'Healkit', 4 } }) })
check(#moves == 1 and moves[1].from == 'a-med' and moves[1].to == 'a-med', 'stacks of one item in it are merged')
-- no specialized storage in the base: nothing changes
moves = run({ out('a-out', { { 'Darts', 500 }, { 'Healkit', 3 } }), st('b-darts', 'Light Darts'), st('c-heal', 'Healkit') })
check(#moves == 2 and find(moves, 'a-out', 'Darts').to == 'b-darts' and find(moves, 'a-out', 'Healkit').to == 'c-heal',
    'without specialized storages the names rule, as before')

-- the report: a line per kind of specialized storage, between the player's names and "Uncategorized"
local rep = plan.report({ ded('a-med', MEDICAL, { { 'Healkit', 10 } }, 45, 100), st('b', '', { { 'Battery', 30 } }, 45, 4000),
    ded('c-ammo', AMMO, {}, 45, 1000), ded('d-ammo', AMMO, {}, 45, 1000), st('e', 'Misc', {}, 45, 750) }, catalog, NAMES)
check(#rep == 4 and rep[1] == 'Misc: 0/750 (0%)' and rep[2] == 'Ammunition Chest: 0/2000 (0%)'
    and rep[3] == 'Medical Storage Bin: 5/100 (5%)' and rep[4] == 'Uncategorized: 30/4000 (1%)', 'the report: ' .. table.concat(rep, ' | '))

-- ---- the storage report ------------------------------------------------------------------------------------------
local report = plan.report({
    st('a', 'Iron', { { 'IronOre', 1000 } }, 100, 4000),               -- 500 used
    st('b', 'Raw Resources', { { 'GraniteStone', 2000 } }, 100, 4000), -- 1000
    st('c', 'Fuel Cells', { { 'FuelCell', 500 } }, 100, 1000),         -- 100
    st('d', '', { { 'Battery', 30 } }, 100, 4000),                     -- 30
    st('e', "Alfred's Stuff", {}, 100, 4000),                          -- the player's own name (game.lua already makes
                                                                       -- a storage named its own kind unnamed)
    st('f', 'Tools', {}, 100, 2000),
    st('g', 'iron', { { 'IronIngot', 1000 } }, 100, 4000),             -- the same name: added up
    st('h', 'Misc', { { 'Battery', 10 } }, 100, 750),
    st('i', 'Dump', { { 'Battery', 5 } }, 100, 4000),
    out('j', { { 'IronIngot', 7 } }),
    st('k', '', {}, 100, 4000),
    st('l', 'Healkit', { { 'Healkit2', 4 } }, 100, 1000),
}, catalog, NAMES)
check(report[1] == 'Fuel Cells: 100/1000 (10%)', 'an item\'s name first: ' .. tostring(report[1]))
check(report[2] == 'Iron: 1500/8000 (19%)', 'then parts of names; storages of one name added up (any case)')
check(report[3] == 'Healkit: 2/1000 (0%)', 'then categories (a name both an item\'s and a category\'s with them)')
check(report[4] == 'Raw Resources: 1000/4000 (25%)', '... Iron Ore is not added to Raw Resources')
check(report[5] == 'Tools: 0/2000 (0%)', 'then parts of category names')
check(report[6] == "Alfred's Stuff: 0/4000 (0%)" and report[7] == 'Misc: 10/750 (1%)', 'then the player\'s own names')
check(report[8] == 'Uncategorized: 30/8000 (0%)' and #report == 8, 'the default storages last; Dump and outputs left out')

local many = {}
for i = 1, 25 do many[i] = 'line ' .. i end
local text, shown = plan.reportPage(many, 1, 10)
check(shown == 1 and text:match('^Storage report 1/3\nline 1\n') and select(2, text:gsub('\n', '')) == 10, 'page 1 of 3: 10 lines')
text, shown = plan.reportPage(many, 3, 10)
check(shown == 3 and text == 'Storage report 3/3\nline 21\nline 22\nline 23\nline 24\nline 25', 'the last page holds the rest')
text, shown = plan.reportPage(many, 4, 10)
check(shown == 1 and text:match('^Storage report 1/3'), 'after the last page, the first')
check(plan.reportPage({ 'a', 'b' }, 1, 10) == 'Storage report\na\nb', 'one page: no page numbers')
check(plan.reportPage({}, 1, 10) == 'Storage report\nNo storages in this base', 'no storages')

-- ---- Quick Deposit on a Terminal or a Dump: the backpack's stacks that the network holds the item of --------------------
local network = { st('b-iron', 'Iron', { { 'IronIngot', 5 } }), st('c-plain', '', { { 'GraniteStone', 1 } }),
    st('d-dump', 'Dump', { { 'CopperIngot', 3 } }), out('e-out', { { 'Battery', 2 } }), st('f-plain', '') }
local held = plan.heldTemplates(network)
check(held.IronIngot and held.GraniteStone and not held.CopperIngot and not held.Battery,
    'the network holds what its storages hold: not a Dump\'s, not an output\'s')

local function bag(items) return storage('bag', 'output', '', items) end
local function deposit(source, limit, avoidList, heldSet)
    return plan.deposit(network, source, heldSet or held, catalog, limit or 20, NAMES, avoidList)
end
local source = bag({ { 'IronIngot', 40, 'i1' }, { 'CopperIngot', 30, 'c1' }, { 'Battery', 2, 'b1' }, { 'GraniteStone', 10, 'g1' } })
moves = deposit(source)
check(#moves == 2 and find(moves, 'bag', 'IronIngot').to == 'b-iron' and find(moves, 'bag', 'GraniteStone').to == 'c-plain',
    'each stack the network holds goes where the sorter would put it (the named storage, the one holding it)')
check(not find(moves, 'bag', 'CopperIngot') and not find(moves, 'bag', 'Battery'),
    'a stack the network does not hold stays (a Dump\'s item is not in the network)')

-- only the backpack is swept: a stray item in a storage stays until the sorter's own round
moves = plan.deposit({ st('a-iron', 'Iron', { { 'IronOre', 10 }, { 'Battery', 1 } }), st('b-plain', '', { { 'Battery', 1 } }) },
    bag({ { 'IronOre', 7, 'o1' } }), { IronOre = true, Battery = true }, catalog, 20, NAMES)
check(#moves == 1 and moves[1].from == 'bag' and moves[1].to == 'a-iron', 'the stray Battery in "Iron" is left for the sorter')

-- held by another base only: the item still goes into this base (an unnamed storage takes it)
moves = deposit(bag({ { 'CopperIngot', 30, 'c1' } }), 20, nil, { CopperIngot = true })
check(#moves == 1 and (moves[1].to == 'c-plain' or moves[1].to == 'f-plain'), 'an item another base holds goes into this base\'s default storage')
check(moves[1].to ~= 'd-dump' and moves[1].to ~= 'e-out', '... never into a Dump or an output')

-- no room: what nothing can take stays in the backpack; the brim is filled and the rest goes on
moves = plan.deposit({ st('a-iron', 'Iron', { { 'IronIngot', 5 } }, 45, 10) }, bag({ { 'IronIngot', 40, 'i1' } }),
    { IronIngot = true }, catalog, 20, NAMES)
check(#moves == 1 and moves[1].count == 5 and moves[1].partial, 'a storage with room for 5 takes 5 (the stack is split)')
moves = plan.deposit({ st('a-iron', 'Iron', { { 'IronIngot', 5 } }, 1, 5) }, bag({ { 'IronIngot', 40, 'i1' } }),
    { IronIngot = true }, catalog, 20, NAMES)
check(#moves == 0, 'a full storage: nothing moves (the stack stays in the backpack)')

-- a refusal remembered by main.lua is respected, and the limit applies
moves = deposit(bag({ { 'IronIngot', 40, 'i1' } }), 20, { IronIngot = { ['b-iron'] = true } })
check(#moves == 1 and moves[1].to ~= 'b-iron', 'a storage that refused the item is skipped')
moves = deposit(bag({ { 'IronIngot', 40, 'i1' }, { 'GraniteStone', 10, 'g1' } }), 1)
check(#moves == 1, 'at most `limit` moves')

-- ---- the Blacklist and Trash chests (Scripts/lists.lua): marked stacks stay where they are ------------------------------
local function pin(storage, template, list)
    for _, it in ipairs(storage.items) do if it.template == template then it.list = list end end
    return storage
end
-- a blacklisted stack in a Dump, and a trash-listed one in a chest, are not swept; the others are
moves = run({ pin(st('a-dump', 'Dump', { { 'Healkit', 5, 'h1' }, { 'IronIngot', 9, 'i1' } }), 'Healkit', 'black'),
    st('b-iron', 'Iron'), st('c-plain', ''), st('d-health', 'Healkit') })
check(#moves == 1 and moves[1].template == 'IronIngot' and moves[1].to == 'b-iron', 'a blacklisted stack in a Dump is left; the rest is swept')
moves = run({ pin(st('a-plain', '', { { 'Healkit', 5, 'h1' }, { 'Healkit', 1, 'h2' } }), 'Healkit', 'trash'), st('b-health', 'Healkit') })
check(#moves == 0, 'a marked stack in a plain chest is not moved to the chest that suits it, nor merged')
moves = run({ st('a-plain', '', { { 'Healkit', 5, 'h1' }, { 'Healkit', 1, 'h2' } }) })
check(#moves == 1 and moves[1].to == 'a-plain', 'the same stacks unmarked are merged (the test is sound)')
-- a marked stack still takes its room
local full = pin(st('a-iron', 'Iron', { { 'IronIngot', 500, 'x1' } }, 1, 100000), 'IronIngot', 'black')
moves = run({ out('o', { { 'IronIngot', 5, 'o1' } }), full })
check(#moves == 0, 'a marked stack fills its slot: nothing is put in beside it')
moves = run({ out('o', { { 'IronIngot', 5, 'o1' } }), st('a-iron', 'Iron', { { 'IronIngot', 500, 'x1' } }, 1, 100000) })
check(#moves == 0, '(the same chest, unmarked, is full too: the test is sound)')
full.items[1].count = 100
moves = run({ out('o', { { 'IronIngot', 5, 'o1' } }), full })
check(#moves == 1 and moves[1].to == 'a-iron', 'a marked stack with room left takes more of the item')

-- Quick Deposit of a blacklisted stack: to where the item already is (a Dump counts), the most held first
local function depositB(storages, source, limit, opts, avoidList)
    local heldSet = plan.heldTemplates(storages)
    for t in pairs(opts.black or {}) do heldSet[t] = true end
    return plan.deposit(storages, source, heldSet, catalog, limit or 20, NAMES, avoidList, opts)
end
local black = { Healkit = true, Darts = true }
moves = depositB({ st('a-dump', 'Dump', { { 'Healkit', 5 } }), st('b-cons', 'Consumables', { { 'Darts', 3 } }), st('c-health', 'Healkit') },
    bag({ { 'Healkit', 4, 'h1' }, { 'Darts', 20, 'd1' } }), 20, { black = black })
check(#moves == 2 and find(moves, 'bag', 'Healkit').to == 'a-dump' and find(moves, 'bag', 'Darts').to == 'b-cons',
    'blacklisted healkits go to the Dump that holds them, darts to the chest that holds them (not "Healkit")')
moves = depositB({ st('a-health', 'Healkit', { { 'Healkit', 2 } }), st('b-more', '', { { 'Healkit', 8 } }) },
    bag({ { 'Healkit', 4, 'h1' } }), 20, { black = black })
check(#moves == 1 and moves[1].to == 'b-more', 'the holder with most of the item first')
moves = depositB({ st('a-health', 'Healkit', { { 'Healkit', 2 } }), st('b-more', '', { { 'Healkit', 8 } }, 1, 100000) },
    bag({ { 'Healkit', 10, 'h1' } }), 20, { black = black })
check(#moves == 2 and moves[1].to == 'b-more' and moves[1].count == 2 and moves[2].to == 'a-health' and moves[2].count == 8,
    'what does not fit the first holder goes into the next')
-- holders all full: the stack stays, and nothing else takes it
moves = depositB({ st('a-health', 'Healkit', { { 'Healkit', 10 } }, 1, 100000), st('b-plain', '') },
    bag({ { 'Healkit', 4, 'h1' } }), 20, { black = black })
check(#moves == 0, 'holders full: the blacklisted stack stays in the backpack, it does not go to another chest')
-- no holder: a Terminal sorts it by the usual rules, a Dump taps it into itself
moves = depositB({ st('a-health', 'Healkit'), st('b-plain', '') }, bag({ { 'Healkit', 4, 'h1' } }), 20, { black = black })
check(#moves == 1 and moves[1].to == 'a-health', 'no holder, Terminal: the usual rules')
moves = depositB({ st('a-dump', 'Dump'), st('b-health', 'Healkit') }, bag({ { 'Healkit', 4, 'h1' } }), 20, { black = black, dump = 'a-dump' })
check(#moves == 1 and moves[1].to == 'a-dump', 'no holder, Dump tapped: into that Dump')
moves = depositB({ st('a-dump', 'Dump', {}, 1, 0.4), st('b-health', 'Healkit') }, bag({ { 'Healkit', 4, 'h1' } }), 20, { black = black, dump = 'a-dump' })
check(#moves == 0, 'no holder, Dump tapped, no room in it: stays')
-- a refusal is respected; a stack of an item not blacklisted goes the usual way
moves = depositB({ st('a-dump', 'Dump', { { 'Healkit', 5 } }), st('b-more', '', { { 'Healkit', 3 } }) },
    bag({ { 'Healkit', 4, 'h1' } }), 20, { black = black }, { Healkit = { ['a-dump'] = true } })
check(#moves == 1 and moves[1].to == 'b-more', 'a holder that refused the item is skipped')
moves = depositB({ st('a-dump', 'Dump', { { 'Healkit', 5 } }), st('b-iron', 'Iron', { { 'IronIngot', 1 } }) }, bag({ { 'IronIngot', 4, 'i1' } }), 20, { black = black })
check(#moves == 1 and moves[1].to == 'b-iron', 'an item that is not blacklisted goes where it belongs')
moves = depositB({ st('a-dump', 'Dump', { { 'Healkit', 5 } }) }, bag({ { 'Healkit', 4, 'h1' } }), 1, { black = black })
check(#moves == 1, 'the limit applies')

-- ---- a name that is no real item's is the player's own: placeholder rows and quest items count for nothing (the user, 2026-12-13) ----
-- Live: "My Stuff" was sorted like a named chest because "my" is a word of the quest note "Important Note for My Relief", and "Misc"
-- because of the unused row "XX_NOTUSED_Misc Clothing Component".
check(plan.isJunkName('XX_Cut') and plan.isJunkName('NA_Sardaukar Building Set Patent Name') and plan.isJunkName('<MISSING STRING TABLE ENTRY>')
    and plan.isJunkName('[DEPRECATED] Regis Tank Tread') and plan.isJunkName('XX Reference Item') and plan.isJunkName('NOTUSED Stillsuit Gloves')
    and plan.isJunkName('Test Swatch') and plan.isJunkName('Literjon_03') and plan.isJunkName('EMPTY_TEXT'), 'placeholder rows are junk names')
check(not (plan.isJunkName('Iron Ingot') or plan.isJunkName("'Thopter Pilot Set") or plan.isJunkName('Testudo Armor')
    or plan.isJunkName('Xenon') or plan.isJunkName('Misc') or plan.isJunkName('Spice-infused Fuel Cell')), 'real names are not')
local TABLES = { 'Wine Bottle', 'Important Note for My Relief', 'XX_NOTUSED_Misc Clothing Component', '<MISSING STRING TABLE ENTRY>',
    'Business Contract', 'Water' }
TABLES.quest = { ['Important Note for My Relief'] = true, ['Business Contract'] = true }
local live = plan.context(catalog, TABLES)
check(plan.isLabel('My Stuff', live) and plan.isLabel('my stuff', live) and plan.isLabel('My-Stuff', live) and plan.isLabel('Misc', live)
    and plan.isLabel('Important', live) and plan.isLabel('Contract', live) and plan.isLabel('Missing', live), 'a quest item or a placeholder row names nothing: the chest is the player\'s own')
check(not plan.isLabel('Bottles', live) and not plan.isLabel('Water Stuff', live), 'real names still count ("Bottles", "Water")')
check(not plan.isLabel('Important', plan.context(catalog, { 'Wine Bottle', 'Important Note for My Relief' })),
    '(without the quest set the note names "important": the test is sound)')
check(plan.isLabel('Important', plan.context({ Note = item('Important Note for My Relief', { 'Items.Contract', 'Items.HideFromExchange' }, 1, 0.1) }, {})),
    'a quest item held in a chest teaches no name either (its tag)')
check(not plan.isLabel('Important', plan.context({ Note = item('Important Note for My Relief', { 'Items.HideFromExchange' }, 1, 0.1) }, {})),
    '(an item with the tag missing does: the test is sound)')
-- The game keeps the player's skills in its item table too (the user, 2026-12-23: "Explosive mines are not real items a player can obtain")
check(plan.namesNothing('Items.Abilities.Player') and plan.namesNothing('Items.Contract') and not plan.namesNothing('Items.RawResources.Metal'), 'skills and quest items name nothing')
check(plan.isLabel('Mine', plan.context({ Mine = item('Explosive Mine', { 'Items.Abilities.Player' }, 1, 0.1) }, {})), 'a skill is no item: "Mine" is the player\'s own')
do -- "Scrap" is a grade of vehicle parts, but the scrap metals are items of their own (the user, 2026-12-23)
    local cat = { Ingot = item('Iron Ingot', { 'Items.RefinedResources.Metal' }, 1, 1), Ore = item('Iron Ore', { 'Items.RawResources.Metal' }, 1, 1),
        Scrap = item('Scrap Iron', { 'Items.RawResources.Metal' }, 1, 1), Engine = item('Scrap Sandbike Engine', { 'Items.Vehicles' }, 1, 1) }
    local c = plan.context(cat, { 'Iron Ingot', 'Iron Ore', 'Scrap Iron', 'Scrap Steel', 'Steel Ingot', 'Scrap Sandbike Engine' })
    local function level(name, id) return plan.rank({ name = name }, cat[id], 0, c)[1] end
    check(level('Iron', 'Ingot') == 4 and level('Iron', 'Ore') == 4 and level('Iron', 'Scrap') == 4, '"Iron" takes ingots, ore and scrap, though there is a Scrap Iron')
    check(level('Scrap Iron', 'Scrap') == 6 and level('Scrap Iron', 'Ingot') < 2, '"Scrap Iron" takes only the scrap')
    check(level('Scrap', 'Scrap') == 4 and level('Scrap', 'Engine') == 4, '"Scrap" takes all of it')
    check(level('Sandbike Engine', 'Engine') == 5, 'a scrap vehicle part is still a grade of the part')
end
-- such a chest is never filled nor emptied, and holds no blacklisted item for Quick Deposit
local function runLive(list) return plan.plan(list, catalog, 20, TABLES) end
moves = runLive({ out('a-out', { { 'Battery', 3 } }), st('b-stuff', 'My Stuff'), st('c-plain', '') })
check(#moves == 1 and moves[1].to == 'c-plain', '"My Stuff" is not filled: a recycler\'s output goes to the plain chest')
moves = runLive({ st('a-stuff', 'My Stuff', { { 'Battery', 1 }, { 'IronOre', 5 } }), st('b-iron', 'Iron'), st('c-plain', '') })
check(#moves == 0, '"My Stuff" is not emptied')
moves = plan.deposit({ st('a-stuff', 'My Stuff', { { 'Healkit', 3 } }), st('b-health', 'Healkit') }, bag({ { 'Healkit', 4, 'h1' } }),
    { Healkit = true }, catalog, 20, TABLES, nil, { black = { Healkit = true } })
check(#moves == 1 and moves[1].to == 'b-health', 'a blacklisted item the player\'s own chest holds is no reason to put more in it')

-- plan.signature: the text a round compares to the last idle round's, to skip the planner. Same inputs, same text; any input of
-- the planner changed, another text; a storage with no checksum, never the same.
do
    local function inputs()
        local list = { st('a-iron', 'Iron', { { 'IronIngot', 40 } }), st('b-plain', '') }
        local sums = { ['a-iron'] = 11, ['b-plain'] = 22 }
        return list, sums, { IronIngot = item('Iron Ingot', { 'Items.RefinedResources.Metal' }, 500, 1) }, { Mk = true }, { ['Iron Ingot'] = { 'a-iron' } }
    end
    local function sig(change)
        local list, sums, cat, names, avoid = inputs()
        local limit, extra = 20, 'x'
        if change then limit, extra = change(list, sums, cat, names, avoid, limit, extra) end
        return plan.signature(list, sums, cat, limit or 20, names, avoid, extra or 'x')
    end
    local base = sig()
    local list0, sums0, cat0, names0, avoid0 = inputs()
    check(plan.signature(list0, sums0, cat0, 20, names0, avoid0, 'x') ~= plan.signature(list0, sums0, cat0, 20, {}, avoid0, 'x'), 'a signature is for one item names table')
    local sameNames = plan.signature(list0, sums0, cat0, 20, names0, avoid0, 'x')
    check(sameNames == plan.signature(list0, sums0, cat0, 20, names0, avoid0, 'x'), 'the same inputs give the same signature')
    check(sig(function(l, su) su['a-iron'] = 12 end) ~= sig(function(l, su) su['a-iron'] = 11 end), 'another checksum: another signature')
    check(sig(function(l) l[1].name = 'Copper' end) ~= sig(function(l) end), 'a storage renamed: another signature')
    check(sig(function(l) l[1].volume = 5 end) ~= sig(function(l) end), 'another volume: another signature')
    check(sig(function(l) l[1].slots = 5 end) ~= sig(function(l) end), 'another slot count: another signature')
    check(sig(function(l) l[1].items[2] = { slot = 1, template = 'IronIngot', count = 1 } end) ~= sig(function(l) end), 'a stack more in a record: another signature')
    check(sig(function(l) l[3] = st('c-new', 'Fuel') end) ~= sig(function(l) end), 'a storage more: another signature')
    check(sig(function(l, su, c) c.IronIngot.stack = 999 end) ~= sig(function(l, su, c) end), 'another stack limit: another signature')
    check(sig(function(l, su, c) c.IronIngot.name = 'Iron Bar' end) ~= sig(function(l, su, c) end), 'another item name: another signature')
    check(sig(function(l, su, c) c.Extra = item('Extra', {}, 1, 1) end) ~= sig(function(l, su, c) end), 'an item more in the catalog: another signature')
    check(sig(function(l, su, c, n, av) av['Iron Ingot']['b-plain'] = true end) ~= sig(function(l, su, c, n, av) end), 'a refusal more: another signature')
    check(sig(function(l, su, c, n, av, limit, extra) return 5, extra end) ~= sig(function() end), 'another move limit: another signature')
    check(sig(function(l, su, c, n, av, limit) return limit, 'y' end) ~= sig(function() end), 'other extra text: another signature')
    check(sig(function(l, su) su['b-plain'] = nil end) ~= sig(function(l, su) su['b-plain'] = nil end), 'a storage with no checksum is never the same twice')
    check(plan.signature(list0, sums0, cat0, 20, names0, nil, 'x') == plan.signature(list0, sums0, cat0, 20, names0, {}, 'x'), 'no refusals: nil or empty, the same')
    -- and the planner agrees: with these inputs it has nothing to move (so a round could be skipped), and with a storage's
    -- contents changed (the checksum stands for that) it has something
    check(#plan.plan(list0, cat0, 20, NAMES, avoid0) == 0, 'the idle round the signature stands for finds nothing')
end

-- ---- names in the game's language (the user, 2026-12-23: a chest named "слиток" got no iron ingots) -------------------
do
    local RUSSIAN = { 'Железный слиток', 'Медный слиток', 'Железная руда' }
    local cat = {
        IronIngot = item('Железный слиток', { 'Items.RefinedResources.Metal' }, 500, 1),
        CopperIngot = item('Медный слиток', { 'Items.RefinedResources.Metal' }, 500, 1),
        IronOre = item('Железная руда', { 'Items.RawResources.Metal' }, 500, 0.5),
    }
    local function goes(chest)
        local list = {}
        for _, m in ipairs(plan.plan({ out('a-out', { { 'IronIngot', 10 }, { 'CopperIngot', 10 }, { 'IronOre', 10 } }),
            st('b-named', chest), st('c-plain', '') }, cat, 20, RUSSIAN)) do
            list[#list + 1] = m.template .. '>' .. (m.to == 'b-named' and 'named' or 'plain')
        end
        table.sort(list)
        return table.concat(list, ' ')
    end
    check(goes('слиток') == 'CopperIngot>named IronIngot>named IronOre>plain', 'the chest "слиток" takes the ingots and only them: ' .. goes('слиток'))
    check(goes('СЛИТОК') == goes('слиток'), 'in any case')
    check(goes('Железный слиток') == 'CopperIngot>plain IronIngot>named IronOre>plain', 'a whole Russian name takes that item only')
    local c = plan.context(cat, RUSSIAN)
    check(plan.isLabel('Разное', c) and not plan.isLabel('слиток', c), 'a Russian name that is part of no item is the player\'s own')
end

io.stdout:write(passed .. ' checks passed\n')
