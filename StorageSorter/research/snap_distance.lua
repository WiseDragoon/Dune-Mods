-- Research probe (DevBridge, reads only), 2026-12-08: the player's distance to each loaded vehicle (cm) and every module
-- below 99.99% (type: relative), one line per vehicle. For the repair-from-a-distance test.
local pc = FindFirstOf('DunePlayerController')
local pawn = pc and pc:IsValid() and pc:K2_GetPawn()
if not (pawn and pawn:IsValid()) then return 'no pawn' end
local p = pawn:K2_GetActorLocation()
local out = { string.format('player at (%.0f, %.0f, %.0f)', p.X, p.Y, p.Z) }
local n = 0
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if v:IsValid() then
        n = n + 1
        local l = v:K2_GetActorLocation()
        local d = math.sqrt((l.X - p.X) ^ 2 + (l.Y - p.Y) ^ 2 + (l.Z - p.Z) ^ 2)
        local worn = {}
        local items = v.m_VehicleModules.m_Items
        for i = 1, items:GetArrayNum() do
            local m = items[i]
            if m.RelativeDurability < 0.9999 then worn[#worn + 1] = string.format('t%d:%.3f', m.ModuleType, m.RelativeDurability) end
        end
        out[#out + 1] = string.format('%-32s %7.1f m  worn: %s', v:GetClass():GetFName():ToString(), d / 100, #worn > 0 and table.concat(worn, ' ') or '-')
    end
end
out[#out + 1] = n .. ' vehicle(s) loaded'
return table.concat(out, '\n')
