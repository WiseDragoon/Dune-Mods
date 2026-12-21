-- Plays one mantle clip (S.clip) on the player and logs, every frame for 2 s, what probe09 took for "the player
-- moved": movement mode, velocity and location, plus a few bone positions. Writes anim_one.txt in the bridge folder.
local OUT = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/anim_one.txt'
local base = '/Game/Dune/Animations/Humans/Common/NoWeapon/'
local name = S.clip or 'A_Human_Climb_Mantle_Up_01'
local f = assert(io.open(OUT, 'w'))
local function player()
    local pc = FindFirstOf('PlayerController')
    if not valid(pc) then return end
    local pawn = pc.Pawn
    if not valid(pawn) then return end
    local mesh, move = pawn.Mesh, pawn.CharacterMovement
    if not (valid(mesh) and valid(move)) then return end
    local anim = mesh:GetAnimInstance()
    if valid(anim) then return pawn, mesh, anim, move end
end
local t0, start
local function line(label)
    local pawn, mesh, anim, move = player()
    if not pawn then f:write('no player\n') return end
    local at, v, fwd = pawn:K2_GetActorLocation(), pawn:GetVelocity(), pawn:GetActorForwardVector()
    start = start or { X = at.X, Y = at.Y, Z = at.Z }
    local out = { string.format('%s mode %d/%d vel %.0f %.0f %.0f moved %.1f %.1f %.1f', label,
        move.MovementMode, move.CustomMovementMode, v.X, v.Y, v.Z, at.X - start.X, at.Y - start.Y, at.Z - start.Z) }
    for _, b in ipairs({ 'pelvis', 'hand_l', 'hand_r', 'foot_l', 'foot_r' }) do
        local p = mesh:GetSocketLocation(FName(b))
        out[#out + 1] = string.format('%s %.0f/%.0f', b,
            (p.X - at.X) * fwd.X + (p.Y - at.Y) * fwd.Y, p.Z - (at.Z - 92))
    end
    f:write(table.concat(out, ' | '), '\n')
    f:flush()
end
local function tick()
    local ok, err = pcall(function()
        if not t0 then
            local pawn, mesh, anim = player()
            if not pawn then f:write('no player\n') f:close() return end
            local a = LoadAsset(base .. name .. '.' .. name)
            if not valid(a) then f:write('no asset\n') f:close() return end
            line('before')
            t0 = os.clock()
            anim:PlaySlotAnimationAsDynamicMontage(a, FName('FullBody'), 0.1, 0.2, 1.0, 1, -1.0, 0.0)
        else
            line(string.format('t=%.3f', os.clock() - t0))
            if os.clock() - t0 > 2.0 then f:close() return end
        end
        ExecuteInGameThreadWithDelay(1, tick)
    end)
    if not ok then f:write('error ', tostring(err), '\n') f:close() end
end
tick()
return 'playing ' .. name
