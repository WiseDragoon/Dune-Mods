-- Research probe (DevBridge, reads only), 2026-12-08, for refuelling and repairing parked vehicles:
-- the player controller's refuel and repair RPCs with their parameters, the vehicle class's fuel, durability, module
-- members, the cheat manager's fuel and durability cheats.
local function dumpFn(cls, name)
    local f = StaticFindObject('/Script/DuneSandbox.' .. cls .. ':' .. name)
    if not (f and f:IsValid()) then print('   (no ' .. cls .. ':' .. name .. ')') return end
    print('   fn ' .. cls .. ':' .. name)
    f:ForEachProperty(function(p)
        print(string.format('      param %-34s %-22s @%d', p:GetFName():ToString(), p:GetClass():GetFName():ToString(), p:GetOffset_Internal()))
    end)
end
for _, n in ipairs({ 'ServerRefuelVehicle', 'ServerStartVehicleRepair', 'ServerStopVehicleRepair', 'ClientOnPartialVehicleRefuelFinished' }) do
    dumpFn('DunePlayerController', n)
end
for _, n in ipairs({ 'SetVehicleFuelPercentage', 'SetVehicleModuleRelativeDurability' }) do dumpFn('DuneCheatManager', n) end

local function listMembers(path, pat)
    local c = StaticFindObject(path)
    if not (c and c:IsValid()) then print('(no ' .. path .. ')') return end
    print('== ' .. path .. '  super ' .. c:GetSuperStruct():GetFName():ToString())
    c:ForEachProperty(function(p)
        local n = p:GetFName():ToString()
        if n:lower():find(pat) then
            print(string.format('   prop %-44s %-22s @%d', n, p:GetClass():GetFName():ToString(), p:GetOffset_Internal()))
        end
    end)
    c:ForEachFunction(function(f)
        local n = f:GetFName():ToString()
        if n:lower():find(pat) then print('   fn ' .. n) end
    end)
end
local pat = 'fuel|durab|repair|module|health|wreck|broken|damage'
local function has(n) for w in pat:gmatch('[^|]+') do if n:lower():find(w, 1, true) then return true end end end
for _, path in ipairs({ '/Script/DuneSandbox.DuneVehicle', '/Script/DuneSandbox.DuneWheeledVehicle' }) do
    local c = StaticFindObject(path)
    if c and c:IsValid() then
        print('== ' .. path .. '  super ' .. c:GetSuperStruct():GetFName():ToString())
        c:ForEachProperty(function(p)
            local n = p:GetFName():ToString()
            if has(n) then print(string.format('   prop %-44s %-22s @%d', n, p:GetClass():GetFName():ToString(), p:GetOffset_Internal())) end
        end)
        c:ForEachFunction(function(f)
            local n = f:GetFName():ToString()
            if has(n) then print('   fn ' .. n) end
        end)
    end
end
-- the Fgl accessors for fuel and module durability (blueprint function library), with their parameters
for _, n in ipairs({ 'FglGetFuelContainerComponent', 'FglSetFuelContainerComponent', 'FglGetFuelContainerStats',
    'FglGetVehicleModuleDurabilityComponent', 'FglSetVehicleModuleDurabilityComponent', 'FglGetVehicleModuleComponent' }) do
    local found = false
    for _, lib in ipairs({ 'FglBlueprintFunctionLibrary', 'FglComponentsBlueprintLibrary' }) do
        local f = StaticFindObject('/Script/DuneSandbox.' .. lib .. ':' .. n)
        if f and f:IsValid() then found = true; dumpFn(lib, n) break end
    end
    if not found then print('   (' .. n .. ' not in the two guessed libraries)') end
end
return 'done'
