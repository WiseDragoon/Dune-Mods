-- Read-only: length, root motion and skeleton of the loaded mantle animations; the montages' slots; player skeleton.
local pawn = FindFirstOf('PlayerController').Pawn
local meshAsset = pawn.Mesh:GetSkeletalMeshAsset()
if valid(meshAsset) then
    print('player mesh', full(meshAsset))
    local sk = meshAsset.Skeleton
    if valid(sk) then print('player skeleton', full(sk)) end
end
for _, path in ipairs(S.anims or {}) do
    local a = StaticFindObject(path)
    if not valid(a) then print('gone', path) else
        local short = path:match('%.(.+)$')
        if a:HasAnyFlags(EObjectFlags.RF_NeedLoad) or a:HasAnyFlags(EObjectFlags.RF_NeedPostLoad) then
            print(short, 'still loading')
        else
            local sk = a.Skeleton
            local line = short .. '  length ' .. string.format('%.3f', a:GetPlayLength())
                .. '  skeleton ' .. (valid(sk) and sk:GetFName():ToString() or '?')
            if short:find('^A_') then line = line .. '  rootMotion ' .. tostring(a.bEnableRootMotion) end
            print(line)
            if short:find('^AM_') then
                a.SlotAnimTracks:ForEach(function(_, e) print('    slot', e:get().SlotName:ToString()) end)
                print('    blend in', a.BlendIn.BlendTime, 'blend out', a.BlendOut.BlendTime)
            end
        end
    end
end
