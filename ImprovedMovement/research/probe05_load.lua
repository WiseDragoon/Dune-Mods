-- Loads the mantle and slide animations (no property reads: probe06 reads them, a few seconds later).
local base = '/Game/Dune/Animations/Humans/Common/NoWeapon/'
S.anims = {}
for _, n in ipairs({ 'A_Human_Climb_Mantle_02', 'A_Human_Climb_Mantle_Up_01', 'A_Human_Climb_Mantle_Up_01_Walk',
    'A_Human_Climb_Mantle_Up_01_Run', 'A_Human_Climb_Mantle_Up_Fall_01_Idle', 'A_Human_Climb_Mantle_Up_Fall_01_Walk',
    'A_Human_Climb_Mantle_Up_Fall_01_Run', 'AM_Human_Climb_Mantle_Up_01', 'AM_Human_Climb_Mantle_Up_01', 'A_Human_Slide_01_Loop' }) do
    local path = base .. n .. '.' .. n
    local a = LoadAsset(path)
    S.anims[#S.anims + 1] = path
    print(n, valid(a))
end
