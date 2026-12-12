-- Offline test for tools/trail.lua (the DEBUG builds' call trail): lua5.4 tools/trail_test.lua (from the repository root).
-- A C function that is not part of the standard libraries stands in for a UE4SS call (coroutine.wrap makes one).
local passed, failed = 0, 0
local function check(cond, what) if cond then passed = passed + 1 else failed = failed + 1 print('FAIL: ' .. what) end end
local function slurp(path) local f = io.open(path, 'r') if not f then return nil end local t = f:read('a') f:close() return t end

local dir = os.tmpname()
os.remove(dir)
assert(os.execute('mkdir -p "' .. dir .. '"'))

-- a game function that takes callbacks (the trail wraps it), defined before the trail is loaded as in the mod
local order = {}
function LoopInGameThreadWithDelay(ms, fn) order[#order + 1] = ms return fn(ms) end

local trail = dofile('tools/trail.lua')({ dir = dir, limit = 12 })
check(debug.gethook() == trail.hook, 'the hook is set in the loading state')

local function newGameCall() return coroutine.wrap(function() while true do coroutine.yield() end end) end
local gameCall = newGameCall()
local line0
local function ordinary()
    line0 = debug.getinfo(1, 'l').currentline + 1
    gameCall()
end
ordinary()
local text = slurp(dir .. '/trail_a.txt')
check(text and text:find('trail started', 1, true), 'the first file starts with a header')
check(text:find('trail_test.lua:' .. line0 .. ' upvalue gameCall', 1, true), 'a game call is written with the file and line of its caller and its name')

local before = #text
local _ = string.format('%d', 1) .. tostring(2) .. ('x'):rep(2) -- standard library calls
local _ = select('#', 1, 2) math.floor(1.5)
check(#(slurp(dir .. '/trail_a.txt')) == before, 'standard library calls are not written')

-- a property read on an object whose __index is a game function
local object = setmetatable({}, { __index = gameCall })
local lineIndex = debug.getinfo(1, 'l').currentline + 1
local _ = object.m_Instigator
text = slurp(dir .. '/trail_a.txt')
check(text:find('trail_test.lua:' .. lineIndex .. ' metamethod index.m_Instigator', 1, true), 'a property read is written with the property name')

-- the first argument is written when it is text: after the object of a method call, and first in any other call
local methods = setmetatable({}, { __index = function() return gameCall end })
local lineMethod = debug.getinfo(1, 'l').currentline + 1
methods:FindRow('Totem_Placeable')
local lineGlobal = debug.getinfo(1, 'l').currentline + 1
gameCall('/Script/Engine.Default__KismetSystemLibrary')
gameCall(42, 'not first')
local lineQuote = debug.getinfo(1, 'l').currentline + 1
methods:FindRow('a "quoted"\nname' .. ('x'):rep(200))
text = slurp(dir .. '/trail_a.txt') .. (slurp(dir .. '/trail_b.txt') or '')
check(text:find('trail_test.lua:' .. lineMethod .. ' method FindRow("Totem_Placeable")', 1, true), 'a method call writes its text argument (not the object)')
check(text:find('trail_test.lua:' .. lineGlobal .. ' local gameCall("/Script/Engine.Default__KismetSystemLibrary")', 1, true), 'a plain call writes its first argument when it is text')
check(not text:find('not first', 1, true), 'only the first argument is written, and only text')
check(text:find('trail_test.lua:' .. lineQuote .. ' method FindRow("a \\"quoted\\"\\\nname', 1, true) and not text:find('xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx', 1, true), 'a long or odd text stays on its one line, cut at 80 characters')

-- a function handed to the game to call later is wrapped: same result, and a callback line
local result = LoopInGameThreadWithDelay(7, function(ms) return ms * 2 end)
check(result == 14 and order[1] == 7, 'a wrapped callback gets its arguments and returns its result')
text = slurp(dir .. '/trail_a.txt') or ''
local b = slurp(dir .. '/trail_b.txt') or ''
check((text .. b):find('callback trail_test.lua:', 1, true) and (text .. b):find('(from LoopInGameThreadWithDelay)', 1, true), 'the start of the callback is written, with the function that took it')

-- the two files take turns: limit 12 lines each
for _ = 1, 60 do gameCall() end
local a, b2 = slurp(dir .. '/trail_a.txt'), slurp(dir .. '/trail_b.txt')
local function count(t) local n = 0 for _ in (t or ''):gmatch('\n') do n = n + 1 end return n end
check(a and b2, 'both files exist after enough calls')
check(count(a) <= 14 and count(b2) <= 14, 'neither file grows past its limit (plus the clock lines)')
check(a:find('-- ', 1, true) and (a:find('UTC (file a)', 1, true)), 'a clock line says when each second started')
local newest = trail.which == 1 and a or b2
check(newest:find('local gameCall', 1, true), 'the file in use ends with the latest calls')

-- a second start keeps the first session's files as .prev
local keptA = slurp(dir .. '/trail_a.txt')
local keptB = slurp(dir .. '/trail_b.txt')
debug.sethook()
dofile('tools/trail.lua')({ dir = dir, limit = 12 })
check(slurp(dir .. '/trail_a.txt.prev') == keptA and slurp(dir .. '/trail_b.txt.prev') == keptB, 'a new start keeps the last session\'s two files as .prev')
check((slurp(dir .. '/trail_a.txt') or ''):find('trail started', 1, true), 'and starts a new first file')
debug.sethook()
os.execute('rm -rf "' .. dir .. '"')
print(string.format('trail tests: %d checks passed%s', passed, failed > 0 and (', ' .. failed .. ' FAILED') or ''))
if failed > 0 then os.exit(1) end
return passed
