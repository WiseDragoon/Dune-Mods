-- Tests for how the Elevator uses WiseCore's shared Lua files (found by NativeSharedFolder, a function WiseCore's DLL registers into the mod's
-- Lua state): game.lua's native helper, settings.lua's upgrade, and what happens with an older WiseCore (no NativeSharedFolder), or one
-- whose folder lacks a file. Run from the repository root: lua5.4 Elevator/tests/wisecore_test.lua
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end
local function readAll(path) local f = assert(io.open(path, 'rb')) local t = f:read('a') f:close() return t end
StaticFindObject = function() return { IsValid = function() return true end } end -- a door that exists (game.lua asks for it first)

-- an older WiseCore: no NativeSharedFolder at all. The building grid is WiseCore's too, and nothing works without it: loading stops and says why.
NativeSharedFolder = nil
local loaded, why = pcall(dofile, 'Elevator/Scripts/game.lua')
check(loaded == false and why:find('building_grid.lua', 1, true) and why:find('NativeSharedFolder', 1, true) and why:find('up to date', 1, true),
    'older WiseCore: game.lua stops, naming the file and what is missing: ' .. tostring(why))

local function write(path, text) local f = assert(io.open(path, 'wb')) f:write(text) f:close() end

-- a folder with an older building_grid.lua (WiseCore 1.1.1 as released has none of what the shaft reading needs from it)
local dir = os.tmpname()
os.remove(dir)
os.execute('mkdir -p "' .. dir .. '"')
write(dir .. '/building_grid.lua', 'return { STEP = 512, grid = function() end, floorAt = function() end, forget = function() end }')
NativeSharedFolder = function() return dir end
loaded, why = pcall(dofile, 'Elevator/Scripts/game.lua')
check(loaded == false and why:find('too old', 1, true), 'an older building_grid.lua: game.lua stops and says it is too old: ' .. tostring(why))

-- a WiseCore whose shared folder has the grid but no native.lua (a broken install): the doors cannot be worked, the rest goes on
write(dir .. '/building_grid.lua', readAll('shared/building_grid.lua'))
local empty = dofile('Elevator/Scripts/game.lua')
check(empty.native.available() == false and empty.nativeWhy and empty.nativeWhy:find('native.lua', 1, true), 'a folder without native.lua: the helper is unavailable and the reason names the file')
local ok, reason, everywhere = empty.doorCheck('anything')
check(ok == false and everywhere == true and reason:find('native helper of WiseCore is missing', 1, true) and reason:find('native.lua', 1, true), 'without native.lua: doorCheck says no door can be worked, and why')

-- the real one: the repository's shared/ folder is what WiseCore carries
NativeSharedFolder = function() return 'shared' end
local real = dofile('Elevator/Scripts/game.lua')
check(real.nativeWhy == nil and type(real.native.read) == 'function' and type(real.native.available) == 'function', 'with WiseCore\'s native.lua: its functions are there')

-- preview.lua: finding the build preview is WiseCore's shared ghost.lua; without it (an older WiseCore, a folder lacking the file, or an
-- older file) loading stops, naming the file and why
NativeSharedFolder = nil
loaded, why = pcall(dofile, 'Elevator/Scripts/preview.lua')
check(loaded == false and why:find('ghost.lua', 1, true) and why:find('NativeSharedFolder', 1, true) and why:find('up to date', 1, true),
    'older WiseCore: preview.lua stops, naming the file and what is missing: ' .. tostring(why))
NativeSharedFolder = function() return dir end
loaded, why = pcall(dofile, 'Elevator/Scripts/preview.lua')
check(loaded == false and why:find('ghost.lua', 1, true), 'a folder without ghost.lua: preview.lua stops naming the file: ' .. tostring(why))
write(dir .. '/ghost.lua', 'return { new = function() end }')
loaded, why = pcall(dofile, 'Elevator/Scripts/preview.lua')
check(loaded == false and why:find('too old', 1, true), 'an older ghost.lua (no lookups): preview.lua stops and says it is too old: ' .. tostring(why))
-- the lookups without `carried` (the last WiseCore's ghost.lua): main.lua's scan asks for it every second, so loading stops here too
write(dir .. '/ghost.lua', 'return { new = function() end, handler = function() end, placeable = function() end }')
loaded, why = pcall(dofile, 'Elevator/Scripts/preview.lua')
check(loaded == false and why:find('too old', 1, true), 'a ghost.lua without carried: preview.lua stops and says it is too old: ' .. tostring(why))
NativeSharedFolder = function() return 'shared' end
check(type(dofile('Elevator/Scripts/preview.lua').install) == 'function', 'with WiseCore\'s ghost.lua: preview.lua loads')

-- main.lua: the window that asks for the tiles is WiseCore's (from 1.1.9); with an older one loading stops, naming the file
local realDofile = dofile
dofile = function(path) if path == 'shared/window.lua' then error('cannot open shared/window.lua') end return realDofile(path) end
FName = FName or function(s) return s end
loaded, why = pcall(realDofile, 'Elevator/Scripts/main.lua')
dofile = realDofile
check(loaded == false and why:find('window.lua', 1, true) and why:find('up to date', 1, true), 'a WiseCore without window.lua: main.lua stops, naming the file: ' .. tostring(why))

-- settings.lua: the upgrade is WiseCore's; without it nothing is written and the log says why
local settings = dofile('Elevator/Scripts/settings.lua')
local root = dir .. '/Elevator'
os.execute('mkdir -p "' .. root .. '"')
write(root .. '/mod.ini', '[Elevator]\nFloorGap=300\n')
write(root .. '/mod.ini.default', '[Elevator]\nFloorGap=300\nDoors=true\n')
NativeSharedFolder = nil
local logs = {}
settings.start(root, function(cm) return 1 end, function(t) logs[#logs + 1] = t end)
check(#logs == 1 and logs[1]:find('mod.ini is not updated', 1, true) and logs[1]:find('NativeSharedFolder', 1, true), 'settings without WiseCore\'s upgrade: one line says so')
check(readAll(root .. '/mod.ini') == '[Elevator]\nFloorGap=300\n', 'settings without WiseCore\'s upgrade: mod.ini is left alone')
NativeSharedFolder = function() return 'shared' end
logs = {}
settings.start(root, function(cm) return 1 end, function(t) logs[#logs + 1] = t end)
check(readAll(root .. '/mod.ini'):find('Doors=true', 1, true) ~= nil, 'with WiseCore\'s upgrade: the new setting is added')

os.execute('rm -rf "' .. dir .. '"')
print(string.format('wisecore_test: %d checks passed', passed))
