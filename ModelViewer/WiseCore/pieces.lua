-- The Model Viewer console as a WiseCore piece (WiseCore/Scripts/pieces.lua documents the format). It replaces
-- NBS/item.ini. Its row name is written into saves: NEVER change `row` once a viewer is placed (Scripts/main.lua finds
-- it by it). Without WiseCore, a placed viewer loads as a Small Storage Container (its base): the game's own recovery.
return {
    {
        row = 'WC_ModelViewer',
        base = 'SpiceSilo_Placeable',        -- the Small Storage Container: a placeable with a prompt and Manage
        name = 'Model Viewer',
        section = 'Decorative',              -- the build-menu section "Special"
        unlock = 'BasicContainer_Patent',
        cost = { Stone = 10 },               -- Granite Stone
        icon = 'Icons/ModelViewer.png',
        -- the Forgotten Ecolab hand-scanner console (185 x 106 x 185 cm), turned so its hand print (its own +Y, seen
        -- live 2026-12-02) faces the piece's -Y: away from the build arrow, the user's choice. The models still stand
        -- the way the arrow pointed (Scripts/main.lua). Its foot on the pivot. (0.4.0 used the CHOAM exchange console,
        -- which other mods load before WiseCore can: no build preview.)
        model = { part = 'SM_Base', location = { 0, 0, 0.1 }, rotation = { 0, 180, 0 },
            mesh = '/Game/DLC/B1C2/Environment/Props/Ecolab/HandScannerConsole/Meshes/SM_DLC_B1C2_Env_Prop_ForgotEco_HandscannerConsole.SM_DLC_B1C2_Env_Prop_ForgotEco_HandscannerConsole' },
        hide = { 'SkeletalMeshComponent' },  -- the container's animated lid
        -- no storage, and out of the base's shared storage
        values = { m_InventoryMaxItemCount = 0, m_InventoryMaxItemVolume = 0, m_bCanConnectToInventoryCircuit = false },
        -- turned: X -92.4..92.4, Y -47.6..58.4 (front -Y); from 10 to 185 cm
        placement = {
            box = { offset = { 0, 5, 98 }, extent = { 93, 53, 88 } },
            corners = { { -92, -48 }, { -92, 58 }, { 92, -48 }, { 92, 58 } },
        },
    },
}
