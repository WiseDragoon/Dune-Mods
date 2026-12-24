-- Offline test of GameTweaks/Scripts/main.lua against a fake UE4SS, a fake console and a fake world. The game's values
-- are the ones read live on 2026-12-07 (through KismetSystemLibrary:GetConsoleVariableIntValue): Vehicle.MaxVehiclesPerPlayer
-- 10, Vehicle.MaxVehiclesWarning 8; and the ones the exe gives: AllowConsumeUniqueSchematicsInInvalidLocation starts at 0,
-- and the world's two death rules are EServerCustomEquipmentLossRule: All 0, Backpack 1, Default 2, None 3. The library
-- answers 0 for a variable the game does not have; the console command does nothing for one. A variable's write is read
-- back, so a console that refuses it (or a command that throws) shows.
-- Run from the repository root: lua5.4 GameTweaks/tests/main_test.lua
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end

local LIMIT, WARN = 'Vehicle.MaxVehiclesPerPlayer', 'Vehicle.MaxVehiclesWarning'
local SCHEM = 'AllowConsumeUniqueSchematicsInInvalidLocation'
local ALL, BACKPACK, DEFAULT, NONE = 0, 1, 2, 3
local RULE_NAMES = { [ALL] = 'All', [BACKPACK] = 'Backpack', [DEFAULT] = 'Default', [NONE] = 'None' }

-- ---- files: the mod's mod.ini goes to a temporary copy ------------------------------------------------------------
-- Everything the mod does to a file goes through the redirect: settings_upgrade writes mod.ini.tmp, removes mod.ini and
-- renames the one onto the other, which would replace the repository's own mod.ini if only io.open were redirected (it did,
-- once: the end of this test checks the real one is as it was).
local realOpen, realRemove, realRename, redirect = io.open, os.remove, os.rename, {}
io.open = function(path, mode) return realOpen(redirect[path] or path, mode) end
os.remove = function(path) return realRemove(redirect[path] or path) end
os.rename = function(from, to) return realRename(redirect[from] or from, redirect[to] or to) end
local function readFile(path) local f = realOpen(path, 'r') local s = f:read('a') f:close() return s end
local function writeFile(path, s) local f = realOpen(path, 'w') f:write(s) f:close() end
local iniText = readFile('GameTweaks/mod.ini')
local VERSION = readFile('GameTweaks/mod.json'):match('"version"%s*:%s*"([^"]*)"')
local iniFile = os.tmpname()
redirect['GameTweaks/mod.ini'], redirect['GameTweaks/mod.ini.tmp'] = iniFile, iniFile .. '.tmp'
-- the mod's own file of earned dungeon unlocks (and its temporary): also a copy, absent until something is earned
local recFile = os.tmpname()
os.remove(recFile)
redirect['GameTweaks/dungeon_unlocks.txt'], redirect['GameTweaks/dungeon_unlocks.txt.tmp'] = recFile, recFile .. '.tmp'
local function noRecords() os.remove('GameTweaks/dungeon_unlocks.txt') end
-- The mod.ini as shipped, with the vehicle limit set and (when given) the schematics setting.
local function setIni(vehicles, schematics)
    local text = iniText:gsub('VehicleLimit=%d+', 'VehicleLimit=' .. vehicles)
    if schematics ~= nil then text = text:gsub('SchematicsAnywhere=%a+', 'SchematicsAnywhere=' .. tostring(schematics)) end
    writeFile(iniFile, text)
end

-- Any one setting of the mod.ini copy.
local function setKey(key, value)
    writeFile(iniFile, (readFile(iniFile):gsub('\n' .. key .. '=[^\n]*', '\n' .. key .. '=' .. tostring(value))))
end

-- ---- logs, the loop, the Mod Settings link ------------------------------------------------------------------------
local logs = {}
local function capture(s) logs[#logs + 1] = s end
print = capture
local function logged(text) for _, l in ipairs(logs) do if l:find(text, 1, true) then return true end end return false end
local function count(text) local n = 0 for _, l in ipairs(logs) do if l:find(text, 1, true) then n = n + 1 end end return n end
local loops = {}
function LoopInGameThreadWithDelay(ms, fn) loops[#loops + 1] = { ms = ms, fn = fn } return #loops end
local function tick(n) for _ = 1, n or 1 do for _, l in ipairs(loops) do l.fn() end end end
local link -- what the mod handed the Mod Settings link
local patchRules -- a test's change to the rules module (tweaks.lua) as the mod loads it
local realDofile = dofile
dofile = function(path)
    if path:match('mod_settings_link%.lua$') then
        return { start = function(o) link = o return {} end }
    end
    local result = realDofile(path)
    if patchRules and path:match('tweaks%.lua$') then patchRules(result) end
    return result
end

-- ---- objects. UE4SS's own methods on a null object crash the game: every use is recorded and fails the test.
local touches = {}
local function touched(what) touches[#touches + 1] = what .. debug.traceback('', 3) end
local NULL = setmetatable({}, { __index = function(_, k)
    if k == 'IsValid' then return function() return false end end
    touched('null.' .. tostring(k))
    return function() return NULL end
end, __newindex = function(_, k) touched('null write ' .. tostring(k)) end })

-- the engine's date getters: they take the struct (here a table of the seven parts) and give one part
local MATHLIB = { IsValid = function() return true end }
for i, getter in ipairs({ 'GetYear', 'GetMonth', 'GetDay', 'GetHour', 'GetMinute', 'GetSecond', 'GetMillisecond' }) do
    MATHLIB[getter] = function(_, dt) return dt[i] end
end

-- ---- the fake game: the console variables, the library that reads and writes them, a player controller, the world's
-- settings (a class default with the two death rules) and the game's list of rule names -----------------------------------
local cvars, commands, refuse, library, hasPc, libraryLoaded, pc
local world, worldLoaded, lossList, listLoaded
local coordinators, scalers, mathLoaded -- the dungeon fakes: the player's lists of best completions, the loaded dungeons' runs (nil: none)
local dataTables -- the game's data tables as FindAllOf('DataTable') lists them (nil: none loaded)
local function newGame(values)
    coordinators, scalers, mathLoaded, dataTables = nil, nil, true, nil
    cvars, commands, refuse, hasPc, libraryLoaded = values, {}, {}, true, true
    pc = { IsValid = function() return true end }
    library = { IsValid = function() return true end }
    function library:GetConsoleVariableIntValue(name) return cvars[name] or 0 end -- 0: no such variable
    function library:ExecuteConsoleCommand(context, command, player)
        commands[#commands + 1] = { command = command, context = context, player = player }
        local name, value = command:match('^(%S+) (%-?%d+)$')
        if name and cvars[name] ~= nil and not refuse[name] then cvars[name] = math.tointeger(tonumber(value)) end
    end
    -- the world's rules: Default, which is not None (the game's own choice for the difficulty)
    worldLoaded, listLoaded = true, true
    world = { IsValid = function() return true end, DropEquipmentOnDeath = DEFAULT, SandwormConsequences = DEFAULT }
    lossList = { IsValid = function() return true end }
    -- an unknown value's name is a bare "None" (NAME_None), as the engine answers
    function lossList:GetNameByValue(value)
        local name = RULE_NAMES[value]
        return { ToString = function() return name and ('EServerCustomEquipmentLossRule::' .. name) or 'None' end }
    end
end
local function rules(drop, sandworm) world.DropEquipmentOnDeath, world.SandwormConsequences = drop, sandworm end
function StaticFindObject(path)
    if path == '/Script/Engine.Default__KismetSystemLibrary' and libraryLoaded then return library end
    if path == '/Script/DuneSandbox.Default__UserServerCustomSettings' and worldLoaded then return world end
    if path == '/Script/DuneSandbox.EServerCustomEquipmentLossRule' and listLoaded then return lossList end
    if path == '/Script/Engine.Default__KismetMathLibrary' and mathLoaded then return MATHLIB end
    return NULL
end
-- UE4SS answers nil when there is none of a class; a table of NULL here would loop forever in ipairs
function FindAllOf(name)
    if name == 'DungeonCoordinatorComponent' then return coordinators end
    if name == 'DungeonScalingComponent' then return scalers end
    if name == 'DataTable' then return dataTables end
    return nil
end
function FindFirstOf(name)
    if name == 'PlayerController' and hasPc then return pc end
    return NULL
end

local function boot()
    logs, loops, link = {}, {}, nil
    realDofile('GameTweaks/Scripts/main.lua')
end
local function game() return { [LIMIT] = 10, [WARN] = 8, [SCHEM] = 0 } end -- the game's own values
local function schematicCommands()
    local n = 0
    for _, c in ipairs(commands) do if c.command:find(SCHEM, 1, true) then n = n + 1 end end
    return n
end

-- ---- the player controller is there at start: both written, once --------------------------------------------------
newGame(game())
setIni(50)
boot()
check(cvars[LIMIT] == 50 and cvars[WARN] == 48, 'the limit raised to the setting, the warning two under it')
check(#commands == 2, 'one command each')
check(commands[1].command == LIMIT .. ' 50' and commands[2].command == WARN .. ' 48', 'the console commands')
check(commands[1].context == pc and commands[1].player == pc, 'through the player controller, as context and player')
check(logged('the game\'s own vehicle limit: 10 (warning at 8)') and logged('vehicle limit set: 50 (warning at 48)'), 'logged')
check(logged('ready (' .. VERSION .. '): vehicle limit 50, learn schematics anywhere on'), 'ready, with the version from mod.json')
check(link and link.id == 'GameTweaks' and link.root == 'GameTweaks' and type(link.onApply) == 'function', 'listed in Mod Settings')
check(#loops == 1 and loops[1].ms == 2000, 'one pass every 2 s')
tick(5)
check(#commands == 2, 'nothing written while the game keeps it')
check(count('vehicle limit set') == 1, 'said once')

-- ---- Mod Settings changes the setting: applied at once -------------------------------------------------------------
setIni(20)
check(link.onApply() == true and cvars[LIMIT] == 20 and cvars[WARN] == 18, '20: the limit and the warning two under')
check(logged('settings read: vehicle limit 20, learn schematics anywhere on') and logged('vehicle limit set: 20 (warning at 18)'), 'logged')
setIni(10)
check(link.onApply() == true and cvars[LIMIT] == 10 and cvars[WARN] == 8, '10 is the game\'s own: both back to its values')
setIni(50)
check(link.onApply() == true and cvars[LIMIT] == 50 and cvars[WARN] == 48, 'and 50 again')
local written = #commands
check(link.onApply() == true and #commands == written, 'applying the same setting writes nothing')

-- ---- something puts the game's values back: written again, said at the first time --------------------------------
cvars[LIMIT], cvars[WARN] = 10, 8
tick()
check(cvars[LIMIT] == 50 and cvars[WARN] == 48, 'both put back')
check(count('the vehicle limit was set back') == 1 and logged('it read 10, warning at 8; 1 time): 50 again'), 'said once')
cvars[WARN] = 8 -- only the warning
tick()
check(cvars[LIMIT] == 50 and cvars[WARN] == 48, 'a warning alone put back too')
check(count('the vehicle limit was set back') == 1, 'a second reset is not said again at once')

-- ---- no player controller yet (the first passes), then one ---------------------------------------------------------
newGame(game())
setIni(50)
hasPc = false
boot()
check(cvars[LIMIT] == 10 and cvars[WARN] == 8 and #commands == 0, 'nothing written without a player controller')
check(logged('could not set the vehicle limit (no player controller yet); trying again'), 'said')
tick(4)
check(count('no player controller yet') == 1, 'said once, not every pass')
check(link.onApply() == false, 'Mod Settings is told it did not apply')
hasPc = true
tick()
check(cvars[LIMIT] == 50 and cvars[WARN] == 48 and logged('vehicle limit set: 50'), 'written when one appears')

-- ---- the console's library is not there yet -------------------------------------------------------------------------
newGame(game())
libraryLoaded = false
boot()
tick(3)
check(#commands == 0 and count('vehicle limit: the console is not ready yet; trying again') == 1, 'not ready: said once, nothing written')
check(count('learn schematics anywhere: the console is not ready yet; trying again') == 1, 'and once for the other pass')
libraryLoaded = true
tick()
check(cvars[LIMIT] == 50, 'written once the library is found')

-- ---- the game has no limit (0), or no such variable: left alone, nothing imposed ----------------------------------------
newGame({ [LIMIT] = 0, [WARN] = 8 })
boot()
tick(3)
check(#commands == 0 and cvars[LIMIT] == 0, 'no limit: none imposed')
check(count('left alone') == 1 and logged(LIMIT .. ' reads 0 (no such variable, or no limit): left alone'), 'said once')
check(link.onApply() == false, 'and Mod Settings is told')
newGame({ [WARN] = 8 }) -- a patch renamed the limit
boot()
tick(2)
check(#commands == 0 and logged(LIMIT .. ' reads 0'), 'a variable the game does not have: left alone')

-- ---- the console refuses the write (or the command throws): said, never claimed ---------------------------------------
newGame(game())
refuse[LIMIT] = true
boot()
tick(3)
check(cvars[LIMIT] == 10 and not logged('vehicle limit set'), 'a refused write is not reported as set')
check(logged('could not set the vehicle limit (the game kept 10); trying again') and count('could not set the vehicle limit') == 1, 'said once')
local ok, why = link.onApply()
check(ok == false and why == 'could not set the vehicle limit (the game kept 10); trying again', 'Mod Settings gets the reason')
refuse[LIMIT] = nil
tick()
check(cvars[LIMIT] == 50 and cvars[WARN] == 48, 'written when the console takes it')
newGame(game())
function library:ExecuteConsoleCommand() error('boom') end
boot()
tick(2)
check(cvars[LIMIT] == 10 and logged('could not set the vehicle limit (the game kept 10)'), 'a command that throws is caught')

-- ---- the warning variable is gone: the limit is still raised, the warning left alone -------------------------------------
newGame({ [LIMIT] = 10, [SCHEM] = 0 })
boot()
check(cvars[LIMIT] == 50 and #commands == 1 and logged('vehicle limit set: 50 (warning left alone)'), 'no warning variable: only the limit')

-- ---- a patch raises the game's own values -------------------------------------------------------------------------------
newGame({ [LIMIT] = 12, [WARN] = 9, [SCHEM] = 0 })
setIni(10)
boot()
check(#commands == 0 and cvars[LIMIT] == 12 and cvars[WARN] == 9, 'a setting under the game\'s own value changes nothing')
setIni(50)
check(link.onApply() == true and cvars[LIMIT] == 50 and cvars[WARN] == 47, 'a setting over it keeps the game\'s own gap of 3')
setIni(10)
check(link.onApply() == true and cvars[LIMIT] == 12 and cvars[WARN] == 9, 'back down: the game\'s own values')

-- =========================================== learning schematics anywhere ===============================================
-- ---- both rules None: the variable goes on, once -------------------------------------------------------------------------
newGame(game())
rules(NONE, NONE)
setIni(20)
boot()
check(cvars[SCHEM] == 1, 'both rules None: the game\'s variable is on')
check(#commands == 3 and commands[3].command == SCHEM .. ' 1', 'one more command, after the two for the vehicles')
check(commands[3].context == pc and commands[3].player == pc, 'through the player controller')
check(logged('the game\'s own ' .. SCHEM .. ': 0'), 'the game\'s own value said')
check(logged('schematics: learnable anywhere (Dropped on death: None, Lost on sandworm death: None)'), 'the rule said')
tick(5)
check(#commands == 3 and count('schematics: learnable anywhere') == 1, 'nothing written while the game keeps it, and said once')
check(link.onApply() == true, 'and both passes are on target')

-- ---- one rule that loses something, or one that is Default: the game's rule stays -------------------------------------------
for _, case in ipairs({ { NONE, BACKPACK }, { BACKPACK, NONE }, { NONE, ALL }, { ALL, NONE }, { NONE, DEFAULT },
    { DEFAULT, NONE }, { DEFAULT, DEFAULT }, { BACKPACK, BACKPACK }, { ALL, ALL } }) do
    newGame(game())
    rules(case[1], case[2])
    setIni(20)
    boot()
    tick(2)
    local label = RULE_NAMES[case[1]] .. '/' .. RULE_NAMES[case[2]]
    check(cvars[SCHEM] == 0 and schematicCommands() == 0, label .. ': the variable stays as the game has it, nothing written')
    check(logged('schematics: the game\'s location rule stays (Dropped on death: ' .. RULE_NAMES[case[1]] ..
        ', Lost on sandworm death: ' .. RULE_NAMES[case[2]] .. ')'), label .. ': said')
end

-- ---- the setting, from Mod Settings: off puts the game's value back, on again turns it on ------------------------------------
newGame(game())
rules(NONE, NONE)
setIni(20)
boot()
check(cvars[SCHEM] == 1, 'on')
setIni(20, false)
check(link.onApply() == true and cvars[SCHEM] == 0, 'the setting off: the game\'s value back at once')
check(commands[#commands].command == SCHEM .. ' 0', 'by the console')
check(logged('settings read: vehicle limit 20, learn schematics anywhere off'), 'the setting said')
check(logged('schematics: the game\'s location rule stays (the setting is off)'), 'and the rule')
tick(3)
check(cvars[SCHEM] == 0 and count('the setting is off') == 1, 'and it stays off, said once')
setIni(20, true)
check(link.onApply() == true and cvars[SCHEM] == 1, 'on again')

-- ---- the world's rules change while playing: followed, both ways --------------------------------------------------------
newGame(game())
rules(NONE, NONE)
setIni(20)
boot()
check(cvars[SCHEM] == 1, 'on at start')
rules(NONE, BACKPACK)
tick()
check(cvars[SCHEM] == 0 and logged('schematics: the game\'s location rule stays (Dropped on death: None, Lost on sandworm death: Backpack)'),
    'a rule that loses something: the game\'s value back')
rules(NONE, NONE)
tick()
check(cvars[SCHEM] == 1 and count('schematics: learnable anywhere') == 2, 'and on again')
rules(BACKPACK, NONE)
tick(3)
check(cvars[SCHEM] == 0 and schematicCommands() == 4, 'on at start and three changes: four commands, nothing in between')

-- ---- the rules can't be read: the game's own value, said once ---------------------------------------------------------------
newGame(game())
rules(NONE, NONE)
worldLoaded = false
boot()
tick(3)
check(cvars[SCHEM] == 0 and schematicCommands() == 0, 'no world settings yet: nothing written')
check(count('the world\'s death rules are not known (the world\'s settings are not loaded yet); the game\'s rule stays') == 1, 'said once')
local reason
ok, reason = link.onApply()
check(ok == false and reason:find('the world\'s death rules are not known', 1, true), 'Mod Settings is told')
check(cvars[LIMIT] == 20, 'the vehicle limit is applied all the same')
worldLoaded = true
tick()
check(cvars[SCHEM] == 1 and link.onApply() == true, 'on when the world\'s settings are there')
world.IsValid = function() return false end -- the settings object went away
tick()
check(cvars[SCHEM] == 0, 'an object that is gone: what was on is put back, not kept on blind')
world.IsValid = function() return true end
tick()
check(cvars[SCHEM] == 1, 'and on again')

newGame(game())
rules(NONE, NONE)
listLoaded = false
boot()
check(cvars[SCHEM] == 0 and logged('(the game\'s list of death rules was not found)'), 'no list of rule names: left alone')
listLoaded = true
tick()
check(cvars[SCHEM] == 1, 'on when it is found')

newGame(game())
rules(NONE, NONE)
world.DropEquipmentOnDeath = nil
boot()
check(cvars[SCHEM] == 0 and logged('(Dropped on death could not be read)'), 'a rule that can\'t be read: left alone')
world.DropEquipmentOnDeath, world.SandwormConsequences = NONE, nil
tick()
check(cvars[SCHEM] == 0 and logged('(Lost on sandworm death could not be read)'), 'the other too')
newGame(game())
rules(99, NONE) -- a value the list does not know: its name comes back as a bare "None", which is not the game's None
boot()
check(cvars[SCHEM] == 0 and schematicCommands() == 0, 'a bare "None" for an unknown value is not None')
check(logged('(Dropped on death: unknown, Lost on sandworm death: None)'), 'and it is said as unknown, not as None')

-- ---- the variable is not the game's (a patch renamed it): said once, the vehicles unaffected ------------------------------------
newGame({ [LIMIT] = 10, [WARN] = 8 })
rules(NONE, NONE)
setIni(20)
boot()
tick(4)
check(cvars[LIMIT] == 20 and cvars[WARN] == 18, 'the vehicles are done')
check(count('learn schematics anywhere: could not set ' .. SCHEM .. ' to 1 (the game kept 0); trying again') == 1, 'said once')
check(schematicCommands() == 5, 'and tried again every pass')
ok, reason = link.onApply()
check(ok == false and reason:find('the game kept 0', 1, true), 'Mod Settings gets the reason')

-- ---- the game's own value is already on: nothing to write, and off does not turn it off --------------------------------------
newGame({ [LIMIT] = 10, [WARN] = 8, [SCHEM] = 1 })
rules(NONE, NONE)
boot()
check(schematicCommands() == 0 and logged('the game\'s own ' .. SCHEM .. ': 1'), 'already on: nothing written')
rules(BACKPACK, NONE)
tick()
check(schematicCommands() == 0 and cvars[SCHEM] == 1, 'the game\'s own value is what stays')

-- ---- something puts the variable back: written again, said at the first time ----------------------------------------------------
newGame(game())
rules(NONE, NONE)
boot()
cvars[SCHEM] = 0
tick()
check(cvars[SCHEM] == 1, 'put back on')
check(count('the game put ' .. SCHEM .. ' back') == 1 and logged('(it read 0; 1 time): 1 again'), 'said once')
cvars[SCHEM] = 0
tick()
check(cvars[SCHEM] == 1 and count('the game put ' .. SCHEM .. ' back') == 1, 'a second time is not said again at once')

-- ---- the console refuses the write, or there is no player controller: said, never claimed ------------------------------------
newGame(game())
rules(NONE, NONE)
refuse[SCHEM] = true
boot()
tick(3)
check(cvars[SCHEM] == 0 and not logged('schematics: learnable'), 'a refused write is not reported as done')
check(count('(the game kept 0); trying again') == 1, 'said once')
refuse[SCHEM] = nil
tick()
check(cvars[SCHEM] == 1 and logged('schematics: learnable anywhere'), 'on when the console takes it')
newGame(game())
rules(NONE, NONE)
hasPc = false
boot()
tick(3)
check(cvars[SCHEM] == 0 and count('learn schematics anywhere: could not set ' .. SCHEM .. ' to 1 (no player controller yet); trying again') == 1,
    'no player controller: said once')
hasPc = true
tick()
check(cvars[SCHEM] == 1, 'on when there is one')

-- ---- one pass failing does not stop the other ---------------------------------------------------------------------------------
newGame(game())
rules(NONE, NONE)
patchRules = function(T) T.vehicleTargets = function() error('vehicle rules boom') end end
setIni(20)
boot()
tick(3)
check(cvars[SCHEM] == 1 and cvars[LIMIT] == 10, 'the vehicle pass throws: the schematic pass still runs')
check(count('error in vehicle limit (') == 1 and logged('vehicle rules boom'), 'the error said once')
ok, reason = link.onApply()
check(ok == false and reason == 'error in vehicle limit', 'Mod Settings is told')
newGame(game())
rules(NONE, NONE)
patchRules = function(T) T.schematicTarget = function() error('schematic rules boom') end end
boot()
tick(3)
check(cvars[LIMIT] == 20 and cvars[SCHEM] == 0, 'the schematic pass throws: the vehicle pass still runs')
check(count('error in schematics (') == 1 and logged('schematic rules boom'), 'the error said once')
ok, reason = link.onApply()
check(ok == false and reason == 'error in schematics', 'Mod Settings is told')
patchRules = nil

-- ---- a fresh install: the mod.ini as shipped gives 20 and 18 for the vehicles, and schematics on -----------------------------
newGame(game())
rules(NONE, NONE)
writeFile(iniFile, iniText)
boot()
check(cvars[LIMIT] == 20 and cvars[WARN] == 18 and cvars[SCHEM] == 1, 'the file as shipped: 20 and 18, and schematics on')
check(logged('ready (' .. VERSION .. '): vehicle limit 20, learn schematics anywhere on'), 'and the log says so')

-- ---- an update: the user's mod.ini from 0.1.0 (no schematics setting) gets it, with the user's own vehicle limit -------------
local oldIni = iniText:sub(1, iniText:find('\n; @label Learn schematics anywhere', 1, true)):gsub('VehicleLimit=%d+', 'VehicleLimit=33')
check(not oldIni:find('SchematicsAnywhere', 1, true), 'the old file has no schematics setting')
local defaultFile = os.tmpname()
writeFile(defaultFile, iniText)
redirect['GameTweaks/mod.ini.default'] = defaultFile
newGame(game())
rules(NONE, NONE)
writeFile(iniFile, oldIni)
boot()
check(logged('settings added to mod.ini by this version: SchematicsAnywhere'), 'the new setting is added to the kept file')
local upgraded = readFile(iniFile)
check(upgraded:find('VehicleLimit=33', 1, true) and upgraded:find('SchematicsAnywhere=true', 1, true)
    and upgraded:find('; @label Learn schematics anywhere', 1, true), 'the user\'s value kept, the new setting with its notes')
check(cvars[LIMIT] == 33 and cvars[SCHEM] == 1, 'and both apply')
redirect['GameTweaks/mod.ini.default'] = nil
os.remove(defaultFile)

-- ---- settings that are not numbers or words, a missing mod.ini: the defaults ----------------------------------------------------
newGame(game())
rules(NONE, NONE)
writeFile(iniFile, (iniText:gsub('VehicleLimit=%d+', 'VehicleLimit=lots'):gsub('SchematicsAnywhere=%a+', 'SchematicsAnywhere=maybe')))
boot()
check(cvars[LIMIT] == 20 and cvars[WARN] == 18 and cvars[SCHEM] == 1, 'not a number, not a word: the defaults, 20 and on')
newGame(game())
rules(NONE, NONE)
redirect['GameTweaks/mod.ini'] = iniFile .. '.missing'
boot()
check(cvars[LIMIT] == 20 and cvars[WARN] == 18 and cvars[SCHEM] == 1, 'no mod.ini: the defaults')
redirect['GameTweaks/mod.ini'] = iniFile
newGame(game())
setIni(5)
boot()
check(cvars[LIMIT] == 10 and #commands == 0, 'a setting under 10 reads as 10: the game\'s own, nothing written')

-- =========================================== dungeon unlocks by clear time ==============================================
-- The user's save (2026-12-09): the best run of each dungeon the game's list holds. The unlock is the entry + 1.
local ELECTRIC, RADIATION, POISON, FIRE, FACILITY = 'DA_Dgn_152_Electric', 'DA_Dgn_089_Radiation', 'DA_Dgn_195_Poison', 'DA_Dgn_136_Fire', 'DA_Dgn_Facility'
local DARKNESS, PIT = 'DA_Dgn_024_Darkness', 'DA_Dgn_Pit'
local function fnameOf(n) return { ToString = function() return n end } end
-- an entry of the list: only its Difficulty can be written (any other write fails the test); `raw` is the game's side of it
local function entry(name, diff, ms)
    local raw = { DungeonName = fnameOf(name), Difficulty = diff, DurationMs = ms, PlayersNum = 1 }
    local st = { writes = 0, raw = raw }
    setmetatable(st, { __index = raw, __newindex = function(_, k, v)
        if k ~= 'Difficulty' then touched('a write to ' .. tostring(k)) return end
        st.writes = st.writes + 1
        if not st.refuse then raw.Difficulty = v end
    end })
    return st
end
local function coordinator(id, structs)
    local array = { ForEach = function(_, fn) for i, st in ipairs(structs) do fn(i, { get = function() return st end }) end end }
    return { IsValid = function() return true end, GetFullName = function() return id end,
        m_BestCompletionStats = { bIsValid = true, Collection = array } }
end
local function save() -- what the game builds from the user's save at every load
    return { entry(ELECTRIC, 5, 1130297), entry(RADIATION, 3, 657305), entry(POISON, 3, 520117), entry(FIRE, 3, 548508), entry(FACILITY, 6, 1064443) }
end
local function diffs(structs) -- dungeon -> the entry's Difficulty
    local d = {}
    for _, st in ipairs(structs) do d[st.DungeonName:ToString()] = st.Difficulty end
    return d
end
local function writesOf(structs) local n = 0 for _, st in ipairs(structs) do n = n + st.writes end return n end
-- a dungeon the player is in: a run that took `minutes`:`seconds`.`ms`, each started a second after the one before (every run has a start
-- of its own), with the times as the date getters give them: { year, month, day, hour, minute, second, millisecond }
local function at(h, m, sec, ms) return { 2026, 12, 9, h, m, sec, ms or 0 } end
local startAt = 0
local function sinceThree(sec, ms) return at(3 + sec // 3600, sec % 3600 // 60, sec % 60, ms) end
local function finished(name, difficulty, minutes, seconds, ms)
    startAt = startAt + 1
    return { IsValid = function() return true end,
        m_DungeonDataAsset = { IsValid = function() return true end, GetFName = function() return fnameOf(name) end },
        m_State = { Difficulty = difficulty, bIsCompleted = true, StartTime = sinceThree(startAt), CompletionTime = sinceThree(startAt + minutes * 60 + seconds, ms) } }
end
local function mod(structs) -- a game start with the user's list; settings go after this call (it writes the shipped mod.ini)
    newGame(game())
    rules(DEFAULT, DEFAULT)
    setIni(20)
    coordinators = { coordinator('Player.DungeonCoordinator', structs) }
end
local function earned() -- the records file as a table
    local f = realOpen(recFile, 'r')
    local t = {}
    if f then
        for line in f:lines() do local n, v = line:match('^(%S+) (%d+)$') if n then t[n] = tonumber(v) end end
        f:close()
    end
    return t
end

-- ---- the runs already in the save count, once: the entries are raised, the records written -----------------------------------
noRecords()
local structs = save()
mod(structs)
boot()
local d = diffs(structs)
check(d[ELECTRIC] == 12 and d[RADIATION] == 12 and d[POISON] == 12 and d[FIRE] == 12 and d[FACILITY] == 13,
    'the save\'s best runs earn: Electric 5 in 18:50 (8 levels) 12, the three at 3 under 15 minutes 12, the Facility 6 in 17:44 (8 levels) 13')
check(logged('dungeon unlock: ' .. ELECTRIC .. ' earned up to difficulty 13 (best saved run at difficulty 5 in 18:50: 8 levels)'), 'Electric said: unlocks 13')
check(logged('dungeon unlock: ' .. RADIATION .. ' earned up to difficulty 13 (best saved run at difficulty 3 in 10:57: 10 levels)'), 'Radiation said')
check(logged('dungeon unlock: ' .. FACILITY .. ' earned up to difficulty 14 (best saved run at difficulty 6 in 17:44: 8 levels)'), 'the Facility said: unlocks 14')
check(logged('the game\'s list of best completions: ' .. ELECTRIC .. ' 5, ' .. RADIATION .. ' 3, ' .. POISON .. ' 3, ' .. FIRE .. ' 3, ' .. FACILITY .. ' 6'),
    'the game\'s own list said once, at the start')
check(logged('dungeon unlock: ' .. ELECTRIC .. ' now unlocks up to difficulty 13 (the game\'s own: 6)'), 'and what it was given')
check(logged('ready (' .. VERSION .. '): vehicle limit 20, learn schematics anywhere on, dungeon unlocks on (10 levels up to 15 min, one less per 2 min, at least 5; all dungeons off)'),
    'the settings in the ready line')
local rec = earned()
check(rec[ELECTRIC] == 12 and rec[RADIATION] == 12 and rec[POISON] == 12 and rec[FIRE] == 12 and rec[FACILITY] == 13, 'the records file holds them')
check(writesOf(structs) == 5, 'each entry written once')
tick(5)
check(writesOf(structs) == 5 and count('earned up to') == 5 and count('the game\'s list of best completions') == 1, 'nothing more while the game keeps them')
check(#structs == 5, 'no entry added or removed')
check(link.onApply() == true, 'Mod Settings: on target')

-- ---- a restart: the list is rebuilt from the save, the file is read: raised again, nothing earned a second time --------------------
local before = readFile(recFile)
structs = save()
mod(structs)
boot()
d = diffs(structs)
check(d[ELECTRIC] == 12 and d[FACILITY] == 13 and d[FIRE] == 12, 'raised again from the file')
check(count('earned up to') == 0, 'the records already there: nothing earned again')
check(readFile(recFile) == before, 'and the file is as it was')

-- ---- a finished run at another difficulty: earned from the difficulty RUN -----------------------------------------------------------
-- Radiation at 8 in 10:00: 10 levels, up to 18 (the entry 17), whatever the best saved run is
local radiationRun = finished(RADIATION, 8, 10, 0)
scalers = { radiationRun }
tick()
d = diffs(structs)
check(d[RADIATION] == 17 and logged('dungeon unlock: ' .. RADIATION .. ' earned up to difficulty 18 (cleared at difficulty 8 in 10:00: 10 levels)'), 'Radiation at 8 in 10:00: up to 18')
check(d[ELECTRIC] == 12 and d[FACILITY] == 13, 'the others stay with their own')
check(earned()[RADIATION] == 17, 'in the file')
local w = writesOf(structs)
tick(5)
check(writesOf(structs) == w and count('earned up to') == 1, 'the same finished run, pass after pass: nothing more, said once')
-- Electric at 5 in 18:50 again (the user's own run): 8 levels, the entry 12: already there
scalers = { radiationRun, finished(ELECTRIC, 5, 18, 50, 297) }
tick()
check(logged('dungeon cleared: ' .. ELECTRIC .. ', difficulty 5 in 18:50: nothing to add (already up to difficulty 13)'), 'a run that earns no more is said, once')
tick(3)
check(count('nothing to add') == 1 and diffs(structs)[ELECTRIC] == 12, 'and changes nothing')
-- a slower, lower run never lowers what is earned: Radiation at 3 in 40:00
scalers = { finished(RADIATION, 3, 40, 0) }
tick(2)
check(diffs(structs)[RADIATION] == 17 and earned()[RADIATION] == 17, 'a slow run at 3 (5 levels, entry 7) does not lower Radiation')
-- and a better one raises it
scalers = { finished(RADIATION, 20, 12, 0) }
tick()
check(diffs(structs)[RADIATION] == 29 and logged('earned up to difficulty 30 (cleared at difficulty 20 in 12:00: 10 levels)'), 'Radiation at 20 in 12:00: up to 30')
scalers = nil

-- ---- a finished run of a dungeon the list already has (first pass of a game): not mistaken for a first clear -------------------------------------
noRecords()
structs = save()
mod(structs)
scalers = { finished(ELECTRIC, 5, 10, 0) }
boot()
tick(3)
check(not logged('has no entry in the game') and not logged('the game made the list entry'), 'an entry the list already has: no first-clear lines')
check(earned()[ELECTRIC] == 14 and diffs(structs)[ELECTRIC] == 14, 'and the run counts: 5 + 10 - 1')

-- ---- the rounding table, end to end: a first clear of the Old Quarry at 5, in each time (the entry is difficulty + levels - 1) --------
for _, row in ipairs({ { 15, 0, 0, 14 }, { 15, 1, 0, 13 }, { 16, 59, 0, 13 }, { 17, 0, 0, 13 }, { 17, 1, 0, 12 }, { 19, 0, 0, 12 }, { 19, 1, 0, 11 },
    { 23, 0, 0, 10 }, { 23, 1, 0, 9 }, { 40, 0, 0, 9 },
    -- the HUD shows whole seconds: 16:59.999 reads 16:59, 17:00.999 reads 17:00, 17:01.000 reads 17:01
    { 16, 59, 999, 13 }, { 17, 0, 999, 13 }, { 17, 1, 0, 12 } }) do
    noRecords()
    structs = save()
    mod(structs)
    scalers = { finished(PIT, 5, row[1], row[2], row[3]) }
    boot()
    check(earned()[PIT] == row[4], string.format('a run at 5 in %d:%02d.%03d: the entry %d, unlocks %d', row[1], row[2], row[3], row[4], row[4] + 1))
end

-- ---- the other settings: the numbers, and the switch ---------------------------------------------------------------------------------------
noRecords()
structs = save()
mod(structs)
setKey('DungeonFastMinutes', 10) setKey('DungeonFastLevels', 4) setKey('DungeonStepMinutes', 5) setKey('DungeonMinLevels', 2)
boot()
d = diffs(structs)
-- Electric 5 in 18:50: 8:50 over 10 minutes is 2 steps of 5: 2 levels, the entry 5 + 2 - 1 = 6. Radiation 3 in 10:57: one step, 3 levels: 5
check(d[ELECTRIC] == 6 and d[RADIATION] == 5 and d[FACILITY] == 7, 'other numbers: 4 levels in 10 minutes, a level per 5 minutes, at least 2')
check(logged('dungeon unlocks on (4 levels up to 10 min, one less per 5 min, at least 2; all dungeons off)'), 'said')
setKey('DungeonUnlock', 'false')
check(link.onApply() == true and diffs(structs)[ELECTRIC] == 5 and diffs(structs)[RADIATION] == 3 and diffs(structs)[FACILITY] == 6, 'off: the game\'s own values back at once')
check(logged('dungeon unlock: ' .. ELECTRIC .. ' is back to the game\'s own difficulty 6'), 'said')
check(logged('settings read: vehicle limit 20, learn schematics anywhere on, dungeon unlocks off'), 'the setting said')
tick(5)
check(diffs(structs)[ELECTRIC] == 5, 'and it stays')

-- ---- off from the start: nothing written, nothing earned; on later, the save counts ----------------------------------------------------------
noRecords()
structs = save()
mod(structs)
setKey('DungeonUnlock', 'false')
scalers = { finished(PIT, 5, 10, 0) }
boot()
tick(3)
check(writesOf(structs) == 0 and next(earned()) == nil and count('earned up to') == 0, 'off: no write, no record, a finished run not counted')
scalers = nil
setKey('DungeonUnlock', 'true')
check(link.onApply() == true and diffs(structs)[ELECTRIC] == 12 and count('earned up to') == 5, 'on: the saved runs count then')

-- ---- the global setting: the highest unlock earned applies to every dungeon with an entry, and goes away when turned off -------------------------
noRecords()
structs = save()
mod(structs)
boot()
check(diffs(structs)[FACILITY] == 13 and diffs(structs)[FIRE] == 12, 'not shared: each its own')
setKey('GlobalDungeonUnlocks', 'true')
check(link.onApply() == true, 'applied')
d = diffs(structs)
check(d[ELECTRIC] == 13 and d[RADIATION] == 13 and d[POISON] == 13 and d[FIRE] == 13 and d[FACILITY] == 13, 'shared: all at the highest earned, the Facility\'s 13 (unlocks 14)')
check(logged('settings read: vehicle limit 20, learn schematics anywhere on, dungeon unlocks on (10 levels up to 15 min, one less per 2 min, at least 5; all dungeons on)'), 'said')
check(#structs == 5, 'no entry added: only those the game has')
scalers = { finished(RADIATION, 8, 10, 0) } -- one clear raises every dungeon
tick()
d = diffs(structs)
check(d[RADIATION] == 17 and d[ELECTRIC] == 17 and d[POISON] == 17 and d[FIRE] == 17 and d[FACILITY] == 17, 'one clear (Radiation at 8 in 10:00) raises them all to 17')
scalers = nil
check(earned()[ELECTRIC] == 12 and earned()[RADIATION] == 17, 'the file keeps each dungeon\'s own record')
setKey('GlobalDungeonUnlocks', 'false')
check(link.onApply() == true, 'applied')
d = diffs(structs)
check(d[RADIATION] == 17 and d[ELECTRIC] == 12 and d[POISON] == 12 and d[FIRE] == 12 and d[FACILITY] == 13, 'turned off: each dungeon back to its own, at once')
setKey('GlobalDungeonUnlocks', 'true')
setKey('DungeonUnlock', 'false')
link.onApply()
d = diffs(structs)
check(d[ELECTRIC] == 5 and d[RADIATION] == 3 and d[FACILITY] == 6, 'shared on but the unlocks off: nothing raised, the game\'s own')
setKey('DungeonUnlock', 'true')
link.onApply()
check(diffs(structs)[ELECTRIC] == 17 and count('earned up to') == 6, 'on again: back, and nothing earned a second time (5 saved runs and the clear)')
-- a restart with shared on: the file has it all
structs = save()
mod(structs)
setKey('GlobalDungeonUnlocks', 'true')
boot()
d = diffs(structs)
check(d[ELECTRIC] == 17 and d[FACILITY] == 17 and count('earned up to') == 0, 'a restart with it on: every entry at 17 from the file')

-- ---- a dungeon never cleared has no entry: the game's list is not added to; its first clear is kept until the game makes the entry -------------------
noRecords()
structs = save()
mod(structs)
setKey('GlobalDungeonUnlocks', 'true')
boot()
check(diffs(structs)[DARKNESS] == nil and diffs(structs)[PIT] == nil and #structs == 5, 'shared: still no entry for dungeons never cleared')
scalers = { finished(PIT, 3, 10, 0) } -- the first clear of the Old Quarry at 3 in 10:00: the entry 12
tick(2) -- one pass earns it, the next sees the list still has no entry for it
check(logged('dungeon unlock: ' .. PIT .. ' earned up to difficulty 13 (cleared at difficulty 3 in 10:00: 10 levels)'), 'earned')
check(logged('dungeon unlock: ' .. PIT .. ' has no entry in the game\'s list yet (a first clear); it is raised once the game makes one'), 'and said that there is no entry yet')
tick(4)
check(#structs == 5 and count('has no entry in the game') == 1, 'nothing added to the list, said once')
check(earned()[PIT] == 12, 'kept in the file')
structs[#structs + 1] = entry(PIT, 3, 600000) -- the game makes the entry
tick()
check(logged('the game made the list entry of ' .. PIT) and diffs(structs)[PIT] == 13, 'the entry appears: raised (shared: the highest, 13)')
scalers = nil
-- the entry that is made for a first clear is the run itself: it earns the same (3 in 10:00)
noRecords()
structs = save()
mod(structs)
boot()
structs[#structs + 1] = entry(DARKNESS, 3, 899000) -- a first clear, 14:59: the entry arrives without our live scan having seen the run
tick()
check(diffs(structs)[DARKNESS] == 12 and logged('earned up to difficulty 13 (best saved run at difficulty 3 in 14:59: 10 levels)'), 'a new entry earns from its own run')

-- ---- the game changes an entry (a better run, a load of another save): its value is the game's own now ------------------------------------------
noRecords()
structs = save()
mod(structs)
boot()
structs[4].raw.Difficulty, structs[4].raw.DurationMs = 4, 300000 -- Fire: a better run, difficulty 4 in 5:00; the game replaces the entry (and our raise)
tick()
check(logged('the game changed the list entry of ' .. FIRE .. ': difficulty 3 (548508 ms) -> 4 (300000 ms)'), 'said')
check(diffs(structs)[FIRE] == 13 and earned()[FIRE] == 13 and logged('earned up to difficulty 14 (best saved run at difficulty 4 in 5:00: 10 levels)'),
    'the new best run earns (4 + 10 - 1) and the entry follows')
tick(3)
check(count('the game changed the list entry') == 1, 'said once')
-- a load without a restart: the list comes back as the save has it; raised again, not mistaken for a change
noRecords()
structs = save()
mod(structs)
boot()
for _, st in ipairs(structs) do st.raw.Difficulty = ({ [ELECTRIC] = 5, [RADIATION] = 3, [POISON] = 3, [FIRE] = 3, [FACILITY] = 6 })[st.DungeonName:ToString()] end
tick()
d = diffs(structs)
check(d[ELECTRIC] == 12 and d[FACILITY] == 13 and count('the game changed the list entry') == 0, 'a reload: raised again, not a change of the game\'s own')
-- a list that lingers from an earlier world, next to the current one: each its own, no flip-flop in the log
noRecords()
structs = save()
local stale = { entry(ELECTRIC, 4, 2000000) }
mod(structs)
coordinators[2] = coordinator('Old.DungeonCoordinator', stale)
boot()
tick(5)
check(diffs(structs)[ELECTRIC] == 12 and diffs(stale)[ELECTRIC] == 12, 'two lists: both raised to the record')
check(count('the game changed the list entry') == 0, 'and no change said between them')

-- ---- the entry's write is refused: said, never claimed ------------------------------------------------------------------------------------------
noRecords()
structs = save()
rawset(structs[1], 'refuse', true) -- the game ignores a write to this entry
mod(structs)
boot()
check(diffs(structs)[ELECTRIC] == 5 and diffs(structs)[RADIATION] == 12, 'one entry refused, the others raised')
check(logged('dungeon unlocks: could not set the entry of ' .. ELECTRIC .. ' to 12 (the game kept 5); trying again') and count('could not set the entry') == 1, 'said once')
tick(3)
check(count('could not set the entry') == 1, 'not every pass')
local ok2, why2 = link.onApply()
check(ok2 == false and why2:find('could not set the entry of ' .. ELECTRIC, 1, true), 'Mod Settings is told')
rawset(structs[1], 'refuse', nil)
tick()
check(diffs(structs)[ELECTRIC] == 12 and link.onApply() == true, 'raised when the game takes it')

-- ---- the records file can't be written: kept in memory, said once, written when it can ------------------------------------------------------------------
noRecords()
structs = save()
mod(structs)
redirect['GameTweaks/dungeon_unlocks.txt.tmp'] = '/nonexistent-dir/x.tmp'
boot()
check(diffs(structs)[ELECTRIC] == 12, 'the entries are raised all the same')
check(count('could not save dungeon_unlocks.txt (') == 1, 'said once')
tick(3)
check(count('could not save dungeon_unlocks.txt (') == 1 and next(earned()) == nil, 'and nothing in the file yet')
redirect['GameTweaks/dungeon_unlocks.txt.tmp'] = recFile .. '.tmp'
tick()
check(earned()[ELECTRIC] == 12 and earned()[FACILITY] == 13, 'written when it can be')

-- ---- a run that can't be timed earns nothing -------------------------------------------------------------------------------------------------------
noRecords()
structs = save()
mod(structs)
local unset = finished(PIT, 5, 10, 0)
unset.m_State.StartTime = { 1, 1, 1, 0, 0, 0, 0 }
local noLevel = finished(PIT, 0, 10, 0) -- a difficulty that was never chosen
local backwards = finished(DARKNESS, 5, 10, 0)
backwards.m_State.CompletionTime = at(2, 0, 0)
local notDone = finished(POISON, 5, 10, 0)
notDone.m_State.bIsCompleted = false
scalers = { unset, noLevel, backwards, notDone }
boot()
tick(3)
check(earned()[PIT] == nil and earned()[DARKNESS] == nil and earned()[POISON] == 12, 'none of them earns: only the saved run does')
check(logged('dungeon cleared: ' .. PIT .. ', but the run could not be timed (difficulty 5, start 1,1,1,0,0,0,0') and logged('dungeon cleared: ' .. DARKNESS .. ', but the run could not be timed (difficulty 5,')
    and count('could not be timed') == 2, 'each dungeon whose finished run could not be timed said once (two runs of the Old Quarry: once)')
check(not logged(POISON .. ', but the run'), 'one not finished is not a run')
-- the date getters not found yet: not a run yet, a run when they are
noRecords()
structs = save()
mod(structs)
scalers = { finished(PIT, 5, 10, 0) }
mathLoaded = false
boot()
tick(2)
check(earned()[PIT] == nil and logged('but the run could not be timed (difficulty 5, start unreadable, end unreadable)'), 'no date getters: said, nothing earned')
mathLoaded = true
tick()
check(earned()[PIT] == 14, 'counted when they are found: 5 + 10 - 1')

-- ---- no list yet (the main menu), and a settings file that is not the shipped one -------------------------------------------------------------------
newGame(game())
rules(DEFAULT, DEFAULT)
setIni(20)
boot()
tick(3)
check(link.onApply() == true and count('error in dungeon unlocks') == 0, 'no list of best completions: nothing to do, no error')

-- ---- the pass throws: the others still run ------------------------------------------------------------------------------------------------------------
noRecords()
structs = save()
mod(structs)
patchRules = function(R) R.dungeonLevels = function() error('dungeon rules boom') end end
boot()
tick(3)
check(cvars[LIMIT] == 20 and count('error in dungeon unlocks (') == 1 and logged('dungeon rules boom'), 'the dungeon pass throws: the vehicle limit is applied, the error said once')
ok2, why2 = link.onApply()
check(ok2 == false and why2 == 'error in dungeon unlocks', 'Mod Settings is told')
patchRules = nil

-- ---- an update from 0.2.0: the mod.ini has the old two settings; the new ones are added with the user's values kept -----------------------------------------------
local oldIni2 = iniText:sub(1, iniText:find('\n; @label Dungeon unlocks by clear time', 1, true)):gsub('VehicleLimit=%d+', 'VehicleLimit=33')
check(oldIni2:find('SchematicsAnywhere', 1, true) and not oldIni2:find('DungeonUnlock', 1, true), 'the 0.2.0 file has no dungeon setting')
local defaultFile2 = os.tmpname()
writeFile(defaultFile2, iniText)
redirect['GameTweaks/mod.ini.default'] = defaultFile2
noRecords()
structs = save()
mod(structs)
writeFile(iniFile, oldIni2)
boot()
check(logged('settings added to mod.ini by this version: DungeonUnlock, DungeonFastMinutes, DungeonFastLevels, DungeonStepMinutes, DungeonMinLevels, GlobalDungeonUnlocks'),
    'all six new settings are added')
local upgraded2 = readFile(iniFile)
check(upgraded2:find('VehicleLimit=33', 1, true) and upgraded2:find('DungeonUnlock=true', 1, true) and upgraded2:find('GlobalDungeonUnlocks=false', 1, true)
    and upgraded2:find('; @label Dungeon unlocks: shared by all dungeons', 1, true), 'the user\'s value kept, the new ones with their notes and defaults')
check(cvars[LIMIT] == 33 and diffs(structs)[ELECTRIC] == 12, 'and both apply: dungeon unlocks on, shared off')
redirect['GameTweaks/mod.ini.default'] = nil
os.remove(defaultFile2)
check(upgraded2:find('StilltentWaterMultiplier=1', 1, true) and logged(', StilltentWaterMultiplier'), 'the Stilltent setting comes with that update too, at 1 (the game\'s own rate)')
noRecords()

-- ---- the Stilltent's water gather rate ----------------------------------------------------------------------------
-- The setting multiplies m_WaterGenerationAmountPerUpdate of the Stilltent rows in CDT_PlaceableData (1 unit in both rows, the
-- interval is left alone: 5.0 s and 3.75 s). Seen live 2026-12-12: an amount of 3 gave 3 units a second on the Double-sealed tent.
local TENT_TABLE = 'CompositeDataTable /Game/Dune/Systems/Building/Data/CDT_PlaceableData.CDT_PlaceableData'
local SECS, AMOUNT = 'm_WaterGenerationRateInSecs', 'm_WaterGenerationAmountPerUpdate'
local PLAIN, DOUBLE = 'Stilltent_Placeable', 'Stilltent_Placeable_Unique_01'
local rows, refuseWrite, findRows
local function f32(x) return (string.unpack('<f', string.pack('<f', x))) end -- the game keeps 32-bit floats and whole numbers
local function tentRow(seconds, amount)
    local data = { [SECS] = seconds and f32(seconds), [AMOUNT] = amount }
    return setmetatable({}, { __index = data, __newindex = function(_, k, v)
        if refuseWrite then return end
        data[k] = (k == AMOUNT) and math.tointeger(v) or f32(v)
    end })
end
local function placeableTable(contents, valid)
    local t = { IsValid = function() return valid.now end, GetFullName = function() return TENT_TABLE end }
    function t:FindRow(name) findRows = findRows + 1 return contents[name] end -- by plain string, as WiseCore finds rows
    return t
end
local alive -- the table's validity (the game frees the table and loads another)
local function loadTable()
    rows = { [PLAIN] = tentRow(5.0, 1), [DOUBLE] = tentRow(3.75, 1) }
    alive = { now = true }
    local decoy = { IsValid = function() return true end, GetFullName = function() return 'DataTable /Game/Dune/Systems/Building/Data/DT_Other.DT_Other' end }
    dataTables = { decoy, placeableTable(rows, alive) }
end
local function tentGame(multiplier, withTable)
    newGame(game())
    rules(DEFAULT, DEFAULT)
    setIni(20)
    setKey('StilltentWaterMultiplier', multiplier)
    refuseWrite, findRows = false, 0
    if withTable then loadTable() else rows, alive = {}, { now = true } end
end
local function amounts() return rows[PLAIN] and rows[PLAIN][AMOUNT], rows[DOUBLE] and rows[DOUBLE][AMOUNT] end -- a row can be missing
local function intervalsUntouched() return rows[PLAIN][SECS] == 5.0 and rows[DOUBLE][SECS] == 3.75 end

-- x1 (the shipped setting): the game's own rate, the table is not even looked at
tentGame(1, true)
boot()
tick(3)
check(findRows == 0 and select(1, amounts()) == 1 and select(2, amounts()) == 1, 'x1, nothing written before: the rows are not read or written')
check(not logged('stilltent water gather rate:') and not logged('water gathering'), 'and nothing is said')

-- x5 at start, the table there: both amounts written once, the intervals left alone
tentGame(5, true)
boot()
check(select(1, amounts()) == 5 and select(2, amounts()) == 5 and intervalsUntouched(), 'x5: 5 units per update on both tents, the intervals as the game has them')
check(logged('the game\'s own water gathering of ' .. PLAIN .. ': 1 unit per update') and logged('the game\'s own water gathering of ' .. DOUBLE .. ': 1 unit per update'),
    'the game\'s own amounts are said')
check(logged('stilltent water gather rate: ' .. PLAIN .. ' now gains 5 units per update (the game\'s own: 1 unit per update, x5); tents made from now on have it')
    and logged('stilltent water gather rate: ' .. DOUBLE .. ' now gains 5 units per update (the game\'s own: 1 unit per update, x5); tents made from now on have it'),
    'what was written is said')
local told = #logs
tick(4)
check(#logs == told and select(1, amounts()) == 5, 'the next passes read the rows and say and write nothing more')
check(logged('stilltent water gather rate x5') and not logged('error in'), 'the start-up line says x5, and no pass failed')
check(cvars[LIMIT] == 20, 'the other tweaks run as before')

-- the setting changed in Mod Settings, while playing: written again from the game's own amount (not from the last one written)
setKey('StilltentWaterMultiplier', 2)
check(link.onApply() == true, 'Mod Settings applies it')
check(select(1, amounts()) == 2 and select(2, amounts()) == 2, 'x2: 2 units per update (from the game\'s 1, not from 5)')
setKey('StilltentWaterMultiplier', 1)
link.onApply()
check(select(1, amounts()) == 1 and select(2, amounts()) == 1 and intervalsUntouched(), 'back to 1: the game\'s own amount')
check(logged('stilltent water gather rate: ' .. PLAIN .. ' is back to the game\'s own 1 unit per update'), 'and said')
told = #logs
tick(3)
check(#logs == told and select(1, amounts()) == 1, 'and then left alone')
setKey('StilltentWaterMultiplier', 3)
link.onApply()
check(select(1, amounts()) == 3 and select(2, amounts()) == 3, 'x3 after that')
-- a setting that is not a whole number is rounded where the settings are read
setKey('StilltentWaterMultiplier', 2.5)
link.onApply()
check(select(1, amounts()) == 3 and logged('stilltent water gather rate x3'), 'an old mod.ini with 2.5: x3')

-- the table is not loaded yet at start (the main menu): said once, written when it appears
tentGame(5, false)
boot()
tick(3)
check(count('the game\'s placeable table is not loaded yet; trying again') == 1, 'no table: said once')
check(cvars[LIMIT] == 20 and not logged('error in'), 'the vehicle limit still applies, no pass failed')
loadTable()
tick()
check(select(1, amounts()) == 5 and select(2, amounts()) == 5, 'the table appears: both rows written')
-- a table with other names only is not the table
tentGame(5, false)
dataTables = { { IsValid = function() return true end, GetFullName = function() return 'DataTable /Game/Dune/Other.Other' end } }
boot()
check(logged('the game\'s placeable table is not loaded yet'), 'another table is not the placeable table')

-- the game frees the table and loads a fresh one (back to its own amounts): written again, and told
tentGame(5, true)
boot()
alive.now = false
loadTable()
tick()
check(select(1, amounts()) == 5 and select(2, amounts()) == 5, 'a fresh table: written again')
check(logged('the water gathering of ' .. PLAIN .. ' was set back (it read 1 unit per update; 1 time): 5 units per update again'), 'and told')
-- the game, or another mod, puts a new amount in a row: it is the game's own now (2, so x5 is 10)
rows[PLAIN][AMOUNT] = 2
tick()
check(logged('the game changed ' .. PLAIN .. ': 1 unit per update -> 2 units per update') and select(1, amounts()) == 10, 'an amount that is neither ours nor the old one: taken as the game\'s own')

-- one row missing: said once, the other still written
tentGame(5, true)
rows[DOUBLE] = nil
boot()
tick(2)
check(select(1, amounts()) == 5 and count('no ' .. AMOUNT .. ' field in the ' .. DOUBLE .. ' row yet; trying again') == 1, 'a missing row: said once, the other row written')
-- the field is not there (a patch renamed it)
tentGame(5, true)
rows[PLAIN] = tentRow(5.0, nil)
boot()
check(logged('no ' .. AMOUNT .. ' field in the ' .. PLAIN .. ' row yet') and select(2, amounts()) == 5, 'a row without the field: said, the other written')
-- a write the game refuses: said, tried again, and fine once it takes
tentGame(5, true)
refuseWrite = true
boot()
tick(3)
check(select(1, amounts()) == 1 and count('could not set ' .. PLAIN .. ' to 5 units per update (the game kept 1 unit per update)') == 1, 'a refused write: said once, not written')
refuseWrite = false
tick()
check(select(1, amounts()) == 5 and select(2, amounts()) == 5, 'and written when it takes')
check(not logged('the game changed'), 'a refused write is not taken as the game changing the row')
-- an amount that is not a whole positive number is left alone
tentGame(5, true)
rows[PLAIN] = tentRow(5.0, 0)
boot()
tick(2)
check(select(1, amounts()) == 0 and count(PLAIN .. ' reads 0 units per update: left alone') == 1 and select(2, amounts()) == 5, 'an own amount of 0: left alone, said once')

-- ---- autoloot: the settings reach the module, which listens to the game only once one is on (its own test: autoloot_test.lua)
newGame(game())
setIni(20)
local listening = 0
function RegisterHook(path)
    check(path == '/Script/DuneSandbox.DamageableActorComponent:MulticastHandleDeath', 'the death event')
    listening = listening + 1
end
boot()
tick(2)
check(listening == 0 and logged('autoloot enemies off, autoloot corpses off'), 'as shipped: off, and nothing is hooked')
setKey('AutolootCorpses', true)
check(link.onApply() == true and listening == 1 and logged('autoloot enemies off, autoloot corpses on'), 'turned on in Mod Settings: listening at once')
setKey('AutolootEnemies', true)
link.onApply()
tick(2)
check(listening == 1 and logged('autoloot enemies on, autoloot corpses on') and not logged('error in'), 'hooked once')

check(#touches == 0, 'no null object was used:\n' .. table.concat(touches, '\n'))
check(readFile('GameTweaks/mod.ini') == iniText, 'the repository\'s own mod.ini is as it was')
os.remove(iniFile)
noRecords()
print = function(...) io.stdout:write(table.concat({ ... }, '\t') .. '\n') end
print(passed .. ' checks passed')
