-- Gate 1, second chunk: the lengths say which file the game read. 0.9 and 0.8 are ours, 0.933 is the game's own.
local function valid(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
for _, path in ipairs({
    '/Game/Dune/Animations/Humans/Common/NoWeapon/A_Human_Climb_Mantle_Up_01.A_Human_Climb_Mantle_Up_01',
    '/Game/ImprovedMovement/Animations/GateTests1/A_IM_Gate_Test_Vault_Clip1.A_IM_Gate_Test_Vault_Clip1',
}) do
    local a = StaticFindObject(path)
    if not valid(a) then
        print('not loaded: ' .. path)
    else
        local skeleton = a.Skeleton
        print(a:GetFullName())
        print('  length ' .. tostring(a.SequenceLength) .. ', skeleton ' .. (valid(skeleton) and skeleton:GetFullName() or 'none'))
    end
end
