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
-- Usage: dofile('trail.lua')({ dir = <mod folder>, limit = <lines per file, optional> }) before the mod registers anything. Returns the trail table (for tests).
return function(opts)
    local dir = assert(opts.dir, 'trail: no folder')
    local LIMIT = opts.limit or 3000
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

    -- the files of the session before (the one that crashed, when the game is started again) are kept as .prev for one more start
    for _, path in ipairs(T.files) do
        local old = io.open(path, 'r')
        if old then
            old:close()
            os.remove(path .. '.prev')
            os.rename(path, path .. '.prev')
        end
    end

    local out
    local lastSecond = 0
    local clock, time, date, format = os.clock, os.time, os.date, string.format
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
    open()
    write('== trail started; every call into the game from this mod is written before it runs')

    local getinfo, getlocal = debug.getinfo, debug.getlocal
    local function short(src) return (src or '?'):match('[^/\\]+$') or src or '?' end

    local function hook()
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
        write(format('%.3f %s:%d %s %s%s%s', clock(), caller and short(caller.short_src) or '?', caller and caller.currentline or 0, callee.namewhat ~= '' and callee.namewhat or 'call',
            callee.name or '?', property and ('.' .. property) or '', text or ''))
    end
    T.hook = hook
    local function install() if not debug.gethook() then debug.sethook(hook, 'c') end end
    T.install = install
    install()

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
                    args[i] = function(...)
                        install()
                        write(format('%.3f callback %s (from %s)', clock(), where, name))
                        return f(...)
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
    return T
end
