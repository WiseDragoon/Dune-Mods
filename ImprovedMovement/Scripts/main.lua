-- Improved Movement (single-player), first piece: vaulting. A running player heading for a thin, chest-high obstacle
-- with floor behind it (vault.lua decides, from world.lua's traces) gets the game's own jump pressed at the right
-- moment, and one of the game's climbing clips plays on the character while it is in the air. The jump is the engine's,
-- with its own collision: the mod never moves the character itself, and nothing is saved.
--
-- The clip has root motion (it would drag the character its own way), so the animation instance is told to ignore root
-- motion while it plays, and is put back after. No UObject is kept between frames except class objects.
--
-- RULE (from the Elevator): check valid(o) before using any object from a property or a lookup. UE4SS's own methods
-- on a null object crash the game, and pcall cannot catch that.
local TAG = '[ImprovedMovement] '
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local vault = dofile(ROOT .. '/Scripts/vault.lua')
local worldAt = dofile(ROOT .. '/Scripts/world.lua')

local PLAYER = '/Script/DuneSandbox.DunePlayerCharacter'
local JUMP = '/Game/Dune/Input/HumanoidMovement/IA_Jump.IA_Jump'
local CLIP = '/Game/Dune/Animations/Humans/Common/NoWeapon/A_Human_Climb_Mantle_Up_01.A_Human_Climb_Mantle_Up_01'
local SLOT = 'FullBody'
local RATE, BLEND_IN, BLEND_OUT = 1.1, 0.12, 0.2
local WALKING, FALLING = 1, 3           -- EMovementMode
local IGNORE_ROOT_MOTION = 1            -- ERootMotionMode
local WORLD_GRAVITY = 980               -- times the character's GravityScale
local PRESS_S, NO_JUMP_S, MAX_S, REST_S = 0.1, 0.4, 1.5, 0.3
local LOOK_S = 0.25                     -- the player controller is looked for this often when it is not there
local AHEAD = math.cos(math.rad(45))    -- the character must face, and be pushed, where it is going

local function log(text) print(TAG .. text .. '\n') end
local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function find(path)
    local o = call(function() return StaticFindObject(path) end)
    if valid(o) then return o end
end

local app = { on = true }
local S = { pcPath = nil, nextLook = 0, jump = nil, restUntil = 0 }

local function controller(now)
    if S.pcPath then
        local pc = find(S.pcPath)
        if pc then return pc end
        S.pcPath = nil
    end
    if now < S.nextLook then return nil end
    S.nextLook = now + LOOK_S
    local pc = call(function() return FindFirstOf('DunePlayerController') end)
    if valid(pc) then
        S.pcPath = call(function() return pc:GetFullName():match('^%S+ (.+)$') end)
        return pc
    end
end

-- The player's character on foot: the pawn and its movement component.
local function player(now)
    local pc = controller(now)
    local pawn = pc and call(function() return pc.Pawn end)
    local class = find(PLAYER)
    if not valid(pawn) or not class or call(function() return pawn:IsA(class) end) ~= true then return nil end
    local move = call(function() return pawn.CharacterMovement end)
    if valid(move) then return pawn, move end
end

local function animOf(pawn)
    local mesh = call(function() return pawn.Mesh end)
    local anim = valid(mesh) and call(function() return mesh:GetAnimInstance() end)
    if valid(anim) then return anim end
end

local function clip()
    local asset = find(CLIP)
    if asset then return asset end
    call(function() LoadAsset(CLIP) end)
    return find(CLIP)
end

local function play(pawn, jump)
    local anim, asset = animOf(pawn), clip()
    if not anim or not asset then log('no animation to play') return end
    jump.rootMode = anim.RootMotionMode
    anim:SetRootMotionMode(IGNORE_ROOT_MOTION)
    anim:PlaySlotAnimationAsDynamicMontage(asset, FName(SLOT), BLEND_IN, BLEND_OUT, RATE, 1, -1.0, 0.0)
    jump.playing = true
end

local function finish(pawn, jump, now)
    if jump.playing then
        local anim = animOf(pawn)
        if anim then
            anim:StopSlotAnimation(BLEND_OUT, FName(SLOT))
            anim:SetRootMotionMode(jump.rootMode)
        end
    end
    S.jump, S.restUntil = nil, now + REST_S
end

local function pressJump()
    local input = call(function() return FindFirstOf('DunePlayerInputSubsystem') end)
    local action = find(JUMP)
    if valid(input) and action then input:InjectInputVectorForAction(action, { X = 1, Y = 0, Z = 0 }, {}, {}) end
end

-- A vault under way: hold jump a moment, start the clip once the character is off the ground, stop it on landing.
-- Touching the top of the obstacle is not landing: the feet must be down at the floor behind it (jump.floor).
local function follow(pawn, move, now)
    local jump, mode = S.jump, move.MovementMode
    local age = now - jump.at
    if age < PRESS_S then pressJump() end
    if mode == FALLING and not jump.airborne then
        jump.airborne = true
        local l = pawn:K2_GetActorLocation()
        log(string.format('off the ground %.2f s and %.0f cm after the press', age,
            math.sqrt((l.X - jump.x) ^ 2 + (l.Y - jump.y) ^ 2)))
        play(pawn, jump)
    elseif jump.airborne then
        local landed = mode == WALKING and pawn:K2_GetActorLocation().Z - jump.halfHeight <= jump.floor + 25
        if landed or (mode ~= WALKING and mode ~= FALLING) or age > MAX_S then finish(pawn, jump, now) end
    elseif age > NO_JUMP_S then
        log('the game did not jump')
        finish(pawn, jump, now)
    end
end

local function degrees(x, y) return math.deg(math.atan(y, x)) end

-- What vault.decide needs to know about the running player, or nil when it is not running forward.
local function runner(pawn, move)
    if move.MovementMode ~= WALKING or pawn.bIsCrouched == true then return nil end
    local v = move.Velocity
    local speed = math.sqrt(v.X * v.X + v.Y * v.Y)
    if speed < vault.MIN_SPEED then return nil end
    local push = move:GetCurrentAcceleration()
    local pushed = math.sqrt(push.X * push.X + push.Y * push.Y)
    if pushed == 0 or (push.X * v.X + push.Y * v.Y) / (pushed * speed) < AHEAD then return nil end
    local yaw = degrees(v.X, v.Y)
    if math.cos(math.rad(pawn:K2_GetActorRotation().Yaw - yaw)) < AHEAD then return nil end
    local capsule = pawn.CapsuleComponent
    if not valid(capsule) then return nil end
    return { speed = speed, yaw = yaw, radius = capsule:GetScaledCapsuleRadius(), halfHeight = capsule:GetScaledCapsuleHalfHeight(),
        jump = move.JumpZVelocity, gravity = WORLD_GRAVITY * move.GravityScale }
end

local function frame()
    local now = os.clock()
    local pawn, move = player(now)
    if not pawn then return end -- (a vault under way is finished on the pawn that comes back)
    if S.jump then return follow(pawn, move, now) end
    if now < S.restUntil then return end
    local me = runner(pawn, move)
    if not me then return end
    local l = pawn:K2_GetActorLocation()
    local found = vault.decide(worldAt(pawn, { x = l.X, y = l.Y, z = l.Z }, me.halfHeight, me.yaw), me)
    if not found then return end
    S.jump = { at = now, x = l.X, y = l.Y, halfHeight = me.halfHeight, floor = l.Z - me.halfHeight + found.floor }
    log(string.format('vault: %.0f cm high, under %.0f cm deep, floor behind at %.0f cm; jump pressed %.0f cm before it at %.0f cm/s',
        found.height, found.depth, found.floor, found.distance, me.speed))
    pressJump()
end

function app.stop()
    app.on = false
    if app.loop then pcall(CancelDelayedAction, app.loop) app.loop = nil end
    local pawn = player(os.clock())
    if pawn and S.jump then call(function() finish(pawn, S.jump, os.clock()) end) end
    log('stopped')
end

-- A development reload (DevBridge runs this file again) stops the running copy first.
if _G.ImprovedMovementApp then pcall(_G.ImprovedMovementApp.stop) end
_G.ImprovedMovementApp = app

local errors = 0
app.loop = LoopInGameThreadWithDelay(1, function()
    if not app.on then return end
    local ok, err = pcall(frame)
    if not ok then
        errors = errors + 1
        if errors <= 5 or errors % 1000 == 0 then log('error (' .. errors .. '): ' .. tostring(err)) end
    end
end)
log('ready: run at a low railing to vault over it')
