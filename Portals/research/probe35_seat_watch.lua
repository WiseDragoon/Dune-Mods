-- Portals research probe 35 (DevBridge): OBSERVES what the game runs when a player gets into a vehicle's seat and out of it. It calls nothing. It registers a pre-hook on
-- every function of the seat / vehicle / interaction / player classes whose name is about entering, leaving, seats, drivers, possession or interaction (hot per-frame names and
-- plain getters are left out), and logs its name, the object it ran on and the plain values of its arguments (numbers, booleans, strings, names, object names; structs
-- and arrays only as a type word) to the game log ("[SeatWatch]") and to Mods/DevBridge/bridge/seat_watch.txt (written and flushed at every line, so a crash leaves the
-- trail). A function logs its first 8 calls, then every 200th. Then the user, standing by a parked Scout, waits 5 s, holds E to get in, waits 5 s, gets out, waits 5 s:
-- the lines show which functions the game itself runs, in which order, with which arguments. Also prints the members of the game's travel-dialog enum (read only).
-- Written 2026-12-12: Portals needs to put a player back into the vehicle he travelled with, and no function that does it has been found by name (probe 34).
-- Run once per game start; run again only after a restart.
--   tools/bridge.sh Portals/research/probe35_seat_watch.lua
local FILE = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/seat_watch.txt'
local MAX_HOOKS = 450
local FIRST = 8

local CLASS_WORDS = { 'seat', 'vehicle', 'ornithopter', 'interaction', 'playercontroller', 'playercharacter', 'longdistance', 'drone', 'sandbike', 'buggy' }
local CLASS_SKIP = { 'widget', 'cheat', 'animinstance', 'effects', 'entry', 'grid', 'dialog', 'hud', 'tooltip', 'viewmodel', 'tutorial', 'quest', 'travel', 'test', 'debug' }
local FN_WORDS = { 'seat', 'enter', 'exit', 'mount', 'board', 'embark', 'driver', 'pilot', 'possess', 'occupy', 'passenger', 'interact', 'switch', 'drive', 'ride', 'getin', 'getout', 'harness' }
local FN_SKIP_PREFIX = { 'Get', 'Is', 'Can', 'Has', 'Should', 'K2_Get', 'Receive', 'BP_Get', 'Find', 'Calc', 'Compute' }
local FN_SKIP_WORDS = { 'tick', 'move', 'input', 'look', 'camera', 'anim', 'replicat', 'focus', 'hover', 'highlight', 'prompt', 'feedback', 'overlap', 'widget', 'sound',
    'audio', 'effect', 'particle', 'niagara', 'mesh', 'material', 'physics', 'collision', 'velocity', 'speed', 'tilt', 'steer', 'throttle', 'brake', 'thrust' }

local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local function note(text)
    local line = string.format('[SeatWatch] %s t=%.1f %s', os.date('%H:%M:%S'), os.clock(), text)
    print(line .. '\n')
    local f = io.open(FILE, 'a')
    if f then f:write(line, '\n') f:flush() f:close() end
end
local function describe(param)
    local ok, v = pcall(function() return param:get() end)
    if not ok then return '(unreadable)' end
    local t = type(v)
    if t == 'number' or t == 'boolean' or t == 'string' then return tostring(v) end
    if t == 'userdata' then
        if valid(v) then return 'object ' .. fname(v) .. ' (' .. (try(function() return v:GetClass():GetFName():ToString() end) or '?') .. ')' end
        local s = try(function() return v:ToString() end)
        if type(s) == 'string' then return 'text "' .. s .. '"' end
        return 'struct or array'
    end
    return t
end
local function hasWord(low, words) for _, w in ipairs(words) do if low:find(w, 1, true) then return true end end return false end

_G.__seatWatch = _G.__seatWatch or {}
local counts, installed, skipped, failed, classes = {}, 0, 0, {}, 0
for _, c in ipairs(FindObjects(0, 'Class', nil, 0, 0, true) or {}) do
    if installed >= MAX_HOOKS then break end
    if valid(c) then
        local full = try(function() return c:GetFullName() end) or ''
        if full:find('/Script/DuneSandbox.', 1, true) or full:find('/Game/', 1, true) then
            local low = fname(c):lower()
            if hasWord(low, CLASS_WORDS) and not hasWord(low, CLASS_SKIP) then
                classes = classes + 1
                pcall(function()
                    c:ForEachFunction(function(f)
                        if installed >= MAX_HOOKS then return end
                        local name = fname(f)
                        local lowName = name:lower()
                        local skipPrefix = false
                        for _, p in ipairs(FN_SKIP_PREFIX) do if name:sub(1, #p) == p then skipPrefix = true break end end
                        if not skipPrefix and hasWord(lowName, FN_WORDS) and not hasWord(lowName, FN_SKIP_WORDS) then
                            local path = (try(function() return f:GetFullName() end) or ''):gsub('^Function ', '')
                            if path == '' or _G.__seatWatch[path] then
                                skipped = skipped + 1
                            else
                                local short = path:match('([^.]+:[^:]+)$') or path
                                local ok, err = pcall(function()
                                    RegisterHook(path, function(self, ...)
                                        counts[short] = (counts[short] or 0) + 1
                                        local n = counts[short]
                                        if n > FIRST and n % 200 ~= 0 then return end
                                        local args = {}
                                        for _, p in ipairs({ ... }) do args[#args + 1] = describe(p) end
                                        note(string.format('%s%s on %s (%s)', short, n > FIRST and (' [call ' .. n .. ']') or '', describe(self), table.concat(args, ', ')))
                                    end)
                                end)
                                if ok then _G.__seatWatch[path] = true installed = installed + 1 else failed[#failed + 1] = short .. ': ' .. tostring(err) end
                            end
                        end
                    end)
                end)
            end
        end
    end
end
note(string.format('watching %d functions of %d classes (%d already hooked); hook failed: %s', installed, classes, skipped, #failed > 0 and table.concat(failed, ' | '):sub(1, 400) or 'none'))

-- the members of the travel dialog enum (read only)
local members = {}
for _, e in ipairs(FindObjects(0, 'Enum', nil, 0, 0, true) or {}) do
    if valid(e) and fname(e):find('TravelDialog', 1, true) then
        local names = {}
        pcall(function() e:ForEachName(function(name, value) names[#names + 1] = tostring(try(function() return name:ToString() end) or name) .. '=' .. tostring(value) end) end)
        members[#members + 1] = fname(e) .. ': ' .. table.concat(names, ', ')
    end
end
note('enums: ' .. (#members > 0 and table.concat(members, ' | ') or 'none found'))
return string.format('watching %d functions of %d classes; log: %s', installed, classes, FILE)
