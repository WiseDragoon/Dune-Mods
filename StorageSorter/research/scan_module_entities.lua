-- Research probe (DevBridge, READS ONLY), 2026-12-08: do entity ids near a vehicle's own id belong to its modules? For ids vehicle +- SPAN, asks
-- FglGetVehicleModuleComponent and FglGetVehicleModuleDurabilityComponent (return 0 = the entity has it). Header: local CLASS, SPAN = 'Sandbike', 80
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local pc = FindFirstOf('DunePlayerController')
local pawn = pc and pc:K2_GetPawn()
local veh
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if v:IsValid() and v:GetClass():GetFName():ToString():find(CLASS or 'Sandbike', 1, true) then veh = v end
end
if not (veh and pawn) then return 'no vehicle or pawn' end
local base = veh.EntityId.m_Id
local function accessor(name)
    local lib = StaticFindObject('/Script/DuneSandbox.Default__' .. name .. '_BlueprintAcessLibrary')
    local fn = StaticFindObject('/Script/DuneSandbox.' .. name .. '_BlueprintAcessLibrary:FglGet' .. name)
    return lib, fn, fn and N.params(fn)
end
local A = {}
for _, name in ipairs({ 'VehicleModuleComponent', 'VehicleModuleDurabilityComponent', 'ItemStackAndDurabilityComponent' }) do
    local lib, fn, params = accessor(name)
    if lib and fn then A[#A + 1] = { name = name, lib = lib, fn = fn, params = params } end
end
local out = { 'vehicle entity ' .. string.format('%016x', base & 0xffffffffffffffff) }
for d = -(SPAN or 80), (SPAN or 80) do
    local id = base + d
    local hits = {}
    for _, a in ipairs(A) do
        local raw = N.call(a.lib, a.fn, { WorldContextObject = N.ptr(pawn), InEntityId = string.pack('<i8', id) })
        if raw and N.u8(raw, a.params.ReturnValue.offset) == 0 then hits[#hits + 1] = a.name:gsub('Component', '') end
    end
    if #hits > 0 then out[#out + 1] = string.format('%+4d  %016x  %s', d, id & 0xffffffffffffffff, table.concat(hits, ', ')) end
end
return table.concat(out, '\n')
