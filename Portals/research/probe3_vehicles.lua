-- Portals research probe 3 (DevBridge, READS ONLY): the vehicle classes the fuel table names, and how a cargo container
-- is tied to its Carrier Ornithopter.   tools/bridge.sh Portals/research/probe3_vehicles.lua
--  A) every vehicle Blueprint class the game has (name, parent), found from the class list: no vehicle has to be parked;
--  B) every vehicle in the world now: class, place, what it is attached to, whether it is seated in;
--  A carried container is attached to its Carrier (Elevator/Scripts/game.lua G.vehicles filters on GetAttachParentActor):
--  B only confirms it and gives the class names; park a Carrier holding a container in the world to see the pair.
-- RULE: IsValid() before any method call, also on lookups (a null UObject crashes UE4SS and pcall does not catch it).
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end

local base = StaticFindObject('/Script/DuneSandbox.DuneVehicle')
if not valid(base) then return 'DuneVehicle class not found' end

print('== A) vehicle classes (Blueprint classes that are a DuneVehicle)')
local A = {}
for _, c in ipairs(FindObjects(0, 'BlueprintGeneratedClass', nil, 0, 0, true) or {}) do
    if valid(c) and try(function() return c:IsChildOf(base) end) == true then
        local n = fname(c)
        if n:sub(1, 5) ~= 'SKEL_' and n:sub(1, 8) ~= 'REINST_' then
            A[#A + 1] = string.format('%-52s < %s', n, fname(try(function() return c:GetSuperStruct() end)))
        end
    end
end
table.sort(A)
for _, l in ipairs(A) do print(l) end

print('== B) vehicles in the world')
local n = 0
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if valid(v) and fname(v):sub(1, 9) ~= 'Default__' then
        n = n + 1
        local l = try(function() return v:K2_GetActorLocation() end)
        local parent = try(function() return v:GetAttachParentActor() end)
        local seated = try(function() return v:GetSeatedCharacters() end)
        local seats = 0
        if type(seated) == 'table' then seats = #seated end
        print(string.format('%-40s %-40s at %s  parent=%s  seated=%d  hidden=%s', fname(v:GetClass()), fname(v),
            l and string.format('%.0f %.0f %.0f', l.X, l.Y, l.Z) or '?', valid(parent) and fname(parent) or 'none', seats,
            tostring(try(function() return v.bHidden end))))
    end
end
return string.format('%d vehicle classes, %d vehicles in the world', #A, n)
