-- The tank's own stats cards. Its parts use other vehicles' cards (WiseCore/rows.lua): a card is a list of lines, and each line reads its
-- number from the tank's part. But some lines are made for one vehicle only, and say something wrong about the tank:
--   * engine: the Sandcrawler's top speed, worked out from the engine's power on a scale that ends far below the tank's
--   * power supply unit: the Sandcrawler's heat, the same way
--   * flamethrower and dart gun: the radius of a rocket's explosion, which flames and darts do not have
-- Those parts get a copy of their card with another line in that place, one that is true. The copies are taken from the game's cards as they
-- are, and the game's own stay as they are: the Sandcrawler and the launchers use them.
-- The two weapons' damage line read 0: a card takes a weapon's damage from the numbers of its explosion only. Their damage is written
-- there too, for the card alone: they have no explosion (m_bDealsRadialDamage is off, and the radius stays 0).
local ARMOR, SEATS = 'BP_VehicleModuleArmor', 'BP_VehicleHullSeats' -- (the hull's card has both lines)
local HULL = 'DA_Vehicle_Module_Hull'
local WEAPONS = { { row = 'TankChoam_Flamethrower_Frame', what = 'flamethrower' }, { row = 'C4GC_MainTurret_Frame_1', what = 'dart gun' },
    { row = 'TankDart_MainTurret_Unique_DmgIncrease_Frame_06', what = 'unique dart turret' } }
local CARDS = {
    { row = 'TankEngine_6', what = 'engine', wrong = 'BP_VehicleModuleGroundEngineMaxPowerSandcrawler', right = ARMOR },
    { row = 'TankGenerator_6', what = 'power supply unit', wrong = 'BP_VehicleGeneratorPowerToTempSandcrawler', right = ARMOR },
    { row = 'TankFire_6', what = 'flamethrower', wrong = 'BP_VehicleWeaponDamageOuterRadius', right = SEATS },
    { row = 'TankDart_6', what = 'dart gun', wrong = 'BP_VehicleWeaponDamageOuterRadius', right = SEATS },
    { row = 'TankEngine_Unique_Accelerate_06', what = 'unique engine', wrong = 'BP_VehicleModuleGroundEngineMaxPowerSandcrawler', right = ARMOR },
    { row = 'TankDart_Unique_DmgIncrease_06', what = 'unique dart turret', wrong = 'BP_VehicleWeaponDamageOuterRadius', right = SEATS },
}

-- A card's entry for a line, or nil.
local function line(card, name)
    local found
    card.m_BodyList:ForEach(function(_, e)
        local entry = e:get()
        if entry.DataClass:IsValid() and entry.DataClass:GetFName():ToString() == name .. 'InfoCardDataProvider_C' then found = entry end
    end)
    return found
end

-- `loaded(class, name)` finds a loaded game asset. Returns the steps, one per weapon and one per card: each says what it did, or nil.
return function(loaded)
    local steps = {}
    for _, w in ipairs(WEAPONS) do
        steps[#steps + 1] = function()
            local weapons = loaded('CompositeDataTable', 'CDT_WeaponsAndMods')
            local row = weapons and weapons:FindRow(w.row)
            if not row then return end
            local weapon = row.StaticWeaponData
            local explosion, damage = weapon.m_RadialDamageConfig, weapon.m_DamageValue
            if explosion.BaseDamage == damage then return end
            if weapon.m_bDealsRadialDamage or explosion.OuterRadius ~= 0 then error('the ' .. w.what .. ' has an explosion: its card stays as it is', 0) end
            explosion.BaseDamage = damage
            if weapon.m_RadialDamageConfig.BaseDamage ~= damage then error('the ' .. w.what .. '\'s card did not take its damage', 0) end
            return string.format('the %s\'s card shows its damage (%g)', w.what, damage)
        end
    end
    for _, c in ipairs(CARDS) do
        local own -- the part's card: nil until it is made, false when that failed (tried once)
        steps[#steps + 1] = function()
            if own == false then return end
            local items, hull = loaded('CompositeDataTable', 'CDT_BaseItems'), loaded('InfoCardDataAsset', HULL)
            local row = items and hull and items:FindRow(c.row)
            local now = row and row.StaticData.InfoCard
            if not (now and now:IsValid()) or own and now:GetAddress() == own:GetAddress() then return end -- (no card: WiseCore has not been here yet)
            if not own then
                own = false
                -- Kept alive for good (root set), like the tech entries: no file of the game holds it.
                local card = StaticConstructObject(now:GetClass(), now:GetOuter(), FName('DA_RegisTank_' .. c.row), EObjectFlags.RF_MarkAsRootSet,
                    0, false, false, now) -- (now: what it is a copy of)
                if not (card:IsValid() and card:HasAnyInternalFlags(EInternalObjectFlags.RootSet)) then error('the ' .. c.what .. '\'s card could not be kept alive', 0) end
                local wrong, right = line(card, c.wrong), line(hull, c.right)
                if not (wrong and right) then error('the ' .. c.what .. '\'s card is not the one this mod knows', 0) end
                wrong.DataClass, wrong.WidgetClass = right.DataClass, right.WidgetClass
                if line(card, c.wrong) or not line(card, c.right) then error('the ' .. c.what .. '\'s card did not take its line', 0) end
                own = card
            end
            row.StaticData.InfoCard = own
            return 'the ' .. c.what .. ' has its own stats card'
        end
    end
    return steps
end
