-- DevBridge chunk (tools/bridge.sh GameTweaks/research/probe_vehicle_limit.lua): the vehicle limit's variables, read live.
-- Read-only. Written 2026-12-07 for the exe of 2026-12-05 (SHA-256 73b43146...); values the game starts with in brackets.
local K = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
local ok = false
if K ~= nil then local a, b = pcall(function() return K:IsValid() end) ok = a and b == true end
if not ok then return 'no KismetSystemLibrary yet' end
for _, row in ipairs({
    { 'Vehicle.MaxVehiclesPerPlayer', 10, 'the limit: "Vehicle limit reached 10/10"' },
    { 'Vehicle.MaxVehiclesWarning', 8, 'where the count notice turns from info to warning' },
    { 'Vehicle.MaxVehicles', -1, 'a cap on all vehicles (-1: none)' },
    { 'Vehicle.MaxActiveVehicles', -1, 'a cap on vehicles being driven (-1: none)' },
    { 'Vehicle.MaxVehiclesForSpawner', 400, 'a cap for the game\'s vehicle spawners' },
}) do
    print(string.format('%-32s %5s   [%d]  %s', row[1], tostring(K:GetConsoleVariableIntValue(row[1])), row[2], row[3]))
end
