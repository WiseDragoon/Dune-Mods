-- The tank's parts, for WiseCore's row files (format: WiseCore/Scripts/pieces.lua). The game ships them switched off: marked
-- deprecated, named "[DEPRECATED] ...", without the tag the welder looks for. The power supply unit and the tread are gone altogether,
-- with only a D_ copy left (research/regis_tank.md).
local ITEMS = '/Game/Dune/Systems/Items/CDT_BaseItems.CDT_BaseItems'
local WELDS_ON_THE_TANK = 'Items.Holsters.Deployables.VehicleBase.TankChoam'
local CATEGORIES = '/Game/Dune/GUI/Data/ItemCategories/'

-- The tank's own sounds were never shipped: its events play sounds that no sound bank of the game has. The Sandcrawler's instead, the
-- other heavy vehicle on treads.
local function sound(event)
    local name = 'AD_VEH_Sandcrawler_CHO_' .. event
    return '/Game/Dune/Audio/Events/AAA_NEW/Vehicles/VEH_Sandcrawler/VEH_Sandcrawler_CHO/' .. name .. '.' .. name
end

local function part(row, name, from)
    return { tables = { ITEMS }, row = row, from = from, values = { bIsDeprecated = false }, text = { ['StaticData.Name'] = name },
        tags = { ['StaticData.ItemTags'] = { WELDS_ON_THE_TANK } } }
end

return {
    part('TankChassis_6', 'Regis Tank Chassis'),
    part('TankHull_6', 'Regis Tank Hull'),
    part('TankHullFront_6', 'Regis Tank Cockpit'),
    part('TankEngine_6', 'Regis Tank Engine'),
    part('TankGenerator_6', 'Regis Tank Power Supply Unit', 'D_TankGenerator_6'),
    part('TankLocomotion_6', 'Regis Tank Tread', 'D_TankLocomotion_6'),
    {
        class = '/Game/Dune/Systems/Vehicles/Blueprints/GroundVehicles/BP_Tank_CHOAM.BP_Tank_CHOAM_C',
        -- the welder doesn't offer a deprecated vehicle, and the game deletes one when the world loads
        values = { m_bIsDeprecated = false },
        soft = {
            ['m_AudioEvents.m_EngineStart'] = sound('Engine_Start'),
            ['m_AudioEvents.m_EngineStop'] = sound('Engine_Stop'),
            ['m_AudioEvents.m_Engine'] = sound('Tires'), -- (the game's vehicles have their tread or wheel sound in this field)
            ['m_AudioEvents.m_Destruction'] = sound('Explode'),
        },
        objects = { ['m_AudioEvents.m_Impact'] = sound('Collide') },
    },
    -- the game's tank category (icon, name, filter), back in the Advanced Vehicle Fabricator's bar beside the Sandcrawler's
    {
        asset = CATEGORIES .. 'DA_AdvVehiclesCategoryTree.DA_AdvVehiclesCategoryTree',
        lists = { SubCategories = { add = CATEGORIES .. 'Categories/DA_Category_Tank.DA_Category_Tank',
            after = CATEGORIES .. 'Categories/DA_Category_Sandcrawler.DA_Category_Sandcrawler' } },
    },
}
