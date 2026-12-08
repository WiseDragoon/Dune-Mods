-- Research probe (DevBridge, reads only), 2026-12-08: the player character's attribute set values that matter for repairing
-- and refuelling vehicles (the perks' effect): everything named like repair / durab / deteriorat / vehicle / fuel / recover,
-- with base and current value, plus the class's own name list size. No pawn calls (the user is driving).
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
local out = {}
local pats = { 'repair', 'durab', 'deteriorat', 'fuel', 'recover', 'vehicle' }
local function wanted(n) n = n:lower() for _, p in ipairs(pats) do if n:find(p, 1, true) then return true end end end
for _, cn in ipairs({ 'DunePlayerCharacterAttributeSet', 'DuneCharacterAttributeSet', 'DuneVehicleAttributeSet' }) do
    local objs = FindAllOf(cn) or {}
    out[#out + 1] = '== ' .. cn .. ': ' .. #objs .. ' instance(s)'
    for i, o in ipairs(objs) do
        if o:IsValid() and o:GetFullName():find('DunePlayerCharacter_C', 1, true) then
            out[#out + 1] = '   [' .. i .. '] ' .. o:GetFullName():sub(1, 200)
            local c = o:GetClass()
            while c and c:IsValid() do
                c:ForEachProperty(function(p)
                    local pn = p:GetFName():ToString()
                    local kind, st = N.kind(p)
                    if kind == 'StructProperty' and st and st:GetFName():ToString() == 'GameplayAttributeData' and wanted(pn) then
                        local ok, line = pcall(function() local a = o[pn] return string.format('      %-52s base %-10s current %s', pn, tostring(a.BaseValue), tostring(a.CurrentValue)) end)
                        out[#out + 1] = ok and line or ('      ' .. pn .. ' unreadable: ' .. tostring(line))
                    end
                end)
                if c:GetFName():ToString() == 'AttributeSet' then break end
                c = c:GetSuperStruct()
            end
        end
    end
end
local f = io.open('Z:/tmp/claude-1000/s/241320453777/scratchpad/perks.txt', 'w')
f:write(table.concat(out, '\n'), '\n')
f:close()
return #out .. ' lines written'
