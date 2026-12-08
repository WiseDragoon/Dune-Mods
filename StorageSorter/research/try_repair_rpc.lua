-- Research (DevBridge), 2026-12-08, WRITES: calls the player controller's own repair RPCs on the sandbike from Lua, no torch.
-- Header lines set `local MODE = 'start' | 'stop'` and `local TYPE = <module type>`. Refuses while someone sits in the bike.
local pc = FindFirstOf('DunePlayerController')
if not (pc and pc:IsValid()) then return 'no player controller' end
local bike
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if v:IsValid() and v:GetClass():GetFName():ToString():find('Sandbike') then bike = v end
end
if not bike then return 'no sandbike' end
local seated = bike:GetSeatedCharacters()
if seated and #seated > 0 then return 'someone sits in the sandbike: not calling' end
local ok, err = pcall(function()
    if MODE == 'start' then pc:ServerStartVehicleRepair(bike, TYPE) else pc:ServerStopVehicleRepair(bike, TYPE) end
end)
return MODE .. ' type ' .. TYPE .. ': ' .. (ok and 'called' or tostring(err))
