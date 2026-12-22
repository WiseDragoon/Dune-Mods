-- The tank's parts, for WiseCore's row files (format: WiseCore/Scripts/pieces.lua). The game ships them switched off: marked
-- deprecated, named "[DEPRECATED] ...", without the tag the welder looks for. The power supply unit and the tread are gone altogether,
-- with only a D_ copy left (research/regis_tank.md).
local ITEMS = '/Game/Dune/Systems/Items/CDT_BaseItems.CDT_BaseItems'
local WELDS_ON_THE_TANK = 'Items.Holsters.Deployables.VehicleBase.TankChoam'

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
    -- the welder doesn't offer a deprecated vehicle, and the game deletes one when the world loads
    { class = '/Game/Dune/Systems/Vehicles/Blueprints/GroundVehicles/BP_Tank_CHOAM.BP_Tank_CHOAM_C', values = { m_bIsDeprecated = false } },
}
