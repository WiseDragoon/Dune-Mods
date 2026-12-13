-- Research probe (DevBridge, reads only), 2026-12-08: the per-item fuel component of the Large Vehicle Fuel Cell in the backpack.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
local ok, why = game.init(N)
if not ok then return 'init failed: ' .. tostring(why) end
local pc, pawn = game.player()
local out = {}
local function try(libName, fname, outName)
    local lib = StaticFindObject('/Script/DuneSandbox.Default__' .. libName)
    local fn = StaticFindObject('/Script/DuneSandbox.' .. libName .. ':' .. fname)
    if not (lib and fn) then out[#out + 1] = fname .. ' not found' return end
    local params = N.params(fn)
    local desc = {}
    for k, v in pairs(params) do desc[#desc + 1] = k .. '@' .. v.offset .. '/' .. v.size end
    out[#out + 1] = fname .. ' params ' .. table.concat(desc, ' ')
    fn:ForEachProperty(function(p)
        local k, st = N.kind(p)
        if st then
            out[#out + 1] = '   ' .. p:GetFName():ToString() .. ' <' .. st:GetFName():ToString() .. '> ' .. N.size(st, 'struct') .. 'B'
            st:ForEachProperty(function(q) local k2, st2 = N.kind(q) out[#out + 1] = '      ' .. q:GetFName():ToString() .. ' ' .. k2 .. ' @' .. q:GetOffset_Internal() .. (st2 and (' <' .. st2:GetFName():ToString() .. '>') or '') end)
        end
    end)
    for _, inv in ipairs(FindAllOf('ItemInventory') or {}) do
        local n = inv:IsValid() and inv:GetFullName() or ''
        if n:find(pawn:GetFName():ToString(), 1, true) and n:find('BackpackInventory', 1, true) then
            for _, it in ipairs(game.items(pawn, inv) or {}) do
                if it.template:find('Fuel') or it.template:lower():find('canister') then
                    local raw = N.call(lib, fn, { WorldContextObject = N.ptr(pawn), InEntityId = N.pack(it.id) })
                    if raw then
                        local bytes = {}
                        local o = params[outName]
                        for i = 0, math.min(o.size, 64) - 1 do bytes[#bytes + 1] = string.format('%02x', raw:byte(o.offset + i + 1) or 0) end
                        out[#out + 1] = string.format('   item %x ret %s out: %s', it.id, tostring(N.u8(raw, params.ReturnValue.offset)), table.concat(bytes, ' '))
                    end
                end
            end
        end
    end
end
try('FuelContainerComponent_BlueprintAcessLibrary', 'FglGetFuelContainerComponent', 'OutFuelContainerComponent')
return table.concat(out, '\n')
