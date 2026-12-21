-- Plays mantle animations on the player in the FullBody slot, where it stands, and logs where the bones are every
-- 100 ms (relative to the capsule: forward cm, height above the feet cm). Visual only (no root motion). Stops if the
-- player moves. Writes anim_pose.txt in the bridge folder.
local OUT = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/anim_pose.txt'
local base = '/Game/Dune/Animations/Humans/Common/NoWeapon/'
local plays = { 'A_Human_Climb_Mantle_Up_01_Run', 'A_Human_Climb_Mantle_Up_Fall_01_Run', 'A_Human_Climb_Mantle_Up_01' }
local bones = { 'pelvis', 'head', 'hand_l', 'hand_r', 'foot_l', 'foot_r' }
local f = assert(io.open(OUT, 'w'))
local function say(s) f:write(s, '\n') f:flush() end

local function player()
    local pc = FindFirstOf('PlayerController')
    if not valid(pc) then return end
    local pawn = pc.Pawn
    if not valid(pawn) then return end
    local mesh, move = pawn.Mesh, pawn.CharacterMovement
    if not (valid(mesh) and valid(move)) then return end
    local anim = mesh:GetAnimInstance()
    if not valid(anim) then return end
    return pawn, mesh, anim, move
end

local function sample(label)
    local pawn, mesh, anim, move = player()
    if not pawn then say('no player') return false end
    local at, fwd = pawn:K2_GetActorLocation(), pawn:GetActorForwardVector()
    local line = { label }
    for _, b in ipairs(bones) do
        local p = mesh:GetSocketLocation(FName(b))
        line[#line + 1] = string.format('%s %4.0f/%4.0f', b,
            (p.X - at.X) * fwd.X + (p.Y - at.Y) * fwd.Y, p.Z - (at.Z - 92))
    end
    line[#line + 1] = string.format('playing %s', tostring(anim:IsAnyMontagePlaying()))
    say(table.concat(line, ' | '))
    local v = pawn:GetVelocity()
    return move.MovementMode == 1 and math.abs(v.X) + math.abs(v.Y) < 5
end

local i, step = 0, 0
local function tick()
    local ok, err = pcall(function()
        if step == 0 then
            i = i + 1
            local name = plays[i]
            if not name then say('done') f:close() return end
            local pawn, mesh, anim = player()
            if not pawn then say('no player') f:close() return end
            local a = LoadAsset(base .. name .. '.' .. name)
            if not valid(a) then say('no asset ' .. name) f:close() return end
            say('== ' .. name)
            if not sample('before') then say('the player is moving: stopped') f:close() return end
            local m = anim:PlaySlotAnimationAsDynamicMontage(a, FName('FullBody'), 0.1, 0.2, 1.0, 1, -1.0, 0.0)
            say('montage ' .. tostring(valid(m)))
        else
            if not sample(string.format('t=%.1f', step / 10)) then
                local _, _, anim = player()
                if anim then anim:StopSlotAnimation(0.2, FName('FullBody')) end
                say('the player moved: stopped') f:close() return
            end
        end
        step = (step + 1) % 20
        ExecuteInGameThreadWithDelay(100, tick)
    end)
    if not ok then say('error ' .. tostring(err)) pcall(function() f:close() end) end
end
tick()
return 'started'
