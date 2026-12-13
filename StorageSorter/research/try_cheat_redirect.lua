-- Research (DevBridge), 2026-12-08, WRITES: the game's cheat DuneCheatManager:SetVehicleModuleRelativeDurability, which acts on the vehicle the
-- character sits in, redirected to a PARKED vehicle: the character's m_CurrentVehicleId (DuneCharacter) is set to the vehicle's entity id for
-- the one call and put back at once (restored even if the call fails). On foot only (refuses when the id is not 0 or someone sits there).
-- Header: local CLASS, VS_SET = 'Sandbike', { { uniqueId, ratio }, ... }
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local pc = FindFirstOf('DunePlayerController')
local pawn = pc and pc:K2_GetPawn()
if not (pawn and pawn:IsValid()) then return 'no pawn' end
local veh
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if v:IsValid() and v:GetClass():GetFName():ToString():find(CLASS or 'Sandbike', 1, true) then veh = v end
end
if not veh then return 'no vehicle of class ' .. tostring(CLASS) end
if #veh:GetSeatedCharacters() > 0 then return 'someone sits in it: not redirecting' end
local off
StaticFindObject('/Script/DuneSandbox.DuneCharacter'):ForEachProperty(function(p)
    if p:GetFName():ToString() == 'm_CurrentVehicleId' then off = p:GetOffset_Internal() end
end)
if not off then return 'no m_CurrentVehicleId' end
local addr = pawn:GetAddress() + off
local saved = N.read(addr, 8)
if not saved or N.u64(saved, 0) ~= 0 then return 'the character already has a vehicle id: not redirecting' end
local cm = StaticConstructObject(StaticFindObject('/Script/DuneSandbox.DuneCheatManager'), pc)
if not (cm and cm:IsValid()) then return 'no cheat manager' end
local out = {}
local wrote = N.write(addr, string.pack('<i8', veh.EntityId.m_Id))
if not wrote then return 'could not write the id' end
for _, s in ipairs(VS_SET) do
    local ok, err = pcall(function() cm:SetVehicleModuleRelativeDurability(s[1], s[2]) end)
    out[#out + 1] = string.format('set module %d to %.3f: %s', s[1], s[2], ok and 'called' or tostring(err))
end
N.write(addr, saved)
local back = N.read(addr, 8)
out[#out + 1] = 'character id restored: ' .. (back and N.u64(back, 0) == 0 and 'yes (0)' or 'NO, check it')
local items = veh.m_VehicleModules.m_Items
for i = 1, items:GetArrayNum() do
    local m = items[i]
    out[#out + 1] = string.format('uid %-3s type %-3s max %6.0f rel %.6f', tostring(m.UniqueID), tostring(m.ModuleType), m.MaxDurability, m.RelativeDurability)
end
return table.concat(out, '\n')
