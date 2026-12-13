-- Research probe (DevBridge, READS ONLY), 2026-12-08: the raw 96 bytes of every VehicleModuleInfo of a vehicle, as 8-byte words, to find an
-- entity or item id stored in the record (the module-durability accessor wants an entity id). Header: local CLASS = 'Sandbike'.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local veh
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if v:IsValid() and v:GetClass():GetFName():ToString():find(CLASS or 'Sandbike', 1, true) then veh = v end
end
if not veh then return 'no vehicle' end
local items = veh.m_VehicleModules.m_Items
local out = {}
local okA, base = pcall(function() return items:GetArrayDataAddress() end)
if not (okA and base) then return 'no GetArrayDataAddress: ' .. tostring(base) end
for i = 1, math.min(items:GetArrayNum(), 4) do
    local m = items[i]
    local b = N.read(base + (i - 1) * 96, 96)
    local words = {}
    for at = 0, 88, 8 do words[#words + 1] = string.format('+%d:%016x', at, N.u64(b, at)) end
    out[#out + 1] = 'uid ' .. tostring(m.UniqueID) .. ' type ' .. tostring(m.ModuleType) .. '  ' .. table.concat(words, ' ')
end
return table.concat(out, '\n')
