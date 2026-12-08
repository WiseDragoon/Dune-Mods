-- Research probe (DevBridge, reads only, one FGL getter call per vehicle), 2026-12-08: each parked vehicle's fuel as the
-- game's fuel container component holds it (the 56-byte wrapper, hex), and its modules as the vehicle lists them.
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
local SCRIPT = '/Script/DuneSandbox.'
local lib = StaticFindObject(SCRIPT .. 'Default__FuelContainerComponent_BlueprintAcessLibrary')
local fn = StaticFindObject(SCRIPT .. 'FuelContainerComponent_BlueprintAcessLibrary:FglGetFuelContainerComponent')
local has = StaticFindObject(SCRIPT .. 'FuelContainerComponent_BlueprintAcessLibrary:FglHasFuelContainerComponent')
local pc = FindFirstOf('DunePlayerController')
assert(lib:IsValid() and fn:IsValid() and has:IsValid() and pc:IsValid())
local P = N.params(fn)
print('Get params: out @' .. P.OutFuelContainerComponent.offset .. ' size ' .. P.OutFuelContainerComponent.size .. ' ret @' .. P.ReturnValue.offset)
local MODTYPES = {}
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if v:IsValid() then
        local id = v.EntityId.m_Id
        local rawHas = N.call(lib, has, { WorldContextObject = N.ptr(pc), InEntityId = N.pack(id) })
        local raw = N.call(lib, fn, { WorldContextObject = N.ptr(pc), InEntityId = N.pack(id) })
        local o = P.OutFuelContainerComponent.offset
        print(string.format('%-34s has=%s get=%s', v:GetClass():GetFName():ToString(),
            rawHas and tostring(N.u8(rawHas, 16)) or 'nil', raw and tostring(N.u8(raw, P.ReturnValue.offset)) or 'nil'))
        if raw then
            print('   wrapper hex: ' .. N.hex(raw:sub(o + 1, o + 56)))
            print(string.format('   current %.2f  capacity %.2f   (reflected copy @48)', N.f32(raw, o + 48), N.f32(raw, o + 52)))
            print(string.format('   floats @0x20: %.2f %.2f   @0x28: %.2f %.2f', N.f32(raw, o + 0x20), N.f32(raw, o + 0x24), N.f32(raw, o + 0x28), N.f32(raw, o + 0x2c)))
        end
    end
end
print('== modules of the sandbike and the buggy')
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    local cn = v:IsValid() and v:GetClass():GetFName():ToString() or ''
    if cn:find('Sandbike') or cn:find('Buggy') then
        print(cn)
        local mods = v:GetVehicleModules()
        for i = 1, #mods do
            local m = mods[i]
            local ok, line = pcall(function()
                return string.format('   uid %-4s row %-4s type %-3s maxDur %-8.1f rel %.3f decayedMaxRel %.3f welder %s', tostring(m.UniqueID), tostring(m.ModuleRowIdx),
                    tostring(m.ModuleType), m.MaxDurability, m.RelativeDurability, m.RelativeDecayedMaxDurability, tostring(m.m_CurrentWeldingPlayer:IsValid()))
            end)
            print(ok and line or ('   (unreadable: ' .. tostring(line) .. ')'))
        end
    end
end
return 'done'
