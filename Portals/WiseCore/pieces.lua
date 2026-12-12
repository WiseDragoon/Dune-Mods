-- Portals: the build pieces (WiseCore reads this file; it runs with no globals at all: no pairs, no ipairs, no require; the one function it is
-- given is `setting`, which reads the mod.ini setting of this mod).
-- Portal Pillar: the stone column of the Ecolab, scaled to one storey (384 cm, like the game's own columns) and 123 cm wide. It is
-- a placeable of its own (a table underneath: no storage, no power), not a building piece, so Portals decides where it stands:
-- on the 5 spots of a floor tile (its 4 corners and its middle) or one storey above another pillar. `placementGate`: the game's
-- own placement check refuses anything but a floor; Portals opens it only while the preview stands on one of those spots.
local setting = setting or function(_, default) return default end -- a WiseCore without `setting` (it has the placement gate, not this): the default
return {
    {
        row = 'WC_PortalPillar',
        base = 'Table',
        name = 'Portal Pillar',
        section = 'Decorative',             -- the build-menu section "Special" (the user, 2026-12-12)
        unlock = 'BasicContainer_Patent',
        cost = { Plastone = 50, T6IrradiatedCore = 2, Silicone = 10, MelangeSpice = 4, T5DeepDesertShieldWallComponent = 5, T6RayAmplifier = 4 },
        -- Plastone 50, Irradiated Core 2, Silicon Block 10, Spice Melange 4, Thermoelectric Cooler 5, Thermo-Responsive Ray Amplifier 4 (the user, 2026-12-11)
        icon = 'Icons/PortalPillar.png',   -- drawn by tools/icons.py
        placementGate = true,
        model = {
            part = 'SM_Prop_Basic_Table_01',
            mesh = '/Game/DLC/B1C2/Environment/Ecolabs/Architecture/Interior/Column_Stone/Meshes/SM_Env_Ecolab_Conan_Arch_Int_Column_Stone_Medium_02.SM_Env_Ecolab_Conan_Arch_Int_Column_Stone_Medium_02',
            location = { 0, 0, 1 },
            scale = { 1.1, 1.1, 0.753 },
        },
        -- 123 x 123 cm, from 15 to 385 cm (a check box starts above the floor); Scripts/main.lua checks the same box
        placement = {
            box = { offset = { 0, 0, 200 }, extent = { 55, 55, 185 } },
            corners = { { -55, -55 }, { -55, 55 }, { 55, -55 }, { 55, 55 } },
        },
    },
    -- Portal Arc: the same column lying down along the piece's X, one tile (512 cm) long: it hangs on the top of a pillar stack, or goes on
    -- from the end of another arc. The piece's origin is the middle of the arc's TOP face, at the height of the stack's top: the arc's top
    -- edge is level with the pillars' top edge (the user, 2026-12-11: "the top part of the arc should match the top edge of the pillar"), so
    -- the arc sits in the top 119 cm of the pillars and runs from axis to axis. The model is turned with pitch -90 (the mesh's Z, its
    -- length, becomes the piece's X; its X, the thickness, becomes -Z), scaled 1.1 across and 1.0041 along (509.9 cm long, x 1.0041 = 512),
    -- moved back half its length (255.5), and down so its top face (the mesh's x -54.7 x 1.1 = 60.2 above the component) stands 6.1 cm over
    -- the origin: 5.5 cm over the pillar's top (z 384.6), so the pillars' top blocks and corners do not show above the arc (the user, 2026-12-11:
    -- "rise the arc a tiny bit so that these bumps don't show": at 0.5 cm they did).
    {
        row = 'WC_PortalArc',
        base = 'Table',
        name = 'Portal Arc',
        section = 'Decorative',             -- the build-menu section "Special" (the user, 2026-12-12)
        unlock = 'BasicContainer_Patent',
        cost = { Plastone = 50, T6IrradiatedCore = 2, Silicone = 10, MelangeSpice = 4, T5DeepDesertShieldWallComponent = 5, T6RayAmplifier = 4 },
        -- Plastone 50, Irradiated Core 2, Silicon Block 10, Spice Melange 4, Thermoelectric Cooler 5, Thermo-Responsive Ray Amplifier 4 (the user, 2026-12-11)
        icon = 'Icons/PortalArc.png',
        placementGate = true,
        model = {
            part = 'SM_Prop_Basic_Table_01',
            mesh = '/Game/DLC/B1C2/Environment/Ecolabs/Architecture/Interior/Column_Stone/Meshes/SM_Env_Ecolab_Conan_Arch_Int_Column_Stone_Medium_02.SM_Env_Ecolab_Conan_Arch_Int_Column_Stone_Medium_02',
            location = { -255.5, 0, -54.1 },
            rotation = { -90, 0, 0 },
            scale = { 1.1, 1.1, 1.0041 },
        },
        -- 512 x 120 x 119 cm, from 112 cm under the origin to 6 cm over it; Scripts/main.lua checks the same box (the arc's own frame)
        placement = {
            box = { offset = { 0, 0, -53 }, extent = { 256, 60, 59 } },
            corners = { { -256, -60 }, { -256, 60 }, { 256, -60 }, { 256, 60 } },
        },
    },
    -- Portal Console: the Forgotten Ecolab hand-scanner console (the Model Viewer's model, turned the other way round: its hand print faces the build arrow, the piece's +Y, the user's choice 2026-12-11). A Small Storage Container underneath, so it keeps its window, its Manage prompt and Rename. It draws 500
    -- power from the base's circuit (the row says it can connect to one: the Small Storage Container's does not), and its storage takes only
    -- Spice Residue: its row in the game's container-item table is a copy of the Sand Silo's (SpiceSand, SpiceResidue, FlourSand, MelangeSpice)
    -- that Scripts/main.lua cuts down to SpiceResidue. The costs are the user's (2026-12-11).
    {
        row = 'WC_PortalConsole',
        base = 'SpiceSilo_Placeable',
        name = 'Portal Console',
        section = 'Decorative',             -- the build-menu section "Special" (the user, 2026-12-12)
        unlock = 'BasicContainer_Patent',
        cost = { T6RefinedResourceA = 75, Silicone = 100, T2MachineComponent = 25, CobaltBar = 50, T6Machinery = 20, OldImperialComponent1 = 100,
            FremenComponent1 = 50, T6HeavyCalliberCompressor = 20, T6HoltzmanActuator = 20, MelangeSpice = 20 },
        -- Plastanium Ingot 75, Silicon Block 100, Complex Machinery 25, Cobalt Paste 50, Advanced Machinery 20, Advanced Servoks 100, EMF Generator 50,
        -- Fluted Heavy Caliber Compressor 20, Improved Holtzman Actuator 20, Spice Melange 20 (the user, 2026-12-11)
        icon = 'Icons/PortalConsole.png',
        model = { part = 'SM_Base', location = { 0, 0, 0.1 },
            mesh = '/Game/DLC/B1C2/Environment/Props/Ecolab/HandScannerConsole/Meshes/SM_DLC_B1C2_Env_Prop_ForgotEco_HandscannerConsole.SM_DLC_B1C2_Env_Prop_ForgotEco_HandscannerConsole' },
        hide = { 'SkeletalMeshComponent' },  -- the container's animated lid
        values = { m_bCanConnectToPowerCircuit = true, m_PowerConsumption = setting('ConsolePower', 500, 0, 1000) }, -- the mod.ini setting (Portals/mod.ini)
        tables = { {
            path = '/Game/Dune/Systems/Items/DT_ItemTableContainerItems.DT_ItemTableContainerItems',
            from = 'SandContainer_Placeable',
        } },
        -- as the mesh is: X -92.4..92.4, Y -58.4..47.6 (front +Y); from 10 to 185 cm
        placement = {
            box = { offset = { 0, -5, 98 }, extent = { 93, 53, 88 } },
            corners = { { -92, -58 }, { -92, 48 }, { 92, -58 }, { 92, 48 } },
        },
    },
}
