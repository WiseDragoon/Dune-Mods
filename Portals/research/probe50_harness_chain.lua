-- Portals research probe 50 (DevBridge, observer + one key release, user-approved 2026-12-12): why does pressing the Carrier's grab key from Lua (probe 48, SetWantsHarnessing(carrier, true)) do nothing
-- with a Scout 3 m under it, while the game's own key press grabs? It
--  1. lists every function of the Carrier's Blueprint classes and of its BP_HarnessCableComponent class (names + parameters, read only) and hooks the ones about harness / cable / attach / reel / grab / carry / release
--     (observer only, not the Ubergraph, not Tick), logging name, object and plain arguments to the game log ("[HarnessChain]") and Mods/DevBridge/bridge/harness_chain.txt (flushed per line);
--  2. hooks DuneVehicle:GetHarnessData with a POST hook that logs what the game sees (CurrentActor, PotentialActor, bIsHarnessing, bIsReelingUp, bIsReelingDown, bCanReelDown, bIsAttachable, bCanBeHarnessed)
--     whenever it changes for a vehicle (the game calls it itself; nothing is called from here);
--  3. sends the matching key release SetWantsHarnessing(carrier, false) once (probe 48 left the key "down").
-- Then the user grabs the Scout with the normal key and lets go; the lines show the chain the game runs. Run once per game start.
--   tools/bridge.sh Portals/research/probe50_harness_chain.lua
local FILE = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/harness_chain.txt'
local WORDS = { 'harness', 'cable', 'attach', 'reel', 'grab', 'carry', 'carried', 'release', 'winch', 'tether', 'lift', 'pickup', 'hook' }
local SKIP = { 'tick', 'ubergraph', 'receivebeginplay', 'animat', 'camera', 'sound', 'audio', 'effect', 'particle', 'niagara', 'mesh', 'material', 'widget', 'light', 'seat' }
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local function note(text)
    local line = string.format('[HarnessChain] %s t=%.1f %s', os.date('%H:%M:%S'), os.clock(), text)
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
        if valid(v) then return 'object ' .. fname(v) end
        return 'struct or none'
    end
    return t
end
local function has(low, words) for _, w in ipairs(words) do if low:find(w, 1, true) then return true end end return false end
local function params(f)
    local list = {}
    pcall(function() f:ForEachProperty(function(p) list[#list + 1] = fname(p) end) end)
    return table.concat(list, ', ')
end

local pc = FindFirstOf('PlayerController')
local pawn = valid(pc) and try(function() return pc:K2_GetPawn() end)
if not valid(pawn) or not fname(pawn):find('Transport', 1, true) then return 'not done: the pawn is not a Carrier (' .. fname(pawn) .. ')' end
_G.__harnessChain = _G.__harnessChain or {}
local installed, listed = 0, 0
local function hookClass(cls)
    if not valid(cls) then return end
    local cname = fname(cls)
    pcall(function() cls:ForEachFunction(function(f)
        local name = fname(f)
        local low = name:lower()
        if has(low, WORDS) and not has(low, SKIP) then
            listed = listed + 1
            note(string.format('LIST %s:%s(%s)', cname, name, params(f)))
            local path = (try(function() return f:GetFullName() end) or ''):gsub('^Function ', '')
            if path ~= '' and not _G.__harnessChain[path] then
                local short = cname .. ':' .. name
                local ok = pcall(function()
                    RegisterHook(path, function(self, ...)
                        local args = {}
                        for _, p in ipairs({ ... }) do args[#args + 1] = describe(p) end
                        note(string.format('%s on %s (%s)', short, describe(self), table.concat(args, ', ')))
                    end)
                end)
                if ok then _G.__harnessChain[path] = true installed = installed + 1 end
            end
        end
    end) end)
end
local cls = try(function() return pawn:GetClass() end)
local depth = 0
while valid(cls) and depth < 6 do
    local full = try(function() return cls:GetFullName() end) or ''
    if not full:find('/Script/', 1, true) then hookClass(cls) end
    cls = try(function() return cls:GetSuperStruct() end) depth = depth + 1
end
local cable = try(function() return pawn.BP_HarnessCableComponent end)
if valid(cable) then hookClass(try(function() return cable:GetClass() end)) end

-- what the game sees (post hook, only on change)
local last = {}
if not _G.__harnessChain['GetHarnessData'] then
    local ok, err = pcall(function()
        RegisterHook('/Script/DuneSandbox.DuneVehicle:GetHarnessData', function() end, function(self, cur, pot, harnessing, up, down, canDown, attachable, canBe)
            local s = fname(self:get())
            local text = string.format('current %s, potential %s, harnessing %s, reeling up %s, reeling down %s, can reel down %s, attachable %s, can be harnessed %s',
                describe(cur), describe(pot), describe(harnessing), describe(up), describe(down), describe(canDown), describe(attachable), describe(canBe))
            if last[s] ~= text then last[s] = text note('GetHarnessData on ' .. s .. ': ' .. text) end
        end)
    end)
    if ok then _G.__harnessChain['GetHarnessData'] = true else note('GetHarnessData hook failed: ' .. tostring(err)) end
end
note(string.format('hooked %d functions (%d listed); GetHarnessData post hook %s', installed, listed, _G.__harnessChain['GetHarnessData'] and 'on' or 'off'))

local lib = StaticFindObject('/Script/DuneSandbox.Default__VehicleAbilitiesUtil')
if valid(lib) then
    local ok, err = pcall(function() lib:SetWantsHarnessing(pawn, false) end)
    note('key release SetWantsHarnessing(' .. fname(pawn) .. ', false): ' .. (ok and 'sent' or tostring(err)))
end
return string.format('hooked %d functions; log: %s', installed, FILE)
