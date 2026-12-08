-- Research probe (DevBridge, reflection only), 2026-12-08: the fields of the inventory delete and split actions.
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
local out = {}
for _, cn in ipairs({ 'InventoryActionDeleteItem', 'InventoryActionSplitItem', 'InventoryActionBase' }) do
    local c = StaticFindObject('/Script/DuneSandbox.' .. cn)
    out[#out + 1] = '== ' .. cn .. ((c and c:IsValid()) and (' super ' .. c:GetSuperStruct():GetFName():ToString()) or ' NOT FOUND')
    if c and c:IsValid() then
        c:ForEachProperty(function(p)
            local kind, st = N.kind(p)
            out[#out + 1] = string.format('   %-34s %-18s @%d%s', p:GetFName():ToString(), kind, p:GetOffset_Internal(), st and (' <' .. st:GetFName():ToString() .. '>') or '')
        end)
        c:ForEachFunction(function(f) out[#out + 1] = '   fn ' .. f:GetFName():ToString() end)
    end
end
return table.concat(out, '\n')
