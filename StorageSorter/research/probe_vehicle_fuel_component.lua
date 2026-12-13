-- Research probe (DevBridge, READS ONLY), 2026-12-08: does the vehicle's own entity id work with FglGetFuelContainerComponent
-- (a parked vehicle's fuel level)? Header: local CLASS = 'Sandbike'. Prints the return value and current / capacity.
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
local lib = StaticFindObject('/Script/DuneSandbox.Default__FuelContainerComponent_BlueprintAcessLibrary')
local fn = StaticFindObject('/Script/DuneSandbox.FuelContainerComponent_BlueprintAcessLibrary:FglGetFuelContainerComponent')
local params = N.params(fn)
local at = params.OutFuelContainerComponent.offset + 48
local raw, why2 = N.call(lib, fn, { WorldContextObject = N.ptr(pawn), InEntityId = string.pack('<i8', id) })
if not raw then return 'call failed: ' .. tostring(why2) end
local rv = N.u8(raw, params.ReturnValue.offset)
return string.format('vehicle entity %d: return value %d, current %.3f / capacity %.3f', id, rv, N.f32(raw, at), N.f32(raw, at + 4))
