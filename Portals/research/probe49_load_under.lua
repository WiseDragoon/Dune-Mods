-- Portals research probe 49 (DevBridge, MOVES A VEHICLE, user-approved 2026-12-12 "you could have teleported the vehicle"): puts the free vehicle nearest to the seated Carrier's ground marker
-- DROP cm straight under the Carrier's origin, turned like the Carrier, with K2_TeleportTo (the call the mod already uses for vehicles). Prints where it was and where it is. Then probe48 presses the key.
--   tools/bridge.sh Portals/research/probe49_load_under.lua
local DROP = 300
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local pc = FindFirstOf('PlayerController')
local pawn = valid(pc) and try(function() return pc:K2_GetPawn() end)
if not valid(pawn) or not fname(pawn):find('Transport', 1, true) then return 'not done: the pawn is not a Carrier (' .. fname(pawn) .. ')' end
local o = try(function() return pawn:K2_GetActorLocation() end)
local rot = try(function() return pawn:K2_GetActorRotation() end)
local best, bestD
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if valid(v) and v ~= pawn and fname(v):sub(1, 9) ~= 'Default__' and fname(v):find('LightOrnithopter', 1, true) then
        local l = try(function() return v:K2_GetActorLocation() end)
        if l then
            local d = math.sqrt((l.X - o.X) ^ 2 + (l.Y - o.Y) ^ 2)
            if not bestD or d < bestD then best, bestD = v, d end
        end
    end
end
if not valid(best) then return 'not done: no free Scout found' end
local before = try(function() return best:K2_GetActorLocation() end)
local ok = try(function() return best:K2_TeleportTo({ X = o.X, Y = o.Y, Z = o.Z - DROP }, { Pitch = 0, Yaw = rot.Yaw, Roll = 0 }) end)
local after = try(function() return best:K2_GetActorLocation() end)
return string.format('%s: %.0f %.0f %.0f -> %.0f %.0f %.0f (teleport returned %s); the Carrier is at %.0f %.0f %.0f', fname(best), before.X, before.Y, before.Z, after.X, after.Y, after.Z, tostring(ok), o.X, o.Y, o.Z)
