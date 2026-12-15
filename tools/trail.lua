-- DEBUG builds only (never in a release zip): a trail of every call a mod makes into the game, written and flushed line by line, so that after a
-- crash the last line names the call that was running. Why (2026-12-12): the game died four times in a day inside UE4SS.dll, in the code that runs a Lua
-- method call on a game object (process_lua_function) with a bad object or table; the crash log has no Lua line, so the call has to be found by logging them.
-- One copy for every mod: tools/build_debug.sh <Id> puts it in the zip as Scripts/trail.lua, and the mod's main.lua loads it when it is there.
--
-- How: a debug "call" hook sees every function the mod enters. A call into UE4SS (a C function that is not part of the standard Lua libraries: a method of a
-- game object, a property read or write (the metamethods index and newindex, with the property's name), FindAllOf, StaticFindObject...) is written as
--     <process seconds> <file>:<line of the caller> <method|field|global|metamethod|...> <name>[.<property>][("first text argument")]
-- BEFORE it runs. UE4SS runs the mod's callbacks in several Lua states, and a hook belongs to one state, so every function the mod hands to RegisterHook,
-- LoopInGameThreadWithDelay, ExecuteInGameThread... is wrapped: the first time it runs in a state, the hook is set there, and a "callback" line says which
-- function started. Two files (trail_a.txt, trail_b.txt in the mod folder) take turns: when one holds LIMIT lines the other is emptied and used; a line with the
-- wall clock (UTC, as in UE4SS.log) is written whenever the second changes. The first argument of a call is written when it is text (the row name of a
-- FindRow, the class of a FindAllOf, the path of a StaticFindObject), read from the stack without calling anything on any game object. At the next start the two files become trail_a.txt.prev and trail_b.txt.prev. Nothing in the game is changed or read by this file.
--
-- SLOW CALLS (opts.slow, a stutter hunt, 2026-12-13: a player's game hitches once a second and the logs cannot say which part of a mod it is): each callback the mod
-- handed to the game is timed in wall-clock time (os.clock is wall time under the game's C runtime), and so is every search for game objects (FindAllOf,
-- FindFirstOf, FindObject, StaticFindObject, LoadAsset...; they are wrapped, which costs next to nothing). The first version also hooked every call and return of
-- the mod (opts.calls = true does that still): it made a round of 110 ms last 1.1 s, so the hitch hunted was the profiler's own (2026-12-14). A callback or a search
-- that takes opts.slow milliseconds or more is written to slow.txt in the mod folder, with the caller's file and line, the name and the first text argument, and
-- the UTC time; the ones of 10 ms or more also go to UE4SS.log. Every opts.summary seconds (30) a SUMMARY line
-- gives the sources that took most time in that window (every callback, and every call of 0.5 ms or more), slow or not, so the usual cost of each loop is visible
-- next to its hitches. A callback of opts.detail ms (15) or more says what it did, because the clock only has a millisecond to give: how many searches it made
-- and how long they took in all, and how many Lua instructions it ran with the functions that ran most of them (a count hook samples every 1000 instructions, at
-- no cost to speak of). With opts.calls = true it also counts the calls into the game by source line. That detail is written at most once every 5 s for the
-- same callback, unless it took 100 ms or more. slow.txt is appended to, and stops growing at 8 MB. With opts.trail = false the call trail
-- is not written (the trail flushes every call to disk, which would itself be a stutter).
--
-- Usage: dofile('trail.lua')({ dir = <mod folder>, limit = <lines per file, optional>, trail = <false for no trail>, slow = <ms, optional>, summary = <s, optional>,
--                              detail = <ms, optional>, calls = <true to hook every call: slow, and it distorts what it measures> })
-- before the mod registers anything. Returns the trail table (for tests).
return function(opts)
    local dir = assert(opts.dir, 'trail: no folder')
    local LIMIT = opts.limit or 3000
    local TRAIL = opts.trail ~= false
    local SLOW = opts.slow
    local SUMMARY_S = opts.summary or 30
    local DETAIL_MS = opts.detail or 15
    local CALLS = opts.calls == true
    local T = { lines = 0, which = 0, files = { dir .. '/trail_a.txt', dir .. '/trail_b.txt' } }

    -- what is not a game call: the standard libraries and the base functions (functions are compared by identity, so string methods are covered too)
    local skip = {}
    for _, lib in ipairs({ string, table, math, os, io, coroutine, utf8, debug, package }) do
        if lib then for _, f in pairs(lib) do if type(f) == 'function' then skip[f] = true end end end
    end
    for _, name in ipairs({ 'assert', 'collectgarbage', 'dofile', 'error', 'getmetatable', 'ipairs', 'load', 'loadfile', 'next', 'pairs', 'pcall', 'print', 'rawequal',
        'rawget', 'rawlen', 'rawset', 'require', 'select', 'setmetatable', 'tonumber', 'tostring', 'type', 'xpcall', 'unpack' }) do
        if type(_G[name]) == 'function' then skip[_G[name]] = true end
    end
    local fileMeta = getmetatable(io.stdout)
    if type(fileMeta) == 'table' and type(fileMeta.__index) == 'table' then
        for _, f in pairs(fileMeta.__index) do if type(f) == 'function' then skip[f] = true end end
    end

    local clock, time, date, format = os.clock, os.time, os.date, string.format
    local out
    local lastSecond = 0
    local function open()
        if out then out:close() end
        T.which = T.which % 2 + 1
        out = assert(io.open(T.files[T.which], 'w'))
        T.lines = 0
        lastSecond = 0
    end
    local function write(text)
        if T.lines >= LIMIT then open() end
        local now = time()
        if now ~= lastSecond then
            lastSecond = now
            out:write('-- ', date('!%H:%M:%S', now), ' UTC (file ', T.which == 1 and 'a' or 'b', ')\n')
            T.lines = T.lines + 1
        end
        out:write(text, '\n')
        out:flush()
        T.lines = T.lines + 1
    end
    T.write = write
    if TRAIL then
        -- the files of the session before (the one that crashed, when the game is started again) are kept as .prev for one more start
        for _, path in ipairs(T.files) do
            local old = io.open(path, 'r')
            if old then
                old:close()
                os.remove(path .. '.prev')
                os.rename(path, path .. '.prev')
            end
        end
        open()
        write('== trail started; every call into the game from this mod is written before it runs')
    end

    local getinfo, getlocal = debug.getinfo, debug.getlocal
    local shorts = {}
    local function short(src)
        local s = shorts[src]
        if not s then s = (src or '?'):match('[^/\\]+$') or src or '?' shorts[src] = s end
        return s
    end
    local function describe(file, line, kind, name, property, text)
        return format('%s:%d %s %s%s%s', file, line, kind, name, property and ('.' .. property) or '', text or '')
    end

    -- ---- the slow-call log -------------------------------------------------------------------------------------------------------------------------------
    local FLOOR_MS = 0.5       -- a call faster than this is not even counted in the summary
    local PRINT_MS = 10        -- ... and one this slow or slower is also printed (UE4SS.log)
    local CAP_BYTES = 8 * 1024 * 1024
    local slowFile, slowBytes, windowStart, agg = nil, 0, clock(), {}
    local function emit(text, toLog)
        if slowFile then
            if slowBytes < CAP_BYTES then
                slowFile:write(text, '\n')
                slowFile:flush()
                slowBytes = slowBytes + #text + 1
            elseif slowBytes < CAP_BYTES + 1 then
                slowBytes = CAP_BYTES + 1
                slowFile:write('-- slow.txt is full (8 MB): nothing more is written\n')
                slowFile:flush()
            end
        end
        if toLog then print('[SLOW] ' .. text .. '\n') end
    end
    local function stamp() return format('[%s UTC, process %.1f s]', date('!%H:%M:%S', time()), clock()) end
    local function note(key, ms)
        local a = agg[key]
        if not a then a = { n = 0, total = 0, max = 0 } agg[key] = a end
        a.n = a.n + 1
        a.total = a.total + ms
        if ms > a.max then a.max = ms end
    end
    local function summarize()
        local now = clock()
        if now - windowStart < SUMMARY_S then return end
        local list = {}
        for key, a in pairs(agg) do list[#list + 1] = { key = key, a = a } end
        table.sort(list, function(x, y) return x.a.total > y.a.total end)
        local parts = {}
        for i = 1, math.min(#list, 8) do
            local e = list[i]
            parts[#parts + 1] = format('%s: %d x, %.1f ms in all, worst %.1f ms', e.key, e.a.n, e.a.total, e.a.max)
        end
        emit(format('SUMMARY of the last %.0f s %s: %s', now - windowStart, stamp(), #parts > 0 and table.concat(parts, ' | ') or 'nothing took 0.5 ms'), true)
        agg, windowStart = {}, now
    end
    local function slowLine(ms, kind, description)
        emit(format('SLOW %.1f ms %s %s %s', ms, kind, description, stamp()), ms >= PRINT_MS)
    end
    if SLOW then
        slowFile = io.open(dir .. '/slow.txt', 'a')
        emit(format('== slow-call log started %s: callbacks and searches for game objects of %s ms or more are written; a SUMMARY every %s s', stamp(), tostring(SLOW), tostring(SUMMARY_S)), true)
    end

    -- the calls into the game that are running now (a stack, in parallel arrays: no table is made per call)
    local sn, sfunc, sstart, sfile, sline, skind, sname, sprop, stext = 0, {}, {}, {}, {}, {}, {}, {}, {}

    -- what the callback that is running does: its run number, the calls it made per source line, and its Lua instructions per function
    local COUNT = 1000                    -- a count hook fires every COUNT Lua instructions
    local inCallback, runId, runCalls, runCallMs, runSamples = false, 0, 0, 0, 0
    local runLookups, runLookupMs = 0, 0
    local sites, luaFns, labels = {}, {}, {}     -- sites[file][line][label] = { n, run }; luaFns[file][linedefined] = { n, run, name }
    local function labelOf(name, property)
        if not property then return name end
        local byProperty = labels[name]
        if not byProperty then byProperty = {} labels[name] = byProperty end
        local label = byProperty[property]
        if not label then label = name .. '.' .. property byProperty[property] = label end
        return label
    end
    local function detail()
        local list = {}
        for file, lines in pairs(sites) do
            for line, byLabel in pairs(lines) do
                for label, e in pairs(byLabel) do
                    if e.run == runId then list[#list + 1] = { n = e.n, text = format('%d x %s:%d %s', e.n, file, line, label) } end
                end
            end
        end
        table.sort(list, function(a, b) return a.n > b.n end)
        local top = {}
        for i = 1, math.min(#list, 5) do top[i] = list[i].text end
        local fns = {}
        for file, byLine in pairs(luaFns) do
            for line, e in pairs(byLine) do
                if e.run == runId then fns[#fns + 1] = { n = e.n, text = format('%s:%d %s (%d%%)', file, line, e.name, math.floor(e.n * 100 / runSamples + 0.5)) } end
            end
        end
        table.sort(fns, function(a, b) return a.n > b.n end)
        local hot = {}
        for i = 1, math.min(#fns, 4) do hot[i] = fns[i].text end
        local calls = ''
        if CALLS then
            calls = format(' | %d calls into the game (%.0f ms of them in calls of 0.5 ms or more); most from: %s', runCalls, runCallMs, #top > 0 and table.concat(top, ', ') or 'none')
        end
        return format('%s | %d searches for game objects (%.0f ms in all) | about %d Lua instructions, most in: %s', calls, runLookups, runLookupMs, runSamples * COUNT,
            #hot > 0 and table.concat(hot, ', ') or 'none')
    end

    local function hook(event)
        if event == 'count' then
            if inCallback then
                local info = getinfo(2, 'Sn')
                local file = short(info.short_src)
                local byLine = luaFns[file]
                if not byLine then byLine = {} luaFns[file] = byLine end
                local e = byLine[info.linedefined]
                if not e then e = { n = 0, run = 0, name = info.name or '?' } byLine[info.linedefined] = e end
                if e.run ~= runId then e.run, e.n = runId, 0 end
                e.n = e.n + 1
                runSamples = runSamples + 1
            end
            return
        end
        if event == 'return' then
            if sn == 0 then return end
            local f = getinfo(2, 'f').func
            local i = sn
            -- a call that ended by an error never returns: the entries above the one that does are dropped
            while i > 0 and i > sn - 3 and sfunc[i] ~= f do i = i - 1 end
            if i == 0 or sfunc[i] ~= f then return end
            local ms = (clock() - sstart[i]) * 1000
            sn = i - 1
            if ms >= FLOOR_MS then
                if inCallback then runCallMs = runCallMs + ms end
                local description = describe(sfile[i], sline[i], skind[i], sname[i], sprop[i], stext[i])
                note('call ' .. description, ms)
                if ms >= SLOW then slowLine(ms, 'call', description) end
            end
            return
        end
        local callee = getinfo(2, 'fSn')
        -- the iterators of ipairs and string.gmatch are C closures that are not in any library table: the loop's own call is skipped
        if not callee or callee.what ~= 'C' or skip[callee.func] or callee.namewhat == 'for iterator' then return end
        local caller = getinfo(3, 'Sl')
        local property
        if callee.namewhat == 'metamethod' then
            local _, key = getlocal(2, 2)
            if type(key) == 'string' then property = key end
        end
        local text
        if not property then
            -- the first argument is stack slot 1, or slot 2 after the object of a method call; only a string is written (nothing is called on the others)
            local _, value = getlocal(2, callee.namewhat == 'method' and 2 or 1)
            if type(value) == 'string' then text = format('(%q)', value:sub(1, 80)) end
        end
        local file = caller and short(caller.short_src) or '?'
        local line = caller and caller.currentline or 0
        local kind = callee.namewhat ~= '' and callee.namewhat or 'call'
        local name = callee.name or '?'
        if TRAIL then write(format('%.3f %s', clock(), describe(file, line, kind, name, property, text))) end
        if inCallback then
            local byLine = sites[file]
            if not byLine then byLine = {} sites[file] = byLine end
            local byLabel = byLine[line]
            if not byLabel then byLabel = {} byLine[line] = byLabel end
            local label = labelOf(name, property)
            local e = byLabel[label]
            if not e then e = { n = 0, run = 0 } byLabel[label] = e end
            if e.run ~= runId then e.run, e.n = runId, 0 end
            e.n = e.n + 1
            runCalls = runCalls + 1
        end
        if SLOW then
            if sn >= 64 then sn = 0 end
            sn = sn + 1
            sfunc[sn], sfile[sn], sline[sn], skind[sn], sname[sn], sprop[sn], stext[sn] = callee.func, file, line, kind, name, property, text
            sstart[sn] = clock()
        end
    end
    T.hook = hook
    -- the call and return hook only for the trail or opts.calls; the timing alone needs just the count hook
    local mask = (CALLS and SLOW) and 'cr' or (SLOW and '' or 'c')
    local function install() if not debug.gethook() then debug.sethook(hook, mask, SLOW and COUNT or 0) end end
    T.install = install
    install()

    -- a callback handed to the game: the time it ran, from its start to its end, is one callback entry
    local lastDetail = {}
    local function finished(description, started, ...)
        local now = clock()
        local ms = (now - started) * 1000
        inCallback = false
        note('callback ' .. description, ms)
        if ms >= SLOW then
            local extra = ''
            if ms >= DETAIL_MS and (ms >= 100 or now - (lastDetail[description] or -1e9) >= 5) then
                lastDetail[description] = now
                extra = detail()
            end
            slowLine(ms, 'callback', description .. extra)
        end
        summarize()
        return ...
    end

    -- every function the mod hands to the game to call later is wrapped: the hook is set in whichever state runs it, and the start is written
    local function wrapGlobal(name)
        local original = rawget(_G, name)
        if type(original) ~= 'function' then return end
        _G[name] = function(...)
            local n = select('#', ...)
            local args = { ... }
            for i = 1, n do
                local f = args[i]
                if type(f) == 'function' then
                    local info = getinfo(f, 'S')
                    local where = format('%s:%d', short(info.short_src), info.linedefined)
                    local description = format('%s (from %s)', where, name)
                    args[i] = function(...)
                        install()
                        if TRAIL then write(format('%.3f callback %s (from %s)', clock(), where, name)) end
                        if not SLOW then return f(...) end
                        runId, runCalls, runCallMs, runSamples, runLookups, runLookupMs, inCallback = runId + 1, 0, 0, 0, 0, 0, true
                        return finished(description, clock(), f(...))
                    end
                end
            end
            return original(table.unpack(args, 1, n))
        end
    end
    for _, name in ipairs({ 'RegisterHook', 'RegisterLoadMapPreHook', 'RegisterLoadMapPostHook', 'LoopInGameThreadWithDelay', 'LoopInGameThread', 'LoopAsync',
        'ExecuteInGameThread', 'ExecuteWithDelay', 'ExecuteInGameThreadWithDelay', 'ExecuteAsync', 'NotifyOnNewObject', 'RegisterKeyBind', 'RegisterKeyBindAsync',
        'RegisterConsoleCommandHandler', 'RegisterConsoleCommandGlobalHandler', 'RegisterInitGameStatePreHook', 'RegisterInitGameStatePostHook',
        'RegisterBeginPlayPreHook', 'RegisterBeginPlayPostHook', 'RegisterProcessConsoleExecPreHook', 'RegisterProcessConsoleExecPostHook', 'RegisterCustomEvent' }) do
        wrapGlobal(name)
    end


    -- the searches for game objects, timed by a wrapper (no hook): one of 0.5 ms or more is counted in the summary, one of opts.slow ms or more is written
    if SLOW and not CALLS then
        local function searched(name, first, started, ...)
            local ms = (clock() - started) * 1000
            if inCallback then
                runLookups = runLookups + 1
                runLookupMs = runLookupMs + ms
            end
            if ms >= FLOOR_MS then
                local where = '?'
                for level = 2, 4 do
                    local info = getinfo(level, 'Sl')
                    if info and short(info.short_src) ~= 'trail.lua' then where = format('%s:%d', short(info.short_src), info.currentline) break end
                end
                local description = format('%s global %s%s', where, name, type(first) == 'string' and format('(%q)', first:sub(1, 80)) or '')
                note('call ' .. description, ms)
                if ms >= SLOW then slowLine(ms, 'call', description) end
            end
            return ...
        end
        for _, name in ipairs({ 'FindAllOf', 'FindFirstOf', 'FindObject', 'FindObjects', 'StaticFindObject', 'LoadAsset', 'LoadExport' }) do
            local original = rawget(_G, name)
            if type(original) == 'function' then
                _G[name] = function(...)
                    local first = ...
                    return searched(name, first, clock(), original(...))
                end
            end
        end
    end
    return T
end
