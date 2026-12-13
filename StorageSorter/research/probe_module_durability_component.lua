-- Research probe (DevBridge, READS ONLY), 2026-12-08: the game's module-durability component of a parked vehicle, through
-- VehicleModuleDurabilityComponent_BlueprintAcessLibrary:FglGetVehicleModuleDurabilityComponent(world, entityId, out), the same
-- kind of accessor as the fuel cells' FglGetFuelContainerComponent. Header: local CLASS = 'Sandbike'. Prints the parameter layout and
-- the raw bytes of the output (hex + float view) so the layout can be worked out. Nothing is written.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
local ok, why = game.init(N)
if not ok then return 'init failed: ' .. tostring(why) end
local pc, pawn = game.player()
local veh
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if v:IsValid() and v:GetClass():GetFName():ToString():find(CLASS or 'Sandbike', 1, true) then veh = v end
end
if not veh then return 'no vehicle' end
local id = veh.EntityId.m_Id
local lib = StaticFindObject('/Script/DuneSandbox.Default__VehicleModuleDurabilityComponent_BlueprintAcessLibrary')
local fn = StaticFindObject('/Script/DuneSandbox.VehicleModuleDurabilityComponent_BlueprintAcessLibrary:FglGetVehicleModuleDurabilityComponent')
if not (lib and fn) then return 'no accessor' end
local params = N.params(fn)
local out = {}
for name, p in pairs(params) do out[#out + 1] = string.format('param %-40s offset %-3d size %-3d input %s kind %s', name, p.offset, p.size, tostring(p.input), tostring(p.kind)) end
table.sort(out)
local raw, why2 = N.call(lib, fn, { WorldContextObject = N.ptr(pawn), InEntityId = string.pack('<i8', id) })
if not raw then out[#out + 1] = 'call failed: ' .. tostring(why2) return table.concat(out, '\n') end
out[#out + 1] = string.format('vehicle entity %d; return value %d', id, N.u8(raw, params.ReturnValue.offset))
local o = params.OutVehicleModuleDurabilityComponent
for at = o.offset, o.offset + o.size - 1, 8 do
    local u = N.u64(raw, at)
    out[#out + 1] = string.format('+%-3d %016x  floats %.5f %.5f  ints %d %d', at - o.offset, u, N.f32(raw, at), N.f32(raw, at + 4), N.i32(raw, at), N.i32(raw, at + 4))
end
return table.concat(out, '\n')
