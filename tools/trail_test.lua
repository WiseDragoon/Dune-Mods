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
local gameLoop = LoopInGameThreadWithDelay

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
-- SLOW CALLS with opts.calls: a second start with opts.slow times every call into the game and every callback, and writes no trail
debug.sethook()
LoopInGameThreadWithDelay = gameLoop
local dir2 = os.tmpname()
os.remove(dir2)
assert(os.execute('mkdir -p "' .. dir2 .. '"'))
local slow = dofile('tools/trail.lua')({ dir = dir2, slow = 5, trail = false, summary = 0, calls = true })
check(debug.gethook() == slow.hook, 'the timing hook is set in the loading state')
check(slurp(dir2 .. '/trail_a.txt') == nil and slurp(dir2 .. '/trail_b.txt') == nil, 'with trail = false no trail file is written')
check((slurp(dir2 .. '/slow.txt') or ''):find('slow-call log started', 1, true), 'slow.txt starts with a header')
local function busy(seconds) local t = os.clock() while os.clock() - t < seconds do end end
local function newBusyCall() return coroutine.wrap(function(s) while true do busy(s) s = coroutine.yield() end end) end
local busyCall = newBusyCall()
local function slowText() return slurp(dir2 .. '/slow.txt') or '' end
local function countSlow(t) local n = 0 for _ in t:gmatch('\nSLOW ') do n = n + 1 end return n end
local before2 = countSlow(slowText())
local lineBusy = debug.getinfo(1, 'l').currentline + 1
busyCall(0.02)
local t2 = slowText()
check(t2:find('SLOW %d%d%.%d ms call trail_test.lua:' .. lineBusy .. ' local busyCall'), 'a game call of 20 ms is written with its time, caller line and name')
check(t2:find('UTC, process', 1, true), 'a slow line says when it happened')
busyCall(0)
check(countSlow(slowText()) == before2 + 1, 'a fast game call is not written as slow')

-- a call that ends by an error never returns: later calls are still timed
local boom = coroutine.wrap(function() error('x') end)
check(not pcall(boom), 'the failing game call raises its error')
local before3 = countSlow(slowText())
busyCall(0.02)
check(countSlow(slowText()) == before3 + 1, 'a call after an error is still timed')

-- a callback handed to the game: timed from its start to its end, and the result passes through
local lineCallback = debug.getinfo(1, 'l').currentline + 1
local got = LoopInGameThreadWithDelay(1, function(ms) busy(0.02) return ms + 1, 'two' end)
check(got == 2, 'a timed callback returns its result')
t2 = slowText()
check(t2:find('SLOW %d%d%.%d ms callback trail_test.lua:' .. lineCallback .. ' %(from LoopInGameThreadWithDelay%)'), 'a slow callback is written with the line where its function starts')
check(t2:find('SUMMARY of the last', 1, true) and t2:find('callback trail_test.lua:' .. lineCallback .. ' (from LoopInGameThreadWithDelay): 1 x', 1, true), 'a summary names the sources that took the time')

-- the detail of a slow callback: the calls it made into the game by source line, the time of those calls, and the Lua functions that ran most instructions
local function hot(n) local x = 0 for i = 1, n do x = x + i end return x end
local lineMany = debug.getinfo(1, 'l').currentline + 2
local function manyCalls()
    for _ = 1, 40 do busyCall(0) end
    hot(300000)
    busy(0.02)
end
LoopInGameThreadWithDelay(1, manyCalls)
t2 = slowText()
local detailLine = t2:match('[^\n]*callback trail_test.lua:' .. debug.getinfo(manyCalls, 'S').linedefined .. '[^\n]*') or ''
check(detailLine:find('| 40 calls into the game', 1, true), 'a slow callback says how many calls into the game it made')
check(detailLine:find('40 x trail_test.lua:' .. lineMany .. ' busyCall', 1, true), 'and the source line they came from, with the count')
check(detailLine:find('most in: trail_test.lua:' .. debug.getinfo(hot, 'S').linedefined .. ' hot', 1, true), 'and the Lua function that ran most instructions')
-- the detail is not repeated within 5 s for the same callback (unless it took 100 ms or more)
LoopInGameThreadWithDelay(1, manyCalls)
local lines = {}
for l in slowText():gmatch('[^\n]*callback trail_test.lua:' .. debug.getinfo(manyCalls, 'S').linedefined .. '[^\n]*') do if l:find('^SLOW') then lines[#lines + 1] = l end end
check(#lines == 2 and lines[1]:find('calls into the game', 1, true) and not lines[2]:find('calls into the game', 1, true), 'the detail of the same callback is written once in 5 seconds')

-- LIGHT TIMING (the default of opts.slow): only a count hook, callbacks timed, and the searches for game objects timed by wrappers
debug.sethook()
LoopInGameThreadWithDelay = gameLoop
local function busySearch(class) busy(0.02) return { class } end
FindAllOf = busySearch
local dir3 = os.tmpname()
os.remove(dir3)
assert(os.execute('mkdir -p "' .. dir3 .. '"'))
local light = dofile('tools/trail.lua')({ dir = dir3, slow = 5, trail = false, summary = 0 })
local hookFn, hookMask, hookCount = debug.gethook()
check(hookFn == light.hook and hookMask == '' and hookCount == 1000, 'the light timing sets a count hook only: no call or return hook')
check(FindAllOf ~= busySearch, 'the search function is wrapped')
local function lightText() return slurp(dir3 .. '/slow.txt') or '' end
local lineSearch
local function searcher()
    lineSearch = debug.getinfo(1, 'l').currentline + 1
    local found = FindAllOf('BP_Test_C')
    hot(300000)
    return found
end
local lightGot = LoopInGameThreadWithDelay(1, searcher)
check(lightGot and lightGot[1] == 'BP_Test_C', 'a wrapped search returns what it found')
local lt = lightText()
check(lt:find('SLOW %d%d%.%d ms call trail_test.lua:' .. lineSearch .. ' global FindAllOf%("BP_Test_C"%)'), 'a slow search is written with the line of its caller and its class')
local callbackLine = lt:match('[^\n]*SLOW [%d.]+ ms callback trail_test.lua:' .. debug.getinfo(searcher, 'S').linedefined .. '[^\n]*') or ''
check(callbackLine:find('| 1 searches for game objects (', 1, true), 'the slow callback says how many searches it made')
check(callbackLine:find('most in: trail_test.lua:' .. debug.getinfo(hot, 'S').linedefined .. ' hot', 1, true), 'and which Lua function ran most of its instructions')
check(not callbackLine:find('calls into the game', 1, true), 'without opts.calls the calls into the game are not counted')
debug.sethook()
os.execute('rm -rf "' .. dir3 .. '"')
os.execute('rm -rf "' .. dir2 .. '"')

debug.sethook()
os.execute('rm -rf "' .. dir .. '"')
print(string.format('trail tests: %d checks passed%s', passed, failed > 0 and (', ' .. failed .. ' FAILED') or ''))
if failed > 0 then os.exit(1) end
return passed
