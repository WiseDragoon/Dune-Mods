-- Research (DevBridge), 2026-12-08, WRITES: the game's cheat DuneCheatManager:SetVehicleModuleRelativeDurability, which acts on the controller's
-- PAWN (seated, the pawn IS the vehicle), redirected to a PARKED vehicle: the controller's Pawn is set to the vehicle for the one call and put back
-- at once (restored even if the call fails). On foot only. Header: local CLASS, VS_SET = 'Sandbike', { { uniqueId, ratio }, ... }
local pc = FindFirstOf('DunePlayerController')
local char = pc and pc:K2_GetPawn()
if not (char and char:IsValid()) then return 'no pawn' end
if char:GetClass():GetFName():ToString() ~= 'BP_DunePlayerCharacter_C' then return 'the pawn is not the character (seated?): not redirecting' end
local veh
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if v:IsValid() and v:GetClass():GetFName():ToString():find(CLASS or 'Sandbike', 1, true) then veh = v end
end
if not veh then return 'no vehicle of class ' .. tostring(CLASS) end
if #veh:GetSeatedCharacters() > 0 then return 'someone sits in it: not redirecting' end
local cm = StaticConstructObject(StaticFindObject('/Script/DuneSandbox.DuneCheatManager'), pc)
if not (cm and cm:IsValid()) then return 'no cheat manager' end
local out = {}
local okSet = pcall(function() pc.Pawn = veh end)
local now = pc:K2_GetPawn()
out[#out + 1] = 'pawn set to the vehicle: ' .. tostring(okSet) .. ', K2_GetPawn now ' .. ((now and now:IsValid()) and now:GetClass():GetFName():ToString() or 'none')
for _, s in ipairs(VS_SET) do
    local ok, err = pcall(function() cm:SetVehicleModuleRelativeDurability(s[1], s[2]) end)
    out[#out + 1] = string.format('set module %d to %.4f: %s', s[1], s[2], ok and 'called' or tostring(err))
end
pcall(function() pc.Pawn = char end)
local back = pc:K2_GetPawn()
out[#out + 1] = 'pawn restored: ' .. ((back and back:IsValid() and back:GetAddress() == char:GetAddress()) and 'yes (the character)' or 'NO, CHECK IT')
local items = veh.m_VehicleModules.m_Items
for i = 1, items:GetArrayNum() do
    local m = items[i]
    out[#out + 1] = string.format('uid %-3s type %-3s max %6.0f rel %.6f', tostring(m.UniqueID), tostring(m.ModuleType), m.MaxDurability, m.RelativeDurability)
end
return table.concat(out, '\n')
