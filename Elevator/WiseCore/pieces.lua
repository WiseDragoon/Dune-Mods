-- The Elevator's pieces as WiseCore pieces (WiseCore/Scripts/pieces.lua documents the format). They replace
-- NBS/callconsole.ini, lift1x1.ini and lift2x2.ini (the NBS items retired before them need nothing: a WiseCore piece
-- whose row is gone loads as its base).
-- Their row names are written into saves: NEVER change `row` once pieces are placed (Scripts/main.lua finds them by
-- it). Without WiseCore, a placed piece loads as a Small Storage Container (its base): the game's own recovery.
local BENET = '/Game/Dune/Environment/Structures/RecruitmentCinematic_Room/Meshes/SM_Arch_BeneT_RecruitmentCinematic_Console_01.SM_Arch_BeneT_RecruitmentCinematic_Console_01'
-- every piece shows the BeneT recruitment console (Scripts/game.lua adds its buttons and collision), on the floor: a
-- placed piece's pivot sits 0 to 1 cm over the walk surface. No storage: the base's container has none.
local function piece(row, name, stone, icon)
    return {
        row = row,
        base = 'SpiceSilo_Placeable',      -- the Small Storage Container: a placeable with a prompt and Manage
        name = name,
        section = 'Foundations',           -- the build-menu section "Structural"
        unlock = 'BasicContainer_Patent',  -- comes with the basic storage container
        cost = { Stone = stone },          -- Granite Stone
        icon = icon,
        model = { part = 'SM_Base', location = { 0, 0, 1.4 }, mesh = BENET },
        hide = { 'SkeletalMeshComponent' }, -- the container's animated lid
        -- no storage, and out of the base's shared storage: NBS call consoles were found with items in them when
        -- dismantled (the user, 2026-12-02)
        values = { m_InventoryMaxItemCount = 0, m_InventoryMaxItemVolume = 0, m_bCanConnectToInventoryCircuit = false },
        -- the BeneT console: 50 x 84 x 111 cm, its middle 2 cm to -Y; from 8 to 112 cm
        placement = {
            box = { offset = { 0, -2, 60 }, extent = { 28, 46, 52 } },
            corners = { { -28, -48 }, { -28, 44 }, { 28, -48 }, { 28, 44 } },
        },
    }
end
return {
    piece('WC_Elevator_CallConsole', 'Elevator Call Console', 10, 'Icons/Elevator.png'),
    piece('WC_Elevator_Lift1x1', 'Elevator Platform', 20, 'Icons/ElevatorPlatform.png'),
    piece('WC_Elevator_Lift2x2', 'Elevator Platform 2x2', 40, 'Icons/ElevatorPlatform2x2.png'),
    -- 0.12: bigger cars, for vehicles (icons drawn by tools/icons.py)
    piece('WC_Elevator_Lift3x3', 'Elevator Platform 3x3', 60, 'Icons/ElevatorPlatform3x3.png'),
    piece('WC_Elevator_Lift3x4', 'Elevator Platform 3x4', 80, 'Icons/ElevatorPlatform3x4.png'),
    piece('WC_Elevator_Lift3x5', 'Elevator Platform 3x5', 100, 'Icons/ElevatorPlatform3x5.png'),
    piece('WC_Elevator_Lift5x9', 'Elevator Platform 5x9', 250, 'Icons/ElevatorPlatform5x9.png'),
    -- 1.1: cars of triangle floors, on triangle foundations (icons drawn by tools/icons.py)
    piece('WC_Elevator_Lift1T', 'Elevator Platform 1 Triangle', 10, 'Icons/ElevatorPlatform1T.png'),
    piece('WC_Elevator_Lift2T', 'Elevator Platform 2 Triangles', 20, 'Icons/ElevatorPlatform2T.png'),
    piece('WC_Elevator_Lift4T', 'Elevator Platform 4 Triangles', 40, 'Icons/ElevatorPlatform4T.png'),
    -- The variable platform: a car that takes the shape of its shaft, squares or triangles by the floor it stands on (the icon: tools/icons.py)
    piece('WC_Elevator_LiftVariable', 'Elevator Platform (variable)', 250, 'Icons/ElevatorPlatformVariable.png'),
}
