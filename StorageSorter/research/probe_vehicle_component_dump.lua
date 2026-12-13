-- Research probe (DevBridge, READS ONLY), 2026-12-08: raw bytes of the components a vehicle entity does have (header: local CLASS, LIBS =
-- 'Sandbike', { 'WheeledVehicleComponent', 'VehiclePowerComponent' }), as 8-byte words, marking words that look like item or entity ids (high dword 0x4dc3411b or 0x8b637f28).
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local pc = FindFirstOf('DunePlayerController')
local pawn = pc and pc:K2_GetPawn()
local veh
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if v:IsValid() and v:GetClass():GetFName():ToString():find(CLASS or 'Sandbike', 1, true) then veh = v end
end
if not (veh and pawn) then return 'no vehicle or pawn' end
local id = veh.EntityId.m_Id
local out = {}
for _, name in ipairs(LIBS) do
    local lib, fn
    ForEachUObject(function(o)
        if not fn and o:IsA('/Script/CoreUObject.Function') then
            local full = o:GetFullName()
            local mod = full:match('^Function (/Script/[%w_]+)%.' .. name .. '_BlueprintAcessLibrary:FglGet' .. name .. '$')
            if mod then fn = o lib = StaticFindObject(mod .. '.Default__' .. name .. '_BlueprintAcessLibrary') end
        end
    end)
    if lib and fn and lib:IsValid() and fn:IsValid() then
        local params = N.params(fn)
        local outName
        for k, p in pairs(params) do if not p.input and k ~= 'ReturnValue' then outName = k end end
        local raw = N.call(lib, fn, { WorldContextObject = N.ptr(pawn), InEntityId = string.pack('<i8', id) })
        local o = params[outName]
        out[#out + 1] = string.format('%s: out %s size %d, return %d', name, outName, o.size, N.u8(raw, params.ReturnValue.offset))
        local line = {}
        for at = o.offset, o.offset + o.size - 8, 8 do
            local u = N.u64(raw, at)
            if u ~= 0 then line[#line + 1] = string.format('+%d:%016x%s', at - o.offset, u, ((u >> 32) == 0x4dc3411b or (u >> 32) == 0x8b637f28) and '*' or '') end
        end
        out[#out + 1] = '  ' .. table.concat(line, ' ')
    else out[#out + 1] = name .. ': no accessor' end
end
return table.concat(out, '\n')
