-- Research probe (DevBridge, READS ONLY), 2026-12-08: is the seated vehicle's fuel readable, and from what? Every PlayerStatusWidget (m_CachedCurrentFuelPercentage)
-- and every VehicleHUDWidget (m_CachedCurrentFuel, m_CachedMaxFuel) that is not a class default, with its class, plus the vehicle the controller's pawn is.
local out = {}
local pc = FindFirstOf('PlayerController')
local pawn = pc and pc:K2_GetPawn()
out[#out + 1] = 'pawn: ' .. ((pawn and pawn:IsValid()) and pawn:GetClass():GetFName():ToString() or 'none')
local function read(o, name)
    local v
    pcall(function() v = o[name] end)
    if type(v) == 'number' then return string.format('%.4f', v) end
    return tostring(v)
end
for _, cls in ipairs({ 'PlayerStatusWidget', 'VehicleHUDWidget' }) do
    for _, w in ipairs(FindAllOf(cls) or {}) do
        if w:IsValid() and not w:GetFName():ToString():find('^Default__') then
            local line = string.format('%s %s:', cls, w:GetClass():GetFName():ToString())
            if cls == 'PlayerStatusWidget' then
                line = line .. ' m_CachedCurrentFuelPercentage=' .. read(w, 'm_CachedCurrentFuelPercentage')
            else
                line = line .. ' m_CachedCurrentFuel=' .. read(w, 'm_CachedCurrentFuel') .. ' m_CachedMaxFuel=' .. read(w, 'm_CachedMaxFuel')
            end
            local vis
            pcall(function() vis = w:IsVisible() end)
            out[#out + 1] = line .. ' visible=' .. tostring(vis)
        end
    end
end
return table.concat(out, '\n')
