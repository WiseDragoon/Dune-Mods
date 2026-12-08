-- Research (DevBridge), 2026-12-08: passive log of the game's own refuel and repair calls while the user refuels and
-- repairs a vehicle by hand. Writes /tmp/.../vehicle_watch.log (Z: from the game). Hooks stay until
-- unwatch_vehicle_service.lua. Reads only: nothing is called, nothing changed.
local LOG = 'Z:/tmp/claude-1000/s/241320453777/scratchpad/vehicle_watch.log'
VS_WATCH = VS_WATCH or {}
for _, h in ipairs(VS_WATCH) do pcall(UnregisterHook, h[1], h[2], h[3]) end
VS_WATCH = {}
local function log(s)
    local f = io.open(LOG, 'a')
    if f then f:write(string.format('%s  %s\n', os.date('%H:%M:%S'), s)) f:close() end
end
local function who(p)
    local ok, s = pcall(function()
        local o = p:get()
        if not o:IsValid() then return 'invalid' end
        return o:GetClass():GetFName():ToString() .. ' id ' .. tostring(o.EntityId.m_Id)
    end)
    return ok and s or ('?' .. tostring(s))
end
local function rawval(p) local ok, v = pcall(function() return p:get() end) return ok and tostring(v) or '?' end
local D = '/Script/DuneSandbox.'
local specs = {
    { D .. 'DunePlayerController:ServerRefuelVehicle', function(self, v) log('ServerRefuelVehicle ' .. who(v)) end },
    { D .. 'DunePlayerController:ServerStartVehicleRepair', function(self, v, t) log('ServerStartVehicleRepair ' .. who(v) .. ' moduleType ' .. rawval(t)) end },
    { D .. 'DunePlayerController:ServerStopVehicleRepair', function(self, v, t) log('ServerStopVehicleRepair ' .. who(v) .. ' moduleType ' .. rawval(t)) end },
    { D .. 'DuneVehicle:MulticastOnVehicleModuleRepaired', function(self, a, b) log('MulticastOnVehicleModuleRepaired ' .. rawval(a) .. ' ' .. rawval(b)) end },
    { D .. 'DuneVehicle:MulticastOnVehicleModuleBroken', function(self, a, b) log('MulticastOnVehicleModuleBroken ' .. rawval(a) .. ' ' .. rawval(b)) end },
    { D .. 'DuneVehicle:ClientSfxRefuel', function() log('ClientSfxRefuel') end },
}
for _, owner in ipairs({ 'DunePlayerController', 'DunePlayerCharacter', 'DuneCharacter', 'DunePlayerState' }) do
    for _, fn in ipairs({ 'ClientOnPartialVehicleRefuelFinished', 'ClientOnItemRepaired', 'OnVehicleRefuelNewStatus', 'OnVehicleRefuelNoMaterial', 'OnVehicleRefuelAlreadyFull', 'ServerSetWeldingTorchMode' }) do
        local f = StaticFindObject(D .. owner .. ':' .. fn)
        if f and f:IsValid() then
            specs[#specs + 1] = { D .. owner .. ':' .. fn, function(self, a, b, c) log(owner .. ':' .. fn .. ' ' .. rawval(a) .. ' ' .. rawval(b) .. ' ' .. rawval(c)) end }
        end
    end
end
local n = 0
for _, s in ipairs(specs) do
    local ok, pre, post = pcall(RegisterHook, s[1], s[2])
    if ok then VS_WATCH[#VS_WATCH + 1] = { s[1], pre, post } n = n + 1 else log('not hooked: ' .. s[1] .. ' (' .. tostring(pre) .. ')') end
end
log('watching ' .. n .. ' functions')
local names = {}
for _, h in ipairs(VS_WATCH) do names[#names + 1] = h[1]:match(':(.+)$') end
return 'hooked ' .. n .. ': ' .. table.concat(names, ', ')
