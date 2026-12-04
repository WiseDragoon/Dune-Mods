-- DevBridge: a development-only Lua REPL into the running game. NEVER put it in a player package.
--
-- Every POLL_MS (on the game thread) it looks for <mod>/bridge/in.lua. When it is there, the bridge reads it, deletes
-- it, runs it as a Lua chunk and writes what the chunk printed, its return values or its error to <mod>/bridge/out.txt.
-- A writer must create in.lua atomically (write in.lua.tmp, then rename it) and delete out.txt before waiting for it.
-- tools/bridge.sh does both.
--
-- Chunks see UE4SS's globals plus the helpers below, and a table S that survives between chunks. Do not keep UObjects
-- in S across frames for later dereference (they can be freed): keep paths or addresses.
-- Cost while idle: one failed io.open every POLL_MS.
local TAG = '[DevBridge] '
local POLL_MS = 250

local root = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local DIR = root .. '/bridge'
local IN, OUT, TMP = DIR .. '/in.lua', DIR .. '/out.txt', DIR .. '/out.txt.tmp'

local function log(text) print(TAG .. text .. '\n') end

local S = {} -- state shared by all chunks

-- ---- helpers for chunks ----------------------------------------------------------------------------------------
local function valid(o) -- true for a live UObject; false for anything else (structs, FNames, nil...)
    if type(o) ~= 'userdata' then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

local function fname(o)
    local ok, n = pcall(function() return o:GetFName():ToString() end)
    return ok and n or '?'
end

local function full(o)
    if not valid(o) then return tostring(o) end
    local ok, n = pcall(function() return o:GetFullName() end)
    return ok and n or tostring(o)
end

-- A short description of any value: UObjects by full name, structs/tables by their fields (one level).
local function show(v, depth)
    depth = depth or 1
    local t = type(v)
    if t == 'userdata' then
        if valid(v) then return full(v) end
        local ok, s = pcall(function() return v:ToString() end) -- FName, FText, FString
        if ok and type(s) == 'string' then return '"' .. s .. '"' end
        local parts = {}
        for _, k in ipairs({ 'X', 'Y', 'Z', 'W', 'Pitch', 'Yaw', 'Roll', 'R', 'G', 'B', 'A' }) do
            local okk, f = pcall(function() return v[k] end)
            if okk and type(f) == 'number' then parts[#parts + 1] = k .. '=' .. string.format('%.2f', f) end
        end
        if #parts > 0 then return '{' .. table.concat(parts, ' ') .. '}' end
        return tostring(v)
    elseif t == 'table' and depth > 0 then
        local parts = {}
        for k, x in pairs(v) do parts[#parts + 1] = tostring(k) .. '=' .. show(x, depth - 1) end
        table.sort(parts)
        return '{' .. table.concat(parts, ', ') .. '}'
    end
    return tostring(v)
end

local function classOf(x)
    if type(x) == 'string' then
        local c = StaticFindObject(x)
        if valid(c) then return c end
        return nil
    end
    if not valid(x) then return nil end
    local ok, isClass = pcall(function() return x:IsClass() end)
    if ok and isClass then return x end
    return x:GetClass()
end

local function propType(p)
    local ok, kind = pcall(function() return p:GetClass():GetFName():ToString() end)
    kind = ok and kind or '?'
    if kind == 'ObjectProperty' or kind == 'WeakObjectProperty' or kind == 'SoftObjectProperty' or kind == 'ClassProperty' then
        local okc, c = pcall(function() return p:GetPropertyClass():GetFName():ToString() end)
        if okc then kind = kind .. '<' .. c .. '>' end
    elseif kind == 'StructProperty' then
        local oks, s = pcall(function() return p:GetStruct():GetFName():ToString() end)
        if oks then kind = kind .. '<' .. s .. '>' end
    elseif kind == 'ArrayProperty' then
        local oki, inner = pcall(function() return p:GetInner() end)
        if oki and inner then kind = 'Array<' .. propType(inner) .. '>' end
    end
    return kind
end

-- Walks a class (or an object's class) and its supers. fn(struct, owner name) for each level.
local function eachLevel(x, fn)
    local c = classOf(x)
    local guard = 0
    while valid(c) and guard < 64 do
        fn(c, fname(c))
        local ok, super = pcall(function() return c:GetSuperStruct() end)
        if not ok then break end
        c = super
        guard = guard + 1
    end
end

-- props(objOrClassOrPath [, pattern]): every property (own and inherited) with type and offset.
local function props(x, pattern, out)
    local n = 0
    eachLevel(x, function(c, owner)
        c:ForEachProperty(function(p)
            local name = fname(p)
            if not pattern or name:lower():find(pattern:lower(), 1, true) then
                local okOff, off = pcall(function() return p:GetOffset_Internal() end)
                out(string.format('  %-48s %-50s @%s  (%s)', name, propType(p), okOff and tostring(off) or '?', owner))
                n = n + 1
            end
        end)
    end)
    return n
end

-- funcs(objOrClassOrPath [, pattern]): every UFunction (own and inherited) with its parameters.
local function funcs(x, pattern, out)
    local n = 0
    eachLevel(x, function(c, owner)
        c:ForEachFunction(function(f)
            local name = fname(f)
            if not pattern or name:lower():find(pattern:lower(), 1, true) then
                local params = {}
                pcall(function()
                    f:ForEachProperty(function(p) params[#params + 1] = propType(p) .. ' ' .. fname(p) end)
                end)
                local okFlags, flags = pcall(function() return f:GetFunctionFlags() end)
                out(string.format('  %s(%s)  flags=0x%x  (%s)', name, table.concat(params, ', '),
                    okFlags and flags or 0, owner))
                n = n + 1
            end
        end)
    end)
    return n
end

-- comps(actor): the actor's components with class and full name.
local function comps(actor, out)
    local cls = StaticFindObject('/Script/Engine.ActorComponent')
    local list = actor:K2_GetComponentsByClass(cls)
    local n = 0
    local function one(c)
        if type(c) == 'userdata' and not valid(c) then c = c:get() end -- array elements come as RemoteUnrealParam
        out(string.format('  %-40s %s', fname(c:GetClass()), full(c)))
        n = n + 1
    end
    if type(list) == 'table' then
        for _, c in ipairs(list) do one(c) end
    elseif list ~= nil then -- TArray userdata
        list:ForEach(function(_, elem) one(elem:get()) end)
    end
    return n
end

-- ---- running a chunk -------------------------------------------------------------------------------------------
local function run(src)
    local lines = {}
    local function out(...)
        local parts = {}
        for i = 1, select('#', ...) do parts[#parts + 1] = show((select(i, ...))) end
        lines[#lines + 1] = table.concat(parts, '\t')
    end
    local env = setmetatable({
        S = S,
        print = out,                                        -- chunk output goes to out.txt, not UE4SS.log
        log = log,                                          -- this one goes to UE4SS.log
        show = show, full = full, fname = fname, valid = valid,
        props = function(x, pattern) return props(x, pattern, out) end,
        funcs = function(x, pattern) return funcs(x, pattern, out) end,
        comps = function(actor) return comps(actor, out) end,
    }, { __index = _G })
    local started = os.clock()
    local chunk, err = load(src, '=in.lua', 't', env)
    if not chunk then
        lines[#lines + 1] = 'COMPILE ERROR: ' .. tostring(err)
    else
        local results = table.pack(xpcall(chunk, debug.traceback))
        if results[1] then
            for i = 2, results.n do lines[#lines + 1] = '=> ' .. show(results[i], 2) end
        else
            lines[#lines + 1] = 'ERROR: ' .. tostring(results[2])
        end
    end
    lines[#lines + 1] = string.format('-- done in %.1f ms', (os.clock() - started) * 1000)
    return table.concat(lines, '\n') .. '\n'
end

local function write(text)
    local f = io.open(TMP, 'wb')
    if not f then return log('cannot write ' .. TMP) end
    f:write(text)
    f:close()
    os.remove(OUT) -- rename does not replace an existing file on Windows
    os.rename(TMP, OUT)
end

LoopInGameThreadWithDelay(POLL_MS, function()
    local f = io.open(IN, 'rb')
    if not f then return end
    local src = f:read('a')
    f:close()
    os.remove(IN)
    local ok, text = pcall(run, src)
    write(ok and text or ('BRIDGE ERROR: ' .. tostring(text) .. '\n'))
end)

log('ready: watching ' .. IN .. ' every ' .. POLL_MS .. ' ms (development only - remove for normal play)')
