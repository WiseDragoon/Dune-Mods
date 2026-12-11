-- Portals base test (throw-away): the same scaled stone column on three different base pieces, to see which one the game lets
-- you stack in mid-air (Portals/research/PLAN.md "The base"). Delete the mod and its pieces after the test: the rows are written
-- into saves, and without WiseCore each piece loads as its base (a chest, a table, a plant pot).
-- The model is the pillar's: Column_Stone_Medium_02 (107 x 105 x 510 cm) scaled to one storey, 384 cm, and 123 cm wide like the
-- game's own columns.
local COLUMN = '/Game/DLC/B1C2/Environment/Ecolabs/Architecture/Interior/Column_Stone/Meshes/SM_Env_Ecolab_Conan_Arch_Int_Column_Stone_Medium_02.SM_Env_Ecolab_Conan_Arch_Int_Column_Stone_Medium_02'

-- (this file runs with no globals at all: no pairs, no ipairs, no require)
local function piece(row, name, base, part, hide, values)
    local p = {
        row = row,
        base = base,
        name = name,
        section = 'Foundations',
        unlock = 'BasicContainer_Patent',
        cost = { Stone = 1 },
        iconFrom = base,
        hide = hide,
        values = values,
        model = { part = part, mesh = COLUMN, location = { 0, 0, 1 }, scale = { 1.1, 1.1, 0.753 } },
        -- 123 x 123 cm, from 15 to 385 cm (a check box starts above the floor)
        placement = {
            box = { offset = { 0, 0, 200 }, extent = { 55, 55, 185 } },
            corners = { { -55, -55 }, { -55, 55 }, { 55, -55 }, { 55, 55 } },
        },
    }
    return p
end

return {
    -- A: the Small Storage Container, the Elevator's base (the control: it is the one the user fears breaks in mid-air)
    piece('WC_PortalTestChest', 'Portal Test A (chest base)', 'SpiceSilo_Placeable', 'SM_Base',
        { 'SkeletalMeshComponent' },
        { m_InventoryMaxItemCount = 0, m_InventoryMaxItemVolume = 0, m_bCanConnectToInventoryCircuit = false }),
    -- B: the basic table: no storage, no power, a plain decoration
    piece('WC_PortalTestTable', 'Portal Test B (table base)', 'Table', 'SM_Prop_Basic_Table_01'),
    -- C: the small plant pot: the same kind of plain decoration
    piece('WC_PortalTestPot', 'Portal Test C (plant pot base)', 'PlantPot_S_Placeable', 'SM_Env_Prop_Choam_PlantPot_Small'),
}
