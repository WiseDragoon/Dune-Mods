-- Research probe (DevBridge, reads only), 2026-12-08: the vehicles' fuel through the plain FuelContainerStats accessor,
-- and the module list fields, one compact line each.
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
local SCRIPT = '/Script/DuneSandbox.'
local L = 'FuelContainerStats_BlueprintAcessLibrary'
local lib = StaticFindObject(SCRIPT .. 'Default__' .. L)
local get = StaticFindObject(SCRIPT .. L .. ':FglGetFuelContainerStats')
local has = StaticFindObject(SCRIPT .. L .. ':FglHasFuelContainerStats')
local pc = FindFirstOf('DunePlayerController')
local P = N.params(get)
local out = {}
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if v:IsValid() then
        local id = v.EntityId.m_Id
        local rh = N.call(lib, has, { WorldContextObject = N.ptr(pc), InEntityId = N.pack(id) })
        local rg = N.call(lib, get, { WorldContextObject = N.ptr(pc), InEntityId = N.pack(id) })
        local o = P.OutFuelContainerStats.offset
        out[#out + 1] = string.format('%-32s has=%s get=%s  current %.1f / capacity %.1f  (%s)', v:GetClass():GetFName():ToString(),
            rh and N.u8(rh, 16) or 'nil', rg and N.u8(rg, P.ReturnValue.offset) or 'nil', rg and N.f32(rg, o) or -1, rg and N.f32(rg, o + 4) or -1,
            rg and N.hex(rg:sub(o + 1, o + 8)) or '')
    end
end
print(table.concat(out, '\n'))
local lines = {}
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    local cn = v:IsValid() and v:GetClass():GetFName():ToString() or ''
    if cn:find('Sandbike') or cn:find('Buggy') then
        local mods = v:GetVehicleModules()
        local parts = {}
        for i = 1, #mods do
            local m = mods[i]
            local function f(k) local ok, x = pcall(function() return m[k] end) return ok and x or '?' end
            parts[#parts + 1] = string.format('[uid %s type %s max %s rel %s dec %s]', tostring(f('UniqueID')), tostring(f('ModuleType')), tostring(f('MaxDurability')),
                tostring(f('RelativeDurability')), tostring(f('RelativeDecayedMaxDurability')))
        end
        lines[#lines + 1] = cn .. ': ' .. table.concat(parts, ' ')
    end
end
print(table.concat(lines, '\n'))
return 'done'
