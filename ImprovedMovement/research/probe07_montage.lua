-- Read-only: the mantle montages and the plain Mantle_Up (nothing keeps them loaded, so load and read at once,
-- only once their load flags are clear).
local base = '/Game/Dune/Animations/Humans/Common/NoWeapon/'
for _, n in ipairs({ 'A_Human_Climb_Mantle_Up_01', 'AM_Human_Climb_Mantle_Up_01', 'AM_Human_Climb_Mantle_Down_01' }) do
    local a = LoadAsset(base .. n .. '.' .. n)
    if not valid(a) then print(n, 'not found')
    elseif a:HasAnyFlags(EObjectFlags.RF_NeedLoad) or a:HasAnyFlags(EObjectFlags.RF_NeedPostLoad) then print(n, 'still loading')
    else
        print(n, a:GetClass():GetFName():ToString(), 'length', a:GetPlayLength())
        if n:find('^AM_') then
            a.SlotAnimTracks:ForEach(function(_, e) print('    slot', e:get().SlotName:ToString()) end)
        end
    end
end
