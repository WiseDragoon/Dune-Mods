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
function Array.ForEach(a, fn) for i, v in ipairs(a.items) do fn(i, get(v)) end end
function Array.Empty(a) a.items = {} end
local function array(items) return setmetatable({ items = items }, Array) end
local Map = {}
Map.__index = Map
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
function StaticFindObject(path) return path == '/Script/DuneSandbox.TechTreeNodeDataRecipe' and recipeClass or nil end
function StaticConstructObject(class, outer, n, flags)
    assert(class == recipeClass and outer.class == 'TechTreeNodeDataGroup' and flags == EObjectFlags.RF_MarkAsRootSet)
    local id = broken == 'recipe' and setmetatable({}, { __newindex = function() end, __index = { Name = name('None') } }) or { Name = name('None') }
    local o = object('TechTreeNodeDataRecipe', n:ToString(), { m_RecipeID = id, m_AdditionalChargesCount = 1 })
    o.HasAnyInternalFlags = function(_, f) return f == EInternalObjectFlags.RootSet and broken ~= 'root' end
    made[#made + 1] = o
    return o
end
local logs, loop, born = {}, nil, nil
print = function(s) logs[#logs + 1] = s end
local function count(text) local n = 0 for _, l in ipairs(logs) do if l:find(text, 1, true) then n = n + 1 end end return n end
function LoopInGameThreadWithDelay(_, fn) loop = fn end
function NotifyOnNewObject(path, fn) assert(path == '/Script/DuneSandbox.DuneTankVehicle') born = fn end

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
local function newTree(entries)
    local pages = { Vehicles = { m_SubCategories = array({ { m_ItemNodes = map({ { object('X', 'DA_GRP_SandbikePack'), true } }) },
        { m_ItemNodes = map(entries) } }) } }
    return object('DataTable', 'SDT_TechTreeCategories', { FindRow = function(_, r) return pages[r] end, pages = pages })
end
local tree = newTree({ { crawler, true } })
local function entries(t, i) return t.pages.Vehicles.m_SubCategories[i].m_ItemNodes.items end
loop()
check(#entries(tree, 2) == 1 and #made == 0, 'the tank\'s group is still loading: not touched')
tank.busy = false
loop()
loop()
local FLAMETHROWER, SHIELD = 'T5_Vehicle_TankChoamFlamethrower_Recipe', 'T5_Vehicle(Ground)_TankShieldModule_Recipe'
local weapon, shield = made[1], made[2]
check(entries(tree, 2)[2][1] == tank and entries(tree, 2)[2][2] == true, 'the tank is listed beside the Sandcrawler')
check(#made == 2, 'the flamethrower\'s and the shield\'s entries are made, once each')
for _, e in ipairs({ { weapon, 'DA_REQ_T6TankFlamethrower', FLAMETHROWER }, { shield, 'DA_REQ_T6TankShield', SHIELD } }) do
    check(e[1]:GetFName():ToString() == e[2] and e[1].m_RecipeID.Name:ToString() == e[3]
        and e[1].m_IntelPointsCost == 40 and e[1].m_AdditionalChargesIntelPointsCost == 40 and e[1].m_AdditionalChargesCount == 0, e[2] .. ': its recipe, for 40 intel')
end
check(#entries(tree, 2) == 4 and entries(tree, 2)[3][1] == weapon and entries(tree, 2)[3][2] == true
    and entries(tree, 2)[4][1] == shield and entries(tree, 2)[4][2] == true, 'and listed after the tank; each once')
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
    and names['RCP_' .. FLAMETHROWER] == 1 and names['RCP_' .. SHIELD] == 1 and #system.m_ItemNodeMap.items == 6,
    'the missing names are added, once each')
local second = object('TechKnowledgeSubsystem', 'TechKnowledgeSubsystem_2', { m_ItemNodeMap = map({ { name('A'), crawler } }) })
loop()
check(#second.m_ItemNodeMap.items == 6, 'a tech system made later gets them too')

-- the step that unlearns the tank
local other = object('X', 'DA_REC_SteelWeldingMaterial')
local mine = { EntriesToUnlearn = array({ tank }), IntelPointsToRefund = 60 }
local welding = { EntriesToUnlearn = array({ other }), IntelPointsToRefund = 5 }
object('TechTreeUpgrades', 'DA_TechTreeUpgrades', { Upgrades = array({ { UpgradeSteps = array({ mine }) }, { UpgradeSteps = array({ welding }) } }) })
loop()
check(#mine.EntriesToUnlearn == 0 and mine.IntelPointsToRefund == 0, 'the step no longer unlearns the tank, nor refunds it')
check(#welding.EntriesToUnlearn == 1 and welding.IntelPointsToRefund == 5, 'the other steps are untouched')

-- a world load brings back the game's own table
tree.gone = true
local fresh = newTree({ { crawler, true } })
loop()
check(#entries(fresh, 2) == 4 and entries(fresh, 2)[3][1] == weapon and entries(fresh, 2)[4][1] == shield and #made == 2,
    'all are put into a table that was loaded again, the same ones')
check(count('the tank is in the tech tree') == 1 and count('its flamethrower is in the tech tree') == 1
    and count('its shield is in the tech tree') == 1, 'and it is logged once')

-- a tree without the Sandcrawler (a game update)
fresh.gone = true
newTree({})
loop()
loop()
check(count('FAILED: the Sandcrawler is not in the tech tree') == 1, 'a tree that changed is named, once')

-- tanks as they are made
local saved = { m_bIsDeprecated = true }
born(saved)
check(saved.m_bIsDeprecated == false, 'a tank being made is not deprecated any more')
born(setmetatable({}, { __index = function() error('gone') end }))
check(count('FAILED: a tank could not be kept') == 1, 'a tank that cannot be read is logged, not an error')

-- an extra's entry that is no good: never listed nor named, tried once; the tank is there all the same
for _, case in ipairs({ { 'root', 'could not be kept alive' }, { 'recipe', 'did not take its recipe' } }) do
    broken, made, objects, logs = case[1], {}, { tank, crawler }, {}
    dofile('RegisTank/Scripts/main.lua')
    local t = newTree({ { crawler, true } })
    local s = object('TechKnowledgeSubsystem', 'TechKnowledgeSubsystem_3', { m_ItemNodeMap = map({ { name('A'), crawler } }) })
    loop()
    loop()
    check(#made == 2 and count('FAILED: the flamethrower\'s entry ' .. case[2]) == 1 and count('FAILED: the shield\'s entry ' .. case[2]) == 1,
        'a bad entry (' .. case[1] .. ') is named, once')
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
for i, r in ipairs(rows) do
    local bad = require('pieces').checkRow(r)
    check(#bad == 0, 'row edit ' .. i .. ' is one WiseCore takes: ' .. table.concat(bad, '; '))
    if r.row then items[r.row] = r end
end
check(items.TankFire_6.tags['StaticData.ItemTags'][1]:find('VehicleExtra', 1, true) and items.TankEngine_6.tags['StaticData.ItemTags'][1]:find('VehicleBase', 1, true),
    'the flamethrower is an extra of the tank, the engine a base part')
check(items.TankChoamShield.from == 'D_TankChoamShield' and items.TankChoamShield.tags['StaticData.ItemTags'][1]:find('VehicleExtra', 1, true)
    and items.VehicleShieldAbility.tags['StaticData.ItemTags'][1] == 'Items.Abilities.Vehicle', 'the shield is an extra too, and its switch a vehicle ability')
local flame = items.TankChoam_Flamethrower_Frame.values
check(flame['StaticWeaponData.m_MaximumRange'] == 5000 and flame['StaticWeaponData.m_FlameRadius'] == 1500,
    'the flame reaches 50 m and is twice as wide as the hand-held one\'s')
-- The game first drops every target outside the cone that frightens (its radius over the reach plus that radius), then looks at the flame's.
local reach, scare = flame['StaticWeaponData.m_MaximumRange'], flame['StaticWeaponData.m_FlameIntimidationRadius'] or 100
check(scare / (reach + scare) > flame['StaticWeaponData.m_FlameRadius'] / reach, 'the cone that frightens covers the whole flame')
local slot = items.Tank.ids['m_CraftingSchematic.m_VehicleSlots']
check(slot.add == items.TankChoamShield.row and slot.with == 'TankBoost_6', 'the welder takes the shield where it takes the boost')

io.write(string.format('RegisTank main_test: %d checks passed\n', passed))
