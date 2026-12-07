-- Offline test of GameTweaks/Scripts/tweaks.lua (the rules).
-- Run from the repository root: lua5.4 GameTweaks/tests/tweaks_test.lua
local T = dofile('GameTweaks/Scripts/tweaks.lua')
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end

-- ---- settings: a whole number within the game's own value and 50; 20 unless changed ----------------------------------------
check(T.settings().vehicles == 20, 'no settings: the default, 20')
check(T.settings({}).vehicles == 20, 'no key: the default')
check(T.settings({ VehicleLimit = '50' }).vehicles == 50 and T.settings({ VehicleLimit = '10' }).vehicles == 10, 'the range\'s ends')
check(T.settings({ VehicleLimit = '25' }).vehicles == 25, 'a value inside')
check(T.settings({ VehicleLimit = '3' }).vehicles == 10, 'never under the game\'s own 10')
check(T.settings({ VehicleLimit = '0' }).vehicles == 10 and T.settings({ VehicleLimit = '-5' }).vehicles == 10, 'zero and negatives: 10')
check(T.settings({ VehicleLimit = '999' }).vehicles == 50, 'never over 50')
check(T.settings({ VehicleLimit = '24.6' }).vehicles == 25 and T.settings({ VehicleLimit = '24.4' }).vehicles == 24, 'rounded')
check(T.settings({ VehicleLimit = ' 30 ' }).vehicles == 30, 'spaces are fine')
for _, bad in ipairs({ '', 'abc', 'nan', 'inf', '-inf', '1e999', '--' }) do
    check(T.settings({ VehicleLimit = bad }).vehicles == 20, 'not a number (' .. bad .. '): the default')
end
check(T.settings({ VehicleLimit = '1e999' }).vehicles == 20, 'infinity: the default, not the maximum by accident')

-- ---- settings: the schematics flag, on unless it says no ------------------------------------------------------------------
check(T.settings().schematics == true and T.settings({}).schematics == true, 'no setting: on')
for _, yes in ipairs({ 'true', 'True', 'TRUE', 'yes', 'YES', '1', 'on', 'ON', ' true ' }) do
    check(T.settings({ SchematicsAnywhere = yes }).schematics == true, yes .. ': on')
end
for _, no in ipairs({ 'false', 'False', 'FALSE', 'no', '0', 'off', 'OFF', ' false ' }) do
    check(T.settings({ SchematicsAnywhere = no }).schematics == false, no .. ': off')
end
for _, odd in ipairs({ '', 'maybe', '2', '-1', 'tru', 'enabled' }) do
    check(T.settings({ SchematicsAnywhere = odd }).schematics == true, 'not a flag (' .. odd .. '): the default, on')
end
check(T.settings({ VehicleLimit = '30', SchematicsAnywhere = 'false' }).vehicles == 30, 'one setting does not disturb the other')

-- ---- the shipped mod.ini says what the rules say: the range, the default, and the value it ships with ----------------------
local f = assert(io.open('GameTweaks/mod.ini', 'r'))
local ini = f:read('a')
f:close()
check(tonumber(ini:match('; @min (%d+)')) == T.VEHICLES_MIN and tonumber(ini:match('; @max (%d+)')) == T.VEHICLES_MAX,
    'mod.ini\'s @min and @max are the rules\' range')
check(tonumber(ini:match('; @default (%d+)')) == T.VEHICLES_DEFAULT and tonumber(ini:match('\nVehicleLimit=(%d+)')) == T.VEHICLES_DEFAULT,
    'mod.ini\'s @default and the value it ships with are the rules\' default')

-- the schematics flag: its notes and value are in the block that starts at its label
local blockAt = assert(ini:find('; @label Learn schematics anywhere', 1, true))
local block = ini:sub(blockAt)
check(block:match('; @type (%a+)') == 'boolean', 'mod.ini: the schematics setting is a boolean')
check(block:match('; @default (%a+)') == tostring(T.SCHEMATICS_DEFAULT) and block:match('\nSchematicsAnywhere=(%a+)') == tostring(T.SCHEMATICS_DEFAULT),
    'mod.ini\'s @default and the value it ships with are the rules\' default for the schematics')

-- ---- targets: the limit, and the warning at the game's own distance below it ----------------------------------------------
local GAME = { limit = 10, warning = 8 }
local function targets(setting, own) local l, w = T.vehicleTargets(setting, own) return l, w end
local l, w = targets(50, GAME)
check(l == 50 and w == 48, '50: warns at 48, two under it, as the game does at 10')
l, w = targets(10, GAME)
check(l == 10 and w == 8, 'at the game\'s own 10 nothing changes: 10 and 8')
l, w = targets(25, GAME)
check(l == 25 and w == 23, '25: 23')
l, w = targets(11, GAME)
check(l == 11 and w == 9, '11: 9')

-- a patch that raises the game's own values: the game's stand when the setting is under them, the gap is the game's
l, w = targets(10, { limit = 12, warning = 9 })
check(l == 12 and w == 9, 'a game limit of 12 stands over a setting of 10, with its own warning')
l, w = targets(50, { limit = 12, warning = 9 })
check(l == 50 and w == 47, 'a setting of 50 over a game limit of 12 keeps the game\'s gap of 3')
l, w = targets(12, { limit = 12, warning = 9 })
check(l == 12 and w == 9, 'a setting equal to the game\'s: unchanged')

-- a warning variable that is gone (reads 0) or nonsense: the limit is raised, the warning left alone (nil)
for _, own in ipairs({ { limit = 10, warning = 0 }, { limit = 10, warning = -1 }, { limit = 10, warning = 11 }, { limit = 10 } }) do
    l, w = targets(50, own)
    check(l == 50 and w == nil, 'a warning of ' .. tostring(own.warning) .. ' is left alone')
end
l, w = targets(50, { limit = 10, warning = 10 })
check(l == 50 and w == 50, 'a warning equal to the limit keeps a gap of 0')
check(select('#', T.vehicleTargets(50, { limit = 10, warning = 0 })) == 1, 'no warning: one value back')

-- ---- learning schematics anywhere: is a rule None, do both say so, what the variable is given -----------------------------------
local P = 'EServerCustomEquipmentLossRule::'
check(T.isNone(P .. 'None'), 'None is None')
for _, other in ipairs({ 'All', 'Backpack', 'Default', 'NoneOf', 'Nonexistent', 'none' }) do
    check(not T.isNone(P .. other), other .. ' is not None')
end
check(not T.isNone('None'), 'a bare "None" is what the engine answers for a value its list does not have: not the game\'s None')
check(not T.isNone(nil) and not T.isNone('') and not T.isNone(3) and not T.isNone({}), 'nothing that is not a name is None')

check(T.noItemLoss(P .. 'None', P .. 'None') == true, 'both None: nothing is lost')
for _, other in ipairs({ 'All', 'Backpack', 'Default' }) do
    check(T.noItemLoss(P .. 'None', P .. other) == false and T.noItemLoss(P .. other, P .. 'None') == false, 'None and ' .. other .. ': something may be lost')
    check(T.noItemLoss(P .. other, P .. other) == false, 'both ' .. other .. ': something may be lost')
end
check(T.noItemLoss(nil, P .. 'None') == nil and T.noItemLoss(P .. 'None', nil) == nil and T.noItemLoss() == nil,
    'a rule that is not known: not known (nil), not false')

check(T.schematicTarget(true, true, 0) == 1, 'on and nothing lost: the variable on')
check(T.schematicTarget(false, true, 0) == 0, 'the setting off: the game\'s own value')
check(T.schematicTarget(true, false, 0) == 0, 'something lost: the game\'s own value')
check(T.schematicTarget(true, nil, 0) == 0, 'not known: the game\'s own value')
check(T.schematicTarget(true, true, 1) == 1 and T.schematicTarget(false, false, 1) == 1 and T.schematicTarget(true, nil, 1) == 1,
    'a game that has the variable on already: it stays on whatever the rules say')

print(passed .. ' checks passed')
