-- Offline test of RegisTank/Scripts/cards.lua: cards shaped like the game's (read from its files 2026-12-22, build 27483329).
-- Run from the repository root: lua5.4 RegisTank/tests/cards_test.lua
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end
EObjectFlags = { RF_MarkAsRootSet = 128 }
EInternalObjectFlags = { RootSet = 1 << 30 }
function FName(t) return t end

local address = 0
local function object(name, fields)
    address = address + 16
    local o, at = fields or {}, address
    o.IsValid = function(self) return not self.gone end
    o.GetFName = function() return { ToString = function() return name end } end
    o.GetAddress = function() return at end
    return o
end
local classes = {}
local function class(name) classes[name] = classes[name] or object(name) return classes[name] end
local function body(entries)
    return { items = entries, ForEach = function(self, fn) for i, e in ipairs(self.items) do fn(i, { get = function() return e end }) end end }
end
local cardClass, package = object('InfoCardDataAsset'), object('Package')
local function newCard(name, ...)
    local entries = {}
    for _, l in ipairs({ ... }) do
        local line, widget = l:match('^(.-)/(.+)$')
        entries[#entries + 1] = { DataClass = class(line .. 'InfoCardDataProvider_C'), WidgetClass = class(widget) }
    end
    return object(name, { m_BodyList = body(entries), GetClass = function() return cardClass end, GetOuter = function() return package end })
end
local function shown(card)
    local out = {}
    for _, e in ipairs(card.m_BodyList.items) do
        out[#out + 1] = e.DataClass:GetFName():ToString():gsub('InfoCardDataProvider_C', ''):gsub('^BP_Vehicle', '') .. '/' .. e.WidgetClass:GetFName():ToString()
    end
    return table.concat(out, ' ')
end

local SPEED, HEAT = 'BP_VehicleModuleGroundEngineMaxPowerSandcrawler/Bar', 'BP_VehicleGeneratorPowerToTempSandcrawler/Bar'
local engineCard, powerCard, weaponCard, hull, rows, items, made, broken
local weapon, dart, uniqueDart, weapons -- (weapons: nil until its test, further down)
local function world()
    made, broken = {}, nil
    engineCard = newCard('DA_Vehicle_Module_Engine_Sandcrawler', 'BP_ItemDurability/Bar', SPEED, 'BP_VehicleModulePowerConsumptionPerSecond/Text')
    powerCard = newCard('DA_Vehicle_Module_Generator_Sandcrawler', 'BP_ItemDurability/Bar', HEAT, 'BP_VehicleGeneratorFuelToPower/Bar')
    weaponCard = newCard('DA_Vehicle_Module_Utility_Weapon', 'BP_VehicleModuleArmor/Text', 'BP_VehicleWeaponDamage/Text', 'BP_VehicleWeaponDamageOuterRadius/Text')
    hull = newCard('DA_Vehicle_Module_Hull', 'BP_ItemDurability/Bar', 'BP_VehicleModuleArmor/Text', 'BP_VehicleHullSeats/Text')
    rows = { TankEngine_6 = { StaticData = { InfoCard = engineCard } }, TankGenerator_6 = { StaticData = { InfoCard = powerCard } },
        TankFire_6 = { StaticData = { InfoCard = weaponCard } }, TankDart_6 = { StaticData = { InfoCard = weaponCard } } }
    -- (the unique engine and dart turret come later, in a test of their own)
    items = object('CDT_BaseItems', { FindRow = function(_, r) return rows[r] end })
end
function StaticConstructObject(cls, outer, name, flags, internal, transients, archetype, template)
    check(cls == cardClass and outer == package and flags == EObjectFlags.RF_MarkAsRootSet and internal == 0 and not transients and not archetype,
        'a card is made beside the one it copies, and kept alive')
    local entries = {}
    for i, e in ipairs(template.m_BodyList.items) do
        entries[i] = broken == 'stuck' and setmetatable({}, { __index = e, __newindex = function() end }) or { DataClass = e.DataClass, WidgetClass = e.WidgetClass }
    end
    local card = object(name, { m_BodyList = body(entries), GetClass = template.GetClass, GetOuter = template.GetOuter })
    card.HasAnyInternalFlags = function(_, f) return f == EInternalObjectFlags.RootSet and broken ~= 'root' end
    made[#made + 1] = card
    return card
end
local function loaded(kind, name)
    if kind == 'CompositeDataTable' and name == 'CDT_BaseItems' then return items end
    if kind == 'CompositeDataTable' and name == 'CDT_WeaponsAndMods' then return weapons end
    if kind == 'InfoCardDataAsset' and name == 'DA_Vehicle_Module_Hull' then return hull end
    error('asked for ' .. kind .. ' ' .. name)
end
local function pass(steps)
    local said = {}
    for _, step in ipairs(steps) do
        local ok, text = pcall(step)
        if text then said[#said + 1] = (ok and '' or 'FAILED: ') .. text end
    end
    return table.concat(said, '; ')
end
local start = dofile('RegisTank/Scripts/cards.lua')

world()
local all, steps = items, start(loaded)
items = nil
check(pass(steps) == '' and #made == 0, 'the item table is not there yet: nothing')
items = all
local engineRow = rows.TankEngine_6
rows.TankEngine_6 = nil
rows.TankGenerator_6.StaticData.InfoCard = object('None', { gone = true })
check(pass(steps) == 'the flamethrower has its own stats card; the dart gun has its own stats card' and #made == 2, 'a row that is not there yet, or has no card yet, waits')
rows.TankEngine_6, rows.TankGenerator_6.StaticData.InfoCard = engineRow, powerCard
check(pass(steps) == 'the engine has its own stats card; the power supply unit has its own stats card' and #made == 4, 'then it gets its own')
check(shown(rows.TankEngine_6.StaticData.InfoCard) == 'BP_ItemDurability/Bar ModuleArmor/Text ModulePowerConsumptionPerSecond/Text',
    'the engine: armor in place of the speed, drawn like the hull\'s: ' .. shown(rows.TankEngine_6.StaticData.InfoCard))
check(shown(rows.TankGenerator_6.StaticData.InfoCard) == 'BP_ItemDurability/Bar ModuleArmor/Text GeneratorFuelToPower/Bar', 'the power supply unit: armor in place of the heat')
check(shown(rows.TankFire_6.StaticData.InfoCard) == 'ModuleArmor/Text WeaponDamage/Text HullSeats/Text', 'the flamethrower: its seat in place of the explosion')
check(shown(rows.TankDart_6.StaticData.InfoCard) == 'ModuleArmor/Text WeaponDamage/Text HullSeats/Text'
    and rows.TankDart_6.StaticData.InfoCard ~= rows.TankFire_6.StaticData.InfoCard, 'the dart gun too, on a card of its own')
check(shown(engineCard):find('MaxPowerSandcrawler', 1, true) and shown(powerCard):find('PowerToTempSandcrawler', 1, true)
    and shown(weaponCard):find('OuterRadius', 1, true), 'the game\'s own cards are as they were')
check(pass(steps) == '' and #made == 4, 'done: nothing more to do')
rows.TankEngine_6 = { StaticData = { InfoCard = engineCard } }
check(pass(steps) == 'the engine has its own stats card' and #made == 4 and rows.TankEngine_6.StaticData.InfoCard == made[3], 'a row made again gets the same card')

for _, case in ipairs({ { 'root', 'card could not be kept alive' }, { 'stuck', 'card did not take its line' }, { 'other', 'card is not the one this mod knows' } }) do
    world()
    broken = case[1]
    if broken == 'other' then hull.m_BodyList = body({}) end
    steps = start(loaded)
    local said = pass(steps)
    check(select(2, said:gsub('FAILED: the [%a ]+\'s ' .. case[2], '')) == 4, 'a bad card is named (' .. case[1] .. '): ' .. said)
    check(pass(steps) == '' and #made == 4 and rows.TankEngine_6.StaticData.InfoCard == engineCard, 'tried once, and the part keeps the card it had (' .. case[1] .. ')')
end

-- the unique parts' cards
world()
steps = start(loaded)
pass(steps)
rows.TankEngine_Unique_Accelerate_06 = { StaticData = { InfoCard = engineCard } }
rows.TankDart_Unique_DmgIncrease_06 = { StaticData = { InfoCard = weaponCard } }
check(pass(steps) == 'the unique engine has its own stats card; the unique dart turret has its own stats card' and #made == 6, 'the unique engine and dart turret get theirs')
check(shown(rows.TankEngine_Unique_Accelerate_06.StaticData.InfoCard) == shown(rows.TankEngine_6.StaticData.InfoCard)
    and shown(rows.TankDart_Unique_DmgIncrease_06.StaticData.InfoCard) == shown(rows.TankDart_6.StaticData.InfoCard), 'with the lines of the normal ones')

-- the weapons' damage
world()
steps = start(loaded)
pass(steps)
local function flame(fields) weapon = { m_DamageValue = 6, m_bDealsRadialDamage = false, m_RadialDamageConfig = { BaseDamage = 0, OuterRadius = 0 } }
    for k, v in pairs(fields or {}) do weapon[k] = v end end
weapons = object('CDT_WeaponsAndMods', { FindRow = function(_, r)
    local w = r == 'TankChoam_Flamethrower_Frame' and weapon or r == 'C4GC_MainTurret_Frame_1' and dart or r == 'TankDart_MainTurret_Unique_DmgIncrease_Frame_06' and uniqueDart
    return w and { StaticWeaponData = w } or nil
end })
check(pass(steps) == '', 'no weapon row yet: nothing')
flame()
check(pass(steps) == 'the flamethrower\'s card shows its damage (6)' and weapon.m_RadialDamageConfig.BaseDamage == 6
    and weapon.m_RadialDamageConfig.OuterRadius == 0 and weapon.m_bDealsRadialDamage == false, 'the card gets the flame\'s damage, and the weapon no explosion')
check(pass(steps) == '', 'once')
flame()
check(pass(steps) ~= '' and weapon.m_RadialDamageConfig.BaseDamage == 6, 'a row made again gets it again')
for _, f in ipairs({ { m_bDealsRadialDamage = true }, { m_RadialDamageConfig = { BaseDamage = 0, OuterRadius = 500 } } }) do
    flame(f)
    check(pass(steps):find('FAILED: the flamethrower has an explosion', 1, true) and weapon.m_RadialDamageConfig.BaseDamage == 0, 'a weapon that explodes is left alone')
end

weapon, dart = nil, { m_DamageValue = 10, m_bDealsRadialDamage = false, m_RadialDamageConfig = { BaseDamage = 0, OuterRadius = 0 } }
check(pass(steps) == 'the dart gun\'s card shows its damage (10)' and dart.m_RadialDamageConfig.BaseDamage == 10, 'the dart gun\'s damage is its own')
dart, uniqueDart = nil, { m_DamageValue = 88, m_bDealsRadialDamage = false, m_RadialDamageConfig = { BaseDamage = 0, OuterRadius = 0 } }
check(pass(steps) == 'the unique dart turret\'s card shows its damage (88)' and uniqueDart.m_RadialDamageConfig.BaseDamage == 88, 'and so is the unique one\'s')

io.write(string.format('RegisTank cards_test: %d checks passed\n', passed))
