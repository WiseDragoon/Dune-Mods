-- Research probe (DevBridge, READS ONLY), 2026-12-08: which game-layer components answer for the VEHICLE's own entity id.
-- Header: local CLASS = 'Sandbike'. Prints, per accessor library, the return value (0 = found) and the output size.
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
local out = { 'vehicle entity ' .. id }
local libs = {}
ForEachUObject(function(o)
    local n = o:GetFullName()
    local lib = n:match('^Function /Script/[%w_]+%.([%w_]+_BlueprintAcessLibrary):Fgl[Gg]et([%w_]+)$')
    if lib and (n:find('Vehicle', 1, true) or n:find('Fuel', 1, true) or n:find('Durab', 1, true)) then libs[#libs + 1] = { path = n:gsub('^Function ', ''), name = n } end
end)
table.sort(libs, function(a, b) return a.path < b.path end)
for _, l in ipairs(libs) do
    local libName, fnName = l.path:match('%.([%w_]+):(Fgl[%w_]+)$')
    local fn = StaticFindObject(l.path)
    local lib = StaticFindObject('/Script/DuneSandbox.Default__' .. libName)
    if fn and lib then
        local ok, raw, params = pcall(function() return N.call(lib, fn, { WorldContextObject = N.ptr(pawn), InEntityId = string.pack('<i8', id) }) end)
        local params2 = N.params(fn)
        if ok and raw and params2 and params2.ReturnValue then
            out[#out + 1] = string.format('%-72s return %d', fnName .. ' (' .. libName:gsub('_BlueprintAcessLibrary', '') .. ')', N.u8(raw, params2.ReturnValue.offset))
        else out[#out + 1] = fnName .. ': call failed' end
    end
end
return table.concat(out, '\n')
