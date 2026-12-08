-- Research probe (DevBridge, reads only), 2026-12-08: the world settings about fuel (UserServerCustomSettings, any property
-- whose name has Fuel, Efficiency or Vehicle) and the HUD's cached max fuel / current fuel / percentage.
local out = {}
local s = StaticFindObject('/Script/DuneSandbox.Default__UserServerCustomSettings')
if s and s:IsValid() then
    local c = s:GetClass()
    local n = 0
    while c and n < 6 do
        c:ForEachProperty(function(p)
            local name = p:GetFName():ToString()
            if name:find('Fuel') or name:find('Efficien') or name:find('Vehicle') or name:find('Burn') then
                local ok, v = pcall(function() return s[name] end)
                out[#out + 1] = string.format('  %s.%s = %s', c:GetFName():ToString(), name, ok and tostring(v) or '?')
            end
        end)
        c = c:GetSuperStruct() n = n + 1
    end
else
    out[#out + 1] = 'no UserServerCustomSettings'
end
for _, w in ipairs(FindAllOf('VehicleHUDWidget') or {}) do
    if w:IsValid() then
        local function g(k) local ok, v = pcall(function() return w[k] end) return ok and tostring(v) or '?' end
        out[#out + 1] = string.format('HUD %s current %s max %s', w:GetClass():GetFName():ToString(), g('m_CachedCurrentFuel'), g('m_CachedMaxFuel'))
    end
end
local pc = FindFirstOf('DunePlayerController')
out[#out + 1] = 'controlled pawn: ' .. pc:K2_GetPawn():GetClass():GetFName():ToString()
return table.concat(out, '\n')
