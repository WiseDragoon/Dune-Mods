-- The Blood Tank as a WiseCore piece (WiseCore/Scripts/pieces.lua documents the format). It replaces NBS/item.ini.
-- Its row name is written into saves: NEVER change `row` once tanks are placed (Scripts/main.lua finds them by it).
-- Without WiseCore, a placed tank loads as an Improved Blood Purifier (its base): the game's own recovery.
--
-- The tank is the game's Improved Blood Purifier with the barrels model and its conversion turned off: blood goes in
-- and stays. Its window is the purifier's own (Deposit / Deposit All). Its capacity (100,000 ml), the pooling of a
-- base's tanks and the purifiers drawing from them are Scripts/main.lua's.
local HIDDEN = { -- the purifier's other parts: hidden, no collision (build previews draw every mesh they find)
    'BP_PowerConsoleMeshComponent', 'SM_Env_Prop_Choam_BloodPurifier_A_Blood_1', 'SM_Env_Prop_Choam_BloodPurifier_A_Blood_2',
    'SM_Env_Prop_Choam_BloodPurifier_A_Glass', 'SM_Env_Prop_Choam_BloodPurifier_A_Water',
}
return {
    {
        row = 'WC_BloodTank',
        base = 'BloodWaterExtractionAdvanced_Placeable', -- the Improved Blood Purifier
        name = 'Blood Tank',
        section = 'Storage',
        unlock = 'BloodWaterExtractionAdvanced_Patent',  -- learned with the Improved Blood Purifier
        -- the Improved Blood Purifier's cost (WiseCore writes it into the row's own tier, Tier1)
        cost = { IronBar = 50, Silicone = 16, T2MachineComponent = 20 },
        icon = 'Icons/BloodTank.png',
        -- the barrels (bounds x -122.1..130.8, y -150.7..154.9, z 1.3..257.1) on the purifier's water tank part
        model = { part = 'SM_Env_Prop_Choam_WaterTankSmall', location = { 0, 0, -1.3 },
            mesh = '/Game/Dune/Environment/Props/Neut/Barrels/Meshes/SM_Env_Prop_Neut_Common_BarrelContainer_Group_03.SM_Env_Prop_Neut_Common_BarrelContainer_Group_03' },
        hide = HIDDEN,
        -- a tank, not a purifier: no power, no water storage of its own, no sandworm attention, nothing to drink
        values = { m_PowerConsumption = 0, m_bCanConnectToWaterCircuit = false, m_bCanStoreWater = false,
            m_WaterCapacity = 0, m_bGeneratesSandwormThreat = false, m_bAllowDrinkingFromPlaceable = false },
        -- its own blood settings (the game looks them up by the piece's row): no conversion, so the blood stays
        tables = { {
            path = '/Game/Dune/Systems/Building/Data/PlaceableData/DT_PlaceableBlood_Settings.DT_PlaceableBlood_Settings',
            from = 'BloodWaterExtractionAdvanced_Placeable',
            values = { m_BloodWaterExtractionRate = 0, m_BloodWaterExtractionEfficiency = 0 },
        } },
        -- the barrels: 253 x 306 cm, their middle 4 cm to +X and 2 cm to +Y: from 9 to 257 cm
        placement = {
            box = { offset = { 4, 2, 133 }, extent = { 126, 153, 124 } },
            corners = { { -120, -148 }, { -120, 153 }, { 129, -148 }, { 129, 153 } },
        },
    },
}
