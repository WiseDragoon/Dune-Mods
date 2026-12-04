-- The Training Dummy as a WiseCore piece (WiseCore/Scripts/pieces.lua documents the format). It replaces NBS/item.ini.
-- Its row name is written into saves: NEVER change `row` once dummies are placed (Scripts/dummies.lua finds them by it).
-- Without WiseCore, a placed dummy loads as a CHOAM side table (its base): the game's own recovery.
return {
    {
        row = 'WC_TrainingDummy',
        base = 'Choam_SideTable_Placeable',  -- a plain decorative piece: no prompt, no storage
        name = 'Training Dummy',
        section = 'Decorative',              -- the build-menu section "Special"
        unlock = 'BasicContainer_Patent',    -- comes with the basic storage container
        cost = { Stone = 10, IronBar = 5 },  -- Granite Stone, Iron Ingot
        iconFrom = 'MTX_SardaukarFightingDummy_Placeable', -- the game's Sardaukar fighting dummy icon
        -- the side table's part shows the Ecolab dummy (Scripts/dummies.lua attaches this part to the hidden soldier)
        model = { part = 'SM_Env_Prop_Hark_SideTable',
            mesh = '/Game/Dune/Environment/Props/Ecolabs/Common/Dummy/Meshes/SM_Env_Prop_Eco_Common_Dummy_01.SM_Env_Prop_Eco_Common_Dummy_01' },
        -- the dummy, 64 x 64 x 219 cm: from 10 to 220 cm (start a box above the floor, MODDING-NOTES)
        placement = {
            box = { offset = { 0, 0, 115 }, extent = { 33, 33, 105 } },
            corners = { { -33, -33 }, { -33, 33 }, { 33, -33 }, { 33, 33 } },
        },
    },
}
