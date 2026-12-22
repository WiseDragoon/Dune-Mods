-- Can the game's own dodge be made longer for one dodge? Three dodges without any keys (they go backward), logged to
-- dash.txt in the bridge folder: with the ability's DashStats changed, with them put back, and unchanged but followed
-- by our own speed (braking off, no push). Needs 10 m clear behind the character. It is put back where it stood.
local OUT = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/dash.txt'
local DODGE = '/Game/Dune/Input/HumanoidMovement/IA_Dodge.IA_Dodge'
local SPEED, TIME = 600.0, 0.8

local function player()
    local pc = FindFirstOf('DunePlayerController')
    if not valid(pc) then return end
    local pawn = pc.Pawn
    if valid(pawn) and valid(pawn.CharacterMovement) then return pc, pawn, pawn.CharacterMovement end
end

local pc, pawn, move = player()
if not pc then return 'no player' end
if move.MovementMode ~= 1 or pawn.bIsCrouched == true then return 'not standing' end
local sub = FindFirstOf('DunePlayerInputSubsystem')
if not valid(sub) then return 'no input subsystem' end
local at = pawn:K2_GetActorLocation()
local origin = { X = at.X, Y = at.Y, Z = at.Z }

local f = assert(io.open(OUT, 'w'))
local abilities = {}
for _, a in ipairs(FindAllOf('GA_Dash_C') or {}) do
    if valid(a) then
        local s = a.DashStats
        abilities[#abilities + 1] = { path = a:GetFullName():match('^%S+ (.+)$'), speed = s.MaxSpeed,
            time = s.LockedMovementTimeInSeconds }
        f:write(string.format('ability %s speed %.0f time %.2f retained %.2f\n', a:GetFullName(), s.MaxSpeed,
            s.LockedMovementTimeInSeconds, s.RetainedSpeedFactor))
    end
end
if #abilities == 0 then f:write('end no ability\n') f:close() return 'no ability instance' end

local function stats(changed)
    for _, a in ipairs(abilities) do
        local o = StaticFindObject(a.path)
        if valid(o) then
            o.DashStats.MaxSpeed = changed and SPEED or a.speed
            o.DashStats.LockedMovementTimeInSeconds = changed and TIME or a.time
        end
    end
end

local braking
local function brakes(off)
    local _, _, move = player()
    if off and not braking then
        braking = { move.GroundFriction, move.BrakingFriction, move.BrakingDecelerationWalking }
        move.GroundFriction, move.BrakingFriction, move.BrakingDecelerationWalking = 0.0, 0.0, 0.0
    elseif not off and braking then
        move.GroundFriction, move.BrakingFriction, move.BrakingDecelerationWalking = braking[1], braking[2], braking[3]
        braking = nil
    end
end

local STEPS = { 'longer', 'normal', 'driven' }
local i, t0, pressedOnce, dashed, ended, dir = 0, nil, false, false, nil, nil

local function finish(why)
    pcall(stats, false)
    pcall(brakes, false)
    pcall(function()
        local _, pawn, move = player()
        move:StopMovementImmediately()
        pawn:K2_SetActorLocation(origin, false, {}, true)
    end)
    f:write('end ', why, '\n')
    f:close()
end

local function tick()
    local ok, err = pcall(function()
        local pc, pawn, move = player()
        if not pc then return finish('no player') end
        local now = os.clock()
        if i == 0 or now - t0 >= 4 then
            i, t0, dashed, ended, dir = i + 1, now, false, nil, nil
            if not STEPS[i] then return finish('done') end
            move:StopMovementImmediately()
            pawn:K2_SetActorLocation(origin, false, {}, true)
        end
        local step, t = STEPS[i], now - t0
        stats(step == 'longer' and t < 1.5)
        if t >= 0.5 and t < 0.56 then
            local a = StaticFindObject(DODGE)
            if valid(a) then sub:InjectInputVectorForAction(a, { X = 1, Y = 0, Z = 0 }, {}, {}) end
        end
        local v = move.Velocity
        local speed = math.sqrt(v.X ^ 2 + v.Y ^ 2)
        if move.MovementMode == 6 then
            dashed = true
            if speed > 0 then dir = { x = v.X / speed, y = v.Y / speed } end
        end
        if dashed and move.MovementMode == 1 and not ended then ended = t end
        if step == 'driven' and ended and t - ended < 0.6 and dir then
            brakes(true)
            move.Velocity = { X = dir.x * 400, Y = dir.y * 400, Z = v.Z }
        else
            brakes(false)
        end
        local l = pawn:K2_GetActorLocation()
        if l.Z < origin.Z - 250 then return finish('fell') end
        f:write(string.format('%s t %.3f away %.0f speed %.0f mode %d dashed %d\n', step, t,
            math.sqrt((l.X - origin.X) ^ 2 + (l.Y - origin.Y) ^ 2), speed, move.MovementMode, dashed and 1 or 0))
        ExecuteInGameThreadWithDelay(1, tick)
    end)
    if not ok then finish('error ' .. tostring(err)) end
end

tick()
return 'running'
