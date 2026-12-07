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
-- The mod.ini as shipped, with the vehicle limit set and (when given) the schematics setting.
local function setIni(vehicles, schematics)
    local text = iniText:gsub('VehicleLimit=%d+', 'VehicleLimit=' .. vehicles)
    if schematics ~= nil then text = text:gsub('SchematicsAnywhere=%a+', 'SchematicsAnywhere=' .. tostring(schematics)) end
    writeFile(iniFile, text)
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

-- ---- the fake game: the console variables, the library that reads and writes them, a player controller, the world's
-- settings (a class default with the two death rules) and the game's list of rule names -----------------------------------
local cvars, commands, refuse, library, hasPc, libraryLoaded, pc
local world, worldLoaded, lossList, listLoaded
local function newGame(values)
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
    return NULL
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

check(#touches == 0, 'no null object was used:\n' .. table.concat(touches, '\n'))
check(readFile('GameTweaks/mod.ini') == iniText, 'the repository\'s own mod.ini is as it was')
os.remove(iniFile)
print = function(...) io.stdout:write(table.concat({ ... }, '\t') .. '\n') end
print(passed .. ' checks passed')
