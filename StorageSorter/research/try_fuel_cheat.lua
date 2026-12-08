-- Research (DevBridge), 2026-12-08, WRITES: DuneCheatManager:SetVehicleFuelPercentage(FuelPercentage), which acts on the
-- vehicle the controller sits in. Header: local PCT = <value>. Refuses unless the controlled pawn is a vehicle.
local pc = FindFirstOf('DunePlayerController')
local pawn = pc:K2_GetPawn()
if not pawn:GetClass():GetFName():ToString():find('BP_', 1, true) or pawn:GetClass():GetFName():ToString():find('Character') then return 'not in a vehicle' end
local cm = StaticConstructObject(StaticFindObject('/Script/DuneSandbox.DuneCheatManager'), pc)
local ok, err = pcall(function() cm:SetVehicleFuelPercentage(PCT) end)
return pawn:GetClass():GetFName():ToString() .. ': set ' .. tostring(PCT) .. ': ' .. (ok and 'called' or tostring(err))
