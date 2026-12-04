-- The ATM as a WiseCore piece (WiseCore/Scripts/pieces.lua documents the format). It replaces NBS/item.ini.
-- Its row name is written into saves: NEVER change `row` once ATMs are placed (Scripts/game.lua finds them by it).
-- Without WiseCore, a placed ATM loads as a Small Storage Container (its base): the game's own recovery.
return {
    {
        row = 'WC_ATM',
        base = 'SpiceSilo_Placeable',        -- the Small Storage Container: a placeable with a prompt and Manage
        name = 'ATM',
        section = 'Storage',
        unlock = 'BasicContainer_Patent',    -- comes with the basic storage container
        cost = { AluminiumBar = 20, IronBar = 10 }, -- Aluminum Ingot (the game's id spells it the British way), Iron Ingot
        icon = 'Icons/ATM.png',
        -- The part the build preview shows, and every new ATM until game.lua takes it over (it becomes an invisible
        -- box the size of the chosen model): Harkonnen Terminal 2, the one terminal that does not hum (models.lua).
        model = { part = 'SM_Base',
            mesh = '/Game/Dune/Environment/Props/Hark/Terminals/Meshes/SM_Env_Prop_Hark_Terminal_Comms02.SM_Env_Prop_Hark_Terminal_Comms02' },
        hide = { 'SkeletalMeshComponent' },  -- the container's animated crate body
        values = { m_InventoryMaxItemCount = 0, m_InventoryMaxItemVolume = 0, m_bCanConnectToInventoryCircuit = false },
        -- 130 x 78 cm, its middle 7 cm to +Y, from 10 to 200 cm (start a box above the floor, MODDING-NOTES)
        placement = {
            box = { offset = { 0, 7, 105 }, extent = { 65, 39, 95 } },
            corners = { { -65, -32 }, { -65, 46 }, { 65, -32 }, { 65, 46 } },
        },
    },
}
