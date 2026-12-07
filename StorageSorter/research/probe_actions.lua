-- Research probe (DevBridge, reads only): fields of the corpse-deposit and refuel actions, the deathstill class, and
-- functions of DeathstillPlaceable / FuelPoweredPlaceable.
for _, n in ipairs({ 'PlaceableActionDepositCorpse', 'PlaceableActionTotemRefuelGenerators',
    'PlaceableActionFuelPoweredPlaceableAddFromBackpack', 'DepositCorpseCondition', 'DeathstillPlaceable', 'FuelPoweredPlaceable' }) do
    local c = StaticFindObject('/Script/DuneSandbox.' .. n)
    print('== ' .. n .. '  super ' .. (c:GetSuperStruct():GetFName():ToString()))
    c:ForEachProperty(function(p)
        print(string.format('   %-40s %-24s @%d', p:GetFName():ToString(), p:GetClass():GetFName():ToString(), p:GetOffset_Internal()))
    end)
    c:ForEachFunction(function(f) print('   fn ' .. f:GetFName():ToString()) end)
end
return 'ok'
