-- Portals research probe 23 (DevBridge): asks the game's own check DuneTravelApi:CanTravelToDestination(PlayerActor, TravelDestinationName, OutDuneMapId) -> bool
-- whether this player could travel to each given destination name, and which map id the game says it belongs to. A query: it starts no travel and changes nothing
-- (the user approved exactly these calls, 2026-12-12). Run from Hagga Basin with the three Polar Cap arrival names.
--   tools/bridge.sh Portals/research/probe23_can_travel.lua
-- RULE: IsValid() before any method call, also on lookups.
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or 'none' end
local function show(v, depth)
    depth = depth or 0
    if type(v) == 'table' then
        local parts = {}
        for k, x in pairs(v) do parts[#parts + 1] = tostring(k) .. '=' .. (depth < 2 and show(x, depth + 1) or '...') end
        return '{' .. table.concat(parts, ', ') .. '}'
    end
    if type(v) == 'userdata' then
        local t = try(function() return v:ToString() end)
        if type(t) == 'string' then return t end
        return '<' .. tostring(v) .. '>'
    end
    return tostring(v)
end
local pc = try(function() return FindFirstOf('PlayerController') end)
local pawn = valid(pc) and try(function() return pc:K2_GetPawn() end)
local api = try(function() return StaticFindObject('/Script/DuneSandbox.Default__DuneTravelApi') end)
if not valid(pawn) then return 'no pawn, nothing called' end
if not valid(api) then return 'no Default__DuneTravelApi, nothing called' end
for _, name in ipairs({ 'Overland_to_PolarCap_N1', 'Overland_to_PolarCap_E1', 'Overland_to_PolarCap_N2' }) do
    local out = {}
    local ok, res = pcall(function() return api:CanTravelToDestination(pawn, name, out) end)
    print(string.format('%s -> call %s, result %s, map id %s', name, tostring(ok), show(res), show(out)))
end
return 'done'
