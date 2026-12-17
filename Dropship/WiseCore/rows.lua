-- Dropship's vehicle parts as rows of the game's own tables (WiseCore applies this file at game start; format: WiseCore/Scripts/pieces.lua).
--
-- A Scout part is an item (CDT_BaseItems) that the torch welds into a slot: the slot's module row (DT_LightOrnithopter_Modules, and
-- the composite the game also reads, CDT_BaseVehicleModules) says what the game builds there. The game has tier-7 module rows for every
-- slot but no usable tier-7 base item for the parts, so each part item is a copy of the tier-6 one. A module row with a static mesh makes the
-- game build a static component named like the slot, and that is what the torch can aim at (the game's physics assets of the skeletal
-- ship parts have no collision bodies, so a skeletal part cannot be aimed at). So the module's mesh is the static kit part, which the
-- game gives its convex hulls; main.lua hides that component and shows the skeletal part (the one with the animations) in its place.
--
-- The seven parts and where each goes (the slots of the Scout ornithopter; 0.1.15 moved the ship from the Carrier to the Scout, whose slots do not
-- depend on one another):
--   Drive      the engine slot                      Body       the generator slot ("PSU")
--   Hull       the rear hull slot ("Body")          Cockpit    the front hull slot ("Cockpit")
--   Roof       the boost slot (optional)            Locomotion any of the four wing slots (the item is a group: the slot picks the row)
--   Chassis    no module row edit: the item deploys a new Scout with the game's tier-7 chassis row, and main.lua shows the part on a Scout that has it
--              (a static mesh on that row was tried in 0.1.9: the game built no component from it, so the torch cannot aim at the ship's chassis that way)
--   Hull       no mesh edit either, since 0.1.16: a wing picks its slot by the sockets WingFL, WingFR, WingBL and WingBR of the hull component, and only the
--              game's own skeletal hull (SK_COL_Body) has them: with the static kit hull the torch said "Could not determine ModuleID" (2026-12-16). So the
--              game builds its own `Body`, and main.lua hides it and shows the dropship hull in its place, like the Chassis.
-- The Scout has four wing slots and the game wants all four (main.lua lets the ship out of assembly state with one), so the Locomotion part has a row
-- on each: it goes into whichever slot the player aims at.
local KIT = '/Game/Dune/Environment/SetDressing_Vehicles/Meshes/Dropship/SardaukarFaction/Meshes/'
local ITEMS = '/Game/Dune/Systems/Items/CDT_BaseItems.CDT_BaseItems'
local MODULES = {
    '/Game/Dune/Systems/Vehicles/Modules/DT_LightOrnithopter_Modules.DT_LightOrnithopter_Modules',
    '/Game/Dune/Systems/Vehicles/CDT_BaseVehicleModules.CDT_BaseVehicleModules',
}
local SCOUT, CARRIER = 'OrnithopterLight', 'OrnithopterTransport'

-- the part's item: a copy of the tier-6 item of the same type of `vehicle`, with the part's name
local function item(vehicle, type, name)
    return { tables = { ITEMS }, row = vehicle .. type .. '_7', from = vehicle .. type .. '_6', text = { ['StaticData.Name'] = name } }
end
-- the slot's tier-7 module row of the Scout, with the part's static kit mesh (its hulls also stand in for the weapon collision)
local function slot(row, kit)
    local mesh = KIT .. kit .. '.' .. kit
    return { tables = MODULES, row = SCOUT .. row .. '_7', soft = { m_StaticMesh = mesh, m_StaticWeaponCollisionOverride = mesh } }
end

-- The boost's speed is a row of the boost table with the module row's name; the tier-7 row is the dropship's alone (the game has no tier-7 parts but ours).
-- The game reads it when the boost part is built, not every moment (a live edit did nothing until the Roof was welded again). Measured in game
-- 2026-12-16 on the Carrier ship at a cruise of 300 km/h: the game's 105 gave 210 km/h, 400 gave 379. The ship's speed cap (Dropship's rules.TERMINAL_SPEED, 400)
-- cuts what is above. The Scout's own tier-7 value is 100; 450 is the Carrier ship's number until the Scout ship's boost is measured.
local BOOST = '/Game/Dune/Systems/Vehicles/DT_VehicleBoostModules.DT_VehicleBoostModules'

-- (The order of the item rows stays as it was in the builds before: the rows are added to the game's item table one after the other.)
return {
    { tables = { BOOST }, row = SCOUT .. 'Boost_7', values = { m_DragonflyModeBoostSpeed = 450 } },

    -- The Carrier ship's items (0.1.x) stay known to the game, renamed, so one in a player's inventory or a chest is not an item of a row that is gone.
    -- They have no module row of their own any more: the Carrier's tier-7 slots are the game's again.
    item(CARRIER, 'Engine', 'Carrier Dropship Drive (old)'),
    item(CARRIER, 'HullBack', 'Carrier Dropship Hull (old, rear)'),
    item(CARRIER, 'Generator', 'Carrier Dropship Body (old)'),
    item(CARRIER, 'Hull', 'Carrier Dropship Cockpit (old)'),
    item(CARRIER, 'Boost', 'Carrier Dropship Roof (old)'),
    item(CARRIER, 'Locomotion', 'Carrier Dropship Locomotion (old)'),
    item(CARRIER, 'Chassis', 'Carrier Dropship Chassis (old)'),
    item(CARRIER, 'HullFront', 'Carrier Dropship Hull (old)'),

    item(SCOUT, 'Engine', 'Dropship Drive'),          slot('Engine', 'SM_Env_Prop_Veh_SDS_Drive_01'),
    item(SCOUT, 'Generator', 'Dropship Body'),        slot('Generator', 'SM_Env_Prop_Veh_SDS_Body_01'),
    item(SCOUT, 'HullFront', 'Dropship Cockpit'),     slot('HullFront', 'SM_Env_Prop_Veh_SDS_Cockpit_01'),
    item(SCOUT, 'HullBack', 'Dropship Hull'),
    item(SCOUT, 'Boost', 'Dropship Roof'),            slot('Boost', 'SM_Env_Prop_Veh_SDS_Roof_01'),
    item(SCOUT, 'Chassis', 'Dropship Chassis'),
    item(SCOUT, 'Locomotion', 'Dropship Locomotion'),
    slot('LocomotionFrontLeft', 'SM_Env_Prop_Veh_SDS_LocoMotion_01'),
    slot('LocomotionFrontRight', 'SM_Env_Prop_Veh_SDS_LocoMotion_01'),
    slot('LocomotionBackLeft', 'SM_Env_Prop_Veh_SDS_LocoMotion_01'),
    slot('LocomotionBackRight', 'SM_Env_Prop_Veh_SDS_LocoMotion_01'),
}
