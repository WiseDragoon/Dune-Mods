-- Portals research probe 44 (DevBridge): OBSERVES what the game runs when a Carrier grabs a vehicle (harness) and lets it go. It calls nothing of the game's. It first lists, read only, every
-- function (with its parameters) of the harness classes (VehicleAbilitiesUtil, the cable component, DuneOrnithopter and DuneVehicle: only names about harness, cable, reel, grab, attach, carry, release,
-- winch, tow), then registers a pre-hook on each of them (hot per-frame names and plain getters left out) that logs its name, the object it ran on and the plain values of its arguments to the game
-- log ("[HarnessWatch]") and to Mods/DevBridge/bridge/harness_watch.txt (written and flushed at every line, so a crash leaves the trail). A function logs its first 12 calls, then every 200th.
-- Then the user, flying a Carrier over a vehicle on the ground, waits 5 s, grabs it the normal way (the key he uses), waits 5 s, lets it go, waits 5 s: the lines show which functions the game itself
-- runs, in which order, with which arguments (written 2026-12-12: after a map trip the game leaves the Carrier's load free, and Portals has to make the Carrier grab it again).
-- Run once per game start; run again only after a restart.
--   tools/bridge.sh Portals/research/probe44_harness_watch.lua
local FILE = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/harness_watch.txt'
local MAX_HOOKS = 120
local FIRST = 12

local CLASS_WORDS = { 'vehicleabilit', 'harness', 'cable', 'ornithopter', 'dunevehicle', 'vehicleabilities', 'carrier', 'winch', 'tether', 'grapple' }
local CLASS_SKIP = { 'widget', 'cheat', 'animinstance', 'effects', 'entry', 'grid', 'dialog', 'hud', 'tooltip', 'viewmodel', 'tutorial', 'quest', 'travel', 'test', 'debug', 'seat' }
local FN_WORDS = { 'harness', 'cable', 'reel', 'grab', 'attach', 'carry', 'carried', 'release', 'winch', 'tow', 'tether', 'grapple', 'wantsharness', 'detach', 'drop', 'lift', 'pickup' }
local FN_SKIP_PREFIX = { 'Get', 'Is', 'Can', 'Has', 'Should', 'K2_Get', 'Receive', 'BP_Get', 'Find', 'Calc', 'Compute' }
local FN_SKIP_WORDS = { 'tick', 'input', 'look', 'camera', 'anim', 'replicat', 'focus', 'hover', 'highlight', 'prompt', 'feedback', 'overlap', 'widget', 'sound', 'audio', 'effect', 'particle',
    'niagara', 'mesh', 'material', 'physics', 'collision', 'velocity', 'speed', 'tilt', 'steer', 'throttle', 'brake', 'thrust', 'ubergraph' }

local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local function note(text)
    local line = string.format('[HarnessWatch] %s t=%.1f %s', os.date('%H:%M:%S'), os.clock(), text)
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
local function params(f)
    local list = {}
    pcall(function() f:ForEachProperty(function(p) list[#list + 1] = fname(p) .. ':' .. (try(function() return p:GetClass():GetFName():ToString() end) or '?') end) end)
    return table.concat(list, ', ')
end

_G.__harnessWatch = _G.__harnessWatch or {}
local counts, installed, skipped, failed, classes, listed = {}, 0, 0, {}, 0, 0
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
                        local name = fname(f)
                        local lowName = name:lower()
                        local skipPrefix = false
                        for _, p in ipairs(FN_SKIP_PREFIX) do if name:sub(1, #p) == p then skipPrefix = true break end end
                        if hasWord(lowName, FN_WORDS) and not hasWord(lowName, FN_SKIP_WORDS) then
                            listed = listed + 1
                            note(string.format('LIST %s:%s(%s)', fname(c), name, params(f)))
                        end
                        if installed < MAX_HOOKS and not skipPrefix and hasWord(lowName, FN_WORDS) and not hasWord(lowName, FN_SKIP_WORDS) then
                            local path = (try(function() return f:GetFullName() end) or ''):gsub('^Function ', '')
                            if path == '' or _G.__harnessWatch[path] then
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
                                if ok then _G.__harnessWatch[path] = true installed = installed + 1 else failed[#failed + 1] = short .. ': ' .. tostring(err) end
                            end
                        end
                    end)
                end)
            end
        end
    end
end
note(string.format('watching %d functions of %d classes (%d listed, %d already hooked); hook failed: %s', installed, classes, listed, skipped, #failed > 0 and table.concat(failed, ' | '):sub(1, 400) or 'none'))
return string.format('watching %d functions of %d classes; log: %s', installed, classes, FILE)
