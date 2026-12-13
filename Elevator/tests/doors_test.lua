-- Tests for Scripts/doors.lua (the shaft's doors and hatches): which doors belong to a stop, doors.txt, and the work on a door (open at an
-- arrival, closed at a departure) against a fake game whose doors keep a state and a "close automatically" setting, and can refuse or
-- ignore presses. Pure Lua 5.4:
--   lua5.4 Elevator/tests/doors_test.lua       (from the repository root)
local here = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/[^/]+$') or '.'
local doors = dofile(here .. '/../Scripts/doors.lua')

local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end
local WIDE = 'BP_Atreides_DoorWide_C'

-- ---- which doors belong to a stop -----------------------------------------------------------------------------------------
-- two cars side by side along X: A (a 2x2: 1024 wide) at x 0..1024, B (a 1x1) at x 1536..2048, both y 0..1024
local function carRect(x0, x1) return { x0 = x0, x1 = x1, y0 = 0, y1 = 1024 } end
local carA, carB = carRect(0, 1024), carRect(1536, 2048)
local function beside(c, p)
    local dx = math.max(c.x0 - p.x, 0, p.x - c.x1)
    local dy = math.max(c.y0 - p.y, 0, p.y - c.y1)
    return math.sqrt(dx * dx + dy * dy)
end
local ctx = { cars = { carA, carB }, beside = beside, reach = 544 }
local function door(x, y, z, hatch) return { path = 'd' .. x .. '_' .. y .. '_' .. z, x = x, y = y, z = z, hatch = hatch or false, class = hatch and 'BP_Atreides_HatchDoor_C' or WIDE } end
local onEdge = door(0, 512, 1000)          -- on A's edge
local oneTile = door(2048 + 500, 512, 1000) -- 500 cm beside B's edge: within a tile and the slack
local tooFar = door(2048 + 600, 512, 1000)  -- 600 cm: not
local between = door(1280, 512, 1000)       -- 256 from A and 256 from B: a tie
local nearer = door(1100, 512, 1000)        -- 76 from A, 436 from B: A's
local otherFloor = door(0, 512, 1200)
local slightlyOff = door(0, 512, 1025)      -- 25 cm off the stop's height: the same floor
local hatchIn, hatchOut = door(500, 500, 1000, true), door(1100, 500, 1000, true)
local all = { onEdge, oneTile, tooFar, between, nearer, otherFloor, slightlyOff, hatchIn, hatchOut }
local function names(list) local t = {} for _, d in ipairs(list) do t[#t + 1] = d.path end table.sort(t) return table.concat(t, ' ') end
check(names(doors.pick(all, carA, 1000, ctx)) == names({ onEdge, nearer, slightlyOff, hatchIn }),
    'car A\'s stop: its edge door, the nearer door, one 25 cm off the height, the hatch inside it; not the tie, the far ones, the other floor, the hatch outside')
check(names(doors.pick(all, carB, 1000, ctx)) == names({ oneTile }), 'car B\'s stop: the door a tile beside it only')
check(#doors.pick(all, carA, 1200, ctx) == 1 and doors.pick(all, carA, 1200, ctx)[1] == otherFloor, 'another floor of the car: that floor\'s doors')
check(#doors.pick({}, carA, 1000, ctx) == 0, 'no doors, none')

-- ---- doors.txt -----------------------------------------------------------------------------------------------------------
local parsed = doors.parse(doors.format({ { x = 128043.3, y = 52983.1, z = 7735.9 }, { x = 1, y = 2, z = 3 } }))
check(#parsed == 2 and parsed[1].x == 128043 and parsed[1].z == 7736 and parsed[2].y == 2, 'doors.txt lines come back as positions (to the cm), comments skipped')
check(#doors.parse('# nothing\n\nnot numbers here\n') == 0 and #doors.parse(nil) == 0, 'junk and no file: no doors')

-- ---- the work, against a fake game ---------------------------------------------------------------------------------------
-- fake doors: { class, open (state), auto (the setting), refuses (a close press is refused), ignores (a press changes nothing), gone }
local function world()
    local W = { doors = {}, events = {}, stored = {}, storeOk = true, logs = {}, faulted = nil, at = {}, hopFlags = {} }
    W.add = function(path, class, x, y, z, open)
        W.doors[path] = { path = path, class = class or WIDE, open = open or false, auto = true, x = x, y = y, z = z }
        W.at[string.format('%.0f %.0f %.0f', x, y, z)] = path
        return W.doors[path]
    end
    local env = {}
    env.log = function(s) W.logs[#W.logs + 1] = s end
    env.check = function(path)
        local d = W.doors[path]
        if not d or d.gone then return nil end
        if W.noHelper then return false, 'no helper', true end
        if d.odd then return false, 'odd component' end
        return true
    end
    env.state = function(path)
        local d = W.doors[path]
        if not d or d.gone then return nil end
        if d.unreadable then return false, 'unreadable' end
        return { open = d.open, auto = d.auto }
    end
    env.press = function(path, kind)
        local d = W.doors[path]
        if not d or d.gone then return nil end
        W.events[#W.events + 1] = kind .. ' ' .. path
        if d.later and d.later > 0 then d.later = d.later - 1 return 'later', 'the player\'s character is not there' end
        if d.refuses and kind == 'Close' then return false, 'something in the doorway' end
        if not d.ignores then d.open = kind == 'Open' end
        return true
    end
    env.autoClose = function(path, value, hop)
        local d = W.doors[path]
        if not d or d.gone then return nil end
        W.events[#W.events + 1] = 'auto ' .. tostring(value) .. ' ' .. path
        W.hopFlags[#W.hopFlags + 1] = hop
        if W.autoFails then return false end
        if not W.autoIgnored and not (W.autoOutOf and W.autoOutOf(d)) then d.auto = value end
        return true, W.hopped and hop == true, W.hopNote
    end
    env.locate = function(x, y, z) return W.at[string.format('%.0f %.0f %.0f', x, y, z)] end
    env.store = function(list)
        if not W.storeOk then return false end
        W.stored = list
        return true
    end
    env.fault = function(why) W.faulted = why end
    W.D = doors.new(env)
    W.car = {} -- the token of the ride
    W.wish = function(paths, want, token)
        local list = {}
        for _, p in ipairs(paths) do local d = W.doors[p] list[#list + 1] = { path = p, x = d.x, y = d.y, z = d.z, class = d.class, hatch = d.class:find('Hatch') ~= nil } end
        W.D.wish(list, want, token or W.car)
    end
    W.run = function(steps) for _ = 1, steps do W.D.step() end end
    -- the tail: the first pass may hop, the rest only read and send again; like main.lua's, `passes` of them
    W.tail = function(passes)
        for i = 1, passes or 3 do W.D.settle(i == 1) end
    end
    return W
end
local function count(W, pattern) local n = 0 for _, e in ipairs(W.events) do if e:find(pattern) then n = n + 1 end end return n end
local function logged(W, text) for _, l in ipairs(W.logs) do if l:find(text, 1, true) then return true end end return false end
local function logCount(W, text) local n = 0 for _, l in ipairs(W.logs) do if l:find(text, 1, true) then n = n + 1 end end return n end

do -- an arrival: the ride only presses; the setting is left for the tail
    local W = world()
    local d = W.add('w1', WIDE, 100, 200, 7736)
    W.wish({ 'w1' }, 'open')
    W.D.step()
    check(W.events[1] == 'Open w1' and #W.events == 1 and d.open and d.auto, 'the ride presses the door open and sends no setting')
    check(#W.stored == 0, 'nothing is listed yet: its setting has not been touched')
    W.D.step()
    check(W.D.pending() == 0 and logged(W, 'is open') and W.D.settlePending() == 1, 'seen open: the press is done, the setting is still to send')
    W.run(3)
    check(count(W, 'Open') == 1, 'no more presses once it is open')
    W.D.release(W.car)
    check(W.D.settlePending() == 1, 'the end of the ride keeps the setting to send')
    W.D.settle(true)
    check(#W.stored == 1 and W.stored[1].x == 100 and W.events[2] == 'auto false w1' and W.hopFlags[1] == true, 'the tail lists the door first, then sends the setting, allowed to move the character')
    check(not d.auto and d.open, 'it is held open')
    W.D.settle(false)
    check(W.D.settlePending() == 0 and #W.stored == 1 and count(W, '^auto') == 1, 'seen off: done, still listed until its car leaves')
end

do -- a door open already (the player opened it): no press; the tail still switches its setting off
    local W = world()
    local d = W.add('w1', WIDE, 100, 200, 7736, true)
    W.wish({ 'w1' }, 'open')
    W.run(2)
    check(count(W, 'Open') == 0 and W.D.pending() == 0, 'open already: no press')
    W.D.release(W.car)
    W.tail(2)
    check(d.open and not d.auto and W.D.settlePending() == 0, 'its setting goes off in the tail')
end

do -- a door that was shut again before the tail (a player, a refused open): its setting is left as it is
    local W = world()
    local d = W.add('w1', WIDE, 100, 200, 7736)
    d.ignores = true
    W.wish({ 'w1' }, 'open')
    W.run(2)
    W.D.release(W.car)
    W.tail(2)
    check(#W.events == 2 and d.auto and #W.stored == 0 and W.D.settlePending() == 0, 'a door that is not open gets nothing: its setting stays on, nothing is listed')
end

do -- a departure: shut by a press in the ride, the setting back in the tail, then the file is emptied and the record is gone
    local W = world()
    local d = W.add('w1', WIDE, 100, 200, 7736)
    W.wish({ 'w1' }, 'open')
    W.run(2)
    W.D.release(W.car)
    W.tail(2)
    W.wish({ 'w1' }, 'closed')
    check(W.D.settlePending() == 1, 'a door whose setting the mod switched off gets it back after the ride')
    W.D.step()
    check(W.events[#W.events] == 'Close w1' and not d.open and not d.auto, 'the ride presses it shut and leaves the setting alone')
    W.D.step()
    check(W.D.pending() == 0 and logged(W, 'is closed'), 'seen shut: done')
    W.D.release(W.car)
    W.D.settle(true)
    check(d.auto and W.hopFlags[#W.hopFlags] == true, 'the tail sends the setting back, allowed to move the character')
    W.D.settle(false)
    check(#W.stored == 0 and next(W.D.records) == nil and W.D.settlePending() == 0, 'seen on: out of doors.txt, forgotten')
end

do -- a door the mod never touched is only closed: its setting is the player\'s
    local W = world()
    local d = W.add('w1', WIDE, 100, 200, 7736, true)
    d.auto = false
    W.wish({ 'w1' }, 'closed')
    W.run(2)
    W.D.release(W.car)
    W.tail(2)
    check(not d.open and d.auto == false and count(W, 'auto') == 0 and #W.stored == 0 and next(W.D.records) == nil, 'closed, its setting left as the player had it')
end

do -- a door whose setting the player turned off: never touched, at the arrival or at the departure
    local W = world()
    local d = W.add('w1', WIDE, 100, 200, 7736)
    d.auto = false
    W.wish({ 'w1' }, 'open')
    W.run(2)
    W.D.release(W.car)
    W.tail(2)
    check(d.open and count(W, 'auto') == 0 and #W.stored == 0 and W.D.settlePending() == 0, 'opened by a press only: its setting is the player\'s, nothing is listed')
    W.wish({ 'w1' }, 'closed')
    W.run(2)
    W.D.release(W.car)
    W.tail(2)
    check(not d.open and d.auto == false and count(W, 'auto') == 0, 'and shut at the departure with the setting still off')
end

do -- a door already shut at a departure: nothing is sent
    local W = world()
    W.add('w1', WIDE, 100, 200, 7736)
    W.wish({ 'w1' }, 'closed')
    W.run(2)
    W.D.release(W.car)
    W.tail(2)
    check(#W.events == 0 and W.D.pending() == 0 and next(W.D.records) == nil, 'shut already: nothing to do')
end

do -- a close the game refuses (a player in the doorway): pressed again on each pass of the ride, said once; nothing after the ride
    local W = world()
    local d = W.add('w1', WIDE, 100, 200, 7736, true)
    d.refuses = true
    W.wish({ 'w1' }, 'closed')
    W.run(5)
    check(count(W, 'Close') == 5 and d.open, 'refused: pressed on every pass')
    check(logCount(W, 'refused') == 1, 'one line about it')
    local sent = #W.events
    W.D.release(W.car)
    W.run(3)
    W.tail(3)
    check(W.D.pending() == 0 and #W.events == sent, 'the ride ends: nothing is asked of a parked car, however often it is stepped')
end

do -- a press the game ignores is pressed again on the next pass
    local W = world()
    local d = W.add('w1', WIDE, 100, 200, 7736)
    d.ignores = true
    W.wish({ 'w1' }, 'open')
    W.run(3)
    check(count(W, 'Open') == 3 and not d.open, 'ignored: pressed again each pass')
    d.ignores = false
    W.run(2)
    check(d.open and W.D.pending() == 0, 'then it opens, and it is done')
end

do -- the game could not be asked (no character...): said once, asked again the next pass
    local W = world()
    local d = W.add('w1', WIDE, 100, 200, 7736)
    d.later = 2
    W.wish({ 'w1' }, 'open')
    W.run(5)
    check(d.open and count(W, 'Open') == 3, 'asked again until it could be')
    check(logCount(W, 'could not be asked') == 1, 'one line about it')
end

do -- a door that is gone
    local W = world()
    local d = W.add('w1', WIDE, 100, 200, 7736)
    W.wish({ 'w1' }, 'open')
    W.run(2)
    W.D.release(W.car)
    W.D.settle(true)
    check(#W.stored == 1, 'it was listed')
    d.gone = true
    W.tail(2)
    W.run(2)
    check(W.D.pending() == 0 and W.D.settlePending() == 0 and next(W.D.records) == nil and #W.stored == 0, 'the player took the door down: forgotten, and out of doors.txt')
end

do -- the file cannot be written: the setting is not touched, the door is left to the game
    local W = world()
    local d = W.add('w1', WIDE, 100, 200, 7736)
    W.wish({ 'w1' }, 'open')
    W.run(2)
    W.D.release(W.car)
    W.storeOk = false
    W.tail(3)
    check(count(W, 'auto') == 0 and d.auto and W.D.settlePending() == 0, 'nothing is sent for a door that cannot be listed')
end

do -- the setting cannot be sent at all: tried on every pass of the tail, then one line, and the door stays listed
    local W = world()
    local d = W.add('w1', WIDE, 100, 200, 7736)
    W.autoFails = true
    W.wish({ 'w1' }, 'open')
    W.run(2)
    W.D.release(W.car)
    W.tail(6)
    check(count(W, '^auto false') == 6 and W.D.settlePending() == 1, 'asked on every pass')
    W.D.giveUp()
    check(W.D.settlePending() == 0 and logCount(W, 'did not change') == 1 and #W.stored == 1, 'the tail ends with one line, the door stays listed')
    W.autoFails = false
    W.wish({ 'w1' }, 'closed')
    W.run(2)
    W.D.release(W.car)
    W.tail(2)
    check(d.auto and #W.stored == 0, 'the next departure sets it right')
end

do -- faults: no helper switches the feature off; an odd door or an unreadable state is skipped
    local W = world()
    W.add('w1', WIDE, 100, 200, 7736)
    W.noHelper = true
    W.wish({ 'w1' }, 'open')
    W.D.step()
    check(W.faulted == 'no helper' and #W.events == 0, 'no helper: the caller is told, nothing is sent')
    local W2 = world()
    W2.add('g1', 'BP_Player_PB_Atre_GarageDoor_C', 100, 200, 7736).odd = true
    W2.add('g2', 'BP_Player_PB_Atre_GarageDoor_C', 300, 200, 7736).unreadable = true
    W2.add('w1', WIDE, 500, 200, 7736)
    W2.wish({ 'g1', 'g2', 'w1' }, 'open')
    W2.run(3)
    W2.D.release(W2.car)
    W2.tail(3)
    check(W2.faulted == nil and W2.doors.w1.open and not W2.doors.w1.auto and count(W2, 'g1') == 0 and count(W2, 'g2') == 0, 'an odd door and an unreadable one are left alone, the rest keep working')
    check(logged(W2, 'cannot be worked') and logged(W2, 'is left alone'), 'and the log says why')
end

do -- doors.txt at the start: nothing is wished, nothing is touched; the next departure sets them right
    local W = world()
    local d = W.add('w1', WIDE, 100, 200, 7736, true)
    d.auto = false
    W.D.load(doors.format({ { x = 100, y = 200, z = 7736 } }))
    check(W.D.pending() == 0 and W.D.settlePending() == 0, 'listed doors are not wished')
    W.run(5)
    W.tail(3)
    check(#W.events == 0 and d.open and not d.auto, 'a parked car: no door is touched')
    W.wish({ 'w1' }, 'closed')
    W.run(2)
    W.D.release(W.car)
    W.tail(3)
    check(d.auto and not d.open and #W.stored == 0, 'the departure shuts it and gives the setting back')
end

do -- a new world forgets its wishes and settings but not the doors that are off
    local W = world()
    W.add('w1', WIDE, 100, 200, 7736)
    W.add('w2', WIDE, 500, 200, 7736)
    W.wish({ 'w1' }, 'open'); W.run(2); W.D.release(W.car); W.D.settle(true)
    W.wish({ 'w2' }, 'open')
    W.D.reset()
    check(W.D.records['500 200 7736'] == nil, 'a door that was only wished is forgotten')
    check(W.D.records['100 200 7736'].off and W.D.records['100 200 7736'].want == nil and W.D.settlePending() == 0, 'a door that is off stays listed, nothing wished')
end

do -- the hop is allowed in the first pass of a tail only; its lines are written once
    local W = world()
    W.add('w1', WIDE, 100, 200, 7736)
    W.hopped, W.hopNote = true, 'its movement mode went from 1 to 3'
    W.autoIgnored = true
    W.wish({ 'w1' }, 'open')
    W.run(2)
    W.D.release(W.car)
    W.tail(4)
    check(W.hopFlags[1] == true and W.hopFlags[2] == false and W.hopFlags[3] == false and W.hopFlags[4] == false, 'only the first send may move the character')
    check(logCount(W, 'moved next to the door and back') == 1 and logCount(W, 'after that its movement mode went from 1 to 3') == 1, 'the hop and its note are logged once')
end

do -- the audit: a door the car opened, whose setting is off, shut again by someone: one line, nothing touched
    local W = world()
    local d = W.add('w1', WIDE, 100, 200, 7736)
    W.wish({ 'w1' }, 'open')
    W.run(2)
    W.D.release(W.car)
    W.tail(2)
    W.D.audit()
    check(not logged(W, 'is shut again'), 'an open door: nothing to say')
    d.open = false
    local sent = #W.events
    W.D.audit()
    W.D.audit()
    check(logCount(W, 'is shut again after the car stopped') == 1 and #W.events == sent, 'a shut door with its setting off: one line, and nothing is sent')
    W.wish({ 'w1' }, 'closed')
    W.run(2)
    W.D.release(W.car)
    W.D.audit()
    check(logCount(W, 'is shut again') == 1, 'a door the car shut itself is not reported')
end

do -- settle(hop, token): only that car's doors
    local W = world()
    W.add('a', WIDE, 100, 200, 7736)
    W.add('b', WIDE, 500, 200, 7736)
    local carB = {}
    W.wish({ 'a' }, 'open'); W.wish({ 'b' }, 'open', carB)
    W.run(2)
    W.D.settle(false, carB)
    check(W.doors.b.auto == false and W.doors.a.auto == true and W.hopFlags[1] == false, 'only the doors of the car named are settled, with the hop flag given')
    W.D.settle(false)
    check(W.doors.a.auto == false, 'without a car: every door')
end

do -- the feature is switched off: every door whose setting the mod switched off gets it back
    local W = world()
    local d1 = W.add('w1', WIDE, 100, 200, 7736)
    local d2 = W.add('w2', WIDE, 500, 200, 7736)
    W.wish({ 'w1', 'w2' }, 'open')
    W.run(2)
    W.D.release(W.car)
    W.tail(2)
    W.D.reset() -- (paths forgotten, as after a world change: doors are found by position)
    W.D.letGo(true)
    check(d1.auto and d2.auto and d1.open and d2.open, 'the settings are back, the doors left as they are')
    check(#W.stored == 0 and next(W.D.records) == nil, 'and nothing is listed')
end

do -- the feature is switched off while a door is out of the setting's reach: the door stays listed
    local W = world()
    local near = W.add('near', WIDE, 100, 200, 7736)
    local far = W.add('far', WIDE, 500, 200, 7736)
    far.out = true
    W.wish({ 'near', 'far' }, 'open')
    W.run(2)
    W.D.release(W.car)
    W.tail(2)
    check(not near.auto and not far.auto, 'both settings are off')
    W.D.reset()
    W.autoOutOf = function(d) return d.out end -- from now the game answers "sent" for the far door and keeps its setting
    W.D.letGo(true)
    check(near.auto and not far.auto, 'the near door gets its setting back, the far one does not')
    check(#W.stored == 1 and W.stored[1].x == 500 and W.D.records['500 200 7736'] ~= nil, 'the far door stays listed')
    check(logged(W, 'still off'), 'and one line says why')
    W.D.letGo(true)
    check(logCount(W, 'still off') == 1, 'asked again (the feature switched off again), said once')
    far.out = false
    W.D.letGo(true)
    check(far.auto and #W.stored == 0 and next(W.D.records) == nil, 'once it is reachable it gets the setting back and is forgotten')
end

do -- two cars: a release only ends its own wishes
    local W = world()
    W.add('a', WIDE, 100, 200, 7736)
    W.add('b', WIDE, 500, 200, 7736)
    local carB = {}
    W.wish({ 'a' }, 'open')
    W.wish({ 'b' }, 'open', carB)
    W.D.release(W.car)
    check(W.D.pending() == 1, 'the other car\'s wish stays')
    W.run(3)
    check(W.doors.b.open and not W.doors.a.open, 'and is worked')
end

print(string.format('doors_test: %d checks passed', passed))
