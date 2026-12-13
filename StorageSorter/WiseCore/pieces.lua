-- The Storage Sorter and the Trash Bin as WiseCore pieces (WiseCore/Scripts/pieces.lua documents the format). They
-- replace NBS/item.ini and NBS/TrashBin.ini.
-- Their row names are written into saves: NEVER change `row` once pieces are placed (Scripts/game.lua finds them by
-- it). Without WiseCore, a placed sorter or bin loads as a Small Storage Container (its base): the game's own recovery.
return {
    {
        row = 'WC_StorageSorter',
        base = 'SpiceSilo_Placeable',        -- the Small Storage Container: a placeable with a prompt and Manage
        name = 'Storage Sorter',
        section = 'Storage',
        unlock = 'BasicContainer_Patent',    -- comes with the basic storage container
        cost = { Stone = 20, IronBar = 10 }, -- Granite Stone, Iron Ingot
        icon = 'Icons/StorageSorter.png',
        -- what the build preview and a new sorter show until Scripts/looks.lua puts its character there: the BeneT
        -- loot container at twice its size, its foot (-0.3 x 2) on the pivot, which sits 0 to 1 cm over the floor
        model = { part = 'SM_Base', location = { 0, 0, 0.6 }, scale = { 2, 2, 2 },
            mesh = '/Game/DLC/B1C2/Environment/Props/BeneT/Containers/Meshes/SM_Env_Prop_BeneT_LootContainer_BodyParts.SM_Env_Prop_BeneT_LootContainer_BodyParts' },
        hide = { 'SkeletalMeshComponent' },  -- the container's animated lid
        -- no storage of its own, kept out of the base's shared storage: its base's 10 slots took items from other
        -- mods that nobody could take out (the user, 2026-12-02; Scripts/game.lua still empties any left there)
        values = { m_InventoryMaxItemCount = 0, m_InventoryMaxItemVolume = 0, m_bCanConnectToInventoryCircuit = false },
        -- the container at 2x: 86 x 77 cm, its middle 2 cm to -Y, from 9 to 199 cm
        placement = {
            box = { offset = { 0, -2, 104 }, extent = { 44, 39, 95 } },
            corners = { { -44, -41 }, { -44, 37 }, { 44, -41 }, { 44, 37 } },
        },
    },
    {
        row = 'WC_TrashBin',
        base = 'SpiceSilo_Placeable',
        name = 'Trash Bin',
        section = 'Storage',
        unlock = 'BasicContainer_Patent',
        cost = { Stone = 10, IronBar = 5 },
        icon = 'Icons/TrashBin.png',
        -- the Ecolab canister, its foot on the pivot
        model = { part = 'SM_Base', location = { 0, 0, 2.4 },
            mesh = '/Game/DLC/B1C2/Environment/Props/Ecolab/DragonBossTurret/Meshes/SM_Env_Prop_Ecolabs_DragonBossCannister_A.SM_Env_Prop_Ecolabs_DragonBossCannister_A' },
        hide = { 'SkeletalMeshComponent' },
        -- 100 slots, 4000 volume, kept out of the base's shared storage (crafting must not draw from the trash)
        values = { m_InventoryMaxItemCount = 100, m_InventoryMaxItemVolume = 4000, m_bCanConnectToInventoryCircuit = false },
        -- the canister, 72 x 72 cm: from 10 to 140 cm
        placement = {
            box = { offset = { 0, 0, 75 }, extent = { 37, 37, 65 } },
            corners = { { -37, -37 }, { -37, 37 }, { 37, -37 }, { 37, 37 } },
        },
    },
    {
        -- 0.8.0: every base's storage in one window (Scripts/terminal.lua): opened, it gathers every stack of every
        -- base; closed, it sends each back where it came from.
        row = 'WC_StorageTerminal',
        base = 'SpiceSilo_Placeable',
        name = 'Storage Terminal',
        section = 'Storage',
        unlock = 'BasicContainer_Patent',
        cost = { AluminiumBar = 20, IronBar = 10 }, -- the ATM's: Aluminum Ingot, Iron Ingot
        icon = 'Icons/StorageTerminal.png',
        -- Harkonnen Terminal 2: the one terminal model no ambient sound rule lists (ATM/Scripts/models.lua)
        model = { part = 'SM_Base',
            mesh = '/Game/Dune/Environment/Props/Hark/Terminals/Meshes/SM_Env_Prop_Hark_Terminal_Comms02.SM_Env_Prop_Hark_Terminal_Comms02' },
        hide = { 'SkeletalMeshComponent' },
        -- room for every stack of every base (the user's two: about 330) and no volume limit to speak of; out of the
        -- base's shared storage, so building and crafting never draw from what it holds for a moment
        values = { m_InventoryMaxItemCount = 600, m_InventoryMaxItemVolume = 10000000, m_bCanConnectToInventoryCircuit = false },
        -- the ATM's box (the same model): 130 x 78 cm, from 10 to 200 cm
        placement = {
            box = { offset = { 0, 7, 105 }, extent = { 65, 39, 95 } },
            corners = { { -65, -32 }, { -65, 46 }, { 65, -32 }, { 65, 46 } },
        },
    },
    {
        -- 1.5.0: the Vehicle Service Crane. A base with one keeps its parked vehicles repaired, fuelled and stocked with rockets
        -- (Scripts/service.lua). The crane's base is the model (75% of its size); Scripts/game.lua adds its arm, claws and three
        -- props at run time (components are not saved: a scan adds them again after every load), as the Elevator's buttons.
        row = 'WC_VehicleCrane',
        base = 'SpiceSilo_Placeable',
        name = 'Vehicle Service Crane',
        section = 'Storage',                 -- no section was chosen: with the sorter and the bin
        unlock = 'BasicContainer_Patent',
        cost = { IronBar = 50, T2MachineComponent = 20, OldImperialComponent2 = 5, OldImperialComponent1 = 10, WeldingMaterial = 1000 },
        icon = 'Icons/VehicleCrane.png',
        -- the MotorCrane's base, at 0.75 of its size, its foot on the pivot (0 to 1 cm over the floor)
        model = { part = 'SM_Base', location = { 0, 0, 1 }, scale = { 0.75, 0.75, 0.75 },
            mesh = '/Game/Dune/Environment/Props/Neut/MotorCrane/Meshes/SM_Env_Prop_Neut_MotorCrane_Base_01.SM_Env_Prop_Neut_MotorCrane_Base_01' },
        -- the meshes of the crane's arm, claws and three props, written here and nowhere else (Scripts/game.lua names each by its asset
        -- name, with its place, and finds the path in this list): its build preview draws them as ghosts (Scripts/cranepreview.lua), and
        -- a prop mesh draws in a preview only if WiseCore loads it at the main menu, as it does the model
        previewMeshes = {
            '/Game/Dune/Environment/Props/Neut/MotorCrane/Meshes/SM_Env_Prop_Neut_MotorCrane_Actuator_01.SM_Env_Prop_Neut_MotorCrane_Actuator_01',
            '/Game/Dune/Environment/Props/Neut/MotorCrane/Meshes/SM_Env_Prop_Neut_MotorCrane_Claws_01.SM_Env_Prop_Neut_MotorCrane_Claws_01',
            '/Game/Dune/Environment/Props/Neut/MechanicalToolKit/Meshes/SM_Env_Props_Neut_Tools_Mechanical_Sets_01_c.SM_Env_Props_Neut_Tools_Mechanical_Sets_01_c',
            '/Game/Dune/Environment/Props/Neut/MechanicalToolKit/Meshes/SM_Env_Props_Neut_Tools_Mechanical_Sets_01_d.SM_Env_Props_Neut_Tools_Mechanical_Sets_01_d',
            '/Game/DLC/MTX/Environment/Props/Neut/DesertMechanicSet/Meshes/SM_MTX_Env_Prop_Neut_DesertMechanicSet_Toolbox.SM_MTX_Env_Prop_Neut_DesertMechanicSet_Toolbox',
        },
        hide = { 'SkeletalMeshComponent' },  -- the container's animated lid
        -- no storage, and out of the base's shared storage
        values = { m_InventoryMaxItemCount = 0, m_InventoryMaxItemVolume = 0, m_bCanConnectToInventoryCircuit = false },
        -- the base: 668 x 668 x 267 cm at 0.75 = 501 x 501 x 200; the box from 5 to 205 cm. The arm and the props hang off it
        -- and are not checked: they never collide.
        placement = {
            box = { offset = { 0, 0, 105 }, extent = { 250, 250, 100 } },
            corners = { { -245, -245 }, { -245, 245 }, { 245, -245 }, { 245, 245 } },
        },
    },
}
