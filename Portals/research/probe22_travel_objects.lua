-- Portals research probe 22 (DevBridge, READS ONLY): the game's travel machinery on this server: is there a cheat manager (its TravelTo functions take plain arguments),
-- the server-to-server controller, travel volumes, the game instance's travel state. Only existence and plain named values; nothing is called that travels.
--   tools/bridge.sh Portals/research/probe22_travel_objects.lua
-- RULE: IsValid() before any method call, also on lookups.
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or 'none' end
local function plain(x)
    if type(x) == 'number' or type(x) == 'boolean' or type(x) == 'string' then return tostring(x) end
    if valid(x) then return '-> ' .. fname(x) end
end
local SKIP = { Actor = true, Object = true, ActorComponent = true, SceneComponent = true, Controller = true, PlayerController = true }
local function walk(obj, limit)
    local cls, depth, lines = try(function() return obj:GetClass() end), 0, 0
    while valid(cls) and depth < 20 and lines < limit do
        local owner = fname(cls)
        if SKIP[owner] then break end
        pcall(function()
            cls:ForEachProperty(function(p)
                local name = fname(p)
                local shown = plain(try(function() return obj[name] end))
                if shown and lines < limit then lines = lines + 1 print(string.format('     %-44s %s  (%s)', name, shown, owner)) end
            end)
        end)
        cls = try(function() return cls:GetSuperStruct() end)
        depth = depth + 1
    end
end

local pc = try(function() return FindFirstOf('PlayerController') end)
print('cheat manager on the controller: ' .. fname(valid(pc) and try(function() return pc.CheatManager end)))
for _, name in ipairs({ 'DuneCheatManager', 'OvermapCheatManager', 'CheatManager', 'DuneS2sController', 'TravelVolume', 'BP_TravelVolume_C', 'DuneTravelVolume', 'TravelVolumeActor',
    'JourneySubsystem', 'DuneTravelApi', 'OvermapPawn', 'DuneGameInstance' }) do
    local list = FindAllOf(name)
    local n = list and #list or 0
    local first = n > 0 and list[1] or nil
    print(string.format('%-22s %d%s', name, n, valid(first) and ('  first: ' .. fname(first)) or ''))
end
for _, name in ipairs({ 'DuneS2sController', 'DuneGameInstance' }) do
    local o = try(function() return FindFirstOf(name) end)
    if valid(o) then print('== ' .. name .. ' ' .. fname(o)) walk(o, 40) end
end
local api = try(function() return StaticFindObject('/Script/DuneSandbox.Default__DuneTravelApi') end)
print('Default__DuneTravelApi ' .. (valid(api) and 'exists' or 'not found'))
return 'done'
