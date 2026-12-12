-- Portals research probe 25 (DevBridge, SEARCH ONLY: nothing is called): the second search for the map travel, after probe 24 showed the chain ClientRequestTravelDialog ->
-- ServerOnRequestTravelDialogClosed(true) and no function that starts it. Words: overmap, overland, enter/leave map, travel volume/reason/dialog/request/state.
--   tools/bridge.sh Portals/research/probe25_overmap_search.lua
-- Prints the map the world is on, then every UFunction of every class of /Script/DuneSandbox (and a few engine classes)
-- whose name has one of the words below, with its class and parameters. A slow chunk (a second or two): run it once.
local WORDS = { 'overmap', 'overland', 'entermap', 'enterworld', 'leavemap', 'mapedge', 'edgeofmap', 'travelvolume', 'travelreason', 'traveldialog', 'pendingtravel',
    'travelrequest', 'travelstate', 'istraveling', 'dunemapid', 'gotomap', 'selectmap', 'mapselection' }
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end

local pc = FindFirstOf('PlayerController')
if valid(pc) then
    local world = try(function() return pc:GetWorld() end)
    print('world: ' .. (valid(world) and try(function() return world:GetFullName() end) or '?'))
end

local seen, hits = 0, {}
local function scan(cls)
    seen = seen + 1
    local cn = fname(cls)
    pcall(function()
        cls:ForEachFunction(function(f)
            local low = fname(f):lower()
            for _, w in ipairs(WORDS) do
                if low:find(w, 1, true) then
                    local params = {}
                    pcall(function()
                        f:ForEachProperty(function(p) params[#params + 1] = fname(p) end)
                    end)
                    hits[#hits + 1] = string.format('%-40s %s(%s)', cn, fname(f), table.concat(params, ', '))
                    break
                end
            end
        end)
    end)
end
for _, c in ipairs(FindObjects(0, 'Class', nil, 0, 0, true) or {}) do
    if valid(c) then
        local full = try(function() return c:GetFullName() end) or ''
        if full:find('/Script/DuneSandbox.', 1, true) or full:find('/Script/FunCom', 1, true) then scan(c) end
    end
end
for _, p in ipairs({ '/Script/Engine.GameplayStatics', '/Script/Engine.Actor', '/Script/Engine.PlayerController',
    '/Script/Engine.World', '/Script/Engine.GameModeBase', '/Script/Engine.GameMode' }) do
    local c = try(function() return StaticFindObject(p) end)
    if valid(c) then scan(c) end
end
table.sort(hits)
print('== functions whose name has one of: ' .. table.concat(WORDS, ' '))
for _, h in ipairs(hits) do print(h) end
return string.format('%d classes scanned, %d functions', seen, #hits)
