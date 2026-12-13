-- Research (DevBridge), 2026-12-08, WRITES: set a parked vehicle's module durability DIRECTLY in the vehicle actor's module array
-- (VehicleModuleInfo.RelativeDurability, float at +28 of the 96-byte record), then read it back through the game's own accessors.
-- Header: local CLASS, UID, RATIO, ANNOUNCE = 'Sandbike', 7, 0.5555, false. ANNOUNCE true also calls MulticastOnVehicleModuleRepaired(uid, ratio)
-- (what the game fires when a module comes back from broken) so the animation and HUD learn about it.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local veh
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if v:IsValid() and v:GetClass():GetFName():ToString():find(CLASS or 'Sandbike', 1, true) then veh = v end
end
if not veh then return 'no vehicle' end
local items = veh.m_VehicleModules.m_Items
local base = items:GetArrayDataAddress()
local at
for i = 1, items:GetArrayNum() do
    if items[i].UniqueID == UID then at = base + (i - 1) * 96 end
end
if not at then return 'no module with uid ' .. tostring(UID) end
local before = N.read(at + 28, 4)
local ok = N.write(at + 28, string.pack('<f', RATIO))
local out = { string.format('record at +28: before %.6f, wrote %.4f: %s', N.f32(before, 0), RATIO, tostring(ok)) }
for i = 1, items:GetArrayNum() do
    local m = items[i]
    if m.UniqueID == UID then out[#out + 1] = string.format('through the reflection: uid %d rel %.6f decayedMax %.4f', m.UniqueID, m.RelativeDurability, m.RelativeDecayedMaxDurability) end
end
local okInfo, info = pcall(function()
    local o = {}
    local ok2, r = veh:GetVehicleModuleInfo(UID, o)
    return o
end)
if okInfo and info and info.RelativeDurability then out[#out + 1] = string.format('through GetVehicleModuleInfo: rel %.6f', info.RelativeDurability) end
if ANNOUNCE then
    local okM, err = pcall(function() veh:MulticastOnVehicleModuleRepaired(UID, RATIO) end)
    out[#out + 1] = 'MulticastOnVehicleModuleRepaired: ' .. (okM and 'called' or tostring(err))
end
return table.concat(out, '\n')
