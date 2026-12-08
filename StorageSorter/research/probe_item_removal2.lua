-- Research probe (DevBridge, reflection only), 2026-12-08: the template id struct and the reason enum of
-- DuneCharacter:RemoveItemAmountFromBackpackByTemplateId.
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
local out = {}
local st = StaticFindObject('/Script/DuneSandbox.ItemTemplateID')
out[#out + 1] = 'EItemTemplateID: ' .. tostring(StaticFindObject('/Script/DuneSandbox.EItemTemplateID'))
local f = StaticFindObject('/Script/DuneSandbox.DuneCharacter:RemoveItemAmountFromBackpackByTemplateId')
f:ForEachProperty(function(p)
    local kind, sub = N.kind(p)
    if sub then
        out[#out + 1] = p:GetFName():ToString() .. ' struct ' .. sub:GetFName():ToString() .. ' ' .. N.size(sub, 'struct') .. 'B'
        sub:ForEachProperty(function(q) out[#out + 1] = '   field ' .. q:GetFName():ToString() .. ' ' .. q:GetClass():GetFName():ToString() .. ' @' .. q:GetOffset_Internal() end)
    end
    if kind == 'EnumProperty' then
        local ok, e = pcall(function() return p:GetEnum() end)
        out[#out + 1] = p:GetFName():ToString() .. ' enum ' .. (ok and e and e:GetFName():ToString() or '?')
        if ok and e then
            pcall(function() e:ForEachName(function(name, value) out[#out + 1] = '   ' .. name:ToString() .. ' = ' .. tostring(value) end) end)
        end
    end
end)
return table.concat(out, '\n')
