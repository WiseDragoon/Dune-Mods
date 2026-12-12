-- Portals research probe 47 (DevBridge, READ-ONLY): where the Carrier's harness target marker (HarnessDecal) is and the distance to every other vehicle, flat and in height,
-- so a manual / scripted grab can be judged by whether a vehicle lies under the marker (2026-12-12).
--   tools/bridge.sh Portals/research/probe47_carrier_target.lua
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local pc = FindFirstOf('PlayerController')
local pawn = valid(pc) and try(function() return pc:K2_GetPawn() end)
if not valid(pawn) or not fname(pawn):find('Transport', 1, true) then return 'the pawn is not a Carrier: ' .. fname(pawn) end
local o = try(function() return pawn:K2_GetActorLocation() end)
local decal = try(function() return pawn.HarnessDecal end)
local d = valid(decal) and try(function() return decal:K2_GetComponentLocation() end)
print(string.format('Carrier %s at %.0f %.0f %.0f, marker %s', fname(pawn), o.X, o.Y, o.Z, d and string.format('%.0f %.0f %.0f', d.X, d.Y, d.Z) or 'unreadable'))
local yaw = try(function() return pawn:K2_GetActorRotation().Yaw end)
print('yaw ' .. tostring(yaw))
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if valid(v) and v ~= pawn and fname(v):sub(1, 9) ~= 'Default__' then
        local l = try(function() return v:K2_GetActorLocation() end)
        if l and d then
            print(string.format('%-44s marker->vehicle flat %6.0f cm, height %6.0f cm', fname(v), math.sqrt((l.X - d.X) ^ 2 + (l.Y - d.Y) ^ 2), l.Z - d.Z))
        end
    end
end
return 'done'
