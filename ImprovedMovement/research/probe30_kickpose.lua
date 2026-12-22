-- Read-only: waits for the next wall kick (air control 0 while in the air), then logs for a second what montage is
-- playing and where the bones are, in the character's own frame (cm forward, right, up from the capsule's centre), to
-- kickpose.txt in the bridge folder; the frame before the kick (the jump's pose) comes first. Nothing is moved or set.
-- Stops after one kick, or after 3 minutes.
local OUT = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/kickpose.txt'
local BONES = { 'pelvis', 'head', 'hand_l', 'hand_r', 'foot_l', 'foot_r' }

local function there(o) return o and o:IsValid() end

local function pose(pawn, move)
    local mesh = pawn.Mesh
    local anim = there(mesh) and mesh:GetAnimInstance()
    if not there(anim) then return 'no anim instance' end
    local montage = anim:GetCurrentActiveMontage()
    local playing = there(montage) and string.format('%s at %.2f', montage:GetFName():ToString(),
        anim:Montage_GetPosition(montage)) or 'no montage'
    local c, v = pawn:K2_GetActorLocation(), move.Velocity
    local yaw = pawn:K2_GetActorRotation().Yaw
    local cos, sin = math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
    local row = { string.format('%s | yaw %.0f vel %.0f %.0f %.0f at %.0f %.0f %.0f |', playing, yaw, v.X, v.Y, v.Z, c.X, c.Y, c.Z) }
    for _, bone in ipairs(BONES) do
        local p = mesh:GetSocketLocation(FName(bone))
        local dx, dy = p.X - c.X, p.Y - c.Y
        row[#row + 1] = string.format('%s %.0f %.0f %.0f', bone, dx * cos + dy * sin, dy * cos - dx * sin, p.Z - c.Z)
    end
    return table.concat(row, ' ')
end

local f = assert(io.open(OUT, 'w'))
f:write('waiting\n')
f:flush()
local started, kickAt, before = os.clock(), nil, nil

local function finish(why)
    f:write('end ', why, '\n')
    f:close()
end

local function tick()
    local ok, err = pcall(function()
        local now = os.clock()
        local pc = FindFirstOf('DunePlayerController')
        local pawn = there(pc) and pc.Pawn
        local move = there(pawn) and pawn.CharacterMovement
        if there(move) then
            local kicking = move.MovementMode == 3 and move.AirControl < 0.01
            if kicking and not kickAt then
                kickAt = now
                f:write('before | ', tostring(before), '\n')
            end
            if kickAt then
                f:write(string.format('t %.3f mode %d | %s\n', now - kickAt, move.MovementMode, pose(pawn, move)))
            elseif move.MovementMode == 3 then
                before = pose(pawn, move)
            end
        end
        if kickAt and now - kickAt > 1.0 then return finish('done') end
        if now - started > 180 then return finish('no kick seen') end
        ExecuteInGameThreadWithDelay(1, tick)
    end)
    if not ok then finish('error ' .. tostring(err)) end
end

tick()
return 'recording'
