-- Offline test of RegisTank/Scripts/main.lua against a fake game shaped like the live one (read 2026-12-22, build 27483329).
-- Run from the repository root: lua5.4 RegisTank/tests/main_test.lua
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end

local function name(t) return { ToString = function() return t end } end
function FName(t) return name(t) end
EObjectFlags = { RF_NeedLoad = 1, RF_NeedPostLoad = 2, RF_MarkAsRootSet = 128 }
EInternalObjectFlags = { RootSet = 1 << 30 }
local function get(v) return { get = function() return v end } end
local Array = {}
Array.__index = function(a, k) return type(k) == 'number' and a.items[k] or Array[k] end
Array.__len = function(a) return #a.items end
Array.__newindex = function(a, k, v) a.items[k] = v end
function Array.ForEach(a, fn) for i, v in ipairs(a.items) do fn(i, get(v)) end end
function Array.Empty(a) a.items = {} end
local function array(items) return setmetatable({ items = items }, Array) end
local Map = {}
Map.__index = Map
Map.__len = function(m) return #m.items end
function Map.ForEach(m, fn) for _, e in ipairs(m.items) do fn(get(e[1]), get(e[2])) end end
function Map.Add(m, k, v) m.items[#m.items + 1] = { k, v } end
local function map(items) return setmetatable({ items = items }, Map) end

local objects, nextAddress = {}, 0
local function object(class, n, fields)
    nextAddress = nextAddress + 16
    local o, address = fields or {}, nextAddress
    o.class = class
    o.IsValid = function(self) return not self.gone end
    o.GetFName = function() return name(n) end
    o.GetFullName = function() return class .. ' /X.' .. n end
    o.GetAddress = function() return address end
    o.HasAnyFlags = function(self) return self.busy == true end
    objects[#objects + 1] = o
    return o
end
function FindAllOf(class)
    local out = {}
    for _, o in ipairs(objects) do if o.class == class and not o.gone then out[#out + 1] = o end end
    return #out > 0 and out or nil
end
local recipeClass, made, broken = {}, {}, nil -- broken: what goes wrong with the entry the mod makes
local parts = {} -- the parts of an effect, by path
function StaticFindObject(path) return path == '/Script/DuneSandbox.TechTreeNodeDataRecipe' and recipeClass or parts[path] end
function StaticConstructObject(class, outer, n, flags)
    assert(class == recipeClass and outer.class == 'TechTreeNodeDataGroup' and flags == EObjectFlags.RF_MarkAsRootSet)
    local id = broken == 'recipe' and setmetatable({}, { __newindex = function() end, __index = { Name = name('None') } }) or { Name = name('None') }
    local o = object('TechTreeNodeDataRecipe', n:ToString(), { m_RecipeID = id, m_AdditionalChargesCount = 1 })
    o.HasAnyInternalFlags = function(_, f) return f == EInternalObjectFlags.RootSet and broken ~= 'root' end
    made[#made + 1] = o
    return o
end
local logs, loop, born = {}, nil, {} -- born: what is told of a new object, by its class
print = function(s) logs[#logs + 1] = s end
local function count(text) local n = 0 for _, l in ipairs(logs) do if l:find(text, 1, true) then n = n + 1 end end return n end
function LoopInGameThreadWithDelay(_, fn) loop = fn end
function NotifyOnNewObject(path, fn) born[path:match('^/Script/DuneSandbox%.(.+)$')] = fn end

local shield = { passes = 0 } -- (its own test: shield_test.lua)
local cards = { passes = 0 } -- (its own test: cards_test.lua)
package.loaded.cards = function(loaded) cards.loaded = loaded return { function() cards.passes = cards.passes + 1 end } end
package.loaded.shield = { start = function(say) shield.say = say end, pass = function() shield.passes = shield.passes + 1 end }

dofile('RegisTank/Scripts/main.lua')
check(count('[RegisTank] ready') == 1 and shield.say ~= nil, 'it starts, the shield too')
loop()
check(shield.passes == 1, 'the shield is looked at in every pass')
check(cards.passes == 1 and type(cards.loaded) == 'function', 'the stats cards too')
check(#logs == 1, 'nothing is loaded yet: nothing done, nothing logged')

local function recipe(n, id) return object('TechTreeNodeDataRecipe', n, { m_RecipeID = { Name = name(id) } }) end
local chassis, treads = recipe('DA_REQ_T6TankChassis', 'TankChassisRecipe'), recipe('DA_REQ_T6TankTreads', 'TankTreadsRecipe')
local tank = object('TechTreeNodeDataGroup', 'DA_GRP_Tank', { m_GroupNodes = array({ chassis, treads }), busy = true })
local crawler = object('TechTreeNodeDataGroup', 'DA_GRP_Sandcrawler', { m_GroupNodes = array({}) })
local sand = recipe('DA_REQ_Plastanium_High-speedSandcrawlerEngine', 'SandcrawlerEngine_Unique_Speed_06_recipe')
local walked = 0 -- how often the tree's lists were read through
local function newTree(entries, uniques)
    local function section(items)
        local nodes = map(items)
        nodes.ForEach = function(m, fn) walked = walked + 1 Map.ForEach(m, fn) end
        return { m_ItemNodes = nodes }
    end
    local pages = { Vehicles = { m_SubCategories = array({ section({ { object('X', 'DA_GRP_SandbikePack'), true } }), section(entries) }) },
        Uniques = { m_SubCategories = array({ section({ { object('X', 'DA_GRP_Mentat'), true } }), section({}), section(uniques or { { sand, false } }) }) } }
    return object('DataTable', 'SDT_TechTreeCategories', { FindRow = function(_, r) return pages[r] end, pages = pages })
end
local tree = newTree({ { crawler, true } })
local function entries(t, i, page) return t.pages[page or 'Vehicles'].m_SubCategories[i].m_ItemNodes.items end
loop()
check(#entries(tree, 2) == 1 and #made == 0, 'the tank\'s group is still loading: not touched')
tank.busy = false
loop()
loop()
local EXTRAS = { { 'flamethrower', 'DA_REQ_T6TankFlamethrower', 'T5_Vehicle_TankChoamFlamethrower_Recipe' },
    { 'dart gun', 'DA_REQ_T6TankDartGun', 'T5_Vehicle_TankChoamHeavyDartCannon_Recipe' },
    { 'shield', 'DA_REQ_T6TankShield', 'T5_Vehicle(Ground)_TankShieldModule_Recipe' },
    { 'booster', 'DA_REQ_T6TankBoost', 'ChoamTankBoostRecipe' }, { 'storage', 'DA_REQ_T6TankInventory', 'ChoamTankInventoryRecipe' } }
local UNIQUES = { { 'unique engine', 'TankEngine_Unique_Accelerate_06', 'TankEnginePlaceable_Unique_Accelerate_06' },
    { 'unique hull', 'TankHull_Unique_ArmorIncrease_06', 'TankHullPlaceable_Unique_ArmorIncrease_06' },
    { 'unique dart turret', 'TankDart_Unique_DmgIncrease_06', 'TankDartPlaceable_Unique_DmgIncrease_06' } }
local ALL = #EXTRAS + #UNIQUES
local all = made
-- whether the page lists the Sandcrawler, the tank and then every extra, once each, in that order
local function complete(t)
    local e = entries(t, 2)
    for i = 1, #EXTRAS do if not e[i + 2] or e[i + 2][1] ~= all[i] or e[i + 2][2] ~= true then return false end end
    return #e == #EXTRAS + 2 and e[1][1] == crawler and e[2][1] == tank
end
-- the same for the page of unique recipes: the Sandcrawler's, then the tank's three
local function uniques(t)
    local e = entries(t, 3, 'Uniques')
    for i = 1, #UNIQUES do if not e[i + 1] or e[i + 1][1] ~= all[#EXTRAS + i] or e[i + 1][2] ~= false then return false end end
    return #e == #UNIQUES + 1 and e[1][1] == sand and #entries(t, 1, 'Uniques') == 1 and #entries(t, 2, 'Uniques') == 0
end
check(entries(tree, 2)[2][1] == tank and entries(tree, 2)[2][2] == true, 'the tank is listed beside the Sandcrawler')
check(#made == ALL, 'the weapons\', the extras\' and the unique parts\' entries are made, once each')
for i, x in ipairs(EXTRAS) do
    local e = made[i]
    check(e:GetFName():ToString() == x[2] and e.m_RecipeID.Name:ToString() == x[3]
        and e.m_IntelPointsCost == 40 and e.m_AdditionalChargesIntelPointsCost == 40 and e.m_AdditionalChargesCount == 0, x[2] .. ': its recipe, for 40 intel')
end
for i, u in ipairs(UNIQUES) do
    local e = made[#EXTRAS + i]
    check(e:GetFName():ToString() == 'DA_REQ_' .. u[2] and e.m_RecipeID.Name:ToString() == u[2] .. '_recipe'
        and e.m_IntelPointsCost == 0 and e.m_AdditionalChargesIntelPointsCost == 0 and e.m_AdditionalChargesCount == 0, u[1] .. ': its recipe, for no intel, like the game\'s own')
end
check(complete(tree), 'and listed after the tank; each once')
check(uniques(tree), 'the unique ones on the page of unique recipes, beside the Sandcrawler\'s')
local reads = walked
loop()
check(walked == reads, 'a page that is as it was left is not read through again')
check(#entries(tree, 1) == 1, 'and nowhere else')

-- the names the game knows
object('TechKnowledgeSubsystem', 'Default__TechKnowledgeSubsystem', { m_ItemNodeMap = map({ { name('A'), {} } }) })
local system = object('TechKnowledgeSubsystem', 'TechKnowledgeSubsystem_1', { m_ItemNodeMap = map({}) })
loop()
check(#system.m_ItemNodeMap.items == 0, 'an empty list of names is left for the game to build')
system.m_ItemNodeMap:Add(name('DA_GRP_Sandcrawler'), crawler)
system.m_ItemNodeMap:Add(name('RCP_TankChassisRecipe'), chassis)
loop()
loop()
local names = {}
for _, e in ipairs(system.m_ItemNodeMap.items) do names[e[1]:ToString()] = (names[e[1]:ToString()] or 0) + 1 end
check(names.DA_GRP_Tank == 1 and names.RCP_TankChassisRecipe == 1 and names.RCP_TankTreadsRecipe == 1
    and #system.m_ItemNodeMap.items == ALL + 4, 'the missing names are added, once each')
for _, x in ipairs(EXTRAS) do check(names['RCP_' .. x[3]] == 1, 'the ' .. x[1] .. '\'s name too') end
for _, u in ipairs(UNIQUES) do check(names['RCP_' .. u[2] .. '_recipe'] == 1, 'and the ' .. u[1] .. '\'s: the shop finds its stats by it') end
local second = object('TechKnowledgeSubsystem', 'TechKnowledgeSubsystem_2', { m_ItemNodeMap = map({ { name('A'), crawler } }) })
loop()
check(#second.m_ItemNodeMap.items == ALL + 4, 'a tech system made later gets them too')

-- the step that unlearns the tank
local other = object('X', 'DA_REC_SteelWeldingMaterial')
local mine = { EntriesToUnlearn = array({ tank }), IntelPointsToRefund = 60 }
local welding = { EntriesToUnlearn = array({ other }), IntelPointsToRefund = 5 }
object('TechTreeUpgrades', 'DA_TechTreeUpgrades', { Upgrades = array({ { UpgradeSteps = array({ mine }) }, { UpgradeSteps = array({ welding }) } }) })
loop()
check(#mine.EntriesToUnlearn == 0 and mine.IntelPointsToRefund == 0, 'the step no longer unlearns the tank, nor refunds it')
check(#welding.EntriesToUnlearn == 1 and welding.IntelPointsToRefund == 5, 'the other steps are untouched')

-- the dart guns' flash: its smoke gets the material the game left out
local SMOKE = '/Game/Dune/Effects/Weapons/Ranged/Weapons/HeavyPistol/MI_VFX_Wpn_MuzzleSmoke.MI_VFX_Wpn_MuzzleSmoke'
local flash = object('NiagaraSystem', 'NS_VFX_Veh_Tank_MGunMuzzleFlash_02', { busy = true })
local smoke = object('NiagaraSpriteRendererProperties', 'NiagaraSpriteRendererProperties_0', { bIsEnabled = true })
local material, asked = object('MaterialInstanceConstant', 'MI_VFX_Wpn_MuzzleSmoke', {}), 0
local shipped = false
function LoadAsset(path) asked = asked + 1 return path == SMOKE and shipped and material or nil end
loop()
check(smoke.Material == nil and asked == 0 and count('flash') == 0, 'the flash is still loading: not touched')
flash.busy = false
loop()
loop()
check(count('FAILED: the dart guns\' flash has no smoke where it was') == 1, 'a flash without that part is named, once')
parts[flash:GetFullName():match('%S+$') .. ':NE_VFX_Wpn_Smug_EjectionSteam_01001_1.NiagaraSpriteRendererProperties_0'] = smoke
loop()
check(smoke.Material == nil and count('FAILED: the smoke for the dart guns\' flash was not found') == 1, 'no such material in the game: said, nothing written')
shipped, asked = true, 0
loop()
loop()
check(smoke.Material == material and smoke.bIsEnabled, 'the smoke has its material; the part is not switched off, which crashes the game')
check(asked == 1 and count('] the dart guns\' flash has its smoke\n') == 1, 'loaded and said once')

-- a world load brings back the game's own table
tree.gone = true
local fresh = newTree({ { crawler, true } })
loop()
check(complete(fresh) and uniques(fresh) and #made == ALL, 'all are put into a table that was loaded again, the same ones')
check(count('in the tech tree, page Vehicles: tank, flamethrower, dart gun, shield, booster, storage') == 1
    and count('in the tech tree, page Uniques: unique engine, unique hull, unique dart turret') == 1, 'and it is logged once')
entries(fresh, 3, 'Uniques')[5] = { object('X', 'DA_REQ_SomeoneElses'), true }
loop()
check(#entries(fresh, 3, 'Uniques') == 5 and complete(fresh), 'an entry another mod adds later changes nothing')

-- the unique parts in the welder
local linked, stubborn = {}, false
local links = object('DataTable', 'DT_ItemTableBuildables', { FindRow = function(_, r) return linked[r] end })
loop()
check(count('the welder knows') == 0, 'no row of theirs yet: WiseCore has not been here')
for _, u in ipairs(UNIQUES) do linked[u[2]] = { BuildableStats = { BuildableType = name('the normal part') } } end
loop()
loop()
for _, u in ipairs(UNIQUES) do check(linked[u[2]].BuildableStats.BuildableType:ToString() == u[3], 'the ' .. u[1] .. ' is welded on as itself, not as the normal part') end
check(count('the welder knows the unique parts') == 1, 'logged once')
linked[UNIQUES[2][2]].BuildableStats = setmetatable({}, { __index = function() return name('the normal part') end, __newindex = function() end })
loop()
loop()
check(count('FAILED: the unique hull could not be linked') == 1, 'a link that does not hold is named, once')
links.gone = true

-- the shield's price
local function newRecipes(stuck)
    local items = {} -- a map as the game's: a key that is there gets the new value
    local ingredients = { items = items, ForEach = Map.ForEach, Add = function(_, k, v)
        if stuck == k.Name:ToString() then return end
        for _, e in ipairs(items) do if e[1].Name:ToString() == k.Name:ToString() then e[2] = v return end end
        items[#items + 1] = { k, v }
    end }
    ingredients:Add({ Name = name('T6RefinedResourceA') }, { Amount = 13 })
    local cost = { Ingredients = ingredients, m_WaterIngredientAmount = 500 }
    local dt = object('DataTable', 'DT_ItemsCraftingRecipes', { cost = cost, FindRow = function(_, r)
        return r == 'T5_Vehicle(Ground)_TankShieldModule_Recipe' and { Recipe = { IngredientsPerQuality = array({ cost }) } } or nil
    end })
    dt.asks = function()
        local out = {}
        for _, e in ipairs(items) do out[#out + 1] = e[1].Name:ToString() .. ' ' .. e[2].Amount end
        return table.concat(out, ', ') .. ', water ' .. cost.m_WaterIngredientAmount
    end
    return dt
end
local PRICE = 'T6RefinedResourceA 119, OldImperialComponent2 138, CobaltBar 88, T6HoltzmanActuator 44, MelangeSpice 102, water 2125'
local recipes = newRecipes()
loop()
loop()
check(recipes.asks() == PRICE, 'the shield costs what the user chose: ' .. recipes.asks())
recipes.gone = true
recipes = newRecipes()
loop()
check(recipes.asks() == PRICE and count('the shield has its price') == 1, 'in a table that was loaded again too, logged once')
recipes.gone = true
recipes = newRecipes('CobaltBar')
loop()
loop()
check(count('FAILED: the shield did not take its price') == 1 and recipes.asks():find('^T6RefinedResourceA 119') and recipes.asks():find('water 500$'),
    'a price that did not go in whole is logged, once, and the shield is not free')
recipes.gone = true

-- the unique parts' schematics, at the vehicle merchants
local PARTS = {}
for i, u in ipairs(UNIQUES) do PARTS[i] = u[2] end
local function gameMap(value) -- a map as the game's: a key that is there gets the new value, and a struct has all its fields
    local m = map({})
    m.Add = function(_, k, v)
        if value then v = value(v) end
        local id = type(k) == 'table' and k.Name:ToString():lower() or k
        for _, e in ipairs(m.items) do if (type(e[1]) == 'table' and e[1].Name:ToString():lower() or e[1]) == id then e[2] = v return end end
        m.items[#m.items + 1] = { k, v }
    end
    return m
end
local function newShop(stuck)
    local offers = gameMap(function()
        local grades = gameMap()
        if stuck then grades.Add = function() end end
        return { DataPerQualityLevel = grades, QualityLevelRange = array({}) }
    end)
    offers:Add({ Name = name('OrnithopterMediumBoost_Unique_LessHeat_5_Schematic') })
    offers.items[1][2].DataPerQualityLevel.items = { { 0, { PercentToApplyOnBaseItemPrice = 220000.0, StockAmount = 1 } } }
    return object('DataTable', 'DT_VendorTable', { offers = offers, FindRow = function(_, r) return r == 'Vehicle_Default' and { SpecificItemsThatPlayerCanBuy = offers } or nil end })
end
local rowsOf = {}
local itemTable = object('CompositeDataTable', 'CDT_BaseItems', { FindRow = function(_, r) return rowsOf[r] end })
for _, part in ipairs(PARTS) do
    rowsOf[part .. '_Schematic'] = { bIsDeprecated = true, StaticData = { ItemTags = { GameplayTags = array({ { TagName = name('Items.ExcludeFromExchange') },
        { TagName = name('Items.ExcludeFromPlayerBuyingFromVendor') }, { TagName = name('Items.ExcludeFromLootSystem') } }) } } }
end
local shop = newShop()
loop()
check(#shop.offers.items == 1, 'no schematic is sold while its part does not exist')
for _, part in ipairs(PARTS) do rowsOf[part] = { bIsDeprecated = false } end
loop()
check(#shop.offers.items == 1, 'nor while the schematic is switched off')
for _, part in ipairs(PARTS) do rowsOf[part .. '_Schematic'].bIsDeprecated = false end
loop()
loop()
local function sold(s, text)
    for i, part in ipairs(PARTS) do
        local e = s.offers.items[i + 1]
        check(e and e[1].Name:ToString() == part .. '_Schematic' and #e[2].DataPerQualityLevel.items == 1, part .. ' is offered once' .. text)
        local g = e[2].DataPerQualityLevel.items[1]
        check(g[1] == 0 and g[2].PercentToApplyOnBaseItemPrice == 300000 and g[2].StockAmount == 1 and g[2].Currency.Name:ToString() == 'Solaris',
            part .. ': one in stock, for 300,000 Solari' .. text)
    end
    check(#s.offers.items == #PARTS + 1 and s.offers.items[1][2].DataPerQualityLevel.items[1][2].PercentToApplyOnBaseItemPrice == 220000, 'the merchants\' own offers are as they were' .. text)
end
sold(shop, '')
for _, part in ipairs(PARTS) do
    local tags = {}
    for _, t in ipairs(rowsOf[part .. '_Schematic'].StaticData.ItemTags.GameplayTags.items) do tags[#tags + 1] = t.TagName:ToString() end
    check(table.concat(tags, ' ') == 'Items.ExcludeFromExchange Items.ExcludeFromLootSystem Items.ExcludeFromLootSystem', part .. ': may be sold now, and is still no loot')
end
shop.gone = true
shop = newShop()
loop()
sold(shop, ', in a table that was loaded again too')
shop.offers.items[3][1] = { Name = name('TANKHULL_unique_armorincrease_06_schematic') }
loop()
check(#shop.offers.items == #PARTS + 1, 'a name the game spells another way is known')
check(count('on sale at the vehicle merchants') == 1, 'and it is logged once')
shop.gone = true
shop = newShop(true)
loop()
loop()
check(count('FAILED: the schematics did not go on sale') == 1, 'an offer that did not take its price is named, once')
shop.gone, itemTable.gone = true, true

-- a tree without the Sandcrawler (a game update)
fresh.gone = true
local bare = newTree({}, {})
loop()
loop()
check(count('FAILED: the Sandcrawler is not on the tech tree\'s page Vehicles') == 1 and count('FAILED: the Sandcrawler is not on the tech tree\'s page Uniques') == 1,
    'a tree that changed is named, once a page')
check(#entries(bare, 2) == 0 and #entries(bare, 3, 'Uniques') == 0, 'and nothing is put anywhere')

-- tanks as they are made
local saved = { m_bIsDeprecated = true }
born.DuneTankVehicle(saved)
check(saved.m_bIsDeprecated == false, 'a tank being made is not deprecated any more')
born.DuneTankVehicle(setmetatable({}, { __index = function() error('gone') end }))
check(count('FAILED: a tank could not be kept') == 1, 'a tank that cannot be read is logged, not an error')

-- hulls as they are made: the tank's is told where its turret is, another vehicle's is left alone
do
    local tell = born.DuneVehicleTurretSeatAnimInstance
    local function body(class, slot)
        local kind = object('AnimBlueprintGeneratedClass', class)
        return object(class, class .. '_1', { m_TurretModuleType = slot, GetClass = function() return kind end })
    end
    local hull, buggy = body('AB_CH_4MGC_Body_C', 0), body('AB_CH_Buggy_Body_C', 3)
    tell(hull) tell(buggy)
    check(hull.m_TurretModuleType == 8, 'the tank\'s hull knows where its turret is, so its hatch opens')
    check(buggy.m_TurretModuleType == 3, 'another vehicle\'s is left as it is')
    tell(body('AB_CH_4MGC_Body_C', 0))
    check(count('the hull knows its turret') == 1, 'said once')
    tell(setmetatable({}, { __index = function() error('gone') end }))
    check(count('FAILED: a hull does not know its turret') == 1, 'a hull that cannot be read is logged, not an error')
end

-- an extra's entry that is no good: never listed nor named, tried once; the tank is there all the same
for _, case in ipairs({ { 'root', 'could not be kept alive' }, { 'recipe', 'did not take its recipe' } }) do
    broken, made, objects, logs = case[1], {}, { tank, crawler }, {}
    dofile('RegisTank/Scripts/main.lua')
    local t = newTree({ { crawler, true } })
    local s = object('TechKnowledgeSubsystem', 'TechKnowledgeSubsystem_3', { m_ItemNodeMap = map({ { name('A'), crawler } }) })
    loop()
    loop()
    check(#made == ALL, 'a bad entry (' .. case[1] .. ') is tried once')
    for _, x in ipairs(EXTRAS) do check(count('FAILED: the ' .. x[1] .. '\'s entry ' .. case[2]) == 1, 'and named, once (' .. x[1] .. ')') end
    check(#entries(t, 3, 'Uniques') == 1, 'and no unique one is listed (' .. case[1] .. ')')
    check(#entries(t, 2) == 2 and entries(t, 2)[2][1] == tank and #s.m_ItemNodeMap.items == 4, 'and only the tank goes into the game (' .. case[1] .. ')')
end

-- the row file: what WiseCore is asked to do
package.path = 'WiseCore/Scripts/?.lua;' .. package.path
-- loaded the way the game does it: WiseCore gives a row file no globals (0.5.6 used `math`, no row was made and the tank lost its parts)
local rows, items = assert(require('pieces').loadFile('RegisTank/WiseCore/rows.lua', function(path)
    local f = assert(io.open(path))
    local text = f:read('a')
    f:close()
    return text
end)), {}
local modules, welds, placed, copies, kept, boosts = {}, {}, {}, {}, {}, {} -- (a part has two rows: its item, and what it does once it is on the tank)
for i, r in ipairs(rows) do
    local bad = require('pieces').checkRow(r)
    check(#bad == 0, 'row edit ' .. i .. ' is one WiseCore takes: ' .. table.concat(bad, '; '))
    if r.row == 'Tank' then
        local slot = r.ids['m_CraftingSchematic.m_VehicleSlots']
        welds[slot.add] = slot.with
    end
    kept[#kept + 1] = (r.asset or r.tables and r.tables[1] or ''):match('(SDT_TechTreeCategories)$') or (r.asset or ''):match('(DA_GRP_Tank)$')
    if r.row and r.tables[1]:find('CDT_PlaceableData$') and r.tables[2]:find('DT_PlaceableData_Vehicle$') then placed[r.row] = r.text.m_DisplayName
    elseif r.row and r.tables[1]:find('DT_ItemTable') then copies[r.row] = r
    elseif r.row and r.tables[1]:find('DT_VehicleBoostModules$') then boosts[r.row] = r
    elseif r.row then (r.tables[1]:find('Modules$') and modules or items)[r.row] = r end
end
check(items.TankFire_6.tags['StaticData.ItemTags'][1]:find('VehicleExtra', 1, true) and items.TankEngine_6.tags['StaticData.ItemTags'][1]:find('VehicleBase', 1, true),
    'the flamethrower is an extra of the tank, the engine a base part')
check(items.TankChoamShield.from == 'D_TankChoamShield' and items.TankChoamShield.tags['StaticData.ItemTags'][1]:find('VehicleExtra', 1, true)
    and items.VehicleShieldAbility.tags['StaticData.ItemTags'][1] == 'Items.Abilities.Vehicle', 'the shield is an extra too, and its switch a vehicle ability')
-- the parts the game ships switched off: every one on again, named and described, with a stats card
for _, r in ipairs({ 'TankChassis_6', 'TankHull_6', 'TankHullFront_6', 'TankEngine_6', 'TankGenerator_6', 'TankLocomotion_6', 'TankFire_6',
    'TankDart_6', 'TankBoost_6', 'TankInventory_6', 'TankChoamShield' }) do
    local p = items[r]
    check(p.values.bIsDeprecated == false and p.text['StaticData.Name']:find('^Regis Tank ') and #p.text['StaticData.LongDesc'] > 20
        and p.objects['StaticData.InfoCard'] and #p.tags['StaticData.ItemTags'] == 1, r .. ' is a whole part')
    for _, t in pairs(p.text) do check(not t:find('DEPRECATED', 1, true) and not t:find('Sandbike', 1, true), r .. ': a text of its own') end
end
for _, r in ipairs({ 'TankDart_6', 'TankBoost_6', 'TankInventory_6' }) do
    check(items[r].tags['StaticData.ItemTags'][1] == items.TankFire_6.tags['StaticData.ItemTags'][1], r .. ' is an extra')
end
for _, r in ipairs({ 'TankBoost_6', 'TankInventory_6', 'TankGenerator_6', 'TankHullFront_6' }) do
    local t = modules[r].tables
    check(#t == 2 and t[1]:find('CDT_BaseVehicleModules$') and t[2]:find('DT_Tank_Modules$'), r .. ': what it does is changed in both tables')
end
local ability = modules.TankBoost_6.ids['m_StaticData.AbilityItems']
check(ability.id == 'TemplateId' and ability.add == 'BoostAbility' and ability.instead == 'BoostOneShotAbility',
    'the booster gives the boost of the other vehicles, the one without a cooldown')
check(modules.TankGenerator_6.values['m_StaticData.m_bPolarGrade'] == true, 'the power supply unit runs in the Polar Cap')
local cold = 0
for _, r in pairs(modules) do cold = cold + (r.values and r.values['m_StaticData.AddedColdProtection'] or 0) end
check(cold == 35 and modules.TankHullFront_6.values['m_StaticData.AddedColdProtection'] == 35, 'the cockpit protects from the cold, and no other part adds to it')
check(boosts.TankBoost_6.values.m_GroundVehicleBoostForce == 2 * 9000000, 'the boost pushes twice as hard as the game\'s')
local store = modules.TankInventory_6.values
check(store['m_StaticData.NumInventorySlots'] == 10 and store['m_StaticData.m_MaxInventoryVolume'] == 500, 'the storage has twice the game\'s 5 slots and 250')
check(items.C4GC_MainTurret_Frame_1.values['StaticWeaponData.m_DamageValue'] == 40, 'a dart does four times the game\'s 10')
local EVENTS = '/Game/Dune/Audio/Events/AAA_NEW/'
local shot = items.WP_Vehicle_Tank_Heavy_Dart_Gun.soft
check(shot.m_AudioEventOnFire == EVENTS .. 'Weapons/WP_Guns/WP_SmugglerRifle/AD_WP_Gun_SmugglerRifle_Shot.AD_WP_Gun_SmugglerRifle_Shot'
    and shot.m_AudioEventReload == EVENTS .. 'Weapons/WP_Guns/WP_SmugglerRifle/AD_WP_Gun_SmugglerRifle_Reload.AD_WP_Gun_SmugglerRifle_Reload'
    and not shot.m_AudioEventImpact, 'the dart gun shoots and reloads with a rifle\'s sounds, and keeps its own for a hit')
check(items.C4GC_MainTurret_Frame_1.soft['StaticWeaponData.m_FireMuzzleFX']:find('%.' .. flash:GetFName():ToString() .. '$')
    and #items.C4GC_MainTurret_Frame_1.tables == 2, 'its flash, the one the script gives its smoke, is loaded at the main menu')
local flameSound = items.WP_Vehicle_Tank_Flamethrower.soft
check(flameSound.m_AudioEventOnFire == EVENTS .. 'Weapons/WP_Guns/WP_FlameThrower/AD_WP_Gun_FlameThrower_Ignite.AD_WP_Gun_FlameThrower_Ignite', 'the flamethrower with the hand-held one\'s')
local classes = {}
for _, r in ipairs(rows) do if r.class then classes[r.class:match('[^.]+$')] = r end end
do
    local r = classes.BP_Tank_CHOAM_C
    check(r.soft['m_AudioEvents.m_BoostStart'] == EVENTS .. 'Vehicles/VEH_Buggy/VEH_Buggy_SMU/AD_VEH_Buggy_SMU_Boost_Start.AD_VEH_Buggy_SMU_Boost_Start'
        and r.soft['m_AudioEvents.m_BoostStop'] == EVENTS .. 'Vehicles/VEH_Buggy/VEH_Buggy_SMU/AD_VEH_Buggy_SMU_Boost_Stop.AD_VEH_Buggy_SMU_Boost_Stop'
        and r.soft['m_AudioEvents.m_EngineStart'] == EVENTS .. 'Vehicles/VEH_Sandcrawler/VEH_Sandcrawler_CHO/AD_VEH_Sandcrawler_CHO_Engine_Start.AD_VEH_Sandcrawler_CHO_Engine_Start',
        'the tank boosts with the buggy\'s sounds and drives with the Sandcrawler\'s')
    local o, SHIELD = r.objects, EVENTS .. 'ToolsGadgets/GAD_Shields/GAD_Shields_Characters/AD_GAD_Shields_Characters_'
    check(o['m_AudioEvents.m_ShieldHit'] == SHIELD .. 'Start.AD_GAD_Shields_Characters_Start' and o['m_AudioEvents.m_ShieldHitMeleed'] == SHIELD .. 'Stop.AD_GAD_Shields_Characters_Stop'
        and o['m_AudioEvents.m_ShieldDepleted'] == SHIELD .. 'Break.AD_GAD_Shields_Characters_Break', 'the shield\'s sounds are where shield.lua takes them from')
    check(not o['m_AudioEvents.m_ShieldActivated'] and not o['m_AudioEvents.m_ShieldDeactivated'], 'and the game does not play them too')
end
local flame = items.TankChoam_Flamethrower_Frame.values
check(flame['StaticWeaponData.m_MaximumRange'] == 5000 and flame['StaticWeaponData.m_FlameRadius'] == 500,
    'the flame reaches 50 m and is 1.5 m wide to each side 15 m away')
-- The game first drops every target outside the cone that frightens (its radius over the reach plus that radius), then looks at the flame's.
check(flame['StaticWeaponData.m_DamageValue'] == 10 * 6, 'the flame does ten times the game\'s damage')
local reach, scare = flame['StaticWeaponData.m_MaximumRange'], flame['StaticWeaponData.m_FlameIntimidationRadius'] or 100
check(scare / (reach + scare) > flame['StaticWeaponData.m_FlameRadius'] / reach, 'the cone that frightens covers the whole flame')
check(welds.TankChoamShield == 'TankBoost_6', 'the welder takes the shield where it takes the boost')

-- the unique parts
for part, normal in pairs({ TankEngine_Unique_Accelerate_06 = 'TankEngine_6', TankHull_Unique_ArmorIncrease_06 = 'TankHull_6', TankDart_Unique_DmgIncrease_06 = 'TankDart_6' }) do
    local p, permit = items[part], items[part .. '_Schematic']
    local tags, own = p.tags['StaticData.ItemTags'], permit.tags['StaticData.ItemTags']
    check(p.from == normal and welds[part] == normal, part .. ' is made from the normal part and is welded on where that one is')
    check(p.values.bIsDeprecated == false and #p.text['StaticData.LongDesc'] > 20 and #p.text['StaticData.ShortDesc'] > 10
        and p.objects['StaticData.InfoCard'] == items[normal].objects['StaticData.InfoCard'], part .. ' is a whole part')
    check(#tags == 2 and tags[1] == items[normal].tags['StaticData.ItemTags'][1] and tags[2] == 'Rarity.Rare', part .. ' has the normal part\'s tag and the unique one')
    check(permit.values.bIsDeprecated == false and permit.from == nil and own[1]:gsub('Schematics', 'Holsters') .. '.TankChoam' == tags[1] and own[3] == 'Rarity.Rare',
        part .. '\'s schematic is on, among those of the same kind of part')
end
-- the welder: each part under the name its item has, none with the game's "[DEPRECATED]"
local PLACED = { TankChoamShield = 'TankChoam_Shield_Placeable' }
for _, u in ipairs(UNIQUES) do PLACED[u[2]] = u[3] end
local shown = 0
for id, r in pairs(items) do
    if r.text and id ~= 'VehicleShieldAbility' then
        local at = PLACED[id] or id:gsub('_6$', 'Placeable_6')
        check(placed[at] == r.text['StaticData.Name'], id .. ' has its item\'s name in the welder')
        shown = shown + 1
    end
end
check(shown == 14, 'all fourteen parts')
for _, u in ipairs(UNIQUES) do
    local c = copies[u[2]]
    check(c.from == items[u[2]].from and c.tables[1]:find('DT_ItemTableBuildables$'), 'the welder is told of the ' .. u[1])
end
check(copies.TankEngine_Unique_Accelerate_06.tables[2]:find('DT_ItemTableWeapons$') and not copies.TankHull_Unique_ArmorIncrease_06.tables[2],
    'the unique engine gets the condition the game forgot, the other two have theirs')
local plated, gun = modules.TankHull_Unique_ArmorIncrease_06, items.TankDart_MainTurret_Unique_DmgIncrease_Frame_06
check(#plated.tables == 2 and plated.values['m_StaticData.ArmorValue'] == 2500 and plated.objects['m_StaticData.DamageMitigationDataAsset']:find('DmgM_Tank_Hull$'),
    'the plated hull has 2500 armor and the normal hull\'s protection, in both tables')
check(#gun.tables == 2 and gun.values['StaticWeaponData.m_DamageValue'] == 88 and gun.soft['StaticWeaponData.m_FireTracerFX']:find('HeavyDart_$')
    and not items.TankDart_MainTurret_Unique_DmgIncrease_Ammo_06,
    'the unique dart turret does four times the game\'s 22, with the normal one\'s tracer, and keeps the flash it has')
check(modules.TankDart_Unique_DmgIncrease_06.soft['m_WeaponModuleStats.WeaponHudIcon']:find('T_UI_IconVehCH4MGCSideTurret_S$'),
    'its picture beside the ammunition is the small one, like the normal gun\'s')
check(table.concat(kept, ' ') == 'SDT_TechTreeCategories DA_GRP_Tank', 'the tech tree and the tank\'s entry are loaded at the main menu')

io.write(string.format('RegisTank main_test: %d checks passed\n', passed))
