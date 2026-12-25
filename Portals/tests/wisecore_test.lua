-- Portals reads its shared Lua files (building_grid, window, native, settings_upgrade, mod_settings_link, prompt_title) from WiseCore's Scripts/shared, found by
-- NativeSharedFolder. With an older WiseCore (no such function) or a folder without them, the mod says so and stops instead of failing half way.
-- Run from the repository root: lua5.4 Portals/tests/wisecore_test.lua
local passed, failed = 0, 0
local function check(cond, what) if cond then passed = passed + 1 else failed = failed + 1 print('FAIL: ' .. what) end end

local printed = {}
local realPrint = print
print = function(text) printed[#printed + 1] = tostring(text) end
local function said(pattern) for _, l in ipairs(printed) do if l:find(pattern, 1, true) then return true end end return false end

-- an older WiseCore: no NativeSharedFolder at all
NativeSharedFolder = nil
local ok, err = pcall(dofile, 'Portals/Scripts/main.lua')
check(ok, 'an older WiseCore: main.lua ends without an error (' .. tostring(err) .. ')')
check(said('[Portals] not started') and said('NativeSharedFolder'), 'an older WiseCore: the log says the mod did not start, and names what is missing')

-- a WiseCore whose folder lacks the files
printed = {}
NativeSharedFolder = function() return 'nowhere' end
ok, err = pcall(dofile, 'Portals/Scripts/main.lua')
check(ok and said('[Portals] not started') and said('building_grid.lua'), 'a folder without the files: the log names the file')

-- WiseCore 1.1.2 to 1.1.8: the folder is there, without window.lua
printed = {}
local realDofile = dofile
NativeSharedFolder = function() return 'shared' end
dofile = function(path) if path == 'shared/window.lua' then error('cannot open shared/window.lua') end return realDofile(path) end
ok, err = pcall(realDofile, 'Portals/Scripts/main.lua')
check(ok and said('[Portals] not started') and said('window.lua') and said('up to date'), 'a WiseCore without the window: the log names it')
dofile = realDofile

-- the fuel's hands: the reason says WiseCore's native.lua did not load
NativeSharedFolder = nil
local stock = dofile('Portals/Scripts/stock.lua')
local ready, why = stock.init()
check(ready == false and why and why:find('native.lua', 1, true) and why:find('update WiseCore', 1, true), 'stock: without the folder the reason names native.lua and WiseCore')

print = realPrint
print(string.format('Portals wisecore tests: %d checks passed%s', passed, failed > 0 and (', ' .. failed .. ' FAILED') or ''))
os.exit(failed == 0 and 0 or 1)
