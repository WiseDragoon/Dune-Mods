-- Read-only: which of the candidate clips have root motion switched on (read right after loading, flags checked).
local base = '/Game/Dune/Animations/Humans/Common/NoWeapon/'
for _, n in ipairs({ 'A_Human_Climb_Mantle_Up_01', 'A_Human_Climb_Mantle_Up_01_Walk', 'A_Human_Climb_Mantle_Up_01_Run',
    'A_Human_Climb_Mantle_Up_Fall_01_Run', 'A_Human_Climb_Mantle_02', 'A_Human_Climb_Hop_Up_A', 'A_Human_Slide_01_In',
    'A_Human_Jump_01_In' }) do
    local a = LoadAsset(base .. n .. '.' .. n)
    if not valid(a) then print(n, 'not found')
    elseif a:HasAnyFlags(EObjectFlags.RF_NeedLoad) or a:HasAnyFlags(EObjectFlags.RF_NeedPostLoad) then print(n, 'still loading')
    else print(n, 'root motion', a.bEnableRootMotion, 'root lock', a.bForceRootLock, 'length', a:GetPlayLength()) end
end
