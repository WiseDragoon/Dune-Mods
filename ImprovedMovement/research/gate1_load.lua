-- Gate 1, first chunk: ask the game for both clips. Read them with gate1_read.lua in a later chunk.
for _, path in ipairs({
    '/Game/Dune/Animations/Humans/Common/NoWeapon/A_Human_Climb_Mantle_Up_01.A_Human_Climb_Mantle_Up_01',
    '/Game/ImprovedMovement/Animations/GateTests1/A_IM_Gate_Test_Vault_Clip1.A_IM_Gate_Test_Vault_Clip1',
}) do
    local ok, err = pcall(LoadAsset, path)
    print((ok and 'asked for ' or 'LoadAsset failed: ' .. tostring(err) .. ' ') .. path)
end
