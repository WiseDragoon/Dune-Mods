-- Portals research probe 56 (DevBridge): puts the player on foot 130 cm in front of the "Garage" portal of the first base in Hagga Basin (the place the mod itself
-- puts a traveller: gate 125226, 48801, 6970, front -0.17365, -0.98481, 100 cm up for the body), facing the portal. Asked for by the user 2026-12-12 after a
-- crash left the player 200 km away (the save does not hold a position written after the last save). K2_TeleportTo is the call teleport.lua makes.
--   tools/bridge.sh Portals/research/probe56_tp_to_base.lua
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local pc = FindFirstOf('PlayerController')
if not valid(pc) then return 'no player controller' end
local pawn = pc:K2_GetPawn()
if not valid(pawn) then return 'no pawn' end
local world = pc:GetWorld()
if not valid(world) or not tostring(world:GetFullName()):find('Survival_1', 1, true) then return 'not in Hagga Basin: nothing done' end
local fx, fy = -0.17365, -0.98481
local x, y, z = 125226 + fx * 130, 48801 + fy * 130, 6970 + 100
local yaw = math.deg(math.atan(-fy, -fx)) -- toward the gate
local ok = pawn:K2_TeleportTo({ X = x, Y = y, Z = z }, { Pitch = 0, Yaw = yaw, Roll = 0 })
pc:SetControlRotation({ Pitch = 0, Yaw = yaw, Roll = 0 })
return string.format('teleport %s to %.0f, %.0f, %.0f facing %.0f', tostring(ok), x, y, z, yaw)
