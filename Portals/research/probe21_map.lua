-- Portals research probe 21 (DevBridge, READS ONLY): which map and which process this is, and what the game knows about travel, so the same read can be repeated after a
-- normal map change (Hagga Basin <-> Polar Cap) and compared: does the bridge still answer (same process), does os.clock() keep growing (same process) or restart, is there a
-- game mode here (a server) and how does the pawn stand (role), which travel destinations and volumes exist in the loaded world.
--   tools/bridge.sh Portals/research/probe21_map.lua
-- RULE: IsValid() before any method call, also on lookups. Named reads only; nothing is called that travels or teleports.
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or 'none' end
local function s(v) if type(v) == 'number' then return string.format('%.6g', v) end return tostring(v) end
local function plain(x)
    if type(x) == 'number' or type(x) == 'boolean' or type(x) == 'string' then return tostring(x) end
    if valid(x) then return '-> ' .. fname(x) end
    if type(x) == 'userdata' then local ok, t = pcall(function() return x:ToString() end) if ok and type(t) == 'string' then return t end end
end

print('process clock ' .. string.format('%.1f', os.clock()) .. ' s CPU, wall ' .. os.time())
local pc = try(function() return FindFirstOf('PlayerController') end)
local pawn = valid(pc) and try(function() return pc:K2_GetPawn() end)
local world = valid(pc) and try(function() return pc:GetWorld() end)
print('player controller ' .. fname(pc) .. ', pawn ' .. fname(pawn) .. ', world ' .. (valid(world) and (try(function() return world:GetFullName() end) or '?') or 'none'))
print('map name ' .. s(valid(world) and try(function() return world:GetMapName():ToString() end)))
print('pawn role ' .. s(valid(pawn) and try(function() return pawn.Role end)) .. ', remote role ' .. s(valid(pawn) and try(function() return pawn.RemoteRole end)))
print('game mode ' .. fname(try(function() return FindFirstOf('GameModeBase') end)) .. ', game state ' .. fname(try(function() return FindFirstOf('GameStateBase') end))
    .. ', game instance ' .. fname(try(function() return FindFirstOf('GameInstance') end)))
for _, name in ipairs({ 'World' }) do
    local list = FindAllOf(name) or {}
    local names = {}
    for _, w in ipairs(list) do if valid(w) then names[#names + 1] = try(function() return w:GetFullName() end) or '?' end end
    print(#list .. ' ' .. name .. ' objects: ' .. table.concat(names, ' | '))
end

local function walk(class, obj, filter)
    local cls, depth = class, 0
    while valid(cls) and depth < 20 do
        local owner = fname(cls)
        if owner == 'Actor' or owner == 'Object' or owner == 'ActorComponent' then break end
        pcall(function()
            cls:ForEachProperty(function(p)
                local name = fname(p)
                if not filter or filter(name) then
                    local shown = plain(try(function() return obj[name] end))
                    if shown then print(string.format('     %-40s %s  (%s)', name, shown, owner)) end
                end
            end)
        end)
        cls = try(function() return cls:GetSuperStruct() end)
        depth = depth + 1
    end
end

for _, className in ipairs({ 'TravelDestinationComponent', 'TravelDestinationS2SComponent', 'VehicleTravelComponent' }) do
    local list = FindAllOf(className) or {}
    print('== ' .. className .. ': ' .. #list)
    for i, c in ipairs(list) do
        if valid(c) and i <= 12 then
            print('  ' .. fname(c) .. ' on ' .. fname(try(function() return c:GetOwner() end)))
            walk(try(function() return c:GetClass() end), c, nil)
        end
    end
end
return 'done'
