-- Offline checks for Scripts/settings.lua: lua5.4 Portals/tests/settings_test.lua (from the repository root).
local here = arg[0]:match('^(.*)/tests/') or 'Portals'
local S = dofile(here .. '/Scripts/settings.lua')
local passed, failed = 0, 0
local function check(name, cond) if cond then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name) end end

local d = S.parse(nil)
check('no file: the defaults', d.consolePower == 500 and d.fuelMultiplier == 1)
check('empty file: the defaults', S.parse('').fuelMultiplier == 1)
local v = S.parse('[Portals]\nConsolePower=250\nFuelMultiplier=1.5\n')
check('values', v.consolePower == 250 and v.fuelMultiplier == 1.5)
v = S.parse('[Portals]\nConsolePower=0\n')
check('zero power is a value', v.consolePower == 0)
v = S.parse('[Portals]\nConsolePower=5000\nFuelMultiplier=0.1\n')
check('kept in range: 5000 -> 1000, 0.1 -> 0.5', v.consolePower == 1000 and v.fuelMultiplier == 0.5)
v = S.parse('[Portals]\nConsolePower=-4\nFuelMultiplier=9\n')
check('kept in range: -4 -> 0, 9 -> 5', v.consolePower == 0 and v.fuelMultiplier == 5)
v = S.parse('[Portals]\nFuelMultiplier=2\nConsolePower=333.7\n')
check('the power is a whole number, the multiplier is not rounded', v.consolePower == 333 and v.fuelMultiplier == 2)
v = S.parse('[Portals]\nFuelMultiplier=1.25\n')
check('a multiplier typed by hand keeps its decimals', v.fuelMultiplier == 1.25)
v = S.parse('[Portals]\nFuelMultiplier=many\nConsolePower=\n')
check('not a number: the default', v.fuelMultiplier == 1 and v.consolePower == 500)
v = S.parse('[Other]\nFuelMultiplier=3\n[Portals]\n')
check('another section is not read', v.fuelMultiplier == 1)
v = S.parse('[Portals]\n; FuelMultiplier=3\n# FuelMultiplier=3\nFuelMultiplier = 2 \n')
check('comments skipped, spaces around = allowed', v.fuelMultiplier == 2)
v = S.parse('[Portals]\r\nFuelMultiplier=3\r\n')
check('Windows line ends', v.fuelMultiplier == 3)

-- the reader: a change is seen after REREAD_S, not before; a fresh read at once
local clock, text, reads = 1000, '[Portals]\nFuelMultiplier=1\n', 0
local r = S.new('x/mod.ini', function() return clock end, function() reads = reads + 1 return text end)
check('first read', r.fuelMultiplier() == 1 and reads == 1)
text, clock = '[Portals]\nFuelMultiplier=2\n', clock + 2
check('within the interval: the old value, no read', r.fuelMultiplier() == 1 and reads == 1)
clock = clock + S.REREAD_S
check('after the interval: the new value', r.fuelMultiplier() == 2 and reads == 2)
text = '[Portals]\nFuelMultiplier=3\n'
check('all(true) reads at once', r.all(true).fuelMultiplier == 3 and reads == 3)
clock = clock - 100
check('a clock that went back: read again', r.fuelMultiplier() == 3 and reads == 4)
local missing = S.new('x/mod.ini', function() return 5 end, function() return nil end)
check('a missing file: the defaults', missing.fuelMultiplier() == 1)

-- the shipped mod.ini is what the code expects: the keys, the types, the ranges and the defaults
local f = assert(io.open(here .. '/mod.ini'))
local ini = f:read('a')
f:close()
local shipped = S.parse(ini)
check('the shipped mod.ini gives the defaults', shipped.consolePower == 500 and shipped.fuelMultiplier == 1)
local function block(key) return ini:match('([^\n]*\n[^\n]*\n[^\n]*\n[^\n]*\n[^\n]*\n[^\n]*\n[^\n]*\n[^\n]*\n)' .. key .. '=') or '' end
for key, r in pairs({ ConsolePower = S.CONSOLE_POWER, FuelMultiplier = S.FUEL_MULTIPLIER }) do
    local b = block(key)
    check(key .. ': the file\'s @min, @max and @default are the code\'s',
        b:find('@min ' .. r.min .. '\n', 1, true) and b:find('@max ' .. r.max .. '\n', 1, true) and b:find('@default ' .. r.default .. '\n', 1, true))
end
check('the multiplier is a number setting with a step of 0.1', block('FuelMultiplier'):find('@type number\n', 1, true) and block('FuelMultiplier'):find('@step 0.1\n', 1, true))

print(string.format('Portals settings tests: %d checks passed%s', passed, failed > 0 and (', ' .. failed .. ' FAILED') or ''))
if failed > 0 then os.exit(1) end
