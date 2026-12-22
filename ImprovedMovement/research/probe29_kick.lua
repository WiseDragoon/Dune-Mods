-- Drives the player through a wall kick and a second one off the facing wall, with the mod's own wallkick.lua,
-- wallkicking.lua and world.lua (no clip: it need not be installed), and logs every frame to kick.txt in the bridge
-- folder. Start: standing between two walls that face each other, about a tile apart, facing either way. The character
-- is put back at the end; the loop stops by itself. Up to 6 m of fall.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/.claude/worktrees/admiring-tereshkova-ee6b54/ImprovedMovement/Scripts/'
local OUT = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/kick.txt'
local IA = '/Game/Dune/Input/HumanoidMovement/'
local kick, world = dofile(ROOT .. 'wallkick.lua'), dofile(ROOT .. 'world.lua')

local function player()
    local pc = FindFirstOf('DunePlayerController')
    if not valid(pc) then return end
    local pawn = pc.Pawn
    if valid(pawn) and valid(pawn.CharacterMovement) and valid(pawn.CapsuleComponent) then
        return pc, pawn, pawn.CharacterMovement
    end
end

local pc, pawn, move = player()
if not pc then return 'no player' end
if move.MovementMode ~= 1 or pawn.bIsCrouched == true then return 'not standing' end
local sub = FindFirstOf('DunePlayerInputSubsystem')
if not valid(sub) then return 'no input subsystem' end
local at, half = pawn:K2_GetActorLocation(), pawn.CapsuleComponent:GetScaledCapsuleHalfHeight()
local origin = { X = at.X, Y = at.Y, Z = at.Z }
local view = pc:GetControlRotation().Yaw

local function wallAt(pawn, yaw) -- cm to the wall that way, and its normal
    local l = pawn:K2_GetActorLocation()
    return world(pawn, { x = l.X, y = l.Y, z = l.Z }, half, yaw).front(40, 140, 1500)
end

-- wall A: the nearest one; B: the one behind it
local yawA, best
for yaw = -180, 135, 45 do
    local d, nx, ny = wallAt(pawn, yaw)
    if d and nx and (not best or d < best) then yawA, best = math.deg(math.atan(-ny, -nx)), d end
end
if not yawA then return 'no wall around' end
local dA, dB = wallAt(pawn, yawA), wallAt(pawn, yawA + 180)
if not dA or not dB or dA + dB > 700 then return string.format('walls not facing each other: %s and %s cm', tostring(dA), tostring(dB)) end

local f = assert(io.open(OUT, 'w'))
f:write(string.format('wall A at yaw %.0f, %.0f cm; wall B %.0f cm behind; gap %.0f\n', yawA, dA, dB, dA + dB))
local ax, ay = math.cos(math.rad(yawA)), math.sin(math.rad(yawA))
local back = math.max(0, dB - 70) -- start near B, for the run-up
local start = { X = origin.X - ax * back, Y = origin.Y - ay * back, Z = origin.Z }

local kicking = dofile(ROOT .. 'wallkicking.lua')({ kick = kick, valid = valid, world = world,
    log = function(text) f:write('  [kick] ', text, '\n') end, load = function() end, slot = function() end, unslot = function() end })

local function press(action)
    local a = StaticFindObject(IA .. action .. '.' .. action)
    if valid(a) then sub:InjectInputVectorForAction(a, { X = 1, Y = 0, Z = 0 }, {}, {}) end
end

local t0, jumpAt, kicks, kickAt, landed = os.clock(), nil, 0, nil, nil

local function finish(why)
    pcall(function()
        local pc, pawn, move = player()
        kicking.stop(pawn, move)
        move:StopMovementImmediately()
        pawn:K2_SetActorLocation(origin, false, {}, true)
        pc:SetControlRotation({ Pitch = -15, Yaw = view, Roll = 0 })
        f:write(string.format('after: crouched %s, air control %.3f, orient %s\n', tostring(pawn.bIsCrouched), move.AirControl,
            tostring(move.bOrientRotationToMovement)))
    end)
    f:write('end ', why, '\n')
    f:close()
end

local function tick()
    local ok, err = pcall(function()
        local pc, pawn, move = player()
        if not pc then return finish('no player') end
        local now = os.clock()
        local t = now - t0
        if t < 0.6 then -- to the start, facing A
            move:StopMovementImmediately()
            pawn:K2_SetActorLocation(start, false, {}, true)
            pawn:K2_SetActorRotation({ Pitch = 0, Yaw = yawA, Roll = 0 }, true)
            pc:SetControlRotation({ Pitch = -15, Yaw = yawA, Roll = 0 })
            return ExecuteInGameThreadWithDelay(1, tick)
        end
        local toA, toB = wallAt(pawn, yawA), wallAt(pawn, yawA + 180)
        kicking.follow(now, pawn, move)
        local falling = move.MovementMode == 3
        -- the push is held towards A until the second kick: the kick has to win against it
        if kicks < 2 and t < 5 then pawn:AddMovementInput({ X = ax, Y = ay, Z = 0 }, 1.0, false) end
        if not jumpAt and toA and toA <= 230 then jumpAt = now end
        if jumpAt and now - jumpAt < 0.08 then press('IA_Jump') end
        if kicks == 0 and jumpAt and falling and toA and toA <= 80 then
            kicking.press(now, pc, pawn, move)
            kicks, kickAt = 1, now
        elseif kicks == 1 and now - kickAt > 0.15 and falling and toB and toB <= 95 then
            kicking.press(now, pc, pawn, move)
            kicks, kickAt = 2, now
        end
        if kickAt and now - kickAt < 0.06 then press('IA_Crouch') end -- the real key too: does it leave it crouched?
        local l, v = pawn:K2_GetActorLocation(), move.Velocity
        f:write(string.format('t %.3f A %s B %s up %.0f toA %.0f vz %.0f mode %d yaw %.0f crouched %s belt %s air %.2f\n', t,
            toA and math.floor(toA) or '-', toB and math.floor(toB) or '-', l.Z - origin.Z, v.X * ax + v.Y * ay, v.Z,
            move.MovementMode, pawn:K2_GetActorRotation().Yaw, tostring(pawn.bIsCrouched),
            tostring(move:IsUsingSuspensorBelt()), move.AirControl))
        if jumpAt and move.MovementMode == 1 and now - jumpAt > 0.6 then landed = landed or now end
        if landed and now - landed > 0.8 then return finish('done, ' .. kicks .. ' kicks') end
        if t > 9 then return finish('time, ' .. kicks .. ' kicks') end
        ExecuteInGameThreadWithDelay(1, tick)
    end)
    if not ok then finish('error ' .. tostring(err)) end
end

tick()
return 'running'
