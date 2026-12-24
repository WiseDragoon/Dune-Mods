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

-- =========================================== dungeon unlocks by clear time ==============================================
local C = T.settings() -- the rule as shipped: 15 min, 10 levels, a level per 2 min started, at least 5
check(C.dungeons == true and C.globalDungeons == false, 'dungeon unlocks on, shared by all dungeons off, unless changed')
check(C.fastMinutes == 15 and C.fastLevels == 10 and C.stepMinutes == 2 and C.minLevels == 5, 'the starter numbers')
local function mmss(m, s) return m * 60 + s end

-- the rounding table (2026-12-09), on the HUD's clock
local TABLE = { { 0, 0, 10 }, { 14, 59, 10 }, { 15, 0, 10 }, { 15, 1, 9 }, { 16, 59, 9 }, { 17, 0, 9 }, { 17, 1, 8 }, { 19, 0, 8 },
    { 19, 1, 7 }, { 21, 0, 7 }, { 21, 1, 6 }, { 23, 0, 6 }, { 23, 1, 5 }, { 25, 0, 5 }, { 40, 0, 5 }, { 600, 0, 5 } }
for _, row in ipairs(TABLE) do
    check(T.dungeonLevels(mmss(row[1], row[2]), C) == row[3], string.format('%d:%02d is %d levels', row[1], row[2], row[3]))
end
-- the run the user did on 2026-12-09: Electric at difficulty 5, 18:50 on the clock: 8 levels, up to 13, the entry 12
check(T.dungeonLevels(mmss(18, 50), C) == 8 and T.dungeonTarget(5, mmss(18, 50), C) == 12, '18:50 at difficulty 5: 8 levels, entry 12 (unlocks 13)')
check(T.dungeonTarget(5, mmss(10, 0), C) == 14 and T.dungeonTarget(5, 0, C) == 14, 'fast at 5: up to 15 (the entry 14), as the user said')
check(T.dungeonTarget(5, mmss(40, 0), C) == 9, 'slow at 5: 5 levels, up to 10')
check(T.dungeonTarget(1, mmss(10, 0), C) == 10, 'at 1, fast: up to 11')
check(T.dungeonTarget(995, mmss(10, 0), C) == 998, 'never above the entry 998 (the game\'s 999 is its own highest)')
for _, bad in ipairs({ 0, -3, 2.5, '5', false }) do check(T.dungeonTarget(bad, 100, C) == nil, 'difficulty ' .. tostring(bad) .. ' is not a run') end
check(T.dungeonTarget(5, -1, C) == nil and T.dungeonTarget(5, 12.5, C) == nil and T.dungeonTarget(5, nil, C) == nil, 'a time that is not whole seconds is not a run')

-- the numbers are settings
local function cfgWith(t) return T.settings(t) end
local c = cfgWith({ DungeonFastMinutes = '10', DungeonFastLevels = '6', DungeonStepMinutes = '1', DungeonMinLevels = '2' })
check(T.dungeonLevels(600, c) == 6 and T.dungeonLevels(601, c) == 5 and T.dungeonLevels(660, c) == 5 and T.dungeonLevels(661, c) == 4, 'other numbers: 10 min, 6 levels, a level per minute')
check(T.dungeonLevels(3000, c) == 2, 'and the floor of 2')
check(cfgWith({ DungeonFastLevels = '3', DungeonMinLevels = '9' }).minLevels == 3, 'the floor is never above the levels of a fast clear')
for key, n in pairs(T.DUNGEON_NUMBERS) do
    local field = ({ DungeonFastMinutes = 'fastMinutes', DungeonFastLevels = 'fastLevels', DungeonStepMinutes = 'stepMinutes', DungeonMinLevels = 'minLevels' })[key]
    check(cfgWith({ [key] = '0' })[field] == math.min(n[2], cfgWith({ DungeonFastLevels = '100' }).fastLevels), key .. ': never under ' .. n[2])
    check(cfgWith({ [key] = '100000' })[field] <= n[3], key .. ': never over ' .. n[3])
    check(cfgWith({ [key] = 'lots' })[field] == cfgWith()[field] and cfgWith({ [key] = '' })[field] == n[1] and cfgWith({ [key] = '1e999' })[field] == n[1],
        key .. ': not a number, the default')
end
check(T.settings({ DungeonUnlock = 'off' }).dungeons == false and T.settings({ DungeonUnlock = 'maybe' }).dungeons == true, 'the switch: off, and a word that is not one is the default')
check(T.settings({ GlobalDungeonUnlocks = 'true' }).globalDungeons == true and T.settings({ GlobalDungeonUnlocks = '??' }).globalDungeons == false, 'shared by all: on only when it says so')

-- the shipped mod.ini says what the rules say: each block's type, range, default and value
for key, n in pairs(T.DUNGEON_NUMBERS) do
    local at = assert(ini:find('\n' .. key .. '=', 1, true), key .. ' is in mod.ini')
    local before = ini:sub(1, at)
    local head = before:sub(before:match('.*()\n; @label') or 1)
    check(head:match('; @type (%a+)') == 'integer', key .. ': an integer')
    check(tonumber(head:match('; @min (%d+)')) == n[2] and tonumber(head:match('; @max (%d+)')) == n[3], key .. ': mod.ini\'s range is the rules\'')
    check(tonumber(head:match('; @default (%d+)')) == n[1] and tonumber(ini:match('\n' .. key .. '=(%d+)')) == n[1], key .. ': mod.ini\'s default and value are the rules\'')
    check(head:match('; @apply live'), key .. ': applies live')
end
for key, default in pairs({ DungeonUnlock = T.DUNGEONS_DEFAULT, GlobalDungeonUnlocks = T.GLOBAL_DUNGEONS_DEFAULT }) do
    local at = assert(ini:find('\n' .. key .. '=', 1, true), key .. ' is in mod.ini')
    local before = ini:sub(1, at)
    local head = before:sub(before:match('.*()\n; @label') or 1)
    check(head:match('; @type (%a+)') == 'boolean' and head:match('; @default (%a+)') == tostring(default) and ini:match('\n' .. key .. '=(%a+)') == tostring(default),
        key .. ': a boolean, shipped as the rules\' default (' .. tostring(default) .. ')')
end

-- ---- the run's time, from the engine's date getters ----------------------------------------------------------------------------
local function at(y, mo, d, h, mi, s, ms) return { y, mo, d, h, mi, s, ms } end
check(T.runSeconds(at(2026, 12, 9, 3, 31, 23, 378), at(2026, 12, 9, 3, 50, 13, 675)) == 1130, 'the real run: 1130.297 s is 1130 whole seconds, the HUD\'s 18:50')
check(T.clock(1130) == '18:50' and T.clock(61) == '1:01' and T.clock(3600) == '60:00', 'the clock text')
check(T.runSeconds(at(2026, 12, 9, 3, 0, 0, 0), at(2026, 12, 9, 3, 16, 59, 999)) == 1019 and T.runSeconds(at(2026, 12, 9, 3, 0, 0, 0), at(2026, 12, 9, 3, 17, 0, 0)) == 1020,
    'the fraction is dropped, as the HUD does: 16:59.999 shows 16:59')
check(T.runSeconds(at(2026, 12, 9, 23, 50, 0, 0), at(2026, 12, 10, 0, 10, 0, 0)) == 1200, 'over midnight')
check(T.runSeconds(at(2026, 12, 31, 23, 55, 0, 0), at(2027, 1, 1, 0, 5, 0, 0)) == 600, 'over a new year')
check(T.runSeconds(at(2028, 2, 28, 23, 55, 0, 0), at(2028, 3, 1, 0, 5, 0, 0)) == 600 + 86400, 'over a leap day: 29 February 2028')
check(T.runSeconds(at(2027, 2, 28, 23, 55, 0, 0), at(2027, 3, 1, 0, 5, 0, 0)) == 600, 'and not over one in 2027')
check(T.runSeconds(at(2026, 12, 9, 3, 0, 0, 0), at(2026, 12, 10, 3, 0, 0, 0)) == 86400, 'a day is a day')
-- never a run: a time never set (year 1), an end before the start or the same, a fraction of a second, a stranger's numbers
check(T.runSeconds(at(1, 1, 1, 0, 0, 0, 0), at(2026, 12, 9, 3, 50, 13, 675)) == nil, 'a start that was never set (year 1)')
check(T.runSeconds(at(2026, 12, 9, 3, 31, 23, 378), at(1, 1, 1, 0, 0, 0, 0)) == nil, 'an end that was never set')
check(T.runSeconds(at(1, 1, 1, 0, 0, 0, 0), at(1, 1, 1, 0, 0, 0, 0)) == nil, 'neither set')
check(T.runSeconds(at(2026, 12, 9, 4, 0, 0, 0), at(2026, 12, 9, 3, 0, 0, 0)) == nil, 'an end before the start')
check(T.runSeconds(at(2026, 12, 9, 4, 0, 0, 0), at(2026, 12, 9, 4, 0, 0, 0)) == nil, 'an end at the start')
check(T.runSeconds(at(2026, 12, 9, 4, 0, 0, 0), at(2026, 12, 9, 4, 0, 0, 999)) == nil, 'under a second')
check(T.runSeconds(at(2026, 12, 9, 4, 0, 0, 0), at(2026, 12, 9, 4, 0, 1, 0)) == 1, 'a second is a run')
check(T.runSeconds(at(2026, 11, 1, 0, 0, 0, 0), at(2026, 12, 9, 0, 0, 0, 0)) == nil, 'over 30 days is not a run')
check(T.runSeconds(at(2026, 12, 9, 3, 0, 0, 0), at(2026, 12, 9, 3, 10, 0, 0)) == 600, 'ten minutes')
for _, bad in ipairs({ at(2026, 13, 9, 3, 0, 0, 0), at(2026, 12, 0, 3, 0, 0, 0), at(2026, 12, 9, 24, 0, 0, 0), at(2026, 12, 9, 3, 60, 0, 0),
    at(2026, 12, 9, 3, 0, 60, 0), at(2026, 12, 9, 3, 0, 0, 1000), at(2026, 12, 9, 3, 0, 0, -1), at(2026, 12, 9.5, 3, 0, 0, 0), at(20000, 12, 9, 3, 0, 0, 0),
    { 2026, 12, 9, 3, 0, 0 }, { 'a', 12, 9, 3, 0, 0, 0 }, 'x', 7, {} }) do
    check(T.runSeconds(bad, at(2027, 1, 9, 3, 0, 0, 0)) == nil and T.runSeconds(at(2026, 1, 9, 3, 0, 0, 0), bad) == nil, 'a time that is not a time: ' .. tostring(type(bad) == 'table' and table.concat(bad, ',') or bad))
end
check(T.runSeconds(nil, at(2026, 12, 9, 3, 0, 0, 0)) == nil and T.runSeconds() == nil, 'no time at all')
check(T.runSeconds(at(2026.0, 12, 9, 3, 0, 0, 0), at(2026.0, 12, 9, 3, 10, 0, 0)) == 600, 'whole numbers that are floats are fine')

-- ---- what a dungeon should have: its own record, or with the global setting the highest of all ---------------------------------
local recs = { A = 12, B = 9, C = 14 }
check(T.dungeonWanted(recs, 'A', false) == 12 and T.dungeonWanted(recs, 'B', false) == 9, 'its own record')
check(T.dungeonWanted(recs, 'X', false) == nil, 'no record: nothing')
check(T.dungeonWanted(recs, 'A', true) == 14 and T.dungeonWanted(recs, 'B', true) == 14 and T.dungeonWanted(recs, 'C', true) == 14, 'shared: the highest, for every dungeon')
check(T.dungeonWanted(recs, 'X', true) == 14, 'shared: also for one without a record (the game has an entry for it)')
check(T.dungeonWanted({}, 'A', true) == nil, 'nothing earned: nothing, shared or not')

-- ---- the records file ---------------------------------------------------------------------------------------------------------
local Records = dofile('GameTweaks/Scripts/dungeon_records.lua')
local rfile = os.tmpname()
check(next(Records.load(rfile .. '.nothing')) == nil, 'no file: no records')
check(Records.save(rfile, { DA_Dgn_152_Electric = 12, DA_Dgn_Facility = 13, DA_Dgn_Pit = 5 }) == true, 'saved')
local back = Records.load(rfile)
check(back.DA_Dgn_152_Electric == 12 and back.DA_Dgn_Facility == 13 and back.DA_Dgn_Pit == 5 and back.DA_Dgn_Darkness == nil, 'and read back')
check(io.open(rfile .. '.tmp') == nil, 'no temporary file left')
local rf = io.open(rfile, 'w')
rf:write('# a note\n\nDA_Dgn_A 7\n  DA_Dgn_B   8  \nDA_Dgn_C 0\nDA_Dgn_D 999\nDA_Dgn_E -3\nDA_Dgn_F x\nbroken line\nDA_Dgn_G 998\nDA_Dgn_H 7 7\nDA_Dgn_I 3.5\n')
rf:close()
back = Records.load(rfile)
check(back.DA_Dgn_A == 7 and back.DA_Dgn_B == 8 and back.DA_Dgn_G == 998, 'lines with spaces and notes read')
check(back.DA_Dgn_C == nil and back.DA_Dgn_D == nil and back.DA_Dgn_E == nil and back.DA_Dgn_F == nil and back.DA_Dgn_H == nil and back.DA_Dgn_I == nil,
    'a value outside 1 to 998, a word, a negative, a half, a second number: not believed')
os.remove(rfile)
check(select(2, Records.save('/nonexistent-dir/x.txt', { A = 1 })) ~= nil and Records.save('/nonexistent-dir/x.txt', { A = 1 }) == nil, 'a file that can\'t be written says so')

-- ---- the Stilltent's water gather rate: a whole multiplier of 1 to 5 (the game's own rate: 1) -------------------------------------
check(T.settings().tentWater == 1 and T.settings({}).tentWater == 1, 'no setting: the game\'s own rate')
check(T.settings({ StilltentWaterMultiplier = '2' }).tentWater == 2 and T.settings({ StilltentWaterMultiplier = '5' }).tentWater == 5, 'a whole number')
check(T.settings({ StilltentWaterMultiplier = '2.4' }).tentWater == 2 and T.settings({ StilltentWaterMultiplier = '2.5' }).tentWater == 3, 'a number with decimals is rounded')
check(T.settings({ StilltentWaterMultiplier = '0.5' }).tentWater == 1 and T.settings({ StilltentWaterMultiplier = '-3' }).tentWater == 1, 'never under the game\'s own rate')
check(T.settings({ StilltentWaterMultiplier = '9' }).tentWater == 5 and T.settings({ StilltentWaterMultiplier = '1e9' }).tentWater == 5, 'never over 5')
check(T.settings({ StilltentWaterMultiplier = 'fast' }).tentWater == 1 and T.settings({ StilltentWaterMultiplier = 'nan' }).tentWater == 1
    and T.settings({ StilltentWaterMultiplier = 'inf' }).tentWater == 1, 'a word that is not a number: the default')
check(math.type(T.settings({ StilltentWaterMultiplier = '3' }).tentWater) == 'integer', 'and it is a whole number')
-- the amount per update to put in a tent's row: the row's own amount times the multiplier (the interval is left alone)
check(T.tentAmount(1, 1) == 1 and T.tentAmount(1, 2) == 2 and T.tentAmount(1, 5) == 5, 'an own amount of 1: the multiplier')
check(T.tentAmount(3, 4) == 12 and T.tentAmount(3, 1) == 3, 'another own amount: the product, and x1 is its own')
check(math.type(T.tentAmount(1.0, 5)) == 'integer' and T.tentAmount(1.0, 5) == 5, 'an amount read as a float is still a whole number back')
check(T.tentAmount(1, 0) == nil and T.tentAmount(1, 6) == nil and T.tentAmount(1, 1.5) == nil and T.tentAmount(1, 0.5) == nil and T.tentAmount(1, nil) == nil
    and T.tentAmount(1, 0 / 0) == nil and T.tentAmount(1, '2') == nil and T.tentAmount(1, math.huge) == nil, 'a multiplier that is not a whole number from 1 to 5: nothing')
check(T.tentAmount(0, 2) == nil and T.tentAmount(-1, 2) == nil and T.tentAmount(1.5, 2) == nil and T.tentAmount(0 / 0, 2) == nil and T.tentAmount(math.huge, 2) == nil
    and T.tentAmount(nil, 2) == nil and T.tentAmount('1', 2) == nil, 'an amount that is not a whole positive number: nothing to scale')
check(#T.TENT_ROWS == 2 and T.TENT_ROWS[1] == 'Stilltent_Placeable' and T.TENT_ROWS[2] == 'Stilltent_Placeable_Unique_01'
    and T.TENT_FIELD == 'm_WaterGenerationAmountPerUpdate', 'the rows and the field')
-- the shipped mod.ini says what the rules say
do
    local at = assert(ini:find('\nStilltentWaterMultiplier=', 1, true), 'StilltentWaterMultiplier is in mod.ini')
    local before = ini:sub(1, at)
    local head = before:sub(before:match('.*()\n; @label'))
    check(head:match('; @type (%a+)') == 'integer', 'the multiplier is a whole number')
    check(tonumber(head:match('; @step (%S+)')) == 1, 'in steps of 1')
    check(tonumber(head:match('; @min (%S+)')) == T.TENT_RATE_MIN and tonumber(head:match('; @max (%S+)')) == T.TENT_RATE_MAX, 'mod.ini\'s range is the rules\'')
    check(tonumber(head:match('; @default (%S+)')) == T.TENT_RATE_DEFAULT and tonumber(ini:match('\nStilltentWaterMultiplier=(%S+)')) == T.TENT_RATE_DEFAULT,
        'mod.ini\'s default and shipped value are the rules\' default')
    check(head:match('; @apply live'), 'it applies live')
end

-- ---- autoloot -------------------------------------------------------------------------------------------------------
check(T.settings().lootEnemies == false and T.settings().lootCorpses == false, 'both off unless the user turns them on')
check(T.settings({ AutolootEnemies = 'true' }).lootEnemies == true and T.settings({ AutolootEnemies = 'true' }).lootCorpses == false, 'one without the other')
check(T.settings({ AutolootCorpses = 'true' }).lootCorpses == true and T.settings({ AutolootCorpses = 'true' }).lootEnemies == false, 'and the other way round')
check(ini:find('\n; @default false\n; @apply live\nAutolootEnemies=false\n', 1, true) and ini:find('\n; @default false\n; @apply live\nAutolootCorpses=false\n', 1, true),
    'mod.ini ships both off, as the rules')

print(passed .. ' checks passed')
