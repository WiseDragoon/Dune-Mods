-- Research (DevBridge), 2026-12-08, WRITES: the game's own debug cheat DuneCheatManager:SetVehicleModuleRelativeDurability(
-- InModuleId, RelativeDurability), which acts on the vehicle the player sits in, to wear a parked-test sandbike's modules to
-- exact levels. VS_SET = { { id, ratio }, ... }; CLASS (optional header local, default 'Sandbike') picks the vehicle by class name.
-- Refuses unless someone sits in it. Prints the modules after.
local pc = FindFirstOf('DunePlayerController')
if not (pc and pc:IsValid()) then return 'no player controller' end
local bike
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if v:IsValid() and v:GetClass():GetFName():ToString():find(CLASS or 'Sandbike', 1, true) then bike = v end
end
if not bike then return 'no vehicle of class ' .. (CLASS or 'Sandbike') end
local seated = bike:GetSeatedCharacters()
if not (seated and #seated > 0) then return 'nobody sits in it: not calling the cheat' end
local cmClass = StaticFindObject('/Script/DuneSandbox.DuneCheatManager')
local cm = StaticConstructObject(cmClass, pc)
if not (cm and cm:IsValid()) then return 'no cheat manager' end
local out = {}
for _, s in ipairs(VS_SET or {}) do
    local ok, err = pcall(function() cm:SetVehicleModuleRelativeDurability(s[1], s[2]) end)
    out[#out + 1] = string.format('set module %d to %.3f: %s', s[1], s[2], ok and 'called' or tostring(err))
end
local items = bike.m_VehicleModules.m_Items
for i = 1, items:GetArrayNum() do
    local m = items[i]
    out[#out + 1] = string.format('uid %-3s type %-3s max %6.0f rel %.6f', tostring(m.UniqueID), tostring(m.ModuleType), m.MaxDurability, m.RelativeDurability)
end
return table.concat(out, '\n')
