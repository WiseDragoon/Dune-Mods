-- Research (DevBridge), 2026-12-08, WRITES in modes start/stop: the repair RPCs on a vehicle picked by class name, to see
-- whether they work from a distance. Header: local CLASS, TYPE, MODE = 'TransportOrnithopter', 4, 'read'|'start'|'stop'
-- Always prints the distance (m), the module's relative durability and welder. Refuses while someone sits in the vehicle.
local pc = FindFirstOf('DunePlayerController')
local pawn = pc and pc:IsValid() and pc:K2_GetPawn()
if not (pawn and pawn:IsValid()) then return 'no player' end
local v, count
for _, o in ipairs(FindAllOf('DuneVehicle') or {}) do
    if o:IsValid() and o:GetClass():GetFName():ToString():find(CLASS, 1, true) then v = v or o count = (count or 0) + 1 end
end
if not v then return 'no vehicle of class ' .. CLASS end
local p, l = pawn:K2_GetActorLocation(), v:K2_GetActorLocation()
local d = math.sqrt((l.X - p.X) ^ 2 + (l.Y - p.Y) ^ 2 + (l.Z - p.Z) ^ 2) / 100
local function module()
    local items = v.m_VehicleModules.m_Items
    for i = 1, items:GetArrayNum() do
        local m = items[i]
        if m.ModuleType == TYPE then
            local w = m.m_CurrentWeldingPlayer
            return string.format('relative %.6f (max %.0f) welder %s', m.RelativeDurability, m.MaxDurability, tostring(w and w:IsValid() and w:GetFName():ToString() or 'none'))
        end
    end
    return 'no module of type ' .. TYPE
end
local out = string.format('%s (%d of that class) at %.1f m, type %d: %s', v:GetClass():GetFName():ToString(), count, d, TYPE, module())
if MODE == 'read' then return out end
local seated = v:GetSeatedCharacters()
if seated and #seated > 0 then return 'someone sits in it: not calling. ' .. out end
local ok, err = pcall(function()
    if MODE == 'start' then pc:ServerStartVehicleRepair(v, TYPE) else pc:ServerStopVehicleRepair(v, TYPE) end
end)
return MODE .. ' ' .. (ok and 'called' or tostring(err)) .. ' | ' .. out
