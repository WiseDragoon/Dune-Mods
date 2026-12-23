-- Regis Tank (single-player): the tank the game ships but hides, back in the tech tree (research/regis_tank.md).
-- Its parts are rows of the game's item table: WiseCore restores them (WiseCore/rows.lua). This script does the rest, in memory only:
--   * the tree: lists the tank's group beside the Sandcrawler's (Vehicles, Plastanium Products), and the tank's weapons and extras, whose
--     entries it makes: the game has none. A weapon or an extra is an entry of its own there, like the buggy's rocket launcher
--   * the tree's page of unique recipes: the unique parts', made the same way. The game finds what a schematic makes through its entry too:
--     without one the shop shows no stats
--   * the names the game knows tech by and the list its search box looks in, both built from the tree when a world loads: WiseCore has the
--     tree loaded at the main menu (WiseCore/rows.lua), so the entries are in it by then. If a world loads first, adds the names, else they
--     can't be bought; only the search box misses them, until the next world load
--   * the upgrade step that makes a character forget the tank: emptied
--   * a tank being made, a saved one too: its deprecated flag cleared before the game looks at it, else the game deletes the tank
--   * the shield's key: shield.lua
--   * the shield's price: the game's recipe for it is a stub (13 Plastanium Ingots)
--   * the unique parts' schematics: on sale at the vehicle merchants, the game has them nowhere
--   * the unique parts in the welder: each linked to what the welder puts on the tank for it
--   * stats cards without lines that are wrong for a tank: cards.lua
--   * the dart guns' flash: the smoke the game left out, which showed as a pink square
--   * the turret's hatch: open while someone sits in the turret
-- Cost: every 2 s, the length of two lists of the tree (their 500 names are read once), the shield's recipe, the unique parts' three links and the
-- merchants' ten offers. A world load can bring back the game's own table, so it goes on.
local TAG, VERSION = '[RegisTank] ', '1.0.0'
local PASS_MS = 2000
local shield = require('shield')
local TANK = 'DA_GRP_Tank'
local INTEL = 40 -- (what the game asks for the buggy's launcher, boost and storage of the same tier)
local EXTRAS = {
    { what = 'flamethrower', name = 'DA_REQ_T6TankFlamethrower', recipe = 'T5_Vehicle_TankChoamFlamethrower_Recipe' },
    { what = 'dart gun', name = 'DA_REQ_T6TankDartGun', recipe = 'T5_Vehicle_TankChoamHeavyDartCannon_Recipe' },
    { what = 'shield', name = 'DA_REQ_T6TankShield', recipe = 'T5_Vehicle(Ground)_TankShieldModule_Recipe',
        -- the user's price (2026-12-22): the best personal shield's, times what the tank's power supply unit costs over the best power pack
        water = 2125, price = {
            { 'T6RefinedResourceA', 119 }, -- Plastanium Ingot
            { 'OldImperialComponent2', 138 }, -- Particle Capacitor
            { 'CobaltBar', 88 }, -- Cobalt Paste
            { 'T6HoltzmanActuator', 44 }, -- Improved Holtzman Actuator
            { 'MelangeSpice', 102 }, -- Spice Melange
        } },
    { what = 'booster', name = 'DA_REQ_T6TankBoost', recipe = 'ChoamTankBoostRecipe' },
    { what = 'storage', name = 'DA_REQ_T6TankInventory', recipe = 'ChoamTankInventoryRecipe' },
}

-- The unique parts: a schematic makes one part, and one of each is in stock until the merchant restocks (once a day). The user's price (2026-12-22).
-- `welded` is the part in the welder.
local UNIQUES = {
    { what = 'unique engine', part = 'TankEngine_Unique_Accelerate_06', welded = 'TankEnginePlaceable_Unique_Accelerate_06' },
    { what = 'unique hull', part = 'TankHull_Unique_ArmorIncrease_06', welded = 'TankHullPlaceable_Unique_ArmorIncrease_06' },
    { what = 'unique dart turret', part = 'TankDart_Unique_DmgIncrease_06', welded = 'TankDartPlaceable_Unique_DmgIncrease_06' },
}
for _, u in ipairs(UNIQUES) do u.name, u.recipe = 'DA_REQ_' .. u.part, u.part .. '_recipe' end
local MERCHANTS = 'Vehicle_Default' -- the list of goods of Beatriz Luna (Arrakeen) and Kahraman Reis (Harko Village)
local PRICE, STOCK = 300000, 1 -- (Solari; the game multiplies the first with the item's own price, 1 for a schematic)
local FLASH = 'NS_VFX_Veh_Tank_MGunMuzzleFlash_02'
local SMOKE = '/Game/Dune/Effects/Weapons/Ranged/Weapons/HeavyPistol/MI_VFX_Wpn_MuzzleSmoke.MI_VFX_Wpn_MuzzleSmoke'
local NOT_SOLD, NOT_LOOT = 'Items.ExcludeFromPlayerBuyingFromVendor', 'Items.ExcludeFromLootSystem'

-- The tree's pages the entries go on, each in the section that has the entry `beside` (the game sorts a section itself: by cost, then by name).
-- `suggested` is what the game has for its own there: whether the page of suggestions may list them.
local GROUP = { what = 'tank' }
local PAGES = {
    { name = 'Vehicles', beside = 'DA_GRP_Sandcrawler', suggested = true, entries = { GROUP, table.unpack(EXTRAS) } },
    { name = 'Uniques', beside = 'DA_REQ_Plastanium_High-speedSandcrawlerEngine', suggested = false, entries = UNIQUES },
}

local function log(text) print(TAG .. text .. '\n') end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function nameOf(o) return valid(o) and o:GetFName():ToString() or '' end

-- A game asset by class and name, once the game has loaded it (listing a class is cheap; looking up a path that isn't there is not).
local assets = {}
local function loaded(class, name)
    if valid(assets[name]) then return assets[name] end
    assets[name] = nil
    for _, o in ipairs(FindAllOf(class) or {}) do
        if nameOf(o) == name and not o:HasAnyFlags(EObjectFlags.RF_NeedLoad) and not o:HasAnyFlags(EObjectFlags.RF_NeedPostLoad) then
            assets[name] = o
            return o
        end
    end
end

-- The steps: each returns what it did, or nil when there is nothing to do or the game isn't there yet.
-- An extra's or a unique part's `node` is its entry: nil until it is made, false when that failed (tried once).
local function make(extra, intel)
    if extra.node ~= nil then return end
    local tank = loaded('TechTreeNodeDataGroup', TANK)
    if not tank then return end
    extra.node = false
    -- Kept alive for good (root set): no file of the game holds it, and a freed entry in the tree would crash the game.
    local node = StaticConstructObject(StaticFindObject('/Script/DuneSandbox.TechTreeNodeDataRecipe'), tank, FName(extra.name), EObjectFlags.RF_MarkAsRootSet)
    if not valid(node) or not node:HasAnyInternalFlags(EInternalObjectFlags.RootSet) then error('the ' .. extra.what .. '\'s entry could not be kept alive', 0) end
    node.m_RecipeID.Name = FName(extra.recipe)
    node.m_IntelPointsCost = intel
    node.m_AdditionalChargesIntelPointsCost = intel
    node.m_AdditionalChargesCount = 0
    if node.m_RecipeID.Name:ToString() ~= extra.recipe then error('the ' .. extra.what .. '\'s entry did not take its recipe', 0) end
    extra.node = node
end

local function show(page)
    local tree = loaded('DataTable', 'SDT_TechTreeCategories')
    GROUP.node = loaded('TechTreeNodeDataGroup', TANK)
    if not (tree and GROUP.node) then return end
    local row = tree:FindRow(page.name)
    if not row then error('the tech tree has no page ' .. page.name, 0) end
    local sections = row.m_SubCategories
    if page.home and #sections >= page.home and #sections[page.home].m_ItemNodes == page.length then return end -- (as it was left)
    local home, there = nil, {}
    sections:ForEach(function(i, e)
        e:get().m_ItemNodes:ForEach(function(k)
            local name = nameOf(k:get()):lower() -- (a name's case is that of whoever used it first)
            if name == page.beside:lower() then home = i end
            there[name] = true
        end)
    end)
    if not home then error('the Sandcrawler is not on the tech tree\'s page ' .. page.name .. ': no place to put the tank', 0) end
    local nodes, added = sections[home].m_ItemNodes, {}
    for _, entry in ipairs(page.entries) do
        if entry.node and not there[nameOf(entry.node):lower()] then
            nodes:Add(entry.node, page.suggested)
            added[#added + 1] = entry.what
        end
    end
    page.home, page.length = home, #nodes
    if #added > 0 then return 'in the tech tree, page ' .. page.name .. ': ' .. table.concat(added, ', ') end
end

-- Added to what the recipe asks for already (the stub's ingots get their new number), so it is never free. The water goes last: with it in
-- place the price is whole.
local function price(extra)
    local recipes = loaded('DataTable', 'DT_ItemsCraftingRecipes')
    if not recipes then return end
    local row = recipes:FindRow(extra.recipe)
    if not row then error('the ' .. extra.what .. ' has no recipe', 0) end
    local cost = row.Recipe.IngredientsPerQuality[1]
    if cost.m_WaterIngredientAmount == extra.water then return end
    for _, p in ipairs(extra.price) do cost.Ingredients:Add({ Name = FName(p[1]) }, { Amount = p[2] }) end
    local has, n = {}, 0
    cost.Ingredients:ForEach(function(item, needed) has[item:get().Name:ToString()] = needed:get().Amount n = n + 1 end)
    for _, p in ipairs(extra.price) do if has[p[1]] ~= p[2] then n = 0 end end
    if n ~= #extra.price then error('the ' .. extra.what .. ' did not take its price', 0) end
    cost.m_WaterIngredientAmount = extra.water
    return 'the ' .. extra.what .. ' has its price'
end

-- The unique parts' schematics at the vehicle merchants. None is offered before WiseCore has switched it and its part on: the game would delete
-- what the player paid for.
local function sell()
    local vendors, items = loaded('DataTable', 'DT_VendorTable'), loaded('CompositeDataTable', 'CDT_BaseItems')
    if not (vendors and items) then return end
    local list = vendors:FindRow(MERCHANTS)
    if not list then error('the vehicle merchants have no list of goods', 0) end
    local offers = list.SpecificItemsThatPlayerCanBuy
    local function each(act) -- act(its offer) for each of ours on the list
        offers:ForEach(function(item, offer)
            local name = item:get().Name:ToString():lower()
            for _, u in ipairs(UNIQUES) do if name == (u.part .. '_Schematic'):lower() then act(offer:get().DataPerQualityLevel) end end
        end)
    end
    local function onSale()
        local n = 0
        each(function(grades) grades:ForEach(function(_, g)
            if g:get().PercentToApplyOnBaseItemPrice == PRICE and g:get().StockAmount == STOCK then n = n + 1 end
        end) end)
        return n == #UNIQUES
    end
    if onSale() then return end
    for _, u in ipairs(UNIQUES) do
        local item, permit = items:FindRow(u.part), items:FindRow(u.part .. '_Schematic')
        if not (item and permit) or item.bIsDeprecated or permit.bIsDeprecated then return end
        -- The tag that keeps it out of the shops makes way for one it has already: a list can't be made shorter from here.
        local tags = permit.StaticData.ItemTags.GameplayTags
        for i = 1, #tags do
            if tags[i].TagName:ToString() == NOT_SOLD then
                tags[i] = { TagName = FName(NOT_LOOT) }
                if tags[i].TagName:ToString() ~= NOT_LOOT then error('a schematic did not take its tag', 0) end
            end
        end
    end
    for _, u in ipairs(UNIQUES) do offers:Add({ Name = FName(u.part .. '_Schematic') }, {}) end
    -- (grade 0: a schematic without grades. Filled in place: an offer's grades are a map inside the map)
    each(function(grades) grades:Add(0, { PercentToApplyOnBaseItemPrice = PRICE, StockAmount = STOCK, Currency = { Name = FName('Solaris') } }) end)
    if not onSale() then error('the schematics did not go on sale', 0) end
    return 'the schematics of its unique parts are on sale at the vehicle merchants'
end

-- The welder takes an item for the part its row here names. WiseCore copies the normal parts' rows, which name the normal part.
local function link()
    local items = loaded('DataTable', 'DT_ItemTableBuildables')
    if not items then return end
    local linked
    for _, u in ipairs(UNIQUES) do
        local row = items:FindRow(u.part)
        if not row then return end -- (WiseCore has not been here yet)
        local welder = row.BuildableStats
        local function done() return welder.BuildableType:ToString():lower() == u.welded:lower() end
        if not done() then
            welder.BuildableType = FName(u.welded)
            if not done() then error('the ' .. u.what .. ' could not be linked to its part in the welder', 0) end
            linked = 'the welder knows the unique parts'
        end
    end
    return linked
end

-- The flash's smoke has no material: the game shipped the tank's flash without it, and draws a big pink square for each puff. It gets the
-- smoke of the game's hand-held guns. Never switch a part of an effect off instead (bIsEnabled): that crashed the game (2026-12-23).
local function giveSmoke()
    local flash = loaded('NiagaraSystem', FLASH)
    if not flash then return end
    local smoke = StaticFindObject(flash:GetFullName():match('%S+$') .. ':NE_VFX_Wpn_Smug_EjectionSteam_01001_1.NiagaraSpriteRendererProperties_0')
    if not valid(smoke) then error('the dart guns\' flash has no smoke where it was', 0) end
    if valid(smoke.Material) then return end
    local material = StaticFindObject(SMOKE)
    if not valid(material) then material = LoadAsset(SMOKE) end
    if not valid(material) then error('the smoke for the dart guns\' flash was not found', 0) end
    smoke.Material = material
    if not valid(smoke.Material) then error('the dart guns\' flash did not take its smoke', 0) end
    return 'the dart guns\' flash has its smoke'
end

local taught = {} -- the tech systems done, by address
local function teachNames()
    local tank = loaded('TechTreeNodeDataGroup', TANK)
    if not tank then return end
    for _, system in ipairs(FindAllOf('TechKnowledgeSubsystem') or {}) do
        if valid(system) and not taught[system:GetAddress()] and not system:GetFullName():find('Default__', 1, true) then
            local known, total, added = {}, 0, 0
            system.m_ItemNodeMap:ForEach(function(k) total = total + 1 known[k:get():ToString()] = true end)
            if total > 0 then -- (empty: the game hasn't built it yet)
                local function add(name, node)
                    if not known[name] then system.m_ItemNodeMap:Add(FName(name), node) added = added + 1 end
                end
                add(TANK, tank)
                tank.m_GroupNodes:ForEach(function(_, e) add('RCP_' .. e:get().m_RecipeID.Name:ToString(), e:get()) end)
                for _, page in ipairs(PAGES) do
                    for _, entry in ipairs(page.entries) do if entry.recipe and entry.node then add('RCP_' .. entry.recipe, entry.node) end end
                end
                taught[system:GetAddress()] = true
                return string.format('the tank can be bought: %d of its names added to the %d the game knows', added, total)
            end
        end
    end
end

local function keepLearned()
    local upgrades = loaded('TechTreeUpgrades', 'DA_TechTreeUpgrades')
    if not upgrades then return end
    local emptied
    upgrades.Upgrades:ForEach(function(_, u)
        u:get().UpgradeSteps:ForEach(function(_, s)
            local step = s:get()
            if #step.EntriesToUnlearn == 1 and nameOf(step.EntriesToUnlearn[1]) == TANK then
                step.EntriesToUnlearn:Empty()
                step.IntelPointsToRefund = 0
                emptied = 'a learned tank stays learned'
            end
        end)
    end)
    return emptied
end

local STEPS = {}
for _, extra in ipairs(EXTRAS) do
    STEPS[#STEPS + 1] = function() return make(extra, INTEL) end
    if extra.price then STEPS[#STEPS + 1] = function() return price(extra) end end
end
for _, u in ipairs(UNIQUES) do STEPS[#STEPS + 1] = function() return make(u, 0) end end -- (0: learned from a schematic, like the game's own)
for _, page in ipairs(PAGES) do STEPS[#STEPS + 1] = function() return show(page) end end
STEPS[#STEPS + 1] = teachNames
STEPS[#STEPS + 1] = keepLearned
STEPS[#STEPS + 1] = link
STEPS[#STEPS + 1] = sell
STEPS[#STEPS + 1] = giveSmoke
for _, step in ipairs(require('cards')(loaded)) do STEPS[#STEPS + 1] = step end
STEPS[#STEPS + 1] = shield.pass

local said = {}
local function say(text) if not said[text] then said[text] = true log(text) end end
LoopInGameThreadWithDelay(PASS_MS, function()
    for _, step in ipairs(STEPS) do
        local ok, text = pcall(step)
        if text then say(ok and text or ('FAILED: ' .. tostring(text))) end
    end
end)

NotifyOnNewObject('/Script/DuneSandbox.DuneTankVehicle', function(tank)
    local ok, why = pcall(function() if tank.m_bIsDeprecated then tank.m_bIsDeprecated = false end end)
    if not ok then say('FAILED: a tank could not be kept: ' .. tostring(why)) end
end)
-- The hull opens its hatch and turns its ring when its turret is manned, but the game never told the tank's where its turret is. The buggy's
-- knows. Set on each hull as it is made: the default of its class doesn't reach it (research/regis_tank.md).
local HULL, WEAPON_SLOT = 'AB_CH_4MGC_Body_C', 8 -- (EVehicleModuleType::UtilitySlot2, where the tank's weapon goes)
NotifyOnNewObject('/Script/DuneSandbox.DuneVehicleTurretSeatAnimInstance', function(body)
    local ok, why = pcall(function()
        if nameOf(body:GetClass()) ~= HULL then return end
        body.m_TurretModuleType = WEAPON_SLOT
        return 'the hull knows its turret, so its hatch opens'
    end)
    if why then say(ok and why or ('FAILED: a hull does not know its turret: ' .. tostring(why))) end
end)
shield.start(log) -- (every press is logged, not only the first)
log('ready (' .. VERSION .. ')')
