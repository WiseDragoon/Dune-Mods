-- Landsraad Hotline: the build piece (WiseCore reads this file; it runs with no globals at all). The mesh paths of the whole station
-- are written here and nowhere else: Scripts/layout.lua names each by its asset name and finds the path in this list.
-- The row name is written into saves: NEVER change `row` once a station is placed. Without WiseCore a placed one loads as a Small
-- Storage Container (its base): the game's own recovery.
return {
    {
        row = 'WC_LandsraadHotline',
        base = 'SpiceSilo_Placeable',        -- the Small Storage Container: a placeable with a prompt and Manage
        name = 'Landsraad Hotline',
        section = 'Decorative',              -- the build-menu section "Special", with the Portals pieces
        unlock = 'BasicContainer_Patent',
        cost = { T6RefinedResourceA = 115, Silicone = 150, T2MachineComponent = 80, CobaltBar = 110, T5DeepDesertShieldWallComponent = 10,
            MelangeSpice = 10 },
        -- Plastanium Ingot 115, Silicon Block 150, Complex Machinery 80, Cobalt Paste 110, Thermoelectric Cooler 10, Spice Melange 10
        -- (the user, 2026-12-24; the message gave one number, 10, for the last two: to be confirmed)
        icon = 'Icons/LandsraadHotline.png',
        -- The piece's own part is the desk. The projector may not be: the game plays a hum beside every static mesh of that model
        -- (MODDING-NOTES "Ambient sounds"); the mod draws it, and the buttons, on an actor of its own (Scripts/main.lua).
        -- The piece's origin is the middle of the projector, on the floor; its front, where the player stands, is +Y.
        model = { part = 'SM_Base', location = { 0, 168, 0 }, scale = { 0.75, 0.75, 0.75 },
            mesh = '/Game/Dune/Environment/Props/Ecolabs/LargeResearchEquipment/Meshes/SM_Env_Prop_Eco_LargeResearchEquipment_03.SM_Env_Prop_Eco_LargeResearchEquipment_03' },
        -- what the mod draws beside the desk, in the build preview too (a prop draws in a preview only if WiseCore loads it at the main menu)
        previewMeshes = {
            '/Game/Dune/Environment/Props/Ecolabs/Common/Holo_Projector/Meshes/SM_Env_Prop_Eco_Common_HoloProjector.SM_Env_Prop_Eco_Common_HoloProjector',
            '/Game/DLC/B1C3/Environment/Props/ConsolePuzzle/Meshes/SM_Env_Prop_ConsolePuzzle_01.SM_Env_Prop_ConsolePuzzle_01',
            '/Game/Dune/Environment/Props/Neut/Buttons/Meshes/SM_Env_Prop_Neut_Button_01.SM_Env_Prop_Neut_Button_01',
            '/Game/Dune/Environment/Props/Neut/Buttons/Meshes/SM_Env_Prop_Neut_Button_02.SM_Env_Prop_Neut_Button_02',
            '/Game/Dune/Environment/Props/Neut/Buttons/Meshes/SM_Env_Prop_Neut_Button_03.SM_Env_Prop_Neut_Button_03',
        },
        hide = { 'SkeletalMeshComponent' },  -- the container's animated lid
        -- no storage, out of the base's shared storage; 150 power (the user, 2026-12-24)
        values = { m_InventoryMaxItemCount = 0, m_InventoryMaxItemVolume = 0, m_bCanConnectToInventoryCircuit = false,
            m_bCanConnectToPowerCircuit = true, m_PowerConsumption = 150 },
        -- the projector (482 x 482 cm at 0.75) and the desk in front of it, whose front edge is 229 cm from the middle; from 10 to 240 cm
        placement = {
            box = { offset = { 0, 0, 125 }, extent = { 235, 235, 115 } },
            corners = { { -230, -230 }, { -230, 230 }, { 230, -230 }, { 230, 230 } },
        },
    },
}
