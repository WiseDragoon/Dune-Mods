-- Portals research probe 52 (DevBridge, CALLS THE GAME, user-approved 2026-12-12): the matching key RELEASE of probe 48: VehicleAbilitiesUtil:SetWantsHarnessing(carrier, false). Probe 50 showed the game grabs when this arrives
-- after a press with a vehicle under the Carrier (TryAttachHarnessCables -> OnBeginAttachHarness, the load reeled up in about 0.7 s).
--   tools/bridge.sh Portals/research/probe52_release_key.lua
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local pc = FindFirstOf('PlayerController')
local pawn = valid(pc) and try(function() return pc:K2_GetPawn() end)
if not valid(pawn) or not fname(pawn):find('Transport', 1, true) then return 'not done: the pawn is not a Carrier (' .. fname(pawn) .. ')' end
local holding = try(function() return pawn.BP_HarnessCableComponent.AttachedChildVehicle end)
local lib = StaticFindObject('/Script/DuneSandbox.Default__VehicleAbilitiesUtil')
if not valid(lib) then return 'not done: Default__VehicleAbilitiesUtil not found' end
local ok, err = pcall(function() lib:SetWantsHarnessing(pawn, false) end)
return ok and ('released SetWantsHarnessing(' .. fname(pawn) .. ', false); cable child before: ' .. fname(holding)) or ('call failed: ' .. tostring(err))
