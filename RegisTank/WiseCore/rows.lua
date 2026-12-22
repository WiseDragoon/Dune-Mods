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

local WELD = ' Use a Welding Torch to attach the '

-- One part: `about` is the game's own description, without the "[DEPRECATED]" it starts with. `card` is its stats card, one of those the
-- other vehicles' parts have: the tank's have none (Scripts/cards.lua replaces a line on three of them).
local function part(p)
    return { tables = { ITEMS }, row = p.row, from = p.from, values = { bIsDeprecated = false },
        text = { ['StaticData.Name'] = p.name, ['StaticData.LongDesc'] = p.about, ['StaticData.ShortDesc'] = p.short },
        objects = p.card and { ['StaticData.InfoCard'] = '/Game/Dune/GUI/Data/InfoCardData/Items/DA_Vehicle_Module_' .. p.card .. '.DA_Vehicle_Module_' .. p.card },
        tags = { ['StaticData.ItemTags'] = { p.tag } }, soft = p.soft }
end

-- The flamethrower: how far it reaches and the flame's radius there, in cm (the game's: 2000 and 130). The game makes a cone of these two
-- numbers, draws the flame along it and burns what has a point inside it. The tank's own cone is 3.7 degrees to each side, so thin that it
-- hits like a gun. The hand-held flamethrower's 8.5 (800 and 120) was still too small an area for the user: this is twice as wide, 16.7.
local REACH = 5000
local FLAME = REACH * 2 * 120 / 800
-- The game has a second cone, for frightening, and drops every target outside it before it looks at the flame's: whatever the flame's width,
-- nobody beyond this one burns. It is this radius over the reach plus this radius. The game's 100 over 5100 left 1.1 degrees, 30 cm to each
-- side 15 m away. So: just wide enough to cover the flame, rounded up to whole meters.
local SCARE = math.ceil(FLAME * REACH / (REACH - FLAME) / 100) * 100

return {
    part { row = 'TankChassis_6', name = 'Regis Tank Chassis', tag = BASE, card = 'Chassis',
        about = 'The chassis is the starting point for assembling vehicles as it provides the base framework to which all other components are '
            .. 'attached. Use a Welding Torch to place the Tank chassis.' },
    part { row = 'TankHull_6', name = 'Regis Tank Hull', tag = BASE, card = 'Hull',
        about = "Armored Hull for the Tank. A gunner's seat and two passenger seats." .. WELD .. 'hull to a Tank Chassis.' },
    part { row = 'TankHullFront_6', name = 'Regis Tank Cockpit', tag = BASE, card = 'Hull',
        about = "Enclosed cockpit for the Tank. Includes a driver's seat." .. WELD .. 'cockpit to a Tank Hull.' },
    part { row = 'TankEngine_6', name = 'Regis Tank Engine', tag = BASE, card = 'Engine_Sandcrawler',
        about = 'Defines the acceleration and maximum speed of a Tank.' .. WELD .. 'engine to a Tank Chassis.' },
    part { row = 'TankGenerator_6', name = 'Regis Tank Power Supply Unit', tag = BASE, from = 'D_TankGenerator_6', card = 'Generator_Sandcrawler',
        about = 'Defines the power efficiency and manages the heat dissipation of a Tank.' .. WELD .. 'PSU to a Tank Chassis.' },
    part { row = 'TankLocomotion_6', name = 'Regis Tank Tread', tag = BASE, from = 'D_TankLocomotion_6', card = 'Locomotion_Ground',
        about = 'Defines the grip of the Tank.' .. WELD .. 'treads to a Tank Chassis. All attached treads must be of the same type.' },
    part { row = 'TankFire_6', name = 'Regis Tank Flamethrower', tag = EXTRA, card = 'Utility_Weapon',
        about = 'Adds a flamethrower to a Tank.' .. WELD .. 'flamethrower to a Tank Hull.' },
    -- (the game has no description of the shield, and its row has the boost's picture)
    part { row = 'TankChoamShield', name = 'Regis Tank Shield', tag = EXTRA, from = 'D_TankChoamShield', card = 'Hull_Optional',
        short = 'Adds a shield ability to the Tank.',
        about = 'Adds a shield ability to the Tank. Tap the ability key to switch the shield on or off, hold it to recharge.' .. WELD .. 'shield to a Tank Hull.',
        soft = { RenderedIcon = icon('T_UI_IconVehCH4MGCShieldR_D') } },
    -- what the driver switches the shield on with: every vehicle ability the game uses has this tag, this one lost it (and has the boost's
    -- pictures and texts)
    part { row = 'VehicleShieldAbility', name = 'Vehicle Shield', tag = 'Items.Abilities.Vehicle', from = 'D_VehicleShieldAbility',
        short = "Switches the Tank's shield on and off.", about = "Tap to switch the Tank's shield on or off, hold to recharge it.",
        soft = { Icon = icon('T_UI_IconVehCH4MGCShield_D'), RenderedIcon = icon('T_UI_IconVehCH4MGCShieldR_D') } },
    { tables = { '/Game/Dune/Weapons/CDT_WeaponsAndMods.CDT_WeaponsAndMods', '/Game/Dune/Weapons/DT_WeaponsAndMods_Vehicle.DT_WeaponsAndMods_Vehicle' },
        row = 'TankChoam_Flamethrower_Frame',
        values = {
            ['StaticWeaponData.m_MaximumRange'] = REACH, ['StaticWeaponData.m_EffectiveRange'] = REACH, ['StaticWeaponData.m_FlameRadius'] = FLAME,
            ['StaticWeaponData.m_FlameIntimidationRadius'] = SCARE,
            ['StaticWeaponData.m_AimAssistFrictionRange'] = REACH, ['StaticWeaponData.m_AimAssistRotationRange'] = REACH,
        } },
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
            ['m_AudioEvents.m_ShieldDepleted'] = shield('Break'),
        },
    },
    -- the game's tank category (icon, name, filter), back in the Advanced Vehicle Fabricator's bar beside the Sandcrawler's
    {
        asset = CATEGORIES .. 'DA_AdvVehiclesCategoryTree.DA_AdvVehiclesCategoryTree',
        lists = { SubCategories = { add = CATEGORIES .. 'Categories/DA_Category_Tank.DA_Category_Tank',
            after = CATEGORIES .. 'Categories/DA_Category_Sandcrawler.DA_Category_Sandcrawler' } },
    },
}
