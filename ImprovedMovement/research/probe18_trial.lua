-- One run at an obstacle. S.origin = { x, y, z } (capsule centre), S.trial = { yaw, start, press, keys, secs }:
-- the player is put `start` cm along the ray from the origin, faces `yaw`, and is pushed forward for `secs`
-- seconds; on reaching `press` cm it presses `keys` ('', 'jump', 'climb' or 'jump climb') through the game's own
-- input actions for 0.1 s. Every frame goes to trial.txt in the bridge folder.
local OUT = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/trial.txt'
local T, O = S.trial, S.origin
local f = assert(io.open(OUT, 'w'))
local w = math.rad(T.yaw)
local dir = { X = math.cos(w), Y = math.sin(w), Z = 0 }
local IA = '/Game/Dune/Input/HumanoidMovement/'
local function bit(v) return v == true and 1 or 0 end

local function player()
    local pc = FindFirstOf('PlayerController')
    if not valid(pc) then return end
    local pawn = pc.Pawn
    if valid(pawn) and valid(pawn.CharacterMovement) and valid(pawn.Mesh) then return pc, pawn, pawn.CharacterMovement end
end

local function frame(label, pawn, move)
    local at = pawn:K2_GetActorLocation()
    local dx, dy = at.X - O.x, at.Y - O.y
    local anim = pawn.Mesh:GetAnimInstance()
    local montage, loco = '-', nil
    if valid(anim) then
        local m = anim:GetCurrentActiveMontage()
        if valid(m) then montage = m:GetFName():ToString() end
    end
    local climbAnim = pawn.m_ClimbingAnimInstance
    if valid(climbAnim) then loco = climbAnim.m_LocomotionAnimInstance end
    local flags = '?'
    if valid(loco) then
        flags = string.format('canMantle %d jumpMantle %d exitByMantle %d', bit(loco.m_bCanTransitionToMantle),
            bit(loco.m_bIsJumpMantle), bit(loco.m_bIsExitingClimbingByMantle))
    end
    f:write(string.format('%s d %.0f side %.0f h %.0f mode %d/%d climbing %d %s canClimb %d montage %s\n', label,
        dx * dir.X + dy * dir.Y, -dx * dir.Y + dy * dir.X, at.Z - O.z, move.MovementMode, move.CustomMovementMode,
        bit(move:IsClimbing()), flags, bit(pawn:CanClimb()), montage))
    return dx * dir.X + dy * dir.Y, at.Z - O.z
end

local function done(why) f:write('end ', why, '\n') f:close() S.running = false end
local t0, pressed
local function tick()
    local ok, err = pcall(function()
        local pc, pawn, move = player()
        if not pc then return done('no player') end
        local t = os.clock() - t0
        if t < 0 then ExecuteInGameThreadWithDelay(1, tick) return end
        local d, h = frame(string.format('t %.2f', t), pawn, move)
        if not pressed and T.press and d >= T.press then pressed = t end
        if pressed and t - pressed < 0.1 then
            local sub = FindFirstOf('DunePlayerInputSubsystem')
            if valid(sub) then
                for _, k in ipairs({ 'Jump', 'Climb' }) do
                    local a = StaticFindObject(IA .. 'IA_' .. k .. '.IA_' .. k)
                    if T.keys:find(k:lower(), 1, true) and valid(a) then
                        sub:InjectInputVectorForAction(a, { X = 1, Y = 0, Z = 0 }, {}, {})
                    end
                end
            end
        end
        if h < -300 then return done('fell') end
        if t >= T.secs then return done('time') end
        pawn:AddMovementInput(dir, 1.0, false)
        f:flush()
        ExecuteInGameThreadWithDelay(1, tick)
    end)
    if not ok then done('error ' .. tostring(err)) end
end

local pc, pawn, move = player()
if not pc then return done('no player') end
S.running = true
pawn:K2_SetActorLocation({ X = O.x + dir.X * T.start, Y = O.y + dir.Y * T.start, Z = O.z + 2 }, false, {}, true)
move:StopMovementImmediately()
pawn:K2_SetActorRotation({ Pitch = 0, Yaw = T.yaw, Roll = 0 }, true)
pc:SetControlRotation({ Pitch = -15, Yaw = T.yaw, Roll = 0 })
t0 = os.clock() + 0.7 -- settle first
tick()
return 'running'
