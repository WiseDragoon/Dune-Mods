-- The tank's parts, for WiseCore's row files (format: WiseCore/Scripts/pieces.lua). The game ships them switched off: marked
-- deprecated, named "[DEPRECATED] ...", without the tag the welder looks for. The power supply unit, the tread and the shield are gone
-- altogether, with only a D_ copy left (research/regis_tank.md).
local ITEMS = '/Game/Dune/Systems/Items/CDT_BaseItems.CDT_BaseItems'
local WEAPONS = { '/Game/Dune/Weapons/CDT_WeaponsAndMods.CDT_WeaponsAndMods', '/Game/Dune/Weapons/DT_WeaponsAndMods_Vehicle.DT_WeaponsAndMods_Vehicle' }
local MODULES = { '/Game/Dune/Systems/Vehicles/CDT_BaseVehicleModules.CDT_BaseVehicleModules', '/Game/Dune/Systems/Vehicles/Modules/DT_Tank_Modules.DT_Tank_Modules' }
-- What an item has besides its row: its condition, and what the welder puts on the vehicle for it
local CONDITIONS, WELDED = '/Game/Dune/Systems/Items/DT_ItemTableWeapons.DT_ItemTableWeapons', '/Game/Dune/Systems/Items/DT_ItemTableBuildables.DT_ItemTableBuildables'
local PLACEABLES = { '/Game/Dune/Systems/Building/Data/CDT_PlaceableData.CDT_PlaceableData', '/Game/Dune/Systems/Building/Data/PlaceableData/DT_PlaceableData_Vehicle.DT_PlaceableData_Vehicle' }
local BASE, EXTRA = 'Items.Holsters.Deployables.VehicleBase.TankChoam', 'Items.Holsters.Deployables.VehicleExtra.TankChoam' -- (a weapon is an extra)
local UNIQUE = 'Rarity.Rare' -- (what the game's own unique parts and their schematics have)
local CATEGORIES = '/Game/Dune/GUI/Data/ItemCategories/'
local TECH = '/Game/Dune/Systems/TechKnowledge/Data/'

-- Most of the tank's own sounds were never shipped: its events play sounds that no sound bank of the game has. Others stand in for them.
local function event(folder, name) return '/Game/Dune/Audio/Events/AAA_NEW/' .. folder .. '/' .. name .. '.' .. name end
-- driving: the Sandcrawler's, the other heavy vehicle on treads
local function sound(what) return event('Vehicles/VEH_Sandcrawler/VEH_Sandcrawler_CHO', 'AD_VEH_Sandcrawler_CHO_' .. what) end
-- the booster: the buggy's (the Sandcrawler has none)
local function boost(what) return event('Vehicles/VEH_Buggy/VEH_Buggy_SMU', 'AD_VEH_Buggy_SMU_Boost_' .. what) end
-- its weapons: a hand-held one's
local function gun(which, what) return event('Weapons/WP_Guns/WP_' .. which, 'AD_WP_Gun_' .. which .. '_' .. what) end
-- the shield: the personal shield's
local function shield(what) return event('ToolsGadgets/GAD_Shields/GAD_Shields_Characters', 'AD_GAD_Shields_Characters_' .. what) end

local function icon(name) return '/Game/Dune/GUI/Textures/Icons/Gameplay/Modules/' .. name .. '.' .. name end

local WELD = ' Use a Welding Torch to attach the '

-- One part: `about` is the game's own description, without the "[DEPRECATED]" it starts with. `card` is its stats card, one of those the
-- other vehicles' parts have: the tank's have none (Scripts/cards.lua replaces a line on some of them). `welded` is the part in the welder,
-- which has a name of its own: that gets the item's too.
local names = {}
local function part(p)
    if p.welded then names[#names + 1] = { tables = PLACEABLES, row = p.welded, text = { m_DisplayName = p.name } } end
    return { tables = { ITEMS }, row = p.row, from = p.from, values = { bIsDeprecated = false },
        text = { ['StaticData.Name'] = p.name, ['StaticData.LongDesc'] = p.about, ['StaticData.ShortDesc'] = p.short },
        objects = p.card and { ['StaticData.InfoCard'] = '/Game/Dune/GUI/Data/InfoCardData/Items/DA_Vehicle_Module_' .. p.card .. '.DA_Vehicle_Module_' .. p.card },
        tags = { ['StaticData.ItemTags'] = { p.tag, p.rarity } }, soft = p.soft }
end

-- A unique part's schematic, switched off like the parts. It has a name and texts of its own. (Scripts/main.lua puts it on sale.)
local function schematic(row, kind)
    return { tables = { ITEMS }, row = row, values = { bIsDeprecated = false },
        tags = { ['StaticData.ItemTags'] = { 'Items.Schematics.Deployables.' .. kind, 'LootTier.6', UNIQUE } } }
end

-- The welder: a part goes where another one does.
local function weld(add, with)
    return { tables = { '/Game/Dune/Systems/Vehicles/DT_VehicleSchematics.DT_VehicleSchematics' }, row = 'Tank',
        ids = { ['m_CraftingSchematic.m_VehicleSlots'] = { list = 'm_ModuleList', add = add, with = with } } }
end

-- the flash of both dart guns, the game's own (a hand-held gun's points to the side on a tank)
local FLASH = '/Game/Dune/Effects/Vehicles/GroundVehicles/Tank/Niagara/NS_VFX_Veh_Tank_MGunMuzzleFlash_02.NS_VFX_Veh_Tank_MGunMuzzleFlash_02'

-- The flamethrower: how far it reaches and the flame's radius there, in cm (the game's: 2000 and 130). The game makes a cone of these two
-- numbers, draws the flame along it and burns what has a point inside it. A tenth of the reach: 1.5 m to each side of the aim 15 m away, so of
-- enemies 1 m apart it burns three, what the user asked for (three tenths burned seven).
local REACH = 5000
local FLAME = REACH // 10
-- The game has a second cone, for frightening, and drops every target outside it before it looks at the flame's: whatever the flame's width,
-- nobody beyond this one burns. It is this radius over the reach plus this radius. The game's 100 over 5100 left 1.1 degrees, 30 cm to each
-- side 15 m away. So: just wide enough to cover the flame, rounded up to whole meters.
local SCARE = -(-(FLAME * REACH / (REACH - FLAME)) // 100) * 100

local edits = {
    part { row = 'TankChassis_6', welded = 'TankChassisPlaceable_6', name = 'Regis Tank Chassis', tag = BASE, card = 'Chassis',
        about = 'The chassis is the starting point for assembling vehicles as it provides the base framework to which all other components are '
            .. 'attached. Use a Welding Torch to place the Tank chassis.' },
    part { row = 'TankHull_6', welded = 'TankHullPlaceable_6', name = 'Regis Tank Hull', tag = BASE, card = 'Hull',
        about = "Armored Hull for the Tank. A gunner's seat and two passenger seats." .. WELD .. 'hull to a Tank Chassis.' },
    part { row = 'TankHullFront_6', welded = 'TankHullFrontPlaceable_6', name = 'Regis Tank Cockpit', tag = BASE, card = 'Hull',
        about = "Enclosed cockpit for the Tank. Includes a driver's seat." .. WELD .. 'cockpit to a Tank Hull.' },
    -- As much protection from the cold as the other vehicles' insulated hulls give. The game adds it up over a vehicle's parts, for everyone in
    -- it: so only one part of the tank has it.
    { tables = MODULES, row = 'TankHullFront_6', values = { ['m_StaticData.AddedColdProtection'] = 35 } },
    part { row = 'TankEngine_6', welded = 'TankEnginePlaceable_6', name = 'Regis Tank Engine', tag = BASE, card = 'Engine_Sandcrawler',
        about = 'Defines the acceleration and maximum speed of a Tank.' .. WELD .. 'engine to a Tank Chassis.' },
    part { row = 'TankGenerator_6', welded = 'TankGeneratorPlaceable_6', name = 'Regis Tank Power Supply Unit', tag = BASE, from = 'D_TankGenerator_6', card = 'Generator_Sandcrawler',
        about = 'Defines the power efficiency and manages the heat dissipation of a Tank.' .. WELD .. 'PSU to a Tank Chassis.' },
    -- In the Polar Cap a vehicle runs only with a power supply unit of polar grade. The game has such units for the other vehicles, not for the
    -- tank: so the tank's own is one.
    { tables = MODULES, row = 'TankGenerator_6', values = { ['m_StaticData.m_bPolarGrade'] = true } },
    part { row = 'TankLocomotion_6', welded = 'TankLocomotionPlaceable_6', name = 'Regis Tank Tread', tag = BASE, from = 'D_TankLocomotion_6', card = 'Locomotion_Ground',
        about = 'Defines the grip of the Tank.' .. WELD .. 'treads to a Tank Chassis. All attached treads must be of the same type.' },
    part { row = 'TankFire_6', welded = 'TankFirePlaceable_6', name = 'Regis Tank Flamethrower', tag = EXTRA, card = 'Utility_Weapon',
        about = 'Adds a flamethrower to a Tank.' .. WELD .. 'flamethrower to a Tank Hull.' },
    -- (goes where the flamethrower does: a tank has one or the other)
    part { row = 'TankDart_6', welded = 'TankDartPlaceable_6', name = 'Regis Tank Dart Gun', tag = EXTRA, card = 'Utility_Weapon',
        about = 'Adds a projectile weapon to the Tank.' .. WELD .. 'dart gun to a Tank Hull.' },
    -- (the booster, the storage and the shield share a place too)
    part { row = 'TankBoost_6', welded = 'TankBoostPlaceable_6', name = 'Regis Tank Turbo Boost', tag = EXTRA, card = 'Utility_Boost_Buggy',
        about = 'Adds a boost ability to the Tank providing a temporary increase in acceleration and top speed.' .. WELD .. 'boost to a Tank Hull.' },
    -- The boost pushes twice as hard as the game's (9,000,000)
    { tables = { '/Game/Dune/Systems/Vehicles/DT_VehicleBoostModules.DT_VehicleBoostModules' }, row = 'TankBoost_6', values = { m_GroundVehicleBoostForce = 18000000 } },
    -- The game gives the tank a boost of its own: every other ground vehicle's, plus a minute's wait before the next one. So it gets theirs.
    { tables = MODULES, row = 'TankBoost_6', ids = { ['m_StaticData.AbilityItems'] = { id = 'TemplateId', add = 'BoostAbility', instead = 'BoostOneShotAbility' } } },
    -- (twice the game's 5 slots and 250)
    { tables = MODULES, row = 'TankInventory_6', values = { ['m_StaticData.NumInventorySlots'] = 10, ['m_StaticData.m_MaxInventoryVolume'] = 500 } },
    part { row = 'TankInventory_6', welded = 'TankInventoryPlaceable_6', name = 'Regis Tank Inventory', tag = EXTRA, card = 'Utility_Inventory',
        about = 'Adds inventory space to a Tank.' .. WELD .. 'inventory to a Tank Hull.' },
    -- (the game has no description of the shield, and its row has the boost's picture)
    part { row = 'TankChoamShield', welded = 'TankChoam_Shield_Placeable', name = 'Regis Tank Shield', tag = EXTRA, from = 'D_TankChoamShield', card = 'Hull_Optional',
        short = 'Adds a shield ability to the Tank.',
        about = 'Adds a shield ability to the Tank. Tap the ability key to switch the shield on or off, hold it to recharge.' .. WELD .. 'shield to a Tank Hull.',
        soft = { RenderedIcon = icon('T_UI_IconVehCH4MGCShieldR_D') } },
    -- what the driver switches the shield on with: every vehicle ability the game uses has this tag, this one lost it (and has the boost's
    -- pictures and texts)
    part { row = 'VehicleShieldAbility', name = 'Vehicle Shield', tag = 'Items.Abilities.Vehicle', from = 'D_VehicleShieldAbility',
        short = "Switches the Tank's shield on and off.", about = "Tap to switch the Tank's shield on or off, hold to recharge it.",
        soft = { Icon = icon('T_UI_IconVehCH4MGCShield_D'), RenderedIcon = icon('T_UI_IconVehCH4MGCShieldR_D') } },
    { tables = WEAPONS, row = 'TankChoam_Flamethrower_Frame',
        values = {
            ['StaticWeaponData.m_MaximumRange'] = REACH, ['StaticWeaponData.m_EffectiveRange'] = REACH, ['StaticWeaponData.m_FlameRadius'] = FLAME,
            ['StaticWeaponData.m_FlameIntimidationRadius'] = SCARE,
            -- ten times the game's 6, every 0.15 s: 400 a second. The hand-held ones do 25 to 41 every 0.26 s, 96 to 157 a second
            ['StaticWeaponData.m_DamageValue'] = 60,
            ['StaticWeaponData.m_AimAssistFrictionRange'] = REACH, ['StaticWeaponData.m_AimAssistRotationRange'] = REACH,
        } },
    -- the dart gun: four times the game's damage of 10 a dart. Its flash is the one it has already: named here only to be loaded at the main
    -- menu and kept, so that Scripts/main.lua gives it its smoke before a gun fires
    { tables = WEAPONS, row = 'C4GC_MainTurret_Frame_1', values = { ['StaticWeaponData.m_DamageValue'] = 40 }, soft = { ['StaticWeaponData.m_FireMuzzleFX'] = FLASH } },
    -- the shield goes where the boost and the storage do, one of the three
    weld('TankChoamShield', 'TankBoost_6'),
    -- The three unique parts: the game has what they do and their recipes, but no item for any of them. The names are their schematics'.
    part { row = 'TankEngine_Unique_Accelerate_06', welded = 'TankEnginePlaceable_Unique_Accelerate_06', name = 'Regis High-torque Tank Engine', tag = BASE, rarity = UNIQUE, from = 'TankEngine_6',
        card = 'Engine_Sandcrawler', short = 'Tank engine with optimized acceleration rate.',
        about = 'This <Unique>Unique</> tank engine has been optimized to increase its acceleration rate.' .. WELD .. 'engine to a Tank Chassis.' },
    part { row = 'TankHull_Unique_ArmorIncrease_06', welded = 'TankHullPlaceable_Unique_ArmorIncrease_06', name = 'Plated Tank Body Hull', tag = BASE, rarity = UNIQUE, from = 'TankHull_6',
        card = 'Hull', short = 'Tank body hull that is reinforced.',
        about = "This <Unique>Unique</> tank body hull is reinforced with additional plating, increasing its overall combat durability. A gunner's "
            .. 'seat and two passenger seats.' .. WELD .. 'hull to a Tank Chassis.' },
    part { row = 'TankDart_Unique_DmgIncrease_06', welded = 'TankDartPlaceable_Unique_DmgIncrease_06', name = 'High-pressure Tank Dart Turret', tag = EXTRA, rarity = UNIQUE, from = 'TankDart_6',
        card = 'Utility_Weapon', short = 'Tank Dart turret with increased damage.',
        about = 'This <Unique>Unique</> tank dart turret utilizes a high-pressure dart launcher, significantly increasing the damage dealt at the '
            .. 'cost of fire rate.' .. WELD .. 'dart turret to a Tank Hull.' },
    -- (Scripts/main.lua makes the welder's rows name the unique part instead of the normal one. The game has the hull's and the dart turret's
    -- condition, not the engine's)
    { tables = { WELDED, CONDITIONS }, row = 'TankEngine_Unique_Accelerate_06', from = 'TankEngine_6' },
    { tables = { WELDED }, row = 'TankHull_Unique_ArmorIncrease_06', from = 'TankHull_6' },
    { tables = { WELDED }, row = 'TankDart_Unique_DmgIncrease_06', from = 'TankDart_6' },
    weld('TankEngine_Unique_Accelerate_06', 'TankEngine_6'),
    weld('TankHull_Unique_ArmorIncrease_06', 'TankHull_6'),
    weld('TankDart_Unique_DmgIncrease_06', 'TankDart_6'),
    -- The game's plated hull has the normal hull's armor (1500) and stops less of a hit than it. So: the armor of the Sandcrawler's plated hull,
    -- and the normal hull's protection.
    { tables = MODULES, row = 'TankHull_Unique_ArmorIncrease_06', values = { ['m_StaticData.ArmorValue'] = 2500 },
        objects = { ['m_StaticData.DamageMitigationDataAsset'] = '/Game/Dune/Systems/Vehicles/Damage_Mitigation/DmgM_Tank_Hull.DmgM_Tank_Hull' } },
    -- four times the game's 22 a dart, like the normal gun; it has no tracer of its own. Its flash, the normal gun's, is in its ammunition's row
    { tables = WEAPONS, row = 'TankDart_MainTurret_Unique_DmgIncrease_Frame_06', values = { ['StaticWeaponData.m_DamageValue'] = 88 },
        soft = { ['StaticWeaponData.m_FireTracerFX'] =
            '/Game/Dune/Effects/Weapons/DartTypes/Niagara/Heavy/NS_VFX_Wpn_TrailHitscan_HeavyDart_.NS_VFX_Wpn_TrailHitscan_HeavyDart_' } },
    -- its picture beside the ammunition: the game gave it the big one, 256 pixels, and draws it at that size. The normal gun has the small one
    { tables = { '/Game/Dune/Systems/Vehicles/DT_VehicleWeaponModules.DT_VehicleWeaponModules' }, row = 'TankDart_Unique_DmgIncrease_06',
        soft = { ['m_WeaponModuleStats.WeaponHudIcon'] = icon('T_UI_IconVehCH4MGCSideTurret_S') } },
    -- The tech tree and the tank's entry for it, as the game has them: here only to be loaded at the main menu and kept, so that
    -- Scripts/main.lua has its entries in the tree before the world loads. The game makes the list its search box looks in only then.
    { tables = { TECH .. 'SDT_TechTreeCategories.SDT_TechTreeCategories' }, row = 'Vehicles', values = { m_bIncludeInSuggestedCategory = true } },
    { asset = TECH .. 'TechTreeNodes/Vehicles/Groups/DA_GRP_Tank.DA_GRP_Tank', soft = { m_IconOverride = icon('T_UI_IconVehCHTank_D') } },
    schematic('TankEngine_Unique_Accelerate_06_Schematic', 'VehicleBase'),
    schematic('TankHull_Unique_ArmorIncrease_06_Schematic', 'VehicleBase'),
    schematic('TankDart_Unique_DmgIncrease_06_Schematic', 'VehicleExtra'),
    { tables = { '/Game/Dune/Audio/DT_WeaponModAudio.DT_WeaponModAudio' }, row = 'WP_Vehicle_Tank_Flamethrower',
        soft = { m_AudioEventOnFire = gun('FlameThrower', 'Ignite'), m_AudioEventOnFireStop = gun('FlameThrower', 'Shot_End') } },
    -- (single shots, like the tank's; the sound of its darts hitting was shipped)
    { tables = { '/Game/Dune/Audio/DT_WeaponModAudio.DT_WeaponModAudio' }, row = 'WP_Vehicle_Tank_Heavy_Dart_Gun',
        soft = { m_AudioEventOnFire = gun('SmugglerRifle', 'Shot'), m_AudioEventReload = gun('SmugglerRifle', 'Reload') } },
    {
        class = '/Game/Dune/Systems/Vehicles/Blueprints/GroundVehicles/BP_Tank_CHOAM.BP_Tank_CHOAM_C',
        -- the welder doesn't offer a deprecated vehicle, and the game deletes one when the world loads
        values = { m_bIsDeprecated = false },
        soft = {
            ['m_AudioEvents.m_EngineStart'] = sound('Engine_Start'),
            ['m_AudioEvents.m_EngineStop'] = sound('Engine_Stop'),
            ['m_AudioEvents.m_Engine'] = sound('Tires'), -- (the game's vehicles have their tread or wheel sound in this field)
            ['m_AudioEvents.m_Destruction'] = sound('Explode'),
            ['m_AudioEvents.m_BoostStart'] = boost('Start'),
            ['m_AudioEvents.m_BoostStop'] = boost('Stop'),
        },
        objects = {
            ['m_AudioEvents.m_Impact'] = sound('Collide'),
            -- Scripts/shield.lua plays these itself, from the tank's camera. They are here to be kept loaded (nothing in the game does), in
            -- slots the game doesn't play on a tank: in the slots for on and off it would play them a second time, from the tank's middle.
            ['m_AudioEvents.m_ShieldHit'] = shield('Start'),
            ['m_AudioEvents.m_ShieldHitMeleed'] = shield('Stop'),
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
for i = 1, #names do edits[#edits + 1] = names[i] end
return edits
