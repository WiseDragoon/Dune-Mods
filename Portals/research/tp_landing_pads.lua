-- DevBridge: puts the player's on-foot character 6 m in front of the Landing Pads portal (Hagga Basin), facing the opening. The user asked for it on 2026-12-12.
-- Position from maps.txt (what the mod published from the live console): gate 129974, 44728, 10632 cm; front 0.17364, 0.98481; yaw 80.
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local pc = FindFirstOf('PlayerController')
local pawn = valid(pc) and try(function() return pc:K2_GetPawn() end)
if not valid(pawn) then return 'no pawn, nothing moved' end
if not (try(function() return pawn:GetClass():GetFName():ToString() end) or ''):find('PlayerCharacter', 1, true) then return 'the pawn is not the on-foot character, nothing moved' end
local world = try(function() return pc:GetWorld():GetFullName() end) or ''
if not world:find('Survival_1', 1, true) then return 'not in Hagga Basin (' .. world .. '), nothing moved' end
local gx, gy, gz, fx, fy, yaw = 129974, 44728, 10632, 0.17364, 0.98481, 80
local at = { X = gx + fx * 600, Y = gy + fy * 600, Z = gz + 120 }
local rot = { Pitch = 0, Yaw = (yaw + 180) % 360, Roll = 0 }
local moved = try(function() return pawn:K2_TeleportTo(at, rot) end)
if moved == true then pcall(function() pc:SetControlRotation(rot) end) end
local l = try(function() return pawn:K2_GetActorLocation() end)
return string.format('K2_TeleportTo %s; now at %.0f, %.0f, %.0f', tostring(moved), l and l.X or 0, l and l.Y or 0, l and l.Z or 0)
