-- Research probe (DevBridge, reflection only), 2026-12-08: ways to consume N items of a template: the character's
-- RemoveItemAmountFromBackpackByTemplateId (parameters) and the cheat managers' item functions.
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
local D = '/Script/DuneSandbox.'
local out = {}
local function params(f)
    f:ForEachProperty(function(p)
        local kind, st = N.kind(p)
        out[#out + 1] = string.format('      %-30s %-18s @%d%s', p:GetFName():ToString(), kind, p:GetOffset_Internal(), st and (' <' .. st:GetFName():ToString() .. ' ' .. tostring(N.size(st, 'struct')) .. 'B>') or '')
    end)
end
for _, cn in ipairs({ 'DunePlayerCharacter', 'DuneCharacter', 'DunePlayerController' }) do
    local f = StaticFindObject(D .. cn .. ':RemoveItemAmountFromBackpackByTemplateId')
    out[#out + 1] = cn .. ':RemoveItemAmountFromBackpackByTemplateId ' .. ((f and f:IsValid()) and ('found, params ' .. N.size(f, 'params') .. 'B') or 'no')
    if f and f:IsValid() then params(f) end
end
local pat = { 'item', 'remove', 'delete', 'destroy', 'consume', 'spend', 'inventory' }
local function wanted(n) n = n:lower() for _, p in ipairs(pat) do if n:find(p, 1, true) then return true end end end
for _, cn in ipairs({ 'DuneCheatManager', 'InventoryCheatManager' }) do
    local c = StaticFindObject(D .. cn)
    out[#out + 1] = '== ' .. cn .. ((c and c:IsValid()) and '' or ' NOT FOUND')
    if c and c:IsValid() then
        c:ForEachFunction(function(f)
            local n = f:GetFName():ToString()
            if wanted(n) then
                out[#out + 1] = '   fn ' .. n
                params(f)
            end
        end)
    end
end
return table.concat(out, '\n')
