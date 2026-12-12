-- Portals research probe 48 (DevBridge, CALLS THE GAME, user-approved 2026-12-12): presses the Carrier's harness key once from Lua:
-- VehicleAbilitiesUtil:SetWantsHarnessing(carrier, true), exactly the call probe 44 saw the game make when the user grabbed with the key. Only if the pawn is a Carrier and holds nothing.
-- Probe 44's observer is still installed, so the game log shows this call and what the game does after it. Run probe45_harness_state.lua / probe47 afterwards to read the result.
--   tools/bridge.sh Portals/research/probe48_regrab.lua
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local pc = FindFirstOf('PlayerController')
local pawn = valid(pc) and try(function() return pc:K2_GetPawn() end)
if not valid(pawn) or not fname(pawn):find('Transport', 1, true) then return 'not done: the pawn is not a Carrier (' .. fname(pawn) .. ')' end
local holding = try(function() return pawn.BP_HarnessCableComponent.AttachedChildVehicle end)
local lib = StaticFindObject('/Script/DuneSandbox.Default__VehicleAbilitiesUtil')
if not valid(lib) then return 'not done: Default__VehicleAbilitiesUtil not found' end
local ok, err = pcall(function() lib:SetWantsHarnessing(pawn, true) end)
return ok and ('pressed SetWantsHarnessing(' .. fname(pawn) .. ', true); cable child before: ' .. fname(holding)) or ('call failed: ' .. tostring(err))
