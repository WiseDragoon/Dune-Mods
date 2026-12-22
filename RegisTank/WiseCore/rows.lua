-- The tank's parts, for WiseCore's row files (format: WiseCore/Scripts/pieces.lua). The game ships them switched off: marked
-- deprecated, named "[DEPRECATED] ...", without the tag the welder looks for. The power supply unit, the tread and the shield are gone
-- altogether, with only a D_ copy left (research/regis_tank.md).
local ITEMS = '/Game/Dune/Systems/Items/CDT_BaseItems.CDT_BaseItems'
local BASE, EXTRA = 'Items.Holsters.Deployables.VehicleBase.TankChoam', 'Items.Holsters.Deployables.VehicleExtra.TankChoam' -- (a weapon is an extra)
local CATEGORIES = '/Game/Dune/GUI/Data/ItemCategories/'

-- The tank's own sounds were never shipped: its events play sounds that no sound bank of the game has. The Sandcrawler's instead, the
-- other heavy vehicle on treads.
local function sound(event)
    local name = 'AD_VEH_Sandcrawler_CHO_' .. event
    return '/Game/Dune/Audio/Events/AAA_NEW/Vehicles/VEH_Sandcrawler/VEH_Sandcrawler_CHO/' .. name .. '.' .. name
end

-- The tank flamethrower's two were never shipped either: the hand-held one's.
local function flame(event)
    local name = 'AD_WP_Gun_FlameThrower_' .. event
    return '/Game/Dune/Audio/Events/AAA_NEW/Weapons/WP_Guns/WP_FlameThrower/' .. name .. '.' .. name
end

-- The shield's two were never shipped: the personal shield's.
local function shield(event)
    local name = 'AD_GAD_Shields_Characters_' .. event
    return '/Game/Dune/Audio/Events/AAA_NEW/ToolsGadgets/GAD_Shields/GAD_Shields_Characters/' .. name .. '.' .. name
end

local function icon(name) return '/Game/Dune/GUI/Textures/Icons/Gameplay/Modules/' .. name .. '.' .. name end

local function part(row, name, tag, from, soft)
    return { tables = { ITEMS }, row = row, from = from, values = { bIsDeprecated = false }, text = { ['StaticData.Name'] = name },
        tags = { ['StaticData.ItemTags'] = { tag } }, soft = soft }
end

return {
    part('TankChassis_6', 'Regis Tank Chassis', BASE),
    part('TankHull_6', 'Regis Tank Hull', BASE),
    part('TankHullFront_6', 'Regis Tank Cockpit', BASE),
    part('TankEngine_6', 'Regis Tank Engine', BASE),
    part('TankGenerator_6', 'Regis Tank Power Supply Unit', BASE, 'D_TankGenerator_6'),
    part('TankLocomotion_6', 'Regis Tank Tread', BASE, 'D_TankLocomotion_6'),
    part('TankFire_6', 'Regis Tank Flamethrower', EXTRA),
    part('TankChoamShield', 'Regis Tank Shield', EXTRA, 'D_TankChoamShield', { RenderedIcon = icon('T_UI_IconVehCH4MGCShieldR_D') }), -- (the game's has the boost's)
    -- what the driver switches the shield on with: every vehicle ability the game uses has this tag, this one lost it (and has the boost's icons)
    part('VehicleShieldAbility', 'Vehicle Shield', 'Items.Abilities.Vehicle', 'D_VehicleShieldAbility',
        { Icon = icon('T_UI_IconVehCH4MGCShield_D'), RenderedIcon = icon('T_UI_IconVehCH4MGCShieldR_D') }),
    -- the welder: the shield goes where the boost and the storage do, one of the three
    { tables = { '/Game/Dune/Systems/Vehicles/DT_VehicleSchematics.DT_VehicleSchematics' }, row = 'Tank',
        ids = { ['m_CraftingSchematic.m_VehicleSlots'] = { list = 'm_ModuleList', add = 'TankChoamShield', with = 'TankBoost_6' } } },
    { tables = { '/Game/Dune/Audio/DT_WeaponModAudio.DT_WeaponModAudio' }, row = 'WP_Vehicle_Tank_Flamethrower',
        soft = { m_AudioEventOnFire = flame('Ignite'), m_AudioEventOnFireStop = flame('Shot_End') } },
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
        objects = {
            ['m_AudioEvents.m_Impact'] = sound('Collide'),
            ['m_AudioEvents.m_ShieldActivated'] = shield('Start'),
            ['m_AudioEvents.m_ShieldDeactivated'] = shield('Stop'),
        },
    },
    -- the game's tank category (icon, name, filter), back in the Advanced Vehicle Fabricator's bar beside the Sandcrawler's
    {
        asset = CATEGORIES .. 'DA_AdvVehiclesCategoryTree.DA_AdvVehiclesCategoryTree',
        lists = { SubCategories = { add = CATEGORIES .. 'Categories/DA_Category_Tank.DA_Category_Tank',
            after = CATEGORIES .. 'Categories/DA_Category_Sandcrawler.DA_Category_Sandcrawler' } },
    },
}
